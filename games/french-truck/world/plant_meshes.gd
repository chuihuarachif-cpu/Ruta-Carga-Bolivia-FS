extends RefCounted
## Mallas de plantas con LOD para el paisaje de la ruta.
## Cada especie se hornea una sola vez en un ArrayMesh con color de vertice y se
## comparte entre sectores. Las instancias varian por escala, giro y color.
## Todas miden alrededor de 1 m de alto: se escalan con la altura real.

const LEAF_TEXTURE = preload("res://games/french-truck/world/assets/leaf_cluster.png")
const WIND_SHADER = preload("res://games/french-truck/world/plant_wind.gdshader")
## Balanceo por especie: x = copa (fraccion de la altura), y = aleteo de las hojas.
const WIND := {
	"latifoliado": Vector2(0.020, 0.012), "conifera": Vector2(0.011, 0.005), "eucalipto": Vector2(0.030, 0.015),
	"palmera": Vector2(0.035, 0.022), "arbusto": Vector2(0.030, 0.020), "tola": Vector2(0.028, 0.014),
	"mata": Vector2(0.12, 0.06), "paja": Vector2(0.14, 0.06), "helecho": Vector2(0.08, 0.04),
	"junco": Vector2(0.10, 0.05), "platano": Vector2(0.05, 0.04),
}

const CARPET_TEXTURES := [
	preload("res://games/french-truck/world/assets/grass_card.png"),
	preload("res://games/french-truck/world/assets/flower_card.png"),
	preload("res://games/french-truck/world/assets/ichu_card.png"),
]
const CARPET_GRASS := 0
const CARPET_FLOWERS := 1
const CARPET_ICHU := 2
const CARPET_SHADER = preload("res://games/french-truck/world/grass_carpet.gdshader")

static var _carpet_meshes: Dictionary = {}
static var _carpet_materials: Dictionary = {}
static var _baked: Dictionary = {}
static var _plant_material: StandardMaterial3D
static var _wind_materials: Dictionary = {}
static var wind_enabled := true

## Material de las plantas con viento (un ShaderMaterial por especie) o, sin especie con viento,
## el material plano de siempre.
static func material(kind := "") -> Material:
	if WIND.has(kind):
		if not _wind_materials.has(kind):
			var wind := ShaderMaterial.new()
			wind.shader = WIND_SHADER
			wind.set_shader_parameter("leaf_texture", LEAF_TEXTURE)
			wind.set_shader_parameter("sway", WIND[kind].x)
			wind.set_shader_parameter("flutter", WIND[kind].y)
			wind.set_shader_parameter("strength", 1.0 if wind_enabled else 0.0)
			_wind_materials[kind] = wind
		return _wind_materials[kind]
	if _plant_material == null:
		_plant_material = StandardMaterial3D.new()
		_plant_material.vertex_color_use_as_albedo = true
		_plant_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_plant_material.roughness = 0.92
		_plant_material.metallic_specular = 0.0
	return _plant_material

## Material compartido por tipo de alfombra (0 cesped, 1 macolla con flores, 2 ichu).
static func carpet_material(kind := 0) -> ShaderMaterial:
	if not _carpet_materials.has(kind):
		var material := ShaderMaterial.new()
		material.shader = CARPET_SHADER
		material.set_shader_parameter("blades", CARPET_TEXTURES[kind])
		material.set_shader_parameter("mode", kind)
		material.set_shader_parameter("strength", 1.0 if wind_enabled else 0.0)
		_carpet_materials[kind] = material
	return _carpet_materials[kind]

