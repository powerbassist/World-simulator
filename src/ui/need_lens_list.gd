extends RefCounted

## The need lens's list -- V5.4 A1: the Regions tab's body while a unit lens is the map's measure
## (need_lens.gd). Every region that holds the type, worst first, beside the tinted map: its figure,
## how far behind the nation it stands, and what the player can do about it. The list sorts; it never
## picks (the spec's section 3): the most behind region and a bigger one a little behind are both fair.
##   a marked region (the warning's band)  its glyph, and Build here (the register on that type);
##   a build under way                      the year it opens, in the place of Build here;
##   the open region                        Build here too, so a region the band left out can be built in.
## The cost is the register's to show, not the lens's.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const Units = preload("res://src/sim/units.gd")
const UK = preload("res://src/sim/units_constants.gd")
const NeedLens = preload("res://src/ui/need_lens.gd")
const Strings = preload("res://src/ui/strings.gd")
const Num = preload("res://src/ui/num.gd")

## px at text size 100 %: the figure, how far behind, the action.
const COLUMNS := [64.0, 76.0, 92.0]


## `on_pick` takes a region id (the row's name), `on_build` a type id and a region id (Build here).
## `refocus` is the region whose row takes the keyboard back after the rebuild.
static func build(body: Control, ns, loader, regions: Array, type_id: String, open_region: String,
		refocus: String, on_pick: Callable, on_build: Callable, warned := Callable(), on_leave := Callable()) -> void:
	var band := Units.band(ns, loader, type_id)
	var under_way := NeedLens.building(ns, type_id)
	var gap := NeedLens.gaps(ns, loader, type_id)
	var shown := Units.preview(ns, loader, type_id, {})
	PanelKit.plain_line(body, Strings.t("%s, in %s. The nation: %s.") % [
		NeedLens.label(loader, type_id), NeedLens.unit_text(loader, type_id), Num.f(Units.national_figure(ns, loader, type_id), 2)], PanelKit.Tone.PLAIN)
	PanelKit.plain_line(body, Strings.t("%s The %d furthest behind, each at least %s%% under the nation, are marked. Striped: a build is under way.") % [
		NeedLens.BEHIND.strip_edges(), UK.UNIT_REGION_WORST, Num.f(UK.UNIT_REGION_BAND * 100.0, 0)], PanelKit.Tone.DIM)
	body.add_child(_heads())
	for region in NeedLens.order(ns, loader, regions, type_id):
		var id := String(region.id)
		var opens: int = under_way.get(id, 0)
		body.add_child(_row(region, float(shown[id]), float(gap[id]), band.has(id), opens,
			loader, ns, type_id, id == open_region, refocus == id, on_pick, on_build))
		# The warning's other answer, beside Build here on the open row (the parent's ruling on #571):
		# only while its card is still waiting, so the button is never a dead control.
		if id == open_region and band.has(id) and opens == 0 and warned.is_valid() and bool(warned.call(type_id, id)) and on_leave.is_valid():
			body.add_child(_leave(type_id, id, on_leave))


static func _heads() -> HBoxContainer:
	var row := HBoxContainer.new()
	var name := _cell(Strings.t("Region"), UiTheme.MICRO, 0.0)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name)
	row.add_child(_cell(Strings.t("Figure"), UiTheme.MICRO, COLUMNS[0]))
	row.add_child(_cell(Strings.t("Behind"), UiTheme.MICRO, COLUMNS[1]))
	row.add_child(_cell("", UiTheme.MICRO, COLUMNS[2]))
	return row


static func _row(region, figure: float, gap: float, marked: bool, opens: int, loader, ns, type_id: String,
		is_open: bool, refocus: bool, on_pick: Callable, on_build: Callable) -> HBoxContainer:
	var id := String(region.id)
	var row := HBoxContainer.new()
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
	row.add_child(pick)
	row.add_child(_cell(Num.f(figure, 2), "", COLUMNS[0]))
	var behind := ""
	if gap > 0.0:
		behind = (NeedLens.BEHIND if marked else "") + Strings.t("%s%%") % Num.f(gap * 100.0, 0)
	row.add_child(_cell(behind, "", COLUMNS[1]))
	row.add_child(_action(opens, marked or is_open, Units.start_capacity(loader, ns.id, type_id, id) > 0.0 and on_build.is_valid(),
		on_build.bind(type_id, id)))
	return row


## "Leave it", the register bar's answer: nothing is spent and the region stays behind.
static func _leave(type_id: String, region_id: String, on_leave: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	var leave := PanelKit.sized(Button.new())
	leave.text = Strings.t("Leave it")
	leave.tooltip_text = Strings.t("Nothing is spent; the region stays behind.")
	leave.set_meta("lens_leave", true)
	leave.pressed.connect(on_leave.bind(type_id, region_id))
	row.add_child(leave)
	return row


## The last column: the opening year, or Build here, or nothing.
static func _action(opens: int, wanted: bool, can: bool, build: Callable) -> Control:
	if opens > 0:
		var year := _cell(Strings.t("Opens %d") % NeedLens.year_of(opens), "", COLUMNS[2])
		year.set_meta("lens_opens", true)
		return year
	var slot := HBoxContainer.new()
	slot.custom_minimum_size.x = COLUMNS[2] * UiTheme.text_scale()
	slot.alignment = BoxContainer.ALIGNMENT_END
	if wanted and can:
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
