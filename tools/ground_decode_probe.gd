extends SceneTree

## What one ground tile costs to bring on screen -- V5.4b. Dev-only, never ships.
##
##   APPDATA="$(mktemp -d)" godot --headless --path "<repo>" --script res://tools/ground_decode_probe.gd
##
## Reads tools/ground_generate.py's pack the way the loader will (one seek, one
## get_buffer, load_webp_from_buffer, generate_mipmaps, create_from_image -- the
## same steps map_ground.gd runs on the whole level 0) and prints, per level, the
## median and worst of each step over every distinct tile, and the same for the
## dense-relief tiles alone (the largest ones: land is what costs). One tile a
## frame is the plan, so the number to read is the worst total against 16.7 ms.
##
## Headless has no GPU, so create_from_image is the dummy driver's: the upload
## cost is NOT in these numbers and the PR says so. Timing probes run alone.
## Run it under a timeout: a script error in _initialize never reaches quit().

const SIDECAR := "res://assets/map/ground_pyramid.json"
const DENSE_SHARE := 0.2

# One exit code, set once at the end: a pack that will not open or a tile that will not decode
# must not be overwritten by a later level's quit(0).
var _failed := false


func _initialize() -> void:
	var side = JSON.parse_string(FileAccess.get_file_as_string(SIDECAR))
	if not side is Dictionary:
		print("no pyramid index at ", SIDECAR)
		quit(1)
		return
	for lv in side["levels"]:
		_level(lv, int(side["tile_px"]))
	quit(1 if _failed else 0)


func _level(lv: Dictionary, tile_px: int) -> void:
	var path := "res://assets/map/" + String(lv["file"])
	var fh := FileAccess.open(path, FileAccess.READ)
	if fh == null:
		print("cannot open ", path)
		_failed = true
		return
	var seen := {}
	var entries: Array = []
	for t in lv["tiles"]:
		var key := "%d:%d" % [int(t[0]), int(t[1])]
		if not seen.has(key):
			seen[key] = true
			entries.append(t)
	# Largest first: the dense land tiles are the cost that matters.
	entries.sort_custom(func(a, b): return int(a[1]) > int(b[1]))
	var dense := entries.slice(0, maxi(1, int(entries.size() * DENSE_SHARE)))
	print("level %d px/deg: %d distinct tiles of %d, %d bytes in the pack, tile %d px"
		% [int(lv["px_per_deg"]), entries.size(), lv["tiles"].size(), fh.get_length(), tile_px])
	_report("  all tiles ", fh, entries)
	_report("  dense 20%  ", fh, dense)


func _report(label: String, fh: FileAccess, entries: Array) -> void:
	var read_us: Array = []
	var dec_us: Array = []
	var mip_us: Array = []
	var tex_us: Array = []
	for t in entries:
		var t0 := Time.get_ticks_usec()
		fh.seek(int(t[0]))
		var bytes := fh.get_buffer(int(t[1]))
		var t1 := Time.get_ticks_usec()
		var image := Image.new()
		if image.load_webp_from_buffer(bytes) != OK:
			print("  DECODE FAILED at offset ", t[0])
			_failed = true
			continue
		var t2 := Time.get_ticks_usec()
		image.generate_mipmaps()
		var t3 := Time.get_ticks_usec()
		var _tex := ImageTexture.create_from_image(image)
		var t4 := Time.get_ticks_usec()
		read_us.append(t1 - t0)
		dec_us.append(t2 - t1)
		mip_us.append(t3 - t2)
		tex_us.append(t4 - t3)
	var total: Array = []
	for i in read_us.size():
		total.append(read_us[i] + dec_us[i] + mip_us[i] + tex_us[i])
	print("%s n=%d  ms median/worst: read %s  decode %s  mipmaps %s  texture %s  TOTAL %s"
		% [label, total.size(), _mw(read_us), _mw(dec_us), _mw(mip_us), _mw(tex_us), _mw(total)])


func _mw(us: Array) -> String:
	if us.is_empty():
		return "-"
	var s := us.duplicate()
	s.sort()
	return "%.2f/%.2f" % [float(s[s.size() / 2]) / 1000.0, float(s[s.size() - 1]) / 1000.0]
