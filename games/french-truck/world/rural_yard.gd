extends Node3D
## A rural yard is the player's one permanent property. Other towns use depots.

const LogisticsParking = preload("res://games/french-truck/world/logistics_parking.gd")
const SURFACE_NOISE = preload("res://games/french-truck/world/cloud_field.tres")
const GROUND_DETAIL = preload("res://games/french-truck/world/ground_detail.gdshader")
const SceneryBatch = preload("res://games/french-truck/world/scenery_batch.gd")
const CORRIDOR_TERRAIN = preload("res://games/french-truck/world/corridor_terrain.gdshader")
const BRICKWORK = preload("res://games/french-truck/world/brickwork.gdshader")
const HouseModels = preload("res://games/french-truck/houses/house_models.gd")
const PLASTER := ["c89e70", "brick", "dfc9a5"]
const ROOFS := ["984f3f", "5a665f", "a35e51"]

## Distance along the corridor from its start to the gate of the player's lot.
const GATE_S := 62.0
const LAWN := "4f7f3a"

var grouped: Dictionary = {}
var gables: Dictionary = {}
var house_focus := Vector3(16.0, 1.58, 9.0)
var house_eye := Vector3(17.0, 1.72, -9.8)
var parking: LogisticsParking
var _plain := SceneryBatch.new()
var lot_level := 1
var house_door := Vector3.ZERO
## Planta de la casa (x, z del patio) para que el jugador a pie no la atraviese.
var house_rect := Rect2()
var booth_eye := Vector3.ZERO
var booth_focus := Vector3.ZERO
var bays_eye := Vector3.ZERO
var bays_focus := Vector3.ZERO
var gate_eye := Vector3.ZERO
var gate_focus := Vector3.ZERO
var overview_eye := Vector3.ZERO
var overview_focus := Vector3.ZERO
var _relief_noise: FastNoiseLite

## `embedded` builds the base inside a corridor: the road and terrain already exist there.
func build(town: String, slots: int, owned: Dictionary, improvements: int, home: bool,
		roadside := false, style := 0, modular_style := -1, terrain_height := Callable(), embedded := false) -> void:
	name = "CasaRural" if home else "DepositoDeCarga"
	if home and not roadside:
		_build_base(town, slots, owned, improvements, style, modular_style, terrain_height, embedded)
		_batch()
		_batch_primitives(gables, true)
		return
	var grass := "yard_grass"
	if not roadside:
		_box(Vector3(0, -0.24, 5), Vector3(495, 0.44, 495), grass)
		_landscape(town, home, slots)
		_box(Vector3(2, 0.011, 22), Vector3(6.0, 0.034, 138), "yard_gravel")
		_box(Vector3(14, -0.008, -1.4), Vector3(28, 0.055, 2.7), "baa27c")
	var modular := home and _place_modular_house(modular_style, improvements + 1, roadside, terrain_height)
	if home:
		if not modular:
			_house(Vector3(13.0, 0.0, 4.9), style, improvements)
	else:
		_box(Vector3(9, 0.014, 6), Vector3(31, 0.06, 30), "91886f")
		_house(Vector3(14, 0, 10), 2, 1)
		for row in 4:
			_box(Vector3(7.0 + row * 1.17, 0.54, 6.5), Vector3(0.92, 1.08, 0.9), "a58153")
	if roadside and not modular:
		_box(Vector3(12.5, -0.16, 4.0), Vector3(10.5, 0.37, 14.0), "9d8d66")
		for i in 6:
			_box(Vector3(8.4 + i * 1.66, 0.43, -3.8), Vector3(0.11, 0.9, 0.12), "745648")
		_box(Vector3(12.55, 0.56, -3.8), Vector3(8.5, 0.09, 0.10), "745648")
	elif not roadside and not town.is_empty():
		for i in range(-10, 12):
			_box(Vector3(i * 2.3, 0.57, 32.0), Vector3(0.13, 1.14, 0.14), "71523c")
		for y in [0.43, 0.91]:
			_box(Vector3(1.15, y, 32.0), Vector3(48.3, 0.10, 0.10), "71523c")
		_sign(town, Vector3(6.8, 2.38, -1.0))
	_batch()
	_batch_primitives(gables, true)


