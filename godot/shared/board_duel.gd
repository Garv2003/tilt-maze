extends Node2D
## What the board games in the Versus tray share: whose turn it is, the computer
## player, two people on one device, undo, the two name plates and input.
## Side 0 is the solid accent colour and side 1 a white ring, so the two never
## differ by colour alone.
##
## A game sets `rules` (see mind.gd, plus start(size, starter), result(pos) and
## LEVELS), calls open_duel() from _ready() and fills in the functions at the end.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Shapes := preload("res://shared/shapes.gd")
const Hud := preload("res://shared/hud.gd")
const Save := preload("res://shared/save.gd")
const Mind := preload("res://shared/mind.gd")

const NAMES := ["Easy", "Medium", "Hard"]
const CHOICES := ["Easy", "Medium", "Hard", "2 players"]
const BAR := 92.0
const PLATE := 100.0
const GAP := 18.0
const SLICE := 5000  # microseconds of thinking per frame
const PATIENCE := 3.0  # longest the computer thinks, in seconds
const LEAST := 0.6  # and shortest, so its move can be followed
const LOOK := 1.3  # time to see the final board

var rng := RandomNumberGenerator.new()
var hud := Hud.new()
var mind := Mind.new()
var rules: RefCounted
var pos: PackedInt64Array
var strength := 0
var duo := false
var starter := 0
var over := false
var last := -1  # last move made
var past: Array = []  # [position, last move] before each move
var wins := [0, 0]
var begun := false  # a person has moved, so the choice of rival is made
var slowest := 0  # microseconds, the longest slice so far

var spot := -1  # what the finger, mouse or cursor points at
var keys := false  # the arrow keys are in use
var board := Rect2()
var dirty := true

var _id := ""
var _name := ""
var _hint := ""
var _finger := -1
var _thinking := false
var _think := 0.0
var _note := 0.0
var _ending := 0.0
var _finished := false
var _climb := false
var _group := Rect2()
var _box := StyleBoxFlat.new()
var _font: Font
var _bar := -1  # button under the cursor
var _choices: Array[Button] = []
var _undo: Button


func open_duel(id: String, title: String, hint: String) -> void:
	Shapes.prepare(self)
	_id = id
	_name = title
	_hint = hint
	hud.setup(self, id, title, hint)
	_font = hud.title.get_theme_font(&"font")
	for i in CHOICES.size():
		_choices.append(_make_button(CHOICES[i], select.bind(i)))
	_undo = _make_button("Undo", undo)
	strength = clampi(Save.best(id), 0, 2)
	deal()
	refresh()


func _make_button(text: String, action: Callable) -> Button:
	var node := Ui.button(text, Ui.Kind.OUTLINE)
	node.focus_mode = Control.FOCUS_NONE
	node.custom_minimum_size = Vector2.ZERO
	node.add_theme_font_size_override("font_size", 30)
	node.pressed.connect(action)
	add_child(node)
	return node


## Another match. After a win the next strength is up, and the start alternates.
func restart() -> void:
	if _climb:
		strength = mini(strength + 1, 2)
	if _finished:
		starter = 1 - starter
	deal()


## 0 to 2 is a computer of that strength, 3 is two people.
func select(choice: int) -> void:
	hud.play("tap")
	duo = choice == 3
	if not duo:
		strength = choice
	starter = 0
	wins = [0, 0]
	deal()


func deal() -> void:
	pos = rules.start(3 if duo else strength, starter)
	past.clear()
	last = -1
	over = false
	begun = false
	_thinking = false
	_think = 0.0
	_finished = false
	_climb = false
	_finger = -1
	_bar = -1
	spot = -1
	hud.title.text = _name + (": 2 players" if duo else ": " + NAMES[strength])
	hud.show_hint(_hint, 9999.0)
	for i in 4:
		var on := i == (3 if duo else strength)
		Ui.style(_choices[i], Ui.Kind.PLAIN if on else Ui.Kind.OUTLINE)
	board = Rect2()
	settle()
	dealt()
	_announce()


func turn() -> int:
	return rules.turn(pos)


func is_human(side: int) -> bool:
	return side >= 0 and (duo or side == 0)


## A person may move now.
func can_act() -> bool:
	return not over and is_human(turn()) and not hud.is_open()


## Makes a legal move for whoever's turn it is.
func commit(move: int) -> void:
	settle()
	var before := pos
	var side := turn()
	past.append([pos, last])
	pos = rules.play(pos, move)
	last = move
	if is_human(side):
		begun = true
		hud.buzz()
	if not keys:
		spot = -1
	over = turn() < 0
	_ending = LOOK
	_thinking = false
	_think = 0.0
	_announce()
	played(before, move, side)


