extends SceneTree

## Headless test: godot --headless --script res://tests/test_network_data.gd
## Non-zero exit on any failure.
##
## V5.4b, the import half: the files tools/network_import.py writes into data/network/
## against the counts docs/network-data-gate.md measured (#472), as rebuilt on the EGM
## region geometry and with V5.4c's time-routed and express rows (docs/design/v5.4c-network-spec.md
## 1.3). Nothing reads them yet, so the files are parsed here directly; a re-import that
## routes, filters or drops differently turns this red.

const DIR := "res://data/network/"
const LOD_MIN_WIDTH_M := [1737.0, 579.0, 217.0]  # the floor's 0.75 px at zoom 4, 12 and 32
const POLYGONS := {"rivers_egm_poly.geojson": 490, "rivers_osm_poly.geojson": 171}
const WIDTH_SHARE := 0.45  # 52 % measured; the rest is where EGM codes no width
# One line each of the Rhine (EGM's line says 125 m) and the Danube (none) inside a polygon: the
# line carries the wider of the two, here the polygon's.
const IN_POLYGON := {"Rhine egm-3995-0": 242, "Danube egm-2251-0": 361}
const NE_RIVER_KM := 50778.0  # Natural Earth's unsplit lines, by the sum below
const OVERLAP := 0.25  # a sliver, on the simplified rings

var _failures := 0
var _graph_edges := {}
var _fixed_edges := 0
var _sea_edges := 0
var _land_edges: Array = []
var _nation_of := {}


func _init() -> void:
	for edge in _json("res://data/geo/region_graph.json")["edges"]:
		_graph_edges["%s %s" % [edge[0], edge[1]]] = true
		if edge[3] == "land":
			_land_edges.append("%s %s" % [edge[0], edge[1]])
		elif edge[3] == "fixed":
			_fixed_edges += 1
		elif edge[3] == "sea":
			_sea_edges += 1
	for feature in _json("res://data/geo/regions.geojson")["features"]:
		_nation_of[feature["properties"]["id"]] = feature["properties"]["nation"]

	var roads := _lines("roads_egm.geojson", "LineString")
	var roads_ne := _lines("roads_ne.geojson", "LineString")
	var rail := _lines("rail_ne.geojson", "LineString")
	# The Oresund bridge, the Great Belt link and the Channel Tunnel carry trains and cars at land
	# pace; the other 14 crossings are ferries (tools/import_data.py SEA_LINKS says which).
	_check(_fixed_edges == 3 and _sea_edges == 14, "3 fixed links and 14 ferries, got %d and %d" % [_fixed_edges, _sea_edges])
	_check(roads["edges"].size() == 552, "EGM roads route 552 edges, got %d" % roads["edges"].size())
	var union := {}
	for row in roads["edges"] + roads_ne["edges"]:
		var key := "%s %s" % [row[0], row[1]]
		_check(_graph_edges.has(key), "road edge %s is an edge of the region graph" % key)
		_check(not union.has(key), "road edge %s is in one road file only" % key)
		_check(float(row[2]) > 0.0, "road edge %s has a length" % key)
		union[key] = true
	_check(union.size() == 596, "the two road files carry 596 edges, got %d" % union.size())
	_check(rail["edges"].size() == 504, "NE rail routes 504 edges, got %d" % rail["edges"].size())
	_route_less(union, rail)
	# The file table of docs/network-data-gate.md: a layer cut short is as wrong as a lost edge.
	_size("roads_egm.geojson", roads, 855, 22025)
	_size("roads_ne.geojson", roads_ne, 62, 1931)
	_size("rail_ne.geojson", rail, 794, 16949)
	var rivers := _lines("rivers_ne.geojson", "MultiLineString")
	_size("rivers_ne.geojson", rivers, 482, 12470)  # split where the width or the polygon changes
	_km_table("rivers_ne.geojson", rivers, 210, 46896)
	_size("lakes_ne.geojson", _lines("lakes_ne.geojson", ""), 170, 9280)
	var water := _lines("waterways_egm.geojson", "LineString")
	_size("waterways_egm.geojson", water, 3616, 17177)
	# 12 322 coded NVS 3, plus the 94 features of the Rhone's French run that EGM codes 5 (V5.4c 3.3).
	_check(int(water.get("source_features", 0)) == 12416,
		"navigable water comes from 12 416 features, got %s" % water.get("source_features"))
	_check(water.get("overridden", []) == ["Le Rh\u00f4ne"], "the Rhone is the one override, got %s" % [water.get("overridden")])
	_km_table("waterways_egm.geojson", water, 139, 37125)

	# The Dnipro, from Natural Earth: EGM names none of Ukraine's watercourses (V5.4c 3.3).
	var dnipro := _lines("waterways_ne.geojson", "MultiLineString")
	_size("waterways_ne.geojson", dnipro, 2, 366)
	_check(dnipro.get("navigable", []) == ["Dnipro"], "the Dnipro is the one NE water read as navigable")
	_km_table("waterways_ne.geojson", dnipro, 12, 1432)

	_points("ports_ne.geojson", 325, 27)
	_points("airports_ne.geojson", 142, 41)
	_speeds()
	_river_water(rivers)

	if _failures == 0:
		print("test_network_data: OK")
	quit(1 if _failures > 0 else 0)


