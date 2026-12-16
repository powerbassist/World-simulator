extends SceneTree

## Headless test: godot --headless --script res://tests/test_finance_document.gd
## Non-zero exit on any failure.
##
## The finance bill's DOCUMENT in the running game (the author's pick C, 2026-11-28): the review surface is on the
## screen stack at SCENE, over the page and its scroll bar. P1 (the parent's ruling): the clock holds while it is
## open and comes back as it was -- running stays running, a player's pause stays a pause, a pending decision keeps
## its hold, however it is put away. A load rebuilds the game, so no document is carried into it. And the layout: it
## hugs, never wider or taller than its margins, and a long draft scrolls its list while the title and the foot stay;
## the keyboard stays inside it.

const FinanceDraft = preload("res://src/ui/finance_draft.gd")
const ScreenStack = preload("res://src/ui/screen_stack.gd")
const SaveManager = preload("res://src/core/save_manager.gd")
const Strings = preload("res://src/ui/strings.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const RingScroll = preload("res://src/ui/ring_scroll.gd")

const SLOT := "test_finance_document"

var _failures: Array[String] = []
var _main


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)
	await _frames(3)
	_main._windows.open("finances")
	await _frames(3)
	await _check_a_running_clock_holds_and_comes_back()
	await _check_a_players_pause_stays()
	await _check_a_tabling_gives_the_clock_back()
	await _check_the_last_cross_and_discard_close_it()
	await _check_the_last_cross_with_share_moves_lands_on_discard()
	await _check_the_folded_bar_says_the_verdict_whole()
	await _check_the_folded_bar_wraps_a_refusal()
	await _check_the_open_rail_wraps()
	await _check_the_rail_ends_between_rows()
	await _check_a_surplus_document_keeps_its_width()
	await _check_a_pending_decision_keeps_the_hold()
	await _check_it_hugs_and_a_long_draft_scrolls()
	await _check_the_lines_stand_level()
	await _check_the_list_reads_as_designed()
	await _check_the_keyboard_stays_inside()
	await _check_an_open_fold_survives_a_remove()
	await _check_the_focus_rings_are_whole()
	await _check_a_load_keeps_the_loads_clock()
	for failure in _failures:
		print("FAIL ", failure)
	print("test_finance_document: %s" % ("FAILED (%d)" % _failures.size() if not _failures.is_empty() else "ok"))
	quit(1 if not _failures.is_empty() else 0)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _page():
	return _main._windows.content("finances")


func _doc() -> Control:
	return _page()._sheet


func _named(node_name: String) -> Button:
	return _doc().find_child(node_name, true, false) as Button


func _crosses() -> Array:
	return _doc().find_children("*", "BaseButton", true, false).filter(func(b) -> bool: return b.has_meta("drop"))


## `rows` [[channel, key, step]] drafted from the live register, then the page's own repaint. On a paused clock: a month
## closing across frames (month_runner.gd) holds the windows, so the rail would repaint some frames late, under a mark
## the leg already holds (CI, #474). A leg about a running clock starts it again itself (_open).
func _draft(rows: Array) -> void:
	_main._clock.paused = true
	while _main._month_runner.running():
		await process_frame
	var draft = _page().shared_draft()
	draft.revert()
	for row in rows:
		draft.set_value(row[0], row[1], draft.live(row[0], row[1]) + float(row[2]))
	_page()._on_structure_changed()
	await _frames(3)


func _two() -> void:
	await _draft([[FinanceDraft.SPENDING, "health", 1.5], [FinanceDraft.TAX, "vat", 2.0]])


func _review() -> Button:
	return _page().rail().find_child("Review", true, false) as Button


## Opened by the rail's own button, with the clock `paused` before the press.
func _open(paused: bool) -> void:
	_main._holds.by_hand()
	_main._clock.paused = paused
	_review().grab_focus()
	_review().pressed.emit()
	await _frames(3)
	if not _doc().visible:
		_fail("Review the bill did not open the document")


func _expect_closed(leg: String, paused: bool) -> void:
	if _doc().visible:
		_fail("%s: the document is still open" % leg)
	if _main._clock.paused != paused:
		_fail("%s: the clock is paused %s, want %s" % [leg, _main._clock.paused, paused])
	if _main._stack.top() >= ScreenStack.SCENE:
		_fail("%s: the screen stack still holds a scene" % leg)


func _check_a_running_clock_holds_and_comes_back() -> void:
	await _two()
	await _open(false)
	if not _main._stack.is_ancestor_of(_doc()) or _main._stack.top() != ScreenStack.SCENE:
		_fail("the document is not the screen stack's scene (top %d)" % _main._stack.top())
	if not _main._clock.paused:
		_fail("the clock runs under the open document")
	# No door starts it while the document is up: Space, a speed.
	_main._toggle_pause_by_hand()
	_main._set_speed_by_hand(2)
	if not _main._clock.paused:
		_fail("a hand started the clock under the open document")
	_named("SheetClose").pressed.emit()
	await _frames(2)
	_expect_closed("Close on a running clock", false)
	if _main.get_viewport().gui_get_focus_owner() != _review():
		_fail("Close does not give the keyboard back to Review")
	await _open(false)
	_named("SheetCross").pressed.emit()
	await _frames(2)
	_expect_closed("the title's cross", false)
	# Hidden by anything else (the page rebinding, a stray hide()): the hold goes with it.
	await _open(false)
	_doc().hide()
	await _frames(2)
	_expect_closed("a bare hide", false)


func _check_a_players_pause_stays() -> void:
	await _two()
	await _open(true)
	if not _main._stack.cancel():
		_fail("Escape does not put the document away")
	await _frames(2)
	_expect_closed("Escape on a player's pause", true)
	if _page().shared_draft().count() != 2:
		_fail("Escape lost the draft")


