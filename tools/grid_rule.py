"""The rules the 1' grids are baked by (V5.4d), shared by tools/ground_generate.py (elevation),
tools/region_raster.py and tools/network_time_probe.py. numpy alone; reads data/, writes nothing.

Everything is asked at the cell CENTRE, by src/core/region.gd's cast: odd-even, inside a
polygon's outer ring and none of its holes, vertices at the 32 bits PackedVector2Array holds.
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
WATER = 65535


def as_ring(points) -> np.ndarray:
    return np.asarray(points, dtype=np.float64).reshape(len(points), -1)[:, :2].astype(np.float32).astype(np.float64)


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


def polygon_window(poly, lons, lats):
    """((rows, columns), mask) of one polygon (outer ring, then holes) over the cells its
    outer ring's box reaches; None for a polygon with no ring."""
    if not poly or len(poly[0]) < 3:
        return None
    (x0, y0), (x1, y1) = poly[0].min(axis=0), poly[0].max(axis=0)
    i = slice(np.searchsorted(lons, x0, "left"), np.searchsorted(lons, x1, "right"))
    j = slice(np.searchsorted(lats, y0, "left"), np.searchsorted(lats, y1, "right"))
    inside = ring_mask(poly[0], lons[i], lats[j])
    for hole in poly[1:]:
        inside &= ~ring_mask(hole, lons[i], lats[j])
    return (j, i), inside


def union_mask(polygons, lons, lats) -> np.ndarray:
    out = np.zeros((len(lats), len(lons)), dtype=bool)
    for poly in polygons:
        window = polygon_window(poly, lons, lats)
        if window:
            out[window[0]] |= window[1]
    return out


def _polygons(path: Path):
    for feat in json.loads(path.read_text(encoding="utf-8"))["features"]:
        geom = feat["geometry"]
        yield from geom["coordinates"] if geom["type"] == "MultiPolygon" else [geom["coordinates"]]


def land_and_lakes(root: Path = ROOT) -> tuple[list, list]:
    """The game's land (the outer rings the ground's coast is drawn from) and the lakes the map
    draws (src/ui/map_net.gd's lake layer, islands kept as holes)."""
    land = [[as_ring(poly[0])] for name in ("world.geojson", "europe.geojson", "regions.geojson")
            for poly in _polygons(root / "data" / "geo" / name) if poly]
    lakes = [[as_ring(r) for r in poly] for poly in _polygons(root / "data" / "network" / "lakes_ne.geojson")]
    return land, lakes


def quantise_elevation(z, wet):
    """Metres -> the grid's uint16: round(z / 10) + 100 (10 m steps from -1000 m), WATER where wet."""
    q = np.clip(np.round(z / 10.0) + 100, 0, 65534)
    return np.where(wet, WATER, q).astype("<u2")


def water(z, land, lake):
    """The water a route is priced on is the water the map draws: the sea (below -5 m AND outside
    the land rings, so a polder or the Caspian lowland stays land) and the drawn lakes."""
    return lake | ((z < -5.0) & ~land)
