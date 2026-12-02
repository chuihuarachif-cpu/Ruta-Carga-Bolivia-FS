extends RefCounted
## Regional silhouettes share the same instanced primitives as nearby buildings.

const LEAF := [Color("4a8a32"), Color("3f7a38"), Color("3d8540")]
const BARK := Color("674e35")

static func tree(batch, at: Vector3, height: float, profile: int, seed_value: int) -> void:
	var turn := float(posmod(seed_value, 37)) * 0.1698
	var kind := "conifera" if profile == 1 else ("palmera" if profile == 2 else "latifoliado")
	batch.add("tree_" + kind, Transform3D(Basis(Vector3.UP, turn).scaled_local(Vector3(height, height, height)), at), Color.WHITE)

static func _stem(batch, start: Vector3, finish: Vector3, width: float) -> void:
	var axis := finish - start
	var basis := Basis.looking_at(axis.normalized(), Vector3.FORWARD).rotated(axis.normalized(), 0.7)
	basis = Basis(basis.x, axis.normalized(), basis.x.cross(axis.normalized()).normalized())
	batch.add("cylinder", Transform3D(basis.scaled_local(Vector3(width, axis.length() + 0.05, width)),
		(start + finish) * 0.5), BARK)

static func _frond(batch, start: Vector3, finish: Vector3, width: float, tone: Color) -> void:
	var offset := finish - start
	var basis := Basis.looking_at(offset.normalized())
	batch.box((start + finish) * 0.5, Vector3(width, width * 0.29, offset.length() + 0.02), tone, basis)
