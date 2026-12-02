extends RefCounted
## French Racing driving solver v4 — dynamic bicycle model (WORLD REBORN, QA 0.8.0).
##
## Body-frame state: vx (forward), vy (LEFT), r (yaw rate, + = turning left).
## Forces come from the tyres: a simplified Pacejka lateral curve per axle with static and
## dynamic load transfer, a friction circle that shares grip between drive/brake and
## cornering, aerodynamic drag and rolling resistance. Yaw comes ONLY from the tyre moment
## (a·Fyf − b·Fyr) / Iz: the node is never rotated directly from the input.
##
## Below ~4 m/s, and always in reverse, the state blends into the kinematic bicycle model
## referenced to the REAR axle (rear axle has no lateral slip). So:
##  * at 0 km/h steering moves the wheels but the car does not rotate,
##  * the car never pivots about its centre: the rear follows the front's path,
##  * reverse turns the way a real car does (front swings, rear follows).
##
## Power and drag are calibrated per car from fleet.json "targets" (0–100 km/h time and top
## speed) by simulating this same longitudinal model, so the numbers on the spec sheet are
## the numbers the car really does (see tests/DrivingMetricsCheck.gd).
const SOLVER := "dynamic_bicycle_v4"
const G := 9.81
const RHO := 1.225
const SUBSTEP := 1.0 / 240.0
## Pacejka-like lateral curve: F = mu·Fz·sin(C·atan(B·alpha)). Peak at ~7–8 degrees.
const PAC_C := 1.45
const PAC_B_FRONT := 14.0
const PAC_B_REAR := 15.5
const REVERSE_ENGAGE_S := 0.35
const REVERSE_AFTER_STOP_S := 1.0
const REVERSE_TOP := 8.0       # m/s (29 km/h)
const STOPPED := 0.6           # m/s
const ABS_SHARE := 0.88        # brakes use at most this share of each axle's grip
const TC_SHARE := 0.92         # drive uses at most this share of the free grip
const ESC_BETA_DEG := 9.0      # body slip allowed before stability control acts
const ESC_RATE := 14.0         # m/s² of lateral correction
const ESC_YAW := 3.5           # rad/s² of yaw correction
const KIN_LOW := 1.5           # below this the model is purely kinematic (m/s)
const KIN_HIGH := 4.5          # above this the model is purely dynamic (m/s)
## Grip and rolling resistance per surface (friction multiplier, Crr).
## Circuito Bolivia (0.9.0) adds concrete, ripio (compacted gravel road), salt (salar), mud
## and ford (shallow water across the road). "gravel" stays the loose gravel TRAP.
const TRACTION := {"asphalt":1.0,"kerb":0.95,"gravel":0.55,"dirt":0.75,"grass":0.62,"sand":0.45,"water":0.15,
	"concrete":0.98,"ripio":0.78,"salt":0.86,"mud":0.58,"ford":0.62,"snow":0.52}
const ROLLING := {"asphalt":0.015,"kerb":0.025,"gravel":0.32,"dirt":0.05,"grass":0.07,"sand":0.25,"water":0.6,
	"concrete":0.016,"ripio":0.035,"salt":0.03,"mud":0.11,"ford":0.30,"snow":0.07}
## Surfaces that behave as pavement (no off-road skill scaling).
const PAVED := ["asphalt", "kerb", "concrete", "water"]

# ---------------------------------------------------------------- state
var position := Vector3.ZERO
var velocity := Vector3.ZERO        ## world velocity (derived; y is managed by the adapter)
var heading: float = 0.0
var vx: float = 0.0
var explicit_gear := false
var vy: float = 0.0
var yaw_rate: float = 0.0
## Front wheel angle for visuals/HUD: positive = wheels turned RIGHT (radians).
var wheel_angle: float = 0.0
var wheel_spin_f: float = 0.0       ## wheel rotation angles (rad), integrated from speed
var wheel_spin_r: float = 0.0
var slip: float = 0.0               ## lateral velocity of the body (m/s, + = sliding right)
var slip_front: float = 0.0         ## slip angles (rad) for diagnostics
var slip_rear: float = 0.0
var surface: String = "asphalt"
var handbrake: bool = false
var grounded: bool = true
var traveled: float = 0.0
var gear: String = "D"
var reverse_timer: float = 0.0
var ax_body: float = 0.0            ## last longitudinal acceleration (m/s²)
var ay_body: float = 0.0            ## last lateral acceleration (m/s²)
var load_front: float = 0.5
var _fy_f_prev: float = 0.0
var _fy_r_prev: float = 0.0
var _brake_was: bool = false
var _press_from_stop: bool = false
## Last values for the QA overlay.
var last_force: float = 0.0
var last_limit: float = 0.0
var last_desired_rate: float = 0.0

# ---------------------------------------------------------------- car parameters
var mass: float = 1300.0
var wheelbase: float = 2.65
var a: float = 1.30                 ## CG -> front axle (m)
var b: float = 1.35                 ## CG -> rear axle (m)
var cg_height: float = 0.48
var inertia: float = 2300.0
var mu: float = 1.30
var front_mu_k: float = 0.96        ## mild understeer by design
var rear_mu_k: float = 1.03
var drive: String = "rwd"
var power: float = 250000.0         ## W
var cda: float = 0.72               ## m²
var brake_g: float = 1.25           ## brake system capacity (g), grip permitting
var steer_k: float = 1.0
var steer_rate_k: float = 1.0
var slide_k: float = 1.0
var offroad_k: float = 1.0
var stability_k: float = 1.0
var sensitivity: float = 1.0        ## player setting (0.8 / 1.0 / 1.2): lock and rate
## Racing FS arcade turn-in (1/s; 0 = pure physics, the solver default used by the physics
## tests). With grip only (no handbrake, no drift) the yaw rate is pulled toward the rate the
## front wheels ask for, capped by the grip, so the car answers the steering in ~0.2-0.3 s
## instead of ~1 s at rally speeds. The race sets ARCADE_YAW_ASSIST for the player.
var yaw_assist: float = 0.0
const ARCADE_YAW_ASSIST := 9.0
## Weather grip for the whole race (1.0 dry; rain, storm and snow lower it). Set once by
## the race environment; it scales the surface traction, never the steering geometry.
var weather_grip: float = 1.0
var top_target: float = 69.0        ## m/s
var t100_target: float = 5.0
var lock_max: float = 0.56          ## full-lock wheel angle at walking pace (rad)
var nitro_power_k: float = 0.32
## ---- heavy-vehicle layer (Ruta de Carga): all OFF by default so car tests are unchanged.
var rack_in: float = 2.4            ## steering rack rate toward the input (rad/s)
var rack_out: float = 4.0           ## steering rack rate back to centre (rad/s)
var speed_lock_k: float = 0.0       ## share of the lock removed at highway speed (0..1)
var brake_ref_mass: float = 0.0     ## mass the brakes are sized for (kg); 0 = brakes scale with the mass
var engine_brake_w: float = 0.0     ## retarder power at rated rpm and level 2 (W); 0 = none
## Freno motor por niveles (contrato CONDUCCIÓN/SONIDO): 0 apagado, 1 bajo, 2 alto. Es independiente del
## pedal de freno. `engine_brake_effort` (0..1) es el esfuerzo real del retardador en el último paso.
var engine_brake_level: int = 0
var engine_brake_effort: float = 0.0
## Capa de vehículo pesado (Ruta de Carga): frenos de aire con retardo de aplicación y freno de mano como
## detención definitiva (frena fuerte sin bloquear las traseras y deja el camión inmóvil).
var heavy: bool = false
## Inercia equivalente del tren de potencia (kg, heavy): se suma a la masa solo para la aceleración longitudinal.
var driveline_kg: float = 0.0
## Fórmula del tren de potencia de un camión pesado: 54 % de la masa de la ficha de la tractora.
static func driveline_kg_for(spec_mass: float) -> float:
	return 0.54 * spec_mass
