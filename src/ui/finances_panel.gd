extends PanelContainer

## The Finances page -- G3 S4, Books in C ("the bill is the page", the author's pick). Two sheets: the one sentence
## the screen exists to say (what comes in, what goes out, the gap, the debt) beside the three two-year ranges; under
## it ONE table, spending then revenue, every row the same: its name, who it is for or who pays, its lever's figure,
## its bar on one money scale (finance_lever.gd: the bar is the lever, its end the handle), its money a year and its
## balance while the draft moves it (finance_rows.gd). The open row's sub-shares and exact box unfold under it. The
## bill is the RAIL (finance_foot.gd), handed to the window manager as the Finances domain's aside, so it stays on
## Public works, Register and Building too.
##
## Slice 2 makes the rows the controls: a row's name opens its editor (finance_editor.gd) under it, every
## moved row is part of ONE draft (finance_draft.gd), and the footer (finance_foot.gd) tables that draft as the
## month's finance bill. The Budget and Tax Code tabs are gone. The page reads the state and writes nothing
## but that one command; the two-year ranges are the budget forecast's own (budget_forecast.gd, off the frame).
##
## WHEN IT REBUILDS: the books are rebuilt when their structure changes (a day, a bill, a row opened, a fold),
## never on a draft move, which only repaints the figures in place -- a rebuild would drop the slider the
## player is holding and the box they are typing in.

signal go_requested(window_id: String)
## The fiscal command landed (a bill tabled, added to, or withdrawn): main's acknowledgment and effect
## baseline, as the Budget's and the Tax Code's Commit had (Trends.snapshot_now taken before it).
signal committed(before: Dictionary, tabling: Dictionary)

const FinanceBooks = preload("res://src/ui/finance_books.gd")
const FinanceRows = preload("res://src/ui/finance_rows.gd")
const Forecast = preload("res://src/ui/budget_forecast.gd")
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
const FinanceColumns = preload("res://src/ui/finance_columns.gd")
const Strings = preload("res://src/ui/strings.gd")
const Num = preload("res://src/ui/num.gd")
const EffectsStrip = preload("res://src/ui/effects_strip.gd")

const PROJECTION_MONTHS := 24
## The money scale's headroom over the largest row today, so a bar dragged up still has room to grow.
const SCALE_ROOM := 1.15
## The ranges row has a FIXED height: the figure and up to two caption lines. A caption that re-wraps when
## "computing ..." becomes a figure (a figure's column is as wide as its widest line) must not move the rows under
## it: the page jumped 13 px on every draft move and the next click opened the wrong editor (QA's B1 on #363). The
## captions are the same with and without a draft for the same reason ("with your changes" is the line below).
const RANGES_CAPTION_LINES := 2
const RANGES_FIGURE_LINE := 1.8
const RANGES_CAPTION_LINE := 1.5
## The widest figure each range shows (the value and its decimals): its box is that wide from the first paint, so the
## lead keeps one width while the forecast computes, settles and updates, and the rows under it stay put (QA's B1).
const RANGES_WIDEST := {"proj_growth": [-8.8, 1], "proj_unemployment": [88.88, 2], "proj_debt": [188.8, 1]}

