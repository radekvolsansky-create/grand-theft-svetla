"""Realistic Superb -> /tmp/superb_real.pkl: list of parts (vertices, normals, faces, material). Panels are cut exactly in a flat drawing of the surface and
triangulated there, then laid on the solid of shape.py; every shut line is a real gap with rounded, folded edges."""
import numpy as np, math, pickle, triangle as tr
from shapely.geometry import Polygon, LineString, Point, MultiPolygon, box
from shapely.ops import unary_union
from shapely import affinity
import os, importlib
SHN = os.environ.get('CAR', 'shape'); SH = importlib.import_module(SHN); globals().update({k: v for k, v in vars(SH).items() if not k.startswith('__')})
TOON = bool(os.environ.get('TOON')); PARTS = []; ZC = getattr(SH, 'ZC', .75)
def add(name, v, n, f, mat, mirror=True):
    v = np.asarray(v, float); n = np.asarray(n, float); f = np.asarray(f, int)
    nf = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]); bad = (nf * n[f].sum(1)).sum(1) < 0; f[bad] = f[bad][:, ::-1]
    PARTS.append((name, v, n, f, mat))
    if mirror: PARTS.append((name + "_r", v * [1, -1, 1], n * [1, -1, 1], f[:, ::-1].copy(), mat))
# ---- three flat drawings of the surface: "P" (x, angle around the middle), "T" (from above), "R" (around the car: s, z)
RR = .85
def lift(k, uv):
    uv = np.atleast_2d(uv); u, v = uv[:, 0], uv[:, 1]
    if k == "P": a = v / RR; return ray(np.c_[u, 0 * u, 0 * u + ZC], np.c_[0 * a, np.cos(a), np.sin(a)], 1.25, .1)[0]
    if k == "T": return ray(np.c_[u, v, 0 * u + 1.7], [0, 0, -1], 0, 1.4)[0]
    if k == "R":
        r = u > LS; m = u < 0; u = np.where(r, 2 * LS - u, np.abs(u)); fl = np.where(r | m, -1., 1.); o, n = O(u), ON(u); q = ray(np.c_[o + n * .06, v], np.c_[-n, 0 * u], 0, .5)[0]; q[:, 1] *= fl; return q
    o, n = O(u), ON(u); return ray(np.c_[o + n * .06, v], np.c_[-n, 0 * u], 0, .5)[0]
def flat(k, p):
    if k == "P": return np.c_[p[:, 0], np.arctan2(p[:, 2] - ZC, np.abs(p[:, 1])) * RR]
    if k == "T": return p[:, :2]
    return np.c_[s_of(p[:, 0], p[:, 1]), p[:, 2]]
def side(P): P = np.asarray(P, float); return ray(np.c_[P[:, 0], 0 * P[:, 0] + 1.1, P[:, 1]], [0, -1, 0], 0, 1.05)[0]      # as seen from the side (x, z)
def dens(P, d=.012, closed=False):
    P = np.asarray(P, float); P = np.r_[P, P[:1]] if closed else P; o = []
    for a, b in zip(P, P[1:]): n = max(1, int(np.ceil(np.linalg.norm(b - a) / d))); o += [a + (b - a) * i / n for i in range(n)]
    return np.array(o if closed else o + [P[-1]])
def smooth(P, d=.012, closed=False, sharp=()):
    """a round curve through the points; at the 'sharp' ones it breaks"""
    P = np.asarray(P, float); n = len(P)
    if closed:
        if not sharp: Q = np.r_[P[-3:], P, P[:3]]; c = np.r_[0, np.cumsum(np.linalg.norm(np.diff(Q, axis=0), axis=1) ** .5)]; u = np.linspace(c[3], c[n + 3], 400)[:-1]; return dens(CS(c, Q)(u), d, True)
        k = sorted(sharp); P = np.roll(P, -k[0], 0); k = [i - k[0] for i in k] + [n]; P = np.r_[P, P[:1]]
    else: k = sorted({0, n - 1, *sharp})
    o = []
    for a, b in zip(k, k[1:]):
        Q = P[a:b + 1]
        if len(Q) == 2: R = Q
        else: c = np.r_[0, np.cumsum(np.linalg.norm(np.diff(Q, axis=0), axis=1) ** .5)]; R = CS(c, Q)(np.linspace(0, c[-1], 120))
        o.append(dens(R, d)[:-1])
    if not closed: o.append(P[-1:])
    return np.concatenate(o)
