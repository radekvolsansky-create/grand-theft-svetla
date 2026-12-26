from build import *
import build
top = lambda P: lift("T", np.asarray(P, float)); ring = lambda P: lift("R", np.asarray(P, float))
def sx(x): i = np.argmin(np.abs(_P_[:, 0] - x) + (np.abs(_P_[:, 1]) < .3) * 9); return S[i]                 # place on the outline: by x along the side, by y at the front and at the back
_P_ = SH._P
def sf(y): h = len(_P_) // 3; return float(np.interp(y, _P_[:h, 1], S[:h]))
def sr(y): h = len(_P_) * 2 // 3; q = _P_[h:][::-1]; return float(np.interp(y, q[:, 1], S[h:][::-1]))
E0 = .0                                                                                                 # middle of the car
# ================================================================ lines on the skin (points in 3D)
zz = lambda x: float(zt(x))
arch = lambda cx, r=RA, a0=-.52, a1=math.pi + .52: np.c_[cx - r * np.cos(np.linspace(a0, a1, 90)), ZW + r * np.sin(np.linspace(a0, a1, 90))]
AF, AR = arch(0), arch(WB); LOW = .188
# doors, side view
D1 = np.array([(.575, .262), (.560, .36), (.553, .50), (.560, .64), (.590, .76), (.655, .875), (.745, .952)])
D2 = np.array([(1.640, .262), (1.655, .45), (1.672, .65), (1.690, .85), (1.703, 1.0)])
D3 = np.array([(2.395, .262), (2.405, .36), (2.440, .50), (2.515, .640), (2.630, .745), (2.735, .820), (2.835, .915), (2.930, 1.030)])
DLO = np.array([(.800, .985), (1.30, .998), (1.703, 1.008), (2.20, 1.022), (2.60, 1.034), (2.880, 1.046), (2.935, 1.066), (2.905, 1.118), (2.80, 1.180), (2.65, 1.252), (2.42, 1.318), (2.12, 1.362), (1.85, 1.376), (1.62, 1.366), (1.42, 1.326), (1.18, 1.222), (.97, 1.098), (.835, 1.010)])
dlo = smooth(DLO, .012, True, (0, 5)); dlo3 = side(dlo)
def off(c, w): p = Polygon(c).buffer(w, join_style=1); return arr(p.exterior)
FR = off(dlo, .021)                                                                                     # outer edge of the door frames
fr = LineString(np.r_[FR, FR[:1]])
kP = "P"; W = {}
def P2(c): return flat("P", side(c))
def PP(c): p = Polygon(P2(dens(c, .02, True))); return p if p.is_valid else p.buffer(0)
def up_to(x0, side_of): pass
# ---- the skin between the sill and the roof, everything in the drawing "P"
zs = np.linspace(LOW, 1.30, 2)
win = PP(dlo); frame = PP(FR)
rock = PP(np.r_[[(.30, LOW), (2.56, LOW), (2.56, .262), (.30, .262)]])
def wall(L, R):                                                                                         # between two door lines, up to the belt
    return PP(np.r_[smooth(L), smooth(R)[::-1]])