var brake_applied: float = 0.0      ## presión de frenos de servicio tras el retardo de aire (0..1)
var track: float = 1.85             ## wheel track for lateral load transfer (m)
var load_sens: float = 0.0          ## tyre load sensitivity: grip lost at full lateral transfer (0..1)
var roll_ratio: float = 0.0         ## lateral accel · cg / (track · g): 1 = on the verge of tipping
var abs_active: bool = false        ## the brakes are cycling at the grip limit
var _abs_phase: float = 0.0
## Automated gearbox with rpm, torque curve and torque cut while shifting.
var gearbox_on: bool = false
var gear_count: int = 12
var gear_num: int = 1               ## 1..gear_count (forward)
var rpm: float = 650.0
var shift_time: float = 0.45
var shift_timer: float = 0.0
var gear_down_rpm: float = 1000.0    ## downshift rpm while accelerating (lugging limit)
var shift_count: int = 0            ## increments each time a shift starts (sound hook)
var _drive_k: float = 1.0
var _lat_k: float = 1.0
const IDLE_RPM := 650.0
const RATED_RPM := 2000.0
## Retarder share of engine_brake_w per level, and the speed below which it does nothing (~8 km/h).
const ENGINE_BRAKE_K := [0.0, 0.40, 1.0]
const ENGINE_BRAKE_MIN_V := 2.25
const ENGINE_BRAKE_CAP := 0.22      ## retarder force cap (share of weight)
## Air brakes: first-order lag of the application (~0.25 s to 90 %) and of the release.
const AIR_TAU_ON := 0.11
const AIR_TAU_OFF := 0.16
## Handbrake on a heavy vehicle: share of weight braked on the rear axle (stops it, does not lock it).
const PARK_G := 0.30
const FIRST_GEAR_V := 3.2           ## m/s at rated rpm in first gear
var wheel_radius_f: float = 0.33
var wheel_radius_r: float = 0.34
static var _calibration := {}

# ---------------------------------------------------------------- arcade layer (0.10.0)
## Arcade drift (owner request, Asphalt-like controls). OFF by default: with arcade = false the
## solver is exactly the 0.9.0 one (handbrake regression hash unchanged). With arcade = true:
##  * DERRAPE + steering above DRIFT_MIN_V starts a controlled drift in the steering direction.
##    While drifting the path is integrated kinematically: the steering sets how tight the arc
##    is (into the turn = tighter, counter-steer = wider), the body holds a drift angle and the
##    car loses a little speed (more when the arc asked for is tighter than the tyres allow).
##  * The drift holds while DERRAPE is held or while the player keeps steering into the turn.
##    Releasing both straightens the car smoothly (recover phase) back into the tyre model.
##  * Turbo is consumed by the race (TurboBank), never here.
const DRIFT_MIN_V := 11.0          ## m/s (40 km/h) to start a drift
const DRIFT_EXIT_V := 6.5          ## below this a drift ends
const DRIFT_R_MIN := 12.5          ## tightest arc at full steer into the turn (m)
const DRIFT_LAT_K := 1.35          ## lateral capacity of a drift vs the tyre grip (arcade)
const DRIFT_ANGLE_MIN := 17.0      ## body angle (deg) when counter-steering
const DRIFT_ANGLE_MAX := 34.0      ## body angle (deg) at full steer into the turn
const DRIFT_SCRUB := 1.1           ## m/s² speed lost to the slide itself
const DRIFT_BRAKE := 9.0           ## m/s² extra when the arc asked for is too tight
var arcade: bool = false
var drift_state: int = 0           ## 0 grip, 1 drifting, 2 straightening
var drift_dir: int = 0             ## +1 drifting into a RIGHT turn, -1 left
var drift_beta: float = 0.0        ## body slip (rad), + = velocity to the LEFT of the nose
var drift_time: float = 0.0        ## seconds in the current drift
var drift_kappa: float = 0.0       ## path curvature now (1/m, signed + = left)
var _drift_psi: float = 0.0        ## direction of travel (rad, same convention as heading)
## Road-following help for drifts (set by the race each frame): signed curvature (+ left) of
## the arc that leads back to the racing line ahead, and how much of it to use (0..1). With
## steering INTO the drift the path leans toward that arc; counter-steer still opens it.
var drift_assist_k: float = 0.0
var drift_assist: float = 0.0
## Speed the corner ahead allows in a drift (set by the race; INF = no help). A drift above
## it scrubs speed on its own, so a drift started too fast still makes the corner.
var drift_speed_cap: float = INF
var _drift_release_t: float = 0.0

func drifting() -> bool: return drift_state == 1

## Contact with a barrier or a rival ends a drift at once (the impulse already changed vx/vy).
func end_drift() -> void:
	if drift_state == 0: return
	drift_state = 0
	drift_dir = 0
	drift_time = 0.0
	drift_beta = 0.0
	_fy_f_prev = 0.0
	_fy_r_prev = 0.0

