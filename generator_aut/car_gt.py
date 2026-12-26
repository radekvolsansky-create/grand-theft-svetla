import os; os.environ["CAR"] = "shape_gt"
from build import *
_P_ = SH._P; MODE = SH.MODE
top = lambda P: lift("T", np.asarray(P, float)); ring = lambda P: lift("R", np.asarray(P, float)); N0 = grad
def sx(x): i = np.argmin(np.abs(_P_[:, 0] - x) + (np.abs(_P_[:, 1]) < .3) * 9); return S[i]
def sf(y): h = len(_P_) // 4; return float(np.interp(y, _P_[:h, 1], S[:h]))
def sr(y): h = len(_P_) * 3 // 4; q = _P_[h:][::-1]; return float(np.interp(y, q[:, 1], S[h:][::-1]))
def H(pts): return np.array([(sf(y) if t == "f" else sr(y) if t == "r" else sx(y), z) for t, y, z in pts])
arch = lambda cx, r=RA, a0=-.52, a1=math.pi + .52: np.c_[cx - r * np.cos(np.linspace(a0, a1, 90)), ZW + r * np.sin(np.linspace(a0, a1, 90))]
def P2(c): return flat("P", side(c))
def PP(c, d=.02): p = Polygon(P2(dens(c, d, True))); return p if p.is_valid else p.buffer(0)
def tube(name, a, r, mat, mirror=True, m=8, st=1):
    a = np.asarray(a, float); a = np.r_[a[:-1][::st], a[-1:]] if st > 1 else a; t = np.gradient(a, axis=0); t /= np.linalg.norm(t, axis=1)[:, None]; u = np.cross(t, [0, 0.02, 1.]); u /= np.linalg.norm(u, axis=1)[:, None]; w = np.cross(t, u); an = np.linspace(0, 2 * math.pi, m, endpoint=False); surf(name, a[:, None] + r * (np.cos(an)[None, :, None] * u[:, None] + np.sin(an)[None, :, None] * w[:, None]), mat, mirror, wrap=(False, True), flip=True)
def disc(name, c, n, r, mat, mirror=True, dome=0., m=36, rings=6):
    c = np.asarray(c, float); n = np.asarray(n, float); n /= np.linalg.norm(n); u = np.cross(n, [0, 0, 1.]); u /= np.linalg.norm(u); w = np.cross(n, u); q = np.linspace(0, 1, rings); an = np.linspace(0, 2 * math.pi, m, endpoint=False)
    surf(name, np.array([[c + r * k * (math.cos(b) * u + math.sin(b) * w) + n * dome * math.sqrt(max(0, 1 - k * k)) for b in an] for k in np.maximum(q, 1e-4)]), mat, mirror, flip=True, wrap=(False, True))
def cup(name, c, n, prof, mat, mirror=True, m=40):
    """ring round a lamp: prof = [(forward, radius)]"""
    c = np.asarray(c, float); n = np.asarray(n, float); n /= np.linalg.norm(n); u = np.cross(n, [0, 0, 1.]); u /= np.linalg.norm(u); w = np.cross(n, u); an = np.linspace(0, 2 * math.pi, m, endpoint=False); surf(name, np.array([[c + n * d + r * (math.cos(b) * u + math.sin(b) * w) for b in an] for d, r in prof]), mat, mirror, wrap=(False, True))
def recess(name, k, pg, dep, mat, area=8e-4, mirror=True): panel(name, k, pg, mat, gap=0, fold=0, off=-dep, area=area, mirror=mirror)

