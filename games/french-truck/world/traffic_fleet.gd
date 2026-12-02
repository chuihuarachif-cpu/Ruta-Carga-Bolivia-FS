extends RefCounted
## Original exterior geometry based on the categories and metric scale of
## the owner's 20-vehicle fleet study. Each variant is baked into one mesh.

enum Style {
	SEDAN, HATCH, TAXI, TRUFI, PICKUP, SUV, CLASSIC, COUPE, PATROL, AMBULANCE,
	FIRE, TANKER, CARGO_VAN, MICRO, COACH, STAKES, DUMP, SEMI, TOW, BIKE,
}

# Name, length/height/width in meters, cruise speed (km/h), paint.
const MODELS: Array = [
	["Sedán", Vector3(4.5, 1.45, 1.8), 75.0, "5686a1"],
	["Compacto", Vector3(3.9, 1.49, 1.74), 71.0, "a65e3e"],
	["Radio taxi", Vector3(4.45, 1.59, 1.8), 67.0, "d6b544"],
	["Trufi", Vector3(4.85, 2.08, 1.86), 62.0, "dedfd7"],
	["Camioneta 4×4", Vector3(5.25, 1.86, 1.96), 72.0, "873d34"],
	["Todo terreno", Vector3(4.8, 1.91, 1.96), 75.0, "526650"],
	["Clásico", Vector3(4.2, 1.49, 1.68), 61.0, "4c8180"],
	["Coupé", Vector3(4.45, 1.27, 1.94), 89.0, "a9453b"],
	["Patrulla", Vector3(4.95, 1.99, 1.96), 78.0, "eef0ec"],
	["Ambulancia", Vector3(5.85, 2.55, 2.15), 77.0, "f4f4ef"],
	["Bomberos", Vector3(8.2, 3.15, 2.46), 64.0, "b74a3a"],
	["Camión cisterna", Vector3(8.4, 3.2, 2.42), 54.0, "c9553c"],
	["Furgoneta de reparto", Vector3(5.4, 2.40, 2.02), 65.0, "a5a69a"],
	["Micro", Vector3(7.3, 2.88, 2.26), 53.0, "628e9d"],
	["Flota de dos pisos", Vector3(12.4, 3.92, 2.55), 62.0, "407475"],
	["Camión de estacas", Vector3(7.8, 3.15, 2.42), 55.0, "666c96"],
	["Volqueta", Vector3(7.5, 3.05, 2.46), 52.0, "bd984d"],
	["Tractora con contenedor", Vector3(14.6, 3.95, 2.55), 56.0, "856553"],
	["Grúa de auxilio", Vector3(7.1, 2.65, 2.36), 59.0, "e8a416"],
	["Motocicleta", Vector3(2.15, 1.28, 0.84), 79.0, "9d4036"],
]

const FLEET_SHADER = preload("res://games/french-truck/world/fleet.gdshader")
const GLASS := Color("40555ccc")
const TIRE := Color("292b2b")
const METAL := Color("a9aaa2")
const HEADLAMP := Color("e8deb066")
const TAILLAMP := Color("a8383566")
const AMBER := Color("f0a83c66")
const STRIPE := Color("28948d")
const RESCUE := Color("d02a22")
## Franja verde oscuro de la Policía Boliviana sobre carrocería blanca.
const POLICE_GREEN := Color("1d6a3c")

## Pinturas alternativas (modelos civiles).
const VARIANT_PAINT := ["5686a1", "a65e3e", "dedfd7", "3d6b4a", "b5a36a", "7d3b57", "2f4f86", "c9c2b0"]
const VARIANTS := 3

static var meshes: Dictionary[int, ArrayMesh] = {}
static var brake_meshes: Dictionary[int, ArrayMesh] = {}
static var indicator_meshes: Dictionary[int, ArrayMesh] = {}
static var shared_paint: ShaderMaterial
static var shared_brake: StandardMaterial3D
static var box: Array
static var cylinder: Array

