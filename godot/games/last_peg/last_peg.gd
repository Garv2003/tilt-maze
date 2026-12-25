extends Node2D
## Last Peg: a peg jumps over its neighbour into a hole, and the neighbour is
## gone. Leave only one. Boards are made backwards from the last peg, so all of
## them can be solved, and every jump can be taken back.
##
## A board is kept as bits, one for each cell counted row by row.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Shapes := preload("res://shared/shapes.gd")
const Hud := preload("res://shared/hud.gd")
const Save := preload("res://shared/save.gd")

const FILE := "res://games/last_peg/levels.json"
const NONE := -1
const WAYS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const HOP_TIME := 0.17
const DONE_TIME := 0.9
const HINT_TIME := 2.5
const SEARCH := 400  # positions a hint may look at in one frame
## Boards for the endless levels after the shipped ones.
const SHAPES := [
	["##ooo##", "##ooo##", "ooooooo", "ooooooo", "ooooooo", "##ooo##", "##ooo##"],
	["###o###", "##ooo##", "#ooooo#", "ooooooo", "#ooooo#", "##ooo##", "###o###"],
	["ooooo", "ooooo", "ooooo", "ooooo", "ooooo"],
	["##ooo##", "#ooooo#", "ooooooo", "ooooooo", "ooooooo", "#ooooo#", "##ooo##"],
	["oooooo", "oooooo", "oooooo", "oooooo", "oooooo"],
]

static var _levels: Array = []

var level := 1
var size := Vector2i.ONE
var holes := 0  # all cells of the board
var pegs := 0
var goal := 0
var path: Array[int] = []  # a way to solve it: from, to, from, to ...
var jumps: Array[Vector3i] = []  # every (from, over, to) the board allows
var picked := NONE
var done := false

var hud := Hud.new()

var _undo: Array[Vector3i] = []
var _known := {}  # position -> next jump on the way
var _needs := PackedInt64Array()  # for every jump: the pegs it needs
var _changes := PackedInt64Array()  # and all cells it changes
var _hop := Vector3i.ZERO
var _hop_age := 9.0
var _back := false  # the hop is one taken back
var _shake_at := NONE
var _shake_age := 9.0
var _mark := Vector3i(NONE, NONE, NONE)
var _mark_left := 0.0
var _finish := 0.0
var _finger := NONE
var _pressed := NONE
var _fresh := false  # the pressed peg was not picked before
var _cursor := NONE
var _area := Rect2()
var _dirty := true
var _box := StyleBoxFlat.new()
var _board := Node2D.new()  # drawn once a level, not with every hop
var _board_seen := []
var _undo_button := Ui.button("Undo", Ui.Kind.OUTLINE)
var _hint_button := Ui.button("Hint", Ui.Kind.OUTLINE)


func _ready() -> void:
	Shapes.prepare(self)
	_board.show_behind_parent = true
	_board.draw.connect(_draw_board)
	add_child(_board)
	for button: Button in [_undo_button, _hint_button]:
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(200, 92)
		add_child(button)
	_undo_button.pressed.connect(undo)
	_hint_button.pressed.connect(hint)
	hud.setup(self, "last_peg", "LAST PEG", "")
	hud.next.connect(func() -> void: deal(level + 1))
	deal(Save.best("last_peg") + 1)


func restart() -> void:
	deal(level)


static func levels() -> Array:
	if _levels.is_empty():
		_levels = load(FILE).data
	return _levels


## A level as {rows, path}. In the rows # is no cell, o a hole and * a peg.
static func board_of(number: int) -> Dictionary:
	if number <= levels().size():
		return levels()[number - 1]
	var chance := RandomNumberGenerator.new()
	chance.seed = number
	var shape: Array = SHAPES[number % SHAPES.size()]
	# Fuller boards than this mostly run into a dead end while being made.
	var most := "".join(shape).count("o") * 11 / 20
	while true:
		var made := make(chance, shape, mini(12 + number % 9, most))
		if not made.is_empty():
			return made
	return {}


