extends PanelContainer

## V5.4b legend C, section 4: the credit strip along the map's foot. It is BUILT from the sources of the layers the
## map draws, not a fixed text: each source whose layer is ON adds its credit string, in the file's order, joined by
## " · "; a source with nothing drawn is absent. "On" is the layer's switch, not "visible in this frame": a credit that
## flickers as the map pans is worse than one that stays.
##
## The credit strings are the licences' words, one source of truth: data/credits.json, a row per source in the order the
## strip prints them, `credit` its string and `layers` the map layers its files draw (tests/test_credits.gd keeps the
## file honest). Names are never translated. The strip is a function of the switches and of that file, nothing else.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")
const Inbox = preload("res://src/ui/inbox.gd")

const FILE := "res://data/credits.json"
const SEPARATOR := " · "
## Layers drawn whatever the switches say (the photograph, the borders), and the sheet's switch ids the file names otherwise.
const ALWAYS := ["ground", "border"]
const LAYER_OF_SWITCH := {"cover": "landcover"}
## Sources whose layer is not drawn yet, so the file's row stays out of the strip: the OSM river polygons come with the
## draw step after legend C. Remove the id when they do.
const NOT_DRAWN_YET := ["openstreetmap"]

## The rows in force; a test sets it to a stub, the game reads FILE once.
static var table: Array = []
static var _read := false

var _label: Label
var _text := ""


## The strip's words for these switches ({switch id: bool}, the sheet's eight). `drawn_all` is for the test that wants the
## not-yet-drawn sources in.
static func text_for(on: Dictionary, drawn_all := false) -> String:
	var live := ALWAYS.duplicate()
	for id: String in on:
		if bool(on[id]):
			live.append(String(LAYER_OF_SWITCH.get(id, id)))
	var parts := PackedStringArray()
	for row: Dictionary in credit_table():
		if not drawn_all and String(row["id"]) in NOT_DRAWN_YET:
			continue
		for layer: String in row.get("layers", []):
			if layer in live:
				parts.append(String(row["credit"]))
				break
	return SEPARATOR.join(parts)


static func credit_table() -> Array:
	if table.is_empty() and not _read:
		_read = true
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(FILE)) if FileAccess.file_exists(FILE) else null
		if parsed is Dictionary and parsed.get("sources") is Array:
			table = parsed["sources"]
		else:
			push_error("map_credits: %s is missing or unreadable, the credit strip is empty" % FILE)
	return table


func _ready() -> void:
	theme_type_variation = ControlStyle.CREDIT_PANEL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_label = Label.new()
	_label.theme_type_variation = ControlStyle.CREDIT_LINE
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.text = _text
	add_child(_label)
	if get_parent() is Control:
		(get_parent() as Control).resized.connect(_fit)
	var inbox := get_tree().get_first_node_in_group(Inbox.GROUP) as Control
	if inbox != null:
		inbox.visibility_changed.connect(_fit)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		_fit()


func has_text() -> bool:
	return _text != ""


## The strip for these switches; one line when it fits the free width, else it wraps there (two lines at 0.75 scale is fine).
func show_for(on: Dictionary) -> void:
	_text = text_for(on)
	if _label != null:  # not yet in the tree: _ready() takes _text
		_label.text = _text
		_fit()


## The free width is the column's, less the inbox's while it stands at the map area's right edge. A wrapped label has no
## width of its own, so the strip is given the text's one-line width or the free width, whichever is less.
func _fit() -> void:
	var column := get_parent() as Control
	if column == null or _label == null or column.size.x <= 0.0:  # not laid out yet: `resized` comes
		return
	var font := _label.get_theme_font("font")
	var one_line := font.get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1, _label.get_theme_font_size("font_size")).x
	var pad := get_theme_stylebox("panel").get_minimum_size().x
	var inbox := get_tree().get_first_node_in_group(Inbox.GROUP) as Control if is_inside_tree() else null
	var taken := Inbox.WIDTH + UiTheme.GAP_PANE if inbox != null and inbox.visible else 0
	var free := minf(maxf(column.size.x - taken, 160.0), column.size.x)
	custom_minimum_size.x = ceilf(minf(one_line + pad + 2.0, free))
	reset_size()
