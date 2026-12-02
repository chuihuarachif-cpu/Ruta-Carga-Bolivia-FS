extends Node3D
## Interior de cabina compartido por todos los camiones.
## El origen del nodo es el punto de los ojos del conductor (asiento izquierdo); -Z es hacia delante.
## La geometría fija se fusiona por material una sola vez (caché estática); las agujas, el volante,
## las luces testigo y el adorno se crean por camión porque se animan.

const FLOOR_Y := -1.12
const WALL_L := -0.64
const WALL_R := 1.62
const EYE_SIDE := 0.50
## Recorte de la carrocería exterior: se descarta lo que queda detrás de este margen delante del ojo (el frente del tablero).
const CUT_AHEAD := 1.24
const STEER_RATIO := 17.0
const STEER_MAX := TAU * 1.8
const SPEEDO_MAX := 140.0
const TACH_MAX := 3000.0
const CLUSTER_POS := Vector3(0.0, -0.585, -0.462)
const CLUSTER_TILT := -0.38
const CLUSTER_SCALE := 0.9
const WHEEL_POS := Vector3(0.0, -0.62, -0.30)
const WHEEL_TILT := -1.0
const WHEEL_RADIUS := 0.2
const DIAL_Z := 0.012

static var _cache: Dictionary = {}

var _tools: Dictionary = {}
var needles: Dictionary = {}
var shown: Dictionary = {"speed": 0.0, "rpm": 650.0, "fuel": 0.5, "temp": 0.3, "air": 0.0}
var wheel: Node3D
var ornament: Node3D
var lamp_mats: Dictionary = {}
var steer_shown := 0.0
var sway_angle := 0.0
var sway_speed := 0.0
var clock := 0.0

func _init() -> void:
	name = "InteriorCabina"
	visible = false

func build() -> void:
	if not _cache.has("mesh"):
		_build_static()
	var mi := MeshInstance3D.new()
	mi.name = "Fijo"
	mi.mesh = _cache.mesh
	_no_shadow(mi)
	add_child(mi)
	_build_cluster()
	_build_wheel()
	_build_lamps()
	_build_ornament()

# ---------------------------------------------------------------- animación

## speed_kmh, rpm, fuel_k/ temp: 0..1, accel: (longitudinal, lateral) m/s², steer: ángulo de rueda (rad, + = derecha).
func animate(dt: float, state: Dictionary) -> void:
	clock += dt
	var k := 1.0 - exp(-8.0 * dt)
	shown.speed = lerpf(shown.speed, float(state.speed_kmh), k)
	shown.rpm = lerpf(shown.rpm, float(state.rpm), k)
	shown.fuel = lerpf(shown.fuel, float(state.fuel_k), 1.0 - exp(-2.0 * dt))
	shown.temp = lerpf(shown.temp, 0.42 + 0.16 * clampf(float(state.rpm) / 2250.0, 0.0, 1.0), 1.0 - exp(-0.4 * dt))
	shown.air = lerpf(shown.air, 0.84 - 0.05 * float(state.brake), 1.0 - exp(-0.7 * dt))
	var jitter := sin(clock * 37.0) * 0.004 * clampf(float(state.speed_kmh) / 80.0, 0.0, 1.0)
	_aim("speed", clampf(shown.speed / SPEEDO_MAX, 0.0, 1.04) + jitter)
	_aim("rpm", clampf(shown.rpm / TACH_MAX, 0.0, 1.0) + jitter)
	_aim("fuel", clampf(shown.fuel, 0.0, 1.0))
	_aim("temp", clampf(shown.temp, 0.0, 1.0))
	_aim("air", clampf(shown.air, 0.0, 1.0))
	var steer_goal := clampf(-float(state.steer) * STEER_RATIO, -STEER_MAX, STEER_MAX)
	steer_shown = lerpf(steer_shown, steer_goal, 1.0 - exp(-14.0 * dt))
	if wheel != null:
		wheel.rotation.z = steer_shown
	_lamp("turn_l", int(state.indicator) < 0 and bool(state.blink))
	_lamp("turn_r", int(state.indicator) > 0 and bool(state.blink))
	_lamp("high", bool(state.high_beam))
	_lamp("park", bool(state.handbrake))
	_lamp("check", float(state.engine) < 35.0)
	# Adorno colgante: péndulo amortiguado empujado por la aceleración lateral y la longitudinal.
	var push := -float(state.accel_lat) * 0.045 - float(state.accel_long) * 0.02
	var spring := (push - sway_angle) * 38.0 - sway_speed * 3.2
	sway_speed += spring * dt
	sway_angle = clampf(sway_angle + sway_speed * dt, -0.7, 0.7)
	if ornament != null:
		ornament.rotation = Vector3(sin(clock * 0.9) * 0.02, 0.0, sway_angle + sin(clock * 1.3) * 0.015)

func _aim(key: String, t: float) -> void:
	var node: Node3D = needles.get(key)
	if node == null:
		return
	var spec: Vector2 = node.get_meta("arc")
	node.rotation.z = -(spec.x + spec.y * clampf(t, 0.0, 1.05))

func _lamp(key: String, on: bool) -> void:
	var mat: StandardMaterial3D = lamp_mats.get(key)
	if mat != null:
		mat.emission_energy_multiplier = 3.2 if on else 0.05

# ---------------------------------------------------------------- piezas animadas

