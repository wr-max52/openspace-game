from bk import *
import bk, math

def lamp_tower():
    s = Scene("alt_tide_lamp", env=dict(sky_top="#1a2a5a", sky_horizon="#e89a7a", ground="#2a6f86", sun=[-10, 70], sun_color="#ffb07a", sun_energy=1.2, ambient=0.8))
    s.box(0, -1.2, 0, 500, 0.6, 500, "#1f6f88", rough=0.15, metal=0.3)
    st, terr, wood = "#ead9bf", "#b5532f", "#8a5f3a"
    s.box(-4, -0.9, -4, 30, 1.5, 26, "#7a6a58", pat="planks", c2="#6a5a4a", ps=3)
    s.cyl(4, 0.6, 3, 18, 0.3, wood, pat="planks", c2="#6b4526", ps=1.6)
    s.cone(4, 0.9, 3, 9, 10, st, top=0.75); 
    for y in (3.5, 7):
        s.ring(4, y, 3, 8.6 - y * 0.2, 0.25, terr)
    s.cyl(4, 10.9, 3, 13, 0.3, wood); s.ring(4, 12.0, 3, 13, 0.08, terr)
    s.cyl(4, 11.2, 3, 6.4, 3.6, "#ffe0a0", a=0.3); s.ball(4, 12.2, 3, 1.6, "#fff0c0", e=8); s.light(4, 13, 3, c="#ffd890", e=5, rng=16)
    s.cone(4, 14.8, 3, 8, 3, terr, top=0.05, tag="roof")
    s.ring(4, 12.3, 3, 3.6, 0.4, "#5a3a22"); s.cyl(4, 11.2, 3, 0.5, 1.0, "#6b4526"); s.person(5.0, 3, "#2f8a7a", y=11.2, h=1.5)
    for i in range(8):
        a = math.radians(i * 45 + 10)
        s.cyl(4 + math.cos(a) * 2.6, 11.2, 3 + math.sin(a) * 2.6, 0.34, 0.7, "#6b4526")
        if i % 3 != 2:
            s.person(4 + math.cos(a) * 2.6, 3 + math.sin(a) * 2.6, ["#b85a3a", "#3a6a9a", "#d0b060"][i % 3], y=11.65, h=1.3)
    for i in range(8):
        a = math.radians(i * 45)
        s.ball(4 + math.cos(a) * 6.3, 12.6, 3 + math.sin(a) * 6.3, 0.26, ["#ff8a4a", "#4ad0c0", "#ffd24a"][i % 3], e=4)
    s.band(-2.5, 9.6, y=0.9, colors=("#e0a040", "#3a8a9a"), kinds=(1, 2), spread=1.9)
    for (x, z, c) in [(-3.5, 6, "#ff7a6a"), (12.5, 8.5, "#4ae0d0")]:
        s.cyl(x, 0.9, z, 1.5, 0.55, "#7a3a2a", pat="stripes", c2="#e0b050", ps=0.4); s.dancer(x, z, c, y=1.45, veil=c)
    for tx in (0.5, 3.5):
        for k in range(3):
            s.box(tx + 4, 0.9 + k * 0.9, 12.2, 0.75, 0.9, 0.75, ["#6b4526", "#8a5f3a"][k % 2]); s.box(tx + 4, 1.4 + k * 0.9, 12.6, 0.4, 0.12, 0.06, "#ff9a3a", e=5)
    s._add("cyl", [-8, 13, 3], [0.6, 22, 0.6], dict(c="#fff0c0", top=10, a=0.06, e=1.5, r=[0, 0, 88]))
    for i in range(22):
        a = math.radians(i * 22)
        s.box(4 + math.cos(a) * 5.0, 0.9 + i * 0.46, 3 + math.sin(a) * 5.0, 1.6, 0.14, 1.0, wood, ry=-math.degrees(a))
    for (a, c) in [(60, "#ff5a8a"), (130, "#4ae0d0"), (20, "#ffd24a")]:
        ar = math.radians(a); s.dancer(4 + math.cos(ar) * 5.4, 3 + math.sin(ar) * 5.4, c, y=11.2, veil=c)
    for (x, z) in [(-1, 8.5), (8, 9.5), (11, 4)]:
        s.table(x, z, c=wood, y=0.9, people=("#b85a3a", "#3a6a9a")); s.cyl(x, 0.9, z, 0.1, 2.8, wood); s.cone(x, 3.5, z, 3.2, 0.9, "#c9a860", top=0.05)
    for (x, z, w, h) in [(-10, -6, 7, 7), (-14, 2, 6, 10), (-3, -10, 8, 5)]:
        s.box(x, 0.6, z, w, h, w, st); s.box(x, 0.6 + h, z, w + 0.8, 0.5, w + 0.8, terr)
    s.shot("ext", [22, 10, 28], [2, 7, 1], fov=44)
    s.shot("int", [13, 20, 14], [4, 11, 3], fov=46, hide=["roof"])

