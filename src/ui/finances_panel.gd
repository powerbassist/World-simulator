extends PanelContainer

## The Finances page (the author's pick, 2026-12-15): ONE list, spending then revenue, where the row is the bar
## (finance_list.gd), and beside it the bill's RAIL (finance_foot.gd), handed to the window manager as the Finances
## domain's aside, so it stays on Public works, Register and Building too. Where the workspace is wide enough, the rail
## is the FIXED SHEET (finance_fixed.gd): the deficit, the picked row with its lever, the forecast, the changes; no row of
## the list changes height. Where it is not (1080 with the inbox open), the books stand in a head (books_head.gd) and
## the picked row's lever opens under it.
##
## The rows are the controls: a row picked opens its editor (finance_editor.gd), a picked row drags, every moved row is
## part of ONE draft (finance_draft.gd), and the rail tables that draft as the month's finance bill. The page reads the
## state and writes nothing but that one command; the two-year ranges are the budget forecast's own (budget_forecast.gd,
## off the frame).
##
## WHEN IT REBUILDS: the books are rebuilt when their structure changes (a day, a bill, a fold), never on a pick beside
## the sheet nor on a draft move, which only repaints the figures in place -- a rebuild would drop the bar the player is
## holding and the box they are typing in.

signal go_requested(window_id: String)
## The fiscal command landed (a bill tabled, added to, or withdrawn): main's acknowledgment and effect
## baseline, as the Budget's and the Tax Code's Commit had (Trends.snapshot_now taken before it).
signal committed(before: Dictionary, tabling: Dictionary)

const BooksHead = preload("res://src/ui/books_head.gd")
const FinanceBooks = preload("res://src/ui/finance_books.gd")
const FinanceRows = preload("res://src/ui/finance_rows.gd")
const Forecast = preload("res://src/ui/budget_forecast.gd")
const FinanceBillLaw = preload("res://src/sim/finance_bill_law.gd")
const FinanceRead = preload("res://src/sim/finance_read.gd")
const FinanceBill = preload("res://src/sim/finance_bill.gd")
const FinanceDraft = preload("res://src/ui/finance_draft.gd")
const FinanceEditor = preload("res://src/ui/finance_editor.gd")
const FinanceFoot = preload("res://src/ui/finance_foot.gd")
const FinanceMoves = preload("res://src/ui/finance_moves.gd")
const FinanceSectors = preload("res://src/ui/finance_sectors.gd")
const FinanceSheet = preload("res://src/ui/finance_sheet.gd")
const FinancePrice = preload("res://src/ui/finance_price.gd")
const Trends = preload("res://src/ui/trends.gd")
const FinanceAutumn = preload("res://src/ui/finance_autumn.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const FinanceList = preload("res://src/ui/finance_list.gd")
const HintOnce = preload("res://src/ui/hint_once.gd")
const FinanceNewTax = preload("res://src/ui/finance_new_tax.gd")
const FinancePlace = preload("res://src/ui/finance_place.gd")
const FinancePick = preload("res://src/ui/finance_pick.gd")
const FinanceColumns = preload("res://src/ui/finance_columns.gd")
const Strings = preload("res://src/ui/strings.gd")
const ProposalNote = preload("res://src/ui/proposal_note.gd")

const PROJECTION_MONTHS := 24
var _state
var _loader
var _head: BooksHead
var _head_sheet: Control
var _revenue_box: VBoxContainer
var _spending_box: VBoxContainer
var _foot: FinanceFoot
var _sheet: FinanceSheet
var _scroll: ScrollContainer
var _table: FinanceColumns
var _draft := FinanceDraft.new()
var _price := FinancePrice.new()
## The row whose editor is open ("channel:key", "" none), the cells the rows kept to repaint in place, and
## the editor built for the open row.
var _open_id := ""
var _ctx := {}
var _editor: FinanceEditor
var _focus_wanted := false
## A structure change (a verb, the autumn sweep) rebuilds on the next frame even under a held lever.
var _rebuild_now := false
## The keyboard was in the picked row's editor at the last frame: hiding the sheet drops it before the page can look.
var _hand_in_editor := false
var _paint_due := true
## The autumn rows were taken out of the draft when the month ended: said on the deficit line until the player acts.
var _autumn_dropped := false
## The list's one money scale ({k: px a bn, width: the row it was taken at}): taken when the page opens, then kept.
var _scale := {"k": 1.0, "width": 0.0}
## [the fixed sheet is on, its text is one class up, its gaps are the wide ones] as the rows were built.
var _arranged := [false, false, false]
## The text size and the language the rows were built at: a change rebuilds them (QA's B2 on #363).
var _scale_built := 1.0
var _language_built := ""
var _forecast := Forecast.new()
var _book := {}
var _stamp := ""
var _dirty := true
## The groups whose folded kinds are shown (a press on the fold line).
var _open_groups := {}


func _ready() -> void:
	custom_minimum_size = Vector2(640, 0)  # the dock sets the height (tab_page.gd wanted_height)
	theme_type_variation = UiTheme.BARE  # the page lays out its own sheets (window_manager OWN_SHEETS)
	var frame := HBoxContainer.new()
	frame.add_theme_constant_override("separation", UiTheme.GAP_PANE)
	add_child(frame)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", UiTheme.GAP_PANE)
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.add_child(root)
	_head = BooksHead.new()
	var head_body := PanelKit.sheet(root)
	head_body.add_child(_head)
	_head_sheet = head_body.get_parent()
	_table = FinanceColumns.new()
	_table.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_table)
	_scroll = _table.scroll
	_spending_box = _table.spending
	_revenue_box = _table.revenue
	# The rail is built here, so a page with no window manager (a test) still has its verbs; the driver hands it to
	# the manager as the Finances domain's aside (rail()).
	_foot = FinanceFoot.new()
	_foot.fixed.page = self
	_foot.fixed.list = _table
	visibility_changed.connect(func() -> void: _scale["width"] = 0.0)
	frame.add_child(_foot)
	_foot.table_pressed.connect(_on_table)
	_foot.open_pressed.connect(go_requested.emit.bind("legislature"))
	_foot.withdraw_pressed.connect(_on_withdraw)
	_foot.discard_pressed.connect(_on_discard)
	_foot.review_pressed.connect(_open_sheet)
	_foot.drop_pressed.connect(_on_drop)
	# The bill's document is built here, so a page with no screen stack (a test) still has it; in the game the driver
	# moves it onto the stack (sheet()).
	_sheet = FinanceSheet.new()
	add_child(_sheet)
	_sheet.table_pressed.connect(_on_table)
	_sheet.withdraw_pressed.connect(_on_withdraw)
	_sheet.discard_pressed.connect(_on_discard)
	_sheet.drop_pressed.connect(_on_drop)
	_sheet.close_pressed.connect(close_sheet)
	add_child(_forecast)
	_forecast.settled.connect(func() -> void: _paint_due = true)


