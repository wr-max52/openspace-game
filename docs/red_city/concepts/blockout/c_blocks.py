"""Paint the red city: one mock-up a block type. Left: the plot's bare boxes (not the game today: see ../today). Right: the same plot, painted.

Every painted building is its plain box plus chunks from rc.py, picked by a seed, so the plot and the shape stay put.
"""
import random
from rc import *

PAVE = dict(pat="cobble", c2="#763a2c", ps=6)


def heads(s, xl, xr, y, z, a="the boxes: plot and shape stay", b="painted"):
    label(s, xl, y, z, a, c="#ffd0a0", px=0.012)
    label(s, xr, y, z, b, c="#ffffff", px=0.02)


def plain_windows(f, u0, u1, y0, y1, rng, share=0.45, du=2.4, dy=3.2, w=0.9, h=0.6):
    """What a block has today: a lit rectangle here and there."""
    y = y0
    while y < y1:
        u = u0
        while u < u1:
            if rng.random() < share:
                f.box(u, y, w, h, 0.03, LIT, e=1.4)
            u += du
        y += dy


# ====================================================================== 1. rows of homes (the quarters)
def home(s, x0, x1, zf, d, h, col, v, rng, side="s"):
    """One painted home on its lot. v picks the variant; the box is the one the lot has today."""
    sg = 1 if side == "s" else -1          # which way the front looks
    w = x1 - x0
    zc = zf - sg * d / 2
    f = Face(s, x0 if sg > 0 else x1, zf, side)
    cx = (x0 + x1) / 2
    if v == "yard":                        # an empty lot: a walled yard, a gate, a tree, a stair to the neighbour's roof
        s.box(cx, 0, zf - sg * 0.15, w, 2.0, 0.3, col)
        door(f, w / 2, "double", c=PLASTER["slate"], lamp=False)
        s.ball(cx + 1, 1.2, zc, 2.6, "#4f7a3a"); s.cyl(cx + 1, 0, zc, 0.3, 1.6, TIMBER)
        bench(Face(s, x0, zc, "s"), 1.5)
        return
    s.box(cx, 0, zc, w, h, d, col)
    dado(f, 0.05, w - 0.05, 0.9)
    quoins(f, 0.2, h); quoins(f, w - 0.2, h)
    if v == "shop":                        # the corner shop: an open front, the stall's keeper behind a counter inside
        s.box(cx, 0.02, zf - sg * 1.6, w - 0.8, 2.6, 3.0, "#1c1412")           # the room, dark
        f.box(w / 2, 2.6, w - 0.4, 0.3, 0.12, TIMBER)
        counter(f, w / 2, -1.2, w=w - 2.4)
        shelves(f, w / 2, w=w - 1.6, out=-2.9)
        keeper(f, w / 2, -2.0)
        f.light(w / 2, 2.2, -1.4, e=2.2)
        awning(f, w / 2, 3.0, w=w - 0.4, depth=1.6, c=CLOTH[rng.randrange(6)], posts=True)
        sign(f, w / 2, 3.3, w=w * 0.5, c=rng.choice([AMBER, YEL, CYAN]))
        crates(f, 0.8, out=0.7)
    else:
        du = rng.choice([1.3, w - 1.3])
        door(f, du, rng.choice(["plank", "arch", "double"]), c=rng.choice([TIMBER, PLASTER["slate"], PLASTER["red"], "#3f6a5a"]))
        wu = w - du
        window(f, wu, 1.1, rng.choice(["shutter", "grille", "bay"]), c=rng.choice([TIMBER, "#3f6a5a", PLASTER["slate"]]), lit=rng.random() < 0.5)
        if h > 4.2:
            window(f, du, 3.6, "shutter", lit=True)
            if v == "balcony":
                balcony(f, wu, 3.4, w=2.0, cloth=CLOTH[rng.randrange(6)])
            else:
                window(f, wu, 3.6, "shutter")
        if rng.random() < 0.5:
            planter(f, wu, out=0.45)
        if rng.random() < 0.4:
            pipe(f, w - 0.5, 0, h)
    band(f, 0, w, h - 0.3, 0.3, STONE2)
    if v == "tile":
        tile_roof(s, cx, h, zc, w, d, ry=90)
    else:
        parapet(s, x0, min(zf, zf - sg * d), x1, max(zf, zf - sg * d), h, col)
        if v in ("roof", "balcony"):
            stair_hut(s, cx - 1.2, h, zc - sg * 1.0, PLASTER["sand"])
            (tank if rng.random() < 0.6 else dish)(s, cx + 1.6, h, zc + sg * 1.2)
        if v == "terrace":
            pergola(s, cx, h, zc + sg * 1.0, cloth=CLOTH[rng.randrange(6)])
            s.box(cx, h, zc - sg * (d / 2 - 1.2), w, 2.6, 2.4, col)             # the upper room at the back
            f2 = Face(s, x0 if sg > 0 else x1, zc - sg * (d / 2 - 2.4), side, y=h)
            door(f2, w / 2, "plank", step=False)


def rows():
    s = Scene("block_rows", env=RED_ENV)
    s.ground("#6e3226", **PAVE)
    rng = random.Random(7)
    cols = list(PLASTER.values())
    hs = [3.4, 5.6, 3.4, 4.6, 5.6, 3.4]
    # today: two rows back to back across a lane; a box, a band, a door on a third
    for row, (zf, side) in enumerate([(-2, "s"), (2, "n")]):
        for i in range(6):
            x0 = -40 + i * 6
            h = hs[(i + row * 2) % 6]
            zc = zf - 3 if side == "s" else zf + 3
            s.box(x0 + 3, 0, zc, 5.8, h, 6, PLASTER["terra"] if i % 2 else "#a8492a")
            s.box(x0 + 3, 0, zc, 5.86, 0.7, 6.06, "#8a3a22")
            if i % 3 == 0:
                Face(s, x0 if side == "s" else x0 + 6, zf, side).box(3, 0, 1.0, 2.1, 0.05, TIMBER2)
    # painted: the same lots
    kinds = [["roof", "balcony", "tile", "shop", "terrace", "yard"], ["terrace", "tile", "yard", "balcony", "roof", "shop"]]
    for row, (zf, side) in enumerate([(-2, "s"), (2, "n")]):
        for i in range(6):
            x0 = 4 + i * 6
            home(s, x0 + 0.1, x0 + 5.9, zf, 6, hs[(i + row * 2) % 6], cols[(i * 3 + row * 5) % 8], kinds[row][i], rng, side)
    for x in (10, 22, 31):
        washing(s, x, 3.6, -2, x + 1.5, 3.6, 2)
    for x in (7, 19, 28, 37):
        lamp(Face(s, x, -2, "s"), 0, 2.8)
    s.box(22, 0.01, 0, 36, 0.04, 3.6, "#5a4a44", pat="tile", c2="#4a3c38", ps=1.2)        # the lane's own flags
    heads(s, -22, 22, 9.5, -8)
    s.shot("ext", [47, 15, 6], [16, 1.0, -1], fov=46)
    s.shot("over", [22, 30, 24], [22, 1.5, -1], fov=44)
    s.shot("walk", [3.2, 1.75, 0.4], [30, 2.4, 0], fov=66, hide=["lbl"])


