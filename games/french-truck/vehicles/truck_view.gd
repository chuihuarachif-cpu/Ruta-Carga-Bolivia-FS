extends Node3D

const TrailerYaw = preload("res://games/french-truck/driving/trailer_yaw.gd")
const BodySuspension = preload("res://games/french-truck/driving/body_suspension.gd")
## Shells and running gear based on the supplied Blender models.
const RoundedPanel = preload("res://games/french-truck/vehicles/rounded_panel.gd")
const TrailerBody = preload("res://games/french-truck/vehicles/trailer_body.gd")
const CabInterior = preload("res://games/french-truck/vehicles/cab_interior.gd")
const COUPLER_HEIGHT := 1.14
const DOLLY_RADIUS := 0.43
const DOLLY_AXLE_OFFSET := 1.53
const DOLLY_PIN := Vector3(0, COUPLER_HEIGHT, 0.43)
const DRAWBAR_HEIGHT := 0.67
const DOLLY_DRAWBAR := Vector3(0, DRAWBAR_HEIGHT, -DOLLY_AXLE_OFFSET)

var axles: Node3D
var trailer: Node3D
var trailer_stands: Node3D
var cargo_visual: Node3D
var attached := false
var cab_style: String
## Color propio del camión (a = 0: el de fábrica). Se aplica solo a la pintura de la carrocería.
var paint_color := Color(0, 0, 0, 0)
var has_imported_body := false
var has_sleeper := false
var cab_variant: Node3D
## Cabina sobre muelles propios: contenedor de la cabina y su pivote (el pivote va en el cuerpo, en su base).
var cab_root: Node3D
var cab_pivot: Node3D
var cab_bounds := AABB()
## Altura del techo de la cabina (body, m): la cámara de techo debe quedar por encima.
var cab_top := 0.0
var rest_label: Label3D
## Interior de cabina compartido (solo visible en la vista Cabina) y su ajuste por camión.
var interior: Node3D
var cab_view_active := false
var _cab_swaps: Array = []
var steering_wheelbase := 3.7
var lamp_faces: Dictionary = {}
var layout: Array[Node3D] = []
var trailer_layout: Array[Node3D] = []
var axle_beams: Array[Node3D] = []
var trailer_beams: Array[Node3D] = []
var trailers_after_first: Array[Dictionary] = []
var train_load_k := 0.0
var _dolly_parts: Dictionary = {}
var dolly: Node3D
var trailer_rear := 10.70
var trailer_lever := 8.78
var trailer_radius := 0.52
var trailer_roll_spin := 0.0
var has_trailer_pack := false
var front_puncture := false
var vehicle_spring := Vector3.ZERO
var spring_velocity := Vector3.ZERO

var roof: Marker3D
var hitch: Node3D
var front: Array[Node3D] = []
var tractor_wheels: Array[Node3D] = []
var trailer_wheels: Array[Node3D] = []
var materials: Dictionary
var body: Node3D
var wheel_meshes: Dictionary[Vector4, ArrayMesh] = {}

func build(articulated: bool, cargo_body: String, spec: Dictionary, sleeper: bool, trip := {}) -> void:
	var style: String = spec.style
	cab_style = style
	has_imported_body = spec.has("model")
	has_sleeper = articulated and sleeper
	if has_imported_body:
		steering_wheelbase = float(spec.wheelbase)
	var colors := {"rigid": "f05142", "sleeper": "247bd8", "euro": "fa942b"}
	var paint: String = colors.get(style, colors.sleeper if articulated else colors.rigid)
	if paint_color.a > 0.0:
		paint = paint_color.to_html(false)
	materials = {
		"paint": _paint(paint, 0.30, 0.30, 0.0, 0.85),
		"box": _paint("f9e7c7", 0.55, 0.04, 0.0, 0.35),
		"trim": _paint("cfd8da", 0.28, 0.82),
		"chrome": _paint("e6ecee", 0.13, 1.0),
		"steel": _paint("3a4254", 0.48, 0.55),
		"glass": _paint("0a1420", 0.05, 0.72),
		"rubber": _paint("232424", 0.92, 0.0),
		"light": _paint("ffecd0", 0.15, 0.1, 0.35),
		"tail": _paint("ed4227", 0.2, 0.0, 0.55),
		"amber": _paint("ffae4b", 0.25, 0.0, 0.3),
		"wood": _paint("98613e", 0.86, 0.0),
		"bark": _paint("65362f", 0.9, 0.0),
		"cargo_green": _paint("76a451", 0.82, 0.0),
		"cargo_red": _paint("e35b50", 0.8, 0.0)
	}
	cab_root = null
	cab_pivot = null
	body = Node3D.new()
	body.name = "Tractora" if articulated else "CamionRigido"
	add_child(body)
	body.position.z = (1.50 if style == "euro" else 2.15) if articulated else 0.075
	axles = Node3D.new()
	axles.name = "EjesTractora"
	axles.position = body.position
	add_child(axles)
	if articulated:
		if has_imported_body:
			_imported_tractor(spec)
		else:
			_articulated_body()
		if trip.is_empty():
			_build_trailer(cargo_body)
		elif int(trip.train) > 0:
			_build_pack(trip)
	else:
		_rigid()
	_batch_parts(body)
	if cab_root != null:
		_batch_parts(cab_root)
		_mount_cab(cab_root)
	_build_interior(spec)
	_build_axle_beams(axles, layout, axle_beams)
	if trailer != null:
		_build_axle_beams(trailer, trailer_layout, trailer_beams)
		if not trip.is_empty():
			_clone_train(int(trip.train))

## Interior de cabina: la misma geometría para todos; solo cambia el punto de los ojos
## (`cab_eye` = [altura, z] en el cuerpo, asiento izquierdo a 0,50 m del eje) según la cabina de cada camión.
func _build_interior(spec: Dictionary) -> void:
	interior = null
	cab_view_active = false
	_cab_swaps.clear()
	var parent: Node3D = cab_pivot if cab_pivot != null else body
	var eye: Array = spec.get("cab_eye", [2.39, -2.38])
	interior = CabInterior.new()
	interior.build()
	var eye_body := Vector3(-CabInterior.EYE_SIDE, float(eye[0]), float(eye[1]))
	parent.add_child(interior)
	interior.position = eye_body - (cab_pivot.position if cab_pivot != null else Vector3.ZERO)

## Punto de los ojos en el mundo y su orientación (sigue la suspensión de la cabina).
func eye_transform() -> Transform3D:
	return interior.global_transform if interior != null else global_transform

## Activa o desactiva la vista de cabina: muestra el interior y hace transparente el exterior de la cabina.
func set_cab_view(active: bool) -> void:
	if interior == null or active == cab_view_active:
		return
	cab_view_active = active
	interior.visible = active
	if active:
		_swap_cab_materials()
	else:
		for entry in _cab_swaps:
			if is_instance_valid(entry[0]):
				(entry[0] as MeshInstance3D).set_surface_override_material(entry[1], null)
		_cab_swaps.clear()

func update_cab(dt: float, state: Dictionary) -> void:
	if interior != null and cab_view_active:
		interior.animate(dt, state)

## Vista de cabina: los guardabarros y aletas del chasis a los lados del capó (|x| > SIDE_CUT_X, por encima de
## SIDE_CUT_BELOW bajo los ojos y entre el frente del tablero y SIDE_CUT_BACK por delante) se ocultan para que no
## asomen como manchas junto al tablero; el capó central y la carretera siguen a la vista.
const SIDE_CUT_X := 0.80
const SIDE_CUT_BELOW := 1.10
const SIDE_CUT_BACK := 2.2
const SIDE_CUT_FWD := 1.0
const CAB_CUT_SHADER := """shader_type spatial;
render_mode cull_back%s;
uniform vec4 albedo : source_color = vec4(1.0);
uniform float metallic = 0.0;
uniform float roughness = 0.6;
uniform float specular = 0.5;
uniform float alpha = 1.0;
uniform mat4 to_body;
uniform float z_cut = 0.0;
uniform float y_cut = 0.0;
uniform float x_limit = 1.50;
uniform float side_x = 99.0;
uniform float side_y = 0.0;
uniform float side_z0 = 0.0;
uniform float side_z1 = 0.0;
varying vec3 bp;
void vertex() { bp = (to_body * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	if ((bp.z > z_cut || (bp.z > z_cut - 0.5 && bp.y > y_cut)) && abs(bp.x) < x_limit) { discard; }
	if (abs(bp.x) > side_x && bp.y > side_y && bp.z > side_z0 && bp.z < side_z1) { discard; }
	ALBEDO = albedo.rgb; METALLIC = metallic; ROUGHNESS = roughness; SPECULAR = specular;
	%s
}
"""