func _build_cluster() -> void:
	var cluster := Node3D.new()
	cluster.name = "Instrumentos"
	cluster.position = CLUSTER_POS
	cluster.rotation.x = CLUSTER_TILT
	cluster.scale = Vector3.ONE * CLUSTER_SCALE
	add_child(cluster)
	# Esfera: velocímetro a la derecha, cuentarrevoluciones a la izquierda, tres relojes pequeños a los lados.
	_dial(cluster, "speed", Vector3(0.105, -0.005, 0.0), 0.083, _dial_texture("speed", 192, 7, 1, 2.0), Vector2(-2.356, 4.712), 0.060)
	_dial(cluster, "rpm", Vector3(-0.105, -0.005, 0.0), 0.083, _dial_texture("rpm", 192, 6, 4, 0.75), Vector2(-2.356, 4.712), 0.060)
	_dial(cluster, "fuel", Vector3(-0.265, 0.026, 0.0), 0.036, _dial_texture("fuel", 96, 2, 1, 2.0), Vector2(-1.35, 2.7), 0.028)
	_dial(cluster, "temp", Vector3(-0.265, -0.050, 0.0), 0.036, _dial_texture("temp", 96, 3, 1, 0.8), Vector2(-1.35, 2.7), 0.028)
	_dial(cluster, "air", Vector3(0.265, -0.012, 0.0), 0.040, _dial_texture("air", 96, 5, 1, 0.12, true), Vector2(-1.35, 2.7), 0.031)
	_dial_numbers(cluster, Vector3(0.105, -0.005, 0.0), 0.083, ["0", "20", "40", "60", "80", "100", "120", "140"])
	_dial_numbers(cluster, Vector3(-0.105, -0.005, 0.0), 0.083, ["0", "5", "10", "15", "20", "25", "30"])
	_label(cluster, "E", Vector3(-0.298, 0.004, DIAL_Z), 0.0004)
	_label(cluster, "F", Vector3(-0.236, 0.004, DIAL_Z), 0.0004)
	_label(cluster, "km/h", Vector3(0.105, -0.050, DIAL_Z), 0.00022)
	_label(cluster, "rpm x100", Vector3(-0.105, -0.050, DIAL_Z), 0.00020)

func _dial(parent: Node3D, key: String, at: Vector3, radius: float, tex: ImageTexture, arc: Vector2, needle_len: float) -> void:
	var mat := _mat("dial_" + key)
	if mat == null:
		mat = StandardMaterial3D.new()
		mat.albedo_texture = tex
		mat.emission_enabled = true
		mat.emission_texture = tex
		mat.emission_energy_multiplier = 0.9
		mat.roughness = 0.5
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		_cache["m_dial_" + key] = mat
	var face := MeshInstance3D.new()
	face.name = "Esfera_" + key
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * radius * 2.0
	face.mesh = quad
	face.material_override = mat
	face.position = at + Vector3(0, 0, 0.004)
	_no_shadow(face)
	parent.add_child(face)
	var pivot := Node3D.new()
	pivot.name = "Aguja_" + key
	pivot.position = at + Vector3(0, 0, 0.010)
	pivot.set_meta("arc", arc)
	parent.add_child(pivot)
	var needle := MeshInstance3D.new()
	var needle_mesh := BoxMesh.new()
	needle_mesh.size = Vector3(radius * 0.075, needle_len + radius * 0.22, 0.003)
	needle.mesh = needle_mesh
	needle.position.y = (needle_len - radius * 0.22) * 0.5
	needle.material_override = _needle_material()
	_no_shadow(needle)
	pivot.add_child(needle)
	var cap := MeshInstance3D.new()
	var cap_mesh := CylinderMesh.new()
	cap_mesh.top_radius = radius * 0.13
	cap_mesh.bottom_radius = radius * 0.13
	cap_mesh.height = 0.006
	cap_mesh.radial_segments = 10
	cap.mesh = cap_mesh
	cap.rotation.x = PI / 2.0
	cap.position.z = 0.002
	cap.material_override = _mat_get("chrome")
	_no_shadow(cap)
	pivot.add_child(cap)
	needles[key] = pivot
	pivot.rotation.z = -arc.x

func _dial_numbers(parent: Node3D, at: Vector3, radius: float, labels: Array) -> void:
	var count := labels.size() - 1
	for i in labels.size():
		var angle := -2.356 + 4.712 * float(i) / float(count)
		var p := at + Vector3(sin(angle), cos(angle), 0.0) * radius * 0.62
		_label(parent, String(labels[i]), Vector3(p.x, p.y, DIAL_Z), 0.00026)

