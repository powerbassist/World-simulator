extends SceneTree

## Headless test: godot --headless --script res://tests/test_finance_editor.gd
## Non-zero exit on any failure.
##
## V5.3 screen 4, Finances slice 2: the rows are the controls. Pinned: opening a row drafts nothing (for every
## row of the four playable nations, so an off-grid rate is never snapped); the slider steps by the SIM's step, or
## a finer one where that step is worth more than about 0.1 % of GDP (the "One step" line stays the sim's), and stands on the kind's range, a spending line on its reach either side of today; a drag writes the draft and
## repaints the figures in place WITHOUT rebuilding the slider that is being held; a typed rate is exact and
## held to the range; a word in the box is put back; the effect line is the strip's own figure; the footer's one
## button tables the draft, is never a dead verb (a refusal disables it and says why), and a tabled row is locked
## "at vote" until the bill is withdrawn; the brackets are a lever of the income row; a Go from the goal panel
## opens its row and its folded group.

const GameState = preload("res://src/core/game_state.gd")
const FinancesPanel = preload("res://src/ui/finances_panel.gd")
const FinanceRows = preload("res://src/ui/finance_rows.gd")
const FinanceDraft = preload("res://src/ui/finance_draft.gd")
const FinanceRead = preload("res://src/sim/finance_read.gd")
const Labels = preload("res://src/ui/labels.gd")
const FinanceLever = preload("res://src/ui/finance_lever.gd")
const EffectsStrip = preload("res://src/ui/effects_strip.gd")
const FinancePrice = preload("res://src/ui/finance_price.gd")
const Budget = preload("res://src/sim/budget.gd")
const FinanceList = preload("res://src/ui/finance_list.gd")
const LedgerBox = preload("res://src/ui/ledger_box.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")
const TaxLibrary = preload("res://src/core/tax_library.gd")
const Strings = preload("res://src/ui/strings.gd")
const BillVerbs = preload("res://src/ui/bill_verbs.gd")
const Sectors = preload("res://src/sim/sectors.gd")
const DateText = preload("res://src/ui/date_text.gd")
const FinanceMoves = preload("res://src/ui/finance_moves.gd")
const FinanceQueue = preload("res://src/ui/finance_queue.gd")
const Tones = preload("res://src/ui/ui_theme.gd")

var _failures: Array[String] = []
var _loader
var _state
var _panel
var _frame := 0
var _head_tall := 0.0
var _rows_y := 0.0


func _init() -> void:
	_loader = DataLoader.new()
	_loader.load_all()
	if not _loader.errors.is_empty():
		_fail("data did not load cleanly: %s" % [_loader.errors])
		_finish()
		return
	Strings.set_language("en")
	_panel = FinancesPanel.new()
	root.add_child(_panel)


func _process(_delta: float) -> bool:
	_frame += 1
	match _frame:
		1:
			_panel.show()
			# The docked width: wraps (the ranges' captions) only match the game's at about this size.
			_panel.size = Vector2(1240, 820)
			for nation in ["FRA", "GBR", "DEU", "POL"]:
				_check_opening_every_row_drafts_nothing(nation)
			_state = GameState.new_game(_loader, "FRA")
			_panel.setup(_state, _loader)
		3:
			_check_the_slider_grid_and_range()
			_check_a_short_drag_is_a_small_move()
			_check_a_click_opens_the_row()
			_check_a_drag_repaints_in_place()
			_check_a_typed_rate_is_exact()
			_check_a_refused_entry_puts_the_figure_back()
			_check_the_effect_line_is_the_strips_figure()
			_check_a_cut_reads_a_step_down()
			_check_a_rate_step_is_counted_in_points()
			_check_the_brackets_are_a_lever_of_income()
			_check_a_held_slot_queues_the_budget()
			_check_a_held_slot_refuses_what_the_slot_would_drop()
			_check_table_locks_the_rows_and_withdraw_frees_them()
			_check_another_row_and_a_reopen_keep_the_draft()
			_check_a_refused_table_keeps_the_draft()
			_check_an_amendment_adds_to_the_tabled_bill()
			_check_a_spending_line_stops_at_zero()
			_check_the_brackets_are_priced_end_to_end()
			_check_a_state_move_reaches_an_open_editor()
			_check_the_price_cache_reprices_after_eviction()
			_check_spending_rows_are_priced()
			_check_a_tabled_row_never_opens()
			_check_discard_drops_the_draft()
			_check_the_footer_says_the_forecast()
			_check_leaving_an_untouched_off_grid_row_drafts_nothing()
			_check_a_sweep_waits_for_the_hand()
			_check_the_unset_lines_say_what_they_hold()
			_check_a_text_size_change_rebuilds_the_page()
			_check_withdraw_keeps_the_draft()
			_check_a_go_opens_the_folded_row()
			_panel._open_id = ""
			_panel._stamp = ""
			_panel._dirty = true
			_panel._process(0.0)
			_panel._forecast.state_changed()
			_panel._paint(_state.player())
		4:
			_rows_y = _revenue_row_y()
			_panel._forecast.drain()
			_panel._paint(_state.player())
		5:
			if absf(_revenue_row_y() - _rows_y) > 0.5:
				_fail("the rows moved %s px when the forecast settled (QA's B1)" % (_revenue_row_y() - _rows_y))
			_head_tall = _panel._head.size.y
			_check_the_head_holds("once settled")
			# The first draft move, "computing ..." again, then settled: the rows stay where they were.
			_panel._draft.set_value(FinanceDraft.TAX, "income", float(_state.player().tax_rates_pct["income"]) + 2.0)
			_panel._paint(_state.player())
		6:
			if absf(_revenue_row_y() - _rows_y) > 0.5:
				_fail("the rows moved %s px on the first draft move" % (_revenue_row_y() - _rows_y))
			_check_the_head_holds("computing a draft")
			_panel._forecast.drain()
			_panel._paint(_state.player())
		7:
			if absf(_revenue_row_y() - _rows_y) > 0.5:
				_fail("the rows moved %s px when the drafted forecast settled" % (_revenue_row_y() - _rows_y))
			_check_the_head_holds("with the draft settled")
			_panel._draft.revert()
			_panel._paint(_state.player())
		8:
			if absf(_revenue_row_y() - _rows_y) > 0.5:
				_fail("the rows moved %s px when the draft was dropped" % (_revenue_row_y() - _rows_y))
			_panel.open_row(FinanceDraft.TAX, "vat")
			_panel._process(0.0)
		12:
			# The Go puts the cursor on that row's own lever, once the editor is laid out (two frames after the build: G3 S4).
			if _panel._editor == null or root.gui_get_focus_owner() != _panel._editor._slider:
				_fail("a Go did not put the cursor on the row's slider")
			# QA's TAKE on #443 (pass 2 T1's sibling): a tax in force at 0 % (the wealth tax); the wheel over it scrolls the books, never the rate.
			_panel._draft.revert()
			root.gui_release_focus()  # the Go's focus on VAT's lever holds the rebuild off
			_panel.open_row(FinanceDraft.TAX, "wealth")
			_panel._process(0.0)
		15:
			var slider: HSlider = _panel._editor._slider if _panel._editor != null else null
			if slider == null or not slider.is_visible_in_tree():
				_fail("premise: the wealth tax's open row shows no slider")
			else:
				for down in [true, false]:
					var wheel := InputEventMouseButton.new()
					wheel.button_index = MOUSE_BUTTON_WHEEL_UP
					wheel.pressed = down
					wheel.factor = 1.0
					wheel.position = slider.get_global_rect().get_center()
					wheel.global_position = wheel.position
					root.push_input(wheel, true)
				_panel._process(0.0)
				if not _panel._draft.is_empty():
					_fail("the wheel over the wealth tax's slider drafted %d change(s)" % _panel._draft.count())
			_check_a_tax_with_no_bar_drags_as_finely()
			_finish()
	return false