## Desde dentro la carrocería de las GLB tiene pieles interiores (pintura de doble cara): se recorta todo lo que queda
## detrás del frente del tablero (queda el capó, el frente y los espejos), y los cristales pasan a casi transparentes.
func _swap_cab_materials() -> void:
	var root: Node3D = cab_pivot if cab_pivot != null else body
	var z_cut := interior.position.z + (cab_pivot.position.z if cab_pivot != null else 0.0) - CabInterior.CUT_AHEAD
	var y_cut := interior.position.y + (cab_pivot.position.y if cab_pivot != null else 0.0) - 0.40
	var opaque := Shader.new()
	opaque.code = CAB_CUT_SHADER % ["", ""]
	var glass := Shader.new()
	glass.code = CAB_CUT_SHADER % [", blend_mix, depth_draw_never", "ALPHA = alpha;"]
	var side_z0 := z_cut - SIDE_CUT_BACK
	var side_z1 := z_cut + SIDE_CUT_FWD
	var targets: Array = []
	for node in root.find_children("*", "MeshInstance3D", true, false):
		targets.append([node, true])
	# Chasis y capó de la tractora (fuera de la suspensión de cabina): solo se recortan los guardabarros laterales.
	for node in body.find_children("*", "MeshInstance3D", true, false):
		if cab_pivot != null and cab_pivot.is_ancestor_of(node):
			continue
		if node.name == &"Carroceria" or (node.get_parent() == body and node.name == &"Geometria"):
			targets.append([node, false])
	for target in targets:
		var mi := target[0] as MeshInstance3D
		var is_cab: bool = target[1]
		if mi == null or mi.mesh == null or mi.material_override != null or interior.is_ancestor_of(mi):
			continue
		var to_pivot := Transform3D.IDENTITY
		var up: Node = mi
		var stop: Node = root if is_cab else body
		while up != null and up != stop:
			to_pivot = (up as Node3D).transform * to_pivot
			up = up.get_parent()
		var offset := cab_pivot.position if (is_cab and cab_pivot != null) else Vector3.ZERO
		var to_body := Transform3D(Basis.IDENTITY, offset) * to_pivot
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if src == null:
				continue
			var is_glass: bool = src.resource_name == "Glass" or src == materials.get("glass")
			var copy := ShaderMaterial.new()
			copy.shader = glass if is_glass else opaque
			copy.set_shader_parameter("albedo", src.albedo_color)
			copy.set_shader_parameter("metallic", 0.0 if is_glass else src.metallic)
			copy.set_shader_parameter("roughness", src.roughness)
			copy.set_shader_parameter("specular", src.metallic_specular)
			copy.set_shader_parameter("alpha", 0.10)
			copy.set_shader_parameter("to_body", Projection(to_body))
			copy.set_shader_parameter("z_cut", z_cut if is_cab else 1.0e6)
			copy.set_shader_parameter("y_cut", y_cut)
			if not is_cab:
				copy.set_shader_parameter("side_x", SIDE_CUT_X)
				copy.set_shader_parameter("side_y", y_cut - SIDE_CUT_BELOW)
				copy.set_shader_parameter("side_z0", side_z0)
				copy.set_shader_parameter("side_z1", side_z1)
			mi.set_surface_override_material(i, copy)
			_cab_swaps.append([mi, i])

func pose(front_angle: float, spin_front: float, spin_rear: float, swing: float, trailer_spin: float) -> void:
	# Inner wheel follows the smaller turning radius.
	trailer_roll_spin = trailer_spin
	var steer_radius := steering_wheelbase / maxf(tan(absf(front_angle)), 0.001)
	for wheel in front:
		var side := signf(wheel.position.x)
		var inner_adjust := side * signf(front_angle) * 1.06
		wheel.rotation.y = -signf(front_angle) * atan(steering_wheelbase / maxf(2.1, steer_radius - inner_adjust))
		wheel.get_child(0).rotation.x = -spin_front
	for wheel in tractor_wheels:
		wheel.rotation.x = -spin_rear
	if attached:
		var yaw := rotation.y + swing
		var pitch := trailer.rotation.x
		var roll := trailer.rotation.z
		trailer.rotation = Vector3(pitch, yaw, roll)
		trailer.global_position = hitch.global_position - trailer.global_basis.y * COUPLER_HEIGHT
	if attached:
		for wheel in trailer_wheels:
			wheel.rotation.x = -trailer_spin

func _build_pack(trip: Dictionary) -> void:
	has_trailer_pack = true
	var spec: Dictionary = trip.model
	trailer_rear = float(spec.rear)
	trailer_radius = float(spec.radius)
	trailer_lever = (float(spec.axles[0]) + float(spec.axles[-1])) * 0.5
	materials.trailer_paint = _paint(String(spec.color), 0.34, 0.22, 0.0, 0.6)
	materials.sand = _paint("9e9f9a" if trip.cargo_id == "grava" else "b69b60", 0.91, 0.0)
	_trailer_anchors()
	TrailerBody.build(self, trailer, cargo_visual, spec, String(trip.cargo_id))
	_box(trailer_stands, "TirantePatas", Vector3(0, 0.70, 2.06), Vector3(1.66, 0.07, 0.07), "steel")
	_box(trailer_stands, "Manivela", Vector3(0.84, 0.88, 2.28), Vector3(0.05, 0.05, 0.40), "chrome")
	for side: float in [-1.0, 1.0]:
		_box(trailer_stands, "Pata", Vector3(side * 0.84, 0.57, 2.06), Vector3(0.15, 1.14, 0.16), "steel")
		_box(trailer_stands, "Zapata", Vector3(side * 0.84, 0.046, 2.06), Vector3(0.38, 0.09, 0.30), "trim")
		_box(trailer_stands, "Manguito", Vector3(side * 0.84, 0.98, 2.06), Vector3(0.20, 0.34, 0.21), "paint")
		_lamp(trailer, "brake", Vector3(side * 0.84, 0.67, trailer_rear + 0.11), Vector3(0.22, 0.10, 0.022), "ed4227")
		_lamp(trailer, "reverse", Vector3(side * 0.55, 0.67, trailer_rear + 0.11), Vector3(0.12, 0.10, 0.026), "fff1dd")
		_lamp(trailer, "left" if side < 0 else "right", Vector3(side * 1.08, 0.67, trailer_rear + 0.11), Vector3(0.17, 0.10, 0.026), "ff9b26")
		for axle in spec.axles:
			_wheel(trailer, side * 1.02, float(axle), trailer_radius, 0.38, trailer_wheels)
	_batch_parts(trailer_stands)
	_batch_parts(cargo_visual)
	_batch_parts(trailer)
	connect_trailer()

func _clone_train(count: int) -> void:
	if count <= 1:
		return
	dolly = Node3D.new()
	dolly.name = "Dolly"
	trailer.add_child(dolly)
	dolly.position.z = trailer_rear + DOLLY_AXLE_OFFSET
	_box(dolly, "Lanza", Vector3(0, DRAWBAR_HEIGHT, -0.79), Vector3(0.28, 0.21, 1.64), "steel")
	_box(dolly, "Bastidor", Vector3(0, 0.78, -0.20), Vector3(1.74, 0.29, 1.28), "steel")
	_cylinder(dolly, "Plato", DOLLY_PIN - Vector3.UP * 0.05, 0.43, 0.10, "steel")
	var dolly_wheels: Array[Node3D] = []
	for side: float in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.name = "RuedaIzq" if side < 0 else "RuedaDer"
		pivot.position = Vector3(side * 0.91, DOLLY_RADIUS, 0)
		pivot.set_meta("radius", DOLLY_RADIUS)
		pivot.set_meta("ride_radius", DOLLY_RADIUS)
		dolly.add_child(pivot)
		dolly_wheels.append(pivot)
		_cylinder(pivot, "Neumatico", Vector3.ZERO, DOLLY_RADIUS, 0.28, "rubber").rotation.z = PI / 2.0
		_cylinder(pivot, "Rin", Vector3.ZERO, 0.24, 0.295, "chrome").rotation.z = PI / 2.0
		_batch_parts(pivot)
	var dolly_beams: Array[Node3D] = []
	_build_axle_beams(dolly, dolly_wheels, dolly_beams)
	_batch_parts(dolly)
	for i in trailer_layout.size():
		trailer_layout[i].name = "EjePasivo%d" % i
	for i in range(1, count):
		var unit := trailer.duplicate(0) as Node3D
		unit.name = "Semirremolque%d" % (i + 1)
		add_child(unit)
		unit.top_level = true
		var wheels: Array[Node3D] = []
		for n in trailer_layout.size():
			wheels.append(unit.get_node("EjePasivo%d" % n))
		var beams: Array[Node3D] = []
		for beam in trailer_beams:
			beams.append(unit.get_node(NodePath(String(beam.name))))
		unit.get_node("Dolly").visible = i < count - 1
		trailers_after_first.append({"unit": unit, "wheels": wheels, "beams": beams,
			"angle": rotation.y, "spin": 0.0, "pin": Vector3.ZERO})
	_align_train()