LOW = .200; zz = lambda x: float(zt(x)); half = box(0, -1, 9, 3)
AF, AR = arch(0), arch(WB)
D1 = np.array([(.690, .275), (.690, .45), (.700, .70), (.716, .86), (.735, .955)]); D2 = np.array([(1.900, .275), (1.965, .32), (2.010, .45), (2.040, .70), (2.062, .88), (2.070, .985)])
UP = np.array([(.735, .770), (1.40, .790), (2.05, .792), (2.60, .765), (3.10, .735), (3.45, .720)]); U3 = top(smooth(UP)); upP = flat("P", U3); upx = lambda x: np.interp(x, upP[:, 0], upP[:, 1])
def upto(x0, x1): xs_ = np.linspace(x0, x1, 60); return np.c_[xs_, upx(xs_)]
tl = [P2(np.c_[np.linspace(-.5, 3.5, 260), zt(np.linspace(-.5, 3.5, 260)) + d]) for d in (-.014, 0, .014)]; tz = tl + [P2(np.c_[np.linspace(.8, 3.29, 180), belt(np.linspace(.8, 3.29, 180)) - d]) for d in (.028, .040, .052, .066, .085)]
big = lambda g: max(getattr(g, "geoms", [g]), key=lambda q: q.area)
def deco(name, k, pg, mat="stripe", **kw): panel(name, k, pg, mat, gap=0, fold=0, off=.0050 if TOON else .0014, **kw)
# ================================================================ sides
door = Polygon(np.r_[P2(smooth(D1)), upto(P2(D1[-1:])[0, 0] + .004, P2(D2[-1:])[0, 0] - .004), P2(smooth(D2))[::-1]]).buffer(0); panel("door", "P", door, "paint", lines=tz, fold=.03)
sill = PP(np.array([(.30, LOW), (2.42, LOW), (2.42, .275), (.30, .275)])).difference(PP(AF)).difference(PP(AR)); panel("sill", "P", sill, "black", gap=.001, fold=.03)
XS = -.46; HZ = .800
wing_in = np.array([(-.74, .660), (-.60, .705), (-.35, .745), (0, .772), (.40, .782), (.735, .770)]); wI = top(smooth(wing_in))
lampP = H([("f", .590, .772), ("f", .640, .776), ("s", -.72, .775), ("s", -.60, .765), ("s", -.535, .735), ("s", -.540, .690), ("s", -.60, .640), ("s", -.74, .622), ("f", .655, .620), ("f", .615, .655)]); lamp = smooth(lampP, .009, True, (0, 4, 6)); Glamp = Polygon(lamp).buffer(0)
sA = side(np.array([(-math.sqrt(RA ** 2 - (.56 - ZW) ** 2), .56)])); seam = np.r_[sA, side(smooth(np.array([(-.330, .585), (-.42, .615), (-.52, .640), (-.60, .66)])))]
wing = big(Polygon(np.r_[flat("P", wI), P2(smooth(D1))[::-1], P2(np.array([(.69, .275), (.42, .275)])), P2(AF[(AF[:, 1] > .275) & ((AF[:, 0] > 0) | (AF[:, 1] > .56))][::-1]), flat("P", seam)[1:]]).buffer(0)).difference(Polygon(flat("P", ring(lamp)))); wing = big(wing); panel("wing", "P", wing, "paint", lines=tl)
XQ = 3.30
qu = big(Polygon(np.r_[P2(smooth(D2)), upto(P2(D2[-1:])[0, 0] + .003, XQ), P2(np.c_[np.full(20, XQ), np.linspace(.95, .60, 20)])[1:], P2(np.array([(3.20, .575), (3.075, .555)])), P2(AR[(AR[:, 1] > .275) & ((AR[:, 0] < WB) | (AR[:, 1] > .56))][::-1]), P2(np.array([(2.30, .275), (1.900, .275)]))]).buffer(0)).difference(PP(AR)); qu = big(qu); panel("quarter", "P", qu, "paint", lines=tz, gap=.0012)
for g in (door, big(wing), qu):                                            # white stripes along the sill
    for a, b in ((.318, .372), (.384, .400)): deco("side_stripe", "P", PP(np.array([(.42, a), (2.34, a), (2.34, b), (.42, b)])).intersection(g.buffer(-.004)).difference(PP(arch(0, .40))).difference(PP(arch(WB, .40))))
