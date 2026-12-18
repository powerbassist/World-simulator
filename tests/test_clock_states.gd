extends SceneTree

## Headless test: godot --headless --script res://tests/test_clock_states.gd
## Non-zero exit on any failure.
##
## The chart of docs/design/clock-states.md, cell by cell: from each state, each event through
## its real door, on a clock set to speed 3, and the state it must leave. A new door is a new
## row. One rule behind the table: what the GAME stopped, only the player starts; a modal the
## PLAYER opened gives back what it found.
##
## A cell is the state after the event; "A>B" is a scene or a modal still up (A) and what is
## left once it is closed (B); "-" cannot happen. Then the speed rows (a request's slow-down),
## the hold's line, and a scan: only clock_holds.gd writes the clock's pause or speed.

const Events = preload("res://src/sim/events.gd")
const EventsK = preload("res://src/sim/events_constants.gd")
const Trends = preload("res://src/ui/trends.gd")
const Click = preload("res://tests/click.gd")
const AudienceDriver = preload("res://src/ui/audience_driver.gd")
const PhoneDriver = preload("res://src/ui/phone_driver.gd")
const ProgrammeFile = preload("res://src/ui/programme_file.gd")
const MessageSettings = preload("res://src/ui/message_settings.gd")
const DeskCards = preload("res://src/ui/desk_cards.gd")
const MonthStop = preload("res://src/ui/month_stop.gd")
const DevConsole = preload("res://src/ui/dev_console.gd")
const Strings = preload("res://src/ui/strings.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")

const STATES := ["RUN", "STOP", "DECISION", "INTERRUPT", "UNSEEN", "SEEN", "SCENE", "M_RUN", "M_STOP"]
## An ordinary decision and an interrupt (data/events/).
const ORDINARY := "for_arms_export_row"
const INTERRUPT := "blackout_night"

