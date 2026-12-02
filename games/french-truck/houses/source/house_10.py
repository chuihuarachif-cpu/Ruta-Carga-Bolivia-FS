# ==============================================================================
# CASA MODULAR 3D - ESTILO 10: MANSION VICTORIANA (5 NIVELES)
# Script ejecutable para Blender 3.6+ y Blender 4.x (bpy + bmesh)
# Escala real: 1 unidad = 1 metro | Z arriba | Frente hacia -Y | Conector en +X
# NO borra otros objetos de tu escena: solo reemplaza Casa_Estilo10_MansionVictoriana
# Por defecto deja visible Casa10_Nivel1 y oculta Casa10_Nivel2..Casa10_Nivel5
# ==============================================================================
import bpy
import bmesh
import math
from mathutils import Matrix

ROOT_COLLECTION = "Casa_Estilo10_MansionVictoriana"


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


def get_or_create_mat(name, rgba, roughness=0.78, metallic=0.04, emission_rgba=None, emission_strength=0.0, alpha=1.0):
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
        "AzulPizarra":  get_or_create_mat("C10_AzulPizarra",  (0.239, 0.329, 0.404, 1.0), 0.78, 0.04),
        "Burdeos":      get_or_create_mat("C10_Burdeos",      (0.431, 0.165, 0.216, 1.0), 0.80, 0.04),
        "CremaMarfil":  get_or_create_mat("C10_CremaMarfil",  (0.957, 0.933, 0.886, 1.0), 0.72, 0.03),
        "Granito":      get_or_create_mat("C10_Granito",      (0.439, 0.431, 0.416, 1.0), 0.90, 0.04),
        "GranitoClaro": get_or_create_mat("C10_GranitoClaro", (0.553, 0.545, 0.525, 1.0), 0.88, 0.03),
        "TechoPizarra": get_or_create_mat("C10_TechoPizarra", (0.141, 0.161, 0.200, 1.0), 0.74, 0.14),
        "HierroForjado":get_or_create_mat("C10_HierroForjado",(0.114, 0.125, 0.149, 1.0), 0.42, 0.78),
        "LatonDorado":  get_or_create_mat("C10_LatonDorado",  (0.831, 0.686, 0.216, 1.0), 0.30, 0.84),
        "PuertaMadera": get_or_create_mat("C10_PuertaMadera", (0.231, 0.125, 0.106, 1.0), 0.72, 0.02),
        "LadrilloChim": get_or_create_mat("C10_Chimenea",     (0.486, 0.212, 0.173, 1.0), 0.88, 0.00),
        "AdoquinOsc":   get_or_create_mat("C10_AdoquinOsc",   (0.240, 0.260, 0.295, 1.0), 0.90, 0.02),
        "Cesped":       get_or_create_mat("C10_CespedVic",    (0.149, 0.302, 0.169, 1.0), 0.93, 0.00),
        "Seto":         get_or_create_mat("C10_SetoVerde",    (0.118, 0.290, 0.153, 1.0), 0.90, 0.00),
        "RosaCarmesi":  get_or_create_mat("C10_RosaCarmesi",  (0.784, 0.118, 0.227, 1.0), 0.72, 0.00),
        "Ventana":      get_or_create_mat("C10_VentanaAmbar", (0.184, 0.282, 0.345, 1.0), 0.16, 0.64, (1.000, 0.792, 0.478, 1.0), 1.35),
        "CristalInv":   get_or_create_mat("C10_Invernadero",  (0.431, 0.643, 0.722, 1.0), 0.12, 0.45, (1.000, 0.792, 0.478, 1.0), 0.90, 0.66),
        "RelojEsfera":  get_or_create_mat("C10_RelojEsfera",  (1.000, 0.961, 0.863, 1.0), 0.28, 0.00, (1.000, 0.824, 0.510, 1.0), 1.8),
        "Vitral":       get_or_create_mat("C10_RosetonVitral",(0.920, 0.520, 0.280, 1.0), 0.24, 0.00, (1.000, 0.720, 0.360, 1.0), 2.2),
        "FarolGas":     get_or_create_mat("C10_FarolGas",     (1.000, 0.941, 0.780, 1.0), 0.18, 0.00, (1.000, 0.722, 0.302, 1.0), 3.4),
        "AguaFuente":   get_or_create_mat("C10_AguaFuente",   (0.133, 0.600, 0.659, 1.0), 0.10, 0.36, (0.106, 0.553, 0.612, 1.0), 0.55, 0.88),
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


