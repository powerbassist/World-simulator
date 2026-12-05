extends SceneTree

## Headless test: godot --headless --script res://tests/test_clock_holds.gd
## Non-zero exit on any failure.
##
## The clock runs only because the player pressed play (clock_holds.gd; the 5.3 closing
## gate, pains 3 and 4). A scene the GAME opened -- a booked audience, a state visit, an
## election result, the term's programme, an interrupt -- leaves it paused whatever ran
## before; a modal the PLAYER opened gives back what it found:
##   1. the term's programme chosen at boot leaves the clock paused;
##   2. an audience, a state visit, an election result, a mid-game programme choice and an
##      answered interrupt leave it paused, and no play press runs it behind the first two;
##   3. Save / Load holds the clock while it is open, from either door, and a failed
##      load changes nothing more;
##   4. the first Space after a scene closes is the clock's: no button eats it (a guard,
##      green before clock_holds.gd too: the gate's late stop did not reproduce here);
##   5. the cluster's pause only stops: news that has just stopped the clock is not
##      un-stopped by it (blind play 2026-12-05, two months lost), nor by the answer.
## The presses are real (pushed through the viewport), so focus is part of the check.

const Audiences = preload("res://src/sim/audiences.gd")
const WantTerms = preload("res://src/sim/want_terms.gd")
const AudienceDriver = preload("res://src/ui/audience_driver.gd")
const Events = preload("res://src/sim/events.gd")
const Trends = preload("res://src/ui/trends.gd")
const Click = preload("res://tests/click.gd")

var _failures: Array[String] = []
var _main
var _frame := 0
var _asked: Array = []  # people already given a request, so the second audience is another's
var _day := 0


func _init() -> void:
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	match _frame:
		3:
			# No day may pass on its own: every check reads the holds, not the frame time.
			_main._clock.set_process(false)
			_check_pause_keeps_the_offer()
			_check_the_programme_choice()
			_check_save_load()
			_check_the_state_visit()
			_check_the_interrupt()
			_check_pause_after_news()
			_check_the_election_then_the_programme()
			_main._clock.paused = true
			_open_an_audience()
		5:
			_end_in_sim()
		7:
			_press_leave(true)
		9:
			_press_leave(false)  # the one real press: where the focus goes is the point
		11:
			_expect_left(true, "an audience opened on a paused clock")
			_space()
			_expect(false, "Space after an audience left paused did not play")
			_open_an_audience()  # on the running clock that press left
		13:
			_check_no_press_runs_it("an audience")
			_end_in_sim()
		15:
			_press_leave(true)
		17:
			_press_leave(false)
		19:
			_expect_left(true, "an audience opened on a running clock")
			_day = _main._clock.day
			_space()
			_expect(false, "the first Space after an audience closed did not play")
			_space()
			_expect(true, "the second Space did not stop the clock")
			if _main._clock.day != _day:
				_fail("the day moved under that press")
			_finish()
			return true
	return false


## A pause press on a new game keeps the offer's guard: the next speed opens the Folder. Then
## Space runs and Pause stops, so the choice that follows meets a clock the player paused.
func _check_pause_keeps_the_offer() -> void:
	var cluster = _main._hud.clock_cluster
	_click(cluster._pause_button)
	_click(cluster._speed_buttons[1])
	_expect(true, "a speed after a pause press ran the clock past an offer never shown")
	if not _main._windows.is_open("events"):
		_fail("a speed after a pause press did not open the offer on the Folder")
	_main._windows.close("events")
	_space()
	_expect(false, "premise: Space with the offer shown did not run the clock")
	_click(cluster._pause_button)
	_expect(true, "the pause button did not stop the clock on the new game")


func _check_the_programme_choice() -> void:
	var ns = _main._state.player()
	var offer: Array = preload("res://src/sim/programme.gd").available(_main._state, ns, _main._loader)
	if offer.is_empty():
		_fail("premise: a new game offers no programme")
		return
	_expect(true, "premise: a new game does not open paused")
	_main._on_programme_chosen(String(offer[0]["id"]))
	_expect(true, "choosing the programme started a clock the player never ran")


