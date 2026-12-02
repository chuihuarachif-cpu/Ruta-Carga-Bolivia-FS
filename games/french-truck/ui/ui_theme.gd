extends RefCounted
## Tema compartido de menús: paleta, estilos redondeados con sombra, tamaños táctiles
## y un escenario 3D ligero (SubViewport) para vistas previas. Todo estático.
const HaulCareer = preload("res://games/french-truck/career/haul_career.gd")
const TITLE_FONT := "res://assets/fonts/Orbitron-Bold.woff2"

const INK := Color("0d1620")
const PANEL := Color("17252f")
const PANEL_2 := Color("1f3340")
const LINE := Color("3a5767")
const ACCENT := Color("ffc15e")
const ACCENT_DARK := Color("b9812c")
const TEXT := Color("f5f1e6")
const MUTED := Color("9fb4c1")
const GOOD := Color("7ee0b0")
const BAD := Color("ff8a78")

const TOUCH := 60.0
const RADIUS := 14

static var _title_font: Font

static func title_font() -> Font:
	if _title_font == null and ResourceLoader.exists(TITLE_FONT):
		_title_font = load(TITLE_FONT) as Font
	return _title_font

static func box(bg: Color, radius := RADIUS, border := Color(0, 0, 0, 0), border_width := 0, shadow := 0, pad := 14) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.set_corner_radius_all(radius)
	style.set_border_width_all(border_width)
	style.border_color = border
	style.set_content_margin_all(pad)
	style.anti_aliasing = true
	if shadow > 0:
		style.shadow_size = shadow
		style.shadow_color = Color(0, 0, 0, 0.42)
		style.shadow_offset = Vector2(0, shadow * 0.35)
	return style

static func card_style(selected := false, hover := false) -> StyleBoxFlat:
	var bg := PANEL_2 if (selected or hover) else PANEL
	return box(bg, RADIUS, ACCENT if selected else LINE, 3 if selected else 1, 8, 12)

static func style_button(button: Button, kind := "secondary", size := 24) -> void:
	button.custom_minimum_size.y = maxf(button.custom_minimum_size.y, TOUCH)
	button.add_theme_font_size_override("font_size", size)
	button.focus_mode = Control.FOCUS_ALL
	var normal: StyleBoxFlat
	var hover: StyleBoxFlat
	var pressed: StyleBoxFlat
	var tone := TEXT
	match kind:
		"primary":
			normal = box(ACCENT_DARK, RADIUS, ACCENT, 2, 10, 16)
			hover = box(Color("d29a3d"), RADIUS, ACCENT, 2, 10, 16)
			pressed = box(Color("8d5f1d"), RADIUS, ACCENT, 2, 4, 16)
			tone = Color("fffaf0")
		"ghost":
			normal = box(Color(0.05, 0.09, 0.12, 0.55), RADIUS, LINE, 1, 0, 14)
			hover = box(Color(0.12, 0.2, 0.26, 0.8), RADIUS, ACCENT, 1, 0, 14)
			pressed = box(Color(0.03, 0.05, 0.07, 0.9), RADIUS, ACCENT, 1, 0, 14)
		_:
			normal = box(PANEL_2, RADIUS, LINE, 1, 8, 16)
			hover = box(Color("2a4555"), RADIUS, ACCENT, 1, 8, 16)
			pressed = box(Color("13202a"), RADIUS, ACCENT, 1, 3, 16)
	var disabled := box(Color(normal.bg_color, 0.45), RADIUS, Color(LINE, 0.4), 1, 0, 16)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("hover_pressed", pressed)
	button.add_theme_stylebox_override("disabled", disabled)
	var focus := box(Color(0, 0, 0, 0), RADIUS, Color.WHITE, 2, 0, 16)
	button.add_theme_stylebox_override("focus", focus)
	button.add_theme_color_override("font_color", tone)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", tone)
	button.add_theme_color_override("font_disabled_color", Color(MUTED, 0.7))

static func style_card_button(button: Button) -> void:
	## Botón contenedor (tarjeta seleccionable): usa toggle_mode.
	button.toggle_mode = true
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_stylebox_override("normal", card_style(false))
	button.add_theme_stylebox_override("hover", card_style(false, true))
	button.add_theme_stylebox_override("pressed", card_style(true))
	button.add_theme_stylebox_override("hover_pressed", card_style(true))
	button.add_theme_stylebox_override("focus", box(Color(0, 0, 0, 0), RADIUS, Color.WHITE, 2, 0))

static func label(parent: Control, value: String, size := 22, tone := TEXT, wrap := false) -> Label:
	var node := Label.new()
	node.text = value
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", tone)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if parent != null:
		parent.add_child(node)
	return node

