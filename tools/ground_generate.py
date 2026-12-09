#!/usr/bin/env python3
"""The ground at depth -- V4.10a. Dev-only, never ships, never in the gate.

    python tools/ground_generate.py --download     # once: fetch the DEM into sources/
    python tools/ground_generate.py                # bake assets/map/ground_europe.*
    python tools/ground_generate.py --check        # sidecar and image agree with the geometry

    python tools/ground_generate.py --download15   # once: the 35 NCEI 15 s tiles into sources/etopo15/
    python tools/ground_generate.py --pyramid      # bake the 128 and 240 px/deg tile levels (V5.4b)
    python tools/ground_generate.py --selftest     # no data: tiles equal the one-image bake (CI)

    python tools/ground_generate.py --elevation    # bake the 1' elevation grid (V5.4d)

Bakes ONE plate-carree texture the map draws at depth in place of the satellite:
land is a paper tone times a multiply hillshade, sea is the map's own flat sea
lightened over the shelves, and alpha feathers to 0 at the extent's edge so the
satellite shows through past it without a seam. Writes the image and a sidecar
JSON with its lon/lat bounds; src/ui/map_ground.gd reads both, and nothing
authors the bounds a second time.

Why baked colour and not channels: without a shader (V4.10c is the first), a
draw's modulate colour cannot tell land from sea inside one texture, so the
palette lives here and re-tuning it means re-running this script -- seconds,
against the cached DEM.

Why the coast comes from data/geo/ and not from the DEM: the land mask is
rasterised from the same rings map_view strokes (outer rings only, the
`_outer_ring()` rule), so the paper coast and the stroked coast agree by
construction -- and the Dutch polders, below sea level in any DEM, stay land.
The DEM only shades.

Source: NOAA NCEI ETOPO 2022, 60 arc-second, ice surface -- a US federal work,
public domain; provenance in docs/data-sources.md. Fetched ONCE through NOAA's
ERDDAP griddap subset into the gitignored sources/etopo/ (the tier doc refuses a
streamed tile source by name; this is a one-time download, not a stream).

Dependencies beyond the gate's plain python: numpy, scipy (NetCDF-3 reading and
resampling), Pillow (polygon raster, WebP). This script is run by hand when the
asset is re-baked and by nothing else.
"""
from __future__ import annotations

import argparse
import hashlib
import io
import json
import math
import sys
import time
import urllib.parse
import urllib.request
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy.io import netcdf_file
from scipy.ndimage import binary_opening, map_coordinates

from grid_rule import WATER, as_ring, land_and_lakes, quantise_elevation, union_mask, water

ROOT = Path(__file__).resolve().parent.parent
GEO = ROOT / "data" / "geo"
CACHE = ROOT / "sources" / "etopo"
OUT_IMAGE = ROOT / "assets" / "map" / "ground_europe.webp"
OUT_SIDECAR = ROOT / "assets" / "map" / "ground_europe.json"

ERDDAP = "https://oceanwatch.pifsc.noaa.gov/erddap/griddap/ETOPO_2022_v1_60s.nc"
SOURCE_NAME = "ETOPO 2022 v1 60s surface"

# The extent is the bbox of every roster ring (europe.geojson: the 41 simulated
# nations) grown by this margin and snapped OUT to whole degrees. The margin does
# NOT keep the feather off-screen: a 1920 px map spans 64 deg at zoom 2.5 and
# 20 deg at max zoom, so framing an edge nation (Iceland, eastern Turkey, Ukraine,
# Cyprus, the North Cape) shows the paper fading into the photograph inside the
# frame. Hiding it at zoom 2.5 would take ~32 deg of margin -- an asset several
# times this size for a fade the V4.10a review judged honest. Six degrees keeps
# every roster coast on opaque paper with the 3 deg fade beyond it.
EXTENT_MARGIN_DEG = 6.0

# Alpha ramps 255 -> 0 across the last FEATHER_DEG inside each edge. Wide enough
# that the hand-off from paper to photograph reads as a fade, not a line, at max
# zoom (3 deg = 288 px at 96 px/deg); narrow enough to stay inside the margin.
FEATHER_DEG = 3.0

# Output density. 60 is the DEM's native grid (one sample per arc-minute), so at
# the default every output pixel centre IS a DEM cell centre and the resample is
# an identity. At MAX_ZOOM (8 x BASE_SCALE 12 = 96 screen px/deg) that is a 1.6x
# upscale -- soft, not blocky, for a hillshade. The plan's fallback (45) applies
# if the asset breaks 6 MB or 300 ms decode.
DEFAULT_PX_PER_DEG = 60

# Land mask supersampling: polygons rasterised at 4x and box-filtered down, so the
# coast is anti-aliased rather than stair-stepped at 1.6x upscale.
MASK_SUPERSAMPLE = 4

# The three vintages do not tile: world.geojson's 1:110m outlines and the roster's
# 1:50m / 1:10m rings leave thin gaps along every shared land border (Russia's
# with Finland, Belarus, Ukraine), and over paper a gap reads as a sea-coloured
# crack -- over the photograph it never showed. A crack is "sea" narrower than
# this radius that the DEM says is LAND (z > 0); it is filled. Real narrow water
# -- the Bosporus, the Sound, a fjord -- is below sea level in the DEM and stays
# sea, so the fill cannot close a strait. 4 px = ~7 km at 60 px/deg, wider than
# the widest crack measured on the preview.
SLIVER_RADIUS_PX = 4

# Hillshade: Horn's method, the cartographic convention (light from the north-west
# at 45 degrees -- a light from the south reads as inverted relief to most eyes).
SUN_AZIMUTH_DEG = 315.0
SUN_ALTITUDE_DEG = 45.0
# Vertical exaggeration. At ~1.8 km cells real slopes are shallow; 3x is what
# makes the Massif Central and the Apennines read at all without turning the Alps
# into a black-and-white woodcut. Chosen on the preview, which is the instrument.
Z_EXAGGERATION = 3.0
# How dark the fully-shadowed slope gets relative to the paper: 0 would be flat
# paper, 1 would let a north-facing cliff go to black under the fills.
SHADE_STRENGTH = 0.55
# High ground darkens a touch on top of the shading (full effect at 3000 m), the
# hypsometric hint a paper map gives -- small, because the fills sit over it.
HYPSO_STRENGTH = 0.12
HYPSO_TOP_M = 3000.0

