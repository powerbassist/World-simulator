extends SceneTree

## Headless test: godot --headless --script res://tests/test_finance_sheet.gd
## Non-zero exit on any failure.
##
## V5.3 screen 4, Finances slice 3: the bill's sheet BEFORE it is tabled. Pinned: the footer offers the sheet only
## while rows are drafted; the sheet lists the CHANGED rows of the one draft and none other; its balance and its
## sides' sums are the footer's own (FinancePrice), its vote says the verdict before the counts and its seats are
## FinanceRead.draft's division; the forced passage is offered
## where the formation rule allows it (France) and nowhere else (Britain), and forcing writes a forced bill and
## says the censure instead of a vote; the sheet's Table is the footer's command; Withdraw is there only while a
## bill is at vote; closing the sheet keeps the draft; a draft move while it is open repaints it.

const GameState = preload("res://src/core/game_state.gd")
const FinancesPanel = preload("res://src/ui/finances_panel.gd")
const FinanceDraft = preload("res://src/ui/finance_draft.gd")
const FinanceRead = preload("res://src/sim/finance_read.gd")
const FinanceBill = preload("res://src/sim/finance_bill.gd")
const FinancePrice = preload("res://src/ui/finance_price.gd")
const FinanceRows = preload("res://src/ui/finance_rows.gd")
const FinanceBillLaw = preload("res://src/sim/finance_bill_law.gd")
const Budget = preload("res://src/sim/budget.gd")
const EffectsStrip = preload("res://src/ui/effects_strip.gd")
const Government = preload("res://src/sim/government.gd")
const Labels = preload("res://src/ui/labels.gd")
const Strings = preload("res://src/ui/strings.gd")
const BillVerbs = preload("res://src/ui/bill_verbs.gd")
const Num = preload("res://src/ui/num.gd")
const DateText = preload("res://src/ui/date_text.gd")
const Tones = preload("res://src/ui/ui_theme.gd")
const FinanceSteps = preload("res://src/ui/finance_steps.gd")
const FinanceWho = preload("res://src/ui/finance_who.gd")
const FinanceChangeList = preload("res://src/ui/finance_change_list.gd")
const FinanceAtVote = preload("res://src/ui/finance_at_vote.gd")
const FinanceSheet = preload("res://src/ui/finance_sheet.gd")
const FinanceSheetFoot = preload("res://src/ui/finance_sheet_foot.gd")

var _failures: Array[String] = []
var _loader
var _state
var _panel
var _frame := 0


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
			_panel.size = Vector2(1240, 820)
			_state = GameState.new_game(_loader, "FRA")
			_panel.setup(_state, _loader)
		3:
			_check_no_review_without_a_draft()
			_check_the_sheet_lists_only_the_changed_rows()
			_check_the_totals_are_the_footers()
			_check_the_verdict_comes_first()
			_check_the_count_names_the_undecided_only_when_some_are()
			_check_each_list_adds_up_to_its_head()
			_check_the_seats_are_the_forecast()
			_check_the_words_are_counted()
			_check_the_deficit_runs_from_now_to_after()
			_check_the_chips_follow_the_direction()
			_check_the_vote_is_said_plainly()
			_check_a_ticked_force_survives_a_draft_move()
			_check_a_draft_move_repaints_the_open_sheet()
			_check_an_abolition_repaints_the_open_sheet()
			_check_a_birth_rate_change_repaints_the_open_sheet()
			_check_closing_keeps_the_draft()
			_check_france_may_force_and_says_the_censure()
			_check_table_from_the_sheet_tables_the_draft()
			_check_forcing_writes_a_forced_bill()
			_check_withdraw_only_while_a_bill_is_at_vote()
			_check_an_emptied_draft_puts_the_sheet_away()
			_check_a_refusal_downs_table_and_the_force_box()
			_check_a_refusal_is_amber_beside_a_live_verb()
			_check_an_amendment_prices_the_whole_bill()
			_check_an_amendments_parts_are_each_its_own()
			_check_a_tabled_programme_is_priced_in_the_whole_bill()
			_check_the_bill_at_vote_is_read_whole()
			_check_a_closure_and_a_stopped_fund_are_savings()
			_check_the_waterfall_is_mirrored()
			_check_a_surplus_says_surplus()
			_check_a_small_change_reads_in_millions()
			_check_small_changes_share_a_row_on_the_rail()
			_check_britain_has_no_forcing()
			_check_a_total_shows_its_size()
			_check_a_whole_never_reads_zero()
			_check_who_hovers_name_every_bloc()
		5:
			return _finish()
	return false


func _node(node_name: String) -> Node:
	return _panel.find_child(node_name, true, false)


func _sheet() -> Control:
	return _node("Sheet")


func _open_sheet() -> void:
	(_node("Review") as Button).pressed.emit()


## Health up, Education down and VAT one step up: the picture's three rows.
func _draft_three() -> void:
	var draft = _panel.shared_draft()
	draft.revert()
	draft.set_value(FinanceDraft.SPENDING, "health", draft.live(FinanceDraft.SPENDING, "health") + 1.5)
	draft.set_value(FinanceDraft.SPENDING, "education", draft.live(FinanceDraft.SPENDING, "education") - 0.5)
	draft.set_value(FinanceDraft.TAX, "vat", draft.live(FinanceDraft.TAX, "vat") + 2.0)
	_panel._on_moved()


func _settle() -> void:
	_panel._paint(_state.player())


func _check_no_review_without_a_draft() -> void:
	_panel.shared_draft().revert()
	_panel._dirty = true
	_panel._process(0.0)
	var review := _node("Review") as Button
	if review != null and review.is_visible_in_tree():
		_fail("the sheet is offered with nothing drafted")
	if _sheet() != null and _sheet().visible:
		_fail("the sheet is open with nothing drafted")


func _check_the_sheet_lists_only_the_changed_rows() -> void:
	_draft_three()
	_panel._process(0.0)
	var review := _node("Review") as Button
	if review == null or not review.is_visible_in_tree():
		_fail("a draft offers no way to the sheet")
		return
	_open_sheet()
	_settle()
	var sheet := _sheet()
	if sheet == null or not sheet.visible:
		_fail("pressing Review did not open the sheet")
		return
	if _panel.get_viewport().gui_get_focus_owner() != _node("SheetTable"):
		_fail("the sheet's Table does not take the keyboard when the sheet opens")
	var rows := sheet.find_children("SheetRow_*", "", true, false)
	if rows.size() != 3:
		_fail("the sheet lists %d rows for a draft of 3" % rows.size())
	for expected in ["SheetRow_spending_pct_gdp_health", "SheetRow_spending_pct_gdp_education", "SheetRow_tax_rates_pct_vat"]:
		if sheet.find_child(expected, true, false) == null:
			_fail("the sheet lacks %s" % expected)
	if sheet.find_child("SheetRow_spending_pct_gdp_defence", true, false) != null:
		_fail("an untouched row is on the sheet")


func _check_the_totals_are_the_footers() -> void:
	var price := FinancePrice.new()
	price.setup(_state)
	var draft = _panel.shared_draft()
	var moves: Dictionary = price.moves(draft.pending())
	# A side's sum is its move of the balance: more spending is a minus.
	_expect_sides(-float(moves["spending_bn"]), float(moves["revenue_bn"]), "the footer's")
	# Each row's balance is its own pending's priced balance (the sum is the net up to interaction).
	for entry in [["health", FinanceDraft.SPENDING], ["vat", FinanceDraft.TAX]]:
		var own := {entry[1]: {entry[0]: draft.value(entry[1], entry[0])}}
		var row := _sheet().find_child("SheetRow_%s_%s" % [entry[1], entry[0]], true, false)
		if row == null or not _text_of(row).contains(EffectsStrip.sum_text(price.balance_bn(own))):
			_fail("the %s row does not show its own balance" % entry[0])


## The deficit runs from today's books to the draft's: the balance's first and last bars.
func _check_the_deficit_runs_from_now_to_after() -> void:
	var price := FinancePrice.new()
	price.setup(_state)
	var now := price.now()
	var after := price.after(_panel.shared_draft().pending())
	var chart := _document_chart()
	var got := [chart.figure(0), chart.figure(chart.row_count() - 1)]
	var want := [EffectsStrip.whole_text(_deficit(now)), EffectsStrip.whole_text(_deficit(after))]
	if got != want:
		_fail("the balance runs %s, want %s" % [got, want])


