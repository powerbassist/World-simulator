extends PanelContainer

## The save/load screen. A slot-name field and Save button, a list of existing
## slots each with a Load button, and a status line for the result.
##
## Doesn't touch SaveManager itself -- like every other panel it reads state
## and never writes it (docs/engine-decision.md Rule 2). Saving and loading
## are commands that go back to main.gd via signal, same shape
## Budget.commit()/FinancesPanel.committed uses; main.gd is the one place that
## owns both the GameState and the Clock, which loading has to replace/rewind
## together.
##
## Built in code, like every other panel here.
##
## Over a game with unsaved changes, Load asks first, the way pause_menu.gd's Quit does and by its dirty test.

signal save_requested(slot: String)
signal load_requested(slot: String)
## Emitted alongside hide(), the same shape nation_panel.gd and
## government_panel.gd already use. The main menu hosts this panel in a
## full-rect holder it has to hide too, and cannot see a plain hide().
signal closed

const PanelKit = preload("res://src/ui/panel_kit.gd")
const SaveManager = preload("res://src/core/save_manager.gd")
const DateText = preload("res://src/ui/date_text.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const PauseMenu = preload("res://src/ui/pause_menu.gd")

## A save name's widest, at text 100: SaveManager's 64 characters of ordinary letters fit.
const NAME_MAX_PX := 520.0

var _name_field: LineEdit
var _status: Label
var _slot_list: VBoxContainer
var _save_row: HBoxContainer
var _dirty := true
var _save_btn: Button
var _blocked := ""
## Whether the live game has unsaved changes (pause_menu.gd's watch() sets it). Unset on the main menu's copy:
## there is no game to lose.
var unsaved := Callable()
var _asking: Button  # the Load whose question is up
var _asking_slot := ""  # "" when no question is up
var _asked_at := 0
var _name_offered := ""  # the name the question put in the field, "" when it left the field alone
var _name_before := ""


func _ready() -> void:
	custom_minimum_size = Vector2(520, 420)
	visibility_changed.connect(_withdraw_the_question)

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_%s" % side, 16)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	margin.add_child(root)

	PanelKit.line(root, tr("SAVE / LOAD"), PanelKit.Tone.PLAIN)

	_save_row = HBoxContainer.new()
	_save_row.add_theme_constant_override("separation", 8)
	root.add_child(_save_row)

	_name_field = LineEdit.new()
	_name_field.placeholder_text = tr("save name")
	_name_field.text = tr("quicksave")
	_name_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_row.add_child(_name_field)

	_save_btn = Button.new()
	_save_btn.text = tr("Save")
	_save_btn.pressed.connect(_on_save_pressed)
	_save_row.add_child(_save_btn)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD
	root.add_child(_status)
	block_save(_blocked)

	PanelKit.line(root, tr("Saved games:"), PanelKit.Tone.PLAIN)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# No sideways scroll: the dialog widens to its widest saved game instead, a name up to NAME_MAX_PX
	# (QA's play, French at the former 130 %: with enough saves for the list's bar, "Supprimer" sat past the edge).
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	_slot_list = VBoxContainer.new()
	_slot_list.add_theme_constant_override("separation", 6)
	_slot_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_slot_list)

	root.add_child(_build_footer())


func _build_footer() -> Control:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END

	var close_btn := Button.new()
	close_btn.text = tr("Close")
	close_btn.pressed.connect(close)
	row.add_child(close_btn)

	return row


## The one close path. Escape and the S toggle in main.gd come through here
## too, so every way of putting this panel away emits `closed` -- the signal
## the pause-menu restore hangs off. A close that bypasses it (a bare
## visible=false) leaves a pause menu hidden behind nothing.
func close() -> void:
	hide()
	closed.emit()


## Load-only mode, for the main menu: there is no game in progress to save, so
## the save row would be a control that cannot work rather than one that is
## merely disabled.
func hide_save_row() -> void:
	_save_row.hide()


