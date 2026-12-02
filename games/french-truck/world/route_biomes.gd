extends RefCounted

const PlantMeshes = preload("res://games/french-truck/world/plant_meshes.gd")
## Procedural roadside environments in route coordinates (meters).
## Each band blends into the native landscape at both ends and keeps the road datum.

const BOARDWALK := 0
const GALLERY := 1
const KARST := 2
const WIND_SHORE := 3
const GRASSLAND := 4
const GLACIAL_LAKE := 5
const RAIL_GORGE := 6
const FLOODPLAIN := 7
const RED_VIADUCT := 8
const ALPINE_PASS := 9

const NAMES := [
	"Ribera amazónica", "Galería de roca", "Serranía tropical", "Orilla altiplánica",
	"Valle de viñedos", "Lagunas de altura", "Garganta del valle", "Llanos de Moxos",
	"Cañón rojo", "Cordillera nevada",
]
## One biome per department. Galleries are the seeded overlay on mountain roads.
const DEPARTMENT_BIOME := {
	"Pando": BOARDWALK, "Santa Cruz": KARST, "Beni": FLOODPLAIN, "Cochabamba": RAIL_GORGE,
	"La Paz": ALPINE_PASS, "Oruro": WIND_SHORE, "Potosí": GLACIAL_LAKE,
	"Chuquisaca": RED_VIADUCT, "Tarija": GRASSLAND,
}
const MOUNTAIN_DEPARTMENTS := ["La Paz", "Cochabamba", "Chuquisaca", "Potosí", "Oruro", "Tarija"]
const MOUNTAIN_PROFILES := ["sierra", "cliff"]
## Crossfade widths (route meters) at department borders and between stretches of one department.
const BORDER_FADE := 600.0
const INNER_FADE := 130.0
## How much each biome bends the road (0 straight, 1 sinuous).
const CURVINESS := [0.25, 1.0, 0.7, 0.2, 0.5, 0.35, 0.9, 0.15, 0.8, 1.0]
const COLORS := [
	Color("3a8f3c"), Color("86664a"), Color("39862f"), Color("b09a5a"),
	Color("6f9f33"), Color("8f9a78"), Color("48892f"), Color("4f9140"),
	Color("8c4f3b"), Color("968e7e"),
]
# Hill amplitude (m) near the road and mountain height (m) at the corridor edge.
const RELIEF := [
	Vector2(3.0, 48.0), Vector2(4.5, 62.0), Vector2(4.0, 84.0), Vector2(2.2, 16.0),
	Vector2(3.4, 24.0), Vector2(4.5, 118.0), Vector2(5.0, 78.0), Vector2(1.4, 10.0),
	Vector2(5.0, 74.0), Vector2(6.0, 136.0),
]
const SNOW_PRONE := [0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.85]
const RED_ROCK := [0.0, 0.62, 0.08, 0.0, 0.0, 0.0, 0.18, 0.0, 1.0, 0.0]
# Heights relative to the road at bank tiers 1–5, from the shoulder out.
const LEFT_BANK := [
	[-3.2,-2.4,5.5,14.0,27.0], [10.0,22.0,34.0,52.0,77.0],
	[-7.0,-13.0,-7.0,24.0,36.0], [2.0,6.0,12.0,20.0,36.0],
	[-0.5,0.6,3.5,5.0,11.0], [0.4,1.3,7.0,22.0,48.0],
	[8.0,19.0,30.0,58.0,91.0], [0.9,1.6,2.4,3.0,5.0],
	[-10.0,-21.0,-27.0,-20.0,16.0], [4.5,12.0,23.0,48.0,84.0],
]
const RIGHT_BANK := [
	[-3.8,-4.5,-5.0,6.0,21.0], [-4.0,-12.0,-14.0,6.0,30.0],
	[-7.0,-13.0,-10.0,6.0,35.0], [0.9,1.6,2.4,3.0,4.0],
	[-0.6,0.7,3.5,5.0,11.0], [-4.2,-6.4,-8.0,-9.0,-6.0],
	[-8.0,-16.0,-17.0,-9.0,29.0], [0.9,1.6,2.4,3.0,5.0],
	[-12.0,-25.0,-30.0,-26.0,19.0], [-3.5,-9.0,-11.0,20.0,70.0],
]
const RAIL_EDGE := {
	BOARDWALK: 0.45, GALLERY: 0.8, KARST: 0.63, GLACIAL_LAKE: 0.65,
	RAIL_GORGE: 0.66, FLOODPLAIN: 0.53, RED_VIADUCT: 0.67, ALPINE_PASS: 0.58,
}
const WATER_Y := {BOARDWALK: 1.55, WIND_SHORE: 2.2, GLACIAL_LAKE: 2.6, RAIL_GORGE: 11.2, FLOODPLAIN: 1.35}
const WATER_WIDTH := {BOARDWALK: Vector2(-34, 66), WIND_SHORE: Vector2(7, 1500),
	GLACIAL_LAKE: Vector2(7, 1500), RAIL_GORGE: Vector2(16, 150), FLOODPLAIN: Vector2(-1600, 1500)}
const WATER_MATERIAL := {BOARDWALK: "biome_pando_river", WIND_SHORE: "biome_oruro_lake",
	GLACIAL_LAKE: "biome_potosi_lake", RAIL_GORGE: "biome_gorge_river", FLOODPLAIN: "biome_beni_river"}

var bands: Array[Vector4] = []
## Department borders crossed by the road: {"offset", "department"} where the new department starts.
var borders: Array = []
## Department stretches in route meters: {"start", "end", "department"}.
var departments: Array = []
## Concrete bridges over water: up to three per corridor, {x: start, y: end} in route meters.
var bridges: Array = []
## Water stretches that may take a bridge; kept only when water covers the whole span (validate_bridges).
var bridge_candidates: Array = []
var cliff := false
var _noise := FastNoiseLite.new()
var _span_offset := NAN
var _span_value := Vector2i.ZERO
## Route meters per 1:20 meter. Along-road distances tuned at 1:20 are multiplied by this.
var _stretch := 1.0
static var _rings_cache: Dictionary = {}
var _cube := BoxMesh.new()
var _spire := CylinderMesh.new()
var _rock := SphereMesh.new()

