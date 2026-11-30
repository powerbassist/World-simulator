extends SceneTree

## Headless test: godot --headless --script res://tests/test_dock_fit.gd
## Non-zero exit on any failure.
##
## The void pass's plate in the REAL game (#400 pass 2): test_workspace.gd holds the window
## manager's rule on fixtures; this holds it on the panels a player opens, whose own build is what
## broke it -- a floating window's height floor (Diplomacy 860) that kept the plate full height, a
## mid-term Agenda whose scroll was added to a floor that already held it (~300 px of blank), and
## a 440 px row measure in the 500 px Regions dock that put a sideways bar under the About rows.
## Swept in English at text 90 and 100, the two sizes offered (French is paused, the
## author, 2026-11-17).

const WindowManager = preload("res://src/ui/window_manager.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")

## What may sit between the last thing drawn and the plate's bottom: the panel's own bottom margin
## and a row's separation. The blank the review found was ~300 px.
const SLACK := 48.0
const GapBars = preload("res://src/ui/gap_bars.gd")
const WorldMonth = preload("res://src/sim/world_month.gd")

var _failures: Array[String] = []


func _initialize() -> void:
	await _sweep("en", 0.9)
	await _sweep("en", 1.0)
	UiTheme.set_text_scale(1.0)
	for failure in _failures:
		push_error("FAIL " + failure)
	print("test_dock_fit: %d failures" % _failures.size())
	quit(1 if not _failures.is_empty() else 0)


func _sweep(language: String, text_scale: float) -> void:
	UiTheme.set_text_scale(text_scale)
	var main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var windows = main._windows
	windows.size = Vector2(1920.0, 1080.0)
	var where := "%s at text %.0f" % [language, text_scale * 100.0]

	# Diplomacy with no nation picked: a few lines, so a short plate (the author's (d)).
	await _open(windows, "diplomacy")
	_check_hugs(windows, "diplomacy", where, true)

	var ns = main._state.player()
	# #405 pass 2 T7: the Folder first shown on a short page, so its fill is not decided by the picker.
	var first: String = main._hud.inbox.push("A first note", "One line.")
	main._events_panel.select("note:" + first)
	await _open(windows, "events")
	_check_hugs(windows, "events", where + ", a first note", true)
	main._hud.inbox.dismiss(first)
	# Rework 2 S3: the term's programme file on the Folder fills the dock (its picker list is the one
	# scroller) and leaves no blank under its last row.
	preload("res://src/ui/programme_file.gd").open(main)
	await _open(windows, "events")
	_check_hugs(windows, "events", where, false)
	var full: float = 1080.0 - WindowManager.DOCK_TOP - WindowManager.DOCK_BOTTOM
	if windows.dock().get_global_rect().size.y < full - 0.5:
		_fail("events (%s): the programme file docks %.0f px of %.0f -- its picker does not take the dock" % [where, windows.dock().get_global_rect().size.y, full])
	# #405 pass 2 T7: the picker stays in the Folder, hidden, under every other page -- a short note
	# page still hugs its content rather than stretching to the dock.
	var note: String = main._hud.inbox.push("A short note", "One line of news.")
	main._events_panel.select("note:" + note)
	await _open(windows, "events")
	_check_hugs(windows, "events", where + ", a note", true)
	main._hud.inbox.dismiss(note)

	# The Sectors overview hugs or fills, but never leaves a blank under its last row.
	await _open(windows, "companies")
	_check_hugs(windows, "companies", where, false)

	# Regions, the narrowest host a row has: About unfolded, then a city's card.
	var regions = main._region_panel
	regions._about_open = true
	regions.mark_dirty()
	await _open(windows, "region")
	_check_no_sideways_bar(windows, "region", where + ", About")
	_check_rows_share_a_width(windows.content("region"), where + ", Regions About")
	var region = main._loader.regions.get(ns.id, [])[0]
	var city = regions._largest_city(region.id)
	regions.open_city(String(city.id))
	await _frames(3)
	_check_no_sideways_bar(windows, "region", where + ", city card")

	# The Society record fills the dock: nothing sideways, no blank under its last row.
	await _open(windows, "society")
	_check_hugs(windows, "society", where, false)
	_check_no_sideways_bar(windows, "society", where)

	await _check_society_busy_month(main, where)

	# The Save/Load dialog (QA's real-window play, French at the former 130 %: "Supprimer" cut at the dialog's edge).
	windows.close_all()
	await _check_save_load_buttons_fit(main, where)

	main.queue_free()
	await process_frame


