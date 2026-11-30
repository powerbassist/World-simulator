extends RefCounted

## Audience requests -- V5.2b. People of the played nation ask to see the
## president; the president books, delegates or declines, and a request left
## unanswered past its window is a decline (the author's answer 3, 2026-10-21).
## The model is docs/audiences-model.md; the design, docs/design/v5.2-spec.md
## "An audience request (V5.2b)"; the bands, docs/design/bands-v5.2.md B1-B3.
##
## THE REQUEST IS THE LANE. `ns.audience_requests` is the REQUESTS lane the
## inbox shows, row for row, and MAX_PENDING caps it here -- so a request is
## counted where the player meets it (B1), and nothing between the sim and the
## card can drop one (the pre-mortem's cause 2). A request never holds the clock
## (decision-surfaces, the author's answer 2).
##
## ITS OWN TRIGGER (the pre-mortem's cause 1). The want ladder's edge trigger
## fires nothing in an idle term by design, so a request does not ride it: a
## person with a want the government does not serve asks on a seeded monthly
## hazard, and a programme entry that goes live invites the people whose wants
## name it. A grudge does not silence anyone -- the declined go on asking.
##
## THE PRICE IS THE EXISTING REGISTERS'. A decline writes a grudge and loyalty
## through Characters.price_refusal() (characters.gd stays their one writer) and
## a rapport loss through President (a's one writer); no third number. A lapse
## and a no-show cost exactly a decline; delegation a share of it.
##
## A leaf over its writers: constants, Characters and President (the registers'
## doors), Calendar (the diary is the scarcity) and Cycle (the seeded draw).
## Determinism: every draw is Cycle.unit_pair over an id, a salt and a month.

const K = preload("res://src/sim/audience_constants.gd")
const Characters = preload("res://src/sim/characters.gd")
const Staff = preload("res://src/sim/staff.gd")
const Offers = preload("res://src/sim/offers.gd")
const President = preload("res://src/sim/president.gd")
const Calendar = preload("res://src/sim/calendar.gd")
const CalendarK = preload("res://src/sim/calendar_constants.gd")
const Cycle = preload("res://src/sim/cycle.gd")
const AudienceTriggers = preload("res://src/sim/audience_triggers.gd")
const Dates = preload("res://src/sim/audience_dates.gd")
const Summons = preload("res://src/sim/audience_summons.gd")
## c1c: a crossed accomplice's broken word (Lies.cross) and its price constants.
const Lies = preload("res://src/sim/lies.gd")
const LK = preload("res://src/sim/lever_constants.gd")
const Delegation = preload("res://src/sim/delegation.gd")
const Lane = preload("res://src/sim/audience_lane.gd")
const QuietMonth = preload("res://src/sim/quiet_month.gd")
const Landings = preload("res://src/sim/request_landings.gd")
const WantTerms = preload("res://src/sim/want_terms.gd")


## One month of the played nation's lane: what is overdue lapses (priced), who
## asks arrives, and old resolved rows are pruned. {arrived, lapsed}, the rows as
## the card reads them. `meters` is the dict Characters.tick_month takes.
static func tick_month(state, loader, meters: Dictionary) -> Dictionary:
	var out := {"arrived": [], "lapsed": []}
	var ns = state.player()
	if ns == null:
		return out
	var now := _now(state)
	Lane.close_overtaken(state, ns, now, loader, meters)
	for row in ns.audience_requests:
		if not _overdue(row, now):
			continue
		var agreed := String(row.get("agreed", ""))
		if agreed != "":
			_close(row, agreed, now)
			continue
		_unbook(state, row)
		if K.is_summons(row):  # missed, or held and never closed: the president's own, unpriced
			_close(row, K.STATUS_SETTLED if String(row["status"]) == K.STATUS_HELD else K.STATUS_CANCELLED, now)
			continue
		# A called request costs a share of a decline (CALLED_LAPSE_SHARE's reason).
		var share: float = Landings.lapse_share(row)
		_price(state, ns, loader, row, share, K.DECLINE_RAPPORT * share, true)
		_close(row, K.STATUS_LAPSED, now)
		out["lapsed"].append(_view(row))
	_arrivals(state, ns, loader, meters, now, out["arrived"])
	_quiet_call(state, ns, loader, meters, now, out["arrived"])
	_prune(ns, now)
	return out


