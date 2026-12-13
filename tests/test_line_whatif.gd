extends SceneTree

## V5.4e S3b-2: the what-if (src/sim/line_whatif.gd), docs/design/v5.4e-line-payoff.md
## section 5: for a drawn line, opening by opening, what it pays and when, read from the
## same machinery the month runs (LineLinks, LinePayoff, Projects' rail rule). The anchor
## is equivalence: the answer, then the same line voted and its sections opened through
## LineLinks.relink + Projects.refresh, must agree to the bit, opening by opening. Then:
## nothing written, the control line, the pairs' scope, the Spine's offset, a refused row.

const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const UnitPrice = preload("res://src/sim/unit_price.gd")
const UnitBuild = preload("res://src/sim/unit_build.gd")
const LineLinks = preload("res://src/sim/line_links.gd")
const LineWhatIf = preload("res://src/sim/line_whatif.gd")
const Projects = preload("res://src/sim/projects.gd")
const Net = preload("res://src/sim/network.gd")
const LK = preload("res://src/sim/lines_constants.gd")
const UK = preload("res://src/sim/units_constants.gd")

const SPINE := "high_speed_rail"

var _loader
var _failures: Array[String] = []


func _init() -> void:
	_loader = DataLoader.new()
	_loader.load_all()
	if not _loader.errors.is_empty():
		_failures.append("data did not load cleanly: %s" % [_loader.errors])
		_finish()
		return
	_test_the_answer_is_what_the_month_pays()
	_test_nothing_is_written()
	_test_a_month_between_the_units_keeps_its_table()
	_test_interleaved_units_answer_as_one_call()
	_test_a_cold_table_is_built_in_units()
	_test_only_the_rows_read_are_built()
	_test_at_the_clamp_it_is_what_the_month_pays()
	_test_a_pair_new_to_the_graph_has_no_before()
	_test_a_line_that_saves_no_time_buys_nothing()
	_test_the_spine_offsets_with_its_reason()
	_test_a_spine_completing_between_openings_lowers_the_total()
	_test_a_refused_row_has_no_answer()
	_finish()


func _section(from: String, to: String, km: float) -> Dictionary:
	return {"from": from, "to": to, "km": {"plain": km, "rolling": 0.0, "hills": 0.0, "tunnel": 0.0, "water": 0.0},
		"items": [], "km_region": {}, "km_nation": {"FRA": km}}


func _row(mode: String, stops: Array, km: Array) -> Dictionary:
	var sections: Array = []
	for i in km.size():
		sections.append(_section(stops[i], stops[i + 1], float(km[i])))
	return {"kind": LK.KIND_LINE, "type": mode, "op": UK.OP_BUILD, "path": [1, 2], "sections": sections}


## A new game whose cached table is its own graph, as the month's Access step leaves it:
## the distance rows AND the foreign part (Net.cached), or the what-if takes its cold path
## (QA on #585 @52bff8d9: a distance row alone left every "warm" case cold).
func _game(nation := "FRA"):
	var state = GameState.new_game(_loader, nation)
	Net.table(state.region_graph)
	return state


## A line row whose sections carry their own km by nation (a partner's share included).
func _line(stops: Array, km: Array, by_nation: Array) -> Dictionary:
	var row := _row("high_speed", stops, km)
	for k in km.size():
		row["sections"][k]["km_nation"] = by_nation[k]
	return row


## FRA region pair "a|b" -> hours, for every pair of France's regions.
func _hours(state) -> Dictionary:
	var ids: Array = []
	for r in state.regions["FRA"]:
		ids.append(String(r.id))
	ids.sort()
	var out := {}
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			out["%s|%s" % [ids[i], ids[j]]] = Net.hours_between(state.region_graph, ids[i], ids[j])
	return out


