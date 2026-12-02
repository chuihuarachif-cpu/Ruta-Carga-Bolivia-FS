extends SceneTree
## Mide directamente el coste de _carpet_chunk (Time.get_ticks_usec) en tramos de 8.75 m (dos por MultiMesh) de varios corredores.
## Uso: godot --headless --path . --script res://games/french-truck/tests/carpet_timing.gd
const Route = preload("res://games/french-truck/world/bolivia_route.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var graph: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://games/french-truck/data/corridors.json"))
	var all: Array[float] = []
	for pair in [["trinidad", "san_javier"], ["potosi", "uyuni"], ["san_lorenzo", "tarija"], ["cochabamba", "villa_tunari"]]:
		var road: Dictionary
		for candidate: Dictionary in graph.roads:
			if candidate.a == pair[0] and candidate.b == pair[1]:
				road = candidate.duplicate()
		var route := Route.new()
		root.add_child(route)
		route.build_corridor(road, graph.places[road.a], graph.places[road.b], "Recepción", "Siguiente", "Acopio", 0, float(graph.scale), false, false)
		route.stream(1200.0)
		var times: Array[float] = []
		for i in 180:
			var from := 1000.0 + i * 8.75
			var started := Time.get_ticks_usec()
			route._carpet_chunk(from, from + 8.75, false)
			times.append((Time.get_ticks_usec() - started) * 0.001)
		times.sort()
		all.append_array(times)
		print("CARPET %s:%s · mediana %.2f ms · p95 %.2f ms · máx %.2f ms" % [pair[0], pair[1], times[90], times[170], times[179]])
		route.free()
	all.sort()
	print("CARPET total · mediana %.2f ms · p95 %.2f ms · máx %.2f ms (%d pasos)" % [all[all.size() / 2], all[int(all.size() * 0.95)], all[-1], all.size()])
	quit(0)