# ====================================================================== 2. a market square: stalls become shop houses
def shops():
    s = Scene("block_shops", env=RED_ENV)
    s.ground("#6e3226", **PAVE)
    rng = random.Random(3)
    # today: a blank block, three stalls out on the square
    s.box(-20, 0, -6, 24, 8, 8, PLASTER["terra"]); s.box(-20, 0, -6, 24.06, 0.8, 8.06, "#8a3a22")
    plain_windows(Face(s, -32, -2, "s"), 2, 23, 5.2, 6, rng, share=0.5)
    for i, c in enumerate(CLOTH[:3]):
        x = -27 + i * 7
        s.box(x, 0, 3, 3.6, 1.0, 1.1, TIMBER)
        for dx in (-1.7, 1.7):
            s.cyl(x + dx, 0, 3.6, 0.1, 2.6, TIMBER2)
        s.box(x, 2.6, 3.2, 4.2, 0.08, 2.4, c)
        s.person(x, 2.2, "#a05a3a")
    # painted: the block's ground floor is three open shops; the same three keepers stand inside
    x0 = 8
    s.box(x0 + 12, 4.0, -6, 24, 4.0, 8, PLASTER["ochre"])                         # the upper floor
    s.box(x0 + 12, 0, -9, 24, 4.0, 2, PLASTER["ochre"])                           # the back of the ground floor
    for x in (x0, x0 + 8, x0 + 16, x0 + 24):                                      # party walls
        s.box(x, 0, -5, 0.5, 4.0, 6, STONE, pat="brick", c2=MORTAR, ps=0.9)
    s.box(x0 + 12, 0.02, -5, 24, 0.1, 6, "#6a5a4c", pat="checker", c2="#8a7460", ps=1.2)
    f = Face(s, x0, -2, "s")
    band(f, 0, 24, 3.7, 0.4, TIMBER, t=0.2)
    wares = [("food", AMBER, CLOTH[0]), ("gear", CYAN, CLOTH[2]), ("cloth", PINK, CLOTH[1])]
    for i, (nm, sc, ac_) in enumerate(wares):
        u = 4 + i * 8
        counter(f, u + 0.8, -2.2, w=3.4)
        shelves(f, u, w=6.0, out=-5.9)
        keeper(f, u + 0.8, -3.2)
        f.light(u, 3.2, -2.5, e=2.4, rng=7)
        awning(f, u, 3.6, w=6.6, depth=2.0, c=ac_, posts=True)
        sign(f, u, 4.2, w=3.0, c=sc)
        crates(f, u - 2.6, out=0.5)
        label(s, x0 + u, 6.6, 1.0, nm + " shop: walk in", px=0.006)
        balcony(f, u - 1.6, 4.6, cloth=CLOTH[(i + 3) % 6]); window(f, u + 2.0, 5.2, "shutter", lit=i != 1)
    quoins(f, 0.25, 8); quoins(f, 23.75, 8)
    parapet(s, x0, -10, x0 + 24, -2, 8, PLASTER["ochre"])
    tank(s, x0 + 4, 8, -7); stair_hut(s, x0 + 12, 8, -7, PLASTER["sand"]); pergola(s, x0 + 19, 8, -6)
    s.box(x0 + 12, 0, 3, 3.6, 1.0, 1.1, TIMBER); s.box(x0 + 12, 2.6, 3.2, 4.2, 0.08, 2.4, CLOTH[4])   # one stall stays out front
    for dx in (-1.7, 1.7):
        s.cyl(x0 + 12 + dx, 0, 3.6, 0.1, 2.6, TIMBER2)
    for sx, c in ((x0 + 5, "#7a5a8a"), (x0 + 15, "#5a7a6a")):
        s.person(sx, 0.5, c)
    heads(s, -20, 20, 11.5, -6)
    s.shot("ext", [24, 10, 24], [20, 3.4, -4], fov=46)
    s.shot("walk", [x0 + 12.5, 1.75, 5.5], [x0 + 6, 2.0, -5], fov=65, hide=["lbl"])


