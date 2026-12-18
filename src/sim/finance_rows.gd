extends RefCounted

## V5.3 e: the finance bill's spending-verb rows (docs/design/finance-bill.md section 12;
## the author's "par la loi de finances" for screen 5, the parent's ruling for screen 6).
## A sector programme and a regional fund ride the bill instead of applying at the press:
##   "programmes": {sector: action_id}   an *_invest action at a stop, or an end_* action
##   "funds": {"start": [{region_id, share_pct, years}], "stop": [fund_id]}
## Checked by the verbs' own legality at tabling (Investment.available, RegionFunds.refusal),
## applied by their own commands at the division if the bill carries (Investment.execute,
## RegionFunds.start / stop), which stay the appliers and the harnesses' setup verbs, as
## Budget.commit does for rates. Their costs are booked by their own steps, unchanged.
##
## `verbs_pct_gdp` is the rows' cost a year in % of GDP, written on the bill at each
## tabling so the bill's position reads it (FinanceBillLaw.position, call 2: a rise of the
## infrastructure line) as a function of the bill alone.

const Investment = preload("res://src/sim/investment.gd")
const RegionFunds = preload("res://src/sim/region_funds.gd")

const UnitBuild = preload("res://src/sim/unit_build.gd")
const Lines = preload("res://src/sim/lines.gd")
const UK = preload("res://src/sim/units_constants.gd")

const PROGRAMMES := "programmes"
## V5.3 c' (docs/design/v5.3-c-register.md section 4): unit programmes, a list of
## {type, op, rows: [{region, units}], quote}; the quote is attached at tabling
## (FinanceBill.drafted) and fixed there. UNITS_COST is {line: % of GDP a year}, each
## read by the bill's position as a rise (a closure: a cut) of its line.
const UNITS := "units"
const UNITS_COST := "units_pct_gdp"
const FUNDS := "funds"
const COST := "verbs_pct_gdp"


## `bill`'s rows merged into `merged` (the tabled bill's copy): a sector's newer action
## replaces the older; a fund start or stop is appended once. `add` is a fresh order (the
## register's "Build here"), not a re-tabled text: its units rows add to the held ones.
static func merge(merged: Dictionary, bill: Dictionary, add := false) -> void:
	# Units rows (T3, T6 on #413): an incoming quote is never trusted -- it is stripped and
	# drafted() prices the row -- and a row already held (same type, op and rows) is not
	# added twice, so re-tabling the same text never doubles a programme. Content cannot
	# tell a re-tabled text from a second identical order, hence the caller's flag.
	if bill.has(UNITS):
		var list: Array = (merged.get(UNITS, []) as Array).duplicate(true)
		for row in bill[UNITS]:
			var bare: Dictionary = (row as Dictionary).duplicate(true)
			bare.erase("quote")
			if add and _add_units(list, bare):
				continue
			var held := false
			for kept in list:
				if same_units_row(kept, bare):
					held = true
			if not held:
				list.append(bare)
		merged[UNITS] = list
	if bill.has(PROGRAMMES):
		var rows: Dictionary = merged.get(PROGRAMMES, {})
		for sector in bill[PROGRAMMES]:
			rows[sector] = String(bill[PROGRAMMES][sector])
		merged[PROGRAMMES] = rows
	if bill.has(FUNDS):
		var funds: Dictionary = merged.get(FUNDS, {})
		for side in ["start", "stop"]:
			var list: Array = funds.get(side, [])
			for row in bill[FUNDS].get(side, []):
				if not list.has(row):
					list.append(row)
			if not list.is_empty():
				funds[side] = list
		merged[FUNDS] = funds