## The y of the first revenue row, on screen: what a click lands on.
## The head keeps one height, computing, settled, drafted or not, and every tile is inside it.
func _check_the_head_holds(state: String) -> void:
	var head: Control = _panel._head
	if absf(head.size.y - _head_tall) > 0.5:
		_fail("%s the head is %s px, it was %s" % [state, head.size.y, _head_tall])
	for label: Control in [_panel._head.standing.deficit, _panel._head.standing.debt, _panel._head.standing.lines["debt"]["figure"]]:
		if not head.get_global_rect().grow(0.5).encloses(label.get_global_rect()):
			_fail("%s a head figure at %s runs out of the head at %s" % [state, label.get_global_rect(), head.get_global_rect()])


func _revenue_row_y() -> float:
	return (_panel._revenue_box.get_child(0) as Control).global_position.y


func _open(id: String) -> void:
	_panel._open_id = id
	_panel._stamp = ""
	_panel._dirty = true
	_panel._process(0.0)


func _editor():
	return _panel._editor


## The rows a rate sets, by id (the others hold no lever).
func _rate_rows() -> Array:
	return _panel._ctx["rows"].keys().filter(func(id) -> bool: return _panel._ctx["rows"][id]["channel"] != "")


## The row's rate wears the draft's blue: it is the new rate.
func _drafted(id: String) -> bool:
	return (_panel._ctx["rows"][id]["rate"] as Label).theme_type_variation == ControlStyle.DRAFTED


func _check_opening_every_row_drafts_nothing(nation: String) -> void:
	var state = GameState.new_game(_loader, nation)
	_panel.setup(state, _loader)
	_panel._process(0.0)
	var ids: Array = _rate_rows()
	# A folded kind has no row until its group opens: open them all so every kind is a row.
	for gid in FinanceRows.GROUP_NAME:
		_panel._open_groups[gid] = true
	_panel._stamp = ""
	_panel._dirty = true
	_panel._process(0.0)
	ids = _rate_rows()
	if ids.size() < 6:
		_fail("%s: only %d editable rows" % [nation, ids.size()])
	for id in ids:
		_open(String(id))
		if _editor() == null:
			_fail("%s: opening %s built no editor" % [nation, id])
		if not _panel._draft.is_empty() or _panel._draft.bill() != {}:
			_fail("%s: opening %s drafted something: %s" % [nation, id, _panel._draft.bill()])
	_panel._open_groups.clear()


func _check_the_slider_grid_and_range() -> void:
	var ns = _state.player()
	for gid in FinanceRows.GROUP_NAME:
		_panel._open_groups[gid] = true
	for kind in ns.tax_rates_pct:
		_open(FinanceRows.row_id(FinanceDraft.TAX, String(kind)))
		var slider: HSlider = _editor()._slider
		# Never coarser than the sim's, and one step never worth much over 0.1 % of GDP (1, 2 or 5, so up to 0.16);
		# where the sim's own step is that small, it is the sim's.
		var sim: float = TaxLibrary.step_pct(ns, String(kind))
		var yields: Dictionary = FinanceRead.step_yields(ns)[kind]  # a bar at 0 % has no money of its own (QA on #507)
		var per_unit: float = slider._per_unit if slider is FinanceLever else float(yields.get("up_bn", 0.0)) / sim
		var worth: float = per_unit / ns.gdp_eur_bn
		if slider.step > sim + 1e-9 or slider.step * worth > 0.0016:
			_fail("%s's slider steps by %s (%s of GDP), the sim's step is %s" % [kind, slider.step, slider.step * worth, sim])
		if sim * worth <= 0.001 and not is_equal_approx(slider.step, sim):
			_fail("%s's slider steps by %s though the sim's %s is already fine" % [kind, slider.step, sim])
		var span: Array = ns.tax_library[kind]["rate_range_pct"]
		if not is_equal_approx(slider.min_value, float(span[0])) or not is_equal_approx(slider.max_value, float(span[1])):
			_fail("%s's slider stands on %s to %s, the range is %s" % [kind, slider.min_value, slider.max_value, span])
	_open(FinanceRows.row_id(FinanceDraft.SPENDING, "health"))
	var live := float(ns.spending_pct_gdp["health"])
	var line: HSlider = _editor()._slider
	# The track is the line's whole range (the knob reads as the level); the reach is what a drag may take.
	if not is_equal_approx(line.min_value, 0.0) or not is_equal_approx(line.max_value, 30.0):
		_fail("a spending line's track is %s to %s, not 0 to 30" % [line.min_value, line.max_value])
	if not is_equal_approx(_editor()._lo, maxf(0.0, live - 5.0)) or not is_equal_approx(_editor()._hi, live + 5.0):
		_fail("a spending line's reach is %s to %s around %s" % [_editor()._lo, _editor()._hi, live])
	line.value = 30.0
	if not is_equal_approx(_panel._draft.value(FinanceDraft.SPENDING, "health"), live + 5.0):
		_fail("a drag past the reach drafts %s, not the reach's end" % _panel._draft.value(FinanceDraft.SPENDING, "health"))
	if not is_equal_approx(line.value, live + 5.0):
		_fail("the knob stays past the reach at %s" % line.value)
	_panel._open_groups.clear()
	_panel._draft.revert()