func _check_save_load() -> void:
	var clock = _main._clock
	clock.paused = false
	_main._hud.title_bar.save_load_requested.emit()
	_expect(true, "the clock runs behind the Save / Load dialog")
	_main._save_load_panel.close()
	_expect(false, "closing Save / Load did not give the running clock back")
	clock.paused = true
	_main._hud.title_bar.save_load_requested.emit()
	_main._save_load_panel.close()
	_expect(true, "closing Save / Load started a paused clock")
	# Through the pause menu: menu, dialog, back to the menu, resume.
	clock.paused = false
	_main._open_pause_menu()
	_main._pause_menu.save_load_requested.emit()
	_expect(true, "the clock runs behind Save / Load from the pause menu")
	_main._save_load_panel.close()
	_expect(true, "the clock runs behind the pause menu the dialog came back to")
	_main._close_pause_menu()
	_expect(false, "leaving the pause menu did not give the running clock back")
	# A load that fails changes nothing more: the dialog's own hold stops the clock and
	# gives it back.
	_main._on_load_requested("test_clock_holds_no_such_slot")
	_expect(true, "the clock runs behind a failed load's dialog")
	_main._save_load_panel.close()
	_expect(false, "a failed load did not leave the running clock as it was")


## The player has pressed play: no hold is left and time runs.
func _running() -> void:
	_main._holds.by_hand()
	_main._clock.paused = false


## Space and the cluster, under a scene: refused, so its hold stands.
func _check_no_press_runs_it(under: String) -> void:
	_expect(true, "%s did not hold the clock" % under)
	_space()
	_main._hud.clock_cluster.speed_selected.emit(1)
	_expect(true, "a play press ran the clock behind %s" % under)


func _check_the_state_visit() -> void:
	_running()
	_main._open_summit("DEU", Trends.snapshot_now(_main._state))
	if not _main._windows.is_open("summit"):
		_fail("premise: no summit opened for Germany")
		return
	_check_no_press_runs_it("a state visit")
	_main._windows.close("summit")
	_expect(true, "closing a state visit started the clock")


func _check_the_interrupt() -> void:
	var state = _main._state
	var ns = state.player()
	var ev = Events.event_by_id(_main._loader, "blackout_night")
	if ev == null or not bool(ev.interrupt):
		_fail("premise: blackout_night missing or not an interrupt")
		return
	ns.event_queue.clear()
	_main._unseen_events.clear()
	_running()
	Events.announce(ns, ev, int(state.year) * 12 + int(state.month), Events.region_names(ns, _main._loader))
	_main._enforce_interrupt()
	_expect(true, "an interrupt did not hold the clock")
	if Events.answer(state, _main._loader, String(ev.id), String(ev.choices[0]["id"])).is_empty():
		_fail("premise: could not answer the interrupt")
	_main._resume_if_decision_settled()
	_expect(true, "answering an interrupt started the clock")
	ns.event_queue.clear()


## News lands on a running clock and stops it; the player, who meant to stop it, then presses
## the pause button. Real clicks; the clock is driven by hand through its own _process().
func _check_pause_after_news() -> void:
	var clock = _main._clock
	var pause: Button = _main._hud.clock_cluster._pause_button
	var ev = Events.event_by_id(_main._loader, "for_arms_export_row")
	if ev == null or bool(ev.interrupt):
		_fail("premise: for_arms_export_row missing or an interrupt")
		return
	_land_news(ev)
	_expect(true, "premise: the arriving news did not stop the clock")
	var date := [clock.year, clock.month, clock.day]
	for press in ["first", "second"]:
		_click(pause)
		_expect(true, "the %s pause press after news left the clock running" % press)
		clock._process(40.0)  # 280 days at speed 3, were it running
		if [clock.year, clock.month, clock.day] != date or not pause.button_pressed:
			_fail("after the %s pause press: the date moved or the button is not lit" % press)
	if _main._paused_for_decision:
		_fail("the pause button left the arrival flag up")
	_answer(ev)
	_expect(true, "answering the news ran a clock the player had paused")
	# A speed is still the way back, and a plain pause on a running clock stops it.
	_click(_main._hud.clock_cluster._speed_buttons[3])
	_expect(false, "a speed press did not run the clock again")
	_click(pause)
	_expect(true, "the pause button did not stop a running clock")
	# A press made while a month closed, replayed after its news (month_runner.gd).
	_land_news(ev)
	_main._month_runner.replaying = true
	_click(pause)
	_main._month_runner.replaying = false
	_answer(ev)
	_expect(true, "a pause replayed after a month close was lost to the answer")


## The month end's own door for what arrived (desk_cards.gd), on a clock running at speed 3.
func _land_news(ev) -> void:
	var state = _main._state
	var ns = state.player()
	ns.event_queue.clear()
	_main._unseen_events.clear()
	_running()
	_main._clock.set_speed(3)
	var before := Trends.snapshot_now(state)
	Events.announce(ns, ev, int(state.year) * 12 + int(state.month), Events.region_names(ns, _main._loader))
	_main._card_events(int(state.year), int(state.month), {}, before)


