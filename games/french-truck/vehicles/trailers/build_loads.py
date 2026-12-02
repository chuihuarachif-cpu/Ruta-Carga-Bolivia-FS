"""Builds the ten trailer body kits and their loads as optimised GLB files.

Run:  <blender-python> games/french-truck/vehicles/trailers/build_loads.py [id ...]
Output: trailer_<id>.glb next to this script, one per catalog trailer.  Each GLB has the top-level nodes
  "Carroceria"      body, chassis detail, always visible,
  "Carga" / "Carga_<cargo_id>"   the load (hidden while unloaded, one variant is kept at runtime).
Game coordinates: x lateral, h up, z towards the rear, kingpin at the origin (see kit_geometry.py).
Dimensions (front, rear, axles, wheel radius) come from catalog/trailers.json so hitch, axles and the
procedural wheels stay valid.  Wheels, axles and landing gear stay procedural in Godot.

PART LIST (every real part is its own piece of geometry; materials are shared so Godot batches them)
  all    I-beam rails, crossmembers, fifth-wheel skid plate + kingpin, arch mudguards, mudflaps, side
         under-ride guard, toolbox, air tank, rear impact bar with mounts, amber side reflectors.
  dry    ribbed 13.6 m box (profile extruded), crowned roof, top/bottom rails, rear frame, two swing doors
         with lock rods, cams, hinges, seals, front clearance lights.
  reefer smooth insulated box, door seals, front refrigeration unit with louvred grille, belly fuel tank.
  deck   timber deck planks on bearers, side rails with stake pockets, stakes, lattice headboard; loads:
         logs with bark/cut ends and straps | steel coils on timber cradles + rebar bundles | pallets of
         bagged cement with straps.
  tanker polished stainless elliptical shell with dished heads, stiffening bands, walkway with handrails,
         manholes with bolts, rear ladder, valve cabinet with outlet and handwheel, hose tubes, hazard panel.
  carrier low neck frame, two decks of drive-on lanes with lips, columns, trusses, rams; load: six
         low-poly cars (sedan, hatch, pickup, SUV) with vertex colours.
  silo   dry-bulk shell with three hoppers, manifold piping, hatches, vent, walkway, ladder.
  lowboy swan-neck beams, well deck, rear deck, folded ramps; loads: tracked excavator | farm tractor, chains.
  tipper U-shaped tipping body with arch ribs, rim, front headboard, tailgate with locks, telescopic ram,
         hinge; load: heightfield mound (material "Sand", recoloured in game).
  port   skeletal container chassis with twist-lock pads; load: 40 ft high-cube container with real
         corrugation, corner castings, door bars (no markings).
  stock  two-deck slatted aluminium sides with ventilation gaps, uprights, ribbed roof, vented front, slatted
         doors; loads: low-poly zebu cattle | sheep on both decks, visible through the slats.
Budget asserted below: <= 9000 triangles and <= 6 materials per (body + one load).
"""
import json
import math
import random
import sys
from pathlib import Path

import bpy

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from kit_geometry import Kit, ell, rrect, offset_line, offset_poly, hexcolor, srgb_to_linear  # noqa: E402

CATALOG = HERE.parent.parent / "catalog" / "trailers.json"
TRI_BUDGET = 9000

MATS = {  # name: (srgb hex, metallic, roughness)
    "Paint": ("d0d3cd", 0.15, 0.38),
    "Steel": ("353b45", 0.55, 0.50),
    "Alu": ("cdd5d8", 0.85, 0.30),
    "Stainless": ("e4e9ea", 1.0, 0.16),
    "Rubber": ("1c1d1e", 0.0, 0.92),
    "Amber": ("ffae4b", 0.0, 0.30),
    "Glass": ("0b1621", 0.6, 0.06),
    "Wood": ("a8774b", 0.0, 0.86),
    "Bark": ("74503a", 0.0, 0.95),
    "Sand": ("b69b60", 0.0, 0.93),
    "Bag": ("9fa19b", 0.0, 0.9),
    "Machine": ("df8a1d", 0.1, 0.5),
    "MachineGreen": ("3d7a3b", 0.1, 0.5),
    "CarPaint": ("ffffff", 0.3, 0.35),
    "Animal": ("ffffff", 0.0, 0.95),
}


def make_materials(paint_hex):
    mats = {}
    for name, (hx, metal, rough) in MATS.items():
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        bsdf = m.node_tree.nodes["Principled BSDF"]
        if name == "Paint":
            hx = paint_hex
        bsdf.inputs["Base Color"].default_value = srgb_to_linear(hexcolor(hx)) + (1.0,)
        bsdf.inputs["Metallic"].default_value = metal
        bsdf.inputs["Roughness"].default_value = rough
        mats[name] = m
    return mats


# ----------------------------------------------------------------------------------------------------
# shared parts
# ----------------------------------------------------------------------------------------------------
def sw(pts):
    return [(b, a) for a, b in pts]


I_BEAM = [(-.065, 0), (.065, 0), (.065, .028), (.0175, .028), (.0175, .312), (.065, .312), (.065, .34),
          (-.065, .34), (-.065, .312), (-.0175, .312), (-.0175, .028), (-.065, .028)]


def ibeam(k, x, h0, z0, z1, mat="Steel", scale=1.0):
    k.prism([(x + u, h0 + v * scale) for u, v in I_BEAM], "z", z0, z1, mat)


def arch_fender(k, side, zs, r, mat="Steel", x0=0.80, x1=1.30):
    rad = r + 0.10
    pts = []
    first, last = zs[0], zs[-1]
    for i in range(6):
        a = math.radians(165 - i * (75 / 5))
        pts.append((first + rad * math.cos(a), r + rad * math.sin(a)))
    for i in range(6):
        a = math.radians(90 - i * (80 / 5))
        pts.append((last + rad * math.cos(a), r + rad * math.sin(a)))
    inner = offset_line(pts, 0.03)  # left of the +z travel direction is up
    inner = [(p[0], p[1]) for p in inner]
    poly = pts + list(reversed(inner))
    xa, xb = (x0, x1) if side > 0 else (-x1, -x0)
    k.prism(sw(poly), "x", xa, xb, mat)


def common_chassis(k, S, rails=True, plate=True, fenders=True, toolbox=True, crossmembers=7, rail_h=0.86,
                   z_from=None, bumper=True, guard=True, flaps=True):
    start, end, axles, r = S["front"], S["rear"], S["axles"], S["radius"]
    z_from = start + 0.10 if z_from is None else z_from
    for sd in (-1, 1):
        if rails:
            ibeam(k, sd * 0.54, rail_h, z_from, end - 0.06)
    if rails:
        for i in range(crossmembers):
            z = start + 0.5 + (end - start - 0.9) * i / max(crossmembers - 1, 1)
            k.box((0, rail_h + 0.17, z), (1.10, 0.12, 0.10), "Steel")
    if plate:
        k.prism(sw([(-.65, -.5), (-.65, .5), (-.32, .74), (.65, .74), (.65, -.74), (-.32, -.74)]), "h", 1.115, 1.20, "Steel")
        k.cyl((0, 1.115, 0), (0, 1.02, 0), 0.047, 8, "Steel")
        k.cyl((0, 1.20, 0.0), (0, 1.215, 0), 0.20, 14, "Alu")
    if fenders:
        for sd in (-1, 1):
            arch_fender(k, sd, axles, r)
    if flaps:
        for sd in (-1, 1):
            zf = axles[-1] + r + 0.12
            k.box((sd * 1.02, 0.56, zf), (0.50, 0.50, 0.018), "Rubber")
            k.box((sd * 1.02, 0.84, zf - 0.02), (0.54, 0.05, 0.04), "Steel")
    if guard:
        zg0, zg1 = 2.5, axles[0] - 1.15
        for sd in (-1, 1):
            for h in (0.50, 0.74):
                k.cyl((sd * 1.16, h, zg0), (sd * 1.16, h, zg1), 0.028, 8, "Alu")
            for z in (zg0, (zg0 + zg1) / 2, zg1):
                k.cyl((sd * 1.16, 0.45, z), (sd * 1.16, 0.80, z), 0.022, 6, "Steel")
                k.box((sd * 1.0, 0.74, z), (0.34, 0.04, 0.05), "Steel")
    if toolbox:
        k.box((-0.92, 0.80, 4.50), (0.43, 0.37, 0.86), "Steel")
        k.box((-1.145, 0.80, 4.50), (0.02, 0.30, 0.78), "Alu")
        k.box((-1.16, 0.80, 4.15), (0.02, 0.05, 0.06), "Steel")
        k.cyl((0.92, 0.82, 3.35), (0.92, 0.82, 4.95), 0.17, 12, "Steel")   # air reservoir
        for z in (3.5, 4.8):
            k.box((0.92, 0.66, z), (0.36, 0.04, 0.05), "Alu")
    if bumper:
        k.box((0, 0.62, end + 0.015), (2.51, 0.22, 0.15), "Steel")
        k.box((0, 0.62, end + 0.093), (2.43, 0.05, 0.02), "Alu")
        # Reflective panels and end caps give the rear impact bar a readable edge.
        for x in (-0.93, -0.47, 0.0, 0.47, 0.93):
            k.box((x, 0.62, end + 0.106), (0.25, 0.11, 0.012), "Amber")
        for sd in (-1, 1):
            k.box((sd * 0.82, 0.88, end - 0.02), (0.11, 0.50, 0.13), "Steel")
            k.box((sd * 1.24, 0.62, end + 0.015), (0.06, 0.26, 0.17), "Steel")
    for sd in (-1, 1):
        for z in (0.6, 4.2, end - 1.1):
            k.box((sd * 1.27, 1.17, z), (0.03, 0.06, 0.16), "Amber")


