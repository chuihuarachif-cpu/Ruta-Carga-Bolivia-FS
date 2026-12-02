extends Node3D
## Player's truck lot: open-air asphalt yard behind a perimeter fence, joined to the road by a gate.
## Everything is described in "yard coordinates": +x leaves the road, +z runs back toward the start
## of the corridor and the road itself lies along x = 0. The five levels widen the lot and add
## equipment (lamps and wheel stops, a canopy, a fuel point and a workshop).

const SceneryBatch = preload("res://games/french-truck/world/scenery_batch.gd")
const ParkedTrucks = preload("res://games/french-truck/world/parked_trucks.gd")
const GROUND_DETAIL = preload("res://games/french-truck/world/ground_detail.gdshader")
const SURFACE_NOISE = preload("res://games/french-truck/world/cloud_field.tres")

const CAPACITIES := [2, 9, 16, 24, 31]
const COLUMNS := [3, 6, 9, 13, 17]
const FENCE_X := 14.0
const ENTRY_STRIP := 6.0
const TURN_STRIP := 6.0
const BAY_WIDTH := 4.3
const BAY_DEPTH := 20.0
const AISLE_HALF := 7.0
const HALF_DEPTH := AISLE_HALF + BAY_DEPTH + 1.0
const GATE_HALF := 5.5
const SURFACE := 0.02
const PEDESTRIAN_X := FENCE_X + 3.0
const BOOTH := Vector3(FENCE_X + 3.6, 0.0, 12.2)
const TRUCK_ORIGIN_Z := -(AISLE_HALF + BAY_DEPTH * 0.5) - 3.5
const STEEL := Color("3d484d")
const RAIL := Color("77848a")
const CONCRETE := Color("9d9a8e")
const KERB := Color("8f8d82")
const PAINT := Color("ebe8dc")
const RENTAL_PAINT := Color("5fb4d8")
const WARNING := Color("e8c14d")
const OWNED_TRUCK := Color("eeb65f")
const OWNED_TRAILER := Color("7ebccc")
const GLASS := Color("789ea1")

static var materials: Dictionary = {}

var level := 1
var plan: Dictionary = {}
var bays: Array[Dictionary] = []
var booth_point := BOOTH
var _batch := SceneryBatch.new()
var _beacon: MeshInstance3D

static func level_for_slots(slots: int) -> int:
	for i in CAPACITIES.size():
		if slots <= CAPACITIES[i]:
			return i + 1
	return CAPACITIES.size()

static func lot_width(lot_level: int) -> float:
	return ENTRY_STRIP + COLUMNS[lot_level - 1] * BAY_WIDTH + TURN_STRIP

static func x_end(lot_level: int) -> float:
	return FENCE_X + lot_width(lot_level)

## Bay list in the order they are used: rented tractor, rented trailer, owned slots.
static func make_plan(lot_level: int) -> Dictionary:
	var columns: int = COLUMNS[lot_level - 1]
	var list: Array[Dictionary] = []
	var north_z := -(AISLE_HALF + BAY_DEPTH * 0.5)
	# The trailer stands nearer the gate; the tractor's door side (east) stays free for the boarding camera.
	for i in 2:
		var column := 2 if i == 0 else 0
		list.append({"kind": "truck" if i == 0 else "trailer", "row": "N", "rental": true,
			"center": Vector3(_column_x(column), 0.0, north_z), "yaw": PI})
	for column in columns:
		list.append({"kind": "slot", "row": "S", "rental": false,
			"center": Vector3(_column_x(column), 0.0, -north_z), "yaw": 0.0})
	for column in columns:
		if column != 0 and column != 2:
			list.append({"kind": "slot", "row": "N", "rental": false,
				"center": Vector3(_column_x(column), 0.0, north_z), "yaw": PI})
	return {"level": lot_level, "columns": columns, "bays": list, "x_end": x_end(lot_level)}

static func _column_x(column: int) -> float:
	return FENCE_X + ENTRY_STRIP + BAY_WIDTH * (column + 0.5)

## Rig origin for a tractor parked nose first toward the aisle, and the king pin of its trailer.
static func tractor_origin(lot_plan: Dictionary) -> Vector3:
	var bay: Dictionary = lot_plan.bays[0]
	return Vector3(bay.center.x, 0.0, TRUCK_ORIGIN_Z)

