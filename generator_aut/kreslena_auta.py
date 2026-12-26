"""Cars as cartoon models: vehicles/moje/{brouk,shelby,superb,torino,touran}.glb
Body = one side silhouette (front bottom -> over the roof -> rear bottom), a plan (half width along the car) and
a section (half width by height); details are thin painted patches laid on that surface.
Forward is +Z, metres. No brand logos, no real number plates.   python3 tools/make_my_cars.py"""
import json, math, os, struct
import numpy as np, shapely
from shapely.geometry import Polygon, Point, box, LineString
import mapbox_earcut as earcut
FAR = False        # the picture for a distance: one piece, only the bigger things painted on
K = 1.0            # >1 = fewer triangles (the cars of the streets, there is a hundred of them)
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "vehicles", "moje")
INK, GLASS, SHINE, CHROME, RUBBER, BLACK = (.09, .08, .11), (.17, .26, .36), (.45, .62, .72), (.82, .85, .88), (.13, .13, .15), (.10, .10, .12)
lin = lambda c: tuple(max(0, v) ** 2.2 for v in c)

class M:
    def __init__(s): s.t, s.c, s.g = [], [], []; s.group = 0
    def tri(s, a, b, c, col, out=None):
        a, b, c = map(lambda p: np.asarray(p, float), (a, b, c)); n = np.cross(b - a, c - a)
        if np.linalg.norm(n) < 1e-10: return
        if out is not None and np.dot(n, out) < 0: b, c = c, b
        s.t.append((a, b, c)); s.c.append(lin(col) + (1.,)); s.g.append(s.group)
    def quad(s, a, b, c, d, col, out=None): s.tri(a, b, c, col, out); s.tri(a, c, d, col, out)
    def new(s): s.group += 1
    def arrays(s, crease=42):
        T = np.array(s.t, np.float32); n = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]); L = np.linalg.norm(n, axis=1, keepdims=True); u = n / np.maximum(L, 1e-12)
        key = {}
        for i in range(len(T)):
            for j in range(3): key.setdefault((s.g[i],) + tuple(np.round(T[i, j], 3)), []).append(i)
        N = np.zeros_like(T); cs = math.cos(math.radians(crease))
        for i in range(len(T)):
            for j in range(3):
                q = key[(s.g[i],) + tuple(np.round(T[i, j], 3))]; q = [k for k in q if np.dot(u[k], u[i]) > cs]; v = n[q].sum(0); N[i, j] = v / max(1e-9, np.linalg.norm(v))
        return T.reshape(-1, 3), N.reshape(-1, 3), np.repeat(np.array(s.c, np.float32), 3, 0)

def tris(poly):
    r = [np.array(poly.exterior.coords)[:-1]] + [np.array(q.coords)[:-1] for q in poly.interiors]; v = np.concatenate(r)
    return v, earcut.triangulate_float64(v, np.cumsum([len(x) for x in r]).astype(np.uint32)).reshape(-1, 3)
def grid(poly, st=.09):
    """cut a polygon into small cells so that it can follow a curved surface"""
    st *= K; poly = poly.buffer(0); x0, y0, x1, y1 = poly.bounds
    X, Y = np.meshgrid(np.arange(math.floor(x0 / st), math.ceil(x1 / st)) * st, np.arange(math.floor(y0 / st), math.ceil(y1 / st)) * st)
    for q in shapely.intersection(poly, shapely.box(X.ravel(), Y.ravel(), X.ravel() + st, Y.ravel() + st)):
        for p in getattr(q, "geoms", [q]):
            if isinstance(p, Polygon) and p.area > 1e-6: yield from (v[t] for v, T in [tris(p)] for t in T)
def chaikin(p, n=2):
    p = np.array(p, float)
    for _ in range(n): p = np.vstack([p[:1], np.stack([p[:-1] * .75 + p[1:] * .25, p[:-1] * .25 + p[1:] * .75], 1).reshape(-1, 2), p[-1:]])
    return p
tab = lambda T: (lambda z: np.interp(z, [a for a, b in sorted(T)], [b for a, b in sorted(T)]))
def circ(x, y, r, n=18, sy=1): return Polygon([(x + r * math.cos(t), y + r * sy * math.sin(t)) for t in np.linspace(0, 2 * math.pi, n, endpoint=False)])
def rr(x0, y0, x1, y1, r=.03): return box(x0 + r, y0 + r, x1 - r, y1 - r).buffer(r, 4)

class Car:
    def __init__(s, paint, outline, plan, section, belt, cab, axles, wheel_r, arch, crown=.03, nose=.16, tail=.10, smooth=2):
        s.m = M(); s.paint = paint; s.P, s.V, s.B = tab(plan), tab(section), tab(belt); s.cab = cab; s.ax, s.wr, s.ar = axles, wheel_r, arch
        o = chaikin(outline, 1 if FAR else smooth); s.o = LineString(o).segmentize(.10 * K); s.o = np.array(s.o.coords)
        d = np.diff(s.o, axis=0); s.S = np.r_[0, np.cumsum(np.hypot(d[:, 0], d[:, 1]))]
        tg = np.gradient(s.o, axis=0); tg /= np.hypot(tg[:, 0], tg[:, 1])[:, None]; s.n = np.stack([tg[:, 1], -tg[:, 0]], 1)      # outward: tangent goes up and back
        if s.n[len(s.n) // 2][1] < 0: s.n = -s.n
        s.off = np.where(s.n[:, 0] > 0, nose, tail) * np.abs(s.n[:, 0]) ** 1.5 + crown * np.abs(s.n[:, 1])
        s.itop = int(np.argmax(s.o[:, 1])); s.build()
    def W(s, z, y):
        b = s.B(z)
        if s.cab and y > b + .004 and s.cab["z0"] >= z >= s.cab["z1"]:
            t = min(1, (y - b) / max(.05, s.cab["top"] - b)); return (s.cab["wb"] * (1 - t) + s.cab["wt"] * t) * s.cab.get("plan", lambda z: 1)(z)
        return float(s.P(z) * s.V(y))
    def surf(s, S, x, off=0):
        """point on the wrap-over surface: S along the outline, x across"""
        z, y = np.interp(S, s.S, s.o[:, 0]), np.interp(S, s.S, s.o[:, 1]); nz, ny = np.interp(S, s.S, s.n[:, 0]), np.interp(S, s.S, s.n[:, 1]); w = s.W(z, y - .012); u = np.clip(x / w, -1, 1)
        k = np.interp(S, s.S, s.off) * (1 - u * u) + off; return np.array([x, y + ny * k, z + nz * k])
    def build(s):
        m = s.m; sil = Polygon(s.o)
        for z in s.ax: sil = sil.difference(circ(z, s.wr, s.ar, 28).union(box(z - s.ar, -1, z + s.ar, s.wr)))
        zs = np.linspace(-4, 4, 161); low = sil.intersection(Polygon([(z, float(s.B(z))) for z in zs] + [(4, -1), (-4, -1)])); hi = sil.difference(low.buffer(1e-6))
        for part, up in ((low, False), (hi, True)):
            if part.is_empty: continue
            for t in grid(part, .1):
                for sg in (1, -1):
                    m.tri(*[(sg * s.W(p[0], min(p[1], s.B(p[0])) if not up else max(p[1], s.B(p[0]) + .006)), p[1], p[0]) for p in t], s.paint, (sg, 0, 0))
        if s.cab:                                      # ledge under the side windows
            z = np.linspace(s.cab["z1"], s.cab["z0"], 26)
            for a, b in zip(z, z[1:]):
                for sg in (1, -1): m.quad(*[(sg * w, s.B(q), q) for q, w in ((a, s.P(a) * s.V(s.B(a))), (b, s.P(b) * s.V(s.B(b))), (b, s.W(b, s.B(b) + .01)), (a, s.W(a, s.B(a) + .01)))], s.paint, (0, 1, 0))
        U = [-1, -.92, -.75, -.5, -.25, 0, .25, .5, .75, .92, 1] if K == 1 else ([-1, -.8, 0, .8, 1] if FAR else [-1, -.88, -.6, -.2, .2, .6, .88, 1])
        for i in range(len(s.S) - 1):
            a, b = s.S[i], s.S[i + 1]; wa, wb = (s.W(s.o[j][0], s.o[j][1] - .012) for j in (i, i + 1)); nn = (0, s.n[i][1], s.n[i][0])
            for u, v in zip(U, U[1:]): m.quad(s.surf(a, u * wa), s.surf(a, v * wa), s.surf(b, v * wb), s.surf(b, u * wb), s.paint, nn)
        # dark wheel wells and floor
        for z in s.ax:
            w = float(s.P(z))
            for sg in (1, -1):
                A = np.linspace(0, math.pi, 13 if K == 1 else (5 if FAR else 9))
                for a, b in zip(A, A[1:]):
                    P = lambda t, x: (sg * x, s.wr + s.ar * math.sin(t), z + s.ar * math.cos(t)); m.quad(P(a, w - .02), P(b, w - .02), P(b, w - .34), P(a, w - .34), INK)
                    m.tri((sg * (w - .34), s.wr, z), P(a, w - .34), P(b, w - .34), INK)
                    if FAR: continue
                    e = lambda t, r: (sg * (w * s.V(s.wr + r * math.sin(t)) + .012), s.wr + r * math.sin(t), z + r * math.cos(t)); m.quad(e(a, s.ar), e(b, s.ar), e(b, s.ar + .035), e(a, s.ar + .035), s.lip if hasattr(s, "lip") else s.paint, (sg, 0, 0))
        y = s.o[0][1]; zf, zr = s.o[0][0], s.o[-1][0]; w = .8 * float(s.P(0)); m.quad((-w, y, zf), (w, y, zf), (w, y, zr), (-w, y, zr), INK, (0, -1, 0))
    # -- painted patches ------------------------------------------------------
    def side(s, poly, col, off=.008, both=True, sg=1):
        off *= 1 if K == 1 else 1.35; s.m.new(); poly = Polygon(poly) if not hasattr(poly, "area") else poly
        if poly.is_empty or FAR and poly.area < .035: return
        for t in grid(poly, .1):
            for g in ((1, -1) if both else (sg,)): s.m.tri(*[(g * (s.W(p[0], p[1]) + off), p[1], p[0]) for p in t], col, (g, 0, 0))
    def _q(s, seg):
        i = s.itop
        if seg == "front": j = np.arange(0, i); o = s.o[j, 1]; k = np.maximum.accumulate(o) == o; return o[k], s.S[j][k]
        if seg == "rear": j = np.arange(len(s.S) - 1, i, -1); o = s.o[j, 1]; k = np.maximum.accumulate(o) == o; return o[k], s.S[j][k]
        o = s.o[::-1, 0]; k = np.maximum.accumulate(o) == o; return o[k], s.S[::-1][k]
    def wrap(s, seg, poly, col, off=.008, mirror=False, st=.08):
        """seg front/rear: poly in (x, y); seg top: poly in (x, z)"""
        off *= 1 if K == 1 else 1.7; s.m.new(); q, S = s._q(seg); poly = Polygon(poly) if not hasattr(poly, "area") else poly
        if poly.is_empty or FAR and poly.area < .025: return
        out = {"front": (0, .2, 1), "rear": (0, .2, -1), "top": (0, 1, 0)}[seg]
        for t in grid(poly, st):
            for g in ((1, -1) if mirror else (1,)):
                s.m.tri(*[s.surf(np.interp(p[1], q, S), g * p[0], off) for p in t], col, out)
    def window(s, pts, off=.010, frame=BLACK, w=.035, both=True):
        p = Polygon(pts).buffer(-.02).buffer(.02, 3); s.side(p.buffer(w, 3), frame, off); s.side(p, GLASS, off + .006)
        x0, y0, x1, y1 = p.bounds; d = x1 - x0
        for a, b in ((.18, .13), (.42, .05)): s.side(Polygon([(x0 + d * a, y0), (x0 + d * (a + b), y0), (x0 + d * (a + b) + .22, y1), (x0 + d * a + .22, y1)]).intersection(p.buffer(-.02)), SHINE, off + .012)
    def screen(s, z0, z1, x0, x1, frame=BLACK, w=.045):
        """wind / rear screen on the wrap-over surface between z0 (low end) and z1 (roof end)"""
        p = Polygon([(-x0, z0), (x0, z0), (x1, z1), (-x1, z1)]).buffer(-.05).buffer(.05, 4); s.wrap("top", p.buffer(w, 3), frame, .008); s.wrap("top", p, GLASS, .014)
        s.wrap("top", Polygon([(-x0 * .55, z0), (-x0 * .3, z0), (-x1 * .1, z1), (-x1 * .4, z1)]).intersection(p.buffer(-.03)), SHINE, .02)
    # -- solid parts ----------------------------------------------------------
    def box(s, c, d, col, mirror=False, rx=0):
        if FAR and max(d) < .3: return
        for g in ((1, -1) if mirror else (1,)):
            s.m.new(); cs, sn = math.cos(rx), math.sin(rx); q = lambda x, y, z: (g * (c[0] + x), c[1] + y * cs - z * sn, c[2] + y * sn + z * cs); h = [v / 2 for v in d]
            for ax in range(3):
                for sg in (-1, 1):
                    u, v = [(1, 2), (2, 0), (0, 1)][ax]; P = []
                    for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)): r = [0, 0, 0]; r[ax] = sg * h[ax]; r[u] = a * h[u]; r[v] = b * h[v]; P.append(q(*r))
                    ctr = np.mean(P, 0) - np.array((g * c[0], c[1], c[2])); s.m.quad(*P, col, ctr)
    def tube(s, path, r, col, n=8, sy=1):
        if FAR: return
        s.m.new(); path = np.array(path, float); R = []
        for i, p in enumerate(path):
            t = path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]; t /= np.linalg.norm(t); a = np.cross(t, (0, 1, 0)); a /= max(1e-6, np.linalg.norm(a)); b = np.cross(a, t)
            R.append([p + (a * math.cos(q) + b * math.sin(q) * sy) * r for q in np.linspace(0, 2 * math.pi, n, endpoint=False)])
        for A, B, p in zip(R, R[1:], path):
            for i in range(n): s.m.quad(A[i], A[(i + 1) % n], B[(i + 1) % n], B[i], col, (A[i] + A[(i + 1) % n]) / 2 - p)
        for A, p, o in ((R[0], path[0], path[0] - path[1]), (R[-1], path[-1], path[-1] - path[-2])):
            for i in range(n): s.m.tri(A[i], A[(i + 1) % n], p, col, o)
    def disc(s, c, r, col, nrm=(0, 0, 1), n=18, h=.02, sy=1, mirror=True):
        if FAR: return
        nrm = np.array(nrm, float); nrm /= np.linalg.norm(nrm)
        for g in ((1, -1) if mirror else (1,)):
            s.m.new(); N = nrm * (g, 1, 1); a = np.cross(N, (0, 1, 0)); a /= np.linalg.norm(a); b = np.cross(a, N); C = np.array(c, float) * (g, 1, 1); E = [C + (a * math.cos(t) + b * math.sin(t) * sy) * r for t in np.linspace(0, 2 * math.pi, n, endpoint=False)]
            for i in range(n): s.m.tri(C + N * h, E[i] + N * h, E[(i + 1) % n] + N * h, col, N); s.m.quad(E[i], E[(i + 1) % n], E[(i + 1) % n] + N * h, E[i] + N * h, col, E[i] - C)
    def ball(s, c, r, col, mirror=True, n=12, k=8, cut=None):
        for g in ((1, -1) if mirror else (1,)):
            s.m.new(); P = lambda i, j: np.array(c) * (g, 1, 1) + np.array([math.sin(math.pi * i / k) * math.cos(2 * math.pi * j / n) * r[0], math.cos(math.pi * i / k) * r[1], math.sin(math.pi * i / k) * math.sin(2 * math.pi * j / n) * r[2]])
            for i in range(k):
                for j in range(n): s.m.quad(P(i, j), P(i, j + 1), P(i + 1, j + 1), P(i + 1, j), col, P(i + .5, j + .5) - np.array(c) * (g, 1, 1))
    def bumper(s, y, h, col, front=True, off=.04, wrap=.35, th=.07, shape=None):
        """bar that follows the nose (or tail) and turns the corner"""
        if FAR: return
        q, S = s._q("front" if front else "rear"); W0 = s.W(s.o[0 if front else -1][0], y); xs = np.linspace(-1, 1, 17); zc = np.interp(np.interp(y, q, S), s.S, s.o[:, 0]); sg = 1 if front else -1; path = []
        for u in xs: p = s.surf(np.interp(y, q, S), u * W0, off); path.append((p[0], y + (shape(u) if shape else 0), p[2]))
        e = path[-1]; L = [(e[0] + .03, e[1], e[2] - sg * t) for t in (wrap * .4, wrap)]; path = [(-a, b, c) for a, b, c in L[::-1]] + path + L
        s.m.new(); path = np.array(path)
        for a, b in zip(path, path[1:]):
            d = b - a; o = np.array([-d[2], 0, d[0]]); o /= np.linalg.norm(o)
            if np.dot(o, (a[0] * .3, 0, sg)) < 0: o = -o
            P = lambda p, dy, k: p + o * k + (0, dy, 0)
            for (y0, k0), (y1, k1) in (((-h, 0), (-h * .6, th)), ((-h * .6, th), (h * .6, th)), ((h * .6, th), (h, 0)), ((h, 0), (-h, 0))): s.m.quad(P(a, y0, k0), P(b, y0, k0), P(b, y1, k1), P(a, y1, k1), col, o * (1 if (y0, k0) != (h, 0) else -1) + (0, (y0 + y1) * 6, 0))
    def save(s, name, wheel):
        nodes = [("body", (0, 0, 0), s.m)]; tr = s.track
        if FAR:                                        # everything in one mesh, the wheels are plain discs
            for z in s.ax:
                for sg in (1, -1):
                    A = np.linspace(0, 2 * math.pi, 11); P = lambda x, r, t: (sg * (tr + x), s.wr + r * math.sin(t), z + r * math.cos(t)); s.m.new()
                    for a, b in zip(A, A[1:]): s.m.quad(P(-.10, s.wr, a), P(-.10, s.wr, b), P(.10, s.wr, b), P(.10, s.wr, a), RUBBER, (0, math.sin(a), math.cos(a))); s.m.quad(P(.10, s.wr * .7, a), P(.10, s.wr * .7, b), P(.10, s.wr, b), P(.10, s.wr, a), RUBBER, (sg, 0, 0)); s.m.tri(P(.095, 0, 0), P(.10, s.wr * .7, a), P(.10, s.wr * .7, b), (.55, .57, .61), (sg, 0, 0))
            FARS[name] = s.m; return
        if name in FARS: nodes.append(("far", (0, 0, 0), FARS[name]))
        for a, z in zip("fr", s.ax):
            for b, sg in (("l", 1), ("r", -1)): nodes.append(("wheel_" + a + b, (sg * tr, s.wr, z), wheel(s.wr, sg)))
        glb(os.path.join(getattr(s, 'out', OUT), name + ".glb"), nodes); print(name, sum(len(n[2].t) for n in nodes), "tris")

