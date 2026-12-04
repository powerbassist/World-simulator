extends SceneTree

## V5.3 fix pass, pain 11 of the closing gate: Wage Insurance Scheme passed in February,
## and the Parliament screen offered "Propose for May" for it again. That is the rule, not
## a stale list: a law with `once: false` writes no wait when it PASSES (law.gd's
## cooldown_months is the wait after a defeat or a repeal), so LawGate.shut() opens it the
## month after, and a second passage is a second act of the same statute: it lays the
## law's effects on again, on top of the first, and both passages sit in ONE ledger entry
## (docs/legislature-model.md, "One act, one entry"). This test runs that through the real
## month (WorldMonth.tick_month), so the screen's offer and what pressing it does are pinned
## together; the words the row needs ("in force since February; passing it again adds its
## effects again") read ns.law_ledger[id], which this test also pins.

const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const Legislature = preload("res://src/sim/legislature.gd")
const LawGate = preload("res://src/sim/law_gate.gd")
const Bills = preload("res://src/sim/bills.gd")
const WorldMonth = preload("res://src/sim/world_month.gd")

const LAW_ID := "wage_insurance_scheme"
const START_YEAR := 2026

var _loader
var _failures: Array[String] = []


func _init() -> void:
	_loader = DataLoader.new()
	_loader.load_all()
	if not _loader.errors.is_empty():
		_fail("data did not load cleanly: %s" % [_loader.errors])
	else:
		_check_a_passed_repeatable_law_is_offered_again_and_stacks()
	if _failures.is_empty():
		print("PASS tests/test_law_reoffer.gd")
		quit(0)
		return
	for f in _failures:
		printerr("FAIL " + f)
	quit(1)


func _fail(msg: String) -> void:
	_failures.append(msg)


## Proposes the law in the player's current month and runs that month's close (the
## harness's month step, test_legislature.gd's: the clock moves the month, then the tick
## divides the bill tabled the month before); returns the division the close reports.
func _pass_once(state) -> Dictionary:
	var ns = state.player()
	var law = Legislature.open_law(state, ns, _loader, LAW_ID)
	if law == null:
		_fail("%d/%d: %s is not open to propose (gate: %s)" % [state.year, state.month, LAW_ID,
			LawGate.shut(ns, Bills.by_id(_loader, LAW_ID))])
		return {}
	Legislature.propose(state, _loader, law)
	state.month += 1
	var report: Dictionary = WorldMonth.tick_month(state, _loader)
	return report.get("division", {})


func _check_a_passed_repeatable_law_is_offered_again_and_stacks() -> void:
	var state = GameState.new_game(_loader, "FRA")
	state.year = START_YEAR
	state.month = 1
	var ns = state.player()
	var law = Bills.by_id(_loader, LAW_ID)
	if law == null or law.once or law.cooldown_months <= 0:
		_fail("stage: %s is no longer a repeatable law with a cooldown" % LAW_ID)
		return
	var struct_before: float = ns.law_structural_offset_pct
	var first := _pass_once(state)
	if not bool(first.get("passed", false)):
		_fail("stage: the February division did not pass %s: %s" % [LAW_ID, first])
		return
	var entry: Dictionary = ns.law_ledger.get(LAW_ID, {})
	var months: Array = entry.get("months", [])
	if months.size() != 1:
		_fail("first passage: the ledger does not hold one passage: %s" % [entry])
		return
	var first_struct: float = ns.law_structural_offset_pct - struct_before
	if not is_equal_approx(first_struct, float(law.effects["structural_unemployment_pct"])):
		_fail("first passage: structural offset moved %f, the law says %f" % [first_struct, law.effects["structural_unemployment_pct"]])
	# A passage writes no wait: open every month up to May, which is what the screen offered.
	if ns.law_cooldown_months.has(LAW_ID) or ns.passed_law_ids.has(LAW_ID):
		_fail("first passage: a repeatable law wrote a wait or a once flag: cooldown %s, passed %s" % [
			ns.law_cooldown_months.get(LAW_ID), ns.passed_law_ids.has(LAW_ID)])
	while int(state.month) < 4:
		var shut: String = LawGate.shut(ns, law)
		if shut != "":
			_fail("%d/%d: the passed law is shut (%s); the screen offered it" % [state.year, state.month, shut])
			return
		state.month += 1
		WorldMonth.tick_month(state, _loader)
	# The second passage lays the effects on again, on top, into the same ledger entry.
	var struct_mid: float = ns.law_structural_offset_pct
	var second := _pass_once(state)
	if not bool(second.get("passed", false)):
		_fail("stage: the May division did not pass %s again: %s" % [LAW_ID, second])
		return
	entry = ns.law_ledger.get(LAW_ID, {})
	months = entry.get("months", [])
	if months.size() != 2 or int(months[0]) != START_YEAR * 12 + 2 or int(months[1]) != START_YEAR * 12 + 5:
		_fail("second passage: the ledger does not hold February and May: %s" % [months])
	var second_struct: float = ns.law_structural_offset_pct - struct_mid
	if not is_equal_approx(second_struct, first_struct):
		_fail("second passage: structural offset moved %f, the first moved %f" % [second_struct, first_struct])
	var booked: float = float((entry["channels"]["structural_unemployment_pct"] as Dictionary)[""])
	if not is_equal_approx(booked, first_struct + second_struct):
		_fail("second passage: the ledger books %f, the two passages moved %f" % [booked, first_struct + second_struct])
	print("law_reoffer: %s passed %s, offered again each month to May, second passage moved structural %f + %f, ledger %f, education spending booked %s" % [
		LAW_ID, months, first_struct, second_struct, booked, entry["channels"].get("spending_pct_gdp")])
