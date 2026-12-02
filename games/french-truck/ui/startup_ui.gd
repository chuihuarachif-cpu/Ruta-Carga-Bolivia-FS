extends CanvasLayer
## Menú principal, perfil, alquiler, casas, mapa de base y llegada. La UI de despacho vive en dispatch_ui.gd.
const MapView = preload("res://games/french-truck/ui/bolivia_map.gd")
const UI = preload("res://games/french-truck/ui/ui_theme.gd")
const RuralYard = preload("res://games/french-truck/world/rural_yard.gd")
const HouseModels = preload("res://games/french-truck/houses/house_models.gd")
const TruckView = preload("res://games/french-truck/vehicles/truck_view.gd")
const AmbientAudio = preload("res://games/french-truck/audio/ambient_audio.gd")
const STYLES := HouseModels.STYLES
const ACCENT := UI.ACCENT
const INK := UI.INK
const CARD := UI.PANEL
const TEXT := UI.TEXT
const MUTED := UI.MUTED
const SETTINGS_PATH := "user://french_truck_ui.cfg"
const RENT_TRUCKS: Array[int] = [2, 1]
const FADE := 0.22

var game
var root: Control
var screen: Control
var page := ""
var selected_style := 0
var selected_town := ""
var preview_drag := Vector2.ZERO
var base_node: Node3D
var active := true
var pending_new := false
var preview_level := 1
var volume := 0.8
var rent_truck := 0
var rent_trailer := 0
var rent_order: Array[int] = []
var rent_refresh := Callable()

func begin(host: Node) -> void:
	game = host
	layer = 5
	game.ui.root.hide()
	root = Control.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = game.ui.root.theme
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	volume = load_audio_settings()
	show_main()

# --- Ajustes propios del menú (no tocan el guardado de la carrera) ---

static func load_audio_settings() -> float:
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)
	var master := clampf(float(config.get_value("audio", "master", 0.8)), 0.0, 1.0)
	AmbientAudio.set_volume(float(config.get_value("audio", "ambient", 0.8)))
	_apply_volume(master)
	return master

static func _apply_volume(volume: float) -> void:
	var bus := AudioServer.get_bus_index("Master")
	if bus >= 0:
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(volume, 0.0001)))
		AudioServer.set_bus_mute(bus, volume <= 0.001)

func _save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("audio", "master", volume)
	config.set_value("audio", "ambient", AmbientAudio.volume)
	config.save(SETTINGS_PATH)

# --- Utilidades de interfaz ---

func _reset(next: String, opaque := true, fade := true, backdrop := true) -> VBoxContainer:
	page = next
	if is_instance_valid(screen):
		root.remove_child(screen)
		screen.queue_free()
	screen = Control.new()
	root.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_STOP if opaque else Control.MOUSE_FILTER_IGNORE
	if opaque and backdrop:
		var bg := ColorRect.new()
		bg.color = INK
		screen.add_child(bg)
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var glow := UI.gradient_rect(Color("22394a"), Color(INK, 0.0))
		screen.add_child(glow)
		glow.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		glow.custom_minimum_size.y = 260
	var margins := MarginContainer.new()
	screen.add_child(margins)
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margins.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right"]:
		margins.add_theme_constant_override("margin_" + side, 30)
	margins.add_theme_constant_override("margin_top", 18)
	margins.add_theme_constant_override("margin_bottom", 18)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margins.add_child(col)
	if fade:
		screen.modulate.a = 0.0
		screen.create_tween().tween_property(screen, "modulate:a", 1.0, FADE).set_trans(Tween.TRANS_SINE)
	return col

func _label(parent: Control, value: String, px := 22, tone := TEXT) -> Label:
	return UI.label(parent, value, px, tone)

func _button(parent: Control, value: String, callback: Callable, primary := false, height := 60) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size = Vector2(60, height)
	UI.style_button(button, "primary" if primary else "secondary")
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _space(parent: Control) -> Control:
	var node := Control.new()
	node.size_flags_vertical = Control.SIZE_EXPAND_FILL
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(node)
	return node

func _center(parent: Control, width: float) -> VBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = width
	col.add_theme_constant_override("separation", 12)
	row.add_child(col)
	return col

func _header(col: Control, title: String, back_text: String, back: Callable, right := "") -> HBoxContainer:
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(top)
	var button := _button(top, back_text, back)
	button.custom_minimum_size.x = 150
	UI.style_button(button, "ghost")
	var heading := _label(top, title, 34, ACCENT)
	var font := UI.title_font()
	if font != null:
		heading.add_theme_font_override("font", font)
		heading.add_theme_font_size_override("font_size", 28)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var tail := _label(top, right, 24, MUTED)
	tail.custom_minimum_size.x = 150
	tail.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tail.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return top

func _money(value: int) -> String:
	return "Bs %d" % value

func _clear_base() -> void:
	game.walk_end()
	if is_instance_valid(base_node) and base_node == game.garage_set:
		game._clear_yard()
		if is_instance_valid(game.truck):
			game._remove_truck()
	base_node = null

func _activate() -> void:
	active = true
	root.show()
	game.ui.root.hide()

func _enter_career(section: String) -> void:
	game.walk_end()
	game.ui.map_view.home = game.career.data.home
	active = false
	root.hide()
	base_node = null
	game.ui.root.show()
	game._show_garage()
	game._change_menu(section)

