import os; os.environ["CAR"] = "shape_e46"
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
LOW = .188; zz = lambda x: float(zt(x)); half = box(0, -1, 9, 3)
AF, AR = arch(0), arch(WB)
D1 = np.array([(.606, .258), (.592, .38), (.588, .52), (.598, .70), (.622, .82), (.655, .885)]); D2 = np.array([(1.770, .258), (1.812, .32), (1.862, .50), (1.908, .70), (1.930, .82), (1.940, .905)])
UP = np.array([(.655, .752), (1.20, .765), (1.94, .764), (2.28, .750), (2.50, .722), (2.62, .695), (3.10, .690)])                                             # where the side ends on top, from above
U3 = top(smooth(UP)); upP = flat("P", U3); upx = lambda x: np.interp(x, upP[:, 0], upP[:, 1])
def upto(x0, x1): xs_ = np.linspace(x0, x1, 60); return np.c_[xs_, upx(xs_)]
tl = [P2(np.c_[np.linspace(-.3, 3.3, 240), zt(np.linspace(-.3, 3.3, 240)) + d]) for d in (-.014, 0, .014)]
# ================================================================ sides
door = Polygon(np.r_[P2(smooth(D1)), upto(P2(D1[-1:])[0, 0] + .004, P2(D2[-1:])[0, 0] - .004), P2(smooth(D2))[::-1]]).buffer(0)
panel("door", "P", door, "paint", lines=tl, fold=.03)
sill = PP(np.array([(.28, LOW), (2.44, LOW), (2.44, .258), (.28, .258)])).difference(PP(AF)).difference(PP(AR)); panel("sill", "P", sill, "paint", gap=.001, fold=.03)
# wing: the line of the bonnet from above
BTOP = lambda s: np.c_[s, .521 + .010 * ss(sf(.60), sx(-.335), s)]
wing_in = np.array([(-.455, .665), (-.36, .705), (-.18, .738), (.05, .757), (.30, .764), (.52, .760), (.655, .752)]); wI = top(smooth(wing_in))
seam = side(smooth(np.array([(-.3175, .468), (-.322, .500), (-.324, .535)]))); seR = flat("R", seam)
lamp = smooth(H([("f", .300, .551), ("f", .335, .592), ("f", .39, .628), ("f", .46, .652), ("f", .56, .667), ("s", -.590, .674), ("s", -.525, .672), ("s", -.466, .650), ("s", -.434, .607), ("s", -.434, .574), ("s", -.462, .556), ("s", -.535, .545), ("s", -.600, .535), ("f", .605, .531), ("f", .535, .546), ("f", .465, .534), ("f", .39, .538)]), .009, True, (0,)); Glamp = Polygon(lamp).buffer(0)
wing = Polygon(np.r_[flat("P", wI), P2(smooth(D1))[::-1], P2(np.array([(.606, .258), (.42, .258)])), P2(AF[(AF[:, 0] > -.335) & (AF[:, 1] > .258)][::-1]), flat("P", seam), flat("P", ring(BTOP(np.linspace(seR[-1, 0], sx(-.485), 14)[1:]))), flat("P", ring(np.array([(sx(-.485), .56), (sx(-.475), .60), (sx(-.462), .65)])))]).buffer(0)
wing = max(getattr(wing, "geoms", [wing]), key=lambda g: g.area).difference(Polygon(flat("P", ring(lamp))).buffer(.0)); wing = max(getattr(wing, "geoms", [wing]), key=lambda g: g.area); panel("wing", "P", wing, "paint", lines=tl)
XQ = 3.08
qu = Polygon(np.r_[P2(smooth(D2)), upto(P2(D2[-1:])[0, 0] + .003, XQ), P2(np.c_[np.full(20, XQ), np.linspace(.90, .60, 20)])[1:], P2(np.array([(3.045, .52), (3.02, .45)])), P2(AR[(AR[:, 1] > .258) & (AR[:, 0] < 3.03)][::-1])[::1], P2(np.array([(2.36, .258), (1.770, .258)]))]).buffer(0).difference(PP(AR)); qu = max(getattr(qu, "geoms", [qu]), key=lambda g: g.area)
panel("quarter", "P", qu, "paint", lines=tl, gap=.0012)
# mouldings along the side
mz = PC([.30, .6, 1.9, 2.5], [.533, .537, .552, .560])
for a, b in ((.392, .583), (.598, 1.868), (1.885, 2.335)): u = np.linspace(a, b, max(5, int((b - a) / .05))); strip("mould", side(np.c_[u, mz(u)]), .034, "paint", .011)
flap = PP(smooth(np.array([(.440, .600), (.505, .602), (.512, .616), (.505, .630), (.440, .628), (.433, .614)]), .006, True), .008); panel("side_lamp", "P", flap, "lens", gap=0, fold=.004, off=.003); recess("side_lamp_in", "P", flap, -.0012, "amber")
# ================================================================ nose
nx_ = lambda y: np.interp(y, [0, .2, .33, .44, .55, .665], [-.655, -.650, -.634, -.606, -.556, -.455]); ny = np.linspace(0, .665, 70); nose = top(np.c_[nx_(ny), ny]); nR = flat("R", nose)
btop = np.r_[[(s, .521) for s in np.linspace(0, sf(.60), 40)], [(s, .521 + .010 * ss(sf(.60), sx(-.335), s)) for s in np.linspace(sf(.60) + .02, seR[-1, 0], 24)]]          # gap between the bumper and what is above it
archF = flat("R", side(AF[(AF[:, 0] < -.27) & (AF[:, 1] > LOW) & (AF[:, 1] < .468)])); archF = archF[np.argsort(archF[:, 1])]
bump = Polygon(np.r_[[(0, .186)], [(s, .186) for s in np.linspace(.05, archF[0, 0] - .03, 50)], archF, seR[:-1], btop[::-1]]).buffer(0)
kid = smooth(H([("f", .016, .630), ("f", .021, .572), ("f", .050, .549), ("f", .140, .546), ("f", .224, .553), ("f", .256, .588), ("f", .268, .650), ("f", .252, .692), ("f", .150, .706), ("f", .046, .703), ("f", .019, .680)]), .008, True); Gkid = Polygon(kid).buffer(0)
low = smooth(H([("f", 0, .220), ("f", .42, .222), ("f", .600, .234), ("s", -.600, .262), ("s", -.578, .318), ("s", -.585, .345), ("f", .600, .350), ("f", .42, .348), ("f", 0, .346)]), .010, False, (3, 5)); Glow = Polygon(np.r_[low, [(0, .222)]]).buffer(0)
panel("bumper_f", "R", bump.difference(Glow), "paint", gap=.0014, fold=.03, lines=[np.c_[np.linspace(0, .98, 80), np.full(80, z)] for z in (.453, .456, .459, .462, .465, .496, .506, .513)])
noseR = Polygon(np.r_[btop[btop[:, 0] < sx(-.487)] + [0, .001], BTOP(np.array([sx(-.485)])), [(sx(-.485), .56), (sx(-.475), .60), (sx(-.462), .65)], nR[::-1]]).buffer(0).difference(Glamp).difference(Gkid.buffer(-.002)); noseR = unary_union([g for g in getattr(noseR, "geoms", [noseR]) if g.area > .002]); nR2 = LineString(np.r_[[(-.2, nR[0, 1])], nR]); noseR = noseR.union(nR2.buffer(.0025).intersection(box(-.001, 0, nR[-1, 0] - .004, 2)).difference(Gkid.buffer(-.002))); noseR = noseR.difference(LineString([(sf(.300) + .004, .556), (sf(.292), .500)]).buffer(.0011)); noseR = max(noseR.geoms, key=lambda g: g.area).union(unary_union([g for g in noseR.geoms if g.area > .002])) if hasattr(noseR, "geoms") else noseR; panel("nose", "R", noseR, "paint", gap=.0008, fold=.02, seam=LineString(nR2.coords))
panel("lens_f", "R", Glamp, "lens", gap=.002, fold=.072, area=5e-4, fmat="lampgrey")
recess("kidney_in", "R", Gkid.buffer(.004), .055, "black"); kc = np.array(Gkid.exterior.coords)[:-1]; kt = np.roll(kc, -1, 0) - np.roll(kc, 1, 0); kt /= np.linalg.norm(kt, axis=1)[:, None]; kn = np.c_[-kt[:, 1], kt[:, 0]] * (1 if Gkid.exterior.is_ccw else -1); kw = .009 + .015 * np.clip(-kn[:, 0], 0, 1) ** 1.3 + .008 * np.clip(-kn[:, 1], 0, 1); kw = np.convolve(np.r_[kw[-6:], kw, kw[:6]], np.ones(13) / 13, "valid"); strip("kidney", ring(kc + kn * (kw / 2 - .001)[:, None]), kw, "chrome", .009, closed=True)
for i in range(9):
    y = .044 + i * .0235; q = np.array([(sf(y) + .010 * (z - .55) / .15, z) for z in np.linspace(.53, .72, 22) if Gkid.buffer(-.010).contains(Point(sf(y) + .010 * (z - .55) / .15, z))])
    if len(q) < 3: continue
    a = ring(q); w = .0038; surf("slat", np.array([a + [d, yy, 0] for d, yy in [(.045, -w), (.012, -w), (.006, -w * .5), (.006, w * .5), (.012, w), (.045, w)]]), "chrome")
