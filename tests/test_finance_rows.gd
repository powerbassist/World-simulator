extends SceneTree

## V5.3 e: spending verbs as rows of the finance bill (docs/design/finance-bill.md section
## 12; the author's "par la loi de finances", the parent's go of 2026-11-14). A sector
## programme ({"programmes": {sector: action_id}}) and a regional fund ({"funds": {"start":
## [...], "stop": [...]}}) ride the bill: checked by their own verb at tabling, applied by
## their own command at the division if the bill carries, their cost booked by their own
## step. End to end per verb: tabled, carried, applied, booked; refused and withdrawn
## apply nothing; a row illegal by the division is skipped and named, the rest applies.

const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const Government = preload("res://src/sim/government.gd")
const Division = preload("res://src/sim/division.gd")
const FinanceBill = preload("res://src/sim/finance_bill.gd")
const FinanceBillLaw = preload("res://src/sim/finance_bill_law.gd")
const Investment = preload("res://src/sim/investment.gd")
const RegionFunds = preload("res://src/sim/region_funds.gd")
const WorldMonth = preload("res://src/sim/world_month.gd")
const FinanceRows = preload("res://src/sim/finance_rows.gd")
const UnitsLoader = preload("res://src/core/loaders/units_loader.gd")
const UnitPrice = preload("res://src/sim/unit_price.gd")
const UK = preload("res://src/sim/units_constants.gd")
const Cabinet = preload("res://src/sim/cabinet.gd")

## test_finance_bill's TINKERING: fails in France once the social democrats leave.
const TINKERING := {
	"spending_pct_gdp": {"education": 1.0, "pensions": -1.0, "infrastructure": 1.5},
	"tax_rates_pct": {"income": 1.0, "corporate": -1.0, "vat": 1.0},
}

var _loader
var _failures: Array[String] = []


func _init() -> void:
	_loader = DataLoader.new()
	_loader.load_all()
	if not _loader.errors.is_empty():
		_fail("data did not load cleanly: %s" % [_loader.errors])
		_finish()
		return
	_check_a_programme_through_the_bill()
	_check_a_fund_through_the_bill()
	_check_a_fund_stopped_through_the_bill()
	_check_a_bills_stop_frees_its_start()
	_check_a_row_not_open_now_refuses_the_tabling()
	_check_an_illegal_row_refuses_the_tabling()
	_check_an_amendment_replaces_a_programme_and_adds_a_fund_once()
	_check_a_programme_no_longer_on_offer_is_skipped_and_named()
	_check_a_defeated_bill_applies_no_row()
	_check_a_withdrawn_bill_applies_no_row()
	_check_a_row_illegal_at_the_division_is_skipped_and_named()
	_check_a_row_moves_the_bill_toward_infrastructure()
	_check_a_fresh_units_order_adds_to_the_held_row()
	_check_a_summed_row_is_priced_again_and_saved()
	_finish()


func _finish() -> void:
	if _failures.is_empty():
		print("PASS tests/test_finance_rows.gd")
		quit(0)
		return
	for f in _failures:
		printerr("FAIL " + f)
	quit(1)


func _fail(msg: String) -> void:
	_failures.append(msg)


func _new_state():
	var state = GameState.new_game(_loader, "FRA")
	state.year = 2026
	state.month = 1
	return state


func _region(state) -> String:
	return String(state.regions["FRA"][0].id)


func _fund_rule() -> Dictionary:
	return RegionFunds.limits(_loader)


func _check_a_programme_through_the_bill() -> void:
	var state = _new_state()
	var ns = state.player()
	var blocs: Dictionary = ns.bloc_offset.duplicate()
	var tabled := FinanceBill.table(state, _loader, {"programmes": {"industry": "industrial_renewal"}})
	if not bool(tabled.get("tabled", false)):
		_fail("programme: the row was not tabled: %s" % [tabled])
		return
	if Investment.intensity_of(ns, "industry") != 0.0 or ns.bloc_offset != blocs:
		_fail("programme: the tabling started the programme or wrote its blocs")
	state.month = 2
	var report := WorldMonth.tick_month(state, _loader)
	var division: Dictionary = report.get("division", {})
	if not bool(division.get("passed", false)) or Investment.intensity_of(ns, "industry") != 0.55:
		_fail("programme: the carried bill did not start it at the division: %s, intensity %s" % [division.get("passed"), Investment.intensity_of(ns, "industry")])
	if float(ns.investment_bill_pct_gdp) <= 0.0:
		_fail("programme: the close the bill divided in booked no programme bill")
	if ns.bloc_offset == blocs:
		_fail("programme: the programme's bloc offsets were not written at the division")


