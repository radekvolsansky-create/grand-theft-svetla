import bpy, pickle, numpy as np, math, sys
from mathutils import Vector, Matrix
BODY, WHEEL = pickle.load(open("/tmp/superb_real.pkl", "rb"))
flip = lambda L: [(a, v * [1, -1, 1], n * [1, -1, 1], f[:, ::-1], m) for a, v, n, f, m in L]
BODY = flip(BODY)
M = {  # base colour (linear), metallic, roughness, coat, emission, alpha-ish transmission
 "paint": ((.80, .81, .82), 0, .32, 1.0), "gloss": ((.006, .006, .007), 0, .06, 1.0), "rubber": ((.010, .010, .010), 0, .7), "black": ((.012, .012, .013), 0, .62), "dark": ((.018, .018, .020), .3, .45), "dark2": ((.62, .63, .64), 0, .35, 1.),
 "chrome": ((.80, .81, .82), 1, .12), "polished": ((.72, .73, .75), 1, .22), "rimdark": ((.070, .072, .078), .8, .32), "rim": ((.30, .31, .33), 1, .32), "steel": ((.42, .42, .43), 1, .35), "tyre": ((.013, .013, .014), 0, .78),
 "led": ((.95, .97, 1.), 0, .3, 0, 1.4), "redled": ((.9, .02, .015), 0, .3, 0, 1.6), "led_off": ((.75, .76, .78), .2, .25), "projector": ((.05, .06, .08), 0, .03, 1.), "reddark": ((.22, .006, .006), 0, .3), "red": ((.42, .010, .010), 0, .15, 1.),
 "interior": ((.022, .022, .024), 0, .7), "interior2": ((.10, .095, .09), 0, .6), "seat": ((.045, .038, .034), 0, .55), "lining": ((.42, .41, .39), 0, .9), "leather": ((.015, .015, .015), 0, .45), "screen": ((.004, .006, .010), 0, .05, 1.), "mirror": ((.75, .8, .85), 1, .02), "plate": ((.82, .82, .80), 0, .4), "plate_t": ((.01, .01, .012), 0, .5), "decal": ((.02, .022, .03), 0, .35)}
G = {"glass": ((.62, .70, .70), .25), "glassd": ((.10, .11, .12), .2), "lens": ((1, 1, 1), 0), "redlens": ((.85, .03, .025), 0)}
def mats():
    d = {}
    for n in {p[4] for p in BODY + WHEEL} | {"plate_t"}:
        m = bpy.data.materials.new(n); m.use_nodes = True; nt = m.node_tree; b = nt.nodes["Principled BSDF"]
        if n in G:
            nt.nodes.remove(b); o = nt.nodes["Material Output"]; t = nt.nodes.new("ShaderNodeBsdfTransparent"); t.inputs[0].default_value = (*G[n][0], 1); g = nt.nodes.new("ShaderNodeBsdfGlossy"); g.inputs["Roughness"].default_value = .015; f = nt.nodes.new("ShaderNodeFresnel"); f.inputs[0].default_value = 1.5; x = nt.nodes.new("ShaderNodeMixShader"); nt.links.new(f.outputs[0], x.inputs[0]); nt.links.new(t.outputs[0], x.inputs[1]); nt.links.new(g.outputs[0], x.inputs[2]); nt.links.new(x.outputs[0], o.inputs[0])
        else:
            q = M[n]; b.inputs["Base Color"].default_value = (*q[0], 1); b.inputs["Metallic"].default_value = q[1]; b.inputs["Roughness"].default_value = q[2]
            if len(q) > 3: b.inputs["Coat Weight"].default_value = q[3]; b.inputs["Coat Roughness"].default_value = .03
            if len(q) > 4: b.inputs["Emission Color"].default_value = (*q[0], 1); b.inputs["Emission Strength"].default_value = q[4]
        d[n] = m
    return d
def words(D, sc):
    """plate and the name of the firm, laid on the body"""
    sys.path.insert(0, "/home/claude/blend"); from shape import ray, grad
    def text(t, size, mat, place, font=None):
        cu = bpy.data.curves.new("t", "FONT"); cu.body = t; cu.size = size; cu.align_x = "CENTER"; cu.align_y = "CENTER"; cu.resolution_u = 2
        if font: cu.font = bpy.data.fonts.load(font)
        o = bpy.data.objects.new("t", cu); sc.collection.objects.link(o); bpy.context.view_layer.update(); me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get())); bpy.data.objects.remove(o)
        v = np.zeros(len(me.vertices) * 3); me.vertices.foreach_get("co", v); v = v.reshape(-1, 3); v = place(v); me.vertices.foreach_set("co", v.ravel()); me.materials.clear(); me.materials.append(D[mat]); me.update(); q = bpy.data.objects.new("body_txt", me); sc.collection.objects.link(q); return q
    B = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"; Sf = "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf"
    def door(s):
        def f(v): p = ray(np.c_[1.06 + v[:, 0] * s, np.full(len(v), 1.1), .634 + v[:, 1]], [0, -1, 0], 0, 1.)[0]; p = p + grad(p) * .0009; p[:, 1] *= -s if s > 0 else 1; return p
        return f
    text("1GT 2026", .098, "plate_t", lambda v: np.c_[np.full(len(v), -.9188) + (v[:, 1]) * .02, -v[:, 0] * .78, .448 + v[:, 1]], B)
    text("1GT 2026", .098, "plate_t", lambda v: np.c_[np.full(len(v), 3.8892) - (v[:, 1]) * .05 + .0002, v[:, 0] * .78, .824 + v[:, 1]], B)