def ladder(k, x, z, h0, h1, mat="Alu"):
    for dx in (-0.19, 0.19):
        k.cyl((x + dx, h0, z), (x + dx, h1, z), 0.022, 6, mat)
    n = int((h1 - h0) / 0.30)
    for i in range(n + 1):
        h = h0 + 0.15 + i * (h1 - h0 - 0.2) / max(n, 1)
        k.cyl((x - 0.19, h, z), (x + 0.19, h, z), 0.017, 5, mat)
    for h in (h0 + 0.25, h1 - 0.25):
        k.box((x - 0.19, h, z + 0.07), (0.05, 0.05, 0.14), "Steel")
        k.box((x + 0.19, h, z + 0.07), (0.05, 0.05, 0.14), "Steel")


def walkway(k, xc, top, z0, z1, width=0.46, rails=True, mat="Alu"):
    k.box((xc, top + 0.03, (z0 + z1) / 2), (width, 0.10, z1 - z0), mat)
    if rails:
        n = max(int((z1 - z0) / 1.8), 2)
        for sd in (-1, 1):
            x = xc + sd * (width / 2 + 0.02)
            for i in range(n + 1):
                z = z0 + 0.1 + (z1 - z0 - 0.2) * i / n
                k.cyl((x, top - 0.02, z), (x, top + 0.62, z), 0.016, 6, mat)
            for h in (0.38, 0.62):
                k.cyl((x, top + h, z0 + 0.1), (x, top + h, z1 - 0.1), 0.014, 6, mat)


def manhole(k, x, h, z, r=0.25, mat="Alu"):
    k.cyl((x, h - 0.03, z), (x, h + 0.09, z), r, 16, mat)
    k.cyl((x, h + 0.09, z), (x, h + 0.14, z), r * 0.86, 16, "Steel")
    for i in range(8):
        a = math.tau * i / 8
        k.box((x + (r * 0.93) * math.cos(a), h + 0.10, z + (r * 0.93) * math.sin(a)), (0.035, 0.045, 0.035), "Steel")
    k.box((x, h + 0.17, z), (r * 0.5, 0.035, 0.05), "Alu")


# ----------------------------------------------------------------------------------------------------
# box bodies
# ----------------------------------------------------------------------------------------------------
def ribbed_plan(z0, z1, xh, ribs, depth=0.02, ribw=0.07):
    """Plan outline (u=z, v=x) of a box with vertical ribs proud of the skin on both sides."""
    right = []
    for rz in ribs:
        right += [(rz - ribw / 2 - 0.012, xh), (rz - ribw / 2, xh + depth), (rz + ribw / 2, xh + depth),
                  (rz + ribw / 2 + 0.012, xh)]
    pts = [(z0, xh)] + right + [(z1, xh), (z1, -xh)] + [(z, -x) for z, x in reversed(right)] + [(z0, -xh)]
    return pts


def box_body(k, S, reefer):
    start, end = S["front"], S["rear"]
    L = end - start
    xh = 1.235
    n_ribs = 9 if reefer else 22
    # The corrugations must remain legible in the driving camera, not just close up.
    rib_depth = 0.035 if reefer else 0.065
    ribs = [start + L * (i + 0.5) / n_ribs for i in range(n_ribs)]
    k.prism(ribbed_plan(start, end - 0.05, xh, ribs, rib_depth, 0.10 if not reefer else 0.12),
            "h", 1.50, 3.90, "Paint", caps=(False, False))
    if not reefer:
        # Narrow aluminium edges catch light even when the broad side is in shade.
        for sd in (-1, 1):
            for z in ribs:
                k.box((sd * (xh + rib_depth + 0.004), 2.70, z), (0.008, 2.34, 0.025), "Alu")
    # panel seams, rub rails and a dark skirt band so the large side reads as built panels
    for sd in (-1, 1):
        xs = sd * (xh + rib_depth + 0.003)
        for z in ribs:
            for dz in (-0.07, 0.07):
                k.box((sd * (xh + 0.004), 2.70, z + dz), (0.012, 2.34, 0.014), "Steel")
        for h in (1.72, 2.70, 3.62):
            k.box((sd * (xh + 0.012), h, (start + end) / 2 - 0.02), (0.026, 0.045, L - 0.12), "Alu")
        k.box((sd * (xh + 0.006), 1.60, (start + end) / 2 - 0.02), (0.018, 0.16, L - 0.10), "Steel")
    # floor, bottom rails, roof, top rails
    k.box((0, 1.30, (start + end) / 2), (2.45, 0.10, L - 0.02), "Steel")
    for sd in (-1, 1):
        k.box((sd * 1.24, 1.43, (start + end) / 2), (0.05, 0.17, L), "Alu")
        k.box((sd * 1.255, 3.87, (start + end) / 2 - 0.02), (0.05, 0.10, L - 0.04), "Alu")
    k.prism([(-1.26, 3.88), (1.26, 3.88), (1.26, 3.97), (1.18, 4.02), (0.55, 4.035), (-0.55, 4.035),
             (-1.18, 4.02), (-1.26, 3.97)], "z", start - 0.01, end + 0.01, "Paint")
    # front wall header + clearance lights
    k.box((0, 1.50 + 1.2, start - 0.012), (2.45, 2.40, 0.025), "Alu")
    for x in (-0.8, -0.4, 0.0, 0.4, 0.8):
        k.box((x, 3.94, start - 0.03), (0.12, 0.05, 0.045), "Amber")
    # rear frame and doors
    rz = end - 0.02
    for sd in (-1, 1):
        k.box((sd * 1.2, 2.69, rz + 0.04), (0.10, 2.40, 0.09), "Alu")
    k.box((0, 3.89, rz + 0.04), (2.52, 0.12, 0.10), "Alu")
    k.box((0, 1.47, rz + 0.04), (2.46, 0.10, 0.10), "Alu")
    for sd in (-1, 1):
        k.box((sd * 0.60, 2.69, rz + 0.01), (1.12, 2.32, 0.07), "Paint")
        k.box((sd * 0.60, 2.69, rz + 0.05), (0.96, 2.06, 0.02), "Paint")
        for dx, dh, wx, wh in ((0, 1.14, 1.12, 0.03), (0, -1.14, 1.12, 0.03)):
            k.box((sd * 0.60 + dx, 2.69 + dh, rz + 0.05), (wx, wh, 0.02), "Rubber")   # door seals
        for x in (0.24, 0.98):
            xr = sd * x
            k.cyl((xr, 1.52, rz + 0.095), (xr, 3.86, rz + 0.095), 0.018, 8, "Steel")
            for h in (1.60, 2.69, 3.78):
                k.box((xr, h, rz + 0.085), (0.07, 0.05, 0.03), "Steel")
            if x < 0.5:
                k.box((xr, 2.30, rz + 0.12), (0.18, 0.035, 0.03), "Alu")             # cam handle
        for h in (1.75, 2.69, 3.63):
            k.box((sd * 1.16, h, rz + 0.075), (0.15, 0.08, 0.05), "Steel")     # hinges
            k.cyl((sd * 1.16, h - 0.055, rz + 0.105),
                  (sd * 1.16, h + 0.055, rz + 0.105), 0.022, 8, "Alu")
        k.box((sd * 0.12, 2.30, rz + 0.115), (0.04, 0.16, 0.03), "Alu")      # handle
    # tape strips on the rear lower skirt
    for i in range(10):
        k.box((-1.1 + i * 0.245, 1.56, rz + 0.07), (0.13, 0.07, 0.01), "Amber")
    if reefer:
        # front refrigeration unit
        k.prism(rrect(1.90, 1.0, 0.12, 3, 0, 3.52), "z", start - 0.30, start, "Paint")
        k.box((0, 3.52, start - 0.305), (1.50, 0.76, 0.012), "Steel")
        for i in range(8):
            k.box((0, 3.20 + i * 0.092, start - 0.318), (1.46, 0.035, 0.025), "Alu")
        for sd in (-1, 1):
            k.box((sd * 0.82, 3.52, start - 0.32), (0.06, 0.85, 0.03), "Alu")
        k.cyl((0.0, 3.52, start - 0.31), (0.0, 3.52, start - 0.34), 0.08, 10, "Steel")
        # belly fuel tank
        k.cyl((0.90, 0.76, 2.9), (0.90, 0.76, 4.1), 0.24, 14, "Alu")
        for z in (3.0, 4.0):
            k.box((0.90, 0.54, z), (0.40, 0.04, 0.05), "Steel")


