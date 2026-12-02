# ==============================================================================
# CASA MODULAR 3D - ESTILO 05: CASA JAPONESA TRADICIONAL (RYOKAN & PAGODA ZEN)
# 5 Niveles Evolutivos | Script ejecutable para Blender 3.6+ y Blender 4.x
# Escala real: 1 unidad = 1 metro | Z arriba | Frente hacia -Y | Conector en +X
# NO borra otros objetos ni colecciones existentes (solo reemplaza Estilo 05)
# Por defecto deja visible Casa05_Nivel1 y oculta Casa05_Nivel2..Casa05_Nivel5
# ==============================================================================
import bpy
import bmesh
import math
from mathutils import Matrix

ROOT_COLLECTION = "Casa_Estilo05_JaponesaTradicional"


def remove_collection_recursive(col):
    for child in list(col.children):
        remove_collection_recursive(child)
    for obj in list(col.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.collections.remove(col)


def setup_root_collection():
    if ROOT_COLLECTION in bpy.data.collections:
        remove_collection_recursive(bpy.data.collections[ROOT_COLLECTION])
    root = bpy.data.collections.new(ROOT_COLLECTION)
    bpy.context.scene.collection.children.link(root)
    return root


def get_or_create_mat(name, rgba, roughness=0.84, metallic=0.0, emission_rgba=None, emission_strength=0.0, alpha=1.0):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Metallic"].default_value = metallic
        if alpha < 1.0 and "Alpha" in bsdf.inputs:
            bsdf.inputs["Alpha"].default_value = alpha
            if hasattr(mat, "blend_method"):
                mat.blend_method = 'BLEND'
        if emission_rgba is not None and emission_strength > 0.0:
            # Compatible automaticamente con Blender 3.6 ("Emission") y Blender 4.x ("Emission Color")
            if "Emission Color" in bsdf.inputs:
                bsdf.inputs["Emission Color"].default_value = emission_rgba
            elif "Emission" in bsdf.inputs:
                bsdf.inputs["Emission"].default_value = emission_rgba
            if "Emission Strength" in bsdf.inputs:
                bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def create_materials():
    return {
        "Shikkui":     get_or_create_mat("C05_YesoShikkui",    (0.949, 0.925, 0.882, 1.0), 0.86, 0.02),
        "Yakisugi":    get_or_create_mat("C05_MaderaYakisugi", (0.200, 0.133, 0.098, 1.0), 0.78, 0.04),
        "Engawa":      get_or_create_mat("C05_MaderaEngawa",   (0.612, 0.416, 0.243, 1.0), 0.76, 0.04),
        "Kawara":      get_or_create_mat("C05_TejaKawara",     (0.157, 0.180, 0.216, 1.0), 0.76, 0.10),
        "Cumbrera":    get_or_create_mat("C05_CumbreraOscura", (0.118, 0.137, 0.169, 1.0), 0.72, 0.14),
        "Ishigaki":    get_or_create_mat("C05_PiedraIshigaki", (0.420, 0.443, 0.471, 1.0), 0.92, 0.03),
        "PiedraClara": get_or_create_mat("C05_PiedraClara",    (0.553, 0.573, 0.600, 1.0), 0.90, 0.02),
        "Bermellon":   get_or_create_mat("C05_LacaBermellon",  (0.722, 0.180, 0.141, 1.0), 0.62, 0.06),
        "OroBronce":   get_or_create_mat("C05_OroBronce",      (0.831, 0.635, 0.298, 1.0), 0.34, 0.78),
        "Shoji":       get_or_create_mat("C05_ShojiEmisivo",   (0.973, 0.941, 0.875, 1.0), 0.65, 0.00, (1.0, 0.706, 0.298, 1.0), 1.35),
        "FarolLuz":    get_or_create_mat("C05_FarolZen",       (1.000, 0.906, 0.702, 1.0), 0.25, 0.00, (1.0, 0.663, 0.227, 1.0), 3.4),
        "GravaZen":    get_or_create_mat("C05_GravaZen",       (0.871, 0.855, 0.816, 1.0), 0.94, 0.00),
        "Musgo":       get_or_create_mat("C05_CespedMusgo",    (0.247, 0.420, 0.212, 1.0), 0.92, 0.00),
        "Sakura":      get_or_create_mat("C05_SakuraRosa",     (0.969, 0.698, 0.769, 1.0), 0.86, 0.00),
        "SakuraFuerte":get_or_create_mat("C05_SakuraMagenta",  (0.922, 0.561, 0.667, 1.0), 0.86, 0.00),
        "Bambu":       get_or_create_mat("C05_BambuJade",      (0.259, 0.549, 0.294, 1.0), 0.72, 0.00),
        "AguaKoi":     get_or_create_mat("C05_AguaKoi",        (0.098, 0.431, 0.435, 1.0), 0.12, 0.38, None, 0.0, 0.88),
        "Conector":    get_or_create_mat("C05_ConectorMarca",  (0.831, 0.635, 0.298, 1.0), 0.45, 0.50),
    }


def link_mesh(col, name, bm, mat, loc=(0.0, 0.0, 0.0), rot=(0.0, 0.0, 0.0)):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = loc
    obj.rotation_euler = rot
    obj.data.materials.append(mat)
    col.objects.link(obj)
    return obj


def add_box_bounds(col, name, x1, x2, y1, y2, z1, z2, mat):
    sx, sy, sz = abs(x2 - x1), abs(y2 - y1), abs(z2 - z1)
    if sx < 0.001 or sy < 0.001 or sz < 0.001:
        return None
    cx, cy, cz = (x1 + x2) * 0.5, (y1 + y2) * 0.5, (z1 + z2) * 0.5
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Diagonal((sx, sy, sz, 1.0)))
    return link_mesh(col, name, bm, mat, (cx, cy, cz))