func setup(state, loader) -> void:
	_state = state
	_loader = loader
	_forecast.setup(state, loader, PROJECTION_MONTHS)
	_draft.setup(state)
	_price.setup(state)
	_foot.setup(state, loader, _draft, _price)
	_sheet.setup(state, loader, _draft, _price)
	_sheet.hide()
	_open_id = ""
	_stamp = ""
	_scale["width"] = 0.0
	_autumn_dropped = false  # a load is another game's draft: its note is not this one's
	_dirty = true


func mark_dirty() -> void:
	_price.reset()
	# The rail repaints itself on the other Finances tabs from its own stamp (pass 2 T10 on #443).
	_foot.mark_dirty()
	_forecast.state_changed()
	# A law, an event or a summit moved the register: the books are read again, not kept for the day.
	_stamp = ""
	_dirty = true


func _process(_delta: float) -> void:
	if _state == null or not is_visible_in_tree():
		_hand_in_editor = false
		return
	if not is_equal_approx(UiTheme.text_scale(), _scale_built) or Strings.language() != _language_built:
		_scale_built = UiTheme.text_scale()
		_language_built = Strings.language()
		_stamp = ""
		_dirty = true
	if _arranged != [_foot.fixed.on(), _foot.fixed.roomy(), _foot.fixed.airy]:  # the workspace got or lost the room for the fixed sheet
		_dirty = true
		if not _dragging():
			_move_the_editor()
	_hand_in_editor = _focus_in_editor()
	if not _holding():
		FinanceList.rescale(_ctx)
	if not _dirty and not _paint_due:
		return
	var ns = _state.player()
	if ns == null:
		return
	if not _dirty or (_holding() and not _rebuild_now):
		_paint(ns)
		return
	_dirty = false
	_rebuild_now = false
	# The books are read once a day and when the slot changes: a read is two copies of the state.
	var stamp := "%d|%d|%d|%s" % [_state.year, _state.month, _state.day, str(ns.tabled_bill)]
	if stamp != _stamp:
		_stamp = stamp
		_book = FinanceBooks.read(_state)
	_refresh(ns)


