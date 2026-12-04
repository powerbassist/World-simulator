extends SceneTree

## Headless test: godot --headless --script res://tests/test_budget_forecast.gd
## Non-zero exit on any failure.
##
## V5.1-0a: the budget window's 24-month forecast runs off the frame
## (src/ui/budget_forecast.gd). The V5.0 play gate scored it as "budget levers
## are broken or freeze the game": every lever move ran two Budget.project()
## calls of the real model inside one frame, ~10 s at 41 nations. What must hold:
##
##   - the panel draws its levers and books without projecting -- the forecast
##     rows say they are computing, and one frame advances the projection only
##     a slice of the way;
##   - what the forecast finally shows IS Budget.project(), to the last bit, for
##     "now" and for the proposed budget (the Tax Code draft merged in);
##   - a lever being moved projects nothing until the levers have been still,
##     however they were moved;
##   - a change of state keeps the last forecast on screen, marked as updating,
##     rather than blanking it;
##   - a closed panel computes nothing, and a new game drops the old one's job.

const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const FinancesPanel = preload("res://src/ui/finances_panel.gd")
const FinanceDraft = preload("res://src/ui/finance_draft.gd")
const Budget = preload("res://src/sim/budget.gd")
const Forecast = preload("res://src/ui/budget_forecast.gd")
const Num = preload("res://src/ui/num.gd")
const WorldMonth = preload("res://src/sim/world_month.gd")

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
	_state = GameState.new_game(_loader, "FRA")
	_panel = FinancesPanel.new()
	root.add_child(_panel)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 2:
		return false
	_panel.setup(_state, _loader)
	_panel.show()
	var forecast = _panel._forecast
	_check_the_panel_draws_without_projecting(forecast)
	_check_the_forecast_is_the_projection(forecast)
	_check_a_lever_waits_for_quiet(forecast)
	_check_a_state_change_keeps_the_last_forecast(forecast)
	_check_a_closed_panel_waits(forecast)
	_check_a_commit_marks_the_forecast_due(forecast)
	_check_a_revert_projects_nothing(forecast)
	_check_proposed_lands_while_months_keep_closing(forecast)
	_check_the_effect_of_the_draft(forecast)
	_check_the_effect_is_taken_from_one_state(forecast)
	_check_a_new_game_drops_the_job(forecast)
	_check_a_dropped_projection_is_freed()
	_finish()
	return true


func _check_the_panel_draws_without_projecting(forecast) -> void:
	_redraw()
	if not forecast.busy() or not forecast.now_path().is_empty():
		_fail("the panel's first draw projected inside the call")
	if not String(_cell(0)).contains(Forecast.COMPUTING):
		_fail("the forecast row reads '%s' before any projection ran, not computing" % _cell(0))
	# Twice: the frame the panel redrew in yields (budget_forecast.gd), the next
	# runs a slice.
	forecast._process(0.0)
	forecast._process(0.0)
	if forecast._job == null:
		_fail("the frame after the panel's draw began no projection")
	if not forecast.busy():
		_fail("one frame ran a whole 24-month projection -- the freeze, moved one frame later")


func _check_the_forecast_is_the_projection(forecast) -> void:
	forecast.drain()
	if forecast.busy():
		_fail("drain() returned with the forecast still computing")
	if _json(forecast.now_path()) != _json(Budget.project(_state, {}, FinancesPanel.PROJECTION_MONTHS, _loader)):
		_fail("the forecast's 'now' path is not Budget.project()'s")
	_redraw()
	var cell := String(_cell(0))
	if cell.contains(Forecast.COMPUTING) or cell.contains(Forecast.UPDATING):
		_fail("a finished forecast still reads '%s'" % cell)
	# Nothing edited: the proposed column is the current budget's own forecast.
	if _cell(1) != _cell(0):
		_fail("with nothing edited the proposed forecast reads '%s' against '%s'" % [
			_cell(1), _cell(0)])


func _check_a_lever_waits_for_quiet(forecast) -> void:
	_draft_line("health", 1.0)
	_redraw()
	forecast._process(0.0)
	if forecast._job != null:
		_fail("a lever still moving started a projection")
	if not String(_cell(1)).contains(Forecast.COMPUTING):
		_fail("the proposed forecast reads '%s' for a budget not yet projected" % _cell(1))
	for _i in range(Forecast.QUIET_FRAMES + 1):
		forecast._process(0.0)
	if forecast._job == null and forecast.busy():
		_fail("the levers were still for %d frames and no projection began" % Forecast.QUIET_FRAMES)
	forecast.drain()
	var pending: Dictionary = _panel._draft.pending()
	if _json(forecast.proposed_path()) != _json(Budget.project(_state, pending, FinancesPanel.PROJECTION_MONTHS, _loader)):
		_fail("the forecast's proposed path is not Budget.project() of the page's draft")


