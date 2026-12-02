extends Node3D

const HouseLots = preload("res://games/french-truck/world/house_lots.gd")
const SURFACE_NOISE = preload("res://games/french-truck/world/cloud_field.tres")
const RouteBiomes = preload("res://games/french-truck/world/route_biomes.gd")
const ROAD_DETAIL = preload("res://games/french-truck/world/route_surface.gdshader")
const GROUND_DETAIL = preload("res://games/french-truck/world/ground_detail.gdshader")
const CORRIDOR_TERRAIN = preload("res://games/french-truck/world/corridor_terrain.gdshader")
const PlantMeshes = preload("res://games/french-truck/world/plant_meshes.gd")
const SkyEnvironment = preload("res://games/french-truck/world/sky_environment.gd")
const HighwayServices = preload("res://games/french-truck/world/highway_services.gd")
const RuralVillage = preload("res://games/french-truck/world/rural_village.gd")
const BolivianCity = preload("res://games/french-truck/world/bolivian_city.gd")
const RuralYard = preload("res://games/french-truck/world/rural_yard.gd")
const SceneryBatch = preload("res://games/french-truck/world/scenery_batch.gd")
const SettlementFacades = preload("res://games/french-truck/world/settlement_facades.gd")
const PickupSites = preload("res://games/french-truck/world/pickup_sites.gd")
const CargoOrigins = preload("res://games/french-truck/career/cargo_origins.gd")

const HALF_WIDTH := 5.2
const YARD_LANE := 8.0
const YARD_END := 142.0
const TROPICS := ["Pando", "Beni", "Santa Cruz"]
const HIGHLANDS := ["Oruro", "Potosí", "Chuquisaca"]
const START := 12.0
const PICKUP := 35.0
const STOP_MARGIN := 24.0
const PAGE_LENGTH := 560.0
const PAGE_STAGES := 14
## Chunk length (route meters) per chunked page stage: heavy stages run short chunks, cheap ones long ones.
## A stage returns false until its page is covered, so the page takes about 40 ticks at most.
const STAGE_CHUNK := [70.0, 35.0, 35.0, 35.0, 0.0, 70.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 8.75]
const ROADS := {
	"tarija_local": {
		"department": "Tarija", "destination": "San Lorenzo", "sign": "VALLE CENTRAL",
		"ground": "a9a469", "hill": "899365", "fields": "658451",
		"points": [Vector2(0,0), Vector2(0,-90), Vector2(28,-190), Vector2(36,-310), Vector2(4,-435), Vector2(4,-535)]
	},
	"tarija_norte": {
		"department": "Tarija", "destination": "El Puente", "sign": "RN 1   ·   EL PUENTE",
		"ground": "b49c6f", "hill": "a07f5e", "fields": "788052",
		"points": [Vector2(0,0), Vector2(0,-110), Vector2(-36,-235), Vector2(-36,-365), Vector2(12,-500), Vector2(22,-650), Vector2(5,-800)]
	},
	"chuquisaca_sur": {
		"department": "Chuquisaca", "destination": "Camargo", "sign": "RN 1   ·   CAMARGO",
		"ground": "ba9774", "hill": "a66b52", "fields": "8c8b60",
		"points": [Vector2(0,0), Vector2(0,-96), Vector2(42,-198), Vector2(62,-305), Vector2(33,-420), Vector2(-11,-545), Vector2(-14,-660)]
	},
	"chuquisaca_norte": {
		"department": "Chuquisaca", "destination": "Camargo – límite con Potosí", "sign": "RN 1   ·   CAMARGO",
		"ground": "ba9774", "hill": "a66b52", "fields": "8c8b60",
		"points": [Vector2(0,0), Vector2(0,-98), Vector2(55,-208), Vector2(55,-350), Vector2(-4,-492), Vector2(-35,-640), Vector2(-24,-795)]
	},
	"potosi_rn5": {
		"department": "Potosí", "destination": "Puente Méndez", "sign": "RN 5 · POTOSÍ / SUCRE",
		"ground": "b09078", "hill": "97736e", "fields": "88865b", "profile": "sierra",
		"points": [Vector2(0,0), Vector2(0,-110), Vector2(46,-240), Vector2(22,-360), Vector2(-45,-480), Vector2(-20,-615)]
	},
	"chuquisaca_sucre": {
		"department": "Chuquisaca", "destination": "Sucre", "sign": "RN 5 · SUCRE",
		"ground": "b9926e", "hill": "9e7052", "fields": "817a60", "profile": "sierra",
		"points": [Vector2(0,0), Vector2(0,-92), Vector2(-42,-210), Vector2(-5,-337), Vector2(48,-470), Vector2(48,-620)]
	},
	"lapaz_yungas": {
		"department": "La Paz", "destination": "Quiquibey", "sign": "YUNGAS · COROICO / BENI",
		"ground": "647951", "hill": "55744b", "fields": "488557", "profile": "cliff",
		"points": [Vector2(0,0), Vector2(0,-125), Vector2(47,-235), Vector2(99,-319), Vector2(85,-434), Vector2(26,-503), Vector2(12,-630), Vector2(28,-780)]
	},
	"beni_rurrenabaque": {
		"department": "Beni", "destination": "Rurrenabaque", "sign": "RN 8 · RURRENABAQUE",
		"ground": "80925a", "hill": "679460", "fields": "479554", "profile": "river",
		"points": [Vector2(0,0), Vector2(0,-105), Vector2(31,-219), Vector2(30,-363), Vector2(12,-516), Vector2(19,-675)]
	},
	"beni_riberalta": {
		"department": "Beni", "destination": "El Triángulo", "sign": "RN 8 / RN 13 · AMAZONÍA",
		"ground": "8c9857", "hill": "699353", "fields": "4f9558", "profile": "river",
		"points": [Vector2(0,0), Vector2(0,-107), Vector2(-25,-226), Vector2(-20,-351), Vector2(3,-510), Vector2(3,-655)]
	},
	"pando_cobija": {
		"department": "Pando", "destination": "Cobija", "sign": "RN 13 · EL SENA / COBIJA",
		"ground": "b4a16f", "hill": "639264", "fields": "498752", "profile": "river",
		"points": [Vector2(0,0), Vector2(0,-117), Vector2(37,-212), Vector2(40,-351), Vector2(-21,-500), Vector2(-21,-659)]
	},
	"oruro_rn4": {
		"department": "Oruro", "destination": "Caihuasi", "sign": "RN 4 · CAIHUASI",
		"ground": "c5ae84", "hill": "9a806c", "fields": "a48c63",
		"points": [Vector2(0,0), Vector2(0,-125), Vector2(-20,-237), Vector2(-25,-365), Vector2(0,-530), Vector2(12,-650)]
	},
	"cochabamba_rn4": {
		"department": "Cochabamba", "destination": "Villa Tunari", "sign": "RN 4 · VILLA TUNARI",
		"ground": "9c9863", "hill": "73806a", "fields": "6c994e", "profile": "sierra",
		"points": [Vector2(0,0), Vector2(0,-119), Vector2(-50,-242), Vector2(-76,-360), Vector2(-29,-467), Vector2(44,-580), Vector2(46,-730)]
	},
	"santacruz_rn4": {
		"department": "Santa Cruz", "destination": "Santa Cruz de la Sierra", "sign": "RN 4 · SANTA CRUZ",
		"ground": "b5ab69", "hill": "8e9464", "fields": "679d55",
		"points": [Vector2(0,0), Vector2(0,-125), Vector2(20,-245), Vector2(32,-366), Vector2(13,-505), Vector2(8,-650)]
	},
	"potosi": {
		"department": "Potosí", "destination": "Potosí", "sign": "RN 1   ·   POTOSÍ",
		"ground": "b6a393", "hill": "977b70", "fields": "868268",
		"points": [Vector2(0,0), Vector2(0,-104), Vector2(-36,-222), Vector2(-60,-367), Vector2(-16,-509), Vector2(32,-660), Vector2(32,-796)]
	}
}

var profile := "valley"
var services: Dictionary = {}
var service_levels: Dictionary[String, int] = {}
var service_centers := PackedFloat32Array()
var service_sites: Array[Vector2i] = []
var road_control := -INF
var road_control_title := ""
var terminal_control_title := ""
var target_department := ""
var service_builder := HighwayServices.new()
var pickup_lateral := 2.55
var pickup_offset := PICKUP
var pickup_visual := ""
var pickup_urban := false
var curve := Curve3D.new()
var route_length: float
var end_stop: float
var department: String
var next_department: String
var destination: String
var materials: Dictionary
var streamed := false
var pages: Dictionary = {}
var pending_pages: Dictionary[int, int] = {}
var pending_order: Array = []
var order_chunk := -999
var city_page_work: Dictionary[Vector2i, Array] = {}
var roadside_props: Array = []
var reverse_props := false
var _prop_scenes: Dictionary = {}
var page_parent: Node3D
var active_page := -1
var view_start := 0.0
var view_end := 0.0
var baked: PackedVector3Array
var arc_lengths := PackedFloat32Array()
var visual_seed := 0
var yard_start := START
var base_departure := false
## Set by the delivery before build_corridor: the player's lot reaches this far to the right of the road
## along the corridor range yard_range, so the whole lot counts as drivable ground.
var yard_reach := 0.0
var yard_range := Vector2.ZERO
var fluid := false
var origin_town := ""
var target_town := ""
var settlement_scene_paths: Dictionary = {}
var cities: Dictionary = {}
var settlements: Dictionary = {}
var cities_configured := false
var speed_cushions: Array[float] = []
var stream_msec := 0.0
var carpet_peak_msec := 0.0
var _carpet_acc: Dictionary = {}
var carpet_total_msec := 0.0
var carpet_steps := 0
var carpet_slow := 0
var biomes := RouteBiomes.new()
## Real km per route meter (the corridor scale). Fuel, wear and fatigue are charged per real km.
var km_per_meter := 0.02
## Route meters per distance-based unit at 1:20. Charges along the road and terrain frequencies use it.
var distance_factor := 1.0
var sky_default := "valley"
var sky_chunk := -1
## Next start of each chunked stage: key * PAGE_STAGES + stage -> route offset.
var _cursor: Dictionary = {}
var _page_seed := 0
## Per-page accumulation (one mesh per page and layer instead of one per chunk).
var _page_key := 0
## Town scenes loaded when the corridor is built, so no streaming tick reads them from disk.
var _settlement_scenes: Dictionary = {}
var _buffering := false
var _terrain_acc: Dictionary = {}
## Plants and biome batches per page, emitted once in stage 12 (few MultiMeshes per page).
var _plant_acc: Dictionary = {}
var _batch_acc: Dictionary = {}
var _section_acc: Dictionary = {}
var ground_tint := Color.WHITE
var batch_meshes: Dictionary = {}
var relief_hills := FastNoiseLite.new()
var relief_detail := FastNoiseLite.new()
var relief_ridges := FastNoiseLite.new()
var _node_rows: Dictionary = {}
var tinted_materials: Dictionary = {}