func _label(parent: Node3D, text: String, at: Vector3, pixel: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 32
	label.pixel_size = pixel
	label.modulate = Color("e9e4d2")
	label.outline_size = 0
	label.shaded = false
	label.double_sided = false
	label.no_depth_test = false
	label.position = at
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(label)

func _build_wheel() -> void:
	var column := Node3D.new()
	column.name = "ColumnaDireccion"
	column.position = WHEEL_POS
	column.rotation.x = WHEEL_TILT
	add_child(column)
	wheel = Node3D.new()
	wheel.name = "Volante"
	column.add_child(wheel)
	var rim := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = WHEEL_RADIUS - 0.020
	torus.outer_radius = WHEEL_RADIUS + 0.020
	torus.rings = 28
	torus.ring_segments = 10
	rim.mesh = torus
	rim.rotation.x = PI / 2.0
	rim.material_override = _mat_get("wheel")
	_no_shadow(rim)
	wheel.add_child(rim)
	# Tres radios (izquierda, derecha y abajo) y cubo con almohadilla del claxon.
	for angle in [PI, 0.0, -PI / 2.0]:
		var spoke := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(WHEEL_RADIUS - 0.03, 0.030, 0.016)
		spoke.mesh = box
		spoke.position = Vector3(cos(angle), sin(angle), 0.0) * (WHEEL_RADIUS - 0.03) * 0.5
		spoke.rotation.z = angle
		spoke.material_override = _mat_get("wheel")
		_no_shadow(spoke)
		wheel.add_child(spoke)
	var hub := MeshInstance3D.new()
	var hub_mesh := CylinderMesh.new()
	hub_mesh.top_radius = 0.050
	hub_mesh.bottom_radius = 0.058
	hub_mesh.height = 0.050
	hub_mesh.radial_segments = 16
	hub.mesh = hub_mesh
	hub.rotation.x = PI / 2.0
	hub.position.z = 0.010
	hub.material_override = _mat_get("wheel")
	_no_shadow(hub)
	wheel.add_child(hub)
	var pad := MeshInstance3D.new()
	var pad_mesh := CylinderMesh.new()
	pad_mesh.top_radius = 0.038
	pad_mesh.bottom_radius = 0.038
	pad_mesh.height = 0.006
	pad_mesh.radial_segments = 16
	pad.mesh = pad_mesh
	pad.rotation.x = PI / 2.0
	pad.position.z = 0.037
	pad.material_override = _mat_get("plastic_l")
	_no_shadow(pad)
	wheel.add_child(pad)
	var shroud := MeshInstance3D.new()
	var shroud_mesh := CylinderMesh.new()
	shroud_mesh.top_radius = 0.040
	shroud_mesh.bottom_radius = 0.052
	shroud_mesh.height = 0.30
	shroud_mesh.radial_segments = 14
	shroud.mesh = shroud_mesh
	shroud.rotation.x = PI / 2.0
	shroud.position.z = -0.17
	shroud.material_override = _mat_get("plastic")
	_no_shadow(shroud)
	column.add_child(shroud)

func _build_lamps() -> void:
	var row := Node3D.new()
	row.name = "LucesTestigo"
	row.position = CLUSTER_POS + Vector3(0, 0, 0)
	row.rotation.x = CLUSTER_TILT
	row.scale = Vector3.ONE * CLUSTER_SCALE
	add_child(row)
	var defs := [
		["turn_l", -0.205, Color("35e06a"), true], ["check", -0.145, Color("ffb028"), false],
		["park", -0.085, Color("ff3a2c"), false], ["high", 0.085, Color("4aa6ff"), false],
		["oil", 0.145, Color("ff7a1f"), false], ["turn_r", 0.205, Color("35e06a"), true]]
	for def in defs:
		var key: String = def[0]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = (def[2] as Color).darkened(0.7)
		mat.emission_enabled = true
		mat.emission = def[2]
		mat.emission_energy_multiplier = 0.05
		mat.roughness = 0.4
		lamp_mats[key] = mat
		var lamp := MeshInstance3D.new()
		lamp.name = "Testigo_" + key
		if key.begins_with("turn"):
			var prism := PrismMesh.new()
			prism.size = Vector3(0.026, 0.026, 0.006)
			lamp.mesh = prism
			lamp.rotation.z = PI / 2.0 if key == "turn_l" else -PI / 2.0
		else:
			var box := BoxMesh.new()
			box.size = Vector3(0.026, 0.016, 0.006)
			lamp.mesh = box
		lamp.position = Vector3(float(def[1]), 0.098, 0.010)
		lamp.material_override = mat
		_no_shadow(lamp)
		row.add_child(lamp)

func _build_ornament() -> void:
	ornament = Node3D.new()
	ornament.name = "AdornoColgante"
	ornament.position = Vector3(0.46, 0.27, -0.76)
	add_child(ornament)
	var string := MeshInstance3D.new()
	var string_mesh := CylinderMesh.new()
	string_mesh.top_radius = 0.002
	string_mesh.bottom_radius = 0.002
	string_mesh.height = 0.13
	string_mesh.radial_segments = 4
	string.mesh = string_mesh
	string.position.y = -0.065
	string.material_override = _mat_get("trim")
	_no_shadow(string)
	ornament.add_child(string)
	var ball := MeshInstance3D.new()
	var ball_mesh := SphereMesh.new()
	ball_mesh.radius = 0.028
	ball_mesh.height = 0.056
	ball_mesh.radial_segments = 12
	ball_mesh.rings = 6
	ball.mesh = ball_mesh
	ball.position.y = -0.16
	ball.material_override = _mat_get("ornament")
	_no_shadow(ball)
	ornament.add_child(ball)

# ---------------------------------------------------------------- geometría fija

func _build_static() -> void:
	_tools.clear()
	var L := WALL_L
	var R := WALL_R
	var CX := (L + R) * 0.5
	var W := R - L
	# ---- Tablero bajo y continuo, de puerta a puerta. Perfil (z, y): capota del parabrisas, tapa que baja hacia el conductor
	# y pared frontal vertical (aquí se aloja el cuadro y la consola central).
	var dash_profile := PackedVector2Array([
		Vector2(-1.30, -1.12), Vector2(-1.30, -0.375), Vector2(-1.02, -0.365), Vector2(-0.82, -0.392),
		Vector2(-0.66, -0.425), Vector2(-0.55, -0.455), Vector2(-0.49, -0.50), Vector2(-0.47, -0.58),
		Vector2(-0.47, -0.80), Vector2(-0.55, -1.12)])
	_dash_body(dash_profile, L + 0.02, R - 0.02, -0.50)
	# Franja del desempañador y costura de la tapa.
	_box(Vector3(CX, -0.366, -1.12), Vector3(W - 0.14, 0.008, 0.24), "vent")
	_box(Vector3(CX, -0.400, -0.78), Vector3(W - 0.14, 0.006, 0.012), "face")
	# Rejillas del desempañador y altavoz central sobre el tablero.
	for i in 16:
		_box(Vector3(L + 0.20 + (W - 0.40) * float(i) / 15.0, -0.361, -1.12), Vector3(0.05, 0.004, 0.16), "face")
	_box(Vector3(CX, -0.418, -0.86), Vector3(0.22, 0.008, 0.10), "plastic_l")
	for i in 5:
		_box(Vector3(CX, -0.4125, -0.89 + i * 0.02), Vector3(0.18, 0.003, 0.006), "face")
	# Visera del cuadro (ceja) y panel de instrumentos.
	var cx := Transform3D(Basis.from_euler(Vector3(CLUSTER_TILT, 0, 0)).scaled(Vector3.ONE * CLUSTER_SCALE), CLUSTER_POS)
	_box_at(cx, Vector3(0, 0.0, -0.030), Vector3(0.66, 0.21, 0.070), "plastic")
	_box_at(cx, Vector3(0, 0.0, -0.002), Vector3(0.58, 0.17, 0.006), "face")
	_box_at(cx, Vector3(0, 0.112, 0.014), Vector3(0.68, 0.016, 0.090), "dash")
	_box_at(cx, Vector3(0, -0.108, 0.010), Vector3(0.66, 0.016, 0.050), "plastic_l")
	for side in [-1.0, 1.0]:
		_box_at(cx, Vector3(side * 0.322, 0.0, 0.010), Vector3(0.016, 0.20, 0.060), "dash")
	_bezel(cx, Vector3(0.105, -0.005, 0.012), 0.088, 0.010)
	_bezel(cx, Vector3(-0.105, -0.005, 0.012), 0.088, 0.010)
	_bezel(cx, Vector3(-0.265, 0.026, 0.010), 0.040, 0.006)
	_bezel(cx, Vector3(-0.265, -0.050, 0.010), 0.040, 0.006)
	_bezel(cx, Vector3(0.265, -0.012, 0.010), 0.044, 0.006)
	# Tira de aluminio cepillado y de madera oscura que recorre el tablero del acompañante.
	_box(Vector3(0.78, -0.480, -0.468), Vector3(1.50, 0.016, 0.010), "chrome")
	_box(Vector3(0.84, -0.448, -0.560), Vector3(1.40, 0.008, 0.18), "wood")
	# Guantera del acompañante, rejillas y mandos de la consola central.
	_rbox(Vector3(1.28, -0.66, -0.468), Vector3(0.62, 0.20, 0.014), 0.005, "plastic_l")
	_box(Vector3(1.28, -0.58, -0.459), Vector3(0.12, 0.012, 0.006), "chrome")
	for x in [0.20, 0.82]:
		_rbox(Vector3(x, -0.545, -0.462), Vector3(0.17, 0.060, 0.012), 0.004, "plastic_l")
		for i in 3:
			_box(Vector3(x, -0.562 + i * 0.018, -0.454), Vector3(0.14, 0.004, 0.006), "face")
	_rbox(Vector3(0.50, -0.65, -0.462), Vector3(0.40, 0.17, 0.016), 0.006, "plastic_l")
	_box(Vector3(0.50, -0.625, -0.452), Vector3(0.22, 0.060, 0.006), "screen")
	for i in 3:
		_cyl(Vector3(0.38 + i * 0.12, -0.72, -0.450), 0.020, 0.018, "chrome", Vector3(PI / 2.0, 0, 0))
	# Interruptores a la izquierda del volante.
	for i in 5:
		_box(Vector3(-0.42 + 0.05 * i, -0.66, -0.462), Vector3(0.028, 0.034, 0.010), "plastic_l")
	# Consola central con palanca de cambios, portavasos y radio (túnel de la transmisión).
	_rbox(Vector3(CX, -0.80, 0.05), Vector3(0.36, 0.62, 1.15), 0.025, "plastic")
	_box(Vector3(CX, -0.486, 0.05), Vector3(0.30, 0.012, 0.95), "plastic_l")
	_cyl(Vector3(0.40, -0.40, -0.18), 0.012, 0.18, "chrome")
	_sphere(Vector3(0.40, -0.31, -0.18), 0.026, "plastic_l")
	_box(Vector3(0.40, -0.45, -0.18), Vector3(0.040, 0.012, 0.040), "face")
	_cyl(Vector3(0.58, -0.474, 0.18), 0.040, 0.022, "face")
	_cyl(Vector3(0.58, -0.474, 0.18), 0.040, 0.024, "chrome", Vector3.ZERO, 0.046)
	_cyl(Vector3(0.58, -0.474, 0.34), 0.040, 0.022, "face")
	_box(Vector3(0.40, -0.482, 0.42), Vector3(0.08, 0.012, 0.16), "wood")
	# ---- Techo: forro, consola con radio CB, larguero y marco del parabrisas.
	_box(Vector3(CX, 0.395, -0.30), Vector3(W, 0.036, 1.14), "lining")
	_box(Vector3(CX, 0.395, 0.55), Vector3(W, 0.036, 0.70), "lining")
	_box(Vector3(CX, 0.372, -0.78), Vector3(W, 0.060, 0.12), "plastic")
	_box(Vector3(CX, 0.378, 0.10), Vector3(0.36, 0.020, 1.60), "plastic_l")
	for x in [L + 0.12, R - 0.12]:
		_box(Vector3(x, 0.382, 0.20), Vector3(0.06, 0.020, 1.4), "plastic")
	_rbox(Vector3(0.50, 0.325, -0.55), Vector3(0.72, 0.090, 0.28), 0.012, "plastic")
	_box(Vector3(0.40, 0.300, -0.40), Vector3(0.22, 0.040, 0.06), "plastic_l")
	_box(Vector3(0.40, 0.300, -0.368), Vector3(0.10, 0.018, 0.004), "screen")
	_cyl(Vector3(0.56, 0.300, -0.37), 0.014, 0.012, "chrome", Vector3(PI / 2.0, 0, 0))
	_cyl(Vector3(0.62, 0.300, -0.37), 0.014, 0.012, "chrome", Vector3(PI / 2.0, 0, 0))
	# Pilares A delgados, inclinados con el parabrisas; sello de goma negro y moldura.
	var a_base := Vector3(0, -0.37, -1.10)
	var a_top := Vector3(0, 0.37, -0.74)
	for x in [L + 0.03, R - 0.03]:
		_beam(Vector3(x, a_base.y, a_base.z), Vector3(x, a_top.y, a_top.z), 0.036, 0.055, "plastic")
		var inner := -signf(x - CX)
		_beam(Vector3(x + inner * 0.030, a_base.y, a_base.z + 0.01), Vector3(x + inner * 0.030, a_top.y, a_top.z + 0.01), 0.014, 0.074, "face")
	# Cristales (muy tenues): parabrisas y ventanillas laterales.
	_beam(Vector3(CX, a_base.y, a_base.z - 0.01), Vector3(CX, a_top.y, a_top.z - 0.01), W - 0.12, 0.004, "glass")
	# ---- Puertas con ventanilla: panel inferior, franja de moldura, marco de la ventanilla (abertura real) y pilar trasero.
	for side in [-1.0, 1.0]:
		var xi: float = L if side < 0.0 else R
		var o: float = side
		var inw: float = -side
		_box(Vector3(xi + o * 0.030, -0.81, -0.10), Vector3(0.060, 0.62, 2.0), "door_lo")
		_box(Vector3(xi + o * 0.030, -0.37, -0.075), Vector3(0.066, 0.27, 1.95), "door")
		_box(Vector3(xi + o * 0.030, -0.222, -0.04), Vector3(0.076, 0.034, 1.78), "plastic_l")
		_box(Vector3(xi + o * 0.030, -0.51, -0.075), Vector3(0.074, 0.010, 1.95), "chrome")
		# Tirador, apoyabrazos, interruptores de los elevalunas y altavoz.
		_rbox(Vector3(xi + inw * 0.045, -0.335, 0.20), Vector3(0.090, 0.060, 0.46), 0.015, "seat")
		_rbox(Vector3(xi + inw * 0.020, -0.315, -0.34), Vector3(0.040, 0.030, 0.16), 0.010, "chrome")
		_rbox(Vector3(xi + inw * 0.020, -0.40, -0.12), Vector3(0.030, 0.050, 0.17), 0.008, "plastic")
		for i in 3:
			_box(Vector3(xi + inw * 0.036, -0.40, -0.18 + i * 0.05), Vector3(0.012, 0.020, 0.030), "face")
		_cyl(Vector3(xi + inw * 0.010, -0.68, -0.10), 0.09, 0.012, "face", Vector3(0, 0, PI / 2.0))
		_rbox(Vector3(xi + inw * 0.030, -0.66, 0.35), Vector3(0.060, 0.22, 0.46), 0.015, "door")
		# Pilar trasero macizo y larguero superior (la ventanilla queda libre entre ambos y el pilar A).
		_box(Vector3(xi + o * 0.030, 0.085, 0.76), Vector3(0.066, 0.62, 0.28), "door")
		_box(Vector3(xi + o * 0.030, 0.37, -0.08), Vector3(0.066, 0.070, 1.92), "plastic")
		_box(Vector3(xi + inw * 0.004, 0.355, -0.08), Vector3(0.012, 0.030, 1.84), "face")
		_box(Vector3(xi + inw * 0.004, 0.083, 0.625), Vector3(0.012, 0.58, 0.016), "face")
		# Asa de agarre en el pilar A.
		_beam(Vector3(xi + inw * 0.05, -0.05, -0.90), Vector3(xi + inw * 0.05, 0.22, -0.78), 0.018, 0.020, "chrome")
		# Cristal lateral (casi invisible).
		_box(Vector3(xi + o * 0.020, 0.08, -0.12), Vector3(0.004, 0.58, 1.46), "glass")
	# ---- Pared trasera con cortina del dormitorio, literas y suelo con alfombra.
	_box(Vector3(CX, -0.36, 0.93), Vector3(W + 0.08, 1.52, 0.060), "back")
	_curtain(L + 0.08, R - 0.08, -0.22, 0.40, 0.88, 0.022, 28.0, "curtain")
	_box(Vector3(CX, 0.41, 0.86), Vector3(W - 0.10, 0.030, 0.050), "chrome")
	_box(Vector3(CX, -0.265, 0.80), Vector3(W - 0.10, 0.12, 0.22), "seat")
	_box(Vector3(CX, -0.56, 0.86), Vector3(W - 0.10, 0.50, 0.12), "door_lo")
	_box(Vector3(CX, FLOOR_Y, -0.05), Vector3(W + 0.06, 0.040, 2.10), "carpet")
	_box(Vector3(CX, FLOOR_Y + 0.02, -0.62), Vector3(1.90, 0.030, 0.70), "plastic")
	# ---- Pedales.
	_box(Vector3(-0.28, -0.97, -0.68), Vector3(0.09, 0.012, 0.15), "pedal")
	_box(Vector3(-0.05, -0.97, -0.68), Vector3(0.10, 0.012, 0.16), "pedal")
	_box(Vector3(0.20, -0.97, -0.68), Vector3(0.10, 0.012, 0.18), "pedal")
	# ---- Asientos (conductor y acompañante): base, cojín, respaldo con laterales, cabecero y apoyabrazos.
	for sx in [0.0, 1.0]:
		_box(Vector3(sx, -0.90, 0.14), Vector3(0.34, 0.40, 0.34), "plastic")
		_box(Vector3(sx, -0.725, 0.12), Vector3(0.50, 0.030, 0.50), "plastic_l")
		_pillow(Vector3(sx, -0.645, 0.10), Vector3(0.58, 0.15, 0.58), "seat")
		_pillow(Vector3(sx, -0.585, 0.10), Vector3(0.36, 0.05, 0.46), "seat_cloth", 3.0)
		_pillow(Vector3(sx - 0.25, -0.60, 0.10), Vector3(0.10, 0.14, 0.56), "seat")
		_pillow(Vector3(sx + 0.25, -0.60, 0.10), Vector3(0.10, 0.14, 0.56), "seat")
		_pillow(Vector3(sx, -0.22, 0.40), Vector3(0.58, 0.82, 0.14), "seat", 3.5, 8)
		_pillow(Vector3(sx, -0.22, 0.335), Vector3(0.34, 0.66, 0.05), "seat_cloth", 3.0)
		_pillow(Vector3(sx - 0.26, -0.22, 0.34), Vector3(0.10, 0.80, 0.16), "seat")
		_pillow(Vector3(sx + 0.26, -0.22, 0.34), Vector3(0.10, 0.80, 0.16), "seat")
		_pillow(Vector3(sx, 0.17, 0.44), Vector3(0.34, 0.22, 0.10), "seat", 3.5)
		_box(Vector3(sx - 0.10, 0.04, 0.43), Vector3(0.012, 0.14, 0.012), "chrome")
		_box(Vector3(sx + 0.10, 0.04, 0.43), Vector3(0.012, 0.14, 0.012), "chrome")
	_pillow(Vector3(0.32, -0.40, 0.24), Vector3(0.07, 0.06, 0.36), "seat")
	_pillow(Vector3(0.68, -0.40, 0.24), Vector3(0.07, 0.06, 0.36), "seat")
	# ---- Viseras (ligeramente bajadas) con espejo de cortesía, y espejo retrovisor interior.
	for x in [0.0, 1.0]:
		var hinge := Vector3(x, 0.352, -0.66)
		var vx := Transform3D(Basis.from_euler(Vector3(0.42, 0, 0)), hinge + Vector3(0, -0.035, 0.10))
		_boxx(vx, Vector3(0.44, 0.018, 0.24), "lining")
		_boxx(vx, Vector3(0.40, 0.020, 0.20), "plastic_l")
		_boxx(vx * Transform3D(Basis.IDENTITY, Vector3(0, -0.002, 0)), Vector3(0.18, 0.006, 0.12), "mirror")
		_cyl(hinge + Vector3(0, 0.012, 0.0), 0.007, 0.46, "chrome", Vector3(0, 0, PI / 2.0))
	_cyl(Vector3(0.50, 0.33, -0.76), 0.007, 0.08, "plastic")
	_rbox(Vector3(0.50, 0.268, -0.76), Vector3(0.30, 0.085, 0.030), 0.012, "plastic")
	_box(Vector3(0.50, 0.268, -0.744), Vector3(0.27, 0.065, 0.004), "mirror")
	# Montar mallas por material.
	var mesh := ArrayMesh.new()
	var keys: Array = _tools.keys()
	for key in keys:
		var st: SurfaceTool = _tools[key]
		st.generate_tangents()
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _mat_get(String(key)))
	_cache.mesh = mesh
	_tools.clear()

