extends RefCounted

## Monthly opinion update: per-issue satisfaction, per-bloc salience, per-bloc
## approval with inertia, and the weighted roll-up.
##
## Runs *after* Economy.tick_month and Budget.tick_month, so it reacts to figures
## that have already settled this month rather than to last month's. See the tick
## order in docs/economy-model.md.
##
## No engine access, no node references, no signals, and — critically — no
## randomness. Polling noise is a display concern and lives in
## src/ui/poll_noise.gd; nothing in this file knows it exists. An RNG call here
## would break tests/test_budget.gd, which asserts the budget projection equals
## reality to 1e-9 by running the real tick functions on a deep copy.
##
## The model, and the justification for every constant, is docs/opinion-model.md.

const K = preload("res://src/sim/opinion_constants.gd")
const C = preload("res://src/sim/economy_constants.gd")
const TaxLibrary = preload("res://src/core/tax_library.gd")
const Cabinet = preload("res://src/sim/cabinet.gd")
## V1.5a. Read-only, and one-way: society.gd does not preload this file, so the
## quality stock cannot see the opinion it moves. That is what keeps the double count
## resolvable in one place -- the block above.
const Society = preload("res://src/sim/society.gd")
const SK = preload("res://src/sim/society_constants.gd")

## V1.6b. Read-only and one-way, for the reason stated above Society: inflation.gd does
## not preload this file, so the price level cannot see the opinion it moves. Reached
## for inflation_deviation() alone, so the measured-against-its-own-start anchoring
## lives in one place.
const Inflation = preload("res://src/sim/inflation.gd")
## For BLOC_OFFSET_MIN/MAX only -- init_nation() writes bloc_offset for a
## start scenario, and must respect the same bounds a law is held to.
const LK = preload("res://src/sim/legislature_constants.gd")

## V4.1. One-way, both of them: this file reads the register's pulse and the
## stock's span/decay constants, and programme.gd does not preload this file --
## the pulse is a pure read of the register and the stock's only writer is the
## advance in _tick_nation() below. tests/test_programme.gd pins programme.gd's
## own short preload list; this direction is the one the model allows.
const Programme = preload("res://src/sim/programme.gd")
const PK = preload("res://src/sim/programme_constants.gd")


## Set every bloc to the neutral baseline and record the starting deficit that
## the public_finances issue is measured against.
##
## Runs for all ten nations even though only the player's ticks, so the state
## shape is uniform and duplicate_state() has nothing conditional to copy.
##
## `bloc_approval_override` is a start scenario's authored starting approval,
## {bloc key -> approval}, applied over the neutral baseline below. Partial: a
## bloc the scenario does not name stays neutral. Empty for a standard start.
## See docs/scenario-model.md.
static func init_nation(ns, bloc_approval_override: Dictionary = {}) -> void:
	ns.start_deficit_pct_gdp = ns.deficit_pct_gdp
	# The europe issue's reference, captured here beside the deficit's and for the
	# identical reason. Zero at new-game because nothing is in force yet -- written
	# rather than assumed, so a later session that lets a scenario author a rule
	# already binding gets the right answer without coming back here.
	ns.start_bloc_burden = ns.bloc_burden

	ns.bloc_approval = {}
	for bloc in K.BLOC_KEYS:
		ns.bloc_approval[bloc] = K.APPROVAL_NEUTRAL

	for bloc in bloc_approval_override.keys():
		var authored: float = float(bloc_approval_override[bloc])
		ns.bloc_approval[bloc] = authored

		# The authored figure has to set the EQUILIBRIUM as well as the starting
		# position, or it is not a difficulty lever at all. Every satisfaction
		# term is a delta against the nation's own starting figure, so a fresh
		# game's target is exactly APPROVAL_NEUTRAL -- an authored 38 with an
		# unshifted target would decay back to 50 on INERTIA_RATE's ~2.4-month
		# half-life and be gone inside a game year, while debt and seats persist.
		# Measured before it was built: see docs/scenario-model.md.
		#
		# Routed through bloc_offset because that IS the model's channel for
		# an opinion effect with no budget line behind it -- Government.
		# penalise_blocs() already uses it for a fallen government, which is no
		# more a law than a scenario is. Inverting _tick_nation()'s own target
		# formula gives the offset that makes `authored` the resting point; the
		# clamp is what bounds the sustainable band to [10, 90], the same band
		# APPROVAL_SPAN gives a pure satisfaction score.
		# Onto the empty register Legislature.init_nation() left (game_state runs it
		# first), so the writer's 0 + x is exactly the assignment it replaced.
		ns.add_bloc_offset(bloc, (authored - K.APPROVAL_NEUTRAL) / K.APPROVAL_SPAN, "start",
			LK.BLOC_OFFSET_MIN, LK.BLOC_OFFSET_MAX)

	ns.overall_approval_pct = K.APPROVAL_NEUTRAL

	# Every satisfaction is zero at new-game, so this leaves approval exactly at
	# neutral and exists only to populate issue_salience -- except under a
	# scenario, where the offset above holds the target at the authored figure
	# and this rolls the blocs up into overall_approval_pct, which is why the
	# roll-up is not authored directly.
	_tick_nation(ns)