func build_corridor(road: Dictionary, from: Dictionary, to: Dictionary, title: String, next: String,
		load_name: String, train: int, scale: float, from_base := false, performance := false, load_site := "") -> void:
	streamed = true
	fluid = performance
	PlantMeshes.set_wind(not performance)
	base_departure = from_base
	yard_start = maxf(27.0, 16.0 + train * 14.5) if from_base else START
	pickup_offset = 192.0 if train > 0 else 160.0
	pickup_visual = CargoOrigins.visual(load_site) if not load_site.is_empty() and not load_name.is_empty() else ""
	origin_town = String(from.name)
	target_town = String(to.name)
	target_department = String(to.department)
	settlement_scene_paths.assign({
		origin_town: String(from.get("settlement_scene", "")),
		target_town: String(to.get("settlement_scene", "")),
	})
	speed_cushions.assign([115.0])
	_settlement_scenes.clear()
	for path: String in settlement_scene_paths.values():
		if not path.is_empty() and ResourceLoader.exists(path, "PackedScene"):
			_settlement_scenes[path] = load(path)
	visual_seed = (String(road.a) + String(road.b)).hash()
	distance_factor = scale / 20.0
	_seed_relief(visual_seed)
	var length := START + float(road.km) * 1000.0 / scale + STOP_MARGIN
	# En una ciudad solo caben los sitios urbanos; el resto (monte, río, estancia, planta grande) va a las afueras.
	pickup_urban = pickup_visual in PickupSites.URBAN and not from_base and BolivianCity.CITY_PROFILES.has(origin_town)
	if PickupSites.visual_known(pickup_visual) and not pickup_urban and BolivianCity.CITY_PROFILES.has(origin_town):
		var city_last := minf(25.0 + BolivianCity.CITY_RESERVE if BolivianCity.BIG_CITIES.has(origin_town) else 260.0, length * 0.40)
		pickup_offset = minf(maxf(pickup_offset, city_last + 55.0), length - 700.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = visual_seed
	km_per_meter = scale / 1000.0
	sky_chunk = -1
	biomes.configure(road, length, scale, String(from.department))
	var props: Variant = road.get("scenery_props", [])
	roadside_props = props if props is Array else []
	# Scenes for roadside props load here, when the corridor is built, never inside a streaming tick.
	_prop_scenes.clear()
	for entry in roadside_props:
		var path := String(entry.get("scene", "")) if entry is Dictionary else ""
		if not path.is_empty() and ResourceLoader.exists(path, "PackedScene"):
			_prop_scenes[path] = load(path)
	reverse_props = bool(road.get("reverse", false))
	var points: Array = [Vector2.ZERO, Vector2(0, -180), Vector2(0, -280)]
	var bend := 0.0
	var rural_length := maxf(0.0, length - 560.0)
	# Sections keep the same real length at every scale.
	var sections := maxi(1, ceili(rural_length / (220.0 / distance_factor)))
	var span := rural_length / sections
	for section in sections:
		var z := 280.0 + span * section
		var drift := rng.randf_range(-51.0, 51.0) * span / (220.0 / distance_factor) * biomes.curviness(z + span * 0.5)
		var next_bend := clampf(bend + drift, -140.0, 140.0)
		for step in 5:
			var t := float(step + 1) / 5.0
			var at := z + span * t
			var x := lerpf(bend, next_bend, smoothstep(0.0, 1.0, t)) + biomes.bend_at(at)
			points.append(Vector2(x, -at))
		bend = next_bend
	points.append(Vector2(bend, -(length - 140.0)))
	points.append(Vector2(bend, -length))
	_build_curve(points)
	# The centerline uses the published corridor length at the corridor scale (plus terminal space).
	# Scaling the corridor centerline compensates for the extra distance through bends.
	for attempt in 6:
		var ratio := length / route_length
		if absf(route_length - length) <= 0.1:
			break
		for i in points.size():
			points[i] *= ratio
		curve.clear_points()
		_build_curve(points)
	baked = curve.get_baked_points()
	arc_lengths.resize(baked.size())
	for i in range(1, baked.size()):
		arc_lengths[i] = arc_lengths[i - 1] + baked[i - 1].distance_to(baked[i])
	var region := String(from.department)
	sky_default = "highland" if region in HIGHLANDS else ("tropical" if region in TROPICS or road.profile == "river" else "valley")
	var colors: Array = {
		"Pando": ["3b8f40","2f7d38","33803a"], "Beni": ["4a8a34","3b7d33","3e8438"],
		"Santa Cruz": ["6e9a2e","5a8f30","5f9335"], "Cochabamba": ["7d9a35","6c8f33","6e9a3a"],
		"La Paz": ["4e8a3a","3d7d36","447f3a"], "Oruro": ["b49a62","a38852","a58b56"],
		"Potosí": ["b08a5c","9c7a50","a07f55"], "Chuquisaca": ["b0905c","a07e50","a58558"],
		"Tarija": ["95993f","7f8d3a","7c9a3c"],
	}.get(region, ["95993f","7f8d3a","7c9a3c"])
	var entry := {"department": region, "destination": to.name, "profile": road.profile,
		"ground": colors[0], "hill": colors[1], "fields": colors[2]}
	_configure(entry, next, train > 0)
	profile = road.profile
	if base_departure:
		# Carril de salida del patio: 2,4 m (antes 5,1 m, una losa beige de borde recto junto a la calzada).
		_pad(59.0, YARD_LANE, 172.0, 3.4, "yard")
		_sign(yard_start + 28.0, "SALIDA DEL PATIO", "green", YARD_LANE + 3.4)
	for offset in speed_cushions:
		_cushion(offset)
	_sign(26.0, origin_town.to_upper(), "green")
	_sign(minf(260.0, end_stop - 105.0), "%s · %s" % [road.road, to.name], "green")
	_sign(end_stop - 128.0, target_town.to_upper(), "green")
	for border: Dictionary in biomes.borders:
		_sign(float(border.offset), "BIENVENIDO A " + String(border.department).to_upper(), "green")
	_schedule_services(road)
	_schedule_controls(road)
	biomes.validate_bridges(self)
	if not load_name.is_empty():
		_depot(pickup_offset, load_name, false, load_site)
		if train > 0:
			_pad(pickup_offset + 4.0, pickup_lateral, 52.0, 5.3, "yard")
	if next.is_empty():
		_depot(end_stop, title, true)
	else:
		_toll(end_stop)
	stream(START, false, true)

func _exit_tree() -> void:
	_settlement_scenes.clear()
	_prop_scenes.clear()
	_terrain_acc.clear()
	_section_acc.clear()
	_plant_acc.clear()
	_batch_acc.clear()

func stream(offset: float, incremental := false, active_only := false) -> void:
	if not streamed:
		return
	var chunk := clampi(floori(offset / PAGE_LENGTH), 0, ceili(route_length / PAGE_LENGTH) - 1)
	if chunk != sky_chunk:
		sky_chunk = chunk
		SkyEnvironment.set_region(_sky_region(offset))
	if chunk == active_page and pending_pages.is_empty():
		return
	var started := Time.get_ticks_usec()
	if chunk != active_page:
		active_page = chunk
		for key: int in pages.keys():
			if abs(key - chunk) > 2:
				remove_child(pages[key])
				pages[key].queue_free()
				pages.erase(key)
				pending_pages.erase(key)
				_terrain_acc.erase(key)
				_section_acc.erase(key)
				_plant_acc.erase(key)
				_batch_acc.erase(key)
				for stage in PAGE_STAGES:
					_cursor.erase(key * PAGE_STAGES + stage)
				# Terrain rows of the removed page leave the cache with it (rows are 4 m apart).
				for row in range(key * 140, (key + 1) * 140 + 1):
					_node_rows.erase(row)
				city_page_work.erase(Vector2i(key, 0))
				city_page_work.erase(Vector2i(key, 1))
				for layout in settlements.values():
					if layout.has_method("drop_pending"):
						layout.drop_pending(key * PAGE_LENGTH, (key + 1) * PAGE_LENGTH)
		for key in range(maxi(0, chunk - 2), mini(ceili(route_length / PAGE_LENGTH), chunk + 3)):
			if pages.has(key):
				continue
			var page := Node3D.new()
			page.name = "Tramo%d" % key
			add_child(page)
			pages[key] = page
			pending_pages[key] = 0
	# While driving, complete one part per physics tick. The two-sector margin
	# gives the in-flight page time to finish before the camera reaches it.
	# El orden solo cambia con la página activa o al añadir/quitar páginas: no se reordena cada tick.
	if order_chunk != chunk or pending_order.size() != pending_pages.size():
		pending_order = pending_pages.keys()
		pending_order.sort_custom(func(a: int, b: int) -> bool: return abs(a - chunk) < abs(b - chunk))
		order_chunk = chunk
	var keys := pending_order.duplicate() if not incremental else pending_order
	for key: int in keys:
		if not pending_pages.has(key):
			continue
		if active_only and key != chunk:
			continue
		var stage: int = pending_pages[key]
		if incremental:
			if _build_page_stage(key, stage):
				if stage + 1 == PAGE_STAGES:
					pending_pages.erase(key)
				else:
					pending_pages[key] = stage + 1
			break
		for part in range(stage, PAGE_STAGES):
			while not _build_page_stage(key, part):
				pass
		pending_pages.erase(key)
	page_parent = null
	stream_msec = (Time.get_ticks_usec() - started) * 0.001

func _sky_region(offset: float) -> String:
	var kind := biomes.kind_at(offset)
	if kind in [RouteBiomes.ALPINE_PASS, RouteBiomes.GLACIAL_LAKE, RouteBiomes.WIND_SHORE, RouteBiomes.RED_VIADUCT]:
		return "highland"
	if kind in [RouteBiomes.BOARDWALK, RouteBiomes.FLOODPLAIN, RouteBiomes.KARST, RouteBiomes.GALLERY]:
		return "tropical"
	return sky_default

func _build_page_stage(key: int, stage: int) -> bool:
	page_parent = pages[key]
	_page_key = key
	view_start = -90.0 if key == 0 else key * PAGE_LENGTH
	view_end = minf(route_length, (key + 1) * PAGE_LENGTH)
	match stage:
		0: return _chunked(key, stage, _section_chunk)
		1: return _chunked(key, stage, _streamed_terrain)
		2:
			_page_seed = visual_seed + key * 709
			return _chunked(key, stage, _scenery_chunk)
		3: return _chunked(key, stage, _biome_chunk)
		4:
			_build_roadside_props()
			_guardrails()
			_chevrons()
			_roadside_marks()
		5: return _chunked(key, stage, _apron_chunk)
		6:
			_service_parts(1)
			return true
		7:
			_service_parts(2)
			if road_control >= view_start and road_control < view_end:
				_control_structure(road_control, road_control_title, page_parent)
			return true
		8, 9: return _build_page_settlement(key, stage == 9)
		# Commits of the accumulated meshes get their own ticks, so no tick builds a whole page at once.
		10:
			_flush_terrain(key)
			return true
		11:
			_flush_section(key)
			return true
		12:
			_flush_plants(key)
			return true
		13:
			return _chunked(key, stage, _carpet_chunk)
	return true

## Runs one chunk of a stage. Returns true on the last chunk of the page.
func _chunked(key: int, stage: int, work: Callable) -> bool:
	var slot := key * PAGE_STAGES + stage
	var page_start := view_start
	var page_end := view_end
	var from: float = _cursor.get(slot, page_start)
	var to := minf(page_end, from + float(STAGE_CHUNK[stage]))
	var last := to >= page_end - 0.001
	# The page helpers read view_start/view_end, so a chunk narrows them for its own call.
	view_start = from
	view_end = to
	var started := Time.get_ticks_usec() if stage == 13 else 0
	work.call(from, to, last)
	if stage == 13:
		var spent := (Time.get_ticks_usec() - started) * 0.001
		carpet_peak_msec = maxf(carpet_peak_msec, spent)
		carpet_total_msec += spent
		carpet_steps += 1
		if spent > 8.0:
			carpet_slow += 1
	view_start = page_start
	view_end = page_end
	if last:
		_cursor.erase(slot)
		return true
	_cursor[slot] = to
	return false

func _section_chunk(_from: float, _to: float, _last: bool) -> void:
	_buffering = true
	_draw_section()
	_buffering = false

## Road strips and deck edges of one page: a tool per material, committed once on the last chunk.
func _section_tool(mat: String, label: String) -> SurfaceTool:
	var page: Dictionary = _section_acc.get(_page_key, {})
	if not page.has(mat):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		page[mat] = {"tool": st, "label": label}
	_section_acc[_page_key] = page
	return page[mat].tool

func _flush_section(key: int) -> void:
	var page: Dictionary = _section_acc.get(key, {})
	for mat: String in page:
		var mesh: Mesh = page[mat].tool.commit()
		if mesh != null and mesh.get_surface_count() > 0:
			_mesh(String(page[mat].label), mesh, materials[mat])
	_section_acc.erase(key)

func _scenery_chunk(from: float, to: float, _last: bool) -> void:
	_scenery(_page_seed + int(from) * 131, from, to)

const CARPET_LATERALS := [5.6, 9.0, 14.0, 20.0, 30.0, 40.0, 52.0, 72.0]

## Altura interpolada de la rejilla del tramo: u en 0..1 a lo largo, ax = distancia lateral absoluta.
func _carpet_height(column: PackedFloat32Array, along_n: int, u: float, ax: float) -> float:
	var columns := CARPET_LATERALS.size()
	var f := clampf(u, 0.0, 1.0) * (along_n - 1)
	var i := mini(int(f), along_n - 2)
	var t := f - i
	var j := 0
	while j < columns - 2 and ax > CARPET_LATERALS[j + 1]:
		j += 1
	var k := clampf((ax - CARPET_LATERALS[j]) / (CARPET_LATERALS[j + 1] - CARPET_LATERALS[j]), 0.0, 1.0)
	var near := lerpf(column[i * columns + j], column[i * columns + j + 1], k)
	var far := lerpf(column[(i + 1) * columns + j], column[(i + 1) * columns + j + 1], k)
	return lerpf(near, far, t)

func _carpet_push(kinds: Array[PackedFloat32Array], counts: Array, kind: int, wx: float, wz: float, h: float, y: float, at: Vector3, tint: Color) -> void:
	var buffer: PackedFloat32Array = kinds[kind]
	var n: int = counts[kind] * 16
	buffer.resize(n + 16)
	buffer[n] = wx
	buffer[n + 1] = 0.0
	buffer[n + 2] = wz
	buffer[n + 3] = at.x
	buffer[n + 4] = 0.0
	buffer[n + 5] = h
	buffer[n + 6] = 0.0
	buffer[n + 7] = y
	buffer[n + 8] = -wz
	buffer[n + 9] = 0.0
	buffer[n + 10] = wx
	buffer[n + 11] = at.z
	buffer[n + 12] = tint.r
	buffer[n + 13] = tint.g
	buffer[n + 14] = tint.b
	buffer[n + 15] = 1.0
	kinds[kind] = buffer
	counts[kind] += 1

## Alfombra de cesped cercana: mantas de tarjetas con hojas (MultiMesh por tramo, ambos lados juntos): cesped,
## macollas con petalos rosas (valle y tierras bajas) e ichu seco (altiplano). Solo se dibuja a menos de ~90 m;
## mas lejos el shader del terreno pinta el prado.
func _carpet_chunk(from: float, to: float, last: bool) -> void:
	if not streamed:
		return
	# Cada paso genera 8.75 m (barato en CPU); dos pasos se funden en un solo MultiMesh de ~17.5 m por tipo.
	var acc: Dictionary = _carpet_acc.get(_page_key, {})
	if acc.is_empty():
		var fresh: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
		acc = {"kinds": fresh, "counts": [0, 0, 0], "from": from, "steps": 0}
	var rng := RandomNumberGenerator.new()
	rng.seed = _page_seed + int(from) * 977 + 31
	var high: bool = biomes.kind_at((from + to) * 0.5) in [RouteBiomes.ALPINE_PASS, RouteBiomes.GLACIAL_LAKE, RouteBiomes.WIND_SHORE]
	var step_scale := 1.55 if fluid else 1.0
	var kinds: Array[PackedFloat32Array] = acc.kinds
	var counts: Array = acc.counts
	var tints: Array[Color] = []
	var length := maxf(to - from, 1.0)
	for q in 4:
		var tone := biomes.landscape_color(lerpf(from, to, (q + 0.5) / 4.0), ground_tint)
		tints.append(tone.lerp(Color("aa975e"), 0.72) if high else tone.lerp(Color("78986a"), 0.62))
	var floodplain := biomes.kind_at((from + to) * 0.5) == biomes.FLOODPLAIN
	# Rejilla de alturas del tramo (cada ~3.5 m a lo largo y en 13 distancias laterales): una muestra cara
	# por celda en lugar de tres por instancia. La altura exacta se pide solo para las instancias que se colocan.
	var along_n := maxi(2, ceili(length / 6.0) + 1)
	var grid: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
	for index in 2:
		var column := PackedFloat32Array()
		column.resize(along_n * CARPET_LATERALS.size())
		var sign_x := -1.0 if index == 0 else 1.0
		for i in along_n:
			var along := from + length * float(i) / float(along_n - 1)
			for j in CARPET_LATERALS.size():
				column[i * CARPET_LATERALS.size() + j] = _ground_fast(along, sign_x * CARPET_LATERALS[j])
		grid[index] = column
	# Bandas laterales: cerca de la via mas densas y de tarjetas pequenas; lejos, tarjetas grandes y ralas.
	for band: Vector3 in [Vector3(5.6, 20.0, 1.5), Vector3(20.0, 40.0, 2.7), Vector3(40.0, 64.0, 5.2)]:
		var spacing := band.z * step_scale
		var size_boost := band.z / 1.9 * 0.7 + 0.3
		var lateral_steps := maxi(1, roundi((band.y - band.x) / spacing))
		var along_steps := maxi(1, roundi(length / spacing))
		for ai in along_steps:
			# Ancho y densidad dependen solo del avance: se calculan una vez por fila.
			var row_s := from + (ai + 0.5) * length / along_steps
			var row_limit := width_at(row_s) + 1.35
			var row_density := clampf(biomes.density(row_s) * 1.8, 0.55, 1.0)
			var row_ichu := high and band.x < 40.0
			for side: float in [-1.0, 1.0]:
				var index := 0 if side < 0.0 else 1
				for li in lateral_steps:
					var ss := from + (ai + rng.randf()) * length / along_steps
					var x := side * (band.x + (li + rng.randf()) * (band.y - band.x) / lateral_steps)
					var place_ichu := row_ichu and rng.randf() < 0.85
					if rng.randf() > row_density and not place_ichu:
						continue
					var ax := absf(x)
					if ax < row_limit:
						continue
					var estimate := _carpet_height(grid[index], along_n, (ss - from) / length, ax)
					if biomes.flooded(self, ss, x, estimate) or absf(_carpet_height(grid[index], along_n, (ss - from) / length, ax + 2.5) - _carpet_height(grid[index], along_n, (ss - from) / length, maxf(ax - 2.5, 5.6))) > 2.1:
						continue
					if _scenery_reserved(ss, x):
						continue
					var ground := _ground_fast(ss, x)
					var at := land_point(ss, x)
					var tint := tints[clampi(int((ss - from) / length * 4.0), 0, 3)]
					var vary := rng.randf_range(0.88, 1.08)
					tint = Color(clampf(tint.r * vary * rng.randf_range(0.94, 1.06), 0.0, 1.0), clampf(tint.g * vary, 0.0, 1.0), clampf(tint.b * vary, 0.0, 1.0))
					var angle := rng.randf() * TAU
					var ca := cos(angle)
					var sa := sin(angle)
					var kind := 0
					var w := rng.randf_range(1.5, 2.3) * size_boost
					var h := rng.randf_range(0.8, 1.3) * (0.78 if high else 1.0) * (1.9 if floodplain else 1.0)
					# Parches de petalos rosas: macollas con cabezuelas grandes; en el altiplano, ichu pajizo.
					var cluster := 0.5 + 0.5 * sin(ss * 0.043 + sin(x * 0.11) * 2.2)
					if high:
						if place_ichu:
							kind = 2
							w = rng.randf_range(1.3, 2.0) * minf(size_boost, 1.6)
							h = rng.randf_range(1.3, 2.1)
						elif cluster > 0.95 and rng.randf() < 0.15:
							kind = 1
					elif cluster > 0.52 and rng.randf() < 0.62:
						kind = 1
					if kind == 1:
						w = rng.randf_range(1.5, 2.4) * minf(size_boost, 1.7)
						h = rng.randf_range(1.0, 1.5) * (1.5 if floodplain else 1.0)
					_carpet_push(kinds, counts, kind, ca * w, sa * w, h, ground - 0.03, at, tint)
					# Cada macolla de flores va acompañada de cesped verde alrededor.
					if kind == 1 and rng.randf() < 0.5:
						_carpet_push(kinds, counts, 0, ca * w * 1.1, sa * w * 1.1, h * 0.9, ground - 0.03, Vector3(at.x + sa * 0.6, at.y, at.z + ca * 0.6), tint)
	acc.steps += 1
	if acc.steps < 2 and not last:
		_carpet_acc[_page_key] = acc
		return
	_carpet_acc.erase(_page_key)
	_carpet_commit(float(acc.from), to, kinds, counts)

func _carpet_commit(from: float, to: float, kinds: Array[PackedFloat32Array], counts: Array) -> void:
	if counts[0] + counts[1] + counts[2] == 0:
		return
	# Las posiciones son relativas al centro de la via en medio del tramo (rango de visibilidad desde ahi).
	var mid := road_point((from + to) * 0.5, 0.0)
	mid.y = 0.0
	for kind in 3:
		var count: int = counts[kind]
		if count == 0:
			continue
		var data: PackedFloat32Array = kinds[kind]
		for i in count:
			data[i * 16 + 3] -= mid.x
			data[i * 16 + 11] -= mid.z
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_colors = true
		multi.mesh = PlantMeshes.carpet_patch(kind)
		multi.instance_count = count
		multi.buffer = data
		var node := MultiMeshInstance3D.new()
		node.name = "Cesped %d.%d" % [int(from), kind]
		node.multimesh = multi
		node.position = mid
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = (70.0 if fluid else 92.0) * (1.0 if kind != 1 else 0.85)
		(page_parent if page_parent != null else self).add_child(node)

func _biome_chunk(from: float, to: float, _last: bool) -> void:
	biomes.build_page(self, from, to)

## Aprons of the paradores, chunked. Gas and hotel are built whole in their own stages.
func _apron_chunk(from: float, to: float, _last: bool) -> void:
	_service_parts(0, from, to)

func _service_parts(part: int, from := -INF, to := INF) -> void:
	var start := view_start if from == -INF else from
	var finish := view_end if to == INF else to
	var index := service_centers.bsearch(start - HighwayServices.APRON_HALF_LENGTH)
	while index < service_centers.size():
		var center := service_centers[index]
		if center - HighwayServices.APRON_HALF_LENGTH >= finish:
			break
		var levels := service_sites[index]
		service_builder.build_page(self, page_parent, center, levels.x, levels.y, start, finish, part)
		index += 1

func _build_page_settlement(key: int, arriving: bool) -> bool:
	_configure_cities()
	var town := target_town if arriving else origin_town
	if not settlements.has(town):
		_settlement(town, end_stop - 82.0 if arriving else 107.0, arriving)
		return true
	var id := Vector2i(key, int(arriving))
	if not city_page_work.has(id):
		var initial: Array[Callable] = _settlement_page_steps(town, arriving)
		if initial.is_empty():
			return true
		city_page_work[id] = initial
	var work: Array = city_page_work[id]
	var step: Callable = work.pop_front()
	step.call()
	if work.is_empty():
		city_page_work.erase(id)
		return true
	return false

func build(road_id: String, arrival: String, next: String, origin: String, trailer_bay := false) -> void:
	var entry: Dictionary = ROADS[road_id]
	_configure(entry, next, trailer_bay)
	_build_curve(entry.points)
	view_end = route_length
	_draw_section()
	_scenery(road_id.hash(), view_start, view_end)
	_sign(85.0, String(entry.sign), "green")
	_service(124.0, "gas")
	_service(route_length - 104.0, "hotel")
	if not origin.is_empty():
		_depot(PICKUP, origin, false)
		if trailer_bay:
			_pad(PICKUP, pickup_lateral, 62.0, 5.3, "shoulder")
			_box_at(_road_anchor("Bahía", PICKUP), Vector3(pickup_lateral, 0.054, 0), Vector3(2.68, 0.074, 0.21), "yellow")
	if profile in ["cliff", "river"]:
		_crossing()
	if next_department.is_empty():
		_depot(end_stop, arrival, true)
	else:
		_toll(end_stop)

func _configure(entry: Dictionary, next: String, trailer_bay: bool) -> void:
	department = entry.department
	next_department = next
	destination = entry.destination
	profile = entry.get("profile", "valley")
	pickup_lateral = 7.15 if trailer_bay else 2.55
	ground_tint = Color(entry.ground) if streamed else Color(entry.ground).lerp(Color("597345"), 0.56)
	materials = {
		"biome_steel": _material(Color("a3adac")),
		"biome_concrete": _material(Color("878c82")),
		"biome_truss": _material(Color("933c31")),
		"biome_slate": _material(Color("626e77")),
		"biome_snow": _material(Color("dce4e6")),
		"biome_river": _water_material(Color("17a39a"), Color("07454f")),
		"biome_glacier": _water_material(Color("22b8c8"), Color("0a4f6e")),
		"biome_oruro_lake": _water_material(Color("6f7a5e"), Color("4b5540"), Color(0.45, 0.48, 0.34), Color(0.55, 0.60, 0.56), 0.40),
		"biome_potosi_lake": _water_material(Color("123a5c"), Color("061a30"), Color(0.12, 0.30, 0.48), Color(0.20, 0.28, 0.36), 0.35),
		"biome_beni_river": _water_material(Color("5f6e3a"), Color("34401f"), Color("7d7c4c"), Color(0.30, 0.34, 0.24), 0.25, 0.2, 0.45, 0.4),
		"biome_mud": _material(Color(0.36, 0.30, 0.20)),
		"biome_pando_river": _water_material(Color("7a5a3a"), Color("4a3420"), Color("8a6a44"), Color(0.26, 0.24, 0.18), 0.25, 0.2, 0.25, 0.7),
		"biome_gorge_river": _water_material(Color("4f5e47"), Color("2a3427"), Color("5f6b4e"), Color("5b6a5a"), 0.40),
		"shore": _material(Color("b09a6c")),
		"totora": _material(Color("b8a24a")),
		"adobe": _material(Color("c9a77a")),
		"cactus": _material(Color("4f7d3a")),
		"gallery_concrete": _concrete(Color("b9b5aa")),
		"gallery_concrete_b": _concrete(Color("a6a297")),
		"toll_orange": _material(Color("f2861e")),
		"toll_stripe": _material(Color("f4f1e6")),
		"terrace": _material(Color("9a7b55")),
		"flamingo": _material(Color("e8788c")),
		"surface": _road_material(Color("4c5256")) if streamed else _material(Color("555b5f")),
		"planks": _road_material(Color("77604b"), true),
		# Flat beige verge: the route surface shader would tint it olive from the vegetation colour.
		"shoulder": _material(Color("9b866a")),
		"yard": _material(Color("ada083")),
		"brown": _material(Color("6b4a2b")),
		"mirador": _material(Color("7a4f2b")),
		"bark": _material(Color("5b4937")),
		"rock_face": _material(Color("8d8474")),
		"white": _material(Color("e9e3cb")),
		"yellow": _material(Color("eecd72")),
		"ground": _corridor_material() if streamed else _material(Color(entry.ground)),
		"guardrail": _guardrail_material(),
		"peak": PlantMeshes.material(),
		"hill": _material(Color(entry.hill)),
		"ridge": _landscape_material(Color(entry.hill).darkened(0.10)),
		"ridge_snow": _landscape_material(Color("777a75"), true),
		"field": _material(Color(entry.fields)),
		"wood": _material(Color("755744")),
		"wall": _material(Color("d8c3a2")),
		"roof": _material(Color("995d4b")),
		"green": _material(Color("255651")),
		"black": _material(Color("2e3735")),
		"pallet": _material(Color("af7952")),
		"stop": _material(Color("bf5541")),
		"river": _material(Color("568d91")),
		"stone": _material(Color("74765d")),
		"pump": _material(Color("d89f4e"))
	}

func _draw_section() -> void:
	if not streamed:
		_terrain()
	if streamed:
		_road_strip("Berma izquierda", -6.55, -HALF_WIDTH, view_start, view_end, 0.025, "shoulder")
		_draw_right_shoulder()
		_draw_streamed_road()
		_deck_edges()
		return
	_road_strip("Berma", -6.55, 6.55, view_start, view_end, 0.011, "shoulder")
	if profile == "cliff":
		var narrows := route_length * 0.28
		var opens := route_length * 0.74
		_road_strip("Asfalto de entrada", -HALF_WIDTH, HALF_WIDTH, 0.0, narrows, 0.025, "surface")
		_road_strip("Ripio de cornisa", -HALF_WIDTH, HALF_WIDTH, narrows, opens, 0.025, "shoulder")
		_road_strip("Asfalto de salida", -HALF_WIDTH, HALF_WIDTH, opens, route_length, 0.025, "surface")
	else:
		_section_surface(view_start, view_end, "surface")
	_road_strip("BordeIzq", -4.95, -4.83, view_start, view_end, 0.035, "white")
	_road_strip("BordeDer", 4.83, 4.95, view_start, view_end, 0.035, "white")
	_center_markings()

func _draw_right_shoulder() -> void:
	var start := view_start
	for center in service_centers:
		var first := maxf(view_start, center - HighwayServices.APRON_HALF_LENGTH)
		var finish := minf(view_end, center + HighwayServices.APRON_HALF_LENGTH)
		if finish <= first:
			continue
		if first > start:
			_road_strip("Berma derecha", HALF_WIDTH, 6.55, start, first, 0.025, "shoulder")
		start = finish
	if start < view_end:
		_road_strip("Berma derecha", HALF_WIDTH, 6.55, start, view_end, 0.025, "shoulder")

func _draw_streamed_road() -> void:
	var start := view_start
	for band in biomes.bands:
		if band.x != RouteBiomes.BOARDWALK:
			continue
		var boards_from := maxf(start, band.y + band.w * 0.62)
		var boards_to := minf(view_end, band.z - band.w * 0.62)
		if boards_to <= boards_from:
			continue
		_section_surface(start, boards_from, "surface")
		_section_surface(boards_from, boards_to, "planks")
		start = boards_to
	_section_surface(start, view_end, "surface")

func _deck_edges() -> void:
	var buffered := _buffering
	var st := _section_tool("biome_concrete", "Canto del tablero") if buffered else SurfaceTool.new()
	if not buffered:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		for i in range(ceili((view_end - view_start) / 4.0)):
			var s := view_start + i * 4.0
			var end := minf(s + 4.0, view_end)
			var depth := minf(0.45, biomes.deck_drop(s) * _service_blend(s))
			var next_depth := minf(0.45, biomes.deck_drop(end) * _service_blend(end))
			if maxf(depth, next_depth) < 0.03:
				continue
			var a := road_point(s, side * 6.55 * width_at(s) / HALF_WIDTH) + Vector3.UP * 0.025
			var b := road_point(end, side * 6.55 * width_at(end) / HALF_WIDTH) + Vector3.UP * 0.025
			_terrain_quad(st, a, a - Vector3.UP * depth, b - Vector3.UP * next_depth, b, Color.WHITE, Color.WHITE)
	if not buffered:
		var mesh := st.commit()
		if mesh != null and mesh.get_surface_count() > 0:
			_mesh("Canto del tablero", mesh, materials.biome_concrete)

func _section_surface(start: float, finish: float, material: String) -> void:
	if finish > start:
		_road_strip("Calzada", -HALF_WIDTH, HALF_WIDTH, start, finish, 0.025, material)

func _build_curve(points: Array) -> void:
	curve.bake_interval = 5.0 if streamed else 3.0
	for i in points.size():
		var point: Vector2 = points[i]
		var previous: Vector2 = points[maxi(0, i - 1)]
		var next: Vector2 = points[mini(points.size() - 1, i + 1)]
		if streamed:
			# Keep each control point within its own longitudinal interval.
			# Progress lookup relies on the baked points being monotonic in Z.
			var dx_dz := (next.x - previous.x) / (next.y - previous.y)
			var incoming := (previous.y - point.y) / 3.0
			var outgoing := (next.y - point.y) / 3.0
			curve.add_point(Vector3(point.x, 0, point.y),
				Vector3(dx_dz * incoming, 0, incoming), Vector3(dx_dz * outgoing, 0, outgoing))
		else:
			var tangent := (next - previous) / 6.0
			var handle := Vector3(tangent.x, 0, tangent.y)
			curve.add_point(Vector3(point.x, 0, point.y), -handle, handle)
	route_length = curve.get_baked_length()
	end_stop = route_length - STOP_MARGIN

func road_forward(offset: float) -> Vector3:
	offset = clampf(offset, 0.0, route_length)
	return (curve.sample_baked(minf(route_length, offset + 2.0))
		- curve.sample_baked(maxf(0.0, offset - 2.0))).normalized()

func road_point(offset: float, lateral := 0.0) -> Vector3:
	var sample := clampf(offset, 0.0, route_length)
	var center := curve.sample_baked(sample)
	var forward := road_forward(sample)
	center += forward * (offset - sample) + forward.cross(Vector3.UP) * lateral
	center.y = elevation(offset)
	return center

func land_point(offset: float, lateral: float) -> Vector3:
	if not streamed or absf(lateral) <= 11.0:
		return road_point(offset, lateral)
	var edge := signf(lateral) * 11.0
	var point := road_point(offset, edge)
	# Wide landscape cross sections follow the world axis outside the road
	# envelope. Extruding the entire valley along curve normals folds it at bends.
	point.x += lateral - edge
	return point

func progress(point: Vector3) -> float:
	var flat := Vector3(point.x, 0, point.z)
	if not streamed:
		return curve.get_closest_offset(flat)
	var low := 0
	var high := baked.size() - 1
	while high - low > 1:
		var mid := (low + high) / 2
		if baked[mid].z >= point.z:
			low = mid
		else:
			high = mid
	var approximate := float(arc_lengths[low])
	var horizontal := point.x - baked[low].x
	if absf(horizontal) > 8.0 and (city_contains(approximate, horizontal) or _service_coordinate(approximate, horizontal)):
		var edge := signf(horizontal) * 11.0
		for i in 5:
			var difference := road_point(approximate, edge).z - point.z
			if absf(difference) < 0.002:
				break
			var step := difference / maxf(0.30, -road_forward(approximate).z)
			approximate = clampf(approximate + step, 0.0, route_length)
		var projected_lateral := edge + point.x - road_point(approximate, edge).x
		if projected_lateral * signf(edge) >= 10.998:
			return approximate
	var closest := INF
	var offset := 0.0
	for i in range(maxi(0, low - 3), mini(baked.size() - 1, low + 4)):
		var projected := Geometry3D.get_closest_point_to_segment(flat, baked[i], baked[i + 1])
		var difference := flat.distance_squared_to(projected)
		if difference < closest:
			closest = difference
			offset = arc_lengths[i] + baked[i].distance_to(projected)
	return offset

func lateral_offset(point: Vector3, offset: float) -> float:
	var center := curve.sample_baked(offset)
	var horizontal := point.x - center.x
	if streamed and absf(horizontal) > 8.0 and (city_contains(offset, horizontal) or _service_coordinate(offset, horizontal)):
		var edge := signf(horizontal) * 11.0
		var projected_lateral := edge + point.x - road_point(offset, edge).x
		if projected_lateral * signf(edge) >= 10.998:
			return projected_lateral
	return (point - center).dot(road_forward(offset).cross(Vector3.UP))

func width_at(offset: float) -> float:
	if streamed:
		return HALF_WIDTH * biomes.width_factor(offset)
	if profile not in ["cliff", "river"]:
		return HALF_WIDTH
	var stage := offset / route_length
	var tight := smoothstep(0.28, 0.37, stage) * (1.0 - smoothstep(0.64, 0.73, stage))
	return lerpf(HALF_WIDTH, 2.30 if profile == "cliff" else 2.65, tight)

func elevation(offset: float) -> float:
	var t := clampf(offset / route_length, 0.0, 1.0)
	if streamed:
		var mountainous := profile in ["sierra", "cliff"]
		var height := 8.8 if mountainous else 2.65
		var wave := sin(offset * 0.0032 * distance_factor) * height + sin(offset * 0.0075 * distance_factor) * height * 0.21
		var near_town := minf(offset, route_length - offset)
		var town_fade := smoothstep(122.0, 315.0, near_town)
		return biomes.road_height(offset, wave * lerpf(0.22, 1.0, town_fade), 1.0)
	match profile:
		"cliff": return -38.0 * smoothstep(0.18, 0.83, t) + sin(t * TAU * 2.0) * 1.28
		"sierra": return 15.0 * sin(t * PI) * sin(t * PI) + sin(t * TAU * 2.0) * 2.4
		"river": return 2.4 * smoothstep(0.29, 0.41, t) * (1.0 - smoothstep(0.63, 0.75, t))
	return sin(t * PI * 2.0) * 1.42

func roughness(offset: float) -> float:
	var stage := offset / route_length
	if width_at(offset) < 3.8:
		return 0.038 if profile == "river" else 0.069
	if stage < 0.13:
		return 0.031
	return 0.010

func tire_height(point: Vector3) -> float:
	var offset := progress(point)
	var x := lateral_offset(point, offset)
	var amplitude := roughness(offset)
	var t := offset / route_length
	var on_bridge := not streamed and t >= 0.38 and t <= 0.65
	var deck := 0.083 if profile == "river" and on_bridge else 0.025
	var ground := elevation(offset)
	if streamed:
		var urban_height := drive_surface_height(offset, x)
		if urban_height < INF:
			return urban_height
		if absf(x) > shoulder_at(offset, x):
			deck = 0.0
			ground = scenery_height(offset, x)
		elif x > HALF_WIDTH + 0.08 and _service_pad_at(offset):
			deck = 0.015
		for bump in speed_cushions:
			var weight := absf(offset - bump) / 1.5
			if weight < 1.0 and absf(x - 2.60) <= 1.35:
				deck += 0.094 * (1.0 - weight)
	return ground + deck + amplitude * (0.50 * sin(offset * 2.2 + x * 0.86) + 0.36 * sin(offset * 3.91 - x * 1.73))

func surface_normal(offset: float) -> Vector3:
	var forward := road_forward(offset)
	var slope := (elevation(offset + 2.0) - elevation(offset - 2.0)) / 4.0
	return (Vector3.UP - forward * slope).normalized()

func cliff_edge(offset: float) -> bool:
	if streamed:
		var kind := biomes.kind_at(offset)
		return kind in [RouteBiomes.GALLERY, RouteBiomes.RAIL_GORGE] and width_at(offset) < 4.9
	return profile in ["cliff", "river"] and width_at(offset) < 3.7

func shoulder_at(offset: float, lateral: float) -> float:
	if yard_reach > 0.0 and lateral > 0.0 and offset >= yard_range.x and offset <= yard_range.y:
		return yard_reach
	if base_departure and offset <= YARD_END + 10.0 and lateral > 0.0:
		return lerpf(10.8, 6.55, smoothstep(YARD_END - 20.0, YARD_END + 10.0, offset))
	if offset < pickup_offset + 43.0 and lateral > 0.0 and pickup_lateral > 4.0:
		return 9.2
	if lateral > 0.0:
		for key: String in services:
			if (not streamed or key.begins_with("taller")) and absf(float(services[key]) - offset) < 17.0:
				return 9.2
	return width_at(offset) + (0.32 if cliff_edge(offset) else 1.35)

## Superficie bajo el camión según la posición lateral: la banquina es ripio compactado y fuera de ella
## hay tierra suelta; los paradores y las calles de poblado son firmes.
func surface_at(offset: float, lateral: float) -> String:
	if service_road_height(offset, lateral) < INF:
		return "concrete"
	var edge := absf(lateral) - width_at(offset)
	if edge <= 0.15:
		return "asphalt"
	if edge <= 1.35:
		return "ripio"
	return "dirt"

func driving_limit(offset: float, lateral: float) -> float:
	var shoulder := shoulder_at(offset, lateral)
	if not streamed or biome_clearance(offset) < 21.0:
		return shoulder
	return biomes.roadside_limit(offset, width_at(offset), shoulder)

func _service_pad_at(offset: float) -> bool:
	if base_departure and offset <= YARD_END:
		return true
	if pickup_lateral > HALF_WIDTH and absf(offset - (pickup_offset + 4.0)) <= 26.0:
		return true
	for key: String in services:
		if (not streamed or key.begins_with("taller")) and absf(float(services[key]) - offset) <= 16.0:
			return true
	return false

func _cushion(offset: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [[-1.5, 0.0], [0.0, 1.5]]:
		var a := float(side[0])
		var b := float(side[1])
		var near_y := 0.029 + (0.094 if a == 0.0 else 0.0)
		var far_y := 0.029 + (0.094 if b == 0.0 else 0.0)
		_quad(st, road_point(offset + a, 1.25) + Vector3.UP * near_y,
			road_point(offset + a, 3.95) + Vector3.UP * near_y,
			road_point(offset + b, 3.95) + Vector3.UP * far_y,
			road_point(offset + b, 1.25) + Vector3.UP * far_y, 0.0)
	_mesh("Reductor", st.commit(), materials.yellow)
	_sign(offset - 26.0, "REDUCTOR", "stop")

func _road_strip(label: String, x0: float, x1: float, s0: float, s1: float, y: float, mat: String, fixed_width := false) -> void:
	var buffered := _buffering
	var st := _section_tool(mat, label) if buffered else SurfaceTool.new()
	if not buffered:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := maxi(1, ceili((s1 - s0) / 4.0))
	for i in count:
		var a := lerpf(s0, s1, float(i) / count)
		var b := lerpf(s0, s1, float(i + 1) / count)
		var aw := 1.0 if fixed_width else width_at(a) / HALF_WIDTH
		var bw := 1.0 if fixed_width else width_at(b) / HALF_WIDTH
		var points := [road_point(a, x0 * aw), road_point(a, x1 * aw),
			road_point(b, x1 * bw), road_point(b, x0 * bw)]
		var uvs := [Vector2(0.0, a), Vector2(1.0, a), Vector2(1.0, b), Vector2(0.0, b)]
		for vertex in [0, 3, 2, 0, 2, 1]:
			st.set_normal(Vector3.UP)
			st.set_uv(uvs[vertex])
			st.add_vertex(points[vertex] + Vector3.UP * y)
	if not buffered:
		_mesh(label, st.commit(), materials[mat])

func _center_markings() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for start in range(ceili((view_start - 3.0) / 12.0) * 12 + 3, int(view_end) - 4, 12):
		if width_at(start) < 3.5:
			continue
		_quad(st, road_point(start, -0.09), road_point(start, 0.09),
			road_point(start + 4, 0.09), road_point(start + 4, -0.09), 0.039)
	_mesh("EjeVial", st.commit(), materials.yellow)

func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, y: float) -> void:
	for v in [a, d, c, a, c, b]:
		st.set_normal(Vector3.UP)
		st.add_vertex(v + Vector3.UP * y)

func _scenery(seed_value: int, from: float, to: float) -> void:
	if not streamed:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var tropical: bool = department in TROPICS or profile == "river" or origin_town in ["Coroico", "Caranavi", "Villa Tunari"]
	var high: bool = department in HIGHLANDS and not tropical
	var palms: bool = department in ["Pando", "Beni", "Santa Cruz"]
	var yungas: bool = origin_town in ["Coroico", "Caranavi"]
	var plants: Dictionary = _plant_acc.get(_page_key, {}) if streamed else {}
	var forest_size := 150 if tropical else (34 if high else 96)
	if fluid:
		forest_size = ceili(forest_size * 0.55)
	# Each chunk holds a quarter of the page's groves, shrubs and clumps.
	var share := 4.0
	for side: float in [-1.0, 1.0]:
		var groves := 3
		for grove in groves:
			var grove_s := lerpf(from, to, (grove + rng.randf()) / groves)
			var grove_x := rng.randf_range(13.0, 150.0 if not high else 90.0)
			var count := ceili(float(forest_size) / (groves * share))
			for i in count:
				var s := clampf(grove_s + rng.randfn(0.0, 16.0), from + 2.0, to - 1.0)
				var x := side * clampf(absf(grove_x + rng.randfn(0.0, 16.0)), 11.5, 250.0)
				if _scenery_reserved(s, x) or rng.randf() > biomes.density(s):
					continue
				var ground := _ground_fast(s, x)
				if biomes.flooded(self, s, x, ground) or ground - _ground_fast(s, signf(x) * 8.0) > 70.0:
					continue
				if absf(_ground_fast(s, x + 5.0) - _ground_fast(s, x - 5.0)) > 7.5:
					continue
				var kind := "latifoliado"
				var roll := rng.randf()
				if tropical:
					kind = "palmera" if palms and roll < 0.28 else "latifoliado"
					# Yungas: ferns in the understory of the broadleaf stands.
					if yungas and roll >= 0.28 and roll < 0.7:
						kind = "helecho"
					elif yungas and roll >= 0.7 and roll < 0.8:
						kind = "platano"
				elif high:
					kind = "eucalipto" if roll < 0.55 else ("conifera" if roll < 0.78 else "tola")
				else:
					# Valleys: tall eucalyptus dominates; elsewhere the mix is as before.
					var valley := biomes.kind_at(s) == biomes.GRASSLAND
					# Conifers in the valleys sit above the eucalyptus band, so a few pines remain among them.
					kind = "eucalipto" if roll < (0.7 if valley else 0.42) else ("conifera" if roll < (0.85 if valley else 0.62) else "latifoliado")
				# Two crown variants per type come from scale and tint on the same mesh (no extra draw calls).
				var crown_b := rng.randf() < 0.5
				var tree_height := 0.0
				match kind:
					"palmera": tree_height = rng.randf_range(7.0, 12.5)
					"eucalipto": tree_height = rng.randf_range(10.0, 19.0)
					"conifera": tree_height = rng.randf_range(6.0, 14.0)
					"tola": tree_height = rng.randf_range(1.2, 1.8)
					"helecho": tree_height = rng.randf_range(1.0, 1.6)
					"platano": tree_height = rng.randf_range(1.2, 1.9)
					_: tree_height = rng.randf_range(6.5, 13.0) if tropical else rng.randf_range(4.0, 9.0)
				# Trees beside the road stay at 6 m or less so they do not hide the signs and the view.
				if absf(x) < 18.0 and kind != "tola" and kind != "helecho" and kind != "platano":
					tree_height = minf(tree_height, 6.0)
				var spread := tree_height * rng.randf_range(0.8, 1.15) * (0.82 if crown_b else 1.1)
				var tone := Color(rng.randf_range(0.62, 1.0), rng.randf_range(0.80, 1.0), rng.randf_range(0.40, 0.75))
				if crown_b:
					tone = tone.lerp(Color(0.55, 0.85, 0.35), 0.35)
				if kind == "tola":
					# Darker olive green, close to Color(0.30, 0.34, 0.18), varied a little per shrub.
					tone = Color(rng.randf_range(0.9, 1.05), rng.randf_range(0.9, 1.05), rng.randf_range(0.9, 1.05))
				if high:
					tone = Color(rng.randf_range(0.85, 1.0), rng.randf_range(0.78, 0.95), rng.randf_range(0.45, 0.65))
				var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled_local(Vector3(spread, tree_height, spread))
				var cell := int(floor(s / TREE_CHUNK))
				var at := land_point(s, x)
				_plant(plants, kind, cell, Transform3D(basis, Vector3(at.x, ground - 0.35, at.z)), tone)
		# Roadside shrubs, boulders and grass tufts in clumps.
		var shrubs := ceili((14 if fluid else 26) / share) + (ceili(10.0 / share) if high else 0)
		for i in shrubs:
			var s := rng.randf_range(from, to)
			var x := side * rng.randf_range(9.0, 34.0)
			if _scenery_reserved(s, x):
				continue
			var ground := _ground_fast(s, x)
			if biomes.flooded(self, s, x, ground):
				continue
			var at := land_point(s, x)
			var scale := rng.randf_range(0.5, 1.5)
			if i % 4 == 0 or (high and i % 2 == 0):
				var rock_tone := Color(rng.randf_range(0.42, 0.56), rng.randf_range(0.38, 0.5), rng.randf_range(0.34, 0.46))
				_plant(plants, "roca", int(floor(s / 280.0)), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled_local(Vector3(scale * 1.7, scale * 1.2, scale * 1.4)),
					Vector3(at.x, ground - 0.12, at.z)), rock_tone)
			else:
				var bush_tone := Color(rng.randf_range(0.7, 1.0), rng.randf_range(0.75, 1.0), rng.randf_range(0.6, 0.9))
				if high:
					bush_tone = Color(0.92, 0.80, 0.52)
				_plant(plants, "arbusto", int(floor(s / 280.0)), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled_local(Vector3(scale * 1.5, scale * 1.1, scale * 1.3)),
					Vector3(at.x, ground - 0.05, at.z)), bush_tone)
		# Highland shrubs: denser tola close to the road, 1.2-1.8 m tall.
		if high:
			for i in ceili(12.0 / share):
				var s := rng.randf_range(from, to)
				var x := side * rng.randf_range(6.0, 14.0)
				if _scenery_reserved(s, x) or biomes.density(s) < 0.15:
					continue
				var ground := _ground_fast(s, x)
				if biomes.flooded(self, s, x, ground):
					continue
				var at := land_point(s, x)
				var th := rng.randf_range(1.2, 1.8)
				_plant(plants, "tola", int(floor(s / 280.0)), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled_local(Vector3(th, th, th)),
					Vector3(at.x, ground - 0.05, at.z)), Color.WHITE)
		var clumps := ceili((28 if fluid else 54) / share)
		for i in clumps:
			var s := rng.randf_range(from, to)
			var x := side * rng.randf_range(7.4, 48.0)
			if _scenery_reserved(s, x) or biomes.density(s) < 0.15 or absf(_ground_fast(s, x + 2.0) - _ground_fast(s, x - 2.0)) > 2.0:
				continue
			var tuft_tone := Color(rng.randf_range(0.8, 1.0), rng.randf_range(0.82, 1.0), rng.randf_range(0.55, 0.85))
			if high:
				# Two varieties of paja brava: straw and greener.
				tuft_tone = Color(1.0, 0.86, 0.50) if rng.randf() < 0.5 else Color(0.82, 0.9, 0.56)
			for j in rng.randi_range(4, 7):
				var ts := s + rng.randf_range(-2.4, 2.4)
				var tx := x + rng.randf_range(-2.4, 2.4)
				var ground := _ground_fast(ts, tx)
				if absf(tx) < width_at(ts) + 2.5 or biomes.flooded(self, ts, tx, ground) or _scenery_reserved(ts, tx):
					continue
				var at := land_point(ts, tx)
				# Floodplain grass grows taller than the grass on the other plains.
				var h := rng.randf_range(0.7, 1.5) * (1.9 if biomes.kind_at(ts) == biomes.FLOODPLAIN else 1.0)
				# Altiplano clumps are paja brava; the other plains keep the grass tufts.
				_plant(plants, "paja" if high else "mata", int(floor(ts / TREE_CHUNK)), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled_local(Vector3(h * 1.3, h, h * 1.3)),
					Vector3(at.x, ground - 0.03, at.z)), tuft_tone)
		_moxos_scenery(plants, rng, from, to, side)
	_abandoned_houses(from, to)
	# Street lights just outside each town, on both edges of the road (poles every 25 m, 7 m high).
	for side: float in [-1.0, 1.0]:
		for i in range(ceili(from / 25.0) * 25, int(to), 25):
			var offset := float(i)
			if _in_town(offset) or not (_in_town(offset + 50.0) or _in_town(offset - 50.0)):
				continue
			var at := road_point(offset, side * (width_at(i) + 1.6))
			_plant(plants, "farol", int(floor(offset / 280.0)), Transform3D(Basis.from_scale(Vector3(1.0, 7.0, 1.0)), at + Vector3.DOWN * 0.02), Color.WHITE)
	# Delineator posts every 25 m on both edges (one MultiMesh per chunk).
	for side: float in [-1.0, 1.0]:
		for i in range(ceili(from / 25.0) * 25, int(to), 25):
			var edge := width_at(i) + (0.22 if cliff_edge(i) else 1.02)
			if can_drive_city(i, side * edge):
				continue
			var at := road_point(i, side * edge)
			_plant(plants, "poste", int(floor(i / 280.0)), Transform3D(Basis.looking_at(road_forward(i)), at + Vector3.DOWN * 0.02), Color.WHITE)
	if streamed:
		_plant_acc[_page_key] = plants
	else:
		_emit_plants(plants)

