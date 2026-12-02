# ==============================================================================
# CASA MODULAR 3D - ESTILO 09: CASA DEL ARBOL / SANTUARIO ARBOREO (5 NIVELES)
# Script ejecutable para Blender 3.6+ y Blender 4.x (bpy + bmesh)
# Escala real: 1 unidad = 1 metro | Z arriba | Frente hacia -Y | Conector en +X
# NO borra otros objetos de tu escena: solo reemplaza "Casa_Estilo09_CasaDelArbol"
# Por defecto deja visible Casa09_Nivel1 y oculta Casa09_Nivel2..Casa09_Nivel5
# ==============================================================================
import bpy
import bmesh
import math
from mathutils import Matrix, Vector

ROOT_COLLECTION = "Casa_Estilo09_CasaDelArbol"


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
            # Compatible automaticamente con Blender 4.x ("Emission Color") y Blender 3.6 ("Emission")
            if "Emission Color" in bsdf.inputs:
                bsdf.inputs["Emission Color"].default_value = emission_rgba
            elif "Emission" in bsdf.inputs:
                bsdf.inputs["Emission"].default_value = emission_rgba
            if "Emission Strength" in bsdf.inputs:
                bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def create_materials():
    return {
        "CortezaOsc":   get_or_create_mat("C09_CortezaOscura", (0.290, 0.196, 0.133, 1.0), 0.94, 0.00),
        "CortezaMed":   get_or_create_mat("C09_CortezaMedia",  (0.361, 0.243, 0.169, 1.0), 0.92, 0.00),
        "Cedro":        get_or_create_mat("C09_Cedro",         (0.549, 0.369, 0.235, 1.0), 0.80, 0.00),
        "RobleCalido":  get_or_create_mat("C09_RobleCalido",   (0.659, 0.463, 0.310, 1.0), 0.78, 0.00),
        "RobleOsc":     get_or_create_mat("C09_RobleOscuro",   (0.420, 0.267, 0.165, 1.0), 0.84, 0.00),
        "Cuerda":       get_or_create_mat("C09_CuerdaCanamo",  (0.788, 0.678, 0.486, 1.0), 0.90, 0.00),
        "TejaMadera":   get_or_create_mat("C09_TejaMadera",    (0.353, 0.259, 0.180, 1.0), 0.84, 0.00),
        "TejaMusgo":    get_or_create_mat("C09_TejaMusgo",     (0.243, 0.361, 0.204, 1.0), 0.88, 0.00),
        "Copa1":        get_or_create_mat("C09_CopaBosque1",   (0.176, 0.353, 0.153, 1.0), 0.88, 0.00),
        "Copa2":        get_or_create_mat("C09_CopaBosque2",   (0.235, 0.451, 0.188, 1.0), 0.86, 0.00),
        "Copa3":        get_or_create_mat("C09_CopaBosque3",   (0.306, 0.541, 0.231, 1.0), 0.85, 0.00),
        "Copa4":        get_or_create_mat("C09_CopaBosque4",   (0.424, 0.639, 0.275, 1.0), 0.84, 0.00),
        "PiedraMusgo":  get_or_create_mat("C09_PiedraMusgo",   (0.373, 0.400, 0.349, 1.0), 0.94, 0.00),
        "Cesped":       get_or_create_mat("C09_PastoMusgoso",  (0.235, 0.408, 0.184, 1.0), 0.94, 0.00),
        "AguaBosque":   get_or_create_mat("C09_AguaBosque",    (0.169, 0.541, 0.557, 1.0), 0.12, 0.36, (0.118, 0.459, 0.478, 1.0), 0.40, 0.88),
        "VentanaCalida":get_or_create_mat("C09_VentanaCalida", (0.165, 0.231, 0.259, 1.0), 0.20, 0.50, (1.000, 0.812, 0.459, 1.0), 1.45),
        "FarolCalido":  get_or_create_mat("C09_FarolCalido",   (1.000, 0.941, 0.761, 1.0), 0.22, 0.00, (1.000, 0.812, 0.459, 1.0), 3.4),
        "Fuego":        get_or_create_mat("C09_FuegoFogata",   (1.000, 0.541, 0.141, 1.0), 0.25, 0.00, (1.000, 0.322, 0.000, 1.0), 3.8),
        "SetaRoja":     get_or_create_mat("C09_SetaRoja",      (0.788, 0.231, 0.169, 1.0), 0.72, 0.00),
        "Conector":     get_or_create_mat("C09_ConectorMarca", (0.918, 0.702, 0.031, 1.0), 0.55, 0.00),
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


def add_strut(col, name, p1, p2, thick, mat, is_cyl=False):
    v1, v2 = Vector(p1), Vector(p2)
    diff = v2 - v1
    length = diff.length
    if length < 0.02:
        return None
    mid = (v1 + v2) * 0.5
    quat = Vector((0.0, 0.0, 1.0)).rotation_difference(diff.normalized())
    bm = bmesh.new()
    if is_cyl:
        bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=6, radius1=thick, radius2=thick * 0.85, depth=length)
    else:
        bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Diagonal((thick, thick, length, 1.0)))
    return link_mesh(col, name, bm, mat, tuple(mid), tuple(quat.to_euler()))


