extends Node
## Sonido del camión: motor por bandas de régimen, turbo, freno motor en dos niveles,
## aire y chirrido del freno de servicio, y efectos de un disparo (cambio, aire, freno de mano).
## Los reproductores de bucle se crean una vez; los volúmenes cambian con rampas (sin clics)
## y los efectos de un disparo rotan por un grupo fijo de reproductores.

const AUDIO_PATH := "res://games/french-truck/audio/"
const RPM := [630.0, 1120.0, 1750.0]
const SHOT_POOL := 5
const BRAKE_LAG := 0.25       ## retardo de aplicación de los frenos de aire (s)
const MIX_BUS := "Motor"      ## bus propio con limitador: la suma de capas no satura
const SHOT_DB := -6.0         ## nivel base de los efectos de un disparo (dB)
const START_QUIET := 1.2      ## segundos tras el arranque con las capas del motor aún apagadas (suena engine_start)
## Nivel base (dB) de efectos con carácter propio; el resto usa SHOT_DB.
const SHOT_LEVEL := {"puncture": -12.0, "shift": -19.0, "shift_psst": -14.0, "blowoff": -10.0,
	"suspension_creak": -12.0, "suspension_thump": -9.0, "hitch_clunk": -7.0, "engine_start": -6.0,
	"engine_stop": -7.0}
## Atenuación global en dB (p. ej. cámara exterior lejana); la pondrá delivery.gd.
var distance_db := 0.0

var bands: Array[AudioStreamPlayer] = []
var turbo: AudioStreamPlayer
var compression: AudioStreamPlayer     ## freno motor nivel I
var jake_high: AudioStreamPlayer       ## freno motor nivel II
var hiss: AudioStreamPlayer            ## aire del freno de servicio
var squeal: AudioStreamPlayer          ## chirrido de pastillas
var growl: AudioStreamPlayer           ## capa de aceleración: graves-medios con dientes
var tyre_asphalt: AudioStreamPlayer    ## rodadura sobre asfalto
var tyre_gravel: AudioStreamPlayer     ## rodadura sobre grava/tierra
## Mezcla de superficie 0 (asfalto) .. 1 (grava/tierra); lo fija quien conozca el firme.
var gravel := 0.0
var spool := 0.0                       ## giro del turbo 0..1 (sube con retardo, baja más rápido)
var run_time := 0.0
var horn_clip := "horn_american"
var shots: Array[AudioStreamPlayer] = []
var shot_index := 0
var streams := {}
var gains := {}
var active := false
var engine_rpm := 630.0
var step_gear := 1
var had_brake := false
var brake_peak := 0.0
var applied_brake := 0.0
var last_throttle := 0.0
var last_shifts := -1
var stop_shot: AudioStreamPlayer      ## reproductor que suena la parada del motor (stop() no lo corta)

func _ready() -> void:
	_ensure_bus()
	turbo = _loop("turbo")
	compression = _loop("compression")
	jake_high = _loop("jake_high")
	hiss = _loop("brake_hiss")
	squeal = _loop("squeal")
	growl = _loop("growl")
	tyre_asphalt = _loop("tyre_asphalt")
	tyre_gravel = _loop("tyre_gravel")
	for i in SHOT_POOL:
		shots.append(_player())

