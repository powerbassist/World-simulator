extends SceneTree

## Headless test: godot --headless --script res://tests/test_order_paper.gd
## Non-zero exit on any failure.
##
## V5.3 screen 4, PR 1: the order paper on the Bills tab, the Queue verb on a law's sheet and the
## right click. What can fail silently, pinned before the PR left the branch:
##   - THE PAPER READS THE SIM: four places (the month's slot, then the queue's three), each with
##     the bill's name and the day it divides; a free place says so.
##   - THE ORDER IS THE PLAYER'S: a drag (drag data and drop, since a headless run has no cursor)
##     and the plate's Move earlier / Move later / Take out are BillQueue commands, and the paper
##     redraws in the new order. The month's slot takes no drop and gives no drag.
##   - THE VERB IS NEVER A DEAD PRESS: while the slot is held a law's sheet offers Queue, a real
##     press queues it at the sheet's size grade, a full queue shows it down with its reason, a
##     queued law shows Take out, and the briefing's Go still finds an ENABLED control tagged
##     with the law (the dead end RF3 exists to catch).
##   - THE RIGHT CLICK is the same table: Propose (down, with the slot's reason), Queue, Open the
##     sheet, on the row's own button.

const BillQueue = preload("res://src/sim/bill_queue.gd")
const FinanceBill = preload("res://src/sim/finance_bill.gd")
const BillVerbs = preload("res://src/ui/bill_verbs.gd")
const Legislature = preload("res://src/sim/legislature.gd")
const Bills = preload("res://src/sim/bills.gd")
const Strings = preload("res://src/ui/strings.gd")
const ActsOn = preload("res://src/ui/acts_on.gd")
const OrderSlot = preload("res://src/ui/order_slot.gd")
const Click = preload("res://tests/click.gd")
const DateText = preload("res://src/ui/date_text.gd")
const VerbBlock = preload("res://src/ui/verb_block.gd")
const GameState = preload("res://src/core/game_state.gd")

var _failures: Array[String] = []
var _main
var _frame := 0
var _ids: Array = []
var _queue_button: Button


func _init() -> void:
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	match _frame:
		3:
			_main._windows.open("legislature")
		5:
			_check_the_plates_propose_divides()
		6:
			_check_the_paper_is_absent_at_rest()
			_stage()
			if not _paper().visible:
				_fail("the order paper is hidden with a bill in the slot")
			_check_the_paper_reads_the_sim()
			_check_the_slot_takes_no_drop()
			_check_a_free_place_means_to_the_end()
			_check_the_plate_moves_and_takes_out()
			_check_the_sheet_offers_queue_and_the_go_finds_it()
			_check_the_right_click_is_the_same_table()
			_set_queue([_ids[1], _ids[2]])
		8:
			# A real drag through the viewport (the engine's own pipeline, so set_drag_preview
			# and the drop run as they do under a mouse): queue place 1 onto queue place 2.
			Click.half(root, _paper().places[1], true)
		9:
			_drag_to(_paper().places[2], 0.5)
		10:
			_drag_to(_paper().places[2], 1.0)
		11:
			Click.half(root, _paper().places[2], false)
		14:
			_check_the_real_drag_reordered()
			_set_queue([_ids[1], _ids[2]])
			_select(_ids[3])
		16:
			_queue_button = _sheet_button("Queue")
			if _queue_button == null:
				_fail("no Queue button to press")
				_finish()
				return true
			Click.half(root, _queue_button, true)
		18:
			Click.half(root, _queue_button, false)
		22:
			_check_a_real_press_queued_it()
			_check_a_full_queue_shows_queue_down_with_its_reason()
			_check_a_queued_law_shows_take_out()
			_check_take_out_on_a_later_place()
			_check_a_graded_law_queues_at_its_grade()
			_right_click_with_the_slot_held()
		24:
			_key(KEY_ENTER)
			_key(KEY_SPACE)
		26:
			_check_the_keys_pressed_no_verb()
			_check_a_stale_press_moves_the_picked_bill()
			_check_the_place_bounds()
			_check_a_load_drops_the_pick()
			_stage_a_tall_scroll()
		28:
			VerbBlock.light(_tall)
		31:
			_check_the_tall_scroll()
			_table_the_finance_bill()
		34:
			Click.half(root, _paper().places[0], true)
		35:
			Click.half(root, _paper().places[0], false)
		38:
			_check_the_slot_opens_the_bill()
			_press_withdraw()
		43:
			if _main.get_viewport().gui_get_focus_owner() != _law_row(_kept_row):
				_fail("Withdraw took the keyboard off the law it was on: %s" % _main.get_viewport().gui_get_focus_owner())
			_queue_behind_the_finance_bill()
		46:
			_click_a_queued_place("a law queued behind the finance bill")
			_queue_the_finance_bill()
		49:
			_click_a_queued_place("a queued finance bill")
			_main._windows.open("finances")
		52:
			(_main._windows.content("finances").rail().find_child("OpenBill", true, false) as Button).pressed.emit()
			if not _main._windows.is_open("legislature") or _at_vote().visible:
				_fail("a queued finance bill's Open the bill did not go to the order paper")
			_finish()
			return true
	return false