# ====================================================================== 3. a speeder stall becomes a garage
def garage():
    s = Scene("block_garage", env=RED_ENV)
    s.ground("#6e3226", **PAVE)
    # today: a canopy, a counter, the seller and the line
    for dx in (-3, 3):
        for dz in (-2, 2):
            s.cyl(-18 + dx, 0, -4 + dz, 0.16, 3.2, NOIR3)
    s.box(-18, 3.2, -4, 7.2, 0.15, 5, RUST); s.box(-18, 0, -4.5, 3, 1.0, 0.9, TIMBER); s.person(-18, -5.3, "#a05a3a")
    for i in range(3):
        speeder(s, -24 + i * 6, 0.3, 3, ["#7a2a2a", "#3a5a7a", "#b08a3a"][i], ry=90)
    # painted: a garage on the same plot, the line still out front
    x, z, w, d, h = 18, -6, 16, 10, 5.5
    s.box(x, 0, z - d / 2 + 0.3, w, h, 0.6, RUST, pat="plate", c2="#5a3424", ps=3)                       # back
    for sx in (-1, 1):
        s.box(x + sx * (w / 2 - 0.3), 0, z, 0.6, h, d, RUST, pat="plate", c2="#5a3424", ps=3)
    s.box(x, h, z, w + 0.6, 0.35, d + 0.6, NOIR3)                                                        # roof
    s.box(x, 0.02, z, w, 0.08, d, "#3a3634", pat="plate", c2="#2a2624", ps=2)
    f = Face(s, x - w / 2, z + d / 2, "s")
    for u, wd in ((0.6, 1.2), (6.0, 0.8), (11.6, 0.8), (15.4, 1.2)):                                      # piers between the bays
        f.box(u, 0, wd, h, 0.6, RUST, out=-0.6, pat="plate", c2="#5a3424", ps=3)
    f.box(8, 4.0, 16, 1.5, 0.6, RUST, out=-0.6, pat="plate", c2="#5a3424", ps=3)
    f.box(8, 0, 16, 0.5, 0.08, YEL, out=-0.62, pat="stripes", c2="#1a1614", ps=0.25)                      # hazard foot
    f.box(8.8, 2.4, 4.8, 1.6, 0.08, TIN2, out=-0.3, pat="stripes", c2="#565c60", ps=0.18)                 # a shutter half down
    sign(f, 8, 4.3, w=7.0, h=0.9, c=AMBER)
    sign(f, 0.3, 2.6, w=0.9, h=2.2, c=CYAN, blade=True)
    # inside: a speeder on the lift, the bench, the tool wall, the seller at a desk
    s.box(x - 4.7, 0, z, 2.0, 0.9, 4.4, NOIR3); speeder(s, x - 4.7, 0.9, z, "#3a5a7a")
    s.box(x + 3.3, 0, z - 4.0, 5.0, 0.95, 0.9, TIMBER); shelves(Face(s, x + 0.8, z - 4.6, "s"), 2.5, w=5.0)
    s.box(x + 6.2, 0, z + 1.5, 1.0, 1.0, 2.4, TIMBER); s.person(x + 6.9, z + 1.5, "#a05a3a")
    s.light(x - 4.7, 4.6, z, c="#ffe0b0", e=3, rng=9); s.light(x + 3.3, 4.6, z - 1, c="#ffe0b0", e=3, rng=9)
    for i in range(2):                                                                                    # pumps
        s.box(x - 9.8, 0, z + 2 + i * 2.2, 0.7, 1.7, 0.7, PLASTER["red"]); s.box(x - 9.8, 1.2, z + 2.36 + i * 2.2, 0.4, 0.3, 0.02, CYAN, e=3)
    crates(Face(s, x + 8.6, z + 3, "s"), 0.4, out=0.5, n=5)
    for i in range(3):
        s.cyl(x + 9.6, i * 0.32, z - 1.5, 1.1, 0.3, "#1a1a1e")                                            # worn float rings
    tank(s, x - 5, h + 0.35, z - 2); dish(s, x + 5, h + 0.35, z - 2); mast(s, x + 7, h + 0.35, z - 3.5, c=AMBER)
    tin_roof(s, x + 10.2, 3.2, z, 3.6, 6, tilt=0)
    for dz in (-2.8, 2.8):
        s.cyl(x + 11.8, 0, z + dz, 0.12, 3.2, NOIR3)
    for i in range(3):
        speeder(s, 12 + i * 6, 0.3, 4.5, ["#7a2a2a", "#3a5a7a", "#b08a3a"][i], ry=90)
    label(s, 13.3, 7.6, z, "lift bay: walk in", px=0.006); label(s, 21, 7.6, z, "workshop + the seller", px=0.006)
    heads(s, -18, 18, 10.5, -8)
    s.shot("ext", [10, 9, 22], [18, 2.4, -5], fov=46)
    s.shot("walk", [15, 1.75, 6.5], [18.5, 2.0, -7], fov=70, hide=["lbl"])


# ====================================================================== 4. towers: a walkable ground floor
def tower_body(s, x, z, w, h, col, ledge, y0=0.0, bays=LIT, rng=None, step=4.0, taper=None):
    y, k = y0, 0
    while y < h:
        hh = min(step * 3, h - y)
        ww = w - (taper or 0) * k
        s.box(x, y, z, ww, hh, ww, col)
        s.box(x, y + hh - 0.3, z, ww + 0.5, 0.3, ww + 0.5, ledge)
        for side, (fx, fz) in (("s", (x - ww / 2, z + ww / 2)), ("e", (x + ww / 2, z + ww / 2))):
            f = Face(s, fx, fz, side, y=y)
            n = int(ww / 2.2)
            for i in range(n):
                u = (i + 0.5) * ww / n
                if rng is None or rng.random() < 0.8:
                    f.box(u, 0.8, 0.9, hh - 1.6, 0.04, bays, e=1.2 if (rng is None or rng.random() < 0.6) else None)
        y += hh
        k += 1
    return y


