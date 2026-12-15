extends "res://src/ui/approval_chart.gd"

## The polls through two years: each month's published poll as a dot on a whisker of
## its margin, and where the causes pulled as a dotted line through the months that
## recorded them.

const PollNoise = preload("res://src/ui/poll_noise.gd")
const Num = preload("res://src/ui/num.gd")

const HEIGHT := 134.0
const GRID_PTS := 10.0
const DOT_R := 4.0
## The pull's dots, centre to centre.
const DOT_GAP := 6.0


func fit() -> void:
	custom_minimum_size = Vector2(MIN_WIDTH, HEIGHT) * UiTheme.text_scale()


func _ready() -> void:
	fit()
	accessibility_name = Strings.t("Polls, month by month")


func tip(month: Dictionary) -> String:
	var parts: Array = [DateText.month_long_year(month["month"], month["year"])]
	if is_nan(month["poll"]):
		parts.append(Strings.t("no poll"))
	else:
		parts.append(Strings.t("the poll said %.0f%% (%.0f%% to %.0f%%)") % poll_figures(month["poll"]))
	if is_nan(month["pull"]):
		parts.append(Strings.t("no causes recorded"))
	else:
		parts.append(Strings.t("the causes pulled toward %s%%") % Num.f(month["pull"], 1))
	if month["vote"]:
		parts.append(Strings.t("a vote was counted"))
	parts.append(Strings.t("Click: read this month at right"))
	return " · ".join(PackedStringArray(parts))


## A poll and the two ends of its margin: what the whisker draws.
static func poll_figures(poll: float) -> Array:
	var margin := PollNoise.NOISE_MAX_PCT
	return [poll, maxf(poll - margin, 0.0), minf(poll + margin, 100.0)]


## The two marks, named, over the chart. Returns the dotted line's two controls, for a
## screen that draws none yet.
static func legend(parent: Control) -> Array:
	var dotted: Array = []
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	parent.add_child(row)
	for item in [[false, Strings.t("poll and margin")], [true, Strings.t("where the causes pull")]]:
		var mark := Mark.new()
		mark.dotted = item[0]
		row.add_child(mark)
		var label := Label.new()
		label.theme_type_variation = UiTheme.CAPTION
		label.text = item[1]  # i18n: row-ok translated above
		row.add_child(label)
		if item[0]:
			dotted = [mark, label]
	return dotted


## A legend's drawn mark: a whisker with its dot, or the dotted line.
class Mark extends Control:
	var dotted := false

	func _notification(what: int) -> void:
		if what == NOTIFICATION_THEME_CHANGED:
			custom_minimum_size = Vector2(18.0 if dotted else 10.0, 14.0) * UiTheme.text_scale()

	func _draw() -> void:
		var mid := size * 0.5
		if dotted:
			for i in 4:
				draw_circle(Vector2(size.x * (i + 0.5) / 4.0, mid.y), 1.2, UiTheme.TEXT, true, -1.0, true)
		else:
			draw_line(Vector2(mid.x, 1.0), Vector2(mid.x, size.y - 1.0), UiTheme.TEXT_OFF, 2.0, true)
			draw_circle(mid, size.x * 0.4, UiTheme.TEXT_DIM, true, -1.0, true)


## Round tens around every whisker and the pull.
func value_range() -> Vector2:
	var lo := INF
	var hi := -INF
	for m in _months:
		if not is_nan(m["poll"]):
			lo = minf(lo, m["poll"] - PollNoise.NOISE_MAX_PCT)
			hi = maxf(hi, m["poll"] + PollNoise.NOISE_MAX_PCT)
		if not is_nan(m["pull"]):
			lo = minf(lo, m["pull"])
			hi = maxf(hi, m["pull"])
	if lo > hi:
		return Vector2(40.0, 60.0)
	return Vector2(floorf((lo - 1.0) / GRID_PTS), floorf((hi + 1.0) / GRID_PTS) + 1.0) * GRID_PTS


func _y(value: float, span: Vector2) -> float:
	return scaled(TOP) + (size.y - scaled(TOP) * 2.0) * (span.y - value) / maxf(span.y - span.x, 1e-6)


func draw_marks() -> void:
	var span := value_range()
	var grid := span.x
	while grid <= span.y + 0.5:
		var y := _y(grid, span)
		draw_line(Vector2(scaled(LEFT), y), Vector2(size.x - scaled(RIGHT), y), UiTheme.LINE, -1.0)
		text(Vector2(0.0, y + font_px() * 0.35), "%.0f" % grid, UiTheme.TEXT_DIM, HORIZONTAL_ALIGNMENT_RIGHT, scaled(LEFT - 8.0))
		grid += GRID_PTS
	for i in _months.size():
		var poll: float = _months[i]["poll"]
		if is_nan(poll):
			continue
		var x := column_x(i)
		var margin := PollNoise.NOISE_MAX_PCT
		draw_line(Vector2(x, _y(minf(poll + margin, span.y), span)), Vector2(x, _y(maxf(poll - margin, span.x), span)),
			UiTheme.TEXT_OFF, scaled(2.0), true)
		var at := Vector2(x, _y(poll, span))
		var r := scaled(DOT_R + (1.0 if i == _picked else 0.0))
		draw_circle(at, r + scaled(2.0), UiTheme.SHEET, true, -1.0, true)
		draw_circle(at, r, UiTheme.TEXT if i == _picked else UiTheme.TEXT_DIM, true, -1.0, true)
	_draw_pull(span)


## Dots along each stretch of recorded months; a month with none breaks the line.
func _draw_pull(span: Vector2) -> void:
	var from := Vector2.INF
	for i in _months.size():
		var pull: float = _months[i]["pull"]
		if is_nan(pull):
			from = Vector2.INF
			continue
		var to := Vector2(column_x(i), _y(pull, span))
		if from == Vector2.INF:
			draw_circle(to, scaled(1.5), UiTheme.TEXT, true, -1.0, true)
		else:
			var dots := maxi(int(from.distance_to(to) / scaled(DOT_GAP)), 1)
			for d in range(1, dots + 1):
				draw_circle(from.lerp(to, float(d) / dots), scaled(1.2), UiTheme.TEXT, true, -1.0, true)
		from = to
