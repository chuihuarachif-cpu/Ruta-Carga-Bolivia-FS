extends RefCounted
## Clima ligero de Ruta de Carga: lluvia y viento que cambian cada pocas horas de juego.
## No guarda nada en la partida: cada tramo parte de un estado nuevo (casi siempre seco).
## `tick` solo hace aritmética; el cielo y el sonido leen `rain` y `wind` (0..1).

## Probabilidad de lluvia por bioma (id de AmbientAudio.biome_id). Amazonía y Yungas, las más lluviosas.
const RAIN_CHANCE := {
	"boardwalk": 0.50, "floodplain": 0.42, "karst": 0.38, "rail_gorge": 0.26, "gallery": 0.22,
	"grassland": 0.14, "alpine_pass": 0.16, "glacial_lake": 0.08, "red_viaduct": 0.05, "wind_shore": 0.05,
}
## Viento típico por bioma: el altiplano y el salar son los más ventosos.
const WIND_BASE := {
	"wind_shore": 0.75, "glacial_lake": 0.80, "alpine_pass": 0.85, "red_viaduct": 0.45, "grassland": 0.25,
	"gallery": 0.20, "rail_gorge": 0.22, "karst": 0.15, "boardwalk": 0.10, "floodplain": 0.18,
}
const DEFAULT_RAIN := 0.12
const DEFAULT_WIND := 0.22
## Un "cambio de tiempo" cada 150-300 s de juego (unas 2-3 horas de la jornada de ~11 h).
const CHANGE_MIN := 150.0
const CHANGE_MAX := 300.0
const EASE_RATE := 0.025      ## cambio máximo por segundo (fundido de ~40 s de seco a lluvia fuerte)

var rain := 0.0
var wind := 0.1
var rain_target := 0.0
var wind_target := 0.1
var _timer := 0.0
var _rng := RandomNumberGenerator.new()

func _init() -> void:
	_rng.randomize()

## Reinicia el estado (tramo nuevo): empieza seco y con el viento típico, sin saltos.
func reset(biome: String) -> void:
	rain = 0.0
	rain_target = 0.0
	wind = float(WIND_BASE.get(biome, DEFAULT_WIND)) * 0.7
	wind_target = wind
	_timer = _rng.randf_range(20.0, 80.0)

## Avanza el clima. biome: id en minúsculas ("" = valle genérico). Devuelve true si cambió algo visible.
func tick(dt: float, biome: String) -> bool:
	_timer -= dt
	if _timer <= 0.0:
		_timer = _rng.randf_range(CHANGE_MIN, CHANGE_MAX)
		_roll(biome)
	var before := Vector2(rain, wind)
	rain = move_toward(rain, rain_target, dt * EASE_RATE)
	wind = move_toward(wind, wind_target, dt * EASE_RATE)
	return absf(before.x - rain) + absf(before.y - wind) > 0.0

func _roll(biome: String) -> void:
	var chance := float(RAIN_CHANCE.get(biome, DEFAULT_RAIN))
	# Si ya llueve, es más probable que siga (rachas); si no, la probabilidad del bioma.
	if rain_target > 0.05:
		chance = minf(chance + 0.25, 0.85)
	rain_target = _rng.randf_range(0.3, 1.0) if _rng.randf() < chance else 0.0
	var base := float(WIND_BASE.get(biome, DEFAULT_WIND))
	wind_target = clampf(base * _rng.randf_range(0.55, 1.25) + 0.25 * rain_target, 0.0, 1.0)

## Lluvia en pantalla: un único emisor GPUParticles3D con pocas partículas, hijo de la cámara.
## Se apaga en Fluida/Mínima y cuando no llueve (no cuesta nada en seco).
static func make_rain(camera: Node3D) -> GPUParticles3D:
	var rain_fx := GPUParticles3D.new()
	rain_fx.name = "Lluvia"
	rain_fx.amount = 260
	rain_fx.lifetime = 0.55
	rain_fx.local_coords = false
	rain_fx.emitting = false
	rain_fx.visibility_aabb = AABB(Vector3(-16, -14, -16), Vector3(32, 28, 32))
	rain_fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(8.0, 0.5, 8.0)
	process.direction = Vector3(0.0, -1.0, 0.0)
	process.spread = 3.0
	process.initial_velocity_min = 24.0
	process.initial_velocity_max = 30.0
	process.gravity = Vector3(0.0, -12.0, 0.0)
	process.particle_flag_align_y = true
	rain_fx.process_material = process
	var streak := QuadMesh.new()
	streak.size = Vector2(0.022, 0.7)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.albedo_color = Color(0.82, 0.88, 0.96, 0.62)
	material.no_depth_test = false
	streak.material = material
	rain_fx.draw_pass_1 = streak
	rain_fx.position = Vector3(0.0, 7.0, -4.0)
	camera.add_child(rain_fx)
	return rain_fx
