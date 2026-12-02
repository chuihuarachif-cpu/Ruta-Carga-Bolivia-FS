# ==============================================================================
# CASA MODULAR 3D - ESTILO 03: CABANA ALPINA / REFUGIO DE MONTANA (5 NIVELES)
# Script completo para Blender 3.6+ y Blender 4.x (bpy + bmesh)
# Escala real: 1 unidad = 1 metro | Centrada en (0, 0, 0) | Frente hacia -Y
# NO borra tu escena actual: solo reemplaza la coleccion "Casa_Estilo03_CabanaAlpina"
#
# PARA ALTERNAR ENTRE NIVELES EN BLENDER:
#   - Cambia ACTIVE_LEVEL abajo (1 a 5) antes de ejecutar, o simplemente
#   - Activa/desactiva el icono del ojo en el Outliner para Casa03_Nivel1..Nivel5
# ==============================================================================
import bpy
import bmesh
import math
from mathutils import Matrix, Vector

ROOT_COLLECTION = "Casa_Estilo03_CabanaAlpina"
ACTIVE_LEVEL = 5  # Cambia de 1 a 5 para elegir que nivel queda visible por defecto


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


def get_or_create_mat(name, rgba, roughness=0.82, metallic=0.0, emission_rgba=None, emission_strength=0.0, alpha=1.0):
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
            # Compatible con Blender 3.6 ("Emission") y Blender 4.x ("Emission Color")
            if "Emission Color" in bsdf.inputs:
                bsdf.inputs["Emission Color"].default_value = emission_rgba
            elif "Emission" in bsdf.inputs:
                bsdf.inputs["Emission"].default_value = emission_rgba
            if "Emission Strength" in bsdf.inputs:
                bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def create_materials():
    return {
        "Tronco":       get_or_create_mat("C03_Tronco",       (0.490, 0.298, 0.153, 1.0), 0.80, 0.00),
        "MaderaOscura": get_or_create_mat("C03_MaderaOscura", (0.271, 0.157, 0.082, 1.0), 0.82, 0.00),
        "TablonClaro":  get_or_create_mat("C03_TablonClaro",  (0.660, 0.440, 0.250, 1.0), 0.78, 0.00),
        "Deck":         get_or_create_mat("C03_Deck",         (0.600, 0.388, 0.216, 1.0), 0.80, 0.00),
        "Piedra":       get_or_create_mat("C03_Piedra",       (0.410, 0.435, 0.470, 1.0), 0.92, 0.04),
        "PiedraOscura": get_or_create_mat("C03_PiedraOscura", (0.294, 0.318, 0.349, 1.0), 0.92, 0.04),
        "Laja":         get_or_create_mat("C03_Laja",         (0.525, 0.549, 0.580, 1.0), 0.90, 0.02),
        "PizarraTecho": get_or_create_mat("C03_PizarraTecho", (0.157, 0.188, 0.231, 1.0), 0.78, 0.08),
        "VidrioCalido": get_or_create_mat("C03_VidrioCalido", (0.114, 0.176, 0.239, 1.0), 0.16, 0.62, (1.0, 0.722, 0.302, 1.0), 1.05),
        "FarolLuz":     get_or_create_mat("C03_FarolLuz",     (1.000, 0.894, 0.639, 1.0), 0.20, 0.00, (1.0, 0.682, 0.220, 1.0), 3.4),
        "Hierro":       get_or_create_mat("C03_Hierro",       (0.110, 0.133, 0.165, 1.0), 0.45, 0.68),
        "Bronce":       get_or_create_mat("C03_Bronce",       (0.604, 0.439, 0.220, 1.0), 0.42, 0.65),
        "Pradera":      get_or_create_mat("C03_Pradera",      (0.208, 0.361, 0.180, 1.0), 0.93, 0.00),
        "Pino":         get_or_create_mat("C03_Pino",         (0.130, 0.330, 0.190, 1.0), 0.88, 0.00),
        "RocaMusgo":    get_or_create_mat("C03_RocaMusgo",    (0.361, 0.412, 0.353, 1.0), 0.94, 0.00),
        "Agua":         get_or_create_mat("C03_Agua",         (0.118, 0.420, 0.478, 1.0), 0.14, 0.32, None, 0.0, 0.86),
        "Brasas":       get_or_create_mat("C03_Brasas",       (1.000, 0.482, 0.102, 1.0), 0.30, 0.00, (1.0, 0.302, 0.0, 1.0), 4.0),
        "Conector":     get_or_create_mat("C03_Conector",     (0.961, 0.620, 0.043, 1.0), 0.50, 0.00),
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


def add_pyramid(col, name, cx, cy, z_bot, radius, height, sides, mat, rot_z=math.pi / 4.0):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=sides, radius1=radius, radius2=0.0, depth=height)
    return link_mesh(col, name, bm, mat, (cx, cy, z_bot + height * 0.5), (0.0, 0.0, rot_z))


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


