#!/usr/bin/env python3
"""The land-cover class map of Europe -- V5.4b. Dev-only, never ships.

    python -I tools/worldcover_generate.py --count                    # tiles and bytes, reads nothing but the listing
    python -I tools/worldcover_generate.py --download --src DIR       # the 148 m overview of every land tile, by range read
    python -I tools/worldcover_generate.py --bake --src DIR           # assets/map/worldcover_classes.*
    python -I tools/worldcover_generate.py --check                    # the sidecar and the pack agree with the ground's grid
    python -I tools/worldcover_generate.py --selftest                 # no data, no network (CI)

Source: ESA WorldCover 10 m 2021 v200 (CC BY 4.0), the public esa-worldcover bucket, one
ESA_WorldCover_10m_2021_v200_<tile>_Map.tif per 3 x 3 degree land tile. Each is a cloud-optimised
GeoTIFF: the header and its overviews come first, the 10 m level last. Level 4 of 7 (2250 px per tile,
750 px/deg, 148 m) is read by two range requests (the first 512 KiB, then the rest up to the end of
that level's last tile): 0.04 to 1.26 MB a tile (0.5 on average) instead of 74 MB. What is written to --src is that
PREFIX of the file under <tile>_Map.l4.tif; it is not a whole TIFF and only its level 4 can be read.
--src is a folder outside the repo, of its own; read it with `python -I`, so a planted module in it
cannot be imported.

The bake folds WorldCover's 11 classes into five and a "not tinted" zero, on the ground's own grid
(the extent in assets/map/ground_europe.json at 128 px/deg, so one pixel is one pixel of the ground's
level 128): 1 trees (tree cover, mangroves), 2 open (shrubland, grassland, cropland, moss and lichen),
3 built-up, 4 bare, 5 snow and ice; 0 for water, herbaceous wetland and no data (not tinted: the ground
paints those itself). A 3 degree tile is exactly 384 output pixels, so a tile never reads its
neighbour: each output pixel is the class holding most of the source area under it, and 0 when more than
half of that area is not land. The result is one 8-bit PNG, in a .gpack (the bytes the loader reads
without an import file, as the ground's levels are) and a sidecar.

Dependencies beyond the gate's plain python: numpy, Pillow, tifffile (the bake only).
"""
from __future__ import annotations

import argparse
import json
import re
import sys
import time
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
GROUND_SIDECAR = ROOT / "assets" / "map" / "ground_europe.json"
OUT_PACK = ROOT / "assets" / "map" / "worldcover_classes.gpack"
OUT_SIDECAR = ROOT / "assets" / "map" / "worldcover_classes.json"

BUCKET = "https://esa-worldcover.s3.eu-central-1.amazonaws.com/"
PREFIX = "v200/2021/map/"
SOURCE_NAME = "ESA WorldCover 10 m 2021 v200"
CREDIT = ("© ESA WorldCover project 2021 / Contains modified Copernicus Sentinel data (2021) "
          "processed by ESA WorldCover consortium")

TILE_DEG = 3
OVERVIEW_PX = 2250          # the 148 m level: 750 px/deg
HEAD_BYTES = 524288         # the first range: every IFD of the file fits in it
PPD = 128                   # the ground's level 128
CAP_MB = 400                # stop above this many MB written to --src
WORKERS = 4
MANIFEST = "manifest.json"  # the tiles --download expects, so --bake can tell an interrupted download

CLASSES = ["not tinted", "trees", "open", "built-up", "bare", "snow and ice"]
# WorldCover code -> class; anything not listed (80 water, 90 herbaceous wetland, 0 no data) is 0.
FOLD = {10: 1, 95: 1, 20: 2, 30: 2, 40: 2, 100: 2, 50: 3, 60: 4, 70: 5}
UNTINTED_SHARE = 0.5

_KEY = re.compile(r"_([NS])(\d\d)([EW])(\d{3})_Map\.tif$")


def ground_extent():
    side = json.loads(GROUND_SIDECAR.read_text(encoding="utf-8"))
    return (int(side["lon_min"]), int(side["lon_max"]), int(side["lat_min"]), int(side["lat_max"]))


def parse_key(key: str):
    """(lat, lon) of a tile's south-west corner, from its name; None for any other key."""
    m = _KEY.search(key)
    if not m:
        return None
    lat = int(m.group(2)) * (1 if m.group(1) == "N" else -1)
    lon = int(m.group(4)) * (1 if m.group(3) == "E" else -1)
    return lat, lon