def mesh(name, parts, D, sc):
    by = {}
    for p in parts: by.setdefault(p[4], []).append(p)
    obs = []
    for m, L in by.items():
        v, n, f, k = [], [], [], 0
        for _, a, b, c, _m in L: v.append(a); n.append(b); f.append(c + k); k += len(a)
        v, n, f = np.concatenate(v), np.concatenate(n), np.concatenate(f); me = bpy.data.meshes.new(name + "_" + m); me.vertices.add(len(v)); me.vertices.foreach_set("co", v.ravel()); me.loops.add(f.size); me.loops.foreach_set("vertex_index", f.ravel()); me.polygons.add(len(f)); me.polygons.foreach_set("loop_start", np.arange(0, f.size, 3)); me.update(calc_edges=True); me.polygons.foreach_set("use_smooth", np.ones(len(f), bool)); me.normals_split_custom_set_from_vertices(n.tolist()); me.materials.append(D[m]); o = bpy.data.objects.new(me.name, me); sc.collection.objects.link(o); obs.append(o)
    return obs
def setup():
    bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene; D = mats(); mesh("body", BODY, D, sc); words(D, sc); W = mesh("w", WHEEL, D, sc)
    for x in (0, 2.841):
        for s in (1, -1):
            for o in W:
                c = bpy.data.objects.new(o.name + "i", o.data); sc.collection.objects.link(c); c.matrix_world = Matrix.Translation((x, s * .795, .335)) @ (Matrix.Rotation(math.pi, 4, "Z") if s < 0 else Matrix.Identity(4))
    for o in W: bpy.data.objects.remove(o)
    bpy.ops.mesh.primitive_plane_add(size=300); g = bpy.context.object; m = bpy.data.materials.new("g"); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]; b.inputs["Base Color"].default_value = (.10, .10, .10, 1); b.inputs["Roughness"].default_value = .75; g.data.materials.append(m)
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; nt = w.node_tree; im = nt.nodes.new("ShaderNodeTexEnvironment"); import glob; h = ["/home/claude/ph/hdri/sky2k.hdr"]
    if h: im.image = bpy.data.images.load(h[0]); mp = nt.nodes.new("ShaderNodeMapping"); mp.inputs["Rotation"].default_value = (0, 0, float(1.9)); tc = nt.nodes.new("ShaderNodeTexCoord"); nt.links.new(tc.outputs["Generated"], mp.inputs[0]); nt.links.new(mp.outputs[0], im.inputs[0]); nt.links.new(im.outputs[0], nt.nodes["Background"].inputs[0]); nt.nodes["Background"].inputs[1].default_value = .9
    else: print("NO HDR"); nt.nodes["Background"].inputs[0].default_value = (.5, .65, .9, 1)
    s = bpy.data.lights.new("s", "SUN"); s.energy = 2.2; s.angle = .03; so = bpy.data.objects.new("s", s); so.rotation_euler = (.85, .1, 2.3); sc.collection.objects.link(so)
    sc.render.engine = "CYCLES"; sc.cycles.use_denoising = True; sc.view_settings.view_transform = "AgX"; sc.cycles.max_bounces = 10; sc.cycles.transparent_max_bounces = 16; c = bpy.data.cameras.new("c"); co = bpy.data.objects.new("c", c); sc.collection.objects.link(co); sc.camera = co; return sc
V = {"door": ((1.0, 4.2, .85), (1.05, .9, .66), 70), "plate": ((6.2, .5, .95), (3.9, .1, .8), 70), "front": ((-4.4, 4.6, 1.25), (1.2, 0, .62), 45), "side": ((1.45, 9.5, .95), (1.45, 0, .70), 58), "rear": ((7.0, 3.9, 1.35), (1.75, 0, .66), 45), "nose": ((-3.6, 1.5, .95), (-.4, .15, .55), 55), "photo": ((-2.9, 6.6, 1.9), (1.45, 0, .62), 48), "tail": ((6.4, 1.5, 1.05), (3.6, .25, .68), 55), "wheel": ((-1.0, 3.4, .62), (.05, .9, .5), 70), "top": ((-3.4, 3.6, 3.2), (1.3, 0, .7), 45)}
if __name__ == "__main__" and len(sys.argv) > 1:
    n = int(sys.argv[2]); W = int(sys.argv[3]); sc = setup(); sc.cycles.samples = n; sc.render.resolution_x = W; sc.render.resolution_y = W * 9 // 16
    for i, k in enumerate(sys.argv[1].split(",")):
        p, t, l = V[k]; co = sc.camera; co.location = p; co.data.lens = l; co.rotation_euler = (Vector(t) - Vector(p)).to_track_quat("-Z", "Y").to_euler(); sc.render.filepath = f"/tmp/shots/sr{i}.png"; bpy.ops.render.render(write_still=True)