# ----------------------------------------------------------------------------------------------------
# flatbed
# ----------------------------------------------------------------------------------------------------
def deck_body(k, S):
    start, end = S["front"], S["rear"]
    L = end - start
    c = (start + end) / 2
    for i in range(16):
        z = start + 0.3 + i * (L - 0.6) / 15
        k.box((0, 1.245, z), (2.40, 0.08, 0.10), "Steel")                 # bearers
    for i in range(12):
        k.box((-1.1 + i * 0.2, 1.325, c), (0.19, 0.07, L - 0.04), "Wood")
    for sd in (-1, 1):
        k.box((sd * 1.245, 1.38, c), (0.08, 0.20, L), "Paint")
        for i in range(9):
            z = start + 0.65 + i * (L - 1.3) / 8
            k.box((sd * 1.25, 1.42, z), (0.07, 0.17, 0.12), "Steel")      # stake pockets
            k.box((sd * 1.25, 1.95, z), (0.06, 0.95, 0.09), "Paint")      # stakes
    # lattice headboard
    z = start + 0.15
    for sd in (-1, 1):
        k.box((sd * 1.20, 2.14, z), (0.08, 1.60, 0.10), "Paint")
    for h in (1.42, 2.93):
        k.box((0, h, z), (2.48, 0.09, 0.10), "Paint")
    k.box((0, 2.18, z), (2.40, 0.06, 0.06), "Paint")
    for i in range(10):
        k.box((-1.04 + i * 0.231, 2.18, z - 0.005), (0.04, 1.45, 0.04), "Steel")


def log(k, x, h, z0, z1, r0, r1, seg=12):
    k.cyl((x, h, z0), (x, h, z1), r0, seg, "Bark", r1=r1, cap=False)
    k.lathe([(0, 0), (0, r0)], "z", (x, h, z0), seg, "Wood", smooth=False)
    k.lathe([(z1 - z0, r1), (z1 - z0, 0)], "z", (x, h, z0), seg, "Wood", smooth=False)


def deck_load(k, S, kind):
    start, end = S["front"], S["rear"]
    rnd = random.Random(7)
    top = 1.36
    if kind == "madera":
        layers = [[-0.81, -0.27, 0.27, 0.81], [-0.54, 0.0, 0.54], [-0.27, 0.27]]
        for li, row in enumerate(layers):
            for x in row:
                r = 0.26 + rnd.uniform(-0.02, 0.025)
                z0 = 0.2 + rnd.uniform(0, 0.5)
                z1 = 10.1 - rnd.uniform(0, 0.7)
                log(k, x, top + 0.28 + li * 0.46, z0, z1, r + 0.02, r)
        hull = [(-1.08, 1.50), (1.08, 1.50), (1.08, 1.95), (0.56, 2.86), (-0.56, 2.86), (-1.08, 1.95)]
        for z in (1.6, 4.9, 8.2):
            k.ring(offset_poly(hull, 0.05), offset_poly(hull, 0.02), "z", z - 0.04, z + 0.04, "Amber")
    elif kind == "acero":
        for row, z in enumerate((1.4, 2.95, 4.5)):
            for sd in (-1, 1):
                x = sd * 0.60
                k.prism([(x - 0.62, top), (x + 0.62, top), (x + 0.36, top + 0.20), (x - 0.36, top + 0.20)],
                        "z", z - 0.45, z + 0.45, "Wood")
                R = 0.57
                k.lathe([(-0.62, 0.20, 1), (-0.62, R, 1), (0.62, R, 1), (0.62, 0.20, 1), (-0.62, 0.20, 1)], "z",
                        (x, top + 0.20 + 0.45, z), 20, "Alu")
                k.lathe([(-0.025, R), (-0.025, R + 0.014, 1), (0.025, R + 0.014, 1), (0.025, R)], "z",
                        (x, top + 0.65, z), 20, "Steel")
        for z in (6.6, 9.0, 11.2):
            k.box((0, top + 0.07, z), (2.0, 0.12, 0.16), "Wood")
        for x, lvl in ((-0.58, 0), (0.0, 0), (0.58, 0), (-0.29, 1), (0.29, 1)):
            h = top + 0.14 + 0.27 + lvl * 0.50
            k.prism(ell(0.27, 0.27, 8, x, h, math.pi / 8), "z", 6.1, 11.7, "Steel")
            for z in (7.0, 9.0, 11.0):
                k.prism(ell(0.295, 0.295, 8, x, h, math.pi / 8), "z", z - 0.03, z + 0.03, "Amber", caps=(False, False))
    else:  # cemento
        for row in range(9):
            for sd in (-1, 1):
                x, z = sd * 0.56, 0.75 + row * 1.30
                h0 = top
                k.box((x, h0 + 0.015, z), (1.10, 0.03, 1.0), "Wood")
                for dz in (-0.42, 0.0, 0.42):
                    k.box((x, h0 + 0.08, z + dz), (1.10, 0.07, 0.10), "Wood")
                k.box((x, h0 + 0.135, z), (1.10, 0.03, 1.0), "Wood")
                k.prism(rrect(1.0, 1.10, 0.07, 2, z, x), "h", h0 + 0.15, h0 + 1.30, "Bag")
                for h in (0.45, 0.95):
                    k.prism(rrect(1.03, 1.13, 0.07, 2, z, x), "h", h0 + h - 0.015, h0 + h + 0.015, "Amber",
                            caps=(False, False))


# ----------------------------------------------------------------------------------------------------
# tanker and silo
# ----------------------------------------------------------------------------------------------------
def shell_profile(z0, z1, depth, n=6):
    prof = [(z0, 0.0)]
    for i in range(1, n + 1):
        s = i / n
        prof.append((z0 + depth * s, math.sqrt(max(1 - (1 - s) ** 2, 0.0))))
    prof.append(((z0 + z1) / 2, 1.0))
    for i in range(n - 1, -1, -1):
        s = i / n
        prof.append((z1 - depth * s, math.sqrt(max(1 - (1 - s) ** 2, 0.0))))
    return prof


