extends RefCounted
## Compact mountain, valley and lowland villages on the west side of the national route.

const SceneryBatch = preload("res://games/french-truck/world/scenery_batch.gd")
const Streets = preload("res://games/french-truck/world/settlement_surface.gd")
const Trees = preload("res://games/french-truck/world/regional_plants.gd")
const People = preload("res://games/french-truck/world/settlement_people.gd")
const Facades = preload("res://games/french-truck/world/settlement_facades.gd")
const Monuments = preload("res://games/french-truck/world/bolivian_monuments.gd")
const ROAD_SHADER = preload("res://games/french-truck/world/rural_road.gdshader")
const AISLES := [16.0, 46.0, 76.0, 106.0]
const STREET_HALF := 3.4
const WOOD := Color("78553e")
const TILE := [Color("a4553b"), Color("807e75"), Color("a9683c")]
const PALETTES := [
	[Color("e0c6a3"), Color("d3ad87"), Color("ebd5b5"), Color("c49774")],
	[Color("bb8b69"), Color("ab6750"), Color("d1b08b"), Color("c4a17e")],
	[Color("e7d8bd"), Color("c8b79e"), Color("e9c8a7"), Color("c6d4c3")],
]
const DIRT := [Color("a58361"), Color("9b886e"), Color("b47753")]
const COBBLE := [Color("8e8476"), Color("807d78"), Color("9d826d")]
const CLADDING := Color("aaa28e")
## Un lote en mas de esta pendiente (desnivel / ancho) o a mas de estos metros sobre la carretera queda sin casa.
const MAX_LOT_SLOPE := 0.30
const MAX_LOT_RISE := 9.0

static var _road_materials: Dictionary = {}

var town: String
var start: float
var finish: float
var profile: int
var rows: PackedFloat32Array
## Casas y edificios colocados ({s, x, w, d, civic}); la prueba tests/house_probe.gd los mide.
var lots: Array[Dictionary] = []
var _mid: int

func _init(village_name: String, first_s: float, last_s: float, department: String) -> void:
	town = village_name
	start = first_s
	finish = last_s
	var humid_town := town in ["Bermejo", "Villa Tunari", "Coroico", "Caranavi"]
	profile = 2 if humid_town or department in ["Santa Cruz", "Beni", "Pando"] else (
		1 if department in ["La Paz", "Oruro", "Potosí"] else 0)
	var count := clampi(roundi((finish - start) / 30.0), 4, 6)
	_mid = count / 2
	for i in count + 1:
		rows.append(lerpf(start, finish, float(i) / count))

func house_lots() -> Array[Dictionary]:
	return lots

func contains(offset: float, lateral: float) -> bool:
	return offset >= start - 8.0 and offset <= finish + 8.0 and lateral >= -115.0 and lateral <= 0.5

func road_contains(offset: float, lateral: float) -> bool:
	var x := -lateral
	if offset < start - _cross_half(0) or offset > finish + _cross_half(rows.size() - 1):
		return false
	if x < 5.18 or x > float(AISLES[-1]) + STREET_HALF:
		return false
	for aisle: float in AISLES:
		if absf(x - aisle) <= STREET_HALF:
			return true
	for row in rows.size():
		if absf(offset - rows[row]) <= _cross_half(row):
			return x >= _entrance(row)
	return false

func road_height(route, offset: float, lateral: float) -> float:
	return Streets.height(route, offset, lateral)

func page_steps(route, parent: Node3D, page_start: float, page_end: float) -> Array[Callable]:
	var steps: Array[Callable] = []
	if page_end < start - 8.0 or page_start > finish + 8.0:
		return steps
	var village := Node3D.new()
	village.name = "PuebloDe" + town.replace(" ", "").validate_node_name()
	parent.add_child(village)
	var dirt := Streets.surface()
	var cobble := Streets.surface()
	var walks := Streets.surface()
	for i in range(0, AISLES.size(), 2):
		steps.append(_lanes.bind(route, dirt, cobble, page_start, page_end, i, mini(i + 2, AISLES.size())))
	for row in range(0, rows.size(), 2):
		steps.append(_crossings.bind(route, dirt, cobble, page_start, page_end, row, mini(row + 2, rows.size())))
	for row in rows.size() - 1:
		var first := rows[row] + _cross_half(row)
		var last := rows[row + 1] - _cross_half(row + 1)
		if first < page_end and last > page_start:
			steps.append(_block_row.bind(route, village, walks, row, first, last, page_start, page_end))
	if town == "Uyuni":
		steps.append(_train_cemetery.bind(route, village, page_start, page_end))
	steps.append(_finish.bind(village, dirt, cobble, walks))
	return steps

