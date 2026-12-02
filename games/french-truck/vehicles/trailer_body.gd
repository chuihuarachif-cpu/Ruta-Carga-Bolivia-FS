extends RefCounted
## Bodies follow the ten supplied trailer designs. The kingpin is the origin in plan.

## Blender-built body and load kits (vehicles/trailers/build_loads.py). Each GLB holds "Carroceria" and
## one "Carga" node per load; the procedural builder below stays as the fallback when a GLB is missing.
const KIT_DIR := "res://games/french-truck/vehicles/trailers/"
static var _kits: Dictionary = {}

static func build(rig: Node, frame: Node3D, payload: Node3D, spec: Dictionary, cargo: String) -> void:
	if not _build_kit(rig, frame, payload, spec, cargo):
		_build_procedural(rig, frame, payload, spec, cargo)

## Each PackedScene is loaded once, so every trailer (and every clone of a road train) shares its meshes.
static func _kit_scene(model: String) -> PackedScene:
	if not _kits.has(model):
		var path := KIT_DIR + "trailer_%s.glb" % model
		_kits[model] = load(path) if ResourceLoader.exists(path) else null
	return _kits[model]

static func _build_kit(rig: Node, frame: Node3D, payload: Node3D, spec: Dictionary, cargo: String) -> bool:
	var scene := _kit_scene(String(spec.id))
	if scene == null:
		return false
	var root := scene.instantiate() as Node3D
	var body := root.get_node_or_null("Carroceria") if root != null else null
	if body == null:
		if root != null:
			root.free()
		return false
	var load_node := root.get_node_or_null("Carga_" + cargo)
	if load_node == null:
		load_node = root.get_node_or_null("Carga")
	var kit := Node3D.new()
	kit.name = "Kit"
	frame.add_child(kit)
	_adopt(rig, body, kit)
	if String(spec.id) in ["dry", "reefer"]:
		var light := Color(String(spec.color)).get_luminance() > 0.45
		# The dry van's raised ribs sit further out than the insulated reefer skin.
		var brand_width := 2.58 if String(spec.id) == "dry" else 2.51
		rig.add_brand(frame, 2.68, (float(spec.front) + float(spec.rear)) * 0.5, brand_width,
			Color("173b57") if light else Color("f4f1e6"))
	if load_node != null:
		var holder := Node3D.new()
		holder.name = "KitCarga"
		payload.add_child(holder)
		_adopt(rig, load_node, holder)
	root.free()
	return true

static func _adopt(rig: Node, node: Node, parent: Node3D) -> void:
	node.get_parent().remove_child(node)
	node.owner = null
	for child in node.find_children("*", "", true, true):
		child.owner = null
	parent.add_child(node)
	var shared: Dictionary = {"Paint": rig.materials.trailer_paint, "Sand": rig.materials.get("sand"),
		"Amber": rig.materials.amber}
	for item in node.find_children("*", "MeshInstance3D", true, false) + ([node] if node is MeshInstance3D else []):
		var shape := item as MeshInstance3D
		for surface in shape.mesh.get_surface_count():
			var material := shape.mesh.surface_get_material(surface)
			if material == null:
				continue
			if shared.get(material.resource_name) != null:
				shape.set_surface_override_material(surface, shared[material.resource_name])
			elif material.resource_name in ["CarPaint", "Animal"] and material is BaseMaterial3D:
				# the importer can miss the flag on the first surface; these take their colour per vertex
				(material as BaseMaterial3D).vertex_color_use_as_albedo = true

