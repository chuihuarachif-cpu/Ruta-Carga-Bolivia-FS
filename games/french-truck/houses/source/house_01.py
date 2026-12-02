# ==============================================================================
# CASA MODULAR 3D - ESTILO 01: RESIDENCIAL CLASICA (5 NIVELES)
# Script ejecutable para Blender 3.6+ / 4.x (bpy + bmesh)
# Escala real: 1 unidad = 1 metro | Centrada en (0, 0, 0) | Frente hacia -Y
# Sin interior | Sin vehiculos | Listo para exportar a Godot / GLB
# ==============================================================================
import bpy
import bmesh
import math
from mathutils import Matrix

ROOT_COLLECTION = "Casa_Estilo01_ResidencialClasica"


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


def get_or_create_mat(name, rgba, roughness=0.82, metallic=0.0, emission_color=None, emission_strength=0.0):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Metallic"].default_value = metallic
        if emission_color is not None and emission_strength > 0.0:
            if "Emission Color" in bsdf.inputs:
                bsdf.inputs["Emission Color"].default_value = emission_color
            elif "Emission" in bsdf.inputs:
                bsdf.inputs["Emission"].default_value = emission_color
            if "Emission Strength" in bsdf.inputs:
                bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def create_materials():
    return {
        "Estuco":          get_or_create_mat("Estuco",          (0.92, 0.90, 0.85, 1.0), 0.84),
        "EstucoCrema":     get_or_create_mat("EstucoCrema",     (0.86, 0.80, 0.70, 1.0), 0.84),
        "Terracota":       get_or_create_mat("Terracota",       (0.60, 0.25, 0.16, 1.0), 0.82),
        "Piedra":          get_or_create_mat("Piedra",          (0.38, 0.41, 0.47, 1.0), 0.92),
        "PiedraOscura":    get_or_create_mat("PiedraOscura",    (0.24, 0.27, 0.32, 1.0), 0.92),
        "Teja":            get_or_create_mat("Teja",            (0.14, 0.17, 0.22, 1.0), 0.76),
        "Madera":          get_or_create_mat("Madera",          (0.36, 0.18, 0.08, 1.0), 0.74),
        "MaderaOscura":    get_or_create_mat("MaderaOscura",    (0.20, 0.10, 0.05, 1.0), 0.78),
        "Vidrio_DiaNoche": get_or_create_mat("Vidrio_DiaNoche", (0.16, 0.30, 0.45, 1.0), 0.18, 0.55, (1.0, 0.80, 0.42, 1.0), 0.85),
        "Metal":           get_or_create_mat("Metal",           (0.09, 0.12, 0.17, 1.0), 0.42, 0.65),
        "Cesped":          get_or_create_mat("Cesped",          (0.18, 0.40, 0.10, 1.0), 0.94),
        "Concreto":        get_or_create_mat("Concreto",        (0.62, 0.66, 0.72, 1.0), 0.88),
        "LuzCalida":       get_or_create_mat("LuzCalida",       (1.00, 0.92, 0.72, 1.0), 0.20, 0.0, (1.0, 0.78, 0.35, 1.0), 3.0),
        "Follaje":         get_or_create_mat("Follaje",         (0.12, 0.34, 0.12, 1.0), 0.88),
        "Moldura":         get_or_create_mat("Moldura",         (0.86, 0.88, 0.92, 1.0), 0.70),
        "Conector":        get_or_create_mat("Conector",        (0.95, 0.60, 0.05, 1.0), 0.55),
    }


def link_mesh_obj(col, name, bm, mat, loc=(0.0, 0.0, 0.0), rot=(0.0, 0.0, 0.0)):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = loc
    obj.rotation_euler = rot
    obj.data.materials.append(mat)
    col.objects.link(obj)
    return obj


def add_box(col, name, cx, cy, z_bot, sx, sy, sz, mat, rot_x=0.0, rot_y=0.0, rot_z=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Diagonal((sx, sy, sz, 1.0)))
    return link_mesh_obj(col, name, bm, mat, (cx, cy, z_bot + sz * 0.5), (rot_x, rot_y, rot_z))


def add_box_bounds(col, name, x1, x2, y1, y2, z1, z2, mat):
    sx, sy, sz = abs(x2 - x1), abs(y2 - y1), abs(z2 - z1)
    cx, cy, z_bot = (x1 + x2) * 0.5, (y1 + y2) * 0.5, min(z1, z2)
    return add_box(col, name, cx, cy, z_bot, sx, sy, sz, mat)


