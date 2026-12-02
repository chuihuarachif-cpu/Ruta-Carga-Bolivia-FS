extends SceneTree
## Captura rapida de la base del jugador en los niveles pedidos (por defecto 1, 3 y 5).
## Por nivel guarda: vista aerea (overview), portón (gate) y bahias (bays) y casa (house).
## Uso:
## XDG_DATA_HOME=$(mktemp -d) xvfb-run -a -s "-screen 0 1280x720x24" godot --path . \
##   --rendering-driver opengl3 --script res://games/french-truck/tests/base_capture.gd -- SALIDA_DIR [niveles: 1,3,5]
const RuralYard = preload("res://games/french-truck/world/rural_yard.gd")
const LogisticsParking = preload("res://games/french-truck/world/logistics_parking.gd")
const SkyEnvironment = preload("res://games/french-truck/world/sky_environment.gd")

var out := "user://base"
var levels: Array[int] = [1, 3, 5]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		levels.clear()
		for part in args[1].split(","):
			levels.append(int(part))
	DirAccess.make_dir_recursive_absolute(out)
	call_deferred("_run")

func _shot(name: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("SHOT ", name)

func _run() -> void:
	root.size = Vector2i(1280, 720)
	var world := Node3D.new()
	root.add_child(world)
	SkyEnvironment.build(world)
	var camera := Camera3D.new()
	camera.fov = 60.0
	camera.far = 900.0
	world.add_child(camera)
	camera.current = true
	for lot_level in levels:
		var yard := RuralYard.new()
		world.add_child(yard)
		var slots: int = LogisticsParking.CAPACITIES[lot_level - 1]
		yard.build("Cochabamba", slots, {}, lot_level - 1, true, false, 0, 0)
		await process_frame
		_silhouette_rig(yard)
		_place(camera, yard.overview_eye, yard.overview_focus)
		await _shot("nivel%d_overview" % lot_level)
		_place(camera, yard.gate_eye, yard.gate_focus)
		await _shot("nivel%d_gate" % lot_level)
		_place(camera, yard.bays_eye, yard.bays_focus)
		await _shot("nivel%d_bays" % lot_level)
		_place(camera, yard.house_eye, yard.house_focus)
		await _shot("nivel%d_house" % lot_level)
		_place(camera, Vector3(-36.0, 4.0, -8.0), Vector3(-22.0, 2.0, -12.0))
		await _shot("nivel%d_neighbours" % lot_level)
		yard.free()
	quit(0)

## Silueta de 2.5 x 4 x 18 m en la plaza 1 (solo captura): comprueba que un rig quepa en la plaza.
func _silhouette_rig(yard: RuralYard) -> void:
	var bay: Dictionary = yard.parking.bays[0]
	var mesh := BoxMesh.new()
	mesh.size = Vector3(2.5, 4.0, 18.0)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = Vector3(bay.center.x, 2.0, bay.center.z)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(1.0, 0.45, 0.1, 0.55)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	instance.material_override = material
	yard.add_child(instance)

func _place(camera: Camera3D, eye: Vector3, focus: Vector3) -> void:
	camera.position = eye
	camera.look_at(focus, Vector3.UP)
