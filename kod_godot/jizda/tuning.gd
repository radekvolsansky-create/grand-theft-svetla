extends Node3D
## Everything that can be changed on a car, and the node that carries the new parts (a child of the car or of a friend's picture of it).
## kit = {"paint": 3, "wing": 2, …, "own": ["wing2", …]}. Cars of the family are kept by name in user://garaz.json, any other car
## carries its kit in the meta "kit" and the saved game remembers it (saves.gd). Parts are fitted to the shape of the body (geo).

const Kit := preload("res://scripts/games/kit.gd")
const Sfx := preload("res://scripts/sfx.gd")
const SAVE := "user://garaz.json"
const INK := Color(0.10, 0.10, 0.13)
const CHROME := Color(0.88, 0.90, 0.95)
const PAINTS := [["ČERVENÁ", Color(0.90, 0.13, 0.12)], ["MODRÁ", Color(0.12, 0.38, 0.90)], ["ŽLUTÁ", Color(1.0, 0.80, 0.10)], ["ZELENÁ", Color(0.16, 0.66, 0.28)],
	["RŮŽOVÁ", Color(1.0, 0.45, 0.70)], ["ORANŽOVÁ", Color(1.0, 0.48, 0.08)], ["FIALOVÁ", Color(0.52, 0.26, 0.86)], ["TYRKYSOVÁ", Color(0.10, 0.78, 0.78)],
	["BÍLÁ", Color(0.96, 0.96, 0.95)], ["ČERNÁ", Color(0.13, 0.13, 0.16)], ["STŘÍBRNÁ", Color(0.70, 0.73, 0.78)], ["ZLATÁ", Color(0.93, 0.69, 0.20)],
	["LIMETKOVÁ", Color(0.68, 0.95, 0.14)], ["TMAVĚ MODRÁ", Color(0.08, 0.14, 0.38)], ["VOJENSKÁ", Color(0.36, 0.42, 0.24)], ["DUHOVÁ (mění se)", Color(1, 0.3, 0.3)]]
const NEON := [["bílá", Color(1.0, 0.98, 0.90)], ["modrá", Color(0.20, 0.50, 1.0)], ["zelená", Color(0.25, 1.0, 0.35)], ["červená", Color(1.0, 0.16, 0.14)],
	["fialová", Color(0.70, 0.25, 1.0)], ["růžová", Color(1.0, 0.35, 0.75)], ["žlutá", Color(1.0, 0.82, 0.15)], ["duhová", Color(1, 1, 1)]]
## id: [title, names, price]. Number 0 is always how the car was made.
const CATS := {
	"paint": ["BARVA", ["původní", "červená", "modrá", "žlutá", "zelená", "růžová", "oranžová", "fialová", "tyrkysová", "bílá", "černá", "stříbrná", "zlatá", "limetková", "tmavě modrá", "vojenská", "duhová (mění se)"], [10, 10, 10, 10, 10, 10, 10, 10, 10, 10, 10, 15, 10, 10, 10, 30]],
	"deco": ["POLEP", ["žádný", "závodní pruhy", "plameny", "puntíky", "hvězdy", "srdíčka", "šachovnice", "zebra"], [15]],
	"wheels": ["KOLA", ["původní", "stříbrná hvězda", "zlatá", "duhová", "černá závodní", "drátěná", "kytičky", "terénní", "svítící"], [15, 15, 20, 15, 15, 15, 20, 30]],
	"lights": ["SVĚTLA", ["původní", "bílá", "modrá", "zelená", "červená", "fialová", "růžová", "žlutá", "duhová"], [10]],
	"glow": ["PODSVÍCENÍ", ["žádné", "bílé", "modré", "zelené", "červené", "fialové", "růžové", "žluté", "duhové disko"], [15, 15, 15, 15, 15, 15, 15, 25]],
	"front": ["PŘEDNÍ NÁRAZNÍK", ["původní", "sportovní", "závodní", "terénní rám", "chromovaný", "žraločí zuby", "sněžný pluh"], [20]],
	"rear": ["ZADNÍ NÁRAZNÍK", ["původní", "sportovní", "závodní", "rezervní kolo", "chromovaný", "raketové trysky"], [20, 20, 20, 20, 40]],
	"wing": ["KŘÍDLO", ["žádné", "malé", "závodní", "obří dvojité", "raketové ploutve"], [10, 20, 40, 20]],
	"roof": ["STŘECHA", ["nic", "surfové prkno", "kočičí uši", "žraločí ploutev", "taxi", "maják", "sobí parohy", "stromeček"], [10]],
	"ride": ["PODVOZEK", ["původní", "snížený", "zvýšený", "obří kola"], [15, 20, 50]],
	"engine": ["MOTOR", ["původní", "vylepšený", "závodní", "raketový"], [30, 60, 120]],
	"tyres": ["PNEUMATIKY", ["původní", "sportovní", "závodní", "driftovací", "terénní"], [25, 60, 30, 40]],
	"brakes": ["BRZDY", ["původní", "sportovní", "závodní"], [20, 40]],
	"nitro": ["NITRO", ["žádné", "malá lahev", "velká lahev"], [40, 80]],
	"voice": ["ZVUK MOTORU", ["původní", "osmiválec", "závodní", "náklaďák", "letadlo", "Brouk", "sekačka", "vesmírná loď"], [10]],
	"horn": ["HOUKAČKA", ["původní", "náklaďák", "vlak", "kachna", "kočka", "Rolničky", "Skákal pes", "Pec nám spadla", "La Cucaracha", "Óda na radost", "Kankán"], [10]],
}
const ORDER := ["paint", "deco", "wheels", "lights", "glow", "front", "rear", "wing", "roof", "ride", "engine", "brakes", "nitro", "voice", "horn"]
## The same with things that nobody else can see (ORDER is what travels over the network, it may not change)
const SHELF := ["paint", "deco", "wheels", "tyres", "lights", "glow", "front", "rear", "wing", "roof", "ride", "engine", "brakes", "nitro", "voice", "horn"]
const VOICES := ["", "engine_v8", "engine_race", "engine_truck", "engine_radial", "engine_brouk", "engine_mower", "engine_space"]
const HORNS := ["", "horn_kamion", "train_horn", "horn_kachna", "cat_meow", "horn_rolnicky", "horn_pes", "horn_pec", "horn_kukaracha", "horn_radost", "horn_kankan"]

static var _geo := {}

var car                                   # the car or the friend's picture
var kit := {}
var _t := 0.0
var _hue: Array = []                      # [material, how fast, blinks]
var _beams: Node3D
var _flames: Array = []
var _beacon: Node3D


static func price(cat: String, i: int) -> int:
	var p: Array = CATS[cat][2]
	return 0 if i <= 0 else int(p[mini(i - 1, p.size() - 1)])


# ------------------------------------------------------------------------------------- what belongs to which car
static func is_own(c) -> bool:
	if c.car_name in ["Superb TDI", "BMW Cabrio", "Brouk", "Touran", "Mustang", "Torino"]:      # one from the street (main.gd STREET_OWN)
		return false
	return c.style == "e46" or c.model in ["brouk_1300", "shelby", "superb", "torino", "touran", "doge"]