## The closing gate's pain 6: a 10 px drag moved Infrastructure by 2.3 points of GDP. A drag is relative and fine --
## about 0.1 % of GDP for a few pixels on every row with money -- the arrows are one step, the box takes any figure.
func _check_a_short_drag_is_a_small_move() -> void:
	var ns = _state.player()
	for gid in FinanceRows.GROUP_NAME:
		_panel._open_groups[gid] = true
	var id := FinanceRows.row_id(FinanceDraft.SPENDING, "infrastructure")
	_open(id)
	var live := float(ns.spending_pct_gdp["infrastructure"])
	var bar: FinanceLever = _panel._ctx["rows"][id]["bar"]
	_drag(bar, 10.0)
	var moved: float = _panel._draft.value(FinanceDraft.SPENDING, "infrastructure") - live
	if moved <= 0.0 or moved > 0.2 + 1e-6:
		_fail("a 10 px drag moved infrastructure by %s %% of GDP" % moved)
	_panel._draft.revert()
	_panel._on_structure_changed()
	_panel._process(0.0)
	bar = _panel._ctx["rows"][id]["bar"]
	bar.grab_focus()
	var key := InputEventKey.new()
	key.keycode = KEY_RIGHT
	key.pressed = true
	bar.get_viewport().push_input(key, true)
	if not is_equal_approx(_panel._draft.value(FinanceDraft.SPENDING, "infrastructure"), live + bar.step):
		_fail("an arrow moved infrastructure to %s from %s" % [_panel._draft.value(FinanceDraft.SPENDING, "infrastructure"), live])
	root.gui_release_focus()
	_open(id)
	for figure in [float(_editor()._hi), float(_editor()._lo)]:
		var box: LineEdit = _editor()._box
		box.text = str(figure)
		box.text_submitted.emit(box.text)
		if not is_equal_approx(_panel._draft.value(FinanceDraft.SPENDING, "infrastructure"), figure):
			_fail("the box did not set %s: %s" % [figure, _panel._draft.value(FinanceDraft.SPENDING, "infrastructure")])
	_panel._draft.revert()
	_panel._on_structure_changed()
	_panel._process(0.0)
	# The same rule on every row with money: no pixel is worth more than 0.02 % of GDP, nor more than a fifth of a step.
	# VAT's own step is 2 points, over 1 % of GDP: dragged and arrowed it is a fine one.
	var vat := FinanceRows.row_id(FinanceDraft.TAX, "vat")
	_open(vat)
	var vat_bar: FinanceLever = _panel._ctx["rows"][vat]["bar"]
	_drag(vat_bar, 10.0)
	var vat_moved: float = (_panel._draft.value(FinanceDraft.TAX, "vat") - float(ns.tax_rates_pct["vat"])) * vat_bar._per_unit / ns.gdp_eur_bn
	if vat_moved <= 0.0 or vat_moved > 0.0025:
		_fail("a 10 px drag moved VAT's money by %s of GDP" % vat_moved)
	_panel._draft.revert()
	_panel._on_structure_changed()
	_panel._process(0.0)
	# The editor's own slider (the brackets; a kind with no money on its bar) drags the same way: a press moves nothing.
	_open(FinanceRows.row_id(FinanceDraft.TAX, "income"))
	var brackets: HSlider = _editor()._brackets
	var level := brackets.value
	var away := InputEventMouseButton.new()
	away.button_index = MOUSE_BUTTON_LEFT
	away.pressed = true
	away.position = Vector2(brackets.size.x - 2.0, brackets.size.y * 0.5)
	away.global_position = brackets.global_position + away.position
	brackets.get_viewport().push_input(away, true)
	var up := away.duplicate() as InputEventMouseButton
	up.pressed = false
	brackets.get_viewport().push_input(up, true)
	if not is_equal_approx(brackets.value, level) or not _panel._draft.is_empty():
		_fail("a click on the brackets slider moved it to %s" % brackets.value)
	brackets._gui_input(away)
	if brackets.value != level:
		_fail("the brackets slider jumps to the pointer: %s" % brackets.value)
	brackets._gui_input(up)
	root.gui_release_focus()
	var most: float = ns.gdp_eur_bn * 0.0002
	var rows := 0
	for row_id in _rate_rows():
		var lever: FinanceLever = _panel._ctx["rows"][row_id]["bar"]
		if not lever.can_drag():
			continue
		rows += 1
		if lever.per_px() * lever._per_unit > most + 1e-6 or lever.per_px() > lever.step / 5.0 + 1e-9:
			_fail("%s: a pixel is %s bn and %s of its rate (step %s)" % [row_id, lever.per_px() * lever._per_unit, lever.per_px(), lever.step])
	if rows < 8:
		_fail("premise: only %d rows can be dragged" % rows)
	_panel._open_groups.clear()
	_panel._stamp = ""
	_panel._dirty = true
	_panel._process(0.0)


## Design gate on #507: a press opens that row, never shuts it; on a row not yet picked it moves nothing, however far it
## travels.
func _check_a_click_opens_the_row() -> void:
	var health := FinanceRows.row_id(FinanceDraft.SPENDING, "health")
	var education := FinanceRows.row_id(FinanceDraft.SPENDING, "education")
	_panel._open_id = ""
	_panel._on_structure_changed()
	_panel._process(0.0)
	_drag(_panel._ctx["rows"][health]["bar"], 20.0)
	_panel._process(0.0)
	if not _panel._draft.is_empty():
		_fail("a drag on a row not picked drafted %s" % _panel._draft.bill())
	_panel._draft.revert()
	_panel._on_structure_changed()
	_panel._process(0.0)
	for _i in 2:
		_drag(_panel._ctx["rows"][health]["bar"], 0.0)
		_panel._process(0.0)
		if _panel._open_id != health or _editor() == null:
			_fail("click %d on health's bar left '%s' open" % [_i + 1, _panel._open_id])
	_drag(_panel._ctx["rows"][education]["bar"], 1.0)  # a touch too small to move it is a click
	_panel._process(0.0)
	if _panel._open_id != education or not _panel._draft.is_empty():
		_fail("a touch on education's bar left '%s' open, drafting %s" % [_panel._open_id, _panel._draft.bill()])


## QA's TAKE on #507: the wealth tax (in force at 0 %) drags on the editor's own slider, by the same rule as a row's
## bar: 10 px was 2 % of GDP there.
func _check_a_tax_with_no_bar_drags_as_finely() -> void:
	for nation in ["FRA", "GBR", "DEU", "POL"]:
		var state = GameState.new_game(_loader, nation)
		_panel.setup(state, _loader)
		_panel._draft.revert()
		root.gui_release_focus()  # a focused slider holds the page's rebuild off
		_panel._process(0.0)
		for gid in FinanceRows.GROUP_NAME:
			_panel._open_groups[gid] = true
		_open(FinanceRows.row_id(FinanceDraft.TAX, "wealth"))
		var ns = state.player()
		var yields: Dictionary = FinanceRead.step_yields(ns)["wealth"]
		var per_unit := float(yields["up_bn"]) / float(yields["step"])
		var slider: HSlider = _editor()._slider
		if not is_zero_approx(slider.value):
			_fail("%s premise: the wealth tax is not at 0" % nation)
			continue
		_drag(slider, 10.0)
		var moved := float(_panel._draft.value(FinanceDraft.TAX, "wealth")) * per_unit / float(ns.gdp_eur_bn)
		if moved <= 0.0 or moved > 0.0025:
			_fail("%s: a 10 px drag on the wealth tax moved %s of GDP" % [nation, moved])
		if slider.step * per_unit > float(ns.gdp_eur_bn) * 0.0016:
			_fail("%s: one arrow step on the wealth tax is worth %s bn" % [nation, slider.step * per_unit])


## A press on the bar, `px` of travel, a release: straight to the slider, wherever the page has scrolled it.
func _drag(bar: HSlider, px: float) -> void:
	if bar.size.x < 100.0:  # a row rebuilt within this frame has no place yet
		bar.size = Vector2(800.0, 34.0)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(bar.x_of(bar.value) if bar is FinanceLever else 4.0, bar.size.y * 0.5)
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


func _check_a_drag_repaints_in_place() -> void:
	var id := FinanceRows.row_id(FinanceDraft.TAX, "vat")
	_open(id)
	var slider: HSlider = _editor()._slider
	var first := slider.get_instance_id()
	var live := float(_state.player().tax_rates_pct["vat"])
	slider.value = live + slider.step
	_panel._process(0.0)
	slider.value = live + 2.0 * slider.step
	_panel._process(0.0)
	if _editor()._slider.get_instance_id() != first:
		_fail("a drag rebuilt the slider that is being held")
	if not is_equal_approx(_panel._draft.value(FinanceDraft.TAX, "vat"), live + 2.0 * slider.step):
		_fail("the drag did not reach the draft")
	var cell: Label = _panel._ctx["rows"][id]["rate"]
	if not _drafted(id) or not cell.text.contains(LedgerBox.text(live + 2.0 * slider.step, TaxLibrary.step_decimals(_state.player(), "vat"))):
		_fail("the row's figure does not show the move: '%s'" % cell.text)
	if not _panel._foot.visible or not _panel._foot.find_child("Table", true, false).visible:
		_fail("a drafted row did not bring up the footer's one button")
	if not _panel._foot._count.text.to_lower().contains("1 change"):
		_fail("the rail does not count the row: '%s'" % _panel._foot._count.text)
	_panel._draft.revert()
	_panel._paint(_state.player())


