"""python3 export.py e46|superb -> vehicles/moje/<name>_real.glb: nodes body, (soft), wheel_l, wheel_r; +Z forward, +X left; a surface for every material"""
import os, sys, json, struct, numpy as np, pickle
K = sys.argv[1]; E = K in ("e46", "gt"); sys.argv = ["scene"]; src = open(f"/home/claude/blend/scene_{K}.py" if E else "/home/claude/blend/scene.py").read(); exec(compile(src, "s", "exec")); WB = {"e46": 2.725, "gt": 2.720}.get(K, 2.841)
if E: B0 = BODY[:len(BODY) - len(SOFT)]; S0 = flip(SOFT) if SOFT else []
else: B0 = BODY; S0 = []
bpy.ops.wm.read_factory_settings(use_empty=True); D = {n: bpy.data.materials.new(n) for n in ("plate_t", "decal")}; words(D, bpy.context.scene); T = []
for o in bpy.data.objects:
    me = o.data; me.calc_loop_triangles(); v = np.array([x.co for x in me.vertices]); f = np.array([t.vertices for t in me.loop_triangles]); fn = np.array([t.normal for t in me.loop_triangles]); V = v[f.ravel()]; T.append(("txt", V, np.repeat(fn, 3, 0), np.arange(len(V)).reshape(-1, 3), me.materials[0].name))
def outward(L):
    """every part turned so that its front side is the one that can be seen (engines that draw only front sides)"""
    from mathutils.bvhtree import BVHTree; from mathutils import Vector as Ve
    V, F_, k = [], [], 0
    for p in L:
        if p[4] in G: continue
        V.append(p[1]); F_.append(p[3] + k); k += len(p[1])
    t = BVHTree.FromPolygons([tuple(x) for x in np.concatenate(V)], [tuple(int(y) for y in x) for x in np.concatenate(F_)]); rng = np.random.default_rng(1); o = []; turned = set()
    for nm, v, n, f, m in L:
        fn = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]); l = np.linalg.norm(fn, axis=1); q = rng.choice(np.where(l > 1e-9)[0], 40); fn = fn[q] / l[q, None]; c = v[f[q]].mean(1); e = [0, 0]
        for a_, b_ in zip(c, fn):
            for d in rng.normal(size=(8, 3)):
                d /= np.linalg.norm(d); d = d if d @ b_ > 0 else -d
                for i, sg in enumerate((1, -1)): e[i] += t.ray_cast(Ve(a_ + sg * b_ * .0015), Ve(d * sg))[0] is None
        if e[1] > e[0] + 12: turned.add(nm); n = -n; f = f[:, ::-1]
        o.append((nm, v, n, f, m))
    print("turned", sorted(turned)); return o
if os.environ.get("TO"): B0 = outward(B0 + S0); S0 = B0[len(B0) - len(S0):] if S0 else []; B0 = B0[:len(B0) - len(S0)] if S0 else B0; WHEEL = outward(WHEEL)
g = lambda p, c=True: np.c_[-p[:, 1], p[:, 2], (WB / 2 if c else 0) - p[:, 0]]
buf = bytearray(); acc = []; bv = []; mats_ = []; meshes = []; nodes = []
def put(a, tgt, ty, ct):
    while len(buf) % 4: buf.append(0)
    bv.append(dict(buffer=0, byteOffset=len(buf), byteLength=a.nbytes, target=tgt)); buf.extend(a.tobytes()); d = dict(bufferView=len(bv) - 1, componentType=ct, count=len(a), type=ty)
    if ty == "VEC3": d["min"] = a.min(0).tolist(); d["max"] = a.max(0).tolist()
    acc.append(d); return len(acc) - 1
def node(name, L, c=True):
    by = {}
    for p in L: by.setdefault(p[4], []).append(p)
    pr = []; tot = 0
    for m, Q_ in sorted(by.items()):
        v, n, f, k = [], [], [], 0
        for _, a, b, t, _m in Q_: v.append(a); n.append(b); f.append(t + k); k += len(a)
        v = g(np.concatenate(v), c).astype("f4"); n = g(np.concatenate(n), False).astype("f4"); f = np.concatenate(f); l = np.linalg.norm(n, axis=1); n[l < .5] = (0, 1, 0); n /= np.linalg.norm(n, axis=1)[:, None]
        ar = np.linalg.norm(np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]), axis=1); f = f[ar > 1e-10]; key = np.c_[np.round(v * 2e4), np.round(n * 200)].astype("i8"); u, ix, inv = np.unique(key, axis=0, return_index=True, return_inverse=True); v, n = v[ix], n[ix]; f = inv.ravel()[f]; f = f[(f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])]
        if m not in mats_: mats_.append(m)
        tot += len(f); pr.append(dict(attributes=dict(POSITION=put(v, 34962, "VEC3", 5126), NORMAL=put(n, 34962, "VEC3", 5126)), indices=put(f.astype("u4").ravel(), 34963, "SCALAR", 5125), material=mats_.index(m)))
    meshes.append(dict(name=name, primitives=pr)); nodes.append(dict(name=name, mesh=len(meshes) - 1)); print(name, tot, len(pr))
node("body", B0); node("txt", T)
if S0: node("soft", S0)
W = [(a, v * [1, -1, 1], n * [1, -1, 1], f[:, ::-1], m) for a, v, n, f, m in WHEEL]
node("wheel_l", W, False); node("wheel_r", [(a, v * [-1, -1, 1], n * [-1, -1, 1], f, m) for a, v, n, f, m in W], False)
while len(buf) % 4: buf.append(0)
j = json.dumps(dict(asset=dict(version="2.0"), scene=0, scenes=[dict(nodes=list(range(len(nodes))))], nodes=nodes, meshes=meshes, materials=[dict(name=m) for m in mats_], accessors=acc, bufferViews=bv, buffers=[dict(byteLength=len(buf))])).encode(); j += b" " * (-len(j) % 4)
o = (os.environ.get("TO") or "/home/claude/praha1946/vehicles/moje/") + f"{K}_real.glb"; open(o, "wb").write(struct.pack("<III", 0x46546C67, 2, 28 + len(j) + len(buf)) + struct.pack("<II", len(j), 0x4E4F534A) + j + struct.pack("<II", len(buf), 0x004E4942) + buf); print(o, len(buf) // 1024, "kB", sorted(mats_))