static func store() -> Dictionary:
	if FileAccess.file_exists(SAVE):
		var r = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
		if r is Dictionary:
			return r
	return {}


## Numbers from a file or from the network, made safe
static func clean(k) -> Dictionary:
	var out := {}
	if not k is Dictionary:
		return out
	for c: String in SHELF:
		var v = k.get(c, 0)
		if c == "paint" and v is Array and v.size() >= 3:          # from the old garage: any colour
			out[c] = [float(v[0]), float(v[1]), float(v[2])]
		elif (v is float or v is int) and int(v) > 0:
			out[c] = clampi(int(v), 0, CATS[c][1].size() - 1)
	if k.get("own") is Array:
		out["own"] = k["own"]
	return out


static func kit_of(c) -> Dictionary:
	return c.get_meta("kit", {})


static func keep(c) -> void:
	if not is_own(c):
		return
	var s := store()
	s[c.car_name] = kit_of(c)
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(s))


## A family car gets what was bought for it
static func dress(c) -> void:
	if not c is VehicleBody3D or not is_own(c) or c.has_meta("dressed"):
		return
	c.set_meta("dressed", true)
	var s := store()
	if s.has(c.car_name):
		apply(c, clean(s[c.car_name]))


# ------------------------------------------------------------------------------------- the shape of the body
static func _parts(root: Node, out: Array) -> void:
	for n in root.get_children():
		if n is VehicleWheel3D or n is Label3D or n.name == "Tuning" or n.name == "SoftTop" or n.has_meta("hub"):
			continue
		if n is MeshInstance3D and n.mesh:
			out.append(n)
		_parts(n, out)


## Where the nose, the tail and the top of the body are; measured once for every kind of car
static func geo(c) -> Dictionary:
	var key: String = c.style + "|" + c.model
	if _geo.has(key):
		return _geo[key]
	var ms: Array = []
	_parts(c, ms)
	var inv: Transform3D = c.global_transform.affine_inverse()
	var v := PackedVector3Array()
	for mi: MeshInstance3D in ms:
		if mi.skin or mi.get_parent().name.begins_with("lamps"):
			continue
		var x: Transform3D = inv * mi.global_transform
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			if a.is_empty() or a[Mesh.ARRAY_VERTEX] == null:
				continue
			var p: PackedVector3Array = x * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			if a[Mesh.ARRAY_INDEX] != null:
				for i in a[Mesh.ARRAY_INDEX]:
					v.append(p[i])
			else:
				v.append_array(p)
	var lo := Vector3(-0.9, 0.3, -2.1)
	var hi := Vector3(0.9, 1.4, 2.1)
	if v.size() > 2:
		lo = v[0]
		hi = v[0]
		for q in v:
			lo = lo.min(q)
			hi = hi.max(q)
	var w := maxf(hi.x, -lo.x)
	var g := {"lo": lo, "hi": hi, "w": w, "top": [], "nose": [], "tail": []}
	const NZ := 33
	const NX := 9
	var ys := []
	for i in 8:
		ys.append(0.26 + i * 0.085)
	var top := []
	top.resize(NZ)
	top.fill(-1.0)
	var nose := []
	nose.resize(NX * ys.size())
	nose.fill(-INF)
	var tail := nose.duplicate()
	var dz := (hi.z - lo.z) / (NZ - 1)
	var dx := w * 1.88 / (NX - 1)
	for i in range(0, v.size() - 2, 3):
		var a := v[i]
		var b := v[i + 1]
		var e := v[i + 2]
		var x0 := minf(a.x, minf(b.x, e.x))
		var x1 := maxf(a.x, maxf(b.x, e.x))
		if x0 <= 0.03 and x1 >= 0.03:                       # along the middle line, seen from above
			var z0 := minf(a.z, minf(b.z, e.z))
			var z1 := maxf(a.z, maxf(b.z, e.z))
			for j in range(maxi(0, ceili((z0 - lo.z) / dz)), mini(NZ - 1, floori((z1 - lo.z) / dz)) + 1):
				var y := _inside(Vector2(0.03, lo.z + j * dz), Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(e.x, e.z), a.y, b.y, e.y)
				if y > top[j]:
					top[j] = y
		var zm := maxf(a.z, maxf(b.z, e.z))
		var zn := minf(a.z, minf(b.z, e.z))
		var front := zm > hi.z * 0.55
		if not front and zn > lo.z * 0.55:
			continue
		var y0 := minf(a.y, minf(b.y, e.y))
		var y1 := maxf(a.y, maxf(b.y, e.y))
		for m in range(maxi(0, ceili((x0 + w * 0.94) / dx)), mini(NX - 1, floori((x1 + w * 0.94) / dx)) + 1):
			for n in ys.size():
				if ys[n] < y0 or ys[n] > y1:
					continue
				var z := _inside(Vector2(-w * 0.94 + m * dx, ys[n]), Vector2(a.x, a.y), Vector2(b.x, b.y), Vector2(e.x, e.y), a.z, b.z, e.z)
				if z == -INF:
					continue
				var k: int = m * ys.size() + n
				if front:
					nose[k] = maxf(nose[k], z)
				else:
					tail[k] = maxf(tail[k], -z)
	for j in NZ:
		g["top"].append(top[j])
	for m in NX:                                             # the bumper line: how far the body reaches at the height of a bumper
		for q: Array in [[nose, "nose", hi.z], [tail, "tail", -lo.z]]:
			var z := -INF
			for n in range(1, 5):
				z = maxf(z, q[0][m * ys.size() + n])
			g[q[1]].append(clampf(z, q[2] - 0.75, q[2]) if z > -INF else q[2] - 0.35)
	for q: Array in [[nose, "eye", hi.z], [tail, "eye2", -lo.z]]:   # places for lamps: far out to the side, fairly high
		var best := [0.0, 0.62, q[2] - 0.12]
		for m in [7]:
			for n in [5, 4, 6, 3]:
				var z: float = q[0][m * ys.size() + n]
				if z > q[2] - 0.62 and best[0] == 0.0:
					best = [-w * 0.94 + m * dx, ys[n], z]
		if best[0] == 0.0:
			best[0] = w * 0.66
		g[q[1]] = Vector3(best[0], best[1], best[2])
	if v.size() > 300:
		_geo[key] = g
	return g


static func _inside(p: Vector2, a: Vector2, b: Vector2, c: Vector2, va: float, vb: float, vc: float) -> float:
	var d := (b.y - c.y) * (a.x - c.x) + (c.x - b.x) * (a.y - c.y)
	if absf(d) < 0.0000001:
		return -INF
	var u := ((b.y - c.y) * (p.x - c.x) + (c.x - b.x) * (p.y - c.y)) / d
	var v := ((c.y - a.y) * (p.x - c.x) + (a.x - c.x) * (p.y - c.y)) / d
	return u * va + v * vb + (1.0 - u - v) * vc if u >= -0.001 and v >= -0.001 and u + v <= 1.001 else -INF


