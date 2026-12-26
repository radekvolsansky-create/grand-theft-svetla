extends RefCounted
## The table of the fastest laps. Everybody keeps a copy; the copies meet through the same brokers as the friends (a kept message),
## so no server of ours and no key in the game. Whoever has a better row sends the joined table back.

const Wire := preload("res://scripts/net/wire.gd")
const FILE := "user://okruh_casy.json"
const MOST := 16                          # for one circuit
const LONG := 4096                        # bytes of a sealed table at most

static var _d := {}                       # {"me": "a1b2…", "rows": [{i, n, t, c}]}
static var _ask := false


static func _load() -> Dictionary:
	if _d.is_empty():
		_d = {"me": Crypto.new().generate_random_bytes(5).hex_encode(), "rows": []}
		if FileAccess.file_exists(FILE):
			var r = JSON.parse_string(FileAccess.get_file_as_string(FILE))
			if r is Dictionary and r.get("rows") is Array:
				_d["me"] = str(r.get("me", _d["me"])).left(10)
				_d["rows"] = _clean(r["rows"])
		_save()
	return _d


static func _save() -> void:
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_d))


## Rows from outside made safe: sensible times, names with letters only, one row for one person
static func _clean(l: Array) -> Array:
	var best := {}
	for r in l:
		if not r is Dictionary or not (r.get("t") is float or r.get("t") is int):
			continue
		var t := float(r["t"])
		if not is_finite(t) or t < 50.0 or t > 3000.0:
			continue
		var n := Wire.clean_nick(str(r.get("n", "")))
		if not Wire.own_names:
			n = Wire.safe_nick(n)
		var row := {"i": str(r.get("i", "")).left(10), "n": n if n != "" else "Hráč", "t": snappedf(t, 0.001), "c": Wire.clean_nick(str(r.get("c", "")).left(16))}
		if int(r.get("k", 1)) == 2:                      # the short circuit
			row["k"] = 2
		var key: String = row["i"] + row["n"] + str(row.get("k", 1))
		if not best.has(key) or best[key]["t"] > t:
			best[key] = row
	var out: Array = best.values()
	out.sort_custom(func(a, b): return a["t"] < b["t"])
	var many := {1: 0, 2: 0}
	return out.filter(func(q):
		many[int(q.get("k", 1))] += 1
		return many[int(q.get("k", 1))] <= MOST)


## which = 1 the long circuit, 2 the short one, 0 both
static func table(which := 0) -> Array:
	var d := _load()
	var out: Array = []
	for r: Dictionary in d["rows"]:
		if which > 0 and int(r.get("k", 1)) != which:
			continue
		var q := r.duplicate()
		q["mine"] = r["i"] == d["me"]
		out.append(q)
	return out


static func _party():
	return load("res://scripts/net/net.gd").me


static func ask() -> void:
	_load()


static func add(t: float, car: String, which := 1) -> void:
	var d := _load()
	var p = _party()
	var nick: String = p.nick if is_instance_valid(p) and p.nick != "" else "Hráč"
	d["rows"] = _clean(d["rows"] + [{"i": d["me"], "n": nick, "t": t, "c": car, "k": which}])
	_save()
	if is_instance_valid(p):
		p.send_laps()


static func pack() -> PackedByteArray:
	return JSON.stringify(_load()["rows"]).to_utf8_buffer()


## A table came. True = ours knows more, it should be sent back
static func join(b: PackedByteArray) -> bool:
	var r = JSON.parse_string(b.get_string_from_utf8())
	if not r is Array:
		return false
	var d := _load()
	var theirs := _clean(r)
	var sum := _clean(d["rows"] + theirs)
	if JSON.stringify(sum) != JSON.stringify(d["rows"]):
		d["rows"] = sum
		_save()
	return JSON.stringify(sum) != JSON.stringify(theirs)
