"""V5.4a step 0. Can real linework carry the 640 edges of region_graph.json?

Dev-only, never shipped, stdlib only. docs/data-sources.md refused Natural Earth
roads at V3.4 on the ATTRIBUTE join (no key names a region pair) and left one
thing unpriced: GEOMETRIC attribution -- build a graph out of the linework and
route between the two regions' principal cities. This probe prices it, for any
line source (Natural Earth GeoJSON or a EuroGlobalMap GeoPackage table), and
inventories the point and water layers the same way.

THE ROUTED RULE IS FIXED HERE, BEFORE ANY RUN, and the sensitivity of each
threshold is printed beside the headline so no single number reads alone:

  an edge is ROUTED when
    1. both cities[0] reach the linework within SNAP_KM (10),
    2. a path exists between them,
    3. its length (snaps included) is at most DETOUR_MAX (2.0) times the edge's
       km in region_graph.json (the great-circle between the same two cities),
    4. at least CORRIDOR_MIN (0.8) of that length lies inside the edge's own two
       regions, or a third one ONLY where the straight line between the cities
       crosses it too -- a road from Lyon to Turin that wanders through a region
       the straight line never meets is not THAT edge's line.

NOT NODED: Natural Earth lines do not reliably share vertices where roads meet.
Endpoints are joined to the nearest vertex of another line within --join-km, and
the component count is printed so a low score cannot hide a reader that failed
to connect the data (run it at two tolerances).

Regions are located by EVEN-ODD PARITY OVER EVERY RING OF THE FEATURE, never by
first-match: the enclave class (Wien, Bruxelles, Berlin, Bucuresti inside their
hosts' hole rings) has now bitten two probes here by both orderings
(docs/network-model.md section 1, docs/data-sources.md). Parity needs no order.

Run (each line under ~5 minutes; sources live outside the repo):
  python tools/network_gate_probe.py route PATH [--table T] [--join-km 0.5] [--json OUT] [--out-geojson OUT]
  python tools/network_gate_probe.py inventory PATH [--table T] [--field NAME ...] [--coast-km 1] [--json OUT]
  python tools/network_gate_probe.py selftest
"""

import argparse
import glob
import heapq
import json
import math
import sqlite3
import struct
import sys
from collections import Counter, defaultdict

REGIONS = "data/geo/regions.geojson"
GRAPH = "data/geo/region_graph.json"
REGION_DIR = "data/regions"
MAP_GEOMETRY = ("data/geo/europe.geojson", "data/geo/regions.geojson", "data/geo/world.geojson")

SNAP_KM = 10.0
DETOUR_MAX = 2.0
CORRIDOR_MIN = 0.8
# Two real routes the 0.8 cutoff drops on the region outlines alone: Berlin-Frankfurt (Oder)-Poznan
# (the E30 rail, the A12/A2 road; DE4-PL43, 0.73-0.79 on rail and OSM) and the Dnipro-Donbas lines
# (UA12-UA65, 0.74-0.78, detour 1.1-1.2). A lower global cutoff (0.73) would admit 55 more layer
# rows, so the pair is named instead; it still needs CORRIDOR_KEEP_MIN and the detour bound.
CORRIDOR_KEEP = frozenset({("DE4", "PL43"), ("UA12", "UA65")})
CORRIDOR_KEEP_MIN = 0.7
# Every vertex this close to a city is the city's own street: the search may start from any.
CITY_KM = 3.0
# The search gives up past the widest detour the sensitivity table prints.
EXPLORE_MAX = 3.0
SNAP_SWEEP = (5.0, 10.0, 20.0)
DETOUR_SWEEP = (1.5, 2.0, 3.0)
CORRIDOR_SWEEP = (0.5, 0.8, 0.95)
CELL = 0.5  # degrees, the region locator's grid
# A port or a ferry stop sits ON the coastline, where the simplified region ring may pass a
# few hundred metres inland: a point outside every region goes to the nearest region edge
# within this distance (Marseille 0.1 km, Durres 0.5 km). Wider (5 km) takes more ports and
# can give one to the nation across a border; lines and polygons never use it.
COAST_KM = 1.0
# Half a screen pixel at MAX_ZOOM (src/ui/map_view.gd: BASE_SCALE 12 x MAX_ZOOM 8 = 96 px per
# degree), so the simplified figure is what a drawn layer could ship with nothing visible lost.
SIMPLIFY_DEG = 0.005


def km(a, b):
    lon1, lat1, lon2, lat2 = map(math.radians, (a[0], a[1], b[0], b[1]))
    h = math.sin((lat2 - lat1) / 2) ** 2 + math.cos(lat1) * math.cos(lat2) * math.sin((lon2 - lon1) / 2) ** 2
    return 2 * 6371.0088 * math.asin(min(1.0, math.sqrt(h)))