def wheel(rim, style, width=.2, rimr=.68, letters=False, hub=None):
    def make(r, sg):
        m = M(); n = 22 if K == 1 else 16; P = lambda x, q, t: (sg * x, q * math.sin(t), q * math.cos(t)); A = np.linspace(0, 2 * math.pi, n + 1); w = width / 2
        prof = [(-w, r * .7), (-w, r * .93), (-w * .75, r), (w * .75, r), (w, r * .93), (w, r * rimr)]
        for (x0, q0), (x1, q1) in zip(prof, prof[1:]):
            m.new()
            for a, b in zip(A, A[1:]): m.quad(P(x0, q0, a), P(x0, q0, b), P(x1, q1, b), P(x1, q1, a), RUBBER, (sg * (x0 + x1) * (3 if q0 != q1 else 0), math.sin(a), math.cos(a)))
        o = (sg, 0, 0); m.new(); R = r * rimr
        def fan(x, q0, q1, col, a0=0, a1=2 * math.pi, k=n):
            T = np.linspace(a0, a1, k + 1)
            for a, b in zip(T, T[1:]): m.quad(P(x, q0, a), P(x, q0, b), P(x, q1, b), P(x, q1, a), col, o)
        fan(w - .05, 0, R, INK); m.new(); fan(w + .004, R * .86, R, rim); m.new(); fan(-w, 0, r * .7, INK) ; m.new()
        if letters:                                    # raised white letters, only hinted
            for j in range(26):
                if j % 13 not in (11, 12): t = 2 * math.pi * j / 26; fan(w + .003, r * .78, r * .885, (.93, .92, .88), t, t + .15, 1)
        if style == "spoke5":
            for j in range(5):
                t = 2 * math.pi * j / 5; a, b = .20, .13; m.new(); m.quad(P(w - .005, R * .15, t - 1.0), P(w - .005, R * .15, t + 1.0), P(w + .002, R * .9, t + b), P(w + .002, R * .9, t - b), rim, o)
        elif style == "turbine":
            for j in range(11):
                t = 2 * math.pi * j / 11; m.new(); m.quad(P(w - .01, R * .2, t), P(w - .01, R * .2, t + .4), P(w + .002, R * .9, t + .55), P(w + .002, R * .9, t + .22), rim, o)
        elif style == "slots":
            fan(w - .012, 0, R * .9, rim); m.new()
            for j in range(5): t = 2 * math.pi * j / 5; m.quad(P(w - .006, R * .42, t), P(w - .006, R * .40, t + .5), P(w - .006, R * .80, t + .42), P(w - .006, R * .80, t + .02), INK, o)
        elif style == "beetle":
            fan(w - .012, 0, R * .9, rim); m.new()
            for j in range(8): t = 2 * math.pi * j / 8; fan(w - .006, R * .62, R * .78, INK, t, t + .42, 3)
            for j in range(4): t = 2 * math.pi * j / 4 + .4; m.quad(P(w - .004, R * .22, t - .5), P(w - .004, R * .22, t + .5), P(w - .004, R * .52, t + .16), P(w - .004, R * .52, t - .16), (.62, .64, .67), o)
        m.new(); fan(w + .008, 0, R * .17, hub or rim); m.new(); fan(w + .010, 0, R * .09, INK)
        return m
    return make

def glb(path, nodes):
    os.makedirs(os.path.dirname(path), exist_ok=True); buf, acc, vw, me, no = b"", [], [], [], []
    def add(a, t):
        nonlocal buf
        vw.append({"buffer": 0, "byteOffset": len(buf), "byteLength": a.nbytes, "target": 34962}); buf += a.astype(np.float32).tobytes(); d = {"bufferView": len(vw) - 1, "componentType": 5126, "count": len(a), "type": t}
        if t == "VEC3": d["min"], d["max"] = a.min(0).tolist(), a.max(0).tolist()
        acc.append(d); return len(acc) - 1
    for n, p, m in nodes:
        v, nn, c = m.arrays(); v, nn, c = (x.reshape(-1, 3, x.shape[1])[:, ::1].reshape(-1, x.shape[1]) for x in (v, nn, c))
        me.append({"name": n, "primitives": [{"attributes": {"POSITION": add(v, "VEC3"), "NORMAL": add(nn, "VEC3"), "COLOR_0": add(c, "VEC4")}, "material": 0}]}); no.append({"name": n, "mesh": len(me) - 1, "translation": [float(q) for q in p]})
    js = json.dumps({"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": list(range(len(no)))}], "nodes": no, "meshes": me, "materials": [{"name": "paint", "pbrMetallicRoughness": {"metallicFactor": 0, "roughnessFactor": 1}}], "accessors": acc, "bufferViews": vw, "buffers": [{"byteLength": len(buf)}]}).encode()
    js += b" " * (-len(js) % 4)
    open(path, "wb").write(struct.pack("<III", 0x46546C67, 2, 28 + len(js) + len(buf)) + struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(buf), 0x4E4942) + buf)

def plate(c, y, front, yoff=0):
    """invented, unreadable number plate"""
    seg = "front" if front else "rear"; c.wrap(seg, rr(-.27, y - .065, .27, y + .065, .015), INK, .075 + yoff); c.wrap(seg, rr(-.255, y - .052, .255, y + .052, .01), (.96, .96, .93), .082 + yoff); c.wrap(seg, box(.20, y - .05, .25, y + .05) if front else box(-.25, y - .05, -.20, y + .05), (.15, .3, .7), .088 + yoff)
    for i, x in enumerate((-.17, -.11, -.05, .04, .09, .14)): c.wrap(seg, box(x - .02, y - .032, x + .015, y + .032), INK, .088 + yoff)

