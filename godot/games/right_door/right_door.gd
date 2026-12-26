extends Node2D
## Right Door: slide the blocks around a crowded room. Each one leaves only
## by the door with its own sign, and only where the gap is wide enough.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Shapes := preload("res://shared/shapes.gd")
const Save := preload("res://shared/save.gd")
const Signs := preload("res://shared/signs.gd")
const Joined := preload("res://shared/joined.gd")
const Room := preload("res://games/right_door/room.gd")

const HINT := "SLIDE EACH BLOCK TO ITS OWN SIGN"
const BAR := 96.0
const WALL := 46.0
const LEAVE := 0.26

var level := 1
var par := 0
var room := Room.new()
var places := PackedInt32Array()
var answer: Array = []  # [block, place], leaving when a door is there
var won := false
var hinted := false

var hud := Hud.new()

var _levels: Array = JSON.parse_string(FileAccess.get_file_as_string("res://games/right_door/levels.json"))
var _trail: Array = []  # places before each move
var _path: Array = []  # places before each step of the answer
var _shown: Array[Vector2] = []  # corners as drawn; they chase the real ones
var _leaving: Array = []  # [block, corner, side, seconds]
var _held := -1
var _finger := -1
var _keys := false
var _from := Vector2.ZERO
var _start := Vector2i.ZERO  # where the held block was picked up
var _before := PackedInt32Array()
var _lean := Vector2.ZERO  # how far the finger pulls past the square
var _cursor := 0  # block picked with the keyboard
var _show_cursor := false
var _knocked := false
var _ending := -1.0
var _board := Rect2()
var _moving := true
var _undo := _make_button("Undo", undo)
var _hint := _make_button("Hint", hint)
var _reset := _make_button("Start over", restart)


func _ready() -> void:
	Shapes.prepare(self)
	hud.setup(self, "right_door", "RIGHT DOOR", HINT)
	hud.next.connect(func() -> void: deal(level + 1))
	deal(Save.best("right_door") + 1)
	refresh()


func restart() -> void:
	deal(level)


## The shipped rooms in order. After the last one the harder half comes back
## with other signs.
func deal(number: int) -> void:
	level = number
	var index := level - 1
	if index >= _levels.size():
		var half := _levels.size() / 2
		index = half + (index - _levels.size()) % half
	places = room.read(_levels[index][0])
	for thing in room.blocks + room.doors:
		thing.sign = (thing.sign + level) % Signs.COUNT
	answer.clear()
	_path.clear()
	var now := places.duplicate()
	for step in _levels[index][1]:
		answer.append([int(step[0]), int(step[1])])
		_path.append(now.duplicate())
		var block: int = answer[-1][0]
		now[block] = answer[-1][1]
		if room.door_for(block, now[block], room.filled(now, block)) >= 0:
			now[block] = Room.GONE
	par = answer.size()
	_trail.clear()
	_leaving.clear()
	won = false
	hinted = false
	_ending = -1.0
	_held = -1
	_finger = -1
	_cursor = 0
	_settle()
	hud.title.text = "LEVEL %d     GOAL: %d MOVES" % [level, par]
	hud.show_hint(HINT if level <= 3 else "", 9999.0)
	_count()


func _settle() -> void:
	_shown.clear()
	for place in places:
		_shown.append(Vector2(Room.corner(maxi(place, 0))))
	_moving = true


func moves() -> int:
	return _trail.size()


func _count() -> void:
	hud.message.text = "%d move%s" % [moves(), "" if moves() == 1 else "s"]
	_moving = true


## Slides a block to a place it can reach. It leaves if its door is there.
func slide(block: int, place: int) -> bool:
	if won or places[block] == Room.GONE or not room.reach(places, block).has(place):
		return false
	_before = places.duplicate()
	places[block] = place
	return _dropped(block)


