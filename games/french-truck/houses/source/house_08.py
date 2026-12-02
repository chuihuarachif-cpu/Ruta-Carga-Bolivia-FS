# ==============================================================================
# CASA MODULAR 3D - ESTILO 08: CASA FUTURISTA SCI-FI (5 NIVELES)
# Script ejecutable para Blender 3.6+ y Blender 4.x (bpy + bmesh)
# Escala real: 1 unidad = 1 metro | Z arriba | Frente hacia -Y | Conector en +X
# NO borra otros objetos ni colecciones: solo reemplaza Casa_Estilo08_FuturistaSciFi
# Por defecto deja visible Casa08_Nivel1 y oculta Casa08_Nivel2..Casa08_Nivel5
# Sin interior | Sin vehiculos ni naves (Dronpad 100% vacio con marca H luminosa)
# ==============================================================================
import bpy
import bmesh
import math
from mathutils import Matrix

ROOT_COLLECTION = "Casa_Estilo08_FuturistaSciFi"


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


def get_or_create_mat(name, rgba, roughness=0.45, metallic=0.2, emission_rgba=None, emission_strength=0.0, alpha=1.0):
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
            # Seguro para Blender 4.x ("Emission Color") y Blender 3.6 ("Emission")
            if "Emission Color" in bsdf.inputs:
                bsdf.inputs["Emission Color"].default_value = emission_rgba
            elif "Emission" in bsdf.inputs:
                bsdf.inputs["Emission"].default_value = emission_rgba
            if "Emission Strength" in bsdf.inputs:
                bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def create_materials():
    return {
        "CeramicaBlanca": get_or_create_mat("C08_CeramicaBlanca", (0.933, 0.957, 0.980, 1.0), 0.28, 0.14),
        "TitanioOscuro":  get_or_create_mat("C08_TitanioOscuro",  (0.106, 0.133, 0.188, 1.0), 0.42, 0.72),
        "CarbonoMedio":   get_or_create_mat("C08_CarbonoMedio",   (0.157, 0.200, 0.275, 1.0), 0.46, 0.62),
        "AleacionPlata":  get_or_create_mat("C08_AleacionPlata",  (0.576, 0.659, 0.745, 1.0), 0.30, 0.82),
        "VidrioSciFi":    get_or_create_mat("C08_VidrioSciFi",    (0.071, 0.204, 0.302, 1.0), 0.12, 0.76, (0.227, 0.910, 1.000, 1.0), 0.95),
        "VidrioDomo":     get_or_create_mat("C08_VidrioDomo",     (0.133, 0.400, 0.533, 1.0), 0.14, 0.45, (0.000, 0.847, 1.000, 1.0), 0.35, 0.44),
        "LED_Cian":       get_or_create_mat("C08_LED_Cian",       (0.000, 0.941, 1.000, 1.0), 0.18, 0.00, (0.000, 0.941, 1.000, 1.0), 3.6),
        "PlasmaVioleta":  get_or_create_mat("C08_PlasmaVioleta",  (0.659, 0.333, 0.969, 1.0), 0.20, 0.00, (0.659, 0.333, 0.969, 1.0), 3.4),
        "HidroGlow":      get_or_create_mat("C08_HidroGlow",      (0.063, 0.725, 0.506, 1.0), 0.35, 0.00, (0.176, 0.831, 0.749, 1.0), 2.0),
        "AguaSciFi":      get_or_create_mat("C08_AguaSciFi",      (0.055, 0.647, 0.914, 1.0), 0.08, 0.40, (0.000, 0.847, 1.000, 1.0), 0.85, 0.86),
        "BarreraEnergia": get_or_create_mat("C08_BarreraEnergia", (0.000, 0.941, 1.000, 1.0), 0.15, 0.00, (0.000, 0.941, 1.000, 1.0), 1.8, 0.28),
        "PanelSolar":     get_or_create_mat("C08_PanelSolar",     (0.051, 0.106, 0.212, 1.0), 0.22, 0.55),
        "Basalto":        get_or_create_mat("C08_BasaltoOscuro",  (0.094, 0.125, 0.188, 1.0), 0.78, 0.20),
        "JardinSintetico":get_or_create_mat("C08_JardinSint",     (0.094, 0.220, 0.204, 1.0), 0.88, 0.00),
        "FollajeSint":    get_or_create_mat("C08_FollajeSint",    (0.082, 0.502, 0.424, 1.0), 0.75, 0.00),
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


def add_cylinder(col, name, cx, cy, z_bot, r_bot, r_top, h, segs, mat, rot=(0.0, 0.0, 0.0)):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r_bot, radius2=r_top, depth=h)
    return link_mesh(col, name, bm, mat, (cx, cy, z_bot + h * 0.5), rot)