func cargo_visible(value: bool) -> void:
	if cargo_visual != null:
		cargo_visual.visible = value
	for row in trailers_after_first:
		row.unit.get_node("Carga").visible = value

func show_train(value: bool) -> void:
	if trailer != null:
		trailer.visible = value
	for row in trailers_after_first:
		row.unit.visible = value

func _align_train() -> void:
	var front_unit := trailer
	for row in trailers_after_first:
		var unit: Node3D = row.unit
		row.angle = trailer.rotation.y
		unit.rotation = trailer.rotation
		var pin := _train_pin(front_unit)
		unit.global_position = pin - unit.global_basis.y * COUPLER_HEIGHT
		row.pin = pin
		unit.get_node("PatasDeApoyo").hide()
		front_unit = unit

func _train_pin(unit: Node3D) -> Vector3:
	return (unit.get_node("Dolly") as Node3D).to_global(DOLLY_PIN)

func _pose_dolly(unit: Node3D, support: Callable, spin: float) -> void:
	var parts: Array = _dolly_parts.get(unit, [])
	if parts.is_empty():
		var found := unit.get_node_or_null("Dolly") as Node3D
		if found == null:
			return
		parts = [found, found.get_node("RuedaIzq"), found.get_node("RuedaDer"), found.get_node("ConjuntoEje0")]
		_dolly_parts[unit] = parts
	var link: Node3D = parts[0]
	if not link.visible:
		return
	var left: Node3D = parts[1]
	var right: Node3D = parts[2]
	var joint := unit.to_global(Vector3(0, DRAWBAR_HEIGHT, trailer_rear))
	var heading := Basis(Vector3.UP, unit.global_rotation.y)
	var left_y: float = support.call(joint + heading * Vector3(left.position.x, 0, DOLLY_AXLE_OFFSET))
	var right_y: float = support.call(joint + heading * Vector3(right.position.x, 0, DOLLY_AXLE_OFFSET))
	var pitch := atan2(joint.y - DRAWBAR_HEIGHT - (left_y + right_y) * 0.5, DOLLY_AXLE_OFFSET)
	var roll := atan2(right_y - left_y, right.position.x - left.position.x)
	var basis := Basis.from_euler(Vector3(clampf(pitch, -0.35, 0.35), unit.global_rotation.y, clampf(roll, -0.25, 0.25)))
	link.global_transform = Transform3D(basis, joint - basis * DOLLY_DRAWBAR)
	_support(left, support)
	_support(right, support)
	_pose_axle_beam(parts[3], left.position, right.position)
	left.rotation.x = -spin * trailer_radius / DOLLY_RADIUS
	right.rotation.x = left.rotation.x

func _follow_train(support: Callable, amount: float, dt := 1.0 / 60.0) -> void:
	var front_unit := trailer
	for row in trailers_after_first:
		var unit: Node3D = row.unit
		var pin := _train_pin(front_unit)
		var movement: Vector3 = pin - row.pin
		var angle: float = unit.rotation.y
		if attached:
			var dyn: TrailerYaw = row.get("dyn")
			if dyn == null:
				dyn = TrailerYaw.new()
				dyn.limit = 0.81
				dyn.margin = TrailerYaw.CHAIN_MARGIN
				row["dyn"] = dyn
			dyn.angle = angle
			dyn.load_k = train_load_k
			var sin_a := sin(angle)
			var cos_a := cos(angle)
			# Ejes del vagón en el marco del mundo (derecha = +X girado, adelante = -Z girado).
			var right_axis := Vector3(cos_a, 0.0, -sin_a)
			var forward_axis := Vector3(-sin_a, 0.0, -cos_a)
			angle = dyn.step(dt, movement.dot(right_axis), movement.dot(forward_axis), trailer_lever, front_unit.rotation.y)
			row.spin += movement.dot(forward_axis) / trailer_radius
		row.pin = pin
		row.angle = angle
		_pose_semi(unit, row.wheels, row.beams, support, pin, amount, angle)
		for wheel: Node3D in row.wheels:
			wheel.get_child(0).rotation.x = -float(row.spin)
		_pose_dolly(unit, support, float(row.spin))
		front_unit = unit

func _pose_semi(unit: Node3D, wheels: Array[Node3D], beams: Array[Node3D],
		support: Callable, pin: Vector3, amount: float, angle: float) -> void:
	var heading := Basis(Vector3.UP, angle)
	var left := 0.0
	var right := 0.0
	var half := wheels.size() / 2
	for i in half:
		var sample: Vector3 = wheels[i].position
		sample.y = 0.0
		left += float(support.call(pin + heading * sample))
		sample = wheels[i + half].position
		sample.y = 0.0
		right += float(support.call(pin + heading * sample))
	left /= half
	right /= half
	var pitch := atan2(pin.y - COUPLER_HEIGHT - (left + right) * 0.5, trailer_lever)
	var roll := atan2(right - left, absf(wheels[half].position.x - wheels[0].position.x))
	unit.rotation = Vector3(lerpf(unit.rotation.x, clampf(pitch, -0.28, 0.28), amount), angle,
		lerpf(unit.rotation.z, clampf(roll, -0.20, 0.20), amount))
	unit.global_position = pin - unit.global_basis.y * COUPLER_HEIGHT
	for wheel in wheels:
		_support(wheel, support)
	_pose_axle_beams(wheels, beams)
	var stands := unit.get_node("PatasDeApoyo") as Node3D
	if stands.visible:
		var foot := unit.to_global(Vector3(0, 0, 2.0))
		stands.position.y = clampf(float(support.call(foot)) - foot.y, -0.30, 0.30)

func _rigid() -> void:
	_box(body, "Chasis", Vector3(0, 0.72, 0.30), Vector3(1.9, 0.28, 7.8), "steel")
	cab_root = _new_cab_root()
	_cab(cab_root, 2.35, 1.85, 2.10, 2.0, 3.65, 0.75, 2.05, 4.03)
	_cargo(body, 2.22, 1.55, 5.40, 2.42, 2.72, "cold")
	_box(body, "ParachoquesTrasero", Vector3(0, 0.75, 4.28), Vector3(2.35, 0.28, 0.22), "steel")
	for side in [-1.0, 1.0]:
		_lamp(body, "brake", Vector3(side * 0.95, 0.92, 4.40), Vector3(0.26, 0.16, 0.07), "ed4227")
		_lamp(body, "reverse", Vector3(side * 0.70, 0.92, 4.40), Vector3(0.16, 0.12, 0.07), "fff1dd")
		_lamp(body, "left" if side < 0 else "right", Vector3(side * 1.12, 0.92, 4.40), Vector3(0.11, 0.16, 0.07), "ff9b26")
		_cylinder(body, "Escape", Vector3(side * 1.18, 2.20, -1.15), 0.07, 2.3, "trim")
		_wheel(body, side * 1.12, -2.4, 0.55, 0.38, front, true)
		_wheel(body, side * 1.12, 1.60, 0.55, 0.38, tractor_wheels)
		_wheel(body, side * 1.12, 2.90, 0.55, 0.38, tractor_wheels)