func _deficit(read: Dictionary) -> float:
	return float(read["deficit_pct_gdp"]) * float(read["gdp_eur_bn"]) / 100.0


## The vote says its result first, then its count (no "undecided" when no seat is), then the seats against half.
func _check_the_verdict_comes_first() -> void:
	var vote: Dictionary = FinanceRead.draft(_state, _loader, _panel.shared_draft().bill())["vote"]
	var tile := _sheet().find_child("SheetVote", true, false)
	var order := tile.find_children("*", "Control", true, false).map(func(c) -> String: return String(c.name)) \
		.filter(func(n: String) -> bool: return n in ["SheetVerdict", "SheetCounts", "SheetSeats", "SheetTable"])
	if order != ["SheetVerdict", "SheetCounts", "SheetSeats", "SheetTable"]:
		_fail("the vote tile reads %s, want the verdict, the counts, the seats, the verb" % [order])
		return
	var passed := bool(vote["passed"])
	var verdict := tile.find_child("SheetVerdict", true, false) as Label
	var want := "✓ " + Strings.t("It carries") if passed else "✗ " + Strings.t("It falls")
	if verdict.text != want or verdict.theme_type_variation != (&"VerdictGood" if passed else &"VerdictBad"):
		_fail("the verdict reads '%s' (%s), want '%s'" % [verdict.text, verdict.theme_type_variation, want])
	var counts := "%d for · %d against" % [int(vote["yes_seats"]), int(vote["no_seats"])]
	if int(vote["abstain_seats"]) > 0:
		counts += " · %d undecided" % int(vote["abstain_seats"])
	var counted := (tile.find_child("SheetCounts", true, false) as Label).text
	if counted != counts:
		_fail("the counts read '%s', want '%s'" % [counted, counts])
	# The mark is where the verdict's own rule needs the green to reach, on votes cast: one past the seats against. So
	# "It carries" never stands over a mark the green stops short of, however many are undecided.
	var need := int(vote["no_seats"]) + 1
	var strip = tile.find_child("SheetSeats", true, false)
	if strip.line_at() != need or strip.line_label != str(need) or passed != (int(vote["yes_seats"]) >= strip.line_at()):
		_fail("the seat strip marks %d ('%s') with %d for under '%s', want the %d that carry" % [strip.line_at(), strip.line_label, int(vote["yes_seats"]), verdict.text, need])


## "Undecided" is said only when some seats are (QA on #478).
func _check_the_count_names_the_undecided_only_when_some_are() -> void:
	for leg in [[0, "300 for · 277 against"], [7, "300 for · 270 against · 7 undecided"]]:
		var foot := FinanceSheetFoot.new()
		root.add_child(foot)
		foot.build(_state, _loader, _panel.shared_draft(), {"refusal": "", "vote": {"passed": true, "yes_seats": 300,
			"no_seats": 277 - int(leg[0]), "abstain_seats": leg[0], "seats_total": 577, "yes_needed": 278 - int(leg[0]), "party_rebels": {}}}, false)
		var said := (foot.find_child("SheetCounts", true, false) as Label).text
		if said != leg[1]:
			_fail("%d undecided: the count reads '%s', want '%s'" % [leg[0], said, leg[1]])
		root.remove_child(foot)
		foot.queue_free()


## A list's lines add up to its head (pass 2 on #478): on an amendment the tabled bill's line is the tabled bill's alone,
## what the lines miss together is a line of its own, and a side that moves with no line of its own says that line, not
## "No change.".
func _check_each_list_adds_up_to_its_head() -> void:
	for leg in [["rows that miss", [1.0], 1.4, 0.0, ["<none>", "+0.4\u00a0bn\u00a0€"], false],
			["a side moved with no row", [], 0.02, 0.0, ["<none>", "+20\u00a0m\u00a0€"], false],
			["a side nothing moves", [], 0.0, 0.0, ["<none>", "<none>"], true],
			["the tabled bill alone", [], -3.0, -3.0, ["\u22123.0\u00a0bn\u00a0€", "<none>"], false],
			["rows that add up", [1.0], 1.0, 0.0, ["<none>", "<none>"], false]]:
		var rows: Array = (leg[1] as Array).map(func(_g: float) -> Dictionary:
			return {"channel": FinanceDraft.TAX, "key": "vat", "live": 20.0, "draft": 21.0})
		var list := FinanceChangeList.new()
		root.add_child(list)
		list.build(_state, _loader, FinanceWho.new(), "Revenue", "", rows, leg[1], leg[2], leg[3])
		var said := ["SheetCarried", "SheetMissed"].map(func(n: String) -> String: return _line_money(list, n))
		var none := _text_of(list).contains(Strings.t("No change."))
		if said != leg[4] or none != leg[5]:
			_fail("%s: the lines read %s (No change %s), want %s (%s)" % [leg[0], said, none, leg[4], leg[5]])
		root.remove_child(list)
		list.queue_free()
	var host := Control.new()
	root.add_child(host)
	var price := FinancePrice.new()
	price.setup(_state)
	var chart := FinanceSteps.balance(host, price, price.whole(_loader, _panel.shared_draft(), false),
		[{"spending": true, "bn": -5.0, "parts": []}], false)
	if chart.sub(1) != "":
		_fail("a side moved with no change of its own reads '%s' under its name" % chart.sub(1))
	root.remove_child(host)
	host.queue_free()


## The money a list's line of that name says, "<none>" without the line.
func _line_money(list: Node, line_name: String) -> String:
	var line: Node = list.find_child(line_name, true, false)
	return (line.find_child("Money", true, false) as Label).text if line != null else "<none>"


## The two lists' sums, each its side's move of the balance; an empty list nothing moves has none.
func _expect_sides(spending: float, revenue: float, whose: String) -> void:
	var want := [["SheetSpending", spending], ["SheetRevenue", revenue]].map(func(side: Array) -> String:
		var empty := _sheet().find_child(side[0], true, false).find_children("SheetRow_*", "", true, false).is_empty()
		return "<none>" if empty and absf(side[1]) < EffectsStrip.SUM_ZERO_BN else FinanceChangeList.side_text(side[1]))
	_expect_side_texts(want, whose)


func _expect_side_texts(want: Array, whose: String) -> void:
	var got := ["SheetSpending", "SheetRevenue"].map(func(list: String) -> String:
		var sum := _sheet().find_child(list, true, false).find_child("SideSum", true, false) as Label
		return sum.text if sum != null else "<none>")
	if got != want:
		_fail("the sheet's sides are %s, want %s %s" % [got, whose, want])


## A rise in a spending line pleases the blocs that weigh it and a cut angers them, a rise in a tax angers its payers:
## one phrase a side, the first three named and the rest counted (c-build.md section 2).
func _check_the_chips_follow_the_direction() -> void:
	for entry in [["health", "▲ ", Tones.GOOD_SMALL], ["education", "▼ ", Tones.BAD_SMALL]]:
		var blocs: Array = FinanceRead.line_blocs(_state, _loader, entry[0])["weights"].map(func(w: Array) -> String: return String(w[0]))
		var said := _who("SheetRow_spending_pct_gdp_" + entry[0])
		var want := [[entry[1] + _named(blocs), entry[2]]]
		if blocs.is_empty() or said != want:
			_fail("the %s row says %s, want %s" % [entry[0], said, want])
	var payers: Array = _state.player().tax_library["vat"]["who_pays"]
	if payers.size() <= 3:
		_fail("premise: VAT has no payer past the third to count")
	var vat := _who("SheetRow_tax_rates_pct_vat")
	var angry := [["▼ " + _named(payers), Tones.BAD_SMALL]]
	if vat != angry:
		_fail("a tax rise says %s, want %s" % [vat, angry])


## A row's arrow lines: [text, variation].
func _who(row_name: String) -> Array:
	return _sheet().find_child(row_name, true, false).find_children("*", "Label", true, false) \
		.filter(func(l) -> bool: return l.text.begins_with("▲") or l.text.begins_with("▼")) \
		.map(func(l) -> Array: return [l.text, String(l.theme_type_variation)])


func _named(blocs: Array) -> String:
	var names := ", ".join(blocs.slice(0, 3).map(func(b) -> String: return Labels.bloc(String(b))))
	return names + (", +%d" % (blocs.size() - 3) if blocs.size() > 3 else "")


