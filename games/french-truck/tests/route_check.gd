extends SceneTree

const ENTRY := preload("res://games/french-truck/Prototype.tscn")
const Delivery = preload("res://games/french-truck/delivery.gd")
const Route = preload("res://games/french-truck/world/bolivia_route.gd")
const TruckView = preload("res://games/french-truck/vehicles/truck_view.gd")
const STEP := 1.0 / 60.0

var failures: Array[String] = []
var regions := {}
var physics_samples := PackedFloat32Array()
var max_faces := 0
var max_surfaces := 0
var max_contact_error := 0.0
var max_suspension := 0.0
var max_swing := 0.0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	Engine.set_meta("legacy_truck_qa", true)
	var host := ENTRY.instantiate()
	root.add_child(host)
	await process_frame
	var game: Delivery = host.get_node("RutaDeCarga")
	game.set_physics_process(false)
	_check(game.vehicles.size() == 11 and game.ui.vehicle_picker.item_count == 11, "ten tractors and one rigid truck")
	_check(game.ui.garage.get_combined_minimum_size().y < 626, "garage fits landscape")
	_check(game.jobs.size() == 8, "eight cargo offers")
	_check(game.ui.map_view.departments.size() == 9, "nine mapped areas")
	for area in game.ui.map_view.departments.values():
		var ring := PackedVector2Array()
		for raw in area:
			ring.append((Vector2(raw[0], raw[1]) + Vector2(63.55, 16.3)) * 30.0)
		_check(not Geometry2D.triangulate_polygon(ring).is_empty(), "valid department polygons")
	var balance := 0
	var completed := 0
	for vehicle in game.vehicles.size():
		game.ui.vehicle_picker.item_selected.emit(vehicle)
		_check(game.ui.vehicle_picker.selected == vehicle, "garage switch follows picker")
		var spec: Dictionary = game.vehicles[vehicle]
		var articulated: bool = spec.kind == "articulated"
		_check(game.ui.cabin_row.visible == articulated, "cab choices appear on tractors")
		var long_cab_length := 0.0
		for sleeper: bool in ([true, false] if articulated else [false]):
			game.ui.cabin_selected.emit(sleeper)
			if articulated:
				_check(game.truck.has_sleeper == sleeper and game.ui.sleeper_cab.button_pressed == sleeper
					and game.ui.day_cab.button_pressed != sleeper, String(spec.id) + " selects the correct cab")
				var cab_length := _cabin_length(game.truck.cab_variant)
				if sleeper:
					long_cab_length = cab_length
				else:
					_check(long_cab_length - cab_length > 0.50, String(spec.id) + " sleeper has a longer cab")
				if spec.has("model"):
					_check_imported_tractor(game, spec)
			for offer in game.offered.size():
				game.ui.contract_selected.emit(offer)
				var cargo: String = game.job.cargo
				var payment: int = game.job.pay
				if await _run_job(game, vehicle == 0 and offer == 0, offer == 0):
					completed += 1
					balance += payment
					_check(game.bolivianos == balance and game.deliveries == completed, "single payout: " + cargo)
				else:
					failures.append("Incomplete: %s / %s / %s" % [spec.id, sleeper, cargo])
					game._show_garage()
	_check(regions.size() == 9, "all nine departmental zones")
	_check(completed == 62, "all jobs completed for both cabs on every tractor")
	_check(balance == 61220, "total payout model")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(game.save_path))
	_check(int(saved.get("bolivianos", 0)) == balance and int(saved.get("deliveries", 0)) == completed, "persisted payout")
	game.selected_vehicle = 0
	game.cabin_preferences.clear()
	game._load_career()
	_check(game.vehicles[game.selected_vehicle].id == "tk_europeo_aether" and not game._selected_sleeper(),
		"persisted tractor and cab selection")
	_check_legacy_save(game, saved)
	_check_train_suspension()
	_check(max_contact_error < 0.008, "wheel contact on all terrain profiles")
	_check(max_suspension > 0.018, "springs react to travel and load")
	_check(max_swing > 0.03 and max_swing <= 0.86, "articulation follows curves")
	_check(max_faces < 175000 and max_surfaces < 330, "geometry budgets")
	physics_samples.sort()
	var p95 := physics_samples[mini(physics_samples.size() - 1, int(physics_samples.size() * 0.95))]
	print("QA: %d jobs / %d departments / %d drive steps / Bs %d" % [completed, regions.size(), physics_samples.size(), balance])
	print("QA: drive CPU p95 %.3f ms / %d potential surfaces / %d triangles / wheel gap %.4f m" %
		[p95 * 0.001, max_surfaces, max_faces, max_contact_error])
	for message in failures:
		push_error(message)
	print("RUTA DE CARGA CHECK: ", "PASS" if failures.is_empty() else "FAIL", " (", failures.size(), " errors)")
	quit(0 if failures.is_empty() else 1)

