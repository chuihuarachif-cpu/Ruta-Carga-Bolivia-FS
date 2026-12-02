extends Button
## Minimapa circular orientado al rumbo: ruta, destino y puntos de interés (peaje, gasolinera,
## hotel, taller). Los puntos fuera del círculo salen como flechas en el borde (máximo 2).

const GUIDE := Color("3f5f60")
const ROAD := Color("c5e2da")
const PLAYER := Color("7ee4c5")
const DESTINATION := Color("ffd080")
const DISC := Color("0f232af0")
const RIM := Color("6f9490")
const OUTLINE := Color("081418")
## Tipos de punto de interés; el índice en esta lista es el que guarda poi_kind.
const KINDS := ["toll", "gas", "hotel", "taller", "town", "lookout", "control"]
const KIND_COLOR := {"toll": Color("d9534f"), "gas": Color("3fae5a"), "hotel": Color("4a7fd4"), "taller": Color("8a9aa0"), "town": Color("ffd080"), "lookout": Color("b07d4f"), "control": Color("3d7fd9")}
const KIND_TITLE := {"toll": "Peaje", "gas": "Gasolinera", "hotel": "Hotel", "taller": "Taller", "lookout": "Mirador", "control": "Control"}

var road := PackedVector2Array()
var destination := Vector2.ZERO
var direction := Vector2.UP
## Puntos de interés: tipo, nombre, posición en el marco del minimapa y distancia (km) por delante.
## Se reservan en update_pois (al cambiar de página) y se rellenan cada tick sin crear arrays nuevos.
var poi_kind := PackedInt32Array()
var poi_name := PackedStringArray()
var poi_pos := PackedVector2Array()
var poi_ahead := PackedFloat32Array()
var rim_best := PackedInt32Array()

func _init() -> void:
	focus_mode = Control.FOCUS_NONE
	flat = true
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())

func update_route(points: PackedVector2Array, target: Vector2, heading: Vector2) -> void:
	road = points
	destination = target
	direction = heading
	queue_redraw()

## Cambia la lista de puntos (solo al cambiar de página): defs = [{kind, name}] con kind de KINDS.
func update_pois(defs: Array) -> void:
	var count := defs.size()
	poi_kind.resize(count)
	poi_name.resize(count)
	poi_pos.resize(count)
	poi_ahead.resize(count)
	for i in count:
		var def: Dictionary = defs[i]
		poi_kind[i] = KINDS.find(String(def.get("kind", "")))
		poi_name[i] = String(def.get("name", ""))
	queue_redraw()

## Posición (marco del minimapa, como la ruta) y distancia en km de un punto; sin asignaciones nuevas.
func set_poi_frame(index: int, pos: Vector2, ahead_km: float) -> void:
	if index < 0 or index >= poi_pos.size():
		return
	poi_pos[index] = pos
	poi_ahead[index] = ahead_km

func _has_point(point: Vector2) -> bool:
	return point.distance_to(size * 0.5) <= minf(size.x, size.y) * 0.5

func _clip(from: Vector2, to: Vector2, middle: Vector2, radius: float) -> PackedVector2Array:
	# Recorta el segmento al círculo del minimapa.
	var inside_from := from.distance_to(middle) <= radius
	var inside_to := to.distance_to(middle) <= radius
	if inside_from and inside_to:
		return PackedVector2Array([from, to])
	var step := to - from
	var f := from - middle
	var a := step.dot(step)
	if a < 0.0001:
		return PackedVector2Array()
	var b := 2.0 * f.dot(step)
	var c := f.dot(f) - radius * radius
	var disc := b * b - 4.0 * a * c
	if disc < 0.0:
		return PackedVector2Array()
	var root := sqrt(disc)
	var t0 := clampf((-b - root) / (2.0 * a), 0.0, 1.0)
	var t1 := clampf((-b + root) / (2.0 * a), 0.0, 1.0)
	if t1 - t0 < 0.001:
		return PackedVector2Array()
	return PackedVector2Array([from + step * t0, from + step * t1])

func _draw() -> void:
	var middle := size * 0.5
	var radius := minf(size.x, size.y) * 0.5 - 3.0
	draw_circle(middle, radius, DISC, true, -1.0, true)
	var vehicle := middle + Vector2(0, radius * 0.38)
	var scale_m := radius * 0.92 / 330.0
	var inner := radius - 6.0
	for pass_index in 2:
		for i in range(1, road.size()):
			var piece := _clip(vehicle + road[i - 1] * scale_m, vehicle + road[i] * scale_m, middle, inner)
			if piece.size() == 2:
				draw_line(piece[0], piece[1], GUIDE if pass_index == 0 else ROAD, 9.0 if pass_index == 0 else 3.6, true)
	var goal := vehicle + destination * scale_m
	var to_goal := goal - middle
	if to_goal.length() > inner - 8.0:
		var rim_point := middle + to_goal.normalized() * (inner - 6.0)
		var pointing := to_goal.normalized()
		draw_colored_polygon(PackedVector2Array([rim_point + pointing * 8.0,
			rim_point - pointing * 6.0 + pointing.orthogonal() * 7.0,
			rim_point - pointing * 6.0 - pointing.orthogonal() * 7.0]), DESTINATION)
	else:
		draw_circle(goal, 7.0, DESTINATION, true, -1.0, true)
		draw_circle(goal, 3.0, GUIDE, true, -1.0, true)
	_draw_pois(middle, vehicle, scale_m, inner)
	var right := direction.orthogonal()
	draw_colored_polygon(PackedVector2Array([
		vehicle + direction * 13.0,
		vehicle - direction * 9.0 + right * 8.0,
		vehicle - direction * 4.0,
		vehicle - direction * 9.0 - right * 8.0,
	]), PLAYER)
	draw_arc(middle, radius, 0.0, TAU, 56, RIM, 3.0, true)

