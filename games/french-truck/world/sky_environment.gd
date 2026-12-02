extends RefCounted
## Sol, cielo procedural, niebla y tonemap de Ruta de Carga (GL Compatibility).
## `build` crea la luz y el entorno; `apply_quality` ajusta sombras, glow y color
## segun la calidad grafica; `set_region` retoca cordilleras y nieve por region.

const DAY_SKY = preload("res://games/french-truck/world/day_sky.gdshader")
const SURFACE_NOISE = preload("res://games/french-truck/world/cloud_field.tres")

const FOG_COLOR := Color("bcd6e6")
## Horizon colour per region: clear cool air on the altiplano, humid haze in the tropics, warm dust in the valleys.
const FOG_BY_KIND := {
	"highland": Color("c4dbea"), "tropical": Color("bcd8c4"), "valley": Color("d6d9c2"),
}

static var sky_material: ShaderMaterial
static var sun_node: DirectionalLight3D
## Light cycle keys: morning, midday and late afternoon. Route progress picks the time of day.
const DAY_SUN_ROTATION := [Vector3(-16.0, -100.0, 0.0), Vector3(-62.0, -72.0, 0.0), Vector3(-22.0, -40.0, 0.0)]
const DAY_SUN_COLOR := [Color("ffd3a0"), Color("fff0d6"), Color("ff9d55")]
const DAY_HORIZON := [Color(0.84, 0.80, 0.80), Color(0.66, 0.80, 0.90), Color(0.95, 0.66, 0.40)]
const DAY_FOG_TINT := [Color(1.0, 0.94, 0.86), Color.WHITE, Color(0.97, 0.78, 0.52)]
static var region_fog_color := FOG_COLOR
static var current_environment: Environment
static var fluid_quality := false
static var region_fog := 0.0018

class CloudDrift extends Node:
	var material: ShaderMaterial
	var elapsed := 0.0
	var pending := 0.0

	func _process(delta: float) -> void:
		elapsed += delta
		# La uniforme cambia 8 veces por segundo: la deriva es lenta y así no se fuerza
		# a actualizar la radiancia del cielo ni el material en cada cuadro.
		pending += delta
		if material != null and pending >= 0.125:
			pending = 0.0
			material.set_shader_parameter("cloud_time", elapsed)

static func build(parent: Node) -> Dictionary:
	weather_rain = 0.0
	var sun := DirectionalLight3D.new()
	sun.name = "Sol"
	sun.rotation_degrees = Vector3(-38.0, -72.0, 0.0)
	sun.light_color = Color("fff0d6")
	sun.light_energy = 1.22
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 54.0
	sun.shadow_blur = 1.6
	# Lighter shadows: the sky fill is bluer and the shadow keeps some light.
	sun.shadow_opacity = 0.7
	sun.shadow_normal_bias = 1.4
	sun.shadow_bias = 0.05
	parent.add_child(sun)
	sun_node = sun
	var material := ShaderMaterial.new()
	material.shader = DAY_SKY
	material.set_shader_parameter("cloud_field", SURFACE_NOISE)
	material.set_shader_parameter("sun_direction", sun.basis.z.normalized())
	sky_material = material
	var sky := Sky.new()
	sky.sky_material = material
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	var env := Environment.new()
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("a8c4e4")
	env.ambient_light_sky_contribution = 0.0
	env.ambient_light_energy = 0.74
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.tonemap_white = 5.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.0018
	env.fog_sky_affect = 0.0
	env.fog_light_color = FOG_COLOR
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.18
	current_environment = env
	var world_environment := WorldEnvironment.new()
	world_environment.name = "Atmosfera"
	world_environment.environment = env
	parent.add_child(world_environment)
	var drift := CloudDrift.new()
	drift.name = "DerivaDeNubes"
	drift.material = material
	parent.add_child(drift)
	return {"sun": sun, "environment": env}

## Calidad "Mínima" (teléfonos muy flojos): niebla más cercana para ocultar el recorte del dibujo.
static var minimal_quality := false
## Sombras de objetos (árboles, tráfico): solo si además la opción de sombras está activa.
static var object_shadows := true