func _check_a_typed_rate_is_exact() -> void:
	var ns = _state.player()
	_open(FinanceRows.row_id(FinanceDraft.TAX, "income"))
	var box: LineEdit = _editor()._box
	box.text = "22,35"
	box.text_submitted.emit(box.text)
	if absf(_panel._draft.value(FinanceDraft.TAX, "income") - 22.35) > 1e-9:
		_fail("a typed 22,35 drafts %s" % _panel._draft.value(FinanceDraft.TAX, "income"))
	if _panel._draft.bill().get("tax_rates_pct", {}).keys() != ["income"]:
		_fail("a typed rate tables more than its own row: %s" % [_panel._draft.bill()])
	box.text = "9999"
	box.text_submitted.emit(box.text)
	if _panel._draft.value(FinanceDraft.TAX, "income") != float(ns.tax_library["income"]["rate_range_pct"][1]):
		_fail("a typed rate past the ceiling drafts %s" % _panel._draft.value(FinanceDraft.TAX, "income"))
	_panel._draft.revert()


func _check_a_refused_entry_puts_the_figure_back() -> void:
	_open(FinanceRows.row_id(FinanceDraft.TAX, "vat"))
	var box: LineEdit = _editor()._box
	var shown := box.text
	box.text = "lots"
	box.text_submitted.emit(box.text)
	if box.text != shown or not _panel._draft.is_empty():
		_fail("a word in the box drafted VAT or left '%s' for '%s'" % [box.text, shown])


func _check_the_effect_line_is_the_strips_figure() -> void:
	_open(FinanceRows.row_id(FinanceDraft.TAX, "vat"))
	var slider: HSlider = _editor()._slider
	slider.value = float(_state.player().tax_rates_pct["vat"]) + 2.0 * slider.step
	var gain: float = _panel._price.balance_bn(_panel._draft.pending())
	var want := EffectsStrip.money_text(gain)
	if not _editor().get_node("Effect").text.contains(want):
		_fail("the effect line says '%s', the strip's figure is %s" % [_editor().get_node("Effect").text, want])
	if gain <= 0.0:
		_fail("raising VAT does not book a gain (%s)" % gain)
	_panel._draft.revert()
	_check_the_editor_never_reads_zero_for_a_sum()


## T10 on #468: a small sum reads in millions on the open row too, as the Books column over it does.
func _check_the_editor_never_reads_zero_for_a_sum() -> void:
	# A folded kind has no row, so no editor, until its group opens.
	for gid in FinanceRows.GROUP_NAME:
		_panel._open_groups[gid] = true
	_open(FinanceRows.row_id(FinanceDraft.TAX, "capital_gains"))
	_editor()._write(FinanceDraft.TAX, "capital_gains", _panel._draft.live(FinanceDraft.TAX, "capital_gains") + 0.1)
	var said := EffectsStrip.sum_text(_panel._price.balance_bn(_panel._draft.pending()))
	if not said.ends_with("\u00a0m\u00a0€") or not _editor().get_node("Effect").text.contains(said):
		_fail("a small change's effect line says '%s', want %s in millions" % [_editor().get_node("Effect").text, said])
	_panel._draft.revert()
	# And a tax whose one step yields less than a tenth of a billion.
	var yields: Dictionary = FinanceRead.step_yields(_state.player())
	var small := yields.keys().filter(func(k) -> bool: return absf(float(yields[k].get("up_bn", 1.0))) < 0.1 and float(yields[k].get("up_bn", 1.0)) != 0.0)
	if small.is_empty():
		_fail("premise: no tax in force has a step under 0.1 bn")
		return
	_open(FinanceRows.row_id(FinanceDraft.TAX, String(small[0])))
	var want := "%s a year." % EffectsStrip.sum_text(float(yields[small[0]]["up_bn"]))
	var steps: Array = _editor().find_children("OneStep", "Label", true, false)  # i18n: ok a node name
	if steps.size() != 1 or not (steps[0] as Label).text.ends_with(want):
		_fail("%s's step line reads %s, want it to end '%s'" % [small[0], steps.map(func(l) -> String: return l.text), want])


func _check_the_brackets_are_a_lever_of_income() -> void:
	_open(FinanceRows.row_id(FinanceDraft.TAX, "vat"))
	if _editor().get_node_or_null("BracketsBox") != null:
		_fail("the brackets sit on VAT's row")
	_open(FinanceRows.row_id(FinanceDraft.TAX, "income"))
	var box: LineEdit = _editor().find_child("BracketsBox", true, false)
	if box == null:
		_fail("the income row has no brackets lever")
		return
	var live := float(_state.player().tax_progressivity)
	box.text = str(live + 0.2)
	box.text_submitted.emit(box.text)
	if not _panel._draft.bill().has(FinanceDraft.BRACKETS):
		_fail("the brackets lever did not draft: %s" % [_panel._draft.bill()])
	_panel._draft.revert()


## G13 (blind play 11-28): a cut still read "A step up angers". The line follows the draft's direction, and a cut is
## read as a step down of its own: the model counts the deficit, so a cut is not a rise's mirror.
func _check_a_cut_reads_a_step_down() -> void:
	_open(FinanceRows.row_id(FinanceDraft.SPENDING, "health"))
	var live := float(_panel._draft.live(FinanceDraft.SPENDING, "health"))
	_who_says("untouched", false)
	_editor()._write(FinanceDraft.SPENDING, "health", live - 0.5)
	_who_says("a cut", true)
	_editor()._write(FinanceDraft.SPENDING, "health", live + 0.5)
	_who_says("a rise", false)
	_panel._draft.revert()


func _who_says(when: String, down: bool) -> void:
	var texts: Array = _editor().find_children("*", "Label", true, false).filter(func(l) -> bool: return not l.is_queued_for_deletion()).map(func(l) -> String: return l.text)  # i18n: ok a class name
	var read: Dictionary = FinanceRead.line_blocs(_state, _loader, "health", down)
	var heads := ["A step down pleases", "A step down angers"] if down else ["A step up pleases", "A step up angers"]
	var stale := ["A step up pleases", "A step up angers"] if down else ["A step down pleases", "A step down angers"]
	if stale.any(func(h: String) -> bool: return texts.has(Strings.t(h))):
		_fail("%s: the row still says the other direction: %s" % [when, texts])
	for i in 2:
		var pairs: Array = read["gains"] + read["loses"]
		var names := pairs.filter(func(p) -> bool: return float(p[1]) > 0.0 if i == 0 else float(p[1]) < 0.0).map(func(p) -> String: return Labels.bloc(String(p[0])))
		var at := texts.find(Strings.t(heads[i]))
		if names.is_empty():
			if at >= 0:
				_fail("%s: '%s' is said with nobody to name" % [when, heads[i]])
		elif at < 0 or texts[at + 1] != ", ".join(names):
			_fail("%s: '%s' does not name %s: %s" % [when, heads[i], names, texts])


