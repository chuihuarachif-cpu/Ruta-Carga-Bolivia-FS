# ==============================================================================
# CASA MODULAR 3D - ESTILO 07: VILLA MEDITERRANEA / HACIENDA TOSCANA (5 NIVELES)
# Script ejecutable para Blender 3.6+ y Blender 4.x (bpy + bmesh)
# Escala real: 1 unidad = 1 metro | Z arriba | Frente hacia -Y | Conector en +X
# NO borra objetos previos: solo reemplaza "Casa_Estilo07_VillaMediterranea"
# Por defecto deja visible Casa07_Nivel1 y oculta Casa07_Nivel2..Casa07_Nivel5
# ==============================================================================
import bpy
import bmesh
import math
from mathutils import Matrix

ROOT_COLLECTION = "Casa_Estilo07_VillaMediterranea"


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
            # Compatible con Blender 4.x ('Emission Color') y Blender 3.6 ('Emission')
            if "Emission Color" in bsdf.inputs:
                bsdf.inputs["Emission Color"].default_value = emission_rgba
            elif "Emission" in bsdf.inputs:
                bsdf.inputs["Emission"].default_value = emission_rgba
            if "Emission Strength" in bsdf.inputs:
                bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def create_materials():
    return {
        "EstucoCrema":   get_or_create_mat("C07_EstucoCrema",   (0.957, 0.925, 0.878, 1.0), 0.85, 0.02),
        "EstucoOcre":    get_or_create_mat("C07_EstucoOcre",    (0.910, 0.835, 0.718, 1.0), 0.85, 0.02),
        "Travertino":    get_or_create_mat("C07_Travertino",    (0.788, 0.737, 0.667, 1.0), 0.88, 0.03),
        "Terracota":     get_or_create_mat("C07_TejaTerracota", (0.761, 0.349, 0.216, 1.0), 0.78, 0.05),
        "TerracotaOsc":  get_or_create_mat("C07_TerracotaOsc",  (0.663, 0.278, 0.157, 1.0), 0.80, 0.05),
        "MaderaOsc":     get_or_create_mat("C07_MaderaOscura",  (0.361, 0.227, 0.129, 1.0), 0.80, 0.00),
        "PuertaRoble":   get_or_create_mat("C07_PuertaRoble",   (0.290, 0.180, 0.106, 1.0), 0.78, 0.00),
        "Contraventana": get_or_create_mat("C07_VerdeAzul",     (0.208, 0.400, 0.416, 1.0), 0.72, 0.00),
        "HierroForjado": get_or_create_mat("C07_HierroForjado", (0.122, 0.137, 0.157, 1.0), 0.44, 0.72),
        "CampanaBronce": get_or_create_mat("C07_CampanaBronce", (0.722, 0.545, 0.290, 1.0), 0.34, 0.82),
        "Cipres":        get_or_create_mat("C07_Cipres",        (0.169, 0.349, 0.204, 1.0), 0.90, 0.00),
        "Olivo":         get_or_create_mat("C07_OlivoPlateado", (0.420, 0.514, 0.388, 1.0), 0.88, 0.00),
        "Buganvilla":    get_or_create_mat("C07_Buganvilla",    (0.839, 0.200, 0.424, 1.0), 0.82, 0.00),
        "Cesped":        get_or_create_mat("C07_CespedMed",     (0.361, 0.486, 0.251, 1.0), 0.93, 0.00),
        "AguaTurquesa":  get_or_create_mat("C07_AguaTurquesa",  (0.169, 0.702, 0.753, 1.0), 0.10, 0.34, (0.133, 0.784, 0.847, 1.0), 0.65, 0.88),
        "Ventana":       get_or_create_mat("C07_VentanaMed",    (0.114, 0.208, 0.251, 1.0), 0.16, 0.64, (1.000, 0.722, 0.329, 1.0), 1.25),
        "FarolLuz":      get_or_create_mat("C07_FarolCalido",   (1.000, 0.910, 0.714, 1.0), 0.22, 0.00, (1.000, 0.682, 0.239, 1.0), 3.2),
        "Fuego":         get_or_create_mat("C07_FuegoFogon",    (1.000, 0.549, 0.141, 1.0), 0.25, 0.00, (1.000, 0.322, 0.000, 1.0), 3.8),
        "Cojin":         get_or_create_mat("C07_CojinCrema",    (0.969, 0.949, 0.906, 1.0), 0.88, 0.00),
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


def add_cylinder(col, name, cx, cy, z_bot, r_bot, r_top, h, segs, mat, rot_z=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r_bot, radius2=r_top, depth=h)
    return link_mesh(col, name, bm, mat, (cx, cy, z_bot + h * 0.5), (0.0, 0.0, rot_z))


def add_gable_roof(col, prefix, cx, cy, z_base, width_x, depth_y, ridge_h, oh_eave, oh_gable, ridge_along_x, gable_mat, mats):
    len_r = width_x if ridge_along_x else depth_y
    span = depth_y if ridge_along_x else width_x
    rot_z = 0.0 if ridge_along_x else math.pi * 0.5
    hs, hl = span * 0.5, len_r * 0.5

    bm = bmesh.new()
    v0 = bm.verts.new((-hl, -hs, 0.0))
    v1 = bm.verts.new((-hl,  hs, 0.0))
    v2 = bm.verts.new((-hl,  0.0, ridge_h))
    v3 = bm.verts.new(( hl, -hs, 0.0))
    v4 = bm.verts.new(( hl,  hs, 0.0))
    v5 = bm.verts.new(( hl,  0.0, ridge_h))
    bm.faces.new((v0, v2, v1))
    bm.faces.new((v3, v4, v5))
    bm.faces.new((v0, v3, v5, v2))
    bm.faces.new((v1, v2, v5, v4))
    bm.faces.new((v0, v1, v4, v3))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    link_mesh(col, f"{prefix}_Hastial", bm, gable_mat, (cx, cy, z_base), (0.0, 0.0, rot_z))

    pitch = math.atan2(ridge_h, hs)
    run = hs + oh_eave
    slope_l = run / math.cos(pitch)
    mid_y = run * 0.5
    mid_z = ridge_h - (run * 0.5) * math.tan(pitch) + 0.08
    tot_x = len_r + oh_gable * 2.0
    for tag, sgn in (("F", -1.0), ("T", 1.0)):
        bm_s = bmesh.new()
        bmesh.ops.create_cube(bm_s, size=1.0, matrix=Matrix.Diagonal((tot_x, slope_l, 0.20, 1.0)))
        mat_l = Matrix.Translation((0.0, sgn * mid_y, mid_z)) @ Matrix.Rotation(-sgn * pitch, 4, 'X')
        bmesh.ops.transform(bm_s, matrix=mat_l, verts=bm_s.verts)
        link_mesh(col, f"{prefix}_Faldon_{tag}", bm_s, mats["Terracota"], (cx, cy, z_base), (0.0, 0.0, rot_z))


def add_pyramid_roof(col, name, cx, cy, z_base, w, d, h, oh, mats):
    ew, ed = w + oh * 2.0, d + oh * 2.0
    bx, by = ew * 0.5, ed * 0.5
    bm = bmesh.new()
    v0 = bm.verts.new((-bx, -by, 0.0))
    v1 = bm.verts.new(( bx, -by, 0.0))
    v2 = bm.verts.new(( bx,  by, 0.0))
    v3 = bm.verts.new((-bx,  by, 0.0))
    vp = bm.verts.new(( 0.0, 0.0, h))
    bm.faces.new((v0, v1, vp))
    bm.faces.new((v1, v2, vp))
    bm.faces.new((v2, v3, vp))
    bm.faces.new((v3, v0, vp))
    bm.faces.new((v3, v2, v1, v0))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return link_mesh(col, name, bm, mats["Terracota"], (cx, cy, z_base))


def add_arcade(col, prefix, x1, x2, y_front, z_bot, count, total_h, mats, along_y=False):
    """Galeria porticada con columnas de travertino y viga superior."""
    total_w = abs(x2 - x1)
    span = total_w / count
    col_h = total_h - 0.85
    for i in range(count + 1):
        p = min(x1, x2) + i * span
        px, py = (y_front, p) if along_y else (p, y_front)
        add_cylinder(col, f"{prefix}_Col_{i}", px, py, z_bot, 0.18, 0.16, col_h, 10, mats["Travertino"])
    mid = (x1 + x2) * 0.5
    if along_y:
        add_box(col, f"{prefix}_ArcadaSup", y_front, mid, z_bot + col_h, 0.44, total_w + 0.4, 0.85, mats["EstucoCrema"])
    else:
        add_box(col, f"{prefix}_ArcadaSup", mid, y_front, z_bot + col_h, total_w + 0.4, 0.44, 0.85, mats["EstucoCrema"])


def add_window(col, name, cx, cy, z_bot, w, h, facing, mats, shutters=True):
    rot_map = {"front": 0.0, "back": math.pi, "east": math.pi * 0.5, "west": -math.pi * 0.5}
    rz = rot_map[facing]
    add_box(col, f"{name}_Marco", cx, cy, z_bot - 0.08, w + 0.18, 0.14, h + 0.16, mats["Travertino"], (0.0, 0.0, rz))
    add_box(col, f"{name}_Vidrio", cx, cy, z_bot, w, 0.17, h, mats["Ventana"], (0.0, 0.0, rz))
    if shutters and facing == "front":
        sw = min(0.45, w * 0.42)
        add_box(col, f"{name}_ContraI", cx - w * 0.5 - sw * 0.5 - 0.08, cy - 0.06, z_bot, sw, 0.07, h, mats["Contraventana"])
        add_box(col, f"{name}_ContraD", cx + w * 0.5 + sw * 0.5 + 0.08, cy - 0.06, z_bot, sw, 0.07, h, mats["Contraventana"])


def add_bell_tower(col, prefix, cx, cy, z_bot, w, floors, mats):
    """Torre Campanario Toscana (3 o 4 niveles) con campana de bronce interior."""
    is_imp = floors >= 4
    body_h = 9.8 if is_imp else 7.4
    add_box(col, f"{prefix}_Base", cx, cy, z_bot, w + 0.36, w + 0.36, 1.35, mats["Travertino"])
    add_box(col, f"{prefix}_Fuste", cx, cy, z_bot + 1.35, w, w, body_h - 1.35, mats["EstucoOcre"])
    add_window(col, f"{prefix}_Win", cx, cy - w * 0.5 - 0.02, z_bot + 4.8, 1.0, 1.35, "front", mats, False)

    # Campanario abierto + campana de bronce
    bz = z_bot + body_h
    bh = 2.55 if is_imp else 2.15
    bw = w * 0.92
    hb = bw * 0.5 - 0.24
    for idx, (dx, dy) in enumerate(((-hb, -hb), (hb, -hb), (-hb, hb), (hb, hb))):
        add_box(col, f"{prefix}_Pilar_{idx}", cx + dx, cy + dy, bz, 0.46, 0.46, bh, mats["Travertino"])
    add_box(col, f"{prefix}_Corona", cx, cy, bz + bh - 0.42, bw + 0.2, bw + 0.2, 0.42, mats["EstucoCrema"])
    add_cylinder(col, f"{prefix}_CampanaBronce", cx, cy, bz + bh - 1.35, 0.52, 0.22, 0.72, 12, mats["CampanaBronce"])
    add_box(col, f"{prefix}_LuzCampanario", cx, cy, bz + 0.12, 0.32, 0.32, 0.20, mats["FarolLuz"])
    rh = 2.65 if is_imp else 2.15
    add_pyramid_roof(col, f"{prefix}_Techo", cx, cy, bz + bh, bw + 0.2, bw + 0.2, rh, 0.55, mats)
    add_cylinder(col, f"{prefix}_Veleta", cx, cy, bz + bh + rh, 0.05, 0.03, 1.15, 6, mats["HierroForjado"])


def add_fountain(col, name, cx, cy, z_bot, scale, mats):
    s = scale
    add_cylinder(col, f"{name}_Cuenco", cx, cy, z_bot, 1.95 * s, 1.85 * s, 0.52 * s, 8, mats["Travertino"])
    add_cylinder(col, f"{name}_Agua", cx, cy, z_bot + 0.38 * s, 1.62 * s, 1.62 * s, 0.08 * s, 8, mats["AguaTurquesa"])
    add_cylinder(col, f"{name}_Pedestal", cx, cy, z_bot + 0.42 * s, 0.36 * s, 0.26 * s, 0.85 * s, 8, mats["Travertino"])
    add_cylinder(col, f"{name}_TazaSup", cx, cy, z_bot + 1.18 * s, 0.42 * s, 0.92 * s, 0.32 * s, 8, mats["Travertino"])


def add_cypress(col, name, cx, cy, scale, mats):
    add_cylinder(col, f"{name}_Tronco", cx, cy, 0.0, 0.14 * scale, 0.10 * scale, 0.75 * scale, 6, mats["MaderaOsc"])
    add_cylinder(col, f"{name}_Copa", cx, cy, 0.65 * scale, 0.68 * scale, 0.04, 4.2 * scale, 7, mats["Cipres"])


def add_olive(col, name, cx, cy, scale, mats):
    add_cylinder(col, f"{name}_Tronco", cx, cy, 0.0, 0.24 * scale, 0.15 * scale, 1.55 * scale, 6, mats["MaderaOsc"])
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1.15 * scale)
    bmesh.ops.scale(bm, vec=(1.2, 1.2, 0.72), verts=bm.verts)
    link_mesh(col, f"{name}_Copa", bm, mats["Olivo"], (cx, cy, 2.15 * scale))


