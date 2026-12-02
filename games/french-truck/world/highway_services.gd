extends RefCounted
## Procedural paradores based on the owner's gas station and hotel reference.

const SceneryBatch = preload("res://games/french-truck/world/scenery_batch.gd")
const ParkedTrucks = preload("res://games/french-truck/world/parked_trucks.gd")
const GAS_SHIFT := -27.0
const HOTEL_SHIFT := 26.0
const APRON_HALF_LENGTH := 76.0
const FULL_APRON_HALF_LENGTH := 49.0
const APRON_WIDTH := 18.0
const APRON_LIFT := 0.075
const TRUCK_CLEARANCE := 6.4
const TRUCK_LANE := 12.5

const GAS_NAMES := ["Surtidor rural", "Estación de servicio", "Estación y mercado",
	"Parador vial", "Centro de servicios"]
const HOTEL_NAMES := ["Alojamiento", "Hostal", "Hotel regional", "Gran hotel", "Complejo hotelero"]
const HOTEL_FLOORS := [1, 2, 3, 4, 6]

const ASPHALT := Color("54595a")
const CONCRETE := Color("96948a")
const FLASHING := Color("d9dfdc")
const GLASS := Color("486d78")
const STEEL := Color("3f4650")
const YELLOW := Color("e0ba54")

static var pavement_material: StandardMaterial3D
static var paint_material: StandardMaterial3D
static var walkway_material: StandardMaterial3D

static func apron_edge(center: float, offset: float, road_edge: float) -> float:
	var taper := smoothstep(FULL_APRON_HALF_LENGTH, APRON_HALF_LENGTH, absf(offset - center))
	return lerpf(APRON_WIDTH, road_edge, taper)

static func apron_lift(lateral: float, road_edge: float) -> float:
	return lerpf(0.025, APRON_LIFT, smoothstep(road_edge, road_edge + 2.0, lateral))

## part: -1 builds everything; 0 apron only; 1 gas station only; 2 hotel only (page stages split the work).
func build_page(route, parent: Node3D, center: float, gas_level: int, hotel_level: int,
		page_start: float, page_end: float, part := -1) -> void:
	var start := maxf(page_start, center - APRON_HALF_LENGTH)
	var finish := minf(page_end, center + APRON_HALF_LENGTH)
	if start >= finish:
		return
	if pavement_material == null:
		pavement_material = _material(ASPHALT)
		paint_material = _material(YELLOW)
		walkway_material = _material(Color("a69f91"))
	var root := Node3D.new()
	root.name = "ParadorVial"
	root.set_meta("gas_level", gas_level)
	root.set_meta("hotel_level", hotel_level)
	parent.add_child(root)
	if part == -1 or part == 0:
		_apron(route, root, center, start, finish)
	var palette := _palette(route.department)
	var gas_at := center + GAS_SHIFT
	if (part == -1 or part == 1) and gas_at >= page_start and gas_at < page_end:
		var gas := clampi(gas_level, 1, 5)
		_walkway(route, root, gas_at, 5.0 + gas * 1.65, 32.0 + gas * 2.36, "ExplanadaEstación")
		_gas(route, root, gas_at, gas, palette)
	var hotel_at := center + HOTEL_SHIFT
	if (part == -1 or part == 2) and hotel_at >= page_start and hotel_at < page_end:
		var hotel := clampi(hotel_level, 1, 5)
		_walkway(route, root, hotel_at, 3.7 + hotel * 0.58, 31.0 + hotel * 0.67, "AccesoHotel")
		_hotel(route, root, hotel_at, hotel, palette)

