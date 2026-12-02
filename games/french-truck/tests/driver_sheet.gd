extends SceneTree
## Captura del conductor a pie: frente, perfil y 3/4 en reposo y en cuatro fases de zancada.
## Uso: ... --script res://games/french-truck/tests/driver_sheet.gd -- SALIDA
const Walker = preload("res://games/french-truck/characters/walking_driver.gd")
const SkyEnvironment = preload("res://games/french-truck/world/sky_environment.gd")

func _initialize() -> void:
	call_deferred("_run")

func _shot(out: String, name: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/driver"
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	var world := Node3D.new()
	root.add_child(world)
	SkyEnvironment.build(world)
	var floor := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30, 30)
	floor.mesh = plane
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("6f8f4c")
	floor.material_override = fm
	world.add_child(floor)
	var camera := Camera3D.new()
	camera.fov = 30.0
	world.add_child(camera)
	camera.current = true
	var ground := func(_p: Vector3) -> float: return 0.0
	var walker := Walker.new()
	world.add_child(walker)
	walker.setup(ground, Vector3.ZERO, 0.0)
	var views := {"front": Vector3(0, 1.1, -4.2), "side": Vector3(4.2, 1.1, 0), "tq": Vector3(-2.8, 1.5, -3.2), "face": Vector3(-0.5, 1.7, -1.2), "hem": Vector3(-1.2, 1.0, -1.4)}
	for key: String in views:
		camera.global_position = views[key]
		camera.look_at(Vector3(0, 1.65 if key == "face" else 0.95, 0))
		await _shot(out, "idle_" + key)
	# Caminata: se avanza hacia -Z (frente del modelo) y se captura de perfil en distintas fases.
	var step := 0
	for i in 160:
		walker.walk(1.0 / 60.0, Vector3(0, 0, -1), func(p: Vector3) -> Vector3: return p)
		if i % 11 == 5 and step < 6:
			camera.global_position = walker.global_position + Vector3(4.2, 1.1, 0)
			camera.look_at(walker.global_position + Vector3(0, 0.95, 0))
			await _shot(out, "walk_%d" % step)
			step += 1
	quit(0)