def add_hero_tree(col, prefix, cx, cy, trunk_r, trunk_h, roots, canopy_z, spread, tiers, mats):
    """Arbol ancestral con raices acampanadas, tronco robusto, ramas y copa multicapa."""
    add_cylinder(col, f"{prefix}_TroncoBajo", cx, cy, 0.0, trunk_r * 1.18, trunk_r * 0.88, trunk_h * 0.45, 9, mats["CortezaOsc"])
    add_cylinder(col, f"{prefix}_TroncoAlto", cx, cy, trunk_h * 0.43, trunk_r * 0.88, trunk_r * 0.62, trunk_h * 0.57, 8, mats["CortezaOsc"])

    for i in range(roots):
        ang = (i / roots) * math.pi * 2.0 + 0.25
        p1 = (cx + math.cos(ang) * trunk_r * 0.65, cy + math.sin(ang) * trunk_r * 0.65, trunk_r * 1.45)
        p2 = (cx + math.cos(ang) * trunk_r * 2.25, cy + math.sin(ang) * trunk_r * 2.25, 0.02)
        add_strut(col, f"{prefix}_Raiz_{i}", p1, p2, trunk_r * 0.40, mats["CortezaOsc"], True)

    leaf_keys = ("Copa1", "Copa2", "Copa3", "Copa4")
    for t in range(tiers):
        tz = canopy_z + t * (spread * 0.34)
        tr = spread * (1.0 - t * 0.24)
        blobs = 7 if t == 0 else 5
        for k in range(blobs):
            ang = (k / blobs) * math.pi * 2.0 + t * 0.7
            dist = tr * (0.45 + (k % 2) * 0.22)
            bx = cx + math.cos(ang) * dist
            by = cy + math.sin(ang) * dist
            br = tr * (0.42 + ((k + t) % 3) * 0.07)
            bm = bmesh.new()
            bmesh.ops.create_icosphere(bm, subdivisions=1, radius=br)
            bmesh.ops.scale(bm, vec=(1.18, 1.18, 0.74), verts=bm.verts)
            link_mesh(col, f"{prefix}_Copa_T{t}_{k}", bm, mats[leaf_keys[(k + t) % 4]], (bx, by, tz))

    bm_top = bmesh.new()
    bmesh.ops.create_icosphere(bm_top, subdivisions=1, radius=spread * 0.44)
    bmesh.ops.scale(bm_top, vec=(1.15, 1.15, 0.78), verts=bm_top.verts)
    link_mesh(col, f"{prefix}_CopaCorona", bm_top, mats["Copa4"], (cx, cy, canopy_z + tiers * (spread * 0.32) + 0.35))


