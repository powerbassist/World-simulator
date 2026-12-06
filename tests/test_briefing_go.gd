extends SceneTree

## Headless test: godot --headless --script res://tests/test_briefing_go.gd
## Non-zero exit on any failure.
##
## V5.3-0, band RF3 (docs/design/v5.3-0-readability.md 2.4): every briefing Go lands
## on a verb. For each kind: a fixture state where the line's subject is real (an
## event on the desk, a request on its card, a tabled bill, a live programme entry,
## a hostile person), the line built with the ranker's own constructor (the ranking
## itself is test_priorities.gd's), the line put on the Presidency page's lead (G2: the
## plate is retired, the page is the read), and its Go pressed by a real click, press and
## release frames apart. Then: the target tab is open and an ENABLED, shown control
## carries the subject (acts_on.gd); a desk file opens on the Folder tab.
##
## The one named exception (the parent's call on RF3): a tabled bill has no verb
## until the Assembly divides, so its Go is checked to show the tabled line.
##
## The Go is also checked to leave the clock as the player had it, and the chief of staff's
## name to fill the read from a person record of kind chief_of_staff (a fixture until
## Content's records are on main).

const Click = preload("res://tests/click.gd")
const PriorityWords = preload("res://src/ui/priority_words.gd")
const BriefingDriver = preload("res://src/ui/briefing_driver.gd")
const Priorities = preload("res://src/ui/priorities.gd")
const ActsOn = preload("res://src/ui/acts_on.gd")
const DeskCards = preload("res://src/ui/desk_cards.gd")
const AudienceDriver = preload("res://src/ui/audience_driver.gd")
const Programme = preload("res://src/sim/programme.gd")
const Companies = preload("res://src/sim/companies.gd")
const Closures = preload("res://src/sim/closures.gd")
const Person = preload("res://src/core/person.gd")
const President = preload("res://src/sim/president.gd")
const PhoneDriver = preload("res://src/ui/phone_driver.gd")
const ChiefMarkView = preload("res://src/ui/chief_mark_view.gd")

var _failures: Array[String] = []
var _main
var _frame := 0
var _cases: Array = []
var _case: Dictionary = {}
var _step := 0
var _wait := 0


func _init() -> void:
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 3:
		return false
	if _frame == 3:
		_cases = _plan()
		_check_chief()
		_check_ep_ranking()
		return false
	if _wait > 0:
		_wait -= 1
		return false
	match _step:
		0:
			if _cases.is_empty():
				_check_footer()
				_check_go_keeps_the_clock()
				_check_speaks_on_change()
				_finish()
				return true
			_case = _cases.pop_front()
			_show(_case)
			_step = 1
		1:
			if String(_case["kind"]) == "plant":
				_main._companies_panel._scroll.scroll_vertical = 1500
				_case["scrolled"] = _main._companies_panel._scroll.scroll_vertical
			Click.half(_main.get_viewport(), _go_button(), true)
			_step = 2
		2:
			Click.half(_main.get_viewport(), _go_button(), false)
			_step = 3
			_wait = 3  # a panel marked dirty rebuilds on its own _process
		3:
			_check(_case)
			_step = 0
	return false


