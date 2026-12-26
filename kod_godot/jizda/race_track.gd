extends Node3D
## The race circuit in full size: 5.4 km of asphalt between the woods, up and down by seventy metres. The shape comes from
## city/okruh.json (tools/okruh_build.py); everything seen is made here when somebody comes for the first time.
## Stands far to the east of the town, which is hidden meanwhile. Index i counts the points of the centre line, 4 m apart.

const Kit := preload("res://scripts/games/kit.gd")
const AT := Vector3(4760, 0, -300)
const HALF := 7.5                         # half of the road
const ASPH := Color(0.33, 0.34, 0.39)
const LANE := Color(0.27, 0.28, 0.33)
const WHITE := Color(0.96, 0.96, 0.95)
const RED := Color(0.90, 0.16, 0.14)
const GRASS := Color(0.44, 0.70, 0.32)
const GRASS2 := Color(0.38, 0.63, 0.28)
const SAND := Color(0.90, 0.80, 0.56)
const WOOD := Color(0.33, 0.55, 0.27)
const INK := Color(0.12, 0.12, 0.16)
const PIT := [-85, 14]                    # pit lane beside the start, on the right

var n := 0
var ds := 4.0
var length := 0.0
var p := PackedVector3Array()             # centre line, world
var r := PackedVector3Array()             # to the right of the driver
var side := PackedVector2Array()          # room to the left and to the right
var k := PackedFloat32Array()
var line := PackedFloat32Array()          # racing line, metres to the right
var kr := PackedFloat32Array()            # curvature of the racing line
var corners: Array = []                   # [index where it begins, 1 right / -1 left]
var _d: Dictionary
var _far := 1500.0
var short := false                        # the smaller circuit, city/okruh2.json


func load_shape(small := false) -> bool:
	short = small
	var j = JSON.parse_string(FileAccess.get_file_as_string("res://city/okruh2.json" if small else "res://city/okruh.json"))
	if not j is Dictionary:
		return false
	_d = j
	length = j["length"]
	ds = j["ds"]
	for q: Array in j["p"]:
		p.append(AT + Vector3(q[0], q[1], q[2]))
	n = p.size()
	for i in n:
		var t := p[(i + 1) % n] - p[posmod(i - 1, n)]
		r.append(Vector3(-t.z, 0, t.x).normalized())
		side.append(Vector2(j["side"][i][0], j["side"][i][1]))
		k.append(j["k"][i])
		line.append(j["line"][i])
		kr.append(j["kr"][i])
	var was := false
	for i in n:
		var now := absf(k[i]) > 1.0 / 130.0
		if now and not was and (corners.is_empty() or i - int(corners[-1][0]) > 18):
			corners.append([i, int(signf(k[i]))])
		was = now
	return true


func at(i: int) -> Vector3:
	return p[posmod(i, n)]


## +z of a frame looks ahead, +x to the LEFT of the driver
## A place on the circuit: metres from the start, metres to the right
func place(s: float, o: float) -> Vector3:
	var f := fposmod(s / ds, float(n))
	var i := int(f) % n
	var j := (i + 1) % n
	return p[i].lerp(p[j], f - int(f)) + r[i].lerp(r[j], f - int(f)) * o


func ahead(s: float) -> Vector3:
	return (place(s + 3.0, 0.0) - place(s - 3.0, 0.0)).normalized()


func frame(s: float, o: float, up := 0.0) -> Transform3D:
	var f := ahead(s)
	return Transform3D(Basis.looking_at(-f, Vector3.UP), place(s, o) + Vector3.UP * up)


# ------------------------------------------------------------------------------------- building
func build(far: float) -> void:
	_far = clampf(far, 500.0, 2400.0)
	_ribbon()
	_ground()
	_solid()
	_rails()
	_start()
	_signs()
	_woods()


func _pit(i: int) -> bool:
	return i >= n + PIT[0] or i <= PIT[1]