below = lambda a, b: wall(a, b)
ext = lambda D, z: np.r_[D, [(D[-1][0] + (z - D[-1][1]) * .55, z)]]
d1 = wall(D1, np.r_[D2]).union(PP(np.array([(.745, .945), (1.703, .985), (1.703, 1.02), (.80, 1.0)]))); d2 = wall(D2, D3)
fF = frame.intersection(PP(np.array([(.5, .93), (1.703, .96), (1.703, 1.39), (.5, 1.39)]))); fR = frame.intersection(PP(np.array([(1.703, .96), (3.2, 1.0), (3.2, 1.39), (1.703, 1.39)])))
door1 = d1.union(fF).difference(win); door2 = d2.union(fR).difference(win).difference(door1)
tl = P2(np.c_[np.linspace(-.6, 3.45, 260), zt(np.linspace(-.6, 3.45, 260))]); lcr = P2(np.c_[np.linspace(.62, 2.38, 90), np.linspace(.318, .345, 90)])
L_ = [P2(np.c_[np.linspace(-.6, 3.45, 260), zt(np.linspace(-.6, 3.45, 260)) + d]) for d in (-.022, -.011, 0, .010, .022)] + [lcr]
xl_ = np.linspace(.55, 2.6, 130); LD = [P2(np.c_[xl_, np.interp(xl_, [.62, 2.38], [.318, .345]) + d]) for d in (-.045, -.030, -.015, .012, .025, .045)] + [P2(np.c_[xl_, belt(xl_) - d]) for d in (.012, .024, .036, .05, .07)]; L_D = [*L_, *LD]
panel("door_f", "P", door1, "paint", lines=L_D); panel("door_r", "P", door2, "paint", lines=L_D)
# ---- glass of the doors, black B pillar and the divider of the small rear window
wb = lambda x, w: PP(np.array([(x - w, .96), (x + w, .96), (x + w * .8 - .02, 1.40), (x - w * .8 - .02, 1.40)]))
bp = wb(1.715, .048); qd = PP(np.array([(2.565, .98), (2.590, .98), (2.560, 1.32), (2.535, 1.32)]))
gl = win.buffer(-.011)
panel("pillar", "P", bp.intersection(win.buffer(-.004)), "gloss", gap=0, fold=.006, off=-.004); panel("div", "P", qd.intersection(win.buffer(-.004)), "gloss", gap=0, fold=.006, off=-.004)
panel("seal", "P", win.buffer(-.0015).difference(gl), "rubber", gap=0, fold=.004, off=-.0035)
for n, g in (("glass_f", gl.difference(bp).intersection(box(0, -2, 1.70, 2))), ("glass_r", gl.difference(bp).difference(qd).intersection(box(1.70, -2, 4, 2)))): panel(n, "P", g, "glass", gap=0, fold=0, off=-.0075, area=9e-4)
bl = dlo[(np.arange(len(dlo)) < 5000)]; lowr = LineString(dlo3[:, [0, 2]])
chrome = dlo3[(dlo3[:, 2] < np.interp(dlo3[:, 0], [.8, 2.93], [1.004, 1.060])) & (dlo3[:, 0] > .80)]; chrome = chrome[np.argsort(chrome[:, 0])]; strip("beltline", chrome, .011, "chrome", .004)
# ---- front: lamp, grille, bumper, bonnet
def H(pts): return np.array([(sf(y) if t == "f" else sx(y), z) for t, y, z in pts])
lamp = smooth(H([("f", .485, .604), ("f", .640, .628), ("f", .760, .592), ("s", -.660, .588), ("s", -.520, .640), ("s", -.400, .705), ("s", -.312, .752), ("s", -.44, .752), ("s", -.62, .748), ("f", .66, .728), ("f", .54, .700), ("f", .446, .672)]), .010, True, (0, 1, 3, 6, 9, 11))
Glamp = Polygon(lamp)
gri = smooth(H([("f", 0, .548), ("f", .24, .549), ("f", .338, .556), ("f", .408, .620), ("f", .430, .690), ("f", .412, .722), ("f", .25, .738), ("f", .125, .741), ("f", .060, .716), ("f", 0, .714)]), .010, False, (2, 4, 5, 7, 8)); Ggri = Polygon(np.r_[gri, [(0, .548)]])
fb = 2.0; seamB = np.array([(-.352, .47), (-.36, .56), (-.352, .640), (-.335, .722)])                       # bumper / wing behind the lamp
bon = np.array([(-.945, 0), (-.945, .2), (-.94, .36), (-.905, .47), (-.80, .62), (-.60, .735), (-.33, .790), (.0, .803), (.35, .805), (.60, .790), (.74, .765)])
bonE = smooth(bon, .012)
# upper edge of the nose = where the bonnet starts, in "R"
nose = lift("T", np.c_[np.interp(np.linspace(0, .74, 80), [0, .2, .36, .47, .62, .74], [-.868, -.862, -.842, -.812, -.72, -.565]), np.linspace(0, .74, 80)])
nR = flat("R", nose); 
wing_in = np.array([(-.565, .74), (-.42, .782), (-.2, .806), (.1, .818), (.40, .818), (.62, .806), (.735, .790)]); wI = lift("T", smooth(wing_in))
bz = lambda s: np.interp(s, nR[:, 0], nR[:, 1])
# nose sheet (bumper with everything above it up to the bonnet)
sA = sx(-.352); btm = H([("f", 0, .175)])[0, 1]
seam = side(smooth(seamB)); seR = flat("R", seam); archF = flat("R", side(AF[(AF[:, 0] < -.30) & (AF[:, 1] > LOW) & (AF[:, 1] < .47)])); archF = archF[np.argsort(archF[:, 1])]
bump = Polygon(np.r_[[(0, .180)], [(s, .180) for s in np.linspace(.05, archF[0, 0] - .03, 60)], archF, seR, [(sx(-.44), .745)], nR[::-1]]).buffer(0)
low = smooth(H([("f", 0, .262), ("f", .43, .262), ("f", .565, .312), ("f", .565, .402), ("f", .40, .418), ("f", 0, .420)]), .010, False, (1, 2, 3)); Glow = Polygon(np.r_[low, [(0, .262)]])
fog = smooth(H([("f", .566, .312), ("f", .70, .322), ("s", -.66, .332), ("s", -.560, .352), ("s", -.545, .366), ("s", -.62, .392), ("f", .72, .404), ("f", .566, .402)]), .010, True, (0, 3, 4, 7)); Gfog = Polygon(fog)
Bm = bump.difference(Glamp.buffer(.0)).difference(Ggri.buffer(.012)).difference(Glow).difference(Gfog)
half = box(0, -1, 9, 3)
panel("bumper_f", "R", Bm.intersection(box(-.0, 0, 9, 2)), "paint", gap=.0018, fold=.03, lines=[np.c_[np.linspace(0, 1.05, 90), np.full(90, z)] for z in (.205, .455, .475, .492)])
panel("lens_f", "R", Glamp, "lens", gap=.0025, fold=.03, area=5e-4)
cr = np.r_[gri]; strip("grille_frame", ring(np.c_[np.maximum(cr[:, 0], .0), cr[:, 1]]), .015, "chrome", .009)
# grille: deep black box and upright slats
def recess(name, k, pg, dep, mat, area=8e-4): panel(name, k, pg, mat, gap=0, fold=0, off=-dep, area=area)
recess("grille_back", "R", Ggri.buffer(.01).intersection(half), .055, "black"); recess("low_back", "R", Glow.buffer(.01).intersection(half), .06, "black"); recess("fog_back", "R", Gfog.buffer(.004), .035, "black")
for i in range(19):
    y = .0115 + i * .0225
    if y > .43: break
    zz_ = np.linspace(.545, .75, 26); q = np.array([(sf(y), z) for z in zz_ if Ggri.buffer(-.004).contains(Point(sf(y), z))])
    if len(q) < 3: continue
    a = ring(q); w = .0042; G = np.array([a + [d, yy, 0] for d, yy in [(.045, -w), (.004, -w), (-.001, -w * .5), (-.001, w * .5), (.004, w), (.045, w)]]); surf("slat", G, "gloss" if i else "gloss", flip=False)