func configure(entry: Dictionary, upgrades: Dictionary = {}) -> void:
	var p: Dictionary = entry.get("physics", {})
	var t: Dictionary = entry.get("targets", {})
	wheelbase = clampf(float(entry.get("wheelbase", wheelbase)), 2.2, 3.1)
	drive = str(p.get("drive", drive))
	mass = clampf(float(p.get("mass", mass)), 800.0, 2200.0)
	var front_share: float = {"fwd": 0.61, "awd": 0.55, "rwd": 0.52}.get(drive, 0.53)
	b = wheelbase * front_share          # rear distance grows with front weight share
	a = wheelbase - b
	cg_height = clampf(float(p.get("cg", 0.48)), 0.38, 0.68)
	inertia = mass * a * b * 1.08
	steer_k = clampf(float(p.get("steer", 1.0)), 0.9, 1.15)
	slide_k = clampf(float(p.get("slide", 1.0)), 0.8, 1.35)
	offroad_k = clampf(float(p.get("offroad", 1.0)), 0.6, 1.7)
	var grip_k: float = clampf(float(p.get("grip", 1.0)), 0.88, 1.2)
	mu = 1.30 * grip_k
	# A loose ("slide") car gives a little rear grip away; a planted one keeps it.
	rear_mu_k = 1.03 / lerpf(1.0, slide_k, 0.35)
	top_target = float(t.get("top_kmh", 240.0)) / 3.6
	t100_target = float(t.get("t100_s", 5.0))
	# Upgrades scale the real model, never a separate arcade value.
	var f: Dictionary = upgrades if not upgrades.is_empty() else {"accel":1.0,"brake_decel":1.0,"grip":1.0,"max_speed":1.0,"steer_rate":1.0,"stability":1.0}
	mu *= float(f.get("grip", 1.0))
	brake_g = 1.25 * float(f.get("brake_decel", 1.0))
	steer_rate_k = float(f.get("steer_rate", 1.0))
	stability_k = float(f.get("stability", 1.0))
	_calibrate()
	power *= float(f.get("accel", 1.0))
	# Transmission upgrade raises the top speed: less drag for the same power.
	cda /= pow(float(f.get("max_speed", 1.0)), 3.0)

## Find power and drag area so this model reaches top_target and does 0–100 in t100_target.
## When a car cannot physically launch that fast (traction-limited), it gets the quickest
## launch its tyres allow and the report shows the measured value.
func _calibrate() -> void:
	var key: String = "%s|%.1f|%.2f|%.0f|%.3f|%.3f|%.3f|%.3f" % [drive, top_target, t100_target, mass, mu, wheelbase, cg_height, rear_mu_k]
	if _calibration.has(key):
		power = _calibration[key][0]
		cda = _calibration[key][1]
		return
	var lo: float = 40000.0
	var hi: float = 1500000.0
	power = hi
	cda = _cda_for(power)
	var goal: float = maxf(t100_target, launch_time(27.78) * 1.03)
	for i: int in 40:
		power = sqrt(lo * hi)
		cda = _cda_for(power)
		if launch_time(27.78) > goal: lo = power
		else: hi = power
	power = sqrt(lo * hi)
	cda = _cda_for(power)
	_calibration[key] = [power, cda]

func _cda_for(p: float) -> float:
	var v: float = top_target
	var spare: float = p * 0.97 - ROLLING["asphalt"] * mass * G * v
	return clampf(spare / (0.5 * RHO * v * v * v), 0.18, 2.5)

## Straight-line full-throttle launch on flat asphalt using the same axle limits as step().
func launch_time(to_speed: float) -> float:
	var v: float = 0.0
	var t: float = 0.0
	var acc: float = 0.0
	var h: float = 0.005
	while v < to_speed and t < 30.0:
		var fz_f: float = clampf(mass * G * b / wheelbase - mass * acc * cg_height / wheelbase, 0.12 * mass * G, 0.88 * mass * G)
		var fz_r: float = mass * G - fz_f
		var room_f: float = mu * front_mu_k * fz_f * TC_SHARE
		var room_r: float = mu * rear_mu_k * fz_r * TC_SHARE
		var fx: Vector2 = _axle_drive(power / maxf(v, 4.0), room_f, room_r)
		acc = (fx.x + fx.y - 0.5 * RHO * cda * v * v - ROLLING["asphalt"] * mass * G) / mass
		v += acc * h
		t += h
	return t

## Drive force split per layout and limited per axle: Vector2(front, rear).
func _axle_drive(drive_force: float, room_f: float, room_r: float) -> Vector2:
	match drive:
		"fwd": return Vector2(clampf(drive_force, -room_f, room_f), 0.0)
		"awd": return Vector2(clampf(drive_force * 0.42, -room_f, room_f), clampf(drive_force * 0.58, -room_r, room_r))
		_: return Vector2(0.0, clampf(drive_force, -room_r, room_r))

func reset(at: Vector3, forward_dir: Vector3, speed_ms: float = 0.0) -> void:
	position = at
	heading = atan2(-forward_dir.x, -forward_dir.z)
	vx = speed_ms
	vy = 0.0
	yaw_rate = 0.0
	wheel_angle = 0.0
	gear = "D"
	reverse_timer = 0.0
	_brake_was = false
	_press_from_stop = false
	ax_body = 0.0
	ay_body = 0.0
	drift_state = 0
	drift_dir = 0
	drift_beta = 0.0
	drift_time = 0.0
	drift_kappa = 0.0
	brake_applied = 0.0
	engine_brake_effort = 0.0
	_sync_velocity()

## Desaceleración máxima que el freno de servicio puede dar con la carga actual (m/s²): frenos
## dimensionados para el peso de referencia, limitados por el agarre.
func brake_decel_limit() -> float:
	var ref: float = brake_ref_mass if brake_ref_mass > 0.0 else mass
	return minf(brake_g * ref * G / maxf(mass, 1.0), 0.85 * mu * G)

func forward() -> Vector3: return Vector3(-sin(heading), 0, -cos(heading))
func right() -> Vector3: return Vector3(cos(heading), 0, -sin(heading))
func speed() -> float: return vx

func traction_of(name: String) -> float:
	var t: float = float(TRACTION.get(name, 0.7))
	if name not in PAVED: t = minf(1.0, t * lerpf(1.0, offroad_k, 0.5))
	return t * weather_grip

## Full-lock front wheel angle at speed v: geometric lock at parking speed, and at speed a
## little more than the angle that uses all the front grip, so full input is always useful
## but never a pure pivot. A physical rack limit, not a path-following assist.
func lock_at(v: float) -> float:
	var av: float = absf(v)
	var grip_angle: float = atan(wheelbase * mu * G / maxf(av * av, 1.0)) + 0.16
	var speed_k: float = 1.0 - speed_lock_k * smoothstep(6.0, 22.0, av)
	return clampf(minf(lock_max, grip_angle), 0.045, lock_max) * steer_k * sensitivity * speed_k