# --- the player's base -----------------------------------------------------------------

func _build_base(town: String, slots: int, owned: Dictionary, improvements: int, style: int,
		modular_style: int, terrain_height: Callable, embedded: bool) -> void:
	lot_level = LogisticsParking.level_for_slots(slots)
	if not embedded:
		_box(Vector3(0, -0.24, 0), Vector3(495, 0.44, 495), "yard_grass")
		_landscape(town, true, slots)
		_road()
	parking = LogisticsParking.new()
	add_child(parking)
	parking.build(slots, owned)
	if not _place_base_house(modular_style, improvements + 1, terrain_height):
		_legacy_base_house(style, improvements)
	_garden()
	_village_edge(terrain_height)
	_sign("Base · " + town, Vector3(9.2, 2.38, 16.0), 0.0)
	_camera_marks()

func _road() -> void:
	_box(Vector3(0, 0.0, 0), Vector3(12.6, 0.04, 500), "6e6a5a")
	_box(Vector3(0, 0.012, 0), Vector3(10.4, 0.04, 500), "4b4e50")
	for side: float in [-1.0, 1.0]:
		_box(Vector3(side * 4.9, 0.034, 0), Vector3(0.16, 0.02, 500), "e8e6da")
	for i in range(-20, 21):
		_box(Vector3(0, 0.034, i * 12.0), Vector3(0.18, 0.02, 4.0), "e5c24a")

func _place_base_house(style: int, level: int, terrain_height: Callable) -> bool:
	var resource := HouseModels.scene(style, level)
	if resource == null:
		return false
	var model := resource.instantiate() as Node3D
	model.name = "CasaJugador"
	add_child(model)
	var bounds := model.transform * HouseModels.bounds(model)
	if not bounds.has_volume():
		model.queue_free()
		return false
	var viewing := maxf(15.0, bounds.size.x * 0.62 + bounds.size.y * 0.42)
	var door_z := -LogisticsParking.HALF_DEPTH - 3.0 - viewing
	var center_x := maxf(LogisticsParking.PEDESTRIAN_X + 1.5, 10.0 + bounds.size.x * 0.5)
	model.position = Vector3(center_x - bounds.get_center().x, 0.0, door_z - bounds.end.z)
	var plot := bounds.get_center() + model.position
	var highest := -0.02
	var lowest := -0.20
	if terrain_height.is_valid():
		highest = -INF
		lowest = INF
		for x in range(-2, 3):
			for z in range(-2, 3):
				var corner := Vector3(plot.x + x * bounds.size.x * 0.25, 0, plot.z + z * bounds.size.z * 0.25)
				var ground: float = terrain_height.call(to_global(corner)) - to_global(corner).y
				highest = maxf(highest, ground)
				lowest = minf(lowest, ground)
	model.position.y = highest + 0.02
	var bottom := lowest - 0.13
	_box(Vector3(plot.x, (bottom + highest) * 0.5, plot.z),
		Vector3(bounds.size.x + 0.30, highest - bottom, bounds.size.z + 0.30), "8e8470")
	house_door = Vector3(center_x, 0.0, door_z)
	house_rect = Rect2(bounds.position.x + model.position.x, bounds.position.z + model.position.z, bounds.size.x, bounds.size.z)
	house_focus = Vector3(center_x, maxf(2.1, bounds.size.y * 0.30), door_z - bounds.size.z * 0.5)
	house_eye = Vector3(LogisticsParking.PEDESTRIAN_X, 1.72, door_z + viewing)
	return true

func _legacy_base_house(style: int, level: int) -> void:
	var door_z := -LogisticsParking.HALF_DEPTH - 3.0 - 15.0
	var center := Vector3(maxf(LogisticsParking.PEDESTRIAN_X + 1.5, 16.0), 0.0, door_z - 3.35)
	add_town_house(center, style, level, PI)
	house_door = Vector3(center.x, 0.0, door_z)
	house_rect = Rect2(center.x - 5.0, center.z - 3.5, 10.0, 7.0)
	house_focus = Vector3(center.x, 2.0, door_z - 3.0)
	house_eye = Vector3(LogisticsParking.PEDESTRIAN_X, 1.72, door_z + 15.0)