static func top_at(g: Dictionary, z: float) -> float:
	var f := clampf((z - g["lo"].z) / (g["hi"].z - g["lo"].z), 0.0, 1.0) * 32.0
	var i := int(f)
	var a: float = g["top"][i]
	var b: float = g["top"][mini(i + 1, 32)]
	return maxf(a, b) if minf(a, b) < 0.0 else lerpf(a, b, f - i)


# ------------------------------------------------------------------------------------- colour
## The colour with the largest area of a mesh whose colours are in the vertices
static func _main_col(m: Mesh, s: int) -> Vector4:
	var a := m.surface_get_arrays(s)
	if a[Mesh.ARRAY_COLOR] == null:
		return Vector4(0, 0, 0, -1)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var ix = a[Mesh.ARRAY_INDEX]
	var n: int = ix.size() if ix != null else v.size()
	var sum := {}
	var total := 0.0
	var i := 0
	while i < n - 2:
		var p: int = ix[i] if ix != null else i
		var q: int = ix[i + 1] if ix != null else i + 1
		var r: int = ix[i + 2] if ix != null else i + 2
		var ar := (v[q] - v[p]).cross(v[r] - v[p]).length()
		var k := Vector3i(roundi(c[p].r * 200.0), roundi(c[p].g * 200.0), roundi(c[p].b * 200.0))
		sum[k] = float(sum.get(k, 0.0)) + ar
		total += ar
		i += 3
	var best := Vector3i.ZERO
	var bs := 0.0
	for k: Vector3i in sum:
		if sum[k] > bs and k.x + k.y + k.z > 6:              # not the black of tyres and grilles
			bs = sum[k]
			best = k
	return Vector4(best.x / 200.0, best.y / 200.0, best.z / 200.0, bs / maxf(total, 0.001))


static func _close(a, b: Color) -> bool:
	return a is Color and absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.14


## The painted materials of this car, made its own (other cars of the same kind share the original ones)
static func skin(c) -> Array:
	if c.has_meta("paint_mats"):
		return c.get_meta("paint_mats")
	var out: Array = []
	var ms: Array = []
	_parts(c, ms)
	var inv: Transform3D = c.global_transform.affine_inverse()
	for mi: MeshInstance3D in ms:
		for s in mi.mesh.get_surface_count():
			var m: Material = mi.material_override if mi.material_override else mi.get_active_material(s)
			if not m is ShaderMaterial or m.shader == null or not "toon_obj" in m.shader.resource_path:
				continue
			var d: ShaderMaterial = null
			var was := Color.WHITE
			if m.get_shader_parameter("use_vertex"):
				var f := _main_col(mi.mesh, s)
				if f.w > 0.12:
					d = m.duplicate()
					d.set_shader_parameter("from_c", Vector3(f.x, f.y, f.z))
					was = Color(f.x, f.y, f.z).linear_to_srgb()
			elif c.model != "" and s == 0 and (m.get_shader_parameter("textured") or _close(m.get_shader_parameter("albedo"), c.paint.lightened(0.08))) or c.model == "" and _close(m.get_shader_parameter("albedo"), c.paint):
				d = m.duplicate()
				was = m.get_shader_parameter("albedo")
			if d:
				d.set_meta("orig", m)
				d.set_meta("was", was)
				d.set_shader_parameter("deco_x", inv * mi.global_transform)
				if mi.material_override:
					mi.material_override = d
				else:
					mi.set_surface_override_material(s, d)
				out.append(d)
	c.set_meta("paint_mats", out)
	return out


static func body_colour(c) -> Color:
	for m: ShaderMaterial in skin(c):
		if m.get_shader_parameter("textured"):
			break
		return m.get_shader_parameter("to_c") if m.get_shader_parameter("repaint") else (m.get_shader_parameter("albedo") if not m.get_shader_parameter("use_vertex") else m.get_meta("was"))
	return c.paint


static func repaint(c, col: Color) -> void:
	for m: ShaderMaterial in skin(c):
		if m.get_shader_parameter("use_vertex"):
			m.set_shader_parameter("to_c", col)
			m.set_shader_parameter("repaint", true)
		else:
			m.set_shader_parameter("albedo", col)
	c.paint = col
	load("res://scripts/max_cars.gd").paint(c, col)


static func unpaint(c) -> void:
	for m: ShaderMaterial in skin(c):
		if m.has_meta("own_c"):
			m.set_shader_parameter("to_c", m.get_meta("own_c"))
		elif m.get_shader_parameter("use_vertex"):
			m.set_shader_parameter("repaint", false)
		else:
			m.set_shader_parameter("albedo", m.get_meta("was"))
	if c.has_meta("first_paint"):
		c.paint = c.get_meta("first_paint")
	load("res://scripts/max_cars.gd").paint(c)


# ------------------------------------------------------------------------------------- putting it on
static func apply(c, k: Dictionary) -> void:
	if not c.is_inside_tree():
		return
	var real: bool = c is VehicleBody3D
	if k.is_empty() and not c.has_meta("kit"):
		return
	if not c.has_meta("first_paint"):
		c.set_meta("first_paint", c.paint)
	var g := geo(c)
	c.set_meta("kit", k)
	var p = k.get("paint", 0)
	if p is Array:
		repaint(c, Color(p[0], p[1], p[2]))
	elif p > 0:
		repaint(c, PAINTS[p - 1][1])
	elif c.has_meta("paint_mats"):
		unpaint(c)
	if k.get("deco", 0) > 0 or c.has_meta("paint_mats"):
		var col := body_colour(c)
		for m: ShaderMaterial in skin(c):
			m.set_shader_parameter("deco", int(k.get("deco", 0)))
			m.set_shader_parameter("deco_b", Vector4(g["hi"].z, g["lo"].z, g["w"], g["hi"].y))
			m.set_shader_parameter("deco_c", Color(0.97, 0.97, 0.95) if col.get_luminance() < 0.62 else Color(0.12, 0.12, 0.16))
	if real:
		_drive(c, k)
	for w in c._wheels if real else c.wheels:
		_wheel(w, int(k.get("wheels", 0)), int(k.get("ride", 0)), real)
	var old: Node = c.get_node_or_null("Tuning")
	if old:
		old.name = "gone"
		old.queue_free()
	var n = new()
	n.name = "Tuning"
	n.car = c
	n.kit = k
	c.add_child(n)
	n._build(g)


