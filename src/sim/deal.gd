extends RefCounted

## The audience as a deal -- V5.3 b, step 6 (docs/design/v5.3-ab.md section 5, option 1, the
## author's "Un marchandage concret"; the model is docs/audiences-model.md section 14). Why:
## the scene was three picks among ten buttons for a prize nobody could see ("déroutant").
##
## ONE ASK, ONE OFFER, THREE ANSWERS.
##   ask_of()    what they want, in the game's own objects: a bill, a portfolio, else a dated
##               word on the want when it is an act, else talk (call 2 B). Read when the audience opens, never stamped on the request,
##               so a card is never stale and no save carries it.
##   offer_of()  what they give: their faction's seats on the next bill, else their silence.
##   grant()     pay the ask, take the offer, no roll.
##   bargain()   one of three priced approaches (Levers.attempt, so the rolls, the spends, the
##               fog and the lies are the scene's as they were); a win is the smaller grant for
##               the same offer. The three attempts stay the scene's one tension: small talk
##               spends them too, and a Grant stays open when they run out.
##   Refuse      is Levers.close() with nothing agreed: a decline, priced once.
##
## THE DEAL IS TWO ROWS OF ns.commitments (no third register): the president's dated word and
## what the person owes (`pledge`, `silence`), each carrying `deal`, the request's id.
## CommitmentJudge judges them at their dates and lets each release the other.
##
## A CLOSING PLANT is the one ask besides a post that is paid now: Grant is the rescue and the
## smaller grant the buyer, so no word is written and a dated promise is not an approach.
##
## WHAT IS NOT HERE (each named in the PR): flatter and friendship as modifiers, with the lever bands re-measured on three approaches;
## a phone win still settles with no ask and no offer, B5's channel row unchanged.
##
## `answers()`, `ask_of()` and `offer_of()` write nothing. Read them on a redraw, not every frame:
## with a bill in hand an offer reads the division twice on a copy of the nation.

const K = preload("res://src/sim/deal_constants.gd")
const AK = preload("res://src/sim/audience_constants.gd")
const CalK = preload("res://src/sim/calendar_constants.gd")
const SC = preload("res://src/sim/shadow_constants.gd")
const Audiences = preload("res://src/sim/audiences.gd")
const Bills = preload("res://src/sim/bills.gd")
const Cabinet = preload("res://src/sim/cabinet.gd")
const Calendar = preload("res://src/sim/calendar.gd")
const Campaign = preload("res://src/sim/campaign.gd")
const Closures = preload("res://src/sim/closures.gd")
const DivisionTerms = preload("res://src/sim/division_terms.gd")
const Exposure = preload("res://src/sim/exposure.gd")
const LawMagnitude = preload("res://src/core/law_magnitude.gd")
const Legislature = preload("res://src/sim/legislature.gd")
const Levers = preload("res://src/sim/levers.gd")
const President = preload("res://src/sim/president.gd")
const Removal = preload("res://src/sim/removal.gd")
const Shadows = preload("res://src/sim/shadows.gd")
const RefusalRisk = preload("res://src/sim/refusal_risk.gd")
const MatterPeople = preload("res://src/sim/matter_people.gd")
const WantTerms = preload("res://src/sim/want_terms.gd")

## Why Grant and the counter wait while the money is on the table.
const MONEY_FIRST := "the money on the table is not answered yet"
const FIRM_GONE := "The plant is no longer waiting for an answer."


## The booked day has come: Levers' session, which this scene hands back on every call, with the
## ask fixed for the audience. {} when it cannot open.
static func open(state, ns, loader, request_id: String) -> Dictionary:
	var row := Audiences.request(ns, request_id)
	var session := Levers.open(state, ns, loader, request_id)
	if session.is_empty():
		return {}
	session["ask"] = ask_of(state, ns, loader, row)
	session["ask_object"] = String(session["ask"]["object"])
	return session


# --- Reads --------------------------------------------------------------------------------