static func kingpin(lot_plan: Dictionary, trailer_rear: float) -> Vector3:
	var bay: Dictionary = lot_plan.bays[1]
	return Vector3(bay.center.x, 0.0, minf(-(AISLE_HALF + BAY_DEPTH) + 0.4 + trailer_rear, -AISLE_HALF - 1.2))

## Keeps a point of a vehicle inside the apron, the gate and the lot. Roadway points are untouched.
static func constrain(point: Vector3, lot_level: int, margin := 0.0) -> Vector3:
	if point.x < 6.0:
		return point
	var result := point
	var limit := x_end(lot_level) - 1.3 - margin
	if point.x < FENCE_X + 1.0:
		var reach := lerpf(8.2, GATE_HALF - 1.1, smoothstep(FENCE_X - 4.0, FENCE_X, point.x))
		result.z = clampf(point.z, -reach, reach)
	else:
		result.x = minf(point.x, limit)
		result.z = clampf(point.z, -HALF_DEPTH + 1.3 + margin, HALF_DEPTH - 1.3 - margin)
		if point.x < FENCE_X + 3.0:
			var reach := lerpf(GATE_HALF - 1.1, HALF_DEPTH, smoothstep(FENCE_X + 1.0, FENCE_X + 3.0, point.x))
			result.z = clampf(result.z, -reach, reach)
	return result

## Vallas del estacionamiento como rectángulos delgados (x, z del patio) para el jugador a pie.
## Quedan libres el portón de vehículos y la puerta peatonal hacia la casa.
static func walk_blockers(lot_level: int) -> Array[Rect2]:
	var right := x_end(lot_level)
	var t := 0.18
	var list: Array[Rect2] = []
	list.append(Rect2(FENCE_X, -HALF_DEPTH - t, PEDESTRIAN_X - 1.1 - FENCE_X, t * 2.0))
	list.append(Rect2(PEDESTRIAN_X + 1.1, -HALF_DEPTH - t, right - PEDESTRIAN_X - 1.1, t * 2.0))
	list.append(Rect2(FENCE_X, HALF_DEPTH - t, right - FENCE_X, t * 2.0))
	list.append(Rect2(right - t, -HALF_DEPTH, t * 2.0, HALF_DEPTH * 2.0))
	list.append(Rect2(FENCE_X - t, GATE_HALF + 0.6, t * 2.0, HALF_DEPTH - GATE_HALF - 0.6))
	list.append(Rect2(FENCE_X - t, -HALF_DEPTH, t * 2.0, HALF_DEPTH - GATE_HALF - 0.6))
	return list

static func contains(point: Vector3, lot_level: int) -> bool:
	return point.x >= 6.0 and point.x <= x_end(lot_level) + 1.0 and absf(point.z) <= HALF_DEPTH + 1.0

func build(slots: int, owned: Dictionary, _side := -1, _covered := true) -> void:
	name = "EstacionamientoLogístico"
	level = level_for_slots(slots)
	plan = make_plan(level)
	bays.assign(plan.bays)
	var right := float(plan.x_end)
	_surface(right)
	_kerbs(right)
	_gate(right)
	_fence(right)
	_markings(right)
	_populate(clampi(slots, 2, CAPACITIES[level - 1]), owned)
	_lamps(right)
	_booth()
	_equipment(right)
	_batch.emit(self, "Patio", true, 170.0)

# --- surface ------------------------------------------------------------------

func _surface(right: float) -> void:
	_slab(Vector3((6.0 + right) * 0.5, SURFACE - 0.17, 0.0), Vector3(right - 6.0, 0.34, HALF_DEPTH * 2.0 + 1.0), "asphalt")
	_slab(Vector3((FENCE_X + 8.0) * 0.5 - 1.0, SURFACE - 0.17, 0.0), Vector3(FENCE_X - 4.0, 0.34, 18.0), "asphalt")
	# Concrete pad in front of the dispatch booth and a threshold where the gate meets the apron.
	_box(Vector3(BOOTH.x + 0.4, SURFACE + 0.008, BOOTH.z - 0.5), Vector3(7.0, 0.03, 6.4), CONCRETE, 0.0, true)
	_box(Vector3(FENCE_X, SURFACE + 0.006, 0.0), Vector3(1.2, 0.024, GATE_HALF * 2.0), CONCRETE, 0.0, true)

