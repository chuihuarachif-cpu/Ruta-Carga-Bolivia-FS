extends RefCounted
## Layout coordinates are distance along the national corridor and lateral distance in metres.

const SceneryBatch = preload("res://games/french-truck/world/scenery_batch.gd")
const Streets = preload("res://games/french-truck/world/settlement_surface.gd")
const Trees = preload("res://games/french-truck/world/regional_plants.gd")
const People = preload("res://games/french-truck/world/settlement_people.gd")
const Facades = preload("res://games/french-truck/world/settlement_facades.gd")
const Batch = SceneryBatch
const HouseLots = preload("res://games/french-truck/world/house_lots.gd")
const Monuments = preload("res://games/french-truck/world/bolivian_monuments.gd")
const CITY_PROFILES := {
	"Tarija": 0, "Sucre": 0, "Potosí": 1, "Oruro": 1, "Cochabamba": 0,
	"Santa Cruz de la Sierra": 2, "La Paz": 1, "Trinidad": 2, "Cobija": 2,
}
## Metros de corredor que ocupa una capital grande (La Paz, Santa Cruz, Cochabamba), incluido el
## margen de cada extremo. Con 1.850 m la ciudad tiene ~1,8 km de calles urbanas. El equipo MUNDO
## debe dejar al menos este largo más ~300 m de carretera antes del extremo para cada capital grande.
const CITY_RESERVE := 1850.0
const BIG_CITIES := ["La Paz", "Santa Cruz de la Sierra", "Cochabamba"]
## Suelo de las parcelas según la región: altiplano ocre, valles mezcla gris, oriente verde.
const PARCEL_TONES := ["9a9378", "a68d63", "6e8a4e"]
const WALLS := [
	["d8c6a6", "e6d9ba", "d3a889", "ba8064", "d1d7c7"],
	["b66e54", "d49b7a", "ad7765", "dec7ae", "c39781"],
	["e0ddca", "cfddce", "c8dae0", "ddd0af", "e4cbbc"],
]
const ROOFS := [
	["a75d49", "895748", "a36955"],
	["8a8578", "747f84", "846653"],
	["a15f4b", "7b8b83", "935344"],
]
const ASPHALT := Color("43484a")
const SIDEWALK := Color("aca69a")
const MARKING := Color("e3dfcd")
const GLASS := Color("465f68")
const AISLES := [25.0, 63.0, 101.0, 139.0, 177.0]
const EDGE := 182.0
const OUTER_AISLE_HALF := 4.0
const SKY_RANGE := 1700.0
const LAWNS := [Color("86a060"), Color("a1a06c"), Color("679a4a")]

var town: String
var start: float
var finish: float
var profile: int
var rows: PackedFloat32Array
var _house_styles: Array[int] = [11, 12]
var _avoids: PackedFloat32Array
var _yard_end: float
## Borde del lote del jugador en la ciudad (x del lote más ~4 m); lo fija la ruta según el tamaño del patio.
var yard_x1 := YARD_X1
## Offset de una recogida con sitio propio: la hilera de frentes junto a la carretera queda libre en ese tramo.
var lot_stop := -INF

func _init(city_name: String, first_s: float, last_s: float, avoid_trunk_east: PackedFloat32Array, yard_end: float) -> void:
	town = city_name
	start = first_s
	finish = last_s
	profile = int(CITY_PROFILES[town])
	_avoids = avoid_trunk_east
	_yard_end = yard_end
	var count := maxi(2, roundi((finish - start) / 38.0))
	for i in count + 1:
		rows.append(lerpf(start, finish, float(i) / count))

func contains(offset: float, lateral: float) -> bool:
	return offset >= start - 6.0 and offset <= finish + 6.0 and absf(lateral) <= EDGE + 4.0

func road_contains(offset: float, lateral: float) -> bool:
	var x := absf(lateral)
	if offset < start - _cross_half(0) or offset > finish + _cross_half(rows.size() - 1) or x > EDGE or x < 4.0:
		return false
	if lateral > 0.0 and lateral < 106.5 and offset < _yard_end:
		return false
	for i in AISLES.size():
		if absf(x - float(AISLES[i])) <= _aisle_half(i):
			return true
	for i in rows.size():
		var half := _cross_half(i)
		if absf(offset - rows[i]) <= half:
			var minimum := _first_cross_x(i, lateral)
			if lateral > 0.0 and rows[i] - half < _yard_end:
				minimum = maxf(minimum, 106.5)
			return x <= float(AISLES[-1]) + _aisle_half(AISLES.size() - 1) and x >= minimum
	return false

func road_height(route, offset: float, lateral: float) -> float:
	return Streets.height(route, offset, lateral)

func page_steps(route, parent: Node3D, page_start: float, page_end: float) -> Array[Callable]:
	var steps: Array[Callable] = []
	if page_start > finish + 6.0 or page_end < start - 6.0:
		return steps
	var city := Node3D.new()
	city.name = "CiudadDe" + town.replace(" ", "").validate_node_name()
	parent.add_child(city)
	var asphalt := Streets.surface()
	var paint := Streets.surface()
	var pavement := Streets.surface()
	var sky := SceneryBatch.new()
	var blocks_by_side := {}
	for side: float in [-1.0, 1.0]:
		var blocks := Node3D.new()
		blocks.name = "BarrioEste" if side > 0.0 else "BarrioOeste"
		city.add_child(blocks)
		blocks_by_side[side] = blocks
	# Cada página se reparte en dos mitades: un paso de calles o de manzanas cuesta la mitad.
	var middle := (page_start + page_end) * 0.5
	for half: Vector2 in [Vector2(page_start, middle), Vector2(middle, page_end)]:
		var a := half.x
		var b := half.y
		for side: float in [-1.0, 1.0]:
			for column in range(0, AISLES.size(), 2):
				steps.append(_build_parallel_streets.bind(route, asphalt, paint, side, a,
					b, column, mini(column + 2, AISLES.size())))
			for row in range(0, rows.size(), 3):
				if rows[row] - 6.0 <= b and rows[mini(row + 2, rows.size() - 1)] + 6.0 >= a:
					steps.append(_build_transverse_streets.bind(route, asphalt, paint, side, a,
						b, row, mini(row + 3, rows.size())))
			var blocks: Node3D = blocks_by_side[side]
			for row in rows.size() - 1:
				var block_start := rows[row] + _cross_half(row)
				var block_end := rows[row + 1] - _cross_half(row + 1)
				if block_start < b and block_end > a:
					steps.append(_build_district_row.bind(route, blocks, pavement, row, side,
						block_start, block_end, a, b, sky))
					steps.append(_emit_blocks.bind(Vector3i(row, int(side), int(a))))
	steps.append(_landmarks.bind(route, city, sky, page_start, page_end))
	steps.append(_finish_streets.bind(city, asphalt, paint, pavement, sky))
	return steps

func _finish_streets(city: Node3D, asphalt: Streets.Buffer, paint: Streets.Buffer, pavement: Streets.Buffer, sky: SceneryBatch) -> void:
	# Horizonte lejano de la página: torres y monumentos en un solo lote que se ve desde kilómetros.
	sky.emit(city, "Horizonte", false, 0.0, SKY_RANGE, 300.0)
	Streets.emit(city, asphalt, "AvenidasYCalles", Streets.material(ASPHALT))
	Streets.emit(city, paint, "PinturaVial", Streets.material(MARKING))
	Streets.emit(city, pavement, "Aceras", Streets.material(SIDEWALK))

