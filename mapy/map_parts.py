#!/usr/bin/env python3
"""After a map builder: finds which pieces of the town really changed and makes only those again.
    python3 tools/map_parts.py namesti [praha_k phuket] [--all] [--seen]
The whole maps lie in ../mapy (outside of the project, so that Godot does not read them), what was made last time is in ../mapy/<map>.json.
--all = everything again, --seen = only remember the present state."""
import glob, hashlib, json, os, re, struct, subprocess, sys, time
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(HERE); sys.path.insert(0, HERE)
import lod_glb as L, repack_scn as R
CITY = os.path.join(ROOT, "city"); GODOT = os.path.join(ROOT, "..", "Godot_v4.8-stable_linux.x86_64")
TOOL = hashlib.sha256(b"".join(open(os.path.join(HERE, f), "rb").read() for f in ("lod_glb.py", "split_map.gd"))).hexdigest()[:16]
def raw(path):
    f = open(path, "rb").read(); n = struct.unpack("<I", f[12:16])[0]; j = json.loads(f[20:20 + n]); return f, j, 28 + n
def prints(path):
    """name of the piece -> print of its content"""
    f, j, o = raw(path); out = {}
    for d in j["nodes"]:
        if "mesh" not in d: continue
        h = hashlib.blake2b(digest_size=12); h.update(json.dumps(d.get("translation", 0)).encode())
        for p in j["meshes"][d["mesh"]]["primitives"]:
            for k, i in sorted(p["attributes"].items()) + ([("i", p["indices"])] if "indices" in p else []):
                a = j["accessors"][i]; v = j["bufferViews"][a["bufferView"]]; b = o + v.get("byteOffset", 0); h.update(("%s %d %d" % (k, a["count"], a["componentType"])).encode()); h.update(f[b:b + v["byteLength"]])
        out[d["name"]] = h.hexdigest()
    return out
def cut(path, names, to):
    """a file with only these pieces"""
    f, j, o = raw(path); J = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": []}], "nodes": [], "meshes": [], "accessors": [], "bufferViews": [], "materials": j.get("materials", [])}; B = []; size = 0
    for d in j["nodes"]:
        if d.get("name") not in names or "mesh" not in d: continue
        m = json.loads(json.dumps(j["meshes"][d["mesh"]]))
        for p in m["primitives"]:
            def take(i):
                nonlocal size
                a = dict(j["accessors"][i]); v = dict(j["bufferViews"][a["bufferView"]]); b = f[o + v.get("byteOffset", 0):o + v.get("byteOffset", 0) + v["byteLength"]]; b += b"\0" * (-len(b) % 4); v["byteOffset"] = size; B.append(b); size += len(b)
                J["bufferViews"].append(v); a["bufferView"] = len(J["bufferViews"]) - 1; J["accessors"].append(a); return len(J["accessors"]) - 1
            p["attributes"] = {k: take(i) for k, i in p["attributes"].items()}
            if "indices" in p: p["indices"] = take(p["indices"])
        J["meshes"].append(m); J["nodes"].append(dict(d, mesh=len(J["meshes"]) - 1)); J["scenes"][0]["nodes"].append(len(J["nodes"]) - 1)
    J["buffers"] = [{"byteLength": size}]; h = json.dumps(J, separators=(",", ":")).encode(); h += b" " * (-len(h) % 4)
    with open(to, "wb") as g: g.write(struct.pack("<III", 0x46546C67, 2, 28 + len(h) + size) + struct.pack("<II", len(h), 0x4E4F534A) + h + struct.pack("<II", size, 0x004E4942)); [g.write(b) for b in B]
def clean():
    for q in glob.glob(CITY + "/part_*") + glob.glob(ROOT + "/.godot/imported/part_*"): os.remove(q)
