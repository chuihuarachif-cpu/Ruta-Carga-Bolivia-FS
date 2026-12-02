"""Original American tractor bodies for Ruta de Carga Bolivia (Blender, +Y nose, +Z up, metres).

Run headless from the repo root:
    $S/blenv/bin/python games/french-truck/vehicles/american/build_models.py
or  blender -b --python games/french-truck/vehicles/american/build_models.py

PART LIST (every item is real geometry; each truck has its own proportions)
  chassis : two frame rails + cross members, fifth-wheel disc with throat, diamond deck plate, coiled
            air / electric lines behind the cab, rear cross member, mud flaps on hangers, tail lamps
            (brake / turn / reverse groups), quarter fenders over the tandem, blank plate area
  cab     : rounded plan-loft shell (raked, bowed or flat front), roof cap / fairing, step roof,
            A-pillars, door outline with recessed seams, drop glass + vent window, handle,
            windshield panes + centre post, sun visor, amber roof marker row, back wall + back
            glass (day cab), sleeper box, sleeper window and storage panel
  front   : hood loft, front fenders with wheel arch and lip, grille shell + inserts, head / turn
            lamps, bumper, tow hooks, blank plate area (no badge or emblem of any kind)
  sides   : cylindrical fuel tanks with straps and caps, battery box, step boxes, side fairings,
            air cleaners / DPF, exhaust stacks with heat shields, air horns, mirrors on two arms
Classes (generic): 02 long square-hood classic, 05 long rounded-hood classic, 03 aero highway
sleeper, 04 tall upright-face aero sleeper, 01 sculpted retro-modern long hood.
Budget per GLB: <= 28000 triangles and <= 14 materials (asserted in main()).
"""
import sys
from math import atan2, cos, degrees, pi, radians, sin, sqrt
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from detail_kit import Kit, rrect  # noqa: E402

MAX_TRIS = 28000


# ----------------------------------------------------------------------------- helpers
def lerp(a, b, t):
    return a + (b - a) * t


def interp(table, z):
    if z <= table[0][0]:
        return table[0][1:]
    for a, b in zip(table, table[1:]):
        if z <= b[0]:
            t = (z - a[0]) / (b[0] - a[0])
            return tuple(lerp(p, q, t) for p, q in zip(a[1:], b[1:]))
    return table[-1][1:]


def ring_xy(z, yb, yf, hw, r, bow=0.0, n=3, e=6):
    cy = (yb + yf) / 2
    out = []
    for x, y in rrect(0, cy, hw, (yf - yb) / 2, r, n, e):
        if y > cy and bow:
            y += bow * max(0.0, 1 - (x / hw) ** 2)
        out.append((x, y, z))
    return out


def ring_xz(y, zb, zt, hwb, hwt, r, n=3, e=3):
    wide = max(hwb, hwt)
    out = []
    for x, z in rrect(0, (zb + zt) / 2, wide, (zt - zb) / 2, r, n, e):
        t = (z - zb) / (zt - zb)
        out.append((x * lerp(hwb, hwt, t) / wide, y, z))
    return out


def ring_c(y, cx, cz, hx, hz, r, n=2, e=1):
    return [(x, y, z) for x, z in rrect(cx, cz, hx, hz, r, n, e)]


def roof_round(ztop, yb, yf, hw, r, rr, bow, steps=4):
    out = []
    for i in range(1, steps + 1):
        a = radians(90 * i / steps)
        ins = rr * (1 - cos(a))
        out.append((ztop - rr + rr * sin(a), yb + ins, yf - ins, hw - ins, max(r - ins * .5, .04), bow * (1 - ins / max(rr, .01) * .5)))
    return out


def bar(k, a, b, r, mat, seg=8):
    k.tube(a, b, r, mat, seg=seg)


def front_y(P, x, z):
    yf, bow = interp(P["fy"], z)
    y = yf + bow * max(0.0, 1 - (x / P["hw"]) ** 2)
    r = P["cab_r"]
    d = abs(x) - (P["hw"] - r)
    if d > 0:
        y -= r - sqrt(max(r * r - d * d, 0.0))
    return y


# ----------------------------------------------------------------------------- chassis
def chassis(k, P):
    nose = P["nose"]
    ymid = (nose - .35 - 1.55) / 2
    for s in (-1, 1):
        k.box((s * .42, ymid, .84), (.16, nose - .35 + 1.55, .28), "Steel", .02)
        k.box((s * .42, ymid, .68), (.24, nose - .45 + 1.55, .03), "Steel")
    for y in (-1.35, -.2, 1.55, 3.05, 4.3, nose - .5):
        k.box((0, y, .86), (.80, .09, .16), "Steel", .012)
    # fifth wheel disc with throat
    k.lathe([(.0, 0), (.46, 0), (.48, .2), (.46, 1.0), (.0, 1.0)], (0, 0, 1.03), (0, 0, 1.13), "Steel", 24)
    k.box((0, -.30, 1.14), (.16, .62, .03), "Dark")
    k.box((0, 0.0, 1.0), (.9, .9, .05), "Steel", .012)
    # rear cross member, lamps, mud flaps, blank plate
    k.box((0, -1.50, .84), (1.65, .16, .30), "Steel", .02)
    k.box((0, -1.60, .66), (.32, .02, .16), "Aluminium")
    for s in (-1, 1):
        k.box((s * .70, -1.585, .85), (.22, .06, .13), "brake", .012)
        k.box((s * .91, -1.585, .85), (.12, .06, .12), "left" if s < 0 else "right", .012)
        k.box((s * .49, -1.585, .85), (.12, .06, .11), "reverse", .012)
        k.box((s * .70, -1.56, .85), (.27, .02, .17), "Dark")
        k.box((s * .92, -1.38, .50), (.64, .035, .72), "Dark", .01)
        k.box((s * .92, -1.35, .88), (.66, .06, .05), "Chrome")
        k.box((s * .92, -1.375, .13), (.50, .03, .06), "Steel")
        tandem_fender(k, P, s)


def tandem_fender(k, P, s):
    """Half-round quarter fender over each drive wheel (axles at y = +-0.65)."""
    style = P["fender_rear"]
    L = .66
    top = 1.20 if style == "round" else 1.16
    outer, inner = (1.24, .66) if style == "round" else (1.22, .68)
    p = 2.4 if style == "round" else 3.6
    for y0 in (-.65, .65):
        rings, lip = [], []
        for i in range(13):
            t = i / 12
            u = abs(2 * t - 1)
            z = .70 + (top - .70) * (1 - u ** p) ** (1 / p)
            pts = []
            for j in range(8):
                q = j / 7
                pts.append((s * lerp(inner, outer, q), y0 - L + 2 * L * t, z - .15 * q ** 2.2))
            rings.append(pts + [(px, py, pz - .028) for px, py, pz in reversed(pts)])
            lip.append((s * (outer + .002), y0 - L + 2 * L * t, z - .16))
        k.sweep(rings, "Paint")
        k.path_tube(lip, .014, "Chrome" if style == "round" else "Dark", 5)


