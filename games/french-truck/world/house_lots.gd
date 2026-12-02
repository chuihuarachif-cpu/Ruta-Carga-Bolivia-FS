extends RefCounted
## Casas de suburbio de los GLB de houses/ para las manzanas de las ciudades.
## Cada estilo se extrae una sola vez: todas las superficies se funden en UNA malla con colores de vértice
## (un material compartido), sin el césped base ni la cerca del lote del GLB, que el trazado de la ciudad pone
## por su cuenta. Las casas de un estilo en un lote de manzanas se dibujan con un único MultiMesh.
## Los GLB miran hacia +z y quedan centrados en su lote; el rastro del camino de entrada se conserva.
const HouseModels = preload("res://games/french-truck/houses/house_models.gd")

## Estilos (numeración de archivo, 1-14): suburbanos y unos pocos originales que encajan.
const SUBURBAN := [11, 12, 13, 14]
const FITTING := [1, 3, 10]
const LEVEL := 2
## Metros desde el borde del lote hasta el frente del modelo (el camino de entrada llega a la cerca).
const FRONT_MARGIN := 0.6
const LOW := 0.13

static var _models: Dictionary = {}
static var _material: StandardMaterial3D
## Huella de la última casa colocada en coordenadas locales del lote (x, z): para despejar árboles.
static var last_footprint := Rect2()

static func material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.roughness = 0.85
		_material.metallic_specular = 0.25
		_material.resource_name = "CasaSuburbio"
	return _material

## Escoge los dos estilos de una hilera de manzanas: casi siempre suburbanos, a veces un original.
static func pick_styles(rng: RandomNumberGenerator) -> Array[int]:
	var pool: Array = SUBURBAN.duplicate()
	var styles: Array[int] = []
	for i in 2:
		var index := rng.randi_range(0, pool.size() - 1)
		styles.append(pool[index])
		pool.remove_at(index)
	if rng.randf() < 0.3:
		styles[1] = FITTING[rng.randi_range(0, FITTING.size() - 1)]
	return styles

## Extrae todos los estilos de una vez (al montar el corredor) para que el trazado por sectores no pague el primero.
static func warm() -> void:
	for style: int in SUBURBAN + FITTING:
		model(style)

## Datos del estilo: mesh, size (huella), cx, front (z del frente del lote del GLB), back, height, gaps (huecos de cerca en x).
static func model(style: int) -> Dictionary:
	if _models.has(style):
		return _models[style]
	_models[style] = _extract(style)
	return _models[style]

static func _extract(style: int) -> Dictionary:
	var packed := HouseModels.scene(style - 1, LEVEL)
	if packed == null:
		return {}
	var root_node := packed.instantiate() as Node3D
	var pos := PackedVector3Array()
	var nor := PackedVector3Array()
	var col := PackedColorArray()
	for node in root_node.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.mesh == null:
			continue
		var xf := Transform3D.IDENTITY
		var up: Node = part
		while up != null and up != root_node:
			xf = (up as Node3D).transform * xf
			up = up.get_parent()
		xf = root_node.transform * xf
		for s in part.mesh.get_surface_count():
			var arrays := part.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var c: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for i in idx:
				pos.append(xf * v[i])
				nor.append(xf.basis * n[i])
				col.append(c[i])
	root_node.free()
	var count := pos.size() / 3
	# Extensión del lote del GLB: caras bajas (base y césped).
	var base := Vector2.ZERO
	for t in count:
		var a := pos[t * 3]
		var b := pos[t * 3 + 1]
		var c := pos[t * 3 + 2]
		if maxf(a.y, maxf(b.y, c.y)) <= LOW:
			base.x = maxf(base.x, maxf(absf(a.x), maxf(absf(b.x), absf(c.x))))
			base.y = maxf(base.y, maxf(absf(a.z), maxf(absf(b.z), absf(c.z))))
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var footprint := AABB()
	var started := false
	var height := 0.0
	var front := base.y - 0.25
	var gap_spans: Array[Vector2] = []
	for t in count:
		var a := pos[t * 3]
		var b := pos[t * 3 + 1]
		var c := pos[t * 3 + 2]
		var top := maxf(a.y, maxf(b.y, c.y))
		var box := AABB(a, Vector3.ZERO).expand(b).expand(c)
		if top <= LOW and (box.size.x >= base.x * 1.2 or box.size.z >= base.y * 1.2):
			continue
		if top <= 2.2:
			var edge_x := absf(a.x) >= base.x - 0.9 and absf(b.x) >= base.x - 0.9 and absf(c.x) >= base.x - 0.9
			var edge_z := absf(a.z) >= base.y - 0.9 and absf(b.z) >= base.y - 0.9 and absf(c.z) >= base.y - 0.9
			if edge_x or edge_z:
				continue
		verts.append(a)
		verts.append(b)
		verts.append(c)
		normals.append_array(nor.slice(t * 3, t * 3 + 3))
		colors.append_array(col.slice(t * 3, t * 3 + 3))
		if top <= LOW:
			if box.end.z >= front - 1.5 and box.size.x > 0.3:
				gap_spans.append(Vector2(box.position.x, box.end.x))
			continue
		footprint = footprint.merge(box) if started else box
		started = true
		height = maxf(height, box.end.y)
	if not started:
		return {}
	var mesh := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	for i in normals.size():
		normals[i] = normals[i].normalized()
	arrays[Mesh.ARRAY_NORMAL] = normals
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material())
	gap_spans.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var gaps: Array[Vector2] = []
	for span in gap_spans:
		if not gaps.is_empty() and span.x <= gaps[-1].y + 0.3:
			gaps[-1].y = maxf(gaps[-1].y, span.y)
		else:
			gaps.append(span)
	return {"mesh": mesh, "footprint": footprint, "front": front, "height": height, "gaps": gaps}

## Coloca una casa en el lote: devuelve pose, huecos de cerca en x local del lote y huella. Vacío si el estilo falta.
## `at` = centro del lote (césped), `basis` con el frente del lote hacia -z.
static func place(style: int, at: Vector3, basis: Basis, lot_w: float, lot_d: float) -> Dictionary:
	var data := model(style)
	if data.is_empty():
		return {}
	var foot: AABB = data.footprint
	var depth: float = data.front - foot.position.z
	var s := minf(1.0, minf((lot_w - 1.2) / foot.size.x, (lot_d - FRONT_MARGIN - 4.0 - 0.8) / depth))
	s = maxf(s, 0.55)
	var cx := foot.position.x + foot.size.x * 0.5
	var front_z := -lot_d * 0.5 + FRONT_MARGIN
	var origin_local := Vector3(s * cx, -0.02, front_z + s * data.front)
	var pose := Transform3D(basis * Basis(Vector3.UP, PI).scaled(Vector3(s, s, s)), at + basis * origin_local)
	var gaps: Array[Vector2] = []
	for g: Vector2 in data.gaps:
		gaps.append(Vector2(-(g.y - cx) * s, -(g.x - cx) * s))
	var x0 := -foot.size.x * 0.5 * s
	# Huella en z local: del frente del lote hacia atrás.
	last_footprint = Rect2(x0, front_z + s * (data.front - foot.end.z), foot.size.x * s, s * foot.size.z)
	return {"pose": pose, "gaps": gaps, "scale": s, "size": foot.size * s}
