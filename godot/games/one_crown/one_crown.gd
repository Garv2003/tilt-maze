extends Node2D
## One Crown Each: one crown in every row, every column and every fenced area,
## and no two may touch, not even at a corner. Tap once for a cross, twice for
## a crown. Dragging draws crosses.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Shapes := preload("res://shared/shapes.gd")
const Save := preload("res://shared/save.gd")
const Logic := preload("res://games/one_crown/logic.gd")

enum { EMPTY, CROSS, CROWN }
const HINT := "TAP FOR A CROSS, TWICE FOR A CROWN"
const RULES := ["TAP FOR A CROSS, TWICE FOR A CROWN", "ONE IN EVERY ROW, COLUMN AND AREA", "CROWNS NEVER TOUCH, NOT EVEN AT CORNERS"]
const BAR := 96.0
const CROWN_SHAPE := [Vector2(-0.8, 0.62), Vector2(-0.92, -0.5), Vector2(-0.42, 0.0), Vector2(0, -0.78), Vector2(0.42, 0.0), Vector2(0.92, -0.5), Vector2(0.8, 0.62)]

static var _boards: PackedStringArray

var level := 1
var wide := 5
var areas := PackedInt32Array()
var answer := PackedInt32Array()  # column of the crown in each row
var marks := PackedByteArray()
var won := false
var hinted := 0

var hud := Hud.new()

var _trail: Array = []  # marks before each move
var _shades := PackedByteArray()
var _dots := PackedByteArray()  # squares a crown rules out
var _wrong := PackedByteArray()  # crowns that break a rule
var _shown := {}  # the step a hint explains
var _fresh := {}  # square -> seconds since its crown came
var _finger := -1
var _from := -1
var _brush := -1  # what a drag draws, -1 before it starts
var _last := -1
var _cursor := Vector2i.ZERO
var _show_cursor := false
var _ending := -1.0
var _board := Rect2()
var _moving := true
var _undo := _make_button("Undo", undo)
var _hint := _make_button("Hint", hint)
var _reset := _make_button("Start over", clear)


static func boards() -> PackedStringArray:
	if _boards.is_empty():
		_boards = FileAccess.get_file_as_string("res://games/one_crown/boards.txt").split("\n", false)
	return _boards


## The shipped boards in order. After the last one the harder half comes back,
## turned and mirrored in seven other ways.
static func board(number: int) -> PackedInt32Array:
	var all := boards()
	var index := number - 1
	var turn := 0
	if index >= all.size():
		var half := all.size() / 2
		turn = 1 + (index - all.size()) / half % 7
		index = half + (index - all.size()) % half
	var text := all[index].get_slice(" ", 1)
	var side := int(sqrt(text.length()))
	var made := PackedInt32Array()
	for y in side:
		for x in side:
			var at := Vector2i(x, y)
			if turn & 1:
				at.x = side - 1 - at.x
			if turn & 2:
				at.y = side - 1 - at.y
			if turn & 4:
				at = Vector2i(at.y, at.x)
			made.append(text.unicode_at(at.y * side + at.x) - 97)
	return made


func _ready() -> void:
	Shapes.prepare(self)
	hud.setup(self, "one_crown", "ONE CROWN EACH", HINT)
	hud.next.connect(func() -> void: deal(level + 1))
	deal(Save.best("one_crown") + 1)
	refresh()


func restart() -> void:
	deal(level)


func deal(number: int) -> void:
	level = number
	areas = board(level)
	wide = int(sqrt(areas.size()))
	answer = Logic.answers(areas, wide, 1)[0]
	marks.resize(areas.size())
	marks.fill(EMPTY)
	won = false
	hinted = 0
	_trail.clear()
	_fresh.clear()
	_shown = {}
	_finger = -1
	_ending = -1.0
	_cursor = Vector2i(wide / 2, wide / 2)
	_shade()
	hud.title.text = "BOARD %d" % level
	hud.show_hint(RULES[level - 1] if level <= 3 else "DRAG TO DRAW CROSSES" if level == 4 else "", 9999.0)
	_changed()


## Neighbouring areas get different greys.
func _shade() -> void:
	_shades.resize(wide)
	_shades.fill(9)
	for area in wide:
		var used := []
		for cell in areas.size():
			if areas[cell] == area:
				for other in Logic._beside(cell, wide):
					if areas[other] != area:
						used.append(_shades[areas[other]])
		var shade := 0
		while shade in used:
			shade += 1
		_shades[area] = shade


func crowns() -> Array:
	return range(marks.size()).filter(func(cell: int) -> bool: return marks[cell] == CROWN)


func _changed() -> void:
	var placed := crowns()
	_dots.resize(marks.size())
	_dots.fill(0)
	_wrong.resize(marks.size())
	_wrong.fill(0)
	for crown: int in placed:
		for cell: int in Logic.seen_from(crown, areas, wide):
			_dots[cell] = 1
			if marks[cell] == CROWN:
				_wrong[cell] = 1
	hud.message.text = "%d of %d crowns" % [placed.size(), wide]
	if placed.size() == wide and not _wrong.has(1) and not won:
		won = true
		_ending = 0.8
		_finger = -1
		hud.play("great", 1.1)
		hud.buzz(30)
		for crown: int in placed:
			_fresh[crown] = 0.0
			hud.burst(_centre(crown), Ui.ACCENT, 8)
	_moving = true