sm = PP(smooth(np.array([(3.30, .455), (3.50, .455), (3.50, .490), (3.30, .490)]), .008, True, (0, 1, 2, 3)))
# ================================================================ nose
ny = np.linspace(0, .660, 70); nx_ = lambda y: np.interp(y, [0, .25, .45, .58, .66], [-.878, -.872, -.842, -.795, -.740]); nose = top(np.c_[nx_(ny), ny]); nR = flat("R", nose)
archF = flat("R", side(AF[(AF[:, 0] < -.2) & (AF[:, 1] > LOW) & (AF[:, 1] < .56)])); archF = archF[np.argsort(archF[:, 1])]; seR = flat("R", seam)
Ggr = Polygon(smooth(H([("f", 0, .600), ("f", .40, .602), ("f", .455, .612), ("f", .565, .735), ("f", .560, .760), ("f", .50, .772), ("f", 0, .776)]), .010, False, (2,))).buffer(0)
Glow = Polygon(smooth(H([("f", 0, .275), ("f", .42, .278), ("f", .500, .300), ("f", .535, .375), ("f", .50, .395), ("f", 0, .398)]), .010, False, (4,))).buffer(0)
fogc = (sf(.690), .345); Gfog = Point(fogc).buffer(.056); amb = Polygon(smooth(H([("f", .545, .500), ("f", .70, .503), ("s", -.70, .512), ("s", -.69, .555), ("f", .70, .553), ("f", .56, .550)]), .008, True, (0, 5, 3))).buffer(0)
front = big(Polygon(np.r_[[(0, .205)], [(s, .205) for s in np.linspace(.05, archF[0, 0] - .03, 50)], archF, seR[1:], nR[::-1]]).buffer(0)).difference(Glamp).difference(Ggr).difference(Glow).difference(Gfog).difference(amb); front = big(front)
panel("bumper_f", "R", front, "paint", gap=.0012, fold=.03, lines=[np.c_[np.linspace(0, .98, 80), np.full(80, z)] for z in (.47, .54, .575, .59, .605)])
ST = lambda a, b, z0, z1: Polygon([(sf(a), z0), (sf(b), z0), (sf(b), z1), (sf(a), z1)]); S0, S1 = .020, .285
for z0, z1 in ((.205, .272), (.401, .597)): deco("stripe_f", "R", ST(S0, S1, z0 + .004, z1), lines=[np.c_[np.linspace(0, .98, 80), np.full(80, z)] for z in (.47, .54, .575)])
spl = ring(np.c_[np.linspace(0, archF[0, 0] - .02, 40), np.full(40, .205)]); n_ = N0(spl) * [1, 1, 0]; surf("splitter", np.array([spl + n_ * a + [0, 0, b] for a, b in ((-.02, .006), (.010, .004), (.040, -.004), (.046, -.012), (.036, -.022), (-.02, -.020))]), "black", flip=True)
def mesh_(name, g, dep):
    recess(name + "_in", "R", g.buffer(.010).intersection(half), dep + .05, "black"); x0, y0, x1, y1 = g.bounds
    for sg in (1, -1):
        for c in np.arange(x0 - .3, x1 + .3, .046 if not TOON else .10):
            t = np.linspace(y0, y1, 9); l = LineString(np.c_[c + sg * (t - y0) * 1.75, t]).intersection(g.buffer(.004))
            if l.is_empty or l.geom_type != "LineString" or l.length < .02: continue
            a = ring(np.array([l.interpolate(u, True).coords[0] for u in np.linspace(0, 1, 5)])); tube(name + "_net", a - N0(a) * dep, .0036 if not TOON else .006, "dark", m=4)
