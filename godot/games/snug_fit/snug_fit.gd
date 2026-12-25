extends Node2D
## Snug Fit: fill the box exactly with odd pieces. Pieces keep their direction,
## click home when they are near a place that fits, and can always be taken out
## again.
##
## A board is rows of letters: cells with the same letter are one piece, as cut
## from the full box, and # is a part of the box that is already solid.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Save := preload("res://shared/save.gd")

const FILE := "res://games/snug_fit/levels.json"
const SIDES := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const SHADES := [0.95, 0.72, 0.84, 0.6]
const LIFT := 80.0  # how far a dragged piece floats above the finger
const SNAP := 1.1  # cells between a piece and a place it can click into
const TAP := 18.0  # pixels a finger may move and still count as a tap
const TRAY := -1
const HELD := -2
const DONE_TIME := 0.8
const SECONDS := 2.5  # target time, times the number of pieces squared

static var _boards: Array = []

var level := 1
var size := Vector2i.ONE
var solid := {}  # cells that are part of the box
var pieces: Array[Array] = []  # cells of each piece, its corner at 0,0
var answer: Array[Vector2i] = []  # where each piece was cut from
var spots: Array[Vector2i] = []  # where each piece lies, if it is in the box
var where: Array[int] = []  # TRAY, HELD or 0 for in the box
var held := -1
var seconds := 0.0
var done := false

var hud := Hud.new()

var _filled := {}  # cell -> piece
var _order: Array[int] = []  # which piece lies in which place of the tray
var _hold_at := Vector2.ZERO  # corner of the held piece in pixels
var _grab := Vector2.ZERO
var _press := Vector2.ZERO
var _was_in := false
var _finger := -1
var _keys := false
var _pick := 0
var _spot := Vector2i.ZERO
var _seen_at: Array[Vector2] = []
var _seen_cell: Array[float] = []
var _since := 0.0
var _finish := 0.0
var _dirty := true
var _box := StyleBoxFlat.new()


func _ready() -> void:
	hud.setup(self, "snug_fit", "SNUG FIT", "DRAG THE PIECES INTO THE BOX")
	hud.next.connect(func() -> void: deal(level + 1))
	deal(Save.best("snug_fit") + 1)


func restart() -> void:
	deal(level)


static func boards() -> Array:
	if _boards.is_empty():
		_boards = load(FILE).data
	return _boards


## After the last shipped board new ones are cut on the spot.
static func rows_of(number: int) -> Array:
	var all := boards()
	if number <= all.size():
		return all[number - 1]
	var chance := RandomNumberGenerator.new()
	chance.seed = number
	return cut(chance, number)


static func count_at(number: int) -> int:
	var count := 3
	for from in [4, 9, 16, 25, 37, 51]:
		count += int(number >= from)
	return count - int(number % 5 == 0 and number > 5)


## Cuts a full box into pieces of 3 to 6 cells, so it can always be filled.
static func cut(chance: RandomNumberGenerator, number: int) -> Array:
	var count := count_at(number)
	var wide: Vector2i = [Vector2i(3, 4), Vector2i(4, 4), Vector2i(4, 5), Vector2i(5, 5), Vector2i(5, 6), Vector2i(6, 6), Vector2i(6, 7)][count - 3]
	var holes := 0 if number < 20 else mini(1 + (number - 20) / 14, 4) if number % 2 == 0 else 0
	while true:
		var rows := _try_cut(chance, wide, count, holes)
		if not rows.is_empty():
			return rows
	return []


static func _try_cut(chance: RandomNumberGenerator, wide: Vector2i, count: int, holes: int) -> Array:
	var free := {}
	for y in wide.y:
		for x in wide.x:
			free[Vector2i(x, y)] = true
	for i in holes:
		free.erase(free.keys()[chance.randi() % free.size()])
	var letters := {}
	for piece in count:
		if free.is_empty():
			return []
		var left := count - piece
		var least := maxi(3, free.size() - (left - 1) * 6)
		var most := mini(6, free.size() - (left - 1) * 3)
		if least > most:
			return []
		var goal := chance.randi_range(least, most) if left > 1 else free.size()
		# Start in the tightest corner and grow, which leaves few scraps.
		var at := _tightest(free, free.keys(), chance)
		var cells := [at]
		free.erase(at)
		while cells.size() < goal:
			var around := {}
			for cell in cells:
				for side in SIDES:
					if free.has(cell + side) and _fits_tray(cells, cell + side):
						around[cell + side] = true
			if around.is_empty():
				return []
			at = _tightest(free, around.keys(), chance) if chance.randf() < 0.6 else around.keys()[chance.randi() % around.size()]
			cells.append(at)
			free.erase(at)
		for cell in cells:
			letters[cell] = char(65 + piece)
	if not free.is_empty():
		return []
	var rows := []
	for y in wide.y:
		var row := ""
		for x in wide.x:
			row += letters.get(Vector2i(x, y), "#")
		rows.append(row)
	return rows