## Gated on has_budget, not on the player id — the same flag Budget.tick_month
## uses. A second playable nation is then a data change, not a change here.
static func tick_month(state) -> void:
	for ns in state.nations.values():
		if not ns.has_budget:
			continue
		_tick_nation(ns)


static func _tick_nation(ns) -> void:
	# V4.1. The programme stock advances here, ONCE per nation per month, before
	# the bloc loop reads the credit -- the decaying bounded form agency-model §2
	# declared, discharging V4.0's failed level form (programme-model §3 is the
	# agreement clause and the reason the form changed). The pulse is this
	# month's conclusions, read off the register; the caller ticks
	# Programme.tick_month immediately before this file, with Elections last,
	# which is what makes a conclusion and the pulse that prices it the SAME
	# month -- a conclusion landing in an election month is stamped and paid
	# before the vote resets the counters the stamp is matched against.
	#
	# The bound is the point of the form: the stock saturates at +-1, so
	# PROGRAMME_SPAN is the whole price and no downstream clamp can set the
	# number -- the failure class that killed the level form. With no register
	# the pulse is exactly 0.0 and this advance is exactly
	# 0.0 + 0.0 - 0.0 * rate, so the idle and nine-AI baseline is untouched to
	# the bit -- the balance re-run's prediction and P3's by-construction half,
	# asserted by the probe and tests/test_programme_channel.gd anyway.
	var pulse: float = Programme.programme_pulse(ns)
	ns.programme_stock = clampf(
		float(ns.programme_stock) + pulse - float(ns.programme_stock) * PK.PROGRAMME_DECAY_RATE,
		PK.STOCK_MIN, PK.STOCK_MAX
	)

	var sat := issue_satisfaction(ns)

	var national := {}
	for issue in K.ISSUE_KEYS:
		national[issue] = 0.0

	for bloc in K.BLOC_KEYS:
		# V1.5d. The per-bloc gain Media.tick_month() wrote, read off NationState rather
		# than by calling Media -- `deployment_opinion_load`'s and `unrest_opinion_load`'s
		# arrangement, and here it also spares this file a DataLoader it has never had.
		# Falls back to the global constant, which is what the seven nations with no
		# data/outlets/ file and every pre-V1.5d save both read.
		var weights := bloc_weights(ns, bloc, sat)
		var target := target_of(ns, bloc, sat, weights)
		var approval := float(ns.bloc_approval.get(bloc, K.APPROVAL_NEUTRAL))
		approval += (target - approval) * K.INERTIA_RATE
		ns.bloc_approval[bloc] = clampf(approval, K.APPROVAL_MIN, K.APPROVAL_MAX)

		var size := float(K.BLOC_SIZE[bloc])
		for issue in weights:
			national[issue] = float(national.get(issue, 0.0)) + size * float(weights[issue])

	ns.issue_salience = national
	ns.overall_approval_pct = overall_approval(ns)


