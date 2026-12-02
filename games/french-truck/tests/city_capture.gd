extends SceneTree
## Capturas de ciudades desde la carretera y desde el aire. Uso:
## xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##   --script res://games/french-truck/tests/city_capture.gd -- SALIDA a:b[:sitio] etiqueta:offset:lateral:altura:giro:cabeceo ...
## Construye el corredor a->b una vez y saca todas las tomas indicadas (giro a la derecha en grados).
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
	var head := args[1].split(":")
	var site := head[2] if head.size() > 2 else "mudanza"
	var road: Dictionary
	for candidate: Dictionary in graph.roads:
		if (candidate.a == head[0] and candidate.b == head[1]) or (candidate.a == head[1] and candidate.b == head[0]):
			road = candidate.duplicate()
			if candidate.a != head[0]:
				road.a = candidate.b
				road.b = candidate.a
	var route := Route.new()
	world.add_child(route)
	var label := CargoOrigins.label(site, String(road.a), String(graph.places[road.a].name))
	route.build_corridor(road, graph.places[road.a], graph.places[road.b], "Recepción", "Siguiente", label, 0,
		float(graph.scale), false, false, site)
	print("ROUTE length=", route.route_length)
	for i in range(2, args.size()):
		var p := args[i].split(":")
		var offset := float(p[1])
		if p[1].begins_with("e"):
			offset = route.route_length - float(p[1].substr(1))
		if p[1].begins_with("c"):
			# c<delta>: centro de la ciudad de origen (fila central) más delta metros.
			var layout = route.cities.values()[0]
			offset = layout.rows[(layout.rows.size() - 1) / 2] + float(p[1].substr(1))
		var lateral := float(p[2])
		route.stream(offset)
		var at := route.road_point(offset, lateral)
		at.y = maxf(at.y, route.scenery_height(offset, lateral)) + float(p[3])
		var forward := route.road_forward(offset)
		camera.global_position = at
		camera.rotation = Vector3(deg_to_rad(float(p[5])), atan2(-forward.x, -forward.z) - deg_to_rad(float(p[4])), 0.0)
		if p.size() > 6:
			# Mirar a un punto: toff:tlat:talto (toff admite c<delta>).
			var layout2 = route.cities.values()[0] if not route.cities.is_empty() else null
			var toff: float = float(p[6])
			if p[6].begins_with("c"):
				toff = layout2.rows[(layout2.rows.size() - 1) / 2] + float(p[6].substr(1))
			elif p[6].begins_with("e"):
				toff = route.route_length - float(p[6].substr(1))
			var target := route.land_point(toff, float(p[7]))
			target.y = route.scenery_height(toff, float(p[7])) + float(p[8])
			camera.look_at(target)
		for frame in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(p[0] + ".png"))
		print("SHOT ", p[0], " draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	quit(0)