func _slab(center: Vector3, size: Vector3, key: String) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _material(key)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = center
	instance.name = "Losa"
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)

static func _material(key: String) -> ShaderMaterial:
	if materials.has(key):
		return materials[key]
	var material := ShaderMaterial.new()
	material.shader = GROUND_DETAIL
	material.set_shader_parameter("ground_color", Color("4a4f52"))
	material.set_shader_parameter("surface_pattern", SURFACE_NOISE)
	materials[key] = material
	return material

func _kerbs(right: float) -> void:
	var y := SURFACE + 0.07
	_box(Vector3((FENCE_X + right) * 0.5, y, -HALF_DEPTH + 0.14), Vector3(right - FENCE_X, 0.14, 0.28), KERB, 0.0, true)
	_box(Vector3((FENCE_X + right) * 0.5, y, HALF_DEPTH - 0.14), Vector3(right - FENCE_X, 0.14, 0.28), KERB, 0.0, true)
	_box(Vector3(right - 0.14, y, 0.0), Vector3(0.28, 0.14, HALF_DEPTH * 2.0), KERB, 0.0, true)
	for side: float in [-1.0, 1.0]:
		var length := HALF_DEPTH - GATE_HALF
		_box(Vector3(FENCE_X - 0.14, y, side * (GATE_HALF + length * 0.5)), Vector3(0.28, 0.14, length), KERB, 0.0, true)

# --- boundary ------------------------------------------------------------------

func _fence(right: float) -> void:
	var corners := [Vector2(FENCE_X, -HALF_DEPTH), Vector2(right, -HALF_DEPTH), Vector2(right, HALF_DEPTH),
		Vector2(FENCE_X, HALF_DEPTH)]
	var gap := Vector2(PEDESTRIAN_X - 1.1, PEDESTRIAN_X + 1.1)
	_fence_run(Vector2(FENCE_X, -HALF_DEPTH), Vector2(gap.x, -HALF_DEPTH))
	_fence_run(Vector2(gap.y, -HALF_DEPTH), Vector2(right, -HALF_DEPTH))
	_fence_run(corners[1], corners[2])
	_fence_run(corners[2], corners[3])
	_fence_run(Vector2(FENCE_X, HALF_DEPTH), Vector2(FENCE_X, GATE_HALF + 0.6))
	_fence_run(Vector2(FENCE_X, -GATE_HALF - 0.6), Vector2(FENCE_X, -HALF_DEPTH))

func _fence_run(a: Vector2, b: Vector2) -> void:
	var length := a.distance_to(b)
	if length < 0.5:
		return
	var yaw := atan2(a.y - b.y, b.x - a.x)
	var basis := Basis(Vector3.UP, yaw)
	var middle := (a + b) * 0.5
	for height: float in [0.42, 0.95, 1.48, 2.02]:
		_box(Vector3(middle.x, height, middle.y), Vector3(length, 0.045, 0.045), RAIL, yaw, true)
	var count := maxi(1, ceili(length / 3.0))
	for i in count + 1:
		var point := a.lerp(b, float(i) / count)
		_box(Vector3(point.x, 1.06, point.y), Vector3(0.10, 2.12, 0.10), STEEL, yaw, true)
	# Sparse pickets give the fence its wire-mesh read without a transparent material.
	var pickets := ceili(length / 0.7)
	for i in pickets:
		var point := a.lerp(b, (float(i) + 0.5) / pickets)
		_box(Vector3(point.x, 1.0, point.y), Vector3(0.018, 2.0, 0.018), Color("8d999e"), yaw, true)
	basis = basis.orthonormalized()