for z in (.292, .326, .360, .392):
    ys = np.linspace(0, .55, 46); q = np.array([(sf(y), z) for y in ys if Glow.contains(Point(sf(y) + 1e-4, z))]); a = ring(q); G = np.array([a + [d, 0, h] for d, h in [(.05, -.005), (.010, -.005), (.006, 0), (.010, .005), (.05, .005)]]); surf("lowbar", G, "gloss")
a = ring(smooth(H([("f", .580, .330), ("f", .70, .338), ("s", -.65, .347), ("s", -.575, .360)]), .01)); strip("fogbar", a, .008, "chrome", .006); fl = Polygon(smooth(H([("f", .655, .345), ("f", .75, .352), ("s", -.655, .357), ("s", -.625, .372), ("s", -.66, .384), ("f", .75, .392), ("f", .655, .390)]), .008, True, (0, 3, 6))).buffer(0); panel("foglens", "R", fl, "lens", gap=0, fold=.02, off=-.008)
for y in (.585, .610, .635):
    a = ring(np.array([(sf(y + .012 * k), .335 + .06 * k) for k in np.linspace(0, 1, 8)])); surf("finlet", np.array([a + [d, w, 0] for d, w in ((.03, -.004), (-.002, -.004), (-.002, .004), (.03, .004))]), "gloss")
recess("fogrefl", "R", fl, .026, "led_off")
# inside of the lamp
N0 = lambda p: grad(p)
def tube(name, a, r, mat, mirror=True, m=10):
    a = np.asarray(a, float); t = np.gradient(a, axis=0); t /= np.linalg.norm(t, axis=1)[:, None]; u = np.cross(t, [0, 0, 1.]); u /= np.linalg.norm(u, axis=1)[:, None]; w = np.cross(t, u); an = np.linspace(0, 2 * math.pi, m, endpoint=False); surf(name, a[:, None] + r * (np.cos(an)[None, :, None] * u[:, None] + np.sin(an)[None, :, None] * w[:, None]), mat, mirror, wrap=(False, True), flip=True)
panel("lamp_back", "R", Glamp.buffer(.004), "dark", gap=0, fold=0, off=-.075, area=6e-4)
ll = np.array(Glamp.buffer(-.012).exterior.coords); 
def inl(a, b, d): q = np.array([p for p in dens(np.array([a, b]), .008) if Glamp.buffer(-.006).contains(Point(p))]); return ring(q) - N0(ring(q)) * d
drl = smooth(H([("f", .505, .622), ("f", .640, .646), ("f", .750, .612), ("s", -.660, .608), ("s", -.52, .658), ("s", -.38, .725)]), .01); a = ring(drl); tube("drl", a - N0(a) * .026, .0055, "led"); 
drl2 = smooth(H([("f", .475, .672), ("f", .56, .694), ("f", .68, .718), ("s", -.60, .736), ("s", -.44, .741)]), .01); a = ring(drl2); tube("lamp_line", a - N0(a) * .03, .004, "chrome")
def disc(name, c, n, r, mat, depth=.0, mirror=True, dome=0., m=40, rings=8):
    n = np.asarray(n, float); n /= np.linalg.norm(n); u = np.cross(n, [0, 0, 1.]); u /= np.linalg.norm(u); w = np.cross(n, u); q = np.linspace(0, 1, rings); an = np.linspace(0, 2 * math.pi, m, endpoint=False)
    G = np.array([[c + r * k * (math.cos(b) * u + math.sin(b) * w) + n * dome * math.sqrt(max(0, 1 - k * k)) for b in an] for k in np.maximum(q, 1e-4)]); surf(name, G, mat, mirror, flip=True, wrap=(False, True))
for y, r, z in ((.715, .040, .672), (.590, .030, .668)):
    p = ring(np.array([(sf(y), z)]))[0]; c = p + [.055, -.0, 0]; nn = np.array([-1, .10, 0]); disc("eye", c + nn * .012, nn, r * .86, "projector", dome=.020)
    an = np.linspace(0, 2 * math.pi, 40, endpoint=False); G = np.array([[c + np.array([dx, rr * math.cos(b), rr * math.sin(b)]) for b in an] for dx, rr in [(.03, r * .9), (-.012, r * .92), (-.020, r), (-.014, r * 1.12), (.03, r * 1.2)]]); surf("eye_ring", G, "chrome", wrap=(False, True))