func _init() -> void:
	_spire.top_radius = 0.15
	_spire.bottom_radius = 0.5
	_spire.height = 1.0
	_spire.radial_segments = 7
	_rock.radial_segments = 7
	_rock.rings = 4

func configure(road: Dictionary, length: float, scale: float, from_department: String) -> void:
	bands.clear()
	borders.clear()
	departments.clear()
	bridges.clear()
	bridge_candidates.clear()
	cliff = String(road.profile) == "cliff"
	_span_offset = NAN
	_stretch = 20.0 / scale
	# Towns and their depots keep the first and last 290 m of the corridor.
	var available := maxf(0.0, length - 580.0)
	if available < 90.0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = (String(road.a) + ":" + String(road.b) + ":biomes").hash()
	_noise.seed = int(rng.seed) % 100000
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	# Variety repeats every ~2.5 real km.
	_noise.frequency = scale / 2500.0
	var runs: Array = [{"department": from_department, "from": 0.0, "to": 1.0}]
	if available >= 1300.0:
		runs = _department_runs(road, from_department)
	var blocks: Array = []
	for run: Dictionary in runs:
		_fill_blocks(blocks, road, rng, String(run.department), 290.0 + available * float(run.from),
			290.0 + available * float(run.to))
	# Neighbouring stretches of one biome become a single band.
	var merged: Array = []
	for block: Dictionary in blocks:
		if not merged.is_empty() and merged[-1].kind == block.kind and merged[-1].department == block.department:
			merged[-1]["end"] = block.end
		else:
			merged.append(block)
	blocks = merged
	for i in blocks.size():
		var block: Dictionary = blocks[i]
		# The corridor ends fade over the inner width, so the terrain never jumps at a town.
		var left := _end_fade(block) if i == 0 else _boundary_fade(blocks[i - 1], block)
		var right := _end_fade(block) if i == blocks.size() - 1 else _boundary_fade(block, blocks[i + 1])
		var start := float(block.start) - (0.0 if i == 0 else left * 0.5)
		var end := float(block.end) + (0.0 if i == blocks.size() - 1 else right * 0.5)
		bands.append(Vector4(block.kind, start, end, maxf(left, right)))
		departments.append({"start": block.start, "end": block.end, "department": block.department})
		if i > 0 and String(blocks[i - 1].department) != String(block.department):
			borders.append({"offset": block.start, "department": block.department})
	# Longest water stretches are candidates; validate_bridges keeps the ones with water under them.
	var water: Array = []
	for band: Vector4 in bands:
		if WATER_WIDTH.has(int(band.x)) and band.z - band.y >= 300.0:
			water.append(band)
	water.sort_custom(func(a: Vector4, b: Vector4) -> bool: return (a.z - a.y) > (b.z - b.y))
	for band: Vector4 in water.slice(0, 6):
		var middle := (band.y + band.z) * 0.5
		bridge_candidates.append(Vector2(middle - 90.0, middle + 90.0))

## Keeps up to three candidate bridges whose whole span stands in water (checked every 10 m).
## Call after the services are scheduled, since the terrain depends on them.
func validate_bridges(route) -> void:
	bridges.clear()
	for span: Vector2 in bridge_candidates:
		if bridges.size() >= 3:
			break
		var band := _band_at(span.x + 90.0)
		if band.z <= band.y:
			continue
		var edges: Vector2 = WATER_WIDTH[int(band.x)]
		var x := clampf(12.5, edges.x + 1.0, edges.y - 1.0)
		var wet := true
		var o := span.x
		while o <= span.y and wet:
			wet = flooded(route, o, x, route.scenery_height(o, x))
			o += 10.0
		if wet:
			bridges.append(span)
	bridges.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)

func _band_at(offset: float) -> Vector4:
	for band in bands:
		if offset >= band.y and offset <= band.z:
			return band
	return Vector4.ZERO

## Basin depth factor under a bridge candidate: 1 inside the span, ramping down over 60 m outside it.
## The outer edge wobbles with noise, so the pond is not a rectangle.
func _candidate_depth(offset: float, side: float, tier: int) -> float:
	var depth := 0.0
	for span: Vector2 in bridge_candidates:
		var outside := maxf(span.x - offset, offset - span.y)
		if outside <= 0.0:
			return 1.0
		var ramp := smoothstep(0.0, 1.0, 1.0 - clampf(outside / 60.0, 0.0, 1.0))
		ramp *= clampf(0.55 + 0.6 * variety(offset + side * 137.0 + tier * 53.0), 0.0, 1.0)
		depth = maxf(depth, ramp)
	return depth

## True where a site on the given lateral is dry and clear of bridges (used for the lookout).
func dry_site(offset: float, lateral: float) -> bool:
	if wetness(offset, lateral) >= 0.5 or wetness(offset, -lateral) >= 0.5:
		return false
	for span: Vector2 in bridge_candidates:
		if offset >= span.x - 60.0 and offset <= span.y + 60.0:
			return false
	return true

func _boundary_fade(before: Dictionary, after: Dictionary) -> float:
	var wanted := BORDER_FADE if String(before.department) != String(after.department) else INNER_FADE
	var shorter := minf(float(before.end) - float(before.start), float(after.end) - float(after.start))
	# A fade never takes more than a third of the shorter stretch, so every biome reaches full weight.
	return minf(wanted, maxf(40.0, shorter / 3.0))