def add_bougainvillea(col, name, cx, cy, z_bot, scale, mats):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.55 * scale)
    link_mesh(col, name, bm, mats["Buganvilla"], (cx, cy, z_bot + 0.45 * scale))


def add_plot_and_connector(col, lvl, pw, pd, mats):
    hw, hd = pw * 0.5, pd * 0.5
    add_box(col, f"N{lvl}_Base", 0.0, 0.0, -0.14, pw + 0.6, pd + 0.6, 0.12, mats["Travertino"])
    add_box(col, f"N{lvl}_Cesped", 0.0, 0.0, -0.02, pw, pd, 0.04, mats["Cesped"])

    gate_h = 2.4 if lvl >= 4 else 1.7
    conn_y = -0.8
    conn_h = 3.2 if lvl == 5 else (2.0 if lvl == 4 else 1.6)

    if lvl >= 2:
        wh = 1.15 if lvl == 2 else (1.45 if lvl == 3 else (1.65 if lvl == 4 else 1.95))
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
            add_box_bounds(col, f"N{lvl}_Muro_{tag}", x1, x2, y1, y2, 0.0, wh, mats["EstucoCrema"])
            add_box_bounds(col, f"N{lvl}_TejaMuro_{tag}", x1 - 0.08, x2 + 0.08, y1 - 0.12, y2 + 0.12, wh, wh + 0.20, mats["Terracota"])

    # Conector lateral empedrado hacia +X (Niveles 3, 4 y 5)
    if lvl >= 3:
        start_x = 7.2 if lvl == 3 else (8.8 if lvl == 4 else 10.6)
        end_x = hw + 3.0
        path_w = 4.8 if lvl == 5 else (3.2 if lvl == 4 else 2.6)
        add_box_bounds(col, f"N{lvl}_Conector_Calzada", start_x, end_x, conn_y - path_w * 0.5, conn_y + path_w * 0.5, 0.02, 0.11, mats["Travertino"])
        add_box_bounds(col, f"N{lvl}_Conector_Borde1", start_x, end_x, conn_y - path_w * 0.5 - 0.22, conn_y - path_w * 0.5, 0.08, 0.17, mats["TerracotaOsc"])
        add_box_bounds(col, f"N{lvl}_Conector_Borde2", start_x, end_x, conn_y + path_w * 0.5, conn_y + path_w * 0.5 + 0.22, 0.08, 0.17, mats["TerracotaOsc"])

        if lvl == 3:
            px = hw + 0.45
            for idx, py in enumerate((conn_y - 1.75, conn_y + 1.75)):
                add_box(col, f"N3_PilarConector_{idx}", px, py, 0.02, 0.72, 0.72, 2.25, mats["Travertino"])
                add_box(col, f"N3_FarolConector_{idx}", px, py, 2.41, 0.24, 0.24, 0.30, mats["FarolLuz"])
        elif lvl == 4:
            px = hw + 0.25
            add_arcade(col, "N4_PorticoConector", conn_y - 1.95, conn_y + 1.95, px, 0.02, 1, 3.85, mats, along_y=True)
            add_gable_roof(col, "N4_PorticoTecho", px, conn_y, 3.85, 1.35, 4.5, 1.05, 0.38, 0.35, False, mats["EstucoCrema"], mats)
        elif lvl == 5:
            px = hw + 0.32
            add_arcade(col, "N5_GranPorton3Arcos", conn_y - 3.3, conn_y + 3.3, px, 0.02, 3, 4.45, mats, along_y=True)
            add_gable_roof(col, "N5_GranPortonTecho", px, conn_y, 4.45, 1.65, 7.2, 1.35, 0.45, 0.40, False, mats["EstucoOcre"], mats)


