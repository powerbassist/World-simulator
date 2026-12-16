extends SceneTree

const SaveManager = preload("res://src/core/save_manager.gd")

## Headless test: godot --headless --script res://tests/test_shell.gd
## Non-zero exit on any failure.
##
## U2's test_dashboard.gd, rewritten for U5a's shell. The intent is unchanged
## and is the reason this file kept the old one's checks rather than starting
## over: **every surface the player needs is reachable, and the always-visible
## figures move on their own.** Only the mechanism changed -- a tab rail became
## a bottom bar and a set of floating windows.
##
## What is new here is the thing the rail made impossible and so never needed
## testing: the map is now permanently underneath everything, and a HUD that
## swallows input would leave the player unable to click a country. That is
## checked directly, because it fails silently -- the map simply stops
## responding and nothing errors.
##
## Driven a frame at a time because a Control outside the scene tree has not run
## _ready() -- see docs/engine-decision.md.

const Pending = preload("res://src/ui/pending.gd")
const Budget = preload("res://src/sim/budget.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")

var _failures: Array[String] = []
var _main
var _frame := 0
var _phase := "run"
var _shut_frames := 0
var _slicing_frames := 0

## Real frames the engine runs over the month's sweep before the closed-window
## read: every panel's own _process has had its turns by then.
const ControlStyle = preload("res://src/ui/control_style.gd")
const SHUT_FRAMES := 3
## The sliced month's frames before the check gives up on it.
const SLICING_FRAMES_MAX := 3000


func _init() -> void:
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 2:
		return false  # let the scene's _ready() run

	if _phase == "run":
		_run()
		if not _failures.is_empty() or not _begin_a_month_with_every_window_shut():
			_finish()
			return false
		_phase = "slicing"
		return false
	if _phase == "slicing":
		# The month runs across these frames, a unit budget at a time, with the
		# windows disabled; it ends with them re-enabled and the month's sweep.
		_slicing_frames += 1
		if _main._month_runner.running():
			if _slicing_frames > SLICING_FRAMES_MAX:
				_fail("the real-time month was still closing after %d frames" % SLICING_FRAMES_MAX)
				_finish()
			return false
		_phase = "shut"
		return false
	_shut_frames += 1
	if _shut_frames < SHUT_FRAMES:
		return false
	_check_the_month_left_every_closed_panel_dirty()
	_finish()
	return false


func _run() -> void:
	# `get()` rather than `_main._state`, because a main.gd that fails to PARSE
	# instantiates as a bare Control -- and reading a property off one raises a
	# script error that this suite went on to report as "all checks passed".
	# Found by breaking main.gd while writing V2.1c, which is also why
	# tools/run_tests.sh now fails the run on a SCRIPT ERROR.
	if _main.get("_state") == null:
		_fail("main scene did not build a GameState")
		return
	for name in ["_windows", "_hud", "_top_bar", "_map_view"]:
		if _main.get(name) == null:
			_fail("main scene did not build %s" % name)
	if _failures.size() > 0:
		return

	_check_no_blocking_holder_at_start()
	_check_leaving_an_unsaved_game_asks()
	_check_loading_over_an_unsaved_game_asks()
	_check_the_pause_menu_still_opens_and_closes()
	_check_map_is_the_background()
	_check_hud_lets_the_map_through()
	_check_the_header_has_a_cross_and_no_breadcrumb()
	_check_the_requests_mark_is_a_ghost_with_a_count()
	_check_title_bar_walks_the_history()
	_check_the_sidebar_returns_to_economy()
	_check_chrome_is_inert_under_a_scene()
	_check_no_dev_preload()
	_check_every_panel_registered_and_reachable()
	_check_panel_content()
	_check_sidebar_routes_to_every_domain()
	_check_sidebar_divides_with_a_line()
	_check_keyboard_still_reaches_every_panel()
	_check_sidebar_marks_the_open_domain()
	_check_sidebar_marks_what_awaits()
	_check_headline_figures_move_with_nothing_open()
	_check_save_dialog_traps_hotkeys()
	_check_term_card_refresh()
	_check_a_closed_window_costs_nothing()
	_check_a_tax_commit_reaches_the_budget_forecast()
	_check_any_command_reaches_the_budget_forecast()


## A modal's holder is a full-rect CenterContainer, and a Container defaults to
## MOUSE_FILTER_PASS -- solid enough to take every click on the screen while the
## panel inside it is invisible. This used to name the pause menu alone, which
## is why V2.9 could make the election panel blocking too and ship a game where
## nothing was clickable after the first frame: the panel was hidden, its holder
## was not, and the check only ever looked at the other one.
##
## So it is asked as the player asks it -- point at the screen, see what the
## click reaches -- rather than by naming holders. A modal nobody opened must
## never be the answer, whichever modal it is.
func _check_no_blocking_holder_at_start() -> void:
	if _main._pause_menu == null:
		_fail("main scene did not build a pause menu")
		return
	if _main._pause_menu.get_parent().visible:
		_fail("the pause menu holder is visible at start, blocking the whole screen")

	# Fractions of whatever the viewport is, not shipped pixel positions: a
	# headless run reports 1920x1920 where the window ships 1920x1080, so a
	# point picked to land on the bottom bar would not. The claim being made is
	# aspect-independent -- a holder that covers the screen covers all four --
	# and that is the whole of what this check asserts.
	var viewport: Viewport = _main.get_viewport()
	var size: Vector2 = viewport.get_visible_rect().size
	var reachable: Array = [_main._map_view, _main._windows, _main._hud, _main._top_bar]
	for fraction in [Vector2(0.5, 0.5), Vector2(0.2, 0.3), Vector2(0.8, 0.7), Vector2(0.5, 0.9)]:
		var point := Vector2(size.x * fraction.x, size.y * fraction.y)
		var motion := InputEventMouseMotion.new()
		motion.position = point
		motion.global_position = point
		viewport.push_input(motion, true)

		var hit: Control = viewport.gui_get_hovered_control()
		if hit == null:
			continue  # nothing solid there: the click falls through to the map
		var ok := false
		for surface in reachable:
			if surface != null and (hit == surface or surface.is_ancestor_of(hit)):
				ok = true
				break
		if not ok:
			_fail("a click at %s lands on %s (%s), which is neither the map, a window, nor the HUD"
				% [str(point), hit.name, hit.get_class()])