func _check_a_fund_through_the_bill() -> void:
	var state = _new_state()
	var ns = state.player()
	var rule := _fund_rule()
	var start := {"region_id": _region(state), "share_pct": float(rule["share_pct"][0]), "years": int(rule["years"][0])}
	var tabled := FinanceBill.table(state, _loader, {"funds": {"start": [start]}})
	if not bool(tabled.get("tabled", false)) or not ns.region_funds.is_empty():
		_fail("fund: the row was not tabled, or the tabling opened it: %s" % [tabled])
		return
	state.month = 2
	WorldMonth.tick_month(state, _loader)
	if RegionFunds.open_funds(ns).size() != 1 or float(ns.region_fund_bill_pct_gdp) <= 0.0:
		_fail("fund: the carried bill did not open it and book its bill: %s, %s" % [RegionFunds.open_funds(ns).size(), ns.region_fund_bill_pct_gdp])


func _check_a_fund_stopped_through_the_bill() -> void:
	var state = _new_state()
	var ns = state.player()
	var rule := _fund_rule()
	var opened := RegionFunds.start(state, ns, _loader, _region(state), float(rule["share_pct"][0]), int(rule["years"][0]))
	var tabled := FinanceBill.table(state, _loader, {"funds": {"stop": [String(opened["id"])]}})
	if not bool(tabled.get("tabled", false)) or RegionFunds.open_funds(ns).size() != 1:
		_fail("stop: not tabled, or the tabling stopped it at once: %s" % [tabled])
		return
	Division.divide(state, _loader)
	if not RegionFunds.open_funds(ns).is_empty():
		_fail("stop: the carried bill left the fund running")


## The tier review's B3: a bill's stops run before its starts at the division (FinanceRows.
## apply), so a start is judged on the register they leave: the region a stop frees, and the
## cap at its full count with one stopped. Both were refused at tabling against the live
## register. Neither tabling writes the register.
func _check_a_bills_stop_frees_its_start() -> void:
	var state = _new_state()
	var ns = state.player()
	var rule := _fund_rule()
	var share := float(rule["share_pct"][0])
	var years := int(rule["years"][0])
	var old := RegionFunds.start(state, ns, _loader, _region(state), share, years)
	var bill := {"funds": {"stop": [String(old["id"])], "start": [{"region_id": _region(state), "share_pct": share, "years": years}]}}
	var tabled := FinanceBill.table(state, _loader, bill)
	if not bool(tabled.get("tabled", false)):
		_fail("stop frees: a bill that stops a region's fund and starts another there was refused: %s" % [tabled])
	else:
		if RegionFunds.open_funds(ns).size() != 1:
			_fail("stop frees: the tabling stopped the live fund")
		Division.divide(state, _loader)
		var open := RegionFunds.open_funds(ns)
		if open.size() != 1 or String(open[0]["id"]) == String(old["id"]):
			_fail("stop frees: the carried bill did not replace the fund: %s" % [open])

	state = _new_state()
	ns = state.player()
	var regions: Array = state.regions["FRA"]
	var ids := []
	var funded := {}
	for region in regions:
		if ids.size() == int(rule["max_open"]):
			break
		var opened := RegionFunds.start(state, ns, _loader, String(region.id), share, years)
		if bool(opened.get("ok", false)):
			ids.append(String(opened["id"]))
			funded[String(region.id)] = true
	# A region with no fund of its own, refused by the cap alone.
	var free := ""
	for region in regions:
		if not funded.has(String(region.id)) and RegionFunds.refusal(state, ns, _loader, String(region.id), share, years) \
				== "The most development funds that can run at once are already running.":
			free = String(region.id)
			break
	if ids.size() != int(rule["max_open"]) or free == "":
		_fail("cap: could not stage the cap full with a region left: %d funds" % ids.size())
		return
	tabled = FinanceBill.table(state, _loader, {"funds": {"stop": [ids[0]], "start": [{"region_id": free, "share_pct": share, "years": years}]}})
	if not bool(tabled.get("tabled", false)):
		_fail("cap: a bill that stops one fund to start another under the cap was refused: %s" % [tabled])