func _plan() -> Array:
	var state = _main._state
	var ns = state.player()
	var loader = _main._loader
	var now := int(state.year) * 12 + int(state.month)
	var pid := _person(ns, loader)
	var cases: Array = []
	# Before the term-start choice: the offer is the programme line, held.
	if not Programme.available(state, ns, loader).is_empty():
		cases.append({"kind": "programme", "subject": "offer"})
		# RF3 (pass 2): a promise about an offer entry that is NOT the selected one
		# still lands on a control acting on it (each offer row's pick is tagged).
		cases.append({"kind": "commitment", "setup": func() -> String:
			var offer: Array = Programme.available(state, ns, loader)
			return "" if offer.size() < 2 else "promise|%s|programme:%s" % [pid, String(offer[-1]["id"])]})
	cases.append({"kind": "crisis", "setup": func() -> String: return _desk(3, true, 0)})
	cases.append({"kind": "decision", "setup": func() -> String: return _desk(1, false, 1)})
	cases.append({"kind": "election", "subject": "national", "setup": func() -> String:
		ns.has_executive = true
		var when := now + 3
		ns.next_executive_year = floori((when - 1) / 12.0)
		ns.next_executive_month = when - ns.next_executive_year * 12
		return "national"})
	# Final pre-gate TAKE 1: the European election inside the run-up lands on an
	# effort (the efforts move the turnout both votes read).
	cases.append({"kind": "election", "subject": "ep", "setup": func() -> String:
		_set_votes(ns, now + 3, now + 2)
		return "ep"})
	# ... and the site picker is a verb only inside it: outside, a far national vote's
	# Go keeps landing on "Make a promise" (code-review on #231).
	cases.append({"kind": "election", "subject": "national", "far": true, "setup": func() -> String:
		_set_votes(ns, now + 40, now + 60)
		return "national"})
	cases.append({"kind": "majority", "subject": "seats"})
	# #389 pass 2 T5: a word on an office lands on People's office rows ("seats").
	cases.append({"kind": "commitment", "subject": "promise|%s|office:portfolio:health" % pid, "setup": func() -> String:
		ns.commitments.append({"kind": "promise", "person_id": pid, "object": "office:portfolio:health",
			"made_month": now, "due_month": now + 2})
		return "promise|%s|office:portfolio:health" % pid})
	cases.append({"kind": "commitment", "subject": "promise|%s|meter:unemployment_pct" % pid, "setup": func() -> String:
		ns.commitments.append({"kind": "promise", "person_id": pid, "object": "meter:unemployment_pct",
			"made_month": now, "due_month": now + 2})
		return "promise|%s|meter:unemployment_pct" % pid})
	# Pre-gate RF3 (QA's TAKE): a minister's word on a programme entry the player
	# does not hold. The Agenda showed only the held programme, so this Go once
	# landed on nothing; it goes to the Diary on its due day (2.4's table).
	cases.append({"kind": "commitment", "due_day": true, "setup": func() -> String:
		var entry := String(loader.programme[-1]["id"])
		ns.commitments.append({"kind": "delegated", "person_id": pid, "object": "programme:%s" % entry,
			"made_month": now, "due_month": now + 2})
		return "delegated|%s|programme:%s" % [pid, entry]})
	cases.append({"kind": "request", "setup": func() -> String:
		var id := "%s|%d" % [pid, now]
		ns.audience_requests.append({"id": id, "person_id": pid, "object": "programme:none", "stance": "sponsor",
			"arrived_month": now, "deadline_month": now + 2, "status": "pending", "date": {}, "resolved_month": -1})
		AudienceDriver.refresh(_main)
		return id})
	cases.append({"kind": "bloc", "subject": _liked_bloc(ns, loader)})
	cases.append({"kind": "budget", "subject": "deficit"})
	cases.append({"kind": "unrest", "subject": "unrest"})
	cases.append({"kind": "person", "subject": pid, "setup": func() -> String:
		ns.person_grudges[pid] = 0.9
		return pid})
	# #287: a buyer that came back: its Go lands on "Sell at the old price".
	cases.append({"kind": "plant", "setup": func() -> String:
		var major = Companies.majors_of(loader, ns.id)[0]
		Closures._announce(ns, major, ns.companies[major.id], 0.2, loader.closure_rule, now)
		var row: Dictionary = ns.companies[major.id]["closure"]
		row["status"] = Closures.OFFERED
		row["offered"] = now
		row["due"] = now + 1
		row["back_sweetener_eur_bn"] = 0.1
		_main._companies_panel.mark_dirty()
		# The tab left scrolled down: Go must bring the row, at its top, back in view.
		_main._windows.open("companies")
		_main._companies_panel._body.custom_minimum_size.y = 6000.0
		return String(row["id"])})
	# #288: a sector slipping: its Go opens the line, on the raise.
	cases.append({"kind": "sector", "setup": func() -> String:
		ns.sector_drift["base_gdp_per_head"] = float(ns.gdp_eur_bn) / float(ns.population) * 1.5
		_main._windows.mark_all_dirty()
		return "health|hospitals"})
	# A live entry: chosen now, its "Work on it" is the verb.
	cases.append({"kind": "programme", "setup": func() -> String:
		var offer: Array = Programme.available(state, ns, loader)
		if offer.is_empty():
			return ""
		_main._on_programme_chosen(String(offer[0]["id"]))
		return String(offer[0]["id"])})
	cases.append({"kind": "bill", "setup": func() -> String:
		var law = loader.laws[0]
		ns.tabled_bill = {"law_id": String(law.id), "vote_year": int(state.year), "vote_month": int(state.month), "vote_day": 28}
		return String(law.id)})
	return cases


