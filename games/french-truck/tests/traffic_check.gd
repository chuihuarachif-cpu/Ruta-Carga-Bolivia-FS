extends SceneTree

const Traffic = preload("res://games/french-truck/world/road_traffic.gd")
const Fleet = preload("res://games/french-truck/world/traffic_fleet.gd")
const STEP := 1.0 / 60.0

class RoadFixture extends Node3D:
	var fluid := true
	var route_length := 1800.0
	var width := 5.2
	## Bend: heading turns by `bend_angle` between bend_from and bend_to.
	## The optional counter-bend turns back by the same angle, forming an S.
	var bend_from := INF
	var bend_to := INF
	var bend_angle := 0.45
	var counter_from := INF
	var counter_to := INF
	## Town span (route offsets) used by road_traffic to shorten respawn delays.
	var town := Vector2(INF, -INF)

	func width_at(_offset: float) -> float:
		return width

	func _heading(offset: float) -> float:
		if offset >= bend_from and offset < bend_to:
			return bend_angle
		if offset >= counter_from and offset < counter_to:
			return -bend_angle
		return 0.0

	func road_forward(offset: float) -> Vector3:
		var heading := _heading(offset)
		return Vector3(sin(heading), 0.0, -cos(heading))

	func _in_town(offset: float) -> bool:
		return offset >= town.x and offset <= town.y

	func road_point(offset: float, lateral := 0.0) -> Vector3:
		return Vector3(lateral, offset * 0.07, -offset)

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_check_meshes()
	_check_lane_change()
	_check_turn()
	_check_convoy()
	_check_recycle()
	_check_never_idle()
	_check_queue()
	_check_crossing()
	_check_collision()
	_check_overtake_clear()
	_check_overtake_blocked()
	_check_overtake_curves()
	_check_overtake_narrow()
	_check_overtake_abort()
	_check_respawn_towns()
	_check_tints()
	_check_cpu()
	_check_density()
	_check_base_clear()
	_check_pop_in()
	_check_stopped_player()
	_check_fault()
	_check_fault_braking()
	_check_convoy_queue()
	_check_blink_horn()
	_check_oncoming_passes()
	_check_brake_lamps()
	for failure in failures:
		push_error(failure)
	print("TRAFFIC CHECK: %s (%d errors)" % ["PASS" if failures.is_empty() else "FAIL", failures.size()])
	quit(0 if failures.is_empty() else 1)

func _check_meshes() -> void:
	_check(Fleet.MODELS.size() == 20, "20 vehicle types")
	var unique := {}
	var material := Fleet.model_mesh(0).surface_get_material(0)
	var maximum := 0
	var contact := 0.0
	for model in Fleet.MODELS.size():
		var mesh := Fleet.model_mesh(model)
		var arrays := mesh.surface_get_arrays(0)
		maximum = maxi(maximum, arrays[Mesh.ARRAY_INDEX].size() / 3)
		contact = maxf(contact, absf(mesh.get_aabb().position.y))
		unique[hash(arrays[Mesh.ARRAY_VERTEX])] = true
		_check(mesh == Fleet.model_mesh(model) and mesh.get_surface_count() == 1
			and mesh.surface_get_material(0) == material, "cached geometry and paint material")
	_check(unique.size() == 20 and maximum <= 1900, "distinct models within the mobile triangle budget")
	_check(contact < 0.006, "all wheel meshes reach the road")
	print("TRAFFIC FLEET: %d models / %d max triangles / %.4f m wheel contact" % [unique.size(), maximum, contact])

func _fixture(width := 5.2, setup := {}) -> Traffic:
	var road := RoadFixture.new()
	road.width = width
	for key in setup:
		road.set(key, setup[key])
	root.add_child(road)
	var traffic := Traffic.new()
	road.add_child(traffic)
	traffic.build(road, 600.0, 200)
	_check(traffic.flow.size() == (14 if setup.get("fluid", true) == false else 8), "eight traffic slots in fluid mode, fourteen in detailed")
	for car in traffic.flow:
		car.active = false
		car.respawn = 60.0
	return traffic

func _at(traffic: Traffic, index: int, offset: float, direction: float, speed: float) -> Dictionary:
	var car := traffic.flow[index]
	car.active = true
	car.s = offset
	car.direction = direction
	car.x = direction * 2.56
	car.speed = speed
	car.cruise = 17.0
	return car

