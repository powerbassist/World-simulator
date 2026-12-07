"""V5.4b rivers to scale: the river polygons of docs/design/v5.4b-legend-c.md 5, into data/network/.

Dev only, never shipped, stdlib only. Two sources, two files (licence rule L2): EuroGlobalMap's
WatrcrsA, and OpenStreetMap's river surfaces (tools/osm_river_extract.py) where EGM has none.

    python tools/river_polygons.py selftest
    python tools/river_polygons.py build --egm EuroGlobalMap_2026.gpkg --osm rivers_osm_raw.geojson \\
        --osm-sha256 HEX_OF_THE_PBF --ne-rivers ne_10m_rivers_lake_centerlines.geojson [--report REPORT.txt]

One feature per polygon and level of detail: `reach` (the source polygon), `lod` (1..3) and
`w_p10_m`, the width a tenth of the polygon's water is narrower than, which is what the draw's
hand-over zoom reads. A level holds only the polygons wide enough to be filled inside its zoom range, simplified
to half a pixel at the level's top zoom. The same inputs give the same bytes.

It also rewrites rivers_ne.geojson, the lines the map draws: network_import.py's lines, split
where EGM's width (WatrcrsL WD7/WD8, the class's midpoint) changes and where an EGM polygon
takes the line over, each piece with `width_m` and `reach` where it has them; inside a polygon
`width_m` is the wider of the line's and the polygon's. An OSM polygon
never splits a line: that file stays Natural Earth and EGM. Run it after network_import.py
build, which writes the lines bare.
"""
import argparse
import json
import math
import os
import re
import unicodedata
from collections import defaultdict

import network_gate_probe as net
import osm_river_extract as extract
import network_import as imp

M_PER_DEG = 111195.0
FLOOR_PX = 0.75  # the minimum drawn width the author picked (B): a fill starts where it covers the line
PX_M_AT_Z1 = 9266.25  # metres per pixel at zoom 1: 111195 m a degree, 12 px a degree
# (lod, the level's top zoom). A polygon is in a level if it reaches the floor by that zoom.
RIVER_LODS = ((1, 4.0), (2, 12.0), (3, 32.0))
MIN_WIDTH_M = FLOOR_PX * PX_M_AT_Z1 / RIVER_LODS[-1][1]  # 217 m: narrower is never filled
MEASURE_TOL_M = 30.0  # the rings are thinned this much before the width is read
SAMPLES = 240  # width samples a polygon, spread by bank length
SAMPLE_MIN_M = 100.0
# An OSM polygon with more than this share of its middle inside EGM water is EGM's river again.
SLIVER = 0.10
ROSTER_PROBES = 24  # bank points asked whether the polygon touches a region
NE_JOIN_KM = 1.5  # how far an EGM line may lie from the Natural Earth line it gives a width
NE_ALIGN = 0.7  # cosine of the angle allowed between the two: a tributary's mouth is not the river
PIECE_KM = 1.0  # the lines are read in pieces this long
LEAK_M = (20.0, 100.0)  # a width under the first meeting one over the second is some other water
RUN_KM = 10.0  # a width held for less than this is noise at 1:10m and takes its neighbour's
GAP_KM = 3.0  # a polygon left or touched for less than this is the weave of two scales
REACH_KM = 0.5  # a line this close to a polygon's water is that polygon's river
WIDTH_CELL = 0.05
RIVERS_EGM_NE = {"source": "Natural Earth v5.1.2, 1:10m (lines); EuroGlobalMap 2026, (c) EuroGeographics (widths)",
                 "licence": imp.EGM["licence"], "attribution": imp.EGM["attribution"],
                 "changes": "simplified for the game, widths joined by tools/river_polygons.py; not an "
                            "official product of EuroGeographics or the national mapping agencies"}
OSM_WATER = {**imp.OSM, "source": "OpenStreetMap river surfaces via the Geofabrik Europe extract",
             "changes": "filtered by width and simplified per level of detail, made by "
                        "tools/osm_river_extract.py and tools/river_polygons.py"}


def tol_m(top_zoom):
    return PX_M_AT_Z1 / 2 / top_zoom  # half a pixel: 1158, 386, 145 m