func _end_fade(block: Dictionary) -> float:
	return minf(INNER_FADE, maxf(40.0, (float(block.end) - float(block.start)) / 3.0))

## Splits one department stretch into biome blocks. Mountain roads alternate the department
## biome with gallery stretches; the Yungas (La Paz, cliff roads) are mostly gallery.
func _fill_blocks(blocks: Array, road: Dictionary, rng: RandomNumberGenerator, department: String,
		start: float, finish: float) -> void:
	var kind: int = DEPARTMENT_BIOME.get(department, GRASSLAND)
	var profile := String(road.profile)
	# Lowland Yungas and the river road through them are green hills, never Cordillera.
	if department == "La Paz" and profile in ["river", "cliff"]:
		kind = KARST
	if not (department in MOUNTAIN_DEPARTMENTS and profile in MOUNTAIN_PROFILES):
		blocks.append({"kind": kind, "department": department, "start": start, "end": finish})
		return
	var yungas := department == "La Paz" and profile == "cliff"
	var gallery := yungas
	var at := start
	while at < finish:
		var length: float
		if yungas:
			length = rng.randf_range(800.0, 1100.0) if gallery else rng.randf_range(100.0, 200.0)
		elif gallery:
			length = rng.randf_range(600.0, 1500.0)
		else:
			length = rng.randf_range(650.0, 1000.0)
		var stop := minf(finish, at + length)
		if finish - stop < 300.0:
			stop = finish
		blocks.append({"kind": GALLERY if gallery else kind, "department": department, "start": at, "end": stop})
		at = stop
		gallery = (not gallery) if yungas else (not gallery and rng.randf() < 0.7)

## Department of each stretch of the road polyline (lon/lat, from a to b), by polygon test.
func _department_runs(road: Dictionary, from_department: String) -> Array:
	var whole: Array = [{"department": from_department, "from": 0.0, "to": 1.0}]
	var line: Array = road.get("line", [])
	if line.size() < 2:
		return whole
	var cumulative := PackedFloat32Array([0.0])
	for i in range(1, line.size()):
		cumulative.append(cumulative[-1] + _km_between(line[i - 1], line[i]))
	var total := cumulative[-1]
	if total <= 0.0:
		return whole
	var rings := _rings()
	var samples := clampi(ceili(total / 1.5), 40, 400)
	var names: Array = []
	var current := from_department
	for k in range(samples + 1):
		var at := _point_along(line, cumulative, total * float(k) / float(samples))
		for name: String in rings:
			if Geometry2D.is_point_in_polygon(at, rings[name]):
				current = name
				break
		names.append(current)
	# The corridor may be stored in the opposite direction to its line.
	if String(names[0]) != from_department and String(names[-1]) == from_department:
		names.reverse()
	var runs: Array = []
	for k in samples:
		var name: String = names[k]
		if runs.is_empty() or String(runs[-1].department) != name:
			runs.append({"department": name, "from": float(k) / samples, "to": float(k + 1) / samples})
		else:
			runs[-1]["to"] = float(k + 1) / samples
	# Stretches under 4 km merge into their neighbour (slivers at a corner of a department).
	var minimum := 4.0 / total
	var merged: Array = []
	for run: Dictionary in runs:
		if not merged.is_empty() and float(run.to) - float(run.from) < minimum:
			merged[-1]["to"] = run.to
		elif not merged.is_empty() and float(merged[-1].to) - float(merged[-1].from) < minimum:
			run["from"] = merged[-1].from
			merged[-1] = run
		else:
			merged.append(run)
	# Merging can leave two stretches of one department side by side.
	var joined: Array = []
	for run: Dictionary in merged:
		if not joined.is_empty() and String(joined[-1].department) == String(run.department):
			joined[-1]["to"] = run.to
		else:
			joined.append(run)
	joined[0]["from"] = 0.0
	joined[-1]["to"] = 1.0
	return joined

func _point_along(line: Array, cumulative: PackedFloat32Array, distance: float) -> Vector2:
	var i := 1
	while i < line.size() - 1 and cumulative[i] < distance:
		i += 1
	var span := cumulative[i] - cumulative[i - 1]
	var t := 0.0 if span <= 0.0 else clampf((distance - cumulative[i - 1]) / span, 0.0, 1.0)
	return Vector2(float(line[i - 1][0]), float(line[i - 1][1])).lerp(Vector2(float(line[i][0]), float(line[i][1])), t)

func _km_between(a: Array, b: Array) -> float:
	var lat := deg_to_rad((float(a[1]) + float(b[1])) * 0.5)
	var dx := (float(b[0]) - float(a[0])) * cos(lat) * 111.32
	var dy := (float(b[1]) - float(a[1])) * 110.57
	return sqrt(dx * dx + dy * dy)

static func _rings() -> Dictionary:
	if _rings_cache.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://games/french-truck/data/departamentos.json"))
		if data is Dictionary:
			for name: String in data:
				var ring := PackedVector2Array()
				for point: Array in data[name]:
					ring.append(Vector2(float(point[0]), float(point[1])))
				_rings_cache[name] = ring
	return _rings_cache

## Index range [first, end) of the bands that can hold this offset (bands are sorted and
## only neighbours overlap, so the range stays one or two bands wide).
func _span(offset: float) -> Vector2i:
	# Most queries repeat the offset of the previous one (one terrain row asks several things).
	if offset == _span_offset:
		return _span_value
	var first := _bound(offset, true)
	_span_offset = offset
	_span_value = Vector2i(first, maxi(first, _bound(offset, false)))
	return _span_value

func _bound(offset: float, ends: bool) -> int:
	var low := 0
	var high := bands.size()
	while low < high:
		var mid := (low + high) >> 1
		var key: float = bands[mid].z if ends else bands[mid].y
		if key <= offset:
			low = mid + 1
		else:
			high = mid
	return low