func _articulated_body() -> void:
	cab_root = _new_cab_root()
	if cab_style == "euro":
		_european()
	else:
		_cab(cab_root, 2.98, 2.08, 1.58, 2.04, 4.4, 1.32, 1.76, 5.07)
		var cab := _cab_variant()
		if has_sleeper:
			_shell(cab, "Dormitorio", Vector3(0, 2.09, -1.93), Vector3(2.26, 2.12, 0.93))
			_box(cab, "CampanaTecho", Vector3(0, 3.28, -2.43), Vector3(2.17, 0.50, 2.28), "paint")
			for side in [-1.0, 1.0]:
				_box(cab, "VentanillaDormitorio", Vector3(side * 1.137, 2.47, -1.96), Vector3(0.04, 0.43, 0.49), "glass")
				_box(cab, "TapaExterior", Vector3(side * 1.142, 1.65, -1.97), Vector3(0.031, 0.19, 0.42), "steel")
		else:
			_box(cab, "RemateDeTecho", Vector3(0, 3.15, -2.98), Vector3(2.06, 0.17, 1.51), "paint")
			_box(cab, "CristalTrasero", Vector3(0, 2.50, -2.167), Vector3(0.94, 0.35, 0.055), "glass")
		_batch_parts(cab)
	_cylinder(body, "QuintaRueda", Vector3(0, 1.07, 0), 0.48, 0.14, "steel")
	for side in [-1.0, 1.0]:
		_box(body, "Viga", Vector3(side * 0.42, 0.84, -1.80), Vector3(0.16, 0.28, 6.40), "steel")
		if cab_style == "euro":
			_box(body, "Faldon", Vector3(side * 1.15, 0.77, -1.62), Vector3(0.20, 0.61, 2.04), "paint")
			_box(body, "Guardabarros", Vector3(side * 0.94, 1.12, 0.35), Vector3(0.69, 0.15, 1.20), "steel")
			_wheel(body, side * 1.04, -3.35, 0.52, 0.32, front, true)
			_wheel(body, side * 0.93, 0.35, 0.52, 0.28, tractor_wheels, false, true)
			_box(body, "Lodera", Vector3(side * 0.93, 0.56, 1.03), Vector3(0.62, 0.46, 0.035), "rubber")
		else:
			_cylinder(body, "Tanque", Vector3(side * 0.96, 0.78, -2.15), 0.28, 1.75, "trim").rotation.x = PI / 2.0
			_cylinder(body, "Escape", Vector3(side * 1.12, 2.38, -1.62), 0.075, 2.65, "trim")
			_wheel(body, side * 1.06, -4.30, 0.52, 0.32, front, true)
			_wheel(body, side * 0.92, -0.65, 0.52, 0.28, tractor_wheels, false, true)
			_wheel(body, side * 0.92, 0.65, 0.52, 0.28, tractor_wheels, false, true)
			_box(body, "GuardabarrosTrasero", Vector3(side * 0.96, 1.27, 0.0), Vector3(0.74, 0.09, 2.30), "paint")
			_box(body, "FaldaTrasera", Vector3(side * 1.31, 1.12, 0.0), Vector3(0.06, 0.26, 2.30), "paint")
			_box(body, "Loderas", Vector3(side * 0.96, 0.56, 1.36), Vector3(0.62, 0.46, 0.035), "rubber")
		_lamp(body, "brake", Vector3(side * 0.76, 0.87, 1.44), Vector3(0.25, 0.15, 0.09), "ed4227")
		_lamp(body, "left" if side < 0 else "right", Vector3(side * 1.02, 0.87, 1.44), Vector3(0.14, 0.15, 0.09), "ff9b26")
		_box(body, "TravesanoPosterior", Vector3(side * 0.61, 0.86, 1.36), Vector3(0.99, 0.31, 0.17), "steel")

func _cab_variant() -> Node3D:
	cab_variant = Node3D.new()
	cab_variant.name = "CabinaDormitorio" if has_sleeper else "CabinaCorta"
	(cab_root if cab_root != null else body).add_child(cab_variant)
	return cab_variant

## Puerta del conductor en el marco local del camión (nariz -Z, lado izquierdo -X): x de la pared
## exterior, y de la altura del piso de la cabina tras el estribo y z del centro de la puerta.
## La puerta queda tras el parabrisas (marcador de techo), no en la nariz.
func driver_door_point() -> Vector3:
	var windshield := body.position.z - 3.0
	if roof != null:
		windshield = to_local(roof.global_position).z
	elif cab_bounds.has_volume():
		windshield = body.position.z + cab_bounds.position.z
	# Cabina avanzada (europea) con puerta justo tras el parabrisas; cabina larga con capó, algo más atrás.
	var behind := 1.60 if cab_style == "euro" else (1.10 if has_sleeper or cab_style == "sleeper" else 1.70)
	return Vector3(-1.43, 1.18, windshield + behind)

## Cámara de techo: a la altura del marcador de techo, sobre el parabrisas; gira con la cabina.
func roof_mount_point() -> Vector3:
	if cab_pivot == null:
		return roof.global_position
	# Justo encima del parabrisas, un poco detrás del marcador (el capó del GLB llega más adelante que el parabrisas).
	return cab_pivot.to_global(Vector3(0.0, roof.position.y + 1.42, roof.position.z + 0.3) - cab_pivot.position)

func _new_cab_root() -> Node3D:
	var root := Node3D.new()
	root.name = "Cabina"
	body.add_child(root)
	return root

## Pone la cabina bajo un pivote en la base de su frente (a la altura del suelo) sin mover la
## geometría: el pivote en reposo es la identidad y el hijo compensa la posición del pivote.
func _mount_cab(cab: Node3D) -> void:
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	# find_children no incluye al propio nodo: en las GLB la cabina es ella misma una malla.
	var nodes: Array = cab.find_children("*", "MeshInstance3D", true, false)
	if cab is MeshInstance3D:
		nodes.append(cab)
	for node in nodes:
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var to_body := _to_body(mi)
		var box := mi.mesh.get_aabb()
		for i in 8:
			var corner := box.position + box.size * Vector3(i & 1, (i >> 1) & 1, (i >> 2) & 1)
			var p := to_body * corner
			lo = lo.min(p)
			hi = hi.max(p)
	if lo.x == INF:
		return
	# Bisagra en el frente de la cabina (la cabina se inclina por delante): el capó casi no se separa del chasis.
	cab_top = hi.y
	cab_bounds = AABB(lo, hi - lo)
	var pivot := Vector3(0.0, lo.y, lo.z)
	var to := _to_body(cab)
	cab_pivot = Node3D.new()
	cab_pivot.name = "SuspensionCabina"
	cab_pivot.position = pivot
	body.add_child(cab_pivot)
	cab.get_parent().remove_child(cab)
	cab_pivot.add_child(cab)
	cab.transform = Transform3D(Basis.IDENTITY, -pivot) * to