## Tablero como bloque macizo (núcleo bajo la cota `core_top`) más vigas inclinadas que siguen el borde superior del perfil.
func _dash_body(profile: PackedVector2Array, x0: float, x1: float, core_top: float) -> void:
	var cxm := (x0 + x1) * 0.5
	var width := x1 - x0
	var z_front := profile[0].x
	var z_back := profile[profile.size() - 2].x
	_box(Vector3(cxm, (FLOOR_Y + core_top) * 0.5, (z_front + z_back) * 0.5), Vector3(width, core_top - FLOOR_Y, z_back - z_front), "dash")
	var depth := 0.10
	for i in range(1, profile.size() - 2):
		var a := profile[i]
		var b := profile[i + 1]
		var dir := b - a
		var n := Vector2(-dir.y, dir.x).normalized()
		if n.y < 0.0:
			n = -n
		var shift := -n * depth * 0.5
		_beam(Vector3(cxm, a.y + shift.y, a.x + shift.x), Vector3(cxm, b.y + shift.y, b.x + shift.x), width, depth, "dash")

## Almohadilla redondeada (superelipsoide) con normales suaves: asientos y apoyabrazos.
func _pillow(at: Vector3, size: Vector3, key: String, power := 4.0, steps := 6) -> void:
	var st := _tool(key)
	var half := size * 0.5
	for a in 3:
		for s in [-1.0, 1.0]:
			var ua := (a + 1) % 3
			var va := (a + 2) % 3
			for i in steps:
				for j in steps:
					var corners: Array = []
					var normals: Array = []
					for c in [[0, 0], [1, 0], [1, 1], [0, 1]]:
						var p := Vector3.ZERO
						p[a] = s
						p[ua] = -1.0 + 2.0 * float(i + c[0]) / float(steps)
						p[va] = -1.0 + 2.0 * float(j + c[1]) / float(steps)
						var norm := pow(pow(absf(p.x), power) + pow(absf(p.y), power) + pow(absf(p.z), power), 1.0 / power)
						var q := p / norm
						corners.append(at + q * half)
						var g := Vector3(
							signf(q.x) * pow(absf(q.x), power - 1.0) / maxf(half.x, 0.001),
							signf(q.y) * pow(absf(q.y), power - 1.0) / maxf(half.y, 0.001),
							signf(q.z) * pow(absf(q.z), power - 1.0) / maxf(half.z, 0.001))
						normals.append(g.normalized())
					var facing: Vector3 = normals[0] + normals[2]
					_tri(st, [corners[0], corners[1], corners[2]], [normals[0], normals[1], normals[2]], facing)
					_tri(st, [corners[0], corners[2], corners[3]], [normals[0], normals[2], normals[3]], facing)

