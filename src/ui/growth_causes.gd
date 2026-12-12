extends RefCounted

## What the Economy screen's "what drives growth" block says (the author's pick C):
## the sim's own growth terms (history's `growth_terms`) in the player's words, in
## three families by whose they are, with how far each moved over the picked span
## and how far it holds growth now. Read off history alone: no second formula
## (Economy.growth_causes does the subtraction) and no copy of the world.

const Economy = preload("res://src/sim/economy.gd")
const Strings = preload("res://src/ui/strings.gd")
const ChartStyle = preload("res://src/ui/chart_style.gd")
const AccentRule = preload("res://src/ui/accent_rule.gd")
const Num = preload("res://src/ui/num.gd")

const FAMILIES := ["yours", "out", "knock"]
## Under half the last printed digit a figure prints as zero.
const ZERO := 0.005
## A cause is "moving back" only past rounding.
const BACK := 0.004
## Where each other family starts in ChartStyle.CATEGORICAL (ochre, violet), and how
## near the accent, or the other family, a hue may not come.
const SLOTS := {"out": 3, "knock": 5}
const NEAR_DEGREES := 30.0
## N4 (the Economy spec, section 5): the smallest cause, in points a year, the lead sentence names.
const NAMED := 0.05

## term -> its family, the screen its door opens ("" for none: the player has no
## lever there; Diplomacy opens with no nation picked and no verb), its name, and its name while it moves back toward zero. Whole
## sentences, never a name plus a suffix. "trend" is the base the rest sit on.
const TERMS := {
	"trend": ["base", "finances", "Long-run trend", ""],  # i18n: msgid
	"demand": ["yours", "finances", "Your budget", "Your budget, wearing off"],  # i18n: msgid
	"firm": ["yours", "companies", "Your aid to firms", "Your aid to firms, wearing off"],  # i18n: msgid
	"regulation": ["yours", "companies", "Your rules on firms", "Your rules on firms, easing"],  # i18n: msgid
	"process": ["yours", "companies", "Nationalisations under way", "Nationalisations under way, easing"],  # i18n: msgid
	"energy": ["yours", "energy", "Energy", "Energy, easing"],  # i18n: msgid
	"cycle": ["out", "", "Business cycle", "Business cycle, easing"],  # i18n: msgid
	"external": ["out", "", "Trading partners", "Trading partners, easing"],  # i18n: msgid
	"coercion": ["out", "", "Sanctions against you", "Sanctions against you, easing"],  # i18n: msgid
	"gap": ["knock", "", "Catch-up", "Catch-up, easing"],  # i18n: msgid
	"unrest": ["knock", "society", "Strikes", "Strikes, easing"],  # i18n: msgid
	"inflation": ["knock", "", "High prices", "High prices, easing"],  # i18n: msgid
	"clamp": ["knock", "", "Growth limit", ""],  # i18n: msgid
}
## The gap's name while output is above its potential and it pulls growth down.
const COOLING := ["Cooling off", "Cooling off, easing"]  # i18n: msgid
## A term the sim has and this table does not yet: still a row, so the table still adds up.
const UNKNOWN := ["knock", "", "Another cause", ""]  # i18n: msgid


## {} when the last month carries no terms. Otherwise {since: the entry the span
## starts at ({} with nothing to compare), now: the last entry, trend: row,
## families: [{id, rows, moved, now}], growth: {moved, now}}. A row is {term, name,
## moved, now, door}; `moved` is NAN with nothing to compare. A family's sums count
## every term of it, the ones too small for a row included.
static func model(history: Array, span: String, months_in_term: int) -> Dictionary:
	if history.is_empty() or (history[-1] as Dictionary).get("growth_terms", {}).is_empty():
		return {}
	var entry: Dictionary = history[-1]
	var since := _since(history, span, months_in_term)
	var changes := {}
	for cause in Economy.growth_causes(since, entry):
		changes[cause["term"]] = float(cause["change"])
	var terms: Dictionary = (entry["growth_terms"] as Dictionary).duplicate()
	var old: Dictionary = since.get("growth_terms", {})
	terms.merge(old)
	var families := {}
	for id in FAMILIES:
		families[id] = {"id": id, "rows": [], "moved": NAN if since.is_empty() else 0.0, "now": 0.0}
	var trend := {}
	for term in terms:
		var look: Array = TERMS.get(term, UNKNOWN)
		var now := float(entry["growth_terms"].get(term, 0.0))
		var moved: float = NAN if since.is_empty() else float(changes.get(term, 0.0))
		var row := {"term": term, "name": _name(term, now, float(old.get(term, 0.0))), "moved": moved, "now": now, "door": look[1]}
		if term == "trend":
			trend = row
			continue
		var family: Dictionary = families[look[0]]
		family["now"] += now
		if not since.is_empty():
			family["moved"] += moved
		if absf(now) >= ZERO or (not since.is_empty() and absf(moved) >= ZERO):
			family["rows"].append(row)
	for id in FAMILIES:
		families[id]["rows"].sort_custom(func(a, b) -> bool: return absf(a["now"]) > absf(b["now"]))
	var growth := float(entry.get("growth_annual_pct", 0.0))
	return {"since": since, "now": entry, "trend": trend, "families": families.values(),
		"growth": {"moved": NAN if since.is_empty() else growth - float(since.get("growth_annual_pct", 0.0)), "now": growth}}


