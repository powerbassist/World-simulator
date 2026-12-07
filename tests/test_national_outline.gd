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
## vertices, they are not two drawings of one coast). The one addition is an outlying island no
## region of anyone reaches, drawn from Natural Earth: Jan Mayen.

const GEO := "res://data/geo/"

## Island points that must stay inside their nation: Sylt (joined to the mainland ring by its
## causeway) and Jan Mayen (no region covers it).
const ISLANDS := {"DEU": [Vector2(8.31, 54.907), Vector2(8.43, 55.015)], "NOR": [Vector2(-8.4, 71.0)]}

var _failures := 0


func _init() -> void:
	var regions := _features("regions.geojson")
	var nations := _features("europe.geojson")
	_check(nations.size() == 41, "europe.geojson has the 41 nations, got %d" % nations.size())

	var counts := {}  # nation id -> {edge key: how many regions carry it}
	var boxes: Array[Rect2] = []  # every region polygon's, of every nation
	for feature in regions:
		var nid := String(feature["properties"]["nation"])
		if not counts.has(nid):
			counts[nid] = {}
		# A set per region first: an edge a ring runs twice (a pinch) is one region's, not two's.
		var mine := {}
		_count_edges(feature["geometry"]["coordinates"], mine)
		for key in mine:
			counts[nid][key] = int(counts[nid].get(key, 0)) + 1
		for polygon in feature["geometry"]["coordinates"]:
			boxes.append(_box(polygon[0]))
	var drawn_ids := nations.map(func(f): return String(f["properties"]["id"]))
	for nid in counts:
		_check(drawn_ids.has(nid), "%s: the regions' nation has a feature" % nid)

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
		var polygons: Array = feature["geometry"]["coordinates"]
		_count_edges(polygons.filter(func(p): return _reaches_a_region(p[0], boxes)), drawn)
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
		var props: Dictionary = feature["properties"]
		_check(props.has("label_lon") and props.has("label_lat"), "%s keeps its label anchor" % nid)
		var label := Vector2(float(props.get("label_lon", 0.0)), float(props.get("label_lat", 0.0)))
		_check(_holds(polygons, label), "%s: the label anchor is inside an outer ring of the nation" % nid)
		for island in ISLANDS.get(nid, []):
			_check(_holds(polygons, island), "%s keeps its island at %s" % [nid, island])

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


func _box(ring: Array) -> Rect2:
	var box := Rect2(Vector2(ring[0][0], ring[0][1]), Vector2.ZERO)
	for p in ring:
		box = box.expand(Vector2(p[0], p[1]))
	return box


func _reaches_a_region(ring: Array, boxes: Array[Rect2]) -> bool:
	var box := _box(ring)
	return boxes.any(func(b: Rect2): return b.intersects(box, true))


## Inside one of the outer rings; the ring's own box first (the engine quirk
## tests/test_map_view.gd guards against).
func _holds(polygons: Array, at: Vector2) -> bool:
	for polygon in polygons:
		if not _box(polygon[0]).has_point(at):
			continue
		var ring := PackedVector2Array()
		for p in polygon[0]:
			ring.append(Vector2(p[0], p[1]))
		if Geometry2D.is_point_in_polygon(at, ring):
			return true
	return false


func _point(p: Array) -> String:
	return "%.4f,%.4f" % [float(p[0]), float(p[1])]


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: " + what)
