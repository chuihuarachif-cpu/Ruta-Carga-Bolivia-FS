extends Node3D

const SkyEnvironment = preload("res://games/french-truck/world/sky_environment.gd")
const AccidentResponse = preload("res://games/french-truck/world/accident_response.gd")
const TruckView = preload("res://games/french-truck/vehicles/truck_view.gd")
const TruckDriver = preload("res://games/french-truck/characters/truck_driver.gd")
const WalkMode = preload("res://games/french-truck/characters/walk_mode.gd")
const BoliviaRoute = preload("res://games/french-truck/world/bolivia_route.gd")
const HaulCareer = preload("res://games/french-truck/career/haul_career.gd")
const RuralYard = preload("res://games/french-truck/world/rural_yard.gd")
const LogisticsParking = preload("res://games/french-truck/world/logistics_parking.gd")
const RoadTraffic = preload("res://games/french-truck/world/road_traffic.gd")
const Condition = preload("res://games/french-truck/driving/truck_condition.gd")
const TrailerYaw = preload("res://games/french-truck/driving/trailer_yaw.gd")
const DieselAudio = preload("res://games/french-truck/audio/diesel_audio.gd")
const AmbientAudio = preload("res://games/french-truck/audio/ambient_audio.gd")
const Weather = preload("res://games/french-truck/world/weather.gd")
const DispatchUI = preload("res://games/french-truck/ui/dispatch_ui.gd")
const StartupUI = preload("res://games/french-truck/ui/startup_ui.gd")
const ManualMotion = preload("res://games/french-truck/driving/manual_motion.gd")
const CATALOG := "res://games/french-truck/catalog/vehicles.json"
const CONTRACTS := "res://games/french-truck/data/contracts.json"
const PROFILE := "res://games/french-truck/app.json"
const KEYS := {
	"truck_left": [KEY_LEFT, KEY_A], "truck_right": [KEY_RIGHT, KEY_D],
	"truck_accel": [KEY_UP, KEY_W], "truck_brake": [KEY_DOWN, KEY_S]
}
const STOP_SPEED := 1.45
const BUMP_CURVATURE_MIN := 0.06   ## curvatura del suelo (1/m) desde la que suena un golpe de suspensión
const BUMP_CURVATURE_SPAN := 0.16
const STOP_RADIUS := 9.0
const REST_STOP_SPEED := 0.10
const REST_MIN_SECONDS := 2.0
const REST_MAX_SECONDS := 6.0

enum Phase { GARAGE, PICKUP, ROAD, TOLL, RESULT, RECOVERY }

const TRAILER_MASS := 4100.0
const HITCH_RADIUS := 2.1
const HITCH_SPEED := 1.2
const HITCH_ANGLE := 0.52
const HITCH_ASSIST_RANGE := 11.0
const YARD_SPEED := 9.0
const BASE_YAW := -1.12
const SERVICE_RADIUS := 9.0
const ROOF_MOUNT_OFFSET := Vector3(0, 0.12, 1.05)
const ROOF_FORWARD_PITCH := -0.30
const CAB_FOV := 70.0
const CAB_NEAR := 0.05
const CAB_YAW_MAX := 1.92
const CAB_PITCH_MIN := -0.61
const CAB_PITCH_MAX := 0.35
const CAB_PITCH_HOME := -0.05
## Cámara exterior: recentrado automático tras soltar el dedo y vista lateral de maniobra.
const ORBIT_HOME_YAW := 0.18           ## casi detrás del camión, desfase lateral mínimo
const ORBIT_HOME_PITCH := 0.22
const ORBIT_DRIVE_DISTANCE := 19.0     ## exterior al rodar: 19 m detrás (ronda 5: más cerca para que el camión se vea)
const CAMERA_AIM_DROP := 2.4           ## la mira baja 1,2 m: el remolque sube en el cuadro, sobre los controles
const CAMERA_LIFT := -0.2
const CAMERA_LOOK_AHEAD := 18.0        ## mira unos metros por delante; crece poco con la velocidad
const CAMERA_LOOK_AHEAD_FAST := 20.0
const CAMERA_FOV_BASE := 62.0
const ORBIT_RECENTER_DELAY := 2.2
const MANEUVER_YAW := -0.35
const MANEUVER_PITCH := 0.36
const MANEUVER_DISTANCE := 11.0

var cargo_loaded := false
var tank := 0.0
var fuel := 0.0
var fatigue := 0.0
var sleeping := false
var rest_elapsed := 0.0
var rest_initial_fatigue := 0.0
var restore_roof_after_rest := false
var restore_yaw_after_rest := 0.0
var safe_offset := 12.0
var headlights := false
## El jugador apagó los faros a mano en este encargo: no se vuelven a encender solos.
var lights_off_by_hand := false
var indicator := 0
var blink_timer := 0.0
var active_beam: SpotLight3D
var shade_material: ShaderMaterial
var tractor_shadow: MeshInstance3D
var trailer_shadow: MeshInstance3D

var dispatching := false
var phase: Phase = Phase.GARAGE
var vehicles: Array
var jobs: Array
var offered: Array
var selected_vehicle := 0
var selected_job := 0
var cabin_preferences: Dictionary = {}
var job: Dictionary
var leg := 0
var bolivianos := 0
var deliveries := 0
var save_path: String

var truck: TruckView
var boarding_driver: TruckDriver
var road_control_passed := false
var region: BoliviaRoute
var garage_set: Node3D
var camera: Camera3D
var ui: DispatchUI
var startup: StartupUI
var driver := ManualMotion.new()
var car_stats := ArcadeCar.new()
var road_s := 0.0
var trailer_heading := 0.0
var trailer_spin := 0.0
var trailer_dyn := TrailerYaw.new()
var trailer_load_k := 0.0
var trailer_mass_k := 0.0
var previous_hitch: Vector3
var hud_timer := 0.0
var steer_smooth := 0.0
var roof_view := false
## Vista de cabina (primera persona desde el asiento del conductor): ciclo Exterior -> Cabina -> Techo.
var cab_view := false
var cab_yaw := 0.0
var cab_pitch := CAB_PITCH_HOME
var cab_idle := 0.0
var displayed_cab := Vector2(0, CAB_PITCH_HOME)
var cab_head := Vector3.ZERO
var restore_cab_after_rest := false
var shake_time := 0.0
var roof_yaw := 0.0
var roof_pitch := ROOF_FORWARD_PITCH
var orbit_yaw := 0.42
var orbit_pitch := 0.29
var orbit_distance := 16.0
var camera_truck: TruckView
var displayed_orbit := Vector3.ZERO
var displayed_roof := Vector2(0, ROOF_FORWARD_PITCH)
var displayed_camera_center := Vector3.ZERO
var camera_center_ready := false
var camera_heading := 0.0
var orbit_idle := 0.0
var maneuver_blend := 0.0
var camera_fov := 60.0
var orbit_mouse_down := false
var boarding_view_weight := 0.0
var boarding_view_point := Vector3.ZERO
var boarding_view_focus := Vector3.ZERO
var touches: Dictionary = {}
var career: HaulCareer
var condition := Condition.new()
var traffic: RoadTraffic
var audio: DieselAudio
var ambient: AmbientAudio
var ambient_timer := 0.0
var weather := Weather.new()
var rain_fx: GPUParticles3D
var ground_surface := "asphalt"    ## superficie bajo el camión en el último paso (sonido de rodadura)
var bump_cooldown := 0.0
## Cuánto suena la rodadura de grava según la superficie (el asfalto y el hormigón no).
const GRAVEL_MIX := {"gravel": 1.0, "dirt": 0.9, "ripio": 0.85, "sand": 0.8, "mud": 0.7, "grass": 0.5, "water": 0.4, "salt": 0.3}
var trailer_selection := 0
var load_selection := 0
var train_size := 1
var handbrake := false
## Freno motor por niveles (0 apagado, 1 bajo, 2 alto): tecla B; el pedal de freno no lo activa (contrato).
var engine_brake_level := 0
## Choque con el tráfico: daño de la carga del encargo (0..1), choques del encargo y sacudida de cámara.
var cargo_damage := 0.0
var crashes_this_job := 0
var crash_shake := 0.0
## Multa que la policía cobrará al llegar (0 = ninguna).
var pending_fine := 0
var response: AccidentResponse
## Masa del coche del tráfico que se usa en el intercambio de momento (kg).
const CAR_MASS := 1400.0
const REPAIR_FULL := 6800
var cruise_speed := 0.0
var checkpoint_timer := 0.0
var notice_timer := 0.0
## Avisos de peaje y estación ya dados en este tramo (clave: nombre del servicio o "toll").
var alerted: Dictionary = {}
## Encargo y tramo a los que pertenecen los avisos; al cambiar se vacían.
var alert_stamp := -1
## Página de puntos de interés del minimapa (clave y lista); cambia solo con la página.
var poi_key := -1
var route_marks_key := -1
var poi_defs: Array = []
var menu_page := "main"
var performance_mode := false
var shadows_enabled := true
var sunlight: DirectionalLight3D
var base_yard: RuralYard
var base_view := "house"
var walk: Node
var interp_truck: Node3D
var interp_position := Vector3.ZERO
## El conductor ya subió a pie: al tomar el trabajo no se repite la animación de la caseta.
var driver_aboard := false
var base_focus := Vector3.ZERO
var base_camera_ready := false
var hitch_marker: Node3D
var hitch_ring_material: StandardMaterial3D
var hitch_assisting := false
var last_result: Dictionary = {}
var sky_environment: Environment


func _ready() -> void:
	_register_controls()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
	var profile: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PROFILE))
	vehicles = data.vehicles
	jobs = JSON.parse_string(FileAccess.get_file_as_string(CONTRACTS))
	save_path = profile.save.path
	if not Engine.has_meta("legacy_truck_qa"):
		career = HaulCareer.new()
		bolivianos = HaulCareer.START_BALANCE
		selected_vehicle = 1
		driver.explicit_gear = true
	_load_career()
	_add_environment()
	camera = Camera3D.new()
	camera.fov = 60.0
	camera.near = 0.28
	camera.far = 830.0
	add_child(camera)
	camera.current = true
	rain_fx = Weather.make_rain(camera)
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	ui = DispatchUI.new()
	add_child(ui)
	ui.build(vehicles, career != null)
	ui.truck_selected.connect(_choose_truck)
	ui.cabin_selected.connect(_choose_cabin)
	ui.contract_selected.connect(_choose_job)
	ui.dispatch.connect(_dispatch)
	ui.interact.connect(_interact)
	ui.garage_requested.connect(_garage_requested)
	ui.camera_switch.connect(_switch_camera)
	ui.hitch_requested.connect(_switch_hitch)
	ui.light_requested.connect(_switch_lights)
	ui.rest_requested.connect(_start_rest)
	ui.zoom_requested.connect(_zoom)
	ui.map_toggled.connect(func() -> void:
		touches.clear()
		orbit_mouse_down = false
		ui.steering_wheel.release_wheel())
	if career == null:
		_show_garage()
		return
	audio = DieselAudio.new()
	add_child(audio)
	ambient = AmbientAudio.new()
	add_child(ambient)
	ui.setup_trailers(career.trailers)
	ui.home_selected.connect(_choose_home)
	ui.house_preview.connect(_preview_house)
	ui.base_requested.connect(_view_base)
	ui.result_choice.connect(_on_result_choice)
	ui.menu_changed.connect(_change_menu)
	ui.rental_confirmed.connect(_confirm_rental)
	ui.performance_requested.connect(_toggle_performance)
	_apply_performance()
	ui.trailer_selected.connect(_choose_trailer)
	ui.cargo_selected.connect(_choose_load)
	ui.train_selected.connect(_choose_train)
	ui.fleet_requested.connect(_purchase)
	ui.control_mode_requested.connect(_toggle_control)
	ui.handbrake_requested.connect(_toggle_handbrake)
	ui.engine_brake_requested.connect(_cycle_engine_brake)
	ui.transmission_requested.connect(_toggle_gear)
	ui.cruise_requested.connect(_toggle_cruise)
	ui.set_control_mode(int(career.data.controls) == 1)
	if String(career.data.home).is_empty() or (int(career.data.get("modular_style", -1)) >= 0 and career.at_home() and career.data.active.is_empty()):
		startup = StartupUI.new()
		add_child(startup)
		startup.begin(self)
		return
	StartupUI.load_audio_settings()
	if not career.data.active.is_empty():
		_resume_haul()
	else:
		ui.map_view.home = career.data.home
		_show_garage()

func _physics_process(dt: float) -> void:
	_guard_teleport()
	_physics_step(dt)
	# La cámara sigue al camión en el mismo tick de física; el motor la interpola con él (sin tirones).
	var physics_view := _camera_follows_physics()
	_set_camera_physics(physics_view)
	if physics_view:
		_update_camera(dt)

func _physics_step(dt: float) -> void:
	_update_day(dt)
	_update_ambient(dt)
	if phase not in [Phase.PICKUP, Phase.ROAD] or ui.map_panel.visible:
		return
	if is_instance_valid(boarding_driver):
		return
	if sleeping:
		if career != null:
			audio.update(dt, 0, 0, 0, true, false)
		_update_rest(dt)
		return
	_drive(dt)
	hud_timer -= dt
	if hud_timer <= 0.0:
		hud_timer = 0.08
		_update_hud()

func _process(dt: float) -> void:
	if is_instance_valid(boarding_driver) and not boarding_driver.advance(dt):
		_clear_boarding()
	if notice_timer > 0.0:
		notice_timer -= dt
		if notice_timer <= 0.0:
			ui.set_notice("")
	if _base_camera_active():
		_update_base_camera(dt)
	elif is_instance_valid(truck) and not (is_instance_valid(startup) and startup.active):
		_set_camera_physics(_camera_follows_physics())
		if not _camera_follows_physics():
			_update_camera(dt)
	_update_hitch_marker(dt)

## La cámara del camión se mueve en la física (interpolada con él) salvo en las vistas que se animan en _process.
func _camera_follows_physics() -> bool:
	return (is_instance_valid(truck) and not is_instance_valid(boarding_driver) and not is_instance_valid(walk)
		and not _base_camera_active() and not (is_instance_valid(startup) and startup.active))

func _set_camera_physics(on: bool) -> void:
	var mode := Node.PHYSICS_INTERPOLATION_MODE_INHERIT if on else Node.PHYSICS_INTERPOLATION_MODE_OFF
	if camera.physics_interpolation_mode != mode:
		camera.physics_interpolation_mode = mode
		camera.reset_physics_interpolation()

## Un teletransporte (reinicio, garaje, acople, recuperación) no debe interpolarse: sería una estela de un tick.
func _guard_teleport() -> void:
	if not is_instance_valid(truck):
		return
	var here := truck.global_position
	if truck != interp_truck or here.distance_to(interp_position) > 6.0:
		reset_truck_interpolation()
	interp_truck = truck
	interp_position = here

func reset_truck_interpolation() -> void:
	if is_instance_valid(truck):
		truck.reset_physics_interpolation()
		interp_position = truck.global_position
	if is_instance_valid(tractor_shadow):
		tractor_shadow.reset_physics_interpolation()
	if is_instance_valid(trailer_shadow):
		trailer_shadow.reset_physics_interpolation()
	if is_instance_valid(camera):
		camera.reset_physics_interpolation()

