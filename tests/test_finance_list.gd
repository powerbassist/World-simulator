extends SceneTree

## The Finances list, the row IS the bar (the author's pick, 2026-12-15): one money scale for every row, taken when the
## page opens and never again under a draft; the largest row and a raise of it clear of the figures; what holds more than
## it can draw is cut; a press picks and a picked row drags; a family's hue is never a state; small taxes fold, a wanted
## one never; with every tax in force the list scrolls and the sheet beside it does not move; "+ New tax" in its month.
## Run: godot --headless --path . --script res://tests/test_finance_list.gd

const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const FinancesPanel = preload("res://src/ui/finances_panel.gd")
const FinanceList = preload("res://src/ui/finance_list.gd")
const FinanceBar = preload("res://src/ui/finance_bar.gd")
const FinanceLook = preload("res://src/ui/finance_look.gd")
const HintOnce = preload("res://src/ui/hint_once.gd")
const FinanceBooks = preload("res://src/ui/finance_books.gd")
const FinanceDraft = preload("res://src/ui/finance_draft.gd")
const FinanceAutumn = preload("res://src/ui/finance_autumn.gd")
const FinanceRows = preload("res://src/ui/finance_rows.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const WindowManager = preload("res://src/ui/window_manager.gd")

const VAT := "tax_rates_pct:vat"
const HEALTH := "spending_pct_gdp:health"

var _failures: Array[String] = []
var _loader
var _state
var _host: Control
var _manager
var _panel


func _init() -> void:
	_loader = DataLoader.new()
	_loader.load_all()
	_state = GameState.new_game(_loader, "FRA")
	HintOnce.config_path = "user://test_finance_list_hints.cfg"  # a drag here marks no real profile
	_run.call_deferred()


func _run() -> void:
	_check_the_hues()
	_host = Control.new()
	_host.theme = UiTheme.build()
	root.add_child(_host)
	_manager = WindowManager.new()
	_host.add_child(_manager)
	_panel = FinancesPanel.new()
	_manager.register("finances", "Finances", _panel)
	_panel.setup(_state, _loader)
	_manager.set_aside("finances", _panel.rail())
	for size: Vector2i in [Vector2i(2560, 1440), Vector2i(1920, 1080), Vector2i(1500, 1080)]:
		await _at(size)
		_manager.open("finances")
		await _frames(12)
		_check_the_rows("%d wide" % size.x)
		_check_one_scale("%d wide" % size.x)
	await _at(Vector2i(1920, 1080))
	await _check_a_drag()
	await _check_the_hint()
	await _check_a_press_picks()
	await _check_what_is_cut()
	await _check_the_fold()
	await _check_new_tax()
	await _check_every_tax()
	for line in _failures:
		printerr("FAIL: " + line)
	print("test_finance_list: %s" % ("OK" if _failures.is_empty() else "%d failures" % _failures.size()))
	DirAccess.remove_absolute(HintOnce.config_path)
	quit(0 if _failures.is_empty() else 1)


func _at(size: Vector2i) -> void:
	root.size = size
	_host.size = Vector2(size)
	_manager.size = Vector2(size)
	await _frames(12)


func _frames(count: int) -> void:
	for _i in count:
		await process_frame


func _row(id: String) -> Dictionary:
	return _panel._ctx["rows"][id]


func _bar(id: String):
	return _row(id)["bar"]


func _rebuild() -> void:
	_panel._stamp = ""
	_panel._dirty = true
	await _frames(6)


## A hue is identity: 24 degrees from each state tone, and no two families share one.
func _check_the_hues() -> void:
	var hues := {"spending": FinanceLook.SPENDING}
	hues.merge(FinanceLook.FAMILY)
	for family in FinanceRows.GROUP_NAME:
		if not FinanceLook.FAMILY.has(family):
			_fail("%s has no hue of its own" % family)
	for a in hues:
		for tone in [UiTheme.GOOD, UiTheme.BAD, UiTheme.WARN]:
			var apart := absf(wrapf((hues[a] as Color).h - (tone as Color).h, -0.5, 0.5)) * 360.0
			if apart < 24.0:
				_fail("%s stands %.0f degrees from a state's tone" % [a, apart])
		for b in hues:
			if a != b and (hues[a] as Color).is_equal_approx(hues[b]):
				_fail("%s and %s share a hue" % [a, b])


## A row's height and gap, its columns at one x in both sections, a glyph on a family's first row alone, the unit in the
## section's head and on no row, no grip and a dimmer name where no rate sets the row.
func _check_the_rows(at: String) -> void:
	var size := FinanceList.grown(_panel._ctx)
	var first: Control = _bar(HEALTH)
	var seen := {}
	for id in _panel._ctx["rows"]:
		var row := _row(id)
		var bar: Control = row["bar"]
		if absf(bar.size.y - roundf(FinanceLook.ROW_H * size)) > 0.5 or absf(bar.size.x - first.size.x) > 0.5 or absf(bar.global_position.x - first.global_position.x) > 0.5:
			_fail("%s: %s is %s at x %.0f" % [at, id, bar.size, bar.global_position.x])
		for column in ["change", "rate", "amount"]:
			if absf((row[column] as Control).global_position.x - (_row(HEALTH)[column] as Control).global_position.x) > 0.5:
				_fail("%s: %s's %s is off its column" % [at, id, column])
		if (row["amount"] as Label).text.contains("€") or not (row["amount"] as Label).text.trim_prefix("-").is_valid_float():
			_fail("%s: %s's amount reads '%s'" % [at, id, row["amount"].text])
		for label in [row["change"], row["rate"], row["amount"]]:
			var wants: float = (label as Label).get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
			if wants > label.size.x + 0.5:
				_fail("%s: '%s' of %s is cut (%.0f of %.0f px)" % [at, label.text, id, wants, label.size.x])
		if row["channel"] == FinanceDraft.TAX:
			var family := String(_state.player().tax_library[row["key"]]["group"])
			var glyphs := bar.find_children("*", "TextureRect", true, false)
			if (glyphs.size() == 1) == seen.has(family):
				_fail("%s: %s has %d glyphs, its family %s" % [at, id, glyphs.size(), "begun" if seen.has(family) else "new"])
			seen[family] = true
		if row["channel"] == "" and (bar.can_drag() or bar.find_child("RowName", true, false).modulate.a >= 1.0):
			_fail("%s: %s, which no rate sets, can be dragged or is as bright as the others" % [at, id])
	for head in _panel._ctx["heads"]:
		if not String(head["total"].get_meta("shown", "")).ends_with("bn\u00a0€"):
			_fail("%s: a section's head reads '%s'" % [at, head["total"].get_meta("shown", "")])


## Every fill on the one scale; the largest row a rate sets, raised by the room kept for it, clear of its figures.
func _check_one_scale(at: String) -> void:
	var k: float = _panel._scale["k"]
	var most := 0.0
	var widest = null
	for id in _panel._ctx["rows"]:
		var bar = _bar(id)
		var bn := float(_row(id)["bn"])
		if absf(bar.x_of(bar._at()) - bn * k) > 0.6 or bar.is_cut():
			_fail("%s: %s's %.1f bn draw %.1f px, the scale says %.1f" % [at, id, bn, bar.x_of(bar._at()), bn * k])
		if _row(id)["channel"] != "" and bn > most:
			most = bn
			widest = id
	var change: Control = _row(widest)["change"]
	var clear: float = change.global_position.x - _bar(widest).global_position.x
	if most * k * FinanceLook.ROOM > clear + 0.5:
		_fail("%s: %s raised by %.2f ends at %.0f px, its change column starts at %.0f" % [at, widest, FinanceLook.ROOM, most * k * FinanceLook.ROOM, clear])


## A draft moves one row and no other: the scale stays, the change and the new rate wear the draft's blue, the section's
## head says what it was, and a rebuild under a draft keeps the scale too.
func _check_a_drag() -> void:
	_panel._on_open(VAT)
	await _frames(3)
	var k: float = _panel._scale["k"]
	var others := {}
	for id in _panel._ctx["rows"]:
		others[id] = _bar(id).x_of(_bar(id)._at())
	var bar = _bar(VAT)
	_press(bar, 90.0)
	await _frames(3)
	if not _panel._draft.is_moved(FinanceDraft.TAX, "vat"):
		_fail("the grip dragged 90 px drafted nothing")
	if not _bar(VAT).x_of(_bar(VAT)._at()) > others[VAT] + 1.0:
		_fail("a raise of VAT did not lengthen its row")
	for rebuilt in [false, true]:
		if rebuilt:
			await _rebuild()
		for id in others:
			if id != VAT and absf(_bar(id).x_of(_bar(id)._at()) - others[id]) > 0.1:
				_fail("a raise of VAT moved %s (rebuilt %s)" % [id, rebuilt])
		if not is_equal_approx(_panel._scale["k"], k):
			_fail("the scale went from %s to %s under a draft (rebuilt %s)" % [k, _panel._scale["k"], rebuilt])
	var row := _row(VAT)
	if row["change"].text == "" or row["change"].theme_type_variation != ControlStyle.DRAFTED or row["rate"].theme_type_variation != ControlStyle.DRAFTED:
		_fail("VAT raised reads '%s' and '%s', not in the draft's blue" % [row["change"].text, row["rate"].text])
	var said: Array = _panel._ctx["heads"].map(func(h) -> String: return h["was"].text)
	if said[0] != "" or not String(said[1]).begins_with("was "):
		_fail("with a tax raised the two heads say %s" % [said])
	_panel._on_discard()
	await _frames(6)


## What a drag does is said on the picked row until the first drag, and on no row after it (hint_once.gd).
func _check_the_hint() -> void:
	DirAccess.remove_absolute(HintOnce.config_path)
	HintOnce.forget()
	_panel._on_open(VAT)
	await _rebuild()
	if _bar(VAT).hint == "" or _bar(HEALTH).hint != "":
		_fail("before a drag the picked row says '%s', another '%s'" % [_bar(VAT).hint, _bar(HEALTH).hint])
	_press(_bar(VAT), 0.0)
	if HintOnce.seen(FinanceBar.HINT):
		_fail("a press with no travel ended the drag's hint")
	_press(_bar(VAT), 60.0)
	if not HintOnce.seen(FinanceBar.HINT):
		_fail("a drag did not end its hint")
	await _rebuild()
	if _bar(VAT).hint != "":
		_fail("after a drag the row still says '%s'" % _bar(VAT).hint)
	_panel._on_discard()
	await _frames(6)


## A row not picked: a press, however far it travels, picks it and moves no rate.
func _check_a_press_picks() -> void:
	_panel._on_open(VAT)
	await _frames(3)
	_press(_bar(HEALTH), 60.0)
	await _frames(3)
	if _panel._ctx["open"] != HEALTH or not _panel._draft.is_empty():
		_fail("a press on health picked '%s' and drafted %s" % [_panel._ctx["open"], _panel._draft.bill()])


## Raised past the room kept, the fill stops at the change column and is cut; its figures still say the whole sum.
func _check_what_is_cut() -> void:
	var widest := ""
	for id in _panel._ctx["rows"]:
		if _row(id)["channel"] == FinanceDraft.TAX and (widest == "" or float(_row(id)["bn"]) > float(_row(widest)["bn"])):
			widest = id
	var key := widest.get_slice(":", 1)
	var bar = _bar(widest)
	bar.shown = bar.shown * 2.0
	var change: Control = _row(widest)["change"]
	if not bar.is_cut() or bar.x_of(bar._at()) > change.global_position.x - bar.global_position.x + 0.5:
		_fail("%s doubled ends at %.0f px (cut %s), its change column at %.0f" % [key, bar.x_of(bar._at()), bar.is_cut(), change.global_position.x - bar.global_position.x])
	await _rebuild()


func _folds() -> Array:
	return _panel._revenue_box.find_children("Fold_*", "Button", true, false)


## A small tax folds, the fold says how many; drafted or picked, it stands on its own row.
func _check_the_fold() -> void:
	var small := ""
	for group in _panel._book["groups"]:
		for kind in group["folded"]:
			small = String(kind["id"])
	var folds := _folds()
	if small == "" or folds.is_empty():
		_fail("premise: France folds no tax")
		return
	var id := FinanceRows.row_id(FinanceDraft.TAX, small)
	if _panel._ctx["rows"].has(id) or not (folds[0] as Button).text.ends_with(" smaller"):
		_fail("%s is not folded, or the fold reads '%s'" % [small, folds[0].text])
	_panel._draft.set_value(FinanceDraft.TAX, small, _panel._draft.live(FinanceDraft.TAX, small) * 1.5)
	await _rebuild()
	if not _panel._ctx["rows"].has(id):
		_fail("%s drafted is still folded away" % small)
	_panel._on_discard()
	await _frames(6)
	_panel._open_id = id
	await _rebuild()
	if not _panel._ctx["rows"].has(id):
		_fail("%s picked is still folded away" % small)
	_panel._open_id = ""
	await _rebuild()


## "+ New tax": off outside its month, the hover naming it; in it, the sheet lists every tax not in force with its
## paragraph and its price, and one put in force gets a row.
func _check_new_tax() -> void:
	var ns = _state.player()
	var verb := _panel._table.find_child("NewTax", true, false) as Button
	if not verb.disabled or verb.tooltip_text == "":
		_fail("outside the autumn + New tax is on, or says nothing on its hover ('%s')" % verb.tooltip_text)
	var was: int = _state.month
	_state.month = int(_loader.nations["FRA"].finance_autumn_month)
	await _rebuild()
	verb = _panel._table.find_child("NewTax", true, false)
	if verb.disabled:
		_fail("in the autumn + New tax is off")
	verb.pressed.emit()
	await _frames(4)
	var absent: Array = ns.tax_library.keys().filter(func(kind) -> bool: return not ns.tax_rates_pct.has(kind))
	var fixed: Control = _panel.rail().fixed
	var said := "\n".join(fixed.find_children("*", "Label", true, false).map(func(l) -> String: return l.text))
	for kind in absent:
		if fixed.find_child("PutInForce_" + String(kind), true, false) == null or fixed.find_child("Brings_" + String(kind), true, false) == null or not said.contains(String(ns.tax_library[kind]["about"])):
			_fail("%s is not in the sheet with its verb, its price and its paragraph" % kind)
	var born := String(absent[0])
	(fixed.find_child("PutInForce_" + born, true, false) as Button).pressed.emit()
	await _frames(6)
	var id := FinanceRows.row_id(FinanceDraft.TAX, born)
	if not _panel._ctx["rows"].has(id) or _bar(id).find_child("Who", true, false).text != "Creation" or not _bar(id).picked:
		_fail("%s put in force has no picked row marked as a creation" % born)
	_panel._on_discard()
	_state.month = was
	await _rebuild()


## All the library's taxes in force: each is a row or in a fold, the list scrolls, and the sheet's place does not move,
## whichever row is picked.
func _check_every_tax() -> void:
	var rail: Control = _panel.rail()
	_panel._on_open(VAT)
	await _frames(4)
	var before := rail.get_global_rect()
	var ns = _state.player()
	for kind in ns.tax_library:
		if not ns.tax_rates_pct.has(kind):
			ns.tax_rates_pct[kind] = FinanceAutumn.default_rate(ns, String(kind))
	for group in FinanceRows.GROUP_NAME:
		_panel._open_groups[group] = true
	_panel.mark_dirty()
	await _frames(8)
	var taxes: Array = _panel._ctx["rows"].keys().filter(func(id) -> bool: return _row(id)["channel"] == FinanceDraft.TAX)
	if taxes.size() != ns.tax_library.size():
		_fail("%d taxes in force, %d rows" % [ns.tax_library.size(), taxes.size()])
	var bar: VScrollBar = _panel._scroll.get_v_scroll_bar()
	if bar.max_value <= bar.page:
		_fail("every tax in force and the list has nothing to scroll (%s of %s)" % [bar.max_value, bar.page])
	# The list ends between two rows wherever it stands (row_snap.gd), revenue's rows as spending's.
	for part in [0.0, 0.3, 0.62, 1.0]:
		_panel._scroll.scroll_vertical = int(part * (bar.max_value - bar.page))
		await _frames(4)
		var foot: float = _panel._scroll.get_global_rect().end.y
		for id in _panel._ctx["rows"]:
			var rect: Rect2 = _bar(id).get_global_rect()
			if rect.position.y < foot - 0.5 and rect.end.y > foot + 0.5:
				_fail("at %.2f the list's foot %s cuts %s %s" % [part, foot, id, rect])
	_panel._scroll.scroll_vertical = 0
	await _frames(4)
	if rail.get_global_rect() != before:
		_fail("every tax in force moved the sheet from %s to %s" % [before, rail.get_global_rect()])
	var verb := _panel._table.find_child("NewTax", true, false) as Button
	if not verb.disabled or verb.tooltip_text != "Every tax is already in force.":
		_fail("with every tax in force + New tax says '%s'" % verb.tooltip_text)
	_check_one_scale("every tax in force")
	_panel._open_groups.clear()
	await _rebuild()
	var folded := 0
	for group in _panel._book["groups"]:
		folded += (group["folded"] as Array).size()
	taxes = _panel._ctx["rows"].keys().filter(func(id) -> bool: return _row(id)["channel"] == FinanceDraft.TAX)
	if taxes.size() + folded != ns.tax_library.size() or folded < 3:
		_fail("%d rows and %d folded for %d taxes" % [taxes.size(), folded, ns.tax_library.size()])


## A press on a row's fill, `px` of travel, a release, through the row's own input.
func _press(bar, px: float) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(bar.x_of(bar._at()), bar.size.y * 0.5)
	press.global_position = bar.global_position + press.position
	bar._gui_input(press)
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.position = press.position + Vector2(px, 0.0)
	motion.global_position = press.global_position + Vector2(px, 0.0)
	bar._gui_input(motion)
	var release := press.duplicate() as InputEventMouseButton
	release.pressed = false
	release.position = motion.position
	release.global_position = motion.global_position
	bar._gui_input(release)


func _fail(message: String) -> void:
	_failures.append(message)
