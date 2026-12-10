"""The chunk sheet: every chunk once, on a plain wall, with its name."""
from rc import *


def kit():
    s = Scene("kit_sheet", env=RED_ENV)
    s.ground("#6e3226", pat="cobble", c2="#763a2c", ps=6)
    rows = [
        ("doors", -11, [("plank", lambda f, u: door(f, u)), ("arch", lambda f, u: door(f, u, "arch", c="#6a7a8a")),
                       ("double", lambda f, u: door(f, u, "double", c="#8a2e24")), ("shutter", lambda f, u: door(f, u, "shutter")),
                       ("open: walk in", lambda f, u: door(f, u, "open", w=1.6)), ("shrine", lambda f, u: shrine(f, u)),
                       ("crates", lambda f, u: crates(f, u)), ("planter + bench", lambda f, u: (planter(f, u - 0.9), bench(f, u + 0.8)))]),
        ("windows", 0, [("shutter", lambda f, u: window(f, u, 1.0)), ("grille", lambda f, u: window(f, u, 1.0, "grille")),
                        ("lit", lambda f, u: window(f, u, 1.0, "lit")), ("bay", lambda f, u: window(f, u, 1.0, "bay", lit=True)),
                        ("shop glass", lambda f, u: window(f, u, 0.7, "glass", lit=True)), ("balcony", lambda f, u: balcony(f, u, 0.6, cloth=CLOTH[0])),
                        ("AC + vent", lambda f, u: (ac(f, u - 0.6, 1.4), vent(f, u + 0.6, 0.5))), ("mural", lambda f, u: mural(f, u, 0.5))]),
        ("over the door", 11, [("awning", lambda f, u: awning(f, u, 2.6)), ("awning, posts", lambda f, u: awning(f, u, 2.6, c="#d8a040", posts=True)),
                              ("sign", lambda f, u: sign(f, u, 1.6)), ("blade sign", lambda f, u: sign(f, u, 1.0, h=1.6, w=0.7, c=PINK, blade=True)),
                              ("lamp", lambda f, u: lamp(f, u, 2.4)), ("pipes", lambda f, u: (pipe(f, u - 0.5, 0, 3.4), pipe(f, u, 0, 3.4, c=RUST), hpipe(f, u - 0.5, u + 1.2, 2.9))),
                              ("stone foot + corner", lambda f, u: (dado(f, u - 1.4, u + 1.4), quoins(f, u + 1.3, 3.4))), ("ladder", lambda f, u: ladder(f, u, 0, 3.5))]),
    ]
    for name, z, items in rows:
        col = [PLASTER["sand"], PLASTER["lime"], PLASTER["rose"]][(z // 11) + 1]
        s.box(0, 0, z - 0.3, 34, 3.5, 0.6, col)
        f = Face(s, -17, z, "s")
        label(s, -19.5, 2.0, z, name, px=0.009)
        for i, (nm, fn) in enumerate(items):
            u = 2.4 + i * 4.2
            fn(f, u)
            label(s, -17 + u, 4.1, z, nm, px=0.008)
    # roofs and stairs on a low block at the back
    s.box(0, 0, -23, 34, 3.0, 6, PLASTER["terra"])
    parapet(s, -17, -26, 17, -20, 3.0, PLASTER["terra"])
    for i, (nm, fn) in enumerate([("tank", lambda x: tank(s, x, 3, -23)), ("stair hut", lambda x: stair_hut(s, x, 3, -23.4, PLASTER["sand"])),
                                  ("pergola", lambda x: pergola(s, x, 3, -23)), ("dish + mast", lambda x: (dish(s, x - 0.7, 3, -23), mast(s, x + 0.7, 3, -23))),
                                  ("tin roof", lambda x: tin_roof(s, x, 4.2, -23, 3, 3)), ("tile roof", lambda x: tile_roof(s, x, 3.5, -23, 3, 3))]):
        x = -14 + i * 5.6
        fn(x)
        label(s, x, 6.6, -23, nm, px=0.008)
    stairs(s, 12.5, 0, -18.9, 4.5, 0, 3.0, rail=TIMBER2)
    label(s, 15, 4.3, -18.9, "outside stair", px=0.008)
    label(s, -19.5, 2.0, -23, "roofs", px=0.009)
    s.shot("all", [0, 24, 25], [0, 1.0, -7], fov=50)
    s.shot("close", [-9, 3.2, 14.5], [-9, 1.6, 4], fov=50)


kit()