## Malla horneada del modelo. `variant` > 0 cambia la pintura (cada una se hornea una vez).
static func model_mesh(model: int, variant := 0) -> ArrayMesh:
	var key := model + variant * 100
	if meshes.has(key):
		return meshes[key]
	_prepare_parts()
	var dim: Vector3 = MODELS[model][1]
	var paint := Color(MODELS[model][3])
	if variant > 0 and not _fixed_paint(model):
		paint = Color(VARIANT_PAINT[(model * 3 + variant * 5) % VARIANT_PAINT.size()])
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	match model:
		Style.BIKE:
			_bike(surface, dim, paint)
		Style.TRUFI, Style.AMBULANCE, Style.CARGO_VAN:
			_van(surface, model, dim, paint)
		Style.MICRO, Style.COACH:
			_bus(surface, model, dim, paint)
		Style.FIRE, Style.TANKER, Style.STAKES, Style.DUMP, Style.SEMI, Style.TOW:
			_truck(surface, model, dim, paint)
		_:
			_car(surface, model, dim, paint)
	_dress(surface, model, dim, paint)
	_lamps(surface, dim, model, TAILLAMP, true)
	surface.index()
	var mesh := surface.commit()
	mesh.surface_set_material(0, shared_paint)
	meshes[key] = mesh
	return mesh

static func brake_lights(model: int) -> ArrayMesh:
	if brake_meshes.has(model):
		return brake_meshes[model]
	_prepare_parts()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_lamps(surface, MODELS[model][1], model, Color("fb6547"), false)
	surface.index()
	var mesh := surface.commit()
	mesh.surface_set_material(0, shared_brake)
	brake_meshes[model] = mesh
	return mesh

## Luces de intermitente en las esquinas traseras (ámbar, emisivas, material de luces compartido).
static func indicator_lights(model: int) -> ArrayMesh:
	if indicator_meshes.has(model):
		return indicator_meshes[model]
	_prepare_parts()
	var dim: Vector3 = MODELS[model][1]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := minf(dim.y * 0.38, 1.04)
	for side in [-1.0, 1.0]:
		_part_box(surface, Vector3(side * dim.z * 0.44, y, dim.x * 0.503 + 0.012), Vector3(0.12, 0.12, 0.03), Color("ffb020"))
	surface.index()
	var mesh := surface.commit()
	mesh.surface_set_material(0, shared_brake)
	indicator_meshes[model] = mesh
	return mesh

static func _prepare_parts() -> void:
	if shared_paint != null:
		return
	shared_paint = ShaderMaterial.new()
	shared_paint.shader = FLEET_SHADER
	shared_brake = StandardMaterial3D.new()
	shared_brake.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shared_brake.vertex_color_use_as_albedo = true
	box = BoxMesh.new().get_mesh_arrays()
	var wheel := CylinderMesh.new()
	wheel.radial_segments = 12
	wheel.rings = 1
	cylinder = wheel.get_mesh_arrays()

static func _car(surface: SurfaceTool, kind: int, dim: Vector3, paint: Color) -> void:
	var body_center := dim.y * 0.42
	_body(surface, dim, paint, body_center, dim.y * 0.35)
	var cabin_h := dim.y * (0.40 if kind != Style.COUPE else 0.34)
	var cabin_length := dim.x * 0.54
	var cabin_z := 0.09
	match kind:
		Style.HATCH, Style.SUV, Style.PATROL:
			cabin_length = dim.x * 0.68
			cabin_z = dim.x * 0.10
		Style.CLASSIC:
			cabin_length = dim.x * 0.45
		Style.PICKUP:
			cabin_length = dim.x * 0.46
			cabin_z = dim.x * -0.13
			_part_box(surface, Vector3(0.0, dim.y * 0.61, dim.x * 0.32), Vector3(dim.z * 0.78, 0.11, dim.x * 0.28), TIRE)
			for side in [-1.0, 1.0]:
				_part_box(surface, Vector3(dim.z * 0.43 * side, dim.y * 0.65, dim.x * 0.29),
					Vector3(0.11, 0.21, dim.x * 0.36), paint)
	var cab_base := dim.y * 0.55
	_part_box(surface, Vector3(0.0, cab_base + cabin_h * 0.52, cabin_z),
		Vector3(dim.z * 0.87, cabin_h, cabin_length), GLASS, 0.77)
	_part_box(surface, Vector3(0.0, cab_base + cabin_h, cabin_z),
		Vector3(dim.z * 0.72, 0.08, cabin_length * 0.82), paint, 0.93)
	_axle(surface, dim, -dim.x * 0.30, dim.y * 0.21)
	_axle(surface, dim, dim.x * 0.30, dim.y * 0.21)
	_part_box(surface, Vector3(0.0, body_center, -dim.x * 0.49), Vector3(dim.z * 0.38, 0.09, 0.035), TIRE)
	if kind == Style.CLASSIC:
		_part_box(surface, Vector3(0.0, body_center * 0.90, -dim.x * 0.5), Vector3(dim.z * 0.95, 0.10, 0.07), METAL)
	elif kind == Style.TAXI:
		_part_box(surface, Vector3(0.0, dim.y - 0.05, 0.03), Vector3(0.46, 0.12, 0.24), HEADLAMP)
	elif kind == Style.PATROL:
		_beacon(surface, dim, 0.02)
		# Franja verde ancha en los costados, capó y portón verde oscuro: patrulla blanca y verde.
		_side_bands(surface, dim, dim.y * 0.40, 0.20, POLICE_GREEN)
		_part_box(surface, Vector3(0.0, dim.y * 0.595, -dim.x * 0.27), Vector3(dim.z * 0.6, 0.02, dim.x * 0.24), POLICE_GREEN)