## Starts with one peg and jumps backwards: a peg jumps out over an empty hole
## and leaves a new peg there. Empty if it ran into a dead end.
static func make(chance: RandomNumberGenerator, shape: Array, count: int) -> Dictionary:
	var wide: int = shape[0].length()
	var all := jumps_of(shape)
	var open: Array[int] = []
	for i in wide * shape.size():
		if shape[i / wide][i % wide] == "o":
			open.append(i)
	for attempt in 40:
		var at: int = open[chance.randi() % open.size()]
		var now := 1 << at
		var steps: Array[int] = []
		var last := at
		for i in count - 1:
			var can: Array[Vector3i] = []
			for jump in all:
				if now & 1 << jump.z and not now & 1 << jump.x and not now & 1 << jump.y:
					can.append(jump)
					# Jumping on with the peg just moved makes chains.
					if jump.z == last or jump.y == last:
						can.append(jump)
			if can.is_empty():
				break
			var jump: Vector3i = can[chance.randi() % can.size()]
			now = now & ~(1 << jump.z) | 1 << jump.x | 1 << jump.y
			steps.push_front(jump.z)
			steps.push_front(jump.x)
			last = jump.x
		if steps.size() == (count - 1) * 2:
			var rows := []
			for y in shape.size():
				var row := ""
				for x in wide:
					row += "*" if now & 1 << y * wide + x else shape[y][x]
				rows.append(row)
			return {"rows": rows, "path": steps}
	return {}


static func jumps_of(rows: Array) -> Array[Vector3i]:
	var wide: int = rows[0].length()
	var found: Array[Vector3i] = []
	for y in rows.size():
		for x in wide:
			for way: Vector2i in WAYS:
				var to := Vector2i(x, y) + way * 2
				if not Rect2i(0, 0, wide, rows.size()).has_point(to):
					continue
				var over := Vector2i(x, y) + way
				if rows[y][x] != "#" and rows[over.y][over.x] != "#" and rows[to.y][to.x] != "#":
					found.append(Vector3i(y * wide + x, over.y * wide + over.x, to.y * wide + to.x))
	return found


func deal(number: int) -> void:
	level = number
	var info := board_of(level)
	var rows: Array = info.rows
	size = Vector2i(rows[0].length(), rows.size())
	holes = 0
	pegs = 0
	for i in size.x * size.y:
		var letter: String = rows[i / size.x][i % size.x]
		holes |= int(letter != "#") << i
		pegs |= int(letter == "*") << i
	jumps = jumps_of(rows)
	path.assign(info.path)
	goal = path[-1]
	_known.clear()
	var now := pegs
	for i in range(0, path.size(), 2):
		var step := Vector3i(path[i], (path[i] + path[i + 1]) / 2, path[i + 1])
		_known[now] = step
		now = after(now, step)
	picked = NONE
	done = false
	_undo.clear()
	_hop_age = 9.0
	_shake_age = 9.0
	_mark_left = 0.0
	_finish = 0.0
	_finger = NONE
	_cursor = NONE
	hud.title.text = "Board %d" % level
	var hints := {1: "TAP THE PEG, THEN THE HOLE", 2: "JUMP OVER PEGS TO REMOVE THEM", 3: "LEAVE ONLY ONE PEG", 4: "END IN THE RING FOR A PERFECT BOARD"}
	hud.show_hint(hints.get(level, ""), 20.0)
	hud.play("whoosh")
	_changed()


# The rules.

func has(cell: int) -> bool:
	return cell >= 0 and pegs & 1 << cell != 0


static func after(now: int, jump: Vector3i) -> int:
	return now & ~(1 << jump.x) & ~(1 << jump.y) | 1 << jump.z


static func allows(now: int, jump: Vector3i) -> bool:
	return now & 1 << jump.x and now & 1 << jump.y and not now & 1 << jump.z


static func count_of(now: int) -> int:
	var count := 0
	while now:
		now &= now - 1
		count += 1
	return count


## Every jump the pegs can make now, or only those of one peg.
func moves(from := NONE) -> Array[Vector3i]:
	var found: Array[Vector3i] = []
	for jump in jumps:
		if (from == NONE or jump.x == from) and allows(pegs, jump):
			found.append(jump)
	return found


