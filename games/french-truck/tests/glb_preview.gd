extends SceneTree
# Vista previa de GLB: godot --path . --script res://games/french-truck/tests/glb_preview.gd -- <glb> <png>
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(args[0], st) != OK:
		push_error("no se pudo leer"); quit(1); return
	var model: Node3D = doc.generate_scene(st)
	var vp := SubViewport.new()
	vp.size = Vector2i(1600, 800)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.72, 0.82)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.72, 0.75); env.environment.ambient_light_energy = 0.6
	vp.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-45, 35, 0); vp.add_child(sun)
	var pivot := Node3D.new(); vp.add_child(pivot)
	var box := _aabb(model, Transform3D.IDENTITY)
	print("AABB metros: ", box.size)
	var k := 1.0 / maxf(box.size.x, maxf(box.size.y, box.size.z))
	model.scale = Vector3.ONE * k
	model.position = -box.get_center() * k
	for i in 2:
		var m: Node3D = model if i == 0 else model.duplicate()
		var holder := Node3D.new(); holder.position = Vector3(-0.6 + i * 1.2, 0, 0); pivot.add_child(holder)
		holder.rotation_degrees.y = 35.0 if i == 0 else 215.0
		holder.add_child(m)
	var cam := Camera3D.new(); cam.position = Vector3(0, 0.45, 1.6); cam.look_at_from_position(cam.position, Vector3(0, 0, 0)); cam.fov = 45
	vp.add_child(cam)
	for f in 20: await process_frame
	vp.get_texture().get_image().save_png(args[1])
	quit()

func _aabb(n: Node, xf: Transform3D) -> AABB:
	var t: Transform3D = xf * ((n as Node3D).transform if n is Node3D else Transform3D.IDENTITY)
	var out := AABB()
	var first := true
	if n is MeshInstance3D:
		out = t * (n as MeshInstance3D).get_aabb(); first = false
	for c in n.get_children():
		var b := _aabb(c, t)
		if b.size != Vector3.ZERO:
			out = b if first else out.merge(b); first = false
	return out