func _check_a_tabling_gives_the_clock_back() -> void:
	await _two()
	await _open(false)
	_named("SheetTable").pressed.emit()
	await _frames(3)
	_expect_closed("a tabling", false)
	if _main._state.player().tabled_bill.is_empty():
		_fail("premise: the document's verb tabled nothing")
	_page()._on_withdraw()
	_main._state.player().tabled_bill = {}
	await _frames(2)


## The last change taken out empties the draft: the document closes by itself, and so on Discard all.
func _check_the_last_cross_and_discard_close_it() -> void:
	await _draft([[FinanceDraft.SPENDING, "health", 1.5], [FinanceDraft.SPENDING, "education", -0.5], [FinanceDraft.TAX, "vat", 2.0]])
	await _open(false)
	if _crosses().size() != 3:
		_fail("%d remove marks for 3 changes" % _crosses().size())
		return
	# A middle one: the keyboard goes to the mark now in its place.
	_crosses()[1].grab_focus()
	_crosses()[1].pressed.emit()
	await _frames(3)
	var marks := _crosses()
	if marks.size() != 2 or _main.get_viewport().gui_get_focus_owner() != marks[1]:
		_fail("after a middle remove the keyboard is not on the next mark (%d marks)" % marks.size())
	# The last row: the previous mark.
	marks[1].pressed.emit()
	await _frames(3)
	marks = _crosses()
	if marks.size() != 1 or _main.get_viewport().gui_get_focus_owner() != marks[0]:
		_fail("after the last row's remove the keyboard is not on the previous mark")
		return
	if not _main._clock.paused:
		_fail("a remove inside the open document ran the clock")
	marks[0].pressed.emit()
	await _frames(3)
	_expect_closed("the last remove mark", false)
	_expect_the_keyboard_in_the_panel("the last remove mark")
	await _two()
	# From the foot of the books: the keyboard must not land on a row scrolled out of sight.
	var books: ScrollContainer = _page()._scroll
	books.scroll_vertical = 100000
	await _frames(2)
	if books.scroll_vertical <= 0:
		_fail("premise: the books do not scroll")
	await _open(false)
	_named("SheetDiscard").grab_focus()
	_named("SheetDiscard").pressed.emit()
	await _frames(3)
	_expect_closed("Discard all", false)
	_expect_the_keyboard_in_the_panel("Discard all")
	if not _page().shared_draft().is_empty():
		_fail("Discard all kept the draft")


## Pass 2 T5 on #468: the document gone, the keyboard is on a control the player sees, on the page or its rail.
func _expect_the_keyboard_in_the_panel(leg: String) -> void:
	var held: Control = _main.get_viewport().gui_get_focus_owner()
	if held == null or not held.is_visible_in_tree() or not (_page().is_ancestor_of(held) or _page().rail().is_ancestor_of(held)):
		_fail("%s: the keyboard is on %s, not in the panel" % [leg, held.get_path() if held != null else "nothing"])
		return
	var books: ScrollContainer = _page()._scroll
	if books.is_ancestor_of(held) and not books.get_global_rect().encloses(held.get_global_rect()):
		_fail("%s: the keyboard is on %s at %s, outside the books' view %s" % [leg, held.name, held.get_global_rect(), books.get_global_rect()])


## The parent's ruling on #468: the last change taken out while share moves are drafted leaves the keyboard on the
## rail's "Discard all", as the rail's own mark does, never on "Apply the moves", where Enter books them with no vote.
func _check_the_last_cross_with_share_moves_lands_on_discard() -> void:
	await _draft([[FinanceDraft.TAX, "vat", 2.0]])
	var draft = _page().shared_draft()
	draft.add_move("health", "hospitals", "prevention", 0.02)
	_page()._on_structure_changed()
	await _frames(3)
	await _open(false)
	if _crosses().size() != 1:
		_fail("premise: %d remove marks for 1 change and a share move" % _crosses().size())
		return
	_crosses()[0].grab_focus()
	_crosses()[0].pressed.emit()
	await _frames(3)
	_expect_closed("the last remove mark with a share move drafted", false)
	var held: Control = _main.get_viewport().gui_get_focus_owner()
	if held == null or held != _page().rail().find_child("Discard", true, false):
		_fail("with a share move left the keyboard is on %s, want Discard all" % (held.name if held != null else "nothing"))
	if draft.moves().size() != 1:
		_fail("taking out the last change lost or booked the share move (%d left)" % draft.moves().size())
	draft.revert()
	_page()._on_structure_changed()
	await _frames(2)


## T8 on #468: at 1.0 with the inbox shown, the folded bar says the Assembly's verdict whole, in surplus too, and its
## verbs stay on the bar.
func _check_the_folded_bar_says_the_verdict_whole() -> void:
	for case in [["a deficit", [[FinanceDraft.SPENDING, "health", 1.5], [FinanceDraft.TAX, "vat", 2.0]]],
			["a surplus", [[FinanceDraft.SPENDING, "health", 1.5], [FinanceDraft.SPENDING, "education", -0.5],
				[FinanceDraft.SPENDING, "pensions", -8.0], [FinanceDraft.TAX, "vat", 2.0]]]]:
		await _draft(case[1])
		var rail: Control = _page().rail()
		if not rail.is_folded():
			_fail("premise (%s): the inbox shows and the rail is not folded" % case[0])
			return
		var strip: Control = rail._strip
		var verdict: Label = strip._verdict
		var wide := verdict.get_theme_font("font").get_string_size(verdict.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			verdict.get_theme_font_size("font_size")).x
		if not (verdict.text.begins_with("✓") or verdict.text.begins_with("✗")):
			_fail("premise (%s): the folded bar's verdict is not the Assembly's: '%s'" % [case[0], verdict.text])
		if wide > verdict.size.x + 0.5:
			_fail("%s: the verdict '%s' needs %s px and has %s" % [case[0], verdict.text, wide, verdict.size.x])
		_check_the_verbs_are_on(strip, case[0])
	_page().shared_draft().revert()
	_page()._on_structure_changed()
	await _frames(2)