## Smooth value in -1..1 that varies the relief, vegetation and bends in stretches of 1.5–4 km.
func variety(offset: float) -> float:
	return clampf(_noise.get_noise_1d(offset) * 1.6, -1.0, 1.0)

## Bend amount of the road at this offset (0 straight plains, 1 sinuous mountains).
func curviness(offset: float) -> float:
	var amount := 0.5
	var span := _span(offset)
	for i in range(span.x, span.y):
		var band := bands[i]
		amount = lerpf(amount, float(CURVINESS[int(band.x)]), weight(band, offset))
	return amount

func department_at(offset: float) -> String:
	for stretch: Dictionary in departments:
		if offset >= float(stretch.start) and offset < float(stretch.end):
			return String(stretch.department)
	return ""

func weight(band: Vector4, offset: float) -> float:
	return smoothstep(band.y, band.y + band.w, offset) * (1.0 - smoothstep(band.z - band.w, band.z, offset))

func kind_at(offset: float) -> int:
	var strongest := 0.0
	var kind := -1
	var span := _span(offset)
	for i in range(span.x, span.y):
		var band := bands[i]
		var amount := weight(band, offset)
		if amount > strongest:
			strongest = amount
			kind = int(band.x)
	return kind

func landscape_color(offset: float, base: Color) -> Color:
	var span := _span(offset)
	for i in range(span.x, span.y):
		var band := bands[i]
		var strength := 0.30 if int(band.x) == GRASSLAND else (0.9 if int(band.x) == FLOODPLAIN else 0.62)
		base = base.lerp(COLORS[int(band.x)], weight(band, offset) * strength)
		if int(band.x) == FLOODPLAIN:
			# Soil patches over the floodplain: light earth and darker green, a few hundred metres across.
			var patch := 0.5 + 0.5 * sin(offset * 0.021 + variety(offset) * 5.0)
			var w := weight(band, offset)
			base = base.lerp(Color("a89f6c"), 0.22 * patch * w).lerp(Color("3d6b33"), 0.2 * (1.0 - patch) * w)
	return base

func relief_scale(offset: float) -> Vector2:
	var amount := Vector2(3.0, 20.0)
	var span := _span(offset)
	for i in range(span.x, span.y):
		var band := bands[i]
		amount = amount.lerp(RELIEF[int(band.x)], weight(band, offset))
	return amount * (1.0 + 0.35 * variety(offset))

func snow_potential(offset: float) -> float:
	var amount := 0.0
	var span := _span(offset)
	for i in range(span.x, span.y):
		var band := bands[i]
		amount = maxf(amount, float(SNOW_PRONE[int(band.x)]) * weight(band, offset))
	return amount

func redness(offset: float) -> float:
	var amount := 0.0
	var span := _span(offset)
	for i in range(span.x, span.y):
		var band := bands[i]
		amount = maxf(amount, float(RED_ROCK[int(band.x)]) * weight(band, offset))
	return amount

## Weight of the water body that occupies this lateral position, 0 on dry land.
func wetness(offset: float, x: float) -> float:
	var amount := 0.0
	var span := _span(offset)
	for i in range(span.x, span.y):
		var band := bands[i]
		var kind := int(band.x)
		if WATER_WIDTH.has(kind) and x >= WATER_WIDTH[kind].x - 6.0 and x <= WATER_WIDTH[kind].y + 6.0:
			amount = maxf(amount, weight(band, offset))
	return amount

func bank_height(offset: float, side: float, tier: int, baseline: float, ground: float, blend: float) -> float:
	var span := _span(offset)
	for i in range(span.x, span.y):
		var band := bands[i]
		var amount := weight(band, offset) * blend
		if amount <= 0.0:
			continue
		var kind := int(band.x)
		var relief := float((LEFT_BANK if side < 0.0 else RIGHT_BANK)[kind][tier - 1])
		var ripple := sin(offset * 0.017 + side) * tier * 0.31 + cos(offset * 0.007 + tier) * tier * 0.30
		var target := relief + ground + ripple
		if kind == FLOODPLAIN or kind == WIND_SHORE:
			# Basins dip below the water level in stretches of 0.5–2 km; the rest of the plain stays dry.
			# Under a bridge candidate the basin is always full, so the bridge has water beneath it.
			# The tier stands in for the lateral distance, so the pond edge is not parallel to the road.
			var dip := maxf(6.0 * _candidate_depth(offset, side, tier), 3.8 * smoothstep(0.5, 0.8, variety(offset + side * 421.0 + tier * 67.0)))
			if kind == WIND_SHORE:
				# Lake banks: the dip starts gently over the first two tiers, so the bank is a slope, not a wall.
				dip *= [0.3, 0.65, 1.0, 1.0, 1.0, 1.0][clampi(tier - 1, 0, 5)]
			target -= dip
		if cliff and kind == KARST:
			# Cliff road: the valley falls away on the void side and rises as rock on the other.
			target = ground - 4.0 - 7.0 * tier if side < 0.0 else ground + 6.0 * tier
		if WATER_Y.has(kind) and relief < -1.0:
			ripple *= 0.42
			target = relief + baseline - WATER_Y[kind] * 0.25 + ripple
			# Elevated carriageways and reservoirs share a fixed water level.
			if kind in [WIND_SHORE, GLACIAL_LAKE, RAIL_GORGE]:
				target = minf(target, ground + relief + ripple)
		ground = lerpf(ground, target, amount)
	return ground

func deck_drop(offset: float) -> float:
	var drop := 0.0
	var span := _span(offset)
	for i in range(span.x, span.y):
		var band := bands[i]
		match int(band.x):
			BOARDWALK: drop += 2.9 * weight(band, offset)
			KARST: drop += 7.5 * weight(band, offset)
			RED_VIADUCT: drop += 12.0 * weight(band, offset)
	return drop

