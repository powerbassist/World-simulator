extends RefCounted

## The Overview's bottom (the author's pick, bottom A, 2026-11-29): three tiles of one width and
## height -- who is waiting on the player, what the country wants, what the player's decisions did.
## Each thing keeps one door. Read-only over GameState; every door asks through `open`.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const Strings = preload("res://src/ui/strings.gd")
const MoodIcon = preload("res://src/ui/mood_icon.gd")
const Portrait = preload("res://src/ui/portrait.gd")
const OutlinerReadings = preload("res://src/ui/outliner_readings.gd")
const PresidencyRows = preload("res://src/ui/presidency_rows.gd")
const MeterBar = preload("res://src/ui/meter_bar.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")
const Opinion = preload("res://src/sim/opinion.gd")
const K = preload("res://src/sim/opinion_constants.gd")

## Rows of the first tile at rest, the strongest first.
const OPEN_SHOWN := 4
## What the country wants: the two issues the Overview keeps.
const TOP_ISSUE_COUNT := 2
## Past decisions: two stand, the rest (up to the Overview's U4 number in all) unfold.
const DECISIONS_AT_REST := 2
const DECISIONS_SHOWN := 5
## The weight meter's end: no issue weighs more than a quarter in the content's electorates.
const WEIGHT_TOP := 0.25
## The mood glyph's side, px at text size 100 %.
const FACE_PX := 14.0


## Fills `box` with the three tiles. `read` is the page's chief read (the month's booked effects);
## `unfolded` whether the first tile shows every row, `unfold` flips it. Returns {open_box,
## open_rows, open_door, want_doors, decided_toggle, decided_box}.
static func fill(box: HBoxContainer, state, loader, read: Dictionary, unfolded: bool, unfold: Callable, open: Callable) -> Dictionary:
	var out := _open_now(box, state, loader, unfolded, unfold, open)
	out["want_doors"] = _wants(box, state.player(), open)
	out.merge(_decided(box, state, read))
	return out


## The register's pins less the programme's (the middle draws those). One section keeps its own title;
## several stand under "Open now", a sub-head each. The door opens the one tab that holds every row,
## else it unfolds the rest here.
static func _open_now(box: Control, state, loader, unfolded: bool, unfold: Callable, open: Callable) -> Dictionary:
	var reads: Array = []
	var total := 0
	var windows := {}
	for section in OutlinerReadings.SECTIONS:
		if section == "agenda":
			continue
		var r: Dictionary = OutlinerReadings.read(section, state, loader)
		if not bool(r["visible"]):
			continue
		reads.append(r)
		total += (r["all"] as Array).size()
		for row in (r["all"] as Array):
			windows[String(row["window"])] = true
	var column := PanelKit.headed_tile(box, String(reads[0]["title"]) if reads.size() == 1 else Strings.t("Open now"))
	var door: Button = null
	var one_tab: bool = windows.size() == 1
	if total > 0 and one_tab:
		var window := String(windows.keys()[0])
		door = _head_door(column, Strings.t("All %d ›") % total)  # "›" opens a tab
		door.pressed.connect(func() -> void: open.call(window))
	elif total > OPEN_SHOWN:
		door = _head_door(column, (Strings.t("All %d ▾") if unfolded else Strings.t("All %d ▸")) % total)
		door.pressed.connect(unfold)
	var shown: Array = []
	var left := total if unfolded and not one_tab else OPEN_SHOWN
	for r in reads:
		var rows: Array = (r["all"] as Array).slice(0, left)
		left -= rows.size()
		if reads.size() > 1 and not rows.is_empty():
			PanelKit.plain_line(column, String(r["title"])).theme_type_variation = UiTheme.MICRO
		for row in rows:
			shown.append(_open_row(column, row, open))
	if shown.is_empty():
		PanelKit.line(column, Strings.t("Nothing pinned."))
	return {"open_box": column, "open_rows": shown, "open_door": door}


