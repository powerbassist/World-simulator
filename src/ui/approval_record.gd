extends RefCounted

## What the Society screen reads off the history (V5.3, approval causes option C, "The
## record"): one record a month for the last two years (the published poll, where the
## causes pulled, the five families, a vote), the month's list, and the bloc tiles.
## Pure reads; nothing here is stored. A cause's name and door are ApprovalReading's,
## the approval card's: one table of words for both.
##
## The causes are exact points (the author's call R1) and the pull is their target;
## `approval` and `lag` of a split are never read, being the figure the poll hides.
## A month is read off its history entry only: Opinion.causes() is exact just after
## the Opinion step, so today comes from the entry that step wrote.

const Opinion = preload("res://src/sim/opinion.gd")
const K = preload("res://src/sim/opinion_constants.gd")
const ApprovalReading = preload("res://src/ui/approval_reading.gd")
const PollNoise = preload("res://src/ui/poll_noise.gd")
const ChartStyle = preload("res://src/ui/chart_style.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const Strings = preload("res://src/ui/strings.gd")
const Num = preload("res://src/ui/num.gd")

const HEADLINE_KEY := "overall"
## The months both charts show, whatever the term (the parent's ruling: never the term).
const WINDOW := 24
## Under this many points a cause is not printed: it would read as 0.0.
const SHOWN_PTS := 0.05
## A family names its biggest causes and counts the rest.
const CAUSES_SHOWN := 3
const BLOC_MONTHS := 6
## R2: a change is toned only past two polls' margins; inside them it can be noise.
const BAND_PTS := 2.0 * PollNoise.NOISE_MAX_PCT

# --- The months ----------------------------------------------------------------

## The last WINDOW months, oldest first, fewer while the game is younger, the one it
## opened in included: {id, year, month, opening, vote, recorded, poll, pull,
## families {id -> points}, rows}. `poll` and `pull` are NAN where the month has none.
static func months(state, families: Dictionary) -> Array:
	var history: Array = state.history
	var out: Array = []
	# The month a game opens in closes no month: it has no history entry.
	if history.size() < WINDOW:
		var now := PollNoise.poll_id(state.year, state.month)
		var blank := _blank(now if history.is_empty() else _id_of(history[0]) - 1)
		blank["opening"] = true
		if blank["id"] == now:
			blank["poll"] = PollNoise.displayed(now, HEADLINE_KEY, float(state.player().overall_approval_pct))
		out.append(blank)
	for entry in history.slice(maxi(history.size() - WINDOW, 0)):
		out.append(_month(entry, families))
	var votes := vote_ids(state)
	for record in out:
		record["vote"] = record["id"] in votes
	return out


## The months a national vote was counted, as far as the state keeps them: the last
## verdict on the player's office (months_in_term starts again then) and the last
## assembly election. An earlier vote of the same kind is not recorded anywhere.
static func vote_ids(state) -> Array:
	var ns = state.player()
	var out: Array = []
	if int(ns.terms_served) > 0:
		out.append(PollNoise.poll_id(state.year, state.month) - int(ns.months_in_term))
	if not ns.last_election.is_empty():
		out.append(PollNoise.poll_id(int(ns.last_election["year"]), int(ns.last_election["month"])))
	return out


static func _id_of(entry: Dictionary) -> int:
	return PollNoise.poll_id(int(entry.get("year", 0)), int(entry.get("month", 0)))


static func _blank(id: int) -> Dictionary:
	@warning_ignore("integer_division")
	var year := (id - 1) / 12
	return {"id": id, "year": year, "month": id - year * 12, "opening": false, "vote": false, "recorded": false,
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
## [{key, pts, shown, door, text, tip}], rest, rest_pts, single}. A family whose one
## printed cause is all that moved it is `single`: one line, the cause's name on it.
## `rest` counts every other row that moved it, those too small to print included,
## unless all of those together still print as nothing.
static func blocks(record: Dictionary, families: Dictionary) -> Array:
	var out: Array = []
	for family in families.get("families", []):
		var causes: Array = []
		var sum := 0.0
		var rest := 0
		var rest_pts := 0.0
		for key in record.get("rows", {}):
			if Opinion.family_of(families, key) != String(family["id"]):
				continue
			var pts := float(record["rows"][key])
			sum += pts
			if absf(pts) >= SHOWN_PTS:
				var cause := {"key": key, "pts": pts, "shown": ApprovalReading.row_name(key, pts)}
				cause.merge(ApprovalReading.way(key, pts))
				causes.append(cause)
			elif not is_zero_approx(pts):
				rest += 1
				rest_pts += pts
		if causes.is_empty() and absf(sum) < SHOWN_PTS:
			continue
		causes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return absf(a["pts"]) > absf(b["pts"]))
		for cause in causes.slice(CAUSES_SHOWN):
			rest += 1
			rest_pts += float(cause["pts"])
		if causes.size() <= CAUSES_SHOWN and absf(rest_pts) < SHOWN_PTS:
			rest = 0  # crumbs adding to nothing are no line
		out.append({"family": String(family["id"]), "pts": sum, "causes": causes.slice(0, CAUSES_SHOWN),
			"rest": rest, "rest_pts": rest_pts, "single": causes.size() == 1 and rest == 0})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return absf(a["pts"]) > absf(b["pts"]))
	return out