## Shows the card with the case's line first and two standing lines after it.
func _show(c: Dictionary) -> void:
	var subject := String(c.get("subject", ""))
	if c.has("setup"):
		subject = (c["setup"] as Callable).call()
	c["subject"] = subject
	var now := int(_main._state.year) * 12 + int(_main._state.month)
	var line := Priorities._cand(String(c["kind"]), subject, now + 2, 5.0, 1.0, now)
	var lines := [line, Priorities._standing("budget", "balance"), Priorities._standing("unrest", "unrest")]
	if c["kind"] == "budget" or c["kind"] == "unrest":
		lines = [line, Priorities._standing("majority", "seats"), Priorities._standing("bloc", "workers")]
	_put_on_the_page(lines, [])
	c["line"] = line
	# A paused clock, so nothing arrives over the target in the frames the click takes.
	_main._clock.paused = true
	c["target"] = BriefingDriver.target_of(line)


## The read as the page draws it: the staged lines, after any re-rank already queued (it would rank
## over them), pushed and drawn.
func _put_on_the_page(lines: Array, also: Array) -> void:
	if _main.has_meta(ChiefMarkView.RERANK_QUEUED):
		ChiefMarkView._rerank_queued(_main)
	var game: Dictionary = BriefingDriver._games[_main.get_instance_id()]
	game["lines"] = lines
	game["also"] = also
	game["memory_before"] = game.get("memory_before", {})
	ChiefMarkView.refresh(_main)
	_main._windows.open("overview")
	_main._overview_panel.mark_dirty()
	_main._overview_panel._process(0.0)


func _go_button() -> Control:
	return _main._overview_panel._lead_rows[0].find_children("*", "Button", true, false)[0]


