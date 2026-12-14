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
const ChartBill = preload("res://src/ui/chart_bill.gd")
const Num = preload("res://src/ui/num.gd")

const DOT_R := 4.0
const RING := 2.0
const PAD := 6.0
## A fan takes at most half the plot's height: the axis spans at least this many times the fan's own range.
const FAN_ROOM := 2.0
## Today's figure stands this far from the reference's dash, or it reads as the level's own (3 px at interface 0.75).
const DASH_CLEAR := 4.0

var _series: Array = []
var _months: Array = []
var _unit := ""
var _zero := false
var _range := Vector2(0.0, 1.0)
var _spark := false
## opts.ink: the one series in the text colour, not a palette slot (a single-measure chart: the economy's three).
var _ink := false
## opts.fan: {ahead: months past today, lo, hi, places, mark: the vote's label or "", note: a line under the mark, tip: the
## hover over the fan, bill: {text, color, lo, hi} the line about the player's finance bill and, with lo and hi, the fan
## redrawn there as an accent outline}; empty draws none. Without lo and hi the forecast is still computing: the months, the
## mark and the head lines are laid out and only the wedge and its two figures wait, so nothing moves when it lands
## (Design's take on #577).
var _fan := {}
## opts.ref: {value, text}: a level, dashed across the plot and named at its left end; empty draws none.
var _ref := {}
## opts.past: with a fan, the months of past the width keeps whatever the history holds, so today's point never moves.
var _past := 0
## opts.end_label: the series' figure at its right end; a page that prints it elsewhere turns it off.
var _end_label := true
## opts.dot: today's figure in the caller's own text, printed beside today's point, where no line passes; "" prints none.
var _dot := ""
## head_font's copy and the face it was taken from: a theme re-apply hands in a new one.
var _wide_space: FontVariation
var _wide_from: Font


func setup(series: Array, months: Array, opts := {}) -> void:
	_series = series
	_months = months
	_unit = String(opts.get("unit", ""))
	_zero = bool(opts.get("zero", false))
	_spark = bool(opts.get("spark", false))
	_ink = bool(opts.get("ink", false))
	_fan = opts.get("fan", {})
	_ref = opts.get("ref", {})
	_past = int(opts.get("past", 0))
	_end_label = bool(opts.get("end_label", true))
	_dot = String(opts.get("dot", ""))
	if opts.has("fixed"):
		_range = opts["fixed"]
	else:
		var lo := INF
		var hi := -INF
		for s in series:
			for v in (s["values"] as PackedFloat64Array):
				lo = minf(lo, v)
				hi = maxf(hi, v)
		if lo > hi and not _fan.has("lo"):
			lo = 0.0
			hi = 1.0
		var least := float(opts.get("min_span", 1.0))
		if _fan.has("lo"):
			# The fan's two ends are always inside the axis (the spec's N5).
			lo = minf(lo, float(_fan["lo"]))
			hi = maxf(hi, float(_fan["hi"]))
			least = maxf(least, FAN_ROOM * (float(_fan["hi"]) - float(_fan["lo"])))
		if _fan.has("lo") and not _bill().is_empty():
			# With a bill on the table, half the fan's width is kept free each side before its effect is known, so its
			# landing moves nothing. A bill that moves the figure further than that still widens the axis.
			var room := 0.5 * (float(_fan["hi"]) - float(_fan["lo"]))
			lo = minf(lo, float(_fan["lo"]) - room)
			hi = maxf(hi, float(_fan["hi"]) + room)
		if _bill().has("lo"):
			lo = minf(lo, float(_bill()["lo"]))
			hi = maxf(hi, float(_bill()["hi"]))
		_range = ChartStyle.nice_range(lo, hi, _zero, least)
	# No line, no plot: an empty grid with an invented scale reads as data. The
	# builder's caption says the chart fills in.
	custom_minimum_size = Vector2(0.0, ChartStyle.HEIGHT * UiTheme.text_scale() if has_line() else 0.0)
	if _spark:
		custom_minimum_size = Vector2(ChartStyle.SPARK.x, ChartStyle.SPARK.y * UiTheme.text_scale())
	mouse_filter = Control.MOUSE_FILTER_PASS
	queue_redraw()