def in_extent(lat: int, lon: int, extent) -> bool:
    lon_min, lon_max, lat_min, lat_max = extent
    return lon + TILE_DEG > lon_min and lon < lon_max and lat + TILE_DEG > lat_min and lat < lat_max


def parse_listing(xml: str, extent) -> list[tuple[str, int]]:
    """The (key, size) entries of one listing page that are tiles of the extent. re.S: the XML may
    break lines between a key and its size, and without it such an entry silently drops out."""
    out = []
    for m in re.finditer(r"<Contents>\s*<Key>([^<]+)</Key>.*?<Size>(\d+)</Size>", xml, re.S):
        ll = parse_key(m.group(1))
        if ll and in_extent(ll[0], ll[1], extent):
            out.append((m.group(1), int(m.group(2))))
    return out


def listing_page(token) -> str:
    q = {"list-type": "2", "prefix": PREFIX}
    if token:
        q["continuation-token"] = token
    with urllib.request.urlopen(BUCKET + "?" + urllib.parse.urlencode(q), timeout=60) as resp:
        return resp.read().decode()


def list_tiles(extent, page=listing_page) -> list[tuple[str, int]]:
    """(key, full size in bytes) of every land tile the extent touches, from the bucket's listing.
    `page` returns one listing page's XML for a continuation token (None for the first)."""
    out, token = [], None
    while True:
        xml = page(token)
        out += parse_listing(xml, extent)
        nxt = re.search(r"<NextContinuationToken>([^<]+)</NextContinuationToken>", xml)
        if not nxt:
            if not out:
                sys.exit("the bucket listing holds no tile of the extent: an error page or a changed layout")
            return sorted(out)
        token = nxt.group(1)


def _range(key: str, a: int, b: int) -> bytes:
    req = urllib.request.Request(BUCKET + key, headers={"Range": "bytes=%d-%d" % (a, b)})
    with urllib.request.urlopen(req, timeout=120) as resp:
        if urllib.parse.urlsplit(resp.geturl()).netloc != urllib.parse.urlsplit(BUCKET).netloc:
            sys.exit("%s was redirected off the bucket's host: refusing" % key)
        if resp.status != 206:
            sys.exit("%s: the server ignored the range request (%d)" % (key, resp.status))
        return resp.read()


def overview_page(tif):
    """The page of the 148 m level, found by its shape: pages are ordered fine to coarse."""
    for page in tif.pages:
        if page.shape == (OVERVIEW_PX, OVERVIEW_PX):
            return page
    sys.exit("no %d px overview in the file" % OVERVIEW_PX)


def overview_end(head: bytes) -> int:
    """First byte past the 148 m level's last tile, from the IFDs in the first range."""
    import io
    import tifffile
    try:
        with tifffile.TiffFile(io.BytesIO(head)) as tif:
            page = overview_page(tif)
            return max(o + n for o, n in zip(page.dataoffsets, page.databytecounts))
    except tifffile.TiffFileError as err:
        sys.exit("the IFDs do not fit in the first %d bytes (%s): raise HEAD_BYTES" % (len(head), err))


def read_overview(path: Path):
    """The 148 m class raster (2250 x 2250 uint8) of a prefix file written by --download."""
    import tifffile
    with tifffile.TiffFile(str(path)) as tif:
        return overview_page(tif).asarray()


def fetch_tile(key: str, src: Path) -> int:
    """Write the prefix of one tile and prove it decodes; returns its size in bytes."""
    dest = src / (key.split("/")[-1][:-len("_Map.tif")] + "_Map.l4.tif")
    head = _range(key, 0, HEAD_BYTES - 1)
    end = overview_end(head)
    data = head[:end] if end <= len(head) else head + _range(key, len(head), end - 1)
    if len(data) != end:
        sys.exit("%s: got %d bytes of the %d wanted" % (key, len(data), end))
    part = dest.with_suffix(".part")
    part.write_bytes(data)
    arr = read_overview(part)
    if arr.shape != (OVERVIEW_PX, OVERVIEW_PX):
        sys.exit("%s: the overview decoded to %s" % (key, arr.shape))
    part.replace(dest)
    return len(data)