## QA's T1 on #345 (F1): real actions, each only not open NOW, so it is the refusal that
## answers and not a crash on a missing action further down the tabling.
func _check_a_row_not_open_now_refuses_the_tabling() -> void:
	var running = _new_state()
	Investment.execute(running, running.player(), _loader.investment_actions, _action("industrial_renewal"))
	var cases := [
		["an end with no programme running", _new_state(), {"programmes": {"industry": "end_industrial_programme"}}],
		["a second programme on a running one", running, {"programmes": {"industry": "reindustrialisation"}}],
	]
	for case in cases:
		var state = case[1]
		var ns = state.player()
		var blocs: Dictionary = ns.bloc_offset.duplicate()
		var got := FinanceBill.table(state, _loader, case[2])
		if bool(got.get("tabled", false)) or not bool(got.get("verb", false)):
			_fail("not open: %s was tabled: %s" % [case[0], got])
		if not ns.tabled_bill.is_empty() or ns.bloc_offset != blocs:
			_fail("not open: %s wrote something" % case[0])


func _action(action_id: String):
	for action in _loader.investment_actions:
		if String(action.id) == action_id:
			return action
	return null


## QA's T1 on #345 (F3, F4): an amendment's newer action replaces a sector's older one, and
## a fund start tabled twice is carried once.
func _check_an_amendment_replaces_a_programme_and_adds_a_fund_once() -> void:
	var state = _new_state()
	var ns = state.player()
	var rule := _fund_rule()
	var start := {"region_id": _region(state), "share_pct": float(rule["share_pct"][0]), "years": int(rule["years"][0])}
	FinanceBill.table(state, _loader, {"programmes": {"industry": "industrial_renewal"}, "funds": {"start": [start]}})
	FinanceBill.table(state, _loader, {"programmes": {"industry": "reindustrialisation"}, "funds": {"start": [start]}})
	var bill: Dictionary = ns.tabled_bill.get("finance", {})
	if String(bill.get("programmes", {}).get("industry", "")) != "reindustrialisation":
		_fail("amend: the sector kept %s, not the newer action" % bill.get("programmes", {}).get("industry", ""))
	if (bill.get("funds", {}).get("start", []) as Array).size() != 1:
		_fail("amend: the same fund start is carried %d times" % (bill.get("funds", {}).get("start", []) as Array).size())


## QA's T1 on #345 (F5): a programme no longer on offer by the division (one started in the
## sector another way) is skipped and named; the bill's rate still applies.
func _check_a_programme_no_longer_on_offer_is_skipped_and_named() -> void:
	var state = _new_state()
	var ns = state.player()
	var vat := float(ns.tax_rates_pct["vat"])
	FinanceBill.table(state, _loader, {"tax_rates_pct": {"vat": 1.0}, "programmes": {"industry": "reindustrialisation"}})
	Investment.execute(state, ns, _loader.investment_actions, _action("industrial_renewal"))
	var result := Division.divide(state, _loader)
	if not bool(result.get("passed", false)):
		_fail("skipped programme: the staged bill did not carry (stage broken)")
		return
	var skipped: Array = result.get("skipped", [])
	if skipped.size() != 1 or String(skipped[0].get("programme", "")) != "industry" or String(skipped[0].get("action_id", "")) != "reindustrialisation":
		_fail("skipped programme: not named: %s" % [skipped])
	if Investment.intensity_of(ns, "industry") != 0.55 or not is_equal_approx(float(ns.tax_rates_pct["vat"]), vat + 1.0):
		_fail("skipped programme: the running programme changed, or the rest did not apply")