def add_cylinder(col, name, cx, cy, z_bot, r_bot, r_top, h, segs, mat):
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=segs,
        radius1=r_bot,
        radius2=r_top,
        depth=h,
    )
    return link_mesh_obj(col, name, bm, mat, (cx, cy, z_bot + h * 0.5))


def add_gable_roof(col, prefix, cx, cy, z_base, width_x, depth_y, ridge_h, oh_x, oh_y, ridge_along_x, roof_mat, gable_mat):
    """Construye un techo a dos aguas (prisma triangular + 2 faldones con alero + cumbrera)."""
    len_ridge = width_x if ridge_along_x else depth_y
    span = depth_y if ridge_along_x else width_x
    oh_ridge = oh_x if ridge_along_x else oh_y
    oh_eave = oh_y if ridge_along_x else oh_x
    rot_z = 0.0 if ridge_along_x else math.pi * 0.5

    half_l = len_ridge * 0.5
    half_s = span * 0.5

    # 1. Prisma triangular (timpanos)
    bm = bmesh.new()
    v0 = bm.verts.new((-half_l, -half_s, 0.0))
    v1 = bm.verts.new((-half_l,  half_s, 0.0))
    v2 = bm.verts.new((-half_l,  0.0,    ridge_h))
    v3 = bm.verts.new(( half_l, -half_s, 0.0))
    v4 = bm.verts.new(( half_l,  half_s, 0.0))
    v5 = bm.verts.new(( half_l,  0.0,    ridge_h))
    bm.faces.new((v0, v2, v1))
    bm.faces.new((v3, v4, v5))
    bm.faces.new((v0, v3, v5, v2))
    bm.faces.new((v1, v2, v5, v4))
    bm.faces.new((v0, v1, v4, v3))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    link_mesh_obj(col, f"{prefix}_Timpano", bm, gable_mat, (cx, cy, z_base), (0.0, 0.0, rot_z))

    # 2. Dos faldones inclinados con alero
    pitch = math.atan2(ridge_h, half_s)
    total_run = half_s + oh_eave
    slope_len = total_run / math.cos(pitch)
    mid_y = total_run * 0.5
    mid_z = ridge_h - (total_run * 0.5) * math.tan(pitch) + 0.10
    slab_x = len_ridge + oh_ridge * 2.0
    slab_t = 0.22

    for side, sgn in (("Frente", -1.0), ("Atras", 1.0)):
        bm_s = bmesh.new()
        bmesh.ops.create_cube(bm_s, size=1.0, matrix=Matrix.Diagonal((slab_x, slope_len, slab_t, 1.0)))
        mat_local = Matrix.Translation((0.0, sgn * mid_y, mid_z)) @ Matrix.Rotation(-sgn * pitch, 4, 'X')
        bmesh.ops.transform(bm_s, matrix=mat_local, verts=bm_s.verts)
        link_mesh_obj(col, f"{prefix}_Faldon_{side}", bm_s, roof_mat, (cx, cy, z_base), (0.0, 0.0, rot_z))

    # 3. Cumbrera
    bm_r = bmesh.new()
    bmesh.ops.create_cube(bm_r, size=1.0, matrix=Matrix.Diagonal((slab_x + 0.06, 0.30, 0.22, 1.0)))
    bmesh.ops.transform(bm_r, matrix=Matrix.Translation((0.0, 0.0, ridge_h + 0.12)), verts=bm_r.verts)
    link_mesh_obj(col, f"{prefix}_Cumbrera", bm_r, roof_mat, (cx, cy, z_base), (0.0, 0.0, rot_z))


def add_window(col, name, cx, cy, cz, w, h, facing, mats):
    """facing: 'front'(-Y), 'back'(+Y), 'east'(+X), 'west'(-X)"""
    rot_map = {"front": 0.0, "back": math.pi, "east": math.pi * 0.5, "west": -math.pi * 0.5}
    rz = rot_map[facing]
    add_box(col, f"{name}_Marco", cx, cy, cz - h * 0.5 - 0.08, w + 0.16, 0.14, h + 0.16, mats["Metal"], rot_z=rz)
    add_box(col, f"{name}_Vidrio", cx, cy, cz - h * 0.5, w, 0.17, h, mats["Vidrio_DiaNoche"], rot_z=rz)


