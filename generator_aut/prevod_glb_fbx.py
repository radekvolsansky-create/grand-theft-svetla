import bpy, re, sys, os, mathutils, collections
S="/home/claude/praha1946/vehicles/moje/"; O="/home/claude/balicek/auta/"; os.makedirs(O+"fbx",exist_ok=True); os.makedirs(O+"glb",exist_ok=True)
src=open("/home/claude/praha1946/scripts/max_cars.gd").read(); T={}
for n,c,m,r in re.findall(r'"(\w+)": \[Color\(([^)]*)\), ([\d.]+), ([\d.]+)',src): T[n]=([float(x) for x in c.split(",")],float(m),float(r),1.)
for n,c,a in re.findall(r'"(glass|glassd|lens|redlens)": \[Color\(([^)]*)\), ([\d.]+)\]',src): T[n]=([float(x) for x in c.split(",")],0.,.03,float(a))
def setm(m,c,me,ro,a):
    m.use_nodes=True; b=m.node_tree.nodes["Principled BSDF"]; b.inputs["Base Color"].default_value=(*c,1); b.inputs["Metallic"].default_value=me; b.inputs["Roughness"].default_value=ro; b.inputs["Alpha"].default_value=a; m.diffuse_color=(*c,a)
    if a<1: m.surface_render_method="BLENDED"
def out(name,only=None):
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=O+"glb/"+name+".glb",export_format="GLB",use_selection=True)
    bpy.ops.export_scene.fbx(filepath=O+"fbx/"+name+".fbx",use_selection=True,apply_scale_options="FBX_SCALE_ALL",axis_forward="-Z",axis_up="Y",bake_space_transform=True,object_types={"EMPTY","MESH"},mesh_smooth_type="FACE",colors_type="SRGB",add_leaf_bones=False)
    print(name,sum(len(o.data.polygons) for o in bpy.data.objects if o.type=="MESH"),[(o.name,tuple(round(x,2) for x in o.location)) for o in bpy.data.objects],len(bpy.data.materials))
def real(f,name,wb,tr,r,z,paint,ratio=None,S="/tmp/tr/"):
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=S+f)
    for m in bpy.data.materials: setm(m,*(T[m.name] if m.name in T else (paint,0.,.07,1.)))
    D=bpy.data.objects
    if "superb" in f:                                    # without the name of the firm
        import bmesh
        for o in (D["txt"],D["body"]):
            i=[k for k,q in enumerate(o.material_slots) if q.material.name.startswith("decal")]
            if not i: continue
            b=bmesh.new(); b.from_mesh(o.data); bmesh.ops.delete(b,geom=[q for q in b.faces if q.material_index in i],context="FACES"); b.to_mesh(o.data); o.data.materials.pop(index=i[0])
        for m in list(bpy.data.materials):
            if m.name.startswith("decal"): bpy.data.materials.remove(m)
    D["txt"].name="spz"
    if "soft" in D: D["soft"].name="strecha"
    D["body"].name="karoserie"
    for s,n in ((1,"l"),(-1,"r")):
        w=D["wheel_"+n]
        for a,k in ((wb/2,"f"),(-wb/2,"r")):
            c=w.copy(); c.name="kolo_"+k+n; bpy.context.scene.collection.objects.link(c); c.location=(tr*s,-a,r)
        D.remove(w)
    if ratio:
        for o in list(D):
            if o.name=="spz": continue
            bpy.context.view_layer.objects.active=o
            if o.data.users>1: o.data=o.data.copy()
            m=o.modifiers.new("d","DECIMATE"); m.ratio=ratio
            bpy.ops.object.select_all(action="DESELECT"); o.select_set(True); bpy.ops.object.modifier_apply(modifier="d")
    out(name)
def toon(f,name):
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath="/tmp/kr/vehicles/"+f); mats={}
    for o in list(bpy.data.objects):
        if o.name.startswith("far"): bpy.data.objects.remove(o); continue
        me=o.data; at=me.color_attributes[0]; cols=[tuple(round(x,3) for x in q.color[:3]) for q in at.data]; me.materials.clear(); ix={}; 
        for p in me.polygons:
            vs=list(p.loop_indices) if at.domain=="CORNER" else list(p.vertices); c=collections.Counter(cols[v] for v in vs).most_common(1)[0][0]
            if c not in ix:
                if c not in mats: m=bpy.data.materials.new("barva_%02d"%len(mats)); setm(m,c,0.,.45,1.); mats[c]=m
                me.materials.append(mats[c]); ix[c]=len(me.materials)-1
            p.material_index=ix[c]
        me.color_attributes.remove(at)
    bpy.context.view_layer.update()
    for o in bpy.data.objects:
        if "wheel" in o.name:
            b=[mathutils.Vector(x) for x in o.bound_box]; c=sum(b,mathutils.Vector())/8; o.data.transform(mathutils.Matrix.Translation(-c)); o.location=o.matrix_world@c; o.name=o.name.replace("wheel_","kolo_")
        elif o.name=="body": o.name="karoserie"
    out(name)
A=(("gt_real.glb","kupe_realisticke",2.720,.795,.343,.095,(.42,.008,.006)),("superb_real.glb","sedan_realisticky",2.841,.795,.335,.065,(.8,.81,.82)),("e46_real.glb","kabriolet_realisticky",2.725,.762,.318,0,(.008,.0135,.05)))
for a in A: real(*a); real(a[0],a[1]+"_lehky",*a[2:],ratio=.3)
if 1:
  pass
for f,n in (("moje/superb.glb","superb_kresleny"),("moje/brouk.glb","brouk_kresleny"),("moje/shelby.glb","mustang_kresleny"),("moje/torino.glb","torino_kresleny"),("moje/touran.glb","touran_kresleny")): toon(f,n)
for n in "ambulance hatchback muscle muscle2 pickup police police_suv roadster sedan sports suv taxi van".split(): toon("mesto/"+n+".glb","mesto_"+n)
