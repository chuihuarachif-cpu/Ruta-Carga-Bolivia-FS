extends CanvasLayer

const BoliviaMap = preload("res://games/french-truck/ui/bolivia_map.gd")
const SteeringWheel = preload("res://games/french-truck/ui/steering_wheel.gd")
const RouteMinimap = preload("res://games/french-truck/ui/route_minimap.gd")
const HudButton = preload("res://games/french-truck/ui/hud_button.gd")
const PedalButton = preload("res://games/french-truck/ui/pedal_button.gd")
const Speedometer = preload("res://games/french-truck/ui/speedometer.gd")
const MeterIcon = preload("res://games/french-truck/ui/meter_icon.gd")
const RouteBar = preload("res://games/french-truck/ui/route_bar.gd")
const TEXT := Color("f3eee1")
const MUTED := Color("b9cbc7")
const ACCENT := Color("ffd080")
const INK := Color("152c32")

signal truck_selected(index: int)
signal cabin_selected(sleeper: bool)
signal contract_selected(index: int)
signal dispatch
signal interact
signal garage_requested
signal camera_switch
signal zoom_requested(amount: float)
signal map_toggled
signal hitch_requested
signal light_requested(which: int)
signal rest_requested
signal home_selected(index: int, style: int)
signal house_preview(style: int)
signal base_requested
signal menu_changed(page: String)
signal rental_confirmed
signal performance_requested
signal trailer_selected(index: int)
signal cargo_selected(index: int)
signal train_selected(count: int)
signal fleet_requested(action: String)
signal control_mode_requested
signal transmission_requested
signal handbrake_requested
signal cruise_requested
signal engine_brake_requested
signal result_choice(choice: String)

var root: Control
var garage: PanelContainer
var driving: Control
var drive_touch: Control
var map_panel: PanelContainer
var vehicle_picker: OptionButton
var cabin_row: HBoxContainer
var day_cab: Button
var sleeper_cab: Button
var contract_list: VBoxContainer
var vehicle_details: Label
var fuel_label: Label
var rest_status: Label
var rest_meter: ProgressBar
var sleep_button: Button
var sleeping := false
var left_blink: Button
var right_blink: Button
var head_button: Button
var hitch_button: Button
var route_details: Label
var map_route: Label
var map_view: Control
var minimap: RouteMinimap
var camera_input_docks: Array[Control] = []
var wallet: Label
var depart: Button
var task_label: Label
var marker_label: Label
var speedometer: Speedometer
var speed_dock: MarginContainer
var speed_compact := false
var fuel_bar: ProgressBar
var engine_bar: ProgressBar
var brake_bar: ProgressBar
var tire_bar: ProgressBar
var action_row: HBoxContainer
var map_button: Button
var cruise_kmh := 0.0
## Real km per route meter of the corridor being driven (escala de corridors.json).
var km_per_meter := 0.02
var parked := false
var area_label: Label
var camera_label: Button
var action: Button
var transition: PanelContainer
var transition_label: Label
var home_panel: PanelContainer
var trailer_picker: OptionButton
var train_picker: OptionButton
var cargo_picker: OptionButton
var destination_picker: OptionButton
var fleet_row: HBoxContainer
var haul_row: HBoxContainer
var garage_title: Label
var offer_heading: Label
var buy_truck: Button
var buy_trailer: Button
var expand_yard: Button
var upgrade_house: Button
var health: Label
## Daños internos del camión y de la carga (visible solo si los hay).
var damage_label: Label
var notification: Label
var speed_limit: Label
var speed_sign: PanelContainer
var route_next: Label
var route_bar: Control
var next_poi_icon: MeterIcon
var guide: Control
var guide_dir := Vector2.ZERO
var guide_m := 0.0
var alert_card: PanelContainer
var alert_icon: MeterIcon
var alert_text: Label
var alert_token := 0
var gear_button: HudButton
var handbrake: Button
var cruise: Button
var engine_brake: HudButton
var arrows: Control
var steering_wheel: SteeringWheel
var career_mode := false
var main_menu: VBoxContainer
var garage_scroll: ScrollContainer
var rental_fields: Array[Control] = []
var work_fields: Array[Control] = []
var settings: VBoxContainer
var rental_confirm: Button
var rental_note: Label
var menu_back: Button
var view_base: Button
var garage_links: HBoxContainer
var orbit_tools: Array[Button] = []
var work_note: Label
var menu_status: Label
var menu_page := "main"
var at_base := true
var can_choose_cabin := false
var can_choose_trailer := false
var fleet_available := false
var options_control: Button
var performance_button: Button
var result_panel: PanelContainer
var result_title: Label
var result_route: Label
var result_cargo: Label
var result_pay: Label
var result_balance: Label
var result_more: Button
var result_home: Button

func build(vehicles: Array, career := false) -> void:
	career_mode = career
	root = Control.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _theme()
	garage = _panel()
	root.add_child(garage)
	garage.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE if career else Control.PRESET_CENTER_LEFT)
	garage.offset_left = 24
	garage.offset_top = 22 if career else -313
	garage.offset_right = 525 if career else 473
	garage.offset_bottom = -22 if career else 313
	var frame := _column(garage, 6, 16)
	var col := frame
	if career:
		main_menu = VBoxContainer.new()
		main_menu.add_theme_constant_override("separation", 12)
		frame.add_child(main_menu)
		var scroll := ScrollContainer.new()
		garage_scroll = scroll
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.follow_focus = true
		frame.add_child(scroll)
		col = VBoxContainer.new()
		col.add_theme_constant_override("separation", 6)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(col)
	garage_title = _label(col, "Ruta de Carga Bolivia", 29)
	garage_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	wallet = _label(col, "", 18, ACCENT)
	vehicle_picker = OptionButton.new()
	vehicle_picker.custom_minimum_size.y = 48
	vehicle_picker.get_popup().add_theme_constant_override("v_separation", 21)
	col.add_child(vehicle_picker)
	for spec: Dictionary in vehicles:
		vehicle_picker.add_item(String(spec.get("short", spec.name)))
	vehicle_picker.item_selected.connect(func(index: int) -> void: truck_selected.emit(index))
	vehicle_details = _label(col, "", 16, MUTED)
	cabin_row = HBoxContainer.new()
	cabin_row.add_theme_constant_override("separation", 8)
	col.add_child(cabin_row)
	day_cab = _button(cabin_row, "Cabina corta", 45)
	sleeper_cab = _button(cabin_row, "Con dormitorio", 45)
	var cabin_group := ButtonGroup.new()
	for button in [day_cab, sleeper_cab]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.button_group = cabin_group
	day_cab.pressed.connect(func() -> void: cabin_selected.emit(false))
	sleeper_cab.pressed.connect(func() -> void: cabin_selected.emit(true))
	offer_heading = _label(col, "Encargos disponibles", 19, TEXT)
	offer_heading.visible = not career
	contract_list = VBoxContainer.new()
	contract_list.add_theme_constant_override("separation", 3)
	col.add_child(contract_list)
	if career:
		_build_freight(col)
	route_details = _label(col, "", 16, MUTED)
	route_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	route_details.custom_minimum_size.y = 58
	if career:
		_build_career_menu(frame, col)
	depart = _button(frame, "Tomar trabajo", 53, true)
	depart.pressed.connect(func() -> void: dispatch.emit())
	var links := HBoxContainer.new()
	garage_links = links
	frame.add_child(links)
	var map_button := _button(links, "Mapa de Bolivia", 46)
	map_button.pressed.connect(toggle_map)
	var orbit := _button(links, "↻ Girar", 46)
	orbit.pressed.connect(func() -> void: camera_switch.emit())
	var plus := _button(links, "＋", 46)
	plus.custom_minimum_size.x = 45
	plus.pressed.connect(func() -> void: zoom_requested.emit(-2.4))
	var minus := _button(links, "−", 46)
	minus.custom_minimum_size.x = 45
	minus.pressed.connect(func() -> void: zoom_requested.emit(2.4))
	orbit_tools.assign([orbit, plus, minus])
	_build_driving()
	_build_map()
	if career:
		_build_result()
	transition = _panel()
	root.add_child(transition)
	transition.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	transition.offset_left = -235
	transition.offset_right = 235
	transition.offset_top = -35
	transition.offset_bottom = 35
	transition_label = _label(_column(transition, 0, 18), "", 25, ACCENT)
	transition_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	transition.hide()
	driving.hide()