func _check_lane_change() -> void:
	var traffic := _fixture()
	var oncoming := _at(traffic, 0, 638.0, -1.0, 16.0)
	var env := Vector2(595, 605)
	traffic.update(STEP, 600, 2.56, 5.0, -1, env, Vector2(1.26, 3.86))
	_check(traffic.yielded == 1, "indicators trigger priority on the lane being entered")
	for i in 240:
		traffic.update(STEP, 600, 1.3, 4.0, 0, env, Vector2(0.0, 2.6), Vector2(0.98, -0.20), -2.0)
	var dim: Vector3 = Fleet.MODELS[oncoming.model][1]
	var gap: float = oncoming.s - dim.x * 0.5 - env.y
	_check(absf(oncoming.speed) < 0.02 and gap >= 7.9 and bool(oncoming.lamps.visible),
		"lane change without a signal leaves clearance and stops approaching traffic")
	traffic.road.free()

func _check_turn() -> void:
	var traffic := _fixture()
	var oncoming := _at(traffic, 0, 643.0, -1.0, 15.0)
	var following := _at(traffic, 1, 558.0, 1.0, 16.0)
	var queued := _at(traffic, 2, 532.0, 1.0, 17.0)
	var envelope := Vector2(595, 605)
	for i in 480:
		traffic.update(STEP, 600, 0.6, 5.0, 0, envelope, Vector2(-3.5, 4.7), Vector2(0.0, -1.0), -2.7, 0.59)
	_check(traffic.yielded == 3 and oncoming.speed < 0.02 and following.speed < 0.02,
		"both approaches stop for a perpendicular tractor and wait during the U-turn")
	var front_size: Vector3 = Fleet.MODELS[following.model][1]
	var queue_size: Vector3 = Fleet.MODELS[queued.model][1]
	var headway: float = following.s - queued.s - (front_size.x + queue_size.x) * 0.5
	_check(queued.speed < 0.02 and headway >= 3.0, "traffic queues behind the first yielding vehicle")
	for i in 360:
		traffic.update(STEP, 600, -2.56, 11.0, 0, envelope, Vector2(-3.86, -1.26), Vector2.LEFT)
	_check(following.speed > 5.0, "traffic resumes once the maneuver clears its lane")
	traffic.road.free()

func _check_convoy() -> void:
	var traffic := _fixture()
	var follower := _at(traffic, 0, 533.0, 1.0, 14.0)
	var oncoming := _at(traffic, 1, 635.0, -1.0, 14.0)
	var dim: Vector3 = Fleet.MODELS[follower.model][1]
	for i in 240:
		traffic.update(STEP, 600, 2.56, 0.0, 0, Vector2(558, 605), Vector2(1.26, 3.86))
	_check(follower.speed < 0.02 and follower.s + dim.x * 0.5 < 553.0,
		"following vehicle stops behind the last trailer of the convoy")
	_check(oncoming.s < 600.0, "ordinary traffic flows in the unaffected lane")
	var reversed := _at(traffic, 1, 575.0, -1.0, 6.0)
	_check(traffic.update(STEP, 600, -2.56, 10.0, 0, Vector2(595, 605), Vector2(-3.86, -1.26), Vector2.LEFT) < 45.0
		and reversed.s < 575.0, "clearance is measured ahead when driving in the opposite direction")
	traffic.road.free()

func _check_recycle() -> void:
	var traffic := _fixture()
	var spawned := {}
	var car := _at(traffic, 0, 300.0, 1.0, 0.0)
	# The cycle holds 23 entries (buses, minibuses and micros repeated), so 60 spawns cover all 20 models.
	for i in 60:
		car.active = false
		car.respawn = 0.0
		traffic.update(STEP, 780, 0.0, 0.0, 0, Vector2(775, 785), Vector2(-1.0, 1.0))
		if car.active:
			spawned[car.model] = true
	_check(spawned.size() == 20, "recycling vehicles rotates all 20 models through the fixed pool")
	traffic.road.free()

## Bumper-to-bumper gap between a car and the one in front of it (both heading +1).
func _bumper_gap(front: Dictionary, rear: Dictionary) -> float:
	var front_size: Vector3 = Fleet.MODELS[front.model][1]
	var rear_size: Vector3 = Fleet.MODELS[rear.model][1]
	return (float(front.s) - float(rear.s)) - (front_size.x + rear_size.x) * 0.5