func roadside_limit(offset: float, width: float, shoulder: float) -> float:
	var span := _span(offset)
	for i in range(span.x, span.y):
		var band := bands[i]
		var kind := int(band.x)
		if RAIL_EDGE.has(kind):
			var constraint := smoothstep(0.50, 0.70, weight(band, offset))
			var edge := width + float(RAIL_EDGE[kind]) - 1.25
			shoulder = minf(shoulder, lerpf(shoulder, edge, constraint))
	return shoulder

func width_factor(offset: float) -> float:
	var value := 1.0
	var span := _span(offset)
	for i in range(span.x, span.y):
		var band := bands[i]
		var kind := int(band.x)
		if kind == GALLERY or kind == RAIL_GORGE:
			value -= 0.083 * weight(band, offset)
	return value

func road_height(offset: float, base: float, flatness: float) -> float:
	var height := base
	var span := _span(offset)
	for i in range(span.x, span.y):
		var band := bands[i]
		var kind := int(band.x)
		var amount := weight(band, offset)
		if kind in [BOARDWALK, WIND_SHORE, GLACIAL_LAKE, FLOODPLAIN]:
			height = lerpf(height, sin(offset * 0.0027 / _stretch) * 0.38, amount * flatness)
		elif kind == ALPINE_PASS:
			height += sin((offset - band.y) * 0.0072 / _stretch) * 3.2 * amount
	return height

## Lateral bend of the road: sinuous in the Cordillera and the gallery, straight on the plains.
func bend_at(offset: float) -> float:
	var bend := 0.0
	var span := _span(offset)
	for i in range(span.x, span.y):
		var band := bands[i]
		var amount := weight(band, offset)
		if amount <= 0.0:
			continue
		match int(band.x):
			ALPINE_PASS:
				bend += sin((offset - band.y) * TAU / (350.0 * _stretch)) * 74.0 * amount
			GALLERY:
				bend += sin((offset - band.y) * TAU / (260.0 * _stretch)) * 46.0 * amount
	return bend * (1.0 + 0.4 * variety(offset))

func density(offset: float) -> float:
	var density_scale := 1.0
	var span := _span(offset)
	for i in range(span.x, span.y):
		var band := bands[i]
		var factor := 1.0
		match int(band.x):
			BOARDWALK, KARST: factor = 1.30
			GLACIAL_LAKE, ALPINE_PASS: factor = 0.27
			GRASSLAND, WIND_SHORE: factor = 0.44
			FLOODPLAIN: factor = 0.57
			RED_VIADUCT: factor = 0.45
		density_scale = lerpf(density_scale, factor, weight(band, offset))
	return clampf(density_scale * (1.0 + 0.3 * variety(offset)), 0.1, 1.6)

func flooded(route, offset: float, x: float, height: float) -> bool:
	var span := _span(offset)
	for i in range(span.x, span.y):
		var band := bands[i]
		var kind := int(band.x)
		if not WATER_WIDTH.has(kind) or weight(band, offset) < 0.12:
			continue
		var edges: Vector2 = WATER_WIDTH[kind]
		if x >= edges.x and x <= edges.y and height < _water_surface_at(route, band, offset, _water_level(route, band)) + 0.18:
			return true
	return false

func _water_level(route, band: Vector4) -> float:
	var kind := int(band.x)
	# Lake regions flatten to zero; the gorge uses the center road datum.
	return (route.elevation((band.y + band.z) * 0.5) if kind == RAIL_GORGE else 0.0) - WATER_Y[kind]

func build_page(route, from: float, to: float) -> void:
	for band in bands:
		var start := maxf(from, band.y)
		var finish := minf(to, band.z)
		if finish - start < 1.0:
			continue
		var kind := int(band.x)
		if WATER_WIDTH.has(kind):
			_water(route, band, start, finish)
		_structures(route, band, start, finish)
	_bridge_pass(route, from, to)

## Concrete bridges: parapet walls on both edges of the deck and piers down to the water.
func _bridge_pass(route, from: float, to: float) -> void:
	var parts: Dictionary = {}
	var shapes: Dictionary = {}
	for span: Vector2 in bridges:
		if span.y < from or span.x > to:
			continue
		var start := maxf(from, span.x)
		var finish := minf(to, span.y)
		var s := start
		while s < finish:
			var at := minf(finish, s + 4.0)
			var mid := (s + at) * 0.5
			var turn := Basis.looking_at(route.road_forward(mid))
			for side: float in [-1.0, 1.0]:
				var edge: float = route.width_at(mid) + 0.45
				var wall: Vector3 = route.road_point(mid, side * edge)
				_place(parts, shapes, "biome_concrete", _cube, wall + Vector3.UP * 0.6, Vector3(0.45, 1.2, 4.1), turn)
			s = at
		var pier_at := start + 12.0
		while pier_at < finish:
			for side: float in [-1.0, 1.0]:
				_pier(route, parts, shapes, pier_at, side * (route.width_at(pier_at) - 0.4), 1.8, "biome_concrete")
			pier_at += 24.0
	for key: String in parts:
		var material := key.get_slice(":", 0)
		route._batch("Puente " + material, shapes[key], parts[key], material)