## G14: a tax rate's step is points of rate, never "%" ("One step (5 %)" read as five percent of the money).
func _check_a_rate_step_is_counted_in_points() -> void:
	_open(FinanceRows.row_id(FinanceDraft.TAX, "vat"))
	var said: Array = _editor().find_children("OneStep", "Label", true, false)  # i18n: ok a node name
	if said.size() != 1 or not (said[0] as Label).text.get_slice(":", 0).contains("point") or (said[0] as Label).text.get_slice(":", 0).contains("%") or not (said[0] as Label).text.begins_with("+"):
		_fail("the rate's step reads %s, want points" % [said.map(func(l) -> String: return l.text)])


## G2 (blind play 11-28): another bill holds the slot, so the bar's verb queues the draft and names the month it
## divides, behind the bills already queued; a full queue or a budget text already there greys it with its reason.
func _check_a_held_slot_queues_the_budget() -> void:
	var ns = _state.player()
	var held := {"law_id": "some_law", "vote_year": 2026, "vote_month": 1, "vote_day": 31}
	ns.tabled_bill = held.duplicate()
	ns.bill_queue = [{"law_id": "law_a"}, {"law_id": "law_b"}]
	var table := _redraft()
	var lands := BillVerbs.month_name(_state, 2)
	if table.disabled or table.text != Strings.t("Queue for %s") % lands:
		_fail("held slot: the verb reads '%s' (disabled %s), want a live 'Queue for %s'" % [table.text, table.disabled, lands])
	var day := BillVerbs.division(_state, 2)
	var when := DateText.day_long(int(day["day"]), int(day["month"]))
	var said: Label = _panel._foot._verdict
	if not said.visible or not said.text.contains(Strings.t("If queued, it divides on %s.") % when):
		_fail("held slot: the bar does not say, before the press, when it would divide: '%s'" % said.text)
	# One tone on the rail and the folded bar (Design R3 on #468).
	if said.theme_type_variation != Tones.WARN_TEXT:
		_fail("held slot: the rail's refusal beside a live queue verb is not amber: %s" % said.theme_type_variation)
	if not _panel._foot._title.text.contains(DateText.month_long(int(day["month"]))):
		_fail("held slot: the bar's title is not the month the bill lands in: '%s'" % _panel._foot._title.text)
	# The tag beside it dates the vote: the queued bill's own day, never this month's end.
	var tag := Strings.t("vote %s") % DateText.day_mon(int(day["day"]), int(day["month"]))
	if not _panel._foot._date.visible or _panel._foot._date_words().text != tag:
		_fail("held slot: the date tag reads '%s', want '%s'" % [_panel._foot._date_words().text, tag])
	# R8 on #464 (Design): amber while the verb can still queue, red only under a greyed one.
	if _panel._foot._strip._verdict.theme_type_variation != Tones.WARN_TEXT:
		_fail("held slot: the folded bar's verdict beside a live queue verb is not amber: %s" % _panel._foot._strip._verdict.theme_type_variation)
	var heard := []
	_panel.committed.connect(func(_before: Dictionary, tabling: Dictionary) -> void: heard.append(tabling), CONNECT_ONE_SHOT)
	table.pressed.emit()
	if ns.tabled_bill != held or ns.bill_queue.size() != 3 or not (ns.bill_queue[2] as Dictionary).has("finance"):
		_fail("held slot: the press did not queue the budget third: %s" % [ns.bill_queue])
	if heard.is_empty() or not bool(heard[0].get("queued", false)) or not _panel._draft.is_empty():
		_fail("held slot: the press is not told as queued, or the draft stands: %s" % [heard])
	_panel._foot._stamp = ""
	_panel._process(0.0)
	if not _panel._foot._text.text.contains(when) or not (_panel._foot.find_child("OpenBill", true, false) as Button).visible:
		_fail("queued: the empty bar does not say when the queued budget divides: '%s'" % _panel._foot._text.text)
	if not _panel._foot._date.visible or _panel._foot._date_words().text != tag:
		_fail("queued: the date tag reads '%s', want '%s'" % [_panel._foot._date_words().text, tag])
	# Pass 1: share moves alone beside a queued budget keep its sentence under the queued month's date.
	var sectors: Array = Sectors.shares(ns, _loader, "health").keys()
	_panel._draft.add_move("health", String(sectors[0]), String(sectors[1]), 0.01)
	_panel._foot._stamp = ""
	_panel._dirty = true
	_panel._process(0.0)
	if _panel._foot._table.text != Strings.t("Apply the moves"):
		_fail("premise: the bar is not on the moves-only verb: '%s'" % _panel._foot._table.text)
	if not _panel._foot._text.text.contains(when):
		_fail("queued, moves drafted: the bar dropped the queued budget's sentence: '%s'" % _panel._foot._text.text)
	# The folded line does not clip: the sentence there pushed the verbs off the bar. It rides the part that does.
	var strip = _panel._foot._strip
	if strip.line_text().contains(when) or not strip.verdict_text().contains(when):
		_fail("queued, moves drafted, folded: the line reads '%s', the clipped part '%s'" % [strip.line_text(), strip.verdict_text()])
	_panel._draft.revert()
	_panel._foot._stamp = ""
	_panel._dirty = true
	_panel._process(0.0)
	var gone := []
	_panel.go_requested.connect(func(id: String) -> void: gone.append(id), CONNECT_ONE_SHOT)
	(_panel._foot.find_child("OpenBill", true, false) as Button).pressed.emit()
	if gone != ["legislature"]:
		_fail("queued: Open the bill goes to %s, want the chamber's page" % [gone])
	table = _redraft()
	if not table.disabled or not _panel._foot._verdict.text.contains(Strings.t("A budget text is already queued.")):
		_fail("a second budget: the verb is live or the reason is missing: '%s'" % _panel._foot._verdict.text)
	ns.bill_queue = [{"law_id": "law_a"}, {"law_id": "law_b"}, {"law_id": "law_c"}]
	table = _redraft()
	if not table.disabled or not _panel._foot._verdict.text.contains(Strings.t("The queue holds three bills. Take one out first.")):
		_fail("full queue: the verb is live or the reason is missing: '%s'" % _panel._foot._verdict.text)
	if _panel._foot._strip._verdict.theme_type_variation != Tones.BAD_SMALL:
		_fail("full queue: the folded bar's verdict under a greyed verb is not red: %s" % _panel._foot._strip._verdict.theme_type_variation)
	ns.tabled_bill = {}
	ns.bill_queue = []
	_panel._draft.revert()
	_panel._foot._stamp = ""
	_panel._dirty = true
	_panel._process(0.0)