func _check_an_illegal_row_refuses_the_tabling() -> void:
	var cases := {
		"an action of another sector": {"programmes": {"industry": "farm_modernisation"}},
		"an action that does not exist": {"programmes": {"industry": "no_such_programme"}},
		"a fund in no region": {"funds": {"start": [{"region_id": "atlantis", "share_pct": 1.0, "years": 2}]}},
		"a stop of no fund": {"funds": {"stop": ["fund_0"]}},
	}
	for label in cases:
		var state = _new_state()
		var ns = state.player()
		var blocs: Dictionary = ns.bloc_offset.duplicate()
		var got := FinanceBill.table(state, _loader, cases[label])
		if bool(got.get("tabled", false)) or not bool(got.get("verb", false)):
			_fail("refused: %s was tabled: %s" % [label, got])
		if not ns.tabled_bill.is_empty() or ns.bloc_offset != blocs:
			_fail("refused: %s wrote something" % label)


func _minority(state) -> void:
	var ns = state.player()
	var by_id := {}
	for party in _loader.parties["FRA"]:
		by_id[party.id] = party
	ns.coalition_party_ids.erase("parti_social_uni")
	ns.coalition_position = Government.position_of(ns.seats_by_party, ns.coalition_party_ids, by_id)


func _check_a_defeated_bill_applies_no_row() -> void:
	var state = _new_state()
	var ns = state.player()
	_minority(state)
	var bill: Dictionary = TINKERING.duplicate(true)
	bill["programmes"] = {"industry": "industrial_renewal"}
	FinanceBill.table(state, _loader, bill)
	var blocs: Dictionary = ns.bloc_offset.duplicate()
	var result := Division.divide(state, _loader)
	if bool(result.get("passed", true)):
		_fail("defeated: the staged bill carried (stage broken)")
		return
	if Investment.intensity_of(ns, "industry") != 0.0 or ns.bloc_offset != blocs:
		_fail("defeated: a defeated bill started its programme or wrote its blocs")


func _check_a_withdrawn_bill_applies_no_row() -> void:
	var state = _new_state()
	var ns = state.player()
	FinanceBill.table(state, _loader, {"programmes": {"industry": "industrial_renewal"}})
	FinanceBill.withdraw(state)
	Division.divide(state, _loader)
	if Investment.intensity_of(ns, "industry") != 0.0:
		_fail("withdrawn: a withdrawn bill started its programme")


## A fund opened in the region by another way before the close: the bill's start is no
## longer legal there. It is skipped and named; the bill's rate and programme still apply.
func _check_a_row_illegal_at_the_division_is_skipped_and_named() -> void:
	var state = _new_state()
	var ns = state.player()
	var rule := _fund_rule()
	var region := _region(state)
	var start := {"region_id": region, "share_pct": float(rule["share_pct"][0]), "years": int(rule["years"][0])}
	var vat := float(ns.tax_rates_pct["vat"])
	FinanceBill.table(state, _loader, {"tax_rates_pct": {"vat": 1.0}, "programmes": {"industry": "industrial_renewal"},
		"funds": {"start": [start]}})
	RegionFunds.start(state, ns, _loader, region, float(rule["share_pct"][0]), int(rule["years"][0]))
	var result := Division.divide(state, _loader)
	if not bool(result.get("passed", false)):
		_fail("skipped: the staged bill did not carry (stage broken)")
		return
	if not is_equal_approx(float(ns.tax_rates_pct["vat"]), vat + 1.0) or Investment.intensity_of(ns, "industry") != 0.55:
		_fail("skipped: the rest of the bill did not apply")
	var skipped: Array = result.get("skipped", [])
	if skipped.size() != 1 or String(skipped[0].get("region_id", "")) != region or String(skipped[0].get("reason", "")) == "":
		_fail("skipped: the illegal fund is not named with its reason: %s" % [skipped])
	if RegionFunds.open_funds(ns).size() != 1:
		_fail("skipped: a second fund opened in the region")


