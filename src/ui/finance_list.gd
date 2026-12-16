extends RefCounted

## The Finances list (the author's pick, 2026-12-15): spending, then revenue by family, each row a bar drawn to one money
## scale with its words on it (finance_bar.gd). It builds rows from the books and says which one is picked; the page
## answers the pick and the sheet beside the list holds the picked row's lever (finance_fixed.gd). Nothing here writes
## the draft but a drag on the picked row, through the page's own call (ctx "on_lever").
##
## ctx: draft, price, tabled {row id: delta}, open (the picked id), on_open, on_lever, span, gdp_bn, autumn, month, slipping,
## open_groups, toggle, roomy (the text is one class up), and, only where the sheet does not fit, editor and new_tax (what
## opens under a row). It adds scale {k}, rows {id: the row's parts} and heads [].

const FinanceBar = preload("res://src/ui/finance_bar.gd")
const FinanceLook = preload("res://src/ui/finance_look.gd")
const HintOnce = preload("res://src/ui/hint_once.gd")
const FinanceRows = preload("res://src/ui/finance_rows.gd")
const FinanceDraft = preload("res://src/ui/finance_draft.gd")
const FinanceUnits = preload("res://src/ui/finance_units.gd")
const FinanceRead = preload("res://src/sim/finance_read.gd")
const TaxLibrary = preload("res://src/core/tax_library.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")
const LedgerBox = preload("res://src/ui/ledger_box.gd")
const ActsOn = preload("res://src/ui/acts_on.gd")
const EffectsStrip = preload("res://src/ui/effects_strip.gd")
const Strings = preload("res://src/ui/strings.gd")
const Labels = preload("res://src/ui/labels.gd")
const Num = preload("res://src/ui/num.gd")
const DateText = preload("res://src/ui/date_text.gd")

## The picked id of a part no rate sets, and of the taxes not in force: the sheet shows its words, and no lever.
const DEBT_SERVICE := "unset:debt_service"
const OTHER_SPENDING := "unset:other_spending"
const OTHER_REVENUE := "unset:other_revenue"
const NEW_TAX := "new_tax"
## The drag's hint (hint_once.gd): seen at the first change of any rate, by any means (finances_panel.gd _on_moved).
const DRAG_HINT := "finance_drag"


static func grown(ctx: Dictionary) -> float:
	return UiTheme.text_scale() * (FinanceLook.ROOMY if bool(ctx.get("roomy", false)) else 1.0)


static func spending(box: Control, book: Dictionary, ctx: Dictionary) -> void:
	_head(box, Strings.t("Spending"), float(book["spending_bn"]), true, ctx)
	for line in book["lines"]:
		var key := String(line["key"])
		# A line with a sector slipping says so on its row: a warning inside an unpicked row is unseen.
		var shown := Labels.portfolio(key)
		var bar := _row(box, {"id": FinanceRows.row_id(FinanceDraft.SPENDING, key), "channel": FinanceDraft.SPENDING, "key": key,
			"name": Strings.t("%s (!)") % shown if (ctx.get("slipping", []) as Array).has(key) else shown, "who": "", "glyph": key,
			"hue": FinanceLook.SPENDING, "bn": float(line["bn"]), "rate": float(line["pct"]), "per_unit": float(ctx["gdp_bn"]) / 100.0}, ctx)
		# What a briefing's Go on the deficit lands on (acts_on.gd): any line's lever acts on the balance.
		ActsOn.tag(bar, ["deficit", "balance"])
	_unset(box, DEBT_SERVICE, float(book["service_bn"]), FinanceLook.SPENDING, ctx)
	_unset(box, OTHER_SPENDING, float(book["other_spending_bn"]), FinanceLook.SPENDING, ctx)