func _pac(alpha: float, fz: float, m: float, bcoef: float) -> float:
	return m * fz * sin(PAC_C * atan(bcoef * alpha))

## controls = (steer -1..1 [+ right], gas 0..1, brake 0..1)
func step(dt: float, controls: Vector3, park_brake: bool, stats: ArcadeCar, ground_surface: String, ground_normal: Vector3 = Vector3.UP) -> void:
	if dt <= 0.0 or not is_finite(dt): return
	surface = ground_surface
	handbrake = park_brake
	var gas: float = clampf(controls.y, 0.0, 1.0) if controls.y > 0.05 else 0.0
	var brake: float = clampf(controls.z, 0.0, 1.0) if controls.z > 0.05 else 0.0
	var steer: float = clampf(controls.x, -1.0, 1.0) if absf(controls.x) > 0.035 else 0.0
	# Arcade: park_brake is the DERRAPE button. It drifts with steering at speed, works as the
	# classic handbrake turn at low speed, and brakes (then reverses when stopped) otherwise.
	var button: bool = park_brake
	if arcade:
		_arcade_drift_logic(dt, steer, button)
		park_brake = false
		if drift_state == 0 and button:
			if absf(steer) > 0.25 and vx > 1.0 and vx <= DRIFT_MIN_V: park_brake = true
			else:
				brake = 1.0
				gas = 0.0
		handbrake = park_brake or drift_state == 1
	# ---- gear selection (explicit; never from a high-speed stop)
	if explicit_gear:
		if brake > 0.0:
			gas = 0.0
		if gear == "R":
			var pedal := gas
			gas = brake
			brake = pedal
	else:
		if brake > 0.0 and not _brake_was: _press_from_stop = absf(vx) < STOPPED
		_brake_was = brake > 0.0
		if gear == "D":
			if brake > 0.0 and gas == 0.0 and absf(vx) < STOPPED:
				reverse_timer += dt
				if reverse_timer >= (REVERSE_ENGAGE_S if _press_from_stop else REVERSE_AFTER_STOP_S): gear = "R"
			else: reverse_timer = 0.0
		elif gas > 0.0 and vx > -STOPPED:
			gear = "D"
			reverse_timer = 0.0
	if arcade:
		# The race owns the turbo (TurboBank): it may run during a drift, never while braking.
		stats.nitro_on = gear == "D" and brake == 0.0 and stats.nitro_on
	else:
		stats.nitro_on = gear == "D" and brake == 0.0 and gas > 0.0 and not park_brake and stats.nitro_on and stats.nitro > 0.5
		if stats.nitro_on: stats.nitro = maxf(0.0, stats.nitro - 24.0 * dt)
	var n: int = maxi(1, ceili(dt / SUBSTEP))
	var h: float = dt / n
	if gearbox_on: _gearbox_step(dt, gas, brake)
	_abs_phase = fposmod(_abs_phase + dt * 11.0, 1.0)
	if heavy:
		# Frenos de aire: la presión sigue al pedal con retardo; soltar el pedal también tarda, y el gas la quita.
		var tau: float = AIR_TAU_ON if brake > brake_applied else AIR_TAU_OFF
		brake_applied = lerpf(brake_applied, brake, 1.0 - exp(-dt / tau))
		if gas > 0.0: brake_applied = 0.0
	else:
		brake_applied = brake
	if arcade and drift_state != 0:
		for i: int in n:
			_drift_substep(h, steer, gas, button, stats.nitro_on, ground_normal)
		stats.speed = vx
		stats.vx = -vy
		stats.drift = clampf(-vy / 7.0, -1, 1)
		stats.scraping = 0
		return
	for i: int in n:
		_substep(h, steer, gas, brake, park_brake, stats.nitro_on, ground_normal)
	stats.speed = vx
	stats.vx = -vy
	stats.drift = clampf(-vy / 7.0, -1, 1)
	stats.scraping = 0

## Start / hold / release of the arcade drift (once per frame).
func _arcade_drift_logic(dt: float, steer: float, button: bool) -> void:
	var v_path: float = sqrt(vx * vx + vy * vy)
	match drift_state:
		0:
			if button and gear == "D" and vx > DRIFT_MIN_V and absf(steer) > 0.25 and grounded:
				drift_state = 1
				drift_dir = 1 if steer > 0.0 else -1
				drift_beta = atan2(vy, vx)
				_drift_psi = heading + drift_beta
				drift_time = 0.0
				_drift_release_t = 0.0
		1:
			drift_time += dt
			var into: float = steer * float(drift_dir)
			if button or into > 0.2: _drift_release_t = 0.0
			else: _drift_release_t += dt
			if _drift_release_t > 0.12 or v_path < DRIFT_EXIT_V or not grounded:
				drift_state = 2
		2:
			if button and absf(steer) > 0.25 and vx > DRIFT_MIN_V and signf(steer) == float(drift_dir):
				drift_state = 1      # re-catch the same drift
				_drift_release_t = 0.0
			elif absf(drift_beta) < 0.035:
				drift_state = 0
				drift_dir = 0
				drift_time = 0.0
				drift_beta = 0.0
				_fy_f_prev = 0.0
				_fy_r_prev = 0.0
				yaw_rate = v_path * drift_kappa

