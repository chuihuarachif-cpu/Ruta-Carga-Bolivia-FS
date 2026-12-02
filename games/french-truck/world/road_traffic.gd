extends Node3D
## Bounded NPC traffic for the active corridor. Cars follow an IDM-style
## time-headway model, yield when the convoy's footprint crosses their lane,
## queue behind stopped cars, brake for accidents and overtake only when the
## opposite lane is clear for a long stretch.

const Fleet = preload("res://games/french-truck/world/traffic_fleet.gd")
const SkyEnvironment = preload("res://games/french-truck/world/sky_environment.gd")
const MAX_DISTANCE := 540.0
const FOLLOW_DISTANCE := 9.0
const GIVE_WAY_DISTANCE := 8.0
const TIME_HEADWAY := 2.0
const JAM_DISTANCE := 2.5
const MAX_ACCEL := 1.3
const COMFORT_DECEL := 2.4
const STOP_DECEL := 3.25
const LANE_TOLERANCE := 1.6
const PASS_CLEARANCE := 250.0
const PASS_RANGE := 35.0
const CAUTION_SPEED := 5.5
const CAUTION_RANGE := 60.0
const ACCIDENT_MIN := 10.0
const ACCIDENT_MAX := 20.0
## Yard gate (rural_yard.gd): no vehicle is spawned or driven within YARD_ZONE of it while the player is near.
const RuralYard = preload("res://games/french-truck/world/rural_yard.gd")
const YARD_ZONE := 50.0
const YARD_ACTIVE_UNTIL := 260.0
## Vehicles never appear closer than this to the player (no pop-in at close range).
const SPAWN_MIN := 250.0
## Buses, minibuses, micros and trucks: the vehicles that read at 250–400 m.
const LARGE_MODELS: Array[int] = [Fleet.Style.COACH, Fleet.Style.TRUFI, Fleet.Style.MICRO, Fleet.Style.SEMI, Fleet.Style.TANKER, Fleet.Style.DUMP, Fleet.Style.STAKES]
const BASE_CLEAR := 50.0
## Ningún coche nace ni se reubica a menos de esta distancia del camión; nunca queda parado más de IDLE_LIMIT s.
const PLAYER_CLEAR := 40.0
const IDLE_LIMIT := 6.0
const MIN_CRUISE_FRAC := 0.5
## Per-instance body tints (multiplicative, no extra draw calls): warm and cool andino variants.
const BODY_TINTS: Array[Vector3] = [Vector3(1.0, 1.0, 1.0), Vector3(1.35, 0.8, 0.55), Vector3(0.65, 0.85, 1.3),
	Vector3(1.4, 0.7, 0.75), Vector3(0.8, 0.6, 1.25), Vector3(1.25, 0.95, 0.9), Vector3(0.9, 0.9, 0.95),
	Vector3(1.1, 0.75, 0.5), Vector3(0.6, 0.7, 1.4), Vector3(1.3, 0.9, 1.1), Vector3(0.85, 0.75, 0.6)]

## Emitted when the convoy's footprint hits a NPC car. `player_at_fault` is false when the NPC was closing the gap.
signal collided(impact_speed: float, player_at_fault: bool)
## A car sounds its horn near the player (overtake, or waiting behind a stopped player). At most one per 30 s.
signal horn_requested

var road: Node3D
var flow: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()
var yielded := 0
var collisions := 0
## Empty until the first impact: {"car": flow index, "impact": player speed (m/s), "s": road offset}.
var last_collision := {}
var fleet_order: Array[int] = []
var fleet_cursor := 0
var turn_remaining := 0.0
var signal_remaining := 0.0
var last_indicator := 0
var clock := 0.0
var horn_cooldown := 0.0
## Route offset where the next slow truck with its queue is placed (every 2.6–3.4 km).
var next_convoy_s := INF
var convoys := 0
## Slot indices of the most recent convoy: the slow truck first, then its two followers.
var last_convoy: Array[int] = []
## Seconds until another car may be placed in the opposite lane ahead (open road: about one pass every 10–25 s).
var oncoming_cooldown := 0.0