## Paved path from the pedestrian gate to the door, lawns, hedges, flower beds and trees.
func _garden() -> void:
	var gate_x := LogisticsParking.PEDESTRIAN_X
	var south := -LogisticsParking.HALF_DEPTH - 0.4
	var door := house_door
	var path_color := "9a9686"
	_box(Vector3(gate_x, 0.012, (south + door.z + 1.0) * 0.5), Vector3(2.2, 0.036, south - door.z - 1.0), path_color)
	if absf(door.x - gate_x) > 0.2:
		_box(Vector3((gate_x + door.x) * 0.5, 0.013, door.z + 1.9), Vector3(absf(door.x - gate_x) + 2.2, 0.036, 2.2), path_color)
	_box(Vector3(door.x, 0.014, door.z + 1.3), Vector3(4.0, 0.04, 2.6), path_color)
	var lawn_span := Vector2(maxf(8.0, door.x - 11.0), door.x + 12.0)
	_box(Vector3((lawn_span.x + lawn_span.y) * 0.5, 0.004, (south + door.z) * 0.5 + 0.4),
		Vector3(lawn_span.y - lawn_span.x, 0.03, south - door.z - 0.2), LAWN)
	var bushes: Array[Transform3D] = []
	var trunks: Array[Transform3D] = []
	var crowns: Array[Transform3D] = []
	var flowers_red: Array[Transform3D] = []
	var flowers_gold: Array[Transform3D] = []
	var rand := RandomNumberGenerator.new()
	rand.seed = int(door.x * 31.0) + 77
	for i in 7:
		var x := door.x + (float(i) - 3.0) * 1.9
		if absf(x - door.x) < 1.6:
			continue
		var scale := rand.randf_range(0.8, 1.2)
		bushes.append(Transform3D(Basis.from_scale(Vector3(scale, scale * 0.82, scale)), Vector3(x, 0.45, door.z + 0.95)))
		for flower in 3:
			var p := Vector3(x + rand.randf_range(-0.7, 0.7), 0.13, door.z + 1.7 + rand.randf_range(-0.2, 0.3))
			(flowers_red if (i + flower) % 2 == 0 else flowers_gold).append(
				Transform3D(Basis.from_scale(Vector3.ONE * 0.2), p))
	for tree_x: float in [door.x - 12.0, door.x + 12.5, door.x + 8.0]:
		var tz := door.z + rand.randf_range(0.5, 4.5)
		var tall := rand.randf_range(4.2, 6.2)
		trunks.append(Transform3D(Basis.from_scale(Vector3(0.34, tall * 0.6, 0.34)), Vector3(tree_x, tall * 0.3, tz)))
		crowns.append(Transform3D(Basis.from_scale(Vector3(tall * 0.62, tall * 0.55, tall * 0.62)),
			Vector3(tree_x, tall * 0.68, tz)))
	_batch_landscape(SphereMesh.new(), bushes, Color("4a7e3d"), true)
	_batch_landscape(BoxMesh.new(), trunks, Color("5f4735"), true)
	var leaves := SphereMesh.new()
	leaves.radial_segments = 8
	leaves.rings = 5
	_batch_landscape(leaves, crowns, Color("4c8a3e"), true)
	_batch_landscape(SphereMesh.new(), flowers_red, Color("d84d63"), false)
	_batch_landscape(SphereMesh.new(), flowers_gold, Color("f0c030"), false)
	# Mailbox and low garden fence in front of the house.
	_box(Vector3(gate_x + 2.4, 0.55, south - 0.2), Vector3(0.08, 1.1, 0.08), "5d4a3b")
	_box(Vector3(gate_x + 2.4, 1.18, south - 0.2), Vector3(0.34, 0.22, 0.5), "b23a2e")

