extends RefCounted

## The Overview's middle, the author's C3, "open on the sheet, one axis" (2026-11-29): the polls on
## the left, what is judged on the right -- the vote first, then one row per programme goal, each with
## its date as a tag -- and one month axis under both (term_lane.gd), cut at today. No tile and no
## line per thing. Reads term_reads.gd; every door asks through `open`.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const Trends = preload("res://src/ui/trends.gd")
const DateText = preload("res://src/ui/date_text.gd")
const Num = preload("res://src/ui/num.gd")
const PollNoise = preload("res://src/ui/poll_noise.gd")
const TermReads = preload("res://src/ui/term_reads.gd")
const TermLane = preload("res://src/ui/term_lane.gd")
const ProgrammeRuler = preload("res://src/ui/programme_ruler.gd")
const ActsOn = preload("res://src/ui/acts_on.gd")
const Strings = preload("res://src/ui/strings.gd")
const Programme = preload("res://src/sim/programme.gd")

const HOURGLASS := "res://assets/icons/ui/hourglass.svg"
## A judged row and its fixed columns, px at text size 100 % (the picked picture's): every row holds
## the same widths, so the tags, the rulers and their words stand in columns.
const ROW_H := 48.0
## The name column hugs its longest name, between these.
const NAME_W := 150.0
const NAME_MAX_W := 214.0
const TAG_W := 104.0
const RULER_W := 150.0
const WORDS_W := 140.0


## Fills `box` and returns {approval (the left column), figure, vote_row, doors, axis}.
static func fill(box: VBoxContainer, state, loader, open: Callable) -> Dictionary:
	var ns = state.player()
	var past: Array = TermReads.past(state)
	var ahead := TermReads.ahead(state)
	var months: Array = past.map(func(e) -> Array: return [int(e.get("year", 0)), int(e.get("month", 0))])
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 0)
	box.add_child(columns)
	var out := _approval(columns, state, past, months, ahead, open)
	var seam := ColorRect.new()
	seam.color = UiTheme.accent()
	seam.custom_minimum_size.x = 2.0
	seam.mouse_filter = Control.MOUSE_FILTER_IGNORE
	columns.add_child(seam)
	var inset := MarginContainer.new()
	inset.add_theme_constant_override("margin_left", 14)
	_stretch(inset, 0.6)
	columns.add_child(inset)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 0)
	inset.add_child(rows)
	out["vote_row"] = _vote(rows, ns, ahead)
	var doors: Array = []
	var dues: Array = []
	for lane in TermReads.goal_lanes(state, loader):
		var due := int(lane["due"])
		var own := due >= 0 and due < ahead
		if own:
			dues.append(due)
		var row := _row(rows, String(lane["name"]), String(lane["tip"]))  # i18n: row-ok term_reads routes it through Strings.row
		if due >= 0:
			_tag(row.get_child(1), Trends.months_text(due) if own else Strings.t("at the vote"), own)
		ProgrammeRuler.picture(row.get_child(2), lane)
		ProgrammeRuler.words(row.get_child(3), lane)
		var door := _door(row, String(lane["tab"]), open)
		# S3: the programme's Go lands here, on the entry's own door (the Agenda's "Work on it" retired).
		ActsOn.tag(door, [String(lane["id"])])
		doors.append(door)
	_hug([out["vote_row"]] + doors.map(func(door: Control) -> Control: return door.get_parent()))
	_hug_rulers([out["vote_row"]] + doors.map(func(door: Control) -> Control: return door.get_parent()))
	if doors.is_empty():
		doors.append(_unset(rows, state, ns, loader, open))
	out["doors"] = doors
	var axis := TermLane.new()
	box.add_child(axis)
	var vote := Trends.vote_date(ns)
	axis.setup(TermLane.Kind.AXIS, past.size(), ahead, {"months": months, "today": [int(state.year), int(state.month)],
		"vote": DateText.month_year(vote.y, vote.x), "dues": dues})
	# TODAY sits on the seam: the seam is where the polls' column ends.
	var chart: Control = out["chart"]
	chart.resized.connect(func() -> void: axis.set_seam(chart.size.x + 1.0))
	out["axis"] = axis
	return out