## The bill's date and the vote bar say "vote", on the document and on the rail (the author, on #474's page).
func _check_the_vote_is_said_plainly() -> void:
	for page: Node in [_sheet(), _panel._foot]:
		var said := page.find_children("*", "Label", true, false).map(func(l) -> String: return (l as Label).text)
		var dated := said.filter(func(t: String) -> bool: return t.begins_with("vote ") or t.begins_with("divides "))
		var headed := said.has(Strings.t("If the assembly voted today").to_upper())
		if dated.size() != 1 or not String(dated[0]).begins_with("vote ") or not headed:
			_fail("%s dates the bill %s and heads the vote bar plainly: %s" % [page.name, dated, headed])


func _check_a_ticked_force_survives_a_draft_move() -> void:
	_open_sheet()
	_settle()
	var force := _node("Force") as CheckBox
	force.button_pressed = true
	var draft = _panel.shared_draft()
	draft.set_value(FinanceDraft.SPENDING, "defence", draft.live(FinanceDraft.SPENDING, "defence") + 0.5)
	_panel._on_moved()
	_settle()
	var again := _node("Force") as CheckBox
	if again == null or not again.button_pressed:
		_fail("a draft move cleared the ticked force box")
	if not _text_of(_sheet()).to_lower().contains("without a vote"):
		_fail("a draft move put the division back under a ticked force box")
	draft.set_value(FinanceDraft.SPENDING, "defence", draft.live(FinanceDraft.SPENDING, "defence"))
	_panel._on_moved()
	again.button_pressed = false
	_settle()


## QA's K4 on #367: a draft emptied behind an open sheet (a row dragged back, the Budget's Revert) is not a sheet of
## "0 changed rows": the paint puts it away, and the keyboard it held is let go (no footer verb with nothing drafted).
func _check_an_emptied_draft_puts_the_sheet_away() -> void:
	_draft_three()
	_panel._process(0.0)
	_open_sheet()
	_settle()
	if _panel.get_viewport().gui_get_focus_owner() != _node("SheetTable"):
		_fail("setup: the sheet's Table has the keyboard")
	_panel.shared_draft().revert()
	_panel._on_moved()
	_settle()
	if _sheet().visible:
		_fail("a draft emptied behind the open sheet leaves it open")
	var held: Control = _panel.get_viewport().gui_get_focus_owner()
	if held != null and not held.is_visible_in_tree():
		_fail("the keyboard stays on a hidden control after the sheet is put away")


## The parent's ruling on #367 and QA's T1, T2, T4 on #368: on an amendment every figure on the sheet AND the footer's
## money describes the bill the vote decides (the rows at vote merged with the new ones, and a programme's yearly
## cost, which the vote counts as spending), through one pricing (FinancePrice.whole); the changed-rows list is the
## new rows alone. The expected figures here are built another way: the merged text's absolute pending priced by
## price.moves, plus the merged text's own cost.
func _check_an_amendment_prices_the_whole_bill() -> void:
	_amend({"tax_rates_pct": {"vat": 2.0}, "spending_pct_gdp": {"defence": 0.5}})
	var draft = _panel.shared_draft()
	var price := FinancePrice.new()
	price.setup(_state)
	var merged := FinanceBill.drafted(_state, _loader, draft.bill())
	var whole := FinanceBill.absolute(_state.player(), merged)
	var want := price.moves(whole)
	var new_only := price.moves(draft.pending())
	if is_equal_approx(float(want["spending_bn"]), float(new_only["spending_bn"])) or is_equal_approx(float(want["revenue_bn"]), float(new_only["revenue_bn"])):
		_fail("setup: the whole bill and the new rows alone price the same")
	_check_scope(want, price, whole)
	var rows := _sheet().find_children("SheetRow_*", "", true, false)
	if rows.size() != 1 or _sheet().find_child("SheetRow_tax_rates_pct_vat", true, false) != null:
		_fail("an amendment's changed-rows list is not the new rows alone (%d rows)" % rows.size())
	# The spending bar holds the tabled bill too, so the new rows are not its parts: it is drawn whole.
	var chart := _document_chart()
	if not chart.cut_rects(1).is_empty() or chart.sub(1) != "1 new change" or chart.sub(2) != "From the tabled bill":
		_fail("an amendment's balance reads '%s' / '%s', cut %s" % [chart.sub(1), chart.sub(2), chart.cut_rects(1)])
	_unamend()


## Income tax raised in the tabled bill and the brackets moved on top: what the two collect together is neither's. The
## tabled line is the tabled bill priced alone, and the rest a line of its own, none with a remove mark.
func _check_an_amendments_parts_are_each_its_own() -> void:
	_amend({"tax_rates_pct": {"income": 5.0}})
	var draft = _panel.shared_draft()
	draft.set_brackets(draft.live(FinanceDraft.BRACKETS, "") + 0.3)
	_panel._on_moved()
	_panel._process(0.0)
	_panel._sheet._stamp = ""
	_settle()
	var price: FinancePrice = _panel._sheet._price
	var whole: Dictionary = price.whole(_loader, draft, false)
	var tabled := float(price.tabled(_loader)["revenue_bn"])
	var missed := float(whole["revenue_bn"]) - tabled
	for row in draft.rows():
		if String(row["channel"]) != FinanceDraft.SPENDING:
			missed -= price.row_balance_bn(row)
	if absf(missed) < 0.1:
		_fail("premise: the tabled income tax and the brackets miss only %s bn together" % missed)
	var list: Node = _sheet().find_child("SheetRevenue", true, false)
	for leg in [["SheetCarried", tabled], ["SheetMissed", missed]]:
		var line: Node = list.find_child(leg[0], true, false)
		if _line_money(list, leg[0]) != FinanceChangeList.side_text(leg[1]) or (line != null and not line.find_children("*", "BaseButton", true, false).is_empty()):
			_fail("an amendment's %s reads %s, want %s and no mark" % [leg[0], _line_money(list, leg[0]), FinanceChangeList.side_text(leg[1])])
	_unamend()


## A tabled programme's yearly cost is spending in the vote (FinanceBillLaw), so it is spending on the sheet and in
## the footer, and in the deficit after.
func _check_a_tabled_programme_is_priced_in_the_whole_bill() -> void:
	_amend({"programmes": {"industry": "industrial_renewal"}})
	var draft = _panel.shared_draft()
	var price := FinancePrice.new()
	price.setup(_state)
	var merged := FinanceBill.drafted(_state, _loader, draft.bill())
	var cost_bn := float(merged.get("verbs_pct_gdp", 0.0)) * float(_state.player().gdp_eur_bn) / 100.0
	if cost_bn <= 0.0:
		_fail("setup: the tabled programme has no yearly cost")
	var want := price.moves(FinanceBill.absolute(_state.player(), merged))
	want["spending_bn"] = float(want["spending_bn"]) + cost_bn
	_check_scope(want, price, FinanceBill.absolute(_state.player(), merged), cost_bn)
	_unamend()


