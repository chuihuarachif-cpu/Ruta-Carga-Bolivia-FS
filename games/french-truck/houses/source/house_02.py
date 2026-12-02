# ==============================================================================
# CASA MODULAR 3D - ESTILO 02: MODERNA MINIMALISTA (5 NIVELES)
# Compatible con Blender 3.6+ y Blender 4.x (bpy + bmesh)
# Escala real: 1 unidad = 1 metro | Centrada en (0, 0, 0) | Frente hacia -Y
# NO borra el resto de tu escena: solo reemplaza Casa_Estilo02_ModernaMinimalista
# Sin interior | Sin vehiculos | Conector lateral (+X) desde Nivel 3
# ==============================================================================
import bpy
import bmesh
import math
from mathutils import Matrix

ROOT_COLLECTION = "Casa_Estilo02_ModernaMinimalista"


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


def get_or_create_mat(name, rgba, roughness=0.80, metallic=0.0, emission_rgba=None, emission_strength=0.0, alpha=1.0):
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
            if "Emission Color" in bsdf.inputs:
                bsdf.inputs["Emission Color"].default_value = emission_rgba
            elif "Emission" in bsdf.inputs:
                bsdf.inputs["Emission"].default_value = emission_rgba
            if "Emission Strength" in bsdf.inputs:
                bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def create_materials():
    return {
        "HormigonBlanco": get_or_create_mat("C02_HormigonBlanco", (0.949, 0.953, 0.961, 1.0), 0.80, 0.02),
        "HormigonGris":   get_or_create_mat("C02_HormigonGris",   (0.749, 0.769, 0.800, 1.0), 0.86, 0.04),
        "Antracita":      get_or_create_mat("C02_Antracita",      (0.137, 0.153, 0.180, 1.0), 0.42, 0.62),
        "Cedro":          get_or_create_mat("C02_Cedro",          (0.663, 0.424, 0.243, 1.0), 0.68, 0.04),
        "CedroOscuro":    get_or_create_mat("C02_CedroOscuro",    (0.490, 0.298, 0.161, 1.0), 0.74, 0.04),
        "Pizarra":        get_or_create_mat("C02_Pizarra",        (0.204, 0.220, 0.247, 1.0), 0.88, 0.08),
        "VidrioArq":      get_or_create_mat("C02_VidrioArq",      (0.118, 0.188, 0.251, 1.0), 0.14, 0.68, (1.0, 0.812, 0.490, 1.0), 0.45),
        "VidrioBaranda":  get_or_create_mat("C02_VidrioBaranda",  (0.537, 0.706, 0.800, 1.0), 0.12, 0.25, None, 0.0, 0.42),
        "Agua":           get_or_create_mat("C02_Agua",           (0.106, 0.420, 0.518, 1.0), 0.10, 0.35, (0.133, 0.600, 0.733, 1.0), 0.40, 0.88),
        "LED_Calido":     get_or_create_mat("C02_LED_Calido",     (1.000, 0.812, 0.490, 1.0), 0.20, 0.00, (1.0, 0.812, 0.490, 1.0), 3.2),
        "LED_Agua":       get_or_create_mat("C02_LED_Agua",       (0.220, 0.741, 0.973, 1.0), 0.20, 0.00, (0.220, 0.741, 0.973, 1.0), 2.5),
        "Fuego":          get_or_create_mat("C02_Fuego",          (1.000, 0.540, 0.140, 1.0), 0.25, 0.00, (1.0, 0.370, 0.0, 1.0), 3.8),
        "Cesped":         get_or_create_mat("C02_Cesped",         (0.235, 0.431, 0.231, 1.0), 0.92, 0.00),
        "Grava":          get_or_create_mat("C02_Grava",          (0.824, 0.835, 0.847, 1.0), 0.94, 0.00),
        "Follaje":        get_or_create_mat("C02_Follaje",        (0.180, 0.392, 0.216, 1.0), 0.88, 0.00),
        "Tronco":         get_or_create_mat("C02_Tronco",         (0.361, 0.275, 0.212, 1.0), 0.90, 0.00),
        "Cojin":          get_or_create_mat("C02_Cojin",          (0.902, 0.910, 0.925, 1.0), 0.88, 0.00),
        "ConectorMarca":  get_or_create_mat("C02_ConectorMarca",  (0.961, 0.620, 0.043, 1.0), 0.55, 0.00),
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


def add_box(col, name, cx, cy, z_bot, sx, sy, sz, mat):
    return add_box_bounds(col, name, cx - sx * 0.5, cx + sx * 0.5, cy - sy * 0.5, cy + sy * 0.5, z_bot, z_bot + sz, mat)


def add_window(col, name, cx, cy, z_bot, w, h, facing, mats):
    """facing: 'front'(-Y), 'back'(+Y), 'east'(+X), 'west'(-X)"""
    rot_map = {"front": 0.0, "back": math.pi, "east": math.pi * 0.5, "west": -math.pi * 0.5}
    rz = rot_map[facing]
    cz = z_bot + h * 0.5
    bm_f = bmesh.new()
    bmesh.ops.create_cube(bm_f, size=1.0, matrix=Matrix.Diagonal((w + 0.14, 0.12, h + 0.14, 1.0)))
    link_mesh(col, f"{name}_Marco", bm_f, mats["Antracita"], (cx, cy, cz), (0.0, 0.0, rz))

    bm_g = bmesh.new()
    bmesh.ops.create_cube(bm_g, size=1.0, matrix=Matrix.Diagonal((w, 0.15, h, 1.0)))
    link_mesh(col, f"{name}_Vidrio", bm_g, mats["VidrioArq"], (cx, cy, cz), (0.0, 0.0, rz))


def add_slats(col, prefix, a1, a2, z1, z2, fixed_pos, axis, mats, step=0.34):
    """axis='y': listones a lo largo de X en Y=fixed_pos; axis='x': a lo largo de Y en X=fixed_pos."""
    pos = a1 + 0.12
    idx = 0
    while pos < a2 - 0.08:
        if axis == 'y':
            add_box_bounds(col, f"{prefix}_{idx}", pos - 0.06, pos + 0.06, fixed_pos - 0.04, fixed_pos + 0.04, z1, z2, mats["Cedro"])
        else:
            add_box_bounds(col, f"{prefix}_{idx}", fixed_pos - 0.04, fixed_pos + 0.04, pos - 0.06, pos + 0.06, z1, z2, mats["Cedro"])
        pos += step
        idx += 1


def add_glass_rail(col, name, x1, y1, x2, y2, z_bot, h, mats):
    dx, dy = x2 - x1, y2 - y1
    length = math.hypot(dx, dy)
    if length < 0.15:
        return
    ang = math.atan2(dy, dx)
    cx, cy = (x1 + x2) * 0.5, (y1 + y2) * 0.5

    bm_g = bmesh.new()
    bmesh.ops.create_cube(bm_g, size=1.0, matrix=Matrix.Diagonal((length - 0.04, 0.03, h - 0.08, 1.0)))
    link_mesh(col, f"{name}_Vidrio", bm_g, mats["VidrioBaranda"], (cx, cy, z_bot + h * 0.5), (0.0, 0.0, ang))

    bm_t = bmesh.new()
    bmesh.ops.create_cube(bm_t, size=1.0, matrix=Matrix.Diagonal((length, 0.05, 0.04, 1.0)))
    link_mesh(col, f"{name}_Pasamanos", bm_t, mats["Antracita"], (cx, cy, z_bot + h), (0.0, 0.0, ang))


def add_bollard(col, name, cx, cy, z_bot, mats):
    add_box(col, f"{name}_Cuerpo", cx, cy, z_bot, 0.16, 0.16, 0.62, mats["Antracita"])
    add_box(col, f"{name}_Luz", cx, cy, z_bot + 0.62, 0.14, 0.14, 0.16, mats["LED_Calido"])
    add_box(col, f"{name}_Tapa", cx, cy, z_bot + 0.78, 0.16, 0.16, 0.05, mats["Antracita"])


def add_tree(col, name, cx, cy, scale, mats):
    bm_t = bmesh.new()
    bmesh.ops.create_cone(bm_t, cap_ends=True, cap_tris=False, segments=6, radius1=0.14 * scale, radius2=0.09 * scale, depth=2.2 * scale)
    link_mesh(col, f"{name}_Tronco", bm_t, mats["Tronco"], (cx, cy, 1.1 * scale))

    bm_c = bmesh.new()
    bmesh.ops.create_icosphere(bm_c, subdivisions=1, radius=0.95 * scale)
    bmesh.ops.scale(bm_c, vec=(1.2, 1.2, 0.72), verts=bm_c.verts)
    link_mesh(col, f"{name}_Copa", bm_c, mats["Follaje"], (cx, cy, 2.55 * scale))


def add_shrub(col, name, cx, cy, z_bot, sx, sy, sz, mats):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.55)
    bmesh.ops.scale(bm, vec=(sx, sy, sz), verts=bm.verts)
    link_mesh(col, name, bm, mats["Follaje"], (cx, cy, z_bot + 0.38 * sz))


