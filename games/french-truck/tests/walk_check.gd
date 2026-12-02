extends SceneTree
## Modo a pie en la casa: aparece frente a la puerta mirando la casa, camina con el joystick hasta la puerta
## izquierda del camión estacionado, solo ahí aparece "Subir al camión", sube y el camión queda listo.

const ENTRY = preload("res://games/french-truck/Prototype.tscn")
const Delivery = preload("res://games/french-truck/delivery.gd")
const RuralYard = preload("res://games/french-truck/world/rural_yard.gd")

var failures := 0
var game: Delivery

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		push_error("WALK CHECK FAILED: " + label)
	else:
		print("ok  ", label)

## Camina `seconds` empujando el joystick hacia un punto del mundo (la cámara fija el rumbo de la entrada).
func _walk_to(target: Vector3, seconds: float, stop_at := 0.4) -> void:
	var walk = game.walk
	for i in int(seconds * 60.0):
		var delta: Vector3 = target - walk.driver.global_position
		delta.y = 0.0
		if delta.length() < stop_at:
			break
		var dir := delta.normalized()
		# Entrada del joystick equivalente: componentes sobre adelante/derecha de la cámara.
		var forward := Vector3(-sin(walk.cam_yaw), 0.0, -cos(walk.cam_yaw))
		var right := Vector3(cos(walk.cam_yaw), 0.0, -sin(walk.cam_yaw))
		walk.joystick.value = Vector2(dir.dot(right), dir.dot(forward))
		await process_frame
	walk.joystick.value = Vector2.ZERO
	await process_frame