## Tras subir a pie al camión: abre la caseta sin volver a estacionar el equipo.
func _enter_aboard() -> void:
	game.ui.map_view.home = game.career.data.home
	active = false
	root.hide()
	base_node = null
	game.ui.root.show()
	game._change_menu("jobs")

func _save() -> bool:
	game.career.data.startup_version = 1
	return game._save_career()

# --- Vistas 3D ---

func _vehicle_index(id: String, fallback: int) -> int:
	for i in game.vehicles.size():
		if game.vehicles[i].id == id:
			return i
	return fallback

func _trailer_order() -> Array[int]:
	var order: Array[int] = []
	for i in game.career.trailers.size():
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return float(game.career.trailers[a].rate) < float(game.career.trailers[b].rate))
	return order.slice(0, 3)

## Tractora + remolque enganchado, centrados en el origen y mirando a -Z.
func _rig(parent: Node3D, vehicle: int, model: Dictionary) -> Node3D:
	var holder := Node3D.new()
	parent.add_child(holder)
	var truck := TruckView.new()
	holder.add_child(truck)
	var trip := {"train": 1, "model": model, "cargo_id": String(model.loads[0][3])}
	truck.build(true, "", game.vehicles[vehicle], false, trip)
	truck.position.z = -(float(model.rear) - float(model.front)) * 0.5 + 2.4
	truck.connect_trailer()
	truck.suspension(func(_point: Vector3) -> float: return 0.028, 1.0 / 60.0, 0.0, Vector2.ZERO, true)
	var bounds := AABB()
	var first := true
	for node in truck.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var box := holder.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	if not first:
		var middle := bounds.get_center()
		holder.position = Vector3(-middle.x, 0.0, -middle.z)
	return holder

func _style_stage(stage: Dictionary) -> void:
	var view: TextureRect = stage.view
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

## Cordillera de fondo: anillo de relieve con ruido ridged, una sola malla y un material.
func _mountain_range() -> MeshInstance3D:
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.9
	noise.fractal_octaves = 4
	var detail := FastNoiseLite.new()
	detail.seed = 19
	detail.frequency = 2.6
	var segments := 120
	var rings := 5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var grid: Array = []
	for r in rings + 1:
		var row: Array = []
		var t := float(r) / rings
		var radius := lerpf(200.0, 420.0, t)
		for i in segments + 1:
			var angle := TAU * float(i % segments) / segments
			var direction := Vector2(cos(angle), sin(angle))
			var ridge := 1.0 - absf(noise.get_noise_2d(direction.x * 2.2 + 5.0, direction.y * 2.2))
			var crest := 1.0 - absf(detail.get_noise_2d(direction.x * 3.0, direction.y * 3.0 + 11.0))
			var rise := smoothstep(0.0, 0.55, t) * (1.0 - smoothstep(0.80, 1.0, t) * 0.55)
			var height := (ridge * ridge * 95.0 + crest * crest * 22.0) * rise - 4.0
			row.append(Vector3(direction.x * radius, height, direction.y * radius))
		grid.append(row)
	for r in rings:
		for i in segments:
			var a: Vector3 = grid[r][i]
			var b: Vector3 = grid[r][i + 1]
			var c: Vector3 = grid[r + 1][i + 1]
			var d: Vector3 = grid[r + 1][i]
			for point: Vector3 in [a, c, b, a, d, c]:
				var snow := smoothstep(60.0, 95.0, point.y)
				var color := Color("3a2c44").lerp(Color("624858"), smoothstep(0.0, 55.0, point.y))
				st.set_color(color.lerp(Color("c9a69c"), snow * 0.8))
				st.add_vertex(point)
	st.generate_normals()
	var rock := StandardMaterial3D.new()
	rock.vertex_color_use_as_albedo = true
	rock.roughness = 1.0
	rock.cull_mode = BaseMaterial3D.CULL_DISABLED
	var range_node := MeshInstance3D.new()
	range_node.mesh = st.commit()
	range_node.material_override = rock
	range_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return range_node

