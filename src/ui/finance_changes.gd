extends VBoxContainer

## The draft's changes on the bill's rail (finance_foot.gd): each with who it is for or who pays it, its money a year and
## its remove mark. In the fixed sheet (`flat`) a change shows its rate's move, its money as the figure alone (the head
## says the unit), and who it touches is its hover. Rebuilt when the rows change, its figures written on every refresh.

## A change's remove mark: (channel, key) as FinanceDraft.drop takes them.
signal drop_pressed(channel: String, key: String)

const FinanceRows = preload("res://src/ui/finance_rows.gd")
const FinanceList = preload("res://src/ui/finance_list.gd")
const FinanceWho = preload("res://src/ui/finance_who.gd")
const EffectsStrip = preload("res://src/ui/effects_strip.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")
const Strings = preload("res://src/ui/strings.gd")

## The fixed sheet's wider gaps (finance_fixed.gd), set when it is fitted.
var airy := false
var count := Label.new()
var groups := VBoxContainer.new()
## The index of the change a remove mark took out, -1 for none: the focus goes to the mark now in its place.
var dropped_at := -1
var _side: Label
## Who each change is for or who pays it (finance_who.gd keeps a line's blocs for the day).
var _who := FinanceWho.new()
var _built := []


func _init() -> void:
	var head := HBoxContainer.new()
	add_child(head)
	count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(count)
	_side = PanelKit.plain_line(head, "", PanelKit.Tone.DIM)
	_side.autowrap_mode = TextServer.AUTOWRAP_OFF
	groups.add_theme_constant_override("separation", 2)
	add_child(groups)


## `verb` is where the keyboard goes when the last mark is gone.
func refresh(state, loader, draft, price, flat: bool, verb: Control) -> void:
	var ns = state.player()
	var rows: Array = draft.rows()
	var shape := [rows.map(func(row) -> String: return FinanceRows.row_id(String(row["channel"]), String(row["key"]))), UiTheme.text_scale(), flat, Strings.language(), airy]
	if shape != _built:
		_built = shape
		groups.add_theme_constant_override("separation", (12 if airy else 8) if flat else 2)
		add_theme_constant_override("separation", 14 if flat and airy else 4)
		for child in groups.get_children():
			groups.remove_child(child)
			child.queue_free()
		for row in rows:
			_change(state, loader, row, flat)
	count.theme_type_variation = UiTheme.CAPTION if flat else UiTheme.MICRO
	if flat:
		count.text = Strings.tn("Your change", "Your %d changes", rows.size()).replace("%d", str(rows.size()))
	else:
		count.text = (Strings.tn("%d change", "%d changes", rows.size()) % rows.size()).to_upper()
	_side.text = Strings.t("on the balance, bn €") if flat else ""
	var widest := 0.0
	for i in rows.size():
		var line := groups.get_child(i)
		# A row's money is kept by the price while the books hold (FinancePrice.row_balance_bn).
		var money: Label = line.find_child("Money_*", true, false)
		var bn: float = price.row_balance_bn(rows[i])
		money.text = EffectsStrip.sum_text(bn)
		if flat:
			# A sum too small for the head's billions keeps its own unit.
			var bare := FinanceList.signed(bn)
			money.text = bare if bare != "" else money.text.replace("-", "\u2212")
			(line.get_child(1) as Label).text = FinanceRows.change_figures(ns, rows[i]).replace(Strings.t("% of GDP"), Strings.t("%s%%") % "")
			widest = maxf(widest, (line.get_child(0) as Control).get_combined_minimum_size().x)
	for line in groups.get_children() if flat else []:
		(line.get_child(0) as Control).custom_minimum_size.x = widest
	if dropped_at >= 0:
		var left := _marks()
		var next: Control = left[mini(dropped_at, left.size() - 1)] if not left.is_empty() else verb
		dropped_at = -1
		next.grab_focus()


## The remove marks on screen, in reading order.
func _marks() -> Array:
	return groups.find_children("*", "BaseButton", true, false).filter(func(b) -> bool: return b.has_meta("drop"))  # i18n: ok a class name


func _change(state, loader, row: Dictionary, flat: bool) -> void:
	var channel := String(row["channel"])
	var key := String(row["key"])
	var id := FinanceRows.row_id(channel, key)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 20 if flat else 8)
	line.set_meta("rail", "change")
	line.set_meta("id", id)
	groups.add_child(line)
	var name := PanelKit.plain_line(line, FinanceRows.change_label(state.player(), row), PanelKit.Tone.PLAIN)
	name.autowrap_mode = TextServer.AUTOWRAP_OFF
	name.custom_minimum_size.x = 0.0 if flat else 110.0 * UiTheme.text_scale()
	var who := PanelKit.plain_line(line, _who.say(state, loader, row), PanelKit.Tone.DIM)
	who.autowrap_mode = TextServer.AUTOWRAP_WORD  # a second line, never a name cut mid-word
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.tooltip_text = _who.say(state, loader, row, true)
	who.mouse_filter = Control.MOUSE_FILTER_PASS
	var money := Label.new()
	money.name = "Money_" + id.replace(":", "_")  # i18n: ok a node name, found by tests
	money.theme_type_variation = ControlStyle.STRONG  # a price is neutral with its sign (gate T4 on #443)
	money.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	money.custom_minimum_size.x = 76.0 * UiTheme.text_scale()
	line.add_child(money)
	# A LinkButton: no stylebox padding, so it fits the row; its focus box still draws (Godot 4.7 LinkButton: theme style `focus`).
	var drop := LinkButton.new()
	drop.underline = LinkButton.UNDERLINE_MODE_NEVER
	drop.focus_mode = Control.FOCUS_ALL  # reachable by the keyboard, and where the focus goes after a remove
	drop.text = "×"  # i18n: ok a glyph, its tooltip says it
	drop.tooltip_text = Strings.t("Take this change out of the draft")
	drop.custom_minimum_size = Vector2(22.0 * UiTheme.text_scale(), 0.0)
	drop.set_meta("drop", id)
	drop.pressed.connect(func() -> void:
		dropped_at = _marks().find(drop)
		drop_pressed.emit(channel, key))
	line.add_child(drop)
