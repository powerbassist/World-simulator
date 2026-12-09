extends SceneTree

## Headless test: godot --headless --script res://tests/test_river_crossings.gd
## Non-zero exit on any failure.
##
## V5.4d T3 (D6): the river class per crossing, data/network/river_crossings.geojson
## (tools/river_crossings.py). Nothing in src/ reads it yet: this is the loader the route search
## will follow. Pinned: the stretch count and km (a rebuild that moves a class fails here), that
## every stretch and every surface has one of the two classes, that ids are unique, that a width is
## only ever a source's, that the surfaces' `reach_class` tables cover rivers_egm_poly and
## rivers_osm_poly whole, and two real crossings (one navigable river, one other) that the
## search's test can price: a west-east segment across each meets exactly one stretch.

const DIR := "res://data/network/"
const STRETCHES := 3745
const KM_NAVIGABLE := 35538.7
const KM_OTHER := 34042.4
const KM_LAKE := 2559.7
const SURFACES_EGM := 490
const SURFACES_OSM := 171
const CLASSES := ["navigable", "other"]

var _failures: Array[String] = []


func _init() -> void:
	var main: Dictionary = _read("river_crossings.geojson")
	var side: Dictionary = _read("river_crossings_osm.json")
	_check_stretches(main)
	_check_surfaces(main, side)
	_check_crossings(main)
	for f in _failures:
		printerr("FAIL: ", f)
	if _failures.is_empty():
		print("test_river_crossings: OK")
	quit(0 if _failures.is_empty() else 1)


func _read(file: String) -> Dictionary:
	var doc = JSON.parse_string(FileAccess.get_file_as_string(DIR + file))
	if typeof(doc) != TYPE_DICTIONARY:
		_failures.append("%s did not read" % file)
		return {}
	return doc


func _km(a: Array, b: Array) -> float:
	var la := deg_to_rad(float(a[1]))
	var lb := deg_to_rad(float(b[1]))
	var h := sin((lb - la) / 2.0) ** 2 + cos(la) * cos(lb) * sin(deg_to_rad(float(b[0]) - float(a[0])) / 2.0) ** 2
	return 2.0 * 6371.0088 * asin(minf(1.0, sqrt(h)))


func _check_stretches(main: Dictionary) -> void:
	if main.is_empty():
		return
	var feats: Array = main.get("features", [])
	_expect(feats.size() == STRETCHES, "%d stretches, not %d" % [feats.size(), STRETCHES])
	_expect(main["licence"] == "LicenseRef-EuroGeographics-OpenData", "licence moved")
	var ids := {}
	var km := {"navigable": 0.0, "other": 0.0}
	var dnipro := 0.0
	var dnipro_navigable := 0.0
	var ebro := 0.0
	var ebro_other := 0.0
	var by_src := {}
	for f in feats:
		var p: Dictionary = f["properties"]
		var g: Dictionary = f["geometry"]
		ids[p["id"]] = true
		_expect(g["type"] == "LineString" and g["coordinates"].size() >= 2, "%s is not a line" % p["id"])
		_expect(p["class"] in CLASSES, "%s has class %s" % [p["id"], p["class"]])
		_expect(p["src"] in ["ne", "egm"], "%s has src %s" % [p["id"], p["src"]])
		# A canal or river from EGM alone carries no name, no width, no reach: nothing is invented.
		if p["src"] == "egm":
			_expect(p["class"] == "navigable" and not (p.has("name") or p.has("width_m") or p.has("reach")),
				"%s: an egm line is a bare navigable one" % p["id"])
		if p.has("width_m"):
			_expect(float(p["width_m"]) > 0.0, "%s has width %s" % [p["id"], p["width_m"]])
		var length := 0.0
		for i in range(g["coordinates"].size() - 1):
			length += _km(g["coordinates"][i], g["coordinates"][i + 1])
		km[p["class"]] += length
		by_src[p["src"]] = true
		if p.get("name", "") == "Dnipro":
			dnipro += length
			dnipro_navigable += length if p["class"] == "navigable" else 0.0
		if p.get("name", "") == "Ebro":
			ebro += length
			ebro_other += length if p["class"] == "other" else 0.0
	_expect(ids.size() == feats.size(), "ids repeat")
	_expect(by_src.size() == 2, "both sources should be present")
	_expect(absf(km["navigable"] - KM_NAVIGABLE) < 0.5, "navigable km %.1f, not %.1f" % [km["navigable"], KM_NAVIGABLE])
	_expect(absf(km["other"] - KM_OTHER) < 0.5, "other km %.1f, not %.1f" % [km["other"], KM_OTHER])
	_expect(absf(float(main["km"]["lake"]) - KM_LAKE) < 0.05, "lake km moved")
	_expect(dnipro > 1000.0 and is_equal_approx(dnipro, dnipro_navigable), "the Dnipro is not all navigable")
	_expect(ebro > 500.0 and is_equal_approx(ebro, ebro_other), "the Ebro is not all other")


func _check_surfaces(main: Dictionary, side: Dictionary) -> void:
	if main.is_empty() or side.is_empty():
		return
	_expect(side["licence"] == "ODbL-1.0", "the OSM table must stay ODbL, a file of its own")
	for pair in [[main["reach_class"], "rivers_egm_poly.geojson", SURFACES_EGM], [side["reach_class"], "rivers_osm_poly.geojson", SURFACES_OSM]]:
		var table: Dictionary = pair[0]
		var reaches := {}
		var polys: Array = _read(pair[1]).get("features", [])
		_expect(not polys.is_empty(), "%s did not read" % pair[1])
		for f in polys:
			reaches[f["properties"]["reach"]] = true
		_expect(table.size() == pair[2], "%s: %d surfaces, not %d" % [pair[1], table.size(), pair[2]])
		_expect(table.keys().size() == reaches.size(), "%s: a surface without a class" % pair[1])
		for r in reaches:
			_expect(table.get(r, "") in CLASSES, "%s has no class" % r)
	_expect(main["reach_class"].keys().all(func(k): return not str(k).begins_with("osm-")), "an OSM id in the EGM file")
	_expect(main.get("features", []).all(func(f): return not str(f["properties"].get("reach", "")).begins_with("osm-")), "an OSM reach on a stretch")


## Two west-east segments, one across the Elbe (navigable) and one across the Ebro (other).
## A search that prices a step by the stretches it meets finds exactly one, with its class.
func _check_crossings(main: Dictionary) -> void:
	if main.is_empty():
		return
	for c in [[[11.90, 52.6462], [12.12, 52.6462], "navigable", "Elbe"], [[0.30, 41.3002], [0.43, 41.3002], "other", "Ebro"]]:
		var a := Vector2(c[0][0], c[0][1])
		var b := Vector2(c[1][0], c[1][1])
		var hits: Array[String] = []
		for f in main.get("features", []):
			var pts: Array = f["geometry"]["coordinates"]
			for i in range(pts.size() - 1):
				var p := Vector2(pts[i][0], pts[i][1])
				var q := Vector2(pts[i + 1][0], pts[i + 1][1])
				if Geometry2D.segment_intersects_segment(a, b, p, q) != null:
					hits.append("%s %s" % [f["properties"].get("name", "?"), f["properties"]["class"]])
		_expect(hits == ["%s %s" % [c[3], c[2]]], "%s crossing meets %s" % [c[3], hits])


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failures.append(what)