const TABLE := {
	# the player's doors
	"pause_button": ["STOP", "STOP", "STOP", "STOP", "PROGRAMME", "PROGRAMME", "STOP>STOP", "STOP>STOP", "STOP>STOP"],
	"space": ["STOP", "RUN", "RUN", "RUN", "PROGRAMME", "RUN", "SCENE>STOP", "MODAL>RUN", "MODAL>STOP"],
	"speed_key": ["RUN", "RUN", "RUN", "RUN", "PROGRAMME", "RUN", "SCENE>STOP", "-", "-"],
	"speed_button": ["RUN", "RUN", "RUN", "RUN", "PROGRAMME", "RUN", "SCENE>STOP", "MODAL>RUN", "MODAL>STOP"],
	"placing_space": ["STOP", "RUN", "RUN", "RUN", "PROGRAMME", "RUN", "-", "-", "-"],
	"placing_speed_key": ["RUN", "RUN", "RUN", "RUN", "PROGRAMME", "RUN", "-", "-", "-"],
	"replayed_space": ["STOP", "STOP", "DECISION", "INTERRUPT", "PROGRAMME", "PROGRAMME", "SCENE>STOP", "MODAL>RUN", "MODAL>STOP"],
	"replayed_pause_button": ["STOP", "STOP", "STOP", "STOP", "PROGRAMME", "PROGRAMME", "STOP>STOP", "STOP>STOP", "STOP>STOP"],
	"replayed_speed_key": ["RUN", "STOP", "DECISION", "INTERRUPT", "PROGRAMME", "PROGRAMME", "SCENE>STOP", "-", "-"],
	# the game's events
	"arrival": ["DECISION", "DECISION", "DECISION", "INTERRUPT", "DECISION", "DECISION", "SCENE>DECISION", "MODAL>DECISION", "MODAL>DECISION"],
	# A new turn means the clock ran: the event that held DECISION is passed, and a quiet arrival does not hold again (month_stop.gd release_passed).
	"quiet_arrival": ["RUN", "STOP", "STOP", "INTERRUPT", "PROGRAMME", "PROGRAMME", "SCENE>STOP", "MODAL>RUN", "MODAL>STOP"],
	"lapse_guard": ["DECISION", "DECISION", "DECISION", "INTERRUPT", "DECISION", "DECISION", "SCENE>DECISION", "MODAL>DECISION", "MODAL>DECISION"],
	"month_stop": ["DECISION", "DECISION", "DECISION", "INTERRUPT", "DECISION", "DECISION", "SCENE>DECISION", "MODAL>DECISION", "MODAL>DECISION"],
	"interrupt": ["INTERRUPT", "INTERRUPT", "INTERRUPT", "INTERRUPT", "INTERRUPT", "INTERRUPT", "SCENE>INTERRUPT", "MODAL>INTERRUPT", "MODAL>INTERRUPT"],
	"offer": ["PROGRAMME", "PROGRAMME", "DECISION", "INTERRUPT", "PROGRAMME", "PROGRAMME", "SCENE>PROGRAMME", "MODAL>PROGRAMME", "MODAL>PROGRAMME"],
	"summit": ["SCENE>STOP", "SCENE>STOP", "-", "-", "-", "-", "-", "-", "-"],
	"save_load": ["MODAL>RUN", "MODAL>STOP", "MODAL>DECISION", "MODAL>INTERRUPT", "MODAL>PROGRAMME", "MODAL>PROGRAMME", "-", "-", "-"],
	"settings": ["MODAL>RUN", "MODAL>STOP", "MODAL>DECISION", "MODAL>INTERRUPT", "MODAL>PROGRAMME", "MODAL>PROGRAMME", "-", "-", "-"],
	"pause_menu": ["MODAL>RUN", "MODAL>STOP", "MODAL>DECISION", "MODAL>INTERRUPT", "MODAL>PROGRAMME", "MODAL>PROGRAMME", "-", "-", "-"],
	"finance": ["MODAL>RUN", "MODAL>STOP", "MODAL>DECISION", "MODAL>INTERRUPT", "MODAL>PROGRAMME", "MODAL>PROGRAMME", "-", "-", "-"],
	"phone": ["MODAL>RUN", "MODAL>STOP", "MODAL>DECISION", "MODAL>INTERRUPT", "MODAL>PROGRAMME", "MODAL>PROGRAMME", "-", "-", "-"],
	# things settling
	"answer_card": ["-", "-", "STOP", "STOP", "-", "-", "-", "-", "-"],
	"answer_folder": ["-", "-", "STOP", "STOP", "-", "-", "-", "-", "-"],
	"card_x": ["-", "-", "STOP", "INTERRUPT", "-", "-", "-", "-", "-"],
	"left_desk": ["-", "-", "STOP", "STOP", "-", "-", "-", "-", "-"],
	"programme_chosen": ["-", "-", "-", "-", "STOP", "STOP", "-", "-", "-"],
	"offer_emptied": ["RUN", "STOP", "-", "-", "STOP", "STOP", "-", "-", "-"],
	"dev_pause_on": ["STOP", "STOP", "DECISION", "INTERRUPT", "PROGRAMME", "PROGRAMME", "-", "-", "-"],
	"dev_pause_off": ["RUN", "RUN", "RUN", "RUN", "-", "-", "-", "-", "-"],
}
const SPEED_EVENTS := ["speed_key", "speed_button", "placing_speed_key", "replayed_speed_key"]

var _failures: Array[String] = []
var _main
var _frame := 0
var _layer := ""  # the scene or modal the state or the event put up
var _term := 0


func _init() -> void:
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 3:
		return false
	# No day may pass on its own: every check reads the holds, not the frame time.
	_main._clock.set_process(false)
	_expect("a new game", "PROGRAMME")
	_term = _main._state.player().programme_chosen_term
	for event in TABLE:
		for i in STATES.size():
			var want := String(TABLE[event][i])
			if want != "-":
				_cell(STATES[i], event, want)
	_check_the_replay()
	_check_the_request_speed()
	_check_the_hold_line()
	_check_the_clock_mark()
	_check_the_clock_mark_holds()
	_check_a_played_past_interrupt()
	_check_one_of_several_decisions()
	_check_the_month_stop_under_an_interrupt()
	_check_one_writer()
	_check_the_offer_under_placement()
	_finish()
	return true


func _cell(state: String, event: String, want: String) -> void:
	var name := "%s + %s" % [state, event]
	_enter(state)
	call("_ev_" + event)
	var parts := want.split(">")
	_expect(name, parts[0])
	if parts.size() > 1:
		_close()
		_expect(name + ", closed", parts[1])
	if event in SPEED_EVENTS and _main._clock.speed != 2:
		_fail("%s: speed %d, want 2" % [name, _main._clock.speed])
	if event == "space" and state == "UNSEEN" and not _main._windows.is_open("events"):
		_fail("%s: the offer was not opened on the Folder" % name)


