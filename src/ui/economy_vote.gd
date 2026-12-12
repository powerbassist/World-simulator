extends RefCounted

## The Economy page's vote sheet and the fans of its charts (docs/design/v5.4-economy.md, R2): where growth, unemployment and
## debt will stand on the day of the player's vote if nothing changes, as the forecast's range, with today's figure under each.
## The one filled button of the screen is here.
##
## The vote is Trends.vote_date, whatever the nation (the time bar's own clock). Nothing here computes a forecast: the page's
## BudgetForecast does, and the half-width of its range is one rule written there (budget_forecast.gd half_width_at), which at
## 24 months is Finances' own. Four states of the date (the spec's section 4): the vote 1 to 24 months away (the fan ends on its
## mark), beyond the forecast (the fan ends on the forecast's last month, no mark), this month (today's figures, no range, no
## fan), and a last term, where the date is the end of the term and nothing is voted on it (Systems' answer, Q3).

const PanelKit = preload("res://src/ui/panel_kit.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const Strings = preload("res://src/ui/strings.gd")
const Trends = preload("res://src/ui/trends.gd")
const DateText = preload("res://src/ui/date_text.gd")
const EconomySheets = preload("res://src/ui/economy_sheets.gd")
const Forecast = preload("res://src/ui/budget_forecast.gd")

## The forecast's reach in months: Finances' PROJECTION_MONTHS (tests/test_economy_vote.gd pins the two together).
const HORIZON := 24
enum Kind { THIS_MONTH, WITHIN, BEYOND }
## The three figures: the history key (EconomySheets.SHEETS), and the forecast's row for it.
const KEYS := {"growth_annual_pct": "proj_growth", "unemployment_pct": "proj_unemployment", "debt_to_gdp_pct": "proj_debt"}


## Where the vote stands from today: {kind, months (to the vote), ahead (months the fan runs), vote (Vector2i year, month),
## end (Vector2i year, month of the fan's last month), last_term}.
static func read(state) -> Dictionary:
	var ns = state.player()
	var months := Trends.months_to_vote(state, ns)
	var vote := Trends.vote_date(ns)
	var kind := Kind.THIS_MONTH if months <= 0 else (Kind.WITHIN if months <= HORIZON else Kind.BEYOND)
	var ahead := 0 if kind == Kind.THIS_MONTH else mini(months, HORIZON)
	var total := int(state.year) * 12 + int(state.month) - 1 + ahead
	# A last term: the date is the end of the term, and Elections resolves no vote on it (src/sim/elections.gd).
	var last := int(ns.term_limit) > 0 and int(ns.terms_served) >= int(ns.term_limit)
	return {"kind": kind, "months": months, "ahead": ahead, "vote": vote, "last_term": last,
		"end": Vector2i(floori(total / 12.0), total % 12 + 1)}


## The sheet's heading.
static func title(r: Dictionary) -> String:
	var vote: Vector2i = r["vote"]
	match int(r["kind"]):
		Kind.THIS_MONTH:
			return Strings.t("Your term ends this month.") if bool(r["last_term"]) else Strings.t("The vote is this month.")
		Kind.BEYOND:
			var end: Vector2i = r["end"]
			return Strings.t("In two years, %s") % DateText.month_long_year(end.y, end.x)
	var when := DateText.month_long_year(vote.y, vote.x)
	return Strings.t("Term end, %s") % when if bool(r["last_term"]) else Strings.t("Vote, %s") % when


## What the right of the "if nothing changes" line says, or "" when the sheet says nothing there.
static func distance(r: Dictionary) -> String:
	var vote: Vector2i = r["vote"]
	var months := int(r["months"])
	match int(r["kind"]):
		Kind.WITHIN:
			return Strings.tn("%d month away", "%d months away", months) % months
		Kind.BEYOND:
			var beyond := months - HORIZON
			var when := DateText.month_long_year(vote.y, vote.x)
			if bool(r["last_term"]):
				return Strings.tn("The term ends %d month further, in %s.", "The term ends %d months further, in %s.", beyond) % [beyond, when]
			return Strings.tn("The vote is %d month further, in %s.", "The vote is %d months further, in %s.", beyond) % [beyond, when]
	return ""


## The fan chart `key` carries (chart_line.gd opts "fan"), or {} while the forecast is not ready or the vote is this month.
static func fan(r: Dictionary, forecast, ns, key: String) -> Dictionary:
	if int(r["kind"]) == Kind.THIS_MONTH or not forecast.now_ready():
		return {}
	var span: Dictionary = forecast.vote_range(ns, int(r["ahead"])).get(KEYS[key], {})
	if span.is_empty():
		return {}
	var end: Vector2i = r["end"]
	var mark := ""
	if int(r["kind"]) == Kind.WITHIN:
		mark = Strings.t("END OF TERM") if bool(r["last_term"]) else Strings.t("NEXT VOTE")  # the time bar's own words
	return {"ahead": int(r["ahead"]), "lo": float(span["lo"]), "hi": float(span["hi"]), "places": int(span["places"]),
		"mark": mark, "date": DateText.month_year(end.y, end.x)}


## The sheet itself, on `parent`, the head of the page: the vote's line (the screen's one LEAD) with its distance, "if nothing
## changes" and the screen's one filled button; under them the three ranges, each over its chart, with today's figure.
## `on_door` is given the window the button opens; `on_table` says a finance bill is drafted or before the Assembly.
static func sheet(parent: Control, state, forecast, on_door: Callable, on_table := false) -> VBoxContainer:
	var ns = state.player()
	var r := read(state)
	var body := PanelKit.sheet(parent)
	var this_month := int(r["kind"]) == Kind.THIS_MONTH
	var waiting: bool = not this_month and not forecast.now_ready()
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", UiTheme.GAP_PANE)
	body.add_child(head)
	var line := PanelKit.plain_line(head, title(r))
	line.theme_type_variation = UiTheme.LEAD
	line.autowrap_mode = TextServer.AUTOWRAP_OFF
	# The distance, or "computing ..." said once for the three ranges; it takes what the row leaves.
	var far := PanelKit.plain_line(head, Strings.t(Forecast.COMPUTING) if waiting else distance(r))
	if waiting:
		far.theme_type_variation = UiTheme.CAPTION
	far.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	far.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if not this_month:
		var cond := PanelKit.plain_line(head, Strings.t("If nothing changes"))
		cond.mouse_filter = Control.MOUSE_FILTER_PASS
		# Systems' sentence (Q2), said once, on this sheet: the figures' footing, in a tooltip so the page's prose holds.
		cond.tooltip_text = Strings.t("If nothing changes: today's laws and budget, the world and the events the coming months bring, and no vote of yours, no election and no change in opinion.")
		cond.autowrap_mode = TextServer.AUTOWRAP_OFF
		cond.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var go := PanelKit.button(Strings.t("Open the finance bill") if on_table else Strings.t("Start a finance bill"), PanelKit.Size.L)
	go.theme_type_variation = UiTheme.PRIMARY
	go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	go.pressed.connect(func() -> void: on_door.call("finances"))
	head.add_child(go)
	# The columns are the chart sheets' width and start where their text starts: the sheet's two paddings are given back.
	var wrap := MarginContainer.new()
	wrap.add_theme_constant_override("margin_right", -2 * int((body.get_parent() as Control).get_theme_stylebox("panel").get_margin(SIDE_LEFT)))
	body.add_child(wrap)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiTheme.GAP_PANE)
	wrap.add_child(row)
	var texts: Dictionary = forecast.vote_texts(ns, int(r["ahead"])) if not this_month else {}
	var mark := Forecast.UPDATING if forecast.now_updating() else ""
	for spec in EconomySheets.SHEETS:
		var key := String(spec["key"])
		var box := VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(box)
		# "Growth" and not the chart sheet's "Growth, a year": the sheets just below say the year, and the page's words are counted.
		var cap := PanelKit.plain_line(box, Strings.t("Growth") if key == "growth_annual_pct" else Strings.t(String(spec["name"])))  # i18n: row-ok SHEETS' names are msgids
		cap.theme_type_variation = UiTheme.FIGURE_LABEL
		var today := EconomySheets.figure(ns, key)
		var big := Label.new()
		big.theme_type_variation = UiTheme.FIGURE
		big.name = "Range"  # i18n: ok
		big.text = today if this_month else ("" if waiting else String(texts[KEYS[key]]) + mark)
		box.add_child(big)
		if not this_month:
			PanelKit.plain_line(box, Strings.t("Today %s") % today).theme_type_variation = UiTheme.FIGURE_LABEL
	return body

