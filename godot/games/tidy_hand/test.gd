extends RefCounted

const Game := preload("res://games/tidy_hand/tidy_hand.gd")
const Cards := preload("res://shared/cards.gd")
const Save := preload("res://shared/save.gd")
const Secrets := preload("res://games/clean_table/test.gd")

var how := "good"  # or "random"
var hurry := false
var _rng := RandomNumberGenerator.new()
var _wait := 0


func step(game: Node) -> void:
	if game.table.cover.covering:
		game.table.cover.hold(true)
	elif game.phase in [Game.DRAW, Game.DROP, Game.REST] and not game.table.busy():
		_wait += 1
		if _wait >= (1 if hurry else 60):
			_wait = 0
			_play(game)
	game.advance(1.0 / 30 if hurry else 1.0 / 60)


func _play(game: Node) -> void:
	if game.phase == Game.REST:
		game.table.pick("next")
	elif how == "random":
		var open: Array = game.table.open
		var what: Variant = open[_rng.randi_range(0, open.size() - 1)]
		if what is int and game.phase == Game.DROP:
			game.chosen = what
			game._offer()
			game.table.pick("drop")
		else:
			game.table.pick(what)
	elif game.phase == Game.DRAW:
		game.table.pick(game.pile[-1] if game.wants(game.hands[game.turn], game.pile[-1], 0.6) else "draw")
	else:
		# Takes the card the game offers, and knocks when it can.
		game.table.pick("knock" if "knock" in game.table.open else "drop")


func pose(game: Node) -> void:
	game.duel.hide_switch()
	game.duel.points.assign([18, 24])
	game.table.clear()
	game.hands = [[17, 18, 19, 5, 31, 2, 0], [20, 21, 22, 23, 24, 25, 26]]
	game.pile.assign([40, 44])
	game.deck.assign([9, 10, 11, 12, 13, 14])
	game._sort(0)
	game._said = ""
	game._begin_turn(0)
	game.draw_card(true)
	game._show_score()
	game.table.settle()


## mode "good/1": how the person plays and the rival, or "good/two".
func whole(t: RefCounted, number: int, mode := "good/1") -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	var game: Node = t.open("tidy_hand", number * 7919)
	how = mode.get_slice("/", 0)
	if mode.get_slice("/", 1) == "two":
		game.duel.two = true
	else:
		game.duel.rival = int(mode.get_slice("/", 1))
	game.restart()
	_rng.seed = number
	hurry = true
	var time := 0.0
	while time < 3000.0 and not game.hud.is_open():
		if not game.table.busy() and not game.table.cover.covering and game.phase in [Game.DRAW, Game.DROP, Game.REST]:
			time += 2.5  # a person looks
		step(game)
		time += 1.0 / 30
	var points: Array = game.duel.points
	var found := {"ended": game.hud.is_open(), "seconds": time, "won": points[0] > points[1],
		"share": [float(points[0] > points[1]), float(points[0]), float(points[1]), float(game.rounds)]}
	game.free()
	return found


func run(t: RefCounted) -> void:
	_check_rules(t)
	var won := {}
	for mode: String in ["good/1", "random/3"]:
		won[mode] = 0
		for number in 4:
			var result := whole(t, number + 1, mode)
			t.check(result.ended, "a match ends")
			won[mode] += int(result.won)
	t.check(won["good/1"] >= 2 and won["random/3"] <= 1, "tidying wins, %s of 4" % won)
	_check_secrets(t)


func _check_rules(t: RefCounted) -> void:
	t.check(Game.arrange([0, 1, 2, 5, 18, 31, 12])[0] == 10, "a run, a set and a loose king")
	t.check(Game.arrange([3, 4, 5, 6, 19, 32, 45])[0] == 0, "a card goes where it helps most")
	t.check(Game.arrange([11, 12, 13])[0] == 21, "a run stays in its suit")
	var game: Node = t.open("tidy_hand", 3)
	game.turn = 0
	game.hands = [[0, 1, 2, 14, 27, 40, 4], [5, 6, 7, 20, 33, 12, 13]]
	game._end_round()
	t.check(game.duel.points == [26 - 5, 0] or game.duel.points[0] > 0, "the tidier one scores, %s" % [game.duel.points])
	game.duel.points.assign([0, 0])
	game.hands = [[0, 1, 2, 6, 14, 28, 43], [5, 6, 7, 20, 33, 46, 13]]
	game._end_round()
	t.check(game.duel.points[0] == 0 and game.duel.points[1] > Game.CAUGHT, "knocking with more is caught, %s" % [game.duel.points])
	game.free()


func _check_secrets(t: RefCounted) -> void:
	var game: Node = t.open("tidy_hand", 9)
	var same := true
	for number in 6:
		var plans := []
		for swap in 2:
			game.rng.seed = number
			var hand := Cards.deck(game.rng).slice(0, 8)
			game.hands[0] = [1, 2, 3, 4, 5, 6, 7] if swap == 0 else [30, 31, 32, 33, 34, 35, 36]
			plans.append([game.wants(hand.slice(0, 7), hand[7], 0.8), game.think(hand, [], 4, 0.8)])
		same = same and plans[0] == plans[1]
	t.check(same, "the rival does not look at your cards")
	game.duel.two = true
	game.restart()
	hurry = true
	how = "good"
	var leaks := 0
	var covers := 0
	for frame in 30 * 60:
		if game.hud.is_open():
			break
		step(game)
		covers += int(game.table.cover.covering)
		if game.phase != Game.REST:
			leaks += Secrets.leaked(game, game.hands)
	t.check(leaks == 0 and covers > 200, "no hand is ever shown to the wrong person, %d leaks in %d covered frames" % [leaks, covers])
	game.free()
