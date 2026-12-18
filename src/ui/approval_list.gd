extends VBoxContainer

## The Society screen's right column: what pulls opinion in the picked month, family
## by family, each cause with a door to the screen that acts on it or a note saying
## why there is none. It is the charts' reading path: every figure they draw is
## printed here. It never makes the tab scroll: past the room the page has, the cause
## rows scroll between the pinned head and the pinned total.

const ApprovalRecord = preload("res://src/ui/approval_record.gd")
const PollsChart = preload("res://src/ui/approval_polls_chart.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const TipOn = preload("res://src/ui/tip_on.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")
const ChartStyle = preload("res://src/ui/chart_style.gd")
const DateText = preload("res://src/ui/date_text.gd")
const Strings = preload("res://src/ui/strings.gd")
const RingScroll = preload("res://src/ui/ring_scroll.gd")
const K = preload("res://src/sim/opinion_constants.gd")

const WIDTH := 420.0
const FIGURE_WIDTH := 56.0
const END_WIDTH := 112.0
const INDENT := 18.0
## A row with a door is its target's height: 24 px at the 0.75 interface size.
const DOOR_ROW := 32.0

signal door_pressed(window_id: String)

var _doors: Array = []
var _head: VBoxContainer
## Holds the rows' scroll, at most as tall as the rows, so the total follows a short list.
var _gutter: MarginContainer
var _scroll: ScrollContainer
var _rows: VBoxContainer
var _foot: VBoxContainer
## The month on show, by its poll id.
var _month := -1


func _init() -> void:
	# The scroll's own ring room above and below the rows laps the head and the foot.
	add_theme_constant_override("separation", -RingScroll.ROOM)
	_head = _column(self)
	_gutter = MarginContainer.new()
	_gutter.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_gutter)
	_scroll = RingScroll.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL  # the page grows to it while it has room (tab_page.gd)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# The bar's width is always held, so a bar coming or going never re-wraps a row.
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	_scroll.add_theme_constant_override("scrollbar_h_separation", RingScroll.ROOM)
	_gutter.add_child(_scroll)
	_rows = _column(_scroll)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.minimum_size_changed.connect(_cap, CONNECT_DEFERRED)
	_foot = _column(self)
	_fit()


## The focus ring's room and the bar stand outside the column, in the sheet's padding,
## so the rows keep the head's edges.
func _fit() -> void:
	custom_minimum_size.x = WIDTH * UiTheme.text_scale()
	_gutter.add_theme_constant_override("margin_left", -RingScroll.ROOM)
	_gutter.add_theme_constant_override("margin_right",
		-ceili(_scroll.get_v_scroll_bar().get_combined_minimum_size().x) - RingScroll.ROOM * 2)


func _cap() -> void:
	_fit()  # the bar takes the game's theme after this node does: its width is read again with the rows laid
	# The ring's room too: a container's maximum holds its child to it as well (4.7).
	_gutter.custom_maximum_size.y = _rows.get_combined_minimum_size().y + RingScroll.ROOM * 2


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		_fit()


## `month` is a record of ApprovalRecord.months(), `blocks` its blocks(), `looks` the
## families' names and colours; `today` words the total in the present.
func show_month(month: Dictionary, blocks: Array, looks: Dictionary, today: bool) -> void:
	var held := _held()
	var read_to := _scroll.scroll_vertical if month["id"] == _month else 0
	_month = month["id"]
	for column in [_head, _rows, _foot]:
		for child in column.get_children():
			column.remove_child(child)
			child.queue_free()
	_doors = []
	var head := _row_box(_head, PanelKit.BTN_H_ROW)
	_cell(head, (Strings.t("%s · what pulls it") % DateText.month_long_year(month["month"], month["year"])).to_upper(), UiTheme.MICRO, true)
	if month["recorded"]:
		_points(head, Strings.t("points").to_upper(), UiTheme.MICRO)
		_end(head, {})
	if not is_nan(month["poll"]):
		PanelKit.plain_line(_head, Strings.t("Poll %.0f%% (%.0f%% to %.0f%%)") % PollsChart.poll_figures(month["poll"]))
	if not month["recorded"]:
		PanelKit.plain_line(_head, Strings.t("No causes yet: the term opens here.") if month["opening"]
			else Strings.t("No causes were recorded for this month."), PanelKit.Tone.PLAIN)
		return
	for block in blocks:
		_block(block, looks.get(block["family"], {}))
	_foot.add_child(rule())
	var total := _row_box(_foot, PanelKit.BTN_H_ROW)
	_cell(total, Strings.t("The causes pull toward") if today else Strings.t("The causes pulled toward"), ControlStyle.STRONG, true)
	_cell(total, "%.0f%%" % month["pull"], UiTheme.LEAD)
	TipOn.put(total, Strings.t("Opinion closes %.0f%% of the gap a month.") % (K.INERTIA_RATE * 100.0))
	# A month can turn under the keyboard: the door of the same cause takes the focus back.
	for door in _doors:
		if door.get_meta("cause") == held:
			door.grab_focus()
	# The same month keeps its place; the focus is followed once the rows are laid.
	_scroll.scroll_vertical = read_to


