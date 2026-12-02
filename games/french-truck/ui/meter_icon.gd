extends Control
## Icono de un medidor del HUD (diésel, motor, frenos, llantas, descanso), dibujado con primitivas.

var kind := "fuel":
	set(next):
		if next != kind:
			kind = next
			queue_redraw()
var tint := Color("7dc9bf")

func _draw() -> void:
	var c := size * 0.5
	var u := minf(size.x, size.y) * 0.5
	var line := maxf(1.5, u * 0.14)
	match kind:
		"fuel":
			# Surtidor: cuerpo, pantalla y manguera.
			draw_rect(Rect2(c + Vector2(-0.55, -0.7) * u, Vector2(0.9, 1.4) * u), tint, false, line)
			draw_rect(Rect2(c + Vector2(-0.35, -0.5) * u, Vector2(0.5, 0.3) * u), tint, true)
			draw_line(c + Vector2(0.35, -0.5) * u, c + Vector2(0.75, -0.2) * u, tint, line, true)
			draw_line(c + Vector2(0.75, -0.2) * u, c + Vector2(0.75, 0.6) * u, tint, line, true)
		"engine":
			# Temperatura del motor: termómetro con bulbo.
			draw_circle(c + Vector2(0, 0.55) * u, 0.3 * u, tint, true, -1.0, true)
			draw_rect(Rect2(c + Vector2(-0.12, -0.8) * u, Vector2(0.24, 1.2) * u), tint, true)
			draw_arc(c, 0.85 * u, 0.0, TAU, 20, tint, line, true)
		"brake":
			# Disco de freno: aro, cubo y ventilación.
			draw_arc(c, 0.85 * u, 0.0, TAU, 24, tint, line, true)
			draw_circle(c, 0.3 * u, tint, true, -1.0, true)
			for i in 5:
				var a := TAU * float(i) / 5.0
				draw_line(c + Vector2(cos(a), sin(a)) * 0.4 * u, c + Vector2(cos(a), sin(a)) * 0.7 * u, tint, line * 0.8, true)
		"tyre":
			# Llanta: neumático y cubo.
			draw_arc(c, 0.85 * u, 0.0, TAU, 24, tint, line * 1.3, true)
			draw_arc(c, 0.45 * u, 0.0, TAU, 16, tint, line, true)
			draw_circle(c, 0.12 * u, tint, true, -1.0, true)
		"toll":
			# Peaje: disco rojo con barrera blanca (igual que el minimapa).
			draw_circle(c, u * 0.9, Color("d9534f"), true, -1.0, true)
			draw_line(c + Vector2(-0.5, 0.0) * u, c + Vector2(0.5, -0.3) * u, Color.WHITE, line * 1.3, true)
			draw_circle(c + Vector2(-0.5, 0.05) * u, u * 0.12, Color.WHITE, true, -1.0, true)
		"pump":
			# Gasolinera: disco verde con surtidor blanco (igual que el minimapa).
			draw_circle(c, u * 0.9, Color("3fae5a"), true, -1.0, true)
			draw_rect(Rect2(c + Vector2(-0.3, -0.45) * u, Vector2(0.5, 0.85) * u), Color.WHITE, true)
			draw_line(c + Vector2(0.2, -0.1) * u, c + Vector2(0.45, 0.3) * u, Color.WHITE, line, true)
		"car":
			# Autos: carrocería baja con dos ruedas.
			draw_rect(Rect2(c + Vector2(-0.9, -0.2) * u, Vector2(1.8, 0.7) * u), tint, false, line)
			draw_rect(Rect2(c + Vector2(-0.45, -0.7) * u, Vector2(0.9, 0.5) * u), tint, false, line)
			draw_circle(c + Vector2(-0.5, 0.6) * u, 0.22 * u, tint, true, -1.0, true)
			draw_circle(c + Vector2(0.5, 0.6) * u, 0.22 * u, tint, true, -1.0, true)
		"box":
			# Carga general: caja con cinta.
			draw_rect(Rect2(c + Vector2(-0.75, -0.75) * u, Vector2(1.5, 1.5) * u), tint, false, line)
			draw_line(c + Vector2(-0.75, 0.0) * u, c + Vector2(0.75, 0.0) * u, tint, line * 0.8, true)
			draw_line(c + Vector2(0.0, -0.75) * u, c + Vector2(0.0, 0.75) * u, tint, line * 0.8, true)
		"crate":
			# Cajas de fruta y verdura: rejilla de tablas.
			draw_rect(Rect2(c + Vector2(-0.8, -0.6) * u, Vector2(1.6, 1.3) * u), tint, false, line)
			for i in 3:
				var y := -0.6 + 0.43 * float(i + 1)
				draw_line(c + Vector2(-0.8, y) * u, c + Vector2(0.8, y) * u, tint, line * 0.7, true)
		"livestock":
			# Ganado: cuerpo, cabeza y patas.
			draw_rect(Rect2(c + Vector2(-0.6, -0.35) * u, Vector2(1.1, 0.6) * u), tint, true)
			draw_circle(c + Vector2(0.7, -0.5) * u, 0.3 * u, tint, true, -1.0, true)
			for x in [-0.45, -0.15, 0.2, 0.5]:
				draw_line(c + Vector2(x, 0.25) * u, c + Vector2(x, 0.8) * u, tint, line, true)
		"logs":
			# Troncos: tres círculos apilados.
			draw_circle(c + Vector2(-0.4, 0.3) * u, 0.35 * u, tint, false, line, true)
			draw_circle(c + Vector2(0.4, 0.3) * u, 0.35 * u, tint, false, line, true)
			draw_circle(c + Vector2(0.0, -0.4) * u, 0.35 * u, tint, false, line, true)
		"sack":
			# Sacos de papa: bolsa con nudo.
			draw_colored_polygon(PackedVector2Array([c + Vector2(-0.5, -0.4) * u, c + Vector2(0.5, -0.4) * u, c + Vector2(0.85, 0.8) * u, c + Vector2(-0.85, 0.8) * u]), tint)
			draw_rect(Rect2(c + Vector2(-0.3, -0.7) * u, Vector2(0.6, 0.3) * u), tint, true)
		"fine":
			# Multa: triángulo rojo con signo de admiración.
			draw_colored_polygon(PackedVector2Array([c + Vector2(0.0, -0.9) * u, c + Vector2(0.9, 0.7) * u, c + Vector2(-0.9, 0.7) * u]), Color("d9534f"))
			draw_rect(Rect2(c + Vector2(-0.08, -0.4) * u, Vector2(0.16, 0.7) * u), Color.WHITE, true)
			draw_circle(c + Vector2(0.0, 0.5) * u, 0.09 * u, Color.WHITE, true, -1.0, true)
		"clear":
			# Sin multa: círculo verde con marca de verificación.
			draw_circle(c, u * 0.9, Color("3fae5a"), true, -1.0, true)
			draw_line(c + Vector2(-0.45, 0.05) * u, c + Vector2(-0.1, 0.4) * u, Color.WHITE, line * 1.4, true)
			draw_line(c + Vector2(-0.1, 0.4) * u, c + Vector2(0.5, -0.4) * u, Color.WHITE, line * 1.4, true)
		"rest":
			# Cama o luna: media luna.
			draw_circle(c, 0.8 * u, tint, true, -1.0, true)
			draw_circle(c + Vector2(0.4, -0.2) * u, 0.7 * u, Color("13282f"), true, -1.0, true)