func jump_to(from: int, to: int) -> bool:
	if done:
		return false
	for jump in moves(from):
		if jump.z != to:
			continue
		pegs = after(pegs, jump)
		_undo.append(jump)
		_start_hop(jump, false)
		hud.play("tap", 0.9 + minf(_undo.size() * 0.06, 1.2))
		hud.buzz(10)
		# Stays picked while it can go on, so a chain needs few taps.
		picked = to if not moves(to).is_empty() else NONE
		if count_of(pegs) == 1:
			done = true
			_finish = 0.0
			picked = NONE
			hud.play("great", 1.0 if to == goal else 0.9)
			hud.buzz(25)
			hud.burst(spot(to), Ui.ACCENT, 26 if to == goal else 12)
		_changed()
		return true
	return false


func undo() -> void:
	if done or _undo.is_empty():
		return
	var jump: Vector3i = _undo.pop_back()
	pegs = pegs & ~(1 << jump.z) | 1 << jump.x | 1 << jump.y
	picked = NONE
	_start_hop(jump, true)
	hud.play("tick", 0.8)
	_changed()


func is_stuck() -> bool:
	return not done and moves().is_empty()


func _start_hop(jump: Vector3i, back: bool) -> void:
	_hop = jump
	_back = back
	_hop_age = 0.0
	_mark_left = 0.0


func _changed() -> void:
	_dirty = true
	var left := count_of(pegs)
	hud.message.text = "%d pegs" % left if left > 1 else "1 peg"
	var stuck := is_stuck()
	if stuck:
		hud.show_hint("No jumps left: take some back", 60.0)
		hud.play("hit", 0.8)
	elif level > 4:
		hud.show_hint("")
	Ui.style(_undo_button, Ui.Kind.ACCENT if stuck else Ui.Kind.OUTLINE)


## A jump from which the board can still be solved. x is NONE if none was found.
func find_way() -> Vector3i:
	if _known.has(pegs):
		return _known[pegs]
	_needs.clear()
	_changes.clear()
	for jump in jumps:
		_needs.append(1 << jump.x | 1 << jump.y)
		_changes.append(1 << jump.x | 1 << jump.y | 1 << jump.z)
	var seen := {}
	for jump in moves():
		if _solve(after(pegs, jump), seen):
			return jump
	return Vector3i(NONE, NONE, NONE)


func _solve(now: int, seen: Dictionary) -> bool:
	if _known.has(now) or now & now - 1 == 0:
		return true
	if seen.has(now):
		return false
	seen[now] = true
	for i in _changes.size():
		# Both pegs there and the hole free.
		if now & _changes[i] == _needs[i]:
			if _solve(now ^ _changes[i], seen):
				return true
			if seen.size() >= SEARCH:
				return false
	return false


func hint() -> void:
	if done:
		return
	var way := find_way()
	if way.x == NONE:
		hud.show_hint("I see no way from here: undo", 5.0)
		hud.play("hit", 0.8)
		Ui.style(_undo_button, Ui.Kind.ACCENT)
		return
	hud.play("tick", 1.3)
	picked = NONE
	_mark = way
	_mark_left = HINT_TIME
	_dirty = true


func advance(delta: float) -> void:
	if _hop_age < HOP_TIME:
		_hop_age += delta
		_dirty = true
	if _shake_age < 0.3:
		_shake_age += delta
		_dirty = true
	if _mark_left > 0.0:
		_mark_left -= delta
		_dirty = true
	if done and _finish < DONE_TIME:
		_finish += delta
		_dirty = true
		if _finish >= DONE_TIME:
			var home := has(goal)
			hud.cleared(level, "PERFECT" if home else "SOLVED", "LAST PEG IN THE RING" if home else "END IN THE RING FOR A PERFECT BOARD")


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


# Places on screen.

func _cell() -> float:
	var room := hud.area()
	return minf(minf((room.size.x - 20.0) / size.x, (room.size.y - 140.0) / size.y), 150.0)


func spot(cell: int) -> Vector2:
	var room := hud.area()
	var middle := Vector2(room.get_center().x, room.position.y + (room.size.y - 120.0) / 2.0)
	return middle + (Vector2(cell % size.x, cell / size.x) - Vector2(size - Vector2i.ONE) / 2.0) * _cell()


func cell_at(point: Vector2) -> int:
	var at := Vector2i(((point - spot(0)) / _cell()).round())
	if not Rect2i(Vector2i.ZERO, size).has_point(at):
		return NONE
	var cell := at.y * size.x + at.x
	return cell if holes & 1 << cell else NONE