## The cause whose door has the focus, "" for none.
func _held() -> String:
	var focus := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	return String(focus.get_meta("cause", "")) if focus != null and is_ancestor_of(focus) else ""


## A family: its head with its total, then its causes. One cause that is all of it is
## the head itself.
func _block(block: Dictionary, look: Dictionary) -> void:
	_rows.add_child(rule())
	var single: bool = block["single"]
	var head_cause: Dictionary = block["causes"][0] if single else {}
	var row := _row_box(_rows, DOOR_ROW if head_cause.get("door", "") != "" else PanelKit.BTN_H_ROW)
	row.add_child(swatch(look.get("color", UiTheme.TEXT_DIM)))
	var name := _cell(row, head_cause["shown"] if single else look.get("shown", block["family"]), ControlStyle.STRONG, true)
	if not single:
		name.tooltip_text = String(look.get("holds", ""))  # i18n: row-ok worded by family_looks()
		name.mouse_filter = Control.MOUSE_FILTER_STOP
	var total: float = block["pts"]
	var flat := absf(total) < ApprovalRecord.SHOWN_PTS
	_points(row, ApprovalRecord.toned(total)[0],
		ControlStyle.POINTS_FLAT if flat else (ControlStyle.POINTS_GOOD if total > 0.0 else ControlStyle.POINTS_BAD))
	_end(row, head_cause)
	if single:
		return
	for cause in block["causes"]:
		var line := _indented(DOOR_ROW if cause["door"] != "" else PanelKit.BTN_H_ROW)
		_cell(line, cause["shown"], UiTheme.CHIP_TEXT, true)
		_points(line, ApprovalRecord.figure(cause["pts"]), UiTheme.CHIP_TEXT)
		_end(line, cause)
	if block["rest"] > 0:
		var line := _indented(PanelKit.BTN_H_ROW)
		_cell(line, Strings.tn("%d smaller", "%d smaller", block["rest"]) % block["rest"], UiTheme.CAPTION, true)
		_points(line, ApprovalRecord.figure(block["rest_pts"]), UiTheme.CAPTION)
		_end(line, {})


## The divider between the list's families, and the screen's two halves.
static func rule() -> ColorRect:
	var out := ColorRect.new()
	out.color = UiTheme.LINE
	out.custom_minimum_size.y = 1.0
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return out


static func swatch(color: Color) -> ColorRect:
	var out := ColorRect.new()
	out.color = color
	out.custom_minimum_size = Vector2(ChartStyle.SWATCH, ChartStyle.SWATCH)
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE  # the row's hover names the family
	return out


func _column(parent: Control) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	parent.add_child(column)
	return column


func _row_box(parent: Control, height: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.custom_minimum_size.y = height * UiTheme.text_scale()
	parent.add_child(row)
	return row


## A cause's line under its family's head.
func _indented(height: float) -> HBoxContainer:
	var row := _row_box(_rows, height)
	var gap := Control.new()
	gap.custom_minimum_size.x = INDENT * UiTheme.text_scale()
	row.add_child(gap)
	return row


func _cell(row: HBoxContainer, words: String, variation := "", expand := false) -> Label:
	var label := Label.new()
	label.text = words  # i18n: row-ok the caller passes shown text
	label.theme_type_variation = variation
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if expand:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.autowrap_mode = TextServer.AUTOWRAP_WORD
	row.add_child(label)
	return label


## The points column, its head included.
func _points(row: HBoxContainer, words: String, variation: String) -> void:
	var label := _cell(row, words, variation)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.custom_minimum_size.x = FIGURE_WIDTH * UiTheme.text_scale()


## The row's last column, always as wide: the cause's door at its right edge, or the
## note saying why there is none, or nothing.
func _end(row: HBoxContainer, cause: Dictionary) -> void:
	var slot := HBoxContainer.new()
	slot.alignment = BoxContainer.ALIGNMENT_END
	slot.custom_minimum_size.x = END_WIDTH * UiTheme.text_scale()
	row.add_child(slot)
	var window := String(cause.get("door", ""))
	if window != "":
		var door := PanelKit.button(cause["text"], PanelKit.Size.S, PanelKit.BTN_H_ROW)
		door.theme_type_variation = ControlStyle.DOOR
		door.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		door.size_flags_vertical = Control.SIZE_FILL  # the row's height is the target's
		door.tooltip_text = cause["tip"]  # i18n: row-ok worded by ApprovalReading.way()
		door.set_meta("cause", cause["key"])
		door.pressed.connect(func() -> void: door_pressed.emit(window))
		_doors.append(door)
		slot.add_child(door)
		return
	var note := _cell(slot, String(cause.get("text", "")), UiTheme.CAPTION, true)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
