extends RefCounted

const TipOver := preload("res://games/tip_over/tip_over.gd")

var _answer: Array = []
var _level := 0
var _wait := 0


## The shortest list of rolls that solves a board, or an empty one if none does.
static func solve(cells: Dictionary) -> Array:
	var start := TipOver.start_of(cells)
	var first := Vector4i(start.x, start.y, start.z, 0)
	var came := {first: null}
	var queue: Array[Vector4i] = [first]
	var next := 0
	while next < queue.size():
		var at := queue[next]
		next += 1
		for way in TipOver.WAYS:
			var to := TipOver.rolled(Vector3i(at.x, at.y, at.z), way)
			if not TipOver.holds(cells, to, at.w):
				continue
			var key := Vector4i(to.x, to.y, to.z, TipOver.pressed(cells, to, at.w))
			if came.has(key):
				continue
			came[key] = [at, way]
			if TipOver.is_home(cells, to):
				var path := []
				while came[key] != null:
					path.push_front(came[key][1])
					key = came[key][0]
				return path
			queue.append(key)
	return []


## Plays the answer without hurrying, so pictures show the board in use.
func step(game: Node) -> void:
	if game.moves == 0 and (_answer.is_empty() or _level != game.level):
		_level = game.level
		_answer = solve(game.board)
	_wait += 1
	if game.phase == TipOver.READY and _wait % 30 == 0 and game.moves < _answer.size():
		game.move(_answer[game.moves])
	game.advance(1.0 / 60)


func run(t: RefCounted) -> void:
	_rules(t)
	var count := TipOver.boards().size()
	t.check(count >= 60, "enough boards, got %d" % count)
	var seen := {}
	for number in range(1, count + 9):
		var rows := TipOver.rows_of(number)
		var best := solve(TipOver.read(rows)).size()
		t.check(best > 0, "board %d can be solved" % number)
		t.check(best == TipOver.par_of(number), "board %d has a true target" % number)
		t.check(not seen.has(rows), "board %d is new" % number)
		seen[rows] = true

	# Real play through the public moves, on boards from the whole range.
	var game: Node = t.open("tip_over")
	for number in [1, 2, 3, 12, 30, 45, count, count + 5, count + 700]:
		game.deal(number)
		_answer = []
		for frame in 60 * 60:
			if game.hud.is_open():
				break
			step(game)
		t.check(game.phase == TipOver.DONE and game.moves == game.par, "bot clears board %d" % number)
		game.hud._close_panel(true)

	# Rolling off costs the move, not the board.
	game.deal(1)
	for i in 8:
		game.move(Vector2i.LEFT)
		for frame in 60:
			game.advance(t.DT)
	t.check(game.falls > 0 and game.phase == TipOver.READY, "a fall puts the block back")
	t.check(TipOver.holds(game.board, game.block, game.open), "the block is back on tiles")
	game.free()


func _rules(t: RefCounted) -> void:
	for lie in 3:
		for way in TipOver.WAYS:
			var from := Vector3i(4, 4, lie)
			t.check(TipOver.rolled(TipOver.rolled(from, way), -way) == from, "a roll can be undone")
	var cells := TipOver.read(["S#wA", "a##O"])
	t.check(TipOver.holds(cells, Vector3i(1, 0, TipOver.ALONG_X), 0), "lying on a weak tile is safe")
	t.check(not TipOver.holds(cells, Vector3i(2, 0, TipOver.STAND), 0), "standing on a weak tile is not")
	t.check(not TipOver.holds(cells, Vector3i(2, 0, TipOver.ALONG_X), 0), "a lowered bridge is a gap")
	t.check(TipOver.holds(cells, Vector3i(2, 0, TipOver.ALONG_X), 1), "a raised bridge holds")
	t.check(TipOver.pressed(cells, Vector3i(0, 1, TipOver.ALONG_X), 0) == 0, "a pad needs a standing block")
	t.check(TipOver.pressed(cells, Vector3i(0, 1, TipOver.STAND), 0) == 1, "a standing block presses it")