static func _van(surface: SurfaceTool, kind: int, dim: Vector3, paint: Color) -> void:
	_body(surface, dim, paint, dim.y * 0.46, dim.y * 0.53)
	var cargo_h := dim.y * 0.49
	var van_z := 0.18
	var roof := dim.y * 0.74
	_part_box(surface, Vector3(0.0, roof, van_z), Vector3(dim.z * 0.96, cargo_h, dim.x * 0.80), paint, 0.9)
	_part_box(surface, Vector3(0.0, dim.y * 0.71, -dim.x * 0.393),
		Vector3(dim.z * 0.82, dim.y * 0.23, 0.04), GLASS)
	_axle(surface, dim, -dim.x * 0.29, 0.34 if dim.y < 2.6 else 0.46)
	_axle(surface, dim, dim.x * 0.29, 0.34 if dim.y < 2.6 else 0.46)
	match kind:
		Style.TRUFI:
			_side_windows(surface, dim, dim.y * 0.76, 0.61, 4)
			_side_bands(surface, dim, dim.y * 0.44, 0.12, STRIPE)
		Style.AMBULANCE:
			_side_bands(surface, dim, dim.y * 0.47, 0.17, RESCUE)
			_beacon(surface, dim, -dim.x * 0.27)
		_:
			_side_bands(surface, dim, dim.y * 0.45, 0.09, Color("768f86"))

static func _bus(surface: SurfaceTool, kind: int, dim: Vector3, paint: Color) -> void:
	_body(surface, dim, paint, dim.y * 0.54, dim.y * 0.89, 0.94)
	_side_windows(surface, dim, dim.y * 0.77, 0.79, 6 if kind == Style.COACH else 4)
	_side_bands(surface, dim, dim.y * 0.43, 0.18, Color("cfb776"))
	_part_box(surface, Vector3(0.0, dim.y * 0.66, -dim.x * 0.491),
		Vector3(dim.z * 0.86, dim.y * 0.34, 0.05), GLASS)
	_axle(surface, dim, -dim.x * 0.31, 0.49)
	_axle(surface, dim, dim.x * 0.29, 0.49)
	if kind == Style.COACH:
		_side_windows(surface, dim, dim.y * 0.53, 0.73, 5)
		_axle(surface, dim, dim.x * 0.38, 0.49)

