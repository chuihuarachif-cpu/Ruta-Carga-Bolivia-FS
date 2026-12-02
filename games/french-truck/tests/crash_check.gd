extends SceneTree
## Choque con el tráfico: sin freno automático, pérdida de velocidad, daño interno, daño de carga,
## respuesta de emergencia (policía, ambulancia y grúa) y limpieza.

const ENTRY = preload("res://games/french-truck/Prototype.tscn")
const Delivery = preload("res://games/french-truck/delivery.gd")
const Career = preload("res://games/french-truck/career/haul_career.gd")
const Condition = preload("res://games/french-truck/driving/truck_condition.gd")
const Response = preload("res://games/french-truck/world/accident_response.gd")
const STEP := 1.0 / 60.0

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error("FAIL: " + message)
	else:
		print("ok: ", message)

func _offer(game: Delivery, target: String, empty: bool) -> int:
	for i in game.offered.size():
		if game.offered[i].target == target and bool(game.offered[i].empty) == empty:
			return i
	return -1

func _run() -> void:
	_check_condition_model()
	root.size = Vector2i(1280, 720)
	var host := ENTRY.instantiate()
	root.add_child(host)
	await process_frame
	var game: Delivery = host.get_node("RutaDeCarga")
	game.set_physics_process(false)
	game.startup.free()
	game.startup = null
	game.ui.root.show()
	game._preview_house(0)
	game.ui.choose_home(game.career.house_list(), game.career.graph.houses, Career.HOUSE_STYLES, Career.HOUSE_DESCRIPTIONS)
	game.ui.house_preview.emit(1)
	game.ui.home_selected.emit(0, 1)
	await process_frame
	await process_frame
	game.ui.dispatch.emit()
	await process_frame
	await process_frame
	await process_frame
	game.ui.trailer_selected.emit(2)
	game.ui.contract_selected.emit(_offer(game, "tarija", false))
	game.ui.train_selected.emit(5)
	game.ui.menu_changed.emit("rent")
	game.ui.rental_confirmed.emit()
	game.ui.menu_changed.emit("jobs")
	await process_frame
	game.ui.contract_selected.emit(_offer(game, "tarija", false))
	game.ui.dispatch.emit()
	await process_frame
	await process_frame
	await process_frame
	_check(game.phase == Delivery.Phase.PICKUP, "trabajo despachado")
	game.handbrake = false
	game._reset_at(game.region.pickup_offset, game.region.pickup_lateral)
	# La carga y el enganche se prueban en otras suites: aquí se pasa directamente al tramo de carretera.
	game.cargo_loaded = true
	game.phase = Delivery.Phase.ROAD
	_scenario(game)
	# El mismo camión alquilado vuelve a salir de la base con sus daños guardados.
	game.career.data.location = game.career.data.home
	game.career.data.truck = -1
	game._save_condition()
	var damage := game.condition.engine_damage
	game.condition.restore({})
	game._show_garage()
	game._change_menu("jobs")
	game._dispatch()
	while game.dispatching:
		await process_frame
	_check(game.phase == Delivery.Phase.PICKUP and damage > 0.0 and is_equal_approx(game.condition.engine_damage, damage),
		"el mismo camión alquilado conserva el daño al volver a despacharse")
	print("CRASH CHECK ", "FAILED" if failures.size() > 0 else "OK")
	quit(1 if failures.size() > 0 else 0)

func _drive(game: Delivery, frames: int, gas := 1.0) -> void:
	Input.action_press("truck_accel", gas)
	for i in frames:
		var target := game.region.road_point(game.road_s + 14.0, 2.40)
		var direction := target - game.driver.position
		var heading := atan2(-direction.x, -direction.z)
		var steer := clampf(-wrapf(heading - game.driver.heading, -PI, PI) * 2.7, -1.0, 1.0)
		Input.action_release("truck_left")
		Input.action_release("truck_right")
		if steer < -0.01:
			Input.action_press("truck_left", -steer)
		elif steer > 0.01:
			Input.action_press("truck_right", steer)
		game._drive(STEP)
	Input.action_release("truck_accel")
	Input.action_release("truck_left")
	Input.action_release("truck_right")

