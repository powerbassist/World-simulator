"""Shared geometry for the importers: dissolve, simplify, the EuroGlobalMap reader.

Dev only, never shipped, stdlib only. tools/import_data.py reads the region geometry through
it, and tools/coast_generate.py will read the same arcs.

  python tools/geo_shapes.py --selftest

Polygons are GeoJSON coordinate lists: a polygon is [outer ring, hole rings...], a ring is a
closed list of [lon, lat].
"""
import math
import sqlite3
import struct
import sys
from collections import Counter, defaultdict

KEY_DECIMALS = 6  # a vertex is "the same vertex" at 6 decimals, about 0.1 m


def signed_area(ring):
    return sum(ring[i][0] * ring[i + 1][1] - ring[i + 1][0] * ring[i][1]
               for i in range(len(ring) - 1)) / 2.0


def point_in_ring(lon, lat, ring):
    inside = False
    n = len(ring)
    j = n - 1
    for i in range(n):
        xi, yi = ring[i][0], ring[i][1]
        xj, yj = ring[j][0], ring[j][1]
        if (yi > lat) != (yj > lat) and lon < (xj - xi) * (lat - yi) / (yj - yi) + xi:
            inside = not inside
        j = i
    return inside


def dissolve(polygons):
    """The union of polygons that share their boundary vertices exactly, as a
    MultiPolygon coordinate list -- by edge cancellation: an edge two polygons
    share is interior and appears twice, the boundary appears once, and the
    once-edges chain back into rings. No geometry library: tools/ has none, and
    Natural Earth's admin-1 layer and EuroGlobalMap's NUTS3 layer are topologically
    clean, which is the only property this needs (checked by the caller: one outer
    ring per landmass)."""
    edges = Counter()
    for polygon in polygons:
        for ring in polygon:
            pts = [(round(x, KEY_DECIMALS), round(y, KEY_DECIMALS)) for x, y in ring]
            for a, b in zip(pts, pts[1:]):
                if a != b:
                    edges[(a, b) if a < b else (b, a)] += 1
    boundary = [e for e, n in edges.items() if n == 1]
    adjacency = defaultdict(list)
    for a, b in boundary:
        adjacency[a].append(b)
        adjacency[b].append(a)
    used, rings = set(), []
    for a, b in boundary:
        if (a, b) in used:
            continue
        used.add((a, b))
        ring, cur = [a, b], b
        while cur != a:
            nxt = None
            for n in adjacency[cur]:
                e = (cur, n) if cur < n else (n, cur)
                if e not in used:
                    used.add(e)
                    nxt = n
                    break
            if nxt is None:
                break
            ring.append(nxt)
            cur = nxt
        # A chain that does not close is a topology gap (a sliver, a rounding
        # mismatch): silently dropping it would delete territory or open a
        # phantom hole, so it stops the import instead.
        if ring[-1] != a or len(ring) < 4:
            sys.exit("dissolve: an open boundary chain of %d points from %s" % (len(ring), a))
        rings.append([list(p) for p in ring])
    rings.sort(key=lambda r: -abs(signed_area(r)))
    out = []
    for ring in rings:
        host = next((poly for poly in out if point_in_ring(ring[0][0], ring[0][1], poly[0])), None)
        if host is None:
            out.append([ring])
        else:
            host.append(ring)
    return out


def _farthest(points, lo, hi):
    """(distance, index) of the point between lo and hi (exclusive) farthest from the chord."""
    (x1, y1), (x2, y2) = points[lo][:2], points[hi][:2]
    dx, dy = x2 - x1, y2 - y1
    norm = (dx * dx + dy * dy) ** 0.5
    best, index = 0.0, lo
    for i in range(lo + 1, hi):
        px, py = points[i][:2]
        if norm == 0.0:
            dist = ((px - x1) ** 2 + (py - y1) ** 2) ** 0.5
        else:
            dist = abs(dy * px - dx * py + x2 * y1 - y2 * x1) / norm
        if dist > best:
            best, index = dist, i
    return best, index


