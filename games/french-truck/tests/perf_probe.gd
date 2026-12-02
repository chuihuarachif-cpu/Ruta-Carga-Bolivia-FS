extends SceneTree
## Sonda de rendimiento corta: monta despacho, enganche y carretera y muestra draw calls y censo.
## XDG_DATA_HOME=$(mktemp -d) xvfb-run -a godot --path . --rendering-driver opengl3 \
##   --script res://games/french-truck/tests/perf_probe.gd -- [fluida] [nocensus]
const ENTRY = preload("res://games/french-truck/Prototype.tscn")
var game
var census := true

## Reparto aproximado del coste por grupo de nodos (superficies, triángulos, sombras, etiquetas).
func _census(tag: String) -> void:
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


func _wait(n: int) -> void:
	for i in n:
		await process_frame

func _report(tag: String) -> void:
	await _wait(4)
	await RenderingServer.frame_post_draw
	var start := Time.get_ticks_usec()
	for i in 12:
		await RenderingServer.frame_post_draw
	var frame_ms := (Time.get_ticks_usec() - start) / 12000.0
	print("PROBE ", tag, " draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		" prims=", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), " frame_ms=%.2f" % frame_ms)
	if census:
		_census(tag)

func _draws() -> float:
	await _wait(2)
	await RenderingServer.frame_post_draw
	return Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)

## Cuánto bajan los draw calls al ocultar cada grupo (hijos de región, del tramo y del camión).
func _ablate(tag: String) -> void:
	var base := await _draws()
	print("ABLATE ", tag, " total=", base)
	var targets: Array[Node] = []
	for child in game.region.get_children():
		targets.append(child)
		if child.name.begins_with("Tramo"):
			for sub in child.get_children():
				targets.append(sub)
	targets.append(game.truck)
	for part in game.truck.get_children():
		targets.append(part)
		for sub in part.get_children():
			targets.append(sub)
	for child in game.region.get_children():
		if child.name.begins_with("CasaRural"):
			targets.append_array(child.get_children())
	for node in targets:
		if node is not Node3D or not (node as Node3D).visible:
			continue
		node.visible = false
		var now := await _draws()
		node.visible = true
		if base - now >= 4.0:
			print("   -%3d  %s" % [int(base - now), node.get_path().get_concatenated_names().replace("root/Prototype/", "")])

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	census = not args.has("nocensus")
	root.size = Vector2i(640, 360)
	var host := ENTRY.instantiate()
	root.add_child(host)
	await _wait(5)
	game = host.get_node("RutaDeCarga")
	if args.has("fluida"):
		game.career.data.performance = true
		game._apply_performance()
	var startup = game.startup
	await startup._open_base(String(game.career.graph.houses[0]), 0, true)
	startup._enter_career("jobs")
	game.ui.menu_changed.emit("rent")
	game.ui.rental_confirmed.emit()
	await _wait(5)
	game.ui.menu_changed.emit("jobs")
	var pick := 0
	for i in game.offered.size():
		if not bool(game.offered[i].empty):
			pick = i
			break
	game.ui.contract_selected.emit(pick)
	game.ui.dispatch.emit()
	await _wait(40)
	game._clear_boarding(); game.handbrake = false
	await _report("13_dispatch")
	if args.has("ablate"):
		await _ablate("13_dispatch")
	var trailer: Node3D = game.truck.trailer
	var forward: Vector3 = -trailer.global_basis.z
	game.driver.reset(trailer.global_position + forward * 2.15, forward)
	game.truck.position = game.driver.position
	game.truck.rotation.y = game.driver.heading
	game.road_s = game.region.progress(game.driver.position)
	game._switch_hitch(); game._update_hud()
	await _report("24_hitched")
	var gate: Vector3 = game.base_yard.to_global(Vector3(18.0, 0.0, 0.0))
	game.driver.reset(gate, game.base_yard.global_basis * Vector3(-1, 0, 0))
	game.truck.position = game.driver.position
	game.truck.rotation.y = game.driver.heading
	game.road_s = game.region.progress(game.driver.position)
	await _report("25_exit_gate")
	game.cargo_loaded = true
	game.phase = game.Phase.ROAD
	game.truck.cargo_visible(true)
	var limit: float = game.region.end_stop - 260.0
	for stop in [[300.0, "28_road_300"], [1500.0, "29_road_1500"], [4000.0, "30_road_4000"], [limit, "31_town"]]:
		game._reset_at(minf(float(stop[0]), limit))
		game._update_hud()
		await _wait(30)
		await _report(stop[1])
		if args.has("ablate") and stop[1] in ["28_road_300", "31_town"]:
			await _ablate(stop[1])
	if not game.region.service_centers.is_empty():
		var offset: float = game.region.services.gas
		game._reset_at(offset - 55.0)
		game._update_hud()
		await _wait(50)
		var station := game.region.find_child("GasolineraNv%d" % game.region.service_levels.gas, true, false) as Node3D
		if station != null:
			# El encuadre incluye las plazas al costado del surtidor.
			var camera := Camera3D.new()
			camera.far = game.camera.far
			station.add_child(camera)
			camera.look_at_from_position(station.to_global(Vector3(3.5, 5.0, 32.0)), station.to_global(Vector3(11.0, 2.0, 12.0)))
			camera.make_current()
			await _report("32_parador")
	quit(0)