mesh_("grille", Ggr, .035); mesh_("low", Glow, .030)
panel("lens_f", "R", Glamp, "lens", gap=.002, fold=.075, area=5e-4, fmat="black"); recess("lamp_back", "R", Glamp.buffer(.004), .072, "dark", 6e-4)
p = ring(np.array([(sf(.715), .700)]))[0]; n = np.array([-1, .30, .04]); c = p + [.045, .004, 0]; r = .076
cup("eye_bowl", c, n, [(-.034, r * .08), (-.030, r * .35), (-.014, r * .65), (.004, r * .86), (.022, r * .95)], "chrome"); disc("eye", c + [-.012, -.003, 0], n, r * .36, "projector", dome=.014); cup("eye_halo", c, n, [(.020, r * .94), (.026, r * .98), (.022, r * 1.04), (-.02, r * 1.05)], "halo")
panel("amber_f", "R", amb, "amber", gap=.0015, fold=.012, off=-.002, area=6e-4)
p = ring(np.array([fogc]))[0]; n = np.array([-1, .42, 0]); recess("fog_in", "R", Gfog.buffer(.004), .045, "black"); disc("fog", p + [.022, 0, 0], n, .042, "projector", dome=.012); cup("fog_ring", p + [.022, 0, 0], n, [(-.03, .049), (.006, .049), (.010, .046), (.006, .042), (-.01, .041)], "chrome")
# ================================================================ bonnet
cowl = np.array([(.735, .770), (.700, .68), (.620, .48), (.555, .25), (.535, 0)]); cxs = np.linspace(-.80, .52, 60); cre = np.c_[cxs, .36 + .20 * np.clip((cxs + .85) / 1.35, 0, 1)]
bonnet = Polygon(np.r_[np.c_[nx_(ny), ny], smooth(wing_in)[1:], smooth(cowl)[1:]]).buffer(0); ve = Polygon([(.02, .150), (.02, .400), (-.115, .385), (-.115, .165)]); panel("bonnet", "T", bonnet.difference(ve), "paint", gap=.0024, lines=[cre + [0, d] for d in (-.026, 0, .026)])
deco("stripe_b", "T", box(-2, S0, 2, S1).intersection(bonnet.buffer(-.005)).difference(ve.buffer(.003)))
recess("vent_in", "T", ve.buffer(.003), .030, "black")
for i in range(6): x = -.105 + i * .023; a = top(np.c_[np.full(6, x), np.linspace(.155, .395, 6)]); surf("louver", np.array([a + [0, 0, -.018], a + [.014, 0, -.001], a + [.018, 0, -.004]]), "dark", flip=True)
# ================================================================ tail
TZ = .650; TOPZ = .992; ltE = sr(.800)
arR = flat("R", side(AR[(AR[:, 0] > WB + .2) & (AR[:, 1] > LOW + .05) & (AR[:, 1] < .555)])); arR = arR[np.argsort(arR[:, 1])]; BST = np.r_[flat("R", side(np.array([(3.075, .555), (3.20, .575), (XQ, .600), (3.45, .625)]))), [(s, TZ) for s in np.linspace(sx(3.60), LS, 30)]]
bumpR = big(Polygon(np.r_[arR[::-1], [(s, .400) for s in np.linspace(arR[0, 0] + .10, LS, 60)], BST[::-1]]).buffer(0)); valR = Polygon(np.r_[[(arR[0, 0], .255)], [(LS, .255), (LS, .400), (arR[0, 0] + .06, .400)]]).buffer(0)
Gmk = Polygon(smooth(np.array([(sx(3.36), .475), (sx(3.52), .475), (sx(3.52), .508), (sx(3.36), .508)]), .008, True, (0, 1, 2, 3)))
wellP = Polygon(smooth(np.array([(sr(.215), .435), (LS - .02, .435), (LS, .435), (LS, .600), (LS - .02, .600), (sr(.215), .600)]), .01, True, (0, 1, 2, 3, 4, 5)))
panel("bumper_r", "R", bumpR.difference(Gmk).difference(wellP), "paint", gap=.0014, fold=.03, lines=[np.c_[np.linspace(sx(3.2), LS, 90), np.full(90, z)] for z in (.56, .60, .62, .635)]); panel("marker_r", "R", Gmk, "red", gap=.0015, fold=.012, off=-.002); panel("valance", "R", valR, "black", gap=.0008, fold=.03, off=-.006)
SR = lambda a, b, z0, z1: Polygon([(sr(b), z0), (sr(a), z0), (sr(a), z1), (sr(b), z1)])
deco("stripe_r", "R", SR(S0, S1, .404, .645).difference(wellP.buffer(.004)), lines=[np.c_[np.linspace(sx(3.2), LS, 90), np.full(90, z)] for z in (.56, .60, .62, .635)])
Gt = SR(.395, .800, .690, .905).buffer(-.02).buffer(.02)
qR = Polygon(np.r_[BST, [(LS, TOPZ)], [(s, TOPZ) for s in np.linspace(LS, sx(3.62), 40)], [(s, .955) for s in np.linspace(sx(3.55), sx(XQ), 20)]]).buffer(0).intersection(box(sx(XQ), 0, 99, 9)); lidcut = LineString([(sr(.365), .60), (sr(.365), 1.1)]).buffer(.0016)
tb = qR.difference(Gt).difference(lidcut); 
for g in getattr(tb, "geoms", [tb]): panel("tail_body", "R", g, "paint", gap=.0009, fold=.02, lines=[np.c_[np.linspace(sx(3.4), LS, 90), np.full(90, z)] for z in (.67, .915, .93, .945, .96, .975)])
deco("stripe_t", "R", SR(S0, S1, .656, .985), lines=[np.c_[np.linspace(sx(3.4), LS, 90), np.full(90, z)] for z in (.67, .915, .93, .945, .96, .975)])
x0, y0, x1, y1 = Gt.bounds; w3 = (x1 - x0) / 3; recess("tail_back", "R", Gt.buffer(.003), .020, "black")
for i in range(3):
    g = Gt.intersection(box(x0 + i * w3 + .005, -9, x0 + (i + 1) * w3 - .005, 9)); g = g.buffer(-.012).buffer(.012); wh_ = box(-9, 0, 99, .742) if i == 2 else None
    if wh_ is not None: panel("tail_w", "R", g.intersection(wh_), "indic", gap=.001, fold=.02, off=-.001, area=6e-4); g = g.difference(wh_)
    panel("tail_red", "R", g, "redlens", gap=.001, fold=.02, area=6e-4, fmat="reddark"); recess("tail_b2", "R", g, .012, "redled")