def add_steep_roof(col, prefix, cx, cy, z_base, width_x, depth_y, ridge_h, oh_eave, oh_gable, ridge_along_y, roof_mat, gable_mat, mats, with_truss=False):
    """Techo alpino a dos aguas en Z-up. ridge_along_y=True: hastial mira a -Y y +Y."""
    span = width_x if ridge_along_y else depth_y
    len_r = depth_y if ridge_along_y else width_x
    rot_z = 0.0 if ridge_along_y else math.pi * 0.5

    half_s = span * 0.5
    half_l = len_r * 0.5

    # 1. Prisma triangular del hastial
    bm = bmesh.new()
    v0 = bm.verts.new((-half_s, -half_l, 0.0))
    v1 = bm.verts.new(( half_s, -half_l, 0.0))
    v2 = bm.verts.new(( 0.0,    -half_l, ridge_h))
    v3 = bm.verts.new((-half_s,  half_l, 0.0))
    v4 = bm.verts.new(( half_s,  half_l, 0.0))
    v5 = bm.verts.new(( 0.0,     half_l, ridge_h))
    bm.faces.new((v0, v1, v2))
    bm.faces.new((v3, v5, v4))
    bm.faces.new((v0, v2, v5, v3))
    bm.faces.new((v1, v4, v5, v2))
    bm.faces.new((v0, v3, v4, v1))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    link_mesh(col, f"{prefix}_Hastial", bm, gable_mat, (cx, cy, z_base), (0.0, 0.0, rot_z))

    # 2. Dos faldones empinados con alero profundo
    pitch = math.atan2(ridge_h, half_s)
    total_run = half_s + oh_eave
    slope_len = total_run / math.cos(pitch)
    mid_x = total_run * 0.5
    mid_z = ridge_h - (total_run * 0.5) * math.tan(pitch) + 0.10
    total_y = len_r + oh_gable * 2.0
    slab_t = 0.24

    for tag, sgn in (("Der", 1.0), ("Izq", -1.0)):
        bm_s = bmesh.new()
        bmesh.ops.create_cube(bm_s, size=1.0, matrix=Matrix.Diagonal((slope_len, total_y, slab_t, 1.0)))
        mat_l = Matrix.Translation((sgn * mid_x, 0.0, mid_z)) @ Matrix.Rotation(sgn * pitch, 4, 'Y')
        bmesh.ops.transform(bm_s, matrix=mat_l, verts=bm_s.verts)
        link_mesh(col, f"{prefix}_Faldon_{tag}", bm_s, roof_mat, (cx, cy, z_base), (0.0, 0.0, rot_z))

    # 3. Cumbrera de madera oscura
    bm_c = bmesh.new()
    bmesh.ops.create_cube(bm_c, size=1.0, matrix=Matrix.Diagonal((0.28, total_y + 0.35, 0.30, 1.0)))
    bmesh.ops.transform(bm_c, matrix=Matrix.Translation((0.0, 0.0, ridge_h + 0.08)), verts=bm_c.verts)
    link_mesh(col, f"{prefix}_Cumbrera", bm_c, mats["MaderaOscura"], (cx, cy, z_base), (0.0, 0.0, rot_z))

    # 4. Cercha decorativa en X frontal
    if with_truss and ridge_along_y:
        ty = cy - (half_l + oh_gable * 0.58)
        tz = z_base + ridge_h * 0.38
        tw = half_s * 0.62
        add_beam(col, f"{prefix}_CerchaH", (cx - tw, ty, tz), (cx + tw, ty, tz), 0.16, mats["MaderaOscura"])
        add_beam(col, f"{prefix}_CerchaV", (cx, ty, tz), (cx, ty, z_base + ridge_h - 0.1), 0.16, mats["MaderaOscura"])
        add_beam(col, f"{prefix}_CerchaD1", (cx - tw * 0.5, ty, tz), (cx + tw * 0.45, ty, z_base + ridge_h * 0.68), 0.11, mats["Tronco"])
        add_beam(col, f"{prefix}_CerchaD2", (cx + tw * 0.5, ty, tz), (cx - tw * 0.45, ty, z_base + ridge_h * 0.68), 0.11, mats["Tronco"])


