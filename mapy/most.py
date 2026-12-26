# The road bridge over the Sázava in Jelenova, after the orthophoto, the height model and Mapillary street pictures (only looked at):
# flat concrete deck 13 m wide, three spans on two piers, dark iron railings, round historic lamps with flower baskets, signposts. exec'd in build_namesti.py
def most():
    Q = lambda t, o, h=0.: (*mo_p(t, o)[:1], float(MO_Y(t)) + h, mo_p(t, o)[1]); T0, T1, W, R = MO_T0, MO_T1, MO_W, 3.75
    CON, COND, WALK, IRON = (.78, .76, .71), (.62, .60, .56), (.80, .79, .76), (.17, .19, .23); yaw = math.atan2(-MO_D[1], MO_D[0]); D3, N3 = (MO_D[0], 0, MO_D[1]), lambda sg: (MO_N[0] * sg, 0, MO_N[1] * sg)
    strip = lambda o0, o1: Polygon([mo_p(T0, o0), mo_p(T1, o0), mo_p(T1, o1), mo_p(T0, o1)])
    surface(strip(-R, R), 0, (.46, .46, .50), ASPHALT, F=MO_F, cell=16)
    def quad(a, b, c, d, col, n, coll=False):
        g.quad(a, b, c, d, col, n=n)
        if coll: g.c.setdefault(ckey(a[0], a[2]), bp.Mesh()).quad(a, b, c, d, (0, 0, 0, 1), normal=np.array(n, float))
    K = list(np.arange(T0, T1, 5.0)) + [T1]
    for sg in (1, -1):
        surface(strip(sg * R, sg * W), .14, WALK, PLAIN, F=MO_F, cell=16)
        for a, b in zip(K, K[1:]):
            quad(Q(a, sg * R), Q(b, sg * R), Q(b, sg * R, .14), Q(a, sg * R, .14), KERB, N3(-sg)); g.c.setdefault(ckey(*mo_p(a, sg * R)), bp.Mesh()).quad(Q(a, sg * (R - .25), -.01), Q(b, sg * (R - .25), -.01), Q(b, sg * R, .14), Q(a, sg * R, .14), (0, 0, 0, 1), normal=np.array([0., 1, 0]))
            quad(Q(a, sg * W, -.55), Q(b, sg * W, -.55), Q(b, sg * W, .16), Q(a, sg * W, .16), CON, N3(sg))                              # edge beam, girder set back in the shade
            quad(Q(a, sg * (W - 1.1), -1.55), Q(b, sg * (W - 1.1), -1.55), Q(b, sg * (W - 1.1), -.5), Q(a, sg * (W - 1.1), -.5), COND, N3(sg))
            quad(Q(a, sg * W, -.55), Q(b, sg * W, -.55), Q(b, sg * (W - 1.1), -.55), Q(a, sg * (W - 1.1), -.55), shade(COND, .8), (0, -1, 0))
            for v in (1, -1): g.c.setdefault(ckey(*mo_p(a, sg * W)), bp.Mesh()).quad(Q(a, sg * (W - .2), -.3), Q(b, sg * (W - .2), -.3), Q(b, sg * (W - .2), 1.5), Q(a, sg * (W - .2), 1.5), (0, 0, 0, 1), normal=np.array(N3(sg * v), float))
    for a, b in zip(K, K[1:]): quad(Q(a, -(W - 1.1), -1.55), Q(b, -(W - 1.1), -1.55), Q(b, W - 1.1, -1.55), Q(a, W - 1.1, -1.55), shade(COND, .75), (0, -1, 0))
    bar = lambda t0, t1, o, h, th, w=.05: bx(((Q(t0, o)[0] + Q(t1, o)[0]) / 2, (Q(t0, o, h)[1] + Q(t1, o, h)[1]) / 2, (Q(t0, o)[2] + Q(t1, o)[2]) / 2), (t1 - t0 + .02, th, w), IRON, yaw)
    for sg in (1, -1):                                             # iron railings: posts with caps, close vertical bars
        o = sg * (W - .2); n_ = int(round((T1 - T0 + 9) / 2.2)); P_ = np.linspace(T0 - 4.5, T1 + 4.5, n_ + 1)
        for a, b in zip(P_, P_[1:]):
            for h_, th in ((.30, .05), (1.08, .05), (1.22, .07)): bar(a, b, o, h_, th)
            for u in np.linspace(a, b, 11)[1:-1]: q = Q(u, o, .69); bx(q, (.028, .80, .028), IRON, yaw)
        for u in P_: q = Q(u, o, .70); bx(q, (.12, 1.22, .12), IRON, yaw); bx((q[0], q[1] + .64, q[2]), (.17, .07, .17), IRON, yaw)
    for t_, wall in ((T0 - .2, 1), (T1 + .2, -1)):                 # abutments
        for sg in (1, -1): q = Q(t_ - wall * 1.6, sg * (W - .1), -2.6); bx(q, (4.2, 5.4, .45), CON, yaw)
        q = Q(t_, 0, -3.3); bx(q, (.7, 5.2, 2 * W - .6), COND, yaw)
    for t_ in (T0 + 11.5, T0 + 36.5):                              # two piers with round noses
        yb = -6.5; y = float(MO_Y(t_)); q = mo_p(t_); bx((q[0], y - 1.55 + yb / 2 + .5, q[1]), (1.3, -yb - .2, 2 * W - 3.6), CON, yaw); bx((q[0], y - 1.72, q[1]), (1.8, .4, 2 * W - 2.2), COND, yaw)
        for sg in (1, -1): c = mo_p(t_, sg * (W - 1.8)); lathe((c[0], y + yb - 1.0, c[1]), [(.65, 0), (.65, -yb - .75)], CON, 12); lathe((c[0], y + yb - 1.0, c[1]), [(1.1, 0), (1.1, 1.9)], COND, 12)
    def lantern(t_, o, sg):                                        # historic lamp: a hook with a round glass, baskets of flowers
        x, y, z = Q(t_, o, .14); lathe((x, y, z), [(.16, 0), (.16, .5), (.08, .62), (.055, 4.6), (.09, 4.65), (0, 4.75)], IRON, 8); c = np.array(MO_N) * -sg
        A_ = [(x + c[0] * (.55 - .55 * math.cos(u)), y + 4.6 + .55 * math.sin(u), z + c[1] * (.55 - .55 * math.cos(u))) for u in np.linspace(0, math.pi, 7)]
        for a, b in zip(A_, A_[1:]): m = [(a[i] + b[i]) / 2 for i in range(3)]; bx(m, (.07, max(.07, abs(a[1] - b[1]) + .05), max(.07, math.hypot(a[0] - b[0], a[2] - b[2]) + .05)), IRON, math.atan2(MO_N[0], MO_N[1]))
        e = A_[-1]; lathe((e[0], e[1] - .28, e[2]), [(.08, .30), (.30, .16), (.34, .04)], IRON, 12); blob((e[0], e[1] - .33, e[2]), (.25, .22, .25), (.98, .95, .80), .0)
        for s_ in (1, -1):
            f = (x + MO_D[0] * .38 * s_, y + 2.75, z + MO_D[1] * .38 * s_); bx((x + MO_D[0] * .2 * s_, y + 3.05, z + MO_D[1] * .2 * s_), (.4, .04, .04), IRON, yaw); blob(f, (.32, .22, .32), (.30, .54, .27))
            for u in range(5): blob((f[0] + .26 * math.cos(u * 1.26), f[1] + .04 + .08 * (u % 2), f[2] + .26 * math.sin(u * 1.26)), .09, [(.92, .30, .48), (.98, .60, .72), (.80, .26, .62)][u % 3])
    for k_, t_ in enumerate(np.arange(4, 63, 14.5)):
        lantern(t_, W - .75, 1); lantern(t_ + 7.2, -(W - .75), -1) if t_ + 7.2 < T1 else None
    x, y, z = Q(T1 - 5, W - .7, .14); lathe((x, y, z), [(.06, 0), (.06, 3.9), (0, 3.95)], (.70, .71, .73), 8)        # signposts at the town end
    for v, tx, c_ in ((3.6, "HAVLÍČKŮV BROD", (.14, .30, .70)), (3.1, "HUMPOLEC  15", (.14, .30, .70)), (2.6, "NÁMĚSTÍ", (.92, .48, .14))):
        f = Face((x - MO_N[0] * 1.1 - MO_D[0] * .1, z - MO_N[1] * 1.1 - MO_D[1] * .1), (x + MO_N[0] * 1.1 - MO_D[0] * .1, z + MO_N[1] * 1.1 - MO_D[1] * .1), y, (x + MO_D[0] * 5, z + MO_D[1] * 5)); f.box(0, v, 2.2, v + .42, c_, .03, -.03); sign(f, 1.1, v + .21, tx, WHITE, .22, o=.06)
    print("bridge", [round(float(MO_Y(t)), 2) for t in (0, 30, 64)], "ground", [round(float(samp(FL, *mo_p(t))), 2) for t in (-8, 0, 1, 10, 30, 50, 63.5, 66, 72)], "water", round(float(samp(FW, *mo_p(30))), 2))
most()