## Regresión: ningún coche se queda parado para siempre (no hay semáforos) ni nace pegado al camión.
func _check_never_idle() -> void:
	var road := RoadFixture.new()
	road.width = 5.2
	root.add_child(road)
	var traffic := Traffic.new()
	road.add_child(traffic)
	traffic.build(road, 600.0, 200)
	for car in traffic.flow:
		if car.active:
			_check(absf(float(car.s) - 600.0) >= 40.0, "ningún coche inicial a menos de 40 m del camión")
	# Un coche parado (sin accidente) 9 m delante, en el carril del jugador parado: debe arrancar solo.
	for car in traffic.flow:
		car.active = false
		car.respawn = 600.0
	var lone := _at(traffic, 0, 616.0, 1.0, 0.0)
	lone.cruise = 0.0
	lone.hit = false
	var worst := 0.0
	var idle := 0.0
	var player_s := 600.0
	for i in int(60.0 / STEP):
		var moving := i > int(20.0 / STEP)
		var player_speed := 6.0 if moving else 0.0
		player_s += player_speed * STEP
		traffic.update(STEP, player_s, 2.56, player_speed, 0, Vector2(player_s - 4.0, player_s + 4.0), Vector2(1.26, 3.86))
		for car in traffic.flow:
			if car.active and float(car.accident) <= 0.0 and float(car.speed) < 0.3 and (not moving and float(car.s) > player_s):
				idle += STEP
			elif not moving:
				idle = 0.0
		worst = maxf(worst, idle)
	_check(worst < 8.0, "coche parado delante del jugador parado arranca en menos de 8 s (%.1f s)" % worst)
	var stuck := 0.0
	var longest := 0.0
	for car in traffic.flow:
		car.respawn = 0.1
	for i in int(120.0 / STEP):
		player_s += 6.0 * STEP
		traffic.update(STEP, player_s, 2.56, 6.0, 0, Vector2(player_s - 4.0, player_s + 4.0), Vector2(1.26, 3.86))
		var any := false
		for car in traffic.flow:
			if car.active and float(car.accident) <= 0.0 and float(car.speed) < 0.3 and absf(float(car.s) - player_s) > 30.0:
				any = true
		stuck = stuck + STEP if any else 0.0
		longest = maxf(longest, stuck)
	_check(longest < 8.0, "ningún coche permanece parado más de 8 s con el jugador en marcha (%.1f s)" % longest)
	road.free()


func _check_queue() -> void:
	var traffic := _fixture()
	var broken := _at(traffic, 0, 640.0, 1.0, 0.0)
	broken.cruise = 0.0
	broken.hit = true
	broken.accident = 1000.0
	var first := _at(traffic, 1, 600.0, 1.0, 8.0)
	var second := _at(traffic, 2, 572.0, 1.0, 8.0)
	var worst := INF
	for i in 1200:
		traffic.update(STEP, 800, 0.0, 0.0, 0, Vector2(795, 805), Vector2(-1.0, 1.0))
		worst = minf(worst, minf(_bumper_gap(broken, first), _bumper_gap(first, second)))
	_check(worst >= -0.01, "no car passes through the vehicle in front of it while queuing")
	_check(first.speed < 0.05 and second.speed < 0.05, "queue stops behind a broken-down vehicle")
	_check(_bumper_gap(broken, first) >= 0.0 and float(first.stopped) > 3.0,
		"stopped queue head keeps its gap and switches to hazard lights after 3 s")
	traffic.road.free()

func _check_crossing() -> void:
	var traffic := _fixture()
	var oncoming := _at(traffic, 0, 650.0, -1.0, 15.0)
	var worst := INF
	for i in 300:
		traffic.update(STEP, 600, 0.0, 0.0, 0, Vector2(595, 605), Vector2(-3.86, 1.26), Vector2.RIGHT, 1.5)
		worst = minf(worst, oncoming.s - Fleet.MODELS[oncoming.model][1].x * 0.5 - 605.0)
	_check(oncoming.speed < 0.05 and worst >= 7.9,
		"oncoming car waits while the convoy crosses its lane and never reaches the convoy")
	for i in 360:
		traffic.update(STEP, 600, 2.56, 0.0, 0, Vector2(595, 605), Vector2(1.26, 3.86))
	_check(oncoming.speed > 3.0, "oncoming car resumes once the convoy is back in its own lane")
	traffic.road.free()