def cab_floor_gear(k, P, y_back):
    """Deck plate + coiled lines sit behind whichever cab variant is loaded."""
    k.box((0, y_back - .5, 1.045), (1.36, 1.0, .05), "Aluminium", .012)
    for i in range(9):
        k.box((0, y_back - .88 + i * .1, 1.075), (1.15, .018, .012), "Steel")
    for x in (-.20, .20):
        pts = [(x + .075 * cos(a), y_back - .10 - a / (2 * pi) * .045 + .0, 1.55 + .075 * sin(a)) for a in [i * .55 for i in range(46)]]
        k.path_tube(pts, .018, "Dark", 5)
        k.path_tube([(x, y_back - .1, 1.47), (x * 1.3, y_back - .35, 1.2), (x * 1.5, y_back - .6, 1.08)], .02, "Dark", 5)
    k.box((0, y_back - .12, 1.30), (.55, .06, .22), "Steel", .012)


# ----------------------------------------------------------------------------- side equipment
def tank_cyl(k, s, y, z, r, L, x):
    p0, p1 = (s * x, y - L / 2, z), (s * x, y + L / 2, z)
    prof = [(0, 0), (.45 * r, .004), (.85 * r, .014), (r, .035), (r, .965), (.85 * r, .986), (.45 * r, .996), (0, 1)]
    k.lathe(prof, p0, p1, "Aluminium", 20)
    for f in (.2, .5, .8):
        yy = y - L / 2 + f * L
        k.tube((s * x, yy - .03, z), (s * x, yy + .03, z), r + .011, "Steel", seg=20)
    k.tube((s * x, y + L * .3, z + r), (s * x, y + L * .3, z + r + .035), .045, "Chrome", seg=12)
    k.box((s * (x - r * .5), y, z - r - .02), (.30, L * .92, .03), "Steel")


def step_boxes(k, P, s):
    y = P["step_y"]
    for z in (.50, .80):
        k.box((s * 1.27, y, z), (.20, .74, .05), "Aluminium", .01)
        for dy in (-.3, .3):
            k.box((s * 1.19, y + dy, z - .1), (.10, .04, .16), "Steel")
        for i in range(5):
            k.box((s * 1.27, y - .3 + i * .15, z + .028), (.17, .03, .008), "Steel")


def battery_box(k, P, s):
    y = P["batt_y"]
    k.box((s * 1.10, y, .74), (.40, .52, .46), "Steel", .03)
    k.box((s * 1.10, y, .98), (.38, .50, .03), "Aluminium")
    for dy in (-.12, .12):
        k.box((s * 1.305, y + dy, .84), (.025, .04, .20), "Chrome")


def mirror(k, P, s):
    hw, y0, top, mat = P["hw"], P["mirror_y"], P["mirror_z"], P["mirror_mat"]
    mx = s * (hw + .36)
    bar(k, (s * (hw - .02), y0 + .07, top + .24), (mx, y0 - .02, top + .24), .016, "Dark")
    bar(k, (s * (hw - .02), y0 + .10, top - .26), (mx, y0 - .02, top - .20), .016, "Dark")
    k.box((mx, y0 - .04, top), (.11, .17, .56), mat, .035)
    k.box((mx, y0 - .132, top), (.075, .02, .50), "Glass", .01)
    bar(k, (mx, y0 - .02, top - .28), (mx, y0 - .04, top - .42), .012, "Dark", 5)
    k.lathe([(0, 0), (.095, .0), (.105, .5), (.09, 1)], (mx, y0 - .04, top - .47), (mx, y0 - .17, top - .47), "Dark", 12)
    k.tube((mx, y0 - .17, top - .47), (mx, y0 - .18, top - .47), .085, "Glass", seg=12)


def stack(k, x, y, top, base=1.1, shield_to=2.75, r=.082):
    k.tube((x, y, base), (x, y, top), r, "Chrome", seg=14)
    seg = 14
    ring0 = [(x + r * 1.02 * cos(2 * pi * i / seg), y + r * 1.02 * sin(2 * pi * i / seg), top) for i in range(seg)]
    ring1 = [(x + r * 1.02 * cos(2 * pi * i / seg), y + r * 1.02 * sin(2 * pi * i / seg), top + .14 + .12 * cos(2 * pi * i / seg + .6)) for i in range(seg)]
    k.sweep([ring0, ring1], "Chrome")
    k.tube((x, y, base), (x, y, base + .2), r * 1.3, "Steel", seg=14)
    k.tube((x, y, base + .2), (x, y, shield_to), r + .03, "Aluminium", seg=14)
    for z in (base + .45, (base + shield_to) / 2 + .1, shield_to - .08):
        k.tube((x, y, z - .03), (x, y, z + .03), r + .042, "Steel", seg=14)
    k.box((x * .93, y, base + .9), (.22, .05, .06), "Steel")
    k.box((x * .93, y, shield_to - .1), (.22, .05, .06), "Steel")


def air_horns(k, x, y, z):
    for dx, L in ((-.08, .40), (.08, .32)):
        k.lathe([(.016, 0), (.03, .35), (.055, .8), (.078, 1)], (x + dx, y, z), (x + dx, y - L * .7, z + L * .7), "Chrome", 12)


def marker_row(k, xs, y, z):
    for x in xs:
        k.box((x, y - .01, z), (.115, .075, .060), "Dark", .012)
        k.box((x, y + .026, z + .002), (.085, .034, .042), "marker", .006)


def side_fairing(k, s, y0, y1, zb, zt, x=1.215, depth=.08):
    rings = []
    n = 9
    for i in range(n + 1):
        t = i / n
        sh = .0 if 0.12 < t < 0.88 else (0.12 - t if t <= .12 else t - .88) / .12 * .22
        rings.append(ring_c(lerp(y0, y1, t), s * x, (zb + zt) / 2 + sh * (zt - zb) * -.15 * 0, depth, (zt - zb) / 2 * (1 - sh * .8), .04, 2))
    k.sweep(rings, "Paint")


# ----------------------------------------------------------------------------- cab
def windshield(k, P, xs, z0, z1, off=.012):
    for x0, x1 in xs:
        k.surface(lambda u, v: (lerp(x0, x1, u), front_y(P, lerp(x0, x1, u), lerp(z0, z1, v)) + off, lerp(z0, z1, v)),
                  14, 3, "Glass", thick=(0, -.02, 0))