## One bloc's issue weights this month: the salience base, moved by this month's
## satisfaction at the bloc's framing gain. Opinion's tick and the goal read
## (src/sim/goal_read.gd) read the one function.
static func bloc_weights(ns, bloc: String, sat: Dictionary) -> Dictionary:
	var gain: float = float(ns.framing_gain.get(bloc, K.SALIENCE_GAIN))
	return salience_weights(K.BLOC_SALIENCE_BASE[bloc], sat, gain, TaxLibrary.salience_patch(ns, bloc))


## Where one bloc's approval is heading: the target its approval closes on at
## INERTIA_RATE a month. Extracted from the tick byte for byte so the goal read can
## ask it of a copy with a measure applied (docs/design/finance-bill.md section 11).
static func target_of(ns, bloc: String, sat: Dictionary, weights: Dictionary) -> float:
	var score := 0.0
	for issue in weights:
		score += float(weights[issue]) * float(sat.get(issue, 0.0))

	# law_offset is a law's direct opinion effect -- for laws with no budget
	# footprint and so no issue to be salient about. Combined with `score`
	# and clamped before scaling, so the target stays inside the same
	# [10, 90] bound a pure satisfaction score would produce on its own.
	var law_offset: float = float(ns.bloc_offset.get(bloc, 0.0))
	# V1.5c. Grievance, charged at the same site and clamped with it for the same
	# reason. UNIFORM across the six blocs: a general strike inconveniences
	# everybody, and an authored per-bloc row would be a table with no measurement
	# behind it. Which blocs GENERATE the grievance is a different question, and
	# unrest_constants.UNREST_BLOCS answers it out of BLOC_SALIENCE_BASE.
	#
	# Here rather than inside issue_satisfaction(), and that placement is the one
	# thing about this term worth being careful about. Subtracted from `jobs` --
	# deployment_opinion_load's shape, and the obvious move -- it would land inside
	# the dictionary Unrest.hardship() reads, closing a same-quantity loop through
	# the salience simplex that nothing bounds. This site is outside that read by
	# construction. See unrest_constants.UNREST_OPINION_SCALE for why the term
	# exists at all: an output-only price was designed, measured, and found unable
	# to reach a voter in a model that prices rates.
	return K.APPROVAL_NEUTRAL + K.time_in_office_offset(int(ns.months_in_term)) \
		+ competence_credit(ns) \
		+ programme_credit(ns) \
		+ K.APPROVAL_SPAN * clampf(
			score + law_offset - float(ns.unrest_opinion_load), -1.0, 1.0
		)


