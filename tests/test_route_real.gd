extends SceneTree

## Headless test: godot --headless --script res://tests/test_route_real.gd
## Non-zero exit on any failure.
##
## V5.4d S2b: the route search on the REAL grids (data/network/elevation_1m + regions_1m) and
## the real register, at the places the synthetic grids of test_route_search.gd stood in for:
## a masked line names no third nation (Dunkirk-Longwy skirts Belgium), a FR-IT line
## near Switzerland passes Lines.refusal() (Strasbourg-Milan through the wider corridor), a
## city off its own land snaps to it (Konstanz on a Swiss cell, Le Havre and Vaasa on land
## the region raster's fringe rule leaves bare, Lausanne on the lake, Estepona, Zadar, San Pawl
## il-Bahar and Giresun on sea cells no region holds), and land of no
## simulated nation stays shut (Ceuta to Melilla never crosses Morocco).

const RouteSearch = preload("res://src/sim/route_search.gd")
const RK = preload("res://src/sim/route_constants.gd")
const ElevationLoader = preload("res://src/core/loaders/elevation_loader.gd")
const Lines = preload("res://src/sim/lines.gd")
const UK = preload("res://src/sim/units_constants.gd")
const NetworkLoader = preload("res://src/core/loaders/network_loader.gd")

var _failures: Array[String] = []
var _search
var _rn := {}
var _city := {}
var _grid := {}
var _mode := {}
var _modes := {}


func _init() -> void:
	if _load():
		_check_no_graze()
		_check_round_switzerland()
		_check_city_cells()
		_check_ceuta_melilla()
		_check_alpine_tunnels()
	for f in _failures:
		printerr("FAIL: ", f)
	if _failures.is_empty():
		print("test_route_real: OK")
	else:
		printerr("test_route_real: %d failures" % _failures.size())
	quit(0 if _failures.is_empty() else 1)


func _load() -> bool:
	var errors: Array[String] = []
	var grid := ElevationLoader.load_grid("res://data/network/elevation_1m.png", "res://data/network/elevation_1m.json", errors)
	var regions := ElevationLoader.load_grid("res://data/network/regions_1m.png", "res://data/network/regions_1m.json", errors)
	if not errors.is_empty():
		_failures.append("the grids did not load: %s" % [errors])
		return false
	grid["region"] = regions["q"]
	grid["region_ids"] = regions["region_ids"]
	_search = RouteSearch.new(grid)
	var modes := {"errors": [] as Array[String], "line_modes": {}}
	NetworkLoader.load_modes(modes, "res://data/network/modes.json")
	if not modes["errors"].is_empty():
		_failures.append("the mode table did not load: %s" % [modes["errors"]])
		return false
	_mode = Lines.search_mode(modes, "rail")
	_modes = modes
	_grid = grid
	for f in DirAccess.get_files_at("res://data/regions"):
		if not f.ends_with(".json"):
			continue
		var data = JSON.parse_string(FileAccess.get_file_as_string("res://data/regions/" + f))
		for r in data["regions"]:
			_rn[r["id"]] = f.get_basename()
			for c in r["cities"]:
				_city[c["id"]] = Vector2(float(c["lonlat"][0]), float(c["lonlat"][1]))
	return true


func _run(points: Array, home: String) -> Dictionary:
	var h: int = _search.start({"points": points, "mode": _mode, "home": home, "region_nation": _rn})
	while not _search.step(h, 1000000000):
		pass
	return _search.result(h)


## The parent's ruling, 2026-12-11 (route_constants.gd TUNNEL_GAP_STEPS): a base tunnel the
## raster cuts into short runs at its valley floors is one tunnel. Two Alpine lines by
## high-speed rail, as the search finds them and Lines.quote prices them: [from, to, tunnels,
## tunnel km, euros, months]. Innsbruck-Bolzano against the Brenner base tunnel: 55 km, about
## EUR 10 bn; before the rule it was 14 tunnels, 27.5 km, the longest 4.1 km.
const ALPINE := [
	["FRK_chambery", "FRA", "ITC1_turin", "ITA", 6, 74.2, 14131816274, 57],
	["AT33_innsbruck", "AUT", "ITH1_bolzano", "ITA", 5, 48.6, 8743900660, 50],
]