func _main_scene(parent: Control) -> Control:
	var stage := UI.stage(Vector2i(1024, 576), Color("27528f"), Color("ff9a55"), Color("4f4c3b"), not game.performance_mode)
	var viewport: SubViewport = stage.viewport
	var pivot: Node3D = stage.pivot
	var camera: Camera3D = stage.camera
	var sun: DirectionalLight3D = stage.sun
	parent.add_child(stage.view)
	sun.rotation_degrees = Vector3(-14, 62, 0)
	sun.light_color = Color("ffb26e")
	sun.light_energy = 1.1
	var environment: Environment = (viewport.get_child(0) as WorldEnvironment).environment
	environment.fog_density = 0.0021
	environment.ambient_light_energy = 0.55
	var asphalt := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(46, 0.12, 34)
	var slab_material := StandardMaterial3D.new()
	slab_material.albedo_color = Color("3a3d40")
	slab_material.roughness = 0.9
	slab.material = slab_material
	asphalt.mesh = slab
	asphalt.position.y = 0.0
	viewport.add_child(asphalt)
	viewport.add_child(_mountain_range())
	var rental: Dictionary = game.career.data.rental
	var order := _trailer_order()
	var vehicle := _vehicle_index(String(rental.get("vehicle_id", "")), RENT_TRUCKS[0])
	var model: Dictionary = game.career.trailers[order[0]]
	for i in game.career.trailers.size():
		if game.career.trailers[i].id == rental.get("trailer_id", ""):
			model = game.career.trailers[i]
	_rig(pivot, vehicle, model).rotation_degrees.y = 0.0
	var orbit := Node3D.new()
	viewport.add_child(orbit)
	camera.reparent(orbit)
	camera.fov = 36.0
	camera.position = Vector3(0, 2.6, -24.0)
	camera.look_at_from_position(camera.position, Vector3(0, 2.2, 0), Vector3.UP)
	orbit.rotation.y = -0.9
	var tween := orbit.create_tween().set_loops()
	tween.tween_property(orbit, "rotation:y", 0.35, 12.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(orbit, "rotation:y", -0.9, 12.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var view: TextureRect = stage.view
	view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return view

# --- Menú principal ---

func show_main() -> void:
	_activate()
	_clear_base()
	var col := _reset("main", true, true, false)
	var scene := _main_scene(screen)
	screen.move_child(scene, 0)
	scene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := UI.gradient_rect(Color(0.03, 0.05, 0.08, 0.86), Color(0.03, 0.05, 0.08, 0.0), false)
	screen.add_child(shade)
	screen.move_child(shade, 1)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.anchor_right = 0.62
	shade.offset_right = 0
	var floor_shade := UI.gradient_rect(Color(0.03, 0.05, 0.08, 0.0), Color(0.03, 0.05, 0.08, 0.8))
	screen.add_child(floor_shade)
	screen.move_child(floor_shade, 2)
	floor_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	floor_shade.anchor_top = 0.72
	floor_shade.offset_top = 0
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(top)
	_profile_card(top)
	_space(top).size_flags_vertical = Control.SIZE_FILL
	var spacer_right := top.get_child(top.get_child_count() - 1) as Control
	spacer_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var gear := _rental_chip(top)
	gear.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_space(col)
	var block := _center(col, 440)
	block.get_parent().alignment = BoxContainer.ALIGNMENT_BEGIN
	block.get_parent().add_theme_constant_override("separation", 0)
	var overline := _label(block, "SIMULADOR DE TRANSPORTE", 18, ACCENT)
	overline.add_theme_constant_override("outline_size", 0)
	var title := _label(block, "RUTA DE CARGA", 46, TEXT)
	var heavy := _label(block, "BOLIVIA", 64, ACCENT)
	var font := UI.title_font()
	for node: Label in [title, heavy]:
		if font != null:
			node.add_theme_font_override("font", font)
		node.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
		node.add_theme_constant_override("shadow_offset_y", 3)
	title.add_theme_font_size_override("font_size", 38)
	heavy.add_theme_font_size_override("font_size", 58)
	_label(block, "Construye tu futuro sobre ruedas", 22, MUTED)
	var gap := Control.new()
	gap.custom_minimum_size.y = 20
	block.add_child(gap)
	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	block.add_child(buttons)
	if String(game.career.data.home).is_empty():
		_button(buttons, "Nueva partida", _new_game, true, 66)
	else:
		_button(buttons, "Continuar", _continue_base, true, 66)
	_button(buttons, "Rentar camión y remolque", show_rental)
	_button(buttons, "Opciones", show_options)
	_space(col)
	var footer := _label(col, "FRENCH ARCADE", 16, Color(MUTED, 0.7))
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _new_game() -> void:
	if game.career.data.rental.is_empty():
		pending_new = true
		show_rental()
	else:
		pending_new = false
		show_houses()

func _profile_card(parent: Control) -> Button:
	var card := Button.new()
	card.custom_minimum_size = Vector2(380, 92)
	card.text = ""
	UI.style_card_button(card)
	card.toggle_mode = false
	card.pressed.connect(show_profile)
	parent.add_child(card)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	card.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(row)
	var name := String(game.career.data.driver_name)
	var disc := UI.avatar(row, name, 70)
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 2)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(info)
	_label(info, name, 25, TEXT)
	var grade := UI.progress(game.career.xp())
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(line)
	var level := _label(line, "Nivel %d" % grade.level, 19, ACCENT)
	level.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(line, "%d XP" % grade.xp, 17, MUTED)
	var bar := _bar(float(grade.ratio))
	info.add_child(bar)
	_label(info, UI.reputation_label(game.career.reputation()), 15, MUTED)
	var cash := VBoxContainer.new()
	cash.alignment = BoxContainer.ALIGNMENT_CENTER
	cash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(cash)
	_label(cash, "SALDO", 14, MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label(cash, _money(game.bolivianos), 24, ACCENT)
	return card

func _bar(ratio: float, height := 8) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.value = clampf(ratio, 0.0, 1.0)
	bar.show_percentage = false
	bar.custom_minimum_size.y = height
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", UI.box(Color(1, 1, 1, 0.12), 6, Color(0, 0, 0, 0), 0, 0, 0))
	bar.add_theme_stylebox_override("fill", UI.box(ACCENT, 6, Color(0, 0, 0, 0), 0, 0, 0))
	return bar

func _rental_chip(parent: Control) -> Control:
	var chip := UI.panel(parent, Color(0.07, 0.11, 0.15, 0.82), 12, 12)
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	chip.add_child(column)
	_label(column, "EQUIPO", 14, MUTED)
	var rental: Dictionary = game.career.data.rental
	if rental.is_empty():
		_label(column, "Sin camión ni remolque", 19, UI.BAD)
	else:
		var vehicle: Dictionary = game.vehicles[_vehicle_index(String(rental.vehicle_id), 0)]
		_label(column, String(vehicle.short if vehicle.has("short") else vehicle.name), 19, TEXT)
		for model: Dictionary in game.career.trailers:
			if model.id == rental.trailer_id:
				_label(column, String(model.type), 17, MUTED)
	return chip

# --- Perfil ---

func show_profile() -> void:
	var col := _reset("profile")
	_header(col, "TU PERFIL", "‹ Menú", show_main)
	_space(col)
	var panel := _center(col, 560)
	var card := UI.panel(panel, UI.PANEL, 18, 24)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 14)
	card.add_child(inner)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 18)
	inner.add_child(head)
	UI.avatar(head, String(game.career.data.driver_name), 96)
	var facts := VBoxContainer.new()
	facts.alignment = BoxContainer.ALIGNMENT_CENTER
	facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(facts)
	var grade := UI.progress(game.career.xp())
	_label(facts, "Nivel %d" % grade.level, 34, ACCENT)
	facts.add_child(_bar(float(grade.ratio), 12))
	var xp_text := "%d XP" % grade.xp
	if int(grade.to_next) > 0:
		xp_text += " · faltan %d XP para el nivel %d" % [grade.to_next, grade.level + 1]
	_label(facts, xp_text, 18, MUTED)
	_label(facts, UI.reputation_label(game.career.reputation()), 18, MUTED)
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 12)
	inner.add_child(stats)
	for entry: Array in [["SALDO", _money(game.bolivianos)], ["ENTREGAS", str(game.deliveries)],
			["BASE", "Sin base" if String(game.career.data.home).is_empty() else game.career.name_of(String(game.career.data.home))]]:
		var tile := UI.panel(stats, UI.PANEL_2, 12, 12)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tile_col := VBoxContainer.new()
		tile.add_child(tile_col)
		_label(tile_col, String(entry[0]), 14, MUTED)
		_label(tile_col, String(entry[1]), 22, TEXT)
	_label(inner, "Nombre del conductor", 20, MUTED)
	var field := LineEdit.new()
	field.max_length = 24
	field.custom_minimum_size.y = 58
	field.add_theme_font_size_override("font_size", 24)
	field.add_theme_stylebox_override("normal", UI.box(UI.INK, 12, UI.LINE, 1, 0, 14))
	field.add_theme_stylebox_override("focus", UI.box(UI.INK, 12, ACCENT, 2, 0, 14))
	field.text = String(game.career.data.driver_name)
	inner.add_child(field)
	var status := _label(inner, "", 20, MUTED)
	_button(inner, "Guardar nombre", func() -> void:
		var value := field.text.strip_edges()
		if value.is_empty():
			status.text = "Escribe un nombre."
			return
		var old: String = game.career.data.driver_name
		var old_version: int = game.career.data.startup_version
		game.career.data.driver_name = value
		if _save():
			show_main()
		else:
			game.career.data.driver_name = old
			game.career.data.startup_version = old_version
			status.text = "No se pudo guardar el perfil.", true)
	_space(col)