static func revenue(box: Control, book: Dictionary, ns, ctx: Dictionary) -> void:
	_gap(box, 18.0, ctx)
	var head := _head(box, Strings.t("Revenue"), float(book["revenue_bn"]), false, ctx)
	_new_tax_button(head, book, ctx)
	if ctx.has("new_tax") and String(ctx["open"]) == NEW_TAX:
		box.add_child((ctx["new_tax"] as Callable).call())
	var yields: Dictionary = FinanceRead.step_yields(ns)
	for group in book["groups"]:
		var gid := String(group["id"])
		var shown: Array = (group["kinds"] as Array).duplicate()
		var folded := []
		for kind in group["folded"]:
			(shown if (ctx["open_groups"] as Dictionary).has(gid) or _wanted(ctx, String(kind["id"])) else folded).append(kind)
		for kind in group["not_in_force"]:
			if _born(ctx, String(kind)):
				var tax: Dictionary = ns.tax_library[kind]
				shown.append({"id": kind, "rate": 0.0, "yield_bn": 0.0, "unit": String(tax["unit"]), "who": tax.get("who_pays", [])})
		for i in shown.size():
			_tax(box, ns, shown[i], gid if i == 0 else "", yields, ctx)
		if not folded.is_empty():
			_fold(box, ns, folded, gid, ctx)
		if not shown.is_empty() or not folded.is_empty():
			_gap(box, 8.0, ctx)
	_unset(box, OTHER_REVENUE, float(book["other_revenue_bn"]), FinanceLook.UNSET, ctx)


## A tax the draft or the bill at vote touches, or the picked one, is never folded away.
static func _wanted(ctx: Dictionary, kind: String) -> bool:
	var id := FinanceRows.row_id(FinanceDraft.TAX, kind)
	return String(ctx["open"]) == id or (ctx["tabled"] as Dictionary).has(id) or ctx["draft"].is_moved(FinanceDraft.TAX, kind) or ctx["draft"].is_abolished(kind)


static func _born(ctx: Dictionary, kind: String) -> bool:
	return ctx["draft"].is_created(kind) or (ctx["tabled"] as Dictionary).has(FinanceRows.row_id(FinanceDraft.TAX, kind))


static func _tax(box: Control, ns, kind: Dictionary, glyph: String, yields: Dictionary, ctx: Dictionary) -> void:
	var key := String(kind["id"])
	var tax: Dictionary = ns.tax_library[key]
	var rate := float(kind["rate"])
	var bn := float(kind["yield_bn"])
	var per_unit := bn / rate if rate > 0.0 else 0.0
	if per_unit <= 0.0 and yields.has(key):  # in force at 0 %: what one step books says what a point is worth
		per_unit = absf(float(yields[key].get("up_bn", 0.0))) / maxf(float(yields[key]["step"]), 1e-6)
	_row(box, {"id": FinanceRows.row_id(FinanceDraft.TAX, key), "channel": FinanceDraft.TAX, "key": key, "name": Strings.row_name("taxes", tax),
		"who": ", ".join((kind["who"] as Array).map(func(b) -> String: return Labels.bloc(String(b)))), "glyph": glyph,
		"hue": FinanceLook.hue(String(tax["group"])), "bn": bn, "rate": rate, "per_unit": per_unit, "unit": String(kind["unit"]),
		"decimals": TaxLibrary.step_decimals(ns, key)}, ctx)


## A part no rate on this page sets: the same row, dimmer, with no grip; picked, the sheet says what it is made of.
static func _unset(box: Control, id: String, bn: float, hue: Color, ctx: Dictionary) -> void:
	_row(box, {"id": id, "channel": "", "key": "", "name": unset_name(id), "who": "", "glyph": id.get_slice(":", 1), "hue": hue, "bn": bn, "rate": 1.0, "per_unit": bn}, ctx)


static func unset_name(id: String) -> String:
	return {DEBT_SERVICE: Strings.t("Debt service"), OTHER_SPENDING: Strings.t("Other spending"), OTHER_REVENUE: Strings.t("Other revenue")}[id]


static func unset_why(id: String) -> String:
	return {DEBT_SERVICE: Strings.t("Interest on what the state has already borrowed. It follows the debt and what lenders ask, so no bill sets it."),
		OTHER_SPENDING: Strings.t("Everything else the state pays for. No rate on this page sets it."),
		OTHER_REVENUE: Strings.t("Social contributions, local taxes and what laws in force add. No rate on this page sets it.")}[id]