## Kinematic drift: path direction, path speed and body angle (arcade, used only in drift).
func _drift_substep(h: float, steer: float, gas: float, button: bool, nitro: bool, ground_normal: Vector3) -> void:
	var traction: float = traction_of(surface)
	var v: float = sqrt(vx * vx + vy * vy)
	# Low-grip surfaces cost less in a drift than in grip driving (arcade): sqrt of traction.
	var a_lat: float = DRIFT_LAT_K * mu * sqrt(traction) * G
	var k_want: float
	var beta_t: float
	if drift_state == 1:
		var into: float = clampf(steer * float(drift_dir), -1.0, 1.0)
		var tight: float = clampf(0.35 + 0.65 * into, 0.0, 1.0)
		k_want = tight / DRIFT_R_MIN
		# Assist: steering into the drift follows the corner (curvature toward the line ahead,
		# in the drift's own direction only); counter-steer is never overridden.
		var road_k: float = drift_assist_k * -float(drift_dir)     # >0 when the road turns our way
		if drift_assist > 0.0:
			# Touch arrows are binary: with the assist the arc follows the corner, steering into
			# the drift tightens it a little (+12 %), no steering holds it, counter-steer opens it.
			var follow: float = clampf(road_k, 0.0, 1.0 / DRIFT_R_MIN)
			var shaped: float = follow * (1.0 + 0.12 * into) if into >= 0.0 else follow * (1.0 + 0.75 * into)
			k_want = lerpf(k_want, clampf(shaped, 0.0, 1.0 / DRIFT_R_MIN), drift_assist)
		beta_t = float(drift_dir) * deg_to_rad(lerpf(DRIFT_ANGLE_MIN, DRIFT_ANGLE_MAX, tight))
	else:
		# Straightening: the arc follows the steering as a gripping car would.
		k_want = absf(tan(steer * lock_at(v))) / wheelbase
		beta_t = 0.0
	var k: float = minf(k_want, a_lat / maxf(v * v, 1.0))
	var turn_sign: float = -float(drift_dir) if drift_state == 1 else -signf(steer)
	drift_kappa = turn_sign * k
	# Speed along the path: engine (part of it spins the rears), drag, slide scrub, and the
	# extra scrub that lets a held DERRAPE slow the car down into a hairpin.
	var p: float = power * (1.0 + (nitro_power_k if nitro else 0.0))
	var drive_a: float = gas * p / (mass * maxf(v, 4.0)) * (0.78 if drift_state == 1 else 0.92)
	drive_a = minf(drive_a, mu * traction * G * 0.8)
	var crr: float = float(ROLLING.get(surface, 0.05))
	var resist_a: float = (0.5 * RHO * cda * v * v + crr * mass * G) / mass
	var scrub: float = DRIFT_SCRUB * absf(sin(drift_beta)) * 2.0 if drift_state == 1 else 0.0
	if drift_state == 1:
		# Asking for a tighter arc than the tyres allow scrubs speed (more with DERRAPE held).
		scrub += DRIFT_BRAKE * (1.0 if button else 0.6) * clampf(3.0 * ((k_want - k) / maxf(k_want, 0.0001) - 0.08), 0.0, 1.0)
	if drift_state == 1 and v > drift_speed_cap:
		scrub += minf(12.0, (v - drift_speed_cap) * 2.5)
	var vel_dir := Vector3(-sin(_drift_psi), 0.0, -cos(_drift_psi))
	var gvec: Vector3 = (Vector3.DOWN * G).slide(ground_normal.normalized())
	var acc: float = drive_a - resist_a - scrub + gvec.dot(vel_dir)
	v = maxf(0.0, v + acc * h)
	# Body angle eases toward its target (quick catch on entry, smooth exit).
	var rate: float = 2.8 if drift_state == 1 else 2.4
	drift_beta = move_toward(drift_beta, beta_t, rate * h)
	var old_heading: float = heading
	_drift_psi = wrapf(_drift_psi + v * drift_kappa * h, -PI, PI)
	heading = wrapf(_drift_psi - drift_beta, -PI, PI)
	yaw_rate = wrapf(heading - old_heading, -PI, PI) / h
	var old_vx: float = vx
	vx = v * cos(drift_beta)
	vy = v * sin(drift_beta)
	ax_body = (vx - old_vx) / h
	ay_body = v * v * drift_kappa
	# Front wheels counter-steer along the slide; a little of the player's input shows.
	var wheel_t: float = clampf(-drift_beta * 0.75 + steer * 0.12, -lock_max, lock_max)
	wheel_angle = move_toward(wheel_angle, wheel_t, 3.0 * h)
	wheel_spin_f = wrapf(wheel_spin_f - v / wheel_radius_f * h, -TAU, TAU)
	wheel_spin_r = wrapf(wheel_spin_r - v * 1.15 / wheel_radius_r * h, -TAU, TAU)
	slip = -vy
	slip_front = 0.0
	slip_rear = drift_beta
	last_limit = mu * traction * G
	_sync_velocity()
	position += Vector3(velocity.x, 0.0, velocity.z) * h

## Fuerza del retardador (N) en el nivel elegido: proporcional a las rpm y sin efecto por debajo de ~8 km/h.
func _engine_brake_force(v_abs: float) -> float:
	var level_k: float = ENGINE_BRAKE_K[clampi(engine_brake_level, 0, ENGINE_BRAKE_K.size() - 1)]
	if level_k <= 0.0 or engine_brake_w <= 0.0: return 0.0
	var gate: float = smoothstep(ENGINE_BRAKE_MIN_V, ENGINE_BRAKE_MIN_V + 0.75, v_abs)
	var rpm_k: float = clampf(rpm / RATED_RPM, 0.3, 1.1)
	return minf(engine_brake_w * level_k * rpm_k * gate / maxf(v_abs, 5.0), ENGINE_BRAKE_CAP * mass * G)