static func panel(parent: Control, bg := PANEL, radius := RADIUS, pad := 16) -> PanelContainer:
	var node := PanelContainer.new()
	node.add_theme_stylebox_override("panel", box(bg, radius, LINE, 1, 12, pad))
	if parent != null:
		parent.add_child(node)
	return node

static func gradient_rect(from: Color, to: Color, vertical := true) -> TextureRect:
	var gradient := Gradient.new()
	gradient.set_color(0, from)
	gradient.set_color(1, to)
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0, 0)
	texture.fill_to = Vector2(0, 1) if vertical else Vector2(1, 0)
	texture.width = 4 if vertical else 256
	texture.height = 256 if vertical else 4
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect

static func avatar(parent: Control, name: String, diameter := 64) -> PanelContainer:
	var initials := ""
	for part in name.strip_edges().split(" ", false):
		initials += part.substr(0, 1).to_upper()
		if initials.length() >= 2:
			break
	if initials.is_empty():
		initials = "?"
	var disc := PanelContainer.new()
	disc.custom_minimum_size = Vector2(diameter, diameter)
	disc.add_theme_stylebox_override("panel", box(ACCENT_DARK, diameter / 2, ACCENT, 3, 6, 0))
	var text := label(disc, initials, int(diameter * 0.42), Color("fffaf0"))
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if parent != null:
		parent.add_child(disc)
	return disc

## Nivel, XP y avance de la barra a partir del XP real de la carrera (la curva vive en HaulCareer).
static func progress(xp: int) -> Dictionary:
	return HaulCareer.progress_for_xp(maxi(0, xp))

## Etiqueta de reputación para textos del menú.
static func reputation_label(rep: float) -> String:
	var tier := "Baja" if rep < HaulCareer.REP_LOW else ("Preferente" if rep >= HaulCareer.PREMIUM_REP else "Estable")
	return "Reputación %d/100 · %s" % [floori(rep), tier]

## Escenario 3D con cielo, suelo y sombra. Devuelve {view, viewport, pivot, camera, sun}.
## `view` es un TextureRect listo para añadir a la interfaz.
static func stage(size: Vector2i, sky_top := Color("4f8fd0"), sky_horizon := Color("f2c98d"), ground := Color("6b7a56"),
		shadows := true, always := true) -> Dictionary:
	var view := TextureRect.new()
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	view.mouse_filter = Control.MOUSE_FILTER_PASS
	var viewport := SubViewport.new()
	viewport.size = size
	viewport.world_3d = World3D.new()
	viewport.msaa_3d = Viewport.MSAA_2X if not always else Viewport.MSAA_DISABLED
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if always else SubViewport.UPDATE_ONCE
	view.add_child(viewport)
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = sky_top
	sky_material.sky_horizon_color = sky_horizon
	sky_material.ground_horizon_color = ground.lerp(sky_horizon, 0.35)
	sky_material.ground_bottom_color = ground.darkened(0.35)
	sky_material.sun_angle_max = 18.0
	var sky := Sky.new()
	sky.sky_material = sky_material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = sky_horizon
	environment.fog_density = 0.003
	var world := WorldEnvironment.new()
	world.environment = environment
	viewport.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-34, -35, 0)
	sun.light_color = Color("fff0d8")
	sun.light_energy = 0.95
	sun.shadow_enabled = shadows
	sun.directional_shadow_max_distance = 70.0
	viewport.add_child(sun)
	var floor_mesh := CylinderMesh.new()
	floor_mesh.top_radius = 400.0
	floor_mesh.bottom_radius = 400.0
	floor_mesh.height = 0.2
	floor_mesh.radial_segments = 48
	floor_mesh.rings = 1
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = ground.darkened(0.3)
	floor_material.roughness = 1.0
	floor_mesh.material = floor_material
	var floor := MeshInstance3D.new()
	floor.mesh = floor_mesh
	floor.position.y = -0.1
	viewport.add_child(floor)
	var pivot := Node3D.new()
	viewport.add_child(pivot)
	var camera := Camera3D.new()
	camera.fov = 42.0
	viewport.add_child(camera)
	camera.current = true
	view.texture = viewport.get_texture()
	return {"view": view, "viewport": viewport, "pivot": pivot, "camera": camera, "sun": sun, "floor": floor}

static func spin(node: Node3D, seconds := 18.0) -> void:
	var tween := node.create_tween().set_loops()
	tween.tween_property(node, "rotation:y", node.rotation.y + TAU, seconds).from(node.rotation.y)
