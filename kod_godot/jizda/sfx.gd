extends RefCounted
## Sound helpers. All sounds are synthesised by tools/make_sounds.py.

static var _cache := {}


static func stream(name: String, loop := false) -> AudioStreamWAV:
	var key := name + ("#loop" if loop else "")
	if _cache.has(key):
		return _cache[key]
	var s: AudioStreamWAV = load("res://assets/sounds/%s.wav" % name)
	if loop:
		s = s.duplicate()
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate)
	_cache[key] = s
	return s


static func player3d(parent: Node3D, name: String, loop: bool, db := 0.0, unit := 8.0) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream(name, loop)
	p.volume_db = db
	p.unit_size = unit
	p.max_distance = 160.0
	p.bus = "Zvuky"
	parent.add_child(p)
	return p


## Fire-and-forget positional sound.
static func play_at(world: Node, pos: Vector3, name: String, db := 0.0, pitch := 1.0) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream(name)
	p.volume_db = db
	p.pitch_scale = pitch
	p.unit_size = 10.0
	p.max_distance = 200.0
	p.bus = "Zvuky"
	world.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()


## Fire-and-forget non-positional sound (UI, mission cues).
static func play_ui(parent: Node, name: String, db := 0.0, pitch := 1.0) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = stream(name)
	p.bus = "Zvuky"
	p.volume_db = db
	p.pitch_scale = pitch
	parent.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