## A hand at work keeps its row: the books are rebuilt when it is done, never under it (a sweep at speed 3 would free
## the slider mid-drag and the box mid-typing). A focus merely left behind holds nothing: the page stayed on September.
func _holding() -> bool:
	return _dragging() or (is_instance_valid(_editor) and _editor.busy())


## Its lever is in it on the sheet, and the row's own bar in the list.
func _focus_in_editor() -> bool:
	var held: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	# The sheet's rate box stands in the sheet's head, outside the editor.
	return held != null and is_instance_valid(_editor) and (held == _editor._slider or held == _editor._box or _editor.is_ancestor_of(held))


## The picked row's editor goes to its other place (the sheet, or under its row) at once, under a focus too: the place it
## stood in is gone. The keyboard follows it, unless another control has it by now.
func _move_the_editor() -> void:
	_rebuild_now = true
	if _hand_in_editor and (_focus_in_editor() or get_viewport().gui_get_focus_owner() == null):
		_open_id = String(_ctx["open"])  # the sheet's own pick was never pressed
		_focus_wanted = true


func _dragging() -> bool:
	return (_ctx.get("rows", {}) as Dictionary).values().any(func(row) -> bool: return is_instance_valid(row["bar"]) and row["bar"].is_dragging())


func _refresh(ns) -> void:
	var place = null if _focus_wanted else FinancePlace.of(_ctx, get_viewport().gui_get_focus_owner() if is_inside_tree() else null, _focus_in_editor())
	for box in [_revenue_box, _spending_box]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	_editor = null
	var fixed := _foot.fixed
	_arranged = [fixed.on(), fixed.roomy(), fixed.airy]
	_head_sheet.visible = not fixed.on()
	var autumn := FinanceBill.autumn_open(_state, _loader)
	if _open_id == FinanceList.NEW_TAX and not autumn:
		_open_id = ""
	_ctx = {"draft": _draft, "price": _price, "tabled": FinanceAutumn.tabled_rows(ns), "open": _open_id if _open_id != "" or not fixed.on() else FinancePick.first(_book),
		"on_open": _on_open, "on_lever": _on_lever, "span": func(channel: String, key: String) -> Dictionary: return FinanceEditor.span(ns, _draft, channel, key),
		"gdp_bn": ns.gdp_eur_bn, "autumn": autumn, "month": int(_loader.nations[ns.id].finance_autumn_month), "slipping": FinanceSectors.slipping(ns, _loader),
		"open_groups": _open_groups, "toggle": _toggle_group, "roomy": fixed.roomy(), "scale": _scale}
	if not fixed.on():  # what a row opens is under it
		_ctx.merge({"editor": _make_editor, "unset": func(id: String) -> Control: return FinancePick.unset(id, _book), "new_tax": _new_taxes})
	FinanceList.spending(_spending_box, _book, _ctx)
	FinanceList.revenue(_revenue_box, _book, ns, _ctx)
	_show_picked(ns)
	_paint(ns)
	# The request is the rebuild's: with no editor to land on (a birth taken back) it dies here, or the next row opened
	# by the mouse would take the keyboard unasked.
	if _focus_wanted and _editor != null:
		_focus_editor.call_deferred(_editor)
	FinancePlace.find.call_deferred(self, place)
	_focus_wanted = false


## The Go's landing, a frame after the build: the editor may have been rebuilt or closed since (a stale one is skipped).
func _focus_editor(editor: FinanceEditor) -> void:
	# The editor is laid out two frames after the build (#439's lesson): a scroll read before that lands on a stale place.
	for _i in 2:
		if not is_inside_tree():
			return
		await get_tree().process_frame
	if not is_inside_tree() or not is_instance_valid(editor) or not editor.is_inside_tree():
		return
	var row: Dictionary = (_ctx.get("rows", {}) as Dictionary).get(String(_ctx["open"]), {})
	if not row.is_empty() and is_instance_valid(row["bar"]):
		_scroll.ensure_control_visible(row["bar"])
	var at: Node = editor  # the list's scroll, or the fixed sheet's
	while at != null and not at is ScrollContainer:
		at = at.get_parent()
	if at != null:
		(at as ScrollContainer).ensure_control_visible(editor)
		editor.focus_lever()