func _aisle_half(column: int) -> float:
	return 5.2 if column in [0, 2] else OUTER_AISLE_HALF

func _cross_half(row: int) -> float:
	return 5.6 if row == rows.size() / 2 else 4.4

func _first_cross_x(row: int, side: float) -> float:
	if side > 0.0:
		for stop in _avoids:
			if absf(rows[row] - stop) < 20.0:
				return float(AISLES[0]) - _aisle_half(0)
	return 4.0

func _build_parallel_streets(route, asphalt: Streets.Buffer, paint: Streets.Buffer, side: float,
		page_start: float, page_end: float, begin: int, end: int) -> void:
	var first := start - _cross_half(0)
	var last := finish + _cross_half(rows.size() - 1)
	for column in range(begin, end):
		var center: float = AISLES[column]
		var width := _aisle_half(column)
		var lane_start := maxf(first, _yard_end) if side > 0.0 and column <= 2 else first
		Streets.strip(route, asphalt, center - width, center + width, lane_start, last, side, page_start, page_end)
		if column not in [0, 2]:
			continue
		for s in range(ceili(maxf(lane_start, page_start) / 12.0) * 12, int(minf(last, page_end)), 12):
			if _away_from_cross(s):
				Streets.strip(route, paint, center - 0.065, center + 0.065, s, s + 3.0,
					side, page_start, page_end, 0.011)

func _build_transverse_streets(route, asphalt: Streets.Buffer, paint: Streets.Buffer, side: float,
		page_start: float, page_end: float, begin: int, end: int) -> void:
	for row in range(begin, end):
		var s := rows[row]
		var half := _cross_half(row)
		var left := _first_cross_x(row, side)
		if side > 0.0 and s - half < _yard_end:
			left = maxf(left, 106.5)
		for column in AISLES.size():
			var avenue: float = AISLES[column]
			var right := avenue - _aisle_half(column)
			if right <= left:
				left = maxf(left, avenue + _aisle_half(column))
				continue
			Streets.strip(route, asphalt, left, right, s - half, s + half, side, page_start, page_end)
			if row == rows.size() / 2:
				for line in range(ceili((left + 2.0) / 7.0) * 7, int(right - 1.0), 7):
					Streets.strip(route, paint, line, line + 1.65, s - 0.07, s + 0.07,
						side, page_start, page_end, 0.011)
			left = avenue + _aisle_half(column)
		# Pasos peatonales en las avenidas principales, fuera del centro de la intersección.
		if row % 3 == 0:
			for column in [0, 2]:
				var avenue: float = AISLES[column]
				if side > 0.0 and avenue < 106.5 and s - half < _yard_end:
					continue
				for stripe in range(-2, 3):
					var x := avenue + stripe * 1.7
					for direction: float in [-1.0, 1.0]:
						var crossing := s + direction * (half + 1.2)
						Streets.strip(route, paint, x - 0.48, x + 0.48, crossing - 0.9, crossing + 0.9,
							side, page_start, page_end, 0.012)

## Rejilla de alturas de una columna de manzanas (5 x 4 muestras, interpolación bilineal).
class HeightGrid extends RefCounted:
	var s0 := 0.0
	var x0 := 0.0
	var ds := 1.0
	var dx := 1.0
	var ns := 5
	var nx := 4
	var values := PackedFloat32Array()

	func covers(s: float, x: float) -> bool:
		return s >= s0 and s <= s0 + ds * (ns - 1) and x >= x0 and x <= x0 + dx * (nx - 1)

	func sample(s: float, x: float) -> float:
		var u := clampf((s - s0) / ds, 0.0, ns - 1.0001)
		var v := clampf((x - x0) / dx, 0.0, nx - 1.0001)
		var i := int(u)
		var j := int(v)
		var fu := u - i
		var fv := v - j
		var a := values[i * nx + j]
		var b := values[i * nx + j + 1]
		var c := values[(i + 1) * nx + j]
		var d := values[(i + 1) * nx + j + 1]
		return lerpf(lerpf(a, b, fv), lerpf(c, d, fv), fu)

var _grid: HeightGrid = null

## Altura del terreno: de la rejilla de la columna si cubre el punto; si no, la del corredor.
func _height(route, s: float, x: float) -> float:
	if _grid != null and _grid.covers(s, x):
		return _grid.sample(s, x)
	return route.scenery_height(s, x)

func _height_grid(route, s0: float, s1: float, x0: float, x1: float) -> HeightGrid:
	var g := HeightGrid.new()
	g.s0 = s0
	g.x0 = x0
	g.ds = (s1 - s0) / (g.ns - 1)
	g.dx = (x1 - x0) / (g.nx - 1)
	g.values.resize(g.ns * g.nx)
	for i in g.ns:
		for j in g.nx:
			g.values[i * g.nx + j] = route.scenery_height(s0 + i * g.ds, x0 + j * g.dx)
	return g

## Lotes de manzanas pendientes de emitir: cada uno se emite en su propio paso (clave: fila, lado, página).
var _pending_blocks := {}

## Descarta los lotes pendientes de una página que se ha descargado (no se emitirán).
func drop_pending(page_start: float, page_end: float) -> void:
	for key: Vector3i in _pending_blocks.keys():
		if key.z >= page_start and key.z < page_end:
			_pending_blocks.erase(key)

func _emit_blocks(key: Vector3i) -> void:
	if not _pending_blocks.has(key):
		return
	var pending: Dictionary = _pending_blocks[key]
	_pending_blocks.erase(key)
	pending.batch.emit(pending.blocks, "Arquitectura", not pending.route.fluid, 105.0 if pending.route.fluid else 150.0, 300.0)

func _build_district_row(route, blocks: Node3D, pavement: Streets.Buffer, row: int,
		side: float, first: float, last: float, page_start: float, page_end: float, sky: SceneryBatch) -> void:
	for i in AISLES.size():
		var start_at := maxf(first, _yard_end) if side > 0.0 and i <= 2 else first
		var axis: float = AISLES[i]
		var half := _aisle_half(i)
		Streets.strip(route, pavement, axis - half - 1.28, axis - half, start_at + 0.18, last - 0.18,
			side, page_start, page_end, 0.017)
		Streets.strip(route, pavement, axis + half, axis + half + 1.28, start_at + 0.18, last - 0.18,
			side, page_start, page_end, 0.017)
	var center := (first + last) * 0.5
	if center >= page_start and center < page_end:
		_build_blocks(route, blocks, row, side, first, last, Vector3i(row, int(side), int(page_start)), sky)

## Zona de la manzana: 0 torres, 1 edificios medios, 2 comercio, 3 suburbio de casas. Determinista por fila y columna.
func _zone(row: int, col: int) -> int:
	var middle := (rows.size() - 1) / 2
	var dr := absi(row - middle)
	if BIG_CITIES.has(town):
		if dr <= 2 and col <= 1:
			return 0
		if (dr <= 5 and col <= 2) or dr <= 3:
			return 1
		if dr <= 9 and col == 0:
			return 2
		return 3
	if dr <= 1 and col <= 1:
		return 1
	return 2 if col == 0 and dr <= 3 else 3