def min_width_m(top_zoom):
    return FLOOR_PX * PX_M_AT_Z1 / top_zoom  # 1737, 579, 217 m


def thin(rings, metres):
    """The polygon with each ring simplified. A shell that would collapse is kept whole; a hole
    that would is an island below the tolerance and goes."""
    out = []
    for i, ring in enumerate(rings):
        pts = net.simplify(ring, metres / M_PER_DEG)
        if len(pts) >= 4:
            out.append(pts)
        elif i == 0:
            out.append(ring)
    return out


def edges_m(rings):
    """Every ring edge in metres on a plane local to the polygon."""
    k = math.cos(math.radians(rings[0][0][1])) * M_PER_DEG
    out = []
    for ring in rings:
        for a, b in zip(ring, ring[1:]):
            e = (a[0] * k, a[1] * M_PER_DEG, b[0] * k, b[1] * M_PER_DEG)
            if e[0] != e[2] or e[1] != e[3]:
                out.append(e)
    return out, k


def inside_m(edges, x, y):
    hit = False
    for x1, y1, x2, y2 in edges:
        if (y1 > y) != (y2 > y) and x < x1 + (y - y1) / (y2 - y1) * (x2 - x1):
            hit = not hit
    return hit


def mean_width_m(rings):
    """2 x water area / bank length: cheap, and never far under the 10th percentile."""
    edges, _ = edges_m(rings)
    if not edges:
        return 0.0
    length = sum(math.hypot(x2 - x1, y2 - y1) for x1, y1, x2, y2 in edges)
    x0, y0 = edges[0][0], edges[0][1]
    area = 0.0
    start = 0
    for i, ring in enumerate(rings):
        count = sum(1 for a, b in zip(ring, ring[1:]) if a != b)
        part = abs(sum((x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0) for x1, y1, x2, y2 in edges[start:start + count])) / 2
        area += part if i == 0 else -part
        start += count
    return 2 * area / length if length else 0.0


def chords(rings):
    """Widths across the water: from points along the banks, straight in to the other bank.
    Returns (width_m, the chord's middle as (lon, lat)) a sample."""
    edges, k = edges_m(rings)
    lengths = [math.hypot(x2 - x1, y2 - y1) for x1, y1, x2, y2 in edges]
    step = max(SAMPLE_MIN_M, sum(lengths) / SAMPLES)
    out = []
    walked, mark = 0.0, step / 2
    for i, (x1, y1, x2, y2) in enumerate(edges):
        while mark <= walked + lengths[i]:
            t = (mark - walked) / lengths[i]
            mark += step
            px, py = x1 + (x2 - x1) * t, y1 + (y2 - y1) * t
            nx, ny = -(y2 - y1) / lengths[i], (x2 - x1) / lengths[i]
            if not inside_m(edges, px + nx, py + ny):  # one metre in from the bank
                nx, ny = -nx, -ny
            best = None
            for j, (ax, ay, bx, by) in enumerate(edges):
                if j == i:
                    continue
                dx, dy = bx - ax, by - ay
                den = nx * dy - ny * dx
                if den == 0.0:
                    continue
                d = ((ax - px) * dy - (ay - py) * dx) / den
                s = ((ax - px) * ny - (ay - py) * nx) / den
                if d > 0.5 and 0.0 <= s <= 1.0 and (best is None or d < best):
                    best = d
            if best is not None:
                out.append((best, ((px + nx * best / 2) / k, (py + ny * best / 2) / M_PER_DEG)))
        walked += lengths[i]
    return out


def p10(widths):
    """The width a tenth of the polygon's WATER is narrower than. Each sample counts by its own
    width, since the water along a metre of bank is as deep as the river is wide there: counted
    by bank, the side creeks and the pointed ends of a long polygon put the lower Danube under
    50 m."""
    ordered = sorted(widths)
    total, run = sum(ordered), 0.0
    for width in ordered:
        run += width
        if run >= 0.1 * total:
            return width
    return 0.0


