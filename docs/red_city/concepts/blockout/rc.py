"""Paint the red city: the chunk kit. Every chunk is a few boxes hung on a wall face.

A Face is one side of a building: u runs along it (left to right as you look at
it from outside), y is up, `out` is metres proud of the wall. Chunks only ever
talk to a Face, so one chunk works on any side of any building.
"""
import math
from bk import Scene

# ---- the city's colours (content/look/heights_city.json has the real ones) ----
PLASTER = dict(lime="#e6dcc8", ochre="#c9963f", terra="#b5532f", rose="#c98a7a", teal="#7a9a96",
               sand="#d8c08e", red="#8a2e24", slate="#6a7a8a")
STONE, STONE2, MORTAR = "#a89878", "#8f7f62", "#6f6048"
TIMBER, TIMBER2 = "#5a3a22", "#3a2616"
TILE, TILE2 = "#b8623a", "#9a4426"
TIN, TIN2, RUST = "#8a8f92", "#6c7276", "#8c5a40"
NOIR, NOIR2, NOIR3 = "#2e2a30", "#3a4648", "#4a4440"
LIT, LIT2 = "#ffcf80", "#ffe6b0"
PINK, CYAN, YEL, GRN, AMBER = "#ff5a8a", "#4ae0e0", "#ffd24a", "#7ae07a", "#ff9a3a"
CLOTH = ["#b85a3a", "#d8a040", "#6a8a9a", "#e8e0d0", "#7a9a5a", "#a04a6a"]
RED_ENV = dict(sky_top="#6a4a5a", sky_horizon="#e8a880", ground="#7a3a2a", sun=[-34, 38],
               sun_color="#ffd0a0", sun_energy=1.5, ambient=0.95)
DUSK_ENV = dict(RED_ENV, sky_top="#2e2434", sky_horizon="#b0603a", sun=[-12, 52], sun_energy=0.8,
                ambient=0.55, fog="#5a3028", fog_density=0.004)


class Face:
    def __init__(self, s, x, z, d="s", y=0.0):
        self.s, self.x, self.z, self.d, self.y = s, x, z, d, y

    def at(self, u, out=0.0):
        d = self.d
        if d == "s":
            return self.x + u, self.z + out
        if d == "n":
            return self.x - u, self.z - out
        if d == "e":
            return self.x + out, self.z - u
        return self.x - out, self.z + u

    def box(self, u, y, w, h, t, c, out=0.0, **kw):
        x, z = self.at(u, out + t / 2)
        if self.d in "sn":
            return self.s.box(x, self.y + y, z, w, h, t, c, **kw)
        return self.s.box(x, self.y + y, z, t, h, w, c, **kw)

    def cyl(self, u, y, dia, h, c, out=0.0, **kw):
        x, z = self.at(u, out)
        return self.s.cyl(x, self.y + y, z, dia, h, c, **kw)

    def slab(self, u, y, w, depth, c, tilt=18, th=0.07, out=0.0, **kw):
        """A sloping sheet (awning, lean-to roof): high edge on the wall."""
        x, z = self.at(u, out + depth / 2)
        drop = math.sin(math.radians(tilt)) * depth / 2
        r = {"s": [tilt, 0, 0], "n": [-tilt, 0, 0], "e": [0, 0, -tilt], "w": [0, 0, tilt]}[self.d]
        sz = [w, th, depth] if self.d in "sn" else [depth, th, w]
        return self.s._add("box", [x, self.y + y - drop, z], sz, dict(c=c, r=r, **kw))

    def person(self, u, out, c, **kw):
        x, z = self.at(u, out)
        self.s.person(x, z, c, y=self.y + kw.pop("y", 0.0), **kw)

    def light(self, u, y, out, c=LIT, e=1.6, rng=6.0):
        x, z = self.at(u, out)
        self.s.light(x, self.y + y, z, c=c, e=e, rng=rng)


