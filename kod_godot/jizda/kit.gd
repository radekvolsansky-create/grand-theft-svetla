extends RefCounted
## Little modelling kit for the mini-games: boxes, balls and tubes in flat colours merged into one mesh.

static var _mats := {}
var _st := SurfaceTool.new()
var t := Transform3D.IDENTITY          # applied to everything that is added


func _init() -> void:
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)


## glow lifts the colour where no sun gets in (indoors)
static func mat(glow := 0.0) -> ShaderMaterial:
	if not _mats.has(glow):
		var m := ShaderMaterial.new()
		m.shader = load("res://city/toon_obj.gdshader")
		m.set_shader_parameter("use_vertex", true)
		m.set_shader_parameter("glow", glow)
		_mats[glow] = m
	return _mats[glow]


static func flat(col: Color, alpha := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.no_depth_test = false
		m.render_priority = 105
	return m


func _tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, col: Color) -> void:
	if (b - a).cross(c - a).dot(na + nb + nc) > 0.0:
		_tri(a, c, b, na, nc, nb, col)
		return
	var l := col.srgb_to_linear()
	for k in [[a, na], [b, nb], [c, nc]]:
		_st.set_color(l)
		_st.set_normal((t.basis * k[1]).normalized())
		_st.add_vertex(t * k[0])


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
	_tri(a, b, c, n, n, n, col)
	_tri(a, c, d, n, n, n, col)


func box(c: Vector3, s: Vector3, col: Color, rot := Vector3.ZERO) -> void:
	var b := Basis.from_euler(rot)
	var h := s * 0.5
	for ax in 3:
		for sg: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = sg
			var u := Vector3.ZERO
			var v := Vector3.ZERO
			u[(ax + 1) % 3] = h[(ax + 1) % 3]
			v[(ax + 2) % 3] = h[(ax + 2) % 3]
			var o := n * h
			quad(c + b * (o - u - v), c + b * (o + u - v), c + b * (o + u + v), c + b * (o - u + v), b * n, col)


func ball(c: Vector3, r: Vector3, col: Color, rot := Vector3.ZERO, seg := 10, rings := 7) -> void:
	var b := Basis.from_euler(rot)
	for j in rings:
		for i in seg:
			var P := []
			var N := []
			for q: Vector2 in [Vector2(i, j), Vector2(i + 1, j), Vector2(i + 1, j + 1), Vector2(i, j + 1)]:
				var f := PI * q.y / rings
				var a := TAU * q.x / seg
				var d := Vector3(sin(f) * cos(a), cos(f), sin(f) * sin(a))
				P.append(c + b * (d * r))
				N.append((b * (d / r)).normalized())
			_tri(P[0], P[1], P[2], N[0], N[1], N[2], col)
			_tri(P[0], P[2], P[3], N[0], N[2], N[3], col)


## Tube from a to b, radius ra -> rb
func tube(a: Vector3, b: Vector3, ra: float, rb: float, col: Color, seg := 9, caps := true) -> void:
	var w := (b - a).normalized()
	var u := w.cross(Vector3(0.31, 0.17, 0.93)).normalized()
	var v := w.cross(u)
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var d0 := u * cos(a0) + v * sin(a0)
		var d1 := u * cos(a1) + v * sin(a1)
		_tri(a + d0 * ra, a + d1 * ra, b + d1 * rb, d0, d1, d1, col)
		_tri(a + d0 * ra, b + d1 * rb, b + d0 * rb, d0, d1, d0, col)
		if caps:
			_tri(a, a + d0 * ra, a + d1 * ra, -w, -w, -w, col)
			_tri(b, b + d0 * rb, b + d1 * rb, w, w, w, col)


func commit(parent: Node3D, glow := 0.0, vis := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _st.commit()
	mi.material_override = mat(glow)
	mi.visibility_range_end = vis
	if parent:
		parent.add_child(mi)
	return mi


## Lettering in the drawn style
static func text(parent: Node3D, s: String, p: Vector3, size: float, col := Color(0.99, 0.97, 0.9), billboard := true, vis := 90.0) -> Label3D:
	var l := Label3D.new()
	l.text = s
	l.font_size = 72
	l.pixel_size = size / 72.0
	l.modulate = col
	l.outline_modulate = Color(0.10, 0.09, 0.12)
	l.outline_size = 20
	if billboard:
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.render_priority = 110
		l.outline_render_priority = 109
	else:
		l.double_sided = false
		l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	l.visibility_range_end = vis
	l.position = p
	parent.add_child(l)
	return l


## A word that jumps up and fades, comic style
static func pop(world: Node3D, s: String, p: Vector3, size := 0.7, col := Color(1.0, 0.85, 0.2), life := 0.9) -> void:
	var l := text(world, s, Vector3.ZERO, size, col)
	l.global_position = p
	l.rotation.z = randf_range(-0.3, 0.3)
	l.scale = Vector3.ONE * 0.3
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector3.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "global_position", p + Vector3.UP * 1.5, life)
	tw.tween_property(l, "modulate:a", 0.0, 0.2)
	tw.parallel().tween_property(l, "outline_modulate:a", 0.0, 0.2)
	tw.tween_callback(l.queue_free)


static func confetti(world: Node3D, p: Vector3, amount := 90) -> void:
	for col: Color in [Color(0.95, 0.3, 0.3), Color(1.0, 0.8, 0.2), Color(0.3, 0.6, 0.95), Color(0.4, 0.8, 0.4)]:
		var c := CPUParticles3D.new()
		c.one_shot = true
		c.explosiveness = 0.9
		c.amount = amount / 4
		c.lifetime = 2.6
		c.direction = Vector3.UP
		c.spread = 55.0
		c.initial_velocity_min = 5.0
		c.initial_velocity_max = 10.0
		c.gravity = Vector3(0, -6.0, 0)
		c.angular_velocity_min = -400.0
		c.angular_velocity_max = 400.0
		var q := QuadMesh.new()
		q.size = Vector2(0.16, 0.10)
		q.material = flat(col)
		c.mesh = q
		world.add_child(c)
		c.global_position = p
		c.emitting = true
		c.finished.connect(c.queue_free)