## The anchor. Bordeaux-Toulouse-Marseille opens in two months apart (the far stop's km
## sets the second's build time): each opening's growth bought, its rise of worth and its
## pairs are the month's own figures, read after the same sections open in the register.
func _test_the_answer_is_what_the_month_pays() -> void:
	var state = _game()
	var ns = state.player()
	var row := _row("high_speed", ["FRI_bordeaux", "FRJ_toulouse", "FRL_marseille"], [245.0, 320.0])
	var answer: Dictionary = LineWhatIf.answer(state, _loader, ns, row)
	if not bool(answer.get("ok", false)) or (answer.get("openings", []) as Array).size() != 2:
		_fail("the two-section line answered %s, not two openings" % [answer])
		return
	var q: Dictionary = UnitPrice.quote(state, ns, _loader, row)
	row["quote"] = q
	var p: Dictionary = UnitBuild.open(state, ns, _loader, row)
	var worth: float = ns.line_worth_pct
	var target: float = ns.line_potential_target_pct
	for k in 2:
		var o: Dictionary = answer["openings"][k]
		if int(o["months"]) != int(q["sections"][k]["build_months"]) or o["sections"] != [k]:
			_fail("opening %d says sections %s at %s months, the quote %s" % [k, o["sections"], o["months"], q["sections"][k]["build_months"]])
		var before := _hours(state)
		p["sections"][k]["state"] = LK.SECTION_DONE
		LineLinks.relink(state, _loader)
		Projects.refresh(state, _loader)
		var after := _hours(state)
		if float(o["worth_pct"]) != ns.line_worth_pct - worth or float(o["growth_pct"]) != ns.line_potential_target_pct - target:
			_fail("opening %d: the what-if buys %s (worth %s), the month %s (worth %s)" % [k, o["growth_pct"], o["worth_pct"],
				ns.line_potential_target_pct - target, ns.line_worth_pct - worth])
		if float(o["total_pct"]) != ns.line_potential_target_pct:
			_fail("opening %d: the what-if's total %s, the month's target %s" % [k, o["total_pct"], ns.line_potential_target_pct])
		if float(o["growth_pct"]) <= 0.0:
			_fail("opening %d buys nothing: the test no longer reads a paying line" % k)
		worth = ns.line_worth_pct
		target = ns.line_potential_target_pct
		var listed := {}
		for pair in o["pairs"]:
			var key := "%s|%s" % [pair["from"], pair["to"]]
			listed[key] = true
			if not after.has(key) or float(pair["before_h"]) != float(before[key]) or float(pair["after_h"]) != float(after[key]):
				_fail("opening %d pair %s: %s -> %s h, the month %s -> %s" % [k, key, pair["before_h"], pair["after_h"],
					before.get(key), after.get(key)])
		for key in after:
			if float(after[key]) < float(before[key]) and not listed.has(key):
				_fail("opening %d drops %s from %s to %s h and the what-if does not list it" % [k, key, before[key], after[key]])
		if not listed.has("FRI|FRJ") and k == 0:
			_fail("the first opening does not list Bordeaux-Toulouse's pair: %s" % [o["pairs"]])


## Read-only: the state's bytes, its graph instance and the network's cached table are
## what they were (a table built for the what-if's graph and installed would freeze the
## next month on a full rebuild).
func _test_nothing_is_written() -> void:
	var state = _game()
	var graph: Dictionary = state.region_graph
	var bytes := var_to_bytes(state.to_dict())
	Net.raw_potential(graph, {})  # the foreign part cached beside the rows, as the month's index leaves it
	var table: Dictionary = Net._matrix_rows
	var foreign: Dictionary = Net._foreign_rows
	var answer: Dictionary = LineWhatIf.answer(state, _loader, state.player(),
		_row("high_speed", ["FRI_bordeaux", "FRJ_toulouse"], [245.0]))
	if not bool(answer.get("ok", false)):
		_fail("Bordeaux-Toulouse answered %s" % [answer])
	if var_to_bytes(state.to_dict()) != bytes:
		_fail("the what-if wrote the state")
	if not is_same(state.region_graph, graph):
		_fail("the what-if replaced the state's graph")
	# The same instances, not equal ones: a table built for the what-if's graph and the live
	# one rebuilt after it would end on the live graph too, at the price of a whole build.
	if not is_same(Net._matrix_rows, table) or not is_same(Net._foreign_rows, foreign) \
			or not is_same(Net._matrix_graph, graph) or not is_same(Net._foreign_graph, graph):
		_fail("the what-if moved or rebuilt the network's cached table")