func _cross_half(row: int) -> float:
	return 4.2 if row == _mid else STREET_HALF

func _entrance(row: int) -> float:
	return 5.18 if row in [0, _mid, rows.size() - 1] else float(AISLES[0]) - STREET_HALF

func _lanes(route, dirt: Streets.Buffer, cobble: Streets.Buffer, page_start: float, page_end: float, begin: int, end: int) -> void:
	var first := start - _cross_half(0)
	var last := finish + _cross_half(rows.size() - 1)
	var paved_begin := rows[_mid] - _cross_half(_mid)
	var paved_end := rows[_mid + 1] + _cross_half(_mid + 1)
	for i in range(begin, end):
		var x: float = AISLES[i]
		if i <= 1:
			Streets.strip(route, dirt, x - STREET_HALF, x + STREET_HALF, first, paved_begin, -1.0, page_start, page_end)
			Streets.strip(route, cobble, x - STREET_HALF, x + STREET_HALF, paved_begin, paved_end, -1.0, page_start, page_end)
			Streets.strip(route, dirt, x - STREET_HALF, x + STREET_HALF, paved_end, last, -1.0, page_start, page_end)
		else:
			Streets.strip(route, dirt, x - STREET_HALF, x + STREET_HALF, first, last, -1.0, page_start, page_end)

func _crossings(route, dirt: Streets.Buffer, cobble: Streets.Buffer, page_start: float, page_end: float, begin: int, end: int) -> void:
	for row in range(begin, end):
		var offset := rows[row]
		var half := _cross_half(row)
		var left := _entrance(row)
		for col in AISLES.size():
			var right: float = AISLES[col] - STREET_HALF
			var st := cobble if row in [_mid, _mid + 1] and col <= 1 else dirt
			Streets.strip(route, st, left, right, offset - half, offset + half, -1.0, page_start, page_end)
			left = AISLES[col] + STREET_HALF

func _block_row(route, village: Node3D, walks: Streets.Buffer, row: int, first: float, last: float,
		page_start: float, page_end: float) -> void:
	for col in AISLES.size() - 1:
		var lane: float = AISLES[col] + STREET_HALF
		Streets.strip(route, walks, lane, lane + 1.16, first + 0.18, last - 0.18, -1.0, page_start, page_end, 0.017)
		lane = AISLES[col + 1] - STREET_HALF
		Streets.strip(route, walks, lane - 1.16, lane, first + 0.18, last - 0.18, -1.0, page_start, page_end, 0.017)
	var center := (first + last) * 0.5
	if center < page_start or center >= page_end:
		return
	var batch := SceneryBatch.new()
	var homes := Node3D.new()
	homes.name = "Casas" + str(row)
	village.add_child(homes)
	var rng := RandomNumberGenerator.new()
	rng.seed = town.hash() + row * 773
	var forward: Vector3 = route.road_forward(center)
	var facing := Basis.looking_at(forward)
	for col in AISLES.size() - 1:
		var inner: float = AISLES[col] + STREET_HALF + 1.75
		var outer: float = AISLES[col + 1] - STREET_HALF - 1.75
		var x := -(inner + outer) * 0.5
		var width := outer - inner
		var depth := last - first - 2.0
		var role := _landmark(row, col)
		if role == "CanchaFin":
			continue
		if role == "Cancha":
			# La cancha ocupa esta manzana, la calle cruzada y la manzana siguiente (~20 x 35 m).
			var span_center := (rows[row] + rows[row + 1]) * 0.5
			var span := rows[row + 1] - rows[row] + 2.0 * _cross_half(row)
			_civic_lot(route, village, span_center, x, width, span, role, facing)
			continue
		if not role.is_empty():
			_civic_lot(route, village, center, x, width, depth, role, facing)
			continue
		_homes(route, batch, rng, first, last, inner, outer, facing, abs(row - _mid) <= 1)
	_pole_line(route, batch, row, first, last, facing)
	if row in [0, _mid, rows.size() - 2]:
		var lamp := _on_ground(route, center, -float(AISLES[0]) - STREET_HALF - 1.47)
		_rustic_lamp(batch, lamp, facing)
		var paths: Array[Dictionary] = [{"from": _on_walk(route, first + 2.0, -19.98),
			"to": _on_walk(route, last - 2.0, -19.98)}]
		var people := People.new()
		homes.add_child(people)
		people.build(paths, rng.randi())
	batch.emit(homes, "Viviendas", not route.fluid, 100.0 if route.fluid else 135.0)