## Engine, brakes, springs, sounds
static func _drive(c, k: Dictionary) -> void:
	if not c.has_meta("base"):
		var gr: Array = c.gears.duplicate()
		c.set_meta("base", [c.max_engine, c.top_speed_kmh, gr, c.max_brake, c.front_grip, c.rear_grip, c.red_rpm, c._engine.stream, c._horn.stream, c._wheels.map(func(w): return [w.wheel_rest_length, w.wheel_radius, w.position])])
	var b: Array = c.get_meta("base")
	var e := int(k.get("engine", 0))
	c.max_engine = b[0] * [1.0, 1.25, 1.6, 2.1][e]
	c.top_speed_kmh = maxf(b[1], minf(b[1] * [1.0, 1.12, 1.25, 1.45][e], 320.0))
	c.gears.assign(b[2].map(func(q): return q * c.top_speed_kmh / b[1]))
	var br := int(k.get("brakes", 0))
	c.max_brake = b[3] * [1.0, 1.2, 1.4][br]
	c.bite = [9.0, 12.0, 15.5][br]
	var grip: float = [0.0, 0.08, 0.18, 0.30][e] + [0.0, 0.08, 0.16][br]      # more power needs better tyres
	var ty := int(k.get("tyres", 0))                       # sport and racing hold more, drifting ones let the tail go, coarse ones hold on grass
	c.front_grip = b[4] + grip + [0.0, 0.25, 0.55, 0.20, 0.12][ty]
	c.rear_grip = b[5] + grip + [0.0, 0.25, 0.55, -0.42, 0.12][ty]
	c.bite += [0.0, 1.0, 2.5, 0.0, 0.5][ty]
	c.off_road = ty == 4
	c.nitro = int(k.get("nitro", 0))
	c.tank = 1.0
	var v := int(k.get("voice", 0))
	var st: AudioStream = b[7] if v == 0 else Sfx.stream(VOICES[v], true)
	if c._engine.stream != st:
		c._engine.stream = st
	var h := int(k.get("horn", 0))
	c._horn.stream = b[8] if h == 0 else Sfx.stream(HORNS[h])
	c.horn_loop = h == 0 and c.style == "e46"
	var r := int(k.get("ride", 0))
	for i in c._wheels.size():
		var w: VehicleWheel3D = c._wheels[i]
		w.wheel_rest_length = b[9][i][0] + [0.0, -0.07, 0.12, 0.16][r]
		w.wheel_radius = b[9][i][1] * [1.0, 1.0, 1.10, 1.45][r]
		w.position.x = b[9][i][2].x * [1.0, 1.02, 1.03, 1.14][r]
		w.wheel_friction_slip = c.front_grip if w.use_as_steering else c.rear_grip
	if r != int(c.get_meta("ride", 0)):
		c.set_meta("ride", r)
		c._anchor = Vector3.INF
		c.sleeping = false


static func _wheel(w: Node3D, kind: int, ride: int, real: bool) -> void:
	var big: float = [1.0, 1.0, 1.10, 1.45][ride]
	for c in w.get_children():
		if c.name.begins_with("NewWheel"):
			c.name = "gone"
			c.queue_free()
		elif c is Node3D and not c.name.begins_with("gone"):
			if not c.has_meta("tr"):
				c.set_meta("tr", c.transform)
				c.set_meta("vis", c.visible)
			c.transform = Transform3D(Basis().scaled(Vector3(1.0 + (big - 1.0) * 0.8, big, big))) * (c.get_meta("tr") as Transform3D)
			c.visible = c.get_meta("vis") and kind == 0
	if kind > 0:
		var r: float = w.wheel_radius if real else float(w.get_meta("r", 0.33)) * big
		var m := wheel_mesh(r, kind)
		m.name = "NewWheel"
		w.add_child(m)
		m.scale.x = 1.0 + (big - 1.0) * 0.8
		if (w.position.x if real else float(w.get_meta("x", w.position.x))) < 0.0:
			m.rotation.y = PI


## Wheel lying on its axle along x, outer side towards +x
static func wheel_mesh(r: float, kind: int) -> MeshInstance3D:
	var k := Kit.new()
	var T := Color(0.10, 0.10, 0.13)
	var R: Color = [CHROME, Color(1.0, 0.76, 0.16), Color(0.97, 0.97, 0.99), Color(0.17, 0.17, 0.21), CHROME, Color(0.40, 0.75, 0.32), Color(0.62, 0.64, 0.68), Color(0.30, 0.95, 1.0)][kind - 1]
	k.tube(Vector3(-0.11, 0, 0), Vector3(0.11, 0, 0), r, r, T, 20)
	if kind == 7:                                            # lugs of a tractor tyre
		for i in 14:
			var a := TAU * i / 14.0
			for s: float in [-1.0, 1.0]:
				k.box(Vector3(s * 0.065, cos(a + s * 0.11) * r * 1.02, sin(a + s * 0.11) * r * 1.02), Vector3(0.13, r * 0.10, r * 0.13), T.lightened(0.06), Vector3(a, 0, 0))
	k.tube(Vector3(0.112, 0, 0), Vector3(0.118, 0, 0), r * 0.74, r * 0.74, T.lightened(0.08) if kind != 4 else Color(0.9, 0.15, 0.13), 20)
	k.tube(Vector3(0.119, 0, 0), Vector3(0.128, 0, 0), r * 0.70, r * 0.66, R, 20)
	k.tube(Vector3(0.129, 0, 0), Vector3(0.132, 0, 0), r * 0.58, r * 0.58, Color(0.20, 0.21, 0.26) if kind != 8 else Color(0.08, 0.10, 0.18), 20)
	match kind:
		4:
			for i in 10:
				var a := TAU * i / 10.0
				k.box(Vector3(0.138, 0, 0) + Vector3(0, cos(a), sin(a)) * r * 0.33, Vector3(0.025, r * 0.62, r * 0.07), Color(0.36, 0.37, 0.43), Vector3(a, 0, 0))
		5:
			for i in 16:
				var a := TAU * i / 16.0
				k.box(Vector3(0.138, 0, 0) + Vector3(0, cos(a), sin(a)) * r * 0.33, Vector3(0.012, r * 0.62, r * 0.030), R, Vector3(a + (0.35 if i % 2 else -0.35), 0, 0))
		6:
			for i in 6:
				var a := TAU * i / 6.0
				k.ball(Vector3(0.138, cos(a) * r * 0.36, sin(a) * r * 0.36), Vector3(0.016, r * 0.21, r * 0.21), Color(1.0, 0.97, 0.98) if i % 2 else Color(1.0, 0.62, 0.78), Vector3.ZERO, 9, 6)
		7:
			for i in 6:
				var a := TAU * i / 6.0
				k.tube(Vector3(0.13, cos(a) * r * 0.40, sin(a) * r * 0.40), Vector3(0.150, cos(a) * r * 0.40, sin(a) * r * 0.40), r * 0.07, r * 0.06, INK, 7)
		_:
			for i in 5:
				var a := TAU * i / 5.0
				var d := Vector3(0, cos(a), sin(a))
				k.box(Vector3(0.14, 0, 0) + d * r * 0.33, Vector3(0.03, r * 0.62, r * 0.20), R if kind != 3 else Color.from_hsv(i / 5.0, 0.75, 1.0), Vector3(a, 0, 0))
	k.tube(Vector3(0.12, 0, 0), Vector3(0.165, 0, 0), r * 0.17, r * 0.13, R.darkened(0.12) if kind != 6 else Color(1.0, 0.80, 0.2), 10)
	return k.commit(null, 1.2 if kind == 8 else 0.0)


# ------------------------------------------------------------------------------------- the parts
static func _lit(col: Color, alpha := 1.0) -> StandardMaterial3D:
	var m := Kit.flat(col)
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.vertex_color_use_as_albedo = true
		m.render_priority = 105
	return m