func _unhandled_input(event: InputEvent) -> void:
	if not is_instance_valid(ui) or (is_instance_valid(startup) and startup.active):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_E: _interact()
			KEY_C: _switch_camera()
			KEY_F: _switch_hitch()
			KEY_H: _switch_lights(0)
			KEY_T: _start_rest()
			KEY_P: _toggle_handbrake()
			KEY_B: _cycle_engine_brake()
			KEY_R: _toggle_gear()
			KEY_V: _toggle_cruise()
			KEY_G: _honk()
			KEY_Z: _switch_lights(-1)
			KEY_X: _switch_lights(1)
			KEY_M:
				if phase not in [Phase.TOLL, Phase.RESULT, Phase.RECOVERY] and (career == null or not String(career.data.home).is_empty()):
					ui.toggle_map()
			KEY_ESCAPE:
				if ui.map_panel.visible:
					ui.toggle_map()
				else:
					_garage_requested()
		return
	if phase in [Phase.TOLL, Phase.RESULT, Phase.RECOVERY] or ui.map_panel.visible:
		touches.clear()
		orbit_mouse_down = false
		return
	if event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.button_index == MOUSE_BUTTON_LEFT:
			orbit_mouse_down = event.pressed and not ui.blocks_camera_gesture(event.position)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom(-1.4)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom(1.4)
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		if orbit_mouse_down and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_look(event.relative)
	elif event is InputEventScreenTouch:
		if event.pressed and not ui.blocks_camera_gesture(event.position):
			touches[event.index] = event.position
		elif not event.pressed:
			touches.erase(event.index)
	elif event is InputEventScreenDrag and touches.has(event.index):
		if touches.size() == 1:
			_look(event.relative)
		elif touches.size() == 2:
			var keys := touches.keys()
			var other: Vector2 = touches[keys[1] if keys[0] == event.index else keys[0]]
			var before: Vector2 = touches[event.index]
			_zoom((before.distance_to(other) - event.position.distance_to(other)) * 0.038)
		touches[event.index] = event.position

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		touches.clear()
		orbit_mouse_down = false
		if is_instance_valid(ui):
			ui.steering_wheel.release_wheel()
		_store_checkpoint()
		for action: String in KEYS:
			Input.action_release(action)

func _register_controls() -> void:
	for action: String in KEYS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for key in KEYS[action]:
			var input := InputEventKey.new()
			input.physical_keycode = key
			InputMap.action_add_event(action, input)

func _show_garage() -> void:
	phase = Phase.GARAGE
	driver_aboard = false
	if audio != null:
		audio.play_engine_stop()    # solo suena si el motor estaba en marcha; stop() no lo corta
		audio.stop()
	if ambient != null:
		ambient.silence()
	_remove_region()
	if not is_instance_valid(garage_set):
		_make_garage()
	roof_view = false
	cab_view = false
	orbit_yaw = BASE_YAW if career != null else 1.92
	orbit_pitch = 0.28
	base_camera_ready = false
	ui.hide_result()
	ui.show_loading("")
	ui.show_garage(true)
	if career != null:
		if is_instance_valid(truck):
			_remove_truck()
		_change_menu("main")
		_park_equipment()
		return
	_choose_truck(selected_vehicle)

func _choose_truck(index: int) -> void:
	if phase != Phase.GARAGE or index < 0 or index >= vehicles.size():
		return
	if career != null:
		if menu_page != "rent":
			return
		if not career.at_home() and int(career.data.truck) >= 0:
			index = int(career.data.truck)
		selected_vehicle = index
		_refresh_offers()
		return
	selected_vehicle = index
	selected_job = 0
	var spec: Dictionary = vehicles[index]
	var contract_vehicle: String = spec.get("contracts_for", spec.id)
	offered = jobs.filter(func(candidate: Dictionary) -> bool: return candidate.vehicle == contract_vehicle)
	ui.set_garage(index, offered, selected_job, bolivianos, deliveries)
	orbit_distance = ORBIT_DRIVE_DISTANCE
	ui.set_vehicle(String(spec.body))
	ui.set_cabin_options(_articulated(), _selected_sleeper())
	_choose_job(0)
	_save_career()

func _selected_sleeper() -> bool:
	var spec: Dictionary = vehicles[selected_vehicle]
	if career != null:
		if not career.at_home() and int(career.data.truck) >= 0:
			return bool(career.data.sleeper)
		var rental: Dictionary = career.data.rental
		if menu_page != "rent" and rental.get("vehicle_id", "") == spec.id:
			return bool(rental.sleeper)
	var default_sleeper: bool = bool(spec.get("default_sleeper", spec.style != "euro" or spec.has("model")))
	var preference: Variant = cabin_preferences.get(spec.id, default_sleeper)
	return _articulated() and (preference if preference is bool else default_sleeper)

func _choose_cabin(sleeper: bool) -> void:
	if phase != Phase.GARAGE or not _articulated() or sleeper == _selected_sleeper() or (career != null and (not career.at_home() or menu_page != "rent")):
		return
	cabin_preferences[vehicles[selected_vehicle].id] = sleeper
	if career != null:
		_refresh_offers(String(job.get("target", "")))
	else:
		ui.set_cabin_options(true, sleeper)
		_spawn_truck()
	_save_career()

func _choose_job(index: int) -> void:
	if phase != Phase.GARAGE or index < 0 or index >= offered.size():
		return
	selected_job = index
	job = offered[index]
	ui.set_job(job, job.legs.size() - 1)
	if career != null:
		# Un encargo bloqueado se puede ver pero no despachar.
		ui.depart.disabled = not _equipment_ready() or bool(job.get("locked", false))
		return
	_spawn_truck()

func _clear_boarding() -> void:
	if is_instance_valid(boarding_driver):
		boarding_driver.queue_free()
		boarding_driver = null

## Sube al conductor por la puerta izquierda de la cabina. `ground` permite usarlo en el patio de la casa.
func _board_driver(from := Vector3.INF, ground := Callable()) -> void:
	var surface := ground
	if not surface.is_valid() and is_instance_valid(region):
		surface = region.tire_height
	if not surface.is_valid() or not is_instance_valid(truck):
		return
	_clear_boarding()
	boarding_driver = TruckDriver.new()
	boarding_driver.name = "ConductorSubiendo"
	boarding_driver.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(boarding_driver)
	boarding_driver.begin(truck, truck.driver_door_point(), surface, from)

## Modo a pie en la casa: el jugador aparece frente a su puerta y camina hasta su camión.
func walk_begin() -> bool:
	walk_end()
	var yard := garage_set as RuralYard
	if career == null or phase != Phase.GARAGE or yard == null or yard.parking == null:
		return false
	walk = WalkMode.new()
	add_child(walk)
	walk.boarded.connect(_walk_boarded)
	walk.begin(self)
	return true

func walk_end() -> void:
	if is_instance_valid(walk):
		walk.end()
	walk = null

## Ya dentro de la cabina: sigue el flujo normal de la base, la caseta de trabajos con el camión listo.
func _walk_boarded() -> void:
	walk_end()
	driver_aboard = true
	if is_instance_valid(startup):
		startup._enter_aboard()

func _remove_truck() -> void:
	_clear_boarding()
	if is_instance_valid(hitch_marker):
		hitch_marker.hide()
	if is_instance_valid(truck):
		remove_child(truck)
		truck.queue_free()
		truck = null

func _spawn_truck() -> void:
	_remove_truck()
	truck = TruckView.new()
	add_child(truck)
	var config := job if career != null else {}
	if career != null:
		var owned: Dictionary = career.data.owned.get(career.truck_key(vehicles[selected_vehicle], _selected_sleeper()), {})
		if owned.has("color"):
			truck.paint_color = Color(String(owned.color))
	truck.build(_articulated(), job.body, vehicles[selected_vehicle], _selected_sleeper(), config)
	active_beam = SpotLight3D.new()
	active_beam.name = "LuzDeCarretera"
	active_beam.position = Vector3(0, -1.45, -0.33)
	active_beam.rotation.x = -0.08
	var paired: bool = region == null or not region.fluid
	# Dos faros con borde suave y caída gradual; en Fluida un solo haz con la misma caída.
	active_beam.light_energy = 1.7 if paired else 2.7
	active_beam.spot_range = 58.0
	active_beam.spot_angle = 34.0
	active_beam.spot_attenuation = 1.15
	active_beam.spot_angle_attenuation = 1.6
	active_beam.light_color = Color("ffeccb")
	active_beam.light_specular = 0.6
	if paired:
		active_beam.position.x = -0.78
		var partner := active_beam.duplicate() as SpotLight3D
		partner.name = "LuzDeCarreteraDer"
		partner.position = Vector3(1.56, 0.0, 0.0)
		active_beam.add_child(partner)
	active_beam.visible = headlights
	truck.roof.add_child(active_beam)
	truck.lights(headlights, false, false, 0, false)
	var shadow_length := 6.6 if _articulated() else 9.3
	tractor_shadow = _make_contact_shadow(Vector2(3.5, 8.2 if truck.has_imported_body else shadow_length))
	truck.add_child(tractor_shadow)
	tractor_shadow.top_level = true
	trailer_shadow = null
	if truck.trailer != null:
		trailer_shadow = _make_contact_shadow(Vector2(3.5, 13.0))
		truck.add_child(trailer_shadow)
		trailer_shadow.top_level = true
		if career == null and truck.has_imported_body:
			truck.trailer.hide()
			trailer_shadow.hide()
	_update_contact_shadows()

func _articulated() -> bool:
	return String(vehicles[selected_vehicle].kind) == "articulated"

func _dispatch() -> void:
	if phase != Phase.GARAGE:
		return
	if career != null:
		_dispatch_haul()
		return
	remove_child(garage_set)
	garage_set.queue_free()
	garage_set = null
	leg = 0
	phase = Phase.PICKUP
	cargo_loaded = false
	tank = float(vehicles[selected_vehicle].fuel)
	fuel = tank
	fatigue = 0.0
	indicator = 0
	orbit_yaw = ORBIT_HOME_YAW
	orbit_pitch = 0.30
	orbit_distance = ORBIT_DRIVE_DISTANCE
	roof_yaw = 0.0
	if truck.has_imported_body:
		truck.trailer.show()
		trailer_shadow.show()
	_load_region()
	_set_engine(false)
	ui.show_garage(false)
	_update_hud()

func _load_region(checkpoint := {}) -> void:
	# The light follows the job's clock, which is continuous across tolls, so snapping here never shows a step.
	SkyEnvironment.reset_day_phase()
	if career != null:
		_load_haul_region(checkpoint)
		return
	var next_department := ""
	if _has_next_leg():
		next_department = BoliviaRoute.ROADS[job.legs[leg + 1]].department
	region = BoliviaRoute.new()
	region.name = "DepartamentoActivo"
	add_child(region)
	region.build(job.legs[leg], job.destination, next_department, job.origin if leg == 0 else "", _articulated())
	_reset_at(BoliviaRoute.START)
	if _articulated() and not cargo_loaded:
		var spot := BoliviaRoute.PICKUP - truck.hitch.position.z - truck.body.position.z
		var at := region.road_point(spot, region.pickup_lateral)
		var forward := region.road_forward(spot)
		truck.park_trailer(at, atan2(-forward.x, -forward.z))
		truck.cargo_visual.hide()
		truck.suspension(region.tire_height, 1.0 / 60.0, 0.0, Vector2.ZERO)
	_update_contact_shadows()

func _remove_region() -> void:
	base_yard = null
	if is_instance_valid(region):
		if rain_fx.emitting:
			rain_fx.emitting = false
		if weather.rain > 0.0:
			SkyEnvironment.set_weather(0.0)
		remove_child(region)
		region.queue_free()
		region = null

func _reset_at(offset: float, lateral := 2.55) -> void:
	_clear_boarding()
	var position_on_road := region.road_point(offset, lateral)
	var side_height := region.drive_surface_height(offset, lateral)
	if side_height < INF:
		position_on_road = region.land_point(offset, lateral)
		position_on_road.y = side_height - 0.025
	driver.reset(position_on_road, region.road_forward(offset))
	safe_offset = offset
	truck.vehicle_spring = Vector3.ZERO
	truck.spring_velocity = Vector3.ZERO
	truck.body.position.y = 0.0
	truck.body.rotation = Vector3.ZERO
	driver.wheel_spin_f = 0.0
	driver.wheel_spin_r = 0.0
	car_stats.nitro_on = false
	road_s = offset
	trailer_heading = driver.heading
	trailer_dyn.reset(trailer_heading)
	trailer_spin = 0.0
	truck.position = driver.position
	truck.rotation.y = driver.heading
	truck.pose(0, 0, 0, 0, 0)
	if career != null:
		# La página activa se construye ya; las vecinas se completan por etapas durante los primeros ticks.
		region.stream(offset, false, true)
		if truck.attached:
			truck.connect_trailer()
		truck.suspension(region.tire_height, 1.0 / 60.0, 0.0, Vector2.ZERO, true)
	if truck.hitch != null:
		previous_hitch = truck.hitch.global_position
	reset_truck_interpolation()

func _set_engine(loaded_cargo: bool) -> void:
	var spec: Dictionary = vehicles[selected_vehicle]
	driver.wheelbase = float(spec.wheelbase)
	var trailer_kg := TRAILER_MASS if truck.attached else 0.0
	if career != null and truck.attached:
		trailer_kg = float(job.model.tare) * int(job.train) + (int(job.train) - 1) * 1350.0
	var cargo_kg := float(job.mass) if loaded_cargo and (truck.trailer == null or truck.attached) else 0.0
	driver.mass = float(spec.mass) + trailer_kg + cargo_kg
	driver.b = driver.wheelbase * (0.49 if _articulated() else 0.44)
	driver.a = driver.wheelbase - driver.b
	driver.inertia = driver.mass * driver.a * driver.b * (1.48 if _articulated() else 1.22)
	driver.cg_height = 1.30 if loaded_cargo else 0.94
	driver.power = float(spec.power)
	driver.cda = float(spec.cda)
	driver.mu = 0.83
	driver.brake_g = 0.61 if _articulated() else 0.72
	# Los frenos se dimensionan para un peso de referencia: cargado frena más largo que vacío.
	driver.brake_ref_mass = float(spec.mass) + (21000.0 if _articulated() else 4200.0)
	driver.engine_brake_w = float(spec.power) * 0.75
	driver.heavy = true
	driver.driveline_kg = ManualMotion.driveline_kg_for(float(spec.mass))   # 0-60 vacío ~14 s
	driver.lock_max = 0.55
	driver.top_target = float(spec.top_kmh) / 3.6
	driver.rack_in = 2.4
	driver.rack_out = 3.0
	driver.speed_lock_k = 0.50
	driver.track = 1.85
	driver.load_sens = 0.55
	driver.gearbox_on = true
	driver.gear_count = 12 if _articulated() else 8
	driver.shift_time = 0.42 if _articulated() else 0.34
	trailer_mass_k = trailer_kg / maxf(driver.mass, 1.0)
	truck.train_load_k = trailer_load_k
	truck.set_body_load(clampf((driver.cg_height - 0.94) / 0.36, 0.0, 1.0))
	trailer_load_k = clampf(cargo_kg / 22000.0, 0.0, 1.0) if _articulated() else 0.0
	driver.wheel_radius_f = float(spec.radius)
	driver.wheel_radius_r = float(spec.radius)

