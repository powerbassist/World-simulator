extends SceneTree

## V5.4d S2 (docs/design/v5.4d-route-drawing.md section 5, docs/design/v5.4d-words.md
## sections 5.3 and 5.4): a line the player draws is ONE row of the construction register,
## its sections (stop to stop) as stages. The estimate is the exact sum of the items, to
## the euro, with lo = hi = estimate; the contract and the overrun are seeded as today; a
## section opens when its own works end, the works advancing from the line's first city; a
## line counts once against the cap; a save keeps a line mid-build.
##
## The pictures' case on hand km (spec section 5): Lyon - Chambery - Turin, 262 km = 58
## plain, 74 rolling, 59 hills, 71 in two tunnels of 14 and 57 km, two bridges over a river
## priced at data/network/modes.json's high-speed figures: 311.1 plain km (the open line at its
## class multipliers and two bridges at 1 plain km) x EUR 25 M + 71 tunnel km x EUR 145 M =
## EUR 18,072,500,000. The split into two sections is this test's own (the spec gives the
## line's totals only).

const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const UnitPrice = preload("res://src/sim/unit_price.gd")
const UnitBuild = preload("res://src/sim/unit_build.gd")
const UnitOverrun = preload("res://src/sim/unit_overrun.gd")
const UnitEnvelope = preload("res://src/sim/unit_envelope.gd")
const UK = preload("res://src/sim/units_constants.gd")
const FinanceBill = preload("res://src/sim/finance_bill.gd")
const FinanceRows = preload("res://src/sim/finance_rows.gd")
const Lines = preload("res://src/sim/lines.gd")
const LK = preload("res://src/sim/lines_constants.gd")
const RK = preload("res://src/sim/route_constants.gd")

var _loader
var _failures: Array[String] = []


func _init() -> void:
	_loader = DataLoader.new()
	_loader.load_all()
	if not _loader.errors.is_empty():
		_failures.append("data did not load cleanly: %s" % [_loader.errors])
		_finish()
		return
	_test_the_pictures_case_to_the_euro()
	_test_the_mode_figures_are_the_files()
	_test_the_build_time_is_the_longest_of_three()
	_test_the_works_advance_from_the_first_city()
	_test_where_and_the_cost_share_by_km()
	_test_refusals_and_the_cap()
	_test_two_lines_are_two_rows()
	_test_a_section_of_no_length_is_refused()
	_test_the_line_drawn_the_other_way_is_the_same()
	_test_the_bill_quotes_and_the_vote_opens()
	_test_a_section_opens_when_its_works_end()
	_test_a_delay_moves_every_unopened_section()
	_test_the_overrun_card_reads_the_line()
	_test_a_save_mid_build_of_three_sections()
	_test_served_is_the_one_read()
	_finish()


func _state():
	return GameState.new_game(_loader, "FRA")


func _section(from: String, to: String, km: Dictionary, items: Array, km_region: Dictionary, km_nation: Dictionary) -> Dictionary:
	var all := {"plain": 0.0, "rolling": 0.0, "hills": 0.0, "tunnel": 0.0, "water": 0.0}
	all.merge(km, true)
	return {"from": from, "to": to, "km": all, "items": items, "km_region": km_region, "km_nation": km_nation}


## The pictures' line: two sections, the 57 km tunnel in the second.
func _pictured() -> Dictionary:
	return {"kind": LK.KIND_LINE, "type": "high_speed", "op": UK.OP_BUILD, "path": [10, 11, 12, 13],
		"sections": [
			_section("FRK_lyon", "FRK_chambery", {"plain": 58.0, "rolling": 30.0, "tunnel": 14.0},
				[{"kind": "tunnel", "km": 14.0}, {"kind": "bridge", "class": "other"}], {"FRK": 102.0}, {"FRA": 102.0}),
			_section("FRK_chambery", "ITC1_torino", {"rolling": 44.0, "hills": 59.0, "tunnel": 57.0},
				[{"kind": "tunnel", "km": 57.0}, {"kind": "bridge", "class": "other"}],
				{"FRK": 80.0, "ITC1": 80.0}, {"FRA": 80.0, "ITA": 80.0}),
		]}