## Back to a stopped clock at speed 3 with nothing on screen, the desk or the offer.
func _reset() -> void:
	_close()
	_main._windows.close_all()
	var ns = _main._state.player()
	ns.event_queue.clear()
	ns.event_history.clear()
	for card in _main._event_cards.keys():
		_main._hud.inbox.dismiss(card)
	_main._event_cards.clear()
	_main._unseen_events.clear()
	_main._month_stopped.clear()
	ns.audience_requests.clear()
	ns.programme_chosen_term = ns.terms_served  # no offer
	_main._enforce_term_start_programme()
	ns.programme.clear()
	ProgrammeFile._seen.erase(_main.get_instance_id())
	_main._messages = {}
	_main._month_runner.replaying = false
	_main._holds.stop()
	_main._clock.set_speed(3)


func _enter(state: String) -> void:
	_reset()
	match state:
		"RUN":
			_space()
		"DECISION":
			_space()
			_pause_band(1)
			_arrive(ORDINARY)
		"INTERRUPT":
			_space()
			_arrive(INTERRUPT)
		"UNSEEN", "SEEN":
			_offer()
			if state == "SEEN":
				ProgrammeFile.open(_main)
				_main._windows.close_all()
		"SCENE":
			_space()
			_ev_summit()
		"M_RUN":
			_space()
			_ev_save_load()
		"M_STOP":
			_ev_save_load()


func _close() -> void:
	match _layer:
		"summit":
			_main._windows.close("summit")
		"save_load":
			_main._save_load_panel.close()
		"settings":
			_main._settings_panel.close()
			_main._close_pause_menu()
		"pause_menu":
			_main._close_pause_menu()
		"finance":
			_main._windows.content("finances").close_sheet()
		"phone":
			PhoneDriver.dialog_of(_main).close()
		"placing":
			_main._station.close()
	_layer = ""


func _read() -> String:
	var holds: Dictionary = _main._holds._reasons
	for reason in ["audience", "summit", "election"]:
		if holds.has(reason):
			return "SCENE"
	for reason in ["system", "finance", "phone"]:
		if holds.has(reason):
			return "MODAL"
	if holds.has("decision"):
		return "INTERRUPT" if Events.interrupt_pending(_main._state.player()) else "DECISION"
	if holds.has("programme"):
		return "PROGRAMME"
	return "STOP" if _main._clock.paused else "RUN"


func _expect(what: String, want: String) -> void:
	var got := _read()
	if got != want or _main._clock.paused != (want != "RUN"):
		_fail("%s: %s (paused %s), want %s" % [what, got, _main._clock.paused, want])


# --- the doors ---------------------------------------------------------------

func _key(keycode: Key) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = keycode
		key.physical_keycode = keycode
		key.pressed = down
		root.push_input(key)


func _space() -> void:
	_key(KEY_SPACE)


func _click(button: Button) -> void:
	Click.half(root, button, true)
	Click.half(root, button, false)


func _arm() -> void:
	_main._energy_panel.order_armed.emit(String(_main._loader.energy_actions[0].id))
	_layer = "placing"


func _announce(id: String):
	var state = _main._state
	var ev = Events.event_by_id(_main._loader, id)
	if ev == null:
		_fail("premise: no event " + id)
		return null
	Events.announce(state.player(), ev, int(state.year) * 12 + int(state.month), Events.region_names(state.player(), _main._loader))
	return ev


## The month end's own door for what arrived (desk_cards.gd).
func _arrive(id: String) -> void:
	var state = _main._state
	var ns = state.player()
	var before := {}
	for entry in ns.event_queue:
		before[String(entry.get("event_id", ""))] = entry
	var snapshot := Trends.snapshot_now(state)
	_announce(id)
	_main._card_events(int(state.year), int(state.month), before, snapshot)
	_main._enforce_interrupt()


func _offer() -> void:
	var ns = _main._state.player()
	ns.programme_chosen_term = _term
	_main._enforce_term_start_programme()


