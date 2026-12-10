from bk import *
import math
RED_ENV = dict(sky_top="#6a4a5a", sky_horizon="#e8a880", ground="#7a3a2a", sun=[-32, 40], sun_color="#ffd0a0", sun_energy=1.5, ambient=0.9)

def crown():
    s = Scene("red_crown", env=RED_ENV)
    s.ground("#6e3226", pat="cobble", c2="#763a2c", ps=6)
    st, base, tile, beam, terr = "#ead9bf", "#b89878", "#b8623a", "#4a3020", "#b5532f"
    # courtyard floor
    s.box(0, 0, 0, 32, 0.12, 28, tile, pat="checker", c2="#8a4428", ps=2.4)
    # back wing (bar under, flats over)
    s.room(-16, -14, 16, -6, 4.5, st, open_sides="s", cut="")
    for i in range(9):
        s.cyl(-16 + i * 4, 0, -6, 0.6, 4.5, st)
    s.box(0, 4.5, -10, 32, 0.3, 8.6, beam)
    s.box(0, 4.8, -10.3, 32, 3.4, 7.4, st, tag="bk")
    s.box(0, 4.8, -5.9, 32, 0.15, 1.6, beam, tag="bk"); s.box(0, 4.95, -5.2, 32, 0.9, 0.1, beam, tag="bk")
    for i in range(6):
        s.box(-13 + i * 5.2, 5.4, -6.58, 1.4, 2.0, 0.1, "#ffcf80", e=1.6, tag="bk")
    s.gable(0, 8.2, -10.3, 8.6, 2.2, 33, terr, ry=90, tag="bk", pat="stripes", c2="#9a4426", ps=0.6)
    # side wings with arcades and balconies
    for sx, z1 in ((-1, 8), (1, 14)):
        x0, x1 = (9, 16) if sx > 0 else (-16, -9)
        s.room(x0, -6, x1, z1, 4.5, st, open_sides="w" if sx > 0 else "e", cut="s" if sx > 0 else "")
        for z in range(-2, z1, 4):
            s.cyl(9 * sx, 0, z, 0.6, 4.5, st)
        cz, d = (-6 + z1) / 2, z1 + 6
        s.box(12.5 * sx, 4.5, cz, 7.4, 0.3, d, beam)
        s.box(12.9 * sx, 4.8, cz, 6.2, 3.2, d, st, tag="up")
        s.box(8.9 * sx, 4.8, cz, 1.8, 0.15, d, beam); s.box(8.1 * sx, 4.95, cz, 0.1, 0.9, d, beam)
        for z in range(-3, z1 - 1, 4):
            s.box(9.75 * sx, 5.3, z, 0.1, 2.0, 1.3, "#ffcf80", e=1.6, tag="up")
        s.gable(12.9 * sx, 8.0, cz, 6.8, 2.0, d + 0.6, terr, tag="up", pat="stripes", c2="#9a4426", ps=0.6)
    # corner tower and gate wall
    s.box(-13, 0, 11, 6, 13, 6, st); s.cone(-13, 13, 11, 9.4, 3, terr, seg=4, r=[0, 45, 0])
    for y in (5, 8.5):
        s.box(-13, y, 14.03, 1.2, 2, 0.1, "#ffcf80", e=1.8)
    s.room(-10, 13.8, 9, 14.2, 4.2, st, doors=[("s", 0, 4.5, 3.6)], open_sides="new", cut="s", t=0.5)
    s.box(0, 4.2, 14, 6.5, 1.0, 0.7, st, tag="cut"); s.gable(0, 5.2, 14, 6.5, 1.0, 0.9, terr, ry=0, tag="cut")
    # fountain bandstand in the courtyard
    s.cyl(0, 0.1, 2, 9.4, 0.35, base); s.ring(0, 0.5, 2, 8.6, 0.5, "#4ad0d0", e=1.2)
    s.stage(0, 2, 7, "#8a4428", h=0.7, rim="#ffd27a")
    s.band(0, 1.4, y=0.7, colors=("#2a2a3a", "#7a2a3a", "#d0b060"))
    s.box(0, 0.7, 3.4, 2.0, 0.9, 0.8, "#2a1c12"); s.box(0, 1.6, 3.4, 1.6, 0.06, 0.6, "#ff5a8a", e=2)
    # squid cyborg tables, locals, fixer
    for (tx, tz, c) in [(-5.5, 8.5, "#9a2a4a"), (5.5, 8.5, "#6a4ac0"), (-6, -2.5, "#d0b040"), (6, -2.5, "#8ad0e0")]:
        s.table(tx, tz, c=beam, dia=1.5, seats=4, people=(c, "#a05a3a", None, c))
    s.bar(-11, -11.5, 9, -11.5, c="#6a3a22", top="#2a1c12", shelf=beam, shelf_side=-1)
    s.stools(-10, -10.2, 8, -10.2, 9, people=("#a05a3a", None, "#c08a4a", None, None, "#a05a3a"))
    s.person(-2, -12.4, "#e8e0d0"); s.person(-13.5, -10.5, "#7a2040")
    s.box(-13.8, 0, -12.5, 3.2, 1.2, 2.4, "#5a2030"); s.light(-13.5, 2.6, -11.5, c="#ff5a6a", e=1.5, rng=5)
    # dancers: balconies and courtyard plinths
    for (dx, dz, c) in [(-8.9, 2, "#ff5a8a"), (8.9, 2, "#ffd24a"), (-8.9, -3.5, "#b07aff"), (8.9, 7, "#4ae0d0")]:
        s.dancer(dx, dz, c, y=4.95, veil=c)
    for (dx, dz, c) in [(-5.4, 2, "#ff8a4a"), (5.4, 2, "#ff5a8a")]:
        s.cyl(dx, 0.1, dz, 1.5, 0.8, base); s.dancer(dx, dz, c, y=0.9, arms="out", veil=c)
    for i in range(5):
        z = -4 + i * 3.6
        s.string_lights(-8, 7.6, z, 8, 7.6, z + 1.2, n=12, sag=1.2, c=["#ffd27a", "#ff9a6a"][i % 2])
    s.light(0, 5, 2, c="#ffc070", e=2.5, rng=16); s.light(0, 3.4, -10, c="#ffb060", e=2.5, rng=14)
    s.shot("ext", [24, 15, 36], [0, 4, 0], fov=40, sun_energy=1.15)
    s.shot("int", [6, 21, 27], [0, 1.5, -2], fov=44, hide=["cut", "bk"])

