extends RefCounted

## The Finances page's wiring -- V5.3 screen 4, direction A. Static over main, as the other drivers are: it
## registers the page as the first tab of the Finances domain (domains.gd) and opens the bill before the Assembly from
## both its doors: the page's "Open the bill" and Parliament's order paper. The window manager's own sweep rebinds the
## page on a load, like every registered panel.

const FinancesPanel = preload("res://src/ui/finances_panel.gd")
const FinanceAtVote = preload("res://src/ui/finance_at_vote.gd")
const FinanceBillLaw = preload("res://src/sim/finance_bill_law.gd")
const FinancePrice = preload("res://src/ui/finance_price.gd")
const FinanceSheet = preload("res://src/ui/finance_sheet.gd")
const ScreenStack = preload("res://src/ui/screen_stack.gd")
const HoldReason = preload("res://src/ui/hold_reason.gd")
const Strings = preload("res://src/ui/strings.gd")


static func register(main) -> void:
	var panel := FinancesPanel.new()
	main._windows.register("finances", Strings.t("Books"), panel, KEY_B, main.ICONS + "payments.svg")
	panel.setup(main._state, main._loader)
	if not main._economy_panel.share(panel):  # Economy reads "your bill" off this page's one draft and forecast
		push_error("Economy did not take the Finances forecast")
	# G3 S4: the bill's rail stays beside every Finances tab (Books, Public works, Register, Building).
	main._windows.set_aside("finances", panel.rail())
	# R1: the folded line's chevron puts the inbox away; the window manager then opens the rail beside the page.
	panel.rail().unfold_pressed.connect(main._hud.inbox.slide_out)
	var sheet: FinanceSheet = panel.sheet()
	panel.remove_child(sheet)
	_stage(main, sheet, panel.close_sheet)
	var at_vote := FinanceSheet.new()
	_stage(main, at_vote, at_vote.hide)
	at_vote.name = "SheetAtVote"  # i18n: ok a node name, found by tests
	at_vote.close_pressed.connect(at_vote.hide)
	at_vote.withdraw_pressed.connect(func() -> void:
		at_vote.hide()  # the stack gives the keyboard back to what held it under the document
		panel.rail().withdraw_pressed.emit()  # the page's one withdrawal: its card, its baseline
		_keep_the_keyboard(main, panel))
	var open_bill := _open_at_vote.bind(main, at_vote)
	main._law_panel.finance_bill_opened.connect(open_bill)
	# A queued bill has no vote yet: its door stays the order paper.
	panel.go_requested.connect(func(id: String) -> void:
		if id == "legislature" and FinanceBillLaw.tabled(main._state.player()) != null:  # i18n: ok a window id
			open_bill.call()
		else:
			main._windows.open(id))
	# The one fiscal command the page sends (a bill tabled, added to or withdrawn): the shell's card and effect baseline.
	panel.committed.connect(func(before: Dictionary, tabling: Dictionary) -> void:
		main._fiscal_committed(Strings.t("Finance bill"), tabling, before))


## The bill's document owns the screen (the author's pick C): a scene on the stack, the world dimmed behind it, Escape
## closes it. The clock holds while it is open and comes back as it was (the parent's ruling P1, the phone call's
## pattern): a player's own pause stays, and so does a decision's hold.
static func _stage(main, sheet: FinanceSheet, cancel: Callable) -> void:
	# Added shown, then hidden: the stack's holder and dim follow the panel's visibility from its first change.
	sheet.show()
	main._stack.add(ScreenStack.SCENE, sheet, true, cancel)
	sheet.hide()
	# The clock follows the document's own visibility, so no way of putting it away can leave it held. The stack's
	# holder re-emits the signal on its panel: a second hold or release of one reason changes nothing.
	sheet.visibility_changed.connect(func() -> void:
		if sheet.visible:
			main._holds.hold("finance")
		else:
			main._holds.release("finance")
		main._hud.clock_cluster.refresh(main._clock, HoldReason.line(main)))


## The withdrawal repaints the page under the document, and a hidden or freed control loses the keyboard (class_control:
## "nodes lose focus ... if you hide the node in focus"). The rail's "Open the bill" goes, so the books take it; a law
## of Parliament's list is built again, so its new row does.
static func _keep_the_keyboard(main, panel: FinancesPanel) -> void:
	var view: Viewport = main.get_viewport()
	var held := view.gui_get_focus_owner() as Button
	if held == null:
		return
	var on_rail: bool = panel.rail().is_ancestor_of(held)
	var said := held.text
	if on_rail:
		held.release_focus()
	for frame in 2:
		await main.get_tree().process_frame
	if view.gui_get_focus_owner() != null:
		return
	if on_rail:
		panel._focus_the_books()
		return
	for button: Button in main._law_panel.find_children("*", "Button", true, false):  # i18n: ok a class name
		if button.text == said and button.is_visible_in_tree():
			button.grab_focus()
			return


## The bill before the Assembly on the same document, over whichever tab the player pressed it from: closing it leaves
## that tab as it was.
static func _open_at_vote(main, sheet: FinanceSheet) -> void:
	if FinanceBillLaw.tabled(main._state.player()) == null:
		return
	var bill := FinanceAtVote.new()
	bill.setup(main._state, main._loader)
	var price := FinancePrice.new()
	price.setup(main._state)
	sheet.setup(main._state, main._loader, bill, price)
	sheet.show()
	sheet.refresh()
	sheet.focus_primary()
