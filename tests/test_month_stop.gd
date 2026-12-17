extends SceneTree

## Headless test: godot --headless --script res://tests/test_month_stop.gd
## Non-zero exit on any failure.
##
## 0.5.5, one decision stop a month (month_stop.gd): what the pick takes and in what order, then
## the real scene -- the stop at the month's end (after the Audiences and QuietEvent steps), what
## releases it, and that a card the player passed over never stops the clock again.

const MonthStop = preload("res://src/ui/month_stop.gd")
const DeskCards = preload("res://src/ui/desk_cards.gd")
const HoldReason = preload("res://src/ui/hold_reason.gd")
const AudienceDriver = preload("res://src/ui/audience_driver.gd")
const Audiences = preload("res://src/sim/audiences.gd")
const BriefingDriver = preload("res://src/ui/briefing_driver.gd")
const Trends = preload("res://src/ui/trends.gd")

const EVENT := "for_arms_export_row"
const KEY := "event:" + EVENT
const OTHER := "bond_yield_wobble"

var _failures: Array[String] = []
var _main
var _frame := 0


func _init() -> void:
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 3:
		return false
	_main._clock.set_process(false)
	# No programme offer: its hold is not this test's.
	var ns = _main._state.player()
	ns.programme_chosen_term = ns.terms_served
	_main._enforce_term_start_programme()
	_check_the_pick()
	_check_an_event_stop()
	_check_an_event_that_comes_back()
	_check_a_request_stop()
	_check_a_turn_that_already_holds()
	_check_a_stop_played_past()
	_check_the_turn_after_a_request_stop()
	_check_a_stop_over_an_older_card()
	_finish()
	return true


func _now() -> int:
	return int(_main._state.year) * 12 + int(_main._state.month)


func _entry(months_left: int, arrived: int, quiet := false) -> Dictionary:
	var entry := {"event_id": EVENT, "event_name": "x", "months_left": months_left, "severity": 1,
		"category": "foreign", "arrived": arrived}
	if quiet:
		entry["never_holds"] = true
	return entry


func _row(id: String, arrived: int, deadline: int, differs := true) -> Dictionary:
	return {"id": id, "person_id": "p", "object": "meter:x", "stance": "for", "status": "pending",
		"arrived_month": arrived, "deadline_month": deadline, "differs": differs}


func _reset() -> void:
	var ns = _main._state.player()
	ns.in_government = true
	ns.event_queue.clear()
	ns.audience_requests.clear()
	for card in _main._event_cards.keys():
		_main._hud.inbox.dismiss(card)
	_main._event_cards.clear()
	_main._unseen_events.clear()
	_main._month_stopped.clear()
	AudienceDriver.refresh(_main)
	_main._holds.stop()


func _pick(stopped := {}) -> Dictionary:
	return MonthStop.pick(_main._state, _main._loader, _now(), stopped)


func _check_the_pick() -> void:
	_reset()
	var ns = _main._state.player()
	var now := _now()
	ns.event_queue.append(_entry(3, now))
	_check(_pick().get("first", "") == KEY, "a meaningful entry that arrived this month should be picked: %s" % _pick())
	ns.event_queue[0] = _entry(3, now, true)
	_check(_pick().get("first", "") == KEY, "a quiet-month arrival is not picked as the month's decision")
	ns.event_queue[0] = _entry(1, now - 2)
	_check(_pick().get("first", "") == KEY, "the load case: an older entry in its last month, nothing stopped, is not picked")
	_check(_pick({KEY: false}).is_empty(), "a card already stopped on stops the clock again in its last month")
	ns.event_queue[0] = _entry(3, now - 1)
	_check(_pick().is_empty(), "an older entry with months to run is picked")
	ns.event_queue[0] = _entry(2, now)
	ns.audience_requests.append(_row("r1", now - 2, now))
	var both := _pick()
	_check(both.get("first", "") == MonthStop.key_request("r1") and both.get("due", []).size() == 2,
		"a request in its last month does not rank before an event with two months left: %s" % both)
	ns.audience_requests[0] = _row("r1", now, now + 2, false)
	_check(_pick().get("first", "") == KEY, "a request whose answers differ on nothing is picked")
	ns.audience_requests[0]["called"] = true
	_check(_pick().get("due", []).size() == 2, "a request the game called is not a decision")
	ns.in_government = false
	_check(_pick().is_empty(), "a president out of government still gets a stop")


func _check_an_event_stop() -> void:
	_reset()
	var ns = _main._state.player()
	ns.event_queue.append(_entry(3, _now(), true))
	BriefingDriver.month_end(_main, {})
	_check(_main._holds.holds("decision") and _main._unseen_holds(), "the month's end does not stop on its event")
	_check(_main._event_cards.values().has(EVENT), "the stop put up no card")
	_check(String(HoldReason.line(_main)["cause"]).begins_with("Answer"), "the clock does not say why: %s" % HoldReason.line(_main))
	_check(_main._month_stopped.has(KEY), "the stop is not remembered")
	_main._hud.inbox.dismiss(_main._event_cards.keys()[0])
	_check(not _main._holds.holds("decision"), "closing the stop's card keeps the hold")
	ns.event_queue[0]["months_left"] = 1
	ns.event_queue[0]["arrived"] = _now() - 1
	DeskCards.month_stop(_main)
	_check(not _main._holds.holds("decision"), "a card the player passed over stops the clock again")


