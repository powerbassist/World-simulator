extends RefCounted

## What an event's answer books, by voter group and by month (V5.3, the author's pick B for
## event choices: figures by group). Two doors over ONE helper, so they cannot disagree:
##
##   - apply(): the answer's own road. Events._resolve() applies a choice through it, and the
##     points it returns are what the history row keeps under "booked";
##   - of(): the read the event card paints from. Each choice goes through apply() on a copy
##     of the player's nation alone, so the live state is never written.
##
## THE POINTS ARE THE EVENTS LINE, NOTHING ELSE. A group's points are APPROVAL_SPAN times what
## the answer actually moved its "events" offset, after the offset's own clamp: the exact
## figure Opinion's "Events" row (bloc_causes' `direct:events`) gains. Two things a choice
## can do to opinion are deliberately not in them: the issue shift a money choice causes
## (spending and rates move issue satisfaction at once, and Opinion books that on the issue
## rows), and the cut the target's +-1 clamp and the approval band make (Opinion books that
## on its `clamp` row). Folding either in would give a figure no row of Opinion shows.
##
## A copy of the NATION, never of the world: the applier and Budget.recompute read the state
## and write only the nation (effect_tags.gd's booked() measured a whole-state copy at 33 ms
## a choice). An ownership bill is the one channel that writes outside the nation
## (Bills.adopt); no event carries one, and test_event_points.gd fails the day one does.

const OpinionK = preload("res://src/sim/opinion_constants.gd")
const Legislature = preload("res://src/sim/legislature.gd")
const Budget = preload("res://src/sim/budget.gd")

## The source an answer books under in ns.offset_by_source: Opinion's "Events" row.
const SOURCE := "events"
## The share of an answer's points a voter group has felt by `half_months` and `most_months`.
const HALF := 0.5
const MOST := 0.9
## The effect keys that are money to the treasury (effect_tags.gd's MONEY, same reading).
const MONEY := ["spending_pct_gdp", "tax_rates_pct", "other_revenue_pct_gdp"]


## Applies `effects` to `ns` through the one applier, under the events source, and returns
## {bloc: points} for every group the effects name: what each group's Events line moved, in
## approval points. A group at its offset bound moves less, or not at all (0.0, kept, so a
## reader can say the answer moved it nothing rather than leave it out).
static func apply(state, ns, effects: Dictionary, loader) -> Dictionary:
	var was: Dictionary = (ns.offset_by_source.get(SOURCE, {}) as Dictionary).duplicate()
	Legislature.apply_effects(state, ns, effects, loader, "events")  # SOURCE, spelled out: test_offsets_by_source reads the literal
	var now: Dictionary = ns.offset_by_source.get(SOURCE, {})
	var points := {}
	for bloc in effects.get("bloc_offset", {}):
		points[bloc] = OpinionK.APPROVAL_SPAN * (float(now.get(bloc, 0.0)) - float(was.get(bloc, 0.0)))
	return points


## What each choice of `event_id` would book for the player if answered now:
## {half_months, most_months, choices: {choice_id: {blocs: {bloc: points}, total: points,
## money: {key: {lever: EUR bn a year}}, sectors: {sector: burden moved}}}}, choices in
## content order; {} for an id content does not define or a game with no player. `total` is
## the national Events line's move, the groups weighted by size. `money` is effect_tags.gd's
## booked() shape ("" is the other revenue's lever); `sectors` the regulation burden each
## sector's register actually moved, after its clamp. Writes nothing.
static func of(state, loader, event_id: String) -> Dictionary:
	var player = state.player()
	var ev = null
	for candidate in loader.events:
		if String(candidate.id) == event_id:  # Events.event_by_id's first match; a preload of events.gd would be a cycle
			ev = candidate
			break
	if player == null or ev == null:
		return {}
	var choices := {}
	for choice in ev.choices:
		choices[String(choice.get("id", ""))] = _choice(state, loader, player, choice.get("effects", {}))
	return {"half_months": months_to_feel(HALF), "most_months": months_to_feel(MOST), "choices": choices}


## The months until a group has felt `share` of a move: approval closes the gap to its target
## by INERTIA_RATE a month (Opinion's tick), so after n months 1 - (1 - rate)^n is felt. The
## tick's own arithmetic, not a logarithm: at 0.25 nine tenths lands at month 9 by 0.0001.
static func months_to_feel(share: float) -> int:
	share = clampf(share, 0.0, 0.999)  # all of it is never felt: the gap only halves and halves
	if OpinionK.INERTIA_RATE <= 0.0:
		return -1  # approval never moves: nothing is ever felt
	var left := 1.0
	var months := 0
	while left > 1.0 - share:
		left *= 1.0 - OpinionK.INERTIA_RATE
		months += 1
	return months


static func _choice(state, loader, player, effects: Dictionary) -> Dictionary:
	var ns = player.duplicate_state()
	var burden: Dictionary = ns.regulation_burden.duplicate()
	var blocs := apply(state, ns, effects, loader)
	var total := 0.0
	for bloc in blocs:
		total += float(OpinionK.BLOC_SIZE.get(bloc, 0.0)) * float(blocs[bloc])
	var sectors := {}
	if effects.has("company"):
		var sector := String(effects["company"].get("sector", ""))
		sectors[sector] = float(ns.regulation_burden.get(sector, 0.0)) - float(burden.get(sector, 0.0))
	var money := {}
	for key in MONEY:
		if effects.has(key):
			money[key] = effects[key]
	if not money.is_empty():
		money = _money(state, loader, player, money)
	return {"blocs": blocs, "total": total, "money": money, "sectors": sectors}


## The money a year, EffectTags.booked()'s road to the figure: the money keys ALONE applied to their own
## copy, so a channel that also moves revenue (corruption, growth) cannot make the card and the inbox
## disagree. {key: {lever: EUR bn}}; "" is the other revenue's lever.
static func _money(state, loader, player, money: Dictionary) -> Dictionary:
	var ns = player.duplicate_state()
	Budget.recompute(state, ns)  # the baseline as booked() takes it: the applier recomputes only for spending and rates
	var spending: Dictionary = ns.spending_pct_gdp.duplicate()
	var revenue: Dictionary = ns.revenue_pct_gdp.duplicate()
	Legislature.apply_effects(state, ns, money, loader, "events")
	Budget.recompute(state, ns)  # the applier does not for the other revenue alone
	var of_gdp: float = ns.gdp_eur_bn / 100.0
	var out := {}
	for key in money:
		out[key] = {}
		for lever in (money[key] if money[key] is Dictionary else {"": 0.0}):
			var moved := 0.0
			if key == "spending_pct_gdp":
				moved = float(ns.spending_pct_gdp.get(lever, 0.0)) - float(spending.get(lever, 0.0))
			else:
				var line := "other" if lever == "" else String(lever)
				moved = float(ns.revenue_pct_gdp.get(line, 0.0)) - float(revenue.get(line, 0.0))
			out[key][lever] = moved * of_gdp
	return out