def build_level_1(col, mats):
    add_plot_and_connector(col, 1, 16.0, 15.0, mats)
    add_box(col, "N1_Zocalo", 0.0, 0.0, 0.0, 8.7, 7.7, 0.48, mats["Travertino"])
    add_box(col, "N1_Cuerpo", 0.0, 0.0, 0.48, 8.5, 7.5, 2.52, mats["EstucoCrema"])
    add_gable_roof(col, "N1_Techo", 0.0, 0.0, 3.00, 8.5, 7.5, 1.45, 0.65, 0.55, True, mats["EstucoCrema"], mats)
    add_box(col, "N1_PuertaRoble", 0.0, -3.76, 0.36, 1.25, 0.20, 2.18, mats["PuertaRoble"])
    add_box(col, "N1_PorcheTecho", 0.0, -4.52, 2.82, 3.95, 1.75, 0.18, mats["Terracota"], (-0.22, 0.0, 0.0))
    add_window(col, "N1_WinI", -2.85, -3.76, 1.15, 1.25, 1.20, "front", mats, True)
    add_window(col, "N1_WinD", 2.85, -3.76, 1.15, 1.25, 1.20, "front", mats, True)
    add_cypress(col, "N1_Cipres1", -5.4, -4.5, 1.15, mats)
    add_cypress(col, "N1_Cipres2", 5.4, 3.6, 1.25, mats)
    add_bougainvillea(col, "N1_Buganvilla1", -4.4, -5.0, 0.02, 1.1, mats)


