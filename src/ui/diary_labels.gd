extends RefCounted

## The Diary's labels, out of calendar_panel.gd at the month page (its size ratchet), and
## which of the calendar's rows it names at all.

const K = preload("res://src/sim/calendar_constants.gd")
const Calendar = preload("res://src/sim/calendar.gd")
const LawGate = preload("res://src/sim/law_gate.gd")
const Bills = preload("res://src/sim/bills.gd")
const Law = preload("res://src/core/law.gd")
const Strings = preload("res://src/ui/strings.gd")

## A fixed date's word in a grid cell (the long name rides on the hover).
const FIXED_SHORT := {
	K.FIXED_ELECTION: "Election",  # i18n: msgid
	K.FIXED_EP_ELECTION: "EU election",  # i18n: msgid
	K.FIXED_EXECUTIVE: "Presidential",  # i18n: msgid
	K.FIXED_HEAD_OF_STATE: "Term ends",  # i18n: msgid
	K.FIXED_COUNCIL_PROPOSAL: "Council",  # i18n: msgid
	K.FIXED_COUNCIL_VOTE: "Council vote",  # i18n: msgid
	K.FIXED_COUNCIL_RATIFICATION: "Ratify by",  # i18n: msgid
	K.FIXED_DISSOLUTION: "Dissolution",  # i18n: msgid
	K.FIXED_COOLDOWN: "Available",  # i18n: msgid
	K.FIXED_PROJECT: "Opens",  # i18n: msgid
	K.FIXED_REFERENDUM: "Referendum",  # i18n: msgid
	K.FIXED_EVENT: "Deadline",  # i18n: msgid
}
const BOOKING_SHORT := {K.KIND_LAW: "Bill", K.KIND_ADDRESS: "Address", K.KIND_RESHUFFLE: "Reshuffle"}  # i18n: msgid


## The word a grid cell shows for a register row or a fixed date: the person's surname for an
## audience, the host nation for a visit, else the kind's short word.
static func short(row: Dictionary, loader) -> String:
	var kind := String(row.get("kind", ""))
	if not row.has("status"):
		return Strings.t(String(FIXED_SHORT.get(kind, kind)))
	if kind == K.KIND_AUDIENCE:
		var name := String(loader.person_name(String(row.get("target_id", ""))))
		return name.get_slice(" ", name.get_slice_count(" ") - 1)
	if kind == K.KIND_DIPLOMATIC:
		var id := String(row.get("target_id", ""))
		return loader.nation_name(id)
	return Strings.t(String(BOOKING_SHORT.get(kind, kind)))


## `rows` less a law's "Available again" where the wait is not what shuts it: a passage
## writes a wait even on a law that stays shut after it (#498), and its Parliament row
## names that rule. A diplomatic wait's ref names no law, so its row stays.
static func announced(rows: Array, state, loader) -> Array:
	return rows.filter(func(row: Dictionary) -> bool:
		if String(row.get("kind", "")) != K.FIXED_COOLDOWN:
			return true
		var law = law_of(loader, state.player(), String(row.get("ref", "")))
		return law == null or LawGate.shut(state.player(), law) == LawGate.COOLDOWN)


## The law behind a diary row: the book's, else a drafted one from the register.
static func law_of(loader, ns, id: String):
	var law = Bills.by_id(loader, id)
	if law == null:
		for composed in Law.composed_register(ns):
			if String(composed.id) == id:
				return composed
	return law


## Calendar.later() cut to `cap` after the filter, so a dropped row leaves no hole.
static func later(state, loader, cap: int) -> Array:
	var spare: int = state.player().law_cooldown_months.size()
	return announced(Calendar.later(state, K.BOOKING_HORIZON_MONTHS, cap + spare), state, loader).slice(0, cap)


## What each fixed-date kind is called on screen. Presentation, so it lives here
## rather than in calendar_constants.gd — src/sim/ names the kind, the panel says
## it in English.
const FIXED_LABEL := {
	K.FIXED_ELECTION: "Legislative election",  # i18n: msgid
	K.FIXED_EP_ELECTION: "European election",  # i18n: msgid
	K.FIXED_EXECUTIVE: "Presidential election",  # i18n: msgid
	K.FIXED_HEAD_OF_STATE: "Head of state's term ends",  # i18n: msgid
	K.FIXED_COUNCIL_PROPOSAL: "Council proposes",  # i18n: msgid
	K.FIXED_COUNCIL_VOTE: "Council votes",  # i18n: msgid
	K.FIXED_COUNCIL_RATIFICATION: "Ratification deadline",  # i18n: msgid
	K.FIXED_DISSOLUTION: "Dissolution available again",  # i18n: msgid
	K.FIXED_COOLDOWN: "Available again",  # i18n: msgid
	K.FIXED_PROJECT: "Opens",  # i18n: msgid
	K.FIXED_REFERENDUM: "Referendum",  # i18n: msgid
	K.FIXED_EVENT: "Deadline",  # i18n: msgid -- one word on the Diary (RF6)
}

const KIND_LABEL := {
	K.KIND_DIPLOMATIC: "Diplomatic act",  # i18n: msgid
	K.KIND_LAW: "Propose a law",  # i18n: msgid
	K.KIND_RESHUFFLE: "Reshuffle a portfolio",  # i18n: msgid
}
