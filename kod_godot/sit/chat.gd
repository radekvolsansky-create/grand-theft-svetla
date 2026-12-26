extends CanvasLayer
## Written messages between the players. Enter on a computer, the speech bubble on a phone (the line is at the top there, above the keyboard). Everybody in the party sees them (settings: "chat" switches it off).

const Settings := preload("res://scripts/settings.gd")
const MAX := 120
const Touch := preload("res://scripts/touch_controls.gd")

var main
var party
var open := false
var _line: LineEdit
var _row: HBoxContainer
var _box: VBoxContainer
var _tip: Label
var _rows: Array = []                 # [Label, seconds left]
var _taken: Array = []                # keyboard events lent from the actions while somebody writes
var _heard := {}                      # who wrote when
var _same := {}                      # the last one of each friend: it comes through both brokers
var _wait := 0.0


func _ready() -> void:
	layer = 25
	_box = VBoxContainer.new()
	_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_box.offset_left = 24
	_box.offset_right = 760
	_box.offset_top = -560
	_box.offset_bottom = -210
	_box.alignment = BoxContainer.ALIGNMENT_END
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	_tip = _label("", Color(1, 0.88, 0.45))
	_tip.visible = false
	_line = LineEdit.new()
	_line.max_length = MAX
	_line.custom_minimum_size = Vector2(0, 46)
	_line.add_theme_font_size_override("font_size", 24)
	_line.keep_editing_on_text_submit = true
	_line.context_menu_enabled = false
	_line.text_submitted.connect(_done)
	_line.focus_exited.connect(func(): if open: _close())
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 10)
	_row.visible = false
	_box.add_child(_row)
	_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row.add_child(_line)
	if Touch.wanted():
		_line.custom_minimum_size.y = 76
		_line.add_theme_font_size_override("font_size", 32)
		_line.virtual_keyboard_enabled = true
		for b: Array in [["Poslat", func(): _done(_line.text)], ["Zavřít", _close]]:
			var n := Button.new()
			n.text = b[0]
			n.focus_mode = Control.FOCUS_NONE                 # the keyboard must not go away under the finger
			n.custom_minimum_size = Vector2(140, 76)
			n.add_theme_font_size_override("font_size", 28)
			n.pressed.connect(b[1])
			_row.add_child(n)
		_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		_box.offset_left = 330
		_box.offset_right = -330
		_box.offset_top = 150
		_box.offset_bottom = 400
		_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	party.chat.connect(_came)


func _exit_tree() -> void:
	_give_back()


func _label(t: String, c := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 24)
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08))
	l.add_theme_constant_override("outline_size", 8)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(l)
	return l


func _process(delta: float) -> void:
	_wait -= delta
	for r: Array in _rows.duplicate():
		r[1] -= delta
		r[0].visible = open or r[1] > 0.0
		r[0].modulate.a = 1.0 if open else clampf(r[1], 0.0, 1.0)


# ------------------------------------------------------------------------------------- writing
## May somebody write now? The bubble on the phone is shown by this too.
func ready_to_write() -> bool:
	return party.active() and Settings.v("chat") and not main.mission.in_dialogue() and not (main.games and (main.games.menu_open or main.games.active and main.games.active.has_method("choices")))


func _unhandled_input(e: InputEvent) -> void:
	if open or not e is InputEventKey or not e.pressed or e.echo or not e.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		return
	if not ready_to_write():
		return
	get_viewport().set_input_as_handled()
	start()


func _input(e: InputEvent) -> void:
	if open and e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_close()


func start() -> void:
	_tip.text = "" if Touch.wanted() else "Enter – poslat všem     Esc – zavřít"
	_line.placeholder_text = "napiš zprávu…"
	_line.text = ""
	_tip.visible = true
	_row.visible = true
	if not open:
		open = true
		for a in InputMap.get_actions():             # letters must not drive the car
			if a.begins_with("ui_"):
				continue
			for ev in InputMap.action_get_events(a):
				if ev is InputEventKey:
					InputMap.action_erase_event(a, ev)
					_taken.append([a, ev])
			if Input.is_action_pressed(a):
				Input.action_release(a)
	_line.edit.call_deferred()


func _give_back() -> void:
	for t: Array in _taken:
		if InputMap.has_action(t[0]):
			InputMap.action_add_event(t[0], t[1])
	_taken.clear()


func _close() -> void:
	open = false
	_tip.visible = false
	_row.visible = false
	if _line.is_editing():
		_line.unedit()
	_give_back()


func _done(t: String) -> void:
	t = clean(t)
	if t != "":
		if _wait > 0.0:
			_tip.text = "Ještě chviličku…"
			return
		_wait = 0.6
		while t.to_utf8_buffer().size() > 400:
			t = t.left(-1)
		var d := PackedByteArray([67, randi() & 255, randi() & 255, randi() & 255])       # a number of its own: the same words can be sent twice
		d.append_array(t.to_utf8_buffer())
		party.send_chat(d)
		add(party.nick, t, Color(0.8, 1.0, 0.8))
		if party.peers.is_empty():
			add("", "Zatím tu nikdo další není.", Color(0.8, 0.8, 0.8))
	_close()


## One line, no control characters
static func clean(t: String) -> String:
	var out := ""
	for i in mini(t.length(), MAX):
		var c := t.unicode_at(i)
		if c >= 32 and c != 127 and not (c >= 0x80 and c < 0xA0) and not (c >= 0x200B and c <= 0x200F) and not (c >= 0x2028 and c <= 0x202E) and not (c >= 0x2066 and c <= 0x2069):
			out += String.chr(c)
	return out.strip_edges()


# ------------------------------------------------------------------------------------- reading
func _came(q, d: PackedByteArray) -> void:
	if not Settings.v("chat"):
		return
	if d.size() < 5 or d[0] != 67 or _same.get(q.pid) == d:
		return
	_same[q.pid] = d
	var now := Time.get_ticks_msec()
	if now - int(_heard.get(q.pid, -9999)) < 300:
		return
	_heard[q.pid] = now
	var t := clean(d.slice(4).get_string_from_utf8())
	if t != "":
		add(q.nick, t, q.color.lightened(0.3))


func add(who: String, t: String, c: Color) -> void:
	var l := _label((who + ":  " if who != "" else "") + t, c)
	_box.move_child(l, _tip.get_index())
	_rows.append([l, 14.0])
	if _rows.size() > 7:
		_rows.pop_front()[0].queue_free()
