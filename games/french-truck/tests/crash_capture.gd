extends SceneTree
## Captura de la escena de accidente (policía, ambulancia y grúa junto al coche siniestrado). Uso:
## XDG_DATA_HOME=$(mktemp -d) xvfb-run -a godot --path . --rendering-driver opengl3 --script res://games/french-truck/tests/crash_capture.gd -- OUT.png

const ENTRY = preload("res://games/french-truck/Prototype.tscn")
const Delivery = preload("res://games/french-truck/delivery.gd")
const Career = preload("res://games/french-truck/career/haul_career.gd")
const Response = preload("res://games/french-truck/world/accident_response.gd")
const STEP := 1.0 / 60.0

var out := "user://crash_scene.png"

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	call_deferred("_run")

func _offer(game: Delivery, target: String, empty: bool) -> int:
	for i in game.offered.size():
		if game.offered[i].target == target and bool(game.offered[i].empty) == empty:
			return i
	return -1

func _run() -> void:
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
	game.handbrake = false
	game._reset_at(game.region.pickup_offset, game.region.pickup_lateral)
	# La carga y el enganche se prueban en otras suites: aquí se pasa directamente al tramo de carretera.
	game.cargo_loaded = true
	game.phase = Delivery.Phase.ROAD
	await _capture(game)
	quit(0)


func _capture(game: Delivery) -> void:
	game._reset_at(game.region.pickup_offset + 120.0, 2.55)
	game.driver.gear = "D"
	game.handbrake = true
	game.cargo_loaded = true
	game.phase = Delivery.Phase.ROAD
	var traffic = game.traffic
	for car in traffic.flow:
		car.active = false
		car.node.hide()
	var car: Dictionary = traffic.flow[1]
	car.active = true
	car.hit = false
	car.accident = 0.0
	car.direction = 1.0
	car.cruise = 6.0
	car.speed = 6.0
	car.brake_ref = 6.0
	car.brake_clock = 0.7
	car.s = game.road_s + 7.0
	car.x = game.region.lateral_offset(game.driver.position, game.road_s)
	traffic._place(car)
	game.driver.vx = 12.0
	game.driver._sync_velocity()
	game.handbrake = false
	var steps := 0
	while not car.hit and steps < 120:
		game._drive(STEP)
		steps += 1
	game.handbrake = true
	# Avanza la escena hasta que todos han aparcado y la grúa enganchó.
	var frames := 0
	while frames < 60 * 40 and game.response.carry < 0.4:
		game.response.update(STEP, game.road_s)
		traffic.update(STEP, game.road_s, 2.5, 0.0, 0, Vector2(game.road_s - 4.0, game.road_s + 4.0), Vector2(1.0, 4.0))
		frames += 1
	print("frames ", frames, " carry ", game.response.carry)
	game.set_process(false)
	var focus: Vector3 = game.response.units[0].node.global_position.lerp(game.response.units[2].node.global_position, 0.5)
	var side: Vector3 = game.response.units[0].node.global_basis.x
	game.camera.global_position = focus + side * 17.0 + Vector3.UP * 5.5 - game.response.units[0].node.global_basis.z * 6.0
	game.camera.look_at(focus + Vector3.UP * 1.0)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	print("SAVED ", out)