## Pass 2 on #464: the slot drops a queued bill that tabling's other checks refuse, so the verb asks them before it
## queues: a rate past its range, a forced passage the system has not. Down with the reason leading, nothing queued.
func _check_a_held_slot_refuses_what_the_slot_would_drop() -> void:
	var ns = _state.player()
	var formation: String = ns.formation_method
	ns.tabled_bill = {"law_id": "some_law", "vote_year": 2026, "vote_month": 1, "vote_day": 31}
	ns.bill_queue = []
	_panel._draft.revert()
	var span: Array = ns.tax_library["vat"]["rate_range_pct"]
	_panel._draft.set_value(FinanceDraft.TAX, "vat", float(span[1]) + 1.0)
	_panel._foot._stamp = ""
	_panel._dirty = true
	_panel._process(0.0)
	var table: Button = _panel._foot.find_child("Table", true, false)
	# R9: the check that greys the verb leads; waiting a month does not lift it.
	var why := Strings.t("Outside the tax's range.") + " " + Strings.t("Another bill holds this month's slot.")
	if not table.disabled or not _panel._foot._verdict.visible or not _panel._foot._verdict.text.begins_with(why):
		_fail("a rate past its range behind a held slot: the verb reads '%s' (disabled %s), '%s'" % [table.text, table.disabled, _panel._foot._verdict.text])
	if _panel._foot._verdict.theme_type_variation != Tones.BAD_SMALL:
		_fail("a rate past its range: the rail's refusal under a greyed verb is not red: %s" % _panel._foot._verdict.theme_type_variation)
	if _panel._foot._strip._verdict.theme_type_variation != Tones.BAD_SMALL:
		_fail("a rate past its range: the folded bar's verdict under a greyed verb is not red")
	FinanceMoves.table(_state, _loader, _panel._draft, false)
	if not ns.bill_queue.is_empty():
		_fail("a rate past its range was queued: %s" % [ns.bill_queue])
	ns.bill_queue = []
	ns.formation_method = "parliamentary_investiture"
	_redraft()
	FinanceMoves.table(_state, _loader, _panel._draft, true)
	if not ns.bill_queue.is_empty():
		_fail("a forced passage with no right to force was queued: %s" % [ns.bill_queue])
	# A units row says the register's own reason, as the register's sheet does.
	var said := String(FinanceQueue.verb(_state, _loader, "already_tabled",
		{"units": [{"type": "no_such_unit", "op": "build", "rows": []}]}).get("note", ""))
	if said != Strings.t("This nation does not build that kind of unit."):
		_fail("a units row behind a held slot: the verb says '%s', not the register's own reason" % said)
	ns.formation_method = formation
	ns.tabled_bill = {}
	ns.bill_queue = []
	_panel._draft.revert()
	_panel._foot._stamp = ""
	_panel._dirty = true
	_panel._process(0.0)


## A one-step VAT draft painted fresh; the bar's verb.
func _redraft() -> Button:
	_panel._draft.set_value(FinanceDraft.TAX, "vat", float(_state.player().tax_rates_pct["vat"]) + 2.0)
	_panel._foot._stamp = ""
	_panel._dirty = true
	_panel._process(0.0)
	return _panel._foot.find_child("Table", true, false)


func _check_table_locks_the_rows_and_withdraw_frees_them() -> void:
	var ns = _state.player()
	var heard := []
	_panel.committed.connect(func(_before: Dictionary, tabling: Dictionary) -> void: heard.append(tabling), CONNECT_ONE_SHOT)
	_panel._draft.set_value(FinanceDraft.TAX, "vat", float(ns.tax_rates_pct["vat"]) + 2.0)
	_panel._dirty = true
	_panel._process(0.0)
	var table: Button = _panel._foot.find_child("Table", true, false)
	if table.disabled:
		_fail("the button is dead with a legal draft")
	table.pressed.emit()
	if heard.is_empty() or not bool(heard[0].get("tabled", false)):
		_fail("the button did not table the draft: %s" % [heard])
	if ns.tabled_bill.is_empty() or not _panel._draft.is_empty():
		_fail("after tabling the bill is not held or the draft stands")
	_panel._process(0.0)
	var id := FinanceRows.row_id(FinanceDraft.TAX, "vat")
	var button_found := false
	for node in _panel._revenue_box.find_children("*", "Button", true, false):
		if (node as Button).toggle_mode and (node as Button).text == Strings.row_name("taxes", ns.tax_library["vat"]):
			button_found = true
	if button_found:
		_fail("a row at vote still opens an editor")
	if not _drafted(id):
		_fail("a row at vote does not show where it is going")
	if not _panel._foot.find_child("OpenBill", true, false).visible or not _panel._foot.find_child("Withdraw", true, false).visible:
		_fail("the footer does not offer the bill's sheet and its withdrawal")
	# A tabled bill's tag is its own vote's day, whatever day this month ends on.
	var day: int = ns.tabled_bill["vote_day"]
	ns.tabled_bill["vote_day"] = 7
	_panel.mark_dirty()
	_panel._process(0.0)
	var tag := Strings.t("vote %s") % DateText.day_mon(7, int(ns.tabled_bill["vote_month"]))
	if _panel._foot._date_words().text != tag:
		_fail("at vote: the date tag reads '%s', want '%s'" % [_panel._foot._date_words().text, tag])
	ns.tabled_bill["vote_day"] = day
	_panel._foot.find_child("Withdraw", true, false).pressed.emit()
	if not ns.tabled_bill.is_empty():
		_fail("Withdraw did not take the bill back")
	_panel._process(0.0)
	if _panel._foot._changes.visible or _panel._foot._withdraw.visible:
		_fail("the rail lists changes or a bill with nothing drafted and nothing tabled")


## Opening another row rebuilds the page: the draft rides it, and a reopened row shows the draft against today.
func _check_another_row_and_a_reopen_keep_the_draft() -> void:
	var vat := FinanceRows.row_id(FinanceDraft.TAX, "vat")
	_open(vat)
	var slider: HSlider = _editor()._slider
	var live := float(_state.player().tax_rates_pct["vat"])
	slider.value = live + slider.step
	_open(FinanceRows.row_id(FinanceDraft.TAX, "income"))
	if _panel._draft.count() != 1 or not _drafted(vat):
		_fail("opening another row lost the draft or its figure: %d rows" % _panel._draft.count())
	_open(vat)
	if not is_equal_approx(_editor()._slider.value, live + slider.step):
		_fail("a reopened row's slider shows %s, not the draft %s" % [_editor()._slider.value, live + slider.step])
	if not _editor().get_node("Now").text.contains(LedgerBox.text(live, TaxLibrary.step_decimals(_state.player(), "vat"))):
		_fail("a reopened row's 'Now' is not today's rate: '%s'" % _editor().get_node("Now").text)
	_panel._draft.revert()


## A refusal at the press keeps the draft on the rows and still answers (committed, not tabled).
func _check_a_refused_table_keeps_the_draft() -> void:
	var ns = _state.player()
	ns.tabled_bill = {"law_id": "some_law", "vote_year": 2026, "vote_month": 1, "vote_day": 31}
	# A full queue: with room in it the press queues the budget instead (G2).
	ns.bill_queue = [{"law_id": "law_a"}, {"law_id": "law_b"}, {"law_id": "law_c"}]
	_panel._draft.set_value(FinanceDraft.TAX, "vat", float(ns.tax_rates_pct["vat"]) + 2.0)
	var heard := []
	_panel.committed.connect(func(_before: Dictionary, tabling: Dictionary) -> void: heard.append(tabling), CONNECT_ONE_SHOT)
	_panel._on_table()
	if heard.size() != 1 or bool(heard[0].get("tabled", true)):
		_fail("a refused table did not answer as refused: %s" % [heard])
	if _panel._draft.count() != 1:
		_fail("a refused table cleared the draft")
	ns.tabled_bill = {}
	ns.bill_queue = []
	_panel._draft.revert()


