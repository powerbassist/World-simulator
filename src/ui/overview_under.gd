extends RefCounted

## Under the Overview's middle (the author's pick, 2026-11-29): the majority as a margin with its
## seat strip, and the state's own reads, two tiles of one height. Read-only over GameState; every
## door asks through `open`.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const Strings = preload("res://src/ui/strings.gd")
const SeatStrip = preload("res://src/ui/seat_strip.gd")
const MajorityMargins = preload("res://src/ui/majority_margins.gd")
const PresidencyRows = preload("res://src/ui/presidency_rows.gd")


## Fills `box` and returns {majority_door}.
static func fill(box: HBoxContainer, state, loader, open: Callable) -> Dictionary:
	var door := _majority(box, state.player(), loader, open)
	_state(box, state, open)
	return {"majority_door": door}


static func _majority(box: Control, ns, loader, open: Callable) -> Button:
	var column := PanelKit.headed_tile(box, Strings.t("Majority"), 3.0)
	var door := PanelKit.button(Strings.t("Parliament ›"), PanelKit.Size.S, PanelKit.BTN_H_ROW)
	door.theme_type_variation = UiTheme.GHOST
	door.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	column.get_child(0).add_child(door)
	PanelKit.same_class([door], PanelKit.BTN_H_ROW)
	door.pressed.connect(func() -> void: open.call("majority"))
	var read := PresidencyRows.majority(ns, loader)
	var margin := int(read["margin"])
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 20)
	column.add_child(body)
	var held := VBoxContainer.new()
	body.add_child(held)
	var figure := PanelKit.figure(held, "%+d" % margin,
		Strings.tn("seat over the majority", "seats over the majority", margin) if margin >= 0
		else Strings.tn("seat short of the majority", "seats short of the majority", -margin),
		PanelKit.Tone.PLAIN if margin >= 0 else PanelKit.Tone.BAD)
	(figure.get_child(1) as Label).autowrap_mode = TextServer.AUTOWRAP_OFF
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	var need := int(read["need"])
	var parts: Array = []
	for part in MajorityMargins.chamber_parts(ns, loader.parties.get(ns.id, []) if loader != null else []):
		parts.append({"value": part["value"], "color": part["color"], "lit": part["gov"]})
	var strip := SeatStrip.new()
	right.add_child(strip)
	strip.setup(parts, int(ns.assembly_seats), need, 0, 0)
	strip.line_label = str(need)
	var foot := HFlowContainer.new()
	foot.add_theme_constant_override("h_separation", 12)
	right.add_child(foot)
	# The margin above is the government's: in cohabitation that government is not the president's.
	if bool(ns.is_cohabitation):
		_tag(foot, Strings.t("Cohabitation"), UiTheme.CHIP_WARN).tooltip_text = \
			Strings.t("Cohabitation — the assembly majority is against you")
	var verdict := PanelKit.plain_line(foot, String(read["censure"]), int(read["tone"]))
	verdict.autowrap_mode = TextServer.AUTOWRAP_OFF
	verdict.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if String(read["article"]) != "":
		_tag(foot, String(read["article"]))
	return door


## A chip that holds its one line in a flow.
static func _tag(parent: Control, text: String, variation := UiTheme.CHIP) -> Control:
	var tag := PanelKit.chip(parent, text, variation)
	tag.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	(tag.get_child(0).get_child(-1) as Label).autowrap_mode = TextServer.AUTOWRAP_OFF
	return tag


## One line per read, each its own door (defence and services open different tabs); a bad one says
## so with its glyph, never by colour alone.
static func _state(box: Control, state, open: Callable) -> void:
	var column := PanelKit.headed_tile(box, Strings.t("The state"), 2.0)
	for read in PresidencyRows.state_lines(state, state.player()):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		column.add_child(row)
		var words := VBoxContainer.new()
		words.add_theme_constant_override("separation", 0)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(words)
		var bad := int(read[1]) == PanelKit.Tone.BAD
		var text := String(read[0])
		if bad:
			text = "▼ " + text  # i18n: ok a glyph before translated words
		var labels: Array = [PanelKit.plain_line(words, text, int(read[1]))]
		if String(read[3]) != "":
			labels.append(PanelKit.plain_line(words, String(read[3])))
		var door := PanelKit.icon_button("chevron_right", Strings.t("Open"))  # i18n: ok a glyph name
		door.custom_minimum_size.y = PanelKit.BTN_H_ROW * UiTheme.text_scale()
		door.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var window := String(read[2])
		door.pressed.connect(func() -> void: open.call(window))
		row.add_child(door)
		for label in labels:
			label.mouse_filter = Control.MOUSE_FILTER_STOP
			label.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			label.gui_input.connect(func(event: InputEvent) -> void:
				if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
					door.pressed.emit())
