extends SceneTree
## Física pesada: frenado según la carga, tiempo de volante, articulación del remolque, marcha atrás,
## transferencia lateral y caja de cambios. Determinista y sin escena.
##   godot --headless --path . --script res://games/french-truck/tests/physics_check.gd

const ManualMotion = preload("res://games/french-truck/driving/manual_motion.gd")
const TrailerYaw = preload("res://games/french-truck/driving/trailer_yaw.gd")
const BodySuspension = preload("res://games/french-truck/driving/body_suspension.gd")
const TruckCondition = preload("res://games/french-truck/driving/truck_condition.gd")
const DT := 1.0 / 60.0

var failures := 0

func _check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		push_error("PHYSICS CHECK FAILED: " + label)
	else:
		print("ok  ", label)

func _initialize() -> void:
	call_deferred("_run")

func _truck(loaded: bool) -> ManualMotion:
	var d := ManualMotion.new()
	d.wheelbase = 3.9
	var tare := 8050.0 + 7000.0
	d.mass = tare + (26000.0 if loaded else 0.0)
	d.b = d.wheelbase * 0.49
	d.a = d.wheelbase - d.b
	d.inertia = d.mass * d.a * d.b * 1.48
	d.cg_height = 1.30 if loaded else 0.94
	d.power = 310000.0
	d.cda = 6.5
	d.mu = 0.83
	d.brake_g = 0.61
	d.brake_ref_mass = 8050.0 + 21000.0
	d.engine_brake_w = 310000.0 * 0.75
	d.heavy = true
	d.driveline_kg = ManualMotion.driveline_kg_for(8050.0)   # misma fórmula que delivery.gd (tractora 8050 kg)
	d.lock_max = 0.55
	d.top_target = 88.0 / 3.6
	d.rack_in = 1.25
	d.rack_out = 2.2
	d.speed_lock_k = 0.50
	d.load_sens = 0.55
	d.gearbox_on = true
	d.gear_count = 12
	d.explicit_gear = true
	d.reset(Vector3.ZERO, Vector3(0, 0, -1), 0.0)
	return d

## Tiempo (s) para llegar a `kmh` a fondo de gas, parado, en llano.
func _launch(loaded: bool, kmh: float) -> float:
	var d := _truck(loaded)
	var car := ArcadeCar.new()
	var t := 0.0
	while d.vx < kmh / 3.6 and t < 200.0:
		d.step(DT, Vector3(0, 1, 0), false, car, "asphalt")
		t += DT
	return t

## Rueda libre a `kmh` con el freno motor en `level` (sin gas ni pedal): velocidad final y esfuerzo máximo.
func _coast(level: int, kmh: float, seconds: float, pedal: float = 0.0) -> Dictionary:
	var d := _truck(true)
	var car := ArcadeCar.new()
	d.vx = kmh / 3.6
	d._sync_velocity()
	d.engine_brake_level = level
	d.rpm = 1700.0
	var effort := 0.0
	var t := 0.0
	while t < seconds:
		d.step(DT, Vector3(0, 0, pedal), false, car, "asphalt")
		effort = maxf(effort, d.engine_brake_effort)
		t += DT
	return {"v": d.vx, "effort": effort}

## Parada con el freno de mano desde `kmh`: distancia, tiempo, giro máximo de guiñada y posición final.
func _park_stop(loaded: bool, kmh: float, slope := Vector3.UP) -> Dictionary:
	var d := _truck(loaded)
	var car := ArcadeCar.new()
	d.vx = kmh / 3.6
	d._sync_velocity()
	var start := d.position
	var t := 0.0
	var yaw_peak := 0.0
	while t < 40.0 and (absf(d.vx) > 0.05 or t < 0.5):
		d.step(DT, Vector3(0, 0, 0.62), true, car, "asphalt", slope)
		yaw_peak = maxf(yaw_peak, absf(d.yaw_rate))
		t += DT
	return {"t": t, "dist": start.distance_to(d.position), "vx": d.vx, "yaw": yaw_peak, "pos": d.position}

