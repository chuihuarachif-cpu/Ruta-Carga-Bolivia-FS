extends SceneTree
## Fluidez visual: conduce con frames reales a mayor frecuencia que la física (60 Hz) y mide, por frame,
## la posición visual (interpolada) de cámara, tractora, remolque y cabina. Una animación fluida avanza
## casi lo mismo en cada frame: sin frames parados ni saltos.
##   godot --headless --path . --fixed-fps 144 --script res://games/french-truck/tests/smooth_check.gd
## (con --fixed-fps 60 también debe pasar).

const ENTRY := preload("res://games/french-truck/Prototype.tscn")
const Delivery = preload("res://games/french-truck/delivery.gd")
const Career = preload("res://games/french-truck/career/haul_career.gd")

## Máximo |segunda diferencia| de posición respecto al avance medio por frame; límite de los asserts.
const MAX_JERK_RATIO := 0.35
## Fracción de frames con avance < 35 % del avance medio (frames parados) admitida.
const MAX_STALL_FRACTION := 0.01

var failures := 0
var game: Delivery
var rows := {}

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("SMOOTH CHECK FAILED: " + label)
	else:
		print("ok  ", label)

func _press(action: String, strength: float) -> void:
	if strength > 0.035:
		Input.action_press(action, strength)
	else:
		Input.action_release(action)

func _steer() -> void:
	var offset: float = game.road_s
	var ahead: Vector3 = game.region.road_point(offset + 16.0, 2.4)
	var local: Vector3 = ahead - game.driver.position
	var error := wrapf(atan2(-local.x, -local.z) - game.driver.heading, -PI, PI)
	var steer := clampf(-error * 2.5, -1.0, 1.0)
	_press("truck_left", maxf(0.0, -steer))
	_press("truck_right", maxf(0.0, steer))
	var gas := clampf((16.0 - game.driver.vx) * 0.5, 0.0, 1.0)
	_press("truck_accel", gas)
	_press("truck_brake", clampf((game.driver.vx - 18.0) * 0.5, 0.0, 1.0))

func _sample(key: String, node: Node3D) -> void:
	if not rows.has(key):
		rows[key] = []
	var t := node.get_global_transform_interpolated()
	rows[key].append([t.origin, -t.basis.z])

## Devuelve {jerk, stall, step, turn} de una serie de [posición, adelante].
func _analyse(series: Array) -> Dictionary:
	var steps := PackedFloat32Array()
	for i in range(1, series.size()):
		steps.append((series[i][0] - series[i - 1][0]).length())
	var median := 0.0
	for s in steps:
		median += s
	median /= steps.size()
	var stalls := 0
	for s in steps:
		if s < median * 0.35:
			stalls += 1
	var jerk := 0.0
	var turn := 0.0
	for i in range(1, series.size() - 1):
		var second: Vector3 = series[i + 1][0] - series[i][0] * 2.0 + series[i - 1][0]
		jerk = maxf(jerk, second.length())
		var a: float = series[i][1].angle_to(series[i - 1][1])
		var b: float = series[i + 1][1].angle_to(series[i][1])
		turn = maxf(turn, absf(b - a))
	return {"jerk": jerk / maxf(median, 1e-6), "stall": float(stalls) / steps.size(), "step": median, "turn": turn}

func _record(label: String, frames: int) -> void:
	rows.clear()
	for f in frames:
		_steer()
		await process_frame
		_sample("camara", game.camera)
		_sample("tractora", game.truck)
		_sample("remolque", game.truck.trailer if game.truck.trailer != null else game.truck)
		_sample("cabina", game.truck.cab_pivot if game.truck.cab_pivot != null else game.truck.body)
	for key in rows:
		var r := _analyse(rows[key])
		print("MEDIDA %-9s %-8s paso %.4f m  jerk/paso %.3f  parados %.3f  giro2 %.5f rad" %
			[label, key, r.step, r.jerk, r.stall, r.turn])
		_check(r.step > 0.05, "%s %s avanza" % [label, key])
		_check(r.jerk < MAX_JERK_RATIO, "%s %s sin saltos de velocidad (%.3f)" % [label, key, r.jerk])
		_check(r.stall < MAX_STALL_FRACTION, "%s %s sin frames parados (%.3f)" % [label, key, r.stall])

func _run() -> void:
	root.size = Vector2i(1280, 720)
	var host := ENTRY.instantiate()
	root.add_child(host)
	await process_frame
	game = host.get_node("RutaDeCarga")
	game.startup.free()
	game.startup = null
	game.ui.root.show()
	game._preview_house(0)
	game.ui.choose_home(game.career.house_list(), game.career.graph.houses, Career.HOUSE_STYLES, Career.HOUSE_DESCRIPTIONS)
	game.ui.home_selected.emit(0, 1)
	for _i in 2:
		await process_frame
	game.ui.menu_changed.emit("rent")
	game.ui.trailer_selected.emit(2)
	game.ui.rental_confirmed.emit()
	game.ui.menu_changed.emit("jobs")
	await process_frame
	game.ui.contract_selected.emit(0)
	game.ui.dispatch.emit()
	for _i in 4:
		await process_frame
	game._reset_at(game.region.pickup_offset, game.region.pickup_lateral)
	if game.truck.trailer != null and not game.truck.attached:
		game.truck.connect_trailer()
		game.trailer_heading = game.truck.rotation.y
		game.trailer_dyn.reset(game.trailer_heading)
		game.previous_hitch = game.truck.hitch.global_position
	game.ui.interact.emit()
	for _i in 3:
		await process_frame
	game.handbrake = false
	game.driver.gear = "D"
	game.driver.vx = 16.0
	game.driver._sync_velocity()
	print("fps ", Engine.get_frames_per_second(), " ticks ", Engine.physics_ticks_per_second,
		" interpolacion ", ProjectSettings.get_setting("physics/common/physics_interpolation", false))
	print("trailer ", game.truck.trailer, " veh ", game.vehicles[game.selected_vehicle].id, " fase ", game.phase, " acoplado ", game.truck.attached, " vx ", game.driver.vx, " s ", game.road_s, " handbrake ", game.handbrake, " map ", game.ui.map_panel.visible, " boarding ", is_instance_valid(game.boarding_driver))
	_check(game.phase == Delivery.Phase.ROAD and game.truck.attached, "en carretera con remolque acoplado")
	for _i in 120:
		_steer()
		await process_frame
	await _record("exterior", 600)
	game.ui.camera_switch.emit()
	_check(game.cab_view, "vista de cabina")
	for _i in 30:
		_steer()
		await process_frame
	await _record("cabina", 600)
	_release()
	print("SMOOTH CHECK: ", "PASS" if failures == 0 else "FAIL", " (", failures, " errors)")
	quit(0 if failures == 0 else 1)

func _release() -> void:
	for action in ["truck_accel", "truck_brake", "truck_left", "truck_right"]:
		Input.action_release(action)
