extends Node2D
## Leakproof: tap a pipe to turn it. Join every pipe to the tap so that
## no end is left open. Later boards also join across opposite edges.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const GridInput := preload("res://shared/grid_input.gd")
const Save := preload("res://shared/save.gd")

const HINT := "TURN THE PIPES AND LEAVE NO GAPS"
const BAR := 96.0
const WAVE := 0.045  # seconds for the flood to pass one tile
const TURN := 0.11
const STEPS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

var level := 1
var par := 0
var turns := 0
var size := Vector2i.ONE
var wrap := false
var source := 0
## Open sides of each tile: 1 up, 2 right, 4 down, 8 left.
var tiles: Array[int] = []
var locked: Array[bool] = []
## Clockwise turns each tile still needs as dealt. The bot uses it.
var needs: Array[int] = []
var won := false

var hud := Hud.new()

var _boards: Array = JSON.parse_string(FileAccess.get_file_as_string("res://games/leakproof/boards.json"))
## Undo list of turned tiles.
var _trail: Array[int] = []
var _far: Array[int] = []  # pipes between a tile and the tap, -1 if cut off
var _wet: Array[float] = []  # below 0 the flood is still on its way
var _spin := {}  # tile -> seconds of turning left to draw
var _ending := -1.0
var _moving := true
var _seen := []
var _input := GridInput.new()
var _box := StyleBoxFlat.new()
var _undo := _make_button("Undo", undo)
var _reset := _make_button("Start over", restart)


func _ready() -> void:
	hud.setup(self, "leakproof", "LEAKPROOF", HINT)
	hud.next.connect(func() -> void: deal(level + 1))
	_input.tapped.connect(func(at: Vector2i) -> void: turn(at.y * size.x + at.x))
	_input.held.connect(func(at: Vector2i) -> void: lock(at.y * size.x + at.x))
	add_child(_input)
	deal(Save.best("leakproof") + 1)
	refresh()


func restart() -> void:
	deal(level)


## The shipped boards in order. After the last one the harder half comes back,
## mirrored every other time and always turned differently.
func deal(number: int) -> void:
	level = number
	var index := level - 1
	var mirror := false
	if index >= _boards.size():
		var half := _boards.size() / 2
		mirror = (index - _boards.size()) / half % 2 == 0
		index = half + (index - _boards.size()) % half
	var board: Array = _boards[index]
	var text: String = board[1]
	size = Vector2i(int(board[0]), text.length() / int(board[0]))
	source = int(board[2])
	wrap = board[3] == 1
	if mirror:
		source += size.x - 1 - source % size.x * 2
	var rng := RandomNumberGenerator.new()
	rng.seed = level
	tiles.resize(text.length())
	needs.resize(tiles.size())
	locked.resize(tiles.size())
	locked.fill(false)
	par = 0
	# Many pipes start right, so the number of turns climbs slowly from board 4.
	var climb := clampf((level - 4) / 26.0, 0.0, 1.0)
	for i in tiles.size():
		var tile := text[i / size.x * size.x + size.x - 1 - i % size.x if mirror else i].hex_to_int()
		if mirror:
			tile = (tile & 5) | (tile >> 2 & 2) | (tile << 2 & 8)
		# A straight pipe looks the same after two turns.
		var ways := 2 if tile in [5, 10] else 4
		needs[i] = rng.randi_range(0, ways - 1) if level > 3 else int(rng.randf() < 0.55)
		if (level <= 3 and i == source) or rng.randf() < (0.2 if level <= 3 else lerpf(0.7, 0.25, climb)):
			needs[i] = 0
		par += needs[i]
		for back in 4 - needs[i]:
			tile = (tile << 1 | tile >> 3) & 15
		tiles[i] = tile
	turns = 0
	won = false
	_ending = -1.0
	_trail.clear()
	_spin.clear()
	_wet.resize(tiles.size())
	_wet.fill(-1.0)
	_far.resize(tiles.size())
	_far.fill(-1)
	_input.cells = size
	_input.cursor = Vector2i(source % size.x, source / size.x)
	hud.title.text = "BOARD %d     GOAL: %d TURNS" % [level, par]
	var hint := HINT if level <= 3 else "HOLD A PIPE TO LOCK IT" if level <= 5 else ""
	if wrap and index < 58:
		hint = "PIPES JOIN ACROSS OPPOSITE EDGES"
	hud.show_hint(hint, 9999.0)
	_flood()
	_count()