def door(k, P, s):
    hw = P["hw"]
    x = s * (hw + .003)
    yf, yb = P["door_front"], P["door_front"] - P["door_len"]
    z0, z1 = P["door_z"]
    t = .008
    for y in (yf, yb):
        k.box((x, y, (z0 + z1) / 2), (t, .012, z1 - z0), "Dark")
    for z in (z0, z1):
        k.box((x, (yf + yb) / 2, z), (t, yf - yb, .012), "Dark")
    k.box((x, (yf + yb) / 2, z0 + .26), (t, yf - yb - .06, .012), "Dark")
    win = [(yb + .10, z0 + .88), (yf - .10, z0 + .88), (yf - .17, z1 - .08), (yb + .12, z1 - .08)]
    # Raised rubber surround gives the side glass a readable seal in sunlight.
    for a, b in zip(win, win[1:] + win[:1]):
        bar(k, (x + s * .012, *a), (x + s * .012, *b), .018, "Dark", 6)
    k.poly([(x, y, z) for y, z in win], (s * .010, 0, 0), "Glass")
    k.poly([(x, yf - .09, z0 + .88), (x, yf - .02, z0 + .88), (x, yf - .03, z1 - .10), (x, yf - .10, z1 - .10)], (s * .01, 0, 0), "Glass")
    k.box((x + s * .012, yb + .2, z0 + .75), (.03, .16, .035), "Chrome", .008)
    mirror(k, P, s)


def cab_shell(k, P, sleeper):
    hw, r = P["hw"], P["cab_r"]
    yb = P["slp_front"] - .25 if sleeper else P["day_back"]
    st = [(z, yb, yf, hw, r, b) for z, yf, b in P["fy"]]
    st += roof_round(P["cab_roof"], yb, P["fy"][-1][1], hw, r, P["roof_r"], P["fy"][-1][2], 4)
    k.sweep([ring_xy(*s) for s in st], "Paint")


def cab_details(k, P):
    hw, ins = P["hw"], P["ws_inset"]
    z0, z1 = P["ws"]
    xa = hw - ins
    if P["ws_style"] == "single":
        windshield(k, P, [(-xa, xa)], z0, z1)
    else:
        windshield(k, P, [(-xa, -.04), (.04, xa)], z0, z1)
        k.box((0, front_y(P, 0, (z0 + z1) / 2) + .008, (z0 + z1) / 2), (.055, .03, z1 - z0 + .04), P["post_mat"], .008)
    for s in (-1, 1):
        k.tube((s * (xa + .035), front_y(P, xa, z0) + .01, z0 - .02), (s * (xa + .035), front_y(P, xa, z1) + .01, z1 + .02), .028, "Paint", seg=8)
        door(k, P, s)
    k.box((0, front_y(P, 0, z1 + .04) + .012, z1 + .04), (2 * xa + .1, .03, .055), "Paint", .012)
    k.box((0, front_y(P, 0, z0 - .03) + .02, z0 - .03), (2 * xa + .08, .04, .07), "Dark", .012)
    for wx in (-.5, .5):
        bar(k, (wx, front_y(P, wx, z0) + .03, z0 - .02), (wx + .6 * (-1 if wx > 0 else 1) * .9, front_y(P, wx, z0) + .03, z0 + .24), .008, "Dark", 5)
    P["visor"](k, P)
    marker_row(k, P["marker_x"], P["marker_y"], P["marker_z"])
    if P["stacks"]:
        P["stacks"](k, P)


def sleeper_side(k, P):
    hw = P["sleeper_hw"]
    for s in (-1, 1):
        x = s * (hw + .004)
        wy0, wy1 = P["slp_win"]
        wz0, wz1 = P["slp_win_z"]
        if not P.get("slp_win2"):
            wy0 = max(wy0, P["cab_back"] + .72)
        k.poly([(x, wy0, wz0), (x, wy1, wz0), (x, wy1 - .04, wz1), (x, wy0 + .04, wz1)], (s * .01, 0, 0), "Glass")
        k.box((x, P["cab_back"] + .55, wz0 - .40), (.012, .45, .30), "Dark", .01)
        k.box((x + s * .006, P["cab_back"] + .55, wz0 - .40), (.008, .40, .25), "Steel", .008)
        ya, yb_ = P["cab_back"] + .30, P["slp_front"] - .38
        za, zb_ = P["door_z"][0] + .25, wz1 + .30
        for yy in (ya, yb_):
            k.box((x, yy, (za + zb_) / 2), (.008, .012, zb_ - za), "Dark")
        for zz in (za, zb_):
            k.box((x, (ya + yb_) / 2, zz), (.008, yb_ - ya, .012), "Dark")
        if not P.get("slp_win2"):
            y0b = P["cab_back"] + .28
            k.poly([(x, y0b, wz0 + .05), (x, y0b + .30, wz0 + .05), (x, y0b + .28, wz1 - .05), (x, y0b + .02, wz1 - .05)], (s * .01, 0, 0), "Glass")
        if P.get("slp_win2"):
            z2 = P["slp_win2"]
            k.poly([(x, wy0, z2[0]), (x, wy1, z2[0]), (x, wy1 - .04, z2[1]), (x, wy0 + .04, z2[1])], (s * .01, 0, 0), "Glass")
        k.box((x, P["door_front"] - P["door_len"] - .02, (P["door_z"][0] + P["cab_roof"]) / 2),
              (.010, .016, P["cab_roof"] - P["door_z"][0]), "Dark")


def day_back(k, P):
    y = P["day_back"]
    z0, z1 = P["rear_glass"]
    k.surface(lambda u, v: (lerp(-.5, .5, u), y - .003, lerp(z0, z1, v)), 3, 2, "Glass", thick=(0, .02, 0))
    for s in (-1, 1):
        k.box((s * .75, y - .01, 1.75), (.30, .02, .26), "Dark", .01)


def cab_build(k, P, sleeper):
    k.group = "CabinaDormitorio" if sleeper else "CabinaCorta"
    cab_shell(k, P, sleeper)
    cab_details(k, P)
    if sleeper:
        P["sleeper"](k, P)
        sleeper_side(k, P)
        y_back = P["cab_back"]
    else:
        P["daycab"](k, P)
        day_back(k, P)
        y_back = P["day_back"]
    cab_floor_gear(k, P, y_back)
    k.group = "Carroceria"


# ----------------------------------------------------------------------------- shared front sheet metal
def hood(k, P):
    k.sweep([ring_xz(*s) for s in P["hood"]], "Paint")


def fender(k, P, s):
    axle = P["axle"]
    L, hc, x_in, x_out, p, base, crown = P["fender_L"], P["fender_h"], P["fender_in"], P["fender_out"], P["fender_p"], P["fender_base"], P["fender_crown"]
    rings, lip = [], []
    N = 15
    for i in range(N + 1):
        t = i / N
        u = abs(2 * t - 1)
        y = axle - L + 2 * L * t
        h = (1 - u ** p) ** (1 / p)
        z = base + (hc - base) * h
        pts = []
        for j in range(8):
            q = j / 7
            pts.append((s * lerp(x_in, x_out, q), y, z - crown * (1 - (1 - q) ** 2.2)))
        rings.append(pts + [(px, py, pz - .03) for px, py, pz in reversed(pts)])
        lip.append((s * (x_out + .004), y, z - crown - .012))
    k.sweep(rings, "Paint")
    k.path_tube(lip, .017, P["lip_mat"], 5)
    k.box((s * (x_in + x_out) / 2, axle, base + (hc - base) * .55), (x_out - x_in - .12, 1.05, .015), "Dark")


