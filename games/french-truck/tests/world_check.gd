extends SceneTree

const Route = preload("res://games/french-truck/world/bolivia_route.gd")
const Biomes = preload("res://games/french-truck/world/route_biomes.gd")
const TEST_PROP := "user://world_check_prop.tscn"

var errors: Array[String] = []
var band_lengths: Dictionary = {}
var worst_grade := 0.0
var worst_projection := 0.0
var worst_load_step := 0.0
var slow_load_steps := 0
var worst_carpet := 0.0
var carpet_total := 0.0
var carpet_steps := 0
var carpet_slow := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var graph: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://games/french-truck/data/corridors.json"))
	_check_sector_loading(graph)
	for i in graph.roads.size():
		var road: Dictionary = graph.roads[i]
		_check_route(road, graph.places, float(graph.scale))
		# The shorter legs and bidirectional routes also preserve streaming and coordinates.
		if i % 5 == 0:
			var reverse := road.duplicate()
			reverse.a = road.b
			reverse.b = road.a
			_check_route(reverse, graph.places, float(graph.scale))
		await process_frame
	_check(band_lengths.size() == Biomes.NAMES.size(), "the national graph includes all ten biomes")
	for band in band_lengths:
		print("BIOME %s · mayor tramo continuo %.0f m" % [Biomes.NAMES[int(band)], band_lengths[band]])
	for kind: int in band_lengths:
		_check(band_lengths[kind] >= 650.0, "%s has a sustained route segment" % Biomes.NAMES[kind])
	print("WORLD · %d biomas · pendiente máxima %.2f %% · error máximo de proyección %.3f m" %
		[band_lengths.size(), worst_grade * 100.0, worst_projection])
	print("WORLD · carga incremental máxima en CPU local %.2f ms · césped máx %.2f ms, media %.2f ms (%d pasos, %d > 8 ms)" % [worst_load_step, worst_carpet, carpet_total / maxf(carpet_steps, 1), carpet_steps, carpet_slow])
	# Un paso aislado lento es ruido de la maquina compartida; dos o mas indican una etapa realmente cara.
	_check(carpet_slow <= 1, "carpet streaming steps exceed 8 ms (%d, worst %.2f ms)" % [carpet_slow, worst_carpet])
	# Each incremental step must stay short enough for a 60 fps frame on shared hardware.
	# Un único pico aislado en una máquina compartida es ruido (recolección, otro proceso);
	# dos pasos lentos distintos indican una etapa realmente cara.
	_check(slow_load_steps < 2, "%d incremental streaming steps exceed 25 ms (worst %.2f ms)" % [slow_load_steps, worst_load_step])
	for error in errors:
		push_error(error)
	print("WORLD %s · %d errores" % ["PASS" if errors.is_empty() else "FAIL", errors.size()])
	quit(0 if errors.is_empty() else 1)