def tanker_body(k, S):
    start, end = S["front"], S["rear"]
    rx, ry, ch = 1.20, 1.12, 2.40
    z0, z1 = start + 0.30, end - 0.30
    top = ch + ry
    k.lathe(shell_profile(z0, z1, 0.62), "z", (0, ch, 0), 36, "Stainless", sx=rx, sy=ry)
    for i in range(5):
        z = z0 + 1.55 + i * (z1 - z0 - 3.1) / 4
        k.lathe([(-0.035, 1.0), (-0.035, 1.012, 1), (0.035, 1.012, 1), (0.035, 1.0)], "z", (0, ch, z), 36, "Alu",
                sx=rx, sy=ry)
    # cradles to the rails
    for z in (z0 + 0.9, z0 + 3.9, (z0 + z1) / 2, z1 - 3.9, z1 - 0.9):
        k.box((0, 1.24, z), (1.5, 0.12, 0.14), "Steel")
    # walkway, handrails, manholes
    walkway(k, 0.32, top - 0.02, z0 + 1.1, z1 - 1.3, 0.44)
    for i in range(4):
        z = z0 + 1.7 + i * (z1 - z0 - 3.4) / 3
        manhole(k, -0.42, top - 0.04, z)
    k.cyl((-0.42, top, z0 + 1.0), (-0.42, top + 0.30, z0 + 1.0), 0.04, 8, "Alu")     # vapour recovery pipe
    # rear ladder, valve cabinet, outlet
    ladder(k, 0.85, end - 0.10, 1.40, top + 0.05)
    k.box((0, 1.62, z1 - 0.28), (1.10, 0.60, 0.30), "Alu")
    k.box((0, 1.62, z1 - 0.12), (1.06, 0.56, 0.02), "Steel")
    k.cyl((-0.30, 1.40, z1 - 0.28), (-0.30, 1.40, end - 0.02), 0.055, 10, "Steel")
    k.lathe([(0, 0.075), (0.025, 0.075, 1)], "z", (-0.30, 1.40, end - 0.045), 12, "Alu", smooth=False)
    k.cyl((-0.30, 1.40, end - 0.02), (-0.30, 1.40, end + 0.03), 0.082, 12, "Alu")
    k.cyl((0.10, 1.62, z1 - 0.13), (0.10, 1.62, z1 - 0.06), 0.11, 12, "Steel")      # handwheel hub disc
    k.ring(ell(0.115, 0.115, 12, 0.10, 1.62), ell(0.095, 0.095, 12, 0.10, 1.62), "z", z1 - 0.08, z1 - 0.04, "Steel")
    for sd in (-1, 1):
        k.cyl((sd * 1.13, 1.39, z0 + 2.0), (sd * 1.13, 1.39, z1 - 2.0), 0.075, 8, "Steel")
        for z in (z0 + 3.0, (z0 + z1) / 2, z1 - 3.0):
            k.box((sd * 1.05, 1.34, z), (0.18, 0.04, 0.06), "Steel")
    k.box((0, 2.58, z1 - 0.07), (0.50, 0.26, 0.02), "Amber")


def silo_body(k, S):
    start, end = S["front"], S["rear"]
    rx, ry, ch = 1.08, 1.04, 2.72
    z0, z1 = start + 0.35, end - 0.35
    top = ch + ry
    k.lathe(shell_profile(z0, z1, 0.60), "z", (0, ch, 0), 36, "Paint", sx=rx, sy=ry)
    for i in range(4):
        z = z0 + 1.6 + i * (z1 - z0 - 3.2) / 3
        k.lathe([(-0.03, 1.0), (-0.03, 1.011, 1), (0.03, 1.011, 1), (0.03, 1.0)], "z", (0, ch, z), 36, "Steel",
                sx=rx, sy=ry)
    for z in (2.35, 4.34, 6.31):
        k.lathe([(1.28, 0), (1.28, 0.17, 1), (2.25, 0.80), (2.55, 0.92, 1), (2.55, 0)], "h", (0, 0, z), 20, "Paint")
        k.cyl((0, 1.34, z), (0, 1.10, z), 0.16, 10, "Alu", r1=0.12)
    for z in (1.0, 3.35, 5.33, 7.4, 9.5):
        k.box((0, 1.40, z), (1.7, 0.40, 0.14), "Steel")
    # manifold pipe low on the left, air line on the right
    k.cyl((-0.58, 1.12, 2.0), (-0.58, 1.12, end - 1.2), 0.085, 10, "Alu")
    for z in (2.35, 4.34, 6.31):
        k.cyl((0, 1.14, z), (-0.58, 1.14, z), 0.065, 8, "Alu")
        k.box((-0.30, 1.14, z), (0.10, 0.22, 0.22), "Steel")
    k.cyl((0.95, 1.40, 2.0), (0.95, 1.40, end - 1.5), 0.045, 8, "Alu")
    k.cyl((-0.58, 1.12, end - 1.2), (-0.58, 1.12, end - 0.4), 0.10, 10, "Steel")
    k.box((-0.58, 1.12, end - 0.38), (0.26, 0.26, 0.04), "Steel")
    # top: walkway, hatches, vent
    walkway(k, 0.30, top - 0.02, z0 + 1.1, z1 - 1.4, 0.44)
    for z in (z0 + 1.9, (z0 + z1) / 2, z1 - 2.2):
        manhole(k, -0.40, top - 0.04, z, 0.22)
    k.cyl((-0.40, top - 0.04, z0 + 1.1), (-0.40, top + 0.45, z0 + 1.1), 0.045, 8, "Alu")
    ladder(k, 0.80, end - 0.10, 1.40, top + 0.05)
    k.cyl((-0.9, 1.5, z0 + 0.9), (-0.9, 2.3, z0 + 0.9), 0.04, 6, "Steel")
    k.box((0, 2.70, z1 - 0.05), (0.50, 0.26, 0.02), "Amber")


# ----------------------------------------------------------------------------------------------------
# low-poly helpers: cars, cattle, sheep, excavator, tractor
# ----------------------------------------------------------------------------------------------------
def body_sections(spec):
    """spec: list of (z, hw, hb, ht) -> CCW polygons (x,h)."""
    secs = []
    for z, hw, hb, ht in spec:
        secs.append((z, [(-hw * 0.78, hb), (hw * 0.78, hb), (hw, hb + 0.07), (hw, ht - 0.07), (hw * 0.86, ht),
                         (-hw * 0.86, ht), (-hw, ht - 0.07), (-hw, hb + 0.07)]))
    return secs


CAR_KINDS = {
    "sedan": dict(L=4.3, low=[(-2.15, .66, .36, .62), (-1.85, .79, .32, .80), (-1.0, .83, .30, .90),
                               (0.9, .83, .30, .92), (1.8, .80, .32, .94), (2.15, .66, .36, .80)],
                  cab=[(-0.55, .62, .90, 1.26), (0.0, .70, .90, 1.38), (0.85, .70, .90, 1.38), (1.5, .62, .92, 1.16)]),
    "hatch": dict(L=3.9, low=[(-1.95, .64, .36, .60), (-1.65, .77, .32, .78), (-0.9, .81, .30, .90),
                               (1.0, .81, .30, .92), (1.8, .77, .32, .96), (1.95, .66, .38, .90)],
                  cab=[(-0.60, .64, .90, 1.28), (-0.05, .70, .90, 1.42), (1.20, .70, .90, 1.44), (1.88, .62, .92, 1.26)]),
    "pickup": dict(L=5.0, low=[(-2.5, .70, .38, .66), (-2.15, .84, .34, .92), (-1.0, .88, .34, 1.02),
                                (0.2, .88, .34, 1.02), (0.2, .88, .34, 1.02), (2.5, .88, .34, 0.96)],
                   cab=[(-0.9, .76, 1.02, 1.55), (-0.2, .80, 1.02, 1.78), (0.35, .80, 1.02, 1.78), (0.7, .76, 1.02, 1.50)]),
    "suv": dict(L=4.6, low=[(-2.3, .70, .38, .68), (-2.0, .84, .34, .96), (-1.0, .88, .34, 1.06),
                             (1.2, .88, .34, 1.08), (2.2, .86, .36, 1.04), (2.3, .72, .40, .90)],
                cab=[(-0.9, .76, 1.06, 1.62), (-0.2, .80, 1.06, 1.86), (1.9, .80, 1.06, 1.88), (2.2, .72, 1.06, 1.60)]),
}