func _option(parent: Control, height := 42) -> OptionButton:
	var option := OptionButton.new()
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	option.custom_minimum_size.y = height
	option.get_popup().max_size.y = 475
	option.get_popup().add_theme_constant_override("v_separation", 16)
	parent.add_child(option)
	return option

func _build_freight(parent: Control) -> void:
	haul_row = HBoxContainer.new()
	haul_row.add_theme_constant_override("separation", 6)
	parent.add_child(haul_row)
	trailer_picker = _option(haul_row)
	train_picker = _option(haul_row)
	for i in range(1, 6):
		train_picker.add_item("%d remolque%s" % [i, "" if i == 1 else "s"])
	cargo_picker = _option(parent)
	destination_picker = _option(parent)
	trailer_picker.item_selected.connect(func(i: int) -> void: trailer_selected.emit(i))
	cargo_picker.item_selected.connect(func(i: int) -> void: cargo_selected.emit(i))
	train_picker.item_selected.connect(func(i: int) -> void: train_selected.emit(i + 1))
	destination_picker.item_selected.connect(func(i: int) -> void: contract_selected.emit(i))
	fleet_row = HBoxContainer.new()
	fleet_row.add_theme_constant_override("separation", 6)
	parent.add_child(fleet_row)
	buy_truck = _button(fleet_row, "Comprar tractora", 43)
	buy_trailer = _button(fleet_row, "Comprar remolque", 43)
	expand_yard = _button(fleet_row, "Ampliar terreno", 43)
	upgrade_house = _button(fleet_row, "Mejorar casa", 43)
	for item in [[buy_truck, "truck"], [buy_trailer, "trailer"], [expand_yard, "yard"], [upgrade_house, "house"]]:
		item[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var key: String = item[1]
		item[0].pressed.connect(func() -> void: fleet_requested.emit(key))

func _build_career_menu(frame: VBoxContainer, col: VBoxContainer) -> void:
	var heading := _label(main_menu, "Ruta de Carga Bolivia", 32)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	menu_status = _label(main_menu, "", 22, MUTED)
	menu_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for row in [["Caseta de trabajos", "jobs"], ["Rentar camión y remolque", "rent"], ["Opciones", "options"]]:
		var page: String = row[1]
		var button := _button(main_menu, row[0], 57, page == "jobs")
		button.pressed.connect(func() -> void: menu_changed.emit(page))
	view_base = _button(main_menu, "Ver mi casa", 51)
	view_base.pressed.connect(func() -> void: base_requested.emit())
	settings = VBoxContainer.new()
	settings.add_theme_constant_override("separation", 12)
	col.add_child(settings)
	_label(settings, "Opciones", 27)
	options_control = _button(settings, "Dirección", 50)
	options_control.pressed.connect(func() -> void: control_mode_requested.emit())
	performance_button = _button(settings, "Calidad gráfica", 50)
	performance_button.pressed.connect(func() -> void: performance_requested.emit())
	rental_note = _label(col, "", 18, ACCENT)
	rental_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	work_note = _label(col, "", 20, MUTED)
	work_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	offer_heading.text = "Caseta de trabajos"
	destination_picker.hide()
	offer_heading.add_theme_font_size_override("font_size", 27)
	col.move_child(offer_heading, 0)
	col.move_child(work_note, 1)
	rental_fields.assign([vehicle_picker, vehicle_details, cabin_row, haul_row, fleet_row, rental_note])
	work_fields.assign([offer_heading, cargo_picker, contract_list, route_details])
	rental_confirm = _button(frame, "Confirmar alquiler", 52, true)
	rental_confirm.pressed.connect(func() -> void: rental_confirmed.emit())
	menu_back = _button(frame, "Volver al menú", 48)
	menu_back.pressed.connect(func() -> void: menu_changed.emit("main"))

func set_menu(page: String, equipped: bool, home: bool) -> void:
	at_base = home
	main_menu.visible = page == "main"
	garage_scroll.visible = page != "main"
	if page != menu_page:
		garage_scroll.scroll_vertical = 0
	settings.visible = page == "options"
	for item in rental_fields:
		item.visible = page == "rent"
	cabin_row.visible = page == "rent" and can_choose_cabin
	haul_row.visible = page == "rent" and can_choose_trailer
	fleet_row.visible = page == "rent" and home and fleet_available
	for item in work_fields:
		item.visible = page == "jobs" and (item == offer_heading or equipped)
	cargo_picker.visible = page == "jobs" and equipped and can_choose_trailer
	work_note.visible = page == "jobs"
	work_note.text = ("Elige un trabajo, tómalo y camina hasta tu camión. Engancha el remolque y sal por el portón."
		if equipped else "Renta un camión y un remolque desde el menú para ver los trabajos disponibles.")
	rental_confirm.visible = page == "rent" and home
	menu_back.visible = page != "main"
	depart.visible = page == "jobs" and equipped
	garage_links.visible = page != "options"
	for tool in orbit_tools:
		tool.visible = equipped
	menu_page = page

func set_rental(amount: int, balance: int, unchanged: bool) -> void:
	rental_note.text = "Vehículos listos en el patio." if unchanged else "Alquiler del conjunto · Bs %d" % amount
	if not at_base:
		rental_note.text = "Puedes cambiar de equipo cuando regreses a tu base."
	rental_confirm.disabled = unchanged or amount > balance
	rental_confirm.text = "Preparar en el patio" if amount == 0 else "Confirmar alquiler · Bs %d" % amount

func choose_home(options: Array, keys: Array, styles: Array, descriptions: Array) -> void:
	garage.hide()
	driving.hide()
	home_panel = _panel()
	root.add_child(home_panel)
	home_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	home_panel.offset_left = -556
	home_panel.offset_right = 556
	home_panel.offset_top = -310
	home_panel.offset_bottom = 310
	var col := _column(home_panel, 12, 24)
	_label(col, "¿Dónde estará tu base?", 34)
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 24)
	col.add_child(row)
	var home_map := BoliviaMap.new()
	home_map.custom_minimum_size = Vector2(654, 460)
	home_map.mouse_filter = Control.MOUSE_FILTER_STOP
	row.add_child(home_map)
	home_map.set_base_options(keys)
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 13)
	row.add_child(side)
	_label(side, "Localidad", 22)
	var choice := _option(side, 53)
	for label in options:
		choice.add_item(label)
	choice.select(-1)
	choice.text = "Elige una localidad"
	var next := _button(side, "Elegir casa", 52, true)
	next.disabled = true
	choice.item_selected.connect(func(index: int) -> void:
		home_map.select_base(keys[index])
		next.disabled = false)
	home_map.base_selected.connect(func(key: String) -> void:
		choice.select(keys.find(key))
		next.disabled = false)
	_label(side, "Puntos verdes · Bases disponibles\nEscala vial " + _map_scale(), 17, MUTED)
	var house_page := _panel()
	root.add_child(house_page)
	house_page.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	house_page.offset_left = 24
	house_page.offset_right = 460
	house_page.offset_top = 54
	house_page.offset_bottom = -54
	house_page.hide()
	var houses := _column(house_page, 12, 22)
	_label(houses, "Elige tu casa", 31)
	var town_label := _label(houses, "", 21, MUTED)
	var group := ButtonGroup.new()
	var current := [0]
	for i in styles.size():
		var button := _button(houses, String(styles[i]) + "\n" + String(descriptions[i]), 69)
		button.toggle_mode = true
		button.button_group = group
		button.set_pressed_no_signal(i == 0)
		button.pressed.connect(func() -> void:
			current[0] = i
			house_preview.emit(i))
	next.pressed.connect(func() -> void:
		town_label.text = options[choice.selected]
		home_panel.hide()
		house_page.show()
		house_preview.emit(current[0]))
	var establish := _button(houses, "Establecer mi base", 53, true)
	establish.pressed.connect(func() -> void:
		house_page.hide()
		home_selected.emit(choice.selected, current[0]))
	var back := _button(houses, "Volver al mapa", 49)
	back.pressed.connect(func() -> void:
		house_page.hide()
		home_panel.show())