## The mouse play of gate 1: the order paper named the finance bill and a click on it did nothing.
func _table_the_finance_bill() -> void:
	_ns().tabled_bill = {}
	_ns().bill_queue = []
	var result: Dictionary = FinanceBill.table(_main._state, _main._loader, {"tax_rates_pct": {"vat": 1.0}})
	if not result.get("tabled", false):
		_fail("premise: the finance bill was not tabled: %s" % result)
	_main._windows.open("legislature")
	_refresh()


func _at_vote() -> Control:
	return _main._stack.find_child("SheetAtVote", true, false)


func _check_the_slot_opens_the_bill() -> void:
	if not _at_vote().is_visible_in_tree() or not _main._clock.paused:
		_fail("a click on the order paper's finance bill did not open it with the clock held")
		return
	_key(KEY_ESCAPE)
	if _at_vote().visible or not _main._windows.is_open("legislature"):
		_fail("Escape on the bill did not return to Parliament")
	for line in _panel()._laws._rows.get_children():
		if line.has_meta("pick"):
			_kept_row = String(line.get_meta("law_id"))
			break
	_law_row(_kept_row).grab_focus()
	_paper().places[0].opened.emit()


## QA's R3 and R4 on #606: only the month's slot opens the document. A bill still queued has no vote to show.
func _queue_behind_the_finance_bill() -> void:
	FinanceBill.table(_main._state, _main._loader, {"tax_rates_pct": {"vat": 1.0}})
	_set_queue([_ids[1]])


func _queue_the_finance_bill() -> void:
	_ns().tabled_bill = {}
	_ns().bill_queue = []
	Legislature.propose(_main._state, _main._loader, Legislature.open_law(_main._state, _ns(), _main._loader, _ids[0]))
	BillQueue.add(_main._state, {"finance": {"tax_rates_pct": {"vat": 1.0}}, "force": false})
	_refresh()


func _click_a_queued_place(what: String) -> void:
	if _paper().places[1].place_name() == "":
		_fail("premise: no bill in the queue's first place (%s)" % what)
	for down in [true, false]:
		Click.half(root, _paper().places[1], down)
	if _at_vote().visible:
		_fail("a click on %s opened the bill at vote" % what)
		_at_vote().hide()


## The law the keyboard is on when the bill opens.
var _kept_row := ""


func _law_row(id: String) -> Button:
	for line in _panel()._laws._rows.get_children():
		if String(line.get_meta("law_id", "")) == id:
			return line.get_meta("pick")
	return null


func _press_withdraw() -> void:
	(_at_vote().find_child("SheetWithdraw", true, false) as Button).pressed.emit()
	if _at_vote().visible or not _ns().tabled_bill.is_empty():
		_fail("Withdraw on the bill left it open or at vote: %s" % _ns().tabled_bill)
	if not _main._windows.is_open("legislature"):
		_fail("Withdraw left Parliament")


