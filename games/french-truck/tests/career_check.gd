extends SceneTree

const ENTRY = preload("res://games/french-truck/Prototype.tscn")
const Delivery = preload("res://games/french-truck/delivery.gd")
const TruckView = preload("res://games/french-truck/vehicles/truck_view.gd")
const BoliviaRoute = preload("res://games/french-truck/world/bolivia_route.gd")
const Career = preload("res://games/french-truck/career/haul_career.gd")
const STEP := 1.0 / 60.0

var failures: Array[String] = []
var assertions := 0
var driving_costs: PackedFloat32Array = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = Vector2i(1280, 720)
	var host := ENTRY.instantiate()
	root.add_child(host)
	await process_frame
	var game: Delivery = host.get_node("RutaDeCarga")
	game.set_physics_process(false)
	# This suite exercises the previous yard and haul flow, not the new first-person entrance.
	# Seed the legacy fixture explicitly so the existing route regressions remain useful.
	game.startup.free()
	game.startup = null
	game.ui.root.show()
	game._preview_house(0)
	game.ui.choose_home(game.career.house_list(), game.career.graph.houses, Career.HOUSE_STYLES, Career.HOUSE_DESCRIPTIONS)
	_check(game.ui.home_panel.visible and game.career.house_list().size() == 9, "legacy permanent home selection")
	_check(game.ui.map_view.provinces.size() == 112, "112 administrative province records")
	_check(game.career.graph.roads.size() >= 90 and game.career.graph.places.size() >= 70, "interconnected road data")
	_check(game.career.trailers.size() == 10 and game.vehicles.size() == 11, "31 available garage assets")
	game.ui.house_preview.emit(1)
	_check(game.garage_set.get_child_count() > 5 and not is_instance_valid(game.truck), "house preview without equipment")
	game.ui.home_selected.emit(0, 1)
	await process_frame
	await process_frame
	_check(game.career.data.home == "san_lorenzo" and game.career.at_home() and not game.ui.home_panel.visible
		and game.career.data.house_style == 1, "San Lorenzo and brick house are saved as the only home")
	game.ui.home_selected.emit(4, 0)
	_check(game.career.data.home == "san_lorenzo", "home cannot move")
	_check(game.ui.offer_heading.visible and game.ui.work_note.visible and not game.ui.depart.visible and game.truck == null,
		"initial spawn displays jobs and an empty driveway")
	game.ui.dispatch.emit()
	await process_frame
	await process_frame
	await process_frame
	_check(game.phase == Delivery.Phase.GARAGE and game.career.data.active.is_empty(), "dispatch requires rented equipment")
	_check(game.bolivianos == Career.START_BALANCE and game.career.data.slots == 2 and game.career.data.owned.is_empty(), "rental start")
	var original_money := game.bolivianos
	game.ui.menu_changed.emit("rent")
	_check(game.ui.rental_confirm.visible and not game.ui.depart.visible, "separate rental menu")
	game.ui.fleet_requested.emit("truck")
	_check(game.career.data.owned.is_empty() and game.bolivianos == original_money, "unaffordable purchase cannot debit")
	for key in game.career.graph.houses:
		_check(not game.career.route_between(key, "san_lorenzo" if key != "san_lorenzo" else "porvenir").is_empty(),
			"all homes connect to the national graph")
	for i in game.career.trailers.size():
		var rig := TruckView.new()
		root.add_child(rig)
		var trip: Dictionary = game.career.offers(game.vehicles[game.selected_vehicle], true, i, 0, 1)[0]
		rig.build(true, trip.body, game.vehicles[game.selected_vehicle], true, trip)
		_check(rig.attached and rig.trailer_layout.size() == game.career.trailers[i].axles.size() * 2
			and is_equal_approx(rig.trailer_rear, float(game.career.trailers[i].rear)), "pack geometry and axles %d" % (i + 1))
		rig.free()
	game.ui.trailer_selected.emit(2)
	var short_index := _offer(game, "tarija", false)
	game.ui.contract_selected.emit(short_index)
	var single_pay: int = int(game.job.pay)
	game.ui.train_selected.emit(5)
	_check(int(game.job.train) == 5 and int(game.job.pay) > single_pay and int(game.job.mass) == int(game.career.trailers[2].loads[game.load_selection][1]) * 5,
		"five loads raise payout and mass")
	game.ui.rental_confirmed.emit()
	_check(game.truck != null and game.truck.attached and game.truck.trailers_after_first.size() == 4
		and not game.truck.cargo_visual.visible, "rented truck and trailers appear empty and connected on the lot")
	var rent_paid := game.bolivianos
	game.ui.menu_changed.emit("rent")
	game.ui.rental_confirmed.emit()
	_check(rent_paid < original_money and game.bolivianos == rent_paid, "rental debits only once")
	game.ui.menu_changed.emit("jobs")
	await process_frame
	_check(game.ui.depart.visible and game.ui.depart.get_global_rect().end.y <= root.get_visible_rect().size.y,
		"dispatch button fits landscape · %s in %s" % [game.ui.depart.get_global_rect(), root.get_visible_rect()])
	game.ui.contract_selected.emit(_offer(game, "tarija", false))
	game.ui.dispatch.emit()
	await process_frame
	await process_frame
	await process_frame
	_check(game.phase == Delivery.Phase.PICKUP and game.truck.trailers_after_first.size() == 4 and game.truck.attached
		and game.handbrake and is_equal_approx(game.road_s, game.region.yard_start), "empty train starts parked at base")
	_check(game.bolivianos == rent_paid and game.career.data.active.job.train == 5, "dispatch preserves payment and writes checkpoint")
	_check(absf(game.region.end_stop - 12.0 - float(game.job.legs[0].km) * 100.0) < 0.55,
		"road uses 1:10 distance")
	# Regresión: arranque de trabajo con el freno de mano puesto; ACELERAR lo suelta solo y el camión avanza.
	var start_at: Vector3 = game.driver.position
	_check(game.handbrake and game.driver.gear == "D", "arranque parado con freno de mano y marcha D")
	Input.action_press("truck_accel")
	for i in 300:
		game._drive(STEP)
	Input.action_release("truck_accel")
	_check(not game.handbrake and game.driver.position.distance_to(start_at) > 5.0,
		"acelerar 5 s con freno de mano al inicio mueve el camión > 5 m (%.1f m)" % game.driver.position.distance_to(start_at))
	game._reset_at(game.region.yard_start, game.region.YARD_LANE)
	game.handbrake = true
	# Las páginas vecinas se completan por etapas mientras se conduce. Presupuesto: 240 ticks
	# (4 s) con una página entera a velocidad máxima tardando ~40 s en llegar a la página N+2.
	for tick in 240:
		game.region.stream(game.road_s, true)
	_check(game.region.pending_pages.is_empty(), "neighbour pages finish incrementally within 240 ticks")
	_check(game.region.pages.size() <= 5 and game.region.baked.size() > 20, "paged scenery")
	_check(game.region.find_child("PuebloOrigen", true, false) != null
		and game.region.find_child("PuebloDestino", true, false) != null, "named route ends have real village geometry")
	game.ui.interact.emit()
	_check(not game.cargo_loaded, "loading cannot occur at the home yard")
	game.ui.garage_requested.emit()
	_check(game.phase == Delivery.Phase.PICKUP and game.ui.map_panel.visible, "route button cannot return to the yard")
	game.ui.toggle_map()
	game.ui.handbrake_requested.emit()
	game.ui.transmission_requested.emit()
	_check(game.driver.gear == "R", "explicit reverse")
	Input.action_press("truck_accel", 0.75)
	for i in 60:
		game._drive(STEP)
	Input.action_release("truck_accel")
	_check(game.driver.vx < -1.0, "accelerator backs up in R")
	game._reset_at(game.region.yard_start, game.region.YARD_LANE)
	if game.driver.gear != "D":
		game.ui.transmission_requested.emit()
	_drive_forward(game, 2100)
	_check(game.road_s >= game.region.pickup_offset - 13, "drive out of yard to the loading dock")
	game._reset_at(game.region.pickup_offset, game.region.pickup_lateral)
	game.ui.interact.emit()
	_check(game.cargo_loaded and game.phase == Delivery.Phase.ROAD and game.driver.mass > 100000, "cargo mass propagated")
	_check_stopped_car_ahead(game)
	_check_train_contact(game)
	var predecessor := game.truck.trailer
	for row in game.truck.trailers_after_first:
		var pin := game.truck._train_pin(predecessor)
		_check(pin.distance_to(row.unit.to_global(Vector3.UP * game.truck.COUPLER_HEIGHT)) < 0.04, "dolly connection")
		predecessor = row.unit
	_check(game.truck.cargo_visual.visible and predecessor.get_node("Carga").visible, "payload loaded along train")
	var load_start: float = game.road_s
	_drive_forward(game, 4200)
	_check(game.road_s > load_start + 210.0 and game.region.pages.size() <= 5, "convoy drives several hundred metres")
	var raised: float = game.condition.engine
	game.condition.engine = 129.0
	game.condition.brakes = 520.0
	game.condition.rubber = 0.000001
	_drive_forward(game, 90)
	_check(game.condition.power_factor() < 1.0 and game.condition.brake_factor() < 1.0 and raised > 55.0,
		"temperature and fade modeled")
	_check(game.condition.punctured() and game.truck.front_puncture, "worn tire punctures")
	game._reset_at(game.region.services.taller, 7.0)
	game.bolivianos = 5000
	game.ui.interact.emit()
	_check(not game.condition.punctured() and game.bolivianos == 5000 - Career.TIRE_SERVICE, "workshop charges and repairs")
	game._reset_at(game.region.services.gas, 7.0)
	game.fuel = game.tank - 20
	var funds := game.bolivianos
	game.ui.interact.emit()
	_check(is_equal_approx(game.fuel, game.tank) and game.bolivianos == funds - ceili(20 * Career.DIESEL_PRICE), "diesel charged by litres")
	game._reset_at(game.region.services.hotel, 7.0)
	game.fatigue = 0.70
	funds = game.bolivianos
	game.ui.interact.emit()
	_check(game.fatigue == 0.0 and game.bolivianos == funds - Career.HOTEL_PRICE, "hotel price and rest")
	game.fatigue = 0.60
	game._reset_at(270.0, 2.55)
	game.ui.rest_requested.emit()
	_check(game.sleeping and game.truck.rest_label.visible, "sleeper and Zzz preserved")
	while game.sleeping:
		game._physics_process(STEP)
	_check(game.fatigue == 0.0 and game.truck.attached, "rest retains cargo")
	game._store_checkpoint()
	var checkpoint_offset: float = game.road_s
	host.free()
	host = ENTRY.instantiate()
	root.add_child(host)
	await process_frame
	game = host.get_node("RutaDeCarga")
	game.set_physics_process(false)
	_check(game.phase == Delivery.Phase.ROAD and game.truck.attached and game.truck.trailers_after_first.size() == 4
		and absf(game.road_s - checkpoint_offset) < 1.2, "saved route resumes with loaded train")
	await _finish_road(game)
	_check(not game.career.at_home() and game.career.data.location == "tarija" and game.ui.vehicle_picker.disabled,
		"delivery ends at the destination")
	_check(game.career.data.house_style == 1 and not game.career.data.rental.is_empty(), "rental and house style survive reopen")
	game.ui.menu_changed.emit("jobs")
	short_index = _offer(game, "bermejo", false)
	_check(short_index >= 0 and game.offered[short_index].from == "tarija", "follow-on loads originate at current location")
	game.ui.contract_selected.emit(_offer(game, "san_lorenzo", true))
	game.ui.dispatch.emit()
	await process_frame
	await process_frame
	await process_frame
	_check(game.phase == Delivery.Phase.ROAD and game.truck.trailer == null, "optional empty drive back home")
	await _finish_road(game)
	_check(game.career.at_home() and game.career.data.location == "san_lorenzo", "return completes by driving")
	game.bolivianos = 5000000
	game.ui.menu_changed.emit("rent")
	game.ui.fleet_requested.emit("truck")
	game.ui.fleet_requested.emit("trailer")
	_check(game.career.data.owned.size() == 2, "two owned assets fill the grass yard")
	# Los remolques especiales piden nivel: se simula una carrera avanzada antes de usar la cisterna.
	game.career.data.xp = Career.xp_for_level(8)
	game.career.data.reputation = 80.0
	game.ui.trailer_selected.emit(3)
	game.ui.fleet_requested.emit("trailer")
	_check(game.career.data.owned.size() == 2, "full yard blocks purchases")
	game.ui.fleet_requested.emit("yard")
	_check(game.career.data.slots == 3, "one expansion opens one space")
	game.ui.fleet_requested.emit("trailer")
	game.ui.fleet_requested.emit("house")
	_check(game.career.data.owned.size() == 3 and game.career.data.house == 1, "purchase and exterior upgrade saved")
	game.career.data.slots = 30
	game.ui.fleet_requested.emit("yard")
	game.ui.fleet_requested.emit("yard")
	_check(game.career.data.slots == 31, "yard caps at 31")
	game.ui.train_selected.emit(1)
	game.ui.rental_confirmed.emit()
	game.ui.menu_changed.emit("jobs")
	game.ui.contract_selected.emit(_offer(game, "camargo", false))
	_check(game.job.legs.size() >= 2, "interdepartmental contract spans corridors")
	game.ui.dispatch.emit()
	await process_frame
	await process_frame
	await process_frame
	_check(not game.truck.attached and game.truck.trailer_stands.visible,
		"a single trailer waits uncoupled in the lot (new design)")
	# The rig is coupled at the base before heading to the loading dock (see base_check for the maneuver).
	game.truck.connect_trailer()
	game._set_engine(false)
	game._reset_at(game.region.pickup_offset, game.region.pickup_lateral)
	game.ui.interact.emit()
	var before := game.region
	game._reset_at(before.end_stop)
	game.ui.interact.emit()
	_check(game.region == null and not before.is_inside_tree(), "previous road corridor unloads before transition")
	for i in 4:
		await process_frame
	_check(game.phase == Delivery.Phase.ROAD and game.leg == 1 and game.truck.attached
		and game.career.data.active.leg == 1, "next road keeps cargo and commits progress")
	for sound in ["american_low", "european_mid", "rigid_high", "compression", "air", "puncture"]:
		_check(load("res://games/french-truck/audio/" + sound + ".ogg") is AudioStreamOggVorbis, "sound resource available")
	await _check_streamed_routes(game.career)
	driving_costs.sort()
	print("CAREER CPU · p95 de física %.3f ms sobre %d pasos" % [
		driving_costs[floori((driving_costs.size() - 1) * 0.95)], driving_costs.size()])
	for message in failures:
		push_error(message)
	print("HAUL CAREER: ", "PASS" if failures.is_empty() else "FAIL", " · %d checks · %d errors" % [assertions, failures.size()])
	quit(0 if failures.is_empty() else 1)