func _drive(dt: float) -> void:
	var old_position := driver.position
	var lateral := region.lateral_offset(driver.position, road_s)
	var road_width := region.width_at(road_s)
	var previous_side_road := region.can_drive_side_road(road_s, lateral)
	var off_road := absf(lateral) > road_width and not previous_side_road
	var in_yard := _in_base_yard(driver.position)
	if in_yard:
		off_road = false
	var limit := float(vehicles[selected_vehicle].top_kmh) / 3.6
	if in_yard:
		limit = minf(limit, YARD_SPEED)
	if previous_side_road:
		var parador := region.service_road_height(road_s, lateral) < INF
		limit = minf(limit, 7.5 if parador else 14.0)
	if region.cliff_edge(road_s):
		limit = minf(limit, 11.2)
	if fatigue > 0.85:
		limit *= 0.82
	if fuel < 0.1:
		limit = minf(limit, 1.6)
	if career != null and condition.punctured():
		limit = minf(limit, 6.8)
	var gas := Input.get_action_strength("truck_accel") if driver.vx < limit else 0.0
	var brake := Input.get_action_strength("truck_brake")
	var steer_target := Input.get_axis("truck_left", "truck_right")
	# El volante de un camión pesado no salta: sube con rampa suave y vuelve al centro más rápido.
	# Teclado: ~2 s de tope a tope parado, más lento a velocidad de carretera. Volante táctil: sigue al dedo.
	steer_smooth = driver.shape_steer(steer_smooth, steer_target, dt, ui.steering_wheel.finger != -1)
	var steer := steer_smooth
	var surface := "asphalt"
	if off_road:
		surface = region.surface_at(road_s, lateral)
	elif region.profile == "cliff" and region.cliff_edge(road_s):
		surface = "ripio"
	elif previous_side_road and region.service_road_height(road_s, lateral) < INF:
		surface = "concrete"
	if off_road and driver.vx > 7.4:
		gas = 0.0
	ground_surface = surface
	var park_hold := false
	if career != null:
		if brake > 0.04 or handbrake or driver.gear != "D":
			cruise_speed = 0.0
		elif cruise_speed > 0.0 and driver.vx < limit:
			gas = maxf(gas, clampf((minf(cruise_speed, limit) - driver.vx) * 0.36 + 0.10, 0, 1))
		if handbrake and gas > 0.1 and driver.gear in ["D", "R"] and not sleeping:
			# Como el freno de estacionamiento automático: al acelerar con marcha puesta se suelta solo.
			handbrake = false
			cruise_speed = 0.0
			audio.play_effect("park_off")
			_notice("Freno de mano liberado")
		if handbrake:
			gas = 0.0
			brake = maxf(brake, 0.62)
			park_hold = absf(driver.vx) < 0.35 and absf(driver.vy) < 0.25
		# El tráfico solo reacciona al camión; el camión nunca frena solo por curvas ni por un coche delante.
		_update_traffic(dt, lateral)
		if is_instance_valid(response):
			response.update(dt, road_s)
		if driver.gear == "R" and absf(driver.vx) > 5.0:
			gas = 0.0
		steer = _hitch_assist(steer)
		var spec: Dictionary = vehicles[selected_vehicle]
		var reduction := lerpf(1.55, 1.0, smoothstep(1.0, 8.0, absf(driver.vx))) if int(job.train) > 2 else 1.0
		driver.power = float(spec.power) * condition.power_factor() * reduction
		driver.brake_g = (0.61 if _articulated() else 0.72) * condition.brake_factor()
		driver.mu = 0.49 if condition.punctured() else 0.83
		if condition.punctured() and absf(driver.vx) > 1.0:
			steer = clampf(steer - 0.10, -1.0, 1.0)
		if condition.steering_damage > 0.01 and absf(driver.vx) > 1.0:
			# Dirección desalineada por un choque: el camión tira un poco hacia un lado.
			steer = clampf(steer + condition.steering_pull() * clampf(absf(driver.vx) / 8.0, 0.0, 1.0), -1.0, 1.0)
	driver.engine_brake_level = engine_brake_level
	if park_hold:
		driver.vx = 0.0
		driver.vy = 0.0
		driver.velocity = Vector3.ZERO
		driver.yaw_rate = 0.0
		driver.engine_brake_effort = 0.0
	else:
		driver.step(dt, Vector3(steer, gas, brake), handbrake, car_stats, surface, region.surface_normal(road_s))
	_constrain_to_yard()
	road_s = region.progress(driver.position)
	region.stream(road_s, true)
	lateral = region.lateral_offset(driver.position, road_s)
	var ahead := (driver.position - region.road_point(road_s)).dot(region.road_forward(road_s))
	var shoulder := region.shoulder_at(road_s, lateral)
	var side_road := region.can_drive_side_road(road_s, lateral)
	if not side_road and region.cliff_edge(road_s) and absf(lateral) > shoulder:
		_recover()
		return
	var drive_edge := region.driving_limit(road_s, lateral)
	if not side_road and (absf(lateral) > drive_edge or absf(ahead) > 3.0
			or road_s >= region.route_length - 8.0):
		if previous_side_road:
			driver.position = old_position
			road_s = region.progress(old_position)
		else:
			road_s = minf(road_s, region.route_length - 8.0)
			driver.position = region.road_point(road_s, clampf(lateral, -drive_edge, drive_edge))
		lateral = region.lateral_offset(driver.position, road_s)
		driver.vx *= 0.68
		driver.vy *= 0.5
	if _pending_road_control() and road_s > region.road_control + 3.4:
		road_s = region.road_control + 3.4
		lateral = clampf(lateral, -region.width_at(road_s) + 1.20, region.width_at(road_s) - 1.20)
		driver.position = region.road_point(road_s, lateral)
		driver.vx = 0.0
		driver.vy = 0.0
		driver.yaw_rate = 0.0
		driver.velocity = Vector3.ZERO
	if truck.trailer != null and not truck.attached:
		var parked := truck.trailer.to_local(driver.position)
		var before := truck.trailer.to_local(old_position)
		var z_min := -0.87 if career == null else float(job.model.front) + 0.53
		var z_max: float = truck.trailer_rear + 2.40
		# Solo detiene al camión al entrar en el remolque; si ya estaba dentro puede salir (nunca queda atrapado).
		var was_inside: bool = absf(before.x) < 2.43 and before.z > z_min and before.z < z_max
		if absf(parked.x) < 2.43 and parked.z > z_min and parked.z < z_max and not was_inside:
			driver.position = old_position
			road_s = region.progress(old_position)
			lateral = region.lateral_offset(old_position, road_s)
			driver.vx = 0.0
			driver.vy = 0.0
	if absf(lateral) < road_width * 0.34 and not region.cliff_edge(road_s):
		safe_offset = road_s
	var side_height := region.drive_surface_height(road_s, lateral)
	driver.position.y = side_height - 0.025 if side_height < INF else region.elevation(road_s)
	truck.position = driver.position
	truck.rotation.y = driver.heading
	var swing := 0.0
	if truck.attached:
		var hitch_pos := truck.hitch.global_position
		var movement := hitch_pos - previous_hitch
		var trailer_right := Vector3.RIGHT.rotated(Vector3.UP, trailer_heading)
		var trailer_forward := Vector3.FORWARD.rotated(Vector3.UP, trailer_heading)
		trailer_dyn.angle = trailer_heading
		trailer_dyn.load_k = trailer_load_k
		trailer_heading = trailer_dyn.step(dt, movement.dot(trailer_right), movement.dot(trailer_forward),
			truck.trailer_lever, driver.heading)
		swing = clampf(wrapf(trailer_heading - driver.heading, -PI, PI), -0.84, 0.84)
		trailer_heading = driver.heading + swing
		trailer_spin += movement.dot(trailer_forward) / (driver.wheel_radius_r if career == null else truck.trailer_radius)
		# Reacción del remolque sobre la tractora: pequeño momento de guiñada en la quinta rueda.
		var reaction := clampf(trailer_dyn.accel * trailer_mass_k * 0.10, -0.35, 0.35)
		driver.yaw_rate += reaction * dt * (0.6 if absf(driver.vx) > 1.0 else 0.0)
		previous_hitch = hitch_pos
	truck.pose(driver.wheel_angle, driver.wheel_spin_f, driver.wheel_spin_r, swing, trailer_spin)
	var sag := minf(driver.mass * 0.0000046, 0.112)
	truck.suspension(region.tire_height, dt, sag, Vector2(driver.ax_body, driver.ay_body))
	bump_cooldown = maxf(0.0, bump_cooldown - dt)
	if audio != null and bump_cooldown <= 0.0 and absf(driver.vx) > 2.0:
		# Reductor, bache o resalto: curvatura del suelo (1/m) = sacudida / v². Las lomas suaves rondan 0,01.
		var curvature: float = truck.body_ride.jolt / (driver.vx * driver.vx)
		if curvature > BUMP_CURVATURE_MIN:
			bump_cooldown = 0.35
			audio.bump(clampf((curvature - BUMP_CURVATURE_MIN) / BUMP_CURVATURE_SPAN, 0.0, 1.0)
				* clampf(0.4 + absf(driver.vx) / 12.0, 0.4, 1.0))
	if truck.attached and region.cliff_edge(road_s):
		for wheel in truck.trailer_layout:
			var wheel_s := region.progress(wheel.global_position)
			var wheel_x := region.lateral_offset(wheel.global_position, wheel_s)
			if absf(wheel_x) > region.width_at(wheel_s) + 0.38:
				_recover()
				return
	_update_contact_shadows()
	blink_timer = fposmod(blink_timer + dt, 0.80)
	# Al anochecer (fase del día > 0,85) los faros se encienden solos, salvo que el jugador los haya apagado.
	if not headlights and not lights_off_by_hand and SkyEnvironment.day_phase_applied > 0.85 and phase in [Phase.PICKUP, Phase.ROAD]:
		headlights = true
		active_beam.visible = true
		_notice("Faros encendidos")
	truck.lights(headlights, brake > 0.10 and (career != null or driver.gear != "R"), driver.gear == "R", indicator, blink_timer < 0.40)
	var traveled := old_position.distance_to(driver.position)
	if career != null:
		_update_condition(dt, traveled, gas, brake, off_road)
		return
	fuel = maxf(0.0, fuel - traveled * region.distance_factor * (0.003 + driver.mass * 0.00000011))
	fatigue = minf(1.0, fatigue + traveled * region.distance_factor * 0.00018)

func _can_sleep() -> bool:
	return (not sleeping and phase in [Phase.PICKUP, Phase.ROAD] and not ui.map_panel.visible
		and truck.has_sleeper and fatigue > 0.0001
		and Vector2(driver.vx, driver.vy).length_squared() <= REST_STOP_SPEED * REST_STOP_SPEED
		and not Input.is_action_pressed("truck_accel"))

func _start_rest() -> void:
	if not _can_sleep():
		return
	sleeping = true
	rest_elapsed = 0.0
	rest_initial_fatigue = fatigue
	restore_roof_after_rest = roof_view
	restore_cab_after_rest = cab_view
	cab_view = false
	restore_yaw_after_rest = orbit_yaw
	roof_view = false
	orbit_yaw = 2.20
	driver.vx = 0.0
	driver.vy = 0.0
	driver.yaw_rate = 0.0
	driver.velocity = Vector3.ZERO
	truck.show_rest(true)
	_update_hud()

func _update_rest(dt: float) -> void:
	rest_elapsed += dt
	var duration := lerpf(REST_MIN_SECONDS, REST_MAX_SECONDS, rest_initial_fatigue)
	fatigue = rest_initial_fatigue * (1.0 - minf(rest_elapsed / duration, 1.0))
	sleeping = rest_elapsed < duration
	truck.show_rest(sleeping, rest_elapsed)
	if not sleeping:
		fatigue = 0.0
		roof_view = restore_roof_after_rest
		cab_view = restore_cab_after_rest
		orbit_yaw = restore_yaw_after_rest
		for action: String in KEYS:
			Input.action_release(action)
		if career != null:
			condition.cool()
			_store_checkpoint()
		_update_hud()
	else:
		ui.update_rest(1.0 - fatigue, true, false, true)

func _recover() -> void:
	if phase == Phase.RECOVERY:
		return
	var former_phase := phase
	var former_region := region
	phase = Phase.RECOVERY
	ui.show_loading("Salida de vía · regresando a un punto seguro")
	await get_tree().create_timer(1.05).timeout
	if phase != Phase.RECOVERY or region != former_region:
		return
	_reset_at(maxf(12.0, safe_offset - 12.0), 0.85)
	phase = former_phase
	ui.show_loading("")
	_update_hud()

func _switch_lights(which: int) -> void:
	if sleeping or phase not in [Phase.PICKUP, Phase.ROAD]:
		return
	if which == 0:
		headlights = not headlights
		active_beam.visible = headlights
		lights_off_by_hand = not headlights
	else:
		indicator = 0 if indicator == which else which
		blink_timer = 0.0
	_update_hud()

func _can_hitch() -> bool:
	if truck.trailer == null or absf(driver.vx) > HITCH_SPEED:
		return false
	var delta := absf(wrapf(truck.trailer.rotation.y - truck.rotation.y, -PI, PI))
	return delta <= HITCH_ANGLE and truck.coupler_distance() <= HITCH_RADIUS

func _in_base_yard(point: Vector3) -> bool:
	return is_instance_valid(base_yard) and base_yard.lot_contains(base_yard.to_local(point))

## The truck cannot pass through the yard fence: its nose and tail are pushed back inside.
func _constrain_to_yard() -> void:
	if not is_instance_valid(base_yard):
		return
	var forward := driver.forward()
	for reach: float in [3.3, -3.8]:
		var probe := driver.position + forward * reach
		var local := base_yard.to_local(probe)
		if not base_yard.lot_contains(local):
			continue
		var push := base_yard.to_global(base_yard.constrain(local)) - probe
		push.y = 0.0
		if push.length_squared() > 0.000001:
			driver.position += push
			driver.vx *= 0.9
			driver.vy *= 0.9
			driver.velocity = driver.velocity * 0.9

## Gentle steering help while reversing toward a parked trailer, so that the 5th wheel finds the pin on a phone.
func _hitch_assist(steer: float) -> float:
	hitch_assisting = false
	if phase != Phase.PICKUP or truck.trailer == null or truck.attached or driver.gear != "R":
		return steer
	var pin := truck.trailer.global_position
	var hitch := truck.hitch.global_position
	var distance := Vector2(pin.x - hitch.x, pin.z - hitch.z).length()
	if distance > HITCH_ASSIST_RANGE or distance < 0.35:
		return steer
	var axis := -truck.trailer.global_basis.z
	axis.y = 0.0
	axis = axis.normalized()
	var truck_forward := driver.forward()
	# Lateral error of the 5th wheel from the trailer's axis (positive: the axis is on the truck's right)
	# and the truck's yaw relative to that axis (positive: nose pointing right of it).
	var offset := Vector3(pin.x - hitch.x, 0.0, pin.z - hitch.z)
	var lateral := offset.slide(axis).dot(driver.right())
	var nose := -axis.cross(truck_forward).y
	var wanted_nose := -clampf(lateral * 0.14 * clampf(distance / 6.0, 0.35, 1.0), -0.5, 0.5)
	var wanted := clampf((nose - wanted_nose) * 1.7, -1.0, 1.0)
	hitch_assisting = true
	return clampf(lerpf(steer, wanted, 0.82 if absf(steer) < 0.15 else 0.35), -1.0, 1.0)

func _can_unhitch() -> bool:
	if not truck.attached or absf(driver.vx) > 0.50:
		return false
	var pull_off := region.lateral_offset(driver.position, road_s) >= 5.4
	return (phase == Phase.PICKUP or _service_here() != "" or
		(pull_off and not region.cliff_edge(road_s)))

