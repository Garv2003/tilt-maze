extends Node2D
## Way Out: blocks only slide along their own length. Clear the column so the
## arrow bar can leave at the top.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Save := preload("res://shared/save.gd")

const SIDE := 6
const HINT := "SLIDE THE ARROW BAR OUT AT THE TOP"
const BAR := 96.0
const FRAME := 14.0

var level := 1
var par := 0
## Shortest solution as letters and steps, such as "B+2A-3". The bot uses it.
var answer := ""
var letters: Array[String] = []
var places: Array[int] = []
var down: Array[bool] = []
var lines: Array[int] = []
var long: Array[int] = []
var walls: Array[Vector2i] = []
var won := false
var hinted := false

var hud := Hud.new()

var _levels: Array = JSON.parse_string(FileAccess.get_file_as_string("res://games/way_out/levels.json"))
## Undo list: [block, place it came from]. Its length is the move count.
var _trail: Array = []
## Where every block stands before each step of the answer.
var _path: Array = []
var _shown: Array[float] = []  # places as drawn; they chase the real ones
var _ending := -1.0
var _finger := -1
var _held := -1
var _keys := false  # held with the keyboard rather than a finger
var _from := Vector2.ZERO
var _range := Vector2i.ZERO
var _cursor := Vector2i(2, 4)
var _show_cursor := false
var _board := Rect2()
var _moving := true
var _knocked := false
var _box := StyleBoxFlat.new()
var _undo := _make_button("Undo", undo)
var _hint := _make_button("Hint", hint)
var _reset := _make_button("Start over", restart)


func _ready() -> void:
	hud.setup(self, "way_out", "WAY OUT", HINT)
	hud.next.connect(func() -> void: deal(level + 1))
	deal(Save.best("way_out") + 1)
	refresh()


func restart() -> void:
	deal(level)


## The shipped yards in order. After the last one the harder half comes back,
## mirrored every other time round.
func deal(number: int) -> void:
	level = number
	var index := level - 1
	var mirror := false
	if index >= _levels.size():
		var half := _levels.size() / 2
		mirror = (index - _levels.size()) / half % 2 == 0
		index = half + (index - _levels.size()) % half
	var yard: String = _levels[index][0]
	answer = _levels[index][1]
	if mirror:
		yard = _mirrored(yard)
	letters.clear()
	places.clear()
	down.clear()
	lines.clear()
	long.clear()
	walls.clear()
	for i in yard.length():
		var letter := yard[i]
		if letter == "#":
			walls.append(Vector2i(i % SIDE, i / SIDE))
		if letter in [".", "#"] or letter in letters:
			continue
		var stands := yard.rfind(letter) - i >= SIDE
		letters.append(letter)
		down.append(stands)
		long.append(yard.count(letter))
		places.append(i / SIDE if stands else i % SIDE)
		lines.append(i % SIDE if stands else i / SIDE)
	if mirror:
		answer = _mirrored_answer()
	par = steps(answer).size()
	_path = [places.duplicate()]
	for step in steps(answer):
		var after: Array = _path[-1].duplicate()
		after[letters.find(step[0])] += step[1]
		_path.append(after)
	_shown.assign(places)
	_trail.clear()
	won = false
	hinted = false
	_ending = -1.0
	_let_go()
	_cursor = _cell(letters.find("A"))
	_moving = true
	hud.title.text = "LEVEL %d     GOAL: %d MOVES" % [level, par]
	hud.show_hint(HINT if level <= 3 else "", 9999.0)
	_count()


## Turns "B+2A-3" into [["B", 2], ["A", -3]].
static func steps(text: String) -> Array:
	var found := []
	for i in range(0, text.length(), 3):
		found.append([text[i], int(text.substr(i + 1, 2))])
	return found


func _mirrored(yard: String) -> String:
	var turned := ""
	for i in yard.length():
		turned += yard[i / SIDE * SIDE + SIDE - 1 - i % SIDE]
	return turned


func _mirrored_answer() -> String:
	var turned := ""
	for step in steps(answer):
		var by: int = step[1] if down[letters.find(step[0])] else -step[1]
		turned += step[0] + ("%+d" % by)
	return turned


func moves() -> int:
	return _trail.size()


## First and last place a block can slide to from where it stands.
func reach(block: int) -> Vector2i:
	var full := {}
	for wall in walls:
		full[wall] = true
	for other in letters.size():
		if other != block:
			for part in long[other]:
				full[_cell(other, part)] = true
	var low := places[block]
	while low > 0 and not full.has(_cell(block, low - 1 - places[block])):
		low -= 1
	var high := places[block]
	while high + long[block] < SIDE and not full.has(_cell(block, high + long[block] - places[block])):
		high += 1
	return Vector2i(low, high)