def add_window(col, name, cx, cy, cz, w, h, facing, mats):
    rot_map = {"front": 0.0, "back": math.pi, "east": math.pi * 0.5, "west": -math.pi * 0.5}
    rz = rot_map[facing]
    add_box(col, f"{name}_Marco", cx, cy, cz - h * 0.5 - 0.09, w + 0.18, 0.15, h + 0.18, mats["MaderaOscura"], (0.0, 0.0, rz))
    add_box(col, f"{name}_Vidrio", cx, cy, cz - h * 0.5, w, 0.18, h, mats["VidrioCalido"], (0.0, 0.0, rz))


def add_tri_window(col, name, cx, cy, z_base, base_w, tri_h, mats):
    bm = bmesh.new()
    v0 = bm.verts.new((-base_w * 0.5, -0.06, 0.0))
    v1 = bm.verts.new(( base_w * 0.5, -0.06, 0.0))
    v2 = bm.verts.new(( 0.0,          -0.06, tri_h))
    v3 = bm.verts.new((-base_w * 0.5,  0.06, 0.0))
    v4 = bm.verts.new(( base_w * 0.5,  0.06, 0.0))
    v5 = bm.verts.new(( 0.0,           0.06, tri_h))
    bm.faces.new((v0, v1, v2))
    bm.faces.new((v3, v5, v4))
    bm.faces.new((v0, v2, v5, v3))
    bm.faces.new((v1, v4, v5, v2))
    bm.faces.new((v0, v3, v4, v1))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    link_mesh(col, name, bm, mats["VidrioCalido"], (cx, cy, z_base))


def add_pine(col, name, cx, cy, scale, mats):
    add_cylinder(col, f"{name}_Tronco", cx, cy, 0.0, 0.20 * scale, 0.12 * scale, 1.45 * scale, 6, mats["MaderaOscura"])
    add_pyramid(col, f"{name}_Copa1", cx, cy, 1.0 * scale, 1.35 * scale, 1.95 * scale, 7, mats["Pino"], 0.0)
    add_pyramid(col, f"{name}_Copa2", cx, cy, 2.25 * scale, 1.05 * scale, 1.75 * scale, 7, mats["Pino"], 0.3)
    add_pyramid(col, f"{name}_Copa3", cx, cy, 3.40 * scale, 0.70 * scale, 1.45 * scale, 7, mats["Pino"], 0.6)


def add_chimney(col, name, cx, cy, w, d, top_z, mats):
    add_box(col, f"{name}_Cuerpo", cx, cy, 0.0, w, d, top_z, mats["Piedra"])
    add_box(col, f"{name}_Remate", cx, cy, top_z, w + 0.24, d + 0.24, 0.18, mats["PiedraOscura"])
    add_box(col, f"{name}_Sombrero", cx, cy, top_z + 0.52, w + 0.28, d + 0.28, 0.12, mats["Hierro"])


def add_dormer(col, name, cx, cy, z_base, w, d, h, facing, mats):
    add_box(col, f"{name}_Cuerpo", cx, cy, z_base, w, d, h, mats["TablonClaro"])
    along_y = facing in ("front", "back")
    add_steep_roof(col, f"{name}_Techo", cx, cy, z_base + h, w, d + 0.3, 0.85, 0.28, 0.28, along_y, mats["PizarraTecho"], mats["TablonClaro"], mats, False)
    wy = cy - d * 0.52 if facing == "front" else (cy + d * 0.52 if facing == "back" else cy)
    wx = cx + w * 0.52 if facing == "east" else (cx - w * 0.52 if facing == "west" else cx)
    add_window(col, f"{name}_Win", wx, wy, z_base + h * 0.52, w * 0.62, h * 0.65, facing, mats)


def add_firepit(col, name, cx, cy, z_base, radius, mats):
    add_cylinder(col, f"{name}_Anillo", cx, cy, z_base, radius, radius * 0.95, 0.40, 10, mats["Piedra"])
    add_pyramid(col, f"{name}_Brasas", cx, cy, z_base + 0.22, radius * 0.55, 0.65, 5, mats["Brasas"], 0.0)


