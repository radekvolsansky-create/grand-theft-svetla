"""python3 toon.py e46|superb: the same cars for the cartoon look: few triangles, one mesh, colours in the vertices (as tools/make_my_cars.py)"""
import sys, pickle, re, numpy as np
sys.path.insert(0, "/home/claude/praha1946/tools"); import json, struct, make_my_cars as mk
K = sys.argv[1]; E = K == "e46"; GT = K == "gt"; d = pickle.load(open(f"/tmp/{K}_real.pkl", "rb")); WB, TR, RR, Z = {"e46": (2.725, .762, .318, 0), "gt": (2.720, .795, .343, .095)}.get(K, (2.841, .795, .335, .065))
PA = (.09, .15, .36) if E else (.86, .10, .13) if GT else (.96, .96, .95)
C = {"paint": PA, "stripe": (.97, .97, .96), "gloss": mk.BLACK, "rubber": mk.INK, "black": mk.INK, "dark": (.15, .15, .17), "dark2": (.86, .87, .88), "chrome": (.86, .88, .91), "polished": (.86, .88, .91), "satin": (.72, .74, .77), "rimdark": (.42, .43, .48), "rim": (.66, .68, .72), "steel": (.16, .16, .18), "tyre": mk.RUBBER, "led": (1, 1, .97), "redled": (.95, .12, .10), "led_off": (.90, .92, .95), "projector": (.35, .45, .58), "reddark": (.55, .05, .06), "red": (.86, .10, .10), "amber": (1, .60, .12), "indic": (.92, .94, .96), "lampgrey": (.62, .66, .72), "halo": (.95, .96, .98), "interior": (.17, .17, .20), "interior2": (.42, .40, .38), "seat": (.24, .24, .28), "lining": (.7, .69, .66), "leather": (.13, .13, .15), "fabric": (.13, .13, .15), "screen": (.17, .26, .36), "mirror": mk.SHINE, "plate": (.95, .95, .93), "decal": mk.INK, "glass": mk.GLASS, "glassd": (.13, .20, .29), "redlens": (.86, .10, .10), "lens": (.92, .94, .96), "lens2": (.8, .82, .85)}
if GT: C["rim"] = (.78, .80, .83)
DROP = r"under_|floor|_rib|_back|spoke_s|wiper_arm|seat_c|back_c|post|groove|tread|well|disc_e|nut|soft_in|lining|vent|ind_rib|dials|radio|bowl|headlin|fin_l|ws_inner" + ("" if E else "|dash|console|seat|^back|head$|rback|rhead|wheel_rim|wheel_hub|doorcard|lever|binnacle|cabin|visor|mirror_in|_in$|pillar")
def pick(L, keep=lambda n: True, wheel=False):
    v, n, c = [], [], []
    for nm, a, b, f, m in L:
        b0 = re.sub(r"(_e)?(_r)?$", "", nm)
        if not keep(nm): continue
        if m == "lens" and not nm.startswith("tail"):
            if nm.startswith(("lens_f", "side_lamp")) is False: pass
            if nm.startswith("lens_f") or nm.startswith("lens"): continue
        if re.search(DROP, nm) and not nm.startswith(("under_nose", "under_tail", "lamp_back", "grille_in", "low_in", "fog_in", "vent_in")): continue
        v.append(a[f].reshape(-1, 3)); n.append(b[f].reshape(-1, 3)); c.append(np.tile([max(0, x) ** 2.2 for x in C[m]] + [1.], (f.size, 1)))
    return [np.concatenate(x) for x in (v, n, c)]
class N:
    def __init__(s, a, side=0):
        v, n, c = a
        if side == 0: s.a = [np.c_[v[:, 1], v[:, 2], WB / 2 - v[:, 0] + Z], np.c_[n[:, 1], n[:, 2], -n[:, 0]], c]
        else: s.a = [np.c_[v[:, 1] * side, v[:, 2], v[:, 0] * -1], np.c_[n[:, 1] * side, n[:, 2], -n[:, 0]], c]
        g = np.cross(s.a[0][1::3] - s.a[0][::3], s.a[0][2::3] - s.a[0][::3]); ok = np.linalg.norm(g, axis=1) > 1e-9; bad = (g * s.a[1][::3]).sum(1) < 0
        for i in range(3): t = s.a[i].reshape(-1, 3, s.a[i].shape[1]).copy(); t[bad] = t[bad][:, ::-1]; s.a[i] = t[ok].reshape(-1, s.a[i].shape[1])
    def arrays(s): return s.a
B, W = d[0], d[1]; ws = lambda n: n.startswith("windscreen")
nodes = [("body", (0, 0, 0), N(pick(B, (lambda n: not ws(n)) if E else (lambda n: True))))]
if E: nodes += [("screen", (0, 0, 0), N(pick(B, ws))), ("soft", (0, 0, 0), N(pick(d[2])))]
for a, z in (("f", WB / 2 + Z), ("r", -WB / 2 + Z)):
    for b, sg in (("l", 1), ("r", -1)): nodes.append(("wheel_" + a + b, (sg * TR, RR, z), N(pick(W), sg)))
o = sys.argv[2] if len(sys.argv) > 2 else f"/tmp/{K}.glb"; mk.glb(o, nodes); print(o, [(n, len(m.a[0]) // 3) for n, _, m in nodes])