def add_gable_roof(col, prefix, cx, cy, z_base, w, d, ridge_h, mats):
    hs, hl = d * 0.5, w * 0.5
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
    link_mesh(col, f"{prefix}_Hastial", bm, mats["Cedro"], (cx, cy, z_base))

    pitch = math.atan2(ridge_h, hs)
    run = hs + 0.48
    slope_l = run / math.cos(pitch)
    mid_y = run * 0.5
    mid_z = ridge_h - (run * 0.5) * math.tan(pitch) + 0.08
    for tag, sgn in (("F", -1.0), ("T", 1.0)):
        bm_s = bmesh.new()
        bmesh.ops.create_cube(bm_s, size=1.0, matrix=Matrix.Diagonal((w + 0.90, slope_l, 0.18, 1.0)))
        mat_l = Matrix.Translation((0.0, sgn * mid_y, mid_z)) @ Matrix.Rotation(-sgn * pitch, 4, 'X')
        bmesh.ops.transform(bm_s, matrix=mat_l, verts=bm_s.verts)
        link_mesh(col, f"{prefix}_Faldon_{tag}", bm_s, mats["TejaMadera"], (cx, cy, z_base))


def add_cabin(col, prefix, cx, cy, z_bot, w, d, h, ridge_h, mats):
    add_box(col, f"{prefix}_Cuerpo", cx, cy, z_bot, w, d, h, mats["Cedro"])
    add_gable_roof(col, f"{prefix}_Techo", cx, cy, z_bot + h, w, d, ridge_h, mats)
    add_box(col, f"{prefix}_Puerta", cx - w * 0.16, cy - d * 0.5 - 0.05, z_bot, 0.95, 0.14, min(2.0, h - 0.3), mats["RobleOsc"])
    add_box(col, f"{prefix}_WinF", cx + w * 0.24, cy - d * 0.5 - 0.06, z_bot + h * 0.42, 0.85, 0.12, 0.85, mats["VentanaCalida"])
    add_box(col, f"{prefix}_Farol", cx, cy - d * 0.5 - 0.35, z_bot + h - 0.55, 0.22, 0.22, 0.28, mats["FarolCalido"])


def add_gazebo(col, prefix, cx, cy, z_deck, radius, wall_h, closed, mats):
    add_cylinder(col, f"{prefix}_Base", cx, cy, z_deck - 0.20, radius * 1.04, radius * 1.08, 0.22, 8, mats["Cedro"])
    if closed:
        add_cylinder(col, f"{prefix}_Cuerpo", cx, cy, z_deck, radius * 0.82, radius * 0.82, wall_h, 8, mats["Cedro"])
        add_box(col, f"{prefix}_Win", cx, cy - radius * 0.82, z_deck + wall_h * 0.35, 0.95, 0.14, 1.05, mats["VentanaCalida"])
    else:
        add_cylinder(col, f"{prefix}_Antepecho", cx, cy, z_deck, radius * 0.94, radius * 0.94, 0.78, 8, mats["RobleCalido"])
    cone_h = radius * 1.05
    add_cylinder(col, f"{prefix}_TechoConico", cx, cy, z_deck + wall_h, radius * 1.32, 0.0, cone_h, 8, mats["TejaMadera"])


def add_suspension_bridge(col, prefix, p1, p2, sag, width, mats):
    """Puente colgante en curva catenaria con tablones y cuerdas laterales."""
    v1, v2 = Vector(p1), Vector(p2)
    span = (v2 - v1).length
    segs = max(10, int(span / 0.55))
    flat = Vector((v2.x - v1.x, v2.y - v1.y, 0.0)).normalized()
    side = Vector((-flat.y, flat.x, 0.0)) * (width * 0.5)

    for i in range(segs):
        t = (i + 0.5) / segs
        pos = v1.lerp(v2, t)
        pos.z -= math.sin(t * math.pi) * sag
        ang_z = math.atan2(flat.y, flat.x)
        add_box(col, f"{prefix}_Tabla_{i}", pos.x, pos.y, pos.z, (span / segs) * 0.82, width, 0.09, mats["Cedro"], (0.0, 0.0, ang_z))
        if i % 3 == 0:
            pL = pos + side
            pR = pos - side
            add_box(col, f"{prefix}_LuzL_{i}", pL.x, pL.y, pL.z + 0.90, 0.18, 0.18, 0.18, mats["FarolCalido"])
            add_box(col, f"{prefix}_LuzR_{i}", pR.x, pR.y, pR.z + 0.90, 0.18, 0.18, 0.18, mats["FarolCalido"])


def add_campfire(col, prefix, cx, cy, z_bot, radius, mats):
    add_cylinder(col, f"{prefix}_CirculoPiedra", cx, cy, z_bot, radius, radius * 0.95, 0.36, 10, mats["PiedraMusgo"])
    add_cylinder(col, f"{prefix}_Llama", cx, cy, z_bot + 0.22, 0.32, 0.02, 0.78, 5, mats["Fuego"])


