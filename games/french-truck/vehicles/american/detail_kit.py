"""Own geometry kit for the American tractor bodies (Blender, +Y nose, +Z up, metres).

Every part is generated as plain vertex/face lists and appended to a buffer keyed
by (node group, material); nothing relies on bpy.ops, so a whole truck builds in a
few seconds.  Closed solids are checked for winding (signed volume) so that glTF
back-face culling never hides a face.  Helper shapes (rounded boxes, rings, lathes)
are adapted in spirit from AnyMachine hs.py (MIT, Apekshik Panigrahi).
"""
from collections import defaultdict
from math import atan2, cos, degrees, pi, radians, sin, sqrt

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

PALETTE = {
    "Steel": ((.052, .064, .078), .35, .59),
    "Dark": ((.020, .025, .031), .08, .61),
    "Chrome": ((.75, .79, .83), .68, .26),
    "Aluminium": ((.48, .54, .59), .53, .39),
    "Glass": ((.02, .05, .13), .30, .12),
    "head": ((.81, .83, .75), 0, .25),
    "brake": ((.51, .025, .020), 0, .28),
    "reverse": ((.73, .77, .77), 0, .28),
    "left": ((.91, .35, .025), 0, .28),
    "right": ((.91, .35, .025), 0, .28),
    "marker": ((.91, .35, .025), 0, .28),
}
LIGHTS = {"head", "brake", "reverse", "left", "right", "marker"}


def rrect(cx, cy, hx, hy, r, n=3, e=1):
    """Rounded rectangle outline (counter-clockwise): n points per corner arc, e segments per straight edge."""
    r = max(min(r, hx - 1e-4, hy - 1e-4), 1e-4)
    arcs = []
    for (px, py, a0) in ((hx - r, hy - r, 0), (-hx + r, hy - r, 90), (-hx + r, -hy + r, 180), (hx - r, -hy + r, 270)):
        arcs.append([(cx + px + r * cos(radians(a0 + 90 * k / n)), cy + py + r * sin(radians(a0 + 90 * k / n)))
                     for k in range(n + 1)])
    out = []
    for i, arc in enumerate(arcs):
        out.extend(arc)
        a, b = arc[-1], arcs[(i + 1) % 4][0]
        for j in range(1, e):
            t = j / e
            out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
    return out


def arc_pts(c, r, a0, a1, n):
    return [(c[0] + r * cos(radians(a0 + (a1 - a0) * k / n)), c[1] + r * sin(radians(a0 + (a1 - a0) * k / n)))
            for k in range(n + 1)]


def _volume(verts, faces):
    vol = 0.0
    o = verts[0]
    for f in faces:
        for i in range(1, len(f) - 1):
            a, b, c = verts[f[0]] - o, verts[f[i]] - o, verts[f[i + 1]] - o
            vol += a.dot(b.cross(c))
    return vol / 6


