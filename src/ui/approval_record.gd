extends RefCounted

## What the Society screen reads off the history (V5.3, approval causes option C, "The
## record"): one record a month of the term (the published poll, where the causes
## pulled, the five families), the month's list, and the bloc tiles. Pure reads;
## nothing here is stored.
##
## The causes are exact points (the author's call R1) and the pull is their target;
## `approval` and `lag` of a split are never read, being the figure the poll hides.
## A month is read off its history entry only: Opinion.causes() is exact just after
## the Opinion step, so today comes from the entry that step wrote.

const Opinion = preload("res://src/sim/opinion.gd")
const K = preload("res://src/sim/opinion_constants.gd")
const PollNoise = preload("res://src/ui/poll_noise.gd")
const ChartSeries = preload("res://src/ui/chart_series.gd")
const ChartStyle = preload("res://src/ui/chart_style.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const Strings = preload("res://src/ui/strings.gd")
const Num = preload("res://src/ui/num.gd")

const HEADLINE_KEY := "overall"
## Under this many points a cause is not printed: it would read as 0.0.
const SHOWN_PTS := 0.05
## A family names its biggest causes and counts the rest.
const CAUSES_SHOWN := 3
const BLOC_MONTHS := 6
## R2: a change is toned only past two polls' margins; inside them it can be noise.
const BAND_PTS := 2.0 * PollNoise.NOISE_MAX_PCT

const OTHER := "Other causes"  # i18n: msgid
const PASSED := "already happened"  # i18n: msgid

## Row key -> its words, and the window its door opens or the note where there is
## no door. `issue:*` rows are worded by words(); a row nobody named reads as OTHER.
const ROWS := {
	"competence": {"label": "Your record"},  # i18n: msgid label note
	"programme": {"label": "Programme delivered", "door": "overview"},  # i18n: msgid label note
	"unrest": {"label": "Unrest", "door": "street"},  # i18n: msgid label note
	"clamp": {"label": "Cut at the limit"},  # i18n: msgid label note
	"direct": {"label": "Events and decisions", "note": "already happened"},  # i18n: msgid label note
	"direct:start": {"label": "Where you started", "note": "came with the office"},  # i18n: msgid label note
	"direct:bound": {"label": "Pulled back at the limit"},  # i18n: msgid label note
	"direct:earlier": {"label": "Earlier, not itemised"},  # i18n: msgid label note
	"direct:acts": {"label": "People's acts", "note": "already happened"},  # i18n: msgid label note
	"direct:addresses": {"label": "Your addresses", "note": "already happened"},  # i18n: msgid label note
	"direct:government": {"label": "Government moves", "note": "already happened"},  # i18n: msgid label note
	"direct:events": {"label": "Events", "note": "already happened"},  # i18n: msgid label note
	"direct:referendum": {"label": "Referendum", "note": "already happened"},  # i18n: msgid label note
	"direct:units": {"label": "Military orders", "note": "already happened"},  # i18n: msgid label note
	"direct:investment": {"label": "Investment decisions", "note": "already happened"},  # i18n: msgid label note
	"direct:laws": {"label": "Laws passed", "door": "legislature"},  # i18n: msgid label note
	"direct:campaign": {"label": "Campaigning", "door": "campaign"},  # i18n: msgid label note
	"direct:pledges": {"label": "Pledges", "door": "campaign"},  # i18n: msgid label note
	"direct:programme": {"label": "Programme measures", "door": "overview"},  # i18n: msgid label note
	"direct:diplomacy": {"label": "Diplomacy", "door": "diplomacy"},  # i18n: msgid label note
	"direct:energy": {"label": "Energy decisions", "door": "energy"},  # i18n: msgid label note
	"direct:firms": {"label": "Company decisions", "door": "companies"},  # i18n: msgid label note
	"direct:projects": {"label": "Public works", "door": "projects"},  # i18n: msgid label note
	"direct:region_funds": {"label": "Region funds", "door": "region"},  # i18n: msgid label note
}
## The issues the economy answers for; every other issue is the budget's.
const ECONOMY_ISSUES := ["issue:growth", "issue:jobs", "issue:inflation"]


# --- The months ----------------------------------------------------------------

## The term's months, oldest first, the one it opened in included:
## {id, year, month, opening, recorded, poll, pull, families {id -> points}, rows}.
## `poll` and `pull` are NAN where the month has none.
static func months(state, families: Dictionary) -> Array:
	var ns = state.player()
	var now := PollNoise.poll_id(state.year, state.month)
	var opening := now - int(ns.months_in_term)
	var entries := ChartSeries.term_window(state)
	var out: Array = []
	# The month a term opens in closes no month: a first term has no entry for it.
	if entries.is_empty() or _id_of(entries[0]) > opening:
		var blank := _blank(opening)
		blank["opening"] = true
		if opening == now:
			blank["poll"] = PollNoise.displayed(now, HEADLINE_KEY, float(ns.overall_approval_pct))
		out.append(blank)
	for entry in entries:
		out.append(_month(entry, families))
	return out


static func _id_of(entry: Dictionary) -> int:
	return PollNoise.poll_id(int(entry.get("year", 0)), int(entry.get("month", 0)))


static func _blank(id: int) -> Dictionary:
	@warning_ignore("integer_division")
	var year := (id - 1) / 12
	return {"id": id, "year": year, "month": id - year * 12, "opening": false, "recorded": false,
		"poll": NAN, "pull": NAN, "families": {}, "rows": {}}


static func _month(entry: Dictionary, families: Dictionary) -> Dictionary:
	var record := _blank(_id_of(entry))
	if entry.has("overall_approval_pct"):
		record["poll"] = PollNoise.displayed(record["id"], HEADLINE_KEY, float(entry["overall_approval_pct"]))
	var split := Opinion.causes_of(entry)
	if split.is_empty():
		return record
	record["recorded"] = true
	record["pull"] = float(split["target"])
	for key in split["rows"]:
		var family := Opinion.family_of(families, key)
		if family == "":
			continue  # the neutral figure every target starts from: no cause
		record["rows"][key] = float(split["rows"][key])
		record["families"][family] = float(record["families"].get(family, 0.0)) + float(split["rows"][key])
	return record


# --- The month's list ------------------------------------------------------------

## The picked month's families, biggest pull first: {family, pts, causes
## [{key, shown, door, note, pts}], rest, rest_pts, single}. A family with one cause
## to show is `single`: one line, the cause's name on it.
static func blocks(record: Dictionary, families: Dictionary, ns) -> Array:
	var out: Array = []
	for family in families.get("families", []):
		var causes: Array = []
		var sum := 0.0
		for key in record.get("rows", {}):
			if Opinion.family_of(families, key) != String(family["id"]):
				continue
			var pts := float(record["rows"][key])
			sum += pts
			if absf(pts) >= SHOWN_PTS:
				var cause := words(key, pts, ns)
				cause.merge({"key": key, "pts": pts})
				causes.append(cause)
		if causes.is_empty() and absf(sum) < SHOWN_PTS:
			continue
		causes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return absf(a["pts"]) > absf(b["pts"]))
		var rest := causes.slice(CAUSES_SHOWN)
		var rest_pts := 0.0
		for cause in rest:
			rest_pts += float(cause["pts"])
		out.append({"family": String(family["id"]), "pts": sum, "causes": causes.slice(0, CAUSES_SHOWN),
			"rest": rest.size(), "rest_pts": rest_pts, "single": causes.size() == 1})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return absf(a["pts"]) > absf(b["pts"]))
	return out


