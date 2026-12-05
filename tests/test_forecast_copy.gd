extends SceneTree

## Headless test: godot --headless --script res://tests/test_forecast_copy.gd
## Non-zero exit on any failure.
##
## The budget forecast's world copy (2026-12-05). One GameState.duplicate_state() was
## 31-39 ms against a 10 ms frame, and a round with a draft makes three of them, one a
## frame: the month's close stuttered with the Finances screen open. The copy now
## shares the one content register nothing writes (tax_library, copy SHARED in
## src/core/nation_fields.gd) and walks the field table by precomputed StringNames.
## What must hold:
##
##   - the forecast's "now" and "proposed" paths (France, three drafted changes, one
##     of them a share move, 24 months) are, to the last bit, the paths the same
##     drafts give from a copy that owns every container, the old copy;
##   - the live state, content included, is byte for byte what it was after that
##     projection ran: nothing writes through a shared reference;
##   - the copy stays well under the old walk's time, measured beside it in this
##     process (a ratio, because an absolute bound is the CI runner's speed).

const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const Budget = preload("res://src/sim/budget.gd")
const Sectors = preload("res://src/sim/sectors.gd")
const Forecast = preload("res://src/ui/budget_forecast.gd")
const F = preload("res://src/core/nation_fields.gd")

const MONTHS := 24
## Median new copy over median old copy. Measured 0.5 (16 against 32 ms, Windows,
## headless); 0.8 leaves room for a noisy runner and still fails a copy that went back
## to deep-copying the library or to the per-row match.
const MAX_RATIO := 0.8
const ROUNDS := 7

var _failures: Array[String] = []


func _init() -> void:
	var loader := DataLoader.new()
	loader.load_all()
	if not loader.errors.is_empty():
		_fail("data did not load cleanly: %s" % [loader.errors])
		_finish()
		return
	var state = GameState.new_game(loader, "FRA")
	_check_paths_and_live_state(state, loader)
	_check_copy_time(state)
	_finish()


func _pending(ns) -> Dictionary:
	return {
		"tax_rates_pct": {"vat": float(ns.tax_rates_pct["vat"]) + 1.0},
		"spending_pct_gdp": {"health": float(ns.spending_pct_gdp["health"]) + 0.3},
		Forecast.MOVES_KEY: [{"line": "health", "from": "hospitals", "to": "prevention", "amount": 0.02}],
	}


func _check_paths_and_live_state(state, loader) -> void:
	var before := _fingerprint(state, loader)
	var forecast = Forecast.new()
	forecast.setup(state, loader, MONTHS)
	var pending := _pending(state.player())
	forecast.want(pending, true)
	forecast.drain()
	var now: Array = forecast.now_path()
	var proposed: Array = forecast.proposed_path()
	forecast.free()
	if now.size() != MONTHS or proposed.size() != MONTHS:
		_fail("the forecast did not land both paths (%d, %d)" % [now.size(), proposed.size()])
		return
	if var_to_str(now) == var_to_str(proposed):
		_fail("the drafted changes moved nothing: the case pins no proposed path")

	var want_now := Budget.project(_old_copy(state), {}, MONTHS, loader)
	var levers := pending.duplicate()
	var moves: Array = levers[Forecast.MOVES_KEY]
	levers.erase(Forecast.MOVES_KEY)
	var job := Budget.projection(_old_copy(state), levers, MONTHS, loader)
	job.sim = Budget.projection_copy(job.state, levers)
	for m in moves:
		Sectors.move_share(job.sim.player(), loader, String(m["line"]), String(m["from"]), String(m["to"]), float(m["amount"]))
	while not Budget.projection_done(job):
		Budget.projection_step(job)
	if var_to_str(now) != var_to_str(want_now):
		_fail("'now' differs from the old copy's projection")
	if var_to_str(proposed) != var_to_str(job.path):
		_fail("'proposed' differs from the old copy's projection")
	if _fingerprint(state, loader) != before:
		_fail("projecting moved the live state: something wrote through a shared reference")


## Every saved field, the content the copy shares (to_dict() leaves it out) and the
## loader's own tax rows, which the library's rows are.
func _fingerprint(state, loader) -> String:
	var shared := {}
	for id in state.nations:
		for row in F.FIELDS:
			if row[F.COL_COPY] == F.SHARED:
				shared["%s.%s" % [id, row[F.COL_NAME]]] = state.nations[id].get(row[F.COL_NAME])
	return var_to_str(state.to_dict()) + var_to_str(shared) + var_to_str(loader.taxes)


## The copy as it was before 2026-12-05: every container its own, SHARED rows included.
func _old_copy(state):
	var gs = state.duplicate_state()
	for id in gs.nations:
		_old_nations(state.nations[id], gs.nations[id])
	return gs


## The old walk, row by row by String name, every container deep.
func _old_nations(src, dst) -> void:
	for row in F.FIELDS:
		match row[F.COL_COPY]:
			F.SCALAR:
				dst.set(row[F.COL_NAME], src.get(row[F.COL_NAME]))
			F.DEEP, F.SHARED:
				dst.set(row[F.COL_NAME], src.get(row[F.COL_NAME]).duplicate(true))


func _check_copy_time(state) -> void:
	# The library alone is a third of the saving and would pass the ratio: pinned by identity.
	if not is_same(state.duplicate_state().player().tax_library, state.player().tax_library):
		_fail("the copy deep-copies tax_library again (6.6 of the old 32 ms)")
	var NationState = state.player().get_script()
	var old_usec: Array = []
	var new_usec: Array = []
	for i in ROUNDS:
		var t := Time.get_ticks_usec()
		for id in state.nations:
			_old_nations(state.nations[id], NationState.new())
		old_usec.append(Time.get_ticks_usec() - t)
		t = Time.get_ticks_usec()
		for id in state.nations:
			state.nations[id].duplicate_state()
		new_usec.append(Time.get_ticks_usec() - t)
	old_usec.sort()
	new_usec.sort()
	var ratio := float(new_usec[ROUNDS / 2]) / maxf(1.0, float(old_usec[ROUNDS / 2]))
	print("test_forecast_copy: nations copied in %d usec, the old walk %d (ratio %.2f)" % [new_usec[ROUNDS / 2], old_usec[ROUNDS / 2], ratio])
	if ratio > MAX_RATIO:
		_fail("the nation copy takes %.2f of the old walk's time, over %.2f: did a SHARED row go DEEP, or the walk back to row by row?" % [ratio, MAX_RATIO])


func _fail(message: String) -> void:
	_failures.append(message)
	push_error("FAIL: %s" % message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_forecast_copy: all checks passed")
		quit(0)
		return
	printerr("test_forecast_copy: %d check(s) failed" % _failures.size())
	quit(1)
