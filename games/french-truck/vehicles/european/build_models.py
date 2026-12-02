"""Five original cab-over tractors (sleeper + day cab each), built headless in Blender.

Run: <blender-python> build_models.py [name ...]   (writes europeo_<name>.glb next to this file)

PART LIST (every item is real geometry unless noted)
  Cab shell (per cab variant)   side silhouette lofted across the width, rounded corners and
                                A-pillar edges, raked windscreen zone, roof line, sun visor
  Glass / frames                curved windscreen + gasket, side windows + frames, bunk window,
                                door seams, door handle, wipers (2 arms + blades)
  Cab extras (per cab)          roof lamp bar / marker lights, roof deflector (day cab), side
                                air deflectors, mirrors (arm + head) or camera stalks, steps
  Face (shared)                 grille (class specific), badge relief, head-lamp clusters with
                                LED strip, indicators, fog lamps, bumper + plate recess
  Chassis (shared)              rails, fifth wheel, cross members, fuel tanks + straps,
                                side skirt, wheel-arch flares + plastic lips, rear fenders,
                                mud flaps, rear lamp units (brake/indicator/reverse), markers
Classes (generic, no marque): v8 = tall upright "flagship" cab with big barred grille and roof
  lamp bar; tall = very tall flat-face long cab with fine slats down to the bumper; nordic =
  sculpted sloped upper front with notched lamps and integrated visor; wide = full-width
  fine-slat grille, camera stalks, aero skirts; angular = trapezoid grille with an Andean
  stepped-cross motif, big visor, black lower bumper.
Budget asserted at build: <= 28000 triangles, <= 14 materials per GLB.
"""
from math import cos, radians, sin, sqrt
from pathlib import Path
import sys

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from detail_kit import Kit, arch_ring, extruded_shell, lerp

W = 1.25            # half width of the cab
FLOOR = 1.10        # cab floor / sill height
TRI_LIMIT, MAT_LIMIT = 28000, 14
DAY_ROOF, DAY_WS_TOP = 3.08, 2.95
TAPER = .03          # cab narrows towards the roof (tumblehome)


def sx(z):
    """Half width of the cab side wall at height z."""
    return W*(1-TAPER*max(0.0, min(1.0, (z-FLOOR)/2.8)))

# Positions use Blender +Y forward. The fifth wheel stays at (0, 0, 1.14).
# rake = horizontal set-back of the windscreen top; tip = visor overhang beyond it.
MODELS = {
    "kronos": {   # signal red, V8-flagship class (old id keeps its axle data)
        "cls": "v8", "paint": (.50, .012, .010), "axle": 3.25, "rear_axle": -.50, "nose": 4.57,
        "length": 2.30, "roof": 3.90, "edge": .22, "mirror": "physical",
        "face_y": 4.41, "ws": (2.05, 3.05), "rake": .21, "tip": .14, "slope": .20,
    },
    "aether": {   # pearl white, very tall flat-face long cab
        "cls": "tall", "paint": (.72, .73, .70), "axle": 3.35, "rear_axle": -.55, "nose": 4.63,
        "length": 2.50, "roof": 3.98, "edge": .18, "mirror": "physical",
        "face_y": 4.51, "ws": (2.10, 3.20), "rake": .10, "tip": .09, "slope": .08,
    },
    "boreal": {   # sage green, sculpted class with notched lamps
        "cls": "nordic", "paint": (.10, .17, .115), "axle": 3.25, "rear_axle": -.50, "nose": 4.50,
        "length": 2.30, "roof": 3.92, "edge": .24, "mirror": "physical",
        "face_y": 4.34, "ws": (2.05, 3.05), "rake": .26, "tip": .20, "slope": .42,
    },
    "valen": {    # graphite, wide fine-slat grille and camera stalks
        "cls": "wide", "paint": (.045, .048, .054), "axle": 3.25, "rear_axle": -.50, "nose": 4.53,
        "length": 2.30, "roof": 3.93, "edge": .23, "mirror": "camera",
        "face_y": 4.37, "ws": (2.05, 3.05), "rake": .20, "tip": .10, "slope": .26,
    },
    "bolivia": {  # deep blue, angular trapezoid-grille class (catalogue tk_bolivia_europeo)
        "cls": "angular", "paint": (.010, .035, .15), "axle": 3.25, "rear_axle": -.45, "nose": 4.55,
        "length": 2.30, "roof": 3.88, "edge": .10, "mirror": "physical",
        "face_y": 4.39, "ws": (2.05, 3.05), "rake": .22, "tip": 0.0, "slope": .16,
    },
}


