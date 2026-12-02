extends SceneTree
## Captura mínima del HUD de conducción en modo carrera: instancia dispatch_ui y guarda 1 PNG.
## Uso: XDG_DATA_HOME=$(mktemp -d) xvfb-run -a -s "-screen 0 1280x720x24" godot --path . \
##   --rendering-driver opengl3 --script res://games/french-truck/tests/hud_capture.gd -- SALIDA.png
const DispatchUI = preload("res://games/french-truck/ui/dispatch_ui.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	# Uso: ... -- SALIDA.png [sincarrera] [ancho=1600] [mapa] [pois|pois_lejos]
	var width := 1280
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("ancho="):
			width = int(arg.get_slice("=", 1))
	root.size = Vector2i(width, 720)
	# Las acciones de los pedales las registra delivery.gd; aquí se replican para el HUD.
	for action in ["truck_left", "truck_right", "truck_accel", "truck_brake"]:
		InputMap.add_action(action)
	var ui = DispatchUI.new()
	root.add_child(ui)
	var career := not OS.get_cmdline_user_args().has("sincarrera")
	ui.build([{"short": "Rígido", "name": "Rigid"}], career)
	ui.set_control_mode(OS.get_cmdline_user_args().has("volante"))
	ui.show_garage(false)
	ui.update_drive("La Paz", 1, 2, 12.0, "D3", "Entrega a Oruro · 42 km", 1200.0, "Cargar", false, "Exterior", 110.0)
	ui.drive_status(70.0, 180.0, 0.9, false, true, 12.0, "D3")
	ui.update_truck(300.0, 400.0, true, 0, false, false, false)
	ui.update_rest(0.7, true, false, false)
	ui.set_engine_brake(2)
	if OS.get_cmdline_user_args().has("pois_lejos"):
		# Puntos delante y fuera del círculo: flechas en el borde con su distancia.
		ui.minimap.update_pois([{"kind": "toll", "name": ""}, {"kind": "gas", "name": ""}])
		ui.minimap.set_poi_frame(0, Vector2(12, -1200), 1.2)
		ui.minimap.set_poi_frame(1, Vector2(-40, -3400), 3.4)
	elif OS.get_cmdline_user_args().has("pois"):
		ui.minimap.update_pois([{"kind": "gas", "name": ""}, {"kind": "toll", "name": ""},
			{"kind": "hotel", "name": ""}, {"kind": "toll", "name": ""}, {"kind": "town", "name": "Oruro"}])
		ui.minimap.set_poi_frame(0, Vector2(-30, -20), 0.6)
		ui.minimap.set_poi_frame(1, Vector2(22, -40), 0.3)
		ui.minimap.set_poi_frame(2, Vector2(-45, 25), 1.4)
		ui.minimap.set_poi_frame(3, Vector2(10, -150), 1.2)
		ui.minimap.set_poi_frame(4, Vector2(60, -90), 3.0)
	if ui.has_method("set_route_info"):
		ui.set_route_info(40.0, 0.36, "Oruro", 42.0)
		ui.set_alert("Peaje a 300 m")
	if OS.get_cmdline_user_args().has("mapa"):
		ui.toggle_map()
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	print("HUD OK ", out)
	quit(0)
