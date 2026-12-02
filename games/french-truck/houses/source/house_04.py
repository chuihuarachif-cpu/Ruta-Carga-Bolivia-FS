# ==============================================================================
# CASA MODULAR 3D - ESTILO 04: EDIFICIO LOFT INDUSTRIAL (5 NIVELES)
# Compatible con Blender 3.6+ y Blender 4.x (bpy + bmesh)
# Escala real: 1 unidad = 1 metro | Centrado en (0, 0, 0) | Frente hacia -Y
# NO borra objetos previos: solo reemplaza "Casa_Estilo04_LoftIndustrial"
# Por defecto deja visible Casa04_Nivel1 y oculta Nivel 2..5 para inspeccion limpia
# ==============================================================================
import bpy
import bmesh
import math
from mathutils import Matrix, Vector

ROOT_COLLECTION = "Casa_Estilo04_LoftIndustrial"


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


def get_or_create_mat(name, rgba, roughness=0.85, metallic=0.0, emission_rgba=None, emission_strength=0.0):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Metallic"].default_value = metallic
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
        "LadrilloRojo":   get_or_create_mat("C04_LadrilloRojo",   (0.561, 0.239, 0.180, 1.0), 0.88, 0.03),
        "LadrilloOscuro": get_or_create_mat("C04_LadrilloOscuro", (0.369, 0.153, 0.122, 1.0), 0.90, 0.04),
        "Acero":          get_or_create_mat("C04_AceroAntracita", (0.137, 0.153, 0.180, 1.0), 0.42, 0.72),
        "AceroClaro":     get_or_create_mat("C04_AceroClaro",     (0.337, 0.369, 0.420, 1.0), 0.48, 0.65),
        "Hormigon":       get_or_create_mat("C04_Hormigon",       (0.620, 0.612, 0.588, 1.0), 0.88, 0.03),
        "Acera":          get_or_create_mat("C04_Acera",          (0.678, 0.690, 0.710, 1.0), 0.90, 0.02),
        "Pavimento":      get_or_create_mat("C04_Pavimento",      (0.192, 0.212, 0.247, 1.0), 0.92, 0.02),
        "CristalLoft":    get_or_create_mat("C04_CristalLoft",    (0.110, 0.192, 0.267, 1.0), 0.16, 0.68, (1.0, 0.722, 0.361, 1.0), 0.95),
        "CobreOxidado":   get_or_create_mat("C04_CobreOxidado",   (0.290, 0.420, 0.384, 1.0), 0.56, 0.48),
        "Madera":         get_or_create_mat("C04_MaderaTerraza",  (0.545, 0.353, 0.204, 1.0), 0.78, 0.00),
        "MaderaTanque":   get_or_create_mat("C04_MaderaTanque",   (0.482, 0.310, 0.180, 1.0), 0.84, 0.00),
        "LuzTungsteno":   get_or_create_mat("C04_LuzTungsteno",   (1.000, 0.843, 0.604, 1.0), 0.20, 0.00, (1.0, 0.722, 0.361, 1.0), 3.4),
        "RelojEsfera":    get_or_create_mat("C04_RelojEsfera",    (1.000, 0.953, 0.831, 1.0), 0.30, 0.00, (1.0, 0.824, 0.541, 1.0), 2.2),
        "Fuego":          get_or_create_mat("C04_FuegoUrbano",    (1.000, 0.482, 0.102, 1.0), 0.25, 0.00, (1.0, 0.306, 0.000, 1.0), 4.0),
        "Follaje":        get_or_create_mat("C04_Follaje",        (0.180, 0.392, 0.212, 1.0), 0.88, 0.00),
        "Tronco":         get_or_create_mat("C04_Tronco",         (0.322, 0.231, 0.165, 1.0), 0.92, 0.00),
        "Conector":       get_or_create_mat("C04_Conector",       (0.961, 0.620, 0.043, 1.0), 0.55, 0.00),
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