## A line of plain km only, its sections' lengths in order.
func _plain(lengths: Array, path: Array = [1, 2]) -> Dictionary:
	var sections: Array = []
	for i in lengths.size():
		var km := float(lengths[i])
		sections.append(_section("FR1_a%d" % i, "FR1_a%d" % (i + 1), {"plain": km}, [], {"FR1": km}, {"FRA": km}))
	return {"kind": LK.KIND_LINE, "type": "high_speed", "op": UK.OP_BUILD, "path": path, "sections": sections}


func _test_the_pictures_case_to_the_euro() -> void:
	var state = _state()
	var q := UnitPrice.quote(state, state.player(), _loader, _pictured())
	if not bool(q.get("ok", false)):
		_fail("the pictured line was not quoted: %s" % q)
		return
	if int(q["estimate_eur"]) != 18072500000:
		_fail("the pictured line is EUR %d, not EUR 18,072,500,000" % int(q["estimate_eur"]))
	var sum := 0
	for s in q["sections"]:
		var own := 0
		for item in s["items"]:
			own += int(item["eur"])
		if own != int(s["eur"]):
			_fail("a section's items sum to %d, not its own %d" % [own, int(s["eur"])])
		sum += own
	if sum != int(q["estimate_eur"]):
		_fail("the items sum to EUR %d, not the estimate EUR %d" % [sum, int(q["estimate_eur"])])
	if float(q["estimate_eur_m"]) != 18072.5 or float(q["lo_eur_m"]) != float(q["estimate_eur_m"]) \
			or float(q["hi_eur_m"]) != float(q["estimate_eur_m"]) or float(q["width"]) != 0.0:
		_fail("a line's range is not lo = hi = the exact estimate: %s" % [[q["lo_eur_m"], q["estimate_eur_m"], q["hi_eur_m"]]])
	# The 57 km tunnel sets the second section: 57 / 7.8 km a year = 87.7 months -> 88.
	var months: Array = q["sections"].map(func(s): return int(s["build_months"]))
	if months != [30, 88] or int(q["build_months"]) != 88:
		_fail("the pictured sections build in %s months (line %d), not [30, 88] and 88" % [months, int(q["build_months"])])
	# The items, kind by kind: the open line one item a section, a tunnel each, a bridge each.
	var kinds: Array = (q["sections"][1]["items"] as Array).map(func(i): return String(i["kind"]))
	if kinds != ["open", "tunnel", "bridge"]:
		_fail("the second section's items are %s, not open, tunnel, bridge" % [kinds])
	if int(q["sections"][1]["items"][1]["eur"]) != 57 * 145000000:
		_fail("the 57 km tunnel is EUR %d, not 57 x EUR 145 M" % int(q["sections"][1]["items"][1]["eur"]))



## ONE TABLE FOR THE SEARCH AND THE PRICE. The search's limits for a mode and the quote's
## euros come from the same cells of data/network/modes.json, read once by the loader: the
## grade the search tunnels past is the file's, its tunnel weight is the file's tunnel price
## over its plain price, and a quoted tunnel or bridge is the file's figure. A copy of the
## figures in code would let the route the search draws and the price the sheet quotes come
## from two tables.
func _test_the_mode_figures_are_the_files() -> void:
	var file = JSON.parse_string(FileAccess.get_file_as_string("res://data/network/modes.json"))["modes"]
	for mode_id in LK.MODES:
		var cells: Dictionary = file[mode_id]
		var price := float(cells["price_per_km"]["value"])
		var ratio := float(cells["tunnel_per_km"]["value"]) / price
		var want := {"max_grade": float(cells["max_grade"]["value"]), "tunnel": ratio, "water": maxf(RK.WATER_MULT, ratio)}
		var got := Lines.search_mode(_loader, mode_id)
		if got != want:
			_fail("%s searches with %s, not the file's %s" % [mode_id, got, want])
		var row := _plain([10])
		row["type"] = mode_id
		row["sections"][0]["km"] = {"plain": 10.0, "tunnel": 2.0, "water": 3.0}
		row["sections"][0]["items"] = [{"kind": "tunnel", "km": 2.0}, {"kind": "bridge", "class": "navigable"},
			{"kind": "water", "km": 3.0}]
		var state = _state()
		var q := UnitPrice.quote(state, state.player(), _loader, row)
		var items: Array = q["sections"][0]["items"]
		var expect := [roundi(10.0 * price * 1e6), roundi(2.0 * float(cells["tunnel_per_km"]["value"]) * 1e6),
			roundi(float(cells["bridge_navigable"]["value"]) * price * 1e6), roundi(3.0 * maxf(RK.WATER_MULT, ratio) * price * 1e6)]
		if items.map(func(i): return int(i["eur"])) != expect:
			_fail("%s quotes %s, not the file's %s" % [mode_id, items.map(func(i): return int(i["eur"])), expect])


