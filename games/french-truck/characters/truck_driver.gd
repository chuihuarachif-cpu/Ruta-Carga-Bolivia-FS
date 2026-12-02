extends Node3D
## Exterior boarding animation. The cab has no interior avatar.

const DURATION := 1.74
const WALK_END := 0.62
const STEP_END := 1.30
const WALK_SPEED := 3.4
const MAX_WALK := 7.0
const HIP_Y := 0.92
const THIGH := 0.43
const SHIN := 0.40
const SOLE := 0.49   # del pivote de la rodilla a la suela

var _elapsed := 0.0
var _marker: Vector3
var _truck: Node3D
var _surface: Callable
var _origin := Vector3.INF
var _walk := 0.0
var _left_leg: Node3D
var _right_leg: Node3D
var _left_arm: Node3D
var _right_arm: Node3D
var _lower_limbs: Array[Node3D] = []   # [rodilla izq, rodilla der, codo izq, codo der]
var _torso: Node3D
var _surfaces := {}

## `from` (world point) makes the driver walk across the yard to the cab before climbing in.
func begin(truck: Node3D, door: Vector3, ground_height: Callable, from := Vector3.INF) -> void:
	_truck = truck
	_marker = door
	_surface = ground_height
	_origin = from
	if from != Vector3.INF:
		var reach := truck.to_global(door + Vector3(-1.35, 0.0, 0.82))
		_walk = clampf(Vector2(from.x - reach.x, from.z - reach.z).length() / WALK_SPEED, 0.0, MAX_WALK)
	build_body()
	advance(0.0)