## Whether two units rows are the same text: type, op, and each region's row in any order,
## its numbers compared as numbers. A saved bill reads back through JSON with its ints
## as floats, and in Godot 4.7.2 [3] == [3.0] is false, so a plain == would hold a
## re-tabled row twice after a load. The one comparison of units rows (merge, and
## UnitBuild.refusal's two identical rows in one bill).
static func same_units_row(a: Dictionary, b: Dictionary) -> bool:
	# V5.4d: a line has no region rows; it is the same line by its own identity.
	if Lines.is_line(a) or Lines.is_line(b):
		return Lines.is_line(a) and Lines.is_line(b) and Lines.same(a, b)
	if String(a.get("type", "")) != String(b.get("type", "")) or String(a.get("op", "")) != String(b.get("op", "")):
		return false
	var ra: Array = a.get("rows", [])
	var rb: Array = b.get("rows", [])
	if ra.size() != rb.size():
		return false
	# By region, not by position: refusal() names a region once a row, so the order a
	# screen lists them in is not part of the text.
	var by_region := {}
	for r in ra:
		by_region[String(r.get("region", ""))] = [float(r.get("units", 0)), float(r.get("capacity", 0))]
	for r in rb:
		if by_region.get(String(r.get("region", ""))) != [float(r.get("units", 0)), float(r.get("capacity", 0))]:
			return false
	return true


## A fresh order's units into every held row of the same place (type, op, region set;
## never a line): all of them fold into the first, units summed region by region and its
## quote dropped so drafted() prices the whole new count now, the earlier units included
## (the price is on the region's whole order, never on how it is split: T1 on #413).
## Folding them all, not only the first, leaves no two identical rows (held [1] and [2],
## +1 would read [2] twice, which UnitBuild.refusal forbids). Only an identical region set
## folds: {FR1} beside a held {FR1, FR2} is a second row. False when no held row is of that
## place, and for a closure (it counts capacity, not units): a closure keeps the dedup.
static func _add_units(list: Array, bare: Dictionary) -> bool:
	if Lines.is_line(bare) or String(bare.get("op", "")) != UK.OP_BUILD:
		return false
	var into := -1
	var i := 0
	while i < list.size():
		var kept: Dictionary = list[i]
		if Lines.is_line(kept) or not _same_place(kept, bare):
			i += 1
			continue
		if into < 0:
			into = i
			kept.erase("quote")
			_sum_units(kept, bare)
			i += 1
		else:
			_sum_units(list[into], kept)
			list.remove_at(i)
	return into >= 0


static func _same_place(a: Dictionary, b: Dictionary) -> bool:
	if String(a.get("type", "")) != String(b.get("type", "")) or String(a.get("op", "")) != String(b.get("op", "")):
		return false
	var ra := {}
	for r in a.get("rows", []):
		ra[String(r.get("region", ""))] = true
	var rb := {}
	for r in b.get("rows", []):
		rb[String(r.get("region", ""))] = true
	return ra == rb


## `from`'s units added into `into`'s rows, region by region (build rows only).
static func _sum_units(into: Dictionary, from: Dictionary) -> void:
	var extra := {}
	for r in from.get("rows", []):
		var k := String(r.get("region", ""))
		extra[k] = int(extra.get(k, 0)) + int(r.get("units", 0))
	for r in into.get("rows", []):
		if r.has("units"):
			r["units"] = int(r["units"]) + int(extra.get(String(r.get("region", "")), 0))


## Whether any row is illegal on the live state now: true refuses the tabling (`verb`).
## The rows' cost a year the deficit preview adds (T4 on #413): the verbs' COST and each
## units line's capital (a closure: the running cost it saves).
static func yearly_cost(bill: Dictionary) -> float:
	var total := float(bill.get(COST, 0.0))
	for line in bill.get(UNITS_COST, {}):
		total += float(bill[UNITS_COST][line])
	return total


