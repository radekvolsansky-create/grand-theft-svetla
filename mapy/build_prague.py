"""Builds the playable centre of Prague from OpenStreetMap data and EU-DEM elevation.

Inputs  (tools/osm/src/):
  praha_osm.json.gz  - OSM buildings, streets, water, parks (© OpenStreetMap contributors, ODbL)
  dem.npy            - 65x65 elevation grid, 32 m spacing, centred on Charles Bridge (EU-DEM 25 m)

Outputs:
  city/prague.glb                  - buildings, roofs, bridges, embankments (+ collision nodes)
  city/prague.json                 - street graph, footpaths, lamps, spawn and mission points
  tools/terrain_src/heightmap.r32  - 2048x2048 float32 heights for Terrain3D (1 m / px)
  tools/terrain_src/control.r32    - 2048x2048 Terrain3D control map (uint32 bits as float32)
  tools/terrain_src/trees.f32      - tree instances (x, y, z, rotation, scale, kind)

World coordinates: metres, X = east, Z = south, origin at Charles Bridge (50.0875 N, 14.4115 E).
Run from the project folder:  python tools/osm/build_prague.py
"""
import array
import gzip
import json
import math
import os
import struct

import numpy as np
import mapbox_earcut as earcut
from PIL import Image, ImageDraw
from scipy.interpolate import RectBivariateSpline
from scipy.ndimage import binary_dilation, distance_transform_edt, gaussian_filter, minimum_filter
from scipy.spatial import Delaunay
import shapely
from shapely.geometry import LineString, MultiPolygon, Point, Polygon, box
from shapely.ops import polygonize, unary_union

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.abspath(os.path.join(HERE, "..", ".."))
SRC = os.path.join(HERE, "src")
SIZE = 2048
HALF = 1024
WATER = -1.6           # river surface (game y), ~188.4 m above sea level
DATA_RECT = box(-1000, -650, 1000, 650)   # where OSM data is complete
CHUNK = 256.0
LAT0, LON0 = 50.0875, 14.4115
KX = math.cos(math.radians(LAT0)) * 111320.0
KZ = 110540.0
rng = np.random.default_rng(1946)


def world(lat, lon):
    return ((lon - LON0) * KX, (LAT0 - lat) * KZ)


# ---------------------------------------------------------------------------
# Colours
# ---------------------------------------------------------------------------
NAMED = {
    "red": (0.62, 0.22, 0.16), "firebrick": (0.55, 0.2, 0.14), "brown": (0.42, 0.28, 0.2),
    "darkgray": (0.33, 0.33, 0.34), "darkgrey": (0.33, 0.33, 0.34), "gray": (0.48, 0.48, 0.5),
    "grey": (0.48, 0.48, 0.5), "lightgray": (0.7, 0.7, 0.7), "lightgrey": (0.7, 0.7, 0.7),
    "copper": (0.36, 0.56, 0.48), "green": (0.32, 0.52, 0.4), "palegreen": (0.45, 0.62, 0.5),
    "white": (0.92, 0.91, 0.88), "blue": (0.3, 0.38, 0.5), "gold": (0.8, 0.65, 0.3),
    "sand": (0.86, 0.78, 0.6), "bisque": (0.95, 0.86, 0.74), "yellow": (0.93, 0.85, 0.55),
    "pink": (0.92, 0.75, 0.72), "black": (0.12, 0.12, 0.13), "beige": (0.9, 0.85, 0.72),
    "orange": (0.85, 0.55, 0.3), "maroon": (0.45, 0.18, 0.15),
}
FACADES = [(0.92, 0.86, 0.68), (0.9, 0.8, 0.6), (0.86, 0.74, 0.58), (0.93, 0.89, 0.8),
           (0.88, 0.76, 0.68), (0.85, 0.85, 0.75), (0.78, 0.8, 0.72), (0.94, 0.82, 0.62),
           (0.82, 0.72, 0.66), (0.9, 0.9, 0.86), (0.8, 0.78, 0.74), (0.93, 0.78, 0.7)]
ROOFS = [(0.6, 0.28, 0.18), (0.55, 0.25, 0.17), (0.64, 0.33, 0.22), (0.5, 0.26, 0.2), (0.58, 0.3, 0.2)]


def parse_colour(s):
    if not s:
        return None
    s = s.strip().lower()
    if s in NAMED:
        return NAMED[s]
    if s.startswith("#") and len(s) == 7:
        try:
            return tuple(int(s[i:i + 2], 16) / 255 for i in (1, 3, 5))
        except ValueError:
            return None
    return None


def lin(c):
    """sRGB -> linear (glTF vertex colours are linear)."""
    return tuple((v ** 2.2) for v in c)


def fnum(s, default=None):
    if s is None:
        return default
    try:
        return float(str(s).replace("m", "").replace(",", ".").split(";")[0].strip())
    except ValueError:
        return default


# ---------------------------------------------------------------------------
# Load OSM
# ---------------------------------------------------------------------------
def load_osm():
    feats = json.load(gzip.open(os.path.join(SRC, "praha_osm.json.gz")))
    out = []
    for f in feats:
        kind, tags, flat = f[0], f[1], f[2]
        rel = f[3] if len(f) > 3 else None
        pts = np.array(flat, dtype=float).reshape(-1, 2) / 10.0
        if len(pts) >= 2:
            out.append((kind, tags, pts, rel))
    return out


def polygons_of(feats, kinds):
    """Closed ways and multipolygon relations of the given kind -> [(Polygon, tags)]."""
    res = []
    rels = {}
    for kind, tags, pts, rel in feats:
        base = kind.rstrip("i")
        if base not in kinds:
            continue
        if rel:
            rels.setdefault(rel, {"tags": tags, "outer": [], "inner": []})
            rels[rel]["inner" if kind.endswith("i") else "outer"].append(pts)
            continue
        if len(pts) >= 4 and np.allclose(pts[0], pts[-1]):
            p = Polygon(pts)
            if not p.is_valid:
                p = p.buffer(0)
            if p.area > 1.0:
                res.append((p, tags))
    for r in rels.values():
        outer = [LineString(p) for p in r["outer"]]
        inner = [LineString(p) for p in r["inner"]]
        polys = list(polygonize(unary_union(outer))) if outer else []
        holes = list(polygonize(unary_union(inner))) if inner else []
        if not polys:
            continue
        geom = unary_union(polys)
        if holes:
            geom = geom.difference(unary_union(holes))
        for g in getattr(geom, "geoms", [geom]):
            if isinstance(g, Polygon) and g.area > 1.0:
                res.append((g, r["tags"]))
    return res


# ---------------------------------------------------------------------------
# Terrain
# ---------------------------------------------------------------------------
def make_heightmap():
    D = np.load(os.path.join(SRC, "dem.npy"))
    # EU-DEM still contains some of the dense buildings: take the local minimum and smooth it
    G = gaussian_filter(minimum_filter(D, size=3, mode="nearest"), 0.9)
    g = -1024.0 + 32.0 * np.arange(65)
    spl = RectBivariateSpline(g, g, G, kx=3, ky=3)   # (z, x)
    c = np.arange(SIZE) - HALF + 0.5
    H = spl(c, c) - 190.0                             # rows = z, cols = x
    # The Old Town is almost flat; EU-DEM lifts it by the mass of its houses. Flatten the east bank
    # below 20 m (Letná and the hills further out keep their shape).
    X = np.broadcast_to(c[None, :], H.shape)
    f = np.clip((25.0 - H) / 5.0, 0.0, 1.0) * np.clip((X - 120.0) / 60.0, 0.0, 1.0)
    above = np.maximum(H - 1.4, 0.0)
    H = H - f * above * 0.7
    return H.astype(np.float32)


