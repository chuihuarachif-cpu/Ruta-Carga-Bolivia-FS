extends Control

const BORDER_PATH := "res://games/french-truck/data/bolivia_outline.json"
const REGIONS_PATH := "res://games/french-truck/data/departamentos.json"
const PROVINCE_PATH := "res://games/french-truck/data/provinces.json"
const NETWORK_PATH := "res://games/french-truck/data/corridors.json"
const POINTS := {
	"tarija": Vector2(-64.73, -21.53), "san_lorenzo": Vector2(-64.75, -21.42),
	"el_puente": Vector2(-65.21, -21.15), "camargo": Vector2(-65.21, -20.64),
	"potosi": Vector2(-65.75, -19.59), "sucre": Vector2(-65.26, -19.04),
	"la_paz": Vector2(-68.13, -16.50), "coroico": Vector2(-67.73, -16.19),
	"caranavi": Vector2(-67.55, -15.83), "rurrenabaque": Vector2(-67.53, -14.44),
	"riberalta": Vector2(-66.06, -11.01), "el_sena": Vector2(-67.25, -11.49), "cobija": Vector2(-68.77, -11.03),
	"oruro": Vector2(-67.11, -17.96), "cochabamba": Vector2(-66.16, -17.39),
	"villa_tunari": Vector2(-65.40, -16.97), "santa_cruz": Vector2(-63.18, -17.78)
}
const NAME_POSITIONS := {
	"Pando": Vector2(-67.2, -11.24), "Beni": Vector2(-64.95, -14.1),
	"La Paz": Vector2(-68.18, -15.7), "Oruro": Vector2(-68.01, -18.54),
	"Cochabamba": Vector2(-66.9, -17.6), "Santa Cruz": Vector2(-61.25, -17.18),
	"Potosí": Vector2(-66.85, -20.35), "Chuquisaca": Vector2(-63.25, -20.52),
	"Tarija": Vector2(-63.62, -21.73)
}
## Carreteras troncales (Ruta 1, 3, 4 y 9) y nacionales (resto de las numeradas hasta la 10).
const TRUNK_ROUTES := [1, 3, 4, 9]
const MAIN_ROUTES := [2, 5, 6, 7, 8, 10]
## Prioridad de etiqueta: capitales departamentales y ciudades grandes primero.
const CAPITALS := ["la_paz", "santa_cruz", "cochabamba", "sucre", "oruro", "potosi", "tarija", "trinidad", "cobija"]
const CITIES := ["el_alto", "riberalta", "uyuni", "villazon", "yacuiba", "puerto_suarez", "camiri", "tupiza", "montero",
	"villamontes", "caranavi", "guayaramerin", "copacabana", "desaguadero", "rurrenabaque", "san_ignacio_velasco", "concepcion",
	"challapata", "villa_tunari", "monteagudo", "bermejo", "tambo_quemado", "aiquile", "san_borja"]
const INK := Color("e8f1ee")
const ROUTE_COLOR := Color("ff6a3d")
const AMBER := Color("ffd080")
const READOUT_HEIGHT := 37.0
const DEPARTMENT_COLORS := {
	"Pando": Color("5f9a6b"), "Beni": Color("7bab5a"), "La Paz": Color("b58a62"),
	"Cochabamba": Color("c9a24f"), "Oruro": Color("a9788d"), "Santa Cruz": Color("5f9aa8"),
	"Potosí": Color("8f7fb5"), "Chuquisaca": Color("d08358"), "Tarija": Color("b9617a")
}

signal base_selected(key: String)

var base_options: Array = []
var itinerary: Array = []
var country: Array
var roads: Array = []
var departments: Dictionary
var provinces: Array[Dictionary] = []
var places: Dictionary
var route_shape: Array = []
var home := ""
var zoom := 1.0
var offset := Vector2.ZERO
var start_click := Vector2.ZERO
var moving := false
var selected := ""
var selected_province := ""
var selected_department := ""
var show_readout := true
var framed := false
var touches: Dictionary = {}
var pinch_distance := 0.0