## After a move: counts it and opens the door. False when nothing changed.
func _dropped(block: int) -> bool:
	var door := room.door_for(block, places[block], room.filled(places, block))
	if door < 0 and places == _before:
		return false
	_trail.append(_before)
	if door >= 0:
		_leaving.append([block, _shown[block], room.doors[door].side, 0.0])
		places[block] = Room.GONE
		var left := places.size() - places.count(Room.GONE)
		won = left == 0
		hud.play("great" if won else "good", 0.9 + (places.size() - left) * 0.08)
		hud.buzz(25)
		if won:
			_ending = 0.75
	else:
		hud.play("tap", 1.0)
		hud.buzz()
	_count()
	return true


func undo() -> void:
	if won or _trail.is_empty():
		return
	_let_go()
	places = _trail.pop_back()
	_leaving.clear()
	_settle()
	hud.play("tick", 0.8)
	_count()


## Makes the next right move. Off the known way it first goes back to the
## last place that was on it; the start always is.
func hint() -> void:
	if won:
		return
	_let_go()
	hinted = true
	var at := _path.rfind(places)
	if at >= 0:
		slide(answer[at][0], answer[at][1])
		return
	while _path.rfind(places) < 0 and not _trail.is_empty():
		undo()
	hud.show_hint("BACK ON TRACK. HINT SHOWS THE NEXT MOVE", 4.0)


func advance(delta: float) -> void:
	for block in places.size():
		if places[block] == Room.GONE:
			continue
		var goal := Vector2(Room.corner(places[block]))
		if block == _held:
			goal += _lean
		if not _shown[block].is_equal_approx(goal):
			# Along the grid, so it does not seem to cut through others.
			_shown[block] = _shown[block].move_toward(goal, delta * (8.0 + 26.0 * _shown[block].distance_to(goal)))
			_moving = true
	for i in range(_leaving.size() - 1, -1, -1):
		var one: Array = _leaving[i]
		one[3] += delta
		_moving = true
		if one[3] >= LEAVE:
			hud.burst(_point(one[1] + Vector2(room.blocks[one[0]].size) / 2.0 + Vector2(Room.WAYS[one[2]]) * 1.2), Ui.ACCENT, 14)
			_leaving.remove_at(i)
	if _ending > 0.0:
		_ending -= delta
		if _ending <= 0.0:
			var headline := "SOLVED WITH HINTS" if hinted else "PERFECT" if moves() <= par else "GREAT" if moves() <= par + 3 else "ROOM EMPTY"
			hud.cleared(level, headline, "%d MOVES     GOAL %d" % [moves(), par])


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
	space = space.grow_side(SIDE_BOTTOM, -BAR - 16.0).grow(-WALL)
	var size := Vector2(room.size)
	var cell := minf(minf(space.size.x / size.x, space.size.y / size.y), 124.0)
	var board := Rect2(space.get_center() - size * cell / 2.0, size * cell)
	if board != _board or _moving:
		_board = board
		_moving = false
		queue_redraw()


func _point(at: Vector2) -> Vector2:
	return _board.position + at * _board.size.x / room.size.x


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
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_H:
		hint()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R:
		restart()
	elif event.is_action_pressed("ui_accept") and not won:
		_show_cursor = true
		_moving = true
		if _held >= 0:
			_release()
		elif places[_cursor] != Room.GONE:
			_pick_up(_cursor)
			_keys = true
	else:
		for way in [["ui_left", Vector2i.LEFT], ["ui_right", Vector2i.RIGHT], ["ui_up", Vector2i.UP], ["ui_down", Vector2i.DOWN]]:
			if event.is_action_pressed(way[0], true):
				_arrow(way[1])


## Arrows choose a block, or slide the one picked with Space.
func _arrow(way: Vector2i) -> void:
	if won:
		return
	_show_cursor = true
	_moving = true
	if _held >= 0:
		if not _step(way):
			hud.play("hit", 1.6)
			# Pushed against its own door it leaves.
			var door := room.door_for(_held, places[_held], room.filled(places, _held))
			if door >= 0 and Room.WAYS[room.doors[door].side] == way:
				_release()
		return
	var here := _middle(_cursor)
	var best := -1
	var least := INF
	for block in places.size():
		if places[block] == Room.GONE or block == _cursor:
			continue
		var off := _middle(block) - here
		var ahead := off.dot(Vector2(way))
		var gap := ahead + absf(off.dot(Vector2(way).orthogonal())) * 2.0
		if (ahead > 0.1 or places[_cursor] == Room.GONE) and gap < least:
			least = gap
			best = block
	if best >= 0:
		_cursor = best
		hud.play("tick")