## Evenly spaced along x, the range mapped onto the plot with y growing upward. `slots` is the number of month slots the
## plot's width is shared by when the values fill only part of it (a fan follows them); 0 means the values fill it. `skip`
## is the empty slots before the first value.
static func points(values: PackedFloat64Array, plot: Rect2, range: Vector2, slots := 0, skip := 0) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := values.size()
	var across := maxi(n + skip, slots)
	var span := maxf(range.y - range.x, 1e-9)
	for i in n:
		var x := plot.position.x + (plot.size.x * (float(i + skip) / float(across - 1)) if across > 1 else 0.0)
		var y := plot.position.y + plot.size.y * (1.0 - (values[i] - range.x) / span)
		out.append(Vector2(x, y))
	return out


func has_line() -> bool:
	if (not _fan.is_empty() or _dot != "") and not _series.is_empty() and (_series[0]["values"] as PackedFloat64Array).size() >= 1:
		return true  # today's point alone: the fan goes on from it at the opening, its figure stands beside it meanwhile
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


## The month slots the plot's width is shared by: the history's points, the months of past still to come (opts.past)
## and the months of the fan after today's.
func _slots() -> int:
	return _skip() + _count() + (int(_fan["ahead"]) if not _fan.is_empty() else 0)


func _count() -> int:
	return (_series[0]["values"] as PackedFloat64Array).size() if not _series.is_empty() else 0


## The empty slots left of the first month while the history is shorter than the window: the line grows leftward.
func _skip() -> int:
	return maxi(_past + 1 - _count(), 0) if not _fan.is_empty() or _dot != "" else 0


## The fan in plot pixels: today's point, and the range's two ends at the vote's month (the plot's right edge).
## {} without a fan.
func fan_points() -> Dictionary:
	if _fan.is_empty():
		return {}
	var plot := plot_rect()
	var values: PackedFloat64Array = _series[0]["values"]
	var today := points(PackedFloat64Array([values[-1]]), plot, _range, 1)[0]
	today.x = plot.position.x + plot.size.x * (float(_skip() + values.size() - 1) / float(maxi(_slots() - 1, 1)))
	if not _fan.has("lo"):
		return {"today": today}
	var span := maxf(_range.y - _range.x, 1e-9)
	var hi := Vector2(plot.end.x, plot.position.y + plot.size.y * (1.0 - (float(_fan["hi"]) - _range.x) / span))
	var lo := Vector2(plot.end.x, plot.position.y + plot.size.y * (1.0 - (float(_fan["lo"]) - _range.x) / span))
	return {"today": today, "hi": hi, "lo": lo}


## A fan end's figure with the unit's symbol only ("%" of "% of GDP"): the sheet's title says the rest, and the ends sit in a narrow margin.
func _end_text(v: float) -> String:
	return Num.f(v, int(_fan.get("places", 1))) + _unit.split(" ")[0]


## What the fan prints at its two ends, the upper first; one figure when both round alike.
func fan_labels() -> PackedStringArray:
	if not _fan.has("lo"):
		return PackedStringArray()
	var top := _end_text(float(_fan["hi"]))
	var bottom := _end_text(float(_fan["lo"]))
	return PackedStringArray([top]) if top == bottom else PackedStringArray([top, bottom])


## The chart's height beyond its plot: the month band below, the dot's room and the vote's name above.
func margins_height() -> float:
	var font := get_theme_default_font()
	var fs := _font_size()
	var above := 0.0
	for head: Array in _fan_heads():
		above += font.get_height(head[1])
	return font.get_height(fs) + PAD + DOT_R + RING + (above + 2.0 if above > 0.0 else 0.0)


## The lines over the plot's right end as [text, size, colour], the lowest first: the bill's, the fan's note, then the
## vote's name. The bill's is there only with a bill, so the plot gives up its height only then.
func _fan_heads() -> Array:
	return [[String(_bill().get("text", "")), _figure_size(), _bill().get("color", UiTheme.TEXT_DIM)],
		[String(_fan.get("note", "")), _figure_size(), UiTheme.TEXT_DIM],
		[String(_fan.get("mark", "")), _font_size(), UiTheme.TEXT_DIM]].filter(
		func(head: Array) -> bool: return head[0] != "")


func _bill() -> Dictionary:
	return _fan.get("bill", {})


## Where each head line is drawn, as boxes in _fan_heads()' order: today's figure stays off them.
func head_boxes(plot: Rect2) -> Array[Rect2]:
	var font := get_theme_default_font()
	var out: Array[Rect2] = []
	var base := plot.position.y - 3.0
	for head: Array in _fan_heads():
		var w := head_font(font).get_string_size(head[0], HORIZONTAL_ALIGNMENT_LEFT, -1, head[1]).x
		out.append(Rect2(plot.end.x - w - 3.0, base - font.get_ascent(head[1]), w, font.get_height(head[1])))
		base -= font.get_height(head[1])
	return out


