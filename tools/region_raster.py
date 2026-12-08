#!/usr/bin/env python3
"""The region of every cell of the 1' grid -- V5.4d. Dev-only, never ships.

    python tools/region_raster.py              # bake data/network/regions_1m.*
    python tools/region_raster.py --check      # the files agree with data/geo/ (CI)
    python tools/region_raster.py --selftest   # no data: the rule and the encoding (CI)

The elevation grid's own grid (tools/ground_generate.py --elevation): same size, first cell
centre and step, row 0 southmost. A cell's value is 0 for no region, else the 1-based index
into the sidecar's region_ids. The rule is src/core/region.gd's region_at_lonlat at the cell
CENTRE: inside a polygon's outer ring and none of its holes, the first id in sorted order
winning, vertices at the 32 bits Godot's PackedVector2Array holds them at.

Sea is not told apart from land of no simulated nation here: the elevation grid says water.

The PNG is 8-bit grey + alpha, grey the LOW byte and alpha the high, so its decoded bytes are
the little-endian uint16 grid: Godot cuts a 16-bit PNG to 8 bits.
"""
from __future__ import annotations

import argparse
import io
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

from ground_generate import GEO, ROOT, derive_extent

PPD = 60
OUT = ROOT / "data" / "network" / "regions_1m.png"


def grid_meta(extent) -> dict:
    lon_min, lon_max, lat_min, lat_max = extent
    return {
        "w": int(round((lon_max - lon_min) * PPD)),
        "h": int(round((lat_max - lat_min) * PPD)),
        "lon0": lon_min + 0.5 / PPD, "lat0": lat_min + 0.5 / PPD,
        "step": 1.0 / PPD,
    }


def load_regions() -> dict:
    """id -> [polygon -> [ring as an Nx2 float64 array]], outer ring first, holes after."""
    out: dict = {}
    for feat in json.loads((GEO / "regions.geojson").read_text(encoding="utf-8"))["features"]:
        rid, geom = feat["properties"]["id"], feat["geometry"]
        if rid in out or geom["type"] not in ("Polygon", "MultiPolygon"):
            sys.exit("regions.geojson: %s is repeated or is a %s" % (rid, geom["type"]))
        polys = geom["coordinates"] if geom["type"] == "MultiPolygon" else [geom["coordinates"]]
        out[rid] = [[as_ring(r) for r in poly] for poly in polys]
    return out


def as_ring(points) -> np.ndarray:
    return np.asarray(points, dtype=np.float64).reshape(-1, 2).astype(np.float32).astype(np.float64)


def ring_mask(ring, lons, lats) -> np.ndarray:
    """Region._in_ring at every (lat, lon) of the two axes: odd-even, ray to the east."""
    out = np.zeros((len(lats), len(lons)), dtype=bool)
    if len(ring) < 3:
        return out
    xi, yi = ring[:, 0], ring[:, 1]
    xj, yj = np.roll(xi, 1), np.roll(yi, 1)
    for row, lat in enumerate(lats):
        c = (yi > lat) != (yj > lat)
        if not c.any():
            continue
        cross = np.sort((xj[c] - xi[c]) * (lat - yi[c]) / (yj[c] - yi[c]) + xi[c])
        # crossings with lon < cross, odd means inside
        out[row] = (len(cross) - np.searchsorted(cross, lons, side="right")) % 2 == 1
    return out


def rasterise(regions: dict, meta: dict) -> tuple[list, np.ndarray]:
    lons = meta["lon0"] + np.arange(meta["w"]) * meta["step"]
    lats = meta["lat0"] + np.arange(meta["h"]) * meta["step"]
    grid = np.zeros((meta["h"], meta["w"]), dtype="<u2")
    ids = sorted(regions)
    for k, rid in enumerate(ids, 1):
        for poly in regions[rid]:
            if not poly or len(poly[0]) < 3:
                continue
            (x0, y0), (x1, y1) = poly[0].min(axis=0), poly[0].max(axis=0)
            i0, i1 = np.searchsorted(lons, x0, "left"), np.searchsorted(lons, x1, "right")
            j0, j1 = np.searchsorted(lats, y0, "left"), np.searchsorted(lats, y1, "right")
            inside = ring_mask(poly[0], lons[i0:i1], lats[j0:j1])
            for hole in poly[1:]:
                inside &= ~ring_mask(hole, lons[i0:i1], lats[j0:j1])
            window = grid[j0:j1, i0:i1]
            window[inside & (window == 0)] = k  # ids are walked sorted: the first keeps the cell
    return ids, grid