func _check_train_suspension() -> void:
	var specs: Array = JSON.parse_string(FileAccess.get_file_as_string("res://games/french-truck/catalog/trailers.json"))
	var max_drawbar_gap := 0.0
	var max_train_contact_error := 0.0
	var max_pin_gap := 0.0
	for spec: Dictionary in specs:
		var rig := TruckView.new()
		root.add_child(rig)
		rig.build(true, "box", {"style": "sleeper"}, true,
			{"model": spec, "cargo_id": spec.loads[0][3], "train": 5})
		rig.suspension(_train_ground, STEP, 0.0, Vector2.ZERO, true)
		for step in 180:
			rig.position.z -= 0.20
			rig.position.y = _train_ground(rig.position)
			rig.rotation.y = sin(step * 0.025) * 0.07
			rig.pose(0.0, 0.0, 0.0, sin(step * 0.025) * 0.28, 0.0)
			rig.suspension(_train_ground, STEP, 0.09, Vector2(0.12, 0.30))
			max_pin_gap = maxf(max_pin_gap, rig.coupler_distance())
			var preceding := rig.trailer
			for row in rig.trailers_after_first:
				var following: Node3D = row.unit
				var dolly := preceding.get_node("Dolly") as Node3D
				var anchor := preceding.to_global(Vector3(0, TruckView.DRAWBAR_HEIGHT, rig.trailer_rear))
				max_drawbar_gap = maxf(max_drawbar_gap, dolly.to_global(TruckView.DOLLY_DRAWBAR).distance_to(anchor))
				var pin := following.to_global(Vector3.UP * TruckView.COUPLER_HEIGHT)
				max_pin_gap = maxf(max_pin_gap, pin.distance_to(rig._train_pin(preceding)))
				for wheel: Node3D in [dolly.get_node("RuedaIzq"), dolly.get_node("RuedaDer")]:
					max_train_contact_error = maxf(max_train_contact_error, _train_wheel_gap(wheel))
				for wheel: Node3D in row.wheels:
					max_train_contact_error = maxf(max_train_contact_error, _train_wheel_gap(wheel))
				preceding = following
			for wheel in rig.trailer_layout:
				max_train_contact_error = maxf(max_train_contact_error, _train_wheel_gap(wheel))
		rig.release_trailer()
		_check(rig.trailer_stands.visible, "detached train rests on the first semitrailer's legs")
		for row in rig.trailers_after_first:
			_check(not row.unit.get_node("PatasDeApoyo").visible, "dollies support the connected units")
		rig.free()
	_check(max_train_contact_error < 0.008, "five-unit train maintains wheel contact on a grade, camber and bump")
	_check(max_pin_gap < 0.008 and max_drawbar_gap < 0.008, "train pins and drawbars remain connected")
	print("QA: ten five-unit trains / wheel gap %.4f m / drawbar gap %.4f m" % [
		max_train_contact_error, max_drawbar_gap])

func _train_ground(point: Vector3) -> float:
	return point.z * 0.09 + point.x * 0.06 + 0.16 * exp(-pow((point.z - 9.5) / 0.75, 2.0))

func _train_wheel_gap(wheel: Node3D) -> float:
	var point := wheel.global_position
	return absf(point.y - _train_ground(point) - float(wheel.get_meta("radius")))