func build(region: Node3D, cursor: float, seed_value: int) -> void:
	road = region
	rng.seed = seed_value
	fleet_order.assign(range(Fleet.MODELS.size()))
	# Keep the permutation reproducible for the same corridor.
	for i in range(fleet_order.size() - 1, 0, -1):
		var other := rng.randi_range(0, i)
		var model := fleet_order[i]
		fleet_order[i] = fleet_order[other]
		fleet_order[other] = model
	# Buses (COACH), minibuses (TRUFI) and micros appear more often: they are repeated in the cycle.
	fleet_order.append_array([Fleet.Style.TRUFI, Fleet.Style.COACH, Fleet.Style.MICRO])
	# Mínima 5 cars, Fluida 8, Detallada 12: about one per 250 m in each lane in view, shared meshes.
	var cars := 6 if SkyEnvironment.minimal_quality else (8 if road.fluid else 14)
	next_convoy_s = cursor + 1500.0
	for i in cars:
		var node := MeshInstance3D.new()
		node.name = "Trafico%d" % (i + 1)
		node.cast_shadow = SkyEnvironment.object_shadow(not road.fluid)
		node.visibility_range_end = MAX_DISTANCE - 30.0
		add_child(node)
		var lamps := MeshInstance3D.new()
		lamps.name = "Freno"
		lamps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lamps.visibility_range_end = 160.0
		lamps.hide()
		node.add_child(lamps)
		var indicator := MeshInstance3D.new()
		indicator.name = "Intermitente"
		indicator.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		indicator.visibility_range_end = 160.0
		indicator.hide()
		node.add_child(indicator)
		# Starting cars are mostly in the player's lane; about one in four is oncoming (no convoy at the start).
		var direction := -1.0 if i % 4 == 1 else 1.0
		var initial := cursor + 90.0 + i * 55.0
		if initial >= road.route_length - 18.0:
			initial = cursor - 96.0 - i * 52.0
		if absf(initial - cursor) < PLAYER_CLEAR or absf(initial - RuralYard.GATE_S) < YARD_ZONE and cursor < YARD_ACTIVE_UNTIL:
			initial = cursor + 160.0 + i * 55.0
		var entry := {"node": node, "lamps": lamps, "direction": direction, "s": initial, "x": 0.0,
			"speed": 0.0, "cruise": 0.0, "model": -1, "active": _valid_position(initial), "respawn": 0.0,
			"hit": false, "accident": 0.0, "passing": -1, "pass_time": 0.0, "hold": 0.0,
			"launching": false, "stopped": 0.0, "idle": 0.0,
			"brake_clock": 0.0, "brake_ref": 0.0, "brake_timer": 0.0, "brake_hard": false,
			"indicator": indicator, "blink": 0.0,
			"wrecked": false, "carried": false, "knock_x": 0.0, "yaw_off": 0.0, "yaw_to": 0.0, "roll": 0.0}
		flow.append(entry)
		if entry.active:
			_assign_model(entry)
			_place(entry)
		else:
			node.hide()