func _answer(ev) -> void:
	if Events.answer(_main._state, _main._loader, String(ev.id), String(ev.choices[0]["id"])).is_empty():
		_fail("premise: could not answer the news")
	_main._unseen_events.clear()
	_main._resume_if_decision_settled()


func _click(button: Button) -> void:
	Click.half(root, button, true)
	Click.half(root, button, false)


## A real month end with a vote in it, on a running clock. The offer is shut while the
## result is dismissed, so the election's own hold is what is read; then it is opened
## again, mid-game, on a running clock.
func _check_the_election_then_the_programme() -> void:
	var state = _main._state
	var ns = state.player()
	var clock = _main._clock
	var now: int = int(state.year) * 12 + int(state.month)  # month is 1-based
	ns.next_executive_year = now / 12
	ns.next_executive_month = now % 12 + 1
	_running()
	for _d in range(62):
		clock.advance_one_day()
		if _main._election_panel.visible:
			break
	if not _main._election_panel.visible:
		_fail("premise: no election result came up in two months")
		return
	_expect(true, "an election result did not hold the clock")
	ns.in_government = true  # a defeat leaves for the menu; the hold is the subject
	ns.event_queue.clear()
	_main._unseen_events.clear()
	var chosen: int = ns.programme_chosen_term
	ns.programme_chosen_term = ns.terms_served
	_main._resume_if_decision_settled()  # nothing else holds the clock
	_main._hud.clock_cluster.pause_pressed.emit()  # a pause press under the result changes nothing
	# The footer's own two lines (election_panel.gd).
	_main._election_panel.hide()
	_main._election_panel.dismissed.emit()
	_expect(true, "dismissing an election result started the clock")
	ns.programme_chosen_term = chosen
	_running()
	_main._enforce_term_start_programme()
	var offer: Array = preload("res://src/sim/programme.gd").available(state, ns, _main._loader)
	if offer.is_empty():
		_fail("premise: the new term offers no programme")
		return
	_expect(true, "a mid-game offer did not hold the clock")
	_main._on_programme_chosen(String(offer[0]["id"]))
	_expect(true, "a mid-game programme choice started the clock")


## One request, booked through the sim's command on its first free day, and that day
## reached through the game's own day door -- the audience opens by itself.
func _open_an_audience() -> void:
	var state = _main._state
	var ns = state.player()
	var now: int = int(state.year) * 12 + int(state.month)
	var id := ""
	for person in _main._loader.people.get(String(ns.id), []):
		var acts: Array = person.wants.filter(func(w): return WantTerms.is_act(String(w["object"])) and not String(w["object"]).begins_with("office:"))
		if acts.is_empty() or String(person.id) == String(ns.head_of_state_person_id) or _asked.has(String(person.id)):
			continue
		_asked.append(String(person.id))
		Audiences._arrive(ns, person, acts[0], now, [])
		id = String(ns.audience_requests[-1]["id"])
		break
	for date in Audiences.offered_dates(state, ns, id):
		if bool(date["free"]) and bool(Audiences.book(state, ns, _main._loader, id, date).get("ok", false)):
			state.year = int(date["year"])
			state.month = int(date["month"])
			_main._on_day_advanced(int(date["year"]), int(date["month"]), int(date["day"]))
			if not _main._windows.is_open("audience"):
				_fail("premise: the booked day did not open the audience")
			return
	_fail("premise: could not book a request")


## The refusal card's own signal: the sim closes the audience, the scene stays up on its
## last button.
func _end_in_sim() -> void:
	AudienceDriver.scene_of(_main).ended.emit()


func _press_leave(down: bool) -> void:
	var button: Button = AudienceDriver.scene_of(_main)._end
	if down and not button.is_visible_in_tree():
		_fail("premise: no button leaves the audience")
	Click.half(root, button, down)


func _expect_left(paused: bool, what: String) -> void:
	if _main._windows.is_open("audience"):
		_fail("premise: the press did not leave the audience")
	_expect(paused, "%s: wrong clock after leaving" % what)


func _space() -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_SPACE
		key.physical_keycode = KEY_SPACE
		key.pressed = down
		root.push_input(key)


func _expect(paused: bool, what: String) -> void:
	if _main._clock.paused != paused:
		_fail("%s (paused %s)" % [what, _main._clock.paused])


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_clock_holds: all checks passed")
		quit(0)
		return
	for f in _failures:
		printerr("FAIL: %s" % f)
	quit(1)