def add_beam(col, name, p1, p2, thick, mat):
    v1, v2 = Vector(p1), Vector(p2)
    diff = v2 - v1
    length = diff.length
    if length < 0.02:
        return None
    mid = (v1 + v2) * 0.5
    quat = Vector((0.0, 0.0, 1.0)).rotation_difference(diff.normalized())
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Diagonal((thick, thick, length, 1.0)))
    return link_mesh(col, name, bm, mat, tuple(mid), tuple(quat.to_euler()))


def add_window(col, name, cx, cy, z_bot, w, h, facing, mats):
    """facing: 'front'(-Y), 'back'(+Y), 'east'(+X), 'west'(-X)"""
    rot_map = {"front": 0.0, "back": math.pi, "east": math.pi * 0.5, "west": -math.pi * 0.5}
    rz = rot_map[facing]
    add_box(col, f"{name}_Marco", cx, cy, z_bot - 0.08, w + 0.16, 0.14, h + 0.16, mats["Acero"], (0.0, 0.0, rz))
    add_box(col, f"{name}_Vidrio", cx, cy, z_bot, w, 0.17, h, mats["CristalLoft"], (0.0, 0.0, rz))
    add_box(col, f"{name}_Alfeizar", cx, cy, z_bot - 0.16, w + 0.28, 0.24, 0.12, mats["Hormigon"], (0.0, 0.0, rz))


def add_entrance(col, name, cx, cy, z_bot, w, h, canopy_d, with_rods, mats):
    add_box(col, f"{name}_Puerta", cx, cy - 0.06, z_bot, w + 0.24, 0.20, h + 0.14, mats["Acero"])
    add_box(col, f"{name}_Visor", cx, cy - 0.12, z_bot + h * 0.45, w * 0.65, 0.14, h * 0.38, mats["CristalLoft"])
    cz = z_bot + h + 0.26
    add_box(col, f"{name}_Marquesina", cx, cy - canopy_d * 0.5 - 0.06, cz, w + 0.85, canopy_d, 0.18, mats["Acero"])
    add_box(col, f"{name}_Lampara", cx, cy - canopy_d * 0.65, cz - 0.28, 0.20, 0.20, 0.22, mats["LuzTungsteno"])
    if with_rods:
        hw = (w + 0.6) * 0.5
        add_beam(col, f"{name}_TiranteI", (cx - hw, cy - canopy_d + 0.05, cz + 0.12), (cx - hw, cy - 0.05, cz + 1.05), 0.055, mats["Acero"])
        add_beam(col, f"{name}_TiranteD", (cx + hw, cy - canopy_d + 0.05, cz + 0.12), (cx + hw, cy - 0.05, cz + 1.05), 0.055, mats["Acero"])


def add_fire_escape(col, prefix, axis_pos, wall_coord, floor_zs, facing, mats):
    """Escalera de incendios exterior en zigzag en facing 'front'(-Y) o 'west'(-X)."""
    plat_w, plat_d = 3.6, 1.15
    for idx, fz in enumerate(floor_zs):
        if facing == "front":
            add_box(col, f"{prefix}_Plat_{idx}", axis_pos, wall_coord - plat_d * 0.5, fz, plat_w, plat_d, 0.10, mats["Acero"])
            add_box(col, f"{prefix}_Baranda_{idx}", axis_pos, wall_coord - plat_d, fz + 0.92, plat_w, 0.06, 0.08, mats["Acero"])
            if idx < len(floor_zs) - 1:
                nz = floor_zs[idx + 1]
                d_sign = 1.0 if idx % 2 == 0 else -1.0
                p1 = (axis_pos - d_sign * 1.2, wall_coord - plat_d * 0.65, fz + 0.08)
                p2 = (axis_pos + d_sign * 1.2, wall_coord - plat_d * 0.65, nz + 0.08)
                add_beam(col, f"{prefix}_Tramo_{idx}", p1, p2, 0.16, mats["Acero"])
        else:
            add_box(col, f"{prefix}_Plat_{idx}", wall_coord - plat_d * 0.5, axis_pos, fz, plat_d, plat_w, 0.10, mats["Acero"])
            add_box(col, f"{prefix}_Baranda_{idx}", wall_coord - plat_d, axis_pos, fz + 0.92, 0.06, plat_w, 0.08, mats["Acero"])
            if idx < len(floor_zs) - 1:
                nz = floor_zs[idx + 1]
                d_sign = 1.0 if idx % 2 == 0 else -1.0
                p1 = (wall_coord - plat_d * 0.65, axis_pos - d_sign * 1.2, fz + 0.08)
                p2 = (wall_coord - plat_d * 0.65, axis_pos + d_sign * 1.2, nz + 0.08)
                add_beam(col, f"{prefix}_Tramo_{idx}", p1, p2, 0.16, mats["Acero"])


