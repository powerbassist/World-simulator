extends SceneTree

## V5.3 fix pass, pain 11 of the closing gate: Wage Insurance Scheme passed in February,
## and the Parliament screen offered "Propose for May" for it again. Until then a law with
## `once: false` wrote no wait when it PASSED, so LawGate.shut() opened it the month after
## and a second passage laid its effects on again, every month if the player liked. The
## author's call (2026-12-04, "Delai apres adoption"): a passage writes the law's own
## cooldown_months, the wait a defeat writes. This test runs it through the real month
## (WorldMonth.tick_month): shut for exactly that wait, offered again after it, and the
## second passage then adds on top of the first in ONE ledger entry, as it always did
## (docs/legislature-model.md, "One act, one entry"). The row's words ("in force since
## February") read ns.law_ledger[id].months, which this test also pins.

const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const Legislature = preload("res://src/sim/legislature.gd")
const LawGate = preload("res://src/sim/law_gate.gd")
const Law = preload("res://src/core/law.gd")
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
		_check_a_once_law_keeps_its_flag_and_writes_no_wait()
		_check_a_held_bill_released_starts_the_wait()
		_check_a_referendum_carried_starts_the_wait()
		_check_a_passage_that_shuts_its_law_names_that_rule()
	if _failures.is_empty():
		print("PASS tests/test_law_reoffer.gd")
		quit(0)
		return
	for f in _failures:
		printerr("FAIL " + f)
	quit(1)


func _fail(msg: String) -> void:
	_failures.append(msg)


## A `once` law is shut for good by its flag; the passage's wait is a repeatable law's
## only (the author's call kept once laws as they were). single_term_reform is the one
## authored once law with a cooldown, so it is the one a misplaced write would show on.
func _check_a_once_law_keeps_its_flag_and_writes_no_wait() -> void:
	var state = GameState.new_game(_loader, "FRA")
	var ns = state.player()
	var law = Bills.by_id(_loader, "single_term_reform")
	if law == null or not law.once or law.cooldown_months <= 0:
		_fail("stage: single_term_reform is no longer a once law with a cooldown")
		return
	Legislature.apply(state, ns, law, _loader)
	if not ns.passed_law_ids.has(law.id) or ns.law_cooldown_months.has(law.id):
		_fail("once law: flag %s, wait %s" % [ns.passed_law_ids.has(law.id), ns.law_cooldown_months.get(law.id)])
	if LawGate.shut(ns, law) != LawGate.PASSED:
		_fail("once law: the gate reads '%s', not passed" % LawGate.shut(ns, law))


## Pass 2's TAKE 4: the wait is written by apply(), so a bill that takes effect by another
## path starts it too. The second chamber's release runs in Legislature.tick_month() AFTER
## the countdown, so it starts the wait at its full length (the division's runs before it).
func _check_a_held_bill_released_starts_the_wait() -> void:
	var state = GameState.new_game(_loader, "FRA")
	var ns = state.player()
	var law = Bills.by_id(_loader, LAW_ID)
	ns.held_bills[LAW_ID] = {"months": 1, "origin": "player"}
	Legislature.tick_month(state, _loader)
	if ns.held_bills.has(LAW_ID) or not ns.law_ledger.has(LAW_ID):
		_fail("held release: the bill was not released into force: held %s, ledger %s" % [ns.held_bills.keys(), ns.law_ledger.keys()])
		return
	if int(ns.law_cooldown_months.get(LAW_ID, 0)) != law.cooldown_months or LawGate.shut(ns, law) != LawGate.COOLDOWN:
		_fail("held release: the wait is %s, the law's is %d" % [ns.law_cooldown_months.get(LAW_ID), law.cooldown_months])


## The parent's add to QA's round on #498: the country's yes is the third road into apply(),
## and a mutant that skipped the wait there survived. The settle runs in
## Legislature.tick_month() after the countdown, so the wait starts at its full length.
func _check_a_referendum_carried_starts_the_wait() -> void:
	var state = GameState.new_game(_loader, "FRA")
	var ns = state.player()
	var law = Bills.by_id(_loader, LAW_ID)
	Legislature._settle_referendum(state, ns, _loader, {"law_id": LAW_ID, "passed": true})
	if not ns.law_ledger.has(LAW_ID):
		_fail("referendum: the carried law did not come into force")
		return
	if int(ns.law_cooldown_months.get(LAW_ID, 0)) != law.cooldown_months or LawGate.shut(ns, law) != LawGate.COOLDOWN:
		_fail("referendum: the wait is %s, the law's is %d" % [ns.law_cooldown_months.get(LAW_ID), law.cooldown_months])