## The other direction of the same rule, and the reason `_set_pause_menu_visible()`
## may set the panel alone: a holder that never comes UP is a pause menu that
## cannot be opened, which a start-state check cannot tell apart from a holder
## that is correctly down. Asserted as a mutation -- open, look, close, look.
func _check_the_pause_menu_still_opens_and_closes() -> void:
	var holder: Control = _main._pause_menu.get_parent()
	_main._open_pause_menu()
	if not holder.visible:
		_fail("the pause menu holder stays hidden when the menu opens, so nothing blocks the map behind it")
	if not _main._pause_menu.visible:
		_fail("the pause menu panel stays hidden when the menu opens")

	_main._close_pause_menu()
	if holder.visible:
		_fail("the pause menu holder stays visible after closing, blocking the whole screen")
	if _main._pause_menu.visible:
		_fail("the pause menu panel stays visible after closing")


## U5a's structural claim in one assertion: the map is not in a tab, it is the
## thing everything else is drawn on.
func _check_map_is_the_background() -> void:
	if _main._map_view.get_parent() != _main:
		_fail("the map is not a direct child of the game scene, so it is not the background")
		return

	var map_index: int = _main._map_view.get_index()
	for other in [_main._windows, _main._hud]:
		if other.get_index() < map_index:
			_fail("%s draws behind the map" % other)

	# Windows under the furniture: a panel dragged to the bottom of the screen
	# must not cover the clock or the portrait.
	if _main._windows.get_index() > _main._hud.get_index():
		_fail("floating windows draw over the HUD furniture")


## The author, 2026-11-29: no breadcrumb anywhere (the domain's title and the picked tab say where the
## player is), and "Back to the map" is a cross, its words in the tooltip.
func _check_the_header_has_a_cross_and_no_breadcrumb() -> void:
	_main._windows.open("finances")
	var nation: String = _main._loader.nations[_main._state.player_nation_id].nation_name
	for label in _main.find_children("*", "Label", true, false):
		var said: String = (label as Label).text
		if (label as Label).is_visible_in_tree() and said.contains(" › ") and said.contains(nation):
			_fail("a breadcrumb still shows: '%s'" % said)
	var header: Control = _main._windows.dock().get_child(0)
	var cross := header.find_child("BackToMap", true, false) as Button
	if cross == null:
		_fail("the workspace header has no cross")
		_main._windows.close_all()
		return
	if cross.text != "" or cross.icon == null:
		_fail("the way out is not a bare icon (text '%s')" % cross.text)
	if cross.tooltip_text != _main.tr("Back to the map"):
		_fail("the cross's tooltip reads '%s'" % cross.tooltip_text)
	if cross.accessibility_name != cross.tooltip_text:
		_fail("a screen reader is given no name for the cross ('%s')" % cross.accessibility_name)
	if cross.focus_mode != Control.FOCUS_NONE:
		_fail("the cross takes the focus, so it would take Space, the pause key")
	cross.pressed.emit()
	if not _main._windows.open_ids().is_empty():
		_fail("the cross left %s open" % str(_main._windows.open_ids()))


## The requests mark is a ghost verb with its count in the amber pill (the Overview's buttons C).
func _check_the_requests_mark_is_a_ghost_with_a_count() -> void:
	var bar = _main._hud.title_bar
	bar.set_requests(3)
	if bar._requests.theme_type_variation != UiTheme.GHOST or bar._requests.text != _main.tr("Requests"):
		_fail("the requests mark is '%s' in '%s'" % [bar._requests.text, bar._requests.theme_type_variation])
	if bar._requests_count.theme_type_variation != UiTheme.COUNT_PILL or bar._requests_count.text != "3" or not bar._requests_count.is_visible_in_tree():
		_fail("the requests count is not 3 in the count pill ('%s')" % bar._requests_count.text)
	if bar._requests.accessibility_name != bar.tr_n("%d request waiting", "%d requests waiting", 3) % 3:
		_fail("a screen reader hears '%s', without the count" % bar._requests.accessibility_name)
	var pressed := [0]
	var heard := func(): pressed[0] += 1
	bar.requests_pressed.connect(heard)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = false
	bar._requests_count.size = Vector2(24, 20)  # not sorted yet in this frame
	click.position = Vector2(2, 2)
	bar._requests_count.gui_input.emit(click)
	if pressed[0] != 1:
		_fail("a click on the count does not open the oldest request")
	click.position = Vector2(-40, 2)
	bar._requests_count.gui_input.emit(click)
	if pressed[0] != 1:
		_fail("a release dragged off the count still opens a request")
	bar.requests_pressed.disconnect(heard)
	if bar._requests_count.mouse_default_cursor_shape != Control.CURSOR_POINTING_HAND:
		_fail("the count pill gives no pointer, so nothing says it can be clicked")
	var rest: Color = bar._requests_count.self_modulate
	bar._requests_count.mouse_entered.emit()
	if bar._requests_count.self_modulate == rest:
		_fail("the count pill does not light up under the pointer")
	bar._requests_count.mouse_exited.emit()
	if bar._requests_count.self_modulate != rest:
		_fail("the count pill stays lit after the pointer left")
	bar.set_requests(0)
	if bar._requests.is_visible_in_tree() or bar._requests_count.is_visible_in_tree() or bar.requests_text() != "":
		_fail("with nothing waiting the mark still shows")


## Back and forward are the title bar's, and they walk the window manager's path.
func _check_title_bar_walks_the_history() -> void:
	var bar = _main._hud.title_bar
	_main._windows.open("finances")
	_main._windows.open("economy")
	if not bar._back.visible or bar._back.disabled:
		_fail("with a step behind, the title bar's back is not live")
	bar.back_requested.emit()
	if not _main._windows.is_open("finances"):
		_fail("the title bar's back did not return to the budget (open: %s)" % str(_main._windows.open_ids()))
	if bar._forward.disabled:
		_fail("after a step back, forward is not live")
	bar.forward_requested.emit()
	if not _main._windows.is_open("economy"):
		_fail("the title bar's forward did not return to the economy (open: %s)" % str(_main._windows.open_ids()))
	_main._windows.close_all()


