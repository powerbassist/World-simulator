extends SceneTree

## H1 ("L'habit du chiffre"): the figure with its unit, the list line with a trace slot, the head plate, and the
## Economy sheets that wear them.

const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const FigureFill = preload("res://src/ui/figure_fill.gd")
const FigureUnit = preload("res://src/ui/figure_unit.gd")
const FigureRow = preload("res://src/ui/figure_row.gd")
const FigurePlate = preload("res://src/ui/figure_plate.gd")
const EconomyRows = preload("res://src/ui/economy_rows.gd")

var _failures: Array[String] = []
var _host: Control
var _line: FigureRow
var _name: Label
var _words: Label
var _trace: Control
var _figure: Control
var _door: Control
var _wide_door_gap := 0.0
var _frame := 0
var _sheets: Array = []
var _state
var _loader


func _init() -> void:
	_loader = DataLoader.new()
	_loader.load_all()
	_state = GameState.new_game(_loader, "FRA")
	_host = Control.new()
	_host.size = Vector2(1200, 900)
	UiTheme.apply(_host)
	root.add_child(_host)
	_check_split()


func _process(_delta: float) -> bool:
	_frame += 1
	match _frame:
		1:
			_check_unit()
			_build_line()
			_line.size = Vector2(600, 40)
		3:
			# Wide: words and trace both on the line, the trace between the words and the figure.
			if not _trace.visible or _under() or _words.position.x + _words.size.x > _trace.position.x \
					or _trace.position.x + _trace.size.x > _figure.position.x:
				_fail("a wide line does not stand name, words, trace, figure: %s %s %s" % [_words.position, _trace.position,
					_figure.position])
			_wide_door_gap = _line.size.x - (_figure.position.x + _figure.size.x)
			var least := _line.get_combined_minimum_size().x
			if least > _figure.size.x + _door.size.x + FigureRow.SEP + 0.5:
				_fail("the words or the trace count in the line's least width (%.0f): a reference would widen a sheet" % least)
			_line.size = Vector2(_narrow_without_trace(), 40)
		5:
			if _trace.visible or _under():
				_fail("a short line does not drop its trace first: trace %s, words at %s" % [_trace.visible, _words.position])
			_line.size = Vector2(_narrow_without_words(), 40)
		8:
			if _trace.visible or not _under():
				_fail("a shorter line does not drop its words under the name: words at %s" % _words.position)
			if not is_equal_approx(_line.size.x - (_figure.position.x + _figure.size.x), _wide_door_gap):
				_fail("the figure moved off its column when the reference left")
			if _line.size.y < _name.size.y + _words.size.y - 1.0:
				_fail("the line is %.0f tall, too short for the words under it" % _line.size.y)
			_line.size = Vector2(600, 40)
		11:
			if not _trace.visible or _under():
				_fail("a line widened again keeps its reference folded")
			_build_sheets()
		13:
			_check_sheets()
			_finish()
	return false


func _check_split() -> void:
	for case in [["12.7 bn €", ["", "12.7", " bn €"]], ["-0.02 since the start", ["", "-0.02", " since the start"]],
			["3 of 100", ["", "3", " of 100"]], ["68.8M", ["", "68.8", "M"]], ["12,7 Md€", ["", "12,7", " Md€"]],
			["18 427 €", ["", "18 427", " €"]], ["€12", ["€", "12", ""]], ["37", ["", "37", ""]],
			["—", ["", "—", ""]], ["FRA-3", ["FRA-", "3", ""]], ["[-0.4]", ["[", "-0.4", "]"]]]:
		var got := FigureUnit.split(case[0])
		if got != case[1]:
			_fail("'%s' splits as %s, not %s" % [case[0], got, case[1]])


func _check_unit() -> void:
	var row := PanelKit.figure_unit(_host, "-4.0 m €")
	var labels := row.find_children("*", "Label", true, false)
	if labels.size() != 2 or labels[0].text != "−4.0" or labels[1].text != " m €":
		_fail("a sum is not its figure with a true minus, then its unit: %s" % str(labels.map(func(l: Label) -> String: return l.text)))
	elif labels[0].theme_type_variation != ControlStyle.STRONG or labels[1].theme_type_variation != UiTheme.CAPTION \
			or labels[1].get_theme_font_size("font_size") >= labels[0].get_theme_font_size("font_size"):
		_fail("the unit is not a class down in the caption tone")
	if row.get_meta("shown") != "-4.0\u00a0m\u00a0€":
		_fail("the piece does not keep the whole text: '%s'" % row.get_meta("shown"))
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var bare := PanelKit.figure_unit(_host, "37")
	if bare.get_child_count() != 1 or int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) != orphans:
		_fail("a bare figure builds nodes it never adds")
	var big := PanelKit.figure_unit(_host, "12.7", true)
	if big.find_children("*", "Label", true, false)[0].theme_type_variation != UiTheme.FIGURE:
		_fail("a head figure is not drawn at figure size")


