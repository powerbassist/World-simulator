extends SceneTree

## Headless test: godot --headless --script res://tests/test_ground_pyramid.gd
## Non-zero exit on any failure.
##
## V5.4b, the ground's tile pyramid. The pixels are screenshot.gd's job; what the suite can
## pin is every silent failure the loader carries: a level picked off the project's own
## softness rule, tiles that do not tile the extent (a seam, a hole), a tile decoded at a
## size the grid does not claim, a pack that no longer matches its index, an alignment off
## by a tile or a flipped row (the relief drawn at the wrong place), an LRU that grows
## without bound or drops what the frame is drawing, and a decode budget of more than one
## tile a frame.

const GroundPyramid = preload("res://src/ui/ground_pyramid.gd")
const MapGround = preload("res://src/ui/map_ground.gd")

## map_view.BASE_SCALE, restated as test_map_ground does: the level is picked off screen px
## per degree, which is this times the zoom.
const BASE_SCALE := 12.0

var _failures: Array[String] = []


func _init() -> void:
	var pyr = GroundPyramid.load_index()
	if pyr == null:
		_failures.append("the pyramid index did not load from bytes")
		_finish()
		return
	_check_index(pyr)
	_check_level_pick(pyr)
	_check_tiles_tile_the_extent(pyr)
	_check_view_tiles(pyr)
	_check_packs(pyr)
	_check_decode_sizes(pyr)
	_check_alignment(pyr)
	_check_one_decode_a_frame()
	_check_lru()
	_check_missing_index()
	_check_fade_guard()
	_check_cap_at_4k()
	_check_broken_packs()
	_check_failed_open_is_not_cached()
	_check_tiles_only_where_the_base_is_opaque()
	_finish()


func _check_index(pyr) -> void:
	if pyr.ppds() != [128.0, 240.0]:
		_failures.append("levels are %s, want the 128 and 240 px/deg levels" % [pyr.ppds()])
	if pyr.bounds != MapGround.bounds():
		_failures.append("the pyramid's extent %s is not the ground's %s: the tiles would be drawn off the coast" % [pyr.bounds, MapGround.bounds()])
	if pyr.tile_px != 512:
		_failures.append("tile size is %d, the loader and the bake agree on 512" % pyr.tile_px)


## The level is the coarsest one not stretched past BAND_UPSCALE_END (2x): the base ground to
## zoom 10, 128 to zoom 21.3, 240 beyond. A moved threshold is a change in how soft the
## relief may look and wants a frame, so it is pinned at both sides of each edge.
func _check_level_pick(pyr) -> void:
	var ppds: Array = pyr.ppds()
	var stretch: float = MapGround.BAND_UPSCALE_END
	var cases := [[1.0, -1], [8.0, -1], [10.0, -1], [10.1, 0], [16.0, 0], [21.0, 0], [21.5, 1], [32.0, 1], [64.0, 1]]
	for c in cases:
		var got: int = GroundPyramid.level_for(float(c[0]) * BASE_SCALE, ppds, stretch)
		if got != int(c[1]):
			_failures.append("zoom %s picks level %d, want %d" % [c[0], got, c[1]])
	var last := -1
	for step in 641:
		var level: int = GroundPyramid.level_for(float(step) * 0.1 * BASE_SCALE, ppds, stretch)
		if level < last:
			_failures.append("the level falls from %d to %d as the zoom grows (zoom %f)" % [last, level, step * 0.1])
			return
		last = level