def raster(polys, value=1, img=None, buffer=0.0):
    """Rasterise shapely polygons into a 2048x2048 mask (row = z, col = x)."""
    if img is None:
        img = Image.new("L", (SIZE, SIZE), 0)
    d = ImageDraw.Draw(img)
    for p in polys:
        if buffer:
            p = p.buffer(buffer)
        for g in getattr(p, "geoms", [p]):
            if g.is_empty or not isinstance(g, Polygon):
                continue
            d.polygon([(x + HALF, z + HALF) for x, z in g.exterior.coords], fill=value)
            for hole in g.interiors:
                d.polygon([(x + HALF, z + HALF) for x, z in hole.coords], fill=0)
    return img


def sample(H, x, z):
    """Bilinear height lookup (arrays ok)."""
    fx = np.clip(np.asarray(x) + HALF - 0.5, 0, SIZE - 1.001)
    fz = np.clip(np.asarray(z) + HALF - 0.5, 0, SIZE - 1.001)
    x0 = np.floor(fx).astype(int)
    z0 = np.floor(fz).astype(int)
    tx = fx - x0
    tz = fz - z0
    a = H[z0, x0] * (1 - tx) + H[z0, x0 + 1] * tx
    b = H[z0 + 1, x0] * (1 - tx) + H[z0 + 1, x0 + 1] * tx
    return a * (1 - tz) + b * tz


# ---------------------------------------------------------------------------
# Mesh collection + glTF writer
# ---------------------------------------------------------------------------
class Rows:
    """list of short float rows kept as packed 32-bit numbers (a town as Python objects needed 5 GB)"""
    __slots__ = ("a", "w")
    def __init__(self, w):
        self.a, self.w = array.array("f"), w
    def __iadd__(self, rows):
        for r in rows:
            self.a.extend([float(v) for v in r])
        return self
    def __len__(self):
        return len(self.a) // self.w
    def __array__(self, dtype=None, copy=None):
        return np.frombuffer(self.a, np.float32).reshape(-1, self.w).astype(dtype or np.float32, copy=True) if self.a else np.zeros((0, self.w), dtype or np.float32)


class Mesh:
    """Triangle soup per material, flat-shaded."""
    def __init__(self):
        self.pos, self.nrm, self.col, self.uv, self.uv2 = Rows(3), Rows(3), Rows(4), Rows(2), Rows(2)

    def tri(self, a, b, c, col, uv=((0, 0), (0, 0), (0, 0)), uv2=(0, 0), normal=None):
        a, b, c = np.asarray(a, float), np.asarray(b, float), np.asarray(c, float)
        n = np.cross(b - a, c - a)
        ln = np.linalg.norm(n)
        if ln < 1e-9:
            return
        n = n / ln
        if normal is not None and np.dot(n, normal) < 0:
            b, c = c, b
            uv = (uv[0], uv[2], uv[1])
            n = -n
        # glTF front faces are counter-clockwise
        self.pos += [a, b, c]
        self.nrm += [n, n, n]
        self.col += [col, col, col]
        self.uv += list(uv)
        self.uv2 += [uv2, uv2, uv2]

    def quad(self, a, b, c, d, col, uvs=None, uv2=(0, 0), normal=None):
        uvs = uvs or ((0, 0), (0, 0), (0, 0), (0, 0))
        self.tri(a, b, c, col, (uvs[0], uvs[1], uvs[2]), uv2, normal)
        self.tri(a, c, d, col, (uvs[0], uvs[2], uvs[3]), uv2, normal)

    def box(self, center, size, col, yaw=0.0):
        cx, cy, cz = center
        sx, sy, sz = (s / 2 for s in size)
        cs, sn = math.cos(yaw), math.sin(yaw)

        def P(x, y, z):
            return (cx + x * cs + z * sn, cy + y, cz - x * sn + z * cs)
        corners = [P(x, y, z) for x in (-sx, sx) for y in (-sy, sy) for z in (-sz, sz)]
        c = np.array(corners)
        ctr = np.array(center)
        faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
        for f in faces:
            q = c[list(f)]
            out = q.mean(0) - ctr
            self.quad(q[0], q[1], q[2], q[3], col, normal=out)

    def empty(self):
        return len(self.pos) == 0


class Chunks:
    def __init__(self):
        self.parts = {}     # (ci, cj) -> {material: Mesh}
        self.cols = {}      # (ci, cj) -> Mesh (collision)

    def key(self, x, z):
        return (int(math.floor(x / CHUNK)), int(math.floor(z / CHUNK)))

    def mesh(self, x, z, mat):
        k = self.key(x, z)
        return self.parts.setdefault(k, {}).setdefault(mat, Mesh())

    def col(self, x, z):
        return self.cols.setdefault(self.key(x, z), Mesh())


MATERIALS = ["facade", "roof", "stone", "metal"]


def write_glb(chunks, path):
    bin_parts = []
    offset = [0]
    accessors, views, meshes, nodes = [], [], [], []

    def add_buffer(arr, target=34962):
        data = arr.tobytes()
        pad = (-len(data)) % 4
        bin_parts.append(data + b"\0" * pad)
        views.append({"buffer": 0, "byteOffset": offset[0], "byteLength": len(data), "target": target})
        offset[0] += len(data) + pad
        return len(views) - 1

    def accessor(arr, typ):
        view = add_buffer(arr)
        acc = {"bufferView": view, "componentType": 5126, "count": int(arr.shape[0]), "type": typ}
        if typ == "VEC3" and arr.shape[0]:
            acc["min"] = arr.min(0).tolist()
            acc["max"] = arr.max(0).tolist()
        accessors.append(acc)
        return len(accessors) - 1

    for k in sorted(set(chunks.parts) | set(chunks.cols)):
        prims = []
        for mi, m in enumerate(MATERIALS):
            mesh = chunks.parts.get(k, {}).get(m)
            if mesh is None or mesh.empty():
                continue
            P = np.array(mesh.pos, np.float32)
            N = np.array(mesh.nrm, np.float32)
            C = np.array(mesh.col, np.float32)
            U = np.array(mesh.uv, np.float32)
            U2 = np.array(mesh.uv2, np.float32)
            prims.append({"attributes": {"POSITION": accessor(P, "VEC3"), "NORMAL": accessor(N, "VEC3"),
                                         "COLOR_0": accessor(C, "VEC4"), "TEXCOORD_0": accessor(U, "VEC2"),
                                         "TEXCOORD_1": accessor(U2, "VEC2")}, "material": mi})
        if prims:
            meshes.append({"name": "city_%d_%d" % k, "primitives": prims})
            nodes.append({"name": "city_%d_%d" % k, "mesh": len(meshes) - 1})
        cm = chunks.cols.get(k)
        if cm is not None and not cm.empty():
            P = np.array(cm.pos, np.float32)
            meshes.append({"name": "col_%d_%d" % k, "primitives": [{"attributes": {"POSITION": accessor(P, "VEC3")}}]})
            nodes.append({"name": "col_%d_%d-colonly" % k, "mesh": len(meshes) - 1})

    gltf = {
        "asset": {"version": "2.0", "generator": "Praha 1946 build_prague.py"},
        "scene": 0,
        "scenes": [{"nodes": list(range(len(nodes)))}],
        "nodes": nodes, "meshes": meshes,
        "materials": [{"name": m, "pbrMetallicRoughness": {"baseColorFactor": [1, 1, 1, 1], "metallicFactor": 0.0,
                                                           "roughnessFactor": 0.9}} for m in MATERIALS],
        "accessors": accessors, "bufferViews": views,
        "buffers": [{"byteLength": offset[0]}],
    }
    js = json.dumps(gltf, separators=(",", ":")).encode()
    js += b" " * ((-len(js)) % 4)
    binary = b"".join(bin_parts)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(binary)))
        f.write(struct.pack("<II", len(js), 0x4E4F534A) + js)
        f.write(struct.pack("<II", len(binary), 0x004E4942) + binary)