## F11 (QA's play of #577, real window): Enter on a button of Economy opens another screen, then the sidebar's "Economy" is
## clicked and must bring Economy back -- from the filled button and from a door.
func _check_the_sidebar_returns_to_economy() -> void:
	var windows = _main._windows
	var viewport: Viewport = _main.get_viewport()
	var panel = _main._economy_panel
	for look in [UiTheme.PRIMARY, ControlStyle.DOOR]:
		windows.open("economy")
		panel.find_child("Charts", true, false)._process(0.0)
		panel._refresh()
		# The filled button stands in the workspace's header (R2), the doors in the page.
		var from: Node = windows.dock().get_child(0) if look == UiTheme.PRIMARY else panel
		var buttons: Array = from.find_children("*", "Button", true, false).filter(
			func(b: Node) -> bool: return not b.is_queued_for_deletion() and b.theme_type_variation == look)
		if buttons.is_empty():
			_fail("Economy shows no %s button" % look)
			continue
		buttons[0].grab_focus()
		for down in [true, false]:
			var key := InputEventKey.new()
			key.keycode = KEY_ENTER
			key.physical_keycode = KEY_ENTER
			key.pressed = down
			viewport.push_input(key)
		if windows.is_open("economy"):
			_fail("Enter on the %s button left Economy open" % look)
		var entry: Button = _main._hud.sidebar._entries["economy"]
		var at := entry.get_global_rect().get_center()
		var motion := InputEventMouseMotion.new()
		motion.position = at
		viewport.push_input(motion, true)
		for down in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = at
			click.pressed = down
			viewport.push_input(click, true)
		if not windows.is_open("economy"):
			_fail("after Enter on the %s button the sidebar's Economy is dead (open: %s, hovered: %s)"
				% [look, windows.open_ids(), viewport.gui_get_hovered_control()])
	windows.close_all()


## The mouse routes to a window are refused under a scene, as the keys are
## (V5.1-c2.1): back, a click on a nation or a sidebar entry under a summit would
## open a tab and close the summit.
func _check_chrome_is_inert_under_a_scene() -> void:
	_main._windows.open("finances")
	_main._windows.open("summit")
	_main._hud.title_bar.back_requested.emit()
	if not _main._windows.is_open("summit"):
		_fail("the title bar's back closed the summit")
	_main._on_nation_clicked("DEU")
	if not _main._windows.is_open("summit"):
		_fail("a click on a nation closed the summit")
	_main._hud.sidebar.navigate.emit("finances")
	if not _main._windows.is_open("summit"):
		_fail("a sidebar entry closed the summit")
	_main._windows.close("summit")


## V5.1-c4.2 (someday, carried from V5.1-0b): a preload keeps the dev scripts in
## every export, inert but present. main.gd reaches the console by a guarded
## load(), so an export filter can leave them out entirely.
func _check_no_dev_preload() -> void:
	var text := FileAccess.get_file_as_string("res://src/ui/main.gd")
	if text.contains('preload("res://src/ui/dev_'):
		_fail("main.gd preloads a dev script, which ships it in every export")
	if _main.get_node_or_null("DevConsole") == null and OS.is_debug_build():
		_fail("a debug build has no dev console after the load() route")


## Fails silently in the real game -- the map just stops responding -- so it is
## asserted rather than looked at. The structural boxes that arrange the
## furniture cover the whole screen; only the plates themselves may be solid.
func _check_hud_lets_the_map_through() -> void:
	var hud = _main._hud
	if hud.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		_fail("the HUD root stops mouse input, so the map can never be clicked")

	var solid := _collect_solid_containers(hud, "")
	if not solid.is_empty():
		_fail("HUD layout containers that swallow map input: %s" % ", ".join(solid))

	# The other half of the same rule: the furniture must be solid where it is
	# actually drawn, or a click on the portrait card pans Europe.
	var portrait = hud.portrait_card
	if portrait.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		_fail("the portrait card passes clicks through to the map underneath")
	if not hud.is_over_furniture(portrait.global_position + portrait.size / 2.0):
		_fail("is_over_furniture() does not report the centre of the portrait card")
	# A point in the middle of the screen is map, not furniture.
	if hud.is_over_furniture(hud.size / 2.0):
		_fail("is_over_furniture() reports the middle of the map as furniture")

	# U5c's plate, sitting directly above the portrait card. A new piece of
	# furniture that nobody adds to is_over_furniture()'s list is a drag on the
	# legend that pans the map underneath it -- the failure this whole check
	# exists for, one plate later.
	var legend = hud.map_legend
	if legend == null:
		_fail("the HUD did not build the map legend")
	elif not hud.is_over_furniture(legend.global_position + legend.size / 2.0):
		_fail("is_over_furniture() does not report the centre of the map legend")


## Every Container under the HUD is layout, and layout must never be solid. The
## leaves -- the plates -- are PanelContainers, which is how they are told apart.
func _collect_solid_containers(node: Node, path: String) -> Array:
	var out: Array = []
	for child in node.get_children():
		if not child is Control:
			continue
		var child_path := "%s/%s" % [path, child.get_class()]
		if child is Container and not child is PanelContainer:
			if child.mouse_filter == Control.MOUSE_FILTER_STOP:
				out.append(child_path)
			out.append_array(_collect_solid_containers(child, child_path))
	return out


## The seven surfaces U2 shipped as tabs. Kept as a FLOOR rather than as the
## list -- V2.1a derives the real set from the registry, and this exists so a
## registry that silently loses a panel still turns something red.
const FOUNDING_PANELS: Array[String] = [
	"overview", "economy", "finances", "majority", "society", "legislature", "diplomacy",
]


## The rail's exclusivity rule, restated for windows: opening one closes the
## open one. test_workspace.gd proves the manager does this on
## synthetic panels; this proves main.gd registered the real ones under it.
##
## V2.1a: iterates the REGISTRY rather than a hand-written list. The list this
## replaced held seven of fourteen, so bloc, calendar, people, companies,
## projects, campaign and dispatches -- every surface added since U5a -- were
## never checked for registration, reachability or exclusivity at all. A check
## that silently covers less than it appears to is `check_names.sh`'s U6b failure
## and `run_tests.sh`'s `test_companies.gd` failure in a third place.
func _check_every_panel_registered_and_reachable() -> void:
	var windows = _main._windows
	if not windows.open_ids().is_empty():
		_fail("the game opens with a panel already showing: %s" % str(windows.open_ids()))

	var registered: Array = windows.panel_ids()
	for id in FOUNDING_PANELS:
		if not registered.has(id):
			_fail("'%s' is no longer registered at all" % id)

	for id in registered:
		windows.close_all()  # from the map: a scene left showing refuses a tab opened after it (by design)
		windows.open(id)
		if not windows.is_open(id):
			_fail("opening '%s' did not show it" % id)
		if windows.open_ids().size() != 1:
			_fail("opening '%s' left %d panels open, expected 1" % [id, windows.open_ids().size()])

	windows.close_all()