func _apron(route, root: Node3D, center: float, start: float, finish: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := ceili((finish - start) / 4.0)
	for i in count:
		var near := lerpf(start, finish, float(i) / count)
		var far := lerpf(start, finish, float(i + 1) / count)
		var a: float = route.width_at(near)
		var b: float = route.width_at(far)
		var next := a
		var end := b
		for lateral in [2.0, 5.0, 8.0, 11.0, 20.0]:
			var width_a := minf(a + lateral, apron_edge(center, near, a))
			var width_b := minf(b + lateral, apron_edge(center, far, b))
			if width_a > next or width_b > end:
				_quad(st, _pavement_point(route, near, next), _pavement_point(route, near, width_a),
					_pavement_point(route, far, width_b), _pavement_point(route, far, end))
			next = width_a
			end = width_b
	_surface(root, "Apartadero", st, pavement_material)
	var paint := SurfaceTool.new()
	paint.begin(Mesh.PRIMITIVE_TRIANGLES)
	for offset in range(ceili(start / 8.0) * 8, floori(finish) - 3, 8):
		var line := float(offset)
		var width: float = route.width_at(line)
		if apron_edge(center, line, width) < TRUCK_LANE + 2.3:
			continue
		var side := minf(16.4, apron_edge(center, line + 3.0, width) - 0.16)
		_quad(paint, _pavement_point(route, line, side - 0.07, 0.026), _pavement_point(route, line, side + 0.07, 0.026),
			_pavement_point(route, line + 3.0, side + 0.07, 0.026), _pavement_point(route, line + 3.0, side - 0.07, 0.026))
	_surface(root, "GuíaDeBahía", paint, paint_material)

func _walkway(route, root: Node3D, center: float, half_span: float, far_x: float, title: String) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := ceili(half_span * 2.0 / 4.0)
	var split := ceili((far_x - APRON_WIDTH) / 4.0)
	for i in steps:
		var a := lerpf(center - half_span, center + half_span, float(i) / steps)
		var b := lerpf(center - half_span, center + half_span, float(i + 1) / steps)
		for j in split:
			var x0 := lerpf(APRON_WIDTH, far_x, float(j) / split)
			var x1 := lerpf(APRON_WIDTH, far_x, float(j + 1) / split)
			_quad(surface, _walkway_point(route, a, x0), _walkway_point(route, a, x1),
				_walkway_point(route, b, x1), _walkway_point(route, b, x0))
	_surface(root, title, surface, walkway_material)

func _walkway_point(route, offset: float, lateral: float) -> Vector3:
	var point: Vector3 = route.land_point(offset, lateral)
	var terrain: float = route.scenery_height(offset, lateral)
	var blend := smoothstep(APRON_WIDTH, APRON_WIDTH + 5.0, lateral)
	point.y = lerpf(point.y + APRON_LIFT, terrain + 0.085, blend)
	return point

func _pavement_point(route, offset: float, lateral: float, extra := 0.0) -> Vector3:
	var at: Vector3 = route.land_point(offset, lateral)
	at.y += apron_lift(lateral, route.width_at(offset)) + extra
	return at

func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for vertex in [a, d, c, a, c, b]:
		st.set_normal(Vector3.UP)
		st.add_vertex(vertex)

func _surface(parent: Node3D, label: String, st: SurfaceTool, material: StandardMaterial3D) -> void:
	var mesh := st.commit()
	if mesh == null or mesh.get_surface_count() == 0:
		return
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = mesh
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)

