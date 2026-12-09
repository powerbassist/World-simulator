extends SceneTree

## Headless test: godot --headless --script res://tests/test_line_register_ui.gd
## Non-zero exit on any failure.
##
## V5.4d S2 put a drawn line in the register as one row whose `type` is a mode id and whose
## `rows` are empty (src/sim/lines.gd). Every UI reader of the register must read it as a
## line: its name (its two end cities and its mode) and plain words, never a unit's field.
## Tabled, voted, its overrun ask landed and answered, through the real panels.

const FinanceBill = preload("res://src/sim/finance_bill.gd")
const FinanceRows = preload("res://src/sim/finance_rows.gd")
const UnitBuild = preload("res://src/sim/unit_build.gd")
const UK = preload("res://src/sim/units_constants.gd")
const LK = preload("res://src/sim/lines_constants.gd")
const ProposalNote = preload("res://src/ui/proposal_note.gd")
const RegisterLines = preload("res://src/ui/register_lines.gd")
const RegisterMoney = preload("res://src/ui/register_money.gd")
const RegisterWarning = preload("res://src/ui/register_warning.gd")
const Region = preload("res://src/core/region.gd")
const ActsOn = preload("res://src/ui/acts_on.gd")

## The line ends in the partner nation: its city is not among the player's regions.
const FROM := "FRK_lyon"
const MID := "FRK_chambery"
const TO := "ITC1_turin"

var _failures: Array[String] = []
var _main
var _frame := 0
var _name := ""
var _register
var _follow
var _programme := {}


func _init() -> void:
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	match _frame:
		2:
			_register = _main._windows.content("register")
			_follow = _main._windows.content("programmes")
			var from = Region.find_city(_main._loader.regions.get("FRA", []), FROM)
			var to = Region.find_city(_main._loader.regions.get("ITA", []), TO)
			if _register == null or _follow == null or from == null or to == null:
				_fail("premise: the two tabs and the two cities (%s, %s)" % [from, to])
				_finish()
				return false
			_name = "%s – %s, High-speed" % [from.city_name, to.city_name]
			for mode in LK.MODES:
				if not RegisterLines.MODE_WORDS.has(mode):
					_fail("the mode '%s' has no word" % mode)
			_check_readable_names()
			_check_cash_tail()
			var tabled := FinanceBill.table(_main._state, _main._loader, {FinanceRows.UNITS: [_row()]})
			if not bool(tabled.get("tabled", false)):
				_fail("premise: the line did not table: %s" % tabled)
				_finish()
				return false
			_main._windows.open("register")
			_register.mark_dirty()
		4:
			_check_tabled()
		5:
			_vote_and_overrun()
			_main._windows.open("programmes")
			_follow.mark_dirty()
		7:
			_check_building()
			_press(_with_meta("overrun_" + UK.OVERRUN_DELAY, _follow))
		9:
			if String(_programme.get("answer", "")) != UK.OVERRUN_DELAY:
				_fail("Delay did not answer the line's ask: %s" % _programme.get("answer"))
			if _with_meta("overrun_card", _follow) != null:
				_fail("an answered ask keeps its card")
			RegisterWarning.arrive(_main, {"units": [{"kind": "overrun_defaulted", "id": String(_programme["id"]), "eur_m": 80.0}]})
			if not _text_under(_main._hud.inbox).contains(_name + ": no answer"):
				_fail("the paid-by-default note does not name the line: '%s'" % _text_under(_main._hud.inbox).left(300))
			_finish()
	return false


## A mode with no word, a row with no sections, and a city no region holds: the name still reads, no crash,
## and never an internal id (pass 2 of #553).
func _check_readable_names() -> void:
	var loader = _main._loader
	var unknown := RegisterLines.drawn_name(loader, {"type": "maglev", "sections": [_section(FROM, TO, {"plain": 1.0}, {}, {})]})
	if unknown != "%s – %s, Line" % [Region.find_city(loader.regions.get("FRA", []), FROM).city_name, Region.find_city(loader.regions.get("ITA", []), TO).city_name]:
		_fail("a mode with no word does not read as a line: '%s'" % unknown)
	var bare := RegisterLines.drawn_name(loader, {"type": "rail", "sections": []})
	if bare != "Railway":
		_fail("a line with no sections is not named by its mode: '%s'" % bare)
	var lost := RegisterLines.drawn_name(loader, {"type": "rail", "sections": [_section("NOWHERE_x", "NOWHERE_y", {"plain": 1.0}, {}, {})]})
	if lost.contains("NOWHERE") or lost != "Unknown – Unknown, Railway":
		_fail("a city in no loaded region shows an internal id: '%s'" % lost)


## The chart's years after the opening are dropped for a line (an empty running legend entry) and only for it:
## a unit programme whose running cost is 0 keeps them.
func _check_cash_tail() -> void:
	var unit = RegisterMoney.new()
	unit.cash_of(25000, 24, 1.0, 0.0, ["Building", "Running cost", "The overrun, paid"])
	var line = RegisterMoney.new()
	line.cash_of(25000, 24, 1.0, 0.0, ["Building", "", "The overrun, paid"])
	if unit.years().size() != line.years().size() + RegisterMoney.YEARS_AFTER:
		_fail("a unit programme at running 0 lost its years after the opening: %d years against the line's %d" % [unit.years().size(), line.years().size()])
	unit.free()
	line.free()


func _section(from: String, to: String, km: Dictionary, km_region: Dictionary, km_nation: Dictionary) -> Dictionary:
	var all := {"plain": 0.0, "rolling": 0.0, "hills": 0.0, "tunnel": 0.0, "water": 0.0}
	all.merge(km, true)
	return {"from": from, "to": to, "km": all, "items": [{"kind": "tunnel", "km": float(all["tunnel"])}],
		"km_region": km_region, "km_nation": km_nation}