# --- Reads --------------------------------------------------------------------------

## The REQUESTS lane: every request waiting for an answer, oldest first.
static func pending(ns) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row in ns.audience_requests:
		if String(row.get("status", "")) == K.STATUS_PENDING:
			out.append(_view(row))
	return out


## The last month a request can be answered (audience_lane.gd's rule), for every
## surface that dates one.
static func answer_by(row: Dictionary) -> int:
	return Lane.answer_by(row)


static func waiting_count(ns) -> int:
	return pending(ns).size()


static func request(ns, request_id: String) -> Dictionary:
	var row := _row(ns, request_id)
	return {} if row.is_empty() else _view(row)


## Every day the request can be booked on, in date order, each with whether the diary
## can place it (audience_dates.gd: tomorrow to the deadline month's last day).
static func offered_dates(state, ns, request_id: String) -> Array[Dictionary]:
	return Dates.offered(state, ns, _row(ns, request_id))


## The first day the request can be booked on, or {} (audience_dates.gd: stops at it).
static func first_free_day(state, ns, request_id: String) -> Dictionary:
	return Dates.first_free(state, _row(ns, request_id))


## The card's three answers (request_landings.gd, where the rule lives since V5.3 B7).
static func answers(state, ns, loader, request_id: String) -> Dictionary:
	return Landings.answers(state, ns, loader, _row(ns, request_id))


## What a decline, a lapse or a no-show writes on the person's card now
## (request_landings.gd).
static func decline_price(ns, loader, request_id: String) -> Dictionary:
	return Landings.decline_price(ns, loader, _row(ns, request_id))


# --- Commands -------------------------------------------------------------------------

## Book any day from tomorrow to the last day of the deadline month the diary can
## place (audience_dates.gd; a chief's ends a month earlier). A refusal carries `code` (K.BOOK_*) and `reason` (audience_dates.refusal).
static func book(state, ns, loader, request_id: String, date: Dictionary) -> Dictionary:
	var row := _row(ns, request_id)
	if row.is_empty() or String(row["status"]) != K.STATUS_PENDING:
		return {"ok": false, "error": "this request is no longer waiting"}
	var refused := Dates.refusal(state, row, date)
	if not refused.is_empty():
		return refused.merged({"ok": false})
	var day := {"year": int(date["year"]), "month": int(date["month"]), "day": int(date["day"])}
	var result: Dictionary = Calendar.book(state, Dates.entry(row, day))
	if bool(result.get("ok", false)):
		row["status"] = K.STATUS_BOOKED
		row["date"] = day
		# The month the player booked a still-open request (a closed one has
		# resolved_month). Report-only, for the briefing's "what you decided"
		# (pre-gate B4): no rule reads it, so it moves no number, and an absent
		# stamp reads -1, "not booked", which every older save's rows were.
		row["acted_month"] = _now(state)
	return result if bool(result["ok"]) else Dates.taken(result["refusal"]).merged({"ok": false})


static func delegate(state, ns, loader, request_id: String) -> Dictionary:
	var row := _row(ns, request_id)
	if row.is_empty() or not K.OPEN.has(String(row["status"])) or K.is_summons(row):
		return {"ok": false, "error": K.SUMMON_NO_DELEGATE if K.is_summons(row) else "this request is no longer waiting"}
	_unbook(state, row)
	var snub := Delegation.snub(loader.person_by_id.get(String(row["person_id"])), String(row["object"]))
	var price := _price(state, ns, loader, row, K.DELEGATE_GRUDGE_SHARE, snub)
	# b2.1 (bands-v5.2.md "Delegation's commitment"): the minister answers in the
	# president's name that the want is served by the diary's horizon. Levers
	# judges it at its date: kept, a kindness; broken, the deferred share of the
	# grudge and a betrayal. V5.3-0 gate: the word carries the odds the card showed
	# (Delegation.odds, the same read as answers()), and the judge rolls on them.
	var chance := float(Delegation.odds(ns, loader, String(row["object"]), String(row.get("stance", "")))["chance"])
	if not President.commit(state, ns, loader, "delegated", String(row["person_id"]), String(row["object"]),
			_now(state) + CalendarK.BOOKING_HORIZON_MONTHS, false, chance):
		push_error("audiences: the delegation of '%s' wrote no commitment" % String(row["id"]))
	_close(row, K.STATUS_DELEGATED, _now(state))
	return {"ok": true, "error": "", "price": price}


