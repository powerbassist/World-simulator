extends Control

## A line over time (chart_kit.gd's `line()`): a hairline grid at round ticks, the
## first and last month under the plot, one 2px line per series with a dot and its
## value at the end -- never a number on every point. The hover names the nearest
## month and every series' value there.
##
## Two marks the Economy page adds (docs/design/v5.4-economy.md, R2), both opts: a FAN, the forecast's range
## from today's point to a later month -- two straight edges that hold 3:1 on the sheet and a faint fill, the two ends
## printed, the exact path never drawn (cycle-model section 6) -- and a REFERENCE line, a level the series is pulled
## toward (the trend; the structural rate), dashed across the whole plot.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const DateText = preload("res://src/ui/date_text.gd")
const ChartStyle = preload("res://src/ui/chart_style.gd")
const Num = preload("res://src/ui/num.gd")

const DOT_R := 4.0
const RING := 2.0
const PAD := 6.0

var _series: Array = []
var _months: Array = []
var _unit := ""
var _zero := false
var _range := Vector2(0.0, 1.0)
var _spark := false
## opts.ink: the one series in the text colour, not a palette slot (a single-measure chart: the economy's three).
var _ink := false
## opts.fan: {ahead: months past today, lo, hi, places, mark: the vote's label or ""}; empty draws none.
var _fan := {}
## opts.ref: {value, text}: a level, dashed across the plot and named at its left end; empty draws none.
var _ref := {}


func setup(series: Array, months: Array, opts := {}) -> void:
	_series = series
	_months = months
	_unit = String(opts.get("unit", ""))
	_zero = bool(opts.get("zero", false))
	_spark = bool(opts.get("spark", false))
	_ink = bool(opts.get("ink", false))
	_fan = opts.get("fan", {})
	_ref = opts.get("ref", {})
	if opts.has("fixed"):
		_range = opts["fixed"]
	else:
		var lo := INF
		var hi := -INF
		for s in series:
			for v in (s["values"] as PackedFloat64Array):
				lo = minf(lo, v)
				hi = maxf(hi, v)
		if lo > hi and _fan.is_empty():
			lo = 0.0
			hi = 1.0
		if not _fan.is_empty():
			# The fan's two ends are always inside the axis (the spec's N5).
			lo = minf(lo, float(_fan["lo"]))
			hi = maxf(hi, float(_fan["hi"]))
		_range = ChartStyle.nice_range(lo, hi, _zero, float(opts.get("min_span", 1.0)))
	# No line, no plot: an empty grid with an invented scale reads as data. The
	# builder's caption says the chart fills in.
	custom_minimum_size = Vector2(0.0, ChartStyle.HEIGHT * UiTheme.text_scale() if has_line() else 0.0)
	if _spark:
		custom_minimum_size = Vector2(ChartStyle.SPARK.x, ChartStyle.SPARK.y * UiTheme.text_scale())
	mouse_filter = Control.MOUSE_FILTER_PASS
	queue_redraw()


## Evenly spaced along x, the range mapped onto the plot with y growing upward. `slots` is the number of month slots the
## plot's width is shared by when the values fill only its first part (a fan follows them); 0 means the values fill it.
static func points(values: PackedFloat64Array, plot: Rect2, range: Vector2, slots := 0) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := values.size()
	var across := maxi(n, slots)
	var span := maxf(range.y - range.x, 1e-9)
	for i in n:
		var x := plot.position.x + (plot.size.x * (float(i) / float(across - 1)) if across > 1 else 0.0)
		var y := plot.position.y + plot.size.y * (1.0 - (values[i] - range.x) / span)
		out.append(Vector2(x, y))
	return out


func has_line() -> bool:
	if not _fan.is_empty() and not _series.is_empty() and (_series[0]["values"] as PackedFloat64Array).size() >= 1:
		return true  # the opening: today's point, then the fan
	for s in _series:
		if (s["values"] as PackedFloat64Array).size() >= 2:
			return true
	return false


## Where the zero line sits, or -1 when the range does not cross zero.
func zero_y() -> float:
	if _range.x > 0.0 or _range.y < 0.0:
		return -1.0
	var plot := plot_rect()
	return plot.position.y + plot.size.y * (1.0 - (0.0 - _range.x) / maxf(_range.y - _range.x, 1e-9))


