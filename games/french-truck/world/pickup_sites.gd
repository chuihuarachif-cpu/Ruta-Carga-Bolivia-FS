extends RefCounted
## Entorno del punto de recogida según el tipo de sitio (campamento forestal, ripiera, planta, estancia...).
## Todo se dibuja con piezas básicas agrupadas en MultiMesh (una llamada por forma). Coordenadas locales del
## ancla de la ruta: x = lateral (derecha), z = a lo largo (el camión avanza hacia -z). La bahía de carga
## (marca amarilla y banquina) la sigue dibujando bolivia_route.gd; aquí solo va lo que rodea la carretera.

const SHAPES := ["box", "cyl", "cone", "ball"]
const ParkedTrucks = preload("res://games/french-truck/world/parked_trucks.gd")
const EARTH := Color("5e4a35")
const DIRT := Color("8d7658")
const CONCRETE := Color("85827a")
const STEEL := Color("a9b2b4")
const WHITE := Color("e6e4da")
const YELLOW := Color("e3a21c")
const WATER := Color("4f7f86")
const GRAVEL := Color("8a8a84")
const SAND := Color("c4ad76")
const WOOD := Color("8a5f3a")
const TRUNK := Color("5a4330")
const BRICK := Color("a5553d")
const TIN := Color("8e999c")
const GREEN := Color("2f6b3a")
const DARK := Color("2b2f31")

static var _meshes: Dictionary = {}
static var _material: StandardMaterial3D

var groups: Dictionary = {}
var rng := RandomNumberGenerator.new()
var tropical := false
var urban := false
## Sitios que caben en una ciudad (lote de ~36 m de frente y 10 m de fondo junto a la calzada).
const URBAN := ["mudanza", "cold", "dairy", "bottling", "mill", "cars"]

static func visual_known(kind: String) -> bool:
	return kind in ["forest", "gravel_river", "gravel_dry", "cement", "kiln", "ranch", "sheep", "cold", "silos", "mill",
		"dairy", "bottling", "oil", "tanks", "aduana", "cars", "machinery", "market", "mudanza"]

## Construye el sitio y lo cuelga de `anchor`; devuelve el número de piezas.
static func build(anchor: Node3D, kind: String, seed_value: int, shadows: bool, wet_tropics := false, urban := false) -> int:
	var site := new()
	site.urban = urban
	site.rng.seed = seed_value
	site.tropical = wet_tropics
	var parked_count := 0
	match kind:
		"forest": site._forest()
		"gravel_river", "gravel_dry":
			var river := kind == "gravel_river"
			site._gravel(river)
			var model := ParkedTrucks.Model.EUROPEAN if river else ParkedTrucks.Model.AMERICAN
			# En el extremo seco de la explanada, más allá del remanso y de los montículos.
			var trucks := ParkedTrucks.new()
			trucks.place(anchor, model, Vector3(39.0, 0.05, 17.0), 0.0, Color("b97557"))
			trucks.emit_shadows(anchor)
			parked_count = 1
		"cement": site._cement()
		"kiln": site._kiln()
		"ranch": site._ranch(false)
		"sheep": site._ranch(true)
		"cold", "silos", "mill", "dairy", "bottling", "oil": site._urban_lot(kind) if urban else site._industrial(kind)
		"tanks": site._tanks()
		"aduana": site._aduana()
		"cars": site._urban_lot("cars") if urban else site._cars()
		"machinery": site._machinery()
		"market": site._market()
		"mudanza": site._mudanza()
	return site.emit(anchor, shadows) + parked_count

# -- primitivas ---------------------------------------------------------------------------------

func add(shape: String, at: Vector3, scale: Vector3, tone: Color, rotation := Basis.IDENTITY) -> void:
	if not groups.has(shape):
		groups[shape] = {"poses": [], "tones": []}
	groups[shape].poses.append(Transform3D(rotation * Basis.from_scale(scale), at))
	groups[shape].tones.append(tone)

## Caja con base en el suelo (y = 0) centrada en (x, z).
func box(x: float, z: float, size: Vector3, tone: Color, yaw := 0.0, lift := 0.0) -> void:
	add("box", Vector3(x, lift + size.y * 0.5, z), size, tone, Basis(Vector3.UP, yaw))

func cyl(x: float, z: float, radius: float, height: float, tone: Color, lift := 0.0) -> void:
	add("cyl", Vector3(x, lift + height * 0.5, z), Vector3(radius * 2.0, height, radius * 2.0), tone)

func cone(x: float, z: float, radius: float, height: float, tone: Color, lift := 0.0) -> void:
	add("cone", Vector3(x, lift + height * 0.5, z), Vector3(radius * 2.0, height, radius * 2.0), tone)

func ball(x: float, y: float, z: float, size: Vector3, tone: Color) -> void:
	add("ball", Vector3(x, y, z), size, tone)

## Cilindro tumbado a lo largo de z (troncos, cisternas, hornos).
func lying(x: float, y: float, z: float, radius: float, length: float, tone: Color) -> void:
	add("cyl", Vector3(x, y, z), Vector3(radius * 2.0, length, radius * 2.0), tone, Basis(Vector3.RIGHT, PI * 0.5))

## Cilindro tumbado a lo largo de x (ruedas).
func wheel(x: float, y: float, z: float, radius: float, width: float, tone := DARK) -> void:
	add("cyl", Vector3(x, y, z), Vector3(radius * 2.0, width, radius * 2.0), tone, Basis(Vector3.FORWARD, PI * 0.5))

