"""OpenStreetMap railway lines out of a Geofabrik country extract (V5.4a, docs/network-data-gate.md).

Dev only, never shipped. It needs pyosmium (`pip install osmium==4.3.2`, BSD-2-Clause), which
installs to the user site, so run it with `-E -P` rather than `-I`; the script and the
working directory both sit outside the download folder.

    python -E -P tools/osm_rail_extract.py france-latest.osm.pbf OUT.geojson [--json STATS.json]

It keeps `railway=rail` ways. OUT holds the ones with no `service` tag (the running lines:
sidings, yards, spurs and crossovers carry one), which is what Natural Earth and EuroGlobalMap
draw, so `network_gate_probe.py route` and `inventory` compare like with like. STATS counts
both sets in km, with the attributes no public-domain source has: maxspeed, electrified,
usage, highspeed. Its output is ODbL (V5.4 licence rule L2): never merge it with another
source's file.

Two passes, so no location index over every node of a 5 GB file is needed: the first collects
the rail ways and tracks their node ids, the second reads only those nodes.
"""
import argparse
import json
import math
import re
from collections import Counter

KEEP = ("usage", "service", "electrified", "voltage", "maxspeed", "highspeed")
SPEED_BANDS = (100, 160, 200, 250)  # km/h; 250 is the usual high-speed threshold
ELECTRIFIED = ("contact_line", "rail", "yes", "contact_line;rail", "4th_rail")  # the `electrified` tags read as under power


def km(a, b):
    la1, la2 = math.radians(a[1]), math.radians(b[1])
    h = math.sin((la2 - la1) / 2) ** 2 + math.cos(la1) * math.cos(la2) * math.sin(math.radians(b[0] - a[0]) / 2) ** 2
    return 2 * 6371.0088 * math.asin(math.sqrt(h))


def speed(text):
    """maxspeed as km/h, or None: '160', '160 km/h', '100 mph'; a list like '160;100' takes the first."""
    m = re.match(r"\s*(\d+(?:\.\d+)?)\s*(mph)?", text or "")
    if not m:
        return None
    v = float(m.group(1))
    return v * 1.609344 if m.group(2) else v


def band(v):
    if v is None:
        return "none"
    lo = 0
    for hi in SPEED_BANDS:
        if v < hi:
            return "%d-%d" % (lo, hi)
        lo = hi
    return ">=%d" % SPEED_BANDS[-1]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("pbf")
    ap.add_argument("out")
    ap.add_argument("--json")
    a = ap.parse_args()
    # Imported here so the speed bands below load on a machine without pyosmium.
    import osmium
    import osmium.filter

    ways, tracker = [], osmium.IdTracker()
    for w in osmium.FileProcessor(a.pbf, osmium.osm.WAY).with_filter(osmium.filter.TagFilter(("railway", "rail"))):
        ways.append(([n.ref for n in w.nodes], {k: w.tags[k] for k in KEEP if k in w.tags}))
        tracker.add_references(w)
    loc = {}
    for n in osmium.FileProcessor(a.pbf, osmium.osm.NODE).with_filter(tracker.id_filter()):
        if n.location.valid():
            loc[n.id] = (round(n.location.lon, 5), round(n.location.lat, 5))

    stats = {k: Counter() for k in ("km", "usage", "electrified", "speed", "highspeed", "has")}
    cut = 0
    with open(a.out, "w", encoding="utf-8", newline="\n") as f:
        f.write('{"type":"FeatureCollection","features":[\n')
        first = True
        for refs, tags in ways:
            # shortcut: a way leaving the extract loses its outside nodes; the inside run is kept whole
            # only if no node is missing, else split at the gap. Fine for country totals.
            runs, cur = [], []
            for r in refs:
                if r in loc:
                    cur.append(loc[r])
                else:
                    cut += 1
                    if len(cur) > 1:
                        runs.append(cur)
                    cur = []
            if len(cur) > 1:
                runs.append(cur)
            length = sum(km(p, q) for run in runs for p, q in zip(run, run[1:]))
            main_line = "service" not in tags
            kind = "main" if main_line else "service"
            stats["km"][kind] += length
            if main_line:
                stats["usage"][tags.get("usage", "none")] += length
                stats["electrified"][tags.get("electrified", "none")] += length
                stats["speed"][band(speed(tags.get("maxspeed")))] += length
                stats["highspeed"][tags.get("highspeed", "none")] += length
                for k in ("maxspeed", "electrified", "usage"):
                    stats["has"][k] += length if k in tags else 0
                for run in runs:
                    f.write(("" if first else ",\n") + json.dumps(
                        {"type": "Feature", "properties": tags,
                         "geometry": {"type": "LineString", "coordinates": run}}, separators=(",", ":")))
                    first = False
        f.write("\n]}\n")

    out = {"pbf": a.pbf, "ways": len(ways), "nodes": len(loc), "missing_node_refs": cut,
           **{k: {kk: round(vv, 1) for kk, vv in v.most_common()} for k, v in stats.items()}}
    print(json.dumps(out, indent=1))
    if a.json:
        with open(a.json, "w", encoding="utf-8", newline="\n") as f:
            json.dump(out, f, indent=1)


def selftest():
    assert speed("160") == 160 and speed("160 km/h") == 160 and round(speed("100 mph")) == 161
    assert speed("signals") is None and speed("160;100") == 160
    assert band(None) == "none" and band(99) == "0-100" and band(160) == "160-200" and band(320) == ">=250"
    assert abs(km((2.35, 48.85), (1.91, 47.90)) - 111) < 2


if __name__ == "__main__":
    import sys
    if sys.argv[1:] == ["selftest"]:
        selftest()
        print("selftest ok")
    else:
        main()
