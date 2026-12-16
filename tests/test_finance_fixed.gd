extends SceneTree

## The Books page's fixed sheet (direction B, part 1): the picked row opens beside the list and no row moves; every
## control the row's editor had is in the sheet; the list's bar and the sheet's lever are one draft; a row without its
## paragraph says its summary; no standing sentence explains the screen; and the sheet gives way where it has no room.
## Run: godot --headless --path . --script res://tests/test_finance_fixed.gd

const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const FinancesPanel = preload("res://src/ui/finances_panel.gd")
const FinanceDraft = preload("res://src/ui/finance_draft.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")
const FinanceFixed = preload("res://src/ui/finance_fixed.gd")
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
	await _check_the_narrowest()
	await _check_the_go()
	await _check_the_autumn()
	await _check_no_room()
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


## On a 1080 screen the sheet is its narrowest: no row's controls may widen it, or the list beside it would shift.
func _check_the_narrowest() -> void:
	await _at(1920, 1080)
	var rail: Control = _panel.rail()
	for scale in [1.0, 0.9]:
		UiTheme.set_text_scale(scale)
		_host.theme = UiTheme.build()
		await _frames(12)
		for id: String in _ids():
			_panel._on_open(id)
			await _frames(4)
			if absf(rail.size.x - _fixed.wide) > 1.0:
				_fail("at 1080, text %d, %s widens the sheet to %.0f px, past %.0f" % [roundi(scale * 100), id, rail.size.x, _fixed.wide])
	UiTheme.set_text_scale(1.0)
	_host.theme = UiTheme.build()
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


func _fail(message: String) -> void:
	_failures.append(message)
