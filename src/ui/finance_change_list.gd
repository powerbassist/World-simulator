extends VBoxContainer

## One side of the finance bill's changes in its document (finance_sheet.gd; Design's option C, the author's pick): the
## side's head (how many changes and their money a year), then each change on two lines -- its name, money and remove
## mark; its rate and who gains (▲) or pays (▼) -- and two or more small ones folded into one row that a press opens
## where the first of them stood. The list scrolls under its head.
##
## A row's line two is a neutral read: a spending line's blocs are the ones that weigh its issue (finance_who.gd), a
## tax's are its payers (the data); a rise pleases the line's blocs and angers the payers, a cut the reverse. The
## brackets, a tax created and a tax abolished name no one.

## A change's remove mark was pressed: (channel, key) as FinanceDraft.drop takes them.
signal drop_pressed(channel: String, key: String, mark: BaseButton)

const FinanceRows = preload("res://src/ui/finance_rows.gd")
const FinanceUnits = preload("res://src/ui/finance_units.gd")
const FinanceDraft = preload("res://src/ui/finance_draft.gd")
const FinanceSteps = preload("res://src/ui/finance_steps.gd")
const FinanceWho = preload("res://src/ui/finance_who.gd")
const RingScroll = preload("res://src/ui/ring_scroll.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")
const EffectsStrip = preload("res://src/ui/effects_strip.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const Strings = preload("res://src/ui/strings.gd")

## The remove mark's side, the folded rows' indent and the tallest an open list stands, at text 100.
const MARK := 30.0  # at 90 % text still wider than the icon and its margins, so the spacers match the rows
const INDENT := 16.0
const TALLEST := 420.0
## The list never closes below this, however short the screen.
const LIST_MIN := 40.0

## True once the reader opened the fold; a caller that rebuilds the list hands it on.
var unfolded := false
## A bill at vote is read only: its rows have no remove mark, nor the room for one. Set before build().
var marks := true
## Room over the head, set before build(): the document's lists start as low as the vote tile's content.
var top_inset := 0.0
var scroll: ScrollContainer
var _rows_box: VBoxContainer
var _head_room: Control  # after the head's sum: what a row keeps right of its money
var _state
var _loader
var _who: FinanceWho


## Call after add_child(): `rows` are the side's drafted rows and `gains` each one's money a year (a gain positive),
## `side_bn` the whole side's. `unit` follows the count in the head. The list adds up to its head: `carried`, the part
## of the bill already before the Assembly (an amendment's), is a line of its own, and so is what that and the rows
## together miss, as on the rail's chart.
func build(state, loader, who: FinanceWho, title: String, unit: String, rows: Array, gains: Array, side_bn: float,
		carried := 0.0) -> void:
	_state = state
	_loader = loader
	_who = who
	add_theme_constant_override("separation", 2)
	if top_inset > 2.0:
		var over := Control.new()
		over.custom_minimum_size.y = top_inset - 2.0  # and the separation under it
		add_child(over)
	_head(title, unit, rows.size(), side_bn)
	scroll = RingScroll.new()
	scroll.name = "SheetList"  # i18n: ok a node name, found by tests
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_rows_box = VBoxContainer.new()
	_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_box.add_theme_constant_override("separation", 6)
	scroll.add_child(_rows_box)
	var held := absf(carried) >= EffectsStrip.SUM_ZERO_BN
	if held:
		_own_line("SheetCarried", Strings.t("From the tabled bill"), carried)  # i18n: ok a node name
	var missed := side_bn - carried
	for gain in gains:
		missed -= float(gain)
	# Under the rail's threshold it is rounding -- unless it is all that moves a side with no line to say it.
	var said := absf(missed) >= (EffectsStrip.SUM_ZERO_BN if rows.is_empty() and not held else FinanceSteps.RESIDUAL_BN)
	if rows.is_empty():
		if said:
			_own_line("SheetMissed", Strings.t("Together, and what the rows alone miss"), missed)  # i18n: ok a node name
		elif not held:
			PanelKit.plain_line(_rows_box, Strings.t("No change.")).theme_type_variation = UiTheme.CAPTION
		return
	var small: Array = range(rows.size()).filter(func(i: int) -> bool: return absf(float(gains[i])) < FinanceSteps.SMALL_STEP_BN)
	var fold: VBoxContainer = null
	for i in rows.size():
		if small.size() < 2 or not small.has(i):
			_change(_rows_box, rows[i], float(gains[i]))
		elif fold == null:
			fold = _fold(small.size(), small.reduce(func(sum: float, n: int) -> float: return sum + float(gains[n]), 0.0))
			for n in small:
				_change(fold, rows[n], float(gains[n]))
	if said:
		_own_line("SheetMissed", Strings.t("Together, and what the rows alone miss"), missed)  # i18n: ok a node name


## The scroll takes its rows' height, or what is left of `room` under the head, up to TALLEST; the head's sum keeps
## over the rows' money when the scrollbar takes its width from them.
func cap(room: float) -> void:
	if _head_room != null and _rows_box.size.x > 0.0:
		# Measured, not summed: the scroll keeps its ring's inset, and the bar's width and gap while it shows.
		var over := _mark_room() + get_global_rect().end.x - _rows_box.get_global_rect().end.x
		if not is_equal_approx(_head_room.custom_minimum_size.x, over):
			_head_room.custom_minimum_size.x = over
	var head := get_combined_minimum_size().y - scroll.custom_minimum_size.y
	var inset := scroll.get_theme_stylebox("panel").get_minimum_size().y
	var tall := minf(TALLEST * UiTheme.text_scale(), maxf(room - head, LIST_MIN))
	var height := minf(_rows_box.get_combined_minimum_size().y + inset, tall)
	if not is_equal_approx(scroll.custom_minimum_size.y, height):
		scroll.custom_minimum_size.y = height


func _head(title: String, unit: String, count: int, side_bn: float) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 0)
	add_child(line)
	_space(line, RingScroll.ROOM)  # the head starts where the rows do, inside their scroll's ring room
	var head := _word(line, ("%s · %d" % [title, count] if count > 0 else title).to_upper(), UiTheme.MICRO)
	head.name = "SheetCount"  # i18n: ok a node name, found by tests
	# The unit takes what the head leaves: a long language's words never widen the document.
	var after := _word(line, unit if count > 0 else "", UiTheme.MICRO)
	after.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	after.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if unit != "":
		after.name = "SheetUnit"  # i18n: ok a node name, found by tests
	if count > 0 or absf(side_bn) >= EffectsStrip.SUM_ZERO_BN:
		var sum := _word(line, side_text(side_bn), _tone(side_bn))
		sum.name = "SideSum"  # i18n: ok a node name, found by tests
		_head_room = _space(line, _mark_room() + RingScroll.ROOM)