func _cabin_length(cabin: Node3D) -> float:
	var instance := cabin as MeshInstance3D
	if instance == null:
		instance = cabin.get_node("Geometria")
	return instance.get_aabb().size.z

func _check_imported_tractor(game: Delivery, spec: Dictionary) -> void:
	var truck := game.truck
	var american: bool = spec.style != "euro"
	_check(game.offered.size() == 3, String(spec.id) + " shares the correct freight jobs")
	_check(truck.has_imported_body and not truck.trailer.visible, String(spec.id) + " previews as a tractor")
	_check(truck.layout.size() == (6 if american else 4) and truck.front.size() == 2
		and truck.tractor_wheels.size() == (4 if american else 2), String(spec.id) + " has independent axles")
	var selected_cab := truck.cab_variant as MeshInstance3D
	_check(selected_cab != null and not selected_cab.get_parent().has_node(
		"CabinaCorta" if truck.has_sleeper else "CabinaDormitorio"), String(spec.id) + " loads only the selected cab")
	_check(is_equal_approx(truck.front[0].position.z, -float(spec.front_axle)), String(spec.id) + " front axle matches model")
	_check(is_zero_approx(truck.hitch.position.z) and is_equal_approx(truck.hitch.position.y, truck.COUPLER_HEIGHT),
		String(spec.id) + " fifth wheel matches the catalogue origin")
	for group in ["head", "left", "right", "brake", "reverse", "marker"]:
		_check(truck.lamp_faces.has(group), String(spec.id) + " has working " + group + " optics")
	truck.lights(true, true, true, -1, true)
	_check(truck.lamp_faces.head.emission_energy_multiplier > 1.0 and
		truck.lamp_faces.left.emission_energy_multiplier > 1.0 and
		truck.lamp_faces.right.emission_energy_multiplier == 0.0,
		String(spec.id) + " imported front lights respond to controls")

func _check_legacy_save(game: Delivery, saved: Dictionary) -> void:
	var old_save := FileAccess.open(game.save_path, FileAccess.WRITE)
	old_save.store_string(JSON.stringify({
		"schema_version": 1, "vehicle": "tk_bolivia_europeo", "bolivianos": 9, "deliveries": 1
	}))
	old_save.close()
	game._load_career()
	_check(game.vehicles[game.selected_vehicle].id == "tk_bolivia_europeo" and
		not game._selected_sleeper() and game.bolivianos == 9, "previous QA saves preserve European cab and career")
	var current_save := FileAccess.open(game.save_path, FileAccess.WRITE)
	current_save.store_string(JSON.stringify(saved))
	current_save.close()

func _check_rest(game: Delivery) -> void:
	game.fatigue = 0.65
	game.driver.vx = 4.0
	game._update_hud()
	game.ui.rest_requested.emit()
	_check(not game.sleeping and game.ui.sleep_button.disabled, "moving tractor cannot start resting")
	game.driver.vx = 0.0
	game.driver.vy = 0.0
	game._update_hud()
	game.ui.rest_requested.emit()
	if not game.truck.has_sleeper:
		_check(not game.sleeping and not game.ui.sleep_button.visible and game.truck.rest_label == null,
			"day cab cannot sleep")
		game.fatigue = 0.0
		return
	if not game.sleeping:
		_check(false, "stationary sleeper starts resting")
		return
	var position := game.driver.position
	var trailer_pose := game.truck.trailer.global_transform
	var before := game.ui.rest_meter.value
	var glyph_y: float = game.truck.rest_label.position.y
	_check(game.truck.rest_label.visible and game.truck.rest_label.text == "Zzz", "sleep appears over the truck")
	Input.action_press("truck_accel")
	for i in 30:
		game._physics_process(STEP)
	_check(game.sleeping and game.driver.position == position and game.ui.rest_meter.value > before
		and game.truck.rest_label.position.y > glyph_y, "stationary sleep animates and fills rest meter")
	game.ui.toggle_map()
	_check(not game.ui.map_panel.visible, "map cannot interrupt rest")
	for i in 360:
		if not game.sleeping:
			break
		game._physics_process(STEP)
	_check(not game.sleeping and not game.truck.rest_label.visible and is_zero_approx(game.fatigue)
		and is_equal_approx(game.ui.rest_meter.value, 1.0) and game.driver.position == position
		and not Input.is_action_pressed("truck_accel"), "full rest wakes without moving the truck")
	_check(game.truck.attached and game.cargo_loaded and game.truck.trailer.global_transform == trailer_pose,
		"rest keeps the loaded semitrailer attached and still")
	Input.action_release("truck_accel")