## Words 5.3: the LONGEST of the floor, the open line's time and the longest tunnel's time;
## never "the tunnel, else the open line".
func _test_the_build_time_is_the_longest_of_three() -> void:
	var state = _state()
	var ns = state.player()
	# 20 km of plain: the floor, 30 months, not 4.
	if int(UnitPrice.quote(state, ns, _loader, _plain([20]))["build_months"]) != LK.SECTION_FLOOR_MONTHS:
		_fail("a 20 km section does not build in the floor's 30 months")
	# 300 km of plain with a 10 km tunnel: the open line's 60 months, not the tunnel's.
	var row := _plain([300])
	row["sections"][0]["items"] = [{"kind": "tunnel", "km": 10.0}]
	row["sections"][0]["km"]["plain"] = 290.0
	row["sections"][0]["km"]["tunnel"] = 10.0
	if int(UnitPrice.quote(state, ns, _loader, row)["build_months"]) != 60:
		_fail("300 km with a short tunnel does not build in the open line's 60 months")
	# 40 km with a 39 km tunnel: the tunnel's 60 months (39 / 7.8 = 5 years).
	var deep := _plain([40])
	deep["sections"][0]["items"] = [{"kind": "tunnel", "km": 39.0}]
	deep["sections"][0]["km"]["plain"] = 1.0
	deep["sections"][0]["km"]["tunnel"] = 39.0
	if int(UnitPrice.quote(state, ns, _loader, deep)["build_months"]) != 60:
		_fail("a 39 km tunnel does not build in its 60 months")


## Words 5.4, the author's pick A: a section's open-line time counts the km from the line's
## start to its far stop. 300 km of plain with one stop at km 100: 30 months, then 60.
## And literally the rule: a short plain section after a long tunnel opens before it.
func _test_the_works_advance_from_the_first_city() -> void:
	var state = _state()
	var ns = state.player()
	var months: Array = UnitPrice.quote(state, ns, _loader, _plain([100, 200]))["sections"].map(func(s): return int(s["build_months"]))
	if months != [30, 60]:
		_fail("300 km stopped at km 100 opens at %s months, not [30, 60]" % [months])
	var row := _plain([60, 30])
	row["sections"][0]["items"] = [{"kind": "tunnel", "km": 57.0}]
	row["sections"][0]["km"]["plain"] = 3.0
	row["sections"][0]["km"]["tunnel"] = 57.0
	months = UnitPrice.quote(state, ns, _loader, row)["sections"].map(func(s): return int(s["build_months"]))
	if months != [88, 30]:
		_fail("a plain section behind a 57 km tunnel opens at %s, not [88, 30]" % [months])


func _test_where_and_the_cost_share_by_km() -> void:
	var state = _state()
	var q := UnitPrice.quote(state, state.player(), _loader, _pictured())
	var share: Dictionary = q["cost_share"]
	if absf(float(share.get("FRA", 0.0)) - 182.0 / 262.0) > 1e-12 or absf(float(share.get("ITA", 0.0)) - 80.0 / 262.0) > 1e-12:
		_fail("the cost share is %s, not FRA 182/262 and ITA 80/262 by km" % share)
	if String(q["partner"]) != "ITA":
		_fail("the partner is '%s', not ITA" % q["partner"])
	var where := {}
	for w in q["where"]:
		where["%s|%s" % [w["nation"], w["region"]]] = float(w["share"])
	if where.size() != 2 or absf(float(where.get("FRA|FRK", 0.0)) - 182.0 / 262.0) > 1e-12 \
			or absf(float(where.get("ITA|ITC1", 0.0)) - 80.0 / 262.0) > 1e-12:
		_fail("where is %s, not FRK and ITC1 by their km" % [q["where"]])
	if String(UnitPrice.quote(state, state.player(), _loader, _plain([50]))["partner"]) != "":
		_fail("a line inside the nation has a partner")
	# No km a nation holds: no share, never a NaN saved into the programme.
	var none := _plain([50])
	none["sections"][0]["km_nation"] = {"FRA": 0.0}
	var shares: Dictionary = UnitPrice.quote(state, state.player(), _loader, none)["cost_share"]
	if is_nan(float(shares.get("FRA", 0.0))):
		_fail("a line with no nation's km has a NaN cost share: %s" % shares)