func _pole_line(route, batch, row: int, first: float, last: float, facing: Basis) -> void:
	var x := -(float(AISLES[0]) - STREET_HALF - 0.6)
	var a := _on_walk(route, first + 1.6, x)
	var b := _on_walk(route, last - 1.6, x)
	Facades.pole(batch, a, facing, -1.0, row % 2 == 0)
	Facades.pole(batch, b, facing, -1.0, row % 2 == 1)
	for lift: float in [7.7, 7.25]:
		Facades.wire(batch, a + Vector3.UP * lift, b + Vector3.UP * lift)
		if row < rows.size() - 2:
			var next_s := last + 2.0 * _cross_half(row + 1) + 1.6
			Facades.wire(batch, b + Vector3.UP * lift, _on_walk(route, next_s, x) + Vector3.UP * lift)

func _landmark(row: int, col: int) -> String:
	if row == _mid and col == 0:
		return "PlazaPrincipal"
	if row == _mid and col == 1:
		return "Iglesia"
	if row == _mid - 1 and col == 0:
		return "Cooperativa"
	if row == _mid + 1 and col == 1:
		return "Escuela"
	if row == rows.size() - 2 and col == 2:
		return "Cementerio"
	if row == _mid - 2 and col == 2 and _mid >= 2:
		return "Cancha"
	if row == _mid - 1 and col == 2 and _mid >= 2:
		return "CanchaFin"
	if row == rows.size() - 2 and col == 0:
		return "Corral"
	return ""

## Manzana compacta: casas pegadas por las dos calles transversales, patios cerrados con muros de adobe
## entre vecinos y un muro trasero al centro. Los lotes en pendiente o en agua se dejan vacios.
func _homes(route, batch, rng: RandomNumberGenerator, first: float, last: float,
		inner: float, outer: float, street_facing: Basis, downtown: bool) -> void:
	var block_depth := last - first
	var frontage := outer - inner
	var slots := 3 if frontage >= 17.0 else 2
	var center := (first + last) * 0.5
	var wall_tone := SceneryBatch.finish(PALETTES[profile][1].darkened(0.12), SceneryBatch.PLASTER)
	var any := false
	for edge in 2:
		var offset := lerpf(first, last, 0.22 if edge == 0 else 0.78)
		var facing := street_facing.rotated(Vector3.UP, PI) if edge == 0 else street_facing
		var built: Array[bool] = []
		var depth_used := 0.0
		for col in slots:
			var x := -lerpf(inner, outer, (float(col) + 0.5) / slots)
			var w := minf(frontage / slots - 0.5, rng.randf_range(5.6, 7.2))
			var d := minf(block_depth * 0.36, rng.randf_range(5.0, 6.4))
			if not buildable(route, offset, x, w + 0.4, d + 1.06):
				built.append(false)
				continue
			built.append(true)
			any = true
			depth_used = maxf(depth_used, d)
			lots.append({"s": offset, "x": x, "w": w, "d": d, "civic": false})
			var at := _lot(route, batch, offset, x, w + 0.4, d + 1.06, facing, PALETTES[profile][0].darkened(0.25))
			_house(batch, at, facing, w, d, rng, downtown)
			if rng.randf() < (0.4 if profile == 1 else 0.7):
				var tree_s := lerpf(offset, center, 0.68)
				Trees.tree(batch, _on_ground(route, tree_s, x + w * 0.2), rng.randf_range(2.8, 4.0), profile, rng.randi())
		# Muros medianeros desde el fondo de cada casa hasta el muro trasero del centro.
		var from_s := offset + (depth_used * 0.5 + 0.3) * (1.0 if edge == 0 else -1.0)
		for k in slots + 1:
			var left_ok: bool = k > 0 and built[k - 1]
			var right_ok: bool = k < slots and built[k]
			if not (left_ok or right_ok):
				continue
			var wx := -lerpf(inner, outer, float(k) / slots)
			_wall(route, batch, from_s, center, wx, street_facing, wall_tone)
	if any:
		# Muro trasero compartido de los patios, con un hueco de portón.
		var gap := rng.randf_range(0.3, 0.7)
		var width := frontage
		var ground := _on_ground(route, center, -inner - width * 0.5).y
		for part in 2:
			var from_x := -inner - width * (0.0 if part == 0 else gap + 0.14)
			var to_x := -inner - width * (gap if part == 0 else 1.0)
			var mid := (from_x + to_x) * 0.5
			var at := _on_ground(route, center, mid)
			batch.box(Vector3(at.x, ground + 0.62, at.z), Vector3(absf(to_x - from_x), 1.9, 0.26),
				wall_tone, street_facing)