def derive(s):
    """Fill windscreen line, cab rear and upper silhouette from the compact parameters."""
    fy = s["face_y"]
    s["rear_cab"] = round(fy-s["length"], 3)
    s["ws_b"] = (fy, s["ws"][0])
    wt = fy-s["rake"]
    s["ws_t"] = (wt, s["ws"][1])
    z0, roof, tip = s["ws"][1], s["roof"], s["tip"]
    s["visor"] = tip
    if tip:      # integrated sun visor, then a sloped roof front with a ~0.15 m edge radius
        s["upper"] = [(wt, z0, .03), (wt+tip, z0+.07, .04), (wt+tip-.02, z0+.30, .10),
                      (wt-s["slope"], roof, .15), (3.0, roof+.02, .30), (None, roof-.02, .24)]
    else:        # separate (angular) visor is added in roof_gear
        s["upper"] = [(wt, z0, .03), (wt-s["slope"], roof, .08), (2.9, roof, .05), (None, roof-.02, .04)]
    return s


for _spec in MODELS.values():
    derive(_spec)


# ------------------------------------------------------------------ helpers
def face_y(s, x):
    """y of the lower cab face at lateral position x (it recedes on the rounded corners)."""
    u = abs(x)-(W-s["edge"])
    return s["face_y"]-(s["edge"]-sqrt(max(s["edge"]**2-u*u, 0)) if u > 0 else 0)


def ws_y(s, z):
    (y0, z0), (y1, z1) = s["ws_b"], s["ws_t"]
    return y0+(y1-y0)*(z-z0)/(z1-z0)


def cab_rear(s, sleeper):
    return s["rear_cab"] if sleeper else 2.93


def cab_outline(s, sleeper):
    rear = cab_rear(s, sleeper)
    fy, wbz = s["face_y"], s["ws_b"][1]
    sharp = s["cls"] == "angular"
    pts = [(rear, FLOOR, .05), (3.95, FLOOR, .04), (3.95, .62, .04), (fy, .62, .04 if sharp else .06),
           (fy, wbz, .04 if sharp else .10)]
    if sleeper:
        up = list(s["upper"])
        up[-1] = (rear, up[-1][1], up[-1][2])
        pts += up
    else:
        wy = ws_y(s, DAY_WS_TOP)
        if s["visor"]:
            v = s["visor"]
            pts += [(wy, DAY_WS_TOP, .03), (wy+v, DAY_WS_TOP+.04, .04), (wy+v-.02, DAY_ROOF-.03, .08)]
        else:
            pts += [(wy, DAY_WS_TOP, .03), (wy-.12, DAY_ROOF, .08)]
        pts.append((rear, DAY_ROOF, .04 if sharp else .10))
    return pts


def roof_z(s, sleeper, y):
    if sleeper:
        first = 3 if s["tip"] else 1
        pts = sorted([(p[0], p[1]) for p in s["upper"][first:] if p[0] is not None]+[(s["rear_cab"], s["upper"][-1][1])])
    else:
        pts = [(2.93, DAY_ROOF), (ws_y(s, DAY_WS_TOP)-.22, DAY_ROOF), (ws_y(s, DAY_WS_TOP), DAY_WS_TOP)]
    for (y0, z0), (y1, z1) in zip(pts, pts[1:]):
        if y0 <= y <= y1:
            return lerp(z0, z1, (y-y0)/max(y1-y0, 1e-6))
    return pts[-1][1] if y > pts[-1][0] else pts[0][1]


def hexagon(cx, y, cz, radius):
    return [(cx+radius*cos(radians(60*i+30)), y, cz+radius*sin(radians(60*i+30))) for i in range(6)]