# --- Opciones ---

func _segment(parent: Control, options: Array, current: int, change: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(row)
	for i in options.size():
		var button := Button.new()
		button.text = String(options[i])
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UI.style_button(button, "primary" if i == current else "secondary", 22)
		button.pressed.connect(func() -> void:
			if i != current:
				change.call(i))
		row.add_child(button)

func _option_row(parent: Control, title: String, detail: String) -> VBoxContainer:
	var card := UI.panel(parent, UI.PANEL, 16, 16)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	card.add_child(box)
	_label(box, title, 24, TEXT)
	if not detail.is_empty():
		_label(box, detail, 18, MUTED)
	return box

func show_options() -> void:
	var col := _reset("options", true, page != "options")
	_header(col, "OPCIONES", "‹ Menú", show_main)
	_space(col)
	var panel := _center(col, 640)
	var quality := _option_row(panel, "Calidad gráfica", "Mínima: para teléfonos de gama baja. Fluida ahorra batería y mantiene los fotogramas estables; Detallada añade brillo y suavizado.")
	var level := 0 if game.minimal_mode else (1 if game.performance_mode else 2)
	_segment(quality, ["Mínima", "Fluida", "Detallada"], level, func(index: int) -> void:
		game.career.data.startup_version = 1
		if index != level:
			game._set_quality(index)
		show_options())
	var shadows := _option_row(panel, "Sombras", "Sombras — apágalas en teléfonos de gama baja: es lo que más consume.")
	_segment(shadows, ["Sí", "No"], 0 if game.shadows_enabled else 1, func(index: int) -> void:
		game.career.data.startup_version = 1
		if (index == 0) != game.shadows_enabled:
			game._toggle_shadows()
		show_options())
	var controls := _option_row(panel, "Controles", "Elige cómo girar: botones de flechas o un volante en pantalla.")
	_segment(controls, ["Flechas", "Volante"], 1 if int(game.career.data.controls) == 1 else 0, func(index: int) -> void:
		game.career.data.startup_version = 1
		if index != int(game.career.data.controls):
			game._toggle_control()
		show_options())
	_volume_row(panel, "Volumen general", volume, func(value: float) -> void:
		volume = value
		_apply_volume(volume))
	_volume_row(panel, "Volumen del ambiente", AmbientAudio.volume, func(value: float) -> void:
		AmbientAudio.set_volume(value))
	_space(col)

## Fila de ajuste con deslizador de volumen (0..1); on_change recibe el valor y se guarda al soltar.
func _volume_row(panel: Control, title: String, initial: float, on_change: Callable) -> void:
	var sound := _option_row(panel, title, "")
	var slider_row := HBoxContainer.new()
	slider_row.add_theme_constant_override("separation", 14)
	sound.add_child(slider_row)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = initial
	slider.custom_minimum_size.y = 44
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.add_theme_stylebox_override("slider", UI.box(Color(1, 1, 1, 0.14), 6, Color(0, 0, 0, 0), 0, 0, 0))
	slider.add_theme_stylebox_override("grabber_area", UI.box(ACCENT, 6, Color(0, 0, 0, 0), 0, 0, 0))
	slider.add_theme_stylebox_override("grabber_area_highlight", UI.box(ACCENT, 6, Color(0, 0, 0, 0), 0, 0, 0))
	for item in ["slider", "grabber_area", "grabber_area_highlight"]:
		(slider.get_theme_stylebox(item) as StyleBoxFlat).content_margin_top = 6
		(slider.get_theme_stylebox(item) as StyleBoxFlat).content_margin_bottom = 6
	slider_row.add_child(slider)
	var readout := _label(slider_row, "%d %%" % roundi(initial * 100.0), 24, ACCENT)
	readout.custom_minimum_size.x = 72
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slider.value_changed.connect(func(value: float) -> void:
		readout.text = "%d %%" % roundi(value * 100.0)
		on_change.call(value))
	slider.drag_ended.connect(func(_changed: bool) -> void: _save_settings())

# --- Alquiler ---

func _spec_line(spec: Dictionary) -> String:
	return "%d hp · máx. %d km/h" % [roundi(float(spec.power) / 745.7), int(spec.top_kmh)]

func _capacity(model: Dictionary) -> String:
	var best := 0
	for load: Array in model.loads:
		best = maxi(best, int(load[1]))
	return "Hasta %d t" % roundi(best / 1000.0)

func _choice_card(parent: Control, title: String, subtitle: String, detail: String, price: String, chosen: Callable) -> Button:
	var card := Button.new()
	card.custom_minimum_size = Vector2(0, 104)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UI.style_card_button(card)
	card.pressed.connect(chosen)
	parent.add_child(card)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	card.add_child(margin)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(row)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.add_theme_constant_override("separation", 1)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(text)
	_label(text, title, 22, TEXT)
	_label(text, subtitle, 16, MUTED)
	_label(text, detail, 16, UI.GOOD)
	var cost := _label(row, price, 22, ACCENT)
	cost.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return card

func show_rental() -> void:
	if not String(game.career.data.home).is_empty():
		_enter_career("rent")
		return
	var col := _reset("rent")
	_header(col, "RENTAR EQUIPO", "‹ Volver", func() -> void:
		pending_new = false
		show_main(), _money(game.bolivianos))
	rent_order = _trailer_order()
	var current: Dictionary = game.career.data.rental
	rent_truck = 0
	rent_trailer = 0
	for i in RENT_TRUCKS.size():
		if game.vehicles[RENT_TRUCKS[i]].id == current.get("vehicle_id", ""):
			rent_truck = i
	for i in rent_order.size():
		if game.career.trailers[rent_order[i]].id == current.get("trailer_id", ""):
			rent_trailer = i
	if pending_new:
		var warn := UI.panel(col, Color("4a3418"), 12, 10)
		var text := _label(warn, "Primero renta tu camión y remolque. Después elegirás tu casa y tu base.", 21, ACCENT)
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(body)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 330
	left.add_theme_constant_override("separation", 10)
	body.add_child(left)
	_label(left, "1 · TRACTORA", 18, MUTED)
	var truck_cards: Array[Button] = []
	var trailer_cards: Array[Button] = []
	var middle := UI.panel(body, UI.PANEL, 18, 6)
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.clip_contents = true
	var stage := UI.stage(Vector2i(800, 500), Color("2f6fb8"), Color("c4d9ea"), Color("6d7a5a"), not game.performance_mode)
	var view: TextureRect = stage.view
	middle.add_child(view)
	view.custom_minimum_size = Vector2(300, 240)
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pivot: Node3D = stage.pivot
	var camera: Camera3D = stage.camera
	camera.fov = 34.0
	camera.position = Vector3(0, 5.0, -27.0)
	camera.look_at_from_position(camera.position, Vector3(0, 1.9, 0), Vector3.UP)
	UI.spin(pivot, 22.0)
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 330
	right.add_theme_constant_override("separation", 10)
	body.add_child(right)
	_label(right, "2 · REMOLQUE", 18, MUTED)
	var bottom := UI.panel(col, UI.PANEL, 16, 12)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 20)
	bottom.add_child(bar)
	var totals := VBoxContainer.new()
	totals.custom_minimum_size.x = 300
	totals.add_theme_constant_override("separation", 0)
	bar.add_child(totals)
	var quote := _label(totals, "", 28, ACCENT)
	var balance := _label(totals, "", 19, MUTED)
	var note := _label(bar, "Tu equipo quedará estacionado en la base que elijas.", 19, MUTED)
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var confirm := _button(bar, "Confirmar alquiler", func() -> void: _confirm_rent(note), true, 64)
	confirm.custom_minimum_size.x = 300
	var refresh := func(rebuild := true) -> void:
		for i in truck_cards.size():
			truck_cards[i].set_pressed_no_signal(i == rent_truck)
		for i in trailer_cards.size():
			trailer_cards[i].set_pressed_no_signal(i == rent_trailer)
		var spec: Dictionary = game.vehicles[RENT_TRUCKS[rent_truck]]
		var model: Dictionary = game.career.trailers[rent_order[rent_trailer]]
		var fee: int = game.career.rental_quote(spec, false, model, 1)
		quote.text = "Total: %s" % _money(fee)
		balance.text = "Saldo: %s" % _money(game.bolivianos)
		balance.add_theme_color_override("font_color", UI.BAD if fee > game.bolivianos else MUTED)
		var proposed := _proposal(spec, model)
		var same: bool = proposed == game.career.data.rental
		confirm.text = "Continuar · Elegir casa" if same else "Confirmar alquiler"
		confirm.disabled = fee > game.bolivianos and not same
		if rebuild:
			for child in pivot.get_children():
				pivot.remove_child(child)
				child.queue_free()
			_rig(pivot, RENT_TRUCKS[rent_truck], model)
	rent_refresh = refresh
	for i in RENT_TRUCKS.size():
		var spec: Dictionary = game.vehicles[RENT_TRUCKS[i]]
		var card := _choice_card(left, String(spec.short if spec.has("short") else spec.name), String(spec.body),
			_spec_line(spec), _money(game.career.TRUCK_RENT), func() -> void:
				rent_truck = i
				refresh.call())
		truck_cards.append(card)
	for i in rent_order.size():
		var model: Dictionary = game.career.trailers[rent_order[i]]
		var card := _choice_card(right, String(model.type), String(model.name), _capacity(model) + " de carga",
			_money(int(model.rent)), func() -> void:
				rent_trailer = i
				refresh.call())
		trailer_cards.append(card)
	refresh.call()