func _check_streamed_routes(model) -> void:
	var max_pages := 0
	var worst_stream := 0.0
	var startup := 0.0
	var complete_towns := true
	for road: Dictionary in model.graph.roads:
		var region := BoliviaRoute.new()
		root.add_child(region)
		region.build_corridor(road, model.place(road.a), model.place(road.b), "Entrega", "", "Acopio", 1, float(model.graph.scale))
		startup = maxf(startup, region.stream_msec)
		complete_towns = complete_towns and region.find_child("PuebloOrigen", true, false) != null
		var last := ceili(region.route_length / region.PAGE_LENGTH) - 1
		var middle := mini(2, last)
		var route_sample: Array[int] = [middle, mini(middle + 1, last), maxi(last - 1, 0), last]
		for page in route_sample:
			region.stream(region.PAGE_LENGTH * page + 1.0)
			max_pages = maxi(max_pages, region.pages.size())
			if page == middle + 1 and page == route_sample[1]:
				worst_stream = maxf(worst_stream, region.stream_msec)
		complete_towns = complete_towns and region.find_child("PuebloDestino", true, false) != null
		region.free()
		await process_frame
	_check(complete_towns and max_pages <= 5, "towns remain at both signed ends of all corridors")
	print("CAREER STREAM · %.1f ms de carga inicial máxima · %.1f ms de página adicional · %d páginas activas" % [
		startup, worst_stream, max_pages])