## A second ordinary event, so an arrival on a desk that holds one is a new row.
func _another() -> String:
	return "bond_yield_wobble"


## The player's pause band for every category: 1 stops for all news, OFF for none.
func _pause_band(band: int) -> void:
	var messages := {}
	for category in EventsK.CATEGORIES:
		messages[category] = {"notify": 1, "feed": 1, "popup": 1, "pause": band}
	_main._messages = messages


func _ev_pause_button() -> void:
	_click(_main._hud.clock_cluster._pause_button)


func _ev_space() -> void:
	_space()


func _ev_speed_key() -> void:
	_key(KEY_2)


func _ev_speed_button() -> void:
	_click(_main._hud.clock_cluster._speed_buttons[2])


func _ev_placing_space() -> void:
	_arm()
	_space()


func _ev_placing_speed_key() -> void:
	_arm()
	_key(KEY_2)


func _ev_replayed_space() -> void:
	_main._month_runner.replaying = true
	_space()
	_main._month_runner.replaying = false


func _ev_replayed_pause_button() -> void:
	_main._month_runner.replaying = true
	_ev_pause_button()
	_main._month_runner.replaying = false


func _ev_replayed_speed_key() -> void:
	_main._month_runner.replaying = true
	_key(KEY_2)
	_main._month_runner.replaying = false


func _ev_arrival() -> void:
	_pause_band(1)
	_arrive(_another())


func _ev_quiet_arrival() -> void:
	_pause_band(MessageSettings.OFF)
	_arrive(_another())


func _ev_lapse_guard() -> void:
	_pause_band(MessageSettings.OFF)
	_arrive(_another())
	var ns = _main._state.player()
	for entry in ns.event_queue:
		if String(entry["event_id"]) == _another():
			entry["months_left"] = 1
	_main._guard_lapses(ns)


## 0.5.5: a quiet entry with months to run, then the month's stop's own door.
func _ev_month_stop() -> void:
	_pause_band(MessageSettings.OFF)
	_arrive(_another())
	DeskCards.month_stop(_main)


## 0.5.5: a turn with an interrupt and a due request holds once, and the request is left unmarked.
func _check_the_month_stop_under_an_interrupt() -> void:
	_reset()
	var ns = _main._state.player()
	var now := int(_main._state.year) * 12 + int(_main._state.month)
	ns.audience_requests.append({"id": "r1", "person_id": "p", "object": "meter:x", "stance": "for",
		"status": "pending", "arrived_month": now - 2, "deadline_month": now})
	_arrive(INTERRUPT)
	DeskCards.month_stop(_main)
	if _read() != "INTERRUPT" or _main._month_stopped.has(MonthStop.key_request("r1")):
		_fail("an interrupt's turn with a due request: %s, marked %s" % [_read(), _main._month_stopped])
	ns.audience_requests.clear()


func _ev_interrupt() -> void:
	_announce(INTERRUPT)
	_main._enforce_interrupt()


func _ev_offer() -> void:
	_offer()


func _ev_summit() -> void:
	_main._open_summit("DEU", Trends.snapshot_now(_main._state))
	_layer = "summit"


func _ev_save_load() -> void:
	_main._hud.title_bar.save_load_requested.emit()
	_layer = "save_load"


func _ev_settings() -> void:
	_main._open_pause_menu()
	_main._pause_menu.settings_requested.emit()
	_layer = "settings"


func _ev_pause_menu() -> void:
	_main._open_pause_menu()
	_layer = "pause_menu"


func _ev_finance() -> void:
	_main._windows.content("finances").sheet().show()
	_layer = "finance"


func _ev_phone() -> void:
	var people: Array = _main._loader.people.get(String(_main._state.player().id), [])
	PhoneDriver.open_call(_main, String(people[0].id), [])
	_layer = "phone"


func _ev_answer_card() -> void:
	var card := String(_main._event_cards.keys()[0])
	_main._hud.inbox.card_action.emit(card, 0)


func _ev_answer_folder() -> void:
	var entry: Dictionary = _main._state.player().event_queue[0]
	var ev = Events.event_by_id(_main._loader, String(entry["event_id"]))
	var before := Trends.snapshot_now(_main._state)
	Events.answer(_main._state, _main._loader, String(ev.id), String(ev.choices[0]["id"]))
	_main._events_panel.acted.emit(before, "test")


