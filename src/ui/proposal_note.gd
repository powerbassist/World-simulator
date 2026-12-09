extends RefCounted

## The inbox note that answers a proposal the player just made. It moved out of
## main.gd (at its size ratchet) when the held bill needed its own wording: a bill
## the Assembly carried and the second chamber only HOLDS is not "Failed" -- the
## Legislature, the verdict window and the assembly news all say held (one word
## for different things is the readout bug this project keeps finding).
##
## V5.2 b+ R2 (the author: "i dont see when a vote is proposed, accepted,
## rejected"): the division reads as its verdict, Carried or Defeated, with
## resolve_vote()'s yes, no and abstain seats and who broke ranks; a bill adopted
## under Article 49.3 says no vote was taken and how the censure went. A bill
## divides the moment it is proposed until the sim tables it (Systems, after c1);
## then the tabled card is pushed at tabling and this body set on it in place at
## the division (inbox.set_body), so one card follows the bill.

const Strings = preload("res://src/ui/strings.gd")
const DateText = preload("res://src/ui/date_text.gd")
const ResultTone = preload("res://src/ui/result_tone.gd")
const LawVerdict = preload("res://src/ui/law_verdict.gd")
const Referendum = preload("res://src/sim/referendum.gd")
const Music = preload("res://src/ui/music.gd")
const FinanceBillLaw = preload("res://src/sim/finance_bill_law.gd")
const Budget = preload("res://src/sim/budget.gd")
const EffectsStrip = preload("res://src/ui/effects_strip.gd")
const FinanceRows = preload("res://src/sim/finance_rows.gd")
const RegionFunds = preload("res://src/sim/region_funds.gd")
const Units = preload("res://src/sim/units.gd")
const Lines = preload("res://src/sim/lines.gd")
const RegisterLines = preload("res://src/ui/register_lines.gd")
const UnitsK = preload("res://src/sim/units_constants.gd")

## How many projects a list names before it counts the rest; one left over is named, never counted.
const FELL_NAMED := 3
## A programme names its regions up to this many, then says how many ("By population" can reach them all).
const REGIONS_NAMED := 2

## main's instance id -> {law_id, card}: the card the tabling pushed, which the
## division's verdict is set on in place (one card follows the bill). A static
## keyed by the game, AudienceDriver's shape, so main.gd (at its baseline) keeps
## no field for it.
static var _tabled := {}
## main's instance id -> the refusal already told (month|firm|verb), so a refusal that
## stands on the record through the month's later steps is one card, not one per step.
static var _told := {}
## main's instance id -> the deficit (bn a year) the tabled finance bill's division found.
static var _deficit_before := {}
## main's instance id -> the finance verdict's card, or a withdrawal's that named projects, at the top of the inbox until the next close.
static var _standing := {}


