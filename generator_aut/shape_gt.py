"""E46 convertible as an implicit solid; the same conventions as shape.py. mode "body" = car without the top, "top" = windscreen frame and soft top."""
import numpy as np
from scipy.interpolate import PchipInterpolator as PC, CubicSpline as CS, RegularGridInterpolator as RG
from scipy.spatial import cKDTree
WB = 2.720; ZW = .343; RA = .385; ZC = .62; MODE = ["body"]
def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def smax(a, b, k): h = np.maximum(k - np.abs(a - b), 0) / k; return np.maximum(a, b) + h * h * k * .25
def smin(a, b, k): return -smax(-a, -b, k)
PL = np.array([(-.925, 0), (-.920, .25), (-.893, .48), (-.838, .66), (-.715, .81), (-.50, .892), (-.2, .928), (0, .936), (.5, .915), (1.0, .905), (1.7, .905), (2.2, .920), (2.6, .938), (2.95, .934), (3.3, .912), (3.58, .862), (3.735, .75), (3.800, .55), (3.830, .25), (3.835, 0)])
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
zt = PC([-1, -.45, 0, .6, 1.2, 2.0, 2.4, 2.8, 3.3, 4], [.760, .785, .815, .835, .845, .860, .875, .885, .885, .88])
belt = PC([-1, .5, .8, 1.4, 2.0, 2.6, 3.2, 4], [.92, .945, .955, .968, .985, 1.0, 1.01, 1.02])
top_ = PC([-1.0, -.92, -.89, -.86, -.80, -.65, -.40, 0, .35, .60, .85, 1.4, 2.0, 2.6, 3.2, 3.5, 3.70, 3.78, 3.84], [.60, .730, .775, .800, .822, .850, .882, .918, .948, .962, .968, .978, .992, 1.005, 1.022, 1.030, 1.028, 1.010, .90])
roof = PC([.20, .40, .55, .80, 1.05, 1.25, 1.40, 1.60, 1.85, 2.15, 2.45, 2.75, 3.0, 3.2, 3.45], [.76, .875, .955, 1.092, 1.215, 1.297, 1.336, 1.364, 1.380, 1.366, 1.312, 1.215, 1.115, 1.020, .88])
Ps = PC([.10, .19, .225, .27, .32, .40, .52, .64, .76, .86], [.10, .050, .030, .020, .012, .008, .012, .012, .006, .004])
Pf = PC([.10, .17, .20, .23, .29, .40, .47, .54, .59, .62, .72, .755, .80, .86], [.12, .045, .020, .016, .018, .008, .001, .000, .006, .022, .026, .014, .040, .12])
Pr = PC([.10, .24, .28, .33, .45, .56, .62, .645, .67, .75, .90, .97, 1.0, 1.04], [.12, .055, .035, .022, .006, .000, .003, .012, .024, .030, .046, .052, .058, .08])
def F(p):
    x, y, z = p[:, 0], np.abs(p[:, 1]), p[:, 2]; q = np.c_[x, y]
    if MODE[0] == "top":
        b = belt(np.clip(x, -1, 4)); h = z - b; yb = .800 - .03 * ss(1.1, .5, x) - .15 * ss(2.2, 3.2, x)
        yg = yb - .34 * np.maximum(h, 0) - .46 * np.maximum(h, 0) ** 2 + .3 * np.minimum(h, 0); f3 = (y - yg) * .93
        xs = x - .165 * (y / .66) ** 2 * ss(1.7, .9, x) + .05 * (y / .6) ** 2 * ss(1.9, 2.5, x)
        f4 = (z - (roof(np.clip(xs, .2, 3.45)) - .030 * (y / .6) ** 2 * ss(.6, 1.4, x) - .012 * (y / .6) ** 2)) * .92
        return np.maximum(smax(f3, f4, .060), np.maximum(b - .22 - z, np.maximum(.22 - x, x - 3.42)))
    d = G_d(q); nx = G_nx(q); wf = ss(.30, .85, -nx); wr = ss(.30, .85, nx); ws = 1 - wf - wr
    up = z - zt(np.clip(x, -1, 4)); si = Ps(np.clip(z, .10, .86)); si = np.where(z > .62, si + .004 * ss(.09, .03, -up) - (si + .004) * ss(.016, 0, -up), si)
    si = np.where(up > 0, .26 * up * ss(-.03, .03, up) + 2.0 * up * up, si)
    for cx in (0, WB): r = np.hypot(x - cx, z - ZW); si = si - .020 * ss(.50, .40, r) * ss(.10, .28, z)
    si = si + .024 * ss(1.86, 2.16, x) * ss(2.34, 2.20, x) * ss(.42, .52, z) * ss(.86, .74, z)
    ins = ws * si + wf * Pf(np.clip(z, .10, .86)) + wr * Pr(np.clip(z, .10, 1.04)); f1 = ins - d
    ry = .36 + .20 * np.clip((x + .85) / 1.35, 0, 1); k = ss(.60, .40, x) * ss(-.90, -.70, x)
    zz = top_(np.clip(x - .10 * (y / .75) ** 2 * ss(.1, -.65, x), -1, 3.84)) - .035 * (y / .85) ** 2 - .030 * (y / .85) ** 6 + k * .014 * ss(.030, -.030, y - ry)
    return smax(f1, z - zz, .030 + .050 * ss(3.75, 3.45, x) * ss(-.7, -.4, x))
def grad(p, e=.0025):
    g = np.zeros_like(p)
    for i in range(3): a = p.copy(); b = p.copy(); a[:, i] += e; b[:, i] -= e; g[:, i] = F(a) - F(b)
    return g / np.maximum(np.linalg.norm(g, axis=1), 1e-9)[:, None]
from shape import ray as _ray_src
import inspect, textwrap
exec(inspect.getsource(_ray_src))