func _ev_card_x() -> void:
	var card := String(_main._event_cards.keys()[0])
	_main._hud.inbox.dismiss(card)
	_main._hud.inbox.card_dismissed.emit(card)


func _ev_left_desk() -> void:
	var state = _main._state
	var ns = state.player()
	var before := {}
	for entry in ns.event_queue:
		before[String(entry.get("event_id", ""))] = entry
	ns.event_queue.clear()
	_main._card_events(int(state.year), int(state.month), before, Trends.snapshot_now(state))


func _ev_programme_chosen() -> void:
	var offer: Array = ProgrammeFile.offer(_main)
	_main._on_programme_chosen(String(offer[0]["id"]))


func _ev_offer_emptied() -> void:
	var ns = _main._state.player()
	ns.programme_chosen_term = ns.terms_served
	_main._enforce_term_start_programme()


func _ev_dev_pause_on() -> void:
	DevConsole.MainHost.new(_main, null).set_paused("on")


func _ev_dev_pause_off() -> void:
	DevConsole.MainHost.new(_main, null).set_paused("off")


# --- beyond the table --------------------------------------------------------

## The blind replay of 2026-12-05 at speed 3: news stops the clock, the player presses pause,
## answers, and nothing may run it. The same without the press: answering leaves it stopped.
func _check_the_replay() -> void:
	for pressed in [true, false]:
		_enter("DECISION")
		var date := [_main._clock.year, _main._clock.month, _main._clock.day]
		if pressed:
			_ev_pause_button()
		_ev_answer_card()
		_main._clock._process(40.0)  # 280 days at speed 3, were it running
		if [_main._clock.year, _main._clock.month, _main._clock.day] != date:
			_fail("the replay (pause pressed %s): months passed after the answer" % pressed)
			_main._clock.year = date[0]
			_main._clock.month = date[1]
			_main._clock.day = date[2]


## A request's arrival slows to 1 and owes the old speed until it is seen; a speed picked by
## hand forgets it, 1 included.
func _check_the_request_speed() -> void:
	for c in [[0, 3], [1, 1], [2, 2]]:
		_reset()
		AudienceDriver._slow_for(_main, [{"id": "probe"}])
		if _main._clock.speed != 1:
			_fail("a request's arrival did not slow the clock to 1 (%d)" % _main._clock.speed)
		if c[0] > 0:
			_key(KEY_1 + int(c[0]) - 1)
			_space()
		AudienceDriver._seen(_main, "probe")
		if _main._clock.speed != c[1]:
			_fail("request seen after picking %d: speed %d, want %d" % [c[0], _main._clock.speed, c[1]])


## The "needs an answer" line is the game's: gone once the player has taken the clock.
func _check_the_hold_line() -> void:
	_enter("DECISION")
	if _main._hud.clock_cluster.hold_reason().is_empty():
		_fail("a decision's hold says nothing")
	_ev_pause_button()
	if not _main._hud.clock_cluster.hold_reason().is_empty():
		_fail("the player's pause kept the line: " + _main._hud.clock_cluster.hold_reason())
	_main._settle_decision()
	if not _main._hud.clock_cluster.hold_reason().is_empty():
		_fail("the line came back on a clock the player paused: " + _main._hud.clock_cluster.hold_reason())