def pilgrims():
    s = Scene("red_pilgrims", env=dict(RED_ENV, sun=[-40, -30]))
    s.ground("#c9ae7e", pat="cobble", c2="#c0a270", ps=6)
    pl, band, stone, cloth = "#d8c08e", "#b9925a", "#a89878", ["#b85a3a", "#d8a040", "#6a8a9a", "#e8e0d0"]
    # long hall
    s.room(-9, -8, 4, 8, 5, pl, floor=stone, doors=[("s", -3, 2.4, 3.2)], open_sides="e", fkw=dict(pat="cobble", c2="#8a7a5e", ps=2.2), roof=pl, cut="s")
    s.box(-2.5, 4.4, 8.2, 13.6, 0.5, 0.15, band, tag="cut")
    # round domed story room on the east end
    s.round_room(7, 0, 11, 5, pl, floor="#8a5a3a", door_deg=180, door_w=70, roof=pl, roof_h=4.0, fkw=dict(pat="weave", c2="#c08a4a", ps=2.5), cut_from=10, cut_to=170)
    s.ball(7, 9.2, 0, 1.2, "#ffd890", e=3, tag="roof")
    s.ring(7, 0.45, 0, 6.4, 0.45, band); s.cyl(7, 0.1, 0, 1.4, 0.5, stone); s.cone(7, 0.6, 0, 0.9, 0.7, "#ff9a3a", top=0.2, e=5)
    s.light(7, 1.8, 0, c="#ff9a4a", e=3, rng=9)
    s.person(7, -3.3, "#e8e0d0", y=0.5, h=1.5)
    for i in range(6):
        a = math.radians(20 + i * 55)
        s.person(7 + math.cos(a) * 3.2, math.sin(a) * 3.2, cloth[i % 3], y=0.4, h=1.3)
    # hall: bar, long benches, low dais with lamp dancers
    s.bar(-8.2, -5.5, -8.2, 3, c="#8a6a48", top=band, shelf="#6a4a2e", shelf_side=-0.4)
    s.person(-7.6, -1, "#c9ae7e")
    for z in (-3.5, 0.5):
        s.box(-2, 0.1, z, 6, 0.75, 1.0, "#7a5a3a"); s.box(-2, 0.1, z - 0.9, 6, 0.42, 0.4, "#5a4028"); s.box(-2, 0.1, z + 0.9, 6, 0.42, 0.4, "#5a4028")
        for i in range(4):
            s.person(-4.2 + i * 1.5, z + 0.9, cloth[i % 4], y=0.3, h=1.35)
    s.stage(-1, 5.2, 5, stone, h=0.45, rim="#ffd890", glow=1.5)
    for (dx, dz) in [(-2.2, 5.0), (0.2, 5.6), (-0.9, 4.0)]:
        s.dancer(dx, dz, "#f0e6d0", y=0.45, glow=0.5, arms="out", veil="#e8d0a0"); s.ball(dx + 0.7, 1.7, dz, 0.28, "#ffd27a", e=6)
    # roof terrace: pilgrim cells and awnings, outside stair
    for i in range(3):
        s.box(-7 + i * 4.2, 5.3, -5.6, 3.8, 2.6, 4.2, pl, tag="roof"); s.box(-7 + i * 4.2, 5.3, -3.45, 1.1, 2.0, 0.1, cloth[i], tag="roof")
        s.dome(-7 + i * 4.2, 7.9, -5.6, 3.2, 1.0, pl, tag="roof")
    for i, c in enumerate(cloth[:3]):
        s._add("box", [-6.5 + i * 4.2, 8.0, 3.6], [3.6, 0.05, 6.5], dict(c=c, r=[8, 0, 0], tag="roof"))
        for px in (-1.6, 1.6):
            s.cyl(-6.5 + i * 4.2 + px, 5.3, 6.6, 0.12, 2.3, "#6a4a2e", tag="roof")
    for i in range(10):
        s.box(-10.6, i * 0.53, 7 - i * 1.3, 2.0, 0.53, 1.3, stone)
    s.box(-10.6, 0, -6.5, 2.0, 5.3, 2.8, stone)
    # shrine by the door, prayer cloth lines to a pole
    s.box(1.5, 0, 9.4, 1.6, 2.2, 1.2, stone); s.dome(1.5, 2.2, 9.4, 1.6, 0.8, pl); s.ball(1.5, 1.2, 10.0, 0.35, "#ffd27a", e=5)
    s.cyl(12, 0, 12, 0.25, 9, "#6a4a2e")
    for (x, y, z) in [(-9, 5.3, 8), (4, 5.3, 8), (7, 9.5, 0)]:
        for i in range(12):
            f = (i + 0.5) / 12
            s.box(x + (12 - x) * f, y + (9 - y) * f - math.sin(f * math.pi) * 0.9, z + (12 - z) * f, 0.5, 0.6, 0.04, cloth[i % 4], ry=30)
    s.light(-2, 3.8, 0, c="#ffd090", e=2.5, rng=12)
    s.shot("ext", [20, 12, 25], [1, 4, 0], fov=40)
    s.shot("int", [4, 19, 21], [1, 0.8, -0.5], fov=44, hide=["cut", "roof"])