static func _tightest(free: Dictionary, among: Array, chance: RandomNumberGenerator) -> Vector2i:
	var best: Vector2i = among[0]
	var top := INF
	for cell in among:
		var open := chance.randf() * 0.9
		for side in SIDES:
			open += int(free.has(cell + side))
		if open < top:
			top = open
			best = cell
	return best


## No piece is longer than four cells, so all of them can be drawn large.
static func _fits_tray(cells: Array, extra: Vector2i) -> bool:
	for cell in cells:
		if absi(cell.x - extra.x) > 3 or absi(cell.y - extra.y) > 3:
			return false
	return true


## Splits rows into {size, solid, pieces, answer}.
static func read(rows: Array) -> Dictionary:
	var found := {}
	var walls := {}
	for y in rows.size():
		for x in rows[y].length():
			var letter: String = rows[y][x]
			if letter == "#":
				walls[Vector2i(x, y)] = true
			else:
				found.get_or_add(letter, []).append(Vector2i(x, y))
	var shapes: Array[Array] = []
	var corners: Array[Vector2i] = []
	for letter in found:
		var corner: Vector2i = found[letter][0]
		for cell in found[letter]:
			corner = corner.min(cell)
		shapes.append(found[letter].map(func(cell: Vector2i) -> Vector2i: return cell - corner))
		corners.append(corner)
	return {"size": Vector2i(rows[0].length(), rows.size()), "solid": walls, "pieces": shapes, "answer": corners}


func deal(number: int) -> void:
	level = number
	var now := read(rows_of(level))
	size = now.size
	solid = now.solid
	pieces = now.pieces
	answer = now.answer
	var count := pieces.size()
	spots.resize(count)
	where.resize(count)
	where.fill(TRAY)
	_filled.clear()
	held = -1
	seconds = 0.0
	done = false
	_finish = 0.0
	_finger = -1
	_pick = 0
	_order.clear()
	# Mixed up, or the tray would give the order away.
	var chance := RandomNumberGenerator.new()
	chance.seed = level * 31
	for i in count:
		_order.insert(chance.randi_range(0, i), i)
	_seen_at.clear()
	_seen_cell.clear()
	for i in count:
		_seen_at.append(_rest_at(i))
		_seen_cell.append(_tray_cell())
	hud.title.text = "BOX %d" % level
	hud.show_hint("DRAG THE PIECES INTO THE BOX" if level <= 3 else "")
	_changed()


func _changed() -> void:
	hud.message.text = "%d / %d" % [where.count(0), pieces.size()]
	_dirty = true


func fits(piece: int, spot: Vector2i) -> bool:
	for cell in pieces[piece]:
		var at: Vector2i = spot + cell
		if not Rect2i(Vector2i.ZERO, size).has_point(at) or solid.has(at) or _filled.has(at):
			return false
	return true


## Takes a piece in hand, out of the box if it was there.
func lift(piece: int) -> void:
	if done or held != -1:
		return
	for cell in _filled.keys():
		if _filled[cell] == piece:
			_filled.erase(cell)
	where[piece] = HELD
	held = piece
	hud.play("tick")
	_changed()


## Puts the piece in hand into the box. False if it does not fit there.
func place(spot: Vector2i) -> bool:
	if held == -1 or not fits(held, spot):
		return false
	for cell in pieces[held]:
		_filled[spot + cell] = held
	spots[held] = spot
	where[held] = 0
	held = -1
	hud.play("tap", 0.9 + where.count(0) * 0.12)
	hud.buzz(12)
	if _filled.size() + solid.size() == size.x * size.y:
		done = true
		hud.play("great")
		hud.buzz(25)
		hud.burst(_board().get_center(), Ui.ACCENT, 20)
	_changed()
	return true


## Puts the piece in hand back into the tray.
func give_back() -> void:
	if held == -1:
		return
	where[held] = TRAY
	held = -1
	hud.play("tick", 0.8)
	_changed()


func advance(delta: float) -> void:
	_since += delta
	if done:
		if _finish < DONE_TIME:
			_finish += delta
			_dirty = true
			if _finish >= DONE_TIME:
				_end()
		return
	seconds += delta


## The first boxes say nothing about time.
func _end() -> void:
	if level <= 3:
		hud.cleared(level, "SNUG")
		return
	var target := pieces.size() * pieces.size() * SECONDS
	var headline := "PERFECT" if seconds <= target else "GREAT" if seconds <= target * 2.0 else "CLEARED"
	hud.cleared(level, headline, "%d seconds   Target %d" % [ceili(seconds), int(target)])


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