## Entorno de pueblo: ripio alrededor del patio, muro de adobe frente a la casa, vecinos,
## postes con cable al otro lado de la carretera y una hilera de árboles. Nada entra en
## la franja de 12 m libre a cada lado de la carretera (|x| < 17.2 m) ni en el lote.
func _village_edge(terrain_height: Callable) -> void:
	var lot_right := LogisticsParking.x_end(lot_level)
	var pad_z := LogisticsParking.HALF_DEPTH + 8.0
	_box(Vector3((6.0 + lot_right + 8.0) * 0.5, 0.006, 0.0), Vector3(lot_right + 2.0, 0.02, pad_z * 2.0), "yard_gravel")
	_adobe_wall(terrain_height)
	for z: float in [-30.0, -12.0, 8.0, 26.0]:
		_neighbour(Vector3(-23.0, 0.0, z), -PI * 0.5, terrain_height)
	for x: float in [34.0, 56.0]:
		_neighbour(Vector3(x, 0.0, -66.0), PI, terrain_height)
	_poles_and_wires(terrain_height)
	_tree_row(terrain_height)

## Altura del terreno en coordenadas del patio: el de la carretera si existe, si no el relieve propio.
func _ground(local: Vector3, terrain_height: Callable) -> float:
	if terrain_height.is_valid():
		return terrain_height.call(to_global(local)) - global_position.y
	if _relief_noise != null:
		return _relief_height(_relief_noise, local.x, local.z)
	return 0.0

## Muro bajo de adobe entre la casa y el lote, con hueco para el camino del portón.
func _adobe_wall(terrain_height: Callable) -> void:
	var gate_x := LogisticsParking.PEDESTRIAN_X
	var z := house_door.z + 5.6
	var x := house_door.x - 12.0
	while x < house_door.x + 12.0:
		var center := x + 1.0
		if absf(center - gate_x) > 1.6:
			var at := Vector3(center, 0.0, z)
			at.y = _ground(at, terrain_height)
			_box(at + Vector3.UP * 0.45, Vector3(2.0, 0.9, 0.4), "b99568")
			_box(at + Vector3.UP * 0.92, Vector3(2.1, 0.08, 0.46), "d2b88e")
		x += 2.0

func _neighbour(at: Vector3, yaw: float, terrain_height: Callable) -> void:
	var style := posmod(int(at.z * 7.0) + int(at.x), 3)
	var level := 0 if posmod(int(at.z), 2) == 0 else 1
	# El zócalo de la casa baja bajo el suelo: sin hueco visible entre casa y terreno.
	at.y = _ground(at, terrain_height) - 0.12
	add_town_house(at, style, level, yaw)

## Postes de madera al otro lado de la carretera con dos cables tensados entre ellos.
func _poles_and_wires(terrain_height: Callable) -> void:
	var x := -18.0
	var tops: Array[Vector3] = []
	for z: float in [-36.0, -12.0, 12.0, 36.0]:
		var base := _ground(Vector3(x, 0.0, z), terrain_height)
		_box(Vector3(x, base + 4.2, z), Vector3(0.24, 8.4, 0.24), "6b4a33")
		_box(Vector3(x, base + 7.9, z), Vector3(1.5, 0.14, 0.14), "5a402c")
		tops.append(Vector3(x, base + 7.6, z))
	for i in tops.size() - 1:
		var a := tops[i]
		var b := tops[i + 1]
		_box((a + b) * 0.5, Vector3(0.05, 0.05, (b - a).length()), "26292b")

## Hilera de árboles altos y estrechos (eucaliptos) detrás de los vecinos.
func _tree_row(terrain_height: Callable) -> void:
	var rand := RandomNumberGenerator.new()
	rand.seed = 9001
	var trunks: Array[Transform3D] = []
	var crowns: Array[Transform3D] = []
	var z := -72.0
	while z < 64.0:
		var tall := rand.randf_range(7.5, 10.5)
		var base := Vector3(-31.0 + rand.randf_range(-0.6, 0.6), 0.0, z)
		base.y = _ground(base, terrain_height)
		trunks.append(Transform3D(Basis.from_scale(Vector3(0.28, tall * 0.5, 0.28)), base + Vector3.UP * tall * 0.25))
		crowns.append(Transform3D(Basis.from_scale(Vector3(tall * 0.28, tall * 0.42, tall * 0.28)), base + Vector3.UP * tall * 0.78))
		z += rand.randf_range(7.0, 9.0)
	_batch_landscape(BoxMesh.new(), trunks, Color("6d5a44"), false)
	var crown := SphereMesh.new()
	crown.radial_segments = 7
	crown.rings = 4
	_batch_landscape(crown, crowns, Color("6f8f5a"), true)