# lower opening: black depth, silver strip, slats, round fog lamps
recess("low_in", "R", Glow.buffer(.008).intersection(half), .055, "black")
st_ = smooth(H([("f", 0, .262), ("f", .42, .264), ("f", .575, .272), ("s", -.605, .284)]), .01); panel("silver", "R", Polygon(np.r_[st_, (st_ + [0, .036])[::-1]]).buffer(0).intersection(Glow.buffer(-.004)), "satin", gap=0, fold=.02, off=-.002)
for z in (.313, .330): 
    q = np.array([(s, z) for s in np.linspace(sf(.30), sf(.505), 14)]); a = ring(q); surf("bar", np.array([a + [d, 0, h] for d, h in [(.05, -.005), (.010, -.005), (.005, 0), (.010, .005), (.05, .005)]]), "satin")
q = np.array([(s, .316) for s in np.linspace(sx(-.60), sx(-.585), 6)])
fp = ring(H([("f", .560, .318)]))[0]; fn = np.array([-1, .30, 0]); disc("fog", fp + [.004, 0, 0], fn, .033, "projector", dome=.012); cup("fog_ring", fp + [.004, 0, 0], fn, [(-.03, .041), (.006, .041), (.010, .037), (.006, .033), (-.01, .032)], "dark")
for s0 in range(5): y = .06 + s0 * .115; a = ring(np.array([(sf(y), z) for z in np.linspace(.226, .260, 5)])); surf("fin_l", np.array([a + [d, w, 0] for d, w in ((.05, -.004), (.012, -.004), (.012, .004), (.05, .004))]), "black")
# lamps inside
recess("lamp_back", "R", Glamp.buffer(.004), .070, "lampgrey", 6e-4)
ec = sf(.590); an_ = np.linspace(0, 2 * math.pi, 60)[:-1]; el = lambda k: Polygon(np.c_[ec + (.092 + k) * np.cos(an_), .600 + (.092 + k) * np.sin(an_)]); ind = Glamp.intersection(box(ec, 0, 9, 2)).difference(el(.004)).buffer(-.003); recess("indic", "R", ind, .012, "indic", 4e-4); 
for s_ in np.arange(ec + .10, sx(-.43), .013):
    q = np.array([(s_, z) for z in np.linspace(.53, .68, 26) if ind.buffer(-.004).contains(Point(s_, z))])
    if len(q) > 5: a = ring(q); tube("ind_rib", a - N0(a) * .011, .0032, "lens2", m=5, st=2)
