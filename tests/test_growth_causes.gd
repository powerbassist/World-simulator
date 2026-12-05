extends SceneTree

## Headless test: godot --headless --script res://tests/test_growth_causes.gd
## Non-zero exit on any failure.
##
## The V5.3 closing gate: growth fell from +1.31 % to +0.30 % and nothing named a
## cause. The History step now keeps the addends Economy summed
## (`growth_terms`), and Economy.growth_causes() says what changed between two
## entries. Run on the real month (WorldMonth), because half the terms are
## rewritten after Economy reads them.

const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const WorldMonth = preload("res://src/sim/world_month.gd")
const Economy = preload("res://src/sim/economy.gd")
const EconomyK = preload("res://src/sim/economy_constants.gd")
const FinanceBill = preload("res://src/sim/finance_bill.gd")

## The ids a panel words, the contract with Interface.
const TERMS := ["trend", "gap", "demand", "external", "coercion", "firm", "regulation", "unrest", "cycle",
	"inflation", "energy", "process", "clamp"]
const MONTHS := 14
const CLAMPED_MONTH := 8

var _failures: Array[String] = []
var _loader


func _initialize() -> void:
	_loader = DataLoader.new()
	_loader.load_all()
	_check_real_months()
	_check_unlike_entries()
	if _failures.is_empty():
		print("test_growth_causes: all checks passed")
	for f in _failures:
		printerr("FAIL: %s" % f)
	quit(1 if not _failures.is_empty() else 0)


func _check_real_months() -> void:
	var state = GameState.new_game(_loader, "FRA")
	state.year = 2026
	state.month = 1
	var ns = state.player()
	var tabling := FinanceBill.table(state, _loader, {"spending_pct_gdp": {"infrastructure": 0.3}})
	if not bool(tabling.get("tabled", false)):
		_fail("setup: the January bill did not table: %s" % str(tabling))
		return
	var before := {}
	for i in MONTHS:
		state.month += 1
		if state.month > 12:
			state.month = 1
			state.year += 1
		var report := WorldMonth.tick_month(state, _loader, func(step: String, after: bool, _report: Dictionary) -> void:
			# One month the growth clamp binds: a drag Processes would write, far past it.
			if i == CLAMPED_MONTH and step == "Economy" and not after:
				ns.process_drag_pct = -50.0)
		var entry: Dictionary = state.history[-1]
		var terms: Dictionary = entry.get("growth_terms", {})
		if terms.keys() != TERMS:
			_fail("month %d: the entry's terms are %s" % [i, str(terms.keys())])
			return
		var sum := 0.0
		for key in terms:
			sum += float(terms[key])
		if absf(sum - float(entry["growth_annual_pct"])) > 1e-9:
			_fail("month %d: the terms sum to %f, growth is %f" % [i, sum, float(entry["growth_annual_pct"])])
		if i == 0:
			if not Economy.growth_causes(before, entry).is_empty():
				_fail("a first month with nothing before it has causes")
			# The bill's push, as Economy read it -- the field itself has decayed since.
			if float(terms["demand"]) < 0.3:
				_fail("the January bill's demand term reads %f" % float(terms["demand"]))
		else:
			_check_rows(i, before, entry)
		if i == CLAMPED_MONTH and (not is_equal_approx(float(entry["growth_annual_pct"]), EconomyK.GROWTH_MIN_PCT) or float(terms["clamp"]) <= 0.0):
			_fail("the clamped month reads growth %f, clamp %f" % [float(entry["growth_annual_pct"]), float(terms["clamp"])])
		before = entry
		# The report is a caller's to write; the entry's terms are its own copy.
		report["growth_terms"]["trend"] = -99.0
		if float(report["history_entry"]["growth_terms"]["trend"]) == -99.0:
			_fail("month %d: the history entry shares the report's terms" % i)


## Two entries whose terms differ -- a term one build adds or drops -- still give
## rows that sum to the change, and an entry with none gives none either way round.
func _check_unlike_entries() -> void:
	var before := {"growth_terms": {"trend": 1.0, "gone": 0.5}}
	var entry := {"growth_terms": {"trend": 1.2, "born": 0.1}}
	var said := {}
	for row in Economy.growth_causes(before, entry):
		said[row["term"]] = snappedf(float(row["change"]), 0.001)
	if said != {"gone": -0.5, "trend": 0.2, "born": 0.1}:
		_fail("unlike term sets give %s" % str(said))
	if not Economy.growth_causes(before, {}).is_empty() or not Economy.growth_causes({}, entry).is_empty():
		_fail("an entry with no terms has causes")


func _check_rows(i: int, before: Dictionary, entry: Dictionary) -> void:
	var rows: Array = Economy.growth_causes(before, entry)
	var sum := 0.0
	var last := INF
	for row in rows:
		var change := float(row["change"])
		var term := String(row["term"])
		if not TERMS.has(term) or change == 0.0:
			_fail("month %d: row %s" % [i, str(row)])
		elif absf(change - (float(entry["growth_terms"][term]) - float(before["growth_terms"][term]))) > 1e-12:
			_fail("month %d: %s is not its own term's change" % [i, term])
		if absf(change) > last:
			_fail("month %d: rows are not largest first: %s" % [i, str(rows)])
		last = absf(change)
		sum += change
	var moved := float(entry["growth_annual_pct"]) - float(before["growth_annual_pct"])
	if rows.is_empty() or absf(sum - moved) > 1e-9:
		_fail("month %d: the causes sum to %f, growth moved %f" % [i, sum, moved])


func _fail(message: String) -> void:
	_failures.append(message)