## Cortina con pliegues senoidales (hoja de malla con normales analíticas) mirando hacia -Z.
func _curtain(x0: float, x1: float, y0: float, y1: float, z: float, amp: float, freq: float, key: String) -> void:
	var st := _tool(key)
	var nx := 56
	for i in nx:
		var xa := lerpf(x0, x1, float(i) / nx)
		var xb := lerpf(x0, x1, float(i + 1) / nx)
		var za := z + amp * sin(freq * xa)
		var zb := z + amp * sin(freq * xb)
		var na := Vector3(amp * freq * cos(freq * xa), 0.0, -1.0).normalized()
		var nb := Vector3(amp * freq * cos(freq * xb), 0.0, -1.0).normalized()
		var v := [Vector3(xa, y0, za), Vector3(xb, y0, zb), Vector3(xb, y1, zb), Vector3(xa, y1, za)]
		var f := Vector3(0, 0, -1)
		_tri(st, [v[0], v[1], v[2]], [na, nb, nb], f)
		_tri(st, [v[0], v[2], v[3]], [na, nb, na], f)

func _tool(key: String) -> SurfaceTool:
	var st: SurfaceTool = _tools.get(key)
	if st == null:
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[key] = st
	return st

func _bezel(parent_xf: Transform3D, at: Vector3, radius: float, tube: float) -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = radius - tube * 0.5
	torus.outer_radius = radius + tube * 0.5
	torus.rings = 22
	torus.ring_segments = 6
	_add(torus, parent_xf * Transform3D(Basis.from_euler(Vector3(PI / 2.0, 0, 0)), at + Vector3(0, 0, 0.005)), "chrome")