cc = ring(np.array([(LS, .815)]))[0]; cup("cap", cc + [.003, 0, 0], (1, 0, .12), [(0, .066), (.010, .066), (.014, .060), (.012, .052)], "chrome", mirror=False); disc("cap_in", cc + [.010, 0, 0], (1, 0, .12), .054, "gloss", mirror=False, dome=.006)
# deck, seen from above, and the ducktail
tq = qR.bounds; qL = ring(np.c_[np.linspace(sx(XQ), sx(3.55), 14), np.full(14, .955)]); qE = ring(np.c_[np.linspace(sx(3.62), LS, 50), np.full(50, TOPZ)])
deck = Polygon(np.r_[[(3.02, 0), (3.02, .60), (2.95, .70)], smooth(np.array([(3.0, .737), (3.10, .735), (3.30, .727)])), qL[:, :2], qE[:, :2], [(3.02, 0)]]).buffer(0); lc = LineString([(3.05, .665), (3.72, .665)]).buffer(.0016); dk = deck.difference(lc)
for g in getattr(dk, "geoms", [dk]): panel("deck", "T", g, "paint", gap=.0008, fold=.008)
deco("stripe_d", "T", box(3.0, S0, 3.60, S1).intersection(deck))
u = np.linspace(-1, 1, 41); B_ = lambda x, h: np.c_[x - .20 * np.abs(u) ** 3, u * .765, 0 * u + h - .030 * u ** 2]; base = [B_(3.52, 1.026), B_(3.62, 1.052), B_(3.74, 1.078), B_(3.835, 1.098), B_(3.850, 1.092), B_(3.838, 1.078), B_(3.80, 1.045), B_(3.775, .985)]
surf("spoiler", np.array(base), "paint", mirror=False, flip=True)
v_ = np.linspace(S0, S1, 10) / .765; Bs = lambda x, h: np.c_[x - .20 * v_ ** 3, v_ * .765, 0 * v_ + h + (.004 if TOON else .0016) - .030 * v_ ** 2]; surf("stripe_s", np.array([Bs(3.53, 1.030), Bs(3.62, 1.052), Bs(3.74, 1.078), Bs(3.835, 1.098), Bs(3.854, 1.092), Bs(3.841, 1.076)]), "stripe", flip=True)
px = ring(np.array([(LS, .515)]))[0][0]; panel("plate_well", "R", wellP, "black", gap=0, fold=0, off=-.022); rbox("plate", np.array([px - .006, 0, .517]), (.010, .400, .125), "plate", .003, mirror=False); pf = 0
for y in (.58,): c = np.array([3.78, y, .275]); cup("pipe", c, (1, 0, .0), [(-.35, .042), (.085, .045), (.090, .041), (.082, .038), (-.2, .037)], "chrome"); disc("pipe_in", c, (1, 0, 0), .038, "black")
ap = top(np.array([(.30, .83)]))[0]; ap[1] *= 1; tube("aerial", np.array([ap + [.05 * t, 0, -.01 + .42 * t] for t in np.linspace(0, 1, 4)]), .003, "black", mirror=False)
# ================================================================ under the gaps
u1 = door.union(big(wing)).union(qu).union(sill).buffer(.004).buffer(-.004); panel("under_side", "P", u1.intersection(box(-9, P2(np.array([(1.2, .24)]))[0, 1], 9, 9)).difference(PP(arch(0, .408))).difference(PP(arch(WB, .408))), "black", gap=0, fold=0, off=-.018, area=6e-3)
panel("under_nose", "R", front.buffer(.003).intersection(box(-1, .23, 9, 2)).difference(Glow).difference(Glamp).difference(Ggr).difference(Gfog), "black", gap=0, fold=0, off=-.030, area=4e-3); panel("under_tail", "R", bumpR.union(qR).buffer(.003).difference(Gt).difference(wellP), "black", gap=0, fold=0, off=-.034, area=4e-3); panel("under_bonnet", "T", bonnet.buffer(.005).difference(ve), "black", gap=0, fold=0, off=-.034 , area=6e-3); panel("under_lid", "T", deck, "black", gap=0, fold=0, off=-.014, area=5e-3)
for cx in (0, WB):
    an = np.linspace(-.55, math.pi + .55, 40); ye = side(np.c_[cx - (RA + .001) * np.cos(an), ZW + (RA + .001) * np.sin(an)])[:, 1]; surf("house", np.array([np.c_[cx - r * np.cos(an), ye - d if d < .2 else 0 * an + .46, ZW + r * np.sin(an)] for r, d in ((RA + .001, .012), (RA + .012, .03), (RA + .014, .1), (RA + .014, .3))]), "black", flip=True); disc("house_in", np.array([cx, .46, ZW]), (0, 1, 0), .41, "black")
rbox("floor", np.array([1.42, 0, .235]), (3.6, 1.10, .05), "black", .02, mirror=False)
x = 1.86; z = .800; u = np.linspace(-1, 1, 22); a = side(np.c_[x + u * .085, 0 * u + z]); N = grad(a); a = a + N * (.026 * (1 - np.abs(u) ** 5) + .001)[:, None]; an = np.linspace(0, 2 * math.pi, 12, endpoint=False); surf("handle", a[:, None] + (np.cos(an)[None, :, None] * np.array([0, 0, .0125]) + np.sin(an)[None, :, None] * N[:, None] * .008) * (1 - .55 * np.abs(u) ** 6)[:, None, None], "paint", wrap=(False, True))
M0 = np.array([.810, .925, .985]); th = np.linspace(0, math.pi, 24); ph = np.linspace(0, 2 * math.pi, 44, endpoint=False)
def mir(a, b):
    G = np.zeros((len(a), len(b), 3))
    for i, t in enumerate(a):
        for j, f in enumerate(b): c, s = math.cos(f), math.sin(f); r = math.sin(t) ** .40; q = np.array([-math.cos(t) * .085, np.sign(c) * abs(c) ** .55 * .104 * r, np.sign(s) * abs(s) ** .55 * .066 * r]); q[2] *= 1 + .06 * q[1] / .1; q[0] += .10 * q[1]; G[i, j] = q
    G[..., 0] = np.minimum(G[..., 0], .040 + .10 * G[..., 1]); return G + M0