## How each issue stands, as a satisfaction in [-1, +1]. Every one is a delta
## against the nation's own starting figure, which is why a fresh game sits at
## exactly neutral with no calibration term.
static func issue_satisfaction(ns) -> Dictionary:
	var sat := {}

	sat["jobs"] = _scaled(ns.start_unemployment_pct - ns.unemployment_pct, K.JOBS_SCALE_PP)
	sat["growth"] = _scaled(ns.growth_annual_pct - ns.trend_annual_pct, K.GROWTH_SCALE_PP)

	# One issue per tax kind IN FORCE, at the kind's own `opinion_scale_pp` (data/taxes/,
	# V5.3 e; V1.6d's per-key scales and V3.0's 24 for income moved there unchanged:
	# `wealth` and `capital_gains` are not on income's rate scale). A kind not in force
	# writes no satisfaction: it is no issue, and salience_weights() gives it no weight.
	# A kind born in play has no start rate, so its rate from nothing is the grievance.
	for key in TaxLibrary.in_force(ns):
		var d_rate: float = (
			float(ns.tax_rates_pct.get(key, 0.0))
			- float(ns.start_tax_rates_pct.get(key, 0.0))
		)
		sat["tax_%s" % key] = _scaled(
			-d_rate, float(ns.tax_library[key]["opinion_scale_pp"])
		)

	for key in C.SPENDING_KEYS:
		var d_spend: float = (
			float(ns.spending_pct_gdp.get(key, 0.0))
			- float(ns.start_spending_pct_gdp.get(key, 0.0))
		)
		# Effectiveness multiplies the DELTA, not the level -- see
		# docs/cabinet-model.md. A player who never touches this spending line
		# is untouched by the whole cabinet system, the same surgical property
		# the public_finances retune above argues for.
		sat[key] = _scaled(d_spend * Cabinet.effectiveness(ns, key), K.SPEND_SCALE_PP)

	# V1.3g. The deployments come off the `defence` issue, and the six-way split the
	# tier bullet asks for needs no new machinery: BLOC_SALIENCE_BASE already weights
	# `defence` differently for every bloc.
	#
	# Subtracted AFTER Cabinet.effectiveness() rather than multiplied through it, and
	# that is a model call rather than an ordering detail. Effectiveness is a claim
	# about how well a CHANGE OF POLICY is delivered; a deployment is a fact on the
	# ground. Run through it, a competent defence minister would quietly cancel the
	# whole price this session exists to charge.
	#
	# Re-clamped because _scaled() clamps its own argument and this arrives after it.
	sat["defence"] = clampf(sat["defence"] - ns.deployment_opinion_load, -1.0, 1.0)

	# V1.5a. The delivery half of a spending line, ADDED to the delta half above
	# rather than replacing or multiplying it — the row asks for "quality as an
	# outcome of spending, feeding back into opinion" and `health` was already an
	# opinion issue, so the double count had to be resolved rather than avoided.
	# Three of the four resolutions were rejected on this project's own record:
	#
	#   REPLACE  — this file's own APPROVAL_NEUTRAL comment commits to no lag and
	#              warns against "two lags in series", and a stock at
	#              QUALITY_CONVERGENCE has a ~34-month half-life. Replacing builds
	#              precisely the thing that comment exists to forbid.
	#   MULTIPLY — that is Cabinet.effectiveness() a second time on one expression,
	#              and two multipliers on one delta are unattributable: the player
	#              cannot tell an incompetent minister from a decayed service, and
	#              elections.gd's attribution has one slot per issue.
	#   A 13th   — `spending.health` writes both keys, so they are collinear and the
	#   ISSUE_KEY  salience simplex merely re-splits one issue's weight. That is the
	#              case V1.4c answered NO for, on the same test.
	#
	# So: additive and post-effectiveness, which is deployment_opinion_load's shape
	# directly above, and the argument transfers verbatim — the delta is a claim about
	# how well a CHANGE OF POLICY is delivered, quality is a FACT ON THE GROUND, and
	# running it through effectiveness would let a competent minister cancel it.
	#
	# The two then price DIFFERENT TIMES rather than the same thing twice: the delta
	# prices the announcement, the stock prices the delivery. Fast in, slow out.
	#
	# Exactly 0.0 at new game for all ten nations, because Society.init_nation()
	# captures the reference at the equilibrium — so this term is silent in every game
	# until the player moves a spending line or passes a `society` law.
	#
	# Loops QUALITY_KEYS rather than SPENDING_KEYS, so a line without a stock costs
	# nothing here and V1.5b adds `pensions` without touching this file.
	for key in SK.QUALITY_KEYS:
		var q: float = _scaled(Society.quality_deviation(ns, key), K.QUALITY_SCALE_PP)
		sat[key] = clampf(float(sat.get(key, 0.0)) + q, -1.0, 1.0)

	# Measured on the deficit, not the debt ratio. Debt walks upward every month
	# by construction (r > g), so a debt-level term would make every bloc slowly
	# unhappy no matter what the player did. The deficit answers to the player.
	sat["public_finances"] = _scaled(
		-(ns.deficit_pct_gdp - ns.start_deficit_pct_gdp), K.DEFICIT_SCALE_PP
	)

	# V1.3d. A delta against the nation's own starting burden, exactly like every
	# term above -- France may begin in real breach of a deficit rule and that is
	# politically free until the player moves it, the same way its real
	# 4.7%-of-GDP starting deficit is.
	#
	# ONE-SIGNED, and that is a property of the model rather than a simplification:
	# this satisfaction reaches all six blocs with the same sign, because nothing in
	# _tick_nation() lets a bloc weight an issue negatively. Europe divides the
	# country anyway, through the rows that were already here -- pensioners and
	# rural weight `growth` at nothing, so they take the sovereignty cost without
	# the single market's upside. See opinion_constants.BLOC_SALIENCE_BASE.
	#
	# Zero for a non-member, zero with nothing in force, and zero for a member that
	# COMPLIES. A complying player pays for the bloc in the policy they could not
	# run, and that shows up on the spending lines they had to cut -- which is the
	# same surgical property the public_finances row above is praised for.
	sat["europe"] = _scaled(
		-(ns.bloc_burden - ns.start_bloc_burden), K.EUROPE_SCALE
	)

	# V1.6b, the thirteenth issue, and the first one the ISSUE_KEYS question was
	# answered YES for -- opinion_constants.gd records the five noes and the reasons
	# this one is different.
	#
	# A delta against the nation's own starting rate, exactly like every term above,
	# and read through Inflation.inflation_deviation() so the anchoring cannot be
	# bypassed by subtracting from something else. It gets the politics right for free:
	# a president who inherits 5 % and delivers 2 % is REWARDED, which is what a delta
	# against the start means and what an absolute target would have got wrong.
	#
	# SIGNED, where the same stock's cost to the ECONOMY is one-sided above the anchor.
	# Two prices on one statistic with two different shapes, each argued separately --
	# docs/coercion-model.md's one verb, two prices. A voter punishes prices rising
	# against what they remember; the economy pays for distance from the anchor. They
	# are not the same question and a single shape would have had to be wrong about one.
	#
	# THIS IS THE FIRST PAIR OF ISSUES IN THE MODEL THAT ONE EVENT MOVES IN OPPOSITE
	# DIRECTIONS. A boom is a plus on `growth` and a minus here. That does not break the
	# one-signed property the europe comment above states -- inflation still reaches all
	# six blocs with the same sign -- it is a second issue with the other sign, which is
	# what makes it a trade-off rather than the re-split of one weight that refused
	# `corruption` at V1.5a.
	sat["inflation"] = _scaled(
		-Inflation.inflation_deviation(ns), K.INFLATION_SCALE_PP
	)

	return sat