## The tile next to `at` on one side, or -1 past a closed edge.
func beside(at: int, way: int) -> int:
	var to: Vector2i = Vector2i(at % size.x, at / size.x) + STEPS[way]
	if wrap:
		to = (to + size) % size
	elif not Rect2i(Vector2i.ZERO, size).has_point(to):
		return -1
	return to.y * size.x + to.x


func _joined(at: int, way: int) -> bool:
	var to := beside(at, way)
	return to >= 0 and tiles[at] >> way & 1 == 1 and tiles[to] >> ((way + 2) % 4) & 1 == 1


## Works out which pipes hold water. Returns how many were reached just now.
func _flood() -> int:
	var before := _far.duplicate()
	_far.fill(-1)
	_far[source] = 0
	var queue: Array[int] = [source]
	var fresh: Array[int] = []
	var at := 0
	while at < queue.size():
		var tile := queue[at]
		at += 1
		if before[tile] < 0:
			fresh.append(tile)
		for way in 4:
			var to := beside(tile, way)
			if to >= 0 and _far[to] < 0 and _joined(tile, way):
				_far[to] = _far[tile] + 1
				queue.append(to)
	for tile in fresh:
		_wet[tile] = -WAVE * (_far[tile] - _far[fresh[0]])
	return fresh.size()


func wet_count() -> int:
	return tiles.size() - _far.count(-1)


func turn(tile: int) -> void:
	if won:
		return
	if locked[tile]:
		hud.play("tick", 0.7)
		return
	tiles[tile] = (tiles[tile] << 1 | tiles[tile] >> 3) & 15
	_spin[tile] = TURN
	_trail.append(tile)
	turns += 1
	_after_turn()
	# A tree that reaches every tile has no pipe left over for a loose end.
	if wet_count() == tiles.size():
		won = true
		_ending = 0.9 + _far.max() * WAVE
		hud.play("great")
		hud.buzz(30)


func undo() -> void:
	if won or _trail.is_empty():
		return
	var tile: int = _trail.pop_back()
	tiles[tile] = (tiles[tile] >> 1 | tiles[tile] << 3) & 15
	_spin[tile] = -TURN
	turns -= 1
	_after_turn()


func _after_turn() -> void:
	var fresh := _flood()
	var share := float(wet_count()) / tiles.size()
	hud.play("good" if fresh > 1 else "tap", 0.8 + share * 0.8)
	hud.buzz()
	_count()


func lock(tile: int) -> void:
	if won:
		return
	locked[tile] = not locked[tile]
	hud.play("tick", 1.4 if locked[tile] else 1.0)
	hud.buzz()
	_moving = true


func _count() -> void:
	hud.message.text = "%d turn%s" % [turns, "" if turns == 1 else "s"]
	_moving = true


func advance(delta: float) -> void:
	for tile in _spin.keys():
		_spin[tile] = move_toward(_spin[tile], 0.0, delta)
		if _spin[tile] == 0.0:
			_spin.erase(tile)
		_moving = true
	for i in _wet.size():
		if _far[i] >= 0 and _wet[i] < 0.0:
			_wet[i] += delta
			_moving = true
			if won and _wet[i] >= 0.0 and tiles[i] in [1, 2, 4, 8]:
				hud.burst(_centre(i), Ui.ACCENT, 4)
	if _ending > 0.0:
		var before := _ending
		_ending -= delta
		_moving = true
		# One more wave runs through the finished pipes.
		if fmod(before, 0.12) < delta and _ending > 0.4:
			hud.play("tick", 2.2 - _ending)
		if _ending <= 0.0:
			var headline := "PERFECT" if turns <= par else "GREAT" if turns <= par * 1.4 + 1 else "SOLVED"
			hud.cleared(level, headline, "%d TURNS     GOAL %d" % [turns, par])


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	var room := hud.area()
	var half := (minf(room.size.x, 700.0) - 16.0) / 2.0
	_undo.position = Vector2(room.get_center().x - half - 8.0, room.end.y - BAR)
	_reset.position = Vector2(room.get_center().x + 8.0, room.end.y - BAR)
	_undo.size = Vector2(half, BAR)
	_reset.size = _undo.size
	room.size.y -= BAR + 16.0
	room = room.grow(-10.0)
	var cell := minf(minf(room.size.x / size.x, room.size.y / size.y), 150.0)
	var board := Rect2(room.get_center() - Vector2(size) * cell / 2.0, Vector2(size) * cell)
	var now := [board, _input.cursor, _input.show_cursor]
	if now != _seen or _moving:
		_seen = now
		_input.rect = board
		_moving = false
		queue_redraw()


func _centre(tile: int) -> Vector2:
	return _input.cell_rect(Vector2i(tile % size.x, tile / size.x)).get_center()