## Transformación de un nodo respecto al cuerpo del camión.
func _to_body(node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var p: Node = node
	while p != null and p != body:
		t = (p as Node3D).transform * t
		p = p.get_parent()
	return t

func _imported_tractor(spec: Dictionary) -> void:
	var model: Node3D = (load(String(spec.model)) as PackedScene).instantiate()
	# glTF converts Blender's +Y nose to -Z, matching the driving scene.
	# Keep the imported mesh hierarchy outside the procedural mesh batch.
	body.add_child(model)
	cab_variant = model.get_node("CabinaDormitorio" if has_sleeper else "CabinaCorta")
	var other := model.get_node("CabinaCorta" if has_sleeper else "CabinaDormitorio")
	other.free()
	_mount_cab(cab_variant)
	for child in model.get_children():
		var lamp := child as MeshInstance3D
		if lamp == null or not String(lamp.name).begins_with("Luces_"):
			continue
		var group := String(lamp.name).trim_prefix("Luces_")
		var material := lamp.get_active_material(0).duplicate() as StandardMaterial3D
		material.emission_enabled = true
		material.emission = material.albedo_color
		material.emission_energy_multiplier = 0.0
		lamp.material_override = material
		lamp_faces[group] = material
	_merge_surfaces(model)
	_polish_imported(model)
	if paint_color.a > 0.0:
		_tint_paint(model)
	var rear_axles := [float(spec.rear_axle)] if cab_style == "euro" else [-0.65, 0.65]
	for side in [-1.0, 1.0]:
		_wheel(body, side * 1.04, -float(spec.front_axle), float(spec.radius), 0.34, front, true)
		for z: float in rear_axles:
			_wheel(body, side * 0.92, z, float(spec.radius), 0.28, tractor_wheels, false, true)
	_roof(body, Vector3(0, float(spec.roof_camera[0]), -float(spec.roof_camera[1])))

## Mallas fusionadas por material (una superficie por material y malla). La caché es por Mesh
## importada, así que los camiones repetidos comparten la misma malla fusionada. Las luces
## (Luces_*) quedan intactas porque su material se anima.
static var merged_meshes: Dictionary = {}

func _merge_surfaces(model: Node3D) -> void:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		if instance.mesh == null or String(instance.name).begins_with("Luces_"):
			continue
		var source := instance.mesh
		if not merged_meshes.has(source):
			merged_meshes[source] = _merged(source)
		instance.mesh = merged_meshes[source]

static func _merged(source: Mesh) -> Mesh:
	var order: Array[Material] = []
	var groups: Dictionary = {}
	for i in source.get_surface_count():
		var mat := source.surface_get_material(i)
		if not groups.has(mat):
			groups[mat] = []
			order.append(mat)
		groups[mat].append(i)
	if order.size() == source.get_surface_count():
		return source
	var out := ArrayMesh.new()
	for mat in order:
		var tool := SurfaceTool.new()
		for i: int in groups[mat]:
			tool.append_from(source, i, Transform3D.IDENTITY)
		tool.commit(out)
		out.surface_set_material(out.get_surface_count() - 1, mat)
	out.resource_name = source.resource_name
	return out

## Color del camión propio: material de pintura duplicado por instancia, solo en las superficies Paint.
func _tint_paint(model: Node3D) -> void:
	var tinted: StandardMaterial3D = null
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		if instance.mesh == null:
			continue
		for i in instance.mesh.get_surface_count():
			var mat := instance.mesh.surface_get_material(i) as StandardMaterial3D
			if mat == null or mat.resource_name != "Paint":
				continue
			if tinted == null:
				tinted = mat.duplicate() as StandardMaterial3D
				tinted.albedo_color = paint_color
				materials["paint"] = tinted
			instance.set_surface_override_material(i, tinted)

func _polish_imported(model: Node3D) -> void:
	# Los materiales importados se comparten entre instancias: se ajustan una sola vez.
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			var mat := mesh.surface_get_material(i) as StandardMaterial3D
			if mat == null or mat.has_meta("polished"):
				continue
			mat.set_meta("polished", true)
			match mat.resource_name:
				"Paint":
					mat.roughness = 0.28
					mat.metallic = 0.32
					_gloss(mat, 0.85)
				"Glass":
					mat.albedo_color = Color("213b50")
					mat.roughness = 0.16
					mat.metallic = 0.30
				"Chrome":
					# A little diffuse response keeps the grille readable without reflection probes.
					mat.albedo_color = Color(0.93, 0.95, 0.98)
					mat.roughness = 0.2
					mat.metallic = 0.5
					mat.emission_enabled = true
					mat.emission = Color(0.10, 0.11, 0.12)

func _trailer_anchors() -> void:
	hitch = Marker3D.new()
	hitch.name = "QuintaRueda"
	hitch.position.y = COUPLER_HEIGHT
	body.add_child(hitch)
	trailer = Node3D.new()
	trailer.name = "Semirremolque"
	add_child(trailer)
	trailer.top_level = true
	trailer_stands = Node3D.new()
	trailer_stands.name = "PatasDeApoyo"
	trailer.add_child(trailer_stands)
	cargo_visual = Node3D.new()
	cargo_visual.name = "Carga"
	trailer.add_child(cargo_visual)

func _build_trailer(cargo_body: String) -> void:
	_trailer_anchors()
	var semi := trailer
	if cargo_body in ["logs", "cars"]:
		_flatbed(semi, cargo_body)
	else:
		_cargo(semi, 2.60, 4.90, 11.50, 2.48, 2.70, cargo_body)
		if cargo_body == "livestock":
			_livestock(cargo_visual)
	if cargo_body not in ["logs", "cars", "livestock"]:
		add_brand(semi, 2.70, 4.90, 2.48)
	_box(semi, "ChasisRemolque", Vector3(0, 1.08, 5.90), Vector3(1.35, 0.28, 8.80), "steel")
	_box(semi, "DefensaTrasera", Vector3(0, 0.65, 10.68), Vector3(2.36, 0.22, 0.14), "steel")
	_box(semi, "SoportePilotos", Vector3(0, 1.13, 10.64), Vector3(2.48, 0.22, 0.17), "steel")
	for side in [-0.82, 0.82]:
		_box(semi, "BrazoDefensa", Vector3(side, 0.88, 10.66), Vector3(0.11, 0.51, 0.13), "steel")
	for side in [-1.0, 1.0]:
		_box(semi, "ProtectorLateral", Vector3(side * 1.18, 0.72, 4.75), Vector3(0.06, 0.34, 4.40), "steel")
		_box(trailer_stands, "PataDeApoyo", Vector3(side * 0.66, 0.56, 1.95), Vector3(0.16, 1.12, 0.16), "steel")
		_box(trailer_stands, "Pie", Vector3(side * 0.66, 0.04, 1.95), Vector3(0.32, 0.08, 0.27), "steel")
		_lamp(semi, "brake", Vector3(side * 0.86, 1.14, 10.72), Vector3(0.23, 0.16, 0.08), "ed4227")
		_lamp(semi, "reverse", Vector3(side * 0.58, 1.14, 10.72), Vector3(0.16, 0.12, 0.08), "fff1dd")
		_lamp(semi, "left" if side < 0 else "right", Vector3(side * 1.10, 1.14, 10.72), Vector3(0.15, 0.16, 0.08), "ff9b26")
		if cargo_body not in ["logs", "cars"]:
			_box(semi, "SoporteSuperior", Vector3(side * 1.12, 3.84, 10.645), Vector3(0.20, 0.15, 0.11), "steel")
			_box(semi, "LuzSuperior", Vector3(side * 1.12, 3.84, 10.706), Vector3(0.14, 0.10, 0.06), "tail")
		_wheel(semi, side * 1.02, 8.10, 0.52, 0.44, trailer_wheels)
		_wheel(semi, side * 1.02, 9.45, 0.52, 0.44, trailer_wheels)
	_batch_parts(trailer_stands)
	_batch_parts(cargo_visual)
	_batch_parts(semi)
	connect_trailer()

func add_brand(parent: Node3D, y: float, z: float, width: float, color := Color("173b57")) -> void:
	# Logotipo propio y genérico en ambos costados (texto 3D sin textura externa).
	for side: float in [-1.0, 1.0]:
		var mark := Label3D.new()
		mark.name = "Logotipo"
		mark.text = "RUTA DE CARGA"
		mark.font_size = 72
		mark.pixel_size = 0.0105
		mark.modulate = color
		mark.outline_modulate = Color(1, 1, 1, 0.9)
		mark.outline_size = 10
		mark.shaded = true
		mark.double_sided = false
		mark.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
		mark.position = Vector3(side * (width * 0.5 + 0.026), y + 0.32, z)
		mark.rotation.y = side * PI / 2.0
		parent.add_child(mark)

func _european() -> void:
	var cab := _cab_variant()
	var rear := -1.91 if has_sleeper else -2.71
	var length := rear + 4.51
	var center := rear - length * 0.5
	_shell(cab, "CabinaChata", Vector3(0, 2.11, center), Vector3(2.42, 2.10, length))
	_box(cab, "Techo", Vector3(0, 3.26, center + 0.03), Vector3(2.45, 0.34, length + 0.07), "paint")
	if has_sleeper:
		_box(cab, "Deflector", Vector3(0, 3.51, -2.70), Vector3(2.30, 0.26, 1.55), "paint")
		for side in [-1.0, 1.0]:
			_box(cab, "VentanillaDormitorio", Vector3(side * 1.224, 2.57, -2.28), Vector3(0.041, 0.45, 0.42), "glass")
			_box(cab, "DeflectorLateral", Vector3(side * 1.19, 2.33, -1.89), Vector3(0.071, 2.34, 0.21), "paint")
	else:
		_box(cab, "CristalTrasero", Vector3(0, 2.67, rear + 0.028), Vector3(1.49, 0.45, 0.056), "glass")
	_batch_parts(cab)
	_box(cab_root, "Parabrisas", Vector3(0, 2.66, -4.528), Vector3(2.18, 0.78, 0.075), "glass")
	_box(cab_root, "Visera", Vector3(0, 3.14, -4.535), Vector3(2.29, 0.15, 0.20), "steel")
	_box(cab_root, "Parrilla", Vector3(0, 1.60, -4.53), Vector3(1.76, 0.92, 0.09), "steel")
	_box(body, "Parachoques", Vector3(0, 0.78, -4.50), Vector3(2.43, 0.35, 0.40), "paint")
	for i in 4:
		_box(body, "Liston", Vector3(0, 1.29 + i * 0.20, -4.595), Vector3(1.59, 0.058, 0.05), "trim")
	for side in [-1.0, 1.0]:
		_box(body, "Ventanilla", Vector3(side * 1.216, 2.63, -3.79), Vector3(0.042, 0.72, 1.03), "glass")
		_box(body, "BrazoRetrovisor", Vector3(side * 1.30, 2.76, -4.26), Vector3(0.26, 0.085, 0.087), "steel")
		_box(body, "Retrovisor", Vector3(side * 1.41, 2.68, -4.26), Vector3(0.105, 0.45, 0.15), "steel")
		_box(body, "Estribo", Vector3(side * 1.16, 0.86, -2.39), Vector3(0.27, 0.42, 0.50), "steel")
		_lamp(body, "head", Vector3(side * 0.87, 0.80, -4.706), Vector3(0.32, 0.14, 0.065), "fff1dd")
		_lamp(body, "left" if side < 0 else "right", Vector3(side * 1.105, 0.80, -4.706), Vector3(0.15, 0.14, 0.07), "ff9b26")
	_box(body, "Barra", Vector3(0, 3.43, -4.05), Vector3(1.74, 0.09, 0.14), "steel")
	for x in [-0.60, -0.20, 0.20, 0.60]:
		_box(body, "SoporteFoco", Vector3(x, 3.50, -4.06), Vector3(0.18, 0.12, 0.16), "steel")
		_lamp(body, "head", Vector3(x, 3.51, -4.15), Vector3(0.14, 0.09, 0.04), "fff1dd")
	_roof(body, Vector3(0, 3.69, -4.60))

func _cab(parent: Node3D, y: float, h: float, length: float, height: float,
		hood: float, hood_length: float, hood_width: float, nose: float) -> void:
	var wind_z := -y - length * 0.5 - 0.025
	var top := h + height * 0.5
	var bumper_z := -nose - 0.11
	var hood_height := 1.14 if hood > 4.0 else 1.05
	var hood_center := 1.56 if hood > 4.0 else 1.42
	_shell(parent, "Cabina", Vector3(0, h, -y), Vector3(2.26, height, length))
	_box(parent, "Visera", Vector3(0, top - 0.08, wind_z), Vector3(2.26, 0.13, 0.21), "paint")
	_box(parent, "Capo", Vector3(0, hood_center, -hood), Vector3(hood_width, hood_height, hood_length), "paint")
	_box(parent, "Parabrisas", Vector3(0, top - 0.54, wind_z), Vector3(2.02, 0.76, 0.06), "glass")
	_box(parent, "Parachoques", Vector3(0, 0.77, bumper_z), Vector3(2.36, 0.34, 0.23), "trim")
	_box(parent, "Parrilla", Vector3(0, hood_center, -nose), Vector3(1.36, 0.68, 0.07), "trim")
	for i in 4:
		_box(parent, "RanuraParrilla", Vector3(0, hood_center - 0.22 + 0.145 * i, -nose - 0.045),
			Vector3(1.14, 0.07, 0.03), "steel")
	for side in [-1.0, 1.0]:
		_box(parent, "Ventanilla", Vector3(side * 1.14, top - 0.55, -y - 0.22), Vector3(0.05, 0.70, 1.05), "glass")
		_box(parent, "Retrovisor", Vector3(side * 1.34, top - 0.64, wind_z + 0.36), Vector3(0.12, 0.44, 0.14), "steel")
		_box(parent, "BrazoRetrovisor", Vector3(side * 1.24, top - 0.56, wind_z + 0.36), Vector3(0.20, 0.045, 0.045), "trim")
		_box(parent, "Guardabarros", Vector3(side * 1.08, 1.18, -hood), Vector3(0.48, 0.15, hood_length + 0.25), "paint")
		_box(parent, "Estribo", Vector3(side * 1.15, 0.77, -y + 0.28), Vector3(0.32, 0.15, 1.04), "trim")
		_box(parent, "CarcasaFaro", Vector3(side * 0.96, 1.11, -nose + 0.06), Vector3(0.47, 0.33, 0.21), "steel")
		_lamp(parent, "head", Vector3(side * 0.91, 1.12, -nose - 0.063), Vector3(0.27, 0.17, 0.06), "fff1dd")
		_lamp(parent, "left" if side < 0 else "right", Vector3(side * 1.123, 1.12, -nose - 0.061), Vector3(0.14, 0.17, 0.06), "ff9b26")
	_roof(parent, Vector3(0, top + (0.55 if hood > 4.0 else 0.20), wind_z - 0.06))

func _roof(parent: Node3D, point: Vector3) -> void:
	roof = Marker3D.new()
	roof.name = "CameraRoof"
	roof.position = point
	parent.add_child(roof)

func show_rest(active: bool, elapsed := 0.0) -> void:
	if rest_label == null:
		if not active:
			return
		rest_label = Label3D.new()
		rest_label.name = "IndicadorSueno"
		rest_label.text = "Zzz"
		rest_label.font_size = 85
		rest_label.outline_size = 18
		rest_label.pixel_size = 0.012
		rest_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		body.add_child(rest_label)
	rest_label.visible = active
	if active:
		var pulse := fposmod(elapsed, 1.44) / 1.44
		rest_label.position = Vector3(0.2 + 0.30 * pulse, 4.47 + 0.67 * pulse, roof.position.z * 0.70)
		rest_label.modulate = Color(0.73, 0.92, 1.0, 1.0 - 0.64 * pulse)
		rest_label.outline_modulate = Color(0.05, 0.10, 0.19, 1.0 - 0.64 * pulse)

func _shell(parent: Node3D, label: String, at: Vector3, size: Vector3) -> void:
	# Exterior panels joined at their edges, with an empty interior.
	for side in [-1.0, 1.0]:
		_box(parent, label + "Lado", at + Vector3(side * (size.x - 0.14) * 0.5, 0, 0), Vector3(0.14, size.y, size.z), "paint")
		_box(parent, label + "Frente", at + Vector3(0, 0, side * (size.z - 0.14) * 0.5), Vector3(size.x - 0.13, size.y, 0.14), "paint")
		_box(parent, label + "Tapa", at + Vector3(0, side * (size.y - 0.24) * 0.5, 0), Vector3(size.x, 0.24, size.z), "paint")

func _cargo(parent: Node3D, y: float, z: float, length: float, width: float, height: float, kind: String) -> void:
	if kind == "livestock":
		_box(parent, "BaseGanadera", Vector3(0, y - height * 0.5 + 0.47, z), Vector3(width, 0.94, length), "box")
		for end in [-1.0, 1.0]:
			_box(parent, "MamparaGanadera", Vector3(0, y, z + float(end) * length * 0.5), Vector3(width, height, 0.08), "box")
	else:
		for side in [-1.0, 1.0]:
			_box(parent, "PanelLateral", Vector3(side * (width - 0.14) * 0.5, y, z), Vector3(0.14, height, length), "box")
			_box(parent, "PanelFinal", Vector3(0, y, z + side * (length - 0.14) * 0.5), Vector3(width - 0.13, height, 0.14), "box")
		_box(parent, "Piso", Vector3(0, y - height * 0.5 + 0.09, z), Vector3(width, 0.18, length), "box")
	_box(parent, "TechoDeCarga", Vector3(0, y + height * 0.5, z), Vector3(width + 0.08, 0.12, length + 0.04), "trim")
	for side in [-1.0, 1.0]:
		var x: float = side * (width * 0.5 + 0.011)
		_box(parent, "FranjaLateral", Vector3(x, y - height * 0.36, z), Vector3(0.038, 0.18, length - 0.16), "steel")
		for i in range(1, 9):
			var rib_z := z + length * (float(i) / 9.0 - 0.5)
			_box(parent, "Refuerzo", Vector3(x, y, rib_z), Vector3(0.04, height - 0.22, 0.07), "trim")
		if kind == "livestock":
			for row in [-0.28, 0.08, 0.44, 0.80, 1.16]:
				_box(parent, "RejillaGanado", Vector3(x + side * 0.029, y + row, z),
					Vector3(0.075, 0.18, length - 0.08), "steel")
		_box(parent, "CierrePuerta", Vector3(side * width * 0.25, y, z + length * 0.5 + 0.023),
			Vector3(0.05, height * 0.83, 0.06), "trim")
	if kind == "cold":
		_box(parent, "EquipoFrio", Vector3(0, y + height * 0.27, z - length * 0.5 - 0.07),
			Vector3(1.22, 0.43, 0.19), "trim")
		for i in 3:
			_box(parent, "RejillaFrio", Vector3(0, y + height * 0.27 + (i - 1) * 0.105, z - length * 0.5 - 0.18),
				Vector3(0.88, 0.045, 0.04), "steel")

func _flatbed(parent: Node3D, cargo: String) -> void:
	_box(parent, "Plataforma", Vector3(0, 1.35, 4.90), Vector3(2.48, 0.26, 11.5), "steel")
	for side in [-1.0, 1.0]:
		var x: float = side * 1.09
		_box(parent, "Carril", Vector3(x * 0.74, 1.52, 4.9), Vector3(0.32, 0.09, 10.90), "trim")
		for z in [0.55, 3.6, 6.35, 9.95]:
			_box(parent, "Estaca", Vector3(x, 2.08, z), Vector3(0.15, 1.27, 0.15), "steel")
	if cargo == "logs":
		for layer in 3:
			for i in (4 - layer):
				var x := (float(i) - (3.0 - layer) * 0.5) * 0.51
				var log_piece := _cylinder(cargo_visual, "Tronco", Vector3(x, 1.73 + layer * 0.44, 4.9), 0.25, 9.4 - i * 0.29, "bark")
				log_piece.rotation.x = PI / 2.0
				for side in [-1.0, 1.0]:
					_cylinder(cargo_visual, "Veta", Vector3(x, 1.73 + layer * 0.44, 4.9 + side * (4.705 - i * 0.145)), 0.224, 0.025, "wood").rotation.x = PI / 2.0
		for z in [2.5, 6.8, 8.7]:
			_box(cargo_visual, "Cincha", Vector3(0, 2.83, z), Vector3(1.01, 0.07, 0.095), "steel")
	else:
		for i in 2:
			var z := 2.08 + i * 5.4
			_box(cargo_visual, "Auto", Vector3(0, 1.94, z), Vector3(1.65, 0.52, 3.90), "cargo_red" if i == 0 else "cargo_green")
			_box(cargo_visual, "CristalesAuto", Vector3(0, 2.26, z + 0.14), Vector3(1.41, 0.30, 1.82), "glass")
			_box(cargo_visual, "TechoAuto", Vector3(0, 2.44, z + 0.14), Vector3(1.40, 0.14, 1.66), "cargo_red" if i == 0 else "cargo_green")
			for side in [-1.0, 1.0]:
				for axle in [-1.28, 1.28]:
					_cylinder(cargo_visual, "RuedaAuto", Vector3(side * 0.75, 1.81, z + axle), 0.26, 0.20, "rubber").rotation.z = PI / 2.0

func _livestock(parent: Node3D) -> void:
	for i in 5:
		var z := 0.60 + i * 2.0
		var x := -0.37 if i % 2 == 0 else 0.37
		var color := "wood" if i % 2 == 0 else "box"
		_box(parent, "Res", Vector3(x, 2.78, z), Vector3(0.69, 0.71, 1.20), color)
		_box(parent, "Cabeza", Vector3(x, 3.05, z - 0.64), Vector3(0.40, 0.40, 0.40), color)
		for side in [-1.0, 1.0]:
			for front_back in [-0.36, 0.42]:
				_box(parent, "Pata", Vector3(x + side * 0.22, 2.39, z + front_back), Vector3(0.12, 0.42, 0.15), color)

func _wheel(parent: Node3D, x: float, z: float, radius: float, width: float,
		wheels: Array[Node3D], steering := false, dual := false) -> void:
	var pivot := Node3D.new()
	pivot.position = Vector3(x, radius, z)
	pivot.set_meta("radius", radius)
	pivot.set_meta("ride_radius", radius)
	if parent == body:
		axles.add_child(pivot)
		layout.append(pivot)
	else:
		trailer.add_child(pivot)
		trailer_layout.append(pivot)
	var spin := Node3D.new()
	pivot.add_child(spin)
	var side := signf(x)
	var detail := has_imported_body and parent == body
	var key := Vector4(radius, width, side, float(int(dual) + 2 * int(detail) + 4 * int(cab_style != "euro")))
	if wheel_meshes.has(key):
		var instance := MeshInstance3D.new()
		instance.name = "Geometria"
		instance.mesh = wheel_meshes[key]
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spin.add_child(instance)
	else:
		wheel_meshes[key] = _build_wheel_mesh(spin, radius, width, side, dual, detail)
	wheels.append(pivot if steering else spin)

func _build_wheel_mesh(spin: Node3D, radius: float, width: float, side: float, dual: bool, detail: bool) -> ArrayMesh:
	var american := cab_style != "euro"
	var spacing := width * 0.585
	for offset in ([-spacing, spacing] if dual else [0.0]):
		var center := Vector3(offset, 0, 0)
		# Neumático con hombros redondeados: flanco ancho, dos aros de hombro y banda de rodadura.
		_cylinder(spin, "Flanco", center, radius * 0.965, width * 0.94, "rubber", 20).rotation.z = PI / 2.0
		for shoulder in [-1.0, 1.0]:
			_cylinder(spin, "Hombro", center + Vector3(shoulder * width * 0.34, 0, 0), radius * 0.992, width * 0.26, "rubber", 20).rotation.z = PI / 2.0
		_cylinder(spin, "Banda", center, radius * 1.008, width * 0.62, "rubber", 20).rotation.z = PI / 2.0
		if detail:
			# Tacos de la banda: solo en el modelo detallado (malla compartida entre ruedas).
			for block in 18:
				var a := TAU * float(block) / 18.0
				var tread := _box(spin, "Taco", center + Vector3(0, cos(a) * radius * 1.012, sin(a) * radius * 1.012),
					Vector3(width * 0.56, 0.026, radius * 0.12), "steel")
				tread.rotation.x = a
		# Llanta de aluminio pulido con plato oscuro hundido.
		_cylinder(spin, "Rin", center, radius * 0.60, width + 0.035, "trim", 20).rotation.z = PI / 2.0
		_cylinder(spin, "Fondo", center + Vector3(side * (width * 0.5 + 0.0245), 0, 0), radius * 0.47, 0.012, "steel", 14).rotation.z = PI / 2.0
	var face := width * 0.5 + (spacing if dual else 0.0)
	# Maza: en los camiones americanos, tapa cromada abombada.
	var hub_radius := radius * (0.27 if american else 0.22)
	_cylinder(spin, "Maza", Vector3(side * (face + 0.029), 0, 0), hub_radius, 0.08 if american else 0.06, "chrome", 16).rotation.z = PI / 2.0
	if detail:
		_cylinder(spin, "Plato", Vector3(side * (face + 0.024), 0, 0), radius * 0.47, 0.025, "steel").rotation.z = PI / 2.0
		for bolt in 10:
			var angle := TAU * float(bolt) / 10.0
			var ring := radius * 0.37
			var point := Vector3(side * (face + 0.046), cos(angle) * ring, sin(angle) * ring)
			_cylinder(spin, "Perno", point, radius * 0.034, 0.034, "chrome", 6).rotation.z = PI / 2.0
	return _batch_parts(spin, true, false)

func _build_axle_beams(parent: Node3D, wheels: Array[Node3D], beams: Array[Node3D]) -> void:
	var half := wheels.size() / 2
	for i in half:
		var beam := Node3D.new()
		beam.name = "ConjuntoEje%d" % i
		parent.add_child(beam)
		beam.position = (wheels[i].position + wheels[i + half].position) * 0.5
		var span := wheels[i].position.distance_to(wheels[i + half].position)
		_cylinder(beam, "Eje", Vector3.ZERO, 0.082, span, "steel").rotation.z = PI / 2.0
		_cylinder(beam, "Diferencial", Vector3.ZERO, 0.17, 0.31, "steel").rotation.z = PI / 2.0
		for x in [-0.48, 0.48]:
			_cylinder(beam, "Amortiguador", Vector3(x, 0.19, 0), 0.085, 0.38, "steel")
			_cylinder(beam, "Terminal", Vector3(x, 0.39, 0), 0.065, 0.22, "trim")
		_batch_parts(beam, true, false)
		beams.append(beam)

func _pose_axle_beams(wheels: Array[Node3D], beams: Array[Node3D]) -> void:
	for i in beams.size():
		_pose_axle_beam(beams[i], wheels[i].position, wheels[i + beams.size()].position)

func _pose_axle_beam(beam: Node3D, left: Vector3, right: Vector3) -> void:
	beam.position = (left + right) * 0.5
	beam.rotation.z = atan2(right.y - left.y, right.x - left.x)
	beam.scale.x = left.distance_to(right) / (right.x - left.x)

func _lamp(parent: Node3D, group: String, point: Vector3, size: Vector3, color: String) -> void:
	var mat: StandardMaterial3D
	if lamp_faces.has(group):
		mat = lamp_faces[group]
	else:
		mat = _paint(color, 0.35, 0.0, 0.01)
		lamp_faces[group] = mat
	var part := _box(parent, group, point, size, "light")
	part.material_override = mat

func lights(headlights: bool, brakes: bool, backing: bool, indicator: int, blink: bool) -> void:
	for group in lamp_faces:
		var on := false
		match group:
			"head", "marker": on = headlights
			"brake": on = brakes or headlights
			"reverse": on = backing
			"left": on = indicator < 0 and blink
			"right": on = indicator > 0 and blink
		lamp_faces[group].emission_energy_multiplier = (2.10 if brakes or group != "brake" else 0.48) if on else 0.0

func park_trailer(anchor: Vector3, yaw: float) -> void:
	attached = false
	trailer_stands.show()
	trailer.global_position = anchor
	trailer.rotation = Vector3(0, yaw, 0)
	_align_train()

func release_trailer() -> void:
	attached = false
	trailer_stands.show()

func connect_trailer() -> void:
	attached = true
	trailer_stands.hide()
	trailer.rotation = Vector3(0, rotation.y, 0)
	trailer.global_position = hitch.global_position - Vector3.UP * COUPLER_HEIGHT
	_align_train()

func coupler_distance() -> float:
	return hitch.global_position.distance_to(trailer.global_position + trailer.global_basis.y * COUPLER_HEIGHT)

func set_front_puncture(active: bool) -> void:
	if front_puncture == active or front.is_empty():
		return
	front_puncture = active
	var wheel := front[0]
	if not wheel.has_meta("original_radius"):
		wheel.set_meta("original_radius", wheel.get_meta("radius"))
	wheel.set_meta("radius", float(wheel.get_meta("original_radius")) * (0.82 if active else 1.0))
	wheel.scale = Vector3(1, 0.82 if active else 1.0, 1)

## Balanceo y cabeceo de la carrocería: más con el centro de gravedad alto (carga) y con un
## resorte más blando. `load_k` va de 0 (vacío, cg 0,94 m) a 1 (cargado, cg 1,30 m).
var body_ride := BodySuspension.new()
var _heights := PackedFloat32Array()

func set_body_load(load_k: float) -> void:
	body_ride.set_load(load_k)

func suspension(support: Callable, dt: float, mass_sag: float, accel: Vector2, settle := false) -> void:
	var h := _heights
	h.resize(layout.size())
	for i in layout.size():
		h[i] = _support(layout[i], support)
	_pose_axle_beams(layout, axle_beams)
	var half := layout.size() / 2
	var wheelbase: float = absf(layout[0].position.z - layout[half - 1].position.z)
	# Corners: front left, front right, rear left, rear right (the first half of the layout is the left side).
	var ground := PackedFloat32Array([h[0], h[half], h[half - 1], h[-1]])
	for i in 4:
		ground[i] -= global_position.y + mass_sag
	if settle:
		body_ride.settle(ground, accel, wheelbase)
	else:
		body_ride.step(dt, ground, accel, wheelbase)
	vehicle_spring = Vector3(body_ride.height, body_ride.pitch, body_ride.roll)
	spring_velocity = Vector3.ZERO
	body.position.y = body_ride.height
	body.rotation.x = body_ride.pitch
	body.rotation.z = body_ride.roll
	# Las ruedas del cuerpo se leen antes de moverlo: se vuelven a apoyar con la pose nueva (mismo frame).
	for i in layout.size():
		_support(layout[i], support)
	_pose_axle_beams(layout, axle_beams)
	# La cabina sobre sus muelles: gira respecto al chasis (solo la diferencia, el chasis ya gira).
	if cab_pivot != null:
		cab_pivot.rotation = Vector3(body_ride.cab_pitch - body_ride.pitch, 0.0, body_ride.cab_roll - body_ride.roll)
	if trailer == null:
		return
	if not has_trailer_pack:
		_support_legacy_trailer(support, dt)
		return
	var pin := hitch.global_position
	if not attached:
		pin = trailer.to_global(Vector3.UP * COUPLER_HEIGHT)
		pin.y = float(support.call(pin)) + COUPLER_HEIGHT
	var amount := 1.0 if settle else minf(dt * 15.0, 1.0)
	_pose_semi(trailer, trailer_layout, trailer_beams, support, pin, amount, trailer.rotation.y)
	_pose_dolly(trailer, support, trailer_roll_spin)
	_follow_train(support, amount, dt)

func _support_legacy_trailer(support: Callable, dt: float) -> void:
	if attached:
		var middle := (trailer_layout.size() / 2) - 1
		var back_y := (float(support.call(trailer_layout[middle].global_position))
			+ float(support.call(trailer_layout[-1].global_position))) * 0.5
		var forward_y := hitch.global_position.y - COUPLER_HEIGHT
		trailer.rotation.x = lerpf(trailer.rotation.x, atan2(forward_y - back_y, trailer_lever), minf(dt * 12.0, 1.0))
		trailer.rotation.z = lerpf(trailer.rotation.z, body.rotation.z * 0.45, minf(dt * 7.0, 1.0))
		trailer.global_position = hitch.global_position - trailer.global_basis.y * COUPLER_HEIGHT
	else:
		var foot := trailer.to_global(Vector3(0, 0, 1.95))
		trailer_stands.position.y = clampf(float(support.call(foot)) - foot.y, -0.24, 0.24)
	for wheel in trailer_layout:
		_support(wheel, support)
	_pose_axle_beams(trailer_layout, trailer_beams)

func _support(wheel: Node3D, support: Callable) -> float:
	var point := wheel.global_position
	var height: float = support.call(point)
	var radius: float = wheel.get_meta("radius")
	var delta := height + radius - point.y
	var physical_y := wheel.position.y + delta / maxf(0.65, wheel.get_parent_node_3d().global_basis.y.y)
	if wheel.get_parent() == axles or not has_trailer_pack:
		wheel.position.y = physical_y
	else:
		var ride := float(wheel.get_meta("ride_radius"))
		wheel.position.y = clampf(physical_y, ride - 0.23, ride + 0.23)
	return height

## Materiales mates que se funden en una sola superficie con color por vértice.
const MATTE := ["rubber", "steel", "wood", "bark", "cargo_green", "cargo_red"]

func _flat_material() -> StandardMaterial3D:
	if not materials.has("flat"):
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.55
		mat.metallic = 0.3
		materials["flat"] = mat
	return materials["flat"]

## Funde las piezas MeshInstance3D hijas en pocas superficies. Con `flatten` todo va a una sola
## superficie con color por vértice (ruedas, ejes); si no, solo los materiales mates se unen.
func _batch_parts(parent: Node3D, flatten := false, shadows := true) -> ArrayMesh:
	# Keep the cab, trailer and each wheel separate for their pivots.
	var surfaces := {}
	var flat := {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "i": PackedInt32Array()}
	for part in parent.get_children():
		if part is not MeshInstance3D:
			continue
		var material: Material = part.material_override
		if flatten or _is_matte(material):
			_append_flat(flat, part.mesh, part.transform, (material as StandardMaterial3D).albedo_color)
		else:
			if not surfaces.has(material):
				var builder := SurfaceTool.new()
				builder.begin(Mesh.PRIMITIVE_TRIANGLES)
				builder.set_material(material)
				surfaces[material] = builder
			var builder: SurfaceTool = surfaces[material]
			builder.append_from(part.mesh, 0, part.transform)
		parent.remove_child(part)
		part.queue_free()
	if surfaces.is_empty() and flat.i.is_empty():
		return null
	var assembled := ArrayMesh.new()
	for builder: SurfaceTool in surfaces.values():
		builder.commit(assembled)
	if not flat.i.is_empty():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = flat.v
		arrays[Mesh.ARRAY_NORMAL] = flat.n
		arrays[Mesh.ARRAY_COLOR] = flat.c
		arrays[Mesh.ARRAY_INDEX] = flat.i
		assembled.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		assembled.surface_set_material(assembled.get_surface_count() - 1, _flat_material())
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "Geometria"
	mesh_instance.mesh = assembled
	if not shadows:
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh_instance)
	return assembled

