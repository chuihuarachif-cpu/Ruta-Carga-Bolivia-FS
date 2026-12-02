extends SceneTree
## Captura visual del flujo completo. Uso:
## Añade "menus" tras OUT_DIR para detenerse antes de conducir.
## Añade "estacionados" para encuadrar las tractoras del parador y del patio.
## XDG_DATA_HOME=$(mktemp -d) xvfb-run -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##   --script res://games/french-truck/tests/visual_capture.gd -- OUT_DIR
const ENTRY = preload("res://games/french-truck/Prototype.tscn")
const Route = preload("res://games/french-truck/world/bolivia_route.gd")
const RuralYard = preload("res://games/french-truck/world/rural_yard.gd")
const SkyEnvironment = preload("res://games/french-truck/world/sky_environment.gd")
var out := "user://shots"
var game
## "base" as second argument skips the long driving captures and only records the base loop.
var base_only := false
var census := false

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	base_only = args.has("base")
	census = args.has("census")
	DirAccess.make_dir_recursive_absolute(out)
	call_deferred("_run")

func _wait(n: int) -> void:
	for i in n:
		await process_frame

func _shot(name: String) -> void:
	await _wait(3)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out.path_join(name + ".png"))
	_census(name)
	print("SHOT ", name, " fps=", Engine.get_frames_per_second(),
		" draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		" prims=", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))

## Reparto aproximado del coste por grupo de nodos (superficies, triángulos, sombras, etiquetas).
func _census(tag: String) -> void:
	if not census or tag < "13" or tag.begins_with("21_") or tag.begins_with("20_"):
		return
	var groups := {}
	_census_walk(game, 0, "", groups)
	var rows: Array = []
	for key: String in groups:
		rows.append([key, groups[key]])
	rows.sort_custom(func(a, b): return a[1].surf > b[1].surf)
	print("CENSUS ", tag)
	for i in mini(14, rows.size()):
		var g: Dictionary = rows[i][1]
		print("  %-46s surf=%4d tris=%7d shadow=%4d labels=%d multi=%d" % [rows[i][0], g.surf, g.tris, g.shadow, g.labels, g.multi])

func _census_walk(node: Node, depth: int, key: String, groups: Dictionary) -> void:
	if node is Node3D and not (node as Node3D).visible:
		return
	if depth in [1, 2, 3] and node is Node3D:
		key = (key + "/" if not key.is_empty() else "") + String(node.name).rstrip("0123456789@")
	if node is MeshInstance3D and node.mesh != null:
		var g := _group(groups, key)
		for surface in node.mesh.get_surface_count():
			g.surf += 1
			var arrays: Array = node.mesh.surface_get_arrays(surface)
			var idx = arrays[Mesh.ARRAY_INDEX]
			g.tris += (idx.size() if idx != null else arrays[Mesh.ARRAY_VERTEX].size()) / 3
			if node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				g.shadow += 1
	elif node is MultiMeshInstance3D and node.multimesh != null and node.multimesh.mesh != null:
		var g := _group(groups, key)
		g.multi += 1
		g.surf += node.multimesh.mesh.get_surface_count()
		var count: int = node.multimesh.visible_instance_count if node.multimesh.visible_instance_count >= 0 else node.multimesh.instance_count
		var per := 0
		for surface in node.multimesh.mesh.get_surface_count():
			var arrays: Array = node.multimesh.mesh.surface_get_arrays(surface)
			var idx = arrays[Mesh.ARRAY_INDEX]
			per += (idx.size() if idx != null else arrays[Mesh.ARRAY_VERTEX].size()) / 3
		g.tris += per * count
	elif node is Label3D:
		_group(groups, key).labels += 1
	for child in node.get_children():
		_census_walk(child, depth + 1, key, groups)

func _group(groups: Dictionary, key: String) -> Dictionary:
	if not groups.has(key):
		groups[key] = {"surf": 0, "tris": 0, "shadow": 0, "labels": 0, "multi": 0}
	return groups[key]

func _run() -> void:
	root.size = Vector2i(1280, 720)
	if OS.get_cmdline_user_args().has("estacionados"):
		await _parked_trucks()
		return
	var host := ENTRY.instantiate()
	root.add_child(host)
	await _wait(10)
	game = host.get_node("RutaDeCarga")
	var startup = game.startup
	await _wait(30); await _shot("01_menu")
	startup.show_profile(); await _shot("02_profile")
	startup.show_options(); await _shot("03_options")
	startup.show_rental(); await _wait(12); await _shot("04_rent")
	startup.pending_new = true; startup.show_rental(); await _wait(12); await _shot("04b_rent_new_flow")
	startup.choose_rent(1, 2); await _wait(12); await _shot("04c_rent_alt")
	startup.pending_new = false
	startup.show_houses(); await _wait(10); await _shot("05_houses")
	startup._step_house(1); await _wait(10); await _shot("05b_houses")
	startup.show_map(); await _wait(8); await _shot("06_map")
	startup.selected_town = String(game.career.graph.houses[0]); startup.show_map(); await _wait(8); await _shot("06b_map_selected")
	var key: String = game.career.graph.houses[0]
	await startup._open_base(key, 0, true)
	await _wait(30); await _shot("07_base_arrival")
	startup._enter_career("jobs"); await _wait(5); await _shot("08_jobs_no_rent")
	game.ui.menu_changed.emit("rent"); await _wait(5); await _shot("09_rent_ingame")
	game.ui.rental_confirmed.emit(); await _wait(30); await _shot("10_parked")
	game.ui.base_requested.emit(); await _wait(30); await _shot("11_base_with_truck")
	startup._enter_career("jobs"); await _wait(5); await _shot("12_jobs")
	if OS.get_cmdline_user_args().has("menus"):
		host.free()
		quit(0)
		return
	game.ui.dispatch.emit(); await _wait(60); await _shot("13_dispatch")
	if OS.get_cmdline_user_args().has("road"):
		await _road_flow()
		host.free()
		quit(0)
		return
	if base_only:
		await _base_flow(host)
		await _road_flow()
		host.free()
		quit(0)
		return
	# Conducir: acelerador simulado
	Input.action_press("ui_up") if InputMap.has_action("ui_up") else null
	for a in ["accelerate", "throttle", "move_forward"]:
		if InputMap.has_action(a): Input.action_press(a)
	if "handbrake" in game: game.handbrake = false
	await _wait(240); await _shot("14_driving")
	if game.has_method("_switch_camera"):
		game._switch_camera(); await _wait(30); await _shot("15_cam2")
		game._switch_camera(); await _wait(30); await _shot("16_cam3")
	await _wait(600); await _shot("17_driving_far")
	await _base_flow(host)
	await _road_flow()
	host.free()
	quit(0)

func _parked_trucks() -> void:
	var world := Node3D.new()
	root.add_child(world)
	game = world
	SkyEnvironment.build(world)
	SkyEnvironment.set_day_phase(0.42)
	var camera := Camera3D.new()
	camera.fov = 59.0
	camera.far = 1600.0
	world.add_child(camera)
	camera.current = true
	var graph: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://games/french-truck/data/corridors.json"))
	var road: Dictionary = graph.roads[0]
	var route := Route.new()
	world.add_child(route)
	route.build_corridor(road, graph.places[road.a], graph.places[road.b], "Recepción", "", "Acopio", 0,
		float(graph.scale), false, false)
	route.stream(route.services.gas)
	var station := route.find_child("GasolineraNv%d" % route.service_levels.gas, true, false) as Node3D
	if station == null:
		push_error("No se encontró la gasolinera para la captura")
		quit(1)
		return
	camera.look_at_from_position(station.to_global(Vector3(3.5, 5.0, 32.0)),
		station.to_global(Vector3(11.0, 2.0, 12.0)))
	await _shot("camiones_parador")
	route.free()
	var yard := RuralYard.new()
	world.add_child(yard)
	yard.build("San Lorenzo", 9, {"tk_bolivia_tractor/sleeper": {"color": "c0623f"},
		"tk_bolivia_europeo/day": {"color": "70a9c1"}}, 0, true, false, 0, 0)
	camera.look_at_from_position(Vector3(34.0, 4.6, 5.0), Vector3(23.0, 2.0, 17.0))
	await _shot("camiones_patio")
	world.free()
	quit(0)

## Lot growth, booth, coupling guide, exit and delivery result (new base loop).
func _base_flow(host: Node) -> void:
	game._show_garage()
	game.ui.menu_changed.emit("rent"); await _wait(12); await _shot("20_bays_view")
	for slots in [2, 9, 16, 24, 31]:
		game.career.data.slots = slots
		game.career.data.owned = {}
		for i in mini(slots, 6):
			game.career.data.owned["truck/qa%d" % i if i % 2 == 0 else "trailer/qa%d" % i] = {"color": "c0623f" if i % 2 == 0 else "6fb3c9"}
		game._clear_yard(); game._make_garage()
		game.base_view = "overview"
		game.base_camera_ready = false
		game.ui.show_garage(false)
		game.ui.root.hide()
		await _wait(8); await _shot("21_lot_overview_slots_%d" % slots)
		game.ui.root.show()
	game.career.data.owned = {}
	game.career.data.slots = 2
	game._clear_yard(); game._make_garage()
	game.ui.menu_changed.emit("jobs"); await _wait(15); await _shot("22_booth_jobs")
	game.ui.dispatch.emit(); await _wait(12)
	game._clear_boarding(); game.handbrake = false
	var trailer: Node3D = game.truck.trailer
	if trailer != null:
		var forward: Vector3 = -trailer.global_basis.z
		game.driver.reset(trailer.global_position + forward * 7.0, forward)
		game.driver.gear = "R"
		game.truck.position = game.driver.position
		game.truck.rotation.y = game.driver.heading
		game.road_s = game.region.progress(game.driver.position)
		game.orbit_yaw = 0.9; game._update_hud(); await _wait(12); await _shot("23_hitch_guide")
		game.driver.reset(trailer.global_position + forward * 2.15, forward)
		game.truck.position = game.driver.position
		game._update_hud(); await _wait(8)
		game._switch_hitch(); game._update_hud(); await _wait(8); await _shot("24_hitched")
	game.driver.gear = "D"
	var gate: Vector3 = game.base_yard.to_global(Vector3(18.0, 0.0, 0.0))
	game.driver.reset(gate, game.base_yard.global_basis * Vector3(-1, 0, 0))
	game.truck.position = game.driver.position
	game.truck.rotation.y = game.driver.heading
	game.road_s = game.region.progress(game.driver.position)
	Input.action_press("truck_accel", 0.8)
	await _wait(60); await _shot("25_exit_gate")
	Input.action_release("truck_accel")
	game.phase = game.Phase.ROAD
	game._finish_delivery(); await _wait(8); await _shot("26_delivery_result")
	game.ui.result_choice.emit("more"); await _wait(15); await _shot("27_more_loads")


## Piloto automático de prueba: camión enganchado y cargado, colocado en la carretera real
## a 300 m, 1500 m y 4000 m del origen y en el pueblo de destino.
func _road_flow() -> void:
	game.ui.menu_changed.emit("jobs"); await _wait(10)
	game.ui.dispatch.emit(); await _wait(90)
	if game.region == null or game.truck == null:
		print("ROAD sin región: no se pudo despachar")
		return
	game._clear_boarding(); game.handbrake = false
	game.cargo_loaded = true
	game.phase = game.Phase.ROAD
	if game.truck.trailer != null:
		game.truck.connect_trailer()
		game.truck.cargo_visible(true)
	game.orbit_yaw = game.ORBIT_HOME_YAW
	var limit: float = game.region.end_stop - 260.0
	# Paradas repartidas por el tramo real: el corredor de la partida es más corto que 4000 m,
	# así que fijar offsets fijos los aplastaba todos contra el final (las capturas salían iguales).
	var stops := [[300.0, "28_road_300"], [limit * 0.45, "29_road_mid"], [limit * 0.7, "30_road_far"], [limit, "31_town"]]
	print("ROAD limit=", limit)
	for stop in stops:
		var offset := minf(float(stop[0]), limit)
		game._reset_at(offset)
		game._update_hud()
		# El terreno se transmite por etapas: esperar a que el camión esté asentado antes de avanzar.
		await _wait(120)
		var before: Vector3 = game.truck.global_position
		# Avance real: acelerador sostenido para que cada captura muestre un camión en movimiento.
		Input.action_press("truck_accel", 0.6)
		await _wait(90)
		Input.action_release("truck_accel")
		print("ROAD ", stop[1], " offset=", offset, " moved=", snappedf(before.distance_to(game.truck.global_position), 0.1), " m road_s=", snappedf(game.road_s, 0.1))
		await _shot(stop[1])