def add_plot_and_connector(col, lvl, pw, pd, mats):
    hw, hd = pw * 0.5, pd * 0.5
    add_box(col, f"N{lvl}_Base", 0.0, 0.0, -0.14, pw + 0.5, pd + 0.5, 0.12, mats["PiedraOscura"])
    add_box(col, f"N{lvl}_Pradera", 0.0, 0.0, -0.02, pw, pd, 0.04, mats["Pradera"])

    gate_h = 1.8 if lvl >= 4 else 1.4
    conn_h = 2.1 if lvl == 5 else 1.5
    conn_y = -0.6

    if lvl >= 2:
        wall_h = 1.05 if lvl <= 3 else (0.95 if lvl == 4 else 1.25)
        wall_m = mats["Tronco"] if lvl <= 3 else mats["Piedra"]
        add_box_bounds(col, f"N{lvl}_Cerco_FI", -hw, -gate_h, -hd - 0.16, -hd + 0.16, 0.0, wall_h, wall_m)
        add_box_bounds(col, f"N{lvl}_Cerco_FD", gate_h, hw, -hd - 0.16, -hd + 0.16, 0.0, wall_h, wall_m)
        add_box_bounds(col, f"N{lvl}_Cerco_T", -hw, hw, hd - 0.16, hd + 0.16, 0.0, wall_h, wall_m)
        add_box_bounds(col, f"N{lvl}_Cerco_I", -hw - 0.16, -hw + 0.16, -hd, hd, 0.0, wall_h, wall_m)
        if lvl >= 3:
            add_box_bounds(col, f"N{lvl}_Cerco_DA", hw - 0.16, hw + 0.16, -hd, conn_y - conn_h, 0.0, wall_h, wall_m)
            add_box_bounds(col, f"N{lvl}_Cerco_DB", hw - 0.16, hw + 0.16, conn_y + conn_h, hd, 0.0, wall_h, wall_m)
        else:
            add_box_bounds(col, f"N{lvl}_Cerco_D", hw - 0.16, hw + 0.16, -hd, hd, 0.0, wall_h, wall_m)

    # Conector lateral empedrado hacia +X (Niveles 3, 4 y 5)
    if lvl >= 3:
        start_x = 7.2 if lvl == 3 else (8.6 if lvl == 4 else 10.2)
        end_x = hw + 2.6
        pw_c = 3.2 if lvl == 5 else 2.4
        add_box_bounds(col, f"N{lvl}_Conector_Sendero", start_x, end_x, conn_y - pw_c * 0.5, conn_y + pw_c * 0.5, 0.02, 0.10, mats["Laja"])
        add_box_bounds(col, f"N{lvl}_Conector_AcopleX", end_x - 0.25, end_x, conn_y - pw_c * 0.5, conn_y + pw_c * 0.5, 0.10, 0.13, mats["Conector"])

        if lvl == 3:
            add_box(col, "N3_Conector_Poste", hw + 0.4, conn_y - 1.5, 0.02, 0.18, 0.18, 1.85, mats["MaderaOscura"])
            add_box(col, "N3_Conector_Farol", hw + 0.4, conn_y - 1.5, 1.88, 0.24, 0.24, 0.28, mats["FarolLuz"])
        elif lvl == 4:
            px = hw + 0.2
            add_box(col, "N4_Portico_Poste1", px, conn_y - 1.55, 0.02, 0.32, 0.32, 3.1, mats["MaderaOscura"])
            add_box(col, "N4_Portico_Poste2", px, conn_y + 1.55, 0.02, 0.32, 0.32, 3.1, mats["MaderaOscura"])
            add_box(col, "N4_Portico_Viga", px, conn_y, 3.05, 0.38, 3.9, 0.32, mats["MaderaOscura"])
            add_box(col, "N4_Portico_Farol", px, conn_y, 2.55, 0.24, 0.24, 0.30, mats["FarolLuz"])
        elif lvl == 5:
            px = hw + 0.2
            add_box(col, "N5_GranPortico_Base1", px, conn_y - 2.05, 0.02, 0.65, 0.65, 1.05, mats["Piedra"])
            add_box(col, "N5_GranPortico_Base2", px, conn_y + 2.05, 0.02, 0.65, 0.65, 1.05, mats["Piedra"])
            add_box(col, "N5_GranPortico_Poste1", px, conn_y - 2.05, 1.05, 0.34, 0.34, 2.65, mats["MaderaOscura"])
            add_box(col, "N5_GranPortico_Poste2", px, conn_y + 2.05, 1.05, 0.34, 0.34, 2.65, mats["MaderaOscura"])
            add_box(col, "N5_GranPortico_Viga", px, conn_y, 3.55, 0.44, 4.9, 0.34, mats["MaderaOscura"])
            add_steep_roof(col, "N5_GranPortico_Techo", px, conn_y, 3.85, 1.7, 4.6, 1.25, 0.35, 0.35, False, mats["PizarraTecho"], mats["TablonClaro"], mats, False)
            add_box(col, "N5_GranPortico_Farol", px, conn_y, 2.95, 0.26, 0.26, 0.32, mats["FarolLuz"])