func _gate(right: float) -> void:
	for side: float in [-1.0, 1.0]:
		var z := side * (GATE_HALF + 0.35)
		_box(Vector3(FENCE_X, 1.45, z), Vector3(0.62, 2.9, 0.62), Color("8f4a3a"))
		_box(Vector3(FENCE_X, 3.0, z), Vector3(0.78, 0.2, 0.78), STEEL)
		# Sliding leaves are parked open beside each post.
		var leaf_center := side * (GATE_HALF + 2.9)
		_box(Vector3(FENCE_X + 0.55, 1.1, leaf_center), Vector3(0.07, 1.9, 4.2), Color("55636a"), 0.0, true)
		for slat in 5:
			_box(Vector3(FENCE_X + 0.60, 0.4 + slat * 0.36, leaf_center), Vector3(0.05, 0.09, 4.2), WARNING, 0.0, true)
	_box(Vector3(FENCE_X, 3.55, 0.0), Vector3(0.40, 1.00, GATE_HALF * 2.0 + 1.6), Color("2f5b53"))
	_sign("ESTACIONAMIENTO · NIVEL %d" % level, Vector3(FENCE_X - 0.23, 3.55, 0.0), -PI * 0.5, 36)
	_sign("PROPIEDAD PRIVADA", Vector3(FENCE_X + 0.23, 3.55, 0.0), PI * 0.5, 36)
	# Pedestrian gate toward the house.
	for side: float in [-1.0, 1.0]:
		_box(Vector3(PEDESTRIAN_X + side * 1.1, 1.2, -HALF_DEPTH), Vector3(0.28, 2.4, 0.28), Color("8f4a3a"))
	_box(Vector3(PEDESTRIAN_X, 2.45, -HALF_DEPTH), Vector3(2.5, 0.16, 0.22), STEEL)
	_box(Vector3(PEDESTRIAN_X - 0.55, 1.0, -HALF_DEPTH - 0.06), Vector3(0.9, 1.7, 0.05), Color("55636a"), 0.0, true)
	var entrance := Marker3D.new()
	entrance.name = "ParkingEntrance"
	entrance.position = Vector3(PEDESTRIAN_X, 0.0, -HALF_DEPTH)
	entrance.rotation.y = 0.0
	add_child(entrance)
	var truck_gate := Marker3D.new()
	truck_gate.name = "TruckGate"
	truck_gate.position = Vector3(FENCE_X, 0.0, 0.0)
	truck_gate.rotation.y = -PI * 0.5
	add_child(truck_gate)

# --- markings ------------------------------------------------------------------

func _markings(right: float) -> void:
	var y := SURFACE + 0.02
	var columns: int = plan.columns
	for row: float in [-1.0, 1.0]:
		var z0 := AISLE_HALF
		var z1 := AISLE_HALF + BAY_DEPTH
		for i in columns + 1:
			var x := FENCE_X + ENTRY_STRIP + BAY_WIDTH * i
			_box(Vector3(x, y, row * (z0 + z1) * 0.5), Vector3(0.22, 0.03, BAY_DEPTH), PAINT, 0.0, true)
		_box(Vector3(FENCE_X + ENTRY_STRIP + BAY_WIDTH * columns * 0.5, y, row * (z1 - 0.1)),
			Vector3(BAY_WIDTH * columns, 0.03, 0.22), PAINT, 0.0, true)
	# Dashed aisle axis and a stop line at the gate.
	var x := FENCE_X + 2.0
	while x < right - TURN_STRIP * 0.5:
		_box(Vector3(x + 0.9, y, 0.0), Vector3(1.8, 0.024, 0.14), WARNING, 0.0, true)
		x += 4.2
	_box(Vector3(FENCE_X + 2.2, y, GATE_HALF * 0.5), Vector3(0.35, 0.024, GATE_HALF), PAINT, 0.0, true)
	# Rented tractor and trailer bays are painted blue and labelled.
	for i in 2:
		var bay: Dictionary = bays[i]
		var center: Vector3 = bay.center
		for edge: float in [-1.0, 1.0]:
			_box(Vector3(center.x + edge * BAY_WIDTH * 0.5, y + 0.004, center.z), Vector3(0.20, 0.024, BAY_DEPTH), RENTAL_PAINT, 0.0, true)
		_box(Vector3(center.x, y + 0.004, center.z - BAY_DEPTH * 0.5 + 0.06), Vector3(BAY_WIDTH, 0.024, 0.18), RENTAL_PAINT, 0.0, true)
		var label := Label3D.new()
		label.text = "CAMIÓN\nALQUILADO" if i == 0 else "REMOLQUE\nALQUILADO"
		label.font_size = 48
		label.pixel_size = 0.0085
		label.rotation_degrees = Vector3(-90, 0, 0)
		label.position = Vector3(center.x, SURFACE + 0.04, -AISLE_HALF - 1.8)
		label.modulate = Color("d5f1fb")
		label.outline_size = 4
		label.double_sided = false
		label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		label.visibility_range_end = 80.0
		add_child(label)
	# Wheel stops, one per bay.
	if level >= 2:
		for row: float in [-1.0, 1.0]:
			for i in columns:
				_box(Vector3(_column_x(i), SURFACE + 0.07, row * (HALF_DEPTH - 1.1)), Vector3(2.2, 0.14, 0.26), CONCRETE, 0.0, true)