## Barra inclinada (cintas, plumas) de `a` a `b`.
func beam(a: Vector3, b: Vector3, thick: Vector3, tone: Color) -> void:
	var run := b - a
	var forward := run.normalized()
	var side := forward.cross(Vector3.UP)
	if side.length() < 0.01:
		side = Vector3.RIGHT
	side = side.normalized()
	var up := side.cross(forward).normalized()
	add("box", (a + b) * 0.5, Vector3(thick.x, thick.y, run.length()), tone, Basis(side, up, -forward))

func tree(x: float, z: float, height: float, crown: Color) -> void:
	cyl(x, z, height * 0.035, height * 0.55, TRUNK)
	if tropical:
		ball(x, height * 0.72, z, Vector3(height * 0.6, height * 0.5, height * 0.6), crown)
	else:
		cone(x, z, height * 0.28, height * 0.7, crown, height * 0.34)

func floor_pad(x: float, z: float, size_x: float, size_z: float, tone: Color) -> void:
	box(x, z, Vector3(size_x, 0.05, size_z), tone)

func fence(x0: float, z0: float, x1: float, z1: float, tone := WOOD, height := 1.4) -> void:
	var run := Vector2(x1 - x0, z1 - z0)
	var count := maxi(1, ceili(run.length() / 3.0))
	for i in count + 1:
		var t := float(i) / count
		box(lerpf(x0, x1, t), lerpf(z0, z1, t), Vector3(0.18, height, 0.18), tone)
	var yaw := atan2(-run.x, -run.y)
	for rail in [0.55, 1.1]:
		if rail < height:
			box((x0 + x1) * 0.5, (z0 + z1) * 0.5, Vector3(0.1, 0.12, run.length()), tone, yaw, rail)

func container(x: float, z: float, lift: float, tone: Color, yaw := 0.0) -> void:
	box(x, z, Vector3(2.45, 2.6, 6.1), tone, yaw, lift)
	box(x, z, Vector3(2.5, 0.12, 6.15), tone.darkened(0.25), yaw, lift + 2.5)

func excavator(x: float, z: float, yaw: float, tone := YELLOW) -> void:
	var rot := Basis(Vector3.UP, yaw)
	var at := Vector3(x, 0.0, z)
	for side in [-1.0, 1.0]:
		add("box", at + rot * Vector3(side * 1.05, 0.45, 0.0), Vector3(0.7, 0.9, 4.0), DARK, rot)
	add("box", at + rot * Vector3(0, 1.3, 0.2), Vector3(2.6, 0.9, 3.0), tone, rot)
	add("box", at + rot * Vector3(0.5, 2.3, -0.6), Vector3(1.3, 1.3, 1.5), tone.darkened(0.1), rot)
	add("box", at + rot * Vector3(0.5, 2.5, -1.36), Vector3(1.0, 0.8, 0.05), Color("9fc4d4"), rot)
	var shoulder := at + rot * Vector3(-0.5, 1.9, -1.4)
	var elbow := at + rot * Vector3(-0.5, 3.6, -4.2)
	var tip := at + rot * Vector3(-0.5, 1.3, -6.0)
	beam(shoulder, elbow, Vector3(0.35, 0.4, 1), tone)
	beam(elbow, tip, Vector3(0.28, 0.3, 1), tone)
	add("box", tip + rot * Vector3(0, -0.35, -0.2), Vector3(0.9, 0.8, 0.9), DARK, rot)

func tractor(x: float, z: float, yaw: float, tone: Color) -> void:
	var rot := Basis(Vector3.UP, yaw)
	var at := Vector3(x, 0.0, z)
	add("box", at + rot * Vector3(0, 1.0, -0.6), Vector3(1.1, 1.0, 2.2), tone, rot)
	add("box", at + rot * Vector3(0, 2.1, 0.8), Vector3(1.6, 1.4, 1.4), tone.darkened(0.15), rot)
	for side in [-1.0, 1.0]:
		add("cyl", at + rot * Vector3(side * 0.95, 0.85, 0.9), Vector3(1.7, 0.5, 1.7), DARK, rot * Basis(Vector3.FORWARD, PI * 0.5))
		add("cyl", at + rot * Vector3(side * 0.85, 0.5, -1.4), Vector3(1.0, 0.35, 1.0), DARK, rot * Basis(Vector3.FORWARD, PI * 0.5))

func animal(x: float, z: float, yaw: float, tone: Color, sheep := false) -> void:
	var rot := Basis(Vector3.UP, yaw)
	var at := Vector3(x, 0.0, z)
	var scale := 0.55 if sheep else 1.0
	add("box", at + rot * Vector3(0, 1.0 * scale, 0), Vector3(0.9, 0.95, 2.1) * scale, tone, rot)
	add("box", at + rot * Vector3(0, 1.25 * scale, -1.25 * scale), Vector3(0.5, 0.55, 0.7) * scale, tone.darkened(0.15), rot)
	for lx in [-0.3, 0.3]:
		for lz in [-0.7, 0.7]:
			add("box", at + rot * Vector3(lx * scale, 0.4 * scale, lz * scale), Vector3(0.18, 0.8, 0.18) * scale, DARK, rot)

func crate_stack(x: float, z: float, columns: int, rows: int, tone: Color) -> void:
	for i in columns:
		for j in rows:
			box(x + i * 0.9, z, Vector3(0.85, 0.55, 0.85), tone.darkened(0.08 * ((i + j) % 2)), 0.0, j * 0.56)