def add_box(col, name, cx, cy, z_bot, sx, sy, sz, mat, rot=(0.0, 0.0, 0.0)):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Diagonal((sx, sy, sz, 1.0)))
    return link_mesh(col, name, bm, mat, (cx, cy, z_bot + sz * 0.5), rot)


def add_cylinder(col, name, cx, cy, z_bot, r_bot, r_top, h, segs, mat):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r_bot, radius2=r_top, depth=h)
    return link_mesh(col, name, bm, mat, (cx, cy, z_bot + h * 0.5))


def add_frustum(col, name, cx, cy, z_bot, bot_w, bot_d, top_w, top_d, h, mat):
    """Tronco de piramide rectangular para techos kawara y basamentos ishigaki."""
    bx, by = bot_w * 0.5, bot_d * 0.5
    tx, ty = top_w * 0.5, top_d * 0.5
    bm = bmesh.new()
    v0 = bm.verts.new((-bx, -by, 0.0))
    v1 = bm.verts.new(( bx, -by, 0.0))
    v2 = bm.verts.new(( bx,  by, 0.0))
    v3 = bm.verts.new((-bx,  by, 0.0))
    v4 = bm.verts.new((-tx, -ty, h))
    v5 = bm.verts.new(( tx, -ty, h))
    v6 = bm.verts.new(( tx,  ty, h))
    v7 = bm.verts.new((-tx,  ty, h))
    bm.faces.new((v0, v1, v5, v4))
    bm.faces.new((v1, v2, v6, v5))
    bm.faces.new((v2, v3, v7, v6))
    bm.faces.new((v3, v0, v4, v7))
    bm.faces.new((v4, v5, v6, v7))
    bm.faces.new((v3, v2, v1, v0))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return link_mesh(col, name, bm, mat, (cx, cy, z_bot))


def add_japanese_roof(col, prefix, cx, cy, z_base, body_w, body_d, total_h, overhang, gold_finials, pyramidal, mats):
    """Techo japones tradicional en dos capas con alero sobresaliente y remates en cumbrera."""
    eave_w = body_w + overhang * 2.0
    eave_d = body_d + overhang * 2.0
    add_box(col, f"{prefix}_AleroViga", cx, cy, z_base - 0.14, eave_w - 0.28, eave_d - 0.28, 0.14, mats["Yakisugi"])

    h1 = total_h * 0.42
    mid_w = body_w + overhang * 0.42
    mid_d = body_d + overhang * 0.42
    add_frustum(col, f"{prefix}_FaldonBajo", cx, cy, z_base, eave_w, eave_d, mid_w, mid_d, h1, mats["Kawara"])

    h2 = total_h * 0.58
    if pyramidal:
        top_w, top_d = 0.24, 0.24
    elif body_w >= body_d:
        top_w, top_d = max(0.6, body_w - body_d * 0.55), 0.28
    else:
        top_w, top_d = 0.28, max(0.6, body_d - body_w * 0.55)

    add_frustum(col, f"{prefix}_FaldonAlto", cx, cy, z_base + h1, mid_w, mid_d, top_w, top_d, h2, mats["Kawara"])
    fin_mat = mats["OroBronce"] if gold_finials else mats["Cumbrera"]
    rz = z_base + total_h
    if pyramidal:
        add_box(col, f"{prefix}_RemateBase", cx, cy, rz - 0.05, 0.46, 0.46, 0.24, mats["Cumbrera"])
        add_cylinder(col, f"{prefix}_RematePunta", cx, cy, rz + 0.18, 0.18, 0.04, 0.48, 6, fin_mat)
    elif top_w >= top_d:
        rlen = top_w + 0.72
        add_box(col, f"{prefix}_Cumbrera", cx, cy, rz - 0.06, rlen, 0.34, 0.30, mats["Cumbrera"])
        add_box(col, f"{prefix}_FinI", cx - rlen * 0.5, cy, rz + 0.16, 0.24, 0.36, 0.36, fin_mat)
        add_box(col, f"{prefix}_FinD", cx + rlen * 0.5, cy, rz + 0.16, 0.24, 0.36, 0.36, fin_mat)
    else:
        rlen = top_d + 0.72
        add_box(col, f"{prefix}_Cumbrera", cx, cy, rz - 0.06, 0.34, rlen, 0.30, mats["Cumbrera"])
        add_box(col, f"{prefix}_FinF", cx, cy - rlen * 0.5, rz + 0.16, 0.36, 0.24, 0.36, fin_mat)
        add_box(col, f"{prefix}_FinT", cx, cy + rlen * 0.5, rz + 0.16, 0.36, 0.24, 0.36, fin_mat)