func _water(route, band: Vector4, start: float, finish: float) -> void:
	var kind := int(band.x)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim := SurfaceTool.new()
	rim.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := ceili((finish - start) / 12.0)
	var level := _water_level(route, band)
	var edges: Vector2 = WATER_WIDTH[kind]
	var wet := 0
	var shore := 0
	for i in steps:
		var a := lerpf(start, finish, float(i) / steps)
		var b := lerpf(start, finish, float(i + 1) / steps)
		if route.city_contains(a, 0.0) or route.city_contains(b, 0.0):
			continue
		wet += 1
		var corners := [[a, edges.x], [a, edges.y], [b, edges.y], [b, edges.x]]
		for index in [0, 3, 2, 0, 2, 1]:
			var corner: Array = corners[index]
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(corner[1], corner[0]))
			st.add_vertex(_water_point(route, band, corner[0], corner[1], level))
		# Visible mud rim on the land side of the nearest edges.
		if absf(edges.x) <= 100.0:
			_rim(route, rim, a, b, edges.x, -3.0)
			shore += 1
		if edges.y <= 100.0:
			_rim(route, rim, a, b, edges.y, 3.0)
			shore += 1
	if wet == 0:
		return
	var water: MeshInstance3D = route._mesh(NAMES[kind], st.commit(), route.materials[WATER_MATERIAL[kind]])
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if shore > 0:
		# Beni lagoons get a darker mud ring; the other lakes keep the sand shore.
		var ring: Material = route.materials.biome_mud if kind == FLOODPLAIN else route.materials.shore
		route._mesh(NAMES[kind] + " orilla", rim.commit(), ring)

## Shore rim on the land side. It never comes closer than SHORE_CLEAR metres to the centreline,
## so the lake edge stops short of the road shoulder.
const SHORE_CLEAR := 9.0

func _rim(route, st: SurfaceTool, a: float, b: float, edge: float, outward: float) -> void:
	var inner := edge + outward
	if absf(edge) < SHORE_CLEAR and absf(inner) < SHORE_CLEAR:
		return
	var side := signf(edge)
	var near := side * maxf(absf(edge), SHORE_CLEAR)
	var far := side * maxf(absf(inner), SHORE_CLEAR)
	var corners := [[a, near], [a, far], [b, far], [b, near]]
	for index in [0, 3, 2, 0, 2, 1]:
		var corner: Array = corners[index]
		var at: Vector3 = route.land_point(corner[0], corner[1])
		at.y = route.scenery_height(corner[0], corner[1]) + 0.05
		st.set_normal(Vector3.UP)
		st.add_vertex(at)

func _water_point(route, band: Vector4, s: float, x: float, level: float) -> Vector3:
	var reach := smoothstep(0.0, 0.43, weight(band, s))
	var shore := maxf(7.4, route.width_at(s) + 1.0)
	var near := signf(x) * minf(shore, absf(x))
	var point: Vector3 = route.land_point(s, lerpf(near, x, reach))
	point.y = _water_surface_at(route, band, s, level)
	return point

## One level per water body: the surface never steps at a band edge or along the road.
func _water_surface_at(route, band: Vector4, s: float, level: float) -> float:
	return level