def dig():
    s = Scene("alt_az_dig", env=dict(sky_top="#05060c", sky_horizon="#0c0e18", ground="#2a2826", sun=[-30, 40], sun_color="#e8f0ff", sun_energy=1.0, ambient=0.5))
    s.ground("#3c3836")
    rock, cy, haz = "#4a4440", "#4ae0ff", "#e0b020"
    for i in range(22):
        a = math.radians(i * 360 / 22)
        if 60 < i * 360 / 22 < 120:
            continue
        r = 13 + (i * 7 % 5) * 0.5
        d = 6 + (i * 13 % 7)
        s.ball(math.cos(a) * r, -d * 0.3, math.sin(a) * r, d, rock, rough=1.0)
    s.cyl(0, 0, 0, 24, 0.15, "#2e2c2a", pat="plate", c2="#262422", ps=3)
    for k in range(4):
        s.box(0, k * 3.2, 0, 3.2 - k * 0.5, 0.2, 3.2 - k * 0.5, haz)
        for (dx, dz) in [(-1, -1), (1, -1), (-1, 1), (1, 1)]:
            s.cyl(dx * (1.5 - k * 0.25), k * 3.2, dz * (1.5 - k * 0.25), 0.16, 3.2, "#5a5c62")
    s.cone(0, 0.6, 0, 1.6, 2.4, "#c0c0c8", top=0.1, r=[180, 0, 0], metal=0.8, rough=0.3)
    s.stage(0, 0, 7, "#2a2c30", h=0.6, rim=cy, glow=5)
    for i, (a, y, c) in enumerate([(30, 2.2, "#b07aff"), (150, 4.0, "#4ae0a0"), (260, 3.0, "#ff7a9a"), (330, 5.5, "#ffd24a")]):
        ar = math.radians(a)
        x, z = math.cos(ar) * 4.2, math.sin(ar) * 4.2
        s.cyl(x, y, z, 1.4, 0.1, "#2a2c30"); s.ring(x, y, z, 1.4, 0.06, c, e=5); s.dancer(x, z, c, y=y + 0.1, veil=c)
    for i in range(14):
        a = math.radians(i * 26 + 5)
        r = 10.5
        h = 1.2 + (i * 5 % 4) * 0.8
        s._add("cyl", [math.cos(a) * r, h / 2, math.sin(a) * r], [0.7, h, 0.7], dict(c=cy if i % 3 else "#b07aff", top=0.05, e=3, seg=5, r=[(i * 7 % 5 - 2) * 6, 0, (i * 3 % 5 - 2) * 6]))
    s.ring(0, 0.6, -3, 16, 0.5, rock)
    for i in range(7):
        a = math.radians(200 + i * 22)
        s.person(math.cos(a) * 7.2, -3 + math.sin(a) * 7.2, ["#d0d4dc", "#9a2a4a", "#8a6a4a"][i % 3], y=0.6, h=1.4)
    s.bar(-4, -9.5, 4, -9.5, c="#3a3836", top=haz, shelf="#2a2c30", shelf_side=-0.4)
    s.light(0, 4, 0, c=cy, e=5, rng=16); s.light(0, 3, -8, c="#ffb080", e=3, rng=9)
    s.shot("ext", [10, 15, 26], [0, 3, -1], fov=48, exposure=1.3)

