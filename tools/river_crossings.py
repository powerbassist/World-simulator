"""V5.4d T3 (D6): the river class per crossing, for the route search (docs/design/v5.4d-route-drawing.md).

Dev only, never shipped, stdlib only. Reads files already in data/network/ (no download, no
new source), writes data/network/river_crossings.geojson:

    python tools/river_crossings.py selftest
    python tools/river_crossings.py build            # rewrites the file
    python tools/river_crossings.py check            # CI: the file is the build of its inputs, and sound

One LineString per stretch of crossable water, `id` (r0001..), `class` ("navigable" or "other"),
`name` and `width_m` and `reach` only where the source has them (never carried along a river,
never invented), `src` ("ne": a rivers_ne stretch; "egm": a waterways_egm line with no river
line beside it, a canal or a river Natural Earth lacks). Navigable = on a waterway row: a
rivers_ne stretch with a waterways_egm line running along it (within river_polygons.NE_JOIN_KM,
aligned by NE_ALIGN, the same join that gives it a width), or a river waterways_ne names (the
Dnipro). Rivers and waterways are two scales of one river, so a waterway beside a river line is
NOT written again: one river is one crossing. Lines inside a `lakes_ne` polygon are open water, the
search's mask, and are left out. A run shorter than river_polygons.RUN_KM between two runs of
the other kind takes theirs, so a canal weaving beside a river does not flicker its class. The
build asserts every km in is a km out, in a lake or beside a river line.

The surfaces (rivers_egm_poly, rivers_osm_poly) are not copied: `reach_class` in the header, by
`reach` id, says which are navigable (a waterway line or a navigable stretch has a middle inside
the polygon) and which are `other`; a surface with no line through it is `other`. The OSM
reaches go in their own file, river_crossings_osm.json, because an OSM id is ODbL (one source a file).
"""
import argparse
import json
import math
import os
import sys
from collections import defaultdict

import network_gate_probe as net
import network_import as imp
import river_polygons as rp

DATA = os.path.join(str(imp.ROOT), "data", "network")
NAME = "river_crossings.geojson"
OSM_NAME = "river_crossings_osm.json"
INPUTS = ("rivers_ne.geojson", "waterways_egm.geojson", "waterways_ne.geojson", "lakes_ne.geojson",
          "rivers_egm_poly.geojson")
OSM_INPUT = "rivers_osm_poly.geojson"
OSM_HEAD = {"source": "OpenStreetMap river surfaces via the Geofabrik Europe extract", "licence": "ODbL-1.0",
            "attribution": "(c) OpenStreetMap contributors, https://www.openstreetmap.org/copyright",
            "changes": "the class of each surface, made by tools/river_crossings.py from rivers_osm_poly.geojson "
                       "and the stretches of river_crossings.geojson"}
CLASSES = ("navigable", "other")
SHORT_KM = rp.RUN_KM  # a run this short between two equal neighbours is the weave of two scales
HEAD = {"source": "Natural Earth v5.1.2, 1:10m (rivers, lakes); EuroGlobalMap 2026, (c) EuroGeographics "
                  "(waterways, widths)",
        "licence": imp.EGM["licence"], "attribution": imp.EGM["attribution"],
        "changes": "the class and the single crossing per river made by tools/river_crossings.py; not an "
                   "official product of EuroGeographics or the national mapping agencies"}