## A row's words, ready to print: {shown, door, note}.
static func words(key: String, pts: float, ns) -> Dictionary:
	if key == "time_in_office":
		return {"shown": Strings.t("New mandate") if pts >= 0.0 else Strings.t("Wear of office"), "door": "",
			"note": Strings.t("passes by itself") if pts >= 0.0 else Strings.t("comes with time")}
	if key.begins_with("issue:"):
		var issue := key.trim_prefix("issue:")
		var kind := issue.trim_prefix("tax_")
		var label := Strings.t(OTHER)
		if K.ISSUE_LABEL.has(issue):
			label = Strings.t(String(K.ISSUE_LABEL[issue]))
		elif ns.tax_library.has(kind):
			label = Strings.row_name("taxes", ns.tax_library[kind])
		return {"shown": label, "door": "economy" if key in ECONOMY_ISSUES else "finances", "note": ""}
	if not ROWS.has(key):
		return {"shown": Strings.t(OTHER), "door": "", "note": Strings.t(PASSED) if key.begins_with("direct:") else ""}
	var row: Dictionary = ROWS[key]
	return {"shown": Strings.t(String(row["label"])), "door": String(row.get("door", "")),  # i18n: row-ok the msgid table above
		"note": Strings.t(String(row["note"])) if row.has("note") else ""}