## A pinned thing: its name as the door, and a person's feeling as a tag. The worst grades say it
## with a face too, never by their colour alone.
static func _open_row(parent: Control, row: Dictionary, open: Callable) -> Button:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	parent.add_child(line)
	var name := PanelKit.sized(Button.new())
	name.theme_type_variation = ControlStyle.FLUSH_PLAIN
	name.alignment = HORIZONTAL_ALIGNMENT_LEFT
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.text = String(row.get("who", row["text"]))  # i18n: row-ok worded by outliner_readings.gd
	name.tooltip_text = String(row["text"])  # i18n: row-ok worded by outliner_readings.gd
	var window := String(row["window"])
	name.pressed.connect(func() -> void: open.call(window))
	line.add_child(name)
	if not row.has("word"):
		name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		return name
	name.clip_text = true
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var worst := int(row["grade"]) >= 2
	var tag := PanelKit.chip(line, String(row["word"]), UiTheme.CHIP_BAD if worst else UiTheme.CHIP)
	tag.size_flags_horizontal = Control.SIZE_SHRINK_END
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var words: Label = tag.get_child(0).get_child(-1)
	words.autowrap_mode = TextServer.AUTOWRAP_OFF
	if worst:
		var face := MoodIcon.new()
		tag.get_child(0).add_child(face)
		tag.get_child(0).move_child(face, 0)
		face.emotion = Portrait.Emotion.WEARY
		# The icon's own tip is about the president's approval: here the chip's word says the feeling.
		face.tooltip_text = ""
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		face.custom_minimum_size = Vector2(FACE_PX, FACE_PX) * UiTheme.text_scale()
	return name


static func _wants(box: Control, ns, open: Callable) -> Array:
	var column := PanelKit.headed_tile(box, Strings.t("What the country wants"))
	_head_door(column, Strings.t("Opinion ›")).pressed.connect(func() -> void: open.call("society"))
	var top := Opinion.top_issues(ns, TOP_ISSUE_COUNT)
	var satisfaction := Opinion.issue_satisfaction(ns)
	var doors: Array = []
	if top.is_empty():
		PanelKit.line(column, PanelKit.MISSING)
	for entry in top:
		var issue: String = entry[0]
		var weight := float(entry[1])
		var sat := float(satisfaction.get(issue, 0.0))
		var line := HFlowContainer.new()
		line.add_theme_constant_override("h_separation", 8)
		column.add_child(line)
		var name := PanelKit.sized(Button.new())
		name.theme_type_variation = ControlStyle.FLUSH
		name.alignment = HORIZONTAL_ALIGNMENT_LEFT
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name.text = String(K.ISSUE_LABEL.get(issue, issue))  # i18n: row-ok ISSUE_LABEL is translated at its source
		name.pressed.connect(func() -> void: open.call("society"))
		line.add_child(name)
		doors.append(name)
		var share := PanelKit.plain_line(line, Strings.t("%.0f%% of what people weigh") % (weight * 100.0))
		share.autowrap_mode = TextServer.AUTOWRAP_OFF
		share.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var read := HBoxContainer.new()
		read.add_theme_constant_override("separation", 10)
		column.add_child(read)
		var bar := PanelKit.meter(read, weight, WEIGHT_TOP, -1.0)
		(bar as MeterBar).fill_color = UiTheme.TEXT_DIM
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		PanelKit.plain_line(read, PresidencyRows.satisfaction_word(sat), PresidencyRows.satisfaction_tone(sat)).autowrap_mode = TextServer.AUTOWRAP_OFF
	return doors


## The month's booked effects first (the retired plate's "What your choices did"), then the ledger.
static func _decided(box: Control, state, read: Dictionary) -> Dictionary:
	var effects: Array = read.get("effects", [])
	var past: Array = state.recent_effects.slice(0, DECISIONS_SHOWN)
	var held := effects.size() + past.size()
	var column := PanelKit.headed_tile(box, Strings.t("What your decisions did · %d") % held)
	var toggle := _head_door(column, Strings.t("All %d ▸") % held)
	toggle.visible = held > DECISIONS_AT_REST
	var rows: Array = []
	for effect in effects:
		rows.append(PresidencyRows.choice_effect(effect))
	for effect in past:
		rows.append(PresidencyRows.effect_row(effect))
	if rows.is_empty():
		PanelKit.line(column, Strings.t("Nothing committed yet this game."))
	var rest := VBoxContainer.new()
	rest.add_theme_constant_override("separation", 6)
	rest.visible = false
	for i in rows.size():
		(column if i < DECISIONS_AT_REST else rest).add_child(rows[i])
	column.add_child(rest)
	toggle.pressed.connect(func() -> void:
		rest.visible = not rest.visible
		toggle.text = (Strings.t("All %d ▾") if rest.visible else Strings.t("All %d ▸")) % held)
	return {"decided_toggle": toggle, "decided_box": rest}


## The tile's head door: a ghost at the head's right end.
static func _head_door(column: VBoxContainer, text: String) -> Button:
	var door := PanelKit.button(text, PanelKit.Size.S, PanelKit.BTN_H_ROW)
	door.theme_type_variation = UiTheme.GHOST
	door.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	column.get_child(0).add_child(door)
	PanelKit.same_class([door], PanelKit.BTN_H_ROW)  # the class its own label needs
	return door