func _substep(h: float, steer: float, gas: float, brake: float, park_brake: bool, nitro: bool, ground_normal: Vector3) -> void:
	# Heavy vehicles: the handbrake is a stop (no slide, no yaw-rate limit), cars keep the arcade slide.
	var slide_ok: bool = park_brake and not heavy
	var traction: float = traction_of(surface)
	# ---- steering rack: toward the input, faster back to centre (self-aligning)
	var target: float = steer * lock_at(vx)
	var returning: bool = absf(target) < absf(wheel_angle) - 0.0005 or (wheel_angle != 0.0 and signf(target) != signf(wheel_angle))
	var rate: float = rack_out if returning else rack_in
	rate *= steer_rate_k * lerpf(1.0, sensitivity, 0.7) * steer_k
	wheel_angle = move_toward(wheel_angle, target, rate * h)
	var delta: float = -wheel_angle                     # + = wheels turned left
	var v_abs: float = absf(vx)
	# ---- loads with longitudinal transfer (from the previous substep)
	var fz_f: float = clampf(mass * G * b / wheelbase - mass * ax_body * cg_height / wheelbase, 0.12 * mass * G, 0.88 * mass * G)
	var fz_r: float = mass * G - fz_f
	load_front = fz_f / (mass * G)
	var mu_f: float = mu * traction * front_mu_k
	var mu_r: float = mu * traction * rear_mu_k
	# ---- longitudinal tyre forces (drive / brake), split per axle
	var fx_f: float = 0.0
	var fx_r: float = 0.0
	var drive_force: float = 0.0
	if gear == "D":
		if gas > 0.0 and brake == 0.0:
			var p: float = power * (1.0 + (nitro_power_k if nitro else 0.0))
			drive_force = gas * p / maxf(v_abs, 4.0) * (_drive_k if gearbox_on else 1.0)
			# Rolling backwards with GAS: the gear engages like a normal pull-away (the driveline force at
			# the 4 m/s floor), not an instant full brake force; the drive limiter below caps it by grip.
		var sign_v: float = signf(vx) if v_abs > 0.05 else 1.0
		var bapp: float = brake_applied if heavy else brake
		if bapp > 0.0:
			# ABS: each axle keeps a margin of its grip so the car still steers while braking.
			# Brake force comes from the brake torque the system was sized for (brake_ref_mass), so
			# a loaded combination stops longer than an empty one; the ABS grip cap still applies.
			var bf: float = bapp * brake_g * (brake_ref_mass if brake_ref_mass > 0.0 else mass) * G
			var cap_bf: float = ABS_SHARE * mu_f * fz_f
			var cap_br: float = ABS_SHARE * 0.9 * mu_r * fz_r
			abs_active = bf * 0.64 > cap_bf or bf * 0.36 > cap_br
			fx_f -= sign_v * minf(bf * 0.64, cap_bf)
			fx_r -= sign_v * minf(bf * 0.36, cap_br)
		else:
			abs_active = false
		# Retarder: chosen level only (the service pedal does not add to it); off with gas, at low
		# speed, in a gear change (torque cut) or with the handbrake on.
		var eb: float = 0.0
		if gas == 0.0 and not park_brake and shift_timer <= 0.0:
			eb = _engine_brake_force(v_abs)
		fx_r -= sign_v * eb
		engine_brake_effort = clampf(eb / (ENGINE_BRAKE_CAP * mass * G), 0.0, 1.0)
	else:
		engine_brake_effort = 0.0
		# Reverse gear: FRENO is the reverse pedal, GAS brakes the reverse motion.
		if brake > 0.0 and vx > -REVERSE_TOP:
			drive_force = -brake * mass * 4.5 * lerpf(1.0, traction, 0.5)
		if gas > 0.0 and vx < 0.0:
			var bf2: float = gas * brake_g * mass * G
			fx_f += minf(bf2 * 0.64, mu_f * fz_f)
			fx_r += minf(bf2 * 0.36, mu_r * fz_r)
	# Traction control: the driven axle gets only the grip the cornering force leaves free.
	var room_f: float = sqrt(maxf(0.0, pow(mu_f * fz_f, 2.0) - _fy_f_prev * _fy_f_prev)) * (0.99 if nitro else TC_SHARE)
	var room_r: float = sqrt(maxf(0.0, pow(mu_r * fz_r, 2.0) - _fy_r_prev * _fy_r_prev)) * (0.99 if nitro else TC_SHARE)
	var axle: Vector2 = _axle_drive(drive_force, room_f, room_r)
	fx_f += axle.x
	fx_r += axle.y
	if park_brake and heavy:
		# Handbrake on a truck: rear brakes hold hard without locking, so it stays on its path and keeps
		# its side grip (friction circle shared with the drive axle force).
		var room_p: float = maxf(0.0, ABS_SHARE * mu_r * fz_r - absf(fx_r))
		if v_abs > 0.05: fx_r -= signf(vx) * minf(PARK_G * mass * G, room_p)
	elif park_brake:
		# Rear wheels locked: they slide (longitudinal) and lose most of their side grip.
		var lock_force: float = mu_r * fz_r * 0.55
		fx_r = -signf(vx) * minf(lock_force, absf(vx) * mass / h * 0.5) if v_abs > 0.05 else 0.0
		mu_r *= 0.58 / lerpf(1.0, slide_k, 0.5)
	# ---- lateral tyre forces with the friction circle
	var fy_f: float = 0.0
	var fy_r: float = 0.0
	if v_abs > 0.5:
		var alpha_f: float = atan2(vy + a * yaw_rate, v_abs) - delta * signf(vx)
		var alpha_r: float = atan2(vy - b * yaw_rate, v_abs)
		slip_front = alpha_f
		slip_rear = alpha_r
		# Front contact patch has more lateral reserve in normal cornering. The rear
		# lock, its friction circle and the complete handbrake response stay unchanged.
		# This changes tyre force and its moment; it never writes heading from input.
		# 0.9.0: the extra front reserve (0.8.1) follows the steering demand. Full lock keeps
		# the strong 0.8.1 turn-in; gentle inputs behave as in 0.8.0 (no speed scrub in
		# fast sweepers). Handbrake slides are unchanged (factor 1.0 as before).
		var demand: float = smoothstep(0.55, 0.95, absf(steer))
		var dfz: float = mass * absf(ay_body) * cg_height / track
		var lat_k_f: float = 1.0 - load_sens * pow(clampf(dfz / maxf(fz_f, 1.0), 0.0, 1.0), 2.0)
		var lat_k_r: float = 1.0 - load_sens * pow(clampf(dfz / maxf(fz_r, 1.0), 0.0, 1.0), 2.0)
		var mu_r_lat: float = mu_r * lat_k_r
		_lat_k = minf(lat_k_f, lat_k_r)
		var lateral_mu_f: float = mu_f * lat_k_f * (1.0 if slide_ok else lerpf(1.0, lerpf(1.14, 1.05, smoothstep(35.0, 65.0, v_abs)), demand))
		var cap_f: float = sqrt(maxf(0.0, pow(lateral_mu_f * fz_f, 2.0) - fx_f * fx_f))
		var cap_r: float = sqrt(maxf(0.0, pow(mu_r_lat * fz_r, 2.0) - fx_r * fx_r))
		fy_f = -_pac(alpha_f, fz_f, lateral_mu_f, PAC_B_FRONT)
		fy_r = -_pac(alpha_r, fz_r, mu_r_lat, PAC_B_REAR)
		fy_f = clampf(fy_f, -cap_f, cap_f)
		fy_r = clampf(fy_r, -cap_r, cap_r)
	_fy_f_prev = fy_f
	_fy_r_prev = fy_r
	# ---- resistances and gravity (grade and banking) in the body frame
	var crr: float = float(ROLLING.get(surface, 0.05))
	if surface not in PAVED or surface == "water": crr /= lerpf(1.0, offroad_k, 0.6)
	# Arcade (auto-acceleration): a gravel trap slows the car hard but never traps it.
	if arcade and crr > 0.12: crr = 0.12
	var resist: float = 0.5 * RHO * cda * vx * absf(vx) + crr * mass * G * clampf(vx / 0.3, -1.0, 1.0)
	var f3: Vector3 = forward()
	var l3: Vector3 = -right()
	var gvec: Vector3 = (Vector3.DOWN * G).slide(ground_normal.normalized()) if grounded else Vector3.ZERO
	var g_long: float = gvec.dot(f3)
	var g_lat: float = gvec.dot(l3)
	# Hill hold: stopped with FRENO, or stopped with no pedal at all, the car does not roll.
	var holding: bool = (gear == "D" and brake > 0.0 and v_abs < STOPPED) or (gas == 0.0 and brake == 0.0 and v_abs < 0.3 and not park_brake)
	# A heavy truck with the handbrake on and stopped is held completely, even on a slope.
	var parked: bool = heavy and park_brake and v_abs < STOPPED
	if holding or parked: g_long = 0.0
	if parked: g_lat = 0.0
	if not grounded:
		fx_f = 0.0; fx_r = 0.0; fy_f = 0.0; fy_r = 0.0; g_lat = 0.0
	var cd: float = cos(delta)
	var sd: float = sin(delta)
	var fx_total: float = fx_f * cd - fy_f * sd + fx_r - resist
	var fy_total: float = fy_f * cd + fx_f * sd + fy_r
	ax_body = fx_total / (mass + driveline_kg) + g_long
	ay_body = fy_total / mass + g_lat
	roll_ratio = ay_body * cg_height / (track * G)
	var yaw_acc: float = (a * (fy_f * cd + fx_f * sd) - b * fy_r) / inertia
	# ---- integrate the dynamic state
	var vx_n: float = vx + (ax_body + vy * yaw_rate) * h
	var vy_n: float = vy + (ay_body - vx * yaw_rate) * h
	var r_n: float = yaw_rate + yaw_acc * h
	# Brakes stop at zero; they never push the car backwards.
	var stopping: bool = (gear == "D" and brake > 0.0) or (heavy and park_brake)
	if stopping and signf(vx_n) != signf(vx) and v_abs > 0.0: vx_n = 0.0
	if holding and absf(vx_n) < 0.05: vx_n = 0.0
	if parked:
		vy_n = 0.0
		r_n = 0.0
		if absf(vx_n) < 0.05: vx_n = 0.0
	if gear == "R" and gas > 0.0 and vx < 0.0 and vx_n > 0.0: vx_n = 0.0
	# Stability: yaw rate stays within what the tyres can hold (+30 %), unless the player
	# is deliberately sliding with the handbrake. Suspension upgrade tightens it.
	if not slide_ok and v_abs > 6.0:
		var r_max: float = mu * traction * _lat_k * G / v_abs * (1.30 / clampf(stability_k, 1.0, 1.5)) * slide_k
		if absf(r_n) > r_max: r_n = move_toward(r_n, signf(r_n) * r_max, 6.0 * h)
	# Stability control on body slip: beyond the limit the car is eased back (brake-based ESC
	# in a real car). The handbrake raises the limit so drifts are possible and controlled.
	if absf(vx_n) > 5.0 and vx_n > 0.0:
		var beta_lim: float = deg_to_rad(32.0 if slide_ok else ESC_BETA_DEG) * lerpf(1.0, slide_k, 0.8) / clampf(stability_k, 1.0, 1.5)
		var beta: float = atan2(vy_n, vx_n)
		if absf(beta) > beta_lim:
			var vy_t: float = tan(signf(beta) * beta_lim) * vx_n
			vy_n = move_toward(vy_n, vy_t, ESC_RATE * h)
			# ...and the yaw rate is brought back toward the path the front tyres want.
			var r_t: float = vx_n * tan(delta) / wheelbase
			r_n = move_toward(r_n, clampf(r_t, -absf(r_n), absf(r_n)), ESC_YAW * h)
	# ---- Racing FS arcade turn-in (see yaw_assist). Never with the handbrake or in the air.
	if yaw_assist > 0.0 and not park_brake and grounded and vx_n > 3.0:
		# Same ceiling as the stability limit above, so the assist never turns harder than
		# the tyres allow, and it only ever speeds the turn-in up: when the physics already
		# turns tighter in the same direction, its rate is kept.
		var r_cap: float = mu * traction * G / maxf(vx_n, 1.0) * 1.30
		var r_t2: float = clampf(vx_n * tan(delta) / wheelbase, -r_cap, r_cap)
		if not (signf(r_t2) == signf(r_n) and absf(r_n) >= absf(r_t2)):
			r_n = lerpf(r_n, r_t2, 1.0 - exp(-yaw_assist * h))
	# ---- kinematic blend at low speed and in reverse (rear axle without side slip)
	var w: float = clampf((v_abs - KIN_LOW) / (KIN_HIGH - KIN_LOW), 0.0, 1.0)
	if vx_n < 0.0: w = 0.0
	if w < 1.0:
		var r_kin: float = vx_n * tan(delta) / wheelbase
		var vy_kin: float = r_kin * b
		vy_n = lerpf(vy_kin, vy_n, w)
		r_n = lerpf(r_kin, r_n, w)
	vx = vx_n
	vy = vy_n
	yaw_rate = r_n
	heading = wrapf(heading + yaw_rate * h, -PI, PI)
	# Wheel spin: front/rear roll with their contact-patch speed (locked rears don't).
	var front_speed: float = vx * cos(delta) + (vy + a * yaw_rate) * sin(delta)
	var abs_k: float = 1.0 - (0.07 * (0.5 + 0.5 * sin(_abs_phase * TAU)) if abs_active else 0.0)
	wheel_spin_f = wrapf(wheel_spin_f - front_speed / wheel_radius_f * h * abs_k, -TAU, TAU)
	if not park_brake: wheel_spin_r = wrapf(wheel_spin_r - vx / wheel_radius_r * h * abs_k, -TAU, TAU)
	slip = -vy
	last_force = fx_total
	last_limit = mu * traction * G
	last_desired_rate = vx * tan(delta) / wheelbase
	_sync_velocity()
	position += Vector3(velocity.x, 0.0, velocity.z) * h