# --- parked vehicles ----------------------------------------------------------

func _populate(slots: int, owned: Dictionary) -> void:
	var keys := owned.keys()
	keys.sort()
	var trucks := ParkedTrucks.new()
	var index := 2
	for key: String in keys:
		if index - 2 >= slots or index >= bays.size():
			break
		var bay := bays[index]
		index += 1
		var spec: Variant = owned[key]
		var paint := Color.from_string(str(spec.get("color", "426c76")), Color("426c76")) if spec is Dictionary else Color("426c76")
		var semi := key.begins_with("trailer/")
		if semi or key.begins_with("tk_bolivia_rigido/"):
			_parked(bay.center, float(bay.yaw), semi, paint)
			continue
		var european := key.begins_with("tk_europeo_") or key.begins_with("tk_bolivia_europeo/")
		var model := ParkedTrucks.Model.EUROPEAN if european else ParkedTrucks.Model.AMERICAN
		var at: Vector3 = bay.center
		at.y = SURFACE
		# En el nivel 5, la fila norte comparte el fondo de las plazas con el taller.
		if level == 5 and bay.row == "N":
			at.z += 2.6
		trucks.place(self, model, at, float(bay.yaw), paint)
	trucks.emit_shadows(self)

func _parked(at: Vector3, yaw: float, semi: bool, paint: Color) -> void:
	var basis := Basis(Vector3.UP, yaw)
	var length := 13.0 if semi else 6.4
	var base := at  # centrado en la plaza (cualquier profundidad)
	_box(base + basis * Vector3(0, 0.82, 0), Vector3(1.70, 0.33, length), STEEL, yaw)
	if semi:
		_box(base + basis * Vector3(0, 2.40, 0), Vector3(2.47, 2.58, length), paint, yaw)
		for x: float in [-0.8, 0.8]:
			_box(base + basis * Vector3(x, 0.39, -length * 0.22), Vector3(0.16, 0.78, 0.19), STEEL, yaw)
	else:
		_box(base + basis * Vector3(0, 1.96, -1.49), Vector3(2.34, 2.02, 2.7), paint, yaw)
		_box(base + basis * Vector3(0, 2.34, -2.85), Vector3(1.96, 0.62, 0.04), GLASS, yaw)
		_box(base + basis * Vector3(0, 0.87, -2.90), Vector3(2.34, 0.21, 0.15), Color("bcc3c3"), yaw)
	var tire_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, PI * 0.5)
	for z: float in ([length * 0.26, length * 0.26 + 0.95] if semi else [-1.86, 1.31, 2.39]):
		_box(base + basis * Vector3(0.0, 0.51, z), Vector3(2.10, 0.22, 0.24), STEEL, yaw)
		for x: float in [-1.12, 1.12]:
			var center: Vector3 = base + basis * Vector3(x, 0.49, z)
			_batch.add("cylinder", Transform3D(tire_basis.scaled_local(Vector3(0.98, 0.34, 0.98)), center), Color("252a2c"))
			_batch.add("cylinder", Transform3D(tire_basis.scaled_local(Vector3(0.46, 0.355, 0.46)), center), Color("b4bebc"), true)

# --- lamps and amenities ----------------------------------------------------------

func _lamps(right: float) -> void:
	var count := maxi(2, int((right - FENCE_X) / 15.0))
	for i in count + 1:
		var x := lerpf(FENCE_X + 5.0, right - 4.0, float(i) / count)
		for side: float in [-1.0, 1.0]:
			_lamp(Vector3(x, 0.0, side * (HALF_DEPTH - 0.7)), -side)

