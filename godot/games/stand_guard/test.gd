extends RefCounted

const Game := preload("res://games/stand_guard/stand_guard.gd")

## Seconds to look, choose and carry one animal, and how badly places are judged.
const THINK := {"10": 2.7, "20": 1.6, "24": 1.6, "50": 2.1}
const BLUR := {"10": 0.5, "20": 0.2, "24": 0.2, "50": 0.28}

var person: RefCounted
var lazy := false  # finds good places once for each garden, then only watches
var _rng := RandomNumberGenerator.new()
var _wait := 1.0
var _placed := {}
var _known := {}
var _garden: Array[Vector2i] = []


func _init() -> void:
	_rng.seed = 9


func step(game: Node) -> void:
	_wait -= 1.0 / 60
	if _wait <= 0.0 and not game.over:
		_wait = 1.2 if person == null else THINK[person.age] * _rng.randf_range(0.7, 1.4)
		_carry(game)
	game.advance(1.0 / 60)


## Moves the one animal that gains most, or fetches the berry with one that has
## nothing to do.
func _carry(game: Node) -> void:
	var path: Array[Vector2i] = game.path
	var ahead := _soon(game)
	var gain := 0.35
	var who := -1
	var where := Vector2i.ZERO
	var idle := -1
	var least := 0.4
	for kind in 4:
		var guard: Dictionary = game.guards[kind]
		if guard.wait > 0.5:
			continue
		var now := _worth(game, kind, guard.cell, ahead)
		if now < least:
			least = now
			idle = kind
		if lazy and _placed.get(kind) == path[0] * 10 + path[-1]:
			continue
		for cell: Vector2i in game._grass():
			if cell == guard.cell or game.guard_on(cell) >= 0:
				continue
			var worth := _worth(game, kind, cell, ahead) * 0.88 - now
			if person:
				worth *= 1.0 + _rng.randfn() * BLUR[person.age]
			if worth > gain:
				gain = worth
				who = kind
				where = cell
	if game.berry.x >= 0 and idle >= 0 and not lazy:
		game.send(idle, game.berry)
		return
	if who < 0 or person and person.slips():
		return
	if lazy:
		_placed[who] = path[0] * 10 + path[-1]
	game.send(who, where)


## How busy each path cell will be over the next seconds. An empty garden
## counts every cell alike.
func _soon(game: Node) -> Dictionary:
	var busy := {}
	for i in game.path.size():
		busy[game.path[i]] = 0.12 if game.beetles.is_empty() or lazy else 0.0
	if lazy:
		return busy
	for one in game.beetles:
		var danger: float = 0.6 + one.far / game._long
		for k in 8:
			var cell: Vector2i = game.cell_of(one.far + game.pace(one.kind) * (0.6 + k * 0.6))
			if cell.x >= 0:
				busy[cell] += 0.12 * danger * minf(one.life, 4.0)
	return busy


func _worth(game: Node, kind: int, cell: Vector2i, busy: Dictionary) -> float:
	var sum := 0.0
	for step: Vector2i in _held(game, kind, cell):
		sum += busy[step]
	if kind == Game.SNAIL:
		# Best next to where another one hits.
		var near := 0.0
		for other in 3:
			var theirs := _held(game, other, game.guards[other].cell)
			for step: Vector2i in _held(game, kind, cell):
				if step in theirs:
					near += busy[step]
		return sum * 0.3 + near * 0.5
	return sum


## The path cells a guard reaches from a cell, kept until the garden changes.
func _held(game: Node, kind: int, cell: Vector2i) -> Array:
	if _garden != game.path:
		_garden = game.path.duplicate()
		_known.clear()
	var key := Vector3i(cell.x, cell.y, kind)
	if not _known.has(key):
		_known[key] = game.path.filter(func(step: Vector2i) -> bool: return Game.reaches(kind, cell, step))
	return _known[key]


func pose(game: Node) -> void:
	for frame in 60 * 200:
		step(game)
		if game.wave >= 3 and game.beetles.size() >= 5 and game._hits.any(func(hit: Dictionary) -> bool: return hit.kind == Game.FROG) and game.beetles.any(func(one: Dictionary) -> bool: return one.kind == Game.BIG and one.far > 900.0):
			break