def build_level_2(col, mats):
    add_plot_and_connector(col, 2, 20.0, 18.0, mats)
    add_box(col, "N2_PB", 0.5, 0.75, 0.45, 10.8, 6.9, 2.85, mats["EstucoCrema"])
    add_arcade(col, "N2_Galeria3Arcos", -4.8, 5.8, -4.2, 0.45, 3, 2.95, mats, along_y=False)
    add_box(col, "N2_PA_Ocre", 0.5, 0.75, 3.30, 10.6, 6.9, 2.65, mats["EstucoOcre"])
    add_gable_roof(col, "N2_Techo", 0.5, 0.75, 5.95, 10.6, 6.9, 1.68, 0.65, 0.55, True, mats["EstucoOcre"], mats)
    add_box(col, "N2_Chimenea", 4.6, 2.6, 5.2, 1.05, 1.05, 2.85, mats["EstucoCrema"])
    add_box(col, "N2_Puerta", 0.5, -2.72, 0.45, 1.45, 0.20, 2.30, mats["PuertaRoble"])
    for wx in (-2.75, 0.5, 3.75):
        add_window(col, f"N2_WinPA_{wx}", wx, -2.72, 4.05, 1.35, 1.45, "front", mats, True)
    # Pergola lateral izquierda con buganvilla
    add_box_bounds(col, "N2_PergolaTecho", -8.2, -4.8, -2.4, 2.4, 3.05, 3.18, mats["MaderaOsc"])
    add_bougainvillea(col, "N2_BuganvillaPerg", -7.2, -1.8, 3.18, 1.2, mats)
    add_cypress(col, "N2_Cipres1", -7.6, -6.8, 1.25, mats)
    add_cypress(col, "N2_Cipres2", 7.6, -6.6, 1.30, mats)
    add_olive(col, "N2_Olivo1", -7.6, 5.8, 1.15, mats)