## Los árboles se agrupan en tramos de ~56 m: cada MultiMesh se descarta por frustum y por rango
## de visibilidad por separado, en vez de dibujar medio tramo cargado desde lejos.
const TREE_CHUNK := 56.0

## Llanos de Moxos: pajonal, termite mounds, motacú groups and cattle herds (MultiMesh only).
func _moxos_scenery(plants: Dictionary, rng: RandomNumberGenerator, from: float, to: float, side: float) -> void:
	# Reed clumps where the ground is wet, 10-16 m out, along the water edge.
	for i in 5:
		var s := rng.randf_range(from, to)
		var x := side * rng.randf_range(10.0, 16.0)
		if biomes.kind_at(s) != biomes.FLOODPLAIN or _scenery_reserved(s, x) or biomes.wetness(s, x) < 0.35:
			continue
		var at := land_point(s, x)
		_plant(plants, "junco", 0, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled_local(Vector3(1.0, rng.randf_range(0.9, 1.3), 1.0)),
			Vector3(at.x, _ground_fast(s, x) - 0.05, at.z)), Color(rng.randf_range(0.85, 1.0), rng.randf_range(0.9, 1.0), rng.randf_range(0.7, 0.95)))
	# Palms standing in the flooded ground beside the road: the trunks rise out of the water.
	if rng.randf() < 0.3:
		var ps := rng.randf_range(from, to)
		var px := side * rng.randf_range(14.0, 26.0)
		if biomes.kind_at(ps) == biomes.FLOODPLAIN and not _scenery_reserved(ps, px):
			var pg := _ground_fast(ps, px)
			if biomes.flooded(self, ps, px, pg):
				var pat := land_point(ps, px)
				var ph := rng.randf_range(6.0, 9.0)
				_plant(plants, "palmera", int(floor(ps / TREE_CHUNK)), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled_local(Vector3(ph * 0.8, ph, ph * 0.8)),
					Vector3(pat.x, pg - 0.35, pat.z)), Color(0.9, 1.0, 0.8))
	# Pajonal: dense tall grass 5-20 m from the road, dry straw and green tones, variable height.
	for i in 4:
		var s := rng.randf_range(from, to)
		var x := side * rng.randf_range(5.0, 20.0)
		if biomes.kind_at(s) != biomes.FLOODPLAIN or absf(x) < width_at(s) + 2.5 or _scenery_reserved(s, x):
			continue
		var ground := _ground_fast(s, x)
		if biomes.flooded(self, s, x, ground):
			continue
		var at := land_point(s, x)
		var h := rng.randf_range(0.8, 2.2)
		var tone := Color(0.93, 0.82, 0.48) if rng.randf() < 0.5 else Color(rng.randf_range(0.7, 0.95), rng.randf_range(0.9, 1.0), rng.randf_range(0.5, 0.7))
		_plant(plants, "mata", int(floor(s / TREE_CHUNK)), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled_local(Vector3(h * 1.3, h, h * 1.3)),
			Vector3(at.x, ground - 0.03, at.z)), tone)
	# Termite mounds: brown cones 0.6-1.5 m tall, about one every 25 m on each side, 6-40 m out.
	var k := ceili(from / 25.0)
	while float(k) * 25.0 < to:
		var s := float(k) * 25.0 + rng.randf_range(0.0, 10.0)
		k += 1
		var x := side * rng.randf_range(6.0, 40.0)
		if s >= to or biomes.kind_at(s) != biomes.FLOODPLAIN or _scenery_reserved(s, x):
			continue
		var ground := _ground_fast(s, x)
		if biomes.flooded(self, s, x, ground):
			continue
		var at := land_point(s, x)
		var h := rng.randf_range(0.6, 1.5)
		_plant(plants, "termitero", 0, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled_local(Vector3(0.6, h, 0.6)),
			Vector3(at.x, ground - 0.02, at.z)), Color(rng.randf_range(0.85, 1.0), rng.randf_range(0.85, 1.0), rng.randf_range(0.85, 1.0)))
	# Motacú grove: a group of 3-6 palms 15-40 m out on one tree cell, about one page in two (2 draw calls).
	if side > 0.0 and rng.randf() < 0.03:
		var gs := rng.randf_range(from, to)
		var gx := side * rng.randf_range(15.0, 40.0)
		var grove := rng.randi_range(3, 6) if biomes.kind_at(gs) == biomes.FLOODPLAIN else 0
		for j in grove:
			var s := clampf(gs + rng.randf_range(-6.0, 6.0), from + 2.0, to - 1.0)
			var x := gx + rng.randf_range(-4.0, 4.0)
			if _scenery_reserved(s, x):
				continue
			var ground := _ground_fast(s, x)
			if biomes.flooded(self, s, x, ground):
				continue
			var at := land_point(s, x)
			var height := rng.randf_range(7.0, 11.0)
			var spread := height * rng.randf_range(0.8, 1.0)
			_plant(plants, "palmera", int(floor(gs / TREE_CHUNK)), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled_local(Vector3(spread, height, spread)),
				Vector3(at.x, ground - 0.35, at.z)), Color(rng.randf_range(0.8, 1.0), rng.randf_range(0.9, 1.0), rng.randf_range(0.6, 0.85)))