## Pass 2 BLOCKERS 1+2 on #430: a right click lights a row's verbs and scrolls them in, it never focuses one --
## with the slot held the first live verb is "Force (49.3)", so Enter adopted the law without a vote and Space
## (ui_accept, also the pause key) pressed it.
var _before_keys := {}


func _right_click_with_the_slot_held() -> void:
	_set_queue([])
	var row: Button = null
	for line in _panel()._laws._rows.get_children():
		if String(line.get_meta("law_id", "")) == _ids[4]:
			row = line.get_meta("pick")
	if row == null:
		_fail("no row for %s" % _ids[4])
		return
	_main._clock.paused = false
	_before_keys = {"tabled": String(_ns().tabled_bill.get("law_id", "")), "queue": _ns().bill_queue.size(),
		"proposed": [], "passed": _ns().passed_law_ids.duplicate()}
	_panel().proposed.connect(func(_b, name_of, _r) -> void: _before_keys["proposed"].append(name_of))
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	row.gui_input.emit(event)
	var focus = _main.get_viewport().gui_get_focus_owner()
	if focus != null and _panel().is_ancestor_of(focus):
		_fail("a right click gave the keyboard to '%s'" % (focus as Button).text if focus is Button else str(focus))


func _key(keycode: Key) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = keycode
		key.physical_keycode = keycode
		key.pressed = down
		root.push_input(key, true)


func _check_the_keys_pressed_no_verb() -> void:
	if not (_before_keys["proposed"] as Array).is_empty():
		_fail("Enter or Space after a right click pressed a verb: %s" % [_before_keys["proposed"]])
	if String(_ns().tabled_bill.get("law_id", "")) != String(_before_keys["tabled"]) or _ns().bill_queue.size() != int(_before_keys["queue"]):
		_fail("Enter or Space after a right click changed the slot or the queue: %s / %s" % [_ns().tabled_bill, _ns().bill_queue])
	if _ns().passed_law_ids != _before_keys["passed"]:
		_fail("Enter or Space after a right click enacted a law")
	if not _main._clock.paused:
		_fail("Space after a right click did not pause the game")


func _panel():
	return _main._law_panel


func _ns():
	return _main._state.player()


func _refresh() -> void:
	_panel().mark_dirty()
	_panel()._process(0.0)


## Open ordinary laws, the first one in the slot, the next two queued, a fourth for the sheet.
func _stage() -> void:
	var state = _main._state
	for law in Legislature.available(_ns(), Bills.open(state, _ns(), _main._loader)):
		if not law.constitutional:
			_ids.append(String(law.id))
		if _ids.size() == 5:
			break
	if _ids.size() < 5:
		_fail("stage: only %d open ordinary laws" % _ids.size())
		return
	var law = Legislature.open_law(state, _ns(), _main._loader, _ids[0])
	if not bool(Legislature.propose(state, _main._loader, law).get("tabled", false)):
		_fail("stage: the first law did not table")
	BillQueue.add(state, {"law_id": _ids[1]})
	BillQueue.add(state, {"law_id": _ids[2]})
	_refresh()


## The queue is exactly `ids`, in order; the tab redrawn.
func _set_queue(ids: Array) -> void:
	_ns().bill_queue.clear()
	for id in ids:
		BillQueue.add(_main._state, {"law_id": id})
	_refresh()


## A mouse motion toward `target`, `part` of the way from where the press landed.
func _drag_to(target: Control, part: float) -> void:
	var at: Vector2 = target.get_global_rect().get_center()
	var from: Vector2 = _paper().places[1].get_global_rect().get_center()
	var here := from.lerp(at, part)
	var move := InputEventMouseMotion.new()
	move.position = here
	move.global_position = here
	move.relative = Vector2(here.x - from.x, 0.0)
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(move, true)


func _name_of(id: String) -> String:
	return Strings.law_name(_panel()._find_law(id), id)


func _paper():
	return _panel()._paper