def add_plot_base(col, lvl, pw, pd, mats):
    hw, hd = pw * 0.5, pd * 0.5
    add_box(col, f"N{lvl}_Base", 0.0, 0.0, -0.14, pw + 0.45, pd + 0.45, 0.12, mats["Pizarra"])
    add_box(col, f"N{lvl}_Cesped", 0.0, 0.0, -0.02, pw, pd, 0.04, mats["Cesped"])

    if lvl == 1:
        add_box_bounds(col, "N1_BordeF", -hw, hw, -hd - 0.11, -hd + 0.11, 0.0, 0.16, mats["HormigonGris"])
        add_box_bounds(col, "N1_BordeT", -hw, hw, hd - 0.11, hd + 0.11, 0.0, 0.16, mats["HormigonGris"])
        add_box_bounds(col, "N1_BordeI", -hw - 0.11, -hw + 0.11, -hd, hd, 0.0, 0.16, mats["HormigonGris"])
        add_box_bounds(col, "N1_BordeD", hw - 0.11, hw + 0.11, -hd, hd, 0.0, 0.16, mats["HormigonGris"])
    elif lvl == 2:
        add_box_bounds(col, "N2_MureteFI", -hw, -1.6, -hd - 0.13, -hd + 0.13, 0.0, 0.80, mats["HormigonGris"])
        add_box_bounds(col, "N2_MureteFD", 1.8, hw, -hd - 0.13, -hd + 0.13, 0.0, 0.80, mats["HormigonGris"])
    elif lvl == 3:
        add_box_bounds(col, "N3_MuroFI", -hw, -1.6, -hd - 0.13, -hd + 0.13, 0.0, 0.80, mats["HormigonGris"])
        add_box_bounds(col, "N3_MuroFD", 2.0, hw, -hd - 0.13, -hd + 0.13, 0.0, 0.80, mats["HormigonGris"])
        add_box_bounds(col, "N3_MuroT", -hw, hw, hd - 0.13, hd + 0.13, 0.0, 0.80, mats["HormigonGris"])
        add_box_bounds(col, "N3_MuroI", -hw - 0.13, -hw + 0.13, -hd, hd, 0.0, 0.80, mats["HormigonGris"])
        add_box_bounds(col, "N3_MuroDA", hw - 0.13, hw + 0.13, -hd, -2.5, 0.0, 0.80, mats["HormigonGris"])
        add_box_bounds(col, "N3_MuroDB", hw - 0.13, hw + 0.13, 0.3, hd, 0.0, 0.80, mats["HormigonGris"])
        # Primer tramo conector lateral +X
        add_box_bounds(col, "N3_Conector_X", 6.5, hw + 1.8, -2.3, 0.1, 0.02, 0.09, mats["HormigonGris"])
        add_box_bounds(col, "N3_Conector_Marca", hw + 1.5, hw + 1.8, -2.3, 0.1, 0.09, 0.11, mats["ConectorMarca"])
    else:
        wall_mat = mats["HormigonBlanco"] if lvl == 5 else mats["HormigonGris"]
        slat_mat = mats["Cedro"] if lvl == 5 else mats["Antracita"]
        base_h = 1.15 if lvl == 5 else 0.95
        gate_l = -1.4 if lvl == 5 else -0.6
        gate_r = 1.8 if lvl == 5 else 2.6

        # Muros base (Frente -Y con puerta, Trasera +Y, Izquierda -X, Derecha +X con conector)
        segs = [
            ("FI", -hw, gate_l, -hd - 0.14, -hd + 0.14),
            ("FD", gate_r, hw, -hd - 0.14, -hd + 0.14),
            ("T", -hw, hw, hd - 0.14, hd + 0.14),
            ("I", -hw - 0.14, -hw + 0.14, -hd, hd),
            ("DA", hw - 0.14, hw + 0.14, -hd, -1.4),
            ("DB", hw - 0.14, hw + 0.14, 1.4, hd),
        ]
        for tag, x1, x2, y1, y2 in segs:
            add_box_bounds(col, f"N{lvl}_Muro_{tag}", x1, x2, y1, y2, 0.0, base_h, wall_mat)
            add_box_bounds(col, f"N{lvl}_Reja_{tag}", x1, x2, y1, y2, base_h + 0.12, base_h + 0.72, slat_mat)

        # Conector lateral pavimentado +X
        start_x = 9.5 if lvl == 5 else 8.2
        add_box_bounds(col, f"N{lvl}_Conector_X", start_x, hw + 2.4, -1.25, 1.25, 0.02, 0.10, mats["HormigonGris"])
        add_box_bounds(col, f"N{lvl}_Conector_Marca", hw + 2.1, hw + 2.4, -1.25, 1.25, 0.10, 0.13, mats["ConectorMarca"])
        add_bollard(col, f"N{lvl}_ConectorBol1", hw + 0.6, -1.65, 0.02, mats)
        add_bollard(col, f"N{lvl}_ConectorBol2", hw + 0.6, 1.65, 0.02, mats)

        if lvl == 5:
            add_box_bounds(col, "N5_PortonPeatonal", gate_l + 0.08, gate_l + 1.55, -hd - 0.06, -hd + 0.06, 0.10, 1.95, mats["Cedro"])
            add_box_bounds(col, "N5_PorticoPeatonal", gate_l - 0.2, gate_r + 0.2, -hd - 0.22, -hd + 0.22, 2.30, 2.48, mats["Antracita"])
            add_box_bounds(col, "N5_PorticoLED", gate_l + 0.1, gate_r - 0.1, -hd - 0.06, -hd + 0.06, 2.26, 2.30, mats["LED_Calido"])