# --------------------------------------------------------------------- cab
def build_cab(kit, s, sleeper):
    rear = cab_rear(s, sleeper)
    extruded_shell(kit, cab_outline(s, sleeper), W, s["edge"], "Paint", taper=TAPER)
    windscreen(kit, s, sleeper)
    side_glass(kit, s, sleeper, rear)
    roof_gear(kit, s, sleeper, rear)
    mirrors(kit, s, sleeper)
    top = 3.70 if sleeper else 2.95
    sill_from = 2.58 if sleeper else rear
    sill_len = s["face_y"]-.18-sill_from
    for side in (-1, 1):
        # side air deflector plate at the rear corner of the cab
        x = side*(sx(3.0)-.03)
        kit.prism([(x, rear+.05, 2.15), (x, rear-.40, 2.45), (x, rear-.40, top-.45), (x, rear+.05, top-.20)],
                  (side*.035, 0, 0), "Paint")
        # dark plastic sill cladding + step-in contour under the door
        kit.box((side*(sx(1.3)+.004), sill_from+sill_len/2, 1.31), (.016, sill_len, .40), "Dark", .006)
        kit.box((side*(sx(1.1)+.012), sill_from+sill_len/2, FLOOR+.03), (.03, sill_len, .06), "Dark", .01)
        # rear wall: vertical grab bar and horizontal rib
        kit.cyl((side*1.02, rear-.045, 2.10), .018, 1.20, "Chrome", segments=8)
    kit.box((0, rear-.012, 2.0), (2.1, .03, .07), "Paint", .015)
    kit.box((0, rear-.01, 1.45), (1.6, .03, .30), "Dark", .02)
    steps(kit, s, sleeper)


def wrap_inset(s, x, z):
    """How far the cab face recedes at lateral x (rounded vertical corners)."""
    e = s["edge"]
    u = abs(x)-(sx(z)-e)
    return e-sqrt(max(e*e-u*u, 0)) if u > 0 else 0.0


def windscreen(kit, s, sleeper):
    (yb, zb), (yt, zt) = s["ws_b"], s["ws_t"]
    ztop = zt if sleeper else DAY_WS_TOP
    length = ((yt-yb)**2+(zt-zb)**2)**.5
    ny, nz = (zt-zb)/length, -(yt-yb)/length          # outward normal (forward, up)
    for pillar, off, mat, grow in ((.085, .006, "Dark", .02), (.095, .014, "Glass", 0)):
        grid = []
        for i in range(17):
            row = []
            for j in range(5):
                z = lerp(zb+.04-grow, ztop-.04+grow, j/4)
                xh = sx(z)-pillar+grow
                x = lerp(-xh, xh, i/16)
                d = off-wrap_inset(s, x, z)
                row.append((x, ws_y(s, z)+d*ny, z+d*nz))
            grid.append(row)
        kit.sheet(grid, mat, (0, 1, .2))
    for x0, x1 in ((-.62, -.06), (.12, .68)):        # wiper arms + blades
        z0, z1 = zb+.09, zb+.78
        a = (x0, ws_y(s, z0)+.03, z0+.012)
        b = (x1, ws_y(s, z1)+.035, z1+.01)
        kit.tube_path([a, b], .011, "Dark", 6)
        kit.tube_path([tuple(lerp(a[k], b[k], .2) for k in range(3)),
                       tuple(lerp(a[k], b[k], .92) for k in range(3))], .016, "Dark", 6)
    kit.box((0, ws_y(s, zb-.03)+.035, zb-.03), (1.9, .10, .07), "Dark", .02, rot=(-12, 0, 0))   # scuttle