func _no_shadow(mi: GeometryInstance3D) -> void:
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# ---------------------------------------------------------------- constructores

func _add(mesh: Mesh, xf: Transform3D, key: String) -> void:
	var st: SurfaceTool = _tools.get(key)
	if st == null:
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[key] = st
	st.append_from(mesh, 0, xf)

func _box(at: Vector3, size: Vector3, key: String) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_add(mesh, Transform3D(Basis.IDENTITY, at), key)

func _boxx(xf: Transform3D, size: Vector3, key: String) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_add(mesh, xf, key)

func _box_at(parent_xf: Transform3D, at: Vector3, size: Vector3, key: String) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_add(mesh, parent_xf * Transform3D(Basis.IDENTITY, at), key)

## Caja biselada: tres cajas cruzadas dejan las aristas achaflanadas.
func _rbox(at: Vector3, size: Vector3, bevel: float, key: String) -> void:
	var b := minf(bevel, minf(size.x, minf(size.y, size.z)) * 0.45)
	if b <= 0.0:
		_box(at, size, key)
		return
	_box(at, Vector3(size.x, size.y - 2.0 * b, size.z - 2.0 * b), key)
	_box(at, Vector3(size.x - 2.0 * b, size.y, size.z - 2.0 * b), key)
	_box(at, Vector3(size.x - 2.0 * b, size.y - 2.0 * b, size.z), key)

