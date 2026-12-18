extends RefCounted

## V5.4d S2 (docs/design/v5.4d-route-drawing.md section 5, docs/design/v5.4d-words.md
## sections 5.3 and 5.4): a line the player draws, as ONE row of the construction register
## (`ns.unit_programmes`), its sections as stages. The register's machine runs it as it runs
## a unit programme (UnitBuild.open, tick_month, UnitOverrun); this file is what differs.
##
## THE ROW. A bill row {kind: line, type: a mode of LK.MODES, op: build, path: the traced
## cells, sections: [{from, to, km {plain, rolling, hills, tunnel, water}, items [{kind
## tunnel|water|bridge, km | class}], km_region, km_nation}]}: the route search's result
## per stretch, merged stop to stop by the caller. Voted, it gains the quote's figures and
## `rows` = [] (no units: the register's capacity reads skip it, the shrink answer is never
## offered), `partner`, `where`, `cost_share`, and its sections' `state` and `lead`.
##
## THE PRICE IS THE ITEMS (Q20). Each item is priced once, in whole euros: the open line
## (its plain, rolling and hills km at their multipliers) and each stretch of open water at
## the mode's water weight (search_mode) x its price per plain km, each tunnel at the mode's price per tunnel km,
## each bridge at its class's plain km x the price per plain km (data/network/modes.json,
## loader.line_modes). The estimate is their sum, so the items summed
## back are the estimate to the euro; lo = hi = estimate, the contract drawn between them
## is the estimate, and the overrun stays the seeded risk.
##
## ONE CLOCK. A section's build time is the longest of the floor, the open line's time
## (the km from the LINE's start to its far stop: the works advance from the first city,
## the author's pick A) and its longest tunnel's time (dug from the vote). The row's
## `build_months` is the longest; a section's `lead` is the row's months less its own, and
## it opens when the row's `months_left` reaches its lead. A delay answer adds months to
## the row, so every section not yet open moves back by as many, with no second counter.
## Literally the rule: a short plain section behind a long tunnel opens first.
##
## Rule 2: no UI. Who pays what (cost_share) is stored, never billed here: the whole
## contract is the player's until card S6 splits it.

const LK = preload("res://src/sim/lines_constants.gd")
# The search's own class multipliers and open-water figure: the price reads the table the
# search costs a route with, never a copy.
const RK = preload("res://src/sim/route_constants.gd")
const UK = preload("res://src/sim/units_constants.gd")


static func is_line(row: Dictionary) -> bool:
	return String(row.get("kind", "")) == LK.KIND_LINE



## The route search's limits for `mode_id` ({max_grade, tunnel}, RouteSearch.start's `mode`),
## from the same cells the quote prices with: a step steeper than the file's grade tunnels,
## a tunnel km weighs its price over a plain km's, and open water weighs RK.WATER_MULT or the
## tunnel's weight, whichever is larger (never cheaper than a tunnel: route_constants.gd), so
## the route the search draws is the cheapest under the price the sheet then quotes.
static func search_mode(loader, mode_id: String) -> Dictionary:
	assert(loader.line_modes.has(mode_id), "no mode '%s' in loader.line_modes: modes.json did not load" % mode_id)
	var m: Dictionary = loader.line_modes[mode_id]
	var tunnel := float(m["tunnel_per_km"]) / float(m["price_per_km"])
	return {"max_grade": float(m["max_grade"]), "tunnel": tunnel, "water": maxf(RK.WATER_MULT, tunnel)}


const UNPRICED := "A line is built in a mode with a price, from stop to stop."
const NO_LENGTH := "Two stops of this line are in the same place. Move one or remove it."


## Why the line cannot be tabled by `ns`; "" when it can. A row quote() could not price is
## refused here, never crashed on there (pass 1 on #550): each section names its ends and its
## km, each item is one with a price (a tunnel or water with its km, a bridge of a priced
## class). Every km, the section's, an item's, by region and by nation, is a finite number
## >= 0 (pass 2: a negative or NaN km priced a line below nothing). A section's tunnel and
## water km are its tunnel and water items' km summed (pass 2): the items set the price and
## the km the build time, so a mismatch is refused, never re-derived, since either side
## could be the wrong one. One partner per line (the parent's ruling, 2026-12-07), as the
## search masks it. A section of no km (two stops in one cell of the grid) is refused on its
## own, not only a line of none: nothing is built there, yet it would hold the floor's months
## and could join two regions for nothing.
static func refusal(ns, row: Dictionary) -> String:
	if not LK.MODES.has(String(row.get("type", ""))) or String(row.get("op", "")) != UK.OP_BUILD \
			or (row.get("sections", []) as Array).is_empty():
		return UNPRICED
	var foreign := {}
	for s in row["sections"]:
		if typeof(s) != TYPE_DICTIONARY or not _lengths(s.get("km")) or not _lengths(s.get("km_region", {})) \
				or not _lengths(s.get("km_nation", {})) \
				or String(s.get("from", "")) == "" or String(s.get("to", "")) == "":
			return UNPRICED
		var in_items := {"tunnel": 0.0, "water": 0.0}
		for item in s.get("items", []):
			if not _priced(item):
				return UNPRICED
			if in_items.has(String(item["kind"])):
				in_items[item["kind"]] += float(item["km"])
		for kind in in_items:
			if absf(float(s["km"].get(kind, 0.0)) - float(in_items[kind])) > LK.KM_AGREE:
				return UNPRICED
		if _sum(s["km"]) <= 0.0:
			return NO_LENGTH
		for n in s.get("km_nation", {}):
			if String(n) != String(ns.id):
				foreign[n] = true
	if foreign.size() > 1:
		return "A line runs through the nation and one partner at most."
	return ""