func setup_trailers(models: Array) -> void:
	for model: Dictionary in models:
		trailer_picker.add_item("%s · %s" % [model.type, model.name])

func set_freight(model: int, count: int, loads: Array, cargo: int, articulated: bool) -> void:
	can_choose_trailer = articulated
	trailer_picker.select(model)
	train_picker.select(count - 1)
	cargo_picker.clear()
	for load in loads:
		cargo_picker.add_item(load[0])
	cargo_picker.select(cargo)

func set_property(info: Dictionary) -> void:
	garage_title.text = ("Tu casa · " if info.home else "Central de carga · ") + String(info.town)
	wallet.text = "Bs %d  ·  Patio %d/%d  ·  Entregas %d" % [info.balance, info.owned, info.slots, info.done]
	menu_status.text = String(info.town) + "\n" + wallet.text
	vehicle_picker.disabled = not info.home
	day_cab.disabled = not info.home
	sleeper_cab.disabled = not info.home
	fleet_available = info.home
	buy_truck.text = "Ya es tuyo" if info.truck_owned else "Camión\nBs %d" % info.truck_price
	buy_trailer.text = "Ya es tuyo" if info.trailer_owned else "Remolque\nBs %d" % info.trailer_price
	expand_yard.text = "Terreno +1\nBs %d" % info.yard_price
	view_base.visible = info.home and info.modular_home
	upgrade_house.text = ("Casa · Nivel %d\nBs %d" % [info.house_level + 1, info.house_price]
		if info.house_level < info.house_max else "Casa · Nivel %d" % info.house_max)
	buy_truck.disabled = info.truck_owned or info.owned >= info.slots or info.balance < info.truck_price
	buy_trailer.disabled = info.trailer_owned or info.owned >= info.slots or info.balance < info.trailer_price
	expand_yard.disabled = info.slots >= 31 or info.balance < info.yard_price
	upgrade_house.disabled = not info.can_upgrade_house or info.balance < info.house_price

## Texto "Nivel N · XP · Reputación" del encabezado del despacho; lo fija el juego antes de cada refresco.
var progress_text := ""

func set_trailer_requirements(levels: Dictionary, level: int) -> void:
	for i in trailer_picker.item_count:
		var base := trailer_picker.get_item_text(i).get_slice("  ·  nivel ", 0)
		var needed := int(levels.get(i, 1))
		trailer_picker.set_item_text(i, base if needed <= level else "%s  ·  nivel %d" % [base, needed])

func set_garage(vehicle: int, options: Array, selected: int, balance: int, total: int) -> void:
	vehicle_picker.select(vehicle)
	wallet.text = "Bs %d   ·   %d entregas" % [balance, total]
	if career_mode:
		wallet.text += "   ·   " + progress_text
	if career_mode:
		destination_picker.clear()
		for offer in options:
			destination_picker.add_item(String(offer.destination) + " · %.0f km" % offer.km + (" · vacío" if offer.empty else ""))
		destination_picker.select(selected)
		_build_job_cards(options, selected)
		return
	for child in contract_list.get_children():
		contract_list.remove_child(child)
		child.queue_free()
	var group := ButtonGroup.new()
	for i in options.size():
		var job: Dictionary = options[i]
		var button := _button(contract_list, "%s  ·  Bs %d" % [job.cargo, job.pay], 47)
		button.toggle_mode = true
		button.button_group = group
		button.set_pressed_no_signal(i == selected)
		button.pressed.connect(func() -> void: contract_selected.emit(i))

func set_vehicle(description: String) -> void:
	vehicle_details.text = description

func set_cabin_options(available: bool, sleeper: bool) -> void:
	can_choose_cabin = available
	cabin_row.visible = available
	if available:
		day_cab.set_pressed_no_signal(not sleeper)
		sleeper_cab.set_pressed_no_signal(sleeper)