func _gas(route, parent: Node3D, offset: float, level: int, palette: Array[Color]) -> void:
	var node := _site(route, parent, offset, 21.7, "GasolineraNv%d" % level)
	var batch := SceneryBatch.new()
	var half_depth := 5.0 + level * 1.65
	var roof_width := 18.6
	var roof_center := -5.25
	# A single-sided canopy leaves the entire slip road free of islands and columns.
	var deck_high := -INF
	for x in [roof_center - roof_width * 0.5, roof_center, roof_center + roof_width * 0.5]:
		for i in 9:
			var z := lerpf(-half_depth, half_depth, float(i) / 8.0)
			var at := node.position + node.basis * Vector3(x, 0.0, z)
			var sample: float = route.progress(at)
			deck_high = maxf(deck_high, route.elevation(sample) + APRON_LIFT - node.position.y)
	var soffit := deck_high + TRUCK_CLEARANCE + 0.26
	node.set_meta("canopy_underside", soffit + node.position.y)
	var fascia := 0.42 + level * 0.12
	# Neutral blue canopy with a white stripe and one white pillar at the outer corner (no logo).
	batch.box(Vector3(roof_center, soffit + fascia * 0.5, 0.0), Vector3(roof_width, fascia, 2.0 * half_depth), Color("1f5fa8"))
	batch.box(Vector3(roof_center, soffit - 0.12, 0.0), Vector3(roof_width, 0.12, 2.0 * half_depth), Color("f2f2ee"))
	batch.box(Vector3(roof_center + roof_width * 0.5 - 0.8, soffit * 0.5, half_depth - 1.2), Vector3(0.5, soffit, 0.5), Color("f2f2ee"))
	batch.box(Vector3(roof_center, soffit + fascia + 0.085, 0.0), Vector3(roof_width + 0.22, 0.17, half_depth * 2.0 + 0.22), FLASHING)
	var glow := SceneryBatch.finish(Color("f3e2a6"), SceneryBatch.GLOW)
	batch.box(Vector3(roof_center - 7.79, soffit + 0.22, 0.0), Vector3(0.1, 0.105, half_depth * 2.0 - 0.3),
		glow, Basis.IDENTITY, true)
	var lamps := 2 + level
	for i in lamps:
		var z := lerpf(-half_depth + 1.6, half_depth - 1.6, float(i) / maxf(1.0, lamps - 1.0))
		for x in [-3.2, 1.2]:
			batch.box(Vector3(x, soffit - 0.03, z), Vector3(1.4, 0.07, 0.55), glow, Basis.IDENTITY, true)
	for step in 6:
		batch.box(Vector3(roof_center - 7.77, soffit + fascia * 0.5, lerpf(-half_depth, half_depth, step / 5.0)),
			Vector3(0.07, fascia * 0.9, 0.5), palette[2], Basis.IDENTITY, true)
	for z in [-half_depth + 1.1, half_depth - 1.1]:
		var at := Vector3(1.2, 0.0, z)
		var grade := _ground(route, node, at)
		batch.box(at + Vector3.UP * ((grade + soffit) * 0.5), Vector3(0.57, soffit - grade, 0.62), FLASHING)
		batch.box(at + Vector3.UP * (grade + 0.38), Vector3(0.88, 0.94, 0.91), YELLOW, Basis.IDENTITY, true)
	var island_depth := 4.7 + level * 0.65
	var island := Vector3(2.1, 0.0, 0.0)
	var island_floor := _foundation(route, node, batch, island, Vector2(3.8, island_depth), 0.10)
	_pump(batch, island + Vector3.UP * island_floor, palette[1], 1.15)

	# Larger stations have visible secondary islands, retail and service blocks
	# behind the truck route. They never reduce its clear width.
	var supplemental: int = [0, 1, 2, 4, 7][level - 1]
	for i in supplemental:
		var island_at := Vector3(7.4 + float(i % 3) * 4.6, 0.0, -4.5 + float(i / 3) * 4.5)
		var floor_y := _foundation(route, node, batch, island_at, Vector2(2.45, 3.3), 0.05)
		_pump(batch, island_at + Vector3.UP * floor_y, palette[1])
	if level >= 2:
		var totem := Vector3(4.2, 0, half_depth + 2.6)
		var totem_floor := _ground(route, node, totem) - 0.15
		var tower := 3.8 + level * 0.83
		batch.box(totem + Vector3.UP * (totem_floor + tower * 0.5), Vector3(1.42, tower, 1.1), STEEL)
		batch.box(totem + Vector3.UP * (totem_floor + tower - 0.45), Vector3(1.46, 0.89, 1.13), palette[1])
		_sign(node, Vector3(totem.x - 0.73, totem_floor + tower - 0.45, totem.z), "24 H", 0.55, -PI / 2.0)
	var shop := Vector3(12.3 + level * 1.5, 0.0, -1.0)
	var shop_size := Vector2(4.8 + level * 0.75, 4.5 + 2.2 * level)
	_build_block(route, node, batch, shop, shop_size, 1, palette, true)
	var shop_floor := _ground(route, node, shop)
	var front_x := shop.x - shop_size.x * 0.5
	for i in 6:
		var z := shop.z + ((i + 0.5) / 6.0 - 0.5) * (shop_size.y * 0.9)
		batch.shed(Vector3(front_x - 0.55, shop_floor + 2.75, z), Basis.looking_at(Vector3.LEFT), shop_size.y * 0.9 / 6.0,
			1.2, 0.4, Color("c8473c") if i % 2 == 0 else Color("efe6d0"), true, true)
	batch.box(Vector3(front_x - 0.06, shop_floor + 1.2, shop.z), Vector3(0.1, 2.3, shop_size.y * 0.6),
		SceneryBatch.finish(Color("6d7779"), SceneryBatch.TIN), Basis.IDENTITY, true)
	batch.box(Vector3(front_x - 0.1, shop_floor + 1.5, shop.z - shop_size.y * 0.36), Vector3(0.06, 1.0, 1.4),
		SceneryBatch.finish(Color("f3e2a6"), SceneryBatch.GLOW), Basis.IDENTITY, true)
	if level == 5:
		for x in [-10.0, -6.0, -2.0]:
			for z in [-6.7, -2.2, 2.2, 6.7]:
				batch.box(Vector3(x, soffit + fascia + 0.26, z), Vector3(3.6, 0.15, 3.8), Color("344f70"),
					Basis(Vector3.RIGHT, 0.08), true)
	# Surtidores bajo la cubierta y guías amarillas.
	for x in [roof_center - 5.0, roof_center, roof_center + 5.0]:
		batch.box(Vector3(x, 0.65, 0.0), Vector3(0.6, 1.3, 0.5), Color("e8e6dc"))
		batch.box(Vector3(x, 1.36, 0.0), Vector3(0.62, 0.12, 0.52), Color("2c3033"))
	for x in [roof_center - 5.0, roof_center + 5.0]:
		batch.box(Vector3(x, 0.02, 0.0), Vector3(0.12, 0.02, 8.0), Color("e0ba54"))
	# Dos plazas junto al comercio, fuera de la bahía de paso y de los surtidores.
	var parking := Vector3(14.0, 0.0, 17.0)
	# La misma losa deja un acceso por delante de las plazas desde el apartadero.
	parking.y = _foundation(route, node, batch, Vector3(7.18, 0.0, 19.1), Vector2(22.2, 13.2), 0.06)
	for x in [-4.1, 0.0, 4.1]:
		batch.box(parking + Vector3(x, 0.01, 0.0), Vector3(0.10, 0.02, 9.4), YELLOW)
	var trucks := ParkedTrucks.new()
	trucks.place(node, ParkedTrucks.Model.AMERICAN, parking + Vector3.LEFT * 2.05, PI, Color.WHITE)
	trucks.place(node, ParkedTrucks.Model.EUROPEAN, parking + Vector3.RIGHT * 2.05, PI, palette[2])
	trucks.emit_shadows(node)
	batch.emit(node, "Estación", not route.fluid, 160.0 if route.fluid else 225.0)
	_sign(node, Vector3(roof_center - roof_width * 0.5 - 0.047, soffit + fascia * 0.52, 0.0),
		GAS_NAMES[level - 1].to_upper(), 1.1 if level >= 3 else 0.85, -PI / 2.0)
	_sign(node, Vector3(roof_center, soffit + fascia * 0.48, half_depth + 0.046), "DIÉSEL", 1.0, 0.0)