# Places on screen, all in pixels.

func _cell() -> float:
	var room := hud.area()
	return minf(minf(room.size.x / size.x, room.size.y * 0.54 / size.y), 116.0)


func _board() -> Rect2:
	var room := hud.area()
	var wide := Vector2(size) * _cell()
	return Rect2(room.position + Vector2((room.size.x - wide.x) / 2.0, (room.size.y * 0.56 - wide.y) / 2.0), wide)


## Seven and eight pieces lie in two long rows, which keeps them larger.
func _columns() -> int:
	return 4 if pieces.size() in [7, 8] else 3


func _slot(number: int) -> Rect2:
	var room := hud.area()
	var lines := ceili(pieces.size() / float(_columns()))
	var high := minf(room.size.y * 0.4 / lines, 200.0)
	var line := number / _columns()
	var here := mini(_columns(), pieces.size() - line * _columns())
	var wide := room.size.x / _columns()
	var left := room.get_center().x - wide * here / 2.0
	var top := room.position.y + room.size.y * 0.6 + (room.size.y * 0.4 - high * lines) / 2.0
	return Rect2(left + wide * (number % _columns()), top + high * line, wide, high)


func _tray_cell() -> float:
	var slot := _slot(0)
	var most := Vector2.ONE
	for i in pieces.size():
		most = most.max(_extent(i))
	return minf(minf(slot.size.x / most.x, slot.size.y / most.y) * 0.86, 56.0)


func _extent(piece: int) -> Vector2:
	var far := Vector2i.ZERO
	for cell in pieces[piece]:
		far = far.max(cell + Vector2i.ONE)
	return Vector2(far)


## Where a piece belongs right now.
func _rest_at(piece: int) -> Vector2:
	if where[piece] == 0:
		return _board().position + Vector2(spots[piece]) * _cell()
	if where[piece] == HELD:
		return _hold_at
	return _slot(_order.find(piece)).get_center() - _extent(piece) * _tray_cell() / 2.0


## The nearest place where the piece in hand fits, or -1,-1.
func _best_spot() -> Vector2i:
	if held == -1:
		return Vector2i(-1, -1)
	if _keys:
		return _spot if fits(held, _spot) else Vector2i(-1, -1)
	var want := (_hold_at - _board().position) / _cell()
	var best := Vector2i(-1, -1)
	var top := SNAP
	for y in range(floori(want.y - 1), ceili(want.y + 1) + 1):
		for x in range(floori(want.x - 1), ceili(want.x + 1) + 1):
			var off := want.distance_to(Vector2(x, y))
			if off < top and fits(held, Vector2i(x, y)):
				top = off
				best = Vector2i(x, y)
	return best


func _piece_at(point: Vector2) -> int:
	var board := _board()
	if board.has_point(point):
		return _filled.get(Vector2i((point - board.position) / _cell()), -1)
	for i in pieces.size():
		if where[_order[i]] == TRAY and _slot(i).has_point(point):
			return _order[i]
	return -1


func _unhandled_input(event: InputEvent) -> void:
	if done:
		return
	if event is InputEventScreenTouch:
		if event.pressed and _finger == -1:
			_touch(event.index, event.position)
		elif not event.pressed and event.index == _finger:
			_let_go(event.position)
	elif event is InputEventScreenDrag and event.index == _finger:
		_drag(event.position)
	elif event.is_action_pressed("ui_accept"):
		_use_key()
	else:
		for way in [["ui_up", 0], ["ui_right", 1], ["ui_down", 2], ["ui_left", 3]]:
			if event.is_action_pressed(way[0], true):
				_arrow(SIDES[way[1]])


func _touch(finger: int, point: Vector2) -> void:
	if _keys:
		give_back()
		_keys = false
	var piece := _piece_at(point)
	if piece == -1:
		return
	_finger = finger
	_press = point
	_was_in = where[piece] == 0
	# Keep hold of the same part of the piece, at the size it has in the box.
	_grab = (point - _rest_at(piece)) / (_cell() if _was_in else _tray_cell())
	_grab = _grab.clamp(Vector2.ZERO, _extent(piece))
	lift(piece)
	_drag(point)


func _drag(point: Vector2) -> void:
	_hold_at = point - _grab * _cell() - Vector2(0, LIFT)
	_dirty = true


func _let_go(point: Vector2) -> void:
	_finger = -1
	_drag(point)
	# A tap on a piece in the box takes it out.
	if point.distance_to(_press) < TAP or not place(_best_spot()):
		give_back()


