"""Detalles semi-realistas compartidos por todos los estilos de casa (bpy, Z arriba, frente -Y, metros).

Se usa de dos maneras:
  * patch(style, ns): reemplaza ventanas/puertas/techos de los diez estilos originales por versiones
    con marco, vidrio, travesaños, alféizar, dintel, hileras de tejas, alero y canaleta;
  * funciones directas (window, door, garage_door, gable_roof, chimney, porch_columns...) para los
    estilos suburbanos nuevos (suburban.py).
"""
import math
import bpy
import bmesh
from mathutils import Matrix

_RZ = {"front": 0.0, "back": math.pi, "east": math.pi * 0.5, "west": -math.pi * 0.5}


def _link(col, name, bm, mat, loc, rot):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = loc
    obj.rotation_euler = rot
    obj.data.materials.append(mat)
    col.objects.link(obj)
    return obj


def bx(col, name, cx, cy, z0, sx, sy, sz, mat, rz=0.0):
    """Caja centrada en (cx, cy), base en z0, girada rz alrededor de Z."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Diagonal((sx, sy, sz, 1.0)))
    return _link(col, name, bm, mat, (cx, cy, z0 + sz * 0.5), (0.0, 0.0, rz))


def lbx(col, name, cx, cy, lx, ly, z0, sx, sy, sz, mat, rz):
    """Caja en coordenadas locales (lx, ly) de un muro orientado por rz alrededor de (cx, cy)."""
    c, s = math.cos(rz), math.sin(rz)
    return bx(col, name, cx + lx * c - ly * s, cy + lx * s + ly * c, z0, sx, sy, sz, mat, rz)


def shade(mat, k, name=None):
    """Variante de un material multiplicada por k (cacheada por nombre)."""
    name = name or f"{mat.name}_x{int(k * 100)}"
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    new = mat.copy()
    new.name = name
    if new.use_nodes:
        bsdf = new.node_tree.nodes.get("Principled BSDF")
        if bsdf:
            c = bsdf.inputs["Base Color"].default_value
            bsdf.inputs["Base Color"].default_value = (min(c[0] * k, 1), min(c[1] * k, 1), min(c[2] * k, 1), 1.0)
    return new


def tilt_box(col, name, cx, cy, z, rot_z, local, size, tilt, mat):
    """Caja inclinada en X (faldones). local=(lx,ly,lz) respecto a (cx,cy,z) girado rot_z."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Diagonal((size[0], size[1], size[2], 1.0)))
    m = Matrix.Translation(local) @ Matrix.Rotation(tilt, 4, 'X')
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)
    return _link(col, name, bm, mat, (cx, cy, z), (0.0, 0.0, rot_z))


