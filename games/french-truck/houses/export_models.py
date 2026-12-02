"""Export original modular houses, one self-contained GLB per style and level.
Run from any directory: blender -b --python games/french-truck/houses/export_models.py
No Android export. Blender 3.6+/4.x.
"""
from pathlib import Path
import runpy
import sys
import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent / "source"))
import detail

ROOT = Path(__file__).resolve().parent
OUT = ROOT / "models"
OUT.mkdir(exist_ok=True)
ONLY = [int(a) for a in sys.argv[sys.argv.index('--') + 1:]] if '--' in sys.argv else []
for style in range(1, 15):
    if ONLY and style not in ONLY:
        continue
    source = ROOT / "source" / (f"house_{style:02d}.py" if style <= 10 else "suburban.py")
    for level in range(1, 6):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        ns = runpy.run_path(str(source))
        holder = detail.patch(style, ns) if style <= 10 else {}
        parent = ns["setup_root_collection"]()
        mats = ns["create_materials"]()
        holder["m"] = mats
        col = bpy.data.collections.new(f"Casa{style:02d}_Nivel{level}")
        parent.children.link(col)
        ns[f"build_level_{level}"](col, mats) if style <= 10 else ns["build"](col, mats, style, level)
        bpy.context.view_layer.update()
        bpy.ops.object.select_all(action="DESELECT")
        meshes = [o for o in col.all_objects if o.type == "MESH"]
        if not meshes:
            raise RuntimeError(f"No meshes: {style}/{level}")
        for obj in meshes:
            obj.hide_set(False)
            obj.hide_viewport = False
            obj.select_set(True)
        bpy.context.view_layer.objects.active = meshes[0]
        # Merge the static geometry; GLTF retains the material groups.
        if len(meshes) > 1:
            bpy.ops.object.join()
        # Consolidar tonos en colores de vértice y conservar categorías de acabado.
        # Cada categoría se convierte en una sola superficie al importar en Godot.
        mesh = bpy.context.view_layer.objects.active.data
        original = list(mesh.materials)
        colors = mesh.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="CORNER")
        groups = {}
        assignments = []
        for mat in original:
            bsdf = mat.node_tree.nodes.get("Principled BSDF") if mat and mat.use_nodes else None
            color = tuple(bsdf.inputs["Base Color"].default_value) if bsdf else tuple(mat.diffuse_color)
            metallic = bsdf.inputs["Metallic"].default_value if bsdf else 0.0
            roughness = bsdf.inputs["Roughness"].default_value if bsdf else 0.8
            key = (metallic > 0.3, roughness < 0.35, color[3] < 0.99)
            if key not in groups:
                merged = bpy.data.materials.new("Acabado_%d" % len(groups))
                merged.use_nodes = True
                shader = merged.node_tree.nodes.get("Principled BSDF")
                attribute = merged.node_tree.nodes.new("ShaderNodeVertexColor")
                attribute.layer_name = "Color"
                merged.node_tree.links.new(attribute.outputs["Color"], shader.inputs["Base Color"])
                shader.inputs["Metallic"].default_value = 0.5 if key[0] else 0.0
                shader.inputs["Roughness"].default_value = 0.25 if key[1] else 0.85
                groups[key] = (len(groups), merged)
            assignments.append((groups[key][0], color))
        face_groups = []
        for poly in mesh.polygons:
            index, color = assignments[poly.material_index]
            face_groups.append(index)
            for loop in poly.loop_indices:
                colors.data[loop].color = color
        mesh.materials.clear()
        for _, merged in groups.values():
            mesh.materials.append(merged)
        for poly, index in zip(mesh.polygons, face_groups):
            poly.material_index = index
        result = bpy.ops.export_scene.gltf(
            filepath=str(OUT / f"house_{style:02d}_{level}.glb"),
            export_format="GLB", use_selection=True, export_yup=True,
            export_animations=False,
        )
        if "FINISHED" not in result:
            raise RuntimeError(f"Export failed: {style}/{level}")
print("70 modular house assets exported.")