func _camera_marks() -> void:
	var booth := LogisticsParking.BOOTH
	booth_focus = Vector3(booth.x + 1.2, 1.7, booth.z)
	booth_eye = Vector3(booth.x + 13.0, 1.72, 0.2)
	bays_focus = Vector3(LogisticsParking.FENCE_X + 13.5, 1.9, -13.5)
	bays_eye = Vector3(LogisticsParking.FENCE_X + 20.0, 1.72, 2.5)
	var lot_right := LogisticsParking.x_end(lot_level)
	overview_eye = Vector3(-4.0, 17.0 + lot_right * 0.28, 44.0 + lot_right * 0.25)
	overview_focus = Vector3(LogisticsParking.FENCE_X + (lot_right - LogisticsParking.FENCE_X) * 0.45, 0.0, -2.0)
	gate_eye = Vector3(3.5, 1.72, 17.0)
	gate_focus = Vector3(LogisticsParking.FENCE_X, 2.4, 0.0)

## Constrains a driven point to the apron, the gate and the lot (yard coordinates).
func constrain(local_point: Vector3, margin := 0.0) -> Vector3:
	return LogisticsParking.constrain(local_point, lot_level, margin)

func lot_contains(local_point: Vector3) -> bool:
	return LogisticsParking.contains(local_point, lot_level)

func _place_modular_house(style: int, level: int, roadside: bool, terrain_height: Callable) -> bool:
	var resource := HouseModels.scene(style, level)
	if resource == null:
		return false
	var model := resource.instantiate() as Node3D
	model.name = "CasaJugador"
	add_child(model)
	model.rotation.y = -PI * 0.5 if roadside else PI
	for node in model.find_children("*", "GeometryInstance3D", true, false):
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bounds := model.transform * HouseModels.bounds(model)
	if not bounds.has_volume():
		model.queue_free()
		return false
	var setback := 8.0 - bounds.position.x
	var longitudinal := -bounds.get_center().z if roadside else 3.0 - bounds.position.z
	model.position = Vector3(setback, 0, longitudinal)
	var plot := bounds.get_center() + model.position
	var highest := -0.02
	var lowest := -0.20
	if terrain_height.is_valid():
		highest = -INF
		lowest = INF
		for x in range(-2, 3):
			for z in range(-2, 3):
				var corner := Vector3(plot.x + x * bounds.size.x * 0.25, 0, plot.z + z * bounds.size.z * 0.25)
				var ground: float = terrain_height.call(to_global(corner)) - global_position.y
				highest = maxf(highest, ground)
				lowest = minf(lowest, ground)
	# The authored lot and its entrances use local Y=0; tree roots can extend below it.
	model.position.y = highest + 0.02
	var bottom := lowest - 0.13
	_box(Vector3(plot.x, (bottom + highest) * 0.5, plot.z),
		Vector3(bounds.size.x + 0.30, highest - bottom, bounds.size.z + 0.30), "8e8470")
	if not roadside:
		house_focus = Vector3(plot.x - 8.0, maxf(2.1, bounds.size.y * 0.30), plot.z)
		house_eye = Vector3(plot.x - 8.0, 1.72, 3.0 - maxf(20.0, bounds.size.x * 0.70 + bounds.size.y * 0.50))
	return true

func add_town_house(center: Vector3, style: int, level: int, yaw: float) -> void:
	var starts := {}
	for key: String in grouped:
		starts[key] = grouped[key].size()
	var roofs := {}
	for key: String in gables:
		roofs[key] = gables[key].size()
	_house(center, style, level)
	var rotation_basis := Basis(Vector3.UP, yaw)
	for pair: Array in [[grouped, starts], [gables, roofs]]:
		var groups: Dictionary = pair[0]
		var indices: Dictionary = pair[1]
		for key: String in groups:
			for i in range(int(indices.get(key, 0)), groups[key].size()):
				var part: Transform3D = groups[key][i]
				groups[key][i] = Transform3D(rotation_basis * part.basis, center + rotation_basis * (part.origin - center))