def add_plot_and_connector(col, lvl, pw, pd, mats):
    hw, hd = pw * 0.5, pd * 0.5
    add_box(col, f"N{lvl}_BasePiedra", 0.0, 0.0, -0.14, pw + 0.6, pd + 0.6, 0.12, mats["PiedraMusgo"])
    add_box(col, f"N{lvl}_PastoMusgoso", 0.0, 0.0, -0.02, pw, pd, 0.05, mats["Cesped"])

    gate_h = 2.4 if lvl >= 4 else 1.7
    conn_y = -0.8
    conn_h = 2.6 if lvl == 5 else (2.0 if lvl == 4 else 1.6)

    if lvl >= 2:
        wh = 0.95 if lvl <= 3 else (1.15 if lvl == 4 else 1.55)
        wmat = mats["CortezaMed"] if lvl <= 3 else (mats["Copa1"] if lvl == 4 else mats["PiedraMusgo"])
        segs = [
            ("FI", -hw, -gate_h, -hd - 0.20, -hd + 0.20),
            ("FD", gate_h, hw, -hd - 0.20, -hd + 0.20),
            ("T", -hw, hw, hd - 0.20, hd + 0.20),
            ("I", -hw - 0.20, -hw + 0.20, -hd, hd),
        ]
        if lvl >= 3:
            segs.append(("DA", hw - 0.20, hw + 0.20, -hd, conn_y - conn_h))
            segs.append(("DB", hw - 0.20, hw + 0.20, conn_y + conn_h, hd))
        else:
            segs.append(("D", hw - 0.20, hw + 0.20, -hd, hd))
        for tag, x1, x2, y1, y2 in segs:
            add_box_bounds(col, f"N{lvl}_Cerco_{tag}", x1, x2, y1, y2, 0.0, wh, wmat)

    if lvl >= 3:
        start_x = 6.8 if lvl == 3 else (8.6 if lvl == 4 else 10.6)
        end_x = hw + 3.0
        path_w = 4.4 if lvl == 5 else (3.2 if lvl == 4 else 2.6)
        add_box_bounds(col, f"N{lvl}_Conector_Piedra", start_x, end_x, conn_y - path_w * 0.5, conn_y + path_w * 0.5, 0.03, 0.11, mats["PiedraMusgo"])
        add_box_bounds(col, f"N{lvl}_Conector_BordeA", start_x, end_x, conn_y - path_w * 0.5 - 0.22, conn_y - path_w * 0.5, 0.05, 0.24, mats["CortezaMed"])
        add_box_bounds(col, f"N{lvl}_Conector_BordeB", start_x, end_x, conn_y + path_w * 0.5, conn_y + path_w * 0.5 + 0.22, 0.05, 0.24, mats["CortezaMed"])
        add_box_bounds(col, f"N{lvl}_Conector_AcopleX", end_x - 0.24, end_x, conn_y - path_w * 0.5, conn_y + path_w * 0.5, 0.10, 0.14, mats["Conector"])

        if lvl == 3:
            px = hw + 0.45
            for idx, py in enumerate((conn_y - 1.78, conn_y + 1.78)):
                add_cylinder(col, f"N3_Totem_{idx}", px, py, 0.03, 0.30, 0.24, 2.65, 7, mats["CortezaOsc"])
                add_box(col, f"N3_FarolTotem_{idx}", px + 0.30, py, 2.25, 0.22, 0.22, 0.28, mats["FarolCalido"])
        elif lvl == 4:
            px = hw + 0.30
            hs = path_w * 0.5 + 0.42
            add_cylinder(col, "N4_PorticoP1", px, conn_y - hs, 0.03, 0.34, 0.26, 3.65, 7, mats["CortezaOsc"])
            add_cylinder(col, "N4_PorticoP2", px, conn_y + hs, 0.03, 0.34, 0.26, 3.65, 7, mats["CortezaOsc"])
            add_strut(col, "N4_PorticoArco1", (px, conn_y - hs, 3.55), (px, conn_y, 3.85), 0.24, mats["CortezaMed"], True)
            add_strut(col, "N4_PorticoArco2", (px, conn_y + hs, 3.55), (px, conn_y, 3.85), 0.24, mats["CortezaMed"], True)
            add_box(col, "N4_PorticoLuz", px, conn_y, 3.35, 0.24, 0.24, 0.30, mats["FarolCalido"])
        elif lvl == 5:
            px = hw + 0.40
            hs = path_w * 0.5 + 0.65
            add_cylinder(col, "N5_GranPortonP1", px, conn_y - hs, 0.03, 0.46, 0.34, 4.95, 8, mats["CortezaOsc"])
            add_cylinder(col, "N5_GranPortonP2", px, conn_y + hs, 0.03, 0.46, 0.34, 4.95, 8, mats["CortezaOsc"])
            add_strut(col, "N5_GranPortonArco1", (px, conn_y - hs, 4.65), (px, conn_y, 5.45), 0.32, mats["CortezaOsc"], True)
            add_strut(col, "N5_GranPortonArco2", (px, conn_y + hs, 4.65), (px, conn_y, 5.45), 0.32, mats["CortezaOsc"], True)
            bm_f = bmesh.new()
            bmesh.ops.create_icosphere(bm_f, subdivisions=1, radius=1.35)
            bmesh.ops.scale(bm_f, vec=(1.0, 2.2, 0.65), verts=bm_f.verts)
            link_mesh(col, "N5_GranPortonFollaje", bm_f, mats["Copa2"], (px, conn_y, 5.55))
            add_box(col, "N5_GranPortonLuz", px, conn_y, 4.65, 0.28, 0.28, 0.34, mats["FarolCalido"])