func shed(x: float, z: float, width: float, depth: float, height: float, wall: Color, roof: Color) -> void:
	box(x, z, Vector3(width, height, depth), wall)
	box(x, z, Vector3(width + 0.5, 0.25, depth + 0.5), roof, 0.0, height)

func house(x: float, z: float, width: float, depth: float, wall: Color, roof: Color) -> void:
	box(x, z, Vector3(width, 3.0, depth), wall)
	# Techo a dos aguas de teja: dos faldones inclinados.
	for side in [-1.0, 1.0]:
		add("box", Vector3(x + side * width * 0.22, 3.7, z), Vector3(width * 0.58, 0.18, depth + 1.0), roof,
			Basis(Vector3.FORWARD, side * 0.38))
	box(x - width * 0.5 - 0.05, z, Vector3(0.1, 2.1, 1.0), DARK, 0.0)
	for wz in [-depth * 0.3, depth * 0.3]:
		box(x - width * 0.5 - 0.04, z + wz, Vector3(0.1, 1.0, 1.1), Color("9fc4d4"), 0.0, 1.0)

# -- sitios -------------------------------------------------------------------------------------

func _forest() -> void:
	floor_pad(26.0, 0.0, 30.0, 46.0, EARTH)
	floor_pad(10.5, 0.0, 8.0, 5.0, EARTH)
	# Pilas de troncos paralelas a la carretera, para cargar con la pluma.
	for pile: Vector3 in [Vector3(24.0, 0.0, -13.0), Vector3(25.0, 0.0, 11.0), Vector3(34.0, 0.0, -1.0)]:
		for layer in 4:
			for k in 4 - layer:
				var length := 6.8 + rng.randf_range(-0.6, 0.6)
				var tone := Color("a77a4c").lerp(Color("7b5434"), rng.randf())
				lying(pile.x + (k - (3 - layer) * 0.5) * 0.9, 0.45 + layer * 0.78, pile.z + rng.randf_range(-0.3, 0.3), 0.44, length, tone)
	# Tocones recientes con corte claro y troncos tumbados.
	for i in 9:
		var at := Vector2(rng.randf_range(14.0, 38.0), rng.randf_range(-20.0, 20.0))
		if absf(at.y) < 3.0 and at.x < 20.0:
			continue
		cyl(at.x, at.y, 0.38, 0.45, TRUNK)
		cyl(at.x, at.y, 0.33, 0.05, Color("d8b883"), 0.45)
	lying(17.5, 0.35, 5.0, 0.34, 5.5, Color("7b5434"))
	lying(19.0, 0.35, -5.5, 0.3, 4.5, Color("6e4b30"))
	_skidder(18.0, 14.0)
	# Carpa de lona sobre postes: refugio del campamento.
	for side in [-1.0, 1.0]:
		add("box", Vector3(17.0 + side * 1.1, 1.6, -19.0), Vector3(0.1, 2.2, 3.6), Color("2f6aa0"), Basis(Vector3.FORWARD, side * 0.62))
	box(17.0, -19.0, Vector3(0.2, 3.0, 0.2), TRUNK)
	box(15.6, -19.0, Vector3(0.12, 2.0, 0.12), TRUNK)
	box(18.4, -19.0, Vector3(0.12, 2.0, 0.12), TRUNK)
	for i in 2:
		cyl(21.0, -20.0 + i * 1.0, 0.3, 0.85, Color("c05a2a"))
	_woods(true)

func _skidder(x: float, z: float) -> void:
	# Tractor forestal articulado con garra: cuerpo naranja, cabina, ruedas grandes y pluma.
	box(x, z, Vector3(2.4, 1.2, 4.2), Color("d86d1e"), 0.0, 0.7)
	box(x, z - 1.4, Vector3(1.9, 1.5, 1.6), Color("c35f18"), 0.0, 1.9)
	box(x, z - 2.22, Vector3(1.5, 0.9, 0.05), Color("9fc4d4"), 0.0, 2.2)
	for side in [-1.0, 1.0]:
		for wz in [-1.3, 1.5]:
			wheel(x + side * 1.4, 0.8, z + wz, 0.85, 0.7)
	beam(Vector3(x, 1.8, z + 1.9), Vector3(x, 4.3, z + 4.4), Vector3(0.3, 0.3, 1), Color("b45316"))
	beam(Vector3(x, 4.3, z + 4.4), Vector3(x + 0.2, 1.1, z + 7.2), Vector3(0.22, 0.22, 1), DARK)
	box(x + 0.2, z + 7.2, Vector3(1.4, 0.3, 1.0), DARK, 0.0, 0.9)

## Anillo de árboles que cierra el claro; más denso que el paisaje normal para dar sensación de monte.
func _woods(dense: bool) -> void:
	var count := 70 if dense else 30
	for i in count:
		var at := Vector2(rng.randf_range(12.0, 70.0), rng.randf_range(-46.0, 46.0))
		# Fuera del claro (x 11-41, z +-23) y sin tapar el acceso.
		if at.x < 42.0 and absf(at.y) < 24.0:
			continue
		var height := rng.randf_range(7.0, 15.0)
		tree(at.x, at.y, height, Color("2f7a35").lerp(Color("5fa03a"), rng.randf()))

