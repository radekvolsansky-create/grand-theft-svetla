"""Body of the realistic Superb as one implicit solid F(x,y,z) < 0. Metres; x backwards from the front axle, y to the left side, z up. Built from
published dimensions and the owner's photos (reference only)."""
import numpy as np
from scipy.interpolate import PchipInterpolator as PC, CubicSpline as CS, RegularGridInterpolator as RG
from scipy.spatial import cKDTree
WB = 2.841; ZW = .335; RA = .374
def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def smax(a, b, k): h = np.maximum(k - np.abs(a - b), 0) / k; return np.maximum(a, b) + h * h * k * .25
def smin(a, b, k): return -smax(-a, -b, k)
PL = np.array([(-.915, 0), (-.908, .22), (-.880, .42), (-.815, .60), (-.70, .735), (-.52, .828), (-.28, .880), (0, .905), (.45, .922), (1.0, .930), (1.6, .932), (2.2, .932), (2.7, .929), (3.05, .915), (3.35, .885), (3.60, .835), (3.77, .755), (3.875, .62), (3.925, .42), (3.944, .20), (3.946, 0)])
_c = np.r_[0, np.cumsum(np.hypot(*np.diff(PL, axis=0).T))]
_sx, _sy = CS(_c, PL[:, 0], bc_type="natural"), CS(_c, PL[:, 1], bc_type="natural")
_u = np.linspace(0, _c[-1], 6001); _P = np.c_[_sx(_u), np.maximum(_sy(_u), 0)]
S = np.r_[0, np.cumsum(np.hypot(*np.diff(_P, axis=0).T))]; LS = S[-1]
_T = np.gradient(_P, axis=0); _T /= np.linalg.norm(_T, axis=1)[:, None]; _N = np.c_[-_T[:, 1], _T[:, 0]]           # outward
_N *= np.where((_N * (_P - [1.5, 0])).sum(1) < 0, -1, 1)[:, None]; _N[0] = (-1, 0); _N[-1] = (1, 0)
def O(s): return np.c_[np.interp(s, S, _P[:, 0]), np.interp(s, S, _P[:, 1])]
def ON(s): n = np.c_[np.interp(s, S, _N[:, 0]), np.interp(s, S, _N[:, 1])]; return n / np.linalg.norm(n, axis=1)[:, None]
_gx, _gy = np.arange(-1.3, 4.35, .01), np.arange(0, 1.3, .01); _GX, _GY = np.meshgrid(_gx, _gy, indexing="ij")
_full = np.r_[_P, _P * [1, -1]]; _d, _i = cKDTree(_full).query(np.c_[_GX.ravel(), _GY.ravel()]); _i = _i % len(_P)
_dd = (((np.c_[_GX.ravel(), _GY.ravel()] - _P[_i]) * _N[_i]).sum(1)); _sd = np.where(_dd > 0, -_d, _d).reshape(_GX.shape)
_o = dict(bounds_error=False, fill_value=None); G_d = RG((_gx, _gy), _sd, **_o); G_nx = RG((_gx, _gy), _N[_i][:, 0].reshape(_GX.shape), **_o); G_s = RG((_gx, _gy), S[_i].reshape(_GX.shape), **_o)
def s_of(x, y): return G_s(np.c_[np.ravel(x), np.abs(np.ravel(y))])
# ---- feature lines
zt = PC([-1, -.55, -.33, .3, 1.5, 2.6, 3.3, 3.6, 4], [.725, .735, .752, .800, .838, .868, .885, .885, .880])          # the sharp line along the side
belt = PC([-1, .5, .75, 1.6, 2.6, 3.1, 4], [.93, .945, .955, .982, 1.012, 1.028, 1.04])
hood = PC([-1.0, -.93, -.88, -.80, -.62, -.35, 0, .35, .65, .9, 1.2], [.60, .66, .712, .762, .815, .862, .908, .950, .982, .998, 1.0])
deck = PC([2.6, 3.0, 3.30, 3.55, 3.78, 3.88, 3.93, 3.99], [1.03, 1.055, 1.078, 1.088, 1.094, 1.098, 1.075, .98])
roof = PC([.28, .50, .64, .86, 1.10, 1.32, 1.50, 1.72, 2.0, 2.3, 2.6, 2.85, 3.05, 3.25, 3.45, 3.62, 3.9], [.78, .915, .995, 1.118, 1.244, 1.348, 1.410, 1.447, 1.462, 1.453, 1.418, 1.360, 1.297, 1.218, 1.130, 1.050, .92])
Ps = PC([.10, .17, .215, .26, .315, .345, .40, .52, .64, .74], [.12, .070, .034, .026, .030, .022, .022, .016, .011, .013])                       # inset of the side, z below the line
Pf = PC([.10, .17, .205, .25, .40, .455, .475, .50, .56, .60, .70, .76, .80], [.16, .060, .024, .020, .012, .006, .000, .007, .014, .022, .046, .075, .11])
Pr = PC([.10, .20, .27, .32, .45, .60, .650, .672, .70, .80, .90, 1.0, 1.05, 1.10], [.25, .12, .055, .018, .003, .000, .006, .030, .046, .055, .064, .068, .066, .070])
def F(p, parts=False):
    x, y, z = p[:, 0], np.abs(p[:, 1]), p[:, 2]; q = np.c_[x, y]
    d = G_d(q); nx = G_nx(q); wf = ss(.30, .85, -nx); wr = ss(.30, .85, nx); ws = 1 - wf - wr
    t = zt(np.clip(x, -1, 4)); up = z - t
    si = Ps(np.clip(z, .10, .74)); si = np.where(z > .60, si + .008 * ss(.12, .03, -up) - (si + .008) * ss(.022, 0, -up), si)                        # hollow under the line, the line itself stands out
    si = np.where(up > 0, .36 * up * ss(-.02, .02, up) + .15 * up * up, si)
    r0 = np.hypot(x, z - ZW); r1 = np.hypot(x - WB, z - ZW)
    for r in (r0, r1): si = si - .014 * ss(.475, .392, r) * ss(.10, .30, z)                                               # the lips of the wheel arches
    ins = ws * si + wf * Pf(np.clip(z, .10, .80)) + wr * Pr(np.clip(z, .10, 1.10))
    f1 = ins - d
    fr = ss(1.0, .6, x); hz = hood(np.clip(x + .10 * (y / .8) ** 2 * ss(.2, -.8, x) * -1, -1, 1.2))
    ry = .40 + .20 * np.clip((x + .80) / 1.45, 0, 1); zh = hz - .055 * (y / .85) ** 2 - .035 * (y / .85) ** 6 + .013 * ss(.022, -.022, y - ry) + .009 * ss(.016, -.016, y - (.155 + .17 * np.clip((x + .80) / 1.45, 0, 1))) + .005 * np.maximum(0, 1 - y / .16)
    zd = deck(np.clip(x, 2.6, 3.99)) - .030 * (y / .8) ** 2 - .05 * (y / .85) ** 6
    f2 = z - (zh + (zd - zh) * ss(1.2, 2.6, x))
    body = smax(f1, f2, .07 * ss(4.05, 3.7, x) + .012)
    b = belt(np.clip(x, -1, 4)); yb = .874 - .055 * ss(2.4, 3.4, x) - .035 * ss(1.1, .5, x) - .10 * ss(3.1, 3.75, x)
    h = z - b; yg = yb - .36 * np.maximum(h, 0) - .42 * np.maximum(h, 0) ** 2 + .3 * np.minimum(h, 0)
    f3 = (y - yg) * .93
    xs = x - .17 * (y / .72) ** 2 * ss(1.9, 1.0, x) + .13 * (y / .62) ** 2 * ss(2.3, 3.0, x)
    f4 = (z - (roof(np.clip(xs, .28, 3.9)) - .030 * (y / .6) ** 2 * ss(.8, 1.7, x) * ss(3.6, 2.6, x) - .018 * (y / .6) ** 2)) * .92
    gh = np.maximum(smax(f3, f4, .075), np.maximum(b - .16 - z, np.maximum(.33 - x, x - 3.74)))
    k = .018 + .10 * ss(2.95, 3.35, x) + .02 * ss(.9, .6, x)
    f = smin(body, gh, k)
    return (f, f1, f2, f3, f4) if parts else f
def grad(p, e=.0025):
    g = np.zeros_like(p)
    for i in range(3): a = p.copy(); b = p.copy(); a[:, i] += e; b[:, i] -= e; g[:, i] = F(a) - F(b)
    return g / np.maximum(np.linalg.norm(g, axis=1), 1e-9)[:, None]
def ray(o, d, t0, t1, n=70):
    """first crossing from outside (t0) towards inside (t1)"""
    o = np.atleast_2d(o).astype(float); d = np.atleast_2d(d).astype(float); d = np.broadcast_to(d, o.shape); T = np.linspace(t0, t1, n); a = np.full(len(o), t0); b = np.full(len(o), t1); hit = np.zeros(len(o), bool); prev = np.full(len(o), t0)
    for t in T:
        m = ~hit; i = np.where(m)[0]
        if not len(i): break
        f = F(o[i] + d[i] * t); h = f <= 0; j = i[h]; a[j] = prev[j]; b[j] = t; hit[j] = True; prev[i[~h]] = t
    for _ in range(26):
        c = (a + b) / 2; f = F(o + d * c[:, None]) <= 0; b = np.where(f, c, b); a = np.where(f, a, c)
    return o + d * ((a + b) / 2)[:, None], hit