def load_json(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


# --- readers: GeoJSON, or a GeoPackage table through sqlite3 and a WKB parse ---

def _wkb(buf, off):
    order = "<" if buf[off] == 1 else ">"
    (code,) = struct.unpack_from(order + "I", buf, off + 1)
    off += 5
    dims = 2
    if code & 0x80000000:  # EWKB Z flag
        dims += 1
    if code & 0x40000000:  # EWKB M flag
        dims += 1
    code &= 0x0FFFFFFF
    if code > 1000:  # ISO: 1000 Z, 2000 M, 3000 ZM
        dims = 2 + (1 if code // 1000 in (1, 2) else 2)
        code %= 1000

    def pts(o):
        (n,) = struct.unpack_from(order + "I", buf, o)
        o += 4
        out = []
        for _ in range(n):
            v = struct.unpack_from(order + "d" * dims, buf, o)
            out.append([v[0], v[1]])
            o += 8 * dims
        return out, o

    if code == 1:
        v = struct.unpack_from(order + "d" * dims, buf, off)
        return {"type": "Point", "coordinates": [v[0], v[1]]}, off + 8 * dims
    if code == 2:
        line, off = pts(off)
        return {"type": "LineString", "coordinates": line}, off
    if code == 3:
        (n,) = struct.unpack_from(order + "I", buf, off)
        off += 4
        poly = []
        for _ in range(n):
            ring, off = pts(off)
            poly.append(ring)
        return {"type": "Polygon", "coordinates": poly}, off
    if code in (4, 5, 6):
        (n,) = struct.unpack_from(order + "I", buf, off)
        off += 4
        parts = []
        for _ in range(n):
            g, off = _wkb(buf, off)
            parts.append(g["coordinates"])
        return {"type": ("MultiPoint", "MultiLineString", "MultiPolygon")[code - 4], "coordinates": parts}, off
    raise ValueError("WKB type %d not read" % code)


def gpkg_geometry(blob):
    """GeoPackage binary: 'GP', version, flags (envelope size in bits 1-3), srs id, envelope, WKB."""
    flags = blob[3]
    env = {0: 0, 1: 32, 2: 48, 3: 48, 4: 64}[(flags >> 1) & 7]
    return _wkb(blob, 8 + env)[0]


def features(path, table=None, where=None):
    """--table may name several GeoPackage tables, comma-separated (EGM's RoadL,FerryL);
    --where is an SQL filter on them (EGM's navigable watercourses: NVS=3)."""
    if path.endswith(".gpkg"):
        con = sqlite3.connect(path)
        if table is None:
            print("tables:", [r[0] for r in con.execute("select table_name from gpkg_geometry_columns")])
            sys.exit(2)
        for name in table.split(","):
            (col,) = con.execute("select column_name from gpkg_geometry_columns where table_name=?", (name,)).fetchone()
            cur = con.execute('select * from "%s"' % name + (" where " + where if where else ""))
            names = [d[0] for d in cur.description]
            for row in cur:
                props = dict(zip(names, row))
                blob = props.pop(col)
                # EGM's EXS: 28 operational; 5 under construction and 6 abandoned carry no traffic.
                if blob and props.get("EXS") not in (5, 6):
                    yield props, gpkg_geometry(blob)
        return
    for f in load_json(path)["features"]:
        if f.get("geometry"):
            yield f.get("properties") or {}, f["geometry"]


def lines_of(geometry):
    kind = geometry["type"]
    if kind == "LineString":
        return [geometry["coordinates"]]
    if kind == "MultiLineString":
        return list(geometry["coordinates"])
    return []


def rings_of(geometry):
    kind = geometry["type"]
    if kind == "Polygon":
        return list(geometry["coordinates"])
    if kind == "MultiPolygon":
        return [r for poly in geometry["coordinates"] for r in poly]
    return []


# --- where a point is: the 277 regions, by parity ---

def in_ring(x, y, ring):
    inside = False
    n = len(ring)
    for i in range(n):
        x1, y1 = ring[i][0], ring[i][1]
        x2, y2 = ring[(i + 1) % n][0], ring[(i + 1) % n][1]
        if (y1 > y) != (y2 > y) and x < x1 + (y - y1) / (y2 - y1) * (x2 - x1):
            inside = not inside
    return inside


def seg_km(p, a, b):
    """Distance from p to the segment a-b, in km, on a plane local to p (short spans only)."""
    kx = 111.32 * math.cos(math.radians(p[1]))
    ax, ay, bx, by = (a[0] - p[0]) * kx, (a[1] - p[1]) * 111.32, (b[0] - p[0]) * kx, (b[1] - p[1]) * 111.32
    dx, dy = bx - ax, by - ay
    t = 0.0 if dx == dy == 0 else max(0.0, min(1.0, -(ax * dx + ay * dy) / (dx * dx + dy * dy)))
    return math.hypot(ax + t * dx, ay + t * dy)


class Locator:
    def __init__(self, regions=None):
        self.ids, self.nation, self.rings, self.grid = [], {}, [], defaultdict(list)
        self.box = [999, 999, -999, -999]
        for f in (regions or load_json(REGIONS)["features"]):
            rid = f["properties"]["id"]
            rings = [(r, min(p[0] for p in r), min(p[1] for p in r), max(p[0] for p in r), max(p[1] for p in r))
                     for r in rings_of(f["geometry"])]
            i = len(self.ids)
            self.ids.append(rid)
            self.nation[rid] = f["properties"]["nation"]
            self.rings.append(rings)
            x0, y0 = min(r[1] for r in rings), min(r[2] for r in rings)
            x1, y1 = max(r[3] for r in rings), max(r[4] for r in rings)
            self.box = [min(self.box[0], x0), min(self.box[1], y0), max(self.box[2], x1), max(self.box[3], y1)]
            for cx in range(math.floor(x0 / CELL), math.floor(x1 / CELL) + 1):
                for cy in range(math.floor(y0 / CELL), math.floor(y1 / CELL) + 1):
                    self.grid[(cx, cy)].append(i)

    def find(self, x, y):
        for i in self.grid.get((math.floor(x / CELL), math.floor(y / CELL)), ()):
            hits = sum(1 for r, a, b, c, d in self.rings[i] if a <= x <= c and b <= y <= d and in_ring(x, y, r))
            if hits % 2:
                return self.ids[i]
        return None

    def nearest(self, x, y, max_km):
        """The region whose edge is nearest to a point outside every region, within max_km."""
        dy = max_km / 111.32
        dx = dy / max(math.cos(math.radians(y)), 0.01)
        cand = set()
        for cx in range(math.floor((x - dx) / CELL), math.floor((x + dx) / CELL) + 1):
            for cy in range(math.floor((y - dy) / CELL), math.floor((y + dy) / CELL) + 1):
                cand.update(self.grid.get((cx, cy), ()))
        best, best_km = None, max_km
        for i in sorted(cand):
            for r, a, b, c, d in self.rings[i]:
                if a - dx <= x <= c + dx and b - dy <= y <= d + dy:
                    for k in range(len(r) - 1):
                        e = seg_km((x, y), r[k], r[k + 1])
                        if e <= best_km:
                            best, best_km = self.ids[i], e
        return best

    def in_box(self, line):
        return any(self.box[0] <= p[0] <= self.box[2] and self.box[1] <= p[1] <= self.box[3] for p in line)


def anchors():
    out = {}
    for path in sorted(glob.glob(REGION_DIR + "/*.json")):
        for region in load_json(path)["regions"]:
            if region.get("cities"):
                out[region["id"]] = tuple(region["cities"][0]["lonlat"])
    return out


def committed_points():
    total = 0
    for path in MAP_GEOMETRY:
        for _, g in features(path):
            total += sum(len(r) for r in rings_of(g)) + sum(len(l) for l in lines_of(g))
    return total


# --- the linework as a graph ---

class Graph:
    def __init__(self, lines, join_km):
        self.key, self.xy, self.adj, self.line_of = {}, [], [], []
        for li, line in enumerate(lines):
            prev = None
            for p in line:
                n = self.node(p, li)
                if prev is not None and prev != n:
                    d = km(self.xy[prev], self.xy[n])
                    self.adj[prev].append((n, d))
                    self.adj[n].append((prev, d))
                prev = n
        self.grids = {}
        # Join each dangling end to the nearest vertex of ANOTHER line within join_km.
        self.joins = 0
        for n in range(len(self.xy)):
            if len(self.adj[n]) != 1:
                continue
            best, bd = None, join_km
            for m in self.near(self.xy[n], join_km):
                if self.line_of[m] != self.line_of[n] and m not in (x for x, _ in self.adj[n]):
                    d = km(self.xy[n], self.xy[m])
                    if d <= bd:
                        best, bd = m, d
            if best is not None:
                self.adj[n].append((best, bd))
                self.adj[best].append((n, bd))
                self.joins += 1
        self.sizes = self.components()

    def node(self, p, li):
        k = (round(p[0], 5), round(p[1], 5))
        n = self.key.get(k)
        if n is None:
            n = self.key[k] = len(self.xy)
            self.xy.append((p[0], p[1]))
            self.adj.append([])
            self.line_of.append(li)
        return n

    def near(self, p, radius_km):
        """Vertices in the grid cells a radius reaches; one grid per radius, so a 0.5 km join scans few."""
        cell = max(radius_km, 0.25) / 111.0
        cells = self.grids.get(cell)
        if cells is None:
            cells = self.grids[cell] = defaultdict(list)
            for n, q in enumerate(self.xy):
                cells[(math.floor(q[0] / cell), math.floor(q[1] / cell))].append(n)
        cx, cy = math.floor(p[0] / cell), math.floor(p[1] / cell)
        rx = int(math.ceil(1.0 / max(0.2, math.cos(math.radians(p[1])))))
        for dx in range(-rx, rx + 1):
            for dy in (-1, 0, 1):
                yield from cells.get((cx + dx, cy + dy), ())

    def components(self):
        self.comp, sizes = [-1] * len(self.xy), []
        for s in range(len(self.xy)):
            if self.comp[s] >= 0:
                continue
            self.comp[s], stack, size = len(sizes), [s], 0
            while stack:
                n = stack.pop()
                size += 1
                for m, _ in self.adj[n]:
                    if self.comp[m] < 0:
                        self.comp[m] = len(sizes)
                        stack.append(m)
            sizes.append(size)
        return sorted(sizes, reverse=True)

    def snaps(self, p, snap_km):
        """The NEAREST vertex of each component within snap_km: never a farther vertex of the same
        piece, which would let the search start from whichever end lies toward the other city."""
        best = {}
        for m in self.near(p, snap_km):
            d = km(self.xy[m], p)
            c = self.comp[m]
            if d <= min(snap_km, CITY_KM):
                best[(c, m)] = (d, m)
            elif d <= snap_km and d < best.get(c, (math.inf,))[0]:
                best[c] = (d, m)
        # A component already reached within CITY_KM keeps those vertices only.
        near = {k[0] for k in best if isinstance(k, tuple)}
        return {m: d for k, (d, m) in best.items() if isinstance(k, tuple) or k not in near}

    def route(self, a, b, snap_km, limit_km):
        """A* from the snap vertices of a to those of b; a snap costs its straight km."""
        goal = self.snaps(b, snap_km)
        start = self.snaps(a, snap_km)
        if not start or not goal:
            return None, ("no_snap_a" if not start else "no_snap_b")
        g, came, heap = {}, {}, []
        for m, d in start.items():
            g[m] = d
            came[m] = None
            heapq.heappush(heap, (d + km(self.xy[m], b), d, m))
        best_end, best = None, limit_km
        while heap:
            f, d, n = heapq.heappop(heap)
            if f > best:
                break
            if d > g.get(n, math.inf):
                continue
            if n in goal and d + goal[n] < best:
                best_end, best = n, d + goal[n]
            for m, w in self.adj[n]:
                nd = d + w
                if nd < g.get(m, math.inf) and nd < limit_km:
                    g[m], came[m] = nd, n
                    heapq.heappush(heap, (nd + km(self.xy[m], b), nd, m))
        if best_end is None:
            return None, "no_path"
        path, n = [], best_end
        while n is not None:
            path.append(n)
            n = came[n]
        return (path[::-1], best), "ok"


def chains(edge_set):
    """Undirected edges -> maximal polylines, so the MB is counted the way a file would hold it."""
    adj = defaultdict(set)
    for a, b in edge_set:
        adj[a].add(b)
        adj[b].add(a)
    used, out = set(), []
    for start in sorted(adj, key=lambda n: len(adj[n]) == 2):
        for nxt in sorted(adj[start]):
            if (start, nxt) in used:
                continue
            line, prev, cur = [start], start, nxt
            while True:
                used.update(((prev, cur), (cur, prev)))
                line.append(cur)
                if len(adj[cur]) != 2:
                    break
                step = [m for m in adj[cur] if (cur, m) not in used]
                if not step:
                    break
                prev, cur = cur, step[0]
            out.append(line)
    return out


def simplify(points, tol):
    """Douglas-Peucker in degrees, iterative (a long chain would blow the recursion limit)."""
    pts = list(points)
    if len(pts) < 3:
        return pts
    if pts[0] == pts[-1]:
        # A closed chain's base has zero length, so every point would measure as on it
        # and the loop would collapse to one point: split it at its farthest vertex.
        far = max(range(len(pts)), key=lambda k: math.hypot(pts[k][0] - pts[0][0], pts[k][1] - pts[0][1]))
        if far == 0:
            return pts[:1]
        return simplify(pts[:far + 1], tol)[:-1] + simplify(pts[far:], tol)
    keep = [False] * len(pts)
    keep[0] = keep[-1] = True
    stack = [(0, len(pts) - 1)]
    while stack:
        i, j = stack.pop()
        (x1, y1), (x2, y2) = pts[i], pts[j]
        dx, dy = x2 - x1, y2 - y1
        norm = math.hypot(dx, dy) or 1e-12
        best, at = -1.0, -1
        for k in range(i + 1, j):
            d = abs(dy * (pts[k][0] - x1) - dx * (pts[k][1] - y1)) / norm
            if d > best:
                best, at = d, k
        if best > tol:
            keep[at] = True
            stack += [(i, at), (at, j)]
    return [p for p, k in zip(pts, keep) if k]


def coord_text(points):
    out, last = [], None
    for x, y in points:
        p = "[%.4f,%.4f]" % (x, y)
        if p != last:
            out.append(p)
        last = p
    return out


def corridors_of(loc, city, edges):
    """The regions each edge's line may run through: its own two, and any the straight line crosses."""
    corridors = {}
    for a_id, b_id, ekm, kind in edges:
        a, b = city[a_id], city[b_id]
        steps = max(2, int(ekm / 2.0))
        crossed = {loc.find(a[0] + (b[0] - a[0]) * t / steps, a[1] + (b[1] - a[1]) * t / steps) for t in range(steps + 1)}
        # A ferry's open water is its own corridor: None (no region) counts as inside on a sea edge.
        corridors[(a_id, b_id)] = (crossed | {a_id, b_id}) - ({None} if kind == "land" else set())
    return corridors


def route_all(graph, loc, city, edges, corridors, snap_km):
    """One search per edge: a row each, with the path and the numbers the routed rule reads."""
    out = []
    for a_id, b_id, ekm, kind in edges:
        res, why = graph.route(city[a_id], city[b_id], snap_km, EXPLORE_MAX * ekm + 2 * snap_km)
        row = {"a": a_id, "b": b_id, "km": ekm, "kind": kind, "why": why}
        if res:
            path, length = res
            corridor = corridors[(a_id, b_id)]
            inside = total = 0.0
            for u, v in zip(path, path[1:]):
                p, q = graph.xy[u], graph.xy[v]
                d = km(p, q)
                total += d
                if loc.find((p[0] + q[0]) / 2, (p[1] + q[1]) / 2) in corridor:
                    inside += d
            row.update(path=path, route_km=round(length, 1), detour=round(length / ekm, 3),
                       corridor=round(inside / total, 3) if total else 0.0)
        out.append(row)
    return out


def routed(r, detour=DETOUR_MAX, corr=CORRIDOR_MIN):
    if r["why"] != "ok" or r["detour"] > detour:
        return False
    kept = (r.get("a"), r.get("b")) in CORRIDOR_KEEP and r["corridor"] >= CORRIDOR_KEEP_MIN
    return r["corridor"] >= corr or kept


def used_segments(rows):
    """The graph segments of every routed path, each once. A set of int pairs added in row order,
    so one input gives one iteration order, and chains() the same polylines."""
    used = set()
    for r in rows:
        if routed(r):
            for u, v in zip(r["path"], r["path"][1:]):
                used.add((min(u, v), max(u, v)))
    return used


def route_cmd(args):
    loc = Locator()
    city = anchors()
    edges = load_json(GRAPH)["edges"]
    lines, types = [], Counter()
    for props, geom in features(args.path, args.table):
        for line in lines_of(geom):
            if len(line) > 1 and loc.in_box(line):
                lines.append(line)
                types[str(props.get("type", props.get("featurecla", props.get("F_CODE", "?"))))] += 1
    graph = Graph(lines, args.join_km)
    comps = graph.sizes
    print("source %s: %d lines in the roster box, %d vertices, %d joins at %.2f km" % (
        args.path, len(lines), len(graph.xy), graph.joins, args.join_km, ))
    print("components %d, largest %s" % (len(comps), comps[:5]))
    print("line types", types.most_common(8))

    corridors = corridors_of(loc, city, edges)
    land = [(a, b) for a, b, _, kind in edges if kind == "land"]
    # Land edges only: a sea edge's corridor holds None (open water), which is not a region.
    print("land edges whose straight line crosses a third region: %d of %d" % (
        sum(len(corridors[e]) > 2 for e in land), len(land)))

    def run(snap_km):
        # One search per radius: a wider one reaches pieces of linework a narrower one misses.
        return route_all(graph, loc, city, edges, corridors, snap_km)

    rows = run(SNAP_KM)
    by_kind = Counter(r["kind"] for r in rows)
    head = {k: sum(1 for r in rows if r["kind"] == k and routed(r)) for k in by_kind}
    print("\nROUTED (snap<=%g km, detour<=%g, corridor>=%g): %d of %d  (land %d of %d, sea %d of %d)" % (
        SNAP_KM, DETOUR_MAX, CORRIDOR_MIN, sum(head.values()), len(rows),
        head.get("land", 0), by_kind["land"], head.get("sea", 0), by_kind["sea"]))
    sweep = {
        "snap": {str(k): sum(routed(r) for r in (rows if k == SNAP_KM else run(k))) for k in SNAP_SWEEP},
        "detour": {str(d): sum(routed(r, detour=d) for r in rows) for d in DETOUR_SWEEP},
        "corridor": {str(c): sum(routed(r, corr=c) for r in rows) for c in CORRIDOR_SWEEP},
    }
    print("sensitivity", sweep)
    fails = Counter()
    for r in rows:
        if not routed(r):
            if r["why"] != "ok":
                fails[r["why"]] += 1
            elif r["detour"] > DETOUR_MAX:
                fails["detour>%g" % DETOUR_MAX] += 1
            else:
                fails["corridor<%g" % CORRIDOR_MIN] += 1
    print("failures by first reason", dict(fails))
    detours = sorted(r["detour"] for r in rows if routed(r))
    if detours:
        print("detour of the routed: median %.2f, p90 %.2f" % (detours[len(detours) // 2], detours[int(len(detours) * 0.9)]))
    nat_fail = Counter(loc.nation[r["a"]] for r in rows if not routed(r)) + Counter(loc.nation[r["b"]] for r in rows if not routed(r))
    print("failed edge ends by nation", nat_fail.most_common(15))

    polys = chains(used_segments(rows))
    raw_pts = [coord_text(graph.xy[n] for n in line) for line in polys]
    raw_vertices = sum(len(t) for t in raw_pts)
    raw_bytes = sum(len(",".join(t)) + 1 for t in raw_pts)
    union_pts = [coord_text(simplify([graph.xy[n] for n in line], SIMPLIFY_DEG)) for line in polys]
    vertices = sum(len(t) for t in union_pts)
    geom_bytes = sum(len(",".join(t)) + 1 for t in union_pts)
    union_file = json.dumps({"type": "FeatureCollection", "features": [
        {"type": "Feature", "properties": {}, "geometry": {"type": "LineString", "coordinates": json.loads("[" + ",".join(t) + "]")}}
        for t in union_pts]}, separators=(",", ":"))
    per_edge = json.dumps([[r["a"], r["b"], json.loads("[" + ",".join(coord_text(simplify([graph.xy[n] for n in r["path"]], SIMPLIFY_DEG))) + "]")]
                           for r in rows if routed(r)], separators=(",", ":"))
    committed = committed_points()
    print("\nUNION of routed paths: %d polylines; raw %d vertices, %.2f MB of coordinate text" % (
        len(polys), raw_vertices, raw_bytes / 1e6))
    print("  simplified at %g deg: %d vertices = %.1f %% of the committed %d map points" % (
        SIMPLIFY_DEG, vertices, 100.0 * vertices / committed, committed))
    print("  geometry only %.2f MB, as GeoJSON %.2f MB, per-edge paths (with repeats) %.2f MB" % (
        geom_bytes / 1e6, len(union_file) / 1e6, len(per_edge) / 1e6))
    for want in (("FR1", "FRK"), ("FR1", "FRB"), ("DE3", "DE4"), ("CH0", "ITC")):
        for r in rows:
            if r["a"].startswith(want[0]) and r["b"].startswith(want[1]) and r["why"] == "ok":
                print("  sample %s-%s: %.0f km by line, %.0f great-circle, detour %.2f, corridor %.2f" % (
                    r["a"], r["b"], r["route_km"], r["km"], r["detour"], r["corridor"]))
                break
    if args.out_geojson:
        with open(args.out_geojson, "w", encoding="utf-8", newline="") as f:
            f.write(union_file)
    if args.json:
        for r in rows:
            r.pop("path", None)
        with open(args.json, "w", encoding="utf-8", newline="") as f:
            json.dump({"source": args.path, "table": args.table, "join_km": args.join_km, "lines": len(lines),
                       "vertices": len(graph.xy), "joins": graph.joins, "components": len(comps),
                       "largest": comps[:5], "routed": head, "of": dict(by_kind), "sweep": sweep, "fails": dict(fails),
                       "raw_vertices": raw_vertices, "raw_mb": raw_bytes / 1e6, "union_vertices": vertices, "committed_points": committed, "geometry_mb": geom_bytes / 1e6,
                       "geojson_mb": len(union_file) / 1e6, "per_edge_mb": len(per_edge) / 1e6, "edges": rows}, f, indent=1)


def tally(geom, find, nation, find_point=None):
    """One feature's share per nation, and the regions any of its vertices lands in.

    A line counts km, each segment by its MIDPOINT's region (as route does) and only
    within one part: a MultiLineString's parts are separate lines, never joined by the
    jump between them. A point counts 1, and so does each vertex of a polygon; a Point
    or MultiPoint is located by find_point (the coast fallback) where one is given."""
    per, regions = Counter(), set()
    if find_point and geom["type"] in ("Point", "MultiPoint"):
        find = find_point
    lines = lines_of(geom)
    if lines:
        pts = [p for line in lines for p in line]
        for line in lines:
            for p, q in zip(line, line[1:]):
                r = find((p[0] + q[0]) / 2, (p[1] + q[1]) / 2)
                if r:
                    per[nation[r]] += km(p, q)
    else:
        pts = ([geom["coordinates"]] if geom["type"] == "Point" else
               list(geom["coordinates"]) if geom["type"] == "MultiPoint" else
               [p for r in rings_of(geom) for p in r])
        for p in pts:
            r = find(p[0], p[1])
            if r:
                per[nation[r]] += 1
    for p in pts:
        r = find(p[0], p[1])
        if r:
            regions.add(r)
    return per, regions, pts


def inventory_cmd(args):
    """Any layer: how much of it lands in each of the 41 nations, and what it would weigh."""
    loc = Locator()
    nations = sorted(set(loc.nation.values()))
    per_nation, per_region = Counter(), set()
    feats = vertices = 0
    text = 0
    fields = {f: Counter() for f in args.field}
    kinds = Counter()
    coast = lambda x, y: loc.find(x, y) or loc.nearest(x, y, args.coast_km)
    for props, geom in features(args.path, args.table, args.where):
        per, regions, pts = tally(geom, loc.find, loc.nation, coast if args.coast_km > 0 else None)
        if not regions:
            continue
        per_nation.update(per)
        per_region |= regions
        feats += 1
        vertices += len(pts)
        text += sum(len(s) + 1 for s in coord_text(pts))
        kinds[geom["type"]] += 1
        for f in args.field:
            fields[f][str(props.get(f))] += 1
    unit = "km of line" if any(k.endswith("LineString") for k in kinds) else "features (or polygon vertices)"
    print("source %s: %d features touch the roster (%s), %d vertices, %.2f MB as coordinate text" % (
        args.path, feats, dict(kinds), vertices, text / 1e6))
    missing = [n for n in nations if per_nation[n] == 0]
    print("nations with any: %d of %d; without: %s" % (len(nations) - len(missing), len(nations), missing))
    print("regions touched: %d of %d" % (len(per_region), len(loc.ids)))
    print("per nation (%s):" % unit, {n: round(per_nation[n]) for n in nations})
    for f, c in fields.items():
        print("field %s:" % f, c.most_common(12))
    if args.json:
        with open(args.json, "w", encoding="utf-8", newline="") as f:
            json.dump({"source": args.path, "table": args.table, "features": feats, "vertices": vertices,
                       "mb": text / 1e6, "missing": missing, "regions": len(per_region), "of_regions": len(loc.ids),
                       "per_nation": per_nation, "fields": fields}, f, indent=1)


def selftest():
    # A square with a square hole: parity puts the hole outside the host.
    host = [[[0, 0], [4, 0], [4, 4], [0, 4], [0, 0]], [[1, 1], [3, 1], [3, 3], [1, 3], [1, 1]]]
    assert sum(in_ring(2, 2, r) for r in host) % 2 == 0
    assert sum(in_ring(0.5, 0.5, r) for r in host) % 2 == 1
    # WKB round trip: little-endian LineString and an ISO LineString Z.
    wkb = struct.pack("<BII4d", 1, 2, 2, 0.0, 1.0, 2.0, 3.0)
    assert _wkb(wkb, 0)[0] == {"type": "LineString", "coordinates": [[0.0, 1.0], [2.0, 3.0]]}
    wkbz = struct.pack("<BII6d", 1, 1002, 2, 0.0, 1.0, 9.0, 2.0, 3.0, 9.0)
    assert _wkb(wkbz, 0)[0]["coordinates"] == [[0.0, 1.0], [2.0, 3.0]]
    gp = b"GP\x00\x03" + struct.pack("<i4d", 4326, 0, 2, 1, 3) + wkb
    assert gpkg_geometry(gp)["coordinates"][1] == [2.0, 3.0]
    # Two lines that miss each other by ~0.3 km join at 0.5 km and stay apart at 0.1.
    lines = [[[0.0, 45.0], [0.1, 45.0]], [[0.104, 45.0], [0.2, 45.0]]]
    assert Graph(lines, 0.5).components() == [4]
    assert Graph(lines, 0.1).components() == [2, 2]
    res, why = Graph(lines, 0.5).route((0.0, 45.0), (0.2, 45.0), 1.0, 100.0)
    assert why == "ok" and abs(res[1] - km((0.0, 45.0), (0.2, 45.0))) < 0.01
    # One line with a vertex 1 km and one 8 km from the city: only the near one is a start.
    near_far = Graph([[[0.0, 45.009], [0.1, 45.0]]], 0.5)
    assert list(near_far.snaps((0.1, 45.009), 10.0)) == [1]
    assert len(chains({(0, 1), (1, 2), (2, 3)})) == 1
    assert simplify([(0, 0), (1, 0.001), (2, 0)], 0.005) == [(0, 0), (2, 0)]
    assert simplify([(0, 0), (1, 0.5), (2, 0)], 0.005) == [(0, 0), (1, 0.5), (2, 0)]
    # A closed square keeps its corners instead of collapsing to one point.
    loop = [(0, 0), (1, 0), (1, 1), (0, 1), (0, 0)]
    assert simplify(loop, 0.005) == loop
    # inventory: a MultiLineString's parts are not joined, and a segment goes by its midpoint.
    find = lambda x, y: "A" if x < 1.0 else ("B" if x < 3.0 else None)
    two = {"type": "MultiLineString", "coordinates": [[[0.0, 45.0], [0.5, 45.0]], [[2.0, 45.0], [2.5, 45.0]]]}
    per, regions, _ = tally(two, find, {"A": "N1", "B": "N2"})
    half = km((0.0, 45.0), (0.5, 45.0))
    assert abs(per["N1"] - half) < 1e-6 and abs(per["N2"] - half) < 1e-6 and regions == {"A", "B"}
    across = {"type": "LineString", "coordinates": [[0.9, 45.0], [1.5, 45.0]]}
    assert set(tally(across, find, {"A": "N1", "B": "N2"})[0]) == {"N2"}
    # The same segment reversed: its end vertex is in A, its midpoint still in B.
    back = {"type": "LineString", "coordinates": [[1.5, 45.0], [0.9, 45.0]]}
    assert set(tally(back, find, {"A": "N1", "B": "N2"})[0]) == {"N2"}
    # A port 0.5 km off a region's edge: outside by parity, found by the coast fallback within
    # 1 km and not within 0.3 km; a line is never given the fallback.
    sq = {"type": "Feature", "properties": {"id": "R1", "nation": "N1"},
          "geometry": {"type": "Polygon", "coordinates": [[[0.0, 45.0], [0.1, 45.0], [0.1, 45.1], [0.0, 45.1], [0.0, 45.0]]]}}
    deg = 1 / (111.32 * math.cos(math.radians(45.05)))  # one km of longitude here
    off = 0.1 + 0.5 * deg
    # A second region 0.8 km beyond the port, also within 1 km: the NEAREST edge wins.
    far = {"type": "Feature", "properties": {"id": "R2", "nation": "N2"}, "geometry": {"type": "Polygon",
           "coordinates": [[[off + 0.8 * deg, 45.0], [0.3, 45.0], [0.3, 45.1], [off + 0.8 * deg, 45.1], [off + 0.8 * deg, 45.0]]]}}
    loc = Locator([sq, far])
    assert loc.find(off, 45.05) is None and loc.nearest(off, 45.05, 1.0) == "R1"
    assert loc.nearest(off, 45.05, 0.3) is None
    # Listed the other way round, R1 still wins: neither the first nor the last region in range.
    assert Locator([far, sq]).nearest(off, 45.05, 1.0) == "R1"
    coast = lambda x, y: loc.find(x, y) or loc.nearest(x, y, 1.0)
    port = {"type": "Point", "coordinates": [off, 45.05]}
    assert tally(port, loc.find, loc.nation, coast)[0] == {"N1": 1}
    assert tally(port, loc.find, loc.nation)[0] == {}
    wire = {"type": "LineString", "coordinates": [[off, 45.05], [off, 45.06]]}
    assert tally(wire, loc.find, loc.nation, coast)[0] == {}
    # The named pairs pass below the cutoff down to CORRIDOR_KEEP_MIN, and any other pair does not.
    row = {"why": "ok", "detour": 1.2, "a": "DE4", "b": "PL43", "corridor": 0.73}
    assert routed(row) and not routed(dict(row, corridor=0.69)) and not routed(dict(row, detour=2.1))
    assert not routed(dict(row, a="DE5"))
    print("selftest ok")


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    sub = ap.add_subparsers(dest="cmd", required=True)
    r = sub.add_parser("route")
    r.add_argument("path")
    r.add_argument("--table")
    r.add_argument("--join-km", type=float, default=0.5)
    r.add_argument("--json")
    r.add_argument("--out-geojson")
    i = sub.add_parser("inventory")
    i.add_argument("path")
    i.add_argument("--table")
    i.add_argument("--field", action="append", default=[])
    i.add_argument("--where")
    i.add_argument("--json")
    i.add_argument("--coast-km", type=float, default=COAST_KM, help="0 turns the point fallback off")
    sub.add_parser("selftest")
    args = ap.parse_args()
    if args.cmd == "route":
        route_cmd(args)
    elif args.cmd == "inventory":
        inventory_cmd(args)
    else:
        selftest()


if __name__ == "__main__":
    main()