# ------------------------------------------------------------------ 1. orange Beetle
def brouk():
    O = (.96, .42, .10); c = Car(O, [(1.86, .30), (1.93, .45), (1.90, .62), (1.72, .80), (1.35, .93), (.95, 1.00), (.74, 1.02), (.62, 1.18), (.46, 1.38), (.18, 1.48), (-.2, 1.51), (-.62, 1.47), (-1.02, 1.32), (-1.36, 1.10), (-1.64, .84), (-1.84, .58), (-1.90, .40), (-1.84, .28)],
        [(1.95, .30), (1.75, .40), (1.3, .54), (.8, .64), (.2, .68), (-.6, .68), (-1.1, .62), (-1.5, .52), (-1.95, .38)], [(.2, .93), (.5, 1.0), (.8, 1.0), (1.0, .93), (1.5, .8)], [(-2, .96), (-1.2, .97), (.8, .99), (2, .99)],
        {"z0": .80, "z1": -1.22, "wb": .635, "wt": .47, "top": 1.51, "plan": tab([(.8, .97), (0, 1), (-.7, .97), (-1.25, .82)])}, (1.2, -1.2), .32, .37, crown=.07, nose=.13, tail=.10, smooth=3)
    c.track = .66; c.screen(.71, .47, .53, .45); c.screen(-1.22, -.80, .40, .38)
    c.window([(.52, 1.03), (.50, 1.10), (.36, 1.33), (.27, 1.37), (-.24, 1.39), (-.26, 1.03)]); c.window([(-.36, 1.03), (-.36, 1.39), (-.58, 1.35), (-.86, 1.20), (-.98, 1.06), (-.95, 1.03)]); c.side(box(.24, 1.03, .265, 1.37), CHROME, .022)
    c.side(LineString([(.66, 1.0), (.66, .36), (-.30, .36), (-.30, 1.0)]).buffer(.007), INK, .006); c.side(LineString([(1.02, .925), (.6, .935), (-.95, .925)]).buffer(.012), CHROME, .012); c.side(box(-.26, .86, -.10, .885), CHROME, .03)
    c.wrap("top", LineString([(-.44, .95), (-.38, 1.4), (-.22, 1.75)]).buffer(.007), INK, .006, True); c.wrap("front", LineString([(-.22, .80), (-.17, .60), (0, .52), (.17, .60), (.22, .80)]).buffer(.008), INK, .008); c.wrap("front", box(-.018, .50, .018, .68), CHROME, .03)
    c.wrap("top", LineString([(0, 1.0), (0, 1.62)]).buffer(.006), (.80, .33, .07), .006)
    for x in np.linspace(-.33, .33, 23): c.wrap("top", box(x - .006, -1.40, x + .006, -1.29), INK, .008)       # air slots under the rear window
    for x in (-.30, -.10, .10, .30):
        for k in range(5): c.wrap("top", box(x - .085, -1.50 - k * .028, x + .085, -1.488 - k * .028), INK, .008)
    c.wrap("rear", LineString([(-.36, .98), (-.37, .75), (-.28, .5), (0, .43), (.28, .5), (.37, .75), (.36, .98)]).buffer(.008), INK, .008); c.wrap("rear", rr(-.13, .70, .13, .76, .02), (.86, .36, .08), .05)
    for z, back in ((1.2, 0), (-1.2, 1)):                                                            # separate round wings
        for sg in (1, -1):
            c.m.new(); A = np.radians(np.linspace(-22 if not back else -4, 184 if not back else 206, 22)); rows = []
            for a in A:
                R = .385; f = math.cos(a) if not back else -math.cos(a); ex = .10 + .09 * max(0, f) ** 1.5 + .05 * max(0, math.sin(a)); sec = [(.36, R + ex + .07), (.52, R + ex + .055), (.66, R + ex + .01), (.745, R + ex * .55), (.775, R + .03), (.765, R)]
                k = 1 - .16 * max(0, f) ** 2; rows.append([(sg * x * k, max(.20, .32 + q * math.sin(a)), z + q * math.cos(a)) for x, q in sec])
            for p, q in zip(rows, rows[1:]):
                for i in range(5): c.m.quad(p[i], p[i + 1], q[i + 1], q[i], O, np.mean([p[i], q[i + 1]], 0) - (sg * .35, .32, z))
            for e in (rows[0], rows[-1]):
                for i in range(1, 5): c.m.tri(e[0], e[i], e[i + 1], O)
    c.box((.70, .29, 0), (.17, .05, 1.52), (.2, .2, .22), True); c.box((.785, .315, 0), (.012, .012, 1.5), CHROME, True)
    c.disc((.545, .70, 1.70), .125, CHROME, (.05, .22, 1), h=.07); c.disc((.545, .705, 1.77), .10, (.80, .88, .92), (.05, .22, 1), h=.02); c.disc((.545, .71, 1.79), .05, WHITE, (.05, .22, 1), h=.012)
    c.box((.575, .875, 1.45), (.07, .05, .12), (.98, .60, .12), True); c.disc((.42, .505, 1.79), .05, CHROME, h=.03); 
    for k in (-.02, 0, .02): c.box((.42 + k, .505, 1.825), (.008, .07, .006), INK, True)
    c.disc((.615, .66, -1.73), .10, INK, (.25, .1, -1), h=.03, sy=1.35); c.disc((.62, .665, -1.755), .085, (.82, .10, .10), (.25, .1, -1), h=.03, sy=1.35); c.ball((.632, .725, -1.775), (.066, .045, .03), (.98, .58, .1))
    for f, z0, y in ((1, 1.93, .40), (-1, -1.90, .40)):
        X = np.linspace(-1, 1, 15); c.tube([(x * .78, y, f * (abs(z0) + .16 - .30 * abs(x) ** 3.2)) for x in X], .05, CHROME, 8, 1.1)
        for x in (.3,): c.box((x, y, f * (abs(z0) + .02)), (.05, .05, .24), INK, True)
    for f in (1, -1):                                                                               # plates hang on the bumper / engine lid
        z = 2.13 * f if f > 0 else -1.86; y = .36 if f > 0 else .60; c.box((0, y, z), (.5, .13, .02), INK); c.box((0, y, z + .012 * f), (.47, .10, .012), (.96, .96, .93)); [c.box((x, y, z + .02 * f), (.03, .06, .01), INK) for x in (-.16, -.10, -.04, .05, .11, .17)]
    c.box((.12, .24, -1.95), (.035, .035, .2), CHROME, True); c.box((.74, 1.03, .55), (.05, .10, .13), CHROME, True); c.box((.68, 1.0, .55), (.12, .02, .02), CHROME, True)
    c.save("brouk", wheel((.80, .82, .85), "beetle", .17, .66, hub=(.7, .72, .75)))
WHITE = (.97, .96, .93)

# ------------------------------------------------------------------ 2. red Shelby with white stripes
def shelby():
    R = (.86, .10, .13); c = Car(R, [(2.20, .20), (2.33, .30), (2.38, .52), (2.36, .72), (2.26, .86), (1.95, .93), (1.40, 1.00), (.86, 1.05), (.70, 1.09), (.30, 1.28), (-.02, 1.385), (-.40, 1.405), (-.80, 1.375), (-1.20, 1.25), (-1.62, 1.12), (-1.80, 1.10), (-2.20, 1.09), (-2.31, 1.02), (-2.36, .80), (-2.36, .50), (-2.30, .32), (-2.18, .26)],
        [(2.4, .87), (2.1, .925), (1.6, .94), (.8, .92), (0, .91), (-.8, .93), (-1.4, .95), (-2.0, .92), (-2.4, .84)], [(.2, .93), (.4, .98), (.62, 1.0), (.8, .985), (.95, .95), (1.1, .9)], [(-2.4, 1.03), (-1.5, 1.03), (-.8, .99), (.9, .98), (1.6, .99), (2.4, .99)],
        {"z0": .92, "z1": -1.74, "wb": .80, "wt": .585, "top": 1.40, "plan": tab([(.9, .97), (0, 1), (-1, .97), (-1.75, .84)])}, (1.42, -1.32), .345, .385, crown=.045, nose=.12, tail=.09)
    c.track = .80; S = WHITE; DR = (.60, .06, .09)
    for a, b in ((.035, .335),):                                                                     # twin stripes over everything
        for seg, q0, q1 in (("top", .98, 2.24), ("top", -.98, -.12), ("top", -2.22, -1.72), ("rear", .42, 1.00), ("front", .82, .86), ("front", .24, .29)): c.wrap(seg, box(a, q0, b, q1), S, .007, True)
    c.screen(.83, .08, .72, .56); c.screen(-1.56, -.98, .60, .54)
    c.window([(.62, 1.03), (.50, 1.12), (.12, 1.30), (-.20, 1.335), (-.62, 1.32), (-.66, 1.03)]); c.window([(-.80, 1.04), (-.78, 1.29), (-1.02, 1.24), (-1.18, 1.12), (-1.14, 1.04)], w=.02)
    c.side(LineString([(.70, .98), (.72, .34), (-.68, .34), (-.74, .98)]).buffer(.007), INK, .006); c.side(LineString([(1.02, .80), (0, .78), (-.88, .82)]).buffer(.007), DR, .006); c.side(rr(-.62, .86, -.44, .895), R, .035); c.side(LineString([(-.62, .86), (-.44, .86)]).buffer(.006), INK, .04)
    c.side(box(-.92, .255, 1.00, .30), S, .009); c.side(box(-.92, .315, 1.00, .335), S, .009); c.side(Polygon([(-.98, .52), (-.80, .56), (-.80, .74), (-.98, .80)]), INK, .012)
    c.wrap("front", Polygon([(-.63, .775), (-.50, .575), (.50, .575), (.63, .775), (.58, .815), (-.58, .815)]), INK, .010); c.wrap("front", Polygon([(-.60, .772), (-.48, .592), (.48, .592), (.60, .772), (.56, .798), (-.56, .798)]), (.17, .17, .2), .014)
    for x in np.linspace(-.48, .48, 13): c.wrap("front", box(x - .004, .60, x + .004, .79), INK, .018)
    for y in (.64, .69, .74): c.wrap("front", box(-.52, y - .004, .52, y + .004), INK, .018)
    c.wrap("front", Polygon([(.40, .65), (.43, .65), (.45, .73), (.41, .76)]), CHROME, .024)                 # a little silver squiggle
    c.wrap("front", rr(-.52, .30, .52, .43), INK, .012); c.wrap("front", box(-.335, .435, .335, .57), S, .009); c.wrap("front", box(-.03, .435, .03, .575), R, .012)
    c.wrap("front", Polygon([(.60, .62), (.86, .63), (.87, .745), (.665, .775)]), INK, .012, True); c.wrap("front", circ(.735, .69, .062), (.85, .90, .93), .02, True); c.wrap("front", circ(.735, .69, .032), WHITE, .026, True); c.wrap("front", Polygon([(.81, .645), (.855, .65), (.86, .735), (.815, .74)]), (.98, .62, .12), .018, True)
    c.wrap("front", circ(.66, .37, .05), INK, .012, True); c.wrap("front", circ(.66, .37, .036), (.95, .92, .75), .018, True)
    c.wrap("top", Polygon([(.20, 1.36), (.46, 1.30), (.46, 1.46), (.22, 1.52)]), INK, .014, True)
    for k in range(4): c.wrap("top", Polygon([(.22, 1.375 + k * .035), (.45, 1.325 + k * .035), (.45, 1.337 + k * .035), (.22, 1.387 + k * .035)]), (.35, .35, .38), .02, True)
    for y in (0,): c.wrap("top", circ(.50, 2.0, .022), CHROME, .02, True)
    c.bumper(.215, .035, (.16, .16, .18), True, .05, .30, .10); plate(c, .50, True, -.05)
    for i in range(3): c.wrap("rear", rr(.40 + i * .135, .72, .525 + i * .135, .955, .02), INK, .009, True); c.wrap("rear", rr(.41 + i * .135, .73, .515 + i * .135, .945, .02), (.80, .07, .10), .015, True); c.wrap("rear", box(.43 + i * .135, .86, .46 + i * .135, .92), (.98, .45, .45), .02, True)
    c.wrap("rear", rr(.41, .735, .515, .785, .01), WHITE, .022, True)
    c.wrap("rear", circ(0, .86, .085), CHROME, .02); c.wrap("rear", circ(0, .86, .066), INK, .026); c.wrap("rear", rr(-.32, .46, .32, .64), INK, .010); plate(c, .55, False, -.05); c.wrap("rear", box(-.80, .27, .80, .40), (.15, .15, .17), .012)
    c.disc((.56, .33, -2.38), .062, CHROME, (0, 0, -1), h=.06); c.disc((.56, .33, -2.44), .045, INK, (0, 0, -1), h=.012)
    X = np.linspace(-1, 1, 13)                                                                      # ducktail spoiler
    for a, b in zip(X, X[1:]):
        P = lambda u, k: [(u * .80, 1.115 - .03 * u * u, -2.02 + .10 * abs(u) ** 2), (u * .80, 1.215 - .05 * u * u, -2.36 + .14 * abs(u) ** 2), (u * .80, 1.10 - .03 * u * u, -2.30 + .14 * abs(u) ** 2)][k]; mid = abs((a + b) / 2) * .80
        for k in range(2): c.m.quad(P(a, k), P(b, k), P(b, k + 1), P(a, k + 1), S if .03 < mid < .36 else R, (0, 1, .2) if k == 0 else (0, 0, -1))
    c.box((.93, 1.03, .58), (.20, .12, .10), (.14, .14, .16), True)
    c.save("shelby", wheel((.60, .62, .66), "spoke5", .24, .76))