def side_glass(kit, s, sleeper, rear):
    door_rear = 2.62 if sleeper else rear
    door_front = s["ws_b"][0]-.40
    ztop = 3.12 if sleeper else DAY_WS_TOP
    zbot = 2.12
    for side in (-1, 1):
        gr = door_rear+(.14 if sleeper else .10)
        # large door window; belt line dips towards the front lower corner
        outline = [(gr, zbot), (door_front-.40, zbot), (door_front-.06, zbot-.22), (door_front-.12, ztop), (gr, ztop)]
        frame = [(y+(-.04 if y == gr else .0), z+(.04 if z == ztop else (-.04 if z == zbot or z == zbot-.22 else 0))) for y, z in outline]
        kit.prism([(side*(sx(z)+.002), y, z) for y, z in frame], (side*.010, 0, 0), "Dark")
        kit.prism([(side*(sx(z)+.002), y, z) for y, z in outline], (side*.016, 0, 0), "Glass")
        # small quarter window ahead of the door line
        quarter = [(door_front+.02, zbot-.15), (door_front+.15, zbot-.05), (door_front+.15, ztop-.35), (door_front+.01, ztop-.25)]
        kit.prism([(side*(sx(z)+.002), y, z) for y, z in quarter], (side*.014, 0, 0), "Glass")
        for y in ((door_rear, door_front) if sleeper else (door_front,)):
            kit.box((side*(sx(2.1)+.004), y, (1.17+ztop+.07)/2), (.010, .012, ztop-1.1), "Dark")
        mid, span = (door_rear+door_front)/2, door_front-door_rear
        kit.box((side*(sx(1.2)+.004), mid, 1.17), (.010, span, .014), "Dark")
        kit.box((side*(sx(ztop)+.004), mid, ztop+.07), (.010, span-.1, .014), "Dark")
        kit.box((side*(sx(2.0)+.018), door_rear+.17, 1.85), (.03, .17, .035),
                "Chrome" if s["cls"] in ("v8", "wide") else "Dark", .008)
        if sleeper and door_rear-rear > .45:           # bunk window behind the door
            kit.prism([(side*(sx(z)+.002), y, z) for y, z in ((rear+.14, 2.5), (door_rear-.12, 2.5),
                                                              (door_rear-.12, 3.10), (rear+.14, 3.10))], (side*.012, 0, 0), "Glass")
        for y in (door_rear+.05, door_front-.06):      # cab-side marker lights
            kit.box((side*(sx(1.6)+.012), y, 1.62), (.028, .10, .045), "AmberLens", .006)
    if not sleeper:                                   # rear window of the day cab
        kit.box((0, rear-.012, 2.45), (1.30, .02, .45), "Glass", .02)


def roof_gear(kit, s, sleeper, rear):
    cls = s["cls"]
    yb = s["upper"][3 if s["tip"] else 1][0]-.05 if sleeper else ws_y(s, DAY_WS_TOP)-.15
    zr = roof_z(s, sleeper, yb)
    if cls == "v8":
        vy = (s["ws_t"][0] if sleeper else ws_y(s, DAY_WS_TOP))+s["tip"]
        vz = (s["ws_t"][1] if sleeper else DAY_WS_TOP)+.07
        kit.box((0, vy+.005, vz+.035), (2.18, .025, .035), "Chrome", .01)               # chrome visor edge
        kit.box((0, yb, zr+.045), (1.42, .13, .09), "Dark", .02)            # lamp bar housing
        for i in range(5):
            x = lerp(-.52, .52, i/4)
            kit.cyl((x, yb+.075, zr+.055), .052, .05, "LampLens", axis="y", segments=12)
            kit.cyl((x, yb+.062, zr+.055), .064, .04, "Dark", axis="y", segments=12)
        for side in (-1, 1):
            kit.box((side*.84, yb+.03, zr+.05), (.07, .09, .07), "AmberLens", .01)
            kit.cyl((side*.22, yb-.55, zr+.075), .035, .38, "Chrome", axis="y", segments=10, radius2=.06)  # horns
    elif cls == "tall":
        for side in (-1, 1):
            kit.box((side*1.10, yb+.02, zr+.04), (.10, .10, .07), "AmberLens", .01)
        kit.box((0, yb, zr+.03), (.90, .10, .06), "Dark", .015)
    elif cls == "angular":                           # large sun visor + marker lamps
        vy = s["ws_t"][0]+.12 if sleeper else ws_y(s, DAY_WS_TOP)+.14
        vz = (s["ws_t"][1] if sleeper else DAY_WS_TOP)+.10
        kit.box((0, vy, vz), (2.42, .46, .11), "Paint", .018, rot=(-13, 0, 0))
        kit.box((0, vy+.215, vz-.045), (2.30, .03, .04), "Dark", .008, rot=(-13, 0, 0))
        for x in (-.85, -.43, 0, .43, .85):
            kit.box((x, vy+.19, vz+.01), (.10, .04, .045), "AmberLens", .008, rot=(-13, 0, 0))
    elif cls == "wide":
        kit.box((0, yb-.2, zr+.02), (.9, .55, .04), "Dark", .02)                # smooth roof hatch
        for side in (-1, 1):
            kit.box((side*1.0, yb+.02, zr+.03), (.09, .09, .05), "AmberLens", .01)
    elif sleeper:                                   # nordic: integrated visor carries a marker strip
        vy, vz = s["upper"][2][0], s["upper"][2][1]
        for x in (-.7, -.35, 0, .35, .7):
            kit.box((x, vy+.02, vz-.06), (.09, .03, .035), "AmberLens", .006)
    if sleeper and cls != "wide":                   # roof hatch
        kit.box((0, rear+.75, roof_z(s, True, rear+.75)+.015), (.75, .60, .035), "Dark", .015)
    if not sleeper:                                 # roof air deflector, rising rearwards
        yf = ws_y(s, DAY_WS_TOP)-.28
        pts = [(yf, DAY_ROOF), (yf-.80, DAY_ROOF), (yf-.80, 3.90), (yf-.15, 3.58)]
        kit.prism([(-1.08, y, z) for y, z in pts], (2.16, 0, 0), "Paint")
    else:                                           # low spoiler lip at the roof rear edge
        kit.box((0, rear+.14, roof_z(s, True, rear+.14)+.02), (2.0, .20, .05), "Paint", .018, rot=(5, 0, 0))