dv = np.array([(ec + .092 * math.cos(b), .600 + .092 * math.sin(b)) for b in np.linspace(-1.2, 1.2, 40)]); dv = dv[[Glamp.buffer(-.003).contains(Point(p)) for p in dv]]; a = ring(dv); tube("lamp_div", a - N0(a) * .010, .0035, "lampgrey")
for y, z, r in ((.590, .602, .052), (.460, .600, .050)):
    p = ring(np.array([(sf(y), z)]))[0]; n = np.array([-1, .22, .02]); c = p + [.048, 0, 0]; (disc("eye", c + [-.004, 0, 0], n, r * .62, "projector", dome=.018), cup("eye_cr", c, n, [(-.004, r * .60), (.001, r * .64), (-.002, r * .70)], "chrome"), cup("eye_bowl", c, n, [(-.006, r * .68), (.004, r * .82), (.020, r * .93)], "lampgrey")) if y > .5 else (cup("eye_bowl", c, n, [(-.030, r * .08), (-.026, r * .35), (-.012, r * .65), (.004, r * .84), (.020, r * .93)], "chrome"), cup("bulb", c, n, [(-.03, .009), (.006, .009), (.010, .005), (.011, .0005)], "steel", m=16)); cup("eye_halo", c, n, [(.018, r * .93), (.022, r * .95), (.023, r * .98), (.021, r * 1.02), (-.02, r * 1.04)], "halo")
wp = Polygon(smooth(H([("f", .50, .524), ("f", .66, .524), ("f", .645, .534), ("f", .515, .534)]), .006, True)).buffer(0)
# ================================================================ bonnet
cowl = np.array([(.655, .752), (.612, .66), (.540, .48), (.480, .25), (.462, 0)]); cxs = np.linspace(-.60, .52, 60); cre = np.c_[cxs, .285 + .27 * np.clip((cxs + .62) / 1.15, 0, 1)]
bonnet = Polygon(np.r_[np.c_[nx_(ny), ny], smooth(wing_in)[1:], smooth(cowl)[1:]]).buffer(0); panel("bonnet", "T", bonnet, "paint", gap=.0022, seam=LineString(np.r_[(np.c_[nx_(ny), ny] * [1, -1])[::-1], np.c_[nx_(ny), ny]][:-2] if 0 else np.r_[(np.c_[nx_(ny), ny] * [1, -1])[:1:-1], np.c_[nx_(ny), ny][:-2]]), lines=[cre + [0, d] for d in (-.018, 0, .018)])
for i in range(15):
    y = .012 + i * .0185; c_ = np.array([.372 + .030 * (y / .27) ** 2, y]); q = Polygon([c_ + d for d in ((-.026, -.0052), (.026, -.0012), (.026, .0062), (-.026, .0022))]); panel("vent", "T", q, "black", gap=0, fold=0, off=.0007, area=1e-3)