## At rest (no bill, no queue) the paper is on the page all the same (the Bills second pass,
## G3-14): its places empty and its rule printed, so the rule is read before the first bill.
func _check_the_paper_is_absent_at_rest() -> void:
	_refresh()
	if not _paper().visible:
		_fail("the order paper is hidden with nothing in the slot and nothing queued")


func _check_the_paper_reads_the_sim() -> void:
	var places: Array = _paper().places
	if places.size() != 4:
		_fail("the paper has %d places, not the slot and the queue's three" % places.size())
		return
	var want := [_name_of(_ids[0]), _name_of(_ids[1]), _name_of(_ids[2]), ""]
	for i in 4:
		if (places[i] as OrderSlot).place_name() != want[i]:
			_fail("place %d reads '%s', not '%s'" % [i + 1, places[i].place_name(), want[i]])
	# G3 S5 (Design's T3 on #449): only the bill before the Assembly carries its day, as the deadline tag.
	var tabled: Dictionary = _ns().tabled_bill
	var slot_date: String = (places[0]._date as Label).text
	if not tabled.is_empty() and (not places[0]._tag.visible or slot_date != DateText.day_mon(int(tabled["vote_day"]), int(tabled["vote_month"]))):
		_fail("the slot's deadline tag says '%s', not the day the tabled bill divides (%s)" % [slot_date, tabled])
	if places[1]._tag.visible:
		_fail("a queued place carries a date: '%s'" % places[1]._date.text)
	# The dashed place is the first free one and no other.
	var free: Array = places.filter(func(p): return p.is_first_free())
	var first_empty := -1
	for i in places.size():
		if places[i].place_name() == "":
			first_empty = i
			break
	if free.size() != (0 if first_empty < 0 else 1) or (first_empty >= 0 and not places[first_empty].is_first_free()):
		_fail("the dashed place is not the first free one (empty at %d, %d dashed)" % [first_empty, free.size()])
	if (places[1]._title as Label).text.find("2 ·") != 0:
		_fail("the first queued place is not numbered 2: '%s'" % places[1]._title.text)
	if places[3].tooltip_text == "":
		_fail("a free place has no hover saying what it is")
	if places[0].tooltip_text == "":
		_fail("a bill in the slot has no hover (every name explains itself, H1)")


func _check_the_real_drag_reordered() -> void:
	var order := []
	for entry in _ns().bill_queue:
		order.append(String(entry["law_id"]))
	if order != [_ids[2], _ids[1]]:
		_fail("a real drag of the first queued place onto the second left the queue %s, wanted %s" % [order, [_ids[2], _ids[1]]])
	if _paper().places[1].place_name() != _name_of(_ids[2]):
		_fail("the paper did not redraw in the new order: '%s'" % _paper().places[1].place_name())


## A drop on a free place means "to the end"; the data and the rule are the place's own, so the
## drop itself is called (no preview is made outside a drag).
func _check_a_free_place_means_to_the_end() -> void:
	_set_queue([_ids[1], _ids[2]])
	var data := {OrderSlot.DRAG_KEY: 0}
	var free = _paper().places[3]
	if not free._can_drop_data(Vector2.ZERO, data):
		_fail("a free place refuses a dropped bill while the queue has two")
		return
	free._drop_data(Vector2.ZERO, data)
	_panel()._process(0.0)
	if String(_ns().bill_queue[1]["law_id"]) != _ids[1]:
		_fail("a drop on the free place did not send the bill to the end: %s" % [_ns().bill_queue])


func _check_the_slot_takes_no_drop() -> void:
	var slot = _paper().places[0]
	if slot._get_drag_data(Vector2.ZERO) != null:
		_fail("the month's slot can be dragged")
	if slot._can_drop_data(Vector2.ZERO, {OrderSlot.DRAG_KEY: 0}):
		_fail("the month's slot takes a dropped bill (a bill reaches it by the close)")


