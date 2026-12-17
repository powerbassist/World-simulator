extends RefCounted

## V5.2b's wiring: the request lane, the Diary's audience days and the audience
## scene, joined to the sim's commands (src/sim/audiences.gd). Static over main's
## registers, as desk_cards.gd and diary_driver.gd are, so main.gd carries one
## register() and one routing call; everything a request does goes through here.
##
## The UI never writes a register (AGENTS.md rule 2): it reads Audiences, calls its
## commands (book, delegate, decline) and redraws from what they leave. A request
## card never holds the clock; the scene does, as a summit does -- and the scene's
## session, Levers', is audience_talks.gd's.

const PollCard = preload("res://src/ui/poll_card.gd")
const ResultTone = preload("res://src/ui/result_tone.gd")
const Audiences = preload("res://src/sim/audiences.gd")
const RequestLandings = preload("res://src/sim/request_landings.gd")
const AudienceK = preload("res://src/sim/audience_constants.gd")
const CalendarK = preload("res://src/sim/calendar_constants.gd")
const RequestLane = preload("res://src/ui/request_lane.gd")
const AudienceScene = preload("res://src/ui/audience_scene.gd")
const PersonCard = preload("res://src/ui/person_card.gd")
const Strings = preload("res://src/ui/strings.gd")
const AudienceTalks = preload("res://src/ui/audience_talks.gd")
const Words = preload("res://src/ui/lever_words.gd")
const PromiseList = preload("res://src/ui/promise_list.gd")
const PhoneDriver = preload("res://src/ui/phone_driver.gd")
const Feelings = preload("res://src/ui/feelings.gd")
const President = preload("res://src/sim/president.gd")
const ProposalNote = preload("res://src/ui/proposal_note.gd")
const PartyChip = preload("res://src/ui/party_chip.gd")
const DealWords = preload("res://src/ui/deal_words.gd")
const MonthPage = preload("res://src/ui/diary_month_page.gd")
const BookingWords = preload("res://src/ui/booking_words.gd")
const MonthStop = preload("res://src/ui/month_stop.gd")

const WINDOW := "audience"

## Per game scene (tests run several): {lane, scene, session, answered}.
static var _games := {}