# ----------------------------------------------------------------------------- techos
def roof_overlay(col, prefix, cx, cy, z_base, len_r, span, ridge_h, oh_eave, oh_gable, rot_z,
                 roof_mat, trim_mat, gutter_mat=None, tiles="rows", slab_t=0.22, slab_dz=0.10):
    """Hileras de tejas/canalones/tablas de frontón sobre un techo a dos aguas ya construido.
    Local: cumbrera a lo largo de X, faldones hacia -Y (frente) y +Y."""
    hs = span * 0.5
    pitch = math.atan2(ridge_h, hs)
    run = hs + oh_eave
    slope_l = run / math.cos(pitch)
    tot_x = len_r + oh_gable * 2.0
    dark = shade(roof_mat, 0.78)
    light = shade(roof_mat, 1.12)
    n = max(5, int(slope_l / 0.34))
    ch = slope_l / n
    off = slab_t * 0.5 - 0.005
    for sgn in (-1.0, 1.0):
        nrm = (0.0, sgn * math.sin(pitch), math.cos(pitch))
        for i in range(n):
            d = (i + 0.5) * ch
            yy = sgn * (run - d * math.cos(pitch))
            zz = ridge_h - abs(yy) * math.tan(pitch) + slab_dz
            t = 0.06
            # Las hileras suben un poco hacia la cumbrera: lectura de tejas solapadas.
            lift = off + t * 0.5
            loc = (0.0, yy + nrm[1] * lift, zz + nrm[2] * lift)
            m = dark if i % 3 == 1 else (light if i % 3 == 2 else roof_mat)
            tilt_box(col, f"{prefix}_Hilera", cx, cy, z_base, rot_z, loc,
                     (tot_x - 0.04, ch * 0.92, t), -sgn * pitch, m)
        if tiles == "ribs":
            cnt = max(6, int(tot_x / 0.34))
            for k in range(cnt):
                x = -tot_x * 0.5 + (k + 0.5) * tot_x / cnt
                yy = sgn * run * 0.5
                zz = ridge_h - abs(yy) * math.tan(pitch) + slab_dz
                lift = off + 0.09
                loc = (x, yy + nrm[1] * lift, zz + nrm[2] * lift)
                tilt_box(col, f"{prefix}_Canal", cx, cy, z_base, rot_z, loc,
                         (tot_x / cnt * 0.55, slope_l, 0.07), -sgn * pitch, dark if k % 2 else light)
        # Tabla de alero (fascia) y canaleta.
        ey = sgn * run
        ez = ridge_h - run * math.tan(pitch) + slab_dz
        bx_loc = (0.0, ey, ez - 0.10)
        tilt_box(col, f"{prefix}_Fascia", cx, cy, z_base, rot_z, bx_loc, (tot_x, 0.06, 0.20), 0.0, trim_mat)
        if gutter_mat is not None:
            tilt_box(col, f"{prefix}_Canaleta", cx, cy, z_base, rot_z,
                     (0.0, ey + sgn * 0.07, ez - 0.22), (tot_x - 0.05, 0.12, 0.11), 0.0, gutter_mat)
    # Tablas de frontón (barge boards) a lo largo de cada borde inclinado.
    for ex in (-1.0, 1.0):
        for sgn in (-1.0, 1.0):
            yy = sgn * run * 0.5
            zz = ridge_h - abs(yy) * math.tan(pitch) + slab_dz - 0.03
            tilt_box(col, f"{prefix}_Tabla", cx, cy, z_base, rot_z, (ex * (tot_x * 0.5 - 0.02), yy, zz),
                     (0.07, slope_l + 0.04, 0.24), -sgn * pitch, trim_mat)
    # Cumbrera: caballete sobresaliente.
    tilt_box(col, f"{prefix}_Caballete", cx, cy, z_base, rot_z, (0.0, 0.0, ridge_h + slab_dz + 0.17),
             (tot_x + 0.04, 0.36, 0.12), 0.0, trim_mat)