func _switch_hitch() -> void:
	if sleeping or phase not in [Phase.PICKUP, Phase.ROAD] or ui.map_panel.visible or truck.trailer == null:
		return
	if truck.attached:
		if not _can_unhitch():
			return
		truck.release_trailer()
	else:
		if not _can_hitch():
			return
		truck.connect_trailer()
		if audio != null:
			audio.play_effect("hitch_clunk")
		driver.vx = 0.0
		driver.vy = 0.0
		trailer_heading = truck.rotation.y
		trailer_dyn.reset(trailer_heading)
		previous_hitch = truck.hitch.global_position
	_set_engine(cargo_loaded)
	_store_checkpoint()
	_update_hud()

func _service_here() -> String:
	if phase != Phase.ROAD or region.lateral_offset(driver.position, road_s) < 5.2:
		return ""
	for kind: String in region.services:
		if absf(road_s - float(region.services[kind])) < SERVICE_RADIUS:
			return kind
	return ""

## Ambiente sonoro: bioma, hora, cercanía a ciudad/río/gasolinera; se recalcula 4 veces por segundo.
## Lluvia y viento vienen de `weather` (clima ligero por bioma).
func _update_ambient(dt: float) -> void:
	if ambient == null or job == null or region == null or not is_instance_valid(region):
		return
	if phase not in [Phase.PICKUP, Phase.ROAD]:
		return
	ambient_timer -= dt
	if ambient_timer > 0.0:
		return
	ambient_timer = 0.25
	var biome := AmbientAudio.biome_id(region.biomes.kind_at(road_s))
	_update_weather(0.25, biome)
	var hour := 7.0 + SkyEnvironment.day_phase_applied * 11.0    # la jornada del juego va de la mañana al atardecer
	var edge := minf(road_s, region.end_stop - road_s)
	var near_city := 1.0 - smoothstep(40.0, 380.0, edge)
	var gap := INF
	var station_s := 0.0
	for kind: String in region.services:
		if kind.begins_with("gas") and absf(road_s - float(region.services[kind])) < gap:
			gap = absf(road_s - float(region.services[kind]))
			station_s = float(region.services[kind])
	var near_station := 1.0 - smoothstep(25.0, 220.0, gap) if gap < INF else 0.0
	var side_right := region.road_forward(road_s).cross(Vector3.UP) * 16.0
	ambient.update(biome, hour, weather.rain, weather.wind, near_city, -1.0, near_station,
		region.road_point(road_s) + side_right, region.road_point(station_s, 24.0) if gap < INF else Vector3.INF)

## Clima: lluvia y viento por bioma (ver world/weather.gd). Se avanza a 4 Hz; el cielo solo se toca si cambia.
func _update_weather(step: float, biome: String) -> void:
	if weather.tick(step, biome):
		SkyEnvironment.set_weather(weather.rain)
	if rain_fx != null:
		var wet := weather.rain > 0.08 and not performance_mode and phase in [Phase.PICKUP, Phase.ROAD]
		if wet != rain_fx.emitting:
			rain_fx.emitting = wet
		if wet:
			rain_fx.amount_ratio = clampf(weather.rain, 0.25, 1.0)

## Light follows the progress of the whole job (see BoliviaRoute.job_day_progress).
func _update_day(dt: float) -> void:
	if job == null or region == null or not is_instance_valid(region):
		return
	SkyEnvironment.day_phase_target = BoliviaRoute.job_day_progress(job.legs, leg, road_s, region.route_length)
	SkyEnvironment.tick_day_phase(dt)

func _has_next_leg() -> bool:
	return leg + 1 < job.legs.size()

func _pending_road_control() -> bool:
	return career != null and phase == Phase.ROAD and not road_control_passed and region.road_control > -INF

func _target_offset() -> float:
	if phase == Phase.PICKUP:
		return region.pickup_offset
	return region.road_control if _pending_road_control() else region.end_stop

func _can_interact() -> bool:
	if sleeping or phase not in [Phase.PICKUP, Phase.ROAD] or ui.map_panel.visible or absf(driver.vx) > STOP_SPEED:
		return false
	if _service_here() != "":
		return true
	if phase == Phase.PICKUP and truck.trailer != null and not truck.attached:
		return _can_hitch()
	var target_lane := 4.4 if career != null and phase == Phase.PICKUP and region.pickup_lateral > 4.0 else -0.35
	return (absf(_target_offset() - road_s) <= STOP_RADIUS
		and region.lateral_offset(driver.position, road_s) >= target_lane
		and (truck.trailer == null or truck.attached))

func _interact() -> void:
	if not _can_interact():
		return
	var service := _service_here()
	if career != null and not service.is_empty():
		_pay_service(service.get_slice(":", 0))
		return
	if service == "gas":
		fuel = tank
		_update_hud()
		return
	if service == "hotel":
		fatigue = 0.0
		_update_hud()
		return
	if phase == Phase.PICKUP:
		if truck.trailer != null and not truck.attached:
			_switch_hitch()
			return
		cargo_loaded = true
		truck.cargo_visible(true)
		phase = Phase.ROAD
		_set_engine(true)
		_store_checkpoint()
		_update_hud()
	elif _pending_road_control():
		road_control_passed = true
		_store_checkpoint()
		_notice("Control autorizado · continúa tu ruta")
		_update_hud()
	elif _has_next_leg():
		_cross_toll()
	else:
		_finish_delivery()

func _cross_toll() -> void:
	phase = Phase.TOLL
	_charge_fine()
	if ambient != null:
		ambient.play_toll()
	leg += 1
	var name_next: String
	if career == null:
		name_next = BoliviaRoute.ROADS[job.legs[leg]].department
	else:
		name_next = career.name_of(String(job.legs[leg].a))
		_store_checkpoint(true)
	ui.show_loading("Entrando a " + name_next)
	_remove_region()
	await get_tree().process_frame
	await get_tree().process_frame
	_load_region()
	phase = Phase.ROAD
	_store_checkpoint()
	ui.show_loading("")
	_update_hud()

func _finish_delivery() -> void:
	phase = Phase.RESULT
	var payment: int = roundi(float(job.pay) * (1.0 - clampf(cargo_damage, 0.0, 1.0)))
	var lost: int = int(job.pay) - payment
	bolivianos += payment
	_charge_fine()
	if career == null or not bool(job.empty):
		deliveries += 1
	var xp_gain := 0
	if career != null:
		if not bool(job.empty):
			career.record_delivery(cargo_damage, crashes_this_job)
			xp_gain = career.award_xp(job, cargo_damage <= 0.02 and crashes_this_job == 0)
		career.data.location = job.target
		career.data.active = {}
		career.data.fuel = fuel
		career.data.fatigue = fatigue
		_save_condition()
		if career.at_home():
			career.data.truck = -1
	var saved := _save_career()
	if career != null:
		var empty := bool(job.empty)
		var title := "Entrega completada"
		if empty:
			title = "Llegaste a tu base" if career.at_home() else "Regreso completado"
		elif career.at_home():
			title = "Carga entregada en tu base"
		if not saved:
			title += " · guardado pendiente"
		last_result = {"title": title, "route": "%s  →  %s" % [job.origin, job.destination],
			"cargo": "%s  ·  %.0f km%s" % [job.cargo, float(job.km),
				("  ·  carga dañada %d%% (−Bs %d)" % [roundi(cargo_damage * 100.0), lost]) if cargo_damage > 0.005 else ""], "pay": payment, "balance": bolivianos,
			"done": deliveries, "at_home": career.at_home(), "xp_gain": xp_gain,
			"level": career.level(), "reputation": career.reputation()}
		ui.show_result(last_result)
		return
	var message := "Entrega completada    + Bs %d" % payment
	if not saved:
		message = "Entrega completada · guardado pendiente"
	ui.show_loading(message)
	await get_tree().create_timer(1.65).timeout
	_show_garage()

## After a delivery: take another load from here, or drive home (or walk into the house when already there).
func _on_result_choice(choice: String) -> void:
	if phase != Phase.RESULT or career == null:
		return
	_show_garage()
	if choice == "more" or career.at_home():
		_change_menu("jobs" if choice == "more" else "main")
		return
	_change_menu("jobs")
	for i in offered.size():
		if bool(offered[i].empty):
			_choose_job(i)
			_dispatch_haul()
			return

func _garage_requested() -> void:
	if not sleeping and phase in [Phase.PICKUP, Phase.ROAD]:
		if career == null:
			_show_garage()
		else:
			ui.toggle_map()

func _update_hud() -> void:
	var task: String
	var action_text: String
	if phase == Phase.PICKUP:
		task = "Recogida  ·  " + String(job.origin)
		action_text = "Cargar"
		if truck.trailer != null and not truck.attached:
			task = _hitch_task()
			action_text = "Enganchar"
		elif career != null and handbrake and region.base_departure and road_s < region.YARD_END:
			task = "Suelta el freno de mano para salir del patio"
		elif career != null and _in_base_yard(driver.position) and truck.attached:
			task = "Remolque enganchado  ·  sal por el portón hacia " + String(job.origin)
		elif career != null and region.pickup_lateral > 4.0 and absf(road_s - region.pickup_offset) < 28.0:
			task += " · Bahía derecha"
	elif _pending_road_control():
		task = region.road_control_title
		action_text = "Confirmar control"
	elif _has_next_leg():
		var crossing := career != null and region.department != region.target_department
		task = ("Peaje · " + region.target_department if crossing else "Siguiente tramo · " + region.next_department) if career != null else "Peaje hacia " + region.next_department
		action_text = "Cruzar peaje" if crossing or career == null else "Continuar ruta"
	else:
		task = "Entrega  ·  " + String(job.destination)
		action_text = "Entregar"
		if career != null and bool(job.empty):
			task = "Regreso · " + String(job.destination)
			action_text = "Llegar a casa"
	var dist := absf(_target_offset() - road_s)
	if phase == Phase.PICKUP and truck.trailer != null and not truck.attached:
		dist = truck.coupler_distance()
	var service := _service_here()
	if service != "":
		match service.get_slice(":", 0):
			"gas":
				task = "Gasolinera"
				action_text = "Repostar"
			"hotel":
				task = "Hotel de carretera"
				action_text = "Descansar"
			"taller":
				task = "Taller de carretera"
				action_text = "Reparar" if condition.damaged() else "Cambiar llantas"
		if region.service_levels.has(service):
			task += " · Nivel %d" % int(region.service_levels[service])
		dist = absf(road_s - float(region.services[service]))
	elif region.cliff_edge(road_s) and phase == Phase.ROAD:
		task = "Paso estrecho  ·  " + task
	ui.update_drive(region.department, leg + 1, job.legs.size(), driver.vx, _gear_label(), task,
		dist, action_text, _can_interact(), _view_name(), float(vehicles[selected_vehicle].top_kmh))
	_update_minimap()
	_update_route_hud()
	ui.update_truck(fuel, tank, headlights, indicator, truck.trailer != null, truck.attached,
		not sleeping and (_can_unhitch() if truck.attached else _can_hitch()))
	ui.update_rest(1.0 - fatigue, truck.has_sleeper, _can_sleep(), sleeping)
	if career != null:
		ui.drive_status(condition.engine, condition.brakes, condition.rubber, condition.punctured(), handbrake, cruise_speed, driver.gear)
		ui.set_damage(_damage_text())

## Resumen de daños para el HUD (vacío si no hay): internos del camión y de la carga.
func _damage_text() -> String:
	var parts: Array[String] = []
	if condition.engine_damage > 0.02:
		parts.append("Motor %d%%" % roundi(condition.engine_damage * 100.0))
	if condition.brake_damage > 0.02:
		parts.append("Frenos %d%%" % roundi(condition.brake_damage * 100.0))
	if condition.steering_damage > 0.02:
		parts.append("Dirección %d%%" % roundi(condition.steering_damage * 100.0))
	var text := "Daños: " + " · ".join(parts) if not parts.is_empty() else ""
	if cargo_damage > 0.005 and phase in [Phase.ROAD, Phase.PICKUP]:
		text += ("\n" if text != "" else "") + "Carga dañada %d%%" % roundi(cargo_damage * 100.0)
	return text

## Límite, progreso a la siguiente parada y avisos de estación y peaje (una vez por tramo).
func _update_route_hud() -> void:
	_update_guide()
	if phase != Phase.ROAD or region == null:
		ui.set_route_info(0.0, 0.0, "", 0.0)
		return
	var to_end: float = region.end_stop - road_s
	# La ruta no publica límites: 40 km/h en poblados y 80 km/h en carretera abierta.
	var limit := 40.0 if region._in_town(road_s) else 80.0
	var progress := clampf(road_s / maxf(region.route_length, 1.0), 0.0, 1.0)
	var next_kind := ""
	var next_ahead := INF
	for service in region.services:
		var name := String(service)
		var kind := "pump" if name.begins_with("gas") else ("hotel" if name.begins_with("hotel") else "")
		var ahead := float(region.services[service]) - road_s
		if not kind.is_empty() and ahead > 0.0 and ahead < next_ahead:
			next_ahead = ahead
			next_kind = kind
	if region.road_control > -INF and region.road_control - road_s > 0.0 and region.road_control - road_s < next_ahead:
		next_ahead = region.road_control - road_s
		next_kind = "toll"
	if region.terminal_control_title.begins_with("PEAJE") and to_end > 0.0 and to_end < next_ahead:
		next_ahead = to_end
		next_kind = "toll"
	ui.set_route_info(limit, progress, region.target_department, maxf(0.0, to_end) * region.km_per_meter,
		next_kind, next_ahead * region.km_per_meter if next_ahead < INF else 0.0)
	var marks_key := region.get_instance_id() * 1000 + leg
	if marks_key != route_marks_key and region.route_length > 0.0:
		route_marks_key = marks_key
		var marks: Array = []
		for service in region.services:
			var name := String(service)
			var kind := "pump" if name.begins_with("gas") else ("hotel" if name.begins_with("hotel") else "")
			if not kind.is_empty():
				marks.append({"f": clampf(float(region.services[service]) / region.route_length, 0.0, 1.0), "kind": kind})
		if region.road_control > -INF:
			marks.append({"f": clampf(region.road_control / region.route_length, 0.0, 1.0), "kind": "toll"})
		if region.terminal_control_title.begins_with("PEAJE"):
			marks.append({"f": clampf(region.end_stop / region.route_length, 0.0, 1.0), "kind": "toll"})
		ui.route_bar.set_marks(marks)
	var stamp := region.get_instance_id() * 1000 + leg
	if stamp != alert_stamp:
		alert_stamp = stamp
		alerted.clear()
	for key in region.services:
		if not String(key).begins_with("gas"):
			continue
		var ahead := float(region.services[key]) - road_s
		if ahead <= 0.0 or ahead >= 400.0 or alerted.has(key):
			continue
		alerted[key] = true
		ui.set_alert("Estación a %s" % _real_distance(ahead), "pump")
	if region.terminal_control_title.begins_with("PEAJE") and to_end > 0.0 and to_end < 300.0 and not alerted.has("toll"):
		alerted["toll"] = true
		ui.set_alert("Peaje a %s" % _real_distance(to_end), "toll")

## Distancia real de un tramo de ruta: los avisos saltan con la vista (metros de ruta), pero hablan en km reales.
func _real_distance(route_m: float) -> String:
	var real_m := route_m * region.km_per_meter * 1000.0
	if real_m < 1000.0:
		return "%d m" % (roundi(real_m / 50.0) * 50)
	return ("%.1f km" % (real_m / 1000.0)).replace(".", ",")

## Flecha hacia el remolque cuando falta enganchar (en la vista, desde el centro de pantalla).
func _update_guide() -> void:
	if phase == Phase.PICKUP and truck.trailer != null and not truck.attached and camera != null:
		var at: Vector3 = truck.trailer.global_position
		if not camera.is_position_behind(at):
			var center := get_viewport().get_visible_rect().size * 0.5
			ui.set_guide(camera.unproject_position(at) - center, truck.coupler_distance())
			return
	ui.set_guide(Vector2.ZERO, 0.0)