def label(s, x, y, z, text, c="#ffffff", px=0.012):
    s.prims.append(dict(t="label", p=[x, y, z], s=[1, 1, 1], text=text, c=c, px=px))


# =========================================================== chunks: doors
def door(f, u, kind="plank", c=TIMBER, w=1.1, h=2.2, step=True, lamp=True, trim=STONE2):
    """plank | arch | double | shutter (a rolled-down metal shop shutter) | open (a dark doorway you walk through)."""
    if kind == "double":
        w = 1.9
    if kind == "shutter":
        w, c = max(w, 2.4), TIN2
    f.box(u, 0, w + 0.3, h + 0.15, 0.1, trim)                       # frame
    if kind == "open":
        f.box(u, 0, w, h, 0.02, "#120c0a", out=0.1)
    elif kind == "shutter":
        f.box(u, 0, w, h, 0.06, c, out=0.1, pat="stripes", c2="#565c60", ps=0.18)
    else:
        f.box(u, 0, w, h, 0.07, c, out=0.1, pat="planks", c2=TIMBER2, ps=0.5)
        f.box(u + w * 0.32, 1.0, 0.08, 0.16, 0.06, "#c0a040", out=0.17)
    if kind == "arch":
        f.box(u, h + 0.15, w + 0.3, 0.35, 0.1, trim)
        f.box(u, h + 0.2, w * 0.6, 0.22, 0.03, LIT, out=0.1, e=1.4)   # fanlight
    if kind == "double":
        f.box(u, 0, 0.04, h, 0.08, TIMBER2, out=0.1)
    if step:
        f.box(u, 0, w + 0.5, 0.16, 0.5, STONE2, out=0.0)
    if lamp:
        f.box(u + w / 2 + 0.35, h - 0.1, 0.16, 0.26, 0.16, LIT2, out=0.02, e=3.0)


# =========================================================== chunks: windows
def window(f, u, y, kind="shutter", w=0.9, h=1.2, c=TIMBER, lit=False):
    """shutter | grille | lit | bay (a box window that sticks out) | slot (a small high one) | glass (a shop window)."""
    if kind == "slot":
        w, h = 0.5, 0.5
    if kind == "glass":
        w, h = max(w, 1.8), 1.6
    pane = LIT if lit or kind == "lit" else "#2a2420"
    e = 1.6 if lit or kind == "lit" else None
    if kind == "bay":
        f.box(u, y - 0.1, w + 0.2, h + 0.3, 0.45, c)
        f.box(u, y + 0.1, w - 0.1, h - 0.2, 0.03, pane, out=0.45, e=e)
        f.slab(u, y + h + 0.32, w + 0.4, 0.65, TILE, tilt=20)
        return
    f.box(u, y, w, h, 0.03, pane, out=0.0, e=e)
    f.box(u, y - 0.1, w + 0.2, 0.1, 0.14, STONE2)                    # sill
    if kind == "shutter":
        for sx in (-1, 1):
            f.box(u + sx * (w / 2 + 0.24), y, 0.44, h, 0.05, c, out=0.02, pat="stripes", c2=TIMBER2, ps=0.12)
    elif kind == "grille":
        for i in range(4):
            f.box(u - w / 2 + (i + 0.5) * w / 4, y, 0.04, h, 0.04, "#2a2624", out=0.05)
        f.box(u, y + h / 2, w, 0.04, 0.04, "#2a2624", out=0.05)
    elif kind == "glass":
        f.box(u, y + h, w + 0.2, 0.12, 0.1, c)
        f.box(u, y, 0.05, h, 0.05, c, out=0.03)


def balcony(f, u, y, w=2.2, rail=TIMBER, slab=STONE2, cloth=None, lit=True):
    f.box(u, y - 0.15, w, 0.15, 0.9, slab)
    f.box(u, y, w, 0.9, 0.05, rail, out=0.85, pat="stripes", c2="#1a1210", ps=0.1)
    for sx in (-1, 1):
        f.box(u + sx * w / 2, y, 0.05, 0.9, 0.9, rail)
    f.box(u, y, 1.0, 2.0, 0.03, LIT if lit else "#2a2420", e=1.4 if lit else None)   # the door onto it
    if cloth:
        f.box(u + 0.4, y + 0.35, w * 0.5, 0.6, 0.03, cloth, out=0.9)                   # a rug over the rail