func _structures(route, band: Vector4, start: float, finish: float) -> void:
	var kind := int(band.x)
	var parts: Dictionary = {}
	var shapes: Dictionary = {}
	var spacing := 12.0
	match kind:
		BOARDWALK: spacing = 8.0
		KARST: spacing = 29.0
		WIND_SHORE: spacing = 14.0
		GRASSLAND: spacing = 15.0
		GLACIAL_LAKE, FLOODPLAIN: spacing = 12.0
		RED_VIADUCT: spacing = 18.0
		GALLERY: spacing = 36.0
		ALPINE_PASS: spacing = 16.0
	var first := ceili(start / spacing)
	for i in range(first, ceili(finish / spacing)):
		var s := float(i) * spacing
		if weight(band, s) < 0.60 or minf(route.biome_clearance(s), route.biome_clearance(s + spacing)) < 21.0:
			continue
		var w: float = route.width_at(s)
		var forward: Vector3 = route.road_forward(s)
		var turn := Basis.looking_at(forward)
		match kind:
			BOARDWALK:
				_rails(route, parts, shapes, s, spacing, w + RAIL_EDGE[kind], "wood")
				for side: float in [-1.0, 1.0]:
					_pier(route, parts, shapes, s, side * (w - 0.5), 0.58, "wood")
			GALLERY:
				var face := -w - 1.4
				var concrete := "gallery_concrete" if i % 2 == 0 else "gallery_concrete_b"
				# Hillside pillars 1.1 m wide and road-side ones 0.7 m, one every 36 m.
				_place(parts, shapes, concrete, _cube, route.road_point(s, face) + Vector3.UP * 3.45, Vector3(1.1, 6.9, 1.6), turn)
				var apron: float = w + RAIL_EDGE[kind]
				# Thick roof slab over the cliff-side shoulder, tilted so its hillside edge rests lower on the slope.
				var lean := turn * Basis(Vector3.BACK, 0.16)
				_place(parts, shapes, concrete, _cube, route.road_point(s + spacing * 0.5, -(w + 2.6)) + Vector3.UP * 7.1,
					Vector3(4.6, 1.1, spacing + 0.4), lean)
				# Loose stones and earth on the roof.
				for k in 2:
					var stone: Vector3 = route.road_point(s + spacing * (0.3 + 0.4 * k), -(w + 2.0 + 1.3 * k)) + Vector3.UP * 7.9
					_place(parts, shapes, "rock_face", _rock, stone, Vector3(0.9, 0.6, 0.8) * (0.8 + 0.3 * k), turn)
				if i % 3 != 1:
					_place(parts, shapes, concrete, _cube, route.road_point(s, apron) + Vector3.UP * 3.45, Vector3(0.7, 6.9, 1.5), turn)
				_rails(route, parts, shapes, s, spacing, apron, "biome_steel")
				# Railing on the outer edge of the roof slab.
				var rail_a: Vector3 = route.road_point(s, -(w + 4.9)) + Vector3.UP * 8.2
				var rail_b: Vector3 = route.road_point(s + spacing, -(w + 4.9)) + Vector3.UP * 8.2
				_beam(parts, shapes, "biome_steel", rail_a, rail_b, 0.1)
			KARST:
				_rails(route, parts, shapes, s, spacing, w + RAIL_EDGE[kind], "biome_steel")
				for side: float in [-1.0, 1.0]:
					_pier(route, parts, shapes, s, side * (w - 1.1), 1.8, "biome_concrete")
					var x := side * (35.0 + float(posmod(i * 17, 55)))
					var at: Vector3 = route.land_point(s, x)
					at.y = route.scenery_height(s, x)
					var height := 6.0 + float(posmod(i * 31, 3))
					var girth := 6.0 + float(posmod(i * 17, 3))
					_place(parts, shapes, "peak", PlantMeshes.baked("pico", 0), at + Vector3.UP * (height * 0.41), Vector3(girth, height, girth * 0.85), turn)
			WIND_SHORE:
				_reeds(route, parts, shapes, s, i)
				if posmod(i, 9) == 4:
					_adobe(route, parts, shapes, s, -24.0 - float(posmod(i * 13, 40)))
			GRASSLAND:
				for side: float in [-1.0, 1.0]:
					_fence(route, parts, shapes, s, side * 15.0, spacing)
				if posmod(i, 4) == 1:
					_terrace(route, parts, shapes, s, -24.0, spacing)
			GLACIAL_LAKE:
				_rails(route, parts, shapes, s, spacing, w + RAIL_EDGE[kind], "biome_steel")
				if posmod(i, 6) == 3:
					_cactus(route, parts, shapes, s, -16.0 - float(posmod(i * 11, 14)), i)
				if posmod(i, 5) == 2:
					continue
				var x := -14.0 - float(posmod(i * 11, 76))
				var at: Vector3 = route.land_point(s, x)
				at.y = route.scenery_height(s, x)
				var scale := 0.45 + float(posmod(i * 17, 29)) * 0.041
				var rock_turn := turn.rotated(Vector3.UP, sin(float(i)) * 0.91)
				_place(parts, shapes, "biome_slate", _rock, at + Vector3.UP * 0.42 * scale,
					Vector3(4.8, 3.2, 5.4) * scale, rock_turn)
				if posmod(i, 4) != 1:
					_place(parts, shapes, "biome_snow", _rock, at + Vector3.UP * 1.52 * scale,
						Vector3(3.9, 1.4, 4.5) * scale, rock_turn)
			RAIL_GORGE:
				_rails(route, parts, shapes, s, spacing, w + RAIL_EDGE[kind], "biome_steel")
				_railway(route, parts, shapes, s, spacing)
				_pier(route, parts, shapes, s, w - 0.7, 1.5, "biome_concrete")
			FLOODPLAIN:
				_rails(route, parts, shapes, s, spacing, w + RAIL_EDGE[kind], "biome_steel")
				# Continuous wire fence on both sides, in the steel batch the floodplain already uses.
				for side: float in [-1.0, 1.0]:
					_fence(route, parts, shapes, s, side * 16.0, spacing, "biome_steel")
				for side: float in [-1.0, 1.0]:
					var at: Vector3 = route.land_point(s, side * 8.0)
					at.y = route.scenery_height(s, side * 8.0)
					_place(parts, shapes, "biome_concrete", _rock, at + Vector3.UP * 0.1, Vector3(2.9, 0.8, 3.6), turn)
			RED_VIADUCT:
				_truss(route, parts, shapes, s, spacing, w + RAIL_EDGE[kind], i)
			ALPINE_PASS:
				_rails(route, parts, shapes, s, spacing, w + RAIL_EDGE[kind], "biome_steel")
				if i % 3 == 0:
					var at: Vector3 = route.road_point(s, w + 1.15)
					_place(parts, shapes, "black", _cube, at + Vector3.UP * 0.88, Vector3(0.12, 1.76, 0.14), turn)
					_place(parts, shapes, "yellow", _cube, at + Vector3.UP * 1.70, Vector3(0.94, 0.50, 0.10), turn)
	for key: String in parts:
		var material := key.get_slice(":", 0)
		route._batch(NAMES[kind] + " " + material, shapes[key], parts[key], material)

func _rails(route, parts: Dictionary, shapes: Dictionary, s: float, span: float, edge: float, material: String) -> void:
	var subdivisions := ceili(span / 5.0)
	var edge_extra: float = edge - route.width_at(s)
	for side: float in [-1.0, 1.0]:
		var a: Vector3 = route.road_point(s, side * edge)
		for i in subdivisions:
			var next := s + span * float(i + 1) / subdivisions
			var b: Vector3 = route.road_point(next, side * (route.width_at(next) + edge_extra))
			_beam(parts, shapes, material, a + Vector3.UP * 0.83, b + Vector3.UP * 0.83, 0.14)
			_place(parts, shapes, material, _cube, a + Vector3.UP * 0.43, Vector3(0.15, 0.88, 0.16))
			a = b

func _pier(route, parts: Dictionary, shapes: Dictionary, s: float, x: float, size: float, material: String) -> void:
	var top: Vector3 = route.road_point(s, x) - Vector3.UP * 0.055
	var outer := signf(x) * 15.0
	var bottom: float = minf(top.y - deck_drop(s) - 0.65, route.scenery_height(s, outer) - 0.7)
	_place(parts, shapes, material, _cube, Vector3(top.x, (top.y + bottom) * 0.5, top.z), Vector3(size, top.y - bottom, size))

## Candelabra cactus on the dry shore of the salar lakes.
func _cactus(route, parts: Dictionary, shapes: Dictionary, s: float, x: float, index: int) -> void:
	var at: Vector3 = route.land_point(s, x)
	at.y = route.scenery_height(s, x)
	var height := 1.6 + float(posmod(index * 7, 4)) * 0.35
	_place(parts, shapes, "cactus", _spire, at + Vector3.UP * height * 0.5, Vector3(0.45, height, 0.45))
	_place(parts, shapes, "cactus", _spire, at + Vector3.UP * (height * 0.6) + Vector3(0.45, 0.0, 0.0), Vector3(0.22, 0.7, 0.22))
	_place(parts, shapes, "cactus", _spire, at + Vector3.UP * (height * 0.7) - Vector3(0.45, 0.0, 0.0), Vector3(0.22, 0.6, 0.22))