## The clock says who stopped it and what starts it (docs/design/clock-states.md, "The clock's mark"):
## the two lines under the date in every state, and what a click on the cause does.
func _check_the_clock_mark() -> void:
	var cluster = _main._hud.clock_cluster
	var cases := {
		"running": ["", "", false],
		"player": ["Paused by you", "Space to resume", false],
		"decision": ["Paused by the game", "Answer “%s”, then Space" % Strings.row_name("events",
			Events.event_by_id(_main._loader, ORDINARY)), true],
		"programme": ["Paused by the game", "Choose the term’s programme, then Space", true],
		"summit": ["Paused by the game", "Close the state visit, then Space", false],
		"audience": ["Paused by the game", "Close the audience, then Space", false],
		"menu": ["Paused while the pause menu is open", "", false],
	}
	for key in cases:
		_enter("RUN" if key == "running" else "DECISION" if key == "decision" else "UNSEEN" if key == "programme" else "STOP")
		match key:
			"player":
				_ev_pause_button()
			"summit":
				_ev_summit()
			"audience":
				AudienceDriver.scene_of(_main).visiting = "Probe"
				_main._windows.open("audience")
				_main._holds.hold("audience", true)
				_main._hud.clock_cluster.refresh(_main._clock, preload("res://src/ui/hold_reason.gd").line(_main))
			"menu":
				_ev_pause_menu()
		var want: Array = cases[key]
		if cluster.head_text() != want[0] or cluster.cause_text() != want[1] or cluster.cause_is_link() != want[2]:
			_fail("the clock's mark in '%s': '%s' / '%s' (link %s), want '%s' / '%s' (link %s)" % [key,
				cluster.head_text(), cluster.cause_text(), cluster.cause_is_link(), want[0], want[1], want[2]])
		_close()
		_main._windows.close_all()
		AudienceDriver.scene_of(_main).visiting = ""
		_main._holds.release("audience")
	# A name too long for the column is trimmed, never the way out after it.
	_enter("DECISION")
	var long_name := "The harvest that failed over there and the long winter after it"
	cluster._set_lines({"who": "game", "head": "Paused by the game", "link": {"card": "probe"}, "fmt": "Answer “%s”, then Space",
		"subject": long_name, "cause": "Answer “%s”, then Space" % long_name})
	var font: Font = cluster._link.get_theme_font("font")
	if cluster._column.size.x < 10.0:
		_fail("premise: the clock's column has no width")
	elif not cluster.cause_text().ends_with("”, then Space") or not cluster.cause_text().contains("…") 			or font.get_string_size(cluster.cause_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, cluster._link.get_theme_font_size("font_size")).x > cluster._column.size.x 			or cluster._link.tooltip_text != "Answer “%s”, then Space" % long_name:
		_fail("a long event name cost the clock's way out: '%s'" % cluster.cause_text())
	# A click on the cause: the decision's card to the top of the inbox, the offer on the Folder.
	_enter("DECISION")
	var inbox = _main._hud.inbox
	var card := ""
	for id in _main._event_cards:
		card = String(id)
	inbox.push("A newer decision", "body", [], null, true)
	cluster._link.pressed.emit()
	if card.is_empty() or inbox._rows[inbox.lane_of(card)].get_child(0) != inbox._cards[card]:
		_fail("a click on the decision's line did not raise its card")
	_enter("UNSEEN")
	cluster._link.pressed.emit()
	if not _main._windows.is_open("events") or not ProgrammeFile.offer_seen(_main):
		_fail("a click on the programme's line did not open the offer")


