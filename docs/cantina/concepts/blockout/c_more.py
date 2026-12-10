from bk import *
import bk, math
SPACE = dict(sky_top="#05060c", sky_horizon="#0c0e18", ground="#2a2826", sun=[-35, 50], sun_color="#e8f0ff", sun_energy=1.1, ambient=0.5, glow=1.1)

def tide():
    s = Scene("tide_tiki", env=dict(sky_top="#2a4f8a", sky_horizon="#f2b98a", ground="#2a6f86", sun=[-18, 60], sun_color="#ffc08a", sun_energy=1.5, ambient=0.9, glow=1.0))
    s.box(0, -1.2, 0, 500, 0.6, 500, "#1f7f93", rough=0.15, metal=0.3)
    wood, wood2, thatch, st, terr = "#8a5f3a", "#6b4526", "#c9a860", "#ead9bf", "#b5532f"
    # the deck town behind: stacked stucco huts with tile roofs
    s.box(-24, -0.9, -12, 44, 1.5, 36, "#7a6a58", pat="planks", c2="#6a5a4a", ps=3)
    for (x, z, w, h, d) in [(-16, -8, 7, 6, 7), (-25, -6, 8, 9, 8), (-18, -19, 9, 5, 8), (-30, -18, 8, 12, 8), (-8, -22, 7, 8, 7), (-34, -5, 6, 5, 6)]:
        s.box(x, 0.6, z, w, h, d, st); s.box(x, 0.6 + h, z, w + 0.8, 0.5, d + 0.8, terr)
        if h > 6:
            s.box(x + 1, 0.6 + h + 0.5, z - 1, w * 0.6, 3, d * 0.6, st); s.box(x + 1, 3.6 + h + 0.5, z - 1, w * 0.6 + 0.8, 0.4, d * 0.6 + 0.8, terr)
        s.box(x, 0.6 + h * 0.55, z + d / 2 + 0.03, 1.1, 1.3, 0.08, "#ffcf80", e=1.5)
    # main deck on stilts, hung off the deck's edge
    s.cyl(0, 0.6, 0, 17, 0.25, wood, pat="planks", c2=wood2, ps=1.6)
    for i in range(10):
        a = math.radians(i * 36)
        s.cyl(math.cos(a) * 7.8, -1.0, math.sin(a) * 7.8, 0.35, 1.7, wood2)
    for i in range(8):
        a = math.radians(i * 45 + 22.5)
        s.cyl(math.cos(a) * 6.2, 0.85, math.sin(a) * 6.2, 0.32, 3.4, wood2)
    s.cone(0, 4.1, 0, 15.5, 2.6, thatch, top=0.42, tag="roof"); s.cone(0, 6.9, 0, 7.4, 3.0, thatch, top=0.05, tag="roof"); s.cyl(0, 6.6, 0, 6.6, 0.3, "#3a2a1e", tag="roof")
    for i in range(18):
        a = math.radians(i * 20)
        s._add("box", [math.cos(a) * 7.6, 4.0, math.sin(a) * 7.6], [0.5, 0.9, 0.08], dict(c="#b08f48", r=[0, 90 - i * 20, 0], tag="roof"))
    s.cyl(0, 0.85, 0, 0.6, 6.0, wood2); s.ring(0, 1.95, 0, 5.2, 0.45, "#5a3a22")
    for i in range(16):
        a = math.radians(i * 22.5)
        s.box(math.cos(a) * 2.35, 0.85, math.sin(a) * 2.35, 0.25, 1.05, 0.95, "#7a5230", ry=-math.degrees(a), pat="weave", c2="#b08f48", ps=0.5)
    s.cyl(0, 2.6, 0, 1.6, 0.08, wood)
    for i in range(10):
        a = math.radians(i * 36)
        s.cyl(math.cos(a) * 0.65, 2.68, math.sin(a) * 0.65, 0.13, 0.34, ["#7bd0c0", "#e0a040", "#c05050", "#80b0e0", "#b0e070"][i % 5], e=0.8)
    s.person(0.0, 1.4, "#2f8a7a", y=0.85)
    for i in range(9):
        a = math.radians(i * 40 + 10)
        s.cyl(math.cos(a) * 3.4, 0.85, math.sin(a) * 3.4, 0.36, 0.7, wood2)
        if i % 3 != 1:
            s.person(math.cos(a) * 3.4, math.sin(a) * 3.4, ["#b85a3a", "#3a6a9a", "#d0b060"][i % 3], y=1.3, h=1.4)
    for i in range(8):
        a = math.radians(i * 45)
        s.ball(math.cos(a) * 4.6, 3.5, math.sin(a) * 4.6, 0.32, ["#ff8a4a", "#4ad0c0", "#ffd24a"][i % 3], e=4)
    s.light(0, 3.6, 0, c="#ffb060", e=2.2, rng=11)
    for (dx, dz, c) in [(-5.2, 3.6, "#ff5a8a"), (5.2, 3.6, "#4ae0d0")]:
        s.cyl(dx, 0.85, dz, 1.5, 0.55, "#7a3a2a", pat="stripes", c2="#e0b050", ps=0.4); s.dancer(dx, dz, c, y=1.4, veil=c)
    for tx in (-1.8, 1.8):
        for k, c in enumerate(["#6b4526", "#8a5f3a", "#6b4526"]):
            s.box(tx, 0.85 + k * 0.9, 8.0, 0.8 - k * 0.08, 0.9, 0.8 - k * 0.08, c)
            s.box(tx - 0.16, 1.4 + k * 0.9, 8.38, 0.12, 0.12, 0.06, "#ff9a3a", e=5); s.box(tx + 0.16, 1.4 + k * 0.9, 8.38, 0.12, 0.12, 0.06, "#ff9a3a", e=5)
    s.box(-9, 0.6, -2.5, 6, 0.2, 2.6, wood, pat="planks", c2=wood2, ps=1.2, ry=-12)
    s.box(11.5, 0.5, 2.5, 8, 0.18, 1.8, wood, pat="planks", c2=wood2, ps=1.2, ry=-14)
    for i in range(5):
        s.cyl(8.6 + i * 1.5, -1.0, 1.0 + i * 0.4, 0.2, 2.2, wood2); s.cyl(8.3 + i * 1.5, -1.0, 2.8 + i * 0.4, 0.2, 2.2, wood2)
    # band raft
    s.box(19, 0.3, 4.5, 8.5, 0.3, 8.5, wood, pat="planks", c2=wood2, ps=1.4)
    for (px, pz) in [(-3.6, -3.6), (3.6, -3.6), (-3.6, 0.2), (3.6, 0.2)]:
        s.cyl(19 + px, 0.6, 4.5 + pz, 0.28, 3.0, wood2)
    s.cone(19, 3.6, 2.8, 9.5, 2.4, thatch, top=0.1, seg=4, r=[0, 45, 0], tag="roof")
    s.dancer(19, 3.0, "#4ae0d0", y=0.6, veil="#4ae0d0")
    s.dancer(17.0, 6.6, "#ffd24a", y=0.6, arms="out"); s.dancer(21.0, 6.9, "#ff5a8a", y=0.6)
    for (tx, tz) in [(15.2, 8.4), (22.8, 8.4), (15.2, 0.6), (22.8, 0.6)]:
        s.torch(tx, tz, y=0.6)
    # sunset deck with string lights, a moored speeder slip, planter palms
    s.box(-2, 0.55, 11.5, 12, 0.2, 6, wood, pat="planks", c2=wood2, ps=1.4)
    for px in (-7.6, 3.6):
        s.cyl(px, 0.75, 14.2, 0.18, 3.2, wood2)
    s.string_lights(-7.6, 3.9, 14.2, -4.0, 4.3, 6.3, n=9); s.string_lights(3.6, 3.9, 14.2, 3.0, 4.3, 6.6, n=9, c="#7ae0d0"); s.string_lights(-7.6, 3.9, 14.2, 3.6, 3.9, 14.2, n=12, c="#ff9a6a")
    s.table(-5, 11.5, c=wood, y=0.75, people=("#b85a3a", None, "#3a6a9a")); s.table(1, 12.0, c=wood, y=0.75, people=(None, "#d0b060"))
    s._add("sphere", [-11, -0.75, 12], [1.6, 0.9, 5.2], dict(c="#c04a3a", metal=0.4, rough=0.4))
    for (px, pz, h) in [(-6.6, -4.6, 6), (6.9, -3.4, 5), (-8.5, 9.2, 4.5)]:
        s.box(px, 0.8, pz, 1.2, 0.8, 1.2, terr); s.palm(px, pz, h=h, y=1.4, lean=6 if px < 0 else -8)
    s.shot("ext", [24, 12, 31], [2, 2.6, 1], fov=42)
    s.shot("int", [9, 12, 17], [1, 1.2, 1.5], fov=44, hide=["roof"])

