extends "res://src/ui/approval_chart.gd"

## Growth month by month and what holds it from its trend: from the dashed trend, each
## family's causes stacked up or down in its colour, and growth as the line over them.
## One tab stop, one column a month, as the approval charts it is built on.

const GrowthCauses = preload("res://src/ui/growth_causes.gd")
const Num = preload("res://src/ui/num.gd")

## The least height: the chart takes what its sheet gives it, the table's height or more.
const HEIGHT := 150.0
## Under the plot: the month labels, then the line key.
const UNDER := 42.0
const WIDTH := 240.0
## The trend's dashes: wider than a hairline, which falls between pixel rows and vanishes at the 0.75 interface size.
const TREND_WIDTH := 1.5
const BAR_MAX := 26.0
## A part under this many pixels tall is not drawn.
const PART_PX := 1.5

var _colours: Dictionary = {}
## {family id: shown name}, in the stacking order.
var _names: Dictionary = {}


func _ready() -> void:
	fit()
	accessibility_name = Strings.t("Growth and its trend, by month")
	picked.connect(func(i: int) -> void: show_months(_months, i))


func fit() -> void:
	custom_minimum_size = Vector2(WIDTH, HEIGHT) * UiTheme.text_scale()


func setup(months: Array, colours: Dictionary, names: Dictionary) -> void:
	_colours = colours
	_names = names
	show_months(months, months.size() - 1)


func plot_end() -> float:
	return maxf(size.y, scaled(HEIGHT)) - scaled(UNDER)


## The chart's height beyond its plot (the room above it, the month labels and the key under it).
func margins_height() -> float:
	return scaled(TOP) + scaled(UNDER)


## Nothing is picked at rest; the outline follows the keyboard's walk through the months.
func outlines_pick() -> bool:
	return has_focus()


func tip(month: Dictionary) -> String:
	var lines: Array = [DateText.month_long_year(month["month"], month["year"]),
		Strings.t("Growth %s%%, trend %s%%") % [GrowthCauses.points(month["growth"]), Num.f(month["trend"], 2)]]
	for family in _names:
		var pts := float(month["up"].get(family, 0.0)) + float(month["down"].get(family, 0.0))
		if absf(pts) >= GrowthCauses.ZERO:
			lines.append("%s %s" % [_names[family], GrowthCauses.points(pts)])
	return "\n".join(PackedStringArray(lines))


func value_range() -> Vector2:
	var out := Vector2(0.0, 0.0)
	for m in _months:
		var up: float = m["trend"]
		var down: float = m["trend"]
		for pts in m["up"].values():
			up += pts
		for pts in m["down"].values():
			down += pts
		out = Vector2(minf(out.x, minf(down, m["growth"])), maxf(out.y, maxf(up, m["growth"])))
	# Padded, not rounded out to a tick: a rounded range halves the columns for a tenth below zero.
	var pad := maxf((out.y - out.x) * 0.08, 0.05)
	return Vector2(out.x - (pad if out.x < 0.0 else 0.0), out.y + pad)


func _y(value: float, span: Vector2) -> float:
	return scaled(TOP) + (plot_end() - scaled(TOP)) * (span.y - value) / maxf(span.y - span.x, 1e-6)


func draw_marks() -> void:
	var span := value_range()
	for v in ChartStyle.ticks(span):
		var at := _y(v, span)
		draw_line(Vector2(scaled(LEFT), at), Vector2(size.x - scaled(RIGHT), at), UiTheme.NEUTRAL_BAR if v == 0.0 else UiTheme.LINE, -1.0)  # one device pixel: a width of 1 can vanish under interface 1.0
		text(Vector2(0.0, at + font_px() * 0.35), ChartStyle.tick_text(v, span).replace("-", "−"), UiTheme.TEXT_DIM,
			HORIZONTAL_ALIGNMENT_RIGHT, scaled(LEFT - 8.0))
	var width := clampf(step() - scaled(6.0), 2.0, scaled(BAR_MAX))
	var line := PackedVector2Array()
	for i in _months.size():
		var m: Dictionary = _months[i]
		for side: Dictionary in [m["up"], m["down"]]:
			var base: float = m["trend"]
			for family in _names:
				var pts := float(side.get(family, 0.0))
				var a := _y(base, span)
				var b := _y(base + pts, span)
				base += pts
				if absf(a - b) >= PART_PX:  # a 1px gap above and below parts one family from the next
					draw_rect(Rect2(column_x(i) - width * 0.5, minf(a, b) + 0.5, width, maxf(absf(a - b) - 1.0, 1.0)), _colours[family])
		line.append(Vector2(column_x(i), _y(m["growth"], span)))
	# The trend month by month: each column stands on its own month's.
	for i in _months.size():
		var at := _y(_months[i]["trend"], span)
		draw_dashed_line(Vector2(column_x(i) - step() * 0.5, at), Vector2(column_x(i) + step() * 0.5, at), UiTheme.TEXT_DIM, TREND_WIDTH, 3.0)
	if line.size() > 1:
		draw_polyline(line, UiTheme.TEXT, 2.0, true)
	for i in line.size():
		var r := scaled(4.0 if i == line.size() - 1 else 2.5)
		draw_circle(line[i], r + 1.5, UiTheme.TILE)
		draw_circle(line[i], r, UiTheme.TEXT)
	_draw_labels()


## The first and the last month under the plot, and under them what the two lines are.
func _draw_labels() -> void:
	var font := get_theme_default_font()
	var y := plot_end() + scaled(18.0)
	var last := _months.size() - 1
	var words := DateText.mon_year(_months[last]["month"], _months[last]["year"])
	var wide := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px()).x
	var x := clampf(column_x(last) - wide * 0.5, 0.0, maxf(size.x - wide, 0.0))
	text(Vector2(x, y), words, UiTheme.TEXT)
	if last > 0:
		var first := DateText.mon_year(_months[0]["month"], _months[0]["year"])
		var first_wide := font.get_string_size(first, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px()).x
		var first_x := maxf(column_x(0) - first_wide * 0.5, 0.0)
		if first_x + first_wide + 8.0 < x:
			text(Vector2(first_x, y), first, UiTheme.TEXT_DIM)
	var key_y := size.y - scaled(5.0)
	var mid := key_y - font_px() * 0.35
	draw_dashed_line(Vector2(0.0, mid), Vector2(scaled(18.0), mid), UiTheme.TEXT_DIM, TREND_WIDTH, 3.0)
	text(Vector2(scaled(24.0), key_y), Strings.t("trend"), UiTheme.TEXT_DIM)
	var next := scaled(38.0) + font.get_string_size(Strings.t("trend"), HORIZONTAL_ALIGNMENT_LEFT, -1, font_px()).x
	draw_circle(Vector2(next, mid), scaled(3.0), UiTheme.TEXT)
	text(Vector2(next + scaled(9.0), key_y), Strings.t("growth"), UiTheme.TEXT_DIM)
