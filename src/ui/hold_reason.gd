extends RefCounted

## Why the clock is held, said where the clock is -- V5.1-d1b3, the parent's call
## on QA's "the clock paused with no cause I saw": since d1a the inbox can already
## be up over a tab, so a hold that slides it in moves nothing on screen. Every
## hold names its cause on the clock cluster and brings the card it is about to the
## top of the inbox (Inbox.raise_card), whether the inbox moved or not.
##
## Read off the clock's owner (clock_holds.gd) rather than handed in by each caller, so
## the arrival, the lapse guard, an interrupt and the term-start programme all say
## it through one door.

const Events = preload("res://src/sim/events.gd")
const Strings = preload("res://src/ui/strings.gd")
const AudienceDriver = preload("res://src/ui/audience_driver.gd")
const PhoneDriver = preload("res://src/ui/phone_driver.gd")
const Units = preload("res://src/sim/units.gd")
const MonthStop = preload("res://src/ui/month_stop.gd")
const Audiences = preload("res://src/sim/audiences.gd")
const Words = preload("res://src/ui/lever_words.gd")


## Who stopped the clock and what starts it, for the clock cluster (docs/design/clock-states.md,
## the author's pick A, 2026-12-06): {who, head, cause, link}. `who` is "" while the clock runs, "you"
## (the player's pause), "game" (a decision, the programme, a scene it raised) or "screen" (a modal the
## player opened, which gives back). `head` is the first line and `cause` the way out; `link` is
## what the cause opens when clicked -- {"card": id} or {"programme": true} -- empty for a scene the
## player is already in. A cause with a name in it also carries `fmt` and `subject`, so the cluster
## can trim the name to its column. A pure read: `announce` raises the card it names.
static func line(main) -> Dictionary:
	var ns = main._state.player() if main._state != null else null
	if ns == null or not main._clock.paused:
		return _said("")
	var screen := _screen(main)
	if not screen.is_empty():
		return _said("screen", screen)
	# A state visit's scene is modal and holds the clock while it runs (#70).
	if main._windows.is_open("summit") and not String(main._summit_panel.visiting).is_empty():
		return _said("game", Strings.t("Close the state visit, then Space"))
	# V5.2b: an audience is modal too.
	var audience = AudienceDriver.scene_of(main)
	if audience != null and main._windows.is_open("audience") and not String(audience.visiting).is_empty():
		return _said("game", Strings.t("Close the audience, then Space"))
	if PhoneDriver.calling(main) != "":
		return _said("game", Strings.t("End the call, then Space"))
	if main._holds.holds("election"):
		return _said("game", Strings.t("Close the result, then Space"))
	var held := ""
	# Only while the game holds for a decision: a clock the player paused has no line.
	var deciding: bool = main._holds.holds("decision")
	if deciding and Events.interrupt_pending(ns):
		var ev = Events.pending_event(ns, main._loader)
		held = String(ev.id) if ev != null else ""
	# 0.5.5: the month's stop on a request, in its card's own words; before the unseen events, so an
	# older one the player played past does not take its name (an interrupt still does).
	var asked := MonthStop.held_request(main) if deciding and held.is_empty() else ""
	if not asked.is_empty():
		var row: Dictionary = Audiences.request(ns, asked)
		var fmt := Strings.t("Answer %s by %s, then Space") % ["%s", Words.when_long(Audiences.answer_by(row))]
		var person: String = main._loader.person_name(String(row["person_id"]))
		var card: String = AudienceDriver.lane_of(main).card_of(asked)
		var said := _said("game", fmt % person, {"card": card} if not card.is_empty() else {})
		said["fmt"] = fmt
		said["subject"] = person
		return said
	var carded := MonthStop.held_card(main) if deciding and held.is_empty() else []
	if not carded.is_empty():
		return _carded(main, String(carded[0]), String(carded[1]))
	if deciding and held.is_empty():
		# The unseen event that HOLDS (true): a quiet one on the desk is unseen too,
		# and is not why the clock stopped (QA on #73).
		# This turn's stop names its own card, not an older one still unseen.
		for event_id in main._unseen_events:
			if bool(main._unseen_events[event_id]) and (held.is_empty()
					or bool(main._month_stopped.get(MonthStop.key_event(String(event_id)), false))):
				held = String(event_id)
	if not held.is_empty():
		var card := ""
		for card_id in main._event_cards:
			if String(main._event_cards[card_id]) == held:
				card = String(card_id)
		var ev = Events.event_by_id(main._loader, held)
		if ev != null:
			var fmt := Strings.t("Answer “%s”, then Space")
			var said := _said("game", fmt % Strings.row_name("events", ev), {"card": card} if not card.is_empty() else {})
			# The cluster trims the name, never the ", then Space" after it (Diane's gate on #524).
			said["fmt"] = fmt
			said["subject"] = Strings.row_name("events", ev)
			return said
	if main._holds.holds("programme"):
		return _said("game", Strings.t("Choose the term’s programme, then Space"), {"programme": true})
	# A hold with no cause the player can answer (a decision gone from the desk) is still the game's.
	return _said("game" if main._holds.has_any() else "you")