func _ready() -> void:
	country = JSON.parse_string(FileAccess.get_file_as_string(BORDER_PATH))
	roads = JSON.parse_string(FileAccess.get_file_as_string(NETWORK_PATH)).roads
	departments = JSON.parse_string(FileAccess.get_file_as_string(REGIONS_PATH))
	places = JSON.parse_string(FileAccess.get_file_as_string(NETWORK_PATH)).places
	var data: Array = JSON.parse_string(FileAccess.get_file_as_string(PROVINCE_PATH))
	for province: Dictionary in data:
		var rings: Array[PackedVector2Array] = []
		for points in province.rings:
			var ring := PackedVector2Array()
			for point in points:
				ring.append(Vector2(point[0], point[1]))
			rings.append(ring)
		provinces.append({"name": province.name, "department": province.department, "rings": rings})
	clip_contents = true

func set_itinerary(stops: Array, path := []) -> void:
	itinerary = stops
	route_shape = path
	queue_redraw()

func set_base_options(options: Array) -> void:
	base_options = options
	selected = ""
	selected_province = ""
	queue_redraw()

func select_base(key: String) -> void:
	home = key
	if places.has(key):
		var town: Dictionary = places[key]
		selected = "%s · %s" % [town.name, town.province]
		selected_department = String(town.department)
		selected_province = ""
	queue_redraw()

func change_zoom(multiplier: float) -> void:
	zoom_at(multiplier, size * 0.5)

func zoom_at(multiplier: float, anchor: Vector2) -> void:
	var next := clampf(zoom * multiplier, 1.0, 8.0)
	var ratio := next / zoom
	var center := (size - Vector2(0, _readout())) * 0.5
	offset = (anchor - center) - ((anchor - center) - offset) * ratio
	zoom = next
	_clamp_offset()
	queue_redraw()

func focus_place(key: String, level := 3.2) -> void:
	if not places.has(key):
		return
	zoom = clampf(level, 1.0, 8.0)
	offset = Vector2.ZERO
	var town: Dictionary = places[key]
	var center := (size - Vector2(0, _readout())) * 0.5
	offset = center - _place(Vector2(town.lon, town.lat))
	_clamp_offset()
	queue_redraw()

func _readout() -> float:
	return READOUT_HEIGHT if show_readout else 0.0

func _clamp_offset() -> void:
	if is_equal_approx(zoom, 1.0):
		offset = Vector2.ZERO
		return
	var limit := size * 0.5 * zoom
	offset = Vector2(clampf(offset.x, -limit.x, limit.x), clampf(offset.y, -limit.y, limit.y))

func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			touches[event.index] = event.position
		else:
			touches.erase(event.index)
		pinch_distance = 0.0
		if touches.size() >= 2:
			moving = true
	elif event is InputEventScreenDrag:
		touches[event.index] = event.position
		if touches.size() >= 2:
			var pts: Array = touches.values()
			var gap: float = (pts[0] as Vector2).distance_to(pts[1])
			if pinch_distance > 0.0 and gap > 0.0:
				zoom_at(gap / pinch_distance, ((pts[0] as Vector2) + (pts[1] as Vector2)) * 0.5)
			pinch_distance = gap
			moving = true
	elif event is InputEventMagnifyGesture:
		zoom_at(event.factor, event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			start_click = event.position
			moving = touches.size() >= 2
		elif not moving:
			_select(event.position)
		accept_event()
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		if event.position.distance_to(start_click) > 10.0:
			moving = true
		if moving and zoom > 1.0 and touches.size() < 2:
			offset += event.relative
			_clamp_offset()
			queue_redraw()
		accept_event()
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		zoom_at(1.27 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.27, event.position)
		accept_event()

func _select(point: Vector2) -> void:
	if not base_options.is_empty():
		var closest := ""
		var limit := 30.0
		for key: String in base_options:
			var town: Dictionary = places[key]
			var distance := point.distance_to(_place(Vector2(town.lon, town.lat)))
			if distance < limit:
				closest = key
				limit = distance
		if not closest.is_empty():
			select_base(closest)
			base_selected.emit(closest)
			return
	var origin := _place(Vector2.ZERO)
	var factor := _factor()
	var ll := Vector2((point.x - origin.x) / (factor * 0.95), -(point.y - origin.y) / factor)
	selected = ""
	selected_province = ""
	selected_department = ""
	for province in provinces:
		for ring in province.rings:
			if Geometry2D.is_point_in_polygon(ll, ring):
				selected = "%s · %s" % [province.name, province.department]
				selected_province = selected
				selected_department = province.department
				break
		if not selected.is_empty():
			break
	for town: Dictionary in places.values():
		if point.distance_to(_place(Vector2(town.lon, town.lat))) < 10:
			selected = "%s · %s" % [town.name, town.province]
			break
	queue_redraw()

func _outlined(font: Font, at: Vector2, text: String, px: int, tone: Color) -> void:
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 5, Color(0.04, 0.09, 0.12, 0.9))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, tone)