func _check(c: Dictionary) -> void:
	var kind := String(c["kind"])
	var target: Dictionary = c["target"]
	var tab := String(target["tab"])
	var label := "%s (%s)" % [kind, c["subject"]]
	if String(c["subject"]) == "":
		_fail("%s: premise, the fixture named no subject" % label)
		return
	# G2: a Go on a FILE (a crisis, a decision, a request) opens the Folder tab on that file's page.
	if ["crisis", "decision", "request"].has(kind):
		_main._events_panel._refresh()
		var shown: String = _main._events_panel.selected()
		var card := BriefingDriver.file_of(_main, c["line"])
		var want := ("file:" + card) if card != "" else ("desk:" + String(c["subject"]))
		if not _main._windows.is_open("events") or shown != want:
			_fail("%s: Go did not open the Folder on its own file (page '%s', want '%s')" % [label, shown, want])
		if not _main._clock.paused:
			_fail("%s: Go changed the clock" % label)
		return
	if not _main._clock.paused:
		_fail("%s: Go changed the clock" % label)
	if tab == "inbox":
		if not _main._hud.inbox.visible:
			_fail("%s: Go did not bring up the inbox" % label)
	elif not _main._windows.is_open(tab):
		_fail("%s: Go did not open the '%s' tab" % [label, tab])
	if kind == "plant":
		if int(c["scrolled"]) <= 0:
			_fail("plant: premise, the tab was not scrolled before Go")
		if _main._companies_panel._scroll.scroll_vertical != 0:
			_fail("plant: Go left the tab scrolled past the plant's row")
		_main._companies_panel._body.custom_minimum_size.y = 0.0
	if kind == "sector":
		_main._state.player().sector_drift.erase("base_gdp_per_head")
	if kind == "unrest" and root.gui_get_focus_owner() != _main._polling_panel._books:
		_fail("unrest: Go did not land on what calms the street (focus on %s)" % root.gui_get_focus_owner())
	if kind == "bill":
		var page: Control = _main._windows.content("legislature")
		if not _shows_text(page, _main._law_panel._laws.tabled_text(_main._state.player())):
			_fail("bill: Go did not land on the tabled line")
		return
	# On the target tab -- except the desk's cards and a request, whose verbs are the
	# inbox card's answers (booking inside the Diary's grid is (b)'s, 3.4).
	var where: Node = _main._hud.inbox if tab == "inbox" or kind == "request" else _main._windows.content(tab)
	if where == null or ActsOn.find(where, String(target["acts_on"])) == null:
		_fail("%s: Go to '%s' found no enabled control acting on '%s'" % [label, tab, target["acts_on"]])
	if kind == "commitment" and tab == "events" and String(c["subject"]).contains("|programme:") \
			and _main._events_panel._picker.selected_id() == String(target["acts_on"]):
		_fail("commitment (programme): premise, the promised entry was the selected one")
	# #405 pass 2 T4: a live programme's Go lands ON its lane -- focused -- not on the page it is already on.
	if kind == "programme" and tab == "overview":
		_main._overview_panel._process(0.0)
		var focused: Control = _main.get_viewport().gui_get_focus_owner()
		if focused == null or not ActsOn.acts_on(focused, String(target["acts_on"])):
			_fail("programme: Go did not focus the entry's lane (focus on %s)" % focused)
	if bool(c.get("far", false)) and ActsOn.find(where, String(target["acts_on"])) is OptionButton:
		_fail("%s: outside the run-up the Go landed on the site picker" % label)
	if bool(c.get("due_day", false)):
		var grid = _main._calendar_panel._grid
		var now := int(_main._state.year) * 12 + int(_main._state.month)
		if tab != "calendar" or grid._month_abs != now + 2 or grid._selected != 1:
			_fail("%s: Go did not open the Diary on the due day (tab %s, page %d, day %d)" % [label, tab, grid._month_abs - now, grid._selected])
		# The verb is real: the due day's Call puts the person on the phone.
		var call := ActsOn.find(_main._windows.content(tab), String(target["acts_on"])) as BaseButton
		if call != null:
			call.pressed.emit()
			var who: String = _main._loader.person_name(String(c["subject"]).get_slice("|", 1))
			if PhoneDriver.calling(_main) != who:
				_fail("%s: the due day's Call did not ring %s (on the line: '%s')" % [label, who, PhoneDriver.calling(_main)])
			PhoneDriver.dialog_of(_main)._close.pressed.emit()
	if kind == "bloc":
		var laws = _main._law_panel._laws
		if laws.bloc_filter != String(c["subject"]):
			_fail("bloc: the Legislature is not filtered for the bloc")
		# A law picked under the filter opens its own detail (review: the filter's row
		# once shifted select()'s rows by one).
		var picked: String = laws._shown[-1].id
		laws.select(picked)
		var row: Button = laws._rows.get_child(laws._rows.get_child_count() - 1).get_meta("pick")
		if not row.button_pressed or laws.selected_id() != picked:
			_fail("bloc: picking a law under the filter did not select it")
		_main._windows.open("finances")
		if laws.bloc_filter != "":
			_fail("bloc: the filter outlived the tab")