def add_sawtooth(col, prefix, x1, x2, y1, y2, z_base, count, mats):
    """Techo industrial en diente de sierra con paneles vidriados luminosos."""
    w = abs(x2 - x1)
    cx = (x1 + x2) * 0.5
    total_d = abs(y2 - y1)
    step_d = total_d / count
    saw_h = 1.45
    for i in range(count):
        yb = y1 + i * step_d
        yf = yb + step_d
        add_box(col, f"{prefix}_Vidrio_{i}", cx, yb + 0.06, z_base + 0.1, w - 0.3, 0.14, saw_h - 0.2, mats["CristalLoft"])
        slope_l = math.hypot(step_d, saw_h)
        pitch = math.atan2(saw_h, step_d)
        add_box(col, f"{prefix}_Cubierta_{i}", cx, (yb + yf) * 0.5, z_base + saw_h * 0.5, w, slope_l, 0.14, mats["CobreOxidado"], (-pitch, 0.0, 0.0))


def add_water_tower(col, prefix, cx, cy, z_base, scale, mats):
    """Torre de agua de madera estilo Nueva York sobre estructura metalica."""
    leg_h = 2.4 * scale
    sp = 1.15 * scale
    for idx, (sx, sy) in enumerate(((-1, -1), (1, -1), (1, 1), (-1, 1))):
        add_beam(col, f"{prefix}_Pata_{idx}", (cx + sx * sp, cy + sy * sp, z_base), (cx + sx * sp * 0.78, cy + sy * sp * 0.78, z_base + leg_h), 0.11 * scale, mats["Acero"])
    add_box(col, f"{prefix}_Plataforma", cx, cy, z_base + leg_h, 2.35 * scale, 2.35 * scale, 0.16 * scale, mats["Acero"])
    tank_r = 1.12 * scale
    tank_h = 2.35 * scale
    add_cylinder(col, f"{prefix}_TanqueMadera", cx, cy, z_base + leg_h + 0.16 * scale, tank_r, tank_r, tank_h, 14, mats["MaderaTanque"])
    add_cylinder(col, f"{prefix}_Tuberia", cx, cy, z_base, 0.16 * scale, 0.16 * scale, leg_h + 0.16 * scale, 8, mats["CobreOxidado"])
    add_cylinder(col, f"{prefix}_TechoConico", cx, cy, z_base + leg_h + 0.16 * scale + tank_h, tank_r * 1.22, 0.0, 1.25 * scale, 14, mats["CobreOxidado"])


def add_urban_tree(col, name, cx, cy, z_base, scale, mats):
    add_box(col, f"{name}_Alcorque", cx, cy, z_base, 1.5, 1.5, 0.14, mats["Acero"])
    add_cylinder(col, f"{name}_Tronco", cx, cy, z_base + 0.12, 0.16 * scale, 0.11 * scale, 1.9 * scale, 6, mats["Tronco"])
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1.0 * scale)
    link_mesh(col, f"{name}_Copa", bm, mats["Follaje"], (cx, cy, z_base + 2.45 * scale))


