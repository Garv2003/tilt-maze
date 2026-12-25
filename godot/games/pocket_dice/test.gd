extends RefCounted

const Game := preload("res://games/pocket_dice/pocket_dice.gd")
const KEEP := 9

enum { CARELESS, BEGINNER, STRONG }

static var _hopes := {}

var _wait := 0


func step(game: Node) -> void:
	_wait += 1
	if _wait % 45 == 0 and game.pausing <= 0.0:
		act(game, STRONG)
	game.advance(1.0 / 60)


func act(game: Node, skill: int) -> void:
	var cell := choose(game, skill)
	if cell == KEEP:
		game.swap()
	else:
		game.place(cell)


static func choose(game: Node, skill: int) -> int:
	var free: Array[int] = []
	for cell in 9:
		if game.cells[cell] == Game.EMPTY:
			free.append(cell)
	if skill == CARELESS:
		return free[game.rng.randi() % free.size()]
	if skill == BEGINNER:
		# Takes points now, or puts equal dice next to each other. Never keeps.
		var best := free[0]
		var top := -1.0
		for cell in free:
			var worth: float = game.gain(cell, game.current) + game.rng.randf() * 0.5
			for line in Game.LINES:
				if cell in line:
					for other in line:
						worth += 0.6 * int(game.cells[other] == game.current)
			if worth > top:
				top = worth
				best = cell
		return best
	var here := _best(game, game.current)
	if game.kept == Game.NONE:
		var usual := 0.0
		for die in range(1, 7):
			usual += _best(game, die)[1] / 6.0
		return KEEP if here[1] < usual - 0.7 else here[0]
	return KEEP if _best(game, game.kept)[1] > here[1] + 0.01 else here[0]


## The cell that leaves most to hope for, and how much that is.
static func _best(game: Node, die: int) -> Array:
	var best := [0, -INF]
	for cell in 9:
		if game.cells[cell] != Game.EMPTY:
			continue
		var hope := 0.0
		for line in Game.LINES:
			if cell in line:
				var before := [game.cells[line[0]], game.cells[line[1]], game.cells[line[2]]]
				var after := before.duplicate()
				after[line.find(cell)] = die
				hope += _hope(after) - _hope(before)
		if hope > best[1]:
			best = [cell, hope]
	return best


## Mean pay of a line when its empty cells are filled by chance.
static func _hope(line: Array) -> float:
	if Game.BLOCKED in line:
		return 0.0
	var key: int = line[0] * 49 + line[1] * 7 + line[2]
	if _hopes.has(key):
		return _hopes[key]
	var at := line.find(Game.EMPTY)
	var sum := 0.0
	if at == -1:
		sum = Game.pay(line[0], line[1], line[2])
	else:
		for die in range(1, 7):
			var next := line.duplicate()
			next[at] = die
			sum += _hope(next) / 6.0
	_hopes[key] = sum
	return sum


static func measure(t: RefCounted, skill: int, runs: int) -> Dictionary:
	var game: Node = t.open("pocket_dice")
	var bot: RefCounted = new()
	var scores: Array[int] = []
	var trays: Array[int] = []
	var first := 0
	var fifth := 0
	for number in runs:
		game.rng.seed = number + 1
		game.restart()
		while not game.over:
			if game.pausing > 0.0:
				game.advance(2.0)
			bot.act(game, skill)
		scores.append(game.score)
		trays.append(game.tray)
		first += int(game.tray > 1)
		fifth += int(game.tray > 5)
	game.free()
	scores.sort()
	trays.sort()
	return {"score": scores[runs / 2], "low": trays[runs / 10], "tray": trays[runs / 2], "high": trays[runs * 9 / 10], "first": float(first) / runs, "fifth": float(fifth) / runs}


func run(t: RefCounted) -> void:
	_rules(t)
	_look(t)
	_input(t)
	var strong := measure(t, STRONG, 40)
	var beginner := measure(t, BEGINNER, 60)
	var careless := measure(t, CARELESS, 60)
	t.check(strong.fifth >= 0.9, "a strong player passes five trays, %s" % strong)
	t.check(beginner.first >= 0.9, "a beginner passes the first tray, %s" % beginner)
	t.check(strong.score >= beginner.score * 1.7, "skill pays, %s against %s" % [strong, beginner])
	t.check(beginner.score >= careless.score * 1.2, "care pays, %s against %s" % [beginner, careless])
	var game: Node = t.play("pocket_dice", 4, 600.0)
	t.check(game.over and game.hud.is_open(), "a run ends")
	game.free()


