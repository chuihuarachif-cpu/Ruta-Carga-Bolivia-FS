extends MultiMeshInstance3D
## Peatones de veredas y plazas: un MultiMesh por sector (una llamada de dibujo),
## figura humana horneada una sola vez y animada en el vertex shader (people.gdshader).

const SHADER = preload("res://games/french-truck/world/people.gdshader")
const ZONE_ONE := 0.0
const ZONE_SKIN := 0.25
const ZONE_TWO := 0.5
const FIXED := 1.0
const MAN := 1.0
const WOMAN := 2.0

static var figure: ArrayMesh
static var material: ShaderMaterial

## paths: [{"from": Vector3, "to": Vector3}]; from == to deja al peatón de pie.
func build(paths: Array[Dictionary], seed_value: int) -> void:
	name = "VidaPeatonal"
	_prepare()
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.use_custom_data = true
	mesh.mesh = figure
	mesh.instance_count = paths.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	# The visibility range is measured from the node origin, so the node sits at the centre of its
	# pedestrians (not at the city origin, which can be far away and would cull them all).
	var origin := Vector3.ZERO
	for path in paths:
		origin += (Vector3(path.from) + Vector3(path.to)) * 0.5
	origin /= float(paths.size())
	position = origin
	var bounds := AABB()
	for i in paths.size():
		var first: Vector3 = Vector3(paths[i].from) - origin
		var last: Vector3 = Vector3(paths[i].to) - origin
		var span := first.distance_to(last)
		var direction := last - first
		var basis := Basis.looking_at(direction.normalized()) if span > 0.1 \
			else Basis(Vector3.UP, rng.randf_range(0.0, TAU))
		var size := rng.randf_range(0.9, 1.07)
		mesh.set_instance_transform(i, Transform3D(basis.scaled_local(Vector3.ONE * size), first))
		var rate := rng.randf_range(0.8, 1.1) * 0.36 / maxf(span, 1.0) if span > 0.1 else 0.0
		mesh.set_instance_custom_data(i, Color(rng.randf_range(0.0, 1.0), rate, span, rng.randf_range(0.01, 0.99)))
		var box := AABB(first.min(last), (first - last).abs()).grow(1.4)
		box.size.y += 1.8
		bounds = box if i == 0 else bounds.merge(box)
	mesh.custom_aabb = bounds
	multimesh = mesh
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visibility_range_end = 118.0

static func _prepare() -> void:
	if figure != null:
		return
	material = ShaderMaterial.new()
	material.shader = SHADER
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cube := BoxMesh.new().get_mesh_arrays()
	# Tronco y cabeza.
	_box(st, cube, Vector3(0, 1.13, 0), Vector3(0.38, 0.56, 0.22), ZONE_ONE)
	_box(st, cube, Vector3(0, 1.57, 0), Vector3(0.21, 0.23, 0.2), ZONE_SKIN)
	# Piernas con botas y brazos con manos (giran sobre la cadera y el hombro).
	for side: float in [-1.0, 1.0]:
		var leg := 1.0 if side < 0.0 else 2.0
		_box(st, cube, Vector3(side * 0.1, 0.44, 0), Vector3(0.15, 0.78, 0.17), FIXED, Color("4d5557"), leg, 0.85)
		_box(st, cube, Vector3(side * 0.1, 0.05, -0.04), Vector3(0.17, 0.1, 0.27), FIXED, Color("2e2d2b"), leg, 0.85)
		var arm := 3.0 if side < 0.0 else 4.0
		_box(st, cube, Vector3(side * 0.255, 1.12, 0), Vector3(0.1, 0.5, 0.12), ZONE_ONE, Color.WHITE, arm, 1.38)
		_box(st, cube, Vector3(side * 0.255, 0.84, 0), Vector3(0.09, 0.1, 0.1), ZONE_SKIN, Color.WHITE, arm, 1.38)
	# Hombre: sombrero de ala corta y mochila.
	_box(st, cube, Vector3(0, 1.72, 0), Vector3(0.34, 0.035, 0.32), ZONE_TWO, Color.WHITE, 0.0, 0.0, MAN)
	_box(st, cube, Vector3(0, 1.77, 0), Vector3(0.22, 0.1, 0.2), ZONE_TWO, Color.WHITE, 0.0, 0.0, MAN)
	_box(st, cube, Vector3(0, 1.1, 0.2), Vector3(0.3, 0.36, 0.14), ZONE_TWO, Color.WHITE, 0.0, 0.0, MAN)
	# Mujer: pollera en dos volúmenes, sombrero bombín, trenzas y aguayo en la espalda.
	_box(st, cube, Vector3(0, 0.88, 0), Vector3(0.44, 0.26, 0.3), ZONE_TWO, Color.WHITE, 0.0, 0.0, WOMAN)
	_box(st, cube, Vector3(0, 0.6, 0), Vector3(0.56, 0.32, 0.4), ZONE_TWO, Color.WHITE, 0.0, 0.0, WOMAN)
	_box(st, cube, Vector3(0, 0.44, 0), Vector3(0.58, 0.045, 0.42), FIXED, Color("e3d8b8"), 0.0, 0.0, WOMAN)
	_box(st, cube, Vector3(0, 1.73, 0), Vector3(0.2, 0.13, 0.19), FIXED, Color("1f1d1c"), 0.0, 0.0, WOMAN)
	_box(st, cube, Vector3(0, 1.665, 0), Vector3(0.26, 0.03, 0.24), FIXED, Color("1f1d1c"), 0.0, 0.0, WOMAN)
	for side: float in [-1.0, 1.0]:
		_box(st, cube, Vector3(side * 0.07, 1.25, 0.14), Vector3(0.04, 0.6, 0.05), FIXED, Color("17110f"), 0.0, 0.0, WOMAN)
	_box(st, cube, Vector3(0, 1.2, 0.2), Vector3(0.4, 0.34, 0.2), ZONE_TWO, Color.WHITE, 0.0, 0.0, WOMAN)
	_box(st, cube, Vector3(0, 1.2, 0.305), Vector3(0.4, 0.07, 0.015), FIXED, Color("e7b53a"), 0.0, 0.0, WOMAN)
	st.index()
	figure = st.commit()

static func _box(st: SurfaceTool, cube: Array, center: Vector3, size: Vector3, zone: float,
		color := Color.WHITE, limb := 0.0, pivot := 0.0, garment := 0.0) -> void:
	var vertices: PackedVector3Array = cube[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = cube[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = cube[Mesh.ARRAY_INDEX]
	for i in indices:
		st.set_color(Color(color.r, color.g, color.b, zone))
		st.set_uv(Vector2(limb, 0.0))
		st.set_uv2(Vector2(pivot, garment))
		st.set_normal(normals[i])
		st.add_vertex(center + vertices[i] * size)