## `row` a request as Audiences reads it. {kind, object, due_month, smaller_due_month}, with
## {law_id} on a bill and {portfolio, party_id, why_not} on a post, which has no due_month: it
## is paid now. A want that is no act of the president's (a programme's place, a meter) is
## {talk: true, why_not: AK.TALK_ONLY}: no word to give (call 2 B, WantTerms.is_act).
static func ask_of(state, ns, loader, row: Dictionary) -> Dictionary:
	var now := _now(state)
	var object := String(row.get("object", ""))
	if AK.is_summons(row):  # the president summoned them: no ask to grant or bargain over
		return {"kind": K.ASK_WORD, "object": object, "why_not": AK.SUMMON_NO_ASK, "due_month": now, "smaller_due_month": now}
	if object.begins_with(AK.FIRM_PREFIX):
		return _firm_ask(state, ns, loader, object)
	if object.begins_with("office:portfolio:"):
		var portfolio := object.substr("office:portfolio:".length())
		var party := President.party_id_of(ns, loader, String(row.get("person_id", "")))
		# Removal reads a party of "" as a Dismiss, and answers for that; the cabinet's rule is the one here.
		var why := Cabinet.refusal_reason(ns, portfolio, party) if party == "" else Removal.why_not(state, ns, portfolio, party)
		return {"kind": K.ASK_POST, "object": object, "portfolio": portfolio, "party_id": party,
			"why_not": why, "smaller_due_month": now + K.SMALLER_EXTRA_MONTHS}
	if object.begins_with("programme:") and String(row.get("stance", "")) == "sponsor":
		var law_id := _open_law_named(state, ns, loader, object.substr("programme:".length()))
		if law_id != "":
			var by := now + K.LAW_MONTHS
			return {"kind": K.ASK_LAW, "object": "law:%s" % law_id, "law_id": law_id, "due_month": by, "smaller_due_month": by + K.SMALLER_EXTRA_MONTHS}
	if not WantTerms.is_act(object):  # call 2 B: a programme or a meter is talk, no word to give
		return {"kind": K.ASK_WORD, "object": object, "talk": true, "why_not": AK.TALK_ONLY, "due_month": now, "smaller_due_month": now}
	var due := now + K.WORD_MONTHS
	return {"kind": K.ASK_WORD, "object": object, "due_month": due, "smaller_due_month": due + K.SMALLER_EXTRA_MONTHS}


## {kind: vote, law_id, party_id, seats, due_month, date} or {kind: silence, months, due_month}.
## `date` is the bill's day in the diary, {} for one already tabled. `seats` is what this word
## adds to the yes line of the division as it would fall now, so a person whose faction votes
## yes anyway has no vote to give (the parent's ruling, QA's read: 8 of 32 offers in France would
## have added nothing, and the strip would have said 427 seats where the division adds 251), and
## offers silence. Grant and Bargain write this read, so the row is what the card said.
static func offer_of(state, ns, loader, person_id: String) -> Dictionary:
	var now := _now(state)
	var party := President.party_id_of(ns, loader, person_id)
	var bill := _next_bill(state, ns, now)
	if int(ns.seats_by_party.get(party, 0)) > 0 and not bill.is_empty() and not _pledged(ns, person_id, String(bill["law_id"])):
		var gain := _seats_gained(state, ns, loader, person_id, bill)
		if gain > 0:
			return {"kind": K.OFFER_VOTE, "law_id": String(bill["law_id"]), "party_id": party, "seats": gain,
				"due_month": int(bill["due_month"]), "date": bill["date"]}
	return {"kind": K.OFFER_SILENCE, "months": K.SILENCE_MONTHS, "due_month": now + K.SILENCE_MONTHS}


## Refuse's priced risk, mockup C's card: {briefs, first_month, approval_pt, basis}, the
## briefs this person would run in the year after a refusal, the world as it stands
## (src/sim/refusal_risk.gd says what that projection can and cannot see). Copies the world:
## read it on a redraw, not every frame.
static func refusal_risk(state, _ns, loader, session: Dictionary) -> Dictionary:
	return {} if AK.is_talk(session) else RefusalRisk.of_refusal(state, loader, String(session.get("request_id", "")))  # no ask, no risk


## What their silence is worth, from Grant's side: the same figures with no refusal, the
## briefs a word of silence spares over its term.
static func silence_worth(state, _ns, loader, session: Dictionary) -> Dictionary:
	return {} if AK.is_talk(session) else RefusalRisk.of_silence(state, loader, String(session.get("request_id", "")))


## The people in the matter (mockup C's "Ask her about"): at most five person ids, ordered,
## maybe none -- src/sim/matter_people.gd says what links them.
static func people_in_matter(state, ns, loader, session: Dictionary) -> Array[String]:
	return MatterPeople.of(state, ns, loader, Audiences.request(ns, String(session.get("request_id", ""))))


