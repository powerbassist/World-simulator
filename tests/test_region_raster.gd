extends SceneTree

## Headless test: godot --headless --script res://tests/test_region_raster.gd
## Non-zero exit on any failure.
##
## V5.4d's region raster (data/network/regions_1m.*, tools/region_raster.py): the region of
## every cell centre of the 1' grid, baked so nothing has to cast a ray per cell at run time.
## It is read as the elevation grid is: a PNG kept as bytes, grey + alpha, whose decoded bytes
## ARE the uint16 little-endian grid, row 0 southmost. 0 is no region; k is region_ids[k - 1].
## Never convert() or premultiply the image: grey and alpha are two halves of one number.
##
## The rule is Region.region_at_lonlat's, so the check is that function itself, asked both ways
## at cells all over the grid and at cells beside the rings' own vertices. One difference is
## allowed, the bake's fringe: a LAND cell (elevation_1m not water) the rings leave without a
## region may read the nearest region it walks to over its own land (tools/region_raster.py
## fill_fringe; the blob rule is re-derived by its --check in CI, not here). Never the reverse, never on water, and only a
## region the cell's own neighbourhood holds: a blob is at most 50 cells, so the region it took
## holds a cell within FRINGE_REACH cells of it.
##
## The fringe DEPENDS ON elevation_1m (its water): a re-bake of that grid can move the fringe, so
## it is followed by a re-bake of this one and new pins here (the checksums, FRINGE_FILLED).

const DataLoader = preload("res://src/core/data_loader.gd")
const GeoLoader = preload("res://src/core/loaders/geo_loader.gd")
const Region = preload("res://src/core/region.gd")

const GRID := "res://data/network/regions_1m"
const ELEVATION := "res://data/network/elevation_1m.png"
const WATER := 65535  # tools/grid_rule.py WATER: the elevation grid's water cell
const PACK_BYTES := 185459
const PACK_SHA256 := "d52fe44c9d8523def3d9c05f79ef70fd9b5e592894d3b413c3775442ec22338c"
const GRID_SHA256 := "fa17a1f98347f044831b41e95b7f96f0f2b3361a46ac0ae7b7fc6eed7bd995f7"
const FRINGE_FILLED := 32357
const FRINGE_REACH := 51  # tools/region_raster.py FRINGE_MAX + 1: the walk's longest reach
const SEED := 541
const ANY_CELLS := 1500
const EDGE_CELLS := 1500

var _failures: Array[String] = []
var _rings: Dictionary = {}
var _grid := PackedByteArray()
var _elevation := PackedByteArray()
var _ids: Array = []
var _w := 0
var _h := 0
var _lon0 := 0.0
var _lat0 := 0.0
var _step := 0.0
var _fringe_seen := 0


func _init() -> void:
	if _load():
		_check_samples()
	for f in _failures.slice(0, 20):
		printerr("FAIL: ", f)
	if _failures.is_empty():
		print("test_region_raster: OK")
	else:
		printerr("test_region_raster: %d failures" % _failures.size())
	quit(0 if _failures.is_empty() else 1)


func _load() -> bool:
	var loader := DataLoader.new()
	GeoLoader.load_geo(loader, "res://data/geo/regions.geojson", loader.region_features, true, loader.region_rings)
	_rings = loader.region_rings
	var meta = JSON.parse_string(FileAccess.get_file_as_string(GRID + ".json"))
	if typeof(meta) != TYPE_DICTIONARY:
		_failures.append("regions_1m.json did not read")
		return false
	var keys: Array = meta.keys()
	keys.sort()
	# A missing key read below would be a script error, which in _init never reaches quit().
	if keys != ["fringe_filled", "h", "lat0", "lon0", "region_ids", "step", "w"]:
		_failures.append("sidecar keys are %s" % [keys])
		return false
	_w = int(meta["w"])
	_h = int(meta["h"])
	_lon0 = float(meta["lon0"])
	_lat0 = float(meta["lat0"])
	_step = float(meta["step"])
	_ids = meta["region_ids"]
	_expect(int(meta["fringe_filled"]) == FRINGE_FILLED, "fringe cells filled: %s" % meta["fringe_filled"])
	# The elevation grid's own numbers (tests/test_elevation_grid.gd): one grid, two files.
	_expect(_w == 4920 and _h == 3000, "grid is %d x %d" % [_w, _h])
	_expect(is_equal_approx(_step, 1.0 / 60.0), "not a 1' grid")
	_expect(is_equal_approx(_lon0 - _step / 2.0, -31.0), "west edge moved")
	_expect(is_equal_approx(_lat0 - _step / 2.0, 28.0), "south edge moved")
	var want: Array = _rings.keys()
	want.sort()
	_expect(_ids == want, "region_ids are not the loader's regions, sorted")
	_expect(FileAccess.get_file_as_string(GRID + ".png.import").contains('importer="keep"'), "the png is imported, not kept")
	var bytes := FileAccess.get_file_as_bytes(GRID + ".png")
	_expect(bytes.size() == PACK_BYTES, "pack is %d bytes" % bytes.size())
	_expect(_sha256(bytes) == PACK_SHA256, "pack checksum is %s" % _sha256(bytes))
	var img := Image.new()
	if img.load_png_from_buffer(bytes) != OK:
		_failures.append("pack did not decode as PNG")
		return false
	_expect(img.get_width() == _w and img.get_height() == _h, "decoded size %s" % img.get_size())
	_expect(img.get_format() == Image.FORMAT_LA8, "decoded format %d" % img.get_format())
	_grid = img.get_data()
	if _grid.size() != _w * _h * 2:
		_failures.append("decoded %d bytes" % _grid.size())
		return false
	_expect(_sha256(_grid) == GRID_SHA256, "grid checksum is %s" % _sha256(_grid))
	var ground := Image.new()
	if ground.load_png_from_buffer(FileAccess.get_file_as_bytes(ELEVATION)) != OK:
		_failures.append("elevation_1m.png did not decode")
		return false
	_elevation = ground.get_data()
	if _elevation.size() != _grid.size():
		_failures.append("elevation grid holds %d bytes, the region grid %d" % [_elevation.size(), _grid.size()])
		return false
	return true