func set_job(job: Dictionary, peajes: int) -> void:
	if career_mode:
		route_details.text = "%s · %s\n%.1f km reales · Pago Bs %d" % [
			job.cargo, "carga importada" if job.source == "importado" else ("regreso" if job.empty else "carga nacional"),
			job.km, job.pay]
		depart.text = "Volver a casa sin carga" if job.empty else "Tomar trabajo"
		map_route.text = "%s → %s · %s" % [job.origin, job.destination, _map_scale()]
		map_view.set_itinerary(job.map, job.line)
		return
	route_details.text = "%s → %s\n%s" % [job.origin, job.destination,
		"Reparto local" if peajes == 0 else "%d peaje%s interdepartamental%s" % [peajes, "" if peajes == 1 else "s", "" if peajes == 1 else "es"]]
	map_route.text = "%s  →  %s" % [job.origin, job.destination]
	map_view.set_itinerary(job.map)

func show_garage(value: bool) -> void:
	garage.visible = value
	driving.visible = not value
	map_panel.hide()
	if value and not career_mode:
		depart.grab_focus()

func update_drive(department: String, leg: int, legs: int, a_speed: float, gear: String, task: String,
		meters: float, action_text: String, action_allowed: bool, view_name: String, top_kmh := 110.0) -> void:
	area_label.text = "%s · %d/%d" % [department, leg, legs]
	_set_speed_compact(view_name == "Cabina")
	speedometer.set_values(absf(a_speed) * 3.6, top_kmh, gear, cruise_kmh, parked)
	task_label.text = task
	marker_label.text = ("%.1f km reales" % (maxf(0.0, meters) * km_per_meter)) if career_mode and meters > 200.0 else "%d m" % maxi(0, roundi(meters))
	camera_label.text = view_name
	action.text = action_text
	action.disabled = not action_allowed
	action.visible = action_allowed