func _check_collision() -> void:
	var traffic := _fixture()
	var struck := _at(traffic, 0, 600.0, 1.0, 0.0)
	var behind := _at(traffic, 1, 578.0, 1.0, 14.0)
	var impacts := []
	traffic.collided.connect(func(speed: float, _at_fault: bool) -> void: impacts.append(speed))
	traffic.update(STEP, 600, 2.56, 0.0, 0, Vector2(596, 604), Vector2(1.26, 3.86))
	_check(traffic.collisions == 1 and impacts.size() == 1 and traffic.last_collision.get("car") == 0,
		"contact with the convoy is reported once through collided and last_collision")
	_check(float(struck.accident) > 9.0 and float(struck.accident) <= 20.0 and struck.speed < 0.01,
		"struck car stops for 10 to 20 s")
	var worst := INF
	for i in 600:
		traffic.update(STEP, 600, 2.56, 0.0, 0, Vector2(596, 604), Vector2(1.26, 3.86))
		worst = minf(worst, _bumper_gap(struck, behind))
	_check(worst >= -0.01 and behind.speed < 0.05,
		"traffic behind the accident queues up and never drives through it")
	_check(traffic.collisions == 1, "a car already struck is not counted again")
	traffic.road.free()

func _check_overtake_clear() -> void:
	var traffic := _fixture(5.2)
	var truck := _at(traffic, 0, 640.0, 1.0, 6.0)
	truck.cruise = 6.0
	var car := _at(traffic, 1, 610.0, 1.0, 16.0)
	var passed := false
	for i in 900:
		traffic.update(STEP, 800, 0.0, 0.0, 0, Vector2(795, 805), Vector2(-1.0, 1.0))
		passed = passed or int(car.passing) >= 0
	_check(passed and car.s > truck.s, "car overtakes a slow truck when the opposite lane is clear")
	_check(int(car.passing) == -1 and float(car.x) > 1.0, "overtaking car returns to its own lane")
	traffic.road.free()

func _check_overtake_blocked() -> void:
	var traffic := _fixture(5.2)
	var truck := _at(traffic, 0, 640.0, 1.0, 6.0)
	truck.cruise = 6.0
	var car := _at(traffic, 1, 610.0, 1.0, 16.0)
	_at(traffic, 2, 700.0, -1.0, 12.0)
	var passed := false
	var worst := INF
	for i in 360:
		traffic.update(STEP, 800, 0.0, 0.0, 0, Vector2(795, 805), Vector2(-1.0, 1.0))
		passed = passed or int(car.passing) >= 0
		worst = minf(worst, _bumper_gap(truck, car))
	_check(not passed and worst >= -0.01, "car waits behind the truck while oncoming traffic is within 250 m")
	traffic.road.free()

## Overtaking scenario: slow truck at 640 m, faster car at 610 m, opposite lane empty.
func _pass_attempt(traffic: Traffic, ticks: int) -> bool:
	var truck := _at(traffic, 0, 640.0, 1.0, 6.0)
	truck.cruise = 6.0
	var car := _at(traffic, 1, 610.0, 1.0, 16.0)
	var passed := false
	for i in ticks:
		traffic.update(STEP, 800, 0.0, 0.0, 0, Vector2(795, 805), Vector2(-1.0, 1.0))
		passed = passed or int(car.passing) >= 0
	return passed

func _check_overtake_curves() -> void:
	# Bends are 60 m or longer: the 50 m sampling grid cannot skip over them.
	_check(not _pass_attempt(_fixture(5.2, {"bend_from": 700.0, "bend_to": 760.0}), 600),
		"no overtaking when a bend lies within 250 m ahead")
	_check(not _pass_attempt(_fixture(5.2, {"bend_from": 705.0, "bend_to": 765.0,
			"counter_from": 765.0, "counter_to": 825.0}), 600),
		"no overtaking on an S bend that returns to the original heading")
	_check(_pass_attempt(_fixture(5.2, {"bend_from": 1500.0, "bend_to": 1520.0}), 900),
		"a bend beyond 250 m does not block overtaking")

func _check_overtake_narrow() -> void:
	_check(not _pass_attempt(_fixture(2.3), 600), "no overtaking on a cliff section without room for the opposite lane")
	_check(_pass_attempt(_fixture(5.2 * 0.917), 900), "overtaking allowed on the narrowed road section")