# ---------------------------------------------------------------------------
# Buildings
# ---------------------------------------------------------------------------
CHURCHY = {"church", "cathedral", "chapel", "basilica", "monastery"}


def building_params(tags, poly):
    is_part = "building:part" in tags and "building" not in tags
    btype = tags.get("building") or tags.get("building:part") or "yes"
    area = poly.area
    obb = poly.minimum_rotated_rectangle
    ox, oz = obb.exterior.coords.xy
    e1 = math.hypot(ox[1] - ox[0], oz[1] - oz[0])
    e2 = math.hypot(ox[2] - ox[1], oz[2] - oz[1])
    short, long_ = min(e1, e2), max(e1, e2)
    shape = tags.get("roof:shape")
    height = fnum(tags.get("height"))
    levels = fnum(tags.get("building:levels"))
    roof_h = fnum(tags.get("roof:height"))
    min_h = fnum(tags.get("min_height"))
    if min_h is None and tags.get("building:min_level"):
        min_h = fnum(tags.get("building:min_level"), 0) * 3.2
    churchy = btype in CHURCHY or tags.get("amenity") == "place_of_worship" or tags.get("religion")

    if shape is None and not is_part:
        if area > 3000 or btype in ("industrial", "retail", "garage", "roof", "construction"):
            shape = "flat"
        elif btype in ("garage", "service", "shed"):
            shape = "flat"
        else:
            shape = "hipped"
    shape = shape or "flat"
    if shape in ("skillion", "triple_skillion", "many", "half-hipped", "side_hipped", "gambrel", "round", "mansard"):
        shape = "hipped" if shape != "skillion" else "flat"

    if roof_h is None:
        if shape == "flat":
            roof_h = 0.0
        elif shape in ("pyramidal", "cone"):
            roof_h = max(2.5, short * (1.6 if is_part else 0.7))
        elif shape in ("dome", "onion"):
            roof_h = max(1.5, short * 0.6)
        else:
            roof_h = min(7.0, max(2.0, short * 0.42))
    if height is None:
        if levels is not None:
            height = levels * 3.2 + 1.0 + roof_h
        elif churchy and not is_part:
            height = 22.0 + roof_h
        elif area < 40:
            height = 4.0 + roof_h
        elif btype in ("garage", "service", "shed", "roof"):
            height = 4.0
        else:
            height = 4 * 3.2 + 1.0 + roof_h
    eave = max(2.5, height - roof_h)
    return {
        "shape": shape, "height": height, "eave": eave, "roof_h": max(0.0, height - eave),
        "min_h": min_h or 0.0, "short": short, "long": long_, "obb": obb, "churchy": bool(churchy),
        "btype": btype, "is_part": is_part,
    }


def wall_colour(tags, churchy):
    c = parse_colour(tags.get("building:colour"))
    if c is None:
        if churchy:
            c = (0.84, 0.82, 0.76)
        else:
            c = FACADES[rng.integers(len(FACADES))]
            c = tuple(np.clip(np.array(c) * rng.uniform(0.92, 1.03), 0, 1))
    return c


def roof_colour(tags, churchy):
    c = parse_colour(tags.get("roof:colour"))
    if c is None:
        if churchy:
            c = NAMED["copper"] if rng.random() < 0.45 else (0.28, 0.29, 0.31)
        else:
            r = rng.random()
            c = ROOFS[rng.integers(len(ROOFS))] if r < 0.86 else ((0.32, 0.32, 0.34) if r < 0.95 else NAMED["copper"])
    return c


def ring_ccw(coords):
    """Return ring coords (without the closing point) in counter-clockwise order seen from above
    with X right / Z down... we just need a consistent outward normal, computed per edge."""
    pts = np.array(coords)[:-1]
    return pts


def add_walls(chunks, poly, ground, y0, y1, colour, style, eave_rel, collide=True):
    """Extrude all rings of poly from y0 to y1. Facade UV: u along edge, v = height above ground."""
    col = lin(colour)
    centroid = np.array(poly.centroid.coords[0])
    rings = [poly.exterior] + list(poly.interiors)
    for ri, ring in enumerate(rings):
        pts = np.array(ring.coords)[:-1]
        n = len(pts)
        # orientation: outward normal must point away from the polygon interior
        signed = 0.5 * np.sum(pts[:, 0] * np.roll(pts[:, 1], -1) - np.roll(pts[:, 0], -1) * pts[:, 1])
        for i in range(n):
            a = pts[i]
            b = pts[(i + 1) % n]
            L = float(np.hypot(*(b - a)))
            if L < 0.25:
                continue
            d = (b - a) / L
            nrm = np.array([d[1], -d[0]]) if signed > 0 else np.array([-d[1], d[0]])
            if ri > 0:
                nrm = -nrm
            # make sure the normal points out of the solid
            mid = (a + b) / 2
            if poly.contains(Point(mid + nrm * 0.15)):
                nrm = -nrm
            N3 = np.array([nrm[0], 0.0, nrm[1]])
            A0 = (a[0], y0, a[1]); B0 = (b[0], y0, b[1]); B1 = (b[0], y1, b[1]); A1 = (a[0], y1, a[1])
            c4 = (col[0], col[1], col[2], min(1.0, L / 100.0))
            v0, v1 = y0 - ground, y1 - ground
            uvs = ((0.0, v0), (L, v0), (L, v1), (0.0, v1))
            m = chunks.mesh(mid[0], mid[1], "facade")
            m.quad(A0, B0, B1, A1, c4, uvs, (eave_rel, style), normal=N3)
            if collide:
                chunks.col(mid[0], mid[1]).quad(A0, B0, B1, A1, c4, normal=N3)


def earcut_poly(poly):
    rings = [np.array(poly.exterior.coords)[:-1]] + [np.array(r.coords)[:-1] for r in poly.interiors]
    verts = np.concatenate(rings)
    ends = np.cumsum([len(r) for r in rings]).astype(np.uint32)
    idx = earcut.triangulate_float64(verts, ends)
    return verts, idx.reshape(-1, 3)