func _check_a_state_change_keeps_the_last_forecast(forecast) -> void:
	_panel.mark_dirty()
	if not forecast.busy():
		_fail("a change of state left the forecast settled")
	if forecast.now_path().is_empty():
		_fail("a change of state blanked the last forecast")
	_redraw()
	if not String(_cell(0)).ends_with(Forecast.UPDATING):
		_fail("the last forecast is shown as '%s', not marked as updating" % _cell(0))


func _check_a_closed_panel_waits(forecast) -> void:
	forecast.drain()
	_panel.mark_dirty()
	_panel.hide()
	forecast._process(0.0)
	if forecast._job != null:
		_fail("a closed panel began a projection")
	_panel.show()
	# Twice, for the yield after the panel's last draw (see the first check).
	forecast._process(0.0)
	forecast._process(0.0)
	if forecast._job == null:
		_fail("the reopened panel did not resume its forecast")


## Review pass 1: a commit changes the budget the forecast was projected from,
## and the panel's own commit must say so -- not show the old budget's future,
## unmarked, until the next month.
func _check_a_commit_marks_the_forecast_due(forecast) -> void:
	forecast.drain()
	_panel._on_table()
	if not forecast.busy():
		_fail("a commit left the forecast settled on the budget before it")
	_redraw()
	if not String(_cell(0)).ends_with(Forecast.UPDATING):
		_fail("after a commit the old forecast is shown as '%s', not marked as updating" % _cell(0))


## V5.1-d2 (D14, someday's "Revert re-projects now on an unchanged state"): Revert
## throws the edit away and moves no state, so the forecast on screen stands --
## it cost ~5 s of background work at 41 nations to re-project the same future.
func _check_a_revert_projects_nothing(forecast) -> void:
	forecast.drain()
	_panel._on_discard()
	if forecast.busy():
		_fail("Revert, with no state moved, set the forecast projecting again")


## Review pass 1: at speed 3 a month closes faster than a projection does, so
## "now" is due again every time it lands. The proposed budget must still get
## its turn -- here a month end lands with every finished projection, and the
## proposed forecast has to appear within two.
func _check_proposed_lands_while_months_keep_closing(forecast) -> void:
	forecast.drain()
	_draft_line("education", 0.5)
	_redraw()
	forecast._quiet = 0
	var settles := [0]
	var month_end := func() -> void:
		settles[0] += 1
		forecast.state_changed()
	forecast.settled.connect(month_end)
	forecast.state_changed()
	while settles[0] < 2 and forecast.proposed_path().is_empty():
		forecast._advance(Forecast.FRAME_BUDGET_USEC)
	forecast.settled.disconnect(month_end)
	if forecast.proposed_path().is_empty():
		_fail("with a month closing on every finished projection, the proposed forecast never landed")


## G9 (the V5.3 closing gate's pain 2): +9 bn a year to infrastructure left the month-24 growth range where it was.
## The row says what the draft does against no change: mean growth in each year and GDP's level at month 24.
func _check_the_effect_of_the_draft(forecast) -> void:
	# A fresh game: the commit check above left a bill before the Assembly, and the page prices the whole bill.
	_state = GameState.new_game(_loader, "FRA")
	_panel.setup(_state, _loader)
	_redraw()
	forecast.drain()
	var none: Array = forecast.growth_lines(_state.player())
	if none[0] != "" or none[1] != "" or not String(none[2]).begins_with("(trend alone: "):
		_fail("with nothing drafted the growth rows read %s, not the trend line alone" % [none])
	if _panel._growth_effect.text != "" or _panel._growth_gdp.text != "" or _panel._growth_trend.get_index() != 1:
		_fail("with nothing drafted the page's growth rows are not the heading and the trend line")
	var tall: float = _panel._growth.get_combined_minimum_size().y
	var by: float = 9.0 / float(_state.player().gdp_eur_bn) * 100.0
	for sign in [1.0, -1.0]:
		_panel._on_discard()
		_draft_line("infrastructure", by * sign)
		forecast.drain()
		var base := Budget.project(_state, {}, FinancesPanel.PROJECTION_MONTHS, _loader)
		var mine := Budget.project(_state, _panel._draft.pending(), FinancesPanel.PROJECTION_MONTHS, _loader)
		var years := [0.0, 0.0]
		for i in FinancesPanel.PROJECTION_MONTHS:
			years[int(i / 12)] += (float(mine[i]["growth_annual_pct"]) - float(base[i]["growth_annual_pct"])) / 12.0
		var gdp: float = (float(mine[-1]["gdp_eur_bn"]) / float(base[-1]["gdp_eur_bn"]) - 1.0) * 100.0
		if absf(years[0]) < 0.05 or signf(years[0]) != sign or signf(gdp) != sign:
			_fail("9 bn on infrastructure (%s) measures %s pt, GDP %s%% -- the check has nothing to read" % [sign, years, gdp])
		_redraw()
		var lines: Array = forecast.growth_lines(_state.player())
		var said: String = "Effect of this budget: %s pt in year 1" % Num.fs(years[0], 1)
		if not String(lines[0]).begins_with(said):
			_fail("the effect row reads '%s', not '%s ...'" % [lines[0], said])
		if absf(years[1]) < 0.05 and not String(lines[0]).ends_with("no visible effect in year 2"):
			_fail("a year-2 effect that rounds to nothing reads '%s'" % lines[0])
		if String(lines[1]) != "GDP in 2 years: %s%% against no change" % Num.fs(gdp, 1):
			_fail("the GDP row reads '%s' for %s%%" % [lines[1], gdp])
		if _panel._growth_effect.text != lines[0] or _panel._growth_gdp.text != lines[1]:
			_fail("the page's growth rows read '%s' / '%s'" % [_panel._growth_effect.text, _panel._growth_gdp.text])
		# One height drafted or not, or a draft would push the table down.
		if _panel._growth.get_combined_minimum_size().y != tall:
			_fail("a draft changes the growth rows' height, %s to %s px" % [tall, _panel._growth.get_combined_minimum_size().y])
	_panel._on_discard()