static func decline(state, ns, loader, request_id: String) -> Dictionary:
	var row := _row(ns, request_id)
	if row.is_empty() or not K.OPEN.has(String(row["status"])):
		return {"ok": false, "error": "this request is no longer waiting"}
	_unbook(state, row)
	if K.is_summons(row):  # cancelling one's own summons: free, the day back
		# The parent's R-432-cancel ruling: called off before it is held, it gives back both stamps
		# (the month's one summons and the person's months) -- one key holds both. A no-show keeps them.
		ns.audience_summoned_month.erase(String(row["person_id"]))
		_close(row, K.STATUS_CANCELLED, _now(state))
		return {"ok": true, "error": "", "price": {}}
	var price := _price(state, ns, loader, row, 1.0, K.DECLINE_RAPPORT, true)
	_close(row, K.STATUS_DECLINED, _now(state))
	return {"ok": true, "error": "", "price": price}


## The booked day has come and the scene opens (Levers.open calls this): whatever
## is said, the president learns the person a little -- less the better they
## already know them, the curve every knowledge gain of the audience takes -- and
## being received earns RECEIVED_RAPPORT (b2.2), so an audience that ends in a
## refusal nets no rapport where a refusal by letter costs DECLINE_RAPPORT.
static func hold(state, ns, loader, request_id: String) -> Dictionary:
	var row := _row(ns, request_id)
	if row.is_empty() or String(row["status"]) != K.STATUS_BOOKED:
		return {"ok": false, "error": "this audience is not booked"}
	row["status"] = K.STATUS_HELD
	President.learn_from(state, ns, loader, String(row["person_id"]), K.KNOW_AUDIENCE)
	President.adjust_rapport(state, ns, loader, String(row["person_id"]), K.RECEIVED_RAPPORT)
	return {"ok": true, "error": ""}


## b2.1 (QA's R3 on #113): a lever worked in the held audience, so the request
## carries its agreement -- settled or promised -- and an audience the scene never
## closed ends as that agreement, not as a no-show.
static func agree(ns, request_id: String, outcome: String) -> bool:
	var row := _row(ns, request_id)
	if row.is_empty() or String(row["status"]) != K.STATUS_HELD or not [K.STATUS_SETTLED, K.STATUS_PROMISED].has(outcome) or K.is_summons(row):
		return false
	row["agreed"] = outcome
	return true


## b3, the G7 hook (V5.3c's builder calls it; nothing in b3 does): a person of this
## nation asks outside the hazard, about the object the caller names -- a private
## firm's chief executive on "price:<project>" -- under the lane's own rules. The
## president's staff never ask (V5.3-0, Staff.is_staff).
static func invite(state, ns, loader, person_id: String, object: String, stance: String) -> Dictionary:
	var person = loader.person_by_id.get(person_id)
	var now := _now(state)
	if person == null or not person_id.begins_with("%s_" % ns.id) or object == "":
		return {"ok": false, "error": "not someone of this nation", "request": {}}
	if Staff.is_staff(loader, person_id):
		return {"ok": false, "error": "staff do not ask", "request": {}}
	if Lane.open_count(ns, true) >= K.MAX_PENDING or not _may_ask(ns, person, President.leader_id(ns), now):
		return {"ok": false, "error": "they cannot ask now", "request": {}}
	var arrived := []
	_arrive(ns, person, {"object": object, "stance": stance}, now, arrived)
	return {"ok": true, "error": "", "request": arrived[0]}


## The summons (audience_summons.gd): the president asks to see a person of his nation.
static func summon(state, ns, loader, person_id: String, date: Dictionary) -> Dictionary:
	return Summons.summon(state, ns, loader, person_id, date)


static func summon_refusal(state, ns, loader, person_id: String) -> Dictionary:
	return Summons.refusal(state, ns, loader, person_id)


