extends RefCounted

## The deficit walked change by change, the bill's rail (finance_foot.gd) and its document (finance_sheet.gd) alike:
## the same chart on both, so the two can never disagree. Today, the bill already before the Assembly (an
## amendment's first step), each drafted change a signed step, what the rows alone do not explain, the bill. It
## plots the BALANCE (the author, 2026-11-28): a deficit reaches left of zero, a change that widens it steps left,
## and a step reads as the list reads it: signed, in the unit its size calls for. The two totals print their size.

const FinanceRows = preload("res://src/ui/finance_rows.gd")
const FinanceBillLaw = preload("res://src/sim/finance_bill_law.gd")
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


## The "a year" and "of GDP" captions, by whether today's books and the books with the bill are in surplus: the
## document's totals and the rail's lines (the author, 2026-11-28: a surplus is never shown as a negative deficit).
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