def download(extent, src: Path, cap_mb: int, lister=list_tiles) -> None:
    tiles = lister(extent)
    if not tiles:
        sys.exit("no tile to download: the listing is empty (nothing was written)")
    src.mkdir(parents=True, exist_ok=True)
    have = sum(f.stat().st_size for f in src.glob("*_Map.l4.tif"))
    print("%d tiles, %.0f MB already in %s" % (len(tiles), have / 1e6, src))
    (src / MANIFEST).write_text(json.dumps([k for k, _s in tiles], indent=0) + "\n", encoding="utf-8", newline="\n")
    todo = [k for k, _s in tiles if not (src / (k.split("/")[-1][:-len("_Map.tif")] + "_Map.l4.tif")).exists()]
    total = have
    with ThreadPoolExecutor(WORKERS) as pool:
        for n, size in enumerate(pool.map(lambda k: fetch_tile(k, src), todo), 1):
            total += size
            if total > cap_mb * 1_000_000:
                pool.shutdown(wait=False, cancel_futures=True)
                sys.exit("STOP: %.0f MB written, over the %d MB cap, after %d of %d tiles" % (total / 1e6, cap_mb, n, len(todo)))
            if n % 25 == 0:
                print("  %d / %d tiles, %.0f MB" % (n, len(todo), total / 1e6))
    print("done: %d tiles, %.0f MB in %s" % (len(tiles), total / 1e6, src))


def fold_lut():
    lut = np.zeros(256, dtype=np.uint8)
    for code, cls in FOLD.items():
        lut[code] = cls
    return lut


def tile_classes(arr, out_px: int = TILE_DEG * PPD):
    """One tile's source codes to its out_px x out_px class raster. Each class's share of the area
    under an output pixel is a BOX resize of its indicator (an exact area mean, the source's 5.86 px
    to one needing no integer ratio); the pixel takes the largest land share, and 0 when the share of
    everything not tinted is above half."""
    classes = fold_lut()[arr]
    shares = [np.asarray(Image.fromarray((classes == k).astype(np.float32))
                         .resize((out_px, out_px), Image.BOX), dtype=np.float32) for k in range(len(CLASSES))]
    land = np.stack(shares[1:])
    pick = land.argmax(axis=0).astype(np.uint8) + 1
    return np.where(shares[0] > UNTINTED_SHARE, 0, pick).astype(np.uint8)


def place(out, tile, lat: int, lon: int, extent) -> None:
    """Paste a tile at its grid position, cropped to the extent (the grid's origin is its NW corner)."""
    lon_min, _lon_max, _lat_min, lat_max = extent
    x0, y0 = (lon - lon_min) * PPD, (lat_max - (lat + TILE_DEG)) * PPD
    h, w = out.shape
    sx, sy = max(0, -x0), max(0, -y0)
    ex, ey = min(tile.shape[1], w - x0), min(tile.shape[0], h - y0)
    if ex > sx and ey > sy:
        out[y0 + sy:y0 + ey, x0 + sx:x0 + ex] = tile[sy:ey, sx:ex]


