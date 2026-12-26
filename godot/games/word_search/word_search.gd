extends Node2D
## Word Search: drag along a hidden word, or tap its two ends. Boards grow, and
## later words run slanting and backwards too.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Save := preload("res://shared/save.gd")
const Shapes := preload("res://shared/shapes.gd")
const Maker := preload("res://games/word_search/maker.gd")

const FIELD := Vector2(664, 980)
const NOWHERE := Vector2i(-1, -1)
const LINE := 50.0  # height of a line of the list

var rng := RandomNumberGenerator.new()
var level := 1
var size := Vector2i(6, 6)
var letters := {}
var spots := {}  # word -> [first cell, last cell]
var found: Array[String] = []
var hints := 0
var from := NOWHERE  # where the line being drawn starts
var to := NOWHERE

var hud := Hud.new()
var _letters := Node2D.new()  # over the lines, drawn once a level
var _finger := -1
var _moved := false
var _cursor := NOWHERE
var _shine := 0.0  # of the word just found
var _show_left := 0.0  # of a hint
var _show_at := NOWHERE
var _changed := true
var _hint_button := Ui.button("Hint", Ui.Kind.OUTLINE)


func _ready() -> void:
	hud.setup(self, "word_search", "WORD SEARCH", "DRAG ALONG A HIDDEN WORD")
	Shapes.prepare(self)
	_letters.draw.connect(_draw_letters)
	add_child(_letters)
	_hint_button.custom_minimum_size = Vector2(130, Ui.TOUCH)
	_hint_button.add_theme_font_size_override("font_size", 30)
	_hint_button.focus_mode = Control.FOCUS_NONE
	_hint_button.process_mode = Node.PROCESS_MODE_PAUSABLE
	_hint_button.pressed.connect(give_hint)
	hud.add_child(_hint_button)
	hud.move_child(_hint_button, 0)
	get_viewport().size_changed.connect(_all_changed)
	hud.next.connect(func() -> void: deal(level + 1))
	level = Save.best("word_search") + 1
	restart()


func restart() -> void:
	deal(level)


func deal(number: int) -> void:
	level = number
	var made := Maker.build(level)
	size = made.size
	letters = made.letters
	spots = made.spots
	found.clear()
	hints = 0
	from = NOWHERE
	to = NOWHERE
	_cursor = NOWHERE
	_finger = -1
	_shine = 0.0
	_show_left = 0.0
	hud.title.text = "LEVEL %d" % level
	hud.score(made.theme)
	var words := "DRAG ALONG A HIDDEN WORD"
	match level:
		4: words = "Words can slant now"
		9: words = "Some words run backwards now"
	hud.show_hint(words, 99.0)
	_hint_button.show()
	_all_changed()


func over() -> bool:
	return found.size() == spots.size()


## The last cell of a straight line from `start` towards `there`, inside the board.
func straight(start: Vector2i, there: Vector2) -> Vector2i:
	var by := there - Vector2(start)
	if maxf(absf(by.x), absf(by.y)) < 0.5:
		return start
	var way := Vector2i(Vector2.from_angle(snappedf(by.angle(), PI / 4.0)).round())
	var steps := roundi(by.dot(Vector2(way)) / Vector2(way).length_squared())
	while steps > 0 and not Rect2i(Vector2i.ZERO, size).has_point(start + way * steps):
		steps -= 1
	return start + way * maxi(steps, 0)


func read(start: Vector2i, end: Vector2i) -> String:
	var by := end - start
	var text := ""
	for i in maxi(absi(by.x), absi(by.y)) + 1:
		text += letters[start + by.sign() * i]
	return text


## Tries the line between two cells. Either end can be first.
func choose(start: Vector2i, end: Vector2i) -> bool:
	from = NOWHERE
	to = NOWHERE
	_changed = true
	if over() or start == end:
		return false
	var text := read(start, end)
	for word: String in [text, text.reverse()]:
		if spots.has(word) and word not in found:
			found.append(word)
			_shine = 1.0
			_show_left = 0.0
			hud.play("good", 0.9 + found.size() * 0.07)
			hud.buzz(20)
			hud.burst(to_screen(_middle((start + end) / 2)), Ui.ACCENT, 16)
			if over():
				_hint_button.hide()
				hud.cleared(level, "ALL FOUND", "No hints used" if hints == 0 else "%d hint%s" % [hints, "" if hints == 1 else "s"])
			return true
	hud.play("tick", 0.7)
	if text in found or text.reverse() in found:
		hud.show_hint("Found already", 2.0)
	return false


## Shows where a word that is still hidden begins.
func give_hint() -> void:
	if over():
		return
	var left := spots.keys().filter(func(word: String) -> bool: return word not in found)
	var word: String = left[rng.randi_range(0, left.size() - 1)]
	hints += 1
	_show_at = spots[word][0]
	_show_left = 5.0
	hud.play("tap")
	hud.show_hint("%s begins here" % Ui.name_case(word), 5.0)
	_changed = true


func advance(delta: float) -> void:
	if _shine > 0.0:
		_shine = maxf(0.0, _shine - delta * 1.6)
		_changed = true
	if _show_left > 0.0:
		_show_left -= delta
		if _show_left <= 0.0:
			_changed = true


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	if _changed:
		_changed = false
		refresh()


func refresh() -> void:
	_hint_button.position = Vector2(get_viewport_rect().size.x - 154.0, hud.area().position.y - Hud.TOP + 40.0)
	queue_redraw()


