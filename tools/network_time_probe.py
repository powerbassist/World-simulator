#!/usr/bin/env python3
"""V5.4c's measuring probe: travel time by mode over the region graph's edges.

Spec: docs/design/v5.4c-network-spec.md. Reads only committed data (data/geo,
data/regions, data/nations, data/network) except the relief section, which reads the
ETOPO NetCDF subsets the ground generator fetched (sources/etopo/, gitignored; pass
--etopo DIR from a worktree), and `express`, which reads the filtered OSM running lines
(--osm). Stdlib only, except `relief` and `express` (numpy + scipy, as
tools/ground_generate.py). `--rows OUT.json` (express's output) prices rail by those rows
in place of the shipped ones, for pairs, edges, decay, diary and graph.

  python tools/network_time_probe.py pairs            the reference pairs, before / after
  python tools/network_time_probe.py edges            per-edge coverage, by mode and rule
  python tools/network_time_probe.py decay            DECAY re-derived by network-model 6's rule
  python tools/network_time_probe.py graph OUT.json   region_graph with edge km replaced by
                                                      km-equivalents (the balance run's input)
  python tools/network_time_probe.py relief --etopo DIR   the three worked lines + grid sizes
  python tools/network_time_probe.py elevation OUT_DIR --etopo DIR   the 1' elevation grid V5.4d's
                                                      route search reads (tools/route_search_probe.gd)
  python tools/network_time_probe.py rivers           river and navigable km per region
  python tools/network_time_probe.py diary            the president's travel days, today and by network
  python tools/network_time_probe.py express --osm F [OUT.json]   finding 1's fix: time-routed rows
                                                      and express rows over the OSM running lines
  python tools/network_time_probe.py index            the accessibility index per region, today and by the rule
  python tools/network_time_probe.py selftest

Every rule below is the spec's, and the constants are the spec's proposed values; a flag
moves each one so the sensitivity is one command, not an edit.
"""
from __future__ import annotations

import argparse
import heapq
import json
import math
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# The spec's proposed constants (section 2). Each has a flag.
ROAD_KMH = 95.0          # door-to-door car pace on the routed line, motorway-mixed
RAIL_BAND_KMH = {        # a train's mean running speed on a stretch of each line-speed band
    "0-100": 70.0, "100-160": 115.0, "160-200": 160.0, "200-250": 200.0, ">=250": 250.0,
}
RAIL_STOP_H = 0.10       # one call at the intermediate principal city
FERRY_KMH = 30.0
FERRY_FIXED_H = 2.0      # check-in, boarding, unloading
DETOUR_FALLBACK = 1.19   # EGM roads' median detour (network-data-gate.md)
TRAVEL_H_PER_DAY = 8.0   # one travel day of the president's diary

PAIRS = [  # (label, from region, to region, fastest timetabled train in hours; the spec cites each page)
    ("Paris-Lyon", "FR1", "FRK", 1 + 53 / 60),
    ("Paris-Marseille", "FR1", "FRL", 3 + 4 / 60),
    ("Berlin-Munich", "DE3", "DE2", 3 + 48 / 60),
    ("Warsaw-Krakow", "PL91", "PL21", 2 + 25 / 60),
    ("London-Glasgow", "UKI", "UKM", 4.5),
    ("Madrid-Barcelona", "ES30", "ES51", 3 + 2 / 60),
    ("Paris-Brussels", "FR1", "BE1", 1 + 22 / 60),
    ("Paris-London", "FR1", "UKI", 2.25),
    ("Vienna-Munich", "AT13", "DE2", 4 + 3 / 60),
    ("Berlin-Warsaw", "DE3", "PL91", 5 + 10 / 60),
]
DIARY_FROM = "FRA"  # calendar-model 12's travel table is from Paris
DIARY_TO = ["BEL", "CHE", "DEU", "ESP", "ITA", "AUT", "GBR", "NLD", "LUX", "POL", "GRC", "SWE"]