func _keep() -> void:
	_trail.append(marks.duplicate())
	_shown = {}


## One tap: nothing, cross, crown, nothing.
func tap(cell: int) -> void:
	if won:
		return
	_keep()
	put(cell, (marks[cell] + 1) % 3)


func put(cell: int, what: int) -> void:
	marks[cell] = what
	_changed()
	if what == CROWN:
		_fresh[cell] = 0.0
		if _wrong[cell]:
			hud.play("hit", 0.9)
			hud.show_hint("These two crowns do not go together", 3.0)
		elif not won:
			hud.play("good", 0.9 + crowns().size() * 0.07)
		hud.buzz(15)
	else:
		hud.play("tick", 1.2 if what == CROSS else 0.8)
		hud.buzz()


func undo() -> void:
	if won or _trail.is_empty():
		return
	marks = _trail.pop_back()
	_shown = {}
	hud.play("tick", 0.8)
	hud.show_hint("", 0.0)
	_changed()


func clear() -> void:
	if won or marks.count(EMPTY) == marks.size():
		return
	_keep()
	marks.fill(EMPTY)
	hud.play("whoosh", 0.8)
	_changed()


## The first press shows the next certain step and why, the second does it.
func hint() -> void:
	if won:
		return
	if not _shown.is_empty():
		var step := _shown
		_keep()
		for cell: int in step.out:
			marks[cell] = CROSS if step.kind >= 0 else EMPTY
		if step.crown >= 0:
			put(step.crown, CROWN)
		else:
			hud.play("tap", 1.2)
			_changed()
		hud.show_hint("", 0.0)
		return
	hinted += 1
	_shown = _next()
	hud.play("tick", 1.3)
	hud.show_hint(_shown.text, 9999.0)
	_moving = true


## A mistake comes first; reasoning from it would go wrong.
func _next() -> Dictionary:
	var open := PackedByteArray()
	for cell in marks.size():
		var right := answer[cell / wide] == cell % wide
		if marks[cell] == CROWN and not right:
			return {"kind": -1, "crown": -1, "out": [cell], "why": [], "text": "This crown cannot stay here"}
		if marks[cell] == CROSS and right:
			return {"kind": -1, "crown": -1, "out": [cell], "why": [], "text": "This cross is not certain"}
		open.append(int(marks[cell] == EMPTY and not _dots[cell]))
	return Logic.next_step(areas, wide, open, crowns())


func advance(delta: float) -> void:
	for cell: int in _fresh.keys():
		_fresh[cell] += delta
		_moving = true
		if _fresh[cell] > 0.25:
			_fresh.erase(cell)
	if _ending > 0.0:
		_ending -= delta
		if _ending <= 0.0:
			hud.cleared(level, "ALL CROWNED", "No hints used" if hinted == 0 else "%d hint%s" % [hinted, "" if hinted == 1 else "s"])


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	var space := hud.area()
	var third := (minf(space.size.x, 700.0) - 28.0) / 3.0
	for i in 3:
		var button: Button = [_undo, _hint, _reset][i]
		button.size = Vector2(third, BAR)
		button.position = Vector2(space.get_center().x + (i - 1.5) * (third + 14.0) + 7.0, space.end.y - BAR)
	space = space.grow_side(SIDE_BOTTOM, -BAR - 24.0).grow(-4.0)
	var side := minf(minf(space.size.x, space.size.y), wide * 124.0)
	var rect := Rect2(space.get_center() - Vector2(side, side) / 2.0, Vector2(side, side))
	if rect != _board or _moving:
		_board = rect
		_moving = false
		queue_redraw()


func _square(cell: int) -> Rect2:
	var side := _board.size.x / wide
	return Rect2(_board.position + Vector2(cell % wide, cell / wide) * side, Vector2(side, side))


func _centre(cell: int) -> Vector2:
	return _square(cell).get_center()


func _cell_at(point: Vector2) -> int:
	if not _board.has_point(point):
		return -1
	var at := Vector2i((point - _board.position) / _board.size * wide).clampi(0, wide - 1)
	return at.y * wide + at.x


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_show_cursor = false
		_moving = true
		if event.pressed and _finger == -1 and not won:
			_from = _cell_at(event.position)
			if _from >= 0:
				_finger = event.index
				_brush = -1
				_last = _from
		elif not event.pressed and event.index == _finger:
			_finger = -1
			if _brush < 0:
				tap(_from)
	elif event is InputEventScreenDrag and event.index == _finger:
		_drag(_cell_at(event.position), event.position)
	elif event is InputEventKey and event.pressed and event.keycode in [KEY_Z, KEY_BACKSPACE]:
		undo()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_H:
		hint()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R:
		clear()
	elif event.is_action_pressed("ui_accept"):
		_show_cursor = true
		tap(_cursor.y * wide + _cursor.x)
	else:
		for way in [["ui_left", Vector2i.LEFT], ["ui_right", Vector2i.RIGHT], ["ui_up", Vector2i.UP], ["ui_down", Vector2i.DOWN]]:
			if event.is_action_pressed(way[0], true):
				_cursor = (_cursor + way[1] + Vector2i(wide, wide)) % wide
				_show_cursor = true
				_moving = true