## The bill before the Assembly on its own document (the mouse play of gate 1): every row it holds and every project it
## carries, adding up to the whole bill's sides; its division; Withdraw and Close and nothing that tables, forces or
## takes a row out. A forced one says its censure. The draft beside it is neither read nor shown.
func _check_the_bill_at_vote_is_read_whole() -> void:
	_panel._on_withdraw()
	_panel.shared_draft().revert()
	var text := {"tax_rates_pct": {"vat": 2.0}, "spending_pct_gdp": {"defence": 0.5}, "programmes": {"industry": "industrial_renewal"},
		"units": [{"type": "hospital", "op": "build", "rows": [{"region": String(_loader.regions["FRA"][0].id), "units": 2}]}]}
	# The division the draft's own document announced, before the same text was tabled.
	var vote: Dictionary = FinanceRead.draft(_state, _loader, text)["vote"]
	FinanceBill.table(_state, _loader, text)
	if _state.player().tabled_bill.is_empty():
		_fail("premise: the bill with a programme and a hospital was not tabled")
		return
	_panel.shared_draft().set_value(FinanceDraft.SPENDING, "health", 9.0)
	var bill := FinanceAtVote.new()
	bill.setup(_state, _loader)
	var price := FinancePrice.new()
	price.setup(_state)
	var doc := FinanceSheet.new()
	root.add_child(doc)
	doc.setup(_state, _loader, bill, price)
	doc.show()
	doc.refresh()
	var rows: Array = bill.rows()
	if doc.find_child("SheetSpending", true, false).find_child("SheetUnit", true, false) == null:
		_fail("the spending head over a rate row in % of GDP says no unit")
	if rows.size() != 4:
		_fail("a tabled bill of four changes reads as %d: %s" % [rows.size(), rows])
	for row in rows:
		var id := FinanceRows.row_id(String(row["channel"]), String(row["key"]))
		if doc.find_child("SheetRow_%s" % id.replace(":", "_"), true, false) == null:
			_fail("the document of the bill at vote misses %s" % id)
	var whole: Dictionary = price.tabled(_loader)
	var spent := 0.0
	for row in rows:
		if String(row["channel"]) == FinanceDraft.SPENDING:
			spent -= float(row["bn"]) if row.has("bn") else price.row_balance_bn(row)
	if absf(spent - float(whole["spending_bn"])) > 0.05:
		_fail("the bill's spending rows sum to %.2f bn, the bill books %.2f" % [spent, whole["spending_bn"]])
	for project: Dictionary in rows.filter(func(r: Dictionary) -> bool: return r.has("name")):
		if float(project["bn"]) >= 0.0 or not _text_of(doc).contains(String(project["name"])):
			_fail("a project the bill carries is not named with its cost: %s" % project)
	if not _text_of(doc).contains(Strings.t("%d for · %d against") % [vote["yes_seats"], vote["no_seats"]]):
		_fail("the document does not say the division of the bill at vote")
	for gone in ["SheetTable", "Force", "SheetAmendment", "SheetDiscard", "SheetCarried", "SheetMissed"]:
		if doc.find_child(gone, true, false) != null:
			_fail("the bill at vote still offers or says %s" % gone)
	if not doc.find_children("*", "BaseButton", true, false).filter(func(b: Node) -> bool: return b.has_meta("drop")).is_empty():
		_fail("a row of the bill at vote can be taken out")
	var asked := []
	doc.withdraw_pressed.connect(func() -> void: asked.append(1))
	(doc.find_child("SheetWithdraw", true, false) as Button).pressed.emit()
	if asked.size() != 1:
		_fail("Withdraw on the bill at vote asks for nothing")
	_state.player().tabled_bill["forced"] = true
	doc.refresh()
	if doc.find_child("SheetVerdict", true, false) != null or not _text_of(doc).contains(Strings.t("Adopted without a vote.").trim_suffix(".")):
		_fail("a forced bill says a division instead of its censure")
	doc.free()
	_unamend()


## What a bill at vote closes or stops is money back: positive on its row, and the rows still sum to the bill (QA's R1
## on #606).
func _check_a_closure_and_a_stopped_fund_are_savings() -> void:
	_panel._on_withdraw()
	_panel.shared_draft().revert()
	var ns = _state.player()
	var region := String(_loader.regions["FRA"][0].id)
	ns.region_funds.append({"id": "held_fund", "region_id": region, "status": "open", "eur_bn_per_year": 0.9})
	var tabled: Dictionary = FinanceBill.table(_state, _loader, {"funds": {"stop": ["held_fund"]},
		"units": [{"type": "hospital", "op": "demolish", "rows": [{"region": region, "capacity": 2000}]}]})
	var bill := FinanceAtVote.new()
	bill.setup(_state, _loader)
	var price := FinancePrice.new()
	price.setup(_state)
	var rows: Array = bill.rows() if bool(tabled.get("tabled", false)) else []
	if rows.size() != 2:
		_fail("premise: a closure and a stopped fund at vote read as %s (%s)" % [rows, tabled])
	else:
		for row in rows:
			if float(row["bn"]) <= 0.0:
				_fail("%s at vote is no saving: %s bn" % [row["name"], row["bn"]])
		var saved := float(rows[0]["bn"]) + float(rows[1]["bn"])
		if absf(saved + float(price.tabled(_loader)["spending_bn"])) > 0.005:
			_fail("the savings sum to %s bn, the bill books %s of spending" % [saved, price.tabled(_loader)["spending_bn"]])
		# Projects alone: every figure in the list is euros, so the head names no unit.
		var doc := FinanceSheet.new()
		root.add_child(doc)
		doc.setup(_state, _loader, bill, price)
		doc.show()
		doc.refresh()
		if doc.find_child("SheetSpending", true, false).find_child("SheetUnit", true, false) != null:
			_fail("the spending head says %% of GDP over a list of euros alone")
		doc.free()
	ns.region_funds.pop_back()
	_unamend()


## Table `tabled` first, then draft Health +1.5 on top and open the sheet.
func _amend(tabled: Dictionary) -> void:
	_panel._on_withdraw()
	_panel.shared_draft().revert()
	FinanceBill.table(_state, _loader, tabled)
	var draft = _panel.shared_draft()
	draft.set_value(FinanceDraft.SPENDING, "health", draft.live(FinanceDraft.SPENDING, "health") + 1.5)
	_panel._on_moved()
	_panel._process(0.0)
	_open_sheet()
	_panel._sheet._stamp = ""
	_settle()


func _unamend() -> void:
	_panel._on_withdraw()
	_panel.shared_draft().revert()
	_panel._sheet.hide()


## The sheet's totals, its deficit and the footer's money are `want`; the seats are the merged bill's.
func _check_scope(want: Dictionary, price: FinancePrice, whole: Dictionary, extra_bn := 0.0) -> void:
	var now: Dictionary = price.now()
	var after: Dictionary = price.after(whole)
	var gdp := float(after["gdp_eur_bn"])
	var deficit_now := float(now["deficit_pct_gdp"]) * float(now["gdp_eur_bn"]) / 100.0
	var deficit_after := float(after["deficit_pct_gdp"]) * gdp / 100.0 + extra_bn
	var arrow := "%s → %s" % [Num.f(deficit_now, 0), Num.f(deficit_after, 0)]
	var sheet := _text_of(_sheet())
	_expect_sides(-float(want["spending_bn"]), float(want["revenue_bn"]), "the whole bill's")
	var drawn := _document_chart()
	var last: int = drawn.row_count() - 1
	var ends := [drawn.figure(0), drawn.figure(last)]
	if ends != [EffectsStrip.whole_text(deficit_now), EffectsStrip.whole_text(deficit_after)]:
		_fail("the sheet's deficit is not today -> the whole bill: %s" % [ends])
	# The "% of GDP" figure is the whole bill's too (QA's surviving mutant on #368: the programme path's cost).
	var pct := Num.f(deficit_after / gdp * 100.0, 2) + "% of GDP"
	if drawn.sub(last) != pct:
		_fail("the sheet's deficit in %% of GDP is not the whole bill's: '%s', wanted '%s'" % [drawn.sub(last), pct])
	# One screen, one figure (the parent's ruling after #368): the rail's waterfall runs the same bill as the sheet's
	# arrow, not the new rows alone; the page's note no longer repeats it (#429 pass 2 T10: each number once).
	var chart = _panel._foot._chart
	var rail_ends := "%s → %s" % [chart.figure(0), chart.figure(chart.row_count() - 1)]
	var sizes := "%s → %s" % ["%s\u00a0bn\u00a0€" % Num.f(absf(deficit_now), 0), "%s\u00a0bn\u00a0€" % Num.f(absf(deficit_after), 0)]
	if rail_ends != sizes or not _panel._foot._pct.text.contains(Num.f(deficit_after / gdp * 100.0, 2)):
		_fail("the rail's waterfall is not the whole bill's (%s): %s, %s" % [arrow, rail_ends, _panel._foot._pct.text])
	if var_to_str(_panel._forecast._want) != var_to_str(whole):
		_fail("the ranges forecast is not fed the whole bill: %s" % var_to_str(_panel._forecast._want))
	# The money each side is the sheet's to say; the rail says its figures are the whole bill's.
	var foot: String = _panel._foot._text.text
	if not foot.contains("whole bill"):
		_fail("the rail does not say an amendment's figures are the whole bill's: %s" % foot)
	var vote: Dictionary = FinanceRead.draft(_state, _loader, _panel.shared_draft().bill())["vote"]
	if not sheet.contains(str(int(vote["yes_seats"]))):
		_fail("the amendment's seats are not the merged bill's")