def add_door(col, name, cx, cy, z_bot, w, h, mats, is_double=False):
    add_box(col, f"{name}_Marco", cx, cy, z_bot, w + 0.22, 0.18, h + 0.14, mats["Moldura"])
    mat_leaf = mats["MaderaOscura"] if is_double else mats["Madera"]
    add_box(col, f"{name}_Hoja", cx, cy - 0.02, z_bot, w, 0.20, h, mat_leaf)


def add_bush(col, name, cx, cy, scale, mats):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.55 * scale)
    bmesh.ops.scale(bm, vec=(1.15, 1.15, 0.82), verts=bm.verts)
    link_mesh_obj(col, name, bm, mats["Follaje"], (cx, cy, 0.42 * scale))


def add_tree(col, name, cx, cy, scale, mats):
    add_cylinder(col, f"{name}_Tronco", cx, cy, 0.0, 0.22 * scale, 0.14 * scale, 1.9 * scale, 6, mats["MaderaOscura"])
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1.15 * scale)
    link_mesh_obj(col, f"{name}_Copa", bm, mats["Follaje"], (cx, cy, 2.55 * scale))


def add_plot_and_fence(col, lvl, pw, pd, mats, garage=None):
    hw, hd = pw * 0.5, pd * 0.5
    # Base terreno verde + borde concreto (Frente hacia -Y en Blender)
    add_box(col, f"N{lvl}_BaseConcreto", 0.0, 0.0, -0.14, pw + 0.5, pd + 0.5, 0.12, mats["PiedraOscura"])
    add_box(col, f"N{lvl}_Cesped", 0.0, 0.0, -0.02, pw, pd, 0.04, mats["Cesped"])

    walk_w = 2.4 if lvl >= 4 else (2.0 if lvl == 3 else 1.5)
    add_box_bounds(col, f"N{lvl}_CaminoFrontal", -walk_w * 0.5, walk_w * 0.5, -hd - 0.35, -3.5, 0.02, 0.07, mats["Concreto"])

    wall_h = 0.22 if lvl == 1 else (0.95 if lvl <= 3 else (1.15 if lvl == 4 else 1.85))
    wall_mat = mats["Concreto"] if lvl == 1 else (mats["Follaje"] if lvl == 2 else mats["Piedra"])
    gate_half = 1.5 if lvl >= 4 else 1.25

    # Dos accesos independientes, peatonal y vehicular, recortados en el cerco.
    gaps = [(-gate_half, gate_half)]
    if garage:
        gx, width = garage
        gaps.append((gx - width / 2, gx + width / 2))
    cursor = -hw
    for left, right in sorted(gaps):
        left, right = max(-hw, left), min(hw, right)
        if left > cursor:
            add_box_bounds(col, f"N{lvl}_Cerco_Frente", cursor, left, -hd - 0.15, -hd + 0.15, 0.0, wall_h, wall_mat)
        cursor = max(cursor, right)
    if cursor < hw:
        add_box_bounds(col, f"N{lvl}_Cerco_Frente", cursor, hw, -hd - 0.15, -hd + 0.15, 0.0, wall_h, wall_mat)
    # Trasera (+Y) e Izquierda (-X)
    add_box_bounds(col, f"N{lvl}_Cerco_Trasero", -hw, hw, hd - 0.15, hd + 0.15, 0.0, wall_h, wall_mat)
    add_box_bounds(col, f"N{lvl}_Cerco_Izq", -hw - 0.15, -hw + 0.15, -hd, hd, 0.0, wall_h, wall_mat)

    # Derecha (+X): con abertura y conector pavimentado en Niveles 4 y 5
    if lvl >= 4:
        conn_y = -0.8 if lvl == 4 else -1.0
        add_box_bounds(col, f"N{lvl}_Cerco_DerA", hw - 0.15, hw + 0.15, -hd, conn_y - 1.4, 0.0, wall_h, wall_mat)
        add_box_bounds(col, f"N{lvl}_Cerco_DerB", hw - 0.15, hw + 0.15, conn_y + 1.4, hd, 0.0, wall_h, wall_mat)
        house_x = 9.5 if lvl == 5 else 8.0
        add_box_bounds(col, f"N{lvl}_Conector_PatioAutos", house_x, hw + 2.2, conn_y - 1.2, conn_y + 1.2, 0.02, 0.08, mats["Concreto"])
        add_box_bounds(col, f"N{lvl}_Conector_Marca", hw + 1.85, hw + 2.2, conn_y - 1.2, conn_y + 1.2, 0.08, 0.10, mats["Conector"])
    else:
        add_box_bounds(col, f"N{lvl}_Cerco_Der", hw - 0.15, hw + 0.15, -hd, hd, 0.0, wall_h, wall_mat)


