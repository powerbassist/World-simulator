extends SceneTree

## V5.4e S3a: a built line changes the network (src/sim/line_links.gd). Pins the link
## arithmetic (access + line km at the mode's speed + a dwell per stop called between),
## that only stops inside one run of running sections are paired, that a world with no
## line keeps the loader's own graph, that the updated table equals a fresh one to the bit
## and is installed without a rebuild, that WorldMonth's Units step relinks, that a load
## re-derives the links from the register with no new key in the save, and that a save,
## a load and a month read every French trip exactly as a plain month does (#570 pass 2).
## expects-error: which has no speed: it links nothing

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
const Campaign = preload("res://src/sim/campaign.gd")
const CK = preload("res://src/sim/campaign_constants.gd")
const Companies = preload("res://src/sim/companies.gd")
const Industry = preload("res://src/sim/industry.gd")
const VisitBooking = preload("res://src/ui/visit_booking.gd")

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
	_test_a_load_continues_as_the_game_does()
	_test_the_km_sum_ignores_key_order()
	_test_a_mode_without_speed_links_nothing()
	_test_a_reload_reads_the_same_days()
	_test_the_booking_reads_the_line()
	_test_the_campaign_month_reads_the_line()
	_test_relocation_reads_the_line()
	_test_the_rebuild_comes_in_units()
	_test_a_dropped_month_is_freed()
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


## The real graph warmed, then a line relinked: the installed table is the updated one
## (no rebuild: the cached graph IS the state's, and rows no link touches are the old
## instances) and equals a fresh Dijkstra to the bit.
func _test_the_table_is_updated_not_rebuilt() -> void:
	var state = GameState.new_game(_loader, "FRA")
	Net.warm(state.region_graph)
	var before := Net.hours_between(state.region_graph, "FR1", "FRJ")
	_line(state, "high_speed", ["FR1_paris", "FRI_bordeaux", "FRJ_toulouse"], [560.0, 245.0], [0, 1])
	_line(state, "rail", ["FRD_le_havre", "FRD_caen", "FRH_rennes"], [90.0, 185.0], [0, 1])
	var old_rows: Dictionary = Net._matrix_rows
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
	var kept := 0
	for s in updated:
		kept += 1 if is_same(updated[s], old_rows.get(s)) else 0
	print("test_line_links: %d of %d rows recomputed" % [updated.size() - kept, updated.size()])
	if kept == 0 or kept == updated.size():
		_fail("%d of %d rows kept: the update rebuilt everything or nothing" % [kept, updated.size()])
	var fresh_graph: Dictionary = state.region_graph.duplicate(true)
	var off := 0
	for s in updated:
		if Net.distances_from(fresh_graph, String(s)) != updated[s]:
			off += 1
	if off > 0:
		_fail("%d rows of the updated table differ from a fresh Dijkstra's bits" % off)


## Every French city pair's travel hours and days, the president's trips (city_hours).
func _trips(graph: Dictionary) -> Dictionary:
	var cities: Array = []
	for r in _loader.regions["FRA"]:
		for c in r.cities:
			cities.append(c)
	var out := {}
	for a in cities:
		for b in cities:
			if a.id < b.id:
				var h := Travel.city_hours(_loader, graph, "FRA", a, "FRA", b)
				out["%s|%s" % [a.id, b.id]] = [h, Travel.days_for_hours(h)]
	return out


