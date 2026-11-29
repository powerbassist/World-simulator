extends SceneTree

## Headless test: godot --headless --script res://tests/test_approval_causes.gd
## Non-zero exit on any failure.
##
## Call A, PR 1 (sim half): Opinion.causes(ns) splits the player's approval TARGET into
## the terms Opinion._tick_nation adds up -- time in office, competence, programme, one row
## per issue, the direct offsets, unrest and what the +-1 clamp cut off -- each bloc's
## weighted by its size, so the rows sum to the national target exactly. The lag is
## approval minus that target: the inertia still to close. The History step carries the
## split in the month's entry, so a later reader diffs two saved entries rather than
## re-running a model. Checked against an independent recompute through Opinion.target_of
## in the game's own month (WorldMonth.tick_month), with a finance bill moving many terms.

const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const WorldMonth = preload("res://src/sim/world_month.gd")
const Opinion = preload("res://src/sim/opinion.gd")
const K = preload("res://src/sim/opinion_constants.gd")
const FinanceBill = preload("res://src/sim/finance_bill.gd")

const MONTHS := 14
const BLOC_MONTHS := 30
const EPS := 1e-9
## The austerity budget of tools/balance_probe.gd: it moves jobs, growth, the deficit,
## three taxes and five spending lines, and the unrest it raises.
const AUSTERITY := {
	"spending_pct_gdp": {"health": -2.5, "education": -2.0, "defence": -1.0, "pensions": -3.5, "infrastructure": -2.0},
	"tax_rates_pct": {"income": 6.0, "corporate": 5.0, "vat": 4.0},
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
	_test_the_rows_sum_to_the_target_every_month()
	_test_each_bloc_sums_to_its_own_target_every_month()
	_test_the_clamp_row_carries_what_the_clamp_cut()
	_test_a_target_past_the_band_is_cut_to_it()
	_test_history_carries_the_split()
	_test_a_stored_national_split_reads_as_stored()
	_test_an_entry_from_before_reads_as_no_split()
	_test_an_entry_missing_a_bloc_reads_as_no_split()
	_finish()


## Every month of a run that moves many terms: the rows sum to the target, the target is
## the tick's own (size-weighted target_of over the six blocs), approval is the headline
## the tick wrote, and the lag is the difference.
func _test_the_rows_sum_to_the_target_every_month() -> void:
	var run := _austerity_run()
	var state = run["state"]
	var ns = state.player()
	var seen := {"months": 0, "issues_moved": 0, "time_moved": false}
	for i in range(MONTHS):
		_next_month(state)
		WorldMonth.tick_month(state, _loader, func(step: String, after: bool, _report: Dictionary) -> void:
			if not (after and step == "Opinion"):
				return
			var c: Dictionary = Opinion.causes(ns)
			var rows: Dictionary = c.get("rows", {})
			var total := 0.0
			for key in rows:
				total += float(rows[key])
			var target := _independent_target(ns)
			if absf(total - float(c.get("target", NAN))) > EPS:
				_fail("month %d: the rows sum to %.12f, the split's target is %.12f" % [i + 1, total, float(c.get("target", NAN))])
			if absf(float(c.get("target", NAN)) - target) > EPS:
				_fail("month %d: the split's target %.12f is not the tick's %.12f" % [i + 1, float(c.get("target", NAN)), target])
			if absf(float(c.get("approval", NAN)) - float(ns.overall_approval_pct)) > EPS:
				_fail("month %d: the split's approval %.6f is not the headline %.6f" % [i + 1, float(c.get("approval", NAN)), float(ns.overall_approval_pct)])
			if absf(float(c.get("lag", NAN)) - (float(ns.overall_approval_pct) - target)) > EPS:
				_fail("month %d: the lag %.6f is not approval minus target" % [i + 1, float(c.get("lag", NAN))])
			for key in ["neutral", "time_in_office", "competence", "programme", "direct:earlier", "unrest", "clamp"]:
				if not rows.has(key):
					_fail("month %d: no '%s' row: %s" % [i + 1, key, rows.keys()])
			for issue in ns.issue_salience.keys():
				if not rows.has("issue:%s" % issue):
					_fail("month %d: issue '%s' has weight but no row" % [i + 1, issue])
			seen["months"] = int(seen["months"]) + 1
			seen["issues_moved"] = maxi(int(seen["issues_moved"]), rows.keys().filter(func(k: String) -> bool: return k.begins_with("issue:") and absf(float(rows[k])) > 0.01).size())
			if absf(float(rows.get("time_in_office", 0.0))) > 0.01:
				seen["time_moved"] = true)
	# Premise: the run exercised the split, not a run of zeros.
	if int(seen["months"]) != MONTHS:
		_fail("premise: the Opinion step ran %d of %d months" % [int(seen["months"]), MONTHS])
	if int(seen["issues_moved"]) < 5 or not bool(seen["time_moved"]):
		_fail("premise: the austerity run moved only %d issue rows (time in office moved: %s)" % [int(seen["issues_moved"]), seen["time_moved"]])


## Every month of a 30-month run in the game's order: each bloc's rows sum to its own
## target, that target is the tick's (target_of cut to the band), the lag is the bloc's
## approval minus it, and every national row, the target and the lag are the size-weighted
## sum of the blocs'.
func _test_each_bloc_sums_to_its_own_target_every_month() -> void:
	var run := _austerity_run()
	var state = run["state"]
	var ns = state.player()
	var seen := {"months": 0, "differ": false, "direct": false}
	for i in range(BLOC_MONTHS):
		_next_month(state)
		WorldMonth.tick_month(state, _loader, func(step: String, after: bool, _report: Dictionary) -> void:
			if not (after and step == "Opinion"):
				return
			var blocs: Dictionary = Opinion.bloc_causes(ns)
			var national: Dictionary = Opinion.causes(ns)
			var sat := Opinion.issue_satisfaction(ns)
			var weighted := {}
			var w_target := 0.0
			var w_lag := 0.0
			for bloc in K.BLOC_KEYS:
				if not blocs.has(bloc):
					_fail("month %d: no split for bloc '%s': %s" % [i + 1, bloc, blocs.keys()])
					continue
				var b: Dictionary = blocs[bloc]
				var rows: Dictionary = b["rows"]
				var total := 0.0
				for key in rows:
					total += float(rows[key])
				var tick := clampf(Opinion.target_of(ns, bloc, sat, Opinion.bloc_weights(ns, bloc, sat)), K.APPROVAL_MIN, K.APPROVAL_MAX)
				if absf(total - float(b["target"])) > EPS:
					_fail("month %d, %s: the rows sum to %.12f, its target is %.12f" % [i + 1, bloc, total, float(b["target"])])
				if absf(float(b["target"]) - tick) > EPS:
					_fail("month %d, %s: the split's target %.12f is not the tick's %.12f" % [i + 1, bloc, float(b["target"]), tick])
				if absf(float(b["lag"]) - (float(ns.bloc_approval[bloc]) - tick)) > EPS:
					_fail("month %d, %s: the lag %.6f is not its approval minus its target" % [i + 1, bloc, float(b["lag"])])
				# Each row's value, not only the sum: a swap of points between two issues or
				# two sources inside a bloc would keep every sum.
				var weights := Opinion.bloc_weights(ns, bloc, sat)
				for issue in weights:
					var want := K.APPROVAL_SPAN * float(weights[issue]) * float(sat.get(issue, 0.0))
					if absf(float(rows.get("issue:%s" % issue, NAN)) - want) > EPS:
						_fail("month %d, %s: issue '%s' reads %.9f, its pull is %.9f" % [i + 1, bloc, issue, float(rows.get("issue:%s" % issue, NAN)), want])
				for source in ns.offset_by_source:
					var pts := K.APPROVAL_SPAN * float((ns.offset_by_source[source] as Dictionary).get(bloc, 0.0))
					if absf(float(rows.get("direct:%s" % source, NAN)) - pts) > EPS:
						_fail("month %d, %s: source '%s' reads %.9f, it booked %.9f" % [i + 1, bloc, source, float(rows.get("direct:%s" % source, NAN)), pts])
				var size := float(K.BLOC_SIZE[bloc])
				for key in rows:
					weighted[key] = float(weighted.get(key, 0.0)) + size * float(rows[key])
					if key.begins_with("direct:") and key != "direct:earlier" and absf(float(rows[key])) > 0.01:
						seen["direct"] = true
					if key.begins_with("issue:") and absf(float(rows[key]) - float((blocs[K.BLOC_KEYS[0]]["rows"] as Dictionary).get(key, 0.0))) > 0.01:
						seen["differ"] = true
				w_target += size * float(b["target"])
				w_lag += size * float(b["lag"])
			if weighted.size() != (national["rows"] as Dictionary).size():
				_fail("month %d: the blocs' rows are %s, the national %s" % [i + 1, weighted.keys(), (national["rows"] as Dictionary).keys()])
			for key in national["rows"]:
				if absf(float(national["rows"][key]) - float(weighted.get(key, NAN))) > EPS:
					_fail("month %d: national '%s' is %.12f, the blocs' weighted sum %.12f" % [i + 1, key, float(national["rows"][key]), float(weighted.get(key, NAN))])
			if absf(float(national["target"]) - w_target) > EPS or absf(float(national["lag"]) - w_lag) > EPS:
				_fail("month %d: national target/lag %.9f/%.9f, the blocs' weighted %.9f/%.9f" % [i + 1, float(national["target"]), float(national["lag"]), w_target, w_lag])
			seen["months"] = int(seen["months"]) + 1)
	# Premise: six different splits with a booked direct row, not six copies of zeros.
	if int(seen["months"]) != BLOC_MONTHS:
		_fail("premise: the Opinion step ran %d of %d months" % [int(seen["months"]), BLOC_MONTHS])
	if not bool(seen["differ"]) or not bool(seen["direct"]):
		_fail("premise: the run's blocs differ on an issue: %s; a sourced direct row moved: %s" % [seen["differ"], seen["direct"]])


## A target pushed past the clamp: the clamp row is what it cut (negative here), the rows
## still sum to the target, and a target inside the clamp has a clamp row of zero.
func _test_the_clamp_row_carries_what_the_clamp_cut() -> void:
	var state = GameState.new_game(_loader, "FRA")
	var ns = state.player()
	var inside: Dictionary = Opinion.causes(ns)
	if absf(float((inside.get("rows", {}) as Dictionary).get("clamp", NAN))) > EPS:
		_fail("a fresh game's clamp row is %s, not 0" % [(inside.get("rows", {}) as Dictionary).get("clamp", NAN)])
	for bloc in K.BLOC_KEYS:
		ns.bloc_offset[bloc] = 1.0
	ns.unemployment_pct = float(ns.start_unemployment_pct) - 5.0  # jobs saturates at +1 too
	var c: Dictionary = Opinion.causes(ns)
	var rows: Dictionary = c.get("rows", {})
	var total := 0.0
	for key in rows:
		total += float(rows[key])
	if not float(rows.get("clamp", 0.0)) < -1.0:
		_fail("a target past the clamp shows a clamp row of %s" % [rows.get("clamp", NAN)])
	if absf(total - _independent_target(ns)) > EPS:
		_fail("past the clamp the rows sum to %.9f, the target is %.9f" % [total, _independent_target(ns)])
	_check_each_bloc(ns, "past the clamp", func(rows: Dictionary) -> bool: return float(rows["clamp"]) < -1.0)


## A target below the approval band (full fatigue, a failed programme, every offset and
## the unrest load at the clamp): the band's cut sits in the clamp row, the target is the
## reachable one, and the lag is measured to it -- not a gap approval can never close.
func _test_a_target_past_the_band_is_cut_to_it() -> void:
	var state = GameState.new_game(_loader, "FRA")
	var ns = state.player()
	ns.months_in_term = 120
	ns.programme_stock = -1.0
	ns.unrest_opinion_load = 1.0
	for bloc in K.BLOC_KEYS:
		ns.bloc_offset[bloc] = -1.0
	var sat := Opinion.issue_satisfaction(ns)
	var unclamped := 0.0
	for bloc in K.BLOC_KEYS:
		unclamped += float(K.BLOC_SIZE[bloc]) * Opinion.target_of(ns, bloc, sat, Opinion.bloc_weights(ns, bloc, sat))
	if not unclamped < K.APPROVAL_MIN:
		_fail("premise: the staged target %.3f is not below the band" % unclamped)
		return
	var c: Dictionary = Opinion.causes(ns)
	var total := 0.0
	for key in c["rows"]:
		total += float(c["rows"][key])
	if float(c["target"]) < K.APPROVAL_MIN - EPS or absf(total - float(c["target"])) > EPS:
		_fail("a target past the band: the split's target %.6f, its rows sum %.6f" % [float(c["target"]), total])
	if absf(float(c["lag"]) - (float(ns.overall_approval_pct) - float(c["target"]))) > EPS:
		_fail("past the band the lag %.6f is not measured to the reachable target" % float(c["lag"]))
	_check_each_bloc(ns, "past the band", func(rows: Dictionary) -> bool: return float(rows["clamp"]) > 0.0)


## The History step carries the split BY BLOC: every month's entry holds bloc_causes(ns) as
## it stood after that month's Opinion, Opinion.bloc_causes_of(entry) reads it back, and the
## national Opinion.causes_of(entry) derives equals causes(ns) of that month (the stored
## national of an older entry) to float tolerance -- pinned over the 30-month run.
func _test_history_carries_the_split() -> void:
	var run := _austerity_run()
	var state = run["state"]
	var ns = state.player()
	var at_opinion := {}
	for i in range(BLOC_MONTHS):
		_next_month(state)
		WorldMonth.tick_month(state, _loader, func(step: String, after: bool, _report: Dictionary) -> void:
			if after and step == "Opinion":
				at_opinion["c"] = Opinion.causes(ns)
				at_opinion["b"] = Opinion.bloc_causes(ns))
		var month_entry: Dictionary = state.history[-1]
		var month_read: Dictionary = Opinion.bloc_causes_of(month_entry)
		if month_read.is_empty() or var_to_str(month_read) != var_to_str(at_opinion["b"]):
			_fail("month %d: the entry's by-bloc split is not the month's bloc_causes(ns): %s" % [i + 1, month_entry.keys()])
			return
		if month_entry.has("approval_causes"):
			_fail("month %d: the entry stores the national split too; it is derived" % [i + 1])
		_same_split(Opinion.causes_of(month_entry), at_opinion["c"], "month %d, derived from the entry" % [i + 1])
	var entry: Dictionary = state.history[-1]
	# A copy, both reads: a reader that edits what it got cannot rewrite the saved month.
	var read: Dictionary = Opinion.bloc_causes_of(entry)
	(read["workers"]["rows"] as Dictionary)["neutral"] = -1.0
	if float(Opinion.bloc_causes_of(entry)["workers"]["rows"]["neutral"]) == -1.0:
		_fail("bloc_causes_of() handed out the history entry's own dictionary")
	var derived: Dictionary = Opinion.causes_of(entry)
	(derived["rows"] as Dictionary)["neutral"] = -1.0
	if float(Opinion.causes_of(entry)["rows"]["neutral"]) == -1.0:
		_fail("causes_of() handed out the history entry's own dictionary")
	# A mid-month snapshot (Trends.snapshot_now) carries no split: only History adds it.
	var snap: Dictionary = Opinion.snapshot(state)
	if snap.has("approval_causes") or snap.has("approval_causes_by_bloc"):
		_fail("Opinion.snapshot carries the split; a mid-month caller would read an unticked one")
	# Through a save: the split survives the round trip (JSON may cost the last bits).
	var loaded = GameState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
	var back: Dictionary = Opinion.bloc_causes_of(loaded.history[-1])
	if absf(float((back.get("workers", {}) as Dictionary).get("target", NAN)) - float(at_opinion["b"]["workers"]["target"])) > 1e-6:
		_fail("the by-bloc split did not survive a save: %s" % [back.keys()])
	_same_split(Opinion.causes_of(loaded.history[-1]), at_opinion["c"], "derived after a save", 1e-6)


## An entry that stores the national split (#465 to #469's first head) reads it as stored,
## even beside a by-bloc one; its by-bloc read is {} when it has none.
func _test_a_stored_national_split_reads_as_stored() -> void:
	var ns = GameState.new_game(_loader, "FRA").player()
	var stored := {"rows": {"neutral": 50.0}, "target": 50.0, "approval": 51.0, "lag": 1.0}
	var old := {"overall_approval_pct": 51.0, "approval_causes": stored}
	if var_to_str(Opinion.causes_of(old)) != var_to_str(stored) or not Opinion.bloc_causes_of(old).is_empty():
		_fail("an entry with a stored national split reads %s / by bloc %s" % [Opinion.causes_of(old), Opinion.bloc_causes_of(old)])
	(Opinion.causes_of(old)["rows"] as Dictionary)["neutral"] = -1.0
	if float(stored["rows"]["neutral"]) == -1.0:
		_fail("causes_of() handed out a stored split's own dictionary")
	var both := {"approval_causes": stored, "approval_causes_by_bloc": Opinion.bloc_causes(ns)}
	if var_to_str(Opinion.causes_of(both)) != var_to_str(stored):
		_fail("a stored national split was re-derived instead of read: %s" % [Opinion.causes_of(both)])


## A history entry saved before the split existed carries no key, and reads as no split:
## {} -- "no comparison yet" for a reader, never a split of zeros that would claim
## nothing moved.
func _test_an_entry_from_before_reads_as_no_split() -> void:
	var old := {"overall_approval_pct": 48.0, "bloc_approval": {}, "issue_salience": {}}
	if not Opinion.causes_of(old).is_empty() or not Opinion.bloc_causes_of(old).is_empty():
		_fail("an entry without the split reads as %s / %s, not {}" % [Opinion.causes_of(old), Opinion.bloc_causes_of(old)])


## A bloc added to the data after an entry was saved: that entry's by-bloc split lacks it,
## so there is nothing to weigh -- {} ("no comparison yet"), or the stored national split
## where the entry has one. The runner fails the SCRIPT ERROR an unguarded read raises.
func _test_an_entry_missing_a_bloc_reads_as_no_split() -> void:
	var ns = GameState.new_game(_loader, "FRA").player()
	var blocs: Dictionary = Opinion.bloc_causes(ns)
	blocs.erase(K.BLOC_KEYS[-1])
	var short := {"approval_causes_by_bloc": blocs}
	var read: Dictionary = Opinion.causes_of(short)
	if not read.is_empty():
		_fail("an entry missing a bloc reads as %s, not {}" % [read])
	var stored := {"rows": {"neutral": 50.0}, "target": 50.0, "approval": 51.0, "lag": 1.0}
	short["approval_causes"] = stored
	if var_to_str(Opinion.causes_of(short)) != var_to_str(stored):
		_fail("an entry missing a bloc did not read its stored national split: %s" % [Opinion.causes_of(short)])


## A staged state, bloc by bloc: the rows sum to the bloc's own reachable target and its
## clamp row passes `clamp_ok` (it carried the cut in that bloc too).
func _check_each_bloc(ns, label: String, clamp_ok: Callable) -> void:
	var sat := Opinion.issue_satisfaction(ns)
	var blocs: Dictionary = Opinion.bloc_causes(ns)
	for bloc in K.BLOC_KEYS:
		var rows: Dictionary = blocs[bloc]["rows"]
		var total := 0.0
		for key in rows:
			total += float(rows[key])
		var tick := clampf(Opinion.target_of(ns, bloc, sat, Opinion.bloc_weights(ns, bloc, sat)), K.APPROVAL_MIN, K.APPROVAL_MAX)
		if absf(total - tick) > EPS or absf(float(blocs[bloc]["target"]) - tick) > EPS:
			_fail("%s, %s: the rows sum %.9f, the split's target %.9f, the tick's %.9f" % [label, bloc, total, float(blocs[bloc]["target"]), tick])
		if not clamp_ok.call(rows):
			_fail("%s, %s: the clamp row is %s" % [label, bloc, rows.get("clamp", NAN)])


func _austerity_run() -> Dictionary:
	var state = GameState.new_game(_loader, "FRA")
	state.year = 2026
	state.month = 1
	var ns = state.player()
	var pending := {}
	for field in AUSTERITY.keys():
		var start: Dictionary = ns.start_tax_rates_pct if field == "tax_rates_pct" else ns.start_spending_pct_gdp
		var values := {}
		for key in AUSTERITY[field]:
			values[key] = clampf(float(start.get(key, 0.0)) + float(AUSTERITY[field][key]), 0.0, 100.0)
		pending[field] = values
	FinanceBill.table(state, _loader, FinanceBill.from_pending(ns, pending))
	return {"state": state}


func _next_month(state) -> void:
	state.month += 1
	if state.month > 12:
		state.month = 1
		state.year += 1


## The tick's own target, size-weighted: target_of over the six blocs, each cut to the
## approval band the tick clamps that bloc's approval to.
func _independent_target(ns) -> float:
	var sat := Opinion.issue_satisfaction(ns)
	var total := 0.0
	for bloc in K.BLOC_KEYS:
		total += float(K.BLOC_SIZE[bloc]) * clampf(Opinion.target_of(ns, bloc, sat, Opinion.bloc_weights(ns, bloc, sat)), K.APPROVAL_MIN, K.APPROVAL_MAX)
	return total


## Two national splits alike: the same rows, each within `tol`, and the target, approval and lag.
func _same_split(got: Dictionary, want: Dictionary, label: String, tol: float = EPS) -> void:
	var rows: Dictionary = got.get("rows", {})
	if rows.size() != (want["rows"] as Dictionary).size():
		_fail("%s: rows %s, want %s" % [label, rows.keys(), (want["rows"] as Dictionary).keys()])
	for key in want["rows"]:
		if absf(float(rows.get(key, NAN)) - float(want["rows"][key])) > tol:
			_fail("%s: '%s' is %.12f, want %.12f" % [label, key, float(rows.get(key, NAN)), float(want["rows"][key])])
	for key in ["target", "approval", "lag"]:
		if absf(float(got.get(key, NAN)) - float(want[key])) > tol:
			_fail("%s: %s is %.12f, want %.12f" % [label, key, float(got.get(key, NAN)), float(want[key])])


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_approval_causes: all checks passed")
		quit(0)
		return
	for f in _failures:
		printerr("FAIL: %s" % f)
	quit(1)