func _lamp(at: Vector3, toward: float) -> void:
	_box(at + Vector3(0, 3.0, 0), Vector3(0.14, 6.0, 0.14), STEEL, 0.0, true)
	_box(at + Vector3(0, 5.95, toward * 0.7), Vector3(0.10, 0.10, 1.4), STEEL, 0.0, true)
	_box(at + Vector3(0, 5.84, toward * 1.35), Vector3(0.45, 0.10, 0.30), Color("fff4c2"), 0.0, true)
	_box(at + Vector3(0, 0.25, 0), Vector3(0.36, 0.5, 0.36), CONCRETE, 0.0, true)

func _booth() -> void:
	var c := BOOTH
	var front := -1.0
	_box(Vector3(c.x, 0.2, c.z), Vector3(4.0, 0.4, 3.4), CONCRETE, 0.0, true)
	_box(Vector3(c.x, 1.55, c.z), Vector3(3.4, 2.3, 2.8), Color("e6b24a"))
	_box(Vector3(c.x, 0.55, c.z + front * 1.405), Vector3(3.46, 0.7, 0.04), Color("5b4a3a"))
	# Serving window with a counter, a door on the side and a lit lamp.
	_box(Vector3(c.x - 0.25, 1.75, c.z + front * 1.41), Vector3(1.7, 0.95, 0.05), Color("2b3a40"))
	_box(Vector3(c.x - 0.25, 1.75, c.z + front * 1.44), Vector3(1.55, 0.80, 0.03), Color("8fd0e6"))
	_box(Vector3(c.x - 0.25, 1.32, c.z + front * 1.62), Vector3(2.0, 0.08, 0.45), Color("6d4f36"))
	_box(Vector3(c.x + 1.72, 1.15, c.z + 0.3), Vector3(0.06, 2.1, 0.95), Color("5b3a2a"))
	_box(Vector3(c.x - 0.25, 1.75, c.z + front * 1.405), Vector3(0.05, 0.95, 0.06), Color("2b3a40"), 0.0, true)
	# Pent roof with a front overhang, a sign board and a notice board.
	var roof_tilt := Basis(Vector3.BACK, 0.0) * Basis(Vector3.RIGHT, -0.09 * front)
	_batch.box(Vector3(c.x, 2.86, c.z + front * 0.2), Vector3(4.2, 0.16, 3.9), Color("8d3b2f"), roof_tilt)
	_box(Vector3(c.x, 3.38, c.z + front * 1.75), Vector3(2.9, 0.62, 0.12), Color("27564e"))
	for post: float in [-1.7, 1.7]:
		_box(Vector3(c.x + post, 1.4, c.z + front * 1.85), Vector3(0.1, 2.8, 0.1), STEEL, 0.0, true)
	_box(Vector3(c.x + 0.2, 2.62, c.z + front * 1.55), Vector3(0.3, 0.16, 0.3), Color("fff0b0"), 0.0, true)
	_box(Vector3(c.x - 1.95, 1.6, c.z + 0.3), Vector3(0.06, 1.0, 1.5), Color("4b3a2c"), 0.0, true)
	# Seat and bollard cones to read the space as a dispatch point.
	_box(Vector3(c.x + 2.4, 0.45, c.z - 0.2), Vector3(0.5, 0.08, 1.6), Color("6d4f36"), 0.0, true)
	for tone_x: float in [-2.3, 2.3]:
		_batch.add("cone", Transform3D(Basis.from_scale(Vector3(0.38, 0.62, 0.38)), Vector3(c.x + tone_x, 0.34, c.z - 2.2)), Color("e8672a"), true)
	var title := _sign("DESPACHO", Vector3(c.x, 3.4, c.z + front * 1.83), PI, 52)
	title.outline_size = 8
	var small := _sign("TRABAJOS", Vector3(c.x - 0.25, 2.5, c.z + front * 1.45), PI, 26)
	small.modulate = Color("ffe9a8")
	_marker(Vector3(c.x, 4.2, c.z + front * 1.6))