var _state
var _loader
var _lead: RichTextLabel
var _ranges: HBoxContainer
var _growth: VBoxContainer
var _growth_effect: Label
var _growth_gdp: Label
var _growth_trend: Label
var _revenue_box: VBoxContainer
var _spending_box: VBoxContainer
var _foot: FinanceFoot
var _sheet: FinanceSheet
var _scroll: ScrollContainer
var _table: FinanceColumns
var _with: Label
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
var _paint_due := true
## The autumn rows were taken out of the draft when the month ended: said on the deficit line until the player acts.
var _autumn_dropped := false
## The table's money scale, bn a year: the largest row today with room to drag it up (SCALE_ROOM).
var _scale_bn := 1.0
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
	# The lead takes a line of its own: beside it the growth rows' sentences had no room to stay unwrapped.
	var top := VBoxContainer.new()
	PanelKit.sheet(root).add_child(top)
	_lead = RichTextLabel.new()
	_lead.bbcode_enabled = true
	_lead.fit_content = true
	_lead.scroll_active = false
	_lead.autowrap_mode = TextServer.AUTOWRAP_WORD
	_lead.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_lead)
	# A flow: a narrow page (the pseudo-locale, a large text) puts the figures under the growth rows rather than
	# holding the page wide. Every width in it is fixed from the first paint, so a draft never re-flows it.
	var head := HFlowContainer.new()
	head.add_theme_constant_override("h_separation", 24)
	top.add_child(head)
	_growth = VBoxContainer.new()
	_growth.add_theme_constant_override("separation", 0)
	head.add_child(_growth)
	PanelKit.plain_line(_growth, Strings.t("Growth forecast"))
	_growth_effect = PanelKit.plain_line(_growth, "", PanelKit.Tone.PLAIN)
	_growth_gdp = PanelKit.plain_line(_growth, "", PanelKit.Tone.PLAIN)
	_growth_trend = PanelKit.plain_line(_growth, "")
	for line: Label in _growth.get_children():
		line.autowrap_mode = TextServer.AUTOWRAP_OFF
	_with = PanelKit.plain_line(head, "", PanelKit.Tone.DIM)
	_with.autowrap_mode = TextServer.AUTOWRAP_WORD
	# A long note (the autumn's) is cut to three lines, the rest on its hover: the head must not grow under a drag (QA's B1 on #363).
	_with.max_lines_visible = 3
	_with.mouse_filter = Control.MOUSE_FILTER_PASS
	_with.custom_minimum_size.x = 120.0 * UiTheme.text_scale()
	_with.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_ranges = HBoxContainer.new()
	_ranges.add_theme_constant_override("separation", 24)
	head.add_child(_ranges)
	_table = FinanceColumns.new()
	_table.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_table)
	_scroll = _table.scroll
	_spending_box = _table.spending
	_revenue_box = _table.revenue
	# The rail is built here, so a page with no window manager (a test) still has its verbs; the driver hands it to
	# the manager as the Finances domain's aside (rail()).
	_foot = FinanceFoot.new()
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
		return
	if not is_equal_approx(UiTheme.text_scale(), _scale_built) or Strings.language() != _language_built:
		_scale_built = UiTheme.text_scale()
		_language_built = Strings.language()
		_stamp = ""
		_dirty = true
	if not _dirty and not _paint_due:
		return
	var ns = _state.player()
	if ns == null:
		return
	# A hand on the open row's slider or box keeps its row: the books are rebuilt when it leaves, never under it
	# (a sweep at speed 3 would free the slider mid-drag and the box mid-typing).
	var held: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	# A row's bar (finance_lever.gd) is a lever under the hand too, open row or not.
	var holding: bool = held != null and ((is_instance_valid(_editor) and _editor.is_ancestor_of(held)) or (held is HSlider and _scroll.is_ancestor_of(held)))
	for cell in (_ctx.get("levers", {}) as Dictionary).values():
		holding = holding or (is_instance_valid(cell[0]) and cell[0].is_dragging())
	if not _dirty or (holding and not _rebuild_now):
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


func _refresh(ns) -> void:
	_lead.text = _sentence()
	for box in [_revenue_box, _spending_box]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	_editor = null
	_ctx = {"draft": _draft, "open": _open_id, "on_open": _on_open, "tabled": FinanceAutumn.tabled_rows(ns), "cells": {}, "editor": _make_editor,
		"parts": FinanceRead.other_parts(ns), "autumn": FinanceBill.autumn_open(_state, _loader), "on_create": _on_create, "slipping": FinanceSectors.slipping(ns, _loader), "open_groups": _open_groups, "toggle": _toggle_group,
		"price": _price, "scale_bn": _money_scale(), "on_lever": _on_lever, "span": func(channel: String, key: String) -> Dictionary: return FinanceEditor.span(ns, _draft, channel, key)}
	FinanceRows.spending(_spending_box, _book, _ctx)
	FinanceRows.revenue(_revenue_box, _book, _state, _loader, _open_groups, _toggle_group, _ctx)
	_table.measure(_book["groups"])
	_paint(ns)
	# The request is the rebuild's: with no editor to land on (a birth taken back) it dies here, or the next row opened
	# by the mouse would take the keyboard unasked.
	if _focus_wanted and _editor != null:
		_focus_editor.call_deferred(_editor)
	_focus_wanted = false


