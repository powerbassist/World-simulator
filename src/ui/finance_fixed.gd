extends VBoxContainer

## The Books page's FIXED SHEET (the author's pick, 2026-12-15): what the bill's rail (finance_foot.gd) becomes beside the
## list where the workspace is wide enough. One flat sheet, its groups parted by space and a hairline, never a box in a
## box: the deficit and the debt, the balance as two bars, the picked row with its lever, where things stand in two
## years; the changes and the verbs stay the rail's, under it. The list only says which row is picked, so no row moves.
##
## Where the sheet does not fit (a 1080 screen with the inbox open) it hides and the page is as it was: what a row opens
## is under that row, the books are the page's head (books_head.gd), the rail folds to its line.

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
const FinanceList = preload("res://src/ui/finance_list.gd")
const FinanceLook = preload("res://src/ui/finance_look.gd")
const FinanceBalance = preload("res://src/ui/finance_balance.gd")
const FinanceRange = preload("res://src/ui/finance_range.gd")

## Widths at text 100. The sheet takes what the list leaves over LIST_ROOM, between LEAST and MOST; it does not fit
## where the list beside the narrowest sheet would keep less than LIST_MIN.
const LEAST := 600.0
const MOST := 775.0
const LIST_ROOM := 1124.0
const LIST_MIN := 900.0
## From this width the page's text is one class up (the author on a 2K screen).
const ROOMY := 700.0
## The picture's own gaps, in a workspace this high and the text one class up; a lower one keeps the close ones. Settled
## when the sheet is fitted and never on a pick, so nothing jumps.
const AIRY_FROM := 1000.0
## A size's next class up.
const UP := {UiTheme.SIZE_MICRO: UiTheme.SIZE_SMALL, UiTheme.SIZE_SMALL: UiTheme.SIZE_BASE, UiTheme.SIZE_BASE: UiTheme.SIZE_LEAD,
	UiTheme.SIZE_LEAD: UiTheme.SIZE_FIGURE, UiTheme.SIZE_TITLE: UiTheme.SIZE_FIGURE, UiTheme.SIZE_FIGURE: UiTheme.SIZE_HERO,
	ControlStyle.SIZE_RATE: 40, ControlStyle.SIZE_DISPLAY: 52}
## [the forecast's key, the measure's id].
const MEASURES := [["proj_growth", "growth"], ["proj_unemployment", "unemployment"], ["proj_debt", "debt"]]

## The sheet's width, 0 while it does not fit or another tab than Books is shown.
var wide := 0.0
## The list's page, set by it: the sheet is Books' own, the rail's other tabs never have it.
var page: Control
## The page's list: its text is as large as the sheet's.
var list: Control
var balance := FinanceBalance.new()
var _deficit: VBoxContainer
var _debt: VBoxContainer
var _picked := VBoxContainer.new()
var _tail: Control
var _ahead_title: Label
## measure id -> {name, range, figure}.
var _ahead := {}
var _roomy_at := 0.0
var airy := false
var _figures := HBoxContainer.new()
var rows_ahead := VBoxContainer.new()


func _init() -> void:
	add_theme_constant_override("separation", 12)
	_figures.add_theme_constant_override("separation", 56)
	add_child(_figures)
	_deficit = _figure(_figures)
	_debt = _figure(_figures)
	add_child(balance)
	add_child(FinanceLook.rule())
	_picked.name = "Picked"  # i18n: ok a node name, found by tests
	_picked.add_theme_constant_override("separation", 8)
	add_child(_picked)
	rows_ahead.add_theme_constant_override("separation", 8)
	add_child(rows_ahead)
	_ahead_title = _line(rows_ahead, "", UiTheme.CAPTION)
	_ahead_title.name = "AheadTitle"  # i18n: ok a node name, found by tests
	_ahead_title.mouse_filter = Control.MOUSE_FILTER_PASS
	for measure in MEASURES:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 18)
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		rows_ahead.add_child(row)
		var name := _line(row, "", "")
		var range_mark := FinanceRange.new()
		row.add_child(range_mark)
		var figure := _line(row, "", ControlStyle.STRONG)
		figure.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_ahead[measure[1]] = {"row": row, "name": name, "range": range_mark, "figure": figure}
	_tail = FinanceLook.rule()
	add_child(_tail)
	hide()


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


