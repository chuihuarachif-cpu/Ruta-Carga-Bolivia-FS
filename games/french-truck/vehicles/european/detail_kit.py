"""Geometry kit for the European cab-over tractors (Blender, +Y forward, +Z up).

Parts are accumulated per output group (one joined mesh per group, one surface
per material) so the exported GLB keeps the draw-call count low. Helper ideas
(chamfered boxes, lofts, pipes, smooth-by-angle shading) are adapted from
AnyMachine (MIT, Apekshik Panigrahi); the code here is written for this game.
"""
from math import acos, atan2, cos, radians, sin, sqrt

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

# name: (base colour, metallic, roughness)
PALETTE = {
    "Steel": ((.052, .064, .078), .35, .59),
    "Dark": ((.020, .025, .031), .08, .61),
    "Chrome": ((.75, .79, .83), .68, .26),
    "Aluminium": ((.48, .54, .59), .53, .39),
    "Glass": ((.008, .03, .09), .55, .05),
    "head": ((.81, .83, .75), 0, .25),
    "brake": ((.51, .025, .020), 0, .28),
    "reverse": ((.73, .77, .77), 0, .28),
    "left": ((.91, .35, .025), 0, .28),
    "right": ((.91, .35, .025), 0, .28),
    "marker": ((.91, .35, .025), 0, .28),
    "AmberLens": ((.91, .35, .025), 0, .28),
    "LampLens": ((.85, .87, .80), 0, .22),
}
LIGHTS = {"head", "brake", "reverse", "left", "right", "marker"}


