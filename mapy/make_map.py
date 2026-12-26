"""Draws the TAB map (ui/map.png) from the same OpenStreetMap data as the city.

One pixel is one metre; the image covers the whole 2048 x 2048 m world, with the
origin (Charles Bridge) in the middle. Styled like an old printed city plan.

    python3 tools/osm/make_map.py
"""
import math
import os
import sys

import cairocffi as cairo
import numpy as np
import shapely
from shapely.geometry import LineString, Polygon, box
from shapely.ops import polygonize, unary_union

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_prague as bp  # noqa: E402

N = 2048
OUT = os.path.join(bp.PROJECT, "ui", "map.png")

PAPER = (0.86, 0.81, 0.68)
BLOCK = (0.66, 0.55, 0.42)
CHURCH = (0.55, 0.38, 0.30)
GREEN = (0.62, 0.70, 0.48)
WATER = (0.42, 0.56, 0.62)
STREET = (0.96, 0.93, 0.84)
FOOT = (0.92, 0.88, 0.76)
INK = (0.25, 0.2, 0.15)


def px(x, z):
    return x + bp.HALF, z + bp.HALF


def poly_path(ctx, geom):
    for g in getattr(geom, "geoms", [geom]):
        if not isinstance(g, Polygon):
            continue
        for ring in [g.exterior, *g.interiors]:
            c = list(ring.coords)
            ctx.move_to(*px(*c[0]))
            for p in c[1:]:
                ctx.line_to(*px(*p))
            ctx.close_path()


def fill(ctx, geoms, colour):
    ctx.set_source_rgb(*colour)
    ctx.set_fill_rule(cairo.FILL_RULE_EVEN_ODD)
    for g in geoms:
        poly_path(ctx, g)
        ctx.fill()


def main():
    feats = bp.load_osm()
    H = bp.make_heightmap()

    # The river, found the same way as in build_prague.py
    rng = np.random.default_rng(1)
    region = box(-bp.HALF, -bp.HALF, bp.HALF, bp.HALF)
    lines = [LineString(p) for k, t, p, r in feats if k == "w" and r == "R19221"]
    faces = list(polygonize(unary_union([*(l.intersection(region) for l in lines), region.exterior])))
    best, best_h = None, 1e9
    for f in faces:
        xs = rng.uniform(f.bounds[0], f.bounds[2], 600)
        zs = rng.uniform(f.bounds[1], f.bounds[3], 600)
        m = shapely.contains_xy(f, xs, zs)
        if m.sum() < 5:
            continue
        h = bp.sample(H, xs[m], zs[m]).mean()
        if h < best_h:
            best, best_h = f, h
    islands = [Polygon(p) for k, t, p, r in feats if k == "wi" and r == "R19221" and len(p) >= 4]
    water = best.difference(unary_union(islands)) if islands else best

    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, N, N)
    ctx = cairo.Context(surf)
    ctx.set_source_rgb(*PAPER)
    ctx.paint()

    fill(ctx, [p for p, t in bp.polygons_of(feats, {"g"})], GREEN)
    fill(ctx, [water], WATER)

    # Streets: footways thin, car streets by width, outlined in ink
    ctx.set_line_cap(cairo.LINE_CAP_ROUND)
    ctx.set_line_join(cairo.LINE_JOIN_ROUND)
    ways = [(t, p) for k, t, p, r in feats if k == "h" and t.get("area") != "yes"]
    car = [(t, p) for t, p in ways if t.get("highway") in bp.CAR and t.get("highway") not in bp.FOOT]
    foot = [(t, p) for t, p in ways if t.get("highway") in bp.FOOT]

    def stroke(items, width_of, colour):
        ctx.set_source_rgb(*colour)
        for t, p in items:
            ctx.set_line_width(width_of(t))
            ctx.move_to(*px(*p[0]))
            for q in p[1:]:
                ctx.line_to(*px(*q))
            ctx.stroke()

    squares = [p for p, t in bp.polygons_of(feats, {"h"}) if t.get("area") == "yes" or t.get("highway") == "pedestrian"]
    fill(ctx, squares, FOOT)
    stroke(foot, lambda t: 2.5, FOOT)
    stroke(car, lambda t: bp.way_width(t) + 2.6, INK)
    stroke(car, lambda t: bp.way_width(t), STREET)

    # Buildings
    blds = [(p, t) for p, t in bp.polygons_of(feats, {"b"}) if "building" in t and t.get("building") not in ("ruins", "no")]
    churchy = [p for p, t in blds if t.get("building") in bp.CHURCHY or t.get("amenity") == "place_of_worship"]
    fill(ctx, [p for p, t in blds], BLOCK)
    fill(ctx, churchy, CHURCH)
    ctx.set_source_rgba(*INK, 0.6)
    ctx.set_line_width(0.8)
    for p, t in blds:
        poly_path(ctx, p)
        ctx.stroke()

    # River bank line
    ctx.set_source_rgba(0.2, 0.3, 0.38, 0.9)
    ctx.set_line_width(2.0)
    poly_path(ctx, water)
    ctx.stroke()

    # Bridges on top of the water
    bridges = [(t, p) for t, p in ways if t.get("bridge") and t.get("highway")]
    stroke(bridges, lambda t: max(bp.way_width(t), 6.0) + 4.0, INK)
    stroke(bridges, lambda t: max(bp.way_width(t), 6.0), STREET)

    # Airfield (tools/build_airport.py)
    ap_path = os.path.join(bp.PROJECT, "city", "airport.json")
    if os.path.exists(ap_path):
        import json
        ap = json.load(open(ap_path))
        fx0, fx1, fz0, fz1 = ap["field"]
        ctx.set_source_rgb(*GREEN)
        ctx.rectangle(*px(fx0, fz0), fx1 - fx0, fz1 - fz0)
        ctx.fill()
        road = ap["road_nodes"]
        ctx.set_line_width(ap["road_width"] + 2.6)
        ctx.set_source_rgb(*INK)
        ctx.move_to(*px(-181.4, -649.7))
        for q in road:
            ctx.line_to(*px(q[0], q[2]))
        ctx.stroke_preserve()
        ctx.set_line_width(ap["road_width"])
        ctx.set_source_rgb(*STREET)
        ctx.stroke()
        for r in (ap["runway"], ap["apron"]):
            ctx.set_source_rgb(0.72, 0.71, 0.68)
            ctx.rectangle(*px(r[0], r[2]), r[1] - r[0], r[3] - r[2])
            ctx.fill_preserve()
            ctx.set_source_rgb(*INK)
            ctx.set_line_width(1.5)
            ctx.stroke()
        ctx.set_source_rgb(*BLOCK)
        for (cx, cz, w, d) in [(-110, -822, 70, 14), (20, -872, 40, 30), (68, -872, 40, 30)]:
            ctx.rectangle(*px(cx - w / 2, cz - d / 2), w, d)
            ctx.fill()
        ctx.set_source_rgb(*INK)
        ctx.select_font_face("serif", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD)
        ctx.set_font_size(22)
        ctx.move_to(*px(-60, -975))
        ctx.show_text("LETIŠTĚ RUZYNĚ")

    # Paper grain
    img = np.ndarray((N, N, 4), np.uint8, surf.get_data())
    noise = np.random.default_rng(7).normal(0, 5, (N, N)).astype(np.int16)
    for c in range(3):
        img[..., c] = np.clip(img[..., c].astype(np.int16) + noise, 0, 255).astype(np.uint8)
    surf.mark_dirty()

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    surf.write_to_png(OUT)
    print("map written", OUT)


if __name__ == "__main__":
    main()