def glasshouse():
    s = Scene("alt_crown_glass", env=dict(sky_top="#141428", sky_horizon="#7a3a4a", ground="#3a1e1a", sun=[-12, 40], sun_color="#ff9a8a", sun_energy=0.7, ambient=0.6, glow=1.1))
    s.ground("#4a2620", pat="cobble", c2="#42221c", ps=6)
    st, iron, pink, cy = "#cdbfa8", "#22262c", "#ff3a8a", "#3ae0e0"
    s.room(-16, -10, 16, 10, 4.2, st, floor="#16161a", doors=[("s", 0, 4.5, 3.6), ("s", -10, 3, 3.2), ("s", 10, 3, 3.2)], fkw=dict(pat="checker", c2="#e8e4dc", ps=2), cut="s")
    bk.barrel(s, 0, 0, 32, 10, ["#9ad0e0"], n=16, y=4.2, t=0.08, cut=(0, 0), roof=(0, 0), kw_fn=lambda i: dict(a=0.16))
    for x in range(-16, 17, 4):
        s.ring(x, 4.2, 0, 20, 0.22, iron, r=[0, 0, 90])
    for a in (0, 45, 90, 135, 180):
        ar = math.radians(a); s.box(0, 4.2 + 10 * math.sin(ar) - 0.1, 10 * math.cos(ar), 32, 0.2, 0.2, iron)
    s.box(0, 4.2, 0, 32.4, 0.3, 20.4, iron, a=0.0001) if False else None
    for (x, z, h) in [(-11, -5, 7), (-4, -6, 9), (6, -6, 8), (12, -4, 6.5), (-13, 4, 5.5)]:
        s.box(x, 0.12, z, 1.6, 0.9, 1.6, "#8a4428"); s.palm(x, z, h=h, y=1.0, lean=(x % 3 - 1) * 6)
    s.stage(0, -2, 7, "#2a1c16", h=0.6, rim=pink, glow=4); s.band(0, -2.6, y=0.6, colors=("#16161a", "#16161a", "#e8e4dc"))
    for (x, z, c) in [(-5.5, 1, "#ff5a8a"), (5.5, 1, "#ffd24a"), (0, 3.6, "#4ae0d0")]:
        s.cyl(x, 0.12, z, 1.6, 0.8, "#2a1c16"); s.ring(x, 0.94, z, 1.6, 0.07, cy, e=4); s.dancer(x, z, c, y=0.92, veil=c)
    s.bar(-14.5, -7, -14.5, 6, c="#2a1c16", top=pink, shelf=iron, shelf_side=-0.25)
    for (tx, tz) in [(9, 5), (-9, 6), (11, -1), (4, 6.5)]:
        s.table(tx, tz, c="#2a1c16", y=0.12, seats=3, seat_c="#7a1a2a", people=("#9a2a4a", "#6a4ac0")); s.ball(tx, 1.0, tz, 0.2, "#ffb060", e=5)
    s.box(0, 9, 10.2, 9, 1.2, 0.12, pink, e=5); s.box(-13, 5.2, 10.2, 0.25, 6, 0.25, cy, e=5); s.box(13, 5.2, 10.2, 0.25, 6, 0.25, cy, e=5)
    s.light(0, 7, 0, c="#ff8ab0", e=6, rng=22); s.light(-10, 5, 3, c=cy, e=3, rng=12); s.light(10, 5, 3, c="#ffd0a0", e=3, rng=12)
    s.shot("ext", [20, 12, 30], [0, 5, 0], fov=46, exposure=1.4)

