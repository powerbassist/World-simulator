extends RefCounted

## The ground's tile pyramid -- V5.4b. Two finer levels of the SAME ground (128 and 240
## px/deg, ETOPO 2022 15 s) cut into 512 px WebP tiles by tools/ground_generate.py, one
## pack per level and one index (assets/map/ground_pyramid.json), so zoom 8 to 32 shows
## real relief where the 60 px/deg ground (level 0, map_ground.gd) was a smear.
##
## What it is NOT: a tile service. The tiles ship in the repo and are read from disk; the
## tier refusal of "any streamed tile source" (docs/tiers/v4.md) was read as no network
## and no terrain mesh (parent, 2026-12-06).
##
## The rules, each with its reason:
##  - Bytes, never load(): a pack has no import file and a fresh clone has no .godot/.
##  - ONE DECODE A FRAME, the visible tile nearest the view's centre first, then a ring one
##    tile wider so a pan finds its tiles waiting. A 512 tile decodes in 3 to 8 ms (measured
##    headless, 2026-12-06): one a frame stays under budget, two does not.
##  - Level 0 stays under everything, drawn whole: a tile that has not decoded yet shows the
##    coarse ground, never a hole, and a missing pack shows level 0 at every zoom.
##  - The finer level is picked by the project's own softness rule (map_ground.gd
##    BAND_UPSCALE_END): the coarsest level that is not stretched past 2x.
##  - Tiles are cached by their offset in the pack, so the flat-sea tiles the generator
##    stored once decode once; the cache is an LRU whose cap is sized from the view (every tile
##    of every drawn level plus the prefetch ring, plus CACHE_SLACK, never under CACHE_MAX): a
##    ring tile is not drawn, so its stamp goes stale, and a fixed 48 dropped ring tiles at 4K
##    and decoded them again every frame. A tile drawn this very frame is never evicted either.
##  - All or nothing: load_index() refuses an index whose pack is missing, unreadable or too short,
##    so the ground keeps its paper fade (map_ground.gd) rather than a 60 px/deg smear at zoom 32.

const INDEX_PATH := "res://assets/map/ground_pyramid.json"
const PACK_DIR := "res://assets/map/"
## The least the cache holds; draw() raises it to what the view needs (cap()).
const CACHE_MAX := 48
## Tiles over what the view needs, so a pan's first step never evicts a tile it is about to draw.
const CACHE_SLACK := 8
## Level 0's density, ground_generate.py's 60 px/deg; the pyramid's own levels follow it.
const BASE_PPD := 60.0

## Index entries: {px_per_deg, width, height, cols, rows, tiles, file}. Level numbers below
## are into this list (0 = the 128 level); -1 is the base ground, level 0 of map_ground.gd.
var levels: Array = []
var bounds := Rect2()
var tile_px := 512
## Tiles decoded so far, for the probe and the tests.
var decodes := 0

var _files := {}   ## level -> FileAccess, opened once
var _cache := {}   ## key -> {"tex": ImageTexture, "used": frame}
var _frame := 0
var _cap := CACHE_MAX
var _pack_dir := PACK_DIR
var _failed := {}  ## key -> true: a tile that would not read or decode, never retried


## The pyramid read from its index, or null if the index is absent or malformed.
static func load_index(path := INDEX_PATH, pack_dir := PACK_DIR) -> RefCounted:
	var text := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(text) if text != "" else null
	if not parsed is Dictionary or not (parsed as Dictionary).get("levels") is Array:
		return null
	for key in ["lon_min", "lat_min", "lon_max", "lat_max"]:
		if not (parsed as Dictionary).has(key):
			return null
	var p := new()
	p._pack_dir = pack_dir
	p.tile_px = int(parsed.get("tile_px", 512))
	var lon_min := float(parsed["lon_min"])
	var lat_min := float(parsed["lat_min"])
	p.bounds = Rect2(lon_min, lat_min, float(parsed["lon_max"]) - lon_min, float(parsed["lat_max"]) - lat_min)
	p.levels = parsed["levels"]
	if p.levels.is_empty():
		return null
	for level in p.levels.size():
		if not p._level_ok(level):
			return null
	return p


