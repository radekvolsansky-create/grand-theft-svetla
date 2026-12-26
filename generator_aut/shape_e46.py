"""E46 convertible as an implicit solid; the same conventions as shape.py. mode "body" = car without the top, "top" = windscreen frame and soft top."""
import numpy as np
from scipy.interpolate import PchipInterpolator as PC, CubicSpline as CS, RegularGridInterpolator as RG
from scipy.spatial import cKDTree
WB = 2.725; ZW = .318; RA = .352; ZC = .62; MODE = ["body"]
def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def smax(a, b, k): h = np.maximum(k - np.abs(a - b), 0) / k; return np.maximum(a, b) + h * h * k * .25
def smin(a, b, k): return -smax(-a, -b, k)
PL = np.array([(-.762, 0), (-.757, .20), (-.738, .40), (-.692, .56), (-.605, .685), (-.45, .778), (-.24, .826), (0, .848), (.45, .866), (1.1, .876), (1.9, .878), (2.6, .873), (3.0, .855), (3.30, .818), (3.52, .748), (3.64, .635), (3.698, .46), (3.722, .22), (3.726, 0)])
_c = np.r_[0, np.cumsum(np.hypot(*np.diff(PL, axis=0).T))]
_sx, _sy = CS(_c, PL[:, 0], bc_type="natural"), CS(_c, PL[:, 1], bc_type="natural")
_u = np.linspace(0, _c[-1], 6001); _P = np.c_[_sx(_u), np.maximum(_sy(_u), 0)]
S = np.r_[0, np.cumsum(np.hypot(*np.diff(_P, axis=0).T))]; LS = S[-1]
_T = np.gradient(_P, axis=0); _T /= np.linalg.norm(_T, axis=1)[:, None]; _N = np.c_[-_T[:, 1], _T[:, 0]]
_N *= np.where((_N * (_P - [1.5, 0])).sum(1) < 0, -1, 1)[:, None]; _N[0] = (-1, 0); _N[-1] = (1, 0)
def O(s): return np.c_[np.interp(s, S, _P[:, 0]), np.interp(s, S, _P[:, 1])]
def ON(s): n = np.c_[np.interp(s, S, _N[:, 0]), np.interp(s, S, _N[:, 1])]; return n / np.linalg.norm(n, axis=1)[:, None]
_gx, _gy = np.arange(-1.3, 4.35, .01), np.arange(0, 1.3, .01); _GX, _GY = np.meshgrid(_gx, _gy, indexing="ij")
_full = np.r_[_P, _P * [1, -1]]; _d, _i = cKDTree(_full).query(np.c_[_GX.ravel(), _GY.ravel()]); _i = _i % len(_P)
_dd = (((np.c_[_GX.ravel(), _GY.ravel()] - _P[_i]) * _N[_i]).sum(1)); _sd = np.where(_dd > 0, -_d, _d).reshape(_GX.shape)
_o = dict(bounds_error=False, fill_value=None); G_d = RG((_gx, _gy), _sd, **_o); G_nx = RG((_gx, _gy), _N[_i][:, 0].reshape(_GX.shape), **_o); G_s = RG((_gx, _gy), S[_i].reshape(_GX.shape), **_o)
def s_of(x, y): return G_s(np.c_[np.ravel(x), np.abs(np.ravel(y))])
zt = PC([-1, -.45, -.30, 0, .6, 1.2, 2.0, 2.8, 3.3, 3.8], [.655, .672, .690, .732, .778, .798, .816, .830, .832, .828])
belt = PC([-1, .5, .7, 1.2, 1.95, 2.5, 3, 4], [.88, .892, .898, .908, .922, .936, .95, .96])
top_ = PC([-.80, -.745, -.70, -.655, -.60, -.50, -.30, 0, .30, .55, .75, 1.2, 1.95, 2.5, 2.9, 3.3, 3.50, 3.60, 3.65, 3.72], [.50, .590, .655, .700, .728, .757, .797, .845, .885, .910, .915, .922, .934, .955, .972, .984, .989, .990, .972, .88])
roof = PC([.20, .36, .46, .60, .80, 1.00, 1.18, 1.28, 1.40, 1.55, 1.78, 2.0, 2.14, 2.24, 2.34, 2.50, 2.68, 2.785, 3.05], [.74, .840, .905, .985, 1.092, 1.196, 1.284, 1.320, 1.345, 1.361, 1.370, 1.362, 1.345, 1.316, 1.268, 1.162, 1.030, .950, .76])
Ps = PC([.10, .17, .210, .250, .285, .35, .46, .56, .66, .76], [.10, .055, .028, .022, .025, .020, .008, .001, .000, .004])
Pf = PC([.10, .165, .195, .225, .26, .34, .43, .454, .464, .496, .512, .530, .555, .62, .68, .74], [.12, .045, .012, .010, .013, .011, .0085, .0080, .0010, .000, .010, .034, .048, .062, .096, .15])
Pr = PC([.10, .20, .235, .275, .29, .40, .468, .476, .52, .552, .570, .590, .605, .63, .72, .84, .93, .955, .99], [.16, .050, .022, .018, .012, .0085, .0075, .0008, .000, .002, .010, .030, .042, .050, .058, .070, .080, .078, .092])
def F(p):
    x, y, z = p[:, 0], np.abs(p[:, 1]), p[:, 2]; q = np.c_[x, y]
    if MODE[0] == "top":
        b = belt(np.clip(x, -1, 4)); h = z - b; yb = .778 - .03 * ss(1.1, .5, x) - .13 * ss(2.15, 2.80, x)
        yg = yb - .34 * np.maximum(h, 0) - .46 * np.maximum(h, 0) ** 2 + .3 * np.minimum(h, 0); f3 = (y - yg) * .93
        xs = x - .165 * (y / .66) ** 2 * ss(1.7, .9, x) + .10 * (y / .6) ** 2 * ss(1.9, 2.5, x)
        f4 = (z - (roof(np.clip(xs, .2, 3.05)) - .030 * (y / .6) ** 2 * ss(.6, 1.4, x) - .012 * (y / .6) ** 2)) * .92
        return np.maximum(smax(f3, f4, .060), np.maximum(b - .22 - z, np.maximum(.22 - x, x - 3.02)))
    d = G_d(q); nx = G_nx(q); wf = ss(.30, .85, -nx); wr = ss(.30, .85, nx); ws = 1 - wf - wr
    up = z - zt(np.clip(x, -1, 4)); si = Ps(np.clip(z, .10, .76)); si = np.where(z > .56, si + .004 * ss(.09, .03, -up) - (si + .004) * ss(.016, 0, -up), si)
    si = np.where(up > 0, .26 * up * ss(-.03, .03, up) + 2.0 * up * up, si)
    for cx in (0, WB): r = np.hypot(x - cx, z - ZW); si = si - .015 * ss(.445, .366, r) * ss(.10, .28, z)
    ins = ws * si + wf * Pf(np.clip(z, .10, .74)) + wr * Pr(np.clip(z, .10, .99)); f1 = ins - d
    ry = .285 + .27 * np.clip((x + .62) / 1.15, 0, 1); k = ss(.75, .5, x)
    zz = top_(np.clip(x + .09 * (y / .75) ** 2 * ss(.1, -.65, x) * -1, -.8, 3.72)) - .040 * (y / .8) ** 2 - .030 * (y / .8) ** 6 + k * .013 * ss(.020, -.020, y - ry) - .012 * ss(2.8, 3.0, x) * ss(.45, .8, y)
    return smax(f1, z - zz, .016 + .056 * ss(3.72, 3.40, x))
def grad(p, e=.0025):
    g = np.zeros_like(p)
    for i in range(3): a = p.copy(); b = p.copy(); a[:, i] += e; b[:, i] -= e; g[:, i] = F(a) - F(b)
    return g / np.maximum(np.linalg.norm(g, axis=1), 1e-9)[:, None]
from shape import ray as _ray_src
import inspect, textwrap
exec(inspect.getsource(_ray_src))
