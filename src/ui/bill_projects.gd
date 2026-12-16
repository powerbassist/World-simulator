extends RefCounted

## The projects a finance text carries beside its rates -- drawn lines, unit orders, sector programmes, regional funds
## (finance_rows.gd section 12) -- each with the name the player knows it by: one list for the card that says what went
## with a lost bill (proposal_note.gd) and for the document of the bill at vote (finance_at_vote.gd).

const FinanceRows = preload("res://src/sim/finance_rows.gd")
const Lines = preload("res://src/sim/lines.gd")
const RegionFunds = preload("res://src/sim/region_funds.gd")
const RegisterLines = preload("res://src/ui/register_lines.gd")
const Strings = preload("res://src/ui/strings.gd")
const Units = preload("res://src/sim/units.gd")
const UnitsK = preload("res://src/sim/units_constants.gd")

## A unit order names its regions up to this many, then says how many ("By population" can reach them all).
const REGIONS_NAMED := 2


## [{name, part}]: `part` is the finance text that holds this project alone.
static func rows(state, loader, bill: Dictionary) -> Array:
	var ns = state.player()
	var regions := {}
	for region in loader.regions.get(ns.id, []):
		regions[String(region.id)] = String(region.region_name)
	var out: Array = []
	for programme in bill.get(FinanceRows.UNITS, []):
		out.append({"name": _unit_order(loader, programme, regions), "part": {FinanceRows.UNITS: [programme]}})
	var programmes: Dictionary = bill.get(FinanceRows.PROGRAMMES, {})
	for action in loader.investment_actions:
		var sector = programmes.find_key(String(action.id))
		if sector != null:
			out.append({"name": Strings.row_name("investment-actions", action), "part": {FinanceRows.PROGRAMMES: {sector: String(action.id)}}})
	var funds: Dictionary = bill.get(FinanceRows.FUNDS, {})
	for row in funds.get("start", []):
		var id := String(row["region_id"])
		out.append({"name": Strings.t("Regional fund, %s") % regions.get(id, id), "part": {FinanceRows.FUNDS: {"start": [row]}}})
	for row in RegionFunds.open_funds(ns):
		if (funds.get("stop", []) as Array).has(String(row["id"])):
			var id := String(row["region_id"])
			out.append({"name": Strings.t("End of the regional fund, %s") % regions.get(id, id),
				"part": {FinanceRows.FUNDS: {"stop": [String(row["id"])]}}})
	return out


static func _unit_order(loader, programme: Dictionary, regions: Dictionary) -> String:
	if Lines.is_line(programme):
		return RegisterLines.drawn_name(loader, programme)
	var where := PackedStringArray()
	for row in programme.get("rows", []):
		where.append(String(regions.get(String(row["region"]), row["region"])))
	var unit := Strings.row_name("units", Units.row(loader, String(programme["type"])))
	var named := "%s, %s" % [unit, ", ".join(where)]
	if where.size() > REGIONS_NAMED:
		named = Strings.tn("%s, %d region", "%s, %d regions", where.size()) % [unit, where.size()]
	return Strings.t("Closure: %s") % named if String(programme.get("op", "")) == UnitsK.OP_DEMOLISH else named