def add_frustum(col, name, cx, cy, z_bot, bot_w, bot_d, top_w, top_d, h, mat):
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


def add_victorian_body(col, prefix, cx, cy, z_bot, w, d, h, wall_mat, mats):
    add_box(col, f"{prefix}_Muro", cx, cy, z_bot, w, d, h, wall_mat)
    add_box(col, f"{prefix}_CornisaSup", cx, cy, z_bot + h - 0.16, w + 0.18, d + 0.18, 0.16, mats["CremaMarfil"])
    add_box(col, f"{prefix}_MolduraBase", cx, cy, z_bot, w + 0.12, d + 0.12, 0.14, mats["CremaMarfil"])


def add_gable_roof(col, prefix, cx, cy, z_base, w, d, ridge_h, oh_eave, oh_gable, ridge_along_x, gable_mat, mats):
    len_r = w if ridge_along_x else d
    span = d if ridge_along_x else w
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
        bmesh.ops.create_cube(bm_s, size=1.0, matrix=Matrix.Diagonal((tot_x, slope_l, 0.18, 1.0)))
        mat_l = Matrix.Translation((0.0, sgn * mid_y, mid_z)) @ Matrix.Rotation(-sgn * pitch, 4, 'X')
        bmesh.ops.transform(bm_s, matrix=mat_l, verts=bm_s.verts)
        link_mesh(col, f"{prefix}_Faldon_{tag}", bm_s, mats["TechoPizarra"], (cx, cy, z_base), (0.0, 0.0, rot_z))


def add_mansard(col, prefix, cx, cy, z_base, w, d, h, inset, mats):
    add_box(col, f"{prefix}_Cornisa", cx, cy, z_base - 0.18, w + 0.62, d + 0.62, 0.22, mats["CremaMarfil"])
    tw, td = max(1.2, w - inset * 2.0), max(1.2, d - inset * 2.0)
    add_frustum(col, f"{prefix}_Mansarda", cx, cy, z_base, w + 0.42, d + 0.42, tw, td, h, mats["TechoPizarra"])
    add_box(col, f"{prefix}_Cresta", cx, cy, z_base + h, tw + 0.14, td + 0.14, 0.36, mats["HierroForjado"])


def add_window(col, name, cx, cy, z_bot, w, h, facing, mats):
    rot_map = {"front": 0.0, "back": math.pi, "east": math.pi * 0.5, "west": -math.pi * 0.5}
    rz = rot_map[facing]
    add_box(col, f"{name}_Marco", cx, cy, z_bot - 0.10, w + 0.22, 0.14, h + 0.20, mats["CremaMarfil"], (0.0, 0.0, rz))
    add_box(col, f"{name}_Vidrio", cx, cy, z_bot, w, 0.17, h, mats["Ventana"], (0.0, 0.0, rz))


def add_bay_window(col, prefix, cx, cy, z_bot, w, d, h, mats):
    add_box(col, f"{prefix}_Cuerpo", cx, cy - d * 0.5, z_bot, w, d, h, mats["AzulPizarra"])
    add_frustum(col, f"{prefix}_Techo", cx, cy - d * 0.5, z_bot + h, w + 0.36, d + 0.32, w * 0.6, 0.15, 0.55, mats["TechoPizarra"])
    add_window(col, f"{prefix}_Win", cx, cy - d - 0.02, z_bot + 0.48, w * 0.56, h - 0.85, "front", mats)


