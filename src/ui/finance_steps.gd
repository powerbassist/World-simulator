extends RefCounted

## The deficit walked, for the bill's rail (finance_foot.gd) and its document (finance_sheet.gd). Both price from the
## same FinancePrice, so the two can never disagree. The rail walks it change by change: today, the bill already before
## the Assembly (an amendment's first step), each drafted change a signed step, what the rows alone do not explain, the
## bill. The document walks it side by side on one drawn scale (balance(), Design's option C). Both plot the BALANCE
## (the author, 2026-11-28): a deficit reaches left of zero, a change that widens it steps left, and a step reads as the
## list reads it: signed, in the unit its size calls for. The totals print their size.

const FinanceRows = preload("res://src/ui/finance_rows.gd")
const FinanceBillLaw = preload("res://src/sim/finance_bill_law.gd")
const ChartKit = preload("res://src/ui/chart_kit.gd")
const ChartWaterfall = preload("res://src/ui/chart_waterfall.gd")
const EffectsStrip = preload("res://src/ui/effects_strip.gd")
const Strings = preload("res://src/ui/strings.gd")
const Num = preload("res://src/ui/num.gd")

## A residual under this (bn a year) is rounding, not a step.
const RESIDUAL_BN := 0.05
## A step under this (bn a year) reads ±0.0 at one decimal, the author's "insignificant rows" (2026-11-28): two or
## more of them are one row on the chart, which a press opens. The list of changes keeps every row.
const SMALL_STEP_BN := 0.05
## The chart's name column at text 100: a change and its figures ("Health, 11.0 → 12.5").
const LABEL_W := 190.0


## Fills `chart` from the draft's rows; `whole` is FinancePrice.whole of the same draft, `refused` whether tabling
## refuses it (a refused draft has no merged text, so the bill already tabled is no step of it).
static func setup(chart: ChartWaterfall, state, loader, draft, price, whole: Dictionary, refused: bool) -> void:
	var ns = state.player()
	var steps := []
	var walked := 0.0
	# An amendment's money is the whole bill's: the bill already tabled is its own first step (pass 2 T6 on #443).
	if FinanceBillLaw.tabled(ns) != null and not refused:
		var alone: Dictionary = price.tabled(loader)
		walked = float(alone["deficit_now_bn"]) - float(alone["deficit_after_bn"])
		# Never folded: it is not one of the changes the row would count.
		steps.append({"label": Strings.t("The bill before the Assembly"), "value": walked, "keep": true})
	for row in draft.rows():
		var gain: float = price.row_balance_bn(row)
		steps.append({"label": FinanceRows.change_label(ns, row), "tail": ", " + FinanceRows.change_figures(ns, row), "value": gain})  # the figures are never cut
		walked += gain
	var now := -float(whole["deficit_now_bn"])
	var after := -float(whole["deficit_after_bn"])
	if absf(after - now - walked) >= RESIDUAL_BN:
		steps.append({"label": Strings.t("Together, and what the rows alone miss"), "value": after - now - walked})
	chart.setup(_total(Strings.t("Today"), Strings.t("Surplus today"), now), steps,
		_total(Strings.t("With the bill"), Strings.t("Surplus with the bill"), after),
		{"label_w": LABEL_W, "worse_up": false, "step_text": EffectsStrip.sum_text, "zero_under": EffectsStrip.SUM_ZERO_BN,
			"fold_under": SMALL_STEP_BN})


## The balance with nothing drafted: what comes in, what is borrowed (or left over), what is spent. `now` is
## FinancePrice.now().
static func today(chart: ChartWaterfall, now: Dictionary) -> void:
	var bn := func(key: String) -> float: return float(now[key]) / 100.0 * float(now["gdp_eur_bn"])
	var revenue: float = bn.call("total_revenue_pct_gdp")
	var spending: float = bn.call("total_spending_pct_gdp")
	chart.setup({"label": Strings.t("Revenue"), "value": revenue, "figure": EffectsStrip.whole_text(revenue)},
		[{"label": Strings.t("Borrowed") if spending > revenue else Strings.t("Left over"), "value": spending - revenue, "keep": true}],
		{"label": Strings.t("Spending"), "value": spending, "figure": EffectsStrip.whole_text(spending)},
		{"label_w": LABEL_W, "step_text": EffectsStrip.whole_text, "zero_under": INF})  # no tone: the game holds no line that borrowing crosses


