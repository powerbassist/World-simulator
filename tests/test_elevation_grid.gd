extends SceneTree

## Headless test: godot --headless --script res://tests/test_elevation_grid.gd
## Non-zero exit on any failure.
##
## V5.4d's elevation grid (data/network/elevation_1m.*, tools/ground_generate.py --elevation).
## Nothing in src/ reads it yet, so this is the loader its reader will follow: a PNG read as
## bytes (its .import says "keep"), grey + alpha, whose decoded bytes ARE the uint16 little-endian grid (grey the low
## byte), row 0 southmost. Pinned: the file's size and checksum, the decoded grid's checksum
## (an engine or encoder change that moves one height fails here), and places that catch a
## flipped row or swapped bytes.
## A reader must never convert() or premultiply the image: grey and alpha are two halves of one
## number, and either would change heights without an error.

const GRID := "res://data/network/elevation_1m"
const PACK_BYTES := 3714723
const PACK_SHA256 := "0b003dd503cf440024442de4dd08791160d7d28e4dfede68b290f970fa37b3fa"
const GRID_SHA256 := "cff843994cdf206faf89d95c3c917905e29e23c221d3d61d152ba760dab4c397"
const WATER := 65535

var _failures: Array[String] = []


func _init() -> void:
	_check_grid()
	for f in _failures:
		printerr("FAIL: ", f)
	if _failures.is_empty():
		print("test_elevation_grid: OK")
	quit(0 if _failures.is_empty() else 1)


func _check_grid() -> void:
	var meta = JSON.parse_string(FileAccess.get_file_as_string(GRID + ".json"))
	if typeof(meta) != TYPE_DICTIONARY:
		_failures.append("elevation_1m.json did not read")
		return
	var w := int(meta["w"])
	var h := int(meta["h"])
	var step := float(meta["step"])
	_expect(w == 4920 and h == 3000, "grid is %d x %d" % [w, h])
	_expect(is_equal_approx(step, 1.0 / 60.0), "not a 1' grid")
	# lon0 / lat0 are the first cell's centre, half a step inside the box's corner.
	_expect(is_equal_approx(float(meta["lon0"]) - step / 2.0, -31.0), "west edge moved")
	_expect(is_equal_approx(float(meta["lat0"]) - step / 2.0, 28.0), "south edge moved")
	_expect(FileAccess.get_file_as_string(GRID + ".png.import").contains('importer="keep"'), "the png is imported, not kept")
	var bytes := FileAccess.get_file_as_bytes(GRID + ".png")
	_expect(bytes.size() == PACK_BYTES, "pack is %d bytes" % bytes.size())
	_expect(_sha256(bytes) == PACK_SHA256, "pack checksum is %s" % _sha256(bytes))
	var img := Image.new()
	if img.load_png_from_buffer(bytes) != OK:
		_failures.append("pack did not decode as PNG")
		return
	_expect(img.get_width() == w and img.get_height() == h, "decoded size %s" % img.get_size())
	_expect(img.get_format() == Image.FORMAT_LA8, "decoded format %d" % img.get_format())
	var grid := img.get_data()
	if grid.size() != w * h * 2:
		_failures.append("decoded %d bytes" % grid.size())
		return
	_expect(_sha256(grid) == GRID_SHA256, "grid checksum is %s" % _sha256(grid))
	# [i, j, the centre's lon, lat, value]: the cell is picked by index and its centre pinned as
	# lon0 + i * step, lat0 + j * step, so a grid shifted by half a cell fails. Value is
	# metres / 10 + 100. Water: the sea, the Caspian, Lake Geneva, Balaton. Land below sea level
	# inside the coast stays land: a Dutch polder, the Caspian lowland.
	for p in [
		[2271, 1069, 6.858333, 45.825000, 501], [4406, 921, 42.441667, 43.358333, 626],
		[2001, 1251, 2.358333, 48.858333, 104], [2040, 1620, 3.008333, 55.008333, WATER],
		[4860, 900, 50.008333, 43.008333, WATER], [2250, 1107, 6.508333, 46.458333, WATER],
		[2924, 1131, 17.741667, 46.858333, WATER], [2103, 1429, 4.058333, 51.825000, 99],
		[4695, 1050, 47.258333, 45.508333, 97],
	]:
		var lon: float = float(meta["lon0"]) + p[0] * step
		var lat: float = float(meta["lat0"]) + p[1] * step
		_expect(absf(lon - p[2]) < 0.00001 and absf(lat - p[3]) < 0.00001, "cell %d,%d is centred at %f, %f" % [p[0], p[1], lon, lat])
		var v := grid.decode_u16((p[1] * w + p[0]) * 2)
		_expect(v == p[4], "%.2f E %.2f N reads %d, not %d" % [lon, lat, v, p[4]])


func _sha256(data: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(data)
	return ctx.finish().hex_encode()


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failures.append(what)
