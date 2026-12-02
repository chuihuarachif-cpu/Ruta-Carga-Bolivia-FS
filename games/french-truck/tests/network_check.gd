extends SceneTree
## Red vial nacional: grafo conexo con ciclos, rutas alternativas, datos de cada tramo y rendimiento de las ofertas.
const Career = preload("res://games/french-truck/career/haul_career.gd")
const BoliviaRoute = preload("res://games/french-truck/world/bolivia_route.gd")

const PROFILES := ["valley", "sierra", "river", "cliff"]
## Lugares y casas de la primera versión del mapa: los guardados los nombran y deben seguir existiendo.
const LEGACY_PLACES := ["san_lorenzo", "tarija", "bermejo", "el_puente", "camargo", "sucre", "yamparaez", "potosi", "yacalla",
	"uyuni", "oruro", "caracollo", "tambo_quemado", "sipe_sipe", "cochabamba", "villa_tunari", "cotoca", "santa_cruz", "san_jose",
	"puerto_suarez", "viacha", "la_paz", "desaguadero", "coroico", "caranavi", "rurrenabaque", "san_borja", "san_javier",
	"trinidad", "santa_ana", "riberalta", "el_sena", "porvenir", "cobija"]
const MAJOR := ["la_paz", "el_alto", "oruro", "cochabamba", "santa_cruz", "sucre", "potosi", "tarija", "trinidad", "cobija",
	"riberalta", "uyuni", "villazon", "yacuiba", "puerto_suarez", "montero", "camiri", "copacabana", "desaguadero", "caranavi"]

var errors: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)

func _km(a: Array, b: Array) -> float:
	var lat := deg_to_rad((float(a[1]) + float(b[1])) * 0.5)
	return sqrt(pow((float(b[0]) - float(a[0])) * cos(lat) * 111.32, 2.0) + pow((float(b[1]) - float(a[1])) * 110.57, 2.0))

## Hay camino de `start` a `target` sin usar el tramo `banned` (en ningún sentido)?
func _reaches(graph: Dictionary, start: String, target: String, banned: Dictionary) -> bool:
	var seen := {start: true}
	var queue: Array[String] = [start]
	while not queue.is_empty():
		var current: String = queue.pop_back()
		if current == target:
			return true
		for road: Dictionary in graph.roads:
			if road.a == banned.get("a", "") and road.b == banned.get("b", ""):
				continue
			var next := ""
			if road.a == current:
				next = road.b
			elif road.b == current:
				next = road.a
			if not next.is_empty() and not seen.has(next):
				seen[next] = true
				queue.append(next)
	return false