## En la vista de cabina el velocímetro pasa a una lectura compacta sobre los botones de dirección (a la izquierda),
## para que los relojes reales del tablero queden a la vista; en Exterior y Techo vuelve al centro.
func _set_speed_compact(value: bool) -> void:
	if value == speed_compact or speed_dock == null:
		return
	speed_compact = value
	speedometer.compact = value
	if value:
		speed_dock.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
		speed_dock.offset_left = 24
		speed_dock.offset_right = 224
		speed_dock.offset_top = -420
		speed_dock.offset_bottom = -316
		speedometer.custom_minimum_size = Vector2(104, 104)
		(speed_dock.get_child(0) as HBoxContainer).alignment = BoxContainer.ALIGNMENT_BEGIN
	else:
		speed_dock.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		speed_dock.offset_left = -140
		speed_dock.offset_right = 140
		speed_dock.offset_top = -190
		speed_dock.offset_bottom = -24
		speedometer.custom_minimum_size = Vector2(184, 166)
		(speed_dock.get_child(0) as HBoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER

func blocks_camera_gesture(at: Vector2) -> bool:
	for dock in camera_input_docks:
		if dock.is_visible_in_tree() and dock.get_global_rect().has_point(at):
			return true
	return false

func set_notice(message: String) -> void:
	notification.add_theme_font_size_override("font_size", 17)
	notification.text = message
	notification.visible = not message.is_empty()

func update_truck(fuel: float, tank: float, head: bool, indicator: int,
		can_use_trailer: bool, attached: bool, can_hitch: bool) -> void:
	var level := clampf(fuel / maxf(tank, 1.0), 0.0, 1.0)
	fuel_bar.value = level
	fuel_label.text = "%d%%" % roundi(level * 100.0)
	_tint_bar(fuel_bar, Color("ff917b") if level < 0.25 else Color("7dc9bf"))
	left_blink.set_pressed_no_signal(indicator < 0)
	right_blink.set_pressed_no_signal(indicator > 0)
	head_button.set_pressed_no_signal(head)
	# Acciones contextuales: solo aparecen cuando aplican.
	hitch_button.visible = can_use_trailer and can_hitch and (attached or not action.visible)
	hitch_button.text = "Soltar" if attached else "Enganchar"

func update_rest(rested: float, has_sleeper: bool, can_sleep: bool, active: bool) -> void:
	sleeping = active
	(rest_meter.get_meta("title") as Label).text = "Durmiendo" if active else "Descanso"
	rest_status.text = "%d%%" % roundi(rested * 100.0)
	rest_meter.value = rested
	_tint_bar(rest_meter, Color("8fb6ff") if rested > 0.25 else Color("ff917b"))
	sleep_button.visible = has_sleeper
	sleep_button.disabled = not can_sleep
	sleep_button.tooltip_text = "Detén el camión para dormir" if rested < 0.9999 else "Descanso completo"

func show_loading(message: String) -> void:
	transition_label.text = message
	transition.visible = not message.is_empty()
	drive_touch.visible = not transition.visible and not map_panel.visible

func toggle_map() -> void:
	if transition.visible or sleeping:
		return
	map_panel.visible = not map_panel.visible
	drive_touch.visible = not map_panel.visible
	map_toggled.emit()

func drive_status(engine: float, brakes: float, life: float, puncture: bool, park: bool, speed: float, gear: String) -> void:
	engine_bar.value = clampf(engine / 120.0, 0.0, 1.0)
	(engine_bar.get_meta("value") as Label).text = "%.0f°" % engine
	_tint_bar(engine_bar, Color("ff917b") if engine >= 110.0 else Color("7dc9bf"))
	brake_bar.value = clampf(brakes / 420.0, 0.0, 1.0)
	(brake_bar.get_meta("value") as Label).text = "%.0f°" % brakes
	_tint_bar(brake_bar, Color("ff917b") if brakes >= 405.0 else Color("7dc9bf"))
	tire_bar.value = 0.0 if puncture else life
	health.text = "PINCH." if puncture else "%d%%" % roundi(life * 100)
	health.modulate = Color("ff917b") if puncture else Color.WHITE
	_tint_bar(tire_bar, Color("ff917b") if puncture or life < 0.25 else Color("7dc9bf"))
	gear_button.glyph = gear
	gear_button.queue_redraw()
	handbrake.set_pressed_no_signal(park)
	handbrake.queue_redraw()
	cruise.set_pressed_no_signal(speed > 0.0)
	cruise.queue_redraw()
	cruise_kmh = speed * 3.6
	parked = park
	speedometer.set_values(speedometer.kmh, speedometer.top_kmh, gear, cruise_kmh, parked)

func set_damage(text: String) -> void:
	if damage_label == null:
		return
	damage_label.text = text
	damage_label.visible = text != ""

func set_control_mode(wheel: bool) -> void:
	if options_control != null:
		options_control.text = "Dirección · " + ("Volante" if wheel else "Flechas")
	if not wheel:
		steering_wheel.release_wheel()
	arrows.visible = not wheel
	steering_wheel.visible = wheel

## Nivel del freno motor (0 apagado, 1 bajo, 2 alto): letra en el botón y estado en el aviso.
func set_engine_brake(level: int) -> void:
	if engine_brake == null:
		return
	var clamped := clampi(level, 0, 2)
	engine_brake.glyph = ["", "I", "II"][clamped]
	engine_brake.lit = clamped > 0
	engine_brake.tooltip_text = "Freno motor: " + ["apagado", "nivel I", "nivel II"][clamped] + " (tecla B)"
	engine_brake.queue_redraw()

func _build_driving() -> void:
	driving = Control.new()
	root.add_child(driving)
	driving.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	driving.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drive_touch = Control.new()
	driving.add_child(drive_touch)
	drive_touch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	drive_touch.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Arriba a la izquierda: minimapa circular y estado del tramo.
	var map_dock := _dock(drive_touch, Control.PRESET_TOP_LEFT, Rect2(24, 18, 176, 0))
	var map_col := VBoxContainer.new()
	map_col.add_theme_constant_override("separation", 5)
	map_dock.add_child(map_col)
	minimap = RouteMinimap.new()
	minimap.name = "Minimapa"
	minimap.custom_minimum_size = Vector2(176, 176)
	minimap.tooltip_text = "Abrir mapa de Bolivia"
	minimap.pressed.connect(toggle_map)
	map_col.add_child(minimap)
	var map_card := _pill()
	map_col.add_child(map_card)
	var map_text := _column(map_card, 0, 5)
	area_label = _label(map_text, "", 16, ACCENT)
	area_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	area_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	marker_label = _label(map_text, "", 16, MUTED)
	marker_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	# Arriba a la derecha: herramientas con iconos y medidores compactos.
	var tools_dock := _dock(drive_touch, Control.PRESET_TOP_RIGHT, Rect2(-362, 18, 340, 0))
	var tools := _panel()
	tools_dock.add_child(tools)
	var tools_col := _column(tools, 6, 10)
	var tool_row := HBoxContainer.new()
	tool_row.add_theme_constant_override("separation", 5)
	tools_col.add_child(tool_row)
	camera_label = _icon(tool_row, "camera", "Exterior", 90)
	camera_label.tooltip_text = "Cambiar cámara (C)"
	camera_label.pressed.connect(func() -> void: camera_switch.emit())
	head_button = _icon(tool_row, "lights", "Faros", 90)
	head_button.toggle_mode = true
	map_button = _icon(tool_row, "map", "Mapa" if career_mode else "Garaje", 90)
	map_button.pressed.connect(func() -> void: garage_requested.emit())
	sleep_button = _icon(tool_row, "sleep", "Dormir", 90)
	sleep_button.pressed.connect(func() -> void: rest_requested.emit())
	for button in [camera_label, head_button, map_button, sleep_button]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var meter_grid := GridContainer.new()
	meter_grid.columns = 5
	meter_grid.add_theme_constant_override("h_separation", 6)
	meter_grid.add_theme_constant_override("v_separation", 2)
	tools_col.add_child(meter_grid)
	fuel_bar = _gauge(meter_grid, "Diésel", Color("7dc9bf"))
	fuel_label = fuel_bar.get_meta("value") as Label
	engine_bar = _gauge(meter_grid, "Motor", Color("7dc9bf"))
	brake_bar = _gauge(meter_grid, "Frenos", Color("7dc9bf"))
	tire_bar = _gauge(meter_grid, "Llantas", Color("7dc9bf"))
	health = tire_bar.get_meta("value") as Label
	rest_meter = _gauge(meter_grid, "Descanso", Color("8fb6ff"))
	rest_status = rest_meter.get_meta("value") as Label
	for bar in [engine_bar, brake_bar, tire_bar]:
		(bar.get_parent() as Control).visible = career_mode
	damage_label = _label(tools_col, "", 13, Color("ff917b"))
	damage_label.visible = false

	# Arriba al centro: tarea actual y avisos.
	var mission_dock := _dock(drive_touch, Control.PRESET_CENTER_TOP, Rect2(-210, 18, 420, 0))
	var mission_card := _panel()
	mission_dock.add_child(mission_card)
	var mission_col := _column(mission_card, 0, 8)
	task_label = _label(mission_col, "", 20)
	task_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	task_label.max_lines_visible = 2
	task_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notification = _label(mission_col, "", 17, ACCENT)
	notification.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notification.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	notification.hide()
	# Progreso hacia la siguiente parada: nombre, distancia y barra fina.
	var progress_row := HBoxContainer.new()
	progress_row.add_theme_constant_override("separation", 10)
	mission_col.add_child(progress_row)
	# Icono del próximo punto de interés (surtidor, hotel o peaje) junto al texto de progreso.
	next_poi_icon = MeterIcon.new()
	next_poi_icon.custom_minimum_size = Vector2(26, 26)
	next_poi_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	next_poi_icon.visible = false
	progress_row.add_child(next_poi_icon)
	route_next = _label(progress_row, "", 18, MUTED)
	route_next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	route_next.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	route_bar = RouteBar.new()
	route_bar.custom_minimum_size = Vector2(170, 14)
	route_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	progress_row.add_child(route_bar)

	# Abajo al centro: límite de velocidad, velocímetro y acciones contextuales (solo cuando aplican).
	speed_dock = _dock(drive_touch, Control.PRESET_CENTER_BOTTOM, Rect2(-140, -190, 280, 166))
	var speed_row := HBoxContainer.new()
	speed_row.alignment = BoxContainer.ALIGNMENT_CENTER
	speed_row.add_theme_constant_override("separation", 8)
	speed_dock.add_child(speed_row)
	speed_sign = _limit_sign(speed_row)
	speedometer = Speedometer.new()
	speedometer.custom_minimum_size = Vector2(184, 166)
	speed_row.add_child(speedometer)
	# Tarjeta de aviso bajo la tarjeta de misión.
	alert_card = PanelContainer.new()
	alert_card.add_theme_stylebox_override("panel", _box_style(Color("10242bf0"), ACCENT, 14, 2))
	var alert_row := HBoxContainer.new()
	alert_row.add_theme_constant_override("separation", 10)
	alert_card.add_child(alert_row)
	alert_icon = MeterIcon.new()
	alert_icon.custom_minimum_size = Vector2(40, 40)
	alert_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	alert_row.add_child(alert_icon)
	alert_text = Label.new()
	alert_text.add_theme_font_size_override("font_size", 22)
	alert_text.add_theme_color_override("font_color", ACCENT)
	alert_row.add_child(alert_text)
	var alert_dock := _dock(drive_touch, Control.PRESET_CENTER_TOP, Rect2(-170, 124, 340, 0))
	alert_dock.add_child(alert_card)
	alert_card.hide()
	# Flecha de guía hacia el remolque (dibujada sobre la vista, sin recibir toques).
	guide = Control.new()
	drive_touch.add_child(guide)
	guide.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	guide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	guide.draw.connect(_draw_guide)
	guide.visible = false
	var action_dock := _dock(drive_touch, Control.PRESET_CENTER_BOTTOM, Rect2(-200, -274, 400, 76))
	action_row = HBoxContainer.new()
	action_row.alignment = BoxContainer.ALIGNMENT_CENTER
	action_row.add_theme_constant_override("separation", 8)
	action_dock.add_child(action_row)
	action = _button(action_row, "Cargar", 70, true)
	action.custom_minimum_size.x = 210
	action.add_theme_font_size_override("font_size", 24)
	action.pressed.connect(func() -> void: interact.emit())
	hitch_button = _icon(action_row, "hitch", "Soltar", 70)
	# "Soltar" pasa a la franja derecha (no encima del velocímetro); se reubica abajo.
	hitch_button.custom_minimum_size.x = 112

	# Abajo a la izquierda: intermitentes y volante o flechas.
	var left := _dock(drive_touch, Control.PRESET_BOTTOM_LEFT, Rect2(24, -300, 332, 276))
	var left_stack := VBoxContainer.new()
	# Separaciones amplias: un pulgar toca una sola flecha o un solo intermitente.
	left_stack.add_theme_constant_override("separation", 36)
	left_stack.alignment = BoxContainer.ALIGNMENT_END
	left.add_child(left_stack)
	var signal_row := HBoxContainer.new()
	signal_row.add_theme_constant_override("separation", 28)
	left_stack.add_child(signal_row)
	left_blink = _icon(signal_row, "left", "", 84)
	right_blink = _icon(signal_row, "right", "", 84)
	for button in [left_blink, right_blink]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var left_row := HBoxContainer.new()
	left_row.add_theme_constant_override("separation", 44)
	left_stack.add_child(left_row)
	arrows = left_row
	_pedal(left_row, "", "truck_left", 144, 140, Color("5a7a86"), -1)
	_pedal(left_row, "", "truck_right", 144, 140, Color("5a7a86"), 1)
	steering_wheel = SteeringWheel.new()
	steering_wheel.custom_minimum_size = Vector2(250, 150)
	left_stack.add_child(steering_wheel)
	steering_wheel.hide()

	# Abajo a la derecha: ayudas de conducción y pedales grandes.
	var right := _dock(drive_touch, Control.PRESET_BOTTOM_RIGHT, Rect2(-504, -416, 480, 392))
	var right_stack := VBoxContainer.new()
	right_stack.add_theme_constant_override("separation", 20)
	right_stack.alignment = BoxContainer.ALIGNMENT_END
	right.add_child(right_stack)
	# "Soltar" en su propia fila encima de los botones de conducción (la fila de cuatro no crece).
	var hitch_row := HBoxContainer.new()
	hitch_row.alignment = BoxContainer.ALIGNMENT_END
	right_stack.add_child(hitch_row)
	var driving_options := HBoxContainer.new()
	driving_options.alignment = BoxContainer.ALIGNMENT_END
	driving_options.add_theme_constant_override("separation", 20)
	right_stack.add_child(driving_options)
	handbrake = _icon(driving_options, "park", "Freno mano", 92)
	handbrake.toggle_mode = true
	# Freno de mano puesto: botón rojo e inconfundible.
	handbrake.add_theme_stylebox_override("pressed", _box_style(Color("b8322a"), Color("ffb4a8"), 14, 3))
	# Texto en blanco y bajo el icono P (el icono queda arriba, el subtítulo más abajo).
	handbrake.add_theme_color_override("font_pressed_color", Color.WHITE)
	for state in ["normal", "hover", "pressed"]:
		(handbrake.get_theme_stylebox(state, "Button") as StyleBoxFlat).content_margin_top = 56.0
	engine_brake = _icon(driving_options, "jake", "Freno motor", 92)
	gear_button = _icon(driving_options, "gear", "Marcha", 92)
	cruise = _icon(driving_options, "cruise", "Crucero", 92)
	for toggle in [handbrake, engine_brake]:
		toggle.custom_minimum_size.x = 112
	for toggle in [gear_button, cruise]:
		toggle.custom_minimum_size.x = 96
	cruise.toggle_mode = true
	# Freno motor también fuera de carrera; mano, marcha y crucero solo en carrera (como antes).
	driving_options.visible = true
	hitch_button.reparent(hitch_row, false)
	handbrake.visible = career_mode
	gear_button.visible = career_mode
	cruise.visible = career_mode
	handbrake.pressed.connect(func() -> void: handbrake_requested.emit())
	engine_brake.pressed.connect(func() -> void: engine_brake_requested.emit())
	gear_button.pressed.connect(func() -> void: transmission_requested.emit())
	cruise.pressed.connect(func() -> void: cruise_requested.emit())
	set_engine_brake(0)
	var right_row := HBoxContainer.new()
	right_row.add_theme_constant_override("separation", 24)
	right_row.alignment = BoxContainer.ALIGNMENT_END
	right_stack.add_child(right_row)
	_pedal(right_row, "FRENO" if career_mode else "FRENO / R", "truck_brake", 168, 156, Color("a85a52"))
	_pedal(right_row, "ACELERAR", "truck_accel", 196, 176, Color("4f8f6c"))
	camera_input_docks.assign([map_dock, tools_dock, mission_card, speed_dock, action, hitch_button, left, right])
	for item in [left_blink, right_blink]:
		item.toggle_mode = true
	left_blink.pressed.connect(func() -> void: light_requested.emit(-1))
	right_blink.pressed.connect(func() -> void: light_requested.emit(1))
	head_button.pressed.connect(func() -> void: light_requested.emit(0))
	hitch_button.pressed.connect(func() -> void: hitch_requested.emit())

func _build_map() -> void:
	map_panel = _panel()
	root.add_child(map_panel)
	map_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	map_panel.offset_left = -568
	map_panel.offset_right = -24
	map_panel.offset_top = -294
	map_panel.offset_bottom = 294
	var col := _column(map_panel, 9, 20)
	var header := HBoxContainer.new()
	col.add_child(header)
	var map_title := _label(header, "Bolivia", 30)
	map_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var zoom_out := _button(header, "−", 46)
	var zoom_in := _button(header, "+", 46)
	var close := _button(header, "Cerrar mapa", 46)
	close.pressed.connect(toggle_map)
	map_view = BoliviaMap.new()
	map_view.custom_minimum_size = Vector2(470, 405)
	map_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_view.mouse_filter = Control.MOUSE_FILTER_STOP
	col.add_child(map_view)
	zoom_out.pressed.connect(func() -> void: map_view.change_zoom(1.0 / 1.45))
	zoom_in.pressed.connect(func() -> void: map_view.change_zoom(1.45))
	map_route = _label(col, "", 18, ACCENT)
	map_route.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label(col, _map_scale() + "  ·  Toca una provincia  ·  © OpenStreetMap, OCHA/HDX", 15, MUTED)
	map_panel.hide()

func _pedal(parent: Control, title: String, input_action: String, width: float, height: float,
		tint: Color, arrow := 0) -> void:
	var pedal := PedalButton.new()
	pedal.custom_minimum_size = Vector2(width, height)
	parent.add_child(pedal)
	pedal.setup(input_action, title, tint, arrow)

func _icon(parent: Control, kind: String, caption := "", height := 60.0) -> HudButton:
	var button := HudButton.new()
	parent.add_child(button)
	button.setup(kind, caption, height)
	return button

## Límite de velocidad (0 = sin señal), progreso 0..1 y distancia (km) a la siguiente parada.
func set_route_info(limit_kmh: float, progress: float, next_name: String, next_km: float, poi_kind := "", poi_km := 0.0) -> void:
	if speed_sign == null:
		return
	next_poi_icon.visible = not poi_kind.is_empty()
	if next_poi_icon.visible:
		next_poi_icon.kind = poi_kind
		next_poi_icon.tint = ACCENT
	speed_sign.visible = limit_kmh > 0.0
	var limit_text := "%d" % roundi(limit_kmh)
	if speed_limit.text != limit_text:
		speed_limit.text = limit_text
	# Sin siguiente parada (fuera de carretera) se ocultan la barra y su texto.
	var has_next := not next_name.is_empty()
	route_next.visible = has_next
	route_bar.visible = has_next
	if not has_next:
		return
	route_bar.value = clampf(progress, 0.0, 1.0)
	var next_text := "%s · %.0f km" % [next_name.to_upper(), next_km]
	if route_next.text != next_text:
		route_next.text = next_text

## Escala vial de corridors.json (p. ej. "1:10"), leída una vez.
static var _scale_text := ""
func _map_scale() -> String:
	if _scale_text.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://games/french-truck/data/corridors.json"))
		_scale_text = "1:%d" % int((data as Dictionary).get("scale", 10)) if data is Dictionary else "1:10"
	return _scale_text

## Tarjeta de aviso (peaje o estación): icono, fondo propio y distancia grande; 4 s.
func set_alert(message: String, kind := "toll", seconds := 4.0) -> void:
	if alert_card == null:
		return
	alert_icon.kind = kind
	alert_text.text = message
	alert_card.show()
	alert_token += 1
	var token := alert_token
	get_tree().create_timer(seconds).timeout.connect(func() -> void:
		if token == alert_token:
			alert_card.hide())

## Flecha de guía: `direction` en pantalla desde el centro hacia el remolque; `meters` 0 la oculta.
func set_guide(direction: Vector2, meters: float) -> void:
	if guide == null:
		return
	guide_dir = direction.normalized() if direction.length() > 0.001 else Vector2.ZERO
	guide_m = meters
	guide.visible = meters > 0.0 and guide_dir != Vector2.ZERO
	guide.queue_redraw()

func _draw_guide() -> void:
	var at := Vector2(guide.size.x * 0.5, guide.size.y * 0.30)
	var dir := guide_dir
	var side := dir.orthogonal()
	var tip := at + dir * 38.0
	guide.draw_colored_polygon(PackedVector2Array([tip, at - dir * 6.0 + side * 22.0, at - dir * 6.0 - side * 22.0]), ACCENT)
	var font := guide.get_theme_default_font()
	var label := "%d m" % roundi(guide_m)
	var extent := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20)
	guide.draw_string(font, at + Vector2(-extent.x * 0.5, 58.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, TEXT)

func _limit_sign(parent: Control) -> PanelContainer:
	var sign := PanelContainer.new()
	sign.custom_minimum_size = Vector2(80, 80)
	sign.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var style := StyleBoxFlat.new()
	style.bg_color = Color("f4f1e8")
	style.border_color = Color("d0312d")
	style.set_border_width_all(7)
	style.set_corner_radius_all(40)
	sign.add_theme_stylebox_override("panel", style)
	speed_limit = Label.new()
	speed_limit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	speed_limit.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	speed_limit.add_theme_font_size_override("font_size", 30)
	speed_limit.add_theme_color_override("font_color", INK)
	sign.add_child(speed_limit)
	sign.visible = false
	parent.add_child(sign)
	return sign

## Medidor compacto: icono dibujado, barra fina de 4 px y valor a 14 px en una celda.
const METER_KIND := {"Diésel": "fuel", "Motor": "engine", "Frenos": "brake", "Llantas": "tyre", "Descanso": "rest"}

func _gauge(parent: Control, title: String, color: Color) -> ProgressBar:
	var cell := VBoxContainer.new()
	cell.add_theme_constant_override("separation", 2)
	cell.tooltip_text = title
	parent.add_child(cell)
	var icon := MeterIcon.new()
	icon.kind = METER_KIND.get(title, "fuel")
	icon.tint = color
	icon.custom_minimum_size = Vector2(44, 34)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cell.add_child(icon)
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(52, 4)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bar.max_value = 1.0
	bar.step = 0.0
	bar.show_percentage = false
	bar.add_theme_stylebox_override("background", _box_style(INK, INK, 2, 0))
	bar.add_theme_stylebox_override("fill", _box_style(color, color, 2, 0))
	cell.add_child(bar)
	var value_label := _label(cell, "", 14, MUTED)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# El título queda oculto (update_rest lo cambia a "Durmiendo"); se guarda como metadato.
	var name_label := Label.new()
	name_label.visible = false
	cell.add_child(name_label)
	bar.set_meta("value", value_label)
	bar.set_meta("title", name_label)
	return bar

func _tint_bar(bar: ProgressBar, color: Color) -> void:
	var fill := bar.get_theme_stylebox("fill") as StyleBoxFlat
	if fill != null and fill.bg_color != color:
		fill.bg_color = color
		fill.border_color = color

func _pill() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box_style(Color("10242bd8"), Color("527471"), 14, 1))
	return panel