## Mata de 1 m de ancho: cesped y flores usan tres tarjetas verticales cruzadas y tres inclinadas hacia
## fuera (volumen visto desde arriba); el ichu, cuatro tarjetas verticales. Se escala por instancia y
## se hornea una sola vez por tipo.
static func carpet_patch(kind := 0) -> ArrayMesh:
	if _carpet_meshes.has(kind):
		return _carpet_meshes[kind]
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var cards := 4 if kind == CARPET_ICHU else 6
	for k in cards:
		var angle := PI * float(k % 3) / 3.0 + (0.5 if k >= 3 else 0.0) + 0.2 * k
		var lean := 0.0 if k < 3 else 0.32
		if kind == CARPET_ICHU:
			angle = PI * float(k) / 4.0 + 0.3
			lean = 0.0
		var side := Vector3(cos(angle), 0.0, sin(angle)) * 0.5
		var out := Vector3(-sin(angle), 0.0, cos(angle))
		var base := out * (0.0 if k < 3 or kind == CARPET_ICHU else 0.2)
		var height := 0.5 if k < 3 else 0.42
		var u0 := 0.0 if k % 2 == 0 else 0.5
		var pts := [base - side, base + side, base + side + out * lean + Vector3.UP * height, base - side + out * lean + Vector3.UP * height]
		var puv := [Vector2(u0, 1.0), Vector2(u0 + 0.5, 1.0), Vector2(u0 + 0.5, 0.0), Vector2(u0, 0.0)]
		for idx in [0, 1, 2, 0, 2, 3]:
			vertices.append(pts[idx])
			normals.append(Vector3.UP)
			colors.append(Color.WHITE)
			uvs.append(puv[idx])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, carpet_material(kind))
	_carpet_meshes[kind] = mesh
	return mesh

## El modo fluido apaga el viento (los materiales ya creados se actualizan).
static func set_wind(on: bool) -> void:
	wind_enabled = on
	for material: ShaderMaterial in _carpet_materials.values():
		material.set_shader_parameter("strength", 1.0 if on else 0.0)
	for wind: ShaderMaterial in _wind_materials.values():
		wind.set_shader_parameter("strength", 1.0 if on else 0.0)

static func baked(kind: String, lod: int) -> ArrayMesh:
	var key := "%s:%d" % [kind, lod]
	if _baked.has(key):
		return _baked[key]
	var b := MeshBuilder.new(posmod(key.hash(), 9973))
	match kind:
		"latifoliado": _broadleaf(b, lod)
		"conifera": _conifer(b, lod)
		"eucalipto": _eucalyptus(b, lod)
		"palmera": _palm(b, lod)
		"arbusto": _shrub(b)
		"tola": _tola(b)
		"farol": _lamp(b)
		"termitero": _termite(b)
		"mata": _tuft(b)
		"paja": _paja(b)
		"helecho": _fern(b)
		"junco": _junco(b)
		"platano": _platano(b)
		"roca": _boulder(b)
		"pico": _peak(b)
		_: _post(b)
	var mesh := b.commit(material(kind))
	_baked[key] = mesh
	return mesh

static func _c(hex: String) -> Color:
	return Color(hex).srgb_to_linear()

# Copas de tarjetas de hojas: discos de follaje repartidos en un elipsoide, orientados hacia fuera, con
# normales radiales (sombreado suave de bola esponjosa), interior oscuro y borde superior claro.
static func _crown(b: MeshBuilder, center: Vector3, size: Vector3, lod: int, dark: Color, light: Color, conifer := false) -> void:
	if lod > 0:
		_crown_far(b, center, size, dark, light, conifer)
		return
	var count := 30 if not conifer else 26
	var golden := PI * (3.0 - sqrt(5.0))
	for i in count:
		var t := (float(i) + 0.5) / float(count)
		var radial: Vector3
		var reach: float
		if conifer:
			# Pisos colgantes: el radio baja hacia la punta.
			var level := float(i % 9) / 8.0
			var ring := TAU * float(i) * 0.382 + level * 2.0
			var spread := (1.0 - level * 0.82)
			radial = Vector3(sin(ring) * spread, -0.18 + level * 1.15, cos(ring) * spread).normalized()
			reach = 0.62 + 0.30 * spread
			var tip := center + Vector3(0.0, (level - 0.5) * size.y * 0.95, 0.0)
			_leaf_disc(b, tip + Vector3(radial.x, 0.0, radial.z) * size.x * 0.34 * spread * reach, size, Vector3(radial.x, 0.55, radial.z).normalized(),
				Vector3(radial.x, 0.4, radial.z).normalized(), 0.92 - level * 0.22 + 0.0, level, dark, light, 0.58 - 0.2 * level + 0.06 * sin(float(i)))
			continue
		var y := 1.0 - 2.0 * t
		var r := sqrt(maxf(0.0, 1.0 - y * y))
		var phi := golden * float(i)
		radial = Vector3(cos(phi) * r, y * 0.95 + 0.05, sin(phi) * r)
		reach = 0.46 + 0.50 * fmod(float(i) * 0.6180339, 1.0)
		var point := center + radial * size * 0.5 * Vector3(1.0, 0.92, 1.0) * reach
		_leaf_disc(b, point, size, radial, radial, reach, clampf(radial.y * 0.5 + 0.5, 0.0, 1.0), dark, light, 0.64 + 0.12 * sin(float(i) * 1.7))
	# Cuerpo interior: unas tarjetas verticales rellenan huecos y dan masa oscura bajo la copa.
	for k in 4:
		var angle := TAU * float(k) / 4.0 + 0.4
		b.card(center + Vector3(0.0, -0.05 * size.y, 0.0), Vector2(size.x * 0.78, size.y * 0.62), angle, dark.lerp(light, 0.1))