def car(k, kind, color, tyre=0.31, lift=0.0):
    d = CAR_KINDS[kind]
    k.color = color
    k.loft(body_sections(d["low"]), "CarPaint", smooth=True)
    cab = d["cab"]
    glass = [(z, [(-hw * 0.88, hb), (hw * 0.88, hb), (hw * 0.80, ht - 0.07), (hw * 0.62, ht), (-hw * 0.62, ht),
                  (-hw * 0.80, ht - 0.07)]) for z, hw, hb, ht in cab]
    k.color = (1, 1, 1)
    k.loft(glass, "Glass")
    k.color = color
    zc0, zc1 = cab[1][0], cab[2][0]
    k.box((0, cab[1][3] + 0.015, (zc0 + zc1) / 2), (cab[1][1] * 1.22, 0.045, zc1 - zc0 + 0.08), "CarPaint")
    k.color = (1, 1, 1)
    L = d["L"]
    wb = L * 0.34
    for sd in (-1, 1):
        for zc in (-wb - 0.1, wb + 0.2):
            k.cyl((sd * 0.64, tyre, zc), (sd * 0.84, tyre, zc), tyre, 8, "Rubber")
    k.box((0, 0.42, -L / 2 + 0.01), (1.30, 0.10, 0.05), "Steel")
    k.box((0, 0.42, L / 2 - 0.01), (1.30, 0.10, 0.05), "Steel")


def cow(k, x, h, z, face, color, patch, scale=1.0, zebu=True):
    """Standing animal facing along z (face = -1 looks to the front)."""
    k.push(k.at(x, h, z, scale=scale))
    k.push(k.at(0, 0, 0, ry=0 if face < 0 else 180))
    k.color = color
    k.lathe([(-0.80, 0), (-0.80, 0.22, 1), (-0.45, 0.36), (0.1, 0.40), (0.6, 0.38), (0.85, 0.26), (0.90, 0.0)], "z",
            (0, 0.92, 0), 8, "Animal", sx=0.80, sy=1.0)
    if zebu:
        k.lathe([(-0.2, 0), (0.0, 0.17), (0.2, 0.0)], "z", (0, 1.28, -0.38), 6, "Animal")
    k.color = patch
    k.box((0.16, 1.06, 0.20), (0.34, 0.26, 0.55), "Animal")
    k.color = color
    k.box((0, 1.00, -1.05), (0.28, 0.30, 0.42), "Animal", taper=(0.75, 0.8))     # head (towards -z)
    k.box((0, 0.98, -0.80), (0.25, 0.34, 0.32), "Animal")
    k.color = (0.15, 0.10, 0.08)
    k.box((0, 0.93, -1.28), (0.16, 0.14, 0.05), "Animal")
    k.box((0, 1.20, -0.98), (0.40, 0.045, 0.06), "Animal", )
    for sx in (-1, 1):
        k.box((sx * 0.12, 1.08, -0.92), (0.15, 0.045, 0.16), "Animal")
    k.color = color
    for sx in (-1, 1):
        for zz in (-0.50, 0.55):
            k.box((sx * 0.20, 0.42, zz), (0.12, 0.84, 0.13), "Animal", taper=(0.7, 1.0))
    k.cyl((0, 1.05, 0.90), (0, 0.45, 1.02), 0.025, 4, "Animal")
    k.pop()
    k.pop()
    k.color = (1, 1, 1)


def sheep(k, x, h, z, face, color):
    k.push(k.at(x, h, z))
    k.push(k.at(0, 0, 0, ry=0 if face < 0 else 180))
    k.color = color
    k.lathe([(-0.42, 0), (-0.42, 0.20, 1), (0.0, 0.28), (0.42, 0.20), (0.44, 0)], "z", (0, 0.58, 0), 7, "Animal", sx=0.95)
    k.color = (0.18, 0.15, 0.13)
    k.box((0, 0.62, -0.55), (0.14, 0.17, 0.22), "Animal", taper=(0.8, 0.8))
    k.color = (0.85, 0.82, 0.75)
    for sx in (-1, 1):
        for zz in (-0.25, 0.28):
            k.box((sx * 0.12, 0.17, zz), (0.07, 0.34, 0.08), "Animal")
    k.pop()
    k.pop()
    k.color = (1, 1, 1)


def stadium(length, height, n_lug, lug, r_end=None):
    """Track outline in (z, h): CCW stadium with serrated lugs."""
    r = height / 2
    straight = length - 2 * r
    per = 2 * straight + 2 * math.pi * r
    pts = []
    for i in range(n_lug * 2):
        s = per * i / (n_lug * 2)
        off = lug if i % 2 == 0 else 0.0
        if s < straight:
            z, h, nz, nh = -straight / 2 + s, 0.0, 0.0, -1.0
        elif s < straight + math.pi * r:
            a = (s - straight) / r
            z, h = straight / 2 + r * math.sin(a), r - r * math.cos(a)
            nz, nh = math.sin(a), -math.cos(a)
        elif s < 2 * straight + math.pi * r:
            z, h, nz, nh = straight / 2 - (s - straight - math.pi * r), height, 0.0, 1.0
        else:
            a = (s - 2 * straight - math.pi * r) / r
            z, h = -straight / 2 - r * math.sin(a), r + r * math.cos(a)
            nz, nh = -math.sin(a), math.cos(a)
        pts.append((z + nz * off, h + nh * off))
    return pts


def excavator(k):
    """Generic tracked excavator, origin at track bottom centre, boom to -z."""
    for sd in (-1, 1):
        x = sd * 0.78
        k.prism(sw(stadium(3.1, 0.58, 30, 0.04)), "x", x - 0.28, x + 0.28, "Rubber")
        for z in (-1.15, 1.15):
            k.cyl((x - 0.24, 0.29, z), (x + 0.24, 0.29, z), 0.19, 10, "Steel")
        for z in (-0.5, 0.0, 0.5):
            k.cyl((x - 0.25, 0.20, z), (x + 0.25, 0.20, z), 0.10, 8, "Steel")
        k.box((x - sd * 0.14, 0.52, 0), (0.07, 0.10, 2.3), "Steel")
    k.box((0, 0.42, 0), (1.5, 0.28, 2.3), "Steel")
    k.cyl((0, 0.58, 0), (0, 0.72, 0), 0.80, 16, "Steel")
    k.prism(rrect(2.7, 2.30, 0.30, 3, -0.15, 0.0), "h", 0.70, 1.40, "Machine")      # house (z, x)
    k.prism(rrect(1.7, 2.30, 0.55, 4, 1.25, 0.0), "h", 0.70, 1.52, "Steel")           # counterweight
    k.box((0.55, 1.45, 0.85), (0.9, 0.12, 1.2), "Machine")                                # engine hood
    k.cyl((0.85, 1.45, 1.35), (0.85, 1.95, 1.35), 0.05, 6, "Steel")                       # exhaust
    # cab
    k.box((-0.62, 1.90, -0.55), (0.96, 1.06, 1.15), "Glass")
    for sx in (-1, 1):
        for sz in (-1, 1):
            k.box((-0.62 + sx * 0.46, 1.90, -0.55 + sz * 0.55), (0.06, 1.08, 0.06), "Machine")
    k.box((-0.62, 2.46, -0.55), (1.06, 0.09, 1.30), "Machine")
    # boom, stick, bucket, rams (folded for transport)
    bx = 0.55
    boom = [(-0.55, 1.05), (-1.20, 1.60), (-1.95, 2.05), (-2.80, 2.20)]
    lower = offset_line(boom, -0.34)
    k.prism(sw(boom + list(reversed(lower))), "x", bx - 0.17, bx + 0.17, "Machine")
    stick = [(-2.75, 2.22), (-3.15, 1.35), (-3.40, 0.70)]
    k.prism(sw(stick + list(reversed(offset_line(stick, -0.26)))), "x", bx - 0.12, bx + 0.12, "Machine")
    bucket = [(-3.55, 1.0), (-3.30, 0.30), (-3.75, 0.05), (-3.95, 0.45), (-3.90, 0.95), (-3.75, 0.85)]
    k.prism(sw(bucket), "x", bx - 0.55, bx + 0.55, "Steel")
    for i in range(5):
        k.box((bx - 0.44 + i * 0.22, 0.04, -3.90), (0.07, 0.10, 0.12), "Steel")
    k.cyl((bx + 0.05, 0.95, -0.55), (bx + 0.05, 1.95, -1.55), 0.07, 8, "Steel")
    k.cyl((bx, 2.2, -1.9), (bx, 1.5, -3.1), 0.06, 8, "Steel")
    k.cyl((bx, 1.9, -3.0), (bx, 0.95, -3.45), 0.05, 8, "Steel")