def add_dormer(col, prefix, cx, cy, z_bot, w, d, h, facing, mats):
    add_box(col, f"{prefix}_Cuerpo", cx, cy, z_bot, w, d, h, mats["AzulPizarra"])
    add_gable_roof(col, f"{prefix}_Techo", cx, cy, z_bot + h, w, d + 0.2, 0.72, 0.24, 0.22, False, mats["CremaMarfil"], mats)
    wy = cy - d * 0.52 if facing == "front" else cy + d * 0.52
    add_window(col, f"{prefix}_Win", cx, wy, z_bot + 0.18, w * 0.58, h * 0.72, facing, mats)


def add_octagonal_turret(col, prefix, cx, cy, z_bot, r, h, mats):
    add_cylinder(col, f"{prefix}_Base", cx, cy, z_bot, r * 1.10, r * 1.04, 0.95, 8, mats["Granito"])
    mid_h = h * 0.58
    add_cylinder(col, f"{prefix}_FusteBajo", cx, cy, z_bot + 0.95, r, r, mid_h, 8, mats["AzulPizarra"])
    add_cylinder(col, f"{prefix}_FusteAlto", cx, cy, z_bot + 0.95 + mid_h, r, r * 1.03, h - 0.95 - mid_h, 8, mats["Burdeos"])
    cone_h = r * 2.35
    add_cylinder(col, f"{prefix}_Chapitel", cx, cy, z_bot + h, r * 1.30, 0.0, cone_h, 8, mats["TechoPizarra"])
    add_cylinder(col, f"{prefix}_AgujaOro", cx, cy, z_bot + h + cone_h - 0.10, 0.08, 0.025, 1.25, 6, mats["LatonDorado"])


def add_clock_tower(col, prefix, cx, cy, z_bot, w, total_h, mats):
    fuste_h = total_h * 0.54
    clock_h = 2.95
    belfry_h = 1.95
    add_box(col, f"{prefix}_Base", cx, cy, z_bot, w + 0.44, w + 0.44, 1.25, mats["Granito"])
    add_victorian_body(col, f"{prefix}_Fuste", cx, cy, z_bot + 1.25, w, w, fuste_h - 1.25, mats["AzulPizarra"], mats)
    cz = z_bot + fuste_h
    add_victorian_body(col, f"{prefix}_CamaraReloj", cx, cy, cz, w * 0.96, w * 0.96, clock_h, mats["Burdeos"], mats)
    ds = w * 0.68
    add_box(col, f"{prefix}_EsferaF", cx, cy - w * 0.49, cz + (clock_h - ds) * 0.5, ds, 0.08, ds, mats["RelojEsfera"])
    add_box(col, f"{prefix}_EsferaT", cx, cy + w * 0.49, cz + (clock_h - ds) * 0.5, ds, 0.08, ds, mats["RelojEsfera"])
    add_box(col, f"{prefix}_EsferaD", cx + w * 0.49, cy, cz + (clock_h - ds) * 0.5, 0.08, ds, ds, mats["RelojEsfera"])
    add_box(col, f"{prefix}_EsferaI", cx - w * 0.49, cy, cz + (clock_h - ds) * 0.5, 0.08, ds, ds, mats["RelojEsfera"])

    bz = cz + clock_h
    bw = w * 0.82
    for dx in (-1, 1):
        for dy in (-1, 1):
            add_box(col, f"{prefix}_CampanarioPoste", cx + dx * bw * 0.44, cy + dy * bw * 0.44, bz, 0.20, 0.20, belfry_h, mats["CremaMarfil"])
    add_cylinder(col, f"{prefix}_Campana", cx, cy, bz + 0.65, 0.44, 0.22, 0.60, 10, mats["LatonDorado"])
    sz = bz + belfry_h
    sh = max(2.6, total_h - (sz - z_bot) - 1.0)
    add_frustum(col, f"{prefix}_ChapitelBajo", cx, cy, sz, bw + 0.65, bw + 0.65, bw * 0.44, bw * 0.44, sh * 0.55, mats["TechoPizarra"])
    add_cylinder(col, f"{prefix}_ChapitelAlto", cx, cy, sz + sh * 0.55, bw * 0.34, 0.0, sh * 0.55, 4, mats["TechoPizarra"], math.pi / 4.0)
    add_cylinder(col, f"{prefix}_Veleta", cx, cy, sz + sh * 1.05, 0.06, 0.025, 1.35, 6, mats["LatonDorado"])