static func _tone(bn: float) -> String:
	return EffectsStrip.cell_variation(EffectsStrip.money_tone(bn))


## A side's money, as its bar words it.
static func side_text(bn: float) -> String:
	return FinanceSteps.move_text(bn)


## A row's room right of its money: the remove mark and the gap before it.
func _mark_room() -> float:
	return MARK * UiTheme.text_scale() + 8.0 if marks else 0.0


func _space(line: Control, wide: float) -> Control:
	var room := Control.new()
	room.custom_minimum_size.x = wide
	line.add_child(room)
	return room


## A part of the side that is no drafted row (the bill already before the Assembly, what the rows miss together): its
## words and its money, and no mark, for nothing here takes it out.
func _own_line(node_name: String, words: String, bn: float) -> void:
	var line := HBoxContainer.new()
	line.name = node_name
	line.add_theme_constant_override("separation", 0)
	_rows_box.add_child(line)
	var said := PanelKit.plain_line(line, words)
	said.theme_type_variation = UiTheme.CAPTION
	said.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_word(line, side_text(bn), _tone(bn)).name = "Money"  # i18n: ok a node name
	_space(line, _mark_room())


## The small changes' one row, and the box under it that holds them; shut, they take no room and no focus (the
## engine's focus search skips what is hidden).
func _fold(count: int, sum: float) -> VBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 0)
	line.custom_minimum_size.y = MARK * UiTheme.text_scale()
	_rows_box.add_child(line)
	var named := Strings.tn("%d small change", "%d small changes", count) % count
	# A flush button, so the whole row is the target and its words are the text tone.
	var row := Button.new()
	row.name = "FoldRow"  # i18n: ok a node name, found by tests
	row.theme_type_variation = ControlStyle.FLUSH_ROW
	row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(row)
	_space(line, 8.0)  # the focus ring's room before the sum
	_word(line, side_text(sum), _tone(sum)).name = "FoldSum"  # i18n: ok a node name, found by tests
	_space(line, _mark_room())
	var indented := MarginContainer.new()
	indented.add_theme_constant_override("margin_left", roundi(INDENT * UiTheme.text_scale()))
	_rows_box.add_child(indented)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	indented.add_child(box)
	var shown := func() -> void:
		indented.visible = unfolded
		row.text = ("▾ " if unfolded else "▸ ") + named
	shown.call()
	row.pressed.connect(func() -> void:
		unfolded = not unfolded
		shown.call())
	return box