def tractor(k):
    """Generic four-wheel-drive farm tractor, origin at ground, facing -z."""
    for z, r, w in ((-1.45, 0.62, 0.40), (1.10, 0.78, 0.52)):
        for sd in (-1, 1):
            x = sd * (0.88 if r < 0.7 else 0.98)
            k.cyl((x - 0.20 * sd * 0 - w / 2, r, z), (x + w / 2, r, z), r, 16, "Rubber")
            k.cyl((x - w / 2 - 0.03, r, z), (x + w / 2 + 0.03, r, z), r * 0.52, 10, "Steel")
    k.box((0, 0.75, -0.3), (0.95, 0.32, 3.4), "Steel")
    k.box((0, 1.12, -1.40), (0.98, 0.72, 1.65), "MachineGreen")
    k.box((0, 1.00, -2.30), (0.90, 0.34, 0.14), "Steel")
    k.box((0, 1.12, -2.25), (0.9, 0.65, 0.04), "Steel")
    k.box((0, 1.45, 0.82), (1.5, 0.12, 1.6), "MachineGreen")
    k.box((0, 1.0, 0.82), (1.48, 0.12, 1.5), "MachineGreen")
    k.box((0, 2.20, 0.85), (1.45, 1.55, 1.55), "Glass")
    for sx in (-1, 1):
        for sz in (-1, 1):
            k.box((sx * 0.72, 2.20, 0.85 + sz * 0.76), (0.07, 1.6, 0.07), "MachineGreen")
    k.box((0, 3.02, 0.85), (1.6, 0.10, 1.7), "MachineGreen")
    k.cyl((-0.35, 1.55, -1.55), (-0.35, 2.55, -1.55), 0.055, 6, "Steel")
    k.box((0, 0.90, 2.60), (2.4, 0.18, 0.30), "Steel")
    for sd in (-1, 1):
        k.box((sd * 1.0, 0.65, 2.75), (0.08, 0.7, 0.5), "Steel")


def chain(k, p0, p1):
    k.cyl(p0, p1, 0.016, 5, "Steel")
    k.box(p0, (0.07, 0.07, 0.07), "Steel")


# ----------------------------------------------------------------------------------------------------
# remaining bodies
# ----------------------------------------------------------------------------------------------------
def carrier_body(k, S):
    start, end = S["front"], S["rear"]
    L = end - start
    c = (start + end) / 2
    lane_top, up_top = 1.12, 2.64
    for sd in (-1, 1):
        for top in (lane_top, up_top):
            x = sd * 0.72
            k.box((x, top - 0.04, c), (0.80, 0.06, L - 0.6), "Steel")
            for e in (-1, 1):
                k.box((x + e * 0.395, top + 0.005, c), (0.035, 0.07, L - 0.6), "Steel")
            for i in range(20):
                k.box((x, top, start + 0.5 + i * (L - 1.2) / 19), (0.76, 0.03, 0.045), "Steel")
        for z in (start + 0.35, c, end - 0.35):
            k.box((sd * 0.36, 2.6, z), (0.14, 0.12, 0.14), "Steel")
    for z in (start + 0.4, start + 3.5, c, end - 3.5, end - 0.4):
        k.box((0, lane_top - 0.1, z), (2.3, 0.10, 0.12), "Steel")
        k.box((0, up_top - 0.1, z), (2.3, 0.10, 0.12), "Steel")
    cols = [start + 0.5 + i * (L - 1.0) / 4 for i in range(5)]
    for sd in (-1, 1):
        for z in cols:
            k.box((sd * 1.20, 1.88, z), (0.10, 1.64, 0.12), "Paint")
        for i in range(4):
            za, zb = cols[i], cols[i + 1]
            a, b = ((1.12, za), (2.60, zb)) if i % 2 == 0 else ((2.60, za), (1.12, zb))
            k.cyl((sd * 1.20, a[0], a[1]), (sd * 1.20, b[0], b[1]), 0.04, 6, "Paint")
        k.box((sd * 1.20, 2.62, c), (0.12, 0.16, L - 0.3), "Paint")
        k.box((sd * 1.20, 1.10, c), (0.12, 0.12, L - 0.3), "Paint")
        for z in (start + 3.0, end - 3.0):
            k.cyl((sd * 1.10, 1.1, z), (sd * 1.06, 2.5, z + 0.5), 0.05, 8, "Steel")
            k.cyl((sd * 1.10, 1.1, z), (sd * 1.08, 1.8, z + 0.25), 0.07, 8, "Steel")
    k.box((0, 3.0, start + 0.12), (2.46, 0.10, 0.10), "Paint")
    for sd in (-1, 1):
        k.box((sd * 1.20, 2.0, start + 0.12), (0.10, 2.0, 0.10), "Paint")
    k.box((0, 2.0, start + 0.12), (2.3, 0.08, 0.08), "Paint")
    k.box((0, 1.75, start + 0.12), (2.3, 0.08, 0.08), "Paint")


def lowboy_body(k, S):
    start, end = S["front"], S["rear"]
    top = [(start + 0.10, 1.34), (1.75, 1.34), (2.45, 0.70), (8.35, 0.70), (8.95, 1.0), (end - 0.05, 1.0)]
    low = offset_line(top, -0.26)
    for sd in (-1, 1):
        x = sd * 0.54
        k.prism(sw(top + list(reversed(low))), "x", x - 0.11, x + 0.11, "Paint")
    k.box((0, 1.04, start + 0.12), (1.2, 0.20, 0.14), "Steel")
    # decks
    segs = [(start + 0.1, 1.75, 1.34, 1.36), (2.25, 8.5, 0.70, 0.72), (8.5, end - 0.05, 1.0, 1.02)]
    for a, b, h0, h1 in segs:
        k.box((0, h1 - 0.04, (a + b) / 2), (2.51, 0.08, b - a), "Steel")
    # slope plates
    for pts in (((1.75, 1.36), (2.45, 0.72)), ((8.35, 0.72), (8.95, 1.02))):
        a, b = pts
        k.prism(sw([(a[0], a[1] - 0.06), (b[0], b[1] - 0.06), (b[0], b[1]), (a[0], a[1])]), "x", -1.25, 1.25, "Steel")
    for sd in (-1, 1):
        k.box((sd * 1.25, 0.78, 5.0), (0.08, 0.16, 6.0), "Paint")
        k.box((sd * 1.25, 1.07, 10.4), (0.08, 0.14, 3.6), "Paint")
        for z in (3.0, 5.0, 7.0, 9.6, 11.6):
            k.box((sd * 1.25, 0.84 if z < 8 else 1.12, z), (0.10, 0.05, 0.12), "Steel")      # chain dogs
        # folded ramps
        k.box((sd * 0.62, 1.78, end - 0.02), (1.00, 1.48, 0.07), "Paint")
        for i in range(5):
            k.box((sd * 0.62, 1.20 + i * 0.24, end + 0.025), (0.9, 0.05, 0.03), "Steel")
        k.box((sd * 0.62, 2.55, end - 0.02), (1.0, 0.08, 0.10), "Steel")