func update(dt: float, player_s: float, player_x: float, speed: float, indicator: int, envelope: Vector2,
		lane_extent: Vector2, facing := Vector2.RIGHT, lane_speed := 0.0, yaw_rate := 0.0, measure_clearance := true) -> float:
	var clearance := INF
	yielded = 0
	clock += dt
	oncoming_cooldown = maxf(0.0, oncoming_cooldown - dt)
	horn_cooldown = maxf(0.0, horn_cooldown - dt)
	if player_s > next_convoy_s:
		next_convoy_s = player_s + rng.randf_range(2600.0, 3400.0) if _spawn_convoy(player_s) else player_s + 10.0
	var blink_on := fmod(clock, 0.8) < 0.4
	var turn := absf(facing.y) > 0.60 and (absf(speed) < 11.0 or absf(yaw_rate) > 0.20)
	turn_remaining = 1.25 if turn else maxf(0.0, turn_remaining - dt)
	if indicator != last_indicator:
		signal_remaining = 3.6 if indicator != 0 else 0.0
		last_indicator = indicator
	else:
		signal_remaining = maxf(0.0, signal_remaining - dt)
	var changing := absf(lane_speed) > 0.48 or absf(facing.y) > 0.25 or signal_remaining > 0.0
	var target_x := player_x + clampf(lane_speed * 1.3, -3.8, 3.8)
	if signal_remaining > 0.0:
		target_x += float(indicator) * (4.4 if facing.x >= 0.0 else -4.4)
	var swept := Vector2(minf(lane_extent.x, target_x - 1.31), maxf(lane_extent.y, target_x + 1.31))
	# Guard both approaches while the tractor is diagonal or finishing a U-turn.
	if turn_remaining > 0.0 and absf(player_x) < road.width_at(player_s) + 2.7:
		swept.x = minf(swept.x, -4.1)
		swept.y = maxf(swept.y, 4.1)
	var forward_speed := speed * facing.x
	var travel_direction := -1.0 if forward_speed < -0.2 or (absf(forward_speed) < 0.2 and facing.x < 0.0) else 1.0
	var front := envelope.y if travel_direction > 0.0 else envelope.x
	for index in flow.size():
		var car: Dictionary = flow[index]
		if not car.active:
			car.respawn = float(car.respawn) - dt
			if car.respawn <= 0.0:
				_recycle(car, player_s, speed)
			continue
		var s: float = car.s
		var direction: float = car.direction
		if not _valid_position(s) or absf(s - player_s) > MAX_DISTANCE:
			car.active = false
			car.node.hide()
			car.respawn = _respawn_delay(s)
			continue
		# An oncoming car that has passed the player and is 300 m behind is freed for a new spawn ahead.
		if direction < 0.0 and s < player_s - 300.0:
			car.active = false
			car.node.hide()
			car.respawn = _respawn_delay(s)
			continue
		# Near the yard gate, while the player is in the yard or leaving it, cars are only removed out of view.
		if absf(s - RuralYard.GATE_S) < YARD_ZONE + 200.0 and player_s < YARD_ACTIVE_UNTIL and absf(s - player_s) > 220.0:
			car.active = false
			car.node.hide()
			car.respawn = _respawn_delay(s)
			continue

		var dim: Vector3 = Fleet.MODELS[car.model][1]
		var half_width := dim.z * 0.5
		var half_length := dim.x * 0.5
		var lane := _lane_center(s, direction, half_width)
		var previous_speed: float = car.speed
		var cruise: float = car.cruise

		# Turn signal: blinks while the car moves out to overtake and while it returns.
		car.blink = maxf(0.0, float(car.blink) - dt)
		car.indicator.visible = float(car.blink) > 0.0 and blink_on
		# Braking hard: the car lost more than 3 m/s within the current 0.7 s window.
		car.brake_clock = float(car.brake_clock) - dt
		if float(car.brake_clock) <= 0.0:
			car.brake_clock = 0.7
			car.brake_ref = float(car.speed)
		if float(car.brake_ref) - float(car.speed) > 3.0:
			car.brake_timer = 0.7
		car.brake_timer = maxf(0.0, float(car.brake_timer) - dt)
		car.brake_hard = float(car.brake_timer) > 0.0
		# Footprint contact with the convoy: the car is struck and sits with hazard lights.
		if not car.hit and s + half_length > envelope.x and s - half_length < envelope.y \
				and float(car.x) + half_width > lane_extent.x and float(car.x) - half_width < lane_extent.y:
			car.hit = true
			car.accident = rng.randf_range(ACCIDENT_MIN, ACCIDENT_MAX)
			car.passing = -1
			_knock(car)
			collisions += 1
			var npc_along := float(car.speed) * float(car.direction) * travel_direction
			var ahead := (s - player_s) * travel_direction > 0.0
			var at_fault := false
			if int(car.direction) != int(travel_direction):
				# Head-on: whoever crossed the center line deeper into the other's lane is at fault.
				var player_far := lane_extent.x if travel_direction > 0.0 else lane_extent.y
				var player_depth := -travel_direction * player_far
				var npc_depth := travel_direction * float(car.x) + half_width
				at_fault = player_depth > 0.0 and player_depth > npc_depth
			elif ahead:
				# Same lane, car ahead: the player is at fault when closing on it, unless it braked hard.
				var player_closing := maxf(0.0, forward_speed)
				var npc_closing := maxf(0.0, -npc_along)
				at_fault = player_closing > 1.0 and player_closing >= npc_closing and not bool(car.brake_hard)
			else:
				# Car behind the player (side or rear): the player is at fault if its footprint left its lane or it reversed into the car.
				var mid := (lane_extent.x + lane_extent.y) * 0.5
				var left_lane := absf(mid - _lane_center(player_s, travel_direction, 1.0)) > 0.6
				at_fault = left_lane or maxf(0.0, -forward_speed) > 1.0
			var npc_speed := float(car.speed) * direction
			var impact := Vector2(forward_speed - npc_speed, lane_speed).length()
			last_collision = {"car": index, "impact": impact, "s": s, "player_at_fault": at_fault,
				"npc_along": npc_speed * facing.x, "direction": int(car.direction), "x": float(car.x), "model": int(car.model),
				"side": signf(float(car.x) - (lane_extent.x + lane_extent.y) * 0.5) * signf(facing.x)}
			collided.emit(impact, at_fault)
		if float(car.accident) > 0.0:
			car.accident = float(car.accident) - dt
			car.speed = 0.0
			car.idle = 0.0
			car.lamps.visible = blink_on
			if float(car.accident) <= 0.0 and not car.wrecked:
				release_wreck(index)
				continue
			# El golpe lo desplaza hacia el arcén y lo gira: queda atravesado y ladeado (escena de accidente).
			if float(car.yaw_to) != 0.0:
				car.x = move_toward(float(car.x), float(car.knock_x), 2.4 * dt)
				car.yaw_off = move_toward(float(car.yaw_off), float(car.yaw_to), 0.8 * dt)
				car.roll = move_toward(float(car.roll), 0.1 * signf(float(car.yaw_to)), 0.12 * dt)
			if measure_clearance:
				clearance = minf(clearance, _ahead_gap(car, player_s, player_x, front, travel_direction))
			if not car.carried:
				_place(car)
			continue

		var lateral := -lane if int(car.passing) >= 0 else lane
		var current_gap := _approach_gap(s, direction, half_length, envelope)
		var shares_lane := _overlaps(lateral, half_width, lane_extent)
		var predicted := _overlaps(lateral, half_width, swept)
		var wants_priority := current_gap < 100.0 and predicted and (changing or turn_remaining > 0.0)
		var must_stop := false
		var player_gap := INF
		var player_speed := 0.0
		if wants_priority or (shares_lane and current_gap < 80.0):
			must_stop = wants_priority or direction * forward_speed < 0.0
			var margin := GIVE_WAY_DISTANCE if must_stop else FOLLOW_DISTANCE
			player_speed = 0.0 if must_stop else maxf(0.0, direction * forward_speed)
			player_gap = current_gap - margin
			if must_stop:
				yielded += 1

		# A car passing into the opposite lane aborts and yields as soon as the player's footprint is in that lane.
		if shares_lane and int(car.passing) >= 0:
			must_stop = true

		# Caution when passing a crash in the opposite lane.
		var target := minf(cruise, _route_speed(s, direction))
		for other: Dictionary in flow:
			if other.active and float(other.accident) > 0.0 and other.direction != direction \
					and absf(float(other.s) - s) < CAUTION_RANGE:
				target = minf(target, CAUTION_SPEED)

		# Nearest obstacle in this lane: a same-direction car, or a passing car coming the other way.
		var lead_index := -1
		var lead_gap := INF
		var lead_speed := 0.0
		var oncoming_gap := INF
		for other_index in flow.size():
			if other_index == index:
				continue
			var other: Dictionary = flow[other_index]
			if not other.active or absf(float(other.x) - lateral) > LANE_TOLERANCE:
				continue
			var separation: float = (float(other.s) - s) * direction
			if separation <= 0.0 or separation >= 85.0:
				continue
			var other_size: Vector3 = Fleet.MODELS[int(other.model)][1]
			var between := separation - half_length - other_size.x * 0.5
			if other.direction == direction:
				if between < lead_gap:
					lead_gap = between
					lead_index = other_index
					lead_speed = float(other.speed)
			else:
				oncoming_gap = minf(oncoming_gap, between)

		var passing := int(car.passing)
		if passing >= 0:
			car.pass_time = float(car.pass_time) + dt
			var passed: Dictionary = flow[passing]
			var passed_size: Vector3 = Fleet.MODELS[int(passed.model)][1]
			var done: bool = not passed.active or passed.direction != direction \
				or (float(passed.s) - s) * direction < -(half_length + passed_size.x * 0.5 + 15.0)
			# Oncoming traffic appearing in the passing lane ends the pass: the car returns to its lane.
			var oncoming_near := _oncoming_in_lane(index, s, direction, lateral)
			if must_stop or done or oncoming_near or float(car.pass_time) > 16.0:
				car.passing = -1
				car.blink = 3.6
		elif not must_stop and not wants_priority and not (shares_lane and absf(s - player_s) < 150.0) and not car.hit \
				and lead_index >= 0 and lead_gap < PASS_RANGE and lead_speed > 2.0 and lead_speed < 0.85 * cruise and cruise > 9.0 \
				and _can_pass(index, s, direction, lane, half_width, lane_extent):
			car.passing = lead_index
			car.pass_time = 0.0
			car.blink = 3.6
			if absf(s - player_s) < 150.0 and horn_cooldown <= 0.0:
				horn_cooldown = 30.0
				horn_requested.emit()

		# Stops for the convoy and for passers are speed caps; cars ahead in the lane use IDM.
		var desired := maxf(0.0, target)
		if lead_index >= 0:
			desired = minf(desired, _stop_speed(lead_speed, lead_gap - 3.0))
		if player_gap < INF:
			desired = minf(desired, _stop_speed(player_speed, player_gap))
		if oncoming_gap < INF:
			desired = minf(desired, _stop_speed(0.0, oncoming_gap - 3.0))
		var accel := minf(_accel(previous_speed, desired, lead_gap, lead_speed), _track(previous_speed, desired))
		# Reaction delay before pulling away from a standstill.
		if previous_speed < 0.25 and accel > 0.0:
			if not car.launching:
				car.launching = true
				car.hold = rng.randf_range(0.4, 1.0)
			if float(car.hold) > 0.0:
				car.hold = float(car.hold) - dt
				accel = 0.0
		elif previous_speed > 1.0:
			car.launching = false

		var gap_limit := maxf(0.0, lead_gap - 3.0)
		gap_limit = minf(gap_limit, maxf(0.0, oncoming_gap - 3.0))
		gap_limit = minf(gap_limit, maxf(0.0, player_gap))
		# Within 5 cm of the standing gap a car is at rest: avoids an endless creep toward the bumper.
		var advance := 0.0 if gap_limit < 0.05 else minf(maxf(0.0, previous_speed + accel * dt) * dt, gap_limit)
		car.speed = advance / maxf(dt, 0.001)
		car.s = s + direction * advance
		car.x = move_toward(float(car.x), lateral, dt * 2.6)

		# Ningún coche se queda parado para siempre: pasados IDLE_LIMIT s sin motivo (sin jugador parado
		# delante) arranca de nuevo, o se recicla si está lejos del camión.
		car.idle = float(car.idle) + dt if float(car.speed) < 0.3 else 0.0
		if float(car.idle) > IDLE_LIMIT and minf(minf(lead_gap, oncoming_gap), player_gap) > 15.0:
			car.idle = 0.0
			if absf(s - player_s) > 90.0:
				car.active = false
				car.node.hide()
				car.respawn = _respawn_delay(s)
				continue
			car.cruise = maxf(float(car.cruise), 6.0)
			car.hold = 0.0
			car.launching = true
		var blocked := minf(minf(lead_gap, oncoming_gap), player_gap) < 15.0
		var halted := float(car.speed) < 0.3 and blocked
		car.stopped = float(car.stopped) + dt if halted else 0.0
		# A car held up behind a stopped player sounds its horn (at most one per 30 s).
		if float(car.stopped) > 4.0 and horn_cooldown <= 0.0 and player_gap < 15.0 and speed < 0.5:
			horn_cooldown = 30.0
			horn_requested.emit()
		if float(car.stopped) > 3.0:
			car.lamps.visible = blink_on
		else:
			car.lamps.visible = accel < -0.4 or halted
		if measure_clearance:
			clearance = minf(clearance, _ahead_gap(car, player_s, player_x, front, travel_direction))
		_place(car)
	return clearance