def mirrors(kit, s, sleeper):
    zt = 3.0 if sleeper else 2.98
    yb = s["ws_b"][0]-.38
    for side in (-1, 1):
        if s["mirror"] == "camera":                  # thin black stalk + small camera pod
            kit.tube_path([(side*1.23, yb+.14, zt), (side*1.40, yb+.10, zt+.02), (side*1.60, yb+.02, zt+.01)],
                          .016, "Dark", 8)
            kit.box((side*1.64, yb, zt+.005), (.10, .15, .055), "Dark", .02)
            kit.box((side*1.66, yb-.065, zt+.005), (.03, .02, .03), "Glass", .004)
        else:
            kit.tube_path([(side*1.23, yb+.12, zt-.05), (side*1.36, yb+.06, zt-.18), (side*1.46, yb, zt-.30)],
                          .018, "Dark", 8)
            kit.tube_path([(side*1.24, yb+.12, zt-.55), (side*1.36, yb+.07, zt-.42)], .015, "Dark", 8)
            kit.box((side*1.52, yb-.02, zt-.34), (.11, .17, .44), "Dark", .03)
            kit.box((side*1.525, yb-.108, zt-.34), (.085, .02, .38), "Glass", .01)
            kit.box((side*1.50, yb-.01, zt-.72), (.10, .13, .15), "Dark", .025)
            kit.box((side*1.505, yb-.078, zt-.72), (.075, .02, .115), "Glass", .008)


def steps(kit, s, sleeper):
    y = 2.40 if sleeper else 2.64
    length = .44 if sleeper else .30
    for side in (-1, 1):
        kit.box((side*1.235, y, .80), (.11, length+.06, .62), "Dark", .03)
        for z in (.58, .77, .955):
            kit.box((side*1.31, y, z), (.115, length, .04), "Aluminium", .01)
            kit.box((side*1.31, y, z+.022), (.095, length-.06, .012), "Steel")
            # Transverse grip strips on the metal tread.
            for dy in (-.10, 0, .10):
                kit.box((side*1.31, y+dy, z+.03), (.085, .018, .01), "Aluminium")


