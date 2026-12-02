extends RefCounted
## Tractoras de ambientación. Cada plaza comparte la malla importada y conserva su propio LOD.

enum Model { AMERICAN, EUROPEAN }

const SCENES := [
	preload("res://games/french-truck/vehicles/american/americano_01_frontera.glb"),
	preload("res://games/french-truck/vehicles/european/europeo_boreal.glb"),
]
const SCALES := [0.90, 0.92]
const AXLES := [[-4.8, -0.66, 0.65], [-3.75, 0.45]]
const RANGE := 250.0

static var _models: Dictionary = {}
static var _wheel_mesh: CylinderMesh
static var _shadow_mesh: PlaneMesh
var _shadows: Array[Transform3D] = []

func place(parent: Node3D, model: Model, at: Vector3, yaw: float, paint: Color) -> void:
	var asset := _asset(model)
	var truck := Node3D.new()
	truck.name = "TractoraEstacionada"
	var bounds: AABB = asset.bounds
	var center := bounds.get_center()
	var scale_factor: float = SCALES[model]
	truck.transform = Transform3D(Basis(Vector3.UP, yaw).scaled_local(Vector3.ONE * scale_factor), at)
	var offset := Vector3(0.0, 0.0, -center.z)
	for mesh in asset.meshes:
		var instance := _add_mesh(truck, mesh, offset)
		for i in instance.mesh.get_surface_count():
			var source := instance.mesh.surface_get_material(i) as StandardMaterial3D
			if source != null and source.resource_name == "Paint":
				var colors: Dictionary = asset.paints
				var key := [source, paint]
				if not colors.has(key):
					var material := source.duplicate() as StandardMaterial3D
					material.albedo_color = Color(paint, 1.0)
					colors[key] = material
				instance.set_surface_override_material(i, colors[key])
	for axle in AXLES[model]:
		for side in [-1.0, 1.0]:
			var wheel := _add_mesh(truck, _wheel_mesh, offset + Vector3(side * 1.06, 0.52, axle))
			wheel.rotation.z = PI / 2.0
	parent.add_child(truck)
	var footprint := bounds.size * scale_factor
	var shadow_basis := Basis(Vector3.UP, yaw).scaled_local(Vector3(footprint.x * 1.23, 1.0, footprint.z * 1.13))
	_shadows.append(Transform3D(shadow_basis, at + Vector3.UP * 0.009))

static func _add_mesh(parent: Node3D, mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = at
	instance.visibility_range_end = RANGE
	instance.lod_bias = 0.65
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance

func emit_shadows(parent: Node3D) -> void:
	if _shadows.is_empty():
		return
	if _shadow_mesh == null:
		var material := ShaderMaterial.new()
		material.shader = preload("res://games/french-truck/world/contact_shadow.gdshader")
		material.set_shader_parameter("opacity", 0.52)
		_shadow_mesh = PlaneMesh.new()
		_shadow_mesh.size = Vector2.ONE
		_shadow_mesh.material = material
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = _shadow_mesh
	multi.instance_count = _shadows.size()
	for i in _shadows.size():
		multi.set_instance_transform(i, _shadows[i])
	var patch := MultiMeshInstance3D.new()
	patch.name = "SombrasDeTractoras"
	patch.multimesh = multi
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	patch.visibility_range_end = 80.0
	parent.add_child(patch)

static func _asset(model: Model) -> Dictionary:
	if _wheel_mesh == null:
		_wheel_mesh = CylinderMesh.new()
		_wheel_mesh.top_radius = 0.52
		_wheel_mesh.bottom_radius = 0.52
		_wheel_mesh.height = 0.32
		_wheel_mesh.radial_segments = 12
		_wheel_mesh.rings = 1
		var rubber := StandardMaterial3D.new()
		rubber.albedo_color = Color("232424")
		rubber.roughness = 0.92
		_wheel_mesh.material = rubber
	if not _models.has(model):
		var scene: Node3D = SCENES[model].instantiate()
		var body := scene.get_node("Carroceria") as MeshInstance3D
		var cab_name := "CabinaDormitorio" if model == Model.AMERICAN else "CabinaCorta"
		var cab := scene.get_node(cab_name) as MeshInstance3D
		var bounds := body.get_aabb().merge(cab.get_aabb())
		_models[model] = {"meshes": [body.mesh, cab.mesh], "bounds": bounds, "paints": {}}
		scene.free()
	return _models[model]