## G2: Go never touches the clock -- a running clock runs on after it (the page that holds the Go
## never paused it, and the plate's "Go keeps the pause" went with the plate).
func _check_go_keeps_the_clock() -> void:
	var ns = _main._state.player()
	ns.event_queue.clear()
	ns.audience_requests.clear()
	_main._unseen_events.clear()
	_main._holds._reasons.erase("programme")
	_put_on_the_page([Priorities._standing("budget", "balance"), Priorities._standing("unrest", "unrest")], [])
	_main._clock.paused = false
	BriefingDriver.go(_main, 0)
	if _main._clock.paused:
		_fail("a Go paused a running clock")
	_main._clock.paused = true


## Final pre-gate TAKE 1 (RF3): the European election is a line only while the
## run-up is open -- before it, the Campaign tab has no effort for its Go, and the
## next national vote stands in. QA met "The European election, in 20 months" on
## an empty Campaign tab after a re-election.
func _check_ep_ranking() -> void:
	var state = _main._state
	var ns = state.player()
	var keep := [ns.has_executive, ns.next_executive_year, ns.next_executive_month, ns.next_ep_election_year, ns.next_ep_election_month]
	var now := int(state.year) * 12 + int(state.month)
	for open in [false, true]:
		_set_votes(ns, now + (3 if open else 40), now + 2)
		var cands: Array = []
		Priorities._election(state, ns, now, cands)
		var subjects: Array = cands.map(func(c): return String(c["subject"]))
		if open and subjects != ["ep"]:
			_fail("the run-up open, the European election two months off is not the line: %s" % str(subjects))
		if not open and subjects.has("ep"):
			_fail("the European election is a line before the run-up opens: %s" % str(subjects))
	ns.has_executive = keep[0]
	ns.next_executive_year = keep[1]
	ns.next_executive_month = keep[2]
	ns.next_ep_election_year = keep[3]
	ns.next_ep_election_month = keep[4]


## The national vote (the executive's) and the European one at absolute months.
func _set_votes(ns, national: int, ep: int) -> void:
	ns.has_executive = true
	ns.next_executive_year = floori((national - 1) / 12.0)
	ns.next_executive_month = national - ns.next_executive_year * 12
	ns.next_ep_election_year = floori((ep - 1) / 12.0)
	ns.next_ep_election_month = ep - ns.next_ep_election_year * 12


## Pre-gate B2: the chief SPEAKS only when the situation is not the one he last
## spoke in, or a row is new; otherwise he is silent -- since G1 no caption either (the
## caption under his mark IS his spoken line). A spoken line never repeats the one he
## said last time for one situation (QA heard the same tense line every three months:
## the rotation followed the month, not the situation). Through month_end() on months
## set up by hand, so the situation is the test's.
func _check_speaks_on_change() -> void:
	var state = _main._state
	var game: Dictionary = BriefingDriver._games[_main.get_instance_id()]
	var tense := Priorities._cand("request", "x|1", 0, 6.0, 1.0, 0)
	tense["held"] = true  # a held surface plays tense (2.6)
	var calm := [Priorities._standing("election", "national", 99999)]
	# [lines, a row new, speaks]
	var months := [[calm, false, true], [calm, false, false], [calm, true, true], [calm, false, false],
		[[calm[0], tense], false, true], [[tense], false, false], [calm, false, true]]
	var player := _main.get_node_or_null(BriefingDriver.Voice.NODE) as AudioStreamPlayer
	var caption_plate = _main._hud.chief_caption
	var last := {}
	var start := int(state.year) * 12 + int(state.month)
	# The game's first month: no state change resets the months set up below.
	game["state_id"] = state.get_instance_id()
	for i in months.size():
		var now: int = start + 1 + i
		state.year = floori((now - 1) / 12.0)
		state.month = now - state.year * 12
		var lines: Array = (months[i][0] as Array).map(func(l): return l.duplicate())
		game["pending"] = {"month": now, "lines": lines, "memory": {}, "new": months[i][1]}
		if player != null:
			BriefingDriver.Voice.stop(_main)
		caption_plate.clear()
		BriefingDriver.month_end(_main, {})
		player = _main.get_node_or_null(BriefingDriver.Voice.NODE) as AudioStreamPlayer
		var spoke := player != null and player.stream != null
		var situation := Priorities.situation(lines)
		var caption := String(caption_plate.text())
		if spoke != bool(months[i][2]):
			_fail("month %d (%s, new %s): the chief %s" % [i, situation, months[i][1], "spoke" if spoke else "was silent"])
		if (caption != "") != bool(months[i][2]):
			_fail("month %d: a caption '%s' when the chief %s" % [i, caption, "spoke" if months[i][2] else "was silent"])
		if caption != "":
			if last.get(situation, "") == caption:
				_fail("month %d: the same %s line twice in a row: %s" % [i, situation, caption])
			last[situation] = caption
			# G18: his line names no file, so the one that set the situation is titled under it -- not
			# always the first line; a calm month presses with none.
			var about := "" if situation == "calm" else PriorityWords.title(tense, state, _main._loader)
			if String(caption_plate.about()) != about:
				_fail("month %d (%s): the caption's file is '%s', not '%s'" % [i, situation, caption_plate.about(), about])
	caption_plate.clear()
	if player != null:
		BriefingDriver.Voice.stop(_main)