# ================================================================ tail
gate = np.array([(2.870, 0), (2.872, .35), (2.885, .54), (2.920, .600), (3.10, .612), (3.35, .608), (3.50, .603)]); gate_s = sr(.592); lipz = .958; gate = np.r_[gate, ring(np.array([(gate_s, lipz)]))[:, :2]]; gT = smooth(gate); QZ = lambda s: .905 + (lipz - .905) * ss(gate_s - .22, gate_s, s)
bsT = np.r_[flat("R", side(np.array([(3.045, .52), (XQ, .555), (3.20, .582)]))), H([("s", 3.38, .596), ("s", 3.52, .600), ("r", .592, .598), ("r", .45, .592), ("r", .2, .590)]), [(LS, .590)]]
arR = flat("R", side(AR[(AR[:, 0] > WB + .27) & (AR[:, 1] > LOW + .01)])); arR = arR[np.argsort(arR[:, 1])]; arR = arR[arR[:, 1] < .47]
bumpR = Polygon(np.r_[arR[::-1], [(s, .212) for s in np.linspace(arR[0, 0] + .03, LS, 60)], bsT[::-1]]).buffer(0)
rfl = Polygon(smooth(H([("r", .66, .372), ("r", .50, .366), ("r", .49, .378), ("r", .50, .392), ("r", .66, .400), ("r", .68, .388)]), .008, True)).buffer(0)
rub = Polygon([(sx(3.06), .262), (LS, .262), (LS, .288), (sx(3.06), .288)]).intersection(bumpR.buffer(-.004))
panel("bumper_r", "R", bumpR.difference(rfl).difference(rub), "paint", gap=.0014, fold=.03, lines=[np.c_[np.linspace(sx(3.12), LS, 90), np.full(90, z)] for z in (.466, .469, .472, .475, .478, .552, .561, .570, .580)]); panel("reflector", "R", rfl, "red", gap=.0015, fold=.012, off=-.002); panel("rub", "R", rub, "black", gap=.0005, fold=.02, off=-.004)
tail = smooth(H([("s", 3.300, .640), ("s", 3.292, .72), ("s", 3.330, .800), ("s", 3.400, .842), ("s", 3.52, .850), ("r", .640, .846), ("r", .592, .838), ("r", .560, .770), ("r", .530, .628), ("r", .60, .624), ("s", 3.50, .626), ("s", 3.36, .628)]), .009, True, (0, 6, 8)); Gt = Polygon(tail).buffer(0)
# the inner lamp sits on the lid, a line leaning as on the photos
cutl = lambda z: np.interp(z, [.60, .838, .96], [sr(.545), sr(.596), sr(.600)]); lidline = np.array([(cutl(z), z) for z in np.linspace(.598, lipz, 40)])
left = Polygon(np.r_[[(sr(.545), .2)], lidline, [(0, lipz), (0, .2)]]); T1 = Gt.intersection(left.buffer(-.003))
T2 = Polygon(smooth(H([("r", .575, .632), ("r", .400, .632), ("r", .378, .660), ("r", .385, .745), ("r", .410, .766), ("r", .600, .766)]), .008, True, (0, 5))).buffer(0).difference(left.buffer(.004))
for n, g, zc in (("tail_a", T1, .770), ("tail_b", T2, .718)):
    up_ = g.intersection(box(-9, zc, 99, 9)); dn = g.intersection(box(-9, -9, 99, zc)); panel(n + "_red", "R", dn, "redlens", gap=.0012, fold=.032, area=5e-4, fmat="reddark"); panel(n + "_wh", "R", up_, "lens", gap=.0012, fold=.03, area=5e-4, fmat="indic"); recess(n + "_back", "R", dn.buffer(.002), .030, "reddark"); recess(n + "_backw", "R", up_.buffer(.002), .026, "indic")
    for z in np.arange(.650, zc - .02, .026): q = np.array([(s, z) for s in np.arange(g.bounds[0], g.bounds[2], .02) if dn.buffer(-.014).contains(Point(s, z))]);  (len(q) > 3) and (lambda a: tube("tail_rib", a - N0(a) * .016, .005, "redled"))(ring(q))