## Stone retaining wall of a terrace on the valley slope.
func _terrace(route, parts: Dictionary, shapes: Dictionary, s: float, x: float, spacing: float) -> void:
	var at: Vector3 = route.land_point(s, x)
	at.y = route.scenery_height(s, x)
	_place(parts, shapes, "terrace", _cube, at + Vector3.UP * 0.45, Vector3(0.8, 0.9, spacing + 0.2), Basis.looking_at(route.road_forward(s)))

## Totora reeds on the lake shore.
func _reeds(route, parts: Dictionary, shapes: Dictionary, s: float, index: int) -> void:
	for k in 2:
		var x := 7.5 + float(posmod(index * (5 + k) + k * 3, 9))
		var at: Vector3 = route.land_point(s, x)
		at.y = route.scenery_height(s, x)
		var height := 0.7 + float(posmod(index * 7 + k, 6)) * 0.12
		_place(parts, shapes, "totora", _spire, at + Vector3.UP * height * 0.5, Vector3(0.22, height, 0.22))

## Adobe posts of the altiplano corrals.
func _adobe(route, parts: Dictionary, shapes: Dictionary, s: float, x: float) -> void:
	var at: Vector3 = route.land_point(s, x)
	at.y = route.scenery_height(s, x)
	_place(parts, shapes, "adobe", _cube, at + Vector3.UP * 0.9, Vector3(0.45, 1.8, 0.45), Basis.looking_at(route.road_forward(s)))

## Flamingos feeding at the shore.
func _flamingo(route, parts: Dictionary, shapes: Dictionary, s: float, x: float) -> void:
	var at: Vector3 = route.land_point(s, x)
	at.y = route.scenery_height(s, x)
	_place(parts, shapes, "flamingo", _spire, at + Vector3.UP * 0.35, Vector3(0.09, 0.7, 0.09))
	_place(parts, shapes, "flamingo", _rock, at + Vector3.UP * 0.85, Vector3(0.38, 0.28, 0.6))
	_place(parts, shapes, "flamingo", _spire, at + Vector3.UP * 1.2, Vector3(0.1, 0.6, 0.1))

func _fence(route, parts: Dictionary, shapes: Dictionary, s: float, x: float, spacing: float, material := "wood") -> void:
	var a: Vector3 = route.land_point(s, x)
	a.y = route.scenery_height(s, x)
	var b: Vector3 = route.land_point(s + spacing, x)
	b.y = route.scenery_height(s + spacing, x)
	_place(parts, shapes, material, _cube, a + Vector3.UP * 0.49, Vector3(0.22, 1.13, 0.22))
	for level in [0.41, 0.83]:
		_beam(parts, shapes, material, a + Vector3.UP * level, b + Vector3.UP * level, 0.09)

func _railway(route, parts: Dictionary, shapes: Dictionary, s: float, spacing: float) -> void:
	for side: float in [19.3, 20.7]:
		var a: Vector3 = route.land_point(s, side)
		a.y = route.scenery_height(s, 20.0) + 0.54
		var b: Vector3 = route.land_point(s + spacing, side)
		b.y = route.scenery_height(s + spacing, 20.0) + 0.54
		_beam(parts, shapes, "biome_steel", a, b, 0.12)
	for i in 8:
		var at_s := s + float(i) * spacing / 8.0
		var at: Vector3 = route.land_point(at_s, 20.0)
		at.y = route.scenery_height(at_s, 20.0) + 0.42
		_place(parts, shapes, "wood", _cube, at, Vector3(2.4, 0.16, 0.35), Basis.looking_at(route.road_forward(at_s)))

func _truss(route, parts: Dictionary, shapes: Dictionary, s: float, span: float, edge: float, index: int) -> void:
	_rails(route, parts, shapes, s, span, edge, "biome_truss")
	for side: float in [-1.0, 1.0]:
		var a: Vector3 = route.road_point(s, side * edge)
		var b: Vector3 = route.road_point(s + span, side * edge)
		_beam(parts, shapes, "biome_truss", a + Vector3.UP * 7.0, b + Vector3.UP * 7.0, 0.40)
		_beam(parts, shapes, "biome_truss", a, a + Vector3.UP * 7.0, 0.38)
		_beam(parts, shapes, "biome_truss", a + Vector3.UP * (7.0 if index % 2 == 0 else 0.5),
			b + Vector3.UP * (0.5 if index % 2 == 0 else 7.0), 0.34)
		if index % 2 == 0:
			_pier(route, parts, shapes, s, side * (edge - 1.3), 2.4, "biome_concrete")
	var l: Vector3 = route.road_point(s, -edge)
	var r: Vector3 = route.road_point(s, edge)
	_beam(parts, shapes, "biome_truss", l + Vector3.UP * 7.0, r + Vector3.UP * 7.0, 0.38)

func _beam(parts: Dictionary, shapes: Dictionary, material: String, a: Vector3, b: Vector3, width: float) -> void:
	var vector := b - a
	var axis := vector.normalized()
	var up := Vector3.RIGHT if absf(axis.dot(Vector3.UP)) > 0.95 else Vector3.UP
	_place(parts, shapes, material, _cube, (a + b) * 0.5, Vector3(width, width, vector.length() + 0.02), Basis.looking_at(axis, up))

func _place(parts: Dictionary, shapes: Dictionary, mat: String, shape: Mesh, at: Vector3, size: Vector3, basis := Basis.IDENTITY) -> void:
	var key := mat + ":" + str(shape.get_instance_id())
	if not parts.has(key):
		var transforms: Array[Transform3D] = []
		parts[key] = transforms
		shapes[key] = shape.duplicate()
	parts[key].append(Transform3D(basis.scaled_local(size), at))