func _check_train_contact(game: Delivery) -> void:
	var worst_gap := 0.0
	var worst_beam := 0.0
	for s in [114.0, 115.0, 123.5, 185.0, 260.0, 560.0]:
		game._reset_at(s, 2.60)
		var assemblies: Array = [[game.truck.trailer, game.truck.trailer_layout, game.truck.trailer_beams]]
		for row in game.truck.trailers_after_first:
			assemblies.append([row.unit, row.wheels, row.beams])
		for set in assemblies:
			var wheels: Array = set[1]
			for wheel: Node3D in wheels:
				var ground := game.region.tire_height(wheel.global_position)
				worst_gap = maxf(worst_gap, absf(wheel.global_position.y - float(wheel.get_meta("radius")) - ground))
			var beams: Array = set[2]
			for i in beams.size():
				var center: Vector3 = (wheels[i].global_position + wheels[i + beams.size()].global_position) * 0.5
				worst_beam = maxf(worst_beam, beams[i].global_position.distance_to(center))
			var dolly := set[0].get_node("Dolly") as Node3D
			if dolly.visible:
				for key in ["RuedaIzq", "RuedaDer"]:
					var wheel := dolly.get_node(key) as Node3D
					worst_gap = maxf(worst_gap, absf(wheel.global_position.y - game.truck.DOLLY_RADIUS
						- game.region.tire_height(wheel.global_position)))
	_check(worst_gap < 0.09 and worst_beam < 0.005, "wheel clearance %.3f m and axle midpoint %.3f m" % [worst_gap, worst_beam])
	game._reset_at(game.region.pickup_offset, 2.60)

