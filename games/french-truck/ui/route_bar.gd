extends Control
## Barra de progreso hacia la siguiente parada, con marcas de peaje y gasolinera sobre la barra.

const MeterIcon = preload("res://games/french-truck/ui/meter_icon.gd")

var value := 0.0:
	set(next):
		var clamped := clampf(next, 0.0, 1.0)
		if not is_equal_approx(clamped, value):
			value = clamped
			queue_redraw()
## Marcas: [{f: 0..1 sobre la ruta, kind: "toll" | "pump" | "hotel"}]
var marks: Array = []

func set_marks(next_marks: Array) -> void:
	marks = next_marks
	queue_redraw()

func _draw() -> void:
	var h := 10.0
	var top := (size.y - h) * 0.5
	draw_rect(Rect2(0, top, size.x, h), Color("152c32"), true)
	draw_rect(Rect2(0, top, size.x * value, h), Color("ffd080"), true)
	draw_rect(Rect2(0, top, size.x, h), Color("527471"), false, 1.0)
	for mark in marks:
		var x := size.x * float(mark.f)
		var center := Vector2(x, size.y * 0.5)
		var color := Color("d9534f") if mark.kind == "toll" else (Color("3fae5a") if mark.kind == "pump" else Color("4a7fd4"))
		draw_circle(center, 8.0, Color("081418"), true, -1.0, true)
		draw_circle(center, 6.5, color, true, -1.0, true)
		if mark.kind == "toll":
			draw_line(center + Vector2(-3.0, 0.0), center + Vector2(3.0, -1.5), Color.WHITE, 1.6, true)
		elif mark.kind == "pump":
			draw_rect(Rect2(center + Vector2(-2.0, -3.0), Vector2(3.0, 5.0)), Color.WHITE, true)
		else:
			draw_rect(Rect2(center + Vector2(-3.0, -3.0), Vector2(6.0, 6.0)), Color.WHITE, true)
