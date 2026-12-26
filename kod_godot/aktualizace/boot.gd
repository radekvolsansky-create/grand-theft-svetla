extends Control
## First scene: puts on the update that is already here, looks for a newer one, downloads it, then opens the menu.
## Nothing else from the game may be loaded here – what is loaded before the update stays old.
##
## update.json next to the packs: {"base": "0.9.4", "version": 12, "name": "0.9.5", "note": "…",
##   "pc": {"full": {"parts": ["full_pc.0"], "size": 123, "sha256": "…"}, "patch": {…}}, "android": {…}}

const DIR := "user://update/"
const SPARE := "user://servers.json"
const SURE := "user://update/installed.json"

var _label: Label
var _bar: ProgressBar
var _http: HTTPRequest
var _here := {}

## A private trial: a pack that travels with the starter (test.pck) and lies over the full version until the public one is as new.
const TRIAL := 76


func _ready() -> void:
	if not OS.has_feature("mobile") and DisplayServer.get_name() != "headless":       # picture of the window and in the task bar
		var pic := Image.new()
		if pic.load_svg_from_buffer(FileAccess.get_file_as_bytes("res://icon.svg"), 2.0) == OK:
			DisplayServer.set_icon(pic)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.36, 0.70, 0.90)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(bg)
	_label = Label.new()
	_label.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 44)
	_label.add_theme_color_override("font_outline_color", Color(0.1, 0.1, 0.15))
	_label.add_theme_constant_override("outline_size", 14)
	add_child(_label)
	_bar = ProgressBar.new()
	_bar.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM)
	_bar.offset_left = -360
	_bar.offset_right = 360
	_bar.offset_top = -190
	_bar.offset_bottom = -140
	_bar.visible = false
	add_child(_bar)
	_run.call_deferred()


static func base() -> Dictionary:                       # {"base": "0.9.4", "version": 11, "url": "https://…/"}
	var d = JSON.parse_string(FileAccess.get_file_as_string("res://update_base.json"))
	return d if d is Dictionary else {}


func _run() -> void:
	var b := base()
	var side := "android" if OS.has_feature("android") else "pc"
	var starter := not ResourceLoader.exists("res://menu.tscn")          # the small file for friends: brings no game, fetches it
	_here = {"base": "" if starter else str(b.get("base", "")), "version": 0 if starter else int(b.get("version", 0)), "name": b.get("name", b.get("base", "")), "full": "", "patch": ""}
	var old = JSON.parse_string(FileAccess.get_file_as_string(SURE)) if FileAccess.file_exists(SURE) else null
	if old is Dictionary and int(old.get("version", 0)) > int(_here["version"]) and (old.get("full", "") != "" or old.get("base") == _here["base"]) and _whole(old):
		_here = old
	else:                                                   # leftovers under an older full version
		_sweep([])
	var url: String = b.get("url", "")
	if OS.has_environment("UPDATE_TEST"):
		url = OS.get_environment("UPDATE_TEST")
	elif DisplayServer.get_name() == "headless":
		url = ""
	var trial := _trial()
	var from := _servers(url)
	while not from.is_empty():
		var good := false
		for u: String in from:                              # the first one that answers and gives everything
			_label.text = "Hledám aktualizaci…"
			var m = await _json(u + "update.json?t=%d" % (int(Time.get_unix_time_from_system()) / 30))      # GitHub keeps the old answer for five minutes
			if not m is Dictionary:
				continue
			_learn(m)
			good = true
			if trial != "" and _here["base"] != "" and int(m.get("version", 0)) < TRIAL:
				break
			if m.get(side) is Dictionary and int(m.get("version", 0)) > int(_here["version"]):
				good = await _bring(u, m, m[side])
			if good:
				break
		if good or _here["base"] != "":
			break
		await _ask("Hra se nestáhla.\nJe zapnutý internet?", "ZKUSIT ZNOVU")
	if int(_here["version"]) >= TRIAL:
		trial = ""
	for k in ["full", "patch"]:
		if k == "patch" and trial != "":
			continue
		if _here.get(k, "") != "" and not ProjectSettings.load_resource_pack(DIR + _here[k], true):
			DirAccess.remove_absolute(SURE)
			_label.text = "Aktualizace je poškozená, příště se stáhne znovu."
			await get_tree().create_timer(2.5).timeout
	Engine.set_meta("version", _here.get("name", ""))
	if trial != "":
		if ProjectSettings.load_resource_pack(trial, true):
			Engine.set_meta("version", "ZKUŠEBNÍ")
		else:
			_label.text = "Zkušební balíček se nenačetl."
			await get_tree().create_timer(2.5).timeout
	if ResourceLoader.exists("res://menu.tscn"):
		get_tree().change_scene_to_file("res://menu.tscn")
	else:
		await _ask("Hra se nestáhla.\nJe zapnutý internet?", "ZKUSIT ZNOVU")
		get_tree().reload_current_scene()


