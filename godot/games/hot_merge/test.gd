extends RefCounted

const HotMerge := preload("res://games/hot_merge/hot_merge.gd")
const WAYS: Array[Vector2i] = [Vector2i.LEFT, Vector2i.DOWN, Vector2i.RIGHT, Vector2i.UP]

var _wait := 0


## Looks two swipes ahead and swipes about four times a second.
func step(game: Node) -> void:
	game.advance(1.0 / 60)
	_wait += 1
	if _wait % 15 == 0 and not game.over:
		game.swipe(best_way(game.board, game.hot, game.heat))


static func best_way(board: PackedInt32Array, hot: int, heat: int) -> Vector2i:
	var best := WAYS[0]
	var top := -INF
	for way in WAYS:
		var now := HotMerge.slide(board, hot, heat, way)
		if not now.changed:
			continue
		var worth: float = now.gain
		var after := -200.0
		for next in WAYS:
			var then := HotMerge.slide(now.board, now.hot, now.heat, next)
			if then.changed:
				after = maxf(after, then.gain + room(then.board))
		worth += after
		if worth > top:
			top = worth
			best = way
	return best


## Free cells are good, and so are big numbers in one corner.
static func room(board: PackedInt32Array) -> float:
	var worth := 0.0
	for cell in 16:
		if board[cell] == 0:
			worth += 24.0
		else:
			worth += board[cell] * 0.25 * (3 - cell % 4 + cell / 4) / 6.0
	return worth


func run(t: RefCounted) -> void:
	var smart: Array[int] = []
	var wild: Array[int] = []
	for number in 5:
		var game: Node = t.open("hot_merge", number)
		while not game.over and game.swipes < 300:
			game.swipe(best_way(game.board, game.hot, game.heat))
		smart.append(game.score)
		game.free()
	var short := 999
	for number in 20:
		var game: Node = t.open("hot_merge", number)
		var chance := RandomNumberGenerator.new()
		chance.seed = number
		while not game.over:
			game.swipe(WAYS[chance.randi() % 4])
		wild.append(game.score)
		short = mini(short, game.swipes)
		for frame in 120:
			game.advance(t.DT)
		t.check(game.hud.is_open(), "a full board ends the run")
		game.free()
	smart.sort()
	wild.sort()
	t.check(smart[2] > wild[10] * 3, "planning beats random play: %d and %d" % [smart[2], wild[10]])
	t.check(short >= 40, "even random play lasts a while: %d swipes" % short)

	# The rules.
	var left := Vector2i.LEFT
	var now := HotMerge.slide(row([2, 2, 4, 0]), -1, 2, left)
	t.check(now.board == row([4, 4, 0, 0]) and now.gain == 4 and now.hot == 0, "a merge becomes hot")
	now = HotMerge.slide(now.board, now.hot, now.heat, left)
	t.check(now.board == row([8, 0, 0, 0]) and now.gain == 16 and now.heat == 3, "the hot tile pays twice")
	now = HotMerge.slide(row([2, 2, 2, 2]), -1, 2, left)
	t.check(now.board == row([4, 4, 0, 0]), "a tile merges once per swipe")
	now = HotMerge.slide(row([8, 0, 2, 0]), 0, 5, Vector2i.RIGHT)
	t.check(now.hot == 2 and now.heat == 2, "the hot tile slides along and cools")
	now = HotMerge.slide(row([8, 2, 2, 0]), 0, 5, left)
	t.check(now.hot == 1 and now.heat == 2 and now.gain == 4, "another merge takes the heat")
	t.check(not HotMerge.slide(row([8, 2, 0, 0]), 0, 2, left).changed, "a blocked swipe does nothing")
	for number in 50:
		var game: Node = t.open("hot_merge", number)
		var joins := false
		for way in WAYS:
			joins = joins or not HotMerge.slide(game.board, -1, 2, way).merged.is_empty()
		t.check(joins, "run %d can join at once" % number)
		game.free()


static func row(numbers: Array) -> PackedInt32Array:
	var board := PackedInt32Array(numbers)
	board.resize(16)
	return board