## Every panel that used to be a tab still shows the figures the player relied
## on that tab for. Carried over from test_dashboard.gd unchanged, because what
## it checks is the panels' content and that is what U5a did not touch.
func _check_panel_content() -> void:
	var windows = _main._windows
	var ns = _main._state.player()

	windows.open("overview")
	_main._overview_panel._process(0.0)
	var overview_text := _collect_text(_main._overview_panel)
	for heading in ["MAJORITY", "THE STATE", "OPEN NOW", "WHAT THE COUNTRY WANTS"]:
		if not overview_text.contains(heading):
			_fail("overview panel has no '%s' section: %s" % [heading, overview_text])

	windows.open("economy")
	_main._economy_panel._process(0.0)
	var economy_text := _collect_text(_main._economy_panel)
	for heading in ["PUBLIC FINANCES", "PEOPLE AND PRICES", "OUTPUT BY SECTOR"]:
		if not economy_text.contains(heading):
			_fail("economy panel has no '%s' section: %s" % [heading, economy_text])

	windows.open("majority")
	_main._government_panel._process(0.0)
	var pm_name: String = _main._loader.person_name(ns.pm_person_id)
	if not _collect_text(_main._government_panel).contains(pm_name):
		_fail("politics panel does not name the head of government '%s'" % pm_name)

	windows.open("society")
	_main._polling_panel._process(0.0)
	if not _collect_text(_main._polling_panel).contains("Approval"):
		_fail("society panel does not render approval")

	windows.open("legislature")
	_main._law_panel._process(0.0)
	if not _collect_text(_main._law_panel).contains("BILLS"):
		_fail("legislature panel does not render its heading")

	windows.close_all()


## V5.1-c2.3: every keyed window is reached through the sidebar -- its domain is
## listed and holds it -- every listed domain has a registered tab, the hidden
## ones (no tab yet: the author's call 1) are not listed, and an entry opens its
## domain's first tab. A window with NO KEY is a self-opening surface (the
## summit), so the guarantee binds exactly the keyed windows.
func _check_sidebar_routes_to_every_domain() -> void:
	var sidebar = _main._hud.sidebar
	var Domains = load("res://src/ui/domains.gd")
	var ids: Array = _main._windows.panel_ids()
	var listed: Array = sidebar.entry_ids()
	for id in ids:
		if _main._windows.shortcut(id) == KEY_NONE:
			continue
		var domain: String = Domains.domain_of(id)
		if not listed.has(domain):
			_fail("no sidebar entry reaches '%s' (its domain '%s' is not listed)" % [id, domain])
	for domain in ["social", "defence"]:
		if Domains.tabs(domain, ids).is_empty() and listed.has(domain):
			_fail("the sidebar lists '%s', which has no tab yet" % domain)
	for domain in listed:
		if domain == sidebar.INBOX:
			continue
		var tabs: Array = Domains.tabs(domain, ids)
		if tabs.is_empty():
			_fail("the sidebar lists '%s', which holds no registered tab" % domain)
			continue
		sidebar.navigate.emit(domain)
		if not _main._windows.is_open(String(tabs[0])):
			_fail("the '%s' entry did not open its first tab '%s' (open: %s)" % [domain, tabs[0], str(_main._windows.open_ids())])
	# V5.1-c3.2: with a tab open (the last loop left one), the Inbox entry slides
	# the inbox over it, and again slides it back. Put away first: since V5.1-d1a
	# (G1) the inbox rides over a tab opened from the map.
	_main._hud.inbox.slide_out()
	sidebar.navigate.emit(sidebar.INBOX)
	if not _main._hud.inbox.visible or _main._windows.open_ids().is_empty():
		_fail("the Inbox entry did not slide the inbox over the open tab")
	sidebar.navigate.emit(sidebar.INBOX)
	if _main._hud.inbox.visible:
		_fail("the Inbox entry did not slide the inbox back")
	_main._windows.close_all()
	# A council vote waits: Diplomacy's badge counts it, so the entry opens the tab that answers it.
	var held: Dictionary = _main._state.orgs["eu"].duplicate(true)
	_main._state.orgs["eu"]["pending"] = {"proposal_id": "recovery_facility", "name": "x", "summary": "",
		"months_left": 2, "player_vote": "abstain", "sponsor": "DEU", "opened_year": _main._state.year, "opened_month": _main._state.month}
	sidebar.navigate.emit("diplomacy")
	if not _main._windows.is_open("orgs"):
		_fail("a waiting vote did not take Diplomacy to Organisations: %s" % str(_main._windows.open_ids()))
	_main._state.orgs["eu"] = held
	_main._windows.close_all()


## The author, 2026-11-29 (the #477 page): the "DOMAINS" label goes, a thin line
## takes its place, between the Agenda and the first domain.
func _check_sidebar_divides_with_a_line() -> void:
	var sidebar = _main._hud.sidebar
	var UiTheme = load("res://src/ui/ui_theme.gd")
	for child in sidebar._list.get_children():
		if child is Label and not child.text.is_empty():
			_fail("the sidebar still holds a section label: '%s'" % child.text)
	var line = sidebar.get("_divider")
	if line == null:
		_fail("the sidebar holds no divider")
		return
	if line.color != UiTheme.PANE_RIM or line.size.y != 1.0:
		_fail("the sidebar's divider is %s high in %s, not 1 px of the pane's rim" % [line.size.y, line.color])
	var holder: Control = line.get_parent()
	if holder.get_parent() != sidebar._list or not line.is_visible_in_tree():
		_fail("the sidebar's divider is not shown in the list")
		return
	var listed: Array = sidebar.entry_ids()  # the Inbox, the Agenda, then the domains
	var at: int = listed.find("agenda")
	if at < 0 or at + 1 >= listed.size():
		_fail("the sidebar lists no Agenda with a domain after it: %s" % str(listed))
		return
	var above: Control = sidebar._entries["agenda"]
	var below: Control = sidebar._entries[listed[at + 1]]
	if holder.get_index() != above.get_index() + 1 or below.get_index() != holder.get_index() + 1:
		_fail("the sidebar's divider does not stand between the Agenda and the first domain")
	# The rows stay put: the line stands in the removed heading's room, measured
	# before it went -- 13 px at text size 100, 12 px at 90, 2 px of list on each side.
	var gap: float = below.position.y - above.position.y - above.size.y
	if gap != 17.0:
		_fail("the first domain row stands %s px under the Agenda, not the 17 it stood at" % gap)
	var scale: float = UiTheme.text_scale()
	for pair in [[0.9, 12.0], [1.0, 13.0]]:
		UiTheme.set_text_scale(pair[0])
		UiTheme.rebuild(_main)
		var room: float = holder.get_combined_minimum_size().y
		if room != pair[1]:
			_fail("at text size %s the divider takes %s px, not the old heading's %s" % [pair[0], room, pair[1]])
	UiTheme.set_text_scale(scale)
	UiTheme.rebuild(_main)


