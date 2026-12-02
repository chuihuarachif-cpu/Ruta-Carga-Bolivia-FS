extends SceneTree
## Captura del mapa nacional con toda la red vial. Uso:
## xvfb-run -a -s "-screen 0 1280x800x24" godot --path . --rendering-driver opengl3 \
##   --script res://games/french-truck/tests/map_capture.gd -- RUTA_SALIDA
const Career = preload("res://games/french-truck/career/haul_career.gd")
const BoliviaMap = preload("res://games/french-truck/ui/bolivia_map.gd")

func _initialize() -> void:
	call_deferred("_run")

func _wait(n: int) -> void:
	for i in n:
		await process_frame

func _shot(path: String) -> void:
	await _wait(3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("SHOT ", path)

func _run() -> void:
	var out := "user://shots"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 800)
	var career := Career.new()
	var back := ColorRect.new()
	back.color = Color("0b1a22")
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(back)
	var map := BoliviaMap.new()
	map.set_anchors_preset(Control.PRESET_FULL_RECT)
	map.framed = true
	map.show_readout = false
	root.add_child(map)
	await _wait(5)
	await _shot(out.path_join("mapa_nacional_red.png"))
	# Ruta resaltada: La Paz -> Santa Cruz por el camino más corto.
	var legs := career.route_between("la_paz", "santa_cruz")
	var stops: Array = ["la_paz"]
	var line: Array = []
	for leg: Dictionary in legs:
		stops.append(leg.b)
		line.append_array(leg.line)
	map.set_itinerary(stops, line)
	await _wait(3)
	await _shot(out.path_join("mapa_nacional_ruta.png"))
	map.set_itinerary([], [])
	map.focus_place("cochabamba", 2.4)
	await _wait(3)
	await _shot(out.path_join("mapa_nacional_zoom.png"))
	quit(0)