def roof_flat(chunks, poly, y, colour):
    col = lin(colour) + (0.0,)
    try:
        verts, tris = earcut_poly(poly)
    except Exception:
        return
    c = poly.centroid
    m = chunks.mesh(c.x, c.y, "roof")
    for t in tris:
        p = [(verts[i][0], y, verts[i][1]) for i in t]
        m.tri(p[0], p[1], p[2], col, normal=np.array([0, 1, 0]))


def roof_heightfield(chunks, poly, y0, rh, short, colour):
    """Hipped / mansard roof as a height field: height = min(rh, slope * distance to the eaves)."""
    col = lin(colour) + (0.0,)
    slope = rh / max(1.0, min(short * 0.5, 6.0))
    pts = []
    for ring in [poly.exterior] + list(poly.interiors):
        L = ring.length
        n = max(4, int(L / 2.5))
        for t in np.linspace(0, L, n, endpoint=False):
            p = ring.interpolate(t)
            pts.append((p.x, p.y))
    minx, minz, maxx, maxz = poly.bounds
    step = float(np.clip(short / 5.0, 1.2, 4.0))
    gx, gz = np.meshgrid(np.arange(minx + step / 2, maxx, step), np.arange(minz + step / 2, maxz, step))
    gx, gz = gx.ravel(), gz.ravel()
    if len(gx):
        inside = shapely.contains_xy(poly, gx, gz)
        gx, gz = gx[inside], gz[inside]
        if len(gx):
            d = shapely.distance(poly.boundary, shapely.points(gx, gz))
            keep = d > step * 0.35
            pts += list(zip(gx[keep], gz[keep]))
    pts = np.array(pts)
    if len(pts) < 3:
        return roof_flat(chunks, poly, y0, colour)
    try:
        tri = Delaunay(pts)
    except Exception:
        return roof_flat(chunks, poly, y0, colour)
    dist = shapely.distance(poly.boundary, shapely.points(pts[:, 0], pts[:, 1]))
    hgt = y0 + np.minimum(rh, dist * slope)
    cent = pts[tri.simplices].mean(1)
    ok = shapely.contains_xy(poly, cent[:, 0], cent[:, 1])
    c = poly.centroid
    m = chunks.mesh(c.x, c.y, "roof")
    for s, good in zip(tri.simplices, ok):
        if not good:
            continue
        p = [(pts[i][0], hgt[i], pts[i][1]) for i in s]
        m.tri(p[0], p[1], p[2], col, normal=np.array([0, 1, 0]))


def roof_gabled(chunks, prm, y0, wall_c, roof_c, ground, style):
    obb = np.array(prm["obb"].exterior.coords)[:4]
    e1 = np.linalg.norm(obb[1] - obb[0])
    e2 = np.linalg.norm(obb[2] - obb[1])
    if e1 < e2:
        obb = np.roll(obb, -1, axis=0)       # make obb[0]->obb[1] the long side
    c0, c1, c2, c3 = obb
    rh = prm["roof_h"]
    ridge_a = (c0 + c3) / 2
    ridge_b = (c1 + c2) / 2
    rc = lin(roof_c) + (0.0,)
    m = chunks.mesh(*((c0 + c2) / 2), "roof")
    P = lambda q, y: (q[0], y, q[1])
    up = np.array([0, 1, 0])
    m.quad(P(c0, y0), P(c1, y0), P(ridge_b, y0 + rh), P(ridge_a, y0 + rh), rc, normal=up)
    m.quad(P(c3, y0), P(c2, y0), P(ridge_b, y0 + rh), P(ridge_a, y0 + rh), rc, normal=up)
    wc = lin(wall_c)
    f = chunks.mesh(*((c0 + c2) / 2), "facade")
    for a, b, r in ((c0, c3, ridge_a), (c1, c2, ridge_b)):
        L = float(np.linalg.norm(b - a))
        out = (a + b) / 2 - (c0 + c2) / 2
        f.tri(P(a, y0), P(b, y0), P(r, y0 + rh), wc + (min(1.0, L / 100),),
              ((0, y0 - ground), (L, y0 - ground), (L / 2, y0 + rh - ground)), (prm["eave"], style),
              normal=np.array([out[0], 0, out[1]]))


def roof_apex(chunks, poly, y0, rh, colour, profile):
    """Spires, domes and onions: rings shrinking towards the centroid."""
    col = lin(colour) + (0.0,)
    c = np.array(poly.centroid.coords[0])
    ring = np.array(poly.exterior.coords)[:-1]
    if len(ring) > 24:
        ring = ring[np.linspace(0, len(ring) - 1, 24).astype(int)]
    m = chunks.mesh(c[0], c[1], "roof")
    prev = [(p[0], y0, p[1]) for p in ring]
    for s, t in profile[1:]:
        if s <= 0.001:
            apex = (c[0], y0 + rh * t, c[1])
            for i in range(len(prev)):
                a, b = prev[i], prev[(i + 1) % len(prev)]
                out = np.array([(a[0] + b[0]) / 2 - c[0], 0.3, (a[2] + b[2]) / 2 - c[1]])
                m.tri(a, b, apex, col, normal=out)
            break
        cur = [(c[0] + (p[0] - c[0]) * s, y0 + rh * t, c[1] + (p[1] - c[1]) * s) for p in ring]
        for i in range(len(prev)):
            a, b = prev[i], prev[(i + 1) % len(prev)]
            d, e = cur[i], cur[(i + 1) % len(cur)]
            out = np.array([(a[0] + b[0]) / 2 - c[0], 0.3, (a[2] + b[2]) / 2 - c[1]])
            m.quad(a, b, e, d, col, normal=out)
        prev = cur


PROFILES = {
    "pyramidal": [(1, 0), (0, 1)],
    "cone": [(1, 0), (0, 1)],
    "dome": [(1, 0), (0.92, 0.38), (0.7, 0.72), (0.38, 0.93), (0, 1)],
    "onion": [(1, 0), (1.18, 0.25), (1.0, 0.5), (0.45, 0.75), (0.15, 0.9), (0, 1)],
}


# Landmarks modelled by hand in tools/landmarks/build_landmarks.py: their OSM buildings (and every
# building part inside them) are left out here and their footprints written to city/landmarks_src.json.
LANDMARKS = {"Matka Boží před Týnem": "tyn", "Staroměstská radnice": "radnice", "Radniční věž": "radnice_vez",
             "svatý Mikuláš": "mikulas", "Staroměstská mostecká věž": "vez_staromestska",
             "Malostranská mostecká věž": "vez_malostranska", "Juditina věž": "vez_juditina"}
LANDMARK_NEAR_SQUARE = {"mikulas"}       # names that exist more than once in Prague
HISTORIC = [((700.0, 5.0), 480.0), ((-420.0, 20.0), 330.0)]   # Old Town, Malá Strana: low houses with tall roofs
SQUARE_C = (700.0, 5.0)                  # Staroměstské náměstí
STYLE_ARCADE = 0.1035                    # facade column 6 (old house) with an arcaded ground floor
STYLE_BAROQUE = 0.0137                   # facade column 0 (baroque), windows on the ground floor
NAME_LOOK = {"palác Kinských": ((0.93, 0.74, 0.72), STYLE_BAROQUE),
             "U Kamenného zvonu": ((0.72, 0.69, 0.63), STYLE_ARCADE)}