def add_aero_frustum(col, name, cx, cy, z_bot, bot_w, bot_d, top_w, top_d, h, mat):
    """Volumen biselado/inclinado neo-aeroespacial."""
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


def add_torus_ring(col, name, cx, cy, cz, major_r, minor_r, mat, rot=(0.0, 0.0, 0.0), segs=24):
    """Anillo energetico levitante low-poly construido directamente con bmesh."""
    bm = bmesh.new()
    minor_segs = 8
    verts = []
    for i in range(segs):
        theta = (i / segs) * math.pi * 2.0
        ct, st = math.cos(theta), math.sin(theta)
        ring = []
        for j in range(minor_segs):
            phi = (j / minor_segs) * math.pi * 2.0
            cp, sp = math.cos(phi), math.sin(phi)
            x = (major_r + minor_r * cp) * ct
            y = (major_r + minor_r * cp) * st
            z = minor_r * sp
            ring.append(bm.verts.new((x, y, z)))
        verts.append(ring)
    for i in range(segs):
        ni = (i + 1) % segs
        for j in range(minor_segs):
            nj = (j + 1) % minor_segs
            bm.faces.new((verts[i][j], verts[ni][j], verts[ni][nj], verts[i][nj]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return link_mesh(col, name, bm, mat, (cx, cy, cz), rot)


def add_scifi_window(col, name, cx, cy, z_bot, w, h, facing, mats, led_key="LED_Cian"):
    rot_map = {"front": 0.0, "back": math.pi, "east": math.pi * 0.5, "west": -math.pi * 0.5}
    rz = rot_map[facing]
    add_box(col, f"{name}_Marco", cx, cy, z_bot - 0.10, w + 0.22, 0.16, h + 0.20, mats["TitanioOscuro"], (0.0, 0.0, rz))
    add_box(col, f"{name}_Vidrio", cx, cy, z_bot, w, 0.19, h, mats["VidrioSciFi"], (0.0, 0.0, rz))
    add_box(col, f"{name}_LED", cx, cy, z_bot + h + 0.06, w + 0.12, 0.20, 0.06, mats[led_key], (0.0, 0.0, rz))


def add_airlock(col, name, cx, cy, z_bot, w, h, mats):
    add_box(col, f"{name}_Marco", cx, cy - 0.06, z_bot, w + 0.56, 0.24, h + 0.34, mats["TitanioOscuro"])
    add_box(col, f"{name}_Hojas", cx, cy - 0.10, z_bot + 0.06, w, 0.20, h - 0.06, mats["CarbonoMedio"])
    add_box(col, f"{name}_CosturaLED", cx, cy - 0.16, z_bot + 0.14, 0.06, 0.12, h - 0.22, mats["LED_Cian"])
    add_box(col, f"{name}_UmbralLED", cx, cy - 0.30, z_bot, w + 0.60, 0.28, 0.06, mats["LED_Cian"])
    add_aero_frustum(col, f"{name}_Marquesina", cx, cy - 0.72, z_bot + h + 0.26, w + 1.15, 1.45, w + 0.75, 1.15, 0.24, mats["CeramicaBlanca"])


def add_biodome(col, prefix, cx, cy, z_bot, radius, mats):
    """Bio-Domo geodesico sellado con base LED cian y nucleo hidroponico interior."""
    add_cylinder(col, f"{prefix}_Base", cx, cy, z_bot, radius * 1.14, radius * 1.06, 0.52, 12, mats["TitanioOscuro"])
    add_cylinder(col, f"{prefix}_AnilloLED", cx, cy, z_bot + 0.44, radius * 1.09, radius * 1.09, 0.08, 16, mats["LED_Cian"])

    # Nucleo hidroponico interior sellado
    bm_core = bmesh.new()
    bmesh.ops.create_icosphere(bm_core, subdivisions=1, radius=radius * 0.46)
    bmesh.ops.scale(bm_core, vec=(1.15, 1.15, 0.78), verts=bm_core.verts)
    link_mesh(col, f"{prefix}_NucleoHidro", bm_core, mats["HidroGlow"], (cx, cy, z_bot + 0.55 + radius * 0.35))

    # Semidomo geodesico acristalado
    bm_dome = bmesh.new()
    bmesh.ops.create_icosphere(bm_dome, subdivisions=2, radius=radius)
    for v in bm_dome.verts:
        if v.co.z < 0.0:
            v.co.z = 0.0
    bmesh.ops.recalc_face_normals(bm_dome, faces=bm_dome.faces)
    link_mesh(col, f"{prefix}_DomoGeodesico", bm_dome, mats["VidrioDomo"], (cx, cy, z_bot + 0.50))


def add_empty_dronpad(col, prefix, cx, cy, z_bot, radius, mats):
    """Plataforma elevada de aterrizaje Dronpad COMPLETAMENTE VACIA con marca H luminosa."""
    pad_z = z_bot + 4.2
    add_cylinder(col, f"{prefix}_Columna", cx, cy, z_bot, radius * 0.50, radius * 0.34, 4.2, 8, mats["TitanioOscuro"])
    add_cylinder(col, f"{prefix}_Disco", cx, cy, pad_z, radius * 0.86, radius, 0.45, 24, mats["TitanioOscuro"])
    add_torus_ring(col, f"{prefix}_AnilloLED", cx, cy, pad_z + 0.45, radius * 0.96, 0.07, mats["LED_Cian"])

    # Marca "H" luminosa fisica sobre el disco (sin naves ni drones)
    hz = pad_z + 0.46
    add_box(col, f"{prefix}_H_Izq", cx - radius * 0.28, cy, hz, 0.28, radius * 0.92, 0.04, mats["LED_Cian"])
    add_box(col, f"{prefix}_H_Der", cx + radius * 0.28, cy, hz, 0.28, radius * 0.92, 0.04, mats["LED_Cian"])
    add_box(col, f"{prefix}_H_Centro", cx, cy, hz, radius * 0.58, 0.28, 0.04, mats["LED_Cian"])


def add_scifi_tree(col, name, cx, cy, z_bot, scale, mats, led_key="LED_Cian"):
    add_cylinder(col, f"{name}_Macetero", cx, cy, z_bot, 0.58 * scale, 0.72 * scale, 0.36 * scale, 6, mats["TitanioOscuro"])
    add_cylinder(col, f"{name}_Tronco", cx, cy, z_bot + 0.36 * scale, 0.14 * scale, 0.08 * scale, 2.0 * scale, 6, mats["AleacionPlata"])
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.95 * scale)
    bmesh.ops.scale(bm, vec=(1.25, 1.25, 0.68), verts=bm.verts)
    link_mesh(col, f"{name}_Copa", bm, mats["FollajeSint"], (cx, cy, z_bot + 2.65 * scale))
    add_box(col, f"{name}_NodoBio", cx, cy, z_bot + 3.15 * scale, 0.65 * scale, 0.65 * scale, 0.38 * scale, mats[led_key])


def add_plot_and_connector(col, lvl, pw, pd, mats):
    hw, hd = pw * 0.5, pd * 0.5
    add_box(col, f"N{lvl}_BaseTitanio", 0.0, 0.0, -0.14, pw + 0.7, pd + 0.7, 0.14, mats["TitanioOscuro"])
    add_box(col, f"N{lvl}_PlataformaBasalto", 0.0, 0.0, -0.02, pw, pd, 0.05, mats["Basalto"])
    add_box_bounds(col, f"N{lvl}_JardinI", -hw + 0.6, -hw + 3.4, -hd + 0.8, hd - 0.8, 0.03, 0.07, mats["JardinSintetico"])
    add_box_bounds(col, f"N{lvl}_JardinD", hw - 3.4, hw - 0.6, -hd + 0.8, hd - 0.8, 0.03, 0.07, mats["JardinSintetico"])

    gate_h = 2.5 if lvl >= 4 else 1.8
    conn_y = -0.8
    conn_h = 2.8 if lvl == 5 else (2.1 if lvl == 4 else 1.65)

    if lvl >= 2:
        wh = 0.95 if lvl >= 4 else 0.62
        segs = [
            ("FI", -hw, -gate_h, -hd - 0.17, -hd + 0.17),
            ("FD", gate_h, hw, -hd - 0.17, -hd + 0.17),
            ("T", -hw, hw, hd - 0.17, hd + 0.17),
            ("I", -hw - 0.17, -hw + 0.17, -hd, hd),
        ]
        if lvl >= 3:
            segs.append(("DA", hw - 0.17, hw + 0.17, -hd, conn_y - conn_h))
            segs.append(("DB", hw - 0.17, hw + 0.17, conn_y + conn_h, hd))
        else:
            segs.append(("D", hw - 0.17, hw + 0.17, -hd, hd))

        for tag, x1, x2, y1, y2 in segs:
            add_box_bounds(col, f"N{lvl}_Cerco_{tag}", x1, x2, y1, y2, 0.0, wh, mats["TitanioOscuro"])
            add_box_bounds(col, f"N{lvl}_CercoLED_{tag}", x1, x2, y1, y2, wh - 0.06, wh, mats["LED_Cian"])
            if lvl >= 4:
                add_box_bounds(col, f"N{lvl}_Barrera_{tag}", x1, x2, y1, y2, wh, 2.05, mats["BarreraEnergia"])

    # Conector lateral futurista hacia +X (Niveles 3, 4 y 5)
    if lvl >= 3:
        start_x = 7.2 if lvl == 3 else (8.6 if lvl == 4 else 10.6)
        end_x = hw + 3.2
        path_w = 4.6 if lvl == 5 else (3.4 if lvl == 4 else 2.6)
        add_box_bounds(col, f"N{lvl}_Conector_Basalto", start_x, end_x, conn_y - path_w * 0.5, conn_y + path_w * 0.5, 0.03, 0.12, mats["CarbonoMedio"])
        add_box_bounds(col, f"N{lvl}_Conector_GuiaA", start_x, end_x, conn_y - path_w * 0.5 + 0.08, conn_y - path_w * 0.5 + 0.18, 0.12, 0.15, mats["LED_Cian"])
        add_box_bounds(col, f"N{lvl}_Conector_GuiaB", start_x, end_x, conn_y + path_w * 0.5 - 0.18, conn_y + path_w * 0.5 - 0.08, 0.12, 0.15, mats["LED_Cian"])

        if lvl == 3:
            px = hw + 0.55
            for idx, py in enumerate((conn_y - 1.75, conn_y + 1.75)):
                add_aero_frustum(col, f"N3_Pilono_{idx}", px, py, 0.03, 0.65, 0.65, 0.32, 0.32, 2.75, mats["TitanioOscuro"])
                add_box(col, f"N3_PilonoLED_{idx}", px, py, 0.4, 0.14, 0.52, 2.2, mats["LED_Cian"])
        elif lvl == 4:
            px = hw + 0.35
            hs = path_w * 0.5 + 0.55
            add_aero_frustum(col, "N4_PorticoP1", px, conn_y - hs, 0.03, 0.95, 0.72, 0.65, 0.52, 4.2, mats["TitanioOscuro"])
            add_aero_frustum(col, "N4_PorticoP2", px, conn_y + hs, 0.03, 0.95, 0.72, 0.65, 0.52, 4.2, mats["TitanioOscuro"])
            add_aero_frustum(col, "N4_PorticoArco", px, conn_y, 3.85, 1.1, path_w + 2.2, 0.75, path_w + 1.5, 0.85, mats["CeramicaBlanca"])
            add_box(col, "N4_PorticoLED", px + 0.46, conn_y, 4.25, 0.10, path_w + 1.3, 0.12, mats["PlasmaVioleta"])
        elif lvl == 5:
            px = hw + 0.45
            hs = path_w * 0.5 + 0.75
            for idx, (ox, h, m_key, l_key) in enumerate(((-0.65, 5.6, "CeramicaBlanca", "LED_Cian"), (0.65, 4.7, "TitanioOscuro", "PlasmaVioleta"))):
                add_aero_frustum(col, f"N5_PortalP1_{idx}", px + ox, conn_y - hs, 0.03, 0.85, 0.85, 0.55, 0.55, h, mats[m_key])
                add_aero_frustum(col, f"N5_PortalP2_{idx}", px + ox, conn_y + hs, 0.03, 0.85, 0.85, 0.55, 0.55, h, mats[m_key])
                add_aero_frustum(col, f"N5_PortalArco_{idx}", px + ox, conn_y, h - 0.35, 0.95, path_w + 2.8, 0.68, path_w + 2.1, 0.88, mats[m_key])
                add_box(col, f"N5_PortalLED_{idx}", px + ox + 0.36, conn_y, h + 0.05, 0.09, path_w + 1.9, 0.14, mats[l_key])


def build_level_1(col, mats):
    add_plot_and_connector(col, 1, 16.0, 15.0, mats)
    add_aero_frustum(col, "N1_Zocalo", 0.0, 0.0, 0.03, 9.0, 8.0, 8.6, 7.6, 0.48, mats["TitanioOscuro"])
    add_box(col, "N1_ZocaloLED", 0.0, 0.0, 0.46, 8.72, 7.72, 0.07, mats["LED_Cian"])
    add_aero_frustum(col, "N1_CapsulaBlanca", 0.0, 0.0, 0.51, 8.5, 7.5, 7.8, 6.8, 2.85, mats["CeramicaBlanca"])
    add_aero_frustum(col, "N1_CasqueteTecho", 0.0, 0.0, 3.36, 7.9, 6.9, 6.2, 5.4, 0.64, mats["CarbonoMedio"])
    for idx, rx in enumerate((-2.8, 0.0, 2.8)):
        add_aero_frustum(col, f"N1_Costilla_{idx}", rx, 0.0, 0.51, 0.34, 7.72, 0.28, 7.05, 2.95, mats["TitanioOscuro"])

    add_scifi_window(col, "N1_VisorFrente", -1.65, -3.62, 1.05, 3.85, 1.95, "front", mats)
    add_airlock(col, "N1_Esclusa", 2.05, -3.55, 0.52, 1.45, 2.30, mats)
    add_box(col, "N1_PanelSolar", -1.0, 0.4, 4.15, 4.2, 2.1, 0.10, mats["PanelSolar"], (-0.28, 0.0, 0.0))
    add_cylinder(col, "N1_Antena", 2.2, 1.2, 3.98, 0.08, 0.03, 1.85, 6, mats["AleacionPlata"])
    add_box(col, "N1_Baliza", 2.2, 1.2, 5.82, 0.22, 0.22, 0.22, mats["LED_Cian"])
    for idx, (hx, hy) in enumerate(((2.05, -4.85), (1.45, -5.90), (2.05, -6.95))):
        add_cylinder(col, f"N1_LosaHex_{idx}", hx, hy, 0.03, 0.72, 0.70, 0.10, 6, mats["AleacionPlata"])
    add_scifi_tree(col, "N1_Arbol1", -5.6, -4.4, 0.04, 0.92, mats, "LED_Cian")
    add_scifi_tree(col, "N1_Arbol2", 5.6, 3.8, 0.04, 0.98, mats, "PlasmaVioleta")


def build_level_2(col, mats):
    add_plot_and_connector(col, 2, 20.0, 18.0, mats)
    add_box(col, "N2_PB_Titanio", -0.4, 0.4, 0.35, 10.2, 7.6, 3.15, mats["TitanioOscuro"])
    add_aero_frustum(col, "N2_PA_BlancoVoladizo", 0.55, -0.35, 3.50, 11.2, 8.6, 10.6, 8.0, 3.10, mats["CeramicaBlanca"])
    add_aero_frustum(col, "N2_AletaTecho", 0.55, -0.65, 6.60, 11.8, 9.2, 9.6, 7.2, 0.78, mats["CeramicaBlanca"])
    add_box(col, "N2_LEDVoladizo", 0.55, -4.45, 3.45, 10.8, 0.14, 0.08, mats["LED_Cian"])

    add_scifi_window(col, "N2_WinPB", -2.5, -3.42, 0.65, 4.8, 2.35, "front", mats)
    add_scifi_window(col, "N2_WinPA", 0.55, -4.52, 4.05, 8.2, 2.05, "front", mats)
    add_airlock(col, "N2_Esclusa", 2.35, -3.40, 0.35, 1.75, 2.50, mats)
    add_box_bounds(col, "N2_BalconAereo", -6.2, -4.8, -3.6, 2.5, 3.42, 3.60, mats["CarbonoMedio"])
    add_box(col, "N2_BalizaHolo", 3.2, -0.6, 8.35, 0.72, 0.72, 0.72, mats["LED_Cian"])
    add_torus_ring(col, "N2_AnilloHolo", 3.2, -0.6, 8.70, 0.95, 0.06, mats["PlasmaVioleta"], (0.35, 0.15, 0.0))
    add_scifi_tree(col, "N2_Arbol1", -7.8, -6.2, 0.05, 1.05, mats, "LED_Cian")
    add_scifi_tree(col, "N2_Arbol2", 7.8, -6.0, 0.05, 1.05, mats, "PlasmaVioleta")


def build_level_3(col, mats):
    add_plot_and_connector(col, 3, 24.0, 20.0, mats)
    add_box_bounds(col, "N3_PB_Titanio", -2.4, 7.2, -3.8, 4.6, 0.38, 3.70, mats["TitanioOscuro"])
    add_aero_frustum(col, "N3_PA_Orbital", 2.4, 0.4, 3.70, 10.6, 9.2, 9.8, 8.4, 3.35, mats["CeramicaBlanca"])
    add_aero_frustum(col, "N3_AletaTecho", 2.4, 0.1, 7.05, 11.8, 10.2, 9.4, 8.0, 0.72, mats["CeramicaBlanca"])
    add_box(col, "N3_LEDCian", 2.4, -4.25, 3.65, 10.4, 0.14, 0.08, mats["LED_Cian"])
    add_box(col, "N3_LEDVioleta", 2.4, -4.90, 7.00, 11.4, 0.16, 0.08, mats["PlasmaVioleta"])

    add_airlock(col, "N3_Esclusa", 2.4, -3.82, 0.38, 2.0, 2.65, mats)
    add_scifi_window(col, "N3_WinPA", 2.4, -4.05, 4.35, 7.8, 2.15, "front", mats)
    add_biodome(col, "N3_BioDomo", -6.8, -0.2, 0.03, 3.2, mats)
    add_cylinder(col, "N3_PasarelaTubo", -3.25, -0.2, 1.0, 1.05, 1.05, 2.5, 10, mats["VidrioDomo"], (0.0, math.pi * 0.5, 0.0))

    # Anillo energetico en azotea + Estanque lineal iluminado
    add_cylinder(col, "N3_PedestalAnillo", 2.4, 0.2, 7.77, 1.4, 1.1, 0.55, 8, mats["TitanioOscuro"])
    add_torus_ring(col, "N3_AnilloEnergia", 2.4, 0.2, 9.15, 1.45, 0.08, mats["LED_Cian"], (0.28, 0.12, 0.0))
    add_box_bounds(col, "N3_EstanqueAgua", -5.8, 0.6, -7.8, -5.2, 0.08, 0.24, mats["AguaSciFi"])
    add_scifi_tree(col, "N3_Arbol1", -9.8, -7.2, 0.05, 1.1, mats, "LED_Cian")
    add_scifi_tree(col, "N3_Arbol2", 9.4, -7.0, 0.05, 1.1, mats, "PlasmaVioleta")


def build_level_4(col, mats):
    add_plot_and_connector(col, 4, 28.0, 24.0, mats)
    # Complejo Cyber-Luxe en L (3 niveles)
    add_box_bounds(col, "N4_BloquePB", -4.2, 8.5, -1.6, 6.0, 0.42, 3.85, mats["TitanioOscuro"])
    add_aero_frustum(col, "N4_BloquePA", 2.15, 2.2, 3.85, 13.0, 7.9, 12.4, 7.4, 3.45, mats["CeramicaBlanca"])
    add_aero_frustum(col, "N4_Nivel3", 2.5, 2.4, 7.30, 9.8, 6.2, 8.8, 5.4, 2.85, mats["CarbonoMedio"])
    add_box_bounds(col, "N4_AlaL_PB", 2.2, 8.5, -6.2, 0.4, 0.42, 3.85, mats["TitanioOscuro"])
    add_aero_frustum(col, "N4_AlaL_PA", 5.35, -2.9, 3.85, 6.6, 6.9, 6.2, 6.4, 3.45, mats["CeramicaBlanca"])
    add_scifi_window(col, "N4_DobleAltura", -0.8, -1.65, 0.65, 4.6, 6.2, "front", mats)
    add_airlock(col, "N4_Esclusa", -0.8, -1.70, 0.42, 2.2, 2.75, mats)

    # Torre Holocore esquinera (~13.5m) con 2 anillos levitantes
    tx, ty = -6.0, 3.5
    add_cylinder(col, "N4_TorreBase", tx, ty, 0.03, 2.85, 2.45, 2.4, 8, mats["TitanioOscuro"])
    add_cylinder(col, "N4_TorreFuste", tx, ty, 2.43, 2.40, 2.15, 6.8, 8, mats["CeramicaBlanca"])
    add_cylinder(col, "N4_TorreObs", tx, ty, 9.23, 2.15, 1.75, 2.1, 8, mats["VidrioSciFi"])
    add_cylinder(col, "N4_TorreAguja", tx, ty, 11.33, 0.25, 0.04, 2.4, 6, mats["AleacionPlata"])
    add_torus_ring(col, "N4_AnilloCian", tx, ty, 10.6, 3.15, 0.09, mats["LED_Cian"], (0.20, 0.10, 0.0))
    add_torus_ring(col, "N4_AnilloVioleta", tx, ty, 11.4, 2.55, 0.08, mats["PlasmaVioleta"], (-0.24, 0.15, 0.0))

    # Espejo de agua infinito + losas flotantes
    add_box_bounds(col, "N4_EspejoAgua", -8.8, 1.6, -9.8, -4.2, 0.08, 0.25, mats["AguaSciFi"])
    for idx in range(6):
        add_box(col, f"N4_LosaFlot_{idx}", -0.8, -3.2 - idx * 1.2, 0.24, 2.3, 0.78, 0.12, mats["CeramicaBlanca"])
    add_scifi_tree(col, "N4_Arbol1", -11.4, -9.4, 0.05, 1.2, mats, "LED_Cian")
    add_scifi_tree(col, "N4_Arbol2", 11.2, -9.2, 0.05, 1.2, mats, "PlasmaVioleta")


def build_level_5(col, mats):
    add_plot_and_connector(col, 5, 34.0, 28.0, mats)
    # Sede monumental + Dos alas escultoricas simetricas
    add_aero_frustum(col, "N5_Podio", 0.0, 1.5, 0.03, 22.0, 14.5, 21.0, 13.5, 0.55, mats["TitanioOscuro"])
    add_box_bounds(col, "N5_SedeCentral", -5.4, 5.4, -3.8, 6.8, 0.58, 7.45, mats["TitanioOscuro"])
    add_aero_frustum(col, "N5_TechoCentral", 0.0, 1.2, 7.45, 12.2, 11.4, 10.6, 9.8, 0.85, mats["CeramicaBlanca"])
    add_scifi_window(col, "N5_FachadaDoble", 0.0, -3.85, 0.95, 8.6, 5.8, "front", mats)
    add_airlock(col, "N5_PortalEntrada", 0.0, -3.92, 0.58, 2.8, 3.25, mats)

    for tag, ax in (("Izq", -8.2), ("Der", 8.2)):
        add_aero_frustum(col, f"N5_AlaPB_{tag}", ax, 1.6, 0.58, 5.8, 10.4, 5.2, 9.6, 3.25, mats["TitanioOscuro"])
        add_aero_frustum(col, f"N5_AlaPA_{tag}", ax, 1.2, 3.83, 6.4, 11.2, 5.4, 9.8, 2.85, mats["CeramicaBlanca"])
        add_scifi_window(col, f"N5_AlaWin_{tag}", ax, -4.18, 4.35, 4.0, 1.85, "front", mats)

    # Torre Cuantica Insignia (~19.0m) con nucleo pulsante y doble anillo contrarrotatorio
    qx, qy = 0.0, 2.0
    add_cylinder(col, "N5_TorreBase", qx, qy, 8.30, 3.4, 2.8, 3.2, 8, mats["CeramicaBlanca"])
    add_cylinder(col, "N5_TorreMedia", qx, qy, 11.50, 2.75, 2.1, 3.6, 8, mats["TitanioOscuro"])
    add_cylinder(col, "N5_CamaraNucleo", qx, qy, 13.1, 1.95, 1.75, 2.4, 8, mats["VidrioDomo"])
    bm_q = bmesh.new()
    bmesh.ops.create_icosphere(bm_q, subdivisions=1, radius=0.95)
    link_mesh(col, "N5_NucleoCuantico", bm_q, mats["LED_Cian"], (qx, qy, 14.3))
    add_cylinder(col, "N5_CoronaTorre", qx, qy, 15.6, 2.1, 1.0, 1.3, 8, mats["CeramicaBlanca"])
    add_cylinder(col, "N5_AgujaCuantica", qx, qy, 16.9, 0.30, 0.04, 2.1, 8, mats["AleacionPlata"])
    add_torus_ring(col, "N5_AnilloCuantico1", qx, qy, 13.8, 4.45, 0.12, mats["LED_Cian"], (0.18, 0.08, 0.0))
    add_torus_ring(col, "N5_AnilloCuantico2", qx, qy, 14.8, 3.65, 0.10, mats["PlasmaVioleta"], (-0.22, 0.14, 0.0))

    # Bio-Domo izquierdo + Plataforma Dronpad VACIA derecha con marca "H"
    add_biodome(col, "N5_BioDomo", -11.8, -5.8, 0.03, 3.3, mats)
    add_empty_dronpad(col, "N5_DronpadVacio", 11.8, -6.2, 0.03, 3.85, mats)

    # Gran espejo de agua frontal + Escultura holografica flotante
    add_box_bounds(col, "N5_GranEspejoAgua", -6.9, 6.9, -11.3, -6.1, 0.09, 0.28, mats["AguaSciFi"])
    bm_h = bmesh.new()
    bmesh.ops.create_icosphere(bm_h, subdivisions=1, radius=0.75)
    link_mesh(col, "N5_EsculturaHolo", bm_h, mats["PlasmaVioleta"], (0.0, -8.7, 2.05))
    add_torus_ring(col, "N5_AnilloHoloPatio", 0.0, -8.7, 2.05, 1.45, 0.065, mats["LED_Cian"], (0.32, -0.18, 0.0))

    for idx, (ax, ay, lk) in enumerate(((-14.8, -12.0, "LED_Cian"), (14.6, -11.8, "PlasmaVioleta"), (-14.8, 11.0, "PlasmaVioleta"), (14.6, 11.0, "LED_Cian"))):
        add_scifi_tree(col, f"N5_Arbol_{idx+1}", ax, ay, 0.05, 1.3, mats, lk)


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
        sub = bpy.data.collections.new(f"Casa08_Nivel{lvl}")
        root.children.link(sub)
        fn(sub, mats)
        if lvl > 1:
            sub.hide_viewport = True
            sub.hide_render = True

    print("Casa Estilo 08 (Futurista Sci-Fi - 5 Niveles) generada con exito.")


if __name__ == "__main__":
    main()