surf("mirror", mir(th, ph), "gloss", wrap=(False, True)); g = mir(np.array([math.pi * .60]), ph)[0]; c = g.mean(0); surf("mirror_glass", np.array([c + (g - c) * k + [.0015, 0, 0] for k in (1e-3, .4, .86)]), "mirror", wrap=(False, True)); surf("mirror_rim", np.array([c + (g - c) * k + [.001, 0, 0] for k in (.86, .98)]), "black", wrap=(False, True)); tube("mirror_leg", np.array([(.875, .80, 1.0), (.885, .86, 1.01), (.89, .92, 1.03)]), .022, "gloss", m=14)
bk = dict(mirror=False)
rbox("dash", np.array([.80, 0, .815]), (.44, 1.34, .17), "interior", .06, rotm("y", -.06), **bk); rbox("dash2", np.array([.90, 0, .68]), (.30, 1.28, .22), "interior", .05, **bk); rbox("binnacle", np.array([.965, .34, .895]), (.20, .36, .06), "interior", .028, rotm("y", -.12), **bk); rbox("dials", np.array([1.035, .34, .845]), (.01, .30, .095), "screen", .004, rotm("y", -.25), **bk); rbox("radio", np.array([1.045, 0, .76]), (.02, .19, .17), "dark", .006, rotm("y", -.25), **bk); rbox("console", np.array([1.50, 0, .455]), (1.0, .21, .24), "interior", .04, **bk); rbox("lever", np.array([1.22, 0, .62]), (.03, .035, .13), "leather", .013, rotm("y", -.15), **bk)
for y in (.34, -.34):
    rbox("seat", np.array([1.50, y, .475]), (.54, .48, .15), "seat", .055, rotm("y", -.10), **bk); rbox("seat_c", np.array([1.49, y, .545]), (.44, .27, .05), "seat", .022, rotm("y", -.10), **bk); rbox("back", np.array([1.845, y, .765]), (.12, .47, .60), "seat", .055, rotm("y", .28), **bk); rbox("back_c", np.array([1.79, y, .765]), (.05, .27, .50), "seat", .022, rotm("y", .28), **bk); rbox("head", np.array([1.960, y, 1.105]), (.095, .27, .165), "seat", .042, rotm("y", .18), **bk); tube("post", np.array([(1.925, y + .05, 1.00), (1.945, y + .05, 1.07)]), .006, "chrome", **bk); tube("post", np.array([(1.925, y - .05, 1.00), (1.945, y - .05, 1.07)]), .006, "chrome", **bk)
rbox("rseat", np.array([2.20, 0, .50]), (.44, 1.08, .15), "seat", .055, rotm("y", -.08), **bk)
for y in (.29, -.29): rbox("rback", np.array([2.44, y, .72]), (.13, .52, .52), "seat", .055, rotm("y", .30), **bk); rbox("rhead", np.array([2.525, y, 1.02]), (.085, .26, .17), "seat", .038, rotm("y", .2), **bk)
rbox("cabin_floor", np.array([1.60, 0, .325]), (2.0, 1.36, .05), "interior", .02, **bk)
crd = Polygon(np.r_[P2(np.array([(.80, .33), (2.35, .33), (2.70, .70)])), upto(.80, 2.70)[::-1] - [0, .002]]).buffer(0); panel("doorcard", "P", crd, "interior", gap=0, fold=0, off=-.060, area=4e-3)
ed_ = U3[(U3[:, 0] > .82) & (U3[:, 0] < 2.71)]; surf("ledge", np.array([ed_ + [0, 0, .001], ed_ + [0, -.010, .003], ed_ + [0, -.045, -.004], ed_ + [0, -.060, -.05], ed_ + [0, -.065, -.16]]), "interior", flip=True)
an = np.linspace(0, 2 * math.pi, 48, endpoint=False); R_ = rotm("y", -.40); C = np.array([1.185, .34, .775]); a = np.c_[0 * an, .185 * np.cos(an), .185 * np.sin(an)] @ R_.T + C; b = np.linspace(0, 2 * math.pi, 12, endpoint=False); u = (a - C) / .185; ax = R_ @ np.array([1, 0, 0]); surf("wheel_rim", a[:, None] + .0160 * (np.cos(b)[None, :, None] * u[:, None] + np.sin(b)[None, :, None] * ax), "leather", mirror=False, wrap=(True, True)); rbox("wheel_hub", C, (.05, .16, .12), "interior", .03, R_, **bk)
for q in (0.15, math.pi - .15, -math.pi / 2): tube("spoke_s", np.array([C + R_ @ np.array([0, k * math.cos(q), k * math.sin(q)]) for k in (.05, .11, .178)]), .014, "interior", **bk)