def add_conservatory(col, prefix, cx, cy, z_bot, w, d, h, mats):
    add_box(col, f"{prefix}_Murete", cx, cy, z_bot, w, d, 0.85, mats["Granito"])
    add_box(col, f"{prefix}_Cristal", cx, cy, z_bot + 0.85, w - 0.14, d - 0.14, h - 0.85, mats["CristalInv"])
    add_frustum(col, f"{prefix}_TechoCristal", cx, cy, z_bot + h, w + 0.16, d + 0.16, w * 0.45, 0.25, 1.25, mats["CristalInv"])


def add_fountain(col, prefix, cx, cy, z_bot, scale, mats):
    s = scale
    add_cylinder(col, f"{prefix}_Cuenco", cx, cy, z_bot, 2.38 * s, 2.25 * s, 0.52 * s, 12, mats["Granito"])
    add_cylinder(col, f"{prefix}_Agua", cx, cy, z_bot + 0.38 * s, 2.02 * s, 2.02 * s, 0.10 * s, 12, mats["AguaFuente"])
    add_cylinder(col, f"{prefix}_Pedestal", cx, cy, z_bot + 0.42 * s, 0.42 * s, 0.30 * s, 0.95 * s, 8, mats["GranitoClaro"])
    add_cylinder(col, f"{prefix}_TazaSup", cx, cy, z_bot + 1.28 * s, 0.45 * s, 1.05 * s, 0.32 * s, 10, mats["GranitoClaro"])


def add_gazebo(col, prefix, cx, cy, z_bot, r, mats):
    add_cylinder(col, f"{prefix}_Base", cx, cy, z_bot, r * 1.15, r * 1.08, 0.38, 8, mats["Granito"])
    for i in range(8):
        a = (i / 8.0) * math.pi * 2.0
        add_cylinder(col, f"{prefix}_Col_{i}", cx + math.cos(a) * r * 0.92, cy + math.sin(a) * r * 0.92, z_bot + 0.38, 0.09, 0.08, 2.65, 6, mats["CremaMarfil"])
    add_cylinder(col, f"{prefix}_Cupula", cx, cy, z_bot + 3.03, r * 1.18, 0.0, 1.85, 8, mats["HierroForjado"])
    add_box(col, f"{prefix}_Farol", cx, cy, z_bot + 2.50, 0.26, 0.26, 0.34, mats["FarolGas"])