## Humano estilizado compartido por el paseo y el abordaje. Todo el cuerpo se construye con perfiles
## elípticos suaves (lofts) y elipsoides, y se funde en UNA superficie por articulación con colores de
## vértice (9 mallas, 1 material): torso+cabeza, 2 muslos, 2 pantorrillas, 2 brazos y 2 antebrazos.
func build_body() -> void:
	var jacket := Color("c4782c")
	var jacket_dark := Color("8f541d")
	var stripe := Color("e6e2d2")
	var jeans := Color("34507a")
	var boots := Color("4b3427")
	var sole := Color("231c18")
	var skin := Color("c18a66")
	var skin_dark := Color("b27c5b")
	var lip := Color("94574a")
	var hair := Color("2a211c")
	var cap := Color("2f3a43")
	var white := Color("f1eee6")
	var iris := Color("43301f")
	_torso = Node3D.new()
	_torso.position = Vector3(0, HIP_Y, 0)
	add_child(_torso)
	# Pelvis con vaqueros y chaqueta de trabajo: hombros que caen, cintura, dobladillo de canalé.
	_loft(_torso, Vector3.ZERO, [Vector4(0.150, -0.15, 0.098, 0), Vector4(0.160, -0.06, 0.104, 0), Vector4(0.158, 0.04, 0.102, 0)], jeans)
	_loft(_torso, Vector3.ZERO, [Vector4(0.190, -0.125, 0.128, 0), Vector4(0.192, -0.095, 0.130, 0), Vector4(0.184, -0.092, 0.124, 0), Vector4(0.178, 0.03, 0.112, 0),
		Vector4(0.164, 0.17, 0.102, 0), Vector4(0.178, 0.30, 0.112, 0), Vector4(0.192, 0.40, 0.118, 0), Vector4(0.186, 0.455, 0.106, 0),
		Vector4(0.145, 0.50, 0.085, 0), Vector4(0.08, 0.535, 0.066, 0), Vector4(0.0, 0.545, 0.0, 0)],
		[jacket_dark, jacket_dark, jacket, jacket, jacket, jacket, jacket, jacket, jacket, jacket, jacket])
	_oval(_torso, Vector3(0, 0.27, -0.118), Vector3(0.012, 0.50, 0.01), jacket_dark)    # cremallera
	for sy in [0.335, 0.285]:                                                           # bandas reflectantes
		_loft(_torso, Vector3.ZERO, [Vector4(0.1885, sy - 0.013, 0.1195, 0), Vector4(0.1885, sy + 0.013, 0.1195, 0)], stripe)
	for s in [-1.0, 1.0]:
		_oval(_torso, Vector3(s * 0.095, 0.085, -0.115), Vector3(0.10, 0.012, 0.012), jacket_dark)   # solapas de bolsillo
	_loft(_torso, Vector3(0, 0.5, 0.0), [Vector4(0.082, 0.0, 0.08, 0.0), Vector4(0.078, 0.035, 0.076, 0.0), Vector4(0.072, 0.065, 0.07, 0.004)], jacket_dark)   # cuello
	# Cuello y cabeza.
	_loft(_torso, Vector3(0, 0.50, 0), [Vector4(0.054, 0.0, 0.055, 0), Vector4(0.050, 0.08, 0.051, 0), Vector4(0.052, 0.14, 0.054, 0)], skin)
	var head_at := Vector3(0, 0.615, -0.004)
	_loft(_torso, head_at, [Vector4(0.0, -0.012, 0.0, -0.04), Vector4(0.04, -0.005, 0.05, -0.04), Vector4(0.074, 0.03, 0.084, -0.025), Vector4(0.096, 0.085, 0.106, 0),
		Vector4(0.103, 0.14, 0.112, 0.005), Vector4(0.094, 0.195, 0.108, 0.01), Vector4(0.062, 0.235, 0.088, 0.012), Vector4(0.0, 0.252, 0.02, 0.012)], skin)
	_oval(_torso, head_at + Vector3(0, 0.118, -0.112), Vector3(0.024, 0.042, 0.03), skin_dark)          # nariz
	_oval(_torso, head_at + Vector3(0, 0.094, -0.108), Vector3(0.03, 0.012, 0.016), skin_dark)          # base de la nariz
	_oval(_torso, head_at + Vector3(0, 0.07, -0.108), Vector3(0.036, 0.008, 0.01), lip)                 # boca
	for s in [-1.0, 1.0]:
		_oval(_torso, head_at + Vector3(s * 0.04, 0.145, -0.098), Vector3(0.032, 0.02, 0.014), white)   # ojos
		_oval(_torso, head_at + Vector3(s * 0.04, 0.145, -0.105), Vector3(0.019, 0.019, 0.01), iris)
		_oval(_torso, head_at + Vector3(s * 0.042, 0.172, -0.099), Vector3(0.05, 0.01, 0.014), hair)    # cejas
		_oval(_torso, head_at + Vector3(s * 0.101, 0.115, 0.0), Vector3(0.02, 0.055, 0.036), skin_dark)  # orejas
		_oval(_torso, head_at + Vector3(s * 0.088, 0.17, 0.0), Vector3(0.03, 0.09, 0.07), hair)         # patillas
	# Pelo corto y gorra con visera curva.
	_oval(_torso, head_at + Vector3(0, 0.15, 0.03), Vector3(0.214, 0.15, 0.2), hair)
	_loft(_torso, head_at + Vector3(0, 0.17, 0.0), [Vector4(0.112, 0.0, 0.12, 0.004), Vector4(0.108, 0.04, 0.116, 0.004), Vector4(0.085, 0.085, 0.098, 0.004), Vector4(0.045, 0.115, 0.06, 0.004), Vector4(0.0, 0.125, 0.0, 0.004)], cap)
	_oval(_torso, head_at + Vector3(0, 0.176, -0.118), Vector3(0.17, 0.014, 0.12), cap)
	_oval(_torso, head_at + Vector3(0, 0.213, -0.1), Vector3(0.05, 0.036, 0.02), jacket)                  # logotipo
	# Brazos: hombro -> codo -> mano; piernas: cadera -> rodilla -> bota.
	_left_leg = _leg(Vector3(-0.088, HIP_Y, 0), jeans, boots, sole)
	_right_leg = _leg(Vector3(0.088, HIP_Y, 0), jeans, boots, sole)
	_left_arm = _arm(Vector3(-0.205, 0.465, 0), jacket, jacket_dark, skin, stripe)
	_right_arm = _arm(Vector3(0.205, 0.465, 0), jacket, jacket_dark, skin, stripe)
	_finish(self)
	_surfaces.clear()

