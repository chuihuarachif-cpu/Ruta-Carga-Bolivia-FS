extends SceneTree
## Capturas de catálogo sin escena de carrera: OUT_DIR.
const TruckView = preload("res://games/french-truck/vehicles/truck_view.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if not args.is_empty() else "/tmp/exterior_shots"
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(960, 600)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("a9c3d5")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c7d9e4")
	env.ambient_light_energy = 0.85
	var world := WorldEnvironment.new()
	world.environment = env
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -35, 0)
	root.add_child(sun)
	var camera := Camera3D.new()
	camera.fov = 30
	camera.position = Vector3(9, 5, -10)
	root.add_child(camera)
	camera.look_at(Vector3(0, 1.8, 0))
	camera.make_current()
	var vehicles: Array = JSON.parse_string(FileAccess.get_file_as_string("res://games/french-truck/catalog/vehicles.json")).vehicles
	for spec: Dictionary in vehicles:
		if not spec.has("model"):
			continue
		var rig := TruckView.new()
		root.add_child(rig)
		rig.build(true, "box", spec, true, {"train": 0})
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(String(spec.id) + ".png"))
		print("SHOT ", spec.id)
		rig.queue_free()
		await process_frame
	quit()