func choose_rent(truck_index: int, trailer_index: int) -> void:
	rent_truck = clampi(truck_index, 0, RENT_TRUCKS.size() - 1)
	rent_trailer = clampi(trailer_index, 0, rent_order.size() - 1)
	if rent_refresh.is_valid():
		rent_refresh.call()

func _proposal(spec: Dictionary, model: Dictionary) -> Dictionary:
	return {"vehicle_id": spec.id, "truck_key": game.career.truck_key(spec, false),
		"sleeper": false, "trailer_id": model.id, "count": 1}

func _confirm_rent(note: Label) -> void:
	var vi: int = RENT_TRUCKS[rent_truck]
	var ti: int = rent_order[rent_trailer]
	var spec: Dictionary = game.vehicles[vi]
	var model: Dictionary = game.career.trailers[ti]
	var proposed := _proposal(spec, model)
	if proposed == game.career.data.rental:
		pending_new = false
		show_houses()
		return
	var fee: int = game.career.rental_quote(spec, false, model, 1)
	if fee > game.bolivianos:
		note.text = "Saldo insuficiente."
		return
	var previous: Dictionary = game.career.data.duplicate(true)
	var money: int = game.bolivianos
	var old_vehicle: int = game.selected_vehicle
	var old_trailer: int = game.trailer_selection
	var old_cabins: Dictionary = game.cabin_preferences.duplicate(true)
	game.bolivianos -= fee
	game.selected_vehicle = vi
	game.trailer_selection = ti
	game.cabin_preferences[spec.id] = false
	game.career.data.rental = proposed
	if _save():
		pending_new = false
		if String(game.career.data.home).is_empty():
			show_houses()
		else:
			show_main()
	else:
		game.career.data = previous
		game.bolivianos = money
		game.selected_vehicle = old_vehicle
		game.trailer_selection = old_trailer
		game.cabin_preferences = old_cabins
		note.text = "No se pudo guardar el alquiler."

