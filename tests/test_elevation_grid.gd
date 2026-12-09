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

const GRID := "res://data/network/elevation_1m"
const PACK_BYTES := 3679414
const PACK_SHA256 := "fbcaed5acb8169c28fce1088a175eb9fde7f2e8bdd8fca60c8a724fe3a02597d"
const GRID_SHA256 := "52ab9b36e723c090361804660ae15a765ce4eb4bfa97cdedb0c4597eee17660b"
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
	# [lon, lat, value]: metres / 10 + 100
	for p in [[6.865, 45.833, 501], [42.44, 43.35, 626], [2.355, 48.86, 104], [3.0, 55.0, WATER]]:
		var x := roundi((p[0] - float(meta["lon0"])) / step)
		var y := roundi((p[1] - float(meta["lat0"])) / step)
		var v := grid.decode_u16((y * w + x) * 2)
		_expect(v == p[2], "%.2f E %.2f N reads %d, not %d" % [p[0], p[1], v, p[2]])


func _sha256(data: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(data)
	return ctx.finish().hex_encode()


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failures.append(what)