def _dp_indices(points, tolerance):
    """Douglas-Peucker on an open polyline, iterative: a 1:1M coastline ring runs to tens
    of thousands of vertices and would overflow Python's recursion limit. The kept indices."""
    n = len(points)
    keep = {0, n - 1}
    stack = [(0, n - 1)]
    while stack:
        lo, hi = stack.pop()
        best, index = _farthest(points, lo, hi)
        if best > tolerance:
            keep.add(index)
            stack.append((lo, index))
            stack.append((index, hi))
    return sorted(keep)


def _dp_open(points, tolerance):
    return [points[i] for i in _dp_indices(points, tolerance)] if len(points) > 2 else list(points)


def simplify_ring(ring, tolerance):
    """Douglas-Peucker on one closed ring; keeps at least four points."""
    if len(ring) <= 8:
        return ring
    # Split the closed ring at its far point so both halves are open polylines.
    far = max(range(len(ring)), key=lambda i: (ring[i][0] - ring[0][0]) ** 2 + (ring[i][1] - ring[0][1]) ** 2)
    out = _dp_open(ring[:far + 1], tolerance)[:-1] + _dp_open(ring[far:], tolerance)
    if out[0] != out[-1]:
        out.append(out[0])
    return out if len(out) >= 4 else ring


def _key(pt):
    return (round(pt[0], KEY_DECIMALS), round(pt[1], KEY_DECIMALS))


def _crosses(a, b, c, d):
    """Whether segments ab and cd cross at a point inside both (touching does not count)."""
    def side(p, q, r):
        return (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0])
    return side(c, d, a) * side(c, d, b) < 0 and side(a, b, c) * side(a, b, d) < 0