# ------------------------------------------------------------------ 3. white Superb (company car)
def superb():
    WH = (.95, .95, .95); c = Car(WH, [(2.25, .20), (2.37, .32), (2.41, .55), (2.38, .74), (2.24, .84), (1.80, .92), (1.25, .985), (1.02, 1.02), (.62, 1.20), (.20, 1.385), (-.15, 1.455), (-.60, 1.468), (-1.05, 1.42), (-1.50, 1.27), (-1.90, 1.12), (-2.10, 1.075), (-2.32, 1.055), (-2.40, .98), (-2.42, .72), (-2.40, .42), (-2.28, .26)],
        [(2.45, .84), (2.2, .905), (1.7, .925), (.8, .925), (-.8, .925), (-1.6, .92), (-2.1, .88), (-2.45, .78)], [(.2, .94), (.4, .985), (.62, 1.0), (.82, .985), (.96, .955), (1.1, .9)], [(-2.45, 1.0), (-1.4, .995), (.8, .945), (1.5, .955), (2.45, .97)],
        {"z0": 1.06, "z1": -2.02, "wb": .81, "wt": .60, "top": 1.465, "plan": tab([(1.05, .96), (.2, 1), (-1.1, .98), (-2.0, .84)])}, (1.45, -1.40), .345, .38, crown=.035, nose=.14, tail=.09)
    c.track = .80; c.screen(.97, .22, .72, .60); c.screen(-1.86, -1.20, .64, .56); c.wrap("top", rr(-.52, -.62, .52, .14, .05), BLACK, .008); c.wrap("top", rr(-.48, -.20, .48, .10, .04), GLASS, .014); c.wrap("top", rr(-.48, -.58, .48, -.24, .04), (.12, .16, .22), .014)
    c.window([(.74, 1.00), (.58, 1.09), (.16, 1.30), (-.02, 1.355), (-.20, 1.37), (-.22, 1.00)], w=.03); c.window([(-.32, 1.00), (-.32, 1.375), (-.75, 1.375), (-1.10, 1.31), (-1.12, 1.01)], w=.03); c.window([(-1.20, 1.02), (-1.19, 1.28), (-1.42, 1.18), (-1.56, 1.08), (-1.55, 1.05)], w=.02)
    c.side(LineString([(.86, .975), (-1.62, 1.035)]).buffer(.012), CHROME, .024); c.side(LineString([(1.95, .82), (1.0, .86), (-1.0, .90), (-2.2, .93)]).buffer(.006), (.70, .72, .76), .006)
    for l in ([(.98, .95), (.92, .32), (-.24, .32), (-.28, .97)], [(-.28, .97), (-.24, .32), (-.86, .32), (-1.02, .55), (-1.18, .97)]): c.side(LineString(l).buffer(.006), INK, .006)
    c.side(LineString([(.92, .40), (-.95, .44)]).buffer(.010), (.74, .75, .78), .008)
    for z in (-.12, -1.02): c.side(rr(z - .10, .845, z + .10, .885, .015), (.99, .99, .99), .035); c.side(LineString([(z - .10, .842), (z + .10, .842)]).buffer(.005), INK, .036)
    LINE = (.72, .74, .78); LAMP = (.60, .71, .80); LED = (.97, .99, 1.)
    # bonnet: two sharp creases running from the notch over the grille to the screen, two finer ones outside
    for a, b, w in (((.085, 2.36), (.30, 1.10), .009), ((.50, 2.20), (.60, 1.12), .006)): c.wrap("top", LineString([a, b]).buffer(w), LINE, .006, True)
    c.wrap("front", LineString([(.13, .905), (.09, .84), (0, .795)]).buffer(.006), LINE, .010, True)
    # flat hexagonal grille with a chrome frame, the top edge dips to a V in the middle
    G0 = [(-.50, .715), (-.40, .575), (.40, .575), (.50, .715), (.455, .795), (.13, .795), (0, .755), (-.13, .795), (-.455, .795)]
    g0 = Polygon(G0); g1 = g0.buffer(-.022, join_style="mitre"); c.wrap("front", g0, CHROME, .012); c.wrap("front", g1, INK, .018)
    for x in np.linspace(-.42, .42, 23):
        q = box(x - .0055, .5, x + .0055, .9).intersection(g1.buffer(-.012))
        if not q.is_empty: c.wrap("front", q, (.36, .38, .42), .024)
    # headlamps: narrow wedges falling towards the grille, two lenses, a light line under them
    H = Polygon([(.525, .700), (.505, .655), (.66, .640), (.86, .695), (.905, .785), (.80, .788), (.62, .752)]); c.wrap("front", H, INK, .012, True); c.wrap("front", H.buffer(-.014, join_style="mitre"), LAMP, .018, True)
    for x, y in ((.625, .703), (.755, .735)): c.wrap("front", circ(x, y, .037), INK, .024, True); c.wrap("front", circ(x, y, .027), LED, .029, True)
    c.wrap("front", LineString([(.535, .668), (.66, .656), (.84, .705), (.872, .765)]).buffer(.008), LED, .030, True)
    c.side(Polygon([(2.42, .70), (2.02, .775), (1.98, .815), (2.30, .805)]), INK, .010); c.side(Polygon([(2.40, .715), (2.07, .782), (2.05, .802), (2.29, .792)]), LAMP, .016); c.side(LineString([(2.36, .728), (2.12, .776)]).buffer(.006), LED, .022)
    # bumper: wide low mouth with one chrome bar, corner intakes with slim fog lamps under a white blade
    c.wrap("front", LineString([(-.92, .565), (-.50, .535), (.50, .535), (.92, .565)]).buffer(.005), LINE, .008)
    c.wrap("front", Polygon([(-.60, .285), (-.52, .415), (.52, .415), (.60, .285)]), INK, .010); c.wrap("front", box(-.53, .345, .53, .357), CHROME, .017); [c.wrap("front", box(-.55, y, .55, y + .007), (.34, .35, .39), .015) for y in (.31, .383)]
    c.wrap("front", Polygon([(.66, .300), (.60, .425), (.87, .500), (.89, .420), (.84, .300)]), INK, .010, True); c.wrap("front", Polygon([(.645, .392), (.635, .420), (.855, .478), (.862, .446)]), LED, .017, True); c.wrap("front", Polygon([(.665, .325), (.655, .345), (.875, .400), (.872, .372)]), WH, .020, True)
    plate(c, .475, True, -.04)
    # tail: the lamps are a C lying on its side with a point reaching into the boot lid, a sharp crease across the lid above the plate
    RED, HOT = (.70, .05, .09), (1., .36, .34); T = Polygon([(.315, .795), (.47, .858), (.80, .905), (.90, .895), (.90, .690), (.70, .672), (.62, .715), (.52, .772)])
    c.wrap("rear", T.buffer(.012, join_style="mitre"), INK, .010, True); c.wrap("rear", T.buffer(-.004), RED, .016, True)
    c.wrap("rear", Polygon([(.40, .806), (.55, .842), (.84, .868), (.84, .835), (.60, .812), (.50, .795)]), HOT, .022, True); c.wrap("rear", Polygon([(.805, .84), (.84, .84), (.84, .715), (.70, .700), (.685, .722), (.805, .738)]), HOT, .022, True); c.wrap("rear", Polygon([(.585, .770), (.63, .792), (.785, .806), (.785, .758), (.69, .745), (.64, .748)]), (.93, .95, .97), .024, True)
    c.side(Polygon([(-2.40, .690), (-2.12, .745), (-2.02, .850), (-2.05, .905), (-2.38, .905)]), RED, .010); c.side(LineString([(-2.36, .86), (-2.09, .862)]).buffer(.012), HOT, .016)
    c.wrap("rear", LineString([(-.30, .800), (0, .806), (.30, .800)]).buffer(.007), (.62, .64, .68), .010); c.wrap("rear", LineString([(-.86, .945), (0, .968), (.86, .945)]).buffer(.006), LINE, .008)
    c.wrap("rear", LineString([(-.52, .77), (-.47, .575), (.47, .575), (.52, .77)]).buffer(.005), INK, .008); c.wrap("rear", Polygon([(-.31, .765), (-.27, .640), (.27, .640), (.31, .765)]), (.80, .81, .83), .010); plate(c, .70, False, -.06)
    c.wrap("rear", Polygon([(-.90, .24), (-.86, .355), (.86, .355), (.90, .24)]), (.16, .16, .18), .010); c.wrap("rear", rr(.56, .415, .84, .452, .008), (.86, .10, .10), .014, True); c.wrap("rear", LineString([(-.88, .505), (0, .490), (.88, .505)]).buffer(.005), LINE, .008)
    c.wrap("rear", Polygon([(.42, .268), (.72, .268), (.75, .335), (.45, .335)]), CHROME, .050, True); c.wrap("rear", Polygon([(.445, .282), (.70, .282), (.722, .322), (.468, .322)]), INK, .056, True)
    for k in (.752, .775, .798): c.side(box(.42, k, .62, k + .006), WH, .014)
    c.wrap("rear", Polygon([(-.55, .90), (-.39, .90), (-.47, .985)]), BLACK, .012); [c.wrap("rear", box(-.56, k, -.38, k + .006), WH, .017) for k in (.918, .938, .958)]
    c.box((.95, 1.00, .70), (.18, .13, .10), WH, True); c.box((.95, .94, .70), (.18, .03, .10), BLACK, True); c.box((0, 1.50, -1.12), (.05, .06, .13), INK)
    c.save("superb", wheel((.66, .67, .70), "turbine", .21, .74))