def add_plot_and_connector(col, lvl, pw, pd, mats):
    hw, hd = pw * 0.5, pd * 0.5
    add_box(col, f"N{lvl}_Pavimento", 0.0, 0.0, -0.02, pw, pd, 0.05, mats["Pavimento"])
    add_box(col, f"N{lvl}_Acera", 0.0, 0.0, 0.03, pw - 2.6, pd - 2.6, 0.09, mats["Acera"])

    gate_h = 2.2 if lvl >= 4 else 1.6
    conn_y = -0.8
    conn_h = 2.4 if lvl == 5 else (1.85 if lvl == 4 else 1.5)

    if lvl >= 2:
        wall_h = 1.85 if lvl == 5 else 1.25
        add_box_bounds(col, f"N{lvl}_Reja_FI", -hw, -gate_h, -hd - 0.17, -hd + 0.17, 0.0, wall_h, mats["LadrilloRojo"])
        add_box_bounds(col, f"N{lvl}_Reja_FD", gate_h, hw, -hd - 0.17, -hd + 0.17, 0.0, wall_h, mats["LadrilloRojo"])
        add_box_bounds(col, f"N{lvl}_Reja_T", -hw, hw, hd - 0.17, hd + 0.17, 0.0, wall_h, mats["LadrilloRojo"])
        add_box_bounds(col, f"N{lvl}_Reja_I", -hw - 0.17, -hw + 0.17, -hd, hd, 0.0, wall_h, mats["LadrilloRojo"])
        if lvl >= 3:
            add_box_bounds(col, f"N{lvl}_Reja_DA", hw - 0.17, hw + 0.17, -hd, conn_y - conn_h, 0.0, wall_h, mats["LadrilloRojo"])
            add_box_bounds(col, f"N{lvl}_Reja_DB", hw - 0.17, hw + 0.17, conn_y + conn_h, hd, 0.0, wall_h, mats["LadrilloRojo"])
        else:
            add_box_bounds(col, f"N{lvl}_Reja_D", hw - 0.17, hw + 0.17, -hd, hd, 0.0, wall_h, mats["LadrilloRojo"])

    if lvl >= 3:
        start_x = 7.0 if lvl == 3 else (8.5 if lvl == 4 else 10.0)
        end_x = hw + 2.8
        path_w = 4.0 if lvl == 5 else (3.2 if lvl == 4 else 2.5)
        add_box_bounds(col, f"N{lvl}_Conector_Acera", start_x, end_x, conn_y - path_w * 0.5, conn_y + path_w * 0.5, 0.03, 0.13, mats["Acera"])
        add_box_bounds(col, f"N{lvl}_Conector_AcopleX", end_x - 0.25, end_x, conn_y - path_w * 0.5, conn_y + path_w * 0.5, 0.13, 0.16, mats["Conector"])

        if lvl == 4:
            px = hw + 0.2
            add_box(col, "N4_Portico_Pilar1", px, conn_y - 1.85, 0.03, 0.72, 0.72, 3.6, mats["LadrilloRojo"])
            add_box(col, "N4_Portico_Pilar2", px, conn_y + 1.85, 0.03, 0.72, 0.72, 3.6, mats["LadrilloRojo"])
            add_box(col, "N4_Portico_Viga", px, conn_y, 3.80, 0.36, 4.4, 0.55, mats["Acero"])
            add_box(col, "N4_Portico_Luz", px, conn_y, 3.64, 0.22, 0.22, 0.16, mats["LuzTungsteno"])
        elif lvl == 5:
            px = hw + 0.25
            add_box(col, "N5_GranPortico_Pilar1", px, conn_y - 2.35, 0.03, 1.05, 1.05, 4.6, mats["LadrilloRojo"])
            add_box(col, "N5_GranPortico_Pilar2", px, conn_y + 2.35, 0.03, 1.05, 1.05, 4.6, mats["LadrilloRojo"])
            add_box(col, "N5_GranPortico_Viga", px, conn_y, 4.86, 0.52, 5.75, 0.88, mats["Acero"])
            add_box(col, "N5_GranPortico_Cobre", px, conn_y, 5.74, 0.62, 5.95, 0.16, mats["CobreOxidado"])
            add_box(col, "N5_GranPortico_Luz", px, conn_y, 4.68, 0.24, 0.24, 0.18, mats["LuzTungsteno"])