def build_level_1(col, mats):
    add_plot_and_connector(col, 1, 16.0, 15.0, mats)
    add_box(col, "N1_BasePiedra", 0.0, 0.0, 0.0, 8.2, 7.2, 0.45, mats["Piedra"])
    add_steep_roof(col, "N1_AFrame", 0.0, 0.0, 0.45, 8.0, 7.0, 5.35, 0.45, 0.65, True, mats["PizarraTecho"], mats["TablonClaro"], mats, False)

    add_tri_window(col, "N1_WinTriFrente", 0.0, -3.52, 2.85, 3.55, 2.35, mats)
    add_box(col, "N1_Puerta", 0.0, -3.52, 0.45, 1.25, 0.22, 2.15, mats["Tronco"])
    add_window(col, "N1_WinIzq", -1.75, -3.52, 1.55, 1.05, 1.05, "front", mats)
    add_window(col, "N1_WinDer", 1.75, -3.52, 1.55, 1.05, 1.05, "front", mats)

    # Porche + 2 postes + farol + lenero
    add_box_bounds(col, "N1_Porche", -2.5, 2.5, -5.1, -3.5, 0.0, 0.42, mats["Deck"])
    add_cylinder(col, "N1_PosteI", -2.15, -4.85, 0.42, 0.13, 0.11, 2.35, 7, mats["MaderaOscura"])
    add_cylinder(col, "N1_PosteD", 2.15, -4.85, 0.42, 0.13, 0.11, 2.35, 7, mats["MaderaOscura"])
    add_box_bounds(col, "N1_PorcheTecho", -2.4, 2.4, -5.15, -3.5, 2.68, 2.88, mats["PizarraTecho"])
    add_box(col, "N1_Farol", 0.0, -4.75, 2.10, 0.22, 0.22, 0.30, mats["FarolLuz"])
    add_box(col, "N1_Lenero", -5.05, 0.2, 0.0, 1.5, 2.2, 1.5, mats["Tronco"])
    add_pine(col, "N1_Pino1", -5.6, -4.4, 1.1, mats)
    add_pine(col, "N1_Pino2", 5.5, 3.8, 1.25, mats)


def build_level_2(col, mats):
    add_plot_and_connector(col, 2, 20.0, 18.0, mats)
    add_box(col, "N2_PiedraPB", 0.0, 0.0, 0.0, 10.6, 8.2, 1.15, mats["Piedra"])
    add_box(col, "N2_TroncosPB", 0.0, 0.0, 1.15, 10.4, 8.0, 2.15, mats["Tronco"])
    add_box(col, "N2_CuerpoPA", 0.0, 0.35, 3.50, 10.2, 7.3, 1.35, mats["TablonClaro"])
    add_steep_roof(col, "N2_Techo", 0.0, 0.0, 4.85, 10.8, 8.4, 2.95, 0.95, 0.90, True, mats["PizarraTecho"], mats["TablonClaro"], mats, True)

    add_box_bounds(col, "N2_Porche", -4.8, 4.8, -5.8, -4.0, 0.0, 0.55, mats["Deck"])
    add_box_bounds(col, "N2_Balcon", -4.95, 4.95, -5.85, -3.3, 3.25, 3.52, mats["Deck"])
    add_box(col, "N2_Puerta", 0.0, -4.02, 0.55, 1.45, 0.22, 2.35, mats["Tronco"])
    add_window(col, "N2_WinPBI", -3.15, -4.02, 2.0, 1.6, 1.3, "front", mats)
    add_window(col, "N2_WinPBD", 3.15, -4.02, 2.0, 1.6, 1.3, "front", mats)
    add_window(col, "N2_WinPA", 0.0, -3.32, 4.65, 2.4, 1.9, "front", mats)
    add_tri_window(col, "N2_WinTri", 0.0, -4.22, 5.85, 2.4, 1.45, mats)
    add_chimney(col, "N2_Chimenea", -5.65, 1.2, 1.35, 1.55, 8.2, mats)
    add_pine(col, "N2_Pino1", -7.8, -5.8, 1.15, mats)
    add_pine(col, "N2_Pino2", 7.6, -5.5, 1.25, mats)
    add_pine(col, "N2_Pino3", 7.4, 5.8, 1.30, mats)


