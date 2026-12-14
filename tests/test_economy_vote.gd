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
##   - the screen's one filled button is on the sheet and asks for Finances;
##   - R3: with a bill drafted or before the Assembly each fan is drawn again where the bill moves it on the vote's month,
##     from the ONE forecast Finances holds (it advances while either page shows), with a line that says it; with none, nothing
##     is added and the plot keeps its height.

const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const Forecast = preload("res://src/ui/budget_forecast.gd")
const FinancesPanel = preload("res://src/ui/finances_panel.gd")
const EconomyVote = preload("res://src/ui/economy_vote.gd")
const WindowManager = preload("res://src/ui/window_manager.gd")
const ChartLine = preload("res://src/ui/chart_line.gd")
const ChartBill = preload("res://src/ui/chart_bill.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const CycleK = preload("res://src/sim/cycle_constants.gd")
const EconomyDoor = preload("res://src/ui/economy_door.gd")
const EconomyPanel = preload("res://src/ui/economy_panel.gd")
const FinanceBill = preload("res://src/sim/finance_bill.gd")
const FinanceDraft = preload("res://src/ui/finance_draft.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")
const WorldMonth = preload("res://src/sim/world_month.gd")
const GrowthBlock = preload("res://src/ui/growth_block.gd")
const GrowthColumns = preload("res://src/ui/growth_columns.gd")
const FigureUnit = preload("res://src/ui/figure_unit.gd")
const Num = preload("res://src/ui/num.gd")
const Tax = preload("res://src/sim/tax.gd")
const TaxK = preload("res://src/sim/tax_constants.gd")


## effect_at() and the two update flags, as with_bill() reads them.
class StubForecast:
	var effect := {}
	var newer := false
	var now_newer := false

	func effect_at(_months: int) -> Dictionary:
		return effect

	func updating() -> bool:
		return newer

	func now_updating() -> bool:
		return now_newer

var _failures: Array[String] = []
var _loader
var _state
var _frame := 0
var _page
var _books
var _game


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
	if _frame > 2:
		return _check_the_page()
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
	_check_the_action()
	_check_the_fan_in_a_chart()
	_check_the_wait()
	_check_the_figure_clear_of_the_dash()
	_check_door_order()
	_check_the_reference_word()
	_check_the_window_of_past()
	_check_what_the_fan_prints()
	_check_the_word_with_no_free_spot()
	_check_the_word_obstacles()
	forecast.free()
	_check_with_your_bill()
	_check_the_bill_words()
	_check_the_bill_on_a_chart()
	_check_the_lending()
	_check_the_room_and_the_sample()
	_open_the_page()
	return false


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
	# Waiting, the fan already holds its months and head lines; only its two ends come with the forecast.
	var near := r.duplicate()
	near.merge({"kind": EconomyVote.Kind.WITHIN, "ahead": 4, "last_term": false}, true)
	var pending := EconomyVote.fan(near, forecast, ns, "growth_annual_pct")
	if pending.is_empty() or pending.has("lo") or pending.has("hi") or int(pending["ahead"]) != 4 \
			or String(pending["mark"]) != "NEXT VOTE" or String(pending["note"]) != "if nothing changes":
		_fail("before the forecast the fan reads %s" % [pending])
	var due := r.duplicate()
	due["kind"] = EconomyVote.Kind.THIS_MONTH
	if not EconomyVote.fan(due, forecast, ns, "growth_annual_pct").is_empty():
		_fail("a fan in the vote's month, before the forecast")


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
	# Within reach the header says nothing (the marks and the time bar do); this month and beyond reach it speaks.
	if EconomyVote.said(kinds[4], false) != "" or EconomyVote.said(kinds[4], true) != "Computing the forecast ...":
		_fail("a vote 4 months away says '%s' / '%s' in the header" % [EconomyVote.said(kinds[4], false), EconomyVote.said(kinds[4], true)])
	if EconomyVote.said(kinds[0], true) != "The vote is this month.":
		_fail("the vote's month says '%s'" % EconomyVote.said(kinds[0], true))
	var far := EconomyVote.said(kinds[60], false)
	if not (far.begins_with("The vote, in ") and far.ends_with("is 36 months past the forecast.")):
		_fail("a vote 60 months away says '%s'" % far)
	var far_term: Dictionary = kinds[60].duplicate()
	far_term["last_term"] = true
	var term := EconomyVote.said(far_term, false)
	if not (term.begins_with("The term ends in ") and term.ends_with("36 months past the forecast.")):
		_fail("a term that ends 60 months away says '%s'" % term)
	if within["note"] != "if nothing changes" or beyond["note"] != "if nothing changes" or String(within["tip"]) == "":
		_fail("a fan does not say its condition: %s" % [within])
	# A last term: the date is the term's end, never "the vote".
	ns.term_limit = 2
	ns.terms_served = 2
	_set_vote(ns, start + 4)
	var last := EconomyVote.read(_state)
	last["kind"] = EconomyVote.Kind.THIS_MONTH
	if not bool(last["last_term"]) or EconomyVote.said(last, false).to_lower().contains("vote"):
		_fail("a last term still calls its end a vote: %s" % EconomyVote.said(last, false))
	last["kind"] = EconomyVote.Kind.WITHIN
	if String(EconomyVote.fan(last, forecast, ns, "growth_annual_pct")["mark"]) != "END OF TERM":
		_fail("a last term's mark is not the end of the term")
	ns.term_limit = 0
	ns.terms_served = 0
	_set_vote(ns, start + 4)


func _check_the_action() -> void:
	var asked: Array = []
	var row := EconomyVote.action(func(id: String) -> void: asked.append(id))
	root.add_child(row)
	var filled := row.find_children("*", "Button", true, false).filter(func(b: Node) -> bool: return b.theme_type_variation == UiTheme.PRIMARY)
	if filled.size() != 1:
		_fail("the header's action has %d filled buttons, not one" % filled.size())
	else:
		filled[0].pressed.emit()
		if asked != ["finances"]:
			_fail("the filled button asks for %s, not finances" % [asked])
	row.free()


## A rebuild whose sheets are freed before the cap's deferred call reads nothing freed.
func _free_the_sheets() -> void:
	var charts: Node = _page.find_child("Charts", true, false)
	charts._signature = ""
	charts._process(0.0)
	for child in charts.get_children():
		child.free()


## The header slot: the button shows with the Economy tab only, and back and forward carry it or drop it.
func _check_the_header_slot() -> void:
	var manager := WindowManager.new()
	root.add_child(manager)
	var page := EconomyPanel.new()
	manager.register("economy", "Economy", page)
	manager.register("finances", "Finances", Control.new())
	page.setup(_game, _loader)
	var action: Control = page.header_action()
	var steps := [["opened", func() -> void: manager.open("economy"), true], ["another tab", func() -> void: manager.open("finances"), false],
		["back", manager.back, true], ["forward", manager.forward, false], ["back again", manager.back, true],
		["closed", manager.close_all, false]]
	for step in steps:
		step[1].call()
		if action.is_inside_tree() != bool(step[2]):
			_fail("%s: the Economy button is %s the header" % [step[0], "missing from" if step[2] else "left in"])
	# A panel freed while its button is in the header takes the button with it.
	manager.open("economy")
	page.free()
	if is_instance_valid(action):
		_fail("the freed Economy panel left its button in the header")
	manager.free()


## A rebuilt page counts the doors it still has: a door on its way out (queued for deletion) is not one, or the
## keyboard comes back one door too far.
func _check_door_order() -> void:
	var host := VBoxContainer.new()
	root.add_child(host)
	var gone := Button.new()
	gone.theme_type_variation = ControlStyle.DOOR
	host.add_child(gone)
	var door := Button.new()
	door.theme_type_variation = ControlStyle.DOOR
	host.add_child(door)
	gone.queue_free()
	door.grab_focus()
	var place := EconomyDoor.held(host)
	if place != 0:
		_fail("the door that holds the keyboard is place %d, with only one door left (a queued door counted)" % place)
	host.free()


## The reference's word sits where no line of the series or of the fan passes and no dot is, on the other half of the
## plot from today's dot, so today's figure never reads as the level's (Design's takes on #577).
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
		else:
			var today: float = chart.fan_points()["today"].x - plot.get_center().x
			if today * (box.get_center().x - plot.get_center().x) >= 0.0:
				_fail("%s: the reference's word %s is on today's dot's half of the plot %s" % [name, box, plot])
		chart.free()


## The first forecast's landing moves nothing but the y axis: today's x, the plot's width and the head lines hold.
func _check_the_wait() -> void:
	var charts: Array = []
	for ends in [{}, {"lo": -2.1, "hi": 130.2}]:
		var chart := ChartLine.new()
		root.add_child(chart)
		chart.size = Vector2(420.0, 180.0)
		var fan := {"ahead": 16, "places": 1, "mark": "NEXT VOTE", "note": "if nothing changes", "date": "MAY 2027"}
		fan.merge(ends)
		chart.setup([{"label": "g", "values": PackedFloat64Array([1.31])}], [[2026, 1]], {"fan": fan, "past": 11, "dot": "+1.31%", "unit": "%"})
		charts.append(chart)
	var waiting = charts[0]
	var landed = charts[1]
	if not waiting.has_line() or not waiting.fan_labels().is_empty():
		_fail("the waiting chart draws %s" % [waiting.fan_labels()])
	if not is_equal_approx(waiting.margins_height(), landed.margins_height()):
		_fail("the chart grows from %.1f to %.1f when the forecast lands" % [waiting.margins_height(), landed.margins_height()])
	var before: Rect2 = waiting.plot_rect()
	var after: Rect2 = landed.plot_rect()
	if not (is_equal_approx(before.position.x, after.position.x) and is_equal_approx(before.size.x, after.size.x)):
		_fail("the plot moves when the forecast lands: %s to %s" % [before, after])
	elif not is_equal_approx(waiting.fan_points()["today"].x, landed.fan_points()["today"].x):
		_fail("today's dot moves when the forecast lands")
	# Today's figure is one class up from the axis (SIZE_SMALL: 10 px at interface 0.75).
	var font: Font = landed.get_theme_default_font()
	var box: Rect2 = landed.dot_box(font, landed._font_size(), landed.plot_rect(), 1.0)
	var small := roundi(UiTheme.SIZE_SMALL * UiTheme.text_scale())
	if not is_equal_approx(box.size.y, font.get_string_size("+1.31%", HORIZONTAL_ALIGNMENT_LEFT, -1, small).y):
		_fail("today's figure is drawn %.0f px tall, not at the small class" % box.size.y)
	# The f of "if" overhangs the condensed space: the note's face widens each of its two spaces by one pixel.
	var face: Font = UiTheme.build().default_font
	var text := "if nothing changes"
	var plain := face.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
	var said: float = landed.head_font(face).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
	if not is_equal_approx(said - plain, 2.0):
		_fail("the note is %.0f px wider than the plain face's, not 2" % (said - plain))
	# A theme re-apply hands the chart a new face: the wide one is copied from it again, not kept from the old.
	var newer: FontVariation = face.duplicate()
	newer.set_spacing(TextServer.SPACING_GLYPH, 3)
	if landed.head_font(newer).get_spacing(TextServer.SPACING_GLYPH) != 3:
		_fail("the note keeps the face it was first given")
	# Today's dot is left of the middle here: the reference's word, on the forecast's side, waits for the wedge.
	var spans := []
	for chart in charts:
		chart._ref = {"value": 1.3, "text": "trend"}
		spans.append(chart.ref_word_box(font, 11, chart.plot_rect(), chart._range.y - chart._range.x).size != Vector2.ZERO)
	if spans != [false, true]:
		_fail("the reference's word waiting and landed: %s, not absent then there" % [spans])
	for chart in charts:
		chart.free()


## Today's figure stands 3 px clear of the reference's dash, whether the level is today's own or just over it.
func _check_the_figure_clear_of_the_dash() -> void:
	var chart := ChartLine.new()
	root.add_child(chart)
	chart.size = Vector2(420.0, 180.0)
	for level in [0.92, 0.96, 1.0, 1.04, 1.08, 1.12, 1.16]:
		chart.setup([{"label": "g", "values": PackedFloat64Array([0.4, 0.6, 0.92])}], [[2026, 1], [2026, 2], [2026, 3]],
			{"ref": {"value": level, "text": "trend"}, "dot": "+0.92%", "past": 11, "min_span": 1.5})
		var plot: Rect2 = chart.plot_rect()
		var span: float = chart._range.y - chart._range.x
		var y: float = chart._ref_y(plot, span)
		var box: Rect2 = chart.dot_box(chart.get_theme_default_font(), chart._font_size(), plot, span)
		if y < 0.0 or (box.position.y < y + 3.0 and box.end.y > y - 3.0):
			_fail("trend at %.2f: today's figure %s sits on the dash at %.0f" % [level, box, y])
	chart.free()


func _check_the_fan_in_a_chart() -> void:
	var chart := ChartLine.new()
	root.add_child(chart)
	chart.size = Vector2(420.0, 180.0)
	var values := PackedFloat64Array([1.0, 1.2, 1.1, 1.4, 1.3])
	var months: Array = [[2029, 1], [2029, 2], [2029, 3], [2029, 4], [2029, 5]]
	chart.setup([{"label": "g", "values": values}], months,
		{"fan": {"ahead": 4, "lo": -1.5, "hi": 3.5, "places": 1, "mark": "NEXT VOTE", "date": "SEP 2029", "tip": "TIP"}, "min_span": 1.0})
	var f: Dictionary = chart.fan_points()
	var plot: Rect2 = chart.plot_rect()
	if f.is_empty() or not (f["hi"].y >= plot.position.y - 0.01 and f["lo"].y <= plot.end.y + 0.01):
		_fail("the fan's ends are outside the plot: %s in %s" % [f, plot])
	if not (is_equal_approx(f["hi"].x, plot.end.x) and f["today"].x < plot.end.x and f["hi"].y < f["lo"].y):
		_fail("the fan does not run from today's point to the plot's right edge: %s" % [f])
	# The fan's hover: above the plot from today on, never over the history's side of that strip.
	var above: float = plot.position.y - 4.0
	if chart._get_tooltip(Vector2(plot.position.x + 4.0, above)) == "TIP" or chart._get_tooltip(Vector2(f["today"].x, above)) != "TIP":
		_fail("the forecast's hover is not held to today and after, above the plot")
	# Today's point is where the history ends among the slots: 4 of 8 intervals.
	if not is_equal_approx(f["today"].x, plot.position.x + plot.size.x * 0.5):
		_fail("today's point is not 4 of 8 months along: %s" % [f["today"]])
	# The growth columns before their first layout: the plot does not end above the control.
	var columns := GrowthColumns.new()
	if columns.plot_end() < 0.0:
		_fail("an unlaid growth chart ends its plot at %.0f" % columns.plot_end())
	columns.free()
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


## F1 (Design's fix list on #577): with a fan the width is twelve months of past plus the fan's months whatever the history
## holds, so today's point does not move; and the axis spans at least twice the fan, which then never takes over half the plot.
func _check_the_window_of_past() -> void:
	var chart := ChartLine.new()
	root.add_child(chart)
	chart.size = Vector2(420.0, 180.0)
	for case in [[1, 16], [5, 16], [13, 4]]:
		var values := PackedFloat64Array()
		var months: Array = []
		for i in int(case[0]):
			values.append(7.69)
			months.append([2029, 1 + i % 12])
		chart.setup([{"label": "u", "values": values}], months,
			{"fan": {"ahead": case[1], "lo": 7.21, "hi": 7.98, "places": 1, "mark": "", "date": ""}, "past": 12, "min_span": 0.5})
		var plot: Rect2 = chart.plot_rect()
		var at: float = (chart.fan_points()["today"].x - plot.position.x) / plot.size.x
		if not is_equal_approx(at, 12.0 / float(12 + int(case[1]))):
			_fail("%d months of history, %d ahead: today's point at %.3f of the width" % [case[0], case[1], at])
		if chart._range.y - chart._range.x < 2.0 * (7.98 - 7.21) - 1e-9:
			_fail("the axis %s does not span twice the fan" % chart._range)
	# F3: no figure at the line's end, and no margin kept for one.
	chart.setup([{"label": "u", "values": PackedFloat64Array([7.0, 8.0])}], [[2029, 1], [2029, 2]], {"end_label": false})
	if not is_equal_approx(chart.plot_rect().end.x, chart.size.x - ChartLine.PAD * 2.0):
		_fail("a chart with no end label keeps room for it: %s" % [chart.plot_rect()])
	chart.free()


## F12 (QA's surviving mutant): what the two ends of a fan print, and one figure when both round alike.
func _check_what_the_fan_prints() -> void:
	var chart := ChartLine.new()
	root.add_child(chart)
	var fan := {"ahead": 4, "lo": 1.04, "hi": 2.46, "places": 1, "mark": "", "date": ""}
	chart.setup([{"label": "g", "values": PackedFloat64Array([1.5])}], [[2029, 1]], {"fan": fan, "unit": "% of GDP"})
	if chart.fan_labels() != PackedStringArray(["2.5%", "1.0%"]):
		_fail("the fan's ends print %s" % [chart.fan_labels()])
	fan["hi"] = 1.02
	fan["lo"] = 0.98
	chart.setup([{"label": "g", "values": PackedFloat64Array([1.0])}], [[2029, 1]], {"fan": fan, "unit": "%"})
	if chart.fan_labels() != PackedStringArray(["1.0%"]):
		_fail("two ends that round alike print %s" % [chart.fan_labels()])
	chart.free()


## F12: with no free spot the reference's word takes the first one, left of the dash and above it.
func _check_the_word_with_no_free_spot() -> void:
	var chart := ChartLine.new()
	root.add_child(chart)
	chart.size = Vector2(60.0, 180.0)
	chart.setup([{"label": "g", "values": PackedFloat64Array([1.0, 2.0])}], [[2029, 1], [2029, 2]],
		{"ref": {"value": 1.5, "text": "a word wider than the plot"}})
	var plot: Rect2 = chart.plot_rect()
	var font := ThemeDB.fallback_font
	var span: float = chart._range.y - chart._range.x
	var box: Rect2 = chart.ref_word_box(font, 11, plot, span)
	var want := Vector2(plot.position.x + ChartLine.PAD * 0.5, chart._ref_y(plot, span) - 2.0 - box.size.y)
	if box.size == Vector2.ZERO or not box.position.is_equal_approx(want):
		_fail("with no free spot the word stands at %s, not %s" % [box.position, want])
	chart.free()


## F12: the word stays off the series' line, both edges of the fan, and today's dot.
func _check_the_word_obstacles() -> void:
	var chart := ChartLine.new()
	root.add_child(chart)
	chart.size = Vector2(420.0, 180.0)
	chart.setup([{"label": "g", "values": PackedFloat64Array([1.0, 1.0])}], [[2029, 1], [2029, 2]],
		{"fan": {"ahead": 4, "lo": -1.0, "hi": 3.0, "places": 1, "mark": "", "date": ""}})
	var plot: Rect2 = chart.plot_rect()
	var obstacles: PackedVector2Array = chart.obstacles_of(plot)
	var f: Dictionary = chart.fan_points()
	var today: Vector2 = f["today"]
	var wanted := {
		"the line": (Vector2(plot.position.x, today.y) + today) * 0.5,
		"the upper edge": today.lerp(f["hi"], 0.5),
		"the lower edge": today.lerp(f["lo"], 0.5),
		"today's dot": today + Vector2(0.0, ChartLine.DOT_R + ChartLine.RING),
	}
	for name in wanted:
		if not Array(obstacles).any(func(p: Vector2) -> bool: return p.distance_to(wanted[name]) <= 2.0):
			_fail("the word may cross %s" % name)
	# Today's figure stands by its dot, off every line.
	chart.setup([{"label": "g", "values": PackedFloat64Array([1.0, 1.4, 1.2])}], [[2029, 1], [2029, 2], [2029, 3]],
		{"fan": {"ahead": 4, "lo": -1.0, "hi": 3.0, "places": 1, "mark": "", "date": ""}, "past": 12, "dot": "+1.20%"})
	plot = chart.plot_rect()
	var said: Rect2 = chart.dot_box(ThemeDB.fallback_font, 11, plot, chart._range.y - chart._range.x)
	if said.size == Vector2.ZERO or chart.box_hit(said, chart.obstacles_of(plot)):
		_fail("today's figure is missing or a line crosses it: %s" % [said])
	chart.free()


## The real page on the opening day, in a workspace of its own.
func _open_the_page() -> void:
	_game = GameState.new_game(_loader, "FRA")
	_game.year = 2026  # the clock's date, which main.gd sets
	_game.month = 1
	_books = FinancesPanel.new()
	_page = EconomyPanel.new()
	root.add_child(_books)
	root.add_child(_page)
	_books.setup(_game, _loader)
	_books.hide()
	_page.share(_books)
	_page.size = Vector2(1400.0, 1400.0)
	_page.setup(_game, _loader)
	root.add_child(_page.header_action())  # the workspace puts it in its header; here only the tree matters


func _check_the_page() -> bool:
	if _frame == 8:
		_check_the_head()
		_check_the_opening_height()
		_check_the_verb_and_the_held_button()
		_play_a_year()
	if _frame < 16:
		return false
	if _frame == 16:
		_check_the_later_page()
		_check_the_gini_row()
		_check_the_header_slot()
		_free_the_sheets()
		return false
	if _frame < 19:
		return false  # the cap's deferred call has run: an error line of its own fails the test
	_finish()
	return true


## A year of history and both drifts, for what the opening cannot show.
func _play_a_year() -> void:
	var ns = _game.player()
	for i in 13:
		_game.month += 1
		if _game.month > 12:
			_game.month = 1
			_game.year += 1
		WorldMonth.tick_month(_game, _loader)
	# Both rows drifted from the start: energy by its mix, the retired by their share.
	ns.plants["p1"] = {"source_id": "nuclear_epr", "region_id": "FR10", "months_left": 0, "done": true}
	ns.start_old_share -= 0.01
	# Gini: a rate moved, so the policy offset is not zero, and the player pushed off the median.
	var rate: String = TaxK.GINI_RATE_BETA.keys()[0]
	ns.tax_rates_pct[rate] = float(ns.tax_rates_pct.get(rate, 0.0)) - 10.0
	ns.gini_index += 5.0
	_redraw()


## F4-A: the growth sheet's columns stop at the other plots' cap. F8: the long name stays on one line, its drift under it,
## and a short name keeps its drift on the row's line.
func _check_the_later_page() -> void:
	var block: Control = _page.find_children("*", "PanelContainer", true, false).filter(
		func(c: Node) -> bool: return c.get_script() == GrowthBlock and not c.is_queued_for_deletion())[0]
	if not block.filled:
		_fail("thirteen months of history and the growth sheet has no chart")
		return
	var plot: float = block.columns.size.y - block.columns.margins_height()
	if plot > 240.0 * UiTheme.text_scale() + 0.5:
		_fail("the growth chart's plot is %.0f px tall" % plot)
	for name in ["Retired per 100 of working age", "Energy imported"]:
		var label := _one(name)
		if label.get_line_count() != 1:
			_fail("'%s' wraps to %d lines" % [name, label.get_line_count()])
		var drift: Array = label.get_parent().get_parent().find_children("*", "", true, false).filter(
			func(c: Node) -> bool: return (c is Label or c.get_class() == "RichTextLabel") and String(c.get("text")).contains("since the start"))
		if drift.size() != 1:
			_fail("'%s' carries %d drift notes" % [name, drift.size()])
			continue
		var under: bool = drift[0].global_position.y >= label.global_position.y + label.size.y - 0.5
		if under != name.begins_with("Retired"):
			_fail("'%s': its drift is %s the row's line" % [name, "under" if under else "on"])


## The Gini row is a list figure: the sim's shown index, read against Europe's median.
func _check_the_gini_row() -> void:
	var ns = _game.player()
	var shown := Num.f(Tax.gini_shown(ns), 2)
	var median := Num.f(Tax.gini_median(_game), 2)
	if shown == median or shown == Num.f(ns.gini_index, 2):
		_fail("the staged Gini %s cannot tell the median %s or the bare index apart" % [shown, median])
	var line := _one("Inequality (Gini)").get_parent()
	var figures: Array = line.get_children().filter(func(c: Node) -> bool: return c.get_script() == FigureUnit)
	if figures.size() != 1 or String(figures[0].get_meta("shown")) != shown:
		_fail("the Gini row does not show %s" % shown)
	if _one("Europe median %s" % median).get_parent() != line:
		_fail("the Europe median is not the Gini row's reference")


func _labels_of(node: Node) -> Array:
	return node.find_children("*", "Label", true, false).filter(func(l: Node) -> bool: return not l.is_queued_for_deletion())


func _one(text: String) -> Label:
	var found: Array = _labels_of(_page).filter(func(l: Label) -> bool: return l.text == text)
	if found.size() != 1:
		_fail("'%s' stands %d times on the page, not once" % [text, found.size()])
		return Label.new()
	return found[0]


## F2, F3: no tile heads the page, a chart sheet is its title
## and its plot, "computing ..." is said once.
func _check_the_head() -> void:
	var leads: Array = _labels_of(_page).filter(func(l: Label) -> bool: return l.theme_type_variation == UiTheme.LEAD)
	if not leads.is_empty():
		_fail("the vote tile is gone and the page still leads with %s" % [leads.map(func(l: Label) -> String: return l.text)])
	for pair in [["Growth", "GROWTH, A YEAR"], ["Unemployment", "UNEMPLOYMENT"], ["Debt", "DEBT, % OF GDP"]]:
		var title := _one(pair[1])
		var sheet := title.get_parent()
		if _labels_of(sheet).size() != 1 or not sheet.find_children("*", "Button", true, false).is_empty():
			_fail("the '%s' sheet carries more than its title and its plot" % pair[1])
	if _page._forecast.now_ready():
		_fail("the forecast landed before the computing state was read")
	var computing: Array = (_labels_of(_page) + _labels_of(_page.header_action())).filter(func(l: Label) -> bool: return l.is_visible_in_tree() and l.text.contains("Computing the forecast"))
	if computing.size() != 1:
		_fail("'computing' is printed %d times" % computing.size())
	var fills: Array = _labels_of(_page).filter(func(l: Label) -> bool: return l.text == "Fills in as the months pass.")
	if fills.size() != 1:
		_fail("'Fills in' is said %d times at the opening" % fills.size())


## F1b: no plot over 240 px times the text size, and the opening's page ends over the map.
func _check_the_opening_height() -> void:
	var charts: Array = _page.find_children("*", "Control", true, false).filter(
		func(c: Node) -> bool: return c.get_script() == ChartLine and not c.is_queued_for_deletion())
	if charts.size() != 3:
		_fail("the page draws %d line charts" % charts.size())
	for chart in charts:
		var plot: float = chart.plot_rect().size.y
		if plot > 240.0 * UiTheme.text_scale() + 0.5:
			_fail("a plot is %.0f px tall" % plot)
	var end: float = _page._rows.get_global_rect().end.y - _page.global_position.y
	if end > _page.size.y - 100.0:
		_fail("the opening's page runs to %.0f of %.0f: no map under it" % [end, _page.size.y])


## F10: the button says which it is; F12: a rebuild keeps the keyboard on it.
func _check_the_verb_and_the_held_button() -> void:
	var button := _primary()
	if button.text != "Start a finance bill":
		_fail("with no bill the button reads '%s'" % button.text)
	var draft = _books.shared_draft()
	var kind := String(_game.player().tax_rates_pct.keys()[0])
	draft.set_value(FinanceDraft.TAX, kind, draft.live(FinanceDraft.TAX, kind) + 5.0)
	button.grab_focus()
	_redraw()
	button = _primary()
	if button.text != "Open the finance bill":
		_fail("with a rate drafted the button reads '%s'" % button.text)
	if root.gui_get_focus_owner() != button:
		_fail("a rebuild left the keyboard on %s, not on the filled button" % root.gui_get_focus_owner())
	FinanceBill.table(_game, _loader, draft.bill())
	draft.revert()
	_redraw()
	if _primary().text != "Open the finance bill":
		_fail("with the bill before the Assembly the button reads '%s'" % _primary().text)


func _redraw() -> void:
	_page.mark_dirty()
	_page._process(0.0)
	_page.find_child("Charts", true, false)._process(0.0)


func _primary() -> Button:
	return _page.header_action().get_node("Bill")


## R3: the bill on the player's table, read on the vote's month, from the draft and the forecast Finances holds.
func _check_with_your_bill() -> void:
	var state = GameState.new_game(_loader, "FRA")
	# The clock's date (main.gd sets it): the vote 16 months off, inside the forecast, so month 16 and month 24 differ.
	state.year = 2026
	state.month = 1
	var finances := FinancesPanel.new()
	var economy := EconomyPanel.new()
	root.add_child(finances)
	root.add_child(economy)
	finances.setup(state, _loader)
	economy.share(finances)
	economy.size = Vector2(1400.0, 1400.0)
	economy.setup(state, _loader)
	finances.hide()
	root.add_child(economy.header_action())
	if economy._forecast != finances.forecast():
		_fail("Economy runs a forecast of its own, not Finances'")
	var forecast = economy._forecast
	var fans := _drawn(economy)
	forecast.drain()
	fans = _drawn(economy)
	for fan: Dictionary in fans:
		if fan.has("bill"):
			_fail("with no bill a fan carries %s" % [fan["bill"]])
	var grey: Array = fans.map(func(f: Dictionary) -> Array: return [f["lo"], f["hi"]])
	# A drafted rate: the line says it is computing until the forecast lands, and it lands with Finances hidden.
	var draft = finances.shared_draft()
	var kind := String(state.player().tax_rates_pct.keys()[0])
	draft.set_value(FinanceDraft.TAX, kind, draft.live(FinanceDraft.TAX, kind) + 5.0)
	economy.mark_dirty()
	fans = _drawn(economy)
	var waiting := _ranges(economy)
	if fans.size() != 3 or String(fans[0].get("bill", {}).get("text", "")) != "with your bill ...":
		_fail("with a rate drafted and no effect yet the fans read %s" % [fans.map(func(f: Dictionary) -> Variant: return f.get("bill"))])
	for i in 100000:
		if not forecast.busy():
			break
		forecast._process(0.0)
	if forecast.busy():
		_fail("the shared forecast does not advance while only Economy shows")
		forecast.drain()
	fans = _drawn(economy)
	if _ranges(economy) != waiting:
		_fail("the effect's landing moved the axes from %s to %s" % [waiting, _ranges(economy)])
	print("ranges ", waiting, " -> ", _ranges(economy), " fans ", fans.map(func(f: Dictionary) -> Array: return [f["lo"], f["hi"], f["bill"].get("lo"), f["bill"].get("hi")]))
	var ahead := int(EconomyVote.read(state)["ahead"])
	var fields := ["growth_annual_pct", "unemployment_pct", "debt_to_gdp_pct"]
	var moved := 0
	for i in 3:
		var fan: Dictionary = fans[i]
		var v := float(forecast.proposed_path()[ahead - 1][fields[i]]) - float(forecast.now_path()[ahead - 1][fields[i]])
		var mine: Dictionary = fan.get("bill", {})
		if absf(v) < 0.05:
			if mine.get("text") != "with your bill: no visible effect" or mine.has("lo"):
				_fail("%s: an effect of %f reads %s" % [fields[i], v, mine])
		else:
			moved += 1
			if not mine.has("lo") or not is_equal_approx(float(mine["lo"]), float(fan["lo"]) + v) or not is_equal_approx(float(mine["hi"]), float(fan["hi"]) + v):
				_fail("%s: the bill's fan %s is not the grey one moved by the paths' gap %f on month %d" % [fields[i], mine, v, ahead])
		if [fan["lo"], fan["hi"]] != grey[i]:
			_fail("%s: the grey fan moved with the bill: %s, was %s" % [fields[i], [fan["lo"], fan["hi"]], grey[i]])
	if moved == 0:
		_fail("the staged rate moves nothing, the check proves nothing")
	var said: Array = fans.map(func(f: Dictionary) -> String: return f["bill"]["text"])
	# The same bill before the Assembly and nothing drafted reads the same.
	if not bool(FinanceBill.table(state, _loader, draft.bill()).get("tabled", false)):
		_fail("the staged bill did not table")
	draft.revert()
	finances.mark_dirty()
	economy.mark_dirty()
	_drawn(economy)
	forecast.drain()
	var after_table: Array = _drawn(economy)
	if after_table.map(func(f: Dictionary) -> Array: return [f["lo"], f["hi"]]) != grey:
		_fail("the grey fans moved once the bill was tabled: %s, were %s" % [after_table, grey])
	var tabled: Array = after_table.map(func(f: Dictionary) -> String: return f.get("bill", {}).get("text", ""))
	if tabled != said:
		_fail("the bill before the Assembly reads %s, its draft read %s" % [tabled, said])
	# A new tax alone is what the forecast cannot take; with a rate beside it the rate is read and the hover says so.
	var held: Dictionary = state.player().tabled_bill["finance"]
	for case in [[{FinanceBill.CREATE: {"wealth": 1.0}}, "with your bill: a new tax is not in this forecast"],
			[{"units": []}, "with your bill: not in this forecast"]]:
		state.player().tabled_bill["finance"] = case[0]
		finances.mark_dirty()
		economy.mark_dirty()
		_drawn(economy)
		forecast.drain()
		for fan: Dictionary in _drawn(economy):
			if fan["bill"]["text"] != case[1] or fan["bill"].has("lo"):
				_fail("a bill of %s reads %s" % [case[0].keys(), fan["bill"]])
	var mixed := held.duplicate(true)
	mixed[FinanceBill.CREATE] = {"wealth": 1.0}
	state.player().tabled_bill["finance"] = mixed
	finances.mark_dirty()
	economy.mark_dirty()
	_drawn(economy)
	forecast.drain()
	for fan: Dictionary in _drawn(economy):
		if not String(fan["tip"]).ends_with("A new tax is not in this forecast.") or String(fan["bill"]["text"]).contains("new tax"):
			_fail("a new tax beside a rate reads %s, hover '%s'" % [fan["bill"], fan["tip"]])
	# The bill gone, nothing is left of it.
	state.player().tabled_bill = {}
	finances.mark_dirty()
	economy.mark_dirty()
	for fan: Dictionary in _drawn(economy):
		if fan.has("bill"):
			_fail("once the bill is gone a fan still carries %s" % [fan["bill"]])
	if economy.header_action().get_node("Bill").text != "Start a finance bill":
		_fail("once the bill is gone the button reads '%s'" % economy.header_action().get_node("Bill").text)
	# A vote past the forecast: the bill is read on the forecast's last month, as the grey fan is.
	draft.set_value(FinanceDraft.TAX, kind, draft.live(FinanceDraft.TAX, kind) + 5.0)
	_set_vote(state.player(), int(state.year) * 12 + int(state.month) + 30)
	finances.mark_dirty()
	economy.mark_dirty()
	_drawn(economy)
	forecast.drain()
	fans = _drawn(economy)
	var far := 0
	for i in 3:
		var fan: Dictionary = fans[i]
		var v := float(forecast.proposed_path()[23][fields[i]]) - float(forecast.now_path()[23][fields[i]])
		if String(fan["mark"]) != "":
			_fail("%s: a mark on a vote past the forecast" % fields[i])
		if absf(v) >= 0.05:
			far += 1
			if not is_equal_approx(float(fan["bill"].get("lo", INF)), float(fan["lo"]) + v):
				_fail("%s: past the forecast the bill's fan %s is not moved by month 24's gap %f" % [fields[i], fan["bill"], v])
	if far == 0:
		_fail("the staged rate moves nothing at month 24, the check proves nothing")
	# The vote's month: no fan, so nothing about the bill.
	_set_vote(state.player(), int(state.year) * 12 + int(state.month))
	finances.mark_dirty()  # a vote's date never moves without a month: this is what a month does
	economy.mark_dirty()
	if not _drawn(economy).is_empty():
		_fail("a fan in the vote's month with a bill drafted")
	finances.free()
	economy.header_action().free()
	economy.free()


## The page drawn now: what each of its line charts was given as its fan (none when the chart draws none).
func _drawn(economy) -> Array:
	economy._process(0.0)
	var charts: Node = economy.find_child("Charts", true, false)
	charts._process(0.0)
	return charts.find_children("*", "Control", true, false).filter(func(c: Node) -> bool:
		return c.get_script() == ChartLine and not c._fan.is_empty() and not _gone(c, charts)).map(func(c: Node) -> Dictionary: return c._fan)


## Each line chart's axis, as drawn now.
func _ranges(economy) -> Array:
	var charts: Node = economy.find_child("Charts", true, false)
	return charts.find_children("*", "Control", true, false).filter(func(c: Node) -> bool:
		return c.get_script() == ChartLine and not c._fan.is_empty() and not _gone(c, charts)).map(func(c: Node) -> Vector2: return c._range)


func _gone(node: Node, top: Node) -> bool:
	while node != top:
		if node.is_queued_for_deletion():
			return true
		node = node.get_parent()
	return false


## The words: the triangle is the figure's direction, the word the news (growth up is good, the two others down).
func _check_the_bill_words() -> void:
	var span := {"lo": 1.0, "hi": 2.0}
	var stub := StubForecast.new()
	var bill := {"forecast": true}
	var cases := [
		["proj_growth", "growth_annual_pct", 0.2, "with your bill \u25b2 0.2 pt better", UiTheme.GOOD],
		["proj_growth", "growth_annual_pct", -0.2, "with your bill \u25bc 0.2 pt worse", UiTheme.BAD],
		["proj_unemployment", "unemployment_pct", -0.1, "with your bill \u25bc 0.1 pt better", UiTheme.GOOD],
		["proj_debt", "debt_to_gdp_pct", 1.5, "with your bill \u25b2 1.5 pt worse", UiTheme.BAD],
		["proj_debt", "debt_to_gdp_pct", 0.05, "with your bill \u25b2 0.1 pt worse", UiTheme.BAD],
		["proj_debt", "debt_to_gdp_pct", 0.049, "with your bill: no visible effect", UiTheme.TEXT_DIM],
		["proj_debt", "debt_to_gdp_pct", -0.049, "with your bill: no visible effect", UiTheme.TEXT_DIM],
	]
	for case in cases:
		stub.effect = {case[0]: case[2]}
		var said := EconomyVote.with_bill(bill, stub, 4, case[1], span)
		if said["text"] != case[3] or said["color"] != case[4]:
			_fail("%s moved %s reads %s" % [case[1], case[2], said])
		if said.has("lo") != (absf(case[2]) >= 0.05):
			_fail("%s moved %s: an outline is %s" % [case[1], case[2], "missing" if not said.has("lo") else "drawn"])
	stub.effect = {"proj_growth": 0.2}
	stub.newer = true
	if EconomyVote.with_bill(bill, stub, 4, "growth_annual_pct", span)["text"] != "with your bill \u25b2 0.2 pt better ...":
		_fail("a newer effect on its way is not marked")
	stub.now_newer = true
	if String(EconomyVote.with_bill(bill, stub, 4, "growth_annual_pct", span)["text"]).ends_with("..."):
		_fail("the sheet is marked twice")


## The outline: the grey fan's shape moved, inside the plot, off today's figure, and the plot gives up one line only then.
func _check_the_bill_on_a_chart() -> void:
	var chart := ChartLine.new()
	root.add_child(chart)
	chart.size = Vector2(420.0, 190.0)
	var fan := {"ahead": 4, "lo": 1.0, "hi": 2.0, "places": 1, "mark": "NEXT VOTE", "note": "if nothing changes", "date": ""}
	var values := [{"label": "g", "values": PackedFloat64Array([1.0, 1.4])}]
	var months: Array = [[2029, 1], [2029, 2]]
	chart.setup(values, months, {"fan": fan, "dot": "+1.40%"})
	var bare: float = chart.margins_height()
	if not chart.bill_points().is_empty():
		_fail("a fan with no bill has an outline")
	var with := fan.duplicate()
	with["bill"] = {"text": "with your bill \u25b2 3.0 pt better", "color": UiTheme.GOOD, "lo": 4.0, "hi": 5.0}
	chart.setup(values, months, {"fan": with, "dot": "+1.40%"})
	var font: Font = chart.get_theme_default_font()
	if not is_equal_approx(chart.margins_height() - bare, font.get_height(chart._figure_size())):
		_fail("the bill's line takes %.0f px" % (chart.margins_height() - bare))
	var plot: Rect2 = chart.plot_rect()
	var grey: Dictionary = chart.fan_points()
	var mine: Dictionary = chart.bill_points()
	if mine.is_empty() or mine["today"] != grey["today"] or not is_equal_approx(mine["hi"].x, grey["hi"].x) \
			or not is_equal_approx(grey["hi"].y - mine["hi"].y, grey["lo"].y - mine["lo"].y) or not mine["hi"].y < grey["hi"].y:
		_fail("the outline %s is not the fan %s moved up" % [mine, grey])
	elif mine["hi"].y < plot.position.y - 0.01 or mine["lo"].y > plot.end.y + 0.01:
		_fail("the outline %s leaves the plot %s" % [mine, plot])
	elif not chart.obstacles_of(plot).has(mine["hi"]):
		_fail("the outline is no obstacle to a word")
	# Today's point at the plot's top, under the head lines: its figure goes elsewhere than on them.
	with["ahead"] = 1
	with["bill"] = {"text": "with your bill: a new tax is not in this forecast", "color": UiTheme.TEXT_DIM}
	chart.setup(values, months, {"fan": with, "dot": "+1.40%", "fixed": Vector2(0.0, 1.4)})
	plot = chart.plot_rect()
	var dot: Rect2 = chart.dot_box(font, chart._font_size(), plot, 1.4)
	for head: Rect2 in chart.head_boxes(plot):
		if head.intersects(dot):
			_fail("today's figure %s is on a head line %s" % [dot, head])
	chart.free()


## share() takes only before anything ran; a dirty Economy page alone makes the lent forecast stale; read_bill() reads
## and ask_bill() is the command; a forecast with no series has no effect.
func _check_the_lending() -> void:
	var state = GameState.new_game(_loader, "FRA")
	state.year = 2026
	state.month = 1
	var finances := FinancesPanel.new()
	var economy := EconomyPanel.new()
	if economy.share(finances):
		_fail("shared before either page is in the tree")
	root.add_child(finances)
	root.add_child(economy)
	var own = economy._forecast
	if economy.share(finances) or economy._forecast != own or own.get_parent() != economy:
		_fail("shared before Finances was set up")
	finances.setup(state, _loader)
	own.setup(state, _loader, 24)
	own._advance(0)
	if own._job == null:
		_fail("no job was staged on Economy's own forecast")
	if economy.share(finances) or economy._forecast != own:
		_fail("shared over a running job of Economy's own, which is dropped")
	own.setup(state, _loader, 24)
	if not economy.share(finances) or economy._forecast != finances.forecast():
		_fail("an idle page did not take Finances' forecast")
	if economy.share(finances):
		_fail("shared twice")
	economy.setup(state, _loader)
	var forecast = economy._forecast
	forecast.drain()
	economy.mark_dirty()
	if not forecast.busy():
		_fail("Economy dirtied alone leaves the lent forecast as it was")
	forecast.drain()
	# A creation drafted outside the autumn month: a read leaves it and asks for nothing, the command takes it out.
	var draft = finances.shared_draft()
	draft.set_create("wealth", 1.0)
	var asked: String = forecast._want_key
	var read: Dictionary = finances.read_bill()
	if draft.births().is_empty() or forecast._want_key != asked or read != {"forecast": false, "new_tax": true}:
		_fail("read_bill() changed the draft or the forecast, or read %s" % [read])
	finances.ask_bill()
	if not draft.births().is_empty():
		_fail("ask_bill() left a creation in the draft after the autumn month")
	forecast._want_key = "staged"
	forecast._effect_key = "staged"
	for series in [{}, {"growth": PackedFloat64Array(), "unemployment": PackedFloat64Array(), "debt": PackedFloat64Array()}]:
		forecast._effect = {"series": series}
		if not forecast.effect_at(4).is_empty():
			_fail("a series of %s reads as an effect" % [series])
	finances.free()
	economy.free()


## The axis keeps the bill's room before its effect lands, and the line's sample is dropped where it does not fit.
func _check_the_room_and_the_sample() -> void:
	var chart := ChartLine.new()
	root.add_child(chart)
	chart.size = Vector2(420.0, 190.0)
	var values := [{"label": "g", "values": PackedFloat64Array([10.0, 17.0])}]
	var months: Array = [[2029, 1], [2029, 2]]
	var fan := {"ahead": 4, "lo": 10.0, "hi": 12.0, "places": 1, "mark": "", "date": "",
		"bill": {"text": "with your bill ...", "color": UiTheme.TEXT_DIM}}
	chart.setup(values, months, {"fan": fan})
	var waiting: Vector2 = chart._range
	for moved in [-0.9, 0.9]:
		var landed := fan.duplicate(true)
		landed["bill"]["lo"] = 10.0 + moved
		landed["bill"]["hi"] = 12.0 + moved
		chart.setup(values, months, {"fan": landed})
		if chart._range != waiting:
			_fail("an effect of %s moved the axis from %s to %s" % [moved, waiting, chart._range])
	chart.free()
	if ChartBill.sample(Rect2(100.0, 0.0, 50.0, 12.0), 20.0).size() != 2:
		_fail("a line with room has no sample")
	if not ChartBill.sample(Rect2(30.0, 0.0, 50.0, 12.0), 20.0).is_empty():
		_fail("the sample is drawn left of the plot")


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
