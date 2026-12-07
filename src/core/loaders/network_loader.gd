extends RefCounted

## V5.4c: data/network/'s per-edge rows, read once and priced into the region graph.
##
## The sim reads none of data/network/ directly. What it needs is each edge's hours by
## its best mode and the express rows' hours (src/sim/network_time.gd's rule), so this
## loader reads the three km headers and the OSM speed rows, prices them ONCE, and adds
## two keys to loader.region_graph: `hours` (one float per edge, the edges' own order)
## and `express` ([a, b, hours]). The rows themselves are not kept: the graph is
## value-compared, hashed and deep-copied (src/sim/network_time.gd's header says where).
##
## Refused loudly, as the graph is (RegionsLoader.load_region_graph): a missing file
## would price every rail edge as road and leave the index running a different model
## silently. The geometry in the geojson files is the map's (src/ui/map_network.gd).

const NetworkTime = preload("res://src/sim/network_time.gd")
const Net = preload("res://src/sim/network.gd")
const NK = preload("res://src/sim/network_constants.gd")

const HEADERS := ["roads_egm.geojson", "roads_ne.geojson", "rail_ne.geojson"]
const SPEED_ROWS := "rail_speed_osm.json"


static func load_network(loader, network_dir: String) -> void:
	if loader.region_graph.is_empty():
		return  # the graph's own load already reported why
	var endowment: Dictionary = loader.region_graph.get("endowment", {})
	var km: Array = []
	for fname in HEADERS:
		var header := _km_header(loader, network_dir.path_join(fname), fname, endowment)
		if header.is_empty():
			return
		km.append(header)
	var rows := _speed_rows(loader, network_dir.path_join(SPEED_ROWS), endowment)
	if rows.is_empty():
		return
	var region_nation: Dictionary = {}
	for nation_id in loader.regions.keys():
		for region in loader.regions[nation_id]:
			region_nation[String(region.id)] = String(nation_id)
	var priced := NetworkTime.price(loader.region_graph["edges"], region_nation, km[0], km[1], km[2], rows)
	loader.region_graph["hours"] = priced["hours"]
	loader.region_graph["express"] = priced["express"]
	Net.forget(loader.region_graph)  # just written: no cache may keep its unpriced self
	check_gaps(loader, int(priced["gaps"]))


## More edges at the gap rule than the data has ever left there is a header keyed in
## the other order or an edge gone missing, not geography: refused loudly.
static func check_gaps(loader, gaps: int) -> void:
	if gaps > NK.GAP_EDGES_MAX:
		loader.errors.append("network: %d edges priced by the gap rule, over %d -- a km header lost its edges" % [gaps, NK.GAP_EDGES_MAX])


## "a-b" -> km from a geojson's top-level `edges` header ([a, b, km]), or {} on an error.
static func _km_header(loader, path: String, fname: String, endowment: Dictionary) -> Dictionary:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY or typeof(parsed.get("edges")) != TYPE_ARRAY:
		loader.errors.append("network/%s: could not read, or no 'edges' header" % fname)
		return {}
	var out: Dictionary = {}
	for entry in parsed["edges"]:
		if typeof(entry) != TYPE_ARRAY or (entry as Array).size() != 3 \
				or not endowment.has(String(entry[0])) or not endowment.has(String(entry[1])):
			loader.errors.append("network/%s: edge %s is not [a, b, km] between graph regions" % [fname, str(entry)])
			return {}
		out[String(entry[0]) + "-" + String(entry[1])] = float(entry[2])
	return out


## The OSM speed rows in file order, or [] on an error.
static func _speed_rows(loader, path: String, endowment: Dictionary) -> Array:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY or typeof(parsed.get("edges")) != TYPE_ARRAY:
		loader.errors.append("network/%s: could not read, or no 'edges' rows" % SPEED_ROWS)
		return []
	for row in parsed["edges"]:
		if typeof(row) != TYPE_DICTIONARY or typeof(row.get("speed")) != TYPE_DICTIONARY \
				or typeof(row.get("km")) != TYPE_FLOAT or not endowment.has(String(row.get("a", ""))) \
				or not endowment.has(String(row.get("b", ""))):
			loader.errors.append("network/%s: row %s is not {a, b, km, speed} between graph regions" % [SPEED_ROWS, str(row).left(120)])
			return []
	return parsed["edges"]
