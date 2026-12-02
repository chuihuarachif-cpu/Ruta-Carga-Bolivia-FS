extends Node
## Ambiente sonoro: camas de bucle sin posición (viento, lluvia, aves, insectos nocturnos, ciudad...)
## que se mezclan con fundidos según el bioma, la hora, el clima y la cercanía a ciudad, río y
## gasolinera. Como máximo MAX_BEDS camas suenan a la vez (las demás se apagan y se detienen), y
## dos AudioStreamPlayer3D cubren las fuentes locales (río y estación). Va por el bus "Ambiente",
## con su propio volumen. Coste por fotograma: unos pocos move_toward; `update` se llama pocas veces por segundo.

const AUDIO_PATH := "res://games/french-truck/audio/"
const BUS := "Ambiente"
const MAX_BEDS := 3
const FADE_RATE := 0.4        ## cambio de ganancia por segundo (fundido de ~2,5 s)
const BEDS := ["wind_light", "wind_strong", "rain_light", "rain_heavy", "forest_day", "jungle_day",
	"night_insects", "city_traffic", "town", "desert"]
## Ajuste de nivel por cama (ganancia lineal máxima), para igualar la percepción entre camas.
const BED_GAIN := {"wind_light": 0.8, "wind_strong": 0.9, "rain_light": 0.8, "rain_heavy": 0.9, "forest_day": 1.0,
	"jungle_day": 1.0, "night_insects": 1.0, "city_traffic": 0.9, "town": 0.9, "desert": 0.8}
## Mezcla base por bioma (id de RouteBiomes en minúsculas): cama -> peso 0..1.
const BIOME_MIX := {
	"boardwalk": {"jungle_day": 1.0, "wind_light": 0.15},          # Ribera amazónica
	"gallery": {"wind_light": 0.55},                                # Galería de roca
	"karst": {"forest_day": 0.8, "jungle_day": 0.55},               # Serranía tropical
	"wind_shore": {"wind_strong": 0.5, "desert": 0.75},             # Orilla altiplánica
	"grassland": {"forest_day": 0.7, "wind_light": 0.4},            # Valle de viñedos
	"glacial_lake": {"wind_strong": 0.7, "desert": 0.45},           # Lagunas de altura
	"rail_gorge": {"forest_day": 0.7, "wind_light": 0.3},           # Garganta del valle
	"floodplain": {"jungle_day": 0.8, "wind_light": 0.3},           # Llanos de Moxos
	"red_viaduct": {"desert": 0.6, "wind_light": 0.5},              # Cañón rojo
	"alpine_pass": {"wind_strong": 0.85},                           # Cordillera nevada
}
## Nombres de RouteBiomes por índice (0..9), para convertir el entero que devuelve kind_at().
const KIND_IDS := ["boardwalk", "gallery", "karst", "wind_shore", "grassland", "glacial_lake", "rail_gorge",
	"floodplain", "red_viaduct", "alpine_pass"]
## Río de fondo por bioma cuando el juego no da la cercanía exacta.
const BIOME_RIVER := {"boardwalk": 0.5, "rail_gorge": 0.6, "floodplain": 0.35}
## Cuánto se oyen los insectos nocturnos según el bioma (en la altura casi no hay).
const BIOME_INSECTS := {"boardwalk": 1.0, "karst": 1.0, "floodplain": 1.0, "grassland": 0.9, "rail_gorge": 0.9,
	"gallery": 0.5, "red_viaduct": 0.35, "desert": 0.3, "wind_shore": 0.15, "glacial_lake": 0.1, "alpine_pass": 0.1}
## Biomas con vida diurna (aves) que calla de noche.
const LIFE_BEDS := ["forest_day", "jungle_day"]

## Volumen del bus "Ambiente" (0..1); lo fija el menú de opciones aunque el nodo aún no exista.
static var volume := 0.8

## Última mezcla objetivo (cama -> ganancia 0..1) tras elegir las MAX_BEDS más fuertes; útil para pruebas.
var targets := {}
var river_level := 0.0
var station_level := 0.0

var _players := {}            ## cama -> AudioStreamPlayer (se crean al hacer falta)
var _gains := {}              ## cama -> ganancia actual (lineal)
var _streams := {}
var _river: AudioStreamPlayer3D
var _station: AudioStreamPlayer3D
var _shot: AudioStreamPlayer
var _next_thunder_ms := 0
var _headless := false

