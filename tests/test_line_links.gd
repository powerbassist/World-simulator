extends SceneTree

## V5.4e S3a: a built line changes the network (src/sim/line_links.gd). Pins the link
## arithmetic (access + line km at the mode's speed + a dwell per stop called between),
## that only stops inside one run of running sections are paired, that a world with no
## line keeps the loader's own graph, that the decrease-only table equals a fresh one to
## 1e-9 and is installed without a rebuild, that WorldMonth's Units step relinks, and that
## a load re-derives the links from the register with no new key in the save.

const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const SaveManager = preload("res://src/core/save_manager.gd")
const Clock = preload("res://src/core/clock.gd")
const UnitPrice = preload("res://src/sim/unit_price.gd")
const UnitBuild = preload("res://src/sim/unit_build.gd")
const WorldMonth = preload("res://src/sim/world_month.gd")
const LineLinks = preload("res://src/sim/line_links.gd")
const Net = preload("res://src/sim/network.gd")
const NK = preload("res://src/sim/network_constants.gd")
const LK = preload("res://src/sim/lines_constants.gd")
const UK = preload("res://src/sim/units_constants.gd")
const Travel = preload("res://src/sim/diplomacy_travel.gd")
const Region = preload("res://src/core/region.gd")

const SLOT := "zz_test_line_links"

var _loader
var _failures: Array[String] = []


func _init() -> void:
	_loader = DataLoader.new()
	_loader.load_all()
	if not _loader.errors.is_empty():
		_failures.append("data did not load cleanly: %s" % [_loader.errors])
		_finish()
		return
	_test_the_link_hours()
	_test_only_a_run_of_open_sections_links()
	_test_no_line_keeps_the_content_graph()
	_test_the_table_is_updated_not_rebuilt()
	_test_the_month_relinks()
	_test_a_load_rederives_the_links()
	_test_a_line_shortens_the_trip()
	_test_a_faster_link_still_updates()
	_finish()


func _section(from: String, to: String, km: float) -> Dictionary:
	return {"from": from, "to": to, "km": {"plain": km, "rolling": 0.0, "hills": 0.0, "tunnel": 0.0, "water": 0.0},
		"items": [], "km_region": {}, "km_nation": {"FRA": km}}


## A voted line on `stops` with `km` per section; `open` = the sections to mark done.
func _line(state, mode: String, stops: Array, km: Array, open: Array) -> Dictionary:
	var sections: Array = []
	for i in km.size():
		sections.append(_section(stops[i], stops[i + 1], float(km[i])))
	var row := {"kind": LK.KIND_LINE, "type": mode, "op": UK.OP_BUILD, "path": [1, 2], "sections": sections}
	row["quote"] = UnitPrice.quote(state, state.player(), _loader, row)
	var p := UnitBuild.open(state, state.player(), _loader, row)
	for i in open:
		p["sections"][i]["state"] = LK.SECTION_DONE
	return p


func _access(region_id: String, city_id: String) -> float:
	for r in _loader.regions["FRA"]:
		if String(r.id) == region_id:
			for c in r.cities:
				if c.id == city_id:
					return Travel.haversine_km(c.lonlat, r.cities[0].lonlat) * NK.DETOUR / NK.ROAD_KMH
	_fail("no city %s in %s" % [city_id, region_id])
	return 0.0


func _hours(links: Array, a: String, b: String) -> float:
	for row in links:
		if (row[0] == a and row[1] == b) or (row[0] == b and row[1] == a):
			return float(row[2])
	return INF


## Paris - Grenoble - Marseille at high speed: Grenoble is not FRK's principal city
## (Lyon), so both its links carry its access leg; Paris-Marseille calls at one stop.
func _test_the_link_hours() -> void:
	var state = GameState.new_game(_loader, "FRA")
	_line(state, "high_speed", ["FR1_paris", "FRK_grenoble", "FRL_marseille"], [560.0, 270.0], [0, 1])
	var links := LineLinks.links(state, _loader)
	var v := float(_loader.line_modes["high_speed"]["speed_kmh"])
	var grenoble := _access("FRK", "FRK_grenoble")
	if grenoble <= 0.0:
		_fail("Grenoble's access leg is %f: the test no longer reads a non-principal stop" % grenoble)
	var want := {"FR1|FRK": 560.0 / v + grenoble, "FRK|FRL": grenoble + 270.0 / v,
		"FR1|FRL": 830.0 / v + NK.RAIL_STOP_H}
	if links.size() != 3:
		_fail("three stops in three regions make %d links, not 3: %s" % [links.size(), links])
	for key in want:
		var ends: PackedStringArray = String(key).split("|")
		var got := _hours(links, ends[0], ends[1])
		if absf(got - float(want[key])) > 1e-9:
			_fail("link %s is %.6f h, not %.6f" % [key, got, float(want[key])])


