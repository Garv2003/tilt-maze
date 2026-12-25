extends RefCounted

const Game := preload("res://games/last_peg/last_peg.gd")

var _wait := 0


## Plays the known way without hurrying, picking each peg first.
func step(game: Node) -> void:
	_wait += 1
	if not game.done and _wait % 40 == 20:
		game.press(game.find_way().x)
	elif not game.done and _wait % 40 == 0:
		var way: Vector3i = game.find_way()
		game.jump_to(way.x, way.z)
	game.advance(1.0 / 60)


## Share of games won by jumping at random.
static func luck(board: Dictionary, chance: RandomNumberGenerator, runs: int) -> float:
	var all := Game.jumps_of(board.rows)
	var won := 0
	for run in runs:
		var now := start_of(board.rows)
		while true:
			# The first allowed jump from a random place in the list.
			var from := chance.randi()
			var found := false
			for i in all.size():
				var jump := all[(from + i) % all.size()]
				if Game.allows(now, jump):
					now = Game.after(now, jump)
					found = true
					break
			if not found:
				break
		won += int(now & now - 1 == 0)
	return float(won) / runs


static func start_of(rows: Array) -> int:
	var wide: int = rows[0].length()
	var now := 0
	for i in wide * rows.size():
		now |= int(rows[i / wide][i % wide] == "*") << i
	return now


func run(t: RefCounted) -> void:
	_boards(t)
	_rules(t)
	_hints(t)
	_by_hand(t)
	var game: Node = t.open("last_peg")
	for number in [1, 2, 3, 20, 45, 60, 61, 75, 2000]:
		game.deal(number)
		for frame in 60 * 60:
			if game.hud.is_open():
				break
			step(game)
		t.check(game.done and game.has(game.goal), "bot ends board %d in the ring" % number)
		game.hud._close_panel(true)
	game.free()


## Every shipped and later board is solved by its own way, by plain rules.
func _boards(t: RefCounted) -> void:
	var count := Game.levels().size()
	t.check(count >= 60, "enough boards, got %d" % count)
	var seen := {}
	for number in range(1, count + 61):
		var began := Time.get_ticks_usec()
		var board := Game.board_of(number)
		t.check(Time.get_ticks_usec() - began < 60000, "board %d is ready at once" % number)
		t.check(not seen.has(board.rows), "board %d is new" % number)
		seen[board.rows] = true
		var all := Game.jumps_of(board.rows)
		var now := start_of(board.rows)
		t.check(Game.count_of(now) * 2 - 2 == board.path.size(), "board %d has a whole way" % number)
		for i in range(0, board.path.size(), 2):
			var jump := Vector3i(board.path[i], (int(board.path[i]) + int(board.path[i + 1])) / 2, board.path[i + 1])
			t.check(jump in all and Game.allows(now, jump), "board %d: jump %s is allowed" % [number, jump])
			now = Game.after(now, jump)
		t.check(now == 1 << int(board.path[-1]), "board %d leaves one peg" % number)
	var last: Dictionary = Game.board_of(60)
	t.check(Game.count_of(start_of(last.rows)) == 32, "board 60 is the full cross")
	var chance := RandomNumberGenerator.new()
	chance.seed = 1
	for number in [1, 2, 3]:
		t.check(luck(Game.board_of(number), chance, 60) >= 0.4, "board %d is easy" % number)
	t.check(luck(Game.board_of(50), chance, 60) <= 0.05, "board 50 is not")


