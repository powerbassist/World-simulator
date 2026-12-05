extends RefCounted

## What an event's choice DOES, in a few short tags -- V5.3 screen 3 (gate H7, "decision
## popup is unclear": three buttons, and nothing said what any of them cost). A tag is a
## status-toned phrase in the briefing's own words (briefing_effects.gd: a bloc offset under
## 0.05 is "slightly", from 0.15 "clearly"); the tone is never alone, since the phrase says
## which way it went and the card draws a glyph with it.
##
## Every key an event's `effects` can carry is worded here (WORDED); the test sweeps
## data/events and fails on a key this file does not know, because a choice whose cost is
## corruption or a sector burden must not read as bloc tags alone. A key it does not know
## still draws ONE neutral "Other effects" tag rather than nothing.
##
## A choice that moves money says how much a year (G11): booked() reads it off the sim's own applier on a copy, and a
## money tag is never folded into "+N". Without `booked` (or where the line cannot move) the tag keeps its words alone.

const Strings = preload("res://src/ui/strings.gd")
const Labels = preload("res://src/ui/labels.gd")
const BriefingEffects = preload("res://src/ui/briefing_effects.gd")
const EffectsStrip = preload("res://src/ui/effects_strip.gd")
const Budget = preload("res://src/sim/budget.gd")
const Legislature = preload("res://src/sim/legislature.gd")

## At most this many tags a choice, the rest folded into one "+N"; money tags are kept past it.
const TAG_MAX := 4
## The blocs a choice shows before its other effects take a slot: the two it moves most.
const BLOCS_FIRST := 2

## The effect keys this file words: key -> the subkeys it words (an empty list: the key itself).
const WORDED := {
	"bloc_offset": ["pensioners", "business", "students", "workers", "urban", "rural"],
	"society": ["corruption", "migration", "settlement", "press_freedom", "judicial_independence"],
	"spending_pct_gdp": ["health", "education", "defence", "pensions", "infrastructure"],
	"tax_rates_pct": ["income", "vat"],
	"other_revenue_pct_gdp": [],
	"company": ["sector", "burden"],
}


## The effect keys that are money to the treasury.
const MONEY := ["spending_pct_gdp", "tax_rates_pct", "other_revenue_pct_gdp"]


## What `choice` would book a year if answered now, in EUR bn: {key: {lever: bn}} ("" is the other revenue's lever),
## {} for a choice with no money. The applier's own road, so floors and bands hold, on a copy of the player's nation
## alone: the applier and recompute read the state and write the nation, and a whole-state copy cost 33 ms a choice.
static func booked(state, loader, choice: Dictionary) -> Dictionary:
	var effects: Dictionary = choice.get("effects", {})
	var money := {}
	for key in MONEY:
		if effects.has(key):
			money[key] = effects[key]
	if money.is_empty():
		return {}
	var ns = state.player().duplicate_state()
	Budget.recompute(state, ns)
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


## [{text, tone (1 good, -1 bad, 0 neither), money?}]: the blocs it moves most, then its money, then the rest.
static func of(choice: Dictionary, money := {}) -> Array[Dictionary]:
	var effects: Dictionary = choice.get("effects", {})
	var all: Array[Dictionary] = []
	var blocs: Dictionary = effects.get("bloc_offset", {})
	var ordered: Array = blocs.keys()
	ordered.sort_custom(func(a, b): return absf(float(blocs[a])) > absf(float(blocs[b])))
	var rest: Array[Dictionary] = []
	for key in effects:
		if key == "bloc_offset":
			continue
		rest.append_array(_others(key, effects[key], money.get(key, {})))
	var sums := rest.filter(func(t: Dictionary) -> bool: return t.has("money"))
	rest.assign(sums + rest.filter(func(t: Dictionary) -> bool: return not t.has("money")))
	for i in ordered.size():
		if i < BLOCS_FIRST or rest.is_empty() and i < TAG_MAX:
			var d := float(blocs[ordered[i]])
			all.append({"text": BriefingEffects._offset_words(String(ordered[i]), d), "tone": 1 if d > 0.0 else -1})
	all.append_array(rest)
	var keep := TAG_MAX - 1
	for i in all.size():
		if all[i].has("money"):
			keep = maxi(keep, i + 1)
	if all.size() > TAG_MAX and all.size() - keep > 1:
		var kept: Array[Dictionary] = []
		kept.assign(all.slice(0, keep))
		kept.append({"text": "+%d" % (all.size() - keep), "tone": 0})
		return kept
	return all


