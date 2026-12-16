extends SceneTree

## Headless test: godot --headless --script res://tests/test_finance_of_which.gd
## Non-zero exit on any failure.
##
## V5.3 Finances slice 5: the Budget tab's "of which" lines live on the Books under "Other revenue" and "Other spending"
## (finance_of_which.gd): money the player did not set with a slider, never listed at zero, shut to one line naming the
## parts and opened to each with its figure, signed. Pinned: the read drops a zero and a part under the threshold and keeps
## the sign; a game that uses none of the verbs shows no such line; a part the Budget books shows up shut and then open.

const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const Budget = preload("res://src/sim/budget.gd")
const FinancesPanel = preload("res://src/ui/finances_panel.gd")
const FinanceList = preload("res://src/ui/finance_list.gd")
const FinanceOfWhich = preload("res://src/ui/finance_of_which.gd")
const Strings = preload("res://src/ui/strings.gd")

var _failures: Array[String] = []
var _loader
var _state
var _panel
var _frame := 0


func _init() -> void:
	_loader = DataLoader.new()
	_loader.load_all()
	if not _loader.errors.is_empty():
		_fail("data did not load cleanly: %s" % [_loader.errors])
		_finish()
		return
	Strings.set_language("en")
	_check_the_read()
	_panel = FinancesPanel.new()
	root.add_child(_panel)


func _process(_delta: float) -> bool:
	_frame += 1
	match _frame:
		1:
			_panel.show()
			_panel.size = Vector2(1240, 820)
			_state = GameState.new_game(_loader, "FRA")
			_panel.setup(_state, _loader)
		3:
			_check_the_parts_open_with_their_row()
			_finish()
	return false


## Zero and a rounding crumb are no part, a net receiver's figure keeps its sign, and each side reads its own keys.
func _check_the_read() -> void:
	var snap := {"gdp_eur_bn": 1000.0, "bloc_transfer_pct_gdp": -0.2, "subsidy_bill_pct_gdp": 0.000001, "energy_bill_pct_gdp": 0.0,
		"tariff_revenue_pct_gdp": 0.3, "rescue_bill_pct_gdp": 0.5}
	var read := FinanceOfWhich.read(snap)
	var names: Array = (read["spending"] as Array).map(func(p) -> String: return String(p["part"]))
	if names != ["the Union", "plant rescues"]:
		_fail("spending parts %s, expected the Union and plant rescues only" % [names])
	if absf(float(read["spending"][0]["bn"]) + 2.0) > 0.0001:
		_fail("the Union's receipt is not signed: %s" % [read["spending"][0]])
	var revenue: Array = (read["revenue"] as Array).map(func(p) -> String: return String(p["part"]))
	if revenue != ["tariffs"]:
		_fail("revenue parts %s, expected tariffs only" % [revenue])


## What picking a part no rate sets says, as the page shows it: the labels of its tile.
func _said(id: String) -> String:
	_panel._open_id = id
	_panel._dirty = true
	_panel._process(0.0)
	var box: Control = _panel._table.find_child("Unset", true, false)
	if box == null:
		_fail("%s picked opens nothing" % id)
		return ""
	return "\n".join(box.find_children("*", "Label", true, false).map(func(l) -> String: return l.text))


## A part is listed under its side when its row is picked, and a part at zero never is.
func _check_the_parts_open_with_their_row() -> void:
	var read := FinanceOfWhich.read(Budget.preview(_state, {}))
	if not (read["spending"] as Array).any(func(p) -> bool: return String(p["part"]) == "the Union"):
		_fail("premise: France books no Union contribution at the start")
	for side in [[FinanceList.OTHER_SPENDING, "spending"], [FinanceList.OTHER_REVENUE, "revenue"]]:
		var said := _said(side[0])
		if said.count("of which") != (read[side[1]] as Array).size():
			_fail("%s lists %d parts of %d: '%s'" % [side[0], said.count("of which"), (read[side[1]] as Array).size(), said])
	if not _said(FinanceList.OTHER_SPENDING).contains("of which the Union:"):
		_fail("the Union's contribution is not under Other spending")
	if _said(FinanceList.DEBT_SERVICE).contains("of which"):
		_fail("the debt's interest lists parts")


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_finance_of_which: all checks passed")
		quit(0)
	else:
		for f in _failures:
			printerr(f)
		quit(1)