func _gravel(river: bool) -> void:
	floor_pad(27.0, 0.0, 32.0, 48.0, Color("8c8778"))
	floor_pad(10.5, 0.0, 8.0, 5.0, Color("8c8778"))
	if river:
		# Remanso del río con orilla de arena; el agua queda por debajo del suelo de la planta.
		cyl(46.0, -4.0, 17.0, 0.06, SAND)
		cyl(46.0, -4.0, 14.0, 0.08, WATER)
		for i in 4:
			cyl(rng.randf_range(16.0, 34.0), rng.randf_range(-20.0, 20.0), rng.randf_range(0.8, 1.6), 0.07, WATER.lightened(0.1))
	else:
		# Frente de cantera escalonado.
		for i in 3:
			box(50.0 + i * 5.0, -2.0, Vector3(9.0, 4.0 + i * 3.0, 40.0), Color("a8977a").lerp(Color("7c6e57"), i * 0.35))
	# Montículos clasificados: grava, arena y ripio grueso.
	cone(23.0, -13.0, 5.2, 3.6, GRAVEL)
	cone(24.0, 11.0, 4.6, 3.0, GRAVEL.darkened(0.1))
	cone(31.0, -1.0, 4.6, 3.2, SAND)
	cone(33.0, 13.0, 3.2, 2.0, Color("66655f"))
	# Planta de cribado: tolva, cinta inclinada y estructura de apoyo.
	for px in [34.0, 38.0]:
		for pz in [-14.0, -10.0]:
			box(px, pz, Vector3(0.35, 4.0, 0.35), Color("c2891e"))
	box(36.0, -12.0, Vector3(5.2, 1.6, 5.2), Color("c2891e"), 0.0, 4.0)
	box(36.0, -12.0, Vector3(4.4, 1.2, 4.4), Color("6f6a5d"), 0.0, 5.2)
	beam(Vector3(36.0, 3.0, -19.0), Vector3(36.0, 6.4, -30.0), Vector3(1.1, 0.3, 1), DARK)
	beam(Vector3(30.0, 5.0, -12.0), Vector3(36.0, 5.0, -12.0), Vector3(0.9, 0.25, 1), DARK)
	cone(36.0, -32.0, 3.0, 2.4, GRAVEL)
	excavator(21.0, 4.0, PI * 0.5 - 0.3)
	for i in 4:
		cyl(rng.randf_range(15.0, 28.0), rng.randf_range(14.0, 21.0), 1.8, 0.05, Color("7d7a6f"))
	if river:
		_woods(false)

func _cement() -> void:
	floor_pad(27.0, 0.0, 32.0, 48.0, CONCRETE)
	floor_pad(10.5, 0.0, 8.0, 5.0, CONCRETE)
	for i in 3:
		cyl(36.0, -14.0 + i * 8.0, 3.3, 24.0, Color("d0cfc7"))
		cone(36.0, -14.0 + i * 8.0, 3.5, 2.5, Color("7d8486"), 24.0)
		box(36.0, -14.0 + i * 8.0, Vector3(6.8, 0.5, 6.8), Color("7d8486"), 0.0, 1.0)
	beam(Vector3(30.0, 3.0, -4.0), Vector3(36.0, 26.0, -4.0), Vector3(1.2, 0.5, 1), Color("a0a8aa"))
	box(25.0, -6.0, Vector3(11.0, 6.5, 8.0), Color("b9b6aa"))
	box(25.0, -6.0, Vector3(11.4, 0.3, 8.4), Color("526b73"), 0.0, 6.5)
	lying(24.0, 2.4, 14.0, 1.8, 22.0, Color("c8bfb0"))
	for side in [-6.0, 0.0, 6.0]:
		box(24.0, 14.0 + side, Vector3(2.0, 1.2, 0.4), Color("7d7468"))
	# Palés de sacos junto a la carretera.
	for i in 6:
		for layer in 4:
			box(16.5 + (i % 3) * 1.25, 8.0 + (i / 3) * 1.8, Vector3(1.1, 0.28, 1.6), Color("e4e0d2").darkened(0.05 * (layer % 2)), 0.0, 0.15 + layer * 0.3)
	shed(18.0, 18.0, 7.0, 5.0, 3.6, Color("98a2a4"), Color("526b73"))

func _kiln() -> void:
	floor_pad(27.0, 0.0, 32.0, 48.0, Color("c9c5b8"))
	floor_pad(10.5, 0.0, 8.0, 5.0, Color("c9c5b8"))
	# Horno vertical de ladrillo con chimenea y alimentación inclinada.
	cyl(34.0, -6.0, 3.6, 14.0, BRICK)
	cone(34.0, -6.0, 3.9, 2.0, Color("6b3c2e"), 14.0)
	cyl(34.0, 3.0, 0.9, 24.0, Color("9a7a68"))
	beam(Vector3(26.0, 1.0, -6.0), Vector3(34.0, 12.0, -6.0), Vector3(1.0, 0.4, 1), DARK)
	for pile: Vector3 in [Vector3(22.0, 0.0, -12.0), Vector3(24.0, 0.0, 8.0), Vector3(28.0, 0.0, 15.0)]:
		cone(pile.x, pile.z, 4.0, 2.6, Color("f1efe6"))
	for i in 12:
		ball(rng.randf_range(17.0, 40.0), 0.4, rng.randf_range(-20.0, 20.0), Vector3.ONE * rng.randf_range(0.6, 1.3), Color("e6e3d6"))
	shed(20.0, 17.0, 8.0, 5.0, 3.4, Color("c4b9a2"), Color("8c4a38"))
	for i in 5:
		for layer in 3:
			box(17.0 + i * 1.2, -20.0, Vector3(1.1, 0.3, 1.5), Color("f4f3ee"), 0.0, layer * 0.31)