## The picked row in the fixed sheet.
func _show_picked(ns) -> void:
	FinancePick.show(_foot.fixed, ns, _book, _ctx, _make_editor, _new_taxes)


func _new_taxes() -> Control:
	var out := FinanceNewTax.new()
	out.setup(_state.player(), _book["groups"], _draft, _ctx["tabled"], _price, _on_create)
	return out


## What changes without a rebuild: the rows' figures, the footer and the head.
func _paint(ns) -> void:
	# Before the first build there are no rows to repaint: the rebuild (and its own paint) comes first.
	if _ctx.is_empty():
		_dirty = true
		return
	_paint_due = false
	_sweep_autumn()
	var moved := FinanceList.paint(_ctx)
	if _foot.fixed.on() and is_instance_valid(_editor):
		_editor.follow()
	_foot.refresh(_state, _loader, _draft, _price)
	# A document with nothing to say (the draft discarded or tabled) is put away; one with a draft follows it.
	if _draft.is_empty():
		_put_sheet_away()
	_sheet.refresh()
	var asked := _ask_forecast()
	var whole: Dictionary = asked["priced"]
	var note := Strings.t("The autumn month is over: its creations and abolitions were taken out of the draft.") if _autumn_dropped else ""
	var changes: int = _draft.count() if _draft.count() > 0 else _draft.moves().size()
	var amendment: bool = not _draft.is_empty() and not bool(asked["refused"]) and FinanceBillLaw.tabled(ns) != null  # the bill document's own test
	(_foot.fixed if _foot.fixed.on() else _head).refresh(ns, _book, changes, whole, _forecast, note, _draft.births().size(), moved, amendment)


## Asks the page's ONE forecast for what is drafted: {priced (FinancePrice.whole, {} with no rate drafted), refused}.
## One screen, one figure (the parent's ruling after #368): the ranges forecast and the deficit line price the same whole
## bill as the footer and the sheet (FinancePrice.whole), not the new rows alone. The ranges forecast cannot take a kind
## put in force nor a tabled programme's or fund's cost: its debt range is the whole bill less those two.
func _ask_forecast() -> Dictionary:
	var drafted: bool = not _draft.is_empty()
	var priced := {}
	var refused := false
	if drafted:
		refused = String(FinanceRead.draft(_state, _loader, _draft.bill())["refusal"]) != ""
		priced = _price.whole(_loader, _draft, refused)
	_forecast.want(FinanceMoves.wanted(priced["pending"] if drafted else _draft.pending(), _draft), drafted or _draft.has_moves())
	return {"priced": priced, "refused": refused}


## The forecast, lent to the Economy page: one computation, so the two pages cannot disagree.
func forecast() -> Forecast:
	return _forecast


## The Economy page's command before it reads (R3): what this page's paint does, which does not run while it is hidden.
## The autumn's end leaves the draft, and the one forecast is asked for the rows drafted here, or for the bill before the
## Assembly with nothing drafted.
func ask_bill() -> void:
	if _state == null or _state.player() == null:
		return
	_sweep_autumn()
	if _draft.is_empty() and FinanceBillLaw.tabled(_state.player()) != null:
		_forecast.want(FinanceMoves.wanted(_price.tabled(_loader)["pending"], _draft), true)
	else:
		_ask_forecast()  # with no bill at all too: a bill that is gone is not computed for any more


## The Economy page's "with your bill". Reads only. {} with no bill (has_bill()'s test); else
## {forecast: whether the forecast takes any of its rows, new_tax: whether it puts a new tax in force}.
func read_bill() -> Dictionary:
	if _state == null or _state.player() == null or not has_bill():
		return {}
	var ns = _state.player()
	var held: Dictionary = ns.tabled_bill.get("finance", {}) if FinanceBillLaw.tabled(ns) != null else {}
	var out := {"forecast": false, "new_tax": false}
	for bill: Dictionary in [held, _draft.bill()]:
		for key in bill:
			if key == FinanceBill.CREATE:
				out["new_tax"] = true
			elif key in FinanceBill.CHANNELS or key == FinanceBill.PROGRESSIVITY or key == FinanceBill.ABOLISH:
				out["forecast"] = true
	return out