func _check_a_refusal_downs_table_and_the_force_box() -> void:
	_panel._on_withdraw()
	_draft_three()
	_state.player().tabled_bill = {"law_id": "workplace_safety_act", "vote_year": _state.year, "vote_month": _state.month, "vote_day": 28}
	_panel._process(0.0)
	_open_sheet()
	_panel._sheet._stamp = ""
	_settle()
	# G2: the sheet's verb queues, as the bar's does.
	var table := _node("SheetTable") as Button
	if table == null or table.disabled or table.text != Strings.t("Queue for %s") % BillVerbs.month_name(_state, 0):
		_fail("another bill holds the slot and the sheet's verb is not the queue's: '%s'" % (table.text if table != null else "<none>"))
	if not _text_of(_sheet()).contains("Another bill holds this month's slot."):
		_fail("a refused sheet does not say why")
	var force := _node("Force") as CheckBox
	if force != null and force.is_visible_in_tree():
		_fail("a refused draft offers a forced passage")
	if _panel.get_viewport().gui_get_focus_owner() != table:
		_fail("a sheet that can queue does not hand the keyboard to its verb")
	_state.player().bill_queue = [{"law_id": "law_a"}, {"law_id": "law_b"}, {"law_id": "law_c"}]
	_panel._sheet._stamp = ""
	_panel._dirty = true
	_panel._process(0.0)
	_settle()
	table = _node("SheetTable") as Button
	if table == null or not table.disabled or not _text_of(_sheet()).contains(Strings.t("The queue holds three bills. Take one out first.")):
		_fail("full queue: the sheet's verb is up or says nothing")
	if _refusals() != ["bad"]:
		_fail("full queue: nothing can be pressed, the refusal says %s, want one red line with its glyph" % [_refusals()])
	_state.player().bill_queue = []
	_state.player().tabled_bill = {}
	_panel.shared_draft().revert()
	_panel._sheet.hide()


## The tone rule (c-build.md section 4, #464's R10 and R11): beside a live verb the held slot is amber and what the
## press would do is plain; one of tabling's checks refusing the queue too is said first, and both are red.
func _check_a_refusal_is_amber_beside_a_live_verb() -> void:
	var ns = _state.player()
	ns.tabled_bill = {"law_id": "workplace_safety_act", "vote_year": _state.year, "vote_month": _state.month, "vote_day": 28}
	ns.bill_queue = []
	_draft_three()
	_panel._process(0.0)
	_open_sheet()
	_panel._sheet._stamp = ""
	_settle()
	var lands := BillVerbs.division(_state, 0)
	var note := Strings.t("If queued, it divides on %s.") % DateText.day_long(int(lands["day"]), int(lands["month"]))
	var slot := Strings.t("Another bill holds this month's slot.")
	var said := _lines([slot, note])
	if said != [[slot, Tones.WARN_TEXT], [note, Tones.CHIP_TEXT]] or _refusals() != ["warn"]:
		_fail("a queueable draft's sheet says %s %s, want the slot amber with its glyph, then the queue note plain" % [said, _refusals()])
	_panel.shared_draft().set_value(FinanceDraft.TAX, "vat", float(ns.tax_library["vat"]["rate_range_pct"][1]) + 1.0)
	_panel._on_moved()
	_panel._sheet._stamp = ""
	_settle()
	var past := Strings.t("Outside the tax's range.")
	said = _lines([slot, past])
	if said != [[past, Tones.BAD_SMALL], [slot, Tones.BAD_SMALL]] or _refusals() != ["bad", "bad"]:
		_fail("a rate past its range: the sheet says %s %s, want the range then the slot, both red with a glyph" % [said, _refusals()])
	ns.tabled_bill = {}
	_panel.shared_draft().revert()
	_panel._sheet.hide()


## The sheet's refusal lines in order: their tone, and that each wears the warning glyph.
func _refusals() -> Array:
	return _sheet().find_children("*", "HBoxContainer", true, false) \
		.filter(func(b) -> bool: return b.has_meta("refusal")) \
		.map(func(b) -> String: return String(b.get_meta("refusal")) + ("" if b.find_children("*", "TextureRect", false, false).size() == 1 else " without a glyph"))


## The sheet's lines among `texts`, in its order: [text, variation].
func _lines(texts: Array) -> Array:
	return _sheet().find_children("*", "Label", true, false).filter(func(l) -> bool: return l.text in texts) \
		.map(func(l) -> Array: return [l.text, String(l.theme_type_variation)])


## The sheet's visible words on the picture's draft, for the PR's prose delta (the prose budget counts a tab at rest).
func _check_the_words_are_counted() -> void:
	var words := 0
	for token in _text_of(_sheet()).split(" ", false):
		for ch in token:
			if (ch >= "A" and ch <= "Z") or (ch >= "a" and ch <= "z"):
				words += 1
				break
	print("test_finance_sheet: the open sheet shows %d words on a three-row draft" % words)


func _check_the_seats_are_the_forecast() -> void:
	var vote: Dictionary = FinanceRead.draft(_state, _loader, _panel.shared_draft().bill())["vote"]
	var text := _text_of(_sheet())
	for key in ["yes_seats", "no_seats"]:
		if not text.contains(str(int(vote[key]))):
			_fail("the sheet's seats lack %s = %d" % [key, int(vote[key])])


func _check_a_draft_move_repaints_the_open_sheet() -> void:
	var draft = _panel.shared_draft()
	draft.set_value(FinanceDraft.SPENDING, "defence", draft.live(FinanceDraft.SPENDING, "defence") + 0.5)
	_panel._on_moved()
	_settle()
	if _sheet().find_child("SheetRow_spending_pct_gdp_defence", true, false) == null:
		_fail("a row drafted while the sheet is open does not reach it")
	draft.set_value(FinanceDraft.SPENDING, "defence", draft.live(FinanceDraft.SPENDING, "defence"))
	_panel._on_moved()
	_settle()
	if _sheet().find_child("SheetRow_spending_pct_gdp_defence", true, false) != null:
		_fail("a row dragged back to its live value stays on the sheet")


## The retro review's item 2: the sheet's stamp hashed the priceable rows alone, so an abolition (or a new tax)
## drafted with the sheet open never reached it, and Table tabled rows the player had not been shown.
func _check_an_abolition_repaints_the_open_sheet() -> void:
	var draft = _panel.shared_draft()
	var kind := ""
	for key in _state.player().tax_rates_pct:
		if String(key) != "vat" and float(_state.player().tax_rates_pct[key]) > 0.0:
			kind = String(key)
			break
	var row_name := "SheetRow_" + FinanceRows.row_id(FinanceDraft.ABOLISH, kind).replace(":", "_")
	# The autumn month, or the panel's sweep takes the abolition out of the draft.
	var month := int(_state.month)
	_state.month = int(_loader.nations[_state.player().id].finance_autumn_month)
	_panel._on_moved()
	_settle()
	draft.toggle_abolish(kind)
	_panel._on_moved()
	_settle()
	if _sheet().find_child(row_name, true, false) == null:
		_fail("an abolition drafted while the sheet is open does not reach it (%s)" % kind)
	draft.toggle_abolish(kind)
	_panel._on_moved()
	_settle()
	if _sheet().find_child(row_name, true, false) != null:
		_fail("an abolition taken back stays on the open sheet (%s)" % kind)
	_state.month = month
	_panel._on_moved()
	_settle()


## Pass 2's T3 on #392: a new tax's rate moved with the sheet open reaches it (a birth is no pending() row either).
func _check_a_birth_rate_change_repaints_the_open_sheet() -> void:
	var draft = _panel.shared_draft()
	var ns = _state.player()
	var kind := ""
	for k in ns.tax_library:
		if not ns.tax_rates_pct.has(k) and ns.tax_library[k].has("rate_range_pct"):
			kind = String(k)
			break
	if kind == "":
		_fail("premise: every kind is in force")
		return
	var month := int(_state.month)
	_state.month = int(_loader.nations[ns.id].finance_autumn_month)
	_panel._on_moved()
	_settle()
	var span: Array = ns.tax_library[kind]["rate_range_pct"]
	draft.set_create(kind, float(span[0]) + (float(span[1]) - float(span[0])) * 0.25)
	_panel._on_moved()
	_settle()
	var row_name := "SheetRow_" + FinanceRows.row_id(FinanceDraft.TAX, kind).replace(":", "_")
	var row := _sheet().find_child(row_name, true, false)
	if row == null:
		_fail("a birth drafted while the sheet is open does not reach it (%s)" % kind)
	else:
		var before := _text_of(row)
		draft.set_value(FinanceDraft.TAX, kind, float(span[0]) + (float(span[1]) - float(span[0])) * 0.75)
		_panel._on_moved()
		_settle()
		var now := _sheet().find_child(row_name, true, false)
		if now == null or _text_of(now) == before:
			_fail("a new tax's rate moved while the sheet is open does not repaint it (%s)" % kind)
	draft.clear_create(kind)
	_state.month = month
	_panel._on_moved()
	_settle()