func _row() -> Dictionary:
	return {"kind": LK.KIND_LINE, "type": "high_speed", "op": UK.OP_BUILD, "path": [10, 11, 12],
		"sections": [
			_section(FROM, MID, {"plain": 88.0, "tunnel": 14.0}, {"FRK": 102.0}, {"FRA": 102.0}),
			_section(MID, TO, {"hills": 103.0, "tunnel": 57.0}, {"FRK": 80.0, "ITC1": 80.0}, {"FRA": 80.0, "ITA": 80.0}),
		]}


## Before the vote: the Register tab's "In the finance bill", the card of a bill that falls,
## and the Union line.
func _check_tabled() -> void:
	var ns = _main._state.player()
	var in_bill = _with_meta("in_bill", _register)
	var said := "" if in_bill == null else _text_under(in_bill)
	if not said.begins_with(_name + ": "):
		_fail("the bill's list does not name the line: '%s'" % said)
	var fell: String = ProposalNote.fell(_main._state, _main._loader, ns.tabled_bill["finance"])
	if fell != "Fell with the bill: %s." % _name:
		_fail("a fallen bill's card does not name the line: '%s'" % fell)
	var box := VBoxContainer.new()
	root.add_child(box)
	var row: Dictionary = ns.tabled_bill["finance"][FinanceRows.UNITS][0]
	RegisterLines.union(box, _main._state, ns, _main._loader, row, row["quote"])
	# Its Union share is card S6's: no line of Union money, not even "none".
	if box.get_child_count() != 0:
		_fail("a line shows a Union line")
	box.queue_free()


func _vote_and_overrun() -> void:
	var ns = _main._state.player()
	FinanceRows.apply(_main._state, _main._loader, ns, ns.tabled_bill["finance"])
	ns.tabled_bill = {}
	_programme = ns.unit_programmes[-1]
	_programme["overrun"] = {"month": int(_programme["voted"])}
	RegisterWarning.arrive(_main, {"units": UnitBuild.tick_month(_main._state, _main._loader)})
	if not _programme.has("ask"):
		_fail("premise: no overrun ask landed")
		return
	var card := false
	for b in _main._hud.inbox.find_children("*", "Button", true, false):
		card = card or ActsOn.acts_on(b, RegisterWarning.OVERRUN + String(_programme["id"]))
	if not card or not _text_under(_main._hud.inbox).contains(_name + ": the builders need"):
		_fail("the overrun's inbox card does not name the line: '%s'" % _text_under(_main._hud.inbox).left(300))


func _check_building() -> void:
	var page := _text_under(_follow)
	var line = _with_meta("programme", _follow)
	if line == null or not _text_under(line).begins_with(_name + ": 1 of "):
		_fail("the Building tab's line does not name it: '%s'" % ("" if line == null else _text_under(line)))
	var lanes = _with_meta("lanes", _follow)
	if lanes == null or lanes.data()[0].get("after") != "open" or lanes.data()[0]["label"] != _name:
		_fail("the line's lane: %s" % ["none" if lanes == null else str(lanes.data()[0])])
	var card = _with_meta("overrun_card", _follow)
	if card == null:
		_fail("no overrun card for the line")
		return
	var asked := _text_under(card.get_parent())
	if not asked.contains(_name.to_upper()) or not asked.contains("Opens "):  # a sheet's title is in capitals
		_fail("the overrun card does not name the line and its openings: '%s'" % asked)
	if _with_meta("overrun_" + UK.OVERRUN_PAY, _follow) == null or _with_meta("overrun_" + UK.OVERRUN_SHRINK, _follow) != null:
		_fail("a line's answers are Pay and Delay, never Shrink")
	for id in [UK.OVERRUN_PAY, UK.OVERRUN_DELAY]:
		if _with_meta("units_" + id, _follow) != null:
			_fail("a line's answer draws unit squares (%s)" % id)
	var bill = _with_meta("bill_if_paid", _follow)
	if bill == null:
		_fail("no bill-if-paid for the line")
		return
	# A line has no running cost: no legend entry for it, and no years of nothing after it opens.
	if bill._legend[1] != "":
		_fail("the line's bill still has a running-cost legend: %s" % [bill._legend])
	if float(bill.years()[-1][1]) <= 0.0:
		_fail("the line's bill ends on an empty year: %s" % [bill.years()])
	var hover: String = bill._get_tooltip(Vector2.ZERO)
	if hover.contains("+"):
		_fail("the line's bill hover adds a running cost: '%s'" % hover)
	# Nothing of a unit anywhere on the page, and no raw id.
	for word in [" unit", "Unit", "high_speed", "ITC1_", "FRK_"]:
		if page.contains(word):
			_fail("the Building page of a line says '%s': '%s'" % [word, page])


func _press(button) -> void:
	if button == null or button.disabled:
		_fail("button to press not found or disabled")
		return
	button.pressed.emit()


func _with_meta(key: String, from: Node):
	if from.has_meta(key) and from.is_visible_in_tree() and not from.is_queued_for_deletion():
		return from
	for child in from.get_children():
		if child.is_queued_for_deletion():
			continue
		var found = _with_meta(key, child)
		if found != null:
			return found
	return null


func _text_under(node: Node) -> String:
	if node.is_queued_for_deletion():
		return ""
	var out := ""
	if node is Label:
		out += (node as Label).text + " "
	elif node is Button:
		out += (node as Button).text + " "
	elif node is RichTextLabel:
		out += (node as RichTextLabel).get_parsed_text() + " "
	for child in node.get_children():
		out += _text_under(child)
	return out


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_line_register_ui: OK")
		quit(0)
	else:
		for f in _failures:
			push_error("FAIL " + f)
		quit(1)
