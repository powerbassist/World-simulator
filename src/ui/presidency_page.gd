extends PanelContainer

## The Presidency page -- rework 2, slice 1 (presidency-page-brief.md, direction A, the
## author's "A, le mandat"), laid out as the author picked on 2026-11-29: one column, the
## chief's files as tiles (buttons C), the term on one axis (middle C3), three tiles under it
## (bottom A). It keeps the window id "overview" (the Q and O keys, country_box's Go and the
## stagings address it).
##
## FOUR PARTS, IN THIS ORDER. The lead is the chief's read; the middle is where the term stands,
## the slow things no other surface draws (overview_term.gd); under it the majority and the state
## (overview_under.gd); then who waits, what the country wants and what the player's decisions
## did (overview_bottom.gd). The page holds no decision of its own: every thing is a door to the
## tab that holds one ("no row without a door").
##
## ONE RANKING. The lead draws the month's STORED lines (set_read(), pushed by
## chief_mark_view.gd whenever the mark is named), never a second Priorities.rank(): the
## ranking's memory is the caller's, so a second call could disagree with the mark.
##
## Reads GameState and the loader and writes neither (engine-decision.md rule 2): a door asks
## through window_requested / go_requested, and main performs it.

## A door: main opens that window.
signal window_requested(window_id: String)
## The lead's tile `index` was pressed: the briefing's own Go table performs it.
signal go_requested(index: int)

const UiTheme = preload("res://src/ui/ui_theme.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")
const Icon = preload("res://src/ui/icon.gd")
const Grade = preload("res://src/ui/grade.gd")
const PriorityWords = preload("res://src/ui/priority_words.gd")
const OverviewTerm = preload("res://src/ui/overview_term.gd")
const OverviewUnder = preload("res://src/ui/overview_under.gd")
const OverviewBottom = preload("res://src/ui/overview_bottom.gd")
const PresidencyRows = preload("res://src/ui/presidency_rows.gd")
const MoodBadge = preload("res://src/ui/mood_badge.gd")

const FACE_PX := 64
## The lead's row of tiles holds at least this many places, so one tile never takes the width.
const TILE_SLOTS := 3
const HOURGLASS := "res://assets/icons/ui/hourglass.svg"
const FOLDER := "res://assets/icons/ui/folder.svg"

var _state
var _loader
var _dirty := true
var _read := {}
## The Folder's "To answer" count, asked when the lead is drawn (files_driver.gd sets it): one count, whether
## or not a month end has pushed a read yet (QA's TAKE 2 on #403, day 1).
var files_count := Callable()
## A re-rank queued for the frame's end (chief_mark_view.gd), run here first when a build comes before
## it: a build on the old read drew the lead the command had just made stale, then built again once the
## read landed (#401 pass 2, RECORD 11). Empty when none waits.
var _read_now := Callable()
## Builds since boot: a test counts them.
var builds := 0

var _lead_box: HBoxContainer
var _face: TextureRect
var _who: Label
var _said: Label
var _about: Label
var _rows_box: VBoxContainer
var _lead_rows: Array = []
var _files_tile: Control
var _term_box: VBoxContainer
var _approval_lane: Control
var _approval_figure: Label
var _vote_row: Control
var _axis: Control
var _goal_doors: Array = []
## S3 pass 2 T4: the programme lane a Go asked for ("" = the first, null = none): focused and scrolled to
## on the next build, since the build frees the doors the page had.
var _wanted_goal = null
var _under_box: HBoxContainer
var _majority_door: Button
var _bottom_box: HBoxContainer
var _open_box: VBoxContainer
var _open_rows: Array = []
var _open_door: Button
## Whether the first bottom tile shows every row, and whether its door takes the focus back after the build.
var _open_all := false
var _refocus_open := false
## Whether the decisions tile's older rows are unfolded: it stands across the builds, as the player left it.
var _decided_open := false
var _want_doors: Array = []
var _decided_toggle: Button
var _decided_box: VBoxContainer


func _ready() -> void:
	var root := PanelKit.padded(self, 16, 12)
	_build_lead(root)
	var inset := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		inset.add_theme_constant_override(side, PanelKit.TILE_PAD)
	root.add_child(inset)
	_term_box = VBoxContainer.new()
	_term_box.add_theme_constant_override("separation", 0)
	inset.add_child(_term_box)
	_under_box = HBoxContainer.new()
	_under_box.add_theme_constant_override("separation", 12)
	root.add_child(_under_box)
	_bottom_box = HBoxContainer.new()
	_bottom_box.add_theme_constant_override("separation", 12)
	root.add_child(_bottom_box)