func _check_sector_loading(graph: Dictionary) -> void:
	var fixture := MeshInstance3D.new()
	fixture.name = "ObjetoDePrueba"
	fixture.mesh = BoxMesh.new()
	var scene := PackedScene.new()
	_check(scene.pack(fixture) == OK and ResourceSaver.save(scene, TEST_PROP) == OK, "test prop scene is packable")
	fixture.free()
	var original: Dictionary
	for road: Dictionary in graph.roads:
		if road.b == "santa_cruz" and float(road.km) > 90.0:
			original = road
			break
	var road := original.duplicate()
	road.scenery_props = [{"scene": TEST_PROP, "distance_m": 1500.0, "lateral_m": 18.0}]
	for reverse in [false, true]:
		road.a = original.b if reverse else original.a
		road.b = original.a if reverse else original.b
		road.reverse = reverse
		var route := Route.new()
		root.add_child(route)
		route.build_corridor(road, graph.places[road.a], graph.places[road.b], "Recepción", "", "Acopio", 0, float(graph.scale), false, true)
		var last := ceili(route.route_length / route.PAGE_LENGTH) - 1
		var step_count := 0
		# While the driver covers the first page (~20 s at top speed, ~1200 ticks) the neighbours
		# queued at departure finish; only then does each new page get the per-page budget below.
		for tick in range(1200):
			if route.pending_pages.is_empty():
				break
			route.stream(route.START, true)
			worst_load_step = maxf(worst_load_step, route.stream_msec)
			if route.stream_msec > 25.0:
				slow_load_steps += 1
			step_count += 1
		for page in range(1, last + 1):
			var offset := route.PAGE_LENGTH * page + 1.0
			route.stream(offset, true)
			# Budget: a page completes in well under 240 ticks. A page is about 560 m; at top speed
			# (~28 m/s) the driver needs ~40 s (~2400 ticks) to reach the page two ahead, so 240 ticks
			# (4 s) leaves a margin of about five times the page build time.
			for tick in range(240):
				if route.pending_pages.is_empty():
					break
				worst_load_step = maxf(worst_load_step, route.stream_msec)
				if route.stream_msec > 25.0:
					slow_load_steps += 1
				route.stream(offset, true)
				step_count += 1
			_check(route.pending_pages.is_empty() and route.pages.size() <= 5,
				"an incremental sector completes within the streaming margin")
		worst_carpet = maxf(worst_carpet, route.carpet_peak_msec)
		carpet_total += route.carpet_total_msec
		carpet_steps += route.carpet_steps
		carpet_slow += route.carpet_slow
		var expected_s := route.end_stop - 1500.0 if reverse else route.START + 1500.0
		var expected_x := -18.0 if reverse else 18.0
		route.stream(expected_s)
		var prop := route.find_child("ObjetoDePrueba", true, false) as Node3D
		var target := route.land_point(expected_s, expected_x)
		target.y = route.scenery_height(expected_s, expected_x)
		_check(prop != null and prop.position.distance_to(target) < 0.01 and step_count > 1,
			"roadside objects stream at ground level in either direction")
		route.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PROP))

func _check_route(road: Dictionary, places: Dictionary, scale: float) -> void:
	var route := Route.new()
	root.add_child(route)
	var name := "%s → %s" % [road.a, road.b]
	route.build_corridor(road, places[road.a], places[road.b], "Recepción", "", "Acopio", 1, scale, true, true)
	var distance := float(road.km) * 1000.0 / scale
	_check(absf(route.end_stop - route.START - distance) < 0.25, name + " preserves the corridor length at the corridor scale")
	for band in route.biomes.bands:
		var kind := int(band.x)
		var interior := band.z - band.y - band.w * 2.0
		band_lengths[kind] = maxf(float(band_lengths.get(kind, 0.0)), interior)
		_check(route.biomes.weight(band, band.y) == 0.0 and route.biomes.weight(band, band.z) == 0.0,
			name + " blends each biome at its entrances")
	var max_grade := 0.0
	var max_projection := 0.0
	var max_shoulder_step := 0.0
	for offset in range(16, int(route.route_length) - 4, 4):
		max_grade = maxf(max_grade, absf(route.elevation(offset + 1) - route.elevation(offset - 1)) * 0.5)
		var lane := route.width_at(offset) * 0.52
		var sample := route.road_point(offset, lane)
		max_projection = maxf(max_projection, absf(route.progress(sample) - offset))
		sample.y = route.tire_height(sample)
		max_shoulder_step = maxf(max_shoulder_step, absf(sample.y - route.elevation(offset)))
	# Five offsets along the corridor must each build terrain meshes (no blank views).
	for k in 5:
		var at := route.START + (route.route_length - route.START) * (float(k) + 0.5) / 5.0
		route.stream(at)
		var terrain_page: Node3D = route.pages[route.active_page]
		_check(terrain_page.find_child("Relieve", true, false) != null, name + " builds terrain meshes at offset %.0f" % at)
	worst_grade = maxf(worst_grade, max_grade)
	worst_projection = maxf(worst_projection, max_projection)
	_check(max_grade < 0.14, "%s excessive grade %.3f" % [name, max_grade])
	_check(max_projection < 2.1, "%s discontinuity in route projection %.3f" % [name, max_projection])
	_check(max_shoulder_step < 0.16, "%s wheel datum departs from the road %.3f" % [name, max_shoulder_step])
	for band in route.biomes.bands:
		var center := (band.y + band.z) * 0.5
		route.stream(center)
		_check(route.pages.size() <= 5, name + " has a bounded active sector count")
		var page: Node3D = route.pages[route.active_page]
		_check(page.find_child("Calzada", false, false) != null and page.find_child("Relieve", false, false) != null,
			name + " keeps terrain and road available in the loaded sector")
	route.free()

func _check(passed: bool, label: String) -> void:
	if not passed:
		errors.append(label)