def sootwell():
    s = Scene("red_sootwell", env=dict(RED_ENV, sky_top="#3a2a34", sky_horizon="#b0603a", sun=[-14, 50], sun_energy=1.0, ambient=0.6, fog="#6a3a2a", fog_density=0.006))
    s.ground("#3a2a26", pat="plate", c2="#2a1e1a", ps=4)
    rust, soot, iron, neon = "#8c5a40", "#2e2622", "#4a4440", "#ff5a2a"
    # furnace drum with the stack
    s.round_room(0, 0, 14, 9, rust, floor=iron, door_deg=90, door_w=44, wkw=dict(pat="plate", c2="#5a3424", ps=3), fkw=dict(pat="plate", c2="#2a2624", ps=2), cut_from=15, cut_to=165)
    s.cone(0, 9, 0, 14.6, 4, soot, top=0.3, tag="roof"); s.cyl(0, 13, 0, 4.2, 9, soot, tag="roof"); s.ring(0, 22, 0, 4.4, 0.35, neon, e=6, tag="roof")
    s.ring(0, 9.1, 0, 14.8, 0.3, iron)
    # ember-grate stage in the old crucible
    s.cyl(0, 0.1, 0, 6.6, 0.25, "#ff6a1a", e=3.5); s.stage(0, 0, 6, soot, h=0.0, rim=neon, glow=5)
    s.cyl(0, 0.3, 0, 5.4, 0.1, iron, pat="grid", c2="#1a1614", ps=0.7, a=0.7)
    s.light(0, 1.5, 0, c="#ff6a2a", e=5, rng=12)
    s.dancer(0, 0, "#ffb040", y=0.4, veil="#ff5a2a"); s.dancer(-1.6, 1.2, "#ff5a8a", y=0.4, arms="out"); s.dancer(1.6, 1.2, "#ffd24a", y=0.4, arms="out")
    # catwalk mezzanine with hanging cage platforms
    s.ring(0, 4.6, 0, 12.4, 0.75, iron)
    for i in range(12):
        a = math.radians(i * 30)
        s.cyl(math.cos(a) * 5.0, 4.7, math.sin(a) * 5.0, 0.07, 1.0, "#c0a040")
    for i, c in enumerate(["#4ae0d0", "#b07aff", "#ff5a8a"]):
        a = math.radians(210 + i * 60)
        x, z = math.cos(a) * 3.4, math.sin(a) * 3.4
        s.cyl(x, 3.4, z, 1.5, 0.12, iron); s.cyl(x, 3.5, z, 1.5, 2.3, "#c0a040", a=0.22); s.cyl(x, 5.8, z, 0.06, 3.2, iron)
        s.dancer(x, z, c, y=3.5)
    for i in range(5):
        a = math.radians([190, 215, 325, 350, 168][i])
        s.person(math.cos(a) * 5.6, math.sin(a) * 5.6, ["#6a4a3a", "#8a6a4a", "#4a5a6a"][i % 3], y=4.75)
    s.band(0, -5.9, y=4.75, colors=("#2a2422", "#c0a040"), kinds=(0, 1), spread=2.2)
    # lean-to bar hall with a sawtooth roof
    s.room(-14, -8, -5.5, 8, 5, rust, floor=iron, open_sides="e", wkw=dict(pat="plate", c2="#5a3424", ps=3), fkw=dict(pat="plate", c2="#2a2624", ps=2), cut="s")
    for i in range(4):
        s._add("box", [-9.7, 5.9, -6 + i * 4], [8.8, 0.15, 4.4], dict(c=soot, r=[-24, 0, 0], tag="roof")); s.box(-9.7, 5.0, -4.05 + i * 4, 8.6, 1.7, 0.1, "#ffb060", e=1.2, a=0.6, tag="roof")
    s.bar(-12.6, -6, -12.6, 6, c=iron, top="#c0a040", shelf=soot, shelf_side=-0.5)
    s.stools(-11.4, -5.5, -11.4, 5.5, 7, c=soot, people=("#6a4a3a", "#8a6a4a", None, "#4a5a6a", None, "#6a4a3a"))
    s.person(-13.2, 0, "#c0a040")
    s.table(-8, 4.5, c=iron, people=("#8a6a4a", "#6a4a3a")); s.table(-8, -4, c=iron, people=("#4a5a6a",))
    s.light(-10, 3.5, 0, c="#ffb060", e=2.5, rng=10)
    # bunk flats: stacked crew boxes with a stair, and pipes
    for k in range(3):
        s.box(10.5 + (k % 2) * 0.8, k * 3.0, -1 + (k % 2) * 1.2, 7, 2.8, 9, [rust, "#6a4634", "#7a3a2a"][k], pat="stripes", c2=soot, ps=0.7)
        for w in range(3):
            s.box(10.5 + (k % 2) * 0.8 - 2 + w * 2, k * 3.0 + 1.1, 3.55 + (k % 2) * 1.2, 1.0, 1.0, 0.1, ["#ffcf80", "#7ae0ff", "#ffcf80"][(w + k) % 3], e=2.2)
    s.cyl(12, 9, 0, 2.6, 2.2, iron); 
    for i in range(12):
        s.box(15.2, i * 0.5, 5 - i * 0.8, 1.4, 0.12, 0.9, iron)
    for y, z in ((7, -2), (10.5, 1)):
        s._add("cyl", [5.5, y, z], [0.7, 9, 0.7], dict(c=iron, r=[0, 0, 90], metal=0.6))
    # neon over the door
    s.ring(0, 6.5, 7.2, 4.6, 0.22, neon, e=6, r=[90, 0, 0], tag="cut"); s.box(0, 6.2, 7.25, 2.4, 0.5, 0.1, "#ffd24a", e=5, tag="cut")
    s.box(-3.6, 0, 9.5, 0.3, 4.5, 0.3, iron); s.box(-3.6, 3.0, 9.5, 2.2, 1.2, 0.12, "#4ae0d0", e=4)
    s.shot("ext", [21, 12, 31], [0, 8, 0], fov=46)
    s.shot("int", [5, 18, 21], [-2, 2, 0], fov=46, hide=["cut", "roof"])