def towers():
    s = Scene("block_towers", env=DUSK_ENV)
    s.ground("#5a2a22", **PAVE)
    rng = random.Random(11)
    # today: a shaft that stands on the street like a wall
    top = tower_body(s, -30, 0, 9, 40, PLASTER["sand"], STONE2)
    s.cyl(-30, top, 0, 0.2, 5, NOIR3)
    # painted A, stone: an arcade round a two-storey open atrium, the lift core in the middle
    def foot(x, w, hh, pier, col, round_=False):
        for dx in (-1, 1):
            for dz in (-1, 1):
                if round_:
                    s.cyl(x + dx * (w / 2 - 0.6), 0, dz * (w / 2 - 0.6), 1.1, hh, pier)
                else:
                    s.box(x + dx * (w / 2 - 0.6), 0, dz * (w / 2 - 0.6), 1.2, hh, 1.2, pier, pat="brick", c2=MORTAR, ps=0.9)
        s.box(x, 0, -0.6, 2.6, hh, 2.6, col)                                                # the lift core
        s.box(x, 0, 0.72, 1.4, 2.2, 0.06, CYAN, e=1.6)
        s.box(x, 0.02, 0, w, 0.1, w, "#6a5a4c", pat="checker", c2="#8a7460", ps=1.5)
        s.light(x, hh - 0.8, 2.2, c="#ffd8a0", e=3, rng=10)
    foot(-10, 10, 7, STONE, STONE2)
    for dx in (-1, 1):
        s.box(-10 + dx * 2.6, 0, 4.4, 1.0, 7, 1.0, STONE, pat="brick", c2=MORTAR, ps=0.9)
    s.box(-10, 3.4, -2.7, 9, 0.25, 3.4, TIMBER); s.box(-10, 3.65, -1.0, 9, 0.9, 0.06, TIMBER2)      # mezzanine and its rail
    stairs(s, -14.4, 0, 0.5, 0, -3.2, 3.4, w=1.2, c=STONE2)
    counter(Face(s, -8.6, 2.0, "s"), 1.5, 0, w=2.2); s.person(-7.1, 1.3, "#a05a3a")                 # a kiosk keeper
    planter(Face(s, -13.5, 3.2, "s"), 0); bench(Face(s, -12, 3.6, "s"), 0)
    f = Face(s, -15, 5, "s")
    awning(f, 5, 6.4, w=6, depth=2.4, c=CLOTH[0]); sign(f, 5, 7.3, w=5, c=YEL)
    top = tower_body(s, -10, 0, 10, 46, PLASTER["sand"], STONE2, y0=7, rng=rng, taper=0.6)
    pergola(s, -10, top, 0, w=4, d=4); mast(s, -7.5, top, -2.5, h=5, c=YEL)
    for y in (19.2, 31.2):
        balcony(Face(s, -15 + (y - 7) / 12 * 0.3, 5 - (y - 7) / 12 * 0.3, "s"), 5, y, w=3)
    # painted B, noir: on stilts, a night market under it, a glass skirt and a neon crown
    foot(12, 11, 6, NOIR3, NOIR, round_=True)
    for i, c in enumerate([PINK, CYAN, YEL]):
        fx = 8.4 + i * 3.6
        s.box(fx, 0, 3.4, 2.2, 0.95, 0.8, NOIR3); s.box(fx, 2.3, 3.6, 2.6, 0.06, 1.6, c, e=0.8); s.person(fx, 2.7, "#6a4a6a")
        for dx in (-1.1, 1.1):
            s.cyl(fx + dx, 0, 4.2, 0.07, 2.3, NOIR)
    s.box(12, 6, 0, 11.6, 0.5, 11.6, NOIR); s.ring(12, 6.25, 0, 15.5, 0.18, PINK, e=5)
    top = tower_body(s, 12, 0, 10, 52, NOIR2, NOIR, y0=6.5, bays="#9ad8e0", rng=rng)
    s.box(12, top, 0, 11.5, 2.4, 11.5, NOIR); s.box(12, top + 0.6, 5.8, 8, 1.2, 0.1, CYAN, e=4); mast(s, 12, top + 2.4, 0, h=7, c=PINK)
    sign(Face(s, 7, 5, "s"), 0.4, 10, w=1.0, h=9, c=PINK, blade=True)
    # painted C, the works: a loading dock foot, stair tower outside, stack on top
    s.box(32, 0, -2.5, 10, 6, 5, RUST, pat="plate", c2="#5a3424", ps=3); s.box(32, 0, 2.5, 10, 1.1, 5, NOIR3)     # dock deck
    for dx in (-4.4, 4.4):
        s.box(32 + dx, 1.1, 4.4, 1.0, 4.9, 1.0, RUST)
    s.box(32, 1.1, 0.06, 5, 3.6, 0.1, TIN2, pat="stripes", c2="#565c60", ps=0.18)
    stairs(s, 38.5, 0, 4.4, -1.6, 0, 1.1, w=1.4, c=NOIR3, steps=4); crates(Face(s, 29, 2, "s"), 0, out=0.6, n=5)
    s.box(32, 1.12, 4.95, 10, 0.3, 0.06, YEL, pat="stripes", c2="#1a1614", ps=0.25)
    top = tower_body(s, 32, 0, 10, 38, "#6a4634", NOIR3, y0=6, bays=AMBER, rng=rng)
    s.cyl(34, top, -2, 2.4, 9, NOIR3); s.ring(34, top + 8.6, -2, 2.6, 0.2, AMBER, e=5); tank(s, 29.5, top, 1.5)
    fe = Face(s, 37, 5, "e")
    for i in range(6):
        pipe(fe, 2 + (i % 2) * 0.4, 6 + i * 5, 11 + i * 5, dia=0.3, c=TIN2)
    for xx, t in ((-30, "the box"), (-10, "stone: arcade + atrium"), (12, "noir: night market under"), (32, "works: loading dock")):
        label(s, xx, 62, 0, t, px=0.022, c="#ffd0a0" if t == "the box" else "#ffffff")
    s.shot("ext", [4, 30, 96], [2, 24, 0], fov=40)
    s.shot("feet", [11, 5, 34], [11, 5.5, 0], fov=58, hide=["lbl"])
    s.shot("atrium", [-10, 1.75, 11.5], [-10.5, 3.0, 0], fov=72, hide=["lbl"])


# ====================================================================== 5 to 7. shelf blocks: stone, the works, the market
def shelf(s, x0, x1, c, rail=NOIR3, floor=None):
    """A shelf street: the rock wall behind, the street, the rail at the edge."""
    s.box((x0 + x1) / 2, 0, -13, x1 - x0, 20, 4, "#a8492a", pat="brick", c2="#963f24", ps=5)      # the rock
    s.box((x0 + x1) / 2, 0.01, 2, x1 - x0, 0.05, 8, c, **(floor or {}))
    s.box((x0 + x1) / 2, 0.9, 6, x1 - x0, 0.08, 0.08, rail)
    for i in range(int((x1 - x0) / 3) + 1):
        s.box(x0 + i * 3, 0, 6, 0.1, 0.9, 0.1, rail)


