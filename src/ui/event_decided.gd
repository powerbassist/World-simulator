extends RefCounted

## An event's file after its answer (the author's pick B): the same head dated "Decided", the
## chosen answer with its chart, what happens next as dated rows, and what was not chosen.
##
## It draws a SNAPSHOT taken as the button was pressed: the figures asked again after the
## answer would be measured from the groups it has already moved. Both hosts of the file page
## hold their own snapshot and drop it when the player leaves the file.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const Strings = preload("res://src/ui/strings.gd")
const Labels = preload("res://src/ui/labels.gd")
const DateText = preload("res://src/ui/date_text.gd")
const EffectsStrip = preload("res://src/ui/effects_strip.gd")
const FileView = preload("res://src/ui/file_view.gd")
const EventChart = preload("res://src/ui/event_chart.gd")
const GrowthCauses = preload("res://src/ui/growth_causes.gd")

## The groups the first row names, the ones the answer moves most.
const NAMED := 3
## The reading width of a sentence on this page (about 80 characters at body size): once the inbox has left the page
## is as wide as the window, and a line of 1 150 px is not read. The charts stay wide.
const PROSE := 600.0


## The snapshot for `page` (an event's, as it stood) answered with `index`, {} for any other page.
static func snapshot(state, page: Dictionary, index: int) -> Dictionary:
	if String(page.get("kind", "")) != "event" or index < 0 or index >= (page["choices"] as Array).size():
		return {}
	return {"page": page, "index": index, "year": int(state.year), "month": int(state.month), "day": int(state.day)}


static func build(parent: Control, taken: Dictionary, door: Callable, close: Callable) -> Control:
	var page: Dictionary = (taken["page"] as Dictionary).duplicate()
	var choices: Array = page["choices"]
	var chosen: Dictionary = choices[int(taken["index"])]
	page["micro"] = Strings.t("Decided · %s") % DateText.date_long(int(taken["day"]), int(taken["month"]), int(taken["year"]))
	page["by_text"] = ""
	page["prose"] = PROSE * UiTheme.text_scale()
	page["choices"] = []
	var root := FileView.build(parent, page, Callable())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	root.add_child(row)
	var answer := _group(row, Strings.t("Your answer"))
	answer.custom_minimum_size.x = 300.0
	var tile := PanelContainer.new()
	tile.theme_type_variation = UiTheme.PLATE
	answer.add_child(tile)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	tile.add_child(column)
	var head := _text(column, String(chosen["words"]), UiTheme.LEAD)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	FileView.effect_of(column, chosen)
	var next := _group(row, Strings.t("What happens next"))
	next.add_theme_constant_override("separation", 12)  # the dated rows stand clear of their dividers
	next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var effect: Dictionary = chosen["effect"]
	_dated(next, Strings.t("Now"), [_booked(effect)], door)
	var last := int(taken["year"]) * 12 + int(taken["month"]) - 1 + int(page["half_months"])
	var year := floori(last / 12.0)
	var month := last % 12 + 1
	var by := DateText.month_long(month) if year == int(taken["year"]) else DateText.month_long_year(month, year)
	next.add_child(HSeparator.new())
	_dated(next, Strings.t("By %s") % by,
		[Strings.t("More than half of it has reached what the groups think of you; the rest follows more slowly. It does not wear off.")])
	next.add_child(HSeparator.new())
	_dated(next, Strings.t("Money, sectors"), _money_rows(effect, chosen["rest"]))
	PanelKit.heading(next, Strings.t("Not chosen"))
	for i in choices.size():
		if i != int(taken["index"]):
			var words := (choices[i]["tags"] as Array).map(func(t: Dictionary) -> String: return String(t["text"]))
			_text(next, Strings.t("%s: %s") % [String(choices[i]["words"]), ", ".join(words)], UiTheme.CAPTION).custom_maximum_size.x = PROSE * UiTheme.text_scale()
	var done := PanelKit.sized(Button.new())
	done.text = Strings.t("Close")
	done.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	done.pressed.connect(func() -> void: close.call())
	next.add_child(done)
	return root