func _wall(route, batch, from_s: float, to_s: float, x: float, facing: Basis, tone: Color) -> void:
	var length := absf(to_s - from_s)
	if length < 0.8:
		return
	var at := _on_ground(route, (from_s + to_s) * 0.5, x)
	batch.box(at + Vector3.UP * 0.55, Vector3(0.22, 1.7, length), tone, facing)

## Terreno apto para una casa: pendiente suave, fuera del agua y sin barrancos junto a la carretera.
static func buildable(route, offset: float, lateral: float, width: float, depth: float) -> bool:
	var high := -INF
	var low := INF
	var ground: float = route.scenery_height(offset, lateral)
	high = ground
	low = ground
	for dx: float in [-width * 0.5, width * 0.5]:
		for ds: float in [-depth * 0.5, depth * 0.5]:
			var y: float = route.scenery_height(offset + ds, lateral + dx)
			high = maxf(high, y)
			low = minf(low, y)
	if (high - low) / maxf(width, depth) > MAX_LOT_SLOPE:
		return false
	if route.biomes.flooded(route, offset, lateral, ground):
		return false
	return absf(ground - route.elevation(offset)) <= MAX_LOT_RISE

func _house(batch, at: Vector3, facing: Basis, w: float, d: float, rng: RandomNumberGenerator, downtown: bool) -> void:
	var tall := rng.randf() < (0.36 if downtown else 0.16)
	var shop := downtown and rng.randf() < 0.34
	Facades.building(batch, at, facing, w, d, 2 if tall or shop and rng.randf() < 0.4 else 1, rng, profile, shop, false)
	# Trópico: galería de madera delante de la casa.
	if profile == 2 and not shop:
		Facades.gallery(batch, at, facing, w, d)

func _civic_lot(route, village: Node3D, offset: float, lateral: float, width: float,
		depth: float, role: String, facing: Basis) -> void:
	var batch := SceneryBatch.new()
	var site := Node3D.new()
	site.name = role
	village.add_child(site)
	lots.append({"s": offset, "x": lateral, "w": width, "d": depth, "civic": true})
	var at := _lot(route, batch, offset, lateral, width, depth, facing, CLADDING)
	match role:
		"PlazaPrincipal":
			_plaza(batch, at, facing)
			var paths: Array[Dictionary] = [{"from": at + Vector3(-3.4, 0.02, 4.1), "to": at + Vector3(3.4, 0.02, 4.1)},
				{"from": at + Vector3(2.4, 0.02, -3.7), "to": at + Vector3(2.4, 0.02, -3.7)}]
			var people := People.new()
			site.add_child(people)
			people.build(paths, town.hash() + 76)
		"Iglesia":
			var toward: Vector3 = route.land_point(offset, 0.0) - at
			toward.y = 0.0
			_church(site, batch, at, Basis.looking_at(toward.normalized()))
		"Cooperativa":
			_civic_building(site, batch, at, facing, "COOPERATIVA", Color("c0c4a7"), false)
		"Escuela":
			_civic_building(site, batch, at, facing, "ESCUELA", Color("e0c58f"), true)
		"Cementerio":
			_cemetery(batch, at, facing, width, depth)
		"Cancha":
			_football(batch, at, facing, width, depth)
		"Corral":
			_corral(batch, at, facing, width, depth)
	batch.emit(site, role, not route.fluid, 150.0)