## V4.0. The competence credit: the national RECORD, priced once, uniformly.
## docs/agency-model.md §2 is the design; this is it verbatim.
##
## The defect it answers was measured, not felt: V3.0's probe ran budget-smart
## — a budget that HALVED the deficit — and the model punished it 2.00 approval
## points against idle. Every satisfaction is a delta against a starting
## figure, so doing nothing is exactly neutral while any change is partly
## punished, and the existing satisfactions only deliver the record to a bloc
## in proportion to how much that bloc weights the issue — `business` feels a
## halved deficit, `pensioners` barely do. This term prices the record itself,
## once, for every bloc the same way, which is what lets competent governing
## reach a voter the salience simplex was hiding it from.
##
## The three addends are the SAME expressions issue_satisfaction() computes for
## `jobs`, `public_finances` and `growth`, at the SAME scales — reused, not
## re-tuned; a second set of scales for the same quantities would be two
## answers to one question. What is new is the sign structure and the site:
## here, beside time_in_office_offset() in the target, NOT inside
## issue_satisfaction(). In the satisfaction dict the term would be split by
## the salience simplex, amplified by SALIENCE_GAIN, and named as an issue on
## the polling panel — unrest_opinion_load's placement argument, applied to a
## positive term. Riding the target, INERTIA_RATE governs the path and nothing
## jumps.
##
## LEVEL against the inauguration figures, symmetric in sign — a president
## who leaves unemployment above the figure they inherited reads a NEGATIVE
## credit. A bad record is a record. Uniform across the six blocs, the
## reason unrest_constants gave for its own uniformity: a fact about the
## government, not about one row of the electorate, and an authored per-bloc
## row would be a table with no measurement behind it.
##
## ONE clamp over the SUM, deliberately not per-term _scaled(): the three raw
## ratios net each other (a deficit halved can pay for an Okun cost of the
## cuts that caused it), and the single clamp keeps a saturated satisfaction
## from leaking a second windfall through the credit — the anti-double-count
## answer in the other direction. The clamp bounds the term to
## +-COMPETENCE_SPAN, small beside APPROVAL_SPAN's 40, by design.
##
## A pure read — no writes, no RNG (the file header's constraint), no state —
## and exactly 0.0 on a fresh game, because every delta is zero. That silence
## is C3's by-construction half and test_opinion pins it.
##
## The record is exposed as its own function so the probe's C2 control can
## compare records rather than approval deltas without restating the formula
## (two copies of one expression is how one of them stops agreeing). At the
## shipped span 0.0 the credit is inert while the record still reads — the
## quantity the FAILED level form was about, kept for the decaying-form block.
static func competence_record(ns) -> float:
	return clampf(
		(ns.start_unemployment_pct - ns.unemployment_pct) / K.JOBS_SCALE_PP
		+ (ns.start_deficit_pct_gdp - ns.deficit_pct_gdp) / K.DEFICIT_SCALE_PP
		+ (ns.growth_annual_pct - ns.trend_annual_pct) / K.GROWTH_SCALE_PP,
		-1.0, 1.0)