## A bill already before the Assembly takes the next draft as an amendment: both rows end up in it.
func _check_an_amendment_adds_to_the_tabled_bill() -> void:
	var ns = _state.player()
	_panel._draft.set_value(FinanceDraft.TAX, "vat", float(ns.tax_rates_pct["vat"]) + 2.0)
	_panel._on_table()
	_panel._draft.set_value(FinanceDraft.TAX, "income", float(ns.tax_rates_pct["income"]) + 1.0)
	_panel._dirty = true
	_panel._process(0.0)
	if _panel._foot.find_child("Table", true, false).text != Strings.t("Add to the bill"):
		_fail("the button does not say it adds to the bill: '%s'" % _panel._foot.find_child("Table", true, false).text)
	_panel._foot.find_child("Table", true, false).pressed.emit()
	var rows: Dictionary = ns.tabled_bill.get("finance", {}).get("tax_rates_pct", {})
	if not rows.has("vat") or not rows.has("income"):
		_fail("the amendment is not in the bill: %s" % [ns.tabled_bill])
	if not _panel._draft.is_empty():
		_fail("the draft stands after an amendment")
	_panel._foot.find_child("Withdraw", true, false).pressed.emit()
	_panel._process(0.0)


## A line near zero stops at zero, never below it.
func _check_a_spending_line_stops_at_zero() -> void:
	_open(FinanceRows.row_id(FinanceDraft.SPENDING, "defence"))
	if _editor()._slider.min_value != 0.0:
		_fail("a spending line's floor is %s" % _editor()._slider.min_value)
	var box: LineEdit = _editor()._box
	box.text = "-1"
	box.text_submitted.emit(box.text)
	if _panel._draft.value(FinanceDraft.SPENDING, "defence") != 0.0:
		_fail("a typed -1 drafts %s" % _panel._draft.value(FinanceDraft.SPENDING, "defence"))
	_panel._draft.revert()


## The brackets alone are a priced draft: the effect line, the footer's count.
func _check_the_brackets_are_priced_end_to_end() -> void:
	_open(FinanceRows.row_id(FinanceDraft.TAX, "income"))
	var box: LineEdit = _editor().find_child("BracketsBox", true, false)
	box.text = str(float(_state.player().tax_progressivity) + 0.3)
	box.text_submitted.emit(box.text)
	_panel._process(0.0)
	if _panel._draft.count() != 1 or _editor().get_node("Effect").text == "":
		_fail("a brackets-only draft has no effect line: %d rows '%s'" % [_panel._draft.count(), _editor().get_node("Effect").text])
	if not _panel._foot._count.text.to_lower().contains("1 change"):
		_fail("the rail does not count the brackets: '%s'" % _panel._foot._count.text)
	_panel._draft.revert()


## A law moving a rate the same day: the sweep's mark_dirty re-reads the books and the open editor.
func _check_a_state_move_reaches_an_open_editor() -> void:
	var ns = _state.player()
	var vat := FinanceRows.row_id(FinanceDraft.TAX, "vat")
	_open(vat)
	var live := float(ns.tax_rates_pct["vat"])
	ns.tax_rates_pct["vat"] = live + 2.0
	_panel.mark_dirty()
	_panel._process(0.0)
	var places := TaxLibrary.step_decimals(ns, "vat")
	if not _editor().get_node("Now").text.contains(LedgerBox.text(live + 2.0, places)):
		_fail("after a same-day move the editor still says '%s'" % _editor().get_node("Now").text)
	if not (_panel._ctx["rows"][vat]["rate"] as Label).text.contains(LedgerBox.text(live + 2.0, places)):
		_fail("after a same-day move the row still says '%s'" % (_panel._ctx["rows"][vat]["rate"] as Label).text)
	ns.tax_rates_pct["vat"] = live
	_panel.mark_dirty()
	_panel._process(0.0)


## The price cache keeps four: a fifth pushes the first out, and asking for it again prices it afresh.
func _check_the_price_cache_reprices_after_eviction() -> void:
	var price := FinancePrice.new()
	price.setup(_state)
	var vat := float(_state.player().tax_rates_pct["vat"])
	var pendings := []
	# One more than the cache keeps: the first is evicted, and a full cache must not answer for it (QA's K3 on #368).
	for i in range(1, FinancePrice.KEEP + 2):
		pendings.append({FinanceDraft.TAX: {"vat": vat + float(i) * 0.1}})
		# Each answer is its own pending's, the one asked of a FULL cache included (a full cache must evict, not answer).
		var asked: Dictionary = price.after(pendings[i - 1])
		if not is_equal_approx(float(asked["deficit_pct_gdp"]), float(Budget.preview(_state, pendings[i - 1])["deficit_pct_gdp"])):
			_fail("pending %d is priced as another pending (a full cache answered for it)" % i)
	var again: Dictionary = price.after(pendings[0])
	var fresh: Dictionary = Budget.preview(_state, pendings[0])
	if not is_equal_approx(float(again["deficit_pct_gdp"]), float(fresh["deficit_pct_gdp"])):
		_fail("an evicted pending is not priced afresh")


## A drafted spending row is priced (the old Budget priced the whole five-line dict): Health 1.5 points of GDP
## is 1.5 % of GDP a year.
func _check_spending_rows_are_priced() -> void:
	var ns = _state.player()
	_panel._draft.set_value(FinanceDraft.SPENDING, "health", float(ns.spending_pct_gdp["health"]) + 1.5)
	var moves: Dictionary = _panel._price.moves(_panel._draft.pending())
	var want: float = 1.5 * float(ns.gdp_eur_bn) / 100.0
	if absf(float(moves["spending_bn"]) - want) > 1.0:
		_fail("Health +1.5 points moves spending by %s bn, GDP says %s" % [moves["spending_bn"], want])
	if float(moves["balance_bn"]) >= 0.0:
		_fail("a rise in spending books a gain: %s" % moves["balance_bn"])
	_panel._draft.revert()


## A row at vote opens no editor, whoever asks (the goal panel's Go included).
func _check_a_tabled_row_never_opens() -> void:
	var ns = _state.player()
	FinanceBill_table(ns, {"tax_rates_pct": {"vat": 1.0}, "spending_pct_gdp": {"health": 0.5}})
	for pair in [[FinanceDraft.TAX, "vat"], [FinanceDraft.SPENDING, "health"]]:
		_panel.open_row(pair[0], pair[1])
		_panel._process(0.0)
		if _editor() != null:
			_fail("a row at vote (%s) opened an editor" % pair[1])
	# QA's T4 on #363: a Go on a locked row leaves nothing behind, so a withdrawal opens and focuses nothing.
	if _panel._open_id != "" or _panel._focus_wanted:
		_fail("a Go on a row at vote left _open_id '%s' / _focus_wanted %s behind" % [_panel._open_id, _panel._focus_wanted])
	ns.tabled_bill = {}
	_panel._stamp = ""
	_panel._dirty = true
	_panel._process(0.0)
	if _editor() != null:
		_fail("a withdrawn bill reopened the row a Go had asked for while it was locked")


func FinanceBill_table(_ns, bill: Dictionary) -> void:
	var tabling: Dictionary = preload("res://src/sim/finance_bill.gd").table(_state, _loader, bill)
	if not bool(tabling.get("tabled", false)):
		_fail("the premise bill was refused: %s" % [tabling])
	_panel._stamp = ""
	_panel._dirty = true
	_panel._process(0.0)


