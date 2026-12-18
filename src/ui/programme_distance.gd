extends RefCounted

## The programme figure in words (the author's call A on the blind play 11-28): the distance in the goal's own unit
## from the figure on the day of the choice, and no percentage. With no such figure (an offer not yet chosen, a row
## saved before it was kept), or a goal already met at it, it reads "now X · goal Y".
## split() is the one read behind the sentence, the Presidency lane's ruler and the top strip's cell.

const Programme = preload("res://src/sim/programme.gd")
const ProgrammeK = preload("res://src/sim/programme_constants.gd")
const PollNoise = preload("res://src/ui/poll_noise.gd")
const PollingPanel = preload("res://src/ui/polling_panel.gd")
const Num = preload("res://src/ui/num.gd")
const Strings = preload("res://src/ui/strings.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const Labels = preload("res://src/ui/labels.gd")

## The judged figure the player only ever sees as a poll.
const APPROVAL_FIELD := "overall_approval_pct"
## The one judged figure with a sign: a negative one is a surplus, said by its size (the author, 2026-11-28).
const DEFICIT_FIELD := "deficit_pct_gdp"

## A programme unit (programme_constants.gd UNITS) as [a figure's words, a difference's words]; a count is bare.
const UNIT_WORDS := {
	"%": ["%s%%", "%s pt"], "pct_gdp": ["%s%% of GDP", "%s pt"],  # i18n: msgid
	"t_co2e": ["%s t", "%s t"],  # i18n: msgid
}

## Where a figure stands between the start and the goal. NONE: no distance to draw (no start kept, or met at it).
enum Kind {NONE, IDLE, DONE, WRONG, MET, PAST}


## The figure the running entry `id` started from, NAN when none was kept.
static func start_of(ns, id: String) -> float:
	return float(_running(ns, id).get("start", NAN))


## The distance of entry `terms` in words, for the entry as the player sees its figure.
static func of(state, terms: Dictionary) -> String:
	var seen := read(state, terms)
	return words(terms, seen["start"], seen["now"])


## split() of the running figures. Approval is the poll at both ends, the choosing month's and today's: the poll noise
## is the game's own hiding, so no distance reads the true approval. An entry not running has no start.
static func read(state, terms: Dictionary) -> Dictionary:
	var ns = state.player()
	var row := _running(ns, String(terms["id"]))
	var start := float(row.get("start", NAN))
	var now := float(Programme.progress_of(ns, terms)["current_value"])
	if String(terms["current_value"]) == APPROVAL_FIELD:
		var poll := PollNoise.poll_id(state.year, state.month)
		now = PollNoise.displayed(poll, PollingPanel.HEADLINE_KEY, now)
		if not is_nan(start):
			start = PollNoise.displayed(poll - int(row["months_live"]), PollingPanel.HEADLINE_KEY, start)
	return split(terms, start, now)


static func _running(ns, id: String) -> Dictionary:
	for row in ns.programme:
		if String(row["entry_id"]) == id and String(row["status"]) == ProgrammeK.STATUS_ACTIVE:
			return row
	return {}


## `start` and `now` as the player sees them. done / wrong / past are distances in the goal's unit.
static func split(terms: Dictionary, start: float, now: float) -> Dictionary:
	var goal := float(terms["goal_value"])
	var way := -1.0 if String(terms["progressbar"]) == ProgrammeK.PROGRESS_DIRECTIONS[1] else 1.0
	var places := 0 if String(terms.get("unit", "")) == "terms" else 2
	var half := 0.5 * pow(10.0, -places)  # under half the last printed digit nothing shows
	var out := {"kind": Kind.NONE, "start": start, "now": now, "goal": goal, "places": places,
		"unit": String(terms.get("unit", "")), "field": String(terms.get("current_value", "")),
		"signed": String(terms.get("current_value", "")) == DEFICIT_FIELD,
		"span": 0.0, "done": 0.0, "wrong": 0.0, "past": 0.0}
	var span := (goal - start) * way
	if is_nan(start) or span < half:
		return out
	var moved := (now - start) * way
	out["span"] = span
	out["done"] = clampf(moved, 0.0, span)
	if -moved >= half:
		out["kind"] = Kind.WRONG
		out["wrong"] = -moved
	elif moved < half:
		out["kind"] = Kind.IDLE
	elif moved < span - half:
		out["kind"] = Kind.DONE
	elif moved < span + half:
		out["kind"] = Kind.MET
	else:
		out["kind"] = Kind.PAST
		out["past"] = moved - span
	return out


## A figure of a split() read as the player reads it. `short` leaves a share's "of GDP" to the figure beside it.
static func figure(seen: Dictionary, value: float, short := false) -> String:
	if short and String(seen["unit"]) == "pct_gdp":
		seen = seen.merged({"unit": "%"}, true)
	var places := int(seen["places"])
	if bool(seen["signed"]):
		if Num.reads_surplus(value, places):
			return Strings.t("surplus %s") % _in_unit(seen, Num.f(-value, places), 0)
		value = maxf(value, 0.0)  # never "-0.00"
	return _in_unit(seen, Num.f(value, places), 0)


static func _in_unit(seen: Dictionary, text: String, form: int) -> String:
	var unit := String(seen["unit"])
	return Strings.t(UNIT_WORDS[unit][form]) % text if UNIT_WORDS.has(unit) else text


## `start` and `now` as the player sees them, the judged figure named first (blind play 11-30: "5.05" of what).
static func words(terms: Dictionary, start: float, now: float) -> String:
	var seen := split(terms, start, now)
	if seen["kind"] == Kind.NONE:
		return named_standing(seen)
	var said := [_name(seen), figure(seen, start), figure(seen, seen["goal"]), _number(seen, "done"), _distance(seen, "span")]
	if seen["kind"] != Kind.WRONG:
		return Strings.t("%s %s to %s: %s of %s done") % said
	return Strings.t("%s %s to %s: %s of %s done, now %s the wrong way") % (said + [_distance(seen, "wrong")])


## Where a figure with no distance stands, the judged figure named first.
static func named_standing(seen: Dictionary) -> String:
	return Strings.t("%s now %s · goal %s") % [_name(seen), figure(seen, seen["now"]), figure(seen, seen["goal"])]


static func _name(seen: Dictionary) -> String:
	return Labels.programme_field(String(seen["field"]))


## The status words of a read, {text, tone}, the headline last (the strip prints that one alone). A moved figure
## carries a glyph beside its words, never colour alone; the triangle is the way the figure itself went (pick A).
static func parts(seen: Dictionary) -> Array:
	if seen["kind"] == Kind.NONE:
		return [_part(_standing(seen), PanelKit.Tone.PLAIN)]
	var done := Strings.t("%s of %s done") % [_number(seen, "done"), _distance(seen, "span")]
	var arrow := "▲ " if float(seen["now"]) > float(seen["start"]) else "▼ "
	match seen["kind"]:
		Kind.DONE:
			return [_part(arrow + done, PanelKit.Tone.GOOD)]
		Kind.WRONG:
			return [_part(done, PanelKit.Tone.PLAIN),
				_part(arrow + Strings.t("%s wrong way") % _distance(seen, "wrong"), PanelKit.Tone.BAD)]
		Kind.MET:
			return [_part(done, PanelKit.Tone.PLAIN), _part("✓ " + Strings.t("at the goal"), PanelKit.Tone.GOOD)]
		Kind.PAST:
			return [_part(done, PanelKit.Tone.PLAIN),
				_part(arrow + Strings.t("%s past the goal") % _distance(seen, "past"), PanelKit.Tone.GOOD)]
	return [_part(done, PanelKit.Tone.PLAIN)]


static func _part(text: String, tone: int) -> Dictionary:
	return {"text": text, "tone": tone}


## A difference in the goal's unit: points for a rate or a share.
static func _distance(seen: Dictionary, key: String) -> String:
	return _in_unit(seen, _number(seen, key), 1)


static func _number(seen: Dictionary, key: String) -> String:
	return Num.f(absf(float(seen[key])), int(seen["places"]))


static func _standing(seen: Dictionary) -> String:
	return Strings.t("now %s · goal %s") % [figure(seen, seen["now"]), figure(seen, seen["goal"])]