## U2's letters still work, every window has a route, and the map from key to
## window is the REGISTRY rather than a list here -- V2.1c.
##
## The list this replaced was six ids in a literal dictionary, matching a match
## block in main.gd that bound the same six. Eight of the fourteen windows had no
## key at all and this check could not say so, because a list cannot test itself:
## `EXPECTED_PANELS` at seven of fourteen in a seventh place, and one the
## `test_panel_kit.gd` scanner structurally could not see, since it looks for
## panel VARIABLE names in src/ui/ and tools/ and these were ids in tests/.
func _check_keyboard_still_reaches_every_panel() -> void:
	var windows = _main._windows

	# U2's six letters, which are the only ones a player already knows. Named
	# here as a FLOOR the way FOUNDING_PANELS is, not as the list of bindings.
	for pair in [[KEY_O, "overview"], [KEY_B, "finances"], [KEY_L, "legislature"]]:
		if windows.id_for_key(int(pair[0])) != String(pair[1]):
			_fail("key %s no longer opens '%s'" % [OS.get_keycode_string(int(pair[0])), pair[1]])

	var seen := {}
	for id in windows.panel_ids():
		var key: int = windows.shortcut(id)
		if key == KEY_NONE:
			continue
		if seen.has(key):
			_fail("key %s is bound to both '%s' and '%s'" % [
				OS.get_keycode_string(key), seen[key], id,
			])
		seen[key] = id

		_press(key)
		if not _main._windows.is_open(id):
			_fail("key %s did not open '%s'" % [OS.get_keycode_string(key), id])
		_press(key)
		if _main._windows.is_open(id):
			_fail("key %s did not close '%s' on a second press" % [OS.get_keycode_string(key), id])

	# Every window has a key now, and if one ever loses it the bar is still the
	# guarantee -- so this reports the count rather than demanding fourteen.
	var unbound: Array = []
	for id in windows.panel_ids():
		if windows.shortcut(id) == KEY_NONE:
			unbound.append(id)
	if not unbound.is_empty():
		print("test_shell: %d windows have no shortcut: %s" % [unbound.size(), str(unbound)])

	# M was the Europe tab. With the map always underneath, it clears the view.
	_press(KEY_B)
	_press(KEY_M)
	if not _main._windows.open_ids().is_empty():
		_fail("M left panels open: %s" % str(_main._windows.open_ids()))


## The sidebar marks the domain that is open WHATEVER OPENED IT -- V2.1c's rule
## for the bar, kept: a keypress, a map marker and a message card all open a tab
## through the window manager, and the mark follows `opened`, not the click.
func _check_sidebar_marks_the_open_domain() -> void:
	var sidebar = _main._hud.sidebar
	var windows = _main._windows
	windows.close_all()
	if sidebar.selected() != "":
		_fail("the sidebar marks '%s' with nothing open" % sidebar.selected())
	_press(KEY_B)
	if sidebar.selected() != "finances":
		_fail("opening budget by keypress marked '%s', not Finances" % sidebar.selected())
	windows.open("events")
	if sidebar.selected() != "presidency":
		_fail("opening Dispatches marked '%s', not the Presidency" % sidebar.selected())
	windows.close_all()
	if sidebar.selected() != "":
		_fail("closing the last tab left '%s' marked" % sidebar.selected())


## What the resting screen says while nothing is open -- V2.1c.
##
## tools/nav_probe.gd measured fourteen years with nothing ever opened: of 74
## months in which a decision was in front of the player, the screen said nothing
## in 42 (a president who never touches a card) or 64 (one who reads a card and
## closes it). A council vote and an open campaign window were silent in 100 % of
## their months, having no card path at all.
##
## The response is a count on the domain where the answer is given (V5.1-c2.3's
## sidebar; the action bar's cluster before it), and this asserts the machinery
## both ways round -- an id that is pending marks its domain, and nothing
## pending marks nothing. Whether a given month has anything
## pending is the simulation's business, not this test's.
func _check_sidebar_marks_what_awaits() -> void:
	var sidebar = _main._hud.sidebar

	sidebar.show_pending([])
	if not sidebar.pending_domains().is_empty():
		_fail("the sidebar reports a pending domain with nothing pending")

	sidebar.show_pending(["events", "orgs"])
	var marked: Array = sidebar.pending_domains()
	if not marked.has("presidency") or not marked.has("diplomacy") or not marked.has(sidebar.INBOX):
		_fail("a pending dispatch and a pending council vote did not mark the Presidency, Diplomacy and the Inbox: %s"
			% str(marked))
	if marked.has("finances"):
		_fail("a domain with nothing pending was marked: %s" % str(marked))

	# And the reader itself: with nothing pending in the simulation it must return
	# an empty list rather than everything or nothing-shaped garbage.
	var ids: Array = Pending.window_ids(_main._state, _main._loader)
	for id in ids:
		if _main._windows.frame(String(id)) == null:
			_fail("pending.gd named '%s', which is not a registered window" % id)

	sidebar.show_pending(Pending.window_ids(_main._state, _main._loader))


func _press(keycode: int) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.pressed = true
	_main._unhandled_input(event)