## The same event id again is a new card: after it left the desk, or redrawn before a turn saw it gone.
func _check_an_event_that_comes_back() -> void:
	_reset()
	var ns = _main._state.player()
	ns.event_queue.append(_entry(3, _now()))
	DeskCards.month_stop(_main)
	_main._holds.by_hand()
	ns.event_queue.clear()
	DeskCards.month_stop(_main)
	ns.event_queue.append(_entry(1, _now() - 1))
	DeskCards.month_stop(_main)
	_check(_main._holds.holds("decision"), "an event that left and came back never stops again")
	_main._holds.by_hand()
	ns.event_queue[0] = _entry(3, _now())
	DeskCards.month_stop(_main)
	_check(_main._holds.holds("decision"), "an event redrawn this month never stops again")


## A real request through the sim's own arrival, the month's UI half run on it.
func _arrive_request() -> String:
	var ns = _main._state.player()
	for person in _main._loader.people.get(String(ns.id), []):
		if person.wants.is_empty() or String(person.id) == String(ns.head_of_state_person_id):
			continue
		var arrived := []
		Audiences._arrive(ns, person, person.wants[0], _now(), arrived)
		if arrived.is_empty():
			continue
		for row in ns.audience_requests:
			row["differs"] = true
		AudienceDriver.after_month(_main, {"audience_requests": {"arrived": arrived, "lapsed": []}})
		return String(arrived[0]["id"])
	_failures.append("premise: no request arrived")
	return ""


func _check_a_request_stop() -> void:
	_reset()
	var id := _arrive_request()
	var lane = AudienceDriver.lane_of(_main)
	BriefingDriver.month_end(_main, {})
	_check(_main._holds.holds("decision") and _main._unseen_holds(), "the month's end does not stop on its request")
	var said: Dictionary = HoldReason.line(_main)
	_check(String(said["cause"]).begins_with("Answer ") and said["link"].get("card", "") == lane.card_of(id),
		"the clock does not name the request: %s" % said)
	# Another card's X settles the hold: the request's must stay.
	_main._hud.inbox.dismiss(_main._hud.inbox.push("a note", "a note"))
	_check(_main._holds.holds("decision"), "a plain card's X released the request's stop")
	lane.decline_requested.emit(id)
	_check(not _main._holds.holds("decision"), "a declined request still holds the clock")

	_reset()
	id = _arrive_request()
	DeskCards.month_stop(_main)
	var card: String = lane.card_of(id)
	_main._hud.inbox.card_closed.emit(card)
	_check(not _main._holds.holds("decision") and String(HoldReason.line(_main).get("subject", "")) == "",
		"the X on a stopped request leaves its line: %s" % HoldReason.line(_main))
	_main._hud.inbox.dismiss(card)
	_check(not _main._holds.holds("decision"), "a request's card closed still holds the clock")
	DeskCards.month_stop(_main)
	_check(not _main._holds.holds("decision"), "a request the player passed over stops the clock again")


func _check_a_turn_that_already_holds() -> void:
	for counted in [false, true]:
		_reset()
		var id := _arrive_request()
		if not counted:
			_main._hold_for_decision()
		DeskCards.month_stop(_main, counted)
		_check(_main._month_stopped.get(MonthStop.key_request(id), true) == false,
			"a turn that already holds did not mark the due request (counted %s)" % counted)
		if counted:
			_check(not _main._holds.holds("decision"), "an election's turn got a second stop")


## The player pressed play past a stop: the next one is named over the older card still
## unanswered, and the older request holds nothing any more.
func _check_a_stop_played_past() -> void:
	_reset()
	var ns = _main._state.player()
	ns.event_queue.append(_entry(3, _now()))
	DeskCards.month_stop(_main)
	_main._holds.by_hand()
	ns.event_queue[0]["arrived"] = _now() - 1  # last month's card by the next turn
	var id := _arrive_request()
	_main._month_stopped.erase(MonthStop.key_request(id))
	DeskCards.month_stop(_main)
	_check(HoldReason.line(_main).get("subject", "") == _main._loader.person_name(String(ns.audience_requests[0]["person_id"])),
		"a stop on a request names an older card: %s" % HoldReason.line(_main))
	_main._holds.by_hand()
	DeskCards.month_stop(_main)
	_main._unseen_events.clear()
	_main._hold_for_decision()
	_main._settle_decision()
	_check(not _main._holds.holds("decision"), "a request stopped on last month keeps a later hold")


## The next turn's own hold, taken before its month stop runs, names its own card.
func _check_the_turn_after_a_request_stop() -> void:
	_reset()
	var ns = _main._state.player()
	_arrive_request()
	DeskCards.month_stop(_main)
	_main._holds.by_hand()
	var entry := _entry(1, _now() - 2)
	ns.event_queue.append(entry)
	_main._unseen_events[EVENT] = false
	_main._card_events(int(_main._state.year), int(_main._state.month), {EVENT: entry}, Trends.snapshot_now(_main._state))
	var said: Dictionary = HoldReason.line(_main)
	_check(String(said.get("subject", "")) == "The export licence", "last month's request stop takes this turn's line: %s" % said)


## A played past, the next turn stops on B: the line and the raised card are B's.
func _check_a_stop_over_an_older_card() -> void:
	_reset()
	var ns = _main._state.player()
	ns.event_queue.append(_entry(3, _now()))
	DeskCards.month_stop(_main)
	_main._holds.by_hand()
	ns.event_queue[0]["arrived"] = _now() - 1
	var entry := _entry(3, _now())
	entry["event_id"] = OTHER
	ns.event_queue.append(entry)
	DeskCards.month_stop(_main)
	var card := String(HoldReason.line(_main).get("link", {}).get("card", ""))
	_check(String(_main._event_cards.get(card, "")) == OTHER, "the stop's line names an older card: %s" % HoldReason.line(_main))
	var top = _main._hud.inbox._cards.get(card)
	_check(top != null and top.get_index() == 0, "the stop's card is not the one raised")


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_month_stop: all checks passed")
		quit(0)
		return
	for f in _failures:
		printerr("FAIL: %s" % f)
	quit(1)