static func competence_credit(ns) -> float:
	return K.COMPETENCE_SPAN * competence_record(ns)


## V4.1. The programme credit: PROGRAMME_SPAN points of approval per unit of
## the bounded stock the advance in _tick_nation() maintains.
## docs/programme-model.md §3 is the design and this line is it verbatim
## (`credit = PROGRAMME_SPAN * stock`). UNIFORM across the six blocs, the
## honeymoon's and unrest_opinion_load's reason -- a fact about the government,
## not about one row of the electorate -- and riding the target beside
## competence_credit(), so INERTIA_RATE governs the path and a conclusion moves
## nothing instantly. Exactly 0.0 while the stock is 0.0: an empty register (no
## programme chosen, the nine AI nations) and a chosen-but-unconcluded register
## both read 0.0. Its own function for competence_record()'s reason -- the probe
## and the channel test read the credit rather than restating the expression.
static func programme_credit(ns) -> float:
	return PK.PROGRAMME_SPAN * float(ns.programme_stock)


## Base weights amplified by bad news, then renormalised. The renormalisation is
## the whole stability argument: the result is a point on the simplex, so no
## amount of bad news makes the weights grow.
##
## V1.5d. `gain` is REQUIRED and deliberately not defaulted to K.SALIENCE_GAIN, which
## would have cost four fewer edits at the call sites. This is where V1.5d's genuine
## anti-double-count lives, and it lives in the signature rather than in a load-time
## check because it is not two keys on one law -- it is one register reaching one number
## twice through code. Unrest.hardship() calls this function too, and if framing entered
## there, press_freedom would reach the grievance target through the hardship term AND
## through media_constants.PRESS_UNREST_BETA: the same act, the same landing site and
## the same units, which is the first-kind double count law.gd's three refusals are all
## examples of.
##
## Defaulted, silence would mean "unframed" and the next session to add a caller would
## get the wrong gain BY OMISSION with nothing going red. That is exactly the failure
## law.gd states when it turns a documented convention into a load error: a convention
## only the docs enforce is one an author breaks by not reading them. Every caller now
## states which gain it wants out loud, and tests/test_unrest.gd reads unrest.gd to
## check it still says SALIENCE_GAIN.
##
## `patch` is V5.3 e's (TaxLibrary.salience_patch: the nation's tax kinds against this
## core table) and the parent's ruling 2 of 2026-11-14 as code: NO renormalisation. A
## core tax issue the nation does not levy is set to 0 AFTER the division, its share
## left in the total, so the bloc's other issues keep their weights; a kind in force
## the core table has no slot for weighs its own library weight over the same total,
## outside the normalised sum. Renormalising instead would lift every other business
## weight 25.5 % on an abolished corporate tax. Empty for a nation levying exactly the
## five, so its weights are bit-identical to the core table's.
static func salience_weights(base: Dictionary, sat: Dictionary, gain: float, patch: Dictionary = {}) -> Dictionary:
	var weights := {}
	var total := 0.0
	for issue in base:
		var severity: float = clampf(-float(sat.get(issue, 0.0)), 0.0, 1.0)
		var w: float = float(base[issue]) * (1.0 + gain * severity)
		weights[issue] = w
		total += w

	if total <= 0.0:
		return weights

	for issue in weights:
		weights[issue] = float(weights[issue]) / total
	for issue in patch:
		var extra_severity: float = clampf(-float(sat.get(issue, 0.0)), 0.0, 1.0)
		weights[issue] = 0.0 if base.has(issue) else float(patch[issue]) * (1.0 + gain * extra_severity) / total
	return weights