def build_level_1(col, mats):
    add_plot_base(col, 1, 16.0, 14.0, mats)
    add_box(col, "N1_Plinto", 0.0, 0.0, 0.0, 8.15, 7.15, 0.26, mats["Pizarra"])
    add_box(col, "N1_CuboBlanco", 0.0, 0.0, 0.26, 8.0, 7.0, 3.04, mats["HormigonBlanco"])

    # Visera arquitectonica antracita (Frente -Y)
    add_box_bounds(col, "N1_ViseraTop", -4.16, 4.16, -4.45, -3.25, 3.16, 3.42, mats["Antracita"])
    add_box_bounds(col, "N1_ViseraIzq", -4.16, -3.92, -4.45, -3.30, 0.26, 3.42, mats["Antracita"])
    add_box_bounds(col, "N1_ViseraDer", 3.92, 4.16, -4.45, -3.30, 0.26, 3.42, mats["Antracita"])
    add_box_bounds(col, "N1_LEDVisera", -3.7, 3.7, -4.16, -4.08, 3.12, 3.16, mats["LED_Calido"])

    add_window(col, "N1_VentanalFrente", -1.45, -3.52, 0.34, 4.1, 2.58, "front", mats)
    add_window(col, "N1_WinEste", 4.02, 0.3, 1.05, 2.6, 1.7, "east", mats)
    add_window(col, "N1_WinOeste", -4.02, 0.3, 1.05, 2.6, 1.7, "west", mats)

    add_box_bounds(col, "N1_PuertaMarco", 1.50, 2.80, -3.60, -3.46, 0.26, 2.66, mats["Antracita"])
    add_box_bounds(col, "N1_PuertaCedro", 1.58, 2.72, -3.63, -3.52, 0.28, 2.58, mats["Cedro"])
    add_box_bounds(col, "N1_PuertaLED", 1.32, 1.38, -3.58, -3.52, 0.34, 2.66, mats["LED_Calido"])
    add_box(col, "N1_Aplique", 3.32, -3.58, 1.95, 0.16, 0.14, 0.38, mats["Antracita"])

    add_box_bounds(col, "N1_Grava", -4.6, 4.6, -6.95, -3.55, 0.02, 0.06, mats["Grava"])
    for idx, y in enumerate((-4.15, -5.10, -6.05)):
        add_box(col, f"N1_Losa_{idx}", 2.15, y, 0.06, 1.75, 0.68, 0.08, mats["HormigonGris"])
    add_shrub(col, "N1_Arbusto1", -3.4, -5.2, 0.06, 1.2, 0.9, 0.7, mats)
    add_shrub(col, "N1_Arbusto2", 4.0, -5.2, 0.06, 0.9, 0.9, 0.6, mats)


