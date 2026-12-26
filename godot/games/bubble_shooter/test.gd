extends RefCounted

const Game := preload("res://games/bubble_shooter/bubble_shooter.gd")
const Save := preload("res://shared/save.gd")

var looks := 32  # directions compared before a shot
var shake := 0.0  # how far off the finger is, in radians
var blind := false
var hurry := false
var _noise := RandomNumberGenerator.new()
var _wait := 0
var _shot := 0.0


func step(game: Node) -> void:
	if game.can_shoot():
		_wait += 1
		if _wait == 8:
			_shot = _choose(game)
		if _wait >= 8:
			game.aim(_shot)
		if _wait >= (8 if hurry else 50):
			_wait = 0
			game.aim(_shot + _noise.randfn() * shake)
			game.shoot()
	game.advance(1.0 / 60)


## Most bubbles gone, else next to one of its kind, as high as can be.
func _choose(game: Node) -> float:
	if blind:
		return _noise.randf_range(-PI + 0.3, -0.3)
	var best := -PI / 2.0
	var most := -INF
	var seen := {}
	for i in looks:
		var angle := lerpf(-PI + Game.FLATTEST + 0.02, -Game.FLATTEST - 0.02, (i + 0.5) / looks)
		var cell: Vector2i = game.trace(angle)[1]
		if seen.has(cell):
			continue
		seen[cell] = true
		var worth := _worth(game, cell, game.loaded)
		if worth > most:
			most = worth
			best = angle
	return best


func _worth(game: Node, cell: Vector2i, kind: int) -> float:
	var all: Dictionary = game.board.duplicate()
	all[cell] = kind
	var alike := Game.group(all, cell)
	if alike.size() < 3:
		return alike.size() - cell.y * 0.1
	for one in alike:
		all.erase(one)
	return 10.0 + alike.size() + Game.loose(all).size() * 1.5


## A shot being aimed round the wall.
func pose(game: Node) -> void:
	game.deal(14)
	for i in 5:
		_noise.seed = i
		game.aim(_choose(game))
		game.shoot()
		while game.flying or not game._falls.is_empty():
			game.advance(1.0 / 60)
	var best := -2.4
	var most := -INF
	for i in 60:
		var angle := -2.75 + i * 0.012
		var way: Array = game.trace(angle)
		if way[0].size() >= 3 and _worth(game, way[1], game.loaded) > most:
			most = _worth(game, way[1], game.loaded)
			best = angle
	game.aim(best)


## mode "0.02/9": the hand and the level.
func whole(t: RefCounted, number: int, mode := "0/1") -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	var game: Node = t.open("bubble_shooter", number * 7919)
	shake = float(mode.get_slice("/", 0))
	_noise.seed = number
	hurry = true
	blind = blind or mode.begins_with("9")
	game.deal(int(mode.get_slice("/", 1)))
	var time := 0.0
	var shots := 0
	while not game.over and time < 900.0:
		var before: bool = game.flying
		step(game)
		if game.flying and not before:
			shots += 1
			time += 2.5  # a person looks and aims
		time += 1.0 / 60
	var result := {"ended": game.over, "seconds": time, "won": game.board.is_empty(),
		"share": [float(game.board.is_empty()), float(shots), float(game.ceiling), float(game.board.size())]}
	game.free()
	return result


func run(t: RefCounted) -> void:
	_check_rules(t)
	for level in 80:
		var made := Game.build(level + 1, 6)
		if not Game.loose(made).is_empty() or made.size() < 25:
			t.check(false, "level %d hangs together" % (level + 1))
	t.check(Game.build(7, 4) == Game.build(7, 4), "a level is always the same")
	var won := 0
	for level: int in [1, 3, 8, 14]:
		var result := whole(t, level, "0.01/%d" % level)
		t.check(result.ended, "a try always ends")
		won += int(result.won)
		if level <= 3:
			t.check(result.won, "level %d is easy" % level)
	t.check(won >= 3, "later levels can be cleared")
	blind = true
	t.check(not whole(t, 1, "0/12").won, "shooting anywhere loses")


func _check_rules(t: RefCounted) -> void:
	var game: Node = t.open("bubble_shooter", 1)
	# What the dotted line shows is what happens.
	var same := true
	for i in 20:
		game.deal(5)
		game.aim(lerpf(-2.9, -0.24, i / 19.0))
		var goal: Vector2i = game.trace(game.angle)[1]
		var kept: Dictionary = game.board.duplicate()
		t.check(not kept.has(goal) and goal.x >= 0 and goal.x < Game.wide(goal.y), "a free cell")
		game.shoot()
		for frame in 200:
			if game.flying:
				game.advance(t.DT)
		same = same and (game.board.has(goal) or game.board.size() < kept.size())
	t.check(same, "a shot goes where the line shows")
	t.check(game.trace(-0.5)[0].size() >= 3, "a flat shot comes off the wall")

	game.deal(1)
	game.board = {Vector2i(4, 0): 0, Vector2i(5, 0): 0, Vector2i(5, 1): 1, Vector2i(5, 2): 2, Vector2i(9, 0): 1}
	game.loaded = 0
	game._goal = Vector2i(4, 1)
	game._land()
	t.check(game.board.keys() == [Vector2i(9, 0)], "three alike pop and what hung from them falls")
	t.check(game.loaded == 1, "the next bubble is of a kind still there")
	game.board = {Vector2i(4, 0): 0, Vector2i(5, 0): 1}
	game.loaded = 0
	game._goal = Vector2i(3, 0)
	game.chances = 1
	game._land()
	t.check(game.board.size() == 3 and game.ceiling == 1, "two alike stay, and the ceiling comes down")
	t.check(game.chances == game.patience(), "then counting starts again")
	game.board = {Vector2i(4, 0): 1, Vector2i(4, 12): 0}
	game._goal = Vector2i(4, 11)
	game.loaded = 2
	game._land()
	t.check(game.over, "too low ends the try")
	game.restart()
	game.loaded = 0
	game.spare = 1
	game.swap()
	t.check(game.loaded == 1 and game.spare == 0, "the two can be swapped")
	game.free()