## Normalised power at an engine speed (1 at the rated 1700-1950 rpm plateau).
static func power_curve(r: float) -> float:
	if r < 1000.0: return lerpf(0.55, 0.82, clampf((r - 600.0) / 400.0, 0.0, 1.0))
	if r <= 1900.0: return lerpf(0.82, 1.0, (r - 1000.0) / 900.0)
	return lerpf(1.0, 0.80, clampf((r - 1900.0) / 300.0, 0.0, 1.0))

## Speed (m/s) at which gear i (1-based) reaches the rated rpm: geometric ladder up to the top speed.
func gear_speed(i: int) -> float:
	var top: float = maxf(top_target, 12.0)
	if gear_count <= 1: return top
	return FIRST_GEAR_V * pow(top / FIRST_GEAR_V, float(i - 1) / float(gear_count - 1))

## Automatic gearbox, once per frame: rpm from the wheels, shifts with a torque cut.
func _gearbox_step(dt: float, gas: float, brake: float) -> void:
	var v: float = absf(vx)
	if gear == "R":
		gear_num = 1
		shift_timer = 0.0
		rpm = lerpf(rpm, IDLE_RPM + minf(v, REVERSE_TOP) * 75.0 + 260.0 * maxf(gas, brake), minf(dt * 6.0, 1.0))
		_drive_k = power_curve(maxf(rpm, 1300.0))
		return
	var vg: float = gear_speed(gear_num)
	var target: float = RATED_RPM * v / vg
	if target < IDLE_RPM:
		target = IDLE_RPM + (RATED_RPM * 0.55 * gas if v < 0.7 * FIRST_GEAR_V and gear_num == 1 else 0.0)
	rpm = lerpf(rpm, clampf(target, IDLE_RPM, 2250.0), minf(dt * 10.0, 1.0))
	# With the retarder on, the box keeps the rpm high (the retarder works better there): it drops a gear sooner.
	var retarder: bool = engine_brake_level > 0 and gas <= 0.15 and engine_brake_w > 0.0
	if shift_timer > 0.0:
		shift_timer = maxf(0.0, shift_timer - dt)
	elif gas > 0.15 and rpm > 1880.0 and gear_num < gear_count:
		gear_num += 1
		shift_timer = shift_time * lerpf(0.4, 1.0, clampf(float(gear_num - 2) / float(maxi(gear_count - 3, 1)), 0.0, 1.0))
		shift_count += 1
	elif gear_num > 1 and (rpm < (gear_down_rpm if gas > 0.15 else (1450.0 if retarder else 880.0))):
		gear_num -= 1
		shift_timer = shift_time * 0.45
		shift_count += 1
	if v < 0.5 and gas == 0.0:
		gear_num = 1
	# Clutch slip at launch keeps the engine in its torque band.
	var eff: float = maxf(rpm, 1350.0) if gear_num == 1 and v < 0.6 * FIRST_GEAR_V else rpm
	# Torque cut while shifting: complete in the high gears, partial in the low ones (launch).
	var cut: float = lerpf(0.30, 0.0, clampf(float(gear_num - 3) / 4.0, 0.0, 1.0))
	_drive_k = cut * power_curve(eff) if shift_timer > 0.0 else power_curve(eff)