## S3c runs the units a frame apart: a month that installs another graph meanwhile (a
## register line's section opening) must keep its table; the what-if's last unit reads the
## base through the table it held, never by rebuilding the old graph's (pass 1 on #581).
func _test_a_month_between_the_units_keeps_its_table() -> void:
	var state = _game()
	var drawn := _row("high_speed", ["FRI_bordeaux", "FRJ_toulouse"], [245.0])
	var undisturbed: Dictionary = LineWhatIf.answer(_game(), _loader, _game().player(), drawn)
	var job: Dictionary = LineWhatIf.start(state, _loader, state.player(), drawn)
	var graph: Dictionary = state.region_graph
	var row := _row("high_speed", ["FR1_paris", "FRJ_toulouse"], [680.0])
	row["quote"] = UnitPrice.quote(state, state.player(), _loader, row)
	var p: Dictionary = UnitBuild.open(state, state.player(), _loader, row)
	p["sections"][0]["state"] = LK.SECTION_DONE
	LineLinks.relink(state, _loader)
	if is_same(state.region_graph, graph):
		_fail("Paris-Toulouse open installed no graph: the test no longer reads a month between the units")
	var live: Dictionary = Net._matrix_rows
	while not LineWhatIf.done(job):
		LineWhatIf.run_unit(job)
	if not bool(job["result"].get("ok", false)):
		_fail("the what-if run across a month answered %s" % [job["result"]])
	if not is_same(Net._matrix_rows, live) or not is_same(Net._matrix_graph, state.region_graph):
		_fail("the what-if's last unit rebuilt the old graph's table over the month's")
	# QA on 154262bb: the figures are the held base's, the same as a run with no month between.
	if var_to_bytes(job["result"]) != var_to_bytes(undisturbed):
		_fail("across a month the what-if answered %s, undisturbed %s" % [job["result"], undisturbed])


## QA on 154262bb and pass 2: the units run one at a time with the month's own network reads
## between them (the live graph's rows and adjacency) answer the very bytes of one call, and
## leave the cached adjacency on the live graph.
func _test_interleaved_units_answer_as_one_call() -> void:
	var row := _row("high_speed", ["FRI_bordeaux", "FRJ_toulouse", "FRL_marseille"], [245.0, 320.0])
	var whole: Dictionary = LineWhatIf.answer(_game(), _loader, _game().player(), row)
	var state = _game()
	var job: Dictionary = LineWhatIf.start(state, _loader, state.player(), row)
	var adj: Dictionary = Net._adj
	while not LineWhatIf.done(job):
		LineWhatIf.run_unit(job)
		if not is_same(Net._adj, adj):
			_fail("a what-if unit moved the cached adjacency off the live graph")
			return
		Net.distances_from(state.region_graph, "FRB")
	if var_to_bytes(job["result"]) != var_to_bytes(whole):
		_fail("unit by unit the what-if answered %s, in one call %s" % [job["result"], whole])


## Pass 2: on a cold table start() builds nothing (the rows are units) and installs nothing,
## and the answer is the warm one's.
func _test_a_cold_table_is_built_in_units() -> void:
	var row := _row("high_speed", ["FRI_bordeaux", "FRJ_toulouse"], [245.0])
	var warm: Dictionary = LineWhatIf.answer(_game(), _loader, _game().player(), row)
	var state = _game()
	Net.forget(state.region_graph)
	var job: Dictionary = LineWhatIf.start(state, _loader, state.player(), row)
	var kept := 0
	for region_id in state.region_graph.get("endowment", {}):
		if (job["regions"] as Array).has(String(region_id)):
			kept += 1
	if not Net._matrix_rows.is_empty() or (job["queue"] as Array).size() <= 1 or (job["queue"] as Array).size() != kept + 1:
		_fail("on a cold table start() built %d rows and queued %d units, not its %d kept rows and the opening" % [
			Net._matrix_rows.size(), (job["queue"] as Array).size(), kept])
	while not LineWhatIf.done(job):
		LineWhatIf.run_unit(job)
	if not Net._matrix_rows.is_empty():
		_fail("the cold what-if installed a table")
	if var_to_bytes(job["result"]) != var_to_bytes(warm):
		_fail("cold the what-if answered %s, warm %s" % [job["result"], warm])