def build_level_2(col, mats):
    add_plot_base(col, 2, 18.0, 16.0, mats)
    add_box_bounds(col, "N2_Plinto", -4.9, 4.1, -3.4, 3.9, 0.0, 0.25, mats["Pizarra"])
    add_box_bounds(col, "N2_PB_Hormigon", -4.8, 4.0, -3.3, 3.8, 0.25, 3.35, mats["HormigonGris"])

    # 2do piso desplazado en voladizo (Blanco + Cedro con marco Antracita)
    add_box_bounds(col, "N2_PA_Blanco", -4.8, 0.3, -2.5, 4.0, 3.35, 6.45, mats["HormigonBlanco"])
    add_box_bounds(col, "N2_PA_CedroVoladizo", 0.2, 5.65, -4.45, 3.9, 3.35, 6.52, mats["CedroOscuro"])
    add_slats(col, "N2_ListonFrente", 0.35, 5.5, 3.55, 6.32, -4.46, 'y', mats, 0.32)
    add_slats(col, "N2_ListonEste", -4.25, 3.7, 3.55, 6.32, 5.66, 'x', mats, 0.34)
    add_box_bounds(col, "N2_MarcoTop", 0.05, 5.82, -4.68, 4.05, 6.44, 6.66, mats["Antracita"])
    add_box_bounds(col, "N2_MarcoBot", 0.05, 5.82, -4.68, 4.05, 3.24, 3.44, mats["Antracita"])
    add_box_bounds(col, "N2_LEDVoladizo", 0.35, 5.45, -4.04, -3.95, 3.20, 3.24, mats["LED_Calido"])

    # Balcon frontal con baranda de vidrio
    add_box_bounds(col, "N2_BalconLosa", -4.85, 0.15, -4.15, -2.5, 3.24, 3.42, mats["HormigonBlanco"])
    add_glass_rail(col, "N2_BalconF", -4.78, -4.08, 0.05, -4.08, 3.42, 1.05, mats)
    add_glass_rail(col, "N2_BalconI", -4.78, -2.52, -4.78, -4.08, 3.42, 1.05, mats)

    # Ventanal esquinero + ventanas
    add_window(col, "N2_WinEsqF", 2.55, -3.32, 0.38, 2.75, 2.62, "front", mats)
    add_window(col, "N2_WinEsqE", 4.02, -1.95, 0.38, 2.65, 2.62, "east", mats)
    add_window(col, "N2_WinPB_I", -3.1, -3.32, 0.45, 2.6, 2.45, "front", mats)
    add_window(col, "N2_WinPA_I", -2.35, -2.52, 3.52, 3.6, 2.55, "front", mats)
    add_window(col, "N2_WinPA_D", 2.92, -4.48, 3.85, 3.8, 2.15, "front", mats)

    # Puerta + Escalon flotante LED + Bolardos
    add_box_bounds(col, "N2_Puerta", -0.66, 0.56, -3.40, -3.30, 0.28, 2.70, mats["Cedro"])
    add_box(col, "N2_EscalonFlot", -0.05, -4.0, 0.14, 2.4, 1.35, 0.14, mats["HormigonBlanco"])
    add_box(col, "N2_EscalonLED", -0.05, -4.55, 0.08, 2.25, 0.10, 0.05, mats["LED_Calido"])
    add_box_bounds(col, "N2_Grava", -5.5, 5.5, -7.85, -3.5, 0.02, 0.06, mats["Grava"])
    add_bollard(col, "N2_Bol1", -1.35, -7.2, 0.06, mats)
    add_bollard(col, "N2_Bol2", 1.45, -7.2, 0.06, mats)
    add_tree(col, "N2_Arbol", -6.8, -5.4, 0.95, mats)