## The rework pass's C: no plate. A right click on a queued place docks its verbs under the four
## places, a greyed one with its reason in words; it takes no focus (a mouse gesture).
func _check_the_plate_moves_and_takes_out() -> void:
	_set_queue([_ids[1], _ids[2]])
	_paper().places[1].menu_requested.emit(0)
	var items: Array = _block_buttons()
	if items.size() != 3 or not (items[0] as Button).disabled or (items[1] as Button).disabled:
		_fail("the block for the first of two: %s (Move earlier should be down, Move later up)" % [items.map(func(b): return "%s/%s" % [b.text, b.disabled])])
		return
	if not _text_of(_block()).contains(tr("It is already first in the queue.")):
		_fail("the greyed Move earlier does not say why in words: '%s'" % _text_of(_block()))
	var held = _main.get_viewport().gui_get_focus_owner()
	if held != null and _paper().is_ancestor_of(held):
		_fail("the right click gave the keyboard to %s" % held)
	# The keyboard path: on Move later, a press there rebuilds the block and hands the focus back to the same verb.
	items[1].grab_focus()
	if _main.find_child("VerbPlate", true, false) != null:
		_fail("a plate still exists")
	items[1].pressed.emit()
	_panel()._process(0.0)
	if String(_ns().bill_queue[0]["law_id"]) != _ids[2]:
		_fail("Move later did not swap the queue: %s" % [_ns().bill_queue])
	var after = _main.get_viewport().gui_get_focus_owner()
	if _block() == null or not (after is Button) or not _block().is_ancestor_of(after):
		_fail("after Move later the tab's refresh let the keyboard out of the docked verbs (focus on %s)" % after)
	if _paper().picked_index() != 1:
		_fail("the docked verbs did not follow their bill to place %d (picked %d)" % [1, _paper().picked_index()])
	_check_the_keyboard_stays_on_its_verb()
	_check_a_drag_picks_nothing()
	_check_the_pick_follows_its_bill_through_a_close()
	_check_a_lone_bill_says_why_once()
	_set_queue([_ids[2], _ids[1]])
	_paper().places[1].menu_requested.emit(0)
	_block_buttons()[2].pressed.emit()  # Take out of the queue
	_panel()._process(0.0)
	if _ns().bill_queue.size() != 1 or String(_ns().bill_queue[0]["law_id"]) != _ids[1]:
		_fail("Take out did not remove the first place: %s" % [_ns().bill_queue])


## Pass 2 T5: a refresh hands the keyboard back to the verb it was on, not to the block's first live one.
func _check_the_keyboard_stays_on_its_verb() -> void:
	_set_queue([_ids[1], _ids[2], _ids[3]])
	_paper().places[1].menu_requested.emit(0)
	var later: Button = _block_buttons()[1]
	later.grab_focus()
	later.pressed.emit()  # the bill moves to place 2 of 3: Move earlier and Move later both live
	_panel()._process(0.0)
	var after = _main.get_viewport().gui_get_focus_owner()
	if not (after is Button) or (after as Button).text != later.text:
		_fail("after Move later the keyboard landed on '%s', not Move later" % ((after as Button).text if after is Button else str(after)))
	# Pass 1: with the keyboard on a docked verb, a right click on another bill hands it nothing.
	_paper().places[3].menu_requested.emit(2)
	var held = _main.get_viewport().gui_get_focus_owner()
	if held != null and _paper().is_ancestor_of(held):
		_fail("a right click after keyboard use gave the new bill's '%s' the keyboard" % ((held as Button).text if held is Button else str(held)))


## Pass 2 T3: a drag moves a bill, it does not open the verbs (a right click does).
func _check_a_drag_picks_nothing() -> void:
	_paper()._picked = ""
	_set_queue([_ids[1], _ids[2]])
	_paper().places[1].moved.emit(0, 1)
	_panel()._process(0.0)
	if _block() != null:
		_fail("a drag opened the docked verbs without a right click")
	# Mid-pick, a drag of another bill leaves the verbs on the picked one.
	_paper().places[1].menu_requested.emit(0)  # picks the bill now first
	var picked_name := _name_of(String(_ns().bill_queue[0]["law_id"]))
	_paper().places[2].moved.emit(1, 0)
	_panel()._process(0.0)
	if not _text_of(_block()).contains(picked_name):
		_fail("a drag of another bill switched the verbs off %s: '%s'" % [picked_name, _text_of(_block())])