## Design's T1 on #487: the Society record never makes its tab scroll. The month's cause rows
## scroll inside their column, between the pinned head and the pinned total, and "What calms the
## street" stands whole at rest. At the 31-month frame, then with every source booked.
func _check_society_busy_month(main, where: String) -> void:
	var windows = main._windows
	var state = main._state
	for i in 31:
		state.month += 1
		if state.month > 12:
			state.month = 1
			state.year += 1
		WorldMonth.tick_month(state, main._loader)
	await _check_society(main, where + ", 31 months")
	var panel = main._polling_panel
	var splits: Dictionary = state.history[-1]["approval_causes_by_bloc"]
	for bloc in splits:
		for source in ["laws", "events", "acts", "campaign", "pledges", "programme", "government", "diplomacy",
				"firms", "energy", "investment", "projects", "region_funds", "referendum", "units"]:
			splits[bloc]["rows"]["direct:%s" % source] = 0.6
		for issue in ["growth", "jobs", "inflation", "health", "education", "defence", "pensions"]:
			splits[bloc]["rows"]["issue:%s" % issue] = 0.8
	panel.mark_dirty()
	await _check_society(main, where + ", a busy month")
	var list = panel._list
	if not list._scroll.get_v_scroll_bar().visible:
		_fail("society (%s, a busy month): premise: the list has more rows than room and no bar of its own" % where)
	# A door under the fold scrolls into view when the keyboard takes it.
	var last: Control = list._doors[-1]
	last.grab_focus()
	await _frames(2)
	var view: Rect2 = list._scroll.get_global_rect()
	if not view.grow(0.5).encloses(last.get_global_rect()):
		_fail("society (%s): the last door %s stays outside the list's view %s" % [where, last.get_global_rect(), view])
	# The month turning under the keyboard keeps the door, in view.
	var cause := String(last.get_meta("cause"))
	panel.mark_dirty()
	await _frames(3)
	var focus: Control = root.gui_get_focus_owner()
	if focus == null or String(focus.get_meta("cause", "")) != cause 			or not list._scroll.get_global_rect().grow(0.5).encloses(focus.get_global_rect()):
		_fail("society (%s): a repaint dropped the door, or left it out of view" % where)
	root.gui_release_focus()
	# And a player reading the list keeps the place.
	list._scroll.scroll_vertical = 30
	panel.mark_dirty()
	await _frames(3)
	if list._scroll.scroll_vertical != 30:
		_fail("society (%s): a repaint moved the list from 30 to %d px" % [where, list._scroll.scroll_vertical])
	# Another month starts at its head: its biggest causes.
	panel.pick_month(panel.picked() - 1)
	await _frames(3)
	if list._scroll.scroll_vertical != 0:
		_fail("society (%s): another month opens scrolled %d px down" % [where, list._scroll.scroll_vertical])


