extends SceneTree

## Headless test: godot --headless --script res://tests/test_network_data.gd
## Non-zero exit on any failure.
##
## V5.4b, the import half: the files tools/network_import.py writes into data/network/
## against the counts docs/network-data-gate.md measured (#472). Nothing reads them yet,
## so the files are parsed here directly; a re-import that routes, filters or drops
## differently turns this red.

const DIR := "res://data/network/"

var _failures := 0
var _graph_edges := {}
var _nation_of := {}


func _init() -> void:
	for edge in _json("res://data/geo/region_graph.json")["edges"]:
		_graph_edges["%s %s" % [edge[0], edge[1]]] = true
	for feature in _json("res://data/geo/regions.geojson")["features"]:
		_nation_of[feature["properties"]["id"]] = feature["properties"]["nation"]

	var roads := _lines("roads_egm.geojson", "LineString")
	var roads_ne := _lines("roads_ne.geojson", "LineString")
	var rail := _lines("rail_ne.geojson", "LineString")
	_check(roads["edges"].size() == 554, "EGM roads route 554 edges, got %d" % roads["edges"].size())
	var union := {}
	for row in roads["edges"] + roads_ne["edges"]:
		var key := "%s %s" % [row[0], row[1]]
		_check(_graph_edges.has(key), "road edge %s is an edge of the region graph" % key)
		_check(not union.has(key), "road edge %s is in one road file only" % key)
		_check(float(row[2]) > 0.0, "road edge %s has a length" % key)
		union[key] = true
	_check(union.size() == 598, "the two road files carry 598 edges, got %d" % union.size())
	_check(rail["edges"].size() == 504, "NE rail routes 504 edges, got %d" % rail["edges"].size())
	# The file table of docs/network-data-gate.md: a layer cut short is as wrong as a lost edge.
	_size("roads_egm.geojson", roads, 863, 22085)
	_size("roads_ne.geojson", roads_ne, 62, 1931)
	_size("rail_ne.geojson", rail, 796, 16871)
	_size("rivers_ne.geojson", _lines("rivers_ne.geojson", "MultiLineString"), 166, 11461)
	_size("lakes_ne.geojson", _lines("lakes_ne.geojson", ""), 170, 9280)
	var water := _lines("waterways_egm.geojson", "LineString")
	_size("waterways_egm.geojson", water, 3595, 17011)
	_check(int(water.get("source_features", 0)) == 12322,
		"navigable water comes from 12 322 features, got %s" % water.get("source_features"))

	_points("ports_ne.geojson", 307, 27)
	_points("airports_ne.geojson", 141, 41)
	_speeds()

	if _failures == 0:
		print("test_network_data: OK")
	quit(1 if _failures > 0 else 0)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: " + what)


func _json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check(typeof(parsed) == TYPE_DICTIONARY, "%s parses as an object" % path)
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


## A layer file: its header names source and licence, and every point is a lon/lat. Returns
## the file with "points", the total it draws.
func _lines(name: String, kind: String) -> Dictionary:
	var file := _json(DIR + name)
	var head_ok := file.has("source") and file.has("licence") and file.has("sha256")
	_check(head_ok, "%s names its source, licence and input" % name)
	var points := 0
	var bad := 0
	for feature in file.get("features", []):
		var geometry: Dictionary = feature["geometry"]
		if kind != "":
			_check(geometry["type"] == kind, "%s holds %s only" % [name, kind])
		var stack: Array = [geometry["coordinates"]]
		while not stack.is_empty():
			var item: Array = stack.pop_back()
			if typeof(item[0]) == TYPE_ARRAY:
				stack.append_array(item)
				continue
			points += 1
			# Europe's box, wide enough for a river that leaves the roster: a European lon/lat
			# read as lat/lon falls outside it. Widest today (2026-12-05): the rivers, lon -20.69 to
			# 49.37 and lat 34.43 to 69.71; the ports reach 70.67 north.
			if item.size() != 2 or float(item[0]) < -25.0 or float(item[0]) > 50.0 \
					or float(item[1]) < 34.0 or float(item[1]) > 72.0:
				bad += 1
	_check(bad == 0, "%s has %d malformed points" % [name, bad])
	file["points"] = points
	if not file.has("features"):
		file["features"] = []
	if not file.has("edges"):
		file["edges"] = []
	return file


func _size(name: String, file: Dictionary, features: int, points: int) -> void:
	_check(file["features"].size() == features and file["points"] == points, "%s: %d features, %d points, got %d, %d"
		% [name, features, points, file["features"].size(), file["points"]])


func _points(name: String, count: int, nations: int) -> void:
	var file := _lines(name, "Point")
	var seen := {}
	for feature in file["features"]:
		var region: String = feature["properties"]["region"]
		_check(_nation_of.has(region), "%s: %s is a region" % [name, region])
		seen[_nation_of.get(region, "")] = true
	_check(file["features"].size() == count and seen.size() == nations,
		"%s: %d points in %d nations, got %d in %d" % [name, count, nations, file["features"].size(), seen.size()])


## OpenStreetMap's attributes, ODbL, in their own file: edges inside the nations imported,
## each with its shares. From the Europe extract of 2026-12-04, so every nation of the regions
## is named and 456 of the 640 edges have a row. #472 routed 28, 20 and 31 edges inside DEU,
## FRA and POL, and the Europe build keeps them.
func _speeds() -> void:
	var file := _json(DIR + "rail_speed_osm.json")
	_check(file.get("licence", "") == "ODbL-1.0", "the OSM file says ODbL")
	var roster := {}
	for nation in _nation_of.values():
		roster[nation] = true
	var named := {}
	for nation in file.get("nations", []):
		_check(roster.has(nation), "speeds: %s is a nation of the regions" % nation)
		named[nation] = true
	_check(named.size() == 41, "the speed file names 41 nations, got %d" % named.size())
	_check(file.get("edges", []).size() == 456, "OSM gives 456 edges a speed, got %d" % file.get("edges", []).size())
	var inside := {}
	for row in file.get("edges", []):
		var key := "%s %s" % [row["a"], row["b"]]
		_check(_graph_edges.has(key), "speed edge %s is an edge of the region graph" % key)
		var total := 0.0
		for share in row["speed"].values():
			total += float(share)
		_check(absf(total - 1.0) < 0.01, "%s: speed shares sum to 1, got %f" % [key, total])
		_check(float(row["electrified"]) >= 0.0 and float(row["electrified"]) <= 1.0, "%s: electrified is a share" % key)
		var nation: String = _nation_of.get(row["a"], "")
		if nation == _nation_of.get(row["b"], "?"):
			inside[nation] = int(inside.get(nation, 0)) + 1
	for pair in [["DEU", 28], ["FRA", 20], ["POL", 31]]:
		_check(int(inside.get(pair[0], 0)) == pair[1],
			"%s: %d rail edges inside, got %d" % [pair[0], pair[1], int(inside.get(pair[0], 0))])