def build_level_3(col, mats):
    add_plot_and_connector(col, 3, 24.0, 20.0, mats)
    add_box_bounds(col, "N3_Patio", -7.6, 7.4, -9.8, -1.2, 0.02, 0.12, mats["Travertino"])
    add_box_bounds(col, "N3_PrincPB", -4.6, 6.8, -1.4, 5.2, 0.50, 3.45, mats["EstucoCrema"])
    add_box_bounds(col, "N3_PrincPA", -4.5, 6.7, -1.3, 5.1, 3.45, 6.10, mats["EstucoOchre"] if "EstucoOchre" in mats else mats["EstucoOcre"])
    add_gable_roof(col, "N3_TechoPrinc", 1.1, 1.9, 6.10, 11.4, 6.6, 1.95, 0.65, 0.58, True, mats["EstucoOcre"], mats)
    add_arcade(col, "N3_Galeria", -4.4, 6.6, -2.9, 0.12, 4, 3.25, mats, along_y=False)

    # Ala lateral derecha + Torreta mirador trasera izquierda
    add_box_bounds(col, "N3_AlaDer", 3.2, 7.2, -6.2, -1.4, 0.12, 3.45, mats["EstucoCrema"])
    add_gable_roof(col, "N3_TechoAla", 5.2, -3.8, 3.45, 4.0, 4.8, 1.35, 0.50, 0.45, False, mats["EstucoCrema"], mats)
    add_box(col, "N3_TorretaBase", -5.8, 3.2, 0.0, 3.8, 3.8, 5.2, mats["EstucoOcre"])
    add_pyramid_roof(col, "N3_TorretaTecho", -5.8, 3.2, 7.25, 3.7, 3.7, 1.60, 0.52, mats)
    add_fountain(col, "N3_FuentePatio", -0.4, -5.9, 0.12, 0.95, mats)
    add_cypress(col, "N3_Cipres1", -9.8, -7.4, 1.3, mats)
    add_cypress(col, "N3_Cipres2", 9.6, -7.6, 1.3, mats)
    add_olive(col, "N3_Olivo1", -9.6, -2.2, 1.2, mats)