## Cuatro casas por manzana, de frente a las calles transversales, con césped, rampa de acceso, cerca y árbol.
func _suburb_block(route, batch: RefCounted, rng: RandomNumberGenerator, first: float, last: float, inner: float,
		width: float, side: float, basis: Basis, depth: float) -> void:
	var lot_depth := (depth - 1.6) * 0.5 - 0.15
	var lot_w := width * 0.5 - 0.35
	var lawn := Batch.finish(LAWNS[profile], Batch.PLASTER)
	for face in 2:
		var lot_s := first + 0.8 + lot_depth * 0.5 if face == 0 else last - 0.8 - lot_depth * 0.5
		var face_basis := basis.rotated(Vector3.UP, PI) if face == 0 else basis
		for lot in 2:
			var lateral := side * (inner + (lot + 0.5) * width * 0.5)
			var at: Vector3 = _foundation(route, batch, lot_s, lateral, lot_w, lot_depth, face_basis, lawn)
			Facades.suburb_house(batch, at, face_basis, lot_w, lot_depth, rng, _house_styles[rng.randi_range(0, _house_styles.size() - 1)])
			# Árbol atrás, fuera de la huella de la casa (despeje del jardín).
			var yard := HouseLots.last_footprint
			var tx := rng.randf_range(0.2, 0.42) * lot_w * (1.0 if rng.randf() < 0.5 else -1.0)
			var behind := yard.end.y + 2.2 > lot_depth * 0.5 - 1.8
			if rng.randf() < 0.75 and not (behind and tx > yard.position.x - 1.5 and tx < yard.end.x + 1.5):
				Trees.tree(batch, at + face_basis * Vector3(tx, 0.0, lot_depth * 0.5 - 1.8), rng.randf_range(3.4, 4.6), profile, rng.randi())

## Línea del teleférico de La Paz: torres sobre la acera de la segunda avenida, cables y cabinas rojas y amarillas.
func _teleferico(route, batch: RefCounted, row: int, side: float, first: float) -> void:
	if town != "La Paz" or side > 0.0 or row % 3 != 0 or row + 3 >= rows.size() or absi(row - (rows.size() - 1) / 2) > 12:
		return
	var lateral := side * (float(AISLES[1]) + _aisle_half(1) + 0.9)
	var s2 := first + rows[row + 3] - rows[row]
	var a := _ground(route, first + 2.0, lateral)
	var b := _ground(route, s2 + 2.0, lateral)
	var basis := Basis.looking_at(route.road_forward(first + 2.0))
	Monuments.teleferico_tower(batch, a, basis)
	for lane: float in [-1.3, 1.3]:
		var from: Vector3 = a + basis * Vector3(lane, 14.5, 0.0)
		var to: Vector3 = b + basis * Vector3(lane, 14.5, 0.0)
		Facades.wire(batch, from, to, 0.07)
		for k in 2:
			var point := from.lerp(to, 0.3 + 0.4 * k)
			Monuments.teleferico_cabin(batch, point - Vector3.UP * 2.6, basis, Color("c63f35") if (k + row / 3) % 2 == 0 else Color("e8b72e"))

## Farolas modernas en las avenidas principales y semáforos de brazo en los cruces cada tres calles.
func _street_furniture(route, batch: RefCounted, row: int, side: float, first: float, last: float, basis: Basis) -> void:
	for i in AISLES.size():
		if side > 0.0 and first < _yard_end and i <= 2:
			continue
		var axis: float = AISLES[i]
		var half := _aisle_half(i)
		var depth := last - first
		for k in 2:
			var s := first + depth * (0.28 + 0.44 * k)
			var near_edge := (k + row) % 2 == 0
			var lateral := side * (axis - half - 0.6 if near_edge else axis + half + 0.6)
			var at: Vector3 = route.land_point(s, lateral)
			at.y = road_height(route, s, lateral) + 0.02
			Facades.lamp_post(batch, at, basis, side if near_edge else -side)
		if i in [0, 2] and row % 3 == 0 and row > 0:
			for corner in 2:
				var near_edge := corner == 0
				var lateral := side * (axis - half - 0.7 if near_edge else axis + half + 0.7)
				var s := first + 1.2
				var at: Vector3 = route.land_point(s, lateral)
				at.y = road_height(route, s, lateral) + 0.02
				Facades.signal_mast(batch, at, basis, half * 1.5, side if near_edge else -side)

func _away_from_cross(offset: float) -> bool:
	for i in rows.size():
		if absf(offset - rows[i]) < _cross_half(i) + 3.5:
			return false
	return true