# ------------------------------------------------------------------ 4. dark green Torino
def torino():
    GR = (.08, .27, .20); LT = (.13, .36, .27); c = Car(GR, [(2.42, .24), (2.52, .34), (2.60, .50), (2.62, .74), (2.52, .82), (1.80, .895), (1.10, .93), (.70, .955), (.50, .99), (.20, 1.15), (-.10, 1.275), (-.45, 1.31), (-.90, 1.285), (-1.40, 1.16), (-1.95, 1.00), (-2.30, .91), (-2.52, .86), (-2.60, .80), (-2.61, .52), (-2.52, .36), (-2.35, .28)],
        [(2.65, .84), (2.3, .92), (1.6, .955), (.8, .95), (-.6, .965), (-1.3, .985), (-2.0, .95), (-2.65, .86)], [(.2, .92), (.4, .97), (.60, 1.0), (.78, .975), (.90, .93), (1.0, .88)], [(-2.7, .84), (-1.9, .885), (-1.2, .915), (-.6, .885), (.7, .875), (1.6, .87), (2.7, .81)],
        {"z0": .72, "z1": -2.10, "wb": .80, "wt": .60, "top": 1.31, "plan": tab([(.7, .97), (-.2, 1), (-1.2, 1.0), (-2.1, .88)])}, (1.55, -1.42), .35, .40, crown=.03, nose=.06, tail=.05)
    c.lip = CHROME; c.track = .82; c.screen(.62, .02, .73, .60, CHROME, .025); c.screen(-1.80, -1.02, .60, .55, CHROME, .022)
    for z in c.ax:                                                                                  # chrome arch trims (body was built before)
        A = np.linspace(.0, math.pi, 22); c.side(LineString([(z + .425 * math.cos(t), .35 + .425 * math.sin(t)) for t in A]).buffer(.013), CHROME, .016)
    c.window([(.44, .925), (.16, 1.09), (-.06, 1.185), (-.30, 1.225), (-.86, 1.205), (-1.04, 1.08), (-.98, .945), (-.60, .925)], frame=CHROME, w=.022); c.side(box(-.42, .93, -.405, 1.22), INK, .03)
    c.side(LineString([(.58, .87), (.56, .30), (-.78, .30), (-.84, .88)]).buffer(.006), INK, .006); c.side(LineString([(2.5, .74), (1.6, .80), (.5, .76), (-.5, .745), (-1.3, .80), (-2.45, .72)]).buffer(.010), LT, .007); c.side(rr(-.76, .78, -.60, .815, .012), CHROME, .035)
    c.side(box(-.96, .245, 1.09, .325), (.78, .80, .82), .014); [c.side(box(-.96, y, 1.09, y + .006), INK, .02) for y in (.268, .292)]
    c.wrap("front", Polygon([(-.86, .50), (.86, .50), (.88, .755), (-.88, .755)]), INK, .010); c.wrap("front", box(-.80, .52, .80, .735), (.16, .16, .18), .014)
    for y in np.linspace(.545, .705, 5):
        for x in np.linspace(-.74, .74, 21): 
            if abs(x) < .46: c.wrap("front", box(x - .027, y - .010, x + .020, y + .012), (.80, .82, .84), .02, st=.2)
    for x in (.55, .735): c.wrap("front", circ(x, .628, .098), CHROME, .022, True); c.wrap("front", circ(x, .628, .080), (.72, .80, .84), .03, True); c.wrap("front", circ(x - .01, .64, .04), WHITE, .036, True)
    c.wrap("front", rr(-.06, .58, .06, .67, .01), (.75, .10, .12), .026)
    c.bumper(.42, .062, CHROME, True, .05, .42, .10, lambda u: .06 * abs(u) ** 3); c.box((0, .27, 2.50), (1.62, .10, .20), (.12, .12, .14), rx=.35); c.box((0, .33, 2.80), (.44, .16, .015), (.90, .90, .88)); [c.box((x, .33, 2.81), (.03, .07, .01), INK) for x in (-.12, -.05, .05, .12)]
    c.side(rr(2.20, .50, 2.34, .565, .01), CHROME, .014); c.side(rr(2.215, .512, 2.325, .553, .008), (.98, .60, .12), .02); c.side(rr(-2.36, .53, -2.18, .60, .01), CHROME, .014); c.side(rr(-2.345, .542, -2.195, .588, .008), (.85, .12, .14), .02)
    c.m.new()                                                                                       # twin-nostril bonnet scoop
    for sg in (1, -1):
        P = [(sg * .02, 1.45), (sg * .34, 1.36), (sg * .36, .95), (sg * .02, .95)]; y = lambda z: float(np.interp(z, [.7, 1.1, 1.8], [.985, .96, .925])); hgt = (.075, .06, 0, 0)
        T = [(p[0], y(p[1]) + h, p[1]) for p, h in zip(P, hgt)]; B = [(p[0], y(p[1]) - .03, p[1]) for p in P]; c.m.quad(*T, GR, (0, 1, 0)); c.m.quad(B[0], B[1], T[1], T[0], INK, (0, 0, 1)); c.m.quad(B[1], B[2], T[2], T[1], GR, (sg, 0, 0)); c.m.quad(B[0], B[3], T[3], T[0], GR, (-sg, 0, 0))
        for k in (.3, .65): a, b = np.array(B[0]) * (1 - k) + np.array(T[0]) * k, np.array(B[1]) * (1 - k) + np.array(T[1]) * k; c.m.quad(a + (0, 0, .006), b + (0, 0, .006), b + (0, .008, .006), a + (0, .008, .006), (.5, .5, .52), (0, 0, 1))
    c.wrap("top", LineString([(.40, .8), (.46, 2.4)]).buffer(.007), LT, .007, True); c.wrap("top", LineString([(.80, .8), (.80, 2.45)]).buffer(.006), INK, .006, True)
    c.box((.55, 1.25, .95), (.012, .62, .012), CHROME); c.box((.92, .985, .46), (.17, .10, .13), GR, True)
    c.wrap("rear", rr(-.80, .655, .80, .80, .015), INK, .010); [c.wrap("rear", rr(a, .69, b, .765, .01), (.30, .31, .33), .016) for a, b in ((-.74, -.06), (.06, .74))]; c.wrap("rear", circ(0, .728, .018), CHROME, .02)
    c.wrap("rear", rr(-.80, .505, .80, .64, .015), CHROME, .012); c.wrap("rear", rr(-.785, .517, .785, .628, .01), INK, .018); c.wrap("rear", rr(-.775, .525, .775, .62, .01), (.66, .07, .09), .022)
    for x in np.linspace(-.70, .70, 13): c.wrap("rear", box(x - .006, .525, x + .006, .62), INK, .028)
    c.wrap("rear", box(-.775, .568, .775, .576), INK, .028); [c.wrap("rear", box(x - .04, .578, x + .04, .612), (1, .42, .38), .030) for x in (-.40, .40)]
    c.bumper(.435, .055, CHROME, False, .04, .34, .09); c.box((0, .34, -2.76), (.40, .14, .015), (.90, .90, .88)); [c.box((x, .34, -2.77), (.03, .07, .01), INK) for x in (-.12, -.05, .05, .12)]
    c.save("torino", wheel((.80, .82, .84), "slots", .25, .70, letters=True, hub=(.5, .52, .55)))
# ------------------------------------------------------------------ 5. white family van
def touran():
    WH = (.96, .96, .95); GR = (.70, .72, .75); c = Car(WH, [(2.03, .20), (2.15, .31), (2.20, .54), (2.17, .74), (2.05, .88), (1.74, 1.00), (1.44, 1.08), (1.25, 1.14), (.92, 1.33), (.52, 1.55), (.12, 1.645), (-.45, 1.675), (-1.15, 1.66), (-1.70, 1.615), (-1.92, 1.55), (-2.02, 1.38), (-2.10, 1.10), (-2.15, .93), (-2.19, .68), (-2.20, .44), (-2.13, .28), (-2.04, .20)],
        [(2.22, .77), (2.0, .855), (1.5, .89), (.8, .897), (-1.5, .897), (-1.95, .875), (-2.22, .80)], [(.2, .94), (.4, .985), (.62, 1.0), (.85, .99), (1.0, .965), (1.12, .93)], [(-2.22, 1.07), (-1.2, 1.05), (.8, 1.01), (1.5, 1.0), (2.22, .97)],
        {"z0": 1.28, "z1": -2.09, "wb": .835, "wt": .665, "top": 1.67, "plan": tab([(1.28, .95), (.3, 1), (-1.3, 1), (-2.05, .93)])}, (1.36, -1.32), .33, .37, crown=.035, nose=.13, tail=.055)
    c.track = .775; c.screen(1.18, .50, .74, .63)
    c.window([(.84, 1.07), (.62, 1.24), (.32, 1.45), (.16, 1.53), (-.30, 1.56), (-.32, 1.07)], w=.03); c.window([(1.12, 1.075), (.95, 1.075), (.95, 1.165)], w=.018)
    c.window([(-.42, 1.075), (-.42, 1.56), (-1.14, 1.55), (-1.17, 1.085)], w=.03); c.window([(-1.28, 1.095), (-1.27, 1.54), (-1.66, 1.51), (-1.86, 1.15), (-1.84, 1.11)], w=.025)
    for l in ([(1.00, .99), (.95, .32), (-.34, .32), (-.37, 1.05)], [(-.37, 1.05), (-.34, .32), (-.92, .32), (-1.05, .58), (-1.22, .80), (-1.22, 1.07)]): c.side(LineString(l).buffer(.006), INK, .006)
    c.side(LineString([(1.95, .86), (1.0, .90), (-1.0, .935), (-2.0, .95)]).buffer(.006), GR, .006)
    c.side(rr(-.28, .54, .88, .60, .02), (.89, .89, .88), .022); c.side(rr(-.96, .54, -.40, .60, .02), (.89, .89, .88), .022); c.side(box(-.95, .235, .98, .30), (.30, .30, .33), .009)
    for z in (-.16, -1.02): c.side(rr(z - .10, .865, z + .10, .905, .015), (.99, .99, .99), .035); c.side(LineString([(z - .10, .862), (z + .10, .862)]).buffer(.005), INK, .036)
    c.side(circ(-1.62, .90, .075), GR, .006, False, -1); c.side(circ(-1.62, .90, .066), WH, .010, False, -1)
    # nose: a narrow dark grille with three silver lines, big lamps, a wide opening below
    c.wrap("front", Polygon([(-.42, .69), (.42, .69), (.46, .795), (-.46, .795)]), INK, .010)
    for y in (.712, .745, .778): c.wrap("front", box(-.43, y - .005, .43, y + .005), CHROME, .018)
    c.wrap("front", Polygon([(.45, .70), (.52, .625), (.76, .635), (.845, .72), (.855, .835), (.70, .84), (.47, .80)]), INK, .010, True); c.wrap("front", circ(.575, .722, .062), CHROME, .017, True); c.wrap("front", circ(.575, .722, .042), (.97, .97, .90), .023, True)
    c.wrap("front", circ(.725, .735, .066), CHROME, .017, True); c.wrap("front", circ(.725, .735, .045), (.86, .93, .97), .023, True); c.wrap("front", Polygon([(.80, .70), (.835, .74), (.84, .81), (.805, .81)]), (.98, .60, .16), .018, True)
    c.side(Polygon([(2.17, .69), (1.86, .80), (1.80, .875), (2.02, .865)]), INK, .010); c.side(Polygon([(2.13, .725), (1.92, .80), (1.88, .85), (2.02, .845)]), (.72, .82, .88), .016)
    c.wrap("front", rr(-.52, .275, .52, .43, .03), INK, .010)
    for y in (.315, .352, .389): c.wrap("front", box(-.50, y - .006, .50, y + .006), (.34, .35, .38), .016)
    c.wrap("front", Polygon([(.55, .29), (.76, .32), (.78, .42), (.55, .43)]), INK, .010, True); c.wrap("front", circ(.655, .365, .042), (.92, .94, .95), .018, True); c.wrap("front", LineString([(-.78, .45), (.78, .45)]).buffer(.006), GR, .010); plate(c, .555, True, -.04)
    c.wrap("top", LineString([(.60, 1.30), (.44, 1.75), (.36, 1.98)]).buffer(.006), GR, .006, True)
    # tail: upright window, lamps round the corner, a small swede on the lid because of her name
    p = Polygon([(-.66, 1.10), (.66, 1.10), (.615, 1.475), (-.615, 1.475)]).buffer(-.04).buffer(.04, 4); c.wrap("rear", p.buffer(.035, 3), BLACK, .008); c.wrap("rear", p, GLASS, .014)
    c.wrap("rear", Polygon([(-.40, 1.10), (-.22, 1.10), (-.02, 1.475), (-.20, 1.475)]).intersection(p.buffer(-.02)), SHINE, .020); c.wrap("rear", Polygon([(-.12, 1.10), (-.05, 1.10), (.15, 1.475), (.08, 1.475)]).intersection(p.buffer(-.02)), SHINE, .020)
    c.wrap("rear", rr(-.02, 1.115, .40, 1.14, .01), INK, .035); c.wrap("rear", rr(-.22, 1.535, .22, 1.56, .01), (.80, .08, .10), .03)
    c.wrap("rear", Polygon([(.40, .80), (.40, .945), (.60, .985), (.86, 1.0), (.87, .785), (.60, .775)]), INK, .010, True); c.wrap("rear", Polygon([(.415, .812), (.415, .935), (.60, .97), (.86, .985), (.86, .80), (.60, .79)]), (.78, .06, .10), .016, True)
    c.wrap("rear", box(.592, .78, .604, .975), INK, .022, True); c.wrap("rear", rr(.43, .825, .58, .862, .012), (.95, .95, .94), .022, True); c.wrap("rear", circ(.71, .895, .048), (1., .40, .38), .022, True); c.side(Polygon([(-2.21, .785), (-1.95, .80), (-1.93, .97), (-2.16, .995)]), (.78, .06, .10), .012)
    c.wrap("rear", LineString([(-.70, 1.04), (-.62, .56), (.62, .56), (.70, 1.04)]).buffer(.006), INK, .008); plate(c, .70, False, -.05); c.wrap("rear", LineString([(-.82, .50), (.82, .50)]).buffer(.005), GR, .008); c.wrap("rear", rr(.44, .385, .74, .43, .012), (.82, .10, .12), .012, True); c.wrap("rear", box(-.78, .235, .78, .30), (.30, .30, .33), .010)
    c.wrap("rear", circ(0, .90, .062, 18, .92), INK, .012); c.wrap("rear", circ(0, .90, .052, 18, .92), (.97, .93, .84), .018); c.wrap("rear", circ(0, .90, .052, 18, .92).intersection(box(-1, .905, 1, 2)), (.62, .28, .62), .022); c.wrap("rear", Polygon([(-.009, .84), (.009, .84), (0, .805)]), INK, .018)
    for dx, h in ((-.045, .035), (0, .055), (.045, .035)): c.wrap("rear", LineString([(0, .945), (dx, .955 + h)]).buffer(.012), (.25, .62, .24), .024)
    # roof rails, aerial, mirrors
    for sg in (1, -1): c.tube([(sg * .625, 1.60, .20), (sg * .645, 1.70, .02), (sg * .655, 1.735, -.40), (sg * .655, 1.735, -1.05), (sg * .645, 1.70, -1.52), (sg * .625, 1.60, -1.70)], .020, GR, 8)
    c.box((0, 1.70, -1.62), (.045, .07, .14), INK, rx=-.25); c.box((.985, 1.115, .80), (.17, .15, .10), WH, True); c.box((.985, 1.035, .80), (.17, .03, .10), BLACK, True); c.box((.90, 1.05, .80), (.10, .03, .04), BLACK, True); c.box((.985, 1.115, .748), (.14, .115, .012), SHINE, True)
    c.save("touran", wheel((.76, .78, .81), "spoke5", .21, .76))