## Every level's tiles are the extent exactly once: their areas sum to it, the first starts at
## the north-west corner, the last ends at the south-east, and the short last column and row
## are 256 px (10 496 and 6 400 are not multiples of 512).
func _check_tiles_tile_the_extent(pyr) -> void:
	for level in pyr.levels.size():
		var lv: Dictionary = pyr.levels[level]
		var ppd := float(lv["px_per_deg"])
		var cols := int(lv["cols"])
		var rows := int(lv["rows"])
		if (lv["tiles"] as Array).size() != cols * rows:
			_failures.append("level %d has %d table rows, want %d x %d" % [level, (lv["tiles"] as Array).size(), cols, rows])
			continue
		var area := 0.0
		for ty in rows:
			for tx in cols:
				var r: Rect2 = GroundPyramid.tile_rect(pyr.bounds, ppd, pyr.tile_px, int(lv["width"]), int(lv["height"]), tx, ty)
				area += r.size.x * r.size.y
		if absf(area - pyr.bounds.size.x * pyr.bounds.size.y) > 0.01:
			_failures.append("level %d tiles cover %f deg2, the extent is %f" % [level, area, pyr.bounds.size.x * pyr.bounds.size.y])
		var first: Rect2 = GroundPyramid.tile_rect(pyr.bounds, ppd, pyr.tile_px, int(lv["width"]), int(lv["height"]), 0, 0)
		if not is_equal_approx(first.position.x, pyr.bounds.position.x) or not is_equal_approx(first.end.y, pyr.bounds.end.y):
			_failures.append("level %d tile 0,0 is not the north-west corner: %s" % [level, first])
		var last: Rect2 = GroundPyramid.tile_rect(pyr.bounds, ppd, pyr.tile_px, int(lv["width"]), int(lv["height"]), cols - 1, rows - 1)
		if not is_equal_approx(last.end.x, pyr.bounds.end.x) or not is_equal_approx(last.position.y, pyr.bounds.position.y):
			_failures.append("level %d last tile is not the south-east corner: %s" % [level, last])


func _check_view_tiles(pyr) -> void:
	var lv: Dictionary = pyr.levels[1]
	var ppd := float(lv["px_per_deg"])
	var cols := int(lv["cols"])
	var rows := int(lv["rows"])
	var whole := GroundPyramid.tiles_in(pyr.bounds, pyr.bounds, ppd, pyr.tile_px, cols, rows)
	if whole.size() != cols * rows:
		_failures.append("the whole extent touches %d tiles, want %d" % [whole.size(), cols * rows])
	var tiny := Rect2(2.3, 48.8, 0.01, 0.01)
	var one := GroundPyramid.tiles_in(tiny, pyr.bounds, ppd, pyr.tile_px, cols, rows)
	if one.size() != 1:
		_failures.append("a view inside one tile touches %d" % one.size())
	elif not GroundPyramid.tile_rect(pyr.bounds, ppd, pyr.tile_px, int(lv["width"]), int(lv["height"]), one[0].x, one[0].y).has_point(tiny.position):
		_failures.append("the tile found for Paris does not contain Paris: %s" % [one])
	if GroundPyramid.tiles_in(tiny, pyr.bounds, ppd, pyr.tile_px, cols, rows, 1).size() != 9:
		_failures.append("a ring of one around a mid-extent tile is not 3 x 3")
	if not GroundPyramid.tiles_in(Rect2(100.0, 10.0, 5.0, 5.0), pyr.bounds, ppd, pyr.tile_px, cols, rows).is_empty():
		_failures.append("a view outside the extent still wants tiles")


## The pack and its index agree: every [offset, length] lies inside the file and opens on a
## whole WebP (RIFF magic, its own size field), so a shifted offset fails here and not as a
## garbled tile in the game (tools/ground_generate.py --check does the same at bake time).
func _check_packs(pyr) -> void:
	for lv: Dictionary in pyr.levels:
		var f := FileAccess.open(GroundPyramid.PACK_DIR + String(lv["file"]), FileAccess.READ)
		if f == null:
			_failures.append("pack %s did not open" % lv["file"])
			continue
		var seen := {}
		for entry: Array in lv["tiles"]:
			var off := int(entry[0])
			var len := int(entry[1])
			if seen.has(off):
				continue
			seen[off] = true
			if off < 0 or len <= 0 or off + len > f.get_length():
				_failures.append("%s tile [%d, %d] is outside the %d byte pack" % [lv["file"], off, len, f.get_length()])
				continue
			f.seek(off)
			var head := f.get_buffer(12)
			if head.slice(0, 4).get_string_from_ascii() != "RIFF" or head.slice(8, 12).get_string_from_ascii() != "WEBP" or head.decode_u32(4) + 8 != len:
				_failures.append("%s tile [%d, %d] is not a whole WebP" % [lv["file"], off, len])