# --- The bloc tiles --------------------------------------------------------------

## One tile a bloc: {id, share, now, change, tone, families [[id, points]]}. `now`
## and `change` are polls (never the truth); `change` is NAN with no poll BLOC_MONTHS
## back, `tone` 0 inside BAND_PTS. `families` are today's pulls on that bloc, every
## family in the stacking order (a row's place says which), empty where today has no
## record.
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
	if split.is_empty():
		return []
	var sums := {}
	for key in split["rows"]:
		var family := Opinion.family_of(families, key)
		if family != "":
			sums[family] = float(sums.get(family, 0.0)) + float(split["rows"][key])
	return families.get("families", []).map(
		func(family: Dictionary) -> Array: return [String(family["id"]), float(sums.get(family["id"], 0.0))])


# --- Shared by the charts, the list and the tiles ----------------------------------

## The families' colours in stacking order: the chart tokens, less the hue nearest the
## played nation's accent, so no family reads as "you are here".
static func family_colors() -> Array[Color]:
	var out := ChartStyle.series_for(UiTheme.accent())
	out.reverse()
	return out


## {id -> {shown, color, holds}} off the loader's table, in stacking order. `months`
## add the causes this game has booked to what each family holds.
static func family_looks(families: Dictionary, months: Array = []) -> Dictionary:
	var colors := family_colors()
	var holds := _holds(families, months)
	var out := {}
	for family in families.get("families", []):
		var id := String(family["id"])
		out[id] = {"shown": Strings.row_name("cause-families", family), "color": colors[mini(out.size(), colors.size() - 1)],
			"holds": ", ".join(PackedStringArray(holds.get(id, [])))}
	return out


## {family id -> its causes' own words}: the rows the table names, every issue the sim
## weighs and the rows these months booked, each under the family the table gives it.
static func _holds(families: Dictionary, months: Array) -> Dictionary:
	var keys: Array = []
	for family in families.get("families", []):
		keys.append_array(family.get("rows", []))
	for issue in K.ISSUE_KEYS:
		keys.append("issue:%s" % issue)
	for record in months:
		keys.append_array(record["rows"].keys())
	var unnamed := ApprovalReading.row_name("", 0.0)  # a kind ("direct") is no cause of its own
	var out := {}
	for key in keys:
		var said: Array = out.get_or_add(Opinion.family_of(families, key), [])
		for credit in [1.0, -1.0]:  # time in office is a credit, then a wear
			var words := ApprovalReading.row_name(key, credit)
			if words != unnamed and not words in said:
				said.append(words)
	return out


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