## The money tags' words, one a line, for the page button's hover; "" for a choice with no money.
static func hover(tags: Array) -> String:
	return "\n".join(tags.filter(func(t: Dictionary) -> bool: return t.has("money")).map(func(t: Dictionary) -> String: return t["text"]))


static func _money(text: String) -> Dictionary:
	return {"text": text, "tone": 0, "money": true}


static func _others(key: String, value, money: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	match key:
		"society":
			for term in value:
				var tag := _society(String(term), float(value[term]))
				tag["society"] = true  # the answered file gives these a sentence of their own
				out.append(tag)
		"spending_pct_gdp":
			for lever in value:
				var label: String = Labels.portfolio(String(lever))
				var bn := float(money.get(lever, 0.0))
				if absf(bn) >= EffectsStrip.SUM_ZERO_BN:
					out.append(_money(Strings.t("%s spending %s a year") % [label, EffectsStrip.sum_text(bn)]))
				else:
					out.append({"text": (Strings.t("%s spending up") if float(value[lever]) > 0.0 else Strings.t("%s spending down")) % label, "tone": 0})
		"tax_rates_pct":
			for tax in value:
				var up := float(value[tax]) > 0.0
				var bn := float(money.get(tax, 0.0))
				if absf(bn) >= EffectsStrip.SUM_ZERO_BN:
					out.append(_money((Strings.t("%s up, revenue %s a year") if up else Strings.t("%s down, revenue %s a year"))
						% [Labels.tax(String(tax)), EffectsStrip.sum_text(bn)]))
				else:
					out.append({"text": (Strings.t("%s up") if up else Strings.t("%s down")) % Labels.tax(String(tax)), "tone": 0})
		"other_revenue_pct_gdp":
			var bn := float(money.get("", 0.0))
			if absf(bn) >= EffectsStrip.SUM_ZERO_BN:
				out.append(_money(Strings.t("Other revenue %s a year") % EffectsStrip.sum_text(bn)))
			else:
				out.append({"text": Strings.t("More other revenue") if float(value) > 0.0 else Strings.t("Less other revenue"), "tone": 0})
		"company":
			var burden := float(value.get("burden", 0.0))
			if burden != 0.0:
				var sector := Labels.sector(String(value.get("sector", "")))
				out.append({"text": (Strings.t("A burden on %s") if burden > 0.0 else Strings.t("Relief for %s")) % sector, "tone": -1 if burden > 0.0 else 1})
		_:
			out.append({"text": Strings.t("Other effects"), "tone": 0})
	return out


## The five society terms, in the briefing's stance words, short.
static func _society(term: String, v: float) -> Dictionary:
	var up := v > 0.0
	match term:
		"corruption":
			return {"text": Strings.t("Looser on corruption") if up else Strings.t("Tighter on corruption"), "tone": -1 if up else 1}
		"migration":
			return {"text": Strings.t("Opens migration") if up else Strings.t("Tightens migration"), "tone": 0}
		"settlement":
			return {"text": Strings.t("Settles with the unions") if up else Strings.t("Harder on the unions"), "tone": 0}
		"press_freedom":
			return {"text": Strings.t("A freer press") if up else Strings.t("A less free press"), "tone": 1 if up else -1}
		"judicial_independence":
			return {"text": Strings.t("Stronger courts") if up else Strings.t("Weaker courts"), "tone": 1 if up else -1}
	return {"text": Strings.t("Other effects"), "tone": 0}