def build_buildings(feats, H, chunks):
    blds = polygons_of(feats, {"b"})
    marks = [(p, t, LANDMARKS[t["name"]]) for p, t in blds if t.get("name") in LANDMARKS and "building" in t
             and (LANDMARKS[t["name"]] not in LANDMARK_NEAR_SQUARE
                  or math.hypot(p.centroid.x - SQUARE_C[0], p.centroid.y - SQUARE_C[1]) < 300)]
    mark_union = unary_union([p for p, _, _ in marks]).buffer(0.5) if marks else None
    src = []
    for p, t, key in marks:
        ext = np.array(p.exterior.coords)
        src.append({"key": key, "name": t["name"], "ground": round(float(sample(H, ext[:, 0], ext[:, 1]).mean()), 2),
                    "ground_min": round(float(sample(H, ext[:, 0], ext[:, 1]).min()), 2),
                    "outline": [[round(x, 2), round(z, 2)] for x, z in ext]})
    os.makedirs(os.path.join(PROJECT, "city"), exist_ok=True)
    json.dump(src, open(os.path.join(PROJECT, "city", "landmarks_src.json"), "w"), ensure_ascii=False, indent=1)
    if mark_union is not None:
        blds = [(p, t) for p, t in blds if not mark_union.contains(p.representative_point())]
    parts = [(p, t) for p, t in blds if "building:part" in t and "building" not in t]
    outlines = [(p, t) for p, t in blds if "building" in t]
    tree = shapely.STRtree([p for p, _ in parts]) if parts else None
    footprints = []
    count = 0
    left = []                       # what the parts do not cover (often there is only one small part): drawn as a house of its own
    if parts:
        for poly, tags in outlines:
            if not DATA_RECT.contains(poly.centroid): continue
            inside = [parts[i] for i in tree.query(poly) if poly.contains(parts[i][0].representative_point())]
            if not inside: continue
            low = [q for q, t in inside if fnum(t.get("building:min_level"), 0) < 1 and fnum(t.get("min_height"), 0) < 1.5 and t.get("building:part") not in ("no", "roof")]
            rest = poly.difference(unary_union(low).buffer(.25)) if low else poly
            for q in getattr(rest, "geoms", [rest]):
                q = q.buffer(-1.2, join_style="mitre").buffer(1.2, join_style="mitre").intersection(q) if isinstance(q, Polygon) else Polygon()
                for r in getattr(q, "geoms", [q]):
                    if isinstance(r, Polygon) and r.area > 25: left.append((r, dict(tags, _left="1")))
    print("outlines not covered by their parts:", len(left), "area", round(sum(p.area for p, _ in left)))
    for poly, tags in outlines + parts + left:
        if not DATA_RECT.contains(poly.centroid):
            continue
        is_part = (poly, tags) in parts if False else ("building" not in tags)
        if not is_part and tree is not None and "_left" not in tags:
            # OSM rule: an outline with parts inside is drawn by its parts
            cand = tree.query(poly)
            if any(poly.contains(parts[i][0].representative_point()) for i in cand):
                continue
        if tags.get("building") in ("ruins", "no") or tags.get("building:part") in ("no",):
            continue
        poly = poly.simplify(0.15)
        if not isinstance(poly, Polygon) or poly.area < 4:
            continue
        prm = building_params(tags, poly)
        if "_left" in tags:             # the height and roof of the outline belong to its highest part (a tower, a dome)
            prm["eave"] = min(prm["eave"], 17.0)
            prm["shape"] = "flat" if prm["shape"] == "flat" else "hipped"
            prm["roof_h"] = 0.0 if prm["shape"] == "flat" else min(7.0, max(2.0, prm["short"] * 0.42))
            prm["height"] = prm["eave"] + prm["roof_h"]
        if prm["min_h"] < 1.5:          # no slot under a house
            prm["min_h"] = 0.0
        c = poly.centroid
        historic = any(math.hypot(c.x - hx, c.y - hz) < r for (hx, hz), r in HISTORIC)
        if historic and not prm["churchy"] and not is_part:
            prm["eave"] = min(prm["eave"], 4.0 + 3 * 3.3 + 0.3 * (hash((round(c.x), round(c.y))) % 4))
            if poly.area / max(1.0, prm["obb"].area) > 0.82 and prm["short"] < 22:
                prm["shape"] = "gabled"
            prm["roof_h"] = min(11.0, max(4.0, prm["short"] * 0.55))
            prm["height"] = prm["eave"] + prm["roof_h"]
        ext = np.array(poly.exterior.coords)
        g = sample(H, ext[:, 0], ext[:, 1])
        ground = float(g.min())
        top_ground = float(g.mean())
        y_bottom = ground - 1.0 if prm["min_h"] <= 0 else top_ground + prm["min_h"]
        y_eave = top_ground + prm["eave"]
        if y_eave - y_bottom < 0.5:
            continue
        churchy = prm["churchy"]
        wc = wall_colour(tags, churchy)
        rc = roof_colour(tags, churchy)
        style = (1.6 + rng.random() * 0.3) if (churchy and prm["eave"] > 9) else float(rng.random())
        if prm["btype"] in ("roof", "buttress"):
            style = 2.5   # plain wall
        look = NAME_LOOK.get(tags.get("name"))
        if look:
            wc, style = look
        elif not churchy and not is_part and math.hypot(poly.centroid.x - SQUARE_C[0], poly.centroid.y - SQUARE_C[1]) < 120:
            style = STYLE_ARCADE
        if prm["min_h"] <= 0:           # only what really stands on the ground: everywhere else the caller draws ground
            footprints.append(poly)
        add_walls(chunks, poly, top_ground, y_bottom, y_eave, wc, style, prm["eave"])
        shape = prm["shape"]
        rh = prm["roof_h"]
        if rh < 0.3 or shape == "flat":
            roof_flat(chunks, poly, y_eave, rc)
        elif shape in PROFILES:
            roof_apex(chunks, poly, y_eave, rh, rc, PROFILES[shape])
        elif shape == "gabled" and poly.area / max(1.0, prm["obb"].area) > 0.8:
            roof_gabled(chunks, prm, y_eave, wc, rc, top_ground, style)
        else:
            roof_heightfield(chunks, poly, y_eave, rh, prm["short"], rc)
        count += 1
    print("buildings drawn:", count)
    footprints += [p for p, _, _ in marks]
    return unary_union(footprints)


# ---------------------------------------------------------------------------
# Streets, bridges, embankments
# ---------------------------------------------------------------------------
CAR = {"secondary": 14.0, "tertiary": 11.0, "primary": 16.0, "trunk": 16.0, "residential": 8.0,
       "unclassified": 8.0, "living_street": 7.0, "secondary_link": 8.0, "tertiary_link": 8.0,
       "pedestrian": 8.0, "busway": 8.0}
FOOT = {"footway", "path", "steps", "pedestrian", "cycleway"}


def way_width(tags):
    w = fnum(tags.get("width"))
    if w:
        return float(np.clip(w, 3.0, 30.0))
    return CAR.get(tags.get("highway"), 3.0)