# ---- bonnet and wings
fl_ = lift("T", smooth(np.array([(-.868, 0)]) if 0 else np.c_[np.interp(np.linspace(0, .74, 12), [0, .2, .36, .47, .62, .74], [-.868, -.862, -.842, -.812, -.72, -.565]), np.linspace(0, .74, 12)]))
cowl = np.array([(.735, .790), (.700, .70), (.640, .50), (.605, .25), (.595, 0)])
bonnet = Polygon(np.r_[flat("T", nose), smooth(wing_in)[1:], smooth(cowl)[1:]]).buffer(0); cre = np.c_[np.linspace(-.80, .62, 60), .40 + .20 * np.clip((np.linspace(-.80, .62, 60) + .80) / 1.45, 0, 1)]
panel("bonnet", "T", bonnet, "paint", gap=.0024, lines=[cre])
wt = wI; wing = Polygon(np.r_[flat("P", wt), flat("P", side(np.array([(.745, .952)]))), flat("P", side(smooth(D1)))[::-1], flat("P", side(np.array([(.575, .262), (.44, .262)]))), P2(AF[(AF[:, 0] > -.352) & (AF[:, 1] > .262)][::-1]), flat("P", seam)[2:], flat("P", side(np.array([(-.330, .748)])))]).buffer(0)
if wing.geom_type != "Polygon": wing = max(wing.geoms, key=lambda g: g.area)
wing = wing.difference(Polygon(flat("P", ring(lamp))).buffer(0)); panel("wing", "P", wing, "paint", lines=L_)
# ---- sill
sill = PP(np.array([(.30, LOW), (2.56, LOW), (2.56, .262), (.30, .262)])).difference(PP(AF)).difference(PP(AR)); panel("sill", "P", sill, "paint", gap=.001, fold=.03)
# ---- roof frame, windscreen, roof glass, rear screen, tailgate, rear wing
ws = smooth(np.array([(.640, 0), (.652, .25), (.700, .50), (.768, .672), (.795, .735), (.95, .712), (1.15, .680), (1.36, .640), (1.412, .615), (1.392, .35), (1.380, 0)]), .012, False, (4, 8)); fr3 = side(FR); up_ = (FR[:, 0] > .86) & (FR[:, 0] < 1.40) & (FR[:, 1] > np.interp(FR[:, 0], [.8, 1.4], [1.02, 1.25])); q_ = fr3[up_]; q_ = q_[np.argsort(q_[:, 0])]
aP = np.c_[q_[:, 0] - .012, np.abs(q_[:, 1]) - np.interp(q_[:, 0], [.86, 1.0, 1.40], [.040, .046, .050])][::4]                 # the pillar is the same width all the way
ws = np.r_[smooth(np.array([(.640, 0), (.652, .25), (.700, .50), (.768, .672), (aP[0][0] - .035, aP[0][1] + .012)])), smooth(aP), smooth(np.array([(1.408, aP[-1][1] - .03), (1.392, .35), (1.380, 0)]))]; Gws = Polygon(np.r_[ws, [(1.38, 0), (.64, 0)]]).buffer(0)
rs = smooth(np.array([(2.765, 0), (2.775, .30), (2.800, .535), (2.840, .575), (3.05, .607), (3.28, .632), (3.42, .636), (3.475, .595), (3.505, .35), (3.512, 0)]), .012, False); Grs = Polygon(np.r_[rs, [(3.512, 0), (2.765, 0)]])
pano = Polygon([(1.400, 0), (1.412, .35), (1.435, .585), (1.50, .588), (2.42, .545), (2.44, .50), (2.44, 0)])
hatch = smooth(np.array([(2.735, 0), (2.745, .30), (2.770, .55), (2.830, .616), (3.05, .650), (3.30, .682), (3.50, .708), (3.66, .727), (3.80, .73)]), .012)                     # its side line from above
R_T = 9
for n, g, m in (("windscreen", Gws, "glass"), ("rearglass", Grs, "glassd")):
    panel(n, "T", g.buffer(-.030), m, gap=0, fold=0, off=-.002, area=9e-4); panel(n + "_frit", "T", g.difference(g.buffer(-.0305)), "gloss", gap=.0015, fold=.006, off=-.002)