static func set_volume(value: float) -> void:
	volume = clampf(value, 0.0, 1.0)
	var index := AudioServer.get_bus_index(BUS)
	if index >= 0:
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(volume, 0.0001)))
		AudioServer.set_bus_mute(index, volume <= 0.001)

## Id de bioma a partir del entero de RouteBiomes.kind_at (-1: sin bioma).
static func biome_id(kind: int) -> String:
	return KIND_IDS[kind] if kind >= 0 and kind < KIND_IDS.size() else ""

func _ready() -> void:
	_headless = DisplayServer.get_name() == "headless"
	_ensure_bus()
	_river = _local_source("river")
	_station = _local_source("fuel_station")
	_shot = AudioStreamPlayer.new()
	_shot.bus = BUS
	add_child(_shot)
	set_process(false)

## Mezcla de ambiente. biome: id en minúsculas (ver KIND_IDS; "" = valle genérico); hour: 0..24;
## rain, wind, near_city: 0..1. Opcionales: near_river < 0 usa el valor típico del bioma;
## near_station 0..1; river_at / station_at: posición mundial de la fuente local (INF = no cambiar).
func update(biome: String, hour: float, rain: float, wind: float, near_city: float,
		near_river := -1.0, near_station := 0.0, river_at := Vector3.INF, station_at := Vector3.INF) -> void:
	rain = clampf(rain, 0.0, 1.0)
	wind = clampf(wind, 0.0, 1.0)
	near_city = clampf(near_city, 0.0, 1.0)
	var id := biome.to_lower()
	var mix: Dictionary = BIOME_MIX.get(id, {"wind_light": 0.4, "forest_day": 0.3})
	# Noche: de 18 a 19:30 cae el día; de 5 a 6:30 vuelve (la jornada del juego va de ~7 a ~18 h).
	var night := maxf(smoothstep(17.5, 19.5, hour), 1.0 - smoothstep(4.5, 6.5, hour))
	var wet := 1.0 - 0.75 * rain
	var urban := 1.0 - 0.65 * near_city
	var all := {}
	for bed in BEDS:
		all[bed] = float(mix.get(bed, 0.0))
	for bed in LIFE_BEDS:
		all[bed] = float(all[bed]) * (1.0 - 0.9 * night) * wet * urban
	all["desert"] = float(all["desert"]) * (1.0 - 0.5 * night) * (1.0 - 0.8 * rain)
	# Viento del clima: suave por debajo de 0,55, fuerte por encima.
	all["wind_light"] = clampf(float(all["wind_light"]) + smoothstep(0.05, 0.4, wind) * (1.0 - smoothstep(0.5, 0.85, wind)) * 0.8, 0.0, 1.0)
	all["wind_strong"] = clampf(float(all["wind_strong"]) + smoothstep(0.5, 1.0, wind), 0.0, 1.0)
	all["rain_light"] = smoothstep(0.02, 0.45, rain) * (1.0 - smoothstep(0.5, 0.85, rain))
	all["rain_heavy"] = smoothstep(0.5, 0.9, rain)
	all["night_insects"] = night * float(BIOME_INSECTS.get(id, 0.7)) * (1.0 - 0.85 * rain) * urban
	all["city_traffic"] = near_city * 0.85
	all["town"] = near_city * 0.55 * (1.0 - night * 0.5)
	# Las MAX_BEDS camas más fuertes; el resto se apaga.
	var ranked: Array = BEDS.duplicate()
	ranked.sort_custom(func(a: String, b: String) -> bool: return float(all[a]) > float(all[b]))
	targets.clear()
	for i in ranked.size():
		var bed: String = ranked[i]
		var level := float(all[bed]) * float(BED_GAIN.get(bed, 1.0)) if i < MAX_BEDS else 0.0
		targets[bed] = level if level > 0.01 else 0.0
	# Fuentes locales.
	river_level = clampf(near_river if near_river >= 0.0 else float(BIOME_RIVER.get(id, 0.0)), 0.0, 1.0)
	station_level = clampf(near_station, 0.0, 1.0)
	_place(_river, river_at)
	_place(_station, station_at)
	# Trueno ocasional con lluvia fuerte.
	if rain > 0.55 and not _headless:
		var now := Time.get_ticks_msec()
		if _next_thunder_ms == 0:
			_next_thunder_ms = now + randi_range(8000, 20000)
		elif now >= _next_thunder_ms:
			_next_thunder_ms = now + randi_range(25000, 60000)
			_one_shot("thunder_1" if randf() < 0.5 else "thunder_2", -4.0 - 6.0 * (1.0 - rain))
	if not is_processing():
		set_process(true)