# ------------------------------------------------------------------ the cars of the streets: invented ones, no make has them
CITY = os.path.join(OUT, "..", "mesto"); PAINT = (.86, .34, .30)      # this colour is changed for the paint of each car (cartoon.gd city_paint)
SEC = [(.2, .94), (.4, .985), (.62, 1.0), (.85, .985), (1.0, .955), (1.15, .93), (2.3, .93)]; SIL = (.72, .74, .78); LAMP = (.93, .95, .90); RED, AMB = (.80, .07, .10), (.98, .58, .14)
def new(paint, o, w, belt, cab, ax, wr, arch=None, **k):
    zf, zr = max(q[0] for q in o), min(q[0] for q in o); L = zf - zr
    c = Car(paint, o, [(zf + .03, w * .85), (zf - .25, w * .95), (zf - .75, w * .99), ((zf + zr) / 2, w), (zr + .7, w * .995), (zr + .22, w * .96), (zr - .03, w * .89)], SEC, belt, cab, ax, wr, arch or wr + .04, **{"nose": .13, "tail": .08, **k})
    c.track = w - .10; c.out = CITY; c.zf, c.zr, c.w = zf, zr, w; return c
def doors(c, cuts, y0, handles, line=None):
    for l in cuts: c.side(LineString(l).buffer(.007), INK, .007)
    for z, y in handles: c.side(rr(z - .10, y - .02, z + .10, y + .02, .015), SIL, .030)
    if line: c.side(LineString(line).buffer(.007), INK, .006)
def sill(c, y, z0, z1, h=.07, col=(.24, .24, .27)): c.side(box(z1, y, z0, y + h), col, .012)
def mirrors(c, z, y, col): x = c.W(z, y - .02); c.box((x + .10, y + .02, z), (.18, .13, .10), col, True); c.box((x + .10, y + .02, z - .055), (.14, .095, .012), SHINE, True); c.box((x + .01, y - .02, z), (.08, .04, .05), BLACK, True)
def lamps(c, y, h, x0, x1, kind="slim"):
    """headlamps"""
    if kind == "round":
        for x in ((x0 + h * .55, x1 - h * .5) if x1 - x0 > 2.0 * h else ((x0 + x1) / 2,)): c.wrap("front", circ(x, y, h * .60), CHROME, .012, True); c.wrap("front", circ(x, y, h * .47), LAMP, .018, True); c.wrap("front", circ(x, y, h * .2), (1, 1, .98), .022, True)
        return
    p = {"slim": [(x0, y - h * .25), (x0 + .05, y - h * .5), (x1, y - h * .15), (x1 + .03, y + h * .55), (x0 + .02, y + h * .35)], "box": [(x0, y - h / 2), (x1, y - h / 2), (x1 + .01, y + h / 2), (x0, y + h / 2)], "drop": [(x0, y - h * .1), (x0 + (x1 - x0) * .4, y - h * .55), (x1, y - h * .4), (x1 + .02, y + h * .7), (x0 + (x1 - x0) * .5, y + h * .4)]}[kind]
    P = Polygon(p); c.wrap("front", P, INK, .010, True); c.wrap("front", P.buffer(-.016), LAMP, .016, True); d = x1 - x0; c.wrap("front", circ(x0 + d * .42, y, h * .26), (.70, .80, .88), .021, True); c.wrap("front", circ(x0 + d * .42, y, h * .15), (1, 1, 1), .025, True)
    c.wrap("front", Polygon([(x1 - .05, y - h * .3), (x1 + .02, y - h * .25), (x1 + .02, y + h * .45), (x1 - .03, y + h * .4)]).intersection(P.buffer(-.012)), AMB, .022, True)
def grille(c, y, h, x, kind="bars", col=CHROME):
    p = Polygon([(-x, y + h / 2), (-x * .86, y - h / 2), (x * .86, y - h / 2), (x, y + h / 2)]); c.wrap("front", p.buffer(.016, 2), col, .009); c.wrap("front", p, INK, .015)
    if kind == "bars":
        for k in range(1, 4): c.wrap("front", box(-x * .92, y - h / 2 + h * k / 4 - .006, x * .92, y - h / 2 + h * k / 4 + .006), SIL, .020)
    elif kind == "teeth":
        for q in np.linspace(-x * .8, x * .8, 11): c.wrap("front", box(q - .007, y - h * .42, q + .007, y + h * .42), SIL, .020)
    elif kind == "net":
        for q in np.linspace(-x * .8, x * .8, 9): c.wrap("front", box(q - .004, y - h * .42, q + .004, y + h * .42), (.40, .41, .45), .019)
        for k in range(1, 3): c.wrap("front", box(-x * .9, y - h / 2 + h * k / 3 - .004, x * .9, y - h / 2 + h * k / 3 + .004), (.40, .41, .45), .020)
def chin(c, y, h, x, fog=True):
    c.wrap("front", rr(-x, y - h / 2, x, y + h / 2, .02), INK, .010); c.wrap("front", box(-x * .95, y - .006, x * .95, y + .006), (.38, .39, .42), .016)
    if fog: c.wrap("front", circ(x + .12, y, .055), INK, .010, True); c.wrap("front", circ(x + .12, y, .038), LAMP, .016, True)
def tails(c, y, h, x0, x1, side=True, kind="box"):
    if kind == "round":
        for x in (x0 + h * .5, x0 + h * 1.55): c.wrap("rear", circ(x, y, h * .52), INK, .010, True); c.wrap("rear", circ(x, y, h * .42), RED, .016, True); c.wrap("rear", circ(x, y, h * .17), (1, .5, .45), .021, True)
        return
    P = Polygon([(x0, y - h * .4), (x1, y - h / 2), (x1 + .02, y + h / 2), (x0 + .02, y + h * .42)]); c.wrap("rear", P, INK, .010, True); c.wrap("rear", P.buffer(-.014), RED, .016, True); d = x1 - x0
    c.wrap("rear", box(x0 + d * .16, y - h * .22, x0 + d * .42, y + h * .02), (.96, .96, .94), .021, True); c.wrap("rear", box(x0 + d * .56, y + h * .02, x0 + d * .86, y + h * .3), (1, .42, .38), .021, True)
    if side: c.side(Polygon([(c.zr - .01, y - h / 2), (c.zr + .20, y - h * .42), (c.zr + .20, y + h * .42), (c.zr + .03, y + h / 2)]), RED, .012)
def back(c, y, x, ylid, yb):
    """number plate, edge of the lid, bumper line and reflectors"""
    c.wrap("rear", LineString([(-x, ylid), (-x * .92, yb + .04), (x * .92, yb + .04), (x, ylid)]).buffer(.007), INK, .008); plate(c, y, False, -.05); c.wrap("rear", LineString([(-c.w, yb - .02), (c.w, yb - .02)]).buffer(.006), INK, .008); c.wrap("rear", rr(x * .72, yb - .14, x * 1.06, yb - .10, .01), RED, .012, True)
    c.wrap("rear", box(-c.w * .85, yb - .27, c.w * .85, yb - .20), (.26, .26, .29), .010)
def rear_glass(c, y0, y1, x0, x1, wiper=True):
    p = Polygon([(-x0, y0), (x0, y0), (x1, y1), (-x1, y1)]).buffer(-.04).buffer(.04, 3); c.wrap("rear", p.buffer(.03, 2), BLACK, .008); c.wrap("rear", p, GLASS, .014); h = (y1 - y0) * .5; c.wrap("rear", Polygon([(-x0 * .5, y0), (-x0 * .2, y0), (-x0 * .2 + h, y1), (-x0 * .5 + h, y1)]).intersection(p.buffer(-.02)), SHINE, .020)
    if wiper: c.wrap("rear", rr(-.02, y0 + .02, x0 * .6, y0 + .042, .008), INK, .026)
def pipe(c, x, y, r=.035): c.disc((x, y, c.zr + .03), r, SIL, (0, 0, -1), 12, .06); c.disc((x, y, c.zr - .03), r * .7, INK, (0, 0, -1), 12, .01)
def rims(col, style, w=.21, r=.74): return wheel(col, style, w, r)

def sedan(name="sedan", paint=PAINT, extra=None):
    c = new(paint, [(2.08, .22), (2.20, .33), (2.25, .54), (2.21, .72), (2.07, .82), (1.65, .91), (1.18, .98), (.98, 1.01), (.55, 1.21), (.18, 1.375), (-.20, 1.44), (-.65, 1.44), (-1.02, 1.385), (-1.38, 1.22), (-1.64, 1.075), (-1.82, 1.04), (-2.10, 1.02), (-2.21, .93), (-2.25, .66), (-2.22, .40), (-2.12, .25), (-2.02, .20)], .895,
        [(-2.25, 1.0), (-1.3, .995), (.8, .955), (1.5, .955), (2.25, .97)], {"z0": 1.02, "z1": -1.72, "wb": .80, "wt": .60, "top": 1.44, "plan": tab([(1.0, .96), (.2, 1), (-1.0, .985), (-1.7, .86)])}, (1.38, -1.32), .33)
    c.screen(.93, .21, .72, .59); c.screen(-1.60, -1.08, .63, .55)
    c.window([(.70, 1.0), (.52, 1.10), (.15, 1.285), (-.04, 1.34), (-.21, 1.35), (-.23, 1.0)], w=.028); c.window([(-.32, 1.0), (-.32, 1.355), (-.70, 1.345), (-1.0, 1.27), (-1.22, 1.10), (-1.20, 1.03)], w=.028)
    c.side(LineString([(.82, .975), (-1.32, 1.02)]).buffer(.010), CHROME, .022)
    doors(c, ([(.90, .95), (.86, .32), (-.25, .32), (-.28, .97)], [(-.28, .97), (-.25, .32), (-.82, .32), (-.96, .60), (-1.10, .97)]), .3, ((-.14, .87), (-.98, .885)), [(1.9, .80), (0, .83), (-2.1, .87)]); sill(c, .235, .97, -.93); mirrors(c, .66, 1.03, paint)
    lamps(c, .72, .15, .46, .80); grille(c, .66, .15, .36); plate(c, .51, True, -.04); chin(c, .36, .11, .46); c.wrap("top", LineString([(.42, 1.05), (.36, 1.5), (.30, 1.95)]).buffer(.006), INK, .006, True)
    tails(c, .84, .17, .42, .82); back(c, .72, .60, .98, .55); pipe(c, .52, .26)
    if extra: extra(c)
    c.save(name, rims(SIL, "spoke5"))
def taxi():
    def x(c):
        for i in range(16):
            for j in range(2):
                if (i + j) % 2 == 0: z = -1.0 + i * .125; c.side(box(z, .60 + j * .085, z + .125, .685 + j * .085), INK, .014)
        c.box((0, 1.52, -.15), (.62, .17, .24), (1., .93, .55)); c.box((0, 1.445, -.15), (.70, .03, .30), INK)
        for q in (-.17, 0, .17): c.box((q, 1.52, -.025), (.06, .10, .012), INK); c.box((q, 1.52, -.275), (.06, .10, .012), INK)
    sedan("taxi", (.98, .76, .12), x)
