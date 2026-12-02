extends Node3D
## Respuesta a un accidente: patrulla, ambulancia y grúa llegan por la carretera hasta el coche siniestrado,
## aparcan en el arcén con las luces intermitentes, la grúa se lleva el coche y todos se marchan.
## Solo hay una escena a la vez. Tres vehículos fijos (pool): se reutilizan, nunca se crean nodos en la partida.
## Sin cuerpos físicos ni luces por vehículo: las balizas son mallas emisivas y hay como máximo una OmniLight3D.

const Fleet = preload("res://games/french-truck/world/traffic_fleet.gd")
const SkyEnvironment = preload("res://games/french-truck/world/sky_environment.gd")

enum Phase { IDLE, ARRIVE, WORK, LEAVE }
enum Unit { POLICE, AMBULANCE, TOW }
enum Mode { WAIT, DRIVE, PARKED, LEAVING, DONE }

const MODELS: Array[int] = [Fleet.Style.PATROL, Fleet.Style.AMBULANCE, Fleet.Style.TOW]
## Segundos que tarda en salir cada unidad y distancia desde la que llega (m).
const START_DELAY: Array[float] = [0.0, 2.5, 5.0]
const START_DISTANCE: Array[float] = [190.0, 225.0, 260.0]
## Dónde aparca cada unidad respecto al siniestro, en el sentido de llegada (m): la grúa delante, el resto detrás.
const PARK_OFFSET: Array[float] = [-9.0, -17.5, 8.5]
const CRUISE := 20.0
const LEAVE_SPEED: Array[float] = [17.0, 17.0, 12.0]
const WORK_TIME: Array[float] = [5.5, 7.5, 3.5]
const HOOK_TIME := 1.6
const LEAVE_DELAY: Array[float] = [4.0, 2.0, 0.0]
const LEAVE_CLEAR := 280.0
const ABORT_DISTANCE := 470.0
## Posición de arrastre del coche respecto al centro de la grúa (m) y cabeceo con el que cuelga.
const TOW_BACK := 6.1
const TOW_PITCH := 0.24
const FLASH_PERIOD := 0.5

const RED := Color("ff1a10")
const BLUE := Color("1f4dff")
const AMBER_BEACON := Color("ffa51a")
const WHITE_BEACON := Color("f2f2ff")

static var light_meshes: Dictionary = {}
## Halo de cada baliza (sprite que mira a la cámara, aditivo): hace que el destello se vea a 30-60 m.
static var halo_materials: Dictionary = {}
static var halo_mesh: QuadMesh

## Un vehículo ha llegado y es la hora de la multa (solo si el jugador tuvo la culpa).
signal police_arrived(at_fault: bool)
## La escena terminó (`aborted`: el jugador se alejó o el coche desapareció; limpieza silenciosa).
signal cleared(aborted: bool)
## Una unidad aparcó junto al siniestro (para el sonido de la sirena).
signal unit_parked(unit: int)

var road: Node3D
var traffic: Node3D
var phase := Phase.IDLE
var units: Array[Dictionary] = []
var light: OmniLight3D
var clock := 0.0
var car_index := -1
var scene_s := 0.0
var approach := 1.0
var side := 1.0
var at_fault := false
var fined := false
var hooked := false
var carry := 0.0
var carry_from := Transform3D.IDENTITY
var leaving_started := false
var scenes := 0