func _ranch(sheep: bool) -> void:
	floor_pad(27.0, 0.0, 32.0, 48.0, Color("8b7048") if not sheep else Color("a08a63"))
	floor_pad(10.5, 0.0, 8.0, 5.0, Color("8b7048"))
	var x0 := 15.0
	var x1 := 37.0
	var wall := Color("9b7a52") if sheep else WOOD
	var height := 0.9 if sheep else 1.5
	fence(x0, -16.0, x1, -16.0, wall, height)
	fence(x0, 2.0, x1, 2.0, wall, height)
	fence(x1, -16.0, x1, 2.0, wall, height)
	fence(x0, -16.0, x0, -9.0, wall, height)
	fence(x0, -5.0, x0, 2.0, wall, height)
	fence(x0 + 11.0, -16.0, x0 + 11.0, -7.0, wall, height)
	# Rampa de embarque hacia la carretera.
	add("box", Vector3(13.0, 0.5, -7.0), Vector3(3.6, 0.16, 4.6), WOOD, Basis(Vector3.FORWARD, 0.18))
	for side in [-3.0, -11.0]:
		box(13.0, side, Vector3(3.6, 1.1, 0.15), wall)
	for i in 9 if not sheep else 16:
		var at := Vector2(rng.randf_range(x0 + 2.0, x1 - 2.0), rng.randf_range(-14.5, 0.5))
		var tone: Color = [Color("7c4d33"), Color("e7e0cf"), Color("2d2a28"), Color("a8774e")][rng.randi() % 4]
		if sheep:
			tone = [Color("efe6d0"), Color("d8cdb6"), Color("594a3a")][rng.randi() % 3]
		animal(at.x, at.y, rng.randf() * TAU, tone, sheep)
	# Bebedero, pacas de heno y cobertizo del puesto.
	box(26.0, 6.5, Vector3(4.0, 0.7, 0.9), Color("8f949a"))
	box(26.0, 6.5, Vector3(3.7, 0.05, 0.6), WATER, 0.0, 0.7)
	for i in 4:
		add("cyl", Vector3(30.0 + (i % 2) * 1.5, 0.6, 14.0 + (i / 2) * 1.5), Vector3(1.2, 1.2, 1.2), Color("c9ad55"), Basis(Vector3.FORWARD, PI * 0.5))
	shed(20.0, 14.0, 6.0, 4.0, 2.8, Color("d6c29b"), Color("8e999c") if not sheep else Color("b88a4f"))
	if not sheep:
		for i in 6:
			tree(rng.randf_range(20.0, 60.0), rng.randf_range(-45.0, -24.0) if i % 2 == 0 else rng.randf_range(24.0, 45.0),
				rng.randf_range(6.0, 11.0), Color("3f8a3a"))

func _industrial(kind: String) -> void:
	floor_pad(27.0, 0.0, 32.0, 48.0, CONCRETE)
	floor_pad(10.5, 0.0, 8.0, 5.0, CONCRETE)
	var band: Color = {"cold": Color("2a6fb0"), "silos": Color("c28a2a"), "mill": Color("8a6a3a"), "dairy": Color("2a7fc0"),
		"bottling": Color("c03a30"), "oil": Color("d4a21c")}[kind]
	var hall := Color("dedbd0") if kind != "mill" else Color("d8c7a0")
	box(30.0, 8.0, Vector3(16.0, 7.0, 22.0), hall)
	box(30.0, 8.0, Vector3(16.2, 1.2, 22.2), band, 0.0, 4.2)
	box(21.9, 8.0, Vector3(0.2, 4.0, 5.0), DARK, 0.0, 0.0)
	box(30.0, 8.0, Vector3(16.8, 0.3, 22.8), Color("5a666a"), 0.0, 7.0)
	match kind:
		"cold":
			for i in 3:
				box(26.0 + i * 4.0, 8.0, Vector3(2.4, 1.4, 3.0), Color("b9c2c4"), 0.0, 7.3)
			crate_stack(16.0, -4.0, 3, 3, Color("4a86b8"))
		"silos":
			for i in 4:
				cyl(28.0 + i * 5.2, -12.0, 2.5, 17.0, Color("bcc4c6"))
				cone(28.0 + i * 5.2, -12.0, 2.6, 2.0, Color("7b8486"), 17.0)
			beam(Vector3(24.0, 2.0, -12.0), Vector3(30.0, 19.0, -12.0), Vector3(1.1, 0.4, 1), DARK)
		"mill":
			box(38.0, -8.0, Vector3(8.0, 18.0, 8.0), Color("e0d2ac"))
			cyl(30.0, -10.0, 2.0, 12.0, Color("bcc4c6"))
			cyl(25.0, -10.0, 2.0, 12.0, Color("bcc4c6"))
			for i in 6:
				box(16.0 + (i % 3) * 1.2, 6.0 + (i / 3) * 1.8, Vector3(1.1, 0.28, 1.5), Color("efe4c4"), 0.0, 0.2 + (i % 2) * 0.3)
		"dairy":
			for i in 3:
				cyl(23.0 + i * 3.6, -10.0, 1.5, 5.5, Color("c7d0d2"))
				cone(23.0 + i * 3.6, -10.0, 1.6, 1.0, Color("aeb8ba"), 5.5)
			crate_stack(16.0, -4.0, 4, 3, Color("e6e4da"))
		"bottling":
			cyl(37.0, -10.0, 3.0, 8.0, Color("c8a79a"))
			for i in 4:
				crate_stack(15.5, -6.0 + i * 2.4, 3, 4, [Color("c03a30"), Color("2a6fb0"), Color("d4a21c"), Color("3f8a3a")][i])
		"oil":
			for i in 3:
				cyl(26.0 + i * 8.5, -13.0, 3.6, 7.5, Color("e6d28a"))
			beam(Vector3(24.0, 4.0, -9.0), Vector3(40.0, 4.0, -9.0), Vector3(0.4, 0.4, 1), DARK)
	shed(16.5, 16.0, 5.0, 4.0, 3.0, Color("b9b4a4"), Color("526b73"))