def add_plot_and_connector(col, lvl, pw, pd, mats):
    hw, hd = pw * 0.5, pd * 0.5
    add_box(col, f"N{lvl}_BaseGranito", 0.0, 0.0, -0.14, pw + 0.6, pd + 0.6, 0.12, mats["Granito"])
    add_box(col, f"N{lvl}_Cesped", 0.0, 0.0, -0.02, pw, pd, 0.05, mats["Cesped"])

    gate_h = 2.4 if lvl >= 4 else 1.75
    conn_y = -0.8
    conn_h = 2.8 if lvl == 5 else (2.0 if lvl == 4 else 1.6)

    if lvl >= 2:
        wh = 0.92 if lvl == 5 else 0.62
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
            add_box_bounds(col, f"N{lvl}_Muro_{tag}", x1, x2, y1, y2, 0.0, wh, mats["Granito"])
            add_box_bounds(col, f"N{lvl}_Reja_{tag}", x1, x2, y1, y2, wh, wh + (1.35 if lvl == 5 else 1.0), mats["HierroForjado"])

    # Conector lateral adoquinado hacia +X (Niveles 3, 4 y 5)
    if lvl >= 3:
        start_x = 7.2 if lvl == 3 else (8.8 if lvl == 4 else 10.6)
        end_x = hw + 3.0
        path_w = 4.8 if lvl == 5 else (3.4 if lvl == 4 else 2.6)
        add_box_bounds(col, f"N{lvl}_Conector_Adoquin", start_x, end_x, conn_y - path_w * 0.5, conn_y + path_w * 0.5, 0.03, 0.11, mats["AdoquinOsc"])
        add_box_bounds(col, f"N{lvl}_Conector_BordilloA", start_x, end_x, conn_y - path_w * 0.5 - 0.22, conn_y - path_w * 0.5, 0.08, 0.18, mats["GranitoClaro"])
        add_box_bounds(col, f"N{lvl}_Conector_BordilloB", start_x, end_x, conn_y + path_w * 0.5, conn_y + path_w * 0.5 + 0.22, 0.08, 0.18, mats["GranitoClaro"])
        add_box_bounds(col, f"N{lvl}_Conector_AcopleX", end_x - 0.22, end_x, conn_y - path_w * 0.5, conn_y + path_w * 0.5, 0.11, 0.15, mats["LatonDorado"])

        if lvl == 3:
            px = hw + 0.45
            for idx, py in enumerate((conn_y - 1.78, conn_y + 1.78)):
                add_box(col, f"N3_PilarConector_{idx}", px, py, 0.03, 0.72, 0.72, 2.35, mats["Granito"])
                add_box(col, f"N3_GloboConector_{idx}", px, py, 2.52, 0.34, 0.34, 0.34, mats["FarolGas"])
        elif lvl == 4:
            px = hw + 0.30
            hs = path_w * 0.5 + 0.48
            add_box(col, "N4_PorticoP1", px, conn_y - hs, 0.03, 0.92, 0.92, 3.25, mats["Granito"])
            add_box(col, "N4_PorticoP2", px, conn_y + hs, 0.03, 0.92, 0.92, 3.25, mats["Granito"])
            add_box(col, "N4_PorticoArco", px, conn_y, 3.65, 0.28, path_w + 1.4, 0.55, mats["HierroForjado"])
            add_box(col, "N4_PorticoEscudo", px, conn_y, 4.25, 0.32, 0.45, 0.45, mats["LatonDorado"])
        elif lvl == 5:
            px = hw + 0.40
            hs = path_w * 0.5 + 0.65
            for idx, (ox, oy) in enumerate(((-0.6, -hs), (-0.6, hs), (0.6, -hs), (0.6, hs))):
                add_box(col, f"N5_GranPortonP_{idx}", px + ox, conn_y + oy, 0.03, 0.92, 0.92, 3.95, mats["Granito"])
                add_box(col, f"N5_GranPortonGlobo_{idx}", px + ox, conn_y + oy, 4.18, 0.36, 0.36, 0.36, mats["FarolGas"])
            add_box(col, "N5_GranPortonDobleArco", px, conn_y, 4.55, 1.45, path_w + 1.8, 0.68, mats["HierroForjado"])
            add_box(col, "N5_GranPortonEscudoOro", px, conn_y, 5.25, 0.42, 0.72, 0.85, mats["LatonDorado"])


def build_level_1(col, mats):
    add_plot_and_connector(col, 1, 16.0, 15.0, mats)
    add_box(col, "N1_Basamento", 0.0, 0.0, 0.03, 8.7, 7.6, 0.62, mats["Granito"])
    add_victorian_body(col, "N1_Cottage", 0.0, 0.3, 0.65, 8.5, 6.9, 2.75, mats["AzulPizarra"], mats)
    add_gable_roof(col, "N1_TechoEmpinado", 0.0, 0.3, 3.40, 8.5, 6.9, 2.45, 0.55, 0.52, False, mats["Burdeos"], mats)
    add_bay_window(col, "N1_BayWindow", -2.35, -3.15, 0.65, 2.65, 0.95, 2.45, mats)
    add_box(col, "N1_Puerta", 1.35, -3.16, 0.66, 1.32, 0.18, 2.38, mats["PuertaMadera"])
    add_box_bounds(col, "N1_PorcheBase", -0.6, 4.25, -4.75, -3.15, 0.50, 0.66, mats["GranitoClaro"])
    add_box(col, "N1_PorcheTecho", 1.85, -3.98, 3.22, 5.1, 1.9, 0.16, mats["TechoPizarra"], (-0.24, 0.0, 0.0))
    add_box(col, "N1_Chimenea", -4.45, 1.2, 0.03, 1.05, 1.15, 5.85, mats["LadrilloChim"])
    add_box(col, "N1_Farol", 1.35, -4.30, 2.60, 0.22, 0.22, 0.30, mats["FarolGas"])