## Our server and the spare ones, for the day when it does not work. The list of the spare ones comes with every update.json ("mirrors").
func _servers(url: String) -> Array:
	if url == "":
		return []
	var out := [url]
	if OS.has_environment("UPDATE_TEST") and not OS.has_environment("UPDATE_MIRRORS"):
		return out
	var l = JSON.parse_string(FileAccess.get_file_as_string(SPARE)) if FileAccess.file_exists(SPARE) else null
	if l is Array:
		for u in l:
			if u is String and not u in out:
				out.append(u)
	return out


func _learn(m: Dictionary) -> void:
	if not m.get("mirrors") is Array:
		return
	var l := []
	for u in m["mirrors"]:
		if u is String and (u.begins_with("https://") or OS.has_environment("UPDATE_MIRRORS")) and u.ends_with("/") and l.size() < 5:
			l.append(u)
	var f := FileAccess.open(SPARE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(l))


func _trial() -> String:
	var side_by := OS.get_executable_path().get_base_dir().path_join("test.pck")
	if not OS.has_feature("mobile") and FileAccess.file_exists(side_by):
		return side_by
	if not OS.has_feature("mobile") or not FileAccess.file_exists("res://test.pck"):
		return ""
	var a := FileAccess.open("res://test.pck", FileAccess.READ)
	var to := "user://test.pck"
	var mark := FileAccess.get_file_as_string("res://test_id.txt")
	if FileAccess.file_exists(to) and FileAccess.get_file_as_string("user://test_id.txt") == mark:
		return to
	var b := FileAccess.open(to, FileAccess.WRITE)
	if b == null:
		return ""
	while a.get_position() < a.get_length():
		b.store_buffer(a.get_buffer(1 << 20))
	b.close()
	var c := FileAccess.open("user://test_id.txt", FileAccess.WRITE)
	c.store_string(mark)
	return to


func _whole(d: Dictionary) -> bool:
	for k in ["full", "patch"]:
		if d.get(k, "") != "" and not FileAccess.file_exists(DIR + str(d[k])):
			return false
	return true


func _sweep(but: Array) -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for f in DirAccess.get_files_at(DIR):
			if not f in but:
				DirAccess.remove_absolute(DIR + f)


## A question with one button. Any button of a controller, Enter, a click or a touch will do; on a computer it goes on by itself after a while.
func _ask(s: String, button: String) -> void:
	_bar.visible = false
	_label.text = s
	var k := Button.new()
	k.text = button
	k.add_theme_font_size_override("font_size", 44)
	k.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM)
	k.offset_left = -380
	k.offset_right = 380
	k.offset_top = -230
	k.offset_bottom = -120
	add_child(k)
	k.grab_focus()
	_yes = OS.has_environment("UPDATE_TEST")
	_asking = true
	k.pressed.connect(func(): _yes = true)
	var left := 15.0
	while not _yes:
		await get_tree().process_frame
		if not OS.has_feature("mobile"):                # not on a phone, it may be on mobile data
			left -= get_process_delta_time()
			k.text = "%s  (%d)" % [button, ceili(maxf(left, 0.0))]
			_yes = _yes or left <= 0.0
	_asking = false
	k.queue_free()


var _yes := false
var _asking := false


func _input(e: InputEvent) -> void:
	if _asking and (e is InputEventJoypadButton or e is InputEventKey or e is InputEventScreenTouch) and e.is_pressed():
		_yes = true
		get_viewport().set_input_as_handled()