# --- Casas ---

func house_path(style: int, level: int) -> String:
	return HouseModels.path(style, level)

func _frame_house(stage: Dictionary, house: Node3D) -> void:
	var bounds := HouseModels.bounds(house)
	var focus := bounds.get_center() if bounds.has_volume() else Vector3(0, 2, 0)
	var distance := maxf(10.0, bounds.size.length() * 1.18)
	var camera: Camera3D = stage.camera
	camera.fov = 40.0
	camera.look_at_from_position(focus + Vector3(0.7, 0.42, 1.0).normalized() * distance, focus, Vector3.UP)
	var floor: MeshInstance3D = stage.floor
	floor.position.y = bounds.position.y - 0.12 if bounds.has_volume() else -0.1

func _house_stage(parent: Control, style: int, level: int, size: Vector2i, always: bool) -> Dictionary:
	var stage := UI.stage(size, Color("3f78bd"), Color("b7d0e6"), Color("6f8658"), always and not game.performance_mode, always)
	# Luz y ambiente contenidos: con la luz por defecto la casa blanca se quemaba.
	stage.sun.light_energy = 0.72
	((stage.viewport as SubViewport).get_child(0) as WorldEnvironment).environment.ambient_light_energy = 0.34
	((stage.viewport as SubViewport).get_child(0) as WorldEnvironment).environment.tonemap_exposure = 0.82
	parent.add_child(stage.view)
	var resource := HouseModels.scene(style, level)
	if resource != null:
		var house := resource.instantiate() as Node3D
		(stage.pivot as Node3D).add_child(house)
		_frame_house(stage, house)
		if always:
			UI.spin(stage.pivot, 30.0)
	return stage