## Un coche golpeado: se oscurece (carrocería abollada), apunta al arcén y se ladea.
func _knock(car: Dictionary) -> void:
	var side := float(car.direction)
	car.knock_x = side * maxf(float(road.width_at(float(car.s))) - 0.15, 1.0)
	car.yaw_to = side * rng.randf_range(0.32, 0.62)
	car.yaw_off = 0.0
	car.roll = 0.0
	car.node.set_instance_shader_parameter("tint", Vector3(0.36, 0.34, 0.33))

## Marca el coche golpeado `index` como siniestro: se queda en la escena hasta que se lo lleva la grúa.
func make_wreck(index: int) -> void:
	if index < 0 or index >= flow.size():
		return
	var car: Dictionary = flow[index]
	car.wrecked = true
	car.carried = false
	car.accident = 240.0

## La grúa se llevó el coche (o la escena se limpia): el hueco vuelve al grupo de reposición.
func release_wreck(index: int) -> void:
	if index < 0 or index >= flow.size():
		return
	var car: Dictionary = flow[index]
	car.wrecked = false
	car.carried = false
	car.active = false
	car.accident = 0.0
	car.node.hide()
	car.respawn = _respawn_delay(float(car.s))

## Coche que sigue activo y siniestrado (la escena depende de él).
func wreck_active(index: int) -> bool:
	return index >= 0 and index < flow.size() and bool(flow[index].active) and bool(flow[index].wrecked)