def build_level_1(col, mats):
    add_plot_and_fence(col, 1, 16.0, 14.0, mats)
    add_box(col, "N1_Zocalo", 0.0, 0.0, 0.0, 8.2, 7.2, 0.35, mats["Piedra"])
    add_box(col, "N1_Cuerpo_1Piso", 0.0, 0.0, 0.35, 8.0, 7.0, 2.75, mats["Estuco"])
    # Cubierta de dos aguas con aleros para dar escala residencial al primer nivel.
    add_gable_roof(col, "N1_Techo", 0.0, 0.0, 3.10, 8.0, 7.0, 1.15, 0.48, 0.48, True, mats["Teja"], mats["Estuco"])

    add_door(col, "N1_Puerta", 0.9, -3.5, 0.35, 1.05, 2.15, mats)
    add_box(col, "N1_Escalon", 0.9, -4.05, 0.0, 1.8, 1.1, 0.32, mats["Concreto"])
    add_box(col, "N1_Alero", 0.9, -4.05, 2.58, 2.0, 1.15, 0.14, mats["Teja"])
    add_box(col, "N1_Lampara", 1.75, -3.62, 2.15, 0.16, 0.16, 0.24, mats["LuzCalida"])

    add_window(col, "N1_Win_Frente", -1.75, -3.52, 1.75, 1.65, 1.25, "front", mats)
    add_window(col, "N1_Win_Der", 4.02, 0.0, 1.75, 1.8, 1.25, "east", mats)
    add_window(col, "N1_Win_Izq", -4.02, 0.0, 1.75, 1.8, 1.25, "west", mats)
    add_bush(col, "N1_Arbusto1", -3.2, -4.4, 1.0, mats)
    add_bush(col, "N1_Arbusto2", 3.2, -4.4, 0.95, mats)


def build_level_2(col, mats):
    add_plot_and_fence(col, 2, 18.0, 16.0, mats)
    add_box(col, "N2_Zocalo", 0.0, 0.0, 0.0, 10.24, 8.24, 0.55, mats["Piedra"])
    add_box(col, "N2_Cuerpo_2Pisos", 0.0, 0.0, 0.55, 10.0, 8.0, 4.90, mats["EstucoCrema"])
    add_box(col, "N2_Cornisa", 0.0, 0.0, 2.95, 10.28, 8.28, 0.22, mats["Moldura"])
    add_gable_roof(col, "N2_Techo", 0.0, 0.0, 5.45, 10.0, 8.0, 1.35, 0.55, 0.55, True, mats["Teja"], mats["EstucoCrema"])

    # Porche + Balcon 2do piso
    add_box(col, "N2_PorcheBase", 0.0, -4.85, 0.0, 5.4, 1.7, 0.45, mats["Concreto"])
    add_box(col, "N2_ColumnaIzq", -2.35, -5.45, 0.45, 0.34, 0.34, 2.65, mats["Moldura"])
    add_box(col, "N2_ColumnaDer", 2.35, -5.45, 0.45, 0.34, 0.34, 2.65, mats["Moldura"])
    add_box(col, "N2_BalconLosa", 0.0, -4.85, 3.05, 5.6, 1.75, 0.22, mats["Concreto"])
    add_box_bounds(col, "N2_BalconBaranda", -2.65, 2.65, -5.65, -5.58, 3.27, 4.25, mats["Metal"])

    add_door(col, "N2_Puerta", 0.0, -4.0, 0.45, 1.25, 2.25, mats)
    add_window(col, "N2_BalconPuerta", 0.0, -4.02, 4.25, 2.1, 1.9, "front", mats)
    for sx in (-3.3, 3.3):
        add_window(col, f"N2_WinPB_{sx}", sx, -4.02, 1.80, 1.4, 1.3, "front", mats)
        add_window(col, f"N2_WinPA_{sx}", sx, -4.02, 4.30, 1.35, 1.25, "front", mats)
    add_window(col, "N2_WinDerPB", 5.02, 0.6, 1.80, 1.6, 1.3, "east", mats)
    add_window(col, "N2_WinDerPA", 5.02, 0.6, 4.30, 1.6, 1.25, "east", mats)
    add_window(col, "N2_WinIzqPB", -5.02, -0.4, 1.80, 1.6, 1.3, "west", mats)
    add_window(col, "N2_WinIzqPA", -5.02, -0.4, 4.30, 1.6, 1.25, "west", mats)

    for lx in (-1.15, 1.15):
        add_box(col, f"N2_Aplique_{lx}", lx, -4.12, 2.20, 0.16, 0.16, 0.24, mats["LuzCalida"])
        add_box(col, f"N2_FarolJardin_{lx}", lx * 1.2, -6.9, 0.0, 0.18, 0.18, 0.95, mats["LuzCalida"])