def stripes(c, y, h, a, b, z0, z1):
    c.side(box(z1, y, z0, y + h), a, .013); n = int((z0 - z1) / .28)
    for i in range(0, n, 2): z = z1 + i * .28; c.side(box(z, y + h * .5, z + .28, y + h), b, .019); c.side(box(z + .28, y, min(z0, z + .56), y + h * .5), b, .019)
def lightbar(c, y, z, w=1.05, col=(.12, .35, .95)):
    c.box((0, y, z), (w, .05, .24), INK); c.box((w * .31, y + .07, z), (w * .34, .11, .22), col, True); c.box((0, y + .06, z), (w * .22, .08, .20), (.9, .92, .95))
def police():
    def x(c): stripes(c, .60, .22, (.10, .28, .72), (.98, .86, .10), 1.0, -1.02); lightbar(c, 1.47, -.28); c.wrap("top", box(-.70, 1.35, .70, 1.62), (.10, .28, .72), .010); c.wrap("rear", box(-.38, .885, .38, .95), (.10, .28, .72), .012)
    sedan("police", (.95, .95, .95), x)
def hatch():
    c = new(PAINT, [(1.86, .22), (1.96, .33), (2.0, .55), (1.97, .74), (1.85, .86), (1.45, .97), (1.17, 1.04), (.98, 1.08), (.55, 1.32), (.20, 1.455), (-.20, 1.51), (-.80, 1.505), (-1.28, 1.455), (-1.52, 1.37), (-1.76, 1.10), (-1.88, .95), (-1.97, .72), (-2.0, .45), (-1.94, .28), (-1.86, .20)], .87,
        [(-2.0, 1.02), (-1.2, 1.015), (.8, .98), (1.5, .96), (2.0, .97)], {"z0": 1.02, "z1": -1.80, "wb": .785, "wt": .60, "top": 1.51, "plan": tab([(1.0, .95), (.2, 1), (-1.0, .99), (-1.75, .89)])}, (1.26, -1.24), .32)
    c.screen(.93, .22, .70, .585); c.screen(-1.74, -1.44, .60, .53); c.wrap("top", rr(-.44, -.45, .44, .06, .05), BLACK, .008); c.wrap("top", rr(-.40, -.41, .40, .02, .04), GLASS, .013)
    c.window([(.72, 1.03), (.52, 1.17), (.18, 1.35), (0, 1.40), (-.22, 1.42), (-.24, 1.03)], w=.028); c.window([(-.33, 1.03), (-.33, 1.425), (-.80, 1.42), (-1.05, 1.375), (-1.12, 1.045)], w=.028); c.window([(-1.21, 1.06), (-1.15, 1.345), (-1.32, 1.27), (-1.46, 1.10)], w=.02)
    doors(c, ([(.90, .97), (.84, .32), (-.27, .32), (-.29, 1.0)], [(-.29, 1.0), (-.27, .32), (-.76, .32), (-.90, .60), (-1.10, 1.0)]), .3, ((-.15, .90), (-.96, .915)), [(1.7, .84), (0, .87), (-1.8, .92)]); sill(c, .235, .88, -.86); mirrors(c, .66, 1.07, INK)
    lamps(c, .765, .21, .40, .76, "drop"); grille(c, .70, .07, .32, None, INK); plate(c, .56, True, -.04); chin(c, .39, .17, .44); c.wrap("top", LineString([(.40, 1.12), (.34, 1.45), (.28, 1.72)]).buffer(.006), INK, .006, True)
    tails(c, .92, .24, .50, .80); back(c, .72, .54, .99, .52); c.wrap("rear", rr(-.16, 1.40, .16, 1.425, .008), RED, .03); pipe(c, .44, .25); c.box((0, 1.555, -1.22), (.03, .07, .10), INK)
    c.save("hatchback", rims(SIL, "turbine", .20, .73))
def suv(name="suv", paint=PAINT, extra=None):
    c = new(paint, [(2.08, .32), (2.20, .42), (2.25, .65), (2.22, .88), (2.09, 1.0), (1.62, 1.08), (1.22, 1.13), (1.03, 1.16), (.66, 1.42), (.34, 1.61), (0, 1.685), (-.90, 1.69), (-1.50, 1.65), (-1.80, 1.56), (-1.96, 1.36), (-2.08, 1.13), (-2.19, .92), (-2.25, .62), (-2.20, .42), (-2.10, .32)], .925,
        [(-2.25, 1.10), (-1.2, 1.09), (.8, 1.06), (1.5, 1.04), (2.25, 1.05)], {"z0": 1.07, "z1": -2.07, "wb": .845, "wt": .68, "top": 1.69, "plan": tab([(1.05, .95), (.2, 1), (-1.2, 1), (-2.0, .92)])}, (1.38, -1.32), .375, .425)
    dk = (.20, .20, .23); c.screen(.98, .37, .76, .66)
    for z in c.ax:                                                             # black plastic round the wheels
        A = np.linspace(.06, math.pi - .06, 14); c.side(Polygon([(z + .50 * math.cos(t), .375 + .50 * math.sin(t)) for t in A] + [(z + .425 * math.cos(t), .375 + .425 * math.sin(t)) for t in A[::-1]]), dk, .022)
    sill(c, .325, .90, -.84, .13, dk)
    c.window([(.76, 1.12), (.56, 1.28), (.30, 1.46), (.12, 1.55), (-.24, 1.575), (-.26, 1.12)], w=.03); c.window([(-.35, 1.12), (-.35, 1.58), (-1.0, 1.57), (-1.03, 1.13)], w=.03); c.window([(-1.12, 1.135), (-1.10, 1.56), (-1.52, 1.52), (-1.76, 1.17)], w=.025)
    doors(c, ([(.94, 1.05), (.90, .46), (-.29, .46), (-.305, 1.08)], [(-.305, 1.08), (-.29, .46), (-.80, .46), (-.92, .72), (-1.07, .90), (-1.07, 1.08)]), .4, ((-.16, .975), (-.95, .99)), [(1.9, .93), (0, .955), (-2.0, .98)]); mirrors(c, .72, 1.16, dk)
    lamps(c, .885, .17, .50, .84, "box"); grille(c, .85, .23, .42, "teeth"); plate(c, .64, True, -.04); c.wrap("front", box(-.86, .335, .86, .47), dk, .009); chin(c, .50, .10, .46); c.wrap("front", Polygon([(-.40, .33), (.40, .33), (.34, .42), (-.34, .42)]), SIL, .022)
    rear_glass(c, 1.17, 1.50, .66, .60); tails(c, 1.0, .30, .62, .86); back(c, .86, .60, 1.10, .62); c.wrap("rear", box(-.86, .335, .86, .47), dk, .012); c.wrap("rear", rr(-.18, 1.545, .18, 1.57, .008), RED, .03); pipe(c, .55, .34)
    for sg in (1, -1): c.tube([(sg * .63, 1.62, .15), (sg * .65, 1.735, .02), (sg * .655, 1.755, -.5), (sg * .65, 1.735, -1.35), (sg * .63, 1.62, -1.52)], .022, INK if extra is None else SIL, 6)
    if extra: extra(c)
    c.save(name, rims(SIL, "spoke5", .24, .70))
def police_suv():
    def x(c): stripes(c, .72, .20, (.10, .28, .72), (.98, .86, .10), .92, -.98); lightbar(c, 1.72, -.25); c.wrap("top", box(-.72, 1.4, .72, 1.66), (.10, .28, .72), .010)
    suv("police_suv", (.95, .95, .95), x)
def pickup():
    c = new(PAINT, [(2.38, .34), (2.50, .45), (2.55, .70), (2.52, .93), (2.39, 1.05), (1.85, 1.12), (1.40, 1.17), (1.20, 1.20), (.88, 1.46), (.60, 1.65), (.30, 1.73), (-.35, 1.735), (-.62, 1.68), (-.74, 1.40), (-.82, 1.16), (-.92, 1.10), (-2.38, 1.10), (-2.50, 1.06), (-2.55, .82), (-2.52, .52), (-2.42, .38)], .94,
        [(-2.55, 1.13), (-.9, 1.09), (.8, 1.085), (1.6, 1.07), (2.55, 1.08)], {"z0": 1.24, "z1": -.84, "wb": .86, "wt": .70, "top": 1.735, "plan": tab([(1.2, .95), (.3, 1), (-.8, .97)])}, (1.62, -1.55), .39, .44, nose=.10)
    dk = (.20, .20, .23); c.screen(1.15, .62, .77, .68); c.window([(.94, 1.15), (.72, 1.33), (.50, 1.49), (.32, 1.58), (.08, 1.61), (.06, 1.15)], w=.03); c.window([(-.03, 1.15), (-.03, 1.615), (-.46, 1.61), (-.60, 1.16)], w=.03)
    c.wrap("top", rr(-.76, -2.40, .76, -.98, .03), INK, .008)
    for k in range(6): c.wrap("top", box(-.70, -2.30 + k * .22, .70, -2.285 + k * .22), (.34, .34, .38), .014)          # a black cover over the back
    for sg in (1, -1): c.tube([(sg * .66, 1.06, -.98), (sg * .62, 1.55, -.93), (0, 1.58, -.93)], .035, SIL, 6)
    doors(c, ([(1.06, 1.05), (1.02, .46), (.02, .46), (.01, 1.10)], [(.01, 1.10), (.02, .46), (-.62, .46), (-.70, 1.10)], [(-.84, 1.10), (-.84, .44)]), .4, ((.14, 1.0), (-.56, 1.0)), [(2.2, .93), (0, .94), (-2.45, .94)]); sill(c, .36, 1.08, -1.05, .10, SIL); mirrors(c, .90, 1.20, dk)
    lamps(c, .92, .19, .58, .86, "box"); grille(c, .90, .24, .52, "bars"); c.wrap("front", box(-.92, .52, .92, .66), SIL, .030); plate(c, .59, True, .02); chin(c, .43, .09, .50)
    tails(c, .90, .30, .74, .90, True); c.wrap("rear", LineString([(-.70, 1.05), (-.70, .72), (.70, .72), (.70, 1.05)]).buffer(.007), INK, .008); c.wrap("rear", rr(-.12, .95, .12, 1.0, .01), INK, .014); c.wrap("rear", box(-.92, .52, .92, .66), SIL, .030); plate(c, .59, False, .02); pipe(c, .66, .40)
    c.save("pickup", rims((.30, .31, .34), "slots", .27, .64))
def muscle(name="muscle", paint=PAINT, two=False):
    c = new(paint, [(2.28, .26), (2.37, .36), (2.42, .58), (2.42, .80), (2.32, .885), (1.65, .95), (1.02, .99), (.76, 1.02), (.44, 1.20), (.12, 1.335), (-.30, 1.375), (-.70, 1.34), (-1.30, 1.16), (-1.82, 1.025), (-2.24, .995), (-2.38, .93), (-2.42, .70), (-2.40, .42), (-2.30, .28)], .93,
        [(-2.42, 1.0), (-1.4, 1.0), (-.6, .96), (.8, .95), (1.6, .97), (2.42, 1.0)], {"z0": .80, "z1": -1.80, "wb": .80, "wt": .575, "top": 1.375, "plan": tab([(.8, .97), (0, 1), (-1, .97), (-1.8, .86)])}, (1.45, -1.35), .35, nose=.09, tail=.07)
    S = WHITE if not two else INK
    for a, b in ((.06, .30),):
        for seg, q0, q1 in (("top", .95, 2.30), ("top", -1.0, .02), ("top", -2.30, -1.84)): c.wrap(seg, box(a, q0, b, q1), S, .007, True)
    c.screen(.72, .15, .70, .56); c.screen(-1.66, -1.0, .58, .52); c.window([(.50, .985), (.40, 1.08), (.10, 1.25), (-.12, 1.29), (-.55, 1.285), (-.86, 1.18), (-1.04, 1.02), (-1.0, .985)], w=.028)
    c.side(box(-.30, .985, -.275, 1.29), CHROME, .024); doors(c, ([(.62, .96), (.62, .34), (-.60, .34), (-.66, .96)],), .3, ((-.50, .86),), [(2.2, .74), (0, .72), (-2.3, .76)]); sill(c, .29, 1.0, -.95, .05, CHROME); mirrors(c, .44, 1.02, CHROME)
    c.wrap("front", rr(-.86, .59, .86, .84, .03), INK, .010); lamps(c, .715, .17, .42, .82, "round"); [c.wrap("front", box(-.38, q - .005, .38, q + .005), SIL, .018) for q in (.64, .69, .74, .79)]; c.bumper(.47, .055, CHROME, True, .03, .32, .08); plate(c, .36, True, .0)
    if two: c.box((0, 1.02, 1.45), (.52, .12, .62), paint); c.box((0, 1.03, 1.765), (.44, .08, .02), INK)
    else: c.wrap("top", rr(-.36, 1.28, -.10, 1.62, .03), INK, .016, True)
    c.wrap("rear", rr(-.84, .70, .84, .90, .02), INK, .010)
    for i in range(3): c.wrap("rear", rr(.27 + i * .19, .725, .43 + i * .19, .875, .015), RED, .016, True); c.wrap("rear", box(.30 + i * .19, .80, .35 + i * .19, .85), (1, .5, .45), .021, True)
    c.bumper(.50, .055, CHROME, False, .03, .32, .08); plate(c, .36, False, .0); pipe(c, .62, .27, .045); pipe(c, .50, .27, .045); c.save(name, rims(CHROME, "slots", .26, .68))