func show_houses() -> void:
	var col := _reset("houses", true, page != "houses")
	_header(col, "ELIGE TU CASA", "‹ Menú", show_main, "%02d / %d" % [selected_style + 1, STYLES.size()])
	var title := _label(col, STYLES[selected_style], 28, TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row)
	var back := _button(row, "‹", func() -> void: _step_house(-1), false, 90)
	back.custom_minimum_size.x = 76
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var frame := UI.panel(row, UI.PANEL, 18, 6)
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.clip_contents = true
	var main := _house_stage(frame, selected_style, 1, Vector2i(960, 460), true)
	var display: TextureRect = main.view
	display.custom_minimum_size = Vector2(300, 200)
	display.size_flags_vertical = Control.SIZE_EXPAND_FILL
	display.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	display.mouse_filter = Control.MOUSE_FILTER_STOP
	var badge := _label(frame, "NIVEL 1 · CASA INICIAL", 18, UI.INK)
	badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	badge.add_theme_stylebox_override("normal", UI.box(ACCENT, 10, Color(0, 0, 0, 0), 0, 0, 8))
	badge.set_meta("tag", true)
	display.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				preview_drag = event.position
			elif absf(event.position.x - preview_drag.x) > 55:
				_step_house.call_deferred(1 if event.position.x < preview_drag.x else -1))
	var forward := _button(row, "›", func() -> void: _step_house(1), false, 90)
	forward.custom_minimum_size.x = 76
	forward.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var levels := HBoxContainer.new()
	levels.add_theme_constant_override("separation", 10)
	levels.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(levels)
	var progress := _label(levels, "Crece hasta nivel 5 ›", 19, MUTED)
	progress.custom_minimum_size.x = 170
	progress.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	for level in range(1, HouseModels.LEVELS + 1):
		var tile := PanelContainer.new()
		tile.custom_minimum_size = Vector2(150, 108)
		tile.clip_contents = true
		tile.add_theme_stylebox_override("panel", UI.box(UI.PANEL, 12, ACCENT if level == 1 else UI.LINE, 2 if level == 1 else 1, 6, 0))
		levels.add_child(tile)
		var thumb := _house_stage(tile, selected_style, level, Vector2i(300, 190), false)
		var small: TextureRect = thumb.view
		small.custom_minimum_size = Vector2(150, 90)
		small.size_flags_vertical = Control.SIZE_EXPAND_FILL
		small.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var caption := _label(tile, "Nivel %d" % level, 16, UI.INK if level == 1 else TEXT)
		caption.size_flags_vertical = Control.SIZE_SHRINK_END
		caption.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		caption.add_theme_stylebox_override("normal", UI.box(ACCENT if level == 1 else Color(0.03, 0.06, 0.09, 0.75), 8, Color(0, 0, 0, 0), 0, 0, 5))
	var next := _button(col, "Elegir esta casa", show_map, true, 64)
	next.custom_minimum_size.x = 420
	next.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	next.disabled = not ResourceLoader.exists(house_path(selected_style, 1), "PackedScene") or not ResourceLoader.exists(house_path(selected_style, 5), "PackedScene")

func _step_house(direction: int) -> void:
	selected_style = posmod(selected_style + direction, STYLES.size())
	show_houses()

# --- Mapa ---