## A bar that follows the shape of the nose (or of the tail): out = how far before it
func _bar(k: Kit, line: Array, dir: float, w: float, y0: float, y1: float, out: float, deep: float, col: Color, from := 0, to := 8) -> void:
	for m in range(from, to):
		var a := Vector3(-w * 0.94 + m * w * 0.235, 0, 0)
		var b := a + Vector3(w * 0.235, 0, 0)
		var za := (float(line[m]) + out) * dir
		var zb := (float(line[m + 1]) + out) * dir
		var n := Vector3((zb - za) * -dir, 0, (b.x - a.x)).normalized() * Vector3(1, 1, dir)
		var A := func(y: float, d: float) -> Vector3: return Vector3(a.x, y, za - d * dir)
		var B := func(y: float, d: float) -> Vector3: return Vector3(b.x, y, zb - d * dir)
		k.quad(A.call(y0, 0.0), B.call(y0, 0.0), B.call(y1, 0.0), A.call(y1, 0.0), n, col)
		k.quad(A.call(y1, 0.0), B.call(y1, 0.0), B.call(y1, deep), A.call(y1, deep), Vector3.UP, col)
		k.quad(A.call(y0, 0.0), B.call(y0, 0.0), B.call(y0, deep), A.call(y0, deep), Vector3.DOWN, col.darkened(0.3))
		if m == from:
			k.quad(A.call(y0, 0.0), A.call(y1, 0.0), A.call(y1, deep), A.call(y0, deep), Vector3.LEFT, col)
		if m == to - 1:
			k.quad(B.call(y0, 0.0), B.call(y1, 0.0), B.call(y1, deep), B.call(y0, deep), Vector3.RIGHT, col)