panel("pano", "T", pano, "gloss", gap=.002, fold=.008, off=-.001, area=6e-4)
hT = np.r_[hatch]; hx = Polygon(np.r_[hatch, [(3.80, 0), (2.735, 0)]])
ro = Polygon([(1.36, 0), (1.39, .38), (1.415, .60), (1.6, .60), (2.7, .60), (2.80, .60), (2.735, .2), (2.735, 0)])
# everything between the doors and the glass, in one drawing "P"
gP = lambda pts, k="T": Polygon(flat("P", lift(k, dens(np.asarray(pts), .012, True)))).buffer(0)
xm = np.linspace(.56, 3.66, 240)
topE = np.array([(x, RR * math.pi / 2 - .0) for x in xm]); 
qw_low = side(smooth(D3)); 
wrapT = lambda g: Polygon(flat("P", lift("T", arr(g.exterior)))).buffer(0)
bodyP = Polygon(np.r_[[(.60, 1.30)], [(3.45, 1.30)], P2(np.array([(3.45, .90), (3.45, .80), (3.45, .62), (3.28, .62)]))[:0], P2(np.array([(3.42, .93), (3.42, .60), (3.33, .50)])), P2(AR[(AR[:, 1] > .262) & (AR[:, 0] < 3.23)][::-1]), P2(np.array([(2.46, .262), (2.395, .262)])), flat("P", side(smooth(D3))), P2(np.array([(1.7, .97), (.745, .952)])), flat("P", wI[-1:])]).buffer(0)
hatchP = wrapT(hx); W_ = bodyP.difference(door1).difference(door2).difference(win).difference(frame).difference(wrapT(Gws).union(wrapT(pano))).difference(wrapT(bonnet)).difference(wing)
cut = Polygon(np.r_[flat("P", lift("T", hatch)), [(3.80, 1.335), (2.70, 1.335)]]).buffer(0)
W_ = W_.difference(cut).difference(PP(AR)).buffer(-.0004).buffer(.0004)
W_ = unary_union([g for g in getattr(W_, "geoms", [W_]) if g.area > .004])
# rear quarter in "R" beyond x = 3.30, so that the round corner is drawn well
XQ = 3.30; panel("frame", "P", W_.intersection(box(0, -3, XQ, 3)), "paint", gap=.0018, lines=L_)
zq = lambda s: 0
hs = lift("T", hatch); hR = flat("R", hs); hR = hR[hs[:, 0] > XQ - .03]
tail = smooth(H([("s", 3.395, .895), ("s", 3.42, .945), ("s", 3.55, .972)]) if 0 else np.r_[H([("s", 3.400, .800), ("s", 3.392, .87), ("s", 3.420, .945), ("s", 3.56, .966)]), [(sr(.70), .966), (sr(.56), .950), (sr(.43), .915), (sr(.375), .893), (sr(.45), .862), (sr(.60), .806), (sr(.72), .788)], H([("s", 3.62, .786)])], .010, True, (2, 7)); Gtail = Polygon(tail).buffer(0)
bsT = np.r_[flat("R", side(np.array([(3.12, .60)]))), flat("R", side(np.array([(3.30, .640)]))), H([("s", 3.45, .690)]), [(sx(3.62), .690), (sr(.70), .672), (sr(.5), .662), (sr(.25), .660), (LS, .660)]]       # upper edge of the rear bumper
arR = flat("R", side(AR[(AR[:, 0] > WB + .30) & (AR[:, 1] > LOW)])); arR = arR[np.argsort(arR[:, 1])]; arR = arR[arR[:, 1] < .60]
bumpR = Polygon(np.r_[arR[::-1], [(s, .20) for s in np.linspace(arR[0, 0] + .02, LS, 60)], bsT[::-1][:-1]]).buffer(0)
rflo = smooth(np.r_[[(sr(.80), .432), (sr(.70), .424), (sr(.52), .420), (sr(.40), .424), (sr(.42), .452), (sr(.56), .458), (sr(.72), .466), (sr(.80), .474)]], .01, True, (0, 3, 4, 7)); Grf = Polygon(rflo).buffer(0)
dif = np.array([(sr(.80), .204), (sr(.795), .262), (sr(.70), .300), (sr(.40), .306), (LS, .306), (LS, .19)]); Gdif = Polygon(dif).buffer(0)
exh = lambda: smooth(np.array([(sr(.70), .235), (sr(.55), .222), (sr(.40), .226), (sr(.395), .262), (sr(.55), .284), (sr(.71), .280)]), .01, True, (0, 2, 3, 5)); Gex = Polygon(exh()).buffer(0)
panel("bumper_r", "R", bumpR.difference(Grf).difference(Gdif), "paint", gap=.0018, fold=.03); panel("reflector", "R", Grf, "red", gap=.002, fold=.015, off=-.002); panel("diffuser", "R", Gdif.difference(Gex), "black", gap=.001, fold=.02); 
c = ring(exh()); strip("exhaust", c, .012, "chrome", .010, closed=True); recess("exhaust_in", "R", Gex.buffer(.004), .05, "black")
# quarter behind XQ
q_top = np.r_[hR]; qR = Polygon(np.r_[flat("R", side(np.c_[np.full(30, XQ), np.linspace(.640, 1.00, 30)])), [(q_top[0, 0], min(q_top[0, 1], 1.2))], q_top, [(sr(.735), .97), (sr(.725), .80), (sr(.715), .675)], bsT[1:5][::-1]]).buffer(0)
QT = Polygon(np.r_[flat("T", side(np.c_[np.full(8, XQ), np.linspace(.99, 1.05, 8)]))[:0], hatch[hatch[:, 0] > XQ], [(3.80, .80)], [(3.30, .95)]])
gate_s = sr(.725); QZ = lambda s: .985 + .078 * ss(gate_s - .16, gate_s, s)
qr = Polygon(np.r_[flat("R", side(np.c_[np.full(24, XQ), np.linspace(.632, .99, 24)])), list(zip(np.linspace(sx(XQ) + .02, gate_s, 40), QZ(np.linspace(sx(XQ) + .02, gate_s, 40)))), [(gate_s, .80), (gate_s + .004, .674)], bsT[1:5][::-1]]).buffer(0)
panel("quarter", "R", qr.difference(Gtail), "paint", gap=.0016, lines=[flat("R", side(np.c_[np.linspace(3.2, 3.6, 60), zt(np.linspace(3.2, 3.6, 60))]))])
# top of the quarter (from above): between z = .985 and the line of the tailgate
q985 = ring(np.c_[np.linspace(sx(XQ), gate_s, 60), QZ(np.linspace(sx(XQ), gate_s, 60))]); qt = Polygon(np.r_[q985[:, :2], hatch[hatch[:, 0] > XQ][::-1]]).buffer(0); panel("quarter_top", "T", qt, "paint", gap=.0008, fold=.004)
# tailgate: from above to the lip, then round the back
lipz = 1.066; gT = ring(np.c_[np.linspace(gate_s, LS, 60), np.full(60, lipz)]); gateT = Polygon(np.r_[hatch, gT[:, :2][:0], [(gT[0, 0], .725)], gT[:, :2], [(2.735, 0)]]).buffer(0).difference(Grs); panel("gate_top", "T", gateT, "paint", gap=.0012, fold=.006)
plate = Polygon([(sr(.300), .748), (LS, .748), (LS, .896), (sr(.300), .896), (sr(.325), .82)])
gR = Polygon(np.r_[[(gate_s, lipz)], [(LS, lipz)], [(LS, .660), (sr(.25), .660), (sr(.5), .662), (sr(.70), .672), (gate_s + .002, .674)]]).buffer(0); panel("gate", "R", gR.difference(Gtail).difference(plate), "paint", gap=.0012, fold=.02)
panel("plate_well", "R", plate, "paint", gap=0, fold=0, off=-.016); 
rbox("plate", np.array([3.946 - .056 - .006, 0, .824]), (.010, .520, .110), "plate", .003, rotm("y", -.05), mirror=False); rbox("plate_f", np.array([-.914, 0, .448]), (.008, .520, .110), "plate", .003, rotm("y", .02), mirror=False)
# rear lamps
Gt1 = Gtail.intersection(box(0, 0, gate_s - .002, 2)); Gt2 = Gtail.intersection(box(gate_s + .002, 0, LS, 2))
for n, g in (("tail_a", Gt1), ("tail_b", Gt2)): panel(n, "R", g, "redlens", gap=.002, fold=.03, area=5e-4); panel(n + "_back", "R", g.buffer(.002), "reddark", gap=0, fold=0, off=-.05)
for z0, z1, y1, mt in ((.932, .940, .50, "redled"), (.812, .822, .60, "redled")):
    q = np.r_[H([("s", 3.43, z0)]), [(sx(3.62), z0 + .004), (sr(.74), (z0 + z1) / 2), (sr(.60), z1), (sr(y1), z1 - .006)]]; q = np.array([p for p in smooth(q, .01) if Gtail.buffer(-.010).contains(Point(p)) and abs(p[0] - gate_s) > .008]); a = ring(q)
    k = [0, *np.where(np.linalg.norm(np.diff(a, axis=0), axis=1) > .02)[0] + 1, len(a)]
    for i, j in zip(k, k[1:]):
        if j - i > 3: tube("tail_led", a[i:j] - N0(a[i:j]) * .018, .006, mt)