## Land edges neither a road file nor the rail file routes: named, so a new edge that nobody
## routed (the L8 swap once added one) fails here instead of passing for want of a row. The
## list is a debt 5.4c's import repays, not a decision.
const ROUTE_LESS := [
	"AL01 MK00", "AL02 MK00", "AL03 MK00", "AT21 AT33", "AT34 DE2", "BA01 HR03", "BA02 HR03",
	"BG34 TR2", "BG41 EL51", "BG42 TR2", "BYMA BYMI", "DEF DK03", "EL51 TR2", "ES61 PT18",
	"HR03 ME00", "ITI1 ITI3", "NO09 NO0A", "TR1 TR2", "TR1 TR4", "TR2 TR4", "UKF UKJ",
]


func _route_less(roads: Dictionary, rail: Dictionary) -> void:
	var railed := {}
	for row in rail["edges"]:
		railed["%s %s" % [row[0], row[1]]] = true
	var missing: Array = []
	for edge in _land_edges:
		if not roads.has(edge) and not railed.has(edge):
			missing.append(edge)
	missing.sort()
	_check(missing == ROUTE_LESS, "route-less land edges are the named %d, got %s" % [ROUTE_LESS.size(), missing])


## The per-region km table a file's header carries (V5.4c 3): every key a region, every value a
## length, and the total the drawn lines give (a lost segment or a mislocated one moves it).
func _km_table(name: String, file: Dictionary, regions: int, total_km: int) -> void:
	var table: Dictionary = file.get("km_by_region", {})
	var total := 0.0
	for region in table:
		_check(_nation_of.has(region), "%s: %s is a region" % [name, region])
		_check(float(table[region]) > 0.0, "%s: %s carries km" % [name, region])
		total += float(table[region])
	_check(table.size() == regions and int(round(total)) == total_km,
		"%s: km in %d regions, %d km in all, got %d and %d" % [name, regions, total_km, table.size(), int(round(total))])


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: " + what)


func _json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check(typeof(parsed) == TYPE_DICTIONARY, "%s parses as an object" % path)
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