## S3c-1 (QA on #581): the answer reads the rows of the line nations' regions alone, so
## only those are built; every other row of a plan stays the base table's copy (or absent,
## cold), and Net's readers fail loudly on one (Net.unbuilt). The answer must be the bytes
## the truly unfiltered build (`every_row`: no row skipped, no `kept`) gives on the same
## state, and it must build fewer rows, or the compare proves nothing. Warm and cold for
## the first two; warm for a sweep over the four playable nations, two lines crossing a
## border (the partner's regions are in the set too) and Paris-Lille, whose growth counts
## Belgian regions it never lists (the potential's foreign part, read off a kept row).
func _test_only_the_rows_read_are_built() -> void:
	var cases := [
		["Bordeaux-Toulouse-Marseille", "FRA", _line(["FRI_bordeaux", "FRJ_toulouse", "FRL_marseille"], [245.0, 320.0], [{"FRA": 245.0}, {"FRA": 320.0}]), true],
		["Paris-Strasbourg-Stuttgart", "FRA", _line(["FR1_paris", "FRF_strasbourg", "DE1_stuttgart"], [400.0, 140.0], [{"FRA": 400.0}, {"FRA": 5.0, "DEU": 135.0}]), true],
		["Paris-Lille", "FRA", _line(["FR1_paris", "FRE_lille"], [225.0], [{"FRA": 225.0}]), false],
		["Paris-Lille-Brussels", "FRA", _line(["FR1_paris", "FRE_lille", "BE1_brussels"], [225.0, 110.0], [{"FRA": 225.0}, {"FRA": 20.0, "BEL": 90.0}]), false],
		["Berlin-Hamburg", "DEU", _line(["DE3_berlin", "DE6_hamburg"], [290.0], [{"DEU": 290.0}]), false],
		["Berlin-Poznan-Warsaw", "DEU", _line(["DE3_berlin", "PL41_poznan", "PL91_warsaw"], [270.0, 310.0], [{"DEU": 80.0, "POL": 190.0}, {"POL": 310.0}]), false],
		["London-Manchester", "GBR", _line(["UKI_london", "UKD_manchester"], [300.0], [{"GBR": 300.0}]), false],
		["Warsaw-Krakow", "POL", _line(["PL91_warsaw", "PL21_krakow"], [290.0], [{"POL": 290.0}]), false],
	]
	for c in cases:
		var colds: Array = [false, true] if bool(c[3]) else [false]
		for cold in colds:
			var built := {}
			var answers := {}
			var name := "%s, %s" % [c[0], "cold" if cold else "warm"]
			for every in [false, true]:
				var state = _game(String(c[1]))
				if cold:
					Net.forget(state.region_graph)
				elif not Net.cached(state.region_graph):
					_fail("%s: the warm case's table is not cached" % name)
				var job: Dictionary = LineWhatIf.start(state, _loader, state.player(), c[2], every)
				while not LineWhatIf.done(job):
					LineWhatIf.run_unit(job)
				var n := 0
				var warmed := 0
				for unit in job["queue"]:
					if String(unit[0]) == "row" or String(unit[0]) == "warm":
						n += 1
					if String(unit[0]) == "warm":
						warmed += 1
				if not cold and warmed != 0:
					_fail("%s: the warm case rebuilt %d base rows: it ran cold" % [name, warmed])
				built[every] = n
				answers[every] = job["result"]
				for step in job.get("steps", []):
					var pl: Dictionary = step["plan"]
					if every and pl.has("kept"):
						_fail("%s: the every-row build skipped rows" % name)
					if not every and not is_same(pl, job["base_plan"]) and (not Net.unbuilt(pl, "ITC") or Net.unbuilt(pl, String(job["regions"][0]))):
						_fail("%s: the filtered plan does not name its kept rows" % name)
				for k in (c[2]["sections"] as Array).size():
					for n_id in c[2]["sections"][k]["km_nation"]:
						for r in state.regions.get(String(n_id), []):
							if not (job["regions"] as Array).has(String(r.id)):
								_fail("%s: the set misses %s's region %s" % [name, n_id, r.id])
			if not bool(answers[false].get("ok", false)) or (answers[false]["openings"] as Array).is_empty():
				_fail("%s: no answer, %s" % [name, answers[false]])
			elif var_to_bytes(answers[false]) != var_to_bytes(answers[true]):
				_fail("%s: the filtered what-if answered %s, every row %s" % [name, answers[false], answers[true]])
			elif float(answers[false]["openings"][0]["growth_pct"]) <= 0.0:
				_fail("%s: the first opening buys nothing, so its rows were never compared" % name)
			if int(built[false]) >= int(built[true]):
				_fail("%s: the filtered what-if built %d rows, every row %d" % [name, built[false], built[true]])


