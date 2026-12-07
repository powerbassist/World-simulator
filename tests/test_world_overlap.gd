extends SceneTree

## Headless test: godot --headless --script res://tests/test_world_overlap.gd
## Non-zero exit on any failure.
##
## No outline in data/geo/world.geojson lies on a roster nation by more than a sliver. The two
## files come from different sources, so borders cross by a few km; a whole country drawn
## inside a nation is a second line and a second tint over it, as Northern Cyprus was once the
## roster's Cyprus followed the whole island. The measure is the share of a world polygon's
## area that is also a nation's, sampled on a grid over its box. Measured 2026-12-07: Northern
## Cyprus 88%, the next worst 4% (Russia's Kaliningrad ring), so the limit sits at 10%.

const GEO := "res://data/geo/"
const SLIVER := 0.10
const GRID := 60

var _failures := 0


func _init() -> void:
	var roster := _polygons("europe.geojson")
	var measured := 0
	for world in _polygons("world.geojson"):
		var near: Array = roster.filter(func(r): return (r["box"] as Rect2).intersects(world["box"]))
		if near.is_empty():
			continue
		measured += 1
		var share := _share(world, near)
		_check(share <= SLIVER, "%s: %.0f%% of an outline polygon lies on roster nations (sliver is %.0f%%)" % [world["id"], share * 100.0, SLIVER * 100.0])
	_check(measured > 0, "some world outline sits near a roster nation")
	quit(1 if _failures > 0 else 0)


func _share(world: Dictionary, near: Array) -> float:
	var box: Rect2 = world["box"]
	var total := 0
	var both := 0
	for j in GRID:
		for i in GRID:
			var at: Vector2 = box.position + box.size * Vector2((i + 0.5) / GRID, (j + 0.5) / GRID)
			if not Geometry2D.is_point_in_polygon(at, world["ring"]):
				continue
			total += 1
			for r in near:
				# The ring's own box first: is_point_in_polygon has a false positive
				# outside Croatia's box (tests/test_map_view.gd).
				if (r["box"] as Rect2).has_point(at) and Geometry2D.is_point_in_polygon(at, r["ring"]):
					both += 1
					break
	return 0.0 if total == 0 else float(both) / total


## Every outer ring of a file, with its id and box.
func _polygons(file: String) -> Array:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(GEO + file))
	_check(typeof(parsed) == TYPE_DICTIONARY, "%s parses" % file)
	var out: Array = []
	for feature in (parsed["features"] if typeof(parsed) == TYPE_DICTIONARY else []):
		for polygon in feature["geometry"]["coordinates"]:
			var ring := PackedVector2Array()
			for p in polygon[0]:
				ring.append(Vector2(p[0], p[1]))
			var box := Rect2(ring[0], Vector2.ZERO)
			for p in ring:
				box = box.expand(p)
			out.append({"id": String(feature["properties"]["id"]), "ring": ring, "box": box})
	return out


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: " + what)