class Segments:
    """Short pieces of line, kept by cell, asked whether one runs along another."""

    def __init__(self):
        self.grid = defaultdict(list)

    def add(self, points):
        for a, b, _, _ in rp.densify(points):
            self.grid[rp.cell((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)].append((a, b))

    def along(self, a, b):
        """True if a piece within NE_JOIN_KM of a-b's middle runs within NE_ALIGN of its bearing."""
        x, y = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
        k = math.cos(math.radians(y))
        ux, uy = (b[0] - a[0]) * k, b[1] - a[1]
        length = math.hypot(ux, uy) or 1.0
        cx, cy = rp.cell(x, y)
        reach = int(rp.NE_JOIN_KM / (111.32 * k * rp.WIDTH_CELL)) + 1
        for i in range(cx - reach, cx + reach + 1):
            for j in range(cy - 1, cy + 2):
                for p, q in self.grid.get((i, j), ()):
                    vx, vy = (q[0] - p[0]) * k, q[1] - p[1]
                    other = math.hypot(vx, vy)
                    if (other and abs(ux * vx + uy * vy) / length / other >= rp.NE_ALIGN
                            and net.seg_km((x, y), p, q) <= rp.NE_JOIN_KM):
                        return True
        return False


class Lakes:
    def __init__(self, features):
        self.polys = []
        for f in features:
            for rings in ([f["geometry"]["coordinates"]] if f["geometry"]["type"] == "Polygon"
                          else f["geometry"]["coordinates"]):
                xs = [p[0] for p in rings[0]]
                ys = [p[1] for p in rings[0]]
                self.polys.append((min(xs), min(ys), max(xs), max(ys), rings))

    def inside(self, x, y):
        return any(x0 <= x <= x1 and y0 <= y <= y1 and net.in_ring(x, y, rings[0])
                   and not any(net.in_ring(x, y, hole) for hole in rings[1:])
                   for x0, y0, x1, y1, rings in self.polys)


def flip_short(values, km, only=None):
    """A run under SHORT_KM between two runs of one other value takes it, the first such first.
    `only`: take it only when that is the value the run takes (the waterway pass merges a gap in
    the cover, never turns river-covered water back into a second line)."""
    values = list(values)
    while True:
        runs = rp.runs_of(values, km)
        for n in range(1, len(runs) - 1):
            if runs[n][3] < SHORT_KM and runs[n - 1][0] == runs[n + 1][0] and only in (None, runs[n - 1][0]):
                values[runs[n][1]:runs[n][2]] = [runs[n - 1][0]] * (runs[n][2] - runs[n][1])
                break
        else:
            return values


def stretches(pieces, states):
    """[(state, points, km)] per run of equal state; the source's own vertices plus the run ends."""
    km = [p[2] for p in pieces]
    out = []
    for state, first, last, length in rp.runs_of(states, km):
        run = pieces[first:last]
        kept = [run[0][0]] + [b for i, (_, b, _, source_end) in enumerate(run) if source_end or i == len(run) - 1]
        out.append((state, imp.rounded(kept), length))
    return out


def make(rivers, waterways, navigable_names, lakes):
    """rivers: GeoJSON features (name, width_m, reach); waterways: LineString features; navigable_names:
    the rivers a waterway row names; lakes: GeoJSON features. -> (features, km table)."""
    lake = Lakes(lakes)
    along_waterway, along_river = Segments(), Segments()
    for f in waterways:
        for points in net.lines_of(f["geometry"]):
            along_waterway.add(points)
    for f in rivers:
        for points in net.lines_of(f["geometry"]):
            along_river.add(points)
    km = defaultdict(float)
    rows = []

    def emit(src, state, points, length, props):
        if len(points) < 2:
            km["degenerate"] += length
            return
        km[state] += length
        extra = {k: v for k, v in props.items() if v is not None}
        rows.append(imp.feature("LineString", points, id="r%04d" % (len(rows) + 1), **extra,
                                **{"class": state, "src": src}))

    for f in rivers:
        p = f["properties"]
        for points in net.lines_of(f["geometry"]):
            pieces = list(rp.densify(points))
            km_each = [x[2] for x in pieces]
            navigable = flip_short([p.get("name") in navigable_names or along_waterway.along(a, b)
                                    for a, b, _, _ in pieces], km_each)
            states = ["lake" if lake.inside((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
                      else ("navigable" if nav else "other") for (a, b, _, _), nav in zip(pieces, navigable)]
            for state, kept, length in stretches(pieces, states):
                if state == "lake":
                    km["lake"] += length
                else:
                    emit("ne", state, kept, length, {"name": p.get("name") or None, "width_m": p.get("width_m"),
                                                     "reach": p.get("reach")})
    km_rivers = dict(km)
    for f in waterways:
        for points in net.lines_of(f["geometry"]):
            pieces = list(rp.densify(points))
            km_each = [x[2] for x in pieces]
            beside = flip_short([along_river.along(a, b) for a, b, _, _ in pieces], km_each, only=True)
            states = ["lake" if lake.inside((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
                      else ("beside" if b_ else "navigable") for (a, b, _, _), b_ in zip(pieces, beside)]
            for state, kept, length in stretches(pieces, states):
                if state in ("lake", "beside"):
                    km["waterway_" + state] += length
                else:
                    emit("egm", state, kept, length, {})
    # Every km in is a km out, in a lake, or beside a river line: a split loses none.
    want = sum(net.km(a, b) for f in rivers for pts in net.lines_of(f["geometry"]) for a, b in zip(pts, pts[1:]))
    got = sum(km_rivers.get(k, 0.0) for k in ("navigable", "other", "lake", "degenerate"))
    assert abs(want - got) < 1e-6 * max(1.0, want), "rivers: %.3f km in, %.3f out" % (want, got)
    want = sum(net.km(a, b) for f in waterways for pts in net.lines_of(f["geometry"]) for a, b in zip(pts, pts[1:]))
    got = (km["navigable"] - km_rivers.get("navigable", 0.0) + km["waterway_lake"] + km["waterway_beside"]
           + (km["degenerate"] - km_rivers.get("degenerate", 0.0)))
    assert abs(want - got) < 1e-6 * max(1.0, want), "waterways: %.3f km in, %.3f out" % (want, got)
    return rows, {k: round(v, 1) for k, v in sorted(km.items())}


def reach_class(polygons, rows, waterways):
    """{reach: class} for the surface features: navigable if a waterway line's piece or a navigable
    stretch has its middle inside the polygon (shell, less its holes), else other."""
    grid = defaultdict(list)

    def add(points):
        for a, b, _, _ in rp.densify(points):
            x, y = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
            grid[rp.cell(x, y)].append((x, y))

    for f in waterways:
        for points in net.lines_of(f["geometry"]):
            add(points)
    for r in rows:
        if r["properties"]["class"] == "navigable":
            add(r["geometry"]["coordinates"])
    out = {}
    for f in polygons:
        reach, rings = f["properties"]["reach"], f["geometry"]["coordinates"]
        xs, ys = [p[0] for p in rings[0]], [p[1] for p in rings[0]]
        (i0, j0), (i1, j1) = rp.cell(min(xs), min(ys)), rp.cell(max(xs), max(ys))
        wet = any(net.in_ring(x, y, rings[0]) and not any(net.in_ring(x, y, h) for h in rings[1:])
                  for i in range(i0, i1 + 1) for j in range(j0, j1 + 1) for x, y in grid.get((i, j), ()))
        out[reach] = "navigable" if wet or out.get(reach) == "navigable" else "other"
    return dict(sorted(out.items()))


def load(data=DATA):
    docs = {n: net.load_json(os.path.join(data, n)) for n in INPUTS}
    return (docs["rivers_ne.geojson"]["features"], docs["waterways_egm.geojson"]["features"],
            list(docs["waterways_ne.geojson"]["navigable"]), docs["lakes_ne.geojson"]["features"])


def head_of(data=DATA, names=INPUTS):
    return {"inputs_sha256": {n: imp.sha256(os.path.join(data, n)) for n in names}}


def documents(data=DATA):
    """{file name: text}, and the stretches and km for the report."""
    rivers, waterways, navigable, lakes = load(data)
    rows, km = make(rivers, waterways, navigable, lakes)
    egm = net.load_json(os.path.join(data, "rivers_egm_poly.geojson"))["features"]
    osm = net.load_json(os.path.join(data, OSM_INPUT))["features"]
    main = {"type": "FeatureCollection", **HEAD, **head_of(data), "km": km, "reach_class": reach_class(egm, rows, waterways)}
    side = {**OSM_HEAD, **head_of(data, INPUTS + (OSM_INPUT,)), "reach_class": reach_class(osm, rows, waterways)}
    return ({NAME: imp.document(main, "features", rows),
             OSM_NAME: json.dumps(side, ensure_ascii=False, separators=(",", ":")) + "\n"}, rows, km, main["reach_class"], side["reach_class"])


def with_width_km(rows):
    return sum(net.km(a, b) for r in rows if "width_m" in r["properties"]
               for a, b in zip(r["geometry"]["coordinates"], r["geometry"]["coordinates"][1:]))


def build(args):
    texts, rows, km, egm, osm = documents(args.data)
    for name, text in texts.items():
        with open(os.path.join(args.data, name), "w", encoding="utf-8", newline="") as f:
            f.write(text)
    count = lambda t: {c: sum(v == c for v in t.values()) for c in CLASSES}
    print("%s: %d stretches, %s km, %.0f km with a width; surfaces egm %s osm %s; %d + %d bytes" % (
        NAME, len(rows), km, with_width_km(rows), count(egm), count(osm), *map(len, texts.values())))


def check(args):
    """The committed files are the build of their inputs; every stretch and surface has a class; ids are
    unique; a width is the width of a rivers_ne stretch of that name (never invented); every surface of
    the two polygon files has a class."""
    texts, rows, _, egm, osm = documents(args.data)
    for name, text in texts.items():
        with open(os.path.join(args.data, name), encoding="utf-8", newline="") as f:
            assert f.read() == text, name + " is not the build of its inputs: run `build`"
    assert len({r["properties"]["id"] for r in rows}) == len(rows), "ids repeat"
    assert all(r["properties"]["class"] in CLASSES for r in rows), "a stretch without a class"
    assert all(c in CLASSES for c in list(egm.values()) + list(osm.values())), "a surface without a class"
    for table, file in ((egm, "rivers_egm_poly.geojson"), (osm, OSM_INPUT)):
        reaches = {f["properties"]["reach"] for f in net.load_json(os.path.join(args.data, file))["features"]}
        assert set(table) == reaches, file + ": a surface without a class"
    widths = {(f["properties"].get("name") or None, f["properties"]["width_m"]) for f in load(args.data)[0]
              if "width_m" in f["properties"]}
    assert all((r["properties"].get("name"), r["properties"]["width_m"]) in widths
               for r in rows if "width_m" in r["properties"]), "a width the source does not give"
    print("river_crossings check: ok, %d stretches, %d + %d surfaces" % (len(rows), len(egm), len(osm)))


def line(x0, y0, x1, y1, **props):
    return {"type": "Feature", "properties": props, "geometry": {"type": "LineString", "coordinates": [[x0, y0], [x1, y1]]}}


def selftest():
    # 1.0 degree of longitude at 50 N is about 71 km: a river of 100 km runs 1.4 degrees.
    river = line(10.0, 50.0, 11.4, 50.0, name="Elb", width_m=120)
    # A waterway along the middle 30 km, 0.5 km north of it (the two scales of one river).
    along = line(10.5, 50.004, 10.92, 50.004)
    rows, km = make([river], [along], [], [])
    classes = [(r["properties"]["class"], r["properties"].get("name")) for r in rows]
    assert [c for c, _ in classes] == ["other", "navigable", "other"], classes
    assert all(r["properties"]["src"] == "ne" for r in rows), "the waterway beside a river is not written again"
    assert all(r["properties"].get("width_m") == 120 for r in rows) and km["waterway_beside"] > 29, km
    # A river with no width keeps none: nothing is carried along a river.
    rows, _ = make([line(10.0, 50.0, 11.4, 50.0, name="Bare")], [along], [], [])
    assert not any("width_m" in r["properties"] for r in rows), "a width invented"
    # A canal with no river beside it is written once, navigable, with no name.
    canal = line(12.0, 51.0, 12.3, 51.0)
    rows, _ = make([river], [along, canal], [], [])
    assert [r["properties"]["src"] for r in rows] == ["ne", "ne", "ne", "egm"], rows
    assert rows[-1]["properties"]["class"] == "navigable" and "name" not in rows[-1]["properties"]
    # A waterway 4 km off, or crossing the river, is not on it: the river stays `other` (the waterway is its own line).
    for far in (line(10.5, 50.04, 10.92, 50.04), line(10.7, 49.9, 10.7, 50.1)):
        rows, _ = make([river], [far], [], [])
        assert [r["properties"]["class"] for r in rows if r["properties"]["src"] == "ne"] == ["other"], (far, rows)
    # A gap in the waterway's cover is the weave of two scales: one navigable stretch.
    # (the gap is 9 km, and each end's reach covers 1.5 km of it: 6 km is left, under SHORT_KM).
    parts = [line(10.5, 50.004, 10.7, 50.004), line(10.83, 50.004, 10.92, 50.004)]
    rows, _ = make([river], parts, [], [])
    assert [r["properties"]["class"] for r in rows] == ["other", "navigable", "other"], rows
    # A river-covered stretch of a waterway (a 6 km wander of the river line) is never written again as a
    # second line, even between two uncovered runs: the gap in cover is merged, the cover is not undone.
    # (the river leaves the waterway on both sides and runs along it for 6 km between).
    wander = line(10.0, 50.0, 10.35, 50.0)
    wander["geometry"]["coordinates"] = [[10.0, 50.1], [10.15, 50.0], [10.235, 50.0], [10.35, 50.1]]
    rows, _ = make([wander], [line(10.0, 50.0, 10.35, 50.0)], [], [])
    middle = [r for r in rows if r["properties"]["src"] == "egm" and min(x for x, _ in r["geometry"]["coordinates"]) < 10.2 < max(x for x, _ in r["geometry"]["coordinates"])]
    assert not middle and any(r["properties"]["src"] == "egm" for r in rows), rows
    # A waterway named by the Natural Earth row (the Dnipro) is navigable whole, with no waterway line.
    rows, _ = make([line(30.0, 50.0, 30.5, 50.0, name="Dnipro")], [], ["Dnipro"], [])
    assert [r["properties"]["class"] for r in rows] == ["navigable"]
    # A lake takes its stretch out of the file, and the km are accounted.
    lake = {"type": "Feature", "properties": {}, "geometry": {"type": "Polygon", "coordinates": [
        [[10.6, 49.9], [10.8, 49.9], [10.8, 50.1], [10.6, 50.1], [10.6, 49.9]]]}}
    rows, km = make([river], [], [], [lake])
    assert [r["properties"]["class"] for r in rows] == ["other", "other"] and 12 < km["lake"] < 16, (rows, km)
    # A bend of a river keeps every source vertex: the stretch is the river, not a chord.
    bend = {"type": "Feature", "properties": {"name": "B"}, "geometry": {"type": "LineString",
            "coordinates": [[10.0, 50.0], [10.1, 50.05], [10.2, 50.0]]}}
    rows, _ = make([bend], [], [], [])
    assert len(rows[0]["geometry"]["coordinates"]) == 3, rows
    # "Along" means near AND parallel: a piece across the river's bearing, or 3 km off, is not along it.
    seg = Segments()
    seg.add([[10.0, 50.0], [10.5, 50.0]])
    assert seg.along([10.1, 50.004], [10.12, 50.004]) and not seg.along([10.1, 50.04], [10.12, 50.04])
    assert not seg.along([10.2, 49.995], [10.2, 50.005]), "a piece across the line is not along it"
    # A surface is navigable if a waterway runs in it or a navigable stretch does, else other; the
    # same reach in two pieces is navigable if either is.
    def strip(x0, x1, reach):
        return {"type": "Feature", "properties": {"reach": reach}, "geometry": {"type": "Polygon", "coordinates": [
            [[x0, 49.99], [x1, 49.99], [x1, 50.01], [x0, 50.01], [x0, 49.99]]]}}
    rows, _ = make([river], [along], [], [])
    got = reach_class([strip(10.6, 10.8, "a"), strip(10.0, 10.2, "b"), strip(12.0, 12.2, "c"),
                       strip(10.0, 10.2, "d"), strip(10.7, 10.8, "d"), strip(10.0, 10.1, "e")], rows, [along])
    assert got == {"a": "navigable", "b": "other", "c": "other", "d": "navigable", "e": "other"}, got
    # A surface holding only the waterway line (the river it runs beside lies outside it) is navigable.
    beside = {"type": "Feature", "properties": {"reach": "f"}, "geometry": {"type": "Polygon", "coordinates": [
        [[10.6, 50.003], [10.8, 50.003], [10.8, 50.005], [10.6, 50.005], [10.6, 50.003]]]}}
    assert reach_class([beside], rows, [along]) == {"f": "navigable"}
    assert reach_class([beside], rows, []) == {"f": "other"}
    print("river_crossings selftest: ok")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("selftest")
    for name in ("build", "check"):
        sub.add_parser(name).add_argument("--data", default=DATA)
    args = ap.parse_args()
    {"selftest": lambda a: selftest(), "build": build, "check": check}[args.cmd](args)


if __name__ == "__main__":
    sys.exit(main())
