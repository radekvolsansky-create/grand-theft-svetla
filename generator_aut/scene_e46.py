import pickle, sys, os
src = open("/home/claude/blend/scene.py").read()
src = src.replace('BODY, WHEEL = pickle.load(open("/tmp/superb_real.pkl", "rb"))', 'BODY, WHEEL, SOFT, PLATES = pickle.load(open("/tmp/e46_real.pkl", "rb")); BODY = BODY + ([] if os.environ.get("OPEN") else SOFT)').replace("import bpy, pickle", "import os, bpy, pickle")
src = src.replace('1GT 2026', '1GT 0330').replace('from shape import ray, grad', '').replace("(0, 2.841)", "(0, 2.725)").replace("s * .795, .335", "s * .762, .318")
src = src.replace('"paint": ((.80, .81, .82), 0, .32, 1.0)', '"paint": ((.0035, .0050, .017), 0, .35, 1.0), "lens2": ((.9,.9,.9),0,.12), "satin": ((.45,.46,.47),1,.38), "lampgrey": ((.42,.43,.44),.6,.35), "halo": ((.62,.63,.65),.6,.25), "indic": ((.80,.80,.80),0,.5), "amber": ((.8,.35,.05),0,.3), "fabric": ((.014,.014,.016),0,.95)').replace("sr{i}.png", "be{i}.png")
src = src.replace('"seat": ((.045, .038, .034)', '"seat": ((.020, .020, .021)').replace("/tmp/shots/be", "/tmp/shots/be")
src = src.replace('"redled": ((.9, .02, .015), 0, .3, 0, 1.6)', '"redled": ((.75, .02, .012), 0, .3)').replace('"reddark": ((.22, .006, .006)', '"reddark": ((.62, .012, .010)')
src = src.replace('g.data.materials.append(m)', 't = m.node_tree.nodes.new("ShaderNodeTexImage"); t.image = bpy.data.images.load("/home/claude/ph/asphalt_floor/Diffuse.jpg"); mp = m.node_tree.nodes.new("ShaderNodeMapping"); mp.inputs["Scale"].default_value = (100, 100, 1); tc = m.node_tree.nodes.new("ShaderNodeTexCoord"); m.node_tree.links.new(tc.outputs["UV"], mp.inputs[0]); m.node_tree.links.new(mp.outputs[0], t.inputs[0]); m.node_tree.links.new(t.outputs[0], b.inputs["Base Color"]); g.data.materials.append(m)')
src = src.replace('V = {', 'V = {"gf": ((-2.45, .95, 1.60), (-.15, .10, .72), 30), "gr": ((6.1, -.75, 1.65), (3.2, .02, .80), 34), "lamp": ((-2.6, 1.6, .85), (-.55, .55, .58), 85), ')
src = src.replace('b.inputs["Roughness"].default_value = q[2]\n', 'b.inputs["Roughness"].default_value = q[2]\n            if n == "paint": b.inputs["Specular IOR Level"].default_value = .05\n')
src = src.replace('V = {', 'V = {"tl": ((5.3, 1.35, .95), (3.62, .52, .72), 60), "bm": ((6.3, -.6, .8), (3.7, .0, .55), 60), "in": ((-.6, 0, 1.25), (1.6, 0, 1.0), 40), ')
i = src.index('    text("1GT 2026"' if '1GT 2026' in src else '    text("1GT 0330"'); j = src.index('def mesh(name')
src = src[:i] + '''    (x0, z0, _), (x1, z1, tl) = PLATES
    text("1GT 0330", .118, "plate_t", lambda v: np.c_[np.full(len(v), x0), -v[:, 0] * .78, z0 + v[:, 1]], B)
    text("1GT 0330", .118, "plate_t", lambda v: np.c_[x1 + v[:, 1] * tl, v[:, 0] * .78, z1 + v[:, 1]], B)
''' + src[j:]
src = src.replace('((-2.45, .95, 1.60), (-.15, .10, .72)', '((-2.45, -.95, 1.60), (-.15, -.10, .72)')
exec(compile(src, "scene_e46", "exec"))
