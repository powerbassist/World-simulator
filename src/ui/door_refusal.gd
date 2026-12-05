extends RefCounted

## Why a door into the finance bill is shut, said beside the greyed press in body type (blind play 2026-12-05, #8 and
## #9: "Build here" did nothing and was not greyed, "Start the fund" said why in small text). The words are the gate's
## own (FinanceBill.refusal), never its rule restated; a slot another bill holds adds the way out.

const BillVerbs = preload("res://src/ui/bill_verbs.gd")
const Bills = preload("res://src/sim/bills.gd")
const Legislature = preload("res://src/sim/legislature.gd")
const ProposalNote = preload("res://src/ui/proposal_note.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const ResultTone = preload("res://src/ui/result_tone.gd")
const Strings = preload("res://src/ui/strings.gd")


## `why` is a refusal of FinanceBill.refusal() or table(); "" for none.
static func text(state, loader, why: Dictionary) -> String:
	if why.is_empty():
		return ""
	# The register's own reason when it gave one (UnitBuild.refusal).
	if String(why.get("reason", "")) != "":
		return Strings.t(String(why["reason"]))  # i18n: row-ok the sim's reason, its English the msgid
	var ns = state.player()
	if not bool(why.get("already_tabled", false)):
		return ProposalNote.body(why, loader.parties.get(ns.id, []))
	# A composed law lives on the nation, not the loader: the lookup finds it there.
	var held := BillVerbs.tabled_reason(ns, loader, func(id: String):
		var law = Legislature.open_law(state, ns, loader, id)
		return law if law != null else Bills.by_id(loader, id))
	return "%s %s" % [held, Strings.t("Leave a month free of laws to table the finance bill.")]


## The line under the press: body type in the "not possible" tone, hidden when there is nothing to say.
static func line(parent: Control, said: String) -> Label:
	var label := PanelKit.plain_line(parent, said, PanelKit.Tone.PLAIN)
	ResultTone.tint(label, ResultTone.BLOCKED)
	label.visible = said != ""
	return label
