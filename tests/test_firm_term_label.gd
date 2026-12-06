extends SceneTree

## Headless test: godot --headless --script res://tests/test_firm_term_label.gd
## Non-zero exit on any failure.
##
## The 2026-12-05 replay (blocker 3): France passed the Competition Enforcement Act,
## gave no aid, and Economy's "What drives growth" listed "Your aid to firms -1.06".
## A sector burden runs through the same growth addend as aid (V1.4b, one quantity,
## two verbs), and growth_terms reported the sum as aid. Now the burden's share is its
## own term, "regulation", worded as the player's rules on firms; and its size sits in
## the band REGULATION_GROWTH_BETA declares for one rule (0.05-0.60 a year). Run on the
## real month (WorldMonth), the Act passed by Legislature.apply() as a division does; and
## the bill page prices the burden with the term's own query, so it says what passing costs.

const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const WorldMonth = preload("res://src/sim/world_month.gd")
const Legislature = preload("res://src/sim/legislature.gd")
const Bills = preload("res://src/sim/bills.gd")
const Companies = preload("res://src/sim/companies.gd")
const GrowthCauses = preload("res://src/ui/growth_causes.gd")
const BriefingSections = preload("res://src/ui/briefing_sections.gd")

const LAW_ID := "competition_enforcement"
## Passed in April, read to July: the replay's months.
const PASS_MONTH := 4
const LAST_MONTH := 7
## REGULATION_GROWTH_BETA's declared band for one rule on one sector, points a year.
const BAND_MAX := 0.60

var _failures: Array[String] = []
var _loader


func _initialize() -> void:
	_loader = DataLoader.new()
	_loader.load_all()
	_check_the_act_reads_as_a_rule()
	_check_aid_alone_reads_as_aid()
	if _failures.is_empty():
		print("test_firm_term_label: all checks passed")
	for f in _failures:
		printerr("FAIL: %s" % f)
	quit(1 if not _failures.is_empty() else 0)


func _fail(msg: String) -> void:
	_failures.append(msg)


func _check_the_act_reads_as_a_rule() -> void:
	var state = GameState.new_game(_loader, "FRA")
	state.year = 2026
	state.month = 1
	var ns = state.player()
	var law = Bills.by_id(_loader, LAW_ID)
	if law == null or float(law.effects.get("company", {}).get("burden", 0.0)) <= 0.0:
		_fail("stage: %s carries no sector burden any more" % LAW_ID)
		return
	var promised := NAN
	while state.month <= LAST_MONTH:
		if state.month == PASS_MONTH:
			promised = _page_cost(BriefingSections.effect_lines(law.effects, ns, false, _loader))
			_check_the_sheet_prints_it(state, law, promised)
			Legislature.apply(state, ns, law, _loader)
		WorldMonth.tick_month(state, _loader)
		state.month += 1
	if ns.subsidy_bill_pct_gdp != 0.0:
		_fail("stage: an aid bill of %f stands, so aid is not zero" % ns.subsidy_bill_pct_gdp)
		return
	var terms: Dictionary = (state.history[-1] as Dictionary).get("growth_terms", {})
	# No aid stands: the aid term is exactly nothing, and the burden is its own term.
	if absf(float(terms.get("firm", NAN))) > 1e-12:
		_fail("aid reads %s with no aid standing" % str(terms.get("firm")))
	var rule := float(terms.get("regulation", 0.0))
	if rule >= 0.0:
		_fail("the Act's burden is not in the regulation term: %s" % str(terms))
	if -rule > BAND_MAX:
		_fail("one rule costs %f points a year, past the declared %f" % [-rule, BAND_MAX])
	# The page said what the sim applies: its printed figure (two decimals) is the term's.
	if is_nan(promised) or absf(promised + rule) > 0.01:
		_fail("the page promised a cost of %s, the term reads %f" % [str(promised), rule])
	# The term is the query's own expression, so a page that prices a rule with it reads the
	# term: equal but for the month's lag (Economy reads what Companies cached a month ago).
	if absf(rule - Companies.regulation_impulse_pct(ns, _loader)) > 0.01 * absf(rule):
		_fail("the term %f is not the query's %f" % [rule, Companies.regulation_impulse_pct(ns, _loader)])
	# What the player reads: a row under a rule's name, never aid's.
	var model := GrowthCauses.model(state.history, "month", 0)
	var named := false
	for family in model.get("families", []):
		for row in family["rows"]:
			if String(row["name"]).begins_with("Your aid to firms"):
				_fail("a row still reads '%s' (%f)" % [row["name"], float(row["now"])])
			if String(row["term"]) == "regulation" and String(row["name"]).begins_with("Your rules on firms"):
				named = true
	if not named:
		_fail("no row names the Act's burden as a rule: %s" % str(model.get("families")))


## #511 R1 (QA's m7): the law sheet itself, as the player opens it, prints the line -- the static read
## above passes the loader by hand, so a sheet that stopped passing it would drop the line from every
## law page with nothing red. The figure is the static read's.
func _check_the_sheet_prints_it(state, law, promised: float) -> void:
	var sections := BriefingSections.new(state, _loader, law, 1.0, {}, LAW_ID, Callable(), Callable())
	var box := VBoxContainer.new()
	sections.channels(box)
	var page := ""
	for child in box.get_children():
		page += String(child.get("text")) + " "
	box.free()
	var at := page.find("That costs ")
	var figure := float(page.substr(at).trim_prefix("That costs ").get_slice(" ", 0)) if at >= 0 else NAN
	if is_nan(figure) or absf(figure - promised) > 1e-9:
		_fail("the law sheet does not print the cost line the page reads (%s): %s" % [str(promised), page])


## The figure of the bill page's "That costs N points of growth a year." line, NAN without one.
func _page_cost(lines: Array[String]) -> float:
	for line in lines:
		if line.begins_with("That costs ") and line.ends_with(" points of growth a year."):
			return float(line.trim_prefix("That costs ").trim_suffix(" points of growth a year."))
	return NAN


## The other half: aid alone stands, no rule; the rules' row reads nothing and aid holds the
## whole addend. Pins Economy's split against Companies.firm_impulse_pct's aid product.
func _check_aid_alone_reads_as_aid() -> void:
	var state = GameState.new_game(_loader, "FRA")
	state.year = 2026
	state.month = 1
	var ns = state.player()
	var action = null
	for a in _loader.company_actions:
		if a.id == "strategic_rescue":
			action = a
	if action == null or not Companies.execute(state, ns, _loader.company_actions, action, "FRA_aurignac", _loader).get("applied", false):
		_fail("stage: the rescue subsidy did not apply")
		return
	for _m in 3:
		WorldMonth.tick_month(state, _loader)
		state.month += 1
	var terms: Dictionary = (state.history[-1] as Dictionary).get("growth_terms", {})
	if not ns.regulation_burden.is_empty():
		_fail("stage: a burden stands: %s" % str(ns.regulation_burden))
	if float(terms.get("firm", 0.0)) <= 0.0 or absf(float(terms.get("regulation", NAN))) > 1e-12:
		_fail("aid alone reads aid %s, rules %s" % [str(terms.get("firm")), str(terms.get("regulation"))])