func _cyl(at: Vector3, radius: float, height: float, key: String, euler := Vector3.ZERO, top := -1.0) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius if top < 0.0 else top
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 14
	mesh.rings = 1
	_add(mesh, Transform3D(Basis.from_euler(euler), at), key)

func _sphere(at: Vector3, radius: float, key: String) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	_add(mesh, Transform3D(Basis.IDENTITY, at), key)

## Viga entre dos puntos con sección (ancho en X, grosor en la dirección perpendicular).
func _beam(a: Vector3, b: Vector3, width: float, depth: float, key: String) -> void:
	var dir := b - a
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width, dir.length(), depth)
	var up := dir.normalized()
	var side := Vector3.RIGHT
	var forward := side.cross(up).normalized()
	_add(mesh, Transform3D(Basis(side, up, forward), (a + b) * 0.5), key)

## Triángulo con el devanado de Godot (horario visto de frente) respecto de la normal indicada.
func _tri(st: SurfaceTool, v: Array, normals: Array, facing: Vector3) -> void:
	var geometric: Vector3 = (v[2] - v[0]).cross(v[1] - v[0])
	var order := [0, 1, 2] if geometric.dot(facing) >= 0.0 else [0, 2, 1]
	for idx in order:
		st.set_normal(normals[idx])
		st.set_uv(Vector2(v[idx].x, v[idx].z))
		st.add_vertex(v[idx])

# ---------------------------------------------------------------- materiales y texturas

func _mat(key: String) -> StandardMaterial3D:
	return _cache.get("m_" + key)

const SHADE_SHADER := """shader_type spatial;
render_mode cull_back;
uniform vec4 albedo : source_color = vec4(1.0);
uniform float roughness = 0.7;
uniform float metallic = 0.0;
uniform vec2 grad = vec2(0.62, 1.12);
uniform float rim_amt = 0.0;
varying float h;
varying float edge;
void vertex() { h = VERTEX.y; }
void fragment() {
	float t = smoothstep(-1.1, 0.4, h);
	vec3 c = albedo.rgb * mix(grad.x, grad.y, t);
	ALBEDO = c;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	RIM = rim_amt;
	RIM_TINT = 0.6;
}
"""

## Material con degradado vertical (sombra falsa abajo, luz arriba) y brillo suave en los bordes: plásticos, cuero y tela.
static func _shaded(hex: String, rough: float, grad := Vector2(0.62, 1.12), rim := 0.0, metal := 0.0) -> ShaderMaterial:
	var shader: Shader = _cache.get("shade_shader")
	if shader == null:
		shader = Shader.new()
		shader.code = SHADE_SHADER
		_cache["shade_shader"] = shader
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("albedo", Color(hex))
	m.set_shader_parameter("roughness", rough)
	m.set_shader_parameter("metallic", metal)
	m.set_shader_parameter("grad", grad)
	m.set_shader_parameter("rim_amt", rim)
	return m