func _plant(plants: Dictionary, kind: String, cell: int, pose: Transform3D, tone: Color) -> void:
	var key := "%s:%d" % [kind, cell]
	if not plants.has(key):
		plants[key] = {"poses": [] as Array[Transform3D], "tones": [] as Array[Color]}
	plants[key].poses.append(pose)
	plants[key].tones.append(tone)

func _emit_plants(plants: Dictionary) -> void:
	var parent := page_parent if page_parent != null else self
	for key: String in plants:
		var kind := key.get_slice(":", 0)
		var cell := int(key.get_slice(":", 1))
		var group: Dictionary = plants[key]
		var tree := kind in ["latifoliado", "conifera", "eucalipto", "palmera"]
		# The node sits at the real centre of its instances, so visibility ranges are measured from there.
		var origin := Vector3.ZERO
		for pose: Transform3D in group.poses:
			origin += pose.origin
		origin /= maxf(1.0, float(group.poses.size()))
		if tree:
			origin.y = 0.0
		for lod in (2 if tree else 1):
			var multi := MultiMesh.new()
			multi.transform_format = MultiMesh.TRANSFORM_3D
			multi.use_colors = true
			multi.mesh = PlantMeshes.baked(kind, lod)
			multi.instance_count = group.poses.size()
			# Un solo buffer por MultiMesh (16 floats por instancia) en vez de una llamada por instancia.
			var data := PackedFloat32Array()
			data.resize(multi.instance_count * 16)
			var w := 0
			for i in multi.instance_count:
				var pose: Transform3D = group.poses[i]
				var tone: Color = group.tones[i]
				var o := pose.origin - origin
				var b := pose.basis
				data[w] = b.x.x; data[w + 1] = b.y.x; data[w + 2] = b.z.x; data[w + 3] = o.x
				data[w + 4] = b.x.y; data[w + 5] = b.y.y; data[w + 6] = b.z.y; data[w + 7] = o.y
				data[w + 8] = b.x.z; data[w + 9] = b.y.z; data[w + 10] = b.z.z; data[w + 11] = o.z
				data[w + 12] = tone.r; data[w + 13] = tone.g; data[w + 14] = tone.b; data[w + 15] = tone.a
				w += 16
			multi.buffer = data
			var node := MultiMeshInstance3D.new()
			node.name = "%s %d%s" % [kind.capitalize(), cell, "" if lod == 0 else " lejano"]
			node.multimesh = multi
			node.position = origin
			node.cast_shadow = SkyEnvironment.object_shadow(lod == 0 and tree and not fluid)
			if kind in ["mata", "paja"]:
				node.visibility_range_end = 75.0 if fluid else 90.0
			if tree:
				var cutoff := 120.0 if fluid else 190.0
				# Both LODs share the node origin, so an exact switch with no hysteresis
				# leaves no band where neither is drawn (a margin hid trees near the cutoff).
				if lod == 0:
					node.visibility_range_end = cutoff
				else:
					node.visibility_range_begin = cutoff
			parent.add_child(node)

