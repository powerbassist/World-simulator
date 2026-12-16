extends RefCounted

## What the books hold and where things stand in two years, in three pieces each sheet lays out its own way: `figures`
## (the deficit and the debt), `balance` (what is spent over what is taken in), `ahead` (a line a measure). The fixed
## sheet stacks them (finance_fixed.gd), the page's head sets them side by side (books_head.gd).

const PanelKit = preload("res://src/ui/panel_kit.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")
const Strings = preload("res://src/ui/strings.gd")
const Labels = preload("res://src/ui/labels.gd")
const Num = preload("res://src/ui/num.gd")
const EffectsStrip = preload("res://src/ui/effects_strip.gd")
const FigureUnit = preload("res://src/ui/figure_unit.gd")
const Forecast = preload("res://src/ui/budget_forecast.gd")
const FinanceRows = preload("res://src/ui/finance_rows.gd")
const FinanceDraft = preload("res://src/ui/finance_draft.gd")
const FinanceLook = preload("res://src/ui/finance_look.gd")
const FinanceBalance = preload("res://src/ui/finance_balance.gd")
const FinanceRange = preload("res://src/ui/finance_range.gd")

## [the forecast's key, the measure's id].
const MEASURES := [["proj_growth", "growth"], ["proj_unemployment", "unemployment"], ["proj_debt", "debt"]]

var figures := HBoxContainer.new()
var balance := FinanceBalance.new()
var ahead := VBoxContainer.new()
var deficit: VBoxContainer
var debt: VBoxContainer
## The forecast's head; the autumn's note takes its line.
var title: Label
## measure id -> {row, name, range, figure}.
var lines := {}


func _init() -> void:
	deficit = _figure(figures)
	debt = _figure(figures)
	title = _line(ahead, "", UiTheme.CAPTION)
	title.name = "AheadTitle"  # i18n: ok a node name, found by tests
	title.mouse_filter = Control.MOUSE_FILTER_PASS
	title.clip_text = true  # the autumn's note is longer than the sheet: its hover holds the rest
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for measure in MEASURES:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 18)
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		ahead.add_child(row)
		var name := _line(row, "", "")
		var range_mark := FinanceRange.new()
		row.add_child(range_mark)
		var figure := _line(row, "", ControlStyle.STRONG)
		figure.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		lines[measure[1]] = {"row": row, "name": name, "range": range_mark, "figure": figure}


## A head figure's column: its name, the figure, what stands under it.
func _figure(parent: Control) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	parent.add_child(column)
	_line(column, "", UiTheme.CAPTION)
	column.add_child(HBoxContainer.new())
	_line(column, "", UiTheme.CAPTION)
	return column


func _write(column: VBoxContainer, name: String, figure: String, under: String) -> void:
	(column.get_child(0) as Label).text = name
	(column.get_child(2) as Label).text = under
	var place: Control = column.get_child(1)
	if String(place.get_meta("shown", "")) == figure:
		return
	place.set_meta("shown", figure)
	for old in place.get_children():
		old.free()
	var unit := FigureUnit.new()
	unit.setup(figure, true, ControlStyle.DISPLAY)
	place.add_child(unit)


func _line(parent: Control, text: String, variation: String) -> Label:
	var label := PanelKit.plain_line(parent, text, PanelKit.Tone.PLAIN)
	label.theme_type_variation = variation
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	return label


