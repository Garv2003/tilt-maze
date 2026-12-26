extends RefCounted

const Game := preload("res://games/clean_table/clean_table.gd")
const Table := preload("res://shared/card_table.gd")
const Save := preload("res://shared/save.gd")

var how := "good"  # or "greedy", "random"
var hurry := false
var _rng := RandomNumberGenerator.new()
var _wait := 0


## Opens covers like a person and taps cards through the table.
func step(game: Node) -> void:
	if game.table.cover.covering:
		game.table.cover.hold(true)
	elif game.phase == Game.PLAY and not game.table.busy():
		_wait += 1
		if _wait >= (1 if hurry else 50):
			_wait = 0
			_play(game)
	game.advance(1.0 / 30 if hurry else 1.0 / 60)


func _play(game: Node) -> void:
	if game.chosen >= 0 and game.adds_up():
		game.table.pick("go")
		return
	var hand: Array = game.hands[game.turn]
	if how == "good":
		var plan: Array = game.think(hand, game.lying, game.unseen(game.turn), 0.35)
		game.table.pick(plan[0])
		game.marked.assign(plan[1])
		game._offer()
	elif how == "greedy":
		var best: int = hand[0]
		var most := -1
		for card: int in hand:
			for way: Array in Game.ways(game.lying, Game.number(card)):
				if way.size() > most:
					most = way.size()
					best = card
		game.table.pick(best)
	else:
		game.table.pick(hand[_rng.randi_range(0, hand.size() - 1)])
		game.marked.clear()
		game._offer()


func pose(game: Node) -> void:
	game.duel.hide_switch()
	game.phase = Game.PLAY
	game.turn = 0
	game.lying.assign([1, 16, 30, 44, 19, 8])
	game.hands = [[6, 22, 35], [2, 3, 4]]
	game.table.clear()
	game.duel.points.assign([9, 7])
	game._show_score()
	game.choose(22)
	game.table.settle()


## mode "good/1": how a person plays, and the rival.
func whole(t: RefCounted, number: int, mode := "good/1") -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	var game: Node = t.open("clean_table", number * 7919)
	how = mode.get_slice("/", 0)
	if mode.get_slice("/", 1) == "two":
		game.duel.two = true
	else:
		game.duel.rival = int(mode.get_slice("/", 1))
	game.starter = number % 2
	game.restart()
	_rng.seed = number
	hurry = true
	var time := 0.0
	var turns := 0
	while time < 1500.0 and not game.hud.is_open():
		if game.phase == Game.PLAY and game.chosen < 0 and _wait == 0 and not game.table.busy() and not game.table.cover.covering:
			time += 4.0  # a person looks and adds up
			turns += 1
		step(game)
		time += 1.0 / 30
	var points: Array = game.duel.points
	var found := {"ended": game.hud.is_open(), "seconds": time, "won": points[0] > points[1],
		"share": [float(points[0] > points[1]), float(points[0]), float(points[1]), float(turns)]}
	game.free()
	return found


func run(t: RefCounted) -> void:
	var won := {}
	for mode: String in ["good/1", "random/4"]:
		won[mode] = 0
		for number in 6:
			var result := whole(t, number + 1, mode)
			t.check(result.ended, "a match ends")
			won[mode] += int(result.won)
	t.check(won["good/1"] >= 3 and won["random/4"] <= 2, "thinking wins, throwing cards down does not, %s" % won)
	_check_rules(t)
	_check_secrets(t)


func _check_rules(t: RefCounted) -> void:
	t.check(Game.ways([0, 1, 2, 5], 6).size() == 2, "6 is a 6, or 1 + 2 + 3")
	t.check(Game.ways([4, 4 + 13], 5).size() == 2 and Game.ways([8], 5).is_empty(), "equal cards, and nothing too big")
	var game: Node = t.open("clean_table", 3)
	game.lying.assign([2, 3])
	game.hands[0].assign([6, 7, 8])
	game.phase = Game.PLAY
	game.turn = 0
	game._offer()
	game.table.pick(6)
	t.check(game.marked.size() == 2 and game.adds_up(), "a take is marked by itself")
	game.table.pick(2)
	t.check(not game.adds_up() and not "go" in game.table.open, "half a sum cannot be taken")
	game.table.pick(2)
	game.table.pick("go")
	t.check(game.duel.points[0] == 3 + Game.BONUS and game.lying.is_empty(), "three cards and a clean table")
	game.free()


## The rival decides the same whatever you hold, and nobody's hand shows while
## the phone changes hands.
func _check_secrets(t: RefCounted) -> void:
	var game: Node = t.open("clean_table", 9)
	game.duel.rival = 12
	var same := true
	for number in 12:
		game.rng.seed = number
		game.restart()
		var plans := []
		for swap in 2:
			if swap == 1:
				# Other cards in your hand: exchange them with the deck.
				var held: Array = game.hands[0]
				game.hands[0] = game.deck.slice(0, 3)
				game.deck = game.deck.slice(3)
				game.deck.append_array(held)
			game.rng.seed = 77
			plans.append(game.think(game.hands[1], game.lying, game.unseen(1), game.duel.skill()))
		same = same and plans[0] == plans[1]
	t.check(same, "the rival does not look at your cards")

	game.duel.two = true
	game.restart()
	hurry = true
	how = "greedy"
	var leaks := 0
	var covers := 0
	for frame in 30 * 150:
		if game.hud.is_open():
			break
		step(game)
		covers += int(game.table.cover.covering)
		leaks += leaked(game, game.hands)
	t.check(leaks == 0 and covers > 200, "no hand is ever shown to the wrong person, %d leaks in %d covered frames" % [leaks, covers])
	game.free()


## Cards of a hand that can be seen by somebody who should not.
static func leaked(game: Node, hands: Array) -> int:
	var found := 0
	var table: Node = game.table
	for side in hands.size():
		for card: int in hands[side]:
			if table.visible and table.cards.has(card) and table.cards[card].up and table.view != side:
				found += 1
	if table.cover.covering and (table.visible or table.view != -1):
		found += 1
	return found