func _build(g: Dictionary) -> void:
	var k := Kit.new()
	k.box(Vector3(0, 0.45, 0), Vector3(0.02, 0.02, 0.02), INK)        # never empty
	var col := body_colour(car)
	var w: float = g["w"]
	var nose: Array = g["nose"]
	var tail: Array = g["tail"]
	var Z: float = nose[4]
	var Y := -float(tail[4])
	var pipes: Array = []
	var by := 0.24 if car.model != "" or car.style == "e46" else 0.40
	match int(kit.get("front", 0)):
		1:
			_bar(k, nose, 1.0, w, by, by + 0.24, 0.07, 0.30, col)
			_bar(k, nose, 1.0, w, by + 0.05, by + 0.18, 0.085, 0.05, INK, 2, 6)
			for sg: float in [-1.0, 1.0]:
				k.tube(Vector3(sg * w * 0.70, by + 0.13, nose[1] + 0.02), Vector3(sg * w * 0.70, by + 0.13, float(nose[1]) + 0.15), 0.055, 0.055, Color(1.0, 0.95, 0.70), 10)
		2:
			_bar(k, nose, 1.0, w, by - 0.02, by + 0.02, 0.24, 0.55, INK)
			_bar(k, nose, 1.0, w, by + 0.02, by + 0.04, 0.25, 0.10, Color(0.92, 0.14, 0.12))
			_bar(k, nose, 1.0, w, by + 0.04, by + 0.24, 0.06, 0.30, col)
			for i in 5:
				k.box(Vector3((i - 2) * w * 0.19, by + 0.14, Z + 0.07), Vector3(0.03, 0.15, 0.06), INK)
			for sg: float in [-1.0, 1.0]:
				k.box(Vector3(sg * w * 0.97, by + 0.20, float(nose[0]) - 0.02), Vector3(0.02, 0.20, 0.36), INK, Vector3(0.25, 0, sg * -0.25))
		3:
			for y: float in [by + 0.10, by + 0.42]:
				k.tube(Vector3(-w * 0.72, y, Z + 0.16), Vector3(w * 0.72, y, Z + 0.16), 0.045, 0.045, CHROME, 9)
				for sg: float in [-1.0, 1.0]:
					k.tube(Vector3(sg * w * 0.72, y, Z + 0.16), Vector3(sg * w * 0.94, y, float(nose[0]) + 0.02), 0.045, 0.045, CHROME, 9)
			for sg: float in [-1.0, 1.0]:
				k.tube(Vector3(sg * w * 0.38, by - 0.02, Z + 0.10), Vector3(sg * w * 0.38, by + 0.62, Z + 0.17), 0.045, 0.045, CHROME, 9)
				k.tube(Vector3(sg * w * 0.38, by + 0.56, Z + 0.10), Vector3(sg * w * 0.38, by + 0.56, Z + 0.26), 0.12, 0.12, INK, 14)
				k.tube(Vector3(sg * w * 0.38, by + 0.56, Z + 0.262), Vector3(sg * w * 0.38, by + 0.56, Z + 0.272), 0.10, 0.10, Color(1.0, 0.86, 0.30), 14)
			k.tube(Vector3(-w * 0.38, by + 0.62, Z + 0.17), Vector3(w * 0.38, by + 0.62, Z + 0.17), 0.045, 0.045, CHROME, 9)
			k.box(Vector3(0, by + 0.12, Z + 0.14), Vector3(0.40, 0.18, 0.18), Color(0.85, 0.16, 0.14))      # winch
		4:
			_bar(k, nose, 1.0, w, by + 0.08, by + 0.22, 0.10, 0.30, CHROME)
			_bar(k, nose, 1.0, w, by + 0.135, by + 0.165, 0.11, 0.02, CHROME.darkened(0.35))
			for sg: float in [-1.0, 1.0]:
				k.ball(Vector3(sg * w * 0.42, by + 0.20, float(nose[2 if sg < 0 else 6]) + 0.12), Vector3(0.06, 0.16, 0.06), CHROME)
		5:
			_bar(k, nose, 1.0, w, by, by + 0.30, 0.07, 0.30, Color(0.55, 0.08, 0.12), 1, 7)
			for m in range(2, 14):
				var x := (m - 7.5) * w * 0.70 / 6.0
				var f := clampf((x + w * 0.94) / (w * 0.235), 0.0, 7.99)
				var z := lerpf(nose[int(f)], nose[int(f) + 1], f - int(f)) + 0.085
				for s: float in [1.0, -1.0]:
					var y := by + 0.15 + s * 0.15
					k._tri(Vector3(x - w * 0.055, y, z), Vector3(x + w * 0.055, y, z), Vector3(x, y - s * 0.15, z + 0.03), Vector3(0, 0, 1), Vector3(0, 0, 1), Vector3(0, 0, 1), Color(0.99, 0.98, 0.95))
			for sg: float in [-1.0, 1.0]:                     # and eyes over them
				k.ball(Vector3(sg * w * 0.34, by + 0.46, Z + 0.02), Vector3(0.13, 0.11, 0.07), Color(0.99, 0.99, 0.97), Vector3.ZERO, 12, 8)
				k.ball(Vector3(sg * w * 0.31, by + 0.45, Z + 0.085), Vector3(0.045, 0.055, 0.02), INK, Vector3.ZERO, 9, 6)
				k.box(Vector3(sg * w * 0.34, by + 0.575, Z + 0.05), Vector3(0.28, 0.05, 0.09), col.darkened(0.25), Vector3(0, 0, sg * 0.35))
		6:
			for i in 7:                                      # curved blade
				var a := -0.75 + i * 0.25
				var b := a + 0.25
				var P := func(q: float, x: float) -> Vector3: return Vector3(x, by + 0.28 + sin(q) * 0.42, Z + 0.62 - cos(q) * 0.40 + 0.10)
				k.quad(P.call(a, -w * 1.18), P.call(a, w * 1.18), P.call(b, w * 1.18), P.call(b, -w * 1.18), Vector3(0, -sin(a) * 0.5, 1).normalized(), Color(1.0, 0.52, 0.10) if i > 0 else Color(0.30, 0.32, 0.36))
			for i in 8:
				k.box(Vector3((i - 3.5) * w * 0.30, by + 0.70, Z + 0.45), Vector3(w * 0.15, 0.09, 0.03), INK if i % 2 else Color(1.0, 0.85, 0.15))
			for sg: float in [-1.0, 1.0]:
				k.box(Vector3(sg * w * 0.40, by + 0.16, Z + 0.12), Vector3(0.10, 0.12, 0.45), Color(0.30, 0.32, 0.36))
	match int(kit.get("rear", 0)):
		1:
			_bar(k, tail, -1.0, w, by, by + 0.24, 0.06, 0.30, col)
			_bar(k, tail, -1.0, w, by + 0.02, by + 0.10, 0.075, 0.05, INK, 2, 6)
			pipes = [[-0.40, 0.055], [0.40, 0.055]]
		2:
			_bar(k, tail, -1.0, w, by + 0.08, by + 0.26, 0.05, 0.30, col)
			_bar(k, tail, -1.0, w, by - 0.02, by + 0.08, 0.10, 0.45, INK, 1, 7)
			for i in 7:
				k.box(Vector3((i - 3) * w * 0.20, by + 0.02, Y - 0.10), Vector3(0.025, 0.20, 0.36), INK)
			pipes = [[-0.62, 0.06], [-0.46, 0.06], [0.46, 0.06], [0.62, 0.06]]
		3:
			k.tube(Vector3(-w * 0.9, by + 0.10, Y - 0.10), Vector3(w * 0.9, by + 0.10, Y - 0.10), 0.05, 0.05, CHROME, 9)
			k.tube(Vector3(0, by + 0.52, Y - 0.02), Vector3(0, by + 0.52, Y - 0.24), 0.34, 0.34, INK, 18)
			k.tube(Vector3(0, by + 0.52, Y - 0.235), Vector3(0, by + 0.52, Y - 0.25), 0.21, 0.19, CHROME, 14)
			k.tube(Vector3(0, by + 0.52, Y - 0.25), Vector3(0, by + 0.52, Y - 0.27), 0.07, 0.06, Color(0.9, 0.2, 0.15), 9)
		4:
			_bar(k, tail, -1.0, w, by + 0.08, by + 0.22, 0.09, 0.30, CHROME)
			_bar(k, tail, -1.0, w, by + 0.135, by + 0.165, 0.10, 0.02, CHROME.darkened(0.35))
			pipes = [[-0.55, 0.05], [0.55, 0.05]]
		5:
			_bar(k, tail, -1.0, w, by, by + 0.22, 0.05, 0.30, INK)
			for sg: float in [-1.0, 1.0]:
				var q := Vector3(sg * w * 0.42, by + 0.24, Y)
				k.tube(q + Vector3(0, 0, 0.10), q + Vector3(0, 0, -0.22), 0.13, 0.17, Color(0.62, 0.65, 0.72), 14)
				k.tube(q + Vector3(0, 0, -0.22), q + Vector3(0, 0, -0.40), 0.17, 0.12, Color(0.85, 0.30, 0.16), 14)
				k.tube(q + Vector3(0, 0, -0.401), q + Vector3(0, 0, -0.41), 0.09, 0.09, Color(1.0, 0.80, 0.25), 12)
				_flames.append([q + Vector3(0, 0, -0.40), 0.13])
	for q: Array in pipes:
		var x: float = q[0] * w
		var f := clampf((x + w * 0.94) / (w * 0.235), 0.0, 7.99)
		var z := -lerpf(tail[int(f)], tail[int(f) + 1], f - int(f))
		k.tube(Vector3(x, by + 0.02, z + 0.12), Vector3(x, by + 0.02, z - 0.14), q[1], q[1], CHROME, 11)
		k.tube(Vector3(x, by + 0.02, z - 0.141), Vector3(x, by + 0.02, z - 0.146), q[1] * 0.75, q[1] * 0.75, INK, 11)
		if _flames.size() < 4:
			_flames.append([Vector3(x, by + 0.02, z - 0.14), q[1] * 1.1])
	if _flames.is_empty():
		_flames = [[Vector3(-w * 0.4, by + 0.02, Y), 0.07], [Vector3(w * 0.4, by + 0.02, Y), 0.07]]
	_wing(k, g, col)
	_roof(k, g)
	if int(kit.get("engine", 0)) >= 2:                       # the engine looks out of the bonnet
		var z: float = g["hi"].z * 0.66
		var y := top_at(g, z)
		k.box(Vector3(0, y + 0.03, z), Vector3(0.44, 0.10, 0.52), Color(0.36, 0.38, 0.44))
		k.box(Vector3(0, y + 0.15, z), Vector3(0.30, 0.18, 0.40), CHROME)
		for i in 4:
			for sg: float in [-1.0, 1.0]:
				k.tube(Vector3(sg * 0.15, y + 0.06, z - 0.16 + i * 0.11), Vector3(sg * 0.26, y + 0.20, z - 0.18 + i * 0.11), 0.028, 0.034, CHROME.darkened(0.15), 7)
		k.box(Vector3(0, y + 0.27, z + 0.02), Vector3(0.34, 0.09, 0.34), Color(0.90, 0.16, 0.13))
		k.box(Vector3(0, y + 0.27, z + 0.192), Vector3(0.28, 0.06, 0.01), INK)
	if int(kit.get("nitro", 0)) > 0 and int(kit.get("roof", 0)) == 0 and car.style == "e46":
		pass
	k.commit(self, 0.0, 170.0)
	_lamps(g)
	_under(g)
	_fire()
	if kit.get("paint") is int and kit["paint"] == PAINTS.size():
		for m: ShaderMaterial in skin(car):
			_hue.append([m, 0.10, false])