## Gap to the convoy when the car is ahead of it, in the travel direction of the convoy.
func _ahead_gap(car: Dictionary, player_s: float, player_x: float, front: float, travel_direction: float) -> float:
	var s: float = car.s
	var dim: Vector3 = Fleet.MODELS[int(car.model)][1]
	var gap := (s - front) * travel_direction - dim.x * 0.5
	if (s - player_s) * travel_direction > 0.0 and gap < 80.0 and absf(float(car.x) - player_x) < dim.z * 0.5 + 1.22:
		return maxf(0.0, gap)
	return INF

## Highest speed that still allows stopping within `gap` meters behind an obstacle moving at `lead_speed`.
func _stop_speed(lead_speed: float, gap: float) -> float:
	return sqrt(maxf(0.0, lead_speed * lead_speed + 2.0 * STOP_DECEL * gap))

## Tracks a speed target with bounded acceleration and braking.
func _track(speed: float, desired: float) -> float:
	return clampf((desired - speed) * 3.0, -6.4, MAX_ACCEL)

## Intelligent Driver Model acceleration against one obstacle (INF gap means none).
## The kinematic term keeps a stopped obstacle from being approached asymptotically.
func _accel(speed: float, desired: float, gap: float, lead_speed: float) -> float:
	if desired < 0.05:
		return -COMFORT_DECEL * 2.0 if speed > 0.05 else 0.0
	var free := MAX_ACCEL * (1.0 - pow(speed / desired, 4.0))
	if gap == INF:
		return free
	var approach := speed - lead_speed
	var wanted := JAM_DISTANCE + maxf(0.0, speed * TIME_HEADWAY + speed * approach / (2.0 * sqrt(MAX_ACCEL * COMFORT_DECEL)))
	var idm := free - MAX_ACCEL * pow(wanted / maxf(gap, 0.1), 2.0)
	var kinematic := (lead_speed * lead_speed - speed * speed) / (2.0 * maxf(gap, 0.1))
	return minf(idm, kinematic)