## QA on 154262bb: at the N3 clamp the opening adds only what the clamp lets through, and
## nothing once on it: the month's own figures, to the bit.
func _test_at_the_clamp_it_is_what_the_month_pays() -> void:
	for room in [0.001, 0.0]:
		var state = _game()
		var ns = state.player()
		ns.line_worth_pct = LK.LINE_POTENTIAL_MAX_PCT - room
		Projects.refresh(state, _loader)
		var row := _row("high_speed", ["FRI_bordeaux", "FRJ_toulouse"], [245.0])
		var o: Dictionary = LineWhatIf.answer(state, _loader, ns, row)["openings"][0]
		var worth: float = ns.line_worth_pct
		var target: float = ns.line_potential_target_pct
		row["quote"] = UnitPrice.quote(state, ns, _loader, row)
		UnitBuild.open(state, ns, _loader, row)["sections"][0]["state"] = LK.SECTION_DONE
		LineLinks.relink(state, _loader)
		Projects.refresh(state, _loader)
		if float(o["worth_pct"]) != ns.line_worth_pct - worth or float(o["growth_pct"]) != ns.line_potential_target_pct - target \
				or float(o["total_pct"]) != ns.line_potential_target_pct or ns.line_worth_pct != LK.LINE_POTENTIAL_MAX_PCT:
			_fail("%s below the clamp: the what-if %s, the month adds %s to reach %s" % [room, o,
				ns.line_worth_pct - worth, ns.line_worth_pct])


## Pass 2: a pair the old graph could not join lists no "inf": before_h null, new_link true.
func _test_a_pair_new_to_the_graph_has_no_before() -> void:
	var fresh := LineWhatIf.pair("A", "B", INF, 3.0)
	var faster := LineWhatIf.pair("A", "B", 5.0, 3.0)
	if fresh["before_h"] != null or not bool(fresh["new_link"]) or float(fresh["after_h"]) != 3.0 \
			or float(faster["before_h"]) != 5.0 or bool(faster["new_link"]):
		_fail("pair() gave %s and %s" % [fresh, faster])


## Property 2's control: Paris-Lyon by slow rail over 3 000 km shortens no trip, so its
## opening buys exactly nothing and lists no pair.
func _test_a_line_that_saves_no_time_buys_nothing() -> void:
	var state = _game()
	var answer: Dictionary = LineWhatIf.answer(state, _loader, state.player(), _row("rail", ["FR1_paris", "FRK_lyon"], [3000.0]))
	var o: Dictionary = (answer.get("openings", [{}]) as Array)[0]
	if float(o.get("growth_pct", -1.0)) != 0.0 or float(o.get("worth_pct", -1.0)) != 0.0 \
			or not (o.get("pairs", [0]) as Array).is_empty() or not (o.get("offset", {0: 0}) as Dictionary).is_empty():
		_fail("a line slower than every trip answered %s" % [o])