func _run_job(game: Delivery, first: bool, test_rest: bool) -> bool:
	game.ui.dispatch.emit()
	await process_frame
	await process_frame
	await process_frame
	if game.truck.has_imported_body:
		_check(game.truck.trailer.visible, "trailer becomes visible in the loading bay")
	if first:
		game._cycle_engine_brake()
		_check(game.audio == null and game.engine_brake_level == 1, "legacy QA engine brake works without audio")
		game._cycle_engine_brake()
		game._cycle_engine_brake()
		_press("truck_brake", 1.0)
		for i in 88:
			game._drive(STEP)
		_press("truck_brake", 0.0)
		_check(game.driver.gear == "R" and game.driver.vx < -0.9, "reverse engages")
		game._reset_at(Route.START)
		await process_frame
		_check_touch(game)
		game.ui.camera_switch.emit()
		game._update_camera()
		_check(game.cab_view and game.truck.interior.visible and not game.roof_view and game.ui.camera_label.text == "Cabina", "cab view is the first camera step")
		game._look(Vector2(5000, 1000))
		game._update_camera()
		_check(is_equal_approx(absf(game.cab_yaw), Delivery.CAB_YAW_MAX), "cab yaw limit")
		game.ui.camera_switch.emit()
		game._update_camera()
		_check(game.roof_view and not game.cab_view and not game.truck.interior.visible and is_equal_approx(game.camera.near, 0.28), "roof follows cab and hides the interior")
		for side in [-1.1, 1.1]:
			var cab_edge := game.truck.roof.to_global(Vector3(side, -0.4, -1.5))
			_check(game.camera.is_position_in_frustum(cab_edge), "roof view includes both cab edges")
		game._look(Vector2(5000, 1000))
		game._update_camera()
		_check(game.roof_view and is_equal_approx(absf(game.roof_yaw), 1.34), "roof yaw limit")
		var mount: Vector3 = game.truck.roof_mount_point() if game.truck.cab_pivot != null else game.truck.roof.to_global(Delivery.ROOF_MOUNT_OFFSET)
		_check(game.camera.global_position.is_equal_approx(mount), "roof camera stays above and behind its cab anchor")
		# La cámara de techo queda fuera de la cabina: al menos 0,3 m por encima del techo de su malla.
		var mount_body: Vector3 = game.truck.body.to_local(game.truck.roof_mount_point())
		_check(mount_body.y >= game.truck.cab_top + 0.3, "roof camera sits 0.3 m above the cab top (%.2f vs %.2f)" % [mount_body.y, game.truck.cab_top])
		game.ui.camera_switch.emit()
		var yaw_start: float = game.orbit_yaw
		game._look(Vector2(PI * 2.0 / 0.0062, 0.0))
		_check(is_equal_approx(game.orbit_yaw, yaw_start), "exterior wraps")
		var distance_start: float = game.orbit_distance
		game._zoom(-6.0)
		_check(game.orbit_distance <= distance_start - 5.9, "exterior zoom")
		game.ui.light_requested.emit(0)
		game.ui.light_requested.emit(-1)
		game._drive(STEP)
		_check(game.truck.lamp_faces.head.emission_energy_multiplier > 1.0 and
			game.truck.lamp_faces.left.emission_energy_multiplier > 1.0 and
			game.truck.lamp_faces.right.emission_energy_multiplier == 0.0, "headlights and left indicator respond")
	if game.truck.hitch != null:
		_check(not game.truck.attached and game.truck.trailer_stands.visible, "trailer waits in loading bay")
		var trailer_pose := game.truck.trailer.global_transform
		# Take the road past the bay, then back into the parked semitrailer.
		if not _drive_to(game, 66.0, false, true):
			return false
		_check(game.truck.trailer.global_transform.is_equal_approx(trailer_pose), "parked trailer remains still")
		if not _drive_to(game, Route.PICKUP, true):
			return false
		var before := game.driver.mass
		game.ui.interact.emit()
		_check(game.truck.attached and not game.truck.trailer_stands.visible, "coupler joins and legs retract")
		_check(game.driver.mass > before + 4000.0, "trailer mass changes driving")
		game.ui.hitch_requested.emit()
		_check(not game.truck.attached and game.truck.trailer_stands.visible, "detaching sets legs")
		game.ui.hitch_requested.emit()
		_check(game.truck.attached, "trailer reconnects")
	elif not _drive_to(game, Route.PICKUP):
		return false
	var empty_mass := game.driver.mass
	game.ui.interact.emit()
	_check(game.phase == Delivery.Phase.ROAD and is_equal_approx(game.driver.mass - empty_mass, float(game.job.mass)), "cargo loads automatically on confirmation")
	if game.phase != Delivery.Phase.ROAD:
		return false
	if test_rest:
		_check_rest(game)
	if first:
		var before_service := game.fuel
		game._reset_at(game.region.services.gas, 7.0)
		game.fuel = game.tank * 0.31
		game.ui.interact.emit()
		_check(game.fuel > before_service and is_equal_approx(game.fuel, game.tank), "gas station fills tank")
		game._reset_at(game.region.services.hotel, 7.0)
		game.fatigue = 0.74
		game.ui.interact.emit()
		_check(is_zero_approx(game.fatigue), "hotel resets fatigue")
		game._reset_at(44.0)
	var expected_legs: int = game.job.legs.size()
	for i in expected_legs:
		var old_region := game.region
		regions[old_region.department] = true
		_geometry_budget(game)
		if not _drive_to(game, old_region.end_stop):
			return false
		game.ui.interact.emit()
		if i == expected_legs - 1:
			if game.phase != Delivery.Phase.RESULT:
				return false
			game.ui.interact.emit()
			await create_timer(1.75).timeout
			_check(game.phase == Delivery.Phase.GARAGE and game.region == null, "return to garage unloads region")
		else:
			_check(game.region == null and not old_region.is_inside_tree(), "old region removed before zoning")
			for frame in 4:
				await process_frame
			if game.phase != Delivery.Phase.ROAD or game.leg != i + 1:
				return false
			_check(game.truck.attached and game.cargo_loaded, "truck and cargo survive tollgate")
	return true

