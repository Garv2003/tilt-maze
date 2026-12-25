extends Node2D
## Inkling: the numbers say how many squares in a row are filled. Work out the
## picture. Every board can be solved by looking at one line at a time.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Save := preload("res://shared/save.gd")
const Logic := preload("res://games/inkling/logic.gd")

enum { BLANK, FILLED, CROSS }

const HOLD := 0.38
const BUTTONS := 104.0
const POP_TIME := 0.22
const REVEAL_TIME := 1.5
const LESSONS := [
	"5 MEANS FILL FIVE SQUARES IN A ROW",
	"THE GLOWING LINE CAN BE WORKED OUT NOW",
	"1 AND 1: TWO SQUARES WITH A GAP",
]

static var _boards: Array = []
static var _pictures := 0

var level := 1
var size := 5
var picture: Array[int] = []  # rows; bit x is column x
var cells := PackedByteArray()
var row_clues: Array = []
var column_clues: Array = []
var mistakes := 0
var hints := 0
var crossing := false  # the button that marks empty squares is on
var done := false
var cursor := Vector2i.ZERO

var hud := Hud.new()

var _name := ""
var _todo := 0
var _age := PackedFloat32Array()  # seconds since a cell changed
var _line := Vector2i(-1, -1)  # glowing line: x is 0 for a row, 1 for a column
var _wave := 0.0
var _moving := true
var _seen := Rect2()
var _show_cursor := false
var _finger := -1
var _down := Vector2i(-1, -1)
var _held := 0.0
var _brush := -1  # what a drag paints
var _axis := -1
var _run := 0
var _fill := _button("Fill", choose.bind(false))
var _cross := _button("Cross", choose.bind(true))
var _hint := _button("Hint", hint)


func _ready() -> void:
	hud.setup(self, "inkling", "INKLING")
	hud.next.connect(func() -> void: deal(level + 1))
	for button in [_fill, _cross, _hint]:
		hud.add_child(button)
	deal(Save.best("inkling") + 1)


func restart() -> void:
	deal(level)


static func boards() -> Array:
	if _boards.is_empty():
		_boards = Logic.read(FileAccess.get_file_as_string("res://games/inkling/pictures.txt"))
		_pictures = _boards.size()
		_boards.append_array(Logic.read(FileAccess.get_file_as_string("res://games/inkling/patterns.txt")))
	return _boards


## Name and rows of a level. After the last board the patterns come round
## again, turned a new way each time.
static func board(number: int) -> Array:
	var all := boards()
	if number <= all.size():
		return all[number - 1]
	var extra := number - all.size() - 1
	var loop := all.size() - _pictures
	var from: Array = all[_pictures + extra % loop]
	var turn := 1 + (extra / loop) % 3
	var rows: Array[int] = from[1].duplicate()
	if turn & 1:  # on its side
		var side: Array[int] = []
		for x in rows.size():
			side.append(Logic.column(rows, x))
		rows = side
	if turn & 2:
		rows.reverse()
		if turn & 1:
			for y in rows.size():
				var row := 0
				for x in rows.size():
					row |= (rows[y] >> x & 1) << (rows.size() - 1 - x)
				rows[y] = row
	return ["Pattern %d" % (number - _pictures), rows]


func deal(number: int) -> void:
	level = number
	var now := board(level)
	_name = now[0]
	picture = now[1]
	size = picture.size()
	cells.resize(size * size)
	cells.fill(BLANK)
	_age.resize(size * size)
	_age.fill(9.0)
	row_clues.clear()
	column_clues.clear()
	_todo = 0
	for i in size:
		row_clues.append(Logic.clue(picture[i], size))
		column_clues.append(Logic.clue(Logic.column(picture, i), size))
		for run in row_clues[i]:
			_todo += run
	mistakes = 0
	hints = 0
	done = false
	_wave = 0.0
	_line = Vector2i(-1, -1)
	_run = 0
	cursor = Vector2i.ZERO
	_let_go()
	choose(false)
	hud.title.text = "BOARD %d" % level
	hud.show_hint(LESSONS[level - 1] if level <= LESSONS.size() else "", 9999.0)
	# Lines with no number at all are plainly empty.
	for i in size:
		_close_line(0, i)
		_close_line(1, i)
	_guide()
	_count()


func choose(cross: bool) -> void:
	crossing = cross
	Ui.style(_fill, Ui.Kind.OUTLINE if cross else Ui.Kind.ACCENT)
	Ui.style(_cross, Ui.Kind.ACCENT if cross else Ui.Kind.OUTLINE)
	_moving = true


func wanted(at: Vector2i) -> bool:
	return picture[at.y] >> at.x & 1


func cell(at: Vector2i) -> int:
	return cells[at.y * size + at.x]