func _check_discard_drops_the_draft() -> void:
	_panel._draft.set_value(FinanceDraft.TAX, "vat", float(_state.player().tax_rates_pct["vat"]) + 2.0)
	_panel._dirty = true
	_panel._process(0.0)
	var discard: Button = _panel._foot.find_child("Discard", true, false)
	if not discard.visible:
		_fail("a draft has no way to be dropped")
	discard.pressed.emit()
	_panel._process(0.0)
	if not _panel._draft.is_empty() or _panel._foot._changes.visible:
		_fail("Discard left the draft or the rail's changes up")


## The price before he tables: the tray's bar is the very division FinanceRead.draft meets (its legend prints the seats;
## the sentence no longer repeats them, #429 pass 2 T10).
func _check_the_footer_says_the_forecast() -> void:
	var ns = _state.player()
	_panel._draft.set_value(FinanceDraft.TAX, "vat", float(ns.tax_rates_pct["vat"]) + 2.0)
	_panel._dirty = true
	_panel._process(0.0)
	var vote: Dictionary = preload("res://src/sim/finance_read.gd").draft(_state, _loader, _panel._draft.bill())["vote"]
	var legend := ""
	for label in _panel._foot._vote_box.find_children("*", "Label", true, false):
		legend += (label as Label).text + " "
	for seats in [int(vote["yes_seats"]), int(vote["no_seats"]), int(vote["abstain_seats"])]:
		if not legend.contains(str(seats)):
			_fail("the tray's bar does not print %d seats: '%s'" % [seats, legend])
	_panel._draft.revert()
	_panel._dirty = true
	_panel._process(0.0)


## Focus in and out of an untouched row whose figure the box rounds drafts nothing and rewrites no rate.
func _check_leaving_an_untouched_off_grid_row_drafts_nothing() -> void:
	var ns = _state.player()
	var was := float(ns.tax_rates_pct["income"])
	ns.tax_rates_pct["income"] = 21.4567
	_panel.mark_dirty()
	_panel._process(0.0)
	_open(FinanceRows.row_id(FinanceDraft.TAX, "income"))
	var box: LineEdit = _editor()._box
	box.focus_exited.emit()
	if not _panel._draft.is_empty() or _panel._draft.bill() != {}:
		_fail("leaving an untouched off-grid row drafted it: %s" % [_panel._draft.bill()])
	ns.tax_rates_pct["income"] = was
	_panel.mark_dirty()
	_panel._process(0.0)


## A sweep while the player's hand is on the open row repaints and does not rebuild; once the hand is done, it does. A
## focus left on the lever is no hand: the page rebuilds (it stayed on September through 1 October) and finds it again.
func _check_a_sweep_waits_for_the_hand() -> void:
	_open(FinanceRows.row_id(FinanceDraft.TAX, "vat"))
	var slider: HSlider = _editor()._slider
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(slider.x_of(slider.value), slider.size.y * 0.5)
	press.global_position = slider.global_position + press.position
	slider._gui_input(press)
	var first := slider.get_instance_id()
	_panel.mark_dirty()
	_panel._process(0.0)
	if _editor() == null or _editor()._slider.get_instance_id() != first:
		_fail("a sweep rebuilt the bar under the player's drag")
	var release := press.duplicate() as InputEventMouseButton
	release.pressed = false
	slider._gui_input(release)
	slider.grab_focus()
	_panel._process(0.0)
	if _editor()._slider.get_instance_id() == first:
		_fail("a focus left on the bar held the rebuild off")
	root.gui_release_focus()


## A part no rate sets says why on its hover, and never in the list.
func _check_the_unset_lines_say_what_they_hold() -> void:
	for id in [FinanceList.DEBT_SERVICE, FinanceList.OTHER_SPENDING, FinanceList.OTHER_REVENUE]:
		var bar: Control = _panel._ctx["rows"][id]["bar"]
		if bar.tooltip_text != FinanceList.unset_why(id) or bar.can_drag():
			_fail("%s hovers '%s', dragged %s" % [id, bar.tooltip_text, bar.can_drag()])


## A text-size change in Settings rebuilds the page by itself (QA's B2 on #363), and back at 100 % it
## goes back to its build. (The 130 % layout, where a spending figure became the row's hover, left
## with that size.)
func _check_a_text_size_change_rebuilds_the_page() -> void:
	var UiTheme = preload("res://src/ui/ui_theme.gd")
	var built: int = _panel._revenue_box.get_child(0).get_instance_id()
	UiTheme.set_text_scale(0.9)
	# No manual dirty mark.
	_panel._process(0.0)
	if _panel._revenue_box.get_child(0).get_instance_id() == built:
		_fail("a text-size change did not rebuild the page at 90 %")
	built = _panel._revenue_box.get_child(0).get_instance_id()
	UiTheme.set_text_scale(1.0)
	_panel._process(0.0)
	if _panel._revenue_box.get_child(0).get_instance_id() == built:
		_fail("back at 100 % the page kept its 90 % build")


## C3 on #363: Withdraw is there whenever a bill is at vote, and withdrawing keeps what the player is drafting.
func _check_withdraw_keeps_the_draft() -> void:
	var ns = _state.player()
	FinanceBill_table(ns, {"tax_rates_pct": {"vat": 1.0}})
	_panel._draft.set_value(FinanceDraft.TAX, "income", float(ns.tax_rates_pct["income"]) + 1.0)
	_panel._dirty = true
	_panel._process(0.0)
	if not _panel._foot.find_child("Withdraw", true, false).visible or not _panel._foot.find_child("Table", true, false).visible:
		_fail("with a draft and a bill at vote the footer must offer both Withdraw and the draft's verb")
	_panel._foot.find_child("Withdraw", true, false).pressed.emit()
	if not ns.tabled_bill.is_empty():
		_fail("Withdraw did not take the bill back with a draft standing")
	if _panel._draft.count() != 1:
		_fail("withdrawing the bill dropped the draft: %d rows" % _panel._draft.count())
	_panel._process(0.0)
	if not _panel._foot.find_child("Table", true, false).visible or _panel._foot.find_child("Withdraw", true, false).visible:
		_fail("after the withdrawal the footer should offer the draft's verb alone")
	_panel._draft.revert()
	_panel._dirty = true
	_panel._process(0.0)


func _check_a_go_opens_the_folded_row() -> void:
	var ns = _state.player()
	var folded := ""
	var book: Dictionary = _panel._book
	for group in book["groups"]:
		if not (group["folded"] as Array).is_empty():
			folded = String(group["folded"][0]["id"])
			break
	if folded == "":
		return
	_panel._open_groups.clear()
	_panel.open_row(FinanceDraft.TAX, folded)
	_panel._process(0.0)
	if _editor() == null or _editor().key != folded:
		_fail("a Go to the folded kind %s opened no editor" % folded)
	if ns.tax_library[folded]["group"] == "" or not _panel._open_groups.has(String(ns.tax_library[folded]["group"])):
		_fail("a Go to a folded kind did not open its group")


func _fail(message: String) -> void:
	_failures.append(message)
	push_error("FAIL: %s" % message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_finance_editor: all checks passed")
		quit(0)
	else:
		print("test_finance_editor: %d failure(s)" % _failures.size())
		quit(1)