def build_level_1(col, mats):
    add_plot_and_connector(col, 1, 16.0, 15.0, mats)
    add_box(col, "N1_Zocalo", 0.0, 0.0, 0.12, 8.7, 7.7, 0.45, mats["Hormigon"])
    add_box(col, "N1_CuerpoLadrillo", 0.0, 0.0, 0.57, 8.5, 7.5, 3.25, mats["LadrilloRojo"])
    add_box(col, "N1_Cornisa", 0.0, 0.0, 3.72, 8.76, 7.76, 0.18, mats["Hormigon"])
    add_box_bounds(col, "N1_PretilF", -4.32, 4.32, -3.82, -3.62, 3.90, 4.25, mats["Acero"])
    add_box_bounds(col, "N1_PretilT", -4.32, 4.32, 3.62, 3.82, 3.90, 4.25, mats["Acero"])

    add_window(col, "N1_WinF1", -2.25, -3.76, 1.10, 2.35, 2.15, "front", mats)
    add_window(col, "N1_WinF2", 2.65, -3.76, 1.10, 1.75, 2.15, "front", mats)
    add_window(col, "N1_WinE", 4.26, 0.0, 1.10, 3.2, 2.15, "east", mats)
    add_entrance(col, "N1_Entrada", 0.45, -3.75, 0.57, 1.45, 2.35, 1.15, False, mats)
    add_box(col, "N1_HVAC", -1.6, 1.2, 3.90, 1.8, 1.3, 1.05, mats["AceroClaro"])
    add_box(col, "N1_Ducto", -0.25, 1.2, 4.15, 1.0, 0.48, 0.45, mats["CobreOxidado"])


def build_level_2(col, mats):
    add_plot_and_connector(col, 2, 20.0, 18.0, mats)
    add_box(col, "N2_Zocalo", 0.0, 0.0, 0.12, 11.2, 8.7, 0.50, mats["Hormigon"])
    add_box(col, "N2_Cuerpo2Pisos", 0.0, 0.0, 0.62, 11.0, 8.5, 6.48, mats["LadrilloRojo"])
    add_box(col, "N2_BandaHormigon", 0.0, 0.0, 3.82, 11.3, 8.8, 0.28, mats["Hormigon"])
    add_box(col, "N2_Cornisa", 0.0, 0.0, 7.05, 11.36, 8.86, 0.24, mats["Hormigon"])

    add_entrance(col, "N2_Entrada", 0.0, -4.25, 0.62, 1.85, 2.60, 1.45, True, mats)
    for sx in (-3.35, 3.35):
        add_window(col, f"N2_WinPB_{sx}", sx, -4.26, 1.05, 2.25, 2.35, "front", mats)
        add_window(col, f"N2_WinPA_{sx}", sx, -4.26, 4.45, 2.35, 2.15, "front", mats)
    add_window(col, "N2_WinPA_Centro", 0.0, -4.26, 4.28, 2.15, 2.32, "front", mats)
    add_box(col, "N2_BalconP2", 0.0, -4.88, 4.02, 3.8, 1.25, 0.14, mats["Acero"])
    add_box(col, "N2_BalconBaranda", 0.0, -5.46, 5.02, 3.8, 0.06, 0.06, mats["Acero"])
    add_sawtooth(col, "N2_Claraboya", -3.2, 2.8, -0.8, 2.2, 7.26, 1, mats)
    add_urban_tree(col, "N2_ArbolI", -7.2, -6.4, 0.12, 0.95, mats)
    add_urban_tree(col, "N2_ArbolD", 7.2, -6.4, 0.12, 0.95, mats)


