extends RefCounted

## 0.5.5, one decision stop a month (the author, 2026-12-17: "1 arrêt/mois max"). Every arrival
## lands at the month's turn, so it is one rule there: the most urgent decision card never yet put
## before the player at a stop -- new this month, or in its last month -- gets the turn's one stop
## (desk_cards.month_stop). The stopped set is main's, not saved: after a load the first turn may
## stop on an older card, the safe side.
##
## Beside events and requests: an overrun ask, a regional unit warning, a sector warning and a
## council division the player swings, each on the card the game already shows for it. Their key
## carries the arrival's stamp (an ask's programme asks once), so the same subject coming back is a
## new key. A process ask has no inbox card, so it gets no stop.

const Events = preload("res://src/sim/events.gd")
const EventDraw = preload("res://src/sim/event_draw.gd")
const Audiences = preload("res://src/sim/audiences.gd")
const AudienceK = preload("res://src/sim/audience_constants.gd")
const Orgs = preload("res://src/sim/orgs.gd")
const RegisterWarning = preload("res://src/ui/register_warning.gd")
const CouncilCards = preload("res://src/ui/council_cards.gd")

const REQUEST := "request:"
## A warning never lapses: behind every card that does.
const NO_WINDOW := 99
## main's meta: the id of the latest "Sectors slipping" note.
const SECTOR_CARD := "sector_card"  # i18n: ok a meta key


static func key_event(event_id: String) -> String:
	return "event:" + event_id


static func key_request(request_id: String) -> String:
	return REQUEST + request_id


## {} when nothing is due, else {first, due}: the keys of the cards due, most urgent first (the
## window that ends first, ties to the newest arrival, then the key). Due, unless its key is in
## `stopped`: an event whose answers differ (EventDraw.meaningful), new this month or in its last;
## a request new this month whose answers differ or that the game called, and any pending request
## in its last month, whatever its answers. An overrun ask posted now or in its last month; a unit
## warning of this month whose answers differ; a sector warning entered now; a swung division opened
## now or in its last month (quiet_month.gd's tests and stamps).
static func pick(state, loader, now: int, stopped: Dictionary) -> Dictionary:
	var ns = state.player()
	if ns == null or not bool(ns.in_government):
		return {}
	var found: Array = []  # [months left, -arrived, key]
	for entry in ns.event_queue:
		var id := String(entry.get("event_id", ""))
		var left := int(entry.get("months_left", 0))
		var arrived := int(entry.get("arrived", -1))
		if stopped.has(key_event(id)) or not (arrived == now or left <= 1):
			continue
		var ev = Events.event_by_id(loader, id)
		if ev != null and EventDraw.meaningful(ns, ev):
			found.append([left, -arrived, key_event(id)])
	for row in ns.audience_requests:
		if String(row.get("status", "")) != AudienceK.STATUS_PENDING:
			continue
		var key := key_request(String(row.get("id", "")))
		var arrived := int(row.get("arrived_month", -1))
		var last := Audiences.answer_by(row)
		var decides: bool = arrived == now and (bool(row.get("differs", true)) or bool(row.get("called", false)))
		if not stopped.has(key) and (decides or last == now):
			found.append([last - now + 1, -arrived, key])
	for p in ns.unit_programmes:
		var ask: Dictionary = p.get("ask", {})
		var due := int(ask.get("due", 0))
		var posted := int(ask.get("posted", -1))
		if not ask.is_empty() and not p.has("answer") and (posted == now or due - 1 == now):
			_add(found, stopped, "overrun:%s" % p["id"], due - now, posted)
	for subject in ns.unit_warned:
		var row: Dictionary = ns.unit_warned[subject]
		if int(row.get("month", -1)) == now and bool(row.get("differs", true)):
			_add(found, stopped, "unit:%s|%d" % [subject, now], NO_WINDOW, now)
	var warnings: Dictionary = ns.sector_drift.get("warnings", {})
	for sector in warnings:
		if int((warnings[sector] as Dictionary).get("entered", -1)) == now:
			_add(found, stopped, "sector:%s|%d" % [sector, now], NO_WINDOW, now)
	for org_id in ns.orgs:
		var vote: Dictionary = Orgs.pending(state, org_id)
		if not bool(vote.get("player_swings", false)) or String(vote.get("player_vote", Orgs.VOTE_ABSTAIN)) != Orgs.VOTE_ABSTAIN:
			continue
		var opened := int(vote.get("opened_year", 0)) * 12 + int(vote.get("opened_month", 0))
		var left := int(vote.get("months_left", 0))
		if opened == now or left <= 1:
			_add(found, stopped, "council:%s|%d" % [org_id, opened], left, opened)
	if found.is_empty():
		return {}
	found.sort()
	var due: Array[String] = []
	for row in found:
		due.append(String(row[2]))
	return {"first": due[0], "due": due}