func _check_society(main, where: String) -> void:
	var windows = main._windows
	await _open(windows, "society")
	_check_hugs(windows, "society", where, false)
	_check_no_sideways_bar(windows, "society", where)
	var page = windows.frame("society")
	if page._scroll.get_v_scroll_bar().visible or GapBars.scrolls(page._scroll):
		_fail("society (%s): the tab scrolls" % where)
	var panel = main._polling_panel
	var view: Rect2 = page._scroll.get_global_rect()
	var books: Rect2 = panel._books.get_global_rect()
	if not view.grow(0.5).encloses(books) or books.size.y < panel._books.custom_minimum_size.y:
		_fail("society (%s): the street's verb %s is not whole in the page %s" % [where, books, view])
	# A scrolled row ends where the total does: the ring's room and the bar stand outside the column.
	var door_end: float = panel._list._doors[0].get_global_rect().end.x
	var total_end: float = panel._list._foot.get_global_rect().end.x
	if absf(door_end - total_end) > 0.5:
		_fail("society (%s): a door ends at %.0f, the total's column at %.0f" % [where, door_end, total_end])
	# The list takes the tab's free height first: it has a bar of its own only once the dock is full.
	var full: float = 1080.0 - WindowManager.DOCK_TOP - WindowManager.DOCK_BOTTOM
	var dock: float = windows.dock().get_global_rect().size.y
	if panel._list._scroll.get_v_scroll_bar().visible and dock < full - 1.0:
		_fail("society (%s): the list scrolls while the dock stands %.0f px of %.0f" % [where, dock, full])
	# The total stands under the last row it totals: no gap when the rows are short, no overlap when long.
	var list = panel._list
	var rows: float = list._rows.get_combined_minimum_size().y
	var shown: float = list._foot.get_global_rect().position.y - list._head.get_global_rect().end.y
	if shown > rows + 0.5:
		_fail("society (%s): %.0f px between the head and the total for %.0f px of rows" % [where, shown, rows])
	if not list._scroll.get_v_scroll_bar().visible and shown < rows - 0.5:
		_fail("society (%s): the rows are cut (%.0f of %.0f px) with no bar" % [where, shown, rows])


func _open(windows, id: String) -> void:
	windows.close_all()
	windows.open(id, true)
	await _frames(4)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


## The plate ends at its content: no vertical bar on a page that fits, and no more than SLACK
## between the last thing drawn and the plate's bottom. `short`: the content is known to be well
## under the dock, so the dock must not be full height.
func _check_hugs(windows, id: String, where: String, short: bool) -> void:
	var page = windows.frame(id)
	var scroll: ScrollContainer = page._scroll
	var dock: Rect2 = windows.dock().get_global_rect()
	var full: float = 1080.0 - WindowManager.DOCK_TOP - WindowManager.DOCK_BOTTOM
	if short and dock.size.y > full - 100.0:
		_fail("%s (%s): the dock is %.0f px of %.0f, the plate did not hug its content" % [id, where, dock.size.y, full])
	if dock.size.y < full - 0.5 and (scroll.get_v_scroll_bar().visible or GapBars.scrolls(scroll)):  # the bar may stand in the gap (T16)
		_fail("%s (%s): a hugging plate (%.0f px) scrolls its own content" % [id, where, dock.size.y])
	var bottom := scroll.get_global_rect().position.y
	for node in page._content.find_children("*", "Control", true, false):
		var control := node as Control
		if control.get_child_count() == 0 and control.is_visible_in_tree() and not control is ScrollBar:
			bottom = maxf(bottom, control.get_global_rect().end.y)
	var blank: float = scroll.get_global_rect().end.y - bottom
	if blank > SLACK:
		_fail("%s (%s): %.0f px of blank under the last line" % [id, where, blank])


## The row measure is never wider than its host: no sideways bar on the page or on a scroll in it.
func _check_no_sideways_bar(windows, id: String, where: String) -> void:
	var page = windows.frame(id)
	var scrolls: Array = [page._scroll]
	scrolls.append_array(page._content.find_children("*", "ScrollContainer", true, false))
	for scroll in scrolls:
		if (scroll as ScrollContainer).get_h_scroll_bar().visible:
			_fail("%s: a sideways scroll bar (content %.0f px in %.0f)" % [where,
				(scroll as ScrollContainer).get_child(0).get_combined_minimum_size().x, (scroll as ScrollContainer).size.x])
	var view: Rect2 = (page._scroll as Control).get_global_rect()
	var widest := 0.0
	for row in _rows(page._content):
		if (row as Control).is_visible_in_tree():
			widest = maxf(widest, (row as Control).get_global_rect().end.x - view.position.x)
	print("dock_fit: %s, rows reach %.0f px of a %.0f px page" % [where, widest, view.size.x])
	for row in _rows(page._content):
		if (row as Control).is_visible_in_tree() and (row as Control).get_global_rect().end.x > view.end.x + 0.5:
			_fail("%s: a row ends at x %.0f, past its page's %.0f" % [where, (row as Control).get_global_rect().end.x, view.end.x])


