extends Button
## Botón táctil del HUD con icono dibujado por código (sin fuentes ni texturas externas).
## El texto del botón queda como subtítulo bajo el icono; sin texto, el icono se centra.

const TEXT := Color("f3eee1")
const ACCENT := Color("ffd080")
const MUTED := Color("9fb4b0")

var icon_name := ""
## Letra grande opcional (marcha D/R, P del freno de mano).
var glyph := ""
var lit := false:
	set(value):
		if lit != value:
			lit = value
			queue_redraw()

func setup(kind: String, caption := "", height := 60.0) -> Button:
	icon_name = kind
	text = caption
	custom_minimum_size.y = height
	focus_mode = Control.FOCUS_NONE
	add_theme_font_size_override("font_size", 15)
	var margin := 0.0 if caption.is_empty() else height * 0.46
	for state in ["normal", "hover", "pressed", "disabled"]:
		var style := get_theme_stylebox(state, "Button").duplicate() as StyleBoxFlat
		style.content_margin_top = margin
		style.content_margin_bottom = 2.0
		style.content_margin_left = 4.0
		style.content_margin_right = 4.0
		add_theme_stylebox_override(state, style)
	toggled.connect(func(_on: bool) -> void: queue_redraw())
	return self

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED or what == NOTIFICATION_THEME_CHANGED:
		queue_redraw()

func _color() -> Color:
	if disabled:
		return MUTED * Color(1, 1, 1, 0.5)
	return ACCENT if (button_pressed or lit) else TEXT