func _unhandled_input(event: InputEvent) -> void:
	if done:
		return
	if event is InputEventScreenTouch:
		if event.pressed and _finger == NONE:
			_finger = event.index
			_cursor = NONE
			_pressed = cell_at(event.position)
			press(_pressed)
		elif not event.pressed and event.index == _finger:
			_finger = NONE
			_let_go(event.position)
	elif event is InputEventKey and event.pressed and event.keycode in [KEY_U, KEY_Z, KEY_BACKSPACE]:
		undo()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_H:
		hint()
	elif event.is_action_pressed("ui_accept"):
		if _cursor == NONE:
			_step(Vector2i.ZERO)
		else:
			press(_cursor)
			if picked == _cursor and not _fresh:
				_drop()
	else:
		for way in [["ui_left", Vector2i.LEFT], ["ui_right", Vector2i.RIGHT], ["ui_up", Vector2i.UP], ["ui_down", Vector2i.DOWN]]:
			if event.is_action_pressed(way[0], true):
				_step(way[1])


## Picks a peg, or jumps with the picked one if a hole was pressed.
func press(cell: int) -> void:
	_dirty = true
	_fresh = false
	if cell == NONE:
		picked = NONE
		return
	if has(cell):
		if moves(cell).is_empty():
			picked = NONE
			_shake_at = cell
			_shake_age = 0.0
			hud.play("tick", 0.6)
			return
		_fresh = picked != cell
		picked = cell
		if _fresh:
			hud.play("tick", 1.2)
		return
	if picked != NONE and jump_to(picked, cell):
		_pressed = NONE
		return
	# A hole that only one peg can reach needs no picking.
	var into: Array[int] = []
	for jump in moves():
		if jump.z == cell:
			into.append(jump.x)
	if into.size() == 1:
		jump_to(into[0], cell)
		_pressed = NONE
	elif not into.is_empty():
		hud.play("tick", 0.8)


## A peg can also be dragged, or tapped twice.
func _let_go(point: Vector2) -> void:
	if _pressed == NONE or picked != _pressed:
		return
	var to := cell_at(point)
	if to == _pressed:
		if not _fresh:
			_drop()
	elif not jump_to(_pressed, to):
		# Dragging any way far enough is as good as reaching the hole.
		var pull := point - spot(_pressed)
		if pull.length() > _cell() * 0.7:
			var way := Vector2i(int(signf(pull.x)), 0) if absf(pull.x) > absf(pull.y) else Vector2i(0, int(signf(pull.y)))
			jump_to(_pressed, _pressed + (way.y * size.x + way.x) * 2)
	_pressed = NONE


## The second tap on a peg: it jumps if there is only one way, or is let go.
func _drop() -> void:
	var ways := moves(picked)
	if ways.size() == 1:
		jump_to(picked, ways[0].z)
	else:
		picked = NONE
	_dirty = true


func _step(way: Vector2i) -> void:
	_dirty = true
	if _cursor == NONE:
		var all := moves()
		_cursor = goal if all.is_empty() else all[0].x
		return
	var at := Vector2i(_cursor % size.x, _cursor / size.x)
	for i in maxi(size.x, size.y):
		at = (at + way + size) % size
		if holes & 1 << at.y * size.x + at.x:
			_cursor = at.y * size.x + at.x
			return


func refresh() -> void:
	if _area != hud.area():
		_area = hud.area()
		_dirty = true
	var y := _area.end.y - 98.0
	for button: Button in [_undo_button, _hint_button]:
		button.size = Vector2(200, 92)
	_undo_button.position = Vector2(_area.get_center().x - 212.0, y)
	_hint_button.position = Vector2(_area.get_center().x + 12.0, y)
	if _dirty:
		_dirty = false
		queue_redraw()
		var now := [_area, size, holes, goal]
		if now != _board_seen:
			_board_seen = now
			_board.queue_redraw()