## A tile decodes to the size its grid cell claims, the short last column and row included:
## a texture of another size would be stretched over its cell, a seam at every tile.
func _check_decode_sizes(pyr) -> void:
	for level in pyr.levels.size():
		var lv: Dictionary = pyr.levels[level]
		var cols := int(lv["cols"])
		var rows := int(lv["rows"])
		for t in [Vector2i(0, 0), Vector2i(cols - 1, 0), Vector2i(0, rows - 1), Vector2i(cols - 1, rows - 1), Vector2i(cols / 2, rows / 2)]:
			pyr.decode_tile(level, t.x, t.y)
			var tex: ImageTexture = pyr.texture_of(level, t.x, t.y)
			if tex == null:
				_failures.append("level %d tile %s did not decode" % [level, t])
				continue
			var want_w := mini(pyr.tile_px, int(lv["width"]) - t.x * pyr.tile_px)
			var want_h := mini(pyr.tile_px, int(lv["height"]) - t.y * pyr.tile_px)
			if tex.get_width() != want_w or tex.get_height() != want_h:
				_failures.append("level %d tile %s is %dx%d, its cell is %dx%d" % [level, t, tex.get_width(), tex.get_height(), want_w, want_h])
			if not tex.get_image().has_mipmaps():
				_failures.append("level %d tile %s has no mipmaps: it shimmers when minified" % [level, t])


## The tile drawn at a place IS the relief of that place: a tile over the Alps, downsampled to
## 8 x 8, matches the base ground over the same rectangle and does not match it flipped. A
## row counted from the wrong end, or one tile off, fails here.
func _check_alignment(pyr) -> void:
	var base: Image = MapGround.texture().get_image()
	var lv: Dictionary = pyr.levels[0]
	var ppd := float(lv["px_per_deg"])
	var tiles := GroundPyramid.tiles_in(Rect2(7.0, 45.0, 0.1, 0.1), pyr.bounds, ppd, pyr.tile_px, int(lv["cols"]), int(lv["rows"]))
	var t: Vector2i = tiles[0]
	pyr.decode_tile(0, t.x, t.y)
	var tile: Image = pyr.texture_of(0, t.x, t.y).get_image()
	var r: Rect2 = GroundPyramid.tile_rect(pyr.bounds, ppd, pyr.tile_px, int(lv["width"]), int(lv["height"]), t.x, t.y)
	var ext: Rect2 = pyr.bounds
	var base_ppd: float = float(MapGround.sidecar()["width"]) / ext.size.x
	var x0: float = (r.position.x - ext.position.x) * base_ppd
	var y0: float = (ext.end.y - r.end.y) * base_ppd
	var w: float = r.size.x * base_ppd
	var h: float = r.size.y * base_ppd
	var straight := 0.0
	var flipped := 0.0
	for j in 8:
		for i in 8:
			var a := _lum(tile, (float(i) + 0.5) / 8.0, (float(j) + 0.5) / 8.0)
			var b := _lum_at(base, x0, y0, w, h, (float(i) + 0.5) / 8.0, (float(j) + 0.5) / 8.0)
			var c := _lum_at(base, x0, y0, w, h, (float(i) + 0.5) / 8.0, 1.0 - (float(j) + 0.5) / 8.0)
			straight += absf(a - b)
			flipped += absf(a - c)
	if straight > flipped * 0.7:
		_failures.append("the tile over the Alps does not match the base ground there (diff %f, flipped %f): the grid is off by a row or a tile" % [straight / 64.0, flipped / 64.0])


func _lum(img: Image, u: float, v: float) -> float:
	var c := img.get_pixel(clampi(int(u * img.get_width()), 0, img.get_width() - 1), clampi(int(v * img.get_height()), 0, img.get_height() - 1))
	return 0.299 * c.r + 0.587 * c.g + 0.114 * c.b


func _lum_at(img: Image, x0: float, y0: float, w: float, h: float, u: float, v: float) -> float:
	var c := img.get_pixel(clampi(int(x0 + u * w), 0, img.get_width() - 1), clampi(int(y0 + v * h), 0, img.get_height() - 1))
	return 0.299 * c.r + 0.587 * c.g + 0.114 * c.b


