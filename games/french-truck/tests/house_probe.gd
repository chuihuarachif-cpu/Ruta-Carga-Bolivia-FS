extends SceneTree
## Mide la distribucion de casas de todos los pueblos del pais: vecinos cercanos, pendiente, agua,
## distancia a la carretera. Una casa aislada solo es valida si es abandonada. Uso:
## godot --headless --path . --script res://games/french-truck/tests/house_probe.gd [-- verbose]
const Route = preload("res://games/french-truck/world/bolivia_route.gd")
const NEIGHBOUR_RADIUS := 45.0
const MIN_NEIGHBOURS := 3
const MAX_SLOPE := 0.38
const MAX_ROAD_DISTANCE := 125.0

var verbose := false
var totals := {"routes": 0, "villages": 0, "buildings": 0, "abandoned": 0, "isolated": 0, "steep": 0,
	"flooded": 0, "far": 0, "ravine": 0, "gaps": 0, "gap_sum": 0.0, "ruin_near_road": 0, "ruin_near_town": 0, "step_total": 0.0, "step_max": 0.0}
var worst: Array[Dictionary] = []
var ruins_by_department: Dictionary = {}
var length_by_department: Dictionary = {}

func _initialize() -> void:
	verbose = "verbose" in OS.get_cmdline_user_args()
	call_deferred("_run")

func _run() -> void:
	var graph: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://games/french-truck/data/corridors.json"))
	var holder := Node3D.new()
	root.add_child(holder)
	for road: Dictionary in graph.roads:
		for flip in 2:
			var current := road.duplicate()
			if flip == 1:
				current.a = road.b
				current.b = road.a
			await _probe_route(holder, current, graph)
	worst.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.score > b.score)
	for i in mini(8, worst.size()):
		var w := worst[i]
		print("PEOR %s:%s %s offset=%.0f lateral=%.0f motivo=%s" % [w.a, w.b, w.town, w.s, w.x, w.reason])
	print("HOUSES · rutas %d · pueblos %d · edificios %d (abandonados %d) · aislados %d · empinados %d · en agua %d · lejos %d · barranco %d" % [
		totals.routes, totals.villages, totals.buildings, totals.abandoned, totals.isolated, totals.steep,
		totals.flooded, totals.far, totals.ravine])
	for dept: String in ruins_by_department:
		print("RUINAS %s: %d en %.0f km de ruta (suma de ambos sentidos)" % [dept, ruins_by_department[dept], length_by_department[dept]])
	print("HOUSES · pasos de pueblo: total %.0f ms · maximo %.1f ms" % [totals.step_total, totals.step_max])
	var counted: int = totals.buildings - totals.abandoned
	print("HOUSES · hueco medio al vecino mas cercano %.1f m · casas con hueco > 8 m: %d de %d · ruinas a menos de 36 m de la carretera %d · ruinas en pueblo %d" % [
		totals.gap_sum / maxf(1.0, counted), totals.gaps, counted, totals.ruin_near_road, totals.ruin_near_town])
	var bad: int = totals.isolated + totals.ruin_near_road + totals.ruin_near_town + totals.steep + totals.flooded + totals.far + totals.ravine
	print("HOUSES %s · %d casas problematicas" % ["PASS" if bad == 0 else "FAIL", bad])
	quit(0 if bad == 0 else 1)