static func _build_procedural(rig: Node, frame: Node3D, payload: Node3D, spec: Dictionary, cargo: String) -> void:
	var start := float(spec.front)
	var end := float(spec.rear)
	var span := end - start
	var center := (start + end) * 0.5
	var model: String = spec.id
	var low := model in ["lowboy", "carrier"]
	var rear_frame_start := minf(8.25, float(spec.axles[0]) - 0.42) if low else 8.25
	for side: float in [-1.0, 1.0]:
		if low:
			rig._box(frame, "Cuello", Vector3(side * 0.54, 1.12, 0.25), Vector3(0.21, 0.32, 3.67), "steel")
			rig._box(frame, "LargueroBajo", Vector3(side * 0.51, 0.43, 5.20), Vector3(0.23, 0.24, 6.35), "trailer_paint")
			rig._box(frame, "Puente", Vector3(side * 0.54, 0.75, (rear_frame_start + end) * 0.5),
				Vector3(0.24, 0.30, end - rear_frame_start), "steel")
		else:
			rig._box(frame, "Larguero", Vector3(side * 0.54, 1.00, center), Vector3(0.18, 0.22, span - 0.26), "steel")
		rig._box(frame, "ProteccionLateral", Vector3(side * 1.15, 0.72, 3.55), Vector3(0.085, 0.17, 2.4), "trim")
		rig._box(frame, "CajaHerramientas", Vector3(side * 0.91, 0.77, 4.50), Vector3(0.43, 0.37, 0.86), "steel")
		for z in spec.axles:
			rig._box(frame, "Aleta", Vector3(side * 1.03, float(spec.radius) * 2.0 + 0.075, float(z)),
				Vector3(0.43, 0.10, 1.11), "rubber")
		for z in [0.60, 4.2, end - 1.1]:
			rig._box(frame, "Galibo", Vector3(side * 1.285, 1.18, z), Vector3(0.027, 0.052, 0.15), "amber")
	rig._box(frame, "Defensa", Vector3(0, 0.62, end + 0.025), Vector3(2.51, 0.22, 0.16), "steel")
	rig._box(frame, "PlacaQuintaRueda", Vector3(0, 1.16, 0), Vector3(1.48, 0.09, 1.29), "trim")
	for i in range(6):
		var z := start + span * (i + 1.0) / 7.0
		rig._box(frame, "Travesano", Vector3(0, 1.135 if not low else 0.42, z), Vector3(2.39, 0.14, 0.16), "steel")

	match model:
		"dry", "reefer":
			rig._cargo(frame, 2.68, center, span, 2.51, 2.66, "cold" if model == "reefer" else "box")
			rig.add_brand(frame, 2.68, center, 2.51, Color("173b57") if Color(String(spec.color)).get_luminance() > 0.45 else Color("f4f1e6"))
			_doors(rig, frame, end + 0.04, 2.61, 2.35)
			if model == "reefer":
				for i in 4:
					rig._box(frame, "RejillaEquipoFrio", Vector3(0, 3.56 + 0.075 * i, start - 0.177), Vector3(0.88, 0.027, 0.06), "steel")
		"deck":
			rig._box(frame, "PisoMadera", Vector3(0, 1.35, center), Vector3(2.49, 0.15, span), "wood")
			rig._box(frame, "Mamparo", Vector3(0, 2.13, start + 0.13), Vector3(2.46, 1.44, 0.19), "trailer_paint")
			for side: float in [-1.0, 1.0]:
				rig._box(frame, "Riel", Vector3(side * 1.23, 1.38, center), Vector3(0.09, 0.17, span), "trailer_paint")
				for i in 8:
					var z := start + 0.65 + i * (span - 1.25) / 7.0
					rig._box(frame, "Estaca", Vector3(side * 1.2, 1.80, z), Vector3(0.11, 0.69, 0.13), "trailer_paint")
			_deck_load(rig, payload, cargo, center)
		"tanker", "silo":
			var radius := 1.08 if model == "silo" else 1.17
			var level := 2.51 if model == "silo" else 2.41
			var cylinder: MeshInstance3D = rig._cylinder(frame, "Deposito", Vector3(0, level, center), radius, span - 1.64, "trailer_paint", 28)
			cylinder.rotation.x = PI / 2.0
			for z in [start + 0.82, end - 0.82]:
				_dome(rig, frame, Vector3(0, level, z), radius, "trailer_paint")
			for i in 4:
				var z := start + 1.55 + i * ((span - 3.0) / 3.0)
				var band: MeshInstance3D = rig._cylinder(frame, "Banda", Vector3(0, level, z), radius + 0.017, 0.069, "trim")
				band.rotation.x = PI / 2.0
				rig._cylinder(frame, "Escotilla", Vector3(0, level + radius + 0.014, z), 0.23, 0.11, "steel")
			rig._box(frame, "Pasarela", Vector3(0.45, level + radius + 0.023, center), Vector3(0.37, 0.049, span - 2.4), "trim")
			_ladder(rig, frame, 0.77, end - 0.15, 1.42, level + radius)
			if model == "silo":
				for z in [2.35, 4.34, 6.31]:
					var cone := CylinderMesh.new()
					cone.top_radius = 0.67
					cone.bottom_radius = 0.17
					cone.height = 0.78
					cone.radial_segments = 16
					rig._mesh(frame, "Tolva", Vector3(0, 1.61, z), cone, "trim")
					rig._box(frame, "Descarga", Vector3(0.43, 1.27, z + 0.11), Vector3(0.92, 0.13, 0.16), "steel")
			else:
				for side: float in [-1.0, 1.0]:
					var hose: MeshInstance3D = rig._cylinder(frame, "Portamanguera", Vector3(side * 1.12, 1.39, center), 0.09, span - 4.0, "steel")
					hose.rotation.x = PI / 2.0
				rig._box(frame, "PlacaDeMercancia", Vector3(0, 2.58, end - 0.24), Vector3(0.49, 0.26, 0.065), "amber")
		"carrier":
			for side: float in [-1.0, 1.0]:
				for y in [0.93, 2.42]:
					rig._box(frame, "PistaPerforada", Vector3(side * 0.76, y, center), Vector3(0.48, 0.11, span - 0.5), "trim")
				for i in 5:
					var z := start + 0.43 + i * (span - 1.40) / 4
					rig._box(frame, "Columna", Vector3(side * 1.23, 1.73, z), Vector3(0.115, 1.79, 0.15), "trailer_paint")
					if i < 4:
						var beam: MeshInstance3D = rig._box(frame, "Cercha", Vector3(side * 1.23, 1.73, z + 1.45), Vector3(0.09, 0.09, 3.7), "trailer_paint")
						beam.rotation.x = 0.51 if i % 2 == 0 else -0.51
				rig._box(frame, "RielSuperior", Vector3(side * 1.23, 2.45, center), Vector3(0.11, 0.17, span - 0.3), "trailer_paint")
			for y in [1.01, 2.50]:
				for z in [0.8, 5.15, 9.46]:
					_car(rig, payload, Vector3(0, y, z), "cargo_red" if z < 5 else "cargo_green")
		"lowboy":
			for segment in [[-1.55, 1.82, 1.36], [1.82, 8.49, 0.58], [8.49, end, 1.01]]:
				var a: float = segment[0]
				var b: float = segment[1]
				rig._box(frame, "PlataformaAbatida", Vector3(0, segment[2], (a + b)/2), Vector3(2.51, 0.16, b - a), "trailer_paint")
			for side: float in [-1.0, 1.0]:
				rig._box(frame, "RampaBipartida", Vector3(side * 0.85, 1.68, end - 0.21), Vector3(0.53, 1.26, 0.21), "trailer_paint")
				for i in 5:
					rig._box(frame, "PeldañoRampa", Vector3(side * 0.85, 1.17 + i * 0.22, end - 0.079), Vector3(0.49, 0.062, 0.09), "trim")
			_machine(rig, payload, cargo == "excavadora")
		"tipper":
			rig._box(frame, "FondoCaja", Vector3(0, 1.37, center), Vector3(2.11, 0.19, span - 0.41), "trailer_paint")
			for side: float in [-1.0, 1.0]:
				var side_wall: MeshInstance3D = rig._box(frame, "CostadoSemicircular", Vector3(side * 1.13, 2.22, center), Vector3(0.12, 1.65, span - 0.35), "trailer_paint")
				side_wall.rotation.z = -side * 0.13
				rig._box(frame, "BordeGondola", Vector3(side * 1.24, 3.02, center), Vector3(0.13, 0.16, span - 0.19), "steel")
				for i in 9:
					rig._box(frame, "Costilla", Vector3(side * 1.222, 2.23, start + 0.53 + i * (span - 1.10) / 8.0), Vector3(0.081, 1.47, 0.11), "steel")
			for z in [start + 0.21, end - 0.14]:
				rig._box(frame, "Compuerta", Vector3(0, 2.21, z), Vector3(2.35, 1.69, 0.14), "trailer_paint")
			var fill := BoxMesh.new()
			fill.size = Vector3(2.23, 0.60, span - 0.89)
			rig._mesh(payload, "AridoOGrano", Vector3(0, 2.55, center), fill, "sand")
		"port":
			for side: float in [-1.0, 1.0]:
				for z in [start + 0.28, end - 0.25]:
					rig._box(frame, "TwistLock", Vector3(side * 1.15, 1.16, z), Vector3(0.24, 0.18, 0.26), "amber")
			_container(rig, payload, end - 0.16)
		"stock":
			for y in [1.35, 2.66]:
				rig._box(frame, "PisoGanadero", Vector3(0, y, center), Vector3(2.53, 0.13, span - 0.06), "trim")
			rig._box(frame, "TechoGanadero", Vector3(0, 3.97, center), Vector3(2.53, 0.12, span - 0.04), "trim")
			for side: float in [-1.0, 1.0]:
				for i in 7:
					rig._box(frame, "Ventilacion", Vector3(side * 1.23, 1.52 + i * 0.36, center), Vector3(0.08, 0.13, span), "trailer_paint")
				for i in 10:
					rig._box(frame, "Parante", Vector3(side * 1.247, 2.67, start + 0.14 + i * (span - 0.28) / 9.0), Vector3(0.10, 2.61, 0.115), "trim")
			rig._box(frame, "FrenteVentilado", Vector3(0, 2.67, start + 0.07), Vector3(2.5, 2.56, 0.11), "trailer_paint")
			_doors(rig, frame, end + 0.01, 2.67, 2.50)
			rig._livestock(payload)
			if cargo == "ovejas":
				payload.scale = Vector3(1, 0.75, 1)
				payload.position.y = 0.46