def shelf_stone():
    s = Scene("block_shelf_stone", env=RED_ENV)
    s.ground("#6e3226", **PAVE)
    rng = random.Random(5)
    shelf(s, -40, -3, "#8a7460"); shelf(s, 3, 40, "#8a7460", floor=dict(pat="tile", c2="#6f5c4a", ps=1.6))
    hs = [12, 16, 12, 20]
    for i in range(4):                                                               # today
        x = -36 + i * 9
        s.box(x, 0, -7, 8, hs[i], 8, PLASTER["terra"] if i % 2 else "#a8492a")
        plain_windows(Face(s, x - 4, -3, "s"), 1.2, 7.5, 2.0, hs[i] - 1, rng)
    cols = [PLASTER["sand"], PLASTER["lime"], PLASTER["rose"], PLASTER["ochre"]]
    for i in range(4):                                                               # painted
        if i == 2:
            continue                                                                 # the stair gap, below
        x = 7.5 + i * 9
        h = hs[i]
        s.box(x, 4, -7, 8, h - 4, 8, cols[i])                                        # upper floors
        s.box(x, 0, -8.5, 8, 4, 5, cols[i])                                          # ground floor, set back: an arcade
        for dx in (-3.6, 0, 3.6):
            s.box(x + dx, 0, -3.4, 0.8, 3.4, 0.8, STONE, pat="brick", c2=MORTAR, ps=0.9)
        s.box(x, 3.4, -3.4, 8, 0.6, 0.8, STONE, pat="brick", c2=MORTAR, ps=0.9)
        fa = Face(s, x - 4, -6, "s")
        door(fa, 2.2, rng.choice(["arch", "double"]), c=rng.choice([TIMBER, PLASTER["slate"], "#3f6a5a"]))
        (shrine if i == 0 else window)(*((fa, 6.0) if i == 0 else (fa, 6.0, 1.0, "grille")))
        f = Face(s, x - 4, -3, "s")
        y = 4.6
        while y < h - 2:
            for u in (2.0, 6.0):
                r = rng.random()
                if r < 0.35:
                    balcony(f, u, y, w=2.0, cloth=CLOTH[rng.randrange(6)] if rng.random() < 0.5 else None, lit=rng.random() < 0.6)
                else:
                    window(f, u, y + 0.6, "shutter" if r < 0.8 else "bay", lit=rng.random() < 0.5, c=rng.choice([TIMBER, "#3f6a5a", PLASTER["slate"]]))
            band(f, 0, 8, y + 2.9, 0.2, STONE2)
            y += 4
        parapet(s, x - 4, -11, x + 4, -3, h, cols[i])
        [pergola, tank, None, stair_hut][i](*((s, x, h, -7) if i != 3 else (s, x, h, -7, PLASTER["sand"])))
    # the gap between two blocks is a public stair up to the next shelf: two flights and a landing, a lamp, a shrine
    gx = 7.5 + 2 * 9
    s.box(gx, 0, -7, 8, 0.06, 8, STONE2, pat="tile", c2=MORTAR, ps=1.0)
    stairs(s, gx - 3.8, 0, -4, 5.6, 0, 5, w=2.2, c=STONE2, rail=TIMBER2)
    s.box(gx + 2.9, 0, -6.6, 2.2, 5, 7.4, STONE2)                                    # landing
    stairs(s, gx + 1.8, 5, -9.2, -5.6, 0, 5, w=2.2, c=STONE2, rail=TIMBER2)
    s.box(gx - 2.4, 0, -9.2, 3.2, 5, 2.2, STONE2)
    s.box(gx - 2.9, 10, -9.2, 2.2, 0.3, 2.2, STONE2); s.box(gx - 2.9, 0, -10.6, 2.2, 10, 0.6, STONE2)
    shrine(Face(s, gx + 4, -2.4, "w"), 1.0); lamp(Face(s, gx - 4, -5, "e"), 0.5, 3.4)
    plank_bridge(s, 7.5 + 4, -5, 16.5 - 4, -5, 12.02, w=1.4)
    label(s, gx, 13.5, -4, "stair up to the next shelf", px=0.008)
    label(s, 7.5, 13.5, -1, "arcade: walk under", px=0.008)
    heads(s, -22, 22, 24, -8)
    s.shot("ext", [21.5, 14, 34], [21.5, 7, -5], fov=46)
    s.shot("walk", [5.5, 1.75, 2.5], [26, 4.2, -5], fov=68, hide=["lbl"])


def shelf_works():
    s = Scene("block_shelf_works", env=DUSK_ENV)
    s.ground("#3a2a26", pat="plate", c2="#2a1e1a", ps=4)
    rng = random.Random(9)
    pl = dict(pat="plate", c2="#2a2624", ps=2)
    shelf(s, -40, -3, "#3a3634", floor=pl); shelf(s, 3, 40, "#3a3634", floor=pl)
    hs = [12, 16, 20, 12]
    for i in range(4):
        x = -36 + i * 9
        s.box(x, 0, -7, 8, hs[i], 8, ["#6a4634", "#5a4a44"][i % 2], pat="plate", c2="#4a3024", ps=3)
        plain_windows(Face(s, x - 4, -3, "s"), 1.2, 7.5, 2.0, hs[i] - 1, rng, share=0.3)
        if i == 1:
            s.box(x, 0, -2.9, 2.4, 2.0, 0.2, AMBER, e=3)
    walls = ["#6a4634", "#4a4440", "#7a3a2a", "#5a4a44"]
    for i in range(4):
        x = 7.5 + i * 9
        h = hs[i]
        s.box(x, 0, -7, 8, h, 8, walls[i], pat="plate", c2="#3a2a22", ps=3)
        f = Face(s, x - 4, -3, "s")
        f.box(4, 0, 8, 1.0, 0.06, YEL, pat="stripes", c2="#1a1614", ps=0.3)                 # hazard foot
        if i % 2 == 0:
            door(f, 2.6, "shutter", w=3.6, h=3.2, lamp=False, step=False, trim=NOIR3)
            door(f, 6.6, "plank", c=NOIR3, trim=NOIR3)
        else:                                                                               # an open workshop bay you walk into
            s.box(x, 0.03, -5, 6.4, 3.6, 3.9, "#1c1412"); f.box(4, 3.6, 6.8, 0.5, 0.2, NOIR3)
            s.box(x - 1.5, 0, -5.6, 2.0, 1.0, 1.4, NOIR3); s.box(x - 1.5, 1.0, -5.6, 1.2, 0.5, 0.9, AMBER, e=4)      # a forge
            s.person(x + 0.6, -5.0, "#8a6a4a"); s.light(x, 2.6, -4.6, c=AMBER, e=3, rng=7)
            awning(f, 4, 4.3, w=7, depth=1.6, c=TIN, c2=TIN2)
        y = 5.2
        while y < h - 1.5:
            for u in (1.6, 4.0, 6.4):
                (vent if rng.random() < 0.4 else lambda ff, uu, yy: window(ff, uu, yy, "grille", lit=rng.random() < 0.5))(f, u, y)
            band(f, 0, 8, y + 2.6, 0.25, NOIR3, t=0.15)
            y += 4
        for u in (0.4, 0.8)[: 1 + i % 2]:
            pipe(f, u, 0, h + 1, dia=0.3, c=[TIN2, RUST][i % 2])
        hpipe(f, 0.4, 8.5, h - 1.2, dia=0.3, c=RUST)
        s.box(x, h, -7, 8.4, 0.3, 8.4, NOIR3)
        if i == 2:
            s.box(x - 1.5, h + 0.3, -8, 2.6, 10, 2.6, NOIR3); s.box(x - 1.5, h + 8.8, -8, 2.8, 0.8, 2.8, AMBER, e=4)
        tank(s, x + 2, h + 0.3, -5.5)
        if i < 3:                                                                           # a catwalk to the neighbour, with a stair down
            plank_bridge(s, x + 4, -4, x + 5, -4, 12.3, w=1.2, c=NOIR3)
    f = Face(s, 3.5, -3, "s")
    f.box(18, 8.3, 30, 0.12, 1.4, NOIR3); f.box(18, 9.2, 30, 0.06, 0.06, NOIR3, out=1.34)     # a gantry walk along the fronts at 8 m
    for u in (4.2, 13.2, 22.2, 31.2):
        f.cyl(u, 0, 0.14, 8.3, NOIR3, out=1.3)
    stairs(s, 39.5, 0, -1.2, -7.5, 0, 8.3, w=1.3, c=NOIR3, rail=TIN2)
    sign(f, 22.6, 5.6, w=1.0, h=3.4, c=AMBER, blade=True); sign(f, 4.6, 5.6, w=1.0, h=3.4, c="#ff5a2a", blade=True)
    label(s, 16.5, 5.6, 1.5, "workshop bay: walk in", px=0.008); label(s, 34, 10.5, 1.5, "stair to the gantry", px=0.008)
    heads(s, -22, 22, 24, -8)
    s.shot("ext", [21.5, 14, 34], [21.5, 7, -5], fov=46, sun_energy=1.0)
    s.shot("walk", [5.5, 1.75, 3.2], [26, 4.6, -4], fov=68, hide=["lbl"])


