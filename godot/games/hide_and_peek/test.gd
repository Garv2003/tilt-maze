extends RefCounted

const Doodle := preload("res://tests/doodle.gd")
const Watch := preload("res://tests/watch.gd")
const Hide := preload("res://games/hide_and_peek/hide_and_peek.gd")
const Places := preload("res://games/hide_and_peek/places.gd")

var bot := new_bot()


## Hides anywhere; opens next to a creak when there is one, never at home.
static func new_bot() -> Watch:
	var made := Watch.new()
	made.think = func(game: Node) -> float:
		return 5.0 if game.phase in [Hide.Phase.OPEN, Hide.Phase.HIDE, Hide.Phase.HAUNT] else 3.0
	made.act = func(game: Node) -> void:
		var pass_: Control = game.pass_round
		if game.phase in [Hide.Phase.HIDE, Hide.Phase.HAUNT] and game.cursor < 0:
			game.touch(pick(game, made.rng))
		elif game.phase == Hide.Phase.OPEN:
			game.touch(seek(game, made.rng))
		elif not pass_.choices.is_empty():
			pass_.pick(0)
	return made


static func shut(game: Node) -> Array:
	return range(20).filter(func(cell: int) -> bool: return not game.opened.has(cell))


static func pick(game: Node, luck: RandomNumberGenerator) -> int:
	var all := shut(game)
	return all[luck.randi_range(0, all.size() - 1)]


static func seek(game: Node, luck: RandomNumberGenerator) -> int:
	var mine: int = game.hiding.get(game.opener(), -1)
	var best := -1
	var worth := -100.0
	for cell: int in shut(game):
		var hot := luck.randf()
		for near: int in game.opened:
			if Hide.beside(cell, near):
				hot += 1.0 if game.opened[near] else -1.0
		if cell == mine:
			hot = -50.0
		if hot > worth:
			worth = hot
			best = cell
	return best


func step(game: Node) -> void:
	bot.step(game, 1.0 / 60)
	game.advance(1.0 / 60)


func run(t: RefCounted) -> void:
	for count in [3, 5, 10]:
		var one := new_bot()
		one.match_of(t, "hide_and_peek", count, count).free()
		print("  hide_and_peek: %2d people %3.0f s, %d hand-overs" % [count, one.time, one.covers])
	_secret(t)

	t.check(Places.LIST.size() == 20, "twenty places")
	var game: Node = t.open("hide_and_peek", 4)
	var pass_: Control = game.pass_round
	t.check(Hide.beside(0, 1) and Hide.beside(0, 4) and not Hide.beside(3, 4) and not Hide.beside(0, 5), "beside is left, right, above, below")
	_place(game, [0, 10, 19])
	_open(t, game, 6)
	t.check(game.opened[6] and game.hiding.size() == 3, "next to somebody it creaks")
	_open(t, game, 3)
	t.check(not game.opened[3], "away from all it does not")
	var finder: int = game.opener()
	var victim := 0 if finder != 0 else 1
	_open(t, game, [0, 10][victim])
	t.check(game.gains == {finder: 1} and not game.hiding.has(victim), "a find is a point")
	t.check(pass_.covering and pass_.player == victim and game.phase == Hide.Phase.HAUNT, "the found one gets it to haunt")
	pass_._open()
	game.touch(3)
	t.check(game.cursor == -1, "not a place already open")
	game.touch(15 if victim == 0 else 12)
	var ghostly: int = game.cursor
	t.check(game.haunted.is_empty(), "a tap only shows it")
	game.settle()
	t.check(game.creaks(ghostly) and game.phase == Hide.Phase.OPEN, "a ghost makes a place creak")
	_open(t, game, 19)
	t.check(game.phase == Hide.Phase.END, "one left: over")
	var last: int = game.hiding.keys()[0]
	t.check(game.gains[last] >= game.stars(game.home[last]) * 2, "the last one gets the stars")

	_place(game, [7, 7, 7])
	_open(t, game, 1)
	t.check(game.phase == Hide.Phase.END and game.hiding.size() == 3, "all in one place win together")
	_place(game, [7, 7, 9])
	game.starter = 2
	game.turn = 0
	_open(t, game, 7)
	t.check(game.phase == Hide.Phase.END and game.gains[2] >= 2, "two found at once")
	game.free()