func _test_refusals_and_the_cap() -> void:
	var state = _state()
	var ns = state.player()
	if UnitBuild.refusal(state, ns, _loader, [_pictured()]) != "":
		_fail("the pictured line is refused: %s" % UnitBuild.refusal(state, ns, _loader, [_pictured()]))
	var bad := _pictured()
	bad["type"] = "canal"
	if UnitBuild.refusal(state, ns, _loader, [bad]) == "":
		_fail("a line in a mode with no price is not refused")
	var empty := _pictured()
	empty["sections"] = []
	if UnitBuild.refusal(state, ns, _loader, [empty]) == "":
		_fail("a line with no section is not refused")
	# Pass 1 on #550: a row the quote could not price is refused before it is quoted, never
	# crashed on: a section without its km or ends, an item without its km, a bridge of a class
	# with no price, an item of a kind with no price (a station before T2/T4).
	var broken := {
		"no km": func(r): r["sections"][0].erase("km"),
		"no end": func(r): r["sections"][1].erase("to"),
		"a tunnel without km": func(r): r["sections"][0]["items"][0].erase("km"),
		"a bridge of no class": func(r): r["sections"][0]["items"][1]["class"] = "drawbridge",
		"a station": func(r): r["sections"][0]["items"].append({"kind": "station", "km": 0.0}),
		# Pass 2 on #550, nit 2: the VALUES, not only their presence -- a km that would price a
		# line below nothing (negative, NaN, infinite), or one that is no number at all.
		"a negative km": func(r): r["sections"][0]["km"]["plain"] = -58.0,
		"a NaN km": func(r): r["sections"][0]["km"]["rolling"] = NAN,
		"an infinite km": func(r): r["sections"][1]["km"]["hills"] = INF,
		"a km in words": func(r): r["sections"][0]["km"]["plain"] = "58",
		"a negative tunnel": func(r): _first_tunnel(r, -14.0),
		"a NaN tunnel": func(r): _first_tunnel(r, NAN),
		"km by region in a list": func(r): r["sections"][0]["km_region"] = [102.0],
		"km by nation in a list": func(r): r["sections"][0]["km_nation"] = ["FRA"],
		"km by region in words": func(r): r["sections"][0]["km_region"] = {"FRK": "102"},
		"a negative km by nation": func(r): r["sections"][1]["km_nation"] = {"FRA": 80.0, "ITA": -80.0},
		# Nit 3: the section's tunnel and water km are its tunnel and water items' km summed,
		# or the price (items) and the build time (km) read two different lines.
		"a tunnel km with no item": func(r): r["sections"][0]["items"].remove_at(0),
		"a tunnel item longer than its km": func(r): r["sections"][1]["items"][0]["km"] = 70.0,
		"water km with no item": func(r): r["sections"][0]["km"]["water"] = 5.0,
		"a water item with no km": func(r): r["sections"][0]["items"].append({"kind": "water", "km": 5.0}),
	}
	for name in broken:
		var row := _pictured()
		broken[name].call(row)
		if UnitBuild.refusal(state, ns, _loader, [row]) == "":
			_fail("a line with %s is not refused" % name)
	# The two totals are summed in another order by the search: a float's last bits agree.
	var drift := _pictured()
	drift["sections"][1]["km"]["tunnel"] = 57.0 + 1e-9
	if UnitBuild.refusal(state, ns, _loader, [drift]) != "":
		_fail("a tunnel's km a float's last bits off its item is refused")
	# One partner per line (the parent's ruling, 2026-12-07): a third nation's km is refused.
	var third := _pictured()
	third["sections"][1]["km_nation"] = {"FRA": 60.0, "ITA": 60.0, "CHE": 40.0}
	if UnitBuild.refusal(state, ns, _loader, [third]) == "":
		_fail("a line through a third nation is not refused")
	# Three programmes building: a line of two sections is ONE more (Q8), at the cap.
	for i in UK.UNIT_PROGRAMMES_MAX_OPEN - 1:
		ns.unit_programmes.append({"id": "x:%d" % i, "type": "x", "op": UK.OP_BUILD, "state": UK.STATE_BUILDING, "rows": []})
	if UnitBuild.refusal(state, ns, _loader, [_pictured()]) != "":
		_fail("a line of two sections counts more than once against the cap")
	ns.unit_programmes.append({"id": "x:9", "type": "x", "op": UK.OP_BUILD, "state": UK.STATE_BUILDING, "rows": []})
	if UnitBuild.refusal(state, ns, _loader, [_pictured()]) == "":
		_fail("a line past the cap is not refused")


