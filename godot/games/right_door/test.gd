extends RefCounted

const Save := preload("res://shared/save.gd")
const Room := preload("res://games/right_door/room.gd")

var _wait := 0


## Makes the moves of the answer.
func step(game: Node) -> void:
	_wait += 1
	if _wait % 40 == 0 and not game.won:
		_follow(game)
	game.advance(1.0 / 60)


func _follow(game: Node) -> bool:
	var next: Array = game.answer[game.moves()]
	return game.slide(next[0], next[1])


func pose(game: Node) -> void:
	game.deal(34)
	while game._leaving.is_empty() or game._leaving[0][3] < 0.05:
		step(game)


func run(t: RefCounted) -> void:
	var game: Node = t.open("right_door")
	var levels: Array = game._levels
	t.check(levels.size() >= 60, "enough rooms, %d" % levels.size())
	var early := 0
	var late := 0
	for number in range(1, levels.size() + 1):
		game.deal(number)
		t.check(game.places.count(Room.GONE) == 0 and not game.won, "room %d starts full" % number)
		for turn in game.par:
			if not _follow(game):
				t.check(false, "room %d: move %d of the answer" % [number, turn + 1])
				break
		t.check(game.won and game.moves() == game.par, "room %d is emptied in %d moves" % [number, game.par])
		if number <= 10:
			early += game.par - game.places.size()
		elif number > levels.size() - 10:
			late += game.par - game.places.size()
	t.check(late >= early + 25, "late rooms need more moves that only make room, %d and %d" % [early, late])
	# The solver finds the same count again, for as many rooms as time allows.
	var began := Time.get_ticks_msec()
	var searched := 0
	for number in levels.size():
		if Time.get_ticks_msec() - began > 1500:
			break
		var room := Room.new()
		var places := room.read(levels[number][0])
		var found := room.solve(places)
		t.check(found.size() == levels[number][1].size(), "room %d has the right goal" % (number + 1))
		searched += 1
	t.check(searched >= 6, "some rooms were searched, %d" % searched)
	for number in [levels.size() + 1, 500]:
		game.deal(number)
		for turn in game.par:
			_follow(game)
		t.check(game.won, "room %d, past the list, is solved" % number)
	for i in 90:
		game.advance(t.DT)
	t.check(Save.best("right_door") == 500, "a cleared room is saved")
	game.hud._close_panel(true)

	_rules(t, game)
	_fingers(t, game)
	game.free()


## A room of 4 by 4 with one door of two squares in the top wall.
func _small(game: Node, shapes: Array) -> void:
	game.deal(1)
	var list := []
	for one in shapes:
		list.append(one)
	game.places = game.room.read([4, 4, list, [[0, 0, 2, 3]]])
	game._settle()
	game._trail.clear()


func _rules(t: RefCounted, game: Node) -> void:
	_small(game, [[1, 3, 32], [1, 2, 48], [3, 3, 16]])
	t.check(not game.slide(1, 0), "nothing slides through others")
	t.check(game.slide(0, 34) and game.places[0] == 34, "a block stays where it is put")
	t.check(game.slide(1, 32), "the way is free now")
	t.check(game.slide(2, 0) and game.places[2] == 0, "too wide for the door: it stays")
	game.undo()
	game.undo()
	game.undo()
	t.check(game.places == PackedInt32Array([32, 48, 16]) and game.moves() == 0, "undo goes all the way back")
	_small(game, [[1, 2, 32], [1, 3, 48]])
	game.slide(0, 0)
	t.check(game.places[0] == 0, "the wrong sign does not leave")
	game.undo()
	game.slide(1, 0)
	t.check(game.places[1] == Room.GONE, "the right one does")
	# A block in the notch of another holds it back.
	var room := Room.new()
	var places := room.read([4, 4, [[14, 3, 0], [0, 2, 0]], [[0, 0, 3, 3]]])
	places[0] = Room.spot(Vector2i(0, 0))
	places[1] = Room.spot(Vector2i(3, 3))
	t.check(room.door_for(0, 0, room.filled(places, 0)) == 0, "free to go")
	places = room.read([4, 4, [[19, 3, 0], [0, 2, 1]], [[0, 0, 3, 3]]])
	t.check(room.door_for(0, 0, room.filled(places, 0)) == -1, "held back by the one in its notch")
	for number in [5, 25, 70]:
		game.deal(number)
		var rng := RandomNumberGenerator.new()
		rng.seed = number
		for i in 12:
			var block := rng.randi_range(0, game.places.size() - 1)
			if game.places[block] != Room.GONE:
				var ways: Array = game.room.reach(game.places, block).keys()
				game.slide(block, ways[rng.randi_range(0, ways.size() - 1)])
		for i in 80:
			if not game.won:
				game.hint()
		t.check(game.won, "room %d can be finished with hints" % number)


func _fingers(t: RefCounted, game: Node) -> void:
	_small(game, [[1, 3, 32], [0, 2, 50]])
	game.refresh()
	var cell: float = game._board.size.x / 4.0
	var from: Vector2 = game._point(Vector2(0.5, 2.5))
	game._press(0, from)
	for i in 10:
		game._drag(from + Vector2(cell * 2.0 * (i + 1) / 10.0, 0))
		game.advance(t.DT)
	game._release()
	t.check(game.places[0] == 34 and game.moves() == 1, "a drag slides a block")
	from = game._point(Vector2(2.5, 2.5))
	game._press(0, from)
	for i in 30:
		if game._held < 0:
			break
		game._drag(from + Vector2(-cell * 2.0, -cell * 2.7) * (i + 1) / 30.0)
		game.advance(t.DT)
	t.check(game.places[0] == Room.GONE, "a drag through the door lets it out")
	game._press(0, game._point(Vector2(2.5, 3.5)))
	game._release()
	t.check(game.moves() == 2, "a touch alone is no move")
	_small(game, [[1, 3, 32], [0, 2, 50]])
	game._cursor = 0
	for name in ["ui_accept", "ui_up", "ui_up", "ui_up"]:
		var press := InputEventAction.new()
		press.action = name
		press.pressed = true
		game._unhandled_input(press)
	t.check(game.places[0] == Room.GONE and game.moves() == 1, "keys can let a block out")