## Pass 2 T4: the pick is the bill, not its place. The month's close promotes the queue; Take out still takes out
## the picked bill.
func _check_the_pick_follows_its_bill_through_a_close() -> void:
	_set_queue([_ids[1], _ids[2], _ids[3]])
	_paper().places[2].menu_requested.emit(1)  # the second queued bill
	_ns().bill_queue.pop_front()  # the close: the first queued bill went to the slot
	_refresh()
	var take_out: Button = null
	for b in _block_buttons():
		if (b as Button).text == tr("Take out of the queue"):
			take_out = b
	if take_out == null:
		_fail("after the close the picked bill's verbs are gone")
		return
	take_out.pressed.emit()
	_panel()._process(0.0)
	var left: Array = _ns().bill_queue.map(func(e): return String(e["law_id"]))
	if left != [_ids[3]]:
		_fail("after the close Take out left %s, wanted only %s (the picked bill %s out)" % [left, _ids[3], _ids[2]])


## Pass 2 T8: a bill alone in the queue has one reason, not "already first ... already last".
func _check_a_lone_bill_says_why_once() -> void:
	_set_queue([_ids[1]])
	_paper().places[1].menu_requested.emit(0)
	var text := _text_of(_block())
	if text.contains(tr("It is already first in the queue.")) and text.contains(tr("It is already last in the queue.")):
		_fail("a lone bill's reasons repeat: '%s'" % text)


## QA T2 on #430: a verb built before the queue changed still moves ITS bill (a close or a take-out between the
## build and the press).
func _check_a_stale_press_moves_the_picked_bill() -> void:
	_set_queue([_ids[1], _ids[2], _ids[3]])
	_paper().places[2].menu_requested.emit(1)  # picks _ids[2]
	var earlier: Button = _block_buttons()[0]
	BillQueue.remove(_main._state, 0)  # no refresh: the block still stands as built
	earlier.pressed.emit()  # the picked bill is first now: nothing to move
	var order: Array = _ns().bill_queue.map(func(e): return String(e["law_id"]))
	if order != [_ids[2], _ids[3]]:
		_fail("a stale Move earlier moved another bill: %s, wanted %s" % [order, [_ids[2], _ids[3]]])
	_refresh()


## QA T5: Move earlier is live from the second place on, Move later is down at the last.
func _check_the_place_bounds() -> void:
	_set_queue([_ids[1], _ids[2], _ids[3]])
	_paper().places[2].menu_requested.emit(1)
	if (_block_buttons()[0] as Button).disabled:
		_fail("Move earlier is down at the second place")
	_paper().places[3].menu_requested.emit(2)
	if not (_block_buttons()[1] as Button).disabled:
		_fail("Move later is live at the last place")


## QA T3: a load (another state) forgets the pick, even when the new game queues the same bill.
func _check_a_load_drops_the_pick() -> void:
	_set_queue([_ids[1], _ids[2]])
	_paper().places[1].menu_requested.emit(0)
	var other = GameState.new_game(_main._loader, "FRA")
	other.year = _main._state.year  # main sets the clock's date on its own state; a bare one starts at month 0
	other.month = _main._state.month
	BillQueue.add(other, {"law_id": _ids[1]})
	_paper().refresh(other, _main._loader, _panel()._find_law)
	if _paper().picked_index() >= 0:
		_fail("a load kept the discarded game's pick")
	_paper().refresh(_main._state, _main._loader, _panel()._find_law)


## QA T1 + T6: lighting scrolls the visible block into view, never a hidden one tagged before it.
var _tall: VBoxContainer
var _tall_scroll: ScrollContainer
var _shown_block: Control


