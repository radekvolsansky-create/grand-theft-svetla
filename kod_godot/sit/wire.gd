extends RefCounted
## What goes over the network when playing together: party codes, keys, sealed packets and their binary layout.
##   packet = version (1) | IV (16) | AES-256-CBC (n × 16) | first 16 bytes of HMAC-SHA256 over everything before
## Everything that comes in is untrusted: open() and the read_* functions return null / {} for anything odd and clamp every value.

const VERSION := 1
const MAX_PACKET := 512
const ITER := 12000                     # makes guessing of codes slow; see tests/net for the time it takes
const HELLO := 1
const STATE := 2
const BYE := 3
const CARS := 4                         # the traffic of whoever drives it for the others (traffic.gd)
const CHAT := 6                         # a written message, sealed once more (chat.gd)
const TAKE := 5                         # one of those cars was taken by a player
const KIT := 7                          # what is changed on the car he drives (tuning.gd)
const KIT_SIZE := 18
const Tuning := preload("res://scripts/tuning.gd")
const STATE_SIZE := 45
const BYE_CTR := 0xFFFFFFFF

const MAPS := ["praha", "svetla", "namesti", "praha_k", "phuket", "praha_m"]
const MENU := 255
## how the player moves; the order is part of the protocol, add only at the end
enum {HIDDEN, FOOT, CAR, HELI, ZLIN, DC3, KART, SCOOTER, TRACTOR, BOAT, TRAM, SKI, TRAIN, RIDE}
const MODES := 14
const STYLES := ["sedan", "police", "truck", "e46", "sim"]
const MODELS := ["", "brouk", "dodavka", "sedan_psx", "kupe", "suv_psx", "sedan", "hatchback", "suv", "pickup", "taxi", "muscle", "muscle2",
	"sports", "roadster", "van", "ambulance", "police", "police_suv", "brouk_1300", "shelby", "superb", "torino", "doge", "lorry", "touran", "mixer"]
const GREETS := ["Ahoj!", "Pojď za mnou!", "Super!", "Počkej!"]
const LETTERS := "abcdefghijklmnopqrstuvwxyzáčďéěíňóřšťúůýžäöüôľĺŕ0123456789 "

## Words that are written without diacritics, none is the beginning of another one (the keyboard finishes them by itself)
const WORDS := ["ANANAS", "AUTO", "BALON", "BANAN", "BARVA", "BOROVICE", "BOUDA", "BRAMBORA", "BRUSLE", "BUBEN", "BUDKA", "CESTA",
	"CIBULE", "CITRON", "CUKR", "DANEK", "DOMEK", "DORT", "DRAK", "DUHA", "FAZOLE", "FIALKA", "FONTANA", "FOTBAL",
	"GARAGE", "GUMA", "HODINY", "HOKEJ", "HOLUB", "HORA", "HOUBA", "HRAD", "HRUSKA", "HUDBA", "JABLKO", "JAHODA",
	"JARO", "JELEN", "JEZERO", "KABAT", "KAKAO", "KAMEN", "KAPR", "KOCOUR", "KOLO", "KOMETA", "KOPEC", "KORUNA",
	"KOSTKA", "KOTVA", "KOZA", "KRABICE", "KRTEK", "KUFR", "KYTARA", "LABUT", "LAMPA", "LANOVKA", "LETADLO", "LIMONADA",
	"LISKA", "LODIVOD", "LOPATA", "LOUKA", "MAJAK", "MALINA", "MAPA", "MEDVED", "MELOUN", "MOTOR", "MOTYL", "MRAK",
	"MRKEV", "OBLAK", "OBRAZ", "OCEAN", "OHNOSTROJ", "OKURKA", "OPICE", "ORCHESTR", "OREL", "OVOCE", "PAPOUSEK", "PARNIK",
	"PASTELKA", "PEKAR", "PERNIK", "PLACHTA", "PLOT", "POHAR", "POLE", "POTOK", "PRALES", "RADNICE", "RAKETA", "ROBOT",
	"ROSA", "RUKAVICE", "RYBA", "SALAT", "SANTA", "SEDLO", "SEKERA", "SKOKAN", "SLON", "SLUNCE", "SOKOL", "SOVA",
	"STADION", "STAN", "STROM", "SVETR", "TABULE", "TELEFON", "TRAKTOR", "TRUBKA", "TYGR", "VEVERKA", "VIOLKA", "VLAK",
	"VLOCKA", "VODA", "VOLANT", "VRANA", "ZAHRADA", "ZEBRA", "ZMRZLINA", "ZVON"]