## Fills a square. A wrong one turns into a cross and counts as a mistake.
func fill(at: Vector2i) -> void:
	if done or cell(at) == FILLED:
		return
	if cell(at) == CROSS:
		_put(at, BLANK)
		hud.play("tick", 0.8)
		return
	if not wanted(at):
		mistakes += 1
		_run = 0
		_put(at, CROSS)
		hud.play("hit")
		hud.buzz(40)
		hud.shake(7)
		hud.burst(_middle(at), Color.WHITE, 8)
		hud.show_hint("THAT SQUARE STAYS EMPTY", 2.0)
		_close_line(0, at.y)
		_close_line(1, at.x)
		_guide()
		return
	_put(at, FILLED)
	_todo -= 1
	_run += 1
	hud.play("tap", 1.0 + (_run % 10) * 0.12)
	hud.buzz(8)
	if _todo == 0:
		_finish()
		return
	var closed := _close_line(0, at.y)
	if _close_line(1, at.x) or closed:
		hud.play("good", 1.0 + float(_lines_done()) / size)
	_guide()
	_count()


## Marks a square as empty, or takes the mark away.
func cross(at: Vector2i) -> void:
	if done or cell(at) == FILLED:
		return
	_put(at, BLANK if cell(at) == CROSS else CROSS)
	hud.play("tick")
	_guide()


func _put(at: Vector2i, what: int) -> void:
	cells[at.y * size + at.x] = what
	_age[at.y * size + at.x] = 0.0
	_moving = true


## What the player knows about a line, as bits.
func _bits(way: int, index: int, what: int) -> int:
	var bits := 0
	for i in size:
		if cell(Vector2i(i, index) if way == 0 else Vector2i(index, i)) == what:
			bits |= 1 << i
	return bits


func _truth(way: int, index: int) -> int:
	return picture[index] if way == 0 else Logic.column(picture, index)


func line_done(way: int, index: int) -> bool:
	return _bits(way, index, FILLED) == _truth(way, index)


func _lines_done() -> int:
	var count := 0
	for i in size:
		count += int(line_done(0, i)) + int(line_done(1, i))
	return count


## Crosses out the rest of a finished line. True if there was anything to do.
func _close_line(way: int, index: int) -> bool:
	if not line_done(way, index):
		return false
	for i in size:
		var at := Vector2i(i, index) if way == 0 else Vector2i(index, i)
		if cell(at) == BLANK:
			_put(at, CROSS)
	return true


func _finish() -> void:
	done = true
	_line = Vector2i(-1, -1)
	hud.message.text = _name
	hud.show_hint("")
	hud.play("great")
	hud.buzz(25)
	_let_go()


## Crosses the player put on squares that must be filled.
func _wrong_cross() -> Vector2i:
	for y in size:
		for x in size:
			if cell(Vector2i(x, y)) == CROSS and wanted(Vector2i(x, y)):
				return Vector2i(x, y)
	return Vector2i(-1, -1)


## The line with the most squares that can be worked out from it right now.
func ready_line() -> Vector2i:
	var best := Vector2i(-1, -1)
	var most := 0
	for way in 2:
		for i in size:
			var on := _bits(way, i, FILLED)
			var now := Logic.settle(row_clues[i] if way == 0 else column_clues[i], size, on, _bits(way, i, CROSS))
			if now.is_empty():
				continue
			var fresh := 0
			for bit in size:
				fresh += now[0] >> bit & 1
				fresh -= on >> bit & 1
			if fresh > most:
				most = fresh
				best = Vector2i(way, i)
	return best


## On the first boards the next useful line always glows.
func _guide() -> void:
	if done:
		return
	if level <= 2:
		_line = ready_line()
	elif _line.x >= 0:
		_line = Vector2i(-1, -1)
	_moving = true


## First points at a line that can be worked out, then fills one of its squares.
func hint() -> void:
	if done:
		return
	var wrong := _wrong_cross()
	if wrong.x >= 0:
		_put(wrong, BLANK)
		hud.play("tick", 0.7)
		hud.show_hint("THAT CROSS WAS WRONG", 3.0)
		return
	if _line.x < 0:
		_line = ready_line()
		if _line.x >= 0:
			hints += 1
			hud.play("tick", 1.4)
			hud.show_hint("LOOK AT THIS LINE", 4.0)
			_moving = true
			return
	if _line.x < 0:
		# Only empty squares can be worked out: show those.
		hints += 1
		for y in size:
			for x in size:
				if cell(Vector2i(x, y)) == BLANK and not wanted(Vector2i(x, y)):
					cross(Vector2i(x, y))
					return
		return
	var way := _line.x
	var index := _line.y
	var now := Logic.settle(row_clues[index] if way == 0 else column_clues[index], size, _bits(way, index, FILLED), _bits(way, index, CROSS))
	for i in size:
		var at := Vector2i(i, index) if way == 0 else Vector2i(index, i)
		if now[0] >> i & 1 and cell(at) == BLANK:
			fill(at)
			return


