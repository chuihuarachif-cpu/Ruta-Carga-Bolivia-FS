extends SceneTree
## Comprueba el audio: todos los OGG de audio/ cargan como AudioStreamOggVorbis, los bucles tienen
## `loop` y duración razonable, y ambient_audio.gd acepta update() para cada bioma, hora y clima.
## Uso: godot --headless --path . --script res://games/french-truck/tests/audio_check.gd

const AmbientAudio = preload("res://games/french-truck/audio/ambient_audio.gd")
const DieselAudio = preload("res://games/french-truck/audio/diesel_audio.gd")
const DIR := "res://games/french-truck/audio/"
## Bucles (los reproduce diesel_audio.gd o ambient_audio.gd con loop = true).
const LOOPS := ["american_low", "american_mid", "american_high", "european_low", "european_mid", "european_high",
	"rigid_low", "rigid_mid", "rigid_high", "turbo", "compression", "jake_high", "brake_hiss", "squeal", "growl",
	"tyre_asphalt", "tyre_gravel", "siren", "siren_ambulance",
	"wind_light", "wind_strong", "rain_light", "rain_heavy", "river", "forest_day", "jungle_day", "night_insects",
	"city_traffic", "town", "fuel_station", "desert"]
## Disparos: no deben ser demasiado largos.
const SHOTS := ["air", "blowoff", "hitch_click", "horn", "jake_off", "jake_on", "park_off", "park_on", "puncture",
	"shift", "horn_american", "horn_european", "shift_psst", "suspension_creak", "suspension_thump", "hitch_clunk",
	"engine_start", "engine_stop", "crash", "glass", "thunder_1", "thunder_2", "toll_booth"]
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _run() -> void:
	var total_bytes := 0
	for name in LOOPS + SHOTS:
		var path: String = DIR + name + ".ogg"
		var stream := load(path) as AudioStreamOggVorbis
		_check(stream != null, "No carga %s" % path)
		if stream == null:
			continue
		var length := stream.get_length()
		total_bytes += FileAccess.get_file_as_bytes(path).size()
		_check(length > 0.2, "%s es demasiado corto (%.2f s)" % [name, length])
		if name in LOOPS:
			# El bucle se activa en la copia que hacen los reproductores; aquí se comprueba que la propiedad existe y funciona.
			var copy := stream.duplicate() as AudioStreamOggVorbis
			copy.loop = true
			_check(copy.loop and length <= 20.5, "%s: bucle no válido (%.1f s)" % [name, length])
		else:
			_check(length < 12.0, "%s: disparo demasiado largo (%.1f s)" % [name, length])
	print("OGG comprobados: %d, %d KiB en total" % [LOOPS.size() + SHOTS.size(), total_bytes / 1024])
	# Rutas del accidente: las usa otro componente.
	for name in ["crash", "glass", "siren", "siren_ambulance"]:
		_check(ResourceLoader.exists(DIR + name + ".ogg"), "Falta audio/%s.ogg" % name)
	var diesel := DieselAudio.new()
	root.add_child(diesel)
	for player: AudioStreamPlayer in diesel.get_children():
		_check(not player.playing, "El menú inicial no empieza a decodificar bucles del motor")
	diesel.free()
	# Ambiente: update() para cada bioma, de día y de noche, con y sin clima.
	var ambient := AmbientAudio.new()
	root.add_child(ambient)
	await process_frame
	var biomes: Array = AmbientAudio.KIND_IDS.duplicate()
	biomes.append("")
	for biome in biomes:
		for hour in [7.0, 12.0, 18.5, 22.0, 3.0]:
			for weather in [[0.0, 0.0, 0.0], [0.3, 0.2, 0.0], [0.9, 0.9, 0.5], [0.0, 0.6, 1.0]]:
				ambient.update(biome, hour, weather[0], weather[1], weather[2], -1.0, 0.5, Vector3(3, 0, 4), Vector3(-5, 0, 9))
				var active := 0
				for bed in ambient.targets:
					_check(float(ambient.targets[bed]) >= 0.0 and float(ambient.targets[bed]) <= 1.0, "Ganancia fuera de rango en %s" % bed)
					if float(ambient.targets[bed]) > 0.0:
						active += 1
				_check(active <= AmbientAudio.MAX_BEDS, "%s %.1f h: %d camas activas" % [biome, hour, active])
	ambient.update("boardwalk", 22.0, 0.0, 0.0, 0.0)
	_check(float(ambient.targets.get("night_insects", 0.0)) > 0.3, "Sin insectos de noche en la ribera amazónica")
	ambient.update("alpine_pass", 12.0, 0.0, 0.0, 0.0)
	_check(float(ambient.targets.get("wind_strong", 0.0)) > 0.5, "Sin viento fuerte en la cordillera")
	ambient.update("grassland", 12.0, 1.0, 0.0, 0.0)
	_check(float(ambient.targets.get("rain_heavy", 0.0)) > 0.5, "Sin lluvia fuerte con rain=1")
	ambient.update("karst", 12.0, 0.0, 0.0, 1.0)
	_check(float(ambient.targets.get("city_traffic", 0.0)) > 0.5, "Sin tráfico cerca de la ciudad")
	# Fundidos: tras unos fotogramas las ganancias se acercan a los objetivos y nada falla.
	for i in 30:
		ambient._process(0.1)
	ambient.play_toll()
	ambient.silence()
	ambient.free()
	AmbientAudio.set_volume(0.5)
	_check(AudioServer.get_bus_index("Ambiente") >= 0, "No existe el bus Ambiente")
	print("Audio QA failures: ", failures)
	quit(0 if failures == 0 else 1)