func add_lot(center: Vector3, size: Vector3, yaw: float) -> void:
	var key := "a69676"
	if not grouped.has(key):
		grouped[key] = []
	grouped[key].append(Transform3D(Basis(Vector3.UP, yaw).scaled_local(size), center - Vector3.UP * 0.13))

func finish_town() -> void:
	_batch()
	_batch_primitives(gables, true)

func _house(center: Vector3, style: int, level: int) -> void:
	var paint: String = PLASTER[style]
	var roof: String = ROOFS[style]
	var width: float = [6.8, 7.3, 8.1][style]
	var depth: float = [6.0, 6.6, 6.7][style]
	var height := 2.95 + float(level >= 3) * 0.25
	var front := -depth * 0.5
	var eave := 0.56
	var rise: float = [1.28, 0.95, 1.12][style]
	_box(center + Vector3(0, 0.17, 0), Vector3(width + 0.15, 0.34, depth + 0.16), "8e8470")
	_box(center + Vector3(0, (height + 0.23) * 0.5, 0), Vector3(width, height - 0.23, depth), paint)
	if not gables.has(paint):
		gables[paint] = []
	gables[paint].append(Transform3D(Basis.from_scale(Vector3(width, rise, depth)), center + Vector3(0, height + rise * 0.5, 0)))
	var roof_pitch := atan2(rise, width * 0.5)
	for side: float in [-1.0, 1.0]:
		var roof_edge := width * 0.5 + eave
		var roof_center := roof_edge * 0.5
		var y := height + rise - tan(roof_pitch) * roof_center
		_box(center + Vector3(side * roof_center, y + 0.07, 0), Vector3(roof_edge / cos(roof_pitch) + 0.075, 0.16, depth + 0.95),
			roof, -side * roof_pitch)
		_box(center + Vector3(side * roof_edge, height - 0.09, 0), Vector3(0.15, 0.14, depth + 0.97), "785e49")
		var ribs := 9 if style == 1 else 10
		var ridge_tone := "6f7a72" if style == 1 else ("a85946" if style == 0 else "ad6a59")
		for i in ribs:
			var z := (float(i) - float(ribs - 1) * 0.5) * (depth + 0.63) / ribs
			_box(center + Vector3(side * roof_center, y + 0.161, z), Vector3(roof_edge / cos(roof_pitch), 0.065, 0.075),
				ridge_tone, -side * roof_pitch)
	_box(center + Vector3(0, height + rise + 0.165, 0), Vector3(0.22, 0.13, depth + 1.05), roof)
	for x in [-width * 0.30, width * 0.30]:
		_window(center + Vector3(x, 1.74, front), style)
		_window(center + Vector3(x, 1.76, -front), style, true)
	_box(center + Vector3(0, 1.24, front - 0.045), Vector3(1.26, 2.23, 0.13), "584c3d")
	_box(center + Vector3(0, 1.23, front - 0.122), Vector3(1.03, 2.02, 0.065), "805d41")
	_box(center + Vector3(0.35, 1.13, front - 0.169), Vector3(0.10, 0.052, 0.061), "d1b17d")
	_box(center + Vector3(0, 0.092, front - 0.36), Vector3(1.62, 0.18, 0.69), "a39b87")
	_box(center + Vector3(0, 0.168, front - 0.19), Vector3(1.43, 0.28, 0.29), "aaa28b")
	if level >= 1 or style == 2:
		_box(center + Vector3(0, 0.08, front - 0.91), Vector3(width + 0.4, 0.16, 2.29), "aaa28a")
		_box(center + Vector3(0, 2.80, front - 0.88), Vector3(width + 0.52, 0.17, 2.32), roof)
		for x in [-width * 0.45, width * 0.45]:
			_box(center + Vector3(x, 1.43, front - 1.90), Vector3(0.18, 2.58, 0.19), "765841")
			_box(center + Vector3(x, 0.28, front - 1.90), Vector3(0.28, 0.29, 0.28), "8e8470")
	if level >= 2 or style == 0:
		_box(center + Vector3(-width * 0.27, height + 0.89, 1.05), Vector3(0.62, 1.18, 0.59), "91725d")
		_box(center + Vector3(-width * 0.27, height + 1.49, 1.05), Vector3(0.74, 0.12, 0.70), "725648")

