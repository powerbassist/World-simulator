extends RefCounted

## One file of the desk, read for its page -- V5.3 screen 3 (the author picked the month's
## folder and the docked card). A file is an inbox decision or request row (inbox_files.gd);
## this turns it into the dictionary the page draws (file_view.gd), the same for the folder
## and for the docked panel, so the two cannot say two things.
##
## Pure over `main`'s registers, read-only: the player's answer goes back through
## `Inbox.press`, which is the card's own button, so nothing here writes.
##
##   kind "event"    the desk entry's event: a speaker's face and line, each choice with what
##                   it books by voter group (EventPoints.of), its tags (effect_tags.gd) and its
##                   default marked;
##   kind "request"  an audience request: the person, their ask, each answer with its price;
##   kind "other"    any other row (a treaty, a council vote, a bill, a fund): its words and
##                   its own answers.
##
## The deadline is month-granular in the sim, so it is the LAST DAY of the last month the
## answer is taken, never a day the sim does not hold.

const Events = preload("res://src/sim/events.gd")
const EventPoints = preload("res://src/sim/event_points.gd")
const Audiences = preload("res://src/sim/audiences.gd")
const Strings = preload("res://src/ui/strings.gd")
const DateText = preload("res://src/ui/date_text.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const AudienceDriver = preload("res://src/ui/audience_driver.gd")
const PartyChip = preload("res://src/ui/party_chip.gd")
const PersonCard = preload("res://src/ui/person_card.gd")
const RequestLane = preload("res://src/ui/request_lane.gd")
const Feelings = preload("res://src/ui/feelings.gd")
const EffectTags = preload("res://src/ui/effect_tags.gd")
const InboxFiles = preload("res://src/ui/inbox_files.gd")
const Government = preload("res://src/sim/government.gd")


## The page's dictionary for `file` (an InboxFiles row), {} for a gone one.
static func describe(main, file: Dictionary) -> Dictionary:
	if file.is_empty():
		return {}
	var id := String(file["id"])
	var event_id := String(main._event_cards.get(id, ""))
	if event_id != "":
		var page := _event(main, id, event_id, file)
		if not page.is_empty():
			return page
	var request_id := String(AudienceDriver.lane_of(main)._request_of.get(id, ""))
	if request_id != "":
		var page := _request(main, id, request_id, file)
		if not page.is_empty():
			return page
	var choices: Array = []
	for action in (file["actions"] as Array):
		choices.append(_choice(action, String(action["label"]), "", [], false))  # i18n: row-ok routed by the pusher
	return {"id": id, "kind": "other", "micro": "", "title": String(file["title"]), "situation": String(file["body"]),  # i18n: row-ok routed by the pusher
		"by_text": "", "by_month": -1, "who": {}, "choices": choices}


## A desk entry with no inbox card (its popup kept quiet by the player's settings, or its card closed
## with the X) as a page, {} when it has left the desk: the Folder is where it is answered (rework 2 S2).
static func desk_entry(main, event_id: String) -> Dictionary:
	var ev = Events.event_by_id(main._loader, event_id)
	if ev == null:
		return {}
	var answers: Array = []
	answers.resize(ev.choices.size())
	answers.fill({})
	return _event(main, "", event_id, {"actions": answers})


## A desk entry's deadline for the Folder's list, short ("" once it has left the desk), without its page.
static func desk_by_text(main, event_id: String) -> String:
	var now := int(main._state.year) * 12 + int(main._state.month)
	for entry in main._state.player().event_queue:
		if String(entry.get("event_id", "")) == event_id:
			return _by(now + int(entry.get("months_left", 0)) - 1, true)
	return ""


## The file's name in the folder's list: a request is its person (the page says what they ask), anything
## else the row's own title.
static func list_title(main, file: Dictionary) -> String:
	var request_id := String(AudienceDriver.lane_of(main)._request_of.get(String(file["id"]), ""))
	if request_id != "":
		var request := Audiences.request(main._state.player(), request_id)
		if not request.is_empty():
			return main._loader.person_name(String(request["person_id"]))
	return String(file["title"])  # i18n: row-ok routed by the pusher


## Just the deadline text of a file ("" when it has none), without building its page: the
## folder's list names every file's date and the page of a request is not cheap.
static func by_text(main, file: Dictionary, short := false) -> String:
	var id := String(file["id"])
	var event_id := String(main._event_cards.get(id, ""))
	var now := int(main._state.year) * 12 + int(main._state.month)
	if event_id != "":
		for entry in main._state.player().event_queue:
			if String(entry.get("event_id", "")) == event_id:
				return _by(now + int(entry.get("months_left", 0)) - 1, short)
	var request_id := String(AudienceDriver.lane_of(main)._request_of.get(id, ""))
	if request_id != "":
		var request := Audiences.request(main._state.player(), request_id)
		if not request.is_empty():
			return _by(Audiences.answer_by(request), short)
	return ""


static func _choice(action: Dictionary, label: String, short: String, tags: Array, is_default: bool, note := "") -> Dictionary:
	return {"words": label, "short": short, "tags": tags, "default": is_default, "note": note,
		"disabled": bool(action.get("disabled", false)), "tip": String(action.get("tooltip", ""))}


## EventPoints.of costs up to 17.7 ms on the heaviest event (QA #514 R2) and this page is read on every redraw, so it is
## asked once per (game, month, event) while what it reads has not moved: the blocs' total offset an answer clamps
## against (every source's, not only events') and the sectors' burden (QA #518 pass 2, take 1).
## The money is not cached: it is priced fresh, as the tags beside it are.
## Kept on `main` itself, not in a static: a load starts empty and game_reload has nothing to forget.
static func _booked(main, event_id: String) -> Dictionary:
	var ns = main._state.player()
	var stamp := "%d|%d|%d|%s|%s" % [main._state.get_instance_id(), main._state.year, main._state.month, str(ns.bloc_offset), str(ns.regulation_burden)]
	var kept: Dictionary = main.get_meta("event_points", {})
	if String(kept.get("stamp", "")) != stamp:
		kept = {"stamp": stamp, "of": {}}
		main.set_meta("event_points", kept)
	var of: Dictionary = kept["of"]
	if not of.has(event_id):
		of[event_id] = EventPoints.of(main._state, main._loader, event_id)
	return of[event_id]


static func _event(main, id: String, event_id: String, file: Dictionary) -> Dictionary:
	var ns = main._state.player()
	var ev = Events.event_by_id(main._loader, event_id)
	var entry := {}
	for e in ns.event_queue:
		if String(e.get("event_id", "")) == event_id:
			entry = e
	if ev == null or entry.is_empty():
		return {}
	var title: String = Strings.row_name("events", ev)
	if String(entry.get("region_name", "")) != "":
		title = "%s — %s" % [title, String(entry["region_name"])]
	var now := int(main._state.year) * 12 + int(main._state.month)
	var last := now + int(entry.get("months_left", 0)) - 1
	var who := {}
	var speaker := String(entry.get("speaker", ""))
	var quote := Strings.row("events", String(ev.id), "speaker_line", String(ev.speaker_line)).strip_edges()
	if speaker != "" and quote != "" and main._loader.person_name(speaker) != "":
		who = _who(main, speaker, quote)
	var choices: Array = []
	var actions: Array = file["actions"]
	var booked := _booked(main, event_id)
	for i in mini(actions.size(), ev.choices.size()):
		var choice: Dictionary = ev.choices[i]
		var money := EffectTags.booked(main._state, main._loader, choice)
		var tags := EffectTags.of(choice, money)
		var row := _choice(actions[i], Strings.choice_label(ev.id, choice), Strings.choice_short(ev.id, choice),
			tags, bool(choice.get("is_default", false)), Strings.choice_summary(ev.id, choice))
		row["tip"] = EffectTags.hover(tags)  # priced with the tags, when the page is built
		row["effect"] = (booked["choices"][String(choice.get("id", ""))] as Dictionary).duplicate()
		row["effect"]["money"] = money
		# What the group chart does not draw: money, a sector, society.
		var rest: Dictionary = (choice.get("effects", {}) as Dictionary).duplicate()
		rest.erase("bloc_offset")
		row["rest"] = EffectTags.of({"effects": rest}, money)
		choices.append(row)
	return {"id": id, "kind": "event", "event_id": event_id, "half_months": int(booked["half_months"]), "micro": Strings.t("Decision"), "title": title, "situation": Strings.row_summary("events", ev),
		"by_text": _by(last), "by_month": last, "who": who, "choices": choices, "subject": subject_of(main, ev)}


## The person an event is about, resolved HERE and never in src/sim/ (U6b's rule: an event names an office,
## the nation's own data names who holds it), as "name -- office", the office alone when nobody holds it.
static func subject_of(main, ev) -> String:
	if not ev.has_subject():
		return ""
	var ns = main._state.player()
	var person_id := ""
	var office := ""
	match String(ev.subject_office):
		"head_of_government":
			person_id = String(ns.pm_person_id)
			office = String(ns.head_of_government_title) if String(ns.head_of_government_title) != "" else Strings.t("Head of government")
		"head_of_state":
			person_id = String(ns.head_of_state_person_id)
			office = String(ns.head_of_state_title) if String(ns.head_of_state_title) != "" else Strings.t("Head of state")
		"largest_party_leader":
			var party_list: Array = main._loader.parties.get(ns.id, [])
			var largest := Government.largest_party_id(ns, party_list)
			for party in party_list:
				if party.id == largest:
					# The override first: a fired challenge deposed the authored leader (people_panel.gd's read).
					person_id = String(ns.party_leader_override.get(party.id, party.leader_person_id))
					office = Strings.t("%s, leader") % party.party_name
					break
	var who: String = main._loader.person_name(person_id)
	return office if who == "" else "%s — %s" % [who, office]


static func _request(main, id: String, request_id: String, file: Dictionary) -> Dictionary:
	var ns = main._state.player()
	var request := Audiences.request(ns, request_id)
	if request.is_empty():
		return {}
	var row := AudienceDriver.row_of(main, request)
	var who := _who(main, String(request["person_id"]), "")
	var choices: Array = []
	var actions: Array = file["actions"]
	for i in actions.size():
		# An answer carries its price as its tooltip; the call has none (nothing it costs is priced), so
		# its card says in one line what it is rather than standing empty beside three that speak.
		var note := String(actions[i].get("tooltip", ""))
		if note == "" and i == RequestLane.CALL:
			note = Strings.t("Ring them instead of seeing them.")
		choices.append(_choice(actions[i], String(actions[i]["label"]), "", [], false, note))  # i18n: row-ok routed by the pusher
	var last := Audiences.answer_by(request)
	return {"id": id, "kind": "request", "micro": Strings.t("Request"), "title": ask_title(main._loader, ns, request), "situation": "",
		"by_text": _by(last), "by_month": last, "who": who, "choices": choices,
		"price": String(row.get("price", "")), "broken_word": bool(row.get("broken_word", false))}


## One whole sentence per stance (a language orders the words itself, so no fragment is joined).
const STANCE_ASK := {
	"sponsor": "Sponsors %s", "oppose": "Opposes %s", "want": "Wants %s",  # i18n: msgid
	"demand": "Demands %s", "defend": "Defends %s",  # i18n: msgid
}


## What a request asks, as the page's headline: "Opposes The Sworn Offices". A want whose object the register
## cannot name (the reader falls back to the raw id) is the plain ask, never "sponsors none".
static func ask_title(loader, ns, request: Dictionary) -> String:
	var object := String(request.get("object", ""))
	var what := PersonCard.object_text(loader, ns, object, request)
	if what == "" or what == object or what == object.get_slice(":", object.get_slice_count(":") - 1):
		return Strings.t("Asks to see you")
	return Strings.t(String(STANCE_ASK.get(String(request.get("stance", "")), STANCE_ASK["want"]))) % what


## The person's header words: name (linked), party swatch or kind, mood, their line.
static func _who(main, person_id: String, quote: String) -> Dictionary:
	var ns = main._state.player()
	var party := PartyChip.of(main._loader, ns, person_id)
	var person = main._loader.person_by_id.get(person_id)
	var party_name := String(party.get("name", ""))  # i18n: row-ok a party's name, a proper noun
	var role := party_name if party_name != "" else \
		(Strings.t(String(PersonCard.KIND_LABEL.get(person.kind, person.kind))) if person != null else "")
	return {"id": person_id, "called": main._loader.person_name(person_id), "role": role,
		"colour": party.get("colour", null), "quote": quote, "feel": Feelings.of(ns, person_id)}


## "30 April 2026" (`short`: the list's column, "30 APR"): the last day of the last month the answer is taken (`last` = year * 12 + month).
static func _by(last: int, short := false) -> String:
	var year := floori((last - 1) / 12.0)
	var month := (last - 1) % 12 + 1
	var day := DateText.days_in(month, year)
	return DateText.day_month(day, month) if short else DateText.date_long(day, month, year)
