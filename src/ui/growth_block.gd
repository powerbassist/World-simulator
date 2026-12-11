extends PanelContainer

## The Economy screen's "what drives growth" (the author's pick C, 2026-12-05): the
## months at left (growth_columns.gd), and at right every cause with how far it moved
## over the picked span and how far it holds growth now, a door on the rows whose
## lever is on another screen. The words and the sums are growth_causes.gd's.

const PanelKit = preload("res://src/ui/panel_kit.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const ApprovalList = preload("res://src/ui/approval_list.gd")
const GrowthCauses = preload("res://src/ui/growth_causes.gd")
const GrowthColumns = preload("res://src/ui/growth_columns.gd")
const EconomyDoor = preload("res://src/ui/economy_door.gd")
const DateText = preload("res://src/ui/date_text.gd")
const Strings = preload("res://src/ui/strings.gd")
const Num = preload("res://src/ui/num.gd")

const MONTHS_DRAWN := 12
## The table's columns at text size 100 %, and a row's least height (a door's target).
const TABLE_W := 430.0
const MOVED_W := 58.0
const NOW_W := 66.0
const DOOR_W := 100.0
const ROW_H := EconomyDoor.ROW_H
const GAP := 10
const INDENT := 14.0

var span := "month"
var _history: Array = []
var _months_in_term := 0
var _on_span: Callable
var _on_door: Callable


## `on_span` keeps the player's pick across a rebuild; `on_door` is given a window id.
func setup(history: Array, months_in_term: int, picked_span: String, on_span: Callable, on_door: Callable) -> void:
	_history = history
	_months_in_term = months_in_term
	span = picked_span
	_on_span = on_span
	_on_door = on_door
	theme_type_variation = UiTheme.PLATE  # a sheet of the page, not a tile in one (the Economy spec, section 2)
	_build()


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	add_child(root)
	var model: Dictionary = GrowthCauses.model(_history, span, _months_in_term)

	# What the sheet sums up, said first (the Economy spec, section 2); with no terms yet there is nothing to sum up.
	var lead_words := GrowthCauses.lead(model)
	if lead_words != "":
		var lead := _cell(root, lead_words, UiTheme.LEAD)  # i18n: row-ok worded by growth_causes.gd
		lead.autowrap_mode = TextServer.AUTOWRAP_WORD
		lead.name = "Lead"  # i18n: ok
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", GAP)
	root.add_child(head)
	var title := _cell(head, _title(model), UiTheme.MICRO, true)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD
	if model.is_empty():
		_cell(root, Strings.t("Fills in as the months pass."), UiTheme.CAPTION)
		return
	var spans: Array = []
	for pick in [["month", Strings.t("Last month")], ["year", Strings.t("This year")], ["term", Strings.t("The term")]]:
		spans.append({"id": pick[0], "label": pick[1]})
	PanelKit.segmented(head, spans, span, _pick)

	var colours: Dictionary = GrowthCauses.family_colours(UiTheme.accent())
	var names := {"yours": Strings.t("Your decisions"), "out": Strings.t("Outside your hands"), "knock": Strings.t("Knock-on effects")}
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 24)
	root.add_child(body)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# The chart and the table share the sheet 5 to 7 (the artifact's): the columns' step is capped, so a chart given the
	# whole of a wide sheet would draw its months in a corner.
	left.size_flags_stretch_ratio = 5.0
	left.add_theme_constant_override("separation", 4)
	body.add_child(left)
	_cell(left, Strings.t("Above and below the trend, by month"), UiTheme.MICRO).autowrap_mode = TextServer.AUTOWRAP_WORD
	var chart := GrowthColumns.new()
	left.add_child(chart)
	chart.setup(GrowthCauses.months(_history, MONTHS_DRAWN), colours, names)
	_cell(left, Strings.t("Columns: what pushes it, keyed at right."), UiTheme.CAPTION).autowrap_mode = TextServer.AUTOWRAP_WORD
	_table(body, model, colours, names)


func _title(model: Dictionary) -> String:
	var since: Dictionary = model.get("since", {})
	if since.is_empty():
		return Strings.t("What drives growth · pp a year")
	var month := int(since["month"])
	var when: String = DateText.month_long(month) if int(since["year"]) == int(model["now"]["year"]) \
		else DateText.month_long_year(month, int(since["year"]))
	return Strings.t("What drives growth · pp a year, moved since %s") % when


func _pick(id: String) -> void:
	if id == span:
		return
	span = id
	_on_span.call(id)
	var focused := get_viewport().gui_get_focus_owner()
	var held: bool = focused != null and is_ancestor_of(focused)
	_build()
	# The rebuild freed the segment the keyboard stood on: it goes back to the picked one.
	if held:
		for button in find_children("*", "Button", true, false):  # i18n: ok a class name
			if button.get_meta("segment", "") == id:
				button.grab_focus()