## Draws crosses over empty squares, or wipes them when it starts on one. A
## finger that only trembles over an edge is still a tap.
func _drag(cell: int, point: Vector2) -> void:
	if cell < 0 or cell == _last:
		return
	if _brush < 0:
		if point.distance_to(_centre(_from)) < _board.size.x / wide * 0.7:
			return
		_keep()
		_brush = EMPTY if marks[_from] == CROSS else CROSS
		_paint(_from)
	_last = cell
	_paint(cell)


func _paint(cell: int) -> void:
	if marks[cell] != CROWN and marks[cell] != _brush:
		put(cell, _brush)


func _draw() -> void:
	var side := _board.size.x / wide
	for cell in areas.size():
		draw_rect(_square(cell), Color.WHITE * [0.07, 0.17, 0.27, 0.36, 0.44, 0.5][_shades[areas[cell]]] + Color(0, 0, 0, 1))
	for i in range(1, wide):
		draw_rect(Rect2(_board.position + Vector2(i * side - 1.0, 0), Vector2(2, side * wide)), Color.BLACK)
		draw_rect(Rect2(_board.position + Vector2(0, i * side - 1.0), Vector2(side * wide, 2)), Color.BLACK)
	# Fences between areas and round the board.
	for cell in areas.size():
		var rect := _square(cell)
		if cell % wide < wide - 1 and areas[cell] != areas[cell + 1]:
			draw_rect(Rect2(rect.end.x - 3.0, rect.position.y - 3.0, 6.0, side + 6.0), Color.WHITE)
		if cell + wide < areas.size() and areas[cell] != areas[cell + wide]:
			draw_rect(Rect2(rect.position.x - 3.0, rect.end.y - 3.0, side + 6.0, 6.0), Color.WHITE)
	draw_rect(_board, Color.WHITE, false, 7.0)
	if not _shown.is_empty():
		for cell: int in _shown.why:
			draw_rect(_square(cell).grow(-side * 0.09), Color.WHITE, false, 4.0)
		for cell: int in _shown.out + ([_shown.crown] if _shown.crown >= 0 else []):
			draw_rect(_square(cell).grow(-side * 0.1), Color.BLACK, false, 13.0)
			draw_rect(_square(cell).grow(-side * 0.1), Ui.ACCENT, false, 7.0)
	for cell in marks.size():
		if marks[cell] == EMPTY and _dots[cell]:
			Shapes.disc(self, _centre(cell), side * 0.06, Color(0.6, 0.6, 0.6))
	var lines := PackedVector2Array()
	for cell in marks.size():
		if marks[cell] == CROSS:
			var at := _centre(cell)
			var arm := side * 0.17
			lines.append_array([at - Vector2(arm, arm), at + Vector2(arm, arm), at + Vector2(arm, -arm), at - Vector2(arm, -arm)])
	if not lines.is_empty():
		draw_multiline(lines, Color(0.85, 0.85, 0.85), maxf(5.0, side * 0.07))
	for cell in marks.size():
		if marks[cell] == CROWN:
			_draw_crown(cell, side)
	if _show_cursor:
		var frame := _square(_cursor.y * wide + _cursor.x).grow(-5.0)
		draw_rect(frame, Color.BLACK, false, 12.0)
		draw_rect(frame, Ui.ACCENT, false, 6.0)


## A crown that breaks a rule is only an outline on white.
func _draw_crown(cell: int, side: float) -> void:
	var size := side * 0.32
	if _fresh.has(cell):
		size *= 1.0 + 0.35 * sin(_fresh[cell] / 0.25 * PI)
	if _wrong[cell]:
		Shapes.tile(self, _centre(cell), side * 0.86, 0.2, Color.WHITE)
	for layer in 2:
		var shape := PackedVector2Array()
		for corner: Vector2 in CROWN_SHAPE:
			shape.append(_centre(cell) + corner * size)
		if layer == 0:
			shape.append(shape[0])
			shape.append(shape[1])
			draw_polyline(shape, Color.BLACK, side * 0.12)
		else:
			draw_colored_polygon(shape, Color.WHITE if _wrong[cell] else Ui.ACCENT)


func _make_button(text: String, action: Callable) -> Button:
	var node := Ui.button(text, Ui.Kind.OUTLINE)
	node.focus_mode = Control.FOCUS_NONE
	node.custom_minimum_size = Vector2.ZERO
	node.pressed.connect(action)
	add_child(node)
	return node
