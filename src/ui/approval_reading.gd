extends RefCounted

## What the approval card draws (approval causes, option A): today's poll, where the causes
## pull opinion, what each cause stands at now and over the last year, and where each leads.
## A pure, read-only query over GameState.
##
## The causes are read from the history alone (Opinion.causes_of), never run again here: the
## card shows the month as it closed. A month saved before the split has none and is skipped,
## not drawn as a month of zeros.

const Labels = preload("res://src/ui/labels.gd")
const Num = preload("res://src/ui/num.gd")
const Opinion = preload("res://src/sim/opinion.gd")
const OpinionK = preload("res://src/sim/opinion_constants.gd")
const PollNoise = preload("res://src/ui/poll_noise.gd")
const Strings = preload("res://src/ui/strings.gd")
const TermReads = preload("res://src/ui/term_reads.gd")
const Trends = preload("res://src/ui/trends.gd")

## The causes shown unfolded.
const TOP := 3
## A cause under this prints as 0.0 and is not listed; the fold's figure still carries it.
const LEAST := 0.05
## How far the pull must stand from the poll before the headline says up or down.
const HOLDS_WITHIN := 0.5

## A row's name by its key; time in office, the issues and an unknown source are read below.
const NAMES := {
	"competence": "Your record", "programme": "Programme delivered", "unrest": "The street",  # i18n: msgid
	"clamp": "At the limit", "direct:start": "Where you started", "direct:acts": "People's acts",  # i18n: msgid
	"direct:addresses": "Your addresses", "direct:laws": "Laws passed", "direct:events": "Events",  # i18n: msgid
	"direct:earlier": "Before records began", "direct:bound": "Held at the limit",  # i18n: msgid
	"direct:programme": "Programme choices", "direct:units": "New services",  # i18n: msgid
	"direct:diplomacy": "Diplomacy", "direct:campaign": "Campaign actions", "direct:firms": "Companies",  # i18n: msgid
	"direct:energy": "Energy", "direct:investment": "Investment", "direct:pledges": "Pledges",  # i18n: msgid
	"direct:projects": "Public works", "direct:referendum": "Referendum",  # i18n: msgid
	"direct:region_funds": "Regional funds", "direct:government": "Your government",  # i18n: msgid
}
## The issues the Economy page moves; every other issue is a line of the budget.
const ECONOMY := ["issue:growth", "issue:jobs", "issue:inflation"]  # i18n: ok row keys
## Row key -> the window that acts on it; an issue's is way()'s own rule. "street" is Society's
## own section, not its top (briefing_driver.open_door).
const CAUSE_DOORS := {  # i18n: ok row keys and window ids
	"unrest": "street", "programme": "overview", "direct:programme": "overview", "direct:laws": "legislature",
	"direct:campaign": "campaign", "direct:pledges": "campaign", "direct:diplomacy": "diplomacy",
	"direct:energy": "energy", "direct:firms": "companies", "direct:projects": "projects",
	"direct:region_funds": "region",
}
## Row key -> why it has no door. Any other `direct` row is a decision already taken.
const NOTES := {
	"direct:start": "came with the office", "competence": "since you took office",  # i18n: msgid
	"clamp": "opinion's limit", "direct:bound": "opinion's limit",  # i18n: msgid
}
## Window id -> the door's words and where it leads.
const DOORS := {
	"economy": ["Economy ›", "Opens Economy"],  # i18n: msgid
	"finances": ["Books ›", "Opens Finances › Books"],  # i18n: msgid
	"street": ["Street ›", "Goes to what calms the street"],  # i18n: msgid
	"legislature": ["Bills ›", "Opens Parliament"],  # i18n: msgid
	"overview": ["Presidency ›", "Opens Presidency › Overview"],  # i18n: msgid
	"campaign": ["Campaign ›", "Opens Opinion › Campaign"],  # i18n: msgid
	"diplomacy": ["Diplomacy ›", "Opens Diplomacy"],  # i18n: msgid
	"energy": ["Energy ›", "Opens Energy"],  # i18n: msgid
	"companies": ["Sectors ›", "Opens Sectors › Overview"],  # i18n: msgid
	"projects": ["Works ›", "Opens Finances › Public Works"],  # i18n: msgid
	"region": ["Regions ›", "Opens Regions"],  # i18n: msgid
}