func _window(at: Vector3, style: int, rear := false) -> void:
	var facing := 1.0 if rear else -1.0
	_box(at + Vector3(0, 0, facing * 0.006), Vector3(1.21, 1.03, 0.103), "5e4c39")
	_box(at + Vector3(0, 0, facing * 0.066), Vector3(0.98, 0.79, 0.03), "344952")
	_box(at + Vector3(0, 0, facing * 0.09), Vector3(0.062, 0.81, 0.022), "9e7955")
	_box(at + Vector3(0, -0.39, facing * 0.139), Vector3(1.35, 0.10, 0.26), "ae9878")
	if style == 0:
		for side: float in [-1.0, 1.0]:
			_box(at + Vector3(side * 0.77, 0.02, facing * 0.073), Vector3(0.32, 0.91, 0.08), "63776a")

func _box(point: Vector3, dimensions: Vector3, color: String, roof_pitch := 0.0) -> void:
	if not grouped.has(color):
		grouped[color] = []
	var basis := Basis(Vector3.BACK, roof_pitch).scaled_local(dimensions)
	grouped[color].append(Transform3D(basis, point))

func _batch() -> void:
	_batch_primitives(grouped, false)

func _batch_primitives(parts: Dictionary, triangular: bool) -> void:
	for color: String in parts:
		var geom: PrimitiveMesh = PrismMesh.new() if triangular else BoxMesh.new()
		if color == "brick":
			var brick := ShaderMaterial.new()
			brick.shader = BRICKWORK
			geom.material = brick
		elif color in ["yard_grass", "yard_gravel"]:
			var terrain := ShaderMaterial.new()
			terrain.shader = GROUND_DETAIL
			terrain.set_shader_parameter("ground_color", Color("5a7447") if color == "yard_grass" else Color("8d7e64"))
			terrain.set_shader_parameter("surface_pattern", SURFACE_NOISE)
			terrain.set_shader_parameter("detail_strength", 0.42)
			geom.material = terrain
		else:
			# Plain colours share one vertex-coloured material: one draw call for the whole house and garden.
			for part: Transform3D in parts[color]:
				_plain.add("gable" if triangular else "box", part, Color(color).srgb_to_linear())
			continue
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = geom
		multi.instance_count = parts[color].size()
		for i in multi.instance_count:
			multi.set_instance_transform(i, parts[color][i])
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multi
		add_child(instance)
	_plain.emit(self, "Casa", true, 190.0)
	parts.clear()

func _landscape(town: String, home: bool, slots: int) -> void:
	var rand := RandomNumberGenerator.new()
	rand.seed = town.hash() + 12279
	var trunks: Array[Transform3D] = []
	var crowns: Array[Transform3D] = []
	var lot_width := LogisticsParking.lot_width(LogisticsParking.level_for_slots(slots))
	var parking_plot := Rect2(2.0, -34.0, lot_width + 26.0, 68.0)
	var house_plot := Rect2(4.0, -112.0, 74.0, 80.0)
	_relief(town)
	for i in 76:
		var angle := rand.randf_range(0.0, TAU)
		var distance := rand.randf_range(35.0, 110.0)
		var position := Vector3(cos(angle) * distance, 0, sin(angle) * distance)
		var height := rand.randf_range(3.5, 7.8)
		if home:
			var horizontal := Vector2(position.x, position.z)
			if parking_plot.has_point(horizontal) or house_plot.has_point(horizontal):
				continue
		trunks.append(Transform3D(Basis.from_scale(Vector3(height * 0.07, height * 0.63, height * 0.07)),
			position + Vector3.UP * height * 0.315))
		crowns.append(Transform3D(Basis.from_scale(Vector3(height * 0.67, height * 0.65, height * 0.63)),
			position + Vector3.UP * height * 0.72))
	var leaves := SphereMesh.new()
	leaves.radial_segments = 7
	leaves.rings = 4
	_batch_landscape(BoxMesh.new(), trunks, Color("5f4735"), true)
	_batch_landscape(leaves, crowns, Color("4c723e"), true)