## Everybody can meet everybody, so names come only from this list; anything else that arrives is shown as "Hráč"
const NAMES := ["Daněk", "Ježek", "Liška", "Sova", "Zajíc", "Medvěd", "Veverka", "Kocour", "Jezevec", "Srnka", "Krtek", "Bobr", "Tygr", "Slon", "Žirafa", "Papoušek",
	"Delfín", "Tučňák", "Lev", "Panda", "Koala", "Pejsek", "Kočka", "Myška", "Žába", "Motýl", "Beruška", "Čáp", "Orel", "Drak", "Robot", "Pirát", "Princezna", "Rytíř", "Závodník", "Pilot"]
const PLAIN := {"Á": "A", "Č": "C", "Ď": "D", "É": "E", "Ě": "E", "Í": "I", "Ň": "N", "Ó": "O", "Ř": "R", "Š": "S", "Ť": "T", "Ú": "U", "Ů": "U", "Ý": "Y", "Ž": "Z"}


## Where somebody is and what he is doing. One object is reused for sending, one for each packet that came.
class State:
	var ms := 0                  # clock of the sender, 16 bits
	var map := MENU
	var mode := 0
	var pos := Vector3.ZERO
	var rot := Vector3.ZERO      # Euler YXZ, radians
	var speed := 0.0             # m/s, forwards positive
	var floor_ := true
	var siren := false
	var blink := 0               # -1 left, 1 right, 2 both
	var horn := false
	var repainted := false
	var bohemia := false
	var top := true              # soft top up
	var greet := 0               # which one | serial number << 3
	var style := 0
	var model := 0
	var paint := Color.BLACK
	var wheels := 0              # 0 the original ones, 1.. = kind + 1 from the garage

	func same_vehicle(o: State) -> bool:
		return mode == o.mode and style == o.style and model == o.model and wheels == o.wheels and repainted == o.repainted and bohemia == o.bohemia and paint.to_rgba32() == o.paint.to_rgba32()


# ------------------------------------------------------------------------------------- names and codes
static func clean_nick(s: String) -> String:
	var out := ""
	for i in mini(s.length(), 64):
		var c := s[i]
		if LETTERS.contains(c.to_lower()) and not (c == " " and (out == "" or out.ends_with(" "))):
			out += c
		if out.length() == 16:
			break
	return out.strip_edges()


static var own_names := true          # off together with the written messages: names of the others only from the list


static func safe_nick(s: String) -> String:
	var w := s.split(" ")
	return s if w[0] in NAMES and (w.size() == 1 or w.size() == 2 and w[1].is_valid_int() and w[1].length() <= 3) else "Hráč"


static func new_code() -> String:
	var b := Crypto.new().generate_random_bytes(8)
	return "%s-%s-%04d" % [WORDS[b[0] % WORDS.size()], WORDS[b[1] % WORDS.size()], b.decode_u32(4) % 10000]


## The code as it should be written, "" when it is not a code
static func clean_code(s: String) -> String:
	var t := ""
	for i in mini(s.length(), 64):
		var c := s[i].to_upper()
		c = PLAIN.get(c, c)
		if c >= "A" and c <= "Z" or c >= "0" and c <= "9":
			t += c
	var out := ""
	for n in 2:
		var hit := ""
		for w: String in WORDS:
			if t.begins_with(w):
				hit = w
				break
		if hit == "":
			return ""
		out += hit + "-"
		t = t.substr(hit.length())
	return out + t if t.length() == 4 and t.is_valid_int() and not t.contains("-") and not t.contains("+") else ""