# Palette, linear 0..1. PAPER is a muted parchment chosen against the navy-and-brass
# chrome: mid-tone, so both the near-white labels (which carry a dark outline) and
# the dark political strokes read over it. SEA is map_view.SEA exactly, so the
# ground's open ocean and the no-raster fallback are the same colour; SHELF
# lightens shallow water so the coast keeps an edge where the stroke is thin.
PAPER = (0.70, 0.66, 0.57)
SEA = (0.043, 0.075, 0.129)
SHELF = (0.10, 0.155, 0.23)
SHELF_DEPTH_M = 1500.0


def sliver_radius(ppd) -> int:
    """SLIVER_RADIUS_PX is a count of pixels at the 60 px/deg of the first bake; the crack it
    closes is a distance (~7 km), so a finer level takes a proportionally bigger radius or a
    lake the first bake paints as paper would reappear as sea when the zoom crosses a level.
    At 60 px/deg it is the old constant, so ground_europe.webp is unchanged; a `--px-per-deg` bake
    at another density now scales it too."""
    return max(1, int(round(SLIVER_RADIUS_PX * ppd / 60.0)))


def halo_px(ppd) -> int:
    """Context a pyramid tile needs from its neighbours so a seam cannot show: the sliver fill
    is an opening (erosion then dilation: it reads 2 x radius away), the hillshade 1."""
    return 2 * sliver_radius(ppd) + 1


def _outer_rings(path: Path):
    """Yield (feature_id, outer ring as [(lon, lat)...]) -- outer rings only, the
    rule map_view's `_outer_ring()` draws by."""
    data = json.loads(path.read_text(encoding="utf-8"))
    for feat in data["features"]:
        geom = feat["geometry"]
        polys = geom["coordinates"] if geom["type"] == "MultiPolygon" else [geom["coordinates"]]
        for poly in polys:
            if poly:
                yield feat["properties"].get("id", ""), poly[0]


def derive_extent() -> tuple[float, float, float, float]:
    xs: list[float] = []
    ys: list[float] = []
    for _id, ring in _outer_rings(GEO / "europe.geojson"):
        for lon, lat in ring:
            xs.append(lon)
            ys.append(lat)
    return (
        math.floor(min(xs) - EXTENT_MARGIN_DEG),
        math.ceil(max(xs) + EXTENT_MARGIN_DEG),
        math.floor(min(ys) - EXTENT_MARGIN_DEG),
        math.ceil(max(ys) + EXTENT_MARGIN_DEG),
    )


def _cache_paths() -> list[Path]:
    return [CACHE / "etopo_west.nc", CACHE / "etopo_east.nc"]


def download(extent) -> None:
    """ERDDAP serves longitudes 0..360, so an extent straddling Greenwich is two
    requests. Each is a NetCDF-3 file scipy reads without netCDF4."""
    lon_min, lon_max, lat_min, lat_max = extent
    CACHE.mkdir(parents=True, exist_ok=True)
    pad = 1.0  # one degree past each edge, so resampling never reads off the grid
    spans = [(lon_min - pad + 360.0, 359.9917), (0.0083, lon_max + pad)]
    for path, (a, b) in zip(_cache_paths(), spans):
        query = "z%5B({:.4f}):1:({:.4f})%5D%5B({:.4f}):1:({:.4f})%5D".format(
            lat_min - pad, lat_max + pad, a, b)
        url = ERDDAP + "?" + query
        print("fetching", url)
        with urllib.request.urlopen(url, timeout=600) as resp:
            path.write_bytes(resp.read())
        print("  ->", path, path.stat().st_size, "bytes")


def load_dem():
    """Return (lons ascending in -180..180, lats ascending, z[lat, lon] float32)."""
    parts = []
    for path in _cache_paths():
        if not path.exists():
            sys.exit("DEM cache missing at %s -- run: python tools/ground_generate.py --download" % path)
        f = netcdf_file(str(path), mmap=False)
        lon = np.array(f.variables["longitude"][:], dtype=np.float64)
        lat = np.array(f.variables["latitude"][:], dtype=np.float64)
        z = np.array(f.variables["z"][:], dtype=np.float32)
        f.close()
        lon = np.where(lon > 180.0, lon - 360.0, lon)
        parts.append((lon, lat, z))
    (lw, latw, zw), (le, late, ze) = parts
    if not np.allclose(latw, late):
        sys.exit("the two DEM halves disagree on latitude -- re-download")
    lons = np.concatenate([lw, le])
    z = np.concatenate([zw, ze], axis=1)
    order = np.argsort(lons)
    return lons[order], latw, z[:, order]


def resample(lons, lats, z, extent, ppd):
    lon_min, lon_max, lat_min, lat_max = extent
    w = int(round((lon_max - lon_min) * ppd))
    h = int(round((lat_max - lat_min) * ppd))
    # Pixel centres, top row first (image rows run north to south).
    px_lon = lon_min + (np.arange(w) + 0.5) / ppd
    px_lat = lat_max - (np.arange(h) + 0.5) / ppd
    # Fractional indices into the DEM's evenly spaced axes.
    fi = (px_lon - lons[0]) / (lons[1] - lons[0])
    fj = (px_lat - lats[0]) / (lats[1] - lats[0])
    jj, ii = np.meshgrid(fj, fi, indexing="ij")
    out = map_coordinates(z, [jj, ii], order=1, mode="nearest").astype(np.float32)
    return out, px_lat


def hillshade(z, px_lat, ppd):
    """Multiply-form hillshade: 1.0 on flat ground, darker on slopes facing away
    from the sun, never brighter than the paper."""
    land_z = np.maximum(z, 0.0) * Z_EXAGGERATION
    p = np.pad(land_z, 1, mode="edge")
    a, b, c = p[:-2, :-2], p[:-2, 1:-1], p[:-2, 2:]
    d, f = p[1:-1, :-2], p[1:-1, 2:]
    g, h, i = p[2:, :-2], p[2:, 1:-1], p[2:, 2:]
    # Plate carree: a degree of longitude shrinks with cos(lat), a degree of
    # latitude does not -- the cell is not square in metres.
    dy = 110_574.0 / ppd
    dx = (111_320.0 / ppd) * np.cos(np.radians(px_lat))[:, None]
    dzdx = ((c + 2 * f + i) - (a + 2 * d + g)) / (8.0 * dx)
    dzdy = ((g + 2 * h + i) - (a + 2 * b + c)) / (8.0 * dy)
    slope = np.arctan(np.hypot(dzdx, dzdy))
    aspect = np.arctan2(dzdy, -dzdx)
    zen = math.radians(90.0 - SUN_ALTITUDE_DEG)
    az = math.radians((360.0 - SUN_AZIMUTH_DEG + 90.0) % 360.0)
    hs = math.cos(zen) * np.cos(slope) + math.sin(zen) * np.sin(slope) * np.cos(az - aspect)
    shade = np.clip(hs / math.cos(zen), 0.0, 1.0)
    factor = 1.0 - SHADE_STRENGTH * (1.0 - shade)
    factor *= 1.0 - HYPSO_STRENGTH * np.clip(z / HYPSO_TOP_M, 0.0, 1.0)
    return factor.astype(np.float32)


