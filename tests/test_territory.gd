extends SceneTree

## Headless test: godot --headless --script res://tests/test_territory.gd
## Non-zero exit on any failure.
##
## V5.3-0 (b), Territory (R13, the author's call 6): ONE tab where the player's
## decisions land.
##   - one row per region, its name a button, the player's site count beside it;
##   - a real click (press and release frames apart) opens the region: its figures,
##     the player's sites each with a Go that opens the tab acting on it, its
##     largest cities;
##   - the site's words keep their width and Go stands clear at their right, at 0.75 and 1.5 and
##     under pseudolocalization;
##   - a city opens in place with a way back; the map's cross opens the same view;
##   - the tab closed on a city comes back on the regions, not on that city;
##   - the City tab is gone from the Territory domain.

const Click = preload("res://tests/click.gd")
const Domains = preload("res://src/ui/domains.gd")

var _failures: Array[String] = []
var _main
var _panel
var _frame := 0
var _target: Control
var _region_id := ""
var _city_id := ""


func _init() -> void:
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	match _frame:
		3:
			_panel = _main._region_panel
			_stage_plant()
			_main._windows.open("region")
		6:
			_check_rows()
			_target = _region_button(_region_id)
			_press(true)
		9:
			_press(false)
		12:
			_check_opened()
			_target = _button_named("Go")
			_press(true)
		15:
			_press(false)
		18:
			if not _main._windows.frame("energy").visible:
				_fail("a site's Go did not open the Energy tab")
			_main._windows.open("region")
		21:
			_target = _button_named(_city_name())
			_press(true)
		24:
			_press(false)
		27:
			_check_city()
			_main._windows.close_all()
			_main._map_view.city_clicked.emit(_city_id)
		30:
			if not _main._windows.frame("region").visible or not _text(_panel._body).to_upper().contains("NAMED EMPLOYERS"):
				_fail("the map's cross did not open the city in Territory")
			if Domains.tabs("territory", _main._windows.panel_ids()) != ["region"]:
				_fail("Territory still has more than one tab: %s" % [Domains.tabs("territory", _main._windows.panel_ids())])
			_main._windows.close_all()
		33:
			_main._windows.open("region")
		36:
			if _panel._back_button.visible or _text(_panel._body).to_upper().contains("NAMED EMPLOYERS"):
				_fail("Territory, reopened, still shows the city the map opened last")
			_open_the_site()
		40:
			_check_the_words_beside_go("1.0")
			root.size = Vector2i(1920, 1080)
			root.content_scale_factor = 0.75
			_open_the_site()
		44:
			_check_the_words_beside_go("0.75")
			root.content_scale_factor = 1.5
			_open_the_site()
		48:
			_check_the_words_beside_go("1.5")
			root.content_scale_factor = 1.0
			ProjectSettings.set_setting("internationalization/pseudolocalization/expansion_ratio", 0.35)
			TranslationServer.pseudolocalization_enabled = true
			TranslationServer.reload_pseudolocalization()
			_open_the_site()
		52:
			_check_the_words_beside_go("pseudolocalized")
			TranslationServer.pseudolocalization_enabled = false
			_finish()
			return true
	return false


func _open_the_site() -> void:
	_panel.open_region(_region_id)
	_panel.mark_dirty()