func _dock(parent: Control, preset: int, rect: Rect2) -> MarginContainer:
	var slot := MarginContainer.new()
	parent.add_child(slot)
	slot.set_anchors_and_offsets_preset(preset)
	slot.offset_left = rect.position.x
	slot.offset_top = rect.position.y
	slot.offset_right = rect.end.x
	slot.offset_bottom = rect.end.y
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return slot

func _panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box_style(Color("10242bea"), Color("527471"), 17, 1))
	return panel

func _column(parent: Control, separation: int, padding: int) -> VBoxContainer:
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, padding)
	parent.add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", separation)
	margin.add_child(col)
	return col

func _label(parent: Control, message: String, font_size: int, color := TEXT) -> Label:
	var label := Label.new()
	label.text = message
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func _button(parent: Control, title: String, height: float, accent := false) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = height
	if accent:
		button.add_theme_stylebox_override("normal", _box_style(ACCENT, ACCENT, 10, 0))
		button.add_theme_stylebox_override("hover", _box_style(Color("ffe0a4"), ACCENT, 10, 0))
		button.add_theme_stylebox_override("pressed", _box_style(Color("e0a856"), ACCENT, 10, 0))
		for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
			button.add_theme_color_override(state, INK)
	parent.add_child(button)
	return button

func _theme() -> Theme:
	var value := Theme.new()
	value.default_font_size = 18
	value.set_stylebox("normal", "Button", _box_style(Color("243d43"), Color("54716e"), 10, 1))
	value.set_stylebox("hover", "Button", _box_style(Color("36575b"), Color("769691"), 10, 1))
	value.set_stylebox("pressed", "Button", _box_style(Color("345557"), ACCENT, 10, 2))
	value.set_stylebox("disabled", "Button", _box_style(Color("22383c"), Color("395256"), 10, 1))
	var focus := _box_style(Color.TRANSPARENT, ACCENT, 10, 2)
	value.set_stylebox("focus", "Button", focus)
	value.set_color("font_color", "Button", TEXT)
	value.set_color("font_hover_color", "Button", TEXT)
	value.set_color("font_pressed_color", "Button", ACCENT)
	value.set_color("font_disabled_color", "Button", MUTED)
	return value