def godot(*a, log):
    p = subprocess.run(["flock", "/tmp/build.lock", GODOT, "--headless", "--path", ROOT, *a], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True); open(log, "w").write(p.stdout)
    bad = [l for l in p.stdout.split("\n") if "SCRIPT ERROR" in l or "Parse Error" in l or "Assertion" in l]
    if bad or p.returncode: print("\n".join(bad[:8]), "exit", p.returncode, log); sys.exit(1)
    return p.stdout
def main():
    t0 = time.time(); opt = {a for a in sys.argv[1:] if a.startswith("--")}; todo = {}; clean()
    for mp in [a for a in sys.argv[1:] if not a.startswith("--")]:
        mem = os.path.join(L.CITY, mp + ".json"); old = json.load(open(mem)) if os.path.exists(mem) else {}
        P = prints(os.path.join(L.CITY, mp + ".glb")); F = prints(os.path.join(L.CITY, mp + "_fine.glb")); now = {"tool": TOOL, "city": {k: v for k, v in P.items() if k.startswith("city")}, "col": {k: v for k, v in P.items() if not k.startswith("city")}, "fine": F}
        if "--seen" in opt: json.dump(now, open(mem, "w")); print(mp, "remembered", len(now["city"]), len(F), len(now["col"])); continue
        if "--all" in opt or old.get("tool") != TOOL: old = {}
        ch = {k: {n for n, v in now[k].items() if old.get(k, {}).get(n) != v} for k in ("city", "col", "fine")}; gone = {k: set(old.get(k, {})) - set(now[k]) for k in ch}
        ch["city"] |= (ch["fine"] | gone["fine"]) & set(now["city"])                                     # the houses carry the panes of their fine layer
        print("%s: changed %d of %d pieces, %d of %d fine, %d of %d walls, gone %d" % (mp, len(ch["city"]), len(now["city"]), len(ch["fine"]), len(F), len(ch["col"]), len(now["col"]), sum(map(len, gone.values()))), flush=True)
        if not any(ch.values()) and not any(gone.values()): json.dump(now, open(mem, "w")); continue
        out = {0: [], 1: []}; W = L.glass(mp, ch["city"])
        for name, tr, V, I, ct in L.read(os.path.join(L.CITY, mp + ".glb")):
            if name not in ch["city"]: continue
            for lv in (0,) if L.land(name) else (0, 1):
                Q, ix = L.lower(V, I, lv)
                if name in W and W[name][3] == ct: w = W[name]; assert list(w[0]) == list(tr); ix = np.r_[ix, w[2] + len(Q["POSITION"])]; Q = {k: np.concatenate([Q[k], w[1][k]]) for k in Q}
                if len(ix): out[lv].append((name, tr, Q, ix, ct))
        for lv in out:
            if out[lv]: L.write(os.path.join(CITY, "part_%s_l%d.glb" % (mp, lv)), out[lv])
        if ch["fine"]: cut(os.path.join(L.CITY, mp + "_fine.glb"), ch["fine"], os.path.join(CITY, "part_%s_fine.glb" % mp))
        if ch["col"]: cut(os.path.join(L.CITY, mp + ".glb"), ch["col"], os.path.join(CITY, "part_%s_col.glb" % mp))
        json.dump({"whole": not old, "city": sorted(ch["city"]), "fine": sorted(ch["fine"]), "gone": sorted(gone["city"]), "gone_fine": sorted(gone["fine"]), "gone_col": sorted(n.replace("-colonly", "") for n in gone["col"])}, open(os.path.join(CITY, "part_%s.txt" % mp), "w")); todo[mp] = (mem, now)
    if todo:
        print("pieces ready %.0f s" % (time.time() - t0), flush=True); godot("--import", log="/tmp/imp.txt"); print("imported %.0f s" % (time.time() - t0), flush=True)
        print("\n".join(l for l in godot("-s", "tools/split_map.gd", "--", *todo, log="/tmp/split.txt").split("\n") if "[n]" in l))
        clean(); R.main()
        for mem, now in todo.values(): json.dump(now, open(mem, "w"))
    print("done %.0f s" % (time.time() - t0))
main()
