extends SceneTree
## Cuerpos y cargas de los semirremolques: carga de los GLB, presupuesto de triángulos y materiales, mallas
## compartidas entre las unidades del tren y visibilidad de la carga.
##   XDG_DATA_HOME="$(mktemp -d)" godot --headless --path . --script res://games/french-truck/tests/trailer_check.gd
const TruckView = preload("res://games/french-truck/vehicles/truck_view.gd")
const TRI_BUDGET := 9000
const MATERIAL_BUDGET := 6
var failures: Array[String] = []

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	await process_frame
	var specs: Array = JSON.parse_string(FileAccess.get_file_as_string("res://games/french-truck/catalog/trailers.json"))
	for spec: Dictionary in specs:
		var kit := "res://games/french-truck/vehicles/trailers/trailer_%s.glb" % spec.id
		_check(ResourceLoader.exists(kit), "%s: missing %s" % [spec.id, kit])
		for load: Array in spec.loads:
			_check_trailer(spec, String(load[3]))
	_check_cabs()
	for message in failures:
		push_error(message)
	print("TRAILER CHECK: ", "PASS" if failures.is_empty() else "FAIL", " (", failures.size(), " errors)")
	quit(0 if failures.is_empty() else 1)

func _stats(node: Node3D) -> Dictionary:
	var tris := 0
	var meshes := {}
	var materials := {}
	for item in node.find_children("*", "MeshInstance3D", true, false):
		var shape := item as MeshInstance3D
		if not shape.is_visible_in_tree() or shape.mesh == null:
			continue
		if item.get_parent() != null and item.get_parent().name.begins_with("Rueda"):
			continue
		tris += shape.mesh.get_faces().size() / 3
		meshes[shape.mesh] = true
		for surface in shape.mesh.get_surface_count():
			var material: Material = shape.get_surface_override_material(surface)
			if material == null:
				material = shape.mesh.surface_get_material(surface)
			materials[material] = true
	return {"tris": tris, "meshes": meshes, "materials": materials}

func _check_trailer(spec: Dictionary, cargo: String) -> void:
	var rig := TruckView.new()
	root.add_child(rig)
	rig.build(true, "box", {"style": "sleeper"}, true, {"model": spec, "cargo_id": cargo, "train": 3})
	var has_kit := rig.trailer.get_node_or_null("Kit") != null
	if FileAccess.file_exists("res://games/french-truck/vehicles/trailers/trailer_%s.glb" % spec.id):
		_check(has_kit, "%s: GLB body not used" % spec.id)
	var loaded := _stats(rig.trailer)
	var body_only := _body_only(rig)
	var label := "%s/%s" % [spec.id, cargo]
	# the kit (body + load) is what the Blender builder budgets; wheels, axles and legs stay procedural
	var kit := _stats(rig.trailer.get_node("Kit")) if has_kit else {"tris": 0, "materials": {}}
	var kit_load := _stats(rig.cargo_visual) if has_kit else {"tris": 0, "materials": {}}
	var kit_tris: int = kit.tris + kit_load.tris
	var kit_materials := {}
	for material in kit.materials:
		kit_materials[material] = true
	for material in kit_load.materials:
		kit_materials[material] = true
	print("%-18s kit=%5d tris, %d materials | whole trailer incl. wheels/legs=%5d (unloaded %5d), %d meshes" % [
		label, kit_tris, kit_materials.size(), loaded.tris, body_only.tris, loaded.meshes.size()])
	_check(kit_tris <= TRI_BUDGET, "%s: kit has %d triangles (budget %d)" % [label, kit_tris, TRI_BUDGET])
	_check(kit_materials.size() <= MATERIAL_BUDGET, "%s: kit has %d materials" % [label, kit_materials.size()])
	# the second and third units reuse the very same mesh resources as the first
	for row in rig.trailers_after_first:
		var other := _stats(row.unit)
		for mesh in other.meshes:
			if mesh.get_surface_count() > 0 and mesh.get_faces().size() > 3000:
				_check(loaded.meshes.has(mesh), "%s: a clone duplicated a large mesh" % label)
	rig.cargo_visible(false)
	var unloaded := _stats(rig.trailer)
	_check(unloaded.tris <= body_only.tris + 1, "%s: cargo_visible(false) leaves the load visible" % label)
	rig.cargo_visible(true)
	rig.free()

func _body_only(rig: TruckView) -> Dictionary:
	rig.cargo_visible(false)
	var result := _stats(rig.trailer)
	rig.cargo_visible(true)
	return result

## La cabina tiene pivote propio (rígido, procedural y GLB) y gira con la carga al frenar.
func _check_cabs() -> void:
	var vehicles: Array = JSON.parse_string(FileAccess.get_file_as_string("res://games/french-truck/catalog/vehicles.json")).vehicles
	var picks := {}
	for spec: Dictionary in vehicles:
		var key := "glb" if spec.has("model") else String(spec.kind)
		if not picks.has(key):
			picks[key] = spec
	for key in ["rigid", "glb"]:
		var spec: Dictionary = picks[key]
		var articulated := String(spec.kind) == "articulated"
		var rig := TruckView.new()
		root.add_child(rig)
		rig.build(articulated, "box", spec, articulated and String(spec.style) == "sleeper", {})
		_check(rig.cab_pivot != null, "%s: la cabina tiene pivote propio" % key)
		if rig.cab_pivot != null:
			for i in 120:
				rig.suspension(func(_p: Vector3) -> float: return 0.0, 1.0 / 60.0, 0.0, Vector2(-4.0, 0.0))
			_check(absf(rig.cab_pivot.rotation.x) > 0.002, "%s: la cabina cabecea al frenar (%.4f rad)" % [key, rig.cab_pivot.rotation.x])
		rig.free()