func on() -> bool:
	return wide > 0.0


## The text is one class up: the list grows its rows with it.
func roomy() -> bool:
	return _roomy_at > 0.0


## The sheet's width in a workspace `body` wide, 0 where it does not fit beside the list. Read from the workspace, never
## from the page, whose own width follows the answer.
static func width_in(body: float) -> float:
	var scale := UiTheme.text_scale()
	if body - UiTheme.GAP_PANE - LEAST * scale < LIST_MIN * scale:
		return 0.0
	return clampf(body - UiTheme.GAP_PANE - LIST_ROOM * scale, LEAST * scale, MOST * scale)


## Asked each time the rail is placed: the sheet in a workspace `body` wide. `dressed` are the parts whose text follows
## the width, with the list. True when the arrangement or the width changed.
func fit(body: Vector2, dressed: Array) -> bool:
	var want := width_in(body.x) if page != null and page.is_visible_in_tree() else 0.0
	var changed := not is_equal_approx(want, wide)
	wide = want
	visible = on()
	var roomy_at := UiTheme.text_scale() if wide >= ROOMY * UiTheme.text_scale() else 0.0
	if not is_equal_approx(roomy_at, _roomy_at):
		_roomy_at = roomy_at
		var up: Theme = one_class_up() if roomy_at > 0.0 else null
		for part: Control in dressed + ([list] if list != null else []):
			part.theme = up
		changed = true
	var now_airy := roomy() and body.y >= AIRY_FROM * UiTheme.text_scale()
	if changed or now_airy != airy:
		airy = now_airy
		add_theme_constant_override("separation", 22 if airy else (18 if roomy() else 12))
		_picked.add_theme_constant_override("separation", 22 if airy else (14 if roomy() else 8))
		_figures.add_theme_constant_override("separation", 64 if airy else 56)
		rows_ahead.add_theme_constant_override("separation", 14 if airy else 8)
		balance.gap = 6.0 if airy else 2.0
		changed = true
	return changed


## The books and the two years: today's, and with the draft. `moved` is {row id: the bn a year the draft moves it}.
func refresh(ns, book: Dictionary, changes: int, priced: Dictionary, forecast: Forecast, note: String, births: int, moved: Dictionary) -> void:
	var now := float(book["deficit_bn"])
	var after := float(priced.get("deficit_after_bn", now))
	var share := absf(float(priced.get("deficit_after_pct", book["deficit_pct"])))
	var under: String = Strings.t("%s of GDP") % (Strings.t("%s%%") % Num.f(share, 1))
	if Num.f(after, 0) != Num.f(now, 0):
		under = Strings.t("was %s") % Num.f(absf(now), 0) + " · " + under
	_write(_deficit, Strings.t("Surplus, a year") if after < 0.0 else Strings.t("Deficit, a year"), EffectsStrip.whole_text(after), under)
	# The place of the longest line a draft writes there, so the debt beside it never steps aside for one.
	var under_label := _deficit.get_child(2) as Label
	_deficit.custom_minimum_size.x = under_label.get_theme_font("font").get_string_size(Strings.t("was %s") % Num.f(absf(now), 0) + " · " + \
		Strings.t("%s of GDP") % (Strings.t("%s%%") % Num.f(share, 1)), HORIZONTAL_ALIGNMENT_LEFT, -1, under_label.get_theme_font_size("font_size")).x
	_write(_debt, Strings.t("Debt"), Strings.t("%s of GDP") % (Strings.t("%s%%") % Num.f(float(book["debt_pct"]), 0)), "")
	_bars(book, moved)
	_tail.visible = changes > 0
	var known := births == 0 or births < changes
	if note != "":
		_ahead_title.text = note
	elif changes == 0 or not known:
		_ahead_title.text = Strings.t("In 2 years, if nothing changes")
	else:
		_ahead_title.text = Strings.tn("In 2 years, with your change", "In 2 years, with your %d changes", changes).replace("%d", str(changes))
	_ahead_title.tooltip_text = Strings.t("A new tax is not in this forecast.") if births > 0 else ""
	var rows: Dictionary = forecast.rows(ns)
	var bounds: Dictionary = forecast.bounds(ns)
	var effect: Dictionary = forecast.effect() if changes > 0 and known else {}
	var widest := [0.0, 0.0]
	for measure in MEASURES:
		var parts: Dictionary = _ahead[measure[1]]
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
	for id in _ahead:
		(_ahead[id]["name"] as Control).custom_minimum_size.x = widest[0]  # i18n: row-ok the sheet's own label
		(_ahead[id]["figure"] as Control).custom_minimum_size.x = widest[1]