## The two projections take their turns across frames, and paths carry no dates: the effect must be the difference of
## two paths from ONE state, or a month closing between them prints a month of growth as the budget's effect.
func _check_the_effect_is_taken_from_one_state(forecast) -> void:
	_panel._on_discard()
	_draft_line("infrastructure", 0.31)
	forecast.drain()
	var expected: Array = forecast.growth_lines(_state.player())
	_panel._on_discard()
	_draft_line("infrastructure", 0.31)
	forecast.state_changed()
	forecast._quiet = 0
	forecast._effect_key = ""  # the drain above left this draft's effect: only the next one answers
	forecast._advance(0)
	for _i in range(2):
		WorldMonth.tick_month(_state, _loader)  # real months close under the round already begun
	forecast.state_changed()
	var seen := ""
	for _i in range(100000):
		forecast._advance(0)
		var line := String(forecast.growth_lines(_state.player())[1])
		if not line.contains("computing"):
			seen = line.trim_suffix(Forecast.UPDATING)
			break
	if seen != String(expected[1]):
		_fail("with the state moving between the two projections the GDP row read '%s', not '%s'" % [seen, expected[1]])


func _check_a_new_game_drops_the_job(forecast) -> void:
	var other = GameState.new_game(_loader, "FRA")
	_panel.setup(other, _loader)
	if forecast._job != null or not forecast.now_path().is_empty():
		_fail("a new game kept the old game's projection")


## Code-review pass: a projection's units must not hold the job they belong to.
## The forecast drops a job whenever the levers move past it or a game loads,
## and a job that a unit keeps alive keeps its whole copy of the game with it --
## one more state copy leaked per abandoned projection.
func _check_a_dropped_projection_is_freed() -> void:
	var job = Budget.projection(_state, {}, FinancesPanel.PROJECTION_MONTHS, _loader)
	for _i in range(6):
		Budget.projection_step(job)
	var ref: WeakRef = weakref(job)
	job = null
	if ref.get_ref() != null:
		_fail("a projection dropped mid-month was never freed -- its units hold it")


## A spending line's row moved in the page's one draft, and the page painted (which hands the forecast its want).
func _draft_line(key: String, by: float) -> void:
	_panel._draft.set_value(FinanceDraft.SPENDING, key, _panel._draft.value(FinanceDraft.SPENDING, key) + by)
	_panel._paint_due = true
	_panel._process(0.0)


## The page drawn again, as its own frame does.
func _redraw() -> void:
	_panel._stamp = ""
	_panel._dirty = true
	_panel._process(0.0)


## The growth range's cell, "now" (0) or "with the draft" (1), as the ranges row prints it.
func _cell(column: int) -> String:
	return String((_panel._forecast.rows(_state.player()).get("proj_growth", ["", ""]) as Array)[column])


func _json(path: Array) -> String:
	return JSON.stringify(path, "", true, true)


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_budget_forecast: all checks passed")
		quit(0)
		return
	for message in _failures:
		printerr(message)
	printerr("test_budget_forecast: %d check(s) failed" % _failures.size())
	quit(1)
