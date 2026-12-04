extends Node

## The budget window's 24-month forecast, off the frame -- V5.1-0a, and the V5.0
## play gate's "budget levers are broken or freeze the game". The levers were
## never broken: every lever move, and every month end with the window open, ran
## two Budget.project() calls of the real model inside one frame (~5 s each at
## 41 nations, D14). Here each projection runs as Budget.projection() units under
## a frame budget, the panel's levers and books answer at once, and the three
## forecast rows follow.
##
## The numbers are the projection's own -- the real model, every nation, all 24
## months, to the last bit (tests/test_budget_forecast.gd) -- so nothing here is
## an estimate. What changes is WHEN the player sees them:
##   - "now" is projected once per change of state (a month, a command), not
##     once per lever move; with a budget drafted, "proposed" is copied off the
##     state in the same frame and runs next, so the effect row (growth_lines())
##     never subtracts paths that started in different months;
##   - "proposed" waits until the levers have been still for QUIET_FRAMES, so a
##     drag projects once, at its end, whatever moved the lever (drag, wheel,
##     keys -- not every one of them ends in drag_ended);
##   - with nothing edited, "proposed" is "now", and the column repeats it;
##   - a projection begun before a change finishes and is shown, marked as
##     updating, while the next one runs. Restarting on every change would never
##     finish at speed 3, where a month closes faster than a projection does.
## A child of the panel and so inside the windows: closed, it waits; while a
## month closes (month_runner.gd stops the windows' processing) it waits too.

const Budget = preload("res://src/sim/budget.gd")
const C = preload("res://src/sim/economy_constants.gd")
const CycleK = preload("res://src/sim/cycle_constants.gd")
const Num = preload("res://src/ui/num.gd")
const Strings = preload("res://src/ui/strings.gd")
const Sectors = preload("res://src/sim/sectors.gd")

## The key under which the Budget's drafted share moves ride the pending it wants
## projected (V5.3 a + b, #278): not a Budget.commit() key, so it is taken off and the
## moves applied to a copy of the state before the projection runs.
const MOVES_KEY := "_share_moves"

## A settled forecast's rows changed: the panel redraws them.
signal settled

## Projection per frame, alongside the panel's own refresh: a 60 Hz frame keeps
## room for the draw. One unit is at most ~30 ms (a projected month's costliest
## system whole), so a frame can run past this by one unit, never by a month.
const FRAME_BUDGET_USEC := 10000
## A quarter second at 60 Hz with no lever moving: the drag is over.
const QUIET_FRAMES := 15
const COMPUTING := "computing ..."  # i18n: msgid
const UPDATING := " ..."

var _state
var _loader
var _months := 0
var _now: Array = []
var _now_due := true
var _proposed: Array = []
var _proposed_key := ""
var _proposed_due := false
## The panel's pending as JSON, or "" while nothing is edited; and the pending.
var _want_key := ""
var _want: Dictionary = {}
var _quiet := 0
## The draft's job copied in the same frame as the "now" now running; it runs next.
var _paired = null
## What the draft _effect_key does against no change: {"y1", "y2", "gdp"}.
var _effect := {}
var _effect_key := ""
var _job = null              # Budget.ProjectionJob while one runs
var _job_key := ""           # "" for "now", else the pending it projects
## The frame the panel redrew in -- want() is its refresh's call: that frame has
## spent its share (two ~19 ms previews), and the projection waits one frame.
var _yield_frame := -1


func setup(state, loader, months: int) -> void:
	_state = state
	_loader = loader
	_months = months
	_now = []
	_now_due = true
	_proposed = []
	_proposed_key = ""
	_want_key = ""
	_job = null
	_paired = null
	_effect = {}
	_effect_key = ""


## The state moved (the panel's mark_dirty): both forecasts are due again, and
## stay on screen until they are replaced.
func state_changed() -> void:
	_now_due = true
	_proposed_due = true


## What the panel proposes now. `edited` false: nothing pending, "proposed" is "now".
func want(pending: Dictionary, edited: bool) -> void:
	_yield_frame = Engine.get_process_frames()
	var key := JSON.stringify(pending, "", true, true) if edited else ""
	if key == _want_key:
		return
	_want_key = key
	_want = pending.duplicate(true)
	_quiet = QUIET_FRAMES
	# A projection of a budget the player has already moved past answers nothing.
	if _job != null and _job_key != "":
		_job = null
	_paired = null


func busy() -> bool:
	return _job != null or _paired != null or _now_due or (_want_key != "" and (_proposed_due or _proposed_key != _want_key))


func now_path() -> Array:
	return _now


func proposed_path() -> Array:
	return _proposed if _want_key != "" and _proposed_key == _want_key else []