func _check_overtake_abort() -> void:
	var traffic := _fixture(5.2)
	var truck := _at(traffic, 0, 640.0, 1.0, 6.0)
	truck.cruise = 6.0
	var car := _at(traffic, 1, 610.0, 1.0, 16.0)
	var started := false
	for i in 600:
		traffic.update(STEP, 800, 0.0, 0.0, 0, Vector2(795, 805), Vector2(-1.0, 1.0))
		if int(car.passing) >= 0:
			started = true
			break
	_check(started, "overtake starts before the oncoming car appears")
	var oncoming := _at(traffic, 2, float(car.s) + 100.0, -1.0, 14.0)
	var aborted := false
	var overlap := false
	for i in 240:
		traffic.update(STEP, 800, 0.0, 0.0, 0, Vector2(795, 805), Vector2(-1.0, 1.0))
		aborted = aborted or int(car.passing) == -1
		overlap = overlap or _overlapping(car, oncoming) or _overlapping(car, truck)
	_check(aborted, "oncoming car in the passing lane aborts the overtake")
	_check(not overlap, "aborted overtake never overlaps the oncoming car or the truck")
	traffic.road.free()

func _overlapping(a: Dictionary, b: Dictionary) -> bool:
	var a_size: Vector3 = Fleet.MODELS[a.model][1]
	var b_size: Vector3 = Fleet.MODELS[b.model][1]
	var across := absf(float(a.x) - float(b.x)) < (a_size.z + b_size.z) * 0.5
	var along := absf(float(a.s) - float(b.s)) < (a_size.x + b_size.x) * 0.5
	return across and along

func _check_respawn_towns() -> void:
	var traffic := _fixture(5.2, {"town": Vector2(600.0, 700.0)})
	var car := _at(traffic, 0, 650.0, 1.0, 10.0)
	var town_delays: Array[float] = []
	var remote_delays: Array[float] = []
	for trial in 20:
		for spot in [650.0, 300.0]:
			car.active = true
			car.s = spot
			traffic.update(STEP, spot + 560.0, 0.0, 0.0, 0, Vector2(spot + 555.0, spot + 565.0), Vector2(-1.0, 1.0))
			if spot == 650.0:
				town_delays.append(float(car.respawn))
			else:
				remote_delays.append(float(car.respawn))
	var town_max: float = town_delays.max()
	var remote_min: float = remote_delays.min()
	_check(town_max <= 0.9 and remote_min >= 1.0, "slots refill sooner inside towns than on remote road")
	traffic.road.free()

## About one car per 250 m in front of the player in each lane (own and opposite), once traffic has settled.
func _check_density() -> void:
	var traffic := _fixture(5.2, {"fluid": false})
	for car in traffic.flow:
		car.respawn = 0.0
	var player_s := 800.0
	var samples := 0
	var own := 0
	var opposite := 0
	for i in 1500:
		player_s += 15.0 * STEP
		traffic.update(STEP, player_s, 0.0, 15.0, 0, Vector2(player_s - 4.0, player_s + 4.0), Vector2(-1.0, 1.0))
		if i >= 300 and i % 30 == 0:
			var counts: Vector2 = traffic._ahead_counts(player_s)
			samples += 1
			if counts.x >= 1.0:
				own += 1
			if counts.y >= 1.0:
				opposite += 1
	var own_share := float(own) / float(samples)
	var opposite_share := float(opposite) / float(samples)
	print("TRAFFIC DENSITY own lane ahead %.0f %%, opposite lane ahead %.0f %% of samples" % [own_share * 100.0, opposite_share * 100.0])
	_check(own_share >= 0.8, "the player's lane has a car in front most of the time (about one per 250 m)")
	_check(opposite_share >= 0.3, "the opposite lane has a car ahead about every 10–25 s pass (rhythm, not a convoy)")
	traffic.road.free()