func _check_condition_model() -> void:
	var c := Condition.new()
	c.restore({})
	_check(c.engine_damage == 0.0 and c.brake_damage == 0.0 and c.steering_damage == 0.0, "guardado antiguo: daños por defecto 0")
	var base_power := c.power_factor()
	var base_brake := c.brake_factor()
	c.add_crash_damage(0.8, 1.0)
	_check(c.engine_damage > 0.2 and c.brake_damage > 0.2 and c.steering_damage > 0.15, "el choque sube los daños internos")
	_check(c.power_factor() < base_power and c.brake_factor() < base_brake, "motor y frenos dañados rinden menos")
	_check(absf(c.steering_pull()) > 0.01, "dirección desalineada tira hacia un lado")
	var copy := Condition.new()
	copy.restore(c.snapshot())
	_check(is_equal_approx(copy.engine_damage, c.engine_damage) and is_equal_approx(copy.brake_damage, c.brake_damage), "los daños se guardan y restauran")
	var healthy := Condition.new()
	var damaged := Condition.new()
	damaged.engine_damage = 0.8
	for i in 120:
		healthy.simulate(0.1, 2.0, 15.0, 0.5, 0.0, 39000.0, false, false)
		damaged.simulate(0.1, 2.0, 15.0, 0.5, 0.0, 39000.0, false, false)
	_check(damaged.engine > healthy.engine + 1.0, "motor dañado se calienta más (%.1f vs %.1f)" % [damaged.engine, healthy.engine])
	c.repair()
	_check(not c.damaged() and c.damage_total() == 0.0, "reparar deja el daño a cero")