func activate(style: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var family := "european" if style == "euro" else ("rigid" if style == "rigid" else "american")
	horn_clip = "horn_european" if family != "american" else "horn_american"
	while bands.size() < 3:
		bands.append(_player())
	for i in bands.size():
		bands[i].stream = _stream(family + ["_low", "_mid", "_high"][i], true)
		bands[i].play()
	for loop_player in [turbo, compression, jake_high, hiss, squeal, growl, tyre_asphalt, tyre_gravel]:
		loop_player.play()
	active = true
	run_time = 0.0
	spool = 0.0
	_play_shot("engine_start", 1.0)
	engine_rpm = 630.0
	brake_peak = 0.0
	applied_brake = 0.0

## Apaga las capas del motor. El sonido de parada (play_engine_stop) no se corta: termina solo.
func stop() -> void:
	active = false
	for player in bands + [turbo, compression, jake_high, hiss, squeal, growl, tyre_asphalt, tyre_gravel]:
		player.stop()
	for player in shots:
		if player != stop_shot:
			player.stop()
	gains.clear()

## speed en m/s (con signo: negativo marcha atrás); throttle, brake 0..1;
## engine_brake: esfuerzo del freno motor 0..1 (driver.engine_brake_effort); park: freno de mano puesto.
func update(dt: float, speed: float, throttle: float, brake: float, fatigue: bool, backing: bool,
		rpm := -1.0, shifts := -1, engine_brake := 0.0, park := false) -> void:
	if not active:
		return
	var signed_speed := speed
	speed = absf(speed)
	run_time += dt
	# Mientras suena el arranque las capas del motor entran con un fundido.
	var started := smoothstep(START_QUIET, START_QUIET + 1.2, run_time)
	var effort := clampf(engine_brake, 0.0, 1.0)
	var next_gear := clampi(floori(speed * 0.22 + 1.0), 1, 6)
	var accelerating := throttle > 0.15 and not fatigue
	var target := 630.0 + speed * (199.0 - next_gear * 20.0) + 220.0 * throttle - (190.0 if fatigue else 0.0)
	if backing:
		target = 678.0 + speed * 155.0 + 260.0 * throttle
	elif rpm < 0.0 and next_gear > step_gear and accelerating:
		play_effect("shift")
		engine_rpm *= 0.83
	step_gear = next_gear
	if rpm > 0.0:
		# Régimen real de la caja automática: cada cambio suena una vez y las bandas siguen las rpm.
		if shifts != last_shifts and last_shifts >= 0:
			play_effect("shift")
		last_shifts = shifts
		target = rpm + 80.0 * throttle - (190.0 if fatigue else 0.0)
		engine_rpm = lerpf(engine_rpm, clampf(target, 580.0, 2130.0), minf(dt * 9.0, 1.0))
	else:
		engine_rpm = lerpf(engine_rpm, clampf(target, 580.0, 2130.0), minf(dt * 5.5, 1.0))
	# Motor: bandas por régimen; baja un poco mientras el freno motor suena para no tapar los frenos.
	var load_tone := lerpf(0.23, 0.52, throttle) * (1.0 - 0.3 * effort)
	var blend := [1.0 - smoothstep(650, 1120, engine_rpm),
		smoothstep(650, 1120, engine_rpm) * (1.0 - smoothstep(1160, 1660, engine_rpm)),
		smoothstep(1160, 1660, engine_rpm)]
	for i in bands.size():
		bands[i].pitch_scale = clampf(engine_rpm / RPM[i], 0.65, 1.46)
		_ramp(bands[i], float(blend[i]) * load_tone * started, dt, 8.0)
	# Turbo: silbido que crece con la carga; soplo de la válvula de alivio al soltar el acelerador.
	# El turbo gira con retardo (spool): sube despacio al pisar y cae rápido al soltar; el tono sigue al giro.
	var boost := smoothstep(900.0, 1600.0, engine_rpm)
	var spool_target := throttle * boost
	spool = move_toward(spool, spool_target, dt * (0.9 if spool_target > spool else 2.6))
	turbo.pitch_scale = clampf(engine_rpm / RPM[2], 0.6, 1.5) * lerpf(0.62, 1.12, spool)
	_ramp(turbo, spool * 0.17 * started, dt, 6.0)
	if last_throttle > 0.5 and throttle < 0.15 and spool > 0.45 and not fatigue:
		play_effect("blowoff", 0.7)
	last_throttle = throttle
	# Capa de aceleración: graves-medios con dientes; entra con la carga y cede en el corte de régimen.
	growl.pitch_scale = clampf(engine_rpm / 882.0, 0.65, 2.2)
	_ramp(growl, 0.27 * throttle * (1.0 - 0.55 * smoothstep(1700.0, 2130.0, engine_rpm)) * (1.0 - 0.6 * effort) * started, dt, 7.0)
	# Rodadura: crece con la velocidad; el tono sube con ella; la mezcla grava/asfalto la fija `gravel`.
	var rolling := smoothstep(0.8, 9.0, speed)
	var roll_pitch := clampf(0.7 + speed * 0.028, 0.7, 1.55)
	tyre_asphalt.pitch_scale = roll_pitch
	tyre_gravel.pitch_scale = roll_pitch
	_ramp(tyre_asphalt, 0.20 * rolling * (1.0 - gravel), dt, 3.0)
	_ramp(tyre_gravel, 0.22 * rolling * gravel, dt, 3.0)
	# Freno motor: el nivel II (ladrido más áspero) entra con el esfuerzo fuerte; el I, con el suave.
	var high := smoothstep(0.45, 0.85, effort)
	compression.pitch_scale = clampf(engine_rpm / 1350.0, 0.6, 1.5)
	jake_high.pitch_scale = clampf(engine_rpm / 1800.0, 0.6, 1.5)
	_ramp(compression, 0.75 * effort * (1.0 - high), dt, 6.0)
	_ramp(jake_high, 0.85 * effort * high, dt, 6.0)
	# Freno de servicio: el aire llega con retardo y sigue la presión del pedal; sin aire con freno de mano.
	var air_free := 0.0 if park else 1.0
	applied_brake = move_toward(applied_brake, brake, dt / BRAKE_LAG)
	_ramp(hiss, 0.45 * applied_brake * air_free, dt, 5.0)
	hiss.pitch_scale = 0.9 + 0.3 * applied_brake
	# Chirrido: sigue la presión real que llega a las pastillas (applied_brake), no el pedal.
	var stopping := smoothstep(4.0, 1.0, speed) * clampf((applied_brake - 0.15) * 2.0, 0.0, 1.0)
	_ramp(squeal, 0.15 * stopping * air_free, dt, 5.0)
	# PSSSHT al soltar el freno tras una frenada fuerte (con fuerza según la presión usada).
	brake_peak = maxf(brake_peak, brake)
	if had_brake and brake < 0.11:
		if brake_peak > 0.4:
			play_effect("air", clampf(brake_peak, 0.4, 1.0))
		brake_peak = 0.0
	had_brake = brake > 0.16

## Efecto de un disparo: "shift" (suma el siseo de válvula "shift_psst"), "air", "puncture", "jake_on", "jake_off",
## "park_on", "park_off", "blowoff", "horn" (bocina americana o europea según el camión), "hitch_clunk",
## "engine_stop", "suspension_creak", "suspension_thump".
## Sonido de interfaz (p. ej. confirmar un trabajo): también fuera de la conducción.
func play_ui(sample: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_play_shot(sample, 1.0)

func play_effect(sample: String, gain := 1.0) -> void:
	if not active:
		return
	_play_shot(sample, gain)
	if sample == "shift":
		_play_shot("shift_psst", gain)

## Bache o resalto: golpe de suspensión (strength 0..1) y, si es fuerte, crujido de ballestas.
func bump(strength: float) -> void:
	if not active or strength < 0.15:
		return
	_play_shot("suspension_thump", clampf(strength, 0.0, 1.0))
	if strength > 0.55:
		_play_shot("suspension_creak", strength * 0.7)

## Parada del motor: sonido propio (las capas se apagan con stop(), que llama el juego después).
func play_engine_stop() -> void:
	if not active:
		return
	stop_shot = shots[shot_index]
	_play_shot("engine_stop", 1.0)

func _play_shot(sample: String, gain: float) -> void:
	var player := shots[shot_index]
	shot_index = (shot_index + 1) % shots.size()
	if sample == "horn":
		sample = horn_clip
	player.stream = _stream(sample, false)
	var base_db: float = SHOT_LEVEL.get(sample, SHOT_DB)
	player.volume_db = base_db + linear_to_db(maxf(gain, 0.0001)) + distance_db
	player.play()

func _loop(clip: String) -> AudioStreamPlayer:
	var player := _player()
	player.stream = _stream(clip, true)
	return player

func _player() -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.volume_db = -80.0
	player.bus = MIX_BUS
	add_child(player)
	return player

## Bus propio "Motor" con limitador (una vez): suma de capas sin saturar, enviado al bus maestro.
func _ensure_bus() -> void:
	if AudioServer.get_bus_index(MIX_BUS) != -1:
		return
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, MIX_BUS)
	AudioServer.set_bus_send(index, "Master")
	var limiter := AudioEffectLimiter.new()
	limiter.threshold_db = -6.0
	limiter.ceiling_db = -1.0
	AudioServer.add_bus_effect(index, limiter)

## Rampa lineal de ganancia hacia `target` (0..1): cambios suaves, sin saltos de volumen.
func _ramp(player: AudioStreamPlayer, target: float, dt: float, rate: float) -> void:
	var gain: float = gains.get(player, 0.0)
	var next := move_toward(gain, maxf(target, 0.0), dt * rate)
	gains[player] = next
	player.volume_db = linear_to_db(maxf(next, 0.0001)) + distance_db

## Carga cada clip una sola vez (copia por modo bucle/disparo); nada se reserva por evento.
func _stream(clip: String, repeated: bool) -> AudioStreamOggVorbis:
	var key := "%s:%s" % [clip, repeated]
	if not streams.has(key):
		var original := load(AUDIO_PATH + clip + ".ogg") as AudioStreamOggVorbis
		var sample: AudioStreamOggVorbis = null
		if original != null:
			sample = original.duplicate() as AudioStreamOggVorbis
			sample.loop = repeated
		streams[key] = sample
	return streams[key]