## #570 pass 2, TAKE 1. Two lines open inside a real month (the table updated in place),
## the game is saved, and then: a plain month on the live state, against a load (every
## network cache dropped, so the table is rebuilt from the register) and the same month.
## Every French city pair reads the same hours to the bit and the same days, and the two
## tables are equal row for row.
func _test_a_load_continues_as_the_game_does() -> void:
	var state = GameState.new_game(_loader, "FRA")
	Net.warm(state.region_graph)
	for p in [_line(state, "high_speed", ["FR1_paris", "FRI_bordeaux", "FRJ_toulouse"], [560.0, 245.0], []),
			_line(state, "rail", ["FRD_le_havre", "FRD_caen", "FRH_rennes"], [90.0, 185.0], [])]:
		p["months_left"] = 1
	WorldMonth.tick_month(state, _loader)
	if not state.region_graph.has("lines"):
		_fail("the month opened no line: the comparison below reads nothing")
		return
	var clock := Clock.new()
	clock.year = state.year
	clock.month = state.month
	var err := SaveManager.save_game(state, clock, SLOT)
	if err != "":
		_fail("the save failed: %s" % err)
		return
	WorldMonth.tick_month(state, _loader)
	var live_rows: Dictionary = Net._matrix_rows
	var live := _trips(state.region_graph)
	Net.forget(Net._matrix_graph)
	var back := SaveManager.load_game(SLOT, _loader)
	SaveManager.delete_slot(SLOT)
	if not bool(back.get("ok", false)):
		_fail("the load failed: %s" % back)
		return
	var loaded = back["state"]
	WorldMonth.tick_month(loaded, _loader)
	if is_same(Net._matrix_rows, live_rows):
		_fail("the loaded game read the live table: the comparison proves nothing")
	if Net._matrix_rows != live_rows:
		var off := 0
		for s in live_rows:
			off += 0 if live_rows[s] == Net._matrix_rows.get(s) else 1
		_fail("a loaded game's table differs from the live one in %d rows" % off)
	var reloaded := _trips(loaded.region_graph)
	var differ: Array = []
	for key in live:
		if live[key] != reloaded.get(key):
			differ.append("%s %s/%s" % [key, live[key], reloaded.get(key)])
	if not differ.is_empty():
		_fail("%d of %d French trips read otherwise after a load, e.g. %s" % [differ.size(), live.size(), differ[0]])


## #570 pass 2, TAKE 3: a section's km summed in another key order gives the same link
## float (0.1 + 0.2 + 0.3 is not 0.3 + 0.2 + 0.1 in doubles).
func _test_the_km_sum_ignores_key_order() -> void:
	var hours: Array = []
	for order in [["plain", "rolling", "hills"], ["hills", "rolling", "plain"]]:
		var state = GameState.new_game(_loader, "FRA")
		var p := _line(state, "rail", ["FR1_paris", "FRJ_toulouse"], [0.6], [0])
		var km := {"tunnel": 0.0, "water": 0.0}
		var values := {"plain": 0.1, "rolling": 0.2, "hills": 0.3}
		var ordered := {}
		for c in order:
			ordered[c] = values[c]
		ordered.merge(km)
		p["sections"][0]["km"] = ordered
		hours.append(_hours(LineLinks.links(state, _loader), "FR1", "FRJ"))
	if hours[0] != hours[1]:
		_fail("one section's km in two key orders links %s and %s h" % [str(hours[0]), str(hours[1])])


## #570 pass 2, TAKE 6: a saved line in a mode the build no longer prices links nothing
## and says so, instead of an index error that stops the month.
func _test_a_mode_without_speed_links_nothing() -> void:
	var state = GameState.new_game(_loader, "FRA")
	var p := _line(state, "high_speed", ["FR1_paris", "FRJ_toulouse"], [680.0], [0])
	_line(state, "rail", ["FRD_le_havre", "FRH_rennes"], [275.0], [0])
	p["type"] = "zz_no_such_mode"
	var links := LineLinks.links(state, _loader)
	if _hours(links, "FR1", "FRJ") != INF or _hours(links, "FRD", "FRH") == INF:
		_fail("a line in an unknown mode linked, or stopped the other line linking: %s" % [links])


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


## Every French city pair, after a save and a load, reads the hours and days it read before
## (QA on 1a41dec8, Quentin's case: one built line, the table dropped before the load).
func _test_a_reload_reads_the_same_days() -> void:
	var state = GameState.new_game(_loader, "FRA")
	Net.warm(state.region_graph)
	_line(state, "high_speed", ["FR1_paris", "FRJ_toulouse"], [680.0], [0])
	LineLinks.relink(state, _loader)
	var paris = Region.find_city(_loader.regions["FRA"], "FR1_paris")
	var toulouse = Region.find_city(_loader.regions["FRA"], "FRJ_toulouse")
	var base := Travel.city_hours(_loader, _loader.region_graph, "FRA", paris, "FRA", toulouse)
	var before := _trips(state.region_graph)
	if not float(before["FR1_paris|FRJ_toulouse"][0]) < base - 1.0:
		_fail("premise: the line shortens Paris-Toulouse (%f h, the content %f)" % [before["FR1_paris|FRJ_toulouse"][0], base])
	var pol := Travel.days(_loader, state.region_graph, "FRA", "POL")
	var clock := Clock.new()
	clock.year = state.year
	clock.month = state.month
	if SaveManager.save_game(state, clock, SLOT) != "":
		_fail("the save failed")
		return
	var back := SaveManager.load_game(SLOT, _loader)
	SaveManager.delete_slot(SLOT)
	if not bool(back.get("ok", false)):
		_fail("the load failed: %s" % back)
		return
	var loaded = back["state"]
	Net.forget(state.region_graph)  # the held table dropped: the loaded graph gets a fresh Dijkstra
	var after := _trips(loaded.region_graph)
	for key in before:
		if before[key] != after.get(key):
			_fail("after a save and a load %s reads %s, before %s" % [key, after.get(key), before[key]])
			break
	if Travel.days(_loader, loaded.region_graph, "FRA", "POL") != pol:
		_fail("a capital-to-capital trip differs after the load")


