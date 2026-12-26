extends RefCounted

const Doodle := preload("res://tests/doodle.gd")
const Watch := preload("res://tests/watch.gd")
const SockBox := preload("res://games/whats_in_box/whats_in_box.gd")

var bot := new_bot()


## Keeps, gives back or peeks about equally often, and gives to anyone.
static func new_bot() -> Watch:
	var made := Watch.new()
	made.think = func(game: Node) -> float:
		return 9.0 if game.phase == SockBox.Phase.OFFER else 4.0
	made.act = func(game: Node) -> void:
		if not game.pass_round.choices.is_empty():
			made.given += int(game.phase == SockBox.Phase.PEEK)  # that hands the device on as well
			game.pass_round.pick(made.rng.randi_range(0, game.pass_round.choices.size() - 1))
	return made


func step(game: Node) -> void:
	bot.step(game, 1.0 / 60)
	game.advance(1.0 / 60)


func run(t: RefCounted) -> void:
	for count in [3, 6, 8]:
		var one := new_bot()
		var game: Node = one.match_of(t, "whats_in_box", count, count)
		print("  whats_in_box: %2d people %3.0f s, %d hand-overs, %d boxes" % [count, one.time, one.covers + one.given, game.boxes])
		t.check(game.socks.count(game.limit()) == 1 and game.socks.max() == game.limit(), "it ends with the last sock")
		t.check(not game.socks.find(game.limit()) in game.winners(), "whose owner does not win")
		game.free()

	# The same match with the other thing in the first box.
	var traces: Array = []
	for what in [true, false]:
		var one := new_bot()
		one.stop = "tick 1.250"
		one.match_of(t, "whats_in_box", 4, 12, Callable(), func(game: Node) -> void:
			if game.boxes == 1 and game.keeper < 0:
				game.sock = what).free()
		traces.append(one.trace)
	var gap := Watch.same(traces[0], traces[1], "tick 1.250")  # the last knock before the box opens
	t.check(gap == "", "nothing gives the box away: %s" % gap)

	var game: Node = t.open("whats_in_box", 1)
	var pass_: Control = game.pass_round
	pass_.people = 3
	pass_.start()
	var first: int = pass_.player
	pass_._open()
	t.check(pass_.choices.size() == 2, "a box goes to one of the others")
	var next: int = pass_.choices[0][0]
	game.sock = false
	game.give(next)
	t.check(not pass_.covering and pass_.choices.size() == 3, "keep, give back, or peek")
	pass_._age = 1.0
	pass_.pick(2)
	t.check(pass_.covering and pass_.player == next, "a peek is covered")
	pass_._open()
	t.check(pass_.choices.size() == 1 and pass_.choices[0][0] != first, "nobody gets a box twice")
	game.give(pass_.choices[0][0])
	t.check(pass_.choices.size() == 2, "the last one keeps it or gives it back")
	pass_._age = 1.0
	pass_.pick(1)
	_wait(t, game, 3.0)
	t.check(game.treats[next] == 1 and game.treats.count(0) == 2, "a box given back belongs to the giver")
	game.treats.assign([5, 2, 2])
	game.socks.assign([3, 1, 0])
	t.check(game.winners() == [2], "three socks cannot win, and fewer socks break a tie")
	game.socks.assign([3, 1, 1])
	t.check(game.winners() == [1, 2], "equals share it")
	game.free()

	var long := []
	var held := []
	for count in [3, 4, 5, 8]:
		var boxes := 0
		var longest := 0
		for number in 12:
			var made := _quick(t, count, number, held)
			boxes += made
			longest = maxi(longest, made)
		long.append(snappedf(boxes / 12.0, 0.1))
		t.check(longest <= 20, "the longest of 12 has %d boxes" % longest)
	print("  whats_in_box: boxes in a match of 3, 4, 5, 8: %s, holders of a box %.1f" % [long, held.reduce(func(a: int, b: int) -> int: return a + b) / float(held.size())])
	t.check(long.min() > 4.5 and long.max() < 16.0, "neither short nor long, %s boxes" % [long])


## A match played without waiting. Returns the number of boxes.
func _quick(t: RefCounted, count: int, number: int, held: Array) -> int:
	var game: Node = t.open("whats_in_box", number)
	var luck := RandomNumberGenerator.new()
	luck.seed = number
	game.pass_round.people = count
	game._start()
	while game.socks.max() < game.limit():
		while true:
			game.holders.append(game.rest()[luck.randi_range(0, game.rest().size() - 1)])
			if luck.randf() < 0.7 or game.holders.size() == SockBox.HOLDERS or game.rest().is_empty():
				break
		held.append(game.holders.size())
		var who: int = game.holders[-1 if luck.randf() < 0.5 else -2]
		(game.socks if game.sock else game.treats)[who] += 1
		if game.socks.max() < game.limit():
			game._new_box()
	var boxes: int = game.boxes
	game.free()
	return boxes


func _wait(t: RefCounted, game: Node, seconds: float) -> void:
	for frame in int(seconds / t.DT):
		game.advance(t.DT)


func pose(game: Node) -> void:
	var white := Color.WHITE
	Doodle.show(game, [
		[[Vector2(24, 52), Vector2(24, 86), Vector2(76, 86), Vector2(76, 52)], white, 4.5],
		[[Vector2(18, 52), Vector2(82, 52)], white, 6],
		[[Vector2(50, 54), Vector2(50, 84)], white, 6],
		[[Vector2(44, 14), Vector2(57, 14), Vector2(57, 31), Vector2(68, 37), Vector2(66, 44), Vector2(48, 44), Vector2(44, 38), Vector2(44, 14), Vector2(57, 14)], Doodle.Ui.ACCENT, 4.5],
		[[Vector2(45, 21), Vector2(56, 21)], Doodle.Ui.ACCENT, 3],
	])
