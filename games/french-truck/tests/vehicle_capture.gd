extends SceneTree
## Capturas del HUD de conducción, las cámaras y el aspecto del camión.
## XDG_DATA_HOME=$(mktemp -d) xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##   --script res://games/french-truck/tests/vehicle_capture.gd -- OUT_DIR [ANCHOxALTO]
const ENTRY = preload("res://games/french-truck/Prototype.tscn")
var out := "user://shots"
var game

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	call_deferred("_run")

func _wait(n: int) -> void:
	for i in n:
		await process_frame

func _shot(name: String) -> void:
	await _wait(3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("SHOT ", name, " draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		" prims=", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))

func _truck_cost() -> void:
	var meshes := 0
	var tris := 0
	var stack: Array[Node] = [game.truck]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D and node.visible and node.mesh != null:
			meshes += node.mesh.get_surface_count()
			tris += node.mesh.get_faces().size() / 3
		stack.append_array(node.get_children())
	print("TRUCK surfaces=", meshes, " triangles=", tris)

func _run() -> void:
	var size := Vector2i(1280, 720)
	var args := OS.get_cmdline_user_args()
	if args.size() > 1:
		var parts := args[1].split("x")
		size = Vector2i(int(parts[0]), int(parts[1]))
	root.size = size
	var host := ENTRY.instantiate()
	root.add_child(host)
	await _wait(10)
	game = host.get_node("RutaDeCarga")
	var startup = game.startup
	await startup._open_base(game.career.graph.houses[0], 0, true)
	await _wait(10)
	startup._enter_career("jobs")
	game.ui.menu_changed.emit("rent")
	game.ui.rental_confirmed.emit()
	await _wait(20)
	game.ui.base_requested.emit()
	await _wait(10)
	startup._enter_career("jobs")
	game.ui.dispatch.emit()
	await process_frame
	await process_frame
	await process_frame
	await _wait(40)
	_truck_cost()
	await _shot("a_parado_hud")
	game._toggle_handbrake()
	Input.action_press("truck_accel")
	await _wait(200)
	await _shot("b_acelerando")
	Input.action_press("truck_right", 0.5)
	await _wait(40)
	await _shot("c_giro")
	Input.action_release("truck_right")
	game._switch_camera()
	await _wait(30)
	await _shot("d_techo")
	game._switch_camera()
	game._look(Vector2(-260, 20))
	await _wait(20)
	await _shot("e_orbita_lateral")
	await _wait(260)
	await _shot("f_recentrada")
	Input.action_release("truck_accel")
	# Primer plano del camión y vista de maniobra con el remolque suelto detrás.
	game.orbit_yaw = 0.9
	game.orbit_pitch = 0.18
	game.orbit_distance = 11.0
	game.orbit_idle = -30.0
	await _wait(40)
	await _shot("h_primer_plano")
	game.driver.vx = 0.0
	var behind: Vector3 = game.truck.global_transform.basis * Vector3(0, 0, 14.0)
	game.truck.release_trailer()
	game.truck.park_trailer(game.truck.global_position + behind, game.truck.rotation.y)
	game.driver.gear = "R"
	game.orbit_idle = 5.0
	game.orbit_yaw = 0.3
	game.orbit_distance = 19.0
	await _wait(120)
	await _shot("i_maniobra_enganche")
	game.sunlight.light_energy = 0.03
	for node in game.get_children():
		if node is WorldEnvironment:
			var env: Environment = node.environment
			env.background_mode = Environment.BG_COLOR
			env.background_color = Color("070b14")
			env.ambient_light_energy = 0.07
			env.fog_light_color = Color("0a0f1a")
	game.headlights = true
	game.active_beam.visible = true
	game.truck.lights(true, false, false, 0, true)
	await _wait(20)
	await _shot("g_noche_faros")
	_truck_cost()
	host.free()
	quit(0)