def build_level_1(col, mats):
    add_plot_and_connector(col, 1, 16.0, 15.0, mats)
    add_hero_tree(col, "N1_Roble", 0.0, 0.35, 0.95, 5.8, 5, 5.55, 3.8, 2, mats)
    add_box(col, "N1_Plataforma", 0.2, -0.35, 2.42, 5.4, 4.8, 0.18, mats["Cedro"])
    add_cabin(col, "N1_Cabana", 0.2, 0.15, 2.6, 3.6, 3.2, 2.35, 1.15, mats)
    add_strut(col, "N1_EscaleraI", (-0.3, -4.15, 0.03), (-0.3, -2.72, 2.60), 0.11, mats["RobleOsc"])
    add_strut(col, "N1_EscaleraD", (0.7, -4.15, 0.03), (0.7, -2.72, 2.60), 0.11, mats["RobleOsc"])
    # Rama y columpio de cuerda
    add_strut(col, "N1_RamaColumpio", (-0.5, 0.2, 3.6), (-3.55, -0.3, 4.15), 0.24, mats["CortezaOsc"], True)
    add_box(col, "N1_AsientoColumpio", -3.15, -0.22, 1.25, 0.96, 0.38, 0.08, mats["RobleCalido"])
    add_cylinder(col, "N1_Tocon", 3.6, -2.6, 0.03, 0.52, 0.44, 0.55, 7, mats["CortezaOsc"])


def build_level_2(col, mats):
    add_plot_and_connector(col, 2, 20.0, 18.0, mats)
    add_hero_tree(col, "N2_RobleAncestral", 0.0, 0.4, 1.32, 8.2, 6, 7.65, 4.8, 3, mats)
    add_box(col, "N2_Plataforma1", 0.0, -0.2, 2.42, 7.2, 5.8, 0.18, mats["Cedro"])
    add_cabin(col, "N2_CabanaP1", 0.0, 0.35, 2.6, 4.8, 3.8, 2.55, 1.15, mats)
    add_box(col, "N2_Plataforma2", -0.3, -0.35, 5.42, 4.8, 4.4, 0.18, mats["Cedro"])
    add_cabin(col, "N2_MiradorP2", -0.3, 0.10, 5.6, 3.2, 2.8, 2.15, 1.35, mats)
    # Polea con cubeta
    add_strut(col, "N2_BrazoPolea", (3.2, -0.6, 4.8), (4.5, -0.6, 5.0), 0.14, mats["RobleOsc"])
    add_cylinder(col, "N2_Cubeta", 4.35, -0.6, 1.72, 0.24, 0.32, 0.48, 8, mats["RobleCalido"])


