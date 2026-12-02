extends SceneTree
## Requires an isolated user directory. No APK export.
const ENTRY = preload("res://games/french-truck/Prototype.tscn")
const Career = preload("res://games/french-truck/career/haul_career.gd")
const Startup = preload("res://games/french-truck/ui/startup_ui.gd")
const HouseModels = preload("res://games/french-truck/houses/house_models.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _button_fits(screen: Control, caption: String) -> bool:
	for node in screen.find_children("*", "Button", true, false):
		var button := node as Button
		if button.text == caption and button.is_visible_in_tree():
			return root.get_visible_rect().encloses(button.get_global_rect())
	return false

func _run() -> void:
	root.size = Vector2i(1280, 720)
	var host := ENTRY.instantiate()
	root.add_child(host)
	await process_frame
	var game = host.get_node("RutaDeCarga")
	game.set_physics_process(false)
	var startup = game.startup
	_check(startup != null and startup.page == "main", "First launch shows main menu")
	_check(Startup.STYLES.size() == 14, "Fourteen modular house styles")
	_check(game.career.data.home == "" and game.truck == null, "No vehicle or base on launch")
	startup.show_profile()
	_check(startup.page == "profile", "Profile opens")
	startup.show_rental()
	_check(startup.page == "rent", "Rental opens before home")
	startup.show_options()
	_check(startup.page == "options", "Options opens")
	startup.show_houses()
	await process_frame
	await process_frame
	_check(startup.page == "houses", "House carousel opens")
	_check(_button_fits(startup.screen, "Elegir esta casa"), "House confirmation fits landscape")
	startup._step_house(-1)
	_check(startup.selected_style == Startup.STYLES.size() - 1, "Carousel wraps backward")
	startup._step_house(1)
	_check(startup.selected_style == 0, "Carousel wraps forward")
	startup.show_map()
	await process_frame
	await process_frame
	_check(startup.page == "map", "Map follows house selection")
	_check(_button_fits(startup.screen, "Construir mi base aquí"), "Map confirmation fits landscape")
	var fresh := Career.new()
	_check(not fresh.choose_modular_home("invalid", 0), "Invalid locality rejected")
	var key: String = fresh.graph.houses[0]
	_check(fresh.choose_modular_home(key, 9), "Tenth house can be selected")
	_check(not fresh.choose_modular_home(key, 0), "Home cannot be replaced")
	var restored := Career.new()
	restored.restore(fresh.data)
	_check(restored.data.home == key and restored.data.modular_style == 9, "Modular home survives restore")
	var suburban := Career.new()
	_check(suburban.choose_modular_home(key, 13), "Suburban house can be selected")
	var suburban_restored := Career.new()
	suburban_restored.restore(suburban.data)
	_check(suburban_restored.data.modular_style == 13, "Suburban style survives restore")
	var before_home := Career.new()
	before_home.data.driver_name = "QA conductor"
	before_home.data.startup_version = 1
	before_home.data.rental = {"truck_key":"qa"}
	restored = Career.new()
	restored.restore(before_home.data)
	_check(restored.data.driver_name == "QA conductor" and restored.data.rental.has("truck_key"), "Profile and rental survive before base choice")
	for style in Startup.STYLES.size():
		for level in range(1, HouseModels.LEVELS + 1):
			var scene := HouseModels.scene(style, level)
			_check(scene != null, "House resource %d/%d" % [style + 1, level])
			if scene != null:
				var model := scene.instantiate() as Node3D
				root.add_child(model)
				var bounds := HouseModels.bounds(model)
				_check(bounds.size.x > 12.0 and bounds.size.y > 3.0 and bounds.size.z > 12.0,
					"House uses meter-scale geometry %d/%d" % [style + 1, level])
				model.free()
	if failures == 0:
		await startup._open_base(key, 9, true)
		_check(startup.page == "base" and game.career.data.home == key, "New base appears and saves")
		var marker := startup.base_node.find_child("ParkingEntrance", true, false) as Marker3D
		var house := startup.base_node.get_node_or_null("CasaJugador") as Node3D
		_check(marker != null and house != null and marker.global_position.x < house.global_position.x,
			"Separate parking entrance is on the player's right at arrival")
		_check(game.truck == null and is_instance_valid(game.walk) and game.camera.position.y < 2.6 and game.walk.driver.position.z > startup.base_node.house_door.z,
			"Arrival on foot at eye level without vehicle")
		startup._enter_career("jobs")
		_check(not startup.active and game.ui.work_note.is_visible_in_tree() and not game.ui.depart.visible,
			"Jobs open and ask for rented equipment")
		game.ui.menu_changed.emit("rent")
		game.ui.rental_confirmed.emit()
		_check(not game.career.data.rental.is_empty() and is_instance_valid(game.truck), "Rented equipment appears parked")
		game.ui.menu_changed.emit("rent")
		game.bolivianos = 200000
		for level in range(2, HouseModels.LEVELS + 1):
			game.ui.fleet_requested.emit("house")
			house = game.garage_set.get_node_or_null("CasaJugador") as Node3D
			_check(game.career.house_level() == level and house != null and house.scene_file_path == HouseModels.path(9, level),
				"Upgrade instantiates the selected style and level %d" % level)
		var balance: int = game.bolivianos
		game.ui.fleet_requested.emit("house")
		_check(game.bolivianos == balance and game.ui.upgrade_house.disabled, "No charge past level five")
		game.ui.base_requested.emit()
		await process_frame
		await process_frame
		await process_frame
		_check(startup.page == "base" and startup.active and is_instance_valid(game.truck), "Upgraded base reopens with parked rental")
		startup._enter_career("jobs")
		game.ui.dispatch.emit()
		await process_frame
		await process_frame
		await process_frame
		_check(is_instance_valid(game.region) and game.region.find_child("CasaJugador", true, false) != null,
			"Dispatch loads the upgraded house on the road to the pickup")
	host.free()
	await process_frame
	host = ENTRY.instantiate()
	root.add_child(host)
	await process_frame
	game = host.get_node("RutaDeCarga")
	if failures == 0:
		_check(int(game.career.data.modular_style) == 9 and game.career.house_level() == 5
			and not game.career.data.rental.is_empty(), "Restart preserves selected house, level and rental")
	if failures == 0:
		# Dirección: la elección vive solo en Opciones; el HUD muestra un único control.
		var hud = game.ui
		_check(not ("control_mode" in hud), "HUD sin botón de volante")
		for node in hud.find_children("*", "", true, false):
			if "icon_name" in node and node.icon_name == "wheel":
				_check(false, "HUD sin icono de volante")
		var saved_controls := int(game.career.data.controls)
		_check(hud.arrows.visible == (saved_controls == 0) and hud.steering_wheel.visible == (saved_controls == 1),
			"Tras cargar el guardado el HUD sigue el ajuste de dirección")
		game.career.data.controls = 0
		hud.set_control_mode(false)
		_check(hud.arrows.visible and not hud.steering_wheel.visible, "Flechas visibles y volante oculto con controls=0")
		hud.control_mode_requested.emit()
		_check(int(game.career.data.controls) == 1 and hud.steering_wheel.visible and not hud.arrows.visible,
			"Opciones cambia a volante: volante visible, flechas ocultas")
		await process_frame
		var dock_rect: Rect2 = hud.steering_wheel.get_parent().get_parent().get_global_rect()
		_check(dock_rect.encloses(hud.steering_wheel.get_global_rect()) and not hud.steering_wheel.get_global_rect().intersects(hud.left_blink.get_global_rect()),
			"Volante cabe en su zona sin tapar los intermitentes")
		hud.control_mode_requested.emit()
		_check(int(game.career.data.controls) == 0 and hud.arrows.visible and not hud.steering_wheel.visible,
			"Opciones vuelve a flechas: flechas visibles, volante oculto")
	host.free()
	print("Startup QA failures: ", failures)
	quit(0 if failures == 0 else 1)