func _box_style(color: Color, border: Color, radius: int, border_width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 12
	style.content_margin_right = 12
	return style

# --- job cards and delivery result (career) -------------------------------------------------

const MAX_CARDS := 48

func _build_job_cards(options: Array, selected: int) -> void:
	for child in contract_list.get_children():
		contract_list.remove_child(child)
		child.queue_free()
	var group := ButtonGroup.new()
	for i in mini(options.size(), MAX_CARDS):
		var offer: Dictionary = options[i]
		var card := Button.new()
		card.toggle_mode = true
		card.button_group = group
		card.custom_minimum_size = Vector2(0, 66)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.set_pressed_no_signal(i == selected)
		var locked := bool(offer.get("locked", false))
		card.disabled = locked
		if locked:
			card.modulate = Color(1, 1, 1, 0.5)
		contract_list.add_child(card)
		var margin := MarginContainer.new()
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for side in ["left", "right", "top", "bottom"]:
			margin.add_theme_constant_override("margin_" + side, 5)
		card.add_child(margin)
		var rows := VBoxContainer.new()
		rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rows.add_theme_constant_override("separation", 1)
		margin.add_child(rows)
		var top := HBoxContainer.new()
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rows.add_child(top)
		var cargo_icon := MeterIcon.new()
		cargo_icon.kind = _cargo_kind(String(offer.cargo))
		cargo_icon.tint = ACCENT
		cargo_icon.custom_minimum_size = Vector2(30, 28)
		cargo_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		cargo_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_child(cargo_icon)
		var cargo := _label(top, ("Contrato preferente · " if bool(offer.get("premium", false)) else "") + String(offer.cargo), 19, TEXT)
		cargo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cargo.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		cargo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pay := _label(top, ("Bs %d" % int(offer.pay)) if not bool(offer.empty) else "Sin pago", 22, MUTED if locked else ACCENT)
		pay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Dos líneas por tarjeta: carga y pago; origen → destino · distancia (y el estado de regreso).
		var route_text := "%s  →  %s  ·  %.0f km" % [offer.origin, offer.destination, float(offer.km)]
		if bool(offer.empty):
			route_text += "  ·  regreso sin carga"
		if locked:
			route_text += "  ·  " + String(offer.lock_reason)
		elif String(offer.get("tag", "")) != "":
			route_text += "  ·  " + String(offer.tag)
		var route := _label(rows, route_text, 15, TEXT)
		route.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		route.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.pressed.connect(func() -> void: contract_selected.emit(i))

func _build_result() -> void:
	result_panel = _panel()
	root.add_child(result_panel)
	result_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	result_panel.offset_left = -310
	result_panel.offset_right = 310
	result_panel.offset_top = -255
	result_panel.offset_bottom = 255
	var col := _column(result_panel, 10, 26)
	result_title = _label(col, "Entrega completada", 34, ACCENT)
	result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_route = _label(col, "", 22)
	result_route.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_route.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_cargo = _label(col, "", 18, MUTED)
	result_cargo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_pay = _label(col, "", 44, ACCENT)
	result_pay.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_balance = _label(col, "", 20)
	result_balance.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_more = _button(col, "Tomar otra carga desde aquí", 62, true)
	result_more.pressed.connect(func() -> void: result_choice.emit("more"))
	result_home = _button(col, "Volver a la base vacío", 62)
	result_home.pressed.connect(func() -> void: result_choice.emit("base"))
	result_panel.hide()

func show_result(info: Dictionary) -> void:
	garage.hide()
	driving.hide()
	map_panel.hide()
	transition.hide()
	result_title.text = String(info.title)
	result_route.text = String(info.route)
	result_cargo.text = String(info.cargo)
	result_pay.text = ("+ Bs %d" % int(info.pay)) if int(info.pay) > 0 else "Sin pago"
	result_balance.text = "Saldo Bs %d  ·  %d %s" % [int(info.balance), int(info.done), "entrega" if int(info.done) == 1 else "entregas"]
	if int(info.get("xp_gain", 0)) > 0:
		result_balance.text += "\n+%d XP  ·  Nivel %d  ·  Reputación %d" % [int(info.xp_gain), int(info.get("level", 1)), floori(float(info.get("reputation", 50.0)))]
	if bool(info.at_home):
		result_more.text = "Ir a la caseta de trabajos"
		result_home.text = "Ver mi casa"
	else:
		result_more.text = "Tomar otra carga desde aquí"
		result_home.text = "Volver a la base vacío"
	result_panel.show()
	result_more.grab_focus()

func hide_result() -> void:
	if is_instance_valid(result_panel):
		result_panel.hide()

## Icono de la carga según su tipo (dibujado con primitivas, como el resto del HUD).
func _cargo_kind(cargo: String) -> String:
	if cargo.begins_with("Autos"):
		return "car"
	if cargo.begins_with("Ganado"):
		return "livestock"
	if cargo.begins_with("Troncos"):
		return "logs"
	if cargo.begins_with("Sacos"):
		return "sack"
	if cargo.begins_with("Frutas") or cargo.begins_with("Karpil"):
		return "crate"
	return "box"