## The first section's tunnel, km and item alike, at `km`.
func _first_tunnel(row: Dictionary, km: float) -> void:
	row["sections"][0]["km"]["tunnel"] = km
	row["sections"][0]["items"][0]["km"] = km


func _test_two_lines_are_two_rows() -> void:
	var state = _state()
	var ns = state.player()
	if UnitBuild.refusal(state, ns, _loader, [_plain([50], [1, 2]), _plain([50], [1, 3])]) != "":
		_fail("two different lines in one mode are read as one row twice")
	if UnitBuild.refusal(state, ns, _loader, [_plain([50], [1, 2]), _plain([50], [1, 2])]) == "":
		_fail("the same line twice in one bill is not refused")
	# A saved bill reads its numbers back as floats: still the same line.
	var back: Dictionary = JSON.parse_string(JSON.stringify(_plain([50], [1, 2])))
	if not FinanceRows.same_units_row(back, _plain([50], [1, 2])):
		_fail("a line read back from a save is not the same line")


## Two stops in one cell of the grid: nothing is built between them, yet the line was tabled,
## cost nothing and held a programme for the floor's 30 months. Refused a section at a time: a
## longer line is no more honest for one stretch of no length.
func _test_a_section_of_no_length_is_refused() -> void:
	var state = _state()
	var ns = state.player()
	for lengths in [[0], [0, 50], [50, 0], [50, 0, 50]]:
		if Lines.refusal(ns, _plain(lengths)) != Lines.NO_LENGTH:
			_fail("a line of sections %s km is not refused for its length: '%s'" % [lengths, Lines.refusal(ns, _plain(lengths))])
	var bare := _plain([50])
	bare["sections"][0]["km"] = {}
	if Lines.refusal(ns, bare) != Lines.NO_LENGTH:
		_fail("a section with no km at all is not refused for its length")
	# Any class of km is a length, not the plain km alone.
	for kind in ["rolling", "hills", "tunnel", "water"]:
		var row := _plain([0])
		row["sections"][0]["km"][kind] = 2.0
		if kind == "tunnel" or kind == "water":
			row["sections"][0]["items"] = [{"kind": kind, "km": 2.0}]
		if Lines.refusal(ns, row) != "":
			_fail("a section of 2 km of %s is refused: %s" % [kind, Lines.refusal(ns, row)])


## The same track from its last city to its first: the same works, so one row, paid once.
## The path is flat cell pairs (x, y, x, y): turned pair by pair, never number by number.
func _test_the_line_drawn_the_other_way_is_the_same() -> void:
	var line := _plain([50, 30], [1, 2, 3, 4, 5, 6])
	var back := _plain([30, 50], [5, 6, 3, 4, 1, 2])
	var ends := [["FR1_a2", "FR1_a1"], ["FR1_a1", "FR1_a0"]]
	for i in ends.size():
		back["sections"][i]["from"] = ends[i][0]
		back["sections"][i]["to"] = ends[i][1]
	var saved: Dictionary = JSON.parse_string(JSON.stringify(back))
	for other in [back, saved]:
		if not FinanceRows.same_units_row(line, other) or not FinanceRows.same_units_row(other, line):
			_fail("the same track drawn the other way is read as another line")
	# Another line: another mode, a stop that differs, the ends or the cells turned alone, a
	# cell that differs, the numbers turned one by one.
	var others := {
		"in another mode": func(r): r["type"] = "motorway",
		"with another stop": func(r): r["sections"][0]["to"] = "FR1_b"; r["sections"][1]["from"] = "FR1_b",
		"with its ends alone turned": func(r): r["path"] = [1, 2, 3, 4, 5, 6],
		"with its cells alone turned": func(r): r["sections"] = line["sections"].duplicate(true),
		"sharing part of the track": func(r): r["path"] = [5, 6, 3, 5, 1, 2],
		"with x and y swapped": func(r): r["path"] = [6, 5, 4, 3, 2, 1],
	}
	for name in others:
		var row: Dictionary = back.duplicate(true)
		others[name].call(row)
		if FinanceRows.same_units_row(line, row):
			_fail("a line %s is read as the same line" % name)
	# On the bill: the held row stays as it was tabled, with its quote, and is paid once.
	var state = _state()
	var ns = state.player()
	FinanceBill.table(state, _loader, {FinanceRows.UNITS: [line]})
	var held := JSON.stringify(ns.tabled_bill["finance"])
	var again := FinanceBill.table(state, _loader, {FinanceRows.UNITS: [back]})
	if not bool(again.get("tabled", false)) or JSON.stringify(ns.tabled_bill["finance"]) != held:
		_fail("the line drawn the other way changed the bill: %s" % [ns.tabled_bill["finance"]])