## The month slots the plot's width is shared by: the history's points and the months of the fan after today's.
func _slots() -> int:
	var n := (_series[0]["values"] as PackedFloat64Array).size() if not _series.is_empty() else 0
	return n + (int(_fan["ahead"]) if not _fan.is_empty() else 0)


## The fan in plot pixels: today's point, and the range's two ends at the vote's month (the plot's right edge).
## {} without a fan.
func fan_points() -> Dictionary:
	if _fan.is_empty():
		return {}
	var plot := plot_rect()
	var values: PackedFloat64Array = _series[0]["values"]
	var today := points(PackedFloat64Array([values[-1]]), plot, _range, 1)[0]
	today.x = plot.position.x + plot.size.x * (float(values.size() - 1) / float(maxi(_slots() - 1, 1)))
	var span := maxf(_range.y - _range.x, 1e-9)
	var hi := Vector2(plot.end.x, plot.position.y + plot.size.y * (1.0 - (float(_fan["hi"]) - _range.x) / span))
	var lo := Vector2(plot.end.x, plot.position.y + plot.size.y * (1.0 - (float(_fan["lo"]) - _range.x) / span))
	return {"today": today, "hi": hi, "lo": lo}


## A fan end's figure with the unit's symbol only ("%" of "% of GDP"): the sheet's title says the rest, and the ends sit in a narrow margin.
func _end_text(v: float) -> String:
	return Num.f(v, int(_fan.get("places", 1))) + _unit.split(" ")[0]


func _font_size() -> int:
	return roundi(UiTheme.SIZE_MICRO * UiTheme.text_scale())