## Slides a block to a place. Sliding the same block again is still one move.
func slide(block: int, to: int) -> bool:
	var range := reach(block)
	to = clampi(to, range.x, range.y)
	if won or to == places[block]:
		return false
	if _trail.is_empty() or _trail[-1][0] != block:
		_trail.append([block, places[block]])
	elif _trail[-1][1] == to:
		_trail.pop_back()
	places[block] = to
	_moving = true
	_count()
	if letters[block] == "A" and to == 0:
		won = true
		_ending = 0.75
		_let_go()
		hud.play("great")
		hud.buzz(30)
		hud.burst(_point(lines[block] + 0.5, 0.0), Ui.ACCENT, 26)
	else:
		hud.play("tap", 1.0 + 0.05 * (block % 6))
		hud.buzz()
	return true


func undo() -> void:
	if won or _trail.is_empty():
		return
	var last: Array = _trail.pop_back()
	_let_go()
	places[last[0]] = last[1]
	_moving = true
	hud.play("tick", 0.8)
	_count()


## Makes the next right move. Off the known way, it first goes back to the
## last place that was on it; the start always is.
func hint() -> void:
	if won:
		return
	hinted = true
	var at := _path.rfind(places)
	if at >= 0:
		var step: Array = steps(answer)[at]
		var block := letters.find(step[0])
		_let_go()
		slide(block, places[block] + step[1])
		return
	while _path.rfind(places) < 0 and not _trail.is_empty():
		undo()
	hud.show_hint("BACK ON TRACK. HINT SHOWS THE NEXT MOVE", 4.0)


func _count() -> void:
	hud.message.text = "%d move%s" % [moves(), "" if moves() == 1 else "s"]


func _cell(block: int, part := 0) -> Vector2i:
	var at := places[block] + part
	return Vector2i(lines[block], at) if down[block] else Vector2i(at, lines[block])


func _block_at(cell: Vector2i) -> int:
	for block in letters.size():
		for part in long[block]:
			if _cell(block, part) == cell:
				return block
	return -1


func advance(delta: float) -> void:
	for block in letters.size():
		if block == _held and not _keys:
			continue
		var goal := float(places[block])
		if won and letters[block] == "A" and _shown[block] < 0.05:
			_shown[block] -= delta * (6.0 - _shown[block] * 3.0)
			_moving = true
		elif not is_equal_approx(_shown[block], goal):
			_shown[block] = move_toward(_shown[block], goal, delta * (4.0 + 16.0 * absf(goal - _shown[block])))
			_moving = true
	if _ending > 0.0:
		_ending -= delta
		if _ending <= 0.0:
			var headline := "SOLVED WITH HINTS" if hinted else "PERFECT" if moves() <= par else "GREAT" if moves() <= par * 1.4 + 1 else "SOLVED"
			hud.cleared(level, headline, "%d MOVES     GOAL %d" % [moves(), par])


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	var room := hud.area()
	var third := (minf(room.size.x, 700.0) - 28.0) / 3.0
	for i in 3:
		var button: Button = [_undo, _hint, _reset][i]
		button.size = Vector2(third, BAR)
		button.position = Vector2(room.get_center().x + (i - 1.5) * (third + 14.0) + 7.0, room.end.y - BAR)
	room.size.y -= BAR + 16.0
	# Room for the arrows above the gap.
	room = room.grow_side(SIDE_TOP, -44.0)
	var side := minf(room.size.x, room.size.y) - FRAME * 2.0
	var board := Rect2(room.get_center() - Vector2(side, side) / 2.0, Vector2(side, side))
	if board != _board or _moving:
		_board = board
		_moving = false
		queue_redraw()


func _point(x: float, y: float) -> Vector2:
	return _board.position + Vector2(x, y) * _board.size.x / SIDE


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and _finger == -1:
			_press(event.index, event.position)
		elif not event.pressed and event.index == _finger:
			_release()
	elif event is InputEventScreenDrag and event.index == _finger:
		_drag(event.position)
	elif event is InputEventKey and event.pressed and event.keycode in [KEY_Z, KEY_BACKSPACE]:
		undo()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_H:
		hint()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_R:
		restart()
	elif event.is_action_pressed("ui_accept"):
		_show_cursor = true
		_moving = true
		if _held >= 0:
			_let_go()
		elif _block_at(_cursor) >= 0:
			_held = _block_at(_cursor)
			_keys = true
			hud.play("tick")
	else:
		for way in [["ui_left", Vector2i.LEFT], ["ui_right", Vector2i.RIGHT], ["ui_up", Vector2i.UP], ["ui_down", Vector2i.DOWN]]:
			if event.is_action_pressed(way[0], true):
				_arrow(way[1])


## Arrows move the frame, or slide the block picked with Space.
func _arrow(way: Vector2i) -> void:
	if won:
		return
	_show_cursor = true
	_moving = true
	if _held < 0:
		_cursor = (_cursor + way + Vector2i(SIDE, SIDE)) % SIDE
		return
	var by := way.y if down[_held] else way.x
	if by != 0 and slide(_held, places[_held] + by) and _held >= 0:
		_cursor += way