func _build_line() -> void:
	_line = FigureRow.new()
	_host.add_child(_line)
	_name = Label.new()
	_name.text = "Retired per 100 of working age"
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD
	_words = PanelKit.plain_line(_line, "+1 since the start")
	_words.autowrap_mode = TextServer.AUTOWRAP_OFF
	_trace = Control.new()
	_trace.custom_minimum_size = Vector2(56, 10)
	_figure = Label.new()
	_figure.text = "37"
	_door = Control.new()
	_door.custom_minimum_size = Vector2(100, 24)
	_line.setup(_name, _words, _trace, _figure, _door)


## The words stand on a line of their own, under the name.
func _under() -> bool:
	return _words.position.y >= _name.position.y + _name.size.y - 0.5


## Room for the name and the words, not the trace.
func _narrow_without_trace() -> float:
	return _line._name_width() + _words.size.x + _figure.size.x + _door.size.x + 3.0 * FigureRow.SEP + 20.0


## Room for the name, not the words.
func _narrow_without_words() -> float:
	return _line._name_width() + _figure.size.x + _door.size.x + 2.0 * FigureRow.SEP + 4.0


## The two sheets of rows, a year's history and a strike in them.
func _build_sheets() -> void:
	var ns = _state.player()
	ns.unrest_pct = 20.0
	ns.inflation_pct += 0.4
	# Before a month has passed no row speaks of the start, even the one that has already moved.
	var opening := _people_words()
	if opening.contains("since the start") or opening.contains("unchanged"):
		_fail("the opening already speaks of the start: %s" % opening)
	for i in 8:
		_state.append_history({"deficit_pct_gdp": 3.0 + i * 0.3, "gdp_eur_bn": 2900.0, "inflation_pct": 1.0 + i * 0.1,
			"total_revenue_pct_gdp": 46.0, "total_spending_pct_gdp": 51.0})
	for builder in [EconomyRows.finances, EconomyRows.people]:
		var body := VBoxContainer.new()
		body.size = Vector2(420, 400)
		_host.add_child(body)
		builder.call(body, _state, _loader, func(_id: String) -> void: pass)
		_sheets.append(body)


func _people_words() -> String:
	var body := VBoxContainer.new()
	_host.add_child(body)
	EconomyRows.people(body, _state, _loader, func(_id: String) -> void: pass)
	var words := "\n".join(body.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text))
	body.free()
	return words


## The plate's ground lies between the curve and zero: on one side one shape, across it two, on it none.
func _check_fill() -> void:
	for case in [[Vector2(0, 20), Vector2(10, 22), 1], [Vector2(0, -4), Vector2(10, 6), 2], [Vector2(0, 0), Vector2(10, 0), 0],
			[Vector2(0, 0), Vector2(10, 8), 1]]:
		var shapes := FigureFill.under(case[0], case[1], 0.0)
		if shapes.size() != case[2]:
			_fail("the fill from %s to %s draws %d shapes, not %d" % [case[0], case[1], shapes.size(), case[2]])
		for shape in shapes:
			for point in shape:
				if point.y > maxf(maxf(case[0].y, case[1].y), 0.0) or point.y < minf(minf(case[0].y, case[1].y), 0.0):
					_fail("the fill reaches %s, outside the curve and its zero line" % point)


func _check_sheets() -> void:
	# A year in: the two rows that have not moved say so, the one that has says by how much.
	var words := _people_words()
	if words.count("unchanged") != 2 or words.count("since the start") != 1:
		_fail("a year in, the since-the-start rows read: %s" % words)
	_check_fill()
	var head: Node = _sheets[0].get_child(0)
	if head.get_script() != FigurePlate:
		_fail("public finances does not open on the head plate")
	else:
		if head.find_children("*", "Control", true, false).filter(_is_figure).size() != 1:
			_fail("the plate does not print its figure with the piece")
		var curve := head.get_children().filter(func(c: Node) -> bool: return c.has_method("points"))
		if curve.size() != 1:
			_fail("eight months of deficits draw no curve on the plate")
		var said: Array = head.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
		if not said.any(func(t: String) -> bool: return t.ends_with("worse")):
			_fail("a deficit that grew has no 'worse' pill: %s" % str(said))
	# Every row of People and prices is the line piece, its figure the unit piece: a row built by hand fails here.
	var rows: Array = _sheets[1].get_children().filter(func(c: Node) -> bool: return c is VBoxContainer)
	if rows.size() != 6:
		_fail("people and prices has %d rows, not six" % rows.size())
	var traced := 0
	for row in rows:
		var line: Node = row.get_child(0)
		if line.get_script() != FigureRow or line.get_children().filter(_is_figure).size() != 1:
			_fail("a row of people and prices is not the list line with the unit piece: %s" % str(row.find_children("*", "Label",
				true, false).map(func(l: Label) -> String: return l.text)))
		elif line._trace != null:
			traced += 1
	if traced != 2:
		_fail("%d rows carry a trace, not inflation's curve and unrest's gauge" % traced)


func _is_figure(node: Node) -> bool:
	return node.get_script() == FigureUnit


func _fail(message: String) -> void:
	_failures.append(message)
	push_error("FAIL: " + message)


func _finish() -> void:
	for f in _failures:
		print("FAIL: " + f)
	print("test_figure_pieces: %d failures" % _failures.size())
	quit(1 if not _failures.is_empty() else 0)