## Every projection due, now, in this frame -- for a test or a tool that reads the
## rows synchronously (tools/screenshot.gd photographing the budget window).
func drain() -> void:
	_quiet = 0
	while busy() and _state != null:
		_advance(1 << 62)


func _process(_delta: float) -> void:
	if _state == null or not get_parent().is_visible_in_tree():
		return
	if _yield_frame == Engine.get_process_frames():
		_yield_frame = -1
		return
	if _quiet > 0:
		_quiet -= 1
	_advance(FRAME_BUDGET_USEC)


func _advance(budget_usec: int) -> void:
	var start := Time.get_ticks_usec()
	var ran := false
	while true:
		if _job == null and not _begin():
			return
		if ran and Time.get_ticks_usec() - start >= budget_usec:
			return
		Budget.projection_step(_job)
		ran = true
		if Budget.projection_done(_job):
			if _job_key == "":
				_now = _job.path
			else:
				_proposed = _job.path
				_proposed_key = _job_key
				# "now" was begun from this job's state: it goes first, and this one was copied beside it or since.
				_effect = _difference(_now, _proposed)
				_effect_key = _job_key
			_job = null
			settled.emit()


## "now" first, always, and the draft with it: its copy is taken in the same call, so the two paths are one state's
## two futures. A paired draft runs next, so months closing faster than a projection cannot starve it (review pass 1).
func _begin() -> bool:
	var wanted: bool = _want_key != "" and _quiet == 0 and (_proposed_due or _proposed_key != _want_key)
	if _paired != null:
		_job = _paired
		_job_key = _want_key
		_paired = null
		return true
	if _now_due:
		_now_due = false
		_job_key = ""
		_job = Budget.projection(_state, {}, _months, _loader)
		if wanted:
			_proposed_due = false
			_paired = _proposed_job()
			if _paired.sim == null:
				Budget.projection_step(_paired)  # the copy, now
		return true
	if wanted:
		_proposed_due = false
		_job_key = _want_key
		_job = _proposed_job()
		return true
	return false


## The proposed budget's projection: the drafted levers through Budget.projection(),
## and the drafted share moves, if any, on a copy of the state it starts from.
func _proposed_job():
	var pending := _want.duplicate()
	var moves: Array = pending.get(MOVES_KEY, [])
	pending.erase(MOVES_KEY)
	var job = Budget.projection(_state, pending, _months, _loader)
	if not moves.is_empty():
		# ONE copy (QA's RECORD on #278: a pre-copy then the job's own was two world
		# copies in a frame): the job's first step done here, by Budget.projection_step's
		# own helper, then the moves on that copy, after the levers as Commit books.
		job.sim = Budget.projection_copy(_state, pending)
		for m in moves:
			Sectors.move_share(job.sim.player(), _loader, String(m["line"]), String(m["from"]), String(m["to"]), float(m["amount"]))
	return job


## The three forecast rows, key -> [now, proposed] text: a range from the last
## finished path, marked while a newer one computes, or COMPUTING before any.
func rows(ns) -> Dictionary:
	var out := {}
	var now_texts := _texts(ns, _now)
	var mine: Array = proposed_path()
	var proposed_texts := now_texts if _want_key == "" else _texts(ns, mine)
	var now_mark := UPDATING if not _now.is_empty() and (_now_due or (_job != null and _job_key == "")) else ""
	var proposed_mark := now_mark if _want_key == "" \
		else (UPDATING if not mine.is_empty() and (_proposed_due or _job != null) else "")
	for key in now_texts.keys():
		out[key] = [now_texts[key] + now_mark, proposed_texts[key] + proposed_mark]
	return out


## The growth forecast's three rows: the draft's effect on growth, on GDP, and the trend alone (no change). The first
## two are "" with nothing drafted.
func growth_lines(ns) -> Array:
	var pair: Array = rows(ns)["proj_growth"]
	var trend: String = Strings.t("(trend alone: %s)") % pair[0]
	if _want_key == "":
		return ["", "", trend]
	if _effect_key != _want_key:
		return [Strings.t("Effect of this budget: computing ..."), Strings.t("GDP in 2 years: computing ..."), trend]
	var mark := UPDATING if _proposed_due or _job != null else ""
	return [effect_text(_effect["y1"], _effect["y2"]) + mark, gdp_text(_effect["gdp"]) + mark, trend]


## One decimal, and a difference that rounds to nothing says so: never "+0.0 pt".
static func effect_text(y1: float, y2: float) -> String:
	var none1 := absf(y1) < 0.05
	var none2 := absf(y2) < 0.05
	if none1 and none2:
		return Strings.t("Effect of this budget: no visible effect")
	if none1:
		return Strings.t("Effect of this budget: no visible effect in year 1, %s pt in year 2") % Num.fs(y2, 1)
	if none2:
		return Strings.t("Effect of this budget: %s pt in year 1, no visible effect in year 2") % Num.fs(y1, 1)
	return Strings.t("Effect of this budget: %s pt in year 1, %s pt in year 2") % [Num.fs(y1, 1), Num.fs(y2, 1)]