## A three-section line with its middle section still building: the two open ends link
## their own stops, nothing across the gap. The stops are four principal cities.
func _test_only_a_run_of_open_sections_links() -> void:
	var state = GameState.new_game(_loader, "FRA")
	_line(state, "rail", ["FR1_paris", "FRB_tours", "FRI_bordeaux", "FRJ_toulouse"], [240.0, 350.0, 245.0], [0, 2])
	var links := LineLinks.links(state, _loader)
	var pairs: Array = links.map(func(r): return "%s|%s" % [r[0], r[1]])
	if pairs != ["FR1|FRB", "FRI|FRJ"]:
		_fail("a gap in the line linked %s, not FR1|FRB and FRI|FRJ" % [pairs])
	var all = GameState.new_game(_loader, "FRA")
	_line(all, "rail", ["FR1_paris", "FRB_tours", "FRI_bordeaux", "FRJ_toulouse"], [240.0, 350.0, 245.0], [0, 1, 2])
	if LineLinks.links(all, _loader).size() != 6:
		_fail("four stops on one open run make %d links, not 6" % LineLinks.links(all, _loader).size())


func _test_no_line_keeps_the_content_graph() -> void:
	var state = GameState.new_game(_loader, "FRA")
	_line(state, "high_speed", ["FR1_paris", "FRK_lyon"], [450.0], [])
	LineLinks.relink(state, _loader)
	if not is_same(state.region_graph, _loader.region_graph):
		_fail("a world with no open section does not keep the loader's graph instance")
	if _loader.region_graph.has("lines"):
		_fail("the loader's graph was written")


## The real graph warmed, then a line relinked: the installed table is the decrease-only
## one (no rebuild: the cached graph IS the state's) and equals a fresh Dijkstra to 1e-9.
func _test_the_table_is_updated_not_rebuilt() -> void:
	var state = GameState.new_game(_loader, "FRA")
	Net.warm(state.region_graph)
	var before := Net.hours_between(state.region_graph, "FR1", "FRJ")
	_line(state, "high_speed", ["FR1_paris", "FRI_bordeaux", "FRJ_toulouse"], [560.0, 245.0], [0, 1])
	_line(state, "rail", ["FRD_le_havre", "FRD_caen", "FRH_rennes"], [90.0, 185.0], [0, 1])
	var t0 := Time.get_ticks_usec()
	LineLinks.relink(state, _loader)
	print("test_line_links: relink with %d links in %d ms" % [(state.region_graph["lines"] as Array).size(), (Time.get_ticks_usec() - t0) / 1000])
	if not is_same(Net._matrix_graph, state.region_graph):
		_fail("the relinked graph's table was not installed: the next read rebuilds it")
		return
	var after := Net.hours_between(state.region_graph, "FR1", "FRJ")
	var link := _hours(state.region_graph["lines"], "FR1", "FRJ")
	if not after < before or after > link + 1e-9:
		_fail("Paris-Toulouse reads %.2f h, from %.2f, over its own link's %.2f" % [after, before, link])
	var updated: Dictionary = Net._matrix_rows
	var fresh_graph: Dictionary = state.region_graph.duplicate(true)
	var worst := 0.0
	for s in updated:
		var row := Net.distances_from(fresh_graph, String(s))
		if row.keys().size() != (updated[s] as Dictionary).keys().size():
			_fail("row %s reaches %d regions updated, %d fresh" % [s, updated[s].size(), row.size()])
			return
		for t in row:
			worst = maxf(worst, absf(float(row[t]) - float(updated[s].get(t, INF))))
	if worst > 1e-9:
		_fail("the updated table is %s off a fresh one" % str(worst))