def add_japanese_body(col, prefix, cx, cy, z_bot, w, d, h, mats):
    add_box(col, f"{prefix}_Muro", cx, cy, z_bot, w, d, h, mats["Shikkui"])
    hw, hd = w * 0.5, d * 0.5
    for idx, (dx, dy) in enumerate(((-hw, -hd), (hw, -hd), (-hw, hd), (hw, hd))):
        add_box(col, f"{prefix}_Pilar_{idx}", cx + dx, cy + dy, z_bot, 0.22, 0.22, h, mats["Yakisugi"])
    add_box(col, f"{prefix}_VigaSup", cx, cy, z_bot + h - 0.16, w + 0.12, d + 0.12, 0.16, mats["Yakisugi"])


def add_shoji(col, name, cx, cy, z_bot, w, h, facing, mats):
    rot_map = {"front": 0.0, "back": math.pi, "east": math.pi * 0.5, "west": -math.pi * 0.5}
    rz = rot_map[facing]
    add_box(col, f"{name}_Marco", cx, cy, z_bot - 0.06, w + 0.16, 0.12, h + 0.14, mats["Yakisugi"], (0.0, 0.0, rz))
    add_box(col, f"{name}_Papel", cx, cy, z_bot, w, 0.15, h, mats["Shoji"], (0.0, 0.0, rz))


def add_toro_lantern(col, name, cx, cy, z_bot, scale, mats):
    s = scale
    add_box(col, f"{name}_Base", cx, cy, z_bot, 0.65 * s, 0.65 * s, 0.18 * s, mats["Ishigaki"])
    add_cylinder(col, f"{name}_Poste", cx, cy, z_bot + 0.18 * s, 0.18 * s, 0.14 * s, 0.72 * s, 6, mats["PiedraClara"])
    add_box(col, f"{name}_Luz", cx, cy, z_bot + 1.04 * s, 0.34 * s, 0.34 * s, 0.36 * s, mats["FarolLuz"])
    add_frustum(col, f"{name}_Techo", cx, cy, z_bot + 1.40 * s, 0.76 * s, 0.76 * s, 0.16 * s, 0.16 * s, 0.28 * s, mats["Ishigaki"])


def add_sakura_tree(col, name, cx, cy, z_bot, scale, mats):
    add_cylinder(col, f"{name}_Tronco", cx, cy, z_bot, 0.24 * scale, 0.14 * scale, 2.0 * scale, 6, mats["Yakisugi"])
    for idx, (dx, dy, dz, r, m) in enumerate((
        (0.0, 0.0, 3.05, 1.32, mats["Sakura"]),
        (0.95, -0.35, 2.75, 0.95, mats["SakuraFuerte"]),
        (-0.88, 0.35, 2.65, 0.98, mats["SakuraFuerte"]),
    )):
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=1, radius=r * scale)
        bmesh.ops.scale(bm, vec=(1.12, 1.12, 0.76), verts=bm.verts)
        link_mesh(col, f"{name}_Copa_{idx}", bm, m, (cx + dx * scale, cy + dy * scale, z_bot + dz * scale))