## The Go's landing, a frame after the build: the editor may have been rebuilt or closed since (a stale one is skipped).
func _focus_editor(editor: FinanceEditor) -> void:
	# The editor is laid out two frames after the build (#439's lesson): a scroll read before that lands on a stale place.
	for _i in 2:
		if not is_inside_tree():
			return
		await get_tree().process_frame
	if is_inside_tree() and is_instance_valid(editor) and editor.is_inside_tree() and _scroll.is_ancestor_of(editor):
		_scroll.ensure_control_visible(editor)
		editor.focus_lever()


## What changes without a rebuild: the rows' figures, the footer, the line about the draft and the ranges.
func _paint(ns) -> void:
	# Before the first build there are no rows to repaint: the rebuild (and its own paint) comes first.
	if _ctx.is_empty():
		_dirty = true
		return
	_paint_due = false
	var scale := UiTheme.text_scale()
	_ranges.custom_minimum_size.y = ranges_height(scale)
	if FinanceAutumn.sweep(_state, _loader, _draft):
		_open_id = ""
		_on_structure_changed()
		_autumn_dropped = true
	FinanceRows.paint_rates(_ctx)
	_foot.refresh(_state, _loader, _draft, _price)
	# A document with nothing to say (the draft discarded or tabled) is put away; one with a draft follows it.
	if _draft.is_empty():
		_put_sheet_away()
	_sheet.refresh()
	var drafted: bool = not _draft.is_empty()
	# One screen, one figure (the parent's ruling after #368): the ranges forecast and the deficit line price the same whole
	# bill as the footer and the sheet (FinancePrice.whole), not the new rows alone. The ranges forecast cannot take a kind
	# put in force nor a tabled programme's or fund's cost: its debt range is the whole bill less those two.
	var whole := {}
	if drafted:
		whole = _price.whole(_loader, _draft, String(FinanceRead.draft(_state, _loader, _draft.bill())["refusal"]) != "")
	_forecast.want(FinanceMoves.wanted(whole["pending"] if drafted else _draft.pending(), _draft), drafted or _draft.has_moves())
	var note := Strings.t("The autumn month is over: its creations and abolitions were taken out of the draft.") + " " if _autumn_dropped else ""
	# The deficit with the draft is the tray's figure (pass 2 T10: each number once); the note says only what the ranges hold.
	_with.text = note + (Strings.t("With your changes:") if drafted else "")
	_with.tooltip_text = _with.text
	for child in _ranges.get_children():
		_ranges.remove_child(child)
		child.queue_free()
	var rows: Dictionary = _forecast.rows(ns)
	var said: Array = _forecast.growth_lines(ns)
	_growth.custom_minimum_size.x = growth_width(_growth_effect)
	_growth_effect.text = said[0]
	_growth_gdp.text = said[1]
	_growth_trend.text = said[2]
	# Undrafted, the trend sits under the heading and the two empty lines keep their room: one height, drafted or not.
	_growth.move_child(_growth_trend, 1 if said[0] == "" else 3)
	for entry in [["proj_unemployment", Strings.t("Unemployment, 2 years")], ["proj_debt", Strings.t("Debt, 2 years")]]:
		var pair: Array = rows.get(entry[0], ["…", "…"])
		var box := PanelKit.figure(_ranges, String(pair[1] if drafted or _draft.has_moves() else pair[0]), entry[1])
		box.custom_minimum_size.x = range_width(box.get_child(0) as Label, String(entry[0]))


## The width the page stops at in columns (window_manager.gd reads it); INF as one table.
func page_cap() -> float:
	return _table.cap()