## A section whose works end inside a real month: WorldMonth's Units step relinks.
func _test_the_month_relinks() -> void:
	var state = GameState.new_game(_loader, "FRA")
	var p := _line(state, "high_speed", ["FR1_paris", "FRJ_toulouse"], [680.0], [])
	p["months_left"] = 1
	WorldMonth.tick_month(state, _loader)
	if String(p["sections"][0]["state"]) != LK.SECTION_DONE:
		_fail("the section did not open in the month: %s" % p["sections"][0]["state"])
	if _hours(state.region_graph.get("lines", []), "FR1", "FRJ") == INF:
		_fail("the month opened a section and the graph has no FR1-FRJ link")


func _test_a_load_rederives_the_links() -> void:
	var state = GameState.new_game(_loader, "FRA")
	_line(state, "high_speed", ["FR1_paris", "FRJ_toulouse"], [680.0], [0])
	LineLinks.relink(state, _loader)
	var clock := Clock.new()
	clock.year = state.year
	clock.month = state.month
	var err := SaveManager.save_game(state, clock, SLOT)
	if err != "":
		_fail("the save failed: %s" % err)
		return
	var text := FileAccess.get_file_as_string(SaveManager._path_for(SLOT))
	if text.contains("region_graph") or text.contains("[\"FR1\",\"FRJ\""):
		_fail("the save carries the graph or its links")
	var back := SaveManager.load_game(SLOT, _loader)
	SaveManager.delete_slot(SLOT)
	if not bool(back.get("ok", false)):
		_fail("the load failed: %s" % back)
		return
	var loaded = back["state"]
	if loaded.region_graph.get("lines", []) != state.region_graph["lines"]:
		_fail("the load linked %s, not the saved line's %s" % [loaded.region_graph.get("lines", []), state.region_graph["lines"]])


## The president's journey reads the state's graph (diplomacy_travel.city_hours, the one
## pricing the diary and the campaign share): Paris to Toulouse is the line's link plus no
## access leg, both cities being their regions' principal ones.
func _test_a_line_shortens_the_trip() -> void:
	var state = GameState.new_game(_loader, "FRA")
	var paris = Region.find_city(_loader.regions["FRA"], "FR1_paris")
	var toulouse = Region.find_city(_loader.regions["FRA"], "FRJ_toulouse")
	var before := Travel.city_hours(_loader, state.region_graph, "FRA", paris, "FRA", toulouse)
	_line(state, "high_speed", ["FR1_paris", "FRJ_toulouse"], [680.0], [0])
	LineLinks.relink(state, _loader)
	var after := Travel.city_hours(_loader, state.region_graph, "FRA", paris, "FRA", toulouse)
	var link := _hours(state.region_graph["lines"], "FR1", "FRJ")
	if not (after < before and absf(after - link) < 1e-9):
		_fail("Paris-Toulouse travel reads %.3f h with the line, %.3f before, link %.3f" % [after, before, link])


## A second line between a pair already linked, faster: the pair's row drops to the new
## line's hours (links() keeps the fastest), and the table still updates in place (pass 1
## on S3a: a check by whole rows read the old row as dropped and left a 3 s rebuild).
func _test_a_faster_link_still_updates() -> void:
	var state = GameState.new_game(_loader, "FRA")
	Net.warm(state.region_graph)
	_line(state, "rail", ["FR1_paris", "FRJ_toulouse"], [680.0], [0])
	LineLinks.relink(state, _loader)
	_line(state, "high_speed", ["FR1_paris", "FRJ_toulouse"], [680.0], [0])
	LineLinks.relink(state, _loader)
	if not is_same(Net._matrix_graph, state.region_graph):
		_fail("a faster link on a linked pair was not installed: the next read rebuilds the table")
	var want := 680.0 / float(_loader.line_modes["high_speed"]["speed_kmh"])
	if absf(Net.hours_between(state.region_graph, "FR1", "FRJ") - want) > 1e-9:
		_fail("Paris-Toulouse reads %.4f h, not the high-speed link's %.4f" % [Net.hours_between(state.region_graph, "FR1", "FRJ"), want])


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_line_links: all checks passed")
		quit(0)
	else:
		for failure in _failures:
			printerr("FAIL: %s" % failure)
		quit(1)