# -------------------------------------------------------------------- face
def face_common(kit, s):
    nose, fy, cls = s["nose"], s["face_y"], s["cls"]
    if cls == "angular":
        kit.box((0, nose-.09, .66), (2.46, .30, .42), "Dark", .035)           # black lower section
        kit.box((0, nose-.03, .50), (1.4, .16, .10), "Dark", .02, rot=(-18, 0, 0))
    else:
        kit.box((0, nose-.08, .60), (2.42, .26, .30), "Dark" if cls == "angular" else "Paint", .045)
        kit.box((0, nose-.05, .50), (2.30, .20, .09), "Dark", .03)
    kit.box((0, nose+.052, .625), (.56, .02, .125), "Steel", .008)           # plate recess
    kit.box((0, nose+.045, .83), (.60, .03, .045), "Dark", .01)
    for side in (-1, 1):
        kit.cyl((side*.74, nose+.02, .72), .062, .06, "head", axis="y", segments=12)    # fog lamps
        kit.cyl((side*.74, nose-.01, .72), .078, .05, "Dark", axis="y", segments=12)
        kit.box((side*1.10, nose+.03, .60), (.18, .06, .07), "marker", .01)             # front marker
    kit.box((0, fy-.30, .82), (2.30, .22, .20), "Steel", .02)                            # crash beam


def head_cluster(kit, s, side, x, z, size, motif):
    """Corner head-lamp group: housing, clear lens (plain or notched), DRL strip, wrap-around, indicator."""
    fy = face_y(s, x)
    w, h = size
    sig = "left" if side < 0 else "right"
    kit.box((side*x, fy+.01, z), (w+.05, .06, h+.05), "Dark", .03)
    if motif == "notch":
        pts = [(.0, .0), (w, .0), (w, h), (w*.52, h*.78), (w*.52, h*.45), (.0, h*.45)]
        left = x-w/2
        kit.prism([(side*(left+px), fy+.035, z-h/2+pz) for px, pz in pts], (0, .03, 0), "head")
        kit.box((side*x, fy+.04, z+h/2+.012), (w*.95, .022, .022), "head", .005)
        kit.box((side*(left+w*.76), fy+.04, z-h*.16), (.015, .022, h*.6), "head", .004)
    else:
        kit.box((side*x, fy+.04, z-h*.08), (w*.94, .03, h*.60), "head", .014)
        kit.box((side*x, fy+.04, z+h*.34), (w*.97, .03, .035), "head", .008)          # DRL strip
    # wrap-around lens on the rounded corner
    kit.box((side*(x+w/2+.025), fy-.035, z-h*.05), (.12, .028, h*.75), "head", .01, rot=(0, 0, -side*42))
    kit.box((side*(x-w*.05), fy+.04, z-h*.43), (w*.4, .028, .035), sig, .006)