def add_bamboo_cluster(col, name, cx, cy, z_bot, scale, mats):
    for idx, (ox, oy, h) in enumerate(((0.0, 0.0, 3.4), (0.35, -0.25, 2.8), (-0.32, -0.22, 3.1), (0.24, 0.32, 2.6))):
        add_cylinder(col, f"{name}_Cana_{idx}", cx + ox * scale, cy + oy * scale, z_bot, 0.07 * scale, 0.055 * scale, h * scale, 5, mats["Bambu"])


def add_arched_bridge(col, name, cx, y_start, y_end, z_base, width, arch_h, mats):
    steps = 11
    length = y_end - y_start
    for i in range(steps):
        t = i / (steps - 1)
        py = y_start + t * length
        pz = z_base + math.sin(t * math.pi) * arch_h
        add_box(col, f"{name}_Tabla_{i}", cx, py, pz, width, abs(length / steps) * 1.15, 0.14, mats["Engawa"])
        if i in (0, 3, 5, 7, steps - 1):
            add_box(col, f"{name}_PosteI_{i}", cx - width * 0.45, py, pz + 0.14, 0.11, 0.11, 0.92, mats["Bermellon"])
            add_box(col, f"{name}_PosteD_{i}", cx + width * 0.45, py, pz + 0.14, 0.11, 0.11, 0.92, mats["Bermellon"])


def add_kabukimon_gate(col, prefix, cx, cy, z_bot, span_w, height, rot_z, is_imperial, mats):
    post_mat = mats["Bermellon"] if is_imperial else mats["Yakisugi"]
    half = span_w * 0.5
    cos_r, sin_r = math.cos(rot_z), math.sin(rot_z)

    def xform(lx, ly):
        return (cx + lx * cos_r - ly * sin_r, cy + lx * sin_r + ly * cos_r)

    p1 = xform(-half, 0.0)
    p2 = xform(half, 0.0)
    add_cylinder(col, f"{prefix}_Pilar1", p1[0], p1[1], z_bot, 0.21, 0.18, height, 8, post_mat)
    add_cylinder(col, f"{prefix}_Pilar2", p2[0], p2[1], z_bot, 0.21, 0.18, height, 8, post_mat)
    add_box(col, f"{prefix}_Dintel", cx, cy, z_bot + height - 0.22, span_w + 1.65, 0.38, 0.30, post_mat, (0.0, 0.0, rot_z))
    add_box(col, f"{prefix}_Farol", cx, cy, z_bot + height - 0.95, 0.24, 0.24, 0.34, mats["FarolLuz"])
    bw = span_w + 0.7 if abs(cos_r) > 0.5 else (2.1 if is_imperial else 1.35)
    bd = (2.1 if is_imperial else 1.35) if abs(cos_r) > 0.5 else span_w + 0.7
    add_japanese_roof(col, f"{prefix}_Techo", cx, cy, z_bot + height + 0.08, bw, bd, 1.25 if is_imperial else 0.78, 0.55, is_imperial, False, mats)