func _build_blocks(route, parent: Node3D, row: int, side: float, first: float, last: float, key: Vector3i, sky: SceneryBatch) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = town.hash() + row * 15487 + int(side) * 863
	var depth := last - first
	var center := (first + last) * 0.5
	var blocks := Node3D.new()
	blocks.name = "Manzanas%d" % row
	parent.add_child(blocks)
	var batch := SceneryBatch.new()
	var paths: Array[Dictionary] = []
	# Dos estilos de casa GLB por hilera (un MultiMesh por estilo y lote de manzanas).
	var style_rng := RandomNumberGenerator.new()
	style_rng.seed = town.hash() + row * 7919 + int(side) * 271
	_house_styles = HouseLots.pick_styles(style_rng)
	for col in AISLES.size() - 1:
		var inner: float = AISLES[col] + _aisle_half(col) + 1.1
		var outer: float = AISLES[col + 1] - _aisle_half(col + 1) - 1.1
		var width := outer - inner
		if side > 0.0 and first < _yard_end and inner < 106.5:
			_yard_fill(route, batch, first, last, inner, outer, side)
			continue
		# Rejilla de alturas para las huellas y losas de esta columna.
		var xa := side * (inner - 2.0)
		var xb := side * (outer + 2.0)
		_grid = _height_grid(route, first - 2.0, last + 2.0, minf(xa, xb), maxf(xa, xb))
		var forward: Vector3 = route.road_forward(center)
		var basis := Basis.looking_at(forward)
		var axis := side * (inner + outer) * 0.5
		var downtown_row := (rows.size() - 1) / 2
		_parcel_ground(route, batch, center, axis, width, depth, basis)
		if side > 0.0 and row == downtown_row and col == 1:
			_market(route, batch, center, axis, width, depth, basis)
			continue
		var plaza := side < 0.0 and row == downtown_row and col == 0
		if plaza:
			var at: Vector3 = _foundation(route, batch, center, axis, width - 0.45, depth - 0.55, basis, SIDEWALK)
			_plaza(batch, at, basis)
			_city_monument(batch, at, basis)
			paths.append({"from": at + basis * Vector3(-4.1, 0.01, 3.5), "to": at + basis * Vector3(4.1, 0.01, 3.5)})
			for spot in [Vector3(-2.4, 0.3, -2.0), Vector3(2.9, 0.3, 1.2), Vector3(-5.5, 0.3, 4.6), Vector3(6.0, 0.3, -5.2)]:
				paths.append({"from": at + basis * spot, "to": at + basis * spot})
			paths.append({"from": at + basis * Vector3(-6.0, 0.25, -7.2), "to": at + basis * Vector3(6.0, 0.25, -7.2)})
			continue
		if col == 0 and side < 0.0 and row == downtown_row + 1:
			var at: Vector3 = _foundation(route, batch, center, axis, width - 0.6, depth - 0.8, basis, SIDEWALK)
			var toward: Vector3 = route.land_point(center, 0.0) - at
			toward.y = 0.0
			var church_scale: float = {"La Paz": 1.3, "Santa Cruz de la Sierra": 1.3, "Sucre": 1.35, "Cochabamba": 1.2}.get(town, 1.0)
			var church_tone: Color = {"La Paz": Color("cdb48a"), "Santa Cruz de la Sierra": Color("f1e7cf"), "Sucre": Color("fbf9f2")}.get(town, Color(0, 0, 0, 0))
			Facades.church(batch, at, Basis.looking_at(toward.normalized()), profile, church_scale, church_tone)
			continue
		if col == 1 and side < 0.0 and row == downtown_row:
			if town in ["Sucre", "Potosí", "Tarija"]:
				# Palacio emblemático de frente a la avenida (hacia la carretera).
				var at: Vector3 = _foundation(route, batch, center, axis, 14.0, minf(depth - 0.6, 21.0), basis, SIDEWALK)
				var toward: Vector3 = route.land_point(center, 0.0) - at
				toward.y = 0.0
				var facing := Basis.looking_at(toward.normalized())
				match town:
					"Sucre":
						Monuments.casa_libertad(batch, at, facing, 20.0, 10.0)
					"Potosí":
						Monuments.casa_moneda(batch, at, facing, 20.0, 10.5)
					_:
						Monuments.casa_dorada(batch, at, facing, 18.0, 10.0)
			else:
				var at: Vector3 = _foundation(route, batch, center, axis, 16.8, minf(depth - 0.60, 17.4), basis, SIDEWALK)
				_municipal_hall(batch, at, basis)
			continue
		var zone := _zone(row, col)
		var dr := absi(row - downtown_row)
		if zone == 3:
			_suburb_block(route, batch, rng, first, last, inner, width, side, basis, depth)
		elif zone == 0 and dr <= 1 and rng.randf() < 0.34:
			# Manzana de rascacielos: una sola torre grande con basamento.
			var tw := minf(width * 0.72, rng.randf_range(15.0, 19.0))
			var td := minf(depth * 0.62, rng.randf_range(15.0, 19.0))
			var at: Vector3 = _foundation(route, batch, center, axis, tw + 1.2, td + 1.2, basis, SIDEWALK)
			Facades.tower(batch, at, basis, tw, td, rng.randi_range(26, 42), rng, [0, 3, 5, 1][rng.randi_range(0, 3)], sky)
		else:
			for face in 2:
				var setback := depth * 0.27 if face == 0 else depth * 0.72
				var lot_s := first + setback
				var face_basis := basis.rotated(Vector3.UP, PI) if face == 0 else basis
				for lot in 2:
					var lateral := side * (inner + (lot + 0.5) * width * 0.5)
					var w := minf(width * 0.46, rng.randf_range(8.1, 12.2) if zone != 2 else rng.randf_range(8.1, 11.0))
					var d := minf(depth * 0.32, rng.randf_range(7.2, 10.8))
					var at: Vector3 = _foundation(route, batch, lot_s, lateral, w + 0.9, d + 1.0, face_basis, SIDEWALK)
					if zone == 0:
						var core := 1.0 - float(dr) / 3.0
						var floors := rng.randi_range(9, 16) + int(core * rng.randf_range(0.0, 20.0))
						Facades.tower(batch, at, face_basis, w, d, floors, rng, rng.randi_range(0, 4), sky)
					elif zone == 1 and rng.randf() < 0.8:
						Facades.apartment(batch, at, face_basis, w, d, rng.randi_range(4, 8), rng, true, sky)
					else:
						Facades.building(batch, at, face_basis, w, d, rng.randi_range(2, 4), rng, profile, true,
							zone <= 1, true, false, _tint(rng))
		if col in [0, 2]:
			var corner: Vector3 = route.land_point(first + 1.0, axis)
			corner.y = route.scenery_height(first + 1.0, axis)
			_street_lamp(batch, corner, basis)
		if rng.randf() < (0.35 if profile == 1 else 0.72):
			var corner: Vector3 = route.land_point(center, axis)
			corner.y = route.scenery_height(center, axis)
			Trees.tree(batch, corner, rng.randf_range(3.3, 4.4), profile, rng.randi())
	_grid = null
	_street_furniture(route, batch, row, side, first, last, Basis.looking_at(route.road_forward(center)))
	_teleferico(route, batch, row, side, first)
	_utility_lines(route, batch, row, side, first, last, Basis.looking_at(route.road_forward(center)))
	if side < 0.0 or first > _yard_end:
		if row == rows.size() / 2:
			_roundabout(route, batch, side, first - _cross_half(row))
		if side < 0.0 and row == 0:
			_billboards(route, batch, first, last)
		if side < 0.0 and row > 0 and int(rows[row] / 400.0) != int(rows[row - 1] / 400.0):
			_overpass(route, batch, side, rows[row])
		_median(route, batch, side, first, last)
		_parked_cars(route, batch, side, first, last, rng)
		_sidewalk(route, batch, side, first, last)
		# Una recogida con sitio propio deja libre la hilera de frente de su tramo.
		if side < 0.0 or last < lot_stop - 19.0 or first > lot_stop + 19.0:
			_frontage(route, batch, row, side, first, last, rng)
		for column in [0, 2, 4]:
			if (row + column) % 2 == 1 and column != 0:
				continue
			var walk_x: float = side * (float(AISLES[column]) + _aisle_half(column) + 0.64 + (column / 2) * 0.1)
			var from: Vector3 = route.land_point(first + 2.5, walk_x)
			var to: Vector3 = route.land_point(last - 2.5, walk_x)
			from.y = road_height(route, first + 2.5, walk_x) + 0.020
			to.y = road_height(route, last - 2.5, walk_x) + 0.020
			if column > 0 and rng.randf() < 0.4:
				to = from
			paths.append({"from": from, "to": to})
	if not paths.is_empty():
		var people := People.new()
		blocks.add_child(people)
		people.build(paths, rng.randi())
	_pending_blocks[key] = {"route": route, "blocks": blocks, "batch": batch}

## Huella del patio del jugador en coordenadas de la ciudad (sobre la carretera). Dentro no se pone
## nada: es el lote y la casa. Fuera, las parcelas junto al patio se rellenan con suelo y árboles.
const YARD_S0 := 34.0
const YARD_S1 := 92.0
const YARD_X0 := 12.0
const YARD_X1 := 100.0