def face_class(kit, s):
    cls, fy = s["cls"], s["face_y"]
    f = fy+.012          # grille plane: flush with the paint shell (<= 0.04 m relief)
    if cls == "v8":
        z0, z1, hw = .96, 1.95, .74
        mid = (z0+z1)/2
        kit.box((0, f, mid), (2*hw+.10, .024, z1-z0+.08), "Chrome", .01)
        kit.box((0, f+.006, mid), (2*hw, .024, z1-z0-.02), "Dark", .008)
        for i in range(5):
            z = lerp(z0+.10, z1-.10, i/4)
            kit.box((0, f+.016, z), (2*hw-.04, .026, .09), "Steel", .02)
            kit.box((0, f+.03, z+.032), (2*hw-.08, .012, .016), "Chrome", .004)
        kit.prism(hexagon(0, f+.012, z1-.15, .08), (0, .026, 0), "Chrome")
        for side in (-1, 1):
            head_cluster(kit, s, side, 1.03, 1.12, (.44, .36), "plain")
    elif cls == "tall":
        z0, z1, hw = .72, 2.00, .85
        mid = (z0+z1)/2
        kit.box((0, f, mid), (2*hw+.08, .02, z1-z0+.06), "Steel", .01)
        kit.box((0, f+.006, mid), (2*hw, .02, z1-z0), "Dark")
        for i in range(21):
            kit.box((0, f+.018, lerp(z0+.06, z1-.06, i/20)), (2*hw-.05, .02, .026), "Steel", .006)
        kit.box((0, f+.026, mid), (.035, .014, z1-z0-.08), "Steel")
        kit.box((0, f+.03, z1-.12), (.30, .016, .06), "Chrome", .02)                    # plain pill badge
        for side in (-1, 1):
            head_cluster(kit, s, side, 1.04, 1.28, (.42, .50), "plain")
            kit.box((side*1.19, fy-.03, 1.62), (.03, .03, .45), "head", .008)           # DRL edge
    elif cls == "nordic":
        z0, z1, hw = .98, 1.95, .84
        mid = (z0+z1)/2
        kit.box((0, f, mid), (2*hw+.08, .022, z1-z0+.06), "Steel", .012)
        kit.box((0, f+.006, mid), (2*hw, .022, z1-z0-.01), "Dark", .01)
        for i in range(4):
            kit.box((0, f+.02, lerp(z0+.14, z1-.14, i/3)), (2*hw-.06, .026, .13), "Steel", .03)
        kit.box((0, f+.03, z1-.02), (.34, .016, .04), "Chrome", .015)
        for side in (-1, 1):
            head_cluster(kit, s, side, 1.05, 1.52, (.36, .46), "notch")
            head_cluster(kit, s, side, .98, .86, (.30, .14), "plain")
    elif cls == "wide":
        z0, z1, hw = .98, 1.94, .99
        mid = (z0+z1)/2
        kit.box((0, f, mid), (2*hw+.06, .02, z1-z0+.05), "Dark", .02)
        for i in range(9):
            kit.box((0, f+.016, lerp(z0+.06, z1-.06, i/8)), (2*hw-.05, .022, .03), "Chrome", .007)
        kit.box((0, f+.03, z1-.02), (.22, .014, .035), "Aluminium", .01)
        for side in (-1, 1):
            head_cluster(kit, s, side, 1.10, 1.50, (.30, .62), "plain")
            head_cluster(kit, s, side, 1.02, .90, (.34, .15), "plain")
    else:   # angular: trapezoid grille with a stepped-cross relief
        z0, z1, top, bot = .96, 1.95, .90, .62

        def trap(inset, y):
            return [(-(bot-inset), y, z0+inset), (bot-inset, y, z0+inset),
                    (top-inset, y, z1-inset), (-(top-inset), y, z1-inset)]
        kit.prism(trap(-.05, f), (0, .02, 0), "Dark")
        kit.prism(trap(0, f+.012), (0, .016, 0), "Steel")
        for i in range(5):
            t = (i+1)/6
            kit.box((0, f+.034, lerp(z0, z1, t)), (2*(lerp(bot, top, t)-.07), .014, .05), "Dark", .006)
        cz = (z0+z1)/2+.02
        kit.box((0, f+.034, cz), (.34, .02, .10), "Chrome", .006)
        kit.box((0, f+.034, cz), (.10, .02, .34), "Chrome", .006)
        kit.box((0, f+.034, cz), (.22, .02, .22), "Chrome", .006)
        kit.box((0, f+.046, cz), (.09, .012, .09), "Dark")
        for side in (-1, 1):
            x0 = 1.18
            kit.prism([(side*.93, fy+.005, 1.05), (side*x0, fy+.005, 1.05), (side*x0, fy+.005, 1.62),
                       (side*.93, fy+.005, 1.45)], (0, .05, 0), "Dark")
            kit.prism([(side*.96, fy+.055, 1.12), (side*(x0-.04), fy+.055, 1.12), (side*(x0-.04), fy+.055, 1.56),
                       (side*.96, fy+.055, 1.40)], (0, .025, 0), "head")
            kit.box((side*(x0-.03), fy+.06, 1.58), (.035, .025, .14), "head", .005)
            kit.box((side*1.07, fy+.06, 1.02), (.22, .02, .03), "left" if side < 0 else "right", .005)
            kit.box((side*(x0+.02), fy-.04, 1.30), (.12, .028, .45), "head", .008, rot=(0, 0, -side*40))
            kit.box((side*1.02, fy+.02, .86), (.30, .05, .14), "Dark", .02)