static func _truck(surface: SurfaceTool, kind: int, dim: Vector3, paint: Color) -> void:
	var semi := kind == Style.SEMI
	var cab_pos := -dim.x * (0.36 if semi else 0.32)
	var cab_len := dim.x * (0.24 if semi else 0.30)
	_part_box(surface, Vector3(0.0, 0.68, 0.0), Vector3(dim.z * 0.83, 0.43, dim.x * 0.95), TIRE)
	_part_box(surface, Vector3(0.0, dim.y * 0.55, cab_pos), Vector3(dim.z * 0.93, dim.y * 0.70, cab_len), paint, 0.9)
	_part_box(surface, Vector3(0.0, dim.y * 0.69, cab_pos - cab_len * 0.49),
		Vector3(dim.z * 0.83, dim.y * 0.19, 0.04), GLASS)
	_part_box(surface, Vector3(0.0, dim.y * 0.34, -dim.x * 0.492), Vector3(dim.z * 0.65, 0.29, 0.06), METAL)
	_part_box(surface, Vector3(0.0, 0.95, dim.x * 0.488), Vector3(dim.z * 0.94, 0.23, 0.16), TIRE)
	for axle: float in ([-0.40, -0.21, -0.12, 0.33, 0.40] if semi else [-0.33, 0.25, 0.36]):
		_axle(surface, dim, dim.x * axle, 0.48)
	var deck_length := dim.x * (0.65 if semi else 0.57)
	var deck_center := dim.x * (0.162 if semi else 0.19)
	var cargo := Color("647b60")
	if kind == Style.DUMP:
		cargo = paint.darkened(0.12)
	elif kind == Style.SEMI:
		cargo = Color("a0795e")
	var height := dim.y * 0.59
	match kind:
		Style.FIRE:
			_part_box(surface, Vector3(0.0, dim.y * 0.56, deck_center),
				Vector3(dim.z, dim.y * 0.57, deck_length), paint)
			_part_box(surface, Vector3(0.0, dim.y * 0.93, deck_center), Vector3(0.72, 0.14, deck_length), METAL)
			_beacon(surface, dim, cab_pos)
			for side in [-1.0, 1.0]:
				_part_box(surface, Vector3(side * dim.z * 0.50, dim.y * 0.54, deck_center),
					Vector3(0.026, 0.76, deck_length * 0.80), METAL)
		Style.TANKER:
			_part_box(surface, Vector3(0, dim.y * 0.40, deck_center), Vector3(dim.z * 0.92, 0.2, deck_length), TIRE)
			var along := Basis(Vector3.RIGHT, PI * 0.5)
			_part(surface, cylinder, Vector3(0, dim.y * 0.69, deck_center),
				Vector3(dim.z * 0.92, deck_length * 0.97, dim.z * 0.92), Color("d9d7cc"), along)
			for strap in 3:
				_part(surface, cylinder, Vector3(0, dim.y * 0.69, deck_center + (strap - 1) * deck_length * 0.3),
					Vector3(dim.z * 0.95, 0.09, dim.z * 0.95), paint, along)
			_part_box(surface, Vector3(0, dim.y * 0.97, deck_center), Vector3(0.5, 0.17, 0.5), METAL)
		Style.TOW:
			_part_box(surface, Vector3(0, dim.y * 0.42, deck_center), Vector3(dim.z, 0.25, deck_length), METAL)
			_part_box(surface, Vector3(0, dim.y * 0.62, deck_center - 0.35), Vector3(0.38, 0.33, deck_length * 0.70), paint)
			_side_bands(surface, dim, dim.y * 0.30, 0.16, Color("2b2b2b"))
			_beacon(surface, dim, cab_pos, Color("8a5a12"), Color("8a5a12"))
		Style.DUMP:
			_part_box(surface, Vector3(0, height, deck_center), Vector3(dim.z, dim.y * 0.55, deck_length), cargo, 1.1)
			_part_box(surface, Vector3(0, dim.y * 0.865, deck_center), Vector3(dim.z * 0.81, 0.08, deck_length * 0.86), TIRE)
		_:
			_part_box(surface, Vector3(0, height, deck_center), Vector3(dim.z, dim.y * 0.65, deck_length),
				cargo, 0.94 if kind == Style.STAKES else 1.0)
			for side in [-1.0, 1.0]:
				for panel in range(5):
					var panel_z := deck_center + deck_length * (float(panel) * 0.2 - 0.4)
					_part_box(surface, Vector3(side * dim.z * 0.499, height, panel_z),
						Vector3(0.051, dim.y * 0.55, 0.09), cargo.darkened(0.18))

