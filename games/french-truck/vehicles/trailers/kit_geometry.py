"""Small bmesh toolkit for the trailer and cargo builder.

Coordinates used by every call are GAME coordinates of the trailer node:
x = lateral, h = up, z = towards the rear, the kingpin is the origin.  They map to Blender as
(x, -z, h) (a proper rotation), so Blender +Y is the nose and the glTF exporter delivers them
unchanged to Godot.  Prisms, lathes and lofts are oriented analytically (outward normals), the
profile helpers are adapted from the ideas of AnyMachine (MIT, Apekshik Panigrahi).
"""
import math

import bmesh
import bpy
from mathutils import Matrix, Vector

AXES = {"z": (0, 1, 2), "x": (1, 2, 0), "h": (2, 0, 1)}  # (u, v, w) -> index in (x, h, z)


def srgb_to_linear(c):
    return tuple(((v + 0.055) / 1.055) ** 2.4 if v > 0.04045 else v / 12.92 for v in c)


def hexcolor(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def to_blender(p):
    return (p[0], -p[2], p[1])


def ell(rx, ry, n, cx=0.0, cy=0.0, phase=0.0):
    return [(cx + rx * math.cos(phase + math.tau * i / n), cy + ry * math.sin(phase + math.tau * i / n))
            for i in range(n)]


def rrect(w, h, r, n=3, cx=0.0, cy=0.0):
    """Rounded rectangle (CCW) with n arc segments per corner."""
    pts = []
    for (sx, sy, a0) in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)):
        ccx, ccy = cx + sx * (w / 2 - r), cy + sy * (h / 2 - r)
        for i in range(n + 1):
            a = math.radians(a0 + 90.0 * i / n)
            pts.append((ccx + r * math.cos(a), ccy + r * math.sin(a)))
    return pts


def area(poly):
    return 0.5 * sum(poly[i][0] * poly[(i + 1) % len(poly)][1] - poly[(i + 1) % len(poly)][0] * poly[i][1]
                     for i in range(len(poly)))


def ccw(poly):
    return list(poly) if area(poly) >= 0 else list(reversed(poly))


def offset_poly(poly, d):
    """Offset a CCW polygon outward by d (miter, clamped)."""
    n = len(poly)
    out = []
    for i in range(n):
        p0, p1, p2 = poly[i - 1], poly[i], poly[(i + 1) % n]
        e0 = (p1[0] - p0[0], p1[1] - p0[1])
        e1 = (p2[0] - p1[0], p2[1] - p1[1])
        l0 = math.hypot(*e0) or 1.0
        l1 = math.hypot(*e1) or 1.0
        n0 = (e0[1] / l0, -e0[0] / l0)
        n1 = (e1[1] / l1, -e1[0] / l1)
        mx, my = n0[0] + n1[0], n0[1] + n1[1]
        ml = math.hypot(mx, my) or 1.0
        mx, my = mx / ml, my / ml
        k = 1.0 / max(0.45, mx * n0[0] + my * n0[1])
        out.append((p1[0] + mx * d * k, p1[1] + my * d * k))
    return out


def offset_line(pts, d):
    """Offset an open polyline to its left by d."""
    out = []
    n = len(pts)
    for i in range(n):
        a = pts[max(i - 1, 0)]
        b = pts[min(i + 1, n - 1)]
        e = (b[0] - a[0], b[1] - a[1])
        l = math.hypot(*e) or 1.0
        out.append((pts[i][0] - e[1] / l * d, pts[i][1] + e[0] / l * d))
    return out