def sports():
    c = new(PAINT, [(2.12, .18), (2.20, .26), (2.22, .39), (2.12, .54), (1.65, .72), (1.20, .845), (.98, .90), (.42, 1.10), (.05, 1.18), (-.40, 1.195), (-.80, 1.13), (-1.40, .99), (-1.90, .945), (-2.10, .925), (-2.20, .80), (-2.22, .50), (-2.15, .30), (-2.05, .20)], .96,
        [(-2.22, .95), (-1.3, .90), (-.4, .84), (.8, .83), (1.4, .80), (2.22, .85)], {"z0": 1.0, "z1": -1.50, "wb": .80, "wt": .56, "top": 1.195, "plan": tab([(1.0, .93), (0, 1), (-.9, .92), (-1.5, .72)])}, (1.32, -1.28), .34, .38, nose=.16, crown=.03)
    c.screen(.93, .10, .70, .53); c.window([(.72, .87), (.45, .99), (.10, 1.10), (-.20, 1.125), (-.46, 1.12), (-.72, .90), (-.68, .87)], w=.026); c.wrap("top", Polygon([(-.50, -1.50), (.50, -1.50), (.46, -.62), (-.46, -.62)]), INK, .008)
    for k in range(5): c.wrap("top", box(-.42, -1.42 + k * .165, .42, -1.33 + k * .165), (.34, .35, .39), .016)
    doors(c, ([(.72, .82), (.78, .30), (-.42, .30), (-.62, .84)],), .3, (), [(1.8, .55), (.5, .60), (-.9, .68)]); c.side(Polygon([(-.56, .42), (-.90, .52), (-.92, .76), (-.70, .70)]), INK, .012); sill(c, .20, .95, -.88, .07); mirrors(c, .58, .90, PAINT)
    P = Polygon([(.42, .50), (.60, .46), (.84, .54), (.86, .62), (.60, .56)]); c.wrap("front", P.buffer(.012), INK, .010, True); c.wrap("front", P, LAMP, .016, True)
    c.wrap("front", Polygon([(-.30, .24), (.30, .24), (.36, .38), (-.36, .38)]), INK, .010); c.wrap("front", Polygon([(.44, .23), (.80, .25), (.84, .41), (.50, .37)]), INK, .010, True); c.wrap("front", box(-.80, .205, .80, .225), SIL, .03); plate(c, .43, True, -.05)
    c.wrap("rear", rr(-.86, .66, .86, .80, .02), INK, .010); tails(c, .73, .13, .46, .84, False, "round"); plate(c, .56, False, -.05); c.wrap("rear", Polygon([(-.70, .22), (.70, .22), (.78, .40), (-.78, .40)]), INK, .012); [c.wrap("rear", box(q - .01, .23, q + .01, .39), (.36, .37, .4), .02) for q in (-.45, -.15, .15, .45)]; pipe(c, .24, .32, .055)
    c.box((.62, 1.02, -1.98), (.04, .16, .12), INK, True); c.box((0, 1.11, -2.02), (1.66, .035, .26), PAINT); c.box((.83, 1.10, -2.02), (.02, .13, .28), INK, True); c.save("sports", rims((.26, .27, .30), "spoke5", .27, .80))
def roadster():
    c = new(PAINT, [(1.98, .20), (2.08, .29), (2.11, .47), (2.02, .64), (1.55, .79), (.95, .875), (.62, .905), (.40, .91), (-.55, .915), (-1.0, .935), (-1.6, .925), (-1.93, .875), (-2.04, .72), (-2.08, .46), (-2.0, .28), (-1.90, .20)], .885, [(-2.1, 1.5), (2.1, 1.5)], None, (1.24, -1.20), .33, .37, nose=.17, tail=.11)
    c.wrap("top", rr(-.66, -.72, .66, .42, .10), INK, .008); c.wrap("top", Polygon([(-.62, .44), (.62, .44), (.58, .60), (-.58, .60)]), (.24, .24, .28), .010); S = (.80, .60, .42)
    for sg in (1, -1): c.box((sg * .32, .90, -.30), (.46, .10, .48), S); c.box((sg * .32, 1.05, -.56), (.44, .36, .12), S, rx=.18); c.box((sg * .32, 1.24, -.60), (.24, .11, .09), S, rx=.18); c.tube([(sg * .52, .92, -.76), (sg * .52, 1.22, -.74), (sg * .32, 1.29, -.74), (sg * .12, 1.22, -.74), (sg * .12, .92, -.76)], .022, CHROME, 6)
    c.m.new(); a, b, d, e = (-.70, .90, .60), (.70, .90, .60), (.60, 1.24, .26), (-.60, 1.24, .26); c.m.quad(a, b, d, e, SHINE, (0, .4, 1)); c.tube([a, e, d, b], .022, INK, 6); c.disc((.32, 1.0, .20), .15, INK, (0, .45, -1), 14, .02, mirror=False); c.disc((.32, 1.005, .185), .10, (.45, .46, .5), (0, .45, -1), 14, .02, mirror=False)
    doors(c, ([(.52, .88), (.56, .30), (-.56, .30), (-.60, .89)],), .3, ((-.44, .80),), [(1.7, .60), (0, .64), (-1.9, .70)]); sill(c, .215, .87, -.82); mirrors(c, .50, .97, PAINT); c.wrap("top", LineString([(.42, .72), (.40, 1.1), (.30, 1.7)]).buffer(.006), INK, .006, True)
    c.wrap("front", Polygon([(.50, .52), (.62, .46), (.80, .52), (.80, .66), (.62, .67)]), INK, .010, True); c.wrap("front", circ(.655, .57, .066), LAMP, .017, True); c.wrap("front", circ(.655, .57, .03), (1, 1, 1), .022, True); c.wrap("front", circ(0, .40, .30, 20, .32), INK, .010); [c.wrap("front", box(-.26, q - .004, .26, q + .004), SIL, .016) for q in (.36, .40, .44)]; plate(c, .27, True, -.03)
    tails(c, .66, .15, .44, .80, False, "round"); back(c, .60, .40, .84, .42); pipe(c, .50, .25, .042); c.save("roadster", rims(SIL, "turbine", .22, .76))
def van(name="van", paint=PAINT, extra=None):
    c = new(paint, [(2.48, .28), (2.58, .40), (2.60, .70), (2.55, .95), (2.41, 1.10), (2.12, 1.22), (1.96, 1.28), (1.62, 1.76), (1.42, 2.02), (1.16, 2.17), (.60, 2.225), (-2.20, 2.225), (-2.48, 2.17), (-2.56, 1.90), (-2.60, 1.20), (-2.60, .60), (-2.55, .36), (-2.45, .28)], .985,
        [(-2.6, 1.20), (1.0, 1.18), (1.9, 1.13), (2.6, 1.15)], {"z0": 2.0, "z1": -2.62, "wb": .925, "wt": .845, "top": 2.225, "plan": tab([(2.0, .93), (1.2, 1), (-2.2, 1), (-2.6, .96)])}, (1.72, -1.62), .36, .41, tail=.03, nose=.10, crown=.02)
    dk = (.22, .22, .25); c.screen(1.92, 1.42, .83, .76); c.window([(1.66, 1.24), (1.46, 1.52), (1.24, 1.78), (.98, 1.85), (.78, 1.85), (.76, 1.24)], w=.03); c.window([(1.86, 1.235), (1.74, 1.235), (1.74, 1.36)], w=.018)
    doors(c, ([(1.72, 1.15), (1.22, .92), (1.16, .40), (.66, .40), (.66, 1.95), (1.05, 1.95)], [(.60, 2.0), (.60, .38), (-.78, .38), (-.78, 2.0), (.60, 2.0)], [(.60, 1.02), (-2.5, 1.02)]), .3, ((.80, 1.10), (.46, .94)), [(2.3, .86), (0, .88), (-2.5, .88)]); c.side(box(-2.50, 1.06, -.84, 1.085), dk, .014); sill(c, .30, 1.26, -1.18, .10, dk); mirrors(c, 1.62, 1.34, dk)
    c.side(rr(-1.16, .52, 1.22, .60, .02), dk, .020); lamps(c, .93, .26, .60, .90, "drop"); grille(c, .90, .13, .48, "bars", dk); plate(c, .66, True, -.03); c.wrap("front", box(-.95, .30, .95, .52), dk, .009); chin(c, .42, .10, .50)
    if extra is None:
        for sg in (1, -1): c.wrap("rear", rr(*sorted((sg * .06, sg * .74)), 1.32, 1.84, .04) if False else rr(min(sg * .06, sg * .74), 1.32, max(sg * .06, sg * .74), 1.84, .04), BLACK, .008); c.wrap("rear", rr(min(sg * .09, sg * .71), 1.35, max(sg * .09, sg * .71), 1.81, .03), GLASS, .014)
    c.wrap("rear", LineString([(0, .55), (0, 2.08)]).buffer(.008), INK, .016); c.wrap("rear", LineString([(-.86, .55), (-.86, 2.08), (.86, 2.08), (.86, .55), (-.86, .55)]).buffer(.007), INK, .010); c.wrap("rear", rr(.03, 1.12, .20, 1.17, .012), INK, .022); plate(c, .95, False, -.03)
    c.wrap("rear", Polygon([(.885, .92), (.96, .92), (.96, 1.42), (.885, 1.42)]), INK, .012, True); c.wrap("rear", box(.895, .95, .95, 1.20), RED, .018, True); c.wrap("rear", box(.895, 1.22, .95, 1.31), AMB, .018, True); c.wrap("rear", box(.895, 1.33, .95, 1.40), (.95, .95, .94), .018, True); c.wrap("rear", box(-.95, .32, .95, .50), dk, .02)
    if extra: extra(c)
    c.save(name, rims((.62, .64, .68), "beetle", .23, .64))
def ambulance():
    Y, B = (.98, .86, .10), (.86, .12, .12)
    def x(c):
        stripes(c, .70, .28, Y, B, 1.18, -2.5); c.side(box(-2.5, 1.95, .55, 2.03), B, .013)
        c.side(Polygon([(-1.05 + .30 * math.cos(math.pi / 2 + k * math.pi / 5) * (1 if k % 2 == 0 else .5), 1.52 + .30 * math.sin(math.pi / 2 + k * math.pi / 5) * (1 if k % 2 == 0 else .5)) for k in range(10)]), (.12, .35, .85), .014)
        c.window([(.42, 1.30), (.42, 1.78), (-.50, 1.78), (-.50, 1.30)], w=.03); lightbar(c, 2.25, .85, 1.35); lightbar(c, 2.25, -2.15, .9)
        for sg in (1, -1): c.wrap("rear", rr(min(sg * .10, sg * .72), 1.36, max(sg * .10, sg * .72), 1.82, .03), GLASS, .014)
        for k in range(5): c.wrap("rear", Polygon([(.04 + k * .16, .60), (.12 + k * .16, .60), (.20 + k * .16, .84), (.12 + k * .16, .84)]).intersection(box(0, .5, .84, 1)), B if k % 2 else Y, .014, True)
    van("ambulance", (.96, .96, .95), x)
FARS = {}
def city():
    global K, FAR
    FAR, K = True, 5.0; streets(); print('far', {k: len(v.t) for k, v in FARS.items()}); FAR, K = False, 1.9; streets(); K = 1.0
def streets():
    sedan(); taxi(); police(); hatch(); suv(); police_suv(); pickup(); muscle(); muscle("muscle2", (.16, .30, .62), True); sports(); roadster(); van(); ambulance()
if __name__ == "__main__": brouk(); shelby(); superb(); torino(); touran(); city()