## What the changes do to a measure against no change, on its hover.
func _difference(id: String, effect: Dictionary) -> String:
	if effect.is_empty():
		return ""
	var value := float(effect[id])
	var said: String = Strings.t("no visible effect") if absf(value) < 0.05 else Strings.t("%s pp") % Num.fs(value, 1) + " " + \
		{"growth": Strings.t("in year 1"), "unemployment": Strings.t("at most"), "debt": Strings.t("in 2 years")}[id]
	return "\n" + Strings.t("Against no change: %s") % said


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


## Shows the picked row, its glyph and name over what it holds; returns the place its rate goes, at the head's right.
func show_picked(glyph: String, hue: Color, name: String, content: Control) -> void:
	clear()
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	if glyph != "":
		head.add_child(FinanceLook.glyph(glyph, hue, 24.0 * UiTheme.text_scale()))
	var said := _line(head, name, UiTheme.FIGURE)
	said.name = "PickedName"  # i18n: ok a node name, found by tests
	said.autowrap_mode = TextServer.AUTOWRAP_WORD
	said.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	said.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var shown := VBoxContainer.new()
	shown.add_theme_constant_override("separation", 14 if roomy() else 8)
	_picked.add_child(shown)
	shown.add_child(head)
	if content.has_method("take_head"):
		content.take_head(head)
	shown.add_child(content)
	_picked.add_child(FinanceLook.rule())


func clear() -> void:
	for child in _picked.get_children():
		_picked.remove_child(child)
		child.queue_free()


## The theme's type scale one class up and nothing else in it: colours, faces and boxes are still read from the theme
## above, and a size from here first. A pure rule of the width, so no panel sets a size of its own.
static func one_class_up() -> Theme:
	var base := UiTheme.build()
	var out := Theme.new()
	var classes := {}
	for size in UP:
		classes[roundi(size * UiTheme.text_scale())] = roundi(UP[size] * UiTheme.text_scale())
	for type in base.get_font_size_type_list():
		for item in base.get_font_size_list(type):
			var px := base.get_font_size(item, type)
			out.set_font_size(item, type, int(classes.get(px, px)))
	# The plain controls carry no size of their own (the theme's default): named here, since a default would answer for
	# every variation too.
	var plain := {"Label": ["font_size"], "Button": ["font_size"], "LinkButton": ["font_size"], "LineEdit": ["font_size"],  # i18n: ok class names
		"OptionButton": ["font_size"], "RichTextLabel": ["normal_font_size", "bold_font_size"]}  # i18n: ok class names
	for type in plain:
		for item in plain[type]:
			if not base.get_font_size_list(type).has(item):
				out.set_font_size(item, type, int(classes[roundi(UiTheme.SIZE_BASE * UiTheme.text_scale())]))
	for type in base.get_type_list():
		if base.get_type_variation_base(type) != &"":
			out.set_type_variation(type, base.get_type_variation_base(type))
	return out