class Water:
    """A set of polygons asked whether a point is in any of them."""

    def __init__(self):
        self.grid = defaultdict(list)

    def add(self, rings, name=True):
        xs, ys = [p[0] for p in rings[0]], [p[1] for p in rings[0]]
        item = (min(xs), min(ys), max(xs), max(ys), rings, name)
        for cx in range(math.floor(item[0] / net.CELL), math.floor(item[2] / net.CELL) + 1):
            for cy in range(math.floor(item[1] / net.CELL), math.floor(item[3] / net.CELL) + 1):
                self.grid[(cx, cy)].append(item)

    def which(self, x, y):
        """The name of the first polygon holding the point, or None."""
        for x0, y0, x1, y1, rings, name in self.grid.get((math.floor(x / net.CELL), math.floor(y / net.CELL)), ()):
            if x0 <= x <= x1 and y0 <= y <= y1 and sum(net.in_ring(x, y, r) for r in rings) % 2:
                return name
        return None

    def holds(self, x, y):
        return self.which(x, y) is not None

    def share(self, points):
        return sum(self.holds(x, y) for x, y in points) / len(points) if points else 0.0


def polygons_of(geometry):
    return [geometry["coordinates"]] if geometry["type"] == "Polygon" else geometry["coordinates"]


def closed(rings):
    return [r if r[0] == r[-1] else r + [r[0]] for r in rings if len(r) >= 3]