static func _leaf_disc(b: MeshBuilder, point: Vector3, size: Vector3, facing: Vector3, shading: Vector3, reach: float, height_t: float, dark: Color, light: Color, scale_x: float) -> void:
	var rim := clampf(reach * 1.1, 0.0, 1.0)
	var tone := dark.lerp(light, clampf(height_t * 0.75 * rim + 0.08, 0.0, 1.0)) * (0.62 + 0.46 * rim)
	tone.a = 1.0
	var card_size := Vector2(size.x * scale_x, size.x * scale_x * 0.92)
	b.disc(point, card_size, facing, shading, tone)

static func _crown_far(b: MeshBuilder, center: Vector3, size: Vector3, dark: Color, light: Color, conifer: bool) -> void:
	for i in 4:
		var angle := TAU * float(i) / 4.0 * 1.0 + 0.4
		var y := (float(i) / 3.0 - 0.5) * size.y * 0.55
		var scale := 1.05 - (0.0 if not conifer else 0.5 * float(i) / 3.0)
		b.card(center + Vector3(sin(angle), 0.0, cos(angle)) * 0.12 * size.x + Vector3.UP * y,
			Vector2(size.x * scale, size.y * 0.80), angle, dark.lerp(light, 0.25 + 0.2 * float(i) / 3.0))

static func _broadleaf(b: MeshBuilder, lod: int) -> void:
	var bark := _c("6b5238")
	b.trunk(Vector3.ZERO, Vector3(0, 0.76, 0), 0.065, 0.025, 5, bark, bark)
	for i in 4 if lod == 0 else 2:
		var angle := TAU * i / 4.0
		b.trunk(Vector3(0, 0.43, 0), Vector3(sin(angle) * 0.25, 0.72, cos(angle) * 0.25), 0.027, 0.008, 3, bark, bark)
	_crown(b, Vector3(0, 0.72, 0), Vector3(0.75, 0.57, 0.75), lod, _c("3b7531"), _c("91b858"))

static func _conifer(b: MeshBuilder, lod: int) -> void:
	var bark := _c("5a4430")
	b.trunk(Vector3.ZERO, Vector3(0, 0.92, 0), 0.05, 0.015, 4, bark, bark)
	_crown(b, Vector3(0, 0.55, 0), Vector3(0.65, 0.85, 0.65), lod, _c("255837"), _c("5b9550"), true)

static func _eucalyptus(b: MeshBuilder, lod: int) -> void:
	var bark := _c("b3a587")
	b.trunk(Vector3.ZERO, Vector3(0.05, 0.87, 0), 0.055, 0.02, 5, bark, bark.darkened(0.12))
	for i in 3 if lod == 0 else 1:
		var angle := TAU * i / 3.0
		b.trunk(Vector3(0.02, 0.56, 0), Vector3(sin(angle) * 0.15, 0.82, cos(angle) * 0.15), 0.022, 0.006, 3, bark, bark)
	_crown(b, Vector3(0.05, 0.80, 0), Vector3(0.43, 0.49, 0.43), lod, _c("537d4a"), _c("a3bd78"))

static func _palm(b: MeshBuilder, lod: int) -> void:
	var bark := _c("8a7456")
	var dark := _c("2c7a2e")
	var light := _c("6aa83a")
	var top := Vector3(0.05, 0.78, 0.0)
	b.trunk(Vector3.ZERO, top, 0.045, 0.03, 5 if lod == 0 else 3, bark, bark.darkened(0.1))
	var fronds := 9 if lod == 0 else 5
	for i in fronds:
		var angle := TAU * float(i) / fronds + 0.3
		b.frond(top, Vector3(sin(angle), 0.0, cos(angle)), 0.5, 0.11, 3 if lod == 0 else 1, dark, light)