func _hotel(route, parent: Node3D, offset: float, level: int, palette: Array[Color]) -> void:
	var node := _site(route, parent, offset, 25.8, "HotelNv%d" % level)
	var batch := SceneryBatch.new()
	var base_size := Vector2(6.3 + level * 1.85, 8.4 + level * 3.35)
	var tower := Vector3(base_size.x * 0.5 + 3.35, 0.0, 0.0)
	var stories: int = HOTEL_FLOORS[level - 1]
	var roof := _build_block(route, node, batch, tower, base_size, stories, palette, level >= 3)
	if level <= 2:
		batch.add("gable", Transform3D(Basis.from_scale(Vector3(base_size.x + 0.72, 1.65, base_size.y + 0.68)),
			tower + Vector3.UP * (roof + 0.7)), SceneryBatch.finish(palette[2], SceneryBatch.TILE))
	if level >= 3:
		var wing := Vector3(base_size.x * 0.52, 0.0, base_size.y * 0.42)
		_build_block(route, node, batch, wing, Vector2(base_size.x * 0.79, base_size.y * 0.31), stories - 1, palette, true)
	if level >= 4:
		var wing := Vector3(base_size.x * 0.55, 0.0, -base_size.y * 0.42)
		_build_block(route, node, batch, wing, Vector2(base_size.x * 0.78, base_size.y * 0.29), stories - 1, palette, true)
		var pool := Vector3(base_size.x + 9.0, 0.0, base_size.y * 0.28)
		var pool_floor := _foundation(route, node, batch, pool, Vector2(6.8, 10.2), 0.12)
		batch.box(pool + Vector3.UP * (pool_floor + 0.12), Vector3(5.55, 0.22, 8.5), Color("5fabae"))
	var entry := Vector3(3.3, 0.0, 0.0)
	var ground := _foundation(route, node, batch, entry, Vector2(5.7, 8.4 + level * 0.6), 0.08)
	var awning_top := maxf(3.75, ground + 3.3)
	batch.box(Vector3(entry.x, awning_top, entry.z), Vector3(4.3, 0.30, 5.8 + level * 0.58), palette[1])
	for z in [-2.35 - level * 0.25, 2.35 + level * 0.25]:
		var post_h := awning_top - ground
		batch.box(Vector3(1.42, ground + post_h * 0.5, z), Vector3(0.22, post_h, 0.25), STEEL)
	var marker := Vector3(-2.55, 0.0, 9.6 + level)
	var mark_y := _ground(route, node, marker)
	batch.box(marker + Vector3.UP * (mark_y + 1.50), Vector3(0.15, 3.1, 0.18), STEEL)
	batch.box(marker + Vector3.UP * (mark_y + 2.90), Vector3(0.16, 0.90, 5.8), palette[1])
	batch.emit(node, "Alojamiento", not route.fluid, 150.0 if route.fluid else 221.0)
	_sign(node, Vector3(marker.x - 0.09, mark_y + 2.90, marker.z), "HOTEL", 0.60, -PI / 2.0)
	_sign(node, Vector3(tower.x - base_size.x * 0.50 - 0.05, roof - 0.58, tower.z),
		HOTEL_NAMES[level - 1].to_upper(), 1.0 if level >= 3 else 0.73, -PI / 2.0)