def add_plot_and_connector(col, lvl, pw, pd, mats):
    hw, hd = pw * 0.5, pd * 0.5
    add_box(col, f"N{lvl}_TerrenoBase", 0.0, 0.0, -0.14, pw + 0.6, pd + 0.6, 0.12, mats["Ishigaki"])
    add_box(col, f"N{lvl}_Musgo", 0.0, 0.0, -0.02, pw, pd, 0.04, mats["Musgo"])

    gate_h = 2.1 if lvl >= 4 else 1.5
    conn_y = -0.8
    conn_h = 2.3 if lvl == 5 else (1.85 if lvl == 4 else 1.5)

    if lvl >= 2:
        wh = 1.35 if lvl == 2 else (1.65 if lvl == 3 else (1.85 if lvl == 4 else 2.15))
        segs = [
            ("FI", -hw, -gate_h, -hd - 0.18, -hd + 0.18),
            ("FD", gate_h, hw, -hd - 0.18, -hd + 0.18),
            ("T", -hw, hw, hd - 0.18, hd + 0.18),
            ("I", -hw - 0.18, -hw + 0.18, -hd, hd),
        ]
        if lvl >= 3:
            segs.append(("DA", hw - 0.18, hw + 0.18, -hd, conn_y - conn_h))
            segs.append(("DB", hw - 0.18, hw + 0.18, conn_y + conn_h, hd))
        else:
            segs.append(("D", hw - 0.18, hw + 0.18, -hd, hd))
        for tag, x1, x2, y1, y2 in segs:
            add_box_bounds(col, f"N{lvl}_Muro_{tag}", x1, x2, y1, y2, 0.0, wh, mats["Shikkui"])
            add_box_bounds(col, f"N{lvl}_TejaMuro_{tag}", x1 - 0.1, x2 + 0.1, y1 - 0.15, y2 + 0.15, wh, wh + 0.28, mats["Kawara"])

    # Conector lateral hacia +X (Niveles 3, 4 y 5)
    if lvl >= 3:
        start_x = 7.2 if lvl == 3 else (8.8 if lvl == 4 else 10.6)
        end_x = hw + 2.8
        path_w = 3.8 if lvl == 5 else (3.0 if lvl == 4 else 2.4)
        add_box_bounds(col, f"N{lvl}_Conector_Grava", start_x, end_x, conn_y - path_w * 0.5 - 0.35, conn_y + path_w * 0.5 + 0.35, 0.02, 0.06, mats["GravaZen"])
        add_box_bounds(col, f"N{lvl}_Conector_Losas", start_x, end_x, conn_y - path_w * 0.45, conn_y + path_w * 0.45, 0.06, 0.12, mats["PiedraClara"])
        add_box_bounds(col, f"N{lvl}_Conector_AcopleX", end_x - 0.24, end_x, conn_y - path_w * 0.5, conn_y + path_w * 0.5, 0.08, 0.13, mats["Conector"])

        if lvl == 3:
            add_toro_lantern(col, "N3_ConectorToro1", hw + 0.5, conn_y - 1.85, 0.02, 1.0, mats)
            add_toro_lantern(col, "N3_ConectorToro2", hw + 0.5, conn_y + 1.85, 0.02, 1.0, mats)
        elif lvl == 4:
            add_kabukimon_gate(col, "N4_ConectorPortico", hw + 0.25, conn_y, 0.02, 3.3, 3.35, math.pi * 0.5, False, mats)
        elif lvl == 5:
            add_kabukimon_gate(col, "N5_GranPortonImperial", hw + 0.25, conn_y, 0.02, 4.4, 4.35, math.pi * 0.5, True, mats)


def build_level_1(col, mats):
    add_plot_and_connector(col, 1, 16.0, 15.0, mats)
    add_box(col, "N1_BasePiedra", 0.0, 0.0, 0.0, 8.7, 7.6, 0.42, mats["Ishigaki"])
    add_box_bounds(col, "N1_EngawaFrente", -4.35, 4.35, -4.75, -3.2, 0.28, 0.44, mats["Engawa"])
    add_japanese_body(col, "N1_Minka", 0.0, 0.35, 0.42, 8.5, 6.9, 2.48, mats)
    add_japanese_roof(col, "N1_Techo", 0.0, 0.10, 2.90, 8.5, 7.5, 1.55, 1.05, False, False, mats)

    add_shoji(col, "N1_ShojiPuerta", 0.0, -3.12, 0.50, 2.2, 2.08, "front", mats)
    add_shoji(col, "N1_ShojiFI", -2.85, -3.12, 0.85, 1.85, 1.55, "front", mats)
    add_shoji(col, "N1_ShojiFD", 2.85, -3.12, 0.85, 1.85, 1.55, "front", mats)
    add_shoji(col, "N1_ShojiE", 4.26, 0.35, 0.85, 2.6, 1.55, "east", mats)
    add_box(col, "N1_FarolAndon", 0.0, -4.35, 2.15, 0.24, 0.24, 0.34, mats["FarolLuz"])

    add_toro_lantern(col, "N1_Toro", -2.35, -5.65, 0.02, 1.0, mats)
    add_sakura_tree(col, "N1_Sakura", 5.2, -4.2, 0.02, 0.92, mats)
    add_bamboo_cluster(col, "N1_Bambu", -5.6, 2.6, 0.02, 0.95, mats)