func _test_the_bill_quotes_and_the_vote_opens() -> void:
	var state = _state()
	var ns = state.player()
	var tabled := FinanceBill.table(state, _loader, {FinanceRows.UNITS: [_pictured()]})
	if not bool(tabled.get("tabled", false)):
		_fail("a line did not table: %s" % tabled)
		return
	var text: Dictionary = ns.tabled_bill["finance"]
	var row: Dictionary = text[FinanceRows.UNITS][0]
	if int(row.get("quote", {}).get("estimate_eur", 0)) != 18072500000:
		_fail("the tabled line carries no exact quote: %s" % row.get("quote"))
	if float(text.get(FinanceRows.UNITS_COST, {}).get(LK.BUDGET_LINE, 0.0)) <= 0.0:
		_fail("the bill reads no rise of the %s line: %s" % [LK.BUDGET_LINE, text.get(FinanceRows.UNITS_COST)])
	FinanceRows.apply(state, _loader, ns, text)
	var p: Dictionary = ns.unit_programmes[-1]
	if not Lines.is_line(p) or float(p["contract_eur_m"]) != float(p["estimate_eur_m"]) or int(p["estimate_eur"]) != 18072500000:
		_fail("the voted line's contract is not its exact estimate: %s" % [[p.get("contract_eur_m"), p.get("estimate_eur_m")]])
	if int(p["build_months"]) != 88 or (p["rows"] as Array).size() != 0 or (p["sections"] as Array).size() != 2:
		_fail("the voted line is not one row of two sections over 88 months: %s" % p)
	for s in p["sections"]:
		if String(s["state"]) != LK.SECTION_BUILDING:
			_fail("a section of a voted line is %s, not building" % s["state"])
	if p.has("union"):
		_fail("a line reserved the Union's money (co-financing is card S6's)")


func _open_pictured(state) -> Dictionary:
	var ns = state.player()
	var row := _pictured()
	row["quote"] = UnitPrice.quote(state, ns, _loader, row)
	return UnitBuild.open(state, ns, _loader, row)


func _test_a_section_opens_when_its_works_end() -> void:
	var state = _state()
	var p := _open_pictured(state)
	p.erase("overrun")
	var opened: Array = []
	for m in 88:
		for note in UnitBuild.tick_month(state, _loader):
			if String(note["kind"]) == LK.NOTE_SECTION_OPENED:
				opened.append([m + 1, int(note["section"])])
		if m + 1 == 29 and String(p["sections"][0]["state"]) != LK.SECTION_BUILDING:
			_fail("the first section opened before its 30 months")
	if opened != [[30, 0], [88, 1]]:
		_fail("the sections opened at %s, not [[30, 0], [88, 1]]" % [opened])
	if String(p["state"]) != UK.STATE_DONE or absf(float(p["paid_eur_m"]) - 18072.5) > 1e-6:
		_fail("the line is %s having paid %.6f, not done at EUR 18,072.5 M" % [p["state"], float(p["paid_eur_m"])])