## Call 2 (a): a row reads as a rise of the infrastructure line, sized by its cost.
func _check_a_row_moves_the_bill_toward_infrastructure() -> void:
	var state = _new_state()
	var ns = state.player()
	FinanceBill.table(state, _loader, {"programmes": {"industry": "reindustrialisation"}})
	var finance: Dictionary = ns.tabled_bill["finance"]
	var cost := float(finance.get("verbs_pct_gdp", 0.0))
	if cost <= 0.0:
		_fail("position: the programme's cost was not carried on the bill: %s" % [finance])
		return
	var as_line := FinanceBillLaw.position(ns, {"spending_pct_gdp": {"infrastructure": cost}})
	if FinanceBillLaw.position(ns, finance) != as_line or as_line == ns.coalition_position:
		_fail("position: the programme does not read as an infrastructure rise of its cost")


## V5.4 (Interface's ask, "Build here"): a fresh order (add = true) of the units a held row
## already orders in the same region sums into that row, priced again for the new count;
## the default (add = false) keeps merge()'s dedup, so re-tabling one text never doubles.
## Reads the units fixture (round numbers, never a source) through its own loader.
func _check_a_fresh_units_order_adds_to_the_held_row() -> void:
	var loader = DataLoader.new()
	loader.load_all()
	UnitsLoader.load_units(loader, "res://tests/fixtures/units")
	var one := {FinanceRows.UNITS: [{"type": "fixture_school", "op": UK.OP_BUILD, "rows": [{"region": "FR1", "units": 1}]}]}
	var state = GameState.new_game(loader, "FRA")
	var ns = state.player()
	FinanceBill.table(state, loader, one.duplicate(true), false, true)
	var second := FinanceBill.table(state, loader, one.duplicate(true), false, true)
	var rows: Array = ns.tabled_bill.get("finance", {}).get(FinanceRows.UNITS, [])
	if not bool(second.get("tabled", false)) or rows.size() != 1 or int(rows[0]["rows"][0]["units"]) != 2:
		_fail("units-add: a second order of 1 did not make one row of 2: %s %s" % [second, rows])
		return
	var two := {"type": "fixture_school", "op": UK.OP_BUILD, "rows": [{"region": "FR1", "units": 2}]}
	var quote: Dictionary = UnitPrice.quote(state, ns, loader, two)
	if float(rows[0]["quote"]["estimate_eur_m"]) != float(quote["estimate_eur_m"]):
		_fail("units-add: the summed row is quoted %s, not the price of 2, %s" % [rows[0]["quote"]["estimate_eur_m"], quote["estimate_eur_m"]])
	var cost: Dictionary = ns.tabled_bill["finance"][FinanceRows.UNITS_COST]
	if float(cost.get("education", 0.0)) != float(quote["line_pct_gdp_year"]):
		_fail("units-add: the bill's education cost is %s, not the price of 2's %s" % [cost, quote["line_pct_gdp_year"]])
	# Held [1] and [2] in one region (two texts, the default path), then a fresh +1: summing
	# into the first alone would leave two identical rows of 2, which refusal() forbids.
	state = GameState.new_game(loader, "FRA")
	ns = state.player()
	FinanceBill.table(state, loader, one.duplicate(true))
	FinanceBill.table(state, loader, {FinanceRows.UNITS: [two.duplicate(true)]})
	var third := FinanceBill.table(state, loader, one.duplicate(true), false, true)
	rows = ns.tabled_bill["finance"][FinanceRows.UNITS]
	if not bool(third.get("tabled", false)) or rows.size() != 1 or int(rows[0]["rows"][0]["units"]) != 4:
		_fail("units-add: held 1 and 2, plus 1, is not one row of 4: %s %s" % [third, rows])
	# The default path: the same text twice is held once.
	state = GameState.new_game(loader, "FRA")
	ns = state.player()
	FinanceBill.table(state, loader, one.duplicate(true))
	FinanceBill.table(state, loader, one.duplicate(true))
	rows = ns.tabled_bill["finance"][FinanceRows.UNITS]
	if rows.size() != 1 or int(rows[0]["rows"][0]["units"]) != 1:
		_fail("units-add: re-tabling without add changed the held row: %s" % [rows])
	# A closure counts capacity, not units: with add it keeps the dedup, and two held
	# closures of one place stay two (folding them would drop one's capacity).
	var shut := func(cap: int) -> Dictionary:
		return {"type": "fixture_school", "op": UK.OP_DEMOLISH, "rows": [{"region": "FR1", "capacity": cap}]}
	var held := {FinanceRows.UNITS: [shut.call(100), shut.call(200)]}
	FinanceRows.merge(held, {FinanceRows.UNITS: [shut.call(100)]}, true)
	if (held[FinanceRows.UNITS] as Array).size() != 2 or int(held[FinanceRows.UNITS][1]["rows"][0]["capacity"]) != 200:
		_fail("units-add: a closure order with add changed the held closures: %s" % [held[FinanceRows.UNITS]])


