extends SceneTree

const Route = preload("res://games/french-truck/world/bolivia_route.gd")
const Services = preload("res://games/french-truck/world/highway_services.gd")
const DriverFigure = preload("res://games/french-truck/characters/truck_driver.gd")

var failures: Array[String] = []
var station_levels: Dictionary = {}
var hotel_levels: Dictionary = {}
var mixed := 0
var paradores := 0
var checks := 0
var clearance := INF
var tire_gap := 0.0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var graph: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://games/french-truck/data/corridors.json"))
	for road: Dictionary in graph.roads:
		_check_route(road, graph.places, float(graph.scale))
		await process_frame
	_check(station_levels.size() == 5 and hotel_levels.size() == 5 and mixed > 0, "independent five-level service schedules")
	_check(clearance >= Services.TRUCK_CLEARANCE, "service canopy maintains the truck clearance")
	_check(tire_gap < 0.035, "tire surface matches the drivable apron")
	_check_boarding()
	for failure in failures:
		push_error(failure)
	print("ROADSIDE %s · %d paradores · %d pares mixtos · %d controles · gálibo %.3f m · cota ruedas %.4f m · %d errores" %
		["PASS" if failures.is_empty() else "FAIL", paradores, mixed, checks, clearance, tire_gap, failures.size()])
	quit(int(not failures.is_empty()))

func _check_route(road: Dictionary, places: Dictionary, scale: float) -> void:
	var route := Route.new()
	root.add_child(route)
	route.build_corridor(road, places[road.a], places[road.b], "Entrega", "", "Acopio", 5, scale, true, true)
	var leg := "%s → %s" % [road.a, road.b]
	_check(not route.service_centers.is_empty(), leg + " has a usable parador")
	if route.department != route.target_department:
		_check(route.road_control > route.pickup_offset and route.road_control < route.end_stop - 28.0,
			leg + " has a control before the department boundary")
	if route.road_control > -INF:
		checks += 1
		route.stream(route.road_control)
		_check(route.find_child("ControlDeCarretera", true, false) != null, leg + " loads the control only in the active region")
	for i in route.service_centers.size():
		var site := route.service_centers[i]
		var levels: Vector2i = route.service_sites[i]
		station_levels[levels.x] = true
		hotel_levels[levels.y] = true
		mixed += int(levels.x != levels.y)
		paradores += 1
		if i > 0:
			_check(site - route.service_centers[i - 1] >= 1980.0, leg + " service spacing")
		route.stream(site)
		var gas := route.find_child("GasolineraNv%d" % levels.x, true, false) as Node3D
		_check(gas != null, leg + " streams the assigned station design")
		if gas != null:
			var roof := float(gas.get_meta("canopy_underside"))
			var half_depth := 5.0 + levels.x * 1.65
			for step in range(-5, 6):
				var s := site + Services.GAS_SHIFT + float(step) * half_depth / 5.0
				var offset_y := route.service_road_height(s, Services.TRUCK_LANE)
				clearance = minf(clearance, roof - offset_y)
		for step in range(-10, 11):
			var s := site + float(step) * 4.0
			var point := route.land_point(s, Services.TRUCK_LANE)
			var surface := route.service_road_height(s, Services.TRUCK_LANE)
			_check(is_finite(surface), leg + " apron keeps its drive-through lane")
			tire_gap = maxf(tire_gap, absf(route.tire_height(point) - surface))
		_check(not is_finite(route.service_road_height(site, Services.APRON_WIDTH + 1.0)), leg + " separates pumps from the drivable area")
	route.free()

func _check_boarding() -> void:
	var tractor := Node3D.new()
	root.add_child(tractor)
	var figure := DriverFigure.new()
	root.add_child(figure)
	figure.begin(tractor, Vector3(-1.43, 1.18, -3.25), func(_point: Vector3) -> float: return 0.18)
	var exterior := figure.global_position
	_check(figure.visible and is_equal_approx(exterior.y, 0.18), "driver starts outside on the ground")
	_check(figure.advance(1.18) and figure.global_position.x > exterior.x and figure.global_position.y > exterior.y + 0.5,
		"driver approaches the cab and climbs")
	_check(not figure.advance(0.60) and not figure.visible, "driver is hidden after boarding")
	figure.free()
	tractor.free()

func _check(ok: bool, description: String) -> void:
	if not ok:
		failures.append(description)