def load_rings():
    """Every outer ring the mask is drawn from, once: (lon0, lon1, lat0, lat1, Nx2 array)."""
    rings = []
    for name in ("world.geojson", "europe.geojson", "regions.geojson"):
        for _id, ring in _outer_rings(GEO / name):
            if len(ring) < 3:
                continue
            a = np.asarray(ring, dtype=np.float64)[:, :2]
            rings.append((a[:, 0].min(), a[:, 0].max(), a[:, 1].min(), a[:, 1].max(), a))
    return rings


def land_mask_window(rings, lon_left, lat_top, w, h, ppd):
    """The land mask of a w x h window whose top-left corner is (lon_left, lat_top). The whole
    extent is one window; a pyramid tile is a window with a halo. Only rings that reach the
    window are drawn: the others cannot change a pixel of it."""
    ss = MASK_SUPERSAMPLE
    big = Image.new("L", (w * ss, h * ss), 0)
    draw = ImageDraw.Draw(big)
    k = ppd * ss
    lon_right = lon_left + w / ppd
    lat_bottom = lat_top - h / ppd
    for lon0, lon1, lat0, lat1, a in rings:
        if lon1 < lon_left or lon0 > lon_right or lat1 < lat_bottom or lat0 > lat_top:
            continue
        draw.polygon([((lon - lon_left) * k, (lat_top - lat) * k) for lon, lat in a.tolist()], fill=255)
    small = big.resize((w, h), Image.BOX)
    return np.asarray(small, dtype=np.float32) / 255.0


def land_mask(extent, w, h, ppd):
    lon_min, _lon_max, _lat_min, lat_max = extent
    return land_mask_window(load_rings(), lon_min, lat_max, w, h, ppd)


def feather(w, h, ppd):
    return feather_window(0, 0, w, h, w, h, ppd)


def feather_window(x0, y0, tw, th, w, h, ppd):
    """The alpha ramp of the pixels x0.., y0.. (tw x th of them, may lie outside the w x h
    image: alpha is 0 there) of a w x h image."""
    f = FEATHER_DEG * ppd
    xs = np.arange(x0, x0 + tw)
    ys = np.arange(y0, y0 + th)
    x = np.minimum(xs + 0.5, w - xs - 0.5) / f
    y = np.minimum(ys + 0.5, h - ys - 0.5) / f
    return np.clip(np.minimum(y[:, None], x[None, :]), 0.0, 1.0)


def compose(zr, px_lat, mask, alpha, ppd):
    """The ground's colour from elevation, land mask and alpha: uint8 RGBA. The one place the
    palette is applied, for the single image and for every pyramid tile alike."""
    h, w = zr.shape
    shade = hillshade(zr, px_lat, ppd)
    # Not "< 0.5": a 1 px crack is never fully sea after the 4x box filter, and a
    # half-covered crack pixel still prints as a grey hairline over the paper.
    sea = mask < 0.999
    r = sliver_radius(ppd)
    yy, xx = np.mgrid[-r:r + 1, -r:r + 1]
    narrow = sea & ~binary_opening(sea, structure=(xx * xx + yy * yy) <= r * r)
    mask = np.where(narrow & (zr > 0.0), 1.0, mask).astype(np.float32)
    depth = np.sqrt(np.clip(-zr / SHELF_DEPTH_M, 0.0, 1.0))
    rgb = np.empty((h, w, 3), dtype=np.float32)
    for ch in range(3):
        sea = SHELF[ch] + (SEA[ch] - SHELF[ch]) * depth
        land = PAPER[ch] * shade
        rgb[:, :, ch] = sea + (land - sea) * mask
    rgba = np.dstack([rgb, alpha])
    return np.clip(rgba * 255.0 + 0.5, 0, 255).astype(np.uint8)


def bake(ppd: int) -> None:
    t0 = time.time()
    extent = derive_extent()
    lons, lats, z = load_dem()
    zr, px_lat = resample(lons, lats, z, extent, ppd)
    h, w = zr.shape
    mask = land_mask(extent, w, h, ppd)
    img = Image.fromarray(compose(zr, px_lat, mask, feather(w, h, ppd), ppd), "RGBA")
    OUT_IMAGE.parent.mkdir(parents=True, exist_ok=True)
    img.save(OUT_IMAGE, "WEBP", quality=90, method=6)
    sidecar = _sidecar(extent, ppd, w, h)
    OUT_SIDECAR.write_text(json.dumps(sidecar, indent=2) + "\n", encoding="utf-8")
    print("extent lon %s..%s lat %s..%s" % extent)
    print("image %dx%d at %d px/deg, %d bytes, %.1f s"
          % (w, h, ppd, OUT_IMAGE.stat().st_size, time.time() - t0))


def _sidecar(extent, ppd, w, h) -> dict:
    lon_min, lon_max, lat_min, lat_max = extent
    return {
        "lon_min": float(lon_min), "lon_max": float(lon_max),
        "lat_min": float(lat_min), "lat_max": float(lat_max),
        "px_per_deg": float(ppd), "width": w, "height": h,
        "feather_deg": FEATHER_DEG,
        "source": SOURCE_NAME, "generator": "tools/ground_generate.py",
    }


# ---------------------------------------------------------------------------------------------
# The pyramid -- V5.4b. Two finer levels of the SAME ground (same palette, same hillshade, same
# coast), baked from ETOPO 2022 at its 15 arc-second native grid (240 cells per degree) and cut
# into 512 px tiles, because no texture can hold them: Godot's ImageTexture stops at 16384 px
# and the project's renderer is gl_compatibility (docs/tiers/v4.md "Refuses", read as: no
# network tile service and no terrain mesh -- shipped tiles are allowed, parent 2026-12-06).
# Level 128 px/deg is 1:1 at zoom 10.7 and level 240 at zoom 20; by the 2x softness rule of
# V4.10a (map_ground.gd BAND_UPSCALE_END) they carry the ground to zoom 21 and 40.
#
# One pack file per level (ground_L<ppd>.gpack: the tiles' webp bytes back to back, identical
# tiles stored once) and one index (ground_pyramid.json): a pack has no .import file to commit
# per tile, and the loader reads a tile with one seek. Level 0 stays ground_europe.webp.
# ---------------------------------------------------------------------------------------------
SOURCE15_NAME = "ETOPO 2022 v1 15s surface"
CACHE15 = ROOT / "sources" / "etopo15"
NCEI15 = "https://www.ngdc.noaa.gov/mgg/global/relief/ETOPO2022/data/15s/15s_surface_elev_gtif/"
NATIVE_PPD = 240
PYRAMID_LEVELS = (128, 240)
TILE_PX = 512
PYRAMID_QUALITY = 90
OUT_PYRAMID = ROOT / "assets" / "map" / "ground_pyramid.json"
PAD15_DEG = 1.0
ELEV_PPD = 60  # the DEM's own 1' grid
# Read as bytes by the sim; its committed .import says importer="keep", so Godot ships the file as it is.
OUT_ELEVATION = ROOT / "data" / "network" / "elevation_1m.png"