## Curva sostenida con el solver (volante fijo, 14 m/s): aceleración lateral medida y balanceo de la carrocería.
func _curve_roll(loaded: bool) -> Dictionary:
	var d := _truck(loaded)
	var car := ArcadeCar.new()
	d.vx = 14.0
	d._sync_velocity()
	var t := 0.0
	var ay_sum := 0.0
	var ay_n := 0
	while t < 6.0:
		d.step(DT, Vector3(0.2, 0.25, 0), false, car, "asphalt")
		if t > 4.0:
			ay_sum += d.ay_body
			ay_n += 1
		t += DT
	var ay := ay_sum / float(maxi(ay_n, 1))
	var bs := BodySuspension.new()
	bs.set_load(1.0 if loaded else 0.0)
	var ground := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	bs.settle(ground, Vector2.ZERO, 3.9)
	var peak := 0.0
	t = 0.0
	while t < 4.0:
		bs.step(DT, ground, Vector2(0.0, ay), 3.9)
		peak = maxf(peak, absf(bs.roll))
		t += DT
	return {"roll": peak, "ay": absf(ay)}

## Cabina sobre sus muelles: frenada de 1,5 s a 4 m/s² con el chasis; devuelve picos y residuo.
func _cab_motion() -> Dictionary:
	var bs := BodySuspension.new()
	bs.set_load(1.0)
	var ground := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	bs.settle(ground, Vector2.ZERO, 3.9)
	var body_peak := 0.0
	var cab_peak := 0.0
	var body_t := 0.0
	var cab_t := 0.0
	var t := 0.0
	var cab_zero := 0
	var last := 0.0
	while t < 12.0:
		bs.step(DT, ground, Vector2(-4.0, 0.0) if t < 1.5 else Vector2.ZERO, 3.9)
		if absf(bs.pitch) > body_peak:
			body_peak = absf(bs.pitch)
			body_t = t
		if absf(bs.cab_pitch) > cab_peak:
			cab_peak = absf(bs.cab_pitch)
			cab_t = t
		if t > 1.5 and absf(bs.cab_pitch) > 0.002 and last != 0.0 and signf(bs.cab_pitch) != signf(last):
			cab_zero += 1
		if absf(bs.cab_pitch) > 0.002:
			last = bs.cab_pitch
		t += DT
	return {"body": body_peak, "cab": cab_peak, "body_t": body_t, "cab_t": cab_t, "end": absf(bs.cab_pitch),
		"zeros": cab_zero, "hz": BodySuspension.CAB_W / TAU}

## Suspensión de la carrocería: cabeceo y balanceo de una frenada / curva de 1,5 s, luego soltar.
func _body(load_k: float, dt: float, ax: float, ay: float) -> Dictionary:
	var bs := BodySuspension.new()
	bs.set_load(load_k)
	var ground := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	bs.settle(ground, Vector2.ZERO, 3.9)
	var peak_pitch := 0.0
	var peak_roll := 0.0
	var crossings := 0
	var last := 0.0
	var finite := true
	var t := 0.0
	while t < 12.0:
		var acc := Vector2(ax, ay) if t < 1.5 else Vector2.ZERO
		bs.step(dt, ground, acc, 3.9)
		finite = finite and is_finite(bs.pitch) and is_finite(bs.roll) and is_finite(bs.height)
		peak_pitch = maxf(peak_pitch, absf(bs.pitch))
		peak_roll = maxf(peak_roll, absf(bs.roll))
		if t > 1.5 and absf(bs.pitch) > 0.002:
			if signf(bs.pitch) != signf(last) and last != 0.0:
				crossings += 1
			last = bs.pitch
		t += dt
	return {"pitch": peak_pitch, "roll": peak_roll, "end": absf(bs.pitch) + absf(bs.roll),
		"crossings": crossings, "finite": finite}

func _stop_distance(loaded: bool) -> float:
	var d := _truck(loaded)
	var car := ArcadeCar.new()
	d.vx = 80.0 / 3.6
	d._sync_velocity()
	var start := d.position
	var t := 0.0
	while absf(d.vx) > 0.05 and t < 30.0:
		d.step(DT, Vector3(0, 0, 1), false, car, "asphalt")
		t += DT
	return start.distance_to(d.position)

