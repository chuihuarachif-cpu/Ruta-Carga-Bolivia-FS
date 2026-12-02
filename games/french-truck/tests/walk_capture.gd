extends SceneTree
## Capturas del modo a pie: frente a la casa y junto a la puerta del conductor.
## XDG_DATA_HOME=$(mktemp -d) xvfb-run -a -s "-screen 0 1280x720x24" godot --path . \
##   --rendering-driver opengl3 --script res://games/french-truck/tests/walk_capture.gd -- SALIDA_DIR [indice_vehiculo]

const ENTRY = preload("res://games/french-truck/Prototype.tscn")

func _initialize() -> void:
	call_deferred("_run")

func _shot(out: String, name: String) -> void:
	for i in 4:
		await process_frame
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "/tmp"
	var vehicle := int(args[1]) if args.size() > 1 else -1
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	var host := ENTRY.instantiate()
	root.add_child(host)
	await process_frame
	var game = host.get_node("RutaDeCarga")
	game.set_physics_process(false)
	var startup = game.startup
	await startup._open_base(game.career.graph.houses[0], 0, true)
	startup._enter_career("jobs")
	game.ui.menu_changed.emit("rent")
	if vehicle >= 0:
		game.selected_vehicle = vehicle
		game.ui.vehicle_picker.select(vehicle)
	game.ui.rental_confirmed.emit()
	await startup._open_base(String(game.career.data.home), int(game.career.data.modular_style), false)
	var walk = game.walk
	if vehicle < 0:
		await _shot(out, "01_frente_a_la_casa")
	var truck = game.truck
	var door: Vector3 = truck.driver_door_point()
	var at: Vector3 = truck.to_global(door + Vector3(-1.0, 0.0, 0.0))
	at.y = walk.driver.global_position.y
	walk.driver.global_position = at
	walk.driver.heading = truck.rotation.y - PI * 0.5
	walk.cam_yaw = PI * 0.5 + 0.45
	walk.cam_pitch = 0.18
	for i in 40:
		await process_frame
	await _shot(out, "02_puerta_del_conductor" + ("" if vehicle < 0 else "_v%d" % vehicle))
	if vehicle >= 0:
		quit()
		return
	walk.board()
	for i in 22:
		await process_frame
	await _shot(out, "03_subiendo")
	quit()