## Pitido y barrera del peaje (disparo único).
func play_toll() -> void:
	_one_shot("toll_booth", -6.0)

## Apaga todo con fundido inmediato (p. ej. al salir de la conducción).
func silence() -> void:
	targets.clear()
	for bed in _players:
		(_players[bed] as AudioStreamPlayer).stop()
	_gains.clear()
	river_level = 0.0
	station_level = 0.0
	_river.stop()
	_station.stop()
	set_process(false)

func _process(dt: float) -> void:
	var busy := false
	for bed in BEDS:
		var target := float(targets.get(bed, 0.0))
		var gain := float(_gains.get(bed, 0.0))
		if target == 0.0 and gain == 0.0:
			continue
		gain = move_toward(gain, target, dt * FADE_RATE)
		_gains[bed] = gain
		busy = true
		var player := _bed_player(bed)
		if gain <= 0.0005 and target == 0.0:
			_gains[bed] = 0.0
			player.stop()
			continue
		player.volume_db = linear_to_db(gain)
		if not player.playing and not _headless:
			# Posición aleatoria: dos camas largas no arrancan siempre sincronizadas.
			player.play(randf() * maxf(player.stream.get_length() - 0.5, 0.0) if player.stream != null else 0.0)
	busy = _tick_local(_river, river_level, dt) or busy
	busy = _tick_local(_station, station_level, dt) or busy
	if not busy:
		set_process(false)

func _tick_local(player: AudioStreamPlayer3D, level: float, dt: float) -> bool:
	var gain := db_to_linear(player.volume_db) if player.volume_db > -79.0 else 0.0
	if level == 0.0 and gain <= 0.0005:
		if player.playing:
			player.stop()
		player.volume_db = -80.0
		return false
	gain = move_toward(gain, level, dt * FADE_RATE)
	player.volume_db = linear_to_db(maxf(gain, 0.0001))
	if gain > 0.0005 and not player.playing and not _headless and player.stream != null:
		player.play(randf() * maxf(player.stream.get_length() - 0.5, 0.0))
	return true

func _place(player: AudioStreamPlayer3D, at: Vector3) -> void:
	if player != null and at != Vector3.INF and player.is_inside_tree():
		player.global_position = at

func _bed_player(bed: String) -> AudioStreamPlayer:
	if not _players.has(bed):
		var player := AudioStreamPlayer.new()
		player.bus = BUS
		player.volume_db = -80.0
		player.stream = _stream(bed, true)
		add_child(player)
		_players[bed] = player
	return _players[bed]

func _local_source(clip: String) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.bus = BUS
	player.volume_db = -80.0
	player.stream = _stream(clip, true)
	player.unit_size = 26.0
	player.max_distance = 260.0
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	add_child(player)
	return player

func _one_shot(clip: String, db: float) -> void:
	if _headless:
		return
	_shot.stream = _stream(clip, false)
	_shot.volume_db = db
	_shot.play()

## Carga cada clip una sola vez (copia en modo bucle o disparo).
func _stream(clip: String, repeated: bool) -> AudioStreamOggVorbis:
	var key := "%s:%s" % [clip, repeated]
	if not _streams.has(key):
		var original := load(AUDIO_PATH + clip + ".ogg") as AudioStreamOggVorbis
		var sample: AudioStreamOggVorbis = null
		if original != null:
			sample = original.duplicate() as AudioStreamOggVorbis
			sample.loop = repeated
		_streams[key] = sample
	return _streams[key]

## Bus propio "Ambiente" (una vez), enviado al maestro, con el volumen guardado.
func _ensure_bus() -> void:
	if AudioServer.get_bus_index(BUS) == -1:
		AudioServer.add_bus()
		var index := AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, BUS)
		AudioServer.set_bus_send(index, "Master")
		var limiter := AudioEffectLimiter.new()
		limiter.threshold_db = -6.0
		limiter.ceiling_db = -1.0
		AudioServer.add_bus_effect(index, limiter)
	set_volume(volume)