def bake(extent, src: Path) -> None:
    t0 = time.time()
    lon_min, lon_max, lat_min, lat_max = extent
    out = np.zeros(((lat_max - lat_min) * PPD, (lon_max - lon_min) * PPD), dtype=np.uint8)
    files = sorted(src.glob("*_Map.l4.tif"))
    if not (src / MANIFEST).exists():
        sys.exit("no %s in %s -- run --download first" % (MANIFEST, src))
    want = {k.split("/")[-1][:-len("_Map.tif")] + "_Map.l4.tif" for k in json.loads((src / MANIFEST).read_text(encoding="utf-8"))}
    if not want or not files:
        sys.exit("nothing to bake: %d tiles in the manifest, %d files in %s" % (len(want), len(files), src))
    missing = sorted(want - {f.name for f in files})
    if missing:
        sys.exit("%d of %d tiles missing (%s ...): run --download again" % (len(missing), len(want), missing[0]))
    for f in files:
        ll = parse_key(f.name.replace("_Map.l4.tif", "_Map.tif"))
        if ll is None or not in_extent(ll[0], ll[1], extent):
            sys.exit("%s is not a tile of the extent" % f.name)
        place(out, tile_classes(read_overview(f)), ll[0], ll[1], extent)
    import io
    buf = io.BytesIO()
    Image.fromarray(out).save(buf, "PNG", optimize=True)
    OUT_PACK.write_bytes(buf.getvalue())
    counts = np.bincount(out.ravel(), minlength=len(CLASSES))
    side = {"source": SOURCE_NAME, "credit": CREDIT, "licence": "CC-BY-4.0", "generator": "tools/worldcover_generate.py",
            "lon_min": lon_min, "lon_max": lon_max, "lat_min": lat_min, "lat_max": lat_max,
            "px_per_deg": PPD, "width": out.shape[1], "height": out.shape[0], "file": OUT_PACK.name,
            "format": "png, 8-bit grey: the pixel value is the class", "classes": CLASSES,
            "source_overview_px_per_deg": OVERVIEW_PX // TILE_DEG, "tiles": len(files),
            "share": {CLASSES[i]: round(float(counts[i]) / out.size, 4) for i in range(len(CLASSES))}}
    OUT_SIDECAR.write_text(json.dumps(side, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    print("baked %dx%d from %d tiles: %d bytes, %.0f s; shares %s" % (out.shape[1], out.shape[0], len(files),
          OUT_PACK.stat().st_size, time.time() - t0, side["share"]))


def check() -> int:
    if not OUT_SIDECAR.exists():
        print("worldcover classes: no sidecar", OUT_SIDECAR.name)
        return 1
    side = json.loads(OUT_SIDECAR.read_text(encoding="utf-8"))
    extent = ground_extent()
    bad = []
    if [side[k] for k in ("lon_min", "lon_max", "lat_min", "lat_max")] != list(extent):
        bad.append("extent differs from the ground's")
    if (side["width"], side["height"]) != ((extent[1] - extent[0]) * PPD, (extent[3] - extent[2]) * PPD):
        bad.append("size")
    if side["px_per_deg"] != PPD or side["classes"] != CLASSES:
        bad.append("density or classes")
    pack = OUT_PACK.parent / side["file"]
    if not pack.exists():
        bad.append("pack missing")
    else:
        img = Image.open(pack)
        if img.size != (side["width"], side["height"]) or img.mode != "L":
            bad.append("pack is not %dx%d 8-bit grey" % (side["width"], side["height"]))
        elif int(np.asarray(img).max()) >= len(CLASSES):
            bad.append("a pixel above the last class")
    if bad:
        print("worldcover classes out of step:", ", ".join(bad))
        return 1
    print("worldcover classes OK: %dx%d, %d tiles" % (side["width"], side["height"], side["tiles"]))
    return 0


def selftest() -> int:
    """No data, no network: the name and extent filter, the fold, the area vote, the tile's place on
    the ground's grid."""
    assert parse_key("v200/2021/map/ESA_WorldCover_10m_2021_v200_N48E000_Map.tif") == (48, 0)
    assert parse_key("v200/2021/map/ESA_WorldCover_10m_2021_v200_S03W045_Map.tif") == (-3, -45)
    assert parse_key("v200/2021/map/ESA_WorldCover_10m_2021_v200_N48E000_Map.tif.aux.xml") is None
    ext = (-31, 51, 28, 78)
    assert in_extent(75, 48, ext) and in_extent(27, -33, ext)          # the NE and the SW corner tiles
    assert not in_extent(78, 0, ext) and not in_extent(24, 0, ext) and not in_extent(48, 51, ext)
    lut = fold_lut()
    assert [int(lut[c]) for c in (10, 95, 20, 30, 40, 100, 50, 60, 70, 80, 90, 0)] == [1, 1, 2, 2, 2, 2, 3, 4, 5, 0, 0, 0]
    n = OVERVIEW_PX
    arr = np.full((n, n), 40, dtype=np.uint8)                          # all cropland
    assert set(np.unique(tile_classes(arr))) == {2}
    arr[:, : n // 2] = 10                                              # left half trees, right half cropland
    t = tile_classes(arr)
    assert t[0, 0] == 1 and t[0, -1] == 2 and t.shape == (TILE_DEG * PPD,) * 2
    arr = np.full((n, n), 80, dtype=np.uint8)                          # a lake with a 30 % shore of trees
    arr[:, : int(n * 0.3)] = 10
    t = tile_classes(arr)
    assert t[5, 0] == 1 and t[5, -1] == 0, "more than half water is not tinted"
    arr = np.full((n, n), 80, dtype=np.uint8)
    arr[:, : int(n * 0.6)] = 10                                        # 60 % land: the land class wins
    assert tile_classes(arr)[5, TILE_DEG * PPD // 2] == 1
    assert tile_classes(np.zeros((n, n), dtype=np.uint8)).max() == 0   # no data is not tinted
    px = n / (TILE_DEG * PPD)                                          # source pixels under one output pixel
    for share, want in ((0.36, 0), (0.64, 1)):                         # the boundary pixel: land share vs the half
        arr = np.full((n, n), 80, dtype=np.uint8)
        arr[:, : int((100 + share) * px)] = 10
        assert tile_classes(arr)[5, 100] == want, (share, "the half-water line")
    xml = ("<ListBucketResult><Contents>" + chr(10) + "<Key>v200/2021/map/ESA_WorldCover_10m_2021_v200_N48E000_Map.tif</Key>" + chr(10) + ""
           "<Size>74000000</Size></Contents><Contents><Key>v200/2021/map/ESA_WorldCover_10m_2021_v200_N78E000_Map.tif</Key>"
           "<Size>5</Size></Contents></ListBucketResult>")
    assert parse_listing(xml, ext) == [("v200/2021/map/ESA_WorldCover_10m_2021_v200_N48E000_Map.tif", 74000000)], "a listing entry that breaks lines is lost"
    assert parse_listing("<Error>no</Error>", ext) == []
    # The guards that keep a bad listing from becoming an all-zero map. Each is its own case, so
    # removing either shows red (the bucket's reply is an error page; the lister is empty; the
    # manifest is empty and the committed pack and sidecar must stay byte for byte).
    import tempfile

    def refuses(call) -> bool:
        try:
            call()
        except SystemExit as err:
            return bool(err.code)
        return False

    assert refuses(lambda: list_tiles(ext, page=lambda token: "<Error>no</Error>")), "an error page lists no tile"
    with tempfile.TemporaryDirectory() as tmp:
        d = Path(tmp) / "src"
        assert refuses(lambda: download(ext, d, 400, lister=lambda e: [])), "an empty listing must fail the download"
        assert not d.exists(), "a failed download wrote nothing"
        d.mkdir()
        (d / MANIFEST).write_text("[]", encoding="utf-8")
        before = [p.read_bytes() if p.exists() else None for p in (OUT_PACK, OUT_SIDECAR)]
        assert refuses(lambda: bake(ext, d)), "an empty manifest must fail the bake"
        assert before == [p.read_bytes() if p.exists() else None for p in (OUT_PACK, OUT_SIDECAR)], "a failed bake wrote nothing"
    # A tile's place: N48E000 is lat 48..51, lon 0..3 -> x 31 deg in, y 27 deg down from the top.
    out = np.zeros(((78 - 28) * PPD, (51 + 31) * PPD), dtype=np.uint8)
    place(out, np.full((384, 384), 3, dtype=np.uint8), 48, 0, ext)
    ys, xs = np.nonzero(out)
    assert (xs.min(), xs.max(), ys.min(), ys.max()) == (31 * PPD, 34 * PPD - 1, 27 * PPD, 30 * PPD - 1), (xs.min(), ys.min())
    out[:] = 0
    place(out, np.full((384, 384), 4, dtype=np.uint8), 27, -33, ext)   # the SW tile sticks out on two sides
    ys, xs = np.nonzero(out)
    assert (xs.min(), xs.max(), ys.min(), ys.max()) == (0, PPD - 1, 48 * PPD, 50 * PPD - 1), (xs.max(), ys.min())
    print("selftest ok")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--count", action="store_true", help="list the tiles and sum their full sizes")
    ap.add_argument("--download", action="store_true")
    ap.add_argument("--bake", action="store_true")
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--selftest", action="store_true")
    ap.add_argument("--src", type=Path, help="the folder of prefix files, outside the repo")
    ap.add_argument("--cap-mb", type=int, default=CAP_MB)
    args = ap.parse_args()
    if args.selftest:
        return selftest()
    if args.check:
        return check()
    if args.count:
        tiles = list_tiles(ground_extent())
        print("%d tiles, %.1f GB of full-resolution files; the level read is about 0.5 MB of each on average"
              % (len(tiles), sum(s for _k, s in tiles) / 1e9))
        return 0
    if (args.download or args.bake) and args.src is None:
        sys.exit("--src DIR is required")
    if args.download:
        download(ground_extent(), args.src, args.cap_mb)
    if args.bake:
        bake(ground_extent(), args.src)
    return 0


if __name__ == "__main__":
    sys.exit(main())
