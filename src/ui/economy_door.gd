extends RefCounted

## The Economy page's door: a figure with a lever on another screen ends its row, or its sheet, in a
## button that names the screen it opens ("Finances ›") and asks for it. One builder, so the growth
## block's rows and the page's other sheets cannot drift apart (test_panel_kit fails a private copy).

const PanelKit = preload("res://src/ui/panel_kit.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")
const Domains = preload("res://src/ui/domains.gd")
const Strings = preload("res://src/ui/strings.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")

## A row's least height, a door's target; the door column's width at text size 100 %.
const ROW_H := 24.0
const DOOR_W := 100.0


## Which door of `root` holds the keyboard, as its place among the doors; -1 with none. A page that rebuilds its sheets
## frees the button the player tabbed to, so it asks first and hands the answer to hold() after.
static func held(root: Control) -> int:
	if not root.is_inside_tree():
		return -1
	var focused := root.get_viewport().gui_get_focus_owner()
	if focused == null or not root.is_ancestor_of(focused):
		return -1
	return _doors(root).find(focused)


## The keyboard back on the door that held it (the same place among the doors, the sheets being built the same way).
static func hold(root: Control, place: int) -> void:
	var doors := _doors(root)
	if place >= 0 and place < doors.size():
		(doors[place] as Button).grab_focus()


## The doors, in tree order: a door's own variation, and the vote sheet's one filled button (it opens Finances too).
static func _doors(root: Control) -> Array:
	return root.find_children("*", "Button", true, false).filter(  # i18n: ok a class name
		func(b: Node) -> bool: return not b.is_queued_for_deletion() and (b.theme_type_variation == ControlStyle.DOOR or b.theme_type_variation == UiTheme.PRIMARY))


## The button that opens `window`, `on_door` given its id; named for its screen, whole, to a screen reader.
static func button(window: String, on_door: Callable) -> Button:
	var screen := Strings.t(Domains.title(Domains.domain_of(window)))
	var door := PanelKit.button(Strings.t("%s ›") % screen, PanelKit.Size.S, int(ROW_H))
	door.theme_type_variation = ControlStyle.DOOR
	door.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	door.accessibility_name = Strings.t("Open %s") % screen
	door.pressed.connect(func() -> void: on_door.call(window))
	return door
