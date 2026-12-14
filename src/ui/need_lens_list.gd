extends RefCounted

## The need lens's list -- V5.4 A1: the Regions tab's body while a unit lens is the map's measure
## (need_lens.gd). Every region that holds the type, worst first, beside the tinted map: its figure,
## how far behind the nation it stands, and what the player can do about it. The list sorts; it never
## picks (the spec's section 3): the most behind region and a bigger one a little behind are both fair.
##   a marked region (the warning's band)  its glyph, and Build here (the build sheet on that type);
##   a build under way                      the year it opens, in the place of Build here;
##   the open region                        Build here too, so a region the band left out can be built in.
## The cost is the build sheet's to show, not the lens's.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const UK = preload("res://src/sim/units_constants.gd")
const NeedLens = preload("res://src/ui/need_lens.gd")
const Strings = preload("res://src/ui/strings.gd")
const Num = preload("res://src/ui/num.gd")

## px at text size 100 %: the figure, how far behind, the action. The action holds two buttons on a warned open row
## (Build here and Leave it), so every row reserves that width and no row moves when one is opened or answered; the
## figures' columns are only as wide as "4.82" and "▲ 15%" need, the name takes what is left.
const COLUMNS := [38.0, 46.0, 166.0]
## Between a row's cells: tighter than a box's own, the name's width being what it costs.
const CELL_GAP := 4


## `lens` is NeedLens.read's one pass. `on_pick` takes a region id (the row's name), `on_build` a type id and
## a region id (Build here). `refocus` is the region whose row takes the keyboard back after the rebuild.
static func build(body: Control, loader, regions: Array, lens: Dictionary, type_id: String, open_region: String,
		refocus: String, on_pick: Callable, on_build: Callable, warned := Callable(), on_leave := Callable()) -> void:
	PanelKit.plain_line(body, Strings.t("%s, in %s. The nation: %s.") % [
		NeedLens.label(loader, type_id), NeedLens.unit_text(loader, type_id), Num.f(float(lens["national"]), 2)], PanelKit.Tone.PLAIN)
	PanelKit.plain_line(body, Strings.t("%s The %d furthest behind, each at least %s%% under the nation, are marked. Striped: a build is under way.") % [
		NeedLens.BEHIND.strip_edges(), UK.UNIT_REGION_WORST, Num.f(UK.UNIT_REGION_BAND * 100.0, 0)], PanelKit.Tone.DIM)
	var rows: Array = (lens["rows"] as Array).duplicate()
	# The open region stays in the list even when it holds none of this type (a click on the map): a row with
	# no figure, so the selection is never a ring on the map with no row to match.
	if open_region != "" and not (lens["by_id"] as Dictionary).has(open_region):
		for region in regions:
			if String(region.id) == open_region:
				rows.append({"id": open_region, "region": region, "marked": false, "opens": -1})
	if rows.is_empty():
		PanelKit.plain_line(body, Strings.t("No region holds this."), PanelKit.Tone.DIM)
		return
	body.add_child(_heads())
	for row: Dictionary in rows:
		var id := String(row["id"])
		var line := _row(row, loader, type_id, id == open_region, refocus == id, on_pick, on_build)
		body.add_child(line)
		# The warning's other answer, beside Build here on the open row (the parent's ruling on #571):
		# only while its card is still waiting, so the button is never a dead control.
		if id == open_region and bool(row["marked"]) and int(row["opens"]) < 0 and on_leave.is_valid() \
				and warned.is_valid() and bool(warned.call(type_id, id)):
			line.get_child(line.get_child_count() - 1).add_child(_leave(type_id, id, on_leave))


static func _heads() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", CELL_GAP)
	var name := _cell(Strings.t("Region"), UiTheme.MICRO, 0.0)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name)
	row.add_child(_cell(Strings.t("Figure"), UiTheme.MICRO, COLUMNS[0]))
	row.add_child(_cell(Strings.t("Behind"), UiTheme.MICRO, COLUMNS[1]))
	row.add_child(_cell("", UiTheme.MICRO, COLUMNS[2]))
	return row


static func _row(row: Dictionary, loader, type_id: String, is_open: bool, refocus: bool, on_pick: Callable,
		on_build: Callable) -> HBoxContainer:
	var region = row["region"]
	var id := String(row["id"])
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", CELL_GAP)
	var pick := Button.new()
	pick.text = String(region.region_name)
	pick.theme_type_variation = UiTheme.SUBROW_BUTTON
	pick.alignment = HORIZONTAL_ALIGNMENT_LEFT
	pick.toggle_mode = true
	pick.button_pressed = is_open
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.clip_text = true
	pick.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	pick.tooltip_text = pick.text
	pick.set_meta("lens_region", id)
	pick.pressed.connect(on_pick.bind(id))
	if refocus:
		pick.call_deferred("grab_focus")
	line.add_child(pick)
	var held: bool = row.has("figure")
	line.add_child(_cell(Num.f(float(row["figure"]), 2) if held else "", "", COLUMNS[0]))
	var behind := ""
	if held and float(row["gap"]) > 0.0:
		behind = (NeedLens.BEHIND if bool(row["marked"]) else "") + Strings.t("%s%%") % Num.f(float(row["gap"]) * 100.0, 0)
	line.add_child(_cell(behind, "", COLUMNS[1]))
	line.add_child(_action(int(row["opens"]), (bool(row["marked"]) or is_open) and held and on_build.is_valid(), on_build.bind(type_id, id)))
	return line


## "Leave it", the register bar's answer: nothing is spent and the region stays behind.
static func _leave(type_id: String, region_id: String, on_leave: Callable) -> Button:
	var leave := PanelKit.sized(Button.new())
	leave.text = Strings.t("Leave it")
	leave.tooltip_text = Strings.t("Nothing is spent; the region stays behind.")
	leave.set_meta("lens_leave", true)
	leave.pressed.connect(on_leave.bind(type_id, region_id))
	return leave


## The last column: the opening year, or Build here, or nothing.
static func _action(opens: int, wanted: bool, build: Callable) -> Control:
	if opens >= 0:
		var year := _cell(Strings.t("Opens %d") % NeedLens.opens_year(opens), "", COLUMNS[2])
		year.set_meta("lens_opens", true)
		return year
	var slot := HBoxContainer.new()
	slot.add_theme_constant_override("separation", CELL_GAP)
	slot.custom_minimum_size.x = COLUMNS[2] * UiTheme.text_scale()
	slot.alignment = BoxContainer.ALIGNMENT_END
	if wanted:
		var door := PanelKit.sized(Button.new())
		door.text = Strings.t("Build here")
		door.set_meta("lens_build", true)
		door.pressed.connect(build)
		slot.add_child(door)
	return slot


static func _cell(text: String, variation: String, width: float) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = variation
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if width > 0.0 else HORIZONTAL_ALIGNMENT_LEFT
	label.custom_minimum_size.x = width * UiTheme.text_scale()
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return label