## The document's balance (chart_balance.gd): today, what each side of the bill moves, the balance with the bill.
## `whole` is FinancePrice.whole of the draft; `sides` [{spending, bn, parts}] in the order drawn, `bn` the whole side's
## move of the balance and `parts` [{name, value}] its drafted rows. An `amendment`'s side also holds the bill already
## before the Assembly. A side nothing moves has no row.
static func balance(parent: Control, price, whole: Dictionary, sides: Array, amendment: bool) -> Control:
	var steps := []
	for side in sides:
		var bn := float(side["bn"])
		var rows: int = (side["parts"] as Array).size()
		if rows == 0 and absf(bn) < EffectsStrip.SUM_ZERO_BN:
			continue
		var spending: bool = side["spending"]
		var sub := Strings.tn("%d change", "%d changes", rows) % rows if rows > 0 else ""  # a side moved by the others' rows
		var tip := Strings.tn("%d change · %s a year", "%d changes · %s a year", rows) % [rows, move_text(bn)]
		if rows == 0:
			tip = Strings.t("The whole bill: %s a year") % move_text(bn)
		if amendment:
			sub = Strings.tn("%d new change", "%d new changes", rows) % rows if rows > 0 else Strings.t("From the tabled bill")
			tip = Strings.t("The whole bill: %s a year") % move_text(bn)
		steps.append({"label": _side_name(spending, bn), "sub": sub, "value": bn, "tip": tip, "parts": side["parts"]})
	var now := -float(whole["deficit_now_bn"])
	var after := -float(whole["deficit_after_bn"])
	var share := func(pct: float) -> String: return Strings.t("%s%% of GDP") % Num.f(absf(pct), 2)
	return ChartKit.balance(parent, {"label": Strings.t("Today"), "sub": share.call(float(price.now().get("deficit_pct_gdp", 0.0))),
			"value": now, "figure": EffectsStrip.whole_text(now)}, steps,
		{"label": Strings.t("With the bill"), "sub": share.call(float(whole["deficit_after_pct"])), "value": after, "figure": EffectsStrip.whole_text(after)},
		{"title": Strings.t("The balance"), "deficit": Strings.t("Deficit, bn € a year"), "surplus": Strings.t("Surplus"),
			"surplus_only": Strings.t("Surplus, bn € a year"), "step_text": move_text, "zero_under": EffectsStrip.SUM_ZERO_BN})


## A side's name by what it does, the word carrying the sign: `bn` is its move of the balance.
static func _side_name(spending: bool, bn: float) -> String:
	if absf(bn) < EffectsStrip.SUM_ZERO_BN:
		return Strings.t("Spending unchanged") if spending else Strings.t("Revenue unchanged")
	if spending:
		return Strings.t("More spending") if bn < 0.0 else Strings.t("Less spending")
	return Strings.t("Less revenue") if bn < 0.0 else Strings.t("More revenue")


## A move as its bar and the list's heads print it: signed in the unit its size calls for, and "0 bn" (never "0.0")
## for one that moves nothing.
static func move_text(bn: float) -> String:
	return EffectsStrip.whole_text(0.0) if absf(bn) < EffectsStrip.SUM_ZERO_BN else EffectsStrip.sum_text(bn)


## The "a year" and "of GDP" captions, by whether today's books and the books with the bill are in surplus: the
## rail's lines (the author, 2026-11-28: a surplus is never shown as a negative deficit).
static func balance_captions(today: bool, with_bill: bool) -> Array[String]:
	if today and with_bill:
		return [Strings.t("Surplus, a year"), Strings.t("Surplus, of GDP")]
	if today:
		return [Strings.t("Surplus → deficit, a year"), Strings.t("Surplus → deficit, of GDP")]
	if with_bill:
		return [Strings.t("Deficit → surplus, a year"), Strings.t("Deficit → surplus, of GDP")]
	return [Strings.t("Deficit, a year"), Strings.t("Deficit, of GDP")]


## The "a year" caption of a FinancePrice.whole: which side its two sizes stand on, today and with the bill.
static func year_caption(whole: Dictionary) -> String:
	return balance_captions(float(whole["deficit_now_bn"]) < 0.0, float(whole["deficit_after_bn"]) < 0.0)[0]


## Its two deficits as sizes, today's and the bill's, unsigned: the caption says which side each is.
## One unit, said once, while both read in whole billions; else each says its own.
static func sizes_bn(whole: Dictionary) -> String:
	var now := float(whole["deficit_now_bn"])
	var after := float(whole["deficit_after_bn"])
	var from := EffectsStrip.whole_text(now)
	if EffectsStrip.reads_whole(now) and EffectsStrip.reads_whole(after):
		from = Num.f(absf(now), 0)
	return "%s → %s" % [from, EffectsStrip.whole_text(after)]


## A total's row: where the balance stands, printed as its size. Its side of the zero line says which it is, and
## a surplus says so in its name too (the author, 2026-11-28): first, where a cut name keeps it.
static func _total(label: String, surplus_label: String, balance: float) -> Dictionary:
	return {"label": surplus_label if balance > 0.0 else label, "value": balance, "figure": EffectsStrip.whole_text(balance)}