def poly(k, c3): p = Polygon(flat(k, c3)); return p if p.is_valid else p.buffer(0)
def arr(r): return np.array(r.coords)[:-1]
def tri(pg, area=2.2e-4, lines=(), d=.012):
    V, Sg, H = [], [], []
    def ring(c):
        c = dens(c, d, True); c = c[np.linalg.norm(c - np.roll(c, 1, 0), axis=1) > 1e-5]; q = len(V); V.extend(c.tolist()); Sg.extend([(q + i, q + (i + 1) % len(c)) for i in range(len(c))])
    ring(arr(pg.exterior))
    for h in pg.interiors: ring(arr(h)); H.append(Polygon(h).representative_point().coords[0])
    for l in lines:
        g = LineString(l).intersection(pg.buffer(-.004))
        for q in getattr(g, "geoms", [g]):
            if q.geom_type == "LineString" and q.length > .02:
                c = dens(np.array(q.coords), d); a = len(V); V.extend(c.tolist()); Sg.extend([(a + i, a + i + 1) for i in range(len(c) - 1)])
    D = dict(vertices=np.array(V), segments=np.array(Sg)); 
    if H: D["holes"] = np.array(H)
    r = tr.triangulate(D, f"pq28a{area:.7f}"); return r["vertices"], r["triangles"]
Q = float(os.environ.get("Q", 1))
def panel(name, k, pg, mat, gap=.0021, fold=.016, off=0., area=2.2e-4, lines=(), mirror=True, fmat=None, edge=.0013, bowl=0., seam=None):
    """one sheet of the skin; gap = drawn back from the shut line, fold = how deep its edge is bent inwards, off = pushed out (+) or in (-)"""
    if mirror and k != "P":
        x0, y0, x1, y1 = pg.bounds; ax = None
        if k == "T" and y0 < .004: ax = affinity.scale(pg, 1, -1, origin=(0, 0))
        if k == "R" and x0 < .004: ax = affinity.scale(pg, -1, 1, origin=(0, 0))
        if k == "R" and x1 > LS - .004: ax = affinity.scale(pg, -1, 1, origin=(LS, 0))
        if ax is not None:
            pg = pg.buffer(.0008, join_style=2).union(ax.buffer(.0008, join_style=2)).buffer(-.0008, join_style=2); mirror = False; lines = [np.r_[np.asarray(l)[:0:-1] * [-1, 1], np.asarray(l)] if k == "R" and x0 < .004 else np.r_[np.asarray(l), np.asarray(l)[::-1] * [-1, 1] + [2 * LS, 0]] if k == "R" else l for l in lines]; lines = [*lines, *[np.asarray(l) * [1, -1] if k == "T" else np.asarray(l) * [-1, 1] + [0 if x0 < .004 else 2 * LS, 0] for l in lines if k == "T"]]
    if TOON:
        if mat == "paint" or mat == "glass": gap = max(gap, .0055) if gap else 0
        fold = .07 if name == "lens_f" or name.startswith("lens") else 0; lines = [l for i, l in enumerate(lines) if len(lines) < 4 and i % 3 == 1]; area = area * 9 if area < 2e-3 else area * 3
        if off < -.009 and name.startswith("under"): off = -.012
    for g in getattr(pg.buffer(0), "geoms", [pg.buffer(0)]):
        g0 = g; g = g.buffer(-gap, join_style=1) if gap else g
        if seam is not None: g = unary_union([g, g0.intersection(seam.buffer(gap * 2.5))]).buffer(.0002).buffer(-.0002)
        for q in getattr(g, "geoms", [g]):
            if q.is_empty or q.area < 2e-5: continue
            q = q.simplify(.0022 if TOON else .0004 * Q); v, f = tri(q, area * Q, lines, .075 if TOON else .012 * Q ** .5); p = lift(k, v); n = grad(p, .07) if TOON and mat == 'paint' else grad(p)
            if off: p = p + n * off
            add(name, p, n, f, mat, mirror)
            if fold:
                for r in [q.exterior, *q.interiors]:
                    c = dens(arr(r), .05 if TOON else .012 * Q ** .5, True); a = lift(k, c); N = grad(a); a = a + N * off; t = np.roll(a, -1, 0) - np.roll(a, 1, 0); t /= np.linalg.norm(t, axis=1)[:, None]; B = np.cross(t, N)
                    e = lift(k, c + (lambda w: np.c_[w[:, 1], -w[:, 0]])((np.roll(c, -1, 0) - np.roll(c, 1, 0)) / np.linalg.norm(np.roll(c, -1, 0) - np.roll(c, 1, 0), axis=1)[:, None]) * (.003 if (r is q.exterior) == r.is_ccw else -.003))
                    B *= np.where((B * (e - a)).sum(1) < 0, -1, 1)[:, None]
                    R = [(a, N), (a + B * edge * .7 - N * edge * .3, (N + B) * .7071), (a + B * edge - N * edge, B), (a + B * edge - N * (fold + edge), B)]
                    keep = np.ones(len(c), bool) if seam is None else np.array([seam.distance(Point(z_)) > gap * 1.5 for z_ in c]); m = len(c); V = np.concatenate([x for x, _ in R]); NN = np.concatenate([x for _, x in R]); i = np.arange(m); j = (i + 1) % m
                    fs = np.concatenate([np.r_[np.c_[i + m * w, j + m * w, j + m * w + m], np.c_[i + m * w, j + m * w + m, i + m * w + m]] for w in range(len(R) - 1)]); fs = fs[(keep[fs % m]).any(1)]; add(name + "_e", V, NN, fs, fmat or mat, mirror)