## Tola: a low, dense, grey-green highland shrub.
static func _tola(b: MeshBuilder) -> void:
	var dark := _c("5f7a4c")
	var light := _c("9bb27a")
	b.blob(Vector3(0.0, 0.30, 0.0), Vector3(0.42, 0.30, 0.38), 1, dark, light, 0.18)
	b.blob(Vector3(0.22, 0.18, 0.08), Vector3(0.20, 0.16, 0.20), 0, dark, light, 0.14)

## Street light: a grey pole about one metre tall (scaled to height at placement) with a lamp arm at its top.
static func _lamp(b: MeshBuilder) -> void:
	var steel := _c("8d9396")
	b.trunk(Vector3.ZERO, Vector3(0.0, 1.0, 0.0), 0.035, 0.025, 4, steel, steel)
	b.blob(Vector3(0.14, 1.0, 0.0), Vector3(0.16, 0.05, 0.08), 0, steel, steel.lightened(0.2), 0.0)

## Termite mound: a brown cone.
static func _termite(b: MeshBuilder) -> void:
	var dark := _c("5e4128")
	var light := _c("9b6d42")
	b.cone(Vector3(0.0, 0.0, 0.0), 0.5, 1.0, 7, dark, light)

static func _shrub(b: MeshBuilder) -> void:
	var dark := _c("3c6a2a")
	var light := _c("7fa646")
	b.blob(Vector3(0.0, 0.22, 0.0), Vector3(0.50, 0.28, 0.45), 1, dark, light, 0.2)
	b.blob(Vector3(0.28, 0.16, 0.12), Vector3(0.28, 0.18, 0.26), 0, dark, light, 0.18)
	b.blob(Vector3(-0.26, 0.16, -0.10), Vector3(0.26, 0.17, 0.25), 0, dark, light, 0.18)

## Paja brava: a taller tuft of stiff blades.
static func _paja(b: MeshBuilder) -> void:
	var dark := _c("7a6a32")
	var light := _c("d8b85a")
	for i in 14:
		var angle := TAU * float(i) / 14.0 + b.rng.randf() * 0.3
		var lean := Vector3(sin(angle), 0.0, cos(angle)) * (0.05 + b.rng.randf() * 0.06)
		var base := Vector3(sin(angle + 1.1), 0.0, cos(angle + 1.1)) * 0.05
		b.blade(base, base + lean + Vector3.UP * (0.9 + b.rng.randf() * 0.5), 0.035, dark, light)

## Reed clump (junco): tall thin blades rising from one base.
static func _junco(b: MeshBuilder) -> void:
	var dark := _c("4d6a2a")
	var light := _c("a8b860")
	for i in 8:
		var angle := TAU * float(i) / 8.0
		var tip := Vector3(sin(angle) * 0.06, 1.1 + float(i % 3) * 0.1, cos(angle) * 0.06)
		b.blade(Vector3(sin(angle) * 0.03, 0.0, cos(angle) * 0.03), tip, 0.02, dark, light)

## Banana plant (platano): a few broad leaves arching from the crown.
static func _platano(b: MeshBuilder) -> void:
	var dark := _c("2f7a2a")
	var light := _c("7cc04a")
	for i in 5:
		var angle := TAU * float(i) / 5.0
		var tip := Vector3(sin(angle) * 0.6, 0.85, cos(angle) * 0.6)
		b.blade(Vector3(0.0, 0.1, 0.0), tip, 0.13, dark, light)

## Yungas fern: a rosette of arching fronds.
static func _fern(b: MeshBuilder) -> void:
	var dark := _c("2f6b2c")
	var light := _c("5fa84a")
	for i in 9:
		var angle := TAU * float(i) / 9.0
		var tip := Vector3(sin(angle) * 0.55, 0.35, cos(angle) * 0.55)
		b.blade(Vector3.ZERO, tip, 0.09, dark, light)