def build_level_2(col, mats):
    add_plot_and_connector(col, 2, 20.0, 18.0, mats)
    add_box(col, "N2_Basamento", 0.5, 0.3, 0.03, 10.6, 8.2, 0.65, mats["Granito"])
    add_victorian_body(col, "N2_PB", 0.5, 0.3, 0.68, 10.4, 7.8, 2.85, mats["AzulPizarra"], mats)
    add_victorian_body(col, "N2_PA", 0.5, 0.3, 3.53, 10.2, 7.6, 2.65, mats["AzulPizarra"], mats)
    add_gable_roof(col, "N2_Techo", 0.5, 0.3, 6.18, 10.2, 7.6, 2.35, 0.58, 0.52, True, mats["Burdeos"], mats)
    add_dormer(col, "N2_Buhardilla", 1.8, -2.75, 6.45, 1.85, 1.9, 1.45, "front", mats)
    add_octagonal_turret(col, "N2_TorretaWitchHat", -4.6, -2.8, 0.03, 1.85, 5.65, mats)
    add_bay_window(col, "N2_BayWindow", 3.8, -3.60, 0.68, 2.4, 0.85, 2.55, mats)
    add_box_bounds(col, "N2_PorcheEnvF", -2.8, 7.1, -5.2, -3.6, 0.50, 0.68, mats["GranitoClaro"])
    add_box(col, "N2_ChimeneaDoble", 4.6, 4.35, 0.03, 1.35, 1.10, 8.8, mats["LadrilloChim"])


def build_level_3(col, mats):
    add_plot_and_connector(col, 3, 24.0, 20.0, mats)
    add_box_bounds(col, "N3_Basamento", -4.2, 6.0, -4.0, 4.8, 0.03, 0.72, mats["Granito"])
    add_victorian_body(col, "N3_PB", 0.9, 0.4, 0.75, 9.8, 8.4, 3.05, mats["AzulPizarra"], mats)
    add_victorian_body(col, "N3_PA", 0.9, 0.4, 3.80, 9.6, 8.2, 2.85, mats["Burdeos"], mats)
    add_mansard(col, "N3_Mansarda", 0.9, 0.4, 6.65, 9.6, 8.2, 2.35, 1.15, mats)
    add_dormer(col, "N3_BuhardillaF", 1.8, -3.25, 6.95, 1.75, 1.85, 1.45, "front", mats)
    add_dormer(col, "N3_BuhardillaT", 0.9, 4.05, 6.95, 1.85, 1.85, 1.45, "back", mats)
    add_octagonal_turret(col, "N3_TorretaAlta", 5.4, -2.8, 0.03, 2.05, 6.85, mats)
    add_conservatory(col, "N3_Invernadero", -6.4, 0.0, 0.03, 4.8, 4.8, 3.65, mats)
    add_bay_window(col, "N3_BayWindow", -2.2, -3.80, 0.75, 2.45, 0.85, 2.75, mats)