def highfold():
    s = Scene("red_highfold", env=dict(RED_ENV, sun=[-28, 25]))
    s.ground("#8a5a40", pat="cobble", c2="#82523a", ps=7)
    stone, timber, green, plank = "#a69a88", "#7a5a3c", "#5d6b4f", "#8a6a48"
    # barn: stone base, timber above, pitched green roof
    s.room(-7, -6, 7, 3, 1.3, stone, floor=plank, doors=[("s", 0, 3.2, 1.3)], fkw=dict(pat="planks", c2="#6a4a30", ps=1.5), wkw=dict(pat="cobble", c2="#8a7e6e", ps=1.5), t=0.5, cut="s")
    s.room(-7, -6, 7, 3, 3.2, timber, y=1.3, doors=[("s", 0, 3.2, 1.9)], wkw=dict(pat="planks", c2="#5a4028", ps=1.2), cut="s")
    s.gable(0, 4.5, -1.5, 10.2, 3.2, 15, green, ry=90, tag="roof", pat="stripes", c2="#4a583e", ps=0.5)
    s.box(0, 4.5, -6.02, 14, 0.2, 0.3, timber)
    # hayloft over the back half, with the fiddlers
    s.box(0, 2.7, -4, 13.6, 0.18, 3.8, plank, pat="planks", c2="#6a4a30", ps=1.2)
    for x in (-6, -2, 2, 6):
        s.cyl(x, 0.1, -2.2, 0.22, 2.6, timber)
    s.box(0, 2.9, -2.15, 13.6, 0.9, 0.08, timber, a=0.6)
    s._add("box", [4.6, 1.45, -1.2], [0.7, 0.1, 3.4], dict(c=timber, r=[55, 0, 0]))
    s.band(-2, -4.8, y=2.9, colors=("#5d6b4f", "#b08a5a"), kinds=(2, 1), spread=2.0)
    for x in (3.5, 5.2):
        s.cyl(x, 2.9, -5, 0.8, 1.0, "#6a4a30")
    s.box(-5.5, 2.9, -5, 1.6, 1.0, 1.4, "#d8c070")
    # bar under the loft; line dancers on the barn floor
    s.bar(-5.5, -4.6, 3, -4.6, c=timber, top="#3a2a1e", shelf=None)
    s.person(-1, -5.3, "#5d6b4f"); s.stools(-5, -3.6, 2.5, -3.6, 5, people=("#8a6a48", None, "#a05a3a"))
    s.stage(4.6, 0.8, 3.5, "#6a4a30", h=0.35, rim="#ffd27a", glow=1.5)
    for i, c in enumerate(["#7a9a5a", "#d8b060", "#7a9a5a"]):
        s.dancer(-3.6 + i * 1.8, 0.6, c, y=0.1, glow=0.4, arms="out")
    s.dancer(4.6, 0.8, "#e8d0a0", y=0.45, glow=0.5)
    s.light(0, 3.6, -1, c="#ffc880", e=3, rng=11)
    # round silo snug on the side
    s.round_room(9.6, -2.5, 5.4, 7, stone, floor=plank, door_deg=180, door_w=60, seg=14, wkw=dict(pat="cobble", c2="#8a7e6e", ps=1.5), cut_from=20, cut_to=150)
    s.cone(9.6, 7, -2.5, 6.2, 2.4, green, tag="roof")
    s.table(9.8, -2.5, c=timber, dia=1.3, people=("#a05a3a", "#8a6a48")); s.light(9.6, 2.5, -2.5, c="#ff9a4a", e=2, rng=5)
    # porch with a lean-to roof and rail
    s.box(0, 0, 4.6, 15, 0.3, 3.2, plank, pat="planks", c2="#6a4a30", ps=1.2)
    for x in (-7, -3.5, 3.5, 7):
        s.cyl(x, 0.3, 6, 0.2, 2.9, timber)
    s._add("box", [0, 3.75, 4.5], [15.6, 0.12, 3.8], dict(c=green, r=[14, 0, 0], tag="roof"))
    for (x0, x1) in ((-7, -3.5), (3.5, 7)):
        s.box((x0 + x1) / 2, 1.2, 6, x1 - x0, 0.1, 0.1, timber)
    s.box(-5.3, 0.3, 4.8, 2.4, 0.5, 0.6, timber); s.person(-5.6, 4.8, "#8a6a48", y=0.6, h=1.4)
    s.string_lights(-7, 3.1, 6, 7, 3.1, 6, n=14, sag=0.3)
    # yard: fire ring, log benches, trough, wind pump
    s.ring(1, 0.2, 11, 2.6, 0.3, stone); s.cone(1, 0.1, 11, 1.2, 1.3, "#ff8a2a", top=0.1, e=5); s.light(1, 1.5, 11, c="#ff8a3a", e=3, rng=9)
    for a in (20, 110, 200, 290):
        ar = math.radians(a)
        s._add("cyl", [1 + math.cos(ar) * 3.2, 0.3, 11 + math.sin(ar) * 3.2], [0.55, 2.4, 0.55], dict(c="#6a4a30", r=[90, -a, 0]))
    s.person(1 + 3.2, 11.6, "#5d6b4f", y=0.4, h=1.4); s.person(-1.6, 13.3, "#a05a3a", y=0.4, h=1.4)
    s.box(-8.5, 0, 9, 3, 0.7, 1, timber); s.box(-8.5, 0.6, 9, 2.7, 0.12, 0.7, "#4a8aa0")
    for (px, pz) in ((-12, -3), (-10, -3), (-12, -5), (-10, -5)):
        s._add("cyl", [px + (1 if px < -11 else -1) * 0.25, 5, pz + (1 if pz < -4 else -1) * 0.25], [0.15, 10, 0.15], dict(c=timber, r=[(1 if pz < -4 else -1) * 3, 0, (1 if px > -11 else -1) * 3]))
    for i in range(8):
        s._add("box", [-11 + math.cos(math.radians(i * 45)) * 1.3, 10.3 + math.sin(math.radians(i * 45)) * 1.3, -2.6], [0.5, 2.0, 0.05], dict(c=stone, r=[0, 0, i * 45 - 90]))
    s.shot("ext", [20, 11, 27], [0.5, 2.6, 1], fov=42)
    s.shot("int", [3, 13, 15], [0.5, 1.2, -1.5], fov=46, hide=["cut", "roof"])