func _tanks() -> void:
	floor_pad(27.0, 0.0, 32.0, 48.0, Color("8f9390"))
	floor_pad(10.5, 0.0, 8.0, 5.0, Color("8f9390"))
	for i in 4:
		var x := 28.0 + (i % 2) * 11.0
		var z := -8.0 + (i / 2) * 15.0
		cyl(x, z, 4.6, 9.0, Color("e8e8e2"))
		cyl(x, z, 4.7, 1.0, Color("2a5d9c"), 6.2)
		cone(x, z, 4.7, 1.2, Color("cfd1cb"), 9.0)
		box(x - 4.7, z, Vector3(0.4, 9.0, 0.5), DARK)
	# Pórtico de llenado de cisternas junto a la bahía, sin cerrar el paso.
	for side in [-5.0, 5.0]:
		box(12.5, side, Vector3(0.4, 5.2, 0.4), Color("d1a21c"))
	box(12.5, 0.0, Vector3(1.0, 0.5, 11.0), Color("d1a21c"), 0.0, 5.2)
	box(12.5, 0.0, Vector3(0.3, 0.3, 11.0), DARK, 0.0, 4.6)
	for i in 6:
		cyl(15.0, -12.0 + i * 1.5, 0.22, 0.9, Color("c03a30"))
	box(18.0, 14.0, Vector3(6.0, 3.0, 4.0), Color("e6e3d4"))
	box(18.0, 14.0, Vector3(6.4, 0.3, 4.4), Color("2a5d9c"), 0.0, 3.0)

func _aduana() -> void:
	floor_pad(27.0, 0.0, 32.0, 48.0, CONCRETE)
	floor_pad(10.5, 0.0, 8.0, 5.0, CONCRETE)
	var colors := [Color("b3392d"), Color("2a5f9e"), Color("3f7a45"), Color("d68a22"), Color("8c9296"), Color("6a4b8a")]
	for stack: Vector3 in [Vector3(22.0, 0.0, -14.0), Vector3(22.0, 0.0, 12.0), Vector3(31.0, 0.0, -14.0),
			Vector3(31.0, 0.0, 12.0), Vector3(38.0, 0.0, -2.0)]:
		for level in 2 + rng.randi() % 2:
			container(stack.x, stack.z, level * 2.62, colors[rng.randi() % colors.size()], PI * 0.5 if level == 0 and stack.x > 35.0 else 0.0)
	# Caseta de control, barrera levantada y banderas.
	box(12.0, -9.0, Vector3(2.8, 2.8, 3.2), Color("e6e3d4"))
	box(12.0, -9.0, Vector3(3.4, 0.25, 3.8), Color("2a6b63"), 0.0, 2.8)
	box(10.55, -9.0, Vector3(0.1, 1.0, 2.0), Color("9fc4d4"), 0.0, 1.3)
	box(11.0, -3.0, Vector3(0.4, 1.2, 0.4), Color("e6e3d4"))
	box(11.0, 4.0, Vector3(0.18, 0.18, 7.2), Color("c03a30"), 0.0, 3.2)
	box(11.0, 4.0, Vector3(0.2, 0.2, 1.2), WHITE, 0.0, 3.2)
	box(15.0, 9.0, Vector3(0.12, 7.0, 0.12), STEEL)
	for i in 3:
		box(15.0, 9.5 + i * 0.7, Vector3(0.03, 0.42, 0.7), [Color("c8302a"), Color("f0c629"), Color("2f8a3c")][i], 0.0, 6.0 - i * 0.0)
	shed(28.0, 22.0, 16.0, 5.0, 4.2, Color("c7c4b6"), Color("5a666a"))

func _cars() -> void:
	floor_pad(27.0, 0.0, 32.0, 48.0, Color("7e8183"))
	floor_pad(10.5, 0.0, 8.0, 5.0, Color("7e8183"))
	var paints := [Color("e8e8e8"), Color("2c2f33"), Color("b3392d"), Color("2a5f9e"), Color("a8acb0"), Color("e0b53a")]
	for row in 3:
		for slot in 6:
			var x := 18.0 + row * 5.0
			var z := -17.0 + slot * 4.2
			var paint: Color = paints[rng.randi() % paints.size()]
			box(x, z, Vector3(1.9, 0.75, 4.3), paint, 0.0, 0.35)
			box(x, z + 0.1, Vector3(1.7, 0.6, 2.3), paint.darkened(0.1), 0.0, 1.05)
			box(x, z + 0.1, Vector3(1.72, 0.4, 2.0), Color("a9c7d6"), 0.0, 1.1)
			for side in [-0.9, 0.9]:
				for wz in [-1.4, 1.4]:
					wheel(x + side, 0.35, z + wz, 0.35, 0.25)
	box(40.0, 0.0, Vector3(6.0, 4.0, 18.0), Color("dfe6e8"))
	box(36.9, 0.0, Vector3(0.1, 2.8, 15.0), Color("8fb7c9"), 0.0, 0.4)
	box(40.0, 0.0, Vector3(6.6, 0.3, 18.6), Color("c03a30"), 0.0, 4.0)