def build_level_4(col, mats):
    add_plot_and_connector(col, 4, 28.0, 24.0, mats)
    add_box_bounds(col, "N4_PatioFormal", -8.4, 8.4, -11.6, -1.8, 0.03, 0.11, mats["AdoquinOsc"])
    add_victorian_body(col, "N4_BloquePB", 2.1, 2.1, 0.80, 12.6, 7.8, 3.25, mats["AzulPizarra"], mats)
    add_victorian_body(col, "N4_BloquePA", 2.1, 2.1, 4.05, 12.4, 7.6, 3.05, mats["Burdeos"], mats)
    add_mansard(col, "N4_MansardaPrinc", 2.1, 2.1, 7.10, 12.4, 7.6, 2.75, 1.25, mats)
    add_victorian_body(col, "N4_AlaL_PB", 5.3, -2.8, 0.80, 6.2, 6.4, 3.25, mats["AzulPizarra"], mats)
    add_victorian_body(col, "N4_AlaL_PA", 5.3, -2.8, 4.05, 6.0, 6.2, 3.05, mats["Burdeos"], mats)
    add_mansard(col, "N4_MansardaAlaL", 5.3, -2.8, 7.10, 6.0, 6.2, 2.65, 1.15, mats)
    add_clock_tower(col, "N4_TorreReloj", -5.6, 2.4, 0.03, 4.0, 15.2, mats)
    add_octagonal_turret(col, "N4_TorretaSec", 8.4, -5.8, 0.03, 1.95, 7.2, mats)
    add_conservatory(col, "N4_InvernaderoAmp", -8.8, -3.2, 0.03, 5.6, 4.8, 3.95, mats)
    add_fountain(col, "N4_FuentePatio", -0.8, -8.2, 0.11, 0.96, mats)


def build_level_5(col, mats):
    add_plot_and_connector(col, 5, 34.0, 28.0, mats)
    add_box_bounds(col, "N5_ExplanadaImperial", -11.8, 11.8, -13.0, -2.2, 0.03, 0.12, mats["AdoquinOsc"])
    # Pabellon Central + Gran Torre del Reloj Imperial (~19.6m)
    add_victorian_body(col, "N5_CentralPB", 0.0, 1.7, 0.88, 10.8, 10.2, 3.55, mats["AzulPizarra"], mats)
    add_victorian_body(col, "N5_CentralPA", 0.0, 1.7, 4.43, 10.4, 9.8, 3.25, mats["Burdeos"], mats)
    add_mansard(col, "N5_CupulaCentral", 0.0, 1.7, 7.68, 10.4, 9.8, 2.85, 1.45, mats)
    add_clock_tower(col, "N5_TorreRelojImperial", 0.0, 1.6, 9.85, 4.4, 10.0, mats)
    add_box(col, "N5_RosetonVitral", 0.0, -6.08, 8.20, 1.75, 0.12, 1.75, mats["Vitral"])

    # Dos alas simetricas + 2 torretas esquineras
    for tag, ax in (("Izq", -8.2), ("Der", 8.2)):
        add_victorian_body(col, f"N5_AlaPB_{tag}", ax, 1.8, 0.85, 5.4, 9.0, 3.35, mats["AzulPizarra"], mats)
        add_victorian_body(col, f"N5_AlaPA_{tag}", ax, 1.8, 4.20, 5.2, 8.6, 2.95, mats["Burdeos"], mats)
        add_mansard(col, f"N5_MansardaAla_{tag}", ax, 1.8, 7.15, 5.2, 8.6, 2.45, 1.05, mats)
        add_dormer(col, f"N5_BuhardillaF_{tag}", ax, -2.05, 7.45, 1.65, 1.75, 1.45, "front", mats)
        add_dormer(col, f"N5_BuhardillaT_{tag}", ax, 5.65, 7.45, 1.65, 1.75, 1.45, "back", mats)

    add_octagonal_turret(col, "N5_TorretaIzq", -10.8, -2.6, 0.03, 2.05, 7.45, mats)
    add_octagonal_turret(col, "N5_TorretaDer", 10.8, -2.6, 0.03, 2.05, 7.45, mats)
    add_conservatory(col, "N5_InvernaderoReal", -13.1, 1.1, 0.03, 5.0, 6.2, 4.25, mats)
    add_gazebo(col, "N5_GlorietaVictoriana", 11.4, -8.6, 0.03, 2.45, mats)
    add_fountain(col, "N5_GranFuenteImperial", 0.0, -9.8, 0.12, 1.18, mats)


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
        sub = bpy.data.collections.new(f"Casa10_Nivel{lvl}")
        root.children.link(sub)
        fn(sub, mats)
        if lvl > 1:
            sub.hide_viewport = True
            sub.hide_render = True

    print("Casa Estilo 10 (Mansion Victoriana - 5 Niveles) generada con exito. Coleccion 10/10 completa.")


if __name__ == "__main__":
    main()