def build_level_3(col, mats):
    add_plot_and_connector(col, 3, 24.0, 20.0, mats)
    add_box_bounds(col, "N3_Zocalo", -7.15, 7.15, -5.15, 5.15, 0.12, 0.62, mats["Hormigon"])
    add_box_bounds(col, "N3_CuerpoRojo", -7.0, 2.8, -5.0, 5.0, 0.62, 10.35, mats["LadrilloRojo"])
    add_box_bounds(col, "N3_AlaOscura", 2.8, 7.0, -4.6, 4.6, 0.62, 10.35, mats["LadrilloOscuro"])
    for bz in (3.88, 7.12, 10.52):
        add_box_bounds(col, f"N3_Banda_{bz}", -7.25, 7.25, -5.25, 5.25, bz, bz + 0.24, mats["Hormigon"])

    add_entrance(col, "N3_Entrada", 0.3, -5.0, 0.62, 2.2, 2.75, 1.65, True, mats)
    for idx, fz in enumerate((1.05, 4.45, 7.70)):
        add_window(col, f"N3_WinI_{idx}", -4.55, -5.02, fz, 2.8, 2.25, "front", mats)
        if idx > 0:
            add_window(col, f"N3_WinC_{idx}", 0.3, -5.02, fz, 2.8, 2.25, "front", mats)
        add_window(col, f"N3_WinD_{idx}", 4.9, -4.62, fz, 2.4, 2.25, "front", mats)

    add_fire_escape(col, "N3_EscaleraIncendios", -4.55, -5.02, [4.10, 7.36], "front", mats)
    add_sawtooth(col, "N3_DienteSierra", -6.2, 2.2, -3.8, 3.8, 10.50, 3, mats)
    add_urban_tree(col, "N3_Arbol1", -9.2, -7.2, 0.12, 1.05, mats)
    add_urban_tree(col, "N3_Arbol2", 9.2, -7.2, 0.12, 1.05, mats)


def build_level_4(col, mats):
    add_plot_and_connector(col, 4, 28.0, 24.0, mats)
    add_box_bounds(col, "N4_Bloque4Pisos", -8.5, 8.5, -1.6, 6.2, 0.65, 13.75, mats["LadrilloRojo"])
    add_box_bounds(col, "N4_AlaL3Pisos", 1.2, 8.5, -6.2, -1.6, 0.65, 10.45, mats["LadrilloOscuro"])
    add_box_bounds(col, "N4_TorrePanoramica", -1.65, 1.25, -4.85, -1.6, 0.65, 14.35, mats["Acero"])
    for tz in (0.95, 4.2, 7.45, 10.7):
        add_window(col, f"N4_TorreWin_{tz}", -0.2, -4.86, tz, 2.35, 2.75, "front", mats)

    add_entrance(col, "N4_PorticoEntrada", -5.0, -1.6, 0.65, 2.8, 3.25, 2.2, True, mats)
    for idx, fz in enumerate((1.15, 4.55, 7.80, 11.05)):
        if idx > 0:
            add_window(col, f"N4_WinPrinc_{idx}", -5.0, -1.62, fz, 3.2, 2.25, "front", mats)
        add_window(col, f"N4_WinAla_{idx}", 4.85, -6.22 if idx < 3 else -1.62, fz, 3.4, 2.25, "front", mats)

    add_fire_escape(col, "N4_EscaleraIncendios", 2.2, -8.52, [4.25, 7.50, 10.75], "west", mats)
    # Terraza habitable + pergola + Torre de agua NY
    add_box_bounds(col, "N4_TerrazaDeck", 1.35, 8.35, -6.05, -1.7, 10.45, 10.58, mats["Madera"])
    add_box_bounds(col, "N4_PergolaMarco", 2.0, 7.7, -5.5, -2.2, 13.10, 13.24, mats["Acero"])
    add_water_tower(col, "N4_TorreAguaNY", 5.2, 2.4, 13.86, 1.05, mats)
    add_sawtooth(col, "N4_Skylights", -7.4, -2.0, -0.4, 5.0, 13.86, 2, mats)
    add_urban_tree(col, "N4_Arbol1", -10.8, -8.6, 0.12, 1.15, mats)
    add_urban_tree(col, "N4_Arbol2", 10.8, -8.8, 0.12, 1.15, mats)