def build_level_3(col, mats):
    add_plot_and_fence(col, 3, 22.0, 18.0, mats)
    add_box_bounds(col, "N3_ZocaloPrinc", -6.9, 2.4, -3.9, 4.35, 0.0, 0.55, mats["Piedra"])
    add_box_bounds(col, "N3_CuerpoPB", -6.82, 2.30, -3.81, 4.26, 0.55, 3.05, mats["Terracota"])
    add_box_bounds(col, "N3_CuerpoPA", -6.75, 2.25, -3.75, 4.20, 3.05, 5.65, mats["EstucoCrema"])
    add_box_bounds(col, "N3_Cornisa", -6.95, 2.45, -3.93, 4.38, 3.05, 3.28, mats["Moldura"])
    add_gable_roof(col, "N3_TechoPrinc", -2.25, 0.225, 5.65, 9.0, 7.95, 1.55, 0.55, 0.55, True, mats["Teja"], mats["EstucoCrema"])

    # Ala lateral derecha + Terraza superior
    add_box_bounds(col, "N3_AlaDer", 2.25, 6.75, -3.3, 3.6, 0.55, 3.25, mats["Estuco"])
    add_box_bounds(col, "N3_TerrazaLosa", 2.25, 6.95, -3.45, 3.75, 3.18, 3.38, mats["Concreto"])
    add_box_bounds(col, "N3_TerrazaBarandaF", 2.35, 6.80, -3.40, -3.32, 3.38, 4.35, mats["Metal"])
    add_box_bounds(col, "N3_TerrazaBarandaD", 6.75, 6.83, -3.40, 3.62, 3.38, 4.35, mats["Metal"])

    # Chimenea lateral
    add_box_bounds(col, "N3_Chimenea", -7.45, -6.65, -0.35, 1.1, 0.0, 7.75, mats["PiedraOscura"])

    # Porche 4 columnas
    add_box_bounds(col, "N3_PorcheBase", -6.2, 1.7, -5.6, -3.75, 0.0, 0.45, mats["Concreto"])
    add_box_bounds(col, "N3_PorcheTecho", -6.35, 1.85, -5.8, -3.75, 3.15, 3.42, mats["Teja"])
    for cx in (-5.85, -3.75, -0.75, 1.35):
        add_box(col, f"N3_Col_{cx}", cx, -5.35, 0.45, 0.34, 0.34, 2.7, mats["Moldura"])

    add_door(col, "N3_Puerta", -2.25, -3.81, 0.45, 1.35, 2.3, mats)
    for x in (-5.4, 0.9):
        add_window(col, f"N3_WinPB_{x}", x, -3.83, 1.8, 1.25, 1.3, "front", mats)
        add_window(col, f"N3_WinPA_{x}", x, -3.77, 4.45, 1.25, 1.4, "front", mats)
    add_window(col, "N3_WinAla", 4.5, -3.32, 1.90, 2.2, 1.45, "front", mats)
    add_window(col, "N3_WinTerraza", 2.27, 0.2, 4.45, 2.1, 2.0, "east", mats)
    add_tree(col, "N3_Arbol1", -8.5, -5.2, 1.05, mats)
    add_tree(col, "N3_Arbol2", 8.6, 5.2, 1.1, mats)