func _peak_lateral(loaded: bool) -> float:
	var d := _truck(loaded)
	var car := ArcadeCar.new()
	d.vx = 18.0
	d._sync_velocity()
	var peak := 0.0
	var smooth := 0.0
	for i in 420:
		smooth = d.shape_steer(smooth, 1.0, DT)
		d.step(DT, Vector3(smooth, 0.55 if d.vx < 18.0 else 0.2, 0), false, car, "asphalt")
		if i > 240:
			peak = maxf(peak, absf(d.ay_body))
	return peak

func _lane_change(units: int, load_k: float) -> Dictionary:
	# Tractora a 22 m/s: guiñada +0,06 rad/s 1,5 s, -0,06 rad/s 1,5 s (cambio de carril), luego recta.
	var heading := 0.0
	var pos := Vector3.ZERO
	var speed := 22.0
	var lever := 8.8
	var unit_len := 13.0
	var dyn: Array[TrailerYaw] = []
	var pins: Array[Vector3] = []
	var angles: Array[float] = []
	var fronts: Array[Vector3] = []
	for k in units:
		var t := TrailerYaw.new()
		t.load_k = load_k
		t.margin = 2.2 if k == 0 else TrailerYaw.CHAIN_MARGIN
		t.reset(0.0)
		dyn.append(t)
		angles.append(0.0)
		pins.append(Vector3(0, 0, unit_len * 0.0 + k * unit_len))
		fronts.append(Vector3.ZERO)
	# pin del primer remolque = quinta rueda (en el origen); los siguientes, detrás del anterior.
	var peak_rel := 0.0
	var peak_t := -1.0
	var peak_tractor := -1.0
	var tractor_peak := 0.0
	var late_rel := 0.0
	var finite := true
	var crossings := 0
	var last_sign := 0.0
	var total := 16.0
	var t_now := 0.0
	var pin_prev: Array[Vector3] = []
	for k in units:
		pin_prev.append(Vector3.ZERO)
	var steps := int(total / DT)
	for i in steps:
		t_now = i * DT
		var r := 0.0
		if t_now < 1.5: r = 0.06
		elif t_now < 3.0: r = -0.06
		heading += r * DT
		var fwd := Vector3(-sin(heading), 0, -cos(heading))
		pos += fwd * speed * DT
		var pin := pos
		for k in units:
			var move := pin - pin_prev[k]
			if i == 0:
				move = Vector3.ZERO
			pin_prev[k] = pin
			var ang := angles[k]
			var right_axis := Vector3(cos(ang), 0, -sin(ang))
			var fwd_axis := Vector3(-sin(ang), 0, -cos(ang))
			var front_heading := heading if k == 0 else angles[k - 1]
			dyn[k].angle = ang
			ang = dyn[k].step(DT, move.dot(right_axis), move.dot(fwd_axis), lever, front_heading)
			angles[k] = ang
			if not is_finite(ang):
				finite = false
			pin = pin - Vector3(-sin(ang), 0, -cos(ang)) * (lever + 4.2)
		var rel := wrapf(angles[0] - heading, -PI, PI)
		if absf(rel) > peak_rel:
			peak_rel = absf(rel)
			peak_t = t_now
		if absf(heading) > tractor_peak:
			tractor_peak = absf(heading)
			peak_tractor = t_now
		if t_now > 10.0:
			late_rel = maxf(late_rel, absf(wrapf(angles[units - 1] - heading, -PI, PI)))
			var sgn := signf(rel) if absf(rel) > 0.0005 else 0.0
			if sgn != 0.0 and last_sign != 0.0 and sgn != last_sign:
				crossings += 1
			if sgn != 0.0:
				last_sign = sgn
	return {"peak_rel": peak_rel, "peak_t": peak_t, "tractor_t": peak_tractor, "late": late_rel,
		"finite": finite, "crossings": crossings}