def build_level_5(col, mats):
    add_plot_and_connector(col, 5, 34.0, 28.0, mats)
    add_box_bounds(col, "N5_PB_Monumental", -10.0, 10.0, -7.5, 7.5, 0.72, 5.05, mats["LadrilloOscuro"])
    add_box_bounds(col, "N5_Pisos2a4", -9.8, 9.8, -6.2, 7.3, 5.35, 14.65, mats["LadrilloRojo"])
    add_box_bounds(col, "N5_Piso5_Retranqueo", -9.2, 9.2, -2.2, 7.1, 14.65, 17.75, mats["LadrilloRojo"])
    add_box_bounds(col, "N5_CornisaPB", -10.35, 10.35, -7.85, 7.85, 4.95, 5.35, mats["Hormigon"])
    add_box_bounds(col, "N5_CornisaP5", -9.45, 9.45, -2.45, 7.35, 17.68, 18.02, mats["Hormigon"])

    add_entrance(col, "N5_GranMarquesina", 0.0, -7.5, 0.72, 3.6, 3.65, 2.6, True, mats)
    for wx in (-7.5, -4.1, 4.1, 7.5):
        add_window(col, f"N5_WinPB_{wx}", wx, -7.52, 1.25, 2.45, 3.15, "front", mats)
    for idx, fz in enumerate((5.75, 8.85, 11.95)):
        for wx in (-7.9, -3.85, 0.0, 3.85, 7.9):
            add_window(col, f"N5_WinP{idx+2}_{wx}", wx, -6.25, fz, 2.55, 2.2, "front", mats)

    add_fire_escape(col, "N5_EscaleraIncendios", 1.8, -10.02, [5.45, 8.55, 11.65, 14.75], "west", mats)

    # Penthouse acristalado con exoesqueleto de acero
    add_box_bounds(col, "N5_PenthouseEstructura", -6.2, 4.2, -0.8, 6.2, 18.02, 21.05, mats["Acero"])
    add_window(col, "N5_PenthouseVidrioF", -1.0, -0.82, 18.25, 9.4, 2.55, "front", mats)
    add_box_bounds(col, "N5_PenthouseTecho", -6.65, 4.65, -1.35, 6.65, 21.02, 21.38, mats["Acero"])

    # Torre de agua NY + Torre de reloj luminosa
    add_water_tower(col, "N5_TorreAguaNY", 6.9, 4.4, 18.02, 1.12, mats)
    add_box(col, "N5_RelojSoporte", -7.6, 0.2, 18.02, 2.4, 2.4, 3.8, mats["Acero"])
    add_box(col, "N5_RelojCubo", -7.6, 0.2, 21.6, 2.55, 2.55, 2.55, mats["LadrilloOscuro"])
    add_box(col, "N5_RelojEsferaF", -7.6, -1.10, 21.85, 2.05, 0.08, 2.05, mats["RelojEsfera"])
    add_cylinder(col, "N5_RelojAguja", -7.6, 0.2, 24.35, 1.5, 0.0, 1.65, 4, mats["CobreOxidado"])

    # Rooftop escalonado con deck, pergola y fogon urbano
    add_box_bounds(col, "N5_RooftopDeck", -9.4, 9.4, -6.15, -2.2, 14.65, 14.80, mats["Madera"])
    add_box_bounds(col, "N5_RooftopPergola", -8.6, -1.2, -5.7, -2.6, 17.35, 17.50, mats["Acero"])
    add_box(col, "N5_FogonUrbano", 4.6, -4.3, 14.80, 2.6, 1.45, 0.52, mats["Hormigon"])
    add_box(col, "N5_FogonLlamas", 4.6, -4.3, 15.32, 1.8, 0.65, 0.45, mats["Fuego"])

    add_urban_tree(col, "N5_Arbol1", -12.8, -10.6, 0.12, 1.2, mats)
    add_urban_tree(col, "N5_Arbol2", 12.8, -10.6, 0.12, 1.2, mats)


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
        sub = bpy.data.collections.new(f"Casa04_Nivel{lvl}")
        root.children.link(sub)
        fn(sub, mats)
        # Dejar Nivel 1 visible y Niveles 2..5 ocultos para inspeccion limpia
        if lvl > 1:
            sub.hide_viewport = True
            sub.hide_render = True

    print("Casa Estilo 04 (Edificio Loft Industrial - 5 Niveles) generada con exito.")


if __name__ == "__main__":
    main()