## Back to before this person's last move.
func undo() -> void:
	if past.is_empty() or _finished:
		return
	var back := past.size() - 1
	while back > 0 and not is_human(rules.turn(past[back][0])):
		back -= 1
	if not is_human(rules.turn(past[back][0])):
		return
	pos = past[back][0]
	last = past[back][1]
	past.resize(back)
	over = false
	_thinking = false
	_think = 0.0
	settle()
	hud.play("tick", 0.8)
	_announce()


func side_name(side: int) -> String:
	if duo:
		return "Player %d" % (side + 1)
	return "You" if side == 0 else "Computer"


## A short remark in place of whose turn it is.
func say(text: String, seconds := 1.4) -> void:
	hud.score(text)
	_note = seconds


func _announce() -> void:
	_note = 0.0
	var side := turn()
	if side < 0:
		hud.message.text = _outcome()
	elif duo:
		hud.message.text = "Player %d" % (side + 1)
	else:
		hud.message.text = "Your turn" if side == 0 else "Thinking"
	dirty = true
	turned()


func advance(delta: float) -> void:
	if _note > 0.0:
		_note -= delta
		if _note <= 0.0:
			_announce()
	if busy():
		dirty = true
		animate(delta)
	if over:
		if not busy() and not _finished:
			_ending -= delta
			if _ending <= 0.0:
				_finish()
	elif not is_human(turn()):
		_think += delta
		if not _thinking:
			_thinking = true
			mind.begin(rules, pos, rules.LEVELS[strength], rng)
		if not mind.done:
			var began := Time.get_ticks_usec()
			mind.run(SLICE)
			slowest = maxi(slowest, Time.get_ticks_usec() - began)
		if (mind.done or _think > PATIENCE) and _think > LEAST and not busy():
			commit(mind.choice())


func _finish() -> void:
	_finished = true
	var winner: int = rules.result(pos)
	var lines: Array[String] = []
	if score_line() != "":
		lines.append(score_line())
	if winner < 2:
		wins[winner] += 1
		queue_redraw()
	if not duo and winner == 0:
		Save.submit(_id, strength + 1)
		_climb = strength < 2
		lines.append("Next: %s" % NAMES[strength + 1] if _climb else "You beat the best!")
	hud.finish_match(_outcome(), "\n".join(lines), not duo and winner == 1)


func _outcome() -> String:
	var winner: int = rules.result(pos)
	if winner == 2:
		return "A draw"
	return "%s %s" % [side_name(winner), "win!" if not duo and winner == 0 else "wins"]


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


## The plates, the board and the buttons stay together, centred on the screen.
func refresh() -> void:
	var room := hud.area()
	var shape := proportions()
	var tall := room.size.y - PLATE - BAR - GAP * 2.0
	var size := shape * minf(room.size.x / shape.x, tall / shape.y)
	var height := size.y + PLATE + BAR + GAP * 2.0
	var middle := room.get_center().x
	var top := room.get_center().y - height / 2.0
	var fresh := Rect2(Vector2(middle - size.x / 2.0, top + PLATE + GAP), size)
	var wide := minf(room.size.x, 760.0)
	_group = Rect2(middle - wide / 2.0, top, wide, height)
	for i in 4:
		var each := (wide - 36.0) / 4.0
		_choices[i].visible = not begun
		_choices[i].position = Vector2(_group.position.x + i * (each + 12.0), _group.end.y - BAR)
		_choices[i].size = Vector2(each, BAR)
	_undo.visible = begun
	_undo.size = Vector2(260.0, BAR)
	_undo.position = Vector2(middle - 130.0, _group.end.y - BAR)
	if fresh != board or dirty:
		board = fresh
		dirty = false
		queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and _finger == -1:
			_finger = event.index
			keys = false
			_bar = -1
			_point(spot_at(event.position))
			if can_act() and spot >= 0:
				pressed(spot)
		elif not event.pressed and event.index == _finger:
			_finger = -1
			var at := spot_at(event.position)
			_point(-1)
			if at >= 0 and can_act():
				choose(at)
	elif event is InputEventScreenDrag:
		if event.index == _finger:
			_point(spot_at(event.position))
	elif event is InputEventMouseMotion:
		# A real mouse shows the preview without a press.
		if event.device != InputEvent.DEVICE_ID_EMULATION and event.button_mask == 0:
			keys = false
			_point(spot_at(event.position))
	elif event is InputEventKey and event.pressed and event.keycode in [KEY_Z, KEY_BACKSPACE]:
		undo()
	elif event.is_action_pressed("ui_accept"):
		if _bar >= 0:
			var button := _choices[_bar] if not begun else _undo
			_bar = -1
			dirty = true
			button.pressed.emit()
		elif keys and spot >= 0 and can_act():
			pressed(spot)
			choose(spot)
		else:
			_arrow(Vector2i.ZERO)
	else:
		for way in [["ui_left", Vector2i.LEFT], ["ui_right", Vector2i.RIGHT], ["ui_up", Vector2i.UP], ["ui_down", Vector2i.DOWN]]:
			if event.is_action_pressed(way[0], true):
				_arrow(way[1])