def shelf_market():
    s = Scene("block_shelf_market", env=DUSK_ENV)
    s.ground("#3a2a26", pat="plate", c2="#2a1e1a", ps=4)
    rng = random.Random(13)
    tl = dict(pat="tile", c2="#2a5a5a", ps=1.2)
    shelf(s, -40, -3, "#3f7a78", floor=tl); shelf(s, 3, 40, "#3f7a78", floor=tl)
    hs = [16, 12, 20, 12]
    base = ["#3a4648", "#4a3a4a", "#2e3a4a", "#4a4440"]
    for i in range(4):
        x = -36 + i * 9
        s.box(x, 0, -7, 8, hs[i], 8, base[i])
        plain_windows(Face(s, x - 4, -3, "s"), 1.2, 7.5, 2.0, hs[i] - 1, rng)
        s.box(x + 3.9, 4, -2.8, 0.12, 4, 0.8, [PINK, CYAN, YEL, GRN][i], e=3)
        if i % 2 == 0:
            Face(s, x - 4, -3, "s").slab(4, 3.2, 5, 1.4, CLOTH[i])
    neon = [PINK, CYAN, YEL, GRN]
    for i in range(4):
        x = 7.5 + i * 9
        h = hs[i]
        s.box(x, 4, -7, 8, h - 4, 8, base[i])                                              # floors over the shop
        s.box(x, 0, -9.5, 8, 4, 3, base[i])
        for dx in (-3.8, 3.8):
            s.box(x + dx, 0, -5.5, 0.4, 4, 5, base[i])
        s.box(x, 0.03, -5.5, 7.2, 0.08, 5, "#2a2a2e", pat="checker", c2="#5a5a60", ps=1.0)
        f = Face(s, x - 4, -3, "s")
        counter(f, 3.2 + (i % 2) * 1.6, -1.6, w=3.0); shelves(f, 4, w=6.6, out=-6.4, n=4); keeper(f, 3.2 + (i % 2) * 1.6, -2.6, c="#6a4a6a")
        f.light(4, 3.3, -2.5, c=neon[i], e=2.6, rng=7)
        band(f, 0, 8, 3.7, 0.35, "#c0a040", t=0.2)                                           # the brass ledge
        awning(f, 4, 3.7, w=7.6, depth=1.8, c=CLOTH[(i * 2) % 6], c2="#2a2a2e")
        sign(f, 4, 4.3, w=5, h=0.8, c=neon[i])
        sign(f, 0.3 + (i % 2) * 7.4, 6.0, w=0.9, h=min(6, h - 8), c=neon[(i + 1) % 4], blade=True)
        y = 5.4
        while y < h - 2:
            for u in (2.0, 6.0):
                if rng.random() < 0.45:
                    balcony(f, u, y - 0.4, w=2.2, rail="#c0a040", slab=NOIR, cloth=CLOTH[rng.randrange(6)])
                else:
                    window(f, u, y, "lit" if rng.random() < 0.6 else "grille")
                if rng.random() < 0.35:
                    ac(f, u + 1.6, y - 0.2)
            y += 4
        if h > 16:
            f.box(4, h - 4.5, 6, 3.2, 0.1, neon[(i + 2) % 4], out=0.05, e=2.0)                # a billboard
        s.box(x, h, -7, 8.3, 0.3, 8.3, NOIR)
        (tank if i % 2 else dish)(s, x + 2, h + 0.3, -6); mast(s, x - 3, h + 0.3, -9, c=neon[i])
        lanterns(s, x - 3, 5.2, -2.8, x - 2, 4.2, 5.9)
        lanterns(s, x + 3, 5.2, -2.8, x + 2, 4.2, 5.9, cols=(YEL, "#ffb080", PINK, CYAN))
    f = Face(s, 3.5, -3, "s")                                                                # an upper walk past first-floor shops
    f.box(13.5, 8.1, 19, 0.12, 1.5, NOIR); f.box(13.5, 9.0, 19, 0.06, 0.06, "#c0a040", out=1.44)
    stairs(s, 39.3, 0, -1.2, -15.6, 0, 8.1, w=1.3, c=NOIR, rail="#c0a040")
    for i, c in enumerate(["#5a7a6a", "#7a5a8a", "#8a6a4a", "#a05a3a"]):
        s.person(10 + i * 7.5, 1.5 + (i % 2), c)
    label(s, 16.5, 6.2, 2.5, "open shops: walk in", px=0.008); label(s, 31, 10.4, 2.5, "stair to the upper walk", px=0.008)
    heads(s, -22, 22, 24, -8)
    s.shot("ext", [21.5, 14, 34], [21.5, 7, -5], fov=46, sun_energy=1.0)
    s.shot("walk", [5.0, 1.75, 3.0], [26, 4.4, -4], fov=68, hide=["lbl"])