func _hitch_task() -> String:
	if not is_instance_valid(base_yard):
		return "Bahía de recogida  ·  alinea la quinta rueda en reversa"
	if handbrake:
		return "Suelta el freno de mano y ve por tu remolque"
	var gap := truck.coupler_distance()
	if _can_hitch():
		return "Alineado  ·  pulsa Enganchar"
	if gap > HITCH_ASSIST_RANGE:
		return "Acércate al remolque marcado  ·  %d m" % roundi(gap)
	if driver.gear != "R":
		return "Cambia a Retroceso y acércate al pivote  ·  %.1f m" % gap
	return "Retrocede hacia el pivote  ·  %.1f m" % gap

func _update_minimap() -> void:
	var forward := region.road_forward(road_s)
	var right := forward.cross(Vector3.UP)
	var origin := truck.global_position
	var points := PackedVector2Array()
	for step in range(-40, 331, 15):
		var sample := region.road_point(clampf(road_s + step, 0.0, region.route_length)) - origin
		points.append(Vector2(sample.dot(right), -sample.dot(forward)))
	var target := region.road_point(_target_offset(), region.pickup_lateral if phase == Phase.PICKUP else 0.0)
	if phase == Phase.PICKUP and truck.trailer != null and not truck.attached:
		target = truck.trailer.global_position
	var goal := target - origin
	var heading := Vector3.FORWARD.rotated(Vector3.UP, truck.rotation.y)
	ui.minimap.update_route(points, Vector2(goal.dot(right), -goal.dot(forward)),
		Vector2(heading.dot(right), -heading.dot(forward)).normalized())
	_update_minimap_pois(origin, right, forward)

## Puntos de interés del tramo: la lista cambia solo con la página (encargo, tramo, fase).
func _update_minimap_pois(origin: Vector3, right: Vector3, forward: Vector3) -> void:
	var key := (region.get_instance_id() * 1000 + leg) * 10 + phase
	if key != poi_key:
		poi_key = key
		poi_defs.clear()
		if phase == Phase.ROAD:
			for service in region.services:
				var name := String(service)
				var kind := ""
				if name.begins_with("gas"):
					kind = "gas"
				elif name.begins_with("hotel"):
					kind = "hotel"
				elif name.begins_with("taller"):
					kind = "taller"
				if not kind.is_empty():
					poi_defs.append({"kind": kind, "name": "", "s": float(region.services[service])})
			if region.road_control > -INF:
				poi_defs.append({"kind": "control", "name": "", "s": region.road_control})
			if region.terminal_control_title.begins_with("PEAJE"):
				poi_defs.append({"kind": "toll", "name": "", "s": region.end_stop})
			var lookout := region.lookout_offset()
			if lookout > 0.0:
				poi_defs.append({"kind": "lookout", "name": "", "s": lookout})
			poi_defs.append({"kind": "town", "name": str(job.get("destination", "")), "s": _target_offset()})
		ui.minimap.update_pois(poi_defs)
	for i in poi_defs.size():
		var s: float = clampf(float(poi_defs[i].s), 0.0, region.route_length)
		var sample := region.road_point(s) - origin
		ui.minimap.set_poi_frame(i, Vector2(sample.dot(right), -sample.dot(forward)), (float(poi_defs[i].s) - road_s) * region.km_per_meter)

func _switch_camera() -> void:
	if is_instance_valid(boarding_driver):
		return
	if phase == Phase.GARAGE:
		orbit_yaw += PI / 2.0
	elif not sleeping and phase in [Phase.PICKUP, Phase.ROAD]:
		# Exterior -> Cabina -> Techo -> Exterior.
		if cab_view:
			cab_view = false
			roof_view = true
		elif roof_view:
			roof_view = false
		else:
			cab_view = true
		cab_yaw = 0.0
		cab_pitch = CAB_PITCH_HOME
		cab_idle = 0.0
		roof_yaw = 0.0
		roof_pitch = ROOF_FORWARD_PITCH
		displayed_roof = Vector2(roof_yaw, roof_pitch)
		_update_hud()

func _look(relative: Vector2) -> void:
	orbit_idle = 0.0
	cab_idle = 0.0
	if cab_view:
		cab_yaw = clampf(cab_yaw - relative.x * 0.0052, -CAB_YAW_MAX, CAB_YAW_MAX)
		cab_pitch = clampf(cab_pitch - relative.y * 0.0030, CAB_PITCH_MIN, CAB_PITCH_MAX)
	elif roof_view:
		roof_yaw = clampf(roof_yaw - relative.x * 0.0057, -1.34, 1.34)
		roof_pitch = clampf(roof_pitch - relative.y * 0.0025, -0.65, -0.22)
	else:
		orbit_yaw = wrapf(orbit_yaw - relative.x * 0.0062, -PI, PI)
		orbit_pitch = clampf(orbit_pitch + relative.y * 0.004, 0.08, 1.21)

func _zoom(distance_delta: float) -> void:
	orbit_idle = 0.0
	if not roof_view and not cab_view:
		var max_distance := 34.0
		if is_instance_valid(truck):
			max_distance += truck.trailers_after_first.size() * 6.0
		orbit_distance = clampf(orbit_distance + distance_delta, 11.0 if _articulated() else 6.7, max_distance)

func _update_camera(dt := 1.0 / 60.0) -> void:
	_apply_view_state()
	var smooth := 1.0 - exp(-10.0 * dt)
	var rolling := phase in [Phase.PICKUP, Phase.ROAD] and not sleeping and not is_instance_valid(boarding_driver)
	var speed := absf(driver.vx) if rolling else 0.0
	orbit_idle += dt
	if rolling and not roof_view and not cab_view and orbit_idle > ORBIT_RECENTER_DELAY and speed > 3.0:
		# Tras soltar el dedo la cámara vuelve sola detrás del camión.
		var recenter := 1.0 - exp(-1.5 * dt)
		orbit_yaw = lerp_angle(orbit_yaw, ORBIT_HOME_YAW, recenter)
		orbit_pitch = lerpf(orbit_pitch, ORBIT_HOME_PITCH, recenter)
	var maneuver := (rolling and phase == Phase.PICKUP and truck.trailer != null and not truck.attached
		and truck.coupler_distance() < 30.0 and orbit_idle > 1.2 and speed < 9.0 and not roof_view and not cab_view)
	maneuver_blend = move_toward(maneuver_blend, 1.0 if maneuver else 0.0, dt * 1.7)
	var maneuver_ease := smoothstep(0.0, 1.0, maneuver_blend)
	# Al ganar velocidad la cámara baja un poco y se aleja un poco más (sigue dentro de 5,5-6,5 m de altura).
	var speed_k := clampf(speed / 25.0, 0.0, 1.0)
	# Por encima de 60 km/h la cámara se aleja un poco más, suave (hasta +2,5 m).
	var fast_k := smoothstep(16.7, 25.0, speed)
	var orbit := Vector3(lerp_angle(orbit_yaw, MANEUVER_YAW, maneuver_ease),
		lerpf(orbit_pitch - 0.06 * speed_k, MANEUVER_PITCH, maneuver_ease),
		lerpf(orbit_distance + speed_k * 1.2 + fast_k * 2.5, minf(orbit_distance, MANEUVER_DISTANCE), maneuver_ease))
	if not is_instance_valid(camera_truck) or camera_truck != truck:
		camera_truck = truck
		displayed_orbit = orbit
		displayed_roof = Vector2(roof_yaw, roof_pitch)
		camera_heading = truck.rotation.y
		camera_center_ready = false
	else:
		displayed_orbit = Vector3(lerp_angle(displayed_orbit.x, orbit.x, smooth),
			lerpf(displayed_orbit.y, orbit.y, smooth), lerpf(displayed_orbit.z, orbit.z, smooth))
		displayed_roof = displayed_roof.lerp(Vector2(roof_yaw, roof_pitch), smooth)
		# El rumbo de la cámara sigue al camión con retraso amortiguado (más suelto a velocidad).
		var heading_rate := lerpf(10.0, 3.6, clampf(speed / 7.0, 0.0, 1.0))
		if absf(angle_difference(camera_heading, truck.rotation.y)) > 1.0:
			camera_heading = truck.rotation.y
		else:
			camera_heading = lerp_angle(camera_heading, truck.rotation.y, 1.0 - exp(-heading_rate * dt))
	# FOV +6° con la velocidad: la sensación de avance crece sin estrechar la vista.
	var fov_goal := CAMERA_FOV_BASE + speed_k * 6.0 + smoothstep(16.7, 25.0, speed) * 2.0
	if is_instance_valid(boarding_driver):
		fov_goal = 60.0
	elif cab_view:
		fov_goal = CAB_FOV + clampf(speed / 25.0, 0.0, 1.0) * 3.0
	elif roof_view:
		fov_goal = 72.0 + clampf(speed / 25.0, 0.0, 1.0) * 6.0
	camera_fov = lerpf(camera_fov, fov_goal, 1.0 - exp(-3.0 * dt))
	camera.fov = camera_fov
	if is_instance_valid(boarding_driver):
		boarding_view_point = truck.to_global(Vector3(-8.4, 3.58, -4.3))
		var focus := boarding_driver.global_position + Vector3.UP * 1.03
		boarding_view_focus = focus if is_zero_approx(boarding_view_weight) else boarding_view_focus.lerp(focus, smooth)
		boarding_view_weight = 1.0
		camera.global_position = _camera_clearance(boarding_view_point)
		camera.look_at(boarding_view_focus)
		return
	boarding_view_weight = move_toward(boarding_view_weight, 0.0, dt * 3.2)
	shake_time += dt
	# Vibración leve con la velocidad (motor y firme); nula parado.
	var shake := Vector3(sin(shake_time * 41.0), sin(shake_time * 29.0 + 1.3), sin(shake_time * 33.0 + 2.1)) * 0.012 * speed_k
	# Sacudida de un choque: decae en ~0,8 s.
	crash_shake = maxf(0.0, crash_shake - dt * 1.3)
	var jolt := Vector3(sin(shake_time * 67.0), sin(shake_time * 53.0 + 0.7), sin(shake_time * 59.0 + 1.9)) * 0.22 * crash_shake * crash_shake
	shake += jolt
	if cab_view:
		_update_cab_camera(dt, rolling)
		camera.global_position += jolt * 0.5
		return
	if roof_view:
		var mount := truck.roof_mount_point() if truck.cab_pivot != null else truck.roof.to_global(ROOF_MOUNT_OFFSET)
		camera.global_position = mount + shake
		var direction := Vector3(0, sin(displayed_roof.y), -cos(displayed_roof.y))
		direction = direction.rotated(Vector3.UP, truck.rotation.y + displayed_roof.x)
		camera.look_at(camera.global_position + direction)
		return
	var center := truck.global_position + Vector3.UP * (1.7 if _articulated() else 1.35)
	var yaw := camera_heading + displayed_orbit.x
	var pitch := displayed_orbit.y
	var distance := displayed_orbit.z
	if sleeping:
		center = truck.body.to_global(Vector3(0, 2.65, truck.roof.position.z * 0.68))
		distance = minf(distance, 13.5)
	elif truck.attached and truck.trailer.visible:
		var convoy_center := (truck.trailer_rear - 2.2) * 0.5 + (truck.trailer_rear + 1.96) * 0.48 * truck.trailers_after_first.size()
		center += Vector3(0, 0, convoy_center).rotated(Vector3.UP, truck.rotation.y)
	elif phase == Phase.PICKUP and truck.trailer != null and truck.coupler_distance() < 25.0:
		center += Vector3(0, 0, 2.3).rotated(Vector3.UP, truck.rotation.y)
	if maneuver_ease > 0.0 and truck.trailer != null and not truck.attached:
		var between := (truck.hitch.global_position + truck.trailer.global_position) * 0.5 + Vector3.UP * 1.1
		center = center.lerp(between, maneuver_ease)
	# Follow small suspension and convoy-center changes gently, but snap after a
	# reset or regional transition so the camera cannot lag across the map.
	if not camera_center_ready or displayed_camera_center.distance_to(center) > 18.0:
		displayed_camera_center = center
		camera_center_ready = true
	else:
		displayed_camera_center = displayed_camera_center.lerp(center, 1.0 - exp(-9.0 * dt))
	center = displayed_camera_center
	var ground_distance := cos(pitch) * distance
	var offset := Vector3(sin(yaw) * ground_distance, sin(pitch) * distance, cos(yaw) * ground_distance)
	# Al rodar la cámara mira un punto por delante del camión (carretera visible) y se eleva un poco.
	var lift := Vector3.UP * CAMERA_LIFT * (1.0 - maneuver_ease) * (1.0 if rolling else 0.0)
	var ahead_w := clampf(speed / 8.0, 0.0, 1.0) * (1.0 - maneuver_ease)
	var forward := Vector3(-sin(truck.rotation.y), 0.0, -cos(truck.rotation.y))
	var look := lerpf(CAMERA_LOOK_AHEAD, CAMERA_LOOK_AHEAD_FAST, speed_k)
	var aim := (center + forward * look).lerp(center, 1.0 - ahead_w) - Vector3.UP * CAMERA_AIM_DROP * (1.0 - maneuver_ease)
	if maneuver_ease > 0.2 and is_instance_valid(region) and region.streamed:
		offset = _clear_view(center, offset, dt)
	else:
		clear_ready = false
	# Balanceo y cabeceo de la suspensión de la carrocería, muy leves y solo con velocidad (≤ 2 cm, ≤ 0,3°).
	var body_ride: Object = truck.body_ride
	var sway := Vector3(float(body_ride.roll) * 0.4, float(body_ride.pitch) * -0.2, 0.0) * speed_k
	camera.global_position = _camera_clearance((center + offset).lerp(boarding_view_point, boarding_view_weight)) + shake + lift + sway
	camera.look_at(aim.lerp(boarding_view_focus, boarding_view_weight))
	if phase == Phase.GARAGE:
		camera.global_position -= camera.global_basis.x * distance * 0.32

## Sincroniza el camión y la cámara con la vista elegida (el interior solo existe a la vista en Cabina).
func _apply_view_state() -> void:
	var inside := cab_view and is_instance_valid(truck) and not is_instance_valid(boarding_driver)
	camera.near = CAB_NEAR if inside else 0.28
	if is_instance_valid(truck):
		truck.set_cab_view(inside)

func _view_name() -> String:
	return "Cabina" if cab_view else ("Techo" if roof_view else "Exterior")