qR = Polygon(np.r_[bsT[1:][:-3][:, :], lidline, [(s, QZ(s)) for s in np.linspace(gate_s, sx(XQ), 50)], flat("R", side(np.c_[np.full(20, XQ), np.linspace(.90, .57, 20)]))]).buffer(0); panel("quarter_r", "R", qR.intersection(left).difference(Gt), "paint", gap=.0009, fold=.02, lines=[flat("R", side(np.c_[np.linspace(3.1, 3.28, 20), zt(np.linspace(3.1, 3.28, 20))]))])
qL = ring(np.c_[np.linspace(sx(XQ), gate_s, 60), QZ(np.linspace(sx(XQ), gate_s, 60))])
inner = np.array([(2.62, .695), (2.70, .610), (2.755, .46), (2.780, .25), (2.785, 0)]); rim = Polygon(np.r_[smooth(np.array([(2.62, .695), (3.08, .690)])), side(np.c_[np.full(8, XQ), np.linspace(.94, .905, 8)])[:0, :2], qL[:, :2], gT[::-1], smooth(inner)[::-1]]).buffer(0); panel("rim", "T", rim, "paint", gap=.0008, fold=.01)
P_up = top(np.c_[np.full(12, XQ), np.linspace(.690, .78, 12)])
lid = Polygon(np.r_[gT, ring(np.c_[np.linspace(gate_s, LS, 50), np.full(50, lipz)])[:, :2], [(2.870, 0)]]).buffer(0); panel("lid", "T", lid, "paint", gap=.0014, fold=.008)
lidR = Polygon(np.r_[lidline, [(LS, lipz), (LS, .598)]]).buffer(0); plate = Polygon(smooth(np.array([(sr(.315), .636), (LS - .02, .636), (LS, .636), (LS, .806), (LS - .02, .806), (sr(.335), .806)]), .01, True, (0, 1, 2, 3, 4, 5)))
b3 = Polygon([(sr(.150), .888), (LS, .890), (LS, .904), (sr(.140), .902)]); lpl = [np.c_[np.linspace(gate_s - .1, LS, 60), np.full(60, z)] for z in (.930, .938, .944, .949, .953)]; panel("lid_r", "R", lidR.difference(T2).difference(plate).difference(b3), "paint", gap=.0014, fold=.02, lines=lpl); panel("brake3", "R", b3, "indic", gap=.001, fold=.01, off=-.001); panel("plate_well", "R", plate, "paint", gap=0, fold=0, off=-.030); a = ring(np.array([(s, .812) for s in np.linspace(sr(.345), LS, 24)])); strip("grip", np.r_[a, (a * [1, -1, 1])[::-1][1:]], .020, "gloss", .016, mirror=False)
px = ring(np.array([(LS, .715)]))[0][0]; rbox("plate", np.array([px - .004, 0, .715]), (.010, .520, .110), "plate", .003, rotm("y", -.06), mirror=False); pf = ring(np.array([(1e-3, .408)]))[0][0]; rbox("plate_f", np.array([pf - .010, 0, .408]), (.008, .520, .110), "plate", .003, mirror=False); rbox("plate_b", np.array([pf - .003, 0, .408]), (.012, .536, .126), "black", .004, mirror=False)
for y in (.545, .462): c = np.array([3.60, y, .205]); cup("pipe", c, (1, 0, .0), [(-.35, .034), (.075, .036), (.079, .033), (.072, .030), (-.2, .029)], "chrome", mirror=False); disc("pipe_in", c + [.0, 0, 0], (1, 0, 0), .030, "black", mirror=False)
ap = top(np.array([(3.20, .650)]))[0]; cup("aer_base", ap + [0, 0, -.004], (.25, 0, 1), [(0, .017), (.012, .013), (.030, .006), (.032, .0005)], "black", mirror=False, m=16); tube("aerial", np.array([ap + [.004 + .10 * t, 0, .02 + .20 * t] for t in np.linspace(0, 1, 5)]), .004, "satin", mirror=False)
# ================================================================ under the gaps
u1 = door.union(wing).union(qu).union(sill).buffer(.004).buffer(-.004); panel("under_side", "P", u1.intersection(box(-9, P2(np.array([(1.2, .24)]))[0, 1], 9, 9)).difference(PP(arch(0, .375))).difference(PP(arch(WB, .375))), "black", gap=0, fold=0, off=-.018, area=6e-3)
panel("under_nose", "R", bump.union(noseR).buffer(.003).intersection(box(-1, .215, 9, 2)).difference(Glow).difference(Glamp).difference(Gkid), "black", gap=0, fold=0, off=-.030, area=4e-3); panel("under_tail", "R", bumpR.union(lidR).union(qR).buffer(.003).intersection(box(-1, .235, 99, 2)).difference(Gt).difference(T2).difference(plate), "black", gap=0, fold=0, off=-.034, area=4e-3); panel("under_bonnet", "T", bonnet.buffer(.005), "black", gap=0, fold=0, off=-.018, area=6e-3); panel("under_lid", "T", lid.union(rim).buffer(.003), "black", gap=0, fold=0, off=-.014, area=5e-3)
for cx in (0, WB):
    an = np.linspace(-.62, math.pi + .62, 40); ye = side(np.c_[cx - (RA + .001) * np.cos(an), ZW + (RA + .001) * np.sin(an)])[:, 1]; surf("house", np.array([np.c_[cx - r * np.cos(an), ye - d if d < .2 else 0 * an + .46, ZW + r * np.sin(an)] for r, d in ((RA + .001, .012), (RA + .012, .03), (RA + .014, .1), (RA + .014, .3))]), "black", flip=True); disc("house_in", np.array([cx, .46, ZW]), (0, 1, 0), .38, "black")
rbox("floor", np.array([1.42, 0, .225]), (3.6, 1.10, .05), "black", .02, mirror=False)
# ================================================================ handles, mirrors
x = 1.70; z = zz(x) - .004; q = PP(smooth(np.array([(x - .085, z), (x - .05, z - .030), (x + .05, z - .030), (x + .085, z), (x + .05, z + .026), (x - .05, z + .026)]), .008, True), .008); recess("bowl", "P", q, -.0007, "black")
u = np.linspace(-1, 1, 22); a = side(np.c_[x + .012 + u * .098, 0 * u + z + .002]); N = grad(a); a = a + N * (.026 * (1 - np.abs(u) ** 5) + .001)[:, None]; an = np.linspace(0, 2 * math.pi, 12, endpoint=False); surf("handle", a[:, None] + (np.cos(an)[None, :, None] * np.array([0, 0, .0115]) + np.sin(an)[None, :, None] * N[:, None] * .008) * (1 - .55 * np.abs(u) ** 6)[:, None, None], "paint", wrap=(False, True))
M0 = np.array([.810, .925, .985]); th = np.linspace(0, math.pi, 24); ph = np.linspace(0, 2 * math.pi, 44, endpoint=False)
def mir(a, b):
    G = np.zeros((len(a), len(b), 3))
    for i, t in enumerate(a):
        for j, f in enumerate(b): c, s = math.cos(f), math.sin(f); r = math.sin(t) ** .40; q = np.array([-math.cos(t) * .085, np.sign(c) * abs(c) ** .55 * .104 * r, np.sign(s) * abs(s) ** .55 * .066 * r]); q[2] *= 1 + .06 * q[1] / .1; q[0] += .10 * q[1]; G[i, j] = q
    G[..., 0] = np.minimum(G[..., 0], .040 + .10 * G[..., 1]); return G + M0