func run(t: RefCounted) -> void:
	for number in 4:
		var game: Node = t.play("stand_guard", number, 80.0)
		t.check(not game.over and game.wave >= 4, "good guards hold, wave %d in run %d" % [game.wave, number])
		game.free()
	var still: Node = t.open("stand_guard", 2)
	for frame in 60 * 240:
		still.advance(t.DT)
	t.check(still.over, "guards nobody moves lose the picnic")
	still.free()

	var game: Node = t.open("stand_guard", 1)
	var fine := true
	for number in 200:
		game._make_path()
		for i in range(1, game.path.size()):
			fine = fine and (game.path[i] - game.path[i - 1]).length_squared() == 1
		var seen := {}
		for cell in game.path:
			fine = fine and not seen.has(cell)
			seen[cell] = true
		fine = fine and game._grass().size() >= 12
		for i in game.path.size():
			fine = fine and game.cell_of((i + 1) * Game.SIDE) == game.path[i]
	t.check(fine, "paths are whole and never cross")

	t.check(Game.reaches(Game.CAT, Vector2i(2, 2), Vector2i(3, 3)) and not Game.reaches(Game.CAT, Vector2i(2, 2), Vector2i(4, 2)), "the cat reaches all round")
	t.check(Game.reaches(Game.FROG, Vector2i(2, 2), Vector2i(5, 2)) and not Game.reaches(Game.FROG, Vector2i(2, 2), Vector2i(3, 3)), "the frog reaches in lines")
	t.check(Game.reaches(Game.STORK, Vector2i(2, 2), Vector2i(4, 3)) and not Game.reaches(Game.STORK, Vector2i(2, 2), Vector2i(3, 2)), "the stork only reaches far")

	game.restart()
	t.check(not game.send(Game.CAT, game.path[3]), "nobody stands on the path")
	var cat: Vector2i = game.guards[Game.CAT].cell
	var frog: Vector2i = game.guards[Game.FROG].cell
	game.send(Game.CAT, frog)
	t.check(game.guards[Game.CAT].cell == frog and game.guards[Game.FROG].cell == cat, "two guards change places")
	t.check(game.guards[Game.CAT].wait > 0.3, "a carried guard needs a moment")
	game.berry = game._grass()[0]
	game._berry_left = 5.0
	game.send(Game.SNAIL, game.berry)
	for i in 30:
		game.advance(t.DT)
	t.check(game.score == 5 and game.berry.x < 0, "a guard picks the berry")
	for i in Game.FOOD:
		game.beetles.append({"kind": Game.PLAIN, "far": game._long - 0.5, "life": 9.0, "all": 9.0, "hurt": 0.0, "side": 0.0})
		game.advance(t.DT)
	t.check(game.over and game.hud.is_open(), "no food, no picnic")
	game.hud._close_panel(true)

	# A finger that drags, two taps, and the keys.
	game.restart()
	var free: Array[Vector2i] = game._grass()
	var from: Vector2 = Game.middle(game.guards[Game.CAT].cell)
	for part in [[true, from], [false, Game.middle(free[0])]]:
		_touch(game, part[0], part[1])
	t.check(game.guards[Game.CAT].cell == free[0] and game.chosen == -1, "a drag carries a guard")
	for at: Vector2 in [Game.middle(free[0]), Game.middle(free[1])]:
		_touch(game, true, at)
		_touch(game, false, at)
	t.check(game.guards[Game.CAT].cell == free[1] and game.chosen == -1, "two taps carry a guard")
	game.cursor = free[1]
	var accept := InputEventAction.new()
	accept.action = "ui_accept"
	accept.pressed = true
	game._unhandled_input(accept)
	game.cursor = free[2]
	game._unhandled_input(accept)
	t.check(game.guards[Game.CAT].cell == free[2], "the keys carry a guard")
	game.free()


func _touch(game: Node, down: bool, at: Vector2) -> void:
	var touch := InputEventScreenTouch.new()
	touch.pressed = down
	touch.position = game.to_screen(at)
	game._unhandled_input(touch)