## Rivers to scale (docs/design/v5.4b-legend-c.md 5): the lines carry EGM's width where it has one,
## the polygons are filled only where wide enough for their level of detail, and OpenStreetMap
## draws no water EuroGlobalMap already draws.
func _river_water(rivers: Dictionary) -> void:
	_check(rivers.get("licence", "") == "LicenseRef-EuroGeographics-OpenData", "rivers_ne carries EGM widths, so EGM's licence")
	var km := 0.0
	var with_width := 0.0
	var line_reaches := {}
	var in_polygon := {}
	var wide_ends := {}
	var narrow_ends := {}
	for feature in rivers["features"]:
		var props: Dictionary = feature["properties"]
		if props.has("width_m"):
			var width := float(props["width_m"])
			# EGM's line classes stop at 1600 m; a polygon's width reaches 2499 m (the Waal's mouth).
			_check(width > 0.0 and width <= 2500.0, "%s: width %s m is a river's" % [props["name"], width])
		if props.has("reach"):
			line_reaches[props["reach"]] = true
			var key := "%s %s" % [props["name"], props["reach"]]
			in_polygon[key] = maxi(int(in_polygon.get(key, 0)), int(props.get("width_m", 0)))
			# An OpenStreetMap reach here would put ODbL data in a Natural Earth and EGM file.
			_check(String(props["reach"]).begins_with("egm-"), "%s: reach %s is not EGM's" % [props["name"], props["reach"]])
		for line in feature["geometry"]["coordinates"]:
			var w := float(props.get("width_m", 0.0))
			for end in [line[0], line[-1]]:
				if String(props["name"]) != "" and w > 100.0:
					wide_ends["%s %s" % [props["name"], end]] = true
				elif String(props["name"]) != "" and w > 0.0 and w < 20.0:
					narrow_ends["%s %s" % [props["name"], end]] = true
			for i in range(line.size() - 1):
				var d := Vector2((line[i + 1][0] - line[i][0]) * cos(deg_to_rad(line[i][1])), line[i + 1][1] - line[i][1]).length()
				km += d
				if props.has("width_m"):
					with_width += d
	# km_by_region comes from the unsplit lines, so only this sees a split that lost a piece.
	_check(absf(km * 111.195 - NE_RIVER_KM) < 1.0, "the split lines are %d km, not %d" % [int(km * 111.195), int(NE_RIVER_KM)])
	for end in narrow_ends:
		_check(not wide_ends.has(end), "a width under 20 m meets one over 100 m at %s" % end)
	_check(with_width > WIDTH_SHARE * km, "the river lines have a width on %d%% of their length" % int(100.0 * with_width / km))

	var egm := _lines("rivers_egm_poly.geojson", "Polygon")
	var osm := _lines("rivers_osm_poly.geojson", "Polygon")
	_check(egm.get("licence", "") == "LicenseRef-EuroGeographics-OpenData", "the EGM polygons say EGM's licence")
	_check(osm.get("licence", "") == "ODbL-1.0" and osm.get("replication", "") == "2026-12-04T21:21:30Z",
		"the OSM polygons say ODbL and the extract's date")
	var reaches := {}
	for pair in [["rivers_egm_poly.geojson", egm], ["rivers_osm_poly.geojson", osm]]:
		var levels := [{}, {}, {}]
		for feature in pair[1]["features"]:
			var props: Dictionary = feature["properties"]
			var lod := int(props["lod"])
			_check(lod >= 1 and lod <= 3 and float(props["w_p10_m"]) >= LOD_MIN_WIDTH_M[lod - 1] - 1.0,
				"%s: %s is wide enough for level %d" % [pair[0], props["reach"], lod])
			_check(not levels[lod - 1].has(props["reach"]), "%s: %s once a level" % [pair[0], props["reach"]])
			levels[lod - 1][props["reach"]] = true
			reaches[props["reach"]] = true
		for lod in 2:
			for reach in levels[lod]:
				_check(levels[lod + 1].has(reach), "%s: %s of level %d is in level %d" % [pair[0], reach, lod + 1, lod + 2])
		_check(levels[2].size() == int(POLYGONS[pair[0]]), "%s: %d polygons, got %d" % [pair[0], POLYGONS[pair[0]], levels[2].size()])
	for key in IN_POLYGON:
		_check(int(in_polygon.get(key, 0)) == int(IN_POLYGON[key]),
			"%s: the line carries its polygon's %d m, got %d" % [key, IN_POLYGON[key], in_polygon.get(key, 0)])
		var reach: String = key.get_slice(" ", 1)
		for feature in egm["features"]:
			if feature["properties"]["reach"] == reach:
				_check(int(feature["properties"]["w_p10_m"]) == int(IN_POLYGON[key]), "%s: the polygon is %d m" % [key, IN_POLYGON[key]])
	for reach in line_reaches:
		_check(reaches.has(reach), "the line's reach %s is a polygon" % reach)

	var held := _rings(egm)
	for water in _rings(osm):
		var box: Rect2 = water["box"]
		var total := 0
		var both := 0
		for j in 24:
			for i in 24:
				var at: Vector2 = box.position + box.size * Vector2((i + 0.5) / 24.0, (j + 0.5) / 24.0)
				if not _in_water(at, water["rings"]):
					continue
				total += 1
				for other in held:
					if (other["box"] as Rect2).has_point(at) and _in_water(at, other["rings"]):
						both += 1
						break
		_check(total == 0 or float(both) / total <= OVERLAP,
			"%s: %d%% of an OSM polygon is EGM water" % [water["reach"], int(100.0 * both / maxi(total, 1))])