static func _bike(surface: SurfaceTool, dim: Vector3, paint: Color) -> void:
	var basis := Basis(Vector3.BACK, PI * 0.5)
	for z in [-0.71, 0.71]:
		_part(surface, cylinder, Vector3(0.0, 0.31, z), Vector3(0.62, 0.13, 0.62), TIRE, basis)
		_part(surface, cylinder, Vector3(0.0, 0.31, z), Vector3(0.30, 0.145, 0.30), METAL, basis)
	_part_box(surface, Vector3(0.0, 0.51, 0.04), Vector3(0.33, 0.49, 1.14), METAL, 0.84)
	_part_box(surface, Vector3(0.0, 0.78, -0.25), Vector3(0.45, 0.34, 0.72), paint, 0.72)
	_part_box(surface, Vector3(0.0, 0.79, 0.32), Vector3(0.30, 0.17, 0.55), TIRE)
	_part_box(surface, Vector3(0.0, 1.04, -0.46), Vector3(dim.z, 0.063, 0.072), METAL)
	_part_box(surface, Vector3(0.0, 1.06, 0.02), Vector3(0.46, 0.48, 0.27), GLASS, 0.72)
	_part_box(surface, Vector3(0.0, 1.43, -0.06), Vector3(0.25, 0.27, 0.26), paint, 0.83)

static func _fixed_paint(model: int) -> bool:
	return model in [Style.TAXI, Style.PATROL, Style.AMBULANCE, Style.FIRE, Style.TOW, Style.BIKE, Style.TANKER]

## Detalles reconocibles: parachoques, espejos y rasgos de cada categoría.
static func _dress(surface: SurfaceTool, model: int, dim: Vector3, paint: Color) -> void:
	if model == Style.BIKE:
		return
	var heavy := model in [Style.MICRO, Style.COACH, Style.FIRE, Style.TANKER, Style.STAKES, Style.DUMP,
		Style.SEMI, Style.TOW]
	var big := heavy or model in [Style.TRUFI, Style.AMBULANCE, Style.CARGO_VAN]
	var low := 0.5 if big else 0.34
	var bumper := METAL if big else TIRE
	_part_box(surface, Vector3(0.0, low, -dim.x * 0.5), Vector3(dim.z * 0.97, 0.15, 0.12), bumper)
	_part_box(surface, Vector3(0.0, low, dim.x * 0.5), Vector3(dim.z * 0.97, 0.15, 0.12), bumper)
	var mirror_z := -dim.x * (0.37 if heavy else 0.17)
	for side in [-1.0, 1.0]:
		_part_box(surface, Vector3(side * (dim.z * 0.5 + 0.09), dim.y * 0.6, mirror_z), Vector3(0.11, 0.22, 0.07), TIRE)
	match model:
		Style.TRUFI:
			_part_box(surface, Vector3(0.0, dim.y * 1.0, 0.1), Vector3(dim.z * 0.78, 0.07, dim.x * 0.52), METAL)
			_part_box(surface, Vector3(0.0, dim.y * 1.04, -dim.x * 0.3), Vector3(0.62, 0.2, 0.08), AMBER)
			for i in 3:
				_part_box(surface, Vector3((i - 1) * 0.42, dim.y * 1.07, 0.35), Vector3(0.36, 0.16, 0.6), paint.darkened(0.3))
		Style.MICRO, Style.COACH:
			_part_box(surface, Vector3(0.0, dim.y * 0.9, -dim.x * 0.497), Vector3(dim.z * 0.5, 0.24, 0.05), AMBER)
			_part_box(surface, Vector3(0.0, dim.y * 1.0, 0.0), Vector3(dim.z * 0.8, 0.06, dim.x * 0.6), METAL)
			if model == Style.MICRO:
				_part_box(surface, Vector3(0.0, dim.y * 1.05, 0.5), Vector3(dim.z * 0.7, 0.18, 1.8), paint.darkened(0.25))
		Style.PICKUP, Style.SUV, Style.PATROL:
			_part_box(surface, Vector3(0.0, 0.6, -dim.x * 0.515), Vector3(dim.z * 0.72, 0.38, 0.07), TIRE)
			if model == Style.SUV:
				_part(surface, cylinder, Vector3(0.0, dim.y * 0.46, dim.x * 0.53), Vector3(0.62, 0.2, 0.62), TIRE,
					Basis(Vector3.RIGHT, PI * 0.5))
		Style.STAKES, Style.DUMP, Style.SEMI, Style.TANKER, Style.FIRE, Style.TOW:
			_part_box(surface, Vector3(dim.z * 0.38, dim.y * 0.86, -dim.x * 0.2), Vector3(0.14, 1.1, 0.14), METAL)