## Yard gate: with the player at 20–80 m, no car is removed within 200 m of the player, and nothing spawns in the gate zone.
func _check_base_clear() -> void:
	var traffic := _fixture(5.2, {"fluid": false})
	var was := []
	for car in traffic.flow:
		was.append(car.active)
	var removed_near := 0
	var spawned_in_zone := 0
	for i in 600:
		var player_s := 20.0 + float(i % 60)
		for car in traffic.flow:
			if not car.active:
				car.respawn = 0.0
		traffic.update(STEP, player_s, 0.0, 10.0, 0, Vector2(player_s - 4.0, player_s + 4.0), Vector2(-1.0, 1.0))
		for k in traffic.flow.size():
			var car: Dictionary = traffic.flow[k]
			if bool(was[k]) and not car.active and absf(float(car.s) - player_s) < 200.0:
				removed_near += 1
			if car.active and not bool(was[k]) and absf(float(car.s) - 62.0) < 50.0:
				spawned_in_zone += 1
			was[k] = car.active
	_check(removed_near == 0, "no car is removed within 200 m of the player near the yard gate")
	_check(spawned_in_zone == 0, "nothing spawns in the yard gate zone while the player is near")
	traffic.road.free()

## Oncoming passes at a human rhythm: one pass every 10–25 s on the open road, so 3 to 9 in a 90 s drive at 15 m/s.
## An endless convoy (one pass every 3–5 s) fails the ceiling.
func _check_oncoming_passes() -> void:
	var traffic := _fixture(5.2, {"fluid": false})
	for car in traffic.flow:
		car.respawn = 0.0
	var player_s := 800.0
	var last := []
	for car in traffic.flow:
		last.append(float(car.s) - player_s)
	var passes := 0
	var large_passes := 0
	for i in 5400:
		player_s += 15.0 * STEP
		traffic.update(STEP, player_s, 0.0, 15.0, 0, Vector2(player_s - 4.0, player_s + 4.0), Vector2(-1.0, 1.0))
		for k in traffic.flow.size():
			var car: Dictionary = traffic.flow[k]
			var offset := float(car.s) - player_s
			if car.active and int(car.direction) < 0 and float(last[k]) > 0.0 and offset <= 0.0:
				passes += 1
				var model: int = int(car.model)
				if model in [Fleet.Style.COACH, Fleet.Style.TRUFI, Fleet.Style.MICRO, Fleet.Style.SEMI, Fleet.Style.TANKER, Fleet.Style.DUMP, Fleet.Style.STAKES]:
					large_passes += 1
			last[k] = offset if car.active else -INF
	print("TRAFFIC PASSES oncoming within 40 m: %d in 90 s (%d large)" % [passes, large_passes])
	_check(passes >= 3 and passes <= 9, "oncoming passes arrive every 10–25 s: between 3 and 9 in 90 s")
	traffic.road.free()

## A player stopped in its lane for 60 s with traffic around it: traffic yields and never collides.
func _check_stopped_player() -> void:
	var traffic := _fixture(5.2, {"fluid": false})
	var hits := []
	traffic.collided.connect(func(speed: float, at_fault: bool) -> void: hits.append(at_fault))
	for i in 3600:
		traffic.update(STEP, 600.0, 2.56, 0.0, 0, Vector2(596, 604), Vector2(1.26, 3.86))
	_check(hits.is_empty(), "traffic never collides with a player stopped in its lane for 60 s")
	traffic.road.free()

## Fault: rear-ending a stopped car fines the player; a car rear-ending a stopped player is not the player's fault.
func _check_fault() -> void:
	var verdicts := []
	var rear_end := _fixture(5.2, {"fluid": false})
	rear_end.collided.connect(func(speed: float, at_fault: bool) -> void: verdicts.append(at_fault))
	var stopped := _at(rear_end, 0, 606.0, 1.0, 0.0)
	stopped.cruise = 0.0
	rear_end.update(STEP, 600.0, 2.56, 4.0, 0, Vector2(596, 604), Vector2(1.26, 3.86))
	_check(verdicts.size() == 1 and bool(verdicts[0]), "rear-ending a stopped car is the player's fault")
	rear_end.road.free()
	var rear := []
	var struck := _fixture(5.2, {"fluid": false})
	struck.collided.connect(func(speed: float, at_fault: bool) -> void: rear.append(at_fault))
	var behind := _at(struck, 0, 598.0, 1.0, 12.0)
	behind.cruise = 12.0
	struck.update(STEP, 600.0, 2.56, 0.0, 0, Vector2(596, 604), Vector2(1.26, 3.86))
	_check(rear.size() == 1 and not bool(rear[0]), "a car that rear-ends a stopped player is not the player's fault")
	_check(is_equal_approx(float(struck.last_collision.impact), 12.0), "un camión parado recibe el impacto a la velocidad del coche")
	struck.road.free()
	var reversing := _fixture(5.2, {"fluid": false})
	_at(reversing, 0, 597.0, -1.0, 3.0)
	reversing.update(STEP, 600.0, -2.56, -5.0, 0, Vector2(596, 604), Vector2(-3.86, -1.26))
	_check(is_equal_approx(float(reversing.last_collision.get("impact", 0.0)), 2.0)
		and is_equal_approx(float(reversing.last_collision.get("npc_along", 0.0)), -3.0),
		"la marcha atrás mide la velocidad relativa y conserva el signo del eje")
	reversing.road.free()