func _offer(game: Delivery, target: String, empty: bool) -> int:
	for i in game.offered.size():
		if game.offered[i].target == target and bool(game.offered[i].empty) == empty:
			return i
	return -1

## Regresión: un coche parado 9 m delante del camión, en su carril, no puede inmovilizarlo.
func _check_stopped_car_ahead(game: Delivery) -> void:
	game.handbrake = false
	game._reset_at(game.region.pickup_offset + 60.0, 2.55)
	game.driver.gear = "D"
	var traffic = game.traffic
	var car: Dictionary = traffic.flow[0]
	car.active = true
	car.hit = true
	car.accident = 600.0
	car.direction = 1.0
	car.speed = 0.0
	car.s = game.road_s + 4.6 + 9.0 + 2.4
	car.x = game.region.lateral_offset(game.driver.position, game.road_s)
	traffic._place(car)
	var start_at: Vector3 = game.driver.position
	Input.action_press("truck_accel")
	Input.action_press("truck_left", 0.45)
	var steps := 0
	while steps < 1500 and game.driver.position.distance_to(start_at) < 10.0:
		game._drive(STEP)
		steps += 1
	Input.action_release("truck_accel")
	Input.action_release("truck_left")
	_check(game.driver.position.distance_to(start_at) > 10.0,
		"coche parado a 9 m: acelerar y girar permite avanzar > 10 m (%.1f m)" % game.driver.position.distance_to(start_at))
	car.active = false
	car.accident = 0.0
	car.node.hide()
	game._reset_at(game.region.pickup_offset, game.region.pickup_lateral)