## The scene's card, everything its strips need and nothing written:
##   ask, offer  as above;
##   money       the request's offer of money, with what taking it risks, shown first (the
##               author's ruling): {currency, amount_eur_m, evidence, found_in_a_year,
##               found_in_a_year_without, months_to_vote, found_by_the_vote,
##               found_by_the_vote_without, take: {ok, why_not}}, each "without" the same with
##               this money refused, since the first also counts all evidence already on the
##               books; the term's pair is -1 with no vote on the clock; or {};
##   grant       {ok, why_not}, and on a partner's post {removal}, Removal.price(); closed while
##               the money is unanswered;
##   bargain     {due_month, approaches}, each a Levers lever row, a promise's own date beside;
##   refuse      the price Levers.close() would charge with nothing agreed.
static func answers(state, ns, loader, session: Dictionary) -> Dictionary:
	var why := _grant_reason(ns, session)
	var approaches: Array = []
	var open := _approaches(ns, session)
	for row in Levers.offered(state, ns, loader, session):
		if open.has(String(row["lever"])):
			approaches.append(_corrupt_row(state, ns, loader, session, row) if String(row["lever"]) == K.CORRUPT_APPROACH else row)
	var grant_card := {"ok": why == "", "why_not": why}
	if String(session.get("ask", {}).get("kind", "")) == K.ASK_POST:
		grant_card["removal"] = Removal.price(state, ns, loader, String(session["ask"]["portfolio"]))
	return {
		"ask": session.get("ask", {}),
		# Once struck, the offer it took: the card reads the deal, not what would be on offer now.
		"offer": {} if AK.is_talk(session) else session.get("struck", offer_of(state, ns, loader, String(session.get("person_id", "")))),
		"money": {} if String(session.get("won", "")) != "" else _money(state, ns, loader, session),
		"grant": grant_card,
		"bargain": {"due_month": int(session.get("ask", {}).get("smaller_due_month", 0)), "approaches": approaches},
		"refuse": {} if AK.is_talk(session) else Audiences.decline_price(ns, loader, String(session.get("request_id", ""))),
	}


# --- Commands -----------------------------------------------------------------------------

## Pay the ask, take the offer: {ok, error, ask, offer, effects}. A refusal writes nothing.
static func grant(state, ns, loader, session: Dictionary) -> Dictionary:
	var why := _grant_reason(ns, session)
	if why != "":
		return {"ok": false, "error": why}
	return _grant(state, ns, loader, session)


## Take the money (the author's ruling of 2026-11-13, "Prendre = promettre + argent"): Grant,
## with the money and the evidence it leaves on top -- {ok, error, ask, offer, effects, paid,
## evidence}. Grant's effects, so Take buys what a deal buys; no attempt needed or spent, as
## Grant. Every refusal is read before the first write, so a refused Take writes nothing.
static func take(state, ns, loader, session: Dictionary) -> Dictionary:
	var why := _take_reason(state, ns, loader, session)
	if why != "":
		return {"ok": false, "error": why}
	var result := _grant(state, ns, loader, session)
	if bool(result["ok"]):
		result.merge(Shadows.pay_offer(state, ns, loader, session))
	return result


static func _grant(state, ns, loader, session: Dictionary) -> Dictionary:
	var ask: Dictionary = session["ask"]
	var pid := String(session["person_id"])
	var outcome := AK.STATUS_SETTLED
	if String(ask["kind"]) == K.ASK_POST:
		# The player's own command and not the seat primitive: a post taken from a partner is a
		# removal, priced as one, whichever door it goes through.
		var seated := Removal.reassign(state, loader, String(ask["portfolio"]), String(ask["party_id"]))
		if not bool(seated.get("ok", false)):
			return {"ok": false, "error": String(seated.get("error", ""))}
	elif String(ask["kind"]) == K.ASK_FIRM:
		var rescued := Closures.answer(state, ns, loader, String(ask["closure_id"]), "rescue")
		if not bool(rescued.get("ok", false)):
			return {"ok": false, "error": String(rescued.get("reason", ""))}
	else:
		if Levers.word_given(ns, pid, "promise_date", String(ask["object"])) != "":
			_hold_to(ns, pid, String(ask["object"]), int(ask["due_month"]))
		elif not President.commit(state, ns, loader, "promise", pid, String(ask["object"]), int(ask["due_month"])):
			return {"ok": false, "error": "the promise could not be made"}
		_link(ns, session)
		outcome = AK.STATUS_PROMISED
	session["won"] = "grant"
	var offer := _strike(state, ns, loader, session, outcome)
	var effects := Levers.outcome(state, ns, loader, loader.person_by_id.get(pid), "grant", true)
	return {"ok": true, "error": "", "ask": ask, "offer": offer, "effects": effects}