def build_level_3(col, mats):
    add_plot_and_connector(col, 3, 24.0, 20.0, mats)
    # Arbol principal + 2 niveles
    add_hero_tree(col, "N3_ArbolPrinc", -3.2, 0.6, 1.45, 9.6, 6, 9.2, 5.2, 3, mats)
    add_box(col, "N3_Plat1", -3.2, 0.2, 2.62, 7.2, 6.0, 0.18, mats["Cedro"])
    add_cabin(col, "N3_Cabana1", -3.3, 0.6, 2.8, 4.8, 4.0, 2.65, 1.15, mats)
    add_box(col, "N3_Plat2", -3.2, 0.3, 5.62, 5.2, 4.6, 0.18, mats["Cedro"])
    add_cabin(col, "N3_Cabana2", -3.2, 0.6, 5.8, 3.6, 3.2, 2.25, 1.45, mats)
    # Arbol companero + Pabellon octogonal + Puente colgante
    add_hero_tree(col, "N3_ArbolComp", 5.0, -0.4, 1.05, 8.0, 5, 7.6, 4.0, 2, mats)
    add_gazebo(col, "N3_PabellonOct", 5.0, -0.4, 3.6, 2.55, 2.25, False, mats)
    add_suspension_bridge(col, "N3_PuenteColgante", (0.35, -0.1, 2.95), (2.65, -0.35, 3.55), 0.55, 1.35, mats)


def build_level_4(col, mats):
    add_plot_and_connector(col, 4, 28.0, 24.0, mats)
    # 3 Arboles en L + Torre Vigia de Copa (~15.2m)
    add_hero_tree(col, "N4_ArbolCentral", -2.0, 2.4, 1.75, 11.4, 7, 10.6, 5.8, 3, mats)
    add_box(col, "N4_Plat1", -2.0, 2.0, 2.62, 8.6, 6.8, 0.18, mats["Cedro"])
    add_cabin(col, "N4_LodgeP1", -2.0, 2.4, 2.8, 5.6, 4.4, 2.85, 1.25, mats)
    add_box(col, "N4_Plat2", -2.0, 2.2, 5.82, 6.2, 5.2, 0.18, mats["Cedro"])
    add_cabin(col, "N4_LodgeP2", -2.0, 2.5, 6.0, 4.2, 3.6, 2.55, 1.45, mats)
    add_gazebo(col, "N4_TorreVigia", -2.0, 2.4, 10.6, 2.05, 2.35, True, mats)
    add_box(col, "N4_BalizaTorre", -2.0, 2.4, 15.15, 0.36, 0.36, 0.42, mats["FarolCalido"])

    add_hero_tree(col, "N4_ArbolDer", 5.8, -2.2, 1.18, 8.6, 5, 8.2, 4.2, 2, mats)
    add_cabin(col, "N4_Estudio", 6.0, -2.0, 3.4, 3.3, 3.0, 2.25, 1.15, mats)
    add_hero_tree(col, "N4_ArbolIzq", -8.2, -2.8, 1.12, 8.4, 5, 8.0, 4.0, 2, mats)
    add_gazebo(col, "N4_TerrazaMirador", -8.2, -2.8, 3.6, 2.45, 2.15, False, mats)

    add_suspension_bridge(col, "N4_Puente1", (1.85, 0.5, 3.0), (3.55, -1.55, 3.45), 0.52, 1.35, mats)
    add_suspension_bridge(col, "N4_Puente2", (-5.65, 0.4, 3.0), (-6.55, -1.25, 3.6), 0.48, 1.35, mats)
    # Arroyo + puente arqueado + fogata
    add_box_bounds(col, "N4_Arroyo", -11.4, 11.4, -8.8, -5.8, 0.03, 0.16, mats["AguaBosque"])
    add_box_bounds(col, "N4_PuenteArroyo", -2.7, -0.5, -9.2, -5.4, 0.25, 0.42, mats["Cedro"])
    add_campfire(col, "N4_Fogata", 3.2, -3.6, 0.03, 1.05, mats)