def build_level_4(col, mats):
    add_plot_and_connector(col, 4, 28.0, 24.0, mats)
    add_box_bounds(col, "N4_Patio", -9.6, 9.6, -11.4, -1.0, 0.02, 0.14, mats["Travertino"])
    add_box_bounds(col, "N4_BloquePB", -4.6, 8.6, -1.6, 6.2, 0.55, 3.65, mats["EstucoCrema"])
    add_box_bounds(col, "N4_BloquePA", -4.5, 8.5, -1.5, 6.1, 3.65, 6.55, mats["EstucoOcre"])
    add_gable_roof(col, "N4_TechoPrinc", 2.0, 2.3, 6.55, 13.2, 7.8, 2.25, 0.70, 0.60, True, mats["EstucoOcre"], mats)

    # Ala frontal derecha en L + Portico doble arco
    add_box_bounds(col, "N4_AlaL_PB", 2.2, 8.6, -6.2, 0.6, 0.55, 3.65, mats["EstucoCrema"])
    add_box_bounds(col, "N4_AlaL_PA", 2.3, 8.5, -6.1, 0.6, 3.65, 6.55, mats["EstucoOcre"])
    add_gable_roof(col, "N4_TechoAlaL", 5.4, -2.75, 6.55, 6.2, 6.7, 2.05, 0.65, 0.58, False, mats["EstucoOcre"], mats)
    add_arcade(col, "N4_Portico2Arcos", -4.2, 2.1, -3.7, 0.14, 2, 3.55, mats, along_y=False)

    # Torre Campanario Toscana de 3 Niveles + Piscina turquesa + Fuente
    add_bell_tower(col, "N4_TorreCampanario", -6.0, 3.6, 0.0, 4.1, 3, mats)
    add_box_bounds(col, "N4_PiscinaBorde", -8.5, 1.9, -9.9, -4.9, 0.14, 0.36, mats["Travertino"])
    add_box_bounds(col, "N4_PiscinaAgua", -8.15, 1.55, -9.55, -5.25, 0.18, 0.38, mats["AguaTurquesa"])
    add_fountain(col, "N4_FuenteLateral", -6.2, -7.4, 0.14, 0.78, mats)
    add_cypress(col, "N4_Cipres1", -11.6, -9.6, 1.4, mats)
    add_cypress(col, "N4_Cipres2", 11.4, -9.4, 1.4, mats)
    add_olive(col, "N4_Olivo1", -11.2, -0.6, 1.25, mats)