func _out(i: int) -> int:                 # which side is the outside of a corner: gravel there
	var c := 0.0
	for j in range(-5, 6, 5):
		c += k[posmod(i + j, n)]
	return 0 if absf(c / 3.0) < 1.0 / 260.0 else (-1 if c > 0.0 else 1)


func _kerb(i: int, s: int) -> bool:
	var c := 0.0
	for j in [-6, 0, 6]:
		if absf(k[posmod(i + j, n)]) > absf(c):
			c = k[posmod(i + j, n)]
	return absf(c) > 1.0 / 150.0


func _mesh(v: PackedVector3Array, c: PackedColorArray, nn: PackedVector3Array, vis: float) -> MeshInstance3D:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_NORMAL] = nn
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = Kit.mat(0.0)
	mi.visibility_range_end = vis
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## The road with everything painted on it, the kerbs, grass and gravel up to the rails
func _ribbon() -> void:
	var lin := {}
	var L := func(col: Color) -> Color:
		if not lin.has(col):
			lin[col] = col.srgb_to_linear()
		return lin[col]
	const STEP := 45
	for c0 in range(0, n, STEP):
		var v := PackedVector3Array()
		var co := PackedColorArray()
		var nn := PackedVector3Array()
		for i in range(c0, mini(c0 + STEP, n)):
			var j := (i + 1) % n
			var g := GRASS if (i / 4) % 2 else GRASS2
			var out := _out(i)
			var o0 := line[i]
			var o1 := line[j]
			var strips: Array = [[-HALF + 0.35, o0 - 1.9, -HALF + 0.35, o1 - 1.9, ASPH], [o0 - 1.9, o0 + 1.9, o1 - 1.9, o1 + 1.9, LANE], [o0 + 1.9, HALF - 0.35, o1 + 1.9, HALF - 0.35, ASPH]]
			for s: int in [-1, 1]:
				var w0 := side[i].x if s < 0 else side[i].y
				var w1 := side[j].x if s < 0 else side[j].y
				strips.append([s * (HALF - 0.35), s * HALF, s * (HALF - 0.35), s * HALF, WHITE])
				var e := HALF
				if _kerb(i, s):
					strips.append([s * HALF, s * (HALF + 1.3), s * HALF, s * (HALF + 1.3), RED if i % 2 else WHITE])
					e = HALF + 1.3
				if s > 0 and _pit(i):
					strips.append([e, HALF + 2.0, e, HALF + 2.0, g])
					strips.append([HALF + 2.0, w0, HALF + 2.0, w1, Color(0.42, 0.43, 0.48)])
				elif s == out and minf(w0, w1) > 15.0:
					strips.append([s * e, s * 11.5, s * e, s * 11.5, g])
					strips.append([s * 11.5, s * (w0 - 1.5), s * 11.5, s * (w1 - 1.5), SAND])
					strips.append([s * (w0 - 1.5), s * w0, s * (w1 - 1.5), s * w1, g])
				else:
					strips.append([s * e, s * w0, s * e, s * w1, g])
				strips.append([s * w0, s * (w0 + 5.0), s * w1, s * (w1 + 5.0), WOOD, -1.6])
			for q: Array in strips:
				var a: Vector3 = p[i] + r[i] * q[0]
				var b: Vector3 = p[i] + r[i] * q[1]
				var d: Vector3 = p[j] + r[j] * q[2]
				var e2: Vector3 = p[j] + r[j] * q[3]
				if q.size() > 5:
					b.y += q[5]
					e2.y += q[5]
				if (b - a).cross(d - a).y > 0.0:            # seen from above
					v.append_array([a, d, b, b, d, e2])
				else:
					v.append_array([a, b, d, b, e2, d])
				var col: Color = L.call(q[4])
				for z in 6:
					co.append(col)
					nn.append(Vector3.UP)
		_mesh(v, co, nn, _far + 600.0)


