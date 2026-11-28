extends ScrollContainer

## A scroll area whose edge controls take the keyboard. The focus ring stands ROOM px outside its control and a scroll
## area clips there: the content is held in by ROOM (the theme's variation, control_style.gd), and following the focus
## leaves ROOM too -- follow_focus alone brings a control flush to the edge, its ring cut.

const VARIATION := "RingScroll"  # i18n: ok a variation name
const ROOM := 2  # the ring's expand margin (ui_theme.gd _ring)


func _init() -> void:
	theme_type_variation = VARIATION
	follow_focus = true


func _enter_tree() -> void:
	get_viewport().gui_focus_changed.connect(_follow)


func _exit_tree() -> void:
	get_viewport().gui_focus_changed.disconnect(_follow)


func _follow(control: Control) -> void:
	if is_ancestor_of(control):
		_clear.call_deferred(control)  # after follow_focus's own scroll


func _clear(control: Control) -> void:
	if not is_instance_valid(control) or not is_ancestor_of(control):
		return
	var ring := control.get_global_rect().grow(ROOM)
	var view := get_global_rect()
	if ring.position.y < view.position.y:
		scroll_vertical -= ceili(view.position.y - ring.position.y)
	elif ring.end.y > view.end.y:
		scroll_vertical += ceili(ring.end.y - view.end.y)