static func _doors(rig: Node, parent: Node3D, z: float, y: float, height: float) -> void:
	for side: float in [-1.0, 1.0]:
		rig._box(parent, "Puerta", Vector3(side * 0.607, y, z), Vector3(1.18, height, 0.085), "trailer_paint")
		for x in [0.22, 0.99]:
			rig._box(parent, "Varilla", Vector3(side * float(x), y, z + 0.078), Vector3(0.039, height - 0.17, 0.049), "steel")
		for i in 3:
			rig._box(parent, "Bisagra", Vector3(side * 1.135, y - 0.78 + i * 0.78, z + 0.085), Vector3(0.17, 0.072, 0.05), "trim")

static func _dome(rig: Node, parent: Node3D, at: Vector3, radius: float, material: String) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 28
	mesh.rings = 8
	var shape: MeshInstance3D = rig._mesh(parent, "TapaAbombada", at, mesh, material)
	shape.scale.z = 0.69

static func _ladder(rig: Node, parent: Node3D, x: float, z: float, floor_y: float, top_y: float) -> void:
	for dx: float in [-0.17, 0.17]:
		rig._box(parent, "BarraEscalera", Vector3(x + dx, (floor_y + top_y) / 2, z), Vector3(0.045, top_y - floor_y, 0.075), "steel")
	for i in 7:
		rig._box(parent, "PeldañoEscalera", Vector3(x, lerpf(floor_y, top_y, i / 6.0), z), Vector3(0.36, 0.043, 0.067), "trim")