func _process(_delta: float) -> void:
	if not _dirty or not visible:
		return
	_dirty = false
	_refresh_slot_list()


func mark_dirty() -> void:
	_dirty = true


## Called by main.gd after a save/load attempt, so the panel reports the
## outcome without deciding for itself whether one succeeded.
func report(message: String) -> void:
	_withdraw_the_question()
	_status.text = message
	_dirty = true


func _refresh_slot_list() -> void:
	_withdraw_the_question()  # its button goes with the old rows
	for child in _slot_list.get_children():
		child.queue_free()

	var slots := SaveManager.list_slots()
	if slots.is_empty():
		PanelKit.line(_slot_list, tr("No saved games yet."), PanelKit.Tone.PLAIN)
		return

	for slot in slots:
		_slot_list.add_child(_build_slot_row(slot))


func _build_slot_row(slot: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)

	var name_label := Label.new()
	name_label.text = slot
	# The player's own words, never looked up in the tables ("quicksave" stays "quicksave" in French).
	name_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Shown whole up to NAME_MAX_PX (SaveManager caps a name at 64 characters, which fits); past it, of
	# the widest letters only, it trims and the hover has it whole (#402 pass 2, chief_mark's _fit).
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.tooltip_text = slot
	name_label.mouse_filter = Control.MOUSE_FILTER_PASS
	name_label.ready.connect(_fit_name.bind(name_label))
	row.add_child(name_label)

	# B16: a slot list without dates cannot tell quicksave from quicksave -- the
	# newest-first order is the only ordering the player is shown and nothing
	# explains it. An unreadable stamp prints the missing-figure em dash rather
	# than a confident zero-time (V1.6d's rule).
	var stamp := Label.new()
	var mtime: int = SaveManager.slot_mtime(slot)
	if mtime <= 0:
		stamp.text = "--"
	else:
		# Local time (QA #48: UTC read two hours early in Paris). Today's bias, so
		# a save from the other side of a summer-time change reads an hour off --
		# the OS gives the current offset, not the one the file was written under.
		stamp.text = DateText.local_stamp(mtime, int(Time.get_time_zone_from_system()["bias"]))
	row.add_child(stamp)

	# The class of its longer label, "Load without saving": relabelled in place, the dialog must not widen.
	var load_btn := PanelKit.button(tr("Load"), PanelKit.Size.L, PanelKit.BTN_H_ROW)
	load_btn.pressed.connect(_on_load_pressed.bind(load_btn, slot))
	row.add_child(load_btn)

	row.add_child(_build_delete_button(slot))

	return row


## The first press on an unsaved game asks, on the button and in the status line; the second loads.
func _on_load_pressed(button: Button, slot: String) -> void:
	if _asking == button and Time.get_ticks_msec() - _asked_at < PauseMenu.ANSWER_AFTER_MSEC:
		return
	if _asking == button or not unsaved.is_valid() or not unsaved.call():
		load_requested.emit(slot)
		return
	_withdraw_the_question()
	_asking = button
	_asking_slot = slot
	_asked_at = Time.get_ticks_msec()
	button.text = tr("Load without saving")
	_status.text = tr("This game has unsaved changes.")
	# WarnText is smaller than the line it replaces: hold the height so the list does not hop. From the font,
	# not size.y, which is unsettled on a panel just shown.
	_status.custom_minimum_size.y = _status.get_theme_font("font").get_height(_status.get_theme_font_size("font_size"))
	_status.theme_type_variation = UiTheme.WARN_TEXT
	# The field defaults to "quicksave", the likeliest save to load: offer another name, or the first Save
	# from the question writes nothing.
	if _names_the_asked_save(_name_field.text.strip_edges()):
		_name_before = _name_field.text
		_name_offered = _free_name(slot)
		_name_field.text = _name_offered
	# The keyboard goes to saving first, to the name and not to Save: a second Enter on a focused Save would
	# write over whatever the name field names, and nothing asks about that.
	_name_field.grab_focus()
	_name_field.select_all()