func _guardrails() -> void:
	if not streamed:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var posts: Array[Transform3D] = []
	var step := 3.0
	var any := false
	for side: float in [-1.0, 1.0]:
		var previous := false
		var s := ceili(maxf(view_start, 12.0) / step) * step
		while s <= minf(view_end, end_stop):
			var needed := _needs_rail(s, side)
			if needed:
				var base := road_point(s, side * (width_at(s) + 0.95))
				posts.append(Transform3D(Basis.looking_at(road_forward(s)), base + Vector3.UP * 0.42))
				if previous:
					var before := s - step
					var a := road_point(before, side * (width_at(before) + 0.95))
					for band in [[0.30, 0.62], [0.62, 0.92]]:
						_rail_quad(st, a, base, band[0], band[1])
					any = true
			previous = needed
			s += step
	if any:
		_mesh("Barandilla", st.commit(), materials.guardrail).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not posts.is_empty():
		var box := BoxMesh.new()
		box.size = Vector3(0.11, 0.86, 0.13)
		_batch("Postes de baranda", box, posts, "guardrail")

func _chevrons() -> void:
	var boards: Array[Transform3D] = []
	var poles: Array[Transform3D] = []
	for s in range(ceili(maxf(view_start, 290.0) / 12.0) * 12, int(minf(view_end, end_stop - 120.0)), 12):
		var turn := road_forward(s - 10.0).signed_angle_to(road_forward(s + 10.0), Vector3.UP)
		if absf(turn) < 0.22 or biome_clearance(s) < 24.0:
			continue
		var side := 1.0 if turn > 0.0 else -1.0
		var at := road_point(s, side * (width_at(s) + 2.0))
		at.y = _ground_fast(s, side * (width_at(s) + 2.0))
		var toward_road := road_forward(s).cross(Vector3.UP) * -side
		poles.append(_transform(at + Vector3.UP * 0.95, Vector3(0.09, 1.9, 0.09)))
		boards.append(Transform3D(Basis.looking_at(toward_road).scaled_local(Vector3(0.95, 0.95, 0.05)), at + Vector3.UP * 1.9))
	if not boards.is_empty():
		_batch("Chevrones", BoxMesh.new(), boards, "yellow")
		_batch("Postes de chevron", BoxMesh.new(), poles, "black")

func _rail_quad(st: SurfaceTool, a: Vector3, b: Vector3, low: float, high: float) -> void:
	for point in [a + Vector3.UP * low, a + Vector3.UP * high, b + Vector3.UP * high, a + Vector3.UP * low, b + Vector3.UP * high, b + Vector3.UP * low]:
		st.set_normal(Vector3.UP)
		st.add_vertex(point)

func _needs_rail(offset: float, side: float) -> bool:
	if offset < 282.0 or offset > end_stop - 120.0 or biome_clearance(offset) < 24.0:
		return false
	var kind := biomes.kind_at(offset)
	var width := width_at(offset)
	if kind >= 0 and RouteBiomes.RAIL_EDGE.has(kind) and width < 5.5:
		return false
	if city_contains(offset, side * 20.0):
		return false
	return elevation(offset) - _ground_fast(offset, side * (width + 5.0)) > 1.35

func _build_roadside_props() -> void:
	for entry in roadside_props:
		if entry is not Dictionary or not entry.has("distance_m"):
			continue
		var offset := START + float(entry.distance_m)
		var lateral := float(entry.get("lateral_m", 18.0))
		var yaw := deg_to_rad(float(entry.get("yaw_deg", 0.0)))
		if reverse_props:
			offset = end_stop - float(entry.distance_m)
			lateral = -lateral
			yaw += PI
		if offset < maxf(view_start, START) or offset >= minf(view_end, end_stop) or absf(lateral) <= shoulder_at(offset, lateral):
			continue
		var packed := _prop_scenes.get(String(entry.get("scene", ""))) as PackedScene
		if packed == null:
			continue
		var object := packed.instantiate()
		if object is Node3D:
			object.position = land_point(offset, lateral)
			object.position.y = scenery_height(offset, lateral)
			object.basis = Basis.looking_at(road_forward(offset)).rotated(Vector3.UP, yaw)
			page_parent.add_child(object)
		else:
			object.free()

## ¿Algún objeto junto a la vía (poste, señal) corta la visual entre dos puntos? Solo se mira la parte
## horizontal del segmento y los objetos cerca de él; es barato y sirve para la cámara de enganche.
## Props de la vía cerca del camión: se recalculan cada 10 pasos o al moverse 8 m (no se recorre la lista entera).
var _prop_cache: Array = []
var _prop_cache_s := -INF
var _prop_cache_ticks := 0

func _nearby_prop_bases(s: float) -> Array:
	_prop_cache_ticks += 1
	if _prop_cache_ticks < 10 and absf(s - _prop_cache_s) < 8.0:
		return _prop_cache
	_prop_cache_ticks = 0
	_prop_cache_s = s
	_prop_cache = []
	for entry in roadside_props:
		if entry is not Dictionary or not entry.has("distance_m"):
			continue
		var offset := START + float(entry.distance_m)
		var lateral := float(entry.get("lateral_m", 18.0))
		if reverse_props:
			offset = end_stop - float(entry.distance_m)
			lateral = -lateral
		if absf(offset - s) > 30.0:
			continue
		var base := land_point(offset, lateral)
		base.y = scenery_height(offset, lateral)
		_prop_cache.append(base)
	return _prop_cache

func view_blocked(from: Vector3, to: Vector3) -> bool:
	var seg := to - from
	var len2 := seg.x * seg.x + seg.z * seg.z
	for base: Vector3 in _nearby_prop_bases(progress(from)):
		var t := 0.0 if len2 < 0.000001 else clampf(((base.x - from.x) * seg.x + (base.z - from.z) * seg.z) / len2, 0.0, 1.0)
		var p := from.lerp(to, t)
		var near := Vector2(p.x - base.x, p.z - base.z).length() < 1.5
		if near and p.y > base.y - 0.5 and p.y < base.y + 7.0:
			return true
	return false

func _nearest_service_center(offset: float) -> float:
	if service_centers.is_empty():
		return -INF
	var index := service_centers.bsearch(offset)
	if index == service_centers.size():
		return service_centers[-1]
	if index == 0 or service_centers[index] - offset <= offset - service_centers[index - 1]:
		return service_centers[index]
	return service_centers[index - 1]

func _near_service_center(offset: float) -> float:
	var center := _nearest_service_center(offset)
	return center if absf(center - offset) <= HighwayServices.APRON_HALF_LENGTH else -INF

func _service_coordinate(offset: float, lateral: float) -> bool:
	return lateral > 0.0 and lateral < HighwayServices.APRON_WIDTH + 5.0 and _near_service_center(offset) > -INF

func service_road_height(offset: float, lateral: float) -> float:
	if lateral <= 4.75 or lateral > HighwayServices.APRON_WIDTH:
		return INF
	var center := _near_service_center(offset)
	if center == -INF:
		return INF
	var width := width_at(offset)
	if lateral <= width:
		return INF
	if lateral > HighwayServices.apron_edge(center, offset, width):
		return INF
	return elevation(offset) + HighwayServices.apron_lift(lateral, width)

func drive_surface_height(offset: float, lateral: float) -> float:
	var service := service_road_height(offset, lateral)
	return service if service < INF else city_road_height(offset, lateral)

func can_drive_side_road(offset: float, lateral: float) -> bool:
	return service_road_height(offset, lateral) < INF or can_drive_city(offset, lateral)

func biome_clearance(offset: float) -> float:
	var center := _nearest_service_center(offset)
	var distance := maxf(0.0, absf(center - offset) - HighwayServices.APRON_HALF_LENGTH)
	if services.has("taller"):
		distance = minf(distance, absf(float(services.taller) - offset))
	return minf(distance, absf(road_control - offset))

func _scenery_reserved(offset: float, lateral: float) -> bool:
	if base_departure and offset < YARD_END + 22.0 and lateral > 0.0 and lateral < 100.0:
		return true
	if city_contains(offset, lateral) or (_in_town(offset) and absf(lateral) < 44.0):
		return true
	if lateral > 4.8 and lateral < 67.0 and _near_service_center(offset) > -INF:
		return true
	return absf(lateral) < 28.0 and biome_clearance(offset) < 23.0

func _in_town(offset: float) -> bool:
	return offset > 8.0 and (offset < 233.0 or absf(offset - end_stop) < 161.0)

func _configure_cities() -> void:
	if cities_configured:
		return
	cities_configured = true
	if not streamed:
		return
	var keep_clear := PackedFloat32Array([pickup_offset, end_stop])
	for stop: float in services.values():
		keep_clear.append(stop)
	for town: String in [origin_town, target_town]:
		if not String(settlement_scene_paths.get(town, "")).is_empty():
			continue
		var is_origin := town == origin_town
		if BolivianCity.CITY_PROFILES.has(town):
			HouseLots.warm()
			var big := BolivianCity.BIG_CITIES.has(town)
			var first := 25.0 if is_origin else maxf(283.0, route_length - (BolivianCity.CITY_RESERVE + 44.0 if big else 258.0))
			var last := minf(25.0 + BolivianCity.CITY_RESERVE if big else 260.0, route_length * 0.40) if is_origin else route_length - 44.0
			var yard_until := YARD_END + 30.0 if is_origin and base_departure else -INF
			var city := BolivianCity.new(town, first, last, keep_clear, yard_until)
			# Borde del lote del jugador (x del lote + ~4 m); sin patio, el borde fijo de la ciudad.
			if is_origin and base_departure and yard_reach > 0.0:
				city.yard_x1 = yard_reach + 2.0
			if is_origin and pickup_urban:
				city.lot_stop = pickup_offset
			cities[town] = city
			settlements[town] = city
		else:
			var first := 29.0 if is_origin else maxf(284.0, route_length - 192.0)
			var last := 179.0 if is_origin else route_length - 42.0
			var place_department := department if is_origin else target_department
			settlements[town] = RuralVillage.new(town, first, last, place_department)

func city_contains(offset: float, lateral: float) -> bool:
	_configure_cities()
	for layout in settlements.values():
		if layout.contains(offset, lateral):
			return true
	return false

func city_relief_scale(offset: float) -> float:
	_configure_cities()
	var factor := 1.0
	for layout in settlements.values():
		var distance := maxf(layout.start - offset, offset - layout.finish)
		factor = minf(factor, smoothstep(9.0, 98.0, distance))
	return factor

func can_drive_city(offset: float, lateral: float) -> bool:
	_configure_cities()
	if absf(lateral) < 4.0:
		return false
	for layout in settlements.values():
		if layout.road_contains(offset, lateral):
			return true
	return false

func city_road_height(offset: float, lateral: float) -> float:
	_configure_cities()
	if absf(lateral) < 4.0:
		return INF
	for layout in settlements.values():
		if layout.road_contains(offset, lateral):
			return layout.road_height(self, offset, lateral)
	return INF

func _settlement_page_steps(town: String, arriving: bool) -> Array[Callable]:
	var layout = settlements[town]
	if view_start > layout.finish + 6.0 or view_end < layout.start - 6.0:
		return []
	var district := Node3D.new()
	district.name = "PuebloDestino" if arriving else "PuebloOrigen"
	page_parent.add_child(district)
	return layout.page_steps(self, district, view_start, view_end)

func _settlement(town: String, center: float, arriving: bool) -> void:
	var scene_path: String = settlement_scene_paths.get(town, "")
	if not scene_path.is_empty() and _settlement_scenes.has(scene_path):
		if center >= view_start and center < view_end:
			var packed := _settlement_scenes[scene_path] as PackedScene
			var instance := packed.instantiate()
			if instance is Node3D:
				var x := -46.0 if arriving else -35.0
				instance.position = land_point(center, x)
				instance.position.y = scenery_height(center, x)
				instance.basis = Basis.looking_at(road_forward(center))
				page_parent.add_child(instance)
				return
			instance.free()
		else:
			return
	var area := RuralYard.new()
	area.name = "Pueblo" + ("Destino" if arriving else "Origen")
	var buildings := 0
	for lot in fallback_lots(town, center, arriving):
		var at: float = lot.s
		if at < view_start or at >= view_end:
			continue
		var side: float = lot.side
		var x: float = lot.x
		var point := land_point(at, x)
		var high := maxf(scenery_height(at - 5.5, x), scenery_height(at + 5.5, x))
		point.y = maxf(high, scenery_height(at, x)) + 0.15
		var forward := road_forward(at)
		var yaw := atan2(-forward.x, -forward.z) + side * PI / 2.0
		area.add_lot(point, Vector3(10.5, 0.60, 11.9), yaw)
		area.add_town_house(point, int(lot.style), 0, yaw)
		buildings += 1
	if buildings == 0:
		area.free()
		return
	page_parent.add_child(area)
	area.finish_town()

## Casas del pueblo alterno (cuadricula junto a la carretera) como {s, x, w, d, side, style}.
## Cumple las reglas del pueblo: nada en pendiente, agua ni barrancos, y sin casas sueltas
## (si quedan menos de tres, no se construye ninguna).
func fallback_lots(town: String, center: float, arriving: bool) -> Array[Dictionary]:
	var lots: Array[Dictionary] = []
	for side: float in [-1.0, 1.0]:
		for i in 4:
			var at := center + (i - 2.0) * 17.0 + (7.0 if side > 0.0 else 0.0)
			if side > 0.0 and base_departure and not arriving and at < YARD_END + 24.0:
				continue
			var x := side * (19.2 + float(i % 3) * 3.7)
			if streamed and not RuralVillage.buildable(self, at, x, 10.5, 11.9):
				continue
			lots.append({"s": at, "x": x, "w": 10.5, "d": 11.9, "side": side,
				"style": posmod(town.hash() + i + int(side), 3)})
	if lots.size() < 3:
		lots.clear()
	return lots

