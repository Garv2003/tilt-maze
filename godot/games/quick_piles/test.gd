extends RefCounted

const Game := preload("res://games/quick_piles/quick_piles.gd")
const Save := preload("res://shared/save.gd")

## Set by tests/ages.gd to play with human limits; null plays well.
var person: RefCounted
var look := 1.3  # seconds to find a card that fits
var _rng := RandomNumberGenerator.new()
var _wait := 1.5


func step(game: Node) -> void:
	if game.rest <= 0.0 and game.ready_for <= 0.0 and not game.over:
		_wait -= 1.0 / 60
		if _wait <= 0.0:
			var slow: float = look + (person.limits.track - 0.19) * 6.0 if person else look
			_wait = slow * _rng.randf_range(0.6, 1.4)
			_play(game)
	game.advance(1.0 / 60)


func _play(game: Node) -> void:
	var can := []
	for slot in Game.HELD:
		if game.hands[0][slot] >= 0 and (game.pile_for(0, game.hands[0][slot]) >= 0 or person and person.slips()):
			can.append(slot)
	if can.is_empty():
		_wait *= 0.4
	else:
		game.table.pick(game.hands[0][can[_rng.randi_range(0, can.size() - 1)]])


func pose(game: Node) -> void:
	for i in 60 * 14:
		step(game)
	game.table.settle()


## mode "10/1": an age (0 for the plain bot) and the rival.
func whole(t: RefCounted, number: int, mode := "0/1") -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	var game: Node = t.open("quick_piles", number * 7919)
	game.duel.rival = int(mode.get_slice("/", 1))
	game.restart()
	var age := mode.get_slice("/", 0)
	person = load("res://tests/person.gd").new(age, number) if age != "0" else null
	look = 1.3
	_rng.seed = number
	_wait = 1.5
	var time := 0.0
	while time < 600.0 and not game.hud.is_open():
		step(game)
		time += 1.0 / 60
	var points: Array = game.duel.points
	var found := {"ended": game.hud.is_open(), "seconds": time, "won": points[0] > points[1],
		"share": [float(points[0] > points[1]), float(points[0]), float(points[1]), 0.0]}
	game.free()
	person = null
	return found


func run(t: RefCounted) -> void:
	var won := 0
	for number in 6:
		var result := whole(t, number + 1, "10/1")
		t.check(result.ended, "a match ends")
		won += int(result.won)
	t.check(won >= 4, "a child beats the first rival, %d of 6" % won)

	var game: Node = t.open("quick_piles", 3)
	t.check(Game.next_to(0, 12) and Game.next_to(5, 19) and not Game.next_to(5, 18), "king and ace are neighbours, suits do not matter")
	var all := 0
	for side in 2:
		all += game.left(side) + game.piles[side].size() + game.aside[side].size()
	t.check(all == 52, "all cards are dealt")
	game.duel.two = true
	game.restart()
	game.ready_for = 0.0
	game.piles = [[4], [9]]
	game.hands = [[5, 20, 30, 0, 1], [10, 24, 35, 40, 41]]
	game.stock = [[50], []]
	t.check(game.play(0, 0) and game.piles[0][-1] == 5 and game.hands[0][0] == 50, "a card is laid and the next one drawn")
	t.check(game.play(1, 0) and game.hands[1][0] == -1, "the other one at the same time")
	t.check(not game.play(0, 3) and not game.play(0, 1), "a wrong card costs a moment")
	for i in 40:
		game.advance(t.DT)
	t.check(game.sorry[0] == 0.0 and game.play(0, 2), "but only a moment")
	game.hands = [[2, -1, -1, -1, -1], [2 + 13, 15, 15, 15, 15]]
	game.stock = [[], []]
	game.piles = [[8], [8 + 13]]
	game.aside = [[], []]
	game.piles[0] = [21, 22, 23, 8]
	for i in 80:
		game.advance(t.DT)
	t.check(game.piles[0].size() + game.piles[1].size() + game.aside[0].size() + game.aside[1].size() == 5, "stuck: the piles are used again, no card lost")
	game.piles[0] = [1]
	t.check(game.play(0, 0) and game.duel.points == [1, 0] and game.extra == [3, 0], "no cards left wins the round and three more cards")
	game.free()