def build_level_5(col, mats):
    add_plot_and_connector(col, 5, 34.0, 28.0, mats)
    add_box_bounds(col, "N5_Explanada", -13.2, 13.2, -12.8, -1.5, 0.02, 0.16, mats["Travertino"])
    # Pabellon central monumental + Portico doble altura + Fronton
    add_box_bounds(col, "N5_CentralPB", -5.4, 5.4, -2.6, 6.8, 0.65, 4.10, mats["EstucoCrema"])
    add_box_bounds(col, "N5_CentralPA", -5.2, 5.2, -2.4, 6.6, 4.10, 7.45, mats["EstucoOcre"])
    add_gable_roof(col, "N5_CentralTecho", 0.0, 2.1, 7.45, 10.6, 9.2, 2.55, 0.78, 0.65, True, mats["EstucoOcre"], mats)
    add_arcade(col, "N5_PorticoCentral", -4.4, 4.4, -4.45, 0.16, 3, 3.95, mats, along_y=False)
    add_gable_roof(col, "N5_FrontonCentral", 0.0, -3.6, 7.82, 9.2, 2.6, 1.65, 0.35, 0.45, False, mats["EstucoCrema"], mats)

    # Dos alas laterales simetricas con claustros arqueados
    for tag, ax in (("Izq", -8.0), ("Der", 8.0)):
        add_box_bounds(col, f"N5_AlaPB_{tag}", ax - 2.6, ax + 2.6, -2.2, 6.0, 0.60, 3.85, mats["EstucoCrema"])
        add_box_bounds(col, f"N5_AlaPA_{tag}", ax - 2.5, ax + 2.5, -2.1, 5.9, 3.85, 6.75, mats["EstucoOcre"])
        add_gable_roof(col, f"N5_TechoAla_{tag}", ax, 1.9, 6.75, 5.2, 8.2, 1.95, 0.65, 0.55, False, mats["EstucoOcre"], mats)
        add_arcade(col, f"N5_Claustro_{tag}", ax - 2.5, ax + 2.5, -3.55, 0.16, 2, 3.65, mats, along_y=False)

    # Torre Campanario Imperial de 4 Niveles
    add_bell_tower(col, "N5_TorreImperial", -8.2, 5.0, 0.0, 4.4, 4, mats)

    # Gran Piscina Turquesa Central + Fuente escalonada + Lounge con fogon de terracota
    add_box_bounds(col, "N5_GranPiscinaBorde", -5.75, 5.75, -11.15, -5.85, 0.16, 0.40, mats["Travertino"])
    add_box_bounds(col, "N5_GranPiscinaAgua", -5.38, 5.38, -10.78, -6.22, 0.20, 0.42, mats["AguaTurquesa"])
    add_fountain(col, "N5_GranFuente", 0.0, -8.5, 0.22, 1.05, mats)

    add_box_bounds(col, "N5_PergolaLounge", -12.35, -7.25, -11.12, -6.08, 3.10, 3.25, mats["MaderaOsc"])
    add_cylinder(col, "N5_FogonTerracota", -9.4, -8.2, 0.16, 0.52, 0.78, 0.52, 10, mats["Terracota"])
    add_cylinder(col, "N5_FogonLlama", -9.4, -8.2, 0.68, 0.26, 0.02, 0.65, 5, mats["Fuego"])

    for idx, (cx, cy) in enumerate(((-14.6, -11.4), (14.6, -11.4), (-14.6, 10.8), (14.6, 10.8))):
        add_cypress(col, f"N5_Cipres_{idx+1}", cx, cy, 1.48, mats)
    add_olive(col, "N5_OlivoPatio", 9.6, -8.8, 1.32, mats)
    add_bougainvillea(col, "N5_Buganvilla1", 7.8, -5.2, 0.16, 1.3, mats)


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
        sub = bpy.data.collections.new(f"Casa07_Nivel{lvl}")
        root.children.link(sub)
        fn(sub, mats)
        if lvl > 1:
            sub.hide_viewport = True
            sub.hide_render = True

    print("Casa Estilo 07 (Villa Mediterranea / Hacienda Toscana - 5 Niveles) generada con exito.")


if __name__ == "__main__":
    main()