def build_level_2(col, mats):
    add_plot_and_connector(col, 2, 20.0, 18.0, mats)
    add_box(col, "N2_BasePiedra", 0.0, 0.0, 0.0, 11.2, 8.6, 0.48, mats["Ishigaki"])
    add_box_bounds(col, "N2_Engawa", -5.6, 5.6, -5.1, -3.6, 0.30, 0.48, mats["Engawa"])
    add_japanese_body(col, "N2_PB", 0.0, 0.30, 0.48, 11.0, 7.8, 2.75, mats)
    add_frustum(col, "N2_Hisashi", 0.0, 0.20, 3.20, 13.3, 10.3, 11.1, 8.1, 0.62, mats["Kawara"])
    add_japanese_body(col, "N2_PA", 0.0, 0.50, 3.72, 9.0, 6.4, 2.35, mats)
    add_box_bounds(col, "N2_Balcon", -4.3, 4.3, -4.0, -2.7, 3.68, 3.84, mats["Engawa"])
    add_japanese_roof(col, "N2_TechoSup", 0.0, 0.50, 6.07, 9.2, 6.8, 1.45, 1.15, True, False, mats)

    add_shoji(col, "N2_ShojiPBC", 0.0, -3.62, 0.56, 2.6, 2.2, "front", mats)
    add_shoji(col, "N2_ShojiPAC", 0.0, -2.72, 3.86, 2.8, 1.95, "front", mats)
    add_kabukimon_gate(col, "N2_PorticoFrente", 0.0, -9.0, 0.02, 2.9, 2.75, 0.0, False, mats)
    add_box_bounds(col, "N2_JardinZen", -9.2, -5.8, -6.5, 4.5, 0.02, 0.06, mats["GravaZen"])
    add_toro_lantern(col, "N2_Toro1", -2.3, -6.8, 0.02, 1.0, mats)
    add_toro_lantern(col, "N2_Toro2", 2.3, -6.8, 0.02, 1.0, mats)
    add_sakura_tree(col, "N2_Sakura1", 7.4, -5.6, 0.02, 1.1, mats)
    add_sakura_tree(col, "N2_Sakura2", -7.6, 6.2, 0.02, 1.05, mats)


def build_level_3(col, mats):
    add_plot_and_connector(col, 3, 24.0, 20.0, mats)
    # Ryokan 2 pisos
    add_box_bounds(col, "N3_BaseRyokan", -2.65, 7.35, -4.0, 4.75, 0.0, 0.55, mats["Ishigaki"])
    add_japanese_body(col, "N3_RyokanPB", 2.35, 0.40, 0.55, 9.7, 8.2, 2.85, mats)
    add_frustum(col, "N3_RyokanHisashi", 2.35, 0.40, 3.38, 12.1, 10.8, 9.8, 8.5, 0.65, mats["Kawara"])
    add_japanese_body(col, "N3_RyokanPA", 2.35, 0.60, 3.92, 8.2, 6.8, 2.45, mats)
    add_japanese_roof(col, "N3_RyokanTecho", 2.35, 0.60, 6.37, 8.4, 7.2, 2.25, 1.25, True, False, mats)

    # Pabellon de Te (Ala Izquierda) + pasarela engawa
    add_box_bounds(col, "N3_BaseTe", -8.95, -3.85, -2.95, 2.55, 0.0, 0.55, mats["Ishigaki"])
    add_japanese_body(col, "N3_PabellonTe", -6.4, -0.20, 0.55, 4.8, 5.2, 2.65, mats)
    add_japanese_roof(col, "N3_TechoTe", -6.4, -0.20, 3.20, 4.9, 5.3, 1.95, 1.05, True, True, mats)
    add_box_bounds(col, "N3_PasarelaEngawa", -4.1, -2.4, -1.6, 0.8, 0.36, 0.55, mats["Engawa"])
    add_japanese_roof(col, "N3_PasarelaTecho", -3.25, -0.40, 2.92, 2.2, 2.4, 0.72, 0.42, False, False, mats)

    add_shoji(col, "N3_ShojiRyokan", 2.35, -3.72, 0.65, 2.8, 2.25, "front", mats)
    add_shoji(col, "N3_ShojiTe", -6.4, -2.82, 0.85, 2.8, 1.85, "front", mats)
    add_box_bounds(col, "N3_EstanqueZen", -8.2, -1.6, -8.2, -4.6, 0.02, 0.14, mats["AguaKoi"])
    add_kabukimon_gate(col, "N3_PorticoFrente", 0.0, -10.0, 0.02, 3.1, 2.85, 0.0, False, mats)
    add_sakura_tree(col, "N3_Sakura1", -9.6, -7.6, 0.02, 1.15, mats)
    add_sakura_tree(col, "N3_Sakura2", 9.4, -7.2, 0.02, 1.12, mats)
    add_sakura_tree(col, "N3_Sakura3", -9.2, 7.2, 0.02, 1.20, mats)