class Kit:
    def __init__(self, name, mats, colors=False):
        self.name = name
        self.mats = mats  # name -> bpy material
        self.slots = []
        self.bm = bmesh.new()
        self.colors = colors
        self.layer = self.bm.loops.layers.color.new("Col") if colors else None
        self.stack = [Matrix.Identity(4)]
        self.color = (1, 1, 1)
        self.remap = {}

    # --- transforms -----------------------------------------------------------------------
    def push(self, matrix):
        self.stack.append(self.stack[-1] @ matrix)

    def pop(self):
        self.stack.pop()

    def at(self, x=0.0, h=0.0, z=0.0, rx=0.0, ry=0.0, rz=0.0, scale=None):
        """Context-free helper returning a matrix: translate then rotate (degrees) about x/h/z."""
        m = Matrix.Translation((x, h, z))
        for ang, ax in ((ry, "Y"), (rx, "X"), (rz, "Z")):
            if ang:
                m = m @ Matrix.Rotation(math.radians(ang), 4, ax)
        if scale is not None:
            s = scale if isinstance(scale, (tuple, list)) else (scale, scale, scale)
            m = m @ Matrix.Diagonal((s[0], s[1], s[2], 1.0))
        return m

    def tp(self, p):
        v = self.stack[-1] @ Vector(p)
        return (v.x, v.y, v.z)

    # --- faces ------------------------------------------------------------------------------
    def _slot(self, mat):
        if mat not in self.slots:
            self.slots.append(mat)
            self.rawmesh_materials = getattr(self, "rawmesh_materials", [])
        return self.slots.index(mat)

    def verts(self, pts):
        return [self.bm.verts.new(to_blender(self.tp(p))) for p in pts]

    def face(self, mat, vs, smooth=False):
        mat = self.remap.get(mat, mat)
        seen = []
        for v in vs:
            if not seen or seen[-1] is not v:
                seen.append(v)
        if len(seen) > 1 and seen[0] is seen[-1]:
            seen.pop()
        if len(set(seen)) < 3:
            return None
        try:
            f = self.bm.faces.new(seen)
        except ValueError:
            return None
        f.material_index = self._slot(mat)
        f.smooth = smooth
        if self.layer is not None:
            col = srgb_to_linear(self.color) + (1.0,)
            for loop in f.loops:
                loop[self.layer] = col
        return f

    # --- primitives -------------------------------------------------------------------------
    def _map(self, axis, u, v, w):
        iu, iv, iw = AXES[axis]
        p = [0.0, 0.0, 0.0]
        p[iu], p[iv], p[iw] = u, v, w
        return tuple(p)

    def prism(self, poly, axis, lo, hi, mat, caps=(True, True), smooth=False):
        poly = ccw(poly)
        n = len(poly)
        a = self.verts([self._map(axis, u, v, lo) for u, v in poly])
        b = self.verts([self._map(axis, u, v, hi) for u, v in poly])
        for i in range(n):
            j = (i + 1) % n
            self.face(mat, [a[i], a[j], b[j], b[i]], smooth)
        if caps[0]:
            self.face(mat, list(reversed(self.verts([self._map(axis, u, v, lo) for u, v in poly]))))
        if caps[1]:
            self.face(mat, self.verts([self._map(axis, u, v, hi) for u, v in poly]))

    def ring(self, outer, inner, axis, lo, hi, mat):
        """Hollow prism between two CCW polygons with the same vertex count."""
        outer, inner = ccw(outer), ccw(inner)
        n = len(outer)
        ao = self.verts([self._map(axis, u, v, lo) for u, v in outer])
        bo = self.verts([self._map(axis, u, v, hi) for u, v in outer])
        ai = self.verts([self._map(axis, u, v, lo) for u, v in inner])
        bi = self.verts([self._map(axis, u, v, hi) for u, v in inner])
        for i in range(n):
            j = (i + 1) % n
            self.face(mat, [ao[i], ao[j], bo[j], bo[i]])
            self.face(mat, [ai[j], ai[i], bi[i], bi[j]])
        co = self.verts([self._map(axis, u, v, hi) for u, v in outer])
        ci = self.verts([self._map(axis, u, v, hi) for u, v in inner])
        do = self.verts([self._map(axis, u, v, lo) for u, v in outer])
        di = self.verts([self._map(axis, u, v, lo) for u, v in inner])
        for i in range(n):
            j = (i + 1) % n
            self.face(mat, [co[i], co[j], ci[j], ci[i]])
            self.face(mat, [do[j], do[i], di[i], di[j]])

    def box(self, c, s, mat, taper=None):
        x, h, z = c
        sx, sh, sz = s[0] / 2, s[1] / 2, s[2] / 2
        if taper is None:
            self.prism([(x - sx, h - sh), (x + sx, h - sh), (x + sx, h + sh), (x - sx, h + sh)],
                       "z", z - sz, z + sz, mat)
        else:  # taper = scale of the far (+z) end in x and h
            tx, th = taper
            a = [(-sx, -sh), (sx, -sh), (sx, sh), (-sx, sh)]
            self.loft([(z - sz, [(x + u, h + v) for u, v in a]),
                       (z + sz, [(x + u * tx, h + v * th) for u, v in a])], mat)

    def lathe(self, prof, axis, origin, seg, mat, sx=1.0, sy=1.0, smooth=True, phase=0.0):
        """Revolve prof [(t, r[, 's'])] (outward order, see module notes) about an axis line."""
        rings = []
        entries = []
        for p in prof:
            entries.append((p[0], p[1], len(p) > 2))
        # duplicate rings at sharp joints so the shading breaks there
        flat = []
        for t, r, sharp in entries:
            flat.append((t, r))
            if sharp:
                flat.append((t, r))
        ox, oh, oz = origin
        iu, iv, iw = AXES[axis]
        base = [ox, oh, oz]
        for t, r in flat:
            if r < 1e-9:
                p = list(base)
                p[iw] += t
                v = self.verts([tuple(p)])[0]
                rings.append([v] * seg)
            else:
                pts = []
                for k in range(seg):
                    a = phase + math.tau * k / seg
                    p = list(base)
                    p[iu] += r * math.cos(a) * sx
                    p[iv] += r * math.sin(a) * sy
                    p[iw] += t
                    pts.append(tuple(p))
                rings.append(self.verts(pts))
        # flat[] has duplicated sharp rings; faces connect ring i -> i+1 except across a duplicate pair
        idx = 0
        pair_skip = set()
        k = 0
        for t, r, sharp in entries:
            if sharp:
                pair_skip.add(k)  # ring k and k+1 are the same place
                k += 2
            else:
                k += 1
        for i in range(len(rings) - 1):
            if i in pair_skip:
                continue
            for j in range(seg):
                jn = (j + 1) % seg
                self.face(mat, [rings[i][j], rings[i][jn], rings[i + 1][jn], rings[i + 1][j]], smooth)

    def cyl(self, p0, p1, r, seg, mat, r1=None, cap=True, smooth=True):
        d = Vector(p1) - Vector(p0)
        length = d.length
        r1 = r if r1 is None else r1
        rot = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
        self.push(Matrix.Translation(p0) @ rot)
        if cap:
            prof = [(0, 0), (0, r, 1), (length, r1, 1), (length, 0)]
        else:
            prof = [(0, r), (length, r1)]
        self.lathe(prof, "z", (0, 0, 0), seg, mat, smooth=smooth)
        self.pop()

    def loft(self, sections, mat, axis="z", smooth=False, caps=(True, True)):
        """sections: [(w, [(u, v)...]) ...] CCW polygons with equal point count, w increasing."""
        secs = [(w, ccw(p)) for w, p in sections]
        verts = [self.verts([self._map(axis, u, v, w) for u, v in p]) for w, p in secs]
        n = len(secs[0][1])
        for s in range(len(secs) - 1):
            for i in range(n):
                j = (i + 1) % n
                self.face(mat, [verts[s][i], verts[s][j], verts[s + 1][j], verts[s + 1][i]], smooth)
        if caps[0]:
            w, p = secs[0]
            self.face(mat, list(reversed(self.verts([self._map(axis, u, v, w) for u, v in p]))))
        if caps[1]:
            w, p = secs[-1]
            self.face(mat, self.verts([self._map(axis, u, v, w) for u, v in p]))

    # --- output -----------------------------------------------------------------------------
    def tris(self):
        return sum(len(f.verts) - 2 for f in self.bm.faces)

    def to_object(self, collection):
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        for m in self.slots:
            mesh.materials.append(self.mats[m])
        if self.colors and len(mesh.color_attributes):
            mesh.color_attributes.active_color = mesh.color_attributes[0]
            mesh.color_attributes.render_color_index = 0
        obj = bpy.data.objects.new(self.name, mesh)
        collection.objects.link(obj)
        return obj