func _all_changed() -> void:
	_changed = true
	_letters.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if over():
		return
	if event is InputEventScreenTouch:
		var at := _board_at(event.position)
		var cell := Vector2i(at.floor())
		if event.pressed and _finger == -1:
			if not Rect2i(Vector2i.ZERO, size).has_point(cell):
				from = NOWHERE
				_changed = true
				return
			_finger = event.index
			_cursor = NOWHERE
			_moved = false
			if from == NOWHERE:
				from = cell
				hud.play("tick", 1.2)
			else:
				# The second tap of two: the line ends here.
				_moved = true
			to = straight(from, at - Vector2(0.5, 0.5))
			_changed = true
		elif not event.pressed and event.index == _finger:
			_finger = -1
			if _moved:
				choose(from, to)
	elif event is InputEventScreenDrag and event.index == _finger:
		var end := straight(from, _board_at(event.position) - Vector2(0.5, 0.5))
		if end != to:
			to = end
			_moved = true
			_changed = true
			hud.play("tick", 1.0 + (to - from).length() * 0.05)
	elif event.is_action_pressed("ui_accept"):
		if _cursor == NOWHERE:
			_move_cursor(Vector2i.ZERO)
		elif from == NOWHERE:
			from = _cursor
			to = _cursor
			_changed = true
		else:
			choose(from, to)
	else:
		var by := Vector2i(
			int(event.is_action_pressed("ui_right", true)) - int(event.is_action_pressed("ui_left", true)),
			int(event.is_action_pressed("ui_down", true)) - int(event.is_action_pressed("ui_up", true)))
		if by != Vector2i.ZERO:
			_move_cursor(by)


func _move_cursor(by: Vector2i) -> void:
	_cursor = Vector2i.ZERO if _cursor == NOWHERE else (_cursor + by).clamp(Vector2i.ZERO, size - Vector2i.ONE)
	if from != NOWHERE:
		to = straight(from, Vector2(_cursor))
	_changed = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_finger = -1
		from = NOWHERE


# --- Where things are -------------------------------------------------------

func _by() -> float:
	return hud.fit(FIELD).size.x / FIELD.x


func _cell() -> float:
	return minf(FIELD.x / size.x, 100.0)


func _corner() -> Vector2:
	var lines := ceilf(spots.size() / 3.0)
	var spare := FIELD.y - size.y * _cell() - lines * LINE - 30.0
	return Vector2((FIELD.x - size.x * _cell()) / 2.0, clampf(spare / 2.0, 0.0, 60.0))


func _middle(cell: Vector2i) -> Vector2:
	return _corner() + (Vector2(cell) + Vector2(0.5, 0.5)) * _cell()


func _board_at(at: Vector2) -> Vector2:
	return ((at - hud.fit(FIELD).position) / _by() - _corner()) / _cell()


func to_screen(at: Vector2) -> Vector2:
	return hud.fit(FIELD).position + at * _by()


# --- Drawing ----------------------------------------------------------------

func _draw_letters() -> void:
	_letters.draw_set_transform(hud.fit(FIELD).position, 0.0, Vector2(_by(), _by()))
	var font := 48 if _cell() > 80.0 else 42
	for cell: Vector2i in letters:
		_letters.draw_string(ThemeDB.fallback_font, _middle(cell) + Vector2(-50, font * 0.36), letters[cell],
			HORIZONTAL_ALIGNMENT_CENTER, 100, font)


func _draw() -> void:
	draw_set_transform(hud.fit(FIELD).position, 0.0, Vector2(_by(), _by()))
	var thick := _cell() * 0.78
	for i in found.size():
		var spot: Array = spots[found[i]]
		if i == found.size() - 1 and _shine > 0.0:
			_capsule(spot[0], spot[1], thick + 8.0, Ui.ACCENT)
			_capsule(spot[0], spot[1], thick - 6.0, Color.BLACK)
		else:
			# Two greys, so words that cross can be told apart.
			var grey := 0.24 if i % 2 == 0 else 0.36
			_capsule(spot[0], spot[1], thick, Color(grey, grey, grey))
	if _show_left > 0.0:
		Shapes.ring(self, _middle(_show_at), _cell() * 0.46, 0.15, Ui.ACCENT)
	if from != NOWHERE:
		_capsule(from, to, thick + 6.0, Ui.ACCENT)
		_capsule(from, to, thick - 8.0, Color.BLACK)
	if _cursor != NOWHERE:
		Shapes.ring(self, _middle(_cursor), _cell() * 0.44, 0.1, Color.WHITE)
	_draw_list()
	draw_set_transform(Vector2.ZERO)


func _capsule(start: Vector2i, end: Vector2i, thick: float, color: Color) -> void:
	Shapes.disc(self, _middle(start), thick / 2.0, color)
	if start != end:
		Shapes.disc(self, _middle(end), thick / 2.0, color)
		draw_line(_middle(start), _middle(end), color, thick, true)


func _draw_list() -> void:
	var words := spots.keys()
	words.sort()
	var top := _corner().y + size.y * _cell() + 30.0
	for i in words.size():
		var middle := Vector2(FIELD.x * (i % 3 * 2 + 1) / 6.0, top + floorf(i / 3.0) * LINE + 32.0)
		var done: bool = words[i] in found
		draw_string(ThemeDB.fallback_font, middle - Vector2(110, 0), words[i], HORIZONTAL_ALIGNMENT_CENTER, 220, 32,
			Color(0.5, 0.5, 0.5) if done else Color.WHITE)
		if done:
			var wide := ThemeDB.fallback_font.get_string_size(words[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x / 2.0 + 6.0
			draw_line(middle - Vector2(wide, 11), middle + Vector2(wide, -11), Color.WHITE, 4.0)