# ----------------------------------------------------------------- chassis
def rear_unit(kit, s):
    rear = s["rear_axle"]
    for side in (-1, 1):
        arch_ring(kit, side, rear, .62, 1.25, "Dark", lip=.07)
        kit.box((side*.93, rear-.64, .54), (.70, .05, .38), "Dark", .02)         # mud flap
        kit.box((side*.93, rear-.668, .40), (.46, .012, .035), "Steel")
        kit.box((side*.93, rear-.34, 1.14), (.62, .50, .05), "Dark", .02)        # fender top
    ys = rear-.845
    for side, signal in ((-1, "left"), (1, "right")):
        kit.box((side*.85, ys, .674), (.20, .063, .112), "brake", .009)
        kit.box((side*1.03, ys, .674), (.112, .063, .112), signal, .009)
        kit.box((side*.67, ys, .674), (.112, .063, .112), "reverse", .009)
        kit.box((side*.85, ys+.02, .674), (.50, .03, .15), "Dark", .01)
        kit.box((side*1.21, rear-.30, .70), (.03, .10, .04), "marker", .006)
        kit.box((side*1.21, rear-.60, .88), (.03, .10, .04), "marker", .006)
    kit.box((0, rear-.77, .67), (2.20, .14, .24), "Steel", .025)


def build_chassis(kit, s):
    axle = s["axle"]
    for side in (-1, 1):
        kit.box((side*.40, 1.38, .80), (.16, 5.36, .25), "Steel", .016)
        kit.box((side*.59, .87, 1.00), (.32, .67, .061), "Aluminium", .012)
        kit.cyl((side*1.10, 1.30, .73), .30, 1.40, "Aluminium", axis="y", segments=18)    # fuel tank
        for y in (.80, 1.80):
            kit.cyl((side*1.10, y, .73), .31, .05, "Steel", axis="y", segments=18)
        kit.box((side*1.10, 1.30, 1.04), (.18, .20, .05), "Chrome", .01)
        arch_ring(kit, side, axle, .82, 1.30, "Dark", lip=.09)
        kit.box((side*1.17, 2.15, .60), (.05, .20, .30), "Paint", .015)                   # skirt end cap
        if s["cls"] == "wide":                                                             # aero side skirt
            kit.box((side*1.255, 1.30, .86), (.04, 1.50, .38), "Paint", .02)
            kit.box((side*1.255, 1.30, .66), (.045, 1.48, .03), "Aluminium", .008)
        for y in (.63, 1.28, 1.84):
            kit.box((side*1.239, y, .50), (.031, .127, .041), "marker", .007)
    kit.box((0, 0, .995), (1.04, .87, .10), "Steel", .026)
    kit.cyl((0, 0, 1.097), .49, .086, "Steel", segments=30)
    for side in (-1, 1):
        kit.box((side*.36, -.18, 1.097), (.19, .44, .084), "Dark", .014)
    kit.box((0, -.17, 1.14), (.20, .30, .05), "Dark", .01)
    rear_unit(kit, s)
    face_common(kit, s)
    face_class(kit, s)


# -------------------------------------------------------------------- main
def build(name, s, output):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    kit = Kit(s["paint"])
    kit.group = "Carroceria"
    build_chassis(kit, s)
    for sleeper, group in ((True, "CabinaDormitorio"), (False, "CabinaCorta")):
        kit.group = group
        build_cab(kit, s, sleeper)
    tris, mats = kit.export(output / f"europeo_{name}.glb")
    print(f"{name}: sleeper roof {s['roof']:.2f} m, windscreen z {s['ws_b'][1]:.2f}-{s['ws_t'][1]:.2f}, "
          f"rake {s['rake']/(s['ws_t'][1]-s['ws_b'][1]):.2f} ({__import__('math').degrees(__import__('math').atan2(s['rake'], s['ws_t'][1]-s['ws_b'][1])):.0f} deg), "
          f"sleeper length {s['face_y']-s['rear_cab']:.2f} m, day roof {DAY_ROOF:.2f} m")
    total, count = sum(tris.values()), len(set(mats))
    assert total <= TRI_LIMIT and count <= MAT_LIMIT, (name, total, count)
    print(f"{name}: tris={total} materials={count} groups={tris}")


def main():
    output = Path(__file__).resolve().parent
    only = [a for a in sys.argv[1:] if a in MODELS]
    for name, spec in MODELS.items():
        if not only or name in only:
            build(name, spec, output)


if __name__ == "__main__":
    main()