func _h(ix: int, iz: int) -> float:
	var g: Dictionary = _d["ground"]
	return float(g["h"][iz * int(g["nx"]) + ix]) * 0.05


func _ground() -> void:
	var g: Dictionary = _d["ground"]
	var nx := int(g["nx"])
	var nz := int(g["nz"])
	var s: float = g["s"]
	var c1 := WOOD.srgb_to_linear()
	var c2 := WOOD.lightened(0.03).srgb_to_linear()
	const B := 19
	for bz in range(0, nz - 1, B):
		for bx in range(0, nx - 1, B):
			var v := PackedVector3Array()
			var co := PackedColorArray()
			var nn := PackedVector3Array()
			for iz in range(bz, mini(bz + B, nz - 1)):
				for ix in range(bx, mini(bx + B, nx - 1)):
					var q: Array = []
					for o: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
						q.append(AT + Vector3(g["x0"] + (ix + o.x) * s, _h(ix + o.x, iz + o.y), g["z0"] + (iz + o.y) * s))
					v.append_array([q[0], q[1], q[2], q[0], q[2], q[3]])
					var no: Vector3 = (q[3] - q[0]).cross(q[1] - q[0]).normalized()
					var col := c1 if (ix * 7 + iz * 3) % 5 > 1 else c2
					for z in 6:
						co.append(col)
						nn.append(no)
			_mesh(v, co, nn, 0.0)
	var st := StaticBody3D.new()
	add_child(st)
	var hs := HeightMapShape3D.new()
	hs.map_width = nx
	hs.map_depth = nz
	var f := PackedFloat32Array()
	f.resize(nx * nz)
	for i in f.size():
		f[i] = float(g["h"][i]) * 0.05 / s
	hs.map_data = f
	var cs := CollisionShape3D.new()
	cs.shape = hs
	cs.scale = Vector3.ONE * s
	cs.position = AT + Vector3(g["x0"] + (nx - 1) * s * 0.5, 0, g["z0"] + (nz - 1) * s * 0.5)
	st.add_child(cs)


## What the wheels stand on, and the rails nobody gets through
func _solid() -> void:
	const STEP := 113
	for c0 in range(0, n, STEP):
		var v := PackedVector3Array()
		for i in range(c0, mini(c0 + STEP, n)):
			var j := (i + 1) % n
			var a: Array = [-side[i].x - 4.0, -side[i].x, 0.0, side[i].y, side[i].y + 4.0]
			var b: Array = [-side[j].x - 4.0, -side[j].x, 0.0, side[j].y, side[j].y + 4.0]
			for q in 4:
				var y0 := Vector3.UP * (-1.3 if q == 0 else 0.0)
				var y1 := Vector3.UP * (-1.3 if q == 3 else 0.0)
				var s0: Vector3 = p[i] + r[i] * a[q] + y0
				var s1: Vector3 = p[i] + r[i] * a[q + 1] + y1
				var e0: Vector3 = p[j] + r[j] * b[q] + y0
				var e1: Vector3 = p[j] + r[j] * b[q + 1] + y1
				v.append_array([s0, e1, s1, s0, e0, e1])
			for s: int in [-1, 1]:
				var x0: Vector3 = p[i] + r[i] * s * ((side[i].x if s < 0 else side[i].y) - 0.9)
				var x1: Vector3 = p[j] + r[j] * s * ((side[j].x if s < 0 else side[j].y) - 0.9)
				var H := Vector3.UP * 5.0
				v.append_array([x0, x1, x1 + H, x0, x1 + H, x0 + H])
		var sh := ConcavePolygonShape3D.new()
		sh.backface_collision = true
		sh.set_faces(v)
		var st := StaticBody3D.new()
		add_child(st)
		var cs := CollisionShape3D.new()
		cs.shape = sh
		st.add_child(cs)