func build(region: Node3D, flow: Node3D) -> void:
	road = region
	traffic = flow
	name = "Emergencias"
	for i in MODELS.size():
		var node := MeshInstance3D.new()
		node.name = ["Policia", "Ambulancia", "Grua"][i]
		node.mesh = Fleet.model_mesh(MODELS[i])
		node.cast_shadow = SkyEnvironment.object_shadow(not region.fluid)
		node.visibility_range_end = 520.0
		node.hide()
		add_child(node)
		var a := MeshInstance3D.new()
		a.name = "LuzA"
		a.mesh = _beacons(i, 0)
		a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(a)
		var b := MeshInstance3D.new()
		b.name = "LuzB"
		b.mesh = _beacons(i, 1)
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(b)
		_add_halo(a, i, 0)
		_add_halo(b, i, 1)
		units.append({"node": node, "a": a, "b": b, "mode": Mode.DONE, "s": 0.0, "x": 0.0, "speed": 0.0,
			"delay": 0.0, "park_s": 0.0, "park_x": 0.0, "lane_x": 0.0, "work": 0.0, "done": false})
	# Una sola luz dinámica para toda la escena (apagada en calidad mínima: las balizas ya son emisivas).
	if not SkyEnvironment.minimal_quality:
		light = OmniLight3D.new()
		light.name = "LuzEmergencia"
		light.omni_range = 13.0
		light.light_energy = 1.4
		light.shadow_enabled = false
		light.visible = false
		add_child(light)

func active() -> bool:
	return phase != Phase.IDLE

## Inicia la escena para el coche `info.car` del tráfico. Devuelve false si ya hay otra o no hay sitio.
## info: {car, s, direction, player_at_fault}
func start(info: Dictionary) -> bool:
	if phase != Phase.IDLE or road == null or traffic == null:
		return false
	var index := int(info.get("car", -1))
	if index < 0:
		return false
	scene_s = float(info.s)
	side = 1.0 if float(info.get("direction", 1)) >= 0.0 else -1.0
	# Llegan por detrás en el sentido del carril del siniestro; si no hay carretera, desde el otro lado.
	approach = side
	var longest := START_DISTANCE[START_DISTANCE.size() - 1]
	if scene_s - approach * longest < 8.0 or scene_s - approach * longest > road.route_length - 8.0:
		approach = -side
	if scene_s - approach * longest < 8.0 or scene_s - approach * longest > road.route_length - 8.0:
		return false
	car_index = index
	at_fault = bool(info.get("player_at_fault", false))
	fined = false
	hooked = false
	carry = 0.0
	leaving_started = false
	clock = 0.0
	scenes += 1
	var half := maxf(float(road.width_at(scene_s)) - 1.1, 1.2)
	for i in units.size():
		var unit: Dictionary = units[i]
		unit.mode = Mode.WAIT
		unit.delay = START_DELAY[i]
		unit.speed = 0.0
		unit.done = false
		unit.work = WORK_TIME[i]
		unit.park_s = scene_s + approach * PARK_OFFSET[i]
		unit.park_x = side * half
		unit.lane_x = approach * 2.1
		unit.node.hide()
	traffic.make_wreck(car_index)
	phase = Phase.ARRIVE
	return true

func update(dt: float, player_s: float) -> void:
	if phase == Phase.IDLE:
		return
	clock += dt
	if absf(scene_s - player_s) > ABORT_DISTANCE or not traffic.wreck_active(car_index):
		_finish(true)
		return
	var all_parked := true
	for i in units.size():
		var unit: Dictionary = units[i]
		match int(unit.mode):
			Mode.WAIT:
				unit.delay = float(unit.delay) - dt
				if float(unit.delay) <= 0.0:
					unit.s = scene_s - approach * START_DISTANCE[i]
					unit.x = unit.lane_x
					unit.speed = CRUISE
					unit.mode = Mode.DRIVE
					unit.node.show()
					_place(unit)
					unit.node.reset_physics_interpolation()
			Mode.DRIVE:
				_drive(unit, dt, i)
			Mode.LEAVING:
				_leave(unit, dt, i)
		if int(unit.mode) <= Mode.DRIVE:
			all_parked = false
	if phase == Phase.ARRIVE and all_parked:
		phase = Phase.WORK
	if phase == Phase.WORK or phase == Phase.ARRIVE:
		_work(dt)
	if carry > 0.0:
		_tow_wreck(dt)
	if phase == Phase.LEAVE:
		var finished := true
		for unit in units:
			if int(unit.mode) != Mode.DONE:
				finished = false
		if finished:
			_finish(false)
			return
	_flash()