func _wing(k: Kit, g: Dictionary, col: Color) -> void:
	var w: float = g["w"]
	var z: float = g["lo"].z + 0.26
	var y := top_at(g, z)
	for q: float in [0.36, 0.46]:                            # on the highest place of the boot
		y = maxf(y, top_at(g, g["lo"].z + q))
	match int(kit.get("wing", 0)):
		1:
			k.box(Vector3(0, y + 0.08, z - 0.06), Vector3(w * 1.55, 0.045, 0.24), col, Vector3(-0.18, 0, 0))
			for sg: float in [-1.0, 1.0]:
				k.box(Vector3(sg * w * 0.62, y + 0.03, z), Vector3(0.05, 0.12, 0.16), col)
		2, 3:
			var n := int(kit["wing"]) - 1
			for i in n:
				var h := y + 0.36 + i * 0.30
				k.box(Vector3(0, h, z - 0.10 - i * 0.06), Vector3(w * (1.85 + 0.15 * i), 0.045, 0.36), INK if i == 0 else col, Vector3(-0.22, 0, 0))
				k.box(Vector3(0, h + 0.04, z - 0.27 - i * 0.06), Vector3(w * (1.85 + 0.15 * i), 0.05, 0.03), Color(0.92, 0.14, 0.12))
				for sg: float in [-1.0, 1.0]:
					k.box(Vector3(sg * w * (0.925 + 0.075 * i), h, z - 0.10 - i * 0.06), Vector3(0.03, 0.24, 0.44), col if i == 0 else INK)
			for sg: float in [-1.0, 1.0]:
				k.box(Vector3(sg * w * 0.45, y + 0.14 + 0.15 * (n - 1), z - 0.06), Vector3(0.04, 0.44 + 0.30 * (n - 1), 0.14), Color(0.5, 0.52, 0.58), Vector3(0.1, 0, 0))
		4:
			for sg: float in [-1.0, 1.0]:
				var x := sg * w * 0.80
				var a := Vector3(x, y - 0.10, z + 0.95)
				var b := Vector3(x, y - 0.12, z - 0.22)
				var c := Vector3(x + sg * 0.08, y + 0.42, z - 0.34)
				for o: float in [-0.025, 0.025]:
					k._tri(a + Vector3(o, 0, 0), b + Vector3(o, 0, 0), c + Vector3(o, 0, 0), Vector3(signf(o), 0, 0), Vector3(signf(o), 0, 0), Vector3(signf(o), 0, 0), col)
				k.quad(b + Vector3(-0.025, 0, 0), b + Vector3(0.025, 0, 0), c + Vector3(0.025, 0, 0), c + Vector3(-0.025, 0, 0), Vector3.FORWARD, CHROME)
				for h: float in [0.10, 0.22]:
					k.tube(Vector3(x + sg * 0.03, y + h - 0.06, z - 0.24 - h * 0.2), Vector3(x + sg * 0.03, y + h - 0.06, z - 0.36 - h * 0.2), 0.055, 0.02, Color(1.0, 0.25, 0.15), 10)


func _roof(k: Kit, g: Dictionary) -> void:
	var z := 0.0                                             # the highest place of the cabin
	var y := 0.0
	for i in range(8, 25):
		if g["top"][i] > y + 0.02:
			y = g["top"][i]
			z = lerpf(g["lo"].z, g["hi"].z, i / 32.0)
	z -= 0.25
	y = maxf(y, 1.0)
	var w: float = g["w"]
	match int(kit.get("roof", 0)):
		1:
			for q: float in [0.35, -0.55]:
				k.tube(Vector3(-w * 0.62, y + 0.07, z + q), Vector3(w * 0.62, y + 0.07, z + q), 0.022, 0.022, CHROME, 7)
				for sg: float in [-1.0, 1.0]:
					k.box(Vector3(sg * w * 0.60, y - 0.02, z + q), Vector3(0.04, 0.20, 0.06), INK)
			k.ball(Vector3(0.05, y + 0.14, z - 0.05), Vector3(0.29, 0.045, 1.25), Color(1.0, 0.86, 0.35), Vector3(0.03, 0.06, 0), 16, 10)
			k.ball(Vector3(0.05, y + 0.150, z - 0.05), Vector3(0.075, 0.045, 1.22), Color(0.95, 0.30, 0.35), Vector3(0.03, 0.06, 0), 14, 10)
			k.box(Vector3(0.0, y + 0.26, z - 1.12), Vector3(0.02, 0.18, 0.12), Color(0.2, 0.6, 0.8), Vector3(0.4, 0, 0))
		2:
			for sg: float in [-1.0, 1.0]:
				k.tube(Vector3(sg * w * 0.45, y - 0.03, z + 0.35), Vector3(sg * w * 0.52, y + 0.36, z + 0.32), 0.16, 0.008, INK, 4)
				k.tube(Vector3(sg * w * 0.45, y - 0.02, z + 0.39), Vector3(sg * w * 0.51, y + 0.28, z + 0.36), 0.105, 0.006, Color(1.0, 0.60, 0.72), 4)
		3:
			var a := Vector3(0, y - 0.03, z + 0.45)
			var b := Vector3(0, y - 0.03, z - 0.42)
			for i in 6:
				var f0 := i / 6.0
				var f1 := (i + 1) / 6.0
				var P := func(f: float) -> Vector3: return Vector3(0, y + 0.52 * sin(f * PI * 0.5), z + 0.45 - f * 0.95 + 0.12 * f * f)
				for o: float in [-0.04, 0.04]:
					var O := Vector3(o, 0, 0)
					k._tri(P.call(f0) + O * (1.0 - f0), P.call(f1) + O * (1.0 - f1), b.lerp(a, 0.3 * (1.0 - f0)) + O, O.normalized(), O.normalized(), O.normalized(), Color(0.45, 0.50, 0.60))
		4:
			k.box(Vector3(0, y + 0.12, z + 0.15), Vector3(0.66, 0.22, 0.20), Color(1.0, 0.84, 0.15))
			k.box(Vector3(0, y + 0.015, z + 0.15), Vector3(0.72, 0.05, 0.26), INK)
			for sg: float in [-1.0, 1.0]:
				var l := Kit.text(self, "TAXI", Vector3(0, y + 0.12, z + 0.15 + sg * 0.105), 0.20, INK, false, 60.0)
				l.outline_size = 0
				l.rotation.y = 0.0 if sg > 0.0 else PI
		5:
			k.box(Vector3(0, y + 0.02, z + 0.1), Vector3(0.30, 0.06, 0.30), INK)
			_beacon = Node3D.new()
			add_child(_beacon)
			_beacon.position = Vector3(0, y + 0.13, z + 0.1)
			var b2 := Kit.new()
			b2.tube(Vector3(0, -0.08, 0), Vector3(0, 0.07, 0), 0.11, 0.09, Color(1.0, 0.58, 0.08), 14)
			b2.box(Vector3(0.05, 0, 0), Vector3(0.12, 0.11, 0.14), Color(1.0, 0.95, 0.55))
			b2.commit(_beacon, 1.0, 120.0)
			var ray := MeshInstance3D.new()
			ray.mesh = _cone(3.2, 0.10, 0.75, 0.5)
			ray.material_override = _lit(Color(1.0, 0.60, 0.12), 0.5)
			_beacon.add_child(ray)
			ray.rotation.y = PI * 0.5
		6:
			for sg: float in [-1.0, 1.0]:
				var a := Vector3(sg * w * 0.42, y - 0.02, z + 0.35)
				var BR := Color(0.52, 0.34, 0.20)
				k.tube(a, a + Vector3(sg * 0.16, 0.30, 0), 0.035, 0.030, BR, 8)
				k.tube(a + Vector3(sg * 0.16, 0.30, 0), a + Vector3(sg * 0.12, 0.62, -0.05), 0.030, 0.015, BR, 8)
				k.tube(a + Vector3(sg * 0.10, 0.19, 0), a + Vector3(sg * 0.06, 0.38, 0.12), 0.024, 0.012, BR, 7)
				k.tube(a + Vector3(sg * 0.16, 0.32, 0), a + Vector3(sg * 0.34, 0.50, 0.02), 0.026, 0.012, BR, 7)
			k.ball(Vector3(0, 0.62, float(g["nose"][4]) + 0.06), Vector3.ONE * 0.15, Color(0.95, 0.14, 0.13), Vector3.ZERO, 12, 8)
		7:
			k.tube(Vector3(0, y - 0.02, z), Vector3(0, y + 0.12, z), 0.05, 0.05, Color(0.45, 0.30, 0.18), 8)
			for i in 3:
				k.tube(Vector3(0, y + 0.10 + i * 0.20, z), Vector3(0, y + 0.40 + i * 0.20, z), 0.33 - i * 0.08, 0.05, Color(0.16, 0.50, 0.24).lightened(0.05 * i), 11)
			for i in 14:
				var a := i * 2.4
				var h := i / 14.0
				k.ball(Vector3(cos(a) * (0.27 - h * 0.18), y + 0.16 + h * 0.52, z + sin(a) * (0.27 - h * 0.18)), Vector3.ONE * 0.032, [Color(0.95, 0.2, 0.2), Color(1.0, 0.82, 0.25), Color(0.3, 0.6, 1.0)][i % 3], Vector3.ZERO, 6, 4)
			k.ball(Vector3(0, y + 0.84, z), Vector3.ONE * 0.06, Color(1.0, 0.85, 0.2), Vector3.ZERO, 5, 3)