## The entry the span starts at: last month's; the last one of the year before ("This
## year"); the month the term began. A start with no terms (a save from before them)
## moves up to the oldest month of the span that has them; {} when only this one does.
static func _since(history: Array, span: String, months_in_term: int) -> Dictionary:
	var last := history.size() - 1
	var from := last - 1
	if span == "term":
		from = last - months_in_term
	elif span == "year":
		while from > 0 and int(history[from].get("year", 0)) >= int(history[last].get("year", 0)):
			from -= 1
	for i in range(maxi(from, 0), last):
		if not (history[i] as Dictionary).get("growth_terms", {}).is_empty():
			return history[i]
	return {}


## The sentence the growth sheet opens on: growth against its trend (no gap figure: two printed figures and a third that
## is their rounded difference never add up on screen), then the largest drag and the largest lift once each is
## NAMED-sized, by its plain name and the figure the table prints for it. Whole sentences, one form per case. "" with no
## terms. "At its trend" is growth and trend printing the same (ZERO), the rule `points()` already holds.
static func lead(model: Dictionary) -> String:
	if model.is_empty():
		return ""
	var growth := float(model["growth"]["now"])
	var trend := float((model["trend"] as Dictionary).get("now", 0.0))
	var gap := growth - trend
	var says := _signed(growth)
	var first: String = Strings.t("Growth is %s%%, at its trend.") % says
	if gap <= -ZERO:
		first = Strings.t("Growth is %s%%, under its trend of %s%%.") % [says, _signed(trend)]
	elif gap >= ZERO:
		first = Strings.t("Growth is %s%%, over its trend of %s%%.") % [says, _signed(trend)]
	var drag := ""
	var lift := ""
	var worst := -NAMED
	var best := NAMED
	for family in model["families"]:
		for row in family["rows"]:
			var now := float(row["now"])
			if now <= worst:
				worst = now
				drag = "%s (%s)" % [_plain_name(String(row["term"]), now), points(now)]
			elif now >= best:
				best = now
				lift = "%s (%s)" % [_plain_name(String(row["term"]), now), points(now)]
	if drag != "" and lift != "":
		return first + " " + Strings.t("Drag: %s. Lift: %s.") % [drag, lift]
	if drag != "":
		return first + " " + Strings.t("Drag: %s.") % drag
	if lift != "":
		return first + " " + Strings.t("Lift: %s.") % lift
	return first


static func _signed(value: float) -> String:
	return Num.f(value, 2).replace("-", "\u2212")


## A term's line name on Economy, as the player reads it ("Your rules on firms"): the one way to quote it elsewhere.
static func line_name(term: String) -> String:
	return Strings.t(String((TERMS.get(term, UNKNOWN) as Array)[2]))


## A term's name without its "easing": a sentence that quotes a size says the size, not what the cause is doing.
static func _plain_name(term: String, now: float) -> String:
	var name: String = COOLING[0] if term == "gap" and now < 0.0 else String((TERMS.get(term, UNKNOWN) as Array)[2])
	return Strings.t(name)


static func _name(term: String, now: float, before: float) -> String:
	var look: Array = TERMS.get(term, UNKNOWN)
	var names := [look[2], look[3]]
	if term == "gap" and now < 0.0:
		names = COOLING
	var back: bool = names.size() > 1 and names[1] != "" and before * now > 0.0 and absf(now) < absf(before) - BACK
	return Strings.t(String(names[1] if back else names[0]))


## The last `count` months with terms, for the columns: {month, year, vote, growth,
## trend, up: {family: pts}, down: {family: pts}} -- a family's causes above the trend
## and below it apart, so a month's two never cancel inside one block.
static func months(history: Array, count: int) -> Array:
	var out: Array = []
	for i in range(history.size() - 1, -1, -1):
		var entry: Dictionary = history[i]
		var terms: Dictionary = entry.get("growth_terms", {})
		if terms.is_empty() or out.size() == count:
			continue
		var up := {}
		var down := {}
		for term in terms:
			if term == "trend":
				continue
			var family := String(TERMS.get(term, UNKNOWN)[0])
			var side := up if float(terms[term]) > 0.0 else down
			side[family] = float(side.get(family, 0.0)) + float(terms[term])
		out.push_front({"month": int(entry.get("month", 1)), "year": int(entry.get("year", 0)), "vote": false,
			"growth": float(entry.get("growth_annual_pct", 0.0)), "trend": float(terms.get("trend", 0.0)), "up": up, "down": down})
	return out


## Points a year, signed, with a true minus; a figure that prints as zero has no sign.
static func points(value: float) -> String:
	if absf(value) < ZERO:
		return Num.f(0.0, 2)
	return Num.fs(value, 2).replace("-", "−")


## {yours, out, knock}: the player's own wears the accent's fill (identity); the two
## others take ochre and violet, each moving on along ChartStyle.CATEGORICAL while it
## stands within NEAR_DEGREES of the accent or of the family before it. A rule over
## hues, never over a nation.
static func family_colours(accent: Color) -> Dictionary:
	var out := {"yours": AccentRule.fill(accent)}
	var taken: Array = [accent.h * 360.0]
	for family in SLOTS:
		# Its own slot stands when every hue is too near: a family is never left without a colour.
		out[family] = ChartStyle.CATEGORICAL[SLOTS[family]]
		for step in ChartStyle.CATEGORICAL.size():
			var colour: Color = ChartStyle.CATEGORICAL[(int(SLOTS[family]) + step) % ChartStyle.CATEGORICAL.size()]
			if taken.all(func(hue: float) -> bool: return AccentRule.hue_distance(colour.h * 360.0, hue) >= NEAR_DEGREES):
				out[family] = colour
				taken.append(colour.h * 360.0)
				break
	return out