# =========================================================== chunks: over the door
def awning(f, u, y, w=2.6, depth=1.4, c="#b85a3a", c2="#e8e0d0", posts=False):
    f.slab(u, y, w, depth, c, tilt=16, pat="stripes", c2=c2, ps=0.35)
    if posts:
        for sx in (-1, 1):
            f.cyl(u + sx * (w / 2 - 0.1), 0, 0.08, y - 0.35, TIMBER2, out=depth - 0.1)


def sign(f, u, y, w=1.8, h=0.5, c=AMBER, blade=False):
    if blade:        # sticks out from the wall, read from along the street
        f.box(u, y, 0.1, h, w, c, out=0.1, e=2.6)
        f.box(u, y + h, 0.06, 0.06, w + 0.1, NOIR)
    else:
        f.box(u, y, w + 0.16, h + 0.16, 0.05, NOIR, out=0.02)
        f.box(u, y + 0.08, w, h, 0.05, c, out=0.07, e=2.2)


def lamp(f, u, y, c=LIT2):
    f.box(u, y, 0.06, 0.06, 0.5, NOIR, out=0.0)
    f.box(u, y - 0.3, 0.2, 0.3, 0.2, c, out=0.4, e=3.5)


def lanterns(s, x0, y0, z0, x1, y1, z1, n=7, cols=(PINK, YEL, CYAN, "#ffb080")):
    for i in range(n):
        t = (i + 0.5) / n
        sag = math.sin(t * math.pi) * 0.7
        s.box(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t - sag - 0.35, z0 + (z1 - z0) * t, 0.22, 0.3, 0.22, cols[i % len(cols)], e=2.2)


def washing(s, x0, y0, z0, x1, y1, z1, n=6):
    for i in range(n):
        t = (i + 0.5) / n
        sag = math.sin(t * math.pi) * 0.35
        ry = math.degrees(math.atan2(-(z1 - z0), x1 - x0))
        s.box(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t - sag - 0.7, z0 + (z1 - z0) * t, 0.55, 0.7, 0.03, CLOTH[i % len(CLOTH)], ry=ry)


# =========================================================== chunks: wall furniture
def pipe(f, u, y0, y1, dia=0.14, c=TIN2, out=0.1):
    f.cyl(u, y0, dia, y1 - y0, c, out=out)


def hpipe(f, u0, u1, y, dia=0.16, c=TIN2, out=0.14):
    f.box((u0 + u1) / 2, y, abs(u1 - u0), dia, dia, c, out=out)


def ac(f, u, y):
    f.box(u, y, 0.8, 0.5, 0.4, TIN, out=0.0)
    f.box(u, y + 0.08, 0.34, 0.34, 0.02, "#2a2624", out=0.4)


def vent(f, u, y, w=0.9, h=0.6):
    f.box(u, y, w, h, 0.08, NOIR3, pat="stripes", c2="#1a1614", ps=0.1)


def dado(f, u0, u1, h=1.0, c=STONE, pat="brick", c2=MORTAR):
    """The foot of a wall in another material: dressed stone, tile, hazard stripes."""
    f.box((u0 + u1) / 2, 0, u1 - u0, h, 0.06, c, pat=pat, c2=c2, ps=0.9)


def band(f, u0, u1, y, h=0.25, c=STONE2, t=0.1):
    f.box((u0 + u1) / 2, y, u1 - u0, h, t, c)


def quoins(f, u, h, c=STONE, n=None):
    for i in range(n or int(h / 0.8)):
        f.box(u, i * 0.8 + 0.05, 0.5 if i % 2 else 0.34, 0.36, 0.07, c)