func _probe_route(holder: Node3D, road: Dictionary, graph: Dictionary) -> void:
	var route := Route.new()
	holder.add_child(route)
	route.build_corridor(road, graph.places[road.a], graph.places[road.b], "Recepción", "Siguiente", "Acopio", 0,
		float(graph.scale), false, false)
	route._configure_cities()
	totals.routes += 1
	for town: String in route.settlements:
		var layout = route.settlements[town]
		if not layout.has_method("house_lots"):
			continue
		var node := Node3D.new()
		holder.add_child(node)
		for step: Callable in layout.page_steps(route, node, layout.start - 20.0, layout.finish + 20.0):
			var began := Time.get_ticks_usec()
			step.call()
			var took := float(Time.get_ticks_usec() - began) / 1000.0
			totals.step_total += took
			totals.step_max = maxf(totals.step_max, took)
		_measure(route, town, layout, road)
		node.free()
	var dept_key := String(graph.places[road.a].department)
	length_by_department[dept_key] = float(length_by_department.get(dept_key, 0.0)) + route.route_length / 1000.0
	var ruins: Array[Dictionary] = route.abandoned_sites(0.0, route.route_length)
	if not ruins.is_empty():
		_measure_lots(route, "(abandonadas)", ruins, road)
		var dept := String(graph.places[road.a].department)
		ruins_by_department[dept] = int(ruins_by_department.get(dept, 0)) + ruins.size()
		for ruin: Dictionary in ruins:
			if absf(ruin.x) < 36.0:
				totals.ruin_near_road += 1
			if ruin.s < 420.0 or ruin.s > route.route_length - 420.0:
				totals.ruin_near_town += 1
	var fallback: Array[Dictionary] = route.fallback_lots(route.origin_town, 107.0, false)
	if not fallback.is_empty():
		_measure_lots(route, route.origin_town + " (alterno)", fallback, road)
	route.free()
	await process_frame

func _measure(route, town: String, layout, road: Dictionary) -> void:
	totals.villages += 1
	_measure_lots(route, town, layout.house_lots(), road)

func _measure_lots(route, town: String, lots: Array, road: Dictionary) -> void:
	for lot: Dictionary in lots:
		totals.buildings += 1
		var abandoned: bool = lot.get("abandoned", false)
		if abandoned:
			totals.abandoned += 1
		var reasons: Array[String] = []
		var near := 0
		var nearest := INF
		for other: Dictionary in lots:
			if other == lot:
				continue
			var ds: float = other.s - lot.s
			var dx: float = other.x - lot.x
			if ds * ds + dx * dx <= NEIGHBOUR_RADIUS * NEIGHBOUR_RADIUS:
				near += 1
			nearest = minf(nearest, sqrt(ds * ds + dx * dx) - (maxf(lot.w, lot.d) + maxf(other.w, other.d)) * 0.5)
		if not abandoned and nearest < INF:
			totals.gap_sum += maxf(nearest, 0.0)
			if nearest > 8.0:
				totals.gaps += 1
		if near < MIN_NEIGHBOURS and not abandoned:
			reasons.append("aislada(%d)" % near)
			totals.isolated += 1
		var heights: Array[float] = []
		for dx: float in [-lot.w * 0.5, 0.0, lot.w * 0.5]:
			for ds: float in [-lot.d * 0.5, 0.0, lot.d * 0.5]:
				heights.append(route.scenery_height(lot.s + ds, lot.x + dx))
		var slope: float = (heights.max() - heights.min()) / maxf(lot.w, lot.d)
		if slope > MAX_SLOPE and not abandoned:
			reasons.append("pendiente %.2f" % slope)
			totals.steep += 1
		var ground: float = route.scenery_height(lot.s, lot.x)
		if route.biomes.flooded(route, lot.s, lot.x, ground):
			reasons.append("agua")
			totals.flooded += 1
		if absf(lot.x) > MAX_ROAD_DISTANCE:
			reasons.append("lejos de la carretera")
			totals.far += 1
		if absf(ground - route.elevation(lot.s)) > 14.0 and not abandoned:
			reasons.append("barranco %.0f m" % (ground - route.elevation(lot.s)))
			totals.ravine += 1
		if not reasons.is_empty():
			worst.append({"a": road.a, "b": road.b, "town": town, "s": lot.s, "x": lot.x,
				"reason": ", ".join(reasons), "score": reasons.size() * 10.0 + slope})
			if verbose:
				print("  ", road.a, ":", road.b, " ", town, " s=", snappedf(lot.s, 1), " x=", snappedf(lot.x, 1), " ", reasons)