# ------------------------------------------------------------------------------------- keys and sealing
## PBKDF2-HMAC-SHA256 (one block). Takes a moment: call it in a thread.
static func keys(code: String) -> Dictionary:
	var c := Crypto.new()
	var pw := code.to_utf8_buffer()
	var u := "gts-parta-1".to_utf8_buffer()
	u.append_array([0, 0, 0, 1])
	u = c.hmac_digest(HashingContext.HASH_SHA256, pw, u)
	var a := u.decode_s64(0)
	var b := u.decode_s64(8)
	var d := u.decode_s64(16)
	var e := u.decode_s64(24)
	for i in ITER - 1:
		u = c.hmac_digest(HashingContext.HASH_SHA256, pw, u)
		a ^= u.decode_s64(0)
		b ^= u.decode_s64(8)
		d ^= u.decode_s64(16)
		e ^= u.decode_s64(24)
	u.encode_s64(0, a)
	u.encode_s64(8, b)
	u.encode_s64(16, d)
	u.encode_s64(24, e)
	var k := func(what: String) -> PackedByteArray: return c.hmac_digest(HashingContext.HASH_SHA256, u, what.to_utf8_buffer())
	return {"topic": "gts1/" + (k.call("topic") as PackedByteArray).hex_encode().left(32), "enc": k.call("enc"), "mac": k.call("mac")}


static var _c := Crypto.new()
static var _aes := AESContext.new()


static func seal(k: Dictionary, plain: PackedByteArray) -> PackedByteArray:
	var pad := 16 - plain.size() % 16
	var p := plain.duplicate()
	var n := p.size()
	p.resize(n + pad)
	for i in pad:
		p[n + i] = pad
	var iv := _c.generate_random_bytes(16)
	_aes.start(AESContext.MODE_CBC_ENCRYPT, k["enc"], iv)
	var out := PackedByteArray([VERSION])
	out.append_array(iv)
	out.append_array(_aes.update(p))
	_aes.finish()
	out.append_array(_c.hmac_digest(HashingContext.HASH_SHA256, k["mac"], out).slice(0, 16))
	return out


## The content of a packet, empty when it is not ours or was changed on the way
static func open(k: Dictionary, d: PackedByteArray, most := MAX_PACKET) -> PackedByteArray:
	var n := d.size()
	if n < 49 or n > most or (n - 33) % 16 != 0 or d[0] != VERSION:
		return PackedByteArray()
	var mac := _c.hmac_digest(HashingContext.HASH_SHA256, k["mac"], d.slice(0, n - 16)).slice(0, 16)
	if not _c.constant_time_compare(mac, d.slice(n - 16)):
		return PackedByteArray()
	_aes.start(AESContext.MODE_CBC_DECRYPT, k["enc"], d.slice(1, 17))
	var p := _aes.update(d.slice(17, n - 16))
	_aes.finish()
	var pad := p[p.size() - 1]
	if pad < 1 or pad > 16:
		return PackedByteArray()
	p.resize(p.size() - pad)
	return p