func _run() -> void:
	var career := Career.new()
	var graph: Dictionary = career.graph
	var places: Dictionary = graph.places
	var roads: Array = graph.roads
	var departments: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://games/french-truck/data/departamentos.json"))
	print("RED · %d lugares, %d tramos" % [places.size(), roads.size()])
	_check(places.size() >= 60 and places.size() <= 100, "60-100 localidades (%d)" % places.size())
	_check(roads.size() >= 90 and roads.size() <= 130, "90-130 tramos (%d)" % roads.size())
	for key: String in LEGACY_PLACES:
		_check(places.has(key), "el lugar heredado %s sigue existiendo" % key)
	for key: String in graph.houses:
		_check(places.has(key), "la casa %s existe como lugar" % key)
	for key: String in MAJOR:
		_check(places.has(key), "ciudad principal ausente: " + key)
	var cycles := roads.size() - places.size() + 1
	print("RED · %d ciclos independientes" % cycles)
	_check(cycles >= 15, "la red tiene ciclos (%d)" % cycles)
	# Datos de cada tramo.
	var names: Dictionary = {}
	for road: Dictionary in roads:
		var tag := "%s-%s" % [road.a, road.b]
		_check(places.has(road.a) and places.has(road.b) and road.a != road.b, tag + " enlaza lugares distintos")
		_check(String(road.profile) in PROFILES, tag + " perfil válido: " + String(road.profile))
		_check(departments.has(String(places[road.a].department)), tag + " departamento conocido")
		_check(String(road.road).begins_with("Ruta ") or String(road.road).begins_with("Autopista"), tag + " nombre de carretera: " + String(road.road))
		names[String(road.road)] = true
		var line: Array = road.line
		_check(line.size() >= 2, tag + " tiene trazo")
		var length := 0.0
		for i in range(1, line.size()):
			length += _km(line[i - 1], line[i])
			_check(float(line[i][0]) > -70.0 and float(line[i][0]) < -57.0 and float(line[i][1]) > -23.0 and float(line[i][1]) < -9.0,
				tag + " punto dentro de Bolivia")
		var from_point := Vector2(float(places[road.a].lon), float(places[road.a].lat))
		var to_point := Vector2(float(places[road.b].lon), float(places[road.b].lat))
		_check(from_point.distance_to(Vector2(float(line[0][0]), float(line[0][1]))) < 0.05, tag + " el trazo parte de su lugar")
		_check(to_point.distance_to(Vector2(float(line[-1][0]), float(line[-1][1]))) < 0.05, tag + " el trazo llega a su lugar")
		var straight := _km(line[0], line[-1])
		_check(float(road.km) >= straight * 0.95 or road.km < 5.0, "%s: %.1f km no baja de la distancia en línea recta %.1f" % [tag, road.km, straight])
		_check(float(road.km) <= length * 1.6 + 1.0 or String(road.road).begins_with("Autopista"),
			"%s: %.1f km frente a trazo de %.1f km" % [tag, road.km, length])
		_check(float(road.km) >= 12.0, tag + " tramo no más corto que el patio de una ciudad")
		# Un solo tramo por par de lugares.
		var count := 0
		for other: Dictionary in roads:
			if (other.a == road.a and other.b == road.b) or (other.a == road.b and other.b == road.a):
				count += 1
		_check(count == 1, tag + " no está duplicado")
	print("RED · carreteras: %s" % ", ".join(names.keys()))
	# Conexión y rutas entre todos los pares con un origen de cada región.
	var checked := 0
	for origin: String in ["la_paz", "santa_cruz", "cobija", "yacuiba", "villazon", "tarija", "guayaramerin", "copacabana"]:
		for target: String in places:
			if target == origin:
				continue
			var route: Array = career.route_between(origin, target)
			_check(not route.is_empty(), "ruta %s -> %s" % [origin, target])
			var km := 0.0
			var at := origin
			for leg: Dictionary in route:
				_check(leg.a == at, "tramos encadenados %s -> %s" % [origin, target])
				at = leg.b
				km += float(leg.km)
			_check(at == target, "la ruta %s -> %s termina en destino" % [origin, target])
			checked += 1
	print("RED · %d rutas comprobadas" % checked)
	# Ninguna carretera de la ruta más corta es imprescindible para los pares principales: hay alternativa.
	var pairs := [["la_paz", "santa_cruz"], ["la_paz", "oruro"], ["cochabamba", "santa_cruz"], ["sucre", "santa_cruz"],
		["potosi", "tarija"], ["sucre", "cochabamba"], ["oruro", "uyuni"], ["santa_cruz", "yacuiba"], ["potosi", "villazon"]]
	for pair: Array in pairs:
		var main: Array = career.route_between(pair[0], pair[1])
		var alternatives := 0
		for leg: Dictionary in main:
			if _reaches(graph, pair[0], pair[1], {"a": leg.a, "b": leg.b}) or _reaches(graph, pair[0], pair[1], {"a": leg.b, "b": leg.a}):
				alternatives += 1
		_check(alternatives == main.size(), "%s - %s: cerrar cualquier tramo deja otra ruta (%d de %d)" % [pair[0], pair[1], alternatives, main.size()])
		print("RED · %s - %s: %d tramos, %.0f km, alternativa a cada cierre %s" % [pair[0], pair[1], main.size(), _total(main), alternatives == main.size()])
	# La Paz - Santa Cruz: al menos tres itinerarios distintos (cada uno sin el último tramo del anterior).
	var banned: Array[Dictionary] = []
	var distinct: Array = []
	for attempt in 3:
		var found := _shortest_without(graph, "la_paz", "santa_cruz", banned)
		if found.is_empty():
			break
		var key := ",".join(found.map(func(leg: Dictionary) -> String: return "%s-%s" % [leg.a, leg.b]))
		_check(not distinct.has(key), "itinerarios distintos")
		distinct.append(key)
		print("RED · La Paz - Santa Cruz itinerario %d: %.0f km vía %s" % [attempt + 1, _total(found), found.map(func(leg: Dictionary) -> String: return String(places[leg.b].name))])
		# Se prohíbe el tramo más largo para forzar otra carretera.
		var longest: Dictionary = found[0]
		for leg: Dictionary in found:
			if float(leg.km) > float(longest.km):
				longest = leg
		banned.append({"a": longest.a, "b": longest.b})
		banned.append({"a": longest.b, "b": longest.a})
	_check(distinct.size() >= 3, "La Paz - Santa Cruz tiene al menos 3 itinerarios distintos (%d)" % distinct.size())
	await _check_corridors(graph)
	await _check_offers(career)
	for message in errors:
		push_error(message)
	print("NETWORK ", "PASS" if errors.is_empty() else "FAIL", " · %d errores" % errors.size())
	quit(0 if errors.is_empty() else 1)