func _middle(block: int) -> Vector2:
	return _shown[block] + Vector2(room.blocks[block].size) / 2.0


func _press(finger: int, at: Vector2) -> void:
	_show_cursor = false
	_moving = true
	_let_go()
	if won:
		return
	var spot := (at - _board.position) / _board.size.x * room.size.x
	var full := room.filled(places, -1)
	var block: int = full.get(Vector2i(spot.floor()), -1)
	if block < 0:
		# A near miss still counts.
		var least := 0.45
		for cell: Vector2i in full:
			var gap := spot.distance_to(spot.clamp(Vector2(cell), Vector2(cell) + Vector2.ONE))
			if gap < least:
				least = gap
				block = full[cell]
	if block < 0:
		return
	_finger = finger
	_from = at
	_pick_up(block)


func _pick_up(block: int) -> void:
	_held = block
	_cursor = block
	_keys = false
	_before = places.duplicate()
	_start = Room.corner(places[block])
	_shown[block] = Vector2(_start)
	_lean = Vector2.ZERO
	_knocked = false
	hud.play("tick")
	_moving = true


## One square with the held block, if nothing is there.
func _step(way: Vector2i) -> bool:
	var to := Room.corner(places[_held]) + way
	if not room.fits(_held, to, room.filled(places, _held)):
		return false
	places[_held] = Room.spot(to)
	_moving = true
	return true


## The block follows the finger square by square and slides along others.
func _drag(at: Vector2) -> void:
	if _held < 0:
		return
	var want := Vector2(_start) + (at - _from) / _board.size.x * room.size.x
	for i in 24:
		var off := want - Vector2(Room.corner(places[_held]))
		var sideways := Vector2i(int(signf(off.x)), 0) if absf(off.x) > 0.5 else Vector2i.ZERO
		var upright := Vector2i(0, int(signf(off.y))) if absf(off.y) > 0.5 else Vector2i.ZERO
		var first := sideways if absf(off.x) >= absf(off.y) else upright
		var second := upright if first == sideways else sideways
		if not (first != Vector2i.ZERO and _step(first)) and not (second != Vector2i.ZERO and _step(second)):
			break
	# It leans the way the finger pulls, on one axis, where there is room.
	var here := Room.corner(places[_held])
	var pull := want - Vector2(here)
	var full := room.filled(places, _held)
	_lean = Vector2.ZERO
	var flat := absf(pull.x) >= absf(pull.y)
	var way := Vector2i(int(signf(pull.x)), 0) if flat else Vector2i(0, int(signf(pull.y)))
	var amount := minf(absf(pull.x) if flat else absf(pull.y), 0.5)
	var bumped := false
	if way != Vector2i.ZERO:
		var door := room.door_for(_held, places[_held], full)
		if room.fits(_held, here + way, full):
			_lean = Vector2(way) * amount
		elif door >= 0 and Room.WAYS[room.doors[door].side] == way:
			_lean = Vector2(way) * amount
			if amount >= 0.4:
				_release()
				return
		else:
			bumped = amount > 0.3
	if bumped and not _knocked:
		hud.play("hit", 1.6)
		hud.buzz()
	_knocked = bumped
	_moving = true


func _release() -> void:
	var block := _held
	_let_go()
	if block >= 0:
		_dropped(block)


func _let_go() -> void:
	_finger = -1
	_held = -1
	_keys = false
	_lean = Vector2.ZERO
	_moving = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED and _held >= 0:
		_release()