static func summon_days(state, person_id: String) -> Array[Dictionary]:
	return Summons.days(state, person_id)


## b3: a request answered by phone (Phone.dial) -- a lever that worked on a call
## settles it, a promise as promised, with no price and nothing learned (a call is
## not a hold); a booked day is given back.
static func answer(state, ns, request_id: String, outcome: String) -> Dictionary:
	var row := _row(ns, request_id)
	if row.is_empty() or not K.OPEN.has(String(row["status"])) or K.is_summons(row):  # a summons has nothing to answer
		return {"ok": false, "error": "this request is no longer waiting"}
	if not [K.STATUS_SETTLED, K.STATUS_PROMISED].has(outcome):
		return {"ok": false, "error": "not an outcome"}
	_unbook(state, row)
	_close(row, outcome, _now(state))
	return {"ok": true, "error": ""}


## How a held audience ended: settled, promised, or declined (priced as one).
static func settle(state, ns, loader, request_id: String, outcome: String) -> Dictionary:
	var row := _row(ns, request_id)
	if row.is_empty() or String(row["status"]) != K.STATUS_HELD:
		return {"ok": false, "error": "this audience is not being held"}
	if not [K.STATUS_SETTLED, K.STATUS_PROMISED, K.STATUS_DECLINED].has(outcome):
		return {"ok": false, "error": "not an outcome"}
	var price := {}
	if K.is_summons(row):  # no ask to refuse: a summons ends settled, unpriced
		outcome = K.STATUS_SETTLED
	elif outcome == K.STATUS_DECLINED:
		price = _price(state, ns, loader, row, 1.0, K.DECLINE_RAPPORT, true)
	_close(row, outcome, _now(state))
	return {"ok": true, "error": "", "price": price}


# --- The month's halves -----------------------------------------------------------------

## Pending past its window lapses; an audience booked or held in an earlier
## month and never closed is a no-show -- each costs a decline, once.
static func _overdue(row: Dictionary, now: int) -> bool:
	return Lane.overdue(row, now)


## Invitations first -- the asks outside the hazard (AudienceTriggers: an entry
## gone live, the month after a reshuffle) -- then the seeded monthly ask. The
## lane's cap and each person's cooldown bound both.
static func _arrivals(state, ns, loader, meters: Dictionary, now: int, arrived: Array) -> void:
	if int(ns.audience_lane_start) < 0:
		ns.audience_lane_start = now
	var people: Array = Staff.cast(loader, state.player_nation_id)
	var leader := President.leader_id(ns)
	var open := Lane.open_count(ns, true)
	var visiting := Lane.open_count(ns, false)
	for invited in AudienceTriggers.visitors(state, ns, loader, now):
		if visiting < K.MAX_PENDING_FOREIGN and _may_ask(ns, invited[0], leader, now):
			_arrive(ns, invited[0], invited[1], now, arrived)
			visiting += 1
	for invited in AudienceTriggers.chiefs(ns, loader, now):
		if _may_ask(ns, invited[0], leader, now):
			_arrive(ns, invited[0], invited[1], now, arrived)
	var leaders := WantTerms.authored_leaders(loader, state.player_nation_id)
	for invited in AudienceTriggers.invitations(state, ns, loader, meters, leaders, now):
		if open >= K.MAX_PENDING:
			return
		if _may_ask(ns, invited[0], leader, now):
			_arrive(ns, invited[0], invited[1], now, arrived)
			open += 1
	for person in people:
		if open >= K.MAX_PENDING:
			return
		if not _may_ask(ns, person, leader, now):
			continue
		var want := _unserved(ns, person, meters, leaders, now)
		if want.is_empty():
			continue
		var hazard := K.REQUEST_HAZARD * (K.REQUEST_STANDING_FLOOR + float(ns.person_standing.get(person.id, 0.0)))
		if Cycle.unit_pair(person.id, Cycle.salted(K.SALT_REQUEST, ns.draw_seed), now) < hazard:
			_arrive(ns, person, want, now, arrived)
			open += 1
	# THE MONTH-3 GUARANTEE (pre-gate B: the parent's decision on QA's call; B1's
	# amendment in #128). "Someone asked you something" is the tier's gate question
	# and the author plays one game, so a draw that brought none of the nation's
	# people by the lane's second month is answered in its third by the candidate
	# the hazard weighs most -- the highest standing, ties by id -- about the want
	# the draw would have asked. Once a game: the month comes once.
	if now == int(ns.audience_lane_start) + K.FIRST_REQUEST_BY_MONTH - 1 and not Lane.asked_ever(ns):
		_call_best(ns, people, leader, meters, leaders, now, arrived)