# ----------------------------------------------------------------------------- 02 classic
def visor_flat(k, P):
    z = P["cab_roof"] - .06
    k.box((0, 4.20, z), (2.34, .46, .09), P["visor_mat"], .03, rx=-12)
    k.box((0, 4.43, z - .045), (2.30, .03, .035), "Chrome", .008, rx=-12)
    for s in (-1, 1):
        k.box((s * 1.18, 4.12, z - .02), (.06, .34, .12), P["visor_mat"], .02, rx=-8)


def grille_classic(k, P):
    y = P["nose"] - .24
    z0, z1, hw = 1.0, 2.30, .62
    k.box((0, y, (z0 + z1) / 2), (2 * hw + .06, .17, z1 - z0 + .06), "Dark", .02)
    for s in (-1, 1):
        k.box((s * (hw + .035), y + .02, (z0 + z1) / 2), (.11, .19, z1 - z0 + .12), "Chrome", .035)
    k.box((0, y + .02, z1 + .035), (2 * hw + .26, .20, .12), "Chrome", .04)
    k.box((0, y + .02, z0 - .03), (2 * hw + .20, .19, .09), "Chrome", .03)
    n = 13
    for i in range(n):
        x = -hw + .06 + (2 * hw - .12) * i / (n - 1)
        k.lathe([(.012, 0), (.021, .08), (.025, .5), (.021, .92), (.012, 1)], (x, y + .10, z0 + .02), (x, y + .10, z1 - .02), "Chrome", 8)
    for z in (z0 + (z1 - z0) * .34, z0 + (z1 - z0) * .68):
        k.box((0, y + .085, z), (2 * hw - .02, .022, .035), "Chrome", .008)
    k.box((0, (4.15 + y) / 2, 2.225), (.06, y - 4.15, .022), "Chrome", .006)
    for s in (-1, 1):  # hood side vents
        for i in range(5):
            k.box((s * .63, 4.75 + i * .07, 1.85), (.012, .035, .34), "Dark")


def lamps_classic(k, P, s):
    x, y, z = s * .93, P["nose"] - .24, 1.40
    k.box((x, y, z), (.44, .22, .24), "Chrome", .035)
    k.box((x, y + .09, z), (.40, .06, .20), "Dark", .02)
    for dx in (-.095, .095):
        k.box((x + dx, y + .125, z - .01), (.15, .03, .13), "head", .01)
    k.box((x, y + .125, z + .105), (.34, .03, .035), "left" if s < 0 else "right", .008)
    bar(k, (s * .66, y - .02, z + .09), (x - s * .15, y, z + .09), .02, "Chrome")


def bumper_classic(k, P):
    nose = P["nose"]
    k.box((0, nose - .02, .62), (2.46, .24, .30), "Chrome", .05)
    k.box((0, nose - .02, .81), (2.40, .20, .10), "Chrome", .035)
    for s in (-1, 1):
        k.box((s * 1.20, nose - .12, .63), (.14, .30, .34), "Chrome", .05, rz=-s * 18)
        k.tube((s * .45, nose + .04, .46), (s * .45, nose + .10, .46), .06, "Steel", seg=10)
        k.box((s * .45, nose + .01, .55), (.14, .06, .06), "Steel")
    k.box((0, nose + .115, .64), (.32, .015, .16), "Aluminium", .006)
    k.box((0, nose + .104, .64), (.36, .01, .20), "Dark")


def air_cleaner(k, P, s):
    x, y = s * .98, 4.18
    k.tube((x, y, 1.15), (x, y, 2.10), .205, "Chrome", seg=18)
    k.lathe([(.22, 0), (.20, .35), (.14, .8), (.05, 1)], (x, y, 2.10), (x, y, 2.35), "Chrome", 18)
    for z in (1.40, 1.75):
        k.tube((x, y, z - .02), (x, y, z + .02), .213, "Dark", seg=18)
    k.box((x, y + .12, 1.0), (.4, .35, .05), "Steel", .01)


def stacks_twin(k, P):
    top = P["stack_top"]
    for s in (-1, 1):
        stack(k, s * 1.31, P["stack_y"], top)
        k.tube((s * .45, P["stack_y"], 1.10), (s * 1.31, P["stack_y"], 1.10), .055, "Chrome", seg=10)


def sleeper_box(k, P):
    hw = P["sleeper_hw"]
    st = [(z, P["cab_back"], P["slp_front"], hw, P["sleeper_r"], 0) for z in P["slp_z"]]
    st += roof_round(P["slp_roof"], P["cab_back"], P["slp_front"], hw, P["sleeper_r"], P["slp_rr"], 0, 4)
    k.sweep([ring_xy(*s) for s in st], "Paint")
    if P.get("fairing"):
        fairing(k, P, P["fairing"])
    for s in (-1, 1):  # chrome step-roof trim and back corner trims
        k.box((s * (hw + .004), P["cab_back"] + .01, 2.2), (.02, .03, 2.0), "Chrome", .005)
    htop = max([r[2] for r in P["fairing"]] + [P["slp_roof"]]) if P.get("fairing") else P["slp_roof"]
    air_horns(k, -.45, 2.2, htop + .02)
    air_horns(k, .45, 2.2, htop + .02)
    k.box((0, P["cab_back"] + .01, P["slp_roof"] - .35), (1.5, .02, .12), "Dark", .01)


def daycab_flat(k, P):
    pass


def common_front(k, P):
    hood(k, P)
    for s in (-1, 1):
        fender(k, P, s)
        P["lamps"](k, P, s)
        if P["cleaners"]:
            air_cleaner(k, P, s)
        step_boxes(k, P, s)
        battery_box(k, P, s)
        P["sides"](k, P, s)
    P["grille"](k, P)
    P["bumper"](k, P)


def sides_tanks(k, P, s):
    tank_cyl(k, s, P["tank_y"], .72, .30, P["tank_L"], .92)