## Relieve suave alrededor del patio con ruido multi-octava y el mismo shader que el corredor.
## Plano cerca del lote y de la carretera; las lomas crecen con la distancia, sin cúpulas.
func _relief(town: String) -> void:
	var broad := FastNoiseLite.new()
	broad.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	broad.seed = town.hash() + 4093
	broad.frequency = 0.0042
	broad.fractal_type = FastNoiseLite.FRACTAL_FBM
	broad.fractal_octaves = 4
	_relief_noise = broad
	var rings := 12
	var sectors := 72
	var inner := 130.0
	var outer := 560.0
	var green := Color(LAWN)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var indices := PackedInt32Array()
	for ring in rings + 1:
		var t := float(ring) / float(rings)
		var radius := inner * pow(outer / inner, t)
		for sector in sectors:
			var angle := TAU * float(sector) / float(sectors)
			var x := cos(angle) * radius
			var z := sin(angle) * radius
			verts.append(Vector3(x, _relief_height(broad, x, z), z))
			normals.append(Vector3.UP)
			colors.append(green.lerp(Color("8a9a5c"), clampf(t * 1.2, 0.0, 0.7)))
			uv.append(Vector2(radius, z))
			uv2.append(Vector2(verts[-1].y, 0.0))
	for ring in rings:
		for sector in sectors:
			var next := (sector + 1) % sectors
			var a := ring * sectors + sector
			var b := ring * sectors + next
			var c := (ring + 1) * sectors + sector
			var d := (ring + 1) * sectors + next
			indices.append_array(PackedInt32Array([a, c, b, b, c, d]))
	for i in range(0, indices.size(), 3):
		var face := (verts[indices[i + 1]] - verts[indices[i]]).cross(verts[indices[i + 2]] - verts[indices[i]]).normalized()
		for k in 3:
			normals[indices[i + k]] += face
	for i in normals.size():
		normals[i] = normals[i].normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var ground := ShaderMaterial.new()
	ground.shader = CORRIDOR_TERRAIN
	ground.set_shader_parameter("surface_pattern", SURFACE_NOISE)
	var instance := MeshInstance3D.new()
	instance.name = "Relieve"
	instance.mesh = mesh
	instance.material_override = ground
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)

func _relief_height(noise: FastNoiseLite, x: float, z: float) -> float:
	var radius := Vector2(x, z).length()
	var rise := smoothstep(135.0, 420.0, radius)
	var away_from_road := smoothstep(26.0, 150.0, absf(x))
	var shape := noise.get_noise_2d(x, z) * 0.5 + 0.5
	return -0.45 + rise * maxf(away_from_road, 0.35 * rise) * (6.0 + shape * shape * 70.0)

func _batch_landscape(geom: PrimitiveMesh, transforms: Array[Transform3D], tone: Color, varied: bool) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tone
	mat.vertex_color_use_as_albedo = varied
	mat.roughness = 0.94
	geom.material = mat
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = varied
	multi.mesh = geom
	multi.instance_count = transforms.size()
	for i in transforms.size():
		multi.set_instance_transform(i, transforms[i])
		if varied:
			multi.set_instance_color(i, Color.WHITE.darkened(float(i % 7) * 0.046))
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multi
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)

func _sign(town: String, point: Vector3, yaw := PI) -> void:
	var board := point - Vector3.UP * 0.55
	_box(board, Vector3(3.4, 0.55, 0.14), "335e56")
	for x in [-1.32, 1.32]:
		_box(Vector3(point.x + x, board.y * 0.5, point.z), Vector3(0.12, board.y, 0.13), "745648")
	var label := Label3D.new()
	label.text = town.to_upper()
	label.font_size = 50
	label.pixel_size = 0.007
	label.rotation.y = yaw
	label.double_sided = false
	label.position = board + Vector3.BACK * 0.083 * cos(yaw)
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.visibility_range_end = 120.0
	label.outline_size = 10
	add_child(label)