## The sentence the page is for. Its figures are FIGURE-sized, the rest LEAD, as the brief asks.
func _sentence() -> String:
	var lead := int(round(UiTheme.SIZE_LEAD * UiTheme.text_scale()))
	var big := int(round(UiTheme.SIZE_FIGURE * UiTheme.text_scale()))
	var f := func(text: String) -> String: return "[font_size=%d][b]%s[/b][/font_size]" % [big, text]
	# A surplus is never a negative deficit (the author, 2026-11-28): its own sentence, and the sizes unsigned.
	var words := Strings.t("Revenue is %s and spending %s: the deficit is %s (%s%% of GDP). Debt stands at %s%% of GDP.")
	if float(_book["deficit_bn"]) < 0.0:
		words = Strings.t("Revenue is %s and spending %s: the surplus is %s (%s%% of GDP). Debt stands at %s%% of GDP.")
	# Each sum brings its own unit, only its figure set large: under half a billion it keeps a decimal or goes
	# smaller, never "0 bn".
	var sum := func(key: String) -> String:
		var text := EffectsStrip.whole_text(float(_book[key]))
		# The figure ends at the first space, of either kind; a language may set none before its unit.
		var gap := text.replace("\u00a0", " ").find(" ")
		var unit := gap if gap >= 0 else text.length()
		return f.call(text.left(unit)) + text.substr(unit)
	var said := words % [sum.call("revenue_bn"), sum.call("spending_bn"), sum.call("deficit_bn"),
		Num.f(absf(float(_book["deficit_pct"])), 2), f.call(Num.f(float(_book["debt_pct"]), 0))]
	# No break between a figure and its unit.
	return "[font_size=%d]%s[/font_size]" % [lead, said.replace("[/font_size] ", "[/font_size]\u00a0").replace(" %", "\u00a0%")]


## The table's one money scale: the largest row today (a line, a kind, a part no rate sets), with SCALE_ROOM over it.
func _money_scale() -> float:
	var top := maxf(float(_book["other_revenue_bn"]), maxf(float(_book["other_spending_bn"]), float(_book["service_bn"])))
	for line in _book["lines"]:
		top = maxf(top, float(line["bn"]))
	for group in _book["groups"]:
		for kind in (group["kinds"] as Array) + (group["folded"] as Array):
			top = maxf(top, float(kind["yield_bn"]))
	return maxf(top, 1.0) * SCALE_ROOM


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
	for button: Control in _table.find_children("*", "BaseButton", true, false):  # i18n: ok a class name
		if button.is_visible_in_tree() and button.focus_mode == Control.FOCUS_ALL and view.encloses(button.get_global_rect()):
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


## A range's box, wide enough for its widest figure while it updates (the forecast's own words), in `figure`'s font.
static func range_width(figure: Label, key: String) -> float:
	var worst: Array = RANGES_WIDEST[key]
	var said := Num.f(float(worst[0]), int(worst[1]))
	var widest := Strings.t("%s to %s%%") % [said, said] + Forecast.UPDATING
	var font := figure.get_theme_font("font")
	return ceilf(font.get_string_size(widest, HORIZONTAL_ALIGNMENT_LEFT, -1, figure.get_theme_font_size("font_size")).x)


## The growth rows' width, from the first paint: their widest sentence while it updates, in `line`'s font.
static func growth_width(line: Label) -> float:
	var font := line.get_theme_font("font")
	var widest := 0.0
	for said: String in [Forecast.effect_text(-8.8, -8.8), Forecast.effect_text(-8.8, 0.0), Forecast.effect_text(0.0, -8.8),
			Forecast.gdp_text(-8.8)]:
		widest = maxf(widest, font.get_string_size(said + Forecast.UPDATING, HORIZONTAL_ALIGNMENT_LEFT, -1,
			line.get_theme_font_size("font_size")).x)
	return ceilf(widest)


## The ranges row's height at a text size.
static func ranges_height(scale: float) -> float:
	return ceilf((UiTheme.SIZE_FIGURE * RANGES_FIGURE_LINE + RANGES_CAPTION_LINES * UiTheme.SIZE_SMALL * RANGES_CAPTION_LINE + 8.0) * scale)


## A draft move: the figures repaint in place, the rows stay where they are.
func _on_moved() -> void:
	_autumn_dropped = false
	_paint_due = true


func _make_editor(channel: String, key: String) -> Control:
	var editor := FinanceEditor.new()
	editor.autumn = FinanceBill.autumn_open(_state, _loader)
	var lever: Array = (_ctx.get("levers", {}) as Dictionary).get(FinanceRows.row_id(channel, key), [])
	editor.row_lever = lever[0] if not lever.is_empty() else null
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


## A row's name pressed: its editor opens under it, or closes if it was the open one.
func _on_open(id: String) -> void:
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
	var result := FinanceBill.withdraw(_state)
	_stamp = ""
	_dirty = true
	committed.emit(before, result)


## The control this page exists to let the player press: the draft's verb, else the bill's sheet.
func primary_action() -> Control:
	return _foot.primary_action()
