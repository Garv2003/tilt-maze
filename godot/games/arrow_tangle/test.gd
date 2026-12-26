extends RefCounted

const Save := preload("res://shared/save.gd")
const Tangle := preload("res://games/arrow_tangle/tangle.gd")

var _wait := 0


## Sends any arrow that is free.
func step(game: Node) -> void:
	_wait += 1
	if _wait % 24 == 0 and not game.over:
		for i in game.board.arrows.size():
			if not game.board.arrows[i].is_empty() and Tangle.ahead(game.board, i) < 0:
				game.send(i)
				break
	game.advance(1.0 / 60)


func pose(game: Node) -> void:
	game.deal(16)
	for i in 100:
		step(game)
	while game._flying.is_empty() or game._flying[0][1] < 1.2:
		step(game)


## Taps like somebody who follows the way only `care` of the time. Gives
## the hearts left, 0 when lost.
func whole(level: int, care: float, rng: RandomNumberGenerator) -> int:
	var board := Tangle.make(level)
	var hearts := 3
	var left: Array = range(board.arrows.size())
	while not left.is_empty() and hearts > 0:
		var which: int = left[rng.randi_range(0, left.size() - 1)]
		if Tangle.ahead(board, which) < 0:
			board.arrows[which] = []
			left.erase(which)
		elif rng.randf() > care:
			hearts -= 1
	return hearts


func run(t: RefCounted) -> void:
	var times: Array[int] = []
	var early := 0.0
	var late := 0.0
	for level in range(1, 61):
		var began := Time.get_ticks_usec()
		var board := Tangle.make(level)
		if level > 30:
			times.append(Time.get_ticks_usec() - began)
		var used := {}
		var free := 0
		for i in board.arrows.size():
			var arrow: Array = board.arrows[i]
			t.check(arrow.size() >= 2, "arrows have a direction")
			free += int(Tangle.ahead(board, i) < 0)
			for k in arrow.size():
				t.check(not used.has(arrow[k]) and Tangle.inside(arrow[k], board.size), "arrows never overlap")
				used[arrow[k]] = true
				t.check(k == 0 or (arrow[k] - arrow[k - 1]).length_squared() == 1, "arrows are in one piece")
		if level <= 10:
			early += float(free) / board.arrows.size() / 10.0
		elif level > 50:
			late += float(free) / board.arrows.size() / 10.0
			t.check(used.size() > board.size.x * board.size.y * 0.8, "late boards are full, level %d: %d" % [level, used.size()])
		# Take off whatever is free until nothing is left.
		var left: int = board.arrows.size()
		t.check(left >= 3, "level %d has arrows" % level)
		var moved := true
		while moved:
			moved = false
			for i in board.arrows.size():
				if not board.arrows[i].is_empty() and Tangle.ahead(board, i) < 0:
					board.arrows[i] = []
					left -= 1
					moved = true
		t.check(left == 0, "level %d can be emptied" % level)
	t.check(late < early * 0.6, "fewer free arrows later, %.2f and %.2f" % [early, late])
	times.sort()
	print("      arrow_tangle: late boards take %.1f ms, free at the start %.2f early, %.2f late" % [times[times.size() / 2] / 1000.0, early, late])

	var game: Node = t.open("arrow_tangle")
	for level: int in [1, 9, 40]:
		game.deal(level)
		for frame in 60 * 60:
			if game.hud.is_open():
				break
			step(game)
		t.check(game.left == 0 and game.hearts == 3, "bot clears level %d" % level)
		t.check(Save.best("arrow_tangle") == level, "level %d is saved" % level)
		game.hud._close_panel(true)

	# A blocked arrow stays and costs a heart; three end the board.
	game.deal(12)
	game.refresh()
	var stuck := 0
	while Tangle.ahead(game.board, stuck) < 0:
		stuck += 1
	var count: int = game.left
	for tries in 3:
		t.check(game.hearts == 3 - tries, "a wrong tap costs one heart")
		var at: Vector2 = game._centre(Vector2(game.board.arrows[stuck][1]))
		for down in [true, false]:
			var event := InputEventScreenTouch.new()
			event.pressed = down
			event.position = at
			game._grid._unhandled_input(event)
		for i in 30:
			game.advance(t.DT)
	t.check(game.over and game.left == count, "nothing left the board")
	for i in 60:
		game.advance(t.DT)
	t.check(game.hud.is_open() and Save.best("arrow_tangle") == 40, "a lost board is not saved")
	game.hud._close_panel(true)
	game.restart()
	t.check(game.hearts == 3 and game.left == count, "hearts return")
	game.hint()
	t.check(Tangle.ahead(game.board, game._shown) < 0, "a hint shows a free arrow")

	# Keys: walk to it and press Space.
	var goal: Vector2i = game.board.arrows[game._shown][0]
	for step in [["ui_right", goal.x - game._grid.cursor.x], ["ui_left", game._grid.cursor.x - goal.x], ["ui_down", goal.y - game._grid.cursor.y], ["ui_up", game._grid.cursor.y - goal.y], ["ui_accept", 1]]:
		for i in maxi(step[1], 0):
			var press := InputEventAction.new()
			press.action = step[0]
			press.pressed = true
			game._grid._unhandled_input(press)
	t.check(game.left == count - 1, "keys can send it")
	game.free()

	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var said := ""
	for care: float in [0.97, 0.93, 0.8]:
		var won := 0
		for level in range(1, 11):
			for i in 5:
				won += int(whole(level, care, rng) > 0)
		said += " %d%%" % (won * 2)
		t.check(care < 0.9 or won >= 35, "the first ten levels are no wall, %d of 50" % won)
	print("      arrow_tangle: levels 1-10 won with 3, 7 and 20 slips in 100 looks:", said)