## G19 (blind play 11-28): Quit closed at once. There is no autosave, so Quit and Main Menu ask first once the
## game has moved since it was last on disk. Both signals are cut from what they do: a real Quit would end the run.
func _check_leaving_an_unsaved_game_asks() -> void:
	var menu = _main._pause_menu
	if not menu.has_method("changed"):
		_fail("the pause menu cannot say whether the game was saved")
		return
	if menu.changed():
		_fail("a game just started reads as unsaved")
	var gone := {"quit": 0, "menu": 0}
	for pair in [["quit_requested", "quit"], ["main_menu_requested", "menu"]]:
		for link in menu.get_signal_connection_list(pair[0]):
			menu.disconnect(pair[0], link["callable"])
		menu.connect(pair[0], func() -> void: gone[pair[1]] += 1)
	var button := func(text: String) -> Button:
		for node in menu.find_children("*", "Button", true, false):
			if (node as Button).text == text:
				return node
		_fail("no pause menu button '%s'" % text)
		return Button.new()
	var ns = _main._state.player()
	var before: float = ns.unrest_pct
	for row in [["Quit", "Quit without saving", "quit"], ["Main Menu", "Leave without saving", "menu"]]:
		menu.stamp()
		_main._open_pause_menu()
		button.call(row[0]).pressed.emit()
		if gone[row[2]] != 1:
			_fail("%s on a saved game did not leave at once" % row[0])
		ns.unrest_pct += 1.0
		button.call(row[0]).pressed.emit()
		if gone[row[2]] != 1 or not menu.warns():
			_fail("%s on a changed game did not ask first" % row[0])
		# The question moves the buttons by less than one: a double click's second press lands on the answer.
		button.call(row[1]).pressed.emit()
		if gone[row[2]] != 1:
			_fail("a double click on %s left the unsaved game" % row[0])
		menu.set("_asked_at", -100000)
		button.call(row[1]).pressed.emit()
		if gone[row[2]] != 2:
			_fail("'%s' did not leave" % row[1])
		_main._close_pause_menu()
		_main._open_pause_menu()
		if menu.warns():
			_fail("the question about %s outlived the menu's closing" % row[0])
		button.call(row[0])
		_main._close_pause_menu()
	_main._on_save_requested("g19_probe")
	if menu.changed():
		_fail("a game just saved reads as unsaved")
	_main._clock.day += 1
	if not menu.changed():
		_fail("a day gone by reads as saved")
	_main._clock.day -= 1
	_check_the_close_button_asks(menu, gone)
	ns.unrest_pct = before


## The window's own close button is the same Quit (pass 2 T2 on #464): what the engine sends every node.
## Called on a changed game, with the real Quit already cut off.
func _check_the_close_button_asks(menu, gone: Dictionary) -> void:
	if auto_accept_quit:
		_fail("the engine still quits on the window's close button by itself")
	var close := func() -> void: root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	var quits: int = gone["quit"]
	menu.stamp()
	_main._close_pause_menu()
	close.call()
	if gone["quit"] != quits + 1 or menu.visible:
		_fail("closing the window on a saved game did not quit at once")
	_main._state.player().unrest_pct += 1.0
	var settings: Control = _main._settings_panel
	var dialog: Control = _main._save_load_panel
	for under in ["the map", "the save dialog", "the settings"]:
		quits = gone["quit"]
		_main._close_pause_menu()
		_main._holds.by_hand()
		_main._clock.paused = false
		if under == "the save dialog":
			dialog.show()  # the top bar's SAVE: no menu under it
		elif under == "the settings":
			_main._open_pause_menu()
			menu.settings_requested.emit()
		close.call()
		if gone["quit"] != quits or not menu.visible or not menu.warns() or dialog.visible or settings.visible:
			_fail("closing the window over %s did not put the question: quits %d, menu %s, warns %s, dialog %s, settings %s" % [
				under, gone["quit"] - quits, menu.visible, menu.warns(), dialog.visible, settings.visible])
		close.call()
		if gone["quit"] != quits:
			_fail("a double close over %s quit the unsaved game" % under)
		menu.set("_asked_at", -100000)
		close.call()
		if gone["quit"] != quits + 1:
			_fail("the second close over %s did not quit" % under)
		_main._close_pause_menu()
		if _main._clock.paused:
			_fail("closing the window over %s lost the running clock" % under)


## Pain 12 (closing gate 11-30): Load dropped unsaved progress without a word. It asks first, by the same dirty
## test as Quit. Load's signal is cut from main: a real load would swap the game out under this file.
func _check_loading_over_an_unsaved_game_asks() -> void:
	var panel = _main._save_load_panel
	var menu = _main._pause_menu
	var asked: Array[String] = []
	var wired: Array = panel.load_requested.get_connections()
	for link in wired:
		panel.load_requested.disconnect(link["callable"])
	var count := func(slot: String) -> void: asked.append(slot)
	panel.load_requested.connect(count)
	var was_paused: bool = _main._clock.paused
	_main._on_save_requested("load_probe")
	_main._windows.close_all()
	_main._close_pause_menu()
	_main._holds.by_hand()
	_main._clock.paused = false
	_main._hud.title_bar.save_load_requested.emit()
	var button := func(text: String) -> Button:
		for row in panel._slot_list.get_children():
			if row.is_queued_for_deletion() or not row is HBoxContainer or (row.get_child(0) as Label).text != "load_probe":
				continue
			for node in row.get_children():
				if node is Button and (node as Button).text == text:
					return node
		_fail("no '%s' button on the load_probe row" % text)
		return Button.new()
	panel._refresh_slot_list()
	button.call("Load").pressed.emit()
	if asked != ["load_probe"]:
		_fail("Load on a saved game did not load at once")
	asked.clear()
	var ns = _main._state.player()
	var before: float = ns.unrest_pct
	ns.unrest_pct += 1.0
	var load_btn: Button = button.call("Load")
	var width: float = load_btn.get_combined_minimum_size().x
	load_btn.pressed.emit()
	if not asked.is_empty() or panel._status.text != "This game has unsaved changes.":
		_fail("Load over an unsaved game did not ask first")
	if not is_equal_approx(load_btn.get_combined_minimum_size().x, width):
		_fail("the question widened Load: the dialog moves under the pointer")
	# A second Enter must change nothing: on Save it would write over whatever the name field names.
	if not panel._name_field.has_focus():
		_fail("the keyboard did not go to the save name")
	if not _main._clock.paused:
		_fail("the clock runs while Load asks")
	button.call("Load without saving").pressed.emit()
	if not asked.is_empty():
		_fail("a double click on Load dropped the unsaved game")
	panel.set("_asked_at", -100000)
	button.call("Load without saving").pressed.emit()
	if asked != ["load_probe"]:
		_fail("'Load without saving' did not load")
	asked.clear()
	panel.close()
	if _main._clock.paused:
		_fail("closing the save screen on the question lost the running clock")
	_main._hud.title_bar.save_load_requested.emit()
	if panel._status.text == "This game has unsaved changes." or button.call("Load").text != "Load":
		_fail("the question about Load outlived the save screen's closing")
	# A save refused mid-question (an audience opens) takes the question away: no armed button without its words.
	button.call("Load").pressed.emit()
	panel.block_save("blocked")
	if panel._status.text != "blocked":
		_fail("a save block left the question's line up")
	button.call("Load")
	panel.block_save("")
	# Save first, from the question: the field offers another name than the save being loaded, and gives
	# the player's own back if the question goes unanswered.
	panel._name_field.text = "load_probe"
	button.call("Load").pressed.emit()
	if panel._name_field.text != "load_probe 2":
		_fail("the question left the name field on the save being loaded: '%s'" % panel._name_field.text)
	panel.close()
	if panel._name_field.text != "load_probe":
		_fail("the offered name outlived the question")
	_main._hud.title_bar.save_load_requested.emit()
	button.call("Load").pressed.emit()
	var stamp: int = menu.get("_saved")
	panel._name_field.text = "LOAD_PROBE"
	panel._save_btn.pressed.emit()
	if menu.get("_saved") != stamp:
		_fail("save first wrote over the save about to be loaded")
	panel._name_field.text = "load_probe 2"
	panel._save_btn.pressed.emit()
	if menu.changed() or panel._name_field.text != "load_probe 2":
		_fail("the first Save from the question did not save under the offered name")
	panel._refresh_slot_list()
	button.call("Load").pressed.emit()
	if asked != ["load_probe"]:
		_fail("Load still asked after saving first")
	panel.close()
	panel.load_requested.disconnect(count)
	for link in wired:
		panel.load_requested.connect(link["callable"])
	for slot in ["load_probe", "load_probe 2"]:
		SaveManager.delete_slot(slot)
	ns.unrest_pct = before
	menu.stamp()
	_main._holds.by_hand()
	_main._clock.paused = was_paused