## Arrows move over the board, and down past its edge to the buttons.
func _arrow(way: Vector2i) -> void:
	dirty = true
	if not keys or spot < 0:
		keys = true
		_point(first_spot())
	elif _bar >= 0:
		if way == Vector2i.UP:
			_bar = -1
		elif not begun:
			_bar = clampi(_bar + way.x, 0, 3)
	else:
		var to := arrow(spot, way)
		if to == spot and way == Vector2i.DOWN:
			_bar = 0
		else:
			_point(to)


func _point(at: int) -> void:
	if at != spot:
		spot = at
		dirty = true


# Drawing

func _draw() -> void:
	for side in 2:
		_draw_plate(side)
	draw_board()
	if _bar >= 0:
		var button := _choices[_bar] if not begun else _undo
		_box.draw_center = false
		_box.border_color = Ui.ACCENT
		_box.set_border_width_all(6)
		_box.set_corner_radius_all(30)
		draw_style_box(_box, Rect2(button.position, button.size).grow(9.0))


func _draw_plate(side: int) -> void:
	var wide := (_group.size.x - 16.0) / 2.0
	var rect := Rect2(_group.position + Vector2(side * (wide + 16.0), 0), Vector2(wide, PLATE))
	var on: bool = turn() == side or (over and rules.result(pos) == side)
	var edge := Ui.DIM
	if on:
		edge = Ui.ACCENT if side == 0 else Color.WHITE
	rounded(rect, Color.BLACK, 24.0, edge, 7 if on else 3)
	var ink := Color.WHITE if on else Color(0.68, 0.68, 0.68)
	draw_piece(side, rect.position + Vector2(52, PLATE / 2.0), 27.0)
	draw_string(_font, rect.position + Vector2(94, 46), side_name(side), HORIZONTAL_ALIGNMENT_LEFT, wide - 170.0, 29, ink)
	draw_string(_font, rect.position + Vector2(94, 77), plate_unit(), HORIZONTAL_ALIGNMENT_LEFT, wide - 170.0, 25, Color(0.68, 0.68, 0.68))
	draw_string(_font, rect.position + Vector2(wide - 92.0, PLATE / 2.0 + 18.0), str(plate_score(side)),
		HORIZONTAL_ALIGNMENT_RIGHT, 70.0, 48, ink)


## The two sides: a solid disc and a ring.
func draw_piece(side: int, at: Vector2, radius: float) -> void:
	if side == 0:
		Shapes.disc(self, at, radius, Ui.ACCENT)
	else:
		Shapes.ring(self, at, radius * 0.98, 0.35, Color.WHITE)


func rounded(rect: Rect2, fill: Color, radius: float, edge := Color.BLACK, width := 0) -> void:
	if fill.a >= 1.0 and (width <= 0 or edge.a >= 1.0):
		if width > 0:
			Shapes.bar(self, rect, radius, edge)
		Shapes.bar(self, rect.grow(-maxi(width, 0)), radius - maxi(width, 0), fill)
		return
	_box.draw_center = true
	_box.bg_color = fill
	_box.border_color = edge
	_box.set_border_width_all(width)
	_box.set_corner_radius_all(int(radius))
	draw_style_box(_box, rect)


func write(text: String, at: Vector2, size: int, ink := Color.WHITE) -> void:
	var drop := (_font.get_ascent(size) - _font.get_descent(size)) / 2.0
	draw_string(_font, at + Vector2(-150.0, drop), text, HORIZONTAL_ALIGNMENT_CENTER, 300.0, size, ink)


func draw_cursor(rect: Rect2) -> void:
	if keys and _bar < 0:
		draw_rect(rect, Color.BLACK, false, 16.0)
		draw_rect(rect, Ui.ACCENT, false, 7.0)


# For the game to fill in

## Width and height of the board, in any unit.
func proportions() -> Vector2:
	return Vector2.ONE


## A new match was dealt.
func dealt() -> void:
	pass


## The turn or the position changed: work out what to show.
func turned() -> void:
	pass


## A move was made: start its animation and sounds.
func played(_before: PackedInt64Array, _move: int, _side: int) -> void:
	pass


func busy() -> bool:
	return false


func animate(_delta: float) -> void:
	pass


## Jump to the end of any animation.
func settle() -> void:
	pass


## What lies under a point, or -1.
func spot_at(_point_on_screen: Vector2) -> int:
	return -1


func first_spot() -> int:
	return 0


## The next spot that way, or the same one at the edge.
func arrow(from: int, _way: Vector2i) -> int:
	return from


func pressed(_at: int) -> void:
	pass


## A person let go on a spot.
func choose(_at: int) -> void:
	pass


func plate_score(side: int) -> int:
	return wins[side]


## What the number on a plate counts.
func plate_unit() -> String:
	return "wins"


func score_line() -> String:
	return ""


func draw_board() -> void:
	pass