static func _deck_load(rig: Node, parent: Node3D, kind: String, center: float) -> void:
	for row in 3:
		for column in 3:
			var y := 1.63 + 0.36 * row
			var x := (column - 1.0) * 0.56
			if kind == "madera":
				var log: MeshInstance3D = rig._cylinder(parent, "Tronco", Vector3(x, y, center), 0.21, 9.5 - row * 0.31, "bark", 12)
				log.rotation.x = PI / 2.0
				var end: MeshInstance3D = rig._cylinder(parent, "Veta", Vector3(x, y, center + 4.76 - row * 0.155), 0.186, 0.018, "wood", 12)
				end.rotation.x = PI / 2.0
			else:
				rig._box(parent, "Bulto", Vector3(x, y, center + (row - 1.0) * 3.12), Vector3(0.49, 0.33, 3.01),
					"trim" if kind == "acero" else "box")
	for z in [center - 3.25, center, center + 3.25]:
		rig._box(parent, "Cincha", Vector3(0, 2.52, z), Vector3(1.74, 0.052, 0.074), "amber")

static func _car(rig: Node, parent: Node3D, point: Vector3, paint: String) -> void:
	rig._box(parent, "Auto", point + Vector3.UP * 0.35, Vector3(1.57, 0.41, 3.50), paint)
	rig._box(parent, "Cristales", point + Vector3(0, 0.63, 0.18), Vector3(1.29, 0.24, 1.65), "glass")
	rig._box(parent, "Techo", point + Vector3(0, 0.77, 0.18), Vector3(1.26, 0.08, 1.51), paint)
	for side: float in [-1.0, 1.0]:
		for axle: float in [-1.13, 1.13]:
			var wheel: MeshInstance3D = rig._cylinder(parent, "RuedaAuto", point + Vector3(side * 0.72, 0.21, axle), 0.22, 0.17, "rubber", 12)
			wheel.rotation.z = PI / 2.0

