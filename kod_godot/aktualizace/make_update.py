#!/usr/bin/env python3
"""Update packs. A pack holds only the files that differ from the last full version.
  make_update.py base <pc.pck> <android.pck>                       remember the full version (tools/base_{pc,android}.json)
  make_update.py patch <pc.pck> <android.pck> <version> <name> <note> <out dir>
Packs come from: godot --headless --export-pack Windows x.pck / --export-pack Android y.pck"""
import sys, json, struct, hashlib, os, glob
SKIP = ("res://update_base.json", "update_base.json")

def read(p):
    f = open(p, 'rb'); assert f.read(4) == b'GDPC'
    v, a, b, c, fl = struct.unpack('<5I', f.read(20)); base = struct.unpack('<Q', f.read(8))[0]
    if v >= 3: f.seek(struct.unpack('<Q', f.read(8))[0])
    else: f.read(64)
    if fl & 1: sys.exit('encrypted')
    base = base if fl & 2 else 0
    out = {}
    for _ in range(struct.unpack('<I', f.read(4))[0]):
        n = struct.unpack('<I', f.read(4))[0]; name = f.read(n).rstrip(b'\0').decode(); o, s = struct.unpack('<2Q', f.read(16)); md = f.read(16).hex(); ff = struct.unpack('<I', f.read(4))[0]
        out[name] = (base + o, s, md, ff)
    return f, (v, a, b, c), out

def write(path, src, ver, files):
    """pack format 2: directory first, offsets from the start of the data"""
    f = open(path, 'wb'); names = sorted(files)
    f.write(b'GDPC' + struct.pack('<5I', 2, *ver[1:], 2)); at = f.tell(); f.write(struct.pack('<Q', 0) + b'\0' * 64 + struct.pack('<I', len(names)))
    o = 0
    for n in names:
        b = n.encode(); b += b'\0' * (-len(b) % 4); _, s, md, ff = files[n]
        f.write(struct.pack('<I', len(b)) + b + struct.pack('<2Q', o, s) + bytes.fromhex(md) + struct.pack('<I', 0)); o += s + (-s % 32)
    f.write(b'\0' * (-f.tell() % 32)); st = f.tell(); f.seek(at); f.write(struct.pack('<Q', st)); f.seek(st)
    for n in names:
        src.seek(files[n][0]); s = files[n][1]; left = s
        while left: d = src.read(min(left, 1 << 22)); f.write(d); left -= len(d)
        f.write(b'\0' * (-s % 32))
    f.close()

here = os.path.dirname(os.path.abspath(__file__)); side = dict(pc=sys.argv[2], android=sys.argv[3])
if sys.argv[1] == 'base':
    for k, p in side.items(): d = {n: e[2] for n, e in read(p)[2].items()}; json.dump(d, open(f'{here}/base_{k}.json', 'w'), indent=0, sort_keys=True); print(k, len(d), 'files')

def cut(d, k, tag, out):
    parts = []
    for i in range(0, len(d), 90 << 20): q = f'{k}_{tag}.pck.{len(parts)}'; open(f'{out}/{q}', 'wb').write(d[i:i + (90 << 20)]); parts.append(q)
    return dict(parts=parts, size=len(d), sha256=hashlib.sha256(d).hexdigest())
if sys.argv[1] == 'patch':
    ver, name, note, out = int(sys.argv[4]), sys.argv[5], sys.argv[6], sys.argv[7]; os.makedirs(out, exist_ok=True)
    base = json.load(open(here + '/../update_base.json')); same = ver == base['version']      # the full version itself: no patch
    for f in glob.glob(out + ('/*.pck.*' if same else '/*_patch.pck.*')): os.remove(f)
    j = out + '/update.json'; was = json.load(open(j)) if os.path.exists(j) else {}
    m = dict(base=base['base'], version=ver, name=name, note=note)
    for k, p in side.items():
        if same: m[k] = dict(full=cut(open(p, 'rb').read(), k, base['base'] + '_full', out)); print(k, round(m[k]['full']['size'] / 1e6), 'MB'); continue
        old = json.load(open(f'{here}/base_{k}.json')); src, v, now = read(p); ch = {n: e for n, e in now.items() if old.get(n) != e[2] and n not in SKIP}
        t = f'{out}/{k}.tmp'; write(t, src, v, ch); d = open(t, 'rb').read(); os.remove(t); m[k] = dict(full=was[k]['full'], patch=cut(d, k, f'{ver}_patch', out)); print(k, len(ch), 'files', round(len(d) / 1e6, 1), 'MB')
    json.dump(m, open(j, 'w'), ensure_ascii=False, indent=1)
