extends Control
## Volante táctil: arrastra en horizontal; la fuerza de giro crece con curva suave y el volante
## vuelve solo al centro al soltar (la entrada se libera al instante).

const RIM := Color("a8c8c2")
const SPOKE := Color("7ea19e")
const ACCENT := Color("ffd080")
const TRAVEL := 92.0

var finger := -1
var angle := 0.0
var shown := 0.0
var start_x := 0.0

func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and finger == -1:
			finger = event.index
			start_x = event.position.x
		elif not event.pressed and event.index == finger:
			release_wheel()
		accept_event()
	elif event is InputEventScreenDrag and event.index == finger:
		angle = clampf((event.position.x - start_x) / TRAVEL, -1.0, 1.0)
		# Curva suave: precisión cerca del centro y giro completo en el tope.
		var strength := signf(angle) * (0.5 * absf(angle) + 0.5 * angle * angle)
		if strength < 0.0:
			Input.action_press("truck_left", -strength)
			Input.action_release("truck_right")
		else:
			Input.action_press("truck_right", strength)
			Input.action_release("truck_left")
		accept_event()

func release_wheel() -> void:
	if finger == -1 and is_zero_approx(angle):
		return
	finger = -1
	angle = 0.0
	Input.action_release("truck_left")
	Input.action_release("truck_right")

func _process(dt: float) -> void:
	if not is_equal_approx(shown, angle):
		shown = move_toward(shown, angle, dt * (9.0 if finger == -1 else 14.0))
		queue_redraw()

func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x * 0.5, size.y * 0.5) - 6.0
	var turn := shown * 1.35
	draw_circle(center, radius, Color("0f2830d8"), true, -1.0, true)
	draw_arc(center, radius - 5.0, 0.0, TAU, 40, RIM, 9.0, true)
	for arm in 3:
		var direction := Vector2.from_angle(arm * TAU / 3.0 + PI * 0.5 + turn)
		draw_line(center, center + direction * (radius - 8.0), SPOKE, 7.0, true)
	draw_circle(center, 15.0, Color("456b70"), true, -1.0, true)
	# Marca superior: indica el giro aplicado.
	var top := center + Vector2.from_angle(-PI * 0.5 + turn) * (radius - 5.0)
	draw_circle(top, 6.0, ACCENT, true, -1.0, true)
