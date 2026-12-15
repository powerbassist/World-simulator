extends RefCounted

## The rows beside the Finances page's stacks (finances_panel.gd) -- the controls of direction A, and
## the only place a name or a figure is written: the stacks carry neither. Revenue rows by base, a
## group's header with its total and its kinds under it, the small kinds folded into one line, the
## kinds not in force named once with the month they can be created; spending rows by line, then what
## no row here sets (a muted swatch, a bar with no handle, and the reason on its hover).

const PanelKit = preload("res://src/ui/panel_kit.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const ChartStyle = preload("res://src/ui/chart_style.gd")
const Strings = preload("res://src/ui/strings.gd")
const Labels = preload("res://src/ui/labels.gd")
const Num = preload("res://src/ui/num.gd")
const DateText = preload("res://src/ui/date_text.gd")
const LedgerBox = preload("res://src/ui/ledger_box.gd")
const ActsOn = preload("res://src/ui/acts_on.gd")
const FinanceOfWhich = preload("res://src/ui/finance_of_which.gd")
const TaxLibrary = preload("res://src/core/tax_library.gd")
const TaxesLoader = preload("res://src/core/loaders/taxes_loader.gd")
const EK = preload("res://src/sim/economy_constants.gd")
const FinanceDraft = preload("res://src/ui/finance_draft.gd")
const FinanceLever = preload("res://src/ui/finance_lever.gd")
const EffectsStrip = preload("res://src/ui/effects_strip.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")
const FinanceUnits = preload("res://src/ui/finance_units.gd")

## A part nobody sets here: the muted neutral of the page's two stacks, and a darker one for the
## debt service so that the two are told apart by more than their place.
const MUTED := Color("#56616A")
const SERVICE := Color("#3B444B")

const GROUP_NAME := {
	"consumption": "Consumption", "income": "Income", "companies_finance": "Companies and finance",  # i18n: msgid
	"wealth_property": "Wealth and property", "energy_environment": "Energy and environment",  # i18n: msgid
}
const NAME_WIDTH := 215.0
## A tax row's indent under its group (its gap is the swatch's and this): a line's name and a bar header's take it too, so
## the cells left of every bar add up the same and the bars share one x and one length (pass 2 T5 on #443).
const INDENT := 8.0
## The caption between a row's name and its figure: the same floor on every row with a bar, or the bars part on a narrow
## page (pass 1 on the #443 fix round).
const CAPTION_MIN := 120.0
## The borderless toggle's own left padding (UiTheme._button_box): a locked name starts its text where an open one does.
const NAME_INSET := 12
## A spending line's figure ("from 11.0 to 12.5 %"): the name button takes the rest, never this. The unit is the
## column's heading (% of GDP), so the figure stays short enough for the pane at the former 130 % text size.
const PCT_WIDTH := 124.0
const FIGURE_WIDTH := 64.0
## G3 S4 (Books in C): the row's balance a year while the draft moves it, and the bar's least width.
const BALANCE_WIDTH := 76.0
const BAR_MIN := 160.0  # room for the scale's three figures, the end one with its unit
## The DRAG head's second line, left blank under its name for the money scale's figures.
const SCALE_LINE := "\n "
const SWATCH := 10.0


## The colour of a group follows the group (its slot in the loader's closed list), never its rank.
## (G3 S4, gate T2 on #443: the palette skips the hue nearest the played nation's accent, ChartStyle.series_for.)
static func group_color(group_id: String) -> Color:
	var series := ChartStyle.series_for(UiTheme.accent())
	return series[maxi(TaxesLoader.GROUPS.find(group_id), 0) % series.size()]


static func line_color(key: String) -> Color:
	var series := ChartStyle.series_for(UiTheme.accent())
	return series[maxi(EK.SPENDING_KEYS.find(key), 0) % series.size()]


static func group_name(group_id: String) -> String:
	return Strings.t(String(GROUP_NAME.get(group_id, group_id)))


static func bn_text(value: float) -> String:
	return EffectsStrip.level_text(value)


## The revenue column: every group (largest first) with its kinds, then what no row sets.
static func revenue(box: Control, book: Dictionary, state, loader, open_groups: Dictionary, toggle: Callable, ctx: Dictionary) -> void:
	var ns = state.player()
	columns(box, Strings.t("Revenue · %s") % bn_text(float(book["revenue_bn"])), Strings.t("Who pays"), false, ctx)
	for group in book["groups"]:
		var gid := String(group["id"])
		_header(box, group_color(gid), group_name(gid), bn_text(float(group["total"])))
		for kind in group["kinds"]:
			_kind_with_editor(box, ns, kind, ctx)
		var folded: Array = group["folded"]
		if not folded.is_empty():
			if open_groups.has(gid):
				for kind in folded:
					_kind_with_editor(box, ns, kind, ctx)
			else:
				box.add_child(_fold_button(folded, toggle.bind(gid)))
		var absent: Array = group["not_in_force"]
		if not absent.is_empty() and bool(ctx.get("autumn", false)):
			# The autumn bill may put a kind in force: each is a row with its verb (a kind already in the draft is an
			# ordinary kind row with its editor, and one at vote is locked as every row at vote is).
			for kind in absent:
				_birth_row(box, ns, String(kind), ctx)
		elif not absent.is_empty():
			var names := ", ".join(absent.map(func(k) -> String: return Strings.row_name("taxes", ns.tax_library[k])))
			var month := int(loader.nations[ns.id].finance_autumn_month)
			var line := PanelKit.plain_line(box, Strings.t("Not in force, creatable in %s: %s") % [DateText.month_long(month), names], PanelKit.Tone.DIM)
			line.autowrap_mode = TextServer.AUTOWRAP_WORD
	_header(box, MUTED, Strings.t("Other revenue"), bn_text(float(book["other_revenue_bn"])), _other_revenue_tip(ctx), float(book["other_revenue_bn"]), ctx)
	FinanceOfWhich.build(box, book["of_which"]["revenue"], "other_revenue", ctx)


## The spending column: the five lines, then the debt service and what no line sets.
static func spending(box: Control, book: Dictionary, ctx: Dictionary) -> void:
	# The column names are said once, over spending; a spending row's "for" is the open row's (its blocs cost a read).
	columns(box, Strings.t("Spending · %s") % bn_text(float(book["spending_bn"])), "", true, ctx)
	for line in book["lines"]:
		var row := _row()
		row.add_child(_swatch(line_color(String(line["key"]))))
		var id := row_id(FinanceDraft.SPENDING, String(line["key"]))
		# A line with a sector slipping says so while closed: a warning on a closed row is unseen (the Budget's mark).
		var shown := Labels.portfolio(String(line["key"]))
		var name := _name_cell(row, Strings.t("%s (!)") % shown if (ctx.get("slipping", []) as Array).has(String(line["key"])) else shown, id, NAME_WIDTH + INDENT / UiTheme.text_scale(), ctx)
		# What a briefing's Go on the deficit lands on (acts_on.gd): any line's slider acts on the balance.
		ActsOn.tag(name, ["deficit", "balance"])
		_cell(row, "", UiTheme.CAPTION, CAPTION_MIN, "who").size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pct := _cell(row, "", UiTheme.CAPTION, PCT_WIDTH)
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		(ctx["cells"] as Dictionary)[id] = [pct, FinanceDraft.SPENDING, String(line["key"]), float(line["pct"])]
		_money_cells(row, id, FinanceDraft.SPENDING, String(line["key"]), float(line["bn"]), float(line["pct"]), line_color(String(line["key"])), ctx)
		box.add_child(row)
		_editor_under(box, id, FinanceDraft.SPENDING, String(line["key"]), ctx)
	_header(box, SERVICE, Strings.t("Debt service"), bn_text(float(book["service_bn"])),
		Strings.t("Interest on the debt: it follows the debt and the rates the markets ask."), float(book["service_bn"]), ctx)
	_header(box, MUTED, Strings.t("Other spending"), bn_text(float(book["other_spending_bn"])),
		Strings.t("Everything the state spends that none of the five lines sets. The parts that are not zero are listed under it (the Union, deployments, subsidies and the like); the rest of the authored figure is not split."), float(book["other_spending_bn"]), ctx)
	FinanceOfWhich.build(box, book["of_which"]["spending"], "other_spending", ctx)


static func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.custom_minimum_size.y = 26.0 * UiTheme.text_scale()
	return row


static func _swatch(color: Color) -> Control:
	var swatch := ColorRect.new()
	swatch.color = color
	swatch.custom_minimum_size = Vector2(SWATCH, SWATCH)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return swatch


static func _cell(parent: Control, text: String, variation: String, width: float, slot := "") -> Label:
	var label := Label.new()
	label.set_meta("slot", slot)  # what finance_columns.gd dresses by arrangement
	label.text = text
	label.theme_type_variation = variation
	label.custom_minimum_size.x = width * UiTheme.text_scale()
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	parent.add_child(label)
	return label


## A group's header (or a part's): swatch, name, the total.
static func _header(box: Control, color: Color, name: String, total: String, tip := "", bar_bn := -1.0, ctx := {}) -> void:
	var row := _row()
	row.add_theme_constant_override("separation", 8)
	if color.a > 0.0:
		row.add_child(_swatch(color))
	else:
		var gap := Control.new()
		gap.custom_minimum_size.x = SWATCH
		row.add_child(gap)
	# A header with a bar lays its cells out as a line's (swatch, name, who, figure column, bar): the bars share one x and
	# one length, so the same billions draw the same pixels (pass 2 T5 on #443).
	var label := _cell(row, name, UiTheme.HEADING, NAME_WIDTH + INDENT / UiTheme.text_scale() if bar_bn >= 0.0 else 0.0)
	# A header's name is what the column is read by: it keeps its own width, never "Other spend..." (QA's T1 on #366,
	# once the scroll bar's gap took 8 px at the former 130 % text size).
	label.clip_text = false
	label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	if bar_bn < 0.0:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		_cell(row, "", UiTheme.CAPTION, CAPTION_MIN, "who").size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# A part no rate here sets is drawn on the table's money scale too, a bar with no handle.
		_cell(row, "", "", PCT_WIDTH, "pct")
		var bar := FinanceLever.new()
		bar.custom_minimum_size.x = BAR_MIN * UiTheme.text_scale()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(bar)
		bar.setup(1.0, float(ctx.get("scale_bn", bar_bn)), bar_bn, color)
		bar.step = 0.0
		bar.max_value = maxf(bar_bn, 1.0)
		bar.value = bar_bn
		bar.lock()
	var figure := _cell(row, total, "", FIGURE_WIDTH)
	figure.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_cell(row, "", "", BALANCE_WIDTH)  # every total under "A year", the balance column kept clear
	if tip != "":
		row.tooltip_text = tip
		row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_theme_constant_override("separation", 8)
	var spaced := MarginContainer.new()
	spaced.add_theme_constant_override("margin_top", 8)
	spaced.add_child(row)
	box.add_child(spaced)


static func _kind_row(ns, kind: Dictionary, ctx: Dictionary) -> Control:
	var row := _row()
	var gap := Control.new()
	gap.custom_minimum_size.x = SWATCH + INDENT
	row.add_child(gap)
	var tax: Dictionary = ns.tax_library[String(kind["id"])]
	var who := ", ".join((kind["who"] as Array).map(func(b) -> String: return Labels.bloc(String(b))))
	# The name takes what it needs (a kind's name is the longest thing on the row); who pays fills the
	# rest as a caption while there is room, and is always the row's hover too: at the largest size the caption is cut.
	var id := row_id(FinanceDraft.TAX, String(kind["id"]))
	var name := _name_cell(row, Strings.row_name("taxes", tax), id, NAME_WIDTH, ctx)
	var at_vote: bool = (ctx["tabled"] as Dictionary).has(id)
	if not at_vote:
		name.tooltip_text = name.text  # at vote the hover says why the row does not open (pass 2 T3 on #447)
	var tag := who
	if at_vote:
		tag = Strings.t("At vote")
	elif (ctx["draft"] as FinanceDraft).is_created(String(kind["id"])):
		tag = Strings.t("Creation")
	var caption := _cell(row, tag, UiTheme.CAPTION, CAPTION_MIN, "who")
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Who pays is the caption's text unless the row is at vote or created: the hover always says it, so a
	# caption cut to an ellipsis can still be read.
	if tag == who:
		caption.set_meta("who_pays", true)
	row.tooltip_text = Strings.t("Paid by: %s") % who
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var rate := _cell(row, "", UiTheme.CAPTION, PCT_WIDTH)
	(ctx["cells"] as Dictionary)[id] = [rate, FinanceDraft.TAX, String(kind["id"]), float(kind["rate"]), int(kind["decimals"]), String(kind["unit"])]
	_money_cells(row, id, FinanceDraft.TAX, String(kind["id"]), float(kind["yield_bn"]), float(kind["rate"]), group_color(String(tax.get("group", ""))), ctx)
	return row


## The open row's editor on a tile under its row (gate T3 on #443), the table's left edge kept.
static func _on_ground(editor: Control) -> Control:
	var tile := PanelKit.padded_tile()
	PanelKit.tile_body(tile).add_child(editor)
	return tile


## A section's head: its title and total, then the table's column names over the cells they name.
static func columns(box: Control, title: String, who: String, named: bool, ctx: Dictionary) -> void:
	var row := _row()
	var gap := Control.new()
	gap.custom_minimum_size.x = SWATCH
	row.add_child(gap)
	_cell(row, title.to_upper(), UiTheme.MICRO, NAME_WIDTH + INDENT / UiTheme.text_scale()).clip_text = false
	_cell(row, who.to_upper(), UiTheme.MICRO, CAPTION_MIN, "who").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Spending's figures are shares, so its head says of what; Revenue's "Rate" is finance_columns.gd's.
	_cell(row, Strings.t("% of GDP").to_upper().trim_prefix("\u00a0") if named else "", UiTheme.MICRO, PCT_WIDTH, "rate")
	# Two lines: the column's name, and under it the money scale every bar of the table is drawn to.
	var head := Strings.t("Drag").to_upper() + SCALE_LINE if named else ""
	var bar := _cell(row, head, UiTheme.MICRO, BAR_MIN, "drag")
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scale := float(ctx.get("scale_bn", 1.0))
	var mid := Num.f(scale * 0.5, 0 if scale >= 20.0 else 1) if scale >= 0.2 else bn_text(scale * 0.5)  # under it, "0.0" of a bn
	FinanceLever.axis(bar, ["0", mid, bn_text(scale)])
	_cell(row, Strings.t("A year").to_upper() if named else "", UiTheme.MICRO, FIGURE_WIDTH, "year").horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_cell(row, Strings.t("Balance").to_upper() if named else "", UiTheme.MICRO, BALANCE_WIDTH, "balance").horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for cell in row.get_children():
		cell.size_flags_vertical = Control.SIZE_SHRINK_BEGIN  # level with the first line of the DRAG head
	var spaced := MarginContainer.new()
	spaced.add_theme_constant_override("margin_top", 10)
	spaced.add_child(row)
	box.add_child(spaced)


## A row's lever (its bar on the table's money scale), its money a year today and its balance while the draft moves it.
## `today_bn` is the row's money a year at `rate` today, which gives the bar its money per point.
static func _money_cells(row: Control, id: String, channel: String, key: String, today_bn: float, rate: float, color: Color, ctx: Dictionary) -> void:
	var lever := FinanceLever.new()
	lever.name = "Lever_" + id.replace(":", "_")  # i18n: ok a node name, found by tests
	lever.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lever.custom_minimum_size.x = BAR_MIN * UiTheme.text_scale()
	row.add_child(lever)
	var draft: FinanceDraft = ctx["draft"]
	var reach: Dictionary = (ctx["span"] as Callable).call(channel, key) if ctx.has("span") else {"track_lo": 0.0, "track_hi": maxf(rate * 2.0, 1.0), "step": 0.1}
	lever.min_value = float(reach["track_lo"])
	lever.max_value = maxf(float(reach["track_hi"]), float(reach["track_lo"]) + float(reach["step"]))
	var per_unit := today_bn / rate if rate > 0.0 else 0.0
	lever.pace(float(reach["step"]), per_unit, float(ctx.get("gdp_bn", INF)))
	lever.setup(per_unit, float(ctx.get("scale_bn", maxf(today_bn, 1.0))), draft.live(channel, key), color)
	lever.set_block_signals(true)
	lever.value = draft.value(channel, key)
	lever.set_block_signals(false)
	lever.shown = draft.value(channel, key)
	if (ctx["tabled"] as Dictionary).has(id) or (channel == FinanceDraft.TAX and draft.is_abolished(key)):
		lever.lock()
	elif ctx.has("on_lever"):
		lever.value_changed.connect(func(value: float) -> void: (ctx["on_lever"] as Callable).call(channel, key, value))
		# Let go on the grid point nearest today: no change, though today sits off the grid (pass 2 T9 on #443).
		lever.released.connect(func() -> void:
			if lever.at_today():
				(ctx["on_lever"] as Callable).call(channel, key, draft.live(channel, key)))
	if ctx.has("on_open"):
		# A click on the bar opens its row, never shuts it (on_open toggles): the box is under it (Design on #507).
		lever.clicked.connect(func() -> void:
			if String(ctx["open"]) != id:
				(ctx["on_open"] as Callable).call(id))
	if lever.can_drag():  # a locked bar opens nothing
		lever.tooltip_text = Strings.t("Drag left or right for small steps; click to open the exact figure.")
	_cell(row, bn_text(today_bn), "", FIGURE_WIDTH).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var balance := _cell(row, "", "", BALANCE_WIDTH)
	balance.name = "Balance_" + id.replace(":", "_")  # i18n: ok a node name, found by tests
	balance.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ctx.get_or_add("levers", {})[id] = [lever, channel, key]
	ctx.get_or_add("balances", {})[id] = [balance, channel, key]


static func _fold_button(folded: Array, on_press: Callable) -> Control:
	var button := Button.new()
	button.theme_type_variation = UiTheme.GHOST
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var sum := 0.0
	for kind in folded:
		sum += float(kind["yield_bn"])
	button.text = Strings.tn("%d other kind, %s", "%d other kinds, %s", folded.size()) % [folded.size(), bn_text(sum)] + "  ▸"  # i18n: ok a glyph
	button.pressed.connect(on_press)
	var gap := MarginContainer.new()
	gap.add_theme_constant_override("margin_left", int(SWATCH + 8.0))
	gap.add_child(button)
	return gap


## The identity of an editable row: its channel and key, the one string the page, the goal panel's Go and the
## tests name a row by.
static func row_id(channel: String, key: String) -> String:
	return "%s:%s" % [channel, key]


## A kind not in force, in the autumn: its name and the verb that puts it in force. In the draft already, or at vote, it is
## a kind row like any other (no rate yet, no yield).
static func _birth_row(box: Control, ns, kind: String, ctx: Dictionary) -> void:
	var id := row_id(FinanceDraft.TAX, kind)
	var tax: Dictionary = ns.tax_library[kind]
	if (ctx["draft"] as FinanceDraft).is_created(kind) or (ctx["tabled"] as Dictionary).has(id):
		_kind_with_editor(box, ns, {"id": kind, "rate": 0.0, "yield_bn": 0.0, "unit": String(tax["unit"]), "who": tax.get("who_pays", []),
			"decimals": TaxLibrary.step_decimals(ns, kind)}, ctx)
		return
	var row := _row()
	var gap := Control.new()
	gap.custom_minimum_size.x = SWATCH + INDENT
	row.add_child(gap)
	var name := _cell(row, Strings.row_name("taxes", tax), UiTheme.CAPTION, NAME_WIDTH)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.tooltip_text = Strings.row_summary("taxes", tax)
	var put := PanelKit.sized(Button.new())
	put.name = "PutInForce_" + kind  # i18n: ok a node name, found by tests
	put.text = Strings.t("Put in force")
	put.flat = true
	put.pressed.connect((ctx["on_create"] as Callable).bind(kind))
	row.add_child(put)
	box.add_child(row)


## A row with its editor under it while it is the open one.
static func _kind_with_editor(box: Control, ns, kind: Dictionary, ctx: Dictionary) -> void:
	box.add_child(_kind_row(ns, kind, ctx))
	var id := row_id(FinanceDraft.TAX, String(kind["id"]))
	_editor_under(box, id, FinanceDraft.TAX, String(kind["id"]), ctx)


## The open row's editor under it: only where the fixed sheet does not fit beside the list (`ctx` carries no "editor"
## where it does: the sheet holds it, and no row ever moves).
static func _editor_under(box: Control, id: String, channel: String, key: String, ctx: Dictionary) -> void:
	if ctx.has("editor") and String(ctx["open"]) == id and not (ctx["tabled"] as Dictionary).has(id):
		box.add_child(_on_ground((ctx["editor"] as Callable).call(channel, key)))


## The list's half of the pick, with nothing rebuilt: the picked row's name is held down, every other up. The page says
## which is picked; a row says it was pressed (ctx "on_open").
static func mark_picked(box: Control, id: String) -> void:
	for name in box.find_children("RowName", "Button", true, false):  # i18n: ok a node name
		(name as Button).set_pressed_no_signal(String(name.get_meta("row", "")) == id)


## A row's name: the button that opens its editor, or a plain name while the row is at vote (a tabled
## row is locked until the bill is withdrawn, as in the picture).
static func _name_cell(row: Control, text: String, id: String, width: float, ctx: Dictionary) -> Control:
	# A name in a list keeps TEXT at one edge, open or at vote (gate-443 T11): the caption and the locked bar say the state.
	if (ctx["tabled"] as Dictionary).has(id):
		var inset := MarginContainer.new()
		inset.add_theme_constant_override("margin_left", NAME_INSET)
		inset.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(inset)
		var locked := _cell(inset, text, "", width - NAME_INSET / UiTheme.text_scale())
		locked.name = "RowName"  # i18n: ok a node name, found by tests
		locked.tooltip_text = Strings.t("At vote: withdraw the bill to change it.")
		locked.mouse_filter = Control.MOUSE_FILTER_PASS  # a Label ignores the pointer: its hover would never show
		return locked
	var button := Button.new()
	button.name = "RowName"  # i18n: ok a node name, found by tests
	button.text = text
	button.theme_type_variation = UiTheme.PICKED_ROW
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.toggle_mode = true
	button.button_pressed = String(ctx["open"]) == id
	button.set_meta("row", id)
	button.custom_minimum_size.x = width * UiTheme.text_scale()
	button.clip_text = true
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.pressed.connect((ctx["on_open"] as Callable).bind(id))
	row.add_child(button)
	return button


## Every moved row's figure, in place: "20 -> 22 %" while the draft moves it or a tabled bill will, the
## register's figure otherwise. Written on the cells the rows kept, never by rebuilding them (a rebuild
## would drop the slider the player is holding).
static func paint_rates(ctx: Dictionary) -> void:
	var draft = ctx["draft"]
	var tabled: Dictionary = ctx["tabled"]
	for id in ctx["cells"]:
		var cell: Array = ctx["cells"][id]
		var label: Label = cell[0]
		if not is_instance_valid(label):
			continue
		var channel := String(cell[1])
		var key := String(cell[2])
		var live := float(cell[3])
		var target := live
		if tabled.has(id):
			target = live + float(tabled[id])
		elif draft.is_moved(channel, key):
			target = draft.value(channel, key)
		var spending := channel == FinanceDraft.SPENDING
		var places := 1 if spending else int(cell[4])
		var was := LedgerBox.text(live, places)
		var code := "" if spending else String(cell[5])
		if channel == FinanceDraft.TAX and draft.is_abolished(key):
			label.text = Strings.t("abolish")
		# A birth at vote is a kind not in force; one in force at 0 % (the wealth tax) raised is a rate row (retro item 11).
		elif channel == FinanceDraft.TAX and (draft.is_created(key) or (tabled.has(id) and not draft.in_force(key))):
			label.text = Strings.t("new, at %s") % FinanceUnits.rate(LedgerBox.text(target, places), code)
		elif target == live:
			label.text = Strings.t("%s%%") % Num.f(live, 1) if spending else FinanceUnits.rate(was, code)
		elif spending:
			label.text = Strings.t("from %s to %s%%") % [was, LedgerBox.text(target, places)]
		else:
			label.text = FinanceUnits.moving(was, LedgerBox.text(target, places), code)
	_paint_levers(ctx)


## The bars' dots and the balances, in place: a drag repaints, never rebuilds (QA's B1 on #363).
static func _paint_levers(ctx: Dictionary) -> void:
	var draft = ctx["draft"]
	var tabled: Dictionary = ctx["tabled"]
	for id in ctx.get("levers", {}):
		var cell: Array = ctx["levers"][id]
		var lever: FinanceLever = cell[0]
		if not is_instance_valid(lever):
			continue
		lever.set_block_signals(true)
		lever.value = draft.live(cell[1], cell[2]) + float(tabled[id]) if tabled.has(id) else draft.value(cell[1], cell[2])
		lever.set_block_signals(false)
		lever.shown = draft.live(cell[1], cell[2]) + float(tabled[id]) if tabled.has(id) else draft.value(cell[1], cell[2])
		lever.queue_redraw()
	var price = ctx.get("price", null)
	# The draft's own rows (a kind put in force carries its birth flag, priced as a bill of its one row).
	var drafted := {}
	for row in draft.rows():
		drafted[row_id(String(row["channel"]), String(row["key"]))] = row
	for id in ctx.get("balances", {}):
		var cell: Array = ctx["balances"][id]
		var label: Label = cell[0]
		if not is_instance_valid(label):
			continue
		var moved: bool = drafted.has(id) and price != null
		var gain: float = price.row_balance_bn(drafted[id]) if moved else 0.0
		label.text = EffectsStrip.sum_text(gain) if moved else ""
		label.theme_type_variation = ControlStyle.STRONG if moved else ""


## What the unset revenue holds, as the model keeps it (FinanceRead.other_parts): the part set when the game
## begins so that revenue equals the nation's real figure, and what the laws in force add.
static func _other_revenue_tip(ctx: Dictionary) -> String:
	var parts: Array = ctx["parts"]["revenue"]
	return Strings.t("%s of it is revenue no rate here sets (social contributions, local taxes), and %s is what laws in force add. Tariffs and dividends are listed under it when there are any; the rest is not split.") % [
		bn_text(float(parts[0]["bn"])), bn_text(float(parts[1]["bn"]))]


## A drafted change's name (finance_draft.gd's rows()): a line, a tax, a kind put in force or abolished, the brackets.
## The bill's sheet and the Books page's tray both say it.
static func change_label(ns, row: Dictionary) -> String:
	var key := String(row["key"])
	match String(row["channel"]):
		FinanceDraft.SPENDING:
			return Labels.portfolio(key)
		FinanceDraft.TAX:
			var tax := Strings.row_name("taxes", ns.tax_library[key])
			return Strings.t("Creation of %s") % tax if bool(row.get("birth", false)) else tax
		FinanceDraft.ABOLISH:
			return Strings.t("Abolition of %s") % Strings.row_name("taxes", ns.tax_library[key])
	return Strings.t("Income brackets")


## "11 → 12.5 % of GDP": the change's value today and in the draft, in its row's own unit and decimals.
static func change_figures(ns, row: Dictionary) -> String:
	var key := String(row["key"])
	var places := 1
	var code := ""
	match String(row["channel"]):
		FinanceDraft.TAX, FinanceDraft.ABOLISH:
			places = TaxLibrary.step_decimals(ns, key)
			code = String(ns.tax_library[key]["unit"])
		FinanceDraft.BRACKETS:
			places = 2
	var was := LedgerBox.text(float(row["live"]), places)
	var to := LedgerBox.text(float(row["draft"]), places)
	if String(row["channel"]) == FinanceDraft.SPENDING:
		return "%s → %s%s" % [was, to, Strings.t("% of GDP")]
	return FinanceUnits.arrow(was, to, code)
