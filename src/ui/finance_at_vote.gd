extends RefCounted

## The finance bill already before the Assembly, read as the draft its document draws (finance_sheet.gd): the rows at
## vote from today's books to what the bill makes them, then the projects it carries, each a spending row with its own
## name and money. Nothing here can be moved or taken out; the only verb left on such a bill is to withdraw it.

const FinanceBill = preload("res://src/sim/finance_bill.gd")
const FinanceBillLaw = preload("res://src/sim/finance_bill_law.gd")
const FinanceDraft = preload("res://src/ui/finance_draft.gd")
const SimRows = preload("res://src/sim/finance_rows.gd")
const BillProjects = preload("res://src/ui/bill_projects.gd")

var _state
var _loader


func setup(state, loader) -> void:
	_state = state
	_loader = loader


func _text() -> Dictionary:
	return _state.player().tabled_bill.get("finance", {})


## FinanceDraft.rows()'s shape. A project's row has a `name` and its money a year (`bn`, a gain positive) instead of a
## rate.
func rows() -> Array:
	var ns = _state.player()
	var text := _text()
	var to := FinanceBill.absolute(ns, text)
	var out: Array = []
	for pair in [[FinanceDraft.SPENDING, ns.spending_pct_gdp], [FinanceDraft.TAX, ns.tax_rates_pct]]:
		for key in text.get(pair[0], {}):
			out.append({"channel": pair[0], "key": String(key), "live": float(pair[1].get(key, 0.0)), "draft": float(to[pair[0]][key])})
	for kind in text.get(FinanceBill.CREATE, {}):
		out.append({"channel": FinanceDraft.TAX, "key": String(kind), "live": 0.0, "draft": float(text[FinanceBill.CREATE][kind]), "birth": true})
	if text.has(FinanceBill.PROGRESSIVITY):
		out.append({"channel": FinanceDraft.BRACKETS, "key": "", "live": float(ns.tax_progressivity), "draft": float(to[FinanceBill.PROGRESSIVITY])})
	for kind in text.get(FinanceBill.ABOLISH, []):
		out.append({"channel": FinanceDraft.ABOLISH, "key": String(kind), "live": float(ns.tax_rates_pct.get(kind, 0.0)), "draft": 0.0})
	var projects := BillProjects.rows(_state, _loader, text)
	for i in projects.size():
		out.append({"channel": FinanceDraft.SPENDING, "key": "project_%d" % i, "name": String(projects[i]["name"]),  # i18n: row-ok built through Strings in bill_projects.gd
			"bn": -_cost_pct(ns, projects[i]["part"]) * float(ns.gdp_eur_bn) / 100.0})
	return out


## One project's cost a year, % of GDP: an order's by the price it was tabled at, a programme's or a fund's by the
## rule the vote counts it with.
func _cost_pct(ns, part: Dictionary) -> float:
	if part.has(SimRows.UNITS):
		return float((part[SimRows.UNITS][0].get("quote", {}) as Dictionary).get("line_pct_gdp_year", 0.0))
	return SimRows.cost_pct_gdp(_state, _loader, ns, part)


## Nothing is added to the bill at vote: whoever merges this with it (FinanceBill.drafted) reads that bill alone.
func bill() -> Dictionary:
	return {}


func moves() -> Array:
	return []


func forced() -> bool:
	return bool(_state.player().tabled_bill.get("forced", false))


## FinanceRead.draft's shape: the division the bill would meet now, none when it passes by force.
func read() -> Dictionary:
	var ns = _state.player()
	return {"refusal": "", "vote": {} if forced() else FinanceBill.resolve(ns, _loader.parties.get(ns.id, []), FinanceBillLaw.tabled(ns))}
