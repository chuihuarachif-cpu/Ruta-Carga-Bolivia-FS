extends SceneTree
## Base and dispatch loop: modular home with its lot, rented rig parked in bays, booth, coupling by reversing,
## the exit through the gate and the delivery result choices.

const ENTRY = preload("res://games/french-truck/Prototype.tscn")
const Delivery = preload("res://games/french-truck/delivery.gd")
const LogisticsParking = preload("res://games/french-truck/world/logistics_parking.gd")
const RuralYard = preload("res://games/french-truck/world/rural_yard.gd")
const STEP := 1.0 / 60.0

var failures := 0
var game: Delivery

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		push_error("BASE CHECK FAILED: " + label)
	else:
		print("ok  ", label)

func _run() -> void:
	root.size = Vector2i(1280, 720)
	var host := ENTRY.instantiate()
	root.add_child(host)
	await process_frame
	game = host.get_node("RutaDeCarga")
	game.set_physics_process(false)
	var startup = game.startup
	var key: String = game.career.graph.houses[0]
	await startup._open_base(key, 0, true)
	var yard := game.garage_set as RuralYard
	_check(yard != null and yard.parking != null and yard.get_node_or_null("CasaJugador") != null,
		"base has a house connected to a parking lot")
	_check(yard.parking.find_child("ParkingEntrance", true, false) != null, "lot has a pedestrian entrance")
	_check(is_instance_valid(game.walk) and game.camera.position.y < 2.6 and game.camera.position.z > yard.house_door.z
		and game.walk.driver.position.z > yard.house_door.z, "player arrives on foot in front of the house")
	for level in range(1, LogisticsParking.CAPACITIES.size() + 1):
		var plan := LogisticsParking.make_plan(level)
		_check(plan.bays.size() >= LogisticsParking.CAPACITIES[level - 1] + 2, "lot level %d has bays for its capacity" % level)
	_check(LogisticsParking.x_end(5) < 100.0, "largest lot stays inside the reserved corridor side")
	startup._enter_career("jobs")
	game.ui.menu_changed.emit("rent")
	game.ui.rental_confirmed.emit()
	_check(is_instance_valid(game.truck) and not game.truck.attached and game.truck.trailer_stands.visible,
		"rented trailer waits uncoupled with its legs down")
	var plan := yard.parking.plan
	var truck_bay: Vector3 = yard.to_global(plan.bays[0].center)
	var trailer_bay: Vector3 = yard.to_global(plan.bays[1].center)
	_check(game.truck.position.distance_to(truck_bay) < 8.0 and game.truck.trailer.position.distance_to(trailer_bay) < 9.0
		and game.truck.position.distance_to(game.truck.trailer.position) > 6.0, "tractor and trailer stand in separate bays")
	game.ui.menu_changed.emit("jobs")
	_check(game.base_view == "booth" and game.ui.contract_list.get_child_count() > 3, "booth view lists job cards")
	var offer_index := 0
	for i in game.offered.size():
		if not bool(game.offered[i].empty):
			offer_index = i
			break
	game.ui.contract_selected.emit(offer_index)
	game.ui.dispatch.emit()
	await process_frame
	await process_frame
	await process_frame
	_check(game.phase == Delivery.Phase.PICKUP and is_instance_valid(game.base_yard), "dispatch loads the base around the road")
	_check(not game.truck.attached and game.handbrake and is_instance_valid(game.boarding_driver),
		"trip starts with an uncoupled trailer, the handbrake on and the driver walking to the cab")
	_check(game.career.data.active.get("attached", true) == false, "checkpoint records the uncoupled trailer")
	game._clear_boarding()
	game.handbrake = false
	var local := game.base_yard.to_local(game.driver.position)
	_check(game.base_yard.lot_contains(local), "truck starts inside the lot")
	# Reversing into the trailer from several approach poses: the assist and the tolerances must couple it.
	var couplings := 0
	var poses := [[0.0, 0.0], [2.2, 0.20], [-2.2, -0.20], [1.2, -0.30], [-1.5, 0.35]]
	for pose: Array in poses:
		if _reverse_onto_trailer(pose[0], pose[1]):
			couplings += 1
	_check(couplings == poses.size(), "reversing couples the trailer from %d/%d approach poses" % [couplings, poses.size()])
	game._switch_hitch()
	_check(game.truck.attached, "hitch action couples the trailer")
	# Pull out of the lot toward the gate and the road.
	game.ui.transmission_requested.emit()
	_check(game.driver.gear == "D", "gear returns to drive")
	game.driver.vx = 0.0
	var steps := 0
	game.driver.gear = "D"
	Input.action_press("truck_accel", 1.0)
	while steps < 3000 and game.base_yard.lot_contains(game.base_yard.to_local(game.driver.position)):
		var drive_local := game.base_yard.to_local(game.driver.position)
		# Aim for the gate by steering toward it.
		var heading_local := Vector3(sin(game.driver.heading), 0, cos(game.driver.heading))
		var target := Vector3(LogisticsParking.FENCE_X - 8.0, 0.0, 0.0)
		if drive_local.z > -9.0 and drive_local.x > LogisticsParking.FENCE_X:
			target = Vector3(LogisticsParking.FENCE_X + 5.0, 0.0, 0.0)
		var forward_local := game.base_yard.global_basis.inverse() * game.driver.forward()
		var desired := (target - drive_local)
		var side := forward_local.cross(desired).y
		Input.action_release("truck_left")
		Input.action_release("truck_right")
		if side > 0.05:
			Input.action_press("truck_left", clampf(side * 0.2, 0.2, 1.0))
		elif side < -0.05:
			Input.action_press("truck_right", clampf(-side * 0.2, 0.2, 1.0))
		game._drive(STEP)
		steps += 1
		heading_local = heading_local
	Input.action_release("truck_accel")
	Input.action_release("truck_left")
	Input.action_release("truck_right")
	print("exit steps ", steps, " position ", game.base_yard.to_local(game.driver.position))
	_check(steps < 3000, "the rig can leave the lot through the gate")
	# Delivering away from home: the result screen offers another load or an empty drive back.
	game.career.data.home = "san_lorenzo"
	game.job.target = "tarija"
	game.job.empty = false
	game.phase = Delivery.Phase.ROAD
	game._finish_delivery()
	_check(game.phase == Delivery.Phase.RESULT and game.ui.result_panel.visible and game.ui.result_home.text.contains("base"),
		"delivery shows its result with the return option")
	game.ui.result_choice.emit("base")
	for _i in 4:
		await process_frame
	_check(game.phase == Delivery.Phase.ROAD and bool(game.job.empty) and game.job.target == "san_lorenzo"
		and game.truck.trailer == null, "returning empty is a drivable trip home")
	host.free()
	print("Base QA failures: ", failures)
	quit(0 if failures == 0 else 1)