def build_level_3(col, mats):
    add_plot_base(col, 3, 22.0, 18.0, mats)
    add_box_bounds(col, "N3_PB_Hormigon", -3.5, 6.5, -3.6, 4.6, 0.26, 3.45, mats["HormigonGris"])
    add_box_bounds(col, "N3_AlaIzqBlanca", -7.5, -3.5, -1.6, 4.2, 0.26, 3.45, mats["HormigonBlanco"])

    # Deck + Pergola bioclimatica
    add_box_bounds(col, "N3_Deck", -7.8, -3.4, -5.5, -1.6, 0.04, 0.24, mats["Cedro"])
    add_box(col, "N3_PergCol1", -7.45, -5.2, 0.24, 0.20, 0.20, 3.18, mats["Antracita"])
    add_box(col, "N3_PergCol2", -3.65, -5.2, 0.24, 0.20, 0.20, 3.18, mats["Antracita"])
    add_box_bounds(col, "N3_PergMarcoF", -7.60, -3.50, -5.32, -5.08, 3.24, 3.48, mats["Antracita"])
    for idx in range(9):
        ly = -1.95 - idx * 0.36
        add_box(col, f"N3_Lama_{idx}", -5.55, ly, 3.30, 3.75, 0.14, 0.07, mats["Antracita"])
    add_box_bounds(col, "N3_PergLED", -7.2, -3.9, -5.22, -5.14, 3.20, 3.24, mats["LED_Calido"])

    # Doble voladizo superior + LEDs
    add_box_bounds(col, "N3_PA_Blanco", -5.4, 4.6, -4.8, 4.8, 3.45, 6.85, mats["HormigonBlanco"])
    add_box_bounds(col, "N3_PA_Cedro", 2.2, 6.85, -3.85, 3.5, 3.45, 7.18, mats["CedroOscuro"])
    add_slats(col, "N3_ListonF", 2.35, 6.7, 3.65, 6.98, -3.86, 'y', mats, 0.32)
    add_box_bounds(col, "N3_LED_Vol1", -5.2, 4.4, -4.70, -4.60, 3.40, 3.45, mats["LED_Calido"])
    add_box_bounds(col, "N3_LED_Vol2", 2.4, 6.7, -3.76, -3.68, 3.40, 3.45, mats["LED_Calido"])

    add_window(col, "N3_WinPB_D", 3.65, -3.62, 0.42, 4.3, 2.65, "front", mats)
    add_window(col, "N3_WinPA_B", -1.6, -4.82, 3.85, 5.4, 2.35, "front", mats)
    add_window(col, "N3_WinPA_C", 4.6, -3.88, 4.05, 3.2, 2.25, "front", mats)
    add_box_bounds(col, "N3_Puerta", -0.40, 1.00, -3.71, -3.60, 0.28, 2.80, mats["Cedro"])

    # Jardin seco Zen
    add_box_bounds(col, "N3_GravaZen", -9.8, -1.5, -8.6, -5.5, 0.02, 0.06, mats["Grava"])
    add_bollard(col, "N3_Bol1", -1.2, -8.1, 0.06, mats)
    add_bollard(col, "N3_Bol2", 1.8, -8.1, 0.06, mats)
    add_tree(col, "N3_Arbol1", -9.2, 5.5, 1.15, mats)
    add_tree(col, "N3_Arbol2", 8.8, -6.2, 1.05, mats)


