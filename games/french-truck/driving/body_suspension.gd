extends RefCounted
## Suspensión de la carrocería de un camión: cuatro esquinas (delantera/trasera, izquierda/derecha), cada
## una un resorte masa-amortiguador con parámetros por eje. La altura, el cabeceo y el balanceo salen de
## las cuatro esquinas, así que un bache en una rueda rebota solo esa esquina y el resto lo compensa.
##
## Las esquinas siguen a su objetivo: el suelo bajo la rueda, menos el hundimiento por peso, más el
## cabeceo al acelerar/frenar y el balanceo en curva (ambos crecen con la carga, cuyo centro de gravedad es
## más alto). Con carga: resortes más blandos y menos amortiguados (oscilan más despacio y más),
## más cabeceo y balanceo. Vacío: rebota antes y se asienta.
const SUBSTEP := 1.0 / 120.0      ## paso interno fijo: estable a 30 y 60 fps
const TRACK := 2.1                ## distancia entre ruedas para el balanceo (m), como en la tractora
const PITCH_K := 0.0056           ## cabeceo por m/s² longitudinal (rad)
const ROLL_K := 0.010             ## balanceo por m/s² lateral (rad)
const PITCH_MAX := 0.07
const ROLL_MAX := 0.11
## Cabina sobre muelles neumáticos propios: ~1,35 Hz, amortiguada, con un poco más de giro que el chasis
## (CAB_GAIN) y retraso suave al seguirlo.
const CAB_W := 8.5                ## rad/s (≈ 1,35 Hz)
const CAB_ZETA := 0.5
const CAB_GAIN := 1.1

## Corners: 0 front-left, 1 front-right, 2 rear-left, 3 rear-right.
var height := 0.0                 ## body height (m, truck frame)
var pitch := 0.0                  ## rad, + = nose up
var roll := 0.0                   ## rad, + = left side up
var cab_pitch := 0.0              ## cabina: cabeceo absoluto (rad)
var cab_roll := 0.0               ## cabina: balanceo absoluto (rad)
var _cab_rate := Vector2.ZERO
var wheelbase := 3.9
var pitch_gain := 1.0
var roll_gain := 1.0
var k_front := 34.0               ## stiffness (1/s²) of the front corners
var c_front := 7.6                ## damping (1/s) of the front corners
var k_rear := 31.0
var c_rear := 7.0
## Sacudida vertical del suelo bajo las ruedas (m/s², segunda derivada de la altura): resaltos, baches y
## reductores dan valores altos; las pendientes y curvas verticales suaves, casi cero. Solo para el sonido.
var jolt := 0.0
var _g1 := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _g2 := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _x := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _v := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _target := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])

## load_k: 0 empty (cg 0.94 m) ... 1 loaded (cg 1.30 m).
func set_load(load_k: float) -> void:
	var k: float = clampf(load_k, 0.0, 1.0)
	pitch_gain = lerpf(0.90, 1.40, k)
	roll_gain = lerpf(0.85, 1.40, k)
	# Carrocería ~1,5-2 Hz: rigidez alta con amortiguado relativo (ζ) dado; la carga la ablanda y la amortigua menos.
	k_front = lerpf(90.0, 70.0, k)
	c_front = 2.0 * lerpf(0.55, 0.45, k) * sqrt(k_front)
	k_rear = lerpf(85.0, 62.0, k)
	c_rear = 2.0 * lerpf(0.55, 0.45, k) * sqrt(k_rear)

## Puts the corners on their targets at once (first frame, teleports).
func settle(ground: PackedFloat32Array, accel: Vector2, wb: float) -> void:
	wheelbase = wb
	_aim(ground, accel)
	jolt = 0.0
	for i in 4:
		_g1[i] = ground[i]
		_g2[i] = ground[i]
	for i in 4:
		_x[i] = _target[i]
		_v[i] = 0.0
	_output()
	cab_pitch = pitch * CAB_GAIN
	cab_roll = roll * CAB_GAIN
	_cab_rate = Vector2.ZERO

## ground: the road height under each corner, relative to the truck root, sag already removed (m).
## accel: body longitudinal and lateral acceleration (m/s²).
func step(dt: float, ground: PackedFloat32Array, accel: Vector2, wb: float) -> void:
	if dt <= 0.0 or not is_finite(dt) or ground.size() < 4:
		return
	wheelbase = wb
	_aim(ground, accel)
	var peak := 0.0
	for i in 4:
		peak = maxf(peak, absf(ground[i] - 2.0 * _g1[i] + _g2[i]))
		_g2[i] = _g1[i]
		_g1[i] = ground[i]
	jolt = peak / (dt * dt)
	var n: int = maxi(1, ceili(dt / SUBSTEP))
	var h: float = dt / float(n)
	for _s in n:
		for i in 4:
			var front: bool = i < 2
			var k: float = k_front if front else k_rear
			var c: float = c_front if front else c_rear
			var acc: float = k * (_target[i] - _x[i]) - c * _v[i]
			_v[i] += acc * h
			_x[i] += _v[i] * h
		_output()
		# Cabina: resorte amortiguado hacia el chasis (ganado), con su propia inercia.
		var target := Vector2(pitch, roll) * CAB_GAIN
		var acc := CAB_W * CAB_W * (target - Vector2(cab_pitch, cab_roll)) - 2.0 * CAB_ZETA * CAB_W * _cab_rate
		_cab_rate += acc * h
		cab_pitch += _cab_rate.x * h
		cab_roll += _cab_rate.y * h
	_output()

func _aim(ground: PackedFloat32Array, accel: Vector2) -> void:
	# Braking dives the nose (front corners down); turning right lifts the left side.
	var pitch_term: float = clampf(accel.x * PITCH_K * pitch_gain, -PITCH_MAX, PITCH_MAX) * wheelbase * 0.5
	var roll_term: float = clampf(accel.y * ROLL_K * roll_gain, -ROLL_MAX, ROLL_MAX) * TRACK * 0.5
	_target[0] = ground[0] + pitch_term + roll_term
	_target[1] = ground[1] + pitch_term - roll_term
	_target[2] = ground[2] - pitch_term + roll_term
	_target[3] = ground[3] - pitch_term - roll_term

func _output() -> void:
	height = (_x[0] + _x[1] + _x[2] + _x[3]) * 0.25
	var front: float = (_x[0] + _x[1]) * 0.5
	var rear: float = (_x[2] + _x[3]) * 0.5
	var left: float = (_x[0] + _x[2]) * 0.5
	var right: float = (_x[1] + _x[3]) * 0.5
	pitch = atan2(front - rear, wheelbase)
	roll = atan2(right - left, TRACK)