## `parties`: the nation's Party rows, to name who broke ranks. `figure`: a sentence put
## right after the verdict (the finance bill's deficit).
static func body(result: Dictionary, parties: Array = [], figure := "") -> String:
	# V5.2 b+ R2 (Systems): the sim tables a bill and divides it at the month's close.
	if bool(result.get("tabled", false)):
		return Strings.t("Tabled: the Assembly votes on %s.") % DateText.day_long(int(result["vote_day"]), int(result["vote_month"]))
	if bool(result.get("refused", false)):
		if bool(result.get("already_tabled", false)):
			return Strings.t("A bill is already before the Assembly.")
		if bool(result.get("referendum_in_flight", false)):
			return Strings.t("A referendum is already in flight.")
		# V5.3 e PR 2: the reasons a queued bill meets at promotion, months after the press.
		if bool(result.get("unavailable", false)):
			return Strings.t("The bill is no longer open to the Assembly.")
		if bool(result.get("autumn", false)):
			return Strings.t("A tax is created or abolished only in the autumn finance bill.")
		if bool(result.get("kind", false)):
			return Strings.t("The bill changes a tax that is not in force.")
		if bool(result.get("finance_queued", false)):
			return Strings.t("A finance bill is already queued.")
		if bool(result.get("verb", false)):
			return Strings.t("A programme or a fund in the bill is not open now.")
		if bool(result.get("range", false)):
			return Strings.t("A tax rate would land outside its range.")
		if bool(result.get("forced", false)):
			return Strings.t("The government cannot force this bill now.")
		return Strings.t("The assembly would not take it.")
	if bool(result.get("withdrawn", false)):
		return Strings.t("Withdrawn.")
	if bool(result.get("referendum_route", false)):
		return Strings.t("To the country -- the vote is scheduled.")
	if bool(result.get("forced", false)):
		var forced := _forced(result.get("censure", {}), bool(result.get("struck_down", false)))
		return forced if figure.is_empty() else "%s %s" % [forced, figure]
	var counts := [int(result.get("yes_seats", 0)), int(result.get("no_seats", 0)), int(result.get("abstain_seats", 0))]
	# The assembly's verdict: a bill it carried and the court then struck down is
	# carried here, the strike a sentence of its own (QA on #158).
	var struck := bool(result.get("struck_down", false))
	var carried := bool(result.get("passed", false)) or bool(result.get("held_by_upper", false)) \
		or bool(result.get("blocked_by_upper", false)) or struck
	var verdict := Strings.t("Carried: %d for, %d against, %d abstaining.") % counts if carried \
		else Strings.t("Defeated: %d for, %d against, %d abstaining.") % counts
	var parts := PackedStringArray([verdict])
	if not figure.is_empty():
		parts.append(figure)
	# The second chamber's word after the assembly's (PRE-GATE 2 B3: held is not failed).
	var chamber := String(result.get("upper_chamber", Strings.t("second chamber")))
	if bool(result.get("held_by_upper", false)):
		var months := int(result.get("held_months", 0))
		parts.append(Strings.tn("The %s holds it; it comes into force in %d month.", "The %s holds it; it comes into force in %d months.", months) % [chamber, months])
	elif bool(result.get("blocked_by_upper", false)):
		parts.append(Strings.t("The %s has blocked it.") % chamber)
	if struck:
		parts.append(Strings.t("The court struck it down."))
	var rebels := PackedStringArray()
	var party_rebels: Dictionary = result.get("party_rebels", {})
	for party in parties:
		if int(party_rebels.get(party.id, 0)) > 0:
			rebels.append("%s %d" % [party.party_name, int(party_rebels[party.id])])
	if not rebels.is_empty():
		parts.append(Strings.t("Broke ranks: %s.") % ", ".join(rebels))
	return " ".join(parts)


## The proposal's card, pushed at the press; a tabled bill's card is remembered for
## its division.
static func push(main, title: String, result: Dictionary) -> void:
	card_ownership_refusal(main)
	var card: String = ResultTone.push(main._hud.inbox, title, body(result, main._loader.parties.get(main._state.player().id, [])), tone(result, main._state.player()))
	if bool(result.get("tabled", false)):
		remember(main, String(result.get("law_id", "")), card)


## The card a tabled bill's verdict goes on: the press's, or the Diary day's.
static func remember(main, law_id: String, card: String) -> void:
	_tabled[main.get_instance_id()] = {"law_id": law_id, "card": card}


## Ahead of the close's Division step: last month's verdict goes back among the notes, and the
## books a tabled finance bill is about to meet are read.
static func before_division(main) -> void:
	main._hud.inbox.settle_card(String(_standing.get(main.get_instance_id(), "")))
	_standing.erase(main.get_instance_id())
	var ns = main._state.player()
	if ns != null and FinanceBillLaw.is_finance(String(ns.tabled_bill.get("law_id", ""))):
		_deficit_before[main.get_instance_id()] = _deficit_bn(main._state)


## Recomputed on a copy of the nation alone: Budget.preview() copies the whole state (33 ms).
static func _deficit_bn(state) -> float:
	var ns = state.player().duplicate_state()
	Budget.recompute(state, ns)
	return ns.deficit_pct_gdp / 100.0 * ns.gdp_eur_bn