class Kit:
    def __init__(self, paint):
        self.bms = {}
        self.slots = {}
        self.group = "Carroceria"
        self.materials = {}
        for name, (color, metal, rough) in (PALETTE | {"Paint": (paint, .26, .37)}).items():
            mat = bpy.data.materials.new(name)
            mat.use_nodes = True
            bsdf = mat.node_tree.nodes.get("Principled BSDF")
            bsdf.inputs["Base Color"].default_value = (*color, 1.0)
            bsdf.inputs["Metallic"].default_value = metal
            bsdf.inputs["Roughness"].default_value = rough
            self.materials[name] = mat
        self.tris = {}

    # ------------------------------------------------------------ plumbing
    def _target(self, material, group):
        name = group or (material if material in LIGHTS else self.group)
        if name not in self.bms:
            self.bms[name] = bmesh.new()
            self.slots[name] = []
        if material not in self.slots[name]:
            self.slots[name].append(material)
        return name, self.slots[name].index(material)

    def _merge(self, tmp, material, group, recalc=True):
        if recalc:
            bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
        name, index = self._target(material, group)
        for face in tmp.faces:
            face.material_index = index
            face.smooth = True
        mesh = bpy.data.meshes.new("tmp")
        tmp.to_mesh(mesh)
        tmp.free()
        self.bms[name].from_mesh(mesh)
        bpy.data.meshes.remove(mesh)

    # ----------------------------------------------------------- primitives
    def box(self, loc, size, material, bevel=0.0, rot=(0, 0, 0), group=None):
        tmp = bmesh.new()
        matrix = (Matrix.Translation(loc) @ Euler([radians(a) for a in rot], "XYZ").to_matrix().to_4x4()
                  @ Matrix.Diagonal((*size, 1.0)))
        verts = bmesh.ops.create_cube(tmp, size=1.0, matrix=matrix)["verts"]
        if bevel:
            width = min(bevel, .45*min(size))
            if width > .002:
                edges = {e for v in verts for e in v.link_edges}
                bmesh.ops.bevel(tmp, geom=list(verts)+list(edges), offset=width,
                                segments=2 if width >= .02 else 1, affect="EDGES", profile=.5)
        self._merge(tmp, material, group)

    def cyl(self, loc, radius, depth, material, axis="z", segments=16, radius2=None, group=None):
        """Cylinder or cone frustum (radius at -axis end, radius2 at +axis end)."""
        tmp = bmesh.new()
        rotation = {"z": (0, 0, 0), "y": (-90, 0, 0), "x": (0, 90, 0)}[axis]
        matrix = Matrix.Translation(loc) @ Euler([radians(a) for a in rotation], "XYZ").to_matrix().to_4x4()
        bmesh.ops.create_cone(tmp, cap_ends=True, cap_tris=False, segments=segments, radius1=radius,
                              radius2=radius if radius2 is None else radius2, depth=depth, matrix=matrix)
        self._merge(tmp, material, group)

    def prism(self, points, offset, material, group=None):
        """Closed solid: planar polygon (3D points) extruded by the offset vector."""
        tmp = bmesh.new()
        offset = Vector(offset)
        bottom = [tmp.verts.new(p) for p in points]
        top = [tmp.verts.new(Vector(p)+offset) for p in points]
        n = len(points)
        tmp.faces.new(bottom)
        tmp.faces.new(top[::-1])
        for i in range(n):
            j = (i+1) % n
            tmp.faces.new((bottom[i], bottom[j], top[j], top[i]))
        self._merge(tmp, material, group)

    def rings(self, rings, material, caps=True, group=None):
        tmp = bmesh.new()
        verts = [[tmp.verts.new(p) for p in ring] for ring in rings]
        n = len(rings[0])
        for a, b in zip(verts, verts[1:]):
            for i in range(n):
                j = (i+1) % n
                tmp.faces.new((a[i], a[j], b[j], b[i]))
        if caps:
            tmp.faces.new(verts[0])
            tmp.faces.new(verts[-1][::-1])
        self._merge(tmp, material, group)

    def sheet(self, grid, material, outward, group=None):
        """Open surface from a grid[i][j] of points, wound to face `outward`."""
        tmp = bmesh.new()
        verts = [[tmp.verts.new(p) for p in row] for row in grid]
        for i in range(len(grid)-1):
            for j in range(len(grid[0])-1):
                tmp.faces.new((verts[i][j], verts[i+1][j], verts[i+1][j+1], verts[i][j+1]))
        tmp.normal_update()
        flip = sum(f.normal.dot(Vector(outward)) for f in tmp.faces) < 0
        if flip:
            bmesh.ops.reverse_faces(tmp, faces=tmp.faces[:])
        self._merge(tmp, material, group, recalc=False)

    def tube_path(self, points, radius, material, segments=8, group=None):
        """Thin round arm following a polyline (mirror stalks, pipes)."""
        for a, b in zip(points, points[1:]):
            a, b = Vector(a), Vector(b)
            d = b-a
            tmp = bmesh.new()
            rot = d.to_track_quat("Z", "Y").to_matrix().to_4x4()
            bmesh.ops.create_cone(tmp, cap_ends=True, cap_tris=False, segments=segments, radius1=radius,
                                  radius2=radius, depth=d.length, matrix=Matrix.Translation((a+b)/2) @ rot)
            self._merge(tmp, material, group)

    # ------------------------------------------------------------- export
    def export(self, path):
        bpy.ops.object.select_all(action="DESELECT")
        objects = []
        for name, bm in self.bms.items():
            mesh = bpy.data.meshes.new(name)
            bm.to_mesh(mesh)
            bm.free()
            for mat in self.slots[name]:
                mesh.materials.append(self.materials[mat])
            obj = bpy.data.objects.new("Luces_" + name if name in LIGHTS else name, mesh)
            bpy.context.collection.objects.link(obj)
            obj.select_set(True)
            self.tris[obj.name] = sum(len(p.vertices)-2 for p in mesh.polygons)
            objects.append(obj)
        bpy.context.view_layer.objects.active = objects[0]
        bpy.ops.object.shade_smooth_by_angle(angle=radians(38))
        bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_texcoords=False,
                                  export_tangents=False, export_cameras=False, export_lights=False)
        return self.tris, [m for g in self.slots.values() for m in g]