static func _add(found: Array, stopped: Dictionary, key: String, left: int, arrived: int) -> void:
	if not stopped.has(key):
		found.append([left, -arrived, key])


## The inbox card the game already shows for a warning, an ask or a division's key; "" for none up.
static func card_for(main, key: String) -> String:
	var rest := key.get_slice(":", 1)
	var card := ""
	match key.get_slice(":", 0):
		"overrun":
			card = _register_card(main, RegisterWarning.OVERRUN + rest)
		"unit":
			card = _register_card(main, RegisterWarning.SUBJECT + rest.get_slice("|", 0) + "|" + rest.get_slice("|", 1))
		"sector":
			card = String(main.get_meta(SECTOR_CARD, ""))
		"council":
			card = String((CouncilCards._told.get(main.get_instance_id(), {}) as Dictionary).get("council", ""))
	return card if main._hud.inbox.lane_of(card) != "" else ""


static func _register_card(main, subject: String) -> String:
	var cards: Dictionary = main.get_meta(RegisterWarning.CARDS, {})
	for card in cards:
		if String(cards[card]["subject"]) == subject and main._hud.inbox.lane_of(String(card)) != "":
			return String(card)
	return ""


## A new turn: last month's stop is over (the clock ran, so the player passed it or answered), and a
## key whose card is gone is dropped -- the same event id can come back as a new card. An entry
## stamped `now` is one: nothing this turn has stopped on it yet.
static func new_turn(ns, now: int, stopped: Dictionary) -> void:
	var live := {}
	for entry in ns.event_queue:
		if int(entry.get("arrived", -1)) != now:
			live[key_event(String(entry.get("event_id", "")))] = true
	for row in ns.audience_requests:
		if String(row.get("status", "")) == AudienceK.STATUS_PENDING:
			live[key_request(String(row.get("id", "")))] = true
	for key in stopped.keys():
		# A stamped key never comes back as another card: kept.
		if live.has(key) or not (String(key).begins_with("event:") or String(key).begins_with(REQUEST)):
			stopped[key] = false
		else:
			stopped.erase(key)


## A new turn, before new_turn: the events last month's stop held the clock for hold it no more (the clock
## ran, so the player passed or answered them). They stay on the desk, answerable; the lapse guard holds
## again in their last month. Left set, the next stop's answer could not let the clock go.
static func release_passed(main) -> void:
	var prefix := key_event("")
	for key in main._month_stopped:
		var value = main._month_stopped[key]
		var id := String(key).trim_prefix(prefix)
		if value is bool and value and String(key).begins_with(prefix) and main._unseen_events.has(id):
			main._unseen_events[id] = false


## [key, card id] of the warning, ask or division the month's stop holds for (its value in main's
## stopped set is the card), [] for none. The card gone, answered or closed, it holds no more.
static func held_card(main) -> Array:
	for key in main._month_stopped:
		var value = main._month_stopped[key]
		if value is String and main._hud.inbox.lane_of(value) != "":
			return [key, value]
	return []


## Whether the month's stop still holds for something other than a desk event.
static func holds(main) -> bool:
	return held_request(main) != "" or not held_card(main).is_empty()


## The request the month's stop holds the clock for, "" for none: marked true in main's stopped
## set and still waiting. Answered or lapsed, it holds no more.
static func held_request(main) -> String:
	var ns = main._state.player() if main._state != null else null
	if ns == null:
		return ""
	for row in ns.audience_requests:
		var id := String(row.get("id", ""))
		if main._month_stopped.get(key_request(id), false) and String(row.get("status", "")) == AudienceK.STATUS_PENDING:
			return id
	return ""