func _total(legs: Array) -> float:
	var km := 0.0
	for leg: Dictionary in legs:
		km += float(leg.km)
	return km

func _shortest_without(graph: Dictionary, start: String, target: String, banned: Array[Dictionary]) -> Array:
	var costs := {start: 0.0}
	var prior := {}
	var queue: Array[String] = [start]
	while not queue.is_empty():
		queue.sort_custom(func(a: String, b: String) -> bool: return costs[a] < costs[b])
		var current: String = queue.pop_front()
		for road: Dictionary in graph.roads:
			var leg := road
			if road.b == current:
				leg = {"a": road.b, "b": road.a, "km": road.km}
			elif road.a != current:
				continue
			var blocked := false
			for ban: Dictionary in banned:
				if ban.a == leg.a and ban.b == leg.b:
					blocked = true
			if blocked:
				continue
			var cost: float = costs[current] + float(leg.km)
			if cost < float(costs.get(leg.b, INF)):
				costs[leg.b] = cost
				prior[leg.b] = leg
				queue.append(leg.b)
	if not prior.has(target):
		return []
	var route: Array = []
	var cursor := target
	while cursor != start:
		route.push_front(prior[cursor])
		cursor = prior[cursor].a
	return route

## Cada tramo construye su corredor (bioma por departamento incluido) y transmite su primera página sin errores.
func _check_corridors(graph: Dictionary) -> void:
	var biome_names := {}
	for road: Dictionary in graph.roads:
		var region := BoliviaRoute.new()
		root.add_child(region)
		region.build_corridor(road, graph.places[road.a], graph.places[road.b], "Entrega", "", "Acopio", 0, float(graph.scale), false, true)
		var tag := "%s-%s" % [road.a, road.b]
		var expected := float(road.km) * 1000.0 / float(graph.scale)
		_check(absf(region.end_stop - region.START - expected) < 0.25, tag + " conserva su largo a escala")
		_check(not region.biomes.departments.is_empty(), tag + " asigna departamento al bioma")
		for stretch: Dictionary in region.biomes.departments:
			biome_names[String(stretch.department)] = true
			_check(departments_known(String(stretch.department)), tag + " departamento del bioma conocido: " + String(stretch.department))
		region.stream(region.START)
		region.stream(region.end_stop * 0.5)
		region.stream(region.end_stop - 2.0)
		region.free()
		await process_frame
	print("RED · biomas por departamento en uso: %d" % biome_names.size())
	_check(biome_names.size() == 9, "los nueve departamentos aparecen en algún corredor")

func departments_known(name: String) -> bool:
	return name in ["Pando", "Beni", "La Paz", "Cochabamba", "Oruro", "Santa Cruz", "Potosí", "Chuquisaca", "Tarija"]

## offers() recorre todos los destinos: con ~80 lugares debe seguir siendo inmediato.
func _check_offers(career) -> void:
	var vehicles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://games/french-truck/catalog/vehicles.json"))
	var spec: Dictionary = {}
	for candidate: Dictionary in vehicles.vehicles:
		if candidate.kind == "articulated":
			spec = candidate
			break
	var worst := 0.0
	var total := 0.0
	var samples := 0
	for origin: String in ["la_paz", "santa_cruz", "cobija", "tarija"]:
		career.data.location = origin
		career.data.home = "la_paz"
		for type in career.trailers.size():
			var started := Time.get_ticks_usec()
			var offers: Array = career.offers(spec, true, type, 0, 1)
			var took := (Time.get_ticks_usec() - started) / 1000.0
			worst = maxf(worst, took)
			total += took
			samples += 1
			_check(offers.size() >= 20, "%s ofrece contratos (%d)" % [origin, offers.size()])
	print("RED · offers(): máximo %.1f ms, media %.1f ms en %d llamadas" % [worst, total / maxf(samples, 1), samples])
	_check(worst < 120.0, "offers() sigue siendo rápido (%.1f ms)" % worst)