static func register(main) -> void:
	# V5.3 screen 3: the docked file page, a workspace tab reached by a click on a card, registered
	# beside the other desk surfaces (briefing_driver.gd is at its size ceiling).
	preload("res://src/ui/files_driver.gd").register(main)
	# V5.3 screen 4: the Finances page (direction A), the first tab of its domain.
	preload("res://src/ui/finances_driver.gd").register(main)
	var lane := RequestLane.new()
	lane.attach(main._hud.inbox)
	var scene := AudienceScene.new()
	main._windows.register("audience", Strings.t("Audience"), scene, KEY_NONE, main.ICONS + "account_balance.svg")
	# The president's word sits in the Diary under its grid.
	var promises := PromiseList.new()
	main._calendar_panel._grid.promise_slot.add_child(promises)
	# booking_for: the request whose days the Diary shows (V5.3-0 (b2)), "" for none.
	# Presentation only: a load clears it.
	var game := {"lane": lane, "scene": scene, "session": {}, "answered": {}, "promises": promises,
		"slowed_for": {}, "booking_for": ""}
	_games[main.get_instance_id()] = game
	# The Go hands the keyboard a day only from the keys, as the column's See them (the #427 ruling).
	lane.book_requested.connect(func(id: String) -> void: _open_booking(main, id, main._calendar_panel.people.by_keys))
	lane.seen.connect(func(id: String) -> void: _seen(main, id))
	# 0.5.5: the X on the card the month stopped on passes it over, as an event card's does.
	main._hud.inbox.card_closed.connect(func(card_id: String) -> void:
		var held := MonthStop.held_request(main)
		if held != "" and lane.card_of(held) == card_id:
			main._month_stopped[MonthStop.key_request(held)] = false
			main._settle_decision())
	lane.delegate_requested.connect(func(id: String) -> void: _answer(main, id, Audiences.delegate(main._state, main._state.player(), main._loader, id)))
	lane.decline_requested.connect(func(id: String) -> void: _answer(main, id, Audiences.decline(main._state, main._state.player(), main._loader, id)))
	var book := func(id: String, date: Dictionary) -> void:
		var result := Audiences.book(main._state, main._state.player(), main._loader, id, date)
		# #431 pass 2 TAKE 1: the clock turned the picked day into today under the player's hand;
		# the pick was the first free day, so the first free day now is what they chose.
		if String(result.get("code", "")) == AudienceK.BOOK_PASSED:
			var first := Audiences.first_free_day(main._state, main._state.player(), id)
			if not first.is_empty():
				result = Audiences.book(main._state, main._state.player(), main._loader, id, first)
		game["booking_for"] = ""
		_answer(main, id, result)
		_seen(main, id)
	main._calendar_panel._grid.booked.connect(book)
	MonthPage.wire(main, game, func(id: String, keys: bool) -> void: _open_booking(main, id, keys),
		func(id: String, result: Dictionary) -> void: _answer(main, id, result), func() -> void: refresh(main),
		func(id: String) -> void: _seen(main, id))
	# Rework 1: the People roster's See books the same way, on the request's first free day.
	main._people_panel.see_requested.connect(book)
	main._people_panel.reassigned.connect(func(before: Dictionary, title: String) -> void: main._queue_effect(title, before))
	# Rework 1: a partner's line on the Majority tab opens its offices in People.
	main._government_panel.offices_requested.connect(func(party_id: String) -> void:
		main._windows.open("people")
		main._people_panel.show_offices(party_id))
	# A Go left without a day -- the Diary closed under it -- ends the player's action
	# as surely as a booking does.
	main._windows.closed.connect(func(id: String) -> void:
		if id != "calendar":
			return
		# A summons armed has no booking_for: it lets go with the Diary too (pass 2 TAKE 5).
		if not main._calendar_panel._grid.armed.is_empty():
			main._calendar_panel._grid.arm({})
		if String(game["booking_for"]) != "":
			var was := String(game["booking_for"])
			game["booking_for"] = ""
			_seen(main, was)
			refresh(main))
	# Each verb redraws the lane's side too: a promise made is in the Diary at once.
	scene.countered.connect(func(date: Dictionary) -> void:
		AudienceTalks.counter(main, game, date)
		refresh(main))
	scene.granted.connect(func() -> void:
		AudienceTalks.grant(main, game)
		refresh(main))
	scene.money_answered.connect(func(take: bool) -> void:
		AudienceTalks.money(main, game, take)
		refresh(main))
	scene.asked.connect(func(line_id: String, topic: String, args: Dictionary) -> void: AudienceTalks.ask(main, game, line_id, topic, args))
	scene.ended.connect(func() -> void: AudienceTalks.end(main, game))
	scene.closed.connect(func() -> void: _leave(main, game))
	# The frame's X ends it too: the hold the opening took goes with the window.
	main._windows.closed.connect(func(id: String) -> void:
		if id == WINDOW:
			_leave(main, game))
	# V5.2b b3, the phone: a request's "Call them" and a right click in People.
	PhoneDriver.register(main, func() -> void: refresh(main))
	lane.call_requested.connect(func(id: String) -> void:
		var pid := String(Audiences.request(main._state.player(), id).get("person_id", ""))
		PhoneDriver.open_call(main, pid, AudienceTalks.gossip_people(main, pid)))
	main._people_panel.call_requested.connect(func(pid: String) -> void:
		PhoneDriver.open_call(main, pid, AudienceTalks.gossip_people(main, pid)))
	main._calendar_panel._grid.call_requested.connect(func(pid: String) -> void:
		PhoneDriver.open_call(main, pid, AudienceTalks.gossip_people(main, pid)))
	main._hud.title_bar.requests_pressed.connect(func() -> void: open_oldest(main))
	# The month page counts the days left: it follows the day, and opens current. DEFERRED: main
	# mirrors the clock's day into the state on the same signal, connected after this one; at a
	# month's close the state still holds the old month's last day until the 1st arrives (QA play).
	main._clock.day_advanced.connect(func(_y: int, _m: int, _d: int) -> void: _month_page(main), CONNECT_DEFERRED)
	main._windows.opened.connect(func(id: String) -> void:
		if id == "calendar":
			_month_page(main))
	# A new game's Diary has its people and its cap before the first month closes (QA play).
	refresh(main)


## The month page alone, redrawn off the register (the lane's inbox cards keep their place). Not
## while the pointer is on the column: a redraw would drop a click mid-press.
static func _month_page(main) -> void:
	var people: Control = main._calendar_panel.people
	var hovered: Control = people.get_viewport().gui_get_hovered_control() if people.get_viewport() != null else null
	if main._state == null or not people.is_visible_in_tree() or (hovered != null and people.is_ancestor_of(hovered)):
		return
	var rows: Array = []
	for request in Audiences.pending(main._state.player()):
		rows.append(row_of(main, request))
	MonthPage.show(main, rows)