## QA on 1a41dec8 (Quentin): a Paris-Warsaw line takes the visit from 2 days to 1, and the
## booking (visit_booking.gd, through Diplomacy.travel_days) prices it on the state's graph.
func _test_the_booking_reads_the_line() -> void:
	var state = GameState.new_game(_loader, "FRA")
	Net.warm(state.region_graph)
	var content_days := Travel.days(_loader, _loader.region_graph, "FRA", "POL")
	_line(state, "high_speed", ["FR1_paris", "PL91_warsaw"], [1360.0], [0])
	LineLinks.relink(state, _loader)
	var days := Travel.days(_loader, state.region_graph, "FRA", "POL")
	if not days < content_days:
		_fail("premise: the line shortens FRA-POL: %d days, the content %d" % [days, content_days])
	var meeting = null
	for a in _loader.diplomatic_actions:
		if a.opens_meeting:
			meeting = a
			break
	var entry: Dictionary = VisitBooking.earliest_entry(state, _loader, meeting, "POL")
	if entry.is_empty() or int(entry.get("travel_days", -1)) != days:
		_fail("the booking prices the trip at %s days, the state's graph says %d" % [entry.get("travel_days", "none"), days])


## Campaign.tick_month accrues at the site's factor on the state's graph: a line from Paris
## to Ajaccio (3 days by the content, 1 by the line) moves the whole mean-one factor, and
## the month's accrual is the authored rate at the line's factor, not the content's.
func _test_the_campaign_month_reads_the_line() -> void:
	var state = GameState.new_game(_loader, "FRA")
	var ns = state.player()
	_corsica(state)
	var target: int = (ns.next_executive_year * 12 + ns.next_executive_month) - CK.CAMPAIGN_WINDOW_MONTHS
	state.year = int((target - 1) / 12)
	state.month = target - state.year * 12
	var start = null
	for a in _loader.campaign_actions:
		if a.id == "start_ground_game":
			start = a
	Campaign.execute(state, ns, _loader, start, "FRM")
	if not ns.campaign_running.has("ground_game"):
		_fail("premise: the ground game did not start at Ajaccio")
		return
	var fresh := Campaign.fresh_factor(ns, _loader, state.region_graph, "FRM")
	if fresh == Campaign.fresh_factor(ns, _loader, _loader.region_graph, "FRM"):
		_fail("premise: the line does not move Ajaccio's reach factor")
	var rate := float(Campaign.terms_of(_loader, "ground_game")["mobilisation"]["workers"])
	Campaign.tick_month(state, _loader)
	var got := float(ns.campaign_mobilisation.get("workers", 0.0))
	if not is_equal_approx(got, rate * fresh):
		_fail("the month accrued %f, the line's factor gives %f" % [got, rate * fresh])


## Paris-Ajaccio at high speed, open: the content's 3 days fall to 1.
func _corsica(state) -> void:
	_line(state, "high_speed", ["FR1_paris", "FRM_ajaccio"], [900.0], [0])
	LineLinks.relink(state, _loader)
	var content := Campaign.travel_days_to(state.player(), _loader, _loader.region_graph, "FRM")
	var now := Campaign.travel_days_to(state.player(), _loader, state.region_graph, "FRM")
	if not now < content:
		_fail("premise: the Ajaccio line takes the trip from %d days to %d" % [content, now])