## The level's fields are there and its pack opens and reaches its last tile.
func _level_ok(level: int) -> bool:
	var lv = levels[level]
	if not lv is Dictionary:
		return false
	for key in ["px_per_deg", "width", "height", "cols", "rows", "file"]:
		if not (lv as Dictionary).has(key):
			return false
	var tiles = lv.get("tiles")
	if not tiles is Array or (tiles as Array).size() != int(lv["cols"]) * int(lv["rows"]):
		return false
	var end := 0
	for t in tiles:
		if not t is Array or (t as Array).size() < 2:
			return false
		end = maxi(end, int(t[0]) + int(t[1]))
	var f := FileAccess.open(_pack_dir + String(lv["file"]), FileAccess.READ)
	if f == null or f.get_length() < end:
		return false
	_files[level] = f
	return true


## The level a screen density wants: -1 for the base ground, else an index into `ppds`
## (ascending). The coarsest level not stretched past `max_stretch`, else the finest. Pure.
static func level_for(screen_ppd: float, ppds: Array, max_stretch: float) -> int:
	if screen_ppd <= BASE_PPD * max_stretch:
		return -1
	for i in ppds.size():
		if screen_ppd <= float(ppds[i]) * max_stretch:
			return i
	return ppds.size() - 1


## One tile's lon/lat rect (origin at its south-west corner): the grid starts at the extent's
## north-west corner and the last column and row are short, as the bake cut them. Pure.
static func tile_rect(bounds: Rect2, ppd: float, tile: int, width: int, height: int,
		tx: int, ty: int) -> Rect2:
	var w_px := mini(tile, width - tx * tile)
	var h_px := mini(tile, height - ty * tile)
	var lon0 := bounds.position.x + float(tx * tile) / ppd
	var lat1 := bounds.end.y - float(ty * tile) / ppd
	return Rect2(lon0, lat1 - float(h_px) / ppd, float(w_px) / ppd, float(h_px) / ppd)


## The tiles a lon/lat view touches, as (tx, ty), grown by `ring` tiles each way. Pure.
static func tiles_in(view: Rect2, bounds: Rect2, ppd: float, tile: int, cols: int, rows: int,
		ring := 0) -> Array[Vector2i]:
	var deg := float(tile) / ppd
	var tx0 := floori((view.position.x - bounds.position.x) / deg) - ring
	var tx1 := floori((view.end.x - bounds.position.x) / deg) + ring
	var ty0 := floori((bounds.end.y - view.end.y) / deg) - ring
	var ty1 := floori((bounds.end.y - view.position.y) / deg) + ring
	var out: Array[Vector2i] = []
	for ty in range(maxi(ty0, 0), mini(ty1, rows - 1) + 1):
		for tx in range(maxi(tx0, 0), mini(tx1, cols - 1) + 1):
			out.append(Vector2i(tx, ty))
	return out


func ppds() -> Array:
	var out := []
	for lv in levels:
		out.append(float(lv["px_per_deg"]))
	return out


## One frame on: what was drawn before now is what the LRU may drop.
func next_frame() -> void:
	_frame += 1


func cached_count() -> int:
	return _cache.size()


func is_cached(level: int, tx: int, ty: int) -> bool:
	var lv: Dictionary = levels[level]
	return _cache.has(_key(level, _offset(lv, tx, ty)))


## The decoded tile, or null if it is not (yet) in the cache.
func texture_of(level: int, tx: int, ty: int) -> ImageTexture:
	var entry = _cache.get(_key(level, _offset(levels[level], tx, ty)))
	return null if entry == null else entry["tex"]


## Draws what is decoded of the levels from the first finer one up to the wanted one (the
## coarser ones are the fallback while the wanted tiles arrive), and decodes ONE missing
## wanted tile. True while wanted tiles are still missing, so the caller draws again.
func draw(canvas: CanvasItem, view: Rect2, want: int, alpha: float, to_screen: Callable) -> bool:
	next_frame()
	if want < 0 or levels.is_empty():
		return false
	for level in range(0, want + 1):
		_draw_level(canvas, level, view, alpha, to_screen)
	return decode_next(want, view)