func _check_samples() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	# Anywhere on the grid, sea included: a region baked as 0 fails as surely as the reverse.
	for n in ANY_CELLS:
		_check_cell(rng.randi_range(0, _w - 1), rng.randi_range(0, _h - 1))
	# Beside the rings' own vertices: borders, coasts and holes, where an offset shows.
	var vertices: Array[Vector2] = []
	for id in _ids:
		for polygon in _rings.get(id, []):
			for ring in polygon:
				for v in ring:
					vertices.append(v)
	for n in EDGE_CELLS:
		var v := vertices[rng.randi_range(0, vertices.size() - 1)]
		_check_cell(
			clampi(roundi((v.x - _lon0) / _step) + rng.randi_range(-1, 1), 0, _w - 1),
			clampi(roundi((v.y - _lat0) / _step) + rng.randi_range(-1, 1), 0, _h - 1))
	# Else the neighbourhood check below never ran: the samples have to meet the fringe.
	_expect(_fringe_seen > 0, "no sampled cell was fringe")
	# Berlin, Vienna, Brussels: enclaves a cast over outer rings alone gives to the host.
	# Rostock: fringe land, outside DE8's ring, baked DE8. Morocco beside Ceuta and Melilla:
	# land of no simulated nation, one blob of millions of cells, stays none.
	for p in [[13.40, 52.52, "DE3"], [16.37, 48.21, "AT13"], [4.35, 50.85, "BE1"], [3.0, 55.0, ""],
			[12.142, 54.092, "DE8"], [-5.36, 35.84, ""], [-2.98, 35.25, ""]]:
		var got := _at(roundi((p[0] - _lon0) / _step), roundi((p[1] - _lat0) / _step))
		_expect(got == p[2], "%.2f E %.2f N reads '%s', not '%s'" % [p[0], p[1], got, p[2]])


## Whether region `id` holds a cell within FRINGE_REACH of (i, j). The cell itself is outside
## every ring, so the segment to such a cell crosses one of id's rings: an edge of id within
## FRINGE_REACH cells (Chebyshev, so sqrt(2) times that as a distance) is the same test, and a
## few thousand segment distances, where asking region_at_lonlat cell by cell cost minutes on a
## failing bake.
func _region_near(i: int, j: int, id: String) -> bool:
	var p := Vector2(_lon0 + i * _step, _lat0 + j * _step)
	var reach := FRINGE_REACH * _step * sqrt(2.0)
	for polygon in _rings.get(id, []):
		for ring in polygon:
			for k in ring.size():  # k - 1 = -1 closes the ring
				if Geometry2D.get_closest_point_to_segment(p, ring[k - 1], ring[k]).distance_to(p) <= reach:
					return true
	return false


func _at(i: int, j: int) -> String:
	var k := _grid.decode_u16((j * _w + i) * 2)
	if k > _ids.size():
		return "index %d of %d" % [k, _ids.size()]
	return "" if k == 0 else String(_ids[k - 1])


func _check_cell(i: int, j: int) -> void:
	var lon := _lon0 + i * _step
	var lat := _lat0 + j * _step
	var want := Region.region_at_lonlat(_rings, lon, lat)
	var got := _at(i, j)
	if want == "" and got != "" and _elevation.decode_u16((j * _w + i) * 2) != WATER:
		_fringe_seen += 1
		_expect(_region_near(i, j, got), "fringe cell %d,%d (%.4f E %.4f N) is '%s', not a region within %d cells" % [
				i, j, lon, lat, got, FRINGE_REACH])
		return  # the fringe (header)
	_expect(got == want, "cell %d,%d (%.4f E %.4f N) is '%s', region_at_lonlat says '%s'" % [i, j, lon, lat, got, want])


func _sha256(data: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(data)
	return ctx.finish().hex_encode()


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failures.append(what)