func _press(finger: int, at: Vector2) -> void:
	_show_cursor = false
	_moving = true
	_let_go()
	if won:
		return
	var cell := Vector2i(((at - _board.position) / _board.size * SIDE).floor())
	var block := _block_at(cell)
	if block < 0:
		return
	_finger = finger
	_held = block
	_from = at
	_range = reach(block)
	_shown[block] = places[block]
	_knocked = false
	hud.play("tick")


func _drag(at: Vector2) -> void:
	var by := (at - _from) / _board.size * SIDE
	var want := places[_held] + (by.y if down[_held] else by.x)
	_shown[_held] = clampf(want, _range.x, _range.y)
	var bumped := absf(want - _shown[_held]) > 0.15
	if bumped and not _knocked and _shown[_held] != places[_held]:
		hud.play("hit", 1.6)
		hud.buzz()
	_knocked = bumped
	_moving = true
	if letters[_held] == "A" and _shown[_held] < 0.2:
		slide(_held, 0)


func _release() -> void:
	var block := _held
	var to := roundi(_shown[block]) if block >= 0 else 0
	_let_go()
	if block >= 0:
		slide(block, to)


func _let_go() -> void:
	_finger = -1
	_held = -1
	_keys = false
	_moving = true


func _draw() -> void:
	var cell := _board.size.x / SIDE
	var bar := letters.find("A")
	_draw_frame(cell, lines[bar])
	for y in SIDE:
		for x in SIDE:
			draw_circle(_point(x + 0.5, y + 0.5), 4.0, Ui.DIM)
	for wall in walls:
		var rect := Rect2(_point(wall.x, wall.y), Vector2(cell, cell)).grow(-cell * 0.05)
		_rounded(rect, Color(0.2, 0.2, 0.2), cell * 0.1)
		draw_line(rect.position + rect.size * 0.3, rect.end - rect.size * 0.3, Color.BLACK, 7.0)
		draw_line(rect.position + rect.size * Vector2(0.7, 0.3), rect.position + rect.size * Vector2(0.3, 0.7), Color.BLACK, 7.0)
	for block in letters.size():
		var at := Vector2(lines[block], _shown[block]) if down[block] else Vector2(_shown[block], lines[block])
		var size := Vector2(1, long[block]) if down[block] else Vector2(long[block], 1)
		var rect := Rect2(_point(at.x, at.y), size * cell).grow(-cell * 0.05)
		if block == _held:
			rect = rect.grow(cell * 0.025)
		var middle := rect.get_center()
		if block == bar:
			_rounded(rect, Ui.ACCENT, cell * 0.42)
			for i in 2:
				_arrow_head(middle + Vector2(0, (i - 0.5) * cell * 0.4), cell * 0.2, Color.BLACK, 9.0)
		else:
			_rounded(rect, Color.WHITE, cell * 0.14)
			# A groove shows which way it slides.
			var way := Vector2(0, 1) if down[block] else Vector2(1, 0)
			var groove := way * (long[block] * cell * 0.5 - cell * 0.32)
			draw_line(middle - groove, middle + groove, Color(0.72, 0.72, 0.72), 6.0)
	if _show_cursor:
		var frame := Rect2(_point(_cursor.x, _cursor.y), Vector2(cell, cell))
		var thick := 7.0 if _held < 0 else 13.0
		draw_rect(frame.grow(-12.0), Color.BLACK, false, thick + 12.0)
		draw_rect(frame.grow(-12.0), Ui.ACCENT, false, thick)


## The wall, open above the bar's column, with arrows showing the way.
func _draw_frame(cell: float, column: int) -> void:
	var out := _board.grow(FRAME / 2.0 + 2.0)
	var left := _point(column, 0).x - 4.0
	var right := left + cell + 8.0
	draw_polyline(PackedVector2Array([
		Vector2(left, out.position.y), out.position, Vector2(out.position.x, out.end.y),
		out.end, Vector2(out.end.x, out.position.y), Vector2(right, out.position.y),
	]), Color.WHITE, 8.0)
	draw_line(Vector2(left, out.position.y - 26.0), Vector2(left, out.position.y + 4.0), Color.WHITE, 8.0)
	draw_line(Vector2(right, out.position.y - 26.0), Vector2(right, out.position.y + 4.0), Color.WHITE, 8.0)
	for i in 2:
		_arrow_head(Vector2((left + right) / 2.0, out.position.y - 12.0 - i * 24.0), 20.0, Ui.ACCENT, 7.0)


func _arrow_head(at: Vector2, size: float, color: Color, thick: float) -> void:
	draw_polyline(PackedVector2Array([at + Vector2(-size, size * 0.4), at + Vector2(0, -size * 0.4), at + Vector2(size, size * 0.4)]), color, thick, true)


func _rounded(rect: Rect2, color: Color, radius: float) -> void:
	_box.bg_color = color
	_box.set_corner_radius_all(int(radius))
	draw_style_box(_box, rect)


func _make_button(text: String, action: Callable) -> Button:
	var node := Ui.button(text, Ui.Kind.OUTLINE)
	node.focus_mode = Control.FOCUS_NONE
	node.custom_minimum_size = Vector2.ZERO
	node.pressed.connect(action)
	add_child(node)
	return node