## "Booked on ...": the groups moved most, then the total, and where Opinion shows it.
static func _booked(effect: Dictionary) -> String:
	var blocs: Dictionary = effect["blocs"]
	var moved: Array = blocs.keys().filter(func(b) -> bool: return absf(float(blocs[b])) >= EventChart.ZERO)
	if moved.is_empty():
		return Strings.t("Nothing booked on what each group thinks of you.")
	moved.sort_custom(func(a, b) -> bool: return absf(float(blocs[a])) > absf(float(blocs[b])))
	var named := moved.slice(0, NAMED).map(func(b) -> String:
		return "%s %s" % [Labels.bloc(String(b)), EventChart.signed(float(blocs[b]))])
	return Strings.t("Booked on what each group thinks of you: %s. Across all voters %s pt. Opinion’s Events line shows it from the month’s close.") \
		% [", ".join(named), EventChart.signed(float(effect["total"]))]


## One sentence per thing the answer books outside opinion: money, a sector's burden, then the
## society tags (a third of nothing is never "opinion only").
static func _money_rows(effect: Dictionary, tags: Array) -> Array:
	var out: Array = []
	var money: Dictionary = effect["money"]
	for key in money:
		for lever in money[key]:
			var bn := float(money[key][lever])
			if absf(bn) < EffectsStrip.SUM_ZERO_BN:
				continue
			var sum: String = EffectsStrip.sum_text(bn)
			match key:
				"spending_pct_gdp":
					out.append(Strings.t("Books: %s spending %s a year, from this month, with no vote.") % [Labels.portfolio(String(lever)), sum])
				"tax_rates_pct":
					out.append((Strings.t("Books: %s up, revenue %s a year, from this month, with no vote.") if bn > 0.0
						else Strings.t("Books: %s down, revenue %s a year, from this month, with no vote.")) % [Labels.tax(String(lever)), sum])
				_:
					out.append(Strings.t("Books: other revenue %s a year, from this month, with no vote.") % sum)
	var line := GrowthCauses.line_name("regulation")
	for sector in effect["sectors"]:
		var moved := float(effect["sectors"][sector])
		if is_zero_approx(moved):
			continue
		out.append((Strings.t("%s’s burden grew: it costs growth, shown on Economy’s line ‘%s’.") if moved > 0.0
			else Strings.t("%s’s burden eased: it helps growth, shown on Economy’s line ‘%s’.")) % [Labels.sector(String(sector)), line])
	for tag in tags:
		if bool(tag.get("society", false)):
			out.append(String(tag["text"]))
	if out.is_empty():
		out.append(Strings.t("Nothing: this answer moves opinion only."))
	return out


static func _group(parent: Control, title: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	parent.add_child(box)
	PanelKit.heading(box, title)
	return box


## One dated row: its date, its sentences, and on the first row the door to Opinion.
static func _dated(parent: Control, date: String, sentences: Array, door := Callable()) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	var when := _text(row, date, UiTheme.HEADING)
	when.custom_minimum_size.x = 120.0 * UiTheme.text_scale()
	var said := VBoxContainer.new()
	said.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	said.custom_maximum_size.x = PROSE * UiTheme.text_scale()
	row.add_child(said)
	for sentence in sentences:
		_text(said, String(sentence), &"").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if door.is_valid():
		var opinion := Button.new()
		opinion.text = Strings.t("Opinion ›")
		opinion.tooltip_text = Strings.t("Opens Opinion › Society")
		opinion.theme_type_variation = UiTheme.GHOST
		opinion.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		opinion.pressed.connect(func() -> void: door.call("society"))
		row.add_child(opinion)


static func _text(parent: Control, text: String, variation: StringName) -> Label:
	var label := Label.new()
	label.text = text  # i18n: row-ok the callers pass shown text
	label.theme_type_variation = variation
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label