## B16's focus/hotkey trap: with the save dialog visible, the single-letter
## panel hotkeys must NOT toggle the windows behind it, and Escape must close
## the dialog. The dialog is shown through the same path the pause menu uses
## (its save_load_requested lambda), not by poking visibility from nothing.
func _check_save_dialog_traps_hotkeys() -> void:
	var panel = _main.get("_save_load_panel")
	if panel == null:
		_fail("main scene built no save/load panel")
		return
	_main._windows.close_all()

	# The pause menu's own route into the dialog.
	_main._set_pause_menu_visible(false)
	panel.show()
	panel.mark_dirty()
	if not panel.visible:
		_fail("the save dialog did not open")
		return

	_press(KEY_B)
	if _main._windows.is_open("finances"):
		_fail("a panel hotkey opened a window while the save dialog was visible")
	_main._windows.close_all()

	# S keeps its toggle so it can still CLOSE the dialog it opened.
	_press(KEY_S)
	if panel.visible:
		_fail("S no longer closes the save dialog")

	# Reopen, then Escape -- the key the playtest found doing nothing.
	panel.show()
	panel.mark_dirty()
	_press(KEY_ESCAPE)
	if panel.visible:
		_fail("Escape did not close the save dialog")
	_main._windows.close_all()

	# The restore contract behind every close path (the review's P1): a dialog
	# the PAUSE MENU opened puts the menu back -- the settings panel's own
	# contract -- and one the TOP BAR opened leaves nothing behind. Both routes
	# driven through their real signals.
	_main._pause_menu.save_load_requested.emit()
	if not panel.visible or _main._pause_menu.get_parent().visible:
		_fail("the pause menu's save route did not open the dialog over a hidden menu")
	_press(KEY_ESCAPE)
	if panel.visible:
		_fail("Escape did not close the pause-menu-opened save dialog")
	if not _main._pause_menu.get_parent().visible:
		_fail("closing a pause-menu-opened save dialog left the pause menu hidden -- the player is stranded outside the flow that paused the clock")
	_main._close_pause_menu()

	_main._hud.title_bar.save_load_requested.emit()
	if not panel.visible:
		_fail("the top bar's save route did not open the dialog")
	_press(KEY_ESCAPE)
	if panel.visible or _main._pause_menu.get_parent().visible:
		_fail("closing a top-bar-opened save dialog raised the pause menu unasked")

	panel.hide()
	_main._windows.close_all()


## B4: the opening "Your term" card is a live countdown, not a snapshot -- its
## body must change as the months pass. Two months is enough for the months
## text to move, well inside a term.
func _check_term_card_refresh() -> void:
	var stack = _main._hud.inbox
	var card_id: String = _main.get("_term_card_id")
	if card_id.is_empty():
		_fail("a new game pushed no 'Your term' card id")
		return
	if not stack._bodies.has(card_id):
		_fail("the term card id '%s' is not a live card in the stack" % card_id)
		return

	var before: String = stack._bodies[card_id].text
	var clock: Node = _main.get_node("Clock")
	for _d in range(31 * 2):
		clock.advance_one_day()
		# The opening card is the OLDEST card in the stack, so the monthly
		# ticks' own cards (foreign acts and the rest) would evict it under
		# MAX_CARDS before the refresh could be observed -- that eviction is
		# by design and is test_hud's business. Dismiss the others as they
		# arrive so this check isolates the refresh, not the cap.
		for cid in stack._cards.keys():
			if String(cid) != card_id:
				stack.dismiss(String(cid))

	if not stack._cards.has(card_id):
		_fail("the term card did not survive two simulated months")
		return
	var after: String = stack._bodies[card_id].text
	if before == after:
		_fail("the 'Your term' card body did not change after two simulated months: '%s'" % before)


## The done-when line U2's own test satisfied by accident, extended: the top
## strip *and* the portrait card must both move on a monthly tick with nothing
## open. The portrait is new and carries approval, which used to be on the strip
## -- if it were refreshed only when a panel opened, the player's own standing
## would be the one stale number on screen.
func _check_headline_figures_move_with_nothing_open() -> void:
	_main._windows.close_all()

	var clock: Node = _main.get_node("Clock")
	var strip_before := _collect_text(_main._top_bar)
	var portrait_before := _collect_text(_main._hud.portrait_card)
	var clock_before := _collect_text(_main._hud.clock_cluster)

	for _d in range(31 * 3):
		clock.advance_one_day()

	if _collect_text(_main._top_bar) == strip_before:
		_fail("top strip figures did not change after three simulated months")
	if _collect_text(_main._hud.portrait_card) == portrait_before:
		_fail("the portrait card's approval did not change after three simulated months")
	if _collect_text(_main._hud.clock_cluster) == clock_before:
		_fail("the clock cluster's date did not change after three simulated months")