static func _stretch(column: Control, share: float) -> void:
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_stretch_ratio = share


## The polls: today's figure, its movement, the past year as a line, and the door to Opinion.
static func _approval(parent: Control, state, past: Array, months: Array, ahead: int, open: Callable) -> Dictionary:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	_stretch(column, 0.4)
	parent.add_child(column)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.custom_minimum_size.y = ROW_H * UiTheme.text_scale()  # its read sits level with the vote's row
	column.add_child(head)
	var read := HFlowContainer.new()
	read.add_theme_constant_override("h_separation", 8)
	read.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	read.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(read)
	_word(read, Strings.t("Approval (polls)"), PanelKit.Tone.PLAIN)
	var figure := _word(read, "%s%%" % Num.f(TermReads.approval_now(state), 0), PanelKit.Tone.PLAIN)
	figure.theme_type_variation = UiTheme.FIGURE
	var change := Trends.approval_delta(state, Trends.TREND_MONTHS)
	if not is_nan(change):
		var moved := _word(read, Strings.t("%s in %d months") % [Trends.change_text(change), Trends.TREND_MONTHS], lane_tone(change))
		moved.tooltip_text = lane_tip(change)
		moved.mouse_filter = Control.MOUSE_FILTER_PASS
	var opinion := PanelKit.button(Strings.t("Opinion ›"), PanelKit.Size.S, PanelKit.BTN_H_ROW)
	opinion.theme_type_variation = UiTheme.GHOST
	opinion.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	opinion.pressed.connect(func() -> void: open.call("society"))
	head.add_child(opinion)
	PanelKit.same_class([opinion], PanelKit.BTN_H_ROW)
	var values: PackedFloat64Array = TermReads.approval(past)
	if values.size() < 2:
		PanelKit.line(column, Strings.t("Fills in as the months pass."))
	var chart := TermLane.new()
	column.add_child(chart)
	chart.setup(TermLane.Kind.APPROVAL, past.size(), ahead, {"values": values, "months": months})
	chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return {"approval": column, "figure": figure, "chart": chart}


## The lane's change takes a tone only past two polls' margins (the author, 2026-11-28, R2): inside them it can
## be the polls' own draws. Judged on the printed figure.
static func lane_tone(change: float) -> int:
	if is_nan(change) or absf(snappedf(change, 0.1)) <= 2.0 * PollNoise.NOISE_MAX_PCT:
		return PanelKit.Tone.DIM
	return PanelKit.tone_for(change, false)


## Why a figure has no tone; "" past the margins, or with no figure.
static func lane_tip(change: float) -> String:
	if is_nan(change) or lane_tone(change) != PanelKit.Tone.DIM:
		return ""
	var why := Strings.t("Neutral: %s points is inside two polls' margins (%s points). It takes a tone only past that.")
	return why % [Num.f(absf(change), 1), Num.f(2.0 * PollNoise.NOISE_MAX_PCT, 0)]


## One judged row: [name | tag | ruler | words | spare | door]. The columns after the name are fixed, so
## a row without one of them (the vote) keeps its place.
static func _row(parent: Control, name: String, tip: String, tone := PanelKit.Tone.PLAIN) -> HBoxContainer:
	var scale := UiTheme.text_scale()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.custom_minimum_size.y = ROW_H * scale
	parent.add_child(row)
	var label := PanelKit.plain_line(row, name, tone)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.clip_text = true
	label.custom_minimum_size.x = NAME_W * scale
	label.size_flags_horizontal = Control.SIZE_FILL
	label.size_flags_vertical = Control.SIZE_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.tooltip_text = tip if tip != "" else name  # the whole name when the dock trims it
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	for column in [[HBoxContainer.new(), TAG_W], [VBoxContainer.new(), RULER_W], [HFlowContainer.new(), WORDS_W]]:
		var held: Control = column[0]
		held.custom_minimum_size.x = float(column[1]) * scale
		held.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(held)
	row.get_child(2).add_theme_constant_override("separation", 0)
	row.get_child(3).add_theme_constant_override("h_separation", 12)
	row.get_child(3).add_theme_constant_override("v_separation", 0)
	var spare := Control.new()
	spare.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spare.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spare)
	return row


