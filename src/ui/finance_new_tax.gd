extends VBoxContainer

## The taxes not in force, by family: what "+ New tax" opens, in the sheet (or under the revenue's head where the sheet
## does not fit). Each with its paragraph, what its first step would bring, and the verb that puts it in the draft.

const FinanceLook = preload("res://src/ui/finance_look.gd")
const FinanceRows = preload("res://src/ui/finance_rows.gd")
const FinanceDraft = preload("res://src/ui/finance_draft.gd")
const FinanceAutumn = preload("res://src/ui/finance_autumn.gd")
const FinanceUnits = preload("res://src/ui/finance_units.gd")
const FinanceBill = preload("res://src/sim/finance_bill.gd")
const TaxLibrary = preload("res://src/core/tax_library.gd")
const LedgerBox = preload("res://src/ui/ledger_box.gd")
const EffectsStrip = preload("res://src/ui/effects_strip.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")
const Strings = preload("res://src/ui/strings.gd")


func setup(ns, groups: Array, draft, tabled: Dictionary, price, on_create: Callable) -> void:
	name = "NewTaxes"  # i18n: ok a node name, found by tests
	add_theme_constant_override("separation", 10)
	for group in groups:
		var gid := String(group["id"])
		var open: Array = (group["not_in_force"] as Array).filter(func(kind) -> bool: return not draft.is_created(String(kind)) and not tabled.has(FinanceRows.row_id(FinanceDraft.TAX, String(kind))))
		if open.is_empty():
			continue
		if get_child_count() > 0:
			add_child(FinanceLook.rule())
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 8)
		add_child(head)
		head.add_child(FinanceLook.glyph(gid, FinanceLook.hue(gid), 17.0 * UiTheme.text_scale()))
		PanelKit.plain_line(head, FinanceRows.group_name(gid), PanelKit.Tone.DIM).autowrap_mode = TextServer.AUTOWRAP_OFF
		for kind in open:
			_kind(ns, String(kind), price, on_create)


func _kind(ns, kind: String, price, on_create: Callable) -> void:
	var tax: Dictionary = ns.tax_library[kind]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	var name_line := PanelKit.plain_line(row, Strings.row_name("taxes", tax), PanelKit.Tone.PLAIN)
	name_line.theme_type_variation = ControlStyle.STRONG
	name_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var rate := FinanceAutumn.default_rate(ns, kind)
	var brings := PanelKit.plain_line(row, Strings.t("%s a year at %s") % [EffectsStrip.sum_text(price.bill_balance_bn({FinanceBill.CREATE: {kind: rate}})),
		FinanceUnits.rate(LedgerBox.text(rate, TaxLibrary.step_decimals(ns, kind)), String(tax["unit"]))], PanelKit.Tone.DIM)
	brings.name = "Brings_" + kind  # i18n: ok a node name, found by tests
	brings.autowrap_mode = TextServer.AUTOWRAP_OFF
	brings.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var put := PanelKit.sized(Button.new())
	put.name = "PutInForce_" + kind  # i18n: ok a node name, found by tests
	put.text = Strings.t("Put in force")
	put.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	put.pressed.connect(on_create.bind(kind))
	row.add_child(put)
	PanelKit.plain_line(self, Strings.row_about("taxes", kind, tax), PanelKit.Tone.DIM)