static func lane_of(main) -> RequestLane:
	return _games.get(main.get_instance_id(), {}).get("lane")


static func scene_of(main) -> AudienceScene:
	return _games.get(main.get_instance_id(), {}).get("scene")


## The lane and the mark, redrawn off the register: after a month, a load, an answer.
static func refresh(main) -> void:
	var game: Dictionary = _games.get(main.get_instance_id(), {})
	var ns = main._state.player() if main._state != null else null
	if game.is_empty() or ns == null:
		return
	var rows: Array = []
	var live := {}
	for request in Audiences.pending(ns):
		rows.append(row_of(main, request))
		live[String(request["id"])] = true
	# A card whose request left the register without an answer from here lapsed:
	# a refusal the sim has priced, said as a note (it never held anything).
	for id in game["lane"].request_ids():
		if not live.has(id) and not game["answered"].has(id):
			var gone := Audiences.request(ns, id)
			if String(gone.get("status", "")) == "lapsed":
				_note_lapse(main, game, main._loader.person_name(String(gone.get("person_id", ""))))
	# The Diary's days stop showing a request no longer waiting (answered from its
	# card, lapsed, booked elsewhere).
	if not live.has(String(game["booking_for"])):
		game["booking_for"] = ""
	game["lane"].show_requests(rows)
	MonthPage.show(main, rows)
	main._calendar_panel.booking.request = String(game["booking_for"])
	main._hud.title_bar.set_requests(Audiences.waiting_count(ns))
	game["promises"].show_rows(given_lines(main), judged_rows(main))


## A request read off the sim, in the words the card shows.
static func row_of(main, request: Dictionary) -> Dictionary:
	var ns = main._state.player()
	var loader = main._loader
	var id := String(request["id"])
	var answers := Audiences.answers(main._state, ns, loader, id)
	# The last month an answer is taken (Audiences.answer_by, the one rule).
	var last := Audiences.answer_by(request)
	# c1c rule 1: a person holding something on the president takes a refusal as a
	# broken word; the price already counts it (decline_price), the card says why.
	var price := Audiences.decline_price(ns, loader, id)
	return {"id": id, "person_id": String(request["person_id"]), "stance": String(request["stance"]), "object": String(request["object"]),
		"person": loader.person_name(String(request["person_id"])),
		"ask": PersonCard.object_text(loader, ns, String(request["object"]), request),
		"wants": "%s %s" % [Strings.t(PersonCard.stance_label(String(request["stance"]))),
			PersonCard.object_text(loader, ns, String(request["object"]), request)],
		"by": Words.when_long(last), "called": _called(main, request), "party": PartyChip.of(loader, ns, String(request["person_id"])),
		"price": Words.price_text(price, Feelings.of(ns, String(request["person_id"]))), "broken_word": price.has("broken_word"), "feel": Feelings.of(ns, String(request["person_id"])),
		"book": answers["book"], "delegate": answers["delegate"], "decline": answers["decline"],
		"delegate_hint": Words.delegate_hint(answers["delegate"])}.merged(_call_answer(main, String(request["person_id"]))).merged(_lapse(main, request))


## V5.3 B7: a request the game called lapses at a share of a decline (the author's B3
## ruling), the sim's price; an asked one lapses at the decline's, and carries no second.
static func _lapse(main, request: Dictionary) -> Dictionary:
	if not bool(request.get("called", false)):
		return {}
	var ns = main._state.player()
	return {"lapse_price": Words.price_text(RequestLandings.lapse_price(ns, main._loader, request), Feelings.of(ns, String(request["person_id"])))}


## B6: the month of a call made since the request came, 0 for none (a failed call leaves
## the request waiting, by design: the card says so instead of saying nothing).
static func _called(main, request: Dictionary) -> int:
	var month := int(main._state.player().phone_calls.get(String(request["person_id"]), -1))
	return month if month >= int(request["arrived_month"]) else 0


## The card's fourth answer: the sim's own refusal on it (spoken this month
## already), never a guess here.
static func _call_answer(main, pid: String) -> Dictionary:
	var why := String(PhoneDriver.Phone.options(main._state, main._state.player(), main._loader, pid)["why_not"])
	return {"call": {"ok": why == "", "reason": why}}