## V5.3 B7, THE QUIET-MONTH CALL's person branch (docs/design/v5.3-b7-density.md
## section 4; the author's calls of 2026-11-10). First every request this month brought
## is stamped `differs`: whether two of its answers leave the person in different
## feeling words (request_landings.gd; absent on an older row, read as true). Then a
## month in which nothing that counts arrived for the player (quiet_month.gd, over the
## month's stamps) calls the candidate the month-3 guarantee would, unless the lane is
## full or QUIET_ASKS_MAX people asked in the last year -- then the QuietEvent step
## after this one brings a minor event instead. The row is stamped `called` (absent,
## read as false), Audiences' answer to whether it called someone.
static func _quiet_call(state, ns, loader, meters: Dictionary, now: int, arrived: Array) -> void:
	for row in ns.audience_requests:
		if int(row.get("arrived_month", -1)) == now:
			row["differs"] = Landings.differs(state, ns, loader, row)
	if Lane.open_count(ns, true) >= K.MAX_PENDING or QuietMonth.asks_in_year(ns, now) >= K.QUIET_ASKS_MAX \
			or not QuietMonth.quiet(state, ns, loader, now):
		return
	var leaders := WantTerms.authored_leaders(loader, state.player_nation_id)
	if _call_best(ns, Staff.cast(loader, state.player_nation_id), President.leader_id(ns), meters, leaders, now, arrived, true):
		var row: Dictionary = ns.audience_requests.back()
		row["called"] = true
		row["differs"] = Landings.differs(state, ns, loader, row)


## The candidate the hazard weighs most, asked about the want the draw would have
## asked: the highest standing among those who may ask and want something unserved,
## ties by id. Whether anyone came. `spare_aggrieved`: the quiet-month call passes over
## anyone holding a grudge above QUIET_CALL_GRUDGE_MAX (the author's ruling on #317,
## a deviation from the spec's plain "highest standing"); the month-3 guarantee does not.
static func _call_best(ns, people: Array, leader: String, meters: Dictionary, leaders: Dictionary, now: int, arrived: Array, spare_aggrieved := false) -> bool:
	var best = null
	for person in people:
		if not _may_ask(ns, person, leader, now) or _unserved(ns, person, meters, leaders, now).is_empty() \
				or (spare_aggrieved and float(ns.person_grudges.get(person.id, 0.0)) > K.QUIET_CALL_GRUDGE_MAX):
			continue
		var st := float(ns.person_standing.get(person.id, 0.0))
		var best_st := -INF if best == null else float(ns.person_standing.get(best.id, 0.0))
		if st > best_st or (st == best_st and String(person.id) < String(best.id)):
			best = person
	if best != null:
		_arrive(ns, best, _unserved(ns, best, meters, leaders, now), now, arrived)
	return best != null


static func _may_ask(ns, person, leader: String, now: int) -> bool:
	if person.id == leader:
		return false
	if ns.audience_asked_month.has(person.id) \
			and now - int(ns.audience_asked_month[person.id]) < K.REQUEST_COOLDOWN_MONTHS:
		return false
	return Lane.open_request(ns, String(person.id)).is_empty()


## The first want the government does not serve and could (Characters.servable():
## no request for a party's leadership), read through the same door the edge
## trigger uses, or {}. In month `now`, a want a minister's kept word answered is
## still heard and skipped (Delegation.heard; -1, no month, skips none).
static func _unserved(ns, person, meters: Dictionary, leaders: Dictionary, now := -1) -> Dictionary:
	for want in person.wants:
		if Characters.servable(want) and not WantTerms.refused(ns, String(person.id), String(want["object"])) \
				and not Characters.want_served(ns, person, want, meters, leaders) and not Delegation.heard(ns, person.id, want["object"], now):
			return want
	return {}


