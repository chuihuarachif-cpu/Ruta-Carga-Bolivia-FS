extends SceneTree
## Captura cada estilo de casa (GLB) en vista 3/4 frontal y otra trasera lateral.
## Uso: ... --script res://games/french-truck/tests/house_sheet.gd -- SALIDA [niveles 3,5] [estilos 0-13: 0,1,2]
const Houses = preload("res://games/french-truck/houses/house_models.gd")
const SkyEnvironment = preload("res://games/french-truck/world/sky_environment.gd")
var out := "user://houses"

func _initialize() -> void:
	call_deferred("_run")

func _shot(name: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var levels: Array = [3]
	if args.size() > 1:
		levels = Array(args[1].split(",")).map(func(s): return int(s))
	var styles: Array = range(Houses.STYLES.size())
	if args.size() > 2:
		styles = Array(args[2].split(",")).map(func(s): return int(s))
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	var world := Node3D.new()
	root.add_child(world)
	SkyEnvironment.build(world)
	var camera := Camera3D.new()
	camera.fov = 50.0
	camera.far = 400.0
	world.add_child(camera)
	camera.current = true
	for style: int in styles:
		for level: int in levels:
			var packed := Houses.scene(style, level)
			var model := packed.instantiate() as Node3D
			world.add_child(model)
			var box := Houses.bounds(model)
			var c := box.get_center()
			var r := maxf(box.size.x, box.size.z) * 0.62 + 4.0
			var views := {"a": Vector3(0.55, 0.30, 0.85), "b": Vector3(-0.8, 0.45, -0.6)}
			for key: String in views:
				var dir: Vector3 = views[key].normalized()
				camera.global_position = c + dir * r * 1.5
				camera.look_at(c + Vector3(0, -0.5, 0))
				await _shot("h%02d_L%d_%s" % [style, level, key])
			model.queue_free()
			await process_frame
	quit(0)
