extends SceneTree
## Carga un guardado de la 0.14 con un encargo refrigerado en su segundo tramo.

const ENTRY := preload("res://games/french-truck/Prototype.tscn")
const Delivery = preload("res://games/french-truck/delivery.gd")
const Career = preload("res://games/french-truck/career/haul_career.gd")
const SkyEnvironment = preload("res://games/french-truck/world/sky_environment.gd")
const SAVE := "user://french_truck_save.json"
const SETTINGS := "user://french_truck_ui.cfg"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if FileAccess.file_exists(SAVE) or FileAccess.file_exists(SETTINGS):
		push_error("Usa un XDG_DATA_HOME vacío para la prueba del guardado 0.14.")
		quit(1)
		return
	var catalog := Career.new()
	var legs := catalog.route_between("san_lorenzo", "bermejo")
	# La ruta puede tener más tramos según la red; el guardado reanuda en el penúltimo.
	var line: Array = []
	var km := 0.0
	var stops: Array = ["san_lorenzo"]
	for road: Dictionary in legs:
		line += road.line
		km += float(road.km)
	var place := "san_lorenzo"
	for road: Dictionary in legs:
		place = String(road.b) if String(road.a) == place else String(road.a)
		stops.append(place)
	var last := legs.size() - 1
	var model: Dictionary = catalog.trailers[1]
	var vehicle := "tk_bolivia_tractor"
	var job := {"from": "san_lorenzo", "target": "bermejo", "vehicle": vehicle, "origin": "Matadero municipal de San Lorenzo",
		"site": "matadero", "destination": "Bermejo", "cargo": "Carne refrigerada", "source": "nacional", "cargo_id": "carne",
		"body": "reefer", "model": model, "train": 1, "mass": 16500, "legs": legs, "map": stops,
		"line": line, "km": km, "pay": 3510, "rent": 0, "empty": false}
	var active := {"job": job, "leg": last - 1, "vehicle": 1, "loaded": true, "fuel": 213.5, "fatigue": 0.3,
		"condition": {"engine": 90.0, "brakes": 60.0, "rubber": 0.83}, "attached": true,
		"road_control_passed": true, "s": 347.0, "x": 2.55, "heading": 0.25}
	var haul := {"home": "san_lorenzo", "location": "san_lorenzo", "slots": 2, "owned": {}, "house": 0, "controls": 0,
		"house_style": 0, "rental": {"vehicle_id": vehicle, "truck_key": vehicle + "/sleeper", "sleeper": true,
			"trailer_id": "reefer", "count": 1},
		"active": active, "truck": 1, "sleeper": true, "fuel": -1.0, "fatigue": 0.0, "wear": {},
		"driver_name": "Conductor QA", "modular_style": -1, "startup_version": 0}
	var save := {"schema_version": 1, "bolivianos": 4190, "deliveries": 4, "vehicle": vehicle,
		"cabins": {vehicle: true}, "haul": haul}
	var file := FileAccess.open(SAVE, FileAccess.WRITE)
	if file == null:
		push_error("No se pudo escribir el guardado 0.14.")
		quit(1)
		return
	file.store_string(JSON.stringify(save))
	file.close()
	var settings := ConfigFile.new()
	settings.set_value("audio", "ambient", 0.0)
	settings.save(SETTINGS)
	var host := ENTRY.instantiate()
	root.add_child(host)
	var game: Delivery = host.get_node("RutaDeCarga")
	game.set_physics_process(false)
	var resumed: bool = (game.phase == Delivery.Phase.ROAD and game.leg == last - 1 and is_equal_approx(game.road_s, 347.0)
		and is_equal_approx(game.driver.heading, 0.25) and game.road_control_passed and game.cargo_loaded
		and game.truck.attached and game.truck.has_sleeper and game.job.cargo_id == "carne" and int(game.job.pay) == 3510)
	var condition_ok := (is_equal_approx(game.fuel, 213.5) and is_equal_approx(game.fatigue, 0.3)
		and is_equal_approx(game.condition.engine, 90.0) and is_equal_approx(game.condition.brakes, 60.0)
		and is_equal_approx(game.condition.rubber, 0.83) and game.condition.engine_damage == 0.0
		and game.cargo_damage == 0.0 and game.crashes_this_job == 0)
	var progress_ok := (game.bolivianos == 4190 and game.deliveries == 4 and game.career.xp() == 871
		and game.career.level() == 3 and game.career.reputation() == 50.0)
	var ambient_muted := AudioServer.is_bus_mute(AudioServer.get_bus_index("Ambiente"))
	var ok := resumed and condition_ok and progress_ok and ambient_muted
	print("OLD SAVE 0.14: %s · tramo %d · %.0f m · Bs %d · %d entregas · %d XP · nivel %d · reputación %.0f"
		% ["PASS" if ok else "FAIL", game.leg + 1, game.road_s, game.bolivianos, game.deliveries,
			game.career.xp(), game.career.level(), game.career.reputation()])
	# El choque se guarda en el primer tramo para probar también la liquidación al cambiar de región.
	game.leg = last - 1
	game.pending_fine = 320
	game._store_checkpoint()
	host.free()
	host = ENTRY.instantiate()
	root.add_child(host)
	game = host.get_node("RutaDeCarga")
	game.set_physics_process(false)
	var resume_fine_ok := game.bolivianos == 3870 and game.pending_fine == 0 and int(game.career.data.active.pending_fine) == 0
	game.pending_fine = 180
	game.weather.rain = 0.8
	SkyEnvironment.set_weather(game.weather.rain)
	game.rain_fx.emitting = true
	await game._cross_toll()
	var toll_ok := (game.leg == last and game.bolivianos == 3690 and game.pending_fine == 0
		and SkyEnvironment.weather_rain == 0.0 and game.weather.rain == 0.0 and not game.rain_fx.emitting)
	game.bolivianos = 0
	game.pending_fine = 90
	game.cargo_damage = 0.25
	game._reset_at(game.region.end_stop)
	game._interact()
	game._interact()
	var final_save: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	var delivery_ok: bool = (game.phase == Delivery.Phase.RESULT and game.bolivianos == 2543 and game.deliveries == 5
		and game.career.reputation() == 45.0 and game.career.xp() > 871 and final_save.haul.active.is_empty()
		and int(final_save.bolivianos) == game.bolivianos and int(final_save.deliveries) == 5)
	var transitions_ok := resume_fine_ok and toll_ok and delivery_ok
	print("CHECKPOINT QA: %s · multa al reanudar %s · peaje y lluvia %s · entrega única %s"
		% ["PASS" if transitions_ok else "FAIL", resume_fine_ok, toll_ok, delivery_ok])
	host.free()
	await process_frame
	quit(0 if ok and transitions_ok else 1)