surf("mirror", mir(th, ph), "paint", wrap=(False, True)); g = mir(np.array([math.pi * .60]), ph)[0]; c = g.mean(0); surf("mirror_glass", np.array([c + (g - c) * k + [.0015, 0, 0] for k in (1e-3, .4, .86)]), "mirror", wrap=(False, True)); surf("mirror_rim", np.array([c + (g - c) * k + [.001, 0, 0] for k in (.86, .98)]), "black", wrap=(False, True)); tube("mirror_leg", np.array([(.775, .74, .925), (.785, .80, .945), (.80, .86, .965)]), .020, "gloss", m=14); rbox("mirror_foot", np.array([.80, .775, .935]), (.10, .13, .034), "paint", .015, rotm("x", .30)); T0 = np.array([(.70, .725, .900), (.93, .738, .905), (.80, .690, 1.0)])
# ================================================================ inside
bk = dict(mirror=False)
rbox("dash", np.array([.80, 0, .815]), (.44, 1.34, .17), "interior", .06, rotm("y", -.06), **bk); rbox("dash2", np.array([.90, 0, .68]), (.30, 1.28, .22), "interior", .05, **bk); rbox("binnacle", np.array([.965, .34, .895]), (.20, .36, .06), "interior", .028, rotm("y", -.12), **bk); rbox("dials", np.array([1.035, .34, .845]), (.01, .30, .095), "screen", .004, rotm("y", -.25), **bk); rbox("radio", np.array([1.045, 0, .76]), (.02, .19, .17), "dark", .006, rotm("y", -.25), **bk); rbox("console", np.array([1.50, 0, .455]), (1.0, .21, .24), "interior", .04, **bk); rbox("lever", np.array([1.22, 0, .62]), (.03, .035, .13), "leather", .013, rotm("y", -.15), **bk)
for y in (.34, -.34):
    rbox("seat", np.array([1.50, y, .475]), (.54, .48, .15), "seat", .055, rotm("y", -.10), **bk); rbox("seat_c", np.array([1.49, y, .545]), (.44, .27, .05), "seat", .022, rotm("y", -.10), **bk); rbox("back", np.array([1.845, y, .765]), (.12, .47, .60), "seat", .055, rotm("y", .28), **bk); rbox("back_c", np.array([1.79, y, .765]), (.05, .27, .50), "seat", .022, rotm("y", .28), **bk); rbox("head", np.array([1.960, y, 1.105]), (.095, .27, .165), "seat", .042, rotm("y", .18), **bk); tube("post", np.array([(1.925, y + .05, 1.00), (1.945, y + .05, 1.07)]), .006, "chrome", **bk); tube("post", np.array([(1.925, y - .05, 1.00), (1.945, y - .05, 1.07)]), .006, "chrome", **bk)