# --- The bloc tiles --------------------------------------------------------------

## One tile a bloc: {id, share, now, change, tone, families [[id, points]]}. `now`
## and `change` are polls (never the truth); `change` is NAN with no poll BLOC_MONTHS
## back, `tone` 0 inside BAND_PTS. `families` are today's pulls on that bloc, in the
## stacking order, empty where today has no record.
static func blocs(state, families: Dictionary) -> Array:
	var ns = state.player()
	var now := PollNoise.poll_id(state.year, state.month)
	var then := {}
	var today := {}
	for i in range(state.history.size() - 1, -1, -1):
		var id := _id_of(state.history[i])
		if id == now:
			today = Opinion.bloc_causes_of(state.history[i])
		elif id <= now - BLOC_MONTHS:
			if id == now - BLOC_MONTHS:
				then = state.history[i].get("bloc_approval", {})
			break
	var out: Array = []
	for bloc in K.BLOC_KEYS:
		var shown := PollNoise.displayed(now, bloc, float(ns.bloc_approval.get(bloc, 0.0)))
		var change := NAN
		if then.has(bloc):
			change = snappedf(shown - PollNoise.displayed(now - BLOC_MONTHS, bloc, float(then[bloc])), 0.1)
		var tone := 0
		if not is_nan(change) and absf(change) > BAND_PTS:
			tone = 1 if change > 0.0 else -1
		out.append({"id": bloc, "share": float(K.BLOC_SIZE[bloc]), "now": shown, "change": change, "tone": tone,
			"families": _bloc_families(today.get(bloc, {}), families)})
	return out


static func _bloc_families(split: Dictionary, families: Dictionary) -> Array:
	var sums := {}
	for key in split.get("rows", {}):
		var family := Opinion.family_of(families, key)
		if family != "":
			sums[family] = float(sums.get(family, 0.0)) + float(split["rows"][key])
	var out: Array = []
	for family in families.get("families", []):
		var pts := float(sums.get(family["id"], 0.0))
		if absf(pts) >= SHOWN_PTS:
			out.append([String(family["id"]), pts])
	return out


# --- Shared by the charts, the list and the tiles ----------------------------------

## The families' colours in stacking order: the chart tokens, less the hue nearest the
## played nation's accent, so no family reads as "you are here".
static func family_colors() -> Array[Color]:
	var out := ChartStyle.series_for(UiTheme.accent())
	out.reverse()
	return out


## {id -> {shown, color, holds}} off the loader's table, in stacking order.
static func family_looks(families: Dictionary) -> Dictionary:
	var colors := family_colors()
	var out := {}
	for family in families.get("families", []):
		var id := String(family["id"])
		out[id] = {"shown": Strings.row_name("cause-families", family), "color": colors[mini(out.size(), colors.size() - 1)],
			"holds": Strings.t(String(HOLDS[id])) if HOLDS.has(id) else ""}
	return out


## What each family holds, for the legend. The table names families but does not
## describe them; one the data adds later has no sentence.
const HOLDS := {
	"time_in_office": "A new mandate's credit, then the wear of office",  # i18n: msgid
	"economy": "The economy (growth), inflation, unemployment",  # i18n: msgid
	"budget": "Public finances, taxes, pensions, health, education, defence, infrastructure, Europe",  # i18n: msgid
	"decisions": "Events, laws passed, your addresses, people's acts, pledges, the programme, diplomacy",  # i18n: msgid
	"street": "Unrest in the street, and what the limits cut",  # i18n: msgid
}


## A signed figure of points: "+2.4", a true minus sign, "·" for nothing.
static func figure(pts: float) -> String:
	if absf(pts) < SHOWN_PTS:
		return "·"
	return Num.fs(pts, 1).replace("-", "−")


## The figure behind its glyph, and the Label variation of its tone: up and down are
## never told by colour alone.
static func toned(pts: float) -> Array:
	if absf(pts) < SHOWN_PTS:
		return [figure(pts), UiTheme.CAPTION]
	var up := pts > 0.0
	return [glyph(up) + " " + figure(pts), UiTheme.GOOD_SMALL if up else UiTheme.BAD_SMALL]


static func glyph(up: bool) -> String:
	return "▲" if up else "▼"
