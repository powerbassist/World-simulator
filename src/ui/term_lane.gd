extends Control

## The two drawn parts of the Overview's middle (the author's C3, "open on the sheet, one axis"):
## the polls over the past year, and the one month axis under the whole middle. The past runs from
## the left to the seam at today, the term from the seam to the vote, each on its own linear scale;
## the axis takes its seam from the width the polls were given, so TODAY sits where the polls end.
## Everything else judged is a row of Controls (overview_term.gd).
##
## Drawn in ChartKit's grammar (chart_line.gd): a 2px line in the first categorical slot, text in
## the text tokens, never a number on every point -- the figure beside the chart prints today's.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const ChartStyle = preload("res://src/ui/chart_style.gd")
const DateText = preload("res://src/ui/date_text.gd")
const Num = preload("res://src/ui/num.gd")

enum Kind { APPROVAL, AXIS }

const PAD := 8.0
const DOT_R := 4.0
## The past half's left margin, px at text size 100 %: the 50 of the gridline sits in it.
const LEFT := 26.0
## The approval scale holds at least these, so poll noise is never drawn as a story.
const APPROVAL_RANGE := Vector2(40.0, 70.0)
## Heights at text size 100 %.
const HEIGHTS := {Kind.APPROVAL: 68.0, Kind.AXIS: 30.0}
## The axis line's y from its top, at text size 100 %: the tall tick of a date fits above it.
const LINE_Y := 8.0
## No month is named closer than this to TODAY, px at text size 100 %.
const LABEL_GAP := 40.0
## The clear space between two names ahead, px at text size 100 %.
const NAME_GAP := 16.0
## The past half's width in snapshots, the reader's own (term_reads.gd).
const PAST_MONTHS: int = preload("res://src/ui/term_reads.gd").PAST_MONTHS

var kind := Kind.AXIS
var _past := 0            # how many months the past half holds (PAST_MONTHS once a year is in)
var _ahead := 1           # months to the vote
var _data := {}
var _seam := -1.0         # the axis only: the polls' width, -1 until it is laid out


## `past_months` is the number of history snapshots (the last is today), `ahead` the months to the
## vote; `data` per kind: APPROVAL {values, months: [[y, m], ...]}, AXIS {months, today: [y, m],
## vote: its date's words, dues: [months ahead of each goal with its own date]}.
func setup(lane_kind: Kind, past_months: int, ahead: int, data := {}) -> void:
	kind = lane_kind
	_past = past_months
	_ahead = maxi(ahead, 1)
	_data = data
	custom_minimum_size = Vector2(0.0, float(HEIGHTS[kind]) * UiTheme.text_scale())
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS if kind == Kind.APPROVAL else Control.MOUSE_FILTER_IGNORE
	if kind == Kind.APPROVAL and (data.get("values", PackedFloat64Array()) as PackedFloat64Array).size() >= 2:
		tooltip_text = " "  # any text, so _get_tooltip is asked
	queue_redraw()


func set_seam(x: float) -> void:
	_seam = x
	queue_redraw()


## The axis' marks for goals with their own date, months ahead.
func dues() -> Array:
	return _data.get("dues", [])


func seam_x() -> float:
	if kind == Kind.APPROVAL:
		return size.x
	return _seam if _seam >= 0.0 else size.x * 0.4


## The x of the past snapshot `i` (0 the oldest of a full year, PAST_MONTHS - 1 today). Today stops
## short of the seam so the last point's halo stays whole; the axis' seam is 1 px past the polls' edge.
func past_x(i: int) -> float:
	var left := LEFT * UiTheme.text_scale()
	var end := seam_x() - DOT_R - 2.0 - (1.0 if kind == Kind.AXIS else 0.0)
	return left + (end - left) * float(i) / float(PAST_MONTHS - 1)


## The x of `m` months after today.
func future_x(m: int) -> float:
	return seam_x() + (size.x - seam_x() - PAD) * clampf(float(m) / float(_ahead), 0.0, 1.0)


func _fs() -> int:
	return roundi(UiTheme.SIZE_MICRO * UiTheme.text_scale())


func _width(text: String) -> float:
	return get_theme_default_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs()).x


