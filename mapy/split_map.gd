extends SceneTree
## Called by map_parts.py. Puts the changed pieces of a town (city/part_<map>_l0, _l1, _fine, _col.glb) among those that scripts/map_stream.gd
## loads around the player: city/parts/<map>/<piece>.res (one mesh each), index.json (what and where) and col.scn (the ground and the
## walls, always loaded). part_<map>.txt says which pieces are new and which are gone; "whole" = the town is made from nothing.
func _scene(p: String) -> Node3D:
	return (load(p) as PackedScene).instantiate() if ResourceLoader.exists(p) else Node3D.new()


func _place(n: Node3D, q: Node3D) -> Transform3D:
	var t := q.transform
	var p := q.get_parent()
	while p != n and p is Node3D:
		t = p.transform * t
		p = p.get_parent()
	return t


func _initialize():
	for mp in OS.get_cmdline_user_args():
		var dir := "res://city/parts/%s" % mp
		var real := ProjectSettings.globalize_path(dir) + "/"
		DirAccess.make_dir_recursive_absolute(real)
		var todo: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://city/part_%s.txt" % mp))
		var index := {}                                              # name of the file -> its line
		if todo["whole"]:
			for f in DirAccess.get_files_at(dir):
				DirAccess.remove_absolute(real + f)
		else:
			for e: Array in JSON.parse_string(FileAccess.get_file_as_string(dir + "/index.json")):
				index[e[0]] = e
		for q: Array in [["c_", todo["city"]], ["l_", todo["city"]], ["c_", todo["gone"]], ["l_", todo["gone"]], ["f_", todo["fine"]], ["f_", todo["gone_fine"]]]:
			for n: String in q[1]:
				var f: String = q[0] + n.trim_prefix("city_").replace("-", "m")
				index.erase(f)
				if FileAccess.file_exists(real + f + ".res"):
					DirAccess.remove_absolute(real + f + ".res")
		var low := {}                                                # names of the pieces that have a light copy for the distance
		for kind in ["_l1", "_l0", "_fine"]:
			var n := _scene("res://city/part_%s%s.glb" % [mp, kind])
			for q in n.find_children("*", "MeshInstance3D", true, false):
				var mi := q as MeshInstance3D
				var f := ({"_l1": "l_", "_l0": "c_", "_fine": "f_"}[kind] as String) + String(mi.name).trim_prefix("city_").replace("-", "m")
				for i in mi.mesh.get_surface_count():
					mi.mesh.surface_set_material(i, null)
				var e := ResourceSaver.save(mi.mesh, dir + "/" + f + ".res", ResourceSaver.FLAG_COMPRESS)
				assert(e == OK)
				if kind == "_l1":
					low[String(mi.name)] = f
					continue
				var t := _place(n, mi)
				var b: AABB = t * mi.mesh.get_aabb()
				index[f] = [f, String(mi.name), 1 if kind == "_fine" else 0, [t.origin.x, t.origin.y, t.origin.z], [b.position.x, b.position.y, b.position.z, b.end.x, b.end.y, b.end.z], low.get(String(mi.name), "") if kind == "_l0" else ""]
				assert(t.basis.is_equal_approx(Basis()))
			n.free()
		var col: Node3D
		if todo["whole"]:
			col = Node3D.new()
			col.name = "Ground"
		else:
			col = (load(dir + "/col.scn") as PackedScene).instantiate()
		for g: String in todo["gone_col"]:
			if col.has_node(NodePath(g)):
				col.get_node(NodePath(g)).free()
		var n := _scene("res://city/part_%s_col.glb" % mp)
		for q in n.find_children("*", "CollisionShape3D", true, false):       # the walls are bodies of their own beside the pieces
			var was := q as CollisionShape3D
			var nm := String(was.get_parent().name)
			if col.has_node(NodePath(nm)):
				col.get_node(NodePath(nm)).free()
			var s := StaticBody3D.new()
			s.name = nm
			col.add_child(s)
			s.owner = col
			s.transform = _place(n, was)
			var k := CollisionShape3D.new()
			var sh := ConcavePolygonShape3D.new()
			sh.set_faces((was.shape as ConcavePolygonShape3D).get_faces())
			sh.backface_collision = (was.shape as ConcavePolygonShape3D).backface_collision
			k.shape = sh
			s.add_child(k)
			k.owner = col
		n.free()
		var walls := col.get_child_count()
		assert(walls > 50)
		var ps := PackedScene.new()
		ps.pack(col)
		ResourceSaver.save(ps, dir + "/col.scn", ResourceSaver.FLAG_COMPRESS)
		col.free()
		var out: Array = index.values()
		out.sort_custom(func(a, b): return a[2] < b[2] or a[2] == b[2] and a[0] < b[0])
		var j := FileAccess.open(dir + "/index.json", FileAccess.WRITE)
		j.store_string(JSON.stringify(out))
		j.close()
		print("[n] ", mp, " pieces ", out.size(), " walls ", walls)
	quit()