def build_level_3(col, mats):
    add_plot_and_connector(col, 3, 24.0, 20.0, mats)
    add_box_bounds(col, "N3_BasePrinc", -5.95, 3.35, -3.95, 4.75, 0.0, 1.25, mats["Piedra"])
    add_box_bounds(col, "N3_PBPrinc", -5.8, 3.2, -3.8, 4.6, 1.25, 3.70, mats["Tronco"])
    add_box_bounds(col, "N3_PAPrinc", -5.6, 3.0, -3.5, 4.4, 3.92, 5.35, mats["TablonClaro"])
    add_steep_roof(col, "N3_TechoPrinc", -1.3, 0.4, 5.35, 9.2, 8.6, 3.25, 0.95, 0.95, True, mats["PizarraTecho"], mats["TablonClaro"], mats, True)
    add_dormer(col, "N3_BuhardillaE", 1.85, -0.6, 5.65, 2.6, 2.2, 1.65, "east", mats)
    add_dormer(col, "N3_BuhardillaW", -4.55, -0.6, 5.65, 2.6, 2.2, 1.65, "west", mats)

    # Ala lateral derecha con techo a un agua
    add_box_bounds(col, "N3_AlaDerBase", 3.2, 7.45, -3.05, 3.85, 0.0, 1.25, mats["Piedra"])
    add_box_bounds(col, "N3_AlaDerMuro", 3.2, 7.35, -2.95, 3.75, 1.25, 3.75, mats["TablonClaro"])
    add_box(col, "N3_AlaDerTecho", 5.45, 0.4, 4.15, 5.1, 7.8, 0.24, mats["PizarraTecho"], (0.0, 0.28, 0.0))

    # Deck elevado frontal e izquierdo + chimenea
    add_box_bounds(col, "N3_DeckFrente", -7.8, 3.6, -6.2, -3.8, 0.72, 0.94, mats["Deck"])
    add_box_bounds(col, "N3_DeckIzq", -7.8, -5.8, -3.8, 4.2, 0.72, 0.94, mats["Deck"])
    add_box_bounds(col, "N3_PorcheTecho", -7.75, 3.65, -6.25, -3.8, 3.68, 3.92, mats["PizarraTecho"])
    add_chimney(col, "N3_Chimenea", -6.1, 2.2, 1.45, 1.6, 9.2, mats)
    add_window(col, "N3_WinAla", 5.3, -2.98, 2.35, 2.1, 1.45, "front", mats)
    add_pine(col, "N3_Pino1", -9.8, -7.6, 1.25, mats)
    add_pine(col, "N3_Pino2", 9.6, -7.2, 1.15, mats)
    add_pine(col, "N3_Pino3", 9.4, 7.0, 1.35, mats)