func _draw() -> void:
	var cell := _board.size.x / room.size.x
	for y in room.size.y:
		for x in room.size.x:
			Shapes.disc(self, _point(Vector2(x + 0.5, y + 0.5)), 4.0, Ui.DIM)
	_draw_walls(cell)
	for block in places.size():
		if places[block] != Room.GONE and block != _held:
			_draw_block(block, _shown[block], cell, Color.WHITE, 1.0)
	for one in _leaving:
		var share: float = one[3] / LEAVE
		_draw_block(one[0], one[1] + Vector2(Room.WAYS[one[2]]) * share * 1.3, cell, Ui.ACCENT, 1.0 - share * 0.7)
	if _held >= 0:
		_draw_block(_held, _shown[_held], cell, Ui.ACCENT, 1.0)
	elif _show_cursor and places[_cursor] != Room.GONE:
		draw_rect(Rect2(_point(_shown[_cursor]), Vector2(room.blocks[_cursor].size) * cell).grow(3.0), Ui.ACCENT, false, 7.0)


## The sign is drawn once, on the square nearest the middle.
func _draw_block(block: int, at: Vector2, cell: float, color: Color, scale: float) -> void:
	var what: Dictionary = room.blocks[block]
	var middle := Vector2(what.size) / 2.0
	var from := _point(at + middle * (1.0 - scale))
	Joined.shape(self, what.cells, from, cell * scale, cell * 0.035 * scale, color)
	var best := Vector2(what.cells[0])
	for spot: Vector2i in what.cells:
		if (Vector2(spot) + Vector2(0.5, 0.5)).distance_to(middle) < (best + Vector2(0.5, 0.5)).distance_to(middle) - 0.01:
			best = Vector2(spot)
	Signs.draw(self, what.sign, from + (best + Vector2(0.5, 0.5)) * cell * scale, cell * 0.3 * scale, Color.BLACK)


## Walls are thick lines. A door is a gap with posts, its sign outside.
func _draw_walls(cell: float) -> void:
	var out := _board.grow(6.0)
	for side in 4:
		var flat := side in [Room.UP, Room.DOWN]
		var long: int = room.size.x if flat else room.size.y
		var open := []
		for door in room.doors:
			if door.side == side:
				open.append(door)
		open.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.from < b.from)
		var from := -11.0
		for door in open + [{"from": long, "long": 0, "sign": -1}]:
			var to: float = door.from * cell if door.sign >= 0 else long * cell + 11.0
			if to > from:
				_wall(side, out, from, to - from, 0.0, 10.0)
			if door.sign < 0:
				break
			from = (door.from + door.long) * cell
			# Posts that stick out, then the sign between them.
			_wall(side, out, to - 5.0, 10.0, 0.0, WALL - 8.0)
			_wall(side, out, from - 5.0, 10.0, 0.0, WALL - 8.0)
			var middle: float = (to + from) / 2.0
			var at := Vector2(_board.position.x + middle, out.position.y - 21.0 if side == Room.UP else out.end.y + 21.0) if flat else Vector2(out.position.x - 21.0 if side == Room.LEFT else out.end.x + 21.0, _board.position.y + middle)
			Signs.draw(self, door.sign, at, 21.0, Color.WHITE)


## A piece of wall `long` units from `from`, reaching outwards.
func _wall(side: int, out: Rect2, from: float, long: float, off: float, thick: float) -> void:
	match side:
		Room.UP:
			draw_rect(Rect2(_board.position.x + from, out.position.y - off - thick + 5.0, long, thick), Color.WHITE)
		Room.DOWN:
			draw_rect(Rect2(_board.position.x + from, out.end.y + off - 5.0, long, thick), Color.WHITE)
		Room.LEFT:
			draw_rect(Rect2(out.position.x - off - thick + 5.0, _board.position.y + from, thick, long), Color.WHITE)
		Room.RIGHT:
			draw_rect(Rect2(out.end.x + off - 5.0, _board.position.y + from, thick, long), Color.WHITE)


func _make_button(text: String, action: Callable) -> Button:
	var node := Ui.button(text, Ui.Kind.OUTLINE)
	node.focus_mode = Control.FOCUS_NONE
	node.custom_minimum_size = Vector2.ZERO
	node.pressed.connect(action)
	add_child(node)
	return node
