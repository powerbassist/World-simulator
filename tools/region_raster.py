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

Sea is not told apart from land of no simulated nation by the polygons: the elevation grid says
water (tools/ground_generate.py --elevation, 65535). It decides one thing here, the FRINGE: a
cell centre can fall on land (the DEM's coast) outside every region ring (the simplified NUTS
coast), so a coastal city or a harbour mole reads no region. A blob of such land cells (4-connected)
that touches a region cell (8 neighbours) and holds at most FRINGE_MAX cells takes, cell by cell,
the nearest of the regions it touches, the distance WALKED over the blob's own land (walk_land):
never across a strait, a fjord or the bay a blob wraps, and never a region the blob does not
touch. At a tie, the region first in sorted order, as the polygons' own overlap is settled: the
rule is written here rather than left to a library's scan order. A larger blob, or one touching
no region, stays 0: it is land of a nation the game does not simulate (Morocco around Ceuta and
Melilla, Russia, Belarus), and a line must not cross it. Measured on the 2026-12 bake: 11,313
touching blobs of at most 50 cells (32,357 cells); the largest touching blobs are 3.1M (the
mainland outside the 41), 7,908, then 1,201, 931, 850 cells, so 50 is far from them.

The size cut does not know a nation: a microstate the game does not simulate, small enough and
beside a region, is absorbed by it. Measured: Monaco (1 cell, FRL), San Marino (24, ITH5) and
Gibraltar (3, ES61) take the region around them; the Vatican is already ITI4 by the polygons;
Liechtenstein (63) and Andorra (192) stay 0. Accepted: a line through San Marino is a line
through Italy at this grid's scale, and none of them is a place the game names.

The fringe DEPENDS ON elevation_1m (its water): a re-bake of that grid can move the fringe, so
re-bake this one after it and re-pin tests/test_region_raster.gd (its checksums, FRINGE_FILLED).