## One decode a frame, nearest the view's centre first, and "more to do" while tiles remain.
func _check_one_decode_a_frame() -> void:
	var pyr = GroundPyramid.load_index()
	var lv: Dictionary = pyr.levels[1]
	var ppd := float(lv["px_per_deg"])
	var view := Rect2(5.0, 44.0, 6.0, 4.0)
	var inside := GroundPyramid.tiles_in(view, pyr.bounds, ppd, pyr.tile_px, int(lv["cols"]), int(lv["rows"]))
	if inside.size() < 4:
		_failures.append("the test view should touch several tiles, it touches %d" % inside.size())
	var more: bool = pyr.decode_next(1, view)
	if pyr.decodes != 1:
		_failures.append("one pass decoded %d tiles, the budget is one" % pyr.decodes)
	if not more:
		_failures.append("a view with several missing tiles reported nothing left to do")
	var centre := view.get_center()
	var nearest: Vector2i = inside[0]
	for t in inside:
		var rt: Rect2 = GroundPyramid.tile_rect(pyr.bounds, ppd, pyr.tile_px, int(lv["width"]), int(lv["height"]), t.x, t.y)
		var rn: Rect2 = GroundPyramid.tile_rect(pyr.bounds, ppd, pyr.tile_px, int(lv["width"]), int(lv["height"]), nearest.x, nearest.y)
		if rt.get_center().distance_to(centre) < rn.get_center().distance_to(centre):
			nearest = t
	if not pyr.is_cached(1, nearest.x, nearest.y):
		_failures.append("the first decode was not the tile nearest the view's centre %s" % [nearest])
	var guard := 0
	while pyr.decode_next(1, view) and guard < 200:
		guard += 1
	if guard >= 200:
		_failures.append("the decode loop never ran out of missing tiles")
	if pyr.decode_next(1, view):
		_failures.append("every wanted tile is cached and decode_next still reports more")


## The LRU is bounded, drops the least recently drawn, and never drops a tile of this frame.
func _check_lru() -> void:
	var pyr = GroundPyramid.load_index()
	var lv: Dictionary = pyr.levels[1]
	var distinct: Array[Vector2i] = []
	var seen := {}
	for ty in int(lv["rows"]):
		for tx in int(lv["cols"]):
			var off: int = (lv["tiles"][ty * int(lv["cols"]) + tx] as Array)[0]
			if not seen.has(off):
				seen[off] = true
				distinct.append(Vector2i(tx, ty))
	var want := GroundPyramid.CACHE_MAX + 12
	if distinct.size() < want:
		_failures.append("the pyramid has only %d distinct tiles, the LRU test wants %d" % [distinct.size(), want])
		return
	for i in want:
		pyr.next_frame()
		pyr.decode_tile(1, distinct[i].x, distinct[i].y)
	if pyr.cached_count() > GroundPyramid.CACHE_MAX:
		_failures.append("the cache holds %d tiles, the bound is %d" % [pyr.cached_count(), GroundPyramid.CACHE_MAX])
	if pyr.is_cached(1, distinct[0].x, distinct[0].y):
		_failures.append("the least recently drawn tile survived the eviction")
	if not pyr.is_cached(1, distinct[want - 1].x, distinct[want - 1].y):
		_failures.append("the tile decoded last was evicted")
	# A view that needs more than the bound in ONE frame keeps them all: dropping what it is
	# drawing would decode and drop the same tile every frame.
	var one_frame = GroundPyramid.load_index()
	one_frame.next_frame()
	for i in GroundPyramid.CACHE_MAX + 4:
		one_frame.decode_tile(1, distinct[i].x, distinct[i].y)
	if one_frame.cached_count() != GroundPyramid.CACHE_MAX + 4:
		_failures.append("tiles of the current frame were evicted: %d kept of %d" % [one_frame.cached_count(), GroundPyramid.CACHE_MAX + 4])


## A missing or malformed index is no pyramid, never an error: the base ground stays at every zoom.
func _check_missing_index() -> void:
	if GroundPyramid.load_index("res://assets/map/not_there.json") != null:
		_failures.append("a missing index loaded")
	var bad := "user://ground_pyramid_bad.json"
	var f := FileAccess.open(bad, FileAccess.WRITE)
	f.store_string("{\"levels\": 3}")
	f.close()
	if GroundPyramid.load_index(bad) != null:
		_failures.append("a malformed index loaded")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(bad))


## The fade to paper is the fallback of a ground without tiles, and a guard past MAX_ZOOM 32
## with them: 0 across every zoom the player can reach.
func _check_fade_guard() -> void:
	for z in [1.0, 8.0, 16.0, 32.0]:
		if MapGround.flat_for(z, true) != 0.0:
			_failures.append("the ground fades to paper at zoom %s although the tiles cover it" % z)
	if MapGround.flat_for(8.0, false) != 0.0 or MapGround.flat_for(16.0, false) != 1.0 or MapGround.flat_for(32.0, false) != 1.0:
		_failures.append("without tiles the ground does not fade to paper from 8 to 16")
	if MapGround.flat_for(64.0, true) != 1.0:
		_failures.append("the guard past the 240 level does not reach paper")


