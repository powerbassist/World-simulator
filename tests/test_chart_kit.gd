extends SceneTree

## Headless test: godot --headless --script res://tests/test_chart_kit.gd
## Non-zero exit on any failure.
##
## V5.2-0a, the chart kit (the author at the V5.1 gate: "i think i need graph,
## diagrams, to make data more digest"). The marks' geometry and the rules the
## dataviz method fixes: a scale that is never zero-width and lands on round
## ticks, a zero line when a sign matters, no line from fewer than two months
## (and a caption saying why), a legend only from two series, bars no thicker than
## the method's cap, a stack's 2px gaps summing to its width, at most eight parts
## (the palette's slots, the tail folded into "Others"), and a hover that names
## what is under the pointer.

const SettingsPanel = preload("res://src/ui/settings_panel.gd")
const ChartKit = preload("res://src/ui/chart_kit.gd")
const ChartStyle = preload("res://src/ui/chart_style.gd")
const ChartLine = preload("res://src/ui/chart_line.gd")
const ChartBars = preload("res://src/ui/chart_bars.gd")
const ChartStack = preload("res://src/ui/chart_stack.gd")
const ChartHemicycle = preload("res://src/ui/chart_hemicycle.gd")
const ChartDots = preload("res://src/ui/chart_dots.gd")
const ChartRange = preload("res://src/ui/chart_range.gd")
const ChartWaterfall = preload("res://src/ui/chart_waterfall.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const EffectsStrip = preload("res://src/ui/effects_strip.gd")

var _failures: Array[String] = []
var _frame := 0
var _box: VBoxContainer


func _init() -> void:
	var host := PanelContainer.new()
	host.size = Vector2(600, 800)
	root.add_child(host)
	UiTheme.apply(host)
	_box = VBoxContainer.new()
	_box.custom_minimum_size = Vector2(600, 0)
	host.add_child(_box)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 2:
		_check_nice_range()
		_check_points()
		_check_segments()
		_check_fold()
		_check_hemicycle()
		_check_hemicycle_hover()
		_build_charts()
		return false
	if _frame == 4:
		_check_charts()
		_check_hemicycle_hugs()
		_finish()
		return true
	return false


func _check_nice_range() -> void:
	var flat := ChartStyle.nice_range(2.0, 2.0, false)
	if not flat.y > flat.x:
		_fail("a flat series got a zero-width range %s" % flat)
	var signed := ChartStyle.nice_range(-1.2, 3.4, true)
	if signed.x > 0.0 or signed.y < 3.4:
		_fail("a range including zero for -1.2..3.4 is %s" % signed)
	var mid := ChartStyle.nice_range(40.0, 60.0, false)
	if mid.x > 40.0 or mid.y < 60.0:
		_fail("40..60 is not inside its range %s" % mid)
	if ChartStyle.ticks(Vector2(116, 124)).size() < 3:
		_fail("116..124 drew fewer than three ticks: %s" % [ChartStyle.ticks(Vector2(116, 124))])
	for t in ChartStyle.ticks(Vector2(0, 100)):
		if fmod(t, 10.0) != 0.0:
			_fail("a tick on 0..100 is not round: %s" % t)


## V5.2 b+ R6: one dot per seat in a half-ring, every seat in the upper half and
## inside the unit radius, ordered left to right so each party takes one wedge,
## and the wedges' seat counts are the parts' values.
func _check_hemicycle() -> void:
	for n in [0, 1, 3, 31, 577, 650]:
		var pts := ChartHemicycle.seats(n)
		if pts.size() != n:
			_fail("a hemicycle of %d seats lays %d dots" % [n, pts.size()])
			continue
		for i in pts.size():
			if pts[i].y > 1e-6 or pts[i].length() > 1.0 + 1e-6:
				_fail("seat %d of %d lies outside the upper half-disc: %s" % [i, n, pts[i]])
				break
		for i in range(1, pts.size()):
			# 1e-5: the points are float32 (Vector2), and two seats on one ray differ
			# by a few 1e-9 once stored.
			if _angle(pts[i]) > _angle(pts[i - 1]) + 1e-5:
				_fail("the %d-seat hemicycle is not ordered left to right at seat %d" % [n, i])
				break
	var owners := ChartHemicycle.owners([{"label": "a", "value": 300.0}, {"label": "b", "value": 0.0}, {"label": "c", "value": 277.0}])
	if owners.size() != 577 or owners.count(0) != 300 or owners.count(1) != 0 or owners.count(2) != 277 or owners[0] != 0 or owners[-1] != 2:
		_fail("577 seats split 300 / 0 / 277 are owned %d / %d / %d" % [owners.count(0), owners.count(1), owners.count(2)])


## The hover names the party of the seat under the pointer, on every seat --
## an angle alone picks a seat of the wrong ring at a wedge's edge (review pass 1
## on #154).
func _check_hemicycle_hover() -> void:
	var chart := ChartHemicycle.new()
	chart.setup([{"label": "a", "value": 120.0}, {"label": "b", "value": 33.0}, {"label": "c", "value": 200.0}])
	chart.size = Vector2(420, 170)
	var wrong := 0
	for i in chart._seats.size():
		var at: Vector2 = chart._center() + chart._seats[i] * chart._radius()
		if not chart._get_tooltip(at).begins_with(["a", "b", "c"][chart._owners[i]] + " "):
			wrong += 1
	if wrong > 0:
		_fail("the hemicycle's hover names the wrong party on %d seats" % wrong)
	chart.free()


## R4 on #452 (gate-452.md): in a column too narrow for the ring's height the box hugs the seats
## (a larger text size grew the box and not the ring, 67 px blank over the legend); a wide column
## keeps the height asked for.
func _check_hemicycle_hugs() -> void:
	var was := UiTheme.text_scale()
	UiTheme.set_text_scale(0.9)
	for width in [300.0, 900.0]:
		var chart := ChartHemicycle.new()
		root.add_child(chart)
		chart.setup([{"label": "a", "value": 289.0}, {"label": "b", "value": 288.0}], {"height": 210.0})
		chart.size = Vector2(width, chart.custom_minimum_size.y)
		chart.size = Vector2(width, chart.custom_minimum_size.y)  # as the container sorts it again
		var blank: float = chart.size.y - chart._center().y
		if width < 400.0 and (blank > ChartHemicycle.PAD + 0.5 or chart.custom_minimum_size.y >= 210.0 * 0.9):
			_fail("a %d px hemicycle leaves %.0f px under its seats in a %.0f px box" % [width, blank, chart.size.y])
		if width > 400.0 and not is_equal_approx(chart.custom_minimum_size.y, 210.0 * 0.9):
			_fail("a wide hemicycle is %.1f px tall, not the %.1f asked for" % [chart.custom_minimum_size.y, 210.0 * 0.9])
		chart.free()
	UiTheme.set_text_scale(was)


## A seat's angle from the left end of the floor: pi on the left, 0 on the right.
func _angle(p: Vector2) -> float:
	return atan2(-p.y, p.x)


func _check_points() -> void:
	var pts := ChartLine.points(PackedFloat64Array([0.0, 10.0]), Rect2(0, 0, 100, 50), Vector2(0, 10))
	if pts.size() != 2 or not pts[0].is_equal_approx(Vector2(0, 50)) or not pts[1].is_equal_approx(Vector2(100, 0)):
		_fail("points of [0, 10] over a 100x50 plot are %s" % [pts])


func _check_segments() -> void:
	var parts := [{"label": "a", "value": 1.0}, {"label": "b", "value": 1.0}, {"label": "c", "value": 2.0}]
	var rects := ChartStack.segments(parts, 102.0)
	var widths := [rects[0].size.x, rects[1].size.x, rects[2].size.x]
	if absf(widths[0] - 24.5) > 0.01 or absf(widths[1] - 24.5) > 0.01 or absf(widths[2] - 49.0) > 0.01:
		_fail("segments of 1:1:2 over 102 px are %s, not 24.5/24.5/49 with two 2 px gaps" % [widths])
	if absf(rects[2].end.x - 102.0) > 0.01:
		_fail("the segments and gaps end at %.2f, not the bar's 102 px" % rects[2].end.x)


func _check_fold() -> void:
	var parts: Array = []
	for i in 9:
		parts.append({"label": "p%d" % i, "value": 1.0 + i})
	var folded := ChartStack.fold(parts, "Others")
	if folded.size() != 8 or String(folded[7]["label"]) != "Others" or absf(float(folded[7]["value"]) - 17.0) > 1e-9:
		_fail("nine parts folded to %d, last %s" % [folded.size(), folded[-1]])


var _empty: VBoxContainer
var _one: VBoxContainer
var _two: VBoxContainer
var _signed: VBoxContainer
var _bars: VBoxContainer
var _stack: VBoxContainer
var _spark: Control
var _dots: VBoxContainer
var _range: VBoxContainer
var _fall: VBoxContainer
var _picked := ""


func _build_charts() -> void:
	# G3 S4: the bill's deficit as a waterfall, today to the bill, each change a step from the running total.
	_fall = ChartKit.waterfall(_box, "Deficit", {"label": "Today", "value": 147.0}, [
		{"label": "Health", "value": 43.6}, {"label": "Education", "value": -14.6}, {"label": "Income tax", "value": -17.9}],
		{"label": "With the bill", "value": 158.1})
	var months := [[2026, 1], [2026, 2], [2026, 3]]
	_empty = ChartKit.line(_box, "Empty", [{"label": "a", "values": PackedFloat64Array([5.0])}], [[2026, 1]])
	_one = ChartKit.line(_box, "One", [{"label": "a", "values": PackedFloat64Array([1.0, 2.0, 3.5])}], months, {"unit": "%"})
	_two = ChartKit.line(_box, "Two", [
		{"label": "a", "values": PackedFloat64Array([1.0, 2.0, 3.0])},
		{"label": "b", "values": PackedFloat64Array([3.0, 2.0, 1.0])}], months)
	_signed = ChartKit.line(_box, "Signed", [{"label": "g", "values": PackedFloat64Array([-1.0, 2.0])}],
		[[2026, 1], [2026, 2]], {"zero": true})
	_bars = ChartKit.bars(_box, "Bars", [{"label": "x", "value": 3.0}, {"label": "y", "value": 9.0}])
	_spark = ChartKit.spark(_box, PackedFloat64Array([1.0, 3.0, 2.0]), months)
	# V5.3 c' (the bureau audit's item 4): before and after per row, a reference line, a band.
	_dots = ChartKit.dots(_box, "Dots", [
		{"id": "a", "label": "A", "before": 4.8, "after": 5.1, "moved": true, "selected": true},
		{"id": "b", "label": "B", "before": 6.6, "after": 6.6},
		{"id": "c", "label": "C", "before": 5.0, "after": 4.98}], {"reference": 5.67, "band": Vector2(0.0, 5.2)})
	_range = ChartKit.range_bar(_box, "Range", 0.10, 0.13, 0.15)
	_stack = ChartKit.stack(_box, "Stack", [{"label": "a", "value": 1.0}, {"label": "b", "value": 3.0}], {"marker": 0.5})


func _chart(box: Node, script: Script) -> Control:
	for c in box.get_children():
		if c.get_script() == script:
			return c
	return null


func _text(box: Node) -> String:
	var out := ""
	for c in box.get_children():
		if c is Label:
			out += (c as Label).text + "\n"
	return out


func _check_charts() -> void:
	_check_waterfall()
	_check_small_steps_fold()
	_check_a_long_figure_is_never_cut()
	_check_the_name_column()
	_check_long_names_wrap()
	_check_figures_stay_inside()
	_check_balance()
	var empty := _chart(_empty, ChartLine)
	if empty == null or empty.has_line():
		_fail("one month drew a line")
	if not _text(_empty).contains("Fills in as the months pass."):
		_fail("a chart with one month does not say why it is empty: %s" % _text(_empty))
	if _one.get_node_or_null("Legend") != null:
		_fail("a single series carries a legend box")
	var legend := _two.get_node_or_null("Legend")
	if legend == null or legend.get_child_count() != 2:
		_fail("two series have no two-entry legend")
	var one := _chart(_one, ChartLine)
	var tip: String = one._get_tooltip(Vector2(one.size.x - 1.0, 10.0))
	if not tip.contains("3.5%") or not tip.contains("2026"):
		_fail("the hover at the right edge reads '%s', not the last month and 3.5%%" % tip)
	var signed := _chart(_signed, ChartLine)
	var plot: Rect2 = signed.plot_rect()
	var zy: float = signed.zero_y()
	if zy < plot.position.y or zy > plot.end.y:
		_fail("a series spanning zero has no zero line in its plot (y %.1f, plot %s)" % [zy, plot])
	var bars := _chart(_bars, ChartBars)
	for r in bars.bar_rects():
		if r.size.y > 24.0:
			_fail("a bar is %.0f px thick, past the 24 px cap" % r.size.y)
	var stack := _chart(_stack, ChartStack)
	if not stack.has_marker():
		_fail("the stack lost its marker")
	var seg_b := ChartStack.segments([{"label": "a", "value": 1.0}, {"label": "b", "value": 3.0}], stack.size.x)[1]
	if not String(stack._get_tooltip(seg_b.get_center())).begins_with("b"):
		_fail("the hover over the second segment does not name it")
	if _stack.get_node_or_null("Legend") == null:
		_fail("a stack has no legend")
	var dots := _chart(_dots, ChartDots)
	if dots == null:
		_fail("ChartKit.dots built no ChartDots")
	else:
		if dots.mark_x(0, "after") <= dots.mark_x(0, "before"):
			_fail("a rising row's after mark is not right of its before")
		var ref: float = dots.reference_x()
		if ref <= dots.mark_x(0, "before") or ref >= dots.mark_x(1, "before"):
			_fail("the reference line is not between the rows' values")
		if not dots.in_band(0) or not dots.in_band(2) or dots.in_band(1):
			_fail("the band does not mark exactly the rows inside it")
		dots.picked.connect(func(id: String) -> void: _picked = id)
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		click.position = Vector2(10.0, dots.row_height() * 1.5)
		dots._gui_input(click)
		if _picked != "b":
			_fail("a click on the second row picked '%s'" % _picked)
		if not String(dots._get_tooltip(Vector2(10.0, dots.row_height() * 0.5))).begins_with("A"):
			_fail("the hover over the first row does not name it")
		# Register in C: with a head row the rows start one row down; a click and a hover find the row under them.
		dots.setup(dots.data(), {"head": {"label": "Region", "value": "Now"}})
		_picked = ""
		click.position = Vector2(10.0, dots.row_height() * 2.5)
		dots._gui_input(click)
		if _picked != "b":
			_fail("under a head row, a click on the second row picked '%s'" % _picked)
		# Pass 2 T5 on #447: the reference's sentence on the head row never covers an axis-end figure.
		var rows: Array = [{"id": "a", "label": "A", "before": 4.0, "after": 4.0}, {"id": "b", "label": "B", "before": 6.0, "after": 6.0}]
		dots.setup(rows, {"head": {"label": "Region", "value": "Now", "reference": "the nation %s"}, "reference": 5.95})
		dots.size = Vector2(dots._lw() + dots._vw() + 300.0, dots.size.y)
		var ends: Array = dots.head_ends_shown()
		if not ends[0] or ends[1]:
			_fail("a reference by the axis's end: the end figures shown %s, wanted [true, false]" % [ends])
		dots.setup(rows, {"head": {"label": "Region", "value": "Now", "reference": "the nation %s"}, "reference": 5.0})
		if dots.head_ends_shown() != [true, true]:
			_fail("a reference mid-axis hides an end figure: %s" % [dots.head_ends_shown()])
		dots.setup(dots.data(), {"head": {"label": "Region", "value": "Now"}})
		_picked = ""
		click.position = Vector2(10.0, dots.row_height() * 0.5)
		dots._gui_input(click)
		if _picked != "":
			_fail("a click on the head row picked '%s'" % _picked)
		if not String(dots._get_tooltip(Vector2(10.0, dots.row_height() * 1.5))).begins_with("A"):
			_fail("under a head row, the hover over the first row does not name it")
	var rng := _chart(_range, ChartRange)
	if rng == null:
		_fail("ChartKit.range_bar built no ChartRange")
	else:
		var bar: Rect2 = rng.bar_rect()
		if rng.tick_x() <= bar.position.x or rng.tick_x() >= bar.end.x:
			_fail("the estimate's tick is not inside the range bar")
	if not _spark.has_line() or _spark.size.y > 40.0:
		_fail("a sparkline drew no line or is %.0f px tall" % _spark.size.y)


func _fail(message: String) -> void:
	_failures.append(message)


## Each step starts where the running total stood and ends where the change takes it; a change that widens the
## deficit is the bad tone, one that narrows it the good; the two totals are neutral and start at zero; every bar
## prints its signed figure (a waterfall without its numbers makes the reader add in the head).
func _check_waterfall() -> void:
	var chart: ChartWaterfall = _fall.get_meta("chart") if _fall != null and _fall.has_meta("chart") else null
	if chart == null:
		_fail("ChartKit.waterfall built no ChartWaterfall")
		return
	var today := chart.bar_rect(0)
	var health := chart.bar_rect(1)
	var education := chart.bar_rect(2)
	var tax := chart.bar_rect(3)
	var total := chart.bar_rect(4)
	if absf(today.position.x - chart.x_of(0.0)) > 0.5 or absf(today.end.x - chart.x_of(147.0)) > 0.5:
		_fail("today's bar is not 0 to 147: %s" % today)
	if absf(health.position.x - chart.x_of(147.0)) > 0.5 or absf(health.end.x - chart.x_of(190.6)) > 0.5:
		_fail("a rise of 43.6 does not run 147 to 190.6: %s" % health)
	if absf(education.end.x - chart.x_of(190.6)) > 0.5 or absf(education.position.x - chart.x_of(176.0)) > 0.5:
		_fail("a cut of 14.6 does not run back from 190.6 to 176: %s" % education)
	if absf(tax.position.x - chart.x_of(158.1)) > 0.5:
		_fail("the last step does not end at 158.1: %s" % tax)
	if absf(total.end.x - chart.x_of(158.1)) > 0.5 or absf(total.position.x - chart.x_of(0.0)) > 0.5:
		_fail("the bill's bar is not 0 to 158.1: %s" % total)
	if chart.bar_color(1) != UiTheme.BAD or chart.bar_color(2) != UiTheme.GOOD or chart.bar_color(0) != UiTheme.NEUTRAL_BAR:
		_fail("the waterfall's tones are wrong: %s %s %s" % [chart.bar_color(0), chart.bar_color(1), chart.bar_color(2)])
	# Pass 1 on #443: a long step name is cut to its column with an ellipsis, never drawn over its bar.
	var font := chart.get_theme_default_font()
	var cut: String = ChartWaterfall.fit(font, "Creation of Retail turnover tax, 0.0 → 2.0%", 80.0, 13)
	if not cut.ends_with("…") or font.get_string_size(cut, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x > 80.0:
		_fail("a long waterfall label is not cut to its column: '%s'" % cut)
	if ChartWaterfall.fit(font, "Today", 80.0, 13) != "Today":
		_fail("a short waterfall label was cut")
	# Decision 5 (gate T2 on #443): the palette skips the hue nearest the accent, in that hue's validated order.
	var france: Array = ChartStyle.series_for(Color("#2496ff"))
	if france.has(ChartStyle.CATEGORICAL[0]) or france.size() != 5:
		_fail("France's blue accent keeps the blue part: %s" % [france])
	var germany: Array = ChartStyle.series_for(Color("#ffd400"))
	if germany.has(ChartStyle.CATEGORICAL[3]) or germany[3] != ChartStyle.CATEGORICAL[5]:
		_fail("Germany's yellow keeps amber, or violet does not take its place: %s" % [germany])
	if ChartStyle.series_for(Color("#20b070"))[2] != ChartStyle.CATEGORICAL[5]:
		_fail("a green accent's order does not put violet third")
	if chart.figure(1) != "+43.6" or chart.figure(2) != "\u221214.6" or chart.figure(0) != "147":
		_fail("the waterfall's figures are %s, %s, %s" % [chart.figure(0), chart.figure(1), chart.figure(2)])
	# A total may carry the caller's own words; a step that rounds to nothing is never "-0.0"; zero is a line.
	var fall := ChartWaterfall.new()
	fall.setup({"label": "a", "value": -3.0, "figure": "3 bn"}, [{"label": "b", "value": -0.01}], {"label": "c", "value": -3.01})
	if fall.figure(0) != "3 bn" or fall.figure(1) != "0.0" or fall.figure(2) != "\u22123":
		_fail("the waterfall's own figures are %s, %s, %s" % [fall.figure(0), fall.figure(1), fall.figure(2)])
	if fall.zero_rect().size != Vector2(1.0, fall.row_height() * 3):
		_fail("the zero line is %s" % fall.zero_rect())
	fall.free()
	# Pass 2 T2 on #468: a step that reads as zero is neither good nor bad news, whichever way is worse.
	var flat := ChartWaterfall.new()
	flat.setup({"label": "a", "value": -3.0}, [{"label": "b", "value": 0.0}, {"label": "c", "value": -0.01}], {"label": "d", "value": -3.01}, {"worse_up": false})
	if flat.bar_color(1) != UiTheme.NEUTRAL_BAR or flat.bar_color(2) != UiTheme.NEUTRAL_BAR:
		_fail("steps that read 0.0 are toned %s and %s" % [flat.bar_color(1), flat.bar_color(2)])
	flat.setup({"label": "a", "value": -3.0}, [{"label": "b", "value": 0.0}, {"label": "c", "value": -1e-12}, {"label": "d", "value": -0.0000004}],
		{"label": "e", "value": -3.0}, {"worse_up": false, "step_text": EffectsStrip.sum_text, "zero_under": EffectsStrip.SUM_ZERO_BN})
	if flat.bar_color(1) != UiTheme.NEUTRAL_BAR or flat.bar_color(2) != UiTheme.NEUTRAL_BAR or flat.bar_color(3) != UiTheme.BAD:
		_fail("in sums, the steps read %s %s %s and are toned %s %s %s" % [flat.figure(1), flat.figure(2), flat.figure(3),
			flat.bar_color(1), flat.bar_color(2), flat.bar_color(3)])
	flat.free()
	# The author's rule (2026-11-28): given the caller's step_text, a step reads with its own unit, and the longest
	# figure the books can make fits the column beside the bar.
	var units := ChartWaterfall.new()
	units.setup({"label": "a", "value": -147.0}, [{"label": "b", "value": -143.6}, {"label": "c", "value": 0.023}],
		{"label": "d", "value": -290.6}, {"step_text": EffectsStrip.sum_text})
	if units.figure(1) != "\u2212143.6\u00a0bn\u00a0€" or units.figure(2) != "+23\u00a0m\u00a0€":
		_fail("the waterfall's steps read %s and %s, want their units" % [units.figure(1), units.figure(2)])
	units.free()
	var size := roundi(UiTheme.SIZE_SMALL * UiTheme.text_scale())
	for longest in ["\u2212888.8\u00a0bn\u00a0€", "+888\u00a0m\u00a0€", "+888\u00a0k\u00a0€"]:
		var wide := 6.0 + font.get_string_size(longest, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		if wide > ChartWaterfall.FIGURE_W * UiTheme.text_scale():
			_fail("'%s' needs %s px, the figure column is %s" % [longest, wide, ChartWaterfall.FIGURE_W * UiTheme.text_scale()])
	# At every text size Settings offers, the column the chart reserves holds the longest figure after its bar.
	var was := UiTheme.text_scale()
	for scale in SettingsPanel.TEXT_SCALES:
		UiTheme.set_text_scale(scale)
		var tall := ChartWaterfall.new()
		_box.add_child(tall)
		tall.setup({"label": "a", "value": 0.0}, [{"label": "b", "value": -888.8}], {"label": "c", "value": -888.8}, {"step_text": EffectsStrip.sum_text})
		tall.call("_measure")
		var drawn := font.get_string_size(tall.figure(1), HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(UiTheme.SIZE_SMALL * scale)).x
		if float(tall.get("_reserve")) < 6.0 + drawn:
			_fail("at text %s '%s' needs %s px, %s reserved" % [scale, tall.figure(1), 6.0 + drawn, tall.get("_reserve")])
		print("waterfall figure column at text %s: %s px for '%s' (%s px drawn)" % [scale, tall.get("_reserve"), tall.figure(1), drawn])
		tall.free()
	UiTheme.set_text_scale(was)


## The author's rule (2026-11-28): two or more steps under the caller's fold_under are ONE step, their sum, which a
## press or Enter unfolds to show each under it and folds again; one such step keeps its row. The bars still walk from
## the first total to the last.
func _check_small_steps_fold() -> void:
	var chart := ChartWaterfall.new()
	_box.add_child(chart)
	var start := {"label": "Today", "value": 147.0}
	var end := {"label": "With the bill", "value": 176.0084}
	var big_a := {"label": "A", "value": 43.6}
	var big_d := {"label": "D", "value": -14.6}
	var steps := [big_a, {"label": "B", "value": 0.012}, {"label": "C", "value": -0.004}, big_d, {"label": "E", "value": 0.0004}]
	var opts := {"step_text": EffectsStrip.sum_text, "fold_under": 0.05, "worse_up": false}
	chart.setup(start, steps, end, opts)
	chart.size = Vector2(480.0, chart.custom_minimum_size.y)
	_expect_rows(chart, "folded", ["Today", "A", "▸ 3 small changes", "D", "With the bill"])
	var fold := chart.find_child("FoldRow", true, false) as BaseButton
	if fold == null or not fold.visible or fold.focus_mode != Control.FOCUS_ALL:
		_fail("the folded row is no button the keyboard reaches")
		chart.queue_free()
		return
	var h := chart.row_height()
	if fold.get_rect() != Rect2(0.0, 2.0 * h, 480.0, h):
		_fail("the fold's button is not on its row: %s" % fold.get_rect())
	if chart.figure(2) != "+8.4\u00a0m\u00a0€" or absf(chart.bar_rect(3).end.x - chart.x_of(147.0 + 43.6 + 0.0084)) > 0.5:
		_fail("the fold reads %s and the next step starts at %s, want its sum" % [chart.figure(2), chart.bar_rect(3).end.x])
	fold.pressed.emit()
	_expect_rows(chart, "unfolded", ["Today", "A", "▾ 3 small changes", "B", "C", "E", "D", "With the bill"])
	if [chart.figure(2), chart.figure(3), chart.figure(4), chart.figure(5)] != ["+8.4\u00a0m\u00a0€", "+12\u00a0m\u00a0€", "\u22124.0\u00a0m\u00a0€", "+400\u00a0k\u00a0€"]:
		_fail("unfolded, the figures read %s %s %s %s" % [chart.figure(2), chart.figure(3), chart.figure(4), chart.figure(5)])
	# Under their fold, each walks from where the fold starts; the step after them starts where the fold ends.
	if absf(chart.bar_rect(3).position.x - chart.x_of(190.6)) > 0.5 or absf(chart.bar_rect(6).end.x - chart.x_of(190.6084)) > 0.5:
		_fail("unfolded, the bars do not walk: %s then %s" % [chart.bar_rect(3), chart.bar_rect(6)])
	if chart.custom_minimum_size.y != h * 8:
		_fail("unfolded, the chart asks for %s px for 8 rows of %s" % [chart.custom_minimum_size.y, h])
	# The rail sets the same chart up again on every repaint: it stays as the reader left it.
	chart.setup(start, steps, end, opts)
	if chart.row_count() != 8:
		_fail("a repaint folded the row again (%d rows)" % chart.row_count())
	fold.grab_focus()
	for down in [true, false]:
		var enter := InputEventKey.new()
		enter.keycode = KEY_ENTER
		enter.physical_keycode = KEY_ENTER
		enter.pressed = down
		root.push_input(enter)
	if chart.row_count() != 5 or root.gui_get_focus_owner() != fold:
		_fail("Enter on the unfolded row does not fold it and keep the keyboard (%d rows)" % chart.row_count())
	chart.setup(start, [big_a, {"label": "B", "value": 0.012}, big_d], end, opts)
	_expect_rows(chart, "one small step", ["Today", "A", "B", "D", "With the bill"])
	if fold.visible:
		_fail("the fold's button stays with nothing folded")
	chart.setup(start, steps, end, {"step_text": EffectsStrip.sum_text})
	if chart.row_count() != 7:
		_fail("a chart with no fold_under folded its steps (%d rows)" % chart.row_count())
	chart.queue_free()


## T11 on #468: a step's figure is never cut; its name takes the rest of the column and is cut alone.
func _check_a_long_figure_is_never_cut() -> void:
	var chart := ChartWaterfall.new()
	_box.add_child(chart)
	var tails := {1: ", 11.0 → 11.5% of GDP", 3: ", 7.4 → 7.5 € a passenger", 4: ", 4.0 → 4.1 pt"}
	var names := {1: "Health", 3: "Air passenger tax", 4: "High-income surcharge"}
	chart.unfolded = true
	chart.setup({"label": "Today", "value": 147.0}, [{"label": names[1], "tail": tails[1], "value": -14.6},
		{"label": names[3], "tail": tails[3], "value": 0.005}, {"label": names[4], "tail": tails[4], "value": 0.025}],
		{"label": "With the bill", "value": 132.4}, {"step_text": EffectsStrip.sum_text, "fold_under": 0.05})
	chart.size = Vector2(430.0, chart.custom_minimum_size.y)
	if not chart.has_method("shown"):
		_fail("the chart cuts a step's name and figure as one string")
		chart.queue_free()
		return
	var font := chart.get_theme_default_font()
	var fs: int = chart.call("_fs")
	var column: float = (chart.call("_area") as Vector2).x
	for i in tails:
		var drawn: String = chart.call("shown", i)
		var indent := ChartWaterfall.FOLD_INDENT if i > 2 else 0.0
		var last: String = drawn.split("
")[-1]
		if not last.ends_with(String(tails[i]).trim_prefix(", ")) or not drawn.begins_with(String(names[i]).left(4)) or "…" in drawn:
			_fail("step %d is drawn '%s', want its name and '%s' whole" % [i, drawn, tails[i]])
		for line in drawn.split("
"):
			var wide := indent + font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			if wide > column - 4.0:
				_fail("step %d's line '%s' takes %s px of a column ending at %s, before the bars" % [i, line, wide, column])
		if String(chart.label(i)) != String(names[i]) + String(tails[i]):
			_fail("step %d's whole text, said on a hover, is '%s'" % [i, chart.label(i)])
	chart.queue_free()


## The name column is label_w, or what a tail alone needs: a long name never takes the bars' room (a RECORD kept from
## #468, the bars a fifth shorter). It is measured again on a new theme and on a new setup (QA's survivors w1, w2).
func _check_the_name_column() -> void:
	var chart := ChartWaterfall.new()
	_box.add_child(chart)
	var start := {"label": "Today", "value": -147.0}
	var end := {"label": "With the bill", "value": -147.0}
	var opts := {"label_w": 190.0, "step_text": EffectsStrip.sum_text}
	chart.setup(start, [{"label": "Creation of Plastic packaging tax", "tail": ", 7.4 → 7.5 € a passenger", "value": 0.4}], end, opts)
	chart.size = Vector2(430.0, chart.custom_minimum_size.y)
	var column: float = (chart.call("_area") as Vector2).x
	if column != 190.0:
		_fail("a long name widens the name column to %s, want its 190" % column)
	var long := ", 123 456 → 234 567 € a passenger a year"
	chart.setup(start, [{"label": "Air passenger tax", "tail": long, "value": 0.4}], end, opts)
	var wider: float = (chart.call("_area") as Vector2).x
	var font := chart.get_theme_default_font()
	var needs := font.get_string_size(long.trim_prefix(", "), HORIZONTAL_ALIGNMENT_LEFT, -1, chart.call("_fs")).x
	if wider < needs + 4.0 or wider > ceilf(needs) + 9.0:
		_fail("a tail needing %s px gets a column of %s" % [needs, wider])
	UiTheme.set_text_scale(0.9)
	chart.notification(Control.NOTIFICATION_THEME_CHANGED)
	var smaller: float = (chart.call("_area") as Vector2).x
	UiTheme.set_text_scale(1.0)
	chart.notification(Control.NOTIFICATION_THEME_CHANGED)
	if smaller >= wider:
		_fail("at text 90 the column stays %s px (%s at text 100)" % [smaller, wider])
	chart.queue_free()


## A name too long for its row wraps onto a second line, its figures under it, and the rows below make room: never cut
## ("Creation of Plasti...", a RECORD kept from #468).
func _check_long_names_wrap() -> void:
	var chart := ChartWaterfall.new()
	_box.add_child(chart)
	var opts := {"label_w": 190.0, "step_text": EffectsStrip.sum_text}
	chart.setup({"label": "Today", "value": -147.0}, [
		{"label": "Creation of Plastic packaging tax", "tail": ", 0.0 → 0.6 €/kg", "value": 0.4},
		{"label": "Together, and what the rows alone miss", "value": -0.4}], {"label": "With the bill", "value": -147.0}, opts)
	chart.size = Vector2(430.0, chart.custom_minimum_size.y)
	if not chart.has_method("row_top"):
		_fail("a waterfall row has one line only: a long name is cut")
		chart.queue_free()
		return
	var h := chart.row_height()
	var names := {1: "Creation of Plastic packaging tax", 2: "Together, and what the rows alone miss"}
	for i in names:
		var drawn: String = chart.call("shown", i)
		if "…" in drawn or not " ".join(drawn.split("
")).begins_with(names[i]):
			_fail("row %d is drawn '%s', want '%s' whole" % [i, drawn, names[i]])
		var next: float = chart.call("row_top", i + 1)
		if drawn.split("
").size() < 2 or next - float(chart.call("row_top", i)) <= h:
			_fail("row %d does not make room for its lines: '%s', %s px" % [i, drawn, next - float(chart.call("row_top", i))])
		if chart.bar_rect(i).position.y < chart.call("row_top", i) or chart.bar_rect(i).end.y > float(chart.call("row_top", i)) + h:
			_fail("row %d's bar is off its first line: %s" % [i, chart.bar_rect(i)])
		var hover: String = chart._get_tooltip(Vector2(10.0, next - 2.0))
		if not hover.begins_with(chart.label(i)):
			_fail("the hover on row %d's last line says '%s'" % [i, hover])
	var foot: float = chart.call("row_top", chart.row_count())
	if chart.custom_minimum_size.y != foot or chart.zero_rect().size.y != foot:
		_fail("the chart asks %s px, draws zero to %s, its rows end at %s" % [chart.custom_minimum_size.y, chart.zero_rect().size.y, foot])
	chart.queue_free()


## A bar at the chart's far end keeps its figure inside the chart ("+232.8 bn" ran 3 px past it, QA on #468).
func _check_figures_stay_inside() -> void:
	var chart := ChartWaterfall.new()
	_box.add_child(chart)
	for scale in [1.0, 0.9]:
		UiTheme.set_text_scale(scale)
		chart.setup({"label": "Today", "value": -147.0}, [{"label": "Pensions", "value": 232.8}],
			{"label": "Surplus with the bill", "value": 85.8, "figure": "85 800 000 000 €"}, {"worse_up": false, "step_text": EffectsStrip.sum_text})
		chart.size = Vector2(430.0, chart.custom_minimum_size.y)
		var font := chart.get_theme_default_font()
		for i in chart.row_count():
			var ends: float = chart.bar_rect(i).end.x + 6.0 + font.get_string_size(chart.figure(i), HORIZONTAL_ALIGNMENT_LEFT, -1, chart.call("_fs")).x
			if ends > chart.size.x:
				_fail("text %s: '%s' ends %.1f px past the chart" % [scale, chart.figure(i), ends - chart.size.x])
	UiTheme.set_text_scale(1.0)
	chart.queue_free()


## The bill document's balance (Design's option C): a drawn scale in round steps, each figure at the end its bar
## reaches, and a side's bar cut into its changes only when they all pull its way, add up to it and each shows.
func _check_balance() -> void:
	var five := []
	for i in 5:
		five.append({"name": "Line %d" % i, "value": -14.56})
	var chart := _balance(-147.0, [[-72.8, five], [5.7, [{"name": "Big", "value": 5.695}, {"name": "Tiny", "value": 0.005}]]], -214.1)
	if chart.ticks() != PackedFloat64Array([-250.0, -200.0, -150.0, -100.0, -50.0, 0.0]):
		_fail("a deficit to 219 bn is scaled %s, want every 50 down to 250" % chart.ticks())
	if absf(chart.zero_rect().position.x - chart.x_of(0.0)) > 1.0:
		_fail("the zero line is not at zero")
	for i in chart.row_count():
		if not chart.accessibility_name.contains("%s: %s" % [chart.label(i), chart.figure(i)]):
			_fail("a screen reader is not told row %d: '%s'" % [i, chart.accessibility_name])
	_expect_figure_side(chart, "a deficit today", 0, true)
	_expect_figure_side(chart, "a widening step", 1, true)
	_expect_figure_side(chart, "a narrowing step", 2, false)
	_expect_figure_side(chart, "a deficit with the bill", 3, true)
	if chart.bar_color(0) != UiTheme.NEUTRAL_BAR or chart.bar_color(1) != UiTheme.BAD or chart.bar_color(2) != UiTheme.GOOD:
		_fail("the balance's tones are wrong")
	var cuts: Array = chart.cut_rects(1)
	if cuts.size() != 5:
		_fail("five changes the same way, each wide enough, cut the bar into %d" % cuts.size())
	else:
		var whole: Rect2 = chart.bar_rect(1)
		for i in 4:
			if absf((cuts[i] as Rect2).position.x - (cuts[i + 1] as Rect2).end.x - 2.0) > 0.5:
				_fail("cuts %d and %d are not 2 px apart: %s %s" % [i, i + 1, cuts[i], cuts[i + 1]])
		# In data order from today's end: the first change is the rightmost cut of a widening bar.
		if absf((cuts[0] as Rect2).end.x - whole.end.x) > 1.5 or absf((cuts[4] as Rect2).position.x - whole.position.x) > 1.5:
			_fail("the cuts do not fill the bar from today's end: %s in %s" % [cuts, whole])
	if not chart.cut_rects(2).is_empty():
		_fail("a change too thin to see cut the bar")
	_expect_figures_clear(chart, "a deficit")
	# Each bar and its figure stand on the row's name line, the line under it (the author on #478).
	for i in chart.row_count():
		var line: float = chart.name_y(i)
		if absf(chart.bar_rect(i).get_center().y - line) > 1.0 or absf(chart.figure_rect(i).get_center().y - line) > 1.0:
			_fail("row %d ('%s'): the bar %s and the figure %s stand off the name line at %s" % [i, chart.sub(i), chart.bar_rect(i), chart.figure_rect(i), line])
	if absf(chart.title_y() - chart.side_y()) > 0.5:
		_fail("the chart's title stands at %s, the side names at %s" % [chart.title_y(), chart.side_y()])
	chart.queue_free()
	# Through zero: the surplus side is drawn and named, and a surplus's figure stands at its right end.
	chart = _balance(-147.0, [[203.7, []], [22.4, [{"name": "VAT", "value": 22.4}]]], 79.1)
	_expect_figure_side(chart, "through zero, today", 0, true)
	_expect_figure_side(chart, "through zero, less spending", 1, false)
	_expect_figure_side(chart, "a surplus with the bill", 3, false)
	var names: Array = chart.side_names()
	if names.map(func(n: Array) -> String: return n[0]) != ["Deficit side", "Surplus side"] \
			or (names[1][1] as float) < chart.x_of(0.0) or (names[0][1] as float) > chart.x_of(0.0):
		_fail("the sides are named %s round zero at %s" % [names, chart.x_of(0.0)])
	if chart.cut_rects(2).size() != 1:
		_fail("a side of one change is not drawn as its one cut")
	_expect_figures_clear(chart, "through zero")
	chart.queue_free()
	# Changes that pull apart, and changes that do not add up to the bar (an amendment's tabled rows), draw the net.
	chart = _balance(-11.6, [[-10.0, [{"name": "a", "value": -20.0}, {"name": "b", "value": 10.0}]],
		[12.7, [{"name": "c", "value": 5.0}, {"name": "d", "value": 4.0}]]], -8.9)
	if not chart.cut_rects(1).is_empty() or not chart.cut_rects(2).is_empty():
		_fail("mixed or short changes cut a bar: %s %s" % [chart.cut_rects(1), chart.cut_rects(2)])
	_expect_figures_clear(chart, "the net bars")
	chart.queue_free()
	# A side that moves nothing: a mark at the running balance, neutral, its figure to the right; a surplus alone
	# names its side with the unit.
	chart = _balance(4.0, [[0.0, [{"name": "a", "value": -2.9}, {"name": "b", "value": 2.9}]], [1.0, []]], 5.0)
	var mark: Rect2 = chart.bar_rect(1)
	if mark.size.x > 2.0 or absf(mark.get_center().x - chart.x_of(4.0)) > 1.0 or chart.bar_color(1) != UiTheme.NEUTRAL_BAR \
			or not chart.cut_rects(1).is_empty():
		_fail("a side that moves nothing draws %s" % mark)
	_expect_figure_side(chart, "a side that moves nothing", 1, false)
	if chart.side_names().map(func(n: Array) -> String: return n[0]) != ["Surplus unit"]:
		_fail("a surplus alone names its sides %s" % [chart.side_names()])
	_expect_figures_clear(chart, "a surplus")
	chart.queue_free()
	# A bar that ends by the zero line, with no surplus side: its figure still stays on the chart.
	chart = _balance(-5.0, [[4.9, []]], -0.1)
	_expect_figures_clear(chart, "ending by zero")
	chart.queue_free()
	# A balance of nothing is read out and drawn on one side: not a deficit.
	chart = _balance(-5.0, [[5.0, []]], 0.0)
	if not chart.accessibility_name.ends_with("With the bill: 0 bn, Surplus side"):
		_fail("a zero balance is read '%s'" % chart.accessibility_name)
	chart.queue_free()


func _balance(start: float, steps: Array, end: float) -> Control:
	var built := steps.map(func(s: Array) -> Dictionary: return {"label": "Side", "sub": "changes", "value": s[0], "parts": s[1]})
	var chart: Control = ChartKit.balance(_box, {"label": "Today", "sub": "", "value": start, "figure": "%d bn" % absf(start)}, built,
		{"label": "With the bill", "sub": "", "value": end, "figure": "%d bn" % absf(end)}, {"title": "The balance",
			"deficit": "Deficit side", "surplus": "Surplus side", "surplus_only": "Surplus unit", "step_text": EffectsStrip.sum_text})
	chart.size = Vector2(1008.0, chart.custom_minimum_size.y)
	return chart


func _expect_figure_side(chart: Control, leg: String, row: int, left: bool) -> void:
	var bar: Rect2 = chart.bar_rect(row)
	var figure: Rect2 = chart.figure_rect(row)
	if left != (figure.end.x <= bar.position.x) or (not left) != (figure.position.x >= bar.end.x):
		_fail("%s: the figure '%s' at %s is not %s of its bar %s" % [leg, chart.figure(row), figure, "left" if left else "right", bar])


## No figure runs off the chart or into the names at its left.
func _expect_figures_clear(chart: Control, leg: String) -> void:
	for i in chart.row_count():
		var figure: Rect2 = chart.figure_rect(i)
		if figure.position.x < chart.name_width() - 0.5 or figure.end.x > chart.size.x + 0.5:
			_fail("%s: '%s' at %s leaves the plot (%s to %s)" % [leg, chart.figure(i), figure, chart.name_width(), chart.size.x])


func _expect_rows(chart: ChartWaterfall, leg: String, want: Array) -> void:
	var got: Array = range(chart.row_count()).map(func(i) -> String: return chart.label(i))
	if got != want:
		_fail("%s: the rows read %s, want %s" % [leg, got, want])


func _finish() -> void:
	if _failures.is_empty():
		print("test_chart_kit: all checks passed")
		quit(0)
		return
	for f in _failures:
		printerr("FAIL: %s" % f)
	quit(1)