static func _arrive(ns, person, want: Dictionary, now: int, arrived: Array) -> void:
	var row := {
		"id": "%s|%d" % [person.id, now],
		"person_id": String(person.id),
		"object": String(want["object"]),
		"stance": String(want["stance"]),
		"arrived_month": now,
		"deadline_month": now + K.REQUEST_WINDOW_MONTHS,
		"status": K.STATUS_PENDING,
		"date": {},
		"resolved_month": -1,
		# A chief comes to save a plant: a plea, with no envelope on it.
		"offer": {} if String(want["object"]).begins_with(K.FIRM_PREFIX) else Offers.offer_for(ns, person, now),
	}
	ns.audience_requests.append(row)
	ns.audience_asked_month[String(person.id)] = now
	arrived.append(_view(row))


static func _prune(ns, now: int) -> void:
	var kept: Array[Dictionary] = []
	for row in ns.audience_requests:
		var resolved := int(row.get("resolved_month", -1))
		if resolved >= 0 and now - resolved > K.RESOLVED_KEPT_MONTHS:
			continue
		kept.append(row)
	ns.audience_requests = kept


# --- Helpers ------------------------------------------------------------------------------

## A refusal's price at `share` of a decline's grudge, plus `rapport`.
## `crossed`: the request ends unserved by the president (a decline, a lapse, a
## no-show, an audience settled as declined), so an accomplice pays a broken word on
## top (c1c, rule 1). A delegation is not a crossing: a minister takes it on.
static func _price(state, ns, loader, row: Dictionary, share: float, rapport: float, crossed := false) -> Dictionary:
	var pid := String(row["person_id"])
	var person = loader.person_by_id.get(pid)
	if person == null:
		push_error("audiences: request '%s' names no person" % String(row["id"]))
		return {"grudge": 0.0, "loyalty": 0.0, "rapport": 0.0}
	var applied: Dictionary = Characters.price_refusal(ns, person, K.DECLINE_GRUDGE * share, K.DECLINE_LOYALTY * share)
	var before := President.rapport(ns, pid)
	President.adjust_rapport(state, ns, loader, pid, rapport)
	if crossed:
		Characters.refuse_holding(ns, person, String(row["object"]))  # rule (d): a holding asks once
		applied["grudge"] = float(applied["grudge"]) + float(Lies.cross(state, ns, loader, person, int(row.get("arrived_month", 0))).get("grudge", 0.0))
	applied["rapport"] = President.rapport(ns, pid) - before
	return applied


static func _close(row: Dictionary, status: String, now: int) -> void:
	row["status"] = status
	row["resolved_month"] = now


## A booked request answered another way gives its day back to the diary.
static func _unbook(state, row: Dictionary) -> void:
	if String(row["status"]) == K.STATUS_BOOKED:
		Calendar.cancel(state, Calendar.verb_key(Dates.entry(row, row["date"])))


static func _row(ns, request_id: String) -> Dictionary:
	for row in ns.audience_requests:
		if String(row.get("id", "")) == request_id:
			return row
	return {}


## A copy for readers, every month cast to int: rows come back from a JSON save
## with every number a float (the pledges precedent -- cast on every read).
static func _view(row: Dictionary) -> Dictionary:
	var date: Dictionary = row.get("date", {})
	return {
		"id": String(row.get("id", "")),
		"person_id": String(row.get("person_id", "")),
		"object": String(row.get("object", "")),
		"stance": String(row.get("stance", "")),
		"arrived_month": int(row.get("arrived_month", 0)),
		"deadline_month": int(row.get("deadline_month", 0)),
		"status": String(row.get("status", "")),
		"date": {} if date.is_empty() else {
			"year": int(date.get("year", 0)), "month": int(date.get("month", 0)), "day": int(date.get("day", 0))},
		"resolved_month": int(row.get("resolved_month", -1)),
		# V5.2c: absent on a request from before c, which came with no money.
		"offer": (row.get("offer", {}) as Dictionary).duplicate(),
	}


static func _now(state) -> int:
	return int(state.year) * 12 + int(state.month)