func _build_lead(root: Control) -> void:
	_lead_box = HBoxContainer.new()
	_lead_box.add_theme_constant_override("separation", 16)
	root.add_child(_lead_box)
	_face = TextureRect.new()
	_face.custom_minimum_size = Vector2(FACE_PX, FACE_PX)
	_face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_face.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	Grade.apply(_face)
	_lead_box.add_child(_face)
	var said := VBoxContainer.new()
	said.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	said.add_theme_constant_override("separation", 6)
	_lead_box.add_child(said)
	_who = Label.new()
	_who.theme_type_variation = UiTheme.CAPTION
	said.add_child(_who)
	_said = Label.new()
	_said.theme_type_variation = UiTheme.LEAD
	_said.autowrap_mode = TextServer.AUTOWRAP_WORD
	said.add_child(_said)
	_about = Label.new()
	_about.theme_type_variation = UiTheme.CAPTION
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD
	said.add_child(_about)
	_rows_box = VBoxContainer.new()
	_rows_box.add_theme_constant_override("separation", 6)
	said.add_child(_rows_box)


func setup(state, loader) -> void:
	_state = state
	_loader = loader
	_dirty = true


func mark_dirty() -> void:
	_dirty = true


## A programme Go's landing (T4): the lane of `entry_id` ("" for the programme's first lane) takes the
## focus and is scrolled into view on the next build -- the page open is not the answer, the lane is.
func focus_goal(entry_id: String) -> void:
	_wanted_goal = entry_id
	_dirty = true


## The chief's read, from the month the briefing driver keeps: {lines, who, face, said}
## (chief_mark_view.gd). An empty read is a month not ranked yet.
func set_read(read: Dictionary) -> void:
	_read = read
	_read_now = Callable()
	_dirty = true


## A command swept the panels and the read is re-ranked at the frame's end; `rank` runs it now.
func await_read(rank: Callable) -> void:
	_read_now = rank


func _process(_delta: float) -> void:
	if not _dirty or not is_visible_in_tree() or _state == null or _state.player() == null:
		return
	if _read_now.is_valid():
		_read_now.call()  # lands through set_read, so the one build below draws the fresh lead
	_dirty = false
	builds += 1
	_refresh()


func _refresh() -> void:
	_fill_lead(_state.player())
	_fill_term()
	_clear(_under_box)
	_majority_door = OverviewUnder.fill(_under_box, _state, _loader, _open)["majority_door"]
	_fill_bottom()


func _open(window: String) -> void:
	window_requested.emit(window)


# --- 1. the lead -------------------------------------------------------------

func _fill_lead(ns) -> void:
	_face.texture = _read.get("face")
	_face.visible = _face.texture != null
	# His mood, which the retired plate wore (V5.3-0's emotion kit); a read with none keeps no old one.
	if not (_read.get("feel", {}) as Dictionary).is_empty():
		MoodBadge.wear(_face, _read["feel"])
	elif _face.has_node("MoodBadge"):
		_face.get_node("MoodBadge").free()
	_who.text = String(_read.get("who", ""))
	_said.text = String(_read.get("said", ""))
	_said.visible = not _said.text.is_empty()
	_about.text = String(_read.get("about", ""))
	_about.visible = not _about.text.is_empty()
	_clear(_rows_box)
	_lead_rows.clear()
	_files_tile = null
	var lines: Array = _read.get("lines", [])
	if not _read.has("lines"):
		PanelKit.line(_rows_box, tr("The chief reports at the month's end."))
	elif lines.is_empty():
		PanelKit.line(_rows_box, tr("Nothing presses this month."))
	# One count, the Folder's "To answer" (#403 pass 2 T11), asked at every build.
	var files: int = int(files_count.call()) if files_count.is_valid() else ns.event_queue.size()
	if not lines.is_empty() or files > 0:
		_fill_tiles(lines, files)
	PresidencyRows.also_due(_rows_box, _read.get("also", []), go_requested.emit)