## The rest of the clock's mark, each read by a PLAIN refresh (what the top bar does after any command): the
## phone, the settings, the finance bill and an election result say their lines; releasing a stay hold
## (the result, a state visit) leaves the player's line, not the stale one; a stack change moves no card.
func _check_the_clock_mark_holds() -> void:
	var cluster = _main._hud.clock_cluster
	for c in [["phone", "_ev_phone", "Paused by the game", "End the call, then Space"],
			["settings", "_ev_settings", "Paused while Settings is open", ""],
			["finance", "_ev_finance", "Paused while the finance bill is open", ""]]:
		_enter("STOP")
		call(c[1])
		cluster.refresh(_main._clock)
		if cluster.head_text() != c[2] or cluster.cause_text() != c[3]:
			_fail("%s: the plain refresh reads '%s' / '%s', want '%s' / '%s'" % [c[0], cluster.head_text(), cluster.cause_text(), c[2], c[3]])
		_close()
		_main._windows.close_all()
	_enter("STOP")
	_main._holds.hold("election", true)
	cluster.refresh(_main._clock)
	if cluster.head_text() != "Paused by the game" or cluster.cause_text() != "Close the result, then Space":
		_fail("an election result reads '%s' / '%s' after a plain refresh" % [cluster.head_text(), cluster.cause_text()])
	_main._holds.release("election")
	cluster.refresh(_main._clock)
	if cluster.head_text() != "Paused by you":
		_fail("the result went and the clock still reads '%s' / '%s'" % [cluster.head_text(), cluster.cause_text()])
	_enter("STOP")
	_ev_summit()
	_close()
	cluster.refresh(_main._clock)
	if cluster.head_text() != "Paused by you":
		_fail("the state visit closed and the clock still reads '%s' / '%s'" % [cluster.head_text(), cluster.cause_text()])
	# An open audience outranks a pending decision: the player is in the scene, the card waits behind it.
	_enter("DECISION")
	AudienceDriver.scene_of(_main).visiting = "Probe"
	_main._windows.open("audience")
	_main._holds.hold("audience", true)
	cluster.refresh(_main._clock)
	if cluster.cause_text() != "Close the audience, then Space" or cluster.cause_is_link():
		_fail("an audience over a pending decision reads '%s' (link %s)" % [cluster.cause_text(), cluster.cause_is_link()])
	_main._windows.close("audience")
	AudienceDriver.scene_of(_main).visiting = ""
	_main._holds.release("audience")
	# The head's tone: the player's pause is grey, the game's hold amber, a running clock has none.
	_enter("STOP")
	_ev_pause_button()
	if cluster._head.theme_type_variation != UiTheme.CAPTION_CHROME:
		_fail("the player's pause head is '%s', not the caption grey" % cluster._head.theme_type_variation)
	_enter("DECISION")
	if cluster._head.theme_type_variation != UiTheme.WARN_TEXT:
		_fail("the game's hold head is '%s', not WARN" % cluster._head.theme_type_variation)
	_enter("RUN")
	if cluster._head.visible or not cluster.head_text().is_empty():
		_fail("a running clock still shows the head '%s'" % cluster.head_text())
	# A stack change is not a hold starting: it leaves the lane as the player arranged it.
	_enter("DECISION")
	var inbox = _main._hud.inbox
	var newer: String = inbox.push("A newer decision", "body", [], null, true)
	_main._windows.open("finances")
	_main._windows.close_all()
	var top: Node = inbox._rows[inbox.lane_of(newer)].get_child(0)
	if top != inbox._cards[newer]:
		_fail("a tab opened and closed moved the held decision's card above the player's arrangement")


## An interrupt the player has run past: the finance bill and the phone (scene rank) stop the
## clock again on closing; a system screen does only if the player had stopped it.
func _check_a_played_past_interrupt() -> void:
	for c in [["finance", true, "INTERRUPT"], ["phone", true, "INTERRUPT"], ["save_load", true, "RUN"],
			["settings", true, "RUN"], ["pause_menu", true, "RUN"], ["save_load", false, "INTERRUPT"]]:
		var what := "%s over a played-past interrupt (running %s)" % [c[0], c[1]]
		_enter("INTERRUPT")
		_space()
		if not c[1]:
			_space()
		_expect(what + ", before", "RUN" if c[1] else "STOP")
		call("_ev_" + String(c[0]))
		_expect(what, "MODAL")
		_close()
		_expect(what + ", closed", c[2])


func _check_one_of_several_decisions() -> void:
	_enter("DECISION")
	_arrive(_another())
	_ev_answer_card()
	_expect("one of two decisions answered", "DECISION")
	_ev_answer_card()
	_expect("both decisions answered", "STOP")


## The press that opens the offer drops an armed placement first, or the Folder would open over
## a live reticle.
func _check_the_offer_under_placement() -> void:
	_enter("UNSEEN")
	_arm()
	_space()
	if not _main._windows.is_open("events"):
		_fail("placing: Space did not open the offer")
	if _main._map_view.is_placing():
		_fail("placing: the offer opened over an armed reticle")
	_layer = ""


## One owner: no other file of the interface writes the clock's pause or speed.
func _check_one_writer() -> void:
	var writes := RegEx.create_from_string("clock\\.(paused\\s*=[^=]|speed\\s*=[^=]|set_speed\\(|toggle_pause\\()")
	for file in DirAccess.get_files_at("res://src/ui"):
		if not file.ends_with(".gd") or file == "clock_holds.gd":
			continue
		for line in FileAccess.get_file_as_string("res://src/ui/" + file).split("\n"):
			if not line.strip_edges().begins_with("#") and writes.search(line) != null:
				_fail("%s writes the clock: %s" % [file, line.strip_edges()])


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_clock_states: all checks passed")
		quit(0)
		return
	for f in _failures:
		printerr("FAIL: %s" % f)
	printerr("%d failures" % _failures.size())
	quit(1)