# ====================================================================== 8. the shanty at the rock's foot
SHACK = ["#c98a7a", "#7a9a96", "#d8c08e", "#8c5a40", "#8a8f92", "#c9963f", "#6a7a8a", "#b5532f", "#e6dcc8"]


def shanty_side(s, x0, rng, painted):
    """Six columns of shacks, five rows deep, stacked higher toward the rock. Same seed, so the same stacks on both sides."""
    stacks = {}
    for r in range(5):                                   # r 0 is at the rock
        for c in range(6):
            n = max(1, 5 - r - rng.randrange(2))
            stacks[(r, c)] = n
    path_c = [2, 3]                                      # painted: columns the stair path uses per row, kept clear in a zigzag
    for r in range(5):
        for c in range(6):
            if painted and c == (2 if r % 2 == 0 else 3):
                continue                                 # this lot is the path
            n = stacks[(r, c)]
            x, z = x0 + c * 5.2, -8 + r * 4.6
            for k in range(n):
                ox, oz = (rng.random() - 0.5) * 0.9, (rng.random() - 0.5) * 0.6
                col = SHACK[rng.randrange(len(SHACK))]
                w, d = 4.4 + rng.random() * 0.5, 3.8
                if not painted:
                    s.box(x + ox, k * 2.8, z + oz, w, 2.7, d, col)
                    if rng.random() < 0.3:
                        s.box(x + ox, k * 2.8 + 1.2, z + oz + d / 2 + 0.02, 0.7, 0.5, 0.03, LIT, e=1.4)
                    continue
                metal = rng.random() < 0.4
                kw = dict(pat="stripes", c2=TIN2, ps=0.22) if metal else {}
                s.box(x + ox, k * 2.8, z + oz, w, 2.7, d, TIN if metal else col, **kw)
                f = Face(s, x + ox - w / 2, z + oz + d / 2, "s", y=k * 2.8)
                side = "e" if c < (2 if r % 2 == 0 else 3) else "w"                    # doors turn to the path
                fd = Face(s, x + ox + (w / 2 if side == "e" else -w / 2), z + oz + (d / 2 if side == "e" else -d / 2), side, y=k * 2.8)
                near = abs(c - (2 if r % 2 == 0 else 3)) == 1
                if near:
                    door(fd, d / 2, "plank", c=SHACK[rng.randrange(9)], step=False, lamp=rng.random() < 0.5, w=0.9, h=2.0, trim=TIMBER2)
                    if k > 0:
                        fd.box(d / 2, -0.12, d, 0.12, 1.0, TIMBER, pat="planks", c2=TIMBER2, ps=0.4)       # a gallery along the path side
                        fd.box(d / 2, 0.8, d, 0.05, 0.05, TIMBER2, out=0.95)
                window(f, w * 0.3, 1.0, rng.choice(["shutter", "grille", "slot"]), w=0.7, h=0.8, lit=rng.random() < 0.5, c=SHACK[rng.randrange(9)])
                if rng.random() < 0.25:
                    mural(f, w * 0.72, 0.5, w=1.4, h=1.5, cols=(SHACK[rng.randrange(9)], PINK, YEL))
                if rng.random() < 0.2:
                    ac(f, w * 0.75, 1.6)
                if k == n - 1:
                    tin_roof(s, x + ox, (k + 1) * 2.8, z + oz, w, d, tilt=rng.choice([-6, 6]), c=rng.choice([TIN, RUST, "#7a8a7a"]))
                    if rng.random() < 0.3:
                        tank(s, x + ox + 0.8, (k + 1) * 2.8 + 0.2, z + oz)
                    elif rng.random() < 0.3:
                        dish(s, x + ox - 1, (k + 1) * 2.8 + 0.2, z + oz)
    if not painted:
        return
    # the path: from the street at the front up to the shelf at the rock, a flight a row, a landing between, crossing over each time
    y = 0.0
    for r in range(4, -1, -1):
        c = 2 if r % 2 == 0 else 3
        x, z = x0 + c * 5.2, -8 + r * 4.6
        rise = 2.8
        stairs(s, x - 1.1, y, z + 2.3, 0, -4.2, rise, w=1.5, c=STONE2, rail=TIMBER2)
        y += rise
        s.box(x + 0.3, 0, z - 2.5, 4.4, y, 1.4, STONE2)                                   # landing
        nc = 2 if (r - 1) % 2 == 0 else 3
        if r > 0:
            plank_bridge(s, x + 0.9, z - 2.5, x0 + nc * 5.2 + 1.0, z - 2.5, y + 0.02, w=1.3)
            s.box((x + x0 + nc * 5.2) / 2 + 0.6, 0, z - 2.5, 5.2, y - 0.1, 1.2, STONE2)   # the bridge stands on fill: walkable, solid
        if r % 2 == 0:
            lamp(Face(s, x + 2.5, z - 2.5, "w"), 0, y + 2.4)
    for r in (1, 3):
        washing(s, x0 + 5.2 + 2, 2.8 * (5 - r) + 1.0, -8 + r * 4.6, x0 + 4 * 5.2 - 2, 2.8 * (5 - r) + 0.6, -8 + r * 4.6 + 1)
    lanterns(s, x0 + 8, 4.6, 12.6, x0 + 18, 4.6, 12.6, n=9, cols=(YEL, "#ffb080"))


def shanty():
    s = Scene("block_shanty", env=RED_ENV)
    s.ground("#b5532f", pat="cobble", c2="#a8492a", ps=9)
    for x in (-19, 19):                                                                   # the rock and the shelf on top of it
        for k in range(3):
            s.box(x, 0, -14 - k * 1.5, 36, 14 - k * 0 + k * 4, 6, "#a8492a", pat="brick", c2="#963f24", ps=6)
        s.box(x, 14, -12, 36, 0.1, 3, "#8a7460"); s.box(x, 14.9, -10.6, 36, 0.08, 0.08, NOIR3)
    shanty_side(s, -32, random.Random(21), False)
    shanty_side(s, 6, random.Random(21), True)
    label(s, 19, 18.8, -10, "a stair path from the street to the shelf: a flight a row", px=0.009)
    heads(s, -19, 19, 22.5, -12)
    s.shot("ext", [21, 22, 40], [21, 6, -4], fov=46)
    s.shot("both", [0, 22, 44], [0, 5.5, -2], fov=44)
    s.shot("climb", [15.4, 1.75, 17.0], [17.5, 8.5, -8], fov=72, hide=["lbl"])