# ----------------------------------------------------------------------------- 05 retro
def grille_retro(k, P):
    y = P["nose"] - .20
    zb, zt, wb, wt = 1.0, 2.0, .46, .58
    def outline(grow, d=0.0):
        pts = [(-wb - grow, zb - grow), (wb + grow, zb - grow), (wt + grow, zt), ]
        pts += [(wt * cos(radians(a)) , 0) for a in ()]
        arc = arc_points(wt + grow, zt, 0 - 0, 28)
        return pts
    # arched-top shell: polygon in the XZ plane (extruded along Y)
    def shell(grow):
        pts = [(-wb - grow, zb - grow), (wb + grow, zb - grow), (wt + grow, zt)]
        for i in range(1, 12):
            a = radians(180 * i / 12)
            pts.append(((wt + grow) * cos(a), zt + .24 * sin(a) + grow))
        pts.append((-wt - grow, zt))
        return pts
    def prism(grow, depth, ystart, mat):
        pts = shell(grow)
        k.poly([(x, ystart, z) for x, z in pts], (0, depth, 0), mat)
    prism(.07, .17, y - .09, "Chrome")
    prism(.0, .06, y + .075, "Dark")
    for i in range(7):
        z = zb + .1 + i * .15
        w = lerp(wb, wt, (z - zb) / (zt - zb)) - .02
        if z > zt:
            w = wt * sqrt(max(0, 1 - ((z - zt) / .24) ** 2))
        k.box((0, y + .15, z), (2 * w, .035, .05), "Chrome", .012)
    for x in (-.28, 0, .28):
        k.box((x, y + .17, 1.55), (.045, .035, 1.15), "Chrome", .01)
    k.box((0, (4.15 + y) / 2, 2.2), (.06, y - 4.15, .022), "Chrome", .006, rx=-2)


def arc_points(cx, cz, a0, n):
    return []


def lamps_retro(k, P, s):
    x, y, z = s * .92, P["nose"] - .30, 1.20
    k.tube((x, y, z), (x, y + .13, z), .15, "Chrome", seg=18)
    k.tube((x, y + .125, z), (x, y + .145, z), .115, "Dark", seg=18)
    k.lathe([(.10, 0), (.085, .6), (.0, 1)], (x, y + .14, z), (x, y + .22, z), "head", 16)
    k.box((x, y + .06, z + .20), (.15, .10, .05), "left" if s < 0 else "right", .012)
    k.box((x, y + .02, z - .17), (.30, .06, .03), "Chrome", .01)
    k.tube((s * .67, y - .1, z), (x - s * .13, y, z), .025, "Chrome", seg=8)


def bumper_retro(k, P):
    nose = P["nose"]
    k.box((0, nose - .05, .66), (2.30, .20, .24), "Chrome", .06)
    k.box((0, nose - .05, .50), (1.80, .18, .12), "Chrome", .04)
    for s in (-1, 1):
        k.box((s * 1.14, nose - .20, .66), (.20, .45, .24), "Chrome", .07, rz=-s * 26)
        k.box((s * .5, nose + .06, .45), (.12, .06, .10), "Steel", .01)
        k.tube((s * .5, nose + .06, .45), (s * .5, nose + .12, .45), .04, "Steel", seg=8)
    k.box((0, nose + .06, .66), (.34, .015, .17), "Aluminium", .005)
    k.box((0, nose + .055, .66), (.38, .01, .21), "Dark")


def visor_slim(k, P):
    z = P["cab_roof"] - .08
    k.box((0, 4.15, z), (2.28, .30, .07), P["visor_mat"], .025, rx=-10)
    k.box((0, 4.29, z - .03), (2.24, .025, .03), "Chrome", .008, rx=-10)
    for s in (-1, 1):
        k.box((s * 1.17, 4.10, z - .03), (.08, .36, .11), P["visor_mat"], .02, rx=-8)


def sleeper_round(k, P):
    sleeper_box(k, P)


# ----------------------------------------------------------------------------- aero cabs
def fairing(k, P, stations, mat="Paint"):
    k.sweep([ring_xz(*s) for s in stations], mat)


def sleeper_aero(k, P):
    hw = P["sleeper_hw"]
    st = [(z, P["cab_back"], P["slp_front"], hw, P["sleeper_r"], 0) for z in P["slp_z"]]
    st += roof_round(P["slp_roof"], P["cab_back"], P["slp_front"], hw, P["sleeper_r"], P["slp_rr"], 0, 4)
    k.sweep([ring_xy(*s) for s in st], "Paint")
    fairing(k, P, P["fairing"])
    for s in (-1, 1):  # slim rear corner extenders and a roof cap panel
        k.box((s * (hw + .03), P["cab_back"] + .12, 2.2), (.06, .30, 1.9), "Paint", .025)
    top = max(r[2] for r in P["fairing"])
    k.box((0, 2.05, top + .004), (.95, .55, .02), "Dark", .008)
    if P.get("dpf"):
        dpf(k, P)


def dpf(k, P):
    x, y = P["dpf_x"], P["cab_back"] + .62
    k.tube((x, y, 1.12), (x, y, 2.50), .17, "Aluminium", seg=18)
    for z in (1.4, 1.9, 2.4):
        k.tube((x, y, z - .03), (x, y, z + .03), .182, "Steel", seg=18)
    k.tube((x, y, 2.50), (x, y, 3.55), .06, "Chrome", seg=12)
    k.tube((x, y, 2.5), (x, y, 2.58), .17, "Steel", r1=.07, seg=18)
    k.box((x, y + .12, 3.55), (.14, .06, .06), "Steel")


def daycab_deflector(k, P):
    fairing(k, P, P["day_fairing"])


def visor_none(k, P):
    pass


def visor_aero_brow(k, P):
    z = P["cab_roof"] + .01
    k.box((0, front_y(P, 0, z - .1) - .02, z), (2.0, .20, .06), "Paint", .025, rx=-8)


def grille_aero(k, P):
    y = P["nose"] - .02
    z0, z1, hw = 1.03, 1.58, .76
    k.box((0, y - .02, (z0 + z1) / 2), (2 * hw + .10, .10, z1 - z0 + .10), "Aluminium", .035)
    k.box((0, y + .035, (z0 + z1) / 2), (2 * hw, .03, z1 - z0), "Dark", .02)
    for i in range(3):
        z = z0 + (z1 - z0) * (i + 1) / 4
        k.box((0, y + .055, z), (2 * hw - .08, .035, .06), "Aluminium", .02)
    k.box((0, y + .06, (z0 + z1) / 2), (.07, .035, z1 - z0 - .06), "Aluminium", .015)
    for s in (-1, 1):
        k.box((s * (hw - .08), y + .05, (z0 + z1) / 2), (.05, .03, z1 - z0 - .04), "Aluminium", .012)
    k.box((0, y - .1, z1 + .09), (1.1, .16, .09), "Paint", .03)  # upper intake lip


def lamps_aero(k, P, s):
    # swept wraparound lamp: plan polygon extruded in height
    y = P["nose"]
    z0, hgt = 1.30, .27
    outer = [(.58, y + .03), (.88, y - .05), (1.02, y - .30), (1.07, y - .72), (1.00, y - .74), (.86, y - .42), (.58, y - .22)]
    k.poly([(s * x, yy - .0, z0) for x, yy in outer], (0, 0, .20), "Dark", False)
    inner = [(.62, y + .018), (.87, y - .045), (1.00, y - .30), (1.04, y - .68), (.99, y - .70), (.85, y - .41), (.62, y - .21)]
    k.poly([(s * x, yy, z0 + .035) for x, yy in inner], (0, 0, .21), "head", False)
    k.box((s * .90, y - .20, z0 - .03), (.30, .20, .035), "left" if s < 0 else "right", .008, rz=-s * 22)
    k.tube((s * .66, y + .03, .74), (s * .66, y + .06, .74), .075, "Dark", seg=14)
    k.tube((s * .66, y + .06, .74), (s * .66, y + .075, .74), .055, "head", seg=14)  # fog lamp