## {poll, change (this month's move in the poll, NAN without two), compared (a split exists),
## target, pull (the target less the neutral 50), headline, top, rest (rows, largest first),
## fold (what the rest show: the printed pull less the printed top), months ([year, month],
## oldest first, one per point of a row's trace)}. A row is {key, name, value, trace, door
## (window id, "" for none), text, tip}.
static func read(state) -> Dictionary:
	var out := {"poll": TermReads.approval_now(state), "change": Trends.approval_delta(state, 1),
		"compared": false, "target": NAN, "pull": NAN, "headline": "", "top": [], "rest": [], "fold": 0.0, "months": []}
	var past: Array = TermReads.past(state)
	if past.is_empty() or Opinion.causes_of(past[-1]).is_empty():
		return out
	var splits: Array = []
	for entry in past:
		var split := Opinion.causes_of(entry)
		if not split.is_empty():
			splits.append(split["rows"])
			(out["months"] as Array).append([int(entry.get("year", 0)), int(entry.get("month", 1))])
	var now := Opinion.causes_of(past[-1])
	var rows: Dictionary = now["rows"]
	out["compared"] = true
	out["target"] = float(now["target"])
	out["pull"] = float(now["target"]) - float(rows.get("neutral", 0.0))
	out["headline"] = headline(out["poll"], out["target"])
	var keys := rows.keys().filter(func(k: String) -> bool: return k != "neutral" and absf(float(rows[k])) >= LEAST)
	keys.sort_custom(func(a: String, b: String) -> bool:
		var left := absf(float(rows[a]))
		var right := absf(float(rows[b]))
		return a < b if left == right else left > right)
	var fold := snappedf(out["pull"], 0.1)
	for i in keys.size():
		var key: String = keys[i]
		var value := float(rows[key])
		var trace := PackedFloat64Array()
		for month_rows in splits:
			trace.append(float((month_rows as Dictionary).get(key, 0.0)))
		var row := {"key": key, "name": row_name(key, value), "value": value, "trace": trace}
		row.merge(way(key, value))
		(out["top" if i < TOP else "rest"] as Array).append(row)
		if i < TOP:
			fold -= snappedf(value, 0.1)
	out["fold"] = fold
	return out


static func row_name(key: String, value: float) -> String:
	if key == "time_in_office":
		return Strings.t("New mandate") if value >= 0.0 else Strings.t("Wear of office")
	if key.begins_with("issue:"):
		var issue := key.trim_prefix("issue:")
		if OpinionK.ISSUE_LABEL.has(issue):
			return Strings.t(OpinionK.ISSUE_LABEL[issue])
		return Labels.tax(issue.trim_prefix("tax_"))
	return Strings.t(NAMES.get(key, "Other causes"))  # i18n: msgid


## Where a cause leads: {door, text, tip}. With no door the text says why there is none.
static func way(key: String, value: float) -> Dictionary:
	var door: String = CAUSE_DOORS.get(key, "")
	if key.begins_with("issue:"):
		door = "economy" if key in ECONOMY else "finances"
	if not door.is_empty():
		return {"door": door, "text": Strings.t(DOORS[door][0]), "tip": Strings.t(DOORS[door][1])}
	var note := ""
	if key == "time_in_office":
		note = Strings.t("passes by itself") if value >= 0.0 else Strings.t("comes with time")
	elif NOTES.has(key):
		note = Strings.t(NOTES[key])  # i18n: msgid
	elif key.begins_with("direct"):
		note = Strings.t("already happened")
	return {"door": "", "text": note, "tip": ""}


## Points to one decimal, with a true minus; a figure that prints as zero has no sign.
static func points_text(value: float) -> String:
	var size := Num.f(absf(value), 1)
	if absf(snappedf(value, 0.1)) < LEAST:
		return size
	return ("+" if value > 0.0 else "−") + size


## The poll against where the causes pull.
static func headline(poll: float, target: float) -> String:
	if target > poll + HOLDS_WITHIN:
		return Strings.t("Polls say %s. The causes pull opinion up, toward %s.") % [Num.f(poll, 0), Num.f(target, 0)]
	if target < poll - HOLDS_WITHIN:
		return Strings.t("Polls say %s. The causes pull opinion down, toward %s.") % [Num.f(poll, 0), Num.f(target, 0)]
	return Strings.t("Polls say %s, and the causes hold it there.") % Num.f(poll, 0)