func _draw_pois(middle: Vector2, vehicle: Vector2, scale_m: float, inner: float) -> void:
	var font := get_theme_default_font()
	rim_best.resize(KINDS.size())
	rim_best.fill(-1)
	for i in poi_kind.size():
		var kind := poi_kind[i]
		if kind < 0 or i >= poi_pos.size():
			continue
		var at := vehicle + poi_pos[i] * scale_m
		if (at - middle).length() <= inner - 10.0:
			_draw_icon(font, KINDS[kind], at, poi_name[i])
		elif poi_ahead[i] > 0.0 and KINDS[kind] != "town":
			# Entre los que quedan fuera y están delante, el más cercano de cada tipo.
			if rim_best[kind] < 0 or poi_ahead[i] < poi_ahead[rim_best[kind]]:
				rim_best[kind] = i
	var first_angle := 0.0
	for pick in 2:
		var chosen := -1
		for kind in KINDS.size():
			var candidate := rim_best[kind]
			if candidate >= 0 and (chosen < 0 or poi_ahead[candidate] < poi_ahead[chosen]):
				chosen = candidate
		if chosen < 0:
			break
		rim_best[poi_kind[chosen]] = -1
		var angle := (vehicle + poi_pos[chosen] * scale_m - middle).angle()
		if pick == 0:
			first_angle = angle
		var shift := 0.0
		var gap := wrapf(angle - first_angle, -PI, PI)
		if pick == 1 and absf(gap) < deg_to_rad(18.0):
			shift = deg_to_rad(18.0) * (1.0 if gap >= 0.0 else -1.0) - gap
		_draw_rim_marker(font, chosen, pick, shift, middle, vehicle, scale_m, inner)

func _draw_icon(font: Font, kind: String, at: Vector2, label: String) -> void:
	var color: Color = KIND_COLOR[kind]
	var radius := 8.0 if kind == "town" else 7.0
	draw_circle(at, radius + 2.0, OUTLINE, true, -1.0, true)
	draw_circle(at, radius, color, true, -1.0, true)
	match kind:
		"toll":
			# Barrera de peaje: poste y barra inclinada.
			draw_line(at + Vector2(-4.0, 0.0), at + Vector2(4.0, -3.0), Color.WHITE, 2.0, true)
			draw_circle(at + Vector2(-4.0, 1.0), 1.2, Color.WHITE, true, -1.0, true)
		"gas":
			# Surtidor: cuerpo y manguera.
			draw_rect(Rect2(at + Vector2(-3.0, -4.0), Vector2(5.0, 8.0)), Color.WHITE)
			draw_line(at + Vector2(2.0, -1.0), at + Vector2(4.0, 2.0), Color.WHITE, 1.2, true)
		"hotel":
			var ext := font.get_string_size("H", HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
			draw_string(font, at + Vector2(-ext.x * 0.5, 4.0), "H", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
		"taller":
			# Llave inglesa: mango y cabeza.
			draw_line(at + Vector2(-3.0, 3.0), at + Vector2(2.0, -2.0), Color.WHITE, 2.0, true)
			draw_arc(at + Vector2(3.0, -3.0), 2.2, 0.0, TAU, 10, Color.WHITE, 1.6, true)
		"lookout":
			draw_colored_polygon(PackedVector2Array([at + Vector2(0.0, -4.0), at + Vector2(4.0, 3.0), at + Vector2(-4.0, 3.0)]), Color.WHITE)
		"town":
			if not label.is_empty():
				draw_string_outline(font, at + Vector2(10.0, 4.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 4, OUTLINE)
				draw_string(font, at + Vector2(10.0, 4.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, color)

func _draw_rim_marker(font: Font, index: int, row: int, shift: float, middle: Vector2, vehicle: Vector2, scale_m: float, inner: float) -> void:
	var at := vehicle + poi_pos[index] * scale_m
	var dir := (at - middle).normalized().rotated(shift)
	var side := dir.orthogonal()
	var rim := middle + dir * (inner - 7.0)
	var kind: String = KINDS[poi_kind[index]]
	var color: Color = KIND_COLOR[kind]
	draw_colored_polygon(PackedVector2Array([rim + dir * 9.0, rim - dir * 6.0 + side * 7.0, rim - dir * 6.0 - side * 7.0]), color)
	var label := _format_distance(poi_ahead[index])
	# Etiquetas en filas fijas bajo el borde superior (una por flecha), para que no se pisen.
	var label_at := Vector2(middle.x, middle.y - inner + 30.0 + 18.0 * row)
	var extent := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
	var start := label_at - Vector2(extent.x * 0.5, 0.0)
	draw_rect(Rect2(start + Vector2(-5.0, -12.0), Vector2(extent.x + 10.0, 16.0)), Color(0.03, 0.08, 0.10, 0.72))
	draw_string_outline(font, start, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, OUTLINE)
	draw_string(font, start, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, color)

## "450 m" o "1,2 km" (coma decimal, como en el resto de la interfaz).
func _format_distance(km: float) -> String:
	if km < 1.0:
		return "%d m" % roundi(km * 1000.0)
	return ("%.1f km" % km).replace(".", ",")