func _drive_to(game: Delivery, target: float, parking := false, staging := false) -> bool:
	var route := game.region
	var success := false
	var direction := -1.0 if parking else 1.0
	for i in 10400:
		var offset := game.road_s
		var remaining := (target - offset) * direction
		var future := clampf(offset + 14.0 * direction, minf(offset, target - 2.0), maxf(offset, target + 4.0))
		var corridor := minf(route.width_at(future), route.width_at(maxf(0.0, offset - 15.0)))
		var lane := 0.28 if corridor < 3.94 else minf(2.50, (corridor - 0.75) * 0.53)
		if parking:
			lane = lerpf(2.50, route.pickup_lateral, 1.0 - smoothstep(43.0, 66.0, future))
		var ahead := route.road_point(future, lane)
		var local := (ahead - game.driver.position) * direction
		var wanted := atan2(-local.x, -local.z)
		var error := wrapf(wanted - game.driver.heading, -PI, PI)
		var steer := clampf(-error * 2.5 * direction, -1.0, 1.0)
		_press("truck_left", maxf(0.0, -steer))
		_press("truck_right", maxf(0.0, steer))
		var speed := game.driver.vx * direction
		var cap := 6.0 if parking else (9.5 if route.width_at(future) < 3.9 else 18.0)
		var top := minf(cap, sqrt(maxf(0.0, (remaining - (0.30 if staging or parking else 3.45)) * 3.7)))
		var drive := clampf((top - speed) * 0.68, 0.0, 1.0)
		var stop := clampf((speed - top) * 0.54, 0.0, 1.0)
		_press("truck_accel", drive if not parking else stop)
		_press("truck_brake", stop if not parking else drive)
		var start := Time.get_ticks_usec()
		game._drive(STEP)
		physics_samples.append(float(Time.get_ticks_usec() - start))
		if game.phase == Delivery.Phase.RECOVERY:
			break
		if i % 49 == 0:
			_sample_drive(game)
		if staging and absf(target - game.road_s) < 1.55 and absf(game.driver.vx) < 0.65:
			success = true
			break
		if not staging and game._can_interact():
			success = true
			break
	for action in Delivery.KEYS:
		Input.action_release(action)
	if not success:
		print("Stopped in ", route.department, " at ", game.road_s, " / ", target,
			" with ", game.driver.vx, ", lateral ", route.lateral_offset(game.driver.position, game.road_s),
			", parking ", parking, ", phase ", game.phase)
	return success