## Places the tractor in front of the trailer's nose and reverses with the accelerator only.
func _reverse_onto_trailer(sideways: float, yaw_error: float) -> bool:
	var trailer: Node3D = game.truck.trailer
	if game.truck.attached:
		game.truck.release_trailer()
	var forward := -trailer.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := forward.cross(Vector3.UP)
	# Tractor origin sits 2.15 m ahead of the hitch; start 10 m in front of the pin.
	var origin := trailer.global_position + forward * 12.0 + right * sideways
	game.driver.reset(origin, forward.rotated(Vector3.UP, yaw_error))
	game.driver.gear = "R"
	game.truck.position = game.driver.position
	game.truck.rotation.y = game.driver.heading
	game.handbrake = false
	game.road_s = game.region.progress(game.driver.position)
	for i in 1800:
		var gap: float = game.truck.coupler_distance()
		var creep := 2.4 if gap > 6.0 else (1.2 if gap > 3.0 else 0.8)
		if gap < 1.4 or (gap < 2.6 and absf(game.driver.vx) > 1.0):
			Input.action_release("truck_accel")
			Input.action_press("truck_brake", 0.8)
		elif absf(game.driver.vx) < creep:
			Input.action_press("truck_accel", 0.5)
			Input.action_release("truck_brake")
		else:
			Input.action_release("truck_accel")
			Input.action_release("truck_brake")
		game._drive(STEP)
		if gap < 1.4 and absf(game.driver.vx) < 0.05:
			break
	Input.action_release("truck_accel")
	Input.action_release("truck_brake")
	game.driver.vx = 0.0
	var good: bool = game._can_hitch()
	print("approach side=", sideways, " yaw=", yaw_error, " gap=", game.truck.coupler_distance(),
		" yaw diff=", absf(wrapf(trailer.rotation.y - game.truck.rotation.y, -PI, PI)), " -> ", good)
	return good