def _crossing_segments(lines, cell=0.1):
    """Index pairs of the segments that cross, over {key: [point, ...]} polylines (a ring is
    closed by its last point). Every segment goes into each grid cell its box touches."""
    grid = defaultdict(list)
    segs = []
    for key, pts in lines.items():
        for i in range(len(pts) - 1):
            a, b = pts[i], pts[i + 1]
            n = len(segs)
            segs.append((key, i, a, b))
            for gx in range(int(min(a[0], b[0]) // cell), int(max(a[0], b[0]) // cell) + 1):
                for gy in range(int(min(a[1], b[1]) // cell), int(max(a[1], b[1]) // cell) + 1):
                    grid[(gx, gy)].append(n)
    seen = set()
    for members in grid.values():
        for x in range(len(members)):
            for y in range(x + 1, len(members)):
                i, j = members[x], members[y]
                if (i, j) in seen:
                    continue
                seen.add((i, j))
                if _crosses(segs[i][2], segs[i][3], segs[j][2], segs[j][3]):
                    yield segs[i], segs[j]


def crossing_rings(regions):
    """The (id, polygon, ring) of every ring in {id: polygons} that crosses itself or another
    ring of its polygon: such a polygon cannot be triangulated for a fill. (Two regions'
    lines crossing is a hairline and is not counted.)"""
    lines = {(rid, pi, ri): ring for rid, polygons in regions.items()
             for pi, polygon in enumerate(polygons) for ri, ring in enumerate(polygon)}
    out = set()
    for (k1, *_), (k2, *_) in _crossing_segments(lines):
        if k1[:2] == k2[:2]:
            out.update((k1, k2))
    return sorted(out)


def simplify_shared(regions, tolerance, min_area=0.0, repair=True):
    """{id: polygons} simplified so a border two regions share is simplified ONCE.

    Simplifying each ring on its own gives two neighbours two different lines for the
    one border: a hairline gap or an overlap the width of the tolerance, visible when the
    map is zoomed. Here every ring is cut into arcs at the vertices where the set of
    regions that own the edge changes, each arc is simplified once (keyed by its
    direction-free form: a ring with no such vertex, an island or an enclave and its
    host's hole, is one closed arc from its smallest vertex), and the rings are rebuilt
    from the same arcs.

    Douglas-Peucker does not keep a line from crossing itself or its neighbour -- the
    first run on EuroGlobalMap NUTS3 left 74 of 800 drawn rings crossing, which the map
    cannot triangulate for a fill. With `repair`, every pair of segments that cross inside
    one polygon is found and, in each, the source vertex farthest from the segment is kept
    again, until none cross. A crossing between source vertices that are already neighbours
    is the source's own and stays.

    `min_area` (square degrees) drops a polygon, or a hole, smaller than it --
    1:1M data carries thousands of skerries (Norway's NO07 has 1 907 polygons) that a
    drawn map at this tolerance cannot show. A region keeps its largest polygon whatever
    its size.

    A ring the simplification leaves touching itself is split by `_unpinch`: a polygon can come
    back as several, and a loop wound the other way is dropped."""
    rings = {}  # (id, polygon index, ring index) -> vertex keys, closing vertex dropped
    owners = defaultdict(set)  # undirected edge -> ids owning it
    for rid, polygons in regions.items():
        big = max(range(len(polygons)), key=lambda i: abs(signed_area(polygons[i][0])))
        for pi, polygon in enumerate(polygons):
            if min_area and pi != big and abs(signed_area(polygon[0])) < min_area:
                continue
            for ri, ring in enumerate(polygon):
                if min_area and ri and abs(signed_area(ring)) < min_area:
                    continue
                pts = [_key(p) for p in ring]
                if pts[0] == pts[-1]:
                    pts = pts[:-1]
                rings[(rid, pi, ri)] = pts
                for a, b in zip(pts, pts[1:] + pts[:1]):
                    if a != b:
                        owners[(a, b) if a < b else (b, a)].add(rid)

    def edge_owners(a, b):
        return frozenset(owners[(a, b) if a < b else (b, a)])

    # Each ring as its arcs: tuples of vertex keys, a closed ring's one arc ends where it began.
    arcs = {}
    for key, pts in rings.items():
        n = len(pts)
        brk = [i for i in range(n)
               if edge_owners(pts[i - 1], pts[i]) != edge_owners(pts[i], pts[(i + 1) % n])] if n >= 4 else []
        if n < 4:
            arcs[key] = None
        elif not brk:
            start = min(range(n), key=lambda i: pts[i])
            arcs[key] = [tuple(pts[start:] + pts[:start]) + (pts[start],)]
        else:
            arcs[key] = [tuple(pts[i % n] for i in range(a, b + 1))
                         for a, b in zip(brk, brk[1:] + [brk[0] + n])]

    keep = {}  # canonical arc -> the indices of its vertices kept

    def simplified(path):
        """(kept points in path's direction, the canonical arc and index span of each segment)"""
        canon = min(path, path[::-1])
        if canon not in keep:
            keep[canon] = _dp_indices(list(canon), tolerance)
        idx = keep[canon] if canon == path else keep[canon][::-1]
        return ([canon[i] for i in idx],
                [(canon, min(idx[k], idx[k + 1]), max(idx[k], idx[k + 1])) for k in range(len(idx) - 1)])

    def build():
        """{ring key: (closed point list, span of each segment)}"""
        built = {}
        for key, paths in arcs.items():
            if paths is None:
                continue
            pts, spans = [], []
            for path in paths:
                line, seg = simplified(path)
                pts.extend(line[:-1])
                spans.extend(seg)
            if len(pts) >= 3:
                built[key] = (pts + [pts[0]], spans)
        return built

    built = build()
    for _ in range(40 if repair else 0):
        # Only crossings inside one polygon (its rings against each other) stop a fill from
        # triangulating; two regions' lines crossing is a hairline, and two sources'
        # drawings of one border crossing is not this function's to mend. A crossing is
        # mended where it is: the vertex farthest from each crossing segment's chord is
        # kept again. A segment already between neighbouring vertices of the source cannot be
        # split, and a crossing of two such is the source's own.
        mended = False
        for (k1, i, *_), (k2, j, *_) in _crossing_segments({k: v[0] for k, v in built.items()}):
            if k1[:2] != k2[:2]:
                continue
            for canon, lo, hi in (built[k1][1][i], built[k2][1][j]):
                if hi - lo > 1:
                    best, index = _farthest(canon, lo, hi)
                    if index not in keep[canon]:
                        keep[canon] = sorted(set(keep[canon]) | {index})
                        mended = True
        if not mended:
            break
        built = build()

    out = {rid: [] for rid in regions}
    for (rid, pi, ri), pts in rings.items():
        while len(out[rid]) <= pi:
            out[rid].append([])
        poly = out[rid][pi]
        while len(poly) <= ri:
            poly.append(None)
        original = regions[rid][pi][ri]
        poly[ri] = [list(p) for p in built[(rid, pi, ri)][0]] if (rid, pi, ri) in built else original
    # polygons are indexed by their ORIGINAL position, so a dropped one leaves a gap
    result = {}
    for rid, polys in out.items():
        result[rid] = []
        for poly in polys:
            if not poly or poly[0] is None:
                continue
            outer = _unpinch(poly[0])
            holes = [piece for ring in poly[1:] if ring is not None for piece in _unpinch(ring)]
            result[rid] += [[outer[0]] + holes] + [[extra] for extra in outer[1:]]
    return result


def _unpinch(ring):
    """[ring] for a closed ring, or [ring, loop, ...] for one that touches itself at a vertex.

    Simplifying two arcs can leave them meeting at a kept vertex, a figure of eight that
    cannot be triangulated. A loop wound the way the ring is, is its own polygon; one wound the
    other way is a sliver folded over (the first run left three, each under 0.002 square
    degrees) and is dropped."""
    stack, where, loops = [], {}, []
    for p in ring[:-1]:
        k = tuple(p)
        if k in where:
            at = where[k]
            loop = stack[at:]
            for q in loop[1:]:
                del where[tuple(q)]
            del stack[at + 1:]
            loops.append(loop)
        else:
            where[k] = len(stack)
            stack.append(p)
    if not loops:
        return [ring]
    sign = signed_area(stack + [stack[0]]) > 0
    return [stack + [stack[0]]] + [loop + [loop[0]] for loop in loops
                                   if len(loop) >= 3 and (signed_area(loop + [loop[0]]) > 0) == sign]


# ---------------------------------------------------------------------------
# EuroGlobalMap
# ---------------------------------------------------------------------------

def _wkb(b, o=0):
    """(polygons, next offset) of one WKB Polygon or MultiPolygon, 2D or Z."""
    e = "<" if b[o] == 1 else ">"
    t = struct.unpack_from(e + "I", b, o + 1)[0]
    if t >= 4000:  # EWKB flag bits (Z, M, SRID): not what a GeoPackage stores
        raise ValueError("WKB type %#x is EWKB" % t)
    o += 5
    dims = (2, 3, 3, 4)[t // 1000]  # ISO: plain, Z, M, ZM
    if t % 1000 == 3:
        n = struct.unpack_from(e + "I", b, o)[0]
        o += 4
        rings = []
        for _ in range(n):
            m = struct.unpack_from(e + "I", b, o)[0]
            o += 4
            c = struct.unpack_from(e + "%dd" % (m * dims), b, o)
            o += 8 * m * dims
            rings.append([[c[i * dims], c[i * dims + 1]] for i in range(m)])
        return [rings], o
    if t % 1000 == 6:
        n = struct.unpack_from(e + "I", b, o)[0]
        o += 4
        polygons = []
        for _ in range(n):
            p, o = _wkb(b, o)
            polygons += p
        return polygons, o
    raise ValueError("WKB type %d is not a polygon" % t)


def gpkg_polygons(blob):
    """The polygons of a GeoPackage geometry blob: an 8-byte header, an envelope the
    flags size, then WKB."""
    if blob[3] & 0x10:  # the header's empty-geometry flag
        return []
    envelope = {0: 0, 1: 32, 2: 48, 3: 48, 4: 64}[(blob[3] >> 1) & 7]
    return _wkb(blob, 8 + envelope)[0]


def read_nuts3(path, countries):
    """{NUTS 3 code: polygons} of EuroGlobalMap's NUTS3 layer for the two-letter country
    codes given. The layer holds SEVERAL ROWS per code (16 905 rows for 1 411 codes), so the
    polygons accumulate. Extra-Regio rows (`...ZZZ`) have no territory and are skipped."""
    con = sqlite3.connect("file:%s?mode=ro" % str(path).replace("\\", "/"), uri=True)
    out = defaultdict(list)
    for code, blob in con.execute("select NUTS_CODE, geom from NUTS3"):
        if code[:2] in countries and not code.endswith("ZZZ"):
            out[code].extend(gpkg_polygons(blob))
    con.close()
    return dict(out)


# EuroGlobalMap 2026 is NUTS 2024; the game's register is NUTS 2021 (the vintage Eurostat's
# figures are in). Of every NUTS 2 code the register uses, two Dutch and three Portuguese
# differ; the rest of the revision moved no code the register reads (checked: every region
# of the 277 dissolves to within 7 % of GISCO's 2021 area, except Ceuta and Melilla, whose
# 1:10M drawings are the cruder). Prefix rules first, then the NUTS3 parents where a 2024 NUTS 2
# unit straddles two 2021 ones (Oeste and Medio Tejo went to Centro, Leziria do Tejo to
# Alentejo; Lisboa split in two that 2021 held as one).
NUTS2_2021_OF_PREFIX = {
    "NL35": "NL31", "NL36": "NL33",
    "PT19": "PT16", "PT1A": "PT17", "PT1B": "PT17", "PT1C": "PT18",
}
NUTS2_2021_OF_NUTS3 = {"PT1D1": "PT16", "PT1D2": "PT16", "PT1D3": "PT18"}


def nuts_2021(code3, level):
    """The NUTS 2021 code at `level` (1 or 2) that a NUTS 2024 NUTS3 code belongs to."""
    if level == 1:
        return code3[:3]
    return NUTS2_2021_OF_NUTS3.get(code3) or NUTS2_2021_OF_PREFIX.get(code3[:4], code3[:4])


def region_features(nuts3, level_of, names):
    """{level: {NUTS 2021 code: feature}} in the shape the importer read GISCO in: a
    feature with `NUTS_ID` and `NAME_LATN` properties and a MultiPolygon, here dissolved
    from the NUTS3 polygons. `level_of` is {two-letter country: level}: a country is
    dissolved at its own level only, which halves a dissolve that takes minutes. `names`
    is {code: name}; a code without one is named by its code."""
    groups = defaultdict(list)
    for code3, polygons in nuts3.items():
        level = level_of[code3[:2]]
        groups[(level, nuts_2021(code3, level))].extend(polygons)
    out = {level: {} for level in sorted(set(level_of.values()))}
    for (level, code), polys in sorted(groups.items()):
        out[level][code] = {"type": "Feature",
                            "properties": {"NUTS_ID": code, "NAME_LATN": names.get(code, code)},
                            "geometry": {"type": "MultiPolygon", "coordinates": dissolve(polys)}}
    return out


# ---------------------------------------------------------------------------

def _square(x, y, size=1.0):
    return [[[x, y], [x + size, y], [x + size, y + size], [x, y + size], [x, y]]]


def selftest():
    # dissolve: two squares sharing an edge are one ring, the shared edge gone.
    merged = dissolve([_square(0, 0), _square(1, 0)])
    assert len(merged) == 1 and len(merged[0]) == 1, merged
    assert abs(signed_area(merged[0][0])) == 2.0
    # a hole stays a hole: a ring of eight squares around an empty ninth
    ring8 = [_square(x, y) for x in range(3) for y in range(3) if (x, y) != (1, 1)]
    holed = dissolve(ring8)
    assert len(holed) == 1 and len(holed[0]) == 2, holed

    # nuts_2021: the five moved codes, and an unmoved one
    assert nuts_2021("NL350", 2) == "NL31" and nuts_2021("NL361", 2) == "NL33"
    assert nuts_2021("PT1D3", 2) == "PT18" and nuts_2021("PT1D1", 2) == "PT16"
    assert nuts_2021("PT1A0", 2) == "PT17" and nuts_2021("PT1B0", 2) == "PT17"
    assert nuts_2021("PT192", 2) == "PT16" and nuts_2021("PT1C3", 2) == "PT18"
    assert nuts_2021("FR101", 2) == "FR10" and nuts_2021("FR101", 1) == "FR1"
    feats = region_features({"PT1A0": _squares_of(0, 0), "PT1B0": _squares_of(1, 0)}, {"PT": 2}, {})
    assert list(feats[2]) == ["PT17"] and len(feats[2]["PT17"]["geometry"]["coordinates"]) == 1

    # simplify_ring: the same ring, no recursion error on a long one
    wavy = [[i * 0.001, 0.0 if i % 2 else 0.00001] for i in range(5000)] + [[5.0, 1.0], [0.0, 1.0], [0.0, 0.00001]]
    assert len(simplify_ring(wavy, 0.001)) < 20

    # simplify_shared: two neighbours with a wavy shared border keep ONE border line. The wave
    # is taller than the tolerance, so each ring simplified on its own would pick other
    # vertices than its neighbour does and the two would not meet.
    wave = [[1.0 + 0.01 * math.sin(i * 0.6), i / 100.0] for i in range(101)]
    left = [[0.0, 0.0]] + [list(p) for p in wave] + [[0.0, 1.0], [0.0, 0.0]]
    right = [[2.0, 0.0], [2.0, 1.0]] + [list(p) for p in wave[::-1]] + [[2.0, 0.0]]
    out = simplify_shared({"L": [[left]], "R": [[right]]}, 0.002)
    lb = [tuple(p) for p in out["L"][0][0] if 0.98 < p[0] < 1.02]
    rb = [tuple(p) for p in out["R"][0][0] if 0.98 < p[0] < 1.02]
    assert set(lb) == set(rb) and 10 < len(lb) < len(wave), (len(lb), len(rb))
    # a crossing a plain simplification makes inside one ring is mended: a slit whose one wall
    # is cut straight across a dip, and whose other wall has a bump past that line
    slit = [[0, 0], [2, 0], [2, 1], [0, 1], [0, 0.52], [0.4, 0.52], [0.5, 0.47], [0.6, 0.52],
            [1, 0.52], [1, 0.48], [0.6, 0.48], [0.5, 0.46], [0.4, 0.48], [0, 0.48], [0, 0]]
    assert not crossing_rings({"S": [[slit]]})
    assert crossing_rings(simplify_shared({"S": [[slit]]}, 0.03, repair=False)) == [("S", 0, 0)]
    assert not crossing_rings(simplify_shared({"S": [[slit]]}, 0.03))
    # an enclave and its host's hole are cut the same way, whichever way each is wound
    host = [[0, 0], [10, 0], [10, 10], [0, 10], [0, 0]]
    cave = [[4 + 0.001 * (i % 2), 4 + i * 0.1] for i in range(20)] + [[6, 8], [6, 4]]
    cave.append(cave[0])
    hole = cave[::-1]
    pair = simplify_shared({"H": [[host, hole]], "E": [[cave]]}, 0.01)
    assert sorted(map(tuple, pair["H"][0][1][:-1])) == sorted(map(tuple, pair["E"][0][0][:-1]))
    # a ring that touches itself at a vertex: the loop wound the other way is dropped, the
    # one wound the same way becomes a polygon of its own
    folded = _unpinch([[0, 0], [4, 0], [6, 1], [6, -1], [4, 0], [4, 4], [0, 4], [0, 0]])
    assert folded == [[[0, 0], [4, 0], [4, 4], [0, 4], [0, 0]]], folded
    twin = _unpinch([[0, 0], [4, 0], [6, -1], [6, 1], [4, 0], [4, 4], [0, 4], [0, 0]])
    assert len(twin) == 2 and twin[1] == [[4, 0], [6, -1], [6, 1], [4, 0]], twin
    assert _unpinch(_square(0, 0)[0]) == _square(0, 0)
    # WKB: a polygon of every ISO dimension reads its x, y; EWKB and an empty blob are refused or empty
    for kind, dims in ((3, 2), (1003, 3), (2003, 3), (3003, 4)):
        corners = [(0, 0), (1, 0), (1, 1), (0, 0)]
        wkb = struct.pack("<BIII", 1, kind, 1, 4) + b"".join(
            struct.pack("<%dd" % dims, x, y, *([9.0] * (dims - 2))) for x, y in corners)
        assert _wkb(wkb)[0] == [[[[0.0, 0.0], [1.0, 0.0], [1.0, 1.0], [0.0, 0.0]]]], kind
    try:
        _wkb(struct.pack("<BII", 1, 0x80000003, 0))
        raise AssertionError("EWKB accepted")
    except ValueError:
        pass
    assert gpkg_polygons(b"GP" + bytes([0, 0x11, 0, 0, 0, 0])) == []
    print("geo_shapes selftest ok")


def _squares_of(x, y):
    return [_square(x, y)]


if __name__ == "__main__":
    if sys.argv[1:] == ["--selftest"]:
        selftest()
    else:
        sys.exit(__doc__)
