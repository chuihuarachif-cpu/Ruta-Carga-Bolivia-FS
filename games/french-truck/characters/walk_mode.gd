extends CanvasLayer
## Modo a pie en la casa: el jugador aparece frente a su puerta mirando la casa, camina con un joystick
## (o WASD), gira la vista arrastrando y, junto a la puerta izquierda de su camión, puede subir.
## Solo existe mientras se camina; al salir se libera por completo.

const WalkingDriver = preload("res://games/french-truck/characters/walking_driver.gd")
const Joystick = preload("res://games/french-truck/ui/virtual_joystick.gd")
const LogisticsParking = preload("res://games/french-truck/world/logistics_parking.gd")
const UI = preload("res://games/french-truck/ui/ui_theme.gd")

signal boarded

const RADIUS := 0.34
const REACH := 1.8
const START_DISTANCE := 3.6
const CAMERA_DISTANCE := 3.5

var game: Node
var yard: Node3D
var driver: Node3D
var joystick: Control
var board_button: Button
var hint: Label
var cam_yaw := 0.0
var cam_pitch := 0.24
var can_board := false
var boarding := false
var finished := false
var _ground := Callable()
var _blockers: Array = []
var _drag := -2
var _mouse_drag := false
var _pivot := Vector3.ZERO
var _boarding_camera := false

func begin(host: Node) -> void:
	game = host
	yard = host.garage_set
	layer = 6
	var level_y := yard.global_position.y + 0.02
	_ground = func(_point: Vector3) -> float: return level_y
	var start: Vector3 = yard.to_global(yard.house_door + Vector3(0.0, 0.0, START_DISTANCE))
	driver = WalkingDriver.new()
	driver.name = "JugadorAPie"
	driver.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	host.add_child(driver)
	driver.setup(_ground, start, yard.rotation.y)
	cam_yaw = yard.rotation.y
	_collect_blockers()
	_build_ui()
	_pivot = driver.global_position + Vector3.UP * 1.5
	_update_camera(1.0)

func _collect_blockers() -> void:
	_blockers.clear()
	if yard.house_rect.has_area():
		_blockers.append({"node": yard, "rect": yard.house_rect.grow(0.2)})
	for rect in LogisticsParking.walk_blockers(yard.lot_level):
		_blockers.append({"node": yard, "rect": rect})
	var truck: Node3D = game.truck
	if not is_instance_valid(truck):
		return
	var tractor := _footprint(truck, [truck.body, truck.axles])
	if tractor.has_area():
		_blockers.append({"node": truck, "rect": tractor.grow(-0.05)})
	if truck.trailer != null:
		var box := _footprint(truck.trailer, [truck.trailer])
		if box.has_area():
			_blockers.append({"node": truck.trailer, "rect": box.grow(-0.05)})

## Huella (x, z) en el marco de `frame` de todas las mallas visibles bajo `roots`.
func _footprint(frame: Node3D, roots: Array) -> Rect2:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var inverse := frame.global_transform.affine_inverse()
	for root: Node in roots:
		if root == null:
			continue
		var meshes: Array = root.find_children("*", "MeshInstance3D", true, false)
		if root is MeshInstance3D:
			meshes.append(root)
		for node in meshes:
			var mesh := node as MeshInstance3D
			if mesh.mesh == null or not mesh.is_visible_in_tree():
				continue
			var box := mesh.mesh.get_aabb()
			if box.size.y < 0.05:
				continue
			var to_frame := inverse * mesh.global_transform
			for i in 8:
				var corner := to_frame * (box.position + box.size * Vector3(i & 1, (i >> 1) & 1, (i >> 2) & 1))
				lo = lo.min(Vector2(corner.x, corner.z))
				hi = hi.max(Vector2(corner.x, corner.z))
	if lo.x == INF:
		return Rect2()
	return Rect2(lo, hi - lo)