## Steel rails with posts, stacks of tyres in the corners
func _rails() -> void:
	const STEP := 45
	var up := Vector3.UP
	for c0 in range(0, n, STEP):
		var kit := Kit.new()
		for i in range(c0, mini(c0 + STEP, n)):
			var j := (i + 1) % n
			for s: int in [-1, 1]:
				var a: Vector3 = p[i] + r[i] * s * ((side[i].x if s < 0 else side[i].y) - 0.8)
				var b: Vector3 = p[j] + r[j] * s * ((side[j].x if s < 0 else side[j].y) - 0.8)
				var inn: Vector3 = -r[i] * s
				if s == _out(i) and i % 2 == 0:              # tyres, painted
					var q := a + inn * 0.5
					kit.box(q + up * 0.55, Vector3(1.0, 1.1, 1.0), [RED, WHITE][(i / 2) % 2], Vector3(0, atan2(r[i].x, r[i].z), 0))
				for h: float in [0.42, 0.82]:
					kit.quad(a + up * h, b + up * h, b + up * (h + 0.28), a + up * (h + 0.28), inn, Color(0.80, 0.82, 0.87))
				if i % 2 == 0:
					kit.box(a - inn * 0.08 + up * 0.5, Vector3(0.12, 1.2, 0.12), Color(0.50, 0.52, 0.58))
		kit.commit(self, 0.12, 420.0)


func _text(s: String, x: Transform3D, size: float, col: Color, vis := 260.0) -> Label3D:
	var l := Kit.text(self, s, Vector3.ZERO, size, col, false, vis)
	l.global_transform = x
	return l


