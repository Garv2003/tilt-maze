extends RefCounted

const Game := preload("res://games/blind_bids/blind_bids.gd")
const Save := preload("res://shared/save.gd")

var how := "near"  # or "random", "same"
var hurry := false
var _rng := RandomNumberGenerator.new()
var _wait := 0


func step(game: Node) -> void:
	if game.table.cover.covering:
		game.table.cover.hold(true)
	elif game.phase == Game.PLAY and not game.table.busy():
		_wait += 1
		if _wait >= (1 if hurry else 50):
			_wait = 0
			if game._picked >= 0:
				game.table.pick("go")
			else:
				game.table.pick(_choose(game))
	game.advance(1.0 / 60)


## A person plays about the size of the prize, sometimes one more, or throws a
## low card away.
func _choose(game: Node) -> int:
	var hand: Array = game.hands[game.turn]
	if how == "random":
		return hand[_rng.randi_range(0, hand.size() - 1)]
	var want: float = game.worth() + (0.0 if how == "same" else 0.6 + _rng.randfn() * 1.6)
	var best: int = hand[0]
	for card: int in hand:
		if absf(Game.number(card) - want) < absf(Game.number(best) - want):
			best = card
	return best


func pose(game: Node) -> void:
	hurry = true
	for i in 60 * 60:
		step(game)
		if game.rounds == 4 and game._picked >= 0:
			break
	game.table.settle()


## mode "near/1": how the person plays and the rival, or "near/two".
func whole(t: RefCounted, number: int, mode := "near/1") -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	var game: Node = t.open("blind_bids", number * 7919)
	how = mode.get_slice("/", 0)
	if mode.get_slice("/", 1) == "two":
		game.duel.two = true
	else:
		game.duel.rival = int(mode.get_slice("/", 1))
	game.restart()
	_rng.seed = number
	hurry = true
	var time := 0.0
	var covers := 0
	var before := false
	while time < 900.0 and not game.hud.is_open():
		covers += int(game.table.cover.covering and not before)
		before = game.table.cover.covering
		if game.phase == Game.PLAY and game._picked < 0 and not before and not game.table.busy():
			time += 4.0  # a person thinks
		step(game)
		time += 1.0 / 60
	var points: Array = game.duel.points
	var found := {"ended": game.hud.is_open(), "seconds": time, "won": points[0] > points[1],
		"share": [float(points[0] > points[1]), float(points[0]), float(points[1]), float(covers)]}
	game.free()
	return found


func run(t: RefCounted) -> void:
	var won := {}
	for mode: String in ["near/1", "random/8"]:
		won[mode] = 0
		for number in 10:
			var result := whole(t, number + 1, mode)
			t.check(result.ended, "a match ends")
			won[mode] += int(result.won)
	t.check(won["near/1"] >= 4 and won["random/8"] <= 4, "sensible play wins, random does not, %s" % won)

	var game: Node = t.open("blind_bids", 3)
	game.pot.assign([game.card_of(3, 9)])
	game.chosen = [game.card_of(0, 7), game.card_of(1, 7)] as Array[int]
	game._reveal()
	t.check(game.duel.points == [0, 0] and game.pot.size() == 1, "a tie keeps the prize on the table")
	t.check(game.hands[0].size() == 8 and game.hands[1].size() == 8, "and both cards are gone")
	game.free()
	_check_secrets(t)


func _check_secrets(t: RefCounted) -> void:
	# The rival decides before you do.
	var game: Node = t.open("blind_bids", 5)
	var fixed := true
	for pick: int in [1, 5, 9]:
		game.rng.seed = 42
		game.duel.rival = 9
		game.restart()
		var plan: int = game._plan
		game._picked = pick
		game.choose(pick)
		fixed = fixed and game.chosen[1] == plan
	t.check(fixed, "the rival has chosen before you")
	# Whatever player 1 chose, player 2 sees exactly the same.
	game.duel.two = true
	var seen := []
	for pick: int in [1, 5, 9]:
		game.rng.seed = 42
		game.restart()
		var guard := 0
		while game.table.view != 0 and guard < 200:
			game.table.cover.hold(true)
			game.advance(t.DT)
			guard += 1
		game._picked = pick
		game.choose(pick)
		t.check(game.table.cover.covering and not game.table.visible and game.table.view == -1, "a cover at once")
		while game.table.cover.covering:
			game.table.cover.hold(true)
			game.advance(t.DT)
		seen.append(str(game.table.cards) + str(game.table.marks) + str(game.table.buttons) + game.hud.hint.text)
	t.check(seen[0] == seen[1] and seen[1] == seen[2], "player 2 cannot see what player 1 chose")
	# Never both face up before both have chosen.
	game.restart()
	hurry = true
	how = "near"
	var leaks := 0
	for frame in 60 * 60:
		if game.hud.is_open():
			break
		step(game)
		if game.table.cover.covering and (game.table.visible or game.table.view != -1):
			leaks += 1
		if game.phase == Game.PLAY and game.table.visible and game.table.view != game.turn:
			leaks += 1
	t.check(leaks == 0, "nobody looks at the wrong time, %d" % leaks)
	game.free()