func _check_alpine_tunnels() -> void:
	var mode := Lines.search_mode(_modes, "high_speed")
	for c in ALPINE:
		var h: int = _search.start({"points": [_cell(c[0], c[1]), _cell(c[2], c[3])], "mode": mode, "home": c[1], "region_nation": _rn})
		while not _search.step(h, 1000000000):
			pass
		var r: Dictionary = _search.result(h)
		if not r.get("ok", false):
			_fail("%s-%s found no route: %s" % [c[0], c[2], r.get("reason")])
			continue
		var tunnels: Array = (r["items"] as Array).filter(func(it): return it["kind"] == "tunnel")
		var items_km := 0.0
		for it in tunnels:
			items_km += float(it["km"])
		var row := {"kind": "line", "type": "high_speed", "sections": [{"from": c[0], "to": c[2], "km": r["km"],
			"items": r["items"], "km_region": r["km_region"], "km_nation": r["km_nation"]}]}
		var q := Lines.quote({"id": c[1], "gdp_eur_bn": 1000.0}, {"line_modes": _modes["line_modes"], "regions": {}}, row, 0.5)
		var got := [tunnels.size(), float(r["km"]["tunnel"]), int(q["estimate_eur"]), int(q["build_months"])]
		if got[0] != c[4] or absf(got[1] - float(c[5])) >= 0.05 or got[2] != c[6] or got[3] != c[7]:
			_fail("%s-%s by high-speed rail: tunnels, tunnel km, euros, months %s, expected %s" % [c[0], c[2], got, [c[4], c[5], c[6], c[7]]])
		if absf(items_km - float(r["km"]["tunnel"])) > 1e-6:
			_fail("%s-%s: tunnel items sum to %.6f km, the class holds %.6f" % [c[0], c[2], items_km, r["km"]["tunnel"]])


func _cell(id: String, nation: String) -> Vector2i:
	if not _city.has(id):
		_fail("no city %s in the register" % id)  # a missing id fails here, never a script error in _init
		return Vector2i(-1, -1)
	var ll: Vector2 = _city[id]
	return _search.city_cell(ll.x, ll.y, nation, _rn)


## The graze QA found on #547 (Dunkirk to Longwy, 4.4 km in Belgium): the tally now reads the
## raster the mask reads, so a FRA line names FRA alone. Longwy is not a register city: its
## coordinates, as QA ran them, raw cells.
func _check_no_graze() -> void:
	var r := _run([_search.cell_of(2.3767, 51.0343), _search.cell_of(5.7606, 49.5194)], "FRA")
	if not r.get("ok", false) or (r["km_nation"] as Dictionary).keys() != ["FRA"]:
		_fail("Dunkirk-Longwy: %s, km by nation %s, expected FRA alone" % [r.get("reason"), r.get("km_nation")])


## FR-IT near the Swiss border, both legal lines (one partner) through Lines.refusal():
## Strasbourg-Aosta goes over the Alps inside its first corridor; Strasbourg-Milan's way round
## Switzerland lies past it, so it takes the wider one (its expanded holds both tries).
func _check_round_switzerland() -> void:
	for c in [["ITC2_aosta", false], ["ITC4_milan", true]]:
		var r := _run([_cell("FRF_strasbourg", "FRA"), _cell(c[0], "ITA")], "FRA")
		if not r.get("ok", false):
			_fail("Strasbourg-%s found no route: %s" % [c[0], r.get("reason")])
			continue
		var nations: Array = (r["km_nation"] as Dictionary).keys()
		nations.sort()
		if nations != ["FRA", "ITA"]:
			_fail("Strasbourg-%s runs through %s, expected FRA and ITA" % [c[0], nations])
		if (int(r["expanded"]) > int(r["legs"][0]["expanded"])) != c[1]:
			_fail("Strasbourg-%s: expanded %d, its leg %d; a wider retry expected: %s"
				% [c[0], r["expanded"], r["legs"][0]["expanded"], c[1]])
		var row := {"kind": "line", "type": "rail", "op": UK.OP_BUILD, "sections": [{"from": "FRF_strasbourg",
			"to": c[0], "km": r["km"], "items": r["items"], "km_region": r["km_region"], "km_nation": r["km_nation"]}]}
		var refused := Lines.refusal({"id": "FRA"}, row)
		if refused != "":
			_fail("Strasbourg-%s is refused: %s" % [c[0], refused])