CHARLES_DECK = WATER + 8.5     # Charles Bridge rises well above the river between its ramps


def bridge_y(line, t_m, h0, h1, tags):
    """Deck height t_m metres along a bridge. Charles Bridge gets its hump; others are straight."""
    L = max(line.length, 1e-6)
    y = h0 + (h1 - h0) * t_m / L
    if "Karlův" in (tags.get("name") or ""):
        ramp = min(1.0, min(t_m, L - t_m) / 40.0)
        ramp = ramp * ramp * (3 - 2 * ramp)
        y = max(y, y * (1 - ramp) + CHARLES_DECK * ramp)
    return y


def build_bridges(feats, H, water, chunks):
    """Bridge decks, parapets, piers and Charles Bridge statues. Returns deck height function data."""
    decks = []   # (LineString, width, h_start, h_end)
    stone = lin((0.6, 0.55, 0.47)) + (0.0,)
    dark = lin((0.17, 0.16, 0.14)) + (0.0,)
    for kind, tags, pts, rel in feats:
        if kind != "h" or tags.get("bridge") not in ("yes", "viaduct"):
            continue
        line = LineString(pts)
        if not line.intersects(water) or not DATA_RECT.intersects(line):
            continue
        width = way_width(tags)
        if tags.get("highway") in ("footway", "path", "steps", "cycleway"):
            width = 3.0
        if "Karlův" in (tags.get("name") or ""):
            width = 9.5            # matches the hand-made bridge in build_landmarks.py
        ends = [pts[0], pts[-1]]
        hs = []
        for e in ends:
            if water.contains(Point(e)):
                hs.append(None)
            else:
                hs.append(float(sample(H, e[0], e[1])) + 0.15)
        known = [h for h in hs if h is not None]
        base = max(known) if known else WATER + 8.0
        hs = [h if h is not None else max(base, WATER + 7.0) for h in hs]
        decks.append((line, width, hs[0], hs[1], tags))

        L = line.length
        statues = "Karlův" in (tags.get("name") or "")
        for i in range(len(pts) - 1):
            a, b = pts[i], pts[i + 1]
            ya = bridge_y(line, line.project(Point(a)), hs[0], hs[1], tags)
            yb = bridge_y(line, line.project(Point(b)), hs[0], hs[1], tags)
            seg = np.array(b) - np.array(a)
            sl = np.linalg.norm(seg)
            if sl < 0.2:
                continue
            d = seg / sl
            r = np.array([-d[1], d[0]])
            hw = width / 2
            A_l, A_r = a + r * hw, a - r * hw
            B_l, B_r = b + r * hw, b - r * hw
            mid = (a + b) / 2
            # Charles Bridge is drawn by tools/landmarks/build_landmarks.py (arches, towers, statues);
            # here it only gets its collision
            m = Mesh() if statues else chunks.mesh(mid[0], mid[1], "stone")
            cm = chunks.col(mid[0], mid[1])
            P = lambda q, y: (q[0], y, q[1])
            for mesh in (m, cm):
                mesh.quad(P(A_l, ya), P(A_r, ya), P(B_r, yb), P(B_l, yb), stone, normal=np.array([0, 1, 0]))
            m.quad(P(A_l, ya - 1.4), P(A_r, ya - 1.4), P(B_r, yb - 1.4), P(B_l, yb - 1.4), stone, normal=np.array([0, -1, 0]))
            for side, s in ((A_l, B_l), (A_r, B_r)):
                out = np.array([*(side - a), ])
                n3 = np.array([out[0], 0, out[1]])
                m.quad(P(side, ya - 1.4), P(s, yb - 1.4), P(s, yb + 1.0), P(side, ya + 1.0), stone, normal=n3)
                cm.quad(P(side, ya), P(s, yb), P(s, yb + 1.0), P(side, ya + 1.0), stone, normal=n3)
                inner_a = a + (side - a) * ((hw - 0.45) / hw)
                inner_b = b + (s - b) * ((hw - 0.45) / hw)
                m.quad(P(inner_a, ya), P(inner_b, yb), P(inner_b, yb + 1.0), P(inner_a, ya + 1.0), stone, normal=-n3)
                m.quad(P(inner_a, ya + 1.0), P(inner_b, yb + 1.0), P(s, yb + 1.0), P(side, ya + 1.0), stone, normal=np.array([0, 1, 0]))
        # piers every ~24 m over water
        t = 12.0
        while t < L:
            p = line.interpolate(t)
            if water.contains(p) and not statues:
                q = line.interpolate(min(L, t + 0.5))
                yaw = math.atan2(q.x - p.x, q.y - p.y)
                y = hs[0] + (hs[1] - hs[0]) * (t / L)
                h = y - 1.4 - (WATER - 6.0)
                chunks.mesh(p.x, p.y, "stone").box((p.x, WATER - 6.0 + h / 2, p.y), (width + 1.2, h, 4.0), stone, yaw)
            if statues and 8 < t < L - 8 and int(t) % 30 < 15:
                pass
            t += 24.0
        if False:
            t = 20.0
            while t < L - 15:
                p = line.interpolate(t)
                q = line.interpolate(t + 0.5)
                yaw = math.atan2(q.x - p.x, q.y - p.y)
                d = np.array([q.x - p.x, q.y - p.y])
                d /= np.linalg.norm(d)
                r = np.array([-d[1], d[0]])
                y = hs[0] + (hs[1] - hs[0]) * (t / L)
                for sgn in (-1, 1):
                    s = np.array([p.x, p.y]) + r * sgn * (width / 2 - 0.25)
                    sm = chunks.mesh(s[0], s[1], "stone")
                    sm.box((s[0], y + 1.6, s[1]), (1.1, 1.4, 1.1), stone, yaw)
                    sm.box((s[0], y + 3.3, s[1]), (0.7, 2.0, 0.6), dark, yaw)
                    sm.box((s[0], y + 4.55, s[1]), (0.35, 0.4, 0.35), dark, yaw)
                t += 15.0
    return decks


def build_embankments(water, H, decks, chunks):
    stone = lin((0.55, 0.5, 0.43)) + (0.0,)
    near_bridge = unary_union([d[0].buffer(d[1] * 0.5 + 2.5) for d in decks]) if decks else None
    n = 0
    for poly in getattr(water, "geoms", [water]):
        for ring in [poly.exterior] + list(poly.interiors):
            # split long edges into short pieces so the gaps under bridge ends are exact
            coords = []
            raw = np.array(ring.coords)
            for i in range(len(raw) - 1):
                n_sub = max(1, int(np.linalg.norm(raw[i + 1] - raw[i]) / 4.0))
                for k in range(n_sub):
                    coords.append(raw[i] + (raw[i + 1] - raw[i]) * (k / n_sub))
            coords.append(raw[-1])
            coords = np.array(coords)
            for i in range(len(coords) - 1):
                a, b = coords[i], coords[i + 1]
                L = np.linalg.norm(b - a)
                if L < 0.5:
                    continue
                mid = (a + b) / 2
                if not DATA_RECT.contains(Point(mid)):
                    continue
                if near_bridge is not None and near_bridge.contains(Point(mid)):
                    continue
                d = (b - a) / L
                nrm = np.array([d[1], -d[0]])
                if poly.contains(Point(mid + nrm * 1.0)):
                    nrm = -nrm   # nrm now points to the land
                land = float(sample(H, *(mid + nrm * 4.0)))
                if land < WATER + 1.2:
                    continue
                top = land + 0.9
                yaw = math.atan2(d[0], d[1])
                c = mid + nrm * 0.3
                hgt = top - (WATER - 3.0)
                chunks.mesh(c[0], c[1], "stone").box((c[0], WATER - 3.0 + hgt / 2, c[1]), (0.6, hgt, L + 0.3), stone, yaw)
                chunks.col(c[0], c[1]).box((c[0], WATER - 3.0 + hgt / 2, c[1]), (0.6, hgt, L + 0.3), stone, yaw)
                n += 1
    print("embankment segments:", n)


