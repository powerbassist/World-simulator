extends MarginContainer

## A scroll area that ends between two rows wherever it is scrolled to: it gives up the part of a row its edge would
## cut (Design, kept from #468: the bill rail's list was cut across a row).

const RingScroll = preload("res://src/ui/ring_scroll.gd")

var _scroll := RingScroll.new()
var _content: Control
var _rows: Container


## `content` goes in the scroll area.
func hold(content: Control) -> void:
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_content = content
	_scroll.add_child(content)
	resized.connect(_ask)
	content.sort_children.connect(_ask)
	_scroll.get_v_scroll_bar().value_changed.connect(_ask.unbind(1))  # a hand, or the focus, scrolled it


## `rows` is the container under the content whose children are the rows.
func between(rows: Container) -> void:
	_rows = rows
	rows.sort_children.connect(_ask)


func _ask() -> void:
	_snap.call_deferred()  # after the containers have placed their rows


## From this node's own height, never the shortened one, so the answer does not feed itself.
func _snap() -> void:
	if _rows == null:
		return
	# The foot of what shows, in the content's own terms.
	var foot := _scroll.scroll_vertical + size.y - 2.0 * RingScroll.ROOM
	var cut := 0.0
	for row: Control in _rows.get_children():
		var top := row.global_position.y - _content.global_position.y
		# Only while a row's height is left: a shorter view is better clipped than given up (it would show nothing).
		if row.visible and top < foot and top + row.size.y > foot and top - _scroll.scroll_vertical >= row.size.y:
			cut = foot - top
	add_theme_constant_override("margin_bottom", ceili(cut))