## Even-odd over every ring, as the tool reads them: an island is not water.
func _in_water(at: Vector2, rings: Array) -> bool:
	var hits := 0
	for ring in rings:
		hits += int(Geometry2D.is_point_in_polygon(at, ring))
	return hits % 2 == 1


## The finest level's polygons, every ring, with the outer ring's box.
func _rings(file: Dictionary) -> Array:
	var out: Array = []
	for feature in file["features"]:
		if int(feature["properties"]["lod"]) != 3:
			continue
		var rings: Array = []
		for coords in feature["geometry"]["coordinates"]:
			var ring := PackedVector2Array()
			for p in coords:
				ring.append(Vector2(p[0], p[1]))
			rings.append(ring)
		var box := Rect2(rings[0][0], Vector2.ZERO)
		for p in rings[0]:
			box = box.expand(p)
		out.append({"rings": rings, "box": box, "reach": feature["properties"]["reach"]})
	return out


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
## is named. 529 of the 638 edges have a row (451 the corridor routing found, the rest and the
## faster of the two where both exist from the time routing), and 817 express rows join cities
## two or three edges apart (V5.4c 1.3). #472 routed 28, 20 and 31 edges inside DEU, FRA and POL;
## the time routing adds rows, so they read 29, 23 and 35.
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
	var express := 0
	var edge_rows := 0
	var inside := {}
	var seen_pairs := {}
	for row in file.get("edges", []):
		var key := "%s %s" % [row["a"], row["b"]]
		# One row per pair, stored a < b (the graph's own order): a duplicated or reversed row keeps the count.
		_check(String(row["a"]) < String(row["b"]), "speed row %s is stored a < b" % key)
		_check(not seen_pairs.has(key), "speed row %s appears once" % key)
		seen_pairs[key] = true
		# An express row joins two principal cities that are not neighbours: it is no graph edge, and
		# an edge's own row is never flagged.
		if row.get("express", false):
			express += 1
			_check(not _graph_edges.has(key), "express row %s is not an edge of the region graph" % key)
			_check(_nation_of.has(row["a"]) and _nation_of.has(row["b"]), "express row %s joins two regions" % key)
		else:
			edge_rows += 1
			_check(_graph_edges.has(key), "speed edge %s is an edge of the region graph" % key)
		var total := 0.0
		for share in row["speed"].values():
			total += float(share)
		_check(absf(total - 1.0) < 0.01, "%s: speed shares sum to 1, got %f" % [key, total])
		_check(float(row["electrified"]) >= 0.0 and float(row["electrified"]) <= 1.0, "%s: electrified is a share" % key)
		var nation: String = _nation_of.get(row["a"], "")
		if not row.get("express", false) and nation == _nation_of.get(row["b"], "?"):
			inside[nation] = int(inside.get(nation, 0)) + 1
	# Berlin-Frankfurt (Oder)-Poznan sits at 0.79 corridor, under the 0.8 cutoff; the gate probe's
	# CORRIDOR_KEEP names it (and UA12-UA65, which _route_less pins as routed), so it keeps its row.
	_check(seen_pairs.has("DE4 PL43"), "DE4-PL43 keeps its speed row (the corridor keep-list)")
	_check(edge_rows == 529, "OSM gives 529 edges a speed, got %d" % edge_rows)
	_check(express == 817 and int(file.get("express_rows", 0)) == 817, "817 express rows, got %d (header %s)" % [express, file.get("express_rows")])
	_check(int(file.get("edges_inside", 0)) == 638, "the speed file tried 638 edges, got %s" % file.get("edges_inside"))
	for pair in [["DEU", 29], ["FRA", 23], ["POL", 35]]:
		_check(int(inside.get(pair[0], 0)) == pair[1],
			"%s: %d rail edges inside, got %d" % [pair[0], pair[1], int(inside.get(pair[0], 0))])