func _drive(unit: Dictionary, dt: float, index: int) -> void:
	var remaining := (float(unit.park_s) - float(unit.s)) * approach
	if remaining <= 0.15:
		unit.s = unit.park_s
		unit.x = unit.park_x
		unit.speed = 0.0
		unit.mode = Mode.PARKED
		_place(unit)
		unit_parked.emit(index)
		return
	var desired := minf(CRUISE, sqrt(2.0 * 3.2 * remaining) + 1.2)
	unit.speed = move_toward(float(unit.speed), desired, 6.0 * dt)
	var advance := minf(float(unit.speed) * dt, remaining)
	unit.s = float(unit.s) + approach * advance
	unit.x = lerpf(float(unit.park_x), float(unit.lane_x), smoothstep(4.0, 38.0, remaining))
	_place(unit)

func _leave(unit: Dictionary, dt: float, index: int) -> void:
	if float(unit.delay) > 0.0:
		unit.delay = float(unit.delay) - dt
		return
	unit.speed = move_toward(float(unit.speed), LEAVE_SPEED[index], 2.8 * dt)
	unit.s = float(unit.s) + approach * float(unit.speed) * dt
	unit.x = move_toward(float(unit.x), float(unit.lane_x), 1.4 * dt)
	var away := absf(float(unit.s) - scene_s)
	if away > LEAVE_CLEAR or float(unit.s) < 8.0 or float(unit.s) > road.route_length - 8.0:
		unit.mode = Mode.DONE
		unit.node.hide()
		return
	_place(unit)

## Trabajo en la escena: la policía multa, la ambulancia atiende, la grúa engancha y se lleva el coche.
func _work(dt: float) -> void:
	var done := true
	for i in units.size():
		var unit: Dictionary = units[i]
		if int(unit.mode) != Mode.PARKED:
			if int(unit.mode) < Mode.PARKED:
				done = false
			continue
		if bool(unit.done):
			continue
		unit.work = float(unit.work) - dt
		if float(unit.work) > 0.0:
			done = false
			continue
		unit.done = true
		if i == Unit.POLICE and not fined:
			fined = true
			police_arrived.emit(at_fault)
		elif i == Unit.TOW and not hooked:
			hooked = true
			carry = 0.001
			var node: Node3D = traffic.flow[car_index].node
			carry_from = node.transform
			traffic.flow[car_index].carried = true
	if done and hooked and carry >= HOOK_TIME and not leaving_started:
		leaving_started = true
		phase = Phase.LEAVE
		for i in units.size():
			var unit: Dictionary = units[i]
			if int(unit.mode) == Mode.PARKED:
				unit.mode = Mode.LEAVING
				unit.delay = LEAVE_DELAY[i]

## El coche siniestrado se acerca a la grúa y cuelga de ella (cabeceando); luego la acompaña en su camino.
func _tow_wreck(dt: float) -> void:
	carry += dt
	var tow: Dictionary = units[Unit.TOW]
	var wreck: Node3D = traffic.flow[car_index].node
	if int(tow.mode) == Mode.DONE:
		wreck.hide()
		return
	var tow_node: Node3D = tow.node
	var target := tow_node.transform
	target.basis = tow_node.basis * Basis(Vector3.RIGHT, TOW_PITCH)
	target.origin = tow_node.position + tow_node.basis.z * TOW_BACK + Vector3.UP * 0.5
	var k := smoothstep(0.0, HOOK_TIME, carry)
	wreck.transform = carry_from.interpolate_with(target, k)
	if not wreck.visible:
		wreck.show()

## Intermitentes alternos: dos mallas por vehículo (sin luces dinámicas) y una única OmniLight3D.
func _flash() -> void:
	var on := fmod(clock, FLASH_PERIOD) < FLASH_PERIOD * 0.5
	for unit in units:
		if int(unit.mode) != Mode.WAIT and int(unit.mode) != Mode.DONE:
			unit.a.visible = on
			unit.b.visible = not on
	if light != null:
		var police: Dictionary = units[Unit.POLICE]
		var shown := int(police.mode) != Mode.WAIT and int(police.mode) != Mode.DONE
		light.visible = shown
		if shown:
			var node: Node3D = police.node
			light.global_position = node.global_position + Vector3.UP * 2.9
			light.light_color = RED if on else BLUE

