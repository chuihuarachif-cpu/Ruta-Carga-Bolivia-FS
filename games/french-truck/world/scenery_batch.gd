extends RefCounted

const HouseLots = preload("res://games/french-truck/world/house_lots.gd")
const FACADE = preload("res://games/french-truck/world/facade.gdshader")
## Acabados que se codifican en el alfa del color de instancia (ver facade.gdshader).
const PLAIN := 1.0
const PLASTER := 0.93
const BRICK := 0.85
const TILE := 0.70
const TIN := 0.55
const GLOW := 0.40
const APARTMENT := 0.34
const GLASS := 0.25
const RIBBON := 0.16
const OFFICE := 0.08
const MAX_SIGNS := 6

static var meshes: Dictionary = {}
static var shared_material: ShaderMaterial

var groups: Dictionary = {}
var signs: Array[Dictionary] = []
## Casas modelo (GLB) por estilo: un MultiMesh por estilo, de cerca; de lejos las cubre la versión de cajas ("far").
var houses: Dictionary = {}
const HOUSE_RANGE := 200.0
const HOUSE_MARGIN := 14.0

## Color con el acabado indicado.
static func finish(tone: Color, kind: float) -> Color:
	return Color(tone.r, tone.g, tone.b, kind)

## Cuña de un agua (cubierta de calamina o techo de tienda). `run` va en el eje local z
## de `basis`, la altura crece hacia atrás cuando `high_back` es verdadero.
func shed(center: Vector3, basis: Basis, width: float, run: float, rise: float, tone: Color,
		high_back := true, detail := false) -> void:
	var ax := basis.z if high_back else -basis.z
	var az := -basis.x if high_back else basis.x
	var wedge := Basis(ax * run, basis.y * rise, az * width)
	add("wedge", Transform3D(wedge, center), tone, detail)

## Letrero con texto; se limita por lote y solo se dibuja de cerca.
func sign(text: String, at: Vector3, basis: Basis, height: float, tone := Color("fff1ce")) -> void:
	if signs.size() < MAX_SIGNS:
		signs.append({"text": text, "at": at, "basis": basis, "height": height, "tone": tone})

## Casa de modelo GLB (ver house_lots.gd) con un tinte multiplicado sobre sus colores.
func house(style: int, pose: Transform3D, tint: Color) -> void:
	if not houses.has(style):
		houses[style] = {"poses": [], "colors": []}
	houses[style].poses.append(pose)
	houses[style].colors.append(tint)

## `far`: solo se dibuja más allá del alcance de las casas modelo (sustituto barato de lejos).
func add(shape: String, pose: Transform3D, tone: Color, detail := false, far := false) -> void:
	var key := shape + (":far" if far else ":detail" if detail else "")
	if not groups.has(key):
		groups[key] = {"poses": [], "colors": []}
	groups[key].poses.append(pose)
	groups[key].colors.append(tone)

func box(center: Vector3, size: Vector3, tone: Color, basis := Basis.IDENTITY, detail := false) -> void:
	add("box", Transform3D(basis.scaled_local(size), center), tone, detail)

