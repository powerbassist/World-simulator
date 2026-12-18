extends RefCounted

## V5.4d: the 1' elevation grid the route search reads (src/sim/route_search.gd), from
## data/network/elevation_1m.png and its meta JSON (w, h, lon0, lat0, step; row 0 is the
## southmost), as tools/network_time_probe.py `elevation` bakes it. T1b's region raster
## (regions_1m.png: u16 1-based indices into its meta's region_ids, 0 = none) is the same
## format and loads here too; the caller sets the search grid's `region` and `region_ids`.
##
## READ AS BYTES, never load(): the fresh-clone rule (AGENTS.md, Gotchas), as the map's
## rasters are. And an 8-bit GREY+ALPHA PNG, grey the low byte and alpha the high one, so
## Image.get_data() is the bake's little-endian u16 grid byte for byte: Godot strips a 16-bit
## PNG to 8 bits on load (drivers/png/png_driver_common.cpp, "convert 16 bit components to
## 8 bit"; measured on 4.7.2, 2026-12-07), which would keep only each height's high byte.
##
## Not called by DataLoader.load_all() yet: the file is T1's and does not exist until it
## lands. The caller passes an errors array and gets {} on any refusal.

static func load_grid(png_path: String, meta_path: String, errors: Array[String]) -> Dictionary:
	if not FileAccess.file_exists(png_path) or not FileAccess.file_exists(meta_path):
		errors.append("elevation grid: %s or %s is missing" % [png_path, meta_path])
		return {}
	var meta = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
	if typeof(meta) != TYPE_DICTIONARY or not (meta.has("w") and meta.has("h") and meta.has("lon0") \
			and meta.has("lat0") and meta.has("step")):
		errors.append("elevation grid: %s is not {w, h, lon0, lat0, step}" % meta_path)
		return {}
	var img := Image.new()
	if img.load_png_from_buffer(FileAccess.get_file_as_bytes(png_path)) != OK:
		errors.append("elevation grid: %s is not a PNG" % png_path)
		return {}
	if img.get_format() != Image.FORMAT_LA8:
		errors.append("elevation grid: %s is format %d, expected grey+alpha 8-bit (LA8)" % [png_path, img.get_format()])
		return {}
	if img.get_width() != int(meta["w"]) or img.get_height() != int(meta["h"]):
		errors.append("elevation grid: %s is %d x %d, its meta says %d x %d"
			% [png_path, img.get_width(), img.get_height(), int(meta["w"]), int(meta["h"])])
		return {}
	# The search divides by the step (cell_of) and reads w x h u16 (pass 2 on #547).
	if float(meta["step"]) <= 0.0:
		errors.append("elevation grid: %s has step %s, not a positive size" % [meta_path, meta["step"]])
		return {}
	var q := img.get_data()
	if q.size() != int(meta["w"]) * int(meta["h"]) * 2:
		errors.append("elevation grid: %s holds %d bytes, not w x h x 2" % [png_path, q.size()])
		return {}
	var grid := {"w": int(meta["w"]), "h": int(meta["h"]), "lon0": float(meta["lon0"]),
		"lat0": float(meta["lat0"]), "step": float(meta["step"]), "q": q}
	if meta.has("region_ids"):
		grid["region_ids"] = meta["region_ids"]  # T1b's region raster: q holds 1-based indices into it
	return grid