## The autumn month is over: its creations and abolitions leave the draft, and the page says so.
func _sweep_autumn() -> void:
	if FinanceAutumn.sweep(_state, _loader, _draft):
		_open_id = ""
		_on_structure_changed()
		_autumn_dropped = true


## A row's bar dragged: the draft takes the rate (clamped to the row's reach, as the editor's box is), the figures
## repaint in place and the rail follows.
func _on_lever(channel: String, key: String, value: float) -> void:
	var reach := FinanceEditor.span(_state.player(), _draft, channel, key)
	# Today is "no change" even past the reach (a rate the register holds outside it): never clamped into a move.
	var live := _draft.live(channel, key)
	_draft.set_value(channel, key, live if is_equal_approx(value, live) else clampf(value, float(reach["lo"]), float(reach["hi"])))
	_on_moved()


## The bill's rail: the driver hands it to the window manager, which shows it beside every Finances tab.
func rail() -> Control:
	return _foot


func _toggle_group(group_id: String) -> void:
	if _open_groups.has(group_id):
		_open_groups.erase(group_id)
	else:
		_open_groups[group_id] = true
	_dirty = true


## The page's ONE draft: the Budget tab's levers read and write it too (no second pending set).
func shared_draft() -> FinanceDraft:
	return _draft


## A finance bill is on the table: drafted here, or before the Assembly.
func has_bill() -> bool:
	return not _draft.is_empty() or FinanceBillLaw.tabled(_state.player()) != null


## The bill's document: the driver hands it to the screen stack, as it hands rail() to the window manager.
func sheet() -> FinanceSheet:
	return _sheet


func _open_sheet() -> void:
	# The document follows the draft on the Books page's paint: pressed beside another Finances tab, the rail's Review
	# opens Books first (pass 2 T4 on #443; kept by the parent's ruling on C, 2026-11-28); on Books it costs no history step.
	if not is_visible_in_tree():
		go_requested.emit("finances")
		if not is_visible_in_tree():
			return  # Books could not open (a scene owns the screen): no document over a page that cannot follow it
	_sheet.show()
	_sheet.refresh()
	_sheet.focus_primary()


func close_sheet() -> void:
	_put_sheet_away()


## The document goes (Close, the cross, Escape, a tabling, a draft emptied under it). If the keyboard was in it, it goes
## to the footer's verb that is there now -- Review while rows are drafted, "Discard all" while only share moves are (the
## parent's ruling on #468: never "Apply the moves", where a stray Enter books them), else "Open the bill" -- and with no
## verb there (all discarded, nothing before the Assembly) to the first button in the books' view, never to nothing
## (pass 2 T5).
func _put_sheet_away() -> void:
	if not _sheet.visible:
		return
	var held: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var had_focus: bool = held != null and _sheet.is_ancestor_of(held)
	_sheet.hide()
	if not had_focus:
		return
	_foot.refresh(_state, _loader, _draft, _price)
	for verb in ["Review", "Discard", "OpenBill"]:  # i18n: ok node names
		var button := _foot.find_child(verb, true, false) as Button
		if button != null and button.is_visible_in_tree():
			button.grab_focus()
			return
	held.release_focus()
	# The books' rows were just rebuilt and have no place yet: ask them once they are laid out.
	get_tree().process_frame.connect(_focus_the_books, CONNECT_ONE_SHOT)


## The keyboard on the first button in the books' view: they keep their scroll, and a row scrolled away is no place
## for it.
func _focus_the_books() -> void:
	if get_viewport().gui_get_focus_owner() != null:
		return
	var view := _scroll.get_global_rect()
	for button: Control in _table.find_children("*", "Control", true, false):  # i18n: ok a class name
		if (button is BaseButton or button is HSlider) and button.is_visible_in_tree() and button.focus_mode == Control.FOCUS_ALL and view.encloses(button.get_global_rect()):
			button.grab_focus()
			return


## A remove mark, the rail's or the document's.
func _on_drop(channel: String, key: String) -> void:
	_draft.drop(channel, key)
	_on_structure_changed()


func _on_discard() -> void:
	_draft.revert()
	_open_id = ""
	_stamp = ""
	_on_structure_changed()  # the note goes with the draft, and the rows are built again


## A draft move, by a drag, the sheet's slider, its - and +, a key or the box: the figures repaint in place, the rows stay
## where they are, and nobody needs the drag's hint again.
func _on_moved() -> void:
	HintOnce.mark(FinanceList.DRAG_HINT)
	_autumn_dropped = false
	_paint_due = true