## The axis' names, each {text, x (its centre), color, tick}: every third month back, TODAY, the
## months or years ahead as far as they have room, and the vote's date at the end.
func labels() -> Array:
	var out: Array = []
	var months: Array = _data.get("months", [])
	for i in months.size():
		var back := months.size() - 1 - i
		if back % 3 != 0 or back == 0:
			continue
		var ym: Array = months[i]
		var named := DateText.month_year(int(ym[1]), int(ym[0])) if out.is_empty() or int(ym[1]) == 1 \
			else DateText.month(int(ym[1]))
		out.append({"text": named, "x": past_x(PAST_MONTHS - months.size() + i), "color": UiTheme.TEXT_DIM, "tick": true})
	var today_word := tr("TODAY")
	out.append({"text": today_word, "x": seam_x(), "color": UiTheme.accent(), "tick": false})
	var vote := String(_data.get("vote", ""))
	var vote_x := size.x - _width(vote) / 2.0
	var gap := LABEL_GAP * UiTheme.text_scale()
	var month_px := (size.x - PAD - seam_x()) / float(_ahead)
	var stride := 1 if month_px >= gap else (3 if month_px * 3.0 >= gap else 12)
	var today: Array = _data.get("today", [2000, 1])
	var space := NAME_GAP * UiTheme.text_scale()
	var today_half := _width(today_word) / 2.0
	# The spans no other name comes within `space` of: TODAY, the vote's date, then each name placed.
	var taken: Array[Vector2] = [Vector2(seam_x() - today_half, seam_x() + today_half),
		Vector2(size.x - _width(vote), size.x)]
	# The years first: they say which year the months between them belong to.
	for years in [true, false]:
		for m in range(1, _ahead):
			var index := int(today[1]) - 1 + m
			var month := index % 12 + 1
			if (month - 1) % stride != 0 or (month == 1) != years:
				continue
			var year := int(today[0]) + index / 12
			var named := str(year) if stride == 12 else (DateText.month_year(month, year) if month == 1 else DateText.month(month))
			var x := future_x(m)
			var span := Vector2(x - _width(named) / 2.0, x + _width(named) / 2.0)
			if x - seam_x() < gap or taken.any(func(t: Vector2) -> bool: return span.x < t.y + space and span.y > t.x - space):
				continue
			taken.append(span)
			out.append({"text": named, "x": x, "color": UiTheme.TEXT_DIM, "tick": true})
	out.append({"text": vote, "x": vote_x, "color": UiTheme.TEXT, "tick": false})
	return out


func _draw() -> void:
	match kind:
		Kind.APPROVAL:
			_draw_approval()
		Kind.AXIS:
			_draw_axis()


func _range() -> Vector2:
	var out := APPROVAL_RANGE
	for v in (_data.get("values", PackedFloat64Array()) as PackedFloat64Array):
		out = Vector2(minf(out.x, floorf(v / 10.0) * 10.0), maxf(out.y, ceilf(v / 10.0) * 10.0))
	return out


func _y(v: float) -> float:
	var span := _range()
	var top := DOT_R + 2.0
	var bottom := size.y - DOT_R - 2.0
	return bottom - (bottom - top) * (v - span.x) / (span.y - span.x)


func _draw_approval() -> void:
	var values: PackedFloat64Array = _data.get("values", PackedFloat64Array())
	# No line, no grid: an empty scale with invented ticks reads as data (chart_line.gd's rule);
	# the column says the line fills in.
	if values.size() < 2:
		return
	var font := get_theme_default_font()
	var half := _y(50.0)
	draw_line(Vector2(LEFT * UiTheme.text_scale(), half), Vector2(size.x, half), UiTheme.LINE_STRONG, 1.0)
	draw_string(font, Vector2(0.0, half + _fs() * 0.35), "50", HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(), UiTheme.TEXT_DIM)
	var points := PackedVector2Array()
	for i in values.size():
		points.append(Vector2(past_x(PAST_MONTHS - values.size() + i), _y(values[i])))
	var color: Color = ChartStyle.SERIES[0]
	draw_polyline(points, color, 2.0, true)
	draw_circle(points[-1], DOT_R + 2.0, UiTheme.SHEET)
	draw_circle(points[-1], DOT_R, color)


## The month under the pointer and its poll.
func _get_tooltip(at_position: Vector2) -> String:
	if kind != Kind.APPROVAL:
		return ""
	var values: PackedFloat64Array = _data.get("values", PackedFloat64Array())
	var months: Array = _data.get("months", [])
	if values.size() < 2 or months.size() < values.size():
		return ""
	var left := LEFT * UiTheme.text_scale()
	var slot := roundi((at_position.x - left) / maxf(past_x(PAST_MONTHS - 1) - left, 1.0) * float(PAST_MONTHS - 1))
	var i := clampi(slot - (PAST_MONTHS - values.size()), 0, values.size() - 1)
	var ym: Array = months[months.size() - values.size() + i]
	return "%s · %s%%" % [DateText.month_year(int(ym[1]), int(ym[0])), Num.f(values[i], 0)]


func _draw_axis() -> void:
	var font := get_theme_default_font()
	var fs := _fs()
	var y := LINE_Y * UiTheme.text_scale()
	var said := labels()
	var end := size.x - PAD
	var months: Array = _data.get("months", [])
	var start := past_x(PAST_MONTHS - months.size()) if months.size() > 1 else seam_x()
	draw_line(Vector2(start, y), Vector2(end, y), UiTheme.TEXT_OFF, 1.5)
	for label in said:
		var x := float(label["x"])
		if label["tick"]:
			draw_line(Vector2(x, y - 4.0), Vector2(x, y), UiTheme.TEXT_OFF, 1.5)
		var half := _width(String(label["text"])) / 2.0
		draw_string(font, Vector2(clampf(x - half, 0.0, maxf(size.x - half * 2.0, 0.0)), y + 6.0 + font.get_ascent(fs)),
			String(label["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, label["color"])
	for due in dues():
		var x := future_x(int(due))
		draw_line(Vector2(x, y - 7.0), Vector2(x, y + 7.0), UiTheme.TEXT, 2.0)
	# The vote: the term's last mark.
	draw_colored_polygon(PackedVector2Array([Vector2(end, y - 6.0), Vector2(end + 6.0, y), Vector2(end, y + 6.0),
		Vector2(end - 6.0, y)]), UiTheme.TEXT)