# ================================================================ greenhouse
MODE[0] = "top"
Gws = Polygon(np.r_[smooth(np.array([(.565, 0), (.585, .25), (.660, .48), (.770, .650), (.800, .690)])), smooth(np.array([(.84, .690), (1.05, .640), (1.25, .592), (1.345, .570)])), smooth(np.array([(1.365, .53), (1.345, .30), (1.335, 0)]))]).buffer(0); Grw = Polygon(np.r_[smooth(np.array([(2.36, 0), (2.37, .30), (2.42, .50)])), smooth(np.array([(2.47, .525), (2.80, .535), (3.02, .530)])), smooth(np.array([(3.09, .48), (3.13, .25), (3.14, 0)]))]).buffer(0)
rfT = Polygon([(.50, 0), (.50, .9), (3.45, .9), (3.45, 0)])
def both(g): return g.buffer(.0005).union(affinity.scale(g, 1, -1, origin=(0, 0)).buffer(.0005))
for n, g, m in (("windscreen", Gws, "glass"), ("rearglass", Grw, "glassd")):
    i_ = both(g).buffer(-.030).intersection(box(-1, 0, 9, 9)); panel(n, "T", i_, m, gap=0, fold=0, off=-.003, area=9e-4); panel(n + "_frit", "T", g.difference(i_), "gloss", gap=.0008, fold=.006, off=-.003)
DLO = np.array([(.865, .966), (1.40, .978), (2.075, .992), (2.120, 1.10), (2.095, 1.225), (2.02, 1.272), (1.80, 1.292), (1.55, 1.288), (1.36, 1.255), (1.16, 1.170), (.97, 1.050)]); dlo = smooth(DLO, .012, True, (0, 2)); win = PP(dlo)
QW = np.array([(2.285, 1.055), (2.300, 1.225), (2.50, 1.205), (2.70, 1.130), (2.775, 1.075), (2.745, 1.050)]); qw = smooth(QW, .012, True, (0, 1, 4)); win2 = PP(qw)
split = .560                                                    # up to here from the side, the rest from above
edge = smooth(np.array([(.62, .72), (.80, .705), (1.05, .652), (1.25, .604), (1.36, .582), (1.6, .570), (2.0, .565), (2.4, .558), (2.8, .560), (3.15, .565)])); eP = flat("P", top(edge))
sideP = big(Polygon(np.r_[P2(np.c_[np.linspace(.66, 3.20, 80), np.full(80, .925)]), eP[::-1]]).buffer(0)); fr = sideP.difference(win).difference(win2); SM = LineString(eP)
for g in getattr(fr, "geoms", [fr]):
    if g.area > .001: panel("cframe", "P", g, "paint", gap=.0006, fold=.012, seam=SM)
rf = Polygon(np.r_[edge, [(3.15, 0), (.62, 0)]]).buffer(0).union(LineString(edge).buffer(.002)).difference(Gws).difference(Grw); 
for g in getattr(rf, "geoms", [rf]):
    if g.area > .002 and g.bounds[0] > .75 and g.bounds[1] < .3 and g.bounds[2] < 3: panel("roof", "T", g, "paint", gap=.0006, fold=.008, seam=LineString(edge)); deco("stripe_o", "T", box(-9, S0, 9, S1).intersection(g.buffer(-.003)))
    elif g.area > .0005: panel("rpillar", "T", g, "paint", gap=.0006, fold=.006, seam=LineString(edge))
