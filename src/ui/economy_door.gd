extends RefCounted

## The Economy page's door: a figure with a lever on another screen ends its row, or its sheet, in a
## button that names the screen it opens ("Finances ›") and asks for it. One builder, so the growth
## block's rows and the page's other sheets cannot drift apart (test_panel_kit fails a private copy).

const PanelKit = preload("res://src/ui/panel_kit.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")
const Domains = preload("res://src/ui/domains.gd")
const Strings = preload("res://src/ui/strings.gd")

## A row's least height, a door's target.
const ROW_H := 24.0


## The button that opens `window`, `on_door` given its id; named for its screen, whole, to a screen reader.
static func button(window: String, on_door: Callable) -> Button:
	var screen := Strings.t(Domains.title(Domains.domain_of(window)))
	var door := PanelKit.button(Strings.t("%s ›") % screen, PanelKit.Size.S, int(ROW_H))
	door.theme_type_variation = ControlStyle.DOOR
	door.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	door.accessibility_name = Strings.t("Open %s") % screen
	door.pressed.connect(func() -> void: on_door.call(window))
	return door