## The bill's fan in plot pixels, {today, hi, lo} like fan_points(); {} without a visible effect.
func bill_points() -> Dictionary:
	return ChartBill.points(_bill(), fan_points()["today"], plot_rect(), _range) if _bill().has("lo") else {}


func _font_size() -> int:
	return roundi(UiTheme.SIZE_MICRO * UiTheme.text_scale())


## Today's figure, the fan's two figures and its condition: one class up from the axis, 10 px at interface 0.75 (Design's
## take on #577: with the vote tile gone they are the page's figures).
func _figure_size() -> int:
	return roundi(UiTheme.SIZE_SMALL * UiTheme.text_scale())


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
			if _end_label and values.size() >= 2:
				right = maxf(right, font.get_string_size(ChartStyle.figure(values[-1]) + _unit, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	else:
		# Room for the widest figures on both sides, not for this forecast's: the plot holds still while it computes and
		# when it lands. The fan's two printed ends take the end value's place at the right.
		left = maxf(left, font.get_string_size(Num.f(888.8, 1), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
		right = font.get_string_size(Num.f(888.8, 1) + _unit.split(" ")[0], HORIZONTAL_ALIGNMENT_LEFT, -1, _figure_size()).x
		for text in fan_labels():
			right = maxf(right, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _figure_size()).x)
	var band := font.get_height(fs) + PAD
	# The vote's name sits over its mark, on a band of its own above the plot.
	var top := margins_height() - band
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
		# Width -1: always one device pixel. A width of 1 is not drawn at one position in four at interface 0.75. Every chart
		# hairline takes it; no interface size is over 1.0, where a device pixel would be thinner than the rest.
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), grid, -1.0)
		draw_string(font, Vector2(0.0, y + fs * 0.35), ChartStyle.tick_text(t, _range), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT_DIM)
	if _months.size() >= 1:
		var base := plot.end.y + font.get_ascent(fs) + PAD * 0.5
		# Until the window of past is full the left edge carries no date: it would be a month before the game began.
		var full := _skip() == 0
		var taken := plot.position.x  # the right end of what is printed under the plot so far
		if full:
			var first := _month_text(0)
			taken += font.get_string_size(first, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(font, Vector2(plot.position.x, base), first, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT_DIM)
		if _months.size() >= 2 or not full:
			var last := _month_text(_months.size() - 1)
			var w := font.get_string_size(last, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var last_x := plot.end.x - w
			if not _fan.is_empty():
				# With a fan, the last month of the history is under today's point.
				last_x = clampf(float(fan_points()["today"].x) - w * 0.5, taken + (PAD if full else 0.0), plot.end.x - w)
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
		if values.size() < 1 or (values.size() < 2 and _fan.is_empty() and _dot == ""):
			continue
		var color: Color = UiTheme.TEXT if _ink and _series.size() == 1 else ChartStyle.SERIES[mini(i, ChartStyle.SERIES.size() - 1)]
		var pts := points(values, plot, _range, _slots(), _skip())
		if pts.size() >= 2:
			draw_polyline(pts, color, 2.0, true)
		var end := pts[-1]
		draw_circle(end, DOT_R + RING, UiTheme.HULL)
		draw_circle(end, DOT_R, color)
		if _fan.is_empty() and _end_label:
			draw_string(font, Vector2(end.x + PAD, end.y + fs * 0.35), ChartStyle.figure(values[-1]) + _unit,
				HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT)
	_draw_ref_word(font, fs, plot, span)
	var said := dot_box(font, fs, plot, span)
	if said.size != Vector2.ZERO:
		draw_rect(said.grow_individual(3.0, 0.0, 3.0, 0.0), Color(UiTheme.HULL, 0.8))
		var big := _figure_size()
		draw_string(font, Vector2(said.position.x, said.position.y + font.get_ascent(big)), _dot, HORIZONTAL_ALIGNMENT_LEFT, -1, big, UiTheme.TEXT)


## Where today's figure goes, as its box (empty without one): above or below today's point, on the past's side first, the
## first spot no line or dot takes; with none free, the first spot. The reference's word is placed after it, away from it.
## Public so a test reads the placement.
func dot_box(font: Font, fs: int, plot: Rect2, span: float) -> Rect2:
	if _dot == "" or _count() == 0:
		return Rect2()
	var end := points(_series[0]["values"], plot, _range, _slots(), _skip())[-1]
	var size := font.get_string_size(_dot, HORIZONTAL_ALIGNMENT_LEFT, -1, _figure_size())
	var gap := DOT_R + RING + 1.0
	var obstacles := obstacles_of(plot)
	var dash := _ref_y(plot, span)
	var heads := head_boxes(plot)
	var spots: Array = []
	for rise in [0.0, 8.0, 18.0]:
		for x in [end.x - size.x - 2.0, end.x - size.x * 0.5]:
			spots.append(Vector2(x, end.y - gap - size.y - rise))
			spots.append(Vector2(x, end.y + gap + rise))
	for spot: Vector2 in spots:
		var box := Rect2(spot, size)
		if box.position.x >= plot.position.x and box.end.x <= plot.end.x and box.position.y >= 0.0 and box.end.y <= plot.end.y \
				and not box_hit(box.grow(1.0), obstacles) \
				and not (dash >= 0.0 and box.position.y < dash + DASH_CLEAR and box.end.y > dash - DASH_CLEAR) \
				and not heads.any(func(head: Rect2) -> bool: return head.intersects(box)):
			return box
	return Rect2(Vector2(maxf(spots[0].x, plot.position.x), maxf(spots[0].y, 0.0)), size)


## The fan: a faint fill between two straight edges from today's point, the two ends printed beside the right edge, and
## the vote's mark there when the fan reaches it. Every figure a chart carries is also printed (the spec's reading rule).
func _draw_fan(font: Font, fs: int, plot: Rect2) -> void:
	if _fan.is_empty():
		return
	if String(_fan.get("mark", "")) != "":
		draw_line(Vector2(plot.end.x, plot.position.y), Vector2(plot.end.x, plot.end.y), UiTheme.TEXT_DIM, -1.0)
	var heads := _fan_heads()
	var boxes := head_boxes(plot)
	for i in heads.size():
		draw_string(head_font(font), Vector2(boxes[i].position.x, boxes[i].position.y + font.get_ascent(heads[i][1])), heads[i][0],
			HORIZONTAL_ALIGNMENT_LEFT, -1, heads[i][1], heads[i][2])
	if not _fan.has("lo"):
		return
	var f := fan_points()
	if absf(f["hi"].y - f["lo"].y) > 0.5:  # a nation with no cycle has a range of one value: edges only, no sliver to fill
		draw_colored_polygon(PackedVector2Array([f["today"], f["hi"], f["lo"]]), Color(UiTheme.NEUTRAL_BAR, 0.45))
	draw_line(f["today"], f["hi"], UiTheme.TEXT_DIM, 1.5, true)
	draw_line(f["today"], f["lo"], UiTheme.TEXT_DIM, 1.5, true)
	var mine := bill_points()
	if not mine.is_empty():
		ChartBill.draw(self, mine, boxes[0], plot.position.x)
	var x: float = plot.end.x + PAD
	var said := fan_labels()
	var big := _figure_size()
	var h := font.get_height(big)
	var up: float = f["hi"].y
	var down: float = f["lo"].y
	if said.size() == 1:
		# Both ends round to one figure: said once, between the edges.
		var mid := (up + down) * 0.5
		draw_string(font, Vector2(x, mid - h * 0.5 + font.get_ascent(big)), said[0], HORIZONTAL_ALIGNMENT_LEFT, -1, big, UiTheme.TEXT)
	else:
		# Two labels, spaced by their real height: when the ends are closer than that, they part around their middle.
		if down - up < h:
			var centre := (up + down) * 0.5
			up = centre - h * 0.5
			down = centre + h * 0.5
		draw_string(font, Vector2(x, up - h * 0.5 + font.get_ascent(big)), said[0], HORIZONTAL_ALIGNMENT_LEFT, -1, big, UiTheme.TEXT)
		draw_string(font, Vector2(x, down - h * 0.5 + font.get_ascent(big)), said[1], HORIZONTAL_ALIGNMENT_LEFT, -1, big, UiTheme.TEXT)


## A head line's face, one pixel more per space: the condensed space is 2 px, and at interface 0.75 (a canvas scale) the
## f of "if nothing changes" overhung most of it (Design's check of #577).
func head_font(font: Font) -> Font:
	if not font is FontVariation:
		return font
	if _wide_from != font:
		_wide_from = font
		_wide_space = font.duplicate()
		_wide_space.set_spacing(TextServer.SPACING_SPACE, 1)
	return _wide_space


## The reference level: dashed across the plot, under the series; its word comes after them (_draw_ref_word).
## Not drawn when the axis does not reach it.
func _draw_ref(plot: Rect2, span: float) -> void:
	var y := _ref_y(plot, span)
	if y < 0.0:
		return
	# Width -1, a primitive line (CanvasItem.draw_dashed_line, 4.7): a 1 px wide one falls between pixel rows and vanishes
	# on a canvas scaled to 0.75.
	draw_dashed_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), UiTheme.TEXT_DIM, -1.0, 4.0)


## The dash's y in pixels, or -1 when there is none or the axis does not reach it.
func _ref_y(plot: Rect2, span: float) -> float:
	if _ref.is_empty():
		return -1.0
	var v := float(_ref["value"])
	if v < _range.x or v > _range.y:
		return -1.0
	return plot.position.y + plot.size.y * (1.0 - (v - _range.x) / span)


## The reference's word, drawn over everything and placed where nothing passes: at the end of the dash farthest from
## today's dot, so today's figure never reads as the level's own (Design's check of #577), scanning toward the dot, on the
## side of the dash the series does not start on first (below it when the series starts at or above the level). A spot is
## free when no point of the series, of a fan edge, either dot or today's figure falls in its box. With none free it takes
## the left end, above the dash. At the right end it lies in the forecast's ground, so it waits for the wedge: placed
## before the wedge is known it would jump when that lands.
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
	var said := dot_box(font, fs, plot, span).grow(3.0)
	var first := 0.0
	var dot_x := plot.end.x  # no series: the word stays left
	if _count() > 0:
		first = float((_series[0]["values"] as PackedFloat64Array)[0])
		var line := points(_series[0]["values"], plot, _range, _slots(), _skip())
		if not line.is_empty():
			dot_x = line[-1].x
	var below_first := first >= float(_ref["value"])
	var from_right := dot_x < plot.get_center().x
	if from_right and not _fan.is_empty() and not _fan.has("lo"):
		return Rect2()
	var x := plot.end.x - size.x - PAD * 0.5 if from_right else plot.position.x + PAD * 0.5
	while x >= plot.position.x and x + size.x <= plot.end.x:
		for below in [below_first, not below_first]:
			var box := Rect2(x, y + 2.0 if below else y - 2.0 - size.y, size.x, size.y)
			if not box_hit(box.grow(2.0), obstacles) and not said.intersects(box):
				return box
		x += -4.0 if from_right else 4.0
	return Rect2(plot.position.x + PAD * 0.5, y - 2.0 - size.y, size.x, size.y)


## Points along the marks a word must stay clear of: the series' line, a fan's two edges, and the dots, each as a sample every 3 px.
func obstacles_of(plot: Rect2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var runs: Array = []
	if not _series.is_empty():
		var values: PackedFloat64Array = _series[0]["values"]
		if values.size() > 0:
			var pts := points(values, plot, _range, _slots(), _skip())
			runs.append(pts)
			out.append(pts[-1])
			out.append(pts[-1] + Vector2(DOT_R + RING, 0.0))
			out.append(pts[-1] - Vector2(DOT_R + RING, 0.0))
			out.append(pts[-1] + Vector2(0.0, DOT_R + RING))
			out.append(pts[-1] - Vector2(0.0, DOT_R + RING))
	if _fan.has("lo"):
		var f := fan_points()
		runs.append(PackedVector2Array([f["today"], f["hi"]]))
		runs.append(PackedVector2Array([f["today"], f["lo"]]))
	var mine := bill_points()
	if not mine.is_empty():
		runs.append(PackedVector2Array([mine["today"], mine["hi"]]))
		runs.append(PackedVector2Array([mine["today"], mine["lo"]]))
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
		draw_line(Vector2(plot.position.x, zy), Vector2(plot.end.x, zy), UiTheme.EDGE, -1.0)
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
	if not _fan.is_empty():
		# The plot past today's dot, and the strip above it from today on (the history's side has no forecast to speak of).
		var today := float(fan_points()["today"].x)
		if at.x > today + DOT_R or (at.y < plot.position.y and at.x >= today):
			return String(_fan.get("tip", ""))
	var n := _months.size()
	var i := clampi(roundi((at.x - plot.position.x) / plot.size.x * float(maxi(_slots(), n) - 1)), 0, maxi(_slots(), n) - 1) - _skip()
	if i < 0 or i >= n:
		return ""  # before the first month, or past today: the fan's ends are printed, the path is not drawn
	var lines := PackedStringArray([_month_text(i)])
	for s in _series:
		var values: PackedFloat64Array = s["values"]
		if i < values.size():
			lines.append("%s  %s%s" % [String(s["label"]), ChartStyle.figure(values[i]), _unit])  # i18n: row-ok chart data, the caller passes shown text
	return "\n".join(lines)