func _is_matte(material: Material) -> bool:
	for key: String in MATTE:
		if materials.get(key) == material:
			return true
	return false

func _append_flat(flat: Dictionary, mesh: Mesh, xform: Transform3D, tone: Color) -> void:
	var arrays: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices = arrays[Mesh.ARRAY_INDEX]
	var base: int = flat.v.size()
	var normal_basis := xform.basis.inverse().transposed()
	var linear := tone.srgb_to_linear()
	for i in verts.size():
		flat.v.append(xform * verts[i])
		flat.n.append((normal_basis * normals[i]).normalized())
		flat.c.append(linear)
	if indices == null:
		for i in verts.size():
			flat.i.append(base + i)
	else:
		for i in indices:
			flat.i.append(base + i)

func _box(parent: Node3D, label: String, point: Vector3, size: Vector3, material: String) -> MeshInstance3D:
	if minf(size.x, minf(size.y, size.z)) >= 0.135:
		return _mesh(parent, label, point, RoundedPanel.mesh(size), material)
	var mesh := BoxMesh.new()
	mesh.size = size
	return _mesh(parent, label, point, mesh, material)

func _cylinder(parent: Node3D, label: String, point: Vector3, radius: float, length: float,
		material: String, segments := 20) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = segments
	mesh.rings = 0
	return _mesh(parent, label, point, mesh, material)

func _mesh(parent: Node3D, label: String, point: Vector3, mesh: Mesh, material: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = label
	part.material_override = materials[material]
	part.mesh = mesh
	part.position = point
	parent.add_child(part, true)
	return part

## Laca de la pintura. El renderizador Compatibility no soporta clearcoat: allí el brillo se
## consigue con rugosidad baja y algo de metal (el reflejo del cielo da el destello de laca).
static func _gloss(mat: StandardMaterial3D, coat: float) -> void:
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		mat.roughness = lerpf(0.34, 0.16, coat)
		mat.metallic = maxf(mat.metallic, lerpf(0.30, 0.52, coat))
		mat.metallic_specular = 0.9
	else:
		mat.clearcoat_enabled = true
		mat.clearcoat = coat
		mat.clearcoat_roughness = 0.10

func _paint(hex: String, roughness: float, metal: float, glow := 0.0, coat := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(hex)
	mat.roughness = roughness
	mat.metallic = metal
	if coat > 0.0:
		_gloss(mat, coat)
	if glow > 0.0:
		mat.emission_enabled = true
		mat.emission = mat.albedo_color
		mat.emission_energy_multiplier = glow
	return mat
