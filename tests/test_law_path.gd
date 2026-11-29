extends SceneTree

## Headless test: godot --headless --script res://tests/test_law_path.gd
## Non-zero exit on any failure.
##
## The rules a law's path reads and the two margins beside it (QA's record on #449: moved with
## G3 S5, never pinned). Each check here goes red when its rule is broken:
##   - the verdict at its edges: passes, fails, too close to call;
##   - the yes seats a division needs by the law's majority, as the Assembly step reads it;
##   - the second chamber's step: too close at the band's edge, agreed, held, blocked;
##   - the court's step flips at its tolerance, with the meter's two figures;
##   - censure is enough AT the count it takes, not only above it;
##   - only a held slot carries a day on the order paper; the first free place is the one dashed.

const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const Law = preload("res://src/core/law.gd")
const LawPath = preload("res://src/ui/law_path.gd")
const MajorityMargins = preload("res://src/ui/majority_margins.gd")
const OrderPaper = preload("res://src/ui/order_paper.gd")
const OrderSlot = preload("res://src/ui/order_slot.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const DateText = preload("res://src/ui/date_text.gd")
const Legislature = preload("res://src/sim/legislature.gd")
const EK = preload("res://src/sim/election_constants.gd")
const ChambersK = preload("res://src/sim/chambers_constants.gd")
const Government = preload("res://src/sim/government.gd")
const Judiciary = preload("res://src/sim/judiciary.gd")
const JudiciaryK = preload("res://src/sim/judiciary_constants.gd")

## An odd chamber, so a margin of exactly the band (int(101 * 0.15) = 15) can be staged.
const UPPER_SEATS := 101

var _failures: Array[String] = []
var _loader: DataLoader
var _state
var _frame := 0


func _init() -> void:
	_loader = DataLoader.new()
	_loader.load_all()
	if not _loader.errors.is_empty():
		_fail("data did not load cleanly: %s" % [_loader.errors])
		_finish()
		return
	_state = GameState.new_game(_loader, "FRA")
	if not _state.errors.is_empty():
		_fail("new_game reported %s" % [_state.errors])
		_finish()


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 1:
		_check_the_verdict_edges()
		_check_the_majority_the_assembly_reads()
		_check_the_second_chamber()
		_check_the_court()
		_check_censure_is_enough_at_its_count()
		_check_only_a_held_slot_is_dated()
		_finish()
		return true
	return false


## test_law_filters.gd holds the middle cases; these are the four equalities.
func _check_the_verdict_edges() -> void:
	for case in [
		[{"yes": 385, "no": 100, "undecided": 92}, 385, false, "passes"],  # yes == needed: carried
		[{"yes": 100, "no": 60, "undecided": 40}, 101, true, "too close to call"],  # yes == no + open: not carried
		[{"yes": 40, "no": 100, "undecided": 60}, 101, true, "fails"],  # no == yes + open: lost
		[{"yes": 300, "no": 192, "undecided": 85}, 385, false, "too close to call"],  # yes + open == needed: can be saved
	]:
		var got: String = LawPath.verdict_of(case[0], int(case[1]), bool(case[2]))[0]
		if got != String(case[3]):
			_fail("the verdict of %s at %d reads '%s', not '%s'" % [case[0], case[1], got, case[3]])


func _check_the_majority_the_assembly_reads() -> void:
	var ns = _state.player()
	var rule: String = ns.amendment_rule
	var law := _bill()
	for case in [["simple", 0.5], ["absolute", 0.5], ["two_thirds", 2.0 / 3.0]]:
		law.majority = String(case[0])
		if absf(LawPath.majority_share(ns, law) - float(case[1])) > 1e-9:
			_fail("a %s law marks its line at %.3f, not %.3f" % [case[0], LawPath.majority_share(ns, law), case[1]])
	law.majority = "amendment"
	for case in [["three_fifths", 0.6], ["two_thirds", 2.0 / 3.0], ["three_quarters", 0.75], ["ordinary_law", 0.5]]:
		ns.amendment_rule = String(case[0])
		if absf(LawPath.majority_share(ns, law) - float(case[1])) > 1e-9:
			_fail("an amendment under %s marks its line at %.3f, not %.3f" % [case[0], LawPath.majority_share(ns, law), case[1]])
	ns.amendment_rule = rule
	# 300 for and 77 undecided of 577: short of 385 whatever the undecided do, past half they are not.
	var counts := {"yes": 300, "no": 200, "undecided": 77}
	for case in [["two_thirds", "fails"], ["absolute", "passes"]]:
		law.majority = String(case[0])
		law.constitutional = true  # no court step; the Assembly step is the one read
		var step: Dictionary = LawPath.steps(ns, _parties(), law, counts)[0]
		if String(step["word"]) != String(case[1]):
			_fail("the Assembly step of a %s law reads '%s', not '%s'" % [case[0], step["word"], case[1]])
	law.constitutional = false


## The chamber's word is read off Legislature.resolve_upper: two real parties, one whose upper
## vote is yes and one whose vote is no, share all 101 seats.
func _check_the_second_chamber() -> void:
	var ns = _state.player()
	var saved := [ns.upper_seats, ns.upper_share, ns.upper_ordinary, ns.judicial_review]
	ns.judicial_review = JudiciaryK.REVIEW_NONE
	ns.upper_seats = UPPER_SEATS
	var law := _bill()
	var yes_party := ""
	var no_party := ""
	for party in _parties():
		if ns.coalition_party_ids.has(party.id):
			continue
		law.position = (EK.SLOT_POSITION[party.ideology_slot] as Dictionary).duplicate()
		yes_party = String(party.id)
		break
	for party in _parties():
		ns.upper_share = {party.id: 1.0}
		if int(Legislature.resolve_upper(ns, _parties(), law)["no_seats"]) == UPPER_SEATS:
			no_party = String(party.id)
			break
	if yes_party == "" or no_party == "":
		_fail("no party of France votes both ways in the upper house: the chamber checks test nothing")
		_restore_upper(ns, saved)
		return
	var suspensive := ChambersK.VERDICT_SUSPENSIVE
	var absolute := ChambersK.VERDICT_ABSOLUTE
	# [yes seats, power, word, tone, fails]
	for case in [
		[58, suspensive, "too close to call", UiTheme.TEXT, false],  # +15, the band's edge
		[43, absolute, "too close to call", UiTheme.TEXT, false],  # -15
		[59, suspensive, "expected to agree", UiTheme.GOOD, false],  # +17
		[59, absolute, "expected to agree", UiTheme.GOOD, false],
		[42, suspensive, "holds it", UiTheme.TEXT, false],  # -17
		[42, absolute, "blocks it", UiTheme.BAD, true],
	]:
		var yes: int = case[0]
		ns.upper_ordinary = String(case[1])
		ns.upper_share = {yes_party: float(yes) / UPPER_SEATS, no_party: float(UPPER_SEATS - yes) / UPPER_SEATS}
		var upper: Dictionary = Legislature.resolve_upper(ns, _parties(), law)
		if int(upper["yes_seats"]) != yes or int(upper["no_seats"]) != UPPER_SEATS - yes:
			_fail("the staging gives %d for and %d against, wanted %d and %d" % [upper["yes_seats"], upper["no_seats"], yes, UPPER_SEATS - yes])
			continue
		var step := _step("upper", law)
		if String(step.get("word", "")) != String(case[2]) or step.get("tone") != case[3] or bool(step.get("fails", false)) != bool(case[4]):
			_fail("a %s chamber at %d of %d reads %s, not '%s'" % [case[1], yes, UPPER_SEATS, step, case[2]])
		if String(case[2]) == "holds it" and not String(step.get("note", "")).contains(str(ChambersK.UPPER_HOLD_MONTHS)):
			_fail("a held bill does not say how long: %s" % step.get("note", ""))
	_restore_upper(ns, saved)


func _restore_upper(ns, saved: Array) -> void:
	ns.upper_seats = saved[0]
	ns.upper_share = saved[1]
	ns.upper_ordinary = saved[2]
	ns.judicial_review = saved[3]


func _check_the_court() -> void:
	var ns = _state.player()
	var saved := [ns.judicial_review, ns.judicial_independence]
	ns.judicial_review = JudiciaryK.REVIEW_CONSTITUTIONAL
	ns.judicial_independence = JudiciaryK.ROSTER_MEAN_RULE_OF_LAW
	var tolerance: float = Judiciary.tolerance(ns)
	var law := _bill()
	for case in [
		[tolerance + 0.01, "would strike it down", UiTheme.BAD, true],
		[tolerance, "would let it stand", UiTheme.GOOD, false],
		[tolerance - 0.01, "would let it stand", UiTheme.GOOD, false],
	]:
		law.reach = float(case[0])
		var step := _step("court", law)
		if String(step.get("word", "")) != String(case[1]) or step.get("tone") != case[2] or bool(step.get("fails", false)) != bool(case[3]):
			_fail("a law reaching %.3f against %.3f reads %s, not '%s'" % [law.reach, tolerance, step, case[1]])
		var meter: Dictionary = step.get("meter", {})
		if meter.is_empty() or not is_equal_approx(float(meter["value"]), law.reach) or not is_equal_approx(float(meter["mark"]), tolerance):
			_fail("the court's meter does not draw the reach against the limit: %s" % meter)
	ns.judicial_review = saved[0]
	ns.judicial_independence = saved[1]


func _check_censure_is_enough_at_its_count() -> void:
	var ns = _state.player()
	var saved := [ns.censure_rule, ns.formation_method, ns.coalition_seats]
	ns.censure_rule = "absolute_members"
	ns.formation_method = ""  # no 49.3 tile: the censure tile alone is read
	var needed: int = Government.censure_seats(ns)
	for case in [[needed, "Enough", true], [needed - 1, "1 short", false], [needed + 1, "Enough", true]]:
		ns.coalition_seats = int(ns.assembly_seats) - int(case[0])
		var box := VBoxContainer.new()
		root.add_child(box)
		MajorityMargins.build(box, ns, _parties(), [], 0)
		var text := _text(box)
		if not text.split("\n").has(String(case[1])):
			_fail("%d against of the %d censure takes does not read '%s': %s" % [case[0], needed, case[1], text])
		if text.contains("The opposition could bring this government down on its own.") != bool(case[2]):
			_fail("%d against of %d: the own-strength line is wrong (wanted %s)" % [case[0], needed, case[2]])
		box.free()
	ns.censure_rule = saved[0]
	ns.formation_method = saved[1]
	ns.coalition_seats = saved[2]


func _check_only_a_held_slot_is_dated() -> void:
	var ns = _state.player()
	var tabled: Dictionary = ns.tabled_bill
	var queue: Array = ns.bill_queue
	ns.bill_queue = []
	ns.tabled_bill = {}
	var paper := OrderPaper.new()
	root.add_child(paper)
	var find_law := func(_id: String): return null
	paper.refresh(_state, _loader, find_law)
	_check_places(paper, 0, "")
	ns.tabled_bill = {"law_id": "", "finance": {}, "vote_year": _state.year, "vote_month": _state.month, "vote_day": 17}
	paper.refresh(_state, _loader, find_law)
	_check_places(paper, 1, DateText.day_mon(17, int(_state.month)))
	paper.free()
	ns.tabled_bill = tabled
	ns.bill_queue = queue


## `free_at`: the one dashed place; `slot_date`: the month's slot's tag ("" for a free slot).
func _check_places(paper, free_at: int, slot_date: String) -> void:
	for i in paper.places.size():
		var place: OrderSlot = paper.places[i]
		var date: String = place._date.text if place._tag.visible else ""
		var want := slot_date if i == 0 else ""
		if date != want:
			_fail("with the slot %s, place %d is dated '%s', not '%s'" % ["free" if slot_date == "" else "held", i, date, want])
		if place.is_first_free() != (i == free_at):
			_fail("with the slot %s, place %d dashed is %s" % ["free" if slot_date == "" else "held", i, place.is_first_free()])


## A bill of the test's own (the loader's laws are never written to), at the centre of the field.
func _bill() -> Law:
	var law := Law.new()
	law.majority = "simple"
	law.position = {"economic": 0.0, "social": 0.0}
	return law


func _parties() -> Array:
	return _loader.parties["FRA"]


func _step(slot: String, law) -> Dictionary:
	for step in LawPath.steps(_state.player(), _parties(), law, {"yes": 300, "no": 200, "undecided": 77}):
		if step["slot"] == slot:
			return step
	return {}


func _text(node: Node) -> String:
	var out := ""
	if node is RichTextLabel:
		out += (node as RichTextLabel).get_parsed_text() + "\n"
	elif node is Label:
		out += (node as Label).text + "\n"
	for child in node.get_children():
		out += _text(child)
	return out


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_law_path: all checks passed")
		quit(0)
		return
	for f in _failures:
		printerr("FAIL: %s" % f)
	quit(1)