## {"full": {parts, size, sha256}, "patch": {…}} – the full pack only when the big version differs from ours
func _bring(url: String, m: Dictionary, p: Dictionary) -> bool:
	var next := {"base": m["base"], "version": int(m["version"]), "name": m.get("name", ""), "full": _here["full"], "patch": ""}
	if m["base"] != _here["base"]:
		if not p.get("full") is Dictionary:
			return false
		await _ask("Hra se teď stáhne z internetu (%d MB).\nNejlíp přes wifi, trvá to pár minut." % (int(p["full"]["size"]) / 1048576), "STÁHNOUT HRU")
		next["full"] = "full_%s.pck" % str(m["base"])
		if not await _download(url, m, p["full"], next["full"]):
			return false
	if p.get("patch") is Dictionary and not (p["patch"]["parts"] as Array).is_empty():
		next["patch"] = "update_%d.pck" % int(m["version"])
		if not await _download(url, m, p["patch"], next["patch"]):
			return false
	var s := FileAccess.open(SURE, FileAccess.WRITE)
	if s == null:
		return false
	s.store_string(JSON.stringify(next))
	s.close()
	_sweep(["installed.json", next["full"], next["patch"]])
	_here = next
	_bar.visible = false
	_label.text = "Hotovo!"
	return true


func _json(url: String) -> Variant:
	var h := HTTPRequest.new()
	h.timeout = 5.0
	add_child(h)
	if h.request(url) != OK:
		return null
	var r: Array = await h.request_completed
	h.queue_free()
	return JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8()) if r[0] == HTTPRequest.RESULT_SUCCESS and r[1] == 200 else null


## False when anything went wrong – the game then starts as it was. A finished part stays for the next try.
func _download(url: String, m: Dictionary, p: Dictionary, file: String) -> bool:
	DirAccess.make_dir_recursive_absolute(DIR)
	var tmp := DIR + "new.tmp"
	var out := FileAccess.open(tmp, FileAccess.WRITE)
	if out == null:
		return false
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	_bar.visible = true
	_bar.max_value = float(p.get("size", 1))
	var done := 0
	for part: String in p["parts"]:
		if part.contains("/") or part.contains(".."):
			return false
		var ok := false
		for tries in 3:
			_http = HTTPRequest.new()
			_http.download_file = DIR + "part.tmp"
			_http.download_chunk_size = 1 << 18
			_http.use_threads = true
			add_child(_http)
			if _http.request(url + part) != OK:
				_http.queue_free()
				break
			var res := []
			_http.request_completed.connect(func(a, b, _c, _d): res.append_array([a, b]))
			var last := 0
			var quiet := 0.0
			while res.is_empty() and quiet < 20.0:
				await get_tree().process_frame
				var n := _http.get_downloaded_bytes()
				quiet = 0.0 if n != last else quiet + get_process_delta_time()
				last = n
				_bar.value = done + n
				_label.text = "Stahuji hru %s\n%d z %d MB\n\n%s" % [m.get("name", ""), (done + n) / 1048576, int(p["size"]) / 1048576, m.get("note", "")]
			_http.cancel_request()
			_http.queue_free()
			if res.size() == 2 and res[0] == HTTPRequest.RESULT_SUCCESS and res[1] == 200:
				ok = true
				break
		if not ok:
			out.close()
			DirAccess.remove_absolute(tmp)
			_label.text = "Aktualizace se nestáhla, zkusím to příště."
			await get_tree().create_timer(1.5).timeout
			return false
		var f := FileAccess.open(DIR + "part.tmp", FileAccess.READ)
		while f.get_position() < f.get_length():
			var buf := f.get_buffer(1 << 20)
			ctx.update(buf)
			out.store_buffer(buf)
			done += buf.size()
		f.close()
	out.close()
	DirAccess.remove_absolute(DIR + "part.tmp")
	if ctx.finish().hex_encode() != str(p["sha256"]):
		DirAccess.remove_absolute(tmp)
		return false
	if FileAccess.file_exists(DIR + file):
		DirAccess.remove_absolute(DIR + file)
	return DirAccess.rename_absolute(tmp, DIR + file) == OK