## The one figure a finance bill's verdict carries: the deficit a year, before and after.
## A surplus is never a negative deficit (the author, 2026-11-28).
static func deficit_words(before: float, after: float) -> String:
	var a := EffectsStrip.whole_text(absf(before))
	var b := EffectsStrip.whole_text(absf(after))
	# What prints as nothing is neither side.
	if b == EffectsStrip.whole_text(0.0):
		return Strings.t("The budget is balanced.")
	var surplus := after < 0.0
	if (before < 0.0) != surplus:
		if surplus:
			return Strings.t("Deficit %s → surplus %s a year.") % [a, b]
		return Strings.t("Surplus %s → deficit %s a year.") % [a, b]
	if a == b:
		if surplus:
			return Strings.t("The surplus stays at %s a year.") % b
		return Strings.t("The deficit stays at %s a year.") % b
	if surplus:
		return Strings.t("Surplus: %s → %s a year.") % [a, b]
	return Strings.t("Deficit: %s → %s a year.") % [a, b]


## The projects a finance text takes with it when it is voted down or `withdrawn`, "" when it carried none. Their own
## cards left the inbox at tabling (#510), so this is the player's only word that the hospital did not happen.
static func fell(state, loader, bill: Dictionary, withdrawn := false) -> String:
	var ns = state.player()
	var regions := {}
	for region in loader.regions.get(ns.id, []):
		regions[String(region.id)] = String(region.region_name)
	var names := PackedStringArray()
	for programme in bill.get(FinanceRows.UNITS, []):
		if Lines.is_line(programme):
			names.append(RegisterLines.drawn_name(loader, programme))
			continue
		var where := PackedStringArray()
		for row in programme.get("rows", []):
			where.append(String(regions.get(String(row["region"]), row["region"])))
		var unit := Strings.row_name("units", Units.row(loader, String(programme["type"])))
		var named := "%s, %s" % [unit, ", ".join(where)]
		if where.size() > REGIONS_NAMED:
			named = Strings.tn("%s, %d region", "%s, %d regions", where.size()) % [unit, where.size()]
		names.append(Strings.t("Closure: %s") % named if String(programme.get("op", "")) == UnitsK.OP_DEMOLISH else named)
	var programmes: Dictionary = bill.get(FinanceRows.PROGRAMMES, {})
	for action in loader.investment_actions:
		if programmes.values().has(String(action.id)):
			names.append(Strings.row_name("investment-actions", action))
	var funds: Dictionary = bill.get(FinanceRows.FUNDS, {})
	for row in funds.get("start", []):
		var id := String(row["region_id"])
		names.append(Strings.t("Regional fund, %s") % regions.get(id, id))
	for row in RegionFunds.open_funds(ns):
		if (funds.get("stop", []) as Array).has(String(row["id"])):
			var id := String(row["region_id"])
			names.append(Strings.t("End of the regional fund, %s") % regions.get(id, id))
	if names.is_empty():
		return ""
	var rest := names.size() - FELL_NAMED
	if rest <= 1:
		var all := Strings.t("Withdrawn with the bill: %s.") if withdrawn else Strings.t("Fell with the bill: %s.")
		return all % "; ".join(names)
	var counted := Strings.tn("Withdrawn with the bill: %s; and %d more.", "Withdrawn with the bill: %s; and %d more.", rest) 		if withdrawn else Strings.tn("Fell with the bill: %s; and %d more.", "Fell with the bill: %s; and %d more.", rest)
	return counted % ["; ".join(names.slice(0, FELL_NAMED)), rest]


## A queued finance bill taken out of the queue never reached a vote, but the projects riding it went back with it
## (they live only in the queue's entry): the card says which, in the words of a withdrawal. A queued law carries none.
static func unqueued(main, entry: Dictionary) -> void:
	if not entry.has("finance"):
		return
	var lost := fell(main._state, main._loader, entry["finance"], true)
	var body := ("%s %s" % [Strings.t("Nothing is voted on it; the books stand as they were."), lost]).strip_edges()
	fiscal(main, [Strings.t("Finance bill taken out of the queue"), body], {"lost": lost})