def _read(path: Path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def haversine_km(a, b) -> float:
    lon1, lat1, lon2, lat2 = map(math.radians, (a[0], a[1], b[0], b[1]))
    h = math.sin((lat2 - lat1) / 2) ** 2 + math.cos(lat1) * math.cos(lat2) * math.sin((lon2 - lon1) / 2) ** 2
    return 2 * 6371.0 * math.asin(math.sqrt(h))


def _fold(s: str) -> str:
    import unicodedata
    return "".join(c for c in unicodedata.normalize("NFKD", s.lower()) if not unicodedata.combining(c))


class World:
    def __init__(self, root: Path = ROOT):
        self.graph = _read(root / "data/geo/region_graph.json")
        self.region_nation: dict[str, str] = {}
        self.city0: dict[str, tuple] = {}
        self.region_cities: dict[str, list] = {}
        self.gdp_share: dict[str, float] = {}
        self.pop_share: dict[str, float] = {}
        for f in sorted((root / "data/regions").glob("*.json")):
            for r in _read(f)["regions"]:
                self.region_nation[r["id"]] = f.stem
                self.city0[r["id"]] = tuple(r["cities"][0]["lonlat"])
                self.region_cities[r["id"]] = r["cities"]
                self.gdp_share[r["id"]] = float(r.get("gdp_share", 0.0))
                self.pop_share[r["id"]] = float(r.get("share", 0.0))
        # src/core/capital.gd's rule: the first city named as the capital, else the largest
        # by region share x city share, in the loader's region order.
        self.capital: dict[str, tuple] = {}
        for f in sorted((root / "data/nations").glob("*.json")):
            want = _fold(str(_read(f).get("capital", "")))
            best, best_s, named = None, -1.0, False
            for rid, nat in self.region_nation.items():
                if nat != f.stem or named:
                    continue
                for c in self.region_cities[rid]:
                    if want and _fold(c["name"]) == want:
                        best, named = (rid, tuple(c["lonlat"])), True
                        break
                    if self.pop_share[rid] * c["share"] > best_s:
                        best, best_s = (rid, tuple(c["lonlat"])), self.pop_share[rid] * c["share"]
            if best:
                self.capital[f.stem] = best

        def header(name):
            return {(e[0], e[1]): float(e[2]) for e in _read(root / "data/network" / name)["edges"]}

        self.road_egm = header("roads_egm.geojson")
        self.road_ne = header("roads_ne.geojson")
        self.rail_ne = header("rail_ne.geojson")
        rows = _read(root / "data/network/rail_speed_osm.json")["edges"]
        self.rail_osm = {(r["a"], r["b"]): r for r in rows}
        self.express: list[tuple] = [(r["a"], r["b"]) for r in rows if r.get("express")]
        self.edges = [(a, b, float(km), kind) for a, b, km, kind in self.graph["edges"]]
        self.endowment = self.graph["endowment"]
        self._nation_profile = self._nation_speed_profiles()

    # --- rail speed ---------------------------------------------------------------
    def _nation_speed_profiles(self) -> dict[str, dict]:
        """km-weighted band shares of every OSM row inside one nation, unknown excluded."""
        acc: dict[str, dict] = {}
        for (a, b), row in self.rail_osm.items():
            if row.get("express"):
                continue  # a line between distant cities is not an edge's own mix
            for rid in (a, b):
                n = self.region_nation[rid]
                d = acc.setdefault(n, {})
                for band, share in row["speed"].items():
                    if band != "none":
                        d[band] = d.get(band, 0.0) + share * row["km"] * 0.5
        out = {}
        for n, d in acc.items():
            t = sum(d.values())
            if t > 0:
                out[n] = {k: v / t for k, v in d.items()}
        return out

    def _profile_for(self, a: str, b: str) -> dict | None:
        ps = [self._nation_profile.get(self.region_nation[r]) for r in (a, b)]
        ps = [p for p in ps if p]
        if not ps:
            return None
        bands = set().union(*ps)
        return {k: sum(p.get(k, 0.0) for p in ps) / len(ps) for k in bands}

    def rail_hours(self, a, b, band_kmh=RAIL_BAND_KMH, stop_h=RAIL_STOP_H):
        """(hours, rule) or (None, rule). Rule names which data priced the edge."""
        row = self.rail_osm.get((a, b))
        km_ne = self.rail_ne.get((a, b))
        if row is not None:
            km = row["km"]
            known = {k: v for k, v in row["speed"].items() if k != "none"}
            unknown = row["speed"].get("none", 0.0)
            prof = self._profile_for(a, b) or known
            # Unknown km take the nations' own profile, never a guess at a fixed band.
            shares = {k: known.get(k, 0.0) + unknown * prof.get(k, 0.0) for k in set(known) | set(prof)}
            t = sum(shares.get(k, 0.0) / band_kmh[k] for k in band_kmh) * km
            return t + stop_h, ("osm" if km_ne is not None else "osm_only")
        if km_ne is not None:
            prof = self._profile_for(a, b)
            if prof is None:
                return None, "no_profile"
            t = sum(prof.get(k, 0.0) / band_kmh[k] for k in band_kmh) * km_ne
            return t + stop_h, "ne_nation_profile"
        return None, "none"

    def road_hours(self, a, b, road_kmh=ROAD_KMH, endowment=False):
        km = self.road_egm.get((a, b), self.road_ne.get((a, b)))
        if km is None:
            return None, "none"
        v = road_kmh
        if endowment:
            # network.gd's own floor: some regions carry an endowment of 0 (no motorway km)
            v *= max(0.5 * (self.endowment.get(a, 1.0) + self.endowment.get(b, 1.0)), 0.05)
        return km / v, ("egm" if (a, b) in self.road_egm else "ne")

    def edge_hours(self, a, b, km_gc, kind, mode, **kw):
        """Best hours on one edge for `mode` in road | rail | best, with the sea and gap rules."""
        fixed = kind == "fixed"  # a bridge or tunnel: region_graph says which, the code names no crossing
        if kind == "sea":
            ferry = km_gc * DETOUR_FALLBACK / FERRY_KMH + FERRY_FIXED_H
            return ferry, "ferry"
        road = self.road_hours(a, b, kw.get("road_kmh", ROAD_KMH), kw.get("endowment", False))
        rail = self.rail_hours(a, b, kw.get("band_kmh", RAIL_BAND_KMH), kw.get("stop_h", RAIL_STOP_H))
        if fixed and road[0] is None:
            km = self.rail_osm.get((a, b), {}).get("km") or self.rail_ne.get((a, b)) or km_gc
            road = (km / kw.get("road_kmh", ROAD_KMH) + 0.5, "fixed_link")
        cands = {"road": [road], "rail": [rail], "best": [road, rail]}[mode]
        cands = [c for c in cands if c[0] is not None]
        if not cands:
            if mode == "rail":
                return None, "none"
            # The line exists in the world; the data does not carry it. Priced as road
            # at the measured median detour, never left out (a gap must not cut Greece off).
            return km_gc * DETOUR_FALLBACK / kw.get("road_kmh", ROAD_KMH), "gap_fallback"
        return min(cands, key=lambda c: c[0])

    def use_rows(self, path: str) -> None:
        """`express OUT`'s file in place of the shipped rail rows, priced by the runtime's own
        rule (rail_hours: unknown km at the nations' profile), not by the routing's 115 km/h:
        a time-routed 1-hop row replaces its edge's row where it is faster, the express rows
        join as rail edges."""
        self.merge_rows(json.loads(Path(path).read_text(encoding="utf-8")))

    def merge_rows(self, d: dict) -> None:
        """The express run's rows (`one_hop`, `express`) applied on the shipped ones, as above."""
        for k, v in d["one_hop"].items():
            # The import's rule: the re-routed row replaces what the edge is priced by today (its
            # shipped OSM row, else Natural Earth's km at the nations' profile) only where it
            # prices faster: station joins and unknown km make some re-routes slower, and 37 of
            # the 45 edges only Natural Earth priced would have come out slower.
            key = tuple(k.split("-"))
            shipped, old_h = self.rail_osm.get(key), self.rail_hours(*key)[0]
            self.rail_osm[key] = {"km": v["km"], "speed": v["speed"], "electrified": v["electrified"]}
            if old_h is not None and self.rail_hours(*key)[0] >= old_h:
                if shipped is None:
                    del self.rail_osm[key]
                else:
                    self.rail_osm[key] = shipped
        for e in d["express"]:
            self.rail_osm[(e["a"], e["b"])] = {"km": e["km"], "speed": e["speed"], "electrified": e["electrified"], "express": True}
        self.express = [(e["a"], e["b"]) for e in d["express"]]

    def adjacency(self, mode, **kw):
        adj: dict[str, list] = {r: [] for r in self.endowment}
        rules: dict[tuple, str] = {}
        if mode != "road":
            for a, b in self.express:
                h = self.rail_hours(a, b, kw.get("band_kmh", RAIL_BAND_KMH), kw.get("stop_h", RAIL_STOP_H))[0]
                adj[a].append((b, h))
                adj[b].append((a, h))
        for a, b, km, kind in self.edges:
            h, rule = self.edge_hours(a, b, km, kind, mode, **kw)
            rules[(a, b)] = rule
            if h is None:
                continue
            adj[a].append((b, h))
            adj[b].append((a, h))
        return adj, rules


def dijkstra(adj, src):
    dist = {src: 0.0}
    prev = {}
    pq = [(0.0, src)]
    while pq:
        d, u = heapq.heappop(pq)
        if d > dist.get(u, math.inf):
            continue
        for v, w in adj[u]:
            nd = d + w
            if nd < dist.get(v, math.inf):
                dist[v] = nd
                prev[v] = u
                heapq.heappush(pq, (nd, v))
    return dist, prev


def path_to(prev, src, dst):
    out = [dst]
    while out[-1] != src and out[-1] in prev:
        out.append(prev[out[-1]])
    return list(reversed(out))


def _hm(h):
    if h is None or h == math.inf:
        return "  -  "
    m = round(h * 60)  # minutes first, so 3.996 h reads 4:00, never 3:00
    return "%d:%02d" % (m // 60, m % 60)


def cmd_pairs(w: World, args) -> int:
    kw = _kw(args)
    tables = {m: w.adjacency(m, **kw)[0] for m in ("road", "rail", "best")}
    print("pair               gc_km  real   road   rail   best  rail/real hops  rail path")
    for label, a, b, real in PAIRS:
        gc = haversine_km(w.city0[a], w.city0[b])
        row = []
        for m in ("road", "rail", "best"):
            dist, prev = dijkstra(tables[m], a)
            row.append(dist.get(b))
            if m == "rail":
                rp = path_to(prev, a, b) if b in dist else []
        print("%-17s %6.0f  %-5s  %-5s  %-5s  %-5s  %5.2f  %4d  %s" % (
            label, gc, _hm(real), _hm(row[0]), _hm(row[1]), _hm(row[2]),
            (row[1] / real) if row[1] else float("nan"), max(len(rp) - 1, 0), "-".join(rp)))
    return 0


def _capital_hours(w: World, adj, frm: str, to: str, road_kmh: float) -> float:
    """Capital to capital over the network: the access legs from each capital to its region's
    principal city at road pace over the median detour (zero where the capital IS cities[0])."""
    (ra, pa), (rb, pb) = w.capital[frm], w.capital[to]
    leg = lambda r, p: haversine_km(p, w.city0[r]) * DETOUR_FALLBACK / road_kmh
    return leg(ra, pa) + dijkstra(adj, ra)[0].get(rb, math.inf) + leg(rb, pb)


def cmd_diary(w: World, args) -> int:
    """The president's travel days, calendar-model 12: today ceil(great-circle / 280), clamped
    1..8; by the network, ceil(best hours / TRAVEL_H_PER_DAY), the same clamp."""
    adj, _ = w.adjacency("best", **_kw(args))
    print("from %s      gc_km  today  hours  network (%.0f h a day)" % (DIARY_FROM, args.h_per_day))
    for to in DIARY_TO:
        gc = haversine_km(w.capital[DIARY_FROM][1], w.capital[to][1])
        today = min(max(math.ceil(gc / 280.0), 1), 8)
        h = _capital_hours(w, adj, DIARY_FROM, to, args.road_kmh)
        net = min(max(math.ceil(h / args.h_per_day), 1), 8)
        print("  %-4s %10.0f  %5d  %5.1f  %4d" % (to, gc, today, h, net))
    return 0


def cmd_edges(w: World, args) -> int:
    """Which rule priced each of the graph's edges, per mode: the coverage the spec's gap rules rest on."""
    from collections import Counter
    kw = _kw(args)
    for mode in ("road", "rail", "best"):
        _, rules = w.adjacency(mode, **kw)
        print("%-5s %s" % (mode, dict(sorted(Counter(rules.values()).items()))))
    no_row = [e for e in w.edges if (e[0], e[1]) in w.rail_ne and (e[0], e[1]) not in w.rail_osm]
    osm_only = [e for e in w.edges if (e[0], e[1]) in w.rail_osm and (e[0], e[1]) not in w.rail_ne]
    print("rail: NE routes, no OSM row: %d ; OSM row, NE does not route: %d" % (len(no_row), len(osm_only)))
    unk = sorted(((r["speed"].get("none", 0.0), a, b) for (a, b), r in w.rail_osm.items()), reverse=True)
    print("rows with unknown speed >= 0.5:", sum(1 for u in unk if u[0] >= 0.5), unk[:5])
    # km disagreement where both carry the edge: the OSM row wins (its speed was measured on it)
    diffs = sorted(abs(w.rail_osm[k]["km"] / w.rail_ne[k] - 1.0) for k in w.rail_osm if k in w.rail_ne)
    print("OSM km vs NE km, |ratio-1| median %.3f p90 %.3f max %.3f" % (
        diffs[len(diffs) // 2], diffs[int(len(diffs) * 0.9)], diffs[-1]))
    return 0


def _all_pairs(adj):
    return {s: dijkstra(adj, s)[0] for s in adj}


def cmd_decay(w: World, args) -> int:
    """DECAY re-derived by network-model 6's rule: the mean cost at the 10-hop row of the
    continental component, in the new unit, beside the old km figure from the same code."""
    kw = _kw(args)
    hops = _continental_hops(w)
    old = _old_adjacency(w)
    new, _ = w.adjacency("best", **kw)
    t0 = time.time()
    d_old, d_new = _all_pairs(old), _all_pairs(new)
    print("[probe] three all-pairs tables in %.1f s" % (time.time() - t0), flush=True)
    ecc = [max(row.values()) for row in hops.values()]
    print("continental component: %d of %d regions; mean eccentricity %.2f hops, diameter %d"
          " (V2.7 at 112 regions: 9.65, 13)" % (len(hops), len(w.endowment), sum(ecc) / len(ecc), max(ecc)))
    row = round(sum(ecc) / len(ecc))
    for h in (9, 10, 11, row - 1, row, row + 1):
        pairs = [(s, t) for s in hops for t, n in hops[s].items() if n == h]
        mo = sum(d_old[s][t] for s, t in pairs) / len(pairs)
        mn = sum(d_new[s][t] for s, t in pairs) / len(pairs)
        print("hops %2d  pairs %5d  old km %.1f  new hours %.2f" % (h, len(pairs), mo, mn))
    v_ref = _v_ref(w, new)
    print("V_REF (great-circle km per network hour, ratio of sums over the %d edges) = %.2f" % (len(w.edges), v_ref))
    for h in (10, row):
        pairs = [(s, t) for s in hops for t, n in hops[s].items() if n == h]
        print("DECAY by the rule at the %d-hop row: %.2f hours = %.1f km-equivalent (shipped DECAY_KM 2924.9)"
              % (h, sum(d_new[s][t] for s, t in pairs) / len(pairs),
                 v_ref * sum(d_new[s][t] for s, t in pairs) / len(pairs)))
    return 0


def _v_ref(w: World, new) -> float:
    """The km-equivalent's speed: the edges' great-circle km over their network hours, a ratio
    of sums, so an hour costs what the roster's mean edge covers in it. The decay is re-derived
    in the same unit, so V_REF cancels in the index; only a reader of km (industry) feels it."""
    hours = {(a, b): h for a, lst in new.items() for b, h in lst}
    return sum(km for a, b, km, _ in w.edges) / sum(hours[(a, b)] for a, b, _, _ in w.edges)


def _old_adjacency(w: World):
    """src/sim/network.gd's adjacency(): km over the mean endowment, floor 0.05."""
    adj = {r: [] for r in w.endowment}
    for a, b, km, _ in w.edges:
        served = 0.5 * (w.endowment.get(a, 1.0) + w.endowment.get(b, 1.0))
        c = km / max(served, 0.05)
        adj[a].append((b, c))
        adj[b].append((a, c))
    return adj


def _continental_hops(w: World) -> dict:
    """Hop counts inside network-model 6's continental component: the largest component of the
    land edges, the three fixed links counted as land (they carry trains), ferries left out, so
    an island's sea edge does not stretch the mean eccentricity the rule reads."""
    adj = {r: [] for r in w.endowment}
    for a, b, _, kind in w.edges:
        if kind != "sea":
            adj[a].append((b, 1.0))
            adj[b].append((a, 1.0))
    comp = max((set(dijkstra(adj, r)[0]) for r in adj), key=len)
    return {r: {t: n for t, n in dijkstra(adj, r)[0].items()} for r in comp}


def _rule_decay_hours(w: World, new) -> float:
    """network-model 6's rule in hours: the mean shortest time at the hop row nearest the
    continental component's mean eccentricity."""
    hops = _continental_hops(w)
    ecc = [max(row.values()) for row in hops.values()]
    row = round(sum(ecc) / len(ecc))
    d = _all_pairs(new)
    pairs = [(s, t) for s in hops for t, n in hops[s].items() if n == row]
    return sum(d[s][t] for s, t in pairs) / len(pairs)


SHIPPED_DECAY_KM = 2924.9


def _index(w: World, dist, decay: float, nation: str) -> dict:
    """network.gd's accessibility() at the start of a game: the nation's own regions weigh their
    authored gdp_share, every other region its endowment (the foreign part's mass), normalised
    so the gdp-weighted mean over the nation's regions is 1.0."""
    own = {r: s for r, s in w.gdp_share.items() if w.region_nation[r] == nation}
    raw = {}
    for i in own:
        raw[i] = sum((own[j] if own.get(j, 0.0) > 0.0 else w.endowment.get(j, 0.0)) * math.exp(-d / decay)
                     for j, d in dist[i].items() if j != i)
    mean = sum(own[i] * raw[i] for i in own) / sum(own.values())
    return {i: raw[i] / mean for i in own}


def cmd_index(w: World, args) -> int:
    """The accessibility index per region, today (km / endowment, DECAY_KM) against the spec's
    rule (best hours, DECAY by the rule): the number the network moves, which the election
    table does not show. Per playable nation, and the roster's largest moves."""
    new, _ = w.adjacency("best", **_kw(args))
    d_old, d_new = _all_pairs(_old_adjacency(w)), _all_pairs(new)
    decay_h = _rule_decay_hours(w, new)
    moves = []
    for nation in sorted(set(w.region_nation.values())):
        a, b = _index(w, d_old, SHIPPED_DECAY_KM, nation), _index(w, d_new, decay_h, nation)
        moves += [(b[r] - a[r], r, nation, a[r], b[r]) for r in a]
    for nation in ("FRA", "DEU", "GBR", "POL"):
        rows = sorted(m for m in moves if m[2] == nation)
        print("%s  %d regions, index change min %+.3f max %+.3f" % (nation, len(rows), rows[0][0], rows[-1][0]))
        for m in rows[:3] + rows[-3:]:
            print("   %-5s %.3f -> %.3f (%+.3f)" % (m[1], m[3], m[4], m[0]))
    moves.sort()
    print("roster: |change| median %.3f, p90 %.3f; > 0.10 in %d of %d regions" % (
        sorted(abs(m[0]) for m in moves)[len(moves) // 2], sorted(abs(m[0]) for m in moves)[int(len(moves) * 0.9)],
        sum(1 for m in moves if abs(m[0]) > 0.10), len(moves)))
    for m in moves[:4] + moves[-4:]:
        print("   %-5s %s %.3f -> %.3f (%+.3f)" % (m[1], m[2], m[3], m[4], m[0]))
    return 0


def cmd_graph(w: World, args) -> int:
    """region_graph.json with each edge's km replaced by hours x (DECAY_KM / decay hours) x the
    edge's served endowment, so the SHIPPED network.gd (which divides km by that endowment, and
    keeps it as the foreign regions' mass) computes exactly the index the spec's rule gives:
    the cost is hours, the mass is untouched, DECAY_KM untouched (exp(-d / decay) sees the same
    ratio). Express rows join as land edges. The balance run's only input; never committed.
    Industry's relocation read sees the cost at this scale over the endowment, not V_REF."""
    if not args.out:
        sys.exit("graph needs OUT.json")
    new, _ = w.adjacency("best", **_kw(args))
    scale = SHIPPED_DECAY_KM / _rule_decay_hours(w, new)
    hours = {(a, b): h for a, lst in new.items() for b, h in lst}
    served = lambda a, b: max(0.5 * (w.endowment.get(a, 1.0) + w.endowment.get(b, 1.0)), 0.05)
    edges = [[a, b, round(hours[(a, b)] * scale * served(a, b), 3), kind] for a, b, _, kind in w.edges]
    edges += [[a, b, round(hours[(a, b)] * scale * served(a, b), 3), "land"] for a, b in w.express]
    out = {"_source": "tools/network_time_probe.py graph (V5.4c measurement, never committed)",
           "_note": "km = best-mode hours x %.3f x served endowment; endowment as shipped" % scale,
           "edges": edges, "endowment": w.graph["endowment"]}
    Path(args.out).write_text(json.dumps(out, indent=1), encoding="utf-8", newline="\n")
    print("wrote %s, %d edges, scale %.3f km-equivalent per hour (V_REF %.2f)" % (
        args.out, len(edges), scale, _v_ref(w, new)))
    return 0


# --- relief -----------------------------------------------------------------------------

RELIEF_LINES = [  # (label, from lon/lat, to lon/lat) -- principal cities of the regions
    ("Lyon-Turin (Alps)", (4.8479, 45.7491), (7.6868, 45.0705)),
    ("Paris-Orleans (Beauce)", (2.3488, 48.8534), (1.9041, 47.9025)),
    ("Strasbourg-Karlsruhe (Rhine)", (7.7455, 48.5839), (8.4044, 49.0094)),
]
SLOPE_CLASSES = [(2.0, "plain"), (5.0, "rolling"), (10.0, "hills"), (1e9, "mountain")]


def _load_dem(etopo: Path):
    import numpy as np
    from scipy.io import netcdf_file
    parts = []
    for name in ("etopo_west.nc", "etopo_east.nc"):
        f = netcdf_file(str(etopo / name), mmap=False)
        lon = np.array(f.variables["longitude"][:], dtype=np.float64)
        lat = np.array(f.variables["latitude"][:], dtype=np.float64)
        z = np.array(f.variables["z"][:], dtype=np.float32)
        f.close()
        parts.append((np.where(lon > 180.0, lon - 360.0, lon), lat, z))
    lons = np.concatenate([parts[0][0], parts[1][0]])
    z = np.concatenate([parts[0][2], parts[1][2]], axis=1)
    order = np.argsort(lons)
    return lons[order], parts[0][1], z[:, order]


def _slope_pct(lons, lats, z):
    """Gradient magnitude of the 60" grid, in percent, water (z < -5 m) as NaN."""
    import numpy as np
    dy = (lats[1] - lats[0]) * 111.32e3
    dx = (lons[1] - lons[0]) * 111.32e3 * np.cos(np.radians(lats))[:, None]
    gy, gx = np.gradient(z.astype(np.float64))
    s = 100.0 * np.hypot(gx / dx, gy / dy)
    return np.where(z < -5.0, np.nan, s)


def _block(s, k):
    """k x k block mean of the slope grid, a block with half or more water stays water."""
    import numpy as np
    h, w_ = (s.shape[0] // k) * k, (s.shape[1] // k) * k
    b = s[:h, :w_].reshape(h // k, k, w_ // k, k)
    water = np.isnan(b).mean(axis=(1, 3)) >= 0.5
    import warnings
    with np.errstate(all="ignore"), warnings.catch_warnings():
        warnings.simplefilter("ignore", RuntimeWarning)  # an all-water block: NaN, kept as water
        m = np.nanmean(b, axis=(1, 3))
    return np.where(water, np.nan, m)


def _line_points(a, b, step_km=1.0):
    n = max(2, int(haversine_km(a, b) / step_km) + 1)
    return [(a[0] + (b[0] - a[0]) * i / (n - 1), a[1] + (b[1] - a[1]) * i / (n - 1)) for i in range(n)]


def _classify(s):
    if s != s:  # NaN
        return "water"
    for top, name in SLOPE_CLASSES:
        if s < top:
            return name
    return "mountain"


def _segments(path: Path):
    segs = []
    for f in _read(path)["features"]:
        g = f["geometry"]
        lines = g["coordinates"] if g["type"] == "MultiLineString" else [g["coordinates"]]
        for ln in lines:
            segs.extend(zip(ln, ln[1:]))
    return segs


def _crossings(a, b, segs, merge_km=3.0):
    """(raw crossings, bridge sites): crossings of the line a-b by the linework, those within
    merge_km of each other along the line counted as one site (a river and its side channel)."""
    def ccw(p, q, r):
        return (r[1] - p[1]) * (q[0] - p[0]) > (q[1] - p[1]) * (r[0] - p[0])
    lo_x, hi_x, lo_y, hi_y = min(a[0], b[0]), max(a[0], b[0]), min(a[1], b[1]), max(a[1], b[1])
    at = []
    for c, d in segs:
        if max(c[0], d[0]) < lo_x or min(c[0], d[0]) > hi_x or max(c[1], d[1]) < lo_y or min(c[1], d[1]) > hi_y:
            continue
        if ccw(a, c, d) != ccw(b, c, d) and ccw(a, b, c) != ccw(a, b, d):
            den = (b[0] - a[0]) * (d[1] - c[1]) - (b[1] - a[1]) * (d[0] - c[0])
            t = ((c[0] - a[0]) * (d[1] - c[1]) - (c[1] - a[1]) * (d[0] - c[0])) / den if den else 0.0
            at.append(t * haversine_km(a, b))
    at.sort()
    return len(at), sum(1 for i, x in enumerate(at) if i == 0 or x - at[i - 1] > merge_km)


def cmd_relief(w: World, args) -> int:
    import numpy as np
    import zlib
    etopo = Path(args.etopo)
    print("[probe] reading ETOPO from %s ..." % etopo, flush=True)
    lons, lats, z = _load_dem(etopo)
    # The roster box, the ground generator's own sidecar.
    box = _read(ROOT / "assets/map/ground_europe.json")
    i0, i1 = np.searchsorted(lons, box["lon_min"]), np.searchsorted(lons, box["lon_max"])
    j0, j1 = np.searchsorted(lats, box["lat_min"]), np.searchsorted(lats, box["lat_max"])
    lons, lats, z = lons[i0:i1], lats[j0:j1], z[j0:j1, i0:i1]
    print("[probe] slope at 60\" over %d x %d ..." % z.shape, flush=True)
    s60 = _slope_pct(lons, lats, z)
    rivers = _segments(ROOT / "data/network/rivers_ne.geojson")
    navig = _segments(ROOT / "data/network/waterways_egm.geojson")
    print("\ngrid    cells        raw MB   zlib MB  (uint8, 0.1 % slope, 255 water)")
    grids = {}
    for k in (1, 2, 5, 10):
        g = s60 if k == 1 else _block(s60, k)
        grids[k] = g
        q = np.where(np.isnan(g), 255, np.clip(np.round(g * 10.0), 0, 254)).astype(np.uint8)
        print("%2d'   %9d   %7.2f   %7.2f" % (k, q.size, q.size / 1e6, len(zlib.compress(q.tobytes(), 9)) / 1e6))
    for label, a, b in RELIEF_LINES:
        pts = _line_points(a, b)
        print("\n%s: %.1f km straight, rivers crossed %s (NE), navigable %s (EGM), (raw, sites)" % (
            label, haversine_km(a, b), _crossings(a, b, rivers), _crossings(a, b, navig)))
        jj = np.interp([p[1] for p in pts], lats, np.arange(len(lats)))
        ii = np.interp([p[0] for p in pts], lons, np.arange(len(lons)))
        prof = z[np.round(jj).astype(int), np.round(ii).astype(int)]
        print("  elevation min %.0f max %.0f m, climb (sum of rises) %.0f m" % (
            prof.min(), prof.max(), np.clip(np.diff(prof), 0, None).sum()))
        for k, g in grids.items():
            cls, run, longest = {}, 0, 0
            for y, x in zip(jj, ii):
                c = _classify(float(g[min(int(y) // k, g.shape[0] - 1), min(int(x) // k, g.shape[1] - 1)]))
                cls[c] = cls.get(c, 0) + 1
                run = run + 1 if c == "mountain" else 0
                longest = max(longest, run)
            print("  %2d' km by class: %s, longest mountain run %d km" % (k, dict(sorted(cls.items())), longest))
    return 0


def cmd_elevation(w: World, args) -> int:
    """V5.4d's search grid, Q21's bake: ETOPO's 60" (1') heights over the map box, uint16 little-
    endian, round(z / 10) + 100 (10 m steps, -1000 m reads 0), 65535 for water (the rule in
    tools/grid_rule.py). Writes OUT/grid.bin and OUT/meta.json (w, h, lon0, lat0, step: row 0 is the southmost)
    for tools/route_search_probe.gd, and prints the sizes a shipped file would weigh. Never commit
    the output: the file that ships is tools/ground_generate.py --elevation's, by the same rule."""
    import numpy as np
    import zlib
    from grid_rule import land_and_lakes, quantise_elevation, union_mask, water
    if not args.out:
        sys.exit("elevation needs OUT_DIR")
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    lons, lats, z = _load_dem(Path(args.etopo))
    box = _read(ROOT / "assets/map/ground_europe.json")
    i0, i1 = np.searchsorted(lons, box["lon_min"]), np.searchsorted(lons, box["lon_max"])
    j0, j1 = np.searchsorted(lats, box["lat_min"]), np.searchsorted(lats, box["lat_max"])
    lons, lats, z = lons[i0:i1], lats[j0:j1], z[j0:j1, i0:i1]
    land, lakes = land_and_lakes()
    wet = water(z, union_mask(land, lons, lats), union_mask(lakes, lons, lats))
    q = quantise_elevation(z, wet)
    raw = q.tobytes()
    (out / "grid.bin").write_bytes(raw)
    (out / "meta.json").write_text(json.dumps({"w": int(q.shape[1]), "h": int(q.shape[0]),
        "lon0": float(lons[0]), "lat0": float(lats[0]), "step": float(lons[1] - lons[0])}), encoding="utf-8")
    delta = np.diff(q.astype(np.int32), axis=1, prepend=0).astype("<i2").tobytes()
    print("grid %d x %d, land %.1f %%: raw %.2f MB, zlib %.2f MB, zlib on row deltas %.2f MB -> %s" % (
        q.shape[1], q.shape[0], 100.0 * (1.0 - wet.mean()), len(raw) / 1e6,
        len(zlib.compress(raw, 9)) / 1e6, len(zlib.compress(delta, 9)) / 1e6, out))
    return 0


def cmd_rivers(w: World, args) -> int:
    """River km (NE, drawn) and navigable km (EGM NVS=3) per region, by segment midpoint, and
    the edges whose two regions share a navigable component (joined at 2 km)."""
    sys.path.insert(0, str(ROOT / "tools"))
    import network_gate_probe as G
    loc = G.Locator()
    out = {}
    for name, key in (("rivers_ne.geojson", "river"), ("waterways_egm.geojson", "navigable")):
        for f in _read(ROOT / "data/network" / name)["features"]:
            g = f["geometry"]
            for ln in (g["coordinates"] if g["type"] == "MultiLineString" else [g["coordinates"]]):
                for p, q in zip(ln, ln[1:]):
                    r = loc.find((p[0] + q[0]) / 2, (p[1] + q[1]) / 2)
                    if r:
                        d = out.setdefault(r, {"river": 0.0, "navigable": 0.0})
                        d[key] += haversine_km(p, q)
    nat = {}
    for r, d in out.items():
        n = nat.setdefault(w.region_nation.get(r, "?"), [0, 0, 0.0])
        n[0] += 1
        n[1] += d["navigable"] > 0
        n[2] += d["navigable"]
    print("regions with a river %d, with navigable water %d (of %d)" % (
        sum(1 for d in out.values() if d["river"] > 0), sum(1 for d in out.values() if d["navigable"] > 0),
        len(w.endowment)))
    print("nations without any drawn river:", sorted(set(w.region_nation.values()) - {
        w.region_nation[r] for r, d in out.items() if d["river"] > 0}))
    lines = []
    for f in _read(ROOT / "data/network/waterways_egm.geojson")["features"]:
        g = f["geometry"]
        lines.extend(g["coordinates"] if g["type"] == "MultiLineString" else [g["coordinates"]])
    graph = G.Graph(lines, 2.0)
    sizes = graph.components()
    print("navigable linework: %d components at 2 km joins, largest %s" % (len(sizes), sizes[:5]))
    reg_comp: dict[str, set] = {}
    for idx, (x, y) in enumerate(graph.xy):
        r = loc.find(x, y)
        if r:
            reg_comp.setdefault(r, set()).add(graph.comp[idx])
    shared = [(a, b) for a, b, _, _ in w.edges if reg_comp.get(a, set()) & reg_comp.get(b, set())]
    print("edges whose two regions share a navigable component: %d of %d" % (len(shared), len(w.edges)))
    top = sorted(out.items(), key=lambda kv: -kv[1]["navigable"])[:12]
    print("top navigable regions:", [(r, round(d["navigable"])) for r, d in top])
    if args.out:
        Path(args.out).write_text(json.dumps(out, indent=1, sort_keys=True), encoding="utf-8", newline="\n")
    return 0


# --- express rows (finding 1's fix, measured) ------------------------------------------

EXPRESS_HOPS = 3        # candidate pairs: principal cities two or three region hops apart
EXPRESS_GAIN = 0.15     # kept where the direct time beats the chain by more than this share
EXPRESS_SLACK = 0.05    # pruned where the other rows already give its time within this share
SNAP_KM = 5.0           # a city joins the OSM rail graph at its nearest junction within this
JOIN_KM = 2.0           # a dangling line end joins its nearest other node within this (the gate's 2 km)
JOIN_KMH = 30.0         # through a station throat


def _osm_graph(path: Path):
    """The filtered OSM running lines (tools/osm_rail_extract.py's output), streamed one feature
    per line and contracted to junctions: a node is kept where two ways meet or a way ends, and
    each stretch between kept nodes is one edge carrying its km by speed band."""
    import numpy as np
    sys.path.insert(0, str(ROOT / "tools"))
    from osm_rail_extract import ELECTRIFIED, band, speed

    def key(p):
        return (int(round(p[0] * 1e5)) + 18_000_000) * 100_000_000 + int(round(p[1] * 1e5)) + 9_000_000

    ways = []
    t0 = time.time()
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.strip().rstrip(",")
            if not line.startswith('{"type":"Feature"'):
                continue
            feat = json.loads(line)
            props = feat["properties"]
            if "service" in props:
                continue  # sidings, yards: not a running line (the importer's own rule)
            g = feat["geometry"]
            parts = g["coordinates"] if g["type"] == "MultiLineString" else [g["coordinates"]]
            b = band(speed(props.get("maxspeed")))
            powered = 1.0 if props.get("electrified") in ELECTRIFIED else 0.0
            for pts in parts:
                if len(pts) > 1:
                    ways.append((np.array([key(p) for p in pts], dtype=np.int64),
                                 np.array(pts, dtype=np.float64), b, powered))
                    if len(ways) % 200_000 == 0:
                        print("[express] %d ways read, %.0f s" % (len(ways), time.time() - t0), flush=True)
    allk = np.concatenate([w_[0] for w_ in ways])
    uniq, counts = np.unique(allk, return_counts=True)
    ends = np.concatenate([w_[0][[0, -1]] for w_ in ways])
    kept = set(uniq[counts >= 2].tolist()) | set(ends.tolist())
    index = {k: i for i, k in enumerate(sorted(kept))}
    print("[express] %d vertices, %d kept nodes, %.0f s" % (len(allk), len(index), time.time() - t0), flush=True)
    rows, cols, hours, km_band = [], [], [], []
    for keys, pts, b, powered in ways:
        seg = np.radians(pts)
        dlat, dlon = np.diff(seg[:, 1]), np.diff(seg[:, 0])
        h = np.sin(dlat / 2) ** 2 + np.cos(seg[:-1, 1]) * np.cos(seg[1:, 1]) * np.sin(dlon / 2) ** 2
        d = 2 * 6371.0 * np.arcsin(np.sqrt(h))
        start, acc = 0, 0.0
        for i in range(1, len(keys)):
            acc += d[i - 1]
            k = int(keys[i])
            if k in index:
                u, v = index[int(keys[start])], index[k]
                if u != v:
                    rows.append(u)
                    cols.append(v)
                    hours.append(acc / RAIL_BAND_KMH.get(b, RAIL_BAND_KMH["100-160"]))
                    km_band.append((acc, b, powered))
                start, acc = i, 0.0
    coords = np.zeros((len(index), 2))
    for k, i in index.items():
        coords[i] = (k // 100_000_000 - 18_000_000) / 1e5, (k % 100_000_000 - 9_000_000) / 1e5
    print("[express] %d edges contracted, %.0f s" % (len(rows), time.time() - t0), flush=True)
    # The extract keeps running lines only, so the station tracks that tie a high-speed line to
    # the classic network at a terminus are gone (sidings, yards). The V5.4a gate's own remedy:
    # join each dangling end to the nearest node of another stretch within JOIN_KM, priced at
    # station-throat pace. Without it Madrid's AVE never meets Madrid.
    from scipy.spatial import cKDTree
    deg = np.bincount(np.array(rows + cols), minlength=len(index))
    scale = np.array([math.cos(math.radians(50.0)), 1.0])
    tree = cKDTree(coords * scale)
    joins = 0
    for u in np.nonzero(deg == 1)[0]:
        # One join per dangling end, to its nearest other node: joining every node in reach
        # (725 435 joins against 13 590) tied ends to parallel track mid-line, a shortcut each.
        near = tree.query_ball_point(coords[u] * scale, JOIN_KM / 111.32)
        for j in sorted((j for j in near if j != u), key=lambda j: haversine_km(coords[u], coords[j]))[:1]:
            if j != u:
                d = haversine_km(coords[u], coords[j])
                rows.append(int(u))
                cols.append(int(j))
                hours.append(d / JOIN_KMH)
                km_band.append((d, "0-100", 0.0))
                joins += 1
    print("[express] %d join edges within %.1f km, %.0f s" % (joins, JOIN_KM, time.time() - t0), flush=True)
    return rows, cols, hours, km_band, coords


def express_rows(w: World, osm: Path, max_hops: int, kw: dict):
    """Every edge's row and every 2-3 hop pair, routed by TIME over the OSM running lines (unknown
    maxspeed at the 100-160 band's speed here; the shipped rows keep 'none' and the runtime
    fills it). Returns (found, express, adj): the time-routed pairs, the express rows kept, and
    the adjacency those rows give (the pairs table's input). The importer calls it too."""
    import numpy as np
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import dijkstra as cs_dijkstra
    from scipy.spatial import cKDTree
    rows, cols, hours, km_band, coords = _osm_graph(osm)
    n = len(coords)
    # Parallel stretches between two junctions: the fastest wins (csgraph would sum duplicates).
    best = {}
    for i, (u, v, h) in enumerate(zip(rows, cols, hours)):
        a, b = (u, v) if u < v else (v, u)
        if (a, b) not in best or h < hours[best[(a, b)]]:
            best[(a, b)] = i
    idx = list(best.values())
    ru = np.array([rows[i] for i in idx])
    cv = np.array([cols[i] for i in idx])
    hv = np.array([hours[i] for i in idx])
    m = coo_matrix((hv, (ru, cv)), shape=(n, n)).tocsr()
    stretch = {(rows[i], cols[i]): km_band[i] for i in idx}
    stretch.update({(cols[i], rows[i]): km_band[i] for i in idx})
    # Snap each principal city to its nearest kept node (planar, latitude-scaled).
    scale = np.array([math.cos(math.radians(50.0)), 1.0])
    tree = cKDTree(coords * scale)
    cities = sorted(w.city0)
    snap = {}
    for r in cities:
        dd, j = tree.query(np.array(w.city0[r]) * scale)
        if dd * 111.32 <= SNAP_KM:
            snap[r] = (int(j), dd * 111.32)
    print("[express] %d of %d principal cities snapped within %.0f km; not: %s" % (
        len(snap), len(cities), SNAP_KM, " ".join(r for r in cities if r not in snap)), flush=True)
    hop_adj = {r: [(v, 1.0) for v, _ in lst] for r, lst in _old_adjacency(w).items()}
    want = {}
    for r in cities:
        hops = dijkstra(hop_adj, r)[0]
        for t, h in hops.items():
            if r < t and 1 <= h <= max_hops and r in snap and t in snap:
                want[(r, t)] = int(h)
    print("[express] %d pairs at 1-%d hops with both cities snapped" % (len(want), max_hops), flush=True)
    srcs = sorted({a for a, _ in want})
    found = {}
    t0 = time.time()
    for i in range(0, len(srcs), 16):
        batch = srcs[i:i + 16]
        dist, pred = cs_dijkstra(m, directed=False, indices=[snap[r][0] for r in batch],
                                 return_predecessors=True, limit=12.0)
        for bi, a in enumerate(batch):
            for (pa, pb), h in want.items():
                if pa != a:
                    continue
                tgt = snap[pb][0]
                if not np.isfinite(dist[bi, tgt]):
                    continue
                shares, total, powered, node = {}, 0.0, 0.0, tgt
                while node != snap[a][0] and node >= 0:
                    prv = int(pred[bi, node])
                    if prv < 0:
                        break
                    kmv, bnd, power = stretch[(prv, node)]
                    shares[bnd] = shares.get(bnd, 0.0) + kmv
                    total += kmv
                    powered += kmv * power
                    node = prv
                if total <= 0.0:
                    continue  # both cities on one node: no line measured, today's row stands
                access = (snap[a][1] + snap[pb][1]) * DETOUR_FALLBACK / 30.0  # to the line, town pace
                found[(pa, pb)] = {"hops": h, "hours": float(dist[bi, tgt]) + access, "km": total,
                                   "speed": {k: round(v / total, 3) for k, v in sorted(shares.items())} if total else {},
                                   "electrified": round(powered / total, 3)}
        print("[express] %d of %d sources routed, %.0f s" % (min(i + 16, len(srcs)), len(srcs), time.time() - t0),
              flush=True)
    # The chain each candidate must beat: today's edges, with the 1-hop rows replaced by their
    # time-routed version (so an express row is kept only for what topology costs, not path choice).
    adj = {r: [] for r in w.endowment}
    for a, b, km, kind in w.edges:
        f = found.get((a, b))
        h = (f["hours"] + RAIL_STOP_H) if f else w.edge_hours(a, b, km, kind, "rail", **kw)[0]
        if h is not None:
            adj[a].append((b, h))
            adj[b].append((a, h))
    express = []
    for (a, b), f in sorted(found.items()):
        if f["hops"] < 2:
            continue
        chain = dijkstra(adj, a)[0].get(b, math.inf)
        if f["hours"] + RAIL_STOP_H < (1.0 - EXPRESS_GAIN) * chain:
            express.append({"a": a, "b": b, "km": round(f["km"], 1), "speed": f["speed"],
                            "electrified": f["electrified"], "express": True,
                            "_hours": round(f["hours"] + RAIL_STOP_H, 2), "_chain": round(chain, 2),
                            "_hops": f["hops"]})
    # Prune: a row the others already imply (within EXPRESS_SLACK) carries nothing. Longest
    # first, so a three-hop row that is two two-hop rows end to end goes, and they stay.
    kept_n = len(express)
    for e in express:
        adj[e["a"]].append((e["b"], e["_hours"]))
        adj[e["b"]].append((e["a"], e["_hours"]))
    for e in sorted(express, key=lambda e: (-e["_hops"], -e["km"], e["a"], e["b"])):
        adj[e["a"]].remove((e["b"], e["_hours"]))
        adj[e["b"]].remove((e["a"], e["_hours"]))
        if dijkstra(adj, e["a"])[0].get(e["b"], math.inf) <= (1.0 + EXPRESS_SLACK) * e["_hours"]:
            e["_pruned"] = True
        else:
            adj[e["a"]].append((e["b"], e["_hours"]))
            adj[e["b"]].append((e["a"], e["_hours"]))
    express = [e for e in express if not e.get("_pruned")]
    print("pruned %d express rows the others imply within %d %%" % (kept_n - len(express), EXPRESS_SLACK * 100))
    return found, express, adj


def _ratio(after, real) -> float:
    """after / real, NaN where the pair has no route (Dijkstra's .get() gives None)."""
    return after / real if after else float("nan")


def cmd_express(w: World, args) -> int:
    """Finding 1's fix measured (express_rows). Prints the pairs table after, the express row
    count and the file size; --out writes the rows."""
    kw = _kw(args)
    found, express, adj = express_rows(w, Path(args.osm), args.hops, kw)
    one_hop = sum(1 for f in found.values() if f["hops"] == 1)
    faster = sum(1 for (a, b), f in found.items() if f["hops"] == 1 and (a, b) in w.rail_osm
                 and f["hours"] + RAIL_STOP_H < 0.9 * w.rail_hours(a, b)[0])
    print("\n1-hop rows time-routed: %d; of those with a shipped row, %d are >10 %% faster by time" % (one_hop, faster))
    by_hops = {h: sum(1 for e in express if e["_hops"] == h) for h in (2, 3, 4)}
    text = json.dumps([{k: v for k, v in e.items() if not k.startswith("_")} for e in express])
    print("express rows kept: %d (2 hops %d, 3 hops %d) of %d candidates; %.1f KB as rows" % (
        len(express), by_hops[2], by_hops[3], sum(1 for f in found.values() if f["hops"] >= 2), len(text) / 1e3))
    # The pairs table with both fixes (adj holds the time-routed rows and the kept express rows).
    print("\npair               real   before  after  after/real")
    for label, a, b, real in PAIRS:
        before = dijkstra(w.adjacency("rail", **kw)[0], a)[0].get(b)
        after = dijkstra(adj, a)[0].get(b)
        print("%-17s  %-5s  %-6s  %-5s  %5.2f" % (label, _hm(real), _hm(before), _hm(after), _ratio(after, real)))
    if args.out:
        Path(args.out).write_text(json.dumps({"express": express, "one_hop": {
            "%s-%s" % k: v for k, v in found.items() if v["hops"] == 1}}, indent=1), encoding="utf-8", newline="\n")
    return 0


def cmd_selftest(w: World, args) -> int:
    """The arithmetic the spec's numbers rest on, on made-up inputs."""
    adj = {"a": [("b", 1.0), ("c", 5.0)], "b": [("a", 1.0), ("c", 1.0)], "c": [("a", 5.0), ("b", 1.0)]}
    dist, prev = dijkstra(adj, "a")
    assert dist == {"a": 0.0, "b": 1.0, "c": 2.0} and path_to(prev, "a", "c") == ["a", "b", "c"]
    # 100 km, half at >= 250 and half unknown; the unknown half takes the profile (all 100-160).
    w.rail_osm[("ZZ1", "ZZ2")] = {"km": 100.0, "speed": {">=250": 0.5, "none": 0.5}}
    w.rail_ne[("ZZ1", "ZZ2")] = 100.0
    w.region_nation.update({"ZZ1": "ZZZ", "ZZ2": "ZZZ"})
    w._nation_profile["ZZZ"] = {"100-160": 1.0}
    h, rule = w.rail_hours("ZZ1", "ZZ2", stop_h=0.0)
    assert rule == "osm" and abs(h - (50.0 / 250.0 + 50.0 / 115.0)) < 1e-9, h
    # One line crossed by two segments 1 km apart (one site) and one 50 km on (a second site).
    a, b = (0.0, 0.0), (1.0, 0.0)  # ~111 km along the equator
    segs = [((0.10, -1), (0.10, 1)), ((0.109, -1), (0.109, 1)), ((0.60, -1), (0.60, 1)), ((2, -1), (2, 1))]
    assert _crossings(a, b, segs) == (3, 2), _crossings(a, b, segs)
    assert _classify(float("nan")) == "water" and _classify(1.9) == "plain" and _classify(12.0) == "mountain"
    assert _hm(2.5) == "2:30" and _hm(3.996) == "4:00"
    # cmd_express's ratio on a pair the rows leave unreachable: NaN, never a TypeError.
    assert math.isnan(_ratio(None, 2.0)) and _ratio(3.0, 2.0) == 1.5
    # The import's keep-faster rule, on an NE-only edge and an OSM-priced one: a slower re-route
    # never replaces what the edge had, a faster one does.
    w.region_nation.update({"ZZ3": "ZZZ", "ZZ4": "ZZZ"})
    w.rail_ne[("ZZ3", "ZZ4")] = 100.0
    fast = {"km": 100.0, "speed": {">=250": 1.0}, "electrified": 1.0}
    slow = {"km": 100.0, "speed": {"0-100": 1.0}, "electrified": 0.0}
    w.merge_rows({"one_hop": {"ZZ3-ZZ4": slow, "ZZ1-ZZ2": slow}, "express": []})
    assert ("ZZ3", "ZZ4") not in w.rail_osm and w.rail_osm[("ZZ1", "ZZ2")]["speed"] == {">=250": 0.5, "none": 0.5}
    w.merge_rows({"one_hop": {"ZZ3-ZZ4": fast}, "express": []})
    assert w.rail_osm[("ZZ3", "ZZ4")]["speed"] == {">=250": 1.0}
    print("selftest OK")
    return 0


def _kw(args):
    return {"road_kmh": args.road_kmh, "stop_h": args.stop_h, "endowment": args.endowment,
            "band_kmh": {k: v * args.rail_scale for k, v in RAIL_BAND_KMH.items()}}


def main(argv=None) -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("cmd")
    p.add_argument("out", nargs="?")
    p.add_argument("--road-kmh", type=float, default=ROAD_KMH)
    p.add_argument("--rail-scale", type=float, default=1.0, help="multiplies every band speed")
    p.add_argument("--stop-h", type=float, default=RAIL_STOP_H)
    p.add_argument("--endowment", action="store_true", help="road speed times the motorway endowment")
    p.add_argument("--h-per-day", type=float, default=TRAVEL_H_PER_DAY, help="hours of one travel day")
    p.add_argument("--hops", type=int, default=EXPRESS_HOPS, help="express candidates up to this many hops")
    p.add_argument("--rows", help="express OUT.json: price rail by the time-routed and express rows")
    p.add_argument("--osm", help="tools/osm_rail_extract.py's Europe output (rail_europe.geojson)")
    p.add_argument("--etopo", default=str(ROOT / "sources/etopo"), help="the ground generator's NetCDF cache")
    args = p.parse_args(argv)
    t0 = time.time()
    print("[probe] loading data ...", flush=True)
    w = World()
    if args.rows:
        w.use_rows(args.rows)
    print("[probe] loaded in %.1f s" % (time.time() - t0), flush=True)
    cmds = {"pairs": cmd_pairs, "edges": cmd_edges, "decay": cmd_decay, "graph": cmd_graph,
            "relief": cmd_relief, "elevation": cmd_elevation, "rivers": cmd_rivers, "diary": cmd_diary,
            "selftest": cmd_selftest, "express": cmd_express, "index": cmd_index}
    if args.cmd not in cmds:
        p.error("unknown command " + args.cmd)
    return cmds[args.cmd](w, args)


if __name__ == "__main__":
    sys.exit(main())