def build_level_4(col, mats):
    add_plot_and_connector(col, 4, 28.0, 24.0, mats)
    # Basamentos ishigaki inclinados + Mansion en L
    add_frustum(col, "N4_IshigakiPrinc", 1.8, 2.2, 0.0, 14.8, 8.8, 13.8, 7.8, 1.25, mats["Ishigaki"])
    add_frustum(col, "N4_IshigakiAla", 5.3, -2.8, 0.0, 7.8, 7.6, 6.8, 6.6, 1.25, mats["Ishigaki"])
    add_japanese_body(col, "N4_PrincPB", 1.85, 2.25, 1.25, 13.3, 7.5, 2.95, mats)
    add_frustum(col, "N4_PrincHisashi", 1.85, 2.25, 4.18, 15.8, 10.2, 13.4, 7.8, 0.68, mats["Kawara"])
    add_japanese_body(col, "N4_PrincPA", 1.85, 2.40, 4.78, 11.4, 6.2, 2.55, mats)
    add_japanese_roof(col, "N4_TechoPrinc", 1.85, 2.40, 7.33, 11.6, 6.6, 2.45, 1.35, True, False, mats)

    add_japanese_body(col, "N4_AlaPB", 5.25, -2.4, 1.25, 6.5, 6.8, 2.95, mats)
    add_japanese_body(col, "N4_AlaPA", 5.25, -2.4, 4.78, 5.6, 5.8, 2.55, mats)
    add_japanese_roof(col, "N4_TechoAla", 5.25, -2.4, 7.33, 5.8, 6.2, 2.25, 1.25, True, False, mats)

    # Torre Mirador Japonesa de 3 techos escalonados
    tx, ty = -6.4, 3.6
    add_frustum(col, "N4_TorreIshigaki", tx, ty, 0.0, 5.4, 5.4, 4.6, 4.6, 1.45, mats["Ishigaki"])
    add_japanese_body(col, "N4_TorreN1", tx, ty, 1.45, 4.3, 4.3, 2.65, mats)
    add_japanese_roof(col, "N4_TorreT1", tx, ty, 4.10, 4.3, 4.3, 1.15, 1.05, False, True, mats)
    add_japanese_body(col, "N4_TorreN2", tx, ty, 5.10, 3.4, 3.4, 2.25, mats)
    add_japanese_roof(col, "N4_TorreT2", tx, ty, 7.35, 3.4, 3.4, 1.05, 0.95, False, True, mats)
    add_japanese_body(col, "N4_TorreN3", tx, ty, 8.25, 2.55, 2.55, 1.85, mats)
    add_japanese_roof(col, "N4_TorreT3", tx, ty, 10.10, 2.6, 2.6, 1.45, 0.95, True, True, mats)
    add_shoji(col, "N4_TorreShoji", tx, ty - 1.30, 8.55, 1.65, 1.2, "front", mats)

    # Estanque koi + Puente arqueado bermellon + Portico frontal
    add_box_bounds(col, "N4_EstanqueKoi", -10.0, 2.2, -9.8, -4.8, 0.02, 0.16, mats["AguaKoi"])
    add_arched_bridge(col, "N4_PuenteBermellon", -0.2, -10.1, -4.75, 0.14, 2.15, 0.85, mats)
    add_kabukimon_gate(col, "N4_PorticoFrente", -0.2, -12.0, 0.02, 3.6, 3.25, 0.0, False, mats)
    add_sakura_tree(col, "N4_Sakura1", -11.4, -9.6, 0.02, 1.28, mats)
    add_sakura_tree(col, "N4_Sakura2", 11.2, -9.2, 0.02, 1.22, mats)
    add_bamboo_cluster(col, "N4_Bambu", -12.2, -2.6, 0.02, 1.25, mats)