## Whether two bill rows are the same line: its mode, its sections' ends and its traced
## cells, the numbers compared as whole numbers (a saved bill reads them back as floats).
## Drawn from its last city to its first it is the same line, the same works paid once. A
## track shared in part is another line.
## shortcut: the search breaks equal-cost ties by its direction, so about a third of city
## pairs trace other cells backwards and still read as two lines (measured 2026-12-15, 48
## cases); when that matters, search every pair in one direction and turn the cells.
static func same(a: Dictionary, b: Dictionary) -> bool:
	return String(a.get("type", "")) == String(b.get("type", "")) and (_track(a) == _track(b) or _track(a) == _track(b, true))


## The budget line a row's capital is billed to: a line's, else its unit type's.
static func budget_line(loader, row: Dictionary) -> String:
	return LK.BUDGET_LINE if is_line(row) else String(loader.unit_types[String(row["type"])]["line"])


## The share of what is left to pay an overrun card asks: a line's, else its unit type's.
static func overrun_share(loader, p: Dictionary) -> float:
	return LK.LINE_OVERRUN_SHARE if is_line(p) else float(loader.unit_types[String(p["type"])]["overrun_share"])


## The quote of a legal line (refusal() empty), the shape UnitPrice.quote returns plus
## `estimate_eur` (whole euros), `sections` (each with its items, `eur`, km and
## `build_months`), `where`, `cost_share` and `partner`. `competence` is the minister's of
## LK.BUDGET_LINE (UnitPrice reads it: this file does not reach the cabinet).
static func quote(ns, loader, row: Dictionary, competence: float) -> Dictionary:
	assert(loader.line_modes.has(String(row["type"])), "no mode '%s' in loader.line_modes: modes.json did not load" % row["type"])
	var mode: Dictionary = loader.line_modes[String(row["type"])]
	var price := float(mode["price_per_km"]) * 1e6
	var water := float(search_mode(loader, String(row["type"]))["water"])
	var total := 0
	var months := 0
	var travelled := 0.0
	var by_region := {}
	var by_nation := {}
	var sections: Array = []
	for s in row["sections"]:
		var km: Dictionary = s["km"]
		var open_km := 0.0
		var open_plain := 0.0
		for i in RK.CLASS_MULTS.size():
			var c: String = RK.CLASS_NAMES[i]
			open_km += float(km.get(c, 0.0))
			open_plain += float(km.get(c, 0.0)) * float(RK.CLASS_MULTS[i])
		var items: Array = []
		if open_km > 0.0:
			items.append({"kind": "open", "km": open_km, "eur": roundi(open_plain * price)})
		var longest := 0.0
		for item in s.get("items", []):
			var it: Dictionary = (item as Dictionary).duplicate()
			match String(it.get("kind", "")):
				"tunnel":
					longest = maxf(longest, float(it["km"]))
					it["eur"] = roundi(float(it["km"]) * float(mode["tunnel_per_km"]) * 1e6)
				"water":
					it["eur"] = roundi(float(it["km"]) * water * price)
				"bridge":
					it["eur"] = roundi(float(mode["bridge_" + String(it["class"])]) * price)
				_:
					continue
			items.append(it)
		var eur := 0
		for it in items:
			eur += int(it["eur"])
		for c in km:
			travelled += float(km[c])
		var built := maxi(LK.SECTION_FLOOR_MONTHS, maxi(_months(travelled, LK.OPEN_KM_A_YEAR), _months(longest, LK.TUNNEL_KM_A_YEAR)))
		months = maxi(months, built)
		total += eur
		_add(by_region, s.get("km_region", {}))
		_add(by_nation, s.get("km_nation", {}))
		sections.append({"from": String(s["from"]), "to": String(s["to"]), "km": km.duplicate(),
			"km_region": (s.get("km_region", {}) as Dictionary).duplicate(),
			"km_nation": (s.get("km_nation", {}) as Dictionary).duplicate(),
			"items": items, "eur": eur, "build_months": built, "state": LK.SECTION_PLANNED})
	var estimate := float(total) / 1e6
	var gdp_m := float(ns.gdp_eur_bn) * 1000.0
	var capital := 100.0 * estimate / months * 12.0 / gdp_m if gdp_m > 0.0 else 0.0
	var partner := ""
	var nation_km := 0.0
	for n in by_nation:
		nation_km += float(by_nation[n])
		if partner == "" and String(n) != String(ns.id):
			partner = String(n)
	var cost_share := {}
	for n in by_nation:
		cost_share[n] = float(by_nation[n]) / nation_km if nation_km > 0.0 else 0.0
	return {"ok": true, "estimate_eur": total, "estimate_eur_m": estimate, "lo_eur_m": estimate, "hi_eur_m": estimate,
		"width": 0.0, "odds": clampf(LK.LINE_OVERRUN_ODDS * (UK.UNIT_ODDS_BASE - competence), UK.UNIT_ODDS_MIN, UK.UNIT_ODDS_MAX),
		"surcharge": {}, "build_months": months, "running_eur_m_year": 0.0, "capital_pct_gdp_year": capital,
		"line_pct_gdp_year": capital, "sections": sections, "where": _where(loader, by_region, by_nation, travelled),
		"cost_share": cost_share, "partner": partner}