# ====================================================================== 9. variations: one lot, one box, twelve seeds
def variations():
    s = Scene("kit_variations", env=RED_ENV)
    s.ground("#6e3226", **PAVE)
    cols = list(PLASTER.values())
    kinds = ["roof", "balcony", "tile", "shop", "terrace", "yard"]
    for row in range(2):
        for i in range(6):
            rng = random.Random(100 + row * 6 + i)
            x0 = -21 + i * 7
            home(s, x0, x0 + 6, -row * 13, 6, [5.6, 3.4][(i + row) % 2] if kinds[i] != "tile" else 3.4, cols[(i * 3 + row * 4) % 8], kinds[(i + row * 3) % 6], rng)
            label(s, x0 + 3, 8.2 if row else 7.4, -row * 13 - 3, kinds[(i + row * 3) % 6], px=0.007)
    label(s, 0, 12.5, -16, "one lot, one box, the same chunks: twelve seeds", px=0.012)
    s.shot("all", [0, 17, 27], [0, 2.0, -7], fov=46)

# ====================================================================== 10. signs: an artery street against a back lane
def artery():
    s = Scene("block_artery", env=DUSK_ENV)
    s.ground("#5a2a22", **PAVE)
    rng = random.Random(17)
    s.box(0, 0.01, 0, 78, 0.05, 9, "#4a3c38", pat="tile", c2="#3a2e2a", ps=1.6)                      # the artery's paving
    cols = [PLASTER["sand"], PLASTER["rose"], PLASTER["ochre"], PLASTER["lime"], PLASTER["teal"], PLASTER["terra"]]
    neon = [PINK, CYAN, YEL, GRN, AMBER]
    for row, (zf, side) in enumerate([(-4.5, "s"), (4.5, "n")]):
        for i in range(8):
            x0 = -36 + i * 9
            h = [9, 13, 9, 17, 13, 9, 13, 9][(i + row * 3) % 8]
            zc = zf - 4 if side == "s" else zf + 4
            col = cols[(i + row * 2) % 6]
            s.box(x0 + 4.5, 0, zc, 8.8, h, 8, col)
            f = Face(s, x0 + 0.1 if side == "s" else x0 + 8.9, zf, side)
            dado(f, 0, 8.8, 1.0)
            walk_in = (i + row) % 3 == 0
            if walk_in:                                                                              # an open shop, and everything points at it
                s.box(x0 + 4.5, 0.02, zc + (2.2 if side == "s" else -2.2), 7.6, 3.2, 3.4, "#1c1412")
                counter(f, 4.4, -1.6, w=3.4); keeper(f, 4.4, -2.5); f.light(4.4, 2.6, -1.6, c=neon[i % 5], e=2.6, rng=7)
                awning(f, 4.4, 3.5, w=8.2, depth=1.8, c=CLOTH[i % 6], posts=True)
                neon_sign(f, 4.4, 4.0, w=5.0, h=1.1, c=neon[i % 5], c2=neon[(i + 2) % 5])
                arrow_sign(f, 1.2, 3.0, c=neon[(i + 3) % 5], right=True)
                sign(f, 0.5, 5.6, w=1.0, h=min(6, h - 7), c=neon[(i + 1) % 5], blade=True)
                banner(f, 8.2, 5.4, c=CLOTH[(i + 2) % 6])
            else:
                door(f, 1.6, rng.choice(["plank", "arch", "shutter"]))
                window(f, 6.0, 1.1, rng.choice(["shutter", "glass", "grille"]), lit=rng.random() < 0.6)
                r = rng.random()
                if r < 0.4:
                    painted_sign(f, 4.4, 3.3, w=5.0, ink=rng.choice(["#8a2e24", "#1f4a5a", "#3a2616"]))
                elif r < 0.75:
                    sign(f, 4.4, 3.2, w=3.4, c=neon[(i * 2) % 5])
                if rng.random() < 0.5:
                    banner(f, 0.6, 4.8, c=CLOTH[(i + row) % 6])
            y = 5.0
            while y < h - 2:
                for u in (2.2, 6.6):
                    if rng.random() < 0.3:
                        balcony(f, u, y - 0.4, cloth=CLOTH[rng.randrange(6)])
                    else:
                        window(f, u, y, "shutter", lit=rng.random() < 0.5)
                y += 4
            if h >= 13 and rng.random() < 0.7:
                painted_sign(f, 4.4, h - 3.6, w=6.5, h=2.4, c=rng.choice(["#e6dcc8", "#c9963f", "#7a9a96"]), ink="#3a2616")    # a gable-end advert
            parapet(s, x0 + 0.1, min(zf, zc * 2 - zf), x0 + 8.9, max(zf, zc * 2 - zf), h, col)
            if h >= 17 or (i + row) % 4 == 1:
                roof_sign(s, x0 + 4.5, h, zc + (3 if side == "s" else -3), c=neon[(i + row) % 5])
            else:
                tank(s, x0 + 4.5, h, zc)
    for x in (-27, -9, 9, 27):
        street_banner(s, x, 7.5, -4.4, 4.4, c=CLOTH[(x // 9) % 6])
    for x in (-18, 0, 18):
        lanterns(s, x, 6.0, -4.4, x + 1, 6.0, 4.4, n=8)
    for i in range(7):
        s.person(-30 + i * 9.5, -2.2 + (i % 3) * 2.0, ["#5a7a6a", "#7a5a8a", "#8a6a4a", "#a05a3a"][i % 4])
    speeder(s, -6, 0.4, 0.6, "#3a5a7a", ry=90); speeder(s, 14, 0.4, -0.8, "#7a2a2a", ry=-90)
    label(s, 0, 23, 0, "an artery street: neon, painted signs and banners, thickest at the doors you can walk through", px=0.014)
    s.shot("ext", [-50, 16, 0.5], [-6, 5, 0], fov=50)
    s.shot("walk", [-38, 1.75, 1.2], [0, 6.0, 0], fov=70, hide=["lbl"])


for fn in (artery, variations, rows, shops, garage, towers, shelf_stone, shelf_works, shelf_market, shanty):
    fn()