## Cancha de tierra con líneas blancas y arcos (porterías) en los extremos.
func _football(batch, at: Vector3, facing: Basis, width: float, depth: float) -> void:
	var pitch_w := minf(width * 0.96, 20.0)
	var pitch_d := minf(depth * 0.96, 35.0)
	var line := Color("f2f0e6")
	batch.box(at + Vector3.UP * 0.13, Vector3(pitch_w, 0.1, pitch_d), Color("b29a6a"), facing)
	batch.box(at + Vector3.UP * 0.19, Vector3(pitch_w, 0.02, 0.12), line, facing, true)
	batch.box(at + Vector3.UP * 0.19, Vector3(0.12, 0.02, pitch_d), line, facing, true)
	for z: float in [-1.0, 1.0]:
		var goal := at + facing * Vector3(0, 0, z * (pitch_d * 0.5 - 0.3))
		batch.box(goal + Vector3.UP * 1.1, Vector3(4.0, 0.12, 0.12), line, facing, true)
		for x: float in [-2.0, 2.0]:
			batch.box(goal + facing * Vector3(x, 0.0, 0.0) + Vector3.UP * 0.6, Vector3(0.12, 1.2, 0.12), line, facing, true)

## Corral de madera con animales sencillos: llamas en el altiplano, ovejas en valles, vacas en el trópico.
func _corral(batch, at: Vector3, facing: Basis, width: float, depth: float) -> void:
	var span_x := minf(width * 0.6, 12.0)
	var span_z := minf(depth * 0.5, 10.0)
	var wood := Color("8a6a4b")
	for x: float in [-span_x * 0.5, span_x * 0.5]:
		for z: float in [-span_z * 0.5, span_z * 0.5]:
			batch.box(at + facing * Vector3(x, 0.6, z), Vector3(0.14, 1.2, 0.14), wood, facing, true)
	for height: float in [0.5, 0.95]:
		batch.box(at + facing * Vector3(0, height, -span_z * 0.5), Vector3(span_x, 0.1, 0.1), wood, facing, true)
		batch.box(at + facing * Vector3(0, height, span_z * 0.5), Vector3(span_x, 0.1, 0.1), wood, facing, true)
		batch.box(at + facing * Vector3(-span_x * 0.5, height, 0), Vector3(0.1, 0.1, span_z), wood, facing, true)
		batch.box(at + facing * Vector3(span_x * 0.5, height, 0), Vector3(0.1, 0.1, span_z), wood, facing, true)
	var spots := [Vector3(-2.2, 0, -1.8), Vector3(1.8, 0, -1.2), Vector3(-1.4, 0, 2.0), Vector3(2.4, 0, 2.2)]
	for i in spots.size():
		_animal(batch, at + facing * spots[i], facing, i)

func _animal(batch, at: Vector3, facing: Basis, index: int) -> void:
	var body: Color
	var head: Color
	var legs := 0.8
	if profile == 1:
		body = Color("d6bf8f")
		head = Color("c9b07f")
	elif profile == 0:
		body = Color("f0ede4")
		head = Color("5a4a3a")
		legs = 0.5
	else:
		body = Color("efe8dc")
		head = Color("efe8dc")
		legs = 0.9
	var yaw := Basis(Vector3.UP, float(index) * 0.7) * facing
	batch.box(at + Vector3.UP * (legs + 0.35), Vector3(0.9, 0.7, 1.4), body, yaw)
	for x: float in [-0.3, 0.3]:
		for z: float in [-0.5, 0.5]:
			batch.box(at + yaw * Vector3(x, legs * 0.5, z), Vector3(0.12, legs, 0.12), head, yaw)
	if profile == 1:
		batch.box(at + yaw * Vector3(0, 1.6, -0.6) + Vector3.UP * 0.5, Vector3(0.22, 0.8, 0.22), body, yaw)
		batch.box(at + yaw * Vector3(0, 2.1, -0.75) + Vector3.UP * 0.5, Vector3(0.28, 0.24, 0.34), head, yaw)
	else:
		batch.box(at + yaw * Vector3(0, 1.2, -0.95), Vector3(0.36, 0.36, 0.4), head, yaw)