## Oncoming car within 150 m of `s` in the lane the car is using to pass.
func _oncoming_in_lane(index: int, s: float, direction: float, lane_x: float) -> bool:
	for other_index in flow.size():
		var other: Dictionary = flow[other_index]
		if other_index != index and other.active and other.direction != direction \
				and absf(float(other.s) - s) < 150.0 and absf(float(other.x) - lane_x) < LANE_TOLERANCE:
			return true
	return false

## Overtaking needs a straight road (sampled every 50 m over 250 m), room for the opposite lane,
## and the opposite lane empty for 250 m each way.
func _can_pass(index: int, s: float, direction: float, lane: float, half_width: float, lane_extent: Vector2) -> bool:
	if _overlaps(-lane, half_width, lane_extent):
		return false
	# width_at() is the half-width of the road: the opposite lane must fit beside the car's lane.
	if road.width_at(s) < absf(lane) + half_width + 0.5:
		return false
	var heading: Vector3 = road.road_forward(s)
	var previous: Vector3 = heading
	for step in range(1, 6):
		var sample: Vector3 = road.road_forward(clampf(s + direction * PASS_CLEARANCE * step / 5.0, 0.0, road.route_length))
		if previous.dot(sample) < 0.97 or heading.dot(sample) < 0.97:
			return false
		previous = sample
	for other_index in flow.size():
		var other: Dictionary = flow[other_index]
		if other_index == index or not other.active:
			continue
		if absf(float(other.s) - s) < PASS_CLEARANCE and absf(float(other.x) + lane) < LANE_TOLERANCE:
			return false
		# Do not pull out in front of a queue or a stopped car further up the same lane.
		var separation: float = (float(other.s) - s) * direction
		if other.direction == direction and separation > 0.0 and separation < 120.0 \
				and absf(float(other.x) - lane) < LANE_TOLERANCE and float(other.speed) < 2.0:
			return false
	return true

func _overlaps(at: float, half_width: float, interval: Vector2) -> bool:
	return at + half_width + 0.26 >= interval.x and at - half_width - 0.26 <= interval.y

func _approach_gap(at: float, direction: float, half_length: float, envelope: Vector2) -> float:
	if direction > 0.0:
		return INF if at - half_length > envelope.y else envelope.x - at - half_length
	return INF if at + half_length < envelope.x else at - half_length - envelope.y

func _route_speed(offset: float, direction: float) -> float:
	var ahead := clampf(offset + direction * 14.0, 0.0, road.route_length)
	var bend: float = road.road_forward(offset).dot(road.road_forward(ahead))
	return minf(lerpf(10.0, 25.0, smoothstep(0.80, 0.995, bend)), 12.0 if road.width_at(offset) < 4.1 else 26.0)

## Average rise per meter ahead in the travel direction (positive is uphill).
func _climb(offset: float, direction: float) -> float:
	var ahead := clampf(offset + direction * 40.0, 0.0, road.route_length)
	var run := absf(ahead - offset)
	if run < 1.0:
		return 0.0
	return (road.road_point(ahead).y - road.road_point(offset).y) / run

