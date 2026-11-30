extends SceneTree

## Headless test: godot --headless --script res://tests/test_clock_holds.gd
## Non-zero exit on any failure.
##
## The clock runs only because the player pressed play (clock_holds.gd; the 5.3 closing
## gate, pains 3 and 4). Whatever holds it gives back what the player had before:
##   1. the term's programme chosen at boot leaves the clock paused;
##   2. an audience left leaves a paused clock paused, and a running one running;
##   3. Save / Load holds the clock while it is open, from either door, and a failed
##      load leaves it paused;
##   4. the first Space after a scene closes is the clock's: no button eats it (a guard,
##      green before clock_holds.gd too: the gate's late stop did not reproduce here).
## The presses are real (pushed through the viewport), so focus is part of the check.

const Audiences = preload("res://src/sim/audiences.gd")
const WantTerms = preload("res://src/sim/want_terms.gd")
const AudienceDriver = preload("res://src/ui/audience_driver.gd")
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
			_check_the_programme_choice()
			_check_save_load()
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
			_expect(true, "the audience did not hold the clock")
			_end_in_sim()
		15:
			_press_leave(true)
		17:
			_press_leave(false)
		19:
			_expect_left(false, "an audience opened on a running clock")
			_day = _main._clock.day
			_space()
			_expect(true, "the first Space after an audience closed did not stop the clock")
			if _main._clock.day != _day:
				_fail("the day moved under that press")
			_finish()
			return true
	return false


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
	# A load that fails leaves the clock stopped, the dialog closed too.
	_main._on_load_requested("test_clock_holds_no_such_slot")
	_main._save_load_panel.close()
	_expect(true, "a failed load left the clock running")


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