func _check_touch(game: Delivery) -> void:
	var pedals: Array[Node] = game.ui.drive_touch.find_children("*", "TouchScreenButton", true, false)
	var found := 0
	for candidate in pedals:
		var pedal := candidate as TouchScreenButton
		if pedal.action not in ["truck_left", "truck_accel"]:
			continue
		var finger := InputEventScreenTouch.new()
		finger.index = found
		finger.position = pedal.get_global_transform_with_canvas().origin
		finger.pressed = true
		root.push_input(finger, true)
		found += 1
	_check(found == 2 and Input.is_action_pressed("truck_left") and Input.is_action_pressed("truck_accel"),
		"two simultaneous touch controls")
	_check(game.touches.is_empty(), "pedal touches do not trigger camera gestures")
	for i in found:
		var finger := InputEventScreenTouch.new()
		finger.index = i
		finger.pressed = false
		root.push_input(finger, true)
	_check(not Input.is_action_pressed("truck_left") and not Input.is_action_pressed("truck_accel"),
		"touch controls release")
	_check(game.ui.minimap.is_visible_in_tree() and game.ui.minimap.get_global_rect().position.x < 62.0,
		"minimap is visible in the upper left while driving")
	game.ui.minimap.pressed.emit()
	_check(game.ui.map_panel.visible, "minimap opens the national map")
	game.ui.toggle_map()

func _sample_drive(game: Delivery) -> void:
	var wheel_sets := game.truck.layout + game.truck.trailer_layout
	for wheel: Node3D in wheel_sets:
		var expected := game.region.tire_height(wheel.global_position) + float(wheel.get_meta("radius"))
		max_contact_error = maxf(max_contact_error, absf(wheel.global_position.y - expected))
	max_suspension = maxf(max_suspension, absf(game.truck.vehicle_spring.y))
	if game.truck.attached:
		max_swing = maxf(max_swing, absf(wrapf(game.truck.trailer.rotation.y - game.truck.rotation.y, -PI, PI)))
		_check(game.truck.coupler_distance() < 0.008, "trailer pin stays on fifth wheel")

func _geometry_budget(game: Delivery) -> void:
	var counts := _count_nodes(game.region) + _count_nodes(game.truck)
	max_surfaces = maxi(max_surfaces, counts.x)
	max_faces = maxi(max_faces, counts.y)

func _count_nodes(node: Node) -> Vector2i:
	var counts := Vector2i.ZERO
	var mesh: Mesh
	var instances := 1
	if node is MeshInstance3D:
		mesh = node.mesh
	elif node is MultiMeshInstance3D:
		mesh = node.multimesh.mesh
		instances = node.multimesh.instance_count
	if mesh != null:
		counts.x += mesh.get_surface_count()
		counts.y += (mesh.get_faces().size() / 3) * instances
	for child in node.get_children():
		counts += _count_nodes(child)
	return counts

func _press(action: String, strength: float) -> void:
	if strength > 0.035:
		Input.action_press(action, strength)
	else:
		Input.action_release(action)

func _check(condition: bool, description: String) -> void:
	if not condition and not failures.has(description):
		failures.append(description)