def bumper_aero(k, P):
    nose = P["nose"]
    rings = []
    for i in range(7):
        t = i / 6
        w = 1.12 - .08 * t ** 3
        rings.append(ring_c(nose - .30 + .34 * t, 0, .72 - .02 * t, w, .17 - .02 * t, .08, 3, 3))
    k.sweep(rings, "Paint")
    k.box((0, nose + .06, .44), (1.5, .08, .16), "Dark", .03)
    k.box((0, nose + .075, .66), (.3, .012, .15), "Aluminium", .005)
    for s in (-1, 1):
        k.box((s * .62, nose + .05, .46), (.10, .05, .09), "Steel", .01)


def sides_aero(k, P, s):
    side_fairing(k, s, 1.55, 3.55, .46, 1.0, x=1.205)
    k.box((s * 1.27, 2.55, .80), (.02, 1.5, .02), "Dark")
    k.box((s * 1.285, 2.2, .72), (.008, .02, .46), "Dark")
    k.box((s * 1.285, 3.1, .72), (.008, .02, .46), "Dark")
    k.box((s * 1.29, 1.9, .5), (.04, .12, .05), "marker", .006)


def sides_tank_skirt(k, P, s):
    tank_cyl(k, s, P["tank_y"], .72, .30, P["tank_L"], .92)
    side_fairing(k, s, 3.30, 4.05, .62, 1.0, x=1.22)


# ----------------------------------------------------------------------------- 04 upright
def grille_ruta(k, P):
    y = P["nose"] - .02
    k.box((0, y - .04, 1.38), (1.36, .10, .94), "Chrome", .04)
    k.box((0, y + .02, 1.40), (1.24, .04, .82), "Dark", .02)
    # upper wide tier with 3 bars, lower tier with pill slots
    for i in range(3):
        k.box((0, y + .05, 1.58 + i * .12), (1.10, .035, .05), "Chrome", .015)
    for i in range(7):
        x = -.45 + i * .15
        k.box((x, y + .055, 1.14), (.075, .03, .20), "Chrome", .03)
        k.box((x, y + .045, 1.14), (.05, .02, .15), "Dark")
    k.box((0, y - .04, 1.88), (1.46, .12, .06), "Paint", .02)


def lamps_ruta(k, P, s):
    y = P["nose"]
    x = s * .92
    k.box((x, y - .13, 1.36), (.36, .22, .58), "Dark", .05, rz=-s * 10)
    k.box((x + s * .01, y - .03, 1.50), (.28, .04, .09), "head", .02, rz=-s * 10)  # day running strip
    k.tube((x, y - .02, 1.30), (x, y + .035, 1.30), .10, "Chrome", seg=16)
    k.tube((x, y + .03, 1.30), (x, y + .045, 1.30), .08, "head", seg=16)
    k.box((x + s * .04, y - .02, 1.12), (.22, .04, .08), "left" if s < 0 else "right", .01)
    k.tube((s * .55, y + .0, .76), (s * .55, y + .035, .76), .06, "Dark", seg=12)
    k.tube((s * .55, y + .03, .76), (s * .55, y + .045, .76), .045, "head", seg=12)


def bumper_ruta(k, P):
    nose = P["nose"]
    k.box((0, nose - .02, .58), (2.14, .26, .30), "Chrome", .06)
    k.box((0, nose - .06, .86), (1.7, .14, .16), "Dark", .04)
    k.box((0, nose + .1, .60), (.3, .015, .15), "Aluminium", .005)
    for s in (-1, 1):
        k.box((s * 1.02, nose - .12, .62), (.22, .32, .30), "Chrome", .07, rz=-s * 24)
        k.box((s * .45, nose + .03, .40), (.12, .06, .10), "Steel", .01)


def stack_single(k, P):
    stack(k, 1.32, P["stack_y"], P["stack_top"])
    k.tube((.45, P["stack_y"], 1.10), (1.32, P["stack_y"], 1.10), .055, "Chrome", seg=10)


# ----------------------------------------------------------------------------- 01 sculpted
def grille_frontera(k, P):
    y0 = P["nose"] - .26
    zb, zt = .98, 2.10
    def w(z):
        return lerp(.46, .64, (z - zb) / (zt - zb))
    def bowy(x, z):
        t = (z - zb) / (zt - zb)
        return y0 + .13 * (1 - (x / .64) ** 2) * (.7 + .3 * t) - .06 * t
    n = 11
    k.box((0, y0 - .03, (zb + zt) / 2), (1.26, .12, zt - zb), "Dark", .03)
    for i in range(n):
        f = -1 + 2 * i / (n - 1)
        pts = [(f * w(z), bowy(f * w(z), z), z) for z in [zb + (zt - zb) * j / 8 for j in range(9)]]
        k.path_tube(pts, .018 if abs(f) < .95 else .03, "Chrome", 6)
    for z, rr in ((zb, .03), (zt, .04)):
        pts = [(x, bowy(x, z), z) for x in [-w(z) + 2 * w(z) * j / 10 for j in range(11)]]
        k.path_tube(pts, rr, "Chrome", 6)
    for f in (-1, 1):
        pts = [(f * w(z), bowy(f * w(z), z), z) for z in [zb + (zt - zb) * j / 8 for j in range(9)]]
        k.path_tube(pts, .04, "Chrome", 6)
    for zz in (1.35, 1.65):
        pts = [(x, bowy(x, zz) + .008, zz) for x in [-w(zz) + 2 * w(zz) * j / 10 for j in range(11)]]
        k.path_tube(pts, .015, "Chrome", 5)


def lamps_frontera(k, P, s):
    x, y, z = s * .92, P["nose"] - .28, 1.30
    k.lathe([(.0, 0), (.17, 0), (.19, .5), (.17, 1)], (x, y, z), (x, y + .12, z), "Chrome", 20)
    k.lathe([(.0, 0), (.145, 0), (.13, 1)], (x, y + .12, z), (x, y + .15, z), "Dark", 20)
    k.lathe([(.11, 0), (.10, .5), (.0, 1)], (x, y + .14, z), (x, y + .21, z), "head", 18)
    k.box((x + s * .02, y + .1, z - .20), (.26, .05, .05), "left" if s < 0 else "right", .012)
    bar(k, (s * .66, y - .08, z + .1), (x - s * .15, y, z + .1), .025, "Chrome")