func _rules(t: RefCounted) -> void:
	var game: Node = t.open("last_peg")
	_put(game, ["o**o", "oo*o", "oooo"])
	t.check(game.moves().size() == 3, "three jumps, got %s" % [game.moves()])
	t.check(not game.jump_to(1, 2) and not game.jump_to(1, 9), "a jump needs a peg to jump over")
	t.check(not game.jump_to(2, 1), "and a free hole")
	t.check(game.jump_to(1, 3), "over the neighbour into the hole")
	t.check(not game.has(1) and not game.has(2) and game.has(3), "the neighbour is gone")
	t.check(game.is_stuck(), "two pegs apart are stuck")
	var stuck: int = game.pegs
	game.undo()
	t.check(game.pegs != stuck and game.has(1) and game.has(2) and not game.has(3), "undo brings both back")
	game.undo()
	t.check(game.moves().size() == 3, "undo stops at the start")

	# No jump runs over the edge into the next row, or over a missing cell.
	_put(game, ["oo**", "oooo", "oooo"])
	t.check(game.moves().size() == 1 and game.moves()[0].z == 1, "the edge stops a jump")
	_put(game, ["*#oo", "*ooo", "#ooo"])
	t.check(game.moves().is_empty(), "no jump into a missing cell")

	# A whole board forwards, all the way back, and forwards again.
	for number in [30, 60]:
		game.deal(number)
		var before: Array[int] = []
		for i in range(0, game.path.size() - 2, 2):
			before.append(game.pegs)
			t.check(game.jump_to(game.path[i], game.path[i + 1]), "jump %d" % i)
		while not before.is_empty():
			game.undo()
			t.check(game.pegs == before.pop_back(), "undo gives back every position")
	game.deal(1)
	game.jump_to(game.path[0], game.path[1])
	t.check(game.done, "board 1 is one jump")
	game.undo()
	t.check(game.done, "a finished board stays finished")
	game.free()


func _hints(t: RefCounted) -> void:
	var game: Node = t.open("last_peg")
	var chance := RandomNumberGenerator.new()
	chance.seed = 4
	var slowest := 0
	for number in [5, 12, 18, 25, 33, 48, 60]:
		game.deal(number)
		# Off the known way, a hint must be right or say that it sees none.
		for i in 3:
			var can: Array[Vector3i] = game.moves()
			if can.is_empty():
				break
			var jump: Vector3i = can[chance.randi() % can.size()]
			game.jump_to(jump.x, jump.z)
		var began := Time.get_ticks_usec()
		var way: Vector3i = game.find_way()
		slowest = maxi(slowest, Time.get_ticks_usec() - began)
		if way.x != Game.NONE:
			for i in 40:
				if game.done:
					break
				way = game.find_way()
				if way.x == Game.NONE:
					break
				game.jump_to(way.x, way.z)
			t.check(game.done, "following hints solves board %d" % number)
		game.hint()
	t.check(slowest < 45000, "a hint is quick, took %d ms" % (slowest / 1000))
	game.free()


func _by_hand(t: RefCounted) -> void:
	var game: Node = t.open("last_peg")
	_put(game, ["o**o", "oo*o", "oooo"])
	_send(game, 1, true)
	_send(game, 1, false)
	t.check(game.picked == 1, "a tap picks a peg")
	_send(game, 3, true)
	_send(game, 3, false)
	t.check(game.has(3) and not game.has(2), "a tap on the hole jumps")
	game.undo()
	_send(game, 2, true)
	_send(game, 10, false)
	t.check(game.has(10) and not game.has(6), "a peg can be dragged")
	game.undo()
	_send(game, 1, true)
	_send(game, 1, false)
	_send(game, 1, true)
	_send(game, 1, false)
	t.check(game.has(3), "a second tap takes the only way")
	game.undo()
	_send(game, 6, true)
	_send(game, 6, false)
	t.check(game.picked == Game.NONE, "a peg without a jump is not picked")
	_send(game, 10, true)
	_send(game, 10, false)
	t.check(game.has(10), "a hole only one peg reaches needs no picking")
	game.free()


func _put(game: Node, rows: Array) -> void:
	game.deal(1)
	game.size = Vector2i(rows[0].length(), rows.size())
	game.jumps = Game.jumps_of(rows)
	game.pegs = start_of(rows)
	game.holes = start_of(rows.map(func(row: String) -> String: return row.replace("o", "*")))
	game.goal = 0
	game._known.clear()


func _send(game: Node, cell: int, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = game.spot(cell)
	event.pressed = down
	game._unhandled_input(event)