func _arrow(way: Vector2i) -> void:
	_dirty = true
	if _finger != -1:
		return
	if not _keys:
		_keys = true
		return
	if held == -1:
		var step := way.x if way.x != 0 else way.y * _columns()
		_pick = posmod(_pick + step, pieces.size())
		return
	var far := Vector2i(_extent(held))
	if _spot.y + way.y + far.y > size.y:
		give_back()  # down and out of the box means back to the tray
		return
	_spot = (_spot + way).clamp(Vector2i.ZERO, size - far)
	_hold_at = _board().position + Vector2(_spot) * _cell()


## Space picks up the marked piece, or puts down the one in hand.
func _use_key() -> void:
	_dirty = true
	if _finger != -1:
		return
	_keys = true
	if held != -1:
		if not place(_spot):
			hud.play("hit")
		return
	var piece := _order[_pick]
	var from := spots[piece] if where[piece] == 0 else Vector2i(size.x, size.y) / 2 - Vector2i(_extent(piece)) / 2
	_spot = from.clamp(Vector2i.ZERO, size - Vector2i(_extent(piece)))
	lift(piece)
	_hold_at = _board().position + Vector2(_spot) * _cell()


## Pieces glide to where they belong. Nothing is redrawn once they lie still.
func refresh() -> void:
	var part := 1.0 - exp(-_since * 22.0)
	_since = 0.0
	for i in pieces.size():
		var to := _rest_at(i)
		var cell := _tray_cell() if where[i] == TRAY else _cell()
		if not _seen_at[i].is_equal_approx(to) or not is_equal_approx(_seen_cell[i], cell):
			_seen_at[i] = to if _seen_at[i].distance_to(to) < 0.5 else _seen_at[i].lerp(to, part)
			_seen_cell[i] = cell if absf(_seen_cell[i] - cell) < 0.2 else lerpf(_seen_cell[i], cell, part)
			_dirty = true
	if _dirty:
		_dirty = false
		queue_redraw()


func _draw() -> void:
	var board := _board()
	var cell := _cell()
	_plain(board.grow(10), Color(0.3, 0.3, 0.3), 16)
	for y in size.y:
		for x in size.x:
			if not solid.has(Vector2i(x, y)):
				_plain(Rect2(board.position + Vector2(x, y) * cell, Vector2(cell, cell)).grow(-2), Color(0.06, 0.06, 0.06), 8)

	var spot := _best_spot()
	if spot.x >= 0:
		# Shows where the piece would click in.
		for part in pieces[held]:
			_plain(Rect2(board.position + Vector2(spot + part) * cell, Vector2(cell, cell)).grow(-4), Ui.ACCENT.darkened(0.5), 8)
	for i in pieces.size():
		if where[i] != HELD:
			_draw_piece(i, SHADES[i % SHADES.size()] * Color.WHITE)
	if _keys and held == -1 and not done:
		var piece := _order[_pick]
		var mark := Rect2(_seen_at[piece], _extent(piece) * _seen_cell[piece]).grow(8)
		draw_rect(mark, Color.BLACK, false, 18.0)
		draw_rect(mark, Ui.ACCENT, false, 6.0)
	if held != -1:
		# A black edge keeps the bright piece clear of the white ones.
		_draw_piece(held, Color.BLACK, 6.0)
		_draw_piece(held, Ui.ACCENT)


func _plain(rect: Rect2, color: Color, radius: int) -> void:
	_box.bg_color = color
	_box.set_corner_radius_all(radius)
	draw_style_box(_box, rect)


## One rounded shape made of its cells: only outer corners are round.
func _draw_piece(piece: int, color: Color, edge := 0.0) -> void:
	var cell := _seen_cell[piece]
	var cells := pieces[piece]
	var gap := maxf(1.5, cell * 0.035) - edge
	_box.bg_color = Color(color.r, color.g, color.b)
	if done:
		# A soft wave once the box is full.
		var late := clampf(_finish * 3.0 - _seen_at[piece].y * 0.0015, 0.0, 1.0)
		_box.bg_color = _box.bg_color.lerp(Color(0.35, 0.35, 0.35), sin(late * PI))
	var radius := int(cell * 0.2)
	for at in cells:
		var up := cells.has(at + Vector2i.UP)
		var right := cells.has(at + Vector2i.RIGHT)
		var down := cells.has(at + Vector2i.DOWN)
		var left := cells.has(at + Vector2i.LEFT)
		var from := _seen_at[piece] + Vector2(at) * cell
		var to := from + Vector2(cell, cell)
		# Neighbours overlap by a pixel so no seam shows.
		from += Vector2(-0.6 if left else gap, -0.6 if up else gap)
		to -= Vector2(-0.6 if right else gap, -0.6 if down else gap)
		_box.corner_radius_top_left = 0 if up or left else radius
		_box.corner_radius_top_right = 0 if up or right else radius
		_box.corner_radius_bottom_right = 0 if down or right else radius
		_box.corner_radius_bottom_left = 0 if down or left else radius
		draw_style_box(_box, Rect2(from, to - from))
