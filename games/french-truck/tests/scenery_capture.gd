extends SceneTree
## Captura rapida del paisaje sin el flujo completo. Uso:
## xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##   --script res://games/french-truck/tests/scenery_capture.gd -- SALIDA [fluida] a:b:offset:lateral:altura:giro[:cabeceo[:cuadro]] ...
## El giro y el cabeceo van en grados; 0 mira hacia delante por la carretera.
const Route = preload("res://games/french-truck/world/bolivia_route.gd")
const SkyEnvironment = preload("res://games/french-truck/world/sky_environment.gd")

var out := "user://scenery"
var fluid := false
var no_fog := false
var fog_override := -1.0
var day_override := -1.0
var specs: Array[String] = []

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	for i in range(1, args.size()):
		if args[i] == "fluida":
			fluid = true
		elif args[i].begins_with("dia="):
			day_override = float(args[i].get_slice("=", 1))
		elif args[i].begins_with("niebla="):
			fog_override = float(args[i].get_slice("=", 1))
		elif args[i] == "sinniebla":
			no_fog = true
		else:
			specs.append(args[i])
	DirAccess.make_dir_recursive_absolute(out)
	call_deferred("_run")

func _run() -> void:
	root.size = Vector2i(1280, 720)
	var graph: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://games/french-truck/data/corridors.json"))
	var world := Node3D.new()
	root.add_child(world)
	var atmosphere := SkyEnvironment.build(world)
	SkyEnvironment.apply_quality(atmosphere.sun, atmosphere.environment, fluid)
	atmosphere.environment.fog_enabled = not no_fog
	if fog_override >= 0.0:
		atmosphere.environment.fog_density = fog_override
	print("FOG density=", atmosphere.environment.fog_density, " mode=", atmosphere.environment.fog_mode)
	root.msaa_3d = Viewport.MSAA_DISABLED if fluid else Viewport.MSAA_2X
	var camera := Camera3D.new()
	camera.fov = 68.0
	camera.far = 2400.0
	world.add_child(camera)
	camera.current = true
	var route: Route
	var current := ""
	for spec in specs:
		if spec.begins_with("poi:"):
			await _poi(spec, graph, world, camera)
			continue
		var parts := spec.split(":")
		var key := parts[0] + ":" + parts[1]
		if key != current:
			if route != null:
				route.free()
			var road: Dictionary
			for candidate: Dictionary in graph.roads:
				if (candidate.a == parts[0] and candidate.b == parts[1]) or (candidate.a == parts[1] and candidate.b == parts[0]):
					road = candidate.duplicate()
					if candidate.a != parts[0]:
						road.a = candidate.b
						road.b = candidate.a
			route = Route.new()
			world.add_child(route)
			route.build_corridor(road, graph.places[road.a], graph.places[road.b], "Recepción", "Siguiente", "Acopio", 0,
				float(graph.scale), false, fluid)
			current = key
		var offset := float(parts[2])
		# Offsets past the corridor end would render an empty view; say so instead of saving a grey frame.
		if offset < 0.0 or offset > route.route_length:
			print("AVISO ", spec, ": offset %.0f fuera del tramo (largo %.0f m)" % [offset, route.route_length])
			continue
		route.stream(offset)
		if day_override >= 0.0:
			SkyEnvironment.set_day_phase(day_override)
		var lateral := float(parts[3])
		var at := route.road_point(offset, lateral)
		at.y = maxf(at.y, route.scenery_height(offset, lateral)) + float(parts[4])
		var forward := route.road_forward(offset)
		var yaw := atan2(-forward.x, -forward.z) - deg_to_rad(float(parts[5]))
		var pitch := deg_to_rad(float(parts[6])) if parts.size() > 6 else 0.0
		camera.global_position = at
		camera.rotation = Vector3(pitch, yaw, 0.0)
		var name := parts[7] if parts.size() > 7 else "%s_%s_%d" % [parts[0], parts[1], int(offset)]
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.save_png(out.path_join(name + ".png"))
		print("SHOT ", name, " draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			" prims=", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	quit(0)

## poi:<kind>:<a>:<b> frames a point of interest at 150 m and 20 m ahead of the camera.
## kinds: peaje (toll gantry at the route end), gasolinera (gas station), mirador (lookout), puente (first bridge).
func _poi(spec: String, graph: Dictionary, world: Node3D, camera: Camera3D) -> void:
	var parts := spec.split(":")
	var kind := parts[1]
	var road: Dictionary
	for candidate: Dictionary in graph.roads:
		if (candidate.a == parts[2] and candidate.b == parts[3]) or (candidate.a == parts[3] and candidate.b == parts[2]):
			road = candidate.duplicate()
			if candidate.a != parts[2]:
				road.a = candidate.b
				road.b = candidate.a
	var route := Route.new()
	world.add_child(route)
	route.build_corridor(road, graph.places[road.a], graph.places[road.b], "Recepción", "Siguiente", "Acopio", 0,
		float(graph.scale), false, fluid)
	var point := -1.0
	match kind:
		"peaje": point = route.end_stop
		"gasolinera": point = float(route.services.get("gas", -1.0))
		"mirador": point = route._lookout_offset()
		"puente":
			if not route.biomes.bridges.is_empty():
				var span: Vector2 = route.biomes.bridges[0]
				point = (span.x + span.y) * 0.5
	if point < 0.0:
		print("AVISO ", spec, ": no hay ", kind, " en este tramo")
		route.free()
		return
	route.stream(maxf(0.0, point - 150.0))
	for distance in [150.0, 20.0]:
		# The lookout view is 10 m further back, so its brown sign is inside the 20 m frame.
		var offset := maxf(0.0, point - distance - (10.0 if kind == "mirador" else 0.0))
		route.stream(offset)
		var forward := route.road_forward(offset)
		var yaw := atan2(-forward.x, -forward.z)
		if kind == "mirador":
			# 25 degrees towards the open side (right, or left when the lay-by is mirrored).
			yaw -= deg_to_rad(25.0) * route._view_side(point)
		camera.global_position = route.road_point(offset, 0.0) + Vector3.UP * 2.6
		camera.rotation = Vector3(deg_to_rad(-4.0), yaw, 0.0)
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var name := "poi_%s_%d" % [kind, int(distance)]
		image.save_png(out.path_join(name + ".png"))
		print("SHOT ", name, " draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			" prims=", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	route.free()