def measure(loc, rings):
    """(w_p10_m, chord middles) of a polygon on the roster wide enough to be filled, else None."""
    if loc is not None:
        shell = rings[0]
        probes = shell[::max(1, len(shell) // ROSTER_PROBES)]
        if not any(loc.find(x, y) or loc.nearest(x, y, net.COAST_KM) for x, y in probes):
            return None
    fine = thin(rings, MEASURE_TOL_M)
    if mean_width_m(fine) < MIN_WIDTH_M * 0.7:
        return None
    samples = chords(fine)
    width = p10([w for w, _ in samples])
    return (width, [m for _, m in samples]) if width >= MIN_WIDTH_M else None


def rows_of(reach, name, width, rings):
    out = []
    for lod, top in RIVER_LODS:
        if width >= min_width_m(top):
            shape = [imp.rounded(r) for r in thin(rings, tol_m(top))]
            out.append(imp.feature("Polygon", shape, reach=reach, lod=lod, w_p10_m=int(round(width))))
    return out


def select_egm(loc, items):
    """items: (reach, name, rings). Returns the kept polygons and all of EGM's water."""
    water, kept = Water(), []
    for reach, name, rings in items:
        water.add(rings)  # EGM holds this water even where it is too narrow to fill
        got = measure(loc, rings)
        if got:
            kept.append((reach, name, got[0], rings))
    return kept, water


def select_osm(loc, items, egm_water):
    """OSM only where EGM has no water, and each stretch once (a relation and its tagged outer
    way are the same river): largest shell first, then the one with its islands; one lying on a
    kept one drops."""
    found = []
    for reach, name, rings in items:
        got = measure(loc, rings)
        if got and egm_water.share(got[1]) <= SLIVER:
            found.append((reach, name, got[0], rings, got[1]))
    found.sort(key=lambda f: (-round(extract.area_m2(f[3][0])), -len(f[3]), f[0]))
    mine, kept = Water(), []
    for reach, name, width, rings, middles in found:
        if mine.share(middles) <= 0.5:
            mine.add(rings)
            kept.append((reach, name, width, rings))
    return kept


def source_egm(path):
    for props, geom in net.features(path, "WatrcrsA"):
        for n, poly in enumerate(polygons_of(geom)):
            rings = closed(poly)
            if rings:
                name = props.get("NAMN1") or ""
                yield "egm-%d-%d" % (props["OBJECTID"], n), "" if name in ("UNK", "N_A") else name, rings


def raw_features(path):
    """osm_river_extract.py's output read a line at a time (it is hundreds of MB): one feature a line."""
    with open(path, encoding="utf-8") as f:
        next(f)
        for text in f:
            text = text.strip().rstrip(",")
            if text.startswith("{"):
                yield json.loads(text)


def replication_of(path):
    with open(path, encoding="utf-8") as f:
        return json.loads(f.readline().strip() + "]}").get("replication") or ""


def source_osm(path):
    seen = defaultdict(int)
    for feature in raw_features(path):
        props, rings = feature["properties"], closed(feature["geometry"]["coordinates"])
        if rings:
            n = seen[props["id"]]
            seen[props["id"]] += 1
            yield "osm-%s-%d" % (props["id"], n), props.get("name") or "", rings


def build(args):
    loc = net.Locator()
    egm, egm_water = select_egm(loc, source_egm(args.egm))
    osm = select_osm(loc, source_osm(args.osm), egm_water)
    replication = replication_of(args.osm)
    report = []
    for name, head, kept in (
            ("rivers_egm_poly.geojson", {**imp.EGM, "sha256": imp.sha256(args.egm)}, egm),
            ("rivers_osm_poly.geojson", {**OSM_WATER, "replication": replication, "sha256": args.osm_sha256}, osm)):
        kept.sort(key=lambda k: k[0])
        rows = [row for reach, river, width, rings in kept for row in rows_of(reach, river, width, rings)]
        imp.write(args.out, name, head, rows)
        for lod, _ in RIVER_LODS:
            at = [r for r in rows if r["properties"]["lod"] == lod]
            report.append("%s lod %d: %d polygons, %d vertices" % (
                name, lod, len(at), sum(len(x) for r in at for x in r["geometry"]["coordinates"])))
        widest = defaultdict(float)
        for _, river, width, _ in kept:
            widest[river or "(unnamed)"] = max(widest[river or "(unnamed)"], width)
        report.append("%s rivers: %s" % (name, ", ".join(
            "%s %d" % (river, widest[river]) for river in sorted(widest, key=lambda r: (-widest[r], r)))))
    # EGM water only: an OSM reach on a line would put ODbL data in a Natural Earth + EGM file.
    water = Water()
    for reach, _, _, rings in egm:
        water.add(rings, reach)
    river_report = build_rivers(args, loc, [water], {reach: int(round(width)) for reach, _, width, _ in egm})
    report += river_report
    print("\n".join([line for line in report if " lod " in line] + river_report[:1]))
    if args.report:
        with open(args.report, "w", encoding="utf-8") as f:
            f.write("\n".join(report) + "\n")


def egm_width(props):
    """The midpoint of EGM's width class, or its one bound; negative codes are "no value"."""
    bounds = [v for v in (props.get("WD7"), props.get("WD8")) if v is not None and v > 0]
    return sum(bounds) / len(bounds) if bounds else None


def cell(x, y):
    return (math.floor(x / WIDTH_CELL), math.floor(y / WIDTH_CELL))


def words(name):
    """A name's words, plain and lower case: "Río Ebro" holds "ebro"."""
    plain = "".join(c for c in unicodedata.normalize("NFKD", name or "") if not unicodedata.combining(c))
    return frozenset(re.findall(r"\w+", plain.lower()))


def names_of(*names):
    """The words an EGM line is known by; none for a canal, which borrows its river's name."""
    found = frozenset().union(*(words(n) for n in names))
    return frozenset() if any(c in w for w in found for c in ("canal", "kanal", "csatorna")) else found


class Widths:
    """EGM's lines, with their width or None, kept only near the cells that will be asked."""

    def __init__(self, wanted=None):
        self.grid, self.wanted = defaultdict(list), wanted

    def add(self, points, width, *names):
        known = names_of(*names)
        # In short pieces: a segment is filed by its middle, so a long one would be missed.
        for a, b, _, _ in densify(points):
            at = cell((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
            if self.wanted is None or at in self.wanted:
                self.grid[at].append((a, b, width, known))

    def at(self, a, b, names=()):
        """The width of the EGM line running along the piece a-b: one bearing the river's name,
        else the nearest. None where that line has no width, whatever its neighbours hold."""
        mine = [w for w in map(words, names) if w]
        x, y = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
        k = math.cos(math.radians(y))
        ux, uy = (b[0] - a[0]) * k, b[1] - a[1]
        length = math.hypot(ux, uy) or 1.0
        cx, cy = cell(x, y)
        reach = int(NE_JOIN_KM / (111.32 * k * WIDTH_CELL)) + 1
        best, near = None, (True, NE_JOIN_KM)
        for i in range(cx - reach, cx + reach + 1):
            for j in range(cy - 1, cy + 2):
                for p, q, width, known in self.grid.get((i, j), ()):
                    vx, vy = (q[0] - p[0]) * k, q[1] - p[1]
                    other = math.hypot(vx, vy)
                    if other and abs(ux * vx + uy * vy) / length / other >= NE_ALIGN:
                        # (another name, distance): smaller wins.
                        off = (not any(w <= known for w in mine), net.seg_km((x, y), p, q))
                        if off[1] <= NE_JOIN_KM and (off < near or off == near and (width or 0) > (best or 0)):
                            best, near = width, off
        return best


def reach_at(waters, a, b):
    """The polygon the piece a-b lies in or beside, or None."""
    x, y = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
    dy = REACH_KM / 111.32
    dx = dy / math.cos(math.radians(y))
    for px, py in ((x, y), (x - dx, y), (x + dx, y), (x, y - dy), (x, y + dy)):
        for water in waters:
            found = water.which(px, py)
            if found:
                return found
    return None


def densify(points):
    """(a, b, km, is the end of a source segment) in pieces no longer than PIECE_KM."""
    for a, b in zip(points, points[1:]):
        length = net.km(a, b)
        n = max(1, math.ceil(length / PIECE_KM))
        prev = a
        for i in range(1, n + 1):
            q = b if i == n else [a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n]
            yield prev, q, length / n, i == n
            prev = q


def runs_of(values, km):
    """[value, first piece, past the last, km] for each stretch of equal values."""
    out = []
    for i, value in enumerate(values):
        if out and out[-1][0] == value:
            out[-1][2] = i + 1
            out[-1][3] += km[i]
        else:
            out.append([value, i, i + 1, km[i]])
    return out


def smooth_widths(widths, km):
    """A stretch under RUN_KM beside a known width takes the longer such neighbour's, the
    shortest first, until none is left. What is then still short, between stretches with no
    width, is a stub lent by some other water and goes; a whole line part keeps what it has."""
    widths = list(widths)
    while True:
        runs = runs_of(widths, km)
        short = []
        for n, run in enumerate(runs):
            known = [r for r in runs[max(0, n - 1):n] + runs[n + 1:n + 2] if r[0] is not None]
            if run[3] < RUN_KM and known:
                short.append((run[3], n, max(known, key=lambda r: r[3])))
        if not short:
            for value, first, last, length in runs:
                if value is not None and length < RUN_KM and len(runs) > 1:
                    widths[first:last] = [None] * (last - first)
            return widths
        _, n, near = min(short)
        if runs[n][0] is not None and near[3] < runs[n][3]:
            n, near = runs.index(near), runs[n]
        widths[runs[n][1]:runs[n][2]] = [near[0]] * (runs[n][2] - runs[n][1])


def smooth_reaches(reaches, km):
    """A line weaving in and out beside its polygon is one stretch of it: gaps under GAP_KM
    between the same polygon close, then touches under GAP_KM are dropped, unless they reach the
    part's end: a short part inside a polygon is that polygon's river."""
    reaches = list(reaches)
    runs = runs_of(reaches, km)
    for n in range(1, len(runs) - 1):
        if runs[n][0] is None and runs[n][3] < GAP_KM and runs[n - 1][0] == runs[n + 1][0]:
            reaches[runs[n][1]:runs[n][2]] = [runs[n - 1][0]] * (runs[n][2] - runs[n][1])
    for value, first, last, length in runs_of(reaches, km):
        if value is not None and length < GAP_KM and first > 0 and last < len(reaches):
            reaches[first:last] = [None] * (last - first)
    return reaches


def split_line(points, widths, waters, names=(), filled={}):
    """A line as [(width, reach, points, km)], its own vertices plus one where either changes."""
    pieces = list(densify(points))
    km = [p[2] for p in pieces]
    wide = smooth_widths([widths.at(a, b, names) for a, b, _, _ in pieces], km)
    water = smooth_reaches([reach_at(waters, a, b) for a, b, _, _ in pieces], km)
    # The wider of the two inside a polygon: EGM's top line class is open ("125 m and more"). Not
    # for a short touch, or every tributary's mouth would take the main river's width.
    for reach, first, last, length in runs_of(water, km):
        if reach in filled and (length >= GAP_KM or last - first == len(pieces)):
            wide[first:last] = [max(w or 0, filled[reach]) for w in wide[first:last]]
    out = []
    for (width, reach), first, last, length in runs_of(list(zip(wide, water)), km):
        stretch = pieces[first:last]
        kept = [stretch[0][0]] + [b for i, (_, b, _, source_end) in enumerate(stretch) if source_end or i == len(stretch) - 1]
        out.append((width, reach, imp.rounded(kept), length))
    return [o for o in out if len(o[2]) > 1]


def river_rows(rivers, widths, waters, filled={}):
    """rivers: (name, [lines], its other names). One feature per river, width and polygon, and the km without a
    width by river name."""
    rows, km, bare = [], defaultdict(float), defaultdict(float)
    split = [(name, [part for points in lines for part in split_line(points, widths, waters, (name,) + aliases, filled)])
             for name, lines, aliases in rivers]
    wide = {(name, tuple(end)) for name, pieces in split if name
            for width, _, kept, _ in pieces if width and width > LEAK_M[1] for end in (kept[0], kept[-1])}
    for name, pieces in split:
        parts = defaultdict(list)
        for width, reach, kept, length in pieces:
            if width and width < LEAK_M[0] and any((name, tuple(end)) in wide for end in (kept[0], kept[-1])):
                width = None
            parts[(None if width is None else int(round(width)), reach)].append(kept)
            km[name or "(unnamed)"] += length
            if width is None:
                bare[name or "(unnamed)"] += length
        for (width, reach), coords in sorted(parts.items(), key=lambda p: (p[0][0] or 0, p[0][1] or "")):
            extra = {k: v for k, v in (("width_m", width), ("reach", reach)) if v is not None}
            rows.append(imp.feature("MultiLineString", coords, name=name, **extra))
    return rows, km, bare


def build_rivers(args, loc, waters, filled):
    rivers = [(p.get("name") or "", [imp.line(x) for x in net.lines_of(g)],
               (p.get("name_alt") or "", p.get("name_en") or ""))
              for p, g, _ in imp.in_roster(loc, args.ne_rivers)]
    wanted = {(i + di, j + dj) for _, lines, _ in rivers for pts in lines for a, b, _, _ in densify(pts)
              for i, j in [cell((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)] for di in (-1, 0, 1) for dj in (-1, 0, 1)}
    widths = Widths(wanted)
    for props, geom in net.features(args.egm, "WatrcrsL"):
        for points in net.lines_of(geom):
            widths.add(points, egm_width(props), props.get("NAMN1"), props.get("NAMA1"))
    rows, km, bare = river_rows(rivers, widths, waters, filled)
    # The sim reads this table: taken from the lines as imported, so a split cannot move a km.
    table = imp.km_by_region(loc, [imp.feature("MultiLineString", lines) for _, lines, _ in rivers])
    imp.write(args.out, "rivers_ne.geojson", {**RIVERS_EGM_NE, "sha256": imp.sha256(args.ne_rivers),
                                              "egm_sha256": imp.sha256(args.egm)}, rows, {"km_by_region": table})
    total, without = sum(km.values()), sum(bare.values())
    head = "river lines: %.0f km, %.0f km (%.0f%%) without a width, %d of %d named rivers wholly without" % (
        total, without, 100 * without / total, sum(1 for n in km if bare[n] >= km[n] * 0.999), len(km))
    return [head, "mostly without a width (name km-without/km): " + ", ".join(
        "%s %.0f/%.0f" % (n, bare[n], km[n]) for n in sorted(km, key=lambda n: (-bare[n], n)) if bare[n] > km[n] / 2)]


def strip(x0, y0, length_deg, width_m):
    """A straight east-west river of one width, as a closed ring."""
    h = width_m / M_PER_DEG
    return [[x0, y0], [x0 + length_deg, y0], [x0 + length_deg, y0 + h], [x0, y0 + h], [x0, y0]]


def selftest():
    wide = [strip(10.0, 50.0, 0.2, 400.0)]
    width, middles = measure(None, wide)
    assert 399 < width < 401, width
    # The two end banks' chords run along the river; every other middle is on the centreline.
    on_axis = sum(abs(y - (50.0 + 200.0 / M_PER_DEG)) < 1e-4 for _, y in middles)
    assert on_axis > 0.9 * len(middles), "middles"
    assert measure(None, [strip(10.0, 50.0, 0.2, 150.0)]) is None, "a narrow river is never filled"
    # A long thin creek off a wide river is long bank and little water: the river keeps its width.
    top, creek = 50.0 + 400.0 / M_PER_DEG, 40.0 / (M_PER_DEG * math.cos(math.radians(50.0)))
    comb = [[10.0, 50.0], [10.2, 50.0], [10.2, top], [10.1 + creek, top], [10.1 + creek, 50.1], [10.1, 50.1], [10.1, top],
            [10.0, top], [10.0, 50.0]]
    width, _ = measure(None, [comb])
    assert 380 < width < 420, width
    # 400 m reaches the floor by zoom 32 (217 m) and not by zoom 12 (579 m): one level.
    assert [r["properties"]["lod"] for r in rows_of("a", "", width, wide)] == [3]
    assert [r["properties"]["lod"] for r in rows_of("a", "", 2000.0, wide)] == [1, 2, 3]
    # OSM where EGM has water is dropped, OSM elsewhere is kept, and a river drawn twice is once.
    _, egm = select_egm(None, [("e", "", wide)])
    same, other = [strip(10.0, 50.0, 0.2, 400.0)], [strip(12.0, 50.0, 0.2, 400.0)]
    kept = select_osm(None, [("same", "", same), ("other", "", other), ("twice", "", other)], egm)
    assert [k[0] for k in kept] == ["other"], kept
    # EGM water too narrow to fill still keeps OSM off it.
    _, narrow = select_egm(None, [("n", "", [strip(14.0, 50.0 + 0.001, 0.2, 100.0)])])
    over = [strip(14.0, 50.0 - 0.0005, 0.2, 400.0)]
    assert not select_osm(None, [("over", "", over)], narrow)
    # A width is taken from the EGM line running along, not from one crossing; both bounds' midpoint.
    assert egm_width({"WD7": 20, "WD8": 50}) == 35 and egm_width({"WD7": 125, "WD8": -29999}) == 125
    assert egm_width({"WD7": -32768, "WD8": -32768}) is None
    widths = Widths()
    widths.add([[10.0, 50.005], [10.5, 50.005]], 35)
    widths.add([[10.25, 49.9], [10.25, 50.1]], 125)
    got = split_line([[10.0, 50.0], [10.5, 50.0]], widths, [])
    assert [(w, r) for w, r, _, _ in got] == [(35, None)], got
    # Past the EGM line the river has no width, and a polygon over part of it splits it.
    water = Water()
    water.add([strip(10.2, 50.0 - 0.001, 0.1, 300.0)], "p")
    got = split_line([[10.0, 50.0], [11.0, 50.0]], widths, [water])
    assert [(w, r) for w, r, _, _ in got] == [(35, None), (35, "p"), (35, None), (None, None)], got
    assert got[0][2][0] == [10.0, 50.0] and got[-1][2][-1] == [11.0, 50.0] and got[0][2][-1] == got[1][2][0]
    assert smooth_widths([5, 5, 9, 5, 5], [8, 8, 1, 8, 8]) == [5] * 5
    assert smooth_widths([None, 9, None, 5], [40, 1, 4, 8]) == [None, 5, 5, 5]
    assert smooth_widths([None, 9, None], [40, 1, 40]) == [None] * 3, "a stub in a river with no width goes"
    assert smooth_widths([None, 9, None], [40, 12, 40]) == [None, 9, None] and smooth_widths([9], [1]) == [9]
    assert smooth_reaches(["p", None, "p", None, "q", None], [5, 1, 5, 9, 1, 9]) == ["p", "p", "p", None, None, None]
    assert smooth_reaches(["p", None, "q"], [9, 9, 1]) == ["p", None, "q"], "a part that ends in its polygon keeps it"
    # A tributary joining a main river that has no width lends it none: the river's own line is nearer.
    widths = Widths()
    widths.add([[10.0, 50.001], [10.5, 50.001]], None)
    widths.add([[10.1, 50.012], [10.35, 50.002]], 15)
    got = split_line([[10.0, 50.0], [10.5, 50.0]], widths, [])
    assert [w for w, _, _, _ in got] == [None], got
    # Nearer water loses to the line that bears the river's name (a canal along the Ebro).
    widths = Widths()
    widths.add([[10.0, 50.001], [10.5, 50.001]], 12, "Canal Imperial del Ebro")
    widths.add([[10.0, 50.008], [10.5, 50.008]], 125, "Río Ebro")
    for name, want in (("Ebro", 125), ("", 12)):  # no name, the nearest
        got = split_line([[10.0, 50.0], [10.5, 50.0]], widths, [], (name,))
        assert [w for w, _, _, _ in got] == [want], (name, got)
    # A ditch's width where a river of its name is wide is the line gone astray: no width, in
    # one part or across two of the same name.
    widths = Widths()
    widths.add([[10.0, 50.0], [10.5, 50.0]], 125)
    widths.add([[10.5, 50.0], [11.0, 50.0]], 12)
    for rivers in ([("Mur", [[[10.0, 50.0], [10.5, 50.0], [11.0, 50.0]]], ())],
                   [("Mur", [[[10.0, 50.0], [10.5, 50.0]]], ()), ("Mur", [[[10.5, 50.0], [11.0, 50.0]]], ())]):
        rows, _, _ = river_rows(rivers, widths, [])
        assert sorted(r["properties"].get("width_m", 0) for r in rows) == [0, 125], rows
    # In a polygon the line carries the wider of its own width and the polygon's, with or without
    # one of its own; a mouth that only touches the water keeps its own.
    water = Water()
    water.add([strip(10.2, 50.0 - 0.001, 0.1, 300.0)], "p")
    for own, want in ((35, 300), (None, 300), (400, 400)):
        widths = Widths()
        widths.add([[10.0, 50.0], [10.5, 50.0]], own)
        got = split_line([[10.0, 50.0], [10.5, 50.0]], widths, [water], (), {"p": 300})
        assert [w for w, r, _, _ in got if r == "p"] == [want], (own, got)
        assert {w for w, r, _, _ in got if r is None} == {own}, (own, got)
    got = split_line([[10.0, 50.0], [10.21, 50.0]], Widths(), [water], (), {"p": 300})
    assert [(w, r) for w, r, _, _ in got] == [(None, None), (None, "p")], got
    got = split_line([[10.24, 50.0], [10.25, 50.0]], Widths(), [water], (), {"p": 300})
    assert [(w, r) for w, r, _, _ in got] == [(300, "p")], got
    # A ring with no length has no width, and a river drawn as a way and as a relation keeps the islands.
    assert mean_width_m([[[1.0, 1.0]] * 4]) == 0.0
    shell, island = strip(16.0, 50.0, 0.2, 1000.0), strip(16.09, 50.0 + 450.0 / M_PER_DEG, 0.02, 100.0)
    kept = select_osm(None, [("way", "", [shell]), ("rel", "", [shell, island])], Water())
    assert [k[0] for k in kept] == ["rel"], kept
    # The extract drops by area what could never reach the narrowest width filled here.
    assert int(math.sqrt(extract.MIN_AREA_M2)) == int(MIN_WIDTH_M)
    print("river_polygons selftest: ok")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("selftest")
    b = sub.add_parser("build")
    b.add_argument("--egm", required=True)
    b.add_argument("--osm", required=True)
    b.add_argument("--osm-sha256", required=True)
    b.add_argument("--ne-rivers", required=True)
    b.add_argument("--out", default=os.path.join(str(imp.ROOT), "data", "network"))
    b.add_argument("--report")
    args = ap.parse_args()
    selftest() if args.cmd == "selftest" else build(args)


if __name__ == "__main__":
    main()