static func _tuft(b: MeshBuilder) -> void:
	var dark := _c("3f6a3a")
	var light := _c("a9bf62")
	for i in 24:
		var angle := TAU * float(i) / 24.0 + b.rng.randf() * 0.4
		var lean := Vector3(sin(angle), 0.0, cos(angle)) * (0.10 + b.rng.randf() * 0.10)
		var base := Vector3(sin(angle + 1.7), 0.0, cos(angle + 1.7)) * b.rng.randf_range(0.03, 0.34)
		b.blade(base, base + lean + Vector3.UP * (0.32 + b.rng.randf() * 0.30), 0.038, dark, light)

static func _boulder(b: MeshBuilder) -> void:
	var dark := _c("5d5750")
	var light := _c("9d9588")
	b.blob(Vector3(0.0, 0.26, 0.0), Vector3(0.62, 0.40, 0.52), 1, dark, light, 0.30)
	b.blob(Vector3(0.40, 0.14, 0.18), Vector3(0.32, 0.22, 0.30), 0, dark, light, 0.25)

## Pinaculo karstico de 1 m de ancho y alto centrado en el origen: selva en la base,
## roca clara arriba. Se escala a decenas de metros.
static func _peak(b: MeshBuilder) -> void:
	b.spire(9, 7, 0.16, _c("2f6a2c"), _c("4f8044"), _c("a09d8c"))

static func _post(b: MeshBuilder) -> void:
	var white := _c("e9e9e0")
	var band := _c("d7512f")
	b.box(Vector3(0.0, 0.34, 0.0), Vector3(0.05, 0.34, 0.035), white)
	b.box(Vector3(0.0, 0.62, 0.0), Vector3(0.052, 0.07, 0.038), band)