func _lane_center(offset: float, direction: float, half_width: float) -> float:
	return direction * minf(2.56, maxf(0.72, road.width_at(offset) - half_width - 0.28))

func _valid_position(offset: float) -> bool:
	return offset >= 6.0 and offset <= road.route_length - 7.0

func _assign_model(car: Dictionary, large := false) -> void:
	var model: int
	if large:
		model = LARGE_MODELS[rng.randi_range(0, LARGE_MODELS.size() - 1)]
	else:
		model = fleet_order[fleet_cursor]
		fleet_cursor = (fleet_cursor + 1) % fleet_order.size()
	var dim: Vector3 = Fleet.MODELS[model][1]
	car.model = model
	car.node.mesh = Fleet.model_mesh(model, rng.randi_range(0, Fleet.VARIANTS - 1))
	car.lamps.mesh = Fleet.brake_lights(model)
	car.lamps.hide()
	car.indicator.mesh = Fleet.indicator_lights(model)
	car.indicator.hide()
	car.node.set_instance_shader_parameter("tint", BODY_TINTS[rng.randi_range(0, BODY_TINTS.size() - 1)])
	# Heavy vehicles (cruise up to 62 km/h) slow down on long climbs.
	var heavy := float(Fleet.MODELS[model][2]) <= 62.0
	var hill := 1.0 - clampf((_climb(car.s, car.direction) - 0.02) * 6.0, 0.0, 0.35) if heavy else 1.0
	var lane_limit := float(Fleet.MODELS[model][2]) / 3.6
	car.cruise = maxf(lane_limit * rng.randf_range(0.77, 0.91) * hill, lane_limit * MIN_CRUISE_FRAC)
	car.speed = minf(car.cruise, _route_speed(car.s, car.direction))
	car.x = _lane_center(car.s, car.direction, dim.z * 0.5)

## Delay before a slot refills: short inside towns (denser traffic), long on remote road.
## The pool size stays the same; only how soon a free slot is reused changes.
func _respawn_delay(offset: float) -> float:
	var in_town := road.has_method("_in_town") and bool(road.call("_in_town", offset))
	return rng.randf_range(0.3, 0.9) if in_town else rng.randf_range(1.0, 2.4)

func _recycle(car: Dictionary, player_s: float, player_speed: float) -> void:
	car.respawn = _respawn_delay(player_s)
	# Keep about one car per ~250 m in each lane in front of the player: fill an empty lane first.
	var ahead := _ahead_counts(player_s)
	# One opposite-lane car ahead on the open road; two near a town.
	var in_town := road.has_method("_in_town") and bool(road.call("_in_town", player_s))
	var oncoming_target := 2.0 if in_town else 1.0
	for attempt in range(6):
		var direction := float(car.direction) if attempt < 4 else -float(car.direction)
		var at := player_s - direction * rng.randf_range(340.0, 480.0)
		var own_ahead := false
		var far_ahead := false
		if attempt == 0 and ahead.x < 1.0:
			direction = 1.0
			at = player_s + rng.randf_range(320.0, 400.0)
			own_ahead = true
		elif attempt == 0 and ahead.y < oncoming_target and oncoming_cooldown <= 0.0:
			direction = -1.0
			at = player_s + rng.randf_range(260.0, 360.0)
			far_ahead = true
		if direction < 0.0 and oncoming_cooldown > 0.0:
			continue
		if not _valid_position(at) or not _spawn_clear(at, player_s) or absf(at - player_s) < SPAWN_MIN:
			continue
		var occupied := false
		for other in flow:
			if other.active and other.direction == direction and absf(float(other.s) - at) < 28.0:
				occupied = true
				break
		if occupied:
			continue
		car.active = true
		car.s = at
		car.direction = direction
		car.hit = false
		car.accident = 0.0
		car.wrecked = false
		car.carried = false
		car.yaw_to = 0.0
		car.yaw_off = 0.0
		car.roll = 0.0
		car.passing = -1
		car.pass_time = 0.0
		car.hold = 0.0
		car.launching = false
		car.stopped = 0.0
		car.idle = 0.0
		car.brake_clock = 0.0
		car.brake_timer = 0.0
		car.brake_hard = false
		car.blink = 0.0
		# Buses and trucks are preferred where they are still readable (250–400 m ahead).
		_assign_model(car, (own_ahead or far_ahead) and rng.randf() < 0.6)
		if own_ahead:
			# A car placed ahead in the player's lane moves at least as fast as the player: no instant brake assist.
			car.speed = maxf(float(car.speed), absf(player_speed))
			if rng.randf() < 0.5:
				# Slow car: 15–30 % below the player's speed, so the player closes in over about 40–90 s.
				car.cruise = maxf(absf(player_speed) * rng.randf_range(0.7, 0.85), float(car.cruise) * 0.7)
			else:
				car.cruise = maxf(float(car.cruise), absf(player_speed) + 1.0)
		if direction < 0.0:
			oncoming_cooldown = rng.randf_range(5.0, 12.0)
		_place(car)
		return