static func _row(box: Control, spec: Dictionary, ctx: Dictionary) -> Control:
	var id := String(spec["id"])
	var channel := String(spec["channel"])
	var key := String(spec["key"])
	var settable := channel != ""
	var at_vote: bool = (ctx["tabled"] as Dictionary).has(id)
	var draft: FinanceDraft = ctx["draft"]
	var size := grown(ctx)
	var bar := FinanceBar.new()
	bar.name = "Lever_" + id.replace(":", "_")  # i18n: ok a node name, found by tests
	bar.set_meta("row", id)
	bar.custom_minimum_size = Vector2(0.0, roundf(FinanceLook.ROW_H * size))
	bar.scale_shared = ctx.get_or_add("scale", {"k": 1.0})
	bar.name_start = (FinanceLook.PAD + float(FinanceLook.COLUMNS["icon"])) * size
	bar.figures = FinanceLook.figures_width(settable, size)
	bar.change_from = bar.figures
	bar.change_to = bar.figures - float(FinanceLook.COLUMNS["change"]) * size
	bar.still = not settable
	bar.today_bn = float(spec["bn"])
	bar.amount_bn = bar.today_bn
	box.add_child(bar)
	if settable:
		var reach: Dictionary = (ctx["span"] as Callable).call(channel, key)
		bar.min_value = float(reach["track_lo"])
		bar.max_value = maxf(float(reach["track_hi"]), float(reach["track_lo"]) + float(reach["step"]))
		bar.pace(float(reach["step"]), float(spec["per_unit"]), float(ctx["gdp_bn"]))
		bar.setup(float(spec["per_unit"]), 1.0, draft.live(channel, key), spec["hue"])
		bar.set_block_signals(true)
		bar.value = draft.value(channel, key)
		bar.set_block_signals(false)
		bar.shown = draft.value(channel, key)
		bar.value_changed.connect(func(value: float) -> void: (ctx["on_lever"] as Callable).call(channel, key, value))
		# Let go on the grid point nearest today: no change, though today sits off the grid (pass 2 T9 on #443).
		bar.released.connect(func() -> void:
			if bar.at_today():
				(ctx["on_lever"] as Callable).call(channel, key, draft.live(channel, key)))
	else:
		bar.setup(float(spec["per_unit"]), 1.0, 1.0, spec["hue"])
		bar.shown = 1.0
	if not settable or at_vote or draft.is_abolished(key):
		bar.lock()
	bar.clicked.connect(func() -> void: (ctx["on_open"] as Callable).call(id))
	bar.picked = String(ctx["open"]) == id
	var cells := HBoxContainer.new()
	cells.add_theme_constant_override("separation", 0)
	cells.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cells.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cells.offset_left = FinanceLook.PAD * size
	cells.offset_right = -FinanceLook.PAD * size
	bar.add_child(cells)
	var icon := Control.new()
	if String(spec["glyph"]) != "":
		icon = FinanceLook.glyph(String(spec["glyph"]), spec["hue"], 17.0 * size)
	icon.custom_minimum_size.x = float(FinanceLook.COLUMNS["icon"]) * size
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if icon is TextureRect:
		icon.stretch_mode = TextureRect.STRETCH_KEEP
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cells.add_child(icon)
	_name(cells, bar, spec, size, ctx)
	var who := _cell(cells, "Who", UiTheme.CHIP_TEXT, 0.0, HORIZONTAL_ALIGNMENT_LEFT)  # i18n: ok a node name
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.text = Strings.t("At vote") if at_vote else (Strings.t("Creation") if draft.is_created(key) else String(spec["who"]))
	bar.words = [cells.get_child(1), who]
	var parts := {"bar": bar, "channel": channel, "key": key, "bn": spec["bn"], "live": spec["rate"], "spec": spec,
		"change": _cell(cells, "Change_" + id.replace(":", "_"), ControlStyle.DRAFTED, float(FinanceLook.COLUMNS["change"]) * size),  # i18n: ok a node name
		"rate": _cell(cells, "RateCell", "", float(FinanceLook.COLUMNS["rate"]) * size),  # i18n: ok a node name
		"amount": _cell(cells, "Amount", ControlStyle.STRONG, float(FinanceLook.COLUMNS["amount"]) * size)}  # i18n: ok a node name
	bar.tooltip_text = _tip(spec, at_vote)
	ctx.get_or_add("rows", {})[id] = parts
	if not at_vote and settable and ctx.has("editor") and String(ctx["open"]) == id:
		box.add_child(on_ground((ctx["editor"] as Callable).call(channel, key)))
	if not settable and ctx.has("unset") and String(ctx["open"]) == id:
		box.add_child(on_ground((ctx["unset"] as Callable).call(id)))
	return bar