# ---------------------------------------------------------------------------
# Graphs (traffic, pedestrians)
# ---------------------------------------------------------------------------
def deck_height(decks, x, z):
    p = Point(x, z)
    for line, w, h0, h1, tags in decks:
        if line.distance(p) < w * 0.5 + 0.5:
            return bridge_y(line, line.project(p), h0, h1, tags)
    return None


MAX_DEV = None          # metres a simplified street may leave its true line (None = no limit)
def build_graph(feats, H, decks, types, footprints, simplify=True):
    nodes = {}
    adj = {}
    width = {}

    def nid(p):
        k = (round(p[0], 1), round(p[1], 1))
        if k not in nodes:
            nodes[k] = len(nodes)
        return nodes[k]

    for kind, tags, pts, rel in feats:
        if kind != "h" or tags.get("highway") not in types or tags.get("area") == "yes":
            continue
        if tags.get("tunnel") in ("yes", "building_passage") and types is CAR:
            continue
        w = way_width(tags)
        prev = None
        for p in pts:
            if not DATA_RECT.contains(Point(p)):
                prev = None
                continue
            i = nid(p)
            if prev is not None and prev != i:
                adj.setdefault(i, set()).add(prev)
                adj.setdefault(prev, set()).add(i)
                width[(min(i, prev), max(i, prev))] = w
            prev = i
    pos = {i: np.array(k) for k, i in nodes.items()}

    if simplify:
        gone = {}
        changed = True
        while changed:
            changed = False
            for i in list(adj.keys()):
                ns = adj.get(i)
                if ns is None or len(ns) != 2:
                    continue
                a, b = list(ns)
                v1 = pos[i] - pos[a]
                v2 = pos[b] - pos[i]
                l1, l2 = np.linalg.norm(v1), np.linalg.norm(v2)
                if l1 < 1e-6 or l2 < 1e-6:
                    continue
                cosang = np.dot(v1, v2) / (l1 * l2)
                if (cosang > 0.97 and l1 + l2 < 90) or l1 < 2.0 or l2 < 2.0:
                    if b in adj[a]:
                        continue
                    lost = gone.get((min(i, a), max(i, a)), []) + gone.get((min(i, b), max(i, b)), []) + [pos[i]]
                    if MAX_DEV is not None:
                        ch = pos[b] - pos[a]; cl = max(1e-6, np.linalg.norm(ch))
                        if max(abs(ch[0] * (q[1] - pos[a][1]) - ch[1] * (q[0] - pos[a][0])) / cl for q in lost) > MAX_DEV:
                            continue
                    gone[(min(a, b), max(a, b))] = lost
                    w = min(width.get((min(i, a), max(i, a)), 8), width.get((min(i, b), max(i, b)), 8))
                    adj[a].discard(i); adj[b].discard(i)
                    adj[a].add(b); adj[b].add(a)
                    width[(min(a, b), max(a, b))] = w
                    del adj[i]
                    changed = True

    # largest connected component
    seen = {}
    comp_id = 0
    best = None
    for s in adj:
        if s in seen:
            continue
        stack = [s]
        seen[s] = comp_id
        members = [s]
        while stack:
            n = stack.pop()
            for m in adj[n]:
                if m not in seen:
                    seen[m] = comp_id
                    stack.append(m)
                    members.append(m)
        if best is None or len(members) > len(best):
            best = members
        comp_id += 1
    keep = set(best or [])
    order = sorted(keep)
    index = {n: k for k, n in enumerate(order)}
    out_nodes = []
    for n in order:
        x, z = pos[n]
        y = deck_height(decks, x, z)
        if y is None:
            y = float(sample(H, x, z))
        out_nodes.append([round(float(x), 2), round(float(y), 2), round(float(z), 2)])
    out_edges = []
    for n in order:
        for m in adj[n]:
            if m in keep and n < m:
                out_edges.append([index[n], index[m], width.get((n, m), 8.0)])
    return out_nodes, out_edges


def free_spot(footprints, x, z, max_r=40):
    """Nearest point to (x, z) that is not inside a building."""
    if not footprints.contains(Point(x, z)):
        return x, z
    for r in np.arange(1, max_r, 1.0):
        for a in np.linspace(0, 2 * math.pi, 24, endpoint=False):
            px, pz = x + r * math.cos(a), z + r * math.sin(a)
            if not footprints.buffer(0.8).contains(Point(px, pz)):
                return px, pz
    return x, z