## Industry's relocation reads the nearest other region on the state's graph, and its memo
## is keyed on that graph: a month with no line fills it, a line from the firm's region
## to a neighbour opens, and the next month's nearest is the line's, at the line's cost.
func _test_relocation_reads_the_line() -> void:
	var state = GameState.new_game(_loader, "FRA")
	var ns = state.player()
	var home := ""
	for company in Companies.majors_of(_loader, "FRA"):
		var city := Companies.live_city_of(ns, company)
		for r in _loader.regions["FRA"]:
			for c in r.cities:
				if c.id == city and home == "":
					home = String(r.id)
	if home == "":
		_fail("premise: no French major sits in a French city")
		return
	var key := "FRA|" + home
	Industry.tick_month(state, _loader)
	if not Industry._best_region_memo.has(key):
		_fail("premise: the month did not price a move from %s" % home)
		return
	var other := "FRE" if home != "FRE" else "FR1"
	_line(state, "high_speed", [_principal(home), _principal(other)], [1.0], [0])
	LineLinks.relink(state, _loader)
	Industry.tick_month(state, _loader)
	var want := float(Net.distance_row(state.region_graph, home)[other])
	var got: Array = Industry._best_region_memo.get(key, ["", INF])
	if String(got[0]) != other or float(got[1]) != want:
		_fail("a month after the line opened the nearest region to %s reads %s, the line's is [%s, %f]" % [home, got, other, want])


func _principal(region_id: String) -> String:
	for r in _loader.regions["FRA"]:
		if String(r.id) == region_id:
			return String(r.cities[0].id)
	return ""


## #570 pass 3: the month that opens a trunk line rebuilds its table one row a unit (the
## month runner puts a frame between units), keeps the old graph whole until the step's
## last unit installs the new one with its table, and ends where the whole relink ends.
func _test_the_rebuild_comes_in_units() -> void:
	var state = GameState.new_game(_loader, "FRA")
	Net.warm(state.region_graph)
	var old: Dictionary = state.region_graph
	var p := _line(state, "high_speed", ["FR1_paris", "FRI_bordeaux", "FRJ_toulouse"], [560.0, 245.0], [])
	p["months_left"] = 1
	var month = WorldMonth.begin(state, _loader)
	var at := WorldMonth.STEPS.find("Units")
	while month.step < at:
		WorldMonth.run_unit(month)
	var units := 0
	var worst := 0
	while month.step == at:
		if month.running and not is_same(state.region_graph, old) and not month.units.is_empty():
			_fail("the graph changed before the step's last unit: a reader between two units sees a half-built table")
		var t := Time.get_ticks_usec()
		WorldMonth.run_unit(month)
		worst = maxi(worst, Time.get_ticks_usec() - t)
		units += 1
	print("test_line_links: the opening month's Units step in %d units, the longest %d ms" % [units, worst / 1000])
	if units < 100:
		_fail("a trunk line's table came in %d units: the rebuild is not spread" % units)
	if not state.region_graph.has("lines") or not is_same(Net._matrix_graph, state.region_graph):
		_fail("the step ended without the new graph and its table installed")
		return
	# The whole table and the foreign sums, bits and key order, against a full rebuild of
	# the same graph (#570 pass 3, TAKE 2): var_to_bytes() writes every float's bits and
	# every dictionary in its insertion order.
	var rows: Dictionary = Net._matrix_rows
	var foreign: Dictionary = Net._foreign_rows
	Net.forget(state.region_graph)
	Net.warm(state.region_graph)
	if var_to_bytes(rows) != var_to_bytes(Net._matrix_rows):
		_fail("the table the units installed is not a full rebuild's (values, bits or key order)")
	if var_to_bytes(foreign) != var_to_bytes(Net._foreign_rows):
		_fail("the foreign sums the units installed are not a full rebuild's")


## #570 pass 3, TAKE 1: a month dropped while its Units step still has units queued (a
## load or a quit while the month closes) is freed: no unit holds its month.
func _test_a_dropped_month_is_freed() -> void:
	var state = GameState.new_game(_loader, "FRA")
	Net.warm(state.region_graph)
	var p := _line(state, "high_speed", ["FR1_paris", "FRJ_toulouse"], [680.0], [])
	p["months_left"] = 1
	var month = WorldMonth.begin(state, _loader)
	var at := WorldMonth.STEPS.find("Units")
	# One unit in: the programmes have run and the relink, the unit that queues the
	# rows on its month, waits.
	while month.step < at or (month.step == at and (not month.running or month.unit < 1)):
		WorldMonth.run_unit(month)
	if month.step != at or month.units.size() != 1:
		_fail("premise: the month is not inside its Units step with the relink queued")
		return
	var held: WeakRef = weakref(month)
	month = null
	if held.get_ref() != null:
		_fail("a month dropped mid-step is still alive: a queued unit holds it")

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
