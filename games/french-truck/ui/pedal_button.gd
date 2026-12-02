extends Control
## Pedal táctil grande: dibuja una placa con estrías antideslizantes, se hunde al pulsar y
## muestra la fuerza aplicada. El TouchScreenButton hijo envía la acción de entrada.

const TEXT := Color("f3eee1")
const ACCENT := Color("ffd080")

var input_action := ""
var caption := ""
var tint := Color("5f7f7b")
var chevron := 0          # -1 izquierda, 1 derecha, 0 ninguno
var amount := 0.0

func setup(action_name: String, title: String, color: Color, arrow := 0) -> void:
	input_action = action_name
	caption = title
	tint = color
	chevron = arrow
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var area := TouchScreenButton.new()
	area.name = "Toque"
	area.action = action_name
	area.shape_centered = false
	add_child(area)
	resized.connect(_fit_touch.bind(area))
	_fit_touch(area)

func _fit_touch(area: TouchScreenButton) -> void:
	var hit := RectangleShape2D.new()
	hit.size = size
	area.shape = hit
	area.shape_centered = true
	area.position = size * 0.5

func _process(_dt: float) -> void:
	var now := Input.get_action_strength(input_action)
	if not is_equal_approx(now, amount):
		amount = now
		queue_redraw()

func _draw() -> void:
	var pressed := amount > 0.05
	var inset := 5.0 * amount
	var rect := Rect2(Vector2(0, inset), size - Vector2(0, inset))
	var base := tint.darkened(0.42) if not pressed else tint.lerp(ACCENT, 0.18)
	var face := StyleBoxFlat.new()
	face.bg_color = Color(base.r, base.g, base.b, 0.80 if not pressed else 0.94)
	face.border_color = ACCENT if pressed else Color("7f9d99")
	face.set_border_width_all(3 if pressed else 2)
	face.set_corner_radius_all(18)
	face.shadow_size = 0 if pressed else 5
	face.shadow_color = Color(0, 0, 0, 0.35)
	draw_style_box(face, rect)
	# Estrías antideslizantes.
	var ribs := 5 if chevron == 0 else 0
	for i in ribs:
		var y := rect.position.y + rect.size.y * (0.2 + 0.13 * i)
		draw_line(Vector2(rect.position.x + 18, y), Vector2(rect.end.x - 18, y), Color(1, 1, 1, 0.13), 3.0, true)
	if chevron != 0:
		var c := rect.get_center()
		var s := chevron as float
		var k := minf(size.x, size.y) * 0.22
		draw_polyline(PackedVector2Array([c + Vector2(-s * k * 0.5, -k), c + Vector2(s * k * 0.6, 0), c + Vector2(-s * k * 0.5, k)]),
			ACCENT if pressed else TEXT, 7.0, true)
	else:
		var font := get_theme_default_font()
		var fs := 25 if size.x > 120 else 21
		var extent := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_string(font, Vector2((size.x - extent.x) * 0.5, rect.end.y - 17.0), caption,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ACCENT if pressed else TEXT)
		# Barra de recorrido del pedal.
		var gauge := Rect2(rect.position.x + 18, rect.position.y + 14, rect.size.x - 36, 7)
		draw_rect(gauge, Color(0, 0, 0, 0.35), true)
		draw_rect(Rect2(gauge.position, Vector2(gauge.size.x * amount, gauge.size.y)), ACCENT, true)