func _count() -> void:
	if not done:
		hud.message.text = "%d left" % _todo


func advance(delta: float) -> void:
	if _finger >= 0 and _brush < 0 and _down.x >= 0:
		_held += delta
		if _held >= HOLD:
			cross(_down)
			hud.buzz(20)
			_let_go()
	if _moving:
		for i in _age.size():
			_age[i] += delta
	if done and _wave < REVEAL_TIME:
		_wave += delta
		if _wave >= REVEAL_TIME:
			var detail := "NO MISTAKES" if mistakes == 0 else "1 MISTAKE" if mistakes == 1 else "%d mistakes" % mistakes
			if hints > 0:
				detail += "   %d hint%s" % [hints, "" if hints == 1 else "s"]
			hud.cleared(level, _name, Ui.sentence(detail))


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	var room := hud.area()
	if room != _seen:
		_seen = room
		_moving = true
		var wide := (room.size.x - 40.0) / 3.0
		for i in 3:
			var button: Button = [_fill, _cross, _hint][i]
			button.position = Vector2(room.position.x + i * (wide + 20.0), room.end.y - BUTTONS)
			button.size = Vector2(wide, BUTTONS)
	if not _moving:
		return
	queue_redraw()
	# Still once every pop and the reveal are over.
	_moving = done and _wave < REVEAL_TIME
	for age in _age:
		if age < POP_TIME:
			_moving = true
			break


# --- Input ---

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_show_cursor = false
		if event.pressed and _finger == -1:
			press(event.index, _cell_at(event.position))
		elif not event.pressed and event.index == _finger:
			release()
	elif event is InputEventScreenDrag and event.index == _finger:
		drag(_cell_at(event.position))
	elif event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and _cell_at(event.position).x >= 0:
			cross(_cell_at(event.position))
	elif event is InputEventKey and event.pressed and event.keycode == KEY_X:
		cross(cursor)
	elif event.is_action_pressed("ui_accept"):
		_show_cursor = true
		_moving = true
		apply(cursor)
	else:
		for step in [["ui_left", Vector2i.LEFT], ["ui_right", Vector2i.RIGHT], ["ui_up", Vector2i.UP], ["ui_down", Vector2i.DOWN]]:
			if event.is_action_pressed(step[0], true):
				_show_cursor = true
				_moving = true
				cursor = (cursor + step[1] + Vector2i(size, size)) % size


func apply(at: Vector2i) -> void:
	if crossing:
		cross(at)
	else:
		fill(at)


func press(finger: int, at: Vector2i) -> void:
	if done or at.x < 0:
		return
	_finger = finger
	_down = at
	_held = 0.0
	_brush = -1
	_moving = true


## Paints along one row or column. Squares already marked are left alone.
func drag(at: Vector2i) -> void:
	if _down.x < 0 or at.x < 0 or at == _down:
		return
	if _brush < 0:
		_axis = 0 if at.x != _down.x else 1
		_brush = CROSS if crossing else FILLED
		if cell(_down) == CROSS and crossing:
			_brush = BLANK
		_paint(_down)
	var to := Vector2i(at.x, _down.y) if _axis == 0 else Vector2i(_down.x, at.y)
	while _finger >= 0 and _down != to:
		_down += (to - _down).sign()
		_paint(_down)


func _paint(at: Vector2i) -> void:
	if _brush == BLANK:
		if cell(at) == CROSS:
			cross(at)
	elif cell(at) == BLANK:
		var before := mistakes
		if _brush == FILLED:
			fill(at)
		else:
			cross(at)
		if mistakes > before:
			_let_go()  # a slip must not run on


func release() -> void:
	var at := _down
	var tapped := _brush < 0 and at.x >= 0
	_let_go()
	if tapped:
		apply(at)


func _let_go() -> void:
	_finger = -1
	_down = Vector2i(-1, -1)
	_brush = -1
	_moving = true


# --- Drawing ---

## The squares, with room for the numbers on the left and above.
func grid() -> Rect2:
	var room := hud.area()
	room.size.y -= BUTTONS + 24.0
	var wide := 0
	var high := 0
	for i in size:
		wide = maxi(wide, row_clues[i].size())
		high = maxi(high, column_clues[i].size())
	var side := 0.0
	var ink := 0.0
	# Text needs at least 30 px, or half a square on roomy boards.
	for turn in 4:
		ink = maxf(30.0, side * 0.42)
		side = minf((room.size.x - wide * ink * 0.95 - 12.0) / size, (room.size.y - high * ink * 1.08 - 12.0) / size)
	var left := wide * ink * 0.95 + 12.0
	var top := high * ink * 1.08 + 12.0
	var all := Vector2(left, top) + Vector2(side, side) * size
	return Rect2(room.get_center() - all / 2.0 + Vector2(left, top), Vector2(side, side) * size)


