extends RefCounted

const SnugFit := preload("res://games/snug_fit/snug_fit.gd")

var _wait := 0
var _next := 0


## Drags the pieces home one after another.
func step(game: Node) -> void:
	_wait += 1
	if game.held == -1 and not game.done and _wait % 50 == 20:
		_next = game.where.find(SnugFit.TRAY)
		game._keys = false
		game._hold_at = game._rest_at(_next)
		game.lift(_next)
	elif game.held != -1:
		var to: Vector2 = game._board().position + Vector2(game.answer[_next]) * game._cell()
		game._hold_at = game._hold_at.lerp(to, 0.12)
		if _wait % 50 == 0:
			game.place(game.answer[_next])
	game.advance(1.0 / 60)


## Counts ways to fill a box, up to `most`. The first empty cell must be covered
## by the first cell of some piece, which keeps the search short.
static func ways(board: Dictionary, most: int) -> int:
	var wide: int = board.size.x
	var full: int = (1 << (wide * board.size.y)) - 1
	var taken := 0
	for cell in board.solid:
		taken |= 1 << (cell.y * wide + cell.x)
	var firsts := []
	for piece in board.pieces:
		var first: Vector2i = piece[0]
		for cell in piece:
			if cell.y < first.y or cell.y == first.y and cell.x < first.x:
				first = cell
		firsts.append(piece.map(func(cell: Vector2i) -> Vector2i: return cell - first))
	return _count(firsts, 0, taken, full, wide, board.size.y, most)


static func _count(shapes: Array, used: int, taken: int, full: int, wide: int, high: int, most: int) -> int:
	if taken == full:
		return 1
	var at := 0
	while taken & (1 << at):
		at += 1
	var here := Vector2i(at % wide, at / wide)
	var found := 0
	for i in shapes.size():
		if used & (1 << i):
			continue
		var bits := 0
		for cell in shapes[i]:
			var to: Vector2i = here + cell
			var bit := 1 << (to.y * wide + to.x)
			if to.x < 0 or to.x >= wide or to.y >= high or taken & bit:
				bits = 0
				break
			bits |= bit
		if bits:
			found += _count(shapes, used | (1 << i), taken | bits, full, wide, high, most - found)
			if found >= most:
				break
	return found


func run(t: RefCounted) -> void:
	var count := SnugFit.boards().size()
	t.check(count >= 60, "enough boxes, got %d" % count)
	var seen := {}
	for number in range(1, count + 41):
		var began := Time.get_ticks_usec()
		var rows := SnugFit.rows_of(number)
		t.check(Time.get_ticks_usec() - began < 60000, "box %d is ready at once" % number)
		var board := SnugFit.read(rows)
		t.check(ways(board, 1) == 1, "box %d can be filled" % number)
		t.check(not seen.has(rows), "box %d is new" % number)
		seen[rows] = true
		t.check(board.pieces.size() == SnugFit.count_at(number), "box %d has its pieces" % number)
		for piece in board.pieces:
			t.check(piece.size() >= 3 and piece.size() <= 6, "box %d has pieces of 3 to 6" % number)

	var game: Node = t.open("snug_fit")
	for number in [1, 2, 3, 20, 44, count, count + 7, 5000]:
		game.deal(number)
		for frame in 60 * 60:
			if game.hud.is_open():
				break
			step(game)
		t.check(game.done, "bot fills box %d" % number)
		game.hud._close_panel(true)
	_by_hand(t, game)
	_by_keys(t, game)
	game.free()


## Real presses and drags, on every shape of screen.
func _by_hand(t: RefCounted, game: Node) -> void:
	game.deal(1)
	for i in game.pieces.size():
		var from: Vector2 = game._slot(game._order.find(i)).get_center()
		_send(game, from, true)
		t.check(game.held == i, "a press on the tray picks up")
		var to: Vector2 = game._board().position + Vector2(game.answer[i]) * game._cell()
		# Let go a third of a cell away: it should click home.
		var drag := InputEventScreenDrag.new()
		drag.position = to + game._grab * game._cell() + Vector2(game._cell() * 0.33, SnugFit.LIFT)
		game._unhandled_input(drag)
		_send(game, drag.position, false)
		t.check(game.where[i] == 0 and game.spots[i] == game.answer[i], "a near drop clicks home")
		if i == 0:
			var cell: Vector2i = game.answer[0] + game.pieces[0][0]
			var on: Vector2 = game._board().position + (Vector2(cell) + Vector2(0.5, 0.5)) * game._cell()
			_send(game, on, true)
			_send(game, on, false)
			t.check(game.where[0] == SnugFit.TRAY, "a tap takes a piece out")
			game.lift(0)
			t.check(not game.place(Vector2i(-1, 0)), "nothing sticks out of the box")
			game.place(game.answer[0])
	t.check(game.done, "box 1 is filled by dragging")
	_send(game, Vector2(300, 500), true)
	t.check(game.held == -1, "a full box can not be taken apart")


func _by_keys(t: RefCounted, game: Node) -> void:
	game.deal(2)
	game._arrow(Vector2i.RIGHT)
	for i in game.pieces.size():
		game._pick = i
		game._use_key()
		var piece: int = game.held
		for turn in 12:
			var off: Vector2i = game.answer[piece] - game._spot
			if off == Vector2i.ZERO:
				break
			game._arrow(Vector2i(signi(off.x), 0) if off.x != 0 else Vector2i(0, signi(off.y)))
		game._use_key()
	t.check(game.done, "box 2 is filled with keys")


func _send(game: Node, at: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = at
	event.pressed = down
	game._unhandled_input(event)