## Steering input shaper for a heavy vehicle: `current` follows `target` at a rate that falls with
## speed (about 2 s lock to lock parked, 3 s at highway speed with the keyboard), returns to centre
## faster and self-centres harder when rolling. A touch wheel (analog) follows the finger.
func shape_steer(current: float, target: float, dt: float, touching: bool = false) -> float:
	var speed_k: float = smoothstep(2.0, 24.0, absf(vx))
	var centering: bool = target * current >= 0.0 and absf(target) < absf(current)
	var rate: float = lerpf(1.60, 2.4, speed_k) if centering else lerpf(1.05, 0.62, speed_k)
	if touching: rate = 7.0
	elif absf(target) > 0.001 and absf(target) < 0.999: rate *= 2.5
	return move_toward(current, target, dt * rate)

func _sync_velocity() -> void:
	var f: Vector3 = forward()
	var l: Vector3 = -right()
	var y_keep: float = velocity.y
	velocity = f * vx + l * vy
	velocity.y = y_keep

## Instantaneous turning centre (world) for tests: the point with zero velocity.
func turn_center() -> Vector3:
	if absf(yaw_rate) < 0.0001: return Vector3.INF
	# v = v_cg + r × p (2D): zero at p = (-vy/r, vx/r) in body coords (forward, left).
	var p_f: float = -vy / yaw_rate
	var p_l: float = vx / yaw_rate
	return position + forward() * p_f - right() * p_l

## Velocity of a body point (forward, left offsets) in the body frame.
func point_velocity(fwd_off: float, left_off: float) -> Vector2:
	return Vector2(vx - yaw_rate * left_off, vy + yaw_rate * fwd_off)

## Barrier/car contact impulse. normal: world, pointing out of the obstacle.
## contact: world point of contact (defaults to the centre). Returns the impact speed.
func respond(normal: Vector3, restitution: float = 0.18, contact: Vector3 = Vector3.INF, friction: float = 0.35, other_velocity: Vector3 = Vector3.ZERO, other_mass: float = INF) -> float:
	var f: Vector3 = forward()
	var l: Vector3 = -right()
	var n2 := Vector2(normal.dot(f), normal.dot(l))
	if n2.length_squared() < 0.000001: return 0.0
	n2 = n2.normalized()
	var rc := Vector2.ZERO
	if contact != Vector3.INF:
		var d: Vector3 = contact - position
		rc = Vector2(d.dot(f), d.dot(l))
	# Velocity of the contact point RELATIVE to the obstacle (a barrier is still; a rival moves).
	var vc: Vector2 = point_velocity(rc.x, rc.y) - Vector2(other_velocity.dot(f), other_velocity.dot(l))
	var vn: float = vc.dot(n2)
	if vn >= 0.0: return 0.0
	var inv_other: float = 0.0 if other_mass == INF else 1.0 / other_mass
	var rn: float = rc.x * n2.y - rc.y * n2.x
	var jn: float = -(1.0 + restitution) * vn / (1.0 / mass + inv_other + rn * rn / inertia)
	var t2 := Vector2(-n2.y, n2.x)
	var vt: float = vc.dot(t2)
	var rt: float = rc.x * t2.y - rc.y * t2.x
	var jt: float = clampf(-vt / (1.0 / mass + inv_other + rt * rt / inertia), -friction * jn, friction * jn)
	var j: Vector2 = n2 * jn + t2 * jt
	vx += j.x / mass
	vy += j.y / mass
	yaw_rate += (rc.x * j.y - rc.y * j.x) / inertia
	if drift_state != 0:
		# A glancing contact in a drift: the slide continues along the new velocity.
		if vx < 2.0: end_drift()
		else:
			drift_beta = clampf(atan2(vy, vx), -0.8, 0.8)
			_drift_psi = wrapf(heading + atan2(vy, vx), -PI, PI)
	_sync_velocity()
	return -vn