## Section 3 through the what-if: worth W against the Spine's 0.30. Finished, the line
## buys max(0, W - 0.30) with the reason; running and done before the section opens, the
## same; running past the opening, or cancelled, the line buys W in full with no reason.
func _test_the_spine_offsets_with_its_reason() -> void:
	var state = _game()
	var ns = state.player()
	var spine := float(Projects.terms_of(_loader, SPINE)["potential_growth_pct"])
	var row := _row("high_speed", ["FRI_bordeaux", "FRJ_toulouse"], [245.0])
	var opens := int(UnitPrice.quote(state, ns, _loader, row)["sections"][0]["build_months"])
	ns.line_worth_pct = spine - 0.01  # the line's own worth then takes the rail past the Spine's
	var free: Dictionary = LineWhatIf.answer(state, _loader, ns, row)["openings"][0]
	var add := float(free["worth_pct"])
	if add <= 0.01 or float(free["growth_pct"]) != add or not (free["offset"] as Dictionary).is_empty():
		_fail("with no Spine the line answered %s: it should buy its whole worth, no reason" % [free])
		return
	var cases := [
		["finished", {SPINE: {"months_left": 0, "done": true}}, true],
		["done before the opening", {SPINE: {"months_left": opens, "done": false}}, true],
		["done after the opening", {SPINE: {"months_left": opens + 1, "done": false}}, false],
		["cancelled", {}, false],
	]
	for c in cases:
		ns.projects = c[1]
		var o: Dictionary = LineWhatIf.answer(state, _loader, ns, row)["openings"][0]
		var offset: Dictionary = o["offset"]
		if bool(c[2]):
			var want: float = (ns.line_worth_pct + add) - spine
			if absf(float(o["growth_pct"]) - want) > 1e-12 or offset.get("works", []) != [SPINE] \
					or float(offset.get("pct", 0.0)) != spine:
				_fail("Spine %s: the line answered %s, not %s with the Spine's reason" % [c[0], o, want])
		elif float(o["growth_pct"]) != add or not offset.is_empty():
			_fail("Spine %s: the line answered %s, not its whole %s" % [c[0], o, add])


## A running Spine that completes between the two openings: the first opening's total is
## the lines' whole worth, the second's the part above the Spine, so the growths' sum is not
## the total and total_pct carries what the economy reads.
func _test_a_spine_completing_between_openings_lowers_the_total() -> void:
	var state = _game()
	var ns = state.player()
	var spine := float(Projects.terms_of(_loader, SPINE)["potential_growth_pct"])
	var row := _row("high_speed", ["FRI_bordeaux", "FRJ_toulouse", "FRL_marseille"], [245.0, 320.0])
	var q: Dictionary = UnitPrice.quote(state, ns, _loader, row)
	ns.line_worth_pct = 0.5
	ns.projects = {SPINE: {"months_left": int(q["sections"][0]["build_months"]) + 1, "done": false}}
	var o: Array = LineWhatIf.answer(state, _loader, ns, row)["openings"]
	var first := 0.5 + float(o[0]["worth_pct"])
	var second := first + float(o[1]["worth_pct"]) - spine
	if float(o[0]["total_pct"]) != first or absf(float(o[1]["total_pct"]) - second) > 1e-12 \
			or float(o[1]["growth_pct"]) != float(o[1]["worth_pct"]):
		_fail("the Spine completing between openings: totals %s / %s, not %s / %s (growth %s)" % [
			o[0]["total_pct"], o[1]["total_pct"], first, second, o[1]["growth_pct"]])


func _test_a_refused_row_has_no_answer() -> void:
	var state = _game()
	var job: Dictionary = LineWhatIf.start(state, _loader, state.player(), _row("canal", ["FR1_paris", "FRK_lyon"], [400.0]))
	if bool(job["result"].get("ok", true)) or String(job["result"].get("refusal", "")) == "" \
			or not LineWhatIf.done(job):
		_fail("a canal line answered %s" % [job])


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_line_whatif: all checks passed")
		quit(0)
	else:
		for failure in _failures:
			printerr("FAIL: %s" % failure)
		quit(1)