func _stage_a_tall_scroll() -> void:
	_tall_scroll = ScrollContainer.new()
	_tall_scroll.size = Vector2(300, 200)
	_tall_scroll.position = Vector2.ZERO
	root.add_child(_tall_scroll)
	_tall = VBoxContainer.new()
	_tall_scroll.add_child(_tall)
	var hidden := Control.new()
	hidden.custom_minimum_size = Vector2(10, 40)
	hidden.visible = false
	VerbBlock.tag(hidden)
	_tall.add_child(hidden)
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(10, 1000)
	_tall.add_child(pad)
	_shown_block = Control.new()
	_shown_block.custom_minimum_size = Vector2(10, 40)
	VerbBlock.tag(_shown_block)
	_tall.add_child(_shown_block)


func _check_the_tall_scroll() -> void:
	var view := _tall_scroll.get_global_rect().grow(1.0)
	if not view.encloses(_shown_block.get_global_rect()):
		_fail("lighting did not bring the visible block into view (scrolled %d)" % _tall_scroll.scroll_vertical)
	_tall_scroll.queue_free()


## The paper's docked verb block, null while no place is picked.
func _block():
	for node in _paper().find_children("*", "", true, false):
		if node.has_meta("verb_block") and (node as Control).is_visible_in_tree():
			return node
	return null


func _block_buttons() -> Array:
	var block = _block()
	return [] if block == null else block.find_children("*", "Button", true, false)


func _text_of(node) -> String:
	var out := ""
	if node != null:
		for label in node.find_children("*", "Label", true, false):
			out += (label as Label).text + " "
	return out


## The detail's button called `name` (a node name tests find them by).
func _sheet_button(button_name: String) -> Button:
	return _panel()._laws._detail.find_child(button_name, true, false) as Button


func _select(id: String) -> void:
	_panel()._laws.select(id)


func _check_the_sheet_offers_queue_and_the_go_finds_it() -> void:
	_select(_ids[3])
	var propose: Button = _sheet_button("Propose")
	if propose != null and propose.visible:
		_fail("the slot is held and a down Propose still stands beside the queue's one verb")
	var queue: Button = _sheet_button("Queue")
	if queue == null or queue.disabled:
		_fail("a held slot with room: the sheet offers no enabled Queue")
		return
	if not queue.text.begins_with("Propose for "):
		_fail("Queue does not name the month: '%s'" % queue.text)
	var go := ActsOn.find(_panel(), _ids[3])
	if go == null:
		_fail("the briefing's Go finds no enabled control tagged with the law (a dead end)")


## QA's M2 on #352: with the slot empty, the right click's Propose is a press that divides that law
## (run_proposal), not a request for the briefing popup -- and no test pressed it.
func _check_the_plates_propose_divides() -> void:
	var law_row: Button = _panel()._laws._rows.get_children()[0].get_meta("pick")
	var law_name := law_row.text
	var proposed := []
	var briefed := []
	_panel().proposed.connect(func(_before, name_of, _result) -> void: proposed.append(name_of), CONNECT_ONE_SHOT)
	_panel().brief_requested.connect(func(law) -> void: briefed.append(law.id), CONNECT_ONE_SHOT)
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	law_row.gui_input.emit(event)
	# The rework pass's C: the right click lit the sheet's verbs; its Propose divides the row's law.
	var press: Array = _panel()._laws._detail.find_children("Propose", "Button", true, false)
	if press.is_empty() or press[0].disabled or not press[0].is_visible_in_tree():
		_fail("with the slot empty the right click does not light a live Propose")
		return
	press[0].pressed.emit()
	if proposed != [law_name]:
		_fail("the lit Propose divided %s, not the row's law '%s'" % [proposed, law_name])
	if not briefed.is_empty():
		_fail("the lit Propose asked for the briefing popup")
	# The staging below starts from an empty slot.
	_ns().tabled_bill = {}
	_ns().last_law_result = {}


