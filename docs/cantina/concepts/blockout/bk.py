"""Block-out helpers: every concept is a list of simple shapes. y is up, +z is the front."""
import math, json, random

SCENES = []


class Scene:
    def __init__(self, sid, env=None):
        self.id = sid
        self.env = env or {}
        self.prims = []
        self.lights = []
        self.shots = []
        self.rng = random.Random(hash(sid) & 0xFFFF)
        SCENES.append(self)

    # ---- raw shapes (y = bottom of the shape) ----
    def _add(self, t, p, s, kw):
        d = {"t": t, "p": [round(v, 3) for v in p], "s": [round(v, 3) for v in s]}
        if "ry" in kw:
            kw["r"] = [0, kw.pop("ry"), 0]
        d.update({k: v for k, v in kw.items() if v is not None})
        self.prims.append(d)
        return d

    def box(self, x, y, z, w, h, d, c, **kw):
        return self._add("box", [x, y + h / 2, z], [w, h, d], dict(c=c, **kw))

    def cyl(self, x, y, z, dia, h, c, **kw):
        return self._add("cyl", [x, y + h / 2, z], [dia, h, dia], dict(c=c, **kw))

    def cone(self, x, y, z, dia, h, c, top=0.0, **kw):
        return self._add("cyl", [x, y + h / 2, z], [dia, h, dia], dict(c=c, top=top, **kw))

    def dome(self, x, y, z, dia, h, c, **kw):
        return self._add("sphere", [x, y, z], [dia, h * 2, kw.pop("dz", dia)], dict(c=c, hemi=True, **kw))

    def ball(self, x, y, z, dia, c, **kw):
        return self._add("sphere", [x, y + dia / 2, z], [dia, dia, dia], dict(c=c, **kw))

    def gable(self, x, y, z, w, h, d, c, **kw):
        """Pitched roof, ridge along z (ry=90 turns the ridge along x)."""
        return self._add("prism", [x, y + h / 2, z], [w, h, d], dict(c=c, **kw))

    def ring(self, x, y, z, dia, thick, c, **kw):
        return self._add("torus", [x, y, z], [dia, thick, dia], dict(c=c, **kw))

    def cap(self, x, y, z, dia, h, c, **kw):
        return self._add("cap", [x, y + h / 2, z], [dia, h, dia], dict(c=c, **kw))

    def light(self, x, y, z, c="#ffcf8a", e=2.0, rng=8.0, **kw):
        self.lights.append(dict(p=[x, y, z], c=c, e=e, range=rng, **kw))

    def shot(self, name, cam, target, fov=45, hide=None, **kw):
        self.shots.append(dict(name=name, cam=cam, target=target, fov=fov, hide=hide or [], **kw))

    # ---- building parts ----
    def ground(self, c, size=400, **kw):
        self.box(0, -0.5, 0, size, 0.5, size, c, **kw)

    def room(self, x0, z0, x1, z1, h, wall, floor=None, y=0.0, t=0.35, doors=(), open_sides="", roof=None, roof_tag="roof", wkw=None, fkw=None, rkw=None, wall_tag=None, cut="s"):
        """A walled room. doors: list of (side, pos, width, height) with side in n/s/e/w and pos along the wall.
        open_sides: sides with no wall. The `cut` sides get tag 'cut' (hidden in the dollhouse shot)."""
        wkw = dict(wkw or {})
        fkw = dict(fkw or {})
        w, d = x1 - x0, z1 - z0
        cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
        if floor:
            self.box(cx, y, cz, w, 0.12, d, floor, **fkw)
        for side in "nsew":
            if side in open_sides:
                continue
            kw = dict(wkw)
            tags = [wall_tag] if wall_tag else []
            if side in cut:
                tags.append("cut")
            if tags:
                kw["tag"] = ",".join(tags)
            horiz = side in "ns"
            length = w if horiz else d
            a0 = x0 if horiz else z0
            fixed = {"n": z0, "s": z1, "w": x0, "e": x1}[side]
            ds = sorted([dd for dd in doors if dd[0] == side], key=lambda q: q[1])
            segs = []
            cur = a0
            for (_, pos, dw, dh) in ds:
                segs.append((cur, pos - dw / 2, 0, h))
                segs.append((pos - dw / 2, pos + dw / 2, dh, h))
                cur = pos + dw / 2
            segs.append((cur, a0 + length, 0, h))
            for (s0, s1, yb, yt) in segs:
                if s1 - s0 < 0.01 or yt - yb < 0.01:
                    continue
                if horiz:
                    self.box((s0 + s1) / 2, y + yb, fixed, s1 - s0, yt - yb, t, wall, **kw)
                else:
                    self.box(fixed, y + yb, (s0 + s1) / 2, t, yt - yb, s1 - s0, wall, **kw)
        if roof:
            self.box(cx, y + h, cz, w + 0.5, 0.3, d + 0.5, roof, tag=roof_tag, **(rkw or {}))

    def round_room(self, x, z, dia, h, wall, floor=None, y=0.0, door_deg=None, door_w=30, seg=24, t=0.4, roof=None, roof_h=None, roof_tag="roof", wkw=None, fkw=None, cut_from=20, cut_to=160):
        """Ring wall from flat panels. Angles: 90 = front (+z). Panels between cut_from..cut_to get tag 'cut'."""
        wkw = dict(wkw or {})
        if floor:
            self.cyl(x, y, z, dia, 0.12, floor, **(fkw or {}))
        r = dia / 2
        step = 360 / seg
        pw = 2 * r * math.tan(math.radians(step / 2)) + 0.05
        for i in range(seg):
            a = i * step + step / 2
            if door_deg is not None and abs(((a - door_deg + 180) % 360) - 180) < door_w / 2:
                continue
            kw = dict(wkw)
            if cut_from <= a <= cut_to:
                kw["tag"] = "cut"
            ar = math.radians(a)
            self.box(x + r * math.cos(ar), y, z + r * math.sin(ar), t, h, pw, wall, ry=-a, **kw)
        if roof:
            if roof_h:
                self.dome(x, y + h, z, dia + 0.6, roof_h, roof, tag=roof_tag)
            else:
                self.cyl(x, y + h, z, dia + 0.6, 0.3, roof, tag=roof_tag)

    def person(self, x, z, c, y=0.0, h=1.75, skin="#c99a6b", glow=0.0, arms=None, tag=None):
        kw = {"tag": tag} if tag else {}
        self.cap(x, y, z, 0.46, h * 0.82, c, e=glow or None, **kw)
        self.ball(x, y + h * 0.8, z, 0.3, skin, **kw)
        if arms == "up":
            for sx in (-0.3, 0.3):
                self._add("cap", [x + sx, y + h * 0.95, z], [0.13, 0.8, 0.13], dict(c=c, r=[0, 0, -sx * 60], e=glow or None, **kw))
        elif arms == "out":
            for sx in (-0.42, 0.42):
                self._add("cap", [x + sx, y + h * 0.68, z], [0.13, 0.8, 0.13], dict(c=c, r=[0, 0, 90 - sx * 40], e=glow or None, **kw))

    def dancer(self, x, z, c, y=0.0, glow=0.9, arms="up", skin="#c99a6b", veil=None, tag=None):
        self.person(x, z, c, y=y, glow=glow, arms=arms, skin=skin, tag=tag)
        if veil:
            self.cone(x, y + 0.15, z, 1.0, 0.75, veil, top=0.35, a=0.55, e=0.5, tag=tag)

    def table(self, x, z, c="#6b4a2e", y=0.0, dia=1.1, seats=3, seat_c="#3a2a1e", people=(), tag=None):
        kw = {"tag": tag} if tag else {}
        self.cyl(x, y, z, 0.18, 0.72, seat_c, **kw)
        self.cyl(x, y + 0.72, z, dia, 0.07, c, **kw)
        for i in range(seats):
            a = math.radians(i * 360 / seats + 30)
            sx, sz = x + math.cos(a) * (dia / 2 + 0.45), z + math.sin(a) * (dia / 2 + 0.45)
            self.cyl(sx, y, sz, 0.38, 0.45, seat_c, **kw)
            if i < len(people) and people[i]:
                self.person(sx, sz, people[i], y=y + 0.3, h=1.35, tag=tag)

    def stools(self, x0, z0, x1, z1, n, c="#3a2a1e", y=0.0, people=(), tag=None):
        kw = {"tag": tag} if tag else {}
        for i in range(n):
            f = (i + 0.5) / n
            x, z = x0 + (x1 - x0) * f, z0 + (z1 - z0) * f
            self.cyl(x, y, z, 0.36, 0.7, c, **kw)
            if i < len(people) and people[i]:
                self.person(x, z, people[i], y=y + 0.45, h=1.4, tag=tag)

    def bar(self, x0, z0, x1, z1, c="#5a3a22", top="#2a1c12", y=0.0, h=1.1, d=0.7, shelf=None, shelf_side=1, bottles=True, tag=None):
        kw = {"tag": tag} if tag else {}
        horiz = abs(x1 - x0) > abs(z1 - z0)
        cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
        L = abs(x1 - x0) if horiz else abs(z1 - z0)
        if horiz:
            self.box(cx, y, cz, L, h, d, c, **kw)
            self.box(cx, y + h, cz, L + 0.2, 0.08, d + 0.2, top, **kw)
        else:
            self.box(cx, y, cz, d, h, L, c, **kw)
            self.box(cx, y + h, cz, d + 0.2, 0.08, L + 0.2, top, **kw)
        if shelf:
            off = 1.5 * shelf_side
            for sy in (1.2, 1.75, 2.3):
                if horiz:
                    self.box(cx, y + sy, cz + off, L * 0.9, 0.06, 0.35, shelf, **kw)
                else:
                    self.box(cx + off, y + sy, cz, 0.35, 0.06, L * 0.9, shelf, **kw)
                if bottles:
                    n = int(L * 0.9 / 0.45)
                    for i in range(n):
                        f = (i + 0.5) / n - 0.5
                        bc = ["#7bd0c0", "#e0a040", "#c05050", "#80b0e0", "#b0e070"][(i + int(sy * 4)) % 5]
                        if horiz:
                            self.cyl(cx + f * L * 0.9, y + sy + 0.06, cz + off, 0.12, 0.32, bc, e=0.6, **kw)
                        else:
                            self.cyl(cx + off, y + sy + 0.06, cz + f * L * 0.9, 0.12, 0.32, bc, e=0.6, **kw)

    def stage(self, x, z, dia, c, y=0.0, h=0.5, rim=None, glow=None, tag=None):
        kw = {"tag": tag} if tag else {}
        self.cyl(x, y, z, dia, h, c, **kw)
        if rim:
            self.ring(x, y + h, z, dia, 0.07, rim, e=glow or 2.0, **kw)

    def string_lights(self, x0, y0, z0, x1, y1, z1, n=10, c="#ffd27a", sag=0.5, e=3.0, tag=None):
        kw = {"tag": tag} if tag else {}
        for i in range(n + 1):
            f = i / n
            s = math.sin(f * math.pi) * sag
            self.ball(x0 + (x1 - x0) * f, y0 + (y1 - y0) * f - s - 0.07, z0 + (z1 - z0) * f, 0.16, c, e=e, **kw)

    def sign(self, x, y, z, w, h, c, ry=0, e=3.0, tag=None):
        kw = {"tag": tag} if tag else {}
        self.box(x, y, z, w, h, 0.08, c, e=e, ry=ry, **kw)

    def palm(self, x, z, h=6.0, y=0.0, trunk="#7a5a3a", leaf="#3f7a3a", lean=8):
        self._add("cyl", [x, y + h / 2, z], [0.4, h, 0.4], dict(c=trunk, top=0.6, r=[0, 0, lean]))
        tx = x - math.sin(math.radians(lean)) * h / 2
        for i in range(7):
            a = i * 360 / 7
            ar = math.radians(a)
            self._add("box", [tx + math.cos(ar) * 1.3, y + h - 0.25, z + math.sin(ar) * 1.3], [2.8, 0.06, 0.7], dict(c=leaf, r=[0, -a, -22]))

    def torch(self, x, z, y=0.0, h=2.0, c="#ff9a3a", pole="#4a3524", lit=True, tag=None):
        kw = {"tag": tag} if tag else {}
        self.cyl(x, y, z, 0.1, h, pole, **kw)
        self.cone(x, y + h, z, 0.3, 0.4, c, top=0.3, e=4.0, **kw)
        if lit:
            self.light(x, y + h + 0.3, z, c=c, e=1.6, rng=6.0, **kw)

    def band(self, x, z, y=0.0, colors=("#d0a040", "#4a8a9a", "#a04a4a"), spread=1.3, ry=0, tag=None, kinds=None):
        kw = {"tag": tag} if tag else {}
        n = len(colors)
        for i, c in enumerate(colors):
            px = x + (i - (n - 1) / 2) * spread
            self.person(px, z, c, y=y, tag=tag)
            kind = kinds[i] if kinds else i % 3
            if kind == 0:  # dj desk
                self.box(px, y, z + 0.7, 1.5, 0.95, 0.6, "#16161a", **kw)
                self.box(px, y + 0.95, z + 0.7, 1.3, 0.05, 0.45, "#4ae0ff", e=4, **kw)
            elif kind == 1:  # drums
                self.cyl(px, y, z + 0.6, 0.6, 0.7, "#8a4a2a", **kw)
                self.cyl(px + 0.55, y, z + 0.5, 0.4, 0.9, "#8a4a2a", **kw)
            else:  # upright bass
                self.box(px + 0.45, y, z + 0.3, 0.5, 1.1, 0.25, "#7a4a28", **kw)
                self.box(px + 0.45, y + 1.1, z + 0.3, 0.1, 0.8, 0.1, "#ff5a8a", e=4, **kw)

    def to_dict(self):
        return dict(id=self.id, env=self.env, prims=self.prims, lights=self.lights, shots=self.shots)


def dump(path):
    with open(path, "w") as f:
        json.dump([s.to_dict() for s in SCENES], f)
    print("scenes", len(SCENES), "prims", sum(len(s.prims) for s in SCENES))


def barrel(s, x, z, length, r, cols, n=14, y=0.0, t=0.3, cut=(0, 55), roof=(55, 125), kw_fn=None, a0=0, a1=180):
    """Half-pipe hull along x built from flat panels. Angle 0 = front (+z) at the ground, 90 = top."""
    step = (a1 - a0) / n
    pw = 2 * r * math.tan(math.radians(step / 2)) + 0.06
    for i in range(n):
        a = a0 + (i + 0.5) * step
        ar = math.radians(a)
        kw = dict(kw_fn(i) if kw_fn else {})
        if cut[0] <= a <= cut[1]:
            kw["tag"] = "cut"
        elif roof[0] <= a <= roof[1]:
            kw["tag"] = "roof"
        s._add("box", [x, y + r * math.sin(ar), z + r * math.cos(ar)], [length, t, pw], dict(c=cols[i % len(cols)], r=[90 - a, 0, 0], **kw))