rbox("rseat", np.array([2.20, 0, .50]), (.44, 1.08, .15), "seat", .055, rotm("y", -.08), **bk)
for y in (.29, -.29): rbox("rback", np.array([2.44, y, .72]), (.13, .52, .52), "seat", .055, rotm("y", .30), **bk); rbox("rhead", np.array([2.525, y, 1.02]), (.085, .26, .17), "seat", .038, rotm("y", .2), **bk)
rbox("cabin_floor", np.array([1.60, 0, .325]), (2.0, 1.36, .05), "interior", .02, **bk)
crd = Polygon(np.r_[P2(np.array([(.70, .33), (2.35, .33), (2.62, .70)])), upto(.70, 2.62)[::-1] - [0, .002]]).buffer(0); panel("doorcard", "P", crd, "interior", gap=0, fold=0, off=-.060, area=4e-3)
ed_ = U3[(U3[:, 0] > .70) & (U3[:, 0] < 2.63)]; surf("ledge", np.array([ed_ + [0, 0, .001], ed_ + [0, -.010, .003], ed_ + [0, -.045, -.004], ed_ + [0, -.060, -.05], ed_ + [0, -.065, -.16]]), "interior", flip=True); strip("beltline", ed_[::3] + [0, .004, 0], .010, "chrome", .004)
tn = np.r_[smooth(inner), [(2.62, 0), (2.60, .30), (2.585, .50), (2.52, .62), (2.55, .705)]]; panel("tonneau", "T", Polygon(tn).buffer(0), "fabric", gap=.004, fold=.02, off=-.006, area=2e-3); strip("tonneau_rim", top(smooth(inner))[::2] * [1, 1, 1], .010, "chrome", .004)
an = np.linspace(0, 2 * math.pi, 48, endpoint=False); R_ = rotm("y", -.40); C = np.array([1.185, .34, .775]); a = np.c_[0 * an, .185 * np.cos(an), .185 * np.sin(an)] @ R_.T + C; b = np.linspace(0, 2 * math.pi, 12, endpoint=False); u = (a - C) / .185; ax = R_ @ np.array([1, 0, 0]); surf("wheel_rim", a[:, None] + .0160 * (np.cos(b)[None, :, None] * u[:, None] + np.sin(b)[None, :, None] * ax), "leather", mirror=False, wrap=(True, True)); rbox("wheel_hub", C, (.05, .16, .12), "interior", .03, R_, **bk)
for q in (0.15, math.pi - .15, -math.pi / 2): tube("spoke_s", np.array([C + R_ @ np.array([0, k * math.cos(q), k * math.sin(q)]) for k in (.05, .11, .178)]), .014, "interior", **bk)
# ================================================================ windscreen frame (always there) and the soft top
MODE[0] = "top"
wsb = np.array([(.500, 0), (.512, .25), (.560, .46), (.630, .600), (.672, .655)]); hd = np.array([(1.248, .572), (1.225, .40), (1.212, .2), (1.208, 0)])
ye = lambda x: np.abs(side(np.c_[x, np.interp(x, [.60, 1.25], [.935, 1.245])])[:, 1])                       # rough outer edge of the pillar
xs_ = np.linspace(.70, 1.215, 24); pil = np.c_[xs_, np.interp(xs_, [.70, .95, 1.215], [.668, .628, .582])]; ws = np.r_[smooth(wsb), smooth(pil[::3]), smooth(hd)]; Gws = Polygon(np.r_[ws, [(1.208, 0), (.50, 0)]]).buffer(0)
out = np.r_[smooth(np.array([(.42, 0), (.43, .25), (.49, .48), (.57, .640), (.62, .735)])), smooth(np.array([(.66, .748), (.80, .718), (.95, .686), (1.10, .657), (1.24, .630), (1.300, .610)])), smooth(np.array([(1.318, .57), (1.292, .38), (1.278, .2), (1.274, 0)]))]; Gout = Polygon(np.r_[out, [(1.274, 0), (.42, 0)]]).buffer(0)
Gwf = Gws.buffer(.0005).union(affinity.scale(Gws, 1, -1, origin=(0, 0)).buffer(.0005)); Gwi = Gwf.buffer(-.0245).intersection(box(-1, 0, 9, 9)); panel("windscreen", "T", Gwi, "glass", gap=0, fold=0, off=-.004, area=9e-4); panel("ws_frit", "T", Gws.difference(Gwi), "gloss", gap=.001, fold=.006, off=-.004); fr_ = Gout.difference(Gws).difference(box(-1, -9, .56, 9)); panel("ws_frame", "T", fr_, "paint", gap=0, fold=.030); panel("ws_inner", "T", fr_.buffer(.001), "interior", gap=0, fold=0, off=-.028)
strip("ws_trim", top(smooth(np.array([(.70, .738), (.80, .716), (.95, .684), (1.10, .655), (1.24, .628)]))[::2]) + [0, .002, 0], .012, "chrome", .005)
rbox("mirror_in", np.array([1.09, 0, 1.165]), (.03, .23, .06), "black", .014, rotm("y", .2), **bk)
for y0, y1 in ((.50, -.06), (-.02, -.56)): yy = np.linspace(y0, y1, 18); xx = np.interp(np.abs(yy), [0, .3, .55], [.535, .560, .640]); a = np.c_[xx, yy, top(np.c_[xx, np.abs(yy)])[:, 2] + .010]; tube("wiper", a, .006, "black", **bk); tube("wiper_arm", np.linspace(a[9] + [0, 0, .006], np.array([.50, yy[9] + .24, .935]), 5), .007, "black", **bk)
n_open = len(PARTS)
DLO = np.array([(.790, .945), (1.30, .952), (1.94, .962), (2.255, .972), (2.330, .985), (2.305, 1.045), (2.215, 1.150), (2.105, 1.232), (1.95, 1.272), (1.70, 1.290), (1.45, 1.286), (1.30, 1.262), (1.16, 1.196), (.98, 1.088), (.840, .985)]); dlo = smooth(DLO, .012, True, (0, 4)); win = PP(dlo)
topP = Polygon(np.r_[P2(np.array([(.70, .90), (2.60, .915), (2.86, .90)])), flat("P", top(smooth(np.array([(2.84, .47), (2.70, .30), (2.62, .20)])))) [:0], [(2.90, 1.0)], [(2.90, RR * 1.50)], [(1.20, RR * 1.50)]]).buffer(0)
sideP = Polygon(np.r_[P2(np.array([(.62, .885), (1.94, .905), (2.62, .905), (2.80, .905)])), [(2.80, 1.32)], [(.62, 1.32)]]).buffer(0)
hdP = Polygon(flat("P", top(np.array(Gout.exterior.coords)[:-1]))).buffer(0)
soft = PP(np.array([(.80, .90), (2.72, .915), (2.72, .99), (2.50, 1.14), (2.32, 1.24), (2.14, 1.30), (1.9, 1.31), (1.25, 1.31), (1.25, 1.24)]))
s1 = Polygon(np.r_[P2(np.array([(2.10, .905), (2.78, .900)])), [(2.78, 1.05)], [(2.62, 1.12)], [(1.30, 1.12)], [(1.26, .95)]])
rail = win.buffer(.045).difference(win).intersection(box(1.20, -9, 9, 9)); cR = lambda y: y
softT = Polygon([(1.262, 0), (1.266, .2), (1.280, .38), (1.304, .58), (1.40, .585), (1.9, .580), (2.2, .565), (2.45, .545), (2.68, .515), (2.765, .492), (2.84, .46), (2.90, .30), (2.90, 0)])
rw = Polygon(smooth(np.array([(2.372, 0), (2.374, .25), (2.384, .415), (2.420, .455), (2.58, .492), (2.655, .485), (2.688, .44), (2.712, .2), (2.716, 0)]), .012, False)).buffer(0)
panel("soft_top", "T", softT.difference(rw), "fabric", gap=0, fold=.0); panel("rear_window", "T", rw, "glassd", gap=.002, fold=0, off=-.003, area=1e-3); strip("rw_seam", top(np.array(rw.exterior.coords)[1:-2][::2]) if 0 else top(smooth(np.array([(2.372, 0), (2.374, .25), (2.384, .415), (2.420, .455), (2.58, .492), (2.655, .485), (2.688, .44), (2.712, .2), (2.716, 0)]), .02)), .012, "rubber", .003)
stP = Polygon(np.r_[P2(np.c_[np.linspace(2.05, 2.78, 40), np.linspace(.90, .90, 40)]), flat("P", top(smooth(np.array([(2.765, .49), (2.68, .515), (2.45, .545), (2.2, .565), (1.9, .580), (1.40, .585), (1.304, .58)])))), P2(np.array([(1.255, 1.255), (1.20, 1.20), (1.6, 1.10), (2.05, 1.0)]))]).buffer(0)
panel("soft_side", "P", stP.difference(win.buffer(.003)), "fabric", gap=-.0006, fold=.0)
panel("soft_in", "T", softT.difference(rw), "lining", gap=0, fold=0, off=-.022, area=4e-3)
bpl = PP(np.array([(1.915, .93), (1.945, .93), (1.900, 1.33), (1.870, 1.33)])); gl = win.buffer(-.004); panel("win_a", "P", gl.difference(bpl).intersection(box(0, -9, 1.915, 9)), "glass", gap=0, fold=0, off=-.008, area=1e-3); panel("win_b", "P", gl.difference(bpl).intersection(box(1.90, -9, 9, 9)), "glass", gap=0, fold=0, off=-.008, area=1e-3); panel("win_post", "P", bpl.intersection(gl), "gloss", gap=0, fold=.006, off=-.005); strip("win_seal", side(dlo[(dlo[:, 1] > np.interp(dlo[:, 0], [.79, 2.33], [.96, .99]))]), .012, "rubber", .004)
MODE[0] = "body"
SOFT = PARTS[n_open:]; BODY = PARTS[:n_open]; PARTS.clear()
# ================================================================ wheel: fifteen thin spokes, dark, polished lip
def lathe(name, prof, mat, m=80): an = np.linspace(0, 2 * math.pi, m, endpoint=False); surf(name, np.array([[(r * math.cos(b), y, r * math.sin(b)) for b in an] for r, y in prof]), mat, mirror=False, wrap=(False, True))
TR, RM, HW = .318, .2286, .1125
def rp(P, n=6):
    P = [np.array(p, float) for p in P]; o = [P[0]]
    for a, b, c in zip(P, P[1:], P[2:]): r = min(.010, np.linalg.norm(a - b) * .45, np.linalg.norm(c - b) * .45); u = b + (a - b) / np.linalg.norm(a - b) * r; w = b + (c - b) / np.linalg.norm(c - b) * r; o += [(1 - t) ** 2 * u + 2 * t * (1 - t) * b + t * t * w for t in np.linspace(0, 1, n)]
    return o + [P[-1]]