def build_level_4(col, mats):
    add_plot_and_fence(col, 4, 26.0, 22.0, mats)
    # Planta en L de 2 pisos completos
    add_box_bounds(col, "N4_BloquePrinc", -6.5, 3.5, -2.6, 5.2, 0.6, 6.0, mats["EstucoCrema"])
    add_box_bounds(col, "N4_AlaL_PB", 2.0, 8.0, -5.6, 3.5, 0.6, 3.2, mats["Terracota"])
    add_box_bounds(col, "N4_AlaL_PA", 2.0, 8.0, -5.6, 3.5, 3.2, 6.0, mats["Estuco"])
    add_box_bounds(col, "N4_ZocaloA", -6.68, 3.68, -2.78, 5.38, 0.0, 0.6, mats["Piedra"])
    add_box_bounds(col, "N4_ZocaloB", 1.85, 8.18, -5.78, 3.68, 0.0, 0.6, mats["Piedra"])

    # Techos a dos aguas intersectados
    add_gable_roof(col, "N4_TechoPrinc", -1.5, 1.3, 6.0, 10.0, 7.8, 1.8, 0.55, 0.55, True, mats["Teja"], mats["EstucoCrema"])
    add_gable_roof(col, "N4_TechoAlaL", 5.0, -1.05, 6.0, 6.0, 9.1, 1.72, 0.55, 0.55, False, mats["Teja"], mats["Estuco"])

    # Bay Window + Porche + Balcon
    add_box_bounds(col, "N4_BayWindow", 3.4, 6.6, -6.45, -5.6, 0.55, 3.15, mats["Piedra"])
    add_box_bounds(col, "N4_BayTecho", 3.25, 6.75, -6.62, -5.6, 3.15, 3.42, mats["Teja"])
    add_window(col, "N4_WinBay", 5.0, -6.47, 1.95, 2.4, 1.55, "front", mats)

    add_box_bounds(col, "N4_Porche", -5.2, 2.0, -4.6, -2.6, 0.0, 0.5, mats["Concreto"])
    add_box_bounds(col, "N4_BalconLosa", -5.35, 2.05, -4.75, -2.6, 3.25, 3.50, mats["Concreto"])
    add_door(col, "N4_PuertaDoble", -1.25, -2.62, 0.5, 1.95, 2.4, mats, is_double=True)

    # Pergola lateral izquierda
    add_box_bounds(col, "N4_PergolaPatio", -10.5, -6.5, -3.1, 2.7, 0.0, 0.16, mats["Concreto"])
    for py in (-2.7, 0.0, 2.3):
        add_box(col, f"N4_PergolaPoste_{py}", -10.2, py, 0.16, 0.24, 0.24, 2.85, mats["MaderaOscura"])
    for i in range(9):
        vy = -2.8 + i * 0.65
        add_box(col, f"N4_PergolaViga_{i}", -8.45, vy, 3.10, 4.1, 0.12, 0.16, mats["Madera"])

    add_box_bounds(col, "N4_Chimenea", -7.2, -6.4, 1.1, 2.5, 0.0, 8.2, mats["PiedraOscura"])
    add_tree(col, "N4_Arbol1", -9.8, -7.2, 1.15, mats)
    add_tree(col, "N4_Arbol2", 10.2, 7.2, 1.2, mats)