## One approach: Levers.attempt()'s result, and on a win {ask, offer} with the smaller grant
## written. A counter the person refuses binds nothing (the author's ruling of 2026-11-13, which
## replaced "Oui, parole donnée" here): no word, no date, and Grant and Refuse stay open.
static func bargain(state, ns, loader, session: Dictionary, approach: String, args := {}) -> Dictionary:
	if not _approaches(ns, session).has(approach) or (approach == K.CORRUPT_APPROACH and not Shadows.is_currency(String(args.get("currency", "")))):
		return {"ok": false, "error": "not an approach", "success": false, "spent": {}, "effects": {}}
	if not Shadows.offer(ns, session).is_empty():
		return {"ok": false, "error": MONEY_FIRST, "success": false, "spent": {}, "effects": {}}
	# A plant is paid for at once, so its bargain needs the plant still waiting, as Grant does,
	# read before the roll spends anything. A post or a word is bargained for a later date.
	var firm_why := _deal_reason(ns, session) if String(session.get("ask", {}).get("kind", "")) == K.ASK_FIRM else ""
	if firm_why != "":
		return {"ok": false, "error": firm_why, "success": false, "spent": {}, "effects": {}}
	var result := Levers.attempt(state, ns, loader, session, approach, args)
	if not bool(result.get("success", false)):
		return result
	var ask: Dictionary = session["ask"]
	var pid := String(session["person_id"])
	if String(ask["kind"]) == K.ASK_FIRM:
		var bought := Closures.answer(state, ns, loader, String(ask["closure_id"]), "buyer")
		if not bool(bought.get("ok", false)):
			return result.merged({"ok": false, "success": false, "error": String(bought.get("reason", ""))}, true)
		result["ask"] = ask
		result["offer"] = _strike(state, ns, loader, session, AK.STATUS_SETTLED)
		return result
	# A promise's own spend is the word, written on its win. A word given earlier (a phone
	# promise, which still binds win or lose) is taken up now: one word on one ask.
	if Levers.word_given(ns, pid, "promise_date", String(ask["object"])) == "":
		President.commit(state, ns, loader, "promise", pid, String(ask["object"]), int(ask["smaller_due_month"]))
	_link(ns, session)
	result["ask"] = ask
	result["offer"] = _strike(state, ns, loader, session, AK.STATUS_PROMISED)
	return result


# --- Helpers ------------------------------------------------------------------------------

## The approaches this ask takes. A plant is paid for now, so there is no date to promise. The
## corrupt bargain joins them on a person whose request came with money: the rare draw, which
## never falls on a principled person (the author's call: in ordinary audiences, rare). Read
## off the request, not the open offer: the counter waits for the money to be answered, and
## leaving it does not close the corrupt bargain (Interface's notes, point 5).
static func _approaches(ns, session: Dictionary) -> Array:
	var out: Array = K.APPROACHES.duplicate()
	if String(session.get("ask", {}).get("kind", "")) == K.ASK_FIRM:
		out.erase("promise_date")
	if not (Audiences.request(ns, String(session.get("request_id", ""))).get("offer", {}) as Dictionary).is_empty():
		out.append(K.CORRUPT_APPROACH)
	return out


## The bargain row with only its corrupt currencies, each with what doing it risks.
static func _corrupt_row(state, ns, loader, session: Dictionary, row: Dictionary) -> Dictionary:
	var out := row.duplicate()
	var pid := String(session["person_id"])
	out["currencies"] = []
	for currency in row.get("currencies", []):
		if Shadows.is_currency(String(currency["currency"])):
			var kind := String(SC.CURRENCY_EVIDENCE[String(currency["currency"])])
			(out["currencies"] as Array).append((currency as Dictionary).merged({
				"found_in_a_year": _within_a_year(Exposure.hazard_if(state, ns, loader, kind, pid, SC.ACT_EVIDENCE)),
				"found_in_a_year_without": _within_a_year(Exposure.hazard_if(state, ns, loader, kind, pid, 0.0))}))
	return out