## Parcela de la zona del patio fuera de la huella del lote: losa de suelo y árboles.
## Dentro de la franja del lote (hasta yard_x1) no se pone nada; más allá se rellena hasta el borde de la ciudad.
func _yard_fill(route, batch: RefCounted, first: float, last: float, inner: float, outer: float, side: float) -> void:
	if outer <= YARD_X0:
		return
	var outside: Array[Vector2] = []
	if first < YARD_S0:
		outside.append(Vector2(first, minf(last, YARD_S0)))
	if last > YARD_S1:
		outside.append(Vector2(maxf(first, YARD_S1), last))
	for span: Vector2 in outside:
		_fill_span(route, batch, span.x, span.y, inner, outer, side)
	var inside_a := maxf(first, YARD_S0)
	var inside_b := minf(last, YARD_S1)
	if inside_b - inside_a > 4.0 and outer > yard_x1:
		# Una sola losa continua en el color de la parcela bajo toda la franja, sin tiras entre losas.
		var a_lat := maxf(inner, yard_x1)
		var center := (inside_a + inside_b) * 0.5
		var axis := side * (a_lat + outer) * 0.5
		var basis := Basis.looking_at(route.road_forward(center))
		_parcel_ground(route, batch, center, axis, outer - a_lat, inside_b - inside_a, basis, true)
		var s := inside_a + 4.5
		while s < inside_b:
			var point: Vector3 = route.land_point(s, axis)
			point.y = route.scenery_height(s, axis)
			Trees.tree(batch, point, 4.0 + float(int(s) % 3) * 0.6, profile, int(s) * 31 + int(axis))
			s += 9.0

func _fill_span(route, batch: RefCounted, a: float, b: float, inner: float, outer: float, side: float) -> void:
	if b - a < 4.0 or outer - inner < 1.0:
		return
	var center := (a + b) * 0.5
	var axis := side * (inner + outer) * 0.5
	var basis := Basis.looking_at(route.road_forward(center))
	_parcel_ground(route, batch, center, axis, outer - inner, b - a, basis)
	var s := a + 4.5
	while s < b:
		var point: Vector3 = route.land_point(s, axis)
		point.y = route.scenery_height(s, axis)
		Trees.tree(batch, point, 4.0 + float(int(s) % 3) * 0.6, profile, int(s) * 31 + int(axis))
		s += 9.0

func _median(route, batch: RefCounted, side: float, first: float, last: float) -> void:
	var lateral := side * float(AISLES[0])
	var center := (first + last) * 0.5
	var basis := Basis.looking_at(route.road_forward(center))
	var at: Vector3 = route.land_point(center, lateral)
	at.y = route.scenery_height(center, lateral) + 0.1
	batch.box(at, Vector3(1.8, 0.2, last - first), Color("8f9a6e"), basis)
	var s := first + 4.0
	while s < last - 3.0:
		var point: Vector3 = route.land_point(s, lateral)
		point.y = route.scenery_height(s, lateral) + 0.2
		Trees.tree(batch, point, 4.6, profile, int(s) * 17)
		s += 14.0
		if s < last - 3.0:
			var lamp: Vector3 = route.land_point(s - 7.0, lateral)
			lamp.y = route.scenery_height(s - 7.0, lateral) + 0.2
			Facades.pole(batch, lamp, basis, 1.0, true)

## Autos aparcados a lo largo de los bordes de la primera avenida: cajas sencillas del mismo lote.
func _parked_cars(route, batch: RefCounted, side: float, first: float, last: float, rng: RandomNumberGenerator) -> void:
	var paints := [Color("c8473c"), Color("2f6fa5"), Color("e8e4d8"), Color("3f8a5c"), Color("464c52")]
	var s := first + 3.0
	while s < last - 4.0:
		if rng.randf() < 0.85:
			var lateral := side * (float(AISLES[0]) - 4.3 + (1.0 if rng.randf() < 0.5 else 0.0) * 8.6)
			var center: Vector3 = route.land_point(s + 2.1, lateral)
			center.y = route.scenery_height(s + 2.1, lateral) + 0.7
			var basis := Basis.looking_at(route.road_forward(s + 2.1))
			batch.box(center, Vector3(1.8, 1.0, 4.2), paints[rng.randi_range(0, paints.size() - 1)], basis)
			batch.box(center + Vector3.UP * 0.75, Vector3(1.5, 0.6, 2.2), Color("465f68"), basis, true)
		s += 6.5

## Dos vallas publicitarias genéricas junto a la entrada de la ciudad (sin marcas).
func _billboards(route, batch: RefCounted, first: float, last: float) -> void:
	var lateral := -float(AISLES[0])
	for offset: float in [first + 4.0, minf(last - 4.0, first + 22.0)]:
		var at: Vector3 = route.land_point(offset, lateral)
		at.y = route.scenery_height(offset, lateral)
		var basis := Basis.looking_at(route.road_forward(offset))
		batch.box(at + Vector3.UP * 4.2, Vector3(0.3, 2.4, 6.0), Color("2f4f6b"), basis)
		batch.box(at + Vector3.UP * 4.2 + basis * Vector3(0, 0, -3.02), Vector3(0.12, 2.4, 0.04), Color("e9e3d2"), basis, true)
		batch.box(at + Vector3.UP * 2.1, Vector3(0.14, 4.2, 0.14), Color("5d5f5a"), basis, true)
		batch.sign("TIENDA", at + Vector3.UP * 4.2 + basis * Vector3(0.2, 0, 0), basis, 0.9, Color("fff1ce"))

## Puente peatonal de hormigón sobre la avenida, con dos escaleras; una cada ~400 m.
func _overpass(route, batch: RefCounted, side: float, offset: float) -> void:
	var lateral := side * (float(AISLES[0]) + 1.0)
	var at: Vector3 = route.land_point(offset, lateral)
	at.y = route.scenery_height(offset, lateral)
	var basis := Basis.looking_at(route.road_forward(offset))
	var deck := Color("b8b2a6")
	# Tablero: 16 m de lado a lado de la avenida y 2,4 m a lo largo de la calzada.
	batch.box(at + Vector3.UP * 6.2, Vector3(16.0, 0.4, 2.4), deck, basis)
	for end: float in [-7.0, 7.0]:
		var pillar := at + basis.x * end
		batch.box(pillar + Vector3.UP * 3.0, Vector3(0.6, 6.0, 0.6), deck, basis)
		batch.box(pillar + Vector3.UP * 2.0 + basis.z * 1.6, Vector3(0.8, 4.0, 2.4), deck.darkened(0.08), basis, true)

## Rotonda en el cruce de la primera avenida con la calle transversal ancha del centro: isla
## de césped con borde de hormigón y cuatro árboles. Solo geometría por lotes, sin luces.
func _roundabout(route, batch: RefCounted, side: float, offset: float) -> void:
	var lateral := side * float(AISLES[0])
	var at: Vector3 = route.land_point(offset, lateral)
	at.y = route.scenery_height(offset, lateral)
	batch.add("cylinder", Transform3D(Basis.from_scale(Vector3(6.2, 0.14, 6.2)), at + Vector3.UP * 0.14), Color("aeb0a0"))
	batch.add("cylinder", Transform3D(Basis.from_scale(Vector3(4.6, 0.22, 4.6)), at + Vector3.UP * 0.2), Color("7a9a5a"))
	for i in 4:
		var angle := float(i) * TAU * 0.25 + 0.4
		var tree_at := at + Vector3(cos(angle) * 2.3, 0.3, sin(angle) * 2.3)
		Trees.tree(batch, tree_at, 4.2, profile, i * 37 + int(offset))
	# Plazoleta: dos bancos y un árbol junto a la rotonda.
	var bench_basis := Basis.looking_at(route.road_forward(offset))
	Facades.bench(batch, at + bench_basis * Vector3(0.0, 0.0, 8.5), bench_basis)
	Facades.bench(batch, at + bench_basis * Vector3(0.0, 0.0, -8.5), bench_basis.rotated(Vector3.UP, PI))
	Trees.tree(batch, at + bench_basis * Vector3(6.5, 0.0, 0.0), 4.4, profile, int(offset) * 5)
	# Semáforo fijo en dos esquinas del cruce (sin lógica de cambio): la luz verde va con material emisivo.
	var basis := Basis.looking_at(route.road_forward(offset))
	for corner: Vector2 in [Vector2(-7.0, -6.0), Vector2(7.0, 6.0)]:
		var pole: Vector3 = route.land_point(offset + corner.x, lateral + corner.y * side)
		pole.y = route.scenery_height(offset + corner.x, lateral + corner.y * side)
		_traffic_light(batch, pole, basis)

