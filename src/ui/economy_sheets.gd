extends RefCounted

## The Economy page's three chart sheets (the spec's section 2, sheet 2; R1): growth, unemployment and debt, each on its own
## sheet with today's figure in its title, the last year as one line in the text colour, the change over that year in
## words and a door to the screen that moves it. Built by panel_charts.gd, the node that rebuilds with the game's history.

const PanelKit = preload("res://src/ui/panel_kit.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const ChartKit = preload("res://src/ui/chart_kit.gd")
const ChartSeries = preload("res://src/ui/chart_series.gd")
const EconomyDoor = preload("res://src/ui/economy_door.gd")
const StripReadings = preload("res://src/ui/strip_readings.gd")
const Strings = preload("res://src/ui/strings.gd")
const Trends = preload("res://src/ui/trends.gd")
const Num = preload("res://src/ui/num.gd")

## N3 (the spec): a year back is thirteen months of history, this month and the same month a year ago.
const POINTS := 13
## The change under which a year said "unchanged": Trends.change_text prints it as zero.
const FLAT := 0.05

## key (history), name, unit drawn after each figure, N5's narrowest axis, whether a rise is good news, and the door.
## "Debt" is a share of GDP on the page, so its unit says so.
const SHEETS := [
	{"key": "growth_annual_pct", "name": "Growth, a year", "unit": "%", "span": 1.0, "zero": true, "good_up": true, "door": "finances"},  # i18n: msgid
	{"key": "unemployment_pct", "name": "Unemployment", "unit": "%", "span": 0.5, "zero": false, "good_up": false, "door": "finances"},  # i18n: msgid
	{"key": "debt_to_gdp_pct", "name": "Debt", "unit": "% of GDP", "span": 5.0, "zero": false, "good_up": false, "door": "finances"},  # i18n: msgid
]


## One sheet of `parent`: the figure in the title is today's, read off `ns` so it is the strip's text, not the line's last point.
## `extra` is chart_line.gd's opts for what the forecast adds: the fan, and the reference line (see level()).
static func sheet(parent: Control, state, spec: Dictionary, on_door: Callable, extra := {}) -> VBoxContainer:
	var entries := ChartSeries.last(state, POINTS)
	var values := ChartSeries.values(entries, String(spec["key"]))
	var months := ChartSeries.months(entries)
	if values.is_empty() and extra.has("fan"):
		# The first day has no history yet: today's own figure is the fan's one point.
		values = PackedFloat64Array([today(state.player(), String(spec["key"]))])
		months = [[int(state.year), int(state.month)]]
	var shown := Strings.t(String(spec["name"]))  # i18n: row-ok SHEETS' names are msgids
	var body := PanelKit.sheet(parent, Strings.t("%s \u00b7 %s") % [shown, figure(state.player(), String(spec["key"]))])
	var opts := {"unit": Strings.t(String(spec["unit"])), "min_span": spec["span"], "zero": spec["zero"], "ink": true}
	opts.merge(extra)
	var box := ChartKit.line(body, "", [{"label": shown, "values": values}], months, opts)
	box.get_child(0).free()  # the kit's own title: the sheet's heading names the chart already
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# The page's spare height (a short workspace never has any; a tall one does) goes to the lines, which read better taller.
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.get_child(0).size_flags_vertical = Control.SIZE_EXPAND_FILL
	if values.size() < 2 and extra.has("fan"):
		PanelKit.line(body, Strings.t("Fills in as the months pass."))  # the opening: a fan from one point, the line follows
	if values.size() >= 2:
		var change := values[-1] - values[0]
		var tone := PanelKit.Tone.DIM
		if absf(change) >= FLAT:
			tone = PanelKit.tone_for(change, not bool(spec["good_up"]))
		# The figure alone, the sentence in its tooltip: the axis names both ends, and the page's words are counted.
		var said := PanelKit.plain_line(body, Trends.change_text(change), tone)
		said.tooltip_text = change_sentence(change, values.size() - 1)
		said.mouse_filter = Control.MOUSE_FILTER_PASS
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	body.add_child(foot)
	foot.add_child(EconomyDoor.button(String(spec["door"]), on_door))
	return body


## "+0.4 pp over a year." -- a count of months through its plural form, "a year" being twelve of them.
static func change_sentence(change: float, months: int) -> String:
	var span := Strings.t("a year") if months == POINTS - 1 else Trends.months_text(months)
	return Strings.t("%s over %s.") % [Trends.change_text(change), span]


## Today's figure as a number, the history's own series' (growth, unemployment, debt over GDP).
static func today(ns, key: String) -> float:
	match key:
		"growth_annual_pct":
			return float(ns.growth_annual_pct)
		"unemployment_pct":
			return float(ns.unemployment_pct)
	return float(ns.debt_to_gdp_pct())


## The level a series is pulled toward, dashed across its chart: growth's trend, unemployment's structural rate. Debt has none.
## {} where there is none. The structural word is a stand-in for the one Content owes (the spec's "floor" wants a truer one).
static func level(ns, key: String) -> Dictionary:
	match key:
		"growth_annual_pct":
			return {"value": float(ns.trend_annual_pct), "text": Strings.t("trend")}
		"unemployment_pct":
			return {"value": float(ns.structural_unemployment_pct), "text": Strings.t("structural")}
	return {}


## Today's figure, in the strip's own text where the strip has one (growth), so the two never differ in a digit.
static func figure(ns, key: String) -> String:
	match key:
		"growth_annual_pct":
			return StripReadings.growth_text(ns)
		"unemployment_pct":
			return "%s%%" % Num.f(ns.unemployment_pct, 2)
	return "%s%%" % Num.f(ns.debt_to_gdp_pct(), 1)
