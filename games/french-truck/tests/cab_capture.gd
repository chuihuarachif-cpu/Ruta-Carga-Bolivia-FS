extends SceneTree
## Capturas de la vista de cabina (interior compartido) en varios camiones del catálogo.
## xvfb-run -a godot --path . --rendering-driver opengl3 --script res://games/french-truck/tests/cab_capture.gd -- OUT_DIR [INDICES separados por coma] [fast] [reposo: solo las dos primeras tomas de cabina]
const ENTRY = preload("res://games/french-truck/Prototype.tscn")
var out := "user://cab"
var indices := [0, 1, 2, 3, 7]
var game

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		indices = []
		for part in args[1].split(","):
			indices.append(int(part))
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

func _run() -> void:
	Engine.set_meta("legacy_truck_qa", true)
	root.size = Vector2i(1280, 720) if not OS.get_cmdline_user_args().has("fast") else Vector2i(960, 540)
	var failed := false
	for index in indices:
		var host := ENTRY.instantiate()
		root.add_child(host)
		await _wait(10)
		game = host.get_node("RutaDeCarga")
		game.ui.vehicle_picker.item_selected.emit(index)
		await _wait(5)
		var id := String(game.vehicles[index].id)
		game.ui.dispatch.emit()
		await _wait(60)
		game.handbrake = false
		await _shot(id + "_0_exterior")
		# Exterior -> Cabina
		game.ui.camera_switch.emit()
		await _wait(8)
		if not (game.cab_view and game.truck.interior.visible and absf(game.camera.near - 0.05) < 0.001):
			push_error("La vista de cabina no se activó en " + id)
			failed = true
		await _shot(id + "_a_reposo")
		game._look(Vector2(0, 150))
		await _wait(25)
		await _shot(id + "_a2_abajo")
		if OS.get_cmdline_user_args().has("reposo"):
			host.queue_free()
			await _wait(3)
			continue
		game._look(Vector2(0, -150))
		await _wait(25)
		Input.action_press("truck_accel")
		await _wait(150)
		await _shot(id + "_b_marcha")
		Input.action_press("truck_right", 0.12)
		game.indicator = 1
		for i in 70:
			game.driver.vx = maxf(game.driver.vx, 6.0)
			await process_frame
		print("STEER ", id, " wheel_angle=", game.driver.wheel_angle, " shown=", game.truck.interior.steer_shown, " rot=", game.truck.interior.wheel.rotation.z)
		await _shot(id + "_c_giro_derecha")
		Input.action_release("truck_right")
		Input.action_release("truck_accel")
		game.indicator = 0
		game._look(Vector2(-210, 0))
		await _wait(25)
		await _shot(id + "_d_mirada_izquierda")
		game._look(Vector2(520, 60))
		await _wait(25)
		await _shot(id + "_e_mirada_derecha")
		game._look(Vector2(-300, 0))
		game._look(Vector2(1000, 0))
		await _wait(25)
		await _shot(id + "_f_mirada_atras")
		# Cabina -> Techo -> Exterior
		game.ui.camera_switch.emit()
		await _wait(5)
		if game.cab_view or not game.roof_view or game.truck.interior.visible or absf(game.camera.near - 0.28) > 0.001:
			push_error("El ciclo Cabina -> Techo falló en " + id)
			failed = true
		game.ui.camera_switch.emit()
		await _wait(5)
		if game.cab_view or game.roof_view:
			push_error("El ciclo Techo -> Exterior falló en " + id)
			failed = true
		host.queue_free()
		await _wait(3)
	quit(1 if failed else 0)