func show_map() -> void:
	var col := _reset("map")
	_header(col, "ELIGE DÓNDE CONSTRUIR TU BASE", "‹ Casas", show_houses)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row)
	var frame := UI.panel(row, UI.PANEL, 18, 0)
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.clip_contents = true
	var map := MapView.new()
	map.custom_minimum_size = Vector2(560, 380)
	map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map.mouse_filter = Control.MOUSE_FILTER_STOP
	map.show_readout = false
	map.framed = true
	frame.add_child(map)
	var keys: Array = game.career.graph.places.keys()
	keys = keys.filter(func(key: String) -> bool: return game.career.distances.has(key) and not game.career.distances[key].is_empty())
	keys.sort_custom(func(a: String, b: String) -> bool:
		var x: Dictionary = game.career.place(a)
		var y: Dictionary = game.career.place(b)
		return (String(x.department) + String(x.name)) < (String(y.department) + String(y.name)))
	map.set_base_options(keys)
	var zoom := VBoxContainer.new()
	zoom.add_theme_constant_override("separation", 8)
	zoom.size_flags_horizontal = Control.SIZE_SHRINK_END
	zoom.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	frame.add_child(zoom)
	for entry: Array in [["+", 1.4], ["−", 1.0 / 1.4]]:
		var step := _button(zoom, String(entry[0]), func() -> void: map.change_zoom(float(entry[1])), false, 56)
		step.custom_minimum_size = Vector2(56, 56)
	var side_panel := UI.panel(row, UI.PANEL, 18, 16)
	side_panel.custom_minimum_size.x = 350
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 10)
	side_panel.add_child(side)
	var tag := _label(side, "TU CASA", 14, MUTED)
	tag.add_theme_constant_override("line_spacing", 0)
	_label(side, STYLES[selected_style] + " · Nivel 1", 22, ACCENT)
	var place_name := _label(side, "Toca una localidad", 30, TEXT)
	place_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var place_info := _label(side, "Las marcas verdes están conectadas por carretera. Arrastra para mover el mapa y pellizca para acercar.", 18, MUTED)
	place_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var choice := OptionButton.new()
	choice.custom_minimum_size.y = 56
	UI.style_button(choice, "secondary", 20)
	side.add_child(choice)
	for key in keys:
		var place: Dictionary = game.career.place(key)
		choice.add_item("%s · %s" % [place.department, place.name])
	choice.select(-1)
	choice.text = "Lista de localidades"
	_space(side)
	var next := _button(side, "Construir mi base aquí", func() -> void: _open_base(selected_town, selected_style, true), true, 64)
	next.disabled = true
	_label(side, "La ubicación será permanente.", 17, MUTED)
	var pick := func(index: int) -> void:
		if index < 0 or index >= keys.size():
			return
		selected_town = String(keys[index])
		map.select_base(selected_town)
		_focus_map(map, selected_town)
		choice.select(index)
		choice.text = "Lista de localidades"
		next.disabled = false
		var place: Dictionary = game.career.place(selected_town)
		place_name.text = String(place.name)
		var routes: int = game.career.distances[selected_town].size()
		place_info.text = "Departamento de %s\nProvincia %s\n%d destinos conectados por carretera" % [place.department, place.province, routes]
	choice.item_selected.connect(pick)
	map.base_selected.connect(func(key: String) -> void: pick.call(keys.find(key)))
	if selected_town in keys:
		pick.call(keys.find(selected_town))

# --- Base y llegada ---

func _focus_map(map: Control, key: String) -> void:
	for i in 2:
		await get_tree().process_frame
	if is_instance_valid(map):
		map.focus_place(key, maxf(map.zoom, 2.2))

func _continue_base() -> void:
	_open_base(String(game.career.data.home), int(game.career.data.modular_style), false)

func _open_base(town: String, style: int, creating: bool) -> void:
	if town.is_empty() or style < 0 or style >= STYLES.size():
		return
	_activate()
	var col := _reset("loading")
	_space(col)
	var message := _label(col, "Preparando tu casa…", 40, ACCENT)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var progress := ProgressBar.new()
	progress.indeterminate = true
	progress.show_percentage = false
	progress.custom_minimum_size = Vector2(420, 10)
	progress.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	progress.add_theme_stylebox_override("background", UI.box(Color(1, 1, 1, 0.12), 6, Color(0, 0, 0, 0), 0, 0, 0))
	progress.add_theme_stylebox_override("fill", UI.box(ACCENT, 6, Color(0, 0, 0, 0), 0, 0, 0))
	col.add_child(progress)
	_space(col)
	await get_tree().process_frame
	await get_tree().process_frame
	var level: int = 1 if creating else game.career.house_level()
	if HouseModels.scene(style, level) == null:
		message.text = "No se pudo cargar la casa."
		progress.hide()
		_button(col, "Volver", show_map if creating else show_main)
		return
	if creating:
		var previous: Dictionary = game.career.data.duplicate(true)
		if not game.career.choose_modular_home(town, style) or not _save():
			game.career.data = previous
			message.text = "No se pudo establecer la base."
			progress.hide()
			_button(col, "Volver al mapa", show_map)
			return
	_show_base(town, style, level)

func _show_base(town: String, style: int, level: int) -> void:
	game.ui.map_view.home = town
	game._show_garage()
	base_node = game.garage_set
	var yard := base_node as RuralYard
	game.camera.global_position = yard.to_global(yard.house_eye)
	game.camera.look_at(yard.to_global(yard.house_focus))
	var col := _reset("base", false)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(top)
	var menu := _button(top, "‹ Menú", show_main)
	UI.style_button(menu, "ghost")
	menu.custom_minimum_size.x = 150
	_space(top).size_flags_vertical = Control.SIZE_FILL
	(top.get_child(top.get_child_count() - 1) as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var chip := UI.panel(top, Color(0.05, 0.09, 0.12, 0.82), 12, 12)
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label(chip, "%s · %s · Nivel %d" % [game.career.name_of(town), STYLES[style], level], 23, TEXT)
	_space(col)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 14)
	col.add_child(actions)
	var jobs := _button(actions, "Caseta de trabajos", _enter_career.bind("jobs"), true, 64)
	jobs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var rent := _button(actions, "Rentar camión y remolque", _enter_career.bind("rent"), false, 64)
	rent.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if game.walk_begin():
		# A pie: los accesos pasan a una fila compacta arriba para no tapar la vista ni el joystick.
		actions.reparent(top)
		top.move_child(actions, 1)
		for button: Button in [jobs, rent]:
			button.custom_minimum_size = Vector2(230, 48)
			button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			button.add_theme_font_size_override("font_size", 18)