## Light that gets lost in the distance: a cone along +z
static func _cone(l: float, r0: float, r1: float, a: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 14:
		var q := []
		for j in 2:
			var t := TAU * (i + j) / 14.0
			q.append([Vector3(cos(t) * r0, sin(t) * r0, 0), Vector3(cos(t) * r1, sin(t) * r1, l)])
		for e: Array in [[q[0][0], a], [q[1][0], a], [q[1][1], 0.0], [q[0][0], a], [q[1][1], 0.0], [q[0][1], 0.0]]:
			st.set_color(Color(1, 1, 1, e[1]))
			st.add_vertex(e[0])
	return st.commit()


func _lamps(g: Dictionary) -> void:
	var i := int(kit.get("lights", 0))
	if i == 0:
		return
	var col: Color = NEON[i - 1][1]
	var glass := _lit(col.lightened(0.25))
	var ray := _lit(col, 0.4)
	_beams = Node3D.new()
	add_child(_beams)
	var e: Vector3 = g["eye"]
	for sg: float in [-1.0, 1.0]:
		var m := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.115
		s.height = 0.23
		s.radial_segments = 14
		s.rings = 7
		m.mesh = s
		m.scale.z = 0.35
		m.material_override = glass
		m.visibility_range_end = 170.0
		add_child(m)
		m.position = Vector3(sg * e.x, e.y, e.z + 0.02)
		var r := MeshInstance3D.new()
		r.mesh = _cone(6.5, 0.10, 0.95, 0.42)
		r.material_override = ray
		r.visibility_range_end = 120.0
		_beams.add_child(r)
		r.position = Vector3(sg * e.x, e.y, e.z + 0.05)
		r.rotation = Vector3(0.06, sg * 0.05, 0)
	if i == NEON.size():
		_hue.append([glass, 0.25, false])
		_hue.append([ray, 0.25, false])


func _under(g: Dictionary) -> void:
	var i := int(kit.get("glow", 0))
	if i == 0:
		return
	var col: Color = NEON[i - 1][1]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w: float = g["w"]
	var c := Vector3(0, 0, (g["hi"].z + g["lo"].z) * 0.5)
	var hl: float = (g["hi"].z - g["lo"].z) * 0.5
	var N := 28
	for j in N:
		var q := []
		for d in 2:
			var t := TAU * (j + d) / N
			var u := Vector3(signf(cos(t)) * pow(absf(cos(t)), 0.55), 0, signf(sin(t)) * pow(absf(sin(t)), 0.55))
			q.append([c + u * Vector3(w * 0.9, 0, hl * 0.92), c + u * Vector3(w + 0.75, 0, hl + 0.75)])
		for e: Array in [[c, 0.55], [q[0][0], 0.85], [q[1][0], 0.85], [q[0][0], 0.85], [q[0][1], 0.0], [q[1][1], 0.0], [q[0][0], 0.85], [q[1][1], 0.0], [q[1][0], 0.85]]:
			st.set_color(Color(1, 1, 1, e[1]))
			st.add_vertex(e[0])
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = _lit(col, 0.8)
	m.visibility_range_end = 130.0
	m.name = "Under"
	add_child(m)
	m.position.y = 0.09
	var tube := _lit(col.lightened(0.2))
	for sg: float in [-1.0, 1.0]:
		var b := MeshInstance3D.new()
		var x := BoxMesh.new()
		x.size = Vector3(0.05, 0.05, hl * 1.05)
		b.mesh = x
		b.material_override = tube
		b.visibility_range_end = 130.0
		add_child(b)
		b.position = Vector3(sg * w * 0.93, 0.27, c.z)
	if i == NEON.size():
		_hue.append([m.material_override, 0.45, true])
		_hue.append([tube, 0.45, true])


func _fire() -> void:
	var l: Array = []
	for q: Array in _flames:
		var n := Node3D.new()
		add_child(n)
		n.position = q[0]
		n.rotation.y = PI
		for e: Array in [[Color(1.0, 0.45, 0.08), 1.0, 1.0], [Color(0.45, 0.75, 1.0), 0.55, 0.6]]:
			var m := MeshInstance3D.new()
			m.mesh = _cone(1.5 * e[2], q[1] * e[1], q[1] * 0.25, 1.0)
			m.material_override = _lit(e[0], 0.9)
			m.visibility_range_end = 120.0
			n.add_child(m)
		n.visible = false
		l.append(n)
	_flames = l


func _process(delta: float) -> void:
	_t += delta
	if not is_instance_valid(car):
		return
	for q: Array in _hue:
		var h := Color.from_hsv(fmod(_t * q[1], 1.0) if not q[2] else floorf(fmod(_t * 3.0, 8.0)) / 8.0, 0.80, 1.0)
		if q[0] is ShaderMaterial:
			q[0].set_shader_parameter("to_c" if q[0].get_shader_parameter("use_vertex") else "albedo", h)
		else:
			q[0].albedo_color = h
	var real: bool = car is VehicleBody3D
	var on: bool = not real or car.driven or car.has_meta("show")
	if _beams:
		_beams.visible = on
	if _beacon:
		_beacon.rotation.y += delta * 5.0
	var f: bool = real and car.nitro_on or not real and car.get_meta("fire", false) or real and car.has_meta("flame")
	for n: Node3D in _flames:
		n.visible = f
		if f:
			n.scale = Vector3(1, 1, 0.75 + 0.45 * randf())
