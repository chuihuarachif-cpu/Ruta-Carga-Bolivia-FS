extends SceneTree
## Capturas de cada semirremolque con su carga acoplado a una tractora (vista 3/4 delantera, lateral, 3/4 trasera).
##   XDG_DATA_HOME=$(mktemp -d) xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --script res://games/french-truck/tests/trailer_capture.gd -- OUT_DIR [id[:carga] ...]
var out := "user://trailers"

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	call_deferred("_run", args.slice(1))

func _run(filter: Array) -> void:
	root.size = Vector2i(1280, 640)
	var vehicles: Array = JSON.parse_string(FileAccess.get_file_as_string("res://games/french-truck/catalog/vehicles.json")).vehicles
	var specs: Array = JSON.parse_string(FileAccess.get_file_as_string("res://games/french-truck/catalog/trailers.json"))
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color("5b8fc7")
	sky.sky_horizon_color = Color("c9d6e0")
	sky.ground_horizon_color = Color("b4b8b0")
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = Sky.new()
	environment.sky.sky_material = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	var world := WorldEnvironment.new()
	world.environment = environment
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -35, 0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(120, 120)
	ground.mesh = plane
	var ground_material := StandardMaterial3D.new()
	ground_material.albedo_color = Color("6d6a60")
	ground.material_override = ground_material
	root.add_child(ground)
	var camera := Camera3D.new()
	camera.fov = 38
	camera.far = 200
	root.add_child(camera)
	camera.make_current()
	for spec: Dictionary in specs:
		for load: Array in spec.loads:
			var key := "%s:%s" % [spec.id, load[3]]
			if not filter.is_empty() and spec.id not in filter and key not in filter:
				continue
			var rig := TruckView.new()
			root.add_child(rig)
			rig.build(true, "box", vehicles[3], true, {"model": spec, "cargo_id": load[3], "train": 1})
			rig.connect_trailer()
			rig.suspension(func(_p: Vector3) -> float: return 0.0, 1.0 / 60.0, 0.0, Vector2.ZERO, true)
			var middle := (float(spec.front) + float(spec.rear)) * 0.5
			var center := rig.trailer.to_global(Vector3(0, 1.9, middle))
			var views := {"front": Vector3(15, 6.5, -17.0), "side": Vector3(27, 3.5, 0), "rear": Vector3(14, 6.0, 18.0)}
			for view: String in views:
				camera.global_position = center + views[view]
				camera.look_at(center - Vector3(0, 0.2, 0))
				for i in 4:
					await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("%s/%s_%s_%s.png" % [out, spec.id, load[3], view])
			print("SHOT ", key)
			rig.queue_free()
			await process_frame
	quit()

const TruckView = preload("res://games/french-truck/vehicles/truck_view.gd")