def build_level_4(col, mats):
    add_plot_and_connector(col, 4, 28.0, 24.0, mats)
    # Planta en L con techos empinados cruzados
    add_box_bounds(col, "N4_BloqueA_Base", -4.65, 8.75, -2.65, 5.65, 0.0, 1.35, mats["Piedra"])
    add_box_bounds(col, "N4_BloqueA_PB", -4.5, 8.6, -2.5, 5.5, 1.35, 3.85, mats["Tronco"])
    add_box_bounds(col, "N4_BloqueA_PA", -4.3, 8.4, -2.3, 5.3, 4.08, 5.65, mats["TablonClaro"])
    add_steep_roof(col, "N4_TechoA", 2.05, 1.5, 5.65, 13.1, 8.0, 3.35, 0.95, 0.95, False, mats["PizarraTecho"], mats["TablonClaro"], mats, False)

    add_box_bounds(col, "N4_AlaL_Base", 1.05, 8.75, -6.55, 2.5, 0.0, 1.35, mats["Piedra"])
    add_box_bounds(col, "N4_AlaL_PB", 1.2, 8.6, -6.4, 2.5, 1.35, 3.85, mats["Tronco"])
    add_box_bounds(col, "N4_AlaL_PA", 1.4, 8.4, -6.2, 2.5, 4.08, 5.65, mats["TablonClaro"])
    add_steep_roof(col, "N4_TechoL", 4.9, -1.95, 5.65, 7.4, 8.9, 3.15, 0.85, 0.95, True, mats["PizarraTecho"], mats["TablonClaro"], mats, True)
    add_dormer(col, "N4_BuhardillaF", -1.2, -1.3, 5.95, 2.1, 2.4, 1.65, "front", mats)

    # Torre Mirador alpina de 3 niveles (esquina frontal-izquierda)
    tx, ty = -5.8, -2.4
    add_box(col, "N4_Torre_N1", tx, ty, 0.0, 3.6, 3.6, 3.4, mats["Piedra"])
    add_box(col, "N4_Torre_N2", tx, ty, 3.4, 3.3, 3.3, 2.8, mats["Tronco"])
    add_box(col, "N4_Torre_N3", tx, ty, 6.45, 3.1, 3.1, 1.65, mats["TablonClaro"])
    add_window(col, "N4_Torre_WinF", tx, ty - 1.56, 7.25, 2.0, 1.1, "front", mats)
    add_pyramid(col, "N4_Torre_Aguja", tx, ty, 8.10, 2.85, 2.55, 4, mats["PizarraTecho"])

    # Pergola de troncos + fogon de piedra + chimenea
    add_box_bounds(col, "N4_PergolaPatio", -11.4, -7.2, -9.2, -4.2, 0.02, 0.22, mats["Laja"])
    for idx, (px, py) in enumerate(((-11.1, -4.5), (-7.5, -4.5), (-11.1, -8.9), (-7.5, -8.9))):
        add_cylinder(col, f"N4_PergPoste_{idx}", px, py, 0.22, 0.16, 0.14, 2.95, 7, mats["MaderaOscura"])
    for i in range(7):
        add_box(col, f"N4_PergViga_{i}", -9.3, -4.7 - i * 0.65, 3.25, 4.3, 0.14, 0.14, mats["Tronco"])
    add_firepit(col, "N4_Fogon", -5.4, -8.2, 0.02, 1.05, mats)
    add_chimney(col, "N4_Chimenea", -1.5, 5.85, 1.5, 1.5, 9.6, mats)
    add_pine(col, "N4_Pino1", -11.8, 8.5, 1.45, mats)
    add_pine(col, "N4_Pino2", 11.4, -9.0, 1.35, mats)