## The row's name, a button with no box over the bar: it takes the keyboard where the row has no lever to take it.
static func _name(cells: Control, bar: FinanceBar, spec: Dictionary, size: float, ctx: Dictionary) -> void:
	var id := String(spec["id"])
	var name := Button.new()
	name.name = "RowName"  # i18n: ok a node name, found by tests
	name.text = String(spec["name"])  # i18n: row-ok already shown through Strings or Labels
	name.set_meta("row", id)
	name.theme_type_variation = ControlStyle.ROW_NAME_ON if bar.picked else ControlStyle.ROW_NAME
	name.alignment = HORIZONTAL_ALIGNMENT_LEFT
	name.clip_text = true
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name.custom_minimum_size.x = float(FinanceLook.COLUMNS["name"]) * size  # i18n: row-ok a column's width
	name.mouse_filter = Control.MOUSE_FILTER_IGNORE  # the pointer is the bar's: a press on the name may become a drag
	name.focus_mode = Control.FOCUS_NONE if bar.can_drag() else Control.FOCUS_ALL
	name.pressed.connect((ctx["on_open"] as Callable).bind(id))
	if bar.still:
		name.modulate.a = 0.75
	cells.add_child(name)


static func _tip(spec: Dictionary, at_vote: bool) -> String:
	if String(spec["channel"]) == "":
		return unset_why(String(spec["id"]))
	var said := String(spec["name"])  # i18n: row-ok already shown through Strings or Labels
	if String(spec["who"]) != "":
		said += "\n" + Strings.t("Paid by: %s") % String(spec["who"])
	if at_vote:
		said += "\n" + Strings.t("At vote: withdraw the bill to change it.")
	return said


static func _cell(parent: Control, node_name: String, variation: String, width: float, side := HORIZONTAL_ALIGNMENT_RIGHT) -> Label:
	var label := Label.new()
	label.name = node_name
	label.theme_type_variation = variation
	label.custom_minimum_size.x = width
	label.horizontal_alignment = side
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	parent.add_child(label)
	return label


## What opens under a row where the sheet does not fit: on a tile, the list's left edge kept.
static func on_ground(content: Control) -> Control:
	var tile := PanelKit.padded_tile()
	PanelKit.tile_body(tile).add_child(content)
	return tile


static func _gap(box: Control, px: float, ctx: Dictionary) -> void:
	var gap := Control.new()
	gap.custom_minimum_size.y = roundf(px * grown(ctx))
	box.add_child(gap)