func _check_the_verbs_are_on(strip: Control, leg: String) -> void:
	for node_name in ["Table", "Unfold"]:
		var button: Control = strip.find_child(node_name, true, false)
		if button == null or not strip.get_global_rect().grow(0.5).encloses(button.get_global_rect()):
			_fail("%s: %s is not on the bar" % [leg, node_name])


## T13 on #468: a long refusal takes a second line on the folded bar, whole, the verbs still on it and the page under it.
func _check_the_folded_bar_wraps_a_refusal() -> void:
	var ns = _main._state.player()
	var held: Dictionary = ns.tabled_bill
	var month: int = _main._state.month
	# An abolition stays in the draft in the autumn month only.
	_main._state.month = int(_main._loader.nations[ns.id].finance_autumn_month)
	ns.tabled_bill = {"law_id": "workplace_safety_act", "vote_year": _main._state.year, "vote_month": _main._state.month, "vote_day": 28}
	var draft = _page().shared_draft()
	draft.revert()
	draft.toggle_abolish("sugar_drinks_levy")
	_page()._on_structure_changed()
	await _frames(4)
	var rail: Control = _page().rail()
	var strip: Control = rail._strip
	var verdict: Label = strip._verdict
	var why := Strings.t("Another bill holds this month's slot.") + " " + Strings.t("A new or abolished tax cannot wait in the queue.")
	if not rail.is_folded() or not verdict.text.begins_with(why):
		_fail("premise: the folded bar (%s) does not say the refusal: '%s'" % [rail.is_folded(), verdict.text])
	if verdict.clip_text or verdict.get_line_count() < 2 or verdict.get_visible_line_count() != verdict.get_line_count():
		_fail("the refusal shows %d of %d lines (clipped %s), want it wrapped whole" % [verdict.get_visible_line_count(), verdict.get_line_count(), verdict.clip_text])
	if not strip.get_global_rect().grow(0.5).encloses(verdict.get_global_rect()):
		_fail("the wrapped refusal runs off the bar: %s in %s" % [verdict.get_global_rect(), strip.get_global_rect()])
	_check_the_verbs_are_on(strip, "a refusal")
	var bar := rail.get_global_rect()
	var page: Rect2 = _main._windows.frame("finances").get_global_rect()
	if bar.size.y > 80.0 * UiTheme.text_scale() or page.position.y < bar.end.y:
		_fail("a wrapped refusal leaves the bar %s px tall and the page at %s under %s" % [bar.size.y, page.position.y, bar.end.y])
	ns.tabled_bill = held
	_main._state.month = month
	draft.revert()
	_page()._on_structure_changed()
	await _frames(2)


## The open rail wraps a long refusal and a long autumn sentence rather than widening (QA's v2 and v3 on #468), and
## says the refusal in the folded bar's tone, red under a greyed verb (Design R3).
func _check_the_open_rail_wraps() -> void:
	var inbox = _main._hud.inbox
	inbox.slide_out()
	inbox.hide()
	var ns = _main._state.player()
	var held: Dictionary = ns.tabled_bill
	var month: int = _main._state.month
	# An abolition stays in the draft in the autumn month only.
	_main._state.month = int(_main._loader.nations[ns.id].finance_autumn_month)
	ns.tabled_bill = {"law_id": "workplace_safety_act", "vote_year": _main._state.year, "vote_month": _main._state.month, "vote_day": 28}
	var draft = _page().shared_draft()
	draft.revert()
	for kind in ["sugar_drinks_levy", "tobacco_duty", "alcohol_duty"]:
		draft.toggle_abolish(kind)
	_page()._on_structure_changed()
	await _frames(6)
	var rail: Control = _page().rail()
	if rail.is_folded():
		_fail("premise: with the inbox away the rail stays folded")
	var why := Strings.t("Another bill holds this month's slot.")
	var refusal: Label = rail._verdict
	if not refusal.is_visible_in_tree() or not refusal.text.begins_with(why) or refusal.theme_type_variation != UiTheme.BAD_SMALL:
		_fail("the open rail's refusal reads '%s' (shown %s, %s), want it red" % [refusal.text, refusal.is_visible_in_tree(), refusal.theme_type_variation])
	if rail._text.text.contains(why):
		_fail("the open rail says the refusal twice: '%s'" % rail._text.text)
	var wide: float = maxf(rail.fixed.wide, rail.WIDTH * UiTheme.text_scale())  # on Books the rail is the fixed sheet
	if rail.size.x > wide + 1.0:
		_fail("a long line widens the rail to %s px, past %s" % [rail.size.x, wide])
	for label: Label in [refusal, rail._text]:
		if label.get_visible_line_count() != label.get_line_count() or not rail.get_global_rect().grow(0.5).encloses(label.get_global_rect()):
			_fail("'%s' shows %d of %d lines at %s in the rail %s" % [label.text, label.get_visible_line_count(), label.get_line_count(),
				label.get_global_rect(), rail.get_global_rect()])
		# Today's refusal fits one line in English; a longer one, or a longer language's, wraps rather than widening.
		var said := label.text
		label.text = "%s %s %s %s" % [said, said, said, said]
		if label.get_minimum_size().x > rail.WIDTH * UiTheme.text_scale():
			_fail("'%s' does not wrap: said at length it asks %s px of the rail" % [said, label.get_minimum_size().x])
		label.text = said
	ns.tabled_bill = held
	_main._state.month = month
	draft.revert()
	inbox.show()
	inbox.slide_in()
	_page()._on_structure_changed()
	await _frames(6)