## Poste con caja de tres luces; solo la verde es emisiva (material compartido del lote).
func _traffic_light(batch, at: Vector3, basis: Basis) -> void:
	batch.box(at + Vector3.UP * 2.6, Vector3(0.18, 5.2, 0.18), Color("5d5f5a"), basis, true)
	batch.box(at + Vector3.UP * 5.0, Vector3(0.72, 1.85, 0.5), Color("2b2e30"), basis)
	var lamps := [Color("c8473c"), Color("e0a82e"), Color("3f8a5c")]
	for i in 3:
		var lit := i == 2
		var tone: Color = SceneryBatch.finish(lamps[i], SceneryBatch.GLOW) if lit else lamps[i].darkened(0.6)
		batch.box(at + basis * Vector3(0.0, 0.0, -0.27) + Vector3.UP * (5.6 - i * 0.6), Vector3(0.5, 0.46, 0.05),
			tone, basis, true)

## Mercado en el centro: cuatro puestos con toldos de colores sobre una losa de hormigón.
func _market(route, batch: RefCounted, center: float, axis: float, width: float, depth: float, basis: Basis) -> void:
	var at: Vector3 = route.land_point(center, axis)
	at.y = route.scenery_height(center, axis) + 0.1
	batch.box(at + Vector3.UP * 0.05, Vector3(width - 1.0, 0.1, depth - 1.0), Color("b9b3a4"), basis)
	var canopies := [Color("c8473c"), Color("e0a82e"), Color("3f8a5c"), Color("2f6fa5")]
	for i in 4:
		var offset := Vector3((float(i % 2) - 0.5) * 6.4, 0.0, (float(i / 2) - 0.5) * 7.0)
		var stall := at + basis * offset
		batch.box(stall + Vector3.UP * 0.5, Vector3(2.4, 1.0, 1.8), Color("8c6a47"), basis)
		for corner: Vector2 in [Vector2(-1.1, -0.8), Vector2(1.1, -0.8), Vector2(-1.1, 0.8), Vector2(1.1, 0.8)]:
			batch.box(stall + basis * Vector3(corner.x, 1.4, corner.y), Vector3(0.1, 2.8, 0.1), Color("5d5f5a"), basis)
		batch.box(stall + Vector3.UP * 2.9, Vector3(3.0, 0.12, 2.6), canopies[i], basis, true)

## Color del departamento por edificio: la capital tiene dos tintes de su paleta andina.
func _tint(rng: RandomNumberGenerator) -> Color:
	match profile:
		1:
			# Altiplano: la mitad de los edificios sin tinte (muro de adobe o ladrillo visto).
			if rng.randf() < 0.5:
				return Color.WHITE
			return Facades.ALTIPLANO_TINTS[rng.randi_range(0, Facades.ALTIPLANO_TINTS.size() - 1)]
		0:
			return Facades.VALLEY_TINTS[rng.randi_range(0, Facades.VALLEY_TINTS.size() - 1)]
	return Facades.ANDEAN_TINTS[rng.randi_range(0, Facades.ANDEAN_TINTS.size() - 1)]

## Suelo de la parcela entre manzanas: se ve como tierra o ripio, no como césped.
## La losa de la parcela sigue la ladera: su cara superior queda plana, a 0,1 m sobre la esquina más baja,
## y el lado cuesta arriba se entierra. Así no flota sobre el relieve.
func _parcel_ground(route, batch: RefCounted, center: float, axis: float, width: float, depth: float, basis: Basis, force := false) -> void:
	var w := width - 0.2
	var d := depth - 0.2
	var lowest := INF
	var highest := -INF
	# Cuatro esquinas: basta para el desnivel de la parcela.
	for along: float in [-d * 0.5, d * 0.5]:
		for across: float in [-w * 0.5, w * 0.5]:
			var height: float = _height(route, center + along, axis + across)
			lowest = minf(lowest, height)
			highest = maxf(highest, height)
	# Desnivel mayor de 0,5 m dentro de la parcela: no se pone losa (queda el terreno).
	if highest - lowest > 0.5 and not force:
		return
	var top := lowest + 0.1
	var bottom := highest - 0.4
	var mid: Vector3 = route.land_point(center, axis)
	mid.y = (top + bottom) * 0.5
	batch.box(mid, Vector3(w, top - bottom, d), Color(PARCEL_TONES[profile]), basis)

## Acera de hormigón entre la calzada y la fachada de la carretera urbana.
func _sidewalk(route, batch: RefCounted, side: float, first: float, last: float) -> void:
	var center := (first + last) * 0.5
	var lateral := side * 6.5
	var at: Vector3 = route.land_point(center, lateral)
	at.y = route.scenery_height(center, lateral) + 0.07
	var basis := Basis.looking_at(route.road_forward(center))
	batch.box(at, Vector3(1.8, 0.14, last - first), SIDEWALK, basis)
	# Arbolitos en la acera (cada ~22 m) y poste con letrero de tienda (cada ~30 m).
	var t := first + 6.0
	while t < last - 4.0:
		var tree_at: Vector3 = route.land_point(t, lateral)
		tree_at.y = route.scenery_height(t, lateral)
		Trees.tree(batch, tree_at, 3.6, profile, int(t) * 7 + int(side))
		t += 22.0
	var pole_s := first + 15.0
	while pole_s < last - 4.0:
		var post: Vector3 = route.land_point(pole_s, side * 8.2)
		post.y = route.scenery_height(pole_s, side * 8.2)
		var post_basis := Basis.looking_at(route.road_forward(pole_s))
		batch.box(post + Vector3.UP * 3.0, Vector3(0.14, 6.0, 0.14), Color("8d8b82"), post_basis, true)
		batch.box(post + Vector3.UP * 5.6, Vector3(2.4, 0.9, 0.12), Color("2f4f6b"), post_basis)
		batch.sign("TIENDA", post + Vector3.UP * 5.6 + post_basis * Vector3(0, 0, -0.1), post_basis, 0.6, Color("fff1ce"))
		pole_s += 30.0
	# Oriente: palmeras en la acera, cada 16 m.
	if profile == 2:
		var s := first + 8.0
		while s < last - 4.0:
			var palm: Vector3 = route.land_point(s, lateral)
			palm.y = route.scenery_height(s, lateral)
			Trees.tree(batch, palm, 7.0, profile, int(s) * 13 + int(side))
			s += 16.0

