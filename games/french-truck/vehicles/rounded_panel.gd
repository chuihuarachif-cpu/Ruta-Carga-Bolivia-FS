extends RefCounted
## A single-surface rounded shell panel. Small trim pieces use the engine's box.
static var cache: Dictionary = {}

static func mesh(size: Vector3) -> Mesh:
	if cache.has(size):
		return cache[size]
	var half := size * 0.5
	var r := minf(0.105, minf(half.x, minf(half.y, half.z)) * 0.6)
	var core := half - Vector3.ONE * r
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		var x := _cuts(half[u], r)
		var y := _cuts(half[v], r)
		for side in [-1, 1]:
			for i in range(x.size() - 1):
				for j in range(y.size() - 1):
					var a := Vector2(x[i], y[j])
					var b := Vector2(x[i + 1], y[j])
					var c := Vector2(x[i + 1], y[j + 1])
					var d := Vector2(x[i], y[j + 1])
					for corner in ([a, d, c, a, c, b] if side == 1 else [a, b, c, a, c, d]):
						var position := Vector3.ZERO
						position[axis] = side * half[axis]
						position[u] = corner.x
						position[v] = corner.y
						var center := position.clamp(-core, core)
						var normal := (position - center).normalized()
						builder.set_normal(normal)
						builder.add_vertex(center + normal * r)
	builder.index()
	var result := builder.commit()
	cache[size] = result
	return result

static func _cuts(half: float, radius: float) -> PackedFloat32Array:
	return PackedFloat32Array([-half, -half + radius * 0.36, -half + radius,
		half - radius, half - radius * 0.36, half])