func _leg(at: Vector3, cloth: Color, boot: Color, sole: Color) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = at
	add_child(pivot)
	_loft(pivot, Vector3.ZERO, [Vector4(0.05, 0.0, 0.05, 0), Vector4(0.072, -0.08, 0.078, 0), Vector4(0.076, -0.22, 0.08, 0), Vector4(0.064, -0.36, 0.066, 0), Vector4(0.058, -THIGH - 0.01, 0.06, 0)], cloth)
	var knee := Node3D.new()
	knee.position.y = -THIGH
	pivot.add_child(knee)
	_lower_limbs.append(knee)
	_oval(knee, Vector3(0, 0.0, -0.005), Vector3(0.108, 0.108, 0.112), cloth)
	_loft(knee, Vector3.ZERO, [Vector4(0.058, 0.0, 0.06, 0), Vector4(0.060, -0.1, 0.066, 0.012), Vector4(0.054, -0.2, 0.058, 0.008), Vector4(0.056, -0.29, 0.06, 0.004)], cloth)
	# Bota: caña, empeine, puntera y suela con tacón.
	_loft(knee, Vector3.ZERO, [Vector4(0.048, -0.30, 0.052, 0), Vector4(0.058, -0.36, 0.062, 0), Vector4(0.062, -0.41, 0.066, 0)], boot)
	_oval(knee, Vector3(0, -0.435, -0.05), Vector3(0.106, 0.095, 0.25), boot)
	_oval(knee, Vector3(0, -0.452, -0.125), Vector3(0.098, 0.07, 0.12), boot)
	_oval(knee, Vector3(0, -0.482, -0.06), Vector3(0.108, 0.02, 0.27), sole)
	_oval(knee, Vector3(0, -0.47, 0.055), Vector3(0.098, 0.04, 0.07), sole)
	return pivot

func _arm(at: Vector3, sleeve: Color, cuff: Color, skin: Color, band: Color) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = at
	_torso.add_child(pivot)
	_oval(pivot, Vector3(0, -0.005, 0), Vector3(0.122, 0.125, 0.12), sleeve)                            # deltoides
	_loft(pivot, Vector3.ZERO, [Vector4(0.05, 0.0, 0.05, 0), Vector4(0.058, -0.07, 0.058, 0), Vector4(0.052, -0.18, 0.052, 0), Vector4(0.047, -0.285, 0.047, 0)], sleeve)
	var elbow := Node3D.new()
	elbow.position.y = -0.285
	pivot.add_child(elbow)
	_lower_limbs.append(elbow)
	_oval(elbow, Vector3.ZERO, Vector3(0.088, 0.088, 0.088), sleeve)
	_loft(elbow, Vector3.ZERO, [Vector4(0.047, 0.0, 0.047, 0), Vector4(0.046, -0.09, 0.046, 0)], sleeve)
	_loft(elbow, Vector3.ZERO, [Vector4(0.052, -0.088, 0.052, 0), Vector4(0.052, -0.125, 0.052, 0)], cuff)   # manga remangada
	_loft(elbow, Vector3.ZERO, [Vector4(0.04, -0.12, 0.04, 0), Vector4(0.036, -0.17, 0.036, 0), Vector4(0.029, -0.24, 0.029, 0)], skin)   # antebrazo
	_oval(elbow, Vector3(0, -0.315, -0.004), Vector3(0.07, 0.1, 0.04), skin)                            # palma
	_oval(elbow, Vector3(0, -0.375, -0.014), Vector3(0.064, 0.065, 0.04), skin)                         # dedos
	_oval(elbow, Vector3(0.03 if at.x < 0 else -0.03, -0.325, -0.028), Vector3(0.026, 0.065, 0.028), skin)  # pulgar
	return pivot

func advance(delta: float) -> bool:
	if not is_instance_valid(_truck):
		hide()
		return false
	_elapsed += delta
	if _elapsed >= DURATION + _walk:
		hide()
		return false
	if _elapsed < _walk:
		_cross_yard()
		return true
	var clock := _elapsed - _walk
	var approach := smoothstep(0.0, WALK_END, clock)
	var climb := smoothstep(WALK_END, STEP_END, clock)
	var inside := smoothstep(STEP_END, DURATION, clock)
	var local_point := _marker + Vector3(
		lerpf(-1.35, -0.40, approach) + 0.35 * climb + 0.52 * inside,
		0.0, lerpf(0.82, 0.16, approach) - 0.14 * climb)
	var point := _truck.to_global(local_point)
	point.y = float(_surface.call(point)) + _marker.y * climb + 0.16 * inside
	global_position = point
	rotation.y = _truck.rotation.y - lerpf(0.70, PI * 0.5, approach)
	var amount := smoothstep(0.0, 0.12, clock) * (1.0 - smoothstep(WALK_END, 0.86, clock))
	var step := sin(climb * PI)
	_gait(clock * 11.0, amount)
	# Subida al estribo: la pierna se eleva con la rodilla flexionada y los brazos buscan el asidero.
	_left_leg.rotation.x += step * 0.55
	_right_leg.rotation.x += step * 0.35
	_lower_limbs[0].rotation.x -= step * 0.7
	_lower_limbs[1].rotation.x -= step * 0.45
	_left_arm.rotation.x += step * 2.2
	_right_arm.rotation.x += step * 2.5
	_lower_limbs[2].rotation.x -= step * 0.5
	_lower_limbs[3].rotation.x -= step * 0.5
	_torso.rotation.x -= step * 0.12
	if climb < 0.001:
		global_position.y += ground_offset()
	return true