func _draw_board() -> void:
	var cell := _cell()
	# The board: cells grown into each other, on a lighter rim.
	for grow: Array in [[0.12, Color(0.4, 0.4, 0.4)], [0.07, Color(0.14, 0.14, 0.14)]]:
		_box.bg_color = grow[1]
		var radius := int(cell * 0.32)
		for i in size.x * size.y:
			if holes & 1 << i:
				# Only outer corners are round.
				var at := Vector2i(i % size.x, i / size.x)
				var up := _is_cell(at + Vector2i.UP)
				var right := _is_cell(at + Vector2i.RIGHT)
				var low := _is_cell(at + Vector2i.DOWN)
				var left := _is_cell(at + Vector2i.LEFT)
				_box.corner_radius_top_left = 0 if up or left else radius
				_box.corner_radius_top_right = 0 if up or right else radius
				_box.corner_radius_bottom_right = 0 if low or right else radius
				_box.corner_radius_bottom_left = 0 if low or left else radius
				_board.draw_style_box(_box, Rect2(spot(i) - Vector2(cell, cell) / 2.0, Vector2(cell, cell)).grow(cell * grow[0]))
	for i in size.x * size.y:
		if holes & 1 << i:
			_board.draw_circle(spot(i), cell * 0.17, Color.BLACK, true, -1.0, true)
			_board.draw_arc(spot(i), cell * 0.17, 0.0, TAU, 28, Color(0.42, 0.42, 0.42), 3.0, true)
	_board.draw_arc(spot(goal), cell * 0.45, 0.0, TAU, 48, Ui.ACCENT, maxf(4.0, cell * 0.045), true)


func _draw() -> void:
	var cell := _cell()
	var flying := _hop_age < HOP_TIME
	for i in size.x * size.y:
		if has(i) and not (flying and (i == _hop.z if not _back else i == _hop.x)):
			var at := spot(i)
			if i == _shake_at and _shake_age < 0.3:
				at.x += sin(_shake_age * 60.0) * cell * 0.07
			if i == picked:
				_peg(at - Vector2(0, cell * 0.06), cell * 1.12, true)
			else:
				_peg(at, cell, false)
	if picked != NONE and not flying:
		for jump in moves(picked):
			_target(spot(jump.z), cell)
	if flying:
		var t := _hop_age / HOP_TIME
		if not _back:
			_peg(spot(_hop.y), cell * (1.0 - t), false)
		var from := spot(_hop.z if _back else _hop.x)
		var to := spot(_hop.x if _back else _hop.z)
		_peg(from.lerp(to, t) - Vector2(0, sin(t * PI) * cell * 0.35), cell * (1.0 + sin(t * PI) * 0.18), picked == _hop.z and not _back)
	if _mark_left > 0.0:
		# The peg is shown going over, again and again.
		var t := fmod(HINT_TIME - _mark_left, 0.8) / 0.55
		_target(spot(_mark.z), cell)
		_peg(spot(_mark.x).lerp(spot(_mark.z), smoothstep(0.0, 1.0, t)), cell * 1.05, true)
	if done:
		var last := spot(_undo[-1].z)
		draw_arc(last, cell * (0.45 + _finish * 1.4), 0.0, TAU, 48, Color(1, 1, 1, maxf(0.0, 1.0 - _finish * 1.3)), 6.0, true)
	if _cursor != NONE:
		var box := Rect2(spot(_cursor) - Vector2(cell, cell) / 2.0, Vector2(cell, cell)).grow(-2)
		draw_rect(box, Color.WHITE, false, 5.0)


func _is_cell(at: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, size).has_point(at) and holes & 1 << at.y * size.x + at.x != 0


## A picked peg has the colour, a black core and is larger.
func _peg(at: Vector2, cell: float, special: bool) -> void:
	Shapes.disc(self, at, cell * 0.36, Color.BLACK)
	Shapes.disc(self, at, cell * 0.32, Ui.ACCENT if special else Color.WHITE)
	if special:
		Shapes.disc(self, at, cell * 0.1, Color.BLACK)
	else:
		Shapes.ring(self, at, cell * 0.23, 0.15, Color(0.72, 0.72, 0.72))


## A hole the picked peg can jump to.
func _target(at: Vector2, cell: float) -> void:
	draw_circle(at, cell * 0.2, Ui.ACCENT, true, -1.0, true)
	draw_circle(at, cell * 0.11, Color.BLACK, true, -1.0, true)