func _build_block(route, node: Node3D, batch, center: Vector3, size: Vector2,
		floors: int, palette: Array[Color], flat: bool) -> float:
	var base := _foundation(route, node, batch, center, size + Vector2(0.42, 0.46), 0.11)
	var floor_height := 2.9
	var building_height := float(floors) * floor_height
	batch.box(center + Vector3.UP * (base + building_height * 0.5),
		Vector3(size.x, building_height, size.y), SceneryBatch.finish(palette[0], SceneryBatch.PLASTER))
	batch.box(center + Vector3.UP * (base + 0.4), Vector3(size.x + 0.06, 0.8, size.y + 0.06),
		SceneryBatch.finish(palette[0].darkened(0.3), SceneryBatch.PLASTER), Basis.IDENTITY, true)
	var window_count := maxi(2, floori(size.y / 3.3))
	var window_size := size.y / float(window_count)
	for level in floors:
		var y := base + 1.56 + floor_height * level
		for i in window_count:
			var z := (float(i) + 0.5) * window_size - size.y * 0.5
			var p := Vector3(center.x - size.x * 0.50, y, center.z + z)
			batch.box(p - Vector3.RIGHT * 0.024, Vector3(0.078, 1.30, minf(2.05, window_size * 0.67)), palette[1], Basis.IDENTITY, true)
			batch.box(p - Vector3.RIGHT * 0.069, Vector3(0.072, 1.02, minf(1.72, window_size * 0.56)), GLASS, Basis.IDENTITY, true)
		if level > 0 and floors > 2:
			batch.box(Vector3(center.x - size.x * 0.5 - 0.42, y - 0.72, center.z), Vector3(0.9, 0.12, size.y * 0.8),
				Color("b3aea2"), Basis.IDENTITY, true)
			batch.box(Vector3(center.x - size.x * 0.5 - 0.86, y - 0.3, center.z), Vector3(0.05, 0.7, size.y * 0.8),
				Color("2c3033"), Basis.IDENTITY, true)
		if level > 0:
			for direction in [-1.0, 1.0]:
				batch.box(Vector3(center.x, y, center.z + direction * (size.y * 0.5 + 0.028)),
					Vector3(size.x * 0.43, 1.11, 0.07), GLASS, Basis.IDENTITY, true)
	if flat:
		batch.box(center + Vector3.UP * (base + building_height + 0.15),
			Vector3(size.x + 0.46, 0.32, size.y + 0.47), palette[2])
	batch.box(Vector3(center.x - size.x * 0.5 - 0.05, base + 1.02, center.z),
		Vector3(0.11, 2.04, 1.62), STEEL, Basis.IDENTITY, true)
	return base + building_height