func _draw() -> void:
	var board := _input.rect
	var cell := board.size.x / size.x
	_draw_edge(board)
	_box.bg_color = Color(0.2, 0.2, 0.2)
	_box.set_corner_radius_all(int(cell * 0.12))
	for tile in tiles.size():
		if locked[tile]:
			draw_style_box(_box, _input.cell_rect(Vector2i(tile % size.x, tile / size.x)).grow(-2.0))
	for y in range(1, size.y):
		for x in range(1, size.x):
			draw_rect(Rect2(board.position + Vector2(x, y) * cell - Vector2(2, 2), Vector2(4, 4)), Ui.DIM)

	# Every pipe in three strokes, one per colour, to keep draw calls few.
	var outer := PackedVector2Array()
	var dry := PackedVector2Array()
	var full := PackedVector2Array()
	var drops := PackedVector2Array()
	for tile in tiles.size():
		var middle := _centre(tile)
		var lean: float = -_spin.get(tile, 0.0) / TURN * PI / 2.0
		var is_wet := _far[tile] >= 0 and _wet[tile] >= 0.0
		var inner := full if is_wet else dry
		for way in 4:
			if not tiles[tile] >> way & 1:
				continue
			var to := Vector2(STEPS[way]).rotated(lean)
			var open := is_wet and lean == 0.0 and not _joined(tile, way)
			# Strokes start a little behind the middle so corners are filled.
			if not is_wet:
				outer.append(middle - to * cell * 0.15)
				outer.append(middle + to * cell * 0.5)
			inner.append(middle - to * cell * (0.12 if is_wet else 0.09))
			inner.append(middle + to * cell * (0.4 if open else 0.505))
			if open:
				drops.append(middle + to * cell * 0.47)
	if not dry.is_empty():
		draw_multiline(outer, Color.WHITE, cell * 0.3)
		draw_multiline(dry, Color.BLACK, cell * 0.18)
	if not full.is_empty():
		draw_multiline(full, Ui.ACCENT, cell * 0.24)
	for drop in drops:
		draw_circle(drop, cell * 0.05, Ui.ACCENT)

	for tile in tiles.size():
		if tiles[tile] in [1, 2, 4, 8] and tile != source:
			var is_wet := _far[tile] >= 0 and _wet[tile] >= 0.0
			draw_circle(_centre(tile), cell * 0.28, Ui.ACCENT if is_wet else Color.WHITE)
			draw_circle(_centre(tile), cell * (0.1 if is_wet else 0.22), Color.BLACK)
	var tap := _centre(source)
	var pulse := 1.0
	if _ending > 0.0:
		pulse += 0.12 * sin(_ending * 18.0)
	_box.set_corner_radius_all(int(cell * 0.1))
	_box.bg_color = Color.WHITE
	_square(tap, cell * 0.76 * pulse)
	_box.bg_color = Color.BLACK
	_square(tap, cell * 0.66 * pulse)
	_box.bg_color = Ui.ACCENT
	_square(tap, cell * 0.5 * pulse)
	_box.bg_color = Color.BLACK
	_square(tap, cell * 0.18 * pulse)
	_input.draw_cursor(self)


func _square(at: Vector2, side: float) -> void:
	draw_style_box(_box, Rect2(at - Vector2(side, side) / 2.0, Vector2(side, side)))


## A solid wall, or gaps at every tile when pipes may cross the edge.
func _draw_edge(board: Rect2) -> void:
	var out := board.grow(7.0)
	if not wrap:
		draw_rect(out, Color.WHITE, false, 5.0)
		return
	var cell := board.size.x / size.x
	for x in size.x + 1:
		for y in [out.position.y, out.end.y]:
			draw_line(Vector2(maxf(out.position.x, board.position.x + (x - 0.2) * cell), y), Vector2(minf(out.end.x, board.position.x + (x + 0.2) * cell), y), Color.WHITE, 5.0)
	for y in size.y + 1:
		for x in [out.position.x, out.end.x]:
			draw_line(Vector2(x, maxf(out.position.y, board.position.y + (y - 0.2) * cell)), Vector2(x, minf(out.end.y, board.position.y + (y + 0.2) * cell)), Color.WHITE, 5.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if event.keycode in [KEY_Z, KEY_BACKSPACE]:
			undo()
		elif event.keycode == KEY_R:
			restart()


func _make_button(text: String, action: Callable) -> Button:
	var node := Ui.button(text, Ui.Kind.OUTLINE)
	node.focus_mode = Control.FOCUS_NONE
	node.custom_minimum_size = Vector2.ZERO
	node.pressed.connect(action)
	add_child(node)
	return node