def tipper_body(k, S):
    start, end = S["front"], S["rear"]
    L = end - start
    c = (start + end) / 2
    rim, ry, rx = 3.05, 1.60, 1.235
    cy = rim

    def arc(r_x, r_y, n=14):
        return [(r_x * math.cos(math.radians(180 + 180 * i / n)) * -1 * -1,
                 cy + r_y * math.sin(math.radians(180 + 180 * i / n))) for i in range(n + 1)]

    outer = arc(rx, ry)
    inner = arc(rx - 0.04, ry - 0.04)
    k.prism(outer + list(reversed(inner)), "z", start + 0.1, end - 0.08, "Paint")
    for sd in (-1, 1):
        k.box((sd * 1.245, rim - 0.04, c), (0.12, 0.12, L - 0.2), "Steel")                  # rim tube
    for i in range(10):
        z = start + 0.5 + i * (L - 1.0) / 9
        o2 = arc(rx + 0.04, ry + 0.04, 10)
        o1 = arc(rx, ry, 10)
        k.prism(o2 + list(reversed(o1)), "z", z - 0.055, z + 0.055, "Steel")
    # front headboard and canopy
    hb = outer + [(rx, rim + 0.30), (-rx, rim + 0.30)]
    k.prism(hb, "z", start + 0.02, start + 0.14, "Paint")
    k.box((0, rim + 0.34, start + 0.1), (2.52, 0.06, 0.2), "Steel")
    for sd in (-1, 1):
        k.box((sd * 0.5, rim + 0.05, start + 0.17), (0.08, 0.9, 0.06), "Steel")
    # tailgate
    gate = outer + [(rx, rim + 0.10), (-rx, rim + 0.10)]
    k.prism(gate, "z", end - 0.17, end - 0.06, "Paint")
    k.box((0, rim + 0.12, end - 0.10), (2.5, 0.10, 0.14), "Steel")
    for x in (-0.9, -0.3, 0.3, 0.9):
        k.box((x, 2.30, end - 0.02), (0.07, 1.45, 0.05), "Steel")
    for sd in (-1, 1):
        k.box((sd * 1.2, 1.55, end - 0.0), (0.12, 0.2, 0.10), "Steel")
        k.cyl((sd * 1.15, 1.7, end + 0.02), (sd * 1.15, 2.8, end + 0.02), 0.025, 6, "Steel")
    # hinge, telescopic ram
    k.cyl((-1.1, 1.30, end - 0.35), (1.1, 1.30, end - 0.35), 0.07, 10, "Steel")
    for z, r, a, b in ((start + 0.95, 0.12, 1.22, 1.7), (start + 0.95, 0.09, 1.7, 2.2), (start + 0.95, 0.06, 2.2, 2.7)):
        k.cyl((0, a, z), (0, b, z), r, 10, "Steel")
    k.box((0, 1.28, start + 0.95), (0.4, 0.12, 0.3), "Steel")


def tipper_load(k, S):
    start, end = S["front"], S["rear"]
    rnd = random.Random(11)
    nx, nz = 16, 46
    z0, z1 = start + 0.5, end - 0.5
    verts = []
    for j in range(nz + 1):
        zz = z0 + (z1 - z0) * j / nz
        zt = math.sin(math.pi * j / nz) ** 0.6
        row = []
        for i in range(nx + 1):
            xx = -1.10 + 2.20 * i / nx
            xt = 1 - (xx / 1.10) ** 4
            hh = 2.30 + (0.62 * (0.35 + 0.65 * math.sin(math.pi * j / nz)) * xt + 0.04 * rnd.uniform(-1, 1) * min(xt, zt))
            if i in (0, nx) or j in (0, nz):
                hh = 2.28
            row.append((xx, hh, zz))
        verts.append(row)
    vs = [[k.verts([p])[0] for p in row] for row in verts]
    for j in range(nz):
        for i in range(nx):
            k.face("Sand", [vs[j][i], vs[j + 1][i], vs[j + 1][i + 1], vs[j][i + 1]], True)


def port_chassis(k, S):
    start, end = S["front"], S["rear"]
    for z in (start + 0.28, S["axles"][0] - 1.5, end - 0.25):
        for sd in (-1, 1):
            k.box((sd * 1.07, 1.155, z), (0.26, 0.10, 0.30), "Steel")
            k.box((sd * 1.07, 1.225, z), (0.14, 0.05, 0.14), "Amber")
    for sd in (-1, 1):
        for z in (start + 0.28, end - 0.25):
            k.box((sd * 1.07, 1.155, z), (0.26, 0.10, 0.30), "Steel")
    for i in range(5):
        z = start + 1.8 + i * (end - start - 3.2) / 4
        k.box((0, 1.0, z), (2.2, 0.08, 0.10), "Steel")


def container(k, S):
    end = S["rear"]
    z1 = end - 0.16
    z0 = z1 - 12.19
    base, hgt = 1.22, 2.80
    xh = 1.186
    # corrugated plan outline: right side front->rear, rear face, left side rear->front, front face
    pitch, dep = 0.30, 0.036
    n = int(round((z1 - z0) / pitch))
    pts = []
    for i in range(n):
        za = z0 + (z1 - z0) * i / n
        zb = z0 + (z1 - z0) * (i + 1) / n
        w = zb - za
        pts += [(za + w * 0.0, xh), (za + w * 0.2, xh + dep), (za + w * 0.5, xh + dep), (za + w * 0.7, xh)]
    pts += [(z1, xh), (z1, -xh)]
    for i in reversed(range(n)):
        za = z0 + (z1 - z0) * i / n
        zb = z0 + (z1 - z0) * (i + 1) / n
        w = zb - za
        pts += [(za + w * 0.7, -xh), (za + w * 0.5, -(xh + dep)), (za + w * 0.2, -(xh + dep)), (za, -xh)]
    nf = 8
    for i in range(nf):
        x0, x1 = -xh + 2 * xh * i / nf, -xh + 2 * xh * (i + 1) / nf
        w = x1 - x0
        pts += [(z0, x0 + w * 0.0), (z0 - dep, x0 + w * 0.25), (z0 - dep, x0 + w * 0.5), (z0, x0 + w * 0.75)]
    k.prism(pts, "h", base + 0.16, base + hgt - 0.16, "Paint", caps=(False, False))
    # roof with longitudinal corrugation, floor, rails
    roof = [(-1.22, base + hgt - 0.17)]
    for i in range(8):
        x0 = -1.22 + 2.44 * i / 8
        roof += [(x0 + 0.02, base + hgt - 0.17), (x0 + 0.07, base + hgt - 0.12), (x0 + 0.23, base + hgt - 0.12),
                 (x0 + 0.28, base + hgt - 0.17)]
    roof += [(1.22, base + hgt - 0.20), (-1.22, base + hgt - 0.20)]
    k.prism(roof, "z", z0, z1, "Paint")
    k.box((0, base + 0.06, (z0 + z1) / 2), (2.44, 0.12, 12.19), "Steel")
    for sd in (-1, 1):
        k.box((sd * 1.20, base + 0.13, (z0 + z1) / 2), (0.08, 0.16, 12.19), "Paint")
        k.box((sd * 1.20, base + hgt - 0.12, (z0 + z1) / 2), (0.08, 0.14, 12.19), "Paint")
        for z in (z0 + 0.09, z1 - 0.09):
            k.box((sd * 1.185, base + 0.08, z), (0.20, 0.16, 0.18), "Steel")
            k.box((sd * 1.185, base + hgt - 0.08, z), (0.20, 0.16, 0.18), "Steel")
    for z in (z0 + 0.04, z1 - 0.04):
        k.box((0, base + hgt - 0.09, z), (2.44, 0.18, 0.08), "Paint")
    # doors on the rear face
    for sd in (-1, 1):
        k.box((sd * 0.59, base + hgt / 2, z1 + 0.012), (1.14, hgt - 0.34, 0.03), "Paint")
        for i in range(4):
            k.box((sd * (0.12 + i * 0.30), base + hgt / 2, z1 + 0.04), (0.06, hgt - 0.40, 0.03), "Paint")
        for x in (0.22, 0.98):
            k.cyl((sd * x, base + 0.17, z1 + 0.085), (sd * x, base + hgt - 0.17, z1 + 0.085), 0.021, 8, "Steel")
            for h in (base + 0.45, base + hgt / 2, base + hgt - 0.45):
                k.box((sd * x, h, z1 + 0.075), (0.09, 0.07, 0.04), "Steel")
        k.box((sd * 0.12, base + hgt / 2 + 0.2, z1 + 0.11), (0.05, 0.22, 0.03), "Steel")
        for h in (base + 0.5, base + hgt / 2, base + hgt - 0.5):
            k.box((sd * 1.16, h, z1 + 0.03), (0.10, 0.12, 0.06), "Steel")
    # bottom cross members visible under the floor
    for z in (z0 + 1.0, z0 + 4.0, z0 + 8.0, z1 - 1.0):
        k.box((0, base - 0.05, z), (2.2, 0.10, 0.10), "Steel")