## Fachada continua de comercios a lo largo de la carretera (planta baja con toldo y letrero).
## Altura: 2–5 pisos en la periferia y 6–12 en el centro de las capitales grandes.
func _frontage(route, batch: RefCounted, row: int, side: float, first: float, last: float,
		rng: RandomNumberGenerator) -> void:
	var downtown := absf(row - (rows.size() - 1) * 0.5) < 2.4
	var tower_district := downtown and BIG_CITIES.has(town)
	var along := first
	while along + 8.5 <= last:
		var length := rng.randf_range(8.5, 11.0)
		if along + length > last:
			break
		var deep := rng.randf_range(6.5, 8.0)
		var lateral := side * (8.6 + deep * 0.5)
		var center := along + length * 0.5
		var toward: Vector3 = route.land_point(center, 0.0) - route.land_point(center, lateral)
		toward.y = 0.0
		var basis := Basis.looking_at(toward.normalized(), Vector3.UP)
		var at := _foundation(route, batch, center, lateral, length, deep, basis, SIDEWALK)
		# Oriente: casas bajas con galería en parte de la fachada; el resto son comercios.
		var tower := tower_district and rng.randf() < 0.28
		var low := profile == 2 and not tower and rng.randf() < 0.45
		var floors := rng.randi_range(8, 14) if tower else (rng.randi_range(1, 2) if low else rng.randi_range(2, 5))
		if tower:
			Facades.tower(batch, at, basis, length - 0.4, deep, floors, rng)
		else:
			Facades.building(batch, at, basis, length - 0.4, deep, floors, rng, profile, not low, false, rng.randf() < 0.35, true,
				_tint(rng))
		if low:
			Facades.gallery(batch, at, basis, length - 0.4, deep)
		along += length + 0.6

func _utility_lines(route, batch: RefCounted, row: int, side: float, first: float, last: float, basis: Basis) -> void:
	for i in AISLES.size():
		if side > 0.0 and first < _yard_end and i <= 2:
			continue
		var half := _aisle_half(i)
		var axis: float = AISLES[i]
		var toward := side
		var edge_x := side * (axis - half - 0.62)
		var a: Vector3 = route.land_point(first + 1.6, edge_x)
		var b: Vector3 = route.land_point(last - 1.6, edge_x)
		a.y = road_height(route, first + 1.6, edge_x) + 0.02
		b.y = road_height(route, last - 1.6, edge_x) + 0.02
		Facades.pole(batch, a, basis, toward, i % 2 == 0)
		Facades.pole(batch, b, basis, toward, i % 2 == 0)
		for lift: float in [7.7, 7.25]:
			Facades.wire(batch, a + Vector3.UP * lift, b + Vector3.UP * lift)
		if row < rows.size() - 2:
			var next_s := last + 2.0 * _cross_half(row + 1) + 1.6
			var c: Vector3 = route.land_point(next_s, edge_x)
			c.y = road_height(route, next_s, edge_x) + 0.02
			for lift: float in [7.7, 7.25]:
				Facades.wire(batch, b + Vector3.UP * lift, c + Vector3.UP * lift)
		# Bordillos de las dos aceras de la avenida.
		for edge: float in [-1.0, 1.0]:
			var curb_x := side * (axis + edge * half)
			var from: Vector3 = route.land_point(first + 0.2, curb_x)
			var to: Vector3 = route.land_point(last - 0.2, curb_x)
			from.y = road_height(route, first + 0.2, curb_x) + 0.05
			to.y = road_height(route, last - 0.2, curb_x) + 0.05
			Facades.curb(batch, from, to)

const RETAINING_TONE := Color("7d6f5e")

func _foundation(route, batch: RefCounted, offset: float, lateral: float, width: float,
		depth: float, basis: Basis, tone: Color) -> Vector3:
	var highest := -INF
	var lowest := INF
	for along: float in [-depth * 0.5, 0.0, depth * 0.5]:
		var height: float = _height(route, offset + along, lateral)
		highest = maxf(highest, height)
		lowest = minf(lowest, height)
	var at: Vector3 = route.land_point(offset, lateral)
	at.y = highest + 0.24
	var support := at.y - lowest + 0.31
	# Zócalo alto en ladera: se pinta como muro de contención de tierra y piedra, no como cajas blancas.
	var wall_tone := tone if support <= 1.2 else RETAINING_TONE
	if support <= 2.2:
		batch.box(at - Vector3.UP * support * 0.5, Vector3(width, support, depth), wall_tone, basis)
	else:
		# Bancal: dos escalones (el superior, retranqueado 0,6 m) con la misma malla y el mismo material.
		var low := support * 0.5
		batch.box(at - Vector3.UP * (support - low * 0.5), Vector3(width, low, depth), wall_tone, basis)
		batch.box(at - Vector3.UP * (support * 0.5 + low * 0.25) + Vector3.UP * 0.0, Vector3(width - 1.2, support - low, depth - 1.2), wall_tone, basis)
	return at

func _plaza(batch: RefCounted, at: Vector3, basis: Basis) -> void:
	for angle in 4:
		var around := basis.rotated(Vector3.UP, angle * PI * 0.5)
		Facades.bench(batch, at + around * Vector3(0, 0.2, -3.55), around.rotated(Vector3.UP, PI))
		Facades.pole(batch, at + around * Vector3(3.4, 0.2, -3.4), around, 1.0, true)
	batch.box(at + basis * Vector3(0, 0.30, 0), Vector3(5.6, 0.1, 5.6), Color("b9a98f"), basis, true)
	batch.box(at + Vector3.UP * 0.1, Vector3(5.0, 0.20, 5.0), Color("d1c3ac"), basis)
	if town not in ["La Paz", "Santa Cruz de la Sierra", "Cochabamba", "Potosí", "Oruro", "Sucre", "Tarija"]:
		batch.add("cylinder", Transform3D(Basis.from_scale(Vector3(2.85, 0.47, 2.85)),
			at + Vector3.UP * 0.38), Color("8f9290"))
		batch.add("cylinder", Transform3D(Basis.from_scale(Vector3(2.55, 0.09, 2.55)),
			at + Vector3.UP * 0.64), Color("719fa9"))
	for x: float in [-7.0, 7.0]:
		for z: float in [-6.0, 6.0]:
			var planter: Vector3 = at + basis * Vector3(x, 0.22, z)
			batch.box(planter, Vector3(3.9, 0.44, 3.9), Color("85876c"), basis)
			Trees.tree(batch, planter + Vector3.UP * 0.18, 4.8, profile, int(x * 60.0 + z * 23.0))
			batch.box(planter + basis * Vector3(0, 0.32, -2.15), Vector3(2.1, 0.14, 0.6),
				Color("aa8160"), basis, true)

