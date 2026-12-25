extends RefCounted

const PushOver := preload("res://games/push_over/push_over.gd")

## Set by tests/ages.gd to play with human limits; null plays well.
var person: RefCounted
var _mistake := 0.0
var _next := 0.0


## Charges when it can still stop, and brakes in time.
func step(game: Node) -> void:
	var way := careful(game, 0, 0.35)
	if person:
		_next -= 1.0 / 60
		if _next <= 0.0:
			_next = 1.0
			_mistake = 2.2 if person.slips() else 0.0
		way = way.rotated(_mistake)
		way = person.steer(way * minf(1.0, person.pace() / 2.4))
	game.advance(1.0 / 60, way)


## Steps aside from charges, holds the middle and strikes outwards.
static func careful(game: Node, side: int, spare: float) -> Vector2:
	var me: Dictionary = game.marbles[side]
	var foe: Dictionary = game.marbles[1 - side]
	var aside: Vector2 = game.sidestep(side, foe.at, foe.vel)
	if aside != Vector2.ZERO:
		return aside
	if game.room(side) < spare:
		return -(me.at + me.vel * 0.4).normalized()
	if foe.at.length() > me.at.length() + 0.5 or foe.vel.length() < 1.0:
		return (foe.at + foe.vel * 0.25 - me.at).normalized()
	return (-me.at * 3.0 - me.vel * 1.5).limit_length()


static func charge(game: Node, side: int) -> Vector2:
	return (game.marbles[1 - side].at - game.marbles[side].at).normalized()


static func against(t: RefCounted, rival: int, number: int) -> Node:
	var game: Node = t.open("push_over", number)
	game.duel.rival = rival
	game.restart()
	return game


func run(t: RefCounted) -> void:
	var won := 0
	for number in 12:
		var game := against(t, 1, number)
		var bot: RefCounted = get_script().new()
		for frame in 60 * 150:
			if game.over:
				break
			bot.step(game)
		t.check(game.over, "match %d ends" % number)
		won += int(game.duel.points[0] > game.duel.points[1])
		game.free()
	t.check(won >= 10, "a good player beats the first rival, %d of 12" % won)

	won = 0
	for number in 8:
		var game := against(t, 1, number)
		for frame in 60 * 150:
			if game.over:
				break
			game.advance(t.DT, charge(game, 0))
		won += int(game.duel.points[0] > game.duel.points[1])
		game.free()
	print("  push_over: charging blindly wins %d of 8 against rival 1" % won)

	# The rule of the game: care beats charging.
	var game: Node = t.open("push_over", 1)
	game.duel.two = true
	var rounds := [0, 0]
	for match_number in 12:
		game.restart()
		game.marbles[0].at.x = -1.5 + match_number * 0.27
		while not game.over:
			game.advance(t.DT, careful(game, 0, 0.35), charge(game, 1))
		rounds[0] += game.duel.points[0]
		rounds[1] += game.duel.points[1]
	t.check(rounds[0] >= (rounds[0] + rounds[1]) * 0.8, "an edge-aware player beats a charging one, %s" % [rounds])

	# Standing still loses, and the ladder moves both ways.
	game.duel.two = false
	game.duel.rival = 5
	game.restart()
	for frame in 60 * 150:
		game.advance(t.DT, Vector2.ZERO)
	t.check(game.over and game.duel.points[1] == 5, "standing still loses")
	t.check(game.duel.rival == 4, "losing brings an easier rival")
	game.restart()
	game.marbles[1].at = Vector2(0, -9)
	game.advance(t.DT, Vector2.ZERO)
	t.check(game.duel.points == [1, 0], "going over the edge gives the point away")
	game.free()