## One change on two lines: its name, its tag, its money a year and its remove mark; then its rate and who.
func _change(parent: Control, row: Dictionary, gain: float) -> void:
	var ns = _state.player()
	var channel := String(row["channel"])
	var key := String(row["key"])
	var id := FinanceRows.row_id(channel, key)
	var box := VBoxContainer.new()
	box.name = "SheetRow_" + id.replace(":", "_")  # i18n: ok a node name, found by tests
	box.add_theme_constant_override("separation", -4)  # the rate takes up the room the mark leaves under the name
	parent.add_child(box)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	box.add_child(line)
	var born := bool(row.get("birth", false))
	var abolished := channel == FinanceDraft.ABOLISH
	# The tag says what happens to the tax, so the name is the tax's own, not "Creation of ...".
	var title := Strings.row_name("taxes", ns.tax_library[key]) if born or abolished else FinanceRows.change_label(ns, row)
	var name_label := PanelKit.plain_line(line, title)
	name_label.theme_type_variation = ControlStyle.STRONG
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.name = "Name"  # i18n: ok a node name, found by tests
	if born or abolished:
		var tag := PanelKit.chip(line, Strings.t("New") if born else Strings.t("Abolished"), UiTheme.CHIP)
		tag.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		(tag.get_child(0).get_child(-1) as Label).autowrap_mode = TextServer.AUTOWRAP_OFF
	var money := _word(line, EffectsStrip.sum_text(gain), _tone(gain))
	money.name = "Money"  # i18n: ok a node name, found by tests
	for said: Label in [name_label, money]:
		said.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if marks:
		# The kit's glyph button at a row's size: the cross stands in the middle of its square, level with the money.
		var mark := PanelKit.icon_button("close", Strings.t("Take this change out of the draft"))  # i18n: ok a glyph name
		mark.theme_type_variation = ControlStyle.ROW_ICON
		mark.custom_minimum_size = Vector2(MARK, MARK) * UiTheme.text_scale()
		mark.set_meta("drop", id)
		mark.pressed.connect(func() -> void: drop_pressed.emit(channel, key, mark))
		line.add_child(mark)
	else:
		line.custom_minimum_size.y = MARK * UiTheme.text_scale()  # the height the mark gave it
	if row.has("name"):
		return  # a project has no rate, and its blocs are not read here
	var second := HFlowContainer.new()
	second.add_theme_constant_override("h_separation", 10)
	box.add_child(second)
	# The side's head says "% of GDP" once; the row keeps the sign of a share.
	var rate := FinanceRows.change_figures(ns, row)
	if channel == FinanceDraft.SPENDING:
		rate = rate.replace(Strings.t("% of GDP"), FinanceUnits.suffix("%"))  # i18n: ok a unit's sign
	_word(second, rate, UiTheme.CAPTION)
	if not born and not abolished:
		_who_line(second, channel, key, float(row["draft"]) > float(row["live"]))


## A label that is never wrapped: a "11 → 12 %" folded in a tight row is a column of single words.
func _word(parent: Control, text: String, variation: String) -> Label:
	var label := Label.new()
	label.text = text  # i18n: row-ok the caller passes shown text
	label.theme_type_variation = variation
	parent.add_child(label)
	return label


## Who a rise or a cut pleases and angers: one phrase a side with a triangle and a tone, never colour alone; the
## hover says what the triangle means and names every bloc.
func _who_line(box: Control, channel: String, key: String, rise: bool) -> void:
	var pleased: Array = []
	var angered: Array = []
	if channel == FinanceDraft.SPENDING:
		(pleased if rise else angered).append_array(_who.line_blocs(_state, _loader, key))
	elif channel == FinanceDraft.TAX:
		(angered if rise else pleased).append_array(_state.player().tax_library[key].get("who_pays", []))
	for side in [[pleased, "▲ ", UiTheme.GOOD_SMALL, Strings.t("Gain from it: %s")], [angered, "▼ ", UiTheme.BAD_SMALL, Strings.t("Pay for it: %s")]]:
		var blocs: Array = side[0]
		if blocs.is_empty():
			continue
		var phrase := _word(box, String(side[1]) + FinanceWho.named(blocs), String(side[2]))
		phrase.name = "Who"  # i18n: ok a node name, found by tests
		phrase.tooltip_text = String(side[3]) % FinanceWho.named(blocs, true)  # every bloc, as the rail's hover
		phrase.mouse_filter = Control.MOUSE_FILTER_PASS