def lineup():
    s = Scene("dancers_lineup", env=dict(sky_top="#1a1a24", sky_horizon="#3a2a34", ground="#1a1a1e", sun=[-35, 20], sun_energy=0.9, ambient=0.9))
    s.box(0, -0.5, 0, 200, 0.5, 200, "#1e1e24"); s.box(0, 0, -3, 30, 7, 0.3, "#2a2430")
    def base(x, c, skin="#c99a6b", arms="up", glow=0.5):
        s.cyl(x, 0, 0, 1.6, 0.4, "#2a2a30"); s.ring(x, 0.42, 0, 1.6, 0.06, c, e=4); s.person(x, 0, c, y=0.4, glow=glow, arms=arms, skin=skin)
    X = [-12, -9, -6, -3, 0, 3, 6, 9, 12]
    # 1 Crown: veil dancer, ruby and gilt, long veil + coin belt
    base(X[0], "#b02a4a", arms="out"); s.cone(X[0], 0.5, 0, 1.5, 1.0, "#ffd24a", top=0.3, a=0.6, e=0.6); s.ring(X[0], 1.25, 0, 0.6, 0.06, "#ffd24a", e=3); s.cone(X[0], 1.95, 0, 0.5, 0.5, "#ffd24a", top=0.1, e=1)
    # 2 Pilgrims: lamp dancer, pale robe, lantern, cloth hood
    base(X[1], "#f0e6d0", arms="out", glow=0.3); s.cone(X[1], 0.45, 0, 1.3, 1.5, "#e8d0a0", top=0.4, a=0.75); s.ball(X[1] + 0.8, 1.7, 0, 0.3, "#ffd27a", e=6); s.dome(X[1], 1.8, 0, 0.5, 0.35, "#b9925a")
    # 3 Sootwell: ember dancer, soot black with orange strips, goggles, horn crest
    base(X[2], "#2a2422"); s.ring(X[2], 1.0, 0, 0.5, 0.05, "#ff6a1a", e=6); s.ring(X[2], 1.4, 0, 0.5, 0.05, "#ff6a1a", e=6); s.cone(X[2] - 0.15, 2.05, 0, 0.14, 0.5, "#ff6a1a", e=3); s.cone(X[2] + 0.15, 2.05, 0, 0.14, 0.5, "#ff6a1a", e=3)
    # 4 Highfold: stomp dancer, ranch green, brim hat, kerchief
    base(X[3], "#5d6b4f", arms="out", glow=0.3); s.cyl(X[3], 2.08, 0, 0.8, 0.05, "#8a6a48"); s.cyl(X[3], 2.1, 0, 0.4, 0.25, "#8a6a48"); s.ring(X[3], 1.72, 0, 0.36, 0.06, "#b02a2a"); s.cone(X[3], 0.45, 0, 1.1, 0.7, "#d8c070", top=0.5)
    # 5 Lantern Market: shadow dancer, black silhouette, fan
    base(X[4], "#0c0c10", skin="#0c0c10", glow=0.0); s.box(X[4], 0.4, -0.8, 2.4, 3.2, 0.06, "#ffd9a0", e=0.45); s._add("cyl", [X[4] + 0.75, 2.3, 0], [0.9, 0.04, 0.9], dict(c="#ff3a8a", e=3, r=[90, 0, 0]))
    # 6 Tide: reef dancer, coral and teal, frond crown, grass skirt
    base(X[5], "#ff7a6a"); s.cone(X[5], 0.45, 0, 1.4, 0.8, "#c9a860", top=0.45, pat="stripes", c2="#8a6a30", ps=0.2)
    for i in range(5):
        s._add("box", [X[5] + (i - 2) * 0.14, 2.25, 0], [0.08, 0.6, 0.04], dict(c="#4ae0d0", e=3, r=[0, 0, -(i - 2) * 18]))
    # 7 AZ-406: float dancer, violet whites, tether disc (kept look, new jade/rose kin)
    base(X[6], "#e8d8ff", arms="out"); s.ring(X[6], 1.1, 0, 1.3, 0.05, "#b07aff", e=6); s.cone(X[6], 2.0, 0, 0.18, 0.6, "#b07aff", e=3)
    # 8 Ring station: cage showgirl, gold and white, feather fan back
    base(X[7], "#e8e4dc")
    for i in range(7):
        s._add("box", [X[7] + (i - 3) * 0.22, 2.0, -0.2], [0.14, 1.3, 0.04], dict(c="#ffd24a", e=1.5, r=[0, 0, -(i - 3) * 14]))
    # 9 Dark station: undertow dancer, oxblood and chrome, visor, fin
    base(X[8], "#5a1418", arms="out"); s.box(X[8], 1.86, 0.14, 0.34, 0.08, 0.06, "#ff2a3a", e=6); s.box(X[8], 2.0, 0, 0.05, 0.5, 0.5, "#c0c0c8", metal=0.9, rough=0.2); s.cone(X[8], 0.45, 0, 1.2, 0.9, "#ff2a3a", top=0.4, a=0.45, e=0.6)
    s.light(0, 5, 5, c="#ffe0c0", e=6, rng=30)
    s.shot("ext", [0, 3.2, 19], [0, 1.4, 0], fov=44, exposure=1.2)

lamp_tower(); dig(); glasshouse(); lineup()