func _scenario(game: Delivery) -> void:
	game._reset_at(game.region.pickup_offset + 120.0, 2.55)
	game.driver.gear = "D"
	game.handbrake = false
	var traffic = game.traffic
	# 1) Coche parado delante: acelerar no activa ningún frenado automático.
	for car in traffic.flow:
		car.active = false
		car.node.hide()
	var parked: Dictionary = traffic.flow[0]
	parked.active = true
	parked.hit = true
	parked.accident = 600.0
	parked.direction = 1.0
	parked.speed = 0.0
	parked.s = game.road_s + 120.0
	parked.x = game.region.lateral_offset(game.driver.position, game.road_s)
	traffic._place(parked)
	_drive(game, 240)
	var v_before: float = game.driver.vx
	_check(v_before > 6.0, "sin asistente: el camión acelera con un coche parado delante (%.1f m/s)" % v_before)
	_drive(game, 60)
	_check(game.driver.vx > v_before - 0.3, "sin asistente: no frena solo (%.1f -> %.1f m/s)" % [v_before, game.driver.vx])
	parked.active = false
	parked.node.hide()
	# 2) Contacto real con un coche más lento delante.
	game.driver.vx = 12.0
	game.driver._sync_velocity()
	var car: Dictionary = traffic.flow[1]
	car.active = true
	car.hit = false
	car.accident = 0.0
	car.direction = 1.0
	car.cruise = 6.0
	car.speed = 6.0
	car.brake_ref = 6.0
	car.brake_clock = 0.7
	car.brake_timer = 0.0
	car.s = game.road_s + 7.0
	car.x = game.region.lateral_offset(game.driver.position, game.road_s)
	traffic._place(car)
	var bolivianos_before: int = game.bolivianos
	var pay_before := int(game.job.pay)
	var speed_before: float = game.driver.vx
	var engine_before: float = game.condition.engine_damage
	var steps := 0
	while not car.hit and steps < 120:
		game._drive(STEP)
		steps += 1
	_check(car.hit and traffic.collisions >= 1, "contacto detectado con el coche")
	_check(traffic.last_collision.get("player_at_fault", false) and game.pending_fine > 0, "culpa del jugador: multa pendiente Bs %d" % game.pending_fine)
	_check(game.driver.vx < speed_before - 0.3, "el camión pierde velocidad (%.1f -> %.1f m/s)" % [speed_before, game.driver.vx])
	_check(game.condition.engine_damage > engine_before and game.condition.brake_damage > 0.0 and game.condition.steering_damage > 0.0,
		"daño interno: motor %.2f frenos %.2f dirección %.2f" % [game.condition.engine_damage, game.condition.brake_damage, game.condition.steering_damage])
	_check(game.cargo_damage > 0.0 and game.crashes_this_job == 1, "daño de la carga %.2f" % game.cargo_damage)
	_check(game.crash_shake > 0.2, "sacudida de cámara")
	_check(game.response.active() and traffic.wreck_active(traffic.last_collision.car), "arranca la escena de emergencia")
	_check(bolivianos_before == game.bolivianos, "la multa no se cobra hasta que llega la policía")
	_check(float(game.career.data.active.get("cargo_damage", 0.0)) > 0.0, "daño de la carga en el checkpoint")
	_check(game._damage_text().contains("Carga dañada"), "el HUD muestra la carga dañada")
	# 3) Las unidades llegan, aparcan y la grúa se lleva el coche.
	game.handbrake = true
	var parked_seen := false
	var saw_tow_carry := false
	var police_seen := false
	var frames := 0
	while game.response.active() and frames < 60 * 90:
		game.response.update(STEP, game.road_s)
		frames += 1
		var all := true
		for unit in game.response.units:
			if int(unit.mode) != Response.Mode.PARKED:
				all = false
		parked_seen = parked_seen or all
		saw_tow_carry = saw_tow_carry or game.response.carry > 0.5
		police_seen = police_seen or game.response.fined
		if frames == 2:
			_check(game.response.units.size() == 3, "tres vehículos de emergencia en el pool")
	_check(parked_seen, "policía, ambulancia y grúa llegan y aparcan")
	_check(saw_tow_carry, "la grúa engancha el coche")
	_check(police_seen, "la policía actúa")
	_check(not game.response.active() and not traffic.flow[1].active and not traffic.flow[1].wrecked, "escena limpiada: grúa y coche vuelven al pool")
	var visible_units := 0
	for unit in game.response.units:
		if unit.node.visible:
			visible_units += 1
	_check(visible_units == 0, "ningún vehículo de emergencia queda visible")
	_check(bolivianos_before - game.bolivianos > 0 and game.pending_fine == 0, "la policía cobra la multa: Bs %d" % (bolivianos_before - game.bolivianos))
	# 4) Pago reducido por la carga dañada y reparación.
	var payment := roundi(float(pay_before) * (1.0 - game.cargo_damage))
	_check(payment < pay_before, "el pago baja por la carga dañada (%d -> %d)" % [pay_before, payment])
	game.bolivianos = 100000
	var cost: int = game._repair_cost()
	_check(cost > 0, "reparación con coste Bs %d" % cost)
	game._reset_at(game.region.services.taller, 7.0)
	game.condition.rubber = 1.0
	game.ui.interact.emit()
	_check(not game.condition.damaged() and game.bolivianos == 100000 - cost, "el taller repara los daños y cobra proporcional")
	game.condition.add_crash_damage(0.04)
	game.condition.rubber = 0.98
	game.ui.interact.emit()
	_check(game.condition.engine_damage > 0.0 and game.condition.rubber == 1.0, "cambiar llantas no repara gratis el motor")
	game.condition.add_crash_damage(0.60)
	game.condition.rubber = 0.98
	game.bolivianos = game._repair_cost()
	game.ui.interact.emit()
	_check(not game.condition.damaged() and game.condition.rubber == 0.98 and game.bolivianos == 0,
		"el taller permite pagar solo la reparación interna")
	# 5) Una sola escena a la vez y limpieza silenciosa al alejarse.
	game._reset_at(game.region.pickup_offset + 400.0, 2.55)
	var other: Dictionary = traffic.flow[2]
	other.active = true
	other.direction = 1.0
	other.s = game.road_s + 8.0
	other.x = game.region.lateral_offset(game.driver.position, game.road_s)
	other.speed = 4.0
	other.hit = true
	other.accident = 20.0
	traffic._place(other)
	var info := {"car": 2, "s": other.s, "direction": 1, "player_at_fault": false}
	_check(game.response.start(info) and game.response.active(), "segunda escena posible tras limpiar la primera")
	_check(not game.response.start(info), "solo una escena activa a la vez")
	game.response.update(STEP, game.road_s + 900.0)
	_check(not game.response.active(), "si el jugador se aleja, se limpia en silencio")
	game.cargo_loaded = false
	game.phase = Delivery.Phase.PICKUP
	game.cargo_damage = 0.0
	game.bolivianos = 10000
	traffic.last_collision = {"car": 2, "s": other.s, "direction": 1, "player_at_fault": true, "side": 1.0}
	game._on_traffic_collision(12.0, true)
	var first_fine := game.pending_fine
	_check(game.cargo_damage == 0.0 and game.condition.damaged(), "el choque anterior a la recogida solo daña el camión")
	traffic.last_collision.player_at_fault = false
	game._on_traffic_collision(5.0, false)
	_check(first_fine > 0 and game.pending_fine == 0 and game.bolivianos == 10000 - first_fine,
		"un segundo choque sin culpa conserva el cobro del primero")
	game._on_police_arrived(true)
	_check(game.bolivianos == 10000 - first_fine, "la llegada posterior de la policía no cobra dos veces")