func _rules(t: RefCounted) -> void:
	t.check(Game.pay(3, 3, 5) == 1 and Game.pay(5, 3, 3) == 1 and Game.pay(3, 5, 3) == 1, "a pair pays 1")
	t.check(Game.pay(2, 4, 3) == 5 and Game.pay(4, 5, 6) == 5, "a run pays 5 in any order")
	t.check(Game.pay(1, 2, 4) == 0 and Game.pay(6, 1, 2) == 0, "gaps pay nothing")
	t.check(Game.pay(4, 4, 4) == 10 and Game.pay(6, 6, 6) == 20, "triples pay 10, sixes 20")
	t.check(Game.pay(0, 0, 0) == 0 and Game.pay(-1, 3, 3) == 0, "empty and closed cells pay nothing")
	t.check([1, 2, 3, 4].map(Game.goal_at) == [4, 12, 24, 40], "goals climb")

	var game: Node = t.open("pocket_dice")
	for i in 9:
		game.current = 6
		t.check(game.place(i), "cell %d takes a die" % i)
	t.check(game.score == 160, "nine sixes pay eight lines, got %d" % game.score)
	t.check(not game.place(0), "a full tray takes no die")
	game.swap()
	t.check(game.kept == Game.NONE, "nor can one be kept in the pause")
	for frame in 120:
		game.advance(t.DT)
	t.check(game.tray == 2 and game.cells.count(Game.EMPTY) == 9, "the next tray is empty")
	game.current = 2
	game.place(4)
	t.check(not game.place(4), "a taken cell is refused")
	game.current = 5
	game.swap()
	t.check(game.kept == 5, "a die is kept")
	game.current = 3
	game.swap()
	t.check(game.kept == 3 and game.current == 5, "and traded")

	# 1 2 4 / 5 ... pays too little for a high goal.
	game.tray = 9
	game.score = 0
	game.cells.assign([1, 2, 4, 4, 5, 1, 2, 1, 0])
	game.current = 5
	game.place(8)
	t.check(game.over, "a run ends below the goal")
	t.check(not game.place(8), "nothing moves after the end")
	game.restart()
	t.check(game.tray == 1 and game.score == 0 and game.kept == Game.NONE and not game.over, "restart clears all")

	# One closed cell from the fourth tray on, never the middle.
	for number in 60:
		game.tray = 3 + number % 5
		game._next_tray()
		t.check(game.cells.count(Game.BLOCKED) == 1 and game.cells[4] == Game.EMPTY, "one cell is closed")
	var counts := [0, 0, 0, 0, 0, 0, 0]
	for i in 6000:
		game._roll()
		counts[game.current] += 1
	t.check(counts[0] == 0 and counts.slice(1).min() > 880 and counts.max() < 1120, "all faces come equally often, %s" % [counts])
	game.free()


## The number shown on top is the number that counts.
func _look(t: RefCounted) -> void:
	for value in range(1, 7):
		t.check((Game.face_up(value) * Game.side_of(value)).is_equal_approx(Vector3.UP), "%d is on top" % value)
		t.check(Game.side_of(value) == -Game.side_of(7 - value), "%d is opposite %d" % [value, 7 - value])


func _input(t: RefCounted) -> void:
	var game: Node = t.open("pocket_dice")
	game.refresh()
	for cell in 9:
		var at: Vector2 = game._camera.unproject_position(Game._cell_at(cell))
		t.check(game.get("_input").cell_at(at) == Vector2i(cell % 3, cell / 3), "a tap finds cell %d" % cell)
	var event := InputEventScreenTouch.new()
	event.pressed = true
	var grid: Node = game.get("_input")
	event.position = game._camera.unproject_position(Game.KEEP_AT)
	var die: int = game.current
	game._unhandled_input(event)
	t.check(game.kept == die, "a tap keeps the die")
	event.position = game._camera.unproject_position(Game._cell_at(5))
	die = game.current
	grid._unhandled_input(event)
	t.check(game.cells[5] == die, "a tap places it")
	game.free()
