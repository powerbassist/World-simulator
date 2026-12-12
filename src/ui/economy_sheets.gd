extends RefCounted

## The Economy page's three chart sheets (the spec's section 2, sheet 2; R1): growth, unemployment and debt, each on its own
## sheet titled in words, the last year as one line in the text colour and, with a forecast, its fan. Today's figure
## stands on the line's last point; the vote line's button above is the three charts' door. Built by panel_charts.gd, the
## node that rebuilds with the game's history.

const PanelKit = preload("res://src/ui/panel_kit.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const ChartKit = preload("res://src/ui/chart_kit.gd")
const ChartSeries = preload("res://src/ui/chart_series.gd")
const StripReadings = preload("res://src/ui/strip_readings.gd")
const Strings = preload("res://src/ui/strings.gd")
const Num = preload("res://src/ui/num.gd")

## N3 (the spec): a year back is thirteen months of history, this month and the same month a year ago.
const POINTS := 13
## The smallest move the page names (growth_block.gd dims what is under it): Trends.change_text prints it as zero.
const FLAT := 0.05

## key (history), the series' name, the chart's title, its unit and N5's narrowest axis.
const SHEETS := [
	{"key": "growth_annual_pct", "name": "Growth, a year", "title": "Growth, a year", "unit": "%", "span": 1.0, "zero": true},  # i18n: msgid
	{"key": "unemployment_pct", "name": "Unemployment", "title": "Unemployment", "unit": "%", "span": 0.5, "zero": false},  # i18n: msgid
	{"key": "debt_to_gdp_pct", "name": "Debt", "title": "Debt, % of GDP", "unit": "% of GDP", "span": 5.0, "zero": false},  # i18n: msgid
]


## One sheet of `parent`. `extra` is chart_line.gd's opts for what the forecast adds: the fan, and the reference line
## (see level()). The chart is left on the sheet's meta "chart", for panel_charts.gd's height cap.
static func sheet(parent: Control, state, spec: Dictionary, extra := {}) -> VBoxContainer:
	var entries := ChartSeries.last(state, POINTS)
	var values := ChartSeries.values(entries, String(spec["key"]))
	var months := ChartSeries.months(entries)
	if values.is_empty() and extra.has("fan"):
		# The first day has no history yet: today's own figure is the fan's one point.
		values = PackedFloat64Array([today(state.player(), String(spec["key"]))])
		months = [[int(state.year), int(state.month)]]
	var shown := Strings.t(String(spec["name"]))  # i18n: row-ok SHEETS' names are msgids
	var body := PanelKit.sheet(parent, Strings.t(String(spec["title"])))  # i18n: row-ok and its titles
	var opts := {"unit": Strings.t(String(spec["unit"])), "min_span": spec["span"], "zero": spec["zero"], "ink": true,
		"past": POINTS - 1, "end_label": false, "dot": figure(state.player(), String(spec["key"]))}
	opts.merge(extra)
	var box := ChartKit.line(body, "", [{"label": shown, "values": values}], months, opts)
	# The kit's own title (the sheet's heading names the chart) and its "Fills in" caption (said once, on the growth sheet).
	box.get_child(0).free()
	while box.get_child_count() > 1:
		box.get_child(1).free()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# The page's spare height goes to the lines, up to the cap panel_charts.gd puts on their row.
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.get_child(0).size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.set_meta("chart", box.get_child(0))
	return body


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
