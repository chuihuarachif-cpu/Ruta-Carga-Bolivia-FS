@tool
extends EditorScenePostImport
## Los GLB comparten acabados y guardan los tonos en COLOR_0.
## Se activa explícitamente el color de vértice también en el primer material.
func _post_import(scene: Node) -> Object:
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh
		if mesh == null:
			continue
		for index in mesh.get_surface_count():
			var mat := mesh.surface_get_material(index) as StandardMaterial3D
			if mat != null and mesh.surface_get_arrays(index)[Mesh.ARRAY_COLOR] != null:
				mat.vertex_color_use_as_albedo = true
	return scene