## Cámara en los ojos del conductor: mirada libre (arrastre), vuelve suave al centro al girar y leve balanceo de cabeza.
func _update_cab_camera(dt: float, rolling: bool) -> void:
	cab_idle += dt
	var speed := absf(driver.vx) if rolling else 0.0
	if rolling and cab_idle > 1.6 and speed > 2.0:
		var recenter := 1.0 - exp(-1.2 * dt)
		cab_yaw = lerpf(cab_yaw, clampf(-driver.wheel_angle * 1.6, -0.35, 0.35), recenter)
		cab_pitch = lerpf(cab_pitch, CAB_PITCH_HOME, recenter)
	displayed_cab = displayed_cab.lerp(Vector2(cab_yaw, cab_pitch), 1.0 - exp(-12.0 * dt))
	var accel := Vector2(driver.ax_body, driver.ay_body) if rolling else Vector2.ZERO
	var head_goal := Vector3(clampf(accel.y * 0.0035, -0.03, 0.03), clampf(-absf(accel.x) * 0.0015, -0.015, 0.0), clampf(accel.x * 0.0030, -0.04, 0.04))
	cab_head = cab_head.lerp(head_goal, 1.0 - exp(-4.0 * dt))
	shake_time += dt
	var vibe := Vector3(sin(shake_time * 41.0), sin(shake_time * 29.0 + 1.3), 0.0) * 0.0025 * clampf(speed / 25.0, 0.0, 1.0)
	var eye := truck.eye_transform()
	var look := Basis.from_euler(Vector3(displayed_cab.y, displayed_cab.x, 0.0), EULER_ORDER_YXZ)
	camera.global_transform = Transform3D(eye.basis * look, eye.origin + eye.basis * (cab_head + vibe))
	var fuel_k := clampf(fuel / maxf(tank, 1.0), 0.0, 1.0)
	truck.update_cab(dt, {
		"speed_kmh": absf(driver.vx) * 3.6, "rpm": driver.rpm, "fuel_k": fuel_k, "brake": 1.0 if handbrake else 0.0,
		"steer": driver.wheel_angle, "indicator": indicator, "blink": blink_timer < 0.40,
		"high_beam": headlights, "handbrake": handbrake, "engine": condition.engine if career != null else 100.0,
		"accel_long": accel.x, "accel_lat": accel.y})

## Cámara de enganche: si un poste corta la visual, gira la cámara ±15° hacia el lado libre o la acerca.
## La elección se suaviza: la cámara se desliza hacia el candidato, sin saltos de 2-3 m cuando un poste entra o sale.
var clear_offset := Vector3.ZERO
var clear_ready := false

func _clear_view(center: Vector3, offset: Vector3, dt: float) -> Vector3:
	var target := offset * 0.7
	for turn in [0.0, 0.26, -0.26]:
		var candidate := offset.rotated(Vector3.UP, turn)
		if not region.view_blocked(center, center + candidate):
			target = candidate
			break
	if not clear_ready:
		clear_offset = target
		clear_ready = true
	else:
		clear_offset = clear_offset.lerp(target, 1.0 - exp(-dt * 6.0))
	return clear_offset

func _camera_clearance(point: Vector3) -> Vector3:
	if is_instance_valid(region) and region.streamed:
		var at := region.progress(point)
		var lateral := region.lateral_offset(point, at)
		point.y = maxf(point.y, region.scenery_height(at, lateral) + 1.35)
	return point

func _make_contact_shadow(size: Vector2) -> MeshInstance3D:
	if shade_material == null:
		shade_material = ShaderMaterial.new()
		shade_material.shader = preload("res://games/french-truck/world/contact_shadow.gdshader")
	var plane := PlaneMesh.new()
	plane.size = size
	var patch := MeshInstance3D.new()
	patch.mesh = plane
	patch.material_override = shade_material
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return patch

func _update_contact_shadows() -> void:
	_place_shadow(tractor_shadow, truck.global_position, truck.rotation.y)
	if trailer_shadow != null:
		var center := truck.trailer.to_global(Vector3(0, 0, 4.85))
		_place_shadow(trailer_shadow, center, truck.trailer.rotation.y)

func _place_shadow(patch: MeshInstance3D, at: Vector3, yaw: float) -> void:
	patch.rotation = Vector3(0, yaw, 0)
	if is_instance_valid(region):
		var offset := region.progress(at)
		var side_height := region.drive_surface_height(offset, region.lateral_offset(at, offset))
		at.y = side_height + 0.022 if side_height < INF else region.elevation(offset) + 0.098
		var normal := region.surface_normal(offset)
		var forward := Vector3.FORWARD.rotated(Vector3.UP, yaw).slide(normal).normalized()
		patch.basis = Basis.looking_at(forward, normal)
	else:
		at.y = 0.035
	patch.global_position = at

func _make_garage() -> void:
	if career != null:
		var yard := RuralYard.new()
		add_child(yard)
		yard.build(career.name_of(career.data.location), int(career.data.slots), career.data.owned,
			int(career.data.house), career.at_home(), false, int(career.data.house_style), int(career.data.modular_style))
		garage_set = yard
		return
	garage_set = Node3D.new()
	garage_set.name = "PatioDeTarija"
	add_child(garage_set)
	_garage_block(Vector3(0, -0.17, 0), Vector3(62, 0.31, 52), Color("8d8c78"))
	_garage_block(Vector3(0, -0.10, 0), Vector3(7.5, 0.19, 20.7), Color("687470"))
	for side in [-1.0, 1.0]:
		_garage_block(Vector3(side * 3.7, 0.011, 0), Vector3(0.11, 0.02, 20.7), Color("f1c577"))
		_garage_block(Vector3(side * 14.0, 1.6, 15.0), Vector3(13.0, 3.2, 8.0), Color("b29a78"))
		_garage_block(Vector3(side * 14.0, 3.3, 15.0), Vector3(13.5, 0.28, 8.65), Color("885a48"))
		_garage_block(Vector3(side * 15.0, 1.3, 10.94), Vector3(3.0, 2.7, 0.1), Color("454e50"))

func _garage_block(point: Vector3, size: Vector3, color: Color) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.91
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = point
	garage_set.add_child(instance)

func _add_environment() -> void:
	var atmosphere := SkyEnvironment.build(self)
	sunlight = atmosphere.sun
	sky_environment = atmosphere.environment

## Calidad: "minima" < "fluida" < "detallada". Los guardados antiguos solo tienen `performance`
## (true = Fluida, false = Detallada), así que se leen igual que antes.
const QUALITY_LEVELS := ["minima", "fluida", "detallada"]
var minimal_mode := false

func _quality_level() -> int:
	var saved := String(career.data.get("quality", ""))
	if saved in QUALITY_LEVELS:
		return QUALITY_LEVELS.find(saved)
	return 1 if bool(career.data.get("performance", OS.has_feature("mobile"))) else 2

func _apply_performance() -> void:
	var level := _quality_level()
	performance_mode = level < 2
	minimal_mode = level == 0
	# Sombras: opción propia (por defecto no en móvil, que es lo que más consume); Mínima no las usa.
	shadows_enabled = bool(career.data.get("shadows", not OS.has_feature("mobile")))
	SkyEnvironment.apply_quality(sunlight, sky_environment, performance_mode,
		shadows_enabled and not minimal_mode, minimal_mode)
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED if performance_mode else Viewport.MSAA_2X
	get_viewport().scaling_3d_scale = [0.6, 0.78, 1.0][level]
	if camera != null:
		camera.far = 420.0 if minimal_mode else 830.0
	ui.performance_button.text = "Calidad gráfica · " + ["Mínima", "Fluida", "Detallada"][level]

func _set_quality(level: int) -> void:
	career.data.quality = QUALITY_LEVELS[level]
	career.data.performance = level < 2
	_apply_performance()
	_save_career()

## Botón del menú de pausa: recorre Mínima → Fluida → Detallada (también con guardados antiguos).
func _toggle_performance() -> void:
	_set_quality((_quality_level() + 1) % 3)

func _toggle_shadows() -> void:
	career.data.shadows = not shadows_enabled
	_apply_performance()
	_save_career()

func _load_career() -> void:
	if not FileAccess.file_exists(save_path):
		return
	var content: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	if content is Dictionary and int(content.get("schema_version", 0)) == 1:
		bolivianos = maxi(0, int(content.get("bolivianos", 0)))
		deliveries = maxi(0, int(content.get("deliveries", 0)))
		if career != null:
			career.restore(content.get("haul", {}))
			career.migrate_progress(deliveries)
			if String(career.data.home).is_empty() and int(career.data.get("startup_version", 0)) == 0:
				bolivianos = maxi(bolivianos, HaulCareer.START_BALANCE)
		var cabins: Variant = content.get("cabins", {})
		cabin_preferences = cabins if cabins is Dictionary else {}
		for i in vehicles.size():
			if vehicles[i].id == content.get("vehicle", ""):
				selected_vehicle = i
				break

func _save_career() -> bool:
	var temporary := save_path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return false
	var save := {"schema_version": 1, "bolivianos": bolivianos,
		"deliveries": deliveries, "vehicle": vehicles[selected_vehicle].id, "cabins": cabin_preferences}
	if career != null:
		save.haul = career.data
	file.store_string(JSON.stringify(save))
	file.flush()
	var result := file.get_error()
	file.close()
	if result != OK:
		return false
	return DirAccess.rename_absolute(temporary, save_path) == OK

func _choose_home(index: int, style: int) -> void:
	if index < 0 or index >= career.graph.houses.size():
		return
	if not career.choose_home(String(career.graph.houses[index]), style):
		return
	ui.home_panel.hide()
	_save_career()
	ui.map_view.home = career.data.home
	_clear_yard()
	_show_garage()
	_change_menu("jobs")

func _preview_house(style: int) -> void:
	_clear_yard()
	var yard := RuralYard.new()
	add_child(yard)
	yard.build("", 2, {}, 0, true, false, style)
	garage_set = yard
	camera.position = Vector3(21.0, 4.6, -9.0)
	camera.look_at(Vector3(13.0, 1.9, 4.9))
	camera.position -= camera.global_basis.x * 4.6

func _view_base() -> void:
	if phase != Phase.GARAGE or not career.at_home() or int(career.data.modular_style) < 0:
		return
	if not is_instance_valid(startup):
		startup = StartupUI.new()
		add_child(startup)
		startup.begin(self)
	startup._continue_base()

func _change_menu(page: String) -> void:
	if career == null or phase != Phase.GARAGE or String(career.data.home).is_empty():
		return
	var previous := menu_page
	menu_page = page
	base_view = {"jobs": "booth", "rent": "bays"}.get(page, "house")
	if page != "rent" or previous != "rent":
		_select_rented_equipment()
	_refresh_offers()
	if not is_instance_valid(truck):
		var yard := garage_set as RuralYard
		camera.global_position = yard.to_global(yard.house_eye)
		camera.look_at(yard.to_global(yard.house_focus))

func _equipment_ready() -> bool:
	return not career.data.rental.is_empty() or (not career.at_home() and int(career.data.truck) >= 0)

func _select_rented_equipment() -> void:
	var rental: Dictionary = career.data.rental
	if rental.is_empty():
		if not career.at_home() and int(career.data.truck) >= 0:
			selected_vehicle = int(career.data.truck)
		return
	for i in vehicles.size():
		if vehicles[i].id == rental.vehicle_id:
			selected_vehicle = i
			break
	for i in career.trailers.size():
		if career.trailers[i].id == rental.trailer_id:
			if trailer_selection != i:
				load_selection = 0
			trailer_selection = i
			break
	train_size = maxi(1, int(rental.count))
	cabin_preferences[rental.vehicle_id] = bool(rental.sleeper)

func _rental_details() -> Dictionary:
	var spec: Dictionary = vehicles[selected_vehicle]
	var sleeper := _selected_sleeper()
	return {"vehicle_id": spec.id, "truck_key": career.truck_key(spec, sleeper), "sleeper": sleeper,
		"trailer_id": career.trailers[trailer_selection].id if _articulated() else "", "count": train_size if _articulated() else 0}

func _confirm_rental() -> void:
	if menu_page != "rent" or not career.at_home():
		return
	var current: Dictionary = career.data.rental
	var proposed := _rental_details()
	if proposed == current:
		return
	var previous_balance := bolivianos
	var fee := career.rental_quote(vehicles[selected_vehicle], _selected_sleeper(), career.trailers[trailer_selection], train_size)
	if not _charge(fee):
		return
	career.data.rental = proposed
	if not _save_career():
		bolivianos = previous_balance
		career.data.rental = current
		ui.rental_note.text = "No se pudo guardar el alquiler. Intenta otra vez."
		return
	_show_garage()

func _park_equipment() -> void:
	if not _equipment_ready() or job.is_empty():
		return
	_spawn_truck()
	truck.cargo_visible(false)
	var yard := garage_set as RuralYard
	if career.at_home() and is_instance_valid(yard) and yard.parking != null:
		_stage_in_lot(yard, int(job.train) > 1)
	else:
		truck.position = Vector3(2.0, 0.0, -4.0)
	truck.suspension(func(_point: Vector3) -> float: return 0.028, 1.0 / 60.0, 0.0, Vector2.ZERO, true)
	_update_contact_shadows()

## Places the rented tractor in its bay and the trailer, uncoupled with its legs down, in the next one.
## A road train is too long for the lot, so it waits already assembled on the verge beside the road.
func _stage_in_lot(yard: RuralYard, assembled: bool) -> void:
	if assembled:
		var lane := Vector3(8.0, 0.0, RuralYard.GATE_S - maxf(27.0, 16.0 + float(job.train) * 14.5))
		truck.position = yard.to_global(lane)
		truck.rotation.y = yard.rotation.y
		return
	var plan: Dictionary = yard.parking.plan
	truck.position = yard.to_global(LogisticsParking.tractor_origin(plan))
	truck.rotation.y = yard.rotation.y + PI
	if truck.trailer != null:
		var rear := truck.trailer_rear
		truck.park_trailer(yard.to_global(LogisticsParking.kingpin(plan, rear)), yard.rotation.y + PI)
		truck.cargo_visible(false)
		trailer_heading = truck.trailer.rotation.y
		trailer_dyn.reset(trailer_heading)

# --- base camera: eye-level views of the house, the dispatch booth and the bays -------------

func _base_camera_active() -> bool:
	return (career != null and phase == Phase.GARAGE and is_instance_valid(garage_set)
		and garage_set is RuralYard and (garage_set as RuralYard).parking != null
		and not (is_instance_valid(startup) and startup.active))

func _update_base_camera(dt: float) -> void:
	var yard := garage_set as RuralYard
	var eye_local: Vector3
	var focus_local: Vector3
	match base_view:
		"booth":
			eye_local = yard.booth_eye
			focus_local = yard.booth_focus
		"bays":
			eye_local = yard.bays_eye
			focus_local = yard.bays_focus
		"overview":
			eye_local = yard.overview_eye
			focus_local = yard.overview_focus
		_:
			eye_local = yard.house_eye
			focus_local = yard.house_focus
	var eye := yard.to_global(eye_local)
	var focus := yard.to_global(focus_local)
	var spin := orbit_yaw - BASE_YAW
	if base_view == "house":
		focus = eye + (focus - eye).rotated(Vector3.UP, spin)
	else:
		eye = focus + (eye - focus).rotated(Vector3.UP, spin)
		var panel := (focus - eye).cross(Vector3.UP).normalized()
		focus -= panel * 3.2
	var blend := 1.0 - exp(-5.0 * dt)
	if not base_camera_ready:
		base_focus = focus
		camera.global_position = eye
	else:
		camera.global_position = camera.global_position.lerp(eye, blend)
		base_focus = base_focus.lerp(focus, blend)
	base_camera_ready = true
	camera.fov = 60.0
	camera.look_at(base_focus)

# --- coupling guide ------------------------------------------------------------------------

func _hitch_guide_wanted() -> bool:
	return (career != null and phase == Phase.PICKUP and is_instance_valid(truck) and truck.trailer != null
		and not truck.attached and not sleeping and not is_instance_valid(boarding_driver))