## The footer (the parent's rule on #217): crowded-out items in their last month,
## folded by kind, each group's Go landing like a line's.
func _check_footer() -> void:
	var state = _main._state
	var ns = state.player()
	var now := int(state.year) * 12 + int(state.month)
	var pid := _person(ns, _main._loader)
	var also: Array = []
	for n in 2:
		var id := "%s|f%d" % [pid, n]
		ns.audience_requests.append({"id": id, "person_id": pid, "object": "programme:none", "stance": "sponsor",
			"arrived_month": now, "deadline_month": now + 1, "status": "pending", "date": {}, "resolved_month": -1})
		also.append(Priorities._cand("request", id, now + 1, 5.0, 1.0, now))
	AudienceDriver.refresh(_main)
	var lines := [Priorities._standing("budget", "balance"), Priorities._standing("unrest", "unrest"), Priorities._standing("majority", "seats")]
	_put_on_the_page(lines, also)
	var page = _main._overview_panel
	var footer: Array = page._rows_box.find_children("*", "Button", true, false).filter(
		func(b): return not page._lead_rows.any(func(row): return row.is_ancestor_of(b)) \
			and (page._files_tile == null or not page._files_tile.is_ancestor_of(b)))
	if footer.size() != 1 or not String(footer[0].text).contains("2"):
		_fail("two crowded-out requests are not one footer group '2 requests': %s" % str(footer.map(func(b): return b.text)))
		return
	footer[0].pressed.emit()
	# G2: the footer's Go on a request group opens that request's file on the Folder.
	_main._events_panel._refresh()
	if _main._events_panel.selected() != "file:" + AudienceDriver.lane_of(_main).card_of("%s|f0" % pid):
		_fail("the footer's Go did not land on the request's file on the Folder (page '%s')" % _main._events_panel.selected())
	_put_on_the_page(lines, [])
	if _texts(page._rows_box).contains("Also due"):
		_fail("an empty footer is shown")