## Casas abandonadas sueltas en el campo, la unica excepcion a "ninguna casa aislada": pocas por
## tramo, mas en el altiplano (Oruro, Potosi, La Paz), lejos de pueblos, agua y carretera.
func abandoned_sites(from: float, to: float) -> Array[Dictionary]:
	var sites: Array[Dictionary] = []
	if not streamed:
		return sites
	var altiplano := department in ["Oruro", "Potosí", "La Paz"] and profile in ["sierra", "valley"]
	var chance := 0.30 if altiplano else (0.10 if department in TROPICS else 0.16)
	var cell_length := 1100.0
	for cell in range(maxi(floori(from / cell_length), 0), floori(to / cell_length) + 1):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([visual_seed, cell, 7919])
		if rng.randf() > chance:
			continue
		# Hasta seis intentos por celda: el primer terreno llano y seco, sin pueblo ni servicio cerca.
		for attempt in 6:
			var s := (cell + rng.randf_range(0.1, 0.9)) * cell_length
			var x := rng.randf_range(42.0, 95.0) * (1.0 if rng.randf() < 0.5 else -1.0)
			var w := rng.randf_range(5.2, 6.6)
			var d := rng.randf_range(4.6, 5.6)
			var variant := rng.randi()
			if s < 420.0 or s > route_length - 420.0 or _scenery_reserved(s, x):
				continue
			if not RuralVillage.buildable(self, s, x, w + 2.0, d + 7.0):
				continue
			if s >= from and s < to:
				sites.append({"s": s, "x": x, "w": w, "d": d, "abandoned": true, "seed": variant})
			break
	return sites

func _abandoned_houses(from: float, to: float) -> void:
	var sites := abandoned_sites(from, to)
	if sites.is_empty():
		return
	var batch := SceneryBatch.new()
	var parent := Node3D.new()
	parent.name = "CasasAbandonadas"
	(page_parent if page_parent != null else self).add_child(parent)
	var wall_profile := 2 if department in TROPICS else (1 if department in ["Oruro", "Potosí", "La Paz", "Chuquisaca"] else 0)
	for site in sites:
		var rng := RandomNumberGenerator.new()
		rng.seed = int(site.seed)
		var s: float = site.s
		var x: float = site.x
		var point := land_point(s, x)
		var high := -INF
		for dx: float in [-3.0, 0.0, 3.0]:
			for ds: float in [-3.0, 0.0, 3.0]:
				high = maxf(high, scenery_height(s + ds, x + dx))
		point.y = high
		var toward := land_point(s, 0.0) - point
		toward.y = 0.0
		var basis := Basis.looking_at(toward.normalized()).rotated(Vector3.UP, rng.randf_range(-0.5, 0.5))
		SettlementFacades.abandoned(batch, point, basis, site.w, site.d, rng, wall_profile)
	batch.emit(parent, "Abandonada", not fluid, 170.0)

func _bank_height(offset: float, side: float, tier: int) -> float:
	var t := offset / route_length
	if not streamed:
		var edge := smoothstep(0.26, 0.36, t) * (1.0 - smoothstep(0.65, 0.76, t))
		if profile == "cliff":
			return elevation(offset) + edge * ((12.0 + 9.0 * tier) if side < 0.0 else (-34.0 - 20.0 * tier))
		if profile == "river":
			return elevation(offset) - edge * (7.0 if tier == 1 else 11.0)
		return elevation(offset) - 0.16 - 0.18 * tier
	var base := elevation(offset)
	var amplitude := smoothstep(108.0, 282.0, minf(offset, route_length - offset)) * city_relief_scale(offset)
	var blend := _service_blend(offset)
	var contour := sin(offset * 0.023 + side * 1.7) * (0.14 * tier * tier) + sin(offset * 0.006 - side) * (0.37 * tier * tier)
	return biomes.bank_height(offset, side, tier, base + amplitude * contour * blend - 0.25 * tier, base, blend)

func _bank_width(offset: float, side: float, tier: int) -> float:
	if tier == 0:
		return maxf(shoulder_at(offset, side), 6.55 * width_at(offset) / HALF_WIDTH)
	return float([0.0, 13.5, 31.0, 74.0, 154.0, 330.0][tier])

func scenery_height(offset: float, lateral: float) -> float:
	var side := -1.0 if lateral < 0.0 else 1.0
	var x := absf(lateral)
	var previous := _bank_width(offset, side, 0)
	if x <= previous or not streamed:
		return elevation(offset)
	var height := _bank_floor(offset)
	for i in range(1, 6):
		var edge := _bank_width(offset, side, i)
		var next := _bank_height(offset, side, i)
		if x <= edge:
			return lerpf(height, next, (x - previous) / (edge - previous)) + _relief_at(_relief_frame(offset), offset, side, x)
		height = next
		previous = edge
	return height + _relief_at(_relief_frame(offset), offset, side, x)

func _seed_relief(seed_value: int) -> void:
	for noise: FastNoiseLite in [relief_hills, relief_detail, relief_ridges]:
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 1.0
		noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		noise.fractal_lacunarity = 2.0
		# Relief keeps its real-world size: frequencies follow the distance factor.
		noise.frequency = distance_factor
	relief_hills.seed = seed_value
	relief_hills.fractal_octaves = 3
	relief_hills.fractal_gain = 0.5
	relief_detail.seed = seed_value + 17
	relief_detail.fractal_octaves = 2
	relief_detail.fractal_gain = 0.45
	relief_ridges.seed = seed_value + 53
	relief_ridges.fractal_octaves = 4
	relief_ridges.fractal_gain = 0.5

## Per-offset factors for the terrain relief: x = calm (towns and services stay flat),
## y = rolling hill amplitude, z = mountain height at the edge of the corridor.
func _relief_frame(offset: float) -> Vector3:
	var amount := biomes.relief_scale(offset)
	var calm := smoothstep(108.0, 282.0, minf(offset, route_length - offset)) \
		* city_relief_scale(offset) * _service_blend(offset)
	return Vector3(calm, amount.x, amount.y)

## Multi-octave relief added beyond the shoulder: rolling hills, lumps and ridged
## mountains that rise toward the corridor edge. Zero near the road platform.
func _relief_at(frame: Vector3, offset: float, side: float, x: float) -> float:
	if frame.x <= 0.0 or x < 9.0:
		return 0.0
	var lateral := side * x
	var near := smoothstep(9.0, 46.0, x)
	var far := smoothstep(52.0, 330.0, x)
	var rolling := relief_hills.get_noise_2d(offset * 0.0125, lateral * 0.0125)
	var lumps := relief_detail.get_noise_2d(offset * 0.055, lateral * 0.055)
	var height := (rolling * frame.y + lumps * 0.8) * near
	if far > 0.0:
		var ridge := clampf(1.0 - absf(relief_ridges.get_noise_2d(offset * 0.0046, lateral * 0.0046)) * 1.7, 0.0, 1.0)
		var crest := clampf(1.0 - absf(relief_ridges.get_noise_2d(offset * 0.0135 + 91.0, lateral * 0.0135)) * 1.5, 0.0, 1.0)
		height += frame.z * (ridge * ridge * 0.78 + ridge * crest * crest * 0.22 + 0.22) * far * far
	# Soft low-noise undulation on the plains, 14-170 m from the road edge, so the flat land rolls a little.
	var plain := smoothstep(14.0, 36.0, x) * (1.0 - smoothstep(170.0, 260.0, x))
	height += relief_hills.get_noise_2d(offset * 0.021 + 37.0, lateral * 0.019) * 1.6 * plain
	# Low hills 140-430 m out on the altiplano: long waves, about 10 m high at most.
	if x > 140.0 and biomes.kind_at(offset) in [RouteBiomes.WIND_SHORE, RouteBiomes.GLACIAL_LAKE, RouteBiomes.ALPINE_PASS]:
		var hill := smoothstep(140.0, 200.0, x) * (1.0 - smoothstep(380.0, 430.0, x))
		height += relief_hills.get_noise_2d(offset * 0.004 + 11.0, lateral * 0.004) * 10.0 * hill
	var wet := biomes.wetness(offset, lateral)
	return height * frame.x * (1.0 - wet * 0.92)

func _service_blend(offset: float) -> float:
	return smoothstep(17.0, 58.0, biome_clearance(offset))

func _bank_floor(offset: float) -> float:
	return elevation(offset) - 0.04 - biomes.deck_drop(offset) * _service_blend(offset)

func _terrain() -> void:
	if streamed:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var start_at := -30.0 if not streamed else view_start
	var finish_at := view_end + 30.0 if not streamed else view_end
	var steps := ceili((finish_at - start_at) / (8.0 if fluid else 5.0))
	var tiers := 5 if streamed else 2
	var first := _terrain_frame(start_at, tiers)
	var near_tint := biomes.landscape_color(start_at, ground_tint)
	for step in steps:
		var finish := lerpf(start_at, finish_at, float(step + 1) / steps)
		var next := _terrain_frame(finish, tiers)
		var far_tint := biomes.landscape_color(finish, ground_tint)
		for tier in tiers:
			_terrain_quad(st, first[tier + 1], first[tier], next[tier], next[tier + 1], near_tint, far_tint)
			var right := tiers + 1 + tier
			_terrain_quad(st, first[right], first[right + 1], next[right + 1], next[right], near_tint, far_tint)
		if streamed or profile != "river" or not cliff_edge(finish):
			var drop := Vector3.DOWN * (0.22 if streamed else 0.009)
			_terrain_quad(st, first[0] + drop, first[tiers + 1] + drop, next[tiers + 1] + drop, next[0] + drop, near_tint, far_tint)
		first = next
		near_tint = far_tint
	_mesh("Relieve", st.commit(), materials.ground)
	if profile == "river" and not streamed:
		var point := road_point(route_length * 0.50)
		point.y = -7.7
		_box("Río", point, Vector3(275, 0.16, route_length * 0.52), "river")

# Terrain columns as (interval, fraction): interval k spans bank tiers k and k+1.
const NEAR_COLUMNS := [Vector2(0, 0.0), Vector2(0, 1.0), Vector2(1, 0.5), Vector2(1, 1.0)]
const FAR_COLUMNS := [Vector2(1, 1.0), Vector2(2, 0.333), Vector2(2, 0.667), Vector2(2, 1.0),
	Vector2(3, 0.2), Vector2(3, 0.4), Vector2(3, 0.6), Vector2(3, 0.8), Vector2(3, 1.0),
	Vector2(4, 0.125), Vector2(4, 0.25), Vector2(4, 0.375), Vector2(4, 0.5), Vector2(4, 0.625),
	Vector2(4, 0.75), Vector2(4, 0.875), Vector2(4, 1.0)]
const FLUID_FAR_COLUMNS := [Vector2(1, 1.0), Vector2(2, 0.5), Vector2(2, 1.0), Vector2(3, 0.333),
	Vector2(3, 0.667), Vector2(3, 1.0), Vector2(4, 0.2), Vector2(4, 0.4), Vector2(4, 0.6), Vector2(4, 0.8), Vector2(4, 1.0)]

## Bank heights and widths of one cross section, shared by the near and far meshes
## and by `_ground_fast`.
func _row_nodes(offset: float) -> Dictionary:
	var sample := clampf(offset, 0.0, route_length)
	var forward := road_forward(sample)
	var center := curve.sample_baked(sample) + forward * (offset - sample)
	var road_y := elevation(offset)
	center.y = road_y
	var floor_y := _bank_floor(offset)
	var heights := [[], []]
	var widths := [[], []]
	for index in 2:
		var side := -1.0 if index == 0 else 1.0
		for tier in 6:
			widths[index].append(_bank_width(sample, side, tier))
			heights[index].append(floor_y if tier == 0 else _bank_height(offset, side, tier))
	return {"offset": offset, "center": center, "right": forward.cross(Vector3.UP), "road_y": road_y,
		"floor_y": floor_y, "frame": _relief_frame(offset), "widths": widths, "heights": heights}

func _terrain_row(nodes: Dictionary, columns: Array, strip: PackedVector3Array) -> Dictionary:
	var offset: float = nodes.offset
	var center: Vector3 = nodes.center
	var right: Vector3 = nodes.right
	var road_y: float = nodes.road_y
	var widths: Array = nodes.widths
	var heights: Array = nodes.heights
	var positions := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var redness := clampf(biomes.redness(offset) + (0.30 if department in ["Potosí", "Chuquisaca"] else 0.0), 0.0, 1.0)
	for index in 2:
		var side := -1.0 if index == 0 else 1.0
		var ordered: Array = columns.duplicate()
		if index == 0:
			ordered.reverse()
		for column: Vector2 in ordered:
			var k := int(column.x)
			var x := lerpf(widths[index][k], widths[index][k + 1], column.y)
			var y := lerpf(heights[index][k], heights[index][k + 1], column.y) + _relief_at(nodes.frame, offset, side, x)
			var lateral := x * side
			var edge := clampf(lateral, -11.0, 11.0)
			var point := center + right * edge + Vector3.RIGHT * (lateral - edge)
			point.y = y
			positions.append(point)
			uvs.append(Vector2(lateral, offset))
			uv2s.append(Vector2(y - road_y, redness))
	for index in 2:
		var side := -1.0 if index == 0 else 1.0
		var corner := center + right * side * clampf(widths[index][0], 0.0, 11.0)
		corner.y = float(nodes.floor_y) - 0.22
		strip.append(corner)
	var tint := biomes.landscape_color(offset, ground_tint)
	tint.a = biomes.snow_potential(offset)
	return {"positions": positions, "uvs": uvs, "uv2s": uv2s, "tint": tint}

func _cached_nodes(index: int) -> Dictionary:
	if not _node_rows.has(index):
		if _node_rows.size() > 5000:
			_node_rows.clear()
		_node_rows[index] = _row_nodes(float(index) * 4.0)
	return _node_rows[index]

## Terrain height interpolated between cached 4 m cross sections. Close to
## `scenery_height` (same tiers and relief) at a fraction of the cost; used to
## seat plants and rails.
func _ground_fast(offset: float, lateral: float) -> float:
	var f := offset / 4.0
	var i := floori(f)
	var t := f - i
	var a := _cached_nodes(i)
	var b := _cached_nodes(i + 1)
	var index := 0 if lateral < 0.0 else 1
	var side := -1.0 if index == 0 else 1.0
	var x := absf(lateral)
	var previous := lerpf(a.widths[index][0], b.widths[index][0], t)
	if x <= previous:
		return lerpf(a.road_y, b.road_y, t)
	var low := lerpf(a.heights[index][0], b.heights[index][0], t)
	var frame: Vector3 = (a.frame as Vector3).lerp(b.frame, t)
	for tier in range(1, 6):
		var edge := lerpf(a.widths[index][tier], b.widths[index][tier], t)
		var high := lerpf(a.heights[index][tier], b.heights[index][tier], t)
		if x <= edge or tier == 5:
			var base := lerpf(low, high, clampf((x - previous) / (edge - previous), 0.0, 1.0))
			return base + _relief_at(frame, offset, side, x)
		low = high
		previous = edge
	return low