static func _mat_get(key: String) -> Material:
	var found: Material = _cache.get("m_" + key)
	if found != null:
		return found
	var out: Material
	match key:
		"plastic": out = _shaded("2c2e33", 0.62, Vector2(0.60, 1.15), 0.12)
		"plastic_l": out = _shaded("4a4d54", 0.48, Vector2(0.65, 1.2), 0.18)
		"dash": out = _shaded("2b2d33", 0.7, Vector2(0.5, 1.7), 0.22)
		"face": out = _shaded("0c0d0f", 0.9, Vector2(1.0, 1.0))
		"vent": out = _shaded("101113", 0.95, Vector2(1.0, 1.0))
		"wood": out = _shaded("3d2a1e", 0.3, Vector2(0.8, 1.3), 0.25)
		"lining": out = _shaded("b4b0a4", 0.97, Vector2(0.78, 1.0), 0.0)
		"door": out = _shaded("3a3c42", 0.75, Vector2(0.62, 1.2), 0.10)
		"door_lo": out = _shaded("2a2b30", 0.9, Vector2(0.5, 1.1))
		"carpet": out = _shaded("222326", 1.0, Vector2(1.0, 1.0))
		"back": out = _shaded("34353b", 0.95, Vector2(0.55, 1.0))
		"curtain": out = _shaded("46586e", 1.0, Vector2(0.7, 1.3), 0.35)
		"curtain_d": out = _shaded("353845", 1.0, Vector2(0.7, 1.1), 0.1)
		"seat": out = _shaded("3a3532", 0.4, Vector2(0.7, 1.5), 0.35)
		"seat_cloth": out = _shaded("45484f", 0.95, Vector2(0.7, 1.1), 0.05)
		"wheel": out = _shaded("1d1e21", 0.5, Vector2(0.9, 1.3), 0.3)
		"mirror": out = _shaded("1a2a38", 0.05, Vector2(1.0, 1.0), 0.0, 0.9)
		"glass":
			var g := StandardMaterial3D.new()
			g.albedo_color = Color(0.55, 0.75, 0.9, 0.05)
			g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			g.roughness = 0.05
			g.cull_mode = BaseMaterial3D.CULL_DISABLED
			g.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			g.no_depth_test = false
			out = g
		_:
			var m := StandardMaterial3D.new()
			match key:
				"pedal": _style(m, "0e0e0f", 0.9, 0.2)
				"chrome": _style(m, "c9ced2", 0.2, 1.0)
				"trim": _style(m, "b8b8b0", 0.5, 0.0)
				"cup": _style(m, "e8e6df", 0.5)
				"ornament": _style(m, "d9a233", 0.3, 0.6)
				"screen":
					_style(m, "0a1620", 0.3)
					m.emission_enabled = true
					m.emission = Color("2f87d8")
					m.emission_energy_multiplier = 0.8
				_: _style(m, "ff00ff", 0.5)
			out = m
	_cache["m_" + key] = out
	return out

static func _style(m: StandardMaterial3D, hex: String, rough: float, metal := 0.0) -> void:
	m.albedo_color = Color(hex)
	m.roughness = rough
	m.metallic = metal

static func _needle_material() -> StandardMaterial3D:
	var found: StandardMaterial3D = _cache.get("m_needle")
	if found == null:
		found = StandardMaterial3D.new()
		found.albedo_color = Color("ff6a1a")
		found.emission_enabled = true
		found.emission = Color("ff5a10")
		found.emission_energy_multiplier = 1.6
		found.roughness = 0.5
		_cache["m_needle"] = found
	return found

## Esfera de reloj con marcas: arco de 270° (desde las 7:30), marcas largas y cortas, zona roja opcional.
static func _dial_texture(key: String, px: int, majors: int, minors: int, red_from: float, sweep90 := false) -> ImageTexture:
	var cache_key := "t_" + key
	if _cache.has(cache_key):
		return _cache[cache_key]
	var small := px < 128
	var start := -2.356 if not small else -1.35
	var sweep := 4.712 if not small else 2.7
	var image := Image.create(px, px, false, Image.FORMAT_RGBA8)
	var c := (px - 1) * 0.5
	var face := Color("0d0e11")
	var ink := Color("ece8d8")
	var red := Color("e0352b")
	var steps := majors * (minors + 1)
	for y in px:
		for x in px:
			var dx := (x - c) / c
			var dy := (y - c) / c
			var r := sqrt(dx * dx + dy * dy)
			if r > 1.0:
				image.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var col := face
			var angle := atan2(dx, -dy)
			var t := (angle - start) / sweep
			if t >= -0.002 and t <= 1.002:
				var arc_tick := false
				var tick_pos := t * float(steps)
				var nearest := roundf(tick_pos)
				var is_major := int(nearest) % (minors + 1) == 0
				var half := (0.020 if is_major else 0.010) / maxf(r, 0.2) / sweep * float(steps)
				var r_lo := 0.76 if is_major else 0.84
				if absf(tick_pos - nearest) < half and r >= r_lo and r <= 0.94:
					arc_tick = true
				if arc_tick:
					col = red if t >= red_from - 0.001 else ink
				elif r >= 0.95 and r <= 0.985 and t >= red_from and red_from < 1.0:
					col = red
			image.set_pixel(x, y, col)
	var tex := ImageTexture.create_from_image(image)
	_cache[cache_key] = tex
	return tex