## Cars in front of the player (x: own lane, y: opposite lane) within 60–420 m.
func _ahead_counts(player_s: float) -> Vector2:
	var counts := Vector2.ZERO
	for other in flow:
		if other.active:
			var ahead_by: float = float(other.s) - player_s
			if ahead_by > 60.0 and ahead_by < 420.0:
				if float(other.direction) > 0.0:
					counts.x += 1.0
				else:
					counts.y += 1.0
	return counts

## No spawns inside the yard gate zone, nor within BASE_CLEAR of the destination stop.
func _spawn_clear(at: float, player_s: float) -> bool:
	if at < 6.0 or at > road.route_length - BASE_CLEAR:
		return false
	if absf(at - RuralYard.GATE_S) < YARD_ZONE:
		return false
	if player_s < YARD_ACTIVE_UNTIL and absf(at - RuralYard.GATE_S) < YARD_ZONE + 200.0:
		return false
	var stop = road.get("end_stop")
	return stop == null or absf(at - float(stop)) >= BASE_CLEAR

## A slow truck in the player's lane, 330–380 m ahead, with two cars queued close behind it (never near the player).
func _spawn_convoy(player_s: float) -> bool:
	var free := []
	for k in flow.size():
		if not flow[k].active:
			free.append(k)
	if free.size() < 3:
		return false
	var at := -INF
	for attempt in range(8):
		var candidate := player_s + rng.randf_range(330.0, 460.0)
		if not _valid_position(candidate) or not _spawn_clear(candidate, player_s) or absf(candidate - player_s) < SPAWN_MIN:
			continue
		var clear := true
		for other in flow:
			if other.active and other.direction > 0.0 and float(other.s) > candidate - 60.0 and float(other.s) < candidate + 40.0:
				clear = false
				break
		if clear:
			at = candidate
			break
	if at == -INF:
		return false
	convoys += 1
	last_convoy = [free[0], free[1], free[2]]
	var truck: Dictionary = flow[free[0]]
	_activate(truck, 1.0, at, true)
	truck.cruise = 9.0
	truck.speed = 9.0
	for j in range(1, 3):
		var follower: Dictionary = flow[free[j]]
		_activate(follower, 1.0, at - 22.0 * j, false)
		# One follower is a little faster than the truck and may pull out to pass it (it blinks and sounds its horn).
		follower.cruise = 12.0 if j == 1 else 9.5
		follower.speed = 9.0
	return true

func _activate(car: Dictionary, direction: float, at: float, large: bool) -> void:
	car.active = true
	car.s = at
	car.direction = direction
	car.hit = false
	car.accident = 0.0
	car.wrecked = false
	car.carried = false
	car.yaw_to = 0.0
	car.yaw_off = 0.0
	car.roll = 0.0
	car.passing = -1
	car.pass_time = 0.0
	car.hold = 0.0
	car.launching = false
	car.stopped = 0.0
	car.idle = 0.0
	car.blink = 0.0
	_assign_model(car, large)
	_place(car)

func _place(car: Dictionary) -> void:
	var node: MeshInstance3D = car.node
	var origin: Vector3 = road.road_point(car.s, car.x)
	var dim: Vector3 = Fleet.MODELS[car.model][1]
	var wheelbase := dim.x * 0.31
	var forward: Vector3 = road.road_point(float(car.s) + wheelbase, car.x)
	var backward: Vector3 = road.road_point(float(car.s) - wheelbase, car.x)
	origin.y = (forward.y + backward.y) * 0.5 + 0.03
	node.position = origin
	node.basis = Basis.looking_at((forward - backward) * float(car.direction))
	var yaw_off: float = car.yaw_off
	if yaw_off != 0.0:
		# Siniestro: girado sobre el eje vertical y ladeado sobre su eje largo.
		node.basis = node.basis.rotated(Vector3.UP, yaw_off).rotated(node.basis.z, float(car.roll))
	if not node.visible:
		node.show()
		node.reset_physics_interpolation()
