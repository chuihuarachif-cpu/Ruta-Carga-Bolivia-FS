extends Control
## Joystick virtual flotante-fijo: sigue un solo dedo (por índice) o el ratón en PC, y no
## se ve afectado por otros toques. `value.y` > 0 es avanzar, `value.x` > 0 es la derecha.

const ACCENT := Color("ffd080")
const DEAD_ZONE := 0.14

var value := Vector2.ZERO
var _finger := -2   # -2 libre, -1 ratón, >= 0 índice del dedo

func _ready() -> void:
	custom_minimum_size = Vector2(230, 230)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		if event.pressed and _finger == -2 and _hit(event.position):
			_finger = event.index
			_update(event.position)
			get_viewport().set_input_as_handled()
		elif not event.pressed and event.index == _finger:
			_release()
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index == _finger:
		_update(event.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION \
			and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and _finger == -2 and _hit(event.position):
			_finger = -1
			_update(event.position)
			get_viewport().set_input_as_handled()
		elif not event.pressed and _finger == -1:
			_release()
	elif event is InputEventMouseMotion and _finger == -1 and event.device != InputEvent.DEVICE_ID_EMULATION:
		_update(event.position)
		get_viewport().set_input_as_handled()

func _hit(at: Vector2) -> bool:
	return get_global_rect().grow(18.0).has_point(at)

func _radius() -> float:
	return minf(size.x, size.y) * 0.5

func _update(at: Vector2) -> void:
	var offset := (at - (global_position + size * 0.5)) / maxf(_radius() * 0.8, 1.0)
	if offset.length() > 1.0:
		offset = offset.normalized()
	value = Vector2(offset.x, -offset.y) if offset.length() > DEAD_ZONE else Vector2.ZERO
	queue_redraw()

func _release() -> void:
	_finger = -2
	value = Vector2.ZERO
	queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree() and _finger != -2:
		_release()

func _draw() -> void:
	var center := size * 0.5
	var radius := _radius()
	draw_circle(center, radius, Color(0.05, 0.09, 0.12, 0.38))
	draw_arc(center, radius - 2.0, 0.0, TAU, 48, Color(ACCENT, 0.55), 3.0, true)
	for k in 4:
		var dir := Vector2.UP.rotated(k * PI * 0.5)
		var tip := center + dir * radius * 0.80
		var side := dir.orthogonal()
		draw_colored_polygon(PackedVector2Array([tip + dir * 9.0, tip - dir * 5.0 + side * 9.0, tip - dir * 5.0 - side * 9.0]),
			Color(ACCENT, 0.5))
	var knob := center + Vector2(value.x, -value.y) * radius * 0.8
	draw_circle(knob, radius * 0.34, Color(ACCENT, 0.30 if value == Vector2.ZERO else 0.62))
	draw_arc(knob, radius * 0.34, 0.0, TAU, 32, ACCENT, 3.0, true)