def stock_body(k, S):
    start, end = S["front"], S["rear"]
    L = end - start
    c = (start + end) / 2
    for y in (1.34, 2.66):
        k.box((0, y - 0.01, c), (2.53, 0.09, L - 0.06), "Alu")
        k.box((0, y - 0.07, c), (2.0, 0.05, L - 0.4), "Steel")
    k.prism([(-1.265, 3.95), (1.265, 3.95), (1.265, 4.03), (1.1, 4.10), (-1.1, 4.10), (-1.265, 4.03)], "z", start, end,
            "Paint")
    for i in range(13):
        k.box((0, 4.115, start + 0.4 + i * (L - 0.8) / 12), (2.1, 0.03, 0.07), "Alu")
    for sd in (-1, 1):
        x = sd * 1.245
        for y0 in (1.43, 2.75):
            for i in range(4):
                k.box((x, y0 + 0.07 + i * 0.32, c), (0.05, 0.11, L - 0.1), "Alu")
        for i in range(8):
            z = start + 0.15 + i * (L - 0.3) / 7
            k.box((x, 2.66, z), (0.09, 2.62, 0.10), "Paint")
        k.box((sd * 1.25, 1.40, c), (0.06, 0.12, L), "Alu")
        k.box((sd * 1.25, 3.95, c), (0.06, 0.10, L), "Alu")
    # vented front: a wall with horizontal slots
    for y0 in (1.43, 2.75):
        for i in range(4):
            k.box((0, y0 + 0.07 + i * 0.32, start + 0.06), (2.42, 0.11, 0.08), "Alu")
    k.box((0, 2.66, start + 0.04), (2.46, 0.06, 0.08), "Paint")
    # slatted rear doors
    for sd in (-1, 1):
        for y0 in (1.43, 2.75):
            for i in range(4):
                k.box((sd * 0.62, y0 + 0.07 + i * 0.32, end + 0.02), (1.16, 0.11, 0.05), "Alu")
        for x in (0.05, 0.62, 1.18):
            k.box((sd * x, 2.66, end + 0.05), (0.07, 2.58, 0.07), "Paint")
        for h in (1.8, 3.4):
            k.box((sd * 1.2, h, end + 0.08), (0.14, 0.08, 0.05), "Steel")
        k.cyl((sd * 0.08, 1.45, end + 0.11), (sd * 0.08, 3.9, end + 0.11), 0.02, 8, "Steel")
    # drinking line + internal gate posts
    for z in (3.2, 6.8, 9.8):
        for y0 in (1.34, 2.66):
            k.box((0, y0 + 0.55, z), (2.3, 0.04, 0.04), "Steel")


def stock_load(k, S, kind):
    rnd = random.Random(5)
    palette = [(0.20, 0.16, 0.13), (0.50, 0.31, 0.18), (0.88, 0.85, 0.78), (0.62, 0.43, 0.27), (0.36, 0.27, 0.20)]
    for y0 in (1.39, 2.71):
        if kind == "vacas":
            for row, x in enumerate((-0.58, 0.58)):
                for i in range(4):
                    z = 1.0 + i * 2.95 + (row * 0.9) + rnd.uniform(-0.1, 0.1)
                    col = palette[rnd.randrange(len(palette))]
                    cow(k, x, y0, z, -1 if (i + row) % 2 == 0 else 1, col, palette[(rnd.randrange(3)) % 3], 0.92)
        else:
            for row, x in enumerate((-0.62, 0.0, 0.62)):
                for i in range(6):
                    z = 0.8 + i * 1.9 + row * 0.4 + rnd.uniform(-0.1, 0.1)
                    col = (0.88, 0.85, 0.78) if rnd.random() > 0.25 else (0.35, 0.30, 0.26)
                    sheep(k, x, y0, z, -1 if (i + row) % 2 == 0 else 1, col)


# ----------------------------------------------------------------------------------------------------
# assembly
# ----------------------------------------------------------------------------------------------------
def build_one(S):
    tid = S["id"]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats = make_materials(S["color"])
    coll = bpy.context.scene.collection
    body = Kit("Carroceria", mats)
    loads = {}
    low = tid in ("lowboy",)
    if tid == "carrier":
        body.remap = {"Alu": "Steel"}
        common_chassis(body, S, rail_h=0.86)
        carrier_body(body, S)
    elif tid == "lowboy":
        body.remap = {"Alu": "Steel"}
        common_chassis(body, S, rails=False, plate=True, fenders=False, crossmembers=0, guard=False, toolbox=False)
        body.box((-0.92, 0.55, 3.5), (0.43, 0.37, 0.86), "Steel")
        lowboy_body(body, S)
    else:
        if tid in ("deck", "carrier"):
            body.remap = {"Alu": "Steel"}
        common_chassis(body, S, plate=True)
        if tid == "dry":
            box_body(body, S, False)
        elif tid == "reefer":
            box_body(body, S, True)
        elif tid == "deck":
            deck_body(body, S)
        elif tid == "tanker":
            tanker_body(body, S)
        elif tid == "silo":
            silo_body(body, S)
        elif tid == "tipper":
            tipper_body(body, S)
        elif tid == "port":
            port_chassis(body, S)
        elif tid == "stock":
            stock_body(body, S)
    # loads
    if tid == "deck":
        for kind in ("madera", "acero", "cemento"):
            kk = Kit("Carga_" + kind, mats)
            deck_load(kk, S, kind)
            loads[kk.name] = kk
    elif tid == "carrier":
        kk = Kit("Carga", mats, colors=True)
        z0 = S["front"] + 0.35
        spots = [("sedan", (0.85, 0.20, 0.15)), ("suv", (0.90, 0.90, 0.88)), ("hatch", (0.18, 0.32, 0.62)),
                 ("pickup", (0.80, 0.78, 0.72)), ("sedan", (0.12, 0.13, 0.15)), ("hatch", (0.88, 0.62, 0.12))]
        for i, (kind, col) in enumerate(spots):
            lvl, slot = divmod(i, 3)
            L = CAR_KINDS[kind]["L"]
            zc = S["front"] + 0.9 + L / 2 + slot * 4.32 - (0.0 if slot < 2 else 0.2)
            kk.push(kk.at(0, (1.12 if lvl == 0 else 2.64) + 0.03, zc, scale=(1, 0.93 if lvl == 0 else 1, 1)))
            car(kk, kind, col)
            kk.pop()
        loads["Carga"] = kk
    elif tid == "lowboy":
        for kind in ("excavadora", "maquinaria"):
            kk = Kit("Carga_" + kind, mats)
            kk.push(kk.at(0, 0.72, 6.1, scale=1.1 if kind == "excavadora" else 1.0))
            (excavator if kind == "excavadora" else tractor)(kk)
            kk.pop()
            for sd in (-1, 1):
                chain(kk, (sd * 0.95, 1.2, 4.6), (sd * 1.25, 0.84, 3.3))
                chain(kk, (sd * 0.95, 1.2, 7.6), (sd * 1.25, 0.84, 8.2))
            loads[kk.name] = kk
    elif tid == "tipper":
        kk = Kit("Carga", mats)
        tipper_load(kk, S)
        loads["Carga"] = kk
    elif tid == "port":
        kk = Kit("Carga", mats)
        container(kk, S)
        loads["Carga"] = kk
    elif tid == "stock":
        for kind in ("vacas", "ovejas"):
            kk = Kit("Carga_" + kind, mats, colors=True)
            stock_load(kk, S, kind)
            loads[kk.name] = kk
    # budgets
    report = {}
    for name, kit in loads.items() or {"-": None}.items():
        used = set(body.slots) | (set(kit.slots) if kit else set())
        tris = body.tris() + (kit.tris() if kit else 0)
        report[name] = (tris, len(used))
        assert tris <= TRI_BUDGET, f"{tid}/{name}: {tris} triangles over budget"
        assert len(used) <= 6, f"{tid}/{name}: {len(used)} materials ({sorted(used)})"
    objs = [body.to_object(coll)] + [k_.to_object(coll) for k_ in loads.values()]
    for o in objs:
        for p in o.data.polygons:
            pass
    out = HERE / f"trailer_{tid}.glb"
    bpy.ops.export_scene.gltf(filepath=str(out), export_format="GLB", export_vertex_color="ACTIVE",
                              export_apply=True, export_cameras=False, export_lights=False)
    print(f"{tid}: body={body.tris()} tris; variants={report}; -> {out.name} ({out.stat().st_size // 1024} KB)")
    return report


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("-") and a != "--"]
    catalog = json.loads(CATALOG.read_text())
    for S in catalog:
        if args and S["id"] not in args:
            continue
        build_one(S)


if __name__ == "__main__":
    main()