static func _machine(rig: Node, parent: Node3D, excavator: bool) -> void:
	for side: float in [-1.0, 1.0]:
		rig._box(parent, "Oruga", Vector3(side * 0.76, 0.98, 5.72), Vector3(0.56, 0.52, 3.17), "rubber")
		for i in 8:
			rig._box(parent, "Eslabon", Vector3(side * 0.76, 1.26, 4.35 + i * 0.39), Vector3(0.58, 0.053, 0.07), "steel")
	rig._box(parent, "ChasisEquipo", Vector3(0, 1.47, 5.63), Vector3(2.14, 0.49, 3.56), "amber")
	rig._box(parent, "CabinaEquipo", Vector3(-0.67, 2.21, 5.84), Vector3(0.92, 1.14, 1.21), "glass")
	rig._box(parent, "TechoEquipo", Vector3(-0.67, 2.80, 5.84), Vector3(1.0, 0.13, 1.28), "amber")
	if excavator:
		var arm: MeshInstance3D = rig._box(parent, "Brazo", Vector3(0.43, 2.43, 4.58), Vector3(0.30, 0.28, 2.91), "amber")
		arm.rotation.x = 0.35
		var lower: MeshInstance3D = rig._box(parent, "Balancin", Vector3(0.43, 2.24, 3.21), Vector3(0.27, 0.30, 1.53), "amber")
		lower.rotation.x = -0.75
	rig._box(parent, "Cucharon", Vector3(0.38, 1.18, 3.08), Vector3(1.02, 0.53, 0.93), "steel")

static func _container(rig: Node, parent: Node3D, back: float) -> void:
	var center := back - 6.095
	rig._box(parent, "Contenedor", Vector3(0, 2.56, center), Vector3(2.44, 2.89, 12.19), "trailer_paint")
	for side: float in [-1.0, 1.0]:
		for i in 24:
			rig._box(parent, "Corrugado", Vector3(side * 1.226, 2.56, back - 11.72 + i * 0.49), Vector3(0.073, 2.71, 0.10), "trailer_paint")
	_doors(rig, parent, back + 0.03, 2.56, 2.68)
