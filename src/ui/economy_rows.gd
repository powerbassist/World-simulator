extends RefCounted

## The Economy page's sheets of rows (the spec's section 2, sheets 4 and 5; R1): public finances, and people and
## prices. Each figure is a row -- its name, its value, what it moved by -- and a figure with a lever ends in a door
## to the screen where it is moved; one with none has no door. Rows keep the old sentences' decimals and their
## silent-or-never-silent rule: a level that is always there is always shown, a grievance only once it exists.

const PanelKit = preload("res://src/ui/panel_kit.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const ChartKit = preload("res://src/ui/chart_kit.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")
const EconomyDoor = preload("res://src/ui/economy_door.gd")
const StripReadings = preload("res://src/ui/strip_readings.gd")
const StripChanges = preload("res://src/ui/strip_changes.gd")
const StripSeries = preload("res://src/ui/strip_series.gd")
const FigurePlate = preload("res://src/ui/figure_plate.gd")
const FigureRow = preload("res://src/ui/figure_row.gd")
const FigureUnit = preload("res://src/ui/figure_unit.gd")
const Strings = preload("res://src/ui/strings.gd")
const Num = preload("res://src/ui/num.gd")
const Credit = preload("res://src/sim/credit.gd")
const Demography = preload("res://src/sim/demography.gd")
const EconomyK = preload("res://src/sim/economy_constants.gd")
const Energy = preload("res://src/sim/energy.gd")
const Inflation = preload("res://src/sim/inflation.gd")
const Regions = preload("res://src/sim/regions.gd")
const Tax = preload("res://src/sim/tax.gd")
const Unrest = preload("res://src/sim/unrest.gd")
const UnrestK = preload("res://src/sim/unrest_constants.gd")

## A trace's size on a list line: shorter than the strip's, it shares the line with words and a figure.
const TRACE_W := 56.0
const TRACE_H := 12.0


## `body` is the sheet's: the page makes the sheet and names it, a builder fills it.
## The month's deficit on a plate (its change as a pill, its curve behind), revenue against spending as two bars with the
## gap outlined, then the debt's cost: service, rating and borrowing rate. Door: Finances.
static func finances(body: Control, state, loader, on_door: Callable) -> void:
	var ns = state.player()
	# G3: the top bar's own text, name and change -- one reading, so the two cannot disagree.
	var money := StripReadings.read("deficit", state, loader)
	var moved := StripChanges.change("deficit", state)
	var pill := {}
	if not moved.is_empty():
		var tone := UiTheme.CHIP if moved.has("steady") else (UiTheme.CHIP_GOOD if moved["good"] else UiTheme.CHIP_BAD)
		pill = {"text": String(moved["text"]), "variation": tone}
	var plate := FigurePlate.new()
	body.add_child(plate)
	# The aside carries the level, the sim's own share of GDP (the page derives no gap of its own).
	plate.setup(String(money["caption"]), Strings.t("%s%% of GDP") % Num.f(absf(ns.deficit_pct_gdp), 1), String(money["text"]),
		pill, StripSeries.values("deficit", state), {"zero": true})
	var last: Dictionary = state.history[-1] if not state.history.is_empty() else {}
	if last.has("total_revenue_pct_gdp") and last.has("total_spending_pct_gdp"):
		var bars := ChartKit.bars(body, "", [
			{"label": Strings.t("Revenue"), "value": float(last["total_revenue_pct_gdp"])},
			{"label": Strings.t("Spending"), "value": float(last["total_spending_pct_gdp"])}],
			{"unit": "%", "gap": true, "ink": true})
		bars.get_child(0).free()  # the kit's title: the row above says "% of GDP"
	PanelKit.line(body, Strings.t("Debt service %s%% of GDP.") % Num.f(ns.debt_service_pct_gdp, 1))
	# Never silent, the dependency ratio's rule: every game has a rating and a borrowing rate from the first frame. Red once
	# the rating has fallen out of the band the anchor sits in; the anchor is computed, so a content edit cannot call a
	# normal rating a downgrade.
	var rating: String = Credit.rating(ns)
	var spread := Num.fs(Credit.spread_pct(ns), 2).replace("-", "\u2212")
	var rated := Strings.t("Rated %s. Borrowing at %s%%, %s on the anchor.") % [rating, Num.f(Credit.yield_pct(ns), 2), spread]
	if is_zero_approx(snappedf(Credit.spread_pct(ns), 0.01)):
		rated = Strings.t("Rated %s. Borrowing at %s%%.") % [rating, Num.f(Credit.yield_pct(ns), 2)]
	# Red only when the rating is worse than the anchor's band: a rate under the anchor is not bad news.
	var worse: bool = Credit.spread_pct(ns) > 0.0 and rating != Credit.rating_for(EconomyK.DEBT_REAL_RATE_PCT)
	PanelKit.line(body, rated, PanelKit.Tone.BAD if worse else PanelKit.Tone.DIM)
	foot(body, ["finances"], on_door)


## One row per figure about the country: its level, what it is read against, its door. Never silent but the grievance,
## which speaks once it exists (and names its place when the registers can).
static func people(body: Control, state, loader, on_door: Callable) -> void:
	var ns = state.player()
	body.add_theme_constant_override("separation", 2)
	# Two decimals on a drift that reaches a few hundredths, one on a level: V1.6b's lesson, kept.
	var row := _row(body, Strings.t("Inflation"), "%s%%" % Num.f(ns.inflation_pct, 1),
		_since(Inflation.inflation_deviation(ns), 2, state), "", on_door)
	var curve := StripSeries.values("inflation", state)
	if curve.size() > 1:
		var spark := ChartKit.spark(row, curve, [])
		spark.custom_minimum_size = Vector2(TRACE_W, TRACE_H * UiTheme.text_scale())
		spark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.set_trace(spark)
	if ns.unrest_pct > 0.05:
		var striking: bool = ns.unrest_pct >= UnrestK.UNREST_THRESHOLD_PCT
		var said: Array[String] = []
		if striking:
			said.append(Strings.t("Past the point where the unions organise."))
		var site_list: Array = state.regions.get(ns.id, [])
		var site: Dictionary = Unrest.site_report(ns, site_list, Regions.accessibility_for(ns, site_list, state.region_graph),
			state.project_sited_pct.get(ns.id, {}))
		if String(site["region_name"]) != "":
			said.append(Strings.t("Concentrated in %s.") % String(site["region_name"]))
		# The strip's own gauge and its words, so the two name one threshold.
		var reading := StripReadings.read("unrest", state, loader)
		row = _row(body, Strings.t("Unrest"), Strings.t("%.0f of 100") % ns.unrest_pct, String(reading["note"]), "society",
			on_door, " ".join(said), PanelKit.Tone.BAD if striking else PanelKit.Tone.DIM)
		var mark: Dictionary = reading["meter"]
		var meter := PanelKit.meter(row, float(mark["value"]), float(mark["top"]), float(mark["mark"]))
		meter.bad_past_mark = true  # past the held threshold the fill is bad news; the sentence under says so too
		meter.custom_minimum_size.x = TRACE_W
		row.set_trace(meter)
	var ratio := 100.0 * Demography.dependency_ratio(ns)
	_row(body, Strings.t("Retired per 100 of working age"), "%.0f" % ratio,
		_since(ratio - 100.0 * Demography.start_dependency_ratio(ns), 0, state), "legislature", on_door)
	_row(body, Strings.t("Inequality (Gini)"), Num.f(Tax.gini_shown(ns), 2),
		Strings.t("Europe median %s") % Num.f(Tax.gini_median(state), 2), "finances", on_door)
	_row(body, Strings.t("Energy imported"), "%s%%" % Num.f(ns.import_dependency_pct, 1),
		_since(Energy.dependency_deviation_pct(ns, loader), 2, state), "energy", on_door)
	_row(body, Strings.t("Population"), Strings.t("%sM") % Num.f(ns.population / 1_000_000.0, 1), "", "", on_door)


## What a level moved by since the game began, one rule for the three rows that say it: nothing before a month has
## passed, then "unchanged" where the drift prints as zero ("+0.00" is a figure that moved by nothing).
static func _since(change: float, places: int, state) -> String:
	if state.history.is_empty():
		return ""
	if is_zero_approx(snappedf(change, pow(10.0, -places))):
		return Strings.t("unchanged")
	return (Strings.t("%s since the start") % Num.fs(change, places)).replace("-", "\u2212")


## A list line (figure_row.gd): name, reference words, figure and door, with a sentence under it when there is one.
## Returns the line, for its trace.
static func _row(body: Control, name: String, value: String, words: String, door: String, on_door: Callable, note := "",
		tone := PanelKit.Tone.DIM) -> FigureRow:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	body.add_child(box)
	var line := FigureRow.new()
	box.add_child(line)
	var label := Label.new()
	label.text = name  # i18n: row-ok the caller passes shown text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	var reference: Label = null
	if words != "":
		reference = PanelKit.plain_line(line, words)
		reference.autowrap_mode = TextServer.AUTOWRAP_OFF
	var figure := FigureUnit.new()
	figure.setup(value)
	var at := HBoxContainer.new()
	at.alignment = BoxContainer.ALIGNMENT_END
	at.custom_minimum_size.x = EconomyDoor.DOOR_W * UiTheme.text_scale()
	if door != "":
		at.add_child(EconomyDoor.button(door, on_door))
	line.setup(label, reference, null, figure, at)
	if note != "":
		PanelKit.line(box, note, tone)
	return line


## The doors at the sheet's bottom edge: a sheet taller than its rows (the page fills the dock) keeps them down there.
static func foot(body: Control, windows: Array, on_door: Callable) -> void:
	var rest := Control.new()
	rest.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(rest)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	body.add_child(row)
	for window in windows:
		row.add_child(EconomyDoor.button(window, on_door))
