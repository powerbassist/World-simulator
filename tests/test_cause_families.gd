extends SceneTree

## Headless test: godot --headless --script res://tests/test_cause_families.gd
## Non-zero exit on any failure.
##
## Approval causes, screen C: every row Opinion.causes can name belongs to one of the five
## families of data/cause-families.json, by the row's key or else its kind
## (Opinion.family_of). The rows are walked off the sim -- every nation's split over a run,
## every tax kind it could levy -- and a row no rule names fails here, while in play it
## takes the table's fallback family.

const DataLoader = preload("res://src/core/data_loader.gd")
const CauseFamiliesLoader = preload("res://src/core/loaders/cause_families_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const WorldMonth = preload("res://src/sim/world_month.gd")
const Opinion = preload("res://src/sim/opinion.gd")
const K = preload("res://src/sim/opinion_constants.gd")

const MONTHS := 12
const BAD_PATH := "user://cause_families_bad.json"
## The screen's stacking order: Interface colours and lists the families by it.
const IDS := ["time_in_office", "economy", "budget", "decisions", "street"]
## Every issue the sim knows and its family. Written out: the `issue` kind rule files a new
## growth, jobs or prices issue under the budget in silence, so a new key fails here until
## its family is decided.
const ISSUES := {
	"growth": "economy", "jobs": "economy", "inflation": "economy",
	"public_finances": "budget", "europe": "budget", "health": "budget", "education": "budget",
	"defence": "budget", "pensions": "budget", "infrastructure": "budget",
	"tax_income": "budget", "tax_corporate": "budget", "tax_vat": "budget",
	"tax_capital_gains": "budget", "tax_wealth": "budget",
}
## The picked picture's grouping of the other rows. `direct` is the one row an entry saved
## by the first split (before offsets by source) still holds; nothing emits it now, so no
## walk finds it.
const DRAWN := {
	"neutral": "", "time_in_office": "time_in_office",
	"competence": "decisions", "programme": "decisions", "direct:events": "decisions",
	"direct:earlier": "decisions", "direct:bound": "decisions", "direct": "decisions",
	"unrest": "street", "clamp": "street",
}

var _failures: Array[String] = []
var _loader


func _init() -> void:
	_loader = DataLoader.new()
	_loader.load_all()
	if not _loader.errors.is_empty():
		_fail("data did not load cleanly: %s" % [_loader.errors])
		_finish()
		return
	_test_the_five_families_in_order()
	_test_every_row_the_sim_emits_has_a_rule()
	_test_the_families_as_drawn()
	_test_every_issue_has_its_decided_family()
	_test_an_unknown_row_takes_the_fallback()
	_test_a_bad_table_is_a_load_error()
	_test_an_unloaded_table_answers_no_family()
	_finish()


func _test_the_five_families_in_order() -> void:
	var ids: Array = []
	for family in _loader.cause_families.get("families", []):
		ids.append(String(family["id"]))
		if String(family.get("name", "")) == "":
			_fail("family '%s' has no name" % family["id"])
	if ids != IDS:
		_fail("the families are %s, not %s" % [ids, IDS])


## Walked, not listed: the keys of every nation's by-bloc split in every month of a run,
## and an issue row for every issue the sim knows and every tax kind a nation could levy
## (an abolished or never-levied one has no row this run). A fallback no family has tells a
## rule's match from the fallback.
func _test_every_row_the_sim_emits_has_a_rule() -> void:
	var state = GameState.new_game(_loader, "FRA")
	var keys := {}
	for i in range(MONTHS):
		state.month += 1
		if state.month > 12:
			state.month = 1
			state.year += 1
		WorldMonth.tick_month(state, _loader)
		for ns in state.nations.values():
			var blocs: Dictionary = Opinion.bloc_causes(ns)
			for bloc in blocs:
				for key in blocs[bloc]["rows"]:
					keys[key] = true
	var walked := keys.size()
	for issue in K.ISSUE_KEYS:
		keys["issue:%s" % issue] = true
	for ns in state.nations.values():
		for tax in ns.tax_library:
			keys["issue:tax_%s" % tax] = true
	if walked < 15 or not keys.has("clamp") or not keys.has("direct:earlier"):
		_fail("premise: the run emitted only %s" % [keys.keys()])
	var probe: Dictionary = (_loader.cause_families as Dictionary).duplicate(true)
	probe["fallback"] = "no rule"
	for key in keys:
		var family := Opinion.family_of(probe, key)
		if key == "neutral":
			if family != "":
				_fail("the baseline 'neutral' is in family '%s'; it is not a cause" % family)
		elif not IDS.has(family):
			_fail("row '%s' has no family (%s)" % [key, family])


func _test_the_families_as_drawn() -> void:
	for key in DRAWN:
		var family := Opinion.family_of(_loader.cause_families, key)
		if family != DRAWN[key]:
			_fail("row '%s' is in '%s', the picture puts it in '%s'" % [key, family, DRAWN[key]])


func _test_every_issue_has_its_decided_family() -> void:
	var known: Array = ISSUES.keys()
	var sim: Array = K.ISSUE_KEYS.duplicate()
	known.sort()
	sim.sort()
	if known != sim:
		_fail("the sim's issues are %s, this test knows %s" % [sim, known])
	for issue in ISSUES:
		var family := Opinion.family_of(_loader.cause_families, "issue:%s" % issue)
		if family != ISSUES[issue]:
			_fail("issue '%s' is in '%s', not '%s'" % [issue, family, ISSUES[issue]])


## A row kind added to the split before the table names it: the walk above fails the suite,
## and a player still sees it, in the fallback family.
func _test_an_unknown_row_takes_the_fallback() -> void:
	var family := Opinion.family_of(_loader.cause_families, "a_term_nobody_wrote")
	if family != "decisions":
		_fail("an unknown row is in '%s', not the fallback 'decisions'" % family)


func _test_a_bad_table_is_a_load_error() -> void:
	var one := {"id": "a", "name": "A", "rows": ["unrest"]}
	var cases := {
		"no list": {"baseline": "neutral", "fallback": "a"},
		"a family with no name": {"baseline": "neutral", "fallback": "a", "families": [{"id": "a", "rows": []}]},
		"an id twice": {"baseline": "neutral", "fallback": "a", "families": [one, {"id": "a", "name": "B", "rows": []}]},
		"a row in two families": {"baseline": "neutral", "fallback": "a", "families": [one, {"id": "b", "name": "B", "rows": ["unrest"]}]},
		"a fallback that is no family": {"baseline": "neutral", "fallback": "z", "families": [one]},
		"a baseline that is also a cause": {"baseline": "unrest", "fallback": "a", "families": [one]},
	}
	for label in cases:
		var file := FileAccess.open(BAD_PATH, FileAccess.WRITE)
		file.store_string(JSON.stringify(cases[label]))
		file.close()
		var loader = DataLoader.new()
		CauseFamiliesLoader.load_cause_families(loader, BAD_PATH)
		if loader.errors.is_empty():
			_fail("a table with %s loaded without an error" % label)
	DirAccess.remove_absolute(BAD_PATH)
	var missing = DataLoader.new()
	CauseFamiliesLoader.load_cause_families(missing, BAD_PATH)
	if missing.errors.is_empty():
		_fail("a missing table loaded without an error")


## A table that failed to load leaves the loader's {}: the load error says why, and the
## query answers no family (the runner fails the SCRIPT ERROR an unguarded read raises).
func _test_an_unloaded_table_answers_no_family() -> void:
	for key in ["issue:growth", "neutral"]:
		var family := Opinion.family_of({}, key)
		if family != "":
			_fail("with no table, row '%s' is in '%s'" % [key, family])


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_cause_families: all checks passed")
		quit(0)
		return
	for f in _failures:
		printerr("FAIL: %s" % f)
	quit(1)