func _place(unit: Dictionary) -> void:
	var node: Node3D = unit.node
	var s: float = unit.s
	var x: float = unit.x
	var origin: Vector3 = road.road_point(s, x)
	var forward: Vector3 = road.road_point(s + 3.0, x)
	var backward: Vector3 = road.road_point(s - 3.0, x)
	origin.y = (forward.y + backward.y) * 0.5 + 0.03
	node.position = origin
	node.basis = Basis.looking_at((forward - backward) * approach)

func _finish(aborted: bool) -> void:
	for unit in units:
		unit.mode = Mode.DONE
		unit.node.hide()
	if light != null:
		light.visible = false
	if car_index >= 0:
		traffic.release_wreck(car_index)
	car_index = -1
	carry = 0.0
	phase = Phase.IDLE
	cleared.emit(aborted)

static func _beacon_color(unit: int, which: int) -> Color:
	match unit:
		Unit.POLICE:
			return RED if which == 0 else BLUE
		Unit.AMBULANCE:
			return RED if which == 0 else WHITE_BEACON
	return AMBER_BEACON

static func _add_halo(parent: Node3D, unit: int, which: int) -> void:
	var dim: Vector3 = Fleet.MODELS[MODELS[unit]][1]
	if halo_mesh == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color.WHITE)
		gradient.set_color(1, Color(1, 1, 1, 0))
		var texture := GradientTexture2D.new()
		texture.gradient = gradient
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(0.5, 0.5)
		texture.fill_to = Vector2(1.0, 0.5)
		texture.width = 64
		texture.height = 64
		halo_mesh = QuadMesh.new()
		halo_mesh.size = Vector2(2.6, 2.6)
		halo_mesh.set_meta("texture", texture)
	var key := unit * 2 + which
	if not halo_materials.has(key):
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		material.albedo_texture = halo_mesh.get_meta("texture")
		material.albedo_color = _beacon_color(unit, which)
		material.no_depth_test = false
		material.disable_receive_shadows = true
		halo_materials[key] = material
	var halo := MeshInstance3D.new()
	halo.name = "Halo"
	halo.mesh = halo_mesh
	halo.material_override = halo_materials[key]
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var z := -dim.x * (0.12 if unit == Unit.POLICE else 0.27)
	halo.position = Vector3((-1.0 if which == 0 else 1.0) * dim.z * 0.2, dim.y + 0.25, z)
	parent.add_child(halo)

## Barras de luces: `which` 0 = mitad A, 1 = mitad B. Mallas compartidas y horneadas una vez por tipo de vehículo.
static func _beacons(unit: int, which: int) -> ArrayMesh:
	var key := unit * 2 + which
	if light_meshes.has(key):
		return light_meshes[key]
	Fleet._prepare_parts()
	var dim: Vector3 = Fleet.MODELS[MODELS[unit]][1]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var color := _beacon_color(unit, which)
	var z := -dim.x * (0.12 if unit == Unit.POLICE else 0.27)
	var x := (-1.0 if which == 0 else 1.0) * dim.z * 0.2
	Fleet._part_box(surface, Vector3(x, dim.y + 0.1, z), Vector3(dim.z * 0.36, 0.2, 0.36), color)
	if unit != Unit.TOW:
		# Luces de calandra alternas, para que se vea desde delante.
		Fleet._part_box(surface, Vector3(x, dim.y * 0.38, -dim.x * 0.505), Vector3(dim.z * 0.3, 0.14, 0.04), color)
	surface.index()
	var mesh := surface.commit()
	mesh.surface_set_material(0, Fleet.shared_brake)
	light_meshes[key] = mesh
	return mesh