## One clock: a section opens when the row's months left reach its lead, so the delay
## answer, which adds months to the row, moves every section not yet open by as many.
func _test_a_delay_moves_every_unopened_section() -> void:
	var state = _state()
	var ns = state.player()
	var p := _open_pictured(state)
	p.erase("overrun")
	for m in 31:
		UnitBuild.tick_month(state, _loader)
	p["ask"] = {"kind": "overrun", "posted": 0, "due": 99999, "default": UK.OVERRUN_PAY, "eur_m": float(p["capital_month_eur_m"]) * 10.0}
	if not UnitOverrun.answer_of(state, ns, _loader, p, UK.OVERRUN_SHRINK).is_empty():
		_fail("a line is offered the shrink answer: it has no units to cut")
	var left := int(p["months_left"])
	if not bool(UnitOverrun.answer(state, ns, _loader, String(p["id"]), UK.OVERRUN_DELAY)["ok"]):
		_fail("a line's overrun could not be delayed")
		return
	var extra := int(p["months_left"]) - left
	if extra != 10:
		_fail("the delay added %d months, not 10" % extra)
	var at := -1
	for m in 200:
		for note in UnitBuild.tick_month(state, _loader):
			if String(note["kind"]) == LK.NOTE_SECTION_OPENED and int(note["section"]) == 1:
				at = 31 + m + 1
	if at != 88 + extra:
		_fail("after a delay of %d months the second section opened at month %d, not %d" % [extra, at, 88 + extra])


func _test_the_overrun_card_reads_the_line() -> void:
	var state = _state()
	var ns = state.player()
	var p := _open_pictured(state)
	p["overrun"] = {"month": int(p["voted"])}
	var landed := false
	for note in UnitBuild.tick_month(state, _loader):
		if String(note["kind"]) == "overrun_landed":
			landed = true
			var want := LK.LINE_OVERRUN_SHARE * float(p["capital_month_eur_m"]) * int(p["months_left"])
			if absf(float(note["eur_m"]) - want) > 1e-6:
				_fail("a line's overrun card is EUR %.3f M, not its share of what is left, %.3f" % [float(note["eur_m"]), want])
	if not landed:
		_fail("a line's overrun card did not land")
	var q := UnitPrice.quote(state, ns, _loader, _pictured())
	if float(q["odds"]) < UK.UNIT_ODDS_MIN or float(q["odds"]) > UK.UNIT_ODDS_MAX:
		_fail("a line's odds %.3f are outside the register's clamp" % float(q["odds"]))


func _test_a_save_mid_build_of_three_sections() -> void:
	var state = _state()
	var ns = state.player()
	var row := _plain([100, 100, 100], [5, 6, 7, 8])
	row["quote"] = UnitPrice.quote(state, ns, _loader, row)
	var p := UnitBuild.open(state, ns, _loader, row)
	p.erase("overrun")
	for m in 35:
		UnitBuild.tick_month(state, _loader)
	var back = ns.from_dict(JSON.parse_string(JSON.stringify(ns.to_dict())))
	var b: Dictionary = back.unit_programmes[-1]
	if not Lines.is_line(b) or int(b["estimate_eur"]) != int(p["estimate_eur"]) or (b["sections"] as Array).size() != 3 \
			or Array(b["path"]).map(func(c): return int(c)) != [5, 6, 7, 8]:
		_fail("the line came back as %s" % b)
		return
	if (b["sections"] as Array).map(func(s): return String(s["state"])) != [LK.SECTION_DONE, LK.SECTION_BUILDING, LK.SECTION_BUILDING]:
		_fail("the saved sections read %s" % [(b["sections"] as Array).map(func(s): return s["state"])])
	state.nations[ns.id] = back
	var opened: Array = []
	for m in 60:
		for note in UnitBuild.tick_month(state, _loader):
			if String(note["kind"]) == LK.NOTE_SECTION_OPENED:
				opened.append([35 + m + 1, int(note["section"])])
	if opened != [[40, 1], [60, 2]]:
		_fail("the saved line's sections opened at %s, not [[40, 1], [60, 2]]" % [opened])


func _test_served_is_the_one_read() -> void:
	var state = _state()
	var p := _open_pictured(state)
	if not Lines.served(state, p, 0) or not Lines.served(state, p, 1):
		_fail("a section is not served in V5.4d (Q15: always true)")


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_lines: all checks passed")
		quit(0)
	else:
		for failure in _failures:
			printerr("FAIL: %s" % failure)
		quit(1)