## One width for every row's name, so the tags stand in a column; the spare width goes before the doors.
static func _hug(rows: Array) -> void:
	var scale := UiTheme.text_scale()
	var width := NAME_W * scale
	for row in rows:
		var label: Label = row.get_child(0)
		var said := label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			label.get_theme_font_size("font_size"))
		width = maxf(width, ceilf(said.x) + 1.0)
	for row in rows:
		(row.get_child(0) as Label).custom_minimum_size.x = minf(width, NAME_MAX_W * scale)


## One width for every row's ruler too: ends with their units can need more than RULER_W (a share of GDP), and a row
## left to grow alone drew a longer ruler than the next and pushed its words out of line.
static func _hug_rulers(rows: Array) -> void:
	var scale := UiTheme.text_scale()
	var width := RULER_W * scale
	for row in rows:
		# Measured off the font, as _hug does: a label's minimum is still stale in the frame that builds it.
		var ends := 0.0
		for label: Label in row.get_child(2).find_children("*", "Label", true, false):  # i18n: ok a class name
			ends += ceilf(label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				label.get_theme_font_size("font_size")).x)
		# The ends sit past the start's tick, so they get the ruler less the share kept behind it.
		if ends > 0.0:
			width = maxf(width, ceilf((ends + roundf(ProgrammeRuler.END_GAP * scale)) / (1.0 - ProgrammeRuler.BEHIND)))
	for row in rows:
		(row.get_child(2) as Control).custom_minimum_size.x = width


## A date as a tag, the lead's tags: amber with the hourglass for a count, neutral for "at the vote".
static func _tag(holder: Control, text: String, counts: bool) -> void:
	var plate := PanelKit.chip(holder, text, UiTheme.CHIP_WARN if counts else UiTheme.CHIP, HOURGLASS if counts else "")
	plate.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var words: Label = plate.get_child(0).get_child(-1)
	words.autowrap_mode = TextServer.AUTOWRAP_OFF


## The row's door; "" draws none and keeps its place.
static func _door(row: HBoxContainer, window: String, open: Callable) -> Button:
	var door := PanelKit.icon_button("chevron_right", Strings.t("Open"))  # i18n: ok a glyph name
	door.custom_minimum_size.y = PanelKit.BTN_H_ROW * UiTheme.text_scale()
	door.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if window == "":
		door.disabled = true
		door.focus_mode = Control.FOCUS_NONE
		door.mouse_filter = Control.MOUSE_FILTER_IGNORE
		door.modulate = Color.TRANSPARENT
	door.pressed.connect(func() -> void: open.call(window))
	row.add_child(door)
	return door


## Which vote, named (V5.2-0b: Society counts the assembly's, so an unnamed count reads as a contradiction).
static func _vote(parent: Control, ns, ahead: int) -> HBoxContainer:
	var row := _row(parent, Strings.t("Presidential vote") if bool(ns.has_executive) else Strings.t("Assembly vote"), "")
	_tag(row.get_child(1), Trends.months_text(ahead), true)
	_door(row, "", Callable())
	return row


## No programme: a first day offers one (the door opens the file), any later month says there is none; the
## rule and the date it next opens stay in the tooltip (T5), and the door leads to the campaign.
static func _unset(parent: Control, state, ns, loader, open: Callable) -> Button:
	var to_choose := not Programme.available(state, ns, loader).is_empty()
	var tip := TermReads.record_text(ns, loader).strip_edges() if to_choose \
		else TermReads.unset_line(ns) + "\n" + TermReads.unset_rule(ns) + TermReads.record_text(ns, loader)
	var row := _row(parent, Strings.t("Programme to choose") if to_choose else Strings.t("No programme goal this term."),
		tip, PanelKit.Tone.DIM)
	# A sentence, not a name: it takes the columns it has nothing for.
	(row.get_child(0) as Label).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in range(1, row.get_child_count()):
		(row.get_child(i) as Control).hide()
	return _door(row,"programme" if to_choose else ("" if Programme.is_term_start(ns) else "campaign"), open)


## A line that never wraps: a wrapping label in a flow takes no width and stacks its words.
static func _word(parent: Control, text: String, tone: int) -> Label:
	var label := PanelKit.plain_line(parent, text, tone)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	return label