## The footer's card, [title, body]. A withdrawal that took projects with it stands like a verdict: folded into
## "News" it would take them as silently as before.
static func fiscal(main, note: Array, tabling: Dictionary) -> void:
	var card: String = main._hud.inbox.callv("push", note)
	if String(tabling.get("lost", "")) != "":
		main._hud.inbox.settle_card(String(_standing.get(main.get_instance_id(), "")))
		_stand(main, card)


## The close's Division step: the month's verdict, then the queue's heads tabled behind it.
static func card_division(main, report: Dictionary) -> void:
	_card_verdict(main, report)
	card_queue(main, report)


## V5.3 e PR 2: each head the queue promoted at this close (report `queue`). A refused
## one is dropped, so its card is the player's only word of it: the slot may already hold
## the next bill, which hides the Legislature's last-result line. A tabled or forced one
## gets the card a press would have pushed, which its division then sets in place.
static func card_queue(main, report: Dictionary) -> void:
	for result in report.get("queue", []):
		var law_id := String(result.get("law_id", ""))
		var title := Strings.law_name(main._law_panel._find_law(law_id), law_id)
		if bool(result.get("refused", false)):
			ResultTone.push(main._hud.inbox, title, Strings.t("Dropped from the queue: %s") % body(result), ResultTone.BLOCKED)
		else:
			push(main, title, result)


## The division at the close: its verdict set in place on the card the tabling pushed,
## raised as the news it is. A new card only when that one is gone: dismissed, or a load.
static func _card_verdict(main, report: Dictionary) -> void:
	card_ownership_refusal(main)
	# Read and dropped first: a close with no result must not leave a baseline for a later one.
	var key: int = main.get_instance_id()
	var before: Variant = _deficit_before.get(key)
	_deficit_before.erase(key)
	var result: Dictionary = report.get("division", {})
	if result.is_empty():
		return
	var law_id := String(result.get("law_id", ""))
	var finance := bool(result.get("finance", false))
	var figure := ""
	if finance and before != null:
		figure = deficit_words(float(before), _deficit_bn(main._state))
	if finance and not bool(result.get("passed", false)):
		var lost := fell(main._state, main._loader, result.get("finance_bill", {}))
		figure = lost if figure.is_empty() else ("%s %s" % [figure, lost]).strip_edges()
	var text := body(result, main._loader.parties.get(main._state.player().id, []), figure)
	var tabled: Dictionary = _tabled.get(main.get_instance_id(), {})
	_tabled.erase(main.get_instance_id())
	# V5.3-0 (d): the division is where a tabled bill is won or lost, so its sting
	# plays here (run_proposal's call only ever sees a 49.3; #223 pass 1).
	LawVerdict.sting(main, result, main._state.player())
	var card := String(tabled.get("card", ""))
	if String(tabled.get("law_id", "")) == law_id and main._hud.inbox.lane_of(card) != "":
		main._hud.inbox.set_body(card, text)
		ResultTone.mark(main._hud.inbox, card, tone(result, main._state.player()))
		main._hud.inbox.raise_card(card)
	else:
		card = ResultTone.push(main._hud.inbox, Strings.law_name(main._law_panel._find_law(law_id), law_id), text, tone(result, main._state.player()))
	if finance:
		_stand(main, card)


## The finance verdict, or a withdrawal naming projects, stands at the top of the inbox, whole: as a plain note it folded into the
## "News: N" line and the player only found it in Parliament (the V5.3 closing gate, pain 10).
static func _stand(main, card: String) -> void:
	_standing[main.get_instance_id()] = card
	main._hud.inbox.head_card(card)
	main._hud.inbox.keep_whole(card)


## How the card's result landed (#222 QA T3: the vote is met on this card, so it
## carries the tone the Legislature's verdict line does). A tabled, withdrawn or
## scheduled bill has no verdict yet; a refusal is BLOCKED; a forced bill whose
## censure carried brought the government down.
static func tone(result: Dictionary, ns) -> String:
	if bool(result.get("refused", false)):
		return ResultTone.BLOCKED
	if bool(result.get("tabled", false)) or bool(result.get("withdrawn", false)) \
			or bool(result.get("referendum_route", false)) or not result.has("passed"):
		return ""
	if bool(result.get("forced", false)) and bool(result.get("censure", {}).get("carried", false)):
		return ResultTone.BAD
	return LawVerdict.tone(result, ns)