def _pack_path(ppd: int) -> Path:
    return OUT_PYRAMID.parent / ("ground_L%d.gpack" % ppd)


def tile15_names(extent) -> list[tuple[str, int, int]]:
    """(file name, left lon, top lat) of the 15-degree tiles the extent plus its pad needs;
    the NCEI names a tile by its upper-left corner (N60W015 covers lat 45..60, lon -15..0)."""
    lon_min, lon_max, lat_min, lat_max = extent
    out = []
    top = int(math.ceil((lat_max + PAD15_DEG) / 15.0)) * 15
    while top - 15 < lat_max + PAD15_DEG and top > lat_min - PAD15_DEG:
        left = int(math.floor((lon_min - PAD15_DEG) / 15.0)) * 15
        while left < lon_max + PAD15_DEG:
            name = "ETOPO_2022_v1_15s_N%02d%s%03d_surface.tif" % (top, "W" if left < 0 else "E", abs(left))
            out.append((name, left, top))
            left += 15
        top -= 15
    return out


def download15(extent) -> None:
    """Fetch the NCEI tiles the extent needs into sources/etopo15/ (gitignored), skipping any
    whose size already matches the server's. The host is the NCEI's and nothing else."""
    CACHE15.mkdir(parents=True, exist_ok=True)
    for name, _left, _top in tile15_names(extent):
        url = NCEI15 + name
        dest = CACHE15 / name
        with urllib.request.urlopen(urllib.request.Request(url, method="HEAD"), timeout=120) as resp:
            _on_ncei(resp, url)
            want = int(resp.headers.get("Content-Length") or 0)
        if want <= 0:
            sys.exit("%s: the server gave no Content-Length, so a partial file could not be told apart" % name)
        if dest.exists() and dest.stat().st_size == want:
            continue
        print("fetching", name, want, "bytes")
        part = dest.with_suffix(".part")
        with urllib.request.urlopen(url, timeout=600) as resp:
            _on_ncei(resp, url)
            part.write_bytes(resp.read())
        if part.stat().st_size != want:
            sys.exit("%s: got %d bytes, expected %d" % (name, part.stat().st_size, want))
        part.replace(dest)


def _on_ncei(resp, url: str) -> None:
    """urlopen follows redirects; a tile is only taken from the NCEI's own host."""
    host = urllib.parse.urlsplit(resp.geturl()).netloc
    if host != urllib.parse.urlsplit(url).netloc:
        sys.exit("%s redirected to %s, not the NCEI: refusing" % (url, host))


def unpredict_f32(raw: bytes, width: int):
    """Undo TIFF predictor 3 (floating point) on a decompressed tile: each row is stored as
    four byte planes, most significant first, then differenced along the row (TIFF Technical
    Note 3). Pure numpy, so reading the NCEI files needs no imagecodecs."""
    a = np.frombuffer(raw, dtype=np.uint8).reshape(-1, 4 * width)
    a = np.cumsum(a, axis=1, dtype=np.uint8)
    planes = a.reshape(-1, 4, width)
    be = np.ascontiguousarray(planes.transpose(0, 2, 1))
    return be.view(">f4").reshape(-1, width).astype(np.float32)


def predict_f32(arr):
    """The inverse of unpredict_f32, for the selftest."""
    rows, width = arr.shape
    be = np.ascontiguousarray(arr.astype(">f4")).view(np.uint8).reshape(rows, width, 4)
    flat = np.ascontiguousarray(be.transpose(0, 2, 1)).reshape(rows, 4 * width)
    out = flat.copy()
    out[:, 1:] = flat[:, 1:] - flat[:, :-1]
    return out.tobytes()


def assert_ncei_tile(name, shape, tiepoint, scale, is_area, left, top) -> None:
    """The NCEI's 15 s tile is 3600 px square, registered by pixel AREA (GTRasterTypeGeoKey 1) with
    the upper-left CORNER of its first pixel at a whole degree: that is what lets load_mosaic15 place
    a tile by its name alone and level_dem treat a cell as the pixel centre of a 240 px/deg image.
    A half-cell registration would shift the relief by half a pixel (about 460 m) at the finest
    level; a tile whose corner is not the one its name says would put it in the wrong place."""
    side = 15 * NATIVE_PPD
    if tuple(shape) != (side, side):
        sys.exit("%s: expected %d x %d px, got %s" % (name, side, side, tuple(shape)))
    if not is_area:
        sys.exit("%s: pixel-is-point registration: a half-cell shift the baker does not undo" % name)
    if abs(scale[0] - 1.0 / NATIVE_PPD) > 1e-9 or abs(scale[1] - 1.0 / NATIVE_PPD) > 1e-9:
        sys.exit("%s: pixel scale %s, expected 1/%d degree" % (name, scale[:2], NATIVE_PPD))
    if abs(tiepoint[3] - left) > 1e-9 or abs(tiepoint[4] - top) > 1e-9:
        sys.exit("%s: its corner is (%s, %s), its name says (%s, %s)" % (name, tiepoint[3], tiepoint[4], left, top))


