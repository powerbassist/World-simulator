extends RefCounted

## 0.5.5, one decision stop a month (the author, 2026-12-17: "1 arrêt/mois max"). Every arrival
## lands at the month's turn, so it is one rule there: the most urgent decision card never yet put
## before the player at a stop -- new this month, or in its last month -- gets the turn's one stop
## (desk_cards.month_stop). The stopped set is main's, not saved: after a load the first turn may
## stop on an older card, the safe side.

const Events = preload("res://src/sim/events.gd")
const EventDraw = preload("res://src/sim/event_draw.gd")
const Audiences = preload("res://src/sim/audiences.gd")
const AudienceK = preload("res://src/sim/audience_constants.gd")

const REQUEST := "request:"


static func key_event(event_id: String) -> String:
	return "event:" + event_id


static func key_request(request_id: String) -> String:
	return REQUEST + request_id


## {} when nothing is due, else {first, due}: the keys of the cards due, most urgent first (the
## window that ends first, ties to the newest arrival). A card is a decision by the quiet-month
## call's own test (quiet_month.gd): answers that differ, or a request the game called.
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
	if found.is_empty():
		return {}
	found.sort()
	var due: Array[String] = []
	for row in found:
		due.append(String(row[2]))
	return {"first": due[0], "due": due}


## The request the month's stop holds the clock for, "" for none: marked true in main's stopped
## set and still waiting. Answered or lapsed, it holds no more.
static func held_request(main) -> String:
	var ns = main._state.player() if main._state != null else null
	if ns == null:
		return ""
	for row in ns.audience_requests:
		var id := String(row.get("id", ""))
		if bool(main._month_stopped.get(key_request(id), false)) and String(row.get("status", "")) == AudienceK.STATUS_PENDING:
			return id
	return ""