func _make_editor(channel: String, key: String) -> Control:
	var editor := FinanceEditor.new()
	editor.autumn = FinanceBill.autumn_open(_state, _loader)
	var row: Dictionary = (_ctx.get("rows", {}) as Dictionary).get(FinanceRows.row_id(channel, key), {})
	if _foot.fixed.on():  # the sheet's has its own slider
		editor.hue = row["spec"]["hue"]
		editor.airy = _foot.fixed.airy
	elif not row.is_empty():
		editor.row_lever = row["bar"]
	editor.setup(_state, _loader, _draft, _price, channel, key)
	editor.moved.connect(_on_moved)
	# The verb pressed is freed by the rebuild: the keyboard lands back on the rebuilt editor.
	editor.structure_changed.connect(_on_structure_changed)
	_editor = editor
	return editor


## "Put in force" pressed on a kind outside the books: it enters the draft at its smallest sensible rate (the kind's own
## step, inside its range) with its editor open.
func _on_create(kind: String) -> void:
	var ns = _state.player()
	_draft.set_create(kind, FinanceAutumn.default_rate(ns, kind))
	_open_id = FinanceRows.row_id(FinanceDraft.TAX, kind)
	_on_structure_changed(true)


## An editor's verb changed what the page lists (a birth taken back, a kind abolished or kept); `focus` sends the keyboard
## to the rebuilt editor.
## A verb's press rebuilds at once, under a focus it left on itself (the retro review's item 4: the page never rebuilt,
## Abolish stayed up and a second click took it back); `focus` is a KEYBOARD press, whose place lands on the rebuilt
## editor. A mouse press does not: code focus there would make the next Space press the new verb (pass 2's T1).
func _on_structure_changed(focus := false) -> void:
	_focus_wanted = _focus_wanted or focus
	_rebuild_now = true
	_autumn_dropped = false
	_paint_due = true
	_dirty = true


## A row pressed. Beside the fixed sheet it is picked, nothing in the list rebuilt; elsewhere its editor opens under it.
func _on_open(id: String) -> void:
	if _foot.fixed.on():
		if String(_ctx["open"]) == id and id != FinanceList.NEW_TAX:
			return  # a click on the picked row: its editor keeps the hand
		_open_id = id
		_ctx["open"] = id
		FinanceList.mark_picked(_ctx, id)
		_editor = null
		_show_picked(_state.player())
		return
	if _open_id == id and id != FinanceList.NEW_TAX:
		return  # a press never shuts a row (Design on #507); another row's does
	_open_id = "" if _open_id == id else id
	_dirty = true


## Where a goal panel's Go lands: that row, open, its slider focused. A folded kind opens its group.
func open_row(channel: String, key: String) -> void:
	if channel == FinanceDraft.TAX and _state != null and _state.player() != null and _state.player().tax_library.has(key):
		_open_groups[String(_state.player().tax_library[key]["group"])] = true
	var id := FinanceRows.row_id(channel, key)
	# A row at vote opens no editor: leave nothing behind that would open it, and take the focus, once it is withdrawn.
	var locked: bool = _state != null and _state.player() != null and FinanceAutumn.tabled_rows(_state.player()).has(id)
	_open_id = "" if locked else id
	_focus_wanted = not locked
	_dirty = true


func _on_table(force := false) -> void:
	var before := Trends.snapshot_now(_state)
	var tabling := FinanceMoves.table(_state, _loader, _draft, force)
	mark_dirty()  # a tabling and a booked move both change what the books and the forecast stand on
	# A refusal keeps the draft on the rows; a tabled or queued bill clears it.
	if bool(tabling.get("tabled", false)) or bool(tabling.get("queued", false)):
		_autumn_dropped = false
		_draft.revert()
		_put_sheet_away()
		_open_id = ""
	committed.emit(before, tabling)


func _on_withdraw() -> void:
	var before := Trends.snapshot_now(_state)
	var held: Dictionary = _state.player().tabled_bill.get("finance", {}).duplicate(true)
	var result := FinanceBill.withdraw(_state)
	if bool(result.get("withdrawn", false)):
		result["lost"] = ProposalNote.fell(_state, _loader, held, true)
	_stamp = ""
	_dirty = true
	committed.emit(before, result)


## The control this page exists to let the player press: the draft's verb, else the bill's sheet.
func primary_action() -> Control:
	return _foot.primary_action()
