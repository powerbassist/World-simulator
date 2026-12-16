extends RefCounted

## What the Finances page's fixed sheet (finance_fixed.gd) shows for the row picked in the list: a lever's editor, a part
## no rate sets and what it is made of, a row at vote, or the taxes not in force.

const FinanceList = preload("res://src/ui/finance_list.gd")
const FinanceRows = preload("res://src/ui/finance_rows.gd")
const FinanceDraft = preload("res://src/ui/finance_draft.gd")
const FinanceOfWhich = preload("res://src/ui/finance_of_which.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const Strings = preload("res://src/ui/strings.gd")


## What the sheet opens with: the tax on incomes that brings most, else the largest tax, else the first line. A sheet
## with nothing picked would not show what a row does.
static func first(book: Dictionary) -> String:
	var best := ""
	var most := -1.0
	for group in book["groups"]:
		for kind in group["kinds"]:
			var weight := float(kind["yield_bn"]) + (1e6 if String(group["id"]) == "income" else 0.0)
			if weight > most:
				most = weight
				best = FinanceRows.row_id(FinanceDraft.TAX, String(kind["id"]))
	return best if best != "" else FinanceRows.row_id(FinanceDraft.SPENDING, String(book["lines"][0]["key"]))


## `editor` (channel, key) and `new_taxes` () build the page's own controls.
static func show(fixed, ns, book: Dictionary, ctx: Dictionary, editor: Callable, new_taxes: Callable) -> void:
	fixed.clear()
	var id := String(ctx["open"])
	if not fixed.on() or id == "":
		return
	if id == FinanceList.NEW_TAX:
		fixed.show_picked("", Color.WHITE, Strings.t("New tax"), new_taxes.call())
		return
	var spec: Dictionary = (ctx["rows"] as Dictionary).get(id, {}).get("spec", {})
	if spec.is_empty():
		return
	var channel := String(spec["channel"])
	var key := String(spec["key"])
	var glyph := key
	var content: Control
	if channel == "":
		glyph = id.get_slice(":", 1)
		content = unset(id, book)
	elif (ctx["tabled"] as Dictionary).has(id):
		content = VBoxContainer.new()
		PanelKit.plain_line(content, Strings.t("At vote: withdraw the bill to change it."), PanelKit.Tone.DIM)
	else:
		content = editor.call(channel, key)
	if channel == FinanceDraft.TAX:
		glyph = String(ns.tax_library[key]["group"])
	fixed.show_picked(glyph, spec["hue"], String(spec["name"]), content)  # i18n: row-ok already shown through Strings or Labels


## A part no rate sets: why, and what it is made of.
static func unset(id: String, book: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.name = "Unset"  # i18n: ok a node name, found by tests
	PanelKit.plain_line(box, FinanceList.unset_why(id), PanelKit.Tone.PLAIN)
	if id != FinanceList.DEBT_SERVICE:
		FinanceOfWhich.build(box, book["of_which"]["spending" if id == FinanceList.OTHER_SPENDING else "revenue"])
	return box