## Start and finish, pits, tower, stands
func _start() -> void:
	var kit := Kit.new()
	var up := Vector3.UP
	# finish line in chequers and the grid
	for a in 20:
		for b in 3:
			var o := -HALF + 0.375 + a * 0.75
			kit.t = frame(b * 0.7, 0.0, 0.03)
			kit.quad(Vector3(o - 0.375, 0, -0.35), Vector3(o + 0.375, 0, -0.35), Vector3(o + 0.375, 0, 0.35), Vector3(o - 0.375, 0, 0.35), up, WHITE if (a + b) % 2 else INK)
	for q in 8:
		kit.t = frame(-9.0 - q * 9.0, 3.4 if q % 2 else -3.4, 0.03)
		kit.quad(Vector3(-1.4, 0, 2.6), Vector3(1.4, 0, 2.6), Vector3(1.4, 0, 2.85), Vector3(-1.4, 0, 2.85), up, WHITE)
		for s: float in [-1.4, 1.25]:
			kit.quad(Vector3(s, 0, 1.4), Vector3(s + 0.15, 0, 1.4), Vector3(s + 0.15, 0, 2.6), Vector3(s, 0, 2.6), up, WHITE)
	# gantry
	kit.t = frame(2.0, 0.0)
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(s * 9.0, 3.4, 0), Vector3(0.5, 7.2, 0.5), Color(0.85, 0.87, 0.92))
	kit.box(Vector3(0, 6.7, 0), Vector3(18.6, 1.7, 0.7), Color(0.12, 0.30, 0.68))
	kit.box(Vector3(0, 5.72, 0), Vector3(18.6, 0.18, 0.74), Color(1.0, 0.82, 0.18))
	for i in 18:
		kit.box(Vector3(-8.5 + i, 7.65, 0), Vector3(1.0, 0.2, 0.72), WHITE if i % 2 else INK)
	kit.t = Transform3D.IDENTITY
	for sg: float in [-1.0, 1.0]:                     # +z looks ahead, drivers come from behind
		var x := frame(2.0, 0.0, 6.7)
		x.origin += x.basis.z * sg * 0.37
		if sg < 0.0:
			x.basis = x.basis.rotated(Vector3.UP, PI)
		_text("START      VELKÝ OKRUH      CÍL", x, 1.15, WHITE, 420.0).outline_size = 0
	kit.commit(self, 0.15, 900.0)
	# pit building: ten garages, glass above them, a terrace with flags
	for g in 10:
		var s := -190.0 + g * 20.0
		var x := frame(s, 27.6)
		kit = Kit.new()
		kit.t = x * Transform3D(Basis(Vector3.UP, PI))      # +x away from the road
		var W := Color(0.93, 0.93, 0.95)
		kit.box(Vector3(5.5, 1.5, 0), Vector3(11.0, 9.0, 20.1), W)
		kit.box(Vector3(-0.06, 5.0, 0), Vector3(0.2, 1.7, 19.6), Color(0.35, 0.62, 0.85))
		kit.box(Vector3(-0.6, 3.75, 0), Vector3(1.6, 0.35, 20.1), Color(0.12, 0.30, 0.68))
		kit.box(Vector3(5.2, 6.15, 0), Vector3(12.0, 0.3, 20.2), Color(0.30, 0.32, 0.40))
		for q in 2:
			var z := -5.0 + q * 10.0
			kit.box(Vector3(-0.05, 1.75, z), Vector3(0.2, 3.4, 7.4), [RED, Color(0.98, 0.72, 0.12), Color(0.16, 0.60, 0.35), Color(0.20, 0.45, 0.85)][(g * 2 + q) % 4])
			for h in 5:
				kit.box(Vector3(-0.17, 0.4 + h * 0.68, z), Vector3(0.05, 0.06, 7.4), Color(0, 0, 0, 1).lightened(0.25))
			kit.box(Vector3(0.4, 7.4, z + 4.0), Vector3(0.08, 2.8, 0.08), Color(0.8, 0.8, 0.85))
			kit.box(Vector3(0.4, 8.3, z + 3.3), Vector3(0.05, 0.9, 1.4), [RED, WHITE, Color(0.2, 0.45, 0.85), Color(1.0, 0.82, 0.18)][(g + q * 2) % 4])
		kit.commit(self, 0.12, 800.0)
	kit = Kit.new()                                    # control tower
	kit.t = frame(18.0, 33.0)
	kit.box(Vector3(0, 6, 0), Vector3(7, 18, 7), Color(0.93, 0.93, 0.95))
	kit.box(Vector3(0, 16.2, 0), Vector3(9.5, 3.0, 9.5), Color(0.35, 0.62, 0.85))
	kit.box(Vector3(0, 18.0, 0), Vector3(10.4, 0.6, 10.4), Color(0.12, 0.30, 0.68))
	kit.box(Vector3(0, 14.4, 0), Vector3(10.0, 0.6, 10.0), Color(0.93, 0.93, 0.95))
	kit.commit(self, 0.12, 1200.0)
	kit = Kit.new()                                    # pit wall
	for i in range(PIT[0] + 14, PIT[1] - 2):
		kit.t = frame(i * ds, 9.6)
		kit.box(Vector3(0, 0.5, 0), Vector3(0.3, 1.0, 4.1), WHITE if (posmod(i, 4)) < 2 else Color(0.12, 0.30, 0.68))
	kit.commit(self, 0.12, 500.0)
	for e: Array in [[-150.0, -29.5], [-85.0, -29.5], [-20.0, -29.5], [45.0, -29.5]]:
		_stand(frame(e[0], e[1]))
	for q: Array in ([[150, 1], [300, 1], [560, 1]] if short else [[760, -1], [955, 1], [150, 1], [300, 1]]):                 # more people where it is worth looking
		var i: int = q[0]
		var o := _out(i)
		o = q[1] if o == 0 else o
		_stand(frame(i * ds, o * ((side[i].y if o > 0 else side[i].x) + 2.5)), o)