## Article 49.3: adopted with no division, then the censure it invites.
static func _forced(censure: Dictionary, struck := false) -> String:
	if censure.is_empty():
		return Strings.t("Adopted without a vote; the court struck it down.") if struck else Strings.t("Adopted without a vote.")
	var motion := Strings.t("Adopted without a vote; the censure motion that followed had %d for, %d needed.") % [
		int(censure.get("for_seats", 0)), int(censure.get("threshold", 0))]
	var outcome := Strings.t("It carried: the government falls.") if bool(censure.get("carried", false)) \
		else Strings.t("It failed: the government stays, but the court struck the bill down.") if struck \
		else Strings.t("It failed: the bill stands.")
	return "%s %s" % [motion, outcome]


## The law a referendum in flight asks the country about, or "" (main reads it
## before the month's Legislature step, so card_referendum can see it resolve).
static func referendum_in_flight(ns) -> String:
	return Referendum.pending_law_id(ns) if ns != null else ""


## The country's answer (#223 pass 2): a referendum that resolved at this month's
## Legislature step gets its card and the vote's sting -- the bill's own division
## only put it to the country (RISKY, no sting), so this is where it is won or
## lost. A withdrawal is the player's own act on the panel, before the step: the
## snapshot is already empty and nothing plays.
static func card_referendum(main, before_law_id: String) -> void:
	card_ownership_refusal(main)
	var ns = main._state.player()
	if before_law_id == "" or ns == null or Referendum.pending_law_id(ns) == before_law_id:
		return
	var answer: Dictionary = ns.last_referendum_result
	if String(answer.get("law_id", "")) != before_law_id or bool(answer.get("withdrawn", false)):
		return
	var passed := bool(answer.get("passed", false))
	var share := roundi(float(answer.get("yes_share", 0.0)) * 100.0)
	var text := Strings.t("Carried by the country: %d%% voted yes.") % share if passed \
		else Strings.t("Refused by the country: %d%% voted yes.") % share
	ResultTone.push(main._hud.inbox, Strings.law_name(main._law_panel._find_law(before_law_id), before_law_id),
		text, ResultTone.GOOD if passed else ResultTone.BAD)
	Music.moment(main, "vote_passed" if passed else "vote_failed")  # i18n: ok moment ids


## The line for an ownership bill that passed and started nothing -- a walk-out hold, a
## process already under way, a firm no longer eligible (Bills.adopt stamps it `by_law`).
## "" when this month has none. Without it the law passes in silence: the vote's card
## says "Carried" and the firm never moves, which reads as a bug (the card's finding).
static func ownership_line(state, ns, loader) -> String:
	var result: Dictionary = ns.last_company_result if ns != null else {}
	if not bool(result.get("by_law", false)) or int(result.get("month", -1)) != int(state.year) * 12 + int(state.month):
		return ""
	var firm: String = loader.firm_name(ns.id, String(result.get("company_id", "")))
	if String(result.get("reason", "")) == "":
		return Strings.t("The law passed, but nothing started on %s: it no longer qualifies.") % firm
	return Strings.t("The law passed, but nothing started on %s: %s") % [firm,
		Strings.t(String(result.get("reason", "")))]  # i18n: row-ok the sim's reason, its English the msgid


## That line as one card, once. Called wherever a bill can be adopted -- the division, the
## release of a held bill or a referendum, the press of a 49.3 -- since the refusal
## is written inside the adoption, whichever door it came through.
static func card_ownership_refusal(main) -> void:
	var ns = main._state.player()
	var line := ownership_line(main._state, ns, main._loader)
	if line == "":
		return
	var stamp := "%d|%s|%s" % [int(ns.last_company_result["month"]), ns.last_company_result["company_id"], ns.last_company_result["action_id"]]
	if _told.get(main.get_instance_id(), "") == stamp:
		return
	_told[main.get_instance_id()] = stamp
	ResultTone.push(main._hud.inbox, Strings.t("Law passed, nothing started"), line, ResultTone.BLOCKED)
