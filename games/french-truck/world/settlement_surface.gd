extends RefCounted
## Road geometry shared by urban and rural settlements along the national corridor.

static var materials: Dictionary = {}

static func height(route, offset: float, lateral: float) -> float:
	var shoulder: float = route.elevation(offset) + 0.026
	var pavement: float = route.scenery_height(offset, lateral) + 0.074
	return lerpf(shoulder, pavement, smoothstep(5.2, 12.0, absf(lateral)))

## Búfer de vértices de la superficie: arrays planos (sin SurfaceTool por vértice).
class Buffer extends RefCounted:
	var vertices := PackedVector3Array()

static func strip(route, buffer: Buffer, left: float, right: float, s0: float, s1: float,
		side: float, page_start: float, page_end: float, lift := 0.0) -> void:
	s0 = maxf(s0, page_start)
	s1 = minf(s1, page_end)
	if right <= left or s1 <= s0:
		return
	var span_x := ceili((right - left) / (5.0 if left < 13.5 else 11.0))
	var span_s := ceili((s1 - s0) / 8.0)
	var previous := PackedVector3Array()
	var verts := buffer.vertices
	for j in span_s + 1:
		var offset := lerpf(s0, s1, float(j) / span_s)
		var shoulder: float = route.elevation(offset) + 0.026
		var current := PackedVector3Array()
		for i in span_x + 1:
			var x := side * lerpf(left, right, float(i) / span_x)
			var point: Vector3 = route.land_point(offset, x)
			var pavement: float = route.scenery_height(offset, x) + 0.074
			point.y = lerpf(shoulder, pavement, smoothstep(5.2, 12.0, absf(x))) + lift
			current.append(point)
		if j > 0:
			for i in span_x:
				var tl := previous[i]
				var tr := previous[i + 1]
				var bl := current[i]
				var br := current[i + 1]
				if side > 0.0:
					verts.append_array(PackedVector3Array([tl, bl, br, tl, br, tr]))
				else:
					verts.append_array(PackedVector3Array([tl, tr, br, tl, br, bl]))
		previous = current

static func material(tone: Color) -> Material:
	if not materials.has(tone):
		var shared := StandardMaterial3D.new()
		shared.albedo_color = tone
		shared.roughness = 0.93
		materials[tone] = shared
	return materials[tone]

static func surface() -> Buffer:
	return Buffer.new()

static func emit(parent: Node3D, buffer: Buffer, title: String, shared: Material) -> void:
	if buffer.vertices.is_empty():
		return
	var normals := PackedVector3Array()
	normals.resize(buffer.vertices.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = buffer.vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	var geometry := ArrayMesh.new()
	geometry.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var model := MeshInstance3D.new()
	model.name = title
	model.mesh = geometry
	model.material_override = shared
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(model)