def read_f32_tiff(path: Path, left=None, top=None):
    """A deflate + predictor-3 float32 tiled GeoTIFF (the NCEI's) as a (rows, cols) array. With
    left and top (the corner its name gives) it first proves the tile's shape and registration."""
    import zlib
    try:
        import tifffile  # dev-only: pip install tifffile (the bake only; --selftest and CI never reach it)
    except ImportError:
        sys.exit("--pyramid reads the NCEI GeoTIFFs with tifffile: pip install tifffile")
    with tifffile.TiffFile(str(path)) as tif:
        page = tif.pages[0]
        if page.dtype != np.float32 or int(page.predictor) != 3 or not page.is_tiled:
            sys.exit("%s: expected a tiled float32 GeoTIFF with predictor 3" % path.name)
        if left is not None:
            assert_ncei_tile(path.name, page.shape, page.tags["ModelTiepointTag"].value,
                             page.tags["ModelPixelScaleTag"].value,
                             int(tif.geotiff_metadata["GTRasterTypeGeoKey"]) == 1, left, top)
        rows, cols = page.shape
        tw, tl = page.tilewidth, page.tilelength
        across = (cols + tw - 1) // tw
        out = np.empty((rows, cols), dtype=np.float32)
        fh = tif.filehandle
        for k, (off, cnt) in enumerate(zip(page.dataoffsets, page.databytecounts)):
            fh.seek(off)
            tile = unpredict_f32(zlib.decompress(fh.read(cnt)), tw)
            y, x = (k // across) * tl, (k % across) * tw
            out[y:y + tl, x:x + tw] = tile[:min(tl, rows - y), :min(tw, cols - x)]
    return out


def load_mosaic15(extent):
    """The extent plus PAD15_DEG on every side at 240 cells per degree: (z float32, lon_left,
    lat_top). Cell centres are the pixel centres of a 240 px/deg image whose corner is a whole
    degree, so no resampling happens at the native level."""
    lon_min, lon_max, lat_min, lat_max = extent
    lon0, lat1 = lon_min - PAD15_DEG, lat_max + PAD15_DEG
    w = int(round((lon_max + PAD15_DEG - lon0) * NATIVE_PPD))
    h = int(round((lat1 - (lat_min - PAD15_DEG)) * NATIVE_PPD))
    z = np.full((h, w), np.nan, dtype=np.float32)
    for name, left, top in tile15_names(extent):
        path = CACHE15 / name
        if not path.exists():
            sys.exit("missing %s -- run: python tools/ground_generate.py --download15" % path)
        tile = read_f32_tiff(path, left, top)
        x0, y0 = int(round((left - lon0) * NATIVE_PPD)), int(round((lat1 - top) * NATIVE_PPD))
        sx, sy = max(0, -x0), max(0, -y0)
        ex, ey = min(tile.shape[1], w - x0), min(tile.shape[0], h - y0)
        if ex > sx and ey > sy:
            z[y0 + sy:y0 + ey, x0 + sx:x0 + ex] = tile[sy:ey, sx:ex]
    if np.isnan(z).any():
        sys.exit("the 15 s mosaic has holes: a tile is missing or misplaced")
    return z, lon0, lat1


def level_dem(mosaic, extent, ppd):
    """The extent's DEM at ppd px/deg: the mosaic cropped (240) or box-averaged down, so a
    coarser level is an area mean of what it covers and never an aliased pick."""
    lon_min, lon_max, lat_min, lat_max = extent
    pad = int(round(PAD15_DEG * NATIVE_PPD))
    z = mosaic[pad:-pad, pad:-pad]
    w, h = int(round((lon_max - lon_min) * ppd)), int(round((lat_max - lat_min) * ppd))
    if ppd == NATIVE_PPD:
        return np.ascontiguousarray(z)
    return np.asarray(Image.fromarray(np.ascontiguousarray(z), "F").resize((w, h), Image.BOX), dtype=np.float32)


def level_tiles(z, extent, ppd, rings, tile=TILE_PX):
    """Yield (tx, ty, uint8 RGBA array) for every tile of a level, row by row. Each tile is
    computed on a window grown by HALO_PX on every side and cropped back, so the result equals
    the one-image bake cut into tiles, pixel for pixel."""
    lon_min, _lon_max, _lat_min, lat_max = extent
    h, w = z.shape
    hp = halo_px(ppd)
    for ty in range((h + tile - 1) // tile):
        for tx in range((w + tile - 1) // tile):
            x0, y0 = tx * tile, ty * tile
            tw, th = min(tile, w - x0), min(tile, h - y0)
            xs = np.clip(np.arange(x0 - hp, x0 + tw + hp), 0, w - 1)
            ys = np.clip(np.arange(y0 - hp, y0 + th + hp), 0, h - 1)
            zr = z[np.ix_(ys, xs)]
            px_lat = lat_max - (np.arange(y0 - hp, y0 + th + hp) + 0.5) / ppd
            mask = land_mask_window(rings, lon_min + (x0 - hp) / ppd, lat_max - (y0 - hp) / ppd,
                                    tw + 2 * hp, th + 2 * hp, ppd)
            alpha = feather_window(x0 - hp, y0 - hp, tw + 2 * hp, th + 2 * hp, w, h, ppd)
            rgba = compose(zr, px_lat, mask, alpha, ppd)
            yield tx, ty, rgba[hp:hp + th, hp:hp + tw]


def encode_tile(rgba) -> bytes:
    buf = io.BytesIO()
    Image.fromarray(rgba, "RGBA").save(buf, "WEBP", quality=PYRAMID_QUALITY, method=6)
    return buf.getvalue()


def write_pack(path: Path, blobs: list[bytes]) -> list[list[int]]:
    """Write the blobs back to back, each distinct blob once, and return [offset, length] per
    input blob (a sea tile repeated a hundred times costs its bytes once)."""
    index, seen, pos = [], {}, 0
    with open(path, "wb") as fh:
        for blob in blobs:
            if blob not in seen:
                seen[blob] = [pos, len(blob)]
                fh.write(blob)
                pos += len(blob)
            index.append(list(seen[blob]))
    return index


def bake_pyramid(levels=PYRAMID_LEVELS) -> None:
    t0 = time.time()
    extent = derive_extent()
    mosaic, _lon0, _lat1 = load_mosaic15(extent)
    rings = load_rings()
    print("mosaic %dx%d read in %.0f s" % (mosaic.shape[1], mosaic.shape[0], time.time() - t0))
    entries, total = [], 0
    for ppd in levels:
        t1 = time.time()
        z = level_dem(mosaic, extent, ppd)
        h, w = z.shape
        cols, rows = (w + TILE_PX - 1) // TILE_PX, (h + TILE_PX - 1) // TILE_PX
        blobs = [b""] * (cols * rows)
        for tx, ty, rgba in level_tiles(z, extent, ppd, rings):
            blobs[ty * cols + tx] = encode_tile(rgba)
        index = write_pack(_pack_path(ppd), blobs)
        size = _pack_path(ppd).stat().st_size
        total += size
        entries.append({"px_per_deg": ppd, "width": w, "height": h, "cols": cols, "rows": rows,
                        "file": _pack_path(ppd).name, "tiles": index})
        print("level %d: %dx%d, %d tiles (%d distinct), %d bytes, %.0f s"
              % (ppd, w, h, len(blobs), len({tuple(i) for i in index}), size, time.time() - t1))
    lon_min, lon_max, lat_min, lat_max = extent
    side = {"lon_min": float(lon_min), "lon_max": float(lon_max),
            "lat_min": float(lat_min), "lat_max": float(lat_max),
            "tile_px": TILE_PX, "feather_deg": FEATHER_DEG, "source": SOURCE15_NAME,
            "generator": "tools/ground_generate.py", "levels": entries}
    OUT_PYRAMID.write_text(_pyramid_json(side), encoding="utf-8", newline="\n")
    print("pyramid: %d bytes in packs, %.0f s" % (total, time.time() - t0))


def _pyramid_json(side: dict) -> str:
    """The index, one level's tile table per line group so a diff of a re-bake stays readable."""
    head = {k: v for k, v in side.items() if k != "levels"}
    lines = ["{"]
    for k, v in head.items():
        lines.append("  %s: %s," % (json.dumps(k), json.dumps(v)))
    lines.append('  "levels": [')
    for i, lv in enumerate(side["levels"]):
        keys = {k: v for k, v in lv.items() if k != "tiles"}
        lines.append("    {" + ", ".join("%s: %s" % (json.dumps(k), json.dumps(v)) for k, v in keys.items()) + ",")
        lines.append('     "tiles": [')
        cols = lv["cols"]
        rows_txt = []
        for r in range(lv["rows"]):
            rows_txt.append("      " + ", ".join(json.dumps(t) for t in lv["tiles"][r * cols:(r + 1) * cols]))
        lines.append(",\n".join(rows_txt))
        lines.append("     ]}" + ("," if i < len(side["levels"]) - 1 else ""))
    lines.append("  ]")
    lines.append("}")
    return "\n".join(lines) + "\n"


def pack_problems(lv: dict, pack: Path) -> list[str]:
    """What is wrong with one level's pack against its tile table: every [offset, length] lies
    inside the file and opens a WebP of exactly that length (RIFF magic, its own size field, WEBP
    form), and the file ends where the last tile does. A shifted offset or a hand-edited index
    otherwise only shows as a garbled tile in the game."""
    if not pack.exists():
        return ["missing"]
    if not lv["tiles"]:
        return ["no tiles"]
    size = pack.stat().st_size
    bad = []
    with open(pack, "rb") as fh:
        for o, n in sorted({(o, n) for o, n in lv["tiles"]}):
            if not (o >= 0 and n > 0 and o + n <= size):
                bad.append("tile [%d, %d] outside the %d byte pack" % (o, n, size))
                continue
            fh.seek(o)
            head = fh.read(12)
            if head[:4] != b"RIFF" or head[8:12] != b"WEBP" or int.from_bytes(head[4:8], "little") + 8 != n:
                bad.append("tile [%d, %d] is not a whole WebP" % (o, n))
    if not bad and size != max(o + n for o, n in lv["tiles"]):
        bad.append("pack is %d bytes, its last tile ends at %d" % (size, max(o + n for o, n in lv["tiles"])))
    return bad


def check_pyramid(index: Path = OUT_PYRAMID, extent=None) -> int:
    packs = [_pack_path(ppd) for ppd in PYRAMID_LEVELS]
    if not index.exists():
        if any(p.exists() for p in packs):
            print("ground pyramid: packs without their index", index.name)
            return 1
        return 0
    side = json.loads(index.read_text(encoding="utf-8"))
    extent = derive_extent() if extent is None else extent
    bad = []
    if [lv["px_per_deg"] for lv in side["levels"]] != list(PYRAMID_LEVELS):
        bad.append("levels")
    if side["tile_px"] != TILE_PX or side["feather_deg"] != FEATHER_DEG:
        bad.append("tile size or feather")
    if [side[k] for k in ("lon_min", "lon_max", "lat_min", "lat_max")] != [float(v) for v in extent]:
        bad.append("extent")
    for lv in side["levels"]:
        ppd = lv["px_per_deg"]
        if (lv["width"], lv["height"]) != (int(round((extent[1] - extent[0]) * ppd)),
                                          int(round((extent[3] - extent[2]) * ppd))):
            bad.append("level %d size" % ppd)
        if len(lv["tiles"]) != lv["cols"] * lv["rows"]:
            bad.append("level %d tile count" % ppd)
        bad += ["level %d: %s" % (ppd, p) for p in pack_problems(lv, index.parent / lv["file"])]
    if bad:
        print("ground pyramid out of step with the geometry:", ", ".join(bad))
        return 1
    print("ground pyramid OK: levels %s" % ", ".join(str(lv["px_per_deg"]) for lv in side["levels"]))
    return 0


def _selftest_check_pyramid() -> None:
    """--check on a tiny synthetic pyramid (extent 5 x 1 degree, one tile row at both levels):
    it passes as written, and fails for a tile index that points at the wrong place, one that
    runs past the pack, a pack with a stray tail and a pack that is not WebP."""
    import copy
    import tempfile
    extent = (0, 5, 40, 41)
    rng = np.random.default_rng(3)
    with tempfile.TemporaryDirectory() as tmp:
        d = Path(tmp)
        levels = []
        for ppd in PYRAMID_LEVELS:
            w, h = 5 * ppd, ppd
            cols = (w + TILE_PX - 1) // TILE_PX
            blobs = [encode_tile(rng.integers(0, 256, (16, 16, 4), dtype=np.uint8)) for _ in range(cols)]
            name = "ground_L%d.gpack" % ppd
            levels.append({"px_per_deg": ppd, "width": w, "height": h, "cols": cols, "rows": 1,
                           "file": name, "tiles": write_pack(d / name, blobs)})
        side = {"lon_min": 0.0, "lon_max": 5.0, "lat_min": 40.0, "lat_max": 41.0, "tile_px": TILE_PX,
                "feather_deg": FEATHER_DEG, "source": SOURCE15_NAME, "generator": "x", "levels": levels}
        index = d / "ground_pyramid.json"

        def run(s) -> int:
            index.write_text(_pyramid_json(s), encoding="utf-8", newline="\n")
            return check_pyramid(index, extent)

        assert run(side) == 0, "a well-formed synthetic pyramid must pass --check"
        moved = copy.deepcopy(side)
        moved["levels"][0]["tiles"][0][0] += 1          # a tile one byte off its place
        assert run(moved) == 1, "a misplaced tile must fail --check"
        past = copy.deepcopy(side)
        past["levels"][1]["tiles"][-1][1] += 50         # a length past the end of the pack
        assert run(past) == 1, "a tile past the pack must fail --check"
        before = copy.deepcopy(side)
        before["levels"][0]["tiles"][0][0] = -5         # an offset before the file: no seek may be tried
        assert run(before) == 1, "a negative offset must fail --check"
        (d / "ground_L128.gpack").write_bytes((d / "ground_L128.gpack").read_bytes() + b"tail")
        assert run(side) == 1, "a pack longer than its last tile must fail --check"
        (d / "ground_L128.gpack").write_bytes(b"x" * (d / "ground_L128.gpack").stat().st_size)
        assert run(side) == 1, "a pack that is not WebP must fail --check"


def _selftest_ncei_tile() -> None:
    """The tile's registration guard: the right tile passes, each way of being off exits."""
    side, scale = 15 * NATIVE_PPD, (1.0 / NATIVE_PPD, 1.0 / NATIVE_PPD, 0.0)
    tp = (0.0, 0.0, 0.0, 0.0, 30.0, 0.0)
    assert_ncei_tile("t", (side, side), tp, scale, True, 0, 30)
    for shape, tie, sc, area in (((side, side - 1), tp, scale, True),
                                 ((side, side), (0, 0, 0, 0.5 / NATIVE_PPD, 30.0, 0), scale, True),
                                 ((side, side), tp, scale, False),
                                 ((side, side), tp, (1.0 / 120, 1.0 / 120, 0.0), True)):
        try:
            assert_ncei_tile("t", shape, tie, sc, area, 0, 30)
        except SystemExit:
            continue
        raise AssertionError("a mis-registered NCEI tile passed: %s %s %s %s" % (shape, tie, sc, area))


def _elevation_meta(extent) -> dict:
    """The sidecar, with the keys of network_time_probe's meta.json: w, h, the first cell's
    centre (lon0, lat0) and the step in degrees."""
    lon_min, lon_max, lat_min, lat_max = extent
    return {
        "source": SOURCE_NAME, "generator": "tools/ground_generate.py",
        "w": int(round((lon_max - lon_min) * ELEV_PPD)),
        "h": int(round((lat_max - lat_min) * ELEV_PPD)),
        "lon0": lon_min + 0.5 / ELEV_PPD, "lat0": lat_min + 0.5 / ELEV_PPD,
        "step": 1.0 / ELEV_PPD,
        "format": "png, grey + alpha: grey the low byte, alpha the high; the decoded bytes are uint16 little-endian, row 0 southmost",
        "value": "round(metres / 10) + 100; 65535 is water (below -5 m outside the game's land rings, or in a drawn lake)",
    }


def _file_pin(path: Path) -> dict:
    data = path.read_bytes()
    return {"bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()}


def encode_elevation(q) -> bytes:
    # Godot's PNG loader cuts a 16-bit channel to 8 bits, so the two bytes are two 8-bit channels.
    buf = io.BytesIO()
    Image.fromarray(np.frombuffer(q.tobytes(), np.uint8).reshape(q.shape + (2,))).save(buf, "PNG", compress_level=9)
    return buf.getvalue()


def _elevation_masks(meta):
    """(land, lake) at the grid's cell centres."""
    lons = meta["lon0"] + np.arange(meta["w"]) * meta["step"]
    lats = meta["lat0"] + np.arange(meta["h"]) * meta["step"]
    land, lakes = land_and_lakes()
    return union_mask(land, lons, lats), union_mask(lakes, lons, lats)


def bake_elevation() -> None:
    extent = derive_extent()
    meta = _elevation_meta(extent)
    lons, lats, z = load_dem()
    i, j = np.searchsorted(lons, extent[0]), np.searchsorted(lats, extent[2])
    half = 0.5 / ELEV_PPD
    # The DEM's cell centres are the grid's: no resample, or the cache is not the 60 s one.
    if abs(lons[i] - extent[0] - half) > 1e-6 or abs(lats[j] - extent[2] - half) > 1e-6:
        sys.exit("the DEM's cells do not sit on the grid: %s %s" % (lons[i], lats[j]))
    z = z[j:j + meta["h"], i:i + meta["w"]]
    if z.shape != (meta["h"], meta["w"]):
        sys.exit("the DEM does not cover the extent: %s" % (z.shape,))
    land, lake = _elevation_masks(meta)
    q = quantise_elevation(z, water(z, land, lake))
    OUT_ELEVATION.write_bytes(encode_elevation(q))
    meta.update(_file_pin(OUT_ELEVATION))
    OUT_ELEVATION.with_suffix(".json").write_text(json.dumps(meta, indent=2) + "\n", encoding="utf-8", newline="\n")
    print("elevation %d x %d, land %.1f %%, %d bytes -> %s" % (
        meta["w"], meta["h"], 100.0 * (q != WATER).mean(), meta["bytes"], OUT_ELEVATION))


def check_elevation() -> int:
    """No DEM: the sidecar and the file against the geometry, and the water mask both ways where
    the rule does not need a height (every lake cell wet, every other land cell dry). A coast or
    lake change that only moves cells out to where the height decides is not seen."""
    try:
        side = json.loads(OUT_ELEVATION.with_suffix(".json").read_text(encoding="utf-8"))
        want = {**_elevation_meta(derive_extent()), **_file_pin(OUT_ELEVATION)}
        with Image.open(OUT_ELEVATION) as img:
            img.load()  # open() reads the header alone: a cut file would pass
            size, mode, data = img.size, img.mode, img.tobytes()
    except (OSError, ValueError, SyntaxError) as err:
        print("elevation grid did not read:", err)
        return 1
    bad = [k for k in want if want[k] != side.get(k)]
    if size != (want["w"], want["h"]) or mode != "LA":
        bad.append("image %s %s" % (size, mode))
    else:
        wet = np.frombuffer(data, "<u2").reshape(want["h"], want["w"]) == WATER
        land, lake = _elevation_masks(want)
        for what, cells in (("lake cells dry", lake & ~wet), ("land cells wet", land & ~lake & wet)):
            if cells.any():
                bad.append("%d %s" % (cells.sum(), what))
    if bad:
        print("elevation grid out of step with the geometry:", ", ".join(bad))
    return 1 if bad else 0


def _selftest_elevation() -> None:
    """The value rule (10 m steps), the water rule (sea below -5 m outside the land, and a lake
    anywhere) and the PNG round trip: the decoded bytes are the little-endian grid, the grey byte
    kept where the alpha byte is 0 (below 1560 m)."""
    z = np.array([[-10000.0, -5.01, -5.0, 0.0], [14.9, 1560.0, 8849.0, 1e7]], dtype=np.float32)
    land = np.zeros(z.shape, dtype=bool)
    lake = np.zeros(z.shape, dtype=bool)
    land[0, 1] = True  # a polder: below -5 m inside the rings
    lake[1, 0] = True
    q = quantise_elevation(z, water(z, land, lake))
    assert q.dtype == np.dtype("<u2") and q.tolist() == [[65535, 99, 100, 100], [65535, 256, 985, 65534]], q
    square = [[as_ring([[0, 0], [3, 0], [3, 3], [0, 3]]), as_ring([[1, 1], [2, 1], [2, 2], [1, 2]])]]
    got = union_mask(square, np.arange(3) + 0.5, np.arange(3) + 0.5)
    assert got.tolist() == [[True] * 3, [True, False, True], [True] * 3], got
    with Image.open(io.BytesIO(encode_elevation(q))) as img:
        assert img.mode == "LA" and img.size == (4, 2) and img.tobytes() == q.tobytes(), img.mode


def selftest() -> int:
    """No data, no network: the predictor round trip, tiles equal to the one-window bake, the
    pack's dedupe and index, --check on a synthetic pyramid, the NCEI tile guard."""
    rng = np.random.default_rng(7)
    arr = (rng.standard_normal((5, 37)) * 900.0).astype(np.float32)
    assert np.array_equal(unpredict_f32(predict_f32(arr), 37), arr), "predictor round trip"
    # A synthetic ground at the first bake's 60 px/deg (sliver radius 4 px, halo 9 px): smooth
    # relief and three land rings, a 12 px strait between the first two and a 3 px crack between
    # the last two (filled where the DEM is land), each lying across a 60 px tile seam, on an
    # irrational lattice so no polygon edge sits on a pixel boundary.
    ppd, extent = 60, (0, 4, 40, 42)
    assert sliver_radius(60) == 4 and sliver_radius(240) == 16 and halo_px(60) == 9
    h, w = 2 * ppd, 4 * ppd
    yy, xx = np.mgrid[0:h, 0:w]
    z = (1200.0 * np.sin(xx / 9.1) * np.cos(yy / 7.3) + 300.0).astype(np.float32)
    rings = []
    for pts in ([(0.137, 40.211), (1.9017, 40.211), (1.9017, 41.771), (0.137, 41.771)],
                [(2.1013, 40.211), (2.9806, 40.2331), (2.9806, 41.771), (2.1013, 41.771)],
                [(3.0302, 40.211), (3.8233, 40.2331), (3.8233, 41.771), (3.0302, 41.771)]):
        a = np.asarray(pts, dtype=np.float64)
        rings.append((a[:, 0].min(), a[:, 0].max(), a[:, 1].min(), a[:, 1].max(), a))
    whole = next(rgba for _tx, _ty, rgba in level_tiles(z, extent, ppd, rings, tile=max(h, w)))
    stitched = np.zeros_like(whole)
    for tx, ty, rgba in level_tiles(z, extent, ppd, rings, tile=60):
        stitched[ty * 60:ty * 60 + rgba.shape[0], tx * 60:tx * 60 + rgba.shape[1]] = rgba
    assert np.array_equal(stitched, whole), "a tile seam shows"
    # And both equal bake()'s own path (compose over the whole image, no windows, no halo) away
    # from the outer border: there the whole-image opening sees "nothing" past the edge while a
    # tile's halo sees sea, so the first 2 x radius px differ -- under an alpha of 0.05, unseen.
    px_lat = extent[3] - (np.arange(h) + 0.5) / ppd
    direct = compose(z, px_lat, land_mask_window(rings, extent[0], extent[3], w, h, ppd), feather(w, h, ppd), ppd)
    m = 2 * sliver_radius(ppd)
    assert np.array_equal(whole[m:-m, m:-m], direct[m:-m, m:-m]), "a tile is not the one-image bake"
    assert whole[..., 3].min() < 8 < whole[..., 3].max(), "the feather ramps from the edge"
    # The pack stores equal tiles once and indexes every tile.
    import tempfile
    with tempfile.TemporaryDirectory() as tmp:
        p = Path(tmp) / "x.gpack"
        idx = write_pack(p, [b"aaa", b"bbbb", b"aaa"])
        assert idx == [[0, 3], [3, 4], [0, 3]] and p.read_bytes() == b"aaabbbb", idx
    _selftest_check_pyramid()
    _selftest_ncei_tile()
    _selftest_elevation()
    names = [n for n, _l, _t in tile15_names((-31, 51, 28, 78))]
    assert len(names) == 35 and names[0].endswith("N90W045_surface.tif") and names[-1].endswith("N30E045_surface.tif"), names
    print("selftest ok")
    return 0


def check() -> int:
    if check_pyramid() or check_elevation():
        return 1
    side = json.loads(OUT_SIDECAR.read_text(encoding="utf-8"))
    extent = derive_extent()
    ppd = side["px_per_deg"]
    want = _sidecar(extent, int(ppd), int(round((extent[1] - extent[0]) * ppd)),
                    int(round((extent[3] - extent[2]) * ppd)))
    bad = [k for k in want if want[k] != side.get(k)]
    with Image.open(OUT_IMAGE) as img:
        if img.size != (side["width"], side["height"]):
            bad.append("image size %s" % (img.size,))
        if img.mode != "RGBA":
            bad.append("image mode %s" % img.mode)
    if bad:
        print("ground asset out of step with the geometry:", ", ".join(bad))
        return 1
    print("ground asset OK: %dx%d, extent %s" % (side["width"], side["height"], extent))
    return 0


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--download", action="store_true")
    ap.add_argument("--px-per-deg", type=int, default=DEFAULT_PX_PER_DEG)
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--selftest", action="store_true")
    ap.add_argument("--download15", action="store_true", help="fetch the 35 NCEI 15 s tiles into sources/etopo15/")
    ap.add_argument("--pyramid", action="store_true", help="bake the 128 and 240 px/deg tile levels")
    ap.add_argument("--elevation", action="store_true", help="bake data/network/elevation_1m.*")
    args = ap.parse_args()
    if args.selftest:
        return selftest()
    if args.check:
        return check()
    if args.download15:
        download15(derive_extent())
        return 0
    if args.elevation:
        bake_elevation()
        return 0
    if args.pyramid:
        bake_pyramid()
        return 0
    if args.download:
        download(derive_extent())
    bake(args.px_per_deg)
    return 0


if __name__ == "__main__":
    sys.exit(main())