for n, g, c_ in (("win_a", win, dlo), ("win_c", win2, qw)): panel(n, "P", g.buffer(-.004), "glass", gap=0, fold=0, off=-.010, area=1e-3); strip("win_seal", side(c_), .014, "rubber", .003, closed=True)
panel("lining", "T", Polygon([(1.36, 0), (1.36, .54), (2.3, .54), (2.3, 0)]), "lining", gap=0, fold=0, off=-.03, area=5e-3)
rbox("mirror_in", np.array([1.18, 0, 1.17]), (.03, .23, .06), "black", .014, rotm("y", .2), **bk)
for y0, y1 in ((.52, -.06), (-.02, -.58)): yy = np.linspace(y0, y1, 18); xx = np.interp(np.abs(yy), [0, .3, .58], [.600, .628, .735]); a = np.c_[xx, yy, top(np.c_[xx, np.abs(yy)])[:, 2] + .010]; tube("wiper", a, .006, "black", **bk)
MODE[0] = "body"
strip("beltline", side(np.c_[np.linspace(.86, 2.09, 40), np.linspace(.957, .984, 40)]), .020, "black", .010)
SOFT = []; BODY = PARTS[:]; PARTS.clear(); PLATES = [(px + .0008, .517, 0.)]
# ================================================================ wheel: fifteen thin spokes, dark, polished lip
def lathe(name, prof, mat, m=80): an = np.linspace(0, 2 * math.pi, m, endpoint=False); surf(name, np.array([[(r * math.cos(b), y, r * math.sin(b)) for b in an] for r, y in prof]), mat, mirror=False, wrap=(False, True))
TR, RM, HW = .343, .2400, .128
def rp(P, n=6):
    P = [np.array(p, float) for p in P]; o = [P[0]]
    for a, b, c in zip(P, P[1:], P[2:]): r = min(.010, np.linalg.norm(a - b) * .45, np.linalg.norm(c - b) * .45); u = b + (a - b) / np.linalg.norm(a - b) * r; w = b + (c - b) / np.linalg.norm(c - b) * r; o += [(1 - t) ** 2 * u + 2 * t * (1 - t) * b + t * t * w for t in np.linspace(0, 1, n)]
    return o + [P[-1]]
lathe("tyre", rp([(RM - .004, HW - .020), (RM + .012, HW - .006), (.290, HW), (.326, HW - .010), (TR - .003, HW - .028), (TR, HW - .046), (TR, HW - .066)]), "tyre")
for y0, y1 in ((HW - .066, .030), (.019, -.019), (-.030, -HW + .066)): lathe("tread", [(TR, y0), (TR, y1)], "tyre")
for y in (HW - .070, .0245, -.0245, -HW + .062): lathe("groove", [(TR, y + .0055), (TR - .007, y + .004), (TR - .007, y - .004), (TR, y - .0055)], "tyre")
lathe("tyre_in", rp([(TR, -HW + .066), (TR, -HW + .046), (TR - .003, -HW + .028), (.31, -HW), (RM, -HW + .012)]), "tyre")
lathe("lip", rp([(RM - .001, HW - .019), (RM + .003, HW - .012), (RM - .006, HW - .008), (RM - .014, HW - .020), (RM - .018, HW - .040)]), "polished"); lathe("rim", rp([(RM - .018, HW - .040), (RM - .022, HW - .052), (RM - .030, .0), (RM - .024, -HW + .03), (RM, -HW + .012)]), "rim"); lathe("well", [(RM - .030, 0), (.06, -.030)], "dark")
lathe("disc_b", [(.160, .016), (.075, .016)], "steel"); lathe("disc_e", [(.160, .016), (.160, -.006)], "steel"); rbox("caliper", np.array([.120, .012, .035]), (.075, .07, .15), "dark", .015, mirror=False)
for i in range(10):
    R0 = rotm("y", 2 * math.pi * (i // 2) / 5 + (i % 2 - .5) * .52); rr = np.linspace(.055, RM - .017, 16); G = []
    for w, dy in ((-1, -.028), (-1, -.004), (-.55, 0), (.55, 0), (1, -.004), (1, -.028)):
        L = []
        for r in rr: k = (r - .055) / (RM - .072); hw = .020 - .003 * k + .012 * max(0, k - .84); y = HW - .030 - .030 * (1 - k) ** 1.6 + dy; L.append((r, y, w * hw))
        G.append(L)
    surf("spoke", np.array(G) @ R0.T, "rim", mirror=False)
lathe("hub", rp([(.070, HW - .090), (.070, HW - .058), (.060, HW - .052), (.040, HW - .050), (.036, HW - .044), (.0005, HW - .043)]), "rim")
for i in range(5): b = 2 * math.pi * (i + .5) / 5; disc("nut", np.array([.054 * math.cos(b), HW - .0505, .054 * math.sin(b)]), (0, 1, 0), .0078, "steel", mirror=False, m=6, rings=2)
WHEEL = PARTS[:]
PLATES = [(pf - .0145, .408, 0.), (px + .0014, .715, -.06)]
pickle.dump((BODY, WHEEL, SOFT, PLATES), open("/tmp/gt_real.pkl", "wb"))
print("body", sum(len(p[3]) for p in BODY), "soft", sum(len(p[3]) for p in SOFT), "wheel", sum(len(p[3]) for p in WHEEL))
