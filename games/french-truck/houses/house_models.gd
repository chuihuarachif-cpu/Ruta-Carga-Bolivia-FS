extends RefCounted
## Los diez índices originales se conservan; los estilos suburbanos se agregan al final.

const STYLES := [
	"Residencial clásica", "Moderna minimalista", "Cabaña alpina", "Loft industrial",
	"Japonesa tradicional", "Castillo medieval", "Villa mediterránea", "Futurista Sci-Fi",
	"Casa del árbol", "Mansión victoriana", "Rancho suburbano", "Colonial de dos plantas",
	"Bungaló artesano", "Suburbana moderna"]
const LEVELS := 5

static func path(style: int, level: int) -> String:
	return "res://games/french-truck/houses/models/house_%02d_%d.glb" % [style + 1, level]

static func scene(style: int, level: int) -> PackedScene:
	if style < 0 or style >= STYLES.size() or level < 1 or level > LEVELS:
		return null
	var resource_path := path(style, level)
	if not ResourceLoader.exists(resource_path, "PackedScene"):
		return null
	return load(resource_path) as PackedScene

static func bounds(model: Node3D) -> AABB:
	var merged := AABB()
	var model_from_world := model.global_transform.affine_inverse()
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.mesh == null:
			continue
		var box := (model_from_world * part.global_transform) * part.get_aabb()
		merged = merged.merge(box) if merged.has_volume() else box
	return merged