func _place(game: Node, cells: Array) -> void:
	game.pass_round.people = 3
	if game.pass_round.waiting:
		game.pass_round.start()
	else:
		game._begin()
	for i in 3:
		game.pass_round._open()
		game.touch(cells[game.pass_round.player])
		game.settle()
	game._next_turn()


func _open(t: RefCounted, game: Node, cell: int) -> void:
	for frame in 30:
		game.advance(t.DT)
	game.touch(cell)
	for frame in 60 * 4:
		game.advance(t.DT)


## Everybody hides elsewhere, and the first ghost haunts elsewhere: until a place
## tells it, all is the same. And a false creak is just like a true one.
func _secret(t: RefCounted) -> void:
	var traces: Array = []
	for shift in 2:
		var one := new_bot()
		one.act = func(game: Node) -> void:
			var pass_: Control = game.pass_round
			if game.phase == Hide.Phase.HIDE and game.cursor < 0:
				game.touch((pass_.player * 3 + shift * 7) % 20)
			elif game.phase == Hide.Phase.OPEN:
				game.touch(18 - shift * 2)
			elif not pass_.choices.is_empty():
				pass_.pick(0)
		var game: Node = t.open("hide_and_peek", 5)
		one.people = 5
		pass_people(game, 5)
		load("res://shared/sfx.gd").heard = one.hear
		while game.phase != Hide.Phase.KNOCK and one.time < 200.0:
			one.step(game, 1.0 / 30)
			game.advance(1.0 / 30)
		load("res://shared/sfx.gd").heard = Callable()
		t.check(one.leaks.is_empty() and one.tight.is_empty(), "covered while they hide")
		traces.append(one.trace)
		game.free()
	t.check(traces[0].size() > 20 and traces[0] == traces[1], "nothing tells where somebody hides")

	var heard: Array = []
	for kind in 2:
		var game: Node = t.open("hide_and_peek", 6)
		_place(game, [[0, 2, 19], [3, 15, 12]][kind])
		game.haunted.clear()
		if kind == 0:
			game.haunted[9] = true  # nobody is next to 9
			t.check(not game.hiding.values().any(func(cell: int) -> bool: return Hide.beside(9, cell)), "a true false creak")
		else:
			game.hiding[0] = 8
		game._ghost_about = true
		var one := new_bot()
		load("res://shared/sfx.gd").heard = one.hear
		for frame in 200:
			if frame == 30:
				game.touch(9)
			game.advance(t.DT)
			one._frame += 1
			one._note(game)
		load("res://shared/sfx.gd").heard = Callable()
		heard.append(one.trace)
		t.check(game.opened == {9: true}, "it creaks")
		game.free()
	t.check(heard[0] == heard[1], "a ghost sounds and reads like a person")


func pass_people(game: Node, count: int) -> void:
	game.pass_round.people = count
	game.pass_round._show_people()


func pose(game: Node) -> void:
	var white := Color.WHITE
	Doodle.show(game, [
		[[Vector2(10, 42), Vector2(50, 10), Vector2(90, 42)], white, 5],
		[[Vector2(18, 40), Vector2(18, 90), Vector2(82, 90), Vector2(82, 40)], white, 5],
		[[Vector2(34, 90), Vector2(34, 48), Vector2(66, 48), Vector2(66, 90)], white, 4],
		[[Vector2(43, 65)], Doodle.Ui.ACCENT, 9],
		[[Vector2(57, 65)], Doodle.Ui.ACCENT, 9],
		[[Vector2(44, 66)], Color.BLACK, 3.5],
		[[Vector2(58, 66)], Color.BLACK, 3.5],
	])