func _draw() -> void:
	if icon_name == "":
		return
	# Con texto, P y el retardador se dibujan más pequeños y más arriba para no tapar el subtítulo.
	var small := not text.is_empty() and (icon_name == "park" or icon_name == "jake")
	# Freno motor con nivel: el icono se corre a la izquierda y el nivel (I / II) va grande a la derecha.
	var with_level := icon_name == "jake" and glyph != ""
	var center := Vector2(size.x * (0.34 if with_level else 0.5), size.y * (0.5 if text.is_empty() else (0.30 if small else 0.36)))
	var u := minf(size.x, size.y * (1.0 if text.is_empty() else 0.62)) * (0.13 if small else 0.19)
	var c := _color()
	var w := maxf(2.0, u * 0.30)
	match icon_name:
		"camera":
			draw_rect(Rect2(center + Vector2(-2.2, -1.5) * u, Vector2(4.4, 3.0) * u), c, false, w)
			draw_rect(Rect2(center + Vector2(-1.0, -2.2) * u, Vector2(2.0, 0.7) * u), c, true)
			draw_circle(center + Vector2(0, 0.1) * u, 0.9 * u, c, false, w, true)
		"lights":
			draw_arc(center + Vector2(0.6, 0) * u, 1.7 * u, -PI * 0.5, PI * 0.5, 14, c, w, true)
			draw_line(center + Vector2(0.6, -1.7) * u, center + Vector2(0.6, 1.7) * u, c, w, true)
			for i in 3:
				var y := (i - 1) * 1.1
				draw_line(center + Vector2(-0.4, y) * u, center + Vector2(-2.4, y * 1.5) * u, c, w, true)
		"left", "right":
			var s := -1.0 if icon_name == "left" else 1.0
			draw_colored_polygon(PackedVector2Array([
				center + Vector2(s * 2.3, 0) * u, center + Vector2(-s * 0.2, -1.7) * u,
				center + Vector2(-s * 0.2, -0.65) * u, center + Vector2(-s * 2.3, -0.65) * u,
				center + Vector2(-s * 2.3, 0.65) * u, center + Vector2(-s * 0.2, 0.65) * u,
				center + Vector2(-s * 0.2, 1.7) * u]), c)
		"hitch":
			# Cabina y remolque unidos por la quinta rueda.
			draw_rect(Rect2(center + Vector2(-2.6, -1.3) * u, Vector2(3.1, 2.0) * u), c, false, w)
			draw_rect(Rect2(center + Vector2(0.9, -0.4) * u, Vector2(1.7, 1.1) * u), c, true)
			draw_circle(center + Vector2(-1.4, 1.1) * u, 0.45 * u, c, true, -1.0, true)
			draw_circle(center + Vector2(1.7, 1.1) * u, 0.45 * u, c, true, -1.0, true)
		"jake":
			# Freno motor: pistón con resorte; la letra de nivel (I / II) va en la esquina.
			draw_rect(Rect2(center + Vector2(-1.9, -2.2) * u, Vector2(3.8, 1.4) * u), c, false, w)
			var spring := PackedVector2Array()
			for i in 7:
				spring.append(center + Vector2(-1.2 + i * 0.4, 0.5 + (0.9 if i % 2 == 0 else -0.9)) * u)
			draw_polyline(spring, c, w, true)
			if glyph != "":
				var font := get_theme_default_font()
				var fs := 30
				var extent := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
				draw_string(font, Vector2(size.x * 0.74 - extent.x * 0.5, size.y * 0.30 + fs * 0.36), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)
		"sleep":
			draw_arc(center + Vector2(0.3, 0) * u, 1.8 * u, 0.9, TAU - 0.9 + 0.0, 20, c, w * 1.5, true)
			draw_arc(center + Vector2(1.2, 0) * u, 1.3 * u, PI - 0.95, PI + 0.95, 12, c, w, true)
		"map":
			draw_circle(center + Vector2(0, -0.6) * u, 1.35 * u, c, false, w, true)
			draw_line(center + Vector2(-1.0, 0.45) * u, center + Vector2(0, 2.3) * u, c, w, true)
			draw_line(center + Vector2(1.0, 0.45) * u, center + Vector2(0, 2.3) * u, c, w, true)
			draw_circle(center + Vector2(0, -0.6) * u, 0.4 * u, c, true, -1.0, true)
		"gear", "park":
			draw_circle(center, 2.1 * u, c, false, w, true)
			var font := get_theme_default_font()
			var letter := glyph if glyph != "" else ("P" if icon_name == "park" else "D")
			var fs := int(u * 3.1)
			var extent := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			draw_string(font, center + Vector2(-extent.x * 0.5, fs * 0.36), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)
			if icon_name == "park" and not small:
				draw_arc(center, 2.9 * u, PI * 0.78, PI * 1.22, 8, c, w, true)
				draw_arc(center, 2.9 * u, -PI * 0.22, PI * 0.22, 8, c, w, true)
		"cruise":
			draw_arc(center + Vector2(0, 0.6) * u, 2.3 * u, PI * 0.85, PI * 2.15, 18, c, w, true)
			draw_line(center + Vector2(0, 0.6) * u, center + Vector2(1.3, -1.0) * u, c, w * 1.2, true)
			draw_circle(center + Vector2(0, 0.6) * u, 0.35 * u, c, true, -1.0, true)
		"wheel":
			draw_circle(center, 2.1 * u, c, false, w * 1.3, true)
			draw_line(center + Vector2(-2.0, 0.2) * u, center + Vector2(2.0, 0.2) * u, c, w, true)
			draw_line(center, center + Vector2(0, 2.0) * u, c, w, true)
		"arrows":
			draw_colored_polygon(PackedVector2Array([center + Vector2(-2.4, 0) * u,
				center + Vector2(-0.8, -1.3) * u, center + Vector2(-0.8, 1.3) * u]), c)
			draw_colored_polygon(PackedVector2Array([center + Vector2(2.4, 0) * u,
				center + Vector2(0.8, -1.3) * u, center + Vector2(0.8, 1.3) * u]), c)
		"load":
			draw_rect(Rect2(center + Vector2(-2.2, -1.2) * u, Vector2(4.4, 2.6) * u), c, false, w)
			draw_line(center + Vector2(0, -2.4) * u, center + Vector2(0, 0.2) * u, c, w, true)
			draw_line(center + Vector2(-1.0, -0.8) * u, center + Vector2(0, 0.3) * u, c, w, true)
			draw_line(center + Vector2(1.0, -0.8) * u, center + Vector2(0, 0.3) * u, c, w, true)
		"fuel":
			draw_rect(Rect2(center + Vector2(-1.6, -2.0) * u, Vector2(2.4, 4.0) * u), c, false, w)
			draw_line(center + Vector2(0.8, -0.4) * u, center + Vector2(1.9, -0.4) * u, c, w, true)
			draw_line(center + Vector2(1.9, -0.4) * u, center + Vector2(1.9, 1.5) * u, c, w, true)
