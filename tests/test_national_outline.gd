extends SceneTree

## Headless test: godot --headless --script res://tests/test_national_outline.gd
## Non-zero exit on any failure.
##
## A nation's outline in data/geo/europe.geojson is the dissolve of its own regions in
## data/geo/regions.geojson (tools/import_data.py build_geo): the map draws the home mark and
## every border from the first file and the regions from the second, and a line that is not
## the regions' own outer edge runs beside the edge it outlines. So the outer boundary of a
## nation's regions -- every edge that exactly one of its regions has -- must be EXACTLY the
## edges of the nation's rings, at the files' 4 decimals (epsilon zero: the two share their
## vertices, they are not two drawings of one coast).

const GEO := "res://data/geo/"

var _failures := 0


func _init() -> void:
	var regions := _features("regions.geojson")
	var nations := _features("europe.geojson")
	_check(nations.size() == 41, "europe.geojson has the 41 nations, got %d" % nations.size())

	var counts := {}  # nation id -> {edge key: how many regions carry it}
	for feature in regions:
		var nid := String(feature["properties"]["nation"])
		if not counts.has(nid):
			counts[nid] = {}
		_count_edges(feature["geometry"]["coordinates"], counts[nid])

	for feature in nations:
		var nid := String(feature["properties"]["id"])
		_check(counts.has(nid), "%s: the nation has regions" % nid)
		if not counts.has(nid):
			continue
		var outer := {}
		for key in counts[nid]:
			if int(counts[nid][key]) == 1:
				outer[key] = true
		var drawn := {}
		_count_edges(feature["geometry"]["coordinates"], drawn)
		var missing := 0
		var extra := 0
		for key in outer:
			if not drawn.has(key):
				missing += 1
		for key in drawn:
			if not outer.has(key):
				extra += 1
		_check(missing == 0 and extra == 0,
			"%s: the outline is the regions' outer boundary (%d edges of the regions missing, %d not theirs)" % [nid, missing, extra])
		_check(feature["properties"].has("label_lon") and feature["properties"].has("label_lat"), "%s keeps its label anchor" % nid)

	quit(1 if _failures > 0 else 0)


func _features(file: String) -> Array:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(GEO + file))
	_check(typeof(parsed) == TYPE_DICTIONARY, "%s parses" % file)
	return parsed["features"] if typeof(parsed) == TYPE_DICTIONARY else []


## Adds every edge of every ring of a MultiPolygon to `into`, undirected, keyed at the file's
## 4 decimals.
func _count_edges(polygons: Array, into: Dictionary) -> void:
	for polygon in polygons:
		for ring in polygon:
			for i in range(ring.size() - 1):
				var a := _point(ring[i])
				var b := _point(ring[i + 1])
				if a == b:
					continue
				var key := a + "|" + b if a < b else b + "|" + a
				into[key] = int(into.get(key, 0)) + 1


func _point(p: Array) -> String:
	return "%.4f,%.4f" % [float(p[0]), float(p[1])]


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: " + what)