func _cross_yard() -> void:
	var target := _truck.to_global(_marker + Vector3(-1.35, 0.0, 0.82))
	var progress := clampf(_elapsed / maxf(_walk, 0.01), 0.0, 1.0)
	var point := _origin.lerp(target, progress)
	point.y = float(_surface.call(point))
	global_position = point
	var direction := target - _origin
	rotation.y = atan2(-direction.x, -direction.z)
	_gait(_elapsed * 7.4, 1.0)
	global_position.y += ground_offset()

## Ciclo de marcha a partir de la fase `phase` (radianes) y la intensidad `amount` 0..1.
## Cadera con balanceo, rodilla que se flexiona en la fase de vuelo, brazos contrarios con codo
## relajado, torso que gira en sentido opuesto a la pelvis, se inclina y respira en reposo.
func _gait(phase: float, amount: float) -> void:
	var breath := sin(Time.get_ticks_msec() * 0.0023)
	var sl := sin(phase)
	var sr := -sl
	_left_leg.rotation.x = sl * 0.52 * amount
	_right_leg.rotation.x = sr * 0.52 * amount
	# Flexión de rodilla: pequeña al apoyar, grande cuando la pierna pasa bajo el cuerpo en el balanceo.
	var fl := amount * (0.14 + 0.85 * pow(maxf(0.0, cos(phase + 0.55)), 2.0))
	var fr := amount * (0.14 + 0.85 * pow(maxf(0.0, cos(phase + PI + 0.55)), 2.0))
	_lower_limbs[0].rotation.x = -fl
	_lower_limbs[1].rotation.x = -fr
	_left_arm.rotation.x = -sl * 0.46 * amount + breath * 0.02
	_right_arm.rotation.x = sl * 0.46 * amount - breath * 0.02
	_left_arm.rotation.z = 0.05
	_right_arm.rotation.z = -0.05
	_lower_limbs[2].rotation.x = -0.18 - amount * (0.22 + 0.25 * maxf(0.0, sl))
	_lower_limbs[3].rotation.x = -0.18 - amount * (0.22 + 0.25 * maxf(0.0, -sl))
	var idle := 1.0 - amount
	var shift := sin(Time.get_ticks_msec() * 0.0007)   # descarga el peso de un pie a otro en reposo
	_torso.rotation.y = sl * 0.11 * amount + shift * 0.02 * idle
	_torso.rotation.x = 0.04 * amount
	_torso.rotation.z = sl * 0.025 * amount + shift * 0.015 * idle
	_torso.position.x = cos(phase) * 0.014 * amount + shift * 0.012 * idle
	_torso.position.y = HIP_Y + breath * 0.004 * idle - (1.0 - absf(sin(phase))) * 0.012 * amount

## Altura (negativa) que hay que sumar al origen para que la suela más baja toque el suelo.
func ground_offset() -> float:
	return -(HIP_Y + minf(_sole_low(_left_leg.rotation.x, _lower_limbs[0].rotation.x), _sole_low(_right_leg.rotation.x, _lower_limbs[1].rotation.x)))

## Y de la suela más baja (talón o punta) respecto a la cadera.
func _sole_low(hip: float, knee: float) -> float:
	var knee_y := -THIGH * cos(hip)
	var knee_z := -THIGH * sin(hip)
	var a := hip + knee
	var low := 1000.0
	for toe: float in [0.10, -0.23]:   # talón (+Z) y punta (-Z) sobre el eje de la pierna
		var y: float = knee_y + (-SOLE) * cos(a) - toe * sin(a)
		low = minf(low, y)
	return low

## Una superficie por articulación: cada pieza escribe sus triángulos con color de vértice.
func _finish(parent: Node3D) -> void:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for node: Node3D in _surfaces.keys():
		var st: SurfaceTool = _surfaces[node]
		var combined := MeshInstance3D.new()
		combined.mesh = st.commit()
		combined.material_override = mat
		node.add_child(combined)

func _builder(node: Node3D) -> SurfaceTool:
	if not _surfaces.has(node):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_surfaces[node] = st
	return _surfaces[node]