func _reverse(controlled: bool) -> Dictionary:
	var dyn := TrailerYaw.new()
	dyn.load_k = 0.6
	var heading := 0.0
	var pos := Vector3.ZERO
	var lever := 8.8
	var ang := 0.10
	dyn.reset(ang)
	var pin_prev := pos
	var peak := 0.0
	var finite := true
	for i in int(7.0 / DT):
		var rel := wrapf(ang - heading, -PI, PI)
		# Retroceso a 1,5 m/s; el conductor corrige el rumbo de la tractora hacia el remolque.
		var r := clampf(0.55 * rel, -0.12, 0.12) if controlled else 0.0
		heading += r * DT
		var fwd := Vector3(-sin(heading), 0, -cos(heading))
		pos -= fwd * 1.5 * DT
		var move := pos - pin_prev
		pin_prev = pos
		var right_axis := Vector3(cos(ang), 0, -sin(ang))
		var fwd_axis := Vector3(-sin(ang), 0, -cos(ang))
		ang = dyn.step(DT, move.dot(right_axis), move.dot(fwd_axis), lever, heading)
		finite = finite and is_finite(ang)
		peak = maxf(peak, absf(wrapf(ang - heading, -PI, PI)))
	return {"peak": peak, "final": absf(wrapf(ang - heading, -PI, PI)), "finite": finite}

func _run() -> void:
	var empty_stop := _stop_distance(false)
	var loaded_stop := _stop_distance(true)
	print("frenado 80 km/h: vacío %.1f m, cargado %.1f m" % [empty_stop, loaded_stop])
	_check(loaded_stop > empty_stop * 1.25 and loaded_stop < 160.0 and empty_stop > 25.0, "cargado frena más largo que vacío")

	var d := _truck(false)
	var car := ArcadeCar.new()
	var smooth := -1.0
	var t := 0.0
	var angle_start := 0.0
	# Tiempo de tope a tope parado con el teclado (-1 a +1) incluyendo la cremallera.
	for i in 400:
		smooth = d.shape_steer(smooth, -1.0, DT)
		d.step(DT, Vector3(smooth, 0, 0), true, car, "asphalt")
	smooth = d.shape_steer(smooth, -1.0, DT)
	angle_start = d.wheel_angle
	t = 0.0
	while d.wheel_angle < angle_start + 2.0 * d.lock_max * 0.98 and t < 8.0:
		smooth = d.shape_steer(smooth, 1.0, DT)
		d.step(DT, Vector3(smooth, 0, 0), true, car, "asphalt")
		t += DT
	print("volante tope a tope parado: %.2f s" % t)
	_check(t >= 1.5 and t <= 2.6, "tope a tope entre 1,5 y 2,6 s parado")
	# El tope de ángulo a velocidad de carretera es menor que parado.
	d.vx = 24.0
	_check(d.lock_at(24.0) < d.lock_at(1.0) * 0.7, "menos ángulo de volante a velocidad de carretera")
	# Volante táctil: sigue al dedo.
	var touch := d.shape_steer(0.0, 0.5, DT, true)
	_check(touch > 0.1, "el volante táctil responde")

	var ae := _peak_lateral(false)
	var al := _peak_lateral(true)
	print("aceleración lateral máxima: vacío %.2f, cargado %.2f m/s²" % [ae, al])
	_check(al < ae * 0.97 and ae > 1.5, "la transferencia lateral reduce el agarre cargado")

	for units in [1, 5]:
		for load_k in [0.0, 1.0]:
			var r := _lane_change(units, load_k)
			print("remolque x%d carga %.0f: rel máx %.3f rad en t=%.2f (tractora %.2f), residuo %.4f, cruces %d" % [
				units, load_k, r.peak_rel, r.peak_t, r.tractor_t, r.late, r.crossings])
			_check(r.finite, "x%d carga %.0f: sin NaN" % [units, load_k])
			_check(r.peak_rel > 0.01 and r.peak_rel < 0.5, "x%d carga %.0f: el remolque se retrasa sin plegarse" % [units, load_k])
			_check(r.late < 0.02 and r.crossings <= 4, "x%d carga %.0f: se asienta sin oscilar" % [units, load_k])
			if units == 1:
				_check(r.peak_t >= r.tractor_t - 0.05, "x1 carga %.0f: el máximo llega con retraso" % load_k)

	var free := _reverse(false)
	var steered := _reverse(true)
	print("marcha atrás sin corregir: pico %.3f; corrigiendo: pico %.3f final %.3f" % [free.peak, steered.peak, steered.final])
	_check(free.finite and steered.finite, "marcha atrás sin NaN")
	_check(free.peak < 0.84 and steered.final < 0.05, "marcha atrás con remolque: controlable")

	# Caja de cambios: sube marchas, rpm acotadas, hay corte de par al cambiar.
	var g := _truck(true)
	var shifts := 0
	var max_rpm := 0.0
	var cut := false
	for i in 60 * 40:
		g.step(DT, Vector3(0, 1, 0), false, car, "asphalt")
		max_rpm = maxf(max_rpm, g.rpm)
		if g.shift_timer > 0.0:
			cut = true
	shifts = g.shift_count
	print("caja: %d cambios, marcha %d, rpm máx %.0f, v %.1f m/s" % [shifts, g.gear_num, max_rpm, g.vx])
	_check(shifts >= 6 and g.gear_num >= 8 and max_rpm < 2300.0 and cut, "caja automática sube marchas con corte de par")
	_check(g.vx > 15.0, "el camión cargado acelera con la caja")
	_check(is_finite(g.position.x) and is_finite(g.yaw_rate), "estado finito")
	_run_heavy()
	print("PHYSICS CHECK ", "FAILED" if failures > 0 else "OK")
	quit(1 if failures > 0 else 0)