func _check_closing_keeps_the_draft() -> void:
	var close := _node("SheetClose") as Button
	close.grab_focus()  # a press takes the focus
	close.pressed.emit()
	if _sheet().visible:
		_fail("Close did not close the sheet")
	if _panel.get_viewport().gui_get_focus_owner() != _node("Review"):
		_fail("closing the sheet does not give the keyboard back to the footer's Review")
	if _panel.shared_draft().count() != 3:
		_fail("closing the sheet lost the draft (%d rows left)" % _panel.shared_draft().count())


func _check_france_may_force_and_says_the_censure() -> void:
	_open_sheet()
	_settle()
	var force := _node("Force") as CheckBox
	if force == null or not force.is_visible_in_tree():
		_fail("France's sheet offers no forced passage")
		return
	force.button_pressed = true
	_settle()
	var text := _text_of(_sheet())
	var censure: Dictionary = Government.resolve_censure(_state.player(), _loader.parties.get("FRA", []), true)
	if not text.contains("%d seats would move" % int(censure["for_seats"])) or not text.contains("%d are needed" % Government.censure_seats(_state.player())):
		_fail("the censure line does not carry the Government window's tally")
	if text.contains("It survives") != not bool(censure["carried"]):
		_fail("the censure outcome is not the resolver's")
	if not text.to_lower().contains("without a vote"):
		_fail("a forced bill does not say it is adopted without a vote")
	if not text.contains("censure") and not text.contains("Censure"):
		_fail("a forced bill does not say the censure it meets")
	force.button_pressed = false
	_settle()


func _check_table_from_the_sheet_tables_the_draft() -> void:
	var table := _node("SheetTable") as Button
	if table == null or table.disabled:
		_fail("the sheet's Table is missing or down on a legal draft")
		return
	table.pressed.emit()
	var ns = _state.player()
	if not FinanceBillLaw.is_finance(String(ns.tabled_bill.get("law_id", ""))):
		_fail("the sheet's Table did not table a finance bill")
	elif bool(ns.tabled_bill.get("forced", false)):
		_fail("an unforced Table wrote a forced bill")
	if _panel.shared_draft().count() != 0:
		_fail("the draft survives a tabling")
	if _sheet().visible:
		_fail("the sheet stays open after tabling")


func _check_forcing_writes_a_forced_bill() -> void:
	_panel._on_withdraw()
	_draft_three()
	_panel._process(0.0)
	_open_sheet()
	_settle()
	(_node("Force") as CheckBox).button_pressed = true
	_settle()
	(_node("SheetTable") as Button).pressed.emit()
	var ns = _state.player()
	if ns.tabled_bill.is_empty() or not bool(ns.tabled_bill.get("forced", false)):
		_fail("a ticked Force did not write a forced bill (%s)" % [ns.tabled_bill])


func _check_withdraw_only_while_a_bill_is_at_vote() -> void:
	_draft_three()
	_panel._process(0.0)
	_open_sheet()
	_settle()
	var withdraw := _node("SheetWithdraw") as Button
	if withdraw == null or not withdraw.is_visible_in_tree():
		_fail("a bill is at vote and the sheet offers no Withdraw")
		return
	withdraw.pressed.emit()
	if not _state.player().tabled_bill.is_empty():
		_fail("Withdraw left the bill at vote")
	_settle()
	if _panel.shared_draft().count() != 3:
		_fail("Withdraw dropped the draft")
	if _sheet().visible:
		_settle()
	var again := _node("SheetWithdraw") as Button
	if again != null and again.is_visible_in_tree():
		_fail("Withdraw stays offered with no bill at vote")
	_panel.shared_draft().revert()


## The author's chart rules (2026-11-28), on the rail: zero is a line down the whole chart, at the
## right while the books run a deficit; a deficit reaches left of it; a change that widens the deficit steps left and
## one that narrows it steps right, each signed as the list signs it.
func _check_the_waterfall_is_mirrored() -> void:
	_draft_three()  # Health up widens it; Education down narrows it
	_panel._process(0.0)
	_open_sheet()
	_settle()
	for chart in [_panel._foot._chart]:
		chart.size = Vector2(480.0, chart.custom_minimum_size.y)
		var zero: Rect2 = chart.zero_rect()
		if zero.position.y != 0.0 or zero.size != Vector2(1.0, chart.row_top(chart.row_count())) or absf(zero.position.x - chart.x_of(0.0)) > 1.0:
			_fail("the zero line is not 1 px down the whole chart at zero: %s" % zero)
		for i in chart.row_count():
			if chart.bar_rect(i).end.x > zero.position.x + 1.0:
				_fail("in deficit, row %d reaches right of zero" % i)
		var today: Rect2 = chart.bar_rect(0)
		var health: Rect2 = chart.bar_rect(1)
		var education: Rect2 = chart.bar_rect(2)
		if absf(today.end.x - chart.x_of(0.0)) > 0.5 or today.position.x >= zero.position.x - 1.0:
			_fail("today's deficit does not reach left of zero: %s" % today)
		if absf(health.end.x - today.position.x) > 0.5 or health.position.x >= today.position.x - 0.5:
			_fail("a widening step does not step left: %s after %s" % [health, today])
		if absf(education.position.x - health.position.x) > 0.5 or education.end.x <= health.position.x + 0.5:
			_fail("a narrowing step does not step right: %s after %s" % [education, health])
		if not chart.figure(1).begins_with("\u2212") or not chart.figure(2).begins_with("+") or chart.bar_color(1) != Tones.BAD or chart.bar_color(2) != Tones.GOOD:
			_fail("the steps read %s and %s" % [chart.figure(1), chart.figure(2)])
	# The document walks the same bill a side at a time: spending widens it, revenue narrows it.
	var drawn := _document_chart()
	drawn.size = Vector2(1008.0, drawn.custom_minimum_size.y)
	var said := range(drawn.row_count()).map(func(i: int) -> String: return drawn.label(i))
	if said != ["Today", "More spending", "More revenue", "With the bill"]:
		_fail("the document's balance is walked as %s" % [said])
	elif not drawn.figure(1).begins_with("\u2212") or not drawn.figure(2).begins_with("+") or drawn.bar_color(1) != Tones.BAD \
			or drawn.bar_color(2) != Tones.GOOD or drawn.sub(1) != "2 changes" or drawn.sub(2) != "1 change":
		_fail("the document's sides read %s '%s' and %s '%s'" % [drawn.figure(1), drawn.sub(1), drawn.figure(2), drawn.sub(2)])
	elif drawn.bar_rect(0).end.x > drawn.zero_rect().position.x + 1.0 or not drawn.cut_rects(1).is_empty():
		# Health up and Education down pull apart: the spending bar is the net.
		_fail("in deficit, the document draws %s, spending cut %s" % [drawn.bar_rect(0), drawn.cut_rects(1)])
	_panel.close_sheet()


func _document_chart() -> Control:
	return _sheet().find_child("SheetBalance", true, false) as Control