The PNG is 8-bit grey + alpha, grey the LOW byte and alpha the high, so its decoded bytes are
the little-endian uint16 grid: Godot cuts a 16-bit PNG to 8 bits.
"""
from __future__ import annotations

import argparse
import heapq
import io
import json
import sys

import numpy as np
from PIL import Image

from grid_rule import WATER, as_ring, polygon_window
from ground_generate import GEO, OUT_ELEVATION, ROOT, derive_extent

PPD = 60
OUT = ROOT / "data" / "network" / "regions_1m.png"
FRINGE_MAX = 50  # cells; see the module docstring for the measured blob sizes it sits below
# The walk's steps: the 5-7 chamfer, near enough to 1 : sqrt(2) and exact in integers, so a tie
# between two regions is a real tie and the sorted-order rule settles it, not a rounding.
STEPS = [(dj, di, 7 if dj and di else 5) for dj in (-1, 0, 1) for di in (-1, 0, 1) if dj or di]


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


def rasterise(regions: dict, meta: dict) -> tuple[list, np.ndarray]:
    lons = meta["lon0"] + np.arange(meta["w"]) * meta["step"]
    lats = meta["lat0"] + np.arange(meta["h"]) * meta["step"]
    grid = np.zeros((meta["h"], meta["w"]), dtype="<u2")
    ids = sorted(regions)
    for k, rid in enumerate(ids, 1):
        for poly in regions[rid]:
            found = polygon_window(poly, lons, lats)
            if not found:
                continue
            window, inside = grid[found[0]], found[1]
            window[inside & (window == 0)] = k  # ids are walked sorted: the first keeps the cell
    return ids, grid


def fill_fringe(grid: np.ndarray, wet: np.ndarray, max_cells: int = FRINGE_MAX) -> int:
    """Give each small land blob of no region beside a region the nearest region it touches,
    walked over its own land; in place. Returns the cells filled."""
    from scipy import ndimage  # here: only the fringe needs scipy, and CI's checks job alone has it

    regioned = grid != 0
    bare = ~regioned & ~wet
    labels, n = ndimage.label(bare)  # 4-connected: a diagonal step between two blobs keeps them two
    if n == 0:
        return 0
    sizes = np.bincount(labels.ravel(), minlength=n + 1)
    near = ndimage.binary_dilation(regioned, structure=np.ones((3, 3), bool))
    touching = np.zeros(n + 1, bool)
    touching[np.unique(labels[near & bare])] = True
    keep = touching & (sizes <= max_cells)
    keep[0] = False
    labels[~keep[labels]] = 0
    return walk_land(grid, labels)


def walk_land(grid: np.ndarray, labels: np.ndarray) -> int:
    """Dijkstra from the region cells beside each blob (labels > 0) into it, stepping to the 8
    neighbours that are cells of the SAME blob (STEPS' costs): a cell takes the region of the
    least (distance, region index). Only a region touching the blob can start a walk into it, and
    the walk never leaves the blob's land. Writes the regions into grid; returns the cells."""
    h, w = grid.shape
    jj, ii = np.nonzero(labels)
    heap: list = []
    for j, i in zip(jj.tolist(), ii.tolist()):
        for dj, di, cost in STEPS:
            y, x = j + dj, i + di
            if 0 <= y < h and 0 <= x < w and grid[y, x]:
                heap.append((cost, int(grid[y, x]), j, i))
    heapq.heapify(heap)
    got: dict = {}
    while heap:
        d, region, j, i = heapq.heappop(heap)
        if (j, i) in got:
            continue
        got[(j, i)] = region
        blob = labels[j, i]
        for dj, di, cost in STEPS:
            y, x = j + dj, i + di
            if 0 <= y < h and 0 <= x < w and labels[y, x] == blob and (y, x) not in got:
                heapq.heappush(heap, (d + cost, region, y, x))
    if len(got) != len(jj):
        sys.exit("%d fringe cells were never reached from a region" % (len(jj) - len(got)))
    for (j, i), region in got.items():
        grid[j, i] = region
    return len(got)


def load_wet(meta: dict) -> np.ndarray:
    """The elevation grid's water cells; the two grids are one grid or nothing is baked."""
    side = json.loads(OUT_ELEVATION.with_suffix(".json").read_text(encoding="utf-8"))
    for k in ("w", "h", "lon0", "lat0", "step"):
        if abs(side[k] - meta[k]) > 1e-9:
            sys.exit("elevation_1m and the region grid disagree on %s: %s vs %s" % (k, side[k], meta[k]))
    with Image.open(OUT_ELEVATION) as img:
        img.load()
        if img.mode != "LA" or img.size != (meta["w"], meta["h"]):
            sys.exit("elevation_1m.png is %s %s" % (img.mode, img.size))
        return np.frombuffer(img.tobytes(), "<u2").reshape(meta["h"], meta["w"]) == WATER


def encode(grid) -> bytes:
    buf = io.BytesIO()
    pairs = np.frombuffer(grid.tobytes(), np.uint8).reshape(grid.shape + (2,))
    Image.fromarray(pairs).save(buf, "PNG", compress_level=9)
    return buf.getvalue()


def build() -> tuple[dict, np.ndarray]:
    meta = grid_meta(derive_extent())
    ids, grid = rasterise(load_regions(), meta)
    filled = fill_fringe(grid, load_wet(meta))
    meta["region_ids"] = ids
    meta["fringe_filled"] = filled
    return meta, grid


def bake() -> None:
    meta, grid = build()
    OUT.write_bytes(encode(grid))
    OUT.with_suffix(".json").write_text(json.dumps(meta, indent=2) + "\n", encoding="utf-8", newline="\n")
    cells = np.bincount(grid.ravel(), minlength=len(meta["region_ids"]) + 1)
    empty = [rid for k, rid in enumerate(meta["region_ids"], 1) if cells[k] == 0]
    print("%d x %d, %d regions, %.1f %% of cells in one (%d fringe cells filled), %d bytes -> %s" % (
        meta["w"], meta["h"], len(meta["region_ids"]), 100.0 * (grid != 0).mean(), meta["fringe_filled"],
        OUT.stat().st_size, OUT))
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
    # The fringe, limit 5. W water, . land of no region, digits regions; row 0 southmost.
    #   1 1 . . 2 2      the 5-cell blob touches both: each cell the nearer region
    #   1 . . . 2 2
    #   W W W W W W
    #   . . W . . .      two blobs touching no region: stay 0
    #   W W W W W W
    #   1 . . . . . .    6 cells > 5: stays 0 (the row is 7 wide, the grid padded with water)
    W, L = -1, 0
    rows = [
        [1, 1, L, L, 2, 2, W],
        [1, L, L, L, 2, 2, W],
        [W, W, W, W, W, W, W],
        [L, L, W, L, L, L, W],
        [W, W, W, W, W, W, W],
        [1, L, L, L, L, L, L],
    ]
    raw = np.array(rows)
    wet = raw == W
    fringe = np.where(wet, 0, raw).astype("<u2")
    assert fill_fringe(fringe, wet, 5) == 5
    assert fringe.tolist() == [
        [1, 1, 1, 2, 2, 2, 0],
        [1, 1, 1, 2, 2, 2, 0],
        [0, 0, 0, 0, 0, 0, 0],
        [0, 0, 0, 0, 0, 0, 0],
        [0, 0, 0, 0, 0, 0, 0],
        [1, 0, 0, 0, 0, 0, 0],
    ], fringe.tolist()
    corner = np.array([[3, 0], [0, 0]], dtype="<u2")  # a blob touching a region at a corner alone is beside it
    assert fill_fringe(corner, np.array([[False, True], [True, False]]), 5) == 1 and corner.tolist() == [[3, 0], [0, 3]]
    tie = np.array([[2, 0, 1]], dtype="<u2")  # equally near two regions: the first in sorted order
    assert fill_fringe(tie, np.zeros((1, 3), bool), 5) == 1 and tie.tolist() == [[2, 1, 1]], tie.tolist()
    tie = np.array([[1, 0, 2]], dtype="<u2")  # either side: the rule, not the scan order
    assert fill_fringe(tie, np.zeros((1, 3), bool), 5) == 1 and tie.tolist() == [[1, 1, 2]], tie.tolist()
    # A strait: region 2 sits two cells away across the water, region 1 touches the blob on its
    # own shore four cells off. The blob's land reaches 1 alone, so every cell takes 1.
    strait = np.array([[1, 0, 0, 0, 0], [0, 0, 0, 0, 0], [2, 2, 2, 2, 2]], dtype="<u2")
    sea = np.array([[False] * 5, [True] * 5, [False] * 5])
    assert fill_fringe(strait, sea, 5) == 4 and strait.tolist()[0] == [1, 1, 1, 1, 1], strait.tolist()
    # Two regions touch one blob that wraps a bay; distance is walked over the blob's land, not
    # drawn across the bay: the corner cell (row 0, col 3) is nearer region 2 as the crow flies
    # (d2 8 vs 9), nearer region 1 along the land (15 vs 17).
    bay = np.array([[1, 0, 0, 0], [0, 0, 0, 0], [0, 2, 0, 0]], dtype="<u2")
    wet = np.array([[False, False, False, False], [True, True, True, False], [True, False, False, False]])
    assert fill_fringe(bay, wet, 6) == 6 and bay.tolist() == [[1, 1, 1, 1], [0, 0, 0, 2], [0, 2, 2, 2]], bay.tolist()
    lake = np.array([[1, 1], [1, 0]], dtype="<u2")  # a wet cell inside a region keeps its region
    assert fill_fringe(lake, np.array([[True, False], [False, True]]), 5) == 0 and lake.tolist() == [[1, 1], [1, 0]]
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