def bumper_frontera(k, P):
    nose = P["nose"]
    k.box((0, nose - .03, .64), (2.20, .26, .28), "Chrome", .07)
    k.box((0, nose - .08, .45), (1.6, .14, .14), "Dark", .04)
    for s in (-1, 1):
        k.box((s * 1.08, nose - .22, .66), (.20, .50, .28), "Chrome", .08, rz=-s * 28)
        k.tube((s * .55, nose + .04, .46), (s * .55, nose + .11, .46), .045, "Steel", seg=8)
        k.tube((s * .75, nose + .08, .88), (s * .75, nose + .12, .88), .05, "head", seg=12)
    k.box((0, nose + .105, .64), (.34, .014, .17), "Aluminium", .005)


def visor_chrome(k, P):
    z = P["cab_roof"] - .05
    k.box((0, 4.15, z), (2.30, .34, .08), "Chrome", .03, rx=-11)
    k.box((0, 4.31, z - .035), (2.24, .03, .04), "Paint", .01, rx=-11)
    for s in (-1, 1):
        k.box((s * 1.18, 4.12, z - .04), (.09, .40, .13), "Chrome", .025, rx=-9)


# ----------------------------------------------------------------------------- model parameters
def base_params():
    return dict(hw=1.20, sleeper_hw=1.215, cab_back=1.50, day_back=2.85, cab_r=.14, roof_r=.15, ws_style="two", ws_inset=.12,
                post_mat="Paint", mirror_y=4.02, mirror_z=2.50, mirror_mat="Chrome", marker_x=[-.75, -.375, 0, .375, .75],
                door_front=4.12, door_len=.90, door_z=(1.06, 2.90), step_y=3.72, batt_y=3.10, tank_y=1.95, tank_L=1.85,
                slp_win=(2.0, 2.6), slp_win_z=(2.1, 2.62), rear_glass=(2.1, 2.62), stacks=None, cleaners=False,
                fender_rear="round", fender_crown=.09, fender_round=True, lip_mat="Chrome", sides=sides_tanks, slp_front=3.30,
                sleeper_r=.14, slp_rr=.15, daycab=daycab_flat, visor_mat="Paint", sleeper=sleeper_box)


def params_clasico():
    P = base_params()
    P.update(
        key="02_clasico", paint=(.26, .012, .027), axle=5.25, nose=6.55, hw=1.20, cab_r=.11, roof_r=.12,
        fy=[(1.0, 4.30, 0), (2.0, 4.28, 0), (2.90, 4.08, 0)], cab_roof=3.02, ws=(2.24, 2.88), ws_inset=.10,
        marker_y=4.30, marker_z=3.03, door_z=(1.06, 2.92), cleaners=True, mirror_z=2.50,
        hood=[(4.10, 1.08, 2.20, .66, .60, .14), (6.30, 1.08, 2.20, .66, .60, .14)],
        fender_L=.86, fender_h=1.40, fender_in=.62, fender_out=1.28, fender_p=3.4, fender_base=.80, fender_crown=.10,
        fender_rear="sq", lip_mat="Chrome", visor=visor_flat, visor_mat="Paint",
        slp_z=[1.0, 3.2], slp_roof=3.52, slp_rr=.12, sleeper_r=.22, slp_front=3.28,
        stacks=stacks_twin, stack_y=2.92, stack_top=4.25, grille=grille_classic, lamps=lamps_classic, bumper=bumper_classic,
        slp_win=(2.0, 2.7), slp_win_z=(2.3, 2.85), rear_glass=(2.2, 2.75), post_mat="Chrome",
        tank_y=1.95, tank_L=1.85, step_y=3.72, batt_y=3.08,
    )
    return P


def params_retro():
    P = base_params()
    P.update(
        key="05_retro", paint=(.008, .075, .036), axle=4.95, nose=6.45, hw=1.20, cab_r=.22, roof_r=.20,
        fy=[(1.0, 4.30, 0), (2.0, 4.26, .04), (2.72, 4.08, .08)], cab_roof=3.00, ws=(2.24, 2.82), ws_inset=.11,
        marker_y=4.15, marker_z=3.03, cleaners=False, mirror_z=2.46, mirror_mat="Chrome",
        hood=[(4.10, 1.12, 2.22, .70, .58, .26), (5.0, 1.10, 2.20, .66, .56, .26), (5.8, 1.06, 2.17, .62, .53, .26), (6.30, 1.02, 2.14, .58, .50, .26)],
        fender_L=.95, fender_h=1.46, fender_in=.60, fender_out=1.30, fender_p=2.2, fender_base=.74, fender_crown=.14,
        fender_rear="round", lip_mat="Chrome", visor=visor_slim, visor_mat="Chrome",
        slp_z=[1.0, 3.0], slp_roof=3.28, slp_rr=.20, sleeper_r=.28, slp_front=3.20,
        fairing=[(3.45, 2.95, 3.28, 1.22, 1.10, .20), (2.8, 2.95, 3.48, 1.23, 1.13, .22), (1.8, 2.95, 3.54, 1.23, 1.14, .22), (1.52, 2.95, 3.44, 1.20, 1.08, .22)],
        day_fairing=[(4.0, 2.95, 3.12, 1.12, .96, .15), (3.4, 2.95, 3.24, 1.15, 1.02, .18), (2.9, 2.95, 3.16, 1.15, 1.0, .18)], daycab=daycab_deflector,
        stacks=stacks_twin, stack_y=2.88, stack_top=4.30, grille=grille_retro, lamps=lamps_retro, bumper=bumper_retro,
        slp_win=(2.0, 2.65), slp_win_z=(2.25, 2.80), rear_glass=(2.1, 2.7), ws_style="two", post_mat="Paint",
        tank_y=1.95, tank_L=1.85, step_y=3.68, batt_y=3.05, door_front=4.10, door_len=.90,
    )
    return P