func _table(parent: Control, model: Dictionary, colours: Dictionary, names: Dictionary) -> void:
	var table := VBoxContainer.new()
	table.custom_minimum_size.x = TABLE_W * UiTheme.text_scale()
	table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	table.size_flags_stretch_ratio = 7.0
	table.add_theme_constant_override("separation", 0)
	parent.add_child(table)
	var top := _line(table, false)
	_cell(top, "", "", true)
	_figure(top, Strings.t("Moved"), UiTheme.MICRO, MOVED_W).uppercase = true
	_figure(top, Strings.t("Now"), UiTheme.MICRO, NOW_W).uppercase = true
	_door(top, "")

	var trend: Dictionary = model["trend"]
	_cause(table, trend, 0.0, UiTheme.CAPTION, Strings.t("%s%%") % Num.f(trend["now"], 2))
	for family in model["families"]:
		var row := _line(table)
		row.set_meta("family", family["id"])
		var label := HBoxContainer.new()
		label.add_theme_constant_override("separation", 6)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		label.add_child(ApprovalList.swatch(colours[family["id"]]))
		_cell(label, names[family["id"]], UiTheme.HEADING, true).uppercase = true
		if (family["rows"] as Array).is_empty():
			_figure(row, Strings.t("nothing in force"), UiTheme.CAPTION, MOVED_W + NOW_W + GAP / UiTheme.text_scale())
		else:
			_moved(row, family["moved"])
			_figure(row, GrowthCauses.points(family["now"]), "", NOW_W)
		# Your decisions has its door with nothing in force too: the lever is the screen, in force or not.
		_door(row, "finances" if family["id"] == "yours" else "")
		for cause in family["rows"]:
			_cause(table, cause, INDENT, "", GrowthCauses.points(cause["now"]))
	var total := _line(table)
	total.set_meta("term", "growth")
	_cell(total, Strings.t("Growth, a year"), "", true)
	_moved(total, model["growth"]["moved"])
	_figure(total, Strings.t("%s%%") % GrowthCauses.points(model["growth"]["now"]), "", NOW_W).set_meta("column", "now")
	_door(total, "")


func _cause(table: Control, cause: Dictionary, indent: float, moved_look: String, now: String) -> void:
	var row := _line(table)
	row.set_meta("term", cause["term"])
	if indent > 0.0:
		var gap := Control.new()
		gap.custom_minimum_size.x = indent * UiTheme.text_scale() - GAP
		row.add_child(gap)
	_cell(row, cause["name"], "", true).autowrap_mode = TextServer.AUTOWRAP_WORD  # i18n: row-ok worded by growth_causes.gd
	var moved := _moved(row, cause["moved"])
	if moved_look != "" and absf(cause["moved"]) < GrowthCauses.ZERO:
		moved.theme_type_variation = moved_look
	_figure(row, now, "", NOW_W).set_meta("column", "now")
	_door(row, cause["door"])


## A change: green and signed up, red and signed down, dim at zero, a dash with nothing to compare.
func _moved(row: Control, value: float) -> Label:
	var words := PanelKit.MISSING
	var look := UiTheme.CAPTION
	if not is_nan(value):
		words = GrowthCauses.points(value)
		if absf(value) >= GrowthCauses.ZERO:
			look = UiTheme.GOOD_TEXT if value > 0.0 else UiTheme.BAD_TEXT
	var label := _figure(row, words, look, MOVED_W)
	label.set_meta("column", "moved")
	return label


## One row of the table, under a hairline.
func _line(table: Control, ruled := true) -> HBoxContainer:
	if ruled:
		table.add_child(ApprovalList.rule())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", GAP)
	if ruled:
		row.custom_minimum_size.y = ROW_H * UiTheme.text_scale()
	table.add_child(row)
	return row


func _cell(parent: Control, words: String, variation := "", expand := false) -> Label:
	var label := Label.new()
	label.text = words  # i18n: row-ok the caller passes shown text
	label.theme_type_variation = variation
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if expand:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(label)
	return label


func _figure(row: Control, words: String, variation: String, width: float) -> Label:
	var label := _cell(row, words, variation)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.custom_minimum_size.x = width * UiTheme.text_scale()
	return label


## The last column, always as wide: the door to the screen with the lever, or nothing.
func _door(row: Control, window: String) -> void:
	var slot := HBoxContainer.new()
	slot.alignment = BoxContainer.ALIGNMENT_END
	slot.custom_minimum_size.x = DOOR_W * UiTheme.text_scale()
	row.add_child(slot)
	if window == "":
		return
	var door := EconomyDoor.button(window, _on_door)
	slot.add_child(door)