## Fault cases: an NPC braking hard in front is not hit by fault of the player; a player crossing into the NPC's lane is.
func _check_fault_braking() -> void:
	var traffic := _fixture(5.2, {"fluid": false})
	var verdicts := []
	traffic.collided.connect(func(speed: float, at_fault: bool) -> void: verdicts.append(at_fault))
	var leader := _at(traffic, 0, 620.0, 1.0, 12.0)
	leader.cruise = 0.0
	for i in 60:
		traffic.update(STEP, 600.0, 2.56, 0.0, 0, Vector2(596, 604), Vector2(1.26, 3.86))
	var braked := bool(leader.brake_hard)
	leader.s = 606.0
	traffic.update(STEP, 600.0, 2.56, 4.0, 0, Vector2(596, 604), Vector2(1.26, 3.86))
	_check(braked and verdicts.size() == 1 and not bool(verdicts[0]), "an NPC braking hard ahead is not the player's fault when rear-ended")
	traffic.road.free()
	var oncoming_hit := []
	var head := _fixture(5.2, {"fluid": false})
	head.collided.connect(func(speed: float, at_fault: bool) -> void: oncoming_hit.append(at_fault))
	var oncoming := _at(head, 0, 606.0, -1.0, 12.0)
	oncoming.cruise = 12.0
	head.update(STEP, 600.0, -0.8, 4.0, 0, Vector2(596, 604), Vector2(-2.1, 0.5))
	_check(oncoming_hit.size() == 1 and bool(oncoming_hit[0]), "the player moving into the oncoming car's lane is at fault")
	head.road.free()

## Every few km a slow truck with two cars queued behind it appears ahead in the player's lane (never close to the player).
func _check_convoy_queue() -> void:
	var traffic := _fixture(5.2, {"fluid": false, "route_length": 6000.0})
	var player_s := 600.0
	var best := 0
	var closest := INF
	var was := []
	for car in traffic.flow:
		was.append(car.active)
	for i in 15600:
		player_s += 15.0 * STEP
		traffic.update(STEP, player_s, 2.56, 15.0, 0, Vector2(player_s - 4.0, player_s + 4.0), Vector2(1.26, 3.86))
		var near := 0
		for k in traffic.flow.size():
			var car: Dictionary = traffic.flow[k]
			if car.active and int(car.direction) > 0:
				# Distance at which a slow truck (cruise 9 m/s) appears.
				if not bool(was[k]) and absf(float(car.cruise) - 9.0) < 0.01:
					closest = minf(closest, float(car.s) - player_s)
			was[k] = car.active
		# The convoy itself: truck and its two followers, all ahead of the player and within 120 m.
		for k in traffic.last_convoy:
			var member: Dictionary = traffic.flow[k]
			if member.active and float(member.s) - player_s > 0.0 and float(member.s) - player_s < 120.0:
				near += 1
		best = maxi(best, near)
	print("TRAFFIC CONVOYS %d in 4 km, up to %d vehicles within 120 m, slow truck appears at %.0f m ahead" % [traffic.convoys, best, closest])
	_check(traffic.convoys >= 1, "a slow truck with its queue appears every few km (at least one in 4 km)")
	_check(best >= 3, "a queue of three vehicles is seen within 120 m of the player")
	_check(closest >= 250.0 and closest < INF, "the slow truck appears at 250 m or more from the player")
	traffic.road.free()

