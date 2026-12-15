extends HFlowContainer

## The Books page's head (the author's pick A, 2026-12-04). Left, THE BOOKS: the deficit and the debt as they stand;
## a draft adds the deficit's share after it. Right, one tile a measure: where it stands in two years if nothing
## changes, and once a change is drafted what the changes do against that, month by month. Every tile is built once
## and only its words change, so the head keeps one height and the rows under it never jump (QA's B1 on #363).
## Reads what it is handed; the panel (finances_panel.gd) owns the draft, the price and the forecast.

const PanelKit = preload("res://src/ui/panel_kit.gd")
const ChartKit = preload("res://src/ui/chart_kit.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const Forecast = preload("res://src/ui/budget_forecast.gd")
const EffectsStrip = preload("res://src/ui/effects_strip.gd")
const ChartMonths = preload("res://src/ui/chart_months.gd")
const Strings = preload("res://src/ui/strings.gd")
const Num = preload("res://src/ui/num.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")

## A measure: the forecast's key, what the effect calls it, whether rising is good, and the widest range it shows
## (value, decimals).
const MEASURES := [
	{"key": "proj_growth", "id": "growth", "up": true, "widest": [-8.8, 1]},
	{"key": "proj_unemployment", "id": "unemployment", "up": false, "widest": [88.88, 2]},
	{"key": "proj_debt", "id": "debt", "up": false, "widest": [188.8, 1]},
]
const WAITING := "…"
const GAP := 8
## A forecast figure in the sheet is a list figure, not a head one: its tones a class under the head's.
const IN_LIST := {UiTheme.FIGURE: UiTheme.LEAD, UiTheme.FIGURE_GOOD: ControlStyle.VERDICT_GOOD, UiTheme.FIGURE_ALERT: ControlStyle.VERDICT_BAD}

## The right group's title; the autumn's note takes its line, cut, the rest on its hover.
var title: Label
var deficit_cap: Label
var deficit: Label
var deficit_share: RichTextLabel
var debt: Label
var _books_title: Label
var _debt_cap: Label
var _of_gdp: Label
## Measure id -> {"cap", "figure", "sub", "text", "today", "months", "row", "plate"}.
var tiles := {}
## The two groups and the rows their tiles stand in: place() lends them to the fixed sheet and takes them back.
var _books_group: VBoxContainer
var _books_tiles: BoxContainer
var _ahead_group: VBoxContainer
var _ahead_tiles: BoxContainer
var _placed := false


func _ready() -> void:
	add_theme_constant_override("h_separation", 12)
	add_theme_constant_override("v_separation", GAP)
	var books := _group(self, false)
	_books_group = books[0].get_parent()
	_books_tiles = books[1]
	_books_title = _micro(books[0])
	var left: VBoxContainer = _book_tile(books[1])
	deficit_cap = _micro(left)
	deficit = _line(left, UiTheme.FIGURE)
	deficit_share = RichTextLabel.new()
	deficit_share.bbcode_enabled = true
	deficit_share.fit_content = true
	deficit_share.scroll_active = false
	deficit_share.autowrap_mode = TextServer.AUTOWRAP_OFF
	deficit_share.theme_type_variation = UiTheme.RICH_CAPTION
	deficit_share.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(deficit_share)
	var right: VBoxContainer = _book_tile(books[1])
	_debt_cap = _micro(right)
	debt = _line(right, UiTheme.FIGURE)
	_of_gdp = _line(right, UiTheme.CAPTION)
	var ahead := _group(self, true)
	_ahead_group = ahead[0].get_parent()
	_ahead_tiles = ahead[1]
	title = _micro(ahead[0])
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.mouse_filter = Control.MOUSE_FILTER_PASS
	for measure in MEASURES:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", PanelKit.TILE_PAD)
		var plate := PanelKit.padded_tile()
		plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ahead[1].add_child(plate)
		PanelKit.tile_body(plate).add_child(row)
		var words := VBoxContainer.new()
		words.add_theme_constant_override("separation", 2)
		row.add_child(words)
		var id := String(measure["id"])
		var parts := {"text": words, "cap": _micro(words), "figure": _line(words, UiTheme.FIGURE), "sub": _line(words, UiTheme.CAPTION),
			"today": ChartKit.today_range(row), "months": ChartKit.months(row), "row": row, "plate": plate}
		for chart in [parts["today"], parts["months"]]:
			chart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			chart.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tiles[id] = parts


## Lends the two groups to the fixed sheet (finance_fixed.gd): the books in `books`, side by side and as wide, the
## forecast in `ahead`, one line a measure -- its name, its chart, its figure. Null takes them back into the head.
func place(books: Control, ahead: Control) -> void:
	_placed = books != null
	_books_group.reparent(books if _placed else self, false)
	_ahead_group.reparent(ahead if _placed else self, false)
	_books_title.visible = not _placed
	for tile: Control in _books_tiles.get_children():
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL if _placed else Control.SIZE_FILL
	for label in [deficit, debt]:
		label.visible = true
		if label.has_meta("dressed"):
			(label.get_meta("dressed") as Node).free()
			label.remove_meta("dressed")
	_ahead_tiles.vertical = _placed
	_ahead_tiles.add_theme_constant_override("separation", 2 if _placed else GAP)
	for id in tiles:
		var parts: Dictionary = tiles[id]
		var row: Container = parts["row"]
		var words: Container = parts["text"]
		(parts["plate"] as Control).theme_type_variation = UiTheme.BARE if _placed else UiTheme.TILE_PANEL
		for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
			PanelKit.tile_body(parts["plate"]).add_theme_constant_override(side, 0 if _placed else PanelKit.TILE_PAD)
		words.size_flags_vertical = Control.SIZE_SHRINK_CENTER if _placed else Control.SIZE_FILL
		(parts["cap"] as Control).reparent(row if _placed else words, false)
		row.move_child(words, -1 if _placed else 0)
		if _placed:
			row.move_child(parts["cap"], 0)
		else:
			words.move_child(parts["cap"], 0)
		(parts["cap"] as Label).theme_type_variation = "" if _placed else UiTheme.MICRO
		(parts["cap"] as Label).uppercase = not _placed
		(parts["cap"] as Control).custom_minimum_size.x = 0.0
		for label: Label in [parts["figure"], parts["sub"]]:
			label.visible = true
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if _placed else HORIZONTAL_ALIGNMENT_LEFT


func placed() -> bool:
	return _placed


## A head figure in the sheet wears the kit's dress, its unit a class down (figure_unit.gd, which is built for one
## text): the label keeps the words, unshown.
func _dress(label: Label) -> void:
	if label.has_meta("dressed"):
		var old: Control = label.get_meta("dressed")
		if String(old.get_meta("shown", "")) == label.text:
			return
		old.free()
	var dressed := PanelKit.figure_unit(label.get_parent(), label.text, true)
	label.get_parent().move_child(dressed, label.get_index() + 1)
	label.set_meta("dressed", dressed)
	label.hide()


## `book` is finance_books.gd's read; `changes` how many are drafted, as the bill's bar counts them (0 none); `priced` the whole bill's price
## (finance_price.gd whole()), empty with no rate drafted; `note` the line the autumn left, "" none; `births` how many
## of the changes put a new tax in force, which the forecast cannot take (finance_price.gd whole()): the title says so,
## and a draft of nothing else shows no difference rather than "no visible effect". `amendment`: the figures are the
## whole bill's while `changes` counts the new rows, and the title's hover says so in the bill document's sentence.
func refresh(ns, book: Dictionary, changes: int, priced: Dictionary, forecast: Forecast, note: String, births := 0,
		amendment := false) -> void:
	_books(book, priced)
	title.uppercase = note == ""
	if note != "":
		title.text = note
	elif changes == 0:
		title.text = Strings.t("In 2 years, if nothing changes")
	elif births > 0:
		title.text = Strings.t("Against no change. A new tax is not in this forecast.")
	else:
		title.text = Strings.tn("Your change, against no change", "Your %d changes, against no change", changes).replace("%d", str(changes))
	title.tooltip_text = title.text
	if amendment and note == "" and changes > 0:
		title.tooltip_text += "\n" + Strings.t("An amendment to the bill before the Assembly: the figures are the whole bill's.")
	var rows: Dictionary = forecast.rows(ns)
	var bounds: Dictionary = forecast.bounds(ns)
	var effect: Dictionary = forecast.effect()
	var updating := forecast.updating()
	for measure in MEASURES:
		_measure(ns, measure, changes > 0, rows, bounds, effect, updating, births > 0 and births >= changes)
	if _placed:
		_align()  # after every word is written
		_dress(deficit)
		_dress(debt)


## In the sheet the three lines share one name column and one figure column, so their charts start and end together.
func _align() -> void:
	for part in ["cap", "text"]:
		var widest := 0.0
		for id in tiles:
			var cell: Control = tiles[id][part]
			cell.custom_minimum_size.x = 0.0
			(tiles[id]["figure"] as Control).custom_minimum_size.y = 0.0
			widest = maxf(widest, cell.get_combined_minimum_size().x)
		for id in tiles:
			(tiles[id][part] as Control).custom_minimum_size.x = widest


## Today's books, and the deficit's share with the whole bill: a surplus is never a negative deficit (the author,
## 2026-11-28), and a sum under half a billion keeps its decimal or goes smaller, never "0 bn".
func _books(book: Dictionary, priced: Dictionary) -> void:
	var now := float(book["deficit_pct"])
	var surplus := float(book["deficit_bn"]) < 0.0
	# Every word is set here, not once: the page outlives a change of language.
	_books_title.text = Strings.t("The books")
	_debt_cap.text = Strings.t("Debt")
	_of_gdp.text = Strings.t("of GDP")
	# The share keeps its drafted width from the first paint, so the tiles beside it never move. A draft that crosses
	# from deficit to surplus is a word longer and rare: it alone may widen the tile.
	var font := deficit_share.get_theme_font("normal_font", UiTheme.RICH_CAPTION)
	var fs := deficit_share.get_theme_font_size("normal_font_size", UiTheme.RICH_CAPTION)
	var worst := Num.f(8.88, 2)
	deficit_share.custom_minimum_size.x = ceilf(font.get_string_size(Strings.t("%s → %s of GDP") % [worst, Strings.t("%s%%") % worst],
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	deficit_cap.text = Strings.t("Surplus, a year") if surplus else Strings.t("Deficit, a year")
	deficit.text = EffectsStrip.whole_text(float(book["deficit_bn"]))
	debt.text = Strings.t("%s%%") % Num.f(float(book["debt_pct"]), 0)
	var said: String = Strings.t("%s of GDP") % (Strings.t("%s%%") % Num.f(absf(now), 2))
	if not priced.is_empty():
		var after := float(priced["deficit_after_pct"])
		if Num.f(after, 2) != Num.f(now, 2):
			var toned := "[color=#%s]%s[/color]" % [(UiTheme.BAD if after > now else UiTheme.GOOD).to_html(false), Strings.t("%s%%") % Num.f(absf(after), 2)]
			var words := Strings.t("%s → %s of GDP")
			if (after < 0.0) != (now < 0.0):
				words = Strings.t("%s → surplus %s of GDP") if after < 0.0 else Strings.t("%s → deficit %s of GDP")
			said = words % [Num.f(absf(now), 2), toned]
	if deficit_share.text != said:
		deficit_share.text = said


func _measure(ns, measure: Dictionary, drafted: bool, rows: Dictionary, bounds: Dictionary, effect: Dictionary, updating: bool,
		unseen: bool) -> void:
	var id := String(measure["id"])
	var parts: Dictionary = tiles[id]
	var cap: Label = parts["cap"]
	var figure: Label = parts["figure"]
	var sub: Label = parts["sub"]
	var today: Control = parts["today"]
	var months: Control = parts["months"]
	var key := String(measure["key"])
	# The words' column fits this state's widest figure (a drafted difference is shorter than a range, so its chart
	# gets the room), and the tile's least width is the wider state's in both: a draft must not move where the head wraps.
	var font := figure.get_theme_font("font", UiTheme.FIGURE)
	var fs := figure.get_theme_font_size("font_size", UiTheme.FIGURE)
	figure.custom_minimum_size.y = ceilf(font.get_height(fs))
	var column := _column(parts, measure, drafted)
	var widest := maxf(column, _column(parts, measure, not drafted))
	(parts["text"] as Control).custom_minimum_size.x = column
	today.visible = not drafted
	months.visible = drafted
	var tone := UiTheme.FIGURE
	if not drafted:
		var words := String((rows[key] as Array)[0])
		var known: bool = bounds.has(key)
		figure.text = words.trim_suffix(Forecast.UPDATING) if known else WAITING
		sub.text = " " if known else Strings.t(Forecast.COMPUTING)
		if known:
			var today_value: float = ns.debt_to_gdp_pct() if id == "debt" else (ns.growth_annual_pct if id == "growth" else ns.unemployment_pct)
			today.setup(bounds[key][0], bounds[key][1], today_value, int(measure["widest"][1]))
		else:
			today.clear()
	elif unseen:
		figure.text = WAITING
		sub.text = Strings.t("not forecast")
		months.setup(PackedFloat64Array(), measure["up"])
	elif effect.is_empty():
		figure.text = WAITING
		sub.text = Strings.t(Forecast.COMPUTING)
		months.setup(PackedFloat64Array(), measure["up"])
	else:
		var value := float(effect[id])
		var qualifier := Strings.t("at most")
		var hover := ""
		if id == "growth":
			qualifier = Strings.t("in year 1")
			hover = Forecast.gdp_text(float(effect["gdp"]))
		elif id == "debt":
			qualifier = Strings.t("in 2 years")
		if absf(value) < 0.05:
			figure.text = Strings.t("no visible effect")
			tone = UiTheme.CAPTION
		else:
			figure.text = Strings.t("%s pp") % Num.fs(value, 1)
			tone = UiTheme.FIGURE_GOOD if (value > 0.0) == bool(measure["up"]) else UiTheme.FIGURE_ALERT
		sub.text = qualifier
		months.setup(effect["series"][id], measure["up"], hover)
	sub.visible = not _placed or sub.text != " "  # the head keeps the line's height, the sheet's row does not need it
	figure.theme_type_variation = IN_LIST.get(tone, tone) if _placed else tone
	cap.text = _name(id, drafted) + (Forecast.UPDATING if updating else "")
	for chart: Control in [today, months]:
		chart.custom_minimum_size.x = ChartMonths.MIN_W * UiTheme.text_scale() + widest - column


func _name(id: String, drafted: bool) -> String:
	if id == "growth":
		return Strings.t("Growth") if drafted else Strings.t("Growth, a year")
	return Strings.t("Debt, % of GDP") if id == "debt" else Strings.t("Unemployment")


## A forecast tile's words in one state: the widest figure in the figure's font, and the caption with its updating
## mark, or the mark would push the chart aside.
func _column(parts: Dictionary, measure: Dictionary, drafted: bool) -> float:
	var figure: Label = parts["figure"]
	var cap: Label = parts["cap"]
	var sub: Label = parts["sub"]
	var widest := Num.f(float(measure["widest"][0]), int(measure["widest"][1]))
	var longest: String = Strings.t("%s pp") % Num.fs(-88.8, 1) if drafted else Strings.t("%s to %s%%") % [widest, widest]
	var out := figure.get_theme_font("font", UiTheme.FIGURE).get_string_size(longest, HORIZONTAL_ALIGNMENT_LEFT, -1,
		figure.get_theme_font_size("font_size", UiTheme.FIGURE)).x
	if drafted:
		out = maxf(out, sub.get_theme_font("font", UiTheme.CAPTION).get_string_size(Strings.t("no visible effect"),
			HORIZONTAL_ALIGNMENT_LEFT, -1, sub.get_theme_font_size("font_size", UiTheme.CAPTION)).x)
	return ceilf(maxf(out, cap.get_theme_font("font", UiTheme.MICRO).get_string_size(
		(_name(String(measure["id"]), drafted) + Forecast.UPDATING).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1,
		cap.get_theme_font_size("font_size", UiTheme.MICRO)).x))


## A titled group: [the column its title goes in, the row its tiles go in].
func _group(parent: Control, wide: bool) -> Array:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	if wide:
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(column)
	var head := VBoxContainer.new()
	column.add_child(head)
	var row := BoxContainer.new()  # the fixed sheet stands it up (place)
	row.add_theme_constant_override("separation", GAP)
	column.add_child(row)
	return [head, row]


## A tile of the left group; its column.
func _book_tile(row: Control) -> VBoxContainer:
	var plate := PanelKit.padded_tile()
	row.add_child(plate)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	PanelKit.tile_body(plate).add_child(column)
	return column


func _micro(parent: Control) -> Label:
	var label := _line(parent, UiTheme.MICRO)
	label.uppercase = true
	return label


## One line that never wraps: a wrap would move the table.
func _line(parent: Control, variation: String) -> Label:
	var label := PanelKit.plain_line(parent, "", PanelKit.Tone.PLAIN)
	label.theme_type_variation = variation
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	return label