func _municipal_hall(batch, at: Vector3, facing: Basis) -> void:
	var wall := Color("d8c4a3") if profile != 2 else Color("d1d4bd")
	var roof := Color("a56f52") if profile == 0 else Color("a49779")
	batch.box(at + Vector3.UP * 2.62, Vector3(13.9, 5.25, 9.9), wall, facing)
	batch.box(at + Vector3.UP * 5.35, Vector3(14.3, 0.32, 10.2), roof, facing)
	batch.box(at + facing * Vector3(0.0, 2.75, -5.61), Vector3(13.0, 0.21, 1.62), roof, facing)
	for x: float in [-6.10, -4.08, -2.02, 0.0, 2.02, 4.08, 6.10]:
		batch.box(at + facing * Vector3(x, 1.39, -6.12), Vector3(0.32, 2.78, 0.33), wall.lightened(0.14), facing)
	for x: float in [-5.00, -3.00, -1.0, 1.0, 3.00, 5.00]:
		batch.box(at + facing * Vector3(x, 4.08, -4.98), Vector3(0.93, 1.31, 0.10), GLASS, facing, true)
	batch.box(at + facing * Vector3(0.0, 5.84, -3.45), Vector3(3.31, 1.02, 2.59), wall, facing)
	batch.add("gable", Transform3D(facing.scaled_local(Vector3(3.61, 0.78, 2.99)),
		at + facing * Vector3(0.0, 6.68, -3.45)), roof)

func _street_lamp(batch: RefCounted, at: Vector3, basis: Basis) -> void:
	batch.box(at + Vector3.UP * 2.73, Vector3(0.095, 5.48, 0.095), Color("6a716c"), basis, true)
	batch.box(at + basis * Vector3(0, 5.42, -0.55), Vector3(0.11, 0.10, 1.13), Color("6a716c"), basis, true)
	batch.box(at + basis * Vector3(0, 5.38, -1.0), Vector3(0.34, 0.15, 0.56), Color("ede0a9"), basis, true)

## Siluetas de monumentos en la plaza central, agrupadas con la arquitectura de la página.
## Se mantienen dentro de la parcela reservada y no introducen colisiones en las calles.
func _city_monument(batch: SceneryBatch, at: Vector3, basis: Basis) -> void:
	var stone := Color("ded7c3")
	match town:
		"Santa Cruz de la Sierra":
			Monuments.cristo_redentor(batch, at + Vector3.UP * 0.3, basis)
		"Cochabamba":
			# Cristo de la Concordia sobre su pedestal y un pequeño cerro ajardinado.
			batch.add("cone", Transform3D(basis.scaled_local(Vector3(5.2, 3.0, 5.2)), at + Vector3.UP * 1.7), Color("82966b"))
			batch.box(at + Vector3.UP * 3.6, Vector3(2.6, 1.4, 2.6), stone, basis)
			_statue(batch, at + Vector3.UP * 4.3, basis, stone, false)
		"Oruro":
			# Manto triangular y corona de la Virgen del Socavón.
			batch.box(at + Vector3.UP * 1.6, Vector3(3.4, 2.0, 3.4), stone, basis)
			batch.add("cone", Transform3D(basis.scaled_local(Vector3(4.0, 8.0, 2.8)), at + Vector3.UP * 6.5), Color("e4ded0"))
			batch.add("round", Transform3D(basis.scaled_local(Vector3(1.1, 1.3, 1.1)), at + Vector3.UP * 10.5), stone)
			batch.add("cylinder", Transform3D(basis.scaled_local(Vector3(1.5, 0.45, 1.5)), at + Vector3.UP * 11.3), Color("c7a758"))
		"La Paz":
			# Plaza Murillo: monumento de piedra con la estatua del prócer.
			batch.box(at + Vector3.UP * 1.8, Vector3(2.5, 2.4, 2.5), stone, basis)
			_statue(batch, at + Vector3.UP * 3.0, basis, Color("807b67"), true)
		"Potosí":
			# Cerro Rico, escala de maqueta en la plaza.
			batch.add("cone", Transform3D(basis.scaled_local(Vector3(6.0, 7.0, 6.0)), at + Vector3.UP * 4.1), Color("aa6950"))
		"Sucre", "Tarija":
			# Monumento cívico en piedra y bronce para la plaza colonial.
			batch.box(at + Vector3.UP * 1.8, Vector3(2.5, 2.4, 2.5), stone, basis)
			_statue(batch, at + Vector3.UP * 3.0, basis, Color("807b67"), true)

func _statue(batch: SceneryBatch, at: Vector3, basis: Basis, tone: Color, arms_down: bool) -> void:
	batch.add("cone", Transform3D(basis.scaled_local(Vector3(2.1, 3.5, 1.25)), at + Vector3.UP * 1.75), tone)
	batch.box(at + basis * Vector3(0, 3.35, 0), Vector3(1.25, 1.5, 0.85), tone, basis)
	batch.add("round", Transform3D(basis.scaled_local(Vector3(1.25, 1.35, 1.15)), at + Vector3.UP * 5.05), tone)
	if arms_down:
		for x: float in [-0.9, 0.9]:
			batch.box(at + basis * Vector3(x, 2.4, 0), Vector3(0.45, 3.1, 0.5), tone, basis)
	else:
		for side: float in [-1.0, 1.0]:
			var arm_basis := basis.rotated(basis.z, side * 0.12)
			batch.box(at + basis * Vector3(side * 1.75, 3.7, 0), Vector3(2.5, 0.55, 0.65), tone, arm_basis)
			batch.add("round", Transform3D(basis.scaled_local(Vector3(0.5, 0.55, 0.55)), at + basis * Vector3(side * 3.0, 3.85, 0)), tone)

## Cerros y monumentos grandes de cada capital, en el lote del horizonte de la página que contiene el centro.
func _landmarks(route, city: Node3D, _sky: SceneryBatch, page_start: float, page_end: float) -> void:
	var middle := (rows.size() - 1) / 2
	var center := rows[middle]
	if center < page_start or center >= page_end:
		return
	var basis := Basis.looking_at(route.road_forward(center))
	var sky := SceneryBatch.new()
	match town:
		"Cochabamba":
			var at := _ground(route, center - 60.0, -250.0)
			Monuments.hill(sky, at, basis, 130.0, 100.0, Color("7d9a58"), Color("7d9a58"))
			Monuments.cristo_concordia(sky, at + Vector3.UP * 80.0, Basis.looking_at(route.land_point(center, 0.0) - at), 5.0)
		"Oruro":
			var at := _ground(route, center - 40.0, -240.0)
			Monuments.hill(sky, at, basis, 120.0, 85.0, Color("a58c6a"), Color("a58c6a"))
			Monuments.virgen_socavon(sky, at + Vector3.UP * 66.0, Basis.looking_at(route.land_point(center, 0.0) - at), 4.5)
		"Potosí":
			var at := _ground(route, center + 120.0, 520.0)
			Monuments.hill(sky, at, basis, 260.0, 330.0, Color("a8654a"), Color("a8654a"))
		"La Paz":
			var at := _ground(route, center + 400.0, 1250.0)
			Monuments.hill(sky, at, basis, 700.0, 900.0, Color("736b61"), Color("f4f6f8"))
			Monuments.hill(sky, _ground(route, center + 1100.0, 1700.0), basis, 520.0, 620.0, Color("7a7167"), Color("eef1f4"))
	sky.emit(city, "Cerros", false, 0.0, 3200.0, 0.0)

func _ground(route, offset: float, lateral: float) -> Vector3:
	var at: Vector3 = route.land_point(offset, lateral)
	at.y = route.scenery_height(offset, lateral)
	return at