def build_level_5(col, mats):
    add_plot_and_connector(col, 5, 34.0, 28.0, mats)
    # Gran basamento ishigaki + Pabellon central monumental + Fronton dorado
    add_frustum(col, "N5_IshigakiPalacio", 0.0, 1.6, 0.0, 21.6, 11.8, 20.2, 10.4, 1.45, mats["Ishigaki"])
    add_japanese_body(col, "N5_CentralPB", 0.0, 1.6, 1.45, 10.8, 9.6, 3.25, mats)
    add_frustum(col, "N5_CentralHisashi", 0.0, 1.6, 4.65, 13.5, 12.5, 10.9, 9.9, 0.75, mats["Kawara"])
    add_japanese_body(col, "N5_CentralPA", 0.0, 1.8, 5.30, 8.8, 7.8, 2.85, mats)
    add_japanese_roof(col, "N5_CentralTecho", 0.0, 1.8, 8.15, 9.2, 8.2, 2.85, 1.48, True, False, mats)
    add_japanese_roof(col, "N5_FrontonOrnamental", 0.0, -2.75, 7.55, 4.4, 2.2, 1.45, 0.65, True, False, mats)
    add_shoji(col, "N5_ShojiCentralPB", 0.0, -3.22, 1.60, 3.4, 2.65, "front", mats)

    # Dos alas laterales con galerias engawa
    for tag, ax in (("Izq", -7.7), ("Der", 7.7)):
        add_japanese_body(col, f"N5_Ala{tag}", ax, 1.5, 1.45, 5.0, 7.8, 2.95, mats)
        add_japanese_roof(col, f"N5_TechoAla{tag}", ax, 1.5, 4.40, 5.2, 8.0, 2.15, 1.15, True, False, mats)
        add_box_bounds(col, f"N5_EngawaAla{tag}", ax - 2.65, ax + 2.65, -3.8, -2.4, 1.25, 1.46, mats["Engawa"])
        add_shoji(col, f"N5_ShojiAla{tag}", ax, -2.42, 1.75, 3.4, 2.05, "front", mats)

    # Pagoda Zen de 4 techos escalonados + Aguja dorada (Sorin)
    px, py = -8.2, 5.2
    add_frustum(col, "N5_PagodaIshigaki", px, py, 0.0, 6.2, 6.2, 5.4, 5.4, 1.55, mats["Ishigaki"])
    tiers = [
        (1.55, 4.8, 2.55, 1.15, 1.15, False),
        (5.05, 4.0, 2.25, 1.05, 1.05, False),
        (8.15, 3.2, 2.00, 0.98, 0.98, False),
        (10.95, 2.45, 1.75, 1.25, 0.95, True),
    ]
    for idx, (tz, tw, th, rh, oh, gold) in enumerate(tiers):
        add_japanese_body(col, f"N5_PagodaPiso_{idx+1}", px, py, tz, tw, tw, th, mats)
        add_shoji(col, f"N5_PagodaShoji_{idx+1}", px, py - tw * 0.5 - 0.02, tz + 0.35, tw * 0.56, th * 0.64, "front", mats)
        add_japanese_roof(col, f"N5_PagodaTecho_{idx+1}", px, py, tz + th, tw, tw, rh, oh, gold, True, mats)

    # Aguja Sorin dorada
    add_box(col, "N5_SorinBase", px, py, 13.95, 0.56, 0.56, 0.24, mats["OroBronce"])
    add_cylinder(col, "N5_SorinAguja", px, py, 14.19, 0.11, 0.04, 1.85, 8, mats["OroBronce"])

    # Gran estanque koi + Puente bermellon + Linternas flotantes + Porton frontal Imperial
    add_box_bounds(col, "N5_EstanqueKoi", -12.6, 12.6, -11.4, -6.2, 0.02, 0.18, mats["AguaKoi"])
    add_arched_bridge(col, "N5_PuenteImperial", 0.0, -11.6, -6.1, 0.16, 2.65, 1.05, mats)
    for idx, (lx, ly) in enumerate(((-8.8, -8.4), (-5.2, -9.8), (3.6, -7.8), (6.2, -9.9), (9.4, -8.2))):
        add_box(col, f"N5_LinternaFlot_{idx}", lx, ly, 0.20, 0.30, 0.30, 0.36, mats["FarolLuz"])
    add_kabukimon_gate(col, "N5_PortonFrontalImperial", 0.0, -14.0, 0.02, 4.4, 4.05, 0.0, True, mats)

    for idx, (sx, sy, sc) in enumerate(((-14.2, -10.8, 1.42), (14.0, -10.6, 1.38), (-14.4, 10.4, 1.45), (14.2, 10.2, 1.40))):
        add_sakura_tree(col, f"N5_Sakura_{idx}", sx, sy, 0.02, sc, mats)
    add_bamboo_cluster(col, "N5_BambuIzq", -14.8, 4.8, 0.02, 1.35, mats)
    add_bamboo_cluster(col, "N5_BambuDer", 14.8, 7.2, 0.02, 1.35, mats)


def main():
    root = setup_root_collection()
    mats = create_materials()
    builders = [
        (1, build_level_1),
        (2, build_level_2),
        (3, build_level_3),
        (4, build_level_4),
        (5, build_level_5),
    ]
    for lvl, fn in builders:
        sub = bpy.data.collections.new(f"Casa05_Nivel{lvl}")
        root.children.link(sub)
        fn(sub, mats)
        if lvl > 1:
            sub.hide_viewport = True
            sub.hide_render = True

    print("Casa Estilo 05 (Casa Japonesa Tradicional - 5 Niveles) generada con exito.")


if __name__ == "__main__":
    main()