## Pass 2, take 2: at 3840x2160 a view needs more tiles than CACHE_MAX (48), the ring included, and
## the ring is not drawn, so its stamps go stale. The cap is sized from the view, so the settling
## pass decodes every tile ONCE: none is evicted and decoded again, and it ends.
func _check_cap_at_4k() -> void:
	var pyr = GroundPyramid.load_index()
	for zoom in [10.1, 16.0]:
		var ppd: float = BASE_SCALE * float(zoom)
		var view := Rect2(8.0 - 3840.0 / ppd / 2.0, 46.5 - 2160.0 / ppd / 2.0, 3840.0 / ppd, 2160.0 / ppd)
		var want: int = GroundPyramid.level_for(ppd, pyr.ppds(), MapGround.BAND_UPSCALE_END)
		var needed: int = pyr._needed(view, want)
		var steps := 0
		pyr.next_frame()
		while pyr.decode_next(want, view) and steps < 500:
			pyr.next_frame()
			steps += 1
		if steps >= 500:
			_failures.append("zoom %s at 4K: the decode pass never settled (a tile is decoded again every frame)" % zoom)
		if pyr.cap() < needed:
			_failures.append("zoom %s at 4K: the cap %d is under the %d tiles the view needs" % [zoom, pyr.cap(), needed])
		if pyr.decodes != pyr.cached_count():
			_failures.append("zoom %s at 4K: %d decodes for %d cached tiles, a tile was decoded twice" % [zoom, pyr.decodes, pyr.cached_count()])
		if zoom == 10.1 and needed <= GroundPyramid.CACHE_MAX:
			_failures.append("a 4K view at zoom 10.1 needs %d tiles, not over the fixed 48 this test is about" % needed)


## Pass 2, take 3: an index whose pack is missing, too short or whose fields are gone is no
## pyramid, so the ground keeps its paper fade rather than a smear at zoom 32.
func _check_broken_packs() -> void:
	var good := JSON.parse_string(FileAccess.get_file_as_string(GroundPyramid.INDEX_PATH)) as Dictionary
	var cases := {
		"a missing pack": func(d: Dictionary): d["levels"][1]["file"] = "no_such_pack.gpack",
		"a pack shorter than its last tile": func(d: Dictionary): d["levels"][0]["file"] = "ground_pyramid.json",
		"a level without tiles": func(d: Dictionary): d["levels"][0].erase("tiles"),
		"an index without its extent": func(d: Dictionary): d.erase("lon_min"),
	}
	for name in cases:
		var d: Dictionary = good.duplicate(true)
		(cases[name] as Callable).call(d)
		var path := "user://ground_pyramid_case.json"
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(JSON.stringify(d))
		f.close()
		if GroundPyramid.load_index(path) != null:
			_failures.append("%s: the index still loaded, the paper fade would be dropped over a broken ground" % name)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if GroundPyramid.load_index() == null:
		_failures.append("the shipped index no longer loads")


## A pack that fails to open is not cached as a null handle: once it can be opened the level works.
func _check_failed_open_is_not_cached() -> void:
	var pyr = GroundPyramid.load_index()
	pyr._files.clear()
	pyr._pack_dir = "res://assets/map/no_such_folder/"
	pyr.decode_tile(0, 0, 0)
	if pyr._files.has(0):
		_failures.append("a failed open of a pack was kept in the file table, the level can never reopen")
	pyr._pack_dir = GroundPyramid.PACK_DIR
	pyr._failed.clear()
	pyr.decode_tile(0, 0, 0)
	if pyr.cached_count() != 1:
		_failures.append("the pack opened late and its tile still did not decode")


## Pass 2, nit 4: the finer tiles are drawn over the base ground, so they must only exist where
## the base is already opaque, or the two stack as 1-(1-a)^2. The photo band ends below the first
## zoom a level is picked.
func _check_tiles_only_where_the_base_is_opaque() -> void:
	var z := 1.0
	while z <= 32.0:
		if GroundPyramid.level_for(BASE_SCALE * z, [128.0, 240.0], MapGround.BAND_UPSCALE_END) >= 0 and MapGround.band_alpha(z, BASE_SCALE) < 1.0:
			_failures.append("zoom %s draws tiles while the base ground is translucent (alpha %s)" % [z, MapGround.band_alpha(z, BASE_SCALE)])
		z += 0.1


func _finish() -> void:
	if _failures.is_empty():
		print("test_ground_pyramid: OK")
		quit(0)
	else:
		for f in _failures:
			print("FAIL: ", f)
		quit(1)