## At rest the open rail's list ends between two rows, never through one, whatever the room above it (Design, kept from
## #468: the list was cut across the Alcohol duty row).
func _check_the_rail_ends_between_rows() -> void:
	var inbox = _main._hud.inbox
	inbox.slide_out()
	inbox.hide()
	var ns = _main._state.player()
	var rows := []
	for line in ns.spending_pct_gdp:
		rows.append([FinanceDraft.SPENDING, String(line), 0.5])
	for kind in ns.tax_rates_pct:
		if float(ns.tax_rates_pct[kind]) > 0.0:
			rows.append([FinanceDraft.TAX, String(kind), 0.1])
	await _draft(rows)
	await _frames(4)
	var rail: Control = _page().rail()
	# The rail as it stands beside the other Finances tabs: on Books the fixed sheet's books and forecast are over the list.
	rail.fixed.page = null
	await _frames(6)
	var scroll: ScrollContainer = rail._groups.get_parent().get_parent().get_parent()
	for pad in [0.0, 7.0, 14.0, 21.0]:
		rail._head.custom_minimum_size.y = 240.0 + pad
		await _frames(6)
		var foot := scroll.get_global_rect().end.y - 2.0  # the ring's room inside the scroll area
		var below := 0
		for row: Control in rail._groups.get_children():
			var rect := row.get_global_rect()
			below += int(rect.end.y > foot + 0.5)
			if rect.position.y < foot - 0.5 and rect.end.y > foot + 0.5:
				_fail("%s px less room: the rail's list ends %s px into a row of %s" % [pad, foot - rect.position.y, rect.size.y])
		if below == 0:
			_fail("premise: %s changes do not overflow the rail" % rows.size())
		if (rail._table as Button).get_global_rect().end.y > rail.get_global_rect().end.y:
			_fail("the rail's verbs left it")
	# Scrolled down, the list sorts again (a row removed near its foot): the same holds at the edge now in view
	# (pass 2 T1 on #474: the cut was measured as if the list stood at its top).
	rail._head.custom_minimum_size.y = 240.0
	await _frames(6)
	for part in [0.25, 0.4, 0.55, 0.7]:
		scroll.scroll_vertical = int(part * (scroll.get_v_scroll_bar().max_value - scroll.size.y))
		(rail._groups as Container).queue_sort()
		await _frames(6)
		_check_the_rails_foot("scrolled %s of the way" % part, rail, scroll)
		if scroll.scroll_vertical <= 0:
			_fail("premise: the list is not scrolled at %s" % part)
	# And back at its top by hand, where nothing sorts: it still ends between two rows. With the most room, so the
	# foot at the top falls among the rows.
	rail._head.custom_minimum_size.y = 0.0
	await _frames(6)
	for part in [0.25, 0.4, 0.55, 0.7]:
		scroll.scroll_vertical = int(part * (scroll.get_v_scroll_bar().max_value - scroll.size.y))
		(rail._groups as Container).queue_sort()
		await _frames(6)
		scroll.scroll_vertical = 0
		await _frames(6)
		_check_the_rails_foot("back at the top from %s of the way" % part, rail, scroll)
		var foot := scroll.get_global_rect().end.y - 2.0
		if (rail._groups.get_child(0) as Control).get_global_rect().position.y >= foot:
			_fail("premise: no change row reaches the foot of the list at its top")
	rail._head.custom_minimum_size.y = 240.0
	await _frames(6)
	# The real path: a remove near the foot, the keyboard on the cross that takes its place.
	for back in [2, 4, 6]:
		var marks: Array = rail._groups.find_children("*", "LinkButton", true, false)
		var mark: Control = marks[marks.size() - back]
		mark.grab_focus()
		await _frames(6)
		mark.pressed.emit()
		await _frames(8)
		_check_the_rails_foot("after a remove %d from the end" % back, rail, scroll)
		var held: Control = _main.get_viewport().gui_get_focus_owner()
		if held == null or not rail._groups.is_ancestor_of(held) or not scroll.get_global_rect().grow(0.5).encloses(held.get_global_rect()):
			_fail("after a remove %d from the end the keyboard's cross is not in view (%s)" % [back, held])
	# A view shorter than a row has no gap to end in: it gives nothing up, wherever it stands in the row.
	rail._head.custom_minimum_size.y = 0.0
	await _frames(6)
	var slot := scroll.get_parent() as Control
	rail._head.custom_minimum_size.y = slot.size.y + (rail._head as Control).size.y - 16.0  # leaves 16 px
	await _frames(6)
	var third := rail._groups.get_child(2) as Control
	if slot.size.y - 4.0 >= third.size.y:
		_fail("premise: the list shows %s px, a row is %s" % [slot.size.y - 4.0, third.size.y])
	for into in [-6.0, 0.0, 4.0]:
		scroll.scroll_vertical = int(third.global_position.y - (rail._fall.get_parent() as Control).global_position.y + into)
		await _frames(6)
		if absf(third.global_position.y + into - scroll.global_position.y - 2.0) > 1.5:
			_fail("premise: the view does not stand %s px into the row (%s)" % [into, third.global_position.y - scroll.global_position.y])
		if scroll.size.y < slot.size.y - 0.5:
			_fail("%s px into a row, a list of %s px keeps %s" % [into, slot.size.y, scroll.size.y])
	rail._head.custom_minimum_size.y = 0.0
	rail.fixed.page = _page()
	_page().shared_draft().revert()
	inbox.show()
	inbox.slide_in()
	_page()._on_structure_changed()
	await _frames(6)


