# ==============================================================================
# CASA MODULAR 3D - ESTILO 06: FORTALEZA & CASTILLO MEDIEVAL (5 NIVELES)
# Script ejecutable para Blender 3.6+ y Blender 4.x (bpy + bmesh)
# Escala real: 1 unidad = 1 metro | Z arriba | Frente hacia -Y | Conector en +X
# NO borra otros objetos de tu escena: solo reemplaza Casa_Estilo06_CastilloMedieval
# Por defecto deja visible Casa06_Nivel1 y oculta Casa06_Nivel2..Casa06_Nivel5
# ==============================================================================
import bpy
import bmesh
import math
from mathutils import Matrix

ROOT_COLLECTION = "Casa_Estilo06_CastilloMedieval"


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


def get_or_create_mat(name, rgba, roughness=0.86, metallic=0.0, emission_rgba=None, emission_strength=0.0, alpha=1.0):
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
            # Compatible con Blender 4.x ("Emission Color") y fallback Blender 3.6 ("Emission")
            if "Emission Color" in bsdf.inputs:
                bsdf.inputs["Emission Color"].default_value = emission_rgba
            elif "Emission" in bsdf.inputs:
                bsdf.inputs["Emission"].default_value = emission_rgba
            if "Emission Strength" in bsdf.inputs:
                bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def create_materials():
    return {
        "Piedra":       get_or_create_mat("C06_PiedraLabrada", (0.478, 0.502, 0.533, 1.0), 0.92, 0.03),
        "PiedraOscura": get_or_create_mat("C06_PiedraOscura",  (0.302, 0.325, 0.361, 1.0), 0.93, 0.05),
        "PiedraClara":  get_or_create_mat("C06_PiedraClara",   (0.604, 0.627, 0.659, 1.0), 0.88, 0.02),
        "Estuco":       get_or_create_mat("C06_EstucoCrema",   (0.922, 0.882, 0.812, 1.0), 0.86, 0.00),
        "RobleOscuro":  get_or_create_mat("C06_RobleOscuro",   (0.231, 0.149, 0.094, 1.0), 0.82, 0.00),
        "Roble":        get_or_create_mat("C06_RobleCalido",   (0.451, 0.286, 0.157, 1.0), 0.78, 0.00),
        "Pizarra":      get_or_create_mat("C06_TechoPizarra",  (0.157, 0.208, 0.275, 1.0), 0.76, 0.12),
        "Hierro":       get_or_create_mat("C06_HierroForjado", (0.114, 0.129, 0.157, 1.0), 0.44, 0.75),
        "OroBronce":    get_or_create_mat("C06_OroBronce",     (0.839, 0.647, 0.282, 1.0), 0.34, 0.80),
        "Carmesi":      get_or_create_mat("C06_Estandarte",    (0.600, 0.106, 0.106, 1.0), 0.74, 0.00),
        "Empedrado":    get_or_create_mat("C06_Empedrado",     (0.390, 0.415, 0.445, 1.0), 0.90, 0.00),
        "Cesped":       get_or_create_mat("C06_Cesped",        (0.212, 0.357, 0.169, 1.0), 0.93, 0.00),
        "Pino":         get_or_create_mat("C06_PinoMedieval",  (0.133, 0.310, 0.180, 1.0), 0.90, 0.00),
        "FosoAgua":     get_or_create_mat("C06_AguaFoso",      (0.086, 0.294, 0.369, 1.0), 0.12, 0.42, (0.106, 0.361, 0.478, 1.0), 0.30, 0.88),
        "Ventana":      get_or_create_mat("C06_VentanaGotica", (0.114, 0.173, 0.247, 1.0), 0.18, 0.62, (1.0, 0.706, 0.267, 1.0), 1.35),
        "Fuego":        get_or_create_mat("C06_FuegoBrasero",  (1.000, 0.541, 0.141, 1.0), 0.25, 0.00, (1.0, 0.333, 0.000, 1.0), 3.8),
        "Conector":     get_or_create_mat("C06_ConectorMarca", (0.839, 0.647, 0.282, 1.0), 0.45, 0.55),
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


def add_gable_roof(col, prefix, cx, cy, z_base, width_x, depth_y, ridge_h, oh_eave, oh_gable, ridge_along_x, mats):
    """Techo medieval empinado a dos aguas en Z-up."""
    len_r = width_x if ridge_along_x else depth_y
    span = depth_y if ridge_along_x else width_x
    rot_z = 0.0 if ridge_along_x else math.pi * 0.5
    hs = span * 0.5
    hl = len_r * 0.5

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
    link_mesh(col, f"{prefix}_Hastial", bm, mats["Estuco"], (cx, cy, z_base), (0.0, 0.0, rot_z))

    pitch = math.atan2(ridge_h, hs)
    run = hs + oh_eave
    slope_l = run / math.cos(pitch)
    mid_y = run * 0.5
    mid_z = ridge_h - (run * 0.5) * math.tan(pitch) + 0.08
    tot_x = len_r + oh_gable * 2.0
    for tag, sgn in (("F", -1.0), ("T", 1.0)):
        bm_s = bmesh.new()
        bmesh.ops.create_cube(bm_s, size=1.0, matrix=Matrix.Diagonal((tot_x, slope_l, 0.22, 1.0)))
        mat_l = Matrix.Translation((0.0, sgn * mid_y, mid_z)) @ Matrix.Rotation(-sgn * pitch, 4, 'X')
        bmesh.ops.transform(bm_s, matrix=mat_l, verts=bm_s.verts)
        link_mesh(col, f"{prefix}_Faldon_{tag}", bm_s, mats["Pizarra"], (cx, cy, z_base), (0.0, 0.0, rot_z))


def add_battlements(col, prefix, cx, cy, z_base, w, d, merlon_h, mats):
    add_box(col, f"{prefix}_Cornisa", cx, cy, z_base - 0.28, w + 0.42, d + 0.42, 0.28, mats["PiedraOscura"])
    hw, hd = w * 0.5, d * 0.5
    count_x = max(2, int(w / 1.05))
    for i in range(count_x + 1):
        mx = cx - hw + (i / count_x) * w
        add_box(col, f"{prefix}_MF_{i}", mx, cy - hd - 0.06, z_base, 0.48, 0.28, merlon_h, mats["PiedraOscura"])
        add_box(col, f"{prefix}_MT_{i}", mx, cy + hd + 0.06, z_base, 0.48, 0.28, merlon_h, mats["PiedraOscura"])
    count_y = max(2, int(d / 1.05))
    for j in range(1, count_y):
        my = cy - hd + (j / count_y) * d
        add_box(col, f"{prefix}_MI_{j}", cx - hw - 0.06, my, z_base, 0.28, 0.48, merlon_h, mats["PiedraOscura"])
        add_box(col, f"{prefix}_MD_{j}", cx + hw + 0.06, my, z_base, 0.28, 0.48, merlon_h, mats["PiedraOscura"])


def add_round_tower(col, prefix, cx, cy, z_bot, r, h, segs, conical, mats):
    add_cylinder(col, f"{prefix}_Base", cx, cy, z_bot, r * 1.14, r * 1.03, 1.35, segs, mats["PiedraOscura"])
    add_cylinder(col, f"{prefix}_Fuste", cx, cy, z_bot + 1.35, r * 1.02, r, h - 1.35, segs, mats["Piedra"])
    top_z = z_bot + h
    add_cylinder(col, f"{prefix}_Parapeto", cx, cy, top_z - 0.35, r * 1.04, r * 1.14, 0.38, segs, mats["PiedraOscura"])
    if conical:
        cone_h = r * 2.15
        add_cylinder(col, f"{prefix}_TechoConico", cx, cy, top_z, r * 1.28, 0.0, cone_h, segs, mats["Pizarra"])
        add_cylinder(col, f"{prefix}_AgujaOro", cx, cy, top_z + cone_h - 0.08, 0.09, 0.03, 1.15, 6, mats["OroBronce"])
    else:
        for i in range(segs):
            ang = (i / segs) * math.pi * 2.0
            mx = cx + math.cos(ang) * (r * 1.02)
            my = cy + math.sin(ang) * (r * 1.02)
            add_box(col, f"{prefix}_Almena_{i}", mx, my, top_z, 0.34, 0.55, 0.75, mats["PiedraOscura"], (0.0, 0.0, ang))
        add_cylinder(col, f"{prefix}_Mastil", cx, cy, top_z, 0.055, 0.04, 2.4, 6, mats["Hierro"])
        add_box(col, f"{prefix}_Bandera", cx + 0.72, cy, top_z + 1.65, 1.45, 0.05, 0.72, mats["Carmesi"])


def add_window(col, name, cx, cy, z_bot, w, h, facing, mats):
    rot_map = {"front": 0.0, "back": math.pi, "east": math.pi * 0.5, "west": -math.pi * 0.5}
    rz = rot_map[facing]
    add_box(col, f"{name}_Marco", cx, cy, z_bot - 0.08, w + 0.18, 0.14, h + 0.16, mats["PiedraClara"], (0.0, 0.0, rz))
    add_box(col, f"{name}_Vidrio", cx, cy, z_bot, w, 0.18, h, mats["Ventana"], (0.0, 0.0, rz))


def add_brazier(col, name, cx, cy, z_bot, scale, mats):
    s = scale
    add_box(col, f"{name}_Base", cx, cy, z_bot, 0.72 * s, 0.72 * s, 0.18 * s, mats["PiedraOscura"])
    add_cylinder(col, f"{name}_Cuenco", cx, cy, z_bot + 0.18 * s, 0.24 * s, 0.54 * s, 0.95 * s, 8, mats["Hierro"])
    add_cylinder(col, f"{name}_Llama", cx, cy, z_bot + 1.12 * s, 0.30 * s, 0.02, 0.75 * s, 5, mats["Fuego"])


def add_pine(col, name, cx, cy, scale, mats):
    add_cylinder(col, f"{name}_Tronco", cx, cy, 0.0, 0.18 * scale, 0.12 * scale, 1.25 * scale, 6, mats["RobleOscuro"])
    add_cylinder(col, f"{name}_Copa1", cx, cy, 1.0 * scale, 1.15 * scale, 0.0, 2.1 * scale, 7, mats["Pino"])
    add_cylinder(col, f"{name}_Copa2", cx, cy, 2.3 * scale, 0.80 * scale, 0.0, 1.6 * scale, 7, mats["Pino"])


def add_plot_and_connector(col, lvl, pw, pd, mats):
    hw, hd = pw * 0.5, pd * 0.5
    add_box(col, f"N{lvl}_Base", 0.0, 0.0, -0.14, pw + 0.6, pd + 0.6, 0.12, mats["PiedraOscura"])
    add_box(col, f"N{lvl}_Cesped", 0.0, 0.0, -0.02, pw, pd, 0.04, mats["Cesped"])

    gate_h = 2.4 if lvl >= 4 else 1.7
    conn_y = -0.8
    conn_h = 2.5 if lvl == 5 else (1.9 if lvl == 4 else 1.55)

    if lvl >= 2:
        wh = 1.15 if lvl == 2 else (1.75 if lvl == 3 else (2.6 if lvl == 4 else 3.2))
        segs = [
            ("FI", -hw, -gate_h, -hd - 0.35, -hd + 0.35),
            ("FD", gate_h, hw, -hd - 0.35, -hd + 0.35),
            ("T", -hw, hw, hd - 0.35, hd + 0.35),
            ("I", -hw - 0.35, -hw + 0.35, -hd, hd),
        ]
        if lvl >= 3:
            segs.append(("DA", hw - 0.35, hw + 0.35, -hd, conn_y - conn_h))
            segs.append(("DB", hw - 0.35, hw + 0.35, conn_y + conn_h, hd))
        else:
            segs.append(("D", hw - 0.35, hw + 0.35, -hd, hd))
        for tag, x1, x2, y1, y2 in segs:
            add_box_bounds(col, f"N{lvl}_Muralla_{tag}", x1, x2, y1, y2, 0.0, wh, mats["Piedra"])

    # Conector lateral empedrado en +X (Niveles 3, 4 y 5)
    if lvl >= 3:
        start_x = 6.8 if lvl == 3 else (8.6 if lvl == 4 else 10.4)
        end_x = hw + 3.0
        path_w = 4.2 if lvl == 5 else (3.2 if lvl == 4 else 2.6)
        add_box_bounds(col, f"N{lvl}_Conector_Calzada", start_x, end_x, conn_y - path_w * 0.5, conn_y + path_w * 0.5, 0.02, 0.11, mats["Empedrado"])
        add_box_bounds(col, f"N{lvl}_Conector_AcopleX", end_x - 0.25, end_x, conn_y - path_w * 0.5, conn_y + path_w * 0.5, 0.11, 0.15, mats["Conector"])

        if lvl == 3:
            px = hw + 0.45
            for idx, py in enumerate((conn_y - 1.75, conn_y + 1.75)):
                add_box(col, f"N3_PilarConector_{idx}", px, py, 0.02, 0.78, 0.78, 2.35, mats["PiedraOscura"])
                add_cylinder(col, f"N3_AntorchaConector_{idx}", px, py, 2.38, 0.10, 0.02, 0.50, 5, mats["Fuego"])
        elif lvl == 4:
            px = hw + 0.25
            add_box(col, "N4_PorticoPilar1", px, conn_y - 1.95, 0.0, 1.05, 1.05, 3.8, mats["Piedra"])
            add_box(col, "N4_PorticoPilar2", px, conn_y + 1.95, 0.0, 1.05, 1.05, 3.8, mats["Piedra"])
            add_box(col, "N4_PorticoArco", px, conn_y, 3.65, 1.15, 5.1, 0.95, mats["Piedra"])
            add_battlements(col, "N4_PorticoAlmenas", px, conn_y, 4.6, 1.15, 5.1, 0.58, mats)
        elif lvl == 5:
            px = hw + 0.35
            add_box(col, "N5_GranPortonT1", px, conn_y - 2.65, 0.0, 1.85, 1.85, 5.6, mats["Piedra"])
            add_box(col, "N5_GranPortonT2", px, conn_y + 2.65, 0.0, 1.85, 1.85, 5.6, mats["Piedra"])
            add_battlements(col, "N5_PortonAlmenas1", px, conn_y - 2.65, 5.6, 1.85, 1.85, 0.65, mats)
            add_battlements(col, "N5_PortonAlmenas2", px, conn_y + 2.65, 5.6, 1.85, 1.85, 0.65, mats)
            add_box(col, "N5_GranPortonPuente", px, conn_y, 4.25, 1.55, 4.2, 1.25, mats["Piedra"])
            add_battlements(col, "N5_PortonAlmenasC", px, conn_y, 5.5, 1.55, 4.2, 0.62, mats)


def build_level_1(col, mats):
    add_plot_and_connector(col, 1, 16.0, 15.0, mats)
    add_box(col, "N1_BasePiedra", 0.0, 0.0, 0.0, 8.7, 7.7, 1.35, mats["Piedra"])
    add_box(col, "N1_EntramadoEstuco", 0.0, 0.0, 1.35, 8.5, 7.5, 1.75, mats["Estuco"])
    add_box(col, "N1_VigaHorizontal", 0.0, 0.0, 2.94, 8.62, 7.62, 0.16, mats["RobleOscuro"])
    add_gable_roof(col, "N1_TechoPizarra", 0.0, 0.0, 3.10, 8.5, 7.5, 2.15, 0.65, 0.55, True, mats)
    add_box(col, "N1_Chimenea", -4.55, 0.8, 0.0, 1.15, 1.25, 5.45, mats["PiedraOscura"])
    add_box(col, "N1_PuertaRoble", 0.2, -3.82, 0.05, 1.35, 0.22, 2.25, mats["Roble"])
    add_cylinder(col, "N1_AntorchaFuego", 1.28, -4.02, 2.05, 0.11, 0.02, 0.36, 5, mats["Fuego"])
    add_window(col, "N1_WinFI", -2.55, -3.80, 1.30, 1.25, 1.18, "front", mats)
    add_window(col, "N1_WinFD", 2.75, -3.80, 1.30, 1.25, 1.18, "front", mats)
    add_cylinder(col, "N1_Pozo", 5.6, -2.2, 0.02, 0.78, 0.72, 0.85, 8, mats["Piedra"])
    add_pine(col, "N1_Pino1", -6.1, -5.2, 1.05, mats)
    add_pine(col, "N1_Pino2", 6.2, 4.5, 1.15, mats)


def build_level_2(col, mats):
    add_plot_and_connector(col, 2, 20.0, 18.0, mats)
    add_box(col, "N2_PB_Piedra", 0.4, 0.0, 0.0, 10.6, 8.1, 3.15, mats["Piedra"])
    add_box(col, "N2_VoladizoViga", 0.4, 0.0, 3.05, 11.2, 8.7, 0.22, mats["RobleOscuro"])
    add_box(col, "N2_PA_Entramado", 0.4, 0.0, 3.25, 11.0, 8.5, 2.55, mats["Estuco"])
    add_gable_roof(col, "N2_Techo", 0.4, 0.0, 5.80, 11.0, 8.5, 2.25, 0.65, 0.55, True, mats)
    add_box(col, "N2_Buhardilla", 0.4, -2.85, 6.05, 2.1, 2.0, 1.25, mats["Estuco"])
    add_round_tower(col, "N2_TorretaAlmenada", -5.2, 3.6, 0.0, 1.95, 7.4, 8, False, mats)
    add_box(col, "N2_Puerta", 0.4, -4.08, 0.05, 1.65, 0.24, 2.45, mats["Roble"])
    add_window(col, "N2_WinPA_C", 0.4, -4.28, 3.85, 1.55, 1.30, "front", mats)
    add_pine(col, "N2_Pino1", -7.8, -6.2, 1.15, mats)
    add_pine(col, "N2_Pino2", 7.8, -6.0, 1.15, mats)


def build_level_3(col, mats):
    add_plot_and_connector(col, 3, 24.0, 20.0, mats)
    add_box_bounds(col, "N3_PB_Princ", -3.2, 5.4, -3.8, 4.4, 0.65, 3.65, mats["Piedra"])
    add_box(col, "N3_PA_Princ", 1.1, 0.3, 3.65, 8.9, 8.5, 2.75, mats["Estuco"])
    add_gable_roof(col, "N3_TechoPrinc", 1.1, 0.3, 6.40, 8.9, 8.5, 2.45, 0.72, 0.60, True, mats)
    add_round_tower(col, "N3_TorreonConico", 5.6, 2.4, 0.0, 2.45, 6.8, 8, True, mats)

    # Ala lateral izquierda + Galeria de madera
    add_box_bounds(col, "N3_AlaGuardiaPB", -8.4, -3.2, -2.8, 3.4, 0.60, 3.65, mats["Piedra"])
    add_box(col, "N3_AlaGuardiaPA", -5.8, 0.3, 3.65, 5.2, 6.2, 2.35, mats["Estuco"])
    add_gable_roof(col, "N3_TechoAla", -5.8, 0.3, 6.00, 5.2, 6.2, 1.85, 0.55, 0.55, False, mats)
    add_box_bounds(col, "N3_GaleriaMadera", -8.4, -3.2, -4.15, -2.8, 3.50, 3.72, mats["Roble"])

    add_box(col, "N3_PuertaFort", 1.1, -3.85, 0.10, 1.95, 0.25, 2.75, mats["Roble"])
    add_box(col, "N3_Estandarte1", -1.65, -4.04, 3.85, 0.85, 0.06, 2.25, mats["Carmesi"])
    add_box(col, "N3_Estandarte2", 3.85, -4.04, 3.85, 0.85, 0.06, 2.25, mats["Carmesi"])
    add_box_bounds(col, "N3_PatioEmpedrado", -3.4, 5.6, -10.0, -4.0, 0.02, 0.10, mats["Empedrado"])
    add_brazier(col, "N3_Brasero1", -1.8, -6.6, 0.10, 1.05, mats)
    add_brazier(col, "N3_Brasero2", 4.0, -6.6, 0.10, 1.05, mats)


def build_level_4(col, mats):
    add_plot_and_connector(col, 4, 28.0, 24.0, mats)
    # Fortaleza en L + Contrafuertes
    add_box_bounds(col, "N4_BloquePrinc", -4.6, 8.4, -1.8, 5.6, 0.85, 6.85, mats["Piedra"])
    add_battlements(col, "N4_AlmenasPrinc", 1.9, 1.9, 6.85, 13.0, 7.4, 0.75, mats)
    add_gable_roof(col, "N4_TechoPrinc", 2.6, 1.9, 6.85, 10.6, 6.2, 2.45, 0.55, 0.55, True, mats)
    add_box_bounds(col, "N4_AlaL", 2.0, 8.4, -5.2, 1.0, 0.85, 6.85, mats["Piedra"])
    add_battlements(col, "N4_AlmenasAla", 5.2, -2.1, 6.85, 6.4, 6.2, 0.75, mats)

    # Torre del Homenaje cuadrada + Torre circular conica
    add_box(col, "N4_TorreHomenaje", -5.8, 3.4, 0.0, 5.0, 5.0, 11.8, mats["Piedra"])
    add_battlements(col, "N4_HomenajeAlmenas", -5.8, 3.4, 11.8, 5.0, 5.0, 0.88, mats)
    add_cylinder(col, "N4_HomenajeMastil", -5.8, 3.4, 11.8, 0.06, 0.04, 3.2, 6, mats["Hierro"])
    add_box(col, "N4_HomenajeBandera", -4.75, 3.4, 14.0, 2.1, 0.06, 0.95, mats["Carmesi"])
    add_round_tower(col, "N4_TorreCircular", 8.4, -5.0, 0.0, 2.45, 8.2, 12, True, mats)

    # Foso frontal + Puente levadizo + 4 braseros
    add_box_bounds(col, "N4_FosoAgua", -11.6, 11.6, -10.4, -6.8, 0.02, 0.14, mats["FosoAgua"])
    add_box_bounds(col, "N4_PuenteLevadizo", -3.0, 0.2, -10.75, -6.45, 0.18, 0.38, mats["Roble"])
    add_box(col, "N4_PuertaRastrillo", -1.4, -1.85, 0.12, 2.5, 0.28, 3.2, mats["Hierro"])
    for idx, (bx, by) in enumerate(((-4.6, -5.2), (1.4, -5.2), (-3.5, -11.2), (0.7, -11.2))):
        add_brazier(col, f"N4_Brasero_{idx+1}", bx, by, 0.10, 1.02, mats)


def build_level_5(col, mats):
    add_plot_and_connector(col, 5, 34.0, 28.0, mats)
    # Gran Alcazar Central + Alas simetricas
    add_box_bounds(col, "N5_ZocaloImperial", -10.8, 10.8, -4.2, 7.2, 0.0, 1.25, mats["PiedraOscura"])
    add_box_bounds(col, "N5_AlcazarCentral", -5.8, 5.8, -3.8, 6.8, 1.25, 9.6, mats["Piedra"])
    add_battlements(col, "N5_AlcazarAlmenas", 0.0, 1.5, 9.6, 11.6, 10.6, 0.85, mats)
    for tag, ax in (("Izq", -8.05), ("Der", 8.05)):
        add_box(col, f"N5_Ala_{tag}", ax, 1.5, 1.25, 4.9, 9.4, 6.15, mats["Piedra"])
        add_battlements(col, f"N5_AlaAlmenas_{tag}", ax, 1.5, 7.4, 4.9, 9.4, 0.72, mats)
        add_window(col, f"N5_AlaWin_{tag}", ax, -3.24, 4.4, 1.9, 2.2, "front", mats)

    # Torre del Homenaje Central Monumental (17.8m)
    add_box(col, "N5_TorreHomenaje", 0.0, 1.8, 9.6, 6.2, 6.2, 4.4, mats["Piedra"])
    add_battlements(col, "N5_HomenajeAlmenas", 0.0, 1.8, 14.0, 6.2, 6.2, 0.85, mats)
    add_window(col, "N5_HomenajeWin", 0.0, -1.32, 10.7, 2.1, 2.4, "front", mats)
    add_cylinder(col, "N5_HomenajeChapitel", 0.0, 1.8, 14.0, 4.4, 0.0, 3.85, 4, mats["Pizarra"], math.pi / 4.0)
    add_cylinder(col, "N5_EstandarteMastil", 0.0, 1.8, 17.75, 0.07, 0.04, 2.8, 6, mats["Hierro"])
    add_box(col, "N5_EstandarteReal", 1.25, 1.8, 19.3, 2.45, 0.06, 1.1, mats["Carmesi"])

    # 4 Torres Esquineras (2 conicas + 2 almenadas)
    add_round_tower(col, "N5_TorreFI", -10.5, -3.4, 0.0, 2.45, 9.0, 12, True, mats)
    add_round_tower(col, "N5_TorreFD", 10.5, -3.4, 0.0, 2.45, 9.0, 12, True, mats)
    add_round_tower(col, "N5_TorreTI", -10.5, 6.4, 0.0, 2.65, 11.4, 10, False, mats)
    add_round_tower(col, "N5_TorreTD", 10.5, 6.4, 0.0, 2.65, 11.4, 10, False, mats)

    # Doble Torreon de entrada + Foso completo + Puente arqueado + Braseros monumentales
    add_box(col, "N5_TorreonEnt1", -2.55, -4.65, 0.0, 2.1, 2.1, 6.2, mats["PiedraOscura"])
    add_box(col, "N5_TorreonEnt2", 2.55, -4.65, 0.0, 2.1, 2.1, 6.2, mats["PiedraOscura"])
    add_box(col, "N5_RastrilloCentral", 0.0, -4.55, 0.14, 2.8, 0.25, 3.7, mats["Hierro"])
    add_box_bounds(col, "N5_PatioDelantero", -10.2, 10.2, -7.8, -3.8, 0.02, 0.14, mats["Empedrado"])
    add_box_bounds(col, "N5_FosoFrontal", -14.2, 14.2, -11.6, -7.8, 0.02, 0.16, mats["FosoAgua"])
    add_box_bounds(col, "N5_FosoLateral", -14.2, -11.4, -7.8, 9.8, 0.02, 0.16, mats["FosoAgua"])
    for i in range(9):
        t = i / 8.0
        py = -7.7 - t * 4.2
        pz = 0.16 + math.sin(t * math.pi) * 0.52
        add_box(col, f"N5_PuenteTramo_{i}", 0.0, py, pz, 3.4, 0.62, 0.24, mats["Empedrado"])
    for idx, (bx, by) in enumerate(((-4.8, -6.2), (4.8, -6.2), (-3.2, -12.6), (3.2, -12.6))):
        add_brazier(col, f"N5_BraseroImperial_{idx+1}", bx, by, 0.12, 1.22, mats)
    add_pine(col, "N5_Pino1", -15.2, -12.2, 1.45, mats)
    add_pine(col, "N5_Pino2", 14.8, -12.0, 1.40, mats)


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
        sub = bpy.data.collections.new(f"Casa06_Nivel{lvl}")
        root.children.link(sub)
        fn(sub, mats)
        if lvl > 1:
            sub.hide_viewport = True
            sub.hide_render = True

    print("Casa Estilo 06 (Fortaleza & Castillo Medieval - 5 Niveles) generada con exito.")


if __name__ == "__main__":
    main()