func _grid_mesh(rows: Array, gap_after: int, strip_rows: Array) -> ArrayMesh:
	var columns: int = rows[0].positions.size()
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	for row: Dictionary in rows:
		vertices.append_array(row.positions)
		uvs.append_array(row.uvs)
		uv2s.append_array(row.uv2s)
		for i in columns:
			# La grava junto a la berma la pinta el shader por distancia lateral (interpolada por pixel);
			# un tono de vertice se estiraria sobre los quads anchos y dejaria una franja arenosa.
			var tint: Color = row.tint
			colors.append(tint)
	normals.resize(vertices.size())
	for r in rows.size():
		var before := maxi(0, r - 1) * columns
		var after := mini(rows.size() - 1, r + 1) * columns
		for c in columns:
			var lo := c - 1
			var hi := c + 1
			if c == gap_after:
				hi = c
			elif c == gap_after + 1:
				lo = c
			lo = maxi(lo, 0)
			hi = mini(hi, columns - 1)
			var across := vertices[r * columns + hi] - vertices[r * columns + lo]
			var along := vertices[after + c] - vertices[before + c]
			var normal := across.cross(along).normalized()
			normals[r * columns + c] = normal if normal.y > 0.0 else Vector3.UP
	var indices := PackedInt32Array()
	for r in rows.size() - 1:
		for c in columns - 1:
			if c == gap_after:
				continue
			var a := r * columns + c
			var b := a + 1
			var d := a + columns
			var e := d + 1
			indices.append_array([a, e, b, a, d, e])
	if not strip_rows.is_empty():
		var base := vertices.size()
		for strip_row in strip_rows:
			vertices.append_array(strip_row)
			for i in 2:
				normals.append(Vector3.UP)
				# Bank earth under the road edge: sand, not the first row's vegetation colour (that made the olive band).
				colors.append(Color(Color("9b866a"), 0.0))
				uvs.append(Vector2(0.0, 0.0))
				uv2s.append(Vector2(-8.0, 0.0))
		for r in strip_rows.size() - 1:
			var a := base + r * 2
			indices.append_array([a, a + 3, a + 1, a, a + 2, a + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _streamed_terrain(from: float, to: float, last: bool) -> void:
	var near_step := 8.0 if fluid else 5.0
	var steps := maxi(1, ceili((to - from) / (near_step * 2.0))) * 2
	var far_columns: Array = FLUID_FAR_COLUMNS if fluid else FAR_COLUMNS
	var near_rows: Array = []
	var far_rows: Array = []
	var strip_rows: Array = []
	for step in steps + 1:
		var nodes := _row_nodes(lerpf(from, to, float(step) / steps))
		var strip := PackedVector3Array()
		near_rows.append(_terrain_row(nodes, NEAR_COLUMNS, strip))
		strip_rows.append(strip)
		if step % 2 == 0:
			far_rows.append(_terrain_row(nodes, far_columns, PackedVector3Array()))
	# The far mesh runs at half the row density. Odd rows of the near mesh
	# follow the straight line between their neighbours so the seam has no cracks.
	for step in range(1, steps, 2):
		var row: Dictionary = near_rows[step]
		var last_column: int = row.positions.size() - 1
		for c in [0, last_column]:
			row.positions[c] = (near_rows[step - 1].positions[c] + near_rows[step + 1].positions[c]) * 0.5
	# Chunks of one page join into one row list; each chunk's first row repeats the previous chunk's last row.
	var acc: Dictionary = _terrain_acc.get(_page_key, {"near": [], "far": [], "strip": []})
	var skip := 1 if not (acc.near as Array).is_empty() else 0
	acc.near.append_array(near_rows.slice(skip))
	acc.strip.append_array(strip_rows.slice(skip))
	acc.far.append_array(far_rows.slice(skip if (acc.far as Array).size() > 0 else 0))
	_terrain_acc[_page_key] = acc

## Time of day of a whole job, 0..1: the km of the finished legs plus the share of the current leg.
## It is continuous across corridors, so a toll or a new leg never jumps the light.
## Legacy jobs name legs by ROADS id and carry no km: each of those counts as one unit.
static func _leg_km(leg: Variant) -> float:
	if leg is Dictionary and (leg as Dictionary).has("km"):
		return float(leg.km)
	return 1.0

static func job_day_progress(legs: Array, leg_index: int, offset: float, leg_route_length: float) -> float:
	var total := 0.0
	var before := 0.0
	for i in legs.size():
		var km := _leg_km(legs[i])
		total += km
		if i < leg_index:
			before += km
	if total <= 0.0:
		return 0.0
	var current_km := _leg_km(legs[clampi(leg_index, 0, legs.size() - 1)])
	var share := clampf(offset / maxf(leg_route_length, 1.0), 0.0, 1.0)
	return clampf((before + share * current_km) / total, 0.0, 1.0)

## Adds two points per side to a far row: an outer point dropped 60 m, and one further out, 200 m down.
func _skirt_row(row: Dictionary) -> Dictionary:
	var positions: PackedVector3Array = row.positions
	var uvs: PackedVector2Array = row.uvs
	var uv2s: PackedVector2Array = row.uv2s
	var n := positions.size()
	var half := n / 2
	var result_positions := PackedVector3Array()
	var result_uvs := PackedVector2Array()
	var result_uv2s := PackedVector2Array()
	for side_index in 2:
		var first := 0 if side_index == 0 else half
		var last := half - 1 if side_index == 0 else n - 1
		var outer: Vector3 = positions[first] if side_index == 0 else positions[last]
		var inner: Vector3 = positions[first + 1] if side_index == 0 else positions[last - 1]
		var outward := outer - inner
		outward.y = 0.0
		outward = outward.normalized() * 100.0
		var below := outer + Vector3.DOWN * 60.0
		var far_below := outer + outward + Vector3.DOWN * 200.0
		if side_index == 0:
			result_positions.append(far_below)
			result_positions.append(below)
			result_uvs.append_array([uvs[first], uvs[first]])
			result_uv2s.append_array([uv2s[first], uv2s[first]])
			result_positions.append_array(positions.slice(0, half))
			result_uvs.append_array(uvs.slice(0, half))
			result_uv2s.append_array(uv2s.slice(0, half))
		else:
			result_positions.append_array(positions.slice(half, n))
			result_uvs.append_array(uvs.slice(half, n))
			result_uv2s.append_array(uv2s.slice(half, n))
			result_positions.append(below)
			result_positions.append(far_below)
			result_uvs.append_array([uvs[last], uvs[last]])
			result_uv2s.append_array([uv2s[last], uv2s[last]])
	return {"positions": result_positions, "uvs": result_uvs, "uv2s": result_uv2s, "tint": row.tint}

## Builds the page's terrain: one near and one far mesh from the rows accumulated by its chunks.
func _flush_terrain(key: int) -> void:
	var acc: Dictionary = _terrain_acc.get(key, {})
	_terrain_acc.erase(key)
	if acc.is_empty():
		return
	var near_node := _mesh("Relieve", _grid_mesh(acc.near, NEAR_COLUMNS.size() - 1, acc.strip), materials.ground)
	near_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Skirt: each outer edge of the far mesh folds down into a slope that runs under the fog,
	# so the edge of the terrain never shows as a line. Same mesh, no extra draw call.
	var far_rows: Array = []
	for row: Dictionary in acc.far:
		far_rows.append(_skirt_row(row))
	var far_columns := (FLUID_FAR_COLUMNS if fluid else FAR_COLUMNS).size()
	var far_node := _mesh("Relieve lejano", _grid_mesh(far_rows, far_columns + 1, []), materials.ground)
	far_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _terrain_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, near_tint: Color, far_tint: Color) -> void:
	var normal := (b - a).cross(d - a).normalized()
	for point in [a, d, c, a, c, b]:
		st.set_normal(normal)
		st.set_color(near_tint if point == a or point == b else far_tint)
		st.add_vertex(point)

func _terrain_frame(offset: float, tiers: int) -> PackedVector3Array:
	var sample := clampf(offset, 0.0, route_length)
	var forward := road_forward(sample)
	var right := forward.cross(Vector3.UP)
	var center := curve.sample_baked(sample) + forward * (offset - sample)
	center.y = elevation(offset)
	var section := PackedVector3Array()
	var floor_y := _bank_floor(offset) if streamed else center.y - 0.04
	for side: float in [-1.0, 1.0]:
		for tier in tiers + 1:
			var x: float = _bank_width(sample, side, tier) if streamed else [width_at(sample) * 1.12, 12.0, 280.0][tier]
			var lateral := x * side
			var edge := clampf(lateral, -11.0, 11.0) if streamed else lateral
			var point := center + right * edge + Vector3.RIGHT * (lateral - edge)
			point.y = floor_y if tier == 0 else _bank_height(offset, side, tier)
			section.append(point)
	return section

func _pad(offset: float, lateral: float, length: float, width: float, material: String) -> void:
	_road_strip("Bahía " + material, lateral - width * 0.5, lateral + width * 0.5,
		maxf(0.0, offset - length * 0.5), offset + length * 0.5, 0.015, material, streamed)

func _schedule_services(road: Dictionary) -> void:
	var route_seed := (String(road.a) + ":" + String(road.b) + ":services").hash()
	var rng := RandomNumberGenerator.new()
	rng.seed = route_seed
	var first := minf(408.0, end_stop * 0.49)
	var last := maxf(first, end_stop - 345.0)
	var desired := clampf(rng.randf_range(end_stop * 0.44, end_stop * 0.59), first, last)
	# Long routes: thresholds in route meters for the 1:20 scale, converted to the corridor scale.
	var legacy := 1.0 / distance_factor
	if end_stop > 4150.0 * legacy:
		desired = clampf(rng.randf_range(1120.0 * legacy, 1780.0 * legacy), first, last)
	while desired <= last:
		var center := _service_site(desired, first, last)
		var gas_level := rng.randi_range(1, 5)
		var hotel_level := rng.randi_range(1, 5)
		var suffix := "" if service_centers.is_empty() else ":%d" % (service_centers.size() + 1)
		service_centers.append(center)
		service_sites.append(Vector2i(gas_level, hotel_level))
		services["gas" + suffix] = float(service_centers[-1]) + HighwayServices.GAS_SHIFT
		services["hotel" + suffix] = float(service_centers[-1]) + HighwayServices.HOTEL_SHIFT
		service_levels["gas" + suffix] = gas_level
		service_levels["hotel" + suffix] = hotel_level
		# About every 6–9 km of road.
		desired = center + rng.randf_range(6000.0, 9000.0)
	var workshop := clampf(pickup_offset + 97.0, 282.0, first - 82.0)
	_service(workshop, "taller")

func _service_site(desired: float, first: float, last: float) -> float:
	var chosen := desired
	var best := INF
	for delta in [0.0, 75.0, -75.0, 150.0, -150.0, 225.0, -225.0]:
		var site := clampf(desired + delta, first, last)
		var grade := absf(elevation(site + 50.0) - elevation(site - 50.0)) / 100.0
		var turn := 1.0 - road_forward(site - 64.0).dot(road_forward(site + 64.0))
		var score := turn + grade * 1.25 + biomes.deck_drop(site) * 0.09 + absf(delta) * 0.0003
		if score < best:
			best = score
			chosen = site
	return chosen

func _build_service_sites() -> void:
	var index := service_centers.bsearch(view_start - HighwayServices.APRON_HALF_LENGTH)
	while index < service_centers.size():
		var center := service_centers[index]
		if center - HighwayServices.APRON_HALF_LENGTH >= view_end:
			break
		var levels := service_sites[index]
		service_builder.build_page(self, page_parent, center, levels.x, levels.y, view_start, view_end)
		index += 1

func _schedule_controls(road: Dictionary) -> void:
	var transition := department != target_department
	if not next_department.is_empty():
		terminal_control_title = "PEAJE · " + target_department.to_upper() if transition else "PUESTO DE PASO"
		return
	if not transition and (end_stop < 6700.0 / distance_factor or posmod(String(road.a).hash() + String(road.b).hash(), 3) != 0):
		return
	var requested := clampf(end_stop * 0.68 if transition else end_stop * 0.62, 330.0, end_stop - 304.0)
	var chosen := requested
	var best := -INF
	for delta in [0.0, -120.0, 120.0, -240.0, 240.0, -360.0]:
		var site := clampf(requested + delta, 330.0, end_stop - 294.0)
		var clearance := minf(200.0, absf(_nearest_service_center(site) - site) - HighwayServices.APRON_HALF_LENGTH)
		var score := clearance - absf(delta) * 0.065 - biomes.deck_drop(site) * 7.0
		if score > best:
			best = score
			chosen = site
	road_control = chosen
	road_control_title = "CONTROL · " + target_department.to_upper() if transition else "CONTROL VIAL"

func _control_structure(offset: float, title: String, parent: Node3D) -> void:
	var gate := Node3D.new()
	gate.name = "ControlDeCarretera"
	parent.add_child(gate)
	gate.position = road_point(offset)
	gate.basis = Basis.looking_at(road_forward(offset))
	for side in [-1.0, 1.0]:
		_box_at(gate, Vector3(side * 6.97, 3.42, 0.0), Vector3(0.29, 6.84, 0.31), "white")
	# Colored canopy with a fascia, readable from about 300 m.
	_box_at(gate, Vector3(0, 6.72, 0), Vector3(16.0, 0.9, 1.6), "green")
	_box_at(gate, Vector3(0, 6.15, 0.82), Vector3(16.0, 0.35, 0.05), "white")
	_label(gate, Vector3(0, 6.70, 0.86), title, 0.26)
	_box_at(gate, Vector3(-6.89, 1.63, 1.22), Vector3(0.62, 0.60, 0.14), "stop")
	_label(gate, Vector3(-6.89, 1.63, 1.3), "PARE", 0.13)
	_box_at(gate, Vector3(2.62, 0.054, 1.74), Vector3(3.8, 0.040, 0.25), "white")
	_box_at(gate, Vector3(11.2, 1.32, 1.0), Vector3(2.8, 2.80, 3.8), "wall")
	_box_at(gate, Vector3(11.2, 2.76, 1.0), Vector3(3.1, 0.17, 4.05), "roof")
	_box_at(gate, Vector3(11.2, 1.83, 2.92), Vector3(1.67, 0.67, 0.10), "black")

func _service(offset: float, kind: String, key := "") -> void:
	services[kind if key.is_empty() else key] = offset
	_pad(offset, 7.0, 32.0, 7.0, "shoulder")
	var anchor := _road_anchor("Gasolinera" if kind == "gas" else "Hotel", offset)
	if kind == "gas":
		_box_at(anchor, Vector3(9.4, 3.17, 2.5), Vector3(6.8, 0.32, 9.0), "green")
		for z in [-1.4, 6.4]:
			_box_at(anchor, Vector3(10.9, 1.51, z), Vector3(0.33, 3.0, 0.34), "white")
			_box_at(anchor, Vector3(9.8, 0.83, z), Vector3(0.76, 1.66, 0.53), "pump")
		_label(anchor, Vector3(9.6, 3.17, 7.06), "GASOLINERA", 0.22)
	elif kind == "hotel":
		_box_at(anchor, Vector3(12.8, 2.25, 2.4), Vector3(6.7, 4.50, 10.0), "wall")
		_box_at(anchor, Vector3(12.8, 4.58, 2.4), Vector3(7.4, 0.22, 10.7), "roof")
		for x in [10.75, 12.8, 14.85]:
			_box_at(anchor, Vector3(x, 2.62, 7.42), Vector3(0.90, 0.82, 0.09), "black")
		_label(anchor, Vector3(12.8, 3.74, 7.47), "HOTEL", 0.29)
	else:
		_box_at(anchor, Vector3(12.9, 1.62, 1.8), Vector3(6.5, 3.24, 5.8), "wall")
		_box_at(anchor, Vector3(12.9, 3.37, 1.8), Vector3(7.09, 0.25, 6.29), "roof")
		_box_at(anchor, Vector3(12.9, 1.24, 4.76), Vector3(4.39, 2.49, 0.07), "black")
		_label(anchor, Vector3(12.9, 2.82, 4.81), "TALLER", 0.27)

func _crossing() -> void:
	var middle := route_length * 0.49
	_sign(route_length * 0.28, "CORNISA · DESPACIO" if profile == "cliff" else "PUENTE ANGOSTO", "stop")
	if profile == "cliff":
		return
	var planks: Array[Transform3D] = []
	var beams: Array[Transform3D] = []
	var start := int(route_length * 0.38)
	var end := int(route_length * 0.65)
	for s in range(start, end, 2):
		var point := road_point(s)
		var rot := Basis.looking_at(road_forward(s))
		planks.append(Transform3D(rot.scaled(Vector3.ONE), point + Vector3.UP * 0.038))
		if s % 10 < 2:
			var pier_height := point.y + 8.0
			for side in [-1.0, 1.0]:
				beams.append(_transform(road_point(s, side * 2.13) - Vector3.UP * pier_height * 0.5,
					Vector3(0.54, pier_height, 0.52)))
	var plank := BoxMesh.new()
	plank.size = Vector3(5.24, 0.09, 1.92)
	_batch("Tablones", plank, planks, "wood")
	_batch("PilaresDelPuente", BoxMesh.new(), beams, "stone")
	# Cross-brace points meet the planks without covering the running surface.
	var safety_rail := _road_anchor("AccesoAlPuente", middle)
	_box_at(safety_rail, Vector3(2.52, 0.23, 0), Vector3(0.12, 0.43, 4.5), "wood")

func _toll(offset: float) -> void:
	if streamed:
		_toll_gantry(offset, terminal_control_title, self)
		return
	var gate := _road_anchor("Peaje", offset)
	_box_at(gate, Vector3(-5.6, 2.8, 0), Vector3(0.35, 5.6, 0.35), "white")
	_box_at(gate, Vector3(5.6, 2.8, 0), Vector3(0.35, 5.6, 0.35), "white")
	_box_at(gate, Vector3(0, 5.65, 0), Vector3(12.0, 0.5, 2.05), "green")
	_label(gate, Vector3(0, 5.65, 1.05), "PEAJE  /  " + next_department.to_upper(), 0.19)
	_box_at(gate, Vector3(-4.37, 1.18, -1.2), Vector3(1.83, 2.36, 2.1), "wall")
	_box_at(gate, Vector3(-4.37, 1.68, -0.12), Vector3(1.49, 0.52, 0.09), "black")
	_box_at(gate, Vector3(2.65, 0.04, 2.0), Vector3(3.4, 0.03, 0.25), "white")
	_box_at(gate, Vector3(2.65, 1.12, -2.2), Vector3(2.85, 0.13, 0.13), "stop")

## Toll portal: saturated orange posts and crossbeam with white stripes, a high sign panel and a booth
## canopy, so it stands out from the haze at 300 m.
func _toll_gantry(offset: float, title: String, parent: Node3D) -> void:
	var gate := Node3D.new()
	gate.name = "PortalDePeaje"
	parent.add_child(gate)
	gate.position = road_point(offset)
	gate.basis = Basis.looking_at(road_forward(offset))
	for side in [-1.0, 1.0]:
		_box_at(gate, Vector3(side * 8.6, 3.9, 0.0), Vector3(0.9, 7.8, 0.9), "toll_orange")
	_box_at(gate, Vector3(0, 7.9, 0), Vector3(19.0, 1.3, 1.8), "toll_orange")
	for x in [-6.0, -2.0, 2.0, 6.0]:
		_box_at(gate, Vector3(x, 7.9, 0.93), Vector3(0.5, 1.3, 0.05), "toll_stripe")
	_box_at(gate, Vector3(0, 9.0, 0), Vector3(17.0, 1.3, 0.25), "green")
	_label(gate, Vector3(0, 9.0, 0.16), title, 0.3)
	# Barrier arm across the lane.
	_box_at(gate, Vector3(-2.6, 1.2, 0.0), Vector3(6.8, 0.22, 0.22), "stop")
	_box_at(gate, Vector3(-2.6, 1.2, 0.0), Vector3(1.2, 0.24, 0.24), "toll_stripe")
	# Booths on both shoulders (one per direction), cones, fare sign and two cars queued at the barrier.
	# One scenery batch, so the whole toll costs a single draw call.
	var batch := SceneryBatch.new()
	for side: float in [1.0, -1.0]:
		var bx := side * 12.4
		batch.box(Vector3(bx, 1.6, 2.6), Vector3(2.6, 3.2, 2.4), _c_tone("wall"))
		# Dark window band facing the carriageway, a brown door at the back and an orange eave.
		batch.box(Vector3(bx - side * 1.33, 1.9, 2.6), Vector3(0.06, 0.9, 2.0), _c_tone("black"))
		batch.box(Vector3(bx + side * 1.33, 1.0, 2.6), Vector3(0.06, 2.0, 0.9), _c_tone("brown"))
		batch.box(Vector3(bx - side * 0.6, 3.45, 2.6), Vector3(3.2, 0.25, 3.0), _c_tone("toll_orange"))
	batch.box(Vector3(11.0, 1.3, -4.0), Vector3(0.12, 2.6, 0.12), _c_tone("black"))
	batch.box(Vector3(11.0, 2.6, -4.0), Vector3(1.8, 1.0, 0.12), _c_tone("green"))
	# Queued cars: body, light-blue windshield, two dark low boxes as wheels on each side.
	for z in [-6.0, -11.0]:
		batch.box(Vector3(-2.6, 0.6, z), Vector3(1.9, 0.9, 4.2), _c_tone("roof"))
		batch.box(Vector3(-2.6, 1.2, z), Vector3(1.6, 0.5, 2.0), _c_tone("glass"))
		for wz in [-1.2, 1.2]:
			for wx in [-1.0, 1.0]:
				batch.box(Vector3(-2.6 + wx, 0.3, z + wz), Vector3(0.3, 0.5, 0.9), _c_tone("black"))
	for z in [-2.0, -4.0, -8.0, -13.0, -18.0]:
		batch.add("cone", Transform3D(Basis.IDENTITY.scaled(Vector3(0.22, 0.7, 0.22)), Vector3(-5.2, 0.35, z)), _c_tone("toll_orange"))
	batch.emit(gate, "Peaje", not fluid, 160.0 if fluid else 225.0)

## Tone of a named material (the colours used by the toll and gas station boxes).
func _c_tone(name: String) -> Color:
	var colours := {"wall": Color("d8c3a2"), "toll_orange": Color("f2861e"), "black": Color("2e3735"),
		"green": Color("255651"), "roof": Color("995d4b"), "toll_stripe": Color("f4f1e6"),
		"brown": Color("6b4a2b"), "glass": Color("9fd4ee")}
	return colours.get(name, Color.WHITE)

func _depot(offset: float, title: String, receiving: bool, site := "") -> void:
	var stop := _road_anchor("Destino" if receiving else "Origen", offset)
	var loading_x := 2.6 if receiving else pickup_lateral
	_box_at(stop, Vector3(loading_x, 0.04, 0.0), Vector3(3.8, 0.035, 1.0), "yellow")
	var visual := "depot" if receiving or site.is_empty() else CargoOrigins.visual(site)
	if PickupSites.visual_known(visual):
		# Sitio coherente con la carga (monte, río, planta...): misma bahía, otro entorno y un cartel con su nombre.
		for post in [-1.0, 1.0]:
			_box_at(stop, Vector3(10.4, 1.35, 21.0 + post * 3.0), Vector3(0.14, 2.7, 0.14), "black")
		_box_at(stop, Vector3(10.4, 2.6, 21.0), Vector3(0.16, 0.9, 6.8), "green")
		_label(stop, Vector3(10.3, 2.6, 21.0), title.to_upper(), 0.2)
		stop.get_child(stop.get_child_count() - 1).rotation.y = -PI * 0.5
		# El terreno junto a la carretera puede quedar más bajo (terraplén): el sitio se apoya en el suelo, no en la calzada.
		var ground := Node3D.new()
		ground.name = "Sitio"
		ground.position.y = clampf(scenery_height(offset, 24.0) - road_point(offset).y, -8.0, 0.5)
		stop.add_child(ground)
		PickupSites.build(ground, visual, visual_seed + int(offset), not fluid, department in TROPICS or profile == "river",
			pickup_urban)
		return
	_box_at(stop, Vector3(14.4, 1.85, -0.6), Vector3(7.6, 3.7, 7.8), "wall")
	_box_at(stop, Vector3(14.4, 3.8, -0.6), Vector3(8.0, 0.25, 8.25), "roof")
	_box_at(stop, Vector3(14.4, 1.55, 3.31), Vector3(3.05, 2.82, 0.09), "black")
	_box_at(stop, Vector3(13.6, 2.55, 3.3), Vector3(7.2, 0.63, 0.14), "green")
	_label(stop, Vector3(13.6, 2.55, 3.39), title.to_upper(), 0.143)
	for i in 3:
		_box_at(stop, Vector3(11.5 + 1.12 * i, 0.39, 5.0), Vector3(0.95, 0.78, 0.87), "pallet")

func _sign(offset: float, title: String, color: String, side := -8.4) -> void:
	var anchor := _road_anchor("Señal", offset)
	_box_at(anchor, Vector3(side, 1.35, 0), Vector3(0.13, 2.7, 0.13), "black")
	var sign_width := clampf(float(title.length()) * 0.18 + 0.65, 3.0, 7.0)
	_box_at(anchor, Vector3(side, 2.57, 0), Vector3(sign_width, 0.85, 0.16), color)
	_label(anchor, Vector3(side, 2.57, 0.095), title, 0.22)

## Signs, km markers and the lookout are built per page, so they stream with the page.
func _roadside_marks() -> void:
	var km := km_per_meter
	if not next_department.is_empty():
		var toll := end_stop - 500.0
		if toll >= view_start and toll < view_end:
			_page_sign(toll, "PEAJE 500 m", "green", 8.4)
	# A green sign every 5 km with the distance left to the destination.
	var index := ceili((maxf(view_start, START + 400.0) - START) / 500.0)
	while START + index * 500.0 < minf(view_end, end_stop - 400.0):
		var at := START + index * 500.0
		var left := (end_stop - at) * km
		_page_sign(at, "%s %d km" % [target_town.to_upper(), roundi(left)], "green", _dry_sign_side(at))
		index += 1
	# Lookouts with a rail on routes longer than 80 km.
	if (end_stop - START) * km > 80.0:
		var view := _lookout_offset()
		if view >= view_start and view < view_end:
			_lookout(view)

## Lateral position (+8.4 or -8.4) of a sign on the dry side of the road; the other side if one is flooded.
func _dry_sign_side(offset: float) -> float:
	for side in [8.4, -8.4]:
		if biomes.wetness(offset, side) < 0.5:
			return side
	return 8.4

func _page_sign(offset: float, title: String, color: String, side := -8.4) -> void:
	var anchor := Node3D.new()
	anchor.position = road_point(offset)
	page_parent.add_child(anchor)
	anchor.look_at(anchor.global_position + road_forward(offset))
	_box_at(anchor, Vector3(side, 1.35, 0), Vector3(0.13, 2.7, 0.13), "black")
	var sign_width := clampf(float(title.length()) * 0.18 + 0.65, 3.0, 7.0)
	_box_at(anchor, Vector3(side, 2.57, 0), Vector3(sign_width, 0.85, 0.16), color)
	_label(anchor, Vector3(side, 2.57, 0.095), title, 0.22)

## Lookout site: the middle of the corridor, moved along it to the nearest dry spot clear of bridges.
## Offset del mirador de esta página (-1 si no hay sitio); solo lectura para el minimapa.
func lookout_offset() -> float:
	if (end_stop - START) * km_per_meter <= 80.0:
		return -1.0
	return _lookout_offset()

func _lookout_offset() -> float:
	var middle := (end_stop - START) * 0.5 + START
	# Candidates walk outward from the centre, alternating sides, 150 m apart.
	for n in range(0, 41):
		for dir: float in ([1.0] if n == 0 else [1.0, -1.0]):
			var at: float = middle + dir * float(n) * 150.0
			if at < START + 700.0 or at > end_stop - 700.0:
				continue
			if _view_side(at) == 0.0:
				continue
			if _near_stop(at, 250.0):
				continue
			return at
	return -1.0

## Side of the road with an open view at `at`: +1 (right), -1 (left) or 0 when neither side qualifies.
## A side qualifies when the ground 20-60 m out is no higher than the road plus 1 m, the lay-by spot is dry,
## and the point is not on a bridge, a viaduct or in a gallery or gorge (hillside).
func _view_side(at: float) -> float:
	# A rock gallery roof or a gorge within 200 m means a hillside, not a view.
	for probe: float in [-200.0, -100.0, 0.0, 100.0, 200.0]:
		var kind := biomes.kind_at(at + probe)
		if kind == RouteBiomes.GALLERY or kind == RouteBiomes.RAIL_GORGE or kind == RouteBiomes.RED_VIADUCT:
			return 0.0
	for span: Vector2 in biomes.bridges:
		if at >= span.x - 40.0 and at <= span.y + 40.0:
			return 0.0
	var road := elevation(at)
	for side: float in [1.0, -1.0]:
		if biomes.wetness(at, side * (HALF_WIDTH + 4.6)) > 0.3 or not biomes.dry_site(at, side * (HALF_WIDTH + 4.6)):
			continue
		var rise := 0.0
		for d: float in [20.0, 40.0, 60.0]:
			rise += scenery_height(at, side * (HALF_WIDTH + d))
		if rise / 3.0 <= road + 1.0:
			return side
	return 0.0

## True when a service area, the road control or the route end lies within `distance` metres of `at`.
func _near_stop(at: float, distance: float) -> bool:
	for c in service_centers:
		if absf(c - at) < distance:
			return true
	if road_control > -INF and absf(road_control - at) < distance:
		return true
	return absf(end_stop - at) < distance

func _lookout(offset: float) -> void:
	var side := _view_side(offset)
	if side == 0.0:
		return
	var lateral := side * (HALF_WIDTH + 4.6)
	# Lay-by 60 m x 7 m in sand, beside the carriageway on the side with the open view.
	_pad(offset, lateral, 60.0, 7.0, "yard")
	var anchor := Node3D.new()
	anchor.position = road_point(offset)
	page_parent.add_child(anchor)
	anchor.look_at(anchor.global_position + road_forward(offset))
	# Continuous railing on the outer edge: posts every 4 m and two rails.
	var edge := lateral + side * 3.5
	for i in 16:
		_box_at(anchor, Vector3(edge, 0.55, -30.0 + float(i) * 4.0), Vector3(0.1, 1.1, 0.1), "guardrail")
	_box_at(anchor, Vector3(edge, 0.55, 0.0), Vector3(0.08, 0.08, 60.0), "guardrail")
	_box_at(anchor, Vector3(edge, 1.05, 0.0), Vector3(0.08, 0.08, 60.0), "guardrail")
	# Bench and bin inside the lay-by.
	_box_at(anchor, Vector3(lateral + side * 0.4, 0.45, 8.0), Vector3(0.5, 0.08, 1.8), "wood")
	_box_at(anchor, Vector3(lateral + side * 0.1, 0.22, 8.0), Vector3(0.08, 0.44, 1.6), "black")
	_box_at(anchor, Vector3(lateral + side * 0.8, 0.5, -8.0), Vector3(0.5, 1.0, 0.5), "black")
	# Brown sign 25 m before the lay-by, 2.5 m off the carriageway, on the side of the lay-by.
	_page_sign(offset - 25.0, "MIRADOR", "mirador", side * (HALF_WIDTH + 2.5))

func _road_anchor(label: String, offset: float) -> Node3D:
	var anchor := Node3D.new()
	anchor.name = label
	anchor.position = road_point(offset)
	add_child(anchor)
	anchor.look_at(anchor.global_position + road_forward(offset))
	return anchor

func _label(parent: Node3D, point: Vector3, value: String, pixel_height: float) -> void:
	var sign_text := Label3D.new()
	sign_text.text = value
	sign_text.font_size = 43
	sign_text.pixel_size = pixel_height / 43.0
	sign_text.outline_size = 0
	sign_text.double_sided = false
	sign_text.no_depth_test = false
	sign_text.position = point
	sign_text.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sign_text.visibility_range_end = 320.0
	parent.add_child(sign_text)

func _transform(at: Vector3, size: Vector3) -> Transform3D:
	return Transform3D(Basis.from_scale(size), at)

func _batch(label: String, shape: Mesh, transforms: Array[Transform3D], mat: String, tinted := false) -> void:
	if transforms.is_empty():
		return
	if not streamed:
		_emit_batch(label, shape, transforms, mat, tinted)
		return
	# Streamed pages collect the batches of all their chunks and emit one MultiMesh per key.
	var page: Dictionary = _batch_acc.get(_page_key, {})
	var key := "%s:%s:%s:%s" % [label, shape.get_class(), mat, tinted]
	if not page.has(key):
		page[key] = {"label": label, "shape": shape, "mat": mat, "tinted": tinted, "transforms": [] as Array[Transform3D]}
	page[key].transforms.append_array(transforms)
	_batch_acc[_page_key] = page

func _flush_plants(key: int) -> void:
	var plants: Dictionary = _plant_acc.get(key, {})
	_plant_acc.erase(key)
	if not plants.is_empty():
		_emit_plants(plants)
	var batches: Dictionary = _batch_acc.get(key, {})
	_batch_acc.erase(key)
	for item_key: String in batches:
		var item: Dictionary = batches[item_key]
		_emit_batch(item.label, item.shape, item.transforms, item.mat, item.tinted)

func _emit_batch(label: String, shape: Mesh, transforms: Array[Transform3D], mat: String, tinted := false) -> void:
	var key := "%s:%s:%s:%s" % [label, shape.get_class(), mat, tinted]
	if not batch_meshes.has(key):
		if tinted and materials[mat] is StandardMaterial3D and not tinted_materials.has(mat):
			var shaded: StandardMaterial3D = materials[mat].duplicate()
			shaded.vertex_color_use_as_albedo = true
			tinted_materials[mat] = shaded
		batch_meshes[key] = shape
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = batch_meshes[key]
	multi.use_colors = tinted
	multi.instance_count = transforms.size()
	for i in transforms.size():
		var transform := transforms[i]
		multi.set_instance_transform(i, transform)
		if tinted:
			var factor := float(posmod(hash(transform.origin), 101)) * 0.01
			multi.set_instance_color(i, Color(0.64 + 0.33 * factor, 0.71 + 0.28 * factor, 0.59 + 0.37 * factor))
	var instance := MultiMeshInstance3D.new()
	if fluid or label.begins_with("Cerros"):
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.name = label
	instance.multimesh = multi
	instance.material_override = tinted_materials.get(mat, materials[mat]) if tinted else materials[mat]
	if label in ["Delineadores", "Matorral", "Piedras"]:
		instance.visibility_range_end = 340.0 if fluid else 485.0
		instance.visibility_range_end_margin = 28.0
	(page_parent if page_parent != null else self).add_child(instance)

func _box_at(parent: Node3D, at: Vector3, size: Vector3, mat: String) -> void:
	var box := BoxMesh.new()
	box.size = size
	var node := MeshInstance3D.new()
	node.mesh = box
	node.material_override = materials[mat]
	node.position = at
	parent.add_child(node)

func _box(label: String, at: Vector3, size: Vector3, mat: String) -> void:
	var box := BoxMesh.new()
	box.size = size
	_mesh(label, box, materials[mat]).position = at

func _mesh(label: String, shape: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = shape
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(page_parent if page_parent != null else self).add_child(node)
	return node

## Concrete with a noise texture (blotches and pores) on the same box meshes.
func _concrete(color: Color) -> StandardMaterial3D:
	var material := _material(color)
	material.roughness = 0.9
	return material

func _road_material(color: Color, timber := false, lane_markings := true, gravel := false) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.set_shader_parameter("gravel", gravel)
	material.shader = ROAD_DETAIL
	material.set_shader_parameter("base_color", color)
	material.set_shader_parameter("surface_pattern", SURFACE_NOISE)
	material.set_shader_parameter("timber", timber)
	material.set_shader_parameter("lane_markings", lane_markings)
	return material

func _water_material(color: Color, deep: Color, shallow := Color("75dbb8"), sky := Color("85bcea"), cap := 0.62, foam := 1.0, spec := 0.7, rough := 0.12) -> ShaderMaterial:
	var water := ShaderMaterial.new()
	water.shader = preload("res://games/french-truck/world/river_surface.gdshader")
	water.set_shader_parameter("water_color", color)
	water.set_shader_parameter("deep_color", deep)
	water.set_shader_parameter("shallow_color", shallow)
	water.set_shader_parameter("sky_color", sky)
	water.set_shader_parameter("fresnel_cap", cap)
	water.set_shader_parameter("foam_amount", foam)
	water.set_shader_parameter("specular_amount", spec)
	water.set_shader_parameter("roughness_base", rough)
	water.set_shader_parameter("surface_pattern", SURFACE_NOISE)
	return water

func _landscape_material(color: Color, snow_caps := false) -> ShaderMaterial:
	var ground := ShaderMaterial.new()
	ground.shader = GROUND_DETAIL
	ground.set_shader_parameter("ground_color", color)
	ground.set_shader_parameter("surface_pattern", SURFACE_NOISE)
	ground.set_shader_parameter("snow_caps", snow_caps)
	return ground

func _corridor_material() -> ShaderMaterial:
	var ground := ShaderMaterial.new()
	ground.shader = CORRIDOR_TERRAIN
	ground.set_shader_parameter("surface_pattern", SURFACE_NOISE)
	return ground

func _guardrail_material() -> StandardMaterial3D:
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color("b9bfc2")
	steel.metallic = 0.55
	steel.roughness = 0.42
	steel.cull_mode = BaseMaterial3D.CULL_DISABLED
	return steel

func _material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.94
	return mat