def build_level_5(col, mats):
    add_plot_and_fence(col, 5, 30.0, 25.0, mats)
    add_box_bounds(col, "N5_Zocalo", -7.4, 7.4, -4.2, 5.7, 0.0, 0.7, mats["PiedraOscura"])
    add_box_bounds(col, "N5_CuerpoCentral", -7.2, 7.2, -4.0, 5.5, 0.7, 6.6, mats["EstucoCrema"])
    add_box_bounds(col, "N5_AcentoPiedra", -2.7, 2.7, -4.22, -3.92, 0.7, 6.65, mats["Piedra"])
    add_box_bounds(col, "N5_AlaCruzada", 2.8, 7.6, -5.4, 2.5, 0.7, 6.6, mats["Estuco"])

    # Techos a dos aguas cruzados + 2 Buhardillas (Dormers)
    add_gable_roof(col, "N5_TechoPrinc", 0.0, 0.75, 6.6, 14.4, 9.5, 2.5, 0.65, 0.65, True, mats["Teja"], mats["EstucoCrema"])
    add_gable_roof(col, "N5_TechoAla", 5.2, -1.45, 6.6, 4.8, 7.9, 2.05, 0.55, 0.55, False, mats["Teja"], mats["Estuco"])

    for idx, dx in enumerate((-4.3, -1.35)):
        add_box(col, f"N5_Buhardilla_{idx}", dx, -2.35, 7.05, 1.75, 1.9, 1.35, mats["Estuco"])
        add_gable_roof(col, f"N5_BuhardillaTecho_{idx}", dx, -2.35, 8.40, 1.75, 2.0, 0.62, 0.25, 0.25, False, mats["Teja"], mats["Estuco"])
        add_window(col, f"N5_BuhardillaWin_{idx}", dx, -3.32, 7.72, 1.05, 0.95, "front", mats)

    # Galeria envolvente + Portico central con fronton
    add_box_bounds(col, "N5_GaleriaBaseF", -7.5, 9.5, -6.4, -4.0, 0.0, 0.6, mats["Concreto"])
    add_box_bounds(col, "N5_GaleriaBaseD", 7.4, 9.5, -6.4, 4.5, 0.0, 0.6, mats["Concreto"])
    add_box_bounds(col, "N5_GaleriaTechoF", -7.65, 9.65, -6.55, -4.0, 3.60, 3.88, mats["Concreto"])
    add_box_bounds(col, "N5_GaleriaTechoD", 7.4, 9.65, -6.55, 4.65, 3.60, 3.88, mats["Concreto"])
    add_gable_roof(col, "N5_PorticoFronton", 0.0, -5.25, 6.75, 4.8, 3.0, 1.45, 0.35, 0.40, False, mats["Teja"], mats["EstucoCrema"])

    add_door(col, "N5_PuertaDoble", 0.0, -4.22, 0.6, 2.25, 2.65, mats, is_double=True)
    add_window(col, "N5_WinCentroPA", 0.0, -4.24, 5.15, 2.4, 2.1, "front", mats)
    add_window(col, "N5_WinIzqPB", -4.85, -4.02, 2.15, 2.2, 1.55, "front", mats)
    add_window(col, "N5_WinIzqPA", -4.85, -4.02, 5.15, 2.2, 1.65, "front", mats)
    add_window(col, "N5_WinDerPB", 5.2, -5.42, 2.15, 2.4, 1.55, "front", mats)
    add_window(col, "N5_WinDerPA", 5.2, -5.42, 5.15, 2.4, 1.65, "front", mats)

    # Chimenea alta + Pergola Lounge con fogon calido
    add_box_bounds(col, "N5_Chimenea", -8.1, -7.1, 0.5, 2.2, 0.0, 9.75, mats["PiedraOscura"])
    add_box_bounds(col, "N5_LoungePatio", -12.4, -7.2, -3.8, 3.8, 0.0, 0.18, mats["Concreto"])
    for x in (-12.0, -7.4):
        for y in (-3.4, 3.4):
            add_box(col, "N5_PergolaPoste", x, y, 0.18, 0.24, 0.24, 3.34, mats["MaderaOscura"])
    for x in (-12.0, -7.4):
        add_box(col, "N5_PergolaTravesano", x, 0, 3.4, 0.24, 7.1, 0.16, mats["MaderaOscura"])
    for i in range(11):
        vy = -3.4 + i * 0.68
        add_box(col, f"N5_PergolaViga_{i}", -9.65, vy, 3.52, 5.1, 0.13, 0.16, mats["Madera"])
    add_cylinder(col, "N5_FogonBase", -9.4, 0.0, 0.18, 0.74, 0.68, 0.42, 10, mats["PiedraOscura"])
    add_cylinder(col, "N5_FogonLuz", -9.4, 0.0, 0.58, 0.32, 0.02, 0.55, 6, mats["LuzCalida"])

    add_tree(col, "N5_Arbol1", -12.0, -8.8, 1.25, mats)
    add_tree(col, "N5_Arbol2", 11.8, -8.6, 1.2, mats)
    add_tree(col, "N5_Arbol3", 12.0, 8.5, 1.3, mats)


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
        sub = bpy.data.collections.new(f"Casa01_Nivel{lvl}")
        root.children.link(sub)
        fn(sub, mats)
        if lvl > 1:
            sub.hide_viewport = True
            sub.hide_render = True

    print("Casa Estilo 01 (Residencial Clasica - 5 Niveles) generada con exito.")


if __name__ == "__main__":
    main()