def az406():
    s = Scene("az_wreck", env=SPACE)
    s.ground("#3c3836", pat="plate", c2="#343130", ps=8)
    rust, gun, haz, pinkc = "#7a4a34", "#4a4c52", "#e0b020", "#ff4aa0"
    s.dome(0, 0, 0, 80, 34, "#8ac0e0", a=0.025, tag="dome")
    s.ring(0, 0.3, 0, 80, 0.8, gun)
    # the freighter hull section: a half-pipe nave
    s.box(0, 0, 0, 28, 0.15, 14, gun, pat="plate", c2="#2e3034", ps=2)
    s.box(0, 0.16, 0, 28, 0.02, 2.0, haz, pat="stripes", c2="#1a1a1a", ps=1.0)
    bk.barrel(s, 0, 0, 28, 7, [rust, gun, rust, "#5a3a2a"], n=14, kw_fn=lambda i: dict(pat="plate", c2="#2a2422", ps=3))
    for x in (-14, -7, 0, 7, 14):
        s.ring(x, 0, 0, 14.6, 0.3, haz if x in (-7, 7) else gun, r=[0, 0, 90], tag="roof")
    s.box(14, 0, -3.6, 0.3, 6.2, 6.5, rust); s.box(-14, 0, 0, 0.3, 6.9, 13.6, gun, tag="back")
    # engine-bell stage
    for (x, d, c) in [(-13.6, 9.5, "#ff4aa0"), (-13.3, 7.0, "#ff7ac0"), (-13.0, 4.5, "#ffd0e8")]:
        s.ring(x, 3.6, 0, d, 0.25, c, e=5, r=[0, 0, 90])
    s.stage(-9.5, 0, 7, "#2a2c30", h=0.6, rim=pinkc, glow=5)
    s.dancer(-9.5, 0, "#b07aff", y=0.6, veil="#b07aff"); s.light(-9.5, 3.2, 0, c=pinkc, e=5, rng=9)
    # low-gravity room dancers on tethered float discs
    for (x, z, c) in [(-2, 2.2, "#4ae0a0"), (4, -1.5, "#ff7a9a")]:
        s.cyl(x, 1.7, z, 1.5, 0.1, "#2a2c30"); s.ring(x, 1.7, z, 1.5, 0.06, c, e=5); s.cyl(x, 0.15, z, 0.04, 1.55, haz)
        s.dancer(x, z, c, y=1.8, arms="out", veil=c)
    # tables: squid patrons and off-duty guards
    for (tx, tz, cs) in [(-3.5, -2.8, ("#c0a040", "#d0d4dc", "#d0d4dc")), (1, 3.4, ("#9a2a4a", "#d0d4dc")), (6, 2.4, ("#3a9a6a", "#d0d4dc", "#d0d4dc")), (0.5, -1.4, ("#d0d4dc",))]:
        s.table(tx, tz, c=gun, dia=1.1, seats=3, seat_c="#2a2c30", people=cs)
    # wing-spar bar
    s.bar(-5, -5.6, 7, -5.6, c=gun, top=haz, shelf="#2a2c30", shelf_side=-0.4)
    s.stools(-4.5, -4.6, 6.5, -4.6, 7, c="#2a2c30", people=("#d0d4dc", None, "#8a6a4a", None, "#d0d4dc"))
    s.person(1, -6.2, "#c06a3a")
    # cockpit nose: the officers' mess up a stair
    s.box(11.5, 0, 2, 5, 2.4, 9.5, gun, pat="plate", c2="#2e3034", ps=2)
    for i in range(6):
        s.box(8.6 - i * 0.5, 0, 3.5, 0.5, 2.4 - i * 0.4, 2.2, "#3a3c42")
    s._add("sphere", [14.2, 2.4, 2], [11, 9, 9.5], dict(c="#8ad0f0", a=0.2, hemi=True, r=[0, 0, -90]))
    s.table(11.6, 2, c=haz, y=2.4, dia=1.3, seats=3, people=("#e8e8f0", "#e8e8f0")); s.light(11.6, 4.6, 2, c="#7ad0ff", e=2, rng=6)
    # bolted-on cargo boxes: card room and bottle store
    for (x, c) in [(-6, "#3a6a8a"), (2.5, haz)]:
        s.room(x - 3.5, -12, x + 3.5, -7.2, 3, c, floor=gun, open_sides="s", wkw=dict(pat="stripes", c2="#00000000" if False else "#2a2a2a", ps=0.6), cut="")
        s.box(x, 3, -9.6, 7.3, 0.2, 5, c, tag="roof")
    s.table(-6, -9.8, c="#2a6a3a", dia=1.6, seats=4, seat_c="#2a2c30", people=("#d0d4dc", "#9a2a4a", "#8a6a4a")); s.light(-6, 2.4, -9.8, c="#a0ffb0", e=2, rng=5)
    for i in range(6):
        s.cyl(0.5 + (i % 3) * 1.4, 0.1, -10.6 + (i // 3) * 1.5, 1.0, 1.3, ["#6a4a30", "#3a6a8a"][i % 2])
    s.light(0, 5.5, 0, c="#ffb080", e=1.6, rng=14)
    # outside: airlock ring door, yard fence, guards, searchlight mast, bunkhouses 21-24
    s.ring(3, 2.0, 7.2, 4.4, 0.35, haz, e=1.5, r=[90, 0, 0], tag="cut")
    for i in range(9):
        s.cyl(-9 + i * 3, 0, 15, 0.12, 1.8, gun)
    s.box(3, 1.5, 15, 24, 0.08, 0.08, haz); s.box(3, 0.8, 15, 24, 0.08, 0.08, haz)
    for (x, z) in [(6.5, 10), (7.6, 10.6), (-1, 11), (-2, 10.2)]:
        s.person(x, z, "#d0d4dc")
    s.box(-13, 0, 12, 0.8, 11, 0.8, gun); s.box(-13, 11, 12, 2, 1.2, 2, haz)
    s._add("cyl", [-8, 6.2, 9.5], [0.3, 13, 0.3], dict(c="#fff0c0", top=14, a=0.07, e=1.2, r=[0, 0, 55], tag="cut"))
    for i in range(4):
        s.box(20 + (i % 2) * 7.5, 0, -8 + (i // 2) * 9, 6.5, 3.2, 7.5, "#6a6c72"); s.box(20 + (i % 2) * 7.5, 1.6, -4.2 + (i // 2) * 9, 1.4, 1.0, 0.1, haz, e=1.5)
    s.shot("ext", [22, 12, 33], [1, 3.5, 0], fov=44)
    s.shot("int", [3, 15, 19], [-1, 1.5, -1.5], fov=46, hide=["cut", "roof", "dome"])

def wedge(s, wall, floor_c, fkw, trim):
    """Station wedge room: door end at z=-25 (15 m wide), glass end at z=25 (53 m wide), 14 m tall."""
    for i in range(10):
        z = -25 + i * 5 + 2.5
        w = 15 + (53 - 15) * (z + 25) / 50
        s.box(0, 0, z, w, 0.15, 5.02, floor_c, **fkw)
    L = math.hypot(19, 50)
    ang = math.degrees(math.atan2(19, 50))
    s._add("box", [-17, 7, 0], [0.5, 14, L], dict(c=wall, r=[0, -ang, 0]))
    s._add("box", [-16.7, 0.8, 0], [0.5, 1.6, L], dict(c=trim, r=[0, -ang, 0]))
    s.room(-7.5, -25.2, 7.5, -24.8, 14, wall, doors=[("n", 0, 4, 4)], open_sides="sew", cut="", t=0.5)
    s.box(0, 0, 25, 53, 14, 0.15, "#9ad0ff", a=0.1)
    for i in range(8):
        s.box(-26.5 + i * 53 / 7, 0, 25, 0.3, 14, 0.4, trim)
    s.box(0, 13.6, 25, 53, 0.5, 0.5, trim)

def ring_station():
    s = Scene("stn_longpour", env=dict(SPACE, sun=[-25, 160], ambient=0.45))
    velvet, brass, wood, marble = "#8a1a2a", "#d0a850", "#6a4a32", "#e8e4dc"
    wedge(s, "#4a3a34", wood, dict(pat="planks", c2="#553a26", ps=1.6), brass)
    # the gas giant and its ring out of the window
    s.ball(-60, -190, 520, 420, "#d8b080", pat="stripes", c2="#b07a50", ps=30, e=0.12)
    s.ring(-60, 20, 520, 720, 50, "#e8d8b0", r=[14, 0, 8], a=0.4, e=0.25)
    # band shell stage against the glass, marble dance floor before it
    s.box(0, 0, 21.5, 14, 0.7, 5.5, "#2a1c16"); s.box(0, 0.16, 15.5, 16, 0.03, 6.5, marble, pat="checker", c2="#8a8a92", ps=1.6)
    for i in range(7):
        s.ring(0, 0.7, 23.5 - i * 0.02, 14 - i * 1.6, 0.14, [brass, "#ff9a6a"][i % 2], e=3, r=[90, 0, 0])
    s.cyl(3.5, 0.7, 22, 1.4, 0.8, "#8a4a2a"); s.cyl(4.6, 0.7, 21.6, 0.9, 1.0, "#8a4a2a"); s.cyl(-3, 0.7, 21, 0.05, 1.5, brass); s.cyl(-1.5, 0.7, 21, 0.05, 1.5, brass)
    s.dancer(0, 20.6, "#ffd24a", y=0.7, veil="#ffd24a")
    for (x, c) in [(-9, "#ffd24a"), (9, "#ff5a8a")]:
        s.cyl(x, 0.15, 20, 1.8, 1.4, marble); s.ring(x, 1.55, 20, 1.8, 0.07, brass, e=3); s.dancer(x, 20, c, y=1.55, veil=c)
    for i, (x, z) in enumerate([(-3, 15.5), (2.5, 14.5), (0, 17)]):
        s.dancer(x, z, ["#e8e4dc", "#b07aff", "#4ae0d0"][i], y=0.2, glow=0.5, arms="out")
    # island bar under a ring chandelier
    s.ring(0, 1.1, 0, 8.5, 0.5, "#3a2418"); s.ring(0, 1.45, 0, 8.7, 0.3, marble); s.cyl(0, 0.15, 0, 3.0, 2.8, "#2a1c16")
    for k in range(3):
        for i in range(12):
            a = math.radians(i * 30 + k * 10)
            s.cyl(math.cos(a) * 1.6, 1.4 + k * 0.5, math.sin(a) * 1.6, 0.14, 0.36, ["#7bd0c0", "#e0a040", "#c05050", "#80b0e0"][(i + k) % 4], e=1.2)
    s.person(2.4, 0, "#5a7a9a", y=0.15)
    for i in range(12):
        a = math.radians(i * 30 + 15)
        s.cyl(math.cos(a) * 5.4, 0.15, math.sin(a) * 5.4, 0.42, 0.75, velvet)
        if i % 3 != 0:
            s.person(math.cos(a) * 5.4, math.sin(a) * 5.4, ["#3a3a4a", "#8a6a4a", "#5a2a3a"][i % 3], y=0.6, h=1.4)
    for (d, y) in [(9, 9.5), (6, 8.5), (3, 7.5)]:
        s.ring(0, y, 0, d, 0.16, brass, e=4)
    s.cyl(0, 9.5, 0, 0.12, 4.5, brass); s.light(0, 6.5, 0, c="#ffd090", e=5, rng=18)
    # horseshoe mezzanine of velvet booths down the wall, stair at the door end
    for i in range(6):
        z = -19 + i * 6.5
        x = -(7.5 + 19 * (z + 25) / 50) + 3.4
        s.box(x, 4.6, z, 6, 0.25, 6.4, "#2a1c16"); s.box(x + 2.9, 4.85, z, 0.08, 0.9, 6.4, brass, a=0.6)
        s.cyl(x + 2.6, 0.15, z + 2.8, 0.3, 4.5, brass)
        s.box(x - 1.6, 4.85, z, 1.0, 1.3, 4.2, velvet); s.box(x, 4.85, z, 1.2, 0.75, 1.6, "#2a1c16"); s.ball(x, 5.7, z, 0.22, "#ffb060", e=5)
        if i % 2 == 0:
            s.person(x - 0.9, z + 1.2, "#3a3a4a", y=5.1, h=1.35); s.person(x - 0.9, z - 1.2, "#5a2a3a", y=5.1, h=1.35)
    for i in range(10):
        s.box(-3.5 - i * 0.55, i * 0.46, -22.5, 0.6, 0.46, 2.4, "#2a1c16")
    # birdcage swings hung from the ceiling
    for (x, z, c) in [(9, 3, "#4ae0d0"), (13, 10, "#ff8a4a")]:
        s.cyl(x, 3.2, z, 1.7, 0.1, brass); s.cyl(x, 3.3, z, 1.7, 2.6, brass, a=0.2); s.cone(x, 5.9, z, 1.8, 0.8, brass, top=0.05); s.cyl(x, 6.7, z, 0.05, 7.3, brass)
        s.dancer(x, z, c, y=3.3)
    for (tx, tz) in [(8, -8), (12, -2), (-6, 9), (17, 17), (-13, 14)]:
        s.table(tx, tz, c="#2a1c16", y=0.15, seats=3, seat_c=velvet, people=("#3a3a4a", "#8a6a4a")); s.ball(tx, 1.05, tz, 0.2, "#ffb060", e=5)
    s.light(0, 5, 18, c="#ffb080", e=5, rng=16); s.light(-12, 8, 5, c="#ff8a6a", e=3, rng=16); s.light(10, 6, -5, c="#ffd0a0", e=3, rng=16)
    s.shot("ext", [27, 24, -30], [-3, 0, 7], fov=52, exposure=1.3)
    s.shot("int", [17, 7, 2], [-5, 3, 19], fov=58, exposure=1.3)

def dark_station():
    s = Scene("stn_undertow", env=dict(SPACE, sun=[-25, 200], ambient=0.35, sun_color="#ffb0a0"))
    ox, gun, redg = "#5a1418", "#3a3c44", "#ff2a3a"
    wedge(s, "#26262c", "#3a2216", dict(pat="diamond", c2="#1a1210", ps=2.0), ox)
    s.ball(60, -330, 480, 620, "#a03a26", pat="cobble", c2="#7a2a1c", ps=60, e=0.1)
    # the pit: ring tiers round a turning stage
    for (d, h, c) in [(19, 0.5, gun), (15, 0.25, "#2a2a30")]:
        s.cyl(0, 0.15, 4, d, h, c)
    s.cyl(0, 0.15, 4, 11, 0.5, "#16161a"); s.ring(0, 0.66, 4, 15, 0.1, redg, e=5); s.ring(0, 0.9, 4, 19, 0.1, ox, e=3)
    s.stage(0, 4, 5.5, "#101014", y=0.15, h=0.9, rim=redg, glow=6)
    s.cyl(0, 1.05, 4, 0.12, 11, "#c0c0c8", metal=0.9, rough=0.2)
    s.dancer(0.7, 4, "#ff5a6a", y=1.05, veil="#ff2a3a"); s.dancer(-1.4, 5.2, "#b07aff", y=1.05, arms="out")
    for i in range(14):
        a = math.radians(i * 360 / 14)
        s.box(math.cos(a) * 8.6, 0.65, 4 + math.sin(a) * 8.6, 1.0, 0.55, 2.4, ox, ry=-math.degrees(a))
        if i % 2 == 0:
            s.person(math.cos(a) * 8.2, 4 + math.sin(a) * 8.2, ["#3a3a4a", "#6a5a4a", "#4a2a3a"][i % 3], y=0.8, h=1.35)
    s.light(0, 5, 4, c=redg, e=6, rng=13)
    # serpentine bar along the wall
    for i in range(9):
        z = -16 + i * 3.6
        x = -(7.5 + 19 * (z + 25) / 50) + 3.5 + math.sin(i * 1.1) * 1.2
        s.box(x, 0.15, z, 1.0, 1.1, 3.8, gun, ry=math.cos(i * 1.1) * 18); s.box(x, 1.25, z, 1.2, 0.08, 3.9, redg, e=1.5, ry=math.cos(i * 1.1) * 18)
        s.cyl(x + 1.4, 0.15, z, 0.38, 0.75, "#16161a")
        if i % 2 == 1:
            s.person(x + 1.4, z, ["#3a3a4a", "#6a5a4a"][i % 4 // 2], y=0.6, h=1.4)
        for k in range(3):
            s.cyl(x - 1.8, 1.4 + k * 0.6, z, 0.14, 0.36, ["#ff5a6a", "#ffb060", "#b07aff"][k], e=1.5)
    s.person(-14.5, -2, "#c8c8d0", y=0.15)
    # glass smugglers' booths cantilevered at the window, red-lit silhouette dancers between
    for i, x in enumerate((-20, -10, 10, 20)):
        s.box(x, 0.15, 22, 6, 0.6, 5, gun); s.box(x, 0.75, 22, 6, 3, 5, "#ffb0b0", a=0.12); s.box(x, 0.75, 22, 1.4, 0.75, 1.4, "#16161a")
        s.person(x - 1.2, 22, "#2a2a30", y=0.75); s.person(x + 1.2, 22.4, "#4a2a3a", y=0.75); s.ball(x, 1.6, 22, 0.2, redg, e=6)
    for x in (-15, 15):
        s.box(x, 0.15, 24, 2.6, 5, 0.15, "#ff6a6a", e=1.2); s.person(x, 23.5, "#0a0a0a", y=0.15, arms="up")
    # crate loft: the contraband mezzanine with a synth-and-bass cage
    for (x, y, z, c) in [(12, 0.15, -8, "#3a4a5a"), (15, 0.15, -3, ox), (12.6, 2.75, -6.5, gun), (17, 0.15, -9, "#4a4a30")]:
        s.box(x, y, z, 6, 2.6, 2.6, c, pat="stripes", c2="#1a1a1e", ps=0.6, ry=(x * 7) % 20)
    s.box(13, 5.35, -6, 9, 0.2, 6, gun, pat="grid", c2="#16161a", ps=0.8)
    s.cyl(13, 5.55, -6, 5.5, 2.6, "#c0c0c8", a=0.15); s.table(13, -6, c="#16161a", y=5.55, dia=1.2, seats=3, seat_c=ox, people=("#2a2a30", "#4a2a3a"))
    s.light(13, 8, -6, c="#b07aff", e=3, rng=9)
    for i in range(8):
        s.box(8.2 + i * 0.5, 0.15 + i * 0.65, -2.2, 0.5, 0.1, 1.2, gun)
    for (tx, tz) in [(8, 14), (-9, 15), (14, 8), (-4, -12)]:
        s.table(tx, tz, c="#16161a", y=0.15, seats=3, seat_c=ox, people=("#3a3a4a", "#6a5a4a")); s.ball(tx, 1.05, tz, 0.2, redg, e=6)
    for z in (-10, 5, 18):
        s.ring(0, 11, z, 12, 0.12, ox, e=4)
    s.light(0, 8, -8, c="#ff8a7a", e=3, rng=18); s.light(-10, 6, 12, c="#ff5a5a", e=3, rng=16); s.light(12, 6, 16, c="#ff9a8a", e=3, rng=16)
    s.light(0, 12, 0, c="#ffb0a0", e=6, rng=40); s.light(0, 12, 16, c="#ff8a8a", e=5, rng=30)
    s.shot("ext", [26, 25, -28], [-3, 0, 7], fov=52, exposure=1.9, ambient=1.0)
    s.shot("int", [7, 6.5, -19], [-3, 1.5, 8], fov=62, exposure=1.9, ambient=1.0)

def home():
    s = Scene("home_club", env=dict(sky_top="#4a7ab8", sky_horizon="#f0d8b0", ground="#c9a46a", sun=[-40, 30], sun_energy=1.2, ambient=0.8))
    s.ground("#c9a46a")
    wood, velvet, brass, blue = "#6a4a32", "#7a1a2a", "#d0a850", "#4a8aff"
    s.round_room(0, 0, 33.6, 9, "#5a3a2a", floor=wood, door_deg=90, door_w=14, seg=36, fkw=dict(pat="planks", c2="#553a26", ps=1.8), cut_from=5, cut_to=175)
    # floor inlay rings and the centre stage with the band, plus the piano and sax players
    s.cyl(0, 0.13, 0, 15, 0.02, "#e8e4dc", pat="checker", c2="#16161a", ps=1.6); s.ring(0, 0.16, 0, 15.2, 0.12, brass, e=1.5); s.ring(0, 0.16, 0, 22, 0.08, brass, e=1.0)
    s.stage(0, 0, 7, "#2a1c16", h=0.6, rim=brass, glow=3)
    s.band(0, 0, y=0.6, colors=("#16161a", "#16161a", "#16161a"), spread=1.6)
    s.box(-5.5, 0.15, -2, 1.6, 1.3, 2.6, "#16161a", ry=20)
    # bottle chandelier ring and mirror ball
    for (d, y) in [(9, 6.4), (6, 6.9)]:
        s.ring(0, y, 0, d, 0.1, brass)
        for i in range(int(d * 3)):
            a = math.radians(i * 360 / int(d * 3))
            s.cyl(math.cos(a) * d / 2, y - 0.45, math.sin(a) * d / 2, 0.13, 0.4, ["#7bd0c0", "#e0a040", "#c05050", "#80b0e0"][i % 4], e=2.5)
    s.ball(0, 7.4, 0, 1.1, "#e8e8f0", metal=1.0, rough=0.1); s.light(0, 5.5, 0, c="#ffd090", e=5, rng=16); s.light(0, 4, 3, c=blue, e=2.5, rng=9)
    # dancer podiums with fringe-and-feather dancers
    for (a, c) in [(40, "#ffd24a"), (140, "#ff5a8a"), (250, "#4ae0d0"), (300, "#b07aff")]:
        ar = math.radians(a)
        x, z = math.cos(ar) * 8.6, math.sin(ar) * 8.6
        s.cyl(x, 0.15, z, 1.7, 0.9, "#2a1c16"); s.ring(x, 1.06, z, 1.7, 0.07, brass, e=3); s.dancer(x, z, c, y=1.05, veil=c)
    # bar (kept where it is), booths round the wall with drapes, tables
    s.bar(-13.5, -8, -13.5, 5, c="#4a2e1c", top=brass, shelf="#2a1c16", shelf_side=-0.45)
    s.stools(-12.3, -7.5, -12.3, 4.5, 8, c=velvet, people=("#8a6a4a", None, "#a05a3a", None, None, "#8a6a4a"))
    s.person(-14.4, -1.5, "#8a6a3a", h=1.94); s.box(-15.6, 5.2, -1.5, 0.1, 1.6, 3.2, "#ff5a8a", e=4)
    for i in range(9):
        a = math.radians(-70 + i * 22)
        x, z = math.cos(a) * 14.6, math.sin(a) * 14.6
        s.box(x, 0.15, z, 1.0, 1.3, 3.4, velvet, ry=-math.degrees(a)); s.box(math.cos(a) * 13.0, 0.15, math.sin(a) * 13.0, 1.2, 0.75, 1.4, "#2a1c16", ry=-math.degrees(a)); s.ball(math.cos(a) * 13.0, 1.0, math.sin(a) * 13.0, 0.2, "#ffb060", e=5)
        s.box(math.cos(a) * 16.3, 3, math.sin(a) * 16.3, 0.15, 6, 2.2, ["#7a1a2a", "#2a3a6a"][i % 2], ry=-math.degrees(a))
        if i % 2 == 0:
            s.person(math.cos(a) * 13.9, math.sin(a) * 13.9 + 0.8, "#8a6a4a", y=0.5, h=1.35)
    for (tx, tz) in [(6, 10), (-5, 11), (11, -5), (-3, -11)]:
        s.table(tx, tz, c="#2a1c16", y=0.12, seats=3, seat_c=velvet, people=("#a05a3a", "#8a6a4a")); s.ball(tx, 1.0, tz, 0.2, "#ffb060", e=5)
    # door vestibule with a velvet rope, wall of instruments
    for x in (-2.6, 2.6):
        s.cyl(x, 0.12, 14.2, 0.14, 1.0, brass); s.box(x, 0.12, 15.6, 0.5, 3.4, 2.0, "#4a2e1c", tag="cut")
    s.box(0, 0.95, 14.2, 5.2, 0.08, 0.08, velvet)
    for i in range(5):
        a = math.radians(200 + i * 9)
        s.box(math.cos(a) * 16.3, 3.2, math.sin(a) * 16.3, 0.12, 1.6, 0.6, brass, ry=-math.degrees(a), e=0.6)
    s.shot("ext", [20, 17, 26], [0, 1.5, 0], fov=46, hide=["cut"], exposure=1.1)
    s.shot("int", [9, 5, 13], [-3, 1.8, -3], fov=60, hide=["cut"], exposure=1.2)

tide(); az406(); ring_station(); dark_station(); home()