## Perfil elíptico suave. Cada anillo: x = radio X, y = altura, z = radio Z, w = desplazamiento en Z.
func _loft(parent: Node3D, at: Vector3, rings: Array, color: Variant) -> void:
	var st := _builder(parent)
	var per_ring := color is Array
	var base: Color = color[0] if per_ring else color
	st.set_color(base)
	var segments := 16
	var count := rings.size()
	# Normales suaves: elipse más la pendiente del perfil entre anillos contiguos.
	var normals: Array = []
	for r in count:
		var lo: Vector4 = rings[maxi(r - 1, 0)]
		var hi: Vector4 = rings[mini(r + 1, count - 1)]
		var dy := hi.y - lo.y
		var ring: Array = []
		var cur: Vector4 = rings[r]
		for i in segments:
			var a := TAU * float(i) / segments
			var slope_x := -(hi.x - lo.x) / dy if absf(dy) > 0.0001 else 0.0
			var slope_z := -(hi.z - lo.z) / dy if absf(dy) > 0.0001 else 0.0
			var n := Vector3(cos(a) / maxf(cur.x, 0.001), 0.0, sin(a) / maxf(cur.z, 0.001))
			n = n.normalized() + Vector3(0, (slope_x * absf(cos(a)) + slope_z * absf(sin(a))) * 0.0 + (slope_x + slope_z) * 0.5, 0)
			ring.append(n.normalized())
		normals.append(ring)
	for row in range(count - 1):
		var lo: Vector4 = rings[row]
		var hi: Vector4 = rings[row + 1]
		for i in segments:
			var j := (i + 1) % segments
			var a := TAU * float(i) / segments
			var b := TAU * float(j) / segments
			var p0 := at + Vector3(cos(a) * lo.x, lo.y, sin(a) * lo.z + lo.w)
			var p1 := at + Vector3(cos(b) * lo.x, lo.y, sin(b) * lo.z + lo.w)
			var p2 := at + Vector3(cos(a) * hi.x, hi.y, sin(a) * hi.z + hi.w)
			var p3 := at + Vector3(cos(b) * hi.x, hi.y, sin(b) * hi.z + hi.w)
			var n0: Vector3 = normals[row][i]
			var n1: Vector3 = normals[row][j]
			var n2: Vector3 = normals[row + 1][i]
			var n3: Vector3 = normals[row + 1][j]
			var c_lo: Color = color[row] if per_ring else base
			var c_hi: Color = color[row + 1] if per_ring else base
			for pair in [[p0, n0], [p1, n1], [p2, n2], [p1, n1], [p3, n3], [p2, n2]]:
				st.set_color(c_lo if pair[0] == p0 or pair[0] == p1 else c_hi)
				st.set_normal(pair[1])
				st.add_vertex(pair[0])
	# Tapas
	for end in [0, count - 1]:
		var ring: Vector4 = rings[end]
		st.set_color(color[end] if per_ring else base)
		var up := Vector3(0, -1 if end == 0 else 1, 0)
		var center := at + Vector3(0, ring.y, ring.w)
		for i in segments:
			var j := (i + 1) % segments
			var p := at + Vector3(cos(TAU * float(i) / segments) * ring.x, ring.y, sin(TAU * float(i) / segments) * ring.z + ring.w)
			var q := at + Vector3(cos(TAU * float(j) / segments) * ring.x, ring.y, sin(TAU * float(j) / segments) * ring.z + ring.w)
			st.set_normal(up)
			for v in ([center, q, p] if end == 0 else [center, p, q]):
				st.add_vertex(v)

func _oval(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> void:
	# Elipsoide con normales exactas; `size` son los diámetros completos.
	var st := _builder(parent)
	st.set_color(color)
	var seg := 16
	var rows := 9
	var rad := size * 0.5
	for k in rows:
		var t0 := PI * float(k) / rows
		var t1 := PI * float(k + 1) / rows
		for i in seg:
			var a0 := TAU * float(i) / seg
			var a1 := TAU * float(i + 1) / seg
			var pts := [[t0, a0], [t0, a1], [t1, a0], [t0, a1], [t1, a1], [t1, a0]]
			for pr in pts:
				var d := Vector3(sin(pr[0]) * cos(pr[1]), -cos(pr[0]), sin(pr[0]) * sin(pr[1]))
				st.set_normal(Vector3(d.x / maxf(rad.x, 0.001), d.y / maxf(rad.y, 0.001), d.z / maxf(rad.z, 0.001)).normalized())
				st.add_vertex(at + Vector3(d.x * rad.x, d.y * rad.y, d.z * rad.z))