def mural(f, u, y, w=2.4, h=1.8, cols=(PINK, CYAN, YEL)):
    f.box(u, y, w, h, 0.02, cols[0], out=0.0)
    f.box(u - w * 0.15, y + h * 0.2, w * 0.4, h * 0.5, 0.02, cols[1], out=0.02)
    f.box(u + w * 0.22, y + h * 0.35, w * 0.3, h * 0.5, 0.02, cols[2], out=0.02)


def shrine(f, u, c=STONE):
    f.box(u, 0.9, 0.8, 0.9, 0.3, c)
    f.box(u, 1.8, 0.9, 0.12, 0.36, TILE)
    f.box(u, 1.05, 0.2, 0.3, 0.1, YEL, out=0.3, e=4)


def crates(f, u, out=0.6, n=3, c="#7a5a3a"):
    for i in range(n):
        x, z = f.at(u + (i % 2) * 0.75, out + (i // 2) * 0.2)
        f.s.box(x, f.y + (0.62 if i == 2 else 0), z, 0.7, 0.6, 0.7, c if i % 2 == 0 else "#8a6a48", ry=12 * i)


def planter(f, u, out=0.5, c=STONE2):
    x, z = f.at(u, out)
    f.s.box(x, f.y, z, 0.9, 0.45, 0.6, c)
    f.s.ball(x, f.y + 0.35, z, 0.8, "#4f7a3a")


def bench(f, u, out=0.5):
    x, z = f.at(u, out)
    w, d = (1.6, 0.45) if f.d in "sn" else (0.45, 1.6)
    f.s.box(x, f.y + 0.4, z, w, 0.08, d, TIMBER)
    f.s.box(x, f.y, z, w * 0.9, 0.4, d * 0.4, STONE2)


# =========================================================== chunks: roofs
def parapet(s, x0, z0, x1, z1, y, c, h=0.5, t=0.25):
    cx, cz, w, d = (x0 + x1) / 2, (z0 + z1) / 2, x1 - x0, z1 - z0
    s.box(cx, y, z0 + t / 2, w, h, t, c); s.box(cx, y, z1 - t / 2, w, h, t, c)
    s.box(x0 + t / 2, y, cz, t, h, d, c); s.box(x1 - t / 2, y, cz, t, h, d, c)


def tank(s, x, y, z, c=TIN):
    for dx in (-0.4, 0.4):
        for dz in (-0.4, 0.4):
            s.cyl(x + dx, y, z + dz, 0.08, 0.7, NOIR3)
    s.cyl(x, y + 0.7, z, 1.2, 1.1, c, pat="stripes", c2=TIN2, ps=0.25)


def stair_hut(s, x, y, z, c, w=2.0, d=2.4, h=2.2):
    s.box(x, y, z, w, h, d, c)
    s.box(x, y, z + d / 2 + 0.02, 0.9, 1.9, 0.04, TIMBER)
    s._add("box", [x, y + h + 0.12, z], [w + 0.3, 0.08, d + 0.3], dict(c=TIN, r=[8, 0, 0], pat="stripes", c2=TIN2, ps=0.2))


def pergola(s, x, y, z, w=3.0, d=2.4, cloth="#d8a040"):
    for dx in (-1, 1):
        for dz in (-1, 1):
            s.cyl(x + dx * w / 2, y, z + dz * d / 2, 0.1, 2.1, TIMBER)
    s.box(x, y + 2.1, z, w + 0.3, 0.05, d + 0.3, cloth, pat="stripes", c2="#e8e0d0", ps=0.3)


def dish(s, x, y, z):
    s.cyl(x, y, z, 0.08, 1.0, NOIR3)
    s.cone(x, y + 0.9, z, 0.9, 0.3, TIN, top=0.2, r=[35, 20, 0])


def mast(s, x, y, z, h=4.0, c=PINK):
    s.cyl(x, y, z, 0.1, h, NOIR3)
    s.ball(x, y + h, z, 0.25, c, e=5)


def tin_roof(s, x, y, z, w, d, tilt=7, c=TIN, ry=0):
    s._add("box", [x, y + 0.1, z], [w + 0.4, 0.07, d + 0.4], dict(c=c, r=[tilt, ry, 0], pat="stripes", c2=TIN2, ps=0.22))


def tile_roof(s, x, y, z, w, d, h=1.2, ry=0):
    s.gable(x, y, z, w + 0.5, h, d + 0.5, TILE, ry=ry, pat="stripes", c2=TILE2, ps=0.5)


# =========================================================== chunks: stairs and paths
def stairs(s, x, y, z, dx, dz, rise, w=1.1, c=STONE2, rail=None, steps=None):
    """A flight from (x, y, z) climbing `rise` over the run (dx, dz). Solid under each tread, so it is walkable."""
    n = steps or max(2, int(round(rise / 0.25)))
    run = math.hypot(dx, dz)
    ax, az = dx / run, dz / run
    for i in range(n):
        t = (i + 0.5) / n
        h = rise * (i + 1) / n
        if abs(ax) > abs(az):
            s.box(x + dx * t, y, z + dz * t, run / n + 0.02, h, w, c)
        else:
            s.box(x + dx * t, y, z + dz * t, w, h, run / n + 0.02, c)
    if rail:
        px, pz = -az * (w / 2), ax * (w / 2)
        ang = math.degrees(math.atan2(rise, run))
        ry = math.degrees(math.atan2(-dz, dx))
        s._add("box", [x + dx / 2 + px, y + rise / 2 + 0.9, z + dz / 2 + pz], [math.hypot(run, rise), 0.06, 0.06], dict(c=rail, r=[0, ry, ang]))


def ladder(f, u, y0, y1, c=TIMBER2):
    for sx in (-0.22, 0.22):
        f.box(u + sx, y0, 0.06, y1 - y0, 0.06, c, out=0.12)
    for i in range(int((y1 - y0) / 0.35)):
        f.box(u, y0 + 0.2 + i * 0.35, 0.5, 0.05, 0.05, c, out=0.12)


def plank_bridge(s, x0, z0, x1, z1, y, w=1.0, c=TIMBER):
    L = math.hypot(x1 - x0, z1 - z0)
    ry = math.degrees(math.atan2(-(z1 - z0), x1 - x0))
    s.box((x0 + x1) / 2, y - 0.1, (z0 + z1) / 2, L, 0.1, w, c, ry=ry, pat="planks", c2=TIMBER2, ps=0.4)
    s.box((x0 + x1) / 2, y + 0.85, (z0 + z1) / 2, L, 0.05, 0.05, TIMBER2, ry=ry)


# =========================================================== people and goods
def keeper(f, u, out, c="#a05a3a"):
    f.person(u, out, c)


def counter(f, u, out, w=2.2, c=TIMBER, goods=True):
    x, z = f.at(u, out)
    ww, dd = (w, 0.6) if f.d in "sn" else (0.6, w)
    f.s.box(x, f.y, z, ww, 0.95, dd, c, pat="planks", c2=TIMBER2, ps=0.5)
    f.s.box(x, f.y + 0.95, z, ww + 0.15, 0.06, dd + 0.15, TIMBER2)
    if goods:
        for i in range(4):
            gx, gz = f.at(u - w / 2 + (i + 0.5) * w / 4, out)
            f.s.box(gx, f.y + 1.01, gz, 0.3, 0.22, 0.3, CLOTH[i % 6])


def shelves(f, u, w=3.0, n=3, c=TIMBER2, out=0.0):
    for i in range(n):
        f.box(u, 0.6 + i * 0.6, w, 0.05, 0.35, c, out=out)
        for k in range(int(w / 0.4)):
            f.box(u - w / 2 + (k + 0.5) * 0.4, 0.65 + i * 0.6, 0.22, 0.3, 0.2, CLOTH[(k + i) % 6], out=out + 0.05)


def speeder(s, x, y, z, c="#7a2a2a", ry=0):
    s.box(x, y + 0.45, z, 1.1, 0.5, 3.2, c, ry=ry)
    s.box(x, y + 0.9, z, 0.8, 0.35, 1.1, "#1a1a1e", ry=ry)
    a = math.radians(ry)
    for k in (-1, 1):
        s.box(x + math.sin(a) * 1.2 * k, y + 0.2, z + math.cos(a) * 1.2 * k, 1.3, 0.22, 0.7, NOIR3, ry=ry)


# =========================================================== signs (neon, painted, cloth)
def painted_sign(f, u, y, w=3.0, h=1.2, c="#e6dcc8", ink="#8a2e24"):
    """Paint on the wall itself: a panel, a border, a row of glyph strokes. No light."""
    f.box(u, y, w, h, 0.02, c)
    f.box(u, y + h - 0.12, w, 0.12, 0.03, ink); f.box(u, y, w, 0.12, 0.03, ink)
    n = int(w / 0.45)
    for i in range(n):
        f.box(u - w / 2 + (i + 0.5) * w / n, y + 0.3 + (i % 2) * 0.12, 0.12 + (i % 3) * 0.08, h - 0.6 - (i % 2) * 0.2, 0.03, ink)


def neon_sign(f, u, y, w=2.6, h=0.9, c=PINK, c2=CYAN):
    """A tube sign on a dark board: a frame and glyph strokes that glow."""
    f.box(u, y, w + 0.2, h + 0.2, 0.06, NOIR, out=0.04)
    f.box(u, y + h + 0.02, w, 0.07, 0.05, c, out=0.1, e=4); f.box(u, y + 0.1, w, 0.07, 0.05, c, out=0.1, e=4)
    n = int(w / 0.4)
    for i in range(n):
        f.box(u - w / 2 + (i + 0.5) * w / n, y + 0.3, 0.07 + (i % 2) * 0.14, h - 0.45 - (i % 3) * 0.12, 0.05, c2, out=0.1, e=4)


def banner(f, u, y, h=3.0, w=0.9, c="#b8322a", ink="#e8dabf"):
    """A cloth banner on a pole out from the wall."""
    f.box(u, y + h, 0.06, 0.06, w + 0.3, TIMBER2)
    f.box(u, y, 0.03, h, w, c, out=0.25)
    for i in range(3):
        f.box(u, y + 0.5 + i * 0.8, 0.04, 0.35, w * 0.5, ink, out=0.45)


def street_banner(s, x, y, z0, z1, c="#b8322a", ink="#e8dabf", n=5):
    """Pennants on a line across a street."""
    s.box(x, y, (z0 + z1) / 2, 0.04, 0.04, abs(z1 - z0), NOIR3)
    for i in range(n):
        t = (i + 0.5) / n
        s.box(x, y - 0.9, z0 + (z1 - z0) * t, 0.03, 0.9, 0.7, [c, ink, "#d99a2b"][i % 3])


def roof_sign(s, x, y, z, w=6.0, h=2.0, c=YEL):
    """Big letters on a frame on the roof: read from the skyway."""
    for dx in (-w / 2 + 0.3, 0, w / 2 - 0.3):
        s.box(x + dx, y, z - 0.4, 0.12, h + 0.8, 0.12, NOIR3)
    n = int(w / 1.0)
    for i in range(n):
        s.box(x - w / 2 + (i + 0.5) * w / n, y + 0.8, z, 0.7, h - (i % 2) * 0.4, 0.12, c, e=3.5)


def arrow_sign(f, u, y, c=GRN, right=True):
    """Points at a door you can walk through."""
    f.box(u, y, 1.2, 0.18, 0.05, c, out=0.06, e=4)
    k = 1 if right else -1
    f.box(u + k * 0.5, y + 0.14, 0.4, 0.14, 0.05, c, out=0.06, e=4); f.box(u + k * 0.5, y - 0.14, 0.4, 0.14, 0.05, c, out=0.06, e=4)