## The diary's outcome, its UI half: the scene for an audience, else the news card
## and, for a visit that landed, the summit (V2.4a / V2.4b).
static func on_appointment(main, outcome: Dictionary) -> void:
	if outcome.has("poll"):
		PollCard.arrived(main, outcome["poll"])
		return
	var entry: Dictionary = outcome["entry"]
	if String(entry.get("kind", "")) == CalendarK.KIND_AUDIENCE:
		open_scene(main, String(entry.get("action_id", "")))
		return
	var card: String = main._world_news.card_appointment(entry, String(outcome["label"]), bool(outcome["ok"]), String(outcome.get("reason", "")))  # i18n: row-ok DiaryDriver hands back a translated label
	if bool(outcome.get("tabled", false)):
		ProposalNote.remember(main, String(entry.get("law_id", "")), card)  # V5.2 b+ R2: the day's card takes the verdict
	if String(outcome["summit_target"]) != "":
		main._open_summit(String(outcome["summit_target"]), outcome["before"])


## The booked day: the audience opens (audience_talks.gd).
static func open_scene(main, request_id: String) -> void:
	var game: Dictionary = _games.get(main.get_instance_id(), {})
	var request := Audiences.request(main._state.player(), request_id)
	if not game.is_empty() and not request.is_empty() and AudienceTalks.open(main, game, row_of(main, request)):
		refresh(main)


## The month's UI half of the audiences, after their step: the lane and its mark
## (QA on #105: read at Events, the lane was a month behind the register), and the
## promises the month judged, a card each.
static func after_month(main, report: Dictionary) -> void:
	refresh(main)
	for row in report.get("polls", []):
		PollCard.arrived(main, row)
	AudienceTalks.card_verdicts(main, report)
	# The author's "Ralentir à l'arrivée" (2026-10-24): a month that brings a
	# request drops the clock to speed 1. Not a stop -- a request never holds --
	# but at speed 3 its two months were ten seconds, gone while the player read
	# another panel (QA's pre-gate B CALL 1). A lapse alone does not slow it.
	var arrived: Array = report.get("audience_requests", {}).get("arrived", [])
	if not arrived.is_empty():
		_slow_for(main, arrived)
		main._hud.title_bar.pulse_requests()


## The author's "Revenir à ta vitesse après" (2026-10-30): the speed an arrival
## took is given back once the player has SEEN a request it slowed for (_seen).
## A second arrival while slowed keeps the first speed to give back.
static func _slow_for(main, arrived: Array) -> void:
	var game: Dictionary = _games.get(main.get_instance_id(), {})
	if game.is_empty():
		return
	for row in arrived:
		game["slowed_for"][String(row.get("id", ""))] = true
	main._holds.slow()
	main._hud.clock_cluster.refresh(main._clock)


## A request the arrival slowed for was seen -- its card clicked, answered or
## closed, or raised by the title bar's mark: the speed comes back, unless the
## player picked one themselves meanwhile (the owner then owes nothing).
static func _seen(main, request_id: String) -> void:
	var game: Dictionary = _games.get(main.get_instance_id(), {})
	if game.is_empty() or not game["slowed_for"].has(request_id):
		return
	game["slowed_for"] = {}
	main._holds.give_back_speed()
	main._hud.clock_cluster.refresh(main._clock)


## The "requests waiting" mark's click: the inbox back over a tab, and the
## OLDEST request -- the first to lapse -- raised to the top of its lane. By
## arrival month, not the register's order: an invitation can be appended after
## a younger ask. Refused under a scene, as the sidebar's Inbox entry is.
static func open_oldest(main) -> void:
	var ns = main._state.player() if main._state != null else null
	if ns == null or not main._stack.accepts_hotkeys():
		return
	var oldest := {}
	for request in Audiences.pending(ns):
		if oldest.is_empty() or int(request["arrived_month"]) < int(oldest["arrived_month"]):
			oldest = request
	if oldest.is_empty():
		return
	main._hud.inbox.slide_in()
	main._hud.inbox.raise_card(lane_of(main).card_of(String(oldest["id"])))
	# The mark shows every waiting request, so it sees them all -- the oldest may
	# predate the arrival that slowed the clock (QA's RECORD on #207).
	for request in Audiences.pending(ns):
		_seen(main, String(request["id"]))


## Every promise and IOU in flight, worded, soonest due first (the sim's order).
static func given_lines(main) -> Array:
	var out: Array = []
	var ns = main._state.player()
	for row in President.commitments(ns):
		out.append(Words.commitment_text(String(row["kind"]), main._loader.person_name(String(row["person_id"])),
			AudienceTalks.want_words(main, String(row["person_id"]), String(row["object"])), int(row["due_month"])))
	# The deal's other half, what the person gave in return.
	for row in President.owed(ns):
		out.append(DealWords.owed_text(main._loader, ns, row))
	return out