## A section's name and total, the one place its unit is written; a draft adds what it was.
static func _head(box: Control, title: String, bn: float, is_spending: bool, ctx: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.custom_minimum_size.y = roundf(40.0 * grown(ctx))
	box.add_child(row)
	var name := _line(row, title, UiTheme.LEAD)
	var total := HBoxContainer.new()
	total.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(total)
	var was := _line(row, "", UiTheme.CAPTION)
	name.modulate.a = 0.82
	was.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ctx.get_or_add("heads", []).append({"total": total, "was": was, "bn": bn, "spending": is_spending})
	return row


static func _line(parent: Control, text: String, variation: String) -> Label:
	var label := PanelKit.plain_line(parent, text, PanelKit.Tone.PLAIN)
	label.theme_type_variation = variation
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return label


static func _new_tax_button(head: Control, book: Dictionary, ctx: Dictionary) -> void:
	var button := PanelKit.sized(Button.new())
	button.name = "NewTax"  # i18n: ok a node name, found by tests
	button.text = Strings.t("+ New tax")
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var none: bool = (book["groups"] as Array).all(func(g) -> bool: return (g["not_in_force"] as Array).all(func(kind) -> bool: return _born(ctx, String(kind))))
	button.disabled = none or not bool(ctx["autumn"])
	if none:
		button.tooltip_text = Strings.t("Every tax is already in force.")
	elif button.disabled:
		button.tooltip_text = Strings.t("A new tax can only enter the %s bill.") % DateText.month_long(int(ctx["month"]))
	button.pressed.connect((ctx["on_open"] as Callable).bind(NEW_TAX))
	head.add_child(button)


static func _fold(box: Control, ns, folded: Array, gid: String, ctx: Dictionary) -> void:
	var line := HBoxContainer.new()
	box.add_child(line)
	var size := grown(ctx)
	line.custom_minimum_size.y = roundf(24.0 * size)
	var pad := Control.new()
	pad.custom_minimum_size.x = FinanceLook.PAD * size + float(FinanceLook.COLUMNS["icon"]) * size
	line.add_theme_constant_override("separation", 0)
	line.add_child(pad)
	var button := Button.new()
	button.name = "Fold_" + gid  # i18n: ok a node name, found by tests
	button.theme_type_variation = ControlStyle.ROW_FOLD
	button.text = Strings.tn("%d smaller", "%d smaller", folded.size()) % folded.size()
	button.tooltip_text = ", ".join(folded.map(func(kind) -> String: return Strings.row_name("taxes", ns.tax_library[String(kind["id"])])))
	button.pressed.connect((ctx["toggle"] as Callable).bind(gid))
	line.add_child(button)
	var sum := 0.0
	for kind in folded:
		sum += float(kind["yield_bn"])
	var total := _line(line, amount_text(sum), UiTheme.CAPTION)
	total.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	total.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var edge := Control.new()
	edge.custom_minimum_size.x = FinanceLook.PAD * size
	line.add_child(edge)


## A row's money with no unit (the section's head says it once): whole from ten, a decimal under it, two where one
## decimal would say nothing is there.
static func amount_text(bn: float) -> String:
	var size := absf(bn)
	return Num.f(bn, 0 if size >= 9.95 or size < 0.005 else (1 if size >= 0.095 else 2))


## The pick, with nothing rebuilt.
static func mark_picked(ctx: Dictionary, id: String) -> void:
	for row in ctx.get("rows", {}):
		var bar: FinanceBar = ctx["rows"][row]["bar"]
		if is_instance_valid(bar):
			bar.picked = row == id
			(bar.find_child("RowName", true, false) as Button).theme_type_variation = ControlStyle.ROW_NAME_ON if bar.picked else ControlStyle.ROW_NAME


## The one money scale, from the width the rows were given: taken once when the page opens and kept, so no bar moves but
## the one a draft moves. A width of its own (a resize, the sheet come or gone) takes it again, and so does another set of
## rows (a tax newly in force may be the largest). The page never asks under a drag.
static func rescale(ctx: Dictionary) -> void:
	var rows := []
	var width := 0.0
	var scale: Dictionary = ctx.get("scale", {})
	for id in ctx.get("rows", {}):
		var row: Dictionary = ctx["rows"][id]
		rows.append([row["bn"], row["channel"] != ""])
		width = maxf(width, (row["bar"] as Control).size.x)
	var known: Dictionary = scale.get("rows", {})
	var same := known.size() == rows.size() and known.has_all(ctx.get("rows", {}).keys())
	if width < 1.0 or (same and is_equal_approx(width, float(scale.get("width", 0.0)))):
		return
	scale["width"] = width
	scale["rows"] = ctx["rows"]
	scale["k"] = FinanceLook.px_per_bn(rows, width, grown(ctx))
	for id in ctx.get("rows", {}):
		(ctx["rows"][id]["bar"] as Control).queue_redraw()


## How far the draft moves a row's OWN money a year: a line costs more, a tax brings more. The sheet says what it does to
## the balance.
static func moved_bn(parts: Dictionary, ctx: Dictionary, drafted: Dictionary) -> float:
	var out := 0.0
	var key := String(parts["key"])
	if String(parts["channel"]) == FinanceDraft.SPENDING:
		return (ctx["draft"].value(FinanceDraft.SPENDING, key) - ctx["draft"].live(FinanceDraft.SPENDING, key)) / 100.0 * float(ctx["gdp_bn"])
	for id in [FinanceRows.row_id(FinanceDraft.TAX, key), FinanceRows.row_id(FinanceDraft.ABOLISH, key)] + ([FinanceRows.row_id(FinanceDraft.BRACKETS, "")] if key == "income" else []):
		if drafted.has(id):
			out += float(ctx["price"].row_balance_bn(drafted[id]))
	return out


## Every figure the draft moves, in place: a rebuild would drop the row the player is dragging. Returns {row id: the bn a
## year the draft moves it}.
static func paint(ctx: Dictionary) -> Dictionary:
	var out := {}
	var draft: FinanceDraft = ctx["draft"]
	var tabled: Dictionary = ctx["tabled"]
	var drafted := {}
	for row in draft.rows():
		drafted[FinanceRows.row_id(String(row["channel"]), String(row["key"]))] = row
	var sums := {true: 0.0, false: 0.0}
	for id in ctx.get("rows", {}):
		var parts: Dictionary = ctx["rows"][id]
		var bar: FinanceBar = parts["bar"]
		if not is_instance_valid(bar):
			continue
		var channel := String(parts["channel"])
		var key := String(parts["key"])
		var moved := moved_bn(parts, ctx, drafted) if channel != "" else 0.0
		if absf(moved) > 1e-6:
			out[id] = moved
		sums[channel == FinanceDraft.SPENDING] += moved
		(parts["change"] as Label).text = signed(moved)
		# The same sum with the other sign than the sheet's for a line: this is the row's own money, not the balance.
		var own: String = Strings.t("This line: %s a year.") if channel == FinanceDraft.SPENDING else Strings.t("This tax: %s a year.")
		bar.change_tip = own % EffectsStrip.sum_text(moved) if (parts["change"] as Label).text != "" else ""
		(parts["amount"] as Label).text = amount_text(float(parts["bn"]) + moved)
		if channel == "":
			continue
		var live := float(parts["live"])
		var abolished := draft.is_abolished(key)
		var target := live + float(tabled[id]) if tabled.has(id) else (0.0 if abolished else draft.value(channel, key))
		var rate: Label = parts["rate"]
		rate.text = Strings.t("abolish") if abolished else rate_text(parts["spec"], target)
		rate.theme_type_variation = ControlStyle.DRAFTED if not is_equal_approx(target, live) else ""
		rate.tooltip_text = ""
		bar.set_block_signals(true)
		bar.value = target
		bar.set_block_signals(false)
		bar.shown = target
		bar.amount_bn = float(parts["bn"]) + moved
		# Never on a row that carries a change: it has been told.
		bar.hint = "" if HintOnce.seen(DRAG_HINT) or bar.is_moved() or out.has(id) else Strings.t("Drag to change the rate")
		bar.queue_redraw()
	for head in ctx.get("heads", []):
		var moved := float(sums[head["spending"]])
		var total: Control = head["total"]
		var text := EffectsStrip.whole_text(float(head["bn"]) + moved)
		if String(total.get_meta("shown", "")) != text:
			total.set_meta("shown", text)
			for old in total.get_children():
				old.free()
			PanelKit.figure_unit(total, text, true)
		(head["was"] as Label).text = Strings.t("was %s") % Num.f(float(head["bn"]), 0) if absf(moved) >= 0.05 else ""
	return out


static func rate_text(spec: Dictionary, rate: float) -> String:
	if String(spec["channel"]) == FinanceDraft.SPENDING:
		return Strings.t("%s%%") % LedgerBox.text(rate, 1)
	return FinanceUnits.rate(LedgerBox.text(rate, int(spec["decimals"])), String(spec["unit"]))


## The line's own change: two decimals where one would say nothing moved, nothing under five million.
static func signed(bn: float) -> String:
	return "" if absf(bn) < 0.005 else Num.fs(bn, 1 if absf(bn) >= 0.095 else 2).replace("-", "\u2212")