func _machinery() -> void:
	floor_pad(27.0, 0.0, 32.0, 48.0, Color("98896e"))
	floor_pad(10.5, 0.0, 8.0, 5.0, Color("98896e"))
	excavator(20.0, -12.0, PI * 0.5 + 0.2)
	excavator(21.0, 6.0, PI * 0.5 - 0.15, Color("d9a21c"))
	tractor(32.0, -12.0, 0.4, Color("3f8a3a"))
	tractor(34.0, 4.0, -0.3, Color("c03a30"))
	tractor(30.0, 15.0, 0.2, Color("2a5f9e"))
	shed(40.0, -2.0, 7.0, 20.0, 5.0, Color("c9c5b8"), Color("526b73"))

func _market() -> void:
	floor_pad(26.0, 0.0, 30.0, 46.0, DIRT)
	floor_pad(10.5, 0.0, 8.0, 5.0, DIRT)
	for post in [Vector2(22.0, -12.0), Vector2(36.0, -12.0), Vector2(22.0, 8.0), Vector2(36.0, 8.0)]:
		box(post.x, post.y, Vector3(0.3, 4.0, 0.3), TRUNK)
	box(29.0, -2.0, Vector3(15.0, 0.25, 21.0), Color("8e999c"), 0.0, 4.0)
	for i in 5:
		crate_stack(24.0, -10.0 + i * 1.5, 4, 4, [Color("c08a3a"), Color("8c5a2a"), Color("d4a24a")][i % 3])
	for i in 7:
		var tone: Color = [Color("a9743f"), Color("c9552a"), Color("5a8f3a"), Color("d8b84a")][i % 4]
		cone(24.0 + (i % 4) * 3.6, 3.0 + (i / 4) * 3.4, 1.4, 1.1, tone)
	for i in 6:
		box(15.5 + (i % 3) * 1.2, 6.0 + (i / 3) * 1.8, Vector3(1.0, 0.3, 1.6), Color("e0d3ae"), 0.0, 0.0)
		box(15.5 + (i % 3) * 1.2, 6.0 + (i / 3) * 1.8, Vector3(1.0, 0.3, 1.6), Color("e0d3ae"), 0.0, 0.3)
	for i in 3:
		box(40.0 + i, -10.0 + i * 7.0, Vector3(2.4, 0.2, 3.0), [Color("c03a30"), Color("2a6fb0"), Color("e0b53a")][i], 0.0, 2.6)
		box(40.0 + i, -10.0 + i * 7.0, Vector3(0.12, 2.6, 0.12), STEEL)

func _urban_lot(kind: String) -> void:
	# Lote industrial urbano a escala real: nave de 24 m de frente con portones a la calle, patio delante.
	floor_pad(14.5, 0.0, 10.0, 38.0, Color("7d7b74"))
	var band: Color = {"cold": Color("2a6fb0"), "dairy": Color("2a7fc0"), "bottling": Color("c03a30"),
		"mill": Color("8a6a3a"), "cars": Color("c03a30")}[kind]
	if kind == "cars":
		box(16.0, 6.0, Vector3(7.0, 4.2, 22.0), Color("dfe6e8"))
		box(12.45, 6.0, Vector3(0.1, 3.0, 19.0), Color("8fb7c9"), 0.0, 0.4)
		box(16.0, 6.0, Vector3(7.4, 0.3, 22.4), band, 0.0, 4.2)
		var paints := [Color("e8e8e8"), Color("2c2f33"), Color("b3392d"), Color("2a5f9e"), Color("a8acb0"), Color("e0b53a")]
		for slot in 8:
			var paint: Color = paints[rng.randi() % paints.size()]
			var z := -16.5 + slot * 4.3
			box(10.9, z, Vector3(1.9, 0.75, 4.3), paint, 0.0, 0.35)
			box(10.9, z + 0.1, Vector3(1.7, 0.6, 2.3), paint.darkened(0.1), 0.0, 1.05)
			box(10.9, z + 0.1, Vector3(1.72, 0.4, 2.0), Color("a9c7d6"), 0.0, 1.1)
			for side in [-0.9, 0.9]:
				for wz in [-1.4, 1.4]:
					wheel(10.9 + side, 0.35, z + wz, 0.35, 0.25)
		return
	var hall := Color("dedbd0") if kind != "mill" else Color("d8c7a0")
	box(15.8, -2.0, Vector3(6.4, 6.5, 26.0), hall)
	box(15.8, -2.0, Vector3(6.6, 1.1, 26.2), band, 0.0, 4.0)
	box(15.8, -2.0, Vector3(6.8, 0.3, 26.6), Color("5a666a"), 0.0, 6.5)
	for z in [-9.0, -2.0, 5.0]:
		box(12.55, z, Vector3(0.12, 3.6, 4.2), DARK)
	match kind:
		"cold":
			for i in 3:
				box(16.0, -9.0 + i * 5.0, Vector3(3.0, 1.4, 2.6), Color("b9c2c4"), 0.0, 6.8)
			crate_stack(10.6, 12.0, 3, 3, Color("4a86b8"))
		"dairy":
			cyl(14.5, 13.5, 1.5, 5.5, Color("c7d0d2"))
			cyl(17.5, 13.5, 1.5, 5.5, Color("c7d0d2"))
			crate_stack(10.6, 12.0, 3, 4, Color("e6e4da"))
		"bottling":
			cyl(17.5, 14.0, 2.2, 8.0, Color("c8a79a"))
			for i in 4:
				crate_stack(10.2, 9.0 + i * 2.4, 3, 4, [Color("c03a30"), Color("2a6fb0"), Color("d4a21c"), Color("3f8a3a")][i])
		"mill":
			box(16.5, 14.5, Vector3(5.0, 16.0, 5.0), Color("e0d2ac"))
			cyl(12.0, 15.0, 1.8, 11.0, Color("bcc4c6"))
			for i in 6:
				box(10.4 + (i % 3) * 1.2, -15.0 + (i / 3) * 1.8, Vector3(1.1, 0.28, 1.5), Color("efe4c4"), 0.0, 0.2 + (i % 2) * 0.3)