## Ajuste de sombra para un objeto que se crea ahora (barato: sin recorrer nodos en cada cuadro).
static func object_shadow(allowed: bool) -> GeometryInstance3D.ShadowCastingSetting:
	return GeometryInstance3D.SHADOW_CASTING_SETTING_ON if allowed and object_shadows \
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func apply_quality(sun: DirectionalLight3D, env: Environment, fluid: bool, shadows := true, minimal := false) -> void:
	sun.shadow_enabled = shadows
	minimal_quality = minimal
	object_shadows = shadows
	env.glow_enabled = not fluid
	env.glow_intensity = 0.35
	env.glow_strength = 0.9
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.3
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.adjustment_enabled = not fluid
	env.adjustment_saturation = 1.14
	env.adjustment_contrast = 1.08
	fluid_quality = fluid
	if sky_material != null:
		sky_material.set_shader_parameter("cheap", 1.0 if fluid else 0.0)
	current_environment = env
	_apply_fog()

static func _apply_fog() -> void:
	if current_environment != null:
		current_environment.fog_density = region_fog * (1.22 if fluid_quality else 1.0) * (3.0 if minimal_quality else 1.0) \
			* (1.0 + 2.2 * weather_rain)

## Lluvia 0..1 aplicada al cielo: nubes cerradas, cielo gris, sol y niebla más espesos. Solo cambia
## parámetros (sin luces ni nodos nuevos); el juego la llama a 4 Hz y solo si la lluvia cambió.
static var weather_rain := 0.0
static func set_weather(rain: float) -> void:
	weather_rain = clampf(rain, 0.0, 1.0)
	if sky_material == null:
		return
	_apply_weather_sky()
	if sun_node != null:
		sun_node.light_energy = 1.22 * (1.0 - 0.5 * weather_rain)
	if current_environment != null:
		current_environment.ambient_light_energy = 0.74 * (1.0 - 0.18 * weather_rain)
		current_environment.tonemap_exposure = 1.0 - 0.3 * weather_rain
	_apply_fog()
	_apply_fog_color()

static func _apply_weather_sky() -> void:
	sky_material.set_shader_parameter("cloud_cover", lerpf(sky_cloud_now, 1.0, weather_rain * 0.85))
	sky_material.set_shader_parameter("zenith_color", sky_zenith_now.lerp(Color(0.42, 0.47, 0.53), weather_rain * 0.9))

static func set_region(kind: String) -> void:
	if sky_material == null:
		return
	var look: Dictionary = REGION_SKY.get(kind, REGION_SKY["valley"])
	sky_zenith_target = look.zenith
	sky_cloud_target = look.cloud
	if not sky_region_ready:
		# First region snaps straight to its look; later changes ease in through tick_day_phase.
		sky_zenith_now = sky_zenith_target
		sky_cloud_now = sky_cloud_target
		sky_region_ready = true
		_apply_weather_sky()
	region_fog = {"highland": 0.0010, "tropical": 0.0018}.get(kind, 0.0013)
	_apply_fog()
	region_fog_color = FOG_BY_KIND.get(kind, FOG_BY_KIND["valley"])
	_apply_fog_color()

	match kind:
		"highland":
			sky_material.set_shader_parameter("snow_amount", 0.9)
			sky_material.set_shader_parameter("range_height", 1.35)
			sky_material.set_shader_parameter("range_tint", Color("7a6f78"))
		"tropical":
			sky_material.set_shader_parameter("snow_amount", 0.0)
			sky_material.set_shader_parameter("range_height", 0.55)
			sky_material.set_shader_parameter("range_tint", Color("4c7358"))
		_:
			sky_material.set_shader_parameter("snow_amount", 0.35)
			sky_material.set_shader_parameter("range_height", 0.95)
			sky_material.set_shader_parameter("range_tint", Color("6f8a97"))