class Kit:
    def __init__(self, paint):
        self.buf = defaultdict(lambda: {"v": [], "f": [], "s": []})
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

    # ------------------------------------------------------------------ core
    def add(self, mat, verts, faces, smooth=True, solid=True):
        verts = [Vector(v) for v in verts]
        faces = [tuple(f) for f in faces]
        if solid and len(verts) > 3 and _volume(verts, faces) < 0:
            faces = [tuple(reversed(f)) for f in faces]
        key = (mat if mat in LIGHTS else self.group, mat)
        b = self.buf[key]
        base = len(b["v"])
        b["v"].extend(verts)
        for i, f in enumerate(faces):
            b["f"].append(tuple(base + j for j in f))
            b["s"].append(smooth[i] if isinstance(smooth, list) else bool(smooth and len(f) == 4))
        return self

    def tris(self):
        t = defaultdict(int)
        for (g, m), b in self.buf.items():
            t[g] += sum(len(f) - 2 for f in b["f"])
        return dict(t)

    # ------------------------------------------------------------ primitives
    def sweep(self, rings, mat, caps=(True, True), smooth=True, close=True):
        """Skin consecutive rings (equal vertex counts). Caps are n-gons."""
        n = len(rings[0])
        verts = [Vector(p) for r in rings for p in r]
        faces = []
        for i in range(len(rings) - 1):
            for j in range(n):
                k = (j + 1) % n
                if not close and k == 0:
                    continue
                faces.append((i * n + j, i * n + k, (i + 1) * n + k, (i + 1) * n + j))
        sm = [True] * len(faces)
        if close and caps[0]:
            faces.append(tuple(reversed(range(n))))
            sm.append(False)
        if close and caps[1]:
            faces.append(tuple(range((len(rings) - 1) * n, len(rings) * n)))
            sm.append(False)
        self.add(mat, verts, faces, sm if smooth else False, solid=close and all(caps))
        return self

    def box(self, loc, size, mat, r=0.0, rx=0, ry=0, rz=0, smooth=True):
        """Chamfered box centred on loc; rotation in degrees (Euler XYZ)."""
        sx, sy, sz = size
        r = min(r, min(sx, sy, sz) * .45)
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        for v in bm.verts:
            v.co.x *= sx
            v.co.y *= sy
            v.co.z *= sz
        if r > 1e-4:
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=r, segments=2 if r >= .025 else 1, affect="EDGES", profile=.5)
        m = Matrix.Translation(loc) @ Euler((radians(rx), radians(ry), radians(rz)), "XYZ").to_matrix().to_4x4()
        verts = [m @ v.co for v in bm.verts]
        index = {v: i for i, v in enumerate(bm.verts)}
        faces, sm = [], []
        for f in bm.faces:
            faces.append([index[v] for v in f.verts])
            nrm = f.normal
            axis = max(abs(nrm.x), abs(nrm.y), abs(nrm.z))
            sm.append(smooth and axis < .985)
        bm.free()
        self.add(mat, verts, faces, sm)
        return self

    def tube(self, p0, p1, r, mat, r1=None, seg=16, caps=(True, True)):
        p0, p1 = Vector(p0), Vector(p1)
        axis = (p1 - p0)
        axis.normalize()
        helper = Vector((0, 0, 1)) if abs(axis.z) < .95 else Vector((1, 0, 0))
        u = axis.cross(helper)
        u.normalize()
        v = axis.cross(u)
        r1 = r if r1 is None else r1
        rings = []
        for p, rad in ((p0, r), (p1, r1)):
            rings.append([p + (u * cos(2 * pi * i / seg) + v * sin(2 * pi * i / seg)) * rad for i in range(seg)])
        return self.sweep(rings, mat, caps)

    def lathe(self, pts, p0, p1, mat, seg=18):
        """Revolve [(radius, t)] (t in 0..1 along p0->p1) around the p0-p1 axis."""
        p0, p1 = Vector(p0), Vector(p1)
        axis = p1 - p0
        axis.normalize()
        helper = Vector((0, 0, 1)) if abs(axis.z) < .95 else Vector((1, 0, 0))
        u = axis.cross(helper)
        u.normalize()
        v = axis.cross(u)
        rings = []
        for rad, t in pts:
            c = p0 + (p1 - p0) * t
            rings.append([c + (u * cos(2 * pi * i / seg) + v * sin(2 * pi * i / seg)) * max(rad, 1e-4)
                          for i in range(seg)])
        return self.sweep(rings, mat, (pts[0][0] > 1e-3, pts[-1][0] > 1e-3))

    def path_tube(self, pts, r, mat, seg=6, caps=True):
        """Round tube along a polyline (parallel transported rings)."""
        pts = [Vector(p) for p in pts]
        rings = []
        prev_u = None
        for i, p in enumerate(pts):
            if i == 0:
                d = pts[1] - pts[0]
            elif i == len(pts) - 1:
                d = pts[-1] - pts[-2]
            else:
                d = pts[i + 1] - pts[i - 1]
            d.normalize()
            if prev_u is None:
                helper = Vector((0, 0, 1)) if abs(d.z) < .95 else Vector((1, 0, 0))
                u = d.cross(helper)
            else:
                u = prev_u - d * prev_u.dot(d)
            u.normalize()
            prev_u = u
            v = d.cross(u)
            rings.append([p + (u * cos(2 * pi * k / seg) + v * sin(2 * pi * k / seg)) * r for k in range(seg)])
        return self.sweep(rings, mat, (caps, caps))

    def surface(self, fn, nu, nv, mat, thick=(0, .012, 0), smooth=True):
        """Thick parametric patch: fn(u, v) -> point, u,v in 0..1."""
        t = Vector(thick)
        top = [[Vector(fn(i / nu, j / nv)) for j in range(nv + 1)] for i in range(nu + 1)]
        verts, faces = [], []
        w = nv + 1
        for layer in (0, 1):
            for i in range(nu + 1):
                for j in range(nv + 1):
                    verts.append(top[i][j] + t * layer)
        off = (nu + 1) * w
        for i in range(nu):
            for j in range(nv):
                faces.append((i * w + j, (i + 1) * w + j, (i + 1) * w + j + 1, i * w + j + 1))
                faces.append((off + i * w + j, off + i * w + j + 1, off + (i + 1) * w + j + 1, off + (i + 1) * w + j))
        for i in range(nu):
            faces.append((i * w, off + i * w, off + (i + 1) * w, (i + 1) * w))
            faces.append((i * w + nv, (i + 1) * w + nv, off + (i + 1) * w + nv, off + i * w + nv))
        for j in range(nv):
            faces.append((j, j + 1, off + j + 1, off + j))
            faces.append((nu * w + j, off + nu * w + j, off + nu * w + j + 1, nu * w + j + 1))
        self.add(mat, verts, faces, smooth and [True] * len(faces))
        return self

    def poly(self, pts, thick, mat, smooth=False):
        """Extrude a planar polygon of 3D points along the vector thick."""
        t = Vector(thick)
        n = len(pts)
        verts = [Vector(p) for p in pts] + [Vector(p) + t for p in pts]
        faces = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))]
        for i in range(n):
            j = (i + 1) % n
            faces.append((i, j, n + j, n + i))
        self.add(mat, verts, faces, smooth)
        return self

    # --------------------------------------------------------------- export
    def export(self, path):
        groups = defaultdict(list)
        for (g, m), b in self.buf.items():
            groups[g].append((m, b))
        names = list(self.materials)
        for g, items in groups.items():
            verts, faces, smooth, slot_faces, used = [], [], [], [], []
            for si, (m, b) in enumerate(items):
                base = len(verts)
                verts.extend(b["v"])
                for f, s_ in zip(b["f"], b["s"]):
                    faces.append(tuple(base + i for i in f))
                    smooth.append(s_)
                    slot_faces.append(si)
                used.append(m)
            mesh = bpy.data.meshes.new(g)
            mesh.from_pydata([tuple(v) for v in verts], [], faces)
            for m in used:
                mesh.materials.append(self.materials[m])
            for poly, si, s in zip(mesh.polygons, slot_faces, smooth):
                poly.material_index = si
                poly.use_smooth = bool(s)
            mesh.update()
            obj = bpy.data.objects.new("Luces_" + g if g in LIGHTS else g, mesh)
            bpy.context.collection.objects.link(obj)
        bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_texcoords=False,
                                  export_tangents=False, export_cameras=False, export_lights=False)