func _pump(batch, at: Vector3, accent: Color, factor := 1.0) -> void:
	batch.box(at + Vector3.UP * 0.77 * factor, Vector3(0.77, 1.54, 0.57) * factor, FLASHING)
	batch.box(at + Vector3.UP * 1.43 * factor, Vector3(0.86, 0.26, 0.66) * factor, accent)
	for face in [-1.0, 1.0]:
		batch.box(at + Vector3(0.0, 1.05, face * 0.29) * factor, Vector3(0.5, 0.3, 0.03) * factor,
			SceneryBatch.finish(Color("9fe0b8"), SceneryBatch.GLOW), Basis.IDENTITY, true)
		batch.box(at + Vector3(0.0, 0.62, face * 0.31) * factor, Vector3(0.05, 0.62, 0.04) * factor, Color("1f2224"),
			Basis.IDENTITY, true)
		batch.box(at + Vector3(0.18, 0.84, face * 0.33) * factor, Vector3(0.1, 0.18, 0.08) * factor, Color("d8d4c8"),
			Basis.IDENTITY, true)
	batch.box(at + Vector3(-0.403, 1.02, 0.0) * factor, Vector3(0.04, 0.28, 0.39) * factor, STEEL,
		Basis.IDENTITY, true)
	batch.box(at + Vector3(-0.46, 0.64, 0.27) * factor, Vector3(0.05, 0.77, 0.055) * factor, STEEL,
		Basis.IDENTITY, true)
	for z in [-0.91, 0.91]:
		batch.box(at + Vector3(0.0, 0.40, z) * factor, Vector3(0.18, 0.8, 0.18) * factor, YELLOW)

func _site(route, parent: Node3D, offset: float, lateral: float, title: String) -> Node3D:
	var node := Node3D.new()
	node.name = title
	node.position = route.land_point(offset, lateral)
	node.basis = Basis.looking_at(route.road_forward(offset))
	parent.add_child(node)
	return node

func _foundation(route, node: Node3D, batch, center: Vector3, size: Vector2, lip: float) -> float:
	var low := INF
	var high := -INF
	for x in [-0.5, 0.0, 0.5]:
		for z in [-0.5, 0.0, 0.5]:
			var height := _ground(route, node, center + Vector3(x * size.x, 0.0, z * size.y))
			low = minf(low, height)
			high = maxf(high, height)
	var top := high + lip
	var bottom := low - 0.32
	batch.box(Vector3(center.x, (top + bottom) * 0.5, center.z),
		Vector3(size.x, top - bottom, size.y), CONCRETE)
	return top

func _ground(route, node: Node3D, local_point: Vector3) -> float:
	var point := node.position + node.basis * local_point
	var offset: float = route.progress(point)
	return route.scenery_height(offset, route.lateral_offset(point, offset)) - node.position.y

func _sign(parent: Node3D, point: Vector3, text: String, height: float, yaw: float) -> void:
	var sign := Label3D.new()
	sign.name = "Letrero"
	sign.text = text
	sign.font_size = 40
	sign.outline_size = 4
	sign.modulate = Color("fff1ce")
	sign.outline_modulate = Color("463d33")
	sign.pixel_size = height / float(sign.font_size)
	sign.position = point
	sign.rotation.y = yaw
	sign.double_sided = false
	sign.visibility_range_end = 290.0
	parent.add_child(sign)

func _palette(department: String) -> Array[Color]:
	if department in ["La Paz", "Oruro", "Potosí"]:
		return [Color("c8a482"), Color("8b4e38"), Color("68574e")]
	if department in ["Beni", "Pando", "Santa Cruz"]:
		return [Color("e2dcc2"), Color("376b53"), Color("ae6848")]
	return [Color("e3c9aa"), Color("80443a"), Color("976046")]

static func _material(tone: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tone
	material.roughness = 0.92
	return material