def strip(name, c3, w, mat, h=.004, closed=False, mirror=True, up=None):
    """a raised moulding along a curve lying on the skin"""
    a = np.asarray(c3); st_ = 1
    if TOON and len(a) > 9: st_ = max(1, round(.05 / max(1e-4, np.median(np.linalg.norm(np.diff(a, axis=0), axis=1))))); st_ = min(st_, len(a) // 8); k_ = np.arange(0, len(a), st_); k_ = k_ if closed or k_[-1] == len(a) - 1 else np.r_[k_, len(a) - 1]; w = np.asarray(w)[k_] if np.ndim(w) else w; a = a[k_]
    N = grad(a); t = (np.roll(a, -1, 0) - np.roll(a, 1, 0)); 
    if not closed: t[0] = a[1] - a[0]; t[-1] = a[-1] - a[-2]
    w = np.broadcast_to(np.asarray(w, float), (len(a),))[:, None]; t /= np.linalg.norm(t, axis=1)[:, None]; B = np.cross(t, N); an = np.linspace(0, math.pi, 9 if not TOON else 4); V, NN = [], []
    for q in an: V.append(a + B * math.cos(q) * w / 2 + N * (math.sin(q) ** .6 * h - .0005)); u = B * math.cos(q) * h + N * math.sin(q) * w / 2; NN.append(u / np.linalg.norm(u, axis=1)[:, None])
    m = len(a); i = np.arange(m if closed else m - 1); j = (i + 1) % m
    f = np.concatenate([np.r_[np.c_[i + m * k, j + m * k, j + m * k + m], np.c_[i + m * k, j + m * k + m, i + m * k + m]] for k in range(len(an) - 1)]); add(name, np.concatenate(V), np.concatenate(NN), f, mat, mirror)
def surf(name, G, mat, mirror=True, flip=False, wrap=(False, False)):
    """grid of points -> smooth sheet"""
    G = np.asarray(G, float)
    if TOON:
        for ax in (0, 1):
            m_ = G.shape[ax]; lim = 14 if wrap[ax] else 7
            if m_ > lim + 2: k_ = np.unique(np.round(np.linspace(0, m_ if wrap[ax] else m_ - 1, lim, endpoint=not wrap[ax])).astype(int)); G = np.take(G, k_, axis=ax)
    a, b = G.shape[:2]
    du = np.gradient(G, axis=0) if not wrap[0] else np.roll(G, -1, 0) - np.roll(G, 1, 0); dv = np.gradient(G, axis=1) if not wrap[1] else np.roll(G, -1, 1) - np.roll(G, 1, 1)
    n = np.cross(du, dv); n /= np.maximum(np.linalg.norm(n, axis=2), 1e-9)[..., None]; n = -n if flip else n; i, j = np.meshgrid(np.arange(a if wrap[0] else a - 1), np.arange(b if wrap[1] else b - 1), indexing="ij"); i, j = i.ravel(), j.ravel(); I = lambda x, y: (x % a) * b + y % b
    add(name, G.reshape(-1, 3), n.reshape(-1, 3), np.r_[np.c_[I(i, j), I(i + 1, j), I(i + 1, j + 1)], np.c_[I(i, j), I(i + 1, j + 1), I(i, j + 1)]], mat, mirror)
def rbox(name, c, s, mat, r=.01, rot=None, mirror=True, n=3 if float(os.environ.get('Q', 1)) >= 3 else 5):
    """box with round edges"""
    s = np.asarray(s, float) / 2; r = min(r, *(s * .98)); 
    for ax in range(3):
        for sg in (-1, 1):
            n = 0 if TOON else n; u = np.linspace(-1, 1, 2 * n + 2); A, B = np.meshgrid(np.sign(u) * np.abs(u) ** .5, np.sign(u) * np.abs(u) ** .5, indexing="ij"); P = np.zeros((*A.shape, 3)); P[..., ax] = sg * s[ax]; P[..., (ax + 1) % 3] = A * s[(ax + 1) % 3]; P[..., (ax + 2) % 3] = B * s[(ax + 2) % 3]
            q = np.clip(P, -(s - r), s - r); d = P - q; l = np.linalg.norm(d, axis=2, keepdims=True); N = d / np.maximum(l, 1e-9); P = q + N * r
            if rot is not None: P = P @ rot.T; N = N @ rot.T
            m = A.shape[0]; i, j = np.meshgrid(np.arange(m - 1), np.arange(m - 1), indexing="ij"); i, j = i.ravel(), j.ravel(); I = lambda x, y: x * m + y
            add(name, P.reshape(-1, 3) + c, N.reshape(-1, 3), np.r_[np.c_[I(i, j), I(i + 1, j), I(i + 1, j + 1)], np.c_[I(i, j), I(i + 1, j + 1), I(i, j + 1)]], mat, mirror)
def rotm(ax, a): c, s = math.cos(a), math.sin(a); return np.array({"x": [[1, 0, 0], [0, c, -s], [0, s, c]], "y": [[c, 0, s], [0, 1, 0], [-s, 0, c]], "z": [[c, -s, 0], [s, c, 0], [0, 0, 1]]}[ax])
