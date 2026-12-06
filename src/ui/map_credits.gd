extends PanelContainer

## V5.4b legend C, section 4: the credit strip along the map's foot. It is BUILT from the sources of the layers the
## map draws, not a fixed text: each source whose layer is ON adds its credit string, in SOURCES' order, joined by
## " · "; a source with nothing drawn is absent. "On" is the layer's switch, not "visible in this frame": a credit that
## flickers as the map pans is worse than one that stays.
##
## The credit strings are the licences' words, one source of truth: data/credits.json,
##   {"sources": {"<source id>": "<the credit string>"}}
## read from ATTRIBUTION.md's `Credit:` lines by a tool (Theo's). Names are never translated.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")
const Inbox = preload("res://src/ui/inbox.gd")

const FILE := "res://data/credits.json"
const SEPARATOR := " · "
## Fixed order. `always`: drawn whatever the switches say (the photograph, the borders and coasts); `any`: on while one
## of those switches is; `drawn` false: its layer is not drawn yet (the OSM river polygons, the draw step after this
## card), so it stays out of the strip until the flag flips.
const SOURCES := [
	{"id": "blue_marble", "always": true},
	{"id": "natural_earth", "always": true},
	{"id": "euro_geographics", "any": ["road", "railway", "waterway", "river", "port", "airport"]},
	{"id": "openstreetmap", "any": ["river"], "drawn": false},
	{"id": "esa_worldcover", "any": ["cover"]},
]
## Until data/credits.json lands (shortcut: the same five strings, from the legend C spec; delete this table when the file
## is on main, the test then fails a source the file lacks).
const FALLBACK := {
	"blue_marble": "NASA Blue Marble",  # i18n: ok the licence's own words, never translated
	"natural_earth": "Natural Earth",  # i18n: ok the licence's own words, never translated
	"euro_geographics": "© EuroGeographics",  # i18n: ok the licence's own words, never translated
	"openstreetmap": "© OpenStreetMap contributors",  # i18n: ok the licence's own words, never translated
	"esa_worldcover": "© ESA WorldCover project 2021 / Contains modified Copernicus Sentinel data (2021) processed by ESA WorldCover consortium",  # i18n: ok the licence's own words, never translated
}

## The table in force; a test sets it to a stub, the game reads FILE once.
static var table: Dictionary = {}
static var _read := false

var _label: Label
var _text := ""


## The strip's words for these switches ({id: bool}, the map's eight). `drawn_all` is for the test that wants OSM in.
static func text_for(on: Dictionary, drawn_all := false) -> String:
	var credits := credit_table()
	var parts := PackedStringArray()
	for source: Dictionary in SOURCES:
		if not drawn_all and not bool(source.get("drawn", true)):
			continue
		var live := bool(source.get("always", false))
		for id: String in source.get("any", []):
			live = live or bool(on.get(id, false))
		if live and credits.has(source["id"]):
			parts.append(String(credits[source["id"]]))
	return SEPARATOR.join(parts)


static func credit_table() -> Dictionary:
	if table.is_empty() and not _read:
		_read = true
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(FILE)) if FileAccess.file_exists(FILE) else null
		table = (parsed["sources"] as Dictionary) if parsed is Dictionary and parsed.get("sources") is Dictionary else {}
	return table if not table.is_empty() else FALLBACK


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


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		_fit()


## The strip for these switches; one line when it fits the free width, else it wraps there (two lines at 0.75 scale is fine).
func show_for(on: Dictionary) -> void:
	_text = text_for(on)
	if _label != null:  # not yet in the tree: _ready() takes _text
		_label.text = _text
		_fit()


## The free width is the column's less the inbox's, which stands at the map area's right edge. A wrapped label has no
## width of its own, so the strip is given the text's one-line width or the free width, whichever is less.
func _fit() -> void:
	var column := get_parent() as Control
	if column == null or _label == null:
		return
	var font := _label.get_theme_font("font")
	var one_line := font.get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1, _label.get_theme_font_size("font_size")).x
	var pad := get_theme_stylebox("panel").get_minimum_size().x
	var free := maxf(column.size.x - Inbox.WIDTH - UiTheme.GAP_PANE, 160.0)
	custom_minimum_size.x = ceilf(minf(one_line + pad + 2.0, free))
	reset_size()