## Without case: Windows keeps "Quicksave" and "quicksave" in one file.
func _names_the_asked_save(slot: String) -> bool:
	return not _asking_slot.is_empty() and slot.nocasecmp_to(_asking_slot) == 0


## `taken` numbered until no save has the name, inside SaveManager's 64 characters.
func _free_name(taken: String) -> String:
	var names := SaveManager.list_slots().map(func(s: String) -> String: return s.to_lower())
	var n := 2
	var candidate := taken.left(62) + " 2"
	while names.has(candidate.to_lower()):
		n += 1
		var tail := " %d" % n
		candidate = taken.left(64 - tail.length()) + tail
	return candidate


func _withdraw_the_question() -> void:
	if _asking_slot.is_empty():
		return
	if not _name_offered.is_empty() and _name_field.text == _name_offered:
		_name_field.text = _name_before
	_name_offered = ""
	if is_instance_valid(_asking):
		_asking.text = tr("Load")
	_asking = null
	_asking_slot = ""
	_status.theme_type_variation = &""
	_status.custom_minimum_size.y = 0.0
	_status.text = _blocked


## A name's width is its text's up to the cap, read once its theme (and the text size) applies.
func _fit_name(label: Label) -> void:
	var font := label.get_theme_font("font")
	var px := label.get_theme_font_size("font_size")
	var want: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x if font != null else 0.0
	label.custom_minimum_size.x = minf(ceilf(want), NAME_MAX_PX * UiTheme.text_scale())


## Deleting is destructive and this game has no undo, no trash and no second
## copy -- so the first click only ARMS: the button re-labels "Delete?" and the
## second click, and only the second, removes the file. Any list rebuild builds
## a fresh button, which is the disarm -- a click anywhere else in the panel
## (a save, a load) puts the guard back up.
func _build_delete_button(slot: String) -> Button:
	var del_btn := Button.new()
	del_btn.text = tr("Delete")
	del_btn.set_meta("armed", false)
	del_btn.pressed.connect(func():
		if not bool(del_btn.get_meta("armed")):
			del_btn.set_meta("armed", true)
			del_btn.text = tr("Delete?")
			return
		_withdraw_the_question()
		if SaveManager.delete_slot(slot):
			_status.text = tr("deleted '%s'") % slot
		else:
			_status.text = tr("could not delete '%s'") % slot
		_dirty = true
	)
	return del_btn


## V5.2b: why saving is refused right now, "" when it is not. An open audience's
## session is never saved (spec C11), so a save made mid-audience would load as a
## no-show priced as a decline -- and a save and a load must never cost the player
## (the parent's call, 2026-10-24). The audience's wiring sets and clears it.
func block_save(reason: String) -> void:
	_withdraw_the_question()  # it shares the status line: no armed button without its words
	# Said on the panel, not only on the hover: a dimmed Save alone does not say why.
	if _status != null and (reason != "" or _status.text == _blocked):
		_status.text = reason
	_blocked = reason
	if _save_btn != null:
		_save_btn.disabled = reason != ""
		_save_btn.tooltip_text = reason


func save_blocked() -> String:
	return _blocked


func _on_save_pressed() -> void:
	if _blocked != "":
		_status.text = _blocked
		return
	var slot := _name_field.text.strip_edges()
	if slot.is_empty():
		_status.text = tr("enter a save name first")
		return
	# Refused here rather than only inside SaveManager so the player learns at
	# the field; the manager refuses again as the boundary (delete trusts it).
	if not SaveManager.valid_slot_name(slot):
		_status.text = tr("a save name is one line of text -- no slashes or dots")
		return
	if _names_the_asked_save(slot):
		_status.text = tr("that is the save you are loading -- type another name")
		return
	_name_offered = ""  # saved under it: it stays in the field
	save_requested.emit(slot)