func _plaza(batch, at: Vector3, facing: Basis) -> void:
	batch.box(at + Vector3(0, 0.13, 0), Vector3(7.2, 0.26, 7.2), Color("ae977d"), facing)
	batch.add("cylinder", Transform3D(Basis.from_scale(Vector3(4.0, 0.50, 4.0)),
		at + Vector3.UP * 0.47), Color("9a967d"))
	batch.add("cylinder", Transform3D(Basis.from_scale(Vector3(3.61, 0.08, 3.61)),
		at + Vector3.UP * 0.74), Color("739b9c"))
	for x: float in [-6.15, 6.15]:
		for z: float in [-4.2, 4.2]:
			var position := at + facing * Vector3(x, 0, z)
			batch.box(position + Vector3.UP * 0.16, Vector3(2.65, 0.32, 2.54), Color("778256"), facing)
			Trees.tree(batch, position + Vector3.UP * 0.31, 4.3, profile, int(x * 88 + z * 27))
			batch.box(position + facing * Vector3(signf(x) * -1.45, 0.41, 0.0),
				Vector3(0.57, 0.27, 1.92), WOOD, facing)
	var flag := at + facing * Vector3(3.1, 0.0, -3.5)
	batch.box(flag + Vector3.UP * 2.75, Vector3(0.11, 5.5, 0.11), Color("656c63"), facing)
	var stripes := [Color("a94937"), Color("e5b846"), Color("5b8254")]
	for i in stripes.size():
		batch.box(flag + facing * Vector3(0.56, 5.13 - i * 0.25, 0), Vector3(1.12, 0.25, 0.07), stripes[i], facing)

func _church(site: Node3D, batch, at: Vector3, facing: Basis) -> void:
	Facades.church(batch, at, facing, profile, 0.92)
	_label(site, "IGLESIA", at + facing * Vector3(0.0, 4.9, -6.9), facing)

func _civic_building(site: Node3D, batch, at: Vector3, facing: Basis, title: String, wall: Color, school: bool) -> void:
	var entry := at + facing * Vector3(0, 0, -3.29 if school else 0.0)
	batch.box(entry + Vector3.UP * 1.80, Vector3(10.6, 3.60, 6.20), SceneryBatch.finish(wall, SceneryBatch.PLASTER), facing)
	batch.add("gable", Transform3D(facing.scaled_local(Vector3(11.1, 1.05, 6.72)),
		entry + Vector3.UP * 4.11), SceneryBatch.finish(TILE[profile], SceneryBatch.TILE))
	for x: float in [-3.83, 3.83]:
		batch.box(entry + facing * Vector3(x, 1.90, -3.15), Vector3(1.75, 1.14, 0.11),
			Color("627676"), facing)
	batch.box(entry + facing * Vector3(0.0, 1.20, -3.19), Vector3(1.40, 2.40, 0.17), WOOD, facing)
	_label(site, title, entry + facing * Vector3(0.0, 2.78, -3.26), facing)
	if school:
		var yard := at + facing * Vector3(0.0, 0.13, 4.18)
		batch.box(yard, Vector3(10.4, 0.26, 6.9), Color("879286"), facing)
		batch.box(yard + Vector3.UP * 0.145, Vector3(0.075, 0.028, 6.90), Color("e2d8c2"), facing)
		for x: float in [-4.58, 4.58]:
			for z: float in [-1.63, 1.63]:
				batch.box(yard + facing * Vector3(x, 0.93, z), Vector3(0.11, 1.86, 0.11),
					Color("e7ddc6"), facing)
			batch.box(yard + facing * Vector3(x, 1.85, 0.0), Vector3(0.11, 0.11, 3.4), Color("e7ddc6"), facing)

