extends RefCounted

const Inkling := preload("res://games/inkling/inkling.gd")
const Logic := preload("res://games/inkling/logic.gd")

var _wait := 0


## Works like a person: finds a line that settles something and fills it in.
func step(game: Node) -> void:
	game.advance(1.0 / 60)
	_wait += 1
	if _wait % 24 or game.done:
		return
	var line: Vector2i = game.ready_line()
	if line.x < 0:
		_cross_one(game)
		return
	var way := line.x
	var now := Logic.settle(game.row_clues[line.y] if way == 0 else game.column_clues[line.y],
		game.size, game._bits(way, line.y, Inkling.FILLED), game._bits(way, line.y, Inkling.CROSS))
	for i in game.size:
		var at := Vector2i(i, line.y) if way == 0 else Vector2i(line.y, i)
		if now[0] >> i & 1 and game.cell(at) == Inkling.BLANK:
			game.fill(at)
			return


## Nothing to fill yet, so mark a square that a line proves empty.
func _cross_one(game: Node) -> void:
	for way in 2:
		for i in game.size:
			var off: int = game._bits(way, i, Inkling.CROSS)
			var now := Logic.settle(game.row_clues[i] if way == 0 else game.column_clues[i],
				game.size, game._bits(way, i, Inkling.FILLED), off)
			for k in game.size:
				if (now[1] & ~off) >> k & 1:
					game.cross(Vector2i(k, i) if way == 0 else Vector2i(i, k))
					return


func run(t: RefCounted) -> void:
	var count := Inkling.boards().size()
	t.check(count >= 90, "enough boards, got %d" % count)
	var seen := {}
	for number in range(1, count + 25):
		var now := Inkling.board(number)
		t.check(Logic.passes(now[1], now[1].size()) > 0, "board %d, %s, needs no guessing" % [number, now[0]])
		t.check(not seen.has(now[1]), "board %d is new" % number)
		seen[now[1]] = true
	for number in range(1, 4):
		t.check(Inkling.board(number)[1].size() == 5, "board %d is small" % number)

	var game: Node = t.open("inkling")
	for number in [1, 2, 3, 12, 30, Inkling._pictures, count, count + 100]:
		game.deal(number)
		for frame in 60 * 120:
			if game.hud.is_open():
				break
			step(game)
		t.check(game.done and game.mistakes == 0, "bot solves board %d" % number)
		game.hud._close_panel(true)

	# A wrong square is marked, not filled, and spoils nothing.
	game.deal(3)
	game.fill(Vector2i(0, 0))
	t.check(game.mistakes == 1 and game.cell(Vector2i.ZERO) == Inkling.CROSS, "a wrong square becomes a cross")
	# Dragging along a row paints it, and stops at a mistake.
	game.press(0, Vector2i(0, 1))
	game.drag(Vector2i(4, 1))
	game.release()
	t.check(game.line_done(0, 1), "a drag fills a row")
	# Hints alone finish a board, wrong crosses included.
	game.deal(20)
	for y in 8:
		game.cross(Vector2i(3, y))
	for i in 400:
		if not game.done:
			game.hint()
	t.check(game.done and game.mistakes == 0, "hints alone get there")
	# Holding marks a square.
	game.deal(4)
	game.press(0, Vector2i(4, 0))
	for frame in 30:
		game.advance(t.DT)
	t.check(game.cell(Vector2i(4, 0)) == Inkling.CROSS, "holding marks a square empty")
	game.free()