## 0.5.5: the month's stop on a warning, an ask or a division (month_stop.gd), named as its card is.
## A warning asks for a look, not an answer.
static func _carded(main, key: String, card: String) -> Dictionary:
	var fmt := Strings.t("Answer “%s”, then Space")
	var title := Strings.t("Overrun ask")
	match key.get_slice(":", 0):
		"council":
			title = Strings.t("Your vote decides")
		"sector":
			fmt = Strings.t("Look at “%s”, then Space")
			title = Strings.t("Sectors slipping")
		"unit":
			fmt = Strings.t("Look at “%s”, then Space")
			title = Strings.row_name("units", Units.row(main._loader, key.get_slice(":", 1).get_slice("|", 0)))
	var said := _said("game", fmt % title, {"card": card})
	said["fmt"] = fmt
	said["subject"] = title
	return said


## Where a hold starts: the card it is about to the top of the inbox (pulsed, whether or not the inbox moved),
## then the line. Every other read is `line`, which moves nothing.
static func announce(main) -> Dictionary:
	var said := line(main)
	var link: Dictionary = said["link"]
	if link.has("card"):
		main._hud.inbox.raise_card(String(link["card"]))
	elif link.has("programme"):
		main._hud.inbox.raise_card(main._programme_card_id)
	return said


## The cluster re-reads the line itself on every plain refresh, and its link goes to `follow`.
static func wire(main) -> void:
	main._hud.clock_cluster.source = func() -> Dictionary: return line(main)
	main._hud.clock_cluster.cause_pressed.connect(follow.bind(main))


## The cause alone, "" unless the game holds the clock: what the tests and the lines under
## a clock that runs past its hold read.
static func show(main) -> String:
	var said := line(main)
	return String(said["cause"]) if said["who"] == "game" else ""


## What a click on the cause does: the decision's card to the top of the inbox (sliding it in
## when it is away), the programme's offer on the Folder.
static func follow(link: Dictionary, main) -> void:
	if link.has("card"):
		main._hud.inbox.slide_in()
		main._hud.inbox.raise_card(String(link["card"]))
	elif link.has("programme"):
		preload("res://src/ui/programme_file.gd").open(main)


## The system screen the player has up, as the sentence the clock says; "" when none.
static func _screen(main) -> String:
	if main._pause_menu != null and main._pause_menu.visible:
		return Strings.t("Paused while the pause menu is open")
	if main._save_load_panel != null and main._save_load_panel.visible:
		return Strings.t("Paused while Save / Load is open")
	if main._settings_panel != null and main._settings_panel.visible:
		return Strings.t("Paused while Settings is open")
	if main._holds.holds("finance"):
		return Strings.t("Paused while the finance bill is open")
	return ""


## The player's own pause, for a clock nobody gave a reason for (clock_cluster.gd).
static func said_by_you() -> Dictionary:
	return _said("you")


static func _said(who: String, text := "", link := {}) -> Dictionary:
	match who:
		"you":
			return {"who": who, "head": Strings.t("Paused by you"), "cause": Strings.t("Space to resume"), "link": {}}
		"game":
			return {"who": who, "head": Strings.t("Paused by the game"), "cause": text, "link": link}
		"screen":
			return {"who": who, "head": text, "cause": "", "link": {}}
	return {"who": "", "head": "", "cause": "", "link": {}}