func _cemetery(batch, at: Vector3, facing: Basis, width: float, depth: float) -> void:
	for x: float in [-width * 0.43, width * 0.43]:
		batch.box(at + facing * Vector3(x, 0.66, 0), Vector3(0.25, 1.32, depth * 0.89), Color("a69b84"), facing)
	batch.box(at + facing * Vector3(0, 0.66, depth * 0.45), Vector3(width * 0.86, 1.32, 0.25), Color("a69b84"), facing)
	for col in 4:
		for row in 3:
			var x := (float(col) - 1.5) * 2.87
			var z := (float(row) - 1.0) * 3.55
			batch.box(at + facing * Vector3(x, 0.16, z), Vector3(1.52, 0.32, 2.11), Color("87867c"), facing)
			batch.box(at + facing * Vector3(x, 0.63, z + 0.87), Vector3(0.52, 0.82, 0.16), Color("b5ae98"), facing)
	_rustic_lamp(batch, at + facing * Vector3(4.7, 0.04, -depth * 0.34), facing)

func _rustic_lamp(batch, at: Vector3, facing: Basis) -> void:
	batch.box(at + Vector3.UP * 1.98, Vector3(0.19, 4.0, 0.19), WOOD, facing)
	batch.box(at + facing * Vector3(0, 3.80, -0.32), Vector3(0.12, 0.17, 0.82), WOOD, facing)
	batch.box(at + facing * Vector3(0, 3.70, -0.70), Vector3(0.24, 0.21, 0.28), Color("dbcc9b"), facing, true)

func _label(parent: Node3D, title: String, at: Vector3, facing: Basis) -> void:
	var label := Label3D.new()
	label.text = title
	label.font_size = 32
	label.pixel_size = 0.008
	label.outline_size = 2
	label.position = at
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.visibility_range_end = 90.0
	label.basis = facing.rotated(Vector3.UP, PI)
	parent.add_child(label)

func _lot(route, batch, offset: float, lateral: float, width: float, depth: float,
		facing: Basis, material: Color) -> Vector3:
	var high := -INF
	var low := INF
	for x: float in [-width * 0.54, 0.0, width * 0.54]:
		for s: float in [-depth * 0.54, 0.0, depth * 0.54]:
			var y: float = route.scenery_height(offset + s, lateral + x)
			high = maxf(high, y)
			low = minf(low, y)
	var at: Vector3 = route.land_point(offset, lateral)
	at.y = high + 0.15
	var thickness := at.y - low + 0.17
	batch.box(at - Vector3.UP * thickness * 0.5, Vector3(width, thickness, depth), material, facing)
	return at

func _on_ground(route, offset: float, lateral: float) -> Vector3:
	var at: Vector3 = route.land_point(offset, lateral)
	at.y = route.scenery_height(offset, lateral)
	return at

func _on_walk(route, offset: float, lateral: float) -> Vector3:
	var at: Vector3 = route.land_point(offset, lateral)
	at.y = Streets.height(route, offset, lateral) + 0.02
	return at

func _finish(village: Node3D, dirt: Streets.Buffer, cobble: Streets.Buffer, walks: Streets.Buffer) -> void:
	Streets.emit(village, dirt, "CaminosDeTierra", _road_material(false))
	Streets.emit(village, cobble, "CrucesEmpedrados", _road_material(true))
	Streets.emit(village, walks, "Veredas", Streets.material(CLADDING))

func _road_material(cobbled: bool) -> Material:
	var key := profile * 2 + int(cobbled)
	if not _road_materials.has(key):
		var material := ShaderMaterial.new()
		material.shader = ROAD_SHADER
		material.set_shader_parameter("cobbles", cobbled)
		material.set_shader_parameter("road_color", COBBLE[profile] if cobbled else DIRT[profile])
		_road_materials[key] = material
	return _road_materials[key]

## Cementerio de trenes de Uyuni, a unos 150 m al oeste de la carretera, a la altura del centro del pueblo.
func _train_cemetery(route, village: Node3D, page_start: float, page_end: float) -> void:
	var center := rows[_mid]
	if center < page_start or center >= page_end:
		return
	var batch := SceneryBatch.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4217
	var lateral := -134.0
	var at: Vector3 = route.land_point(center, lateral)
	at.y = route.scenery_height(center, lateral)
	var basis := Basis.looking_at(route.road_forward(center))
	for track in 3:
		var track_at: Vector3 = route.land_point(center, lateral - track * 9.0)
		track_at.y = route.scenery_height(center, lateral - track * 9.0)
		Monuments.train_cemetery(batch, track_at, basis, rng)
	batch.emit(village, "CementerioDeTrenes", false, 400.0, 900.0)