# ---------------------------------------------------------------- outlines
def _fillet(prev, vert, nxt, radius, count):
    a = (Vector(prev)-Vector(vert))
    b = (Vector(nxt)-Vector(vert))
    la, lb = a.length, b.length
    a.normalize()
    b.normalize()
    cos_t = max(-.999, min(.999, a.dot(b)))
    theta = acos(cos_t)
    tangent = radius/max(.01, (sin(theta/2)/cos(theta/2)))
    tangent = min(tangent, .48*la, .48*lb)
    radius = tangent*sin(theta/2)/cos(theta/2)
    t1, t2 = Vector(vert)+a*tangent, Vector(vert)+b*tangent
    bis = (a+b)
    bis.normalize()
    centre = Vector(vert)+bis*(radius/max(.01, sin(theta/2)))
    v1, v2 = t1-centre, t2-centre
    angle = atan2(v1.x*v2.y-v1.y*v2.x, v1.dot(v2))
    base = atan2(v1.y, v1.x)
    r = v1.length
    out = []
    for i in range(count+1):
        s = base+angle*i/count
        out.append((centre.x+r*cos(s), centre.y+r*sin(s)))
    return out


def side_outline(points, inset=0.0):
    """Rounded polygon in the (y, z) plane. points = [(y, z, radius), ...] CCW
    (nose to the right). `inset` offsets every edge inwards, so rings of
    increasing inset round off the lateral edges of an extruded cab."""
    n = len(points)
    pts = [Vector((p[0], p[1])) for p in points]
    area = sum(pts[i].x*pts[(i+1) % n].y-pts[(i+1) % n].x*pts[i].y for i in range(n))
    sign = 1 if area > 0 else -1
    lines = []
    for i in range(n):
        a, b = pts[i], pts[(i+1) % n]
        d = (b-a).normalized()
        inward = Vector((-d.y, d.x))*sign
        lines.append((a+inward*inset, d))
    out = []
    for i in range(n):
        (p0, d0), (p1, d1) = lines[i-1], lines[i]
        cross = d0.x*d1.y-d0.y*d1.x
        if abs(cross) < 1e-6:
            corner = p1
        else:
            w = p1-p0
            corner = p0+d0*((w.x*d1.y-w.y*d1.x)/cross)
        out.append(corner)
    result = []
    for i in range(n):
        base_r = points[i][2]
        radius = max(base_r-inset, .004)
        count = 1 if base_r < .02 else (3 if base_r < .08 else 5)
        result += _fillet(out[i-1], out[i], out[(i+1) % n], radius, count)
    return result


def extruded_shell(kit, points, half_width, edge_radius, material, steps=4, taper=0.0, base=1.10, height=2.8):
    """Cab body: the side silhouette swept across the width, edges rounded."""
    rings = []
    angles = [(90.0*k/steps) for k in range(steps+1)]
    sections = []
    for deg in angles:                       # left cap -> start of flat top
        t = radians(deg)
        sections.append((-(half_width-edge_radius+edge_radius*sin(t)), edge_radius*(1-cos(t))))
    for deg in reversed(angles):
        t = radians(deg)
        sections.append(((half_width-edge_radius+edge_radius*sin(t)), edge_radius*(1-cos(t))))
    for x, inset in sections:
        rings.append([(x*(1-taper*max(0.0, min(1.0, (z-base)/height))), y, z) for y, z in side_outline(points, inset)])
    kit.rings(rings, material)


def polyline_y(points, z):
    """y of a (y, z) polyline at height z (points ordered by z ascending)."""
    for (y0, z0), (y1, z1) in zip(points, points[1:]):
        if z0 <= z <= z1:
            return y0+(y1-y0)*(z-z0)/(z1-z0)
    return points[-1][0] if z > points[-1][1] else points[0][0]


def lerp(a, b, t):
    return a+(b-a)*t


def arch_ring(kit, side, axle, inner, outer, material, radius=.603, lip=.07, centre_z=.527, steps=14):
    """Wheel arch flare: half ring around the tyre with a rolled lip."""
    rings = []
    for i in range(steps+1):
        a = 3.14159265*i/steps
        y = axle+radius*cos(a)
        z = centre_z+radius*sin(a)
        ry = axle+(radius+lip)*cos(a)
        rz = centre_z+(radius+lip)*sin(a)
        rings.append([(side*inner, y, z), (side*outer, y, z), (side*outer, ry, rz), (side*inner, ry, rz)])
    kit.rings(rings, material, caps=True)