def encode(grid) -> bytes:
    buf = io.BytesIO()
    pairs = np.frombuffer(grid.tobytes(), np.uint8).reshape(grid.shape + (2,))
    Image.fromarray(pairs).save(buf, "PNG", compress_level=9)
    return buf.getvalue()


def build() -> tuple[dict, np.ndarray]:
    meta = grid_meta(derive_extent())
    ids, grid = rasterise(load_regions(), meta)
    meta["region_ids"] = ids
    return meta, grid


def bake() -> None:
    meta, grid = build()
    OUT.write_bytes(encode(grid))
    OUT.with_suffix(".json").write_text(json.dumps(meta, indent=2) + "\n", encoding="utf-8", newline="\n")
    cells = np.bincount(grid.ravel(), minlength=len(meta["region_ids"]) + 1)
    empty = [rid for k, rid in enumerate(meta["region_ids"], 1) if cells[k] == 0]
    print("%d x %d, %d regions, %.1f %% of cells in one, %d bytes -> %s" % (
        meta["w"], meta["h"], len(meta["region_ids"]), 100.0 * (grid != 0).mean(), OUT.stat().st_size, OUT))
    print("regions holding no cell centre: %s" % (", ".join(empty) or "none"))


def check() -> int:
    """The decoded grid, not the file's bytes: another zlib may pack the same grid differently."""
    meta, grid = build()
    try:
        side = json.loads(OUT.with_suffix(".json").read_text(encoding="utf-8"))
        with Image.open(OUT) as img:
            img.load()
            same = img.mode == "LA" and img.size == (meta["w"], meta["h"]) and img.tobytes() == grid.tobytes()
    except (OSError, ValueError, SyntaxError) as err:
        print("region raster did not read:", err)
        return 1
    if side != meta or not same:
        print("region raster out of step with data/geo/ -- run: python tools/region_raster.py")
        return 1
    return 0


def selftest() -> int:
    def box(x0, y0, x1, y1):
        return as_ring([[x0, y0], [x1, y0], [x1, y1], [x0, y1], [x0, y0]])

    # "a" with a hole that "b" fills; "c" overlaps "a" and loses the shared cells to it.
    regions = {
        "c": [[box(3, 0, 6, 2)]],
        "a": [[box(0, 0, 4, 4), box(1, 1, 3, 3)]],
        "b": [[box(1, 1, 2, 3)]],
    }
    ids, grid = rasterise(regions, {"w": 6, "h": 4, "lon0": 0.5, "lat0": 0.5, "step": 1.0})
    assert ids == ["a", "b", "c"], ids
    assert grid.tolist() == [  # row 0 southmost
        [1, 1, 1, 1, 3, 3],
        [1, 2, 0, 1, 3, 3],
        [1, 2, 0, 1, 0, 0],
        [1, 1, 1, 1, 0, 0],
    ], grid.tolist()
    wide = np.array([[0, 1, 255], [256, 277, 65535]], dtype="<u2")
    with Image.open(io.BytesIO(encode(wide))) as img:
        assert img.mode == "LA" and img.size == (3, 2) and img.tobytes() == wide.tobytes(), img.mode
    print("selftest ok")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--selftest", action="store_true")
    args = ap.parse_args()
    if args.selftest:
        return selftest()
    if args.check:
        return check()
    bake()
    return 0


if __name__ == "__main__":
    sys.exit(main())