## The books and the two years: today's, and with the draft. `moved` is {row id: the bn a year the draft moves it}; `changes`
## how many are drafted, `priced` the whole bill's price (finance_price.gd whole()), `births` how many of the changes put a
## new tax in force, which the forecast cannot take; `amendment`: the figures are the whole bill's, the changes the new rows.
func refresh(ns, book: Dictionary, changes: int, priced: Dictionary, forecast: Forecast, note: String, births: int, moved: Dictionary, amendment: bool) -> void:
	var now := float(book["deficit_bn"])
	var after := float(priced.get("deficit_after_bn", now))
	var share := absf(float(priced.get("deficit_after_pct", book["deficit_pct"])))
	var under: String = Strings.t("%s of GDP") % (Strings.t("%s%%") % Num.f(share, 1))
	# Across zero the figure before names its side, or "Surplus 5, was 10" reads as a surplus of 10.
	var crossed: String = (Strings.t("surplus was %s") if now < 0.0 else Strings.t("deficit was %s")) % Num.f(absf(now), 0) + " · "
	var same: String = Strings.t("was %s") % Num.f(absf(now), 0) + " · "
	if Num.f(after, 0) != Num.f(now, 0):
		under = (crossed if (after < 0.0) != (now < 0.0) else same) + under
	_write(deficit, Strings.t("Surplus, a year") if after < 0.0 else Strings.t("Deficit, a year"), EffectsStrip.whole_text(after), under)
	# The place of the longest line a draft writes there, so the debt beside it never steps aside for one.
	var under_label := deficit.get_child(2) as Label
	var font := under_label.get_theme_font("font")
	var gdp: String = Strings.t("%s of GDP") % (Strings.t("%s%%") % Num.f(88.8 if share >= 9.95 else 8.8, 1))
	var longest := 0.0
	for before in [same, crossed]:
		longest = maxf(longest, font.get_string_size(before + gdp, HORIZONTAL_ALIGNMENT_LEFT, -1, under_label.get_theme_font_size("font_size")).x)
	deficit.custom_minimum_size.x = longest
	_write(debt, Strings.t("Debt"), Strings.t("%s of GDP") % (Strings.t("%s%%") % Num.f(float(book["debt_pct"]), 0)), "")
	_bars(book, moved)
	var known := births == 0 or births < changes
	if note != "":
		title.text = note
	elif changes == 0 or not known:
		title.text = Strings.t("In 2 years, if nothing changes")
	else:
		title.text = Strings.tn("In 2 years, with your change", "In 2 years, with your %d changes", changes).replace("%d", str(changes))
	var hover := [note] if note != "" else []
	if births > 0:
		hover.append(Strings.t("A new tax is not in this forecast."))
	if amendment and changes > 0:
		hover.append(Strings.t("An amendment to the bill before the Assembly: the figures are the whole bill's."))
	title.tooltip_text = "\n".join(hover)
	var rows: Dictionary = forecast.rows(ns)
	var bounds: Dictionary = forecast.bounds(ns)
	var effect: Dictionary = forecast.effect() if changes > 0 and known else {}
	if forecast.updating() or (changes > 0 and known and effect.is_empty()):  # what stands is not yet what is drafted
		title.text += Forecast.UPDATING
	var widest := [0.0, 0.0]
	for measure in MEASURES:
		var parts: Dictionary = lines[measure[1]]
		var key := String(measure[0])
		(parts["name"] as Label).text = {"growth": Strings.t("Growth"), "unemployment": Strings.t("Unemployment"), "debt": Strings.t("Debt")}[measure[1]]  # i18n: row-ok the sheet's own label
		(parts["figure"] as Label).text = String((rows[key] as Array)[1 if changes > 0 and known else 0])
		(parts["row"] as Control).tooltip_text = ""
		if bounds.has(key):
			var series: PackedFloat64Array = effect.get("series", {}).get(measure[1], PackedFloat64Array())
			var by := series[-1] if not series.is_empty() else 0.0
			var today: float = {"growth": ns.growth_annual_pct, "unemployment": ns.unemployment_pct, "debt": ns.debt_to_gdp_pct()}[measure[1]]
			(parts["range"] as FinanceRange).setup(bounds[key][0] + by, bounds[key][1] + by, today)
			var places := 0 if measure[1] == "debt" else 1
			(parts["figure"] as Label).text = Strings.t("%s to %s%%") % [Num.f(bounds[key][0] + by, places), Num.f(bounds[key][1] + by, places)]
			(parts["figure"] as Label).text = (parts["figure"] as Label).text.replace("-", "\u2212")
			(parts["row"] as Control).tooltip_text = Strings.t("Today %s") % (Strings.t("%s%%") % Num.f(today, 1)) + _difference(measure[1], effect)
		for i in 2:
			var label: Label = parts[["name", "figure"][i]]
			label.custom_minimum_size.x = 0.0
			widest[i] = maxf(widest[i], label.get_combined_minimum_size().x)
	for id in lines:
		(lines[id]["name"] as Control).custom_minimum_size.x = widest[0]  # i18n: row-ok the sheet's own label
		(lines[id]["figure"] as Control).custom_minimum_size.x = widest[1]


## What the changes do to a measure against no change, on its hover.
func _difference(id: String, effect: Dictionary) -> String:
	if effect.is_empty():
		return ""
	var value := float(effect[id])
	var said: String = Strings.t("no visible effect") if absf(value) < 0.05 else Strings.t("%s pp") % Num.fs(value, 1) + " " + \
		{"growth": Strings.t("in year 1"), "unemployment": Strings.t("at most"), "debt": Strings.t("in 2 years")}[id]
	return "\n" + Strings.t("Against no change: %s") % said + ("\n" + Forecast.gdp_text(float(effect["gdp"])) if id == "growth" else "")


func _bars(book: Dictionary, moved: Dictionary) -> void:
	var out := []
	var sums := [0.0, 0.0]
	var part := func(name: String, bn: float, color: Color, side: int) -> Dictionary:
		sums[side] += maxf(bn, 0.0)
		return {"bn": maxf(bn, 0.0), "color": color, "tip": Strings.t("%s: %s") % [name, EffectsStrip.level_text(bn)]}
	for line in book["lines"]:
		out.append(part.call(Labels.portfolio(String(line["key"])), float(line["bn"]) + float(moved.get(FinanceRows.row_id(FinanceDraft.SPENDING, String(line["key"])), 0.0)), FinanceLook.SPENDING, 0))
	out.append(part.call(Strings.t("Debt service"), float(book["service_bn"]), Color(FinanceLook.SPENDING, 0.45), 0))
	out.append(part.call(Strings.t("Other spending"), float(book["other_spending_bn"]), Color(FinanceLook.SPENDING, 0.45), 0))
	var taken := []
	for group in book["groups"]:
		var total := float(group["total"])
		for kind in (group["kinds"] as Array) + (group["folded"] as Array) + (group["not_in_force"] as Array).map(func(k) -> Dictionary: return {"id": k}):
			total += float(moved.get(FinanceRows.row_id(FinanceDraft.TAX, String(kind["id"])), 0.0))
		if total > 0.0:
			taken.append(part.call(FinanceRows.group_name(String(group["id"])), total, FinanceLook.hue(String(group["id"])), 1))
	taken.append(part.call(Strings.t("Other revenue"), float(book["other_revenue_bn"]), Color(FinanceLook.UNSET, 0.6), 1))
	var short := float(sums[0]) - float(sums[1])
	if absf(short) > 0.5:
		var named: String = Strings.t("Borrowed") if short > 0.0 else Strings.t("Left over")
		var gap := {"bn": absf(short), "gap": true, "tip": Strings.t("%s: %s") % [named, EffectsStrip.level_text(absf(short))]}
		(taken if short > 0.0 else out).append(gap)
	balance.show_parts(out, taken, [Strings.t("Spending"), Strings.t("Revenue")])