func _mudanza() -> void:
	# Calle de ciudad a escala real: casa de dos plantas con zaguán y los muebles en la vereda, listos para cargar.
	floor_pad(14.5, 0.0, 10.0, 40.0, Color("9a9689"))
	var walls := [Color("e3c9a0"), Color("c9d6c2"), Color("d9a98a")]
	var wall: Color = walls[rng.randi() % 3]
	box(16.0, 0.0, Vector3(7.0, 6.2, 11.0), wall)
	box(16.0, 0.0, Vector3(7.4, 0.3, 11.4), Color("a54a35"), 0.0, 6.2)
	box(12.48, 0.0, Vector3(0.1, 2.2, 1.2), Color("5c3b25"))
	for z in [-3.5, 3.5]:
		box(12.48, z, Vector3(0.1, 1.2, 1.4), Color("9fc4d4"), 0.0, 1.0)
		box(12.48, z, Vector3(0.1, 1.2, 1.4), Color("9fc4d4"), 0.0, 3.8)
	box(12.48, 0.0, Vector3(0.1, 1.2, 1.4), Color("9fc4d4"), 0.0, 3.8)
	box(16.0, -10.5, Vector3(7.0, 4.0, 9.0), walls[1])
	box(16.0, 10.5, Vector3(7.0, 3.4, 9.0), walls[2])
	box(16.0, -10.5, Vector3(7.4, 0.3, 9.4), Color("8c5a3a"), 0.0, 4.0)
	box(16.0, 10.5, Vector3(7.4, 0.3, 9.4), Color("8c5a3a"), 0.0, 3.4)
	# Muebles en la vereda (x 9.4-11.8): sofá, ropero, colchón, nevera, mesa, sillas y cajas.
	box(10.6, -4.5, Vector3(0.95, 0.85, 2.1), Color("7a3f3a"))
	box(10.1, -4.5, Vector3(0.25, 1.4, 2.1), Color("7a3f3a"))
	box(10.6, -1.6, Vector3(0.7, 2.0, 1.7), Color("7b5534"))
	add("box", Vector3(10.9, 1.1, 1.4), Vector3(0.25, 1.9, 1.0), Color("e8e2cf"), Basis(Vector3.BACK, 0.25))
	box(10.4, 3.4, Vector3(0.8, 1.8, 0.75), Color("eceeee"))
	box(10.9, 5.5, Vector3(1.4, 0.75, 1.0), Color("9a6a3e"))
	for z in [4.9, 6.1]:
		box(10.0, z, Vector3(0.45, 0.9, 0.45), Color("7b5534"))
	for i in 3:
		box(10.4, 7.8 + i * 0.7, Vector3(0.65, 0.55, 0.65), Color("b88a52"))
	box(10.5, 8.1, Vector3(0.6, 0.5, 0.6), Color("b88a52"), 0.0, 0.56)
	box(10.4, -7.5, Vector3(0.7, 0.55, 0.7), Color("b88a52"))
	box(10.9, -8.3, Vector3(0.6, 0.5, 0.9), Color("c9a064"))
	# Poste de luz y árbol de vereda.
	box(9.2, -14.0, Vector3(0.18, 6.0, 0.18), DARK)
	box(9.2, 14.0, Vector3(0.18, 6.0, 0.18), DARK)
	tree(9.4, -17.0, 5.0, Color("4f8a3a"))

# -- emisión ------------------------------------------------------------------------------------

func emit(parent: Node3D, shadows: bool) -> int:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.roughness = 0.93
	var total := 0
	for key: String in groups:
		var group: Dictionary = groups[key]
		var count: int = group.poses.size()
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_colors = true
		multi.mesh = _mesh_for(key)
		multi.instance_count = count
		for i in count:
			var pose: Transform3D = group.poses[i]
			multi.set_instance_transform(i, pose)
			multi.set_instance_color(i, group.tones[i])
		var instance := MultiMeshInstance3D.new()
		instance.name = "Sitio_" + key
		instance.multimesh = multi
		instance.material_override = _material
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(instance)
		total += count
	return total

static func _mesh_for(shape: String) -> Mesh:
	if _meshes.has(shape):
		return _meshes[shape]
	var mesh: Mesh
	match shape:
		"cyl":
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = 0.5
			cylinder.bottom_radius = 0.5
			cylinder.height = 1.0
			cylinder.radial_segments = 10
			cylinder.rings = 1
			mesh = cylinder
		"cone":
			var pointed := CylinderMesh.new()
			pointed.top_radius = 0.0
			pointed.bottom_radius = 0.5
			pointed.height = 1.0
			pointed.radial_segments = 10
			pointed.rings = 1
			mesh = pointed
		"ball":
			var sphere := SphereMesh.new()
			sphere.radius = 0.5
			sphere.height = 1.0
			sphere.radial_segments = 8
			sphere.rings = 4
			mesh = sphere
		_:
			var cube := BoxMesh.new()
			cube.size = Vector3.ONE
			mesh = cube
	_meshes[shape] = mesh
	return mesh
