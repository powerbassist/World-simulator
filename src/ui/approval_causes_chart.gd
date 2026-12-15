extends "res://src/ui/approval_chart.gd"

## What pulled opinion, month by month: one column a month, the five families stacked
## away from zero in their fixed order, up for a pull above the neutral figure and
## down for one below it. A month with no record draws no column.

const ApprovalRecord = preload("res://src/ui/approval_record.gd")

const HEIGHT := 168.0
## The plot's bottom edge; the labels sit under it.
const PLOT_END := 146.0
## The row a vote in view adds under the plot, so its label never fights a month's.
const VOTE_ROW := 15.0
const BAR_MAX := 34.0
## A part under this many points, or this many pixels tall, is not drawn.
const PART_PTS := 0.03
const PART_PX := 2.5

## {family id -> {shown, color}} in the stacking order.
var _looks: Dictionary = {}


func fit() -> void:
	var voted := _months.any(func(m: Dictionary) -> bool: return m["vote"])
	custom_minimum_size = Vector2(MIN_WIDTH, HEIGHT + (VOTE_ROW if voted else 0.0)) * UiTheme.text_scale()


func show_months(months: Array, index: int) -> void:
	super(months, index)
	fit()


func plot_end() -> float:
	return scaled(PLOT_END)


func _ready() -> void:
	fit()
	accessibility_name = Strings.t("What pulls opinion, month by month")


func set_looks(looks: Dictionary) -> void:
	_looks = looks
	queue_redraw()


func colors() -> Array:
	return _looks.values().map(func(look: Dictionary) -> Color: return look["color"])


func tip(month: Dictionary) -> String:
	var lines: Array = [DateText.month_long_year(month["month"], month["year"])]
	if not month["recorded"]:
		lines.append(Strings.t("No causes recorded"))
		return "\n".join(PackedStringArray(lines))
	for id in _looks:
		var pts := float(month["families"].get(id, 0.0))
		if absf(pts) >= ApprovalRecord.SHOWN_PTS:
			lines.append("%s %s" % [_looks[id]["shown"], ApprovalRecord.figure(pts)])
	lines.append(Strings.t("Click: read this month at right"))
	return "\n".join(PackedStringArray(lines))


## (bottom, top): the tallest stack each way, never under a point.
func value_range() -> Vector2:
	var out := Vector2(-1.0, 1.0)
	for m in _months:
		var up := 0.0
		var down := 0.0
		for pts in m["families"].values():
			up += maxf(pts, 0.0)
			down += minf(pts, 0.0)
		out = Vector2(minf(out.x, down), maxf(out.y, up))
	return out


func _y(value: float, span: Vector2) -> float:
	return scaled(TOP) + scaled(PLOT_END - TOP) * (span.y - value) / (span.y - span.x)


func draw_marks() -> void:
	var span := value_range()
	var reach := maxf(span.y, -span.x)
	var tick := 1.0 if reach <= 4.0 else (2.0 if reach <= 8.0 else maxf(5.0, ceilf(reach / 25.0) * 5.0))
	var v := ceilf(span.x / tick) * tick
	while v <= span.y + 1e-6:
		var zero := absf(v) < 1e-6
		var y := _y(v, span)
		draw_line(Vector2(scaled(LEFT), y), Vector2(size.x - scaled(RIGHT), y), UiTheme.NEUTRAL_BAR if zero else UiTheme.LINE, -1.0)
		text(Vector2(0.0, y + font_px() * 0.35), "0" if zero else ("%+.0f" % v).replace("-", "−"), UiTheme.TEXT_DIM,
			HORIZONTAL_ALIGNMENT_RIGHT, scaled(LEFT - 8.0))
		v += tick
	var width := minf(maxf(step() - scaled(4.0), 1.0), scaled(BAR_MAX))
	for i in _months.size():
		var up := 0.0
		var down := 0.0
		for id in _looks:
			var pts := float(_months[i]["families"].get(id, 0.0))
			if absf(pts) < PART_PTS:
				continue
			var base := up if pts > 0.0 else down
			var a := _y(base, span)
			var b := _y(base + pts, span)
			if absf(a - b) > PART_PX:  # a 1px gap above and below parts one family from the next
				draw_rect(Rect2(column_x(i) - width * 0.5, minf(a, b) + 1.0, width, absf(a - b) - 2.0), _looks[id]["color"])
			if pts > 0.0:
				up += pts
			else:
				down += pts
	_draw_months()


## The votes on their row under the plot; under that the picked month, then January
## and July. A label that would touch another on its row is left out.
func _draw_months() -> void:
	var votes: Array[Vector2] = []
	var months: Array[Vector2] = []
	var order: Array = [_picked]
	for i in _months.size():
		if _months[i]["vote"]:
			_axis_label(i, votes, true)
		if i != _picked and int(_months[i]["month"]) in [1, 7]:
			order.append(i)
	for i in order:
		_axis_label(i, months)


func _axis_label(i: int, taken: Array[Vector2], vote := false) -> void:
	var words := DateText.mon_year(_months[i]["month"], _months[i]["year"])
	if vote:
		words = Strings.t("Vote %s") % words
	var w := get_theme_default_font().get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px()).x
	var x := clampf(column_x(i) - w * 0.5, 0.0, maxf(size.x - w, 0.0))
	var span := Vector2(x - 6.0, x + w + 6.0)
	if taken.any(func(t: Vector2) -> bool: return span.x < t.y and t.x < span.y):
		return
	taken.append(span)
	var y := plot_end() + scaled(VOTE_ROW) if vote else size.y - scaled(5.0)
	text(Vector2(x, y), words, UiTheme.TEXT if i == _picked and not vote else UiTheme.TEXT_DIM)