def build_level_4(col, mats):
    add_plot_base(col, 4, 26.0, 22.0, mats)
    # Planta en L de 2 pisos
    add_box_bounds(col, "N4_BloqueEste_PB", -4.0, 8.2, -1.8, 6.0, 0.30, 3.70, mats["HormigonGris"])
    add_box_bounds(col, "N4_BloqueEste_PA", -4.0, 8.2, -1.8, 6.0, 3.70, 7.65, mats["HormigonBlanco"])
    add_box_bounds(col, "N4_AlaOeste_PB", -8.3, -1.2, -6.2, 5.5, 0.30, 3.70, mats["HormigonBlanco"])
    add_box_bounds(col, "N4_AlaOeste_PA", -8.3, -1.2, -6.35, 5.5, 3.70, 7.20, mats["CedroOscuro"])
    add_slats(col, "N4_ListonOeste", -8.1, -1.4, 3.90, 7.00, -6.36, 'y', mats, 0.32)

    add_box_bounds(col, "N4_TechoVolado", -4.3, 8.6, -2.85, 6.3, 7.62, 7.98, mats["HormigonBlanco"])
    add_box_bounds(col, "N4_LED_Techo", -4.0, 8.3, -2.65, -2.55, 7.57, 7.62, mats["LED_Calido"])

    # Doble altura vidriada + Totem de pizarra con luz rasante
    add_window(col, "N4_DobleAltura", 1.5, -1.84, 0.38, 5.2, 6.85, "front", mats)
    add_window(col, "N4_WinOestePB", -4.75, -6.22, 0.45, 4.6, 2.85, "front", mats)
    add_window(col, "N4_WinOestePA", -4.75, -6.38, 4.15, 4.6, 2.35, "front", mats)
    add_box_bounds(col, "N4_TotemPizarra", -2.35, -1.25, -7.65, -5.65, 0.0, 6.45, mats["Pizarra"])
    add_box_bounds(col, "N4_TotemLED", -1.24, -1.18, -7.58, -7.50, 0.25, 6.30, mats["LED_Calido"])

    # Espejo de agua rectangular frontal + pasarela flotante
    add_box_bounds(col, "N4_AguaMarco", -1.0, 7.6, -7.40, -2.30, 0.02, 0.22, mats["Pizarra"])
    add_box_bounds(col, "N4_EspejoAgua", -0.75, 7.35, -7.15, -2.55, 0.08, 0.26, mats["Agua"])
    for idx in range(7):
        py = -2.75 - idx * 1.05
        add_box(col, f"N4_Pasarela_{idx}", 0.85, py, 0.20, 2.1, 0.76, 0.11, mats["HormigonBlanco"])

    add_tree(col, "N4_Arbol1", -10.5, -8.2, 1.2, mats)
    add_tree(col, "N4_Arbol2", 10.4, -8.4, 1.15, mats)