class MeshBuilder:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var leaves := PackedVector2Array()
	var leaf := 1.0
	var rng := RandomNumberGenerator.new()

	func _init(seed_value: int) -> void:
		rng.seed = seed_value

	func _tri(a: Vector3, na: Vector3, ca: Color, b: Vector3, nb: Vector3, cb: Color, c: Vector3, nc: Vector3, cc: Color) -> void:
		# Godot trata el sentido horario como cara frontal.
		var face := (b - a).cross(c - a)
		if face.dot(na + nb + nc) > 0.0:
			leaves.append_array([Vector2(leaf, 0.0), Vector2(leaf, 0.0), Vector2(leaf, 0.0)])
			vertices.append_array([a, c, b])
			normals.append_array([na, nc, nb])
			colors.append_array([ca, cc, cb])
		else:
			leaves.append_array([Vector2(leaf, 0.0), Vector2(leaf, 0.0), Vector2(leaf, 0.0)])
			vertices.append_array([a, b, c])
			normals.append_array([na, nb, nc])
			colors.append_array([ca, cb, cc])

	func card(center: Vector3, size: Vector2, angle: float, color: Color) -> void:
		var side := Vector3(cos(angle), 0.0, sin(angle)) * size.x * 0.5
		var up := Vector3.UP * size.y * 0.5
		var normal := Vector3(-sin(angle), 0.35, cos(angle)).normalized()
		var points := [center - side - up, center + side - up, center + side + up, center - side + up]
		for idx in [0, 2, 1, 0, 3, 2]:
			vertices.append(points[idx])
			normals.append(normal)
			colors.append(color)
			leaves.append([Vector2(2, 1), Vector2(3, 1), Vector2(3, 0), Vector2(2, 0)][idx])

	## Disco de follaje que mira hacia `facing`; el sombreado usa la normal `shading` (radial, esponjosa).
	func disc(center: Vector3, size: Vector2, facing: Vector3, shading: Vector3, color: Color) -> void:
		var n := facing.normalized()
		var right := n.cross(Vector3.UP)
		if right.length() < 0.2:
			right = Vector3.RIGHT
		right = right.normalized()
		# Giro propio de cada disco para romper la repeticion.
		var roll := rng.randf() * TAU
		var up := right.cross(n).normalized()
		var rolled_right := right * cos(roll) + up * sin(roll)
		var rolled_up := -right * sin(roll) + up * cos(roll)
		var side := rolled_right * size.x * 0.5
		var lift := rolled_up * size.y * 0.5
		var normal := shading.normalized()
		var points := [center - side - lift, center + side - lift, center + side + lift, center - side + lift]
		for idx in [0, 2, 1, 0, 3, 2]:
			vertices.append(points[idx])
			normals.append(normal)
			colors.append(color)
			leaves.append([Vector2(2, 1), Vector2(3, 1), Vector2(3, 0), Vector2(2, 0)][idx])

	func blob(center: Vector3, radii: Vector3, subdivisions: int, dark: Color, light: Color, jitter: float) -> void:
		var golden := (1.0 + sqrt(5.0)) * 0.5
		var base: Array[Vector3] = []
		for p in [Vector3(-1, golden, 0), Vector3(1, golden, 0), Vector3(-1, -golden, 0), Vector3(1, -golden, 0),
				Vector3(0, -1, golden), Vector3(0, 1, golden), Vector3(0, -1, -golden), Vector3(0, 1, -golden),
				Vector3(golden, 0, -1), Vector3(golden, 0, 1), Vector3(-golden, 0, -1), Vector3(-golden, 0, 1)]:
			base.append(p.normalized())
		var faces := [[0,11,5],[0,5,1],[0,1,7],[0,7,10],[0,10,11],[1,5,9],[5,11,4],[11,10,2],[10,7,6],[7,1,8],
			[3,9,4],[3,4,2],[3,2,6],[3,6,8],[3,8,9],[4,9,5],[2,4,11],[6,2,10],[8,6,7],[9,8,1]]
		var jitters := {}
		for face: Array in faces:
			var pieces: Array = [[base[face[0]], base[face[1]], base[face[2]]]]
			for level in subdivisions:
				var next: Array = []
				for piece: Array in pieces:
					var m01: Vector3 = (piece[0] + piece[1]).normalized()
					var m12: Vector3 = (piece[1] + piece[2]).normalized()
					var m20: Vector3 = (piece[2] + piece[0]).normalized()
					next.append_array([[piece[0], m01, m20], [m01, piece[1], m12], [m20, m12, piece[2]], [m01, m12, m20]])
				pieces = next
			for piece: Array in pieces:
				var v: Array[Vector3] = []
				var n: Array[Vector3] = []
				var c: Array[Color] = []
				for unit: Vector3 in piece:
					var id := Vector3i(roundi(unit.x * 1000.0), roundi(unit.y * 1000.0), roundi(unit.z * 1000.0))
					if not jitters.has(id):
						jitters[id] = 1.0 + (rng.randf() - 0.5) * 2.0 * jitter
					v.append(center + unit * radii * float(jitters[id]))
					n.append(unit)
					c.append(dark.lerp(light, clampf(unit.y * 0.5 + 0.55, 0.0, 1.0)))
				_tri(v[0], n[0], c[0], v[1], n[1], c[1], v[2], n[2], c[2])

	func cone(base: Vector3, radius: float, height: float, sides: int, dark: Color, light: Color) -> void:
		var tip := base + Vector3.UP * height
		var tilt := radius / maxf(height, 0.01)
		for i in sides:
			var a0 := TAU * float(i) / sides
			var a1 := TAU * float(i + 1) / sides
			var p0 := base + Vector3(sin(a0), 0.0, cos(a0)) * radius
			var p1 := base + Vector3(sin(a1), 0.0, cos(a1)) * radius
			var n0 := Vector3(sin(a0), tilt, cos(a0)).normalized()
			var n1 := Vector3(sin(a1), tilt, cos(a1)).normalized()
			var nt := ((n0 + n1) * 0.5).normalized()
			_tri(p0, n0, dark, p1, n1, dark, tip, nt, light)

	func trunk(from: Vector3, to: Vector3, r0: float, r1: float, sides: int, c0: Color, c1: Color) -> void:
		var previous_leaf := leaf
		leaf = 0.0
		var axis := (to - from).normalized()
		var side := axis.cross(Vector3.RIGHT if absf(axis.x) < 0.9 else Vector3.FORWARD).normalized()
		var depth := axis.cross(side).normalized()
		for i in sides:
			var a0 := TAU * float(i) / sides
			var a1 := TAU * float(i + 1) / sides
			var d0 := side * sin(a0) + depth * cos(a0)
			var d1 := side * sin(a1) + depth * cos(a1)
			var q: Array[Vector3] = [from + d0 * r0, from + d1 * r0, to + d1 * r1, to + d0 * r1]
			_tri(q[0], d0, c0, q[1], d1, c0, q[2], d1, c1)
			_tri(q[0], d0, c0, q[2], d1, c1, q[3], d0, c1)
		leaf = previous_leaf

	func box(center: Vector3, half: Vector3, color: Color) -> void:
		var corners: Array[Vector3] = []
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					corners.append(center + Vector3(sx, sy, sz) * half)
		for face in [[0,1,3,2],[4,6,7,5],[0,4,5,1],[2,3,7,6],[0,2,6,4],[1,5,7,3]]:
			var n := ((corners[face[0]] + corners[face[1]] + corners[face[2]] + corners[face[3]]) * 0.25 - center).normalized()
			_tri(corners[face[0]], n, color, corners[face[1]], n, color, corners[face[2]], n, color)
			_tri(corners[face[0]], n, color, corners[face[2]], n, color, corners[face[3]], n, color)

	func blade(from: Vector3, to: Vector3, width: float, dark: Color, light: Color) -> void:
		var side := Vector3(to.z - from.z, 0.0, from.x - to.x).normalized() * width
		_tri(from - side, Vector3.UP, dark, from + side, Vector3.UP, dark, to, Vector3.UP, light)
		_tri(from + side, Vector3.DOWN, dark, from - side, Vector3.DOWN, dark, to, Vector3.DOWN, light)

	func frond(start: Vector3, direction: Vector3, length: float, width: float, segments: int, dark: Color, light: Color) -> void:
		var across := direction.cross(Vector3.UP).normalized()
		var previous := start
		var previous_w := width * 0.4
		for i in segments:
			var t := float(i + 1) / segments
			var point := start + direction * length * t + Vector3.UP * (0.10 * sin(t * PI * 0.9) - 0.20 * t * t)
			var w := width * (1.0 - t * 0.85) * (1.0 + sin(t * PI) * 0.6)
			var tone := dark.lerp(light, t)
			var n := Vector3.UP
			_tri(previous - across * previous_w, n, tone, previous + across * previous_w, n, tone, point, n, tone)
			_tri(previous + across * previous_w, n, tone, point + across * w, n, tone, point - across * w, n, tone)
			_tri(previous + across * previous_w, -n, tone, previous - across * previous_w, -n, tone, point, -n, tone)
			_tri(point + across * w, -n, tone, previous + across * previous_w, -n, tone, point - across * w, -n, tone)
			previous = point
			previous_w = w

	func spire(sides: int, rings: int, jitter: float, base_color: Color, mid_color: Color, top_color: Color) -> void:
		var grid: Array = []
		for r in rings + 1:
			var t := float(r) / rings
			var radius := 0.5 * pow(1.0 - t, 0.8) + 0.04 * (1.0 - t)
			var row: Array[Vector3] = []
			for s in sides:
				var angle := TAU * float(s) / sides
				var scatter := 1.0 + (rng.randf() - 0.5) * 2.0 * jitter * (0.3 + t)
				row.append(Vector3(sin(angle) * radius * scatter, -0.5 + t, cos(angle) * radius * scatter))
			grid.append(row)
		for r in rings:
			var t0 := float(r) / rings
			var t1 := float(r + 1) / rings
			var c0 := base_color.lerp(mid_color, smoothstep(0.1, 0.5, t0)).lerp(top_color, smoothstep(0.7, 1.0, t0))
			var c1 := base_color.lerp(mid_color, smoothstep(0.1, 0.5, t1)).lerp(top_color, smoothstep(0.7, 1.0, t1))
			for s in sides:
				var n := (s + 1) % sides
				var a: Vector3 = grid[r][s]
				var b2: Vector3 = grid[r][n]
				var c: Vector3 = grid[r + 1][n]
				var d: Vector3 = grid[r + 1][s]
				var na := Vector3(a.x, 0.18, a.z).normalized()
				var nb := Vector3(b2.x, 0.18, b2.z).normalized()
				var nc := Vector3(c.x, 0.18, c.z).normalized()
				var nd := Vector3(d.x, 0.18, d.z).normalized()
				_tri(a, na, c0, b2, nb, c0, c, nc, c1)
				_tri(a, na, c0, c, nc, c1, d, nd, c1)

	func commit(material: Material) -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV] = leaves
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, material)
		return mesh