q = np.array([(sx(3.425), z) for z in np.linspace(.825, .925, 16)]); a = ring(q); tube("tail_led", a - N0(a) * .018, .006, "redled")
wh = affinity.scale(Gt2, .62, .22, origin=(Gt2.centroid.x - .02, .885)); panel("reverse", "R", wh.intersection(Gt2.buffer(-.01)), "led_off", gap=0, fold=.01, off=-.022)
# ---- dark inside behind the gaps, wheel houses, floor
for n, g in (("under_side", PP(np.array([(-.30, .24), (3.45, .24), (3.45, .99), (.60, .94), (-.30, .74)])).difference(PP(arch(0, .40))).difference(PP(arch(WB, .40))).difference(win.buffer(.004))),): panel(n, "P", g, "black", gap=0, fold=0, off=-.019, area=6e-3)
panel("under_nose", "R", bump.intersection(box(-1, .215, 9, 2)).buffer(.002).difference(Glamp).difference(Ggri).difference(Glow).difference(Gfog).intersection(half), "black", gap=0, fold=0, off=-.034, area=4e-3); panel("under_tail", "R", bumpR.intersection(box(-1, .235, 9, 2)).difference(Gdif).union(gR).union(qr).difference(Gtail).difference(Gex).buffer(.003), "black", gap=0, fold=0, off=-.034, area=4e-3); panel("under_bonnet", "T", bonnet.buffer(.006), "black", gap=0, fold=0, off=-.020, area=6e-3)
panel("under_gate", "T", gateT.union(qt).buffer(.004).difference(Grs), "black", gap=0, fold=0, off=-.014, area=4e-3)
for cx in (0, WB):
    an = np.linspace(-.62, math.pi + .62, 40); ye = side(np.c_[cx - (RA + .001) * np.cos(an), ZW + (RA + .001) * np.sin(an)])[:, 1]
    surf("house", np.array([np.c_[cx - r * np.cos(an), np.minimum(ye - d, 9) if d < .2 else 0 * an + .50, ZW + r * np.sin(an)] for r, d in ((RA + .001, .012), (RA + .012, .03), (RA + .014, .1), (RA + .014, .3))]), "black", flip=True); disc("house_in", np.array([cx, .50, ZW]), (0, 1, 0), .40, "black")
rbox("floor", np.array([1.42, 0, .225]), (3.7, 1.20, .05), "black", .02, mirror=False)
# ---- cowl, wipers
panel("cowl", "T", Polygon(np.r_[smooth(cowl), [(.655, 0), (.665, .25), (.715, .50), (.79, .69)]]).buffer(0), "black", gap=.0, fold=0, off=-.012)
for y0, y1 in ((.60, -.02), (.02, -.58)):
    a = lift("T", np.c_[np.linspace(.735, .690, 20) + .05 * np.linspace(-1, 1, 20) ** 2 * 0, np.linspace(y0, y1, 20)]); a = np.c_[np.interp(np.abs(a[:, 1]), [0, .3, .6], [.700, .722, .790]), a[:, 1], a[:, 2]]; a = np.c_[a[:, :2], lift("T", np.c_[a[:, 0], np.abs(a[:, 1])])[:, 2] + .010]; tube("wiper", a, .006, "black", mirror=False); tube("wiper_arm", np.linspace(a[10] + [0, 0, .006], np.array([.655, a[10][1] + .25, 1.005]), 6), .007, "black", mirror=False)
# ---- handles, mirrors, aerial, badge of the firm
for x in (1.50, 2.475):
    z = zz(x) + .036; p = side(np.array([(x, z)]))[0]; n = grad(p[None])[0]; q = PP(smooth(np.array([(x - .10, z - .002), (x - .05, z - .026), (x + .05, z - .026), (x + .10, z), (x + .05, z + .024), (x - .05, z + .022)]), .008, True)); recess("bowl", "P", q, -.0006, "dark2")
    u = np.linspace(-1, 1, 24); a = np.c_[x + u * .108, 0 * u, z + .004 + 0 * u]; a = side(a[:, [0, 2]]); N = grad(a); a = a + N * (.024 * (1 - np.abs(u) ** 5) + .001)[:, None]; an = np.linspace(0, 2 * math.pi, 14, endpoint=False); G = a[:, None] + (np.cos(an)[None, :, None] * np.array([0, 0, .0125]) + np.sin(an)[None, :, None] * N[:, None] * .0075) * (1 - .55 * np.abs(u) ** 6)[:, None, None]; surf("handle", G, "paint", flip=False, wrap=(False, True))
    tube("handle_line", a + N * .0078, .0016, "chrome", m=6)