# ------------------------------------------------------------------------------------- layout
static func _head(type: int, sid: int, ctr: int, size: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(size)
	b[0] = type
	b.encode_s64(1, sid)
	b.encode_u32(9, ctr)
	return b


static func bye(sid: int) -> PackedByteArray:
	return _head(BYE, sid, BYE_CTR, 13)


static func _ang(a: float) -> int:
	return clampi(roundi(wrapf(a, -PI, PI) / PI * 32767.0), -32767, 32767)


static func state(sid: int, ctr: int, s: State) -> PackedByteArray:
	var b := _head(STATE, sid, ctr, STATE_SIZE)
	b.encode_u16(13, s.ms & 0xFFFF)
	b[15] = s.map
	b[16] = s.mode
	b.encode_float(17, s.pos.x)
	b.encode_float(21, s.pos.y)
	b.encode_float(25, s.pos.z)
	b.encode_s16(29, _ang(s.rot.x))
	b.encode_s16(31, _ang(s.rot.y))
	b.encode_s16(33, _ang(s.rot.z))
	b.encode_s16(35, clampi(roundi(s.speed * 100.0), -32000, 32000))
	b[37] = int(s.floor_) | int(s.siren) << 1 | (s.blink & 3) << 2 | int(s.horn) << 4 | int(s.repainted) << 5 | int(s.bohemia) << 6 | int(s.top) << 7
	b[38] = s.greet & 0xFF
	b[39] = s.style
	b[40] = s.model
	b[41] = s.paint.r8
	b[42] = s.paint.g8
	b[43] = s.paint.b8
	b[44] = s.wheels
	return b


## Fills `s`; false when the packet makes no sense
static func read_state(b: PackedByteArray, s: State) -> bool:
	if b.size() != STATE_SIZE or b[0] != STATE:
		return false
	var p := Vector3(b.decode_float(17), b.decode_float(21), b.decode_float(25))
	if not p.is_finite():
		return false
	s.ms = b.decode_u16(13)
	s.map = b[15] if b[15] < MAPS.size() else MENU
	s.mode = b[16] if b[16] < MODES else HIDDEN
	s.pos = p.clamp(Vector3(-6000, -400, -6000), Vector3(6000, 2500, 6000))
	s.rot = Vector3(b.decode_s16(29), b.decode_s16(31), b.decode_s16(33)) * (PI / 32767.0)
	s.speed = clampf(b.decode_s16(35) * 0.01, -120.0, 120.0)
	var f := b[37]
	s.floor_ = f & 1 != 0
	s.siren = f & 2 != 0
	s.blink = [0, 1, 2, -1][(f >> 2) & 3]
	s.horn = f & 16 != 0
	s.repainted = f & 32 != 0
	s.bohemia = f & 64 != 0
	s.top = f & 128 != 0
	s.greet = b[38]
	s.style = b[39] if b[39] < STYLES.size() else 0
	s.model = b[40] if b[40] < MODELS.size() else 0
	s.paint = Color8(b[41], b[42], b[43])
	s.wheels = b[44] if b[44] <= 3 else 0
	return true


## cars: [index, position, rotation, speed, blinker]
static func traffic(sid: int, ctr: int, ms: int, map: int, c: Vector3, cars: Array) -> PackedByteArray:
	var b := _head(CARS, sid, ctr, 29 + cars.size() * 13)
	b.encode_u16(13, ms & 0xFFFF)
	b[15] = map
	b[16] = cars.size()
	b.encode_float(17, c.x)
	b.encode_float(21, c.y)
	b.encode_float(25, c.z)
	var i := 29
	for e: Array in cars:
		b[i] = e[0]
		for k in 3:
			b.encode_s16(i + 1 + k * 2, clampi(roundi((e[1][k] - c[k]) * 50.0), -32767, 32767))
		b.encode_s16(i + 7, _ang(e[2].y))
		b.encode_s8(i + 9, clampi(roundi(e[2].x * 200.0), -127, 127))
		b.encode_s8(i + 10, clampi(roundi(e[2].z * 200.0), -127, 127))
		b.encode_s8(i + 11, clampi(roundi(e[3] * 4.0), -127, 127))
		b.encode_s8(i + 12, e[4])
		i += 13
	return b


## {ms, map, cars: {index: [position, rotation, speed, blinker]}}, empty when it makes no sense
static func read_traffic(b: PackedByteArray) -> Dictionary:
	if b.size() < 29 or b[16] > 30 or b.size() != 29 + b[16] * 13:
		return {}
	var c := Vector3(b.decode_float(17), b.decode_float(21), b.decode_float(25))
	if not c.is_finite():
		return {}
	c = c.clamp(Vector3(-6000, -400, -6000), Vector3(6000, 2500, 6000))
	var cars := {}
	for n in b[16]:
		var i := 29 + n * 13
		cars[b[i]] = [c + Vector3(b.decode_s16(i + 1), b.decode_s16(i + 3), b.decode_s16(i + 5)) * 0.02,
			Vector3(b.decode_s8(i + 9) / 200.0, b.decode_s16(i + 7) * (PI / 32767.0), b.decode_s8(i + 10) / 200.0), b.decode_s8(i + 11) * 0.25, clampi(b.decode_s8(i + 12), -1, 2)]
	return {"ms": b.decode_u16(13), "map": b[15], "cars": cars}


static func chat(sid: int, ctr: int, d: PackedByteArray) -> PackedByteArray:
	var b := _head(CHAT, sid, ctr, 13)
	b.append_array(d)
	return b


## One byte for each kind of part, then the colour when it is not from the list
static func kit_bytes(k: Dictionary) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(KIT_SIZE)
	for i in Tuning.ORDER.size():
		var v = k.get(Tuning.ORDER[i], 0)
		if v is Array and v.size() >= 3:
			b[i] = 255
			for j in 3:
				b[15 + j] = clampi(roundi(float(v[j]) * 255.0), 0, 255)
		elif v is int or v is float:
			b[i] = clampi(int(v), 0, 254)
	return b


static func read_kit(b: PackedByteArray) -> Dictionary:
	var k := {}
	if b.size() != KIT_SIZE:
		return k
	for i in Tuning.ORDER.size():
		k[Tuning.ORDER[i]] = [b[15] / 255.0, b[16] / 255.0, b[17] / 255.0] if b[i] == 255 and i == 0 else int(b[i])
	return Tuning.clean(k)


static func kit(sid: int, ctr: int, d: PackedByteArray) -> PackedByteArray:
	var b := _head(KIT, sid, ctr, 13)
	b.append_array(d)
	return b


static func take(sid: int, ctr: int, i: int, pid: int) -> PackedByteArray:
	var b := _head(TAKE, sid, ctr, 22)
	b[13] = i
	b.encode_s64(14, pid)
	return b


## h: pid, nick, look (4 numbers: hat, glasses, shirt, back), heard (list of session numbers), full (0 or the session that does not fit in)
static func hello(sid: int, ctr: int, h: Dictionary) -> PackedByteArray:
	var nick: PackedByteArray = clean_nick(h["nick"]).to_utf8_buffer()
	var heard: Array = (h["heard"] as Array).slice(0, 16)
	var b := _head(HELLO, sid, ctr, 35 + nick.size() + heard.size() * 8)
	b.encode_s64(13, h["pid"])
	b.encode_s64(21, h.get("full", 0))
	for i in 4:
		b[29 + i] = h["look"][i]
	b[33] = nick.size()
	b[34] = heard.size()
	for i in nick.size():
		b[35 + i] = nick[i]
	for i in heard.size():
		b.encode_s64(35 + nick.size() + i * 8, heard[i])
	return b


static func read_hello(b: PackedByteArray) -> Dictionary:
	if b.size() < 35 or b[0] != HELLO or b[33] > 48 or b[34] > 16 or b.size() != 35 + b[33] + b[34] * 8:
		return {}
	var raw := b.slice(35, 35 + b[33])
	for c in raw:
		if c < 32:
			return {}
	if not _utf8(raw):
		return {}
	var nick := clean_nick(raw.get_string_from_utf8())
	var heard: Array[int] = []
	for i in b[34]:
		heard.append(b.decode_s64(35 + b[33] + i * 8))
	return {"pid": b.decode_s64(13), "full": b.decode_s64(21), "nick": nick if own_names and nick != "" else safe_nick(nick),
		"look": [mini(b[29], 8), mini(b[30], 3), mini(b[31], 7), mini(b[32], 3)], "heard": heard}


## Only letters of one or two bytes are used in names
static func _utf8(b: PackedByteArray) -> bool:
	var i := 0
	while i < b.size():
		if b[i] < 0x80:
			i += 1
		elif b[i] >= 0xC2 and b[i] < 0xE0 and i + 1 < b.size() and b[i + 1] & 0xC0 == 0x80:
			i += 2
		else:
			return false
	return true