func _draw_level(canvas: CanvasItem, level: int, view: Rect2, alpha: float, to_screen: Callable) -> void:
	var lv: Dictionary = levels[level]
	var ppd := float(lv["px_per_deg"])
	var tint := Color(1.0, 1.0, 1.0, alpha)
	for t in tiles_in(view, bounds, ppd, tile_px, int(lv["cols"]), int(lv["rows"])):
		var entry = _cache.get(_key(level, _offset(lv, t.x, t.y)))
		if entry == null:
			continue
		entry["used"] = _frame
		var r := tile_rect(bounds, ppd, tile_px, int(lv["width"]), int(lv["height"]), t.x, t.y)
		var tl: Vector2 = to_screen.call(r.position.x, r.end.y)
		var br: Vector2 = to_screen.call(r.end.x, r.position.y)
		canvas.draw_texture_rect(entry["tex"], Rect2(tl, br - tl), false, tint)


## The nearest missing tile of the wanted level, visible ones before the ring. One decode.
func decode_next(level: int, view: Rect2) -> bool:
	_cap = maxi(CACHE_MAX, _needed(view, level) + CACHE_SLACK)
	var lv: Dictionary = levels[level]
	var ppd := float(lv["px_per_deg"])
	var cols := int(lv["cols"])
	var rows := int(lv["rows"])
	var inside := tiles_in(view, bounds, ppd, tile_px, cols, rows)
	var missing: Array[Vector2i] = []
	for t in tiles_in(view, bounds, ppd, tile_px, cols, rows, 1):
		var key := _key(level, _offset(lv, t.x, t.y))
		if not _cache.has(key) and not _failed.has(key):
			missing.append(t)
	if missing.is_empty():
		return false
	var centre := view.get_center()
	var by_distance := func(a: Vector2i, b: Vector2i) -> bool:
		var ia := inside.has(a)
		if ia != inside.has(b):
			return ia
		return _centre_of(lv, a).distance_squared_to(centre) < _centre_of(lv, b).distance_squared_to(centre)
	missing.sort_custom(by_distance)
	decode_tile(level, missing[0].x, missing[0].y)
	return missing.size() > 1


## Every tile the view touches at any drawn level (0 to `want`), prefetch ring included.
func _needed(view: Rect2, want: int) -> int:
	var n := 0
	for level in range(0, want + 1):
		var lv: Dictionary = levels[level]
		n += tiles_in(view, bounds, float(lv["px_per_deg"]), tile_px, int(lv["cols"]), int(lv["rows"]), 1).size()
	return n


## The cache's current cap, for the probe and the tests.
func cap() -> int:
	return _cap


func _centre_of(lv: Dictionary, t: Vector2i) -> Vector2:
	return tile_rect(bounds, float(lv["px_per_deg"]), tile_px, int(lv["width"]), int(lv["height"]), t.x, t.y).get_center()


## Reads and decodes one tile into the cache (the one-a-frame budget is the caller's).
func decode_tile(level: int, tx: int, ty: int) -> void:
	var lv: Dictionary = levels[level]
	var entry: Array = lv["tiles"][ty * int(lv["cols"]) + tx]
	var key := _key(level, int(entry[0]))
	var tex := _read_tile(level, String(lv["file"]), int(entry[0]), int(entry[1]))
	if tex == null:
		_failed[key] = true
		return
	decodes += 1
	_cache[key] = {"tex": tex, "used": _frame}
	_evict()


func _read_tile(level: int, file: String, offset: int, length: int) -> ImageTexture:
	if not _files.has(level):
		# Never a null handle in the dictionary: a failed open is tried again, not cached.
		var opened := FileAccess.open(_pack_dir + file, FileAccess.READ)
		if opened == null:
			push_warning("ground pack %s could not be opened; the base ground stays" % file)
			return null
		_files[level] = opened
	var f: FileAccess = _files[level]
	f.seek(offset)
	var bytes := f.get_buffer(length)
	var image := Image.new()
	if bytes.size() != length or image.load_webp_from_buffer(bytes) != OK:
		push_warning("ground tile at %s:%d could not be decoded" % [file, offset])
		return null
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## Over CACHE_MAX, drops the least recently drawn tile, never one drawn this frame.
func _evict() -> void:
	while _cache.size() > _cap:
		var oldest := -1
		var oldest_used := _frame
		for k: int in _cache:
			if int(_cache[k]["used"]) < oldest_used:
				oldest_used = int(_cache[k]["used"])
				oldest = k
		if oldest == -1:
			return
		_cache.erase(oldest)


func _offset(lv: Dictionary, tx: int, ty: int) -> int:
	return int((lv["tiles"][ty * int(lv["cols"]) + tx] as Array)[0])


func _key(level: int, offset: int) -> int:
	return level * 100_000_000 + offset
