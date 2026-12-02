"""Shared Blender geometry and material batching for the truck models."""
from collections import defaultdict
from math import radians

import bmesh
import bpy

PALETTE = {
    "Steel": ((.052, .064, .078), .35, .59),
    "Dark": ((.020, .025, .031), .08, .61),
    "Chrome": ((.75, .79, .83), .68, .26),
    "Aluminium": ((.48, .54, .59), .53, .39),
    "Glass": ((.012, .025, .042), .12, .29),
    "head": ((.81, .83, .75), 0, .25),
    "brake": ((.51, .025, .020), 0, .28),
    "reverse": ((.73, .77, .77), 0, .28),
    "left": ((.91, .35, .025), 0, .28),
    "right": ((.91, .35, .025), 0, .28),
    "marker": ((.91, .35, .025), 0, .28),
}
LIGHTS = {"head", "brake", "reverse", "left", "right", "marker"}


class Tractor:
    def __init__(self, paint):
        self.groups = defaultdict(list)
        self.materials = {}
        self.body_group = "Carroceria"
        for name, (color, metal, rough) in (PALETTE | {"Paint": (paint, .26, .37)}).items():
            mat = bpy.data.materials.new(name)
            mat.use_nodes = True
            bsdf = mat.node_tree.nodes.get("Principled BSDF")
            bsdf.inputs["Base Color"].default_value = (*color, 1.0)
            bsdf.inputs["Metallic"].default_value = metal
            bsdf.inputs["Roughness"].default_value = rough
            self.materials[name] = mat

    def finish(self, obj, material, bevel=0):
        obj.data.materials.append(self.materials[material])
        self.groups[material if material in LIGHTS else self.body_group].append(obj)
        if bevel:
            bpy.context.view_layer.objects.active = obj
            edge = obj.modifiers.new("Bordes", "BEVEL")
            edge.width = bevel
            edge.segments = 2
            edge.limit_method = "ANGLE"
            edge.harden_normals = True
            bpy.ops.object.modifier_apply(modifier=edge.name)

    def box(self, loc, size, material, bevel=0, tilt=0, yaw=0):
        bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=(radians(tilt), 0, radians(yaw)))
        obj = bpy.context.object
        obj.scale = size
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        self.finish(obj, material, bevel)
        return obj

    def tube(self, loc, radius, depth, material, tilt=0, lean=0, vertices=20):
        bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth,
                                           location=loc, rotation=(radians(tilt), radians(lean), 0))
        obj = bpy.context.object
        for polygon in obj.data.polygons:
            polygon.use_smooth = len(polygon.vertices) == 4
        self.finish(obj, material)

    def mesh(self, vertices, faces, material, bevel=0):
        mesh = bpy.data.meshes.new(material)
        mesh.from_pydata(vertices, [], faces)
        mesh.update()
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(mesh)
        bm.free()
        obj = bpy.data.objects.new(material, mesh)
        bpy.context.collection.objects.link(obj)
        self.finish(obj, material, bevel)
        return obj

    def loft(self, sections, material, bevel):
        rings = []
        for y, floor, roof, base_w, upper_w in sections:
            r = min(.13, (roof - floor) * .24)
            rings.append([(-base_w+r, y, floor), (base_w-r, y, floor),
                          (base_w, y, floor+r), (upper_w, y, roof-r),
                          (upper_w-r, y, roof), (-upper_w+r, y, roof),
                          (-upper_w, y, roof-r), (-base_w, y, floor+r)])
        return self.join_rings(rings, material, bevel)

    def join_rings(self, rings, material, bevel):
        sides = len(rings[0])
        faces = [tuple(range(sides))]
        for start in range(0, (len(rings)-1) * sides, sides):
            for i in range(sides):
                j = (i+1) % sides
                faces.append((start+i, start+j, start+sides+j, start+sides+i))
        faces.append(tuple(range((len(rings)-1) * sides, len(rings) * sides)))
        return self.mesh([v for ring in rings for v in ring], faces, material, bevel)

    def panel(self, corners, thickness, material, bevel=0):
        # The front face follows its slope. Keep grille and glass clear of the shell.
        self.join_rings([[(x, y-thickness, z) for x, y, z in corners], corners], material, bevel)

    def side_panel(self, side, corners, material):
        self.join_rings([[(side*(x-.026), y, z) for x, y, z in corners],
                         [(side*x, y, z) for x, y, z in corners]], material, .012)

    def export(self, path):
        for name, parts in self.groups.items():
            bpy.ops.object.select_all(action="DESELECT")
            for obj in parts:
                obj.select_set(True)
            bpy.context.view_layer.objects.active = parts[0]
            if len(parts) > 1:
                bpy.ops.object.join()
            obj = bpy.context.object
            obj.name = "Luces_" + name if name in LIGHTS else name
            bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_texcoords=False,
                                  export_tangents=False, export_cameras=False, export_lights=False)

    def hollow(self, part):
        # Inward wall thickness around the empty cab volume.
        bpy.context.view_layer.objects.active = part
        shell = part.modifiers.new("EspesorCabina", "SOLIDIFY")
        shell.thickness = .036
        shell.offset = -1.0
        shell.use_even_offset = True
        bpy.ops.object.modifier_apply(modifier=shell.name)

    def cabin_variants(self, build):
        for sleeper, name in ((True, "CabinaDormitorio"), (False, "CabinaCorta")):
            self.body_group = name
            build(sleeper)
        self.body_group = "Carroceria"