## Turn signal blinks while a car moves out to overtake and back; a horn sounds once when it passes close by.
func _check_blink_horn() -> void:
	var traffic := _fixture(5.2)
	var horns := []
	traffic.horn_requested.connect(func() -> void: horns.append(true))
	var truck := _at(traffic, 0, 690.0, 1.0, 6.0)
	truck.cruise = 6.0
	var car := _at(traffic, 1, 660.0, 1.0, 16.0)
	var passed := false
	var blinking_out := false
	var blinking_back := false
	var was_passing := false
	for i in 900:
		traffic.update(STEP, 800.0, 0.0, 15.0, 0, Vector2(795, 805), Vector2(-1.0, 1.0))
		var passing := int(car.passing) >= 0
		if passing and not was_passing:
			passed = true
			blinking_out = float(car.blink) > 0.0
		if was_passing and not passing:
			blinking_back = float(car.blink) > 0.0
		was_passing = passing
	_check(passed and blinking_out, "turn signal starts blinking when the car moves out to overtake")
	_check(blinking_back, "turn signal blinks again when the car returns to its lane")
	_check(horns.size() == 1, "a horn sounds once for an overtake right next to the player (at most one per 30 s)")
	traffic.road.free()

## No vehicle appears closer than 200 m to the player, and cars placed ahead in the player's lane are as fast as the player.
func _check_pop_in() -> void:
	var traffic := _fixture(5.2, {"fluid": false})
	for car in traffic.flow:
		car.respawn = 0.0
	var player_s := 800.0
	var was_active := []
	for car in traffic.flow:
		was_active.append(car.active)
	var closest := INF
	var own_lane_speed := INF
	for i in 1500:
		player_s += 15.0 * STEP
		traffic.update(STEP, player_s, 0.0, 15.0, 0, Vector2(player_s - 4.0, player_s + 4.0), Vector2(-1.0, 1.0))
		for k in traffic.flow.size():
			var car: Dictionary = traffic.flow[k]
			if car.active and not bool(was_active[k]):
				var distance := absf(float(car.s) - player_s)
				closest = minf(closest, distance)
				if float(car.direction) > 0.0 and float(car.s) > player_s:
					own_lane_speed = minf(own_lane_speed, float(car.speed))
			was_active[k] = car.active
	print("TRAFFIC POP-IN closest spawn %.0f m, slowest own-lane car placed ahead %.1f m/s" % [closest, own_lane_speed])
	_check(closest >= 200.0, "no vehicle appears closer than 200 m to the player")
	_check(own_lane_speed >= 14.9 or own_lane_speed == INF, "a car placed ahead in the player's lane is not slower than the player")
	traffic.road.free()

## Brake lights come on when a car brakes behind a stopped vehicle.
func _check_brake_lamps() -> void:
	var traffic := _fixture()
	var broken := _at(traffic, 0, 640.0, 1.0, 0.0)
	broken.cruise = 0.0
	broken.hit = true
	broken.accident = 1000.0
	var follower := _at(traffic, 1, 600.0, 1.0, 14.0)
	var lit := false
	for i in 120:
		traffic.update(STEP, 800, 0.0, 0.0, 0, Vector2(795, 805), Vector2(-1.0, 1.0))
		lit = lit or (follower.lamps.visible and follower.speed > 2.0)
	_check(lit, "brake lights come on while a car brakes toward a stopped vehicle")
	traffic.road.free()

## CPU cost of one traffic update (detailed quality, 11 slots, player driving 15 m/s).
## Printed for comparison between builds; a p95 more than 20 % above the previous build is a regression.
func _check_cpu() -> void:
	var traffic := _fixture(5.2, {"fluid": false})
	for car in traffic.flow:
		car.respawn = 0.0
	var samples := PackedFloat64Array()
	var player_s := 800.0
	for i in 900:
		player_s += 15.0 * STEP
		var started := Time.get_ticks_usec()
		traffic.update(STEP, player_s, 0.0, 15.0, 0, Vector2(player_s - 4.0, player_s + 4.0), Vector2(-1.0, 1.0))
		samples.append(float(Time.get_ticks_usec() - started))
	samples.sort()
	var p95 := samples[int(samples.size() * 0.95)]
	print("TRAFFIC CPU p95 %.1f us per update over %d ticks" % [p95, samples.size()])
	_check(p95 < 2000.0, "p95 of one traffic update stays under 2 ms (generous: a loaded machine must not fail it)")
	traffic.road.free()

## Each car gets a body tint through its instance parameter: no extra mesh or material per car.
func _check_tints() -> void:
	var traffic := _fixture(5.2)
	var tints := {}
	for car in traffic.flow:
		if car.model >= 0:
			tints[str(car.node.get_instance_shader_parameter("tint"))] = true
	_check(tints.size() >= 3, "body tints vary per instance (at least three distinct tints among the fleet)")
	traffic.road.free()

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)