## At the vote (UnitBuild.open), the line's own fields on its new programme `p`.
static func attach(p: Dictionary, row: Dictionary, q: Dictionary) -> void:
	p["kind"] = LK.KIND_LINE
	p["rows"] = []
	p["estimate_eur"] = int(q["estimate_eur"])
	p["path"] = _ints(row.get("path", []))
	p["partner"] = String(q["partner"])
	p["where"] = (q["where"] as Array).duplicate(true)
	p["cost_share"] = (q["cost_share"] as Dictionary).duplicate()
	var sections: Array = (q["sections"] as Array).duplicate(true)
	for s in sections:
		s["state"] = LK.SECTION_BUILDING
		s["lead"] = int(q["build_months"]) - int(s["build_months"])
	p["sections"] = sections


## A month of a building line, after its months left counted down: each section whose
## lead the row has reached opens, with a note.
static func tick(p: Dictionary, month: int, notes: Array) -> void:
	var sections: Array = p.get("sections", [])
	for i in sections.size():
		var s: Dictionary = sections[i]
		if String(s["state"]) != LK.SECTION_DONE and int(p["months_left"]) <= int(s["lead"]):
			s["state"] = LK.SECTION_DONE
			s["opened"] = month
			notes.append({"kind": LK.NOTE_SECTION_OPENED, "id": String(p["id"]), "section": i,
				"from": String(s["from"]), "to": String(s["to"])})


## Whether a section runs: the ONE read every effect of a line goes through (S3's network,
## S5's jobs). True in V5.4d (spec section 7, Q15): a section runs the day its works end;
## V5.4f's operators change what this returns, never its callers.
static func served(_state, _p: Dictionary, _section: int) -> bool:
	return true


# --- internals ---------------------------------------------------------------

## Whole months for `km` at `per_year` km a year; a quotient a hair above a whole number
## in floats is whole.
static func _months(km: float, per_year: float) -> int:
	return int(ceilf(km / per_year * 12.0 - LK.WHOLE))


static func _priced(item) -> bool:
	if typeof(item) != TYPE_DICTIONARY:
		return false
	match String(item.get("kind", "")):
		"tunnel", "water":
			return _length(item.get("km"))
		"bridge":
			return LK.BRIDGE_CLASSES.has(String(item.get("class", "")))
	return false


## A km a line can be priced on: a finite number, never below nothing.
static func _length(km) -> bool:
	return (typeof(km) == TYPE_FLOAT or typeof(km) == TYPE_INT) and is_finite(float(km)) and float(km) >= 0.0


## A dictionary of such km (a section's by class, by region, by nation).
static func _lengths(km) -> bool:
	if typeof(km) != TYPE_DICTIONARY:
		return false
	for k in km:
		if not _length(km[k]):
			return false
	return true


static func _add(into: Dictionary, km: Dictionary) -> void:
	for k in km:
		into[k] = float(into.get(k, 0.0)) + float(km[k])


## {nation, region, share} by the line's length, a region of the line's nations only; km
## no region holds (sea) is in no row.
static func _where(loader, by_region: Dictionary, by_nation: Dictionary, length: float) -> Array:
	var nation_of := {}
	for n in by_nation:
		for r in loader.regions.get(n, []):
			nation_of[r.id] = String(n)
	var out: Array = []
	for region in by_region:
		out.append({"nation": String(nation_of.get(region, "")), "region": String(region),
			"share": float(by_region[region]) / length if length > 0.0 else 0.0})
	return out


static func _sum(km: Dictionary) -> float:
	var total := 0.0
	for k in km:
		total += float(km[k])
	return total


## [its sections' ends, its cells as [x, y]] in the order drawn, or `back` from the last
## city to the first. The path is flat (x, y, x, y), so it turns a cell at a time.
static func _track(row: Dictionary, back := false) -> Array:
	var ends: Array = []
	for s in row.get("sections", []):
		var pair := [String(s.get("from", "")), String(s.get("to", ""))]
		if back:
			pair.reverse()
		ends.append(pair)
	var path := _ints(row.get("path", []))
	var cells: Array = []
	for i in range(0, path.size(), 2):
		cells.append(path.slice(i, i + 2))
	if back:
		ends.reverse()
		cells.reverse()
	return [ends, cells]


static func _ints(values: Array) -> Array:
	var out: Array = []
	for v in values:
		out.append(int(v))
	return out