## The author's rule (2026-11-28): a deficit's figure prints a size and its side carries the sign (a word on the rail,
## the named side of the scale on the document), so a surplus is never a negative deficit. Fresh books each time: FinancePrice
## keeps today's by the day. A case is [pensions moved on the books, then drafted, the captions' words]; the last two stand
## near balance, where a small draft crosses zero.
func _check_a_surplus_says_surplus() -> void:
	var books := FinancePrice.new()
	books.setup(GameState.new_game(_loader, "FRA"))
	var level := -float(books.now()["deficit_pct_gdp"])
	for case in [[0.0, -0.5, "Deficit"], [0.0, -8.0, "Deficit → surplus"], [-8.0, -0.5, "Surplus"], [-8.0, 8.0, "Surplus → deficit"],
			[level + 0.4, -0.6, "Deficit → surplus"], [level - 0.4, 0.6, "Surplus → deficit"]]:
		var state = GameState.new_game(_loader, "FRA")
		var ns = state.player()
		ns.spending_pct_gdp["pensions"] = float(ns.spending_pct_gdp["pensions"]) + float(case[0])
		Budget.recompute(state, ns)
		_panel.setup(state, _loader)
		_state = state
		var draft = _panel.shared_draft()
		draft.revert()
		_panel._on_moved()
		_panel._process(0.0)
		var held := _plate_width()
		draft.set_value(FinanceDraft.SPENDING, "pensions", draft.live(FinanceDraft.SPENDING, "pensions") + float(case[1]))
		_panel._on_moved()
		_panel._process(0.0)
		if held <= 0.0 or _plate_width() != held:
			_fail("%s: the draft takes the plate from %s to %s px wide" % [case[2], held, _plate_width()])
		_open_sheet()
		_settle()
		var price := FinancePrice.new()
		price.setup(state)
		var now := price.now()
		var after := price.after(draft.pending())
		var was := float(now["deficit_pct_gdp"])
		var will := float(after["deficit_pct_gdp"])
		var words := String(case[2])
		if (was < 0.0) != words.begins_with("Surplus") or (will < 0.0) != (words.ends_with("surplus") or words == "Surplus"):
			_fail("premise (%s): the books run %.2f to %.2f %% of GDP" % [words, was, will])
		var want := [
			"%s → %s\u00a0bn\u00a0€" % [Num.f(absf(was * float(now["gdp_eur_bn"]) / 100.0), 0), Num.f(absf(will * float(after["gdp_eur_bn"]) / 100.0), 0)], words + ", a year",
			"%s → %s%%" % [Num.f(absf(was), 2), Num.f(absf(will), 2)], words + ", of GDP"]
		# T9 on #468: the page's head says the same, the bill's figure over today's, unsigned.
		var side: String = "%s, a year" % ("Surplus" if will < 0.0 else "Deficit")
		var said := "%s | %s | %s" % _head_says()
		# R8 on #605: across zero, the figure before says which side it was on.
		var before: String = "was" if (was < 0.0) == (will < 0.0) else ("surplus was" if was < 0.0 else "deficit was")
		var head_want := "%s | %s\u00a0bn\u00a0€ | %s %s · %s%% of GDP" % [side, Num.f(absf(will * float(after["gdp_eur_bn"]) / 100.0), 0), before,
			Num.f(absf(was * float(now["gdp_eur_bn"]) / 100.0), 0), Num.f(absf(will), 1)]
		if said != head_want:
			_fail("%s: the head says '%s', want '%s'" % [words, said, head_want])
		# Pass 2 T7 on #468: the rail's line and its folded line say the same word, with the same sizes, and read
		# one way, today to the bill, as the caption's arrow does.
		var rail_line := ("%s, a year: %s; %s of GDP." % [words, want[0], want[2]]).replace("\u00a0", " ")
		# No figure parts from its unit at a line's end (Design R1 on #468).
		var rail: String = _panel._foot._pct.text
		if rail.replace(" ", " ") != rail_line or rail.contains(" bn") or rail.contains(" €") or rail.contains(" %"):
			_fail("%s: the rail says '%s', want '%s' with its units held to their figures" % [words, rail.c_escape(), rail_line])
		var folded := "%s, a year: %s" % [words, want[0]]
		if not _panel._foot._strip.line_text().ends_with(folded):
			_fail("%s: the folded rail says '%s', want it to end '%s'" % [words, _panel._foot._strip.line_text(), folded])
		# The document: each total a size on its own side of zero, the sides named, its share of GDP under its name.
		var chart := _document_chart()
		chart.size = Vector2(1008.0, chart.custom_minimum_size.y)
		var last: int = chart.row_count() - 1
		for end in [[0, was, float(now["gdp_eur_bn"]), "Today"], [last, will, float(after["gdp_eur_bn"]), "With the bill"]]:
			var row: int = end[0]
			var pct := float(end[1])
			var bar: Rect2 = chart.bar_rect(row)
			var drawn := [chart.label(row), chart.figure(row), chart.sub(row)]
			var told := [end[3], "%s\u00a0bn\u00a0€" % Num.f(absf(pct * float(end[2]) / 100.0), 0), "%s%% of GDP" % Num.f(absf(pct), 2)]
			if drawn != told or (pct < 0.0) != (bar.position.x >= chart.zero_rect().position.x - 1.0):
				_fail("%s: the balance says %s at %s (zero %s), want %s" % [words, drawn, bar, chart.zero_rect().position.x, told])
		var sides: Array = chart.side_names().map(func(side: Array) -> String: return side[0])
		var expected: Array = ["Surplus, bn € a year"] if was < 0.0 and will < 0.0 else \
			(["Deficit, bn € a year", "Surplus"] if was < 0.0 or will < 0.0 else ["Deficit, bn € a year"])
		if sides != expected:
			_fail("%s: the balance names its sides %s, want %s" % [words, sides, expected])
		# The rail names a total in surplus in its row's name (the author, 2026-11-28), under a title that holds
		# whichever side of zero the totals fall on.
		var names := ["Surplus today" if was < 0.0 else "Today", "Surplus with the bill" if will < 0.0 else "With the bill"]
		var walked: Control = _panel._foot._chart
		var named := [walked.label(0), walked.label(walked.row_count() - 1)]
		if named != names:
			_fail("%s: the rail names its totals %s, want %s" % [words, named, names])
		var title: String = walked.get_parent().get_child(0).text
		if title != "THE BALANCE, A YEAR":
			_fail("%s: the rail's chart is titled '%s', want 'THE BALANCE, A YEAR'" % [words, title])
		_panel.close_sheet()


## The author's rule (2026-11-28): a change under a tenth of a billion reads in millions, never "0.0 bn": in both
## lists of changes and on both charts.
func _check_a_small_change_reads_in_millions() -> void:
	_state = GameState.new_game(_loader, "FRA")
	_panel.setup(_state, _loader)
	_panel._dirty = true
	_panel._process(0.0)
	var draft = _panel.shared_draft()
	draft.revert()
	draft.set_value(FinanceDraft.TAX, "capital_gains", draft.live(FinanceDraft.TAX, "capital_gains") + 0.1)
	_panel._on_moved()
	_panel._process(0.0)
	_open_sheet()
	_settle()
	var price := FinancePrice.new()
	price.setup(_state)
	var said := EffectsStrip.sum_text(price.row_balance_bn(draft.rows()[0]))
	if not said.ends_with("\u00a0m\u00a0€"):
		_fail("premise: a 0.1 point of capital gains moves %s, not millions" % said)
	var rail := _panel._foot.find_child("Money_tax_rates_pct_capital_gains", true, false) as Label
	var listed := _sheet().find_child("SheetRow_tax_rates_pct_capital_gains", true, false).find_child("Money", true, false) as Label
	# T10 on #468: the list's change too, never "+0.0" for a sum that moved (its unit is the section head's).
	var column := (_panel._ctx["rows"]["tax_rates_pct:capital_gains"]["change"] as Label).text
	if column != Num.fs(price.row_balance_bn(draft.rows()[0]), 2):
		_fail("a small change reads '%s' on its row" % column)
	var got := [rail.text, listed.text, _panel._foot._chart.figure(1), _document_chart().figure(1)]
	if got != [said, said, said, said]:
		_fail("a small change reads %s on the rail's list, the document's list and the two charts, want %s" % [got, said])
	# The same on the document's sums (parent ruling on #468): revenue moved reads in millions; spending, with no
	# change, has no sum and no bar.
	var moved: Dictionary = price.moves(draft.pending())
	var revenue := EffectsStrip.sum_text(float(moved["revenue_bn"]))
	if not revenue.ends_with("\u00a0m\u00a0€"):
		_fail("premise: a 0.1 point of capital gains moves revenue %s, not millions" % revenue)
	_expect_side_texts(["<none>", revenue], "the moved side's")
	var empty := _sheet().find_child("SheetSpending", true, false)
	if not _text_of(empty).contains("No change.") or _document_chart().row_count() != 3:
		_fail("a side with no change says '%s' and the balance has %d rows" % [_text_of(empty), _document_chart().row_count()])
	_panel.close_sheet()