## A closing plant, with the two prices the card shows: {rescue, buyer}, rows of
## Closures.answers(). `why_not` once the closure has stopped waiting.
static func _firm_ask(state, ns, loader, object: String) -> Dictionary:
	var closure := Closures.announced(ns, object.substr(AK.FIRM_PREFIX.length()))
	if closure.is_empty():
		return {"kind": K.ASK_FIRM, "object": object, "closure_id": "", "why_not": FIRM_GONE}
	var ask := {"kind": K.ASK_FIRM, "object": object, "closure_id": String(closure["id"]), "why_not": ""}
	for answer in Closures.answers(state, ns, loader, String(closure["id"])):
		if String(answer["id"]) == "rescue" or String(answer["id"]) == "buyer":
			ask[String(answer["id"])] = answer
	return ask


## Why Grant is closed, "" when it is open. Spent attempts do not close it: three failures
## leave the full price on the table. The money on the table is answered first (Interface's
## notes, point 1): Grant with it open would drop it for free, where leaving it costs regard.
static func _grant_reason(ns, session: Dictionary) -> String:
	var why := _deal_reason(ns, session)
	return MONEY_FIRST if why == "" and not Shadows.offer(ns, session).is_empty() else why


## Take's refusals: the deal's, then the money's. Writes nothing.
static func _take_reason(state, ns, loader, session: Dictionary) -> String:
	var why := _deal_reason(ns, session)
	return why if why != "" else Shadows.take_reason(state, ns, loader, session)


static func _deal_reason(ns, session: Dictionary) -> String:
	var why := Levers.open_reason(ns, session)
	if why != "":
		return why
	if String(session.get("won", "")) != "":
		return "they have already agreed"
	# The ask is read once, at the audience's open: a plant cut at its due month or answered
	# from the Industry card since is read live, or a deal would answer a plant no longer waiting.
	var ask: Dictionary = session.get("ask", {})
	if String(ask.get("kind", "")) == K.ASK_FIRM and String(ask.get("closure_id", "")) != "":
		var company := String(ask["object"]).substr(AK.FIRM_PREFIX.length())
		if String(Closures.announced(ns, company).get("id", "")) != String(ask["closure_id"]):
			return FIRM_GONE
	return String(ask.get("why_not", ""))


## What the person owes, written, and the audience's outcome stamped so a scene left open ends
## as this deal. The offer as written: a pledge the register refused falls back to silence.
static func _strike(state, ns, loader, session: Dictionary, outcome: String) -> Dictionary:
	var pid := String(session["person_id"])
	var deal := String(session["request_id"])
	var offer := offer_of(state, ns, loader, pid)
	var owed := "law:%s" % String(offer.get("law_id", ""))
	if String(offer["kind"]) != K.OFFER_VOTE or not President.pledge(state, ns, loader, pid, String(offer["law_id"]), int(offer["due_month"])):
		# Named for the deal, so what the judge lets go is this silence and no other.
		owed = "silence:%s" % deal
		offer = {"kind": K.OFFER_SILENCE, "months": K.SILENCE_MONTHS, "due_month": _now(state) + K.SILENCE_MONTHS}
		President.commit(state, ns, loader, "silence", pid, owed, int(offer["due_month"]))
	President.mark_rows(ns, owed, "deal", deal, pid)
	session["outcome"] = outcome
	session["struck"] = offer
	Audiences.agree(ns, deal, outcome)
	return offer


## The president's word on this ask joins the deal, and names the want it answers, so the
## person does not come back about it while the word stands (Delegation.heard).
static func _link(ns, session: Dictionary) -> void:
	var object := String(session["ask"]["object"])
	var pid := String(session["person_id"])
	President.mark_rows(ns, object, "deal", String(session["request_id"]), pid)
	President.mark_rows(ns, object, "want", String(session["object"]), pid)


## A word already given on this ask (a phone promise not believed still binds) is what Grant pays. Grant is the
## full price, so it holds the word to the ask's date when that is the nearer one -- and a day
## picked on the counter belongs to its month, so a word moved to another month drops it.
static func _hold_to(ns, pid: String, object: String, due: int) -> void:
	for row in President.commitments_with(ns, pid):
		if String(row["kind"]) == "promise" and String(row["object"]) == object and int(row["due_month"]) > due:
			President.mark_rows(ns, object, "due_month", due, pid)
			for stored in ns.commitments:
				if String(stored.get("kind", "")) == "promise" and String(stored.get("object", "")) == object and String(stored.get("person_id", "")) == pid:
					stored.erase("due_day")


