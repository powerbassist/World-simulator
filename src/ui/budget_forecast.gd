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
##     once per lever move; with a budget drafted, the frame that begins the
##     round copies the state once, "now" and then "proposed" both start from
##     that copy, so the effect (effect()) never subtracts paths that started
##     in different months;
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
## The state this round's two jobs start from, while the draft's is still to run after the "now" now running.
var _paired = null
## What the draft _effect_key does against no change (_difference()).
var _effect := {}
var _effect_key := ""
## state_changed() counted, and the count the draft's job and the effect on screen were begun at.
var _stamp := 0
var _job_stamp := 0
var _effect_stamp := 0
## Forecasts landed, counted: a page that draws from them (economy_panel.gd) redraws when it moves (mark()).
var landed := 0
## Another page that draws from this forecast (the Economy page, which shares Finances'): it advances while either shows.
var viewer: Control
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
	_stamp += 1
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
	# An effect computed before the state moved is another month's answer: not to be shown again, and due.
	if _effect_stamp != _stamp:
		_effect = {}
		_effect_key = ""
		_proposed_due = true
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
	if _state == null or not (get_parent().is_visible_in_tree() or (viewer != null and viewer.is_visible_in_tree())):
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
		var began := false
		if _job == null:
			if not _begin():
				return
			began = true
		# A world copy made in _begin() is this frame's share.
		if (ran or began) and Time.get_ticks_usec() - start >= budget_usec:
			return
		Budget.projection_step(_job)
		ran = true
		if Budget.projection_done(_job):
			if _job_key == "":
				_now = _job.path
			else:
				_proposed = _job.path
				_proposed_key = _job_key
				# This job's state is "now"'s: the round's one copy, or the live state, unmoved since "now" was begun.
				_effect = _difference(_now, _proposed)
				_effect_key = _job_key
				_effect_stamp = _job_stamp
			landed += 1
			_job = null
			settled.emit()
			return  # the next job opens with its world copy: not on top of this frame's units


## "now" first, always. With the draft due too, the state is copied here, once and alone in its frame, and both jobs
## start from that copy: two futures of one state, and no frame pays two world copies (pass 2 on #502). The paired
## draft runs next, so months closing faster than a projection cannot starve it (review pass 1).
func _begin() -> bool:
	var wanted: bool = _want_key != "" and _quiet == 0 and (_proposed_due or _proposed_key != _want_key)
	if _paired != null:
		_job = _proposed_job(_paired)
		_job_key = _want_key
		_paired = null
		return true
	if _now_due:
		_now_due = false
		_job_key = ""
		var base = _state
		if wanted:
			_proposed_due = false
			_job_stamp = _stamp
			base = _state.duplicate_state()
			_paired = base
		_job = Budget.projection(base, {}, _months, _loader)
		return true
	if wanted:
		_proposed_due = false
		_job_stamp = _stamp
		_job_key = _want_key
		_job = _proposed_job(_state)
		return true
	return false


## The proposed budget's projection from `base`: the drafted levers through Budget.projection(), and the drafted
## share moves, if any, on a copy of the state it starts from.
func _proposed_job(base = null):
	var pending := _want.duplicate()
	var moves: Array = pending.get(MOVES_KEY, [])
	pending.erase(MOVES_KEY)
	var from = _state if base == null else base
	var job = Budget.projection(from, pending, _months, _loader)
	if not moves.is_empty():
		# ONE copy (QA's RECORD on #278: a pre-copy then the job's own was two world
		# copies in a frame): the job's first step done here, by Budget.projection_step's
		# own helper, then the moves on that copy, after the levers as Commit books.
		job.sim = Budget.projection_copy(from, pending)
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
	var now_mark := UPDATING if now_updating() else ""
	var proposed_mark := now_mark if _want_key == "" \
		else (UPDATING if not mine.is_empty() and (_proposed_due or _job != null) else "")
	for key in now_texts.keys():
		out[key] = [now_texts[key] + now_mark, proposed_texts[key] + proposed_mark]
	return out


## A "now" forecast is on screen and a newer one is on its way.
func now_updating() -> bool:
	return not _now.is_empty() and (_now_due or (_job != null and _job_key == ""))


## "now" has a finished path: the vote sheet reads "computing ..." until then.
func now_ready() -> bool:
	return not _now.is_empty()


## The range `months` ahead (1 to the forecast's reach; a vote beyond it reads the last month): key -> {lo, hi, places},
## growth and unemployment in points, debt in points of GDP; {} before any projection has finished. The fan of the Economy
## page's charts and its vote sheet read this, and Finances' rows are the same rule at the last month.
func vote_range(ns, months: int) -> Dictionary:
	var out := {}
	if _now.is_empty() or months < 1:
		return out
	var values := _values_at(ns, _now, mini(months, _months))
	for key in values:
		out[key] = {"lo": values[key][0] - values[key][1], "hi": values[key][0] + values[key][1], "places": values[key][2]}
	return out


## The same range, as the rows print it: key -> "1.05 to 1.62%", or COMPUTING.
func vote_texts(ns, months: int) -> Dictionary:
	if _now.is_empty():
		return _texts(ns, _now)
	var out := {}
	var values := _values_at(ns, _now, mini(maxi(months, 1), _months))
	for key in values:
		out[key] = _forecast_text(values[key][0], values[key][1], values[key][2])
	return out


## What the drafted budget does against no change, or {} until its own two projections have landed. See _difference().
func effect() -> Dictionary:
	return _effect if _want_key != "" and _effect_key == _want_key else {}