## The author's rule (2026-11-28): two changes under 50 m are one row of the rail's chart, which stays open across a
## repaint; the list keeps both. The bill already before the Assembly is no change, so it is never one of them.
func _check_small_changes_share_a_row_on_the_rail() -> void:
	_state = GameState.new_game(_loader, "FRA")
	_panel.setup(_state, _loader)
	var draft = _panel.shared_draft()
	draft.revert()
	for kind in ["capital_gains", "alcohol_duty"]:
		draft.set_value(FinanceDraft.TAX, kind, draft.live(FinanceDraft.TAX, kind) + 0.1)
	_panel._on_moved()
	_panel._process(0.0)
	var chart: Control = _panel._foot._chart
	var fold := chart.find_child("FoldRow", true, false) as BaseButton
	if fold == null or not fold.visible or chart.row_count() != 3:
		_fail("two changes under 50 m take %d rows on the rail's chart" % chart.row_count())
		return
	for kind in ["capital_gains", "alcohol_duty"]:
		if _panel._foot.find_child("Money_tax_rates_pct_" + kind, true, false) == null:
			_fail("the rail's list lost %s to the chart's fold" % kind)
	fold.pressed.emit()
	_panel._dirty = true
	_panel._process(0.0)
	if chart.row_count() != 5:
		_fail("opened and repainted, the rail's chart has %d rows, want 5" % chart.row_count())
	fold.pressed.emit()
	draft.revert()
	FinanceBill.table(_state, _loader, {"tax_rates_pct": {"capital_gains": 0.1}})
	draft.set_value(FinanceDraft.TAX, "alcohol_duty", draft.live(FinanceDraft.TAX, "alcohol_duty") + 0.1)
	_panel._on_moved()
	_panel._process(0.0)
	if not chart.figure(1).ends_with("\u00a0m\u00a0€"):
		_fail("premise: the tabled bill's step reads %s, not millions" % chart.figure(1))
	var named: Array = range(chart.row_count()).map(func(i) -> String: return chart.label(i))
	if fold.visible or named.size() != 4 or named[1] != "The bill before the Assembly":
		_fail("a small tabled bill and one small change read %s" % [named])
	_panel._on_withdraw()
	draft.revert()


func _check_britain_has_no_forcing() -> void:
	var state = GameState.new_game(_loader, "GBR")
	_panel.setup(state, _loader)
	_state = state
	_panel._dirty = true
	_panel._process(0.0)
	var draft = _panel.shared_draft()
	draft.set_value(FinanceDraft.SPENDING, "health", draft.live(FinanceDraft.SPENDING, "health") + 1.0)
	_panel._on_moved()
	_panel._process(0.0)
	_open_sheet()
	_settle()
	var force := _node("Force") as CheckBox
	if force != null and force.is_visible_in_tree():
		_fail("Britain's sheet offers a forced passage")
	if _sheet() == null or not _sheet().visible:
		_fail("Britain's sheet did not open")


## A side's bar is named by what it does, the word carrying the sign, and prints its move: signed, in the unit its
## size calls for (QA's f5 on #468: never zero for money that moved), and a side that moves nothing says so with "0 bn".
func _check_a_total_shows_its_size() -> void:
	var price := FinancePrice.new()
	price.setup(_state)
	for case in [[0.023, -0.0000004, ["More spending", "\u221223\u00a0m\u00a0€", "Less revenue", "\u2212400\u00a0€"]],
			[-14.6, 5.7, ["Less spending", "+14.6\u00a0bn\u00a0€", "More revenue", "+5.7\u00a0bn\u00a0€"]],
			[0.0, 0.0, ["Spending unchanged", "0\u00a0bn\u00a0€", "Revenue unchanged", "0\u00a0bn\u00a0€"]]]:
		var box := VBoxContainer.new()
		_panel.add_child(box)
		var sides := [{"spending": true, "bn": -float(case[0]), "parts": [{"name": "a", "value": -float(case[0])}]},
			{"spending": false, "bn": float(case[1]), "parts": [{"name": "b", "value": float(case[1])}]}]
		var chart := FinanceSteps.balance(box, price, {"deficit_now_bn": 147.0, "deficit_after_bn": 150.0, "deficit_after_pct": 5.1}, sides, false)
		var got := [chart.label(1), chart.figure(1), chart.label(2), chart.figure(2)]
		if got != case[2]:
			_fail("sides of %s and %s bn read %s, want %s" % [case[0], case[1], got, case[2]])
		_panel.remove_child(box)
		box.queue_free()
	if FinanceChangeList.side_text(0.0) != "0\u00a0bn\u00a0€":
		_fail("a list's sum of nothing reads '%s'" % FinanceChangeList.side_text(0.0))


## Call 12 on #468: a deficit that is not zero never reads "0 bn", on the totals, the charts' ends or the page's head.
func _check_a_whole_never_reads_zero() -> void:
	var said := FinanceSteps.sizes_bn({"deficit_now_bn": 0.3, "deficit_after_bn": -0.0000004})
	if said != "0.3\u00a0bn\u00a0€ → 400\u00a0€":
		_fail("deficits of 0.3 bn and a 400 € surplus read '%s'" % said)
	if FinanceSteps.sizes_bn({"deficit_now_bn": 147.2, "deficit_after_bn": 213.6}) != "147 → 214\u00a0bn\u00a0€":
		_fail("two whole deficits read '%s', want one unit" % FinanceSteps.sizes_bn({"deficit_now_bn": 147.2, "deficit_after_bn": 213.6}))
	var total: Dictionary = FinanceSteps._total("Today", "Surplus today", -0.0003)
	if total["figure"] != "300\u00a0k\u00a0€":
		_fail("a chart's end for a 300 k deficit reads '%s'" % total["figure"])
	var book: Dictionary = _panel._book.duplicate()
	for case in [[0.3, "0.3\u00a0bn\u00a0€"], [-0.0000004, "400\u00a0€"], [147.2, "147\u00a0bn\u00a0€"]]:
		_panel._book["deficit_bn"] = case[0]
		_panel._head.refresh(_state.player(), _panel._book, 0, {}, _panel._forecast, "", 0, {}, false)
		if _head_says()[1] != case[1]:
			_fail("%s bn: the head says '%s'" % [case[0], _head_says()[1]])
	_panel._book = book


## The document's phrases name three and count the rest, as the rail's do: the hover says what the triangle means and
## names them all (Design R2 on #468).
func _check_who_hovers_name_every_bloc() -> void:
	_draft_three()
	_panel._process(0.0)
	_open_sheet()
	_settle()
	var list = _sheet().find_child("SheetSpending", true, false)
	var box := HBoxContainer.new()
	_panel.add_child(box)
	list._who_line(box, FinanceDraft.SPENDING, "health", true)
	var blocs: Array = list._who.line_blocs(_state, _loader, "health")
	var line := box.get_child(0) as Label if box.get_child_count() > 0 else null
	if blocs.size() <= FinanceWho.NAMES_SHOWN or line == null:
		_fail("premise: health weighs %d blocs" % blocs.size())
	elif line.mouse_filter != Control.MOUSE_FILTER_PASS or not line.tooltip_text.contains(Labels.bloc(String(blocs[-1]))) \
			or not line.tooltip_text.begins_with("Gain from it: ") or not line.text.begins_with("▲ "):
		_fail("a rise on health says '%s', its hover '%s'" % [line.text, line.tooltip_text])
	_panel.remove_child(box)
	box.queue_free()
	_panel.close_sheet()


## Every label and button text under a node, one string.
## The deficit in the page's head: [its name, the figure, the line under it].
func _head_says() -> Array:
	var column: Control = _panel._head.standing.deficit
	return [column.get_child(0).text, column.get_child(1).get_meta("shown"), column.get_child(2).text]


## What the deficit's plate asks for: the debt stands right after it.
func _plate_width() -> float:
	return (_panel._head.standing.deficit as Control).get_combined_minimum_size().x


func _text_of(node: Node) -> String:
	var out := PackedStringArray()
	for child in node.find_children("*", "", true, false):
		if child is Label:
			out.append((child as Label).text)
		elif child is RichTextLabel:
			out.append((child as RichTextLabel).get_parsed_text())
		elif child is Button:
			out.append((child as Button).text)
	if node is Label:
		out.append((node as Label).text)
	return " ".join(out)


func _fail(message: String) -> void:
	_failures.append(message)
	push_error("FAIL: " + message)


func _finish() -> bool:
	for failure in _failures:
		print("FAIL ", failure)
	print("test_finance_sheet: %s" % ("FAILED (%d)" % _failures.size() if not _failures.is_empty() else "ok"))
	quit(1 if not _failures.is_empty() else 0)
	return true