def build_level_5(col, mats):
    add_plot_and_connector(col, 5, 34.0, 28.0, mats)
    # Zocalo monumental + cuerpo central imperial con cerchas en A
    add_box_bounds(col, "N5_Zocalo", -10.5, 10.5, -5.2, 7.2, 0.0, 1.55, mats["Piedra"])
    add_box_bounds(col, "N5_CuerpoCentral", -5.2, 5.2, -5.0, 7.0, 1.55, 6.2, mats["Tronco"])
    add_steep_roof(col, "N5_TechoCentral", 0.0, 1.0, 6.2, 10.6, 12.2, 4.1, 1.15, 1.25, True, mats["PizarraTecho"], mats["TablonClaro"], mats, True)
    add_window(col, "N5_FachadaDoble", 0.0, -5.04, 3.9, 6.6, 4.2, "front", mats)
    add_tri_window(col, "N5_FachadaTri", 0.0, -5.04, 6.35, 6.4, 3.65, mats)
    add_beam(col, "N5_CerchaA_I", (-4.8, -6.1, 0.8), (0.0, -6.1, 10.2), 0.30, mats["MaderaOscura"])
    add_beam(col, "N5_CerchaA_D", (4.8, -6.1, 0.8), (0.0, -6.1, 10.2), 0.30, mats["MaderaOscura"])
    add_beam(col, "N5_CerchaA_H", (-3.6, -6.1, 4.2), (3.6, -6.1, 4.2), 0.26, mats["MaderaOscura"])

    # Alas laterales simetricas
    add_box_bounds(col, "N5_AlaIzq", -10.4, -5.0, -3.6, 6.2, 1.55, 5.8, mats["TablonClaro"])
    add_steep_roof(col, "N5_TechoIzq", -7.7, 1.3, 5.8, 5.6, 10.0, 2.85, 0.85, 0.85, False, mats["PizarraTecho"], mats["TablonClaro"], mats, False)
    add_box_bounds(col, "N5_AlaDer", 5.0, 10.4, -3.6, 6.2, 1.55, 5.8, mats["TablonClaro"])
    add_steep_roof(col, "N5_TechoDer", 7.7, 1.3, 5.8, 5.6, 10.0, 2.85, 0.85, 0.85, False, mats["PizarraTecho"], mats["TablonClaro"], mats, False)
    add_dormer(col, "N5_BuhardillaI", -7.7, -2.4, 6.2, 2.1, 2.2, 1.55, "front", mats)
    add_dormer(col, "N5_BuhardillaD", 7.7, -2.4, 6.2, 2.1, 2.2, 1.55, "front", mats)
    add_dormer(col, "N5_BuhardillaT", 0.0, 5.8, 6.6, 2.6, 2.5, 1.75, "back", mats)

    # Torre mirador principal elevada con linterna y aguja
    tx, ty = -5.6, 4.8
    add_box(col, "N5_Torre_Base", tx, ty, 0.0, 4.0, 4.0, 5.8, mats["Piedra"])
    add_box(col, "N5_Torre_Troncos", tx, ty, 5.8, 3.7, 3.7, 2.6, mats["Tronco"])
    add_box(col, "N5_Torre_Mirador", tx, ty, 8.68, 3.4, 3.4, 1.55, mats["TablonClaro"])
    add_window(col, "N5_Torre_Win", tx, ty - 1.72, 9.45, 2.2, 1.05, "front", mats)
    add_pyramid(col, "N5_Torre_Aguja", tx, ty, 10.22, 3.2, 2.45, 4, mats["PizarraTecho"])
    add_box(col, "N5_Torre_Linterna", tx, ty, 12.55, 0.38, 0.38, 0.42, mats["FarolLuz"])

    # 2 Chimeneas monumentales
    add_chimney(col, "N5_ChimeneaI", -10.9, 1.3, 1.65, 1.8, 10.4, mats)
    add_chimney(col, "N5_ChimeneaD", 10.9, 1.3, 1.65, 1.8, 10.4, mats)

    # Estanque + puente arqueado + glorieta + fogata circular
    add_box_bounds(col, "N5_Estanque", -12.6, -4.4, -11.0, -7.0, 0.02, 0.14, mats["Agua"])
    for i in range(9):
        t = i / 8.0
        py = -6.7 - t * 4.6
        pz = 0.16 + math.sin(t * math.pi) * 0.55
        add_box(col, f"N5_Puente_{i}", -8.5, py, pz, 1.75, 0.48, 0.10, mats["Deck"])

    add_box_bounds(col, "N5_GlorietaDeck", -14.0, -10.8, -5.2, -1.4, 0.02, 0.22, mats["Deck"])
    add_steep_roof(col, "N5_GlorietaTecho", -12.4, -3.3, 2.85, 3.2, 3.8, 1.25, 0.35, 0.35, True, mats["PizarraTecho"], mats["TablonClaro"], mats, False)
    add_firepit(col, "N5_Fogata", 7.6, -9.2, 0.08, 1.15, mats)

    for idx, (px, py, sc) in enumerate((
        (-14.6, -11.4, 1.45), (-14.2, 10.8, 1.55), (14.5, 10.6, 1.45), (14.2, -11.2, 1.40), (0.5, 11.4, 1.40)
    )):
        add_pine(col, f"N5_Pino_{idx}", px, py, sc, mats)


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
        sub = bpy.data.collections.new(f"Casa03_Nivel{lvl}")
        root.children.link(sub)
        fn(sub, mats)
        if lvl != ACTIVE_LEVEL:
            sub.hide_viewport = True
            sub.hide_render = True

    print(f"Casa Estilo 03 (Cabana Alpina - 5 Niveles) generada. Nivel visible: {ACTIVE_LEVEL}.")


if __name__ == "__main__":
    main()
