extends SceneTree

## The Books page's fixed sheet (direction B, part 1): the picked row opens beside the list and no row moves; every
## control the row's editor had is in the sheet; the list's bar and the sheet's lever are one draft; a row without its
## paragraph says its summary; no standing sentence explains the screen; and the sheet gives way where it has no room.
## Run: godot --headless --path . --script res://tests/test_finance_fixed.gd

const Click = preload("res://tests/click.gd")
const LedgerBox = preload("res://src/ui/ledger_box.gd")
const RowSnap = preload("res://src/ui/row_snap.gd")
const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const FinancesPanel = preload("res://src/ui/finances_panel.gd")
const FinanceDraft = preload("res://src/ui/finance_draft.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")
const FinanceFixed = preload("res://src/ui/finance_fixed.gd")
const FinancePlace = preload("res://src/ui/finance_place.gd")
const FinanceRows = preload("res://src/ui/finance_rows.gd")
const FinanceStrip = preload("res://src/ui/finance_strip.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const FinanceSectors = preload("res://src/ui/finance_sectors.gd")
const Strings = preload("res://src/ui/strings.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const WindowManager = preload("res://src/ui/window_manager.gd")

var _failures: Array[String] = []
var _loader
var _state
var _host: Control
var _manager
var _panel
var _fixed: FinanceFixed


func _init() -> void:
	_loader = DataLoader.new()
	_loader.load_all()
	_state = GameState.new_game(_loader, "FRA")
	_run.call_deferred()


func _run() -> void:
	_host = Control.new()
	_host.theme = UiTheme.build()
	root.add_child(_host)
	_manager = WindowManager.new()
	_host.add_child(_manager)
	_panel = FinancesPanel.new()
	_manager.register("finances", "Finances", _panel)
	_panel.setup(_state, _loader)
	_manager.set_aside("finances", _panel.rail())
	_fixed = _panel.rail().fixed
	_check_the_fit()
	_check_about()
	await _at(2560, 1440)
	_manager.open("finances")
	await _frames(12)
	_check_the_shape()
	await _check_no_row_moves()
	await _check_every_lever()
	await _check_one_draft()
	_check_no_standing_sentence()
	await _check_the_bars_follow_the_draft()
	await _check_the_undecided_hover()
	await _check_a_still_sheet_lays_nothing()
	await _check_the_narrowest()
	await _check_the_bar_goes()
	await _check_a_passing_overflow()
	await _check_the_go()
	await _check_enter_lets_go()
	await _check_a_month_turns_under_a_left_focus()
	await _check_no_other_figure_takes_the_keyboard()
	await _check_the_share_drag_ends()
	await _check_the_autumn()
	await _check_no_room()
	await _check_the_inbox_keeps_the_hand()
	await _check_the_head_follows_the_text()
	for line in _failures:
		printerr("FAIL: " + line)
	print("test_finance_fixed: %s" % ("OK" if _failures.is_empty() else "%d failures" % _failures.size()))
	quit(0 if _failures.is_empty() else 1)


func _at(width: int, height: int) -> void:
	root.size = Vector2i(width, height)
	_host.size = Vector2(width, height)
	_manager.size = Vector2(width, height)
	await _frames(12)


func _frames(count: int) -> void:
	for _i in count:
		await process_frame


## The workspace widths the game gives Books: 1080 with the inbox open, without it, and 2K with the inbox open.
func _check_the_fit() -> void:
	if FinanceFixed.width_in(1240.0) != 0.0:
		_fail("the sheet fits beside the list at 1080 with the inbox open")
	var narrow := FinanceFixed.width_in(1652.0)
	if narrow < FinanceFixed.LEAST or 1652.0 - narrow - UiTheme.GAP_PANE < FinanceFixed.LIST_MIN:
		_fail("at 1080 with the inbox away the sheet is %.0f wide" % narrow)
	var wide := FinanceFixed.width_in(1907.0)
	if wide < FinanceFixed.ROOMY or wide > FinanceFixed.MOST:
		_fail("at 2K the sheet is %.0f wide" % wide)


func _check_about() -> void:
	var row := {"id": "vat", "about": "What it is.", "summary": "Short."}
	if Strings.row_about("taxes", "vat", row) != "What it is.":
		_fail("a tax's paragraph reads '%s'" % Strings.row_about("taxes", "vat", row))
	row.erase("about")
	if Strings.row_about("taxes", "vat", row) != "Short.":
		_fail("a tax with no paragraph (an older save's library) reads '%s', not its summary" % Strings.row_about("taxes", "vat", row))
	if Strings.row_about("domains", "health", {}) != "":
		_fail("a line with neither text invents one")


func _check_the_shape() -> void:
	if not _fixed.on() or not _fixed.is_visible_in_tree() or _panel.rail().is_folded():
		_fail("no fixed sheet at 2K (wide %.0f, folded %s)" % [_fixed.wide, _panel.rail().is_folded()])
		return
	if _panel._head_sheet.visible or _panel.rail()._head.visible or _panel.rail()._fall.visible:
		_fail("the page's head, the rail's title or its chart stands beside the sheet that says the same")
	# The books, the picked row, the two years, the changes: the order they read in.
	var order := [_fixed.standing.deficit, _fixed.standing.balance, _fixed._picked, _fixed.standing.title, _panel.rail()._changes]
	for i in order.size() - 2:
		if (order[i] as Control).global_position.y >= (order[i + 1] as Control).global_position.y:
			_fail("the sheet's part %d stands after the next" % i)
	# With nothing drafted: no change list, and the sheet opens on a row (the income tax, the picture's).
	if _panel.rail()._changes.visible or _fixed._tail.visible:
		_fail("with nothing drafted the sheet lists changes")
	if _named("PickedName") == null or _named("Box") == null or _panel._ctx["open"] != "tax_rates_pct:income":
		_fail("the sheet opens on '%s'" % _panel._ctx["open"])
	if not _fixed.roomy() or _fixed.standing.title.get_theme_font_size("font_size") <= UiTheme.SIZE_SMALL or _panel._table.theme == null:
		_fail("at 2K the sheet's caption is %d px, the list's text its usual size" % _fixed.standing.title.get_theme_font_size("font_size"))
	if _fixed.standing.title.get_theme_color("font_color") != _panel.get_theme_color("font_color", UiTheme.CAPTION):
		_fail("the larger type changed the sheet's colours")


func _names() -> Array:
	var out := []
	for box in [_panel._spending_box, _panel._revenue_box]:
		out.append_array(box.find_children("RowName", "Button", true, false))
	return out


func _named(node_name: String) -> Control:
	return _fixed.find_child(node_name, true, false) as Control


## The rows a rate sets.
func _ids() -> Array:
	return _panel._ctx["rows"].keys().filter(func(id) -> bool: return _panel._ctx["rows"][id]["channel"] != "")


## Every row of the list picked in turn: the same nodes stand at the same place, only the picked row is outlined.
func _check_no_row_moves() -> void:
	var names := _names()
	if names.size() < 10:
		_fail("premise: the list has %d rows to pick" % names.size())
	var places := names.map(func(n) -> Rect2: return n.get_global_rect())
	var table := (_panel._table as Control).get_global_rect()
	for name: Button in names:
		var id := String(name.get_meta("row"))
		name.pressed.emit()
		await _frames(3)
		var now := _names()
		if now != names:
			_fail("picking %s rebuilt the list" % id)
			return
		for i in names.size():
			if not (names[i] as Control).get_global_rect().is_equal_approx(places[i]):
				_fail("picking %s moved %s from %s to %s" % [id, names[i].get_meta("row"), places[i], names[i].get_global_rect()])
				return
		if (_panel._table as Control).get_global_rect() != table:
			_fail("picking %s moved the list itself" % id)
		var down: Array = _panel._ctx["rows"].keys().filter(func(row) -> bool: return _panel._ctx["rows"][row]["bar"].picked)
		if down != [id] or name.theme_type_variation != ControlStyle.ROW_NAME_ON:
			_fail("with %s picked, %s are outlined" % [id, down])
		if _panel._table.find_child("Box", true, false) != null:
			_fail("picking %s opened a lever inside the list" % id)
	# Pressed again it stays picked: the sheet never goes blank under the player.
	var last: Button = names[0]
	for _i in 2:
		last.pressed.emit()
		await _frames(2)
	if _panel._ctx["open"] != String(last.get_meta("row")) or _named("Box") == null:
		_fail("a second press on the picked row let it go")
	# A new day builds the rows again: the same places, the lever still the sheet's alone.
	_panel.mark_dirty()
	await _frames(6)
	var again := _names()
	if _panel._table.find_child("Box", true, false) != null or _named("Box") == null or again.size() != places.size():
		_fail("the books rebuilt put the picked row's lever in the list")
		return
	for i in again.size():
		if not (again[i] as Control).get_global_rect().is_equal_approx(places[i]):
			_fail("the books rebuilt with a row picked moved %s" % again[i].get_meta("row"))
			return


## On a 1080 screen the sheet is its narrowest: no row's controls may widen it, or the list beside it would shift, at
## either text size and in a language a third longer.
func _check_the_narrowest() -> void:
	await _at(1920, 1080)
	var rail: Control = _panel.rail()
	ProjectSettings.set_setting("internationalization/pseudolocalization/expansion_ratio", 0.35)
	for look in [[1.0, false], [0.9, false], [1.0, true], [0.9, true]]:
		TranslationServer.pseudolocalization_enabled = look[1]
		TranslationServer.reload_pseudolocalization()
		UiTheme.set_text_scale(look[0])
		_host.theme = UiTheme.build()
		_panel._stamp = ""  # the foot's words change language with the rest
		_panel.mark_dirty()
		await _frames(12)
		for id: String in _ids():
			_panel._on_open(id)
			await _frames(4)
			if absf(rail.size.x - _fixed.wide) > 1.0:
				_fail("at 1080, text %d, pseudo %s, %s widens the sheet to %.0f px, past %.0f" % [roundi(look[0] * 100), look[1], id, rail.size.x, _fixed.wide])
		if _fixed.standing.title.text.begins_with("[") != look[1]:
			_fail("premise: the sheet reads '%s', pseudo %s" % [_fixed.standing.title.text, look[1]])
		# In these words the income tax's text comes out shorter beside the bar than without it, so at some heights (948 when
		# written) it overflows without its bar and fits with it: the bar has to settle.
		if look == [1.0, true]:
			_panel._on_open("tax_rates_pct:income")
			await _at(1920, 880)
			for tall in range(936, 960):
				await _at(1920, tall)
				var modes := {}
				for _still in 4:
					await _frames(1)
					modes[rail._scroll.scroll.vertical_scroll_mode] = true
				if modes.size() > 1:
					_fail("at %d px high the sheet's bar comes and goes" % tall)
			await _at(1920, 1080)
	TranslationServer.pseudolocalization_enabled = false
	TranslationServer.reload_pseudolocalization()
	UiTheme.set_text_scale(1.0)
	_host.theme = UiTheme.build()
	_panel._open_id = ""
	_panel._stamp = ""
	_panel.mark_dirty()
	await _at(2560, 1440)


## At 1080 the sheet's scroll bar takes its 20 px only where there is something to scroll, whatever came before: the draft
## grows a row at a time past the sheet's foot and comes back. Then the bar stays as it is.
func _check_the_bar_goes() -> void:
	await _at(1920, 1080)
	var scroll: ScrollContainer = _panel.rail()._scroll.scroll
	var ids := _ids()
	var seen := {true: 0, false: 0}
	for open: String in ["tax_rates_pct:income", "spending_pct_gdp:health"]:
		_panel._on_open(open)
		for i in 2 * ids.size():
			var id: String = ids[i if i < ids.size() else 2 * ids.size() - 1 - i]
			var channel := id.get_slice(":", 0)
			var key := id.get_slice(":", 1)
			var live: float = _panel._draft.live(channel, key)
			_panel._draft.set_value(channel, key, live + 0.5 if i < ids.size() else live)
			_panel._on_moved()
			await _frames(8)
			var mode := scroll.vertical_scroll_mode
			var bar := scroll.get_v_scroll_bar()
			var scrolls := bar.max_value > bar.page + 0.5
			seen[scrolls] += 1
			if (mode == ScrollContainer.SCROLL_MODE_RESERVE) != scrolls:
				_fail("%s open, change %d (%s): the bar's room is %s and the sheet %s" % [open, i, id,
					"kept" if mode == ScrollContainer.SCROLL_MODE_RESERVE else "given up", "scrolls" if scrolls else "does not scroll"])
			for _still in 3:
				await _frames(1)
				if scroll.vertical_scroll_mode != mode:
					_fail("%s open, change %d (%s): the bar still comes and goes" % [open, i, id])
	if seen[true] == 0 or seen[false] == 0:
		_fail("premise: the sheet scrolled in %d states and fitted in %d" % [seen[true], seen[false]])
	_panel._on_discard()
	_panel._open_id = ""
	_panel.mark_dirty()
	await _at(2560, 1440)


## An overflow that passes (a lower window, a rebuild) leaves no bar behind: back over the same middle and room, the bar is
## tried away again.
func _check_a_passing_overflow() -> void:
	var scroll: ScrollContainer = _panel.rail()._scroll.scroll
	var kept := []
	_panel._on_open("tax_rates_pct:income")
	for tall in [700, 1080, 700, 1080]:
		await _at(1920, tall)
		kept.append(scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_RESERVE)
	if not kept[0] or kept[1] or not kept[2]:
		_fail("premise: at 700 the sheet scrolls and at 1080 it fits, read %s" % [kept])
	if kept[3]:
		_fail("the sheet keeps its scroll bar after a passing overflow")
	# A wrap that lands a frame after the try still finds it remembered: fed by hand, no layout here is late.
	var area := RowSnap.new()
	area.scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	for need in [500, 390, 390, 420, 390]:  # too tall, tried, not wrapped yet, wrapped longer, back beside the bar
		area.settle_bar(need, 400)
	if area.scroll.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_RESERVE:
		_fail("a wrap a frame late sends the bar round again")
	area.scroll.free()
	area.free()
	_panel._open_id = ""
	_panel.mark_dirty()
	await _at(2560, 1440)


## Every control the row's editor had, on the sheet: the exact box and a slider that writes the draft, the brackets, the
## sectors, who it is for, the price of a step, the paragraph and the rate's meaning on the hover.
func _check_every_lever() -> void:
	var ns = _state.player()
	var sectored := 0
	for id: String in _ids():
		_panel._on_open(id)
		await _frames(2)
		var channel := id.get_slice(":", 0)
		var key := id.get_slice(":", 1)
		var editor = _panel._editor
		if not _fixed.is_ancestor_of(editor) or _named("Box") == null or _named("PickedName").text == "":
			_fail("%s has no name or exact box on the sheet" % id)
			continue
		var slider: HSlider = editor._slider
		if not _fixed.is_ancestor_of(slider) or not slider.editable:
			_fail("%s has no slider of its own on the sheet" % id)
			continue
		var before: float = _panel._draft.value(channel, key)
		slider.value += slider.step * (1.0 if slider.value + slider.step <= editor._hi else -1.0)
		if is_equal_approx(_panel._draft.value(channel, key), before):
			_fail("%s: the sheet's slider does not move the draft" % id)
		_panel._draft.revert()
		if editor._who.get_child_count() == 0:
			_fail("%s: the sheet does not say who it is for" % id)
		if channel == FinanceDraft.SPENDING and (_named("About") == null or (_named("About") as Label).text != String(_loader.domains[key]["about"])):
			_fail("%s: its paragraph is not on the sheet" % id)
		if channel == FinanceDraft.SPENDING:
			if FinanceSectors.has_sectors(_loader, key):
				sectored += 1
				if editor._tile == null or not _fixed.is_ancestor_of(editor._tile):
					_fail("%s: its sectors are not on the sheet" % id)
			continue
		var tax: Dictionary = ns.tax_library[key]
		if _named("About") == null or (_named("About") as Label).text != String(tax["about"]):
			_fail("%s: its paragraph is not on the sheet" % id)
		var avoided := float(tax["erosion"]) >= 0.5
		for hover: String in [_named("Box").tooltip_text, slider.tooltip_text]:
			if not hover.begins_with(String(tax["rate_meaning"])) or hover.contains("avoidance") != avoided:
				_fail("%s (erosion %s): the rate's hover reads '%s'" % [id, tax["erosion"], hover])
		if (_named("BracketsBox") != null) != (key == "income"):
			_fail("%s: the brackets are %s" % [id, "there" if _named("BracketsBox") != null else "missing"])
	if sectored == 0:
		_fail("premise: no line has sectors")
	_panel.mark_dirty()
	await _frames(4)


## One draft: the list's bar moves the sheet's lever, the sheet's moves the list's figure, and neither rebuilds the list.
func _check_one_draft() -> void:
	var id := FinanceRows.row_id(FinanceDraft.TAX, "vat")
	_panel._on_open(id)
	await _frames(3)
	var names := _names()
	var bar: HSlider = _panel._ctx["rows"][id]["bar"]
	var lever_at: float = _panel._editor._slider.global_position.y
	bar.value += 2.0
	await _frames(3)
	var value: float = _panel._draft.value(FinanceDraft.TAX, "vat")
	if not is_equal_approx(_panel._editor._slider.value, value) or not (_named("Box") as LineEdit).text.begins_with(str(int(value))):
		_fail("the list's bar is at %s, the sheet's lever at %s, its box at '%s'" % [value, _panel._editor._slider.value, (_named("Box") as LineEdit).text])
	_panel._editor._slider.value -= 1.0
	await _frames(3)
	if not is_equal_approx(bar.shown, _panel._draft.value(FinanceDraft.TAX, "vat")):
		_fail("the sheet's lever is at %s, the list's grip at %s" % [_panel._draft.value(FinanceDraft.TAX, "vat"), bar.shown])
	if _names() != names:
		_fail("a drag rebuilt the list")
	if not is_equal_approx(_panel._editor._slider.global_position.y, lever_at):
		_fail("the first change moved the sheet's lever from %s to %s under the hand" % [lever_at, _panel._editor._slider.global_position.y])
	if not _panel.rail()._changes.visible or not _panel.rail()._table.is_visible_in_tree():
		_fail("with a change drafted the bill is not under the books")
	# The row's own money and the balance are one sum with two signs for a line, one sign for a tax.
	_panel._draft.set_value(FinanceDraft.SPENDING, "health", _panel._draft.live(FinanceDraft.SPENDING, "health") + 0.5)
	_panel._on_moved()
	await _frames(3)
	var line: Dictionary = _panel._ctx["rows"]["spending_pct_gdp:health"]
	if not (line["change"] as Label).text.begins_with("+") or not String(line["bar"].change_tip).begins_with("This line: +"):
		_fail("half a point more on health reads '%s', its hover '%s'" % [line["change"].text, line["bar"].change_tip])
	_panel._on_discard()
	await _frames(4)


## The billions of one of the balance's bars (0 spending, 1 revenue), the hatched gap left out.
func _billions(bar: int) -> float:
	return _fixed.standing.balance.bars[bar].reduce(func(sum: float, part) -> float: return sum + (0.0 if part.get("gap", false) else float(part["bn"])), 0.0)


## The balance's two bars hold the draft: a tax's move lengthens Revenue by what it brings, a line's Spending by what it
## costs, each alone, and what is borrowed is what is left between them.
func _check_the_bars_follow_the_draft() -> void:
	var was := [_billions(0), _billions(1)]
	for drafted in [[FinanceDraft.TAX, "vat", 1.0, 1], [FinanceDraft.SPENDING, "health", 0.5, 0]]:
		var id := FinanceRows.row_id(drafted[0], drafted[1])
		_panel._draft.set_value(drafted[0], drafted[1], _panel._draft.live(drafted[0], drafted[1]) + float(drafted[2]))
		_panel._on_moved()
		await _frames(3)
		var row: Dictionary = _panel._ctx["rows"][id]
		var moved: float = row["bar"].amount_bn - float(row["bn"])
		var side: int = drafted[3]
		if moved < 5.0 or absf(_billions(side) - was[side] - moved) > 0.01 or absf(_billions(1 - side) - was[1 - side]) > 0.01:
			_fail("%s moves its row by %.1f bn and the bars by %.1f (spending) and %.1f (revenue)" % [id, moved, _billions(0) - was[0], _billions(1) - was[1]])
		var gap: Array = _fixed.standing.balance.bars[1].filter(func(part) -> bool: return part.get("gap", false))
		if gap.size() != 1 or absf(float(gap[0]["bn"]) - (_billions(0) - _billions(1))) > 0.01:
			_fail("with %s drafted the borrowed part is %s, the bars are %.1f apart" % [id, gap, _billions(0) - _billions(1)])
		_panel._on_discard()
		await _frames(3)


## The undecided seats are the hover of the short verdict alone: a refusal in its place, or the rail with no sheet, has
## none left over from it.
func _check_the_undecided_hover() -> void:
	var verdict: Label = _panel.rail()._verdict
	var ns = _state.player()
	_panel._draft.set_value(FinanceDraft.TAX, "vat", 21.0)
	_panel._on_moved()
	await _frames(3)
	if not verdict.tooltip_text.ends_with("undecided"):
		_fail("premise: the sheet's verdict hovers '%s'" % verdict.tooltip_text)
	var held: Dictionary = ns.tabled_bill
	ns.tabled_bill = {"law_id": "some_law", "vote_year": 2026, "vote_month": 1, "vote_day": 31}
	_panel.mark_dirty()
	await _frames(4)
	if not verdict.visible or verdict.tooltip_text != "":
		_fail("a refusal, '%s', hovers '%s'" % [verdict.text, verdict.tooltip_text])
	ns.tabled_bill = held
	_panel.mark_dirty()
	await _frames(4)
	if verdict.tooltip_text == "":
		_fail("premise: the vote's verdict came back with no hover")
	await _at(1500, 1080)
	if _fixed.on() or verdict.tooltip_text != "":
		_fail("with no sheet (on %s) the rail's verdict hovers '%s'" % [_fixed.on(), verdict.tooltip_text])
	await _at(2560, 1440)
	_panel._on_discard()
	await _frames(4)


## Nothing moves, nothing is laid out again: the sheet is asked its height every frame and writes it only when it changed.
func _check_a_still_sheet_lays_nothing() -> void:
	_panel._draft.set_value(FinanceDraft.TAX, "vat", 21.0)
	_panel._on_moved()
	await _frames(30)
	var rail = _panel.rail()
	if rail._foot_row.vertical or rail._scroll.custom_minimum_size.y < 1.0:
		_fail("premise: the sheet's last line is not one line, so its frame writes nothing back")
	var asked := [0]
	var count := func() -> void: asked[0] += 1
	for part: Control in [rail._foot_row, rail._verbs, rail._scroll]:
		part.minimum_size_changed.connect(count)
		(part as Container).sort_children.connect(count)
	await _frames(10)
	if asked[0] != 0:
		_fail("a sheet nobody touches was laid out again %d times in 10 frames" % asked[0])
	for part: Control in [rail._foot_row, rail._verbs, rail._scroll]:
		part.minimum_size_changed.disconnect(count)
		(part as Container).sort_children.disconnect(count)
	_panel._on_discard()
	await _frames(4)


## The author's rule (2026-12-15): no standing sentence explains the screen.
func _check_no_standing_sentence() -> void:
	var said := ""
	for at in [_panel, _panel.rail()]:
		for label in at.find_children("*", "Label", true, false):
			said += label.text + "\n"
	for phrase in ["Pick a line", "not set here", "takes one out", "It stays on every", "The rate:", "avoidance"]:
		if said.contains(phrase):
			_fail("the page still says '%s'" % phrase)


## A goal's Go picks the row, its lever under the keyboard.
func _check_the_go() -> void:
	_panel.open_row(FinanceDraft.SPENDING, "health")
	await _frames(8)
	if root.gui_get_focus_owner() != _panel._editor._slider or not _fixed.is_ancestor_of(_panel._editor):
		_fail("the Go lands on %s" % root.gui_get_focus_owner())
	root.gui_get_focus_owner().release_focus()


## The mouse play before 0.5.4-gate.1: the rate's field kept the keyboard and its plate after Enter. Typed with the
## mouse it lets go; reached by the keyboard it hands over to its lever. On the sheet and on the row's editor.
func _check_enter_lets_go() -> void:
	var id := FinanceRows.row_id(FinanceDraft.TAX, "vat")
	for width in [2560, 1500]:
		await _at(width, 1080 if width == 1500 else 1440)
		_panel._on_open(id)
		await _frames(6)
		var box: LineEdit = _panel._editor._box
		var rest := box.theme_type_variation
		for down in [true, false]:
			Click.half(root, box, down)
		if root.gui_get_focus_owner() != box:
			_fail("premise: a click at %d does not put the keyboard in the rate's field" % width)
			continue
		await _frames(2)
		if width == 2560:
			box.mouse_entered.emit()  # the hand that clicked is still on it, as in the mouse play
			if box.theme_type_variation == rest:
				_fail("premise: the pointer resting on the sheet's field draws no plate")
		var want: float = _panel._draft.live(FinanceDraft.TAX, "vat") + 1.0
		box.text = str(want)
		_key(KEY_ENTER)
		await _frames(3)
		if not is_equal_approx(_panel._draft.value(FinanceDraft.TAX, "vat"), want):
			_fail("Enter at %d drafts %s, typed %s" % [width, _panel._draft.value(FinanceDraft.TAX, "vat"), want])
		if root.gui_get_focus_owner() != null:
			_fail("Enter at %d leaves the keyboard on %s after a click in the field" % [width, root.gui_get_focus_owner()])
		if _panel._editor._box.theme_type_variation != rest:
			_fail("Enter at %d leaves the field's plate (%s)" % [width, _panel._editor._box.theme_type_variation])
		# The keyboard's own way in: the field reached without the mouse.
		box = _panel._editor._box
		box.grab_focus()
		box.text = str(want + 1.0)
		_key(KEY_ENTER)
		await _frames(3)
		var lever: Control = _panel._editor._slider
		if root.gui_get_focus_owner() != lever:
			_fail("Enter from the keyboard at %d leaves it on %s, not the lever" % [width, root.gui_get_focus_owner()])
		var before: float = _panel._draft.value(FinanceDraft.TAX, "vat")
		_key(KEY_RIGHT)
		if _panel._draft.value(FinanceDraft.TAX, "vat") <= before:
			_fail("after Enter at %d an arrow does not move the rate" % width)
		root.gui_release_focus()
		_panel._on_discard()
		await _frames(4)
	await _at(2560, 1440)


## The mouse play before 0.5.4-gate.1: paused on 1 October, the page still showed September, because a lever had
## kept the keyboard. A focus left behind holds nothing back, and it is found again on the rebuilt page. A drag and a
## figure half typed still hold.
func _check_a_month_turns_under_a_left_focus() -> void:
	var autumn := int(_loader.nations["FRA"].finance_autumn_month)
	var month: int = _state.month
	for at: Array in [["tax_rates_pct:vat", "_slider"], ["tax_rates_pct:vat", "_box"], ["tax_rates_pct:vat", "StepUp"],
			["tax_rates_pct:income", "_brackets"], ["spending_pct_gdp:health", "amount"], ["spending_pct_gdp:health", "from"]]:
		var place: String = at[1]
		_state.month = autumn - 1
		_panel._on_open(at[0])
		_panel.mark_dirty()
		await _frames(6)
		if _named("AbolishTax") != null:
			_fail("premise: September offers to abolish a tax")
		_part(place).grab_focus()
		_state.month = autumn
		_panel.mark_dirty()
		await _frames(6)
		var put := _panel._table.find_child("NewTax", true, false) as BaseButton
		if (at[0].begins_with("tax") and _named("AbolishTax") == null) or put == null or put.disabled:
			_fail("with %s left focused the page stays on September" % place)
		# Back on the same control: on another one the next arrow or digit would change another figure.
		if root.gui_get_focus_owner() != _part(place):
			_fail("the keyboard's place (%s) is not found again: %s" % [place, root.gui_get_focus_owner()])
		if place == "_box":
			for figure in "22":
				_type(figure)
			_key(KEY_ENTER)
			if not is_equal_approx(_panel._draft.value(FinanceDraft.TAX, "vat"), 22.0):
				_fail("a rate typed in the box after the month turned is lost: %s" % _panel._draft.value(FinanceDraft.TAX, "vat"))
			_panel._on_discard()
		root.gui_release_focus()
		await _frames(4)
	_panel._on_open("tax_rates_pct:vat")
	_panel.mark_dirty()
	await _frames(6)
	var lever = _panel._editor._slider
	var box: LineEdit = _panel._editor._box
	for hand: String in ["a drag", "a figure half typed"]:
		if hand == "a drag":
			_mouse(lever, true)
		else:
			box.grab_focus()
			box.text = "1"
		_panel.mark_dirty()
		await _frames(4)
		if _panel._editor._slider != lever or _panel._editor._box != box:
			_fail("the page rebuilt under %s" % hand)
		if hand == "a drag":
			_mouse(lever, false)
		else:
			box.text = box.get_meta(LedgerBox.SHOWN_META)
		root.gui_release_focus()
		await _frames(4)
		if _panel._editor._slider == lever:
			_fail("the rebuild never came after %s" % hand)
		lever = _panel._editor._slider
		box = _panel._editor._box
	# A press is a hand at work too: rebuilt between press and release, the button never hears its click.
	await _at(1920, 1080)  # a press lands only inside the window's own 1080
	var up := _part("StepUp") as Button
	var at := up.get_global_rect().get_center()
	var before: float = _panel._draft.value(FinanceDraft.TAX, "vat")
	_press(at, true)
	if not up.is_pressed():
		_fail("premise: the press does not reach the button")
	_panel.mark_dirty()
	await _frames(4)
	_press(at, false)
	await _frames(4)
	if is_equal_approx(_panel._draft.value(FinanceDraft.TAX, "vat"), before):
		_fail("a press held over a rebuild is lost")
	_panel._on_discard()
	root.gui_release_focus()
	_state.month = month
	_panel.mark_dirty()
	await _at(2560, 1440)


func _press(at: Vector2, down: bool) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = down
	press.position = at
	press.global_position = at
	root.push_input(press, true)


## The editor's control by its member, else by its node name or the mark it wears.
func _part(part: String) -> Control:
	if part.begins_with("_"):
		return _panel._editor.get(part)
	return _panel._editor.find_children("*", "", true, false).filter(func(node) -> bool: return node.name == part or node.has_meta(part))[0]


func _type(figure: String) -> void:
	var key := InputEventKey.new()
	key.unicode = figure.unicode_at(0)
	key.keycode = key.unicode
	key.pressed = true
	root.push_input(key, true)


func _mouse(on: Control, down: bool) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = down
	press.position = on.size * 0.5
	press.global_position = on.global_position + press.position
	on._gui_input(press)


func _key(code: int) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = down
		root.push_input(key, true)


## The place found again is the same figure or none: on another the next arrow would move a tax nobody chose. And the page
## may be gone by then (quit to the menu, a load): that is a SCRIPT ERROR in the runner's eyes.
func _check_no_other_figure_takes_the_keyboard() -> void:
	var vat := FinanceRows.row_id(FinanceDraft.TAX, "vat")
	# The open editor changes row under its box, its lever and a stepper.
	for part: String in ["_box", "_slider", "StepUp"]:
		_panel._on_open(vat)
		_panel.mark_dirty()
		await _frames(6)
		_part(part).grab_focus()
		_panel._open_id = FinanceRows.row_id(FinanceDraft.TAX, "income")
		_panel.mark_dirty()
		await _frames(6)
		if _panel._editor.key != "income":
			_fail("premise: the sheet shows %s" % _panel._editor.key)
		if root.gui_get_focus_owner() != null:
			_fail("another tax's %s took the keyboard: %s" % [part, root.gui_get_focus_owner()])
		root.gui_release_focus()
	# A focused row the rebuild takes away: its group folds.
	var ns = _state.player()
	var hidden: Array = ns.tax_rates_pct.keys().filter(func(kind) -> bool: return not _panel._ctx["rows"].has(FinanceRows.row_id(FinanceDraft.TAX, kind)))
	if hidden.is_empty():
		_fail("premise: no tax is folded away")
		return
	var group := String(ns.tax_library[hidden[0]]["group"])
	_panel._toggle_group(group)
	await _frames(6)
	(_panel._ctx["rows"][FinanceRows.row_id(FinanceDraft.TAX, hidden[0])]["bar"] as Control).grab_focus()
	_panel._toggle_group(group)
	await _frames(6)
	if root.gui_get_focus_owner() != null:
		_fail("the focused row is gone and the keyboard went to %s" % root.gui_get_focus_owner())
	root.gui_release_focus()
	# The page freed before the deferred call, and between its two frames.
	for late in [false, true]:
		var page := Control.new()
		root.add_child(page)
		if late:
			FinancePlace.find(page, {"row": vat})
		else:
			FinancePlace.find.call_deferred(page, {"row": vat})
		page.free()
		await _frames(4)


## The share's drag ends with the release, and with the page's sight: drag_ended alone left a page hidden under a held
## button busy for good, and the books never rebuilt. And a verb that holds the keyboard is no place to give back.
func _check_the_share_drag_ends() -> void:
	var month: int = _state.month
	await _at(1920, 1080)  # a press lands only inside the window's own 1080
	for way: String in ["released on it", "hidden under the hand"]:
		_panel._on_open("spending_pct_gdp:health")
		_panel.mark_dirty()
		await _frames(8)
		var bar := _part("amount") as HSlider
		var at_scroll: Node = bar
		while not at_scroll is ScrollContainer:
			at_scroll = at_scroll.get_parent()
		(at_scroll as ScrollContainer).ensure_control_visible(bar)
		await _frames(4)
		var at := bar.get_global_rect().get_center()
		_press(at, true)
		if not _panel._editor.busy():
			_fail("premise: a press on the share's bar is no hand at work")
		if way == "hidden under the hand":
			_manager.close_all()
			await _frames(4)
			_manager.open("finances")
			await _frames(4)
			_press(Vector2(5, 5), false)
		else:
			_press(at, false)
		if _panel._editor.busy():
			_fail("the share's drag %s still holds the page" % way)
		_state.month = month % 12 + 1
		_panel.mark_dirty()
		await _frames(8)
		if _panel._stamp.get_slice("|", 1) != str(_state.month) or (is_instance_valid(bar) and bar.is_inside_tree()):
			_fail("the share's drag %s: the books stay on the old month" % way)
		_state.month = month
		root.gui_release_focus()
	var moving: Button = _panel._editor._tile.find_children("*", "Button", true, false).filter(func(b) -> bool: return b.has_meta(&"move"))[0]
	if FinancePlace.of(_panel._ctx, moving, _panel._editor) != null:
		_fail("a verb that holds the keyboard is given a place")
	_panel.mark_dirty()
	await _at(2560, 1440)


## The autumn's verbs: put in force, taken back, abolished and kept, all on the sheet.
func _check_the_autumn() -> void:
	_state.month = int(_loader.nations["FRA"].finance_autumn_month)
	_panel.mark_dirty()
	await _frames(4)
	(_panel._table.find_child("NewTax", true, false) as Button).pressed.emit()
	await _frames(4)
	var put: Array = _fixed.find_children("PutInForce_*", "Button", true, false)
	if put.is_empty():
		_fail("premise: no tax can be put in force in the autumn")
		return
	put[0].pressed.emit()
	await _frames(4)
	if _named("TakeBack") == null or _named("Box") == null:
		_fail("a tax put in force is not on the sheet with its way back")
	else:
		(_named("TakeBack") as Button).pressed.emit()
		await _frames(4)
	_panel._on_open(FinanceRows.row_id(FinanceDraft.TAX, "vat"))
	await _frames(3)
	if _named("AbolishTax") == null:
		_fail("no Abolish on the sheet in the autumn")
		return
	(_named("AbolishTax") as Button).pressed.emit()
	await _frames(4)
	if _named("KeepTax") == null:
		_fail("an abolished tax has no Keep it on the sheet")
	_panel._on_discard()
	await _frames(4)


## A workspace with no room for the sheet: today's page, the lever in its row, the books back in the head.
func _check_no_room() -> void:
	_panel._on_open(FinanceRows.row_id(FinanceDraft.TAX, "vat"))
	await _at(1500, 1080)
	if _fixed.on() or _fixed.visible or not _panel._head_sheet.visible:
		_fail("with no room the sheet stays (%.0f) or the head does not come back" % _fixed.wide)
	if _panel._editor == null or not _panel._table.is_ancestor_of(_panel._editor) or not _panel._head.standing.deficit.is_visible_in_tree():
		_fail("with no room the lever is not in its row")
	await _check_the_low_sheet()
	await _at(1920, 1080)
	if not _fixed.on() or not _fixed.is_ancestor_of(_panel._editor):
		_fail("with the room back the lever is not on the sheet")
	if _fixed.roomy() or _panel._table.theme != null or _fixed.standing.title.get_theme_font_size("font_size") != UiTheme.SIZE_SMALL:
		_fail("a 1080 screen's sheet is not at the usual sizes: its caption %d px" % _fixed.standing.title.get_theme_font_size("font_size"))


## The page's head is the sheet's own pieces in one row: no tile, no capitals (the author, 2026-12-15), and a first
## change moves nothing under it.
func _check_the_low_sheet() -> void:
	var low = _panel._head.standing
	for piece: Control in [low.deficit, low.debt, low.balance, low.ahead]:
		if not piece.is_visible_in_tree() or not _panel._head.get_global_rect().grow(0.5).encloses(piece.get_global_rect()):
			_fail("the low sheet at %s does not hold its piece at %s" % [_panel._head.get_global_rect(), piece.get_global_rect()])
	if not _panel._head.find_children("*", "PanelContainer", true, false).is_empty():
		_fail("a box stands in the low sheet")
	for label: Label in _panel._head.find_children("*", "Label", true, false):
		if label.uppercase or label.theme_type_variation == UiTheme.MICRO:
			_fail("the low sheet says '%s' in capitals" % label.text)
	_panel._on_discard()
	_panel._paint(_state.player())
	var strip := FinanceStrip.new()
	_host.add_child(strip)
	strip.size.x = 1200.0
	var verb := PanelKit.sized(Button.new())
	_host.add_child(verb)
	verb.text = "Table the bill"
	verb.hide()
	strip.dock([verb])
	strip.say("Finance bill", "No change yet.", "", false, false)
	await _frames(2)
	var tall := [[_panel._head.size.y, strip.get_combined_minimum_size().y]]
	_panel.shared_draft().set_value(FinanceDraft.TAX, "vat", 21.0)
	_panel._paint(_state.player())
	verb.show()
	strip.say("Finance bill", "1 change", "It carries: 296 for, 213 against.", true, false)
	await _frames(2)
	tall.append([_panel._head.size.y, strip.get_combined_minimum_size().y])
	if tall[0] != tall[1]:
		_fail("the first change moves the list: the head and the bill's line were %s px tall, then %s" % tall)
	strip.queue_free()
	_panel._on_discard()


## The inbox opening takes the sheet's room mid-draft, and closing gives it back: the picked row stays open with its draft
## and its lever keeps the keyboard, the sheet's own pick (the page's first row, never pressed) as one the player pressed.
func _check_the_inbox_keeps_the_hand() -> void:
	for pressed: String in ["tax_rates_pct:vat", ""]:
		_panel._open_id = pressed
		_panel.mark_dirty()
		await _at(1920, 1080)
		var id := String(_panel._ctx["open"])
		var key := id.get_slice(":", 1)
		_panel._editor._slider.grab_focus()
		_panel._editor._slider.value += 1.0
		await _frames(3)
		var drafted: float = _panel._draft.value(FinanceDraft.TAX, key)
		if not _fixed.on() or not _panel._draft.is_moved(FinanceDraft.TAX, key):
			_fail("premise: no draft of %s on the sheet" % id)
		for width in [1500, 1920]:
			await _at(width, 1080)
			var at := "%s at %d" % [id, width]
			if _fixed.on() != (width == 1920) or _panel._ctx["open"] != id or _panel._editor == null:
				_fail("%s: the sheet is %s, the open row '%s', its editor %s" % [at, _fixed.on(), _panel._ctx["open"], _panel._editor])
				continue
			if not (_fixed if width == 1920 else _panel._table).is_ancestor_of(_panel._editor):
				_fail("%s: the lever stayed where it was" % at)
			if not is_equal_approx(_panel._draft.value(FinanceDraft.TAX, key), drafted):
				_fail("%s: the draft went from %s to %s" % [at, drafted, _panel._draft.value(FinanceDraft.TAX, key)])
			if root.gui_get_focus_owner() != _panel._editor._slider:
				_fail("%s: the keyboard went to %s" % [at, root.gui_get_focus_owner()])
		root.gui_release_focus()
		_panel._on_discard()
		await _frames(4)
	# A hand elsewhere is left there: the switch takes no keyboard it did not drop.
	_panel._on_open("tax_rates_pct:vat")
	await _frames(4)
	var away := Button.new()
	_host.add_child(away)
	away.grab_focus()
	await _at(1500, 1080)
	if root.gui_get_focus_owner() != away:
		_fail("the layout switch took the keyboard from another control")
	away.free()
	await _at(1920, 1080)


## The bill's head is as tall as its date tag at the text size shown, not the largest one it ever had.
func _check_the_head_follows_the_text() -> void:
	await _at(1500, 1080)
	var rail = _panel.rail()
	var tall := {}
	for scale in [1.0, 0.9, 1.0]:
		UiTheme.set_text_scale(scale)
		_host.theme = UiTheme.build()
		await _frames(12)
		var head: float = rail._head.custom_minimum_size.y
		tall[scale] = head
		if absf(head - rail._date.get_combined_minimum_size().y) > 0.5:
			_fail("at text %d the head keeps %.0f px for a date of %.0f" % [roundi(scale * 100), head, rail._date.get_combined_minimum_size().y])
	if tall[0.9] >= tall[1.0]:
		_fail("premise: the date is as tall at both text sizes %s" % tall)
	await _at(1920, 1080)


func _fail(message: String) -> void:
	_failures.append(message)
