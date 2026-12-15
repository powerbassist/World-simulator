extends Control

## The base of the Society screen's two month charts (approval_polls_chart.gd,
## approval_causes_chart.gd): one column a month on one x scale, so the two read down.
## Each chart is ONE tab stop: left and right move the picked month, Home and End take
## the first and today; a click picks the month under the pointer; the hover is the
## game's own tooltip. A month a vote was counted in carries a quiet vertical rule.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const ChartStyle = preload("res://src/ui/chart_style.gd")
const DateText = preload("res://src/ui/date_text.gd")
const Strings = preload("res://src/ui/strings.gd")

signal picked(index: int)

const LEFT := 38.0
const RIGHT := 10.0
const TOP := 8.0
const MIN_WIDTH := 320.0
## A young term keeps its columns narrow and fills from the left.
const MAX_STEP := 60.0

var _months: Array = []
var _picked := 0
var _hover := -1


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP


## The months as ApprovalRecord.months() gives them, and the picked one.
func show_months(months: Array, index: int) -> void:
	_months = months
	_picked = clampi(index, 0, maxi(months.size() - 1, 0))
	if not _months.is_empty():
		accessibility_description = tip(_months[_picked])
	queue_redraw()


func picked_index() -> int:
	return _picked


func scaled(px: float) -> float:
	return px * UiTheme.text_scale()


func step() -> float:
	return minf(maxf(size.x - scaled(LEFT + RIGHT), 1.0) / maxf(_months.size(), 1.0), scaled(MAX_STEP))


## The middle of month `i`'s column.
func column_x(i: int) -> float:
	return scaled(LEFT) + step() * (i + 0.5)


func index_at(x: float) -> int:
	var i := int(floorf((x - scaled(LEFT)) / maxf(step(), 1e-6)))
	return i if i >= 0 and i < _months.size() else -1


func font_px() -> int:
	return roundi(UiTheme.SIZE_SMALL * UiTheme.text_scale())


func text(at: Vector2, words: String, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string(get_theme_default_font(), at, words, align, width, font_px(), color)


## What the hover and a screen reader are told about a month.
func tip(_month: Dictionary) -> String:
	return ""


## Sets the chart's own minimum size, again when the text size changes.
func fit() -> void:
	pass


## Where the plot stops: the vote rules end there.
func plot_end() -> float:
	return size.y - scaled(TOP)


## Whether the picked month wears its outline: a chart nobody picks in says when.
func outlines_pick() -> bool:
	return true


## The marks, between the hover column and the picked month's outline.
func draw_marks() -> void:
	pass


## The picked and hovered columns' box: the plot's height, clear of a month label under it.
func column_rect(i: int) -> Rect2:
	return Rect2(column_x(i) - step() * 0.5 + 1.0, 1.0, maxf(step() - 2.0, 2.0), plot_end() + scaled(3.0))


func _draw() -> void:
	if _months.is_empty():
		return
	if _hover >= 0 and _hover < _months.size():
		draw_rect(column_rect(_hover), UiTheme.TILE_HOVER)
	for i in _months.size():
		if _months[i]["vote"]:
			draw_line(Vector2(column_x(i), scaled(TOP)), Vector2(column_x(i), plot_end()), UiTheme.NEUTRAL_BAR, -1.0)
	draw_marks()
	# An outline and not a fill: a fill one step off the sheet reads at 1.1:1 and is lost.
	if outlines_pick():
		draw_rect(column_rect(_picked), UiTheme.TEXT_DIM, false, -1.0)
	if has_focus():
		draw_rect(Rect2(Vector2.ZERO, size).grow(-1.0), UiTheme.accent(), false, 2.0)


func _gui_input(event: InputEvent) -> void:
	if _months.is_empty():
		return
	if event is InputEventMouseMotion:
		_set_hover(index_at(event.position.x))
		return
	if event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT and index_at(event.position.x) >= 0:
			picked.emit(index_at(event.position.x))
			accept_event()
		return
	var to := _picked
	if event.is_action_pressed("ui_left", true):
		to -= 1
	elif event.is_action_pressed("ui_right", true):
		to += 1
	elif event.is_action_pressed("ui_home"):
		to = 0
	elif event.is_action_pressed("ui_end"):
		to = _months.size() - 1
	else:
		return
	accept_event()  # at an end too: the arrow must not walk the focus away
	to = clampi(to, 0, _months.size() - 1)
	if to != _picked:
		picked.emit(to)


func _set_hover(i: int) -> void:
	if i != _hover:
		_hover = i
		queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		fit()
	elif what == NOTIFICATION_MOUSE_EXIT:
		_set_hover(-1)
	elif what == NOTIFICATION_FOCUS_ENTER or what == NOTIFICATION_FOCUS_EXIT:
		queue_redraw()


func _get_tooltip(at: Vector2) -> String:
	var i := index_at(at.x)
	return tip(_months[i]) if i >= 0 else ""