def build_level_5(col, mats):
    add_plot_base(col, 5, 30.0, 25.0, mats)
    # Planta baja + 2do piso Signature
    add_box_bounds(col, "N5_PB_Princ", -9.5, 9.5, -2.8, 7.0, 0.34, 3.65, mats["HormigonGris"])
    add_box_bounds(col, "N5_PB_AlaPizarra", -9.5, -2.8, -6.8, -2.8, 0.34, 3.65, mats["Pizarra"])
    add_box_bounds(col, "N5_LosaVolada1", -9.9, 10.2, -6.6, 7.3, 3.58, 3.92, mats["HormigonBlanco"])
    add_box_bounds(col, "N5_LED_Losa1", -9.7, 10.0, -6.48, -6.38, 3.53, 3.58, mats["LED_Calido"])

    add_box_bounds(col, "N5_PA_Blanco", -8.8, 4.2, -4.2, 7.0, 3.92, 7.10, mats["HormigonBlanco"])
    add_box_bounds(col, "N5_PA_Cedro", 3.2, 9.8, -5.9, 4.6, 3.92, 7.22, mats["CedroOscuro"])
    add_slats(col, "N5_ListonCedro", 3.4, 9.6, 4.12, 7.02, -5.91, 'y', mats, 0.34)
    add_box_bounds(col, "N5_LosaRooftop", -9.4, 9.9, -5.3, 7.3, 7.08, 7.42, mats["HormigonBlanco"])
    add_box_bounds(col, "N5_LED_Rooftop", -9.2, 9.6, -5.18, -5.08, 7.03, 7.08, mats["LED_Calido"])

    # Rooftop panoramico + Pergola metalica iluminada + Barandas vidrio
    add_box_bounds(col, "N5_RooftopDeck", -8.4, 8.6, -4.3, 6.5, 7.42, 7.52, mats["Cedro"])
    add_glass_rail(col, "N5_RoofRailF", -9.15, -5.05, 9.55, -5.05, 7.42, 1.08, mats)
    add_glass_rail(col, "N5_RoofRailT", -9.15, 7.05, 9.55, 7.05, 7.42, 1.08, mats)
    add_glass_rail(col, "N5_RoofRailI", -9.15, -5.05, -9.15, 7.05, 7.42, 1.08, mats)
    add_glass_rail(col, "N5_RoofRailD", 9.55, -5.05, 9.55, 7.05, 7.42, 1.08, mats)

    for idx, (cx, cy) in enumerate(((-5.6, 5.2), (5.6, 5.2), (-5.6, -1.4), (5.6, -1.4))):
        add_box(col, f"N5_RoofCol_{idx}", cx, cy, 7.42, 0.24, 0.24, 2.02, mats["Antracita"])
    add_box_bounds(col, "N5_RoofMarcoF", -5.85, 5.85, -1.55, -1.25, 9.36, 9.62, mats["Antracita"])
    add_box_bounds(col, "N5_RoofMarcoT", -5.85, 5.85, 5.15, 5.45, 9.36, 9.62, mats["Antracita"])
    add_box_bounds(col, "N5_RoofLED", -5.4, 5.4, -1.45, -1.35, 9.32, 9.36, mats["LED_Calido"])
    for idx in range(16):
        lx = -4.9 + idx * 0.65
        add_box(col, f"N5_RoofLama_{idx}", lx, 1.95, 9.44, 0.10, 6.4, 0.12, mats["Antracita"])

    # Ventanales panoramicos
    add_window(col, "N5_WinPB_E", 4.8, -2.82, 0.44, 8.2, 2.95, "front", mats)
    add_window(col, "N5_WinPB_W", -6.15, -6.82, 0.44, 5.4, 2.95, "front", mats)
    add_window(col, "N5_WinPA_B", -2.4, -4.22, 4.10, 9.6, 2.72, "front", mats)
    add_window(col, "N5_WinPA_C", 6.5, -5.92, 4.22, 5.2, 2.55, "front", mats)

    # Piscina borde infinito + glow subacuatico + pasarela
    add_box_bounds(col, "N5_PiscinaBase", -2.0, 9.4, -9.05, -3.10, 0.02, 0.26, mats["Pizarra"])
    add_box_bounds(col, "N5_PiscinaAgua", -1.75, 9.15, -8.85, -3.35, 0.10, 0.30, mats["Agua"])
    add_box_bounds(col, "N5_PiscinaLED", -1.65, 9.05, -8.78, -8.70, 0.22, 0.27, mats["LED_Agua"])
    for idx in range(8):
        py = -3.55 - idx * 1.08
        add_box(col, f"N5_Pasarela_{idx}", -0.45, py, 0.28, 2.25, 0.78, 0.11, mats["HormigonBlanco"])

    # Zona lounge exterior + Fogon lineal moderno
    add_box_bounds(col, "N5_LoungeDeck", -11.4, -2.8, -10.6, -6.8, 0.02, 0.16, mats["Cedro"])
    add_box_bounds(col, "N5_SofaBase", -10.6, -4.4, -10.35, -9.5, 0.16, 0.56, mats["Pizarra"])
    add_box_bounds(col, "N5_SofaCojin", -10.5, -4.5, -10.25, -9.55, 0.56, 0.70, mats["Cojin"])
    add_box_bounds(col, "N5_FogonLineal", -8.5, -5.2, -8.7, -7.8, 0.16, 0.58, mats["Pizarra"])
    add_box_bounds(col, "N5_FogonFuego", -8.1, -5.6, -8.38, -8.12, 0.58, 0.88, mats["Fuego"])

    add_tree(col, "N5_Arbol1", -12.6, -10.4, 1.3, mats)
    add_tree(col, "N5_Arbol2", 12.2, -10.2, 1.25, mats)
    add_tree(col, "N5_Arbol3", 12.4, 9.8, 1.35, mats)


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
        sub = bpy.data.collections.new(f"Casa02_Nivel{lvl}")
        root.children.link(sub)
        fn(sub, mats)
        if lvl > 1:
            sub.hide_viewport = True
            sub.hide_render = True

    print("Casa Estilo 02 (Moderna Minimalista - 5 Niveles) generada con exito.")


if __name__ == "__main__":
    main()
