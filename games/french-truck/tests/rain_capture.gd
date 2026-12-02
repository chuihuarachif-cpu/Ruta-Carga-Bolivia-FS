extends SceneTree
## Captura de una escena con lluvia fuerte (clima, cielo oscuro y gotas). Uso:
## XDG_DATA_HOME=$(mktemp -d) xvfb-run -a godot --path . --rendering-driver opengl3 --script res://games/french-truck/tests/rain_capture.gd -- OUT.png

const ENTRY = preload("res://games/french-truck/Prototype.tscn")
const Delivery = preload("res://games/french-truck/delivery.gd")
const Career = preload("res://games/french-truck/career/haul_career.gd")
const Response = preload("res://games/french-truck/world/accident_response.gd")
const STEP := 1.0 / 60.0

var out := "user://rain_scene.png"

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
	game.cargo_loaded = true
	game.phase = Delivery.Phase.ROAD
	game.performance_mode = false
	game.weather.rain = 1.0
	game.weather.rain_target = 1.0
	game.weather.wind = 0.6
	game._update_weather(0.25, "boardwalk")
	game.set_process(false)
	for i in 90:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	print("SAVED ", out, " emitting ", game.rain_fx.emitting)