static func illegal(state, loader, ns, bill: Dictionary) -> bool:
	if bill.has(UNITS) and UnitBuild.refusal(state, ns, loader, bill[UNITS]) != "":
		return true
	var open: Array = Investment.available(state, ns, loader.investment_actions)
	for sector in bill.get(PROGRAMMES, {}):
		var action = _action(loader, String(bill[PROGRAMMES][sector]))
		if action == null or not open.has(action) or String(action.effects["investment"].get("sector", "")) != String(sector):
			return true
	var running := {}
	for row in RegionFunds.open_funds(ns):
		running[String(row["id"])] = true
	var stopping := {}
	for id in bill.get(FUNDS, {}).get("stop", []):
		if not running.has(String(id)):
			return true
		stopping[String(id)] = true
	var regions := {}
	for row in bill.get(FUNDS, {}).get("start", []):
		if regions.has(String(row["region_id"])) or RegionFunds.refusal(state, ns, loader, String(row["region_id"]),
				float(row["share_pct"]), int(row["years"]), stopping) != "":
			return true
		regions[String(row["region_id"])] = true
	return false


## The rows' cost a year in % of GDP: each programme's change to Investment.bill_pct_gdp,
## each fund opened at its estimate, each fund stopped as a saving.
static func cost_pct_gdp(state, loader, ns, bill: Dictionary) -> float:
	if ns.gdp_eur_bn <= 0.0:
		return 0.0
	var total := 0.0
	for sector in bill.get(PROGRAMMES, {}):
		var entry: Dictionary = ns.sector_investment[sector]
		var was := float(entry.get("intensity", 0.0))
		var terms: Dictionary = _action(loader, String(bill[PROGRAMMES][sector])).effects["investment"]
		var before := Investment.bill_pct_gdp(ns)
		# The verb's own arithmetic on the live register, put back at once: RegionFunds.
		# estimate's road (a temporary write, never seen outside this line).
		entry["intensity"] = float(terms.get("intensity", 0.0)) if String(terms.get("op", "")) == "invest" else 0.0
		total += Investment.bill_pct_gdp(ns) - before
		entry["intensity"] = was
	for row in bill.get(FUNDS, {}).get("start", []):
		var est: Dictionary = RegionFunds.estimate(state, ns, loader, String(row["region_id"]), float(row["share_pct"]), int(row["years"]))
		total += 100.0 * float(est.get("eur_bn_per_year", 0.0)) / ns.gdp_eur_bn
	for row in RegionFunds.open_funds(ns):
		if bill.get(FUNDS, {}).get("stop", []).has(String(row["id"])):
			total -= 100.0 * float(row["eur_bn_per_year"]) / ns.gdp_eur_bn
	return total


## A carried bill's rows, through the verbs' own commands; stops first, so a stop frees
## the cap for a start. A row no longer legal (call 3) is skipped and named.
static func apply(state, loader, ns, bill: Dictionary) -> Array:
	var skipped := []
	# The unit programmes, each opened if still legal on the live state (call 3).
	for row in bill.get(UNITS, []):
		var why := UnitBuild.refusal(state, ns, loader, [row])
		if why != "":
			skipped.append({"units": String(row.get("type", "")), "reason": why})
		else:
			UnitBuild.open(state, ns, loader, row)
	for sector in bill.get(PROGRAMMES, {}):
		var action = _action(loader, String(bill[PROGRAMMES][sector]))
		var done := Investment.execute(state, ns, loader.investment_actions, action)
		if not bool(done.get("applied", false)):
			skipped.append({"programme": String(sector), "action_id": String(action.id), "reason": "no longer on offer"})
	for id in bill.get(FUNDS, {}).get("stop", []):
		var stopped := RegionFunds.stop(state, ns, String(id))
		if not bool(stopped.get("ok", false)):
			skipped.append({"fund_id": String(id), "reason": String(stopped.get("reason", ""))})
	for row in bill.get(FUNDS, {}).get("start", []):
		var opened := RegionFunds.start(state, ns, loader, String(row["region_id"]), float(row["share_pct"]), int(row["years"]))
		if not bool(opened.get("ok", false)):
			skipped.append({"region_id": String(row["region_id"]), "reason": String(opened.get("reason", ""))})
	return skipped


static func _action(loader, action_id: String):
	for action in loader.investment_actions:
		if String(action.id) == action_id:
			return action
	return null
