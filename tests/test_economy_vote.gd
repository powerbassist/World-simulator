extends SceneTree

## Headless test: godot --headless --script res://tests/test_economy_vote.gd
## Non-zero exit on any failure.
##
## The Economy page's vote sheet and the fans of its charts (docs/design/v5.4-economy.md, R2). What must hold:
##
##   - the range's half-width is ONE rule, sigma x sqrt(months / 24): the whole sigma at 24 months (so the page and Finances
##     print the same range there), narrower before, the exact projection at its middle, never a point;
##   - the vote's four states read from Trends.vote_date: 1 to 24 months away, beyond the forecast, this month, and a last
##     term (the date is the end of the term, and the sheet does not call it a vote);
##   - the figures say "computing ..." until the forecast has landed, and the fan is not drawn;
##   - the fan's two ends are inside the chart's axis and its right edge is the plot's; the opening (one point) still draws it;
##   - the screen's one filled button is on the sheet and asks for Finances.

const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const Forecast = preload("res://src/ui/budget_forecast.gd")
const FinancesPanel = preload("res://src/ui/finances_panel.gd")
const EconomyVote = preload("res://src/ui/economy_vote.gd")
const ChartLine = preload("res://src/ui/chart_line.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const CycleK = preload("res://src/sim/cycle_constants.gd")
const EconomyDoor = preload("res://src/ui/economy_door.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")

var _failures: Array[String] = []
var _loader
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


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 2:
		return false
	var ns = _state.player()
	var forecast := Forecast.new()
	root.add_child(forecast)
	forecast.setup(_state, _loader, EconomyVote.HORIZON)
	if EconomyVote.HORIZON != FinancesPanel.PROJECTION_MONTHS:
		_fail("the vote sheet's horizon %d is not Finances' %d" % [EconomyVote.HORIZON, FinancesPanel.PROJECTION_MONTHS])
	_check_the_rule()
	_check_before_the_forecast_lands(forecast, ns)
	forecast.drain()
	_check_the_range(forecast, ns)
	_check_states(forecast, ns)
	_check_the_sheet(forecast, ns)
	_check_the_fan_in_a_chart()
	_check_door_order()
	_check_the_reference_word()
	forecast.free()
	_finish()
	return true


func _check_the_rule() -> void:
	var sigma := 2.0
	if not is_equal_approx(Forecast.half_width_at(sigma, 24, 24), sigma):
		_fail("the half-width at the horizon is not sigma")
	if not is_equal_approx(Forecast.half_width_at(sigma, 6, 24), sigma * 0.5):
		_fail("the half-width at a quarter of the horizon is not half of sigma (a square root)")
	var last := 0.0
	for m in range(1, 25):
		var h := Forecast.half_width_at(sigma, m, 24)
		if h <= last:
			_fail("the half-width does not widen from month %d to %d" % [m - 1, m])
		last = h
	if Forecast.half_width_at(sigma, 0, 24) != 0.0:
		_fail("a vote this month has a range")


func _check_before_the_forecast_lands(forecast, ns) -> void:
	if not forecast.vote_range(ns, 4).is_empty():
		_fail("a range before any projection finished")
	if forecast.now_ready():
		_fail("the forecast is ready before it ran")
	for text in forecast.vote_texts(ns, 4).values():
		if not String(text).contains(Forecast.COMPUTING):
			_fail("a figure before the forecast reads '%s', not computing" % text)
	var r := EconomyVote.read(_state)
	if not EconomyVote.fan(r, forecast, ns, "growth_annual_pct").is_empty():
		_fail("a fan before the forecast landed")


func _check_the_range(forecast, ns) -> void:
	var at24: Dictionary = forecast.vote_range(ns, 24)
	var at4: Dictionary = forecast.vote_range(ns, 4)
	for key in ["proj_growth", "proj_unemployment", "proj_debt"]:
		if not at24.has(key) or not at4.has(key):
			_fail("no range for %s" % key)
			continue
		var wide: Dictionary = at24[key]
		var near: Dictionary = at4[key]
		if not (near["hi"] - near["lo"] > 0.0 and near["hi"] - near["lo"] < wide["hi"] - wide["lo"]):
			_fail("%s: the range at 4 months is not narrower than at 24, and wider than a point" % key)
	# The middle is the exact projection (growth's month 4), as in Finances.
	var middle: float = (at4["proj_growth"]["lo"] + at4["proj_growth"]["hi"]) * 0.5
	if not is_equal_approx(middle, float(forecast.now_path()[3]["growth_annual_pct"])):
		_fail("the range's middle is not the projection's month 4")
	# Past the forecast's reach the last month is read; this month has no range.
	if forecast.vote_range(ns, 36)["proj_growth"] != at24["proj_growth"]:
		_fail("a vote beyond the forecast does not read its last month")
	if not forecast.vote_range(ns, 0).is_empty():
		_fail("a vote this month has a range")
	# Finances prints the last month's range: the same rule, so at 24 months the two are one string.
	var rows: Dictionary = forecast.rows(ns)
	var texts: Dictionary = forecast.vote_texts(ns, 24)
	for key in texts:
		if String(texts[key]) != String(rows[key][0]):
			_fail("%s: the vote sheet at 24 months reads '%s', Finances '%s'" % [key, texts[key], rows[key][0]])
	for text in forecast.vote_texts(ns, 4).values():
		if not String(text).contains(" to "):
			_fail("a landed range reads '%s', not 'a to b'" % text)
	# The cycle's own sigma is the half-width of growth at the horizon.
	var sigma: float = CycleK.CYCLE_AMPLITUDE_PCT * float(ns.cycle_amplitude_rel)
	if not is_equal_approx((at24["proj_growth"]["hi"] - at24["proj_growth"]["lo"]) * 0.5, sigma):
		_fail("growth's half-width at 24 months is not sigma")


func _check_states(forecast, ns) -> void:
	var start := int(_state.year) * 12 + int(_state.month)
	var kinds := {}
	for case in [[0, EconomyVote.Kind.THIS_MONTH], [-3, EconomyVote.Kind.THIS_MONTH], [4, EconomyVote.Kind.WITHIN],
			[24, EconomyVote.Kind.WITHIN], [25, EconomyVote.Kind.BEYOND], [60, EconomyVote.Kind.BEYOND]]:
		_set_vote(ns, start + int(case[0]))
		var r := EconomyVote.read(_state)
		kinds[case[0]] = r
		if int(r["kind"]) != int(case[1]):
			_fail("a vote %d months away reads as kind %d, not %d" % [case[0], r["kind"], case[1]])
		if int(r["ahead"]) != clampi(int(case[0]), 0, 24):
			_fail("a vote %d months away runs the fan %d months" % [case[0], r["ahead"]])
	# The fan: none this month; a mark within the reach; none beyond it, ending on the forecast's last month.
	if not EconomyVote.fan(kinds[0], forecast, ns, "growth_annual_pct").is_empty():
		_fail("a fan on the day of the vote")
	var within := EconomyVote.fan(kinds[4], forecast, ns, "growth_annual_pct")
	if within.is_empty() or String(within["mark"]) != "NEXT VOTE" or int(within["ahead"]) != 4:
		_fail("a vote 4 months away has no mark at the fan's end: %s" % [within])
	var beyond := EconomyVote.fan(kinds[60], forecast, ns, "growth_annual_pct")
	if beyond.is_empty() or String(beyond["mark"]) != "" or int(beyond["ahead"]) != 24:
		_fail("a vote beyond the forecast draws a mark or does not end on its last month: %s" % [beyond])
	if String(EconomyVote.title(kinds[4])).to_lower().find("vote") < 0 or not String(EconomyVote.distance(kinds[4])).contains("4"):
		_fail("the sheet's title and distance do not name the vote and its months: %s / %s (%s, state %d-%d)" % [EconomyVote.title(kinds[4]), EconomyVote.distance(kinds[4]), kinds[4]["vote"], _state.year, _state.month])
	var year_of_vote := str((start + 4 - ((start + 3) % 12 + 1)) / 12)
	if not String(EconomyVote.title(kinds[4])).contains(year_of_vote):
		_fail("the title '%s' does not carry the vote's year %s" % [EconomyVote.title(kinds[4]), year_of_vote])
	if not String(EconomyVote.distance(kinds[60])).contains("36"):
		_fail("a vote 60 months away says '%s', not 36 months further" % EconomyVote.distance(kinds[60]))
	# A last term: the date is the term's end, never "the vote".
	ns.term_limit = 2
	ns.terms_served = 2
	_set_vote(ns, start + 4)
	var last := EconomyVote.read(_state)
	if not bool(last["last_term"]) or EconomyVote.title(last).to_lower().contains("vote"):
		_fail("a last term still calls its end a vote: %s" % EconomyVote.title(last))
	if String(EconomyVote.fan(last, forecast, ns, "growth_annual_pct")["mark"]) != "END OF TERM":
		_fail("a last term's mark is not the end of the term")
	ns.term_limit = 0
	ns.terms_served = 0
	_set_vote(ns, start + 4)


func _check_the_sheet(forecast, ns) -> void:
	var host := VBoxContainer.new()
	root.add_child(host)
	var asked: Array = []
	var body := EconomyVote.sheet(host, _state, forecast, func(id: String) -> void: asked.append(id))
	var filled := body.find_children("*", "Button", true, false).filter(func(b: Node) -> bool: return b.theme_type_variation == UiTheme.PRIMARY)
	if filled.size() != 1:
		_fail("the vote sheet has %d filled buttons, not one" % filled.size())
	else:
		filled[0].pressed.emit()
		if asked != ["finances"]:
			_fail("the filled button asks for %s, not finances" % [asked])
	var ranges := body.find_children("Range", "Label", true, false)
	if ranges.size() != 3:
		_fail("the sheet carries %d ranges, not three" % ranges.size())
	for label in ranges:
		if not String(label.text).contains(" to "):
			_fail("a range on the sheet reads '%s'" % label.text)
	host.free()


## A rebuilt page counts the doors it still has: a filled button on its way out (queued for deletion) is not one, or the
## keyboard comes back one door too far.
func _check_door_order() -> void:
	var host := VBoxContainer.new()
	root.add_child(host)
	var gone := Button.new()
	gone.theme_type_variation = UiTheme.PRIMARY
	host.add_child(gone)
	var door := Button.new()
	door.theme_type_variation = ControlStyle.DOOR
	host.add_child(door)
	gone.queue_free()
	door.grab_focus()
	var place := EconomyDoor.held(host)
	if place != 0:
		_fail("the door that holds the keyboard is place %d, with only one door left (a queued filled button counted)" % place)
	host.free()


## The reference's word sits where no line of the series or of the fan passes and no dot is: on the side of the dash the
## series does not start on, at the opening clear of today's dot (Design's take on #577).
func _check_the_reference_word() -> void:
	var font := ThemeDB.fallback_font
	var cases := {
		"starts on the level, fan up and down": [PackedFloat64Array([7.5, 7.55, 7.62, 7.7, 7.69]), 7.5, 7.41, 7.79],
		"starts above the level": [PackedFloat64Array([2.4, 2.0, 1.4, 1.0, 0.9]), 1.3, 0.2, 2.4],
		"starts below the level": [PackedFloat64Array([0.0, 0.2, 0.5, 0.7, 0.92]), 1.3, 1.8, 2.7],
		"the opening, one point": [PackedFloat64Array([7.69]), 7.5, 7.41, 7.79],
	}
	for name in cases:
		var c: Array = cases[name]
		var chart := ChartLine.new()
		root.add_child(chart)
		chart.size = Vector2(420.0, 180.0)
		var values: PackedFloat64Array = c[0]
		var months: Array = []
		for i in values.size():
			months.append([2029, i + 1])
		chart.setup([{"label": "g", "values": values}], months,
			{"fan": {"ahead": 8, "lo": c[2], "hi": c[3], "places": 1, "mark": "NEXT VOTE", "date": ""}, "min_span": 0.5,
			"ref": {"value": c[1], "text": "structural"}})
		var plot: Rect2 = chart.plot_rect()
		var span := chart._range.y - chart._range.x
		var box: Rect2 = chart.ref_word_box(font, 11, plot, span)
		if box.size == Vector2.ZERO:
			_fail("%s: the reference has no word" % name)
		elif chart.box_hit(box, chart.obstacles_of(plot)):
			_fail("%s: a line or a dot crosses the reference's word %s" % [name, box])
		chart.free()


func _check_the_fan_in_a_chart() -> void:
	var chart := ChartLine.new()
	root.add_child(chart)
	chart.size = Vector2(420.0, 180.0)
	var values := PackedFloat64Array([1.0, 1.2, 1.1, 1.4, 1.3])
	var months: Array = [[2029, 1], [2029, 2], [2029, 3], [2029, 4], [2029, 5]]
	chart.setup([{"label": "g", "values": values}], months,
		{"fan": {"ahead": 4, "lo": -1.5, "hi": 3.5, "places": 1, "mark": "NEXT VOTE", "date": "SEP 2029"}, "min_span": 1.0})
	var f: Dictionary = chart.fan_points()
	var plot: Rect2 = chart.plot_rect()
	if f.is_empty() or not (f["hi"].y >= plot.position.y - 0.01 and f["lo"].y <= plot.end.y + 0.01):
		_fail("the fan's ends are outside the plot: %s in %s" % [f, plot])
	if not (is_equal_approx(f["hi"].x, plot.end.x) and f["today"].x < plot.end.x and f["hi"].y < f["lo"].y):
		_fail("the fan does not run from today's point to the plot's right edge: %s" % [f])
	# Today's point is where the history ends among the slots: 4 of 8 intervals.
	if not is_equal_approx(f["today"].x, plot.position.x + plot.size.x * 0.5):
		_fail("today's point is not 4 of 8 months along: %s" % [f["today"]])
	# The opening: one point and a fan still draw.
	chart.setup([{"label": "g", "values": PackedFloat64Array([1.0])}], [[2029, 1]],
		{"fan": {"ahead": 16, "lo": 0.0, "hi": 2.0, "places": 1, "mark": "NEXT VOTE", "date": ""}})
	if not chart.has_line() or chart.fan_points().is_empty():
		_fail("the opening's fan from one point is not drawn")
	# Without a fan nothing changed: two points, no fan.
	chart.setup([{"label": "g", "values": PackedFloat64Array([1.0])}], [[2029, 1]], {})
	if chart.has_line() or not chart.fan_points().is_empty():
		_fail("a chart with no fan and one point draws")
	chart.free()


## The vote at absolute month `at` (year * 12 + month), on the executive clock, which Trends.vote_date reads for France.
func _set_vote(ns, at: int) -> void:
	var m := (at - 1) % 12 + 1
	var y := (at - m) / 12
	if bool(ns.has_executive):
		ns.next_executive_year = y
		ns.next_executive_month = m
	else:
		ns.next_election_year = y
		ns.next_election_month = m


func _fail(message: String) -> void:
	_failures.append(message)
	printerr("FAIL: " + message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_economy_vote: all checks passed")
		quit(0)
	else:
		printerr("test_economy_vote: %d check(s) failed" % _failures.size())
		quit(1)