func _check_the_right_click_is_the_same_table() -> void:
	_main.get_viewport().gui_release_focus()  # the keyboard steps above left a verb focused
	var line: Node = _panel()._laws._rows.get_children()[0]
	var row: Button = line.get_meta("pick")
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	row.gui_input.emit(event)
	# The rework pass's C: the row is selected and its sheet's verb block lit (on screen, no focus).
	if _panel()._laws.selected_id() != String(line.get_meta("law_id")):
		_fail("a right click did not select the row's law (selected %s)" % _panel()._laws.selected_id())
	var focus = _main.get_viewport().gui_get_focus_owner()
	var block = null
	for node in _panel()._laws._detail.find_children("*", "", true, false):
		if node.has_meta("verb_block"):
			block = node
	if block == null or not (block as Control).is_visible_in_tree():
		_fail("a right click on a law's row did not light the sheet's verbs")
	if focus != null and _panel().is_ancestor_of(focus):
		_fail("a right click on a law's row gave the keyboard to %s" % focus)

func _check_a_real_press_queued_it() -> void:
	var ids: Array = _ns().bill_queue.map(func(e): return String(e["law_id"]))
	if not ids.has(_ids[3]):
		_fail("a real press on Queue did not queue the law: the queue is %s" % [ids])
	elif float(_ns().bill_queue[ids.find(_ids[3])].get("scale", 0.0)) != 1.0:
		_fail("the queued entry has no size grade: %s" % [_ns().bill_queue])


func _check_a_full_queue_shows_queue_down_with_its_reason() -> void:
	if _ns().bill_queue.size() != BillQueue.SIZE:
		_fail("stage: the queue holds %d, not %d" % [_ns().bill_queue.size(), BillQueue.SIZE])
		return
	_select(_ids[4])
	var queue: Button = _sheet_button("Queue")
	if queue == null or not queue.disabled or queue.tooltip_text == "":
		_fail("a full queue: Queue is not shown down with its reason")
	elif queue.text.begins_with("Propose for "):
		_fail("a full queue names a month it has no place for: '%s'" % queue.text)


func _check_a_queued_law_shows_take_out() -> void:
	_select(_ids[1])
	var out: Button = _sheet_button("TakeOut")
	if out == null or out.disabled:
		_fail("a queued law's sheet has no Take out")
		return
	out.pressed.emit()
	_panel()._process(0.0)
	if BillVerbs.queued_at(_ns(), _ids[1]) >= 0:
		_fail("Take out left the law in the queue")
	var places: Array = _paper().places
	if (places[3] as OrderSlot).place_name() != "" and _ns().bill_queue.size() < BillQueue.SIZE:
		_fail("the paper still shows a bill in the free place after a take out")


## QA's gap on #344: the plate's Take out is the PLACE'S own index, not the head: with three queued,
## the middle one goes and the other two keep their order.
func _check_take_out_on_a_later_place() -> void:
	_set_queue([_ids[1], _ids[2], _ids[3]])
	_paper().places[2].menu_requested.emit(1)
	_block_buttons()[2].pressed.emit()  # Take out of the queue
	_panel()._process(0.0)
	var order := []
	for entry in _ns().bill_queue:
		order.append(String(entry["law_id"]))
	if order != [_ids[1], _ids[3]]:
		_fail("Take out on the middle place left the queue %s, wanted %s" % [order, [_ids[1], _ids[3]]])


## QA's gap on #344: a law queued at another size is tabled at that size when it reaches the
## slot, so the entry carries the sheet's grade (propose() reads `scale`).
func _check_a_graded_law_queues_at_its_grade() -> void:
	_set_queue([_ids[1]])
	var law = _panel()._find_law(_ids[4])
	law.magnitude = {"value": 40.0, "reference": 40.0, "unit": "lycees"}
	_panel()._laws.grades[_ids[4]] = 3.0
	_select(_ids[4])
	var queue: Button = _sheet_button("Queue")
	if queue == null or queue.disabled:
		_fail("a graded law has no enabled Queue to press")
		return
	queue.pressed.emit()
	_panel()._process(0.0)
	var entry: Dictionary = _ns().bill_queue[_ns().bill_queue.size() - 1]
	if String(entry["law_id"]) != _ids[4] or not is_equal_approx(float(entry.get("scale", 0.0)), 3.0):
		_fail("a law queued at grade 3 carries %s, not scale 3" % [entry])


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("PASS tests/test_order_paper.gd")
		quit(0)
		return
	for failure in _failures:
		printerr("FAIL: " + failure)
	quit(1)