## Pass 2 on #599: the summed row is priced again now, its earlier units included (the
## price is on the region's whole order), it survives a save, a repeated region in the
## incoming row sums, and {FR1} beside a held {FR1, FRB} is a second row, not a fold.
func _check_a_summed_row_is_priced_again_and_saved() -> void:
	var loader = DataLoader.new()
	loader.load_all()
	UnitsLoader.load_units(loader, "res://tests/fixtures/units")
	var school := func(rows: Array) -> Dictionary:
		return {FinanceRows.UNITS: [{"type": "fixture_school", "op": UK.OP_BUILD, "rows": rows}]}
	var state = GameState.new_game(loader, "FRA")
	var ns = state.player()
	FinanceBill.table(state, loader, school.call([{"region": "FR1", "units": 1}]), false, true)
	var width := float(ns.tabled_bill["finance"][FinanceRows.UNITS][0]["quote"]["width"])
	Cabinet.vacate(state, "education")
	FinanceBill.table(state, loader, school.call([{"region": "FR1", "units": 1}]), false, true)
	var row: Dictionary = ns.tabled_bill["finance"][FinanceRows.UNITS][0]
	if float(row["quote"]["width"]) != UK.UNIT_FOG_MAX or width == UK.UNIT_FOG_MAX:
		_fail("units-add: the summed row was not priced again at the vacant seat (width %s, first %s)" % [row["quote"]["width"], width])
	# A save: the summed row reads back as the same text, its quote whole.
	var back = ns.from_dict(JSON.parse_string(JSON.stringify(ns.to_dict())))
	var saved: Dictionary = back.tabled_bill["finance"][FinanceRows.UNITS][0]
	if not FinanceRows.same_units_row(saved, row) or absf(float(saved["quote"]["estimate_eur_m"]) - float(row["quote"]["estimate_eur_m"])) > 1e-9:
		_fail("units-add: the summed row did not survive a save: %s vs %s" % [saved, row])
	# A region named twice in the incoming row sums (merge alone: refusal() refuses that text).
	var merged := {FinanceRows.UNITS: [{"type": "fixture_school", "op": UK.OP_BUILD, "rows": [{"region": "FR1", "units": 1}]}]}
	FinanceRows.merge(merged, school.call([{"region": "FR1", "units": 1}, {"region": "FR1", "units": 2}]), true)
	if int(merged[FinanceRows.UNITS][0]["rows"][0]["units"]) != 4:
		_fail("units-add: a repeated region did not sum: %s" % [merged[FinanceRows.UNITS]])
	# {FR1} into a held {FR1, FRB}: not the same place, so a second row, and the bill tables.
	state = GameState.new_game(loader, "FRA")
	ns = state.player()
	FinanceBill.table(state, loader, school.call([{"region": "FR1", "units": 1}, {"region": "FRB", "units": 1}]))
	var more := FinanceBill.table(state, loader, school.call([{"region": "FR1", "units": 1}]), false, true)
	var rows: Array = ns.tabled_bill["finance"][FinanceRows.UNITS]
	if not bool(more.get("tabled", false)) or rows.size() != 2:
		_fail("units-add: {FR1} beside a held {FR1, FRB} is not a second row: %s %s" % [more, rows])