def params_aero():
    P = base_params()
    P.update(
        key="03_aero", paint=(.66, .69, .71), axle=4.65, nose=5.88, hw=1.20, cab_r=.30, roof_r=.18,
        fy=[(1.0, 4.34, 0), (1.9, 4.32, .04), (2.5, 4.20, .10), (3.0, 4.02, .13)], cab_roof=3.16, ws=(1.95, 3.02), ws_inset=.14,
        marker_y=4.08, marker_z=3.22, marker_x=[-.80, -.40, 0, .40, .80], cleaners=False, mirror_z=2.50, mirror_mat="Paint",
        post_mat="Dark", ws_style="two",
        hood=[(4.22, 1.10, 2.10, .92, .84, .08), (4.8, 1.08, 1.93, .92, .82, .08), (5.35, 1.06, 1.76, .90, .78, .08), (5.80, 1.04, 1.62, .86, .74, .09)],
        fender_L=.80, fender_h=1.36, fender_in=.70, fender_out=1.30, fender_p=2.5, fender_base=.74, fender_crown=.10,
        fender_rear="round", lip_mat="Dark", visor=visor_aero_brow, visor_mat="Paint",
        slp_z=[1.0, 3.2], slp_roof=3.34, slp_rr=.20, sleeper_r=.34, slp_front=3.30,
        fairing=[(4.06, 2.95, 3.19, 1.16, 1.00, .15), (3.7, 2.95, 3.40, 1.22, 1.08, .20), (3.2, 2.95, 3.72, 1.235, 1.12, .24),
                 (2.4, 2.95, 3.92, 1.235, 1.14, .26), (1.7, 2.95, 3.93, 1.235, 1.14, .26), (1.52, 2.95, 3.80, 1.20, 1.06, .24)],
        day_fairing=[(4.04, 2.95, 3.19, 1.16, 1.0, .15), (3.5, 2.95, 3.50, 1.20, 1.06, .20), (2.9, 2.95, 3.55, 1.20, 1.06, .20)],
        sleeper=sleeper_aero, daycab=daycab_deflector, dpf=True, dpf_x=1.08,
        grille=grille_aero, lamps=lamps_aero, bumper=bumper_aero, sides=sides_aero, stacks=None,
        slp_win=(2.0, 2.7), slp_win_z=(2.3, 2.85), rear_glass=(2.2, 2.75),
        step_y=3.92, batt_y=3.45, door_front=4.14, door_len=.88, tank_y=2.4, tank_L=1.8,
    )
    return P


def params_ruta():
    P = params_aero()
    P.update(
        key="04_ruta", paint=(.075, .006, .016), axle=4.65, nose=5.90, cab_r=.20, roof_r=.16,
        fy=[(1.0, 4.34, 0), (1.9, 4.32, .02), (2.5, 4.18, .06), (3.12, 4.00, .08)], cab_roof=3.28, ws=(2.04, 3.14), ws_inset=.12,
        ws_style="single", marker_z=3.34, marker_x=[-.9, -.45, 0, .45, .9], mirror_mat="Chrome", post_mat="Paint",
        hood=[(4.22, 1.10, 2.16, .92, .86, .09), (4.9, 1.08, 2.05, .90, .82, .09), (5.5, 1.06, 1.93, .88, .78, .09), (5.84, 1.04, 1.86, .84, .74, .10)],
        fender_p=2.8, fender_h=1.34, lip_mat="Chrome",
        fairing=[(4.04, 3.00, 3.31, 1.16, 1.06, .12), (3.6, 3.00, 3.60, 1.23, 1.14, .16), (3.0, 3.00, 3.96, 1.235, 1.16, .20),
                 (2.2, 3.00, 4.04, 1.235, 1.17, .22), (1.7, 3.00, 4.04, 1.235, 1.17, .22), (1.52, 3.00, 3.90, 1.20, 1.10, .22)],
        day_fairing=[(4.04, 3.00, 3.31, 1.16, 1.06, .12), (3.5, 3.00, 3.60, 1.20, 1.10, .16), (2.9, 3.00, 3.66, 1.20, 1.10, .16)],
        dpf=False, stacks=stack_single, stack_y=2.9, stack_top=4.20,
        grille=grille_ruta, lamps=lamps_ruta, bumper=bumper_ruta, sides=sides_tank_skirt, visor=visor_aero_brow,
        tank_y=1.95, tank_L=1.6, batt_y=3.0, step_y=3.7, door_front=4.12, door_len=.9, slp_z=[1.0, 3.35], slp_roof=3.5, sleeper_r=.30,
        slp_win=(2.0, 2.55), slp_win_z=(2.05, 2.55), slp_win2=(2.95, 3.45),
    )
    return P


def params_frontera():
    P = base_params()
    P.update(
        key="01_frontera", paint=(.008, .022, .12), axle=4.80, nose=6.45, hw=1.20, cab_r=.20, roof_r=.18,
        fy=[(1.0, 4.30, 0), (2.0, 4.26, .06), (2.75, 4.06, .10)], cab_roof=3.00, ws=(2.24, 2.84), ws_inset=.11,
        marker_y=4.15, marker_z=3.02, cleaners=False, mirror_z=2.48, mirror_mat="Chrome", post_mat="Paint",
        hood=[(4.12, 1.10, 2.20, .80, .62, .22), (4.9, 1.08, 2.17, .78, .62, .24), (5.6, 1.06, 2.14, .74, .60, .26), (6.14, 1.02, 2.10, .70, .58, .26)],
        fender_L=.95, fender_h=1.44, fender_in=.60, fender_out=1.30, fender_p=2.4, fender_base=.74, fender_crown=.16,
        fender_rear="round", lip_mat="Chrome", visor=visor_chrome, visor_mat="Chrome",
        slp_z=[1.0, 3.0], slp_roof=3.25, slp_rr=.22, sleeper_r=.30, slp_front=3.22,
        fairing=[(3.95, 2.95, 3.14, 1.12, .96, .15), (3.5, 2.95, 3.46, 1.2, 1.06, .20), (3.0, 2.95, 3.72, 1.23, 1.12, .24),
                 (2.2, 2.95, 3.80, 1.235, 1.14, .26), (1.7, 2.95, 3.78, 1.235, 1.14, .26), (1.52, 2.95, 3.65, 1.2, 1.06, .24)],
        day_fairing=[(4.0, 2.95, 3.12, 1.12, .96, .15), (3.4, 2.95, 3.28, 1.16, 1.02, .18), (2.9, 2.95, 3.20, 1.16, 1.0, .18)], daycab=daycab_deflector,
        stacks=stacks_twin, stack_y=2.90, stack_top=4.30, grille=grille_frontera, lamps=lamps_frontera, bumper=bumper_frontera,
        slp_win=(2.0, 2.65), slp_win_z=(2.3, 2.85), rear_glass=(2.1, 2.7), tank_y=1.95, tank_L=1.85,
        step_y=3.68, batt_y=3.05, door_front=4.10, door_len=.90,
    )
    return P


MODELS = [params_frontera, params_clasico, params_aero, params_ruta, params_retro]


def build_truck(P):
    k = Kit(P["paint"])
    chassis(k, P)
    common_front(k, P)
    cab_build(k, P, True)
    cab_build(k, P, False)
    return k


def main():
    out = Path(__file__).resolve().parent
    for make in MODELS:
        P = make()
        bpy.ops.wm.read_factory_settings(use_empty=True)
        k = build_truck(P)
        t = k.tris()
        total = t.get("Carroceria", 0) + max(t.get("CabinaDormitorio", 0), t.get("CabinaCorta", 0)) * 0 + t.get("CabinaDormitorio", 0) + t.get("CabinaCorta", 0)
        lights = sum(v for g, v in t.items() if g not in ("Carroceria", "CabinaDormitorio", "CabinaCorta"))
        print(f"{P['key']}: tris {t} total={total + lights} materials={len(k.materials)}")
        assert total + lights <= MAX_TRIS and len(k.materials) <= 14, "budget exceeded"
        k.export(out / f"americano_{P['key']}.glb")


if __name__ == "__main__":
    main()