## No change row stands across the foot of what the rail's scroll area shows.
func _check_the_rails_foot(leg: String, rail: Control, scroll: ScrollContainer) -> void:
	var foot := scroll.get_global_rect().end.y - 2.0
	for row: Control in rail._groups.get_children():
		var rect := row.get_global_rect()
		if rect.position.y < foot - 0.5 and rect.end.y > foot + 0.5:
			_fail("%s: the rail's list ends %s px into a row of %s" % [leg, foot - rect.position.y, rect.size.y])


## A surplus is named on the scale, both sides' names apart and inside the chart, and the unit a list's head says
## gives way to the room: a long language's words never widen the document.
func _check_a_surplus_document_keeps_its_width() -> void:
	await _draft([[FinanceDraft.SPENDING, "pensions", -8.0]])
	await _open(true)
	var chart := _chart()
	var names: Array = chart.side_names()
	if not names.any(func(n: Array) -> bool: return String(n[0]).begins_with("Surplus")):
		_fail("premise: the bill does not end in surplus (%s)" % [names])
	var font := chart.get_theme_font("font", UiTheme.MICRO)
	var fs := chart.get_theme_font_size("font_size", UiTheme.MICRO)
	var from := 0.0
	for side in names:
		var wide := font.get_string_size(String(side[0]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if float(side[1]) < from - 0.5 or float(side[1]) + wide > chart.size.x + 0.5:
			_fail("the scale's side name '%s' at %s runs into its neighbour or off the chart (%s)" % [side[0], side[1], chart.size.x])
		from = float(side[1]) + wide
	var unit := _doc().find_child("SheetUnit", true, false) as Label
	if unit == null:
		_fail("the spending list's head says no unit")
		return
	var asked := _doc().get_combined_minimum_size().x
	var said := unit.text
	unit.text = said.repeat(12)
	await _frames(2)
	if _doc().get_combined_minimum_size().x > asked + 0.5:
		_fail("a long unit widens the document: it asks %s px, was %s" % [_doc().get_combined_minimum_size().x, asked])
	unit.text = said
	await _frames(2)
	if unit.size.x + 0.5 < font.get_string_size(said, HORIZONTAL_ALIGNMENT_LEFT, -1, unit.get_theme_font_size("font_size")).x * 0.8:
		_fail("premise: the unit is cut in English (%s px)" % unit.size.x)
	_named("SheetClose").pressed.emit()
	await _frames(2)


func _check_a_pending_decision_keeps_the_hold() -> void:
	await _two()
	await _open(false)
	_main._unseen_events = {"probe": true}
	_main._hold_for_decision()
	_named("SheetClose").pressed.emit()
	await _frames(2)
	_expect_closed("a decision waiting at the close", true)
	_main._holds._reasons.erase("decision")
	_main._unseen_events = {}
	_main._holds.by_hand()


func _check_it_hugs_and_a_long_draft_scrolls() -> void:
	await _two()
	await _open(true)
	var view: Vector2 = _main.get_viewport().get_visible_rect().size
	var short := _doc().size.y
	if not is_equal_approx(_doc().size.x, minf(1080.0, view.x - 48.0)):
		_fail("the document is %s wide, want 1080" % _doc().size.x)
	if absf(short - _doc().get_combined_minimum_size().y) > 0.5 or short > 700.0:
		_fail("the document does not hug two changes: %s tall" % short)
	_check_the_list_whole("two changes")
	if _chart().size.y + 0.5 < _chart().get_combined_minimum_size().y:
		_fail("two changes: the balance is cut (%s of %s)" % [_chart().size.y, _chart().get_combined_minimum_size().y])
	# Pass 2 T6 on #468: sections and rows are told apart by space, never by a line.
	var lines: Array = _doc().find_children("*", "ColorRect", true, false)
	if not lines.is_empty():
		_fail("two changes: %d lines in the document, want none" % lines.size())
	print("two changes: %s in %s" % [_doc().size, view])
	_named("SheetClose").pressed.emit()
	await _frames(2)
	var ns = _main._state.player()
	var rows := []
	for key in ns.spending_pct_gdp:
		rows.append([FinanceDraft.SPENDING, String(key), 0.5])
	for key in ns.tax_rates_pct:
		if float(ns.tax_rates_pct[key]) > 0.0:
			rows.append([FinanceDraft.TAX, String(key), 0.1])
	# Every line and every tax in force: more rows than the screen holds (the canvas is never shorter than 1080,
	# interface_size.gd), so the cap bites.
	await _draft(rows)
	await _open(true)
	await _frames(3)
	view = _main.get_viewport().get_visible_rect().size
	var box := _doc().get_global_rect()
	var verb := _named("SheetTable")
	if box.position.y < 39.5 or box.end.y > view.y - 39.5:
		_fail("%d changes: the document runs %s in a %s screen" % [rows.size(), box, view])
	if verb == null or not box.encloses(verb.get_global_rect()):
		_fail("a long draft: the filled verb is not on the document")
	# Six lines and a dozen taxes: the revenue list, its small changes unfolded, is the one longer than its cap.
	if _fold() != null and not _fold_is_open():
		_fold().pressed.emit()
		await _frames(3)
	var list := _list("SheetRevenue")
	var tallest := 420.0 * UiTheme.text_scale()
	if list.get_v_scroll_bar().max_value <= list.size.y or list.size.y < 200.0 or list.size.y > tallest + 0.5:
		_fail("%d changes: the revenue list does not scroll in place under its cap (%s)" % [rows.size(), list.size])
	# The scrollbar takes width from the rows: the head's sum still stands over their money.
	var side := _doc().find_child("SheetRevenue", true, false)
	var head := (side.find_child("SideSum", true, false) as Label).get_global_rect().end.x
	var first := (side.find_child("Money", true, false) as Label).get_global_rect().end.x
	if absf(head - first) > 1.0:
		_fail("a scrolling list: the head's sum ends at %s, the rows' money at %s" % [head, first])
	# A taller balance takes its room from the lists: the verbs stay on the screen.
	var capped := list.size.y
	_chart().custom_minimum_size.y += 300.0
	await _frames(4)
	box = _doc().get_global_rect()
	if list.size.y >= capped or box.end.y > view.y - 39.5 or not box.encloses(_named("SheetTable").get_global_rect()):
		_fail("a taller balance: the list is %s (was %s) and the document runs %s in a %s screen" % [list.size.y, capped, box, view])
	_fold().pressed.emit()  # the document keeps a fold as the reader left it: shut again for the next leg
	await _frames(2)
	_named("SheetClose").pressed.emit()
	await _frames(2)


## The author's "not aligned" on #478: the month and the vote's date read on one baseline, and so do the three heads
## under the balance with their sums, the vote's redrawn ones too.
func _check_the_lines_stand_level() -> void:
	await _two()
	await _open(true)
	var date: Node = _doc().find_child("SheetDate", true, false)
	_expect_one_baseline("the header", [_doc().find_child("SheetTitle", true, false),
		date.find_children("*", "Label", true, false)[0] if date != null else null])
	for leg in ["as opened", "the force box ticked and unticked"]:
		var heads: Array = [_doc().find_child("SheetVoteHead", true, false)]
		for side in ["SheetSpending", "SheetRevenue"]:
			var list: Node = _doc().find_child(side, true, false)
			for part in ["SheetCount", "SideSum"]:
				heads.append(list.find_child(part, true, false))
		heads.append(_doc().find_child("SheetUnit", true, false))
		_expect_one_baseline("the three heads, %s" % leg, heads)
		for ticked in [true, false]:
			(_doc().find_child("Force", true, false) as CheckBox).button_pressed = ticked
			await _frames(3)
	_named("SheetClose").pressed.emit()
	await _frames(2)


func _expect_one_baseline(leg: String, labels: Array) -> void:
	if labels.has(null):
		_fail("%s: a label is missing (%s)" % [leg, labels])
		return
	var at: Array = labels.map(_baseline)
	if at.max() - at.min() > 1.0:
		_fail("%s: the baselines stand at %s (%s)" % [leg, at, labels.map(func(l: Label) -> String: return l.text)])


## Where a one-line label's letters stand, on the screen.
func _baseline(label: Label) -> float:
	var font := label.get_theme_font("font")
	var px := label.get_theme_font_size("font_size")
	var box := label.get_theme_stylebox("normal")
	var rect := label.get_global_rect()
	var top := rect.position.y + box.get_margin(SIDE_TOP)
	var tall := rect.size.y - box.get_margin(SIDE_TOP) - box.get_margin(SIDE_BOTTOM)
	var line := font.get_ascent(px) + font.get_descent(px)
	match label.vertical_alignment:
		VERTICAL_ALIGNMENT_CENTER:
			top += (tall - line) * 0.5
		VERTICAL_ALIGNMENT_BOTTOM:
			top += tall - line
	return top + font.get_ascent(px)


## Design's gate on #478. In a list every sum that prints more than zero wears its side's tone, under 50 m too; a
## remove mark's cross is drawn from a 20 px icon in the same 30 px square; the folded row's target is its whole row, in
## the text tone; a list's head starts where its rows do, its unit at the head's size.
func _check_the_list_reads_as_designed() -> void:
	await _draft([[FinanceDraft.SPENDING, "health", 1.5], [FinanceDraft.TAX, "vat", 2.0],
		[FinanceDraft.TAX, "capital_gains", 0.1], [FinanceDraft.TAX, "alcohol_duty", -0.1]])
	await _open(true)
	var fold := _fold()
	fold.pressed.emit()
	await _frames(3)
	var small := {}
	for side in ["SheetSpending", "SheetRevenue"]:
		var list: Node = _doc().find_child(side, true, false)
		var ends := []
		for part in ["SideSum", "Money", "FoldSum"]:
			for sum: Label in list.find_children(part, "Label", true, false):
				ends.append(sum.get_global_rect().end.x)
				var want := UiTheme.GOOD_TEXT if sum.text.begins_with("+") else UiTheme.BAD_TEXT
				if String(sum.theme_type_variation) != want:
					_fail("%s: '%s' wears '%s', want %s" % [side, sum.text, sum.theme_type_variation, want])
				if sum.text.ends_with("\u00a0m\u00a0€"):
					small[sum.text.left(1)] = true
		if ends.size() < 2 or ends.max() - ends.min() > 1.0:
			_fail("%s: the money does not end on one edge (%s)" % [side, ends])
		var head := list.find_child("SheetCount", true, false) as Label
		var first := list.find_children("Name", "Label", true, false)[0] as Label
		if absf(head.get_global_rect().position.x - first.get_global_rect().position.x) > 0.5:
			_fail("%s: the head starts at %s, its rows at %s" % [side, head.get_global_rect().position.x, first.get_global_rect().position.x])
		var unit := list.find_child("SheetUnit", true, false) as Label
		if unit != null and unit.get_theme_font_size("font_size") != head.get_theme_font_size("font_size"):
			_fail("%s: the unit is %d px beside a %d px head" % [side, unit.get_theme_font_size("font_size"), head.get_theme_font_size("font_size")])
	if not (small.has("+") and small.has("\u2212")):
		_fail("premise: no gain and loss under a tenth of a billion on show (%s)" % [small.keys()])
	var square := 30.0 * UiTheme.text_scale()
	for mark: Button in _crosses():
		var pad := mark.get_theme_stylebox("normal").get_minimum_size()
		if not mark.size.is_equal_approx(Vector2(square, square)) or mark.icon.get_width() != roundi(20.0 * UiTheme.text_scale()):
			_fail("a remove mark is %s with a %d px icon, want %s with 20" % [mark.size, mark.icon.get_width(), square])
		# At 90 % text the square is 27 px and the icon 18: it still holds, so the money's edge does not move.
		if maxf(pad.x, pad.y) + roundi(20.0 * 0.9) > 30.0 * 0.9:
			_fail("a remove mark's margins (%s) leave no room for its icon at 90 %% text" % pad)
	var row := fold.get_parent() as Control
	if fold.size.y < row.size.y - 0.5 or fold.size.y < square - 0.5:
		_fail("the folded row's target is %s tall in a %s px row" % [fold.size.y, row.size.y])
	if absf(fold.get_global_rect().position.x - (row.get_global_rect().position.x)) > 0.5:
		_fail("the folded row's target does not start with its row")
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		if not fold.get_theme_color(state).is_equal_approx(UiTheme.TEXT):
			_fail("the folded row's words are %s on %s, want the text tone" % [fold.get_theme_color(state), state])
	var ground := fold.get_theme_stylebox("hover") as StyleBoxFlat
	if ground == null or ground.expand_margin_left > RingScroll.ROOM:
		_fail("the folded row has no ground under the pointer, or one its scroll cuts (%s)" % [ground.expand_margin_left if ground != null else null])
	fold.pressed.emit()  # kept across documents: shut again
	await _frames(2)
	_named("SheetClose").pressed.emit()
	await _frames(2)


## The document's balance as it stands now.
func _chart() -> Control:
	return _doc().find_child("SheetBalance", true, false) as Control


## A side's scrolling list, by the side's node name.
func _list(side: String) -> ScrollContainer:
	return _doc().find_child(side, true, false).find_child("SheetList", true, false) as ScrollContainer


func _fold() -> BaseButton:
	return _doc().find_child("FoldRow", true, false) as BaseButton


## Pass 2 T4 on #468: the folded row the reader opened stays open when a change is taken out.
func _check_an_open_fold_survives_a_remove() -> void:
	await _draft([[FinanceDraft.SPENDING, "health", 1.5], [FinanceDraft.TAX, "vat", 2.0],
		[FinanceDraft.TAX, "capital_gains", 0.1], [FinanceDraft.TAX, "alcohol_duty", 0.1]])
	await _open(true)
	if not _fold_is_open():
		_fold().pressed.emit()
		await _frames(2)
	if not _fold_is_open():
		_fail("premise: the document's folded row does not open")
	_crosses()[0].pressed.emit()
	await _frames(3)
	if not _fold_is_open():
		_fail("taking a change out folded the open row again")
	else:
		_fold().pressed.emit()
		await _frames(2)
	_named("SheetClose").pressed.emit()
	await _frames(2)


## Open reads ▾ and shows every remove mark.
func _fold_is_open() -> bool:
	return _fold() != null and String(_fold().get("text")).begins_with("▾") and _shown_crosses().size() == _crosses().size()


func _shown_crosses() -> Array:
	return _crosses().filter(func(b: Control) -> bool: return b.is_visible_in_tree())


## With room to spare, each list shows every row: no bar, nothing cut.
func _check_the_list_whole(leg: String) -> void:
	for side in ["SheetSpending", "SheetRevenue"]:
		var list := _list(side)
		var rows: Control = list.get_child(0)
		if list.size.y + 0.5 < rows.get_combined_minimum_size().y:
			_fail("%s: %s is cut (%s of %s)" % [leg, side, list.size.y, rows.get_combined_minimum_size().y])


## Every arrow, from every button of the document, lands in the document: Godot gives an unpinned one to the closest
## control in that direction, which may be one under the dim.
func _check_the_arrows_stay_inside(leg: String) -> void:
	for start in _doc().find_children("*", "BaseButton", true, false).filter(func(b) -> bool: return b.is_visible_in_tree()):
		for key in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
			(start as Control).grab_focus()
			for down in [true, false]:
				var event := InputEventKey.new()
				event.keycode = key
				event.physical_keycode = key
				event.pressed = down
				root.push_input(event)
			var at := root.gui_get_focus_owner()
			if at == null or not _doc().is_ancestor_of(at):
				_fail("%s: %s from '%s' leaves the document for %s" % [leg, OS.get_keycode_string(key), start.get("text"),
					at.name if at != null else "nothing"])
				return
			# Nor does it stand still, or land on what a shut fold hides.
			if at == start or not at.is_visible_in_tree():
				_fail("%s: %s from '%s' %s" % [leg, OS.get_keycode_string(key), start.get("text"),
					"goes nowhere" if at == start else "lands on a hidden %s" % at.name])
				return


## Tab walks every remove mark on show, the fold, the box and the verbs, and never leaves the document.
func _check_the_keyboard_stays_inside() -> void:
	# Two big changes and two under 50 m: the revenue list folds the small two into a row the keyboard reaches.
	await _draft([[FinanceDraft.SPENDING, "health", 1.5], [FinanceDraft.TAX, "vat", 2.0],
		[FinanceDraft.TAX, "capital_gains", 0.1], [FinanceDraft.TAX, "alcohol_duty", 0.1]])
	await _open(true)
	var fold := _fold()
	if fold == null or not fold.is_visible_in_tree():
		_fail("two changes under 50 m made no folded row in the document's list")
		return
	if _crosses().size() != 4 or _shown_crosses().size() != 2:
		_fail("shut: %d remove marks, %d on show, want 4 and 2" % [_crosses().size(), _shown_crosses().size()])
	if _main.get_viewport().gui_get_focus_owner() != _named("SheetTable"):
		_fail("the document opens with the keyboard off its filled verb")
		return
	var others: Array = [_named("SheetCross"), _named("SheetDiscard"), _named("SheetClose"), _doc().find_child("Force", true, false), fold]
	if (fold.get_node(fold.focus_next) as Control).is_visible_in_tree():
		_fail("premise: no hidden mark stands in the keyboard's ring after the shut fold")
	_check_tab_reaches("shut", _shown_crosses() + others)
	_check_the_arrows_stay_inside("as opened")
	fold.grab_focus()
	fold.pressed.emit()
	await _frames(3)
	var view: Vector2 = _main.get_viewport().get_visible_rect().size
	if _shown_crosses().size() != 4 or _doc().get_global_rect().end.y > view.y - 39.5:
		_fail("unfolded in the document: %d marks on show, the document ends at %s" % [_shown_crosses().size(), _doc().get_global_rect().end.y])
	_check_tab_reaches("unfolded", _crosses() + others)
	_check_the_arrows_stay_inside("with the small changes unfolded")
	(_doc().find_child("Force", true, false) as CheckBox).button_pressed = true  # rebuilds the verbs
	await _frames(2)
	_check_the_arrows_stay_inside("with the force box ticked")
	_named("SheetClose").pressed.emit()
	await _frames(2)


func _check_tab_reaches(leg: String, wanted: Array) -> void:
	var at := _named("SheetTable") as Control
	var seen: Array = [at]
	for i in 20:
		at = at.find_next_valid_focus()
		if at == null or seen.has(at):
			break
		seen.append(at)
		if not _doc().is_ancestor_of(at) or not at.is_visible_in_tree():
			_fail("%s: Tab leaves the document, or what shows of it, for %s" % [leg, at.name])
			break
	for node in wanted:
		if not seen.has(node):
			_fail("%s: Tab does not reach %s" % [leg, node.name if node != null else "<missing>"])


## The focus ring is drawn 2 px outside a link button: no scroll area round a remove mark or the chart's folded row
## may cut it, in the document or on the rail (shown with the inbox away), with a list that fits and one that scrolls,
## walking down it and back up.
func _check_the_focus_rings_are_whole() -> void:
	var ns = _main._state.player()
	var long_draft := []
	for key in ns.spending_pct_gdp:
		long_draft.append([FinanceDraft.SPENDING, String(key), 0.5])
	for key in ns.tax_rates_pct:
		if float(ns.tax_rates_pct[key]) > 0.0:
			long_draft.append([FinanceDraft.TAX, String(key), 0.1])
	var short_draft := [[FinanceDraft.SPENDING, "health", 1.5], [FinanceDraft.TAX, "capital_gains", 0.1], [FinanceDraft.TAX, "alcohol_duty", 0.1]]
	_main._hud.inbox.slide_out()
	_main._hud.inbox.hide()
	for leg in [["short", short_draft], ["long", long_draft]]:
		await _draft(leg[1])
		await _check_the_rings_of("the rail, %s draft" % leg[0], _page().rail())
		await _open(true)
		await _frames(3)
		await _check_the_rings_of("the document, %s draft" % leg[0], _doc())
		_fold().pressed.emit()
		await _frames(3)
		await _check_the_rings_of("the document unfolded, %s draft" % leg[0], _doc())
		_fold().pressed.emit()  # kept across documents: shut again for the next draft
		await _frames(2)
		_named("SheetClose").pressed.emit()
		await _frames(2)


func _check_the_rings_of(leg: String, host: Node) -> void:
	var links: Array = host.find_children("*", "BaseButton", true, false).filter(
		func(b) -> bool: return b.is_visible_in_tree() and (b.name == &"FoldRow" or b.has_meta("drop")))
	# The rail's chart is put away in the fixed sheet (finance_fixed.gd's two bars say it): its marks alone stand there.
	if links.size() < 2 or (host == _doc() and not links.any(func(b) -> bool: return b.name == &"FoldRow")):
		_fail("premise: %s has %d marks and folds and no folded row among them" % [leg, links.size()])
		return
	var back: Array = links.duplicate()
	back.reverse()
	for link: Control in links + back:
		link.grab_focus()
		await _frames(2)
		var ring := link.get_global_rect().grow(2.0)
		var up: Node = link.get_parent()
		while up is Control:
			if (up as Control).clip_contents and not (up as Control).get_global_rect().grow(0.5).encloses(ring):
				_fail("%s: the ring round '%s' %s is cut by %s %s" % [leg, link.get("text"), ring, up.get_class(), (up as Control).get_global_rect()])
				break
			up = up.get_parent()


func _check_a_load_keeps_the_loads_clock() -> void:
	await _two()
	await _open(false)
	var error := SaveManager.save_game(_main._state, _main._clock, SLOT)
	if error != "":
		_fail("premise: could not save: %s" % error)
		return
	var old = _main
	_main = _main._on_load_requested(SLOT)
	await _frames(4)
	SaveManager.delete_slot(SLOT)
	if _main == old:
		_fail("premise: the load did not rebuild the game")
		return
	if not _main._clock.paused:
		_fail("a load with the document open did not leave the loaded clock paused")
	if _doc().visible or _main._stack.top() >= ScreenStack.SCENE:
		_fail("a load carried the document into the loaded game")


func _fail(message: String) -> void:
	_failures.append(message)
	push_error("FAIL: " + message)