## T5: the caption-and-value rows of one stack share one width, so their values line up.
func _check_rows_share_a_width(content: Control, where: String) -> void:
	var by_stack := {}
	for row in _rows(content):
		if not (row as Control).is_visible_in_tree():
			continue
		var stack: Node = (row as Node).get_parent()
		if not by_stack.has(stack):
			by_stack[stack] = []
		by_stack[stack].append((row as Control).size.x)
	var checked := 0
	for stack in by_stack:
		var widths: Array = by_stack[stack]
		if widths.size() < 2:
			continue
		checked += 1
		if widths.max() - widths.min() > 0.5:
			_fail("%s: the rows of one stack are %s px wide, their values do not line up" % [where, widths])
	if checked == 0:
		_fail("%s: premise, no stack of two rows to compare" % where)


## Every button of the dialog, a saved game's Load and Delete included, inside the dialog and inside
## the list's view; every save's name whole and as typed (never looked up in the tables: "quicksave"
## would show "sauvegarde rapide" in French); the dialog on the screen. Real saves, so real date stamps (#402 pass 2).
func _check_save_load_buttons_fit(main, where: String) -> void:
	var names: Array[String] = ["quicksave", "a".repeat(64)]
	for i in 8:
		names.append("sauvegarde rapide du mandat %d" % i)
	for slot in names:
		main._on_save_requested(slot)
	var panel = main._save_load_panel
	panel.mark_dirty()
	panel.show()
	await _frames(4)
	var box: Rect2 = (panel as Control).get_global_rect()
	if box.position.x < -0.5 or box.end.x > 1920.5:
		_fail("Save/Load (%s): the dialog spans x %.0f-%.0f, off the 1920 px screen" % [where, box.position.x, box.end.x])
	var list_scroll := panel._slot_list.get_parent() as ScrollContainer
	if not list_scroll.get_v_scroll_bar().visible:
		_fail("Save/Load (%s): premise, ten saves show no scroll bar" % where)
	var shown := 0
	for label in (panel._slot_list as Node).find_children("*", "Label", true, false):
		var l := label as Label
		if not names.has(l.text) or not l.is_visible_in_tree():
			continue
		shown += 1
		var font := l.get_theme_font("font")
		var need: float = font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
		if l.size.x + 0.5 < need:
			_fail("Save/Load (%s): '%s' gets %.0f px of the %.0f it needs: cut" % [where, l.text.left(20), l.size.x, need])
		if l.can_auto_translate():
			_fail("Save/Load (%s): the save '%s' would show translated (its label looks it up in the tables)" % [where, l.text])
	if shown != names.size():
		_fail("Save/Load (%s): premise, %d of %d saves listed" % [where, shown, names.size()])
	var buttons: Array = (panel as Node).find_children("*", "Button", true, false)
	for button in buttons:
		var b := button as Button
		if not b.is_visible_in_tree():
			continue
		var rect := b.get_global_rect()
		var view := box
		if list_scroll.is_ancestor_of(b):
			view = list_scroll.get_global_rect()
			view.size.x -= list_scroll.get_v_scroll_bar().size.x
		if rect.end.x > view.end.x + 0.5 or rect.position.x < view.position.x - 0.5:
			_fail("Save/Load (%s): '%s' spans x %.0f-%.0f, outside its view's %.0f-%.0f" % [where, b.text,
				rect.position.x, rect.end.x, view.position.x, view.end.x])
	panel.close()


## A PanelKit.row: an HBox of a caption Label and a value Label.
func _rows(content: Control) -> Array:
	var out: Array = []
	for box in content.find_children("*", "HBoxContainer", true, false):
		if (box as Node).get_child_count() == 2 and (box as Node).get_child(0) is Label and (box as Node).get_child(1) is Label \
				and ((box as Node).get_child(0) as Label).theme_type_variation == UiTheme.CAPTION:
			out.append(box)
	return out


func _fail(message: String) -> void:
	_failures.append(message)