func _update_hitch_marker(dt: float) -> void:
	if not is_instance_valid(hitch_marker):
		if not _hitch_guide_wanted():
			return
		_build_hitch_marker()
	var wanted := _hitch_guide_wanted()
	hitch_marker.visible = wanted
	if not wanted:
		return
	var kingpin := truck.trailer.global_position
	var forward := -truck.trailer.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var ground := kingpin.y + 0.06
	if is_instance_valid(region):
		ground = region.tire_height(kingpin) + 0.06
	hitch_marker.global_position = Vector3(kingpin.x, ground, kingpin.z)
	hitch_marker.global_basis = Basis.looking_at(forward, Vector3.UP)
	var aligned := _can_hitch()
	var near := truck.coupler_distance() < 14.0
	var tone := Color("57e089") if aligned else (Color("ffcb3d") if near else Color("66c2ff"))
	hitch_ring_material.albedo_color = Color(tone, 0.70 + 0.2 * sin(Time.get_ticks_msec() * 0.006))

func _build_hitch_marker() -> void:
	hitch_marker = Node3D.new()
	hitch_marker.name = "GuiaDeEnganche"
	hitch_marker.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	hitch_ring_material = StandardMaterial3D.new()
	hitch_ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hitch_ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hitch_ring_material.no_depth_test = false
	hitch_ring_material.albedo_color = Color("ffcb3d", 0.8)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.78
	ring.outer_radius = 1.02
	ring.rings = 20
	ring.ring_segments = 8
	var ring_node := MeshInstance3D.new()
	ring_node.mesh = ring
	ring_node.material_override = hitch_ring_material
	ring_node.scale = Vector3(1.0, 0.06, 1.0)
	hitch_marker.add_child(ring_node)
	var lane := BoxMesh.new()
	lane.size = Vector3(0.7, 0.03, 12.0)
	var lane_node := MeshInstance3D.new()
	lane_node.mesh = lane
	lane_node.material_override = hitch_ring_material
	# Approach lane runs from the pin out toward the trailer's nose side (-Z of the marker is "forward").
	lane_node.position = Vector3(0, 0, -6.4)
	hitch_marker.add_child(lane_node)
	var chevrons := BoxMesh.new()
	chevrons.size = Vector3(1.9, 0.03, 0.45)
	for i in 4:
		var chevron := MeshInstance3D.new()
		chevron.mesh = chevrons
		chevron.material_override = hitch_ring_material
		chevron.position = Vector3(0, 0.0, -2.4 - i * 2.6)
		hitch_marker.add_child(chevron)
	for item in hitch_marker.get_children():
		(item as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(hitch_marker)

func _refresh_offers(target := "") -> void:
	var spec: Dictionary = vehicles[selected_vehicle]
	var model: Dictionary = career.trailers[trailer_selection]
	# Solo se ofrecen cargas que se recogen de verdad en este lugar (troncos en el monte, grava en el río...).
	load_selection = career.valid_load_index(model, load_selection, career.data.location)
	offered = career.offers(spec, _selected_sleeper(), trailer_selection, load_selection, train_size)
	var grade := HaulCareer.progress_for_xp(career.xp())
	ui.progress_text = "Nivel %d · %d XP · Rep. %d" % [grade.level, grade.xp, floori(career.reputation())]
	var needs := {}
	for i in career.trailers.size():
		needs[i] = int(HaulCareer.TRAILER_LEVEL.get(String(career.trailers[i].id), 1))
	ui.set_trailer_requirements(needs, grade.level)
	selected_job = 0
	# The return trip without cargo is always the first card; a paying load is the default pick.
	for i in offered.size():
		if not bool(offered[i].empty) and not bool(offered[i].get("locked", false)):
			selected_job = i
			break
	for i in offered.size():
		if offered[i].target == target and not bool(offered[i].empty) and not bool(offered[i].get("locked", false)):
			selected_job = i
			break
	ui.set_garage(selected_vehicle, offered, selected_job, bolivianos, deliveries)
	ui.set_vehicle(String(spec.body))
	ui.set_cabin_options(_articulated(), _selected_sleeper())
	ui.set_freight(trailer_selection, train_size, model.loads, load_selection, _articulated())
	ui.set_property({
		"home": career.at_home(), "town": career.name_of(career.data.location), "balance": bolivianos, "done": deliveries,
		"owned": career.data.owned.size(), "slots": int(career.data.slots), "house_level": career.house_level(),
		"house_max": career.house_max_level(), "can_upgrade_house": career.can_upgrade_house(),
		"modular_home": int(career.data.modular_style) >= 0,
		"truck_owned": career.data.owned.has(career.truck_key(spec, _selected_sleeper())),
		"trailer_owned": career.data.owned.has("trailer/" + String(model.id)),
		"truck_price": career.truck_price(spec, selected_vehicle, _selected_sleeper()), "trailer_price": int(model.price),
		"yard_price": career.yard_price(), "house_price": career.house_price(),
	})
	if not is_instance_valid(truck):
		orbit_distance = ORBIT_DRIVE_DISTANCE
	_choose_job(selected_job)
	ui.set_menu(menu_page, _equipment_ready(), career.at_home())
	ui.set_rental(career.rental_quote(spec, _selected_sleeper(), model, train_size),
		bolivianos, _rental_details() == career.data.rental)

func _choose_trailer(index: int) -> void:
	if phase != Phase.GARAGE or menu_page != "rent" or not career.at_home() or index < 0 or index >= career.trailers.size():
		return
	trailer_selection = index
	load_selection = 0
	_refresh_offers(String(job.get("target", "")))

func _choose_load(index: int) -> void:
	if phase != Phase.GARAGE or index < 0 or index >= career.trailers[trailer_selection].loads.size():
		return
	load_selection = index
	_refresh_offers(String(job.get("target", "")))

func _choose_train(count: int) -> void:
	if phase != Phase.GARAGE or menu_page != "rent" or not career.at_home():
		return
	train_size = clampi(count, 1, 5)
	_refresh_offers(String(job.get("target", "")))

func _purchase(kind: String) -> void:
	if phase != Phase.GARAGE or not career.at_home():
		return
	var spec: Dictionary = vehicles[selected_vehicle]
	var model: Dictionary = career.trailers[trailer_selection]
	var previous := career.data.duplicate(true)
	var previous_balance := bolivianos
	if kind in ["truck", "trailer"]:
		var key := career.truck_key(spec, _selected_sleeper()) if kind == "truck" else "trailer/" + String(model.id)
		var cost := career.truck_price(spec, selected_vehicle, _selected_sleeper()) if kind == "truck" else int(model.price)
		if career.data.owned.has(key) or career.data.owned.size() >= int(career.data.slots) or not _charge(cost):
			return
		var colors := ["ca6452", "467e9b", "c08353", "822a37", "ebebdf", "b54644", "357963"]
		career.data.owned[key] = {"color": model.color if kind == "trailer" else colors[selected_vehicle % colors.size()]}
	elif kind == "yard":
		if int(career.data.slots) >= HaulCareer.MAX_SLOTS or not _charge(career.yard_price()):
			return
		career.data.slots += 1
	elif kind == "house":
		if not career.can_upgrade_house() or not _charge(career.house_price()):
			return
		career.data.house += 1
	else:
		return
	if not _save_career():
		career.data = previous
		bolivianos = previous_balance
		ui.rental_note.text = "No se pudo guardar la compra. Intenta otra vez."
		return
	_clear_yard()
	_make_garage()
	_refresh_offers(String(job.get("target", "")))

func _clear_yard() -> void:
	if is_instance_valid(garage_set):
		remove_child(garage_set)
		garage_set.queue_free()
		garage_set = null

func _dispatch_haul() -> void:
	if dispatching or menu_page != "jobs" or not _equipment_ready() or job.is_empty():
		return
	if bool(job.get("locked", false)):
		_notice(String(job.lock_reason))
		return
	if not _charge(int(job.rent)):
		return
	if audio != null:
		audio.play_ui("hitch_click")
	var spec: Dictionary = vehicles[selected_vehicle]
	var sleeper := _selected_sleeper()
	if career.at_home() or int(career.data.truck) < 0:
		career.data.truck = selected_vehicle
		career.data.sleeper = sleeper
		var key := career.truck_key(spec, sleeper)
		var saved: Dictionary = career.data.wear.get(key, {})
		condition.restore(saved)
		fuel = float(spec.fuel) * 0.85
		if career.data.owned.has(key):
			fuel = float(saved.get("fuel", fuel))
		fatigue = 0.0
	else:
		fuel = float(career.data.fuel)
		fatigue = float(career.data.fatigue)
		condition.restore(career.data.wear.get(career.truck_key(spec, sleeper), {}))
	leg = 0
	cargo_damage = 0.0
	crashes_this_job = 0
	pending_fine = 0
	cargo_loaded = bool(job.empty)
	# Construir el corredor tarda: se muestra la pantalla de carga y se deja pintar antes de bloquear el hilo.
	dispatching = true
	ui.show_loading("Preparando la ruta…")
	await get_tree().process_frame
	await get_tree().process_frame
	_start_haul({})
	_store_checkpoint()
	dispatching = false

func _resume_haul() -> void:
	var saved: Dictionary = career.data.active
	job = saved.job
	selected_vehicle = clampi(int(saved.vehicle), 0, vehicles.size() - 1)
	leg = clampi(int(saved.leg), 0, job.legs.size() - 1)
	cargo_loaded = bool(saved.loaded)
	fuel = float(saved.fuel)
	fatigue = float(saved.fatigue)
	var cargo_model: String = job.model.id
	for i in career.trailers.size():
		if career.trailers[i].id == cargo_model:
			trailer_selection = i
			for j in career.trailers[i].loads.size():
				if career.trailers[i].loads[j][3] == job.cargo_id:
					load_selection = j
					break
			break
	train_size = maxi(1, int(job.train))
	condition.restore(saved.condition)
	cargo_damage = clampf(float(saved.get("cargo_damage", 0.0)), 0.0, 1.0)
	crashes_this_job = maxi(0, int(saved.get("crashes", 0)))
	pending_fine = maxi(0, int(saved.get("pending_fine", 0)))
	ui.map_view.home = career.data.home
	_start_haul(saved)
	if pending_fine > 0:
		_charge_fine()
		_store_checkpoint()

func _start_haul(checkpoint: Dictionary) -> void:
	_clear_yard()
	lights_off_by_hand = false
	tank = float(vehicles[selected_vehicle].fuel)
	fuel = clampf(fuel, 0.0, tank)
	phase = Phase.ROAD if cargo_loaded else Phase.PICKUP
	roof_view = false
	cab_view = false
	cab_yaw = 0.0
	roof_yaw = 0.0
	indicator = 0
	orbit_yaw = 0.82
	orbit_pitch = 0.24
	orbit_distance = ORBIT_DRIVE_DISTANCE
	handbrake = checkpoint.is_empty() and leg == 0 and not cargo_loaded
	cruise_speed = 0.0
	checkpoint_timer = 5.0
	_spawn_truck()
	_load_region(checkpoint)
	if checkpoint.is_empty() and leg == 0 and region.base_departure:
		var booth := Vector3.INF
		if is_instance_valid(base_yard) and int(job.train) <= 1:
			booth = base_yard.to_global(LogisticsParking.BOOTH + Vector3(0.0, 0.0, -2.6))
		if not driver_aboard:
			_board_driver(booth)
	driver_aboard = false
	_set_engine(cargo_loaded)
	truck.set_front_puncture(condition.punctured())
	ui.set_job(job, job.legs.size() - 1)
	ui.show_garage(false)
	ui.show_loading("")
	audio.activate(String(vehicles[selected_vehicle].style))
	_update_hud()

func _load_haul_region(checkpoint: Dictionary) -> void:
	var road: Dictionary = job.legs[leg]
	var next := career.name_of(road.b) if _has_next_leg() else ""
	var from: Dictionary = career.place(road.a)
	var to: Dictionary = career.place(road.b)
	region = BoliviaRoute.new()
	region.name = "DepartamentoActivo"
	add_child(region)
	var at_home_departure: bool = leg == 0 and job.from == career.data.home
	var at_home_arrival: bool = not _has_next_leg() and job.target == career.data.home
	var from_base := at_home_departure and not bool(job.empty)
	if from_base:
		# The whole lot is drivable ground: widen the shoulder across the yard before the corridor streams in.
		region.yard_reach = LogisticsParking.x_end(LogisticsParking.level_for_slots(int(career.data.slots))) + 2.0
		region.yard_range = Vector2(RuralYard.GATE_S - LogisticsParking.HALF_DEPTH - 3.0, RuralYard.GATE_S + LogisticsParking.HALF_DEPTH + 3.0)
	region.build_corridor(road, from, to, job.destination, next, job.origin if leg == 0 and not job.empty else "",
		int(job.train), float(career.graph.scale), from_base, performance_mode, String(job.get("site", "")))
	ui.km_per_meter = region.km_per_meter
	var terrain_height := func(point: Vector3) -> float:
		var offset := region.progress(point)
		return region.scenery_height(offset, region.lateral_offset(point, offset))
	var fresh_start := from_base and checkpoint.is_empty() and not cargo_loaded
	var parked_rig := fresh_start and int(job.train) <= 1
	var start := region.yard_start if fresh_start else BoliviaRoute.START
	var lane := region.YARD_LANE if fresh_start else 2.55
	if from_base:
		base_yard = RuralYard.new()
		region.add_child(base_yard)
		base_yard.position = region.road_point(RuralYard.GATE_S, 0.0)
		var slope := (region.elevation(RuralYard.GATE_S + 12.0) - region.elevation(RuralYard.GATE_S - 12.0)) / 24.0
		var forward := region.road_forward(RuralYard.GATE_S)
		base_yard.rotation = Vector3(atan(slope), atan2(-forward.x, -forward.z), 0.0)
		base_yard.build(career.name_of(career.data.home), int(career.data.slots), career.data.owned, int(career.data.house),
			true, false, int(career.data.house_style), int(career.data.modular_style), terrain_height, true)
	elif at_home_arrival:
		var base := RuralYard.new()
		region.add_child(base)
		var gate := region.end_stop
		base.position = region.road_point(gate, -36.0)
		var forward := region.road_forward(gate)
		base.rotation.y = atan2(-forward.x, -forward.z)
		var modular_style := int(career.data.modular_style)
		if modular_style >= 0:
			base.rotation.y += PI
		base.build(career.name_of(career.data.home), int(career.data.slots), {}, int(career.data.house),
			true, true, int(career.data.house_style), modular_style, terrain_height)
	var saved_s := clampf(float(checkpoint.get("s", start)), 5.0, region.end_stop)
	weather.reset(AmbientAudio.biome_id(region.biomes.kind_at(saved_s)))
	ambient_timer = 0.0
	# Older saves may already be beyond a checkpoint new to this version.
	road_control_passed = bool(checkpoint.get("road_control_passed", not checkpoint.is_empty() and saved_s > region.road_control + STOP_RADIUS))
	var saved_lateral := float(checkpoint.get("x", lane))
	if not region.can_drive_side_road(saved_s, saved_lateral):
		var reach := 10.0
		if region.yard_reach > 0.0 and saved_s >= region.yard_range.x and saved_s <= region.yard_range.y:
			reach = region.yard_reach
		saved_lateral = clampf(saved_lateral, -8.0, reach)
	_reset_at(saved_s, saved_lateral)
	if checkpoint.has("heading"):
		driver.heading = float(checkpoint.heading)
		truck.rotation.y = driver.heading
		trailer_heading = driver.heading
		trailer_dyn.reset(trailer_heading)
		if truck.hitch != null:
			previous_hitch = truck.hitch.global_position
	if parked_rig:
		_stage_rig_in_region()
	elif truck.trailer != null:
		if bool(checkpoint.get("attached", true)):
			truck.connect_trailer()
		else:
			var pickup := region.pickup_offset - truck.body.position.z
			var spot := float(checkpoint.get("park_s", pickup))
			var parked_lane := float(checkpoint.get("park_x", region.pickup_lateral))
			var direction := region.road_forward(spot)
			var parking_position := region.road_point(spot, parked_lane)
			var side_height := region.drive_surface_height(spot, parked_lane)
			if side_height < INF:
				parking_position = region.land_point(spot, parked_lane)
				parking_position.y = side_height - 0.025
			truck.park_trailer(parking_position, float(checkpoint.get("park_angle", atan2(-direction.x, -direction.z))))
		truck.cargo_visible(cargo_loaded)
	truck.suspension(region.tire_height, 1.0 / 60.0, 0.0, Vector2.ZERO, true)
	traffic = RoadTraffic.new()
	traffic.name = "Trafico"
	region.add_child(traffic)
	traffic.build(region, road_s, (String(road.a) + String(road.b)).hash())
	traffic.collided.connect(_on_traffic_collision)
	response = AccidentResponse.new()
	region.add_child(response)
	response.build(region, traffic)
	response.police_arrived.connect(_on_police_arrived)
	response.cleared.connect(_on_scene_cleared)
	response.unit_parked.connect(_on_unit_parked)
	traffic.horn_requested.connect(_on_traffic_horn)
	_update_contact_shadows()

## Fresh departure: the rented tractor waits in its bay and its trailer stands uncoupled in another one.
func _stage_rig_in_region() -> void:
	var plan: Dictionary = base_yard.parking.plan
	var forward := base_yard.global_basis * Vector3(0, 0, 1)
	forward.y = 0.0
	driver.reset(base_yard.to_global(LogisticsParking.tractor_origin(plan)), forward.normalized())
	road_s = region.progress(driver.position)
	safe_offset = road_s
	driver.position.y = region.tire_height(driver.position)
	truck.position = driver.position
	truck.rotation.y = driver.heading
	truck.pose(0, 0, 0, 0, 0)
	if truck.trailer != null:
		truck.park_trailer(base_yard.to_global(LogisticsParking.kingpin(plan, truck.trailer_rear)), driver.heading)
		truck.cargo_visible(false)
	trailer_heading = driver.heading
	trailer_dyn.reset(trailer_heading)
	trailer_spin = 0.0
	if truck.hitch != null:
		previous_hitch = truck.hitch.global_position

func _store_checkpoint(next := false) -> void:
	if career == null or not is_instance_valid(region) or (phase not in [Phase.PICKUP, Phase.ROAD] and not next):
		return
	var state := {"job": job, "leg": leg, "vehicle": selected_vehicle, "loaded": cargo_loaded,
		"fuel": fuel, "fatigue": fatigue, "condition": condition.snapshot(), "attached": truck.attached,
		"cargo_damage": cargo_damage, "crashes": crashes_this_job, "pending_fine": pending_fine}
	if not next:
		state.road_control_passed = road_control_passed
		state.s = road_s
		state.x = region.lateral_offset(driver.position, road_s)
		state.heading = driver.heading
		if truck.trailer != null and not truck.attached:
			state.park_s = region.progress(truck.trailer.global_position)
			state.park_x = region.lateral_offset(truck.trailer.global_position, state.park_s)
			state.park_angle = truck.trailer.rotation.y
	career.data.active = state
	_save_career()

func _save_condition() -> void:
	var spec: Dictionary = vehicles[selected_vehicle]
	var key := career.truck_key(spec, _selected_sleeper())
	var service := condition.snapshot()
	service.fuel = fuel
	career.data.wear[key] = service

func _toggle_control() -> void:
	if career == null:
		return
	career.data.controls = 1 - int(career.data.controls)
	ui.set_control_mode(career.data.controls == 1)
	_save_career()

func _toggle_handbrake() -> void:
	if career == null or phase not in [Phase.PICKUP, Phase.ROAD] or sleeping or ui.map_panel.visible:
		return
	handbrake = not handbrake
	cruise_speed = 0.0
	audio.play_effect("park_on" if handbrake else "park_off")
	_update_hud()

## Freno motor: apagado -> bajo -> alto -> apagado.
func _cycle_engine_brake() -> void:
	if phase not in [Phase.PICKUP, Phase.ROAD] or sleeping or ui.map_panel.visible:
		return
	engine_brake_level = (engine_brake_level + 1) % 3
	driver.engine_brake_level = engine_brake_level
	ui.set_engine_brake(engine_brake_level)
	if audio != null:
		audio.play_effect("jake_on" if engine_brake_level > 0 else "jake_off")

## Marcha para el velocímetro: D con el número de velocidad de la caja automática.
func _gear_label() -> String:
	if driver.gear == "D" and driver.gearbox_on and absf(driver.vx) > 0.5:
		return "D%d" % driver.gear_num
	return driver.gear

func _toggle_gear() -> void:
	if career == null or phase not in [Phase.PICKUP, Phase.ROAD] or sleeping or ui.map_panel.visible:
		return
	if absf(driver.vx) > 0.22:
		_notice("Detente para cambiar de marcha")
		return
	driver.gear = "R" if driver.gear == "D" else "D"
	cruise_speed = 0.0
	_update_hud()

func _toggle_cruise() -> void:
	if career == null or phase not in [Phase.PICKUP, Phase.ROAD] or sleeping or ui.map_panel.visible:
		return
	if cruise_speed > 0.0:
		cruise_speed = 0.0
	elif driver.gear == "D" and not handbrake and driver.vx > 4.0:
		cruise_speed = driver.vx
	else:
		_notice("Alcanza 15 km/h para activar el crucero")
	_update_hud()

func _pay_service(kind: String) -> void:
	match kind:
		"gas":
			var liters := minf(tank - fuel, float(bolivianos) / HaulCareer.DIESEL_PRICE)
			if liters <= 0.03:
				_notice("Sin saldo para repostar" if fuel < tank - 0.03 else "Tanque lleno")
				return
			var fuel_cost := mini(bolivianos, ceili(liters * HaulCareer.DIESEL_PRICE))
			_charge(fuel_cost)
			fuel += liters
			_notice("Diésel · %.1f L · Bs %d" % [liters, fuel_cost])
		"hotel":
			if fatigue < 0.01:
				_notice("Ya estás descansado")
				return
			if not _charge(HaulCareer.HOTEL_PRICE):
				_notice("El hotel cuesta Bs %d" % HaulCareer.HOTEL_PRICE)
				return
			fatigue = 0.0
			condition.cool()
			_notice("Hotel · Bs %d" % HaulCareer.HOTEL_PRICE)
		"taller":
			var tires := condition.rubber <= 0.999
			var repair := _repair_cost()
			if not tires and repair <= 0:
				_notice("Camión en buen estado")
				return
			# Si no alcanza para ambos trabajos, prioriza la llanta pinchada o repara solo los sistemas dañados.
			if tires and repair > 0 and bolivianos < HaulCareer.TIRE_SERVICE + repair:
				if condition.punctured() and bolivianos >= HaulCareer.TIRE_SERVICE:
					repair = 0
				elif bolivianos >= repair:
					tires = false
				elif bolivianos >= HaulCareer.TIRE_SERVICE:
					repair = 0
			var total := (HaulCareer.TIRE_SERVICE if tires else 0) + repair
			if not _charge(total):
				_notice("Taller · Bs %d" % total)
				return
			if tires:
				condition.rubber = 1.0
				truck.set_front_puncture(false)
			if repair > 0:
				condition.repair()
			_notice("%s · Bs %d" % ["Llantas y motor/frenos/dirección" if tires and repair > 0 else ("Reparación de motor, frenos y dirección" if repair > 0 else "Llantas cambiadas"), total])
	_store_checkpoint()
	_update_hud()

## Coste del taller por el daño interno: proporcional al daño (motor, frenos y dirección).
func _repair_cost() -> int:
	return ceili(condition.damage_total() * REPAIR_FULL / 10.0) * 10 if condition.damaged() else 0

func _charge(cost: int) -> bool:
	if cost > bolivianos:
		return false
	bolivianos -= cost
	return true

## Bocina del jugador: la de su familia de camión (americana o europea; activate() elige el clip).
func _honk() -> void:
	if phase in [Phase.PICKUP, Phase.ROAD] and not sleeping and audio != null:
		audio.play_effect("horn", 1.0)

## Bocina de un vehículo cercano (adelantamiento o espera tras el jugador).
func _on_traffic_horn() -> void:
	if audio != null:
		audio.play_effect("horn", 0.6)

## Un choque con el tráfico: el camión pierde velocidad (intercambio de momento con un coche de ~1400 kg),
## sufre daño interno, la carga se resiente y llegan policía, ambulancia y grúa. La multa la cobra la policía.
func _on_traffic_collision(impact_speed: float, player_at_fault: bool) -> void:
	if career == null:
		return
	var info: Dictionary = traffic.last_collision
	# El impulso longitudinal se opone al avance; npc_along ya tiene el signo del eje del camión.
	var heading := 1.0 if driver.vx >= 0.0 else -1.0
	var v := absf(driver.vx)
	var npc := float(info.get("npc_along", 0.0)) * heading
	var closing := maxf(0.0, v - npc)
	var mass := maxf(driver.mass, 4000.0)
	var loss := closing * CAR_MASS / (mass + CAR_MASS) * 1.5
	# Un golpe de frente se nota más que lo que dice la física pura de un camión pesado.
	loss = maxf(loss, closing * 0.12)
	driver.vx = heading * maxf(0.0, v - loss)
	driver.vy += float(info.get("side", 0.0)) * -minf(1.5, closing * 0.08)
	driver._sync_velocity()
	cruise_speed = 0.0
	var severity := clampf(impact_speed / 24.0, 0.04, 1.0)
	condition.add_crash_damage(severity, -float(info.get("side", 1.0)))
	if cargo_loaded and not bool(job.empty):
		var sensitive := 1.1 if String(job.get("cargo", "")).to_lower().contains("frágil") else 1.0
		cargo_damage = minf(1.0, cargo_damage + severity * 0.5 * sensitive)
	crashes_this_job += 1
	crash_shake = maxf(crash_shake, 0.25 + severity * 0.75)
	_play_crash()
	career.record_crash(player_at_fault, severity)
	# La respuesta solo sigue un siniestro. Liquida su multa antes de registrar otro choque.
	_charge_fine()
	if player_at_fault:
		var fine := mini(1500, 150 + roundi(impact_speed * 3.6 * 12.0 / 10.0) * 10)
		pending_fine = maxi(fine, 0)
		_notice("Choque: la policía viene en camino")
	else:
		ui.set_alert("Sin multa", "clear", 3.0)
	if not is_instance_valid(response) or not response.start(info):
		# Ya hay otra escena en curso: la multa se cobra en el acto.
		_charge_fine()
	_store_checkpoint()
	_update_hud()

## Sonido del choque: crash.ogg si existe; si no, el pinchazo (el chirrido de frenos ya suena aparte).
func _play_crash() -> void:
	if audio == null:
		return
	if ResourceLoader.exists("res://games/french-truck/audio/crash.ogg"):
		audio.play_effect("crash")
	else:
		audio.play_effect("puncture")

func _charge_fine(notify := true) -> void:
	if pending_fine <= 0:
		return
	var fine := mini(pending_fine, bolivianos)
	pending_fine = 0
	bolivianos -= fine
	if notify:
		ui.set_alert("Policía: multa Bs %d" % fine, "fine", 4.0)

func _on_police_arrived(at_fault: bool) -> void:
	if at_fault and pending_fine > 0:
		_charge_fine()
		_store_checkpoint()
	elif not at_fault:
		ui.set_alert("Policía: sin multa", "clear", 3.0)

## Los vehículos de emergencia hacen sonar su sirena al llegar.
func _on_unit_parked(unit: int) -> void:
	if audio == null:
		return
	match unit:
		AccidentResponse.Unit.POLICE:
			audio.play_effect("siren", 0.6)
		AccidentResponse.Unit.AMBULANCE:
			audio.play_effect("siren_ambulance", 0.6)

## La escena terminó. Si el jugador se alejó antes de que la policía llegara, la multa pendiente se cobra sin avisos.
func _on_scene_cleared(aborted: bool) -> void:
	if pending_fine > 0:
		_charge_fine(false)
		_store_checkpoint()
	if not aborted:
		_notice("La grúa se llevó el coche")

func _notice(message: String) -> void:
	ui.set_notice(message)
	notice_timer = 4.0

func _update_condition(dt: float, meters: float, gas: float, brake: float, loose: bool) -> void:
	var had_puncture := condition.punctured()
	# Wear and fatigue are charged per real km, so they follow the corridor scale.
	# Pendiente a lo largo del camino (positiva = bajada): los frenos de servicio trabajan más en bajadas.
	var grade := Vector3.DOWN.slide(region.surface_normal(road_s)).dot(driver.forward())
	condition.simulate(dt, meters * region.distance_factor, absf(driver.vx), gas, brake, driver.mass, loose, handbrake, driver.engine_brake_effort, grade)
	if condition.punctured() and not had_puncture:
		truck.set_front_puncture(true)
		audio.play_effect("puncture")
		_notice("Llanta pinchada · busca un taller")
	audio.distance_db = _sound_distance_db()
	audio.gravel = move_toward(audio.gravel, float(GRAVEL_MIX.get(ground_surface, 0.0)), dt * 2.5)
	audio.update(dt, driver.vx, gas, brake, sleeping, driver.gear == "R", driver.rpm, driver.shift_count,
		driver.engine_brake_effort, handbrake)
	var rate := 0.23 + driver.mass / 216000.0
	fuel = maxf(0.0, fuel - meters * region.km_per_meter * rate * lerpf(0.86, 1.18, gas))
	fatigue = minf(1.0, fatigue + meters * region.distance_factor * 0.000025)
	checkpoint_timer -= dt
	if checkpoint_timer <= 0.0:
		checkpoint_timer = 5.0
		_store_checkpoint()

## Motor más bajo al alejar la cámara exterior: 0 dB en cabina y de cerca, hasta -8 dB en el zoom más lejano.
func _sound_distance_db() -> float:
	if roof_view or cab_view:
		return 0.0
	return -8.0 * clampf((orbit_distance - 14.0) / 26.0, 0.0, 1.0)

func _update_traffic(dt: float, lateral: float) -> void:
	if not is_instance_valid(traffic):
		return
	var ahead := region.road_forward(road_s)
	var right := ahead.cross(Vector3.UP)
	var heading := driver.forward()
	var facing := Vector2(heading.dot(ahead), heading.dot(right))
	var longitudinal := 4.0 * absf(facing.x) + 1.30 * absf(facing.y)
	var width := 4.0 * absf(facing.y) + 1.30 * absf(facing.x)
	var envelope := Vector2(road_s - longitudinal, road_s + longitudinal)
	var extent := Vector2(lateral - width, lateral + width)
	if truck.attached:
		var units := 1 + truck.trailers_after_first.size()
		for unit_index in units:
			var semi: Node3D = truck.trailer if unit_index == 0 else truck.trailers_after_first[unit_index - 1].unit
			var tail := semi.to_global(Vector3(0, 0, truck.trailer_rear))
			for end_index in 2:
				var end: Vector3 = semi.global_position if end_index == 0 else tail
				var offset := region.progress(end)
				var side := region.lateral_offset(end, offset)
				envelope.x = minf(envelope.x, offset - 0.75)
				envelope.y = maxf(envelope.y, offset + 0.75)
				extent.x = minf(extent.x, side - 1.32)
				extent.y = maxf(extent.y, side + 1.32)
	traffic.update(dt, road_s, lateral, driver.vx, indicator, envelope, extent,
		facing, driver.velocity.dot(right), driver.yaw_rate, false)