def lantern():
    s = Scene("red_lantern", env=dict(sky_top="#0a0a18", sky_horizon="#3a1a2a", ground="#101018", sun=[-50, 30], sun_color="#6a7ab0", sun_energy=0.5, ambient=0.6, glow=1.1, fog="#2a1a2a", fog_density=0.008))
    s.box(0, -0.5, 0, 300, 0.5, 300, "#16161e", rough=0.12, metal=0.5)
    dk, brick, red, cyan, pink = "#1e1e28", "#3a2a2e", "#c02a3a", "#3ae0e0", "#ff3a8a"
    # neighbours make the alley
    s.box(-13.5, 0, -4, 12, 22, 18, "#181820"); s.box(13.5, 0, -6, 12, 17, 18, "#1a1a24"); s.box(0, 0, -17, 40, 26, 8, "#14141c")
    for (x, y) in [(-9, 9), (-11, 14), (10, 7), (12, 12), (-10, 18)]:
        s.box(x, y, 5.03 if x < 0 else 3.03, 1.2, 1.4, 0.1, ["#ffcf80", "#7ae0ff"][int(y) % 2], e=1.5)
    # narrow tower: bar + mezzanine, three floors of flats, roof tank
    s.room(-6, -8, 6, 6, 7, brick, floor="#e8e8e8", doors=[("s", -3.2, 2.2, 3.0)], fkw=dict(pat="checker", c2="#16161a", ps=1.6), wkw=dict(pat="brick", c2="#2a1e22", ps=1.4), cut="s")
    s.box(2, 1.0, 6.05, 5.6, 3.2, 0.12, "#ffb060", e=1.0, a=0.45, tag="cut")
    for k in range(3):
        y = 7 + k * 3.4
        s.box(0, y, -1, 12.4, 3.4, 14.4, brick, tag="roof", pat="brick", c2="#2a1e22", ps=1.4)
        for w in range(3):
            s.box(-3.6 + w * 3.6, y + 1.0, 6.25, 1.6, 1.6, 0.1, ["#ffcf80", "#ff8ab0", "#7ae0ff", "#ffcf80"][(w + k) % 4], e=2.0, tag="roof")
        s.box(0, y + 0.1, 7.0, 11, 0.12, 1.3, dk, tag="roof"); s.box(0, y + 0.2, 7.6, 11, 0.9, 0.06, dk, a=0.5, tag="roof")
        s._add("box", [4.5 - k % 2 * 9, y - 1.6, 7.0], [0.7, 0.1, 4.2], dict(c=dk, r=[0, 90, 0 + (52 if k % 2 == 0 else -52)], tag="roof"))
    s.cyl(-2.5, 17.5, -3, 3.4, 3.2, "#3a3a44", tag="roof"); s.cone(-2.5, 20.7, -3, 3.8, 1.2, "#2a2a34", tag="roof")
    # tall neon sign and awning
    s.box(6.6, 7.5, 5.4, 0.3, 9.5, 1.8, dk, tag="roof"); 
    for i in range(6):
        s.box(6.8, 8 + i * 1.5, 5.4, 0.1, 1.1, 1.2, [pink, cyan][i % 2], e=5, tag="roof")
    s._add("box", [-3.2, 3.6, 7.1], [3.4, 0.1, 2.4], dict(c=red, r=[18, 0, 0], tag="cut")); s.ring(-3.2, 4.6, 6.3, 1.6, 0.12, pink, e=6, r=[90, 0, 0], tag="cut")
    # inside: long bar, red booths, mezzanine, shadow-dancer screen, torch singer
    s.bar(-5.0, -6.5, -5.0, 2.5, c="#2a1a1e", top=red, shelf="#16161a", shelf_side=-0.25)
    s.stools(-3.9, -6, -3.9, 2, 6, c="#16161a", people=("#3a3a4a", None, "#5a2a3a", "#3a3a4a"))
    s.person(-5.4, -2, "#e8e8e8")
    for i in range(3):
        z = -6 + i * 3.4
        s.box(5.0, 0.1, z, 1.2, 1.3, 0.4, red); s.box(5.0, 0.1, z + 2.2, 1.2, 1.3, 0.4, red); s.box(4.6, 0.1, z + 1.1, 1.6, 0.75, 1.1, "#16161a")
        s.person(4.2, z + 0.45, ["#3a3a4a", "#5a2a3a", "#2a3a4a"][i], y=0.3, h=1.35); s.ball(4.6, 0.9, z + 1.1, 0.22, "#ffb060", e=5)
    s.box(-2.5, 3.6, -5.5, 6.6, 0.18, 4.6, dk); s.box(-2.5, 3.8, -3.25, 6.6, 0.9, 0.06, "#c0a040", a=0.5)
    s._add("box", [1.6, 1.85, -4.8], [0.9, 0.1, 5.2], dict(c=dk, r=[0, 90, 44]))
    s.band(-2.8, -6.2, y=3.78, colors=("#2a2a3a", "#5a2a3a"), kinds=(2, 1), spread=2.0)
    s.box(1.5, 0.1, -7.7, 5.5, 3.4, 0.1, "#ffd9a0", e=0.9)
    for i, x in enumerate((0.2, 1.6, 3.0)):
        s.person(x, -7.3, "#0a0a0a", y=0.1, arms=["up", "out", "up"][i])
    s.stage(1.5, -5.4, 3.4, "#16161a", h=0.35, rim=pink, glow=4)
    s.dancer(1.5, -5.4, red, y=0.35, veil=pink)
    s.light(0, 4.5, 0, c="#ff6a8a", e=2.2, rng=10); s.light(1.5, 3, -5, c="#ffd0a0", e=2.5, rng=7); s.light(-3, 3, 9, c=pink, e=3, rng=8)
    s.light(4, 5.5, 2, c=cyan, e=1.2, rng=7)
    # street: noodle cart and puddle glow
    s.box(3.2, 0, 9.5, 2.6, 1.0, 1.2, "#3a3a44"); s._add("box", [3.2, 2.3, 9.5], [3.0, 0.08, 1.8], dict(c="#ffd24a", r=[8, 0, 0], e=1.5)); s.person(3.2, 8.6, "#e8e8e8")
    s.person(-1, 10.5, "#3a3a4a"); s.person(0.4, 11.2, "#5a2a3a")
    s.light(0, 6, 12, c="#ff8ab0", e=4, rng=22); s.light(-6, 14, 12, c="#7ab0ff", e=4, rng=24)
    s.shot("ext", [13, 7, 30], [0, 8.5, 0], fov=48, exposure=1.6)
    s.shot("int", [6.5, 11, 14], [0, 1.5, -2.5], fov=50, hide=["cut", "roof"], exposure=1.3, ambient=0.8)

crown(); pilgrims(); sootwell(); highfold(); lantern()
