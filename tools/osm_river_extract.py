"""OpenStreetMap river-surface polygons out of the Geofabrik Europe extract (V5.4b rivers to scale,
docs/design/v5.4b-legend-c.md 5).

Dev only, never shipped. It needs pyosmium (`pip install osmium==4.3.2`, BSD-2-Clause), which
installs to the user site, so run it with `-E -P` rather than `-I`, as osm_rail_extract.py.

    python -E -P tools/osm_river_extract.py europe-latest.osm.pbf OUT.geojson

It keeps `natural=water` + `water=river` and the older `waterway=riverbank`, closed ways and
multipolygons. The matching ways and relations go to a small reference-complete file beside OUT,
and pyosmium assembles the rings from that, so no location index over the whole extract is
needed. A polygon with less than MIN_AREA_M2 of water cannot be as wide as the narrowest the map
draws, so it is dropped here. OUT is ODbL (licence rule L2): never merge it with another
source's file.
"""
import argparse
import json
import math
import os

MIN_AREA_M2 = 217.0 * 217.0  # the narrowest width ever filled: river_polygons.MIN_WIDTH_M, held by its selftest
M_PER_DEG = 111195.0


def is_bank(tags):
    return (tags.get("natural") == "water" and tags.get("water") == "river") or tags.get("waterway") == "riverbank"


def area_m2(ring):
    if len(ring) < 4:
        return 0.0
    k = math.cos(math.radians(ring[0][1]))
    return abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(ring, ring[1:]))) * k * M_PER_DEG * M_PER_DEG / 2


def points(nodes):
    return [[round(n.lon, 6), round(n.lat, 6)] for n in nodes]


def main():
    import osmium

    ap = argparse.ArgumentParser()
    ap.add_argument("pbf")
    ap.add_argument("out")
    args = ap.parse_args()
    with osmium.io.Reader(args.pbf, osmium.osm.NOTHING) as reader:
        stamp = reader.header().get("osmosis_replication_timestamp")
    small = args.out + ".osm.pbf"

    try:
        kinds = osmium.osm.WAY | osmium.osm.RELATION
        matches = osmium.FileProcessor(args.pbf, kinds).with_filter(osmium.filter.KeyFilter("natural", "waterway"))
        taken = 0
        with osmium.BackReferenceWriter(small, ref_src=args.pbf, overwrite=True) as writer:
            for obj in matches:
                if is_bank(obj.tags) and (obj.is_way() or obj.tags.get("type") == "multipolygon"):
                    writer.add(obj)
                    taken += 1
        print("bank ways and relations:", taken, flush=True)

        polygons = 0
        with open(args.out, "w", encoding="utf-8", newline="") as f:
            f.write('{"type":"FeatureCollection","replication":%s,"features":[' % json.dumps(stamp))
            for obj in osmium.FileProcessor(small).with_areas():
                if not (obj.is_area() and is_bank(obj.tags)):
                    continue
                oid = "%s%d" % ("w" if obj.from_way() else "r", obj.orig_id())
                for outer in obj.outer_rings():
                    shell = points(outer)
                    holes = [points(inner) for inner in obj.inner_rings(outer)]
                    if area_m2(shell) - sum(area_m2(h) for h in holes) < MIN_AREA_M2:
                        continue
                    f.write("%s\n%s" % ("," if polygons else "", json.dumps(
                        {"type": "Feature", "properties": {"id": oid, "name": obj.tags.get("name", "")},
                         "geometry": {"type": "Polygon", "coordinates": [shell] + holes}}, separators=(",", ":"))))
                    polygons += 1
            f.write("\n]}\n")
        print("polygons kept: %d, replication %s" % (polygons, stamp))
    finally:
        if os.path.exists(small):
            os.remove(small)


if __name__ == "__main__":
    main()