## The judged ones with their verdicts, newest first, each dated by the month it
## was judged: kept (or paid), or a lie revealed (a betrayal, for an IOU). A void
## row -- a want the content no longer carries -- was never priced and is not
## the president's word to answer for.
static func judged_rows(main) -> Array:
	var out: Array = []
	for row in President.judged_commitments(main._state.player()):
		if String(row["verdict"]) == "void":
			continue
		var pid := String(row["person_id"])
		var text := Words.verdict_text(String(row["kind"]), String(row["verdict"]) == "kept", main._loader.person_name(pid),
			AudienceTalks.want_words(main, pid, String(row["object"])))
		out.push_front({"text": "%s — %s" % [Words.when(int(row["judged_month"])), text], "kept": String(row["verdict"]) == "kept", "month": int(row["judged_month"])})
	# The other half of a deal: their word, kept or broken, on the same record.
	for row in President.judged_commitments(main._state.player(), true):
		if String(row["verdict"]) != "void":
			out.append({"text": "%s — %s" % [Words.when(int(row["judged_month"])), DealWords.owed_verdict(main._loader, row)], "kept": String(row["verdict"]) == "kept", "month": int(row["judged_month"])})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["month"]) > int(b["month"]))
	return out


## After a load: an audience open in the discarded game is closed there (Levers'
## rule: never let a session go unclosed) and the scene comes down; the lane and
## the Diary are redrawn off the loaded registers.
## V5.3-0 (b), spec 3.4: the lapses are ONE note, not one a person -- eleven
## "X's request lapsed" rows were 110 of the inbox's 347 words at month 12. The
## live note takes each new name, says the count, and keeps the names behind its
## More; once dismissed, the next lapse starts a new note.
static func _note_lapse(main, game: Dictionary, person: String) -> void:
	var inbox = main._hud.inbox
	var id := String(game.get("lapse_note", ""))
	if id == "" or inbox.lane_of(id) == "":
		game["lapse_names"] = []
	(game["lapse_names"] as Array).append(person)
	var names: Array = game["lapse_names"]
	var body := Strings.t("%s's request lapsed: they take it as a refusal.") % person
	if names.size() > 1:
		# RF7's BAD tag says "against you"; the sentence pays for its two words.
		body = "%s %s" % [Strings.tn("%d request lapsed: a refusal.", "%d requests lapsed: refusals.", names.size()) % names.size(),
			Strings.t("From: %s.") % ", ".join(names)]
	if id != "" and inbox.lane_of(id) != "":
		inbox.set_body(id, body)
		inbox.raise_card(id)
		return
	game["lapse_note"] = inbox.push(Strings.t("Unanswered"), body)
	# RF7: a lapse is a refusal the sim priced -- against you.
	ResultTone.mark(inbox, String(game["lapse_note"]), ResultTone.BAD)


static func after_load(main) -> void:
	var game: Dictionary = _games.get(main.get_instance_id(), {})
	if not game.is_empty():
		AudienceTalks.leave(main, game)
		game["slowed_for"] = {}
		game["booking_for"] = ""
		# Armed in the game left behind, a summons would book in the loaded one (pass 2 TAKE 5).
		# No arm(): its redraw would read the old game; the load's own redraw follows.
		main._calendar_panel._grid.armed = {}
	PhoneDriver.after_load(main)
	refresh(main)


static func _leave(main, game: Dictionary) -> void:
	if AudienceTalks.leave(main, game):
		refresh(main)


static func _open_booking(main, request_id: String, keys := true) -> void:
	var ns = main._state.player()
	var request := Audiences.request(ns, request_id)
	if request.is_empty():
		return
	_games[main.get_instance_id()]["booking_for"] = request_id
	main._windows.open("calendar")
	main._calendar_panel._grid.arm({"id": request_id, "person_id": String(request["person_id"]),
		"person": main._loader.person_name(String(request["person_id"])), "summons": false})
	main._calendar_panel.booking.show_days(Audiences.offered_dates(main._state, ns, request_id), main._state, main._loader)
	refresh(main)
	main._calendar_panel.booking.focus(request_id, keys)


static func _answer(main, request_id: String, result: Dictionary) -> void:
	if bool(result.get("ok", false)):
		_games[main.get_instance_id()]["answered"][request_id] = true
	elif String(result.get("error", "")) != "":
		main._hud.inbox.push(Strings.t("The request"), BookingWords.of(result, "error"))
	refresh(main)
	main._windows.mark_all_dirty()