func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.theme = game.ui.root.theme
	joystick = Joystick.new()
	joystick.name = "Joystick"
	root.add_child(joystick)
	joystick.anchor_top = 1.0
	joystick.anchor_bottom = 1.0
	joystick.offset_left = 36.0
	joystick.offset_right = 266.0
	joystick.offset_top = -266.0
	joystick.offset_bottom = -36.0
	board_button = Button.new()
	board_button.name = "SubirAlCamion"
	board_button.text = "Subir al camión"
	board_button.focus_mode = Control.FOCUS_NONE
	UI.style_button(board_button, "primary")
	board_button.add_theme_font_size_override("font_size", 30)
	root.add_child(board_button)
	board_button.anchor_left = 1.0
	board_button.anchor_right = 1.0
	board_button.anchor_top = 1.0
	board_button.anchor_bottom = 1.0
	board_button.offset_left = -430.0
	board_button.offset_right = -36.0
	board_button.offset_top = -190.0
	board_button.offset_bottom = -70.0
	board_button.pressed.connect(board)
	board_button.hide()
	hint = Label.new()
	hint.name = "Pista"
	hint.add_theme_font_size_override("font_size", 22)
	hint.add_theme_color_override("font_color", Color("f3eee1"))
	hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	hint.add_theme_constant_override("outline_size", 6)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(hint)
	hint.anchor_left = 0.2
	hint.anchor_right = 0.8
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_top = -52.0
	hint.offset_bottom = -12.0

## Empuja un punto del mundo fuera de la casa, las vallas, el camión y el remolque.
func resolve(point: Vector3) -> Vector3:
	var result := point
	for pass_index in 2:
		for entry: Dictionary in _blockers:
			var node: Node3D = entry.node
			if not is_instance_valid(node):
				continue
			var local := node.to_local(result)
			var rect: Rect2 = (entry.rect as Rect2).grow(RADIUS)
			if not rect.has_point(Vector2(local.x, local.z)):
				continue
			var gaps := [local.x - rect.position.x, rect.end.x - local.x, local.z - rect.position.y, rect.end.y - local.z]
			var best := 0
			for i in 4:
				if gaps[i] < gaps[best]:
					best = i
			match best:
				0: local.x = rect.position.x
				1: local.x = rect.end.x
				2: local.z = rect.position.y
				_: local.z = rect.end.y
			var y := result.y
			result = node.to_global(local)
			result.y = y
	var inside := yard.to_local(result)
	inside.x = clampf(inside.x, 4.0, LogisticsParking.x_end(yard.lot_level) + 8.0)
	inside.z = clampf(inside.z, -78.0, 40.0)
	var level := result.y
	result = yard.to_global(inside)
	result.y = level
	return result

func input_vector() -> Vector2:
	var keys := Vector2(
		float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT))
			- float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)),
		float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP))
			- float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)))
	var total: Vector2 = joystick.value + keys
	return total.limit_length(1.0)

## Dirección del mundo para una entrada (x derecha, y adelante) según hacia dónde mira la cámara.
func world_direction(input: Vector2) -> Vector3:
	var forward := Vector3(-sin(cam_yaw), 0.0, -cos(cam_yaw))
	var right := Vector3(cos(cam_yaw), 0.0, -sin(cam_yaw))
	return forward * input.y + right * input.x

func door_distance() -> float:
	var truck: Node3D = game.truck
	if not is_instance_valid(truck) or not is_instance_valid(driver):
		return INF
	var door: Vector3 = truck.driver_door_point()
	var local: Vector3 = truck.to_local(driver.global_position)
	return Vector2(local.x - door.x, local.z - door.z).length()

## Solo se sube por el lado izquierdo (conductor) y a menos de REACH de la puerta.
func at_door() -> bool:
	var truck: Node3D = game.truck
	if finished or boarding or not is_instance_valid(truck) or not is_instance_valid(driver):
		return false
	var door: Vector3 = truck.driver_door_point()
	var local: Vector3 = truck.to_local(driver.global_position)
	return local.x < door.x + 0.4 and door_distance() <= REACH

