extends VBoxContainer

## The Society screen's right column: what pulls opinion in the picked month, family
## by family, each cause with a door to the screen that acts on it or a note saying
## why there is none. It is the charts' reading path: every figure they draw is
## printed here.

const ApprovalRecord = preload("res://src/ui/approval_record.gd")
const PollsChart = preload("res://src/ui/approval_polls_chart.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const ChartStyle = preload("res://src/ui/chart_style.gd")
const DateText = preload("res://src/ui/date_text.gd")
const Strings = preload("res://src/ui/strings.gd")
const K = preload("res://src/sim/opinion_constants.gd")

## Window id (or "street", this screen's own section) -> [the door's word, where it leads].
const DOORS := {
	"economy": ["Economy", "Opens Economy"],  # i18n: msgid
	"finances": ["Books", "Opens Finances › Books"],  # i18n: msgid
	"legislature": ["Bills", "Opens Parliament › Bills"],  # i18n: msgid
	"campaign": ["Campaign", "Opens Opinion › Campaign"],  # i18n: msgid
	"overview": ["Presidency", "Opens Presidency › Overview"],  # i18n: msgid
	"diplomacy": ["Diplomacy", "Opens Diplomacy"],  # i18n: msgid
	"energy": ["Energy", "Opens Energy"],  # i18n: msgid
	"companies": ["Sectors", "Opens Sectors › Overview"],  # i18n: msgid
	"projects": ["Public Works", "Opens Finances › Public Works"],  # i18n: msgid
	"region": ["Regions", "Opens Regions"],  # i18n: msgid
	"street": ["Street", "Goes to what calms the street"],  # i18n: msgid
}
const WIDTH := 380.0
const FIGURE_WIDTH := 52.0
const END_WIDTH := 120.0
const INDENT := 18.0

signal door_pressed(window_id: String)

var _doors: Array = []


func _init() -> void:
	add_theme_constant_override("separation", 2)
	custom_minimum_size.x = WIDTH * UiTheme.text_scale()


## `month` is a record of ApprovalRecord.months(), `blocks` its blocks(), `looks` the
## families' names and colours; `today` words the total in the present.
func show_month(month: Dictionary, blocks: Array, looks: Dictionary, today: bool) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_doors = []
	var head := _line()
	_cell(head, (Strings.t("%s · what pulls it") % DateText.month_long_year(month["month"], month["year"])).to_upper(), UiTheme.MICRO, true)
	_cell(head, Strings.t("points").to_upper(), UiTheme.MICRO)
	if not is_nan(month["poll"]):
		PanelKit.plain_line(self, Strings.t("Poll %.0f%% (%.0f%% to %.0f%%)") % PollsChart.poll_figures(month["poll"]))
	if not month["recorded"]:
		PanelKit.plain_line(self, Strings.t("The term opens here. No cause has built up yet.") if month["opening"]
			else Strings.t("No causes were recorded for this month."), PanelKit.Tone.PLAIN)
		return
	for block in blocks:
		_block(block, looks.get(block["family"], {}))
	add_child(HSeparator.new())
	var total := _line()
	_cell(total, Strings.t("The causes pull toward") if today else Strings.t("The causes pulled toward"), "", true)
	_cell(total, "%.0f%%" % month["pull"], UiTheme.LEAD)
	PanelKit.plain_line(self, Strings.t("Opinion follows: it closes %.0f%% of the gap each month. Click a month on either chart to read it here.") % (K.INERTIA_RATE * 100.0))
	if not _doors.is_empty():
		PanelKit.same_class(_doors, PanelKit.BTN_H_ROW)


func _block(block: Dictionary, look: Dictionary) -> void:
	add_child(HSeparator.new())
	var row := _line()
	row.add_child(swatch(look.get("color", UiTheme.TEXT_DIM)))
	var figure: Array = ApprovalRecord.toned(block["pts"])
	if block["single"]:
		var cause: Dictionary = block["causes"][0]
		_cell(row, cause["shown"], "", true)
		_figure(row, figure)
		_end(row, cause)
		return
	var head := _cell(row, look.get("shown", block["family"]), UiTheme.LEAD, true)
	head.tooltip_text = String(look.get("holds", ""))  # i18n: row-ok worded by family_looks()
	head.mouse_filter = Control.MOUSE_FILTER_STOP
	_figure(row, figure)
	_end(row, {})
	for cause in block["causes"]:
		var line := _indented()
		_cell(line, cause["shown"], "", true)
		_figure(line, [ApprovalRecord.figure(cause["pts"]), ""])
		_end(line, cause)
	if block["rest"] > 0:
		var line := _indented()
		_cell(line, Strings.t("%d smaller") % block["rest"], UiTheme.CAPTION, true)
		_figure(line, [ApprovalRecord.figure(block["rest_pts"]), UiTheme.CAPTION])
		_end(line, {})


static func swatch(color: Color) -> ColorRect:
	var out := ColorRect.new()
	out.color = color
	out.custom_minimum_size = Vector2(ChartStyle.SWATCH, ChartStyle.SWATCH)
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return out


func _line() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.custom_minimum_size.y = PanelKit.BTN_H_ROW * UiTheme.text_scale()
	add_child(row)
	return row


func _indented() -> HBoxContainer:
	var row := _line()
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


func _figure(row: HBoxContainer, figure: Array) -> void:
	var label := _cell(row, figure[0], figure[1])
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.custom_minimum_size.x = FIGURE_WIDTH * UiTheme.text_scale()


## The row's last column: a door, a note, or nothing, always as wide.
func _end(row: HBoxContainer, cause: Dictionary) -> void:
	var window := String(cause.get("door", ""))
	if DOORS.has(window):
		var door := PanelKit.button("%s ›" % Strings.t(String(DOORS[window][0])), PanelKit.Size.S, PanelKit.BTN_H_ROW)
		door.theme_type_variation = UiTheme.GHOST
		door.tooltip_text = Strings.t(String(DOORS[window][1]))
		door.size_flags_horizontal = Control.SIZE_SHRINK_END
		door.pressed.connect(func() -> void: door_pressed.emit(window))
		_doors.append(door)
		var slot := HBoxContainer.new()
		slot.alignment = BoxContainer.ALIGNMENT_END
		slot.custom_minimum_size.x = END_WIDTH * UiTheme.text_scale()
		slot.add_child(door)
		row.add_child(slot)
		return
	var note := _cell(row, String(cause.get("note", "")), UiTheme.CAPTION)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	note.autowrap_mode = TextServer.AUTOWRAP_WORD
	note.custom_minimum_size.x = END_WIDTH * UiTheme.text_scale()