## The lead's tiles: one per line of the chief's, then the files waiting in the Folder.
func _fill_tiles(lines: Array, files: int) -> void:
	# A plain Control, so no child's width pushes it: it reads the room the sheet gives. The row alone
	# cannot, being never narrower than the minimums _fit_feet puts in it.
	var room := Control.new()
	room.mouse_filter = Control.MOUSE_FILTER_PASS
	_rows_box.add_child(room)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.set_anchors_preset(Control.PRESET_TOP_WIDE)  # while empty: its bottom offset stays 0
	room.add_child(row)
	var opens: Array = []
	var feet: Array = []
	for i in lines.size():
		var line: Dictionary = lines[i]
		var tile := _lead_tile(row, PriorityWords.icon_path(String(line["kind"])), PriorityWords.title(line, _state, _loader))
		var tag := PriorityWords.deadline(line, _state)
		if bool(line.get("held", false)):
			# A held line says so in words, never by its colour alone (the briefing's rule).
			tag = tr("Waiting on you") if tag.is_empty() else tr("Waiting on you · %s") % tag
		if not tag.is_empty():
			var plate := PanelKit.chip(tile[1], tag, UiTheme.CHIP_WARN, HOURGLASS)
			plate.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			(plate.get_child(0).get_child(-1) as Label).autowrap_mode = TextServer.AUTOWRAP_OFF
		_foot_words(tile[1], PriorityWords.more(line))
		opens.append(_open_button(tile[1], func() -> void: go_requested.emit(i)))
		feet.append(tile[1])
		_lead_rows.append(tile[0])
	if files > 0:
		var tile := _lead_tile(row, FOLDER, tr_n("%d file to answer", "%d files to answer", files) % files)
		_foot_words(tile[1], tr("in the Folder"))
		opens.append(_open_button(tile[1], _open.bind("events")))
		feet.append(tile[1])
		_files_tile = tile[0]
	for _slot in range(row.get_child_count(), TILE_SLOTS):
		var empty := Control.new()
		empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(empty)
	PanelKit.same_class(opens, PanelKit.BTN_H_ROW)
	room.resized.connect(_fit_feet.bind(room, row, feet))
	row.minimum_size_changed.connect(func() -> void:
		room.custom_minimum_size.y = row.get_combined_minimum_size().y)


## Every foot keeps one line while the tiles fit the room side by side; else the buttons drop a line, so
## the page never runs wider than its sheet, nor taller than it must.
func _fit_feet(room: Control, row: HBoxContainer, feet: Array) -> void:
	for foot: HFlowContainer in feet:
		foot.custom_minimum_size.x = 0.0
	room.custom_minimum_size.x = row.get_combined_minimum_size().x  # wrapped: all the page asks for
	for foot: HFlowContainer in feet:
		var gap := foot.get_theme_constant("h_separation")
		var wide := -gap
		for child: Control in foot.get_children():
			wide += int(ceilf(child.get_combined_minimum_size().x)) + gap
		foot.custom_minimum_size.x = wide
	if row.get_combined_minimum_size().x > room.size.x:
		for foot: HFlowContainer in feet:
			foot.custom_minimum_size.x = 0.0


## A tile: its glyph and title, over a foot for the date and the one button. Returns [tile, foot].
func _lead_tile(parent: Control, glyph: String, title: String) -> Array:
	var tile := PanelKit.padded_tile()
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(tile)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	PanelKit.tile_body(tile).add_child(column)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(head)
	var icon := TextureRect.new()
	icon.texture = Icon.load_icon(glyph, UiTheme.TEXT_DIM, roundi(18 * UiTheme.text_scale()))
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	head.add_child(icon)
	var name := PanelKit.plain_line(head, title, PanelKit.Tone.PLAIN)
	name.theme_type_variation = ControlStyle.STRONG
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var foot := HFlowContainer.new()  # one line unless the row is too narrow (_fit_feet)
	foot.add_theme_constant_override("h_separation", 8)
	foot.add_theme_constant_override("v_separation", 8)
	column.add_child(foot)
	return [tile, foot]


func _foot_words(foot: Control, text: String) -> void:
	if text.is_empty():
		return
	var words := PanelKit.plain_line(foot, text)
	words.autowrap_mode = TextServer.AUTOWRAP_OFF
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _open_button(foot: Control, pressed: Callable) -> Button:
	var button := PanelKit.button(tr("Open"), PanelKit.Size.S, PanelKit.BTN_H_ROW)
	button.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	button.pressed.connect(pressed)
	foot.add_child(button)
	return button


# --- 2. the term -------------------------------------------------------------

func _fill_term() -> void:
	_clear(_term_box)
	var term := OverviewTerm.fill(_term_box, _state, _loader, _open)
	_approval_lane = term["approval"]
	_approval_figure = term["figure"]
	_vote_row = term["vote_row"]
	_axis = term["axis"]
	_goal_doors = term["doors"]
	PresidencyRows.land(_goal_doors, _wanted_goal)
	_wanted_goal = null


# --- 3. under the term, 4. the three tiles -----------------------------------

func _fill_bottom() -> void:
	_clear(_bottom_box)
	var bottom := OverviewBottom.fill(_bottom_box, _state, _loader, _read, _open_all, _unfold, _open)
	_open_box = bottom["open_box"]
	_open_rows = bottom["open_rows"]
	_open_door = bottom["open_door"]
	_want_doors = bottom["want_doors"]
	_decided_toggle = bottom["decided_toggle"]
	_decided_box = bottom["decided_box"]
	if _decided_open:
		_decided_toggle.pressed.emit()
	_decided_toggle.pressed.connect(func() -> void: _decided_open = _decided_box.visible)
	if _refocus_open and _open_door != null:
		_open_door.grab_focus()
	_refocus_open = false


func _unfold() -> void:
	_open_all = not _open_all
	_refocus_open = true
	_dirty = true


func _clear(box: Node) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