## The first law a programme entry names that is open to the president now, or "".
static func _open_law_named(state, ns, loader, entry_id: String) -> String:
	for entry in loader.programme:
		if String(entry["id"]) == entry_id and entry.has("laws"):
			var open := {}
			for law in Legislature.available(ns, Bills.open(state, ns, loader)):
				open[String(law.id)] = true
			for law_id in entry["laws"]:
				if open.has(String(law_id)):
					return String(law_id)
	return ""


## What this person's word adds to the yes line, the division read twice as Division.forecast
## reads it, on a copy with the pledge written and on the nation without it. A copy and not a
## parameter on resolve_vote: every rule of the pledge, the cap and the peel stay the division's
## own. Not for every frame: it copies the nation (Removal.price's precedent).
static func _seats_gained(state, ns, loader, person_id: String, bill: Dictionary) -> int:
	var law = Legislature.open_law(state, ns, loader, String(bill["law_id"]))
	if law == null:
		return 0
	law = LawMagnitude.scaled(law, float(bill.get("scale", 1.0)))
	var route: bool = Legislature.takes_route(ns, law, bool(bill.get("referendum", false)))
	var parties: Array = loader.parties.get(ns.id, [])
	var copy = ns.duplicate_state()
	if not President.pledge(state, copy, loader, person_id, String(law.id), int(bill["due_month"])):
		return 0
	return int(Legislature.resolve_vote(copy, parties, law, route)["yes_seats"]) - int(Legislature.resolve_vote(ns, parties, law, route)["yes_seats"])


## The next bill the president brings: one already tabled, at its grade and route, else the
## earliest in the diary, or {}. {law_id, due_month, date}: a pledge stands until the division
## reads it, the tick after the bill's day.
static func _next_bill(state, ns, now: int) -> Dictionary:
	var tabled := String(ns.tabled_bill.get("law_id", ""))
	if tabled != "":
		return {"law_id": tabled, "due_month": now + 1, "date": {},
			"scale": float(ns.tabled_bill.get("scale", 1.0)), "referendum": bool(ns.tabled_bill.get("referendum", false))}
	var best := {}
	for entry in Calendar.booked(state):
		if String(entry.get("kind", "")) == CalK.KIND_LAW and String(entry.get("law_id", "")) != "" \
				and (best.is_empty() or _day(entry) < _day(best)):
			best = entry
	if best.is_empty():
		return {}
	return {"law_id": String(best["law_id"]), "due_month": int(best["year"]) * 12 + int(best["month"]) + 1,
		"date": {"year": int(best["year"]), "month": int(best["month"]), "day": int(best["day"])}}


static func _pledged(ns, person_id: String, law_id: String) -> bool:
	for row in President.pledges_on(ns, law_id):
		if String(row["person_id"]) == person_id:
			return true
	return false


## The money on the table and what taking it risks. The chance is the months after, read as the
## game reads them, on the evidence as it stands.
static func _money(state, ns, loader, session: Dictionary) -> Dictionary:
	var offer := Shadows.offer(ns, session)
	if offer.is_empty():
		return {}
	var amount := float(offer.get("amount_eur_m", 0.0))
	var evidence := amount * SC.EVIDENCE_PER_EUR_M
	var currency := String(offer.get("currency", ""))
	var pid := String(session["person_id"])
	var month := Exposure.hazard_if(state, ns, loader, currency, pid, evidence)
	var month_without := Exposure.hazard_if(state, ns, loader, currency, pid, 0.0)
	# The term (the author's ruling, point 2): the months to the vote that decides the office.
	# A vote this month leaves no month to be found in; a clock never set reads -1 for both.
	var months := Campaign.months_to_election(state, ns)
	var why := _take_reason(state, ns, loader, session)
	return {"currency": currency, "amount_eur_m": amount, "evidence": evidence,
		"found_in_a_year": _within_a_year(month), "found_in_a_year_without": _within_a_year(month_without),
		"months_to_vote": months, "found_by_the_vote": _within(month, months) if months >= 0 else -1.0,
		"found_by_the_vote_without": _within(month_without, months) if months >= 0 else -1.0,
		"take": {"ok": why == "", "why_not": why}}


static func _within_a_year(month: float) -> float:
	return _within(month, 12)


## A month's chance, held for `months` months: the same compounding as the year's figure.
static func _within(month: float, months: int) -> float:
	var clear := 1.0
	for i in months:
		clear *= 1.0 - month
	return 1.0 - clear


static func _day(entry: Dictionary) -> int:
	return (int(entry["year"]) * 12 + int(entry["month"])) * 32 + int(entry["day"])


static func _now(state) -> int:
	return int(state.year) * 12 + int(state.month)