func emit(parent: Node3D, prefix: String, shadows: bool, detail_range := 162.0, far_range := 520.0, near_range := 0.0) -> void:
	for key: String in groups:
		var group: Dictionary = groups[key]
		var count: int = group.poses.size()
		var mesh := MultiMesh.new()
		mesh.transform_format = MultiMesh.TRANSFORM_3D
		mesh.use_colors = true
		mesh.mesh = _shape(key.get_slice(":", 0))
		mesh.instance_count = count
		# Un solo buffer por lote: 12 floats de transformación (filas) y 4 de color por instancia.
		var floats := PackedFloat32Array()
		floats.resize(count * 16)
		for i in count:
			var pose: Transform3D = group.poses[i]
			var basis := pose.basis
			var origin := pose.origin
			var color: Color = group.colors[i]
			var at := i * 16
			floats[at] = basis.x.x
			floats[at + 1] = basis.y.x
			floats[at + 2] = basis.z.x
			floats[at + 3] = origin.x
			floats[at + 4] = basis.x.y
			floats[at + 5] = basis.y.y
			floats[at + 6] = basis.z.y
			floats[at + 7] = origin.y
			floats[at + 8] = basis.x.z
			floats[at + 9] = basis.y.z
			floats[at + 10] = basis.z.z
			floats[at + 11] = origin.z
			floats[at + 12] = color.r
			floats[at + 13] = color.g
			floats[at + 14] = color.b
			floats[at + 15] = color.a
		mesh.buffer = floats
		var part := MultiMeshInstance3D.new()
		part.name = prefix + key.replace(":", "_")
		part.multimesh = mesh
		part.visibility_range_begin = near_range
		var detail := key.ends_with(":detail")
		if key.ends_with(":far"):
			part.visibility_range_begin = HOUSE_RANGE - HOUSE_MARGIN
			part.visibility_range_begin_margin = HOUSE_MARGIN
		if detail:
			part.visibility_range_end = detail_range
		else:
			# Sin tope el pueblo entero se dibujaba desde kilómetros; la niebla ya lo oculta.
			part.visibility_range_end = far_range
			part.visibility_range_end_margin = 24.0
		if detail or not shadows:
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if key.begins_with("tree_"):
			var cutoff := minf(150.0, far_range)
			part.visibility_range_end = cutoff
			part.visibility_range_end_margin = 0.0
			if far_range > cutoff:
				var far_mesh := MultiMesh.new()
				far_mesh.transform_format = MultiMesh.TRANSFORM_3D
				far_mesh.use_colors = true
				far_mesh.mesh = preload("res://games/french-truck/world/plant_meshes.gd").baked(key.get_slice(":", 0).trim_prefix("tree_"), 1)
				far_mesh.instance_count = count
				far_mesh.buffer = floats
				var distant := MultiMeshInstance3D.new()
				distant.name = part.name + "_lejano"
				distant.multimesh = far_mesh
				distant.visibility_range_begin = cutoff
				distant.visibility_range_end = far_range
				distant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				parent.add_child(distant)
		parent.add_child(part)
	for style: int in houses:
		var group: Dictionary = houses[style]
		var data := HouseLots.model(style)
		if data.is_empty():
			continue
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_colors = true
		multi.mesh = data.mesh
		var total: int = group.poses.size()
		multi.instance_count = total
		var floats := PackedFloat32Array()
		floats.resize(total * 16)
		for i in total:
			var pose: Transform3D = group.poses[i]
			var tint: Color = group.colors[i]
			var at := i * 16
			floats[at] = pose.basis.x.x
			floats[at + 1] = pose.basis.y.x
			floats[at + 2] = pose.basis.z.x
			floats[at + 3] = pose.origin.x
			floats[at + 4] = pose.basis.x.y
			floats[at + 5] = pose.basis.y.y
			floats[at + 6] = pose.basis.z.y
			floats[at + 7] = pose.origin.y
			floats[at + 8] = pose.basis.x.z
			floats[at + 9] = pose.basis.y.z
			floats[at + 10] = pose.basis.z.z
			floats[at + 11] = pose.origin.z
			floats[at + 12] = tint.r
			floats[at + 13] = tint.g
			floats[at + 14] = tint.b
			floats[at + 15] = tint.a
		multi.buffer = floats
		var holder := MultiMeshInstance3D.new()
		holder.name = prefix + "Casas%02d" % style
		holder.multimesh = multi
		holder.visibility_range_end = minf(HOUSE_RANGE, far_range)
		holder.visibility_range_end_margin = HOUSE_MARGIN
		holder.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(holder)
	houses.clear()
	for entry in signs:
		var label := Label3D.new()
		label.name = "Letrero"
		label.text = entry.text
		label.font_size = 36
		label.outline_size = 3
		label.modulate = entry.tone
		label.outline_modulate = Color("2d2924")
		label.pixel_size = float(entry.height) / 36.0
		label.transform = Transform3D(entry.basis.rotated(Vector3.UP, PI), entry.at)
		label.double_sided = false
		label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		label.visibility_range_end = 58.0
		parent.add_child(label)
	signs.clear()
	groups.clear()

## Cerro: cono de 20 gajos y 6 anillos con perfil cóncavo y crestas, de radio 0,5 y altura 1 (se escala por instancia).
static func _mound() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments := 20
	var rings := 6
	var grid: Array[Array] = []
	for ring in rings + 1:
		var row: Array[Vector3] = []
		var f := float(ring) / rings
		for k in segments:
			var angle := TAU * float(k) / segments
			var ridge := 1.0 + 0.16 * sin(angle * 3.0 + 0.7) + 0.09 * sin(angle * 7.0 + 2.1) + 0.05 * sin(angle * 11.0)
			var radius := 0.5 * (1.0 - pow(f, 0.85)) * ridge
			var height := (1.0 - pow(1.0 - f, 1.9)) * (1.0 + 0.05 * sin(angle * 5.0 + f * 4.0))
			row.append(Vector3(cos(angle) * radius, height, sin(angle) * radius))
		grid.append(row)
	for ring in rings:
		for k in segments:
			var k2 := (k + 1) % segments
			var a: Vector3 = grid[ring][k]
			var b: Vector3 = grid[ring][k2]
			var c: Vector3 = grid[ring + 1][k]
			var d: Vector3 = grid[ring + 1][k2]
			for v: Vector3 in [a, c, b, b, c, d]:
				tool.add_vertex(v)
	tool.generate_normals()
	return tool.commit()

static func _shape(id: String) -> Mesh:
	if meshes.has(id):
		return meshes[id]
	if id.begins_with("tree_"):
		return preload("res://games/french-truck/world/plant_meshes.gd").baked(id.trim_prefix("tree_"), 0)
	var mesh: Mesh
	match id:
		"mound":
			mesh = _mound()
		"gable":
			mesh = PrismMesh.new()
		"wedge":
			var prism := PrismMesh.new()
			prism.left_to_right = 1.0
			mesh = prism
		"round":
			var sphere := SphereMesh.new()
			sphere.radial_segments = 7
			sphere.rings = 4
			mesh = sphere
		"cylinder", "cone":
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = 0.0 if id == "cone" else 0.5
			cylinder.height = 1.0
			cylinder.radial_segments = 8
			cylinder.rings = 0
			mesh = cylinder
		_:
			mesh = BoxMesh.new()
	if shared_material == null:
		shared_material = ShaderMaterial.new()
		shared_material.shader = FACADE
	if mesh is PrimitiveMesh:
		(mesh as PrimitiveMesh).material = shared_material
	else:
		mesh.surface_set_material(0, shared_material)
	meshes[id] = mesh
	return mesh