static func _body(surface: SurfaceTool, dim: Vector3, paint: Color, y: float, height: float, taper := 0.94) -> void:
	_part_box(surface, Vector3(0, y, 0), Vector3(dim.z, height, dim.x * 0.98), paint, taper)
	_part_box(surface, Vector3(0, y - height * 0.27, 0), Vector3(dim.z * 0.91, height * 0.32, dim.x), paint.darkened(0.19))

static func _axle(surface: SurfaceTool, dim: Vector3, z: float, radius: float) -> void:
	var basis := Basis(Vector3.BACK, PI * 0.5)
	for side in [-1.0, 1.0]:
		var x: float = side * (dim.z * 0.5 - 0.085)
		var center := Vector3(x, radius, z)
		_part(surface, cylinder, center, Vector3(radius * 2, 0.23, radius * 2), TIRE, basis)
		_part(surface, cylinder, center, Vector3(radius * 1.17, 0.247, radius * 1.17), METAL, basis)

static func _beacon(surface: SurfaceTool, dim: Vector3, at: float, left := Color("7a2a24"), right := Color("27407a")) -> void:
	var y := dim.y * 0.985
	_part_box(surface, Vector3(0.0, y - 0.06, at), Vector3(dim.z * 0.66, 0.05, 0.26), TIRE)
	_part_box(surface, Vector3(-0.22, y, at), Vector3(0.39, 0.13, 0.22), left)
	_part_box(surface, Vector3(0.22, y, at), Vector3(0.39, 0.13, 0.22), right)

static func _side_bands(surface: SurfaceTool, dim: Vector3, y: float, thick: float, tint: Color) -> void:
	for side in [-1.0, 1.0]:
		_part_box(surface, Vector3(side * dim.z * 0.492, y, 0), Vector3(0.035, thick, dim.x * 0.86), tint)

static func _side_windows(surface: SurfaceTool, dim: Vector3, y: float, fraction: float, count: int) -> void:
	var spacing := dim.x * fraction / count
	for side in [-1.0, 1.0]:
		for i in count:
			var z := (i - (count - 1) * 0.5) * spacing
			_part_box(surface, Vector3(side * dim.z * 0.492, y, z),
				Vector3(0.043, dim.y * 0.15, spacing * 0.84), GLASS)

static func _lamps(surface: SurfaceTool, dim: Vector3, kind: int, tint: Color, full: bool) -> void:
	var y := minf(dim.y * 0.38, 1.04)
	var tail_z := dim.x * 0.503 + (0.012 if not full else 0.0)
	if kind == Style.BIKE:
		_part_box(surface, Vector3(0.0, 0.79, 0.59 + (0.012 if not full else 0.0)), Vector3(0.16, 0.09, 0.025), tint)
		if full:
			_part_box(surface, Vector3(0.0, 0.85, -0.61), Vector3(0.19, 0.11, 0.035), HEADLAMP)
		return
	var positions: Array[float] = [-dim.z * 0.37, dim.z * 0.37]
	for x in positions:
		_part_box(surface, Vector3(x, y, tail_z), Vector3(dim.z * 0.15, 0.12, 0.025), tint)
		if full:
			_part_box(surface, Vector3(x, y, -dim.x * 0.502), Vector3(dim.z * 0.17, 0.12, 0.025), HEADLAMP)

static func _part_box(surface: SurfaceTool, at: Vector3, size: Vector3, tint: Color, taper := 1.0) -> void:
	_part(surface, box, at, size, tint, Basis.IDENTITY, taper)

static func _part(surface: SurfaceTool, shape: Array, at: Vector3, size: Vector3, tint: Color,
		basis := Basis.IDENTITY, taper := 1.0) -> void:
	var vertices: PackedVector3Array = shape[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = shape[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = shape[Mesh.ARRAY_INDEX]
	for i in indices:
		var vertex := vertices[i]
		if vertex.y > 0.0:
			vertex.x *= taper
			vertex.z *= taper
		surface.set_color(tint)
		surface.set_normal(basis * normals[i])
		surface.add_vertex(at + basis * (vertex * size))