## QA's two TAKEs on #498. A passage that shuts its law by another rule still writes the
## wait: without it two electoral Acts alternated every month, each passage adding its
## bloc price again (QA's probe, 6 + 6 carried in 12 months). The row names the rule that
## outlasts the wait (law_gate.gd checks it first): an electoral Act reads IN_FORCE, a spent
## repeal NOTHING_TO_REPEAL, as on main, and Act A is still shut by its wait once Act B has
## taken it out of force. No repeal is authored, so the repeal is a stand-in.
func _check_a_passage_that_shuts_its_law_names_that_rule() -> void:
	var state = GameState.new_game(_loader, "FRA")
	var ns = state.player()
	var acts := []
	var methods := [ns.election_system]
	for candidate in _loader.laws:
		var inst: Dictionary = candidate.effects.get("institutional", {})
		if not candidate.once and candidate.cooldown_months > 0 and inst.has("election_system") 				and not methods.has(String(inst["election_system"])):
			acts.append(candidate)
			methods.append(String(inst["election_system"]))
		if acts.size() == 2:
			break
	if acts.size() < 2:
		_fail("stage: fewer than two repeatable electoral Acts setting other methods")
		return
	var a = acts[0]
	var b = acts[1]
	Legislature.apply(state, ns, a, _loader)
	if int(ns.law_cooldown_months.get(a.id, 0)) != a.cooldown_months or LawGate.shut(ns, a) != LawGate.IN_FORCE:
		_fail("electoral Act %s: wait %s, gate '%s' (want its wait, in_force)" % [a.id, ns.law_cooldown_months.get(a.id), LawGate.shut(ns, a)])
	Legislature.apply(state, ns, b, _loader)
	if LawGate.shut(ns, a) != LawGate.COOLDOWN:
		_fail("electoral Act %s: after %s passed it reads '%s', not shut by its wait" % [a.id, b.id, LawGate.shut(ns, a)])
	var law = Bills.by_id(_loader, LAW_ID)
	Legislature.apply(state, ns, law, _loader)
	var repeal := Law.new()
	repeal.id = "test_repeal_of_wage_insurance"
	repeal.law_name = "Repeal of the Wage Insurance Scheme"
	repeal.majority = "simple"
	repeal.once = false
	repeal.cooldown_months = 24
	repeal.repeals = LAW_ID
	Legislature.apply(state, ns, repeal, _loader)
	if ns.law_ledger.has(LAW_ID) or int(ns.law_cooldown_months.get(repeal.id, 0)) != 24 or LawGate.shut(ns, repeal) != LawGate.NOTHING_TO_REPEAL:
		_fail("repeal: target kept %s, wait %s, gate '%s' (want gone, its wait, nothing_to_repeal)" % [
			ns.law_ledger.has(LAW_ID), ns.law_cooldown_months.get(repeal.id), LawGate.shut(ns, repeal)])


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
	return _next_month(state).get("division", {})


## The harness's month step: the clock moves the month (and the year), then the close runs.
func _next_month(state) -> Dictionary:
	state.month += 1
	if int(state.month) > 12:
		state.month = 1
		state.year += 1
	return WorldMonth.tick_month(state, _loader)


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
	# A passage writes the law's own wait, a defeat's, and no once flag. The Division step
	# runs ahead of Legislature's countdown in the same close (world_month.gd STEPS), so the
	# month of the division has already counted one off: a defeat's wait reads the same.
	if int(ns.law_cooldown_months.get(LAW_ID, 0)) != law.cooldown_months - 1 or ns.passed_law_ids.has(LAW_ID):
		_fail("first passage: the wait is %s (the law's is %d), once flag %s" % [
			ns.law_cooldown_months.get(LAW_ID), law.cooldown_months, ns.passed_law_ids.has(LAW_ID)])
	# Shut for the whole wait, month by month, then offered again the month it runs out.
	var passed_at := int(state.year) * 12 + int(state.month)
	var back_at: int = passed_at + int(law.cooldown_months) - 1
	while int(state.year) * 12 + int(state.month) < back_at:
		var shut: String = LawGate.shut(ns, law)
		if shut != LawGate.COOLDOWN:
			_fail("%d/%d: inside the wait the gate reads '%s', not cooldown" % [state.year, state.month, shut])
			return
		_next_month(state)
	# _pass_once() fails unless the gate is open now, the month the wait has run out.
	# The second passage lays the effects on again, on top, into the same ledger entry.
	var struct_mid: float = ns.law_structural_offset_pct
	var second := _pass_once(state)
	if not bool(second.get("passed", false)):
		_fail("stage: the division after the wait did not pass %s again: %s" % [LAW_ID, second])
		return
	entry = ns.law_ledger.get(LAW_ID, {})
	months = entry.get("months", [])
	if months.size() != 2 or int(months[0]) != passed_at or int(months[1]) != back_at + 1:
		_fail("second passage: the ledger does not hold %d and %d: %s" % [passed_at, back_at + 1, months])
	var second_struct: float = ns.law_structural_offset_pct - struct_mid
	if not is_equal_approx(second_struct, first_struct):
		_fail("second passage: structural offset moved %f, the first moved %f" % [second_struct, first_struct])
	var booked: float = float((entry["channels"]["structural_unemployment_pct"] as Dictionary)[""])
	if not is_equal_approx(booked, first_struct + second_struct):
		_fail("second passage: the ledger books %f, the two passages moved %f" % [booked, first_struct + second_struct])
	print("law_reoffer: %s passed %s, shut %d months, second passage moved structural %f + %f, ledger %f, education spending booked %s" % [
		LAW_ID, months, law.cooldown_months, first_struct, second_struct, booked, entry["channels"].get("spending_pct_gdp")])
