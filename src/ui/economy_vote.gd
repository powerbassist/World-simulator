extends RefCounted

## The Economy page's vote words and the fans of its charts (docs/design/v5.4-economy.md, R2): each fan's ends are what stands
## at the vote if nothing changes, said under its NEXT VOTE mark, and the screen's one filled button stands in the workspace's
## header (the author, 2026-12-12: the tile of three ranges said everything its charts already said, and it goes whole).
## Today's figures are on the charts' dots (chart_line.gd opts "dot").
##
## The vote is Trends.vote_date, whatever the nation (the time bar's own clock). Nothing here computes a forecast: the page's
## BudgetForecast does, and the half-width of its range is one rule written there (budget_forecast.gd half_width_at), which at
## 24 months is Finances' own. Four states of the date (the spec's section 4): the vote 1 to 24 months away (the fan ends on its
## mark), beyond the forecast (the fan ends on the forecast's last month, no mark), this month (no fan), and a last term, where
## the date is the end of the term and nothing is voted on it (Systems' answer, Q3).

const PanelKit = preload("res://src/ui/panel_kit.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const Strings = preload("res://src/ui/strings.gd")
const Trends = preload("res://src/ui/trends.gd")
const DateText = preload("res://src/ui/date_text.gd")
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


## What the header says beside the button, or "": the vote this month, a forecast still computing (said once, for the three
## fans), or a vote further off than the fans reach. Within reach the charts' marks and the time bar say it.
static func said(r: Dictionary, waiting: bool) -> String:
	var vote: Vector2i = r["vote"]
	match int(r["kind"]):
		Kind.THIS_MONTH:
			return Strings.t("Your term ends this month.") if bool(r["last_term"]) else Strings.t("The vote is this month.")
	if waiting:
		return Strings.t("Computing the forecast ...")  # this slot's own: beside a button, "computing" needs its subject
	if int(r["kind"]) != Kind.BEYOND:
		return ""
	var beyond := int(r["months"]) - HORIZON
	var when := DateText.month_long_year(vote.y, vote.x)
	if bool(r["last_term"]):
		return Strings.tn("The term ends in %s, %d month past the forecast.", "The term ends in %s, %d months past the forecast.", beyond) % [when, beyond]
	return Strings.tn("The vote, in %s, is %d month past the forecast.", "The vote, in %s, is %d months past the forecast.", beyond) % [when, beyond]


## The fan chart `key` carries (chart_line.gd opts "fan"), or {} when the vote is this month; without its two ends while the
## first forecast computes.
static func fan(r: Dictionary, forecast, ns, key: String) -> Dictionary:
	if int(r["kind"]) == Kind.THIS_MONTH:
		return {}
	var span: Dictionary = {}
	if forecast.now_ready():
		span = forecast.vote_range(ns, int(r["ahead"])).get(KEYS[key], {})
		if span.is_empty():
			return {}
	var end: Vector2i = r["end"]
	var mark := ""
	if int(r["kind"]) == Kind.WITHIN:
		mark = Strings.t("END OF TERM") if bool(r["last_term"]) else Strings.t("NEXT VOTE")  # the time bar's own words
	var out := {"ahead": int(r["ahead"]), "mark": mark, "date": DateText.month_year(end.y, end.x),
		"note": Strings.t("if nothing changes") + (Forecast.UPDATING if forecast.now_updating() else ""),
		# Systems' sentence (Q2), on the fan's hover: the figures' footing without a line of prose on the page.
		"tip": Strings.t("If nothing changes: today's laws and budget, the world and the events the coming months bring, and no vote of yours, no election and no change in opinion.")}
	if not span.is_empty():
		out.merge({"lo": float(span["lo"]), "hi": float(span["hi"]), "places": int(span["places"])})
	return out


## The header's part of the page: a short state (said()) and the screen's one filled button. Built once, the panel's own, so
## the keyboard stays on the button across a refresh.
static func action(on_door: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiTheme.GAP_PANE)
	# At the right of the room it is given, against the header's cross.
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.alignment = BoxContainer.ALIGNMENT_END
	var state_line := Label.new()
	state_line.name = "State"  # i18n: ok a node name
	state_line.theme_type_variation = UiTheme.CAPTION
	state_line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(state_line)
	var go := PanelKit.button(Strings.t("Start a finance bill"), PanelKit.Size.L)
	go.name = "Bill"  # i18n: ok a node name
	go.theme_type_variation = UiTheme.PRIMARY
	go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	go.pressed.connect(func() -> void: on_door.call("finances"))
	row.add_child(go)
	return row


## Writes `action()`'s two words. `on_table` says a finance bill is drafted or before the Assembly.
static func fill(row: HBoxContainer, r: Dictionary, waiting: bool, on_table: bool) -> void:
	(row.get_node("State") as Label).text = said(r, waiting and int(r["kind"]) != Kind.THIS_MONTH)
	(row.get_node("Bill") as Button).text = Strings.t("Open the finance bill") if on_table else Strings.t("Start a finance bill")
