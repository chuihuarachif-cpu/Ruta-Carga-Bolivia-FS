extends Control
## Velocímetro de arco: km/h grandes, marcha, crucero y alerta de límite.

const TEXT := Color("f3eee1")
const MUTED := Color("b9cbc7")
const ACCENT := Color("ffd080")
const TRACK := Color("27424a")
const START := PI * 0.75
const SWEEP := PI * 1.5

var kmh := 0.0
var top_kmh := 110.0
var gear := "D"
var cruise_kmh := 0.0
var parked := false
var shown := 0.0
## Lectura compacta (vista de cabina): mismo dibujo a escala reducida para no tapar los relojes del tablero 3D.
var compact := false:
	set(value):
		if value != compact:
			compact = value
			queue_redraw()

func set_values(speed_kmh: float, top: float, gear_name: String, cruise: float, hold: bool) -> void:
	top_kmh = maxf(60.0, ceilf(top / 20.0) * 20.0)
	if absf(speed_kmh - kmh) > 0.2 or gear_name != gear or cruise != cruise_kmh or hold != parked:
		kmh = speed_kmh
		gear = gear_name
		cruise_kmh = cruise
		parked = hold
		queue_redraw()

func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.5 - (5.0 if compact else 8.0)
	var k := 0.55 if compact else 1.0
	draw_circle(center, radius + 4.0, Color("0d1f26d8"), true, -1.0, true)
	draw_arc(center, radius, START, START + SWEEP, 48, TRACK, 11.0 * k, true)
	var fraction := clampf(kmh / top_kmh, 0.0, 1.0)
	var hot := Color("ff8f6d") if fraction > 0.92 else (ACCENT if fraction > 0.01 else TRACK)
	if fraction > 0.01:
		draw_arc(center, radius, START, START + SWEEP * fraction, maxi(4, int(48 * fraction)), hot, 11.0 * k, true)
	var ticks := int(top_kmh / 20.0)
	for i in ticks + 1:
		var angle := START + SWEEP * float(i) / ticks
		var direction := Vector2(cos(angle), sin(angle))
		draw_line(center + direction * (radius - 12.0 * k), center + direction * (radius - 20.0 * k), MUTED, 2.0, true)
	if cruise_kmh > 0.0:
		var angle := START + SWEEP * clampf(cruise_kmh / top_kmh, 0.0, 1.0)
		var direction := Vector2(cos(angle), sin(angle))
		draw_line(center + direction * (radius - 22.0 * k), center + direction * (radius + 5.0 * k), Color("7ee4c5"), 4.0 * k, true)
	var font := get_theme_default_font()
	var number := "%d" % roundi(absf(kmh))
	var number_size := int(radius * 0.74)
	var extent := font.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, number_size)
	draw_string(font, center + Vector2(-extent.x * 0.5, number_size * 0.26), number, HORIZONTAL_ALIGNMENT_LEFT, -1, number_size, TEXT)
	var unit := "km/h"
	var unit_size := int(radius * 0.19)
	extent = font.get_string_size(unit, HORIZONTAL_ALIGNMENT_LEFT, -1, unit_size)
	draw_string(font, center + Vector2(-extent.x * 0.5, number_size * 0.26 + unit_size + 5.0), unit, HORIZONTAL_ALIGNMENT_LEFT, -1, unit_size, MUTED)
	# Insignia de marcha.
	var badge := Rect2(center + Vector2(-23.0 * k, radius * 0.50), Vector2(46, 30) * k)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("ff917b") if gear == "R" else Color("1e3a40")
	style.border_color = ACCENT if parked else Color("6f8d89")
	style.set_border_width_all(2)
	style.set_corner_radius_all(int(9 * k))
	draw_style_box(style, badge)
	var gear_text := "P" if parked and absf(kmh) < 1.0 else gear
	extent = font.get_string_size(gear_text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(22 * k))
	draw_string(font, badge.position + Vector2((badge.size.x - extent.x) * 0.5, 23.0 * k), gear_text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(22 * k), TEXT)