func _cell_at(point: Vector2) -> Vector2i:
	var area := grid()
	if not area.has_point(point):
		return Vector2i(-1, -1)
	return Vector2i((point - area.position) / area.size * size).clampi(0, size - 1)


func _middle(at: Vector2i) -> Vector2:
	var area := grid()
	return area.position + (Vector2(at) + Vector2(0.5, 0.5)) * area.size.x / size


func _draw() -> void:
	var area := grid()
	var side := area.size.x / size
	var ink := int(maxf(30.0, side * 0.42))
	var finger := _down
	if finger.x >= 0:
		# Shows which row and column a finger is on, since it hides the square.
		var band := Color(0.2, 0.2, 0.2)
		draw_rect(Rect2(area.position.x, area.position.y + finger.y * side, area.size.x, side), band)
		draw_rect(Rect2(area.position.x + finger.x * side, area.position.y, side, area.size.y), band)
	var fade := clampf(_wave / 0.4, 0.0, 1.0)
	if not done:
		for i in size + 1:
			var thick := 4.0 if i % 5 == 0 or i == size else 2.0
			var tone := Color(0.62, 0.62, 0.62) if i % 5 == 0 or i == size else Ui.DIM
			draw_line(area.position + Vector2(i * side, 0), area.position + Vector2(i * side, area.size.y), tone, thick)
			draw_line(area.position + Vector2(0, i * side), area.position + Vector2(area.size.x, i * side), tone, thick)
	for y in size:
		for x in size:
			var what := cells[y * size + x]
			var pop := clampf(_age[y * size + x] / POP_TIME, 0.0, 1.0)
			var at := area.position + (Vector2(x, y) + Vector2(0.5, 0.5)) * side
			if what == FILLED:
				var wide := side * lerpf(0.4, 0.86, sin(pop * PI * 0.5) if pop < 1.0 else 1.0)
				var tone := Color.WHITE
				if done:
					# The picture takes the colour in a wave from the middle.
					var late := _wave - 0.1 - Vector2(x, y).distance_to(Vector2(size - 1, size - 1) / 2.0) * 0.07
					var t := clampf(late / 0.25, 0.0, 1.0)
					tone = Color.WHITE.lerp(Ui.ACCENT, t)
					wide = side * (lerpf(0.86, 1.01, t) + sin(t * PI) * 0.18)
				draw_rect(Rect2(at - Vector2(wide, wide) / 2.0, Vector2(wide, wide)), tone)
			elif what == CROSS and fade < 1.0:
				var arm := side * 0.17 * (1.0 + (1.0 - pop) * 0.8)
				var tone := Color(0.55, 0.55, 0.55, 1.0 - fade)
				draw_line(at - Vector2(arm, arm), at + Vector2(arm, arm), tone, 4.0)
				draw_line(at - Vector2(arm, -arm), at + Vector2(arm, -arm), tone, 4.0)
	if done:
		return
	for i in size:
		var tone := Color(0.42, 0.42, 0.42) if line_done(0, i) else Color.WHITE
		var runs: Array = row_clues[i]
		var at := area.position + Vector2(-12.0 - ink * 0.45, (i + 0.5) * side)
		for k in range(runs.size() - 1, -1, -1):
			_text(at, str(runs[k]), ink, tone)
			at.x -= ink * 0.95
		tone = Color(0.42, 0.42, 0.42) if line_done(1, i) else Color.WHITE
		runs = column_clues[i]
		at = area.position + Vector2((i + 0.5) * side, -10.0 - ink * 0.5)
		for k in range(runs.size() - 1, -1, -1):
			_text(at, str(runs[k]), ink, tone)
			at.y -= ink * 1.08
	if _line.x >= 0:
		var glow := Rect2(area.position + Vector2(0, _line.y * side), Vector2(area.size.x, side))
		if _line.x == 1:
			glow = Rect2(area.position + Vector2(_line.y * side, 0), Vector2(side, area.size.y))
		_frame(glow)
	if _show_cursor:
		_frame(Rect2(area.position + Vector2(cursor) * side, Vector2(side, side)).grow(-3.0))


func _frame(rect: Rect2) -> void:
	draw_rect(rect, Color.BLACK, false, 16.0)
	draw_rect(rect, Ui.ACCENT, false, 6.0)


func _text(at: Vector2, text: String, points: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	draw_string(font, at + Vector2(-wide / 2.0, points * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, points, color)


static func _button(text: String, action: Callable) -> Button:
	var node := Ui.button(text, Ui.Kind.OUTLINE)
	node.focus_mode = Control.FOCUS_NONE
	node.custom_minimum_size = Vector2.ZERO
	node.pressed.connect(action)
	return node