## The chief's slot: empty without a chief record, face + name + line with one.
func _check_chief() -> void:
	var loader = _main._loader
	var nid := String(_main._state.player().id)
	var lines := [Priorities._standing("budget", "balance")]
	var Staff = preload("res://src/sim/staff.gd")
	if Staff.chief_of(loader, nid) == null:
		_put_on_the_page(lines, [])
		if String(_main._overview_panel._read.get("who", "")) != "":
			_fail("with no chief of staff the read still names one")
		var chief := Person.new()
		chief.id = "%s_chief_fixture" % nid
		chief.person_name = "Fixture Chief"
		chief.kind = "chief_of_staff"
		chief.voice = "chief_%s" % nid.to_lower()
		loader.people[nid].append(chief)
		loader.person_by_id[chief.id] = chief
	_put_on_the_page(lines, [])
	var who := String(_main._overview_panel._read.get("who", ""))
	if not who.contains("chief of staff"):
		_fail("the chief's name is not on the read: '%s'" % who)
	var chief_id := String(Staff.chief_of(loader, nid).id)
	if String(BriefingDriver.chief_said(loader, chief_id, "calm", 0)["text"]) == "":
		_fail("the chief says nothing (voice '%s')" % Staff.chief_of(loader, nid).voice)
	var a := String(BriefingDriver.chief_said(loader, chief_id, "calm", 10)["text"])
	var b := String(BriefingDriver.chief_said(loader, chief_id, "calm", 11)["text"])
	if a == b:
		_fail("the chief's line repeats two months running: '%s'" % a)
	# #229 QA TAKE 2 (E2): a load during the chief's line ends it -- the old game's
	# chief never talks over the loaded one.
	var said: Dictionary = BriefingDriver.chief_said(loader, chief_id, "calm", 10)
	if String(said["clip"]) == "":
		_fail("premise: the chief's calm line has no clip")
		return
	BriefingDriver.speak(_main, said, _main._hud.title_bar.chief_mark)
	var player := _main.get_node_or_null(BriefingDriver.Voice.NODE) as AudioStreamPlayer
	if player == null or player.stream == null or String(player.get_meta("card", "")) != BriefingDriver.LINE_CARD:
		_fail("premise: the chief's line did not start under main")
		return
	BriefingDriver.after_load(_main)
	if player.stream != null:
		_fail("a load left the old game's chief talking")


# --- fixtures --------------------------------------------------------------------------

func _desk(severity: int, interrupt: bool, index: int) -> String:
	var ns = _main._state.player()
	var ev = _main._loader.events[index]
	var entry := {"event_id": String(ev.id), "event_name": ev.event_name, "months_left": 2,
		"interrupt": interrupt, "severity": severity, "category": ev.category}
	ns.event_queue.append(entry)
	DeskCards.push(_main, ev, entry)
	return String(ev.id)


func _person(ns, loader) -> String:
	for person in loader.people[String(ns.id)]:
		# Never the president: no priority names them, and the People roster leaves them out.
		if String(person.kind) != "chief_of_staff" and String(person.id) != President.leader_id(ns):
			return String(person.id)
	return ""


## A bloc some proposable law likes, so the filtered list has a Propose.
func _liked_bloc(ns, loader) -> String:
	var LawList = preload("res://src/ui/law_list.gd")
	var laws: Array = preload("res://src/sim/legislature.gd").available(ns, loader.laws)
	for bloc in preload("res://src/sim/opinion_constants.gd").BLOC_KEYS:
		if not LawList.liked_by(laws, bloc).is_empty():
			return bloc
	return ""


func _shows_text(node: Node, text: String) -> bool:
	if node is Label and (node as Label).visible and (node as Label).text == text:
		return true
	if node is RichTextLabel and (node as RichTextLabel).visible and (node as RichTextLabel).get_parsed_text() == text:
		return true
	for child in node.get_children():
		if (not (child is Control) or (child as Control).visible) and _shows_text(child, text):
			return true
	return false


func _finish() -> void:
	for f in _failures:
		printerr("FAIL: %s" % f)
	if _failures.is_empty():
		print("test_briefing_go: all checks passed")
	quit(1 if not _failures.is_empty() else 0)


func _fail(message: String) -> void:
	_failures.append(message)


func _texts(node: Node) -> String:
	var out := ""
	for child in node.get_children():
		if child is Label or child is Button:
			out += String(child.text) + "\n"
		out += _texts(child)
	return out