## V5.0 fix pass: the play gate's 11-second month end -- and V5.1-0a: every
## panel, not the budget's alone. The month's sweep marks every panel dirty, and
## a panel's own `visible` stays true inside a CLOSED window, so each one
## refreshed every month with its window shut: the budget's two 24-month
## projections were ~12 s of it, the other twenty ~0.4 s (law 174 ms,
## commodities ~60, city ~57...) -- and the same ~0.4 s on every command that
## sweeps, which is what the map placement's click paid (P4). Closed, a panel
## stays dirty and runs nothing; opening its window redraws it. Asked of every
## registered window, so a panel added later is held to it without a list.
func _check_a_closed_window_costs_nothing() -> void:
	var checked := 0
	for id in _main._windows.panel_ids():
		var panel = _main._windows.frame(id)._content
		if not panel.has_method("_process") or not ("_dirty" in panel):
			continue
		_main._windows.close_all()
		_main._windows.mark_all_dirty()
		panel._process(0.0)
		if not panel._dirty:
			_fail("the '%s' panel refreshed with its window closed" % id)
		_main._windows.open(id)
		panel._process(0.0)
		if panel._dirty:
			_fail("opening the '%s' window did not redraw its panel" % id)
		checked += 1
	_main._windows.close_all()
	if checked < 20:
		_fail("only %d registered panels were checked for the closed-window gate" % checked)


## The test audit's S4: the check above calls each panel's _process by hand,
## after marking it dirty itself. This one is the game's own path: every window
## shut, every panel clean, ONE month reached by real time passing -- the sliced
## path a player gets (src/ui/month_runner.gd: the windows disabled while it
## closes, re-enabled, then main.gd's sweep), not a hand-driven day's whole
## month -- then real frames. Each panel must come out dirty -- the month's sweep reached it, so it
## redraws when its window opens -- and still dirty: none refreshed shut, in
## whatever order the engine processed it. A month end that stopped marking the
## panels (an opened window showing last month) and a panel that refreshes
## hidden both fail here.
func _begin_a_month_with_every_window_shut() -> bool:
	_main._windows.close_all()
	# Nothing in flight before the month: the forecast's projection is drained,
	# so a job found after it began with its window shut.
	_main._windows.frame("finances")._content._forecast.drain()
	var clock: Node = _main.get_node("Clock")
	# The engine must not advance days on its own; real time is handed in below,
	# one day of it, as test_month_runner.gd's B game takes its month.
	clock.set_process(false)
	clock.set_speed(1)
	while clock.day < clock._days_in_month(clock.month, clock.year):
		clock.advance_one_day()
	# The hand-driven days cleaned nothing and the windows are still shut; the
	# panels are cleaned HERE, so a dirty one after the month was the month's.
	_main._windows.close_all()
	for id in _main._windows.panel_ids():
		var panel = _main._windows.frame(id)._content
		if "_dirty" in panel:
			panel._dirty = false
	clock.paused = false
	clock._process(1.0 / clock.SPEED_DAYS_PER_SECOND[0])
	if not _main._month_runner.running():
		_fail("real time reaching the 1st did not run its month across frames")
		return false
	return true


func _check_the_month_left_every_closed_panel_dirty() -> void:
	var checked := 0
	for id in _main._windows.panel_ids():
		var panel = _main._windows.frame(id)._content
		if not ("_dirty" in panel) or _main._windows.is_open(id):
			continue
		if not panel._dirty:
			_fail("after a month with every window shut, the '%s' panel is clean -- it refreshed hidden, or the month never marked it" % id)
		checked += 1
	if checked < 20:
		_fail("only %d registered panels were read after the shut month" % checked)
	# The budget's forecast has a gate of its own (budget_forecast.gd's
	# is_visible_in_tree()), and the forecast test reaches it only through the
	# panel's own hide(), which a `visible` gate passes too -- P2's exact trap.
	# The month made "now" due; with the window shut it must not begin.
	if not _main._windows.is_open("finances") and _main._windows.frame("finances")._content._forecast._job != null:
		_fail("the budget forecast began a projection with its window shut")


## V5.1-0a review pass 1: the Books page tables through FinanceBill too, and the budget window's forecast -- projected off the frame, kept until
## a change of state -- must hear of it, or it shows the pre-commit budget's
## future while the books beside it show the new one.
func _check_a_tax_commit_reaches_the_budget_forecast() -> void:
	var forecast = _main._windows.frame("finances")._content._forecast
	_main._windows.open("finances")
	_main._windows.frame("finances")._content._process(0.0)
	forecast.drain()
	_main._windows.open("finances")
	var page = _main._windows.frame("finances")._content
	page._draft.set_value("tax_rates_pct", "income", float(_main._state.player().tax_rates_pct["income"]) + 1.0)
	page._on_table()
	if not forecast.busy():
		_fail("a Books page commit left the budget's forecast settled on the old rates")
	_main._windows.close_all()


## V5.1-0a review (code-review pass): every player command, not only the two
## fiscal commits, moves what the budget window shows -- a subsidy, a law, a
## diplomatic act all reach its books. A pinned budget window kept its "now"
## books and forecast until a sweep, so the next lever move was credited with the
## command's effect. Asked of one command that sweeps nothing of its own.
func _check_any_command_reaches_the_budget_forecast() -> void:
	var forecast = _main._windows.frame("finances")._content._forecast
	_main._windows.open("finances")
	_main._windows.frame("finances")._content._process(0.0)
	forecast.drain()
	_main._companies_panel.acted.emit(Budget.snapshot(_main._state), "A subsidy")
	if not forecast.busy():
		_fail("a player command left the budget's forecast settled on the state before it")
	_main._windows.close_all()


func _collect_text(node) -> String:
	var out := ""
	if node is Label or node is Button:
		out += node.text + "\n"
	elif node is RichTextLabel:
		out += node.get_parsed_text() + "\n"
	for child in node.get_children():
		out += _collect_text(child)
	return out


func _fail(message: String) -> void:
	if _failures.size() < 20:
		_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_shell: all checks passed")
		quit(0)
	else:
		for f in _failures:
			printerr(f)
		quit(1)