func _finish_road(game: Delivery) -> void:
	game._reset_at(game.region.end_stop)
	game.ui.interact.emit()
	_check(game.phase == Delivery.Phase.RESULT and game.ui.result_panel.visible, "delivery opens the result screen with its choices")
	game.ui.result_choice.emit("more")
	await process_frame

func _drive_forward(game: Delivery, frames: int) -> void:
	Input.action_press("truck_accel")
	for i in frames:
		var target := game.region.road_point(game.road_s + 14.0, 2.40)
		var direction := target - game.driver.position
		var heading := atan2(-direction.x, -direction.z)
		var steer := clampf(-wrapf(heading - game.driver.heading, -PI, PI) * 2.7, -1.0, 1.0)
		if steer < -0.01:
			Input.action_press("truck_left", -steer)
		else:
			Input.action_release("truck_left")
		if steer > 0.01:
			Input.action_press("truck_right", steer)
		else:
			Input.action_release("truck_right")
		var started := Time.get_ticks_usec()
		game._drive(STEP)
		driving_costs.append((Time.get_ticks_usec() - started) * 0.001)
		if game.phase not in [Delivery.Phase.PICKUP, Delivery.Phase.ROAD] or game.road_s >= game.region.end_stop - 16.0:
			break
	Input.action_release("truck_accel")
	Input.action_release("truck_left")
	Input.action_release("truck_right")

func _check(passed: bool, note: String) -> void:
	assertions += 1
	if not passed:
		failures.append(note)