func _process(dt: float) -> void:
	if finished:
		return
	if boarding:
		if not is_instance_valid(game.boarding_driver):
			finished = true
			boarded.emit()
			return
	else:
		driver.walk(dt, world_direction(input_vector()), resolve)
		can_board = at_door()
		board_button.visible = can_board
		hint.text = _hint()
	_update_camera(dt)

func _hint() -> String:
	if can_board:
		return "Pulsa el botón (o E) para subir por la puerta del conductor"
	var truck: Node3D = game.truck
	if not is_instance_valid(truck):
		return "Aún no tienes camión: renta uno en «Rentar camión y remolque»"
	return "Tu camión está a %d m · camina hasta la puerta izquierda" % roundi(truck.global_position.distance_to(driver.global_position))

func board() -> void:
	if not can_board or boarding or finished:
		return
	boarding = true
	var from := driver.global_position
	_pivot = from + Vector3.UP * 1.5
	driver.queue_free()
	driver = null
	joystick.hide()
	board_button.hide()
	hint.hide()
	game._board_driver(from, _ground)
	_boarding_camera = true

func _update_camera(dt: float) -> void:
	var camera: Camera3D = game.camera
	camera.fov = 62.0
	var smooth := 1.0 - exp(-8.0 * dt)
	if _boarding_camera:
		if is_instance_valid(game.boarding_driver) and is_instance_valid(game.truck):
			var truck: Node3D = game.truck
			var wanted := truck.to_global(truck.driver_door_point() + Vector3(-5.0, 1.7, 3.0))
			_pivot = _pivot.lerp(game.boarding_driver.global_position + Vector3.UP * 1.1, smooth)
			camera.global_position = camera.global_position.lerp(wanted, 1.0 - exp(-3.0 * dt))
			camera.look_at(_pivot)
		return
	if not is_instance_valid(driver):
		return
	var target := driver.global_position + Vector3.UP * 1.5
	_pivot = target if dt >= 1.0 else _pivot.lerp(target, smooth)
	var right := Vector3(cos(cam_yaw), 0.0, -sin(cam_yaw))
	var offset := Vector3(sin(cam_yaw) * cos(cam_pitch), sin(cam_pitch), cos(cam_yaw) * cos(cam_pitch)) * CAMERA_DISTANCE
	var eye := resolve(_pivot + offset + right * 0.45)
	eye.y = maxf(eye.y, yard.global_position.y + 0.6)
	camera.global_position = eye
	camera.look_at(_pivot + right * 0.3 + Vector3.UP * 0.05)

func _unhandled_input(event: InputEvent) -> void:
	if finished or boarding:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E:
		board()
	elif event is InputEventScreenTouch:
		if event.pressed and _drag == -2 and not _over_ui(event.position):
			_drag = event.index
		elif not event.pressed and event.index == _drag:
			_drag = -2
	elif event is InputEventScreenDrag and event.index == _drag:
		turn(event.relative)
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION \
			and event.button_index == MOUSE_BUTTON_LEFT:
		_mouse_drag = event.pressed and not _over_ui(event.position)
	elif event is InputEventMouseMotion and _mouse_drag and event.device != InputEvent.DEVICE_ID_EMULATION:
		turn(event.relative)

func turn(relative: Vector2) -> void:
	cam_yaw = wrapf(cam_yaw - relative.x * 0.0062, -PI, PI)
	cam_pitch = clampf(cam_pitch + relative.y * 0.004, 0.02, 1.1)

func _over_ui(at: Vector2) -> bool:
	if board_button.visible and board_button.get_global_rect().has_point(at):
		return true
	var startup: Node = game.startup
	if is_instance_valid(startup) and is_instance_valid(startup.screen):
		for button: Node in startup.screen.find_children("*", "Button", true, false):
			var control := button as Control
			if control.is_visible_in_tree() and control.get_global_rect().has_point(at):
				return true
	return false

func end() -> void:
	finished = true
	if is_instance_valid(driver):
		driver.queue_free()
	queue_free()