lathe("tyre", rp([(RM - .004, HW - .020), (RM + .012, HW - .006), (.272, HW), (.303, HW - .010), (TR - .003, HW - .028), (TR, HW - .046), (TR, HW - .066)]), "tyre")
for y0, y1 in ((HW - .066, .030), (.019, -.019), (-.030, -HW + .066)): lathe("tread", [(TR, y0), (TR, y1)], "tyre")
for y in (HW - .070, .0245, -.0245, -HW + .062): lathe("groove", [(TR, y + .0055), (TR - .007, y + .004), (TR - .007, y - .004), (TR, y - .0055)], "tyre")
lathe("tyre_in", rp([(TR, -HW + .066), (TR, -HW + .046), (TR - .003, -HW + .028), (.29, -HW), (RM, -HW + .012)]), "tyre")
lathe("lip", rp([(RM - .001, HW - .019), (RM + .003, HW - .012), (RM - .006, HW - .008), (RM - .014, HW - .020), (RM - .018, HW - .040)]), "polished"); lathe("rim", rp([(RM - .018, HW - .040), (RM - .022, HW - .052), (RM - .030, .0), (RM - .024, -HW + .03), (RM, -HW + .012)]), "rimdark"); lathe("well", [(RM - .030, 0), (.06, -.030)], "dark")
lathe("disc_b", [(.160, .016), (.075, .016)], "steel"); lathe("disc_e", [(.160, .016), (.160, -.006)], "steel"); rbox("caliper", np.array([.120, .012, .035]), (.075, .07, .15), "dark", .015, mirror=False)
for i in range(15):
    R0 = rotm("y", 2 * math.pi * (i + .5) / 15); rr = np.linspace(.055, RM - .017, 16); G = []
    for w, dy in ((-1, -.028), (-1, -.004), (-.55, 0), (.55, 0), (1, -.004), (1, -.028)):
        L = []
        for r in rr: k = (r - .055) / (RM - .072); hw = .0085 - .0016 * k + .010 * max(0, k - .86) + .006 * max(0, .15 - k) / .15; y = HW - .030 - .030 * (1 - k) ** 1.6 + dy; L.append((r, y, w * hw))
        G.append(L)
    surf("spoke", np.array(G) @ R0.T, "rimdark", mirror=False)
lathe("hub", rp([(.070, HW - .090), (.070, HW - .058), (.060, HW - .052), (.040, HW - .050), (.036, HW - .044), (.0005, HW - .043)]), "rimdark")
for i in range(5): b = 2 * math.pi * (i + .5) / 5; disc("nut", np.array([.054 * math.cos(b), HW - .0505, .054 * math.sin(b)]), (0, 1, 0), .0078, "steel", mirror=False, m=6, rings=2)
WHEEL = PARTS[:]
PLATES = [(pf - .0145, .408, 0.), (px + .0014, .715, -.06)]
pickle.dump((BODY, WHEEL, SOFT, PLATES), open("/tmp/e46_real.pkl", "wb"))
print("body", sum(len(p[3]) for p in BODY), "soft", sum(len(p[3]) for p in SOFT), "wheel", sum(len(p[3]) for p in WHEEL))
