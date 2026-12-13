extends PanelContainer

## The Economy tab -- the road to the vote on reading sheets (docs/design/v5.4-economy.md, the author's pick of 2026-12-11),
## step R1: the page without the vote sheet and without fans. Sheets on the workspace, one job each, GAP_PANE apart:
##   the three charts (growth, unemployment, debt), then the growth block whole, then public finances, people and
##   prices, and output by sector. Every figure with a lever ends in a door to the screen that moves it; no decision is
##   taken here, and no button is filled.
##
## The two figure tiles the page opened on (GDP, growth) are gone: the top strip prints both, with their change.

const PanelCharts = preload("res://src/ui/panel_charts.gd")
const EconomyDoor = preload("res://src/ui/economy_door.gd")
const EconomyRows = preload("res://src/ui/economy_rows.gd")
const EconomySectors = preload("res://src/ui/economy_sectors.gd")
const EconomyVote = preload("res://src/ui/economy_vote.gd")
const Forecast = preload("res://src/ui/budget_forecast.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const WindowManager = preload("res://src/ui/window_manager.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")

## A door in a sheet asks for another screen; window_manager.gd opens it.
signal tab_requested(window_id: String)

var _state
var _loader
## The three sheets of rows, rebuilt on a refresh; the charts rebuild themselves with the history (panel_charts.gd).
var _rows: HBoxContainer
## The forecast the fans read: the Finances page's once it lends it (share(), R3), so one computation answers both pages;
## the page's own where there is no Finances page (a test).
var _forecast := Forecast.new()
## The Finances page, which holds the one draft (share()); null where there is none (a test).
var _books = null
## "Your bill" (finances_panel.gd read_bill()), {} with none.
var _bill := {}
var _dirty := true
## The vote's state and the bill button, shown in the workspace's header while this tab is open (window_manager.gd).
var _action: HBoxContainer


func _ready() -> void:
	custom_minimum_size = Vector2(560, 0)  # the dock sets the height (tab_page.gd wanted_height)
	theme_type_variation = UiTheme.BARE  # the page lays out its own sheets (window_manager OWN_SHEETS)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# The page is at least as tall as its dock: the chart sheets take what the rows leave, so there is no empty
	# band above the time bar (the spec's fit rule) and a taller page scrolls.
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", UiTheme.GAP_PANE)
	scroll.add_child(root)
	add_child(_forecast)
	_action = EconomyVote.action(func(id: String) -> void: tab_requested.emit(id))
	var charts := PanelCharts.new(self, PanelCharts.ECONOMY)
	charts.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(charts)
	_rows = HBoxContainer.new()
	_rows.add_theme_constant_override("separation", UiTheme.GAP_PANE)
	root.add_child(_rows)


## The Finances page lends its draft and forecast, which it sets up itself. Only before anything ran here: both pages in
## the tree, Finances set up, this page's own forecast idle. Otherwise nothing changes and the answer is false.
func share(books) -> bool:
	var lent: Forecast = books.forecast()
	if _forecast.get_parent() != self or not _forecast.is_idle() or lent.get_parent() != books or not lent.is_set_up():
		return false
	remove_child(_forecast)
	_forecast.free()
	_books = books
	_forecast = lent
	_forecast.viewer = self
	return true


func has_bill() -> bool:
	return _books != null and _books.has_bill()


func header_action() -> Control:
	return _action


## Called by the charts (panel_charts.gd) each time they redraw.
func show_vote(vote: Dictionary) -> void:
	EconomyVote.fill(_action, vote, not _forecast.now_ready(), has_bill())


## Outside the workspace (a tab closed, a test) the header's row is in no tree and nobody else frees it.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_action):
		_action.free()


func setup(state, loader) -> void:
	_state = state
	_loader = loader
	if _books == null:
		_forecast.setup(state, loader, EconomyVote.HORIZON)
	_dirty = true


func mark_dirty() -> void:
	_forecast.state_changed()  # the lent one too: a change that reaches this page alone still makes it stale
	_dirty = true


func _process(_delta: float) -> void:
	if not _dirty or not is_visible_in_tree() or _state == null:
		return
	_dirty = false
	_refresh()


func _refresh() -> void:
	if _state.player() == null:
		return
	WindowManager.fill_page(self, "economy")  # the page is the workspace's height at least; a taller one scrolls
	if _books != null:
		_books.ask_bill()
		_bill = _books.read_bill()
	# A door the keyboard stood on is freed with its sheet: the same place among the doors takes the focus back.
	var held := EconomyDoor.held(_rows)
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var to_door := func(id: String) -> void: tab_requested.emit(id)
	EconomyRows.finances(PanelKit.sheet(_rows, tr("Public finances")), _state, _loader, to_door)
	EconomyRows.people(PanelKit.sheet(_rows, tr("People and prices")), _state, _loader, to_door)
	EconomySectors.fill(PanelKit.sheet(_rows, tr("Output by sector")), _state, _loader, to_door)
	EconomyDoor.hold(_rows, held)