static func gdp_text(pct: float) -> String:
	if absf(pct) < 0.05:
		return Strings.t("GDP in 2 years: no visible effect")
	return Strings.t("GDP in 2 years: %s%% against no change") % Num.fs(pct, 1)


## Proposed against no change: the mean growth difference of months 1-12 and 13-24, in points, and GDP's level at the
## last month, in percent.
func _difference(base: Array, mine: Array) -> Dictionary:
	var years := [0.0, 0.0]
	for i in mine.size():
		years[0 if i < 12 else 1] += float(mine[i]["growth_annual_pct"]) - float(base[i]["growth_annual_pct"])
	return {"y1": years[0] / 12.0, "y2": years[1] / maxf(mine.size() - 12, 1.0),
		"gdp": (float(mine[-1]["gdp_eur_bn"]) / float(base[-1]["gdp_eur_bn"]) - 1.0) * 100.0}


func _texts(ns, path: Array) -> Dictionary:
	if path.is_empty():
		return {"proj_growth": tr(COMPUTING), "proj_unemployment": tr(COMPUTING), "proj_debt": tr(COMPUTING)}
	var last: Dictionary = path[-1]
	var band := _forecast_half_width(ns)
	# The debt ratio gets a band too, and the screenshot pass is what asked for it: one
	# point figure between two ranges read as a row somebody forgot rather than as a
	# stock behaving differently. The half-width is the same uncertainty carried through
	# the DENOMINATOR -- `band` points of growth a year for two years moves GDP by about
	# that much twice over, and the ratio with it -- so it is derived from the same
	# number rather than being a second guess.
	var years: float = float(_months) / 12.0
	return {
		"proj_growth": _forecast_text(float(last["growth_annual_pct"]), band, 1),
		"proj_unemployment": _forecast_text(float(last["unemployment_pct"]), band * C.OKUN, 2),
		"proj_debt": _forecast_text(float(last["debt_to_gdp_pct"]),
			band * years * float(last["debt_to_gdp_pct"]) / 100.0, 1),
	}


## V1.6a. A PROJECTION IS EXACT AND A FORECAST IS NOT, and these three rows print the
## second while the model computes the first. (Moved here from the Budget tab with
## the rows at V5.1-0a, verbatim; the Books page reads it since that tab retired.)
##
## Budget.project() runs the real model on a copy, so the number it returns is what will
## happen to the last digit -- tests/test_budget.gd asserts it to 1e-9, and V1.6a's
## business cycle reproduces there exactly because it is a pure function of the clock.
## Printing that to two decimals would hand the player a perfect two-year forecast of a
## recession they are supposed to be judged on not having prevented, which is
## docs/tiers/v1.md section 6's mechanic thrown away at the last surface.
##
## src/ui/poll_noise.gd already solved this problem from the other side and its
## reasoning transfers word for word: an approval figure is a PUBLISHED POLL and must
## not be readable exactly, so the model never stores a fuzzed number and the panel
## fuzzes it the moment it renders one. A government growth forecast is a published
## figure in exactly the same sense.
##
## It is a RANGE rather than a nudged point, and that is the one place this departs from
## poll_noise. A nudge invents an error with a sign the model has no basis for; a band
## states the uncertainty and contains the truth. It also costs no hash at all -- the
## half-width is derived, so there is nothing to keep stable across repaints and nothing
## to serialise, which are the two properties poll_noise.gd needed its hash for.
##
## THE SAME HALF-WIDTH IS APPLIED TO BOTH COLUMNS, and that is what keeps this panel
## usable. Its whole job is now-against-proposed, so an independent error on each side
## would fuzz the comparison the player is actually making. One band means the
## DIFFERENCE between the two columns stays exact while the LEVEL is honest about being
## a forecast -- which is also true of real forecasters, whose bias moves both scenarios
## together.
func _forecast_half_width(ns) -> float:
	if ns == null:
		return 0.0
	# One standard deviation of the cycle's own contribution to growth. Derived from
	# the constant and the nation's measured volatility rather than chosen, so a
	# quieter country gets a tighter band without a second number to tune.
	return CycleK.CYCLE_AMPLITUDE_PCT * float(ns.cycle_amplitude_rel)


## "1.05 to 1.62%". An en dash would read as a minus sign against a negative growth
## figure, which is exactly the forecast the player most needs to read correctly.
func _forecast_text(value: float, half_width: float, places: int) -> String:
	if half_width <= 0.0:
		return "%s%%" % Num.f(value, places)
	return tr("%s to %s%%") % [Num.f(value - half_width, places), Num.f(value + half_width, places)]