## The plot inside the tick labels (left), the month band (below) and the end
## value (right), measured off the text rather than guessed.
func plot_rect() -> Rect2:
	if _spark:
		return Rect2(DOT_R, DOT_R, maxf(size.x - DOT_R * 2.0, 1.0), maxf(size.y - DOT_R * 2.0, 1.0))
	var font := get_theme_default_font()
	var fs := _font_size()
	var left := 0.0
	for t in ChartStyle.ticks(_range):
		left = maxf(left, font.get_string_size(ChartStyle.tick_text(t, _range), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	var right := 0.0
	if _fan.is_empty():
		for s in _series:
			var values: PackedFloat64Array = s["values"]
			if values.size() >= 2:
				right = maxf(right, font.get_string_size(ChartStyle.figure(values[-1]) + _unit, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	else:
		# The fan's two printed ends take the end value's place at the right.
		right = maxf(font.get_string_size(_end_text(float(_fan["lo"])), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x,
			font.get_string_size(_end_text(float(_fan["hi"])), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	var band := font.get_height(fs) + PAD
	# The vote's name sits over its mark, on a band of its own above the plot.
	var top := DOT_R + RING + (font.get_height(fs) + 2.0 if String(_fan.get("mark", "")) != "" else 0.0)
	return Rect2(left + PAD, top, maxf(size.x - left - right - PAD * 3.0, 1.0),
		maxf(size.y - band - top, 1.0))


func _draw() -> void:
	if not has_line():
		return
	if _spark:
		_draw_spark()
		return
	var font := get_theme_default_font()
	var fs := _font_size()
	var plot := plot_rect()
	var span := maxf(_range.y - _range.x, 1e-9)
	for t in ChartStyle.ticks(_range):
		var y := plot.position.y + plot.size.y * (1.0 - (t - _range.x) / span)
		var grid := UiTheme.TEXT_DIM if (_zero and absf(t) < 1e-9) else UiTheme.EDGE
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), grid, 1.0)
		draw_string(font, Vector2(0.0, y + fs * 0.35), ChartStyle.tick_text(t, _range), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT_DIM)
	if _months.size() >= 1:
		var base := plot.end.y + font.get_ascent(fs) + PAD * 0.5
		var first := _month_text(0)
		var first_w := font.get_string_size(first, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, Vector2(plot.position.x, base), first, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT_DIM)
		var taken := plot.position.x + first_w  # the right end of what is printed under the plot so far
		if _months.size() >= 2:
			var last := _month_text(_months.size() - 1)
			var w := font.get_string_size(last, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var last_x := plot.end.x - w
			if not _fan.is_empty():
				# With a fan, the last month of the history is under today's point.
				last_x = clampf(float(fan_points()["today"].x) - w * 0.5, taken + PAD, plot.end.x - w)
			draw_string(font, Vector2(last_x, base), last, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT_DIM)
			taken = last_x + w
		# ...and the vote's date is the right end, when there is room for it.
		var date := String(_fan.get("date", ""))
		var dw := font.get_string_size(date, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if date != "" and plot.end.x - dw >= taken + PAD:
			draw_string(font, Vector2(plot.end.x - dw, base), date, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT_DIM)
	_draw_fan(font, fs, plot)
	_draw_ref(plot, span)
	for i in _series.size():
		var values: PackedFloat64Array = _series[i]["values"]
		if values.size() < 1 or (values.size() < 2 and _fan.is_empty()):
			continue
		var color: Color = UiTheme.TEXT if _ink and _series.size() == 1 else ChartStyle.SERIES[mini(i, ChartStyle.SERIES.size() - 1)]
		var pts := points(values, plot, _range, _slots())
		if pts.size() >= 2:
			draw_polyline(pts, color, 2.0, true)
		var end := pts[-1]
		draw_circle(end, DOT_R + RING, UiTheme.HULL)
		draw_circle(end, DOT_R, color)
		if _fan.is_empty():
			draw_string(font, Vector2(end.x + PAD, end.y + fs * 0.35), ChartStyle.figure(values[-1]) + _unit,
				HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT)
	_draw_ref_word(font, fs, plot, span)


## The fan: a faint fill between two straight edges from today's point, the two ends printed beside the right edge, and
## the vote's mark there when the fan reaches it. Every figure a chart carries is also printed (the spec's reading rule).
func _draw_fan(font: Font, fs: int, plot: Rect2) -> void:
	if _fan.is_empty():
		return
	var f := fan_points()
	if absf(f["hi"].y - f["lo"].y) > 0.5:  # a nation with no cycle has a range of one value: edges only, no sliver to fill
		draw_colored_polygon(PackedVector2Array([f["today"], f["hi"], f["lo"]]), Color(UiTheme.NEUTRAL_BAR, 0.45))
	draw_line(f["today"], f["hi"], UiTheme.TEXT_DIM, 1.5, true)
	draw_line(f["today"], f["lo"], UiTheme.TEXT_DIM, 1.5, true)
	var x: float = plot.end.x + PAD
	var top_text := _end_text(float(_fan["hi"]))
	var bottom_text := _end_text(float(_fan["lo"]))
	var h := font.get_height(fs)
	var up: float = f["hi"].y
	var down: float = f["lo"].y
	if top_text == bottom_text:
		# Both ends round to one figure: said once, between the edges.
		var mid := (up + down) * 0.5
		draw_string(font, Vector2(x, mid - h * 0.5 + font.get_ascent(fs)), top_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT)
	else:
		# Two labels, spaced by their real height: when the ends are closer than that, they part around their middle.
		if down - up < h:
			var centre := (up + down) * 0.5
			up = centre - h * 0.5
			down = centre + h * 0.5
		draw_string(font, Vector2(x, up - h * 0.5 + font.get_ascent(fs)), top_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT)
		draw_string(font, Vector2(x, down - h * 0.5 + font.get_ascent(fs)), bottom_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT)
	var mark := String(_fan.get("mark", ""))
	if mark != "":
		draw_line(Vector2(plot.end.x, plot.position.y), Vector2(plot.end.x, plot.end.y), UiTheme.TEXT_DIM, 1.0)
		var w := font.get_string_size(mark, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, Vector2(plot.end.x - w - 3.0, plot.position.y - 3.0), mark, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT_DIM)


## The reference level: dashed across the plot, under the series; its word comes after them (_draw_ref_word).
## Not drawn when the axis does not reach it.
func _draw_ref(plot: Rect2, span: float) -> void:
	var y := _ref_y(plot, span)
	if y < 0.0:
		return
	draw_dashed_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), UiTheme.TEXT_DIM, 1.0, 4.0)


## The dash's y in pixels, or -1 when there is none or the axis does not reach it.
func _ref_y(plot: Rect2, span: float) -> float:
	if _ref.is_empty():
		return -1.0
	var v := float(_ref["value"])
	if v < _range.x or v > _range.y:
		return -1.0
	return plot.position.y + plot.size.y * (1.0 - (v - _range.x) / span)


## The reference's word, drawn over everything and placed where nothing passes: scanned from the left along the side of
## the dash the series does not start on (below it when the series starts at or above the level), then the other side;
## a spot is free when no point of the series, of a fan edge, or either dot falls in its box. With none free it takes the
## first spot, left of the dash.
func _draw_ref_word(font: Font, fs: int, plot: Rect2, span: float) -> void:
	var box := ref_word_box(font, fs, plot, span)
	if box.size == Vector2.ZERO:
		return
	draw_string(font, Vector2(box.position.x, box.position.y + font.get_ascent(fs)), String(_ref["text"]),
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT_DIM)


## Where the word goes, as its box (empty without a reference line); public so a test reads the placement.
func ref_word_box(font: Font, fs: int, plot: Rect2, span: float) -> Rect2:
	var y := _ref_y(plot, span)
	if y < 0.0:
		return Rect2()
	var size := font.get_string_size(String(_ref["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var obstacles := obstacles_of(plot)
	var first := 0.0
	if not _series.is_empty() and (_series[0]["values"] as PackedFloat64Array).size() > 0:
		first = float((_series[0]["values"] as PackedFloat64Array)[0])
	var below_first := first >= float(_ref["value"])
	for below in [below_first, not below_first]:
		var top := y + 2.0 if below else y - 2.0 - size.y
		var x := plot.position.x + PAD * 0.5
		while x + size.x <= plot.end.x:
			var box := Rect2(x, top, size.x, size.y)
			if not box_hit(box.grow(2.0), obstacles):
				return box
			x += 4.0
	return Rect2(plot.position.x + PAD * 0.5, y - 2.0 - size.y, size.x, size.y)


## Points along the marks a word must stay clear of: the series' line, a fan's two edges, and the dots, each as a sample every 3 px.
func obstacles_of(plot: Rect2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var runs: Array = []
	if not _series.is_empty():
		var values: PackedFloat64Array = _series[0]["values"]
		if values.size() > 0:
			var pts := points(values, plot, _range, _slots())
			runs.append(pts)
			out.append(pts[-1])
			out.append(pts[-1] + Vector2(DOT_R + RING, 0.0))
			out.append(pts[-1] - Vector2(DOT_R + RING, 0.0))
			out.append(pts[-1] + Vector2(0.0, DOT_R + RING))
			out.append(pts[-1] - Vector2(0.0, DOT_R + RING))
	if not _fan.is_empty():
		var f := fan_points()
		runs.append(PackedVector2Array([f["today"], f["hi"]]))
		runs.append(PackedVector2Array([f["today"], f["lo"]]))
	for run in runs:
		for i in run.size() - 1:
			var a: Vector2 = run[i]
			var b: Vector2 = run[i + 1]
			var steps := maxi(int(a.distance_to(b) / 3.0), 1)
			for k in steps + 1:
				out.append(a.lerp(b, float(k) / float(steps)))
	return out


func box_hit(box: Rect2, obstacles: PackedVector2Array) -> bool:
	for pt in obstacles:
		if box.has_point(pt):
			return true
	return false


## The trend beside a figure: the line in the de-emphasis grey, only the current
## month in the series colour -- no grid, no labels; the figure beside it is the value.
func _draw_spark() -> void:
	var values: PackedFloat64Array = _series[0]["values"]
	var pts := points(values, plot_rect(), _range)
	var zy := zero_y() if _zero else -1.0
	if zy >= 0.0:
		var plot := plot_rect()
		draw_line(Vector2(plot.position.x, zy), Vector2(plot.end.x, zy), UiTheme.EDGE, 1.0)
	draw_polyline(pts, UiTheme.TEXT_DIM, 2.0, true)
	draw_circle(pts[-1], DOT_R - 1.0, ChartStyle.SERIES[0])


func _month_text(i: int) -> String:
	var ym: Array = _months[i]
	return DateText.month_year(int(ym[1]), int(ym[0]))


## The nearest month under the pointer, and each series' value there.
func _get_tooltip(at: Vector2) -> String:
	if not has_line() or _months.is_empty():
		return ""
	var plot := plot_rect()
	var n := _months.size()
	var i := clampi(roundi((at.x - plot.position.x) / plot.size.x * float(maxi(_slots(), n) - 1)), 0, maxi(_slots(), n) - 1)
	if i >= n:
		return ""  # past today: the fan's ends are printed, the path is not drawn
	var lines := PackedStringArray([_month_text(i)])
	for s in _series:
		var values: PackedFloat64Array = s["values"]
		if i < values.size():
			lines.append("%s  %s%s" % [String(s["label"]), ChartStyle.figure(values[i]), _unit])  # i18n: row-ok chart data, the caller passes shown text
	return "\n".join(lines)