func _run_heavy() -> void:
	# Sin asistente de frenado automático: el camión nunca frena solo ante un coche (ver crash_check.gd).
	# Freno motor: sólo por nivel, nunca con el pedal; nivel 2 frena más que 1; no actúa con gas ni a poca velocidad.
	var off := _coast(0, 80.0, 6.0, 1.0)
	var low := _coast(1, 80.0, 6.0)
	var high := _coast(2, 80.0, 6.0)
	print("freno motor 80 km/h 6 s: nivel 0 %.1f, nivel 1 %.1f, nivel 2 %.1f km/h (esfuerzo %.2f / %.2f)" % [
		off.v * 3.6, low.v * 3.6, high.v * 3.6, low.effort, high.effort])
	_check(off.effort == 0.0, "sin nivel el freno motor no actúa, tampoco con el pedal")
	_check(low.v > high.v and high.v < 80.0 / 3.6 - 1.0 and low.v < 80.0 / 3.6 - 0.5, "nivel 2 frena más que nivel 1")
	_check(low.effort > 0.0 and high.effort > low.effort, "el esfuerzo del retardador sube con el nivel")
	var gassed := _truck(true)
	gassed.engine_brake_level = 2
	gassed.vx = 60.0 / 3.6
	gassed._sync_velocity()
	gassed.rpm = 1700.0
	gassed.step(DT, Vector3(0, 0.5, 0), false, ArcadeCar.new(), "asphalt")
	_check(gassed.engine_brake_effort == 0.0, "con gas el freno motor no actúa")
	var slow := _truck(true)
	slow.engine_brake_level = 2
	slow.vx = 5.0 / 3.6
	slow._sync_velocity()
	slow.step(DT, Vector3(0, 0, 0), false, ArcadeCar.new(), "asphalt")
	_check(slow.engine_brake_effort == 0.0, "por debajo de unos 8 km/h el freno motor no actúa")
	# Caja: con el freno motor puesto, baja marcha antes para mantener las rpm altas al rodar.
	var rpm_min := {}
	var gears := {}
	for level in [0, 2]:
		var box := _truck(true)
		box.engine_brake_level = level
		box.vx = 40.0 / 3.6
		box._sync_velocity()
		box.gear_num = 1
		for g in range(1, box.gear_count + 1):
			if box.gear_speed(g) <= box.vx: box.gear_num = g
		box.rpm = box.RATED_RPM * box.vx / box.gear_speed(box.gear_num)
		var low_rpm := 99999.0
		for i in 60 * 40:
			box.step(DT, Vector3(0, 0, 0), false, ArcadeCar.new(), "asphalt")
			if box.vx > 6.0: low_rpm = minf(low_rpm, box.rpm)
			if box.vx < 6.0: break
		rpm_min[level] = low_rpm
		gears[level] = box.gear_num
	print("caja rodando de 40 a 22 km/h: rpm mínimas sin freno motor %.0f, con nivel 2 %.0f (marcha final %d / %d)" % [
		rpm_min[0], rpm_min[2], gears[0], gears[2]])
	_check(rpm_min[2] >= 1100.0 and rpm_min[2] > rpm_min[0], "con freno motor la caja mantiene las rpm más altas")

	# Arranque: vacío y cargado, 0–60 km/h.
	var empty_launch := _launch(false, 60.0)
	var loaded_launch := _launch(true, 60.0)
	print("0-60 km/h: vacío %.1f s, cargado %.1f s" % [empty_launch, loaded_launch])
	_check(empty_launch >= 13.0 and empty_launch <= 17.0, "vacío: 0-60 entre 13 y 17 s (tractora)")
	_check(loaded_launch >= 25.0 and loaded_launch <= 35.0, "cargado: 0-60 entre 25 y 35 s")
	_check(loaded_launch > empty_launch * 1.3, "cargado arranca claramente más lento que vacío")

	# Freno de mano: parada definitiva desde 60 km/h, sin trompo; parado en pendiente, inmóvil.
	for loaded in [false, true]:
		var stop := _park_stop(loaded, 60.0)
		print("freno de mano desde 60 km/h, %s: parado en %.1f s, %.1f m, guiñada máx %.3f rad/s" % [
			"cargado" if loaded else "vacío", stop.t, stop.dist, stop.yaw])
		_check(absf(stop.vx) < 0.05 and stop.t < 12.0, "freno de mano para el camión (%s)" % ("cargado" if loaded else "vacío"))
		_check(stop.yaw < 0.25, "frenada con mano estable, sin trompo (%s)" % ("cargado" if loaded else "vacío"))
	var uphill := Vector3(0, cos(atan(0.14)), sin(atan(0.14)))
	var hold := _park_stop(true, 0.0, uphill)
	var parked := _truck(true)
	parked.vx = 0.0
	parked._sync_velocity()
	var p0 := parked.position
	for i in 60 * 20:
		parked.step(DT, Vector3(0, 1, 0), true, ArcadeCar.new(), "asphalt", uphill)
	print("mano puesta en 14 %% con gas a fondo 20 s: desplazamiento %.3f m" % p0.distance_to(parked.position))
	_check(p0.distance_to(parked.position) < 0.01 and absf(parked.vx) < 0.01, "parado con mano en pendiente: inmóvil, el gas no lo mueve")
	_check(is_finite(hold.dist), "parada con mano en pendiente sin NaN")

	# Frenos de aire: retardo de aplicación de unos 0,25 s y liberación.
	var air := _truck(true)
	air.vx = 22.0
	air._sync_velocity()
	var car := ArcadeCar.new()
	var t_air := 0.0
	var at_01 := 0.0
	var at_05 := 0.0
	while t_air < 0.6:
		air.step(DT, Vector3(0, 0, 1), false, car, "asphalt")
		if absf(t_air - 0.1) < DT * 0.5: at_01 = air.brake_applied
		if absf(t_air - 0.5) < DT * 0.5: at_05 = air.brake_applied
		t_air += DT
	print("presión de frenos tras 0,1 s %.2f, tras 0,5 s %.2f" % [at_01, at_05])
	_check(at_01 < 0.7 and at_05 > 0.95, "frenos de aire: el pedal tarda ~0,25 s en aplicarse")

	# Subida de un 5 %: cargado sigue subiendo a 30-50 km/h, sin tope por la potencia.
	var grade := Vector3(0, cos(atan(0.05)), sin(atan(0.05)))
	var climb := _truck(true)
	var climb_car := ArcadeCar.new()
	var tc := 0.0
	while tc < 120.0:
		climb.step(DT, Vector3(0, 1, 0), false, climb_car, "asphalt", grade)
		tc += DT
	print("subida 5 %% cargado: %.1f km/h tras 120 s" % (climb.vx * 3.6))
	_check(climb.vx * 3.6 >= 30.0 and climb.vx * 3.6 <= 50.0, "subida fuerte cargado: 30-50 km/h")

	# Bajada: los frenos de servicio calientan más que en llano; con freno motor, menos.
	var flat := TruckCondition.new()
	var down := TruckCondition.new()
	var geared := TruckCondition.new()
	for i in 60 * 60:
		flat.simulate(DT, 20.0, 20.0, 0.0, 0.6, 30000.0, false, false, 0.0, 0.0)
		down.simulate(DT, 20.0, 20.0, 0.0, 0.6, 30000.0, false, false, 0.0, 0.06)
		geared.simulate(DT, 20.0, 20.0, 0.0, 0.6, 30000.0, false, false, 1.0, 0.06)
	print("frenos tras 60 s de pedal: llano %.1f, bajada 6 %% %.1f, bajada con freno motor %.1f" % [flat.brakes, down.brakes, geared.brakes])
	_check(down.brakes > flat.brakes + 5.0 and geared.brakes < down.brakes - 5.0, "bajada: los frenos calientan más; con freno motor, menos")

	# Suspensión: cabeceo al frenar y balanceo en curva, mayores cargado; se amortiguan sin oscilar.
	var empty_b := _body(0.0, DT, -4.0, 0.0)
	var loaded_b := _body(1.0, DT, -4.0, 0.0)
	var empty_c := _body(0.0, DT, 0.0, 4.0)
	var loaded_c := _body(1.0, DT, 0.0, 4.0)
	print("cabeceo al frenar: vacío %.3f rad, cargado %.3f rad; balanceo en curva: vacío %.3f, cargado %.3f" % [
		empty_b.pitch, loaded_b.pitch, empty_c.roll, loaded_c.roll])
	_check(loaded_b.pitch > empty_b.pitch * 1.2, "cargado cabecea más al frenar")
	_check(loaded_c.roll > empty_c.roll * 1.2, "cargado se balancea más en curva")
	var cab := _cab_motion()
	print("cabina: cabeceo máx %.3f rad (chasis %.3f), t %.2f s (chasis %.2f), residuo %.4f, %.2f Hz" % [
		cab.cab, cab.body, cab.cab_t, cab.body_t, cab.end, cab.hz])
	_check(cab.cab > cab.body * 1.05, "la cabina se mueve más que el chasis")
	_check(cab.cab_t >= cab.body_t - 0.05, "la cabina va con retraso frente al chasis")
	_check(cab.end < 0.003 and cab.zeros <= 2, "la cabina se amortigua sin oscilar")
	_check(absf(cab.hz - 1.35) < 0.05, "muelles de cabina a 1,35 Hz")
	_check(loaded_b.pitch <= 0.04 and loaded_b.pitch > empty_b.pitch * 1.2, "frenada fuerte (4 m/s²): cabeceo cargado ≤ 0,04 rad y > 1,2× vacío")
	_check(loaded_c.roll <= 0.07 and loaded_c.roll > empty_c.roll * 1.2, "curva fuerte (4 m/s²): balanceo cargado ≤ 0,07 rad y > 1,2× vacío")
	# Curva real del solver: aceleración lateral medida en un camión en curva sostenida, llevada a la carrocería.
	var roll_e := _curve_roll(false)
	var roll_l := _curve_roll(true)
	print("curva del solver: balanceo vacío %.3f rad, cargado %.3f rad (ay vacío %.2f, cargado %.2f m/s²)" % [
		roll_e.roll, roll_l.roll, roll_e.ay, roll_l.ay])
	_check(roll_l.ay > 2.0, "en curva sostenida el solver da aceleración lateral real")
	_check(roll_l.roll > roll_e.roll * 1.2 and roll_l.roll <= 0.11, "balanceo en curva real: cargado > 1,2× vacío, sin exceso")
	_check(loaded_b.end < 0.003 and loaded_c.end < 0.003, "la suspensión vuelve a su sitio tras soltar")
	_check(loaded_b.crossings <= 3 and empty_b.crossings <= 3, "la suspensión se amortigua sin oscilar")
	var b30 := _body(1.0, 1.0 / 30.0, -4.0, 0.0)
	_check(b30.finite and absf(b30.pitch - loaded_b.pitch) < 0.01, "estable a 30 fps (cabeceo %.3f vs %.3f a 60)" % [b30.pitch, loaded_b.pitch])