## Sky per region: deeper blue with sparse cirrus on the altiplano, white haze over the tropics,
## cumulus over the valleys. set_region sets the targets; tick_day_phase eases the sky toward them.
const REGION_SKY := {
	"highland": {"zenith": Color("1f4fb0"), "cloud": 0.18},
	"tropical": {"zenith": Color("9cc4e0"), "cloud": 0.62},
	"valley": {"zenith": Color("3a7fd0"), "cloud": 0.50},
}
static var sky_zenith_now := Color("3a7fd0")
static var sky_cloud_now := 0.5
static var sky_zenith_target := Color("3a7fd0")
static var sky_cloud_target := 0.5
static var sky_region_ready := false

static func _ease_sky(delta: float) -> void:
	if sky_material == null or not sky_region_ready:
		return
	var zenith_gap := absf(sky_zenith_now.r - sky_zenith_target.r) + absf(sky_zenith_now.g - sky_zenith_target.g) \
		+ absf(sky_zenith_now.b - sky_zenith_target.b)
	if zenith_gap < 0.003 and absf(sky_cloud_now - sky_cloud_target) < 0.003:
		return
	var rate := minf(1.0, delta * 0.4)
	sky_zenith_now = sky_zenith_now.lerp(sky_zenith_target, rate)
	sky_cloud_now = move_toward(sky_cloud_now, sky_cloud_target, delta * 0.08)
	_apply_weather_sky()

static func _apply_fog_color() -> void:
	if current_environment != null:
		current_environment.fog_light_color = (region_fog_color * day_tint).lerp(Color(0.55, 0.59, 0.63), weather_rain * 0.55)

## Time of day in 0..1 (0 morning, 0.5 midday, 1 late afternoon): interpolates sun, sky horizon and fog
## colour. Only parameters change; no lights are added and nothing is built per frame.
static var day_tint := Color.WHITE
static func set_day_phase(phase: float) -> void:
	day_phase_target = clampf(phase, 0.0, 1.0)
	day_phase_applied = day_phase_target
	day_phase_ready = true
	_apply_day_phase(day_phase_applied)

## Target set by the game each frame (job progress). The applied phase moves toward it at a
## limited rate, so no step is ever visible in the light.
static var day_phase_target := 0.0
static var day_phase_applied := 0.0
static var day_phase_last := -1.0
static var day_phase_ready := false
## A new job or a loaded save snaps to its own phase on the next tick instead of drifting from the old one.
static func reset_day_phase() -> void:
	day_phase_ready = false
	# A new job or a loaded save also snaps the sky to its region instead of drifting from the last one.
	sky_region_ready = false

## 0.01 phase per second: a jump of about 0.03 (one old chunk step) takes roughly 3 s to settle.
const DAY_PHASE_RATE := 0.01
static func tick_day_phase(delta: float) -> void:
	_ease_sky(delta)
	if not day_phase_ready:
		day_phase_applied = day_phase_target
		day_phase_ready = true
	else:
		day_phase_applied = move_toward(day_phase_applied, day_phase_target, delta * DAY_PHASE_RATE)
	if absf(day_phase_applied - day_phase_last) >= 0.002:
		_apply_day_phase(day_phase_applied)

static func _apply_day_phase(phase: float) -> void:
	if sky_material == null or sun_node == null:
		return
	day_phase_last = phase
	var t := clampf(phase, 0.0, 1.0)
	var i := 0 if t < 0.5 else 1
	var w := t * 2.0 if t < 0.5 else (t - 0.5) * 2.0
	sun_node.rotation_degrees = DAY_SUN_ROTATION[i].lerp(DAY_SUN_ROTATION[i + 1], w)
	sun_node.light_color = DAY_SUN_COLOR[i].lerp(DAY_SUN_COLOR[i + 1], w)
	sky_material.set_shader_parameter("sun_direction", sun_node.basis.z.normalized())
	sky_material.set_shader_parameter("horizon_color", DAY_HORIZON[i].lerp(DAY_HORIZON[i + 1], w))
	day_tint = DAY_FOG_TINT[i].lerp(DAY_FOG_TINT[i + 1], w)
	_apply_fog_color()