func _draw() -> void:
	if framed:
		draw_rect(Rect2(Vector2.ZERO, size), Color("10222d"))
		# Rejilla suave de fondo
		for i in range(1, 12):
			draw_line(Vector2(size.x * i / 12.0, 0), Vector2(size.x * i / 12.0, size.y), Color(1, 1, 1, 0.025), 1.0)
		for i in range(1, 7):
			draw_line(Vector2(0, size.y * i / 7.0), Vector2(size.x, size.y * i / 7.0), Color(1, 1, 1, 0.025), 1.0)
	if country.is_empty():
		return
	_refresh_geometry()
	for fill in _fills:
		draw_colored_polygon(fill[0], fill[1])
	for stroke in _strokes:
		draw_polyline(stroke[0], stroke[1], stroke[2], true)
	var taken: Array[Rect2] = []
	_draw_roads(taken)
	for province in provinces:
		if selected_province != "%s · %s" % [province.name, province.department]:
			continue
		for raw: PackedVector2Array in province.rings:
			var ring := PackedVector2Array()
			for coordinate in raw:
				ring.append(_place(coordinate))
			if not Geometry2D.triangulate_polygon(ring).is_empty():
				draw_colored_polygon(ring, Color(1.0, 0.82, 0.4, 0.38))
			ring.append(ring[0])
			draw_polyline(ring, AMBER, 2.2, true)
	if zoom >= 3.0:
		var view := Rect2(Vector2(-40, -20), size + Vector2(80, 40))
		for province in provinces:
			for raw: PackedVector2Array in province.rings:
				if raw.size() < 12:
					continue
				var at := Vector2.ZERO
				for sample in raw:
					at += _place(sample)
				at /= raw.size()
				if view.has_point(at):
					_outlined(ThemeDB.fallback_font, at - Vector2(20, 0), String(province.name), 11, Color(1, 1, 1, 0.85))
	var font := ThemeDB.fallback_font
	_draw_places(font, taken)
	# Etiquetas de departamento sobre los puntos, sin pisarse entre ellas.
	if zoom <= 3.4:
		var dept_taken: Array[Rect2] = []
		for region in NAME_POSITIONS:
			var point := _place(NAME_POSITIONS[region])
			var px := 17 if zoom < 2.0 else 15
			var label_width := font.get_string_size(region.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			var box := Rect2(point.x - label_width * 0.5 - 3.0, point.y - px - 2.0, label_width + 6.0, px + 8.0)
			var clash := false
			for other in dept_taken:
				if other.intersects(box):
					clash = true
					break
			if clash:
				continue
			dept_taken.append(box)
			_outlined(font, point - Vector2(label_width * 0.5, -4), region.to_upper(), px, Color(INK.r, INK.g, INK.b, 0.62))
	var route_line := PackedVector2Array()
	for stop in itinerary:
		var coordinate: Vector2 = POINTS.get(stop, Vector2.ZERO)
		if places.has(stop):
			coordinate = Vector2(places[stop].lon, places[stop].lat)
		route_line.append(_place(coordinate))
	var projected := PackedVector2Array()
	for point in route_shape:
		projected.append(_place(Vector2(point[0], point[1])))
	var active := projected if projected.size() > 1 else route_line
	if active.size() > 1:
		draw_polyline(active, Color(0.04, 0.09, 0.12, 0.95), 8.0, true)
		draw_polyline(active, ROUTE_COLOR, 5.0, true)
	for i in route_line.size():
		var dot := route_line[i]
		draw_circle(dot, 7.0 if i in [0, route_line.size() - 1] else 4.0, AMBER, true, -1.0, true)
		draw_circle(dot, 2.4, Color("182c32"), true, -1.0, true)
	if show_readout and not selected.is_empty():
		draw_rect(Rect2(6, size.y - READOUT_HEIGHT, size.x - 12, 30), Color("132a32"))
		draw_string(font, Vector2(16, size.y - 16), selected, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, AMBER)

## Geometría del mapa en píxeles (rellenos, bordes y carreteras): se recalcula solo si cambian
## tamaño, zoom, desplazamiento, lectura o departamento seleccionado.
var _geometry_sig: Array = []
var _fills: Array = []
var _strokes: Array = []
var _road_lines: Array = []

## Número de la ruta nacional ("Ruta 4 · Caraparí" -> 4); 0 si no es una ruta numerada.
func _route_number(road_name: String) -> int:
	if not road_name.begins_with("Ruta "):
		return 0
	var digits := ""
	for c in road_name.substr(5):
		if c < "0" or c > "9":
			break
		digits += c
	return int(digits) if not digits.is_empty() else 0

func _route_label(road_name: String) -> String:
	var number := _route_number(road_name)
	return "Ruta %d" % number if number > 0 else ""

func _claim(taken: Array[Rect2], box: Rect2) -> bool:
	for other in taken:
		if other.intersects(box):
			return false
	taken.append(box)
	return true

## Carreteras de la red: la troncal más gruesa y clara, las secundarias finas. Las rutas con
## nombre llevan su etiqueta rotada sobre el trazo cuando hay sitio.
func _draw_roads(taken: Array[Rect2]) -> void:
	var grow := 1.0 + 0.18 * log(zoom) / log(2.0)
	var widths := [3.6, 2.7, 1.9]
	var tones := [Color("e3d3a2"), Color("cfdcc0"), Color("a9c3bb")]
	# Con una ruta activa el resto de la red baja de intensidad para que el itinerario destaque.
	var fade := 0.6 if (route_shape.size() > 1 or itinerary.size() > 1) else 1.0
	for pass_index in 2:
		for road_line: Dictionary in _road_lines:
			var tier: int = road_line.tier
			var width: float = float(widths[tier]) * grow
			if pass_index == 0:
				draw_polyline(road_line.points, Color(0.04, 0.09, 0.12, 0.85 * fade), width + 2.2, true)
			else:
				var tone: Color = tones[tier]
				draw_polyline(road_line.points, Color(tone.r, tone.g, tone.b, (0.95 if tier < 2 else 0.8) * fade), width, true)
	var font := ThemeDB.fallback_font
	var shown := {}
	for tier in 3:
		if tier == 1 and zoom < 1.8 or tier == 2 and zoom < 3.2:
			continue
		for road_line: Dictionary in _road_lines:
			if road_line.tier != tier or String(road_line.name).is_empty():
				continue
			var pts: PackedVector2Array = road_line.points
			var length := 0.0
			for i in range(1, pts.size()):
				length += pts[i - 1].distance_to(pts[i])
			if length < 150.0:
				continue
			var half := length * 0.5
			var walked := 0.0
			for i in range(1, pts.size()):
				var step := pts[i - 1].distance_to(pts[i])
				if walked + step >= half:
					var t := (half - walked) / maxf(step, 0.001)
					var at := pts[i - 1].lerp(pts[i], t)
					var tangent := (pts[i] - pts[i - 1]).angle()
					if absf(tangent) > PI * 0.5:
						tangent += PI
					var text := String(road_line.name)
					var px := 11
					var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
					var box := Rect2(at - Vector2(wide * 0.6, wide * 0.6 * absf(sin(tangent)) + 8.0), Vector2(wide * 1.2, wide * 1.2 * absf(sin(tangent)) + 16.0))
					if not shown.has(String(road_line.a) + String(road_line.b)) and _claim(taken, box):
						shown[String(road_line.a) + String(road_line.b)] = true
						draw_set_transform(at, tangent, Vector2.ONE)
						draw_string_outline(font, Vector2(-wide * 0.5, -5.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 4, Color(0.04, 0.09, 0.12, 0.9))
						draw_string(font, Vector2(-wide * 0.5, -5.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color("fff2c4") if tier == 0 else Color("e6f3ec"))
						draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
					break
				walked += step

## Localidades como puntos: ciudades más grandes, etiquetas por prioridad sin pisarse
## (primero capitales, luego ciudades y, al acercar, el resto).
func _draw_places(font: Font, taken: Array[Rect2]) -> void:
	var drawn: Array = []
	for town in places:
		var loc: Dictionary = places[town]
		var at := _place(Vector2(loc.lon, loc.lat))
		var capital: bool = town in CAPITALS
		var city: bool = town in CITIES
		var is_base: bool = town in base_options
		var chosen: bool = home == town
		var radius := 4.6 if capital else (3.6 if city else 2.6)
		if is_base or chosen:
			if chosen:
				draw_circle(at, 17.0, Color(1.0, 0.82, 0.4, 0.28), true, -1, true)
			var ring := 11.0 if chosen else (8.0 if capital or city else 6.0)
			draw_circle(at, ring, Color.WHITE, true, -1, true)
			draw_circle(at, ring - 3.0, AMBER if chosen else Color("2fbf8a"), true, -1, true)
			draw_circle(at, maxf(2.0, ring * 0.3), Color("15303a"), true, -1, true)
			radius = ring
		else:
			draw_circle(at, radius + 1.4, Color(0.04, 0.09, 0.12, 0.95), true, -1, true)
			draw_circle(at, radius, Color("fff2c4") if capital else Color("e8fff6"), true, -1, true)
			if capital:
				draw_circle(at, radius * 0.45, Color("d0583f"), true, -1, true)
		taken.append(Rect2(at - Vector2(radius, radius), Vector2(radius, radius) * 2.0))
		drawn.append([town, at, radius, 3 if chosen else (2 if capital else (1 if city else 0))])
	drawn.sort_custom(func(x: Array, y: Array) -> bool: return int(x[3]) > int(y[3]))
	var view := Rect2(Vector2(-30, -10), size + Vector2(60, 20))
	for entry: Array in drawn:
		var town: String = entry[0]
		var rank: int = entry[3]
		if rank == 0 and zoom < 2.2:
			continue
		var at: Vector2 = entry[1]
		if not view.has_point(at):
			continue
		var radius: float = entry[2]
		var name: String = places[town].name
		var px := 15 if rank >= 2 else 13
		var wide := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var spots := [Vector2(radius + 5.0, px * 0.35), Vector2(-radius - 5.0 - wide, px * 0.35),
			Vector2(-wide * 0.5, -radius - 5.0), Vector2(-wide * 0.5, radius + px + 1.0)]
		for spot: Vector2 in spots:
			var box := Rect2(at + spot - Vector2(2.0, px * 0.9), Vector2(wide + 4.0, px * 1.2))
			if rank >= 3 or _claim(taken, box):
				if rank >= 3:
					taken.append(box)
				_outlined(font, at + spot, name, px, Color("ffe9a8") if rank >= 2 else Color.WHITE)
				break

func _project(points: Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for point in points:
		result.append(_place(Vector2(point[0], point[1])))
	return result

func _closed(ring: PackedVector2Array) -> PackedVector2Array:
	var result := ring.duplicate()
	if result.size() > 0:
		result.append(result[0])
	return result

func _refresh_geometry() -> void:
	var sig := [size, zoom, offset, _readout(), selected_department]
	if sig == _geometry_sig:
		return
	_geometry_sig = sig
	_fills.clear()
	_strokes.clear()
	_road_lines.clear()
	var outline := _project(country)
	_fills.append([outline, Color("2c4a4d")])
	for area: String in departments:
		var base_color: Color = DEPARTMENT_COLORS.get(area, Color("436b60"))
		var dim := 1.0 if (selected_department.is_empty() or selected_department == area) else 0.72
		var ring := _project(departments[area])
		_fills.append([ring, Color(base_color.r * 0.62 * dim, base_color.g * 0.62 * dim, base_color.b * 0.62 * dim)])
		_strokes.append([_closed(ring), Color("0e2024"), 2.2])
		_strokes.append([_closed(ring), Color(base_color.lightened(0.15), 0.9), 1.1])
	for province in provinces:
		for raw: PackedVector2Array in province.rings:
			_strokes.append([_closed(_project(raw)), Color(1, 1, 1, 0.22), 0.8])
	_strokes.append([_closed(outline), Color("c8ded6"), 2.0])
	for road: Dictionary in roads:
		var number := _route_number(String(road.road))
		var tier := 0 if number in TRUNK_ROUTES else (1 if number in MAIN_ROUTES else 2)
		_road_lines.append({"points": _project(road.line), "tier": tier, "name": _route_label(String(road.road)),
			"number": number, "a": road.a, "b": road.b})

func _place(coordinates: Vector2) -> Vector2:
	var center := (size - Vector2(0, _readout())) * 0.5
	return center + offset + Vector2((coordinates.x + 63.55) * 0.95, -coordinates.y - 16.30) * _factor()

func _factor() -> float:
	return minf((size.x - 54.0) / 12.6, (size.y - _readout() - 34.0) / 13.4) * zoom

## Mallas en espacio de mapa (sin zoom): rellenos una vez por selección y líneas una vez por zoom.
## Todo el mapa base sale en 2 llamadas de dibujo en vez de ~700.