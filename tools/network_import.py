"""V5.4b: the layers docs/network-data-gate.md ruled, imported into data/network/.

Dev only, never shipped, stdlib only. The linework is routed with the gate probe's own graph
and rule (tools/network_gate_probe.py), so the routed counts are #472's, then written as
GeoJSON in lon/lat at 4 decimals, simplified at the probe's SIMPLIFY_DEG. One source per file
(licence rule L2); each file names its source, licence and the sha256 of what it was read from.

  python tools/network_import.py selftest
  python tools/network_import.py build --egm EuroGlobalMap_2026.gpkg --ne NE_DIR \\
      --ne-roads ne_10m_roads.geojson \\
      --osm FRA,2026-11-27T21:21:21Z,rail_fra.geojson [--osm DEU,DATE,PATH ...]
  python tools/network_import.py express --osm rail_europe.geojson

`express` is the build's last step on its own (V5.4c 1.3, docs/design/v5.4c-network-spec.md):
it re-routes the speed file's rows by time over the Europe extract and adds the express rows.
It needs numpy and scipy and runs once, on the corridor rows `build` wrote (a second run is
refused: the nations' speed profile would have moved). `build` runs it when an --osm spec
covers every nation (ALL).

NE_DIR holds Natural Earth v5.1.2's railroads, rivers_lake_centerlines, lakes, ports and
airports GeoJSON. --osm takes tools/osm_rail_extract.py's output, one per nation or one
for them all (ALL, the Europe extract), with the extract's replication date. The same inputs
give the same bytes. `build` writes rivers_ne.geojson bare: run
tools/river_polygons.py build after it, which puts the widths back. With the Europe extract the build peaks at 6.5 GB of memory and takes
about 8 minutes.
"""
import argparse
import hashlib
import json
import os
import sys
from collections import Counter
from pathlib import Path
from types import SimpleNamespace

import network_gate_probe as net
from osm_rail_extract import ELECTRIFIED, band, speed

ROOT = Path(__file__).resolve().parent.parent
JOIN_KM = 2.0  # #472's headline joins
FIVE = ("ALB", "BIH", "BLR", "MNE", "TUR")  # the nations EGM's road layer lacks
# EGM codes a navigable watercourse NVS 3. The Rhone is coded 5 on part of its French run although
# it carries barges to Lyon, so its French features read as 3 (V5.4c 3.3). Ukraine's Dnipro is not
# here: EGM names none of its features, so no name selects it (docs/network-data-gate.md); it comes
# from Natural Earth's own file instead (NAVIGABLE_NE, waterways_ne.geojson, L2: one source a file).
NAVIGABLE_OVERRIDES = ("Le Rh\u00f4ne",)  # NAMN1, with ICC FR
NAVIGABLE_NE = ("Dnipro",)  # NE river names read as navigable where EGM codes none
NAVIGABLE = "NVS=3 OR (ICC = 'FR' AND NAMN1 IN (%s))" % ", ".join("'%s'" % n for n in NAVIGABLE_OVERRIDES)
EVERY_NATION = "ALL"  # an --osm spec's nation when its extract covers the whole roster
DECIMALS = 4

EGM_STATEMENTS = ("https://ome-download-data.s3.eu-west-1.amazonaws.com/euro-global-map/documents/"
                  "EGM+Attribution+statements.pdf")
EGM = {"source": "EuroGlobalMap 2026, (c) EuroGeographics", "licence": "LicenseRef-EuroGeographics-OpenData",
       "attribution": "This dataset includes Intellectual Property from European National Mapping and "
                      "Cadastral Authorities and is licensed on behalf of these by EuroGeographics. Original "
                      "dataset is available for free at https://www.mapsforeurope.org. Terms of the licence "
                      "available at https://www.mapsforeurope.org/licence All attribution statements can be found at "
                      + EGM_STATEMENTS,
       "changes": "simplified for the game, not an official product of EuroGeographics or the national "
                  "mapping agencies"}
NATURAL_EARTH = {"source": "Natural Earth v5.1.2, 1:10m", "licence": "LicenseRef-PublicDomain",
                 "changes": "simplified for the game"}
OSM = {"source": "OpenStreetMap railways via Geofabrik extracts", "licence": "ODbL-1.0",
       "attribution": "(c) OpenStreetMap contributors, https://www.openstreetmap.org/copyright",
       "changes": "derived per-edge shares and express rows, made by tools/network_import.py"}


def rounded(points):
    """[lon, lat] at 4 decimals, without the repeats the rounding makes."""
    out = []
    for x, y in points:
        p = [round(x, DECIMALS), round(y, DECIMALS)]
        if not out or out[-1] != p:
            out.append(p)
    return out


def line(points):
    return rounded(net.simplify(points, net.SIMPLIFY_DEG))


def ring(points):
    """A polygon ring simplified, or as it was where simplifying would leave no area."""
    out = line(points)
    return out if len(out) >= 4 else rounded(points)


def union_lines(graph, rows):
    """The routed paths as polylines, each segment once (#472's union)."""
    out = [line([graph.xy[n] for n in chain]) for chain in net.chains(net.used_segments(rows))]
    return [pts for pts in out if len(pts) > 1]


def water_lines(lines):
    """Short source features chained end to end, then simplified."""
    ids, xy, segments = {}, [], set()
    for source in lines:
        prev = None
        for p in source:
            key = (round(p[0], 5), round(p[1], 5))
            n = ids.get(key)
            if n is None:
                n = ids[key] = len(xy)
                xy.append(key)
            if prev is not None and prev != n:
                segments.add((min(prev, n), max(prev, n)))
            prev = n
    out = [line([xy[n] for n in chain]) for chain in net.chains(segments)]
    return [pts for pts in out if len(pts) > 1]


def rail_attributes(graph, path, tags):
    """Shares of one path's km by speed band and under power. A segment the join step added
    has no way behind it: speed "none", not electrified."""
    speeds, total, powered = Counter(), 0.0, 0.0
    for u, v in zip(path, path[1:]):
        d = net.km(graph.xy[u], graph.xy[v])
        way = tags.get(frozenset((u, v)), {})
        total += d
        speeds[band(speed(way.get("maxspeed")))] += d
        if way.get("electrified") in ELECTRIFIED:
            powered += d
    total = total or 1.0
    return {"speed": {k: round(speeds[k] / total, 3) for k in sorted(speeds)}, "electrified": round(powered / total, 3)}


def document(head, key, rows):
    """One JSON object: the header members on the first line, then one row of `key` per line."""
    dump = lambda v: json.dumps(v, ensure_ascii=False, separators=(",", ":"))
    return "%s,\n%s:[\n%s\n]}\n" % (dump(head)[:-1], dump(key), ",\n".join(dump(r) for r in rows))


def km_by_region(loc, features):
    """Each region's km of the lines drawn, by segment midpoint: the table the sim reads in place
    of the linework (V5.4c 3). Regions with none are absent."""
    out = {}
    for f in features:
        g = f["geometry"]
        for pts in g["coordinates"] if g["type"] == "MultiLineString" else [g["coordinates"]]:
            for p, q in zip(pts, pts[1:]):
                region = loc.find((p[0] + q[0]) / 2, (p[1] + q[1]) / 2)
                if region:
                    out[region] = out.get(region, 0.0) + net.km(p, q)
    return {r: round(out[r], 1) for r in sorted(out)}


def feature(kind, coordinates, **properties):
    return {"type": "Feature", "properties": properties, "geometry": {"type": kind, "coordinates": coordinates}}


def sha256(path):
    digest = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def write(out_dir, name, head, features, extra=None, key="features"):
    head = {**({"type": "FeatureCollection"} if key == "features" else {}), **head, **(extra or {})}
    path = os.path.join(out_dir, name)
    with open(path, "w", encoding="utf-8", newline="") as f:
        f.write(document(head, key, features))
    points = 0
    for row in features if key == "features" else []:
        kind, c = row["geometry"]["type"], row["geometry"]["coordinates"]
        points += (1 if kind == "Point" else len(c) if kind == "LineString" else
                   sum(len(p) for p in c) if kind in ("Polygon", "MultiLineString") else
                   sum(len(r) for p in c for r in p))
    print("%-28s %6d %s, %7d points, %d bytes" % (name, len(features), key, points, os.path.getsize(path)))


def route(loc, city, edges, corridors, lines):
    graph = net.Graph(lines, JOIN_KM)
    return graph, net.route_all(graph, loc, city, edges, corridors, net.SNAP_KM)


def lines_in_box(loc, path, table=None):
    out = []
    for props, geom in net.features(path, table):
        for pts in net.lines_of(geom):
            if len(pts) > 1 and loc.in_box(pts):
                out.append(pts)
    return out


def for_five(rows, nation, done):
    """Of NE's routed edges, those with an end in the five that no other file carries."""
    return [r for r in rows if net.routed(r) and (r["a"], r["b"]) not in done
            and (nation[r["a"]] in FIVE or nation[r["b"]] in FIVE)]


def edge_list(rows):
    return [[r["a"], r["b"], r["route_km"]] for r in rows]


def in_roster(loc, path, table=None, where=None, coast=False):
    """The features that touch a region, each with the first region any of its points is in."""
    find = (lambda x, y: loc.find(x, y) or loc.nearest(x, y, net.COAST_KM)) if coast else None
    for props, geom in net.features(path, table, where):
        regions = net.tally(geom, loc.find, loc.nation, find)[1]
        if regions:
            yield props, geom, sorted(regions)[0]


def build(args):
    os.makedirs(args.out, exist_ok=True)
    loc = net.Locator()
    city = net.anchors()
    edges = net.load_json(net.GRAPH)["edges"]
    corridors = net.corridors_of(loc, city, edges)
    ne = lambda name: os.path.join(args.ne, "ne_10m_%s.geojson" % name)

    def lines_file(name, head, source, graph, rows):
        write(args.out, name, {**head, "sha256": sha256(source)},
              [feature("LineString", pts) for pts in union_lines(graph, rows)], {"edges": edge_list(rows)})

    graph, rows = route(loc, city, edges, corridors, lines_in_box(loc, args.egm, "RoadL,FerryL"))
    egm_rows = [r for r in rows if net.routed(r)]
    lines_file("roads_egm.geojson", EGM, args.egm, graph, egm_rows)

    # Natural Earth for the five only, routed alone (L2) over the whole NE road layer, so a path
    # may cross a neighbour. An edge EGM routes is left to EGM, so no edge is drawn twice; Kosovo's
    # own roads are EGM's (parent ruling 2026-11-29). #472 counts the two files at 598 edges.
    graph, rows = route(loc, city, edges, corridors, lines_in_box(loc, args.ne_roads))
    ne_rows = for_five(rows, loc.nation, {(r["a"], r["b"]) for r in egm_rows})
    lines_file("roads_ne.geojson", NATURAL_EARTH, args.ne_roads, graph, ne_rows)
    print("road edges: %d EGM + %d NE = %d of %d" % (len(egm_rows), len(ne_rows), len(egm_rows) + len(ne_rows), len(edges)))

    graph, rows = route(loc, city, edges, corridors, lines_in_box(loc, ne("railroads")))
    rail_rows = [r for r in rows if net.routed(r)]
    lines_file("rail_ne.geojson", NATURAL_EARTH, ne("railroads"), graph, rail_rows)
    print("rail edges: %d of %d" % (len(rail_rows), len(edges)))

    source = ne("rivers_lake_centerlines")
    rivers = [feature("MultiLineString", [line(p) for p in net.lines_of(g)], name=p.get("name") or "")
              for p, g, _ in in_roster(loc, source)]
    write(args.out, "rivers_ne.geojson", {**NATURAL_EARTH, "sha256": sha256(source)}, rivers,
          {"km_by_region": km_by_region(loc, rivers)})

    source = ne("lakes")
    lakes = []
    for props, geom, _ in in_roster(loc, source):
        coords = geom["coordinates"]
        coords = ([ring(r) for r in coords] if geom["type"] == "Polygon" else
                  [[ring(r) for r in poly] for poly in coords])
        lakes.append(feature(geom["type"], coords, name=props.get("name") or ""))
    write(args.out, "lakes_ne.geojson", {**NATURAL_EARTH, "sha256": sha256(source)}, lakes)

    source_lines, count = [], 0
    for _, geom, _ in in_roster(loc, args.egm, "WatrcrsL", NAVIGABLE):
        count += 1
        source_lines += net.lines_of(geom)
    waterways = [feature("LineString", pts) for pts in water_lines(source_lines)]
    write(args.out, "waterways_egm.geojson", {**EGM, "sha256": sha256(args.egm)}, waterways,
          {"source_features": count, "overridden": list(NAVIGABLE_OVERRIDES),
           "km_by_region": km_by_region(loc, waterways)})

    # The Dnipro: Natural Earth's lines, the same ones rivers_ne.geojson draws, filed as navigable.
    source = ne("rivers_lake_centerlines")
    dnipro = [feature("MultiLineString", [line(p) for p in net.lines_of(g)], name=p.get("name") or "")
              for p, g, _ in in_roster(loc, source) if p.get("name") in NAVIGABLE_NE]
    write(args.out, "waterways_ne.geojson", {**NATURAL_EARTH, "sha256": sha256(source)}, dnipro,
          {"navigable": list(NAVIGABLE_NE), "km_by_region": km_by_region(loc, dnipro)})

    for name, keys in (("ports", ("name",)), ("airports", ("name", "type"))):
        source = ne(name)
        points = [feature("Point", rounded([g["coordinates"]])[0], region=region, **{k: p.get(k) or "" for k in keys})
                  for p, g, region in in_roster(loc, source, coast=True)]
        write(args.out, "%s_ne.geojson" % name, {**NATURAL_EARTH, "sha256": sha256(source)}, points)

    if args.osm:
        build_speeds(args, loc, city, edges, corridors)
        everywhere = [spec.split(",", 2)[2] for spec in args.osm if spec.split(",", 2)[0] == EVERY_NATION]
        if everywhere:  # one extract covers the roster; a second would be refused after the first rewrote the file
            time_route(args.out, everywhere[0])


def covered_by(nation, loc):
    """The nations one --osm spec covers: its own, or every nation of the regions."""
    return set(loc.nation.values()) if nation == EVERY_NATION else {nation}


def way_tags(graph, lines, ways, rows):
    """The tags of the way behind each segment a routed path uses; the first way given wins."""
    used = {frozenset(s) for s in net.used_segments(rows)}
    tags = {}
    for pts, way in zip(lines, ways):
        nodes = [graph.key[(round(p[0], 5), round(p[1], 5))] for p in pts]
        for u, v in zip(nodes, nodes[1:]):
            if frozenset((u, v)) in used:
                tags.setdefault(frozenset((u, v)), way)
    return tags


def build_speeds(args, loc, city, edges, corridors):
    """One ODbL table: for each edge inside the nations given, its rail path's speed and power."""
    lines, ways, extracts, covered = [], [], [], set()
    for spec in args.osm:
        nation, date, path = spec.split(",", 2)
        covered |= covered_by(nation, loc)
        extracts.append({"nation": nation, "replication": date, "sha256": sha256(path)})
        for props, geom in net.features(path):
            for pts in net.lines_of(geom):
                if len(pts) > 1:
                    lines.append(pts)
                    ways.append(props)
    mine = [e for e in edges if loc.nation[e[0]] in covered and loc.nation[e[1]] in covered]
    graph, rows = route(loc, city, mine, corridors, lines)
    tags = way_tags(graph, lines, ways, rows)
    out = [{"a": r["a"], "b": r["b"], "km": r["route_km"], **rail_attributes(graph, r["path"], tags)}
           for r in rows if net.routed(r)]
    write(args.out, "rail_speed_osm.json", {**OSM, "nations": sorted(covered), "edges_inside": len(mine)},
          out, {"extracts": extracts}, key="edges")


def final_rows(w):
    """The speed file's rows once the time-routed ones are merged: each edge's row (km at one
    decimal, the shares as measured) sorted by edge, then the express rows, flagged."""
    row = lambda key: {"a": key[0], "b": key[1], "km": round(w.rail_osm[key]["km"], 1),
                       "speed": w.rail_osm[key]["speed"], "electrified": w.rail_osm[key]["electrified"]}
    express = set(w.express)
    return ([row(k) for k in sorted(w.rail_osm) if k not in express] +
            [{**row(k), "express": True} for k in sorted(express)])


def time_route(out_dir, osm_path):
    """V5.4c 1.3: re-route every edge's row by time, add the express rows, write the speed file.
    The rule and the selection are tools/network_time_probe.py's (express_rows, merge_rows): the
    spec's numbers were measured by it, so this writes what it measured."""
    import network_time_probe as probe  # numpy and scipy: only this step needs them
    if not os.path.samefile(out_dir, ROOT / "data" / "network"):
        # World reads the region graph, the registers and the corridor rows from this checkout's data/.
        sys.exit("this step reads %s: --out must be it" % (ROOT / "data" / "network"))
    path = os.path.join(out_dir, "rail_speed_osm.json")
    with open(path, encoding="utf-8") as f:
        head = json.load(f)
    if "express_rows" in head:
        # The runtime prices unknown speed by the nations' profile of the rows read, so a second pass
        # over merged rows would start from a different profile and give other rows.
        sys.exit("%s is already time-routed: this step runs once on the corridor rows `build` writes" % path)
    w = probe.World(ROOT)
    found, express, _ = probe.express_rows(w, Path(osm_path), probe.EXPRESS_HOPS, {})
    w.merge_rows({"one_hop": {"%s-%s" % k: v for k, v in found.items() if v["hops"] == 1}, "express": express})
    del head["edges"]
    covered = set(head["nations"])
    head["changes"] = OSM["changes"]
    head["edges_inside"] = sum(1 for a, b, _, _ in w.edges if {w.region_nation[a], w.region_nation[b]} <= covered)
    head["express_rows"] = len(w.express)
    write(out_dir, "rail_speed_osm.json", {k: v for k, v in head.items() if k != "extracts"}, final_rows(w),
          {"extracts": head["extracts"]}, key="edges")


def selftest():
    # Rounding drops the repeats it creates.
    assert rounded([(1.000001, 2.0), (1.000004, 2.0), (1.5, 2.123449)]) == [[1.0, 2.0], [1.5, 2.1234]]
    # A Y of three arms: only the routed rows' segments are kept, as chains split at the junction.
    graph = net.Graph([[[0.0, 45.0], [0.1, 45.0], [0.2, 45.0]], [[0.1, 45.0], [0.1, 45.1]]], 0.01)
    ids = {tuple(p): n for n, p in enumerate(graph.xy)}
    west, mid, east, north = (ids[p] for p in ((0.0, 45.0), (0.1, 45.0), (0.2, 45.0), (0.1, 45.1)))
    across = {"why": "ok", "detour": 1.0, "corridor": 1.0, "path": [west, mid, east]}
    lost = {"why": "ok", "detour": 9.0, "corridor": 1.0, "path": [mid, north]}
    assert union_lines(graph, [across, lost]) == [[[0.0, 45.0], [0.2, 45.0]]]
    # A ring that would collapse is kept whole, so a lake never disappears.
    tiny = [(0.0, 0.0), (0.001, 0.0), (0.001, 0.001), (0.0, 0.001), (0.0, 0.0)]
    assert len(ring(tiny)) == len(tiny)
    square = [(0, 0), (0.5, 0.0001), (1, 0), (1, 1), (0, 1), (0, 0)]
    assert ring(square) == [[0, 0], [1, 0], [1, 1], [0, 1], [0, 0]]
    # Speed bands and the electrified share are shares of the path's km; a join has no tags.
    tags = {frozenset((west, mid)): {"maxspeed": "300", "electrified": "contact_line"},
            frozenset((mid, east)): {"maxspeed": "100", "electrified": "no"}}
    got = rail_attributes(graph, [west, mid, east], tags)
    assert got["speed"] == {"100-160": 0.5, ">=250": 0.5} and got["electrified"] == 0.5
    got = rail_attributes(graph, [mid, north], tags)
    assert got["speed"] == {"none": 1.0} and got["electrified"] == 0.0
    # NE's roads: only an edge with an end in one of the five, and none that EGM already routes.
    nation = {"a": "ALB", "b": "ITA", "c": "ITA", "d": "FRA"}
    rows = [{"a": a, "b": b, "why": "ok", "detour": 1.0, "corridor": 1.0} for a, b in ("ab", "bc", "ac", "cd")]
    assert [(r["a"], r["b"]) for r in for_five(rows, nation, {("a", "c")})] == [("a", "b")]
    # Only the segments a routed path uses keep their way's tags (Europe has millions of
    # segments), and the first way given to a segment wins.
    lines = [[[0.0, 45.0], [0.1, 45.0], [0.2, 45.0]], [[0.1, 45.0], [0.1, 45.1]], [[0.1, 45.0], [0.0, 45.0]]]
    adrift = {"why": "no_path"}  # most of Europe's unrouted rows: no path key at all
    got = way_tags(graph, lines, [{"w": 1}, {"w": 2}, {"w": 3}], [adrift, across, lost])
    assert got == {frozenset((west, mid)): {"w": 1}, frozenset((mid, east)): {"w": 1}}
    # One extract may cover the roster: ALL is every nation a region belongs to, not a nation id.
    stub = SimpleNamespace(nation={"a": "ALB", "b": "ITA", "c": "ITA"})
    assert covered_by("ALL", stub) == {"ALB", "ITA"} and covered_by("FRA", stub) == {"FRA"}
    # Navigable water: two features that share an end become one line.
    assert water_lines([[[0.0, 45.0], [0.1, 45.0]], [[0.1, 45.0], [0.2, 45.0]]]) == [[[0.0, 45.0], [0.2, 45.0]]]
    # The file is one text for one input: header first, one feature per line, a final newline.
    text = document({"source": "S"}, "features", [{"a": 1}, {"a": 2}])
    assert text == '{"source":"S",\n"features":[\n{"a":1},\n{"a":2}\n]}\n'
    # The speed file: edges first, sorted, then the flagged express rows; km at one decimal.
    stub = SimpleNamespace(rail_osm={("B", "C"): {"km": 5.04, "speed": {"0-100": 1.0}, "electrified": 0.0},
                                      ("A", "C"): {"km": 9.0, "speed": {">=250": 1.0}, "electrified": 1.0},
                                      ("A", "B"): {"km": 1.25, "speed": {"0-100": 1.0}, "electrified": 0.5}},
                           express=[("A", "C")])
    got = final_rows(stub)
    assert [(r["a"], r["b"], "express" in r) for r in got] == [("A", "B", False), ("B", "C", False), ("A", "C", True)]
    assert got[1]["km"] == 5.0 and list(got[2]) == ["a", "b", "km", "speed", "electrified", "express"]
    # Km by region: a segment is the region its midpoint is in, and a region with none is absent.
    where = SimpleNamespace(find=lambda x, y: "W" if x < 1.0 else None)
    lines = [feature("MultiLineString", [[[0.0, 45.0], [0.2, 45.0]], [[0.6, 45.0], [1.4, 45.0]]])]
    got = km_by_region(where, lines)
    assert got == {"W": round(net.km([0.0, 45.0], [0.2, 45.0]), 1)}
    # The Rhone's override rides the navigable filter, in SQL that names the feature, not a region.
    assert "NVS=3 OR (ICC = 'FR' AND NAMN1 IN ('Le Rh\u00f4ne'))" == NAVIGABLE
    # The licence's long statement ends by pointing at the per-agency credits.
    assert EGM["attribution"].endswith("All attribution statements can be found at " + EGM_STATEMENTS)
    print("selftest ok")


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("selftest")
    b = sub.add_parser("build")
    b.add_argument("--egm", required=True)
    b.add_argument("--ne", required=True)
    b.add_argument("--ne-roads", required=True)
    b.add_argument("--osm", action="append", default=[], metavar="NATION,DATE,PATH")
    b.add_argument("--out", default="data/network")
    x = sub.add_parser("express")
    x.add_argument("--osm", required=True)
    x.add_argument("--out", default="data/network")
    args = ap.parse_args()
    if args.cmd == "selftest":
        selftest()
    elif args.cmd == "express":
        time_route(args.out, args.osm)
    else:
        build(args)


if __name__ == "__main__":
    sys.exit(main())