func _marker(at: Vector3) -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.5
	cone.height = 0.9
	cone.radial_segments = 8
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("ffcb3d")
	material.emission_enabled = true
	material.emission = Color("ffb327")
	material.emission_energy_multiplier = 0.9
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cone.material = material
	_beacon = MeshInstance3D.new()
	_beacon.name = "BalizaCaseta"
	_beacon.mesh = cone
	_beacon.position = at
	_beacon.rotation.x = PI
	_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beacon)
	var tween := create_tween().set_loops()
	tween.tween_property(_beacon, "position:y", at.y + 0.35, 0.8).set_trans(Tween.TRANS_SINE)
	tween.tween_property(_beacon, "position:y", at.y, 0.8).set_trans(Tween.TRANS_SINE)

func _equipment(right: float) -> void:
	var columns: int = plan.columns
	var west := FENCE_X + ENTRY_STRIP
	var east := right - TURN_STRIP
	if level >= 3:
		# Steel canopy sheltering the south row.
		var span := east - west
		_box(Vector3(west + span * 0.5, 5.2, AISLE_HALF + BAY_DEPTH * 0.5 + 0.4), Vector3(span, 0.22, BAY_DEPTH + 0.8), Color("5f6b70"))
		_box(Vector3(west + span * 0.5, 4.95, AISLE_HALF + 0.15), Vector3(span, 0.5, 0.14), Color("2f5b53"))
		for i in range(0, columns + 1, 2):
			_box(Vector3(west + BAY_WIDTH * i, 2.55, AISLE_HALF + 0.35), Vector3(0.28, 5.1, 0.28), STEEL)
			_box(Vector3(west + BAY_WIDTH * i, 2.55, HALF_DEPTH - 0.7), Vector3(0.28, 5.1, 0.28), STEEL)
	if level >= 4:
		# Diesel island at the turning strip.
		var at := Vector3(right - 3.2, 0.0, -AISLE_HALF + 1.2)
		_box(Vector3(at.x, SURFACE + 0.09, at.z), Vector3(1.4, 0.18, 4.6), CONCRETE, 0.0, true)
		for z: float in [-1.4, 1.4]:
			_box(Vector3(at.x, 1.0, at.z + z), Vector3(0.6, 1.6, 0.5), Color("c0392b"))
			_box(Vector3(at.x, 1.85, at.z + z), Vector3(0.7, 0.24, 0.6), Color("27564e"))
		_batch.add("cylinder", Transform3D(Basis.from_scale(Vector3(2.2, 4.8, 2.2)).rotated(Vector3.BACK, PI * 0.5), Vector3(at.x + 1.8, 1.3, at.z - 6.0)), Color("c9cdc8"))
	if level >= 5:
		# Maintenance shed against the north fence.
		var shed := Vector3(right - 17.0, 0.0, -HALF_DEPTH + 5.0)
		_box(Vector3(shed.x, 3.0, shed.z), Vector3(14.0, 6.0, 8.0), Color("d9d2bd"))
		_box(Vector3(shed.x, 6.2, shed.z), Vector3(14.6, 0.4, 8.6), Color("5b6a70"))
		for door in 2:
			_box(Vector3(shed.x - 3.2 + door * 6.4, 2.1, shed.z + 4.02), Vector3(4.6, 4.2, 0.1), Color("6f7d82"))
			for slat in 6:
				_box(Vector3(shed.x - 3.2 + door * 6.4, 0.6 + slat * 0.7, shed.z + 4.08), Vector3(4.5, 0.05, 0.04), Color("5a666b"), 0.0, true)
		_sign("TALLER", Vector3(shed.x, 5.2, shed.z + 4.1), 0.0, 44)

func _box(center: Vector3, size: Vector3, tone: Color, yaw := 0.0, detail := false) -> void:
	_batch.box(center, size, tone, Basis(Vector3.UP, yaw), detail)

func _sign(title: String, at: Vector3, yaw := 0.0, size := 42) -> Label3D:
	var sign := Label3D.new()
	sign.text = title
	sign.position = at
	sign.rotation.y = yaw
	sign.font_size = size
	sign.pixel_size = 0.0091
	sign.outline_size = 3
	sign.modulate = Color("f2ebe0")
	sign.double_sided = false
	sign.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sign.visibility_range_end = 90.0
	add_child(sign)
	return sign