def gable_roof(col, prefix, cx, cy, z_base, len_r, span, ridge_h, oh_eave, oh_gable, rot_z,
               roof_mat, gable_mat, trim_mat, gutter_mat=None, tiles="rows", thick=0.22):
    """Techo a dos aguas completo (frontón + faldones + detalle). rot_z=0: cumbrera a lo largo de X."""
    hl, hs = len_r * 0.5, span * 0.5
    bm = bmesh.new()
    v = [bm.verts.new(p) for p in ((-hl, -hs, 0), (-hl, hs, 0), (-hl, 0, ridge_h),
                                   (hl, -hs, 0), (hl, hs, 0), (hl, 0, ridge_h))]
    bm.faces.new((v[0], v[2], v[1]))
    bm.faces.new((v[3], v[4], v[5]))
    bm.faces.new((v[0], v[3], v[5], v[2]))
    bm.faces.new((v[1], v[2], v[5], v[4]))
    bm.faces.new((v[0], v[1], v[4], v[3]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    _link(col, f"{prefix}_Hastial", bm, gable_mat, (cx, cy, z_base), (0.0, 0.0, rot_z))
    pitch = math.atan2(ridge_h, hs)
    run = hs + oh_eave
    slope_l = run / math.cos(pitch)
    mid_z = ridge_h - run * 0.5 * math.tan(pitch) + 0.10
    tot_x = len_r + oh_gable * 2.0
    for sgn in (-1.0, 1.0):
        tilt_box(col, f"{prefix}_Faldon", cx, cy, z_base, rot_z, (0.0, sgn * run * 0.5, mid_z),
                 (tot_x, slope_l, thick), -sgn * pitch, roof_mat)
    roof_overlay(col, prefix, cx, cy, z_base, len_r, span, ridge_h, oh_eave, oh_gable, rot_z,
                 roof_mat, trim_mat, gutter_mat, tiles, thick, 0.10)


def flat_roof(col, prefix, cx, cy, z_base, w, d, mat, trim_mat, oh=0.35, parapet=False):
    bx(col, f"{prefix}_Losa", cx, cy, z_base, w + oh * 2, d + oh * 2, 0.22, mat)
    bx(col, f"{prefix}_Canto", cx, cy, z_base - 0.12, w + oh * 2 + 0.04, d + oh * 2 + 0.04, 0.14, trim_mat)


# ----------------------------------------------------------------------------- vanos
def window(col, name, cx, cy, z_bot, w, h, facing, frame, glass, sill, shutter=None, cross=True,
           bars_x=1, lintel=True):
    """Ventana con marco, vidrio, travesaños, alféizar con ménsulas y dintel; contraventanas opcionales.
    (cx, cy): centro sobre el plano del muro; z_bot: borde inferior del vidrio."""
    rz = _RZ[facing]
    fw = 0.075
    P = lambda nm, lx, ly, z0, sx, sy, sz, m: lbx(col, f"{name}_{nm}", cx, cy, lx, ly, z0, sx, sy, sz, m, rz)
    P("Vidrio", 0, -0.02, z_bot, w, 0.05, h, glass)
    P("MarcoI", -(w * 0.5 + fw * 0.5 - 0.01), -0.05, z_bot - fw, fw, 0.15, h + 2 * fw, frame)
    P("MarcoD", (w * 0.5 + fw * 0.5 - 0.01), -0.05, z_bot - fw, fw, 0.15, h + 2 * fw, frame)
    P("MarcoB", 0, -0.05, z_bot - fw, w + 2 * fw - 0.02, 0.15, fw, frame)
    P("MarcoT", 0, -0.05, z_bot + h, w + 2 * fw - 0.02, 0.15, fw, frame)
    if cross:
        for k in range(1, bars_x + 1):
            P("Montante", -w * 0.5 + w * k / (bars_x + 1), -0.06, z_bot, 0.045, 0.09, h, frame)
        if h > 1.0:
            P("Travesano", 0, -0.06, z_bot + h * 0.5 - 0.02, w, 0.09, 0.045, frame)
    P("Alfeizar", 0, -0.14, z_bot - fw - 0.07, w + 0.30, 0.26, 0.07, sill)
    for sx in (-1, 1):
        P("Mensula", sx * (w * 0.5 - 0.02), -0.11, z_bot - fw - 0.20, 0.07, 0.14, 0.14, sill)
    if lintel:
        P("Dintel", 0, -0.10, z_bot + h + fw, w + 0.34, 0.20, 0.11, sill)
    if shutter is not None:
        sw = min(0.5, w * 0.45)
        for sx in (-1, 1):
            P("Contra", sx * (w * 0.5 + fw + sw * 0.5 + 0.02), -0.06, z_bot - fw, sw, 0.07, h + 2 * fw, shutter)
            for k in range(1, 5):
                P("ContraLama", sx * (w * 0.5 + fw + sw * 0.5 + 0.02), -0.105, z_bot - fw + (h + 2 * fw) * k / 5,
                  sw - 0.08, 0.03, 0.03, shade(shutter, 0.7))


def door(col, name, cx, cy, z_bot, w, h, facing, frame, leaf, trim, glass=None, knob=None, transom=False):
    """Puerta enmarcada con paneles, mirilla de vidrio superior, aldaba y umbral."""
    rz = _RZ[facing]
    P = lambda nm, lx, ly, z0, sx, sy, sz, m: lbx(col, f"{name}_{nm}", cx, cy, lx, ly, z0, sx, sy, sz, m, rz)
    P("Hoja", 0, -0.03, z_bot, w, 0.10, h, leaf)
    fw = 0.12
    P("JambaI", -(w * 0.5 + fw * 0.5), -0.06, z_bot, fw, 0.19, h + fw, frame)
    P("JambaD", (w * 0.5 + fw * 0.5), -0.06, z_bot, fw, 0.19, h + fw, frame)
    P("Cabecero", 0, -0.07, z_bot + h, w + 2 * fw, 0.22, fw + 0.04, frame)
    P("Umbral", 0, -0.12, z_bot, w + 2 * fw, 0.28, 0.05, trim)
    pm = shade(leaf, 0.82)
    pw = (w - 0.30) * 0.5
    z1 = z_bot + 0.18
    zt = z_bot + h - 0.18
    mid = z_bot + h * 0.52
    for sx in (-1, 1):
        P("PanelB", sx * (pw * 0.5 + 0.05), -0.095, z1, pw, 0.035, mid - z1 - 0.05, pm)
        if glass is None:
            P("PanelA", sx * (pw * 0.5 + 0.05), -0.095, mid + 0.05, pw, 0.035, zt - mid - 0.05, pm)
    if glass is not None:
        P("Mirilla", 0, -0.09, mid + 0.18, w - 0.28, 0.04, zt - mid - 0.18, glass)
    P("Aldaba", w * 0.5 - 0.14, -0.12, z_bot + h * 0.46, 0.07, 0.06, 0.07, knob or trim)
    if transom:
        P("Montera", 0, -0.04, z_bot + h + fw + 0.04, w + 2 * fw - 0.1, 0.06, 0.34, glass or leaf)


def garage_door(col, name, cx, cy, z_bot, w, h, facing, panel, frame, glass, rows=4, windows=True):
    rz = _RZ[facing]
    P = lambda nm, lx, ly, z0, sx, sy, sz, m: lbx(col, f"{name}_{nm}", cx, cy, lx, ly, z0, sx, sy, sz, m, rz)
    P("Hoja", 0, -0.05, z_bot, w, 0.10, h, panel)
    for k in range(1, rows):
        P("Junta", 0, -0.11, z_bot + h * k / rows - 0.02, w - 0.06, 0.03, 0.045, shade(panel, 0.65))
    if windows:
        top = z_bot + h * (rows - 1) / rows + 0.07
        nwin = max(2, int(w / 0.85))
        for k in range(nwin):
            x = -w * 0.5 + (k + 0.5) * w / nwin
            P("Vidrio", x, -0.11, top, w / nwin * 0.72, 0.03, h / rows - 0.2, glass)
    fw = 0.13
    P("JambaI", -(w * 0.5 + fw * 0.5), -0.06, z_bot, fw, 0.20, h + fw, frame)
    P("JambaD", (w * 0.5 + fw * 0.5), -0.06, z_bot, fw, 0.20, h + fw, frame)
    P("Cabecero", 0, -0.06, z_bot + h, w + 2 * fw, 0.20, fw, frame)


def chimney(col, name, cx, cy, z0, z1, w, d, body, cap, flue=None):
    bx(col, f"{name}_Fuste", cx, cy, z0, w, d, z1 - z0, body)
    for k in range(1, int((z1 - z0) / 0.45)):
        bx(col, f"{name}_Hilada", cx, cy, z0 + k * 0.45, w + 0.03, d + 0.03, 0.035, shade(body, 0.7))
    bx(col, f"{name}_Remate", cx, cy, z1, w + 0.22, d + 0.22, 0.14, cap)
    bx(col, f"{name}_Conducto", cx, cy, z1 + 0.14, w * 0.45, d * 0.45, 0.28, flue or shade(body, 0.55))


def porch_columns(col, name, xs, y, z0, z1, mat, base_mat=None, tapered=False, wide=0.22):
    for x in xs:
        if tapered and base_mat is not None:
            bx(col, f"{name}_Pilar", x, y, z0, wide * 2.2, wide * 2.2, 0.75, base_mat)
            bx(col, f"{name}_Poste", x, y, z0 + 0.75, wide * 1.3, wide * 1.3, z1 - z0 - 0.75, mat)
        else:
            bx(col, f"{name}_Base", x, y, z0, wide * 1.6, wide * 1.6, 0.14, mat)
            bx(col, f"{name}_Fuste", x, y, z0 + 0.14, wide, wide, z1 - z0 - 0.3, mat)
            bx(col, f"{name}_Capitel", x, y, z1 - 0.16, wide * 1.6, wide * 1.6, 0.16, mat)


def steps(col, name, cx, cy_front, z_top, w, mat, count=3, run=0.32):
    """Escalones frontales (hacia -Y) desde cy_front."""
    rise = z_top / count
    for k in range(count):
        bx(col, f"{name}_Peldano", cx, cy_front - run * (k + 0.5) + 0.02, 0.0, w, run, z_top - k * rise, mat)


# ----------------------------------------------------------------------------- parche para los 10 estilos originales
def _mk_roof_wrapper(orig, geom, cfg):
    """geom(args)->(cx,cy,z_base,len_r,span,ridge_h,oh_eave,oh_gable,rot_z, prefix); llama al original y añade detalle."""
    def wrapper(*a, **k):
        res = orig(*a, **k)
        col = a[0]
        g = geom(a, k)
        if g is not None:
            m = cfg["mats"]()
            roof_overlay(col, g["prefix"], g["cx"], g["cy"], g["z"], g["len"], g["span"], g["ridge"],
                         g["oh_e"], g["oh_g"], g["rot"], m["roof"], m["trim"], m["gutter"],
                         cfg.get("tiles", "rows"), g.get("t", 0.22), g.get("dz", 0.10))
        return res
    return wrapper


def patch(style, ns):
    """Sustituye ventanas/puertas y añade detalle de techos a los estilos 1-10 (ns = namespace del script)."""
    g = ns["setup_root_collection"].__globals__  # los globales vivos del script
    holder = {}

    def mats():
        return holder["m"]

    if style == 1:
        def win(col, name, cx, cy, cz, w, h, facing, m):
            window(col, name, cx, cy, cz - h * 0.5, w, h, facing, m["Moldura"], m["Vidrio_DiaNoche"], m["Moldura"],
                   shutter=m["PiedraOscura"] if facing == "front" and w < 1.6 else None)
        g["add_window"] = win
        def dr(col, name, cx, cy, z_bot, w, h, m, is_double=False):
            door(col, name, cx, cy, z_bot, w, h, "front", m["Moldura"], m["Madera"] if not is_double else m["MaderaOscura"],
                 m["Concreto"], glass=m["Vidrio_DiaNoche"], knob=m["OroBronce"] if "OroBronce" in m else m["Metal"], transom=True)
        g["add_door"] = dr
        orig = g["add_gable_roof"]
        def roof(col, prefix, cx, cy, z_base, wx, dy, rh, ohx, ohy, along_x, rm, gm):
            m = holder["m"]
            orig(col, prefix, cx, cy, z_base, wx, dy, rh, ohx, ohy, along_x, rm, gm)
            length = wx if along_x else dy
            span = dy if along_x else wx
            oh_r = ohx if along_x else ohy
            oh_e = ohy if along_x else ohx
            roof_overlay(col, prefix, cx, cy, z_base, length, span, rh, oh_e, oh_r, 0.0 if along_x else math.pi * .5,
                         rm, m["Moldura"], m["PiedraOscura"], "rows", 0.22, 0.10)
        g["add_gable_roof"] = roof
    elif style == 2:
        def win(col, name, cx, cy, z_bot, w, h, facing, m):
            window(col, name, cx, cy, z_bot, w, h, facing, m["Antracita"], m["VidrioArq"], m["HormigonBlanco"],
                   cross=w > 1.2, lintel=False)
        g["add_window"] = win
    elif style == 3:
        def win(col, name, cx, cy, cz, w, h, facing, m):
            window(col, name, cx, cy, cz - h * 0.5, w, h, facing, m["MaderaOscura"], m["VidrioCalido"], m["Tronco"],
                   shutter=m["Pino"] if facing == "front" and w < 1.5 else None)
        g["add_window"] = win
        orig = g["add_steep_roof"]
        def roof(col, prefix, cx, cy, z_base, wx, dy, rh, oe, og, ridge_y, rm, gm, m, with_truss=False):
            orig(col, prefix, cx, cy, z_base, wx, dy, rh, oe, og, ridge_y, rm, gm, m, with_truss)
            span = wx if ridge_y else dy
            length = dy if ridge_y else wx
            rz = (0.0 if ridge_y else math.pi * 0.5) + math.pi * 0.5
            roof_overlay(col, prefix, cx, cy, z_base, length, span, rh, oe, og, rz, rm, m["MaderaOscura"],
                         m["Hierro"], "rows", 0.24, 0.10)
        g["add_steep_roof"] = roof
    elif style == 4:
        def win(col, name, cx, cy, z_bot, w, h, facing, m):
            window(col, name, cx, cy, z_bot, w, h, facing, m["Acero"], m["CristalLoft"], m["Hormigon"],
                   cross=True, bars_x=2, lintel=True)
        g["add_window"] = win
    elif style == 6:
        def win(col, name, cx, cy, z_bot, w, h, facing, m):
            window(col, name, cx, cy, z_bot, w, h, facing, m["PiedraClara"], m["Ventana"], m["PiedraClara"],
                   cross=True, bars_x=1)
        g["add_window"] = win
        orig = g["add_gable_roof"]
        def roof(col, prefix, cx, cy, z_base, wx, dy, rh, oe, og, along_x, m):
            orig(col, prefix, cx, cy, z_base, wx, dy, rh, oe, og, along_x, m)
            length = wx if along_x else dy
            span = dy if along_x else wx
            roof_overlay(col, prefix, cx, cy, z_base, length, span, rh, oe, og, 0.0 if along_x else math.pi * .5,
                         m["Pizarra"], m["PiedraOscura"], m["Hierro"], "rows", 0.22, 0.08)
        g["add_gable_roof"] = roof
    elif style == 7:
        def win(col, name, cx, cy, z_bot, w, h, facing, m, shutters=True):
            window(col, name, cx, cy, z_bot, w, h, facing, m["Travertino"], m["Ventana"], m["Travertino"],
                   shutter=m["Contraventana"] if shutters and facing == "front" else None)
        g["add_window"] = win
        orig = g["add_gable_roof"]
        def roof(col, prefix, cx, cy, z_base, wx, dy, rh, oe, og, along_x, gm, m):
            orig(col, prefix, cx, cy, z_base, wx, dy, rh, oe, og, along_x, gm, m)
            length = wx if along_x else dy
            span = dy if along_x else wx
            roof_overlay(col, prefix, cx, cy, z_base, length, span, rh, oe, og, 0.0 if along_x else math.pi * .5,
                         m["Terracota"], m["Travertino"], m["TerracotaOsc"], "ribs", 0.20, 0.08)
        g["add_gable_roof"] = roof
    elif style == 10:
        def win(col, name, cx, cy, z_bot, w, h, facing, m):
            window(col, name, cx, cy, z_bot, w, h, facing, m["CremaMarfil"], m["Ventana"], m["CremaMarfil"],
                   shutter=m["Burdeos"] if facing == "front" and w < 1.4 else None)
        g["add_window"] = win
        orig = g["add_gable_roof"]
        def roof(col, prefix, cx, cy, z_base, w, d, rh, oe, og, along_x, gm, m):
            orig(col, prefix, cx, cy, z_base, w, d, rh, oe, og, along_x, gm, m)
            length = w if along_x else d
            span = d if along_x else w
            roof_overlay(col, prefix, cx, cy, z_base, length, span, rh, oe, og, 0.0 if along_x else math.pi * .5,
                         m["TechoPizarra"], m["CremaMarfil"], m["HierroForjado"], "rows", 0.18, 0.08)
        g["add_gable_roof"] = roof
    elif style == 9:
        orig = g["add_gable_roof"]
        def roof(col, prefix, cx, cy, z_base, w, d, rh, m):
            orig(col, prefix, cx, cy, z_base, w, d, rh, m)
            roof_overlay(col, prefix, cx, cy, z_base, w, d, rh, 0.48, 0.45, 0.0, m["TejaMadera"], m["RobleOsc"],
                         None, "rows", 0.18, 0.08)
        g["add_gable_roof"] = roof
    # el wrapper de techos necesita los materiales; los toma del dict que recibe en cada llamada
    holder["m"] = None
    return holder