## The mouse play of gate 1: the site's words were a letter wide and Go was drawn over them.
func _check_the_words_beside_go(at: String) -> void:
	var rows: Array = _panel._body.find_children("Site_*", "Container", true, false)
	if rows.is_empty():
		_fail("%s: no site row" % at)
		return
	# Pseudolocalized, the regions' table itself is wider than the panel and cut (not this row's doing).
	var seen: Node = rows[0]
	while seen != null and not seen is ScrollContainer:
		seen = seen.get_parent()
	for row: Control in rows:
		var words := row.get_child(0) as Label
		var go := row.get_child(1) as Button
		var wide := words.get_theme_font("font").get_string_size(words.text, HORIZONTAL_ALIGNMENT_LEFT, -1, words.get_theme_font_size("font_size")).x
		var room := row.size.x - go.size.x - row.get_theme_constant("separation")
		if words.size.x < minf(wide, room) - 1.0:
			_fail("%s: '%s' is %.0f px wide, its words take %.0f of a room of %.0f" % [at, words.text, words.size.x, wide, room])
		if at != "pseudolocalized" and go.get_global_rect().end.x > (seen as Control).get_global_rect().end.x:
			_fail("%s: Go at %s is past the panel's edge" % [at, go.get_global_rect()])
		if words.get_global_rect().intersects(go.get_global_rect()) or go.get_global_rect().end.x < row.get_global_rect().end.x - 1.0:
			_fail("%s: Go at %s is not at the right of the words at %s" % [at, go.get_global_rect(), words.get_global_rect()])


## A plant of the player's in the third region: a site the row counts and the
## opened region lists.
func _stage_plant() -> void:
	var ns = _main._state.player()
	var regions: Array = _main._loader.regions.get(ns.id, [])
	_region_id = String(regions[2].id)
	var source_id := String(_main._loader.energy_sources.keys()[0])
	ns.plants["%s#1" % source_id] = {"source_id": source_id, "region_id": _region_id, "lon": 0.0, "lat": 0.0}
	_panel.mark_dirty()


func _check_rows() -> void:
	var ns = _main._state.player()
	var count: int = (_main._loader.regions.get(ns.id, []) as Array).size()
	var buttons := 0
	for region in _main._loader.regions.get(ns.id, []):
		if _region_button(String(region.id)) != null:
			buttons += 1
	if buttons != count:
		_fail("%d region rows for %d regions" % [buttons, count])
	var row: Control = _region_button(_region_id).get_parent()
	if not _text(row).split("\n").has("1"):
		_fail("the region with the player's plant does not count one site: %s" % _text(row).replace("\n", " | "))


func _check_opened() -> void:
	var text := _text(_panel._body)
	# Screen 6: the sheet's figures carry People; Main sector, Reach and Named jobs left with the old rows.
	for word in ["People", "Who speaks for it", "Your sites here", "Largest cities"]:
		if not text.to_upper().contains(word.to_upper()):
			_fail("the opened region does not show '%s'" % word)
	if _button_named("Go") == null:
		_fail("the player's site has no Go")


func _check_city() -> void:
	if not _panel._back_button.visible or not _text(_panel._body).to_upper().contains("NAMED EMPLOYERS"):
		_fail("a city button did not open the city in place")
	if _panel._title.text != _city_name():
		_fail("the city view is titled '%s'" % _panel._title.text)
	_city_id = _panel._game.city_id


func _city_name() -> String:
	var ns = _main._state.player()
	for region in _main._loader.regions.get(ns.id, []):
		if String(region.id) == _region_id:
			return String(_panel._cities_by_size(ns, region)[0].city_name)
	return ""


func _region_button(region_id: String) -> Button:
	var ns = _main._state.player()
	for region in _main._loader.regions.get(ns.id, []):
		if String(region.id) == region_id:
			return _button_named(String(region.region_name))
	return null


func _button_named(text: String) -> Button:
	for b in _panel._body.find_children("*", "Button", true, false):
		if (b as Button).text == text and (b as Button).is_visible_in_tree():
			return b
	return null


func _text(node: Node) -> String:
	var out := ""
	if node is Label or node is Button:
		out += String(node.text) + "\n"
	elif node is RichTextLabel:
		out += (node as RichTextLabel).get_parsed_text() + "\n"
	for child in node.get_children():
		out += _text(child)
	return out


func _press(down: bool) -> void:
	if _target == null:
		_fail("no control to click at frame %d" % _frame)
		return
	Click.half(_main.get_viewport(), _target, down)


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_territory: all checks passed")
		quit(0)
		return
	for f in _failures:
		printerr("FAIL: %s" % f)
	quit(1)
