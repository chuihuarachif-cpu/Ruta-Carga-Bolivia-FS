extends SceneTree
## Capturas de los sitios de recogida. Uso:
## xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##   --script res://games/french-truck/tests/sites_capture.gd -- SALIDA a:b:sitio[:offset (pN = N m antes de la recogida):lateral:altura:giro:cabeceo[:remolque]] ...
## El sitio es un tipo de data/cargo_origins.json (forestal, ripiera, mudanza...). El giro es hacia la derecha, en grados.
const Route = preload("res://games/french-truck/world/bolivia_route.gd")
const SkyEnvironment = preload("res://games/french-truck/world/sky_environment.gd")
const CargoOrigins = preload("res://games/french-truck/career/cargo_origins.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	var graph: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://games/french-truck/data/corridors.json"))
	var world := Node3D.new()
	root.add_child(world)
	var atmosphere := SkyEnvironment.build(world)
	SkyEnvironment.apply_quality(atmosphere.sun, atmosphere.environment, false)
	var camera := Camera3D.new()
	camera.fov = 68.0
	camera.far = 2400.0
	world.add_child(camera)
	camera.current = true
	for i in range(1, args.size()):
		var parts := args[i].split(":")
		var road: Dictionary
		for candidate: Dictionary in graph.roads:
			if (candidate.a == parts[0] and candidate.b == parts[1]) or (candidate.a == parts[1] and candidate.b == parts[0]):
				road = candidate.duplicate()
				if candidate.a != parts[0]:
					road.a = candidate.b
					road.b = candidate.a
		var site := parts[2]
		var trailer := 1 if parts.size() > 8 and parts[8] == "1" else 0
		var route := Route.new()
		world.add_child(route)
		var label := CargoOrigins.label(site, String(road.a), String(graph.places[road.a].name))
		route.build_corridor(road, graph.places[road.a], graph.places[road.b], "Recepción", "Siguiente", label, trailer,
			float(graph.scale), false, false, site)
		var offset := float(parts[3]) if parts.size() > 3 else 120.0
		if parts.size() > 3 and parts[3].begins_with("p"):
			offset = route.pickup_offset - float(parts[3].substr(1))
		var lateral := float(parts[4]) if parts.size() > 4 else 0.0
		var height := float(parts[5]) if parts.size() > 5 else 3.0
		var turn := float(parts[6]) if parts.size() > 6 else 55.0
		var pitch := float(parts[7]) if parts.size() > 7 else -6.0
		route.stream(offset)
		var at := route.road_point(offset, lateral)
		at.y = maxf(at.y, route.scenery_height(offset, lateral)) + height
		var forward := route.road_forward(offset)
		camera.global_position = at
		camera.rotation = Vector3(deg_to_rad(pitch), atan2(-forward.x, -forward.z) - deg_to_rad(turn), 0.0)
		for frame in 5:
			await process_frame
		await RenderingServer.frame_post_draw
		var name := "%s_%s" % [site, parts[0]]
		root.get_texture().get_image().save_png(out.path_join(name + ".png"))
		print("SHOT ", name, " ", label, " draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		route.free()
	quit(0)
