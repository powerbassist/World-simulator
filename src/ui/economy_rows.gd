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
const Strings = preload("res://src/ui/strings.gd")
const Trends = preload("res://src/ui/trends.gd")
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


## `body` is the sheet's: the page makes the sheet and names it, a builder fills it.
## The month's deficit and its change on one row, revenue against spending as two bars with the gap outlined, then the debt's
## cost: service, rating and borrowing rate. Door: Finances.
static func finances(body: Control, state, loader, on_door: Callable) -> void:
	var ns = state.player()
	# G3: the top bar's own text and name -- one reading, so the two cannot disagree.
	var money := StripReadings.read("deficit", state, loader)
	# The name carries the level, the sim's own share of GDP (the page derives no gap of its own). A row, not a second
	# headline figure: the page's figure size is the vote's ranges.
	var trend := _trend(state, "deficit_pct_gdp")
	_row(body, Strings.t("%s, %s%% of GDP") % [String(money["caption"]), Num.f(absf(ns.deficit_pct_gdp), 1)], String(money["text"]),
		trend[0], "", on_door, trend[1], "", false)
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
	var spread := Num.fs(Credit.spread_pct(ns), 2)
	var rated := Strings.t("Rated %s. Borrowing at %s%%, %s on the anchor.") % [rating, Num.f(Credit.yield_pct(ns), 2), spread]
	if is_zero_approx(snappedf(Credit.spread_pct(ns), 0.01)):
		rated = Strings.t("Rated %s. Borrowing at %s%%.") % [rating, Num.f(Credit.yield_pct(ns), 2)]
	# Red only when the rating is worse than the anchor's band: a rate under the anchor is not bad news.
	var worse: bool = Credit.spread_pct(ns) > 0.0 and rating != Credit.rating_for(EconomyK.DEBT_REAL_RATE_PCT)
	PanelKit.line(body, rated, PanelKit.Tone.BAD if worse else PanelKit.Tone.DIM)
	foot(body, ["finances"], on_door)


## One row per figure about the country: its level, its drift, its door. Never silent but the grievance, which
## speaks once it exists (and names its place when the registers can).
static func people(body: Control, state, loader, on_door: Callable) -> void:
	var ns = state.player()
	body.add_theme_constant_override("separation", 2)
	# Two decimals on a drift that reaches a few hundredths, one on a level: V1.6b's lesson, kept.
	_row(body, Strings.t("Inflation"), "%s%%" % Num.f(ns.inflation_pct, 1), "", "", on_door, PanelKit.Tone.DIM,
		_since(Inflation.inflation_deviation(ns), 2))
	if ns.unrest_pct > 0.05:
		var striking: bool = ns.unrest_pct >= UnrestK.UNREST_THRESHOLD_PCT
		var note := Strings.t("Past the point where the unions organise.") if striking else Strings.t("Organised action at %.0f.") % UnrestK.UNREST_THRESHOLD_PCT
		var site_list: Array = state.regions.get(ns.id, [])
		var site: Dictionary = Unrest.site_report(ns, site_list, Regions.accessibility_for(ns, site_list, state.region_graph),
			state.project_sited_pct.get(ns.id, {}))
		if String(site["region_name"]) != "":
			note += " " + Strings.t("Concentrated in %s.") % String(site["region_name"])
		_row(body, Strings.t("Unrest"), Strings.t("%.0f of 100") % ns.unrest_pct, note, "society", on_door,
			PanelKit.Tone.BAD if striking else PanelKit.Tone.DIM)
	var ratio := 100.0 * Demography.dependency_ratio(ns)
	# Its drift goes under the row: beside this long a name it wrapped the name (Design's check of #577, F8).
	_row(body, Strings.t("Retired per 100 of working age"), "%.0f" % ratio,
		_since(ratio - 100.0 * Demography.start_dependency_ratio(ns), 0), "legislature", on_door)
	_row(body, Strings.t("Inequality (Gini)"), Num.f(float(ns.gini_index) + Tax.gini_policy_offset(ns), 2), "", "finances", on_door)
	_row(body, Strings.t("Energy imported"), "%s%%" % Num.f(ns.import_dependency_pct, 1), "", "energy", on_door,
		PanelKit.Tone.DIM, _since(Energy.dependency_deviation_pct(ns, loader), 2))
	_row(body, Strings.t("Population"), Strings.t("%sM") % Num.f(ns.population / 1_000_000.0, 1), "", "", on_door)


## What a level moved by since the game began; a drift that prints as zero has no note ("+0.00" is a figure that moved
## by nothing, and the row's level already says where it stands).
static func _since(change: float, places: int) -> String:
	if is_zero_approx(snappedf(change, pow(10.0, -places))):
		return ""
	return Strings.t("%s since the start") % Num.fs(change, places)


## A row: name and value on a line with its door. `aside` is a short note on that line ("+1 since the start"), `note` a
## sentence under it; `slot` false leaves no room for a door (a sheet whose rows have none).
static func _row(body: Control, name: String, value: String, note: String, door: String, on_door: Callable, tone := PanelKit.Tone.DIM,
		aside := "", slot := true) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	body.add_child(box)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	box.add_child(line)
	var label := Label.new()
	label.text = name  # i18n: row-ok the caller passes shown text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	line.add_child(label)
	if aside != "":
		PanelKit.plain_line(line, aside).autowrap_mode = TextServer.AUTOWRAP_OFF
	var figure := Label.new()
	figure.text = value  # i18n: row-ok the caller passes shown text
	figure.theme_type_variation = ControlStyle.STRONG
	line.add_child(figure)
	if slot:
		var at := HBoxContainer.new()
		at.alignment = BoxContainer.ALIGNMENT_END
		at.custom_minimum_size.x = EconomyDoor.DOOR_W * UiTheme.text_scale()
		line.add_child(at)
		if door != "":
			at.add_child(EconomyDoor.button(door, on_door))
	if note != "":
		PanelKit.line(box, note, tone)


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


## One watched figure's movement over the standard window, as [words, the tone of what that direction means for it]
## (Trends.movements carries the convention). No words with nothing to compare: copies of "no comparison yet" on a
## first-month screen read as a broken page.
static func _trend(state, key: String) -> Array:
	for row in Trends.movements(state):
		if row["key"] != key or is_nan(row["severity"]):
			continue
		return [Strings.t("%s over %d months.") % [Trends.change_text(float(row["change"])), Trends.TREND_MONTHS],
			PanelKit.Tone.BAD if float(row["severity"]) > 0.0 else PanelKit.Tone.GOOD]
	return ["", PanelKit.Tone.DIM]