def build_level_5(col, mats):
    add_plot_and_connector(col, 5, 34.0, 28.0, mats)
    # Colosal Arbol Madre Central (~19.5m) + Ciudadela 3 Alturas
    add_hero_tree(col, "N5_ArbolMadre", 0.0, 1.6, 2.35, 14.8, 8, 13.6, 7.6, 3, mats)
    add_cylinder(col, "N5_TerrazaN1", 0.0, 1.6, 2.60, 6.4, 6.6, 0.24, 12, mats["Cedro"])
    add_cylinder(col, "N5_VestibuloN1", 0.0, 1.6, 2.84, 4.5, 4.4, 3.15, 8, mats["Cedro"])
    add_box(col, "N5_AscensorCabina", 5.4, -0.8, 3.8, 0.92, 0.92, 1.35, mats["RobleCalido"])

    add_box(col, "N5_PlatN2", 0.0, 1.4, 6.02, 12.6, 7.6, 0.18, mats["Cedro"])
    add_cabin(col, "N5_SalonCentral", 0.0, 1.6, 6.2, 5.4, 4.8, 3.1, 1.55, mats)
    add_cabin(col, "N5_AlaIzq", -4.6, 1.4, 6.2, 3.6, 3.8, 2.6, 1.35, mats)
    add_cabin(col, "N5_AlaDer", 4.6, 1.4, 6.2, 3.6, 3.8, 2.6, 1.35, mats)

    add_gazebo(col, "N5_PabellonReal", 0.0, 1.6, 10.2, 3.45, 2.85, True, mats)
    add_gazebo(col, "N5_Observatorio", 0.0, 1.6, 16.0, 1.75, 1.75, True, mats)
    add_box(col, "N5_FaroCopa", 0.0, 1.6, 19.55, 0.48, 0.48, 0.56, mats["FarolCalido"])

    # 4 Arboles Satelite + 3 Puentes Colgantes
    add_hero_tree(col, "N5_Sat1", -10.2, -3.6, 1.15, 9.2, 5, 8.6, 4.2, 2, mats)
    add_gazebo(col, "N5_GazeboSat1", -10.2, -3.6, 4.2, 2.55, 2.2, False, mats)
    add_hero_tree(col, "N5_Sat2", 10.2, -3.6, 1.15, 9.2, 5, 8.6, 4.2, 2, mats)
    add_gazebo(col, "N5_GazeboSat2", 10.2, -3.6, 4.2, 2.55, 2.2, True, mats)
    add_hero_tree(col, "N5_Sat3", -9.8, 7.2, 1.10, 9.8, 5, 9.2, 4.0, 2, mats)
    add_gazebo(col, "N5_MiradorSat3", -9.8, 7.2, 5.2, 2.25, 2.1, False, mats)
    add_hero_tree(col, "N5_Sat4", 9.8, 7.2, 1.15, 10.2, 5, 9.6, 4.4, 2, mats)

    add_suspension_bridge(col, "N5_Puente1", (-5.4, -1.0, 3.6), (-8.2, -2.8, 4.2), 0.58, 1.45, mats)
    add_suspension_bridge(col, "N5_Puente2", (5.4, -1.0, 3.6), (8.2, -2.8, 4.2), 0.58, 1.45, mats)
    add_suspension_bridge(col, "N5_Puente3", (-5.6, 3.4, 6.2), (-8.0, 6.2, 5.2), 0.52, 1.35, mats)

    # Gran Estanque + Puente + Fogata Ceremonial
    add_box_bounds(col, "N5_GranEstanque", -11.2, 11.2, -11.6, -7.6, 0.03, 0.18, mats["AguaBosque"])
    add_box_bounds(col, "N5_PuenteEstanque", -1.3, 1.3, -12.0, -7.2, 0.30, 0.52, mats["Cedro"])
    add_campfire(col, "N5_FogataCeremonial", -6.2, -4.4, 0.03, 1.18, mats)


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
        sub = bpy.data.collections.new(f"Casa09_Nivel{lvl}")
        root.children.link(sub)
        fn(sub, mats)
        if lvl > 1:
            sub.hide_viewport = True
            sub.hide_render = True

    print("Casa Estilo 09 (Casa del Arbol / Santuario Arboreo - 5 Niveles) generada con exito.")


if __name__ == "__main__":
    main()