M0 = np.array([.845, .985, 1.035]); th = np.linspace(0, math.pi, 26); ph = np.linspace(0, 2 * math.pi, 48, endpoint=False)
def mir(a, b, sc=1., cut=None):
    G = np.zeros((len(a), len(b), 3))
    for i, t in enumerate(a):
        for j, f in enumerate(b):
            c, s = math.cos(f), math.sin(f); r = math.sin(t) ** .42; q = np.array([-math.cos(t) * .105, np.sign(c) * abs(c) ** .60 * .118 * r, np.sign(s) * abs(s) ** .58 * .070 * r]) * sc; q[2] *= 1 - .26 * q[1] / .118; q[0] += .30 * (q[1]) * .5; G[i, j] = q
    G[..., 0] = np.minimum(G[..., 0], .042 + .15 * G[..., 1]); return G + M0
surf("mirror", mir(th, ph), "paint", flip=False, wrap=(False, True)); 
g = mir(np.array([math.pi * .60]), ph)[0]; c = g.mean(0); surf("mirror_glass", np.array([c + (g - c) * k + [.0015, 0, 0] for k in (1e-3, .4, .82)]), "mirror", flip=False, wrap=(False, True)); surf("mirror_rim", np.array([c + (g - c) * k + [.001, 0, 0] for k in (.82, .97)]), "black", wrap=(False, True))
tube("mirror_leg", np.array([(.83, .84, .975), (.84, .89, .985), (.85, .94, 1.0)]), .021, "gloss", m=14); a = mir(np.array([.62, .80]), np.linspace(-.9, 1.2, 14) * .5) ; surf("mirror_led", a + [-.0012, .001, 0], "lens")
fx = np.linspace(0, 1, 14); surf("fin", np.array([[(2.52 + .15 * u + .03 * h, w * .020 * (1 - h) * math.sin(math.pi * min(1, u * .9 + .08)) ** .7, 1.432 - .004 + .042 * h * math.sin(math.pi * min(1, u ** .8)) ** .6 - .012 * u) for u in fx] for h, w in [(0, 1), (.5, 1), (.9, 1), (1, 0), (.9, -1), (.5, -1), (0, -1)]]), "paint", mirror=False, flip=True)
T3 = [affinity.translate(affinity.scale(Polygon(q), 1, 1, origin=(0, 0)), 1.06, .655) for q in ([(-.030, 0), (.030, 0), (.024, .010), (-.024, .010)], [(-.021, .014), (.021, .014), (.015, .024), (-.015, .024)], [(-.012, .028), (.012, .028), (0, .050)])]
# ================================================================ inside
rbox("dash", np.array([.98, 0, .86]), (.42, 1.42, .20), "interior", .07, rotm("y", -.10), mirror=False); rbox("dash2", np.array([1.06, 0, .72]), (.30, 1.36, .22), "interior2", .05, mirror=False); rbox("console", np.array([1.50, 0, .50]), (.95, .24, .28), "interior", .04, mirror=False); rbox("screen", np.array([1.165, 0, .865]), (.012, .235, .135), "screen", .004, rotm("y", -.16), mirror=False); rbox("cluster", np.array([1.170, .37, .895]), (.02, .32, .10), "screen", .01, rotm("y", -.3), mirror=False); rbox("hood_c", np.array([1.13, .37, .955]), (.16, .38, .03), "interior", .014, mirror=False)
for y in (.37, -.37):
    rbox("seat", np.array([1.72, y, .52]), (.52, .50, .16), "seat", .06, rotm("y", -.10), mirror=False); rbox("back", np.array([2.05, y, .82]), (.13, .48, .60), "seat", .06, rotm("y", .30), mirror=False); rbox("head", np.array([2.165, y, 1.165]), (.09, .27, .17), "seat", .045, rotm("y", .22), mirror=False)