## A grandstand full of people. The road is on its +x side (o = -1: it stands on the left)
func _stand(x: Transform3D, o := -1) -> void:
	o = -o
	var kit := Kit.new()
	kit.t = x
	for i in 9:
		kit.box(Vector3(o * i * 1.5, -1.2 + i * 0.42, 0), Vector3(1.5, 4.0 + i * 0.84, 54), Color(0.74, 0.76, 0.82) if i % 2 else Color(0.66, 0.68, 0.75))
	kit.box(Vector3(o * 6.5, 10.2, 0), Vector3(15.5, 0.35, 56), Color(0.12, 0.30, 0.68))
	for z in 7:
		kit.box(Vector3(o * 12.6, 5, -26 + z * 8.7), Vector3(0.35, 10.5, 0.35), Color(0.85, 0.87, 0.92))
	kit.box(Vector3(o * 13.0, 3, 0), Vector3(0.3, 12, 54), Color(0.80, 0.82, 0.88))
	kit.commit(self, 0.12, 900.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var b := SphereMesh.new()
	b.radius = 0.32
	b.height = 1.1
	b.radial_segments = 6
	b.rings = 3
	mm.mesh = b
	var rng := RandomNumberGenerator.new()
	rng.seed = int(x.origin.x * 7.0 + x.origin.z)
	mm.instance_count = 270
	for i in 270:
		var row := i % 9
		mm.set_instance_transform(i, x * Transform3D(Basis(), Vector3(o * row * 1.5, 1.35 + row * 0.84, rng.randf_range(-26, 26))))
		mm.set_instance_color(i, Color.from_hsv(rng.randf(), rng.randf_range(0.35, 0.85), rng.randf_range(0.7, 1.0)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	mi.visibility_range_end = 420.0
	add_child(mi)


## Boards with distances before the corners, arrows in them, bridges and advertisements of the shops in the town
func _signs() -> void:
	var names := ["REKLAMA 1", "REKLAMA 2", "REKLAMA 3", "REKLAMA 4", "REKLAMA 5", "REKLAMA 6", "REKLAMA 7", "REKLAMA 8"]
	var cols := [Color(0.95, 0.45, 0.10), Color(0.16, 0.60, 0.35), Color(0.20, 0.55, 0.80), Color(0.90, 0.65, 0.10), Color(0.35, 0.65, 0.35), Color(0.90, 0.30, 0.15), Color(0.72, 0.18, 0.14), Color(0.80, 0.15, 0.18)]
	for c: Array in corners:
		var kit := Kit.new()
		for m: int in [150, 100, 50]:
			var i: int = c[0] - int(m / ds)
			var near := false
			for e: Array in corners:                        # no board inside another corner
				near = near or e != c and posmod(i - int(e[0]), n) < 22
			if near:
				continue
			var o: float = -c[1] * 10.2
			var x := frame(i * ds, o)
			kit.t = x
			kit.box(Vector3(0, 0.6, 0), Vector3(0.12, 1.4, 0.12), INK)
			kit.box(Vector3(0, 1.75, 0), Vector3(1.7, 1.1, 0.12), Color(1.0, 0.85, 0.2))
			var y := x
			y.origin += Vector3.UP * 1.75 - x.basis.z * 0.08
			y.basis = y.basis.rotated(Vector3.UP, PI)
			_text(str(m), y, 0.95, INK, 170.0).outline_size = 0
		for a in 4:                                           # big arrows on the outside
			var i: int = c[0] + 6 + a * 7
			var o: float = -c[1] * ((side[i % n].x if c[1] > 0 else side[i % n].y) - 2.6)
			kit.t = frame(i * ds, o)
			kit.t.basis = kit.t.basis.rotated(Vector3.UP, -c[1] * 0.5)
			kit.box(Vector3(0, 1.6, 0), Vector3(3.0, 1.5, 0.12), RED)
			for q in 2:
				for h: float in [-1.0, 1.0]:
					# seen from behind (-z): right of the driver is -x of the frame turned round
					kit.box(Vector3(c[1] * (0.55 - q * 1.1), 1.6 + h * 0.25, -0.08), Vector3(0.80, 0.26, 0.05), WHITE, Vector3(0, 0, h * c[1] * 0.75))
		kit.commit(self, 0.2, 520.0)
	var b := 0
	for i in range(24, n - 100, 41):                         # along the rails
		var s := 1 if _out(i) == 0 and b % 2 else (_out(i) if _out(i) != 0 else -1)
		if _pit(i) and s > 0:
			s = -1
		var w := (side[i].y if s > 0 else side[i].x) - 1.35
		var x := frame(i * ds, s * w, 0.75)
		x.basis = x.basis.rotated(Vector3.UP, s * PI * 0.5)
		var kk := Kit.new()
		kk.t = x
		kk.box(Vector3.ZERO, Vector3(8.0, 1.25, 0.12), cols[b % cols.size()])
		kk.commit(self, 0.15, 420.0)
		var y := x
		y.origin += x.basis.z * 0.08
		_text(names[b % names.size()], y, 0.82, WHITE, 200.0)
		b += 1
	for q: Array in ([[300, 0], [545, 1]] if short else [[398, 0], [690, 1], [1120, 3], [880, 2]]):       # bridges over the road
		var kk := Kit.new()
		var x := frame(q[0] * ds, 0.0)
		kk.t = x
		var w := maxf(side[q[0]].x, side[q[0]].y) + 1.0
		kk.box(Vector3(0, 7.0, 0), Vector3(w * 2.0, 1.9, 2.6), cols[q[1]])
		kk.box(Vector3(0, 8.05, 0), Vector3(w * 2.0, 0.25, 3.0), WHITE)
		for s: float in [-1.0, 1.0]:
			kk.box(Vector3(s * w, 2.5, 0), Vector3(1.4, 12.0, 2.6), Color(0.78, 0.79, 0.84))
		kk.commit(self, 0.12, 900.0)
		for sg: float in [-1.0, 1.0]:
			var y := x
			y.origin += Vector3.UP * 7.0 + x.basis.z * sg * 1.35
			if sg < 0.0:
				y.basis = y.basis.rotated(Vector3.UP, PI)
			_text(names[q[1]], y, 1.5, WHITE, 420.0)


func _tree(kind: int) -> ArrayMesh:
	var kit := Kit.new()
	kit.tube(Vector3(0, -1.0, 0), Vector3(0, 2.4, 0), 0.24, 0.18, Color(0.45, 0.31, 0.20), 5, false)
	if kind == 0:
		for i in 3:
			var g := Color(0.16, 0.43, 0.26).lightened(i * 0.06)
			kit.tube(Vector3(0, 1.6 + i * 2.3, 0), Vector3(0, 5.4 + i * 2.5, 0), 2.35 - i * 0.55, 0.0, g, 7, false)
	else:
		kit.ball(Vector3(0, 5.0, 0), Vector3(2.5, 2.7, 2.5), Color(0.38, 0.66, 0.27), Vector3.ZERO, 8, 5)
		kit.ball(Vector3(0.9, 6.7, 0.4), Vector3(1.7, 1.7, 1.7), Color(0.45, 0.73, 0.31), Vector3.ZERO, 7, 4)
	return kit._st.commit()


func _woods() -> void:
	var meshes := [_tree(0), _tree(1)]
	var cells := {}
	for t: Array in _d["trees"]:
		var key := Vector3i(floori(t[0] / 260.0), floori(t[2] / 260.0), int(t[4]))
		if not cells.has(key):
			cells[key] = []
		cells[key].append(t)
	for key: Vector3i in cells:
		var l: Array = cells[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[key.z]
		mm.instance_count = l.size()
		var c := AT + Vector3((key.x + 0.5) * 260.0, 30.0, (key.y + 0.5) * 260.0)      # the range is measured from the middle of the cell
		for i in l.size():
			var t: Array = l[i]
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, i * 1.7).scaled(Vector3.ONE * t[3]), AT + Vector3(t[0], t[1], t[2]) - c))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = Kit.mat(0.0)
		mi.visibility_range_end = _far
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		mi.position = c