## What the drafted or tabled bill does against no change on month `months` (1 to the reach, a later one reads the last):
## vote_range's keys, in points; {} until effect() has landed.
func effect_at(months: int) -> Dictionary:
	var e := effect()
	var out := {}
	if e.is_empty() or months < 1:
		return out
	for pair in [["proj_growth", "growth"], ["proj_unemployment", "unemployment"], ["proj_debt", "debt"]]:
		var series: PackedFloat64Array = e.get("series", {}).get(pair[1], PackedFloat64Array())
		if series.is_empty():
			return {}
		out[pair[0]] = series[mini(months, series.size()) - 1]
	return out


func is_set_up() -> bool:
	return _state != null


## Nothing run or running yet.
func is_idle() -> bool:
	return _job == null and _paired == null and _now.is_empty()


## What a page drawing from this forecast redraws on: a landing, an update on its way, or another bill asked for.
func mark() -> String:
	return "%d/%s/%s/%d" % [landed, now_updating(), updating(), _want_key.hash()]


## A newer projection than the one on screen is on its way.
func updating() -> bool:
	if _want_key == "":
		return not _now.is_empty() and (_now_due or (_job != null and _job_key == ""))
	return not effect().is_empty() and (_proposed_due or _job != null or _paired != null)


## The "now" forecast's ranges as numbers, key -> [low, high]; {} before any projection has finished.
func bounds(ns) -> Dictionary:
	var out := {}
	if _now.is_empty():
		return out
	var values := _values(ns, _now)
	for key in values:
		out[key] = [values[key][0] - values[key][1], values[key][0] + values[key][1]]
	return out


static func gdp_text(pct: float) -> String:
	if absf(pct) < 0.05:
		return Strings.t("GDP in 2 years: no visible effect")
	return Strings.t("GDP in 2 years: %s%% against no change") % Num.fs(pct, 1)


## Proposed against no change, month by month, in points: "series" {growth, unemployment, debt}, and the figure each
## chart is read with -- growth's mean over year 1, unemployment's largest month, debt at the last month; "gdp" is
## GDP's level at the last month, in percent.
func _difference(base: Array, mine: Array) -> Dictionary:
	if mine.is_empty() or mine.size() != base.size():
		return {}  # a failed or short path: the head says it is computing
	var series := {}
	for pair in [["growth", "growth_annual_pct"], ["unemployment", "unemployment_pct"], ["debt", "debt_to_gdp_pct"]]:
		var months := PackedFloat64Array()
		for i in mine.size():
			months.append(float(mine[i][pair[1]]) - float(base[i][pair[1]]))
		series[pair[0]] = months
	var year1 := 0.0
	var first := mini(12, mine.size())
	for i in first:
		year1 += series["growth"][i]
	var peak := 0.0
	for v in series["unemployment"]:
		if absf(v) > absf(peak):
			peak = v
	return {"growth": year1 / maxf(first, 1.0), "unemployment": peak, "debt": series["debt"][mine.size() - 1], "series": series,
		"gdp": (float(mine[-1]["gdp_eur_bn"]) / float(base[-1]["gdp_eur_bn"]) - 1.0) * 100.0}


func _texts(ns, path: Array) -> Dictionary:
	if path.is_empty():
		return {"proj_growth": tr(COMPUTING), "proj_unemployment": tr(COMPUTING), "proj_debt": tr(COMPUTING)}
	var out := {}
	var values := _values(ns, path)
	for key in values:
		out[key] = _forecast_text(values[key][0], values[key][1], values[key][2])
	return out


## The last month of `path`, key -> [value, half-width, decimals].
func _values(ns, path: Array) -> Dictionary:
	return _values_at(ns, path, _months)


## Month `months` of `path` (the horizon's own when it is the horizon), key -> [value, half-width, decimals].
func _values_at(ns, path: Array, months: int) -> Dictionary:
	var last: Dictionary = path[clampi(months, 1, path.size()) - 1]
	var band := half_width_at(_forecast_half_width(ns), months, _months)
	# The debt ratio gets a band too, and the screenshot pass is what asked for it: one
	# point figure between two ranges read as a row somebody forgot rather than as a
	# stock behaving differently. The half-width is the same uncertainty carried through
	# the DENOMINATOR -- `band` points of growth a year for two years moves GDP by about
	# that much twice over, and the ratio with it -- so it is derived from the same
	# number rather than being a second guess.
	var years: float = float(months) / 12.0
	return {
		"proj_growth": [float(last["growth_annual_pct"]), band, 1],
		"proj_unemployment": [float(last["unemployment_pct"]), band * C.OKUN, 2],
		"proj_debt": [float(last["debt_to_gdp_pct"]), band * years * float(last["debt_to_gdp_pct"]) / 100.0, 1],
	}


## The half-width `months` ahead of a `horizon`-month forecast, the ONE place the rule is written (N1, the author's pick of
## 2026-12-11, docs/design/v5.4-economy.md section 5): `sigma` x sqrt(months / horizon). At the horizon it is `sigma` whole,
## so Finances' rows (the last month) are what they were and the Economy page agrees with them at 24 months by construction;
## nearer, it narrows, and never to a point. Unemployment and debt carry it through their own two formulas (_values_at).
static func half_width_at(sigma: float, months: int, horizon: int) -> float:
	return sigma * sqrt(float(maxi(months, 0)) / float(maxi(horizon, 1)))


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