rbox("rseat", np.array([2.62, 0, .53]), (.50, 1.28, .16), "seat", .06, rotm("y", -.08), mirror=False); rbox("rback", np.array([2.95, 0, .80]), (.14, 1.26, .56), "seat", .06, rotm("y", .40), mirror=False)
for y in (-.42, 0, .42): rbox("rhead", np.array([3.07, y, 1.09]), (.08, .25, .13), "seat", .04, rotm("y", .3), mirror=False)
rbox("shelf", np.array([3.30, 0, .955]), (.44, 1.22, .02), "interior", .008, mirror=False); rbox("cabin_floor", np.array([1.95, 0, .33]), (2.5, 1.46, .05), "interior", .02, mirror=False); panel("doorcard", "P", PP(np.array([(.80, .36), (2.45, .36), (2.70, .80), (2.90, 1.02), (.82, .965)])), "interior", gap=0, fold=0, off=-.075, area=5e-3); panel("headlining", "T", Polygon([(1.42, 0), (1.45, .55), (2.74, .52), (2.74, 0)]), "lining", gap=0, fold=0, off=-.045, area=6e-3)
an = np.linspace(0, 2 * math.pi, 48, endpoint=False); R_ = rotm("y", -.42); C = np.array([1.36, .37, .83]); a = np.c_[0 * an, .182 * np.cos(an), .182 * np.sin(an)] @ R_.T + C; b = np.linspace(0, 2 * math.pi, 12, endpoint=False); u = (a - C) / .182; ax = R_ @ np.array([1, 0, 0]); surf("wheel_rim", a[:, None] + .0165 * (np.cos(b)[None, :, None] * u[:, None] + np.sin(b)[None, :, None] * ax), "leather", mirror=False, wrap=(True, True)); rbox("wheel_hub", C, (.05, .15, .11), "interior", .024, R_, mirror=False)
for q in (0, math.pi, -math.pi / 2): tube("spoke_s", np.array([C + R_ @ np.array([0, k * math.cos(q), k * math.sin(q)]) for k in (.05, .11, .175)]), .014, "interior", mirror=False)
rbox("mirror_in", np.array([1.335, 0, 1.285]), (.03, .24, .065), "black", .014, rotm("y", .2), mirror=False)
# ================================================================ wheel (its own part, middle in 0, outer side +y)
BODY = PARTS[:]; PARTS.clear(); SIDE_TXT = None
def lathe(name, prof, mat, m=96): an = np.linspace(0, 2 * math.pi, m, endpoint=False); surf(name, np.array([[(r * math.cos(b), y, r * math.sin(b)) for b in an] for r, y in prof]), mat, mirror=False, wrap=(False, True), flip=False)
TR, RM, HW = .335, .2415, .1175
def rp(P, n=6):                                                                                        # profile with round corners
    P = [np.array(p, float) for p in P]; o = [P[0]]
    for a, b, c in zip(P, P[1:], P[2:]):
        r = min(.010, np.linalg.norm(a - b) * .45, np.linalg.norm(c - b) * .45); u = b + (a - b) / np.linalg.norm(a - b) * r; w = b + (c - b) / np.linalg.norm(c - b) * r; o += [(1 - t) ** 2 * u + 2 * t * (1 - t) * b + t * t * w for t in np.linspace(0, 1, n)]
    return o + [P[-1]]
lathe("tyre", rp([(RM - .004, HW - .022), (RM + .012, HW - .006), (.285, HW), (.318, HW - .010), (TR - .003, HW - .030), (TR, HW - .050), (TR, HW - .072)])[::1], "tyre")
for y0, y1 in ((HW - .072, .032), (.020, -.020), (-.032, -HW + .072)): lathe("tread", [(TR, y0), (TR, y1)], "tyre")
for y in (HW - .076, .026, -.026, -HW + .068): lathe("groove", [(TR, y + .006), (TR - .007, y + .0045), (TR - .007, y - .0045), (TR, y - .006)], "tyre")
lathe("tyre_in", rp([(TR, -HW + .072), (TR, -HW + .050), (TR - .003, -HW + .030), (.30, -HW), (RM, -HW + .012)]), "tyre")
lathe("rim", rp([(RM - .001, HW - .021), (RM + .003, HW - .014), (RM - .006, HW - .010), (RM - .013, HW - .020), (RM - .016, HW - .055), (RM - .030, .0), (RM - .024, -HW + .03), (RM, -HW + .012)]), "rim"); lathe("well", [(RM - .030, 0), (.06, -.030)], "dark")
lathe("disc_b", [(.165, .022), (.075, .022)], "steel"); lathe("disc_e", [(.165, .022), (.165, .0)], "steel"); lathe("hub", rp([(.075, .022), (.072, .050), (.030, .052), (.0005, .052)]), "dark"); rbox("caliper", np.array([.125, .018, .035]), (.075, .07, .16), "dark", .015, mirror=False)
NS = 10                                                                                                 # turbine spokes: each split, one half polished, the other dark
for i in range(NS):
    R0 = rotm("y", 2 * math.pi * i / NS)
    for (sa, sb), mt, sink in (((-.115, .075), "polished", 0.), ((.075, .185), "rimdark", .010)):
        rr = np.linspace(.040, RM - .012, 22); G = []
        for w, dy in ((0., -.020), (0., -.003), (.06, 0.), (.94, 0.), (1., -.003), (1., -.020)):
            L = []
            for r in rr: k = (r - .04) / (RM - .052); tw = .34 * k ** 1.3; wd = 1.05 - .28 * k + .95 * max(0, k - .72) ** 1.5; m_ = (sa + sb) / 2; b_ = (m_ + (sa + (sb - sa) * w - m_)) * wd * (1 if r > .06 else 1) * min(1, .085 / r) * 1.75 + tw; y = HW - .036 - .020 * (1 - k) ** 2 * 0 + .014 * math.sin(math.pi * k) - sink + dy; L.append((r * math.cos(b_), y, r * math.sin(b_)))
            G.append(L)
        surf("spoke", np.array(G) @ R0.T, mt, mirror=False, flip=True)
lathe("cap", rp([(.062, HW - .052), (.060, HW - .032), (.034, HW - .028), (.0005, HW - .027)]), "rimdark"); 
for i in range(5): b = 2 * math.pi * (i + .5) / 5; disc("nut", np.array([.047 * math.cos(b), HW - .0295, .047 * math.sin(b)]), (0, 1, 0), .0075, "dark", mirror=False, m=6, rings=2)
WHEEL = PARTS[:]
pickle.dump((BODY, WHEEL), open("/tmp/superb_real.pkl", "wb"))
from collections import Counter
print("body tris", sum(len(p[3]) for p in BODY), "wheel", sum(len(p[3]) for p in WHEEL)); C_ = Counter()
for p in BODY: C_[p[0].replace("_r", "").replace("_e", "")] += len(p[3])
print(C_.most_common(16))