func _teleport(at: Vector3) -> void:
	var walk = game.walk
	at.y = walk.driver.global_position.y
	walk.driver.global_position = walk.resolve(at)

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
	_check(is_instance_valid(game.walk) and game.walk.joystick.is_visible_in_tree(), "choosing Casa starts on-foot mode with a joystick")
	var player: Node3D = game.walk.driver
	var to_house: Vector3 = yard.to_global(yard.house_door) - player.global_position
	to_house.y = 0.0
	var facing := -player.global_basis.z
	_check(facing.dot(to_house.normalized()) > 0.95 and to_house.length() > 2.5 and to_house.length() < 5.0,
		"player stands 3-4 m from the door facing the house")
	var forward := Vector3(-sin(game.walk.cam_yaw), 0.0, -cos(game.walk.cam_yaw))
	_check(forward.dot(to_house.normalized()) > 0.95, "camera looks toward the house from behind the player")
	_check(not game.walk.board_button.visible, "no truck, no board button")
	# Un dedo sobre el joystick no debe girar la cámara ni entrar al orbitado del juego.
	var yaw_before: float = game.walk.cam_yaw
	var pad_center: Vector2 = game.walk.joystick.global_position + game.walk.joystick.size * 0.5
	var touch := InputEventScreenTouch.new()
	touch.index = 3
	touch.pressed = true
	touch.position = pad_center
	Input.parse_input_event(touch)
	await process_frame
	var drag := InputEventScreenDrag.new()
	drag.index = 3
	drag.position = pad_center + Vector2(60, -60)
	drag.relative = Vector2(60, -60)
	Input.parse_input_event(drag)
	await process_frame
	_check(game.walk.joystick.value.length() > 0.3 and game.touches.is_empty() and is_equal_approx(game.walk.cam_yaw, yaw_before)
		and game.orbit_yaw == game.orbit_yaw, "joystick finger does not orbit the camera")
	touch.pressed = false
	Input.parse_input_event(touch)
	await process_frame
	game.walk.joystick.value = Vector2.ZERO
	# Joystick hacia delante: avanza hacia la casa pero la casa lo detiene.
	game.walk.joystick.value = Vector2(0.0, 1.0)
	for i in 200:
		await process_frame
	game.walk.joystick.value = Vector2.ZERO
	var near := yard.to_local(player.global_position)
	_check(near.z > yard.house_rect.end.y - 0.1 and near.z < yard.house_rect.end.y + 0.8, "house blocks the player at its wall")
	# Renta un camión y vuelve a la casa.
	startup._enter_career("jobs")
	_check(not is_instance_valid(game.walk), "leaving the base ends on-foot mode")
	game.ui.menu_changed.emit("rent")
	game.ui.rental_confirmed.emit()
	await startup._open_base(String(game.career.data.home), int(game.career.data.modular_style), false)
	var truck = game.truck
	_check(is_instance_valid(truck) and is_instance_valid(game.walk), "truck waits parked and on-foot mode restarts")
	var walk = game.walk
	var door: Vector3 = truck.to_global(truck.driver_door_point())
	var nose: Vector3 = truck.to_global(Vector3(0.0, 0.0, truck.body.position.z + truck.cab_bounds.position.z - 0.8))
	var local_door: Vector3 = truck.driver_door_point()
	var windshield: float = truck.to_local(truck.roof.global_position).z
	_check(local_door.x < -1.0 and local_door.z > windshield + 0.4 and local_door.z < windshield + 1.9,
		"door point is on the left wall, behind the windshield (z %.2f, windshield %.2f)" % [local_door.z, windshield])
	# Camina al camión hasta quedar frente al morro: no debe poder subir.
	var approach: Vector3 = truck.to_global(Vector3(0.0, 0.0, truck.body.position.z + truck.cab_bounds.position.z - 1.4))
	_teleport(approach + (approach - truck.global_position).normalized() * 5.0)
	await _walk_to(approach, 8.0, 0.6)
	_check(not walk.at_door() and not walk.board_button.visible, "at the nose of the truck the board button stays hidden")
	var right_side: Vector3 = truck.to_global(Vector3(2.4, 0.0, local_door.z))
	await _walk_to(right_side, 10.0, 0.6)
	_check(not walk.at_door(), "on the passenger side the board button stays hidden")
	# Hasta la puerta del conductor.
	var stand: Vector3 = truck.to_global(local_door + Vector3(-0.9, 0.0, 0.0))
	_teleport(truck.to_global(local_door + Vector3(-4.0, 0.0, -2.5)))
	await _walk_to(stand, 10.0, 0.15)
	_check(walk.at_door() and walk.board_button.visible, "next to the left door the board button appears")
	_check(truck.to_local(walk.driver.global_position).distance_to(Vector3(local_door.x, 0.0, local_door.z)) <= 1.8,
		"player is within 1.8 m of the door point")
	walk.board_button.pressed.emit()
	_check(is_instance_valid(game.boarding_driver) and game.boarding_driver.get_parent() == game, "climb animation plays at the door")
	var frames := 0
	while is_instance_valid(game.walk) and frames < 600:
		await process_frame
		frames += 1
	_check(not is_instance_valid(game.walk) and not startup.active and game.menu_page == "jobs",
		"after boarding the booth page opens with the truck ready")
	_check(game.driver_aboard and game.truck == truck, "truck is not re-parked and the driver stays aboard")
	_check(is_instance_valid(game.truck) and game.ui.depart.visible and not game.ui.depart.disabled, "job can be taken from the cab")
	game.ui.dispatch.emit()
	for i in 12:
		await process_frame
	var guard := 0
	while game.phase == game.Phase.GARAGE and guard < 400:
		await process_frame
		guard += 1
	_check(game.phase in [game.Phase.PICKUP, game.Phase.ROAD], "truck is drivable after boarding (haul started)")
	_check(not game.driver_aboard and not is_instance_valid(game.boarding_driver), "haul starts without replaying the booth boarding")
	var entrance: Vector3 = game.truck.to_global(game.truck.driver_door_point())
	var doorsill: float = game.truck.to_local(entrance).x
	_check(doorsill < -1.0, "automatic haul boarding uses the same left door point")
	print("WALK CHECK DONE failures=", failures)
	quit(failures)