def nearest_node(nodes, x, z):
    arr = np.array(nodes)
    d = (arr[:, 0] - x) ** 2 + (arr[:, 2] - z) ** 2
    return int(np.argmin(d))


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
def main():
    feats = load_osm()
    H = make_heightmap()

    # Water: split the region by the river outline and keep the low face, minus islands
    region = box(-HALF, -HALF, HALF, HALF)
    river_lines = [LineString(p) for k, t, p, r in feats if k == "w" and r == "R19221"]
    faces = list(polygonize(unary_union([*(l.intersection(region) for l in river_lines), region.exterior])))
    best, best_h = None, 1e9
    for f in faces:
        xs = rng.uniform(f.bounds[0], f.bounds[2], 600)
        zs = rng.uniform(f.bounds[1], f.bounds[3], 600)
        m = shapely.contains_xy(f, xs, zs)
        if m.sum() < 5:
            continue
        h = sample(H, xs[m], zs[m]).mean()
        if h < best_h:
            best, best_h = f, h
    islands = [Polygon(p) for k, t, p, r in feats if k == "wi" and r == "R19221" and len(p) >= 4]
    water = best.difference(unary_union(islands)) if islands else best
    print("river area %.0f m2, %d islands" % (water.area, len(islands)))

    # Heights: everything on land at least 3 m above the river, river bed sloping down
    wmask = np.array(raster([water])) > 0
    land_d = distance_transform_edt(wmask)
    H = np.where(wmask, WATER - np.clip(1.0 + land_d * 0.35, 0, 5.0), np.maximum(H, WATER + 3.0)).astype(np.float32)

    chunks = Chunks()
    footprints = build_buildings(feats, H, chunks)
    decks = build_bridges(feats, H, water, chunks)
    build_embankments(water, H, decks, chunks)

    os.makedirs(os.path.join(PROJECT, "city"), exist_ok=True)
    write_glb(chunks, os.path.join(PROJECT, "city", "prague.glb"))
    print("glb written")

    # Graphs
    car_nodes, car_edges = build_graph(feats, H, decks, CAR, footprints)
    ped_nodes, ped_edges = build_graph(feats, H, decks, FOOT, footprints)
    print("car graph %d nodes %d edges, foot graph %d nodes %d edges" % (len(car_nodes), len(car_edges), len(ped_nodes), len(ped_edges)))

    # Street lamps along car streets
    lamps = []
    cn = np.array(car_nodes)
    fp_buf = footprints.buffer(0.3)
    for a, b, w in car_edges:
        A, B = cn[a][[0, 2]], cn[b][[0, 2]]
        L = np.linalg.norm(B - A)
        if L < 10:
            continue
        d = (B - A) / L
        r = np.array([-d[1], d[0]])
        t = 14.0
        side = 1
        while t < L - 14:
            p = A + d * t + r * side * (w / 2 + 1.3)
            if not fp_buf.contains(Point(p)) and not water.contains(Point(p)):
                y = deck_height(decks, *p)
                if y is None:
                    y = float(sample(H, *p))
                lamps.append([round(float(p[0]), 2), round(y, 2), round(float(p[1]), 2)])
            t += 28.0
            side = -side
    print("lamps:", len(lamps))

    # Places
    def P(lat, lon):
        x, z = world(lat, lon)
        x, z = free_spot(footprints, x, z)
        y = deck_height(decks, x, z)
        return [round(x, 2), round(float(sample(H, x, z)) if y is None else y, 2), round(z, 2)]

    start = P(50.08752, 14.42098)          # Staroměstské náměstí
    sramek = P(50.08786, 14.42158)         # by the Jan Hus memorial
    kampa = world(50.08572, 14.40822)      # Na Kampě
    van_node = nearest_node(car_nodes, start[0] + 40, start[2] + 60)
    drop_node = nearest_node(car_nodes, kampa[0], kampa[1])
    dn = car_nodes[drop_node]
    vx, vz = free_spot(footprints, dn[0] + 6.0, dn[2] + 2.0)
    vavra = [round(vx, 2), round(float(sample(H, vx, vz)), 2), round(vz, 2)]
    e46_node = nearest_node(car_nodes, start[0] - 30, start[2] - 40)
    # parked cars on streets near the start
    parked = []
    for a, b, w in car_edges:
        A, B = cn[a], cn[b]
        L = np.linalg.norm((B - A)[[0, 2]])
        mid = (A + B) / 2
        if L < 25 or np.linalg.norm(mid[[0, 2]] - np.array([start[0], start[2]])) > 450:
            continue
        parked.append([a, b])
    rng.shuffle(parked)

    data = {
        "water_level": WATER,
        "car_nodes": car_nodes, "car_edges": car_edges,
        "ped_nodes": ped_nodes, "ped_edges": ped_edges,
        "lamps": lamps,
        "places": {"start": start, "sramek": sramek, "vavra": vavra},
        "nodes": {"van": van_node, "drop": drop_node, "e46": e46_node},
        "parked_edges": parked[:14],
        "attribution": "Map data © OpenStreetMap contributors (ODbL). Elevation: EU-DEM v1.1 (Copernicus).",
    }
    with open(os.path.join(PROJECT, "city", "prague.json"), "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, separators=(",", ":"))

    # Terrain control map: 0 grass, 1 rock, 2 cobbles (streets), 3 paving (squares, pavements)
    AUTO = 1
    paving = (3 << 27) | (3 << 22)
    cobble = (2 << 27) | (2 << 22)
    ctrl = np.full((SIZE, SIZE), AUTO, np.uint32)
    city_zone = binary_dilation(np.array(raster([footprints])) > 0, iterations=14)
    foot_polys = []
    car_polys = []
    for kind, tags, pts, rel in feats:
        if kind != "h":
            continue
        hw = tags.get("highway")
        if tags.get("area") == "yes":
            continue
        line = LineString(pts)
        if hw in CAR and hw != "pedestrian":
            car_polys.append(line.buffer(way_width(tags) / 2, cap_style="flat"))
        elif hw in ("footway", "pedestrian", "steps", "path", "cycleway"):
            foot_polys.append(line.buffer(1.5 if hw != "pedestrian" else 4.0))
    areas = [p for p, t in polygons_of(feats, {"h"}) if t.get("area") == "yes" or t.get("highway") == "pedestrian"]
    streets = np.array(raster(car_polys)) > 0
    city_zone |= binary_dilation(streets, iterations=6)
    ctrl[city_zone] = paving
    greens = [p for p, t in polygons_of(feats, {"g"})]
    gmask = np.array(raster(greens)) > 0
    ctrl[gmask] = AUTO
    ctrl[np.array(raster(foot_polys + areas)) > 0] = paving
    ctrl[streets] = cobble
    ctrl[wmask] = AUTO
    out = os.path.join(PROJECT, "tools", "terrain_src")
    os.makedirs(out, exist_ok=True)
    H.astype(np.float32).tofile(os.path.join(out, "heightmap.r32"))
    ctrl.view(np.float32).tofile(os.path.join(out, "control.r32"))

    # Trees: parks and gardens from OSM, plus woods on the hills outside the mapped area
    trees = []
    blocked = city_zone & ~gmask | wmask | (np.array(raster([footprints], buffer=2.0)) > 0) | streets
    for poly, tags in polygons_of(feats, {"g"}):
        dense = tags.get("natural") in ("wood", "scrub") or tags.get("landuse") == "forest"
        per = 45.0 if dense else 140.0
        n = int(poly.area / per)
        if n <= 0:
            continue
        xs = rng.uniform(poly.bounds[0], poly.bounds[2], n * 3)
        zs = rng.uniform(poly.bounds[1], poly.bounds[3], n * 3)
        ok = shapely.contains_xy(poly, xs, zs)
        for x, z in list(zip(xs[ok], zs[ok]))[:n]:
            ix, iz = int(x + HALF), int(z + HALF)
            if 0 <= ix < SIZE and 0 <= iz < SIZE and not blocked[iz, ix]:
                trees.append((x, z, 1.0 if dense and rng.random() < 0.5 else 0.0))
    gx, gz = np.meshgrid(np.arange(-HALF + 15, HALF - 15, 9.0), np.arange(-HALF + 15, HALF - 15, 9.0))
    px = gx.ravel() + rng.uniform(-4, 4, gx.size)
    pz = gz.ravel() + rng.uniform(-4, 4, gz.size)
    outside = ~shapely.contains_xy(DATA_RECT.buffer(40), px, pz)
    hgt = sample(H, px, pz)
    keep = outside & (hgt > WATER + 8) & (rng.uniform(0, 1, px.size) < 0.35)
    for x, z in zip(px[keep], pz[keep]):
        if not wmask[int(z + HALF), int(x + HALF)]:
            trees.append((x, z, 1.0 if rng.random() < 0.45 else 0.0))
    T = []
    for x, z, k in trees:
        T.append([x, float(sample(H, x, z)) - 0.2, z, rng.uniform(0, 2 * math.pi), rng.uniform(0.8, 1.4), k])
    np.array(T, np.float32).tofile(os.path.join(out, "trees.f32"))
    print("trees:", len(T))


if __name__ == "__main__":
    main()