## The snap: each city's search cell is dry land of its own nation.
func _check_city_cells() -> void:
	var cases := [["DE1_konstanz", "DEU"], ["FRD_le_havre", "FRA"], ["FI19_vaasa", "FIN"], ["CH01_lausanne", "CHE"],
		["FRF_strasbourg", "FRA"],
		# Water cells the fringe cannot fill (it fills land): QA's four regionless ones.
		["ES61_estepona", "ESP"], ["HR03_zadar", "HRV"], ["MT00_san_pawl_il_bahar", "MLT"], ["TR9_giresun", "TUR"]]
	for c in cases:
		var cell := _cell(c[0], c[1])
		var ll: Vector2 = _city[c[0]]
		var raw: Vector2i = _search.cell_of(ll.x, ll.y)
		if _nation_at(cell) != c[1]:
			_fail("%s snaps to %s, which is '%s', not %s land" % [c[0], cell, _nation_at(cell), c[1]])
		if maxi(absi(cell.x - raw.x), absi(cell.y - raw.y)) > 3:
			_fail("%s snaps %s cells away" % [c[0], maxi(absi(cell.x - raw.x), absi(cell.y - raw.y))])
	# Out of a snapped cell: a home line leaves it, so a snap onto a cut-off sliver of home land
	# would fail here (pass 2 on #560). Konstanz (its own cell Swiss) and Zadar (a sea cell).
	for c in [["DE1_konstanz", "DE2_munich", "DEU"], ["HR03_zadar", "HR03_split", "HRV"]]:
		var r := _run([_cell(c[0], c[2]), _cell(c[1], c[2])], c[2])
		if not r.get("ok", false) or (r["km_nation"] as Dictionary).keys() != [c[2]]:
			_fail("%s to %s: %s, km by nation %s, expected %s alone" % [c[0], c[1], r.get("reason"), r.get("km_nation"), c[2]])
	var konstanz: Vector2 = _city["DE1_konstanz"]
	if _nation_at(_search.cell_of(konstanz.x, konstanz.y)) != "CHE":
		_fail("Konstanz's own cell is no longer Swiss: the snap pin pins nothing")


## "" for water or land of no region, else the cell's nation.
func _nation_at(c: Vector2i) -> String:
	if c.x < 0 or c.x >= int(_grid["w"]) or c.y < 0 or c.y >= int(_grid["h"]):
		return ""  # off the grid: a decode error here, in _init, would never reach quit()
	var off: int = (c.y * int(_grid["w"]) + c.x) * 2
	var k: int = (_grid["region"] as PackedByteArray).decode_u16(off)
	if k == 0 or (_grid["q"] as PackedByteArray).decode_u16(off) == RK.WATER:
		return ""
	return String(_rn.get(_grid["region_ids"][k - 1], ""))


## Ceuta and Melilla: Morocco is land of no simulated nation, so an ESP line between them goes
## by sea (no km on land of no region) or is refused, never overland.
func _check_ceuta_melilla() -> void:
	var r := _run([_cell("ES63_ceuta", "ESP"), _cell("ES64_melilla", "ESP")], "ESP")
	if r.get("ok", false) and (float(r["km_unassigned"]) > 0.0 or (r["km_nation"] as Dictionary).keys() != ["ESP"]):
		_fail("Ceuta-Melilla crosses Morocco: %.1f km on land of no region, nations %s" % [r["km_unassigned"], r["km_nation"]])


func _fail(message: String) -> void:
	_failures.append(message)