## The headline number: bloc approval weighted by bloc size. Sizes sum to 1.0, so
## this is an average rather than an arbitrary index.
static func overall_approval(ns) -> float:
	var total := 0.0
	for bloc in K.BLOC_KEYS:
		total += float(K.BLOC_SIZE[bloc]) * float(ns.bloc_approval.get(bloc, 0.0))
	return total


## Issues ordered by how much the electorate currently cares, most first.
static func top_issues(ns, count: int) -> Array:
	var ordered: Array = []
	for issue in K.ISSUE_KEYS:
		ordered.append([issue, float(ns.issue_salience.get(issue, 0.0))])
	ordered.sort_custom(func(a, b): return a[1] > b[1])
	return ordered.slice(0, count)


## Call A (PR 1): the national approval TARGET split into the terms target_of() adds up --
## {rows: {neutral (the 50 every target starts from), time_in_office, competence, programme,
## "issue:<key>", "direct:<source>", unrest, clamp -> points}, target, approval, lag}. Each
## row is the size-weighted sum of that row in bloc_causes(), so the national split is the
## blocs' by construction and cannot drift from it. The bloc offsets are one row per
## offset_by_source source (PR 2), plus `direct:earlier`: what no source booked (a save from
## before the register, and float drift: in a new game it is residue near 1e-16, so a reader
## hides a row under a hundredth of a point). The rows sum to the target exactly. `lag` is
## approval minus target: the inertia still to close, which is how approval can rise in a
## month its target fell. A read: it writes nothing, and it is exact only where target_of's
## inputs are this month's (after the Opinion step).
static func causes(ns) -> Dictionary:
	var c := _national(bloc_causes(ns))
	c["approval"] = float(ns.overall_approval_pct)  # the headline as the tick wrote it (init's neutral before the first)
	c["lag"] = float(c["approval"]) - float(c["target"])
	return c


## The family a row of causes() is drawn in: an id of `families`, the loader's cause_families
## (data/cause-families.json, in the order the families stack). Matched on the row's own key,
## else on its kind (the key up to ":"). "" for the baseline row (`neutral`, where every
## target starts: no cause). A row no rule names takes the table's fallback family. Derived
## at read, never saved, so an old history entry groups by today's table. A table that
## failed to load is {} (the load error says why) and answers "".
static func family_of(families: Dictionary, row: String) -> String:
	if not families.has("rules"):
		return String(families.get("fallback", ""))
	if row == families["baseline"]:
		return ""
	var rules: Dictionary = families["rules"]
	return String(rules.get(row, rules.get(row.get_slice(":", 0), families["fallback"])))


## The national split of a by-bloc one: each row, the target and the approval weighted by
## bloc size. What causes() is built from, and what causes_of() derives for an entry that
## stores only the blocs'.
static func _national(blocs: Dictionary) -> Dictionary:
	var rows := {}
	var target := 0.0
	var approval := 0.0
	for bloc in K.BLOC_KEYS:
		var size := float(K.BLOC_SIZE[bloc])
		var b: Dictionary = blocs[bloc]
		var own: Dictionary = b["rows"]
		for key in own:
			rows[key] = float(rows.get(key, 0.0)) + size * float(own[key])
		target += size * float(b["target"])
		approval += size * float(b["approval"])  # overall_approval()'s own sum
	return {"rows": rows, "target": target, "approval": approval, "lag": approval - target}


## The same split for each bloc on its own -- {bloc -> {rows, target, approval, lag}}, the
## rows those of causes() unweighted, summing to that bloc's own target. `clamp` is what
## the +-1 clamp cut (while it binds, the issue rows are pulls before the cap) plus what the
## approval band cut: the tick clamps the bloc's approval to it, so a target past the band
## is one approval can never reach, and leaving it in would read as a lag that never
## closes. Every source in offset_by_source has a row in every bloc, zero where that bloc
## has none; an issue has a row only in the blocs that weigh it (absent reads as 0), so the
## national keys are the union of the six.
static func bloc_causes(ns) -> Dictionary:
	var sat := issue_satisfaction(ns)
	var out := {}
	for bloc in K.BLOC_KEYS:
		var weights := bloc_weights(ns, bloc, sat)
		var rows := {"neutral": K.APPROVAL_NEUTRAL, "time_in_office": K.time_in_office_offset(int(ns.months_in_term)),
			"competence": competence_credit(ns), "programme": programme_credit(ns)}
		var score := 0.0
		for issue in weights:
			var pull := float(weights[issue]) * float(sat.get(issue, 0.0))
			score += pull
			rows["issue:%s" % issue] = K.APPROVAL_SPAN * pull
		var offset := float(ns.bloc_offset.get(bloc, 0.0))
		var booked := 0.0
		for source in ns.offset_by_source:
			var pts := float((ns.offset_by_source[source] as Dictionary).get(bloc, 0.0))
			booked += pts
			rows["direct:%s" % source] = K.APPROVAL_SPAN * pts
		rows["direct:earlier"] = float(rows.get("direct:earlier", 0.0)) + K.APPROVAL_SPAN * (offset - booked)  # adds to a source named "earlier", as the old sum did
		rows["unrest"] = -K.APPROVAL_SPAN * float(ns.unrest_opinion_load)
		var raw := score + offset - float(ns.unrest_opinion_load)
		var bloc_target := target_of(ns, bloc, sat, weights)
		var reachable := clampf(bloc_target, K.APPROVAL_MIN, K.APPROVAL_MAX)
		rows["clamp"] = K.APPROVAL_SPAN * (clampf(raw, -1.0, 1.0) - raw) + (reachable - bloc_target)
		var approval := float(ns.bloc_approval.get(bloc, 0.0))  # overall_approval()'s default, so the lags weight to the national one
		out[bloc] = {"rows": rows, "target": reachable, "approval": approval, "lag": approval - reachable}
	return out


## The national split a history entry carries; {} for an entry saved before any split,
## which a reader shows as "no comparison yet", never as a split of zeros that says nothing
## moved. An entry from before the by-bloc split (#465 to #469) stored the national one
## under `approval_causes`, and that is read as stored; a newer entry stores only the
## blocs' (`approval_causes_by_bloc`) and the national is derived from it. An entry saved
## before a bloc was added to the data lacks it, so there is nothing to weigh: {}. Always a copy.
static func causes_of(entry: Dictionary) -> Dictionary:
	if entry.has("approval_causes"):
		return (entry["approval_causes"] as Dictionary).duplicate(true)  # a copy: never the history's own
	var blocs: Dictionary = entry.get("approval_causes_by_bloc", {})
	return _national(blocs) if blocs.has_all(K.BLOC_KEYS) else {}


## The by-bloc split a history entry carries (bloc_causes() as the History step wrote it);
## {} for an entry saved before it -- "no by-bloc comparison yet". A copy.
static func bloc_causes_of(entry: Dictionary) -> Dictionary:
	return (entry.get("approval_causes_by_bloc", {}) as Dictionary).duplicate(true)


## The player nation's opinion figures. Merged into the history entry alongside
## Budget.snapshot() by the caller — deliberately kept out of Budget.snapshot()
## itself, because Budget.project() does not run opinion and folding these in
## would break the projection-equals-reality test. The approval split (bloc_causes) is NOT
## here: Trends.snapshot_now calls this mid-month, on inputs the Opinion step has not
## ticked; only the History step, right after Opinion, adds it to the month's entry.
static func snapshot(state) -> Dictionary:
	var ns = state.player()
	if ns == null:
		return {}
	return {
		"overall_approval_pct": ns.overall_approval_pct,
		"bloc_approval": ns.bloc_approval.duplicate(true),
		"issue_salience": ns.issue_salience.duplicate(true),
	}


static func _scaled(delta: float, scale: float) -> float:
	if scale <= 0.0:
		return 0.0
	return clampf(delta / scale, -1.0, 1.0)
