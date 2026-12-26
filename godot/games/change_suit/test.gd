extends RefCounted

const Game := preload("res://games/change_suit/change_suit.gd")
const Cards := preload("res://shared/cards.gd")
const Save := preload("res://shared/save.gd")
const Secrets := preload("res://games/clean_table/test.gd")

var how := "good"  # or "random", "draw"
var many := 1
var hurry := false
var _rng := RandomNumberGenerator.new()
var _wait := 0


func step(game: Node) -> void:
	if game.phase == Game.LOBBY:
		if not game.hud.is_open():
			game.people.people = many
			game.people.start()
	elif game.table.cover.covering:
		game.table.cover.hold(true)
	elif game.phase in [Game.PLAY, Game.SUIT] and not game.table.busy():
		_wait += 1
		if _wait >= (1 if hurry else 50):
			_wait = 0
			_play(game)
	game.advance(1.0 / 30 if hurry else 1.0 / 60)


func _play(game: Node) -> void:
	var open: Array = game.table.open
	if open.is_empty():
		return
	if how == "random":
		game.table.pick(open[_rng.randi_range(0, open.size() - 1)])
	elif how == "draw":
		game.table.pick(open[-1])
	elif game.phase == Game.SUIT:
		var rest: Array = game.hands[game.turn].filter(func(card: int) -> bool: return card != game.chosen)
		game.table.pick("suit%d" % Game.best_suit(rest))
	elif game.drawn >= 0:
		game.table.pick(game.drawn)
	else:
		var plan: Array = game.think(game.hands[game.turn], game.suit, Cards.rank(game.pile[-1]), game._others(game.turn), 0.5)
		game.table.pick(plan[0] if plan[0] >= 0 else "draw")


func pose(game: Node) -> void:
	game.people.people = 1
	game.people.start()
	game.table.clear()
	game.hands = [[2, 20, 7, 30, 37, 50], [1, 3], [4, 5, 6, 8], [9, 10, 11]]
	game.pile.assign([17, 33])
	game.deck.assign([40, 41, 42])
	game.suit = 2
	game._begin_turn(0)
	game.table.settle()


## mode "good/0": how the person plays, and matches won before. "good/x3" is three people.
func whole(t: RefCounted, number: int, mode := "good/0") -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	var rest := mode.get_slice("/", 1)
	many = int(rest.trim_prefix("x")) if rest.begins_with("x") else 1
	if not rest.begins_with("x"):
		Save.submit("change_suit", int(rest))
	var game: Node = t.open("change_suit", number * 7919)
	how = mode.get_slice("/", 0)
	_rng.seed = number
	hurry = true
	var time := 0.0
	var turns := 0
	var before := -1
	while time < 3000.0 and not game.hud.is_open():
		if game.phase == Game.PLAY and game.turns != before and not game.table.cover.covering:
			before = game.turns
			time += 3.0  # a person looks for a card
			turns += 1
		step(game)
		time += 1.0 / 30
	var points: Array = game.points
	var won: bool = points[0] == points.min()
	var found := {"ended": game.hud.is_open(), "seconds": time, "won": won,
		"share": [float(won), float(points[0]), float(points.max()), float(turns)]}
	game.free()
	return found


func run(t: RefCounted) -> void:
	var won := {}
	for mode: String in ["good/0", "draw/0"]:
		won[mode] = 0
		for number in 6:
			var result := whole(t, number + 1, mode)
			t.check(result.ended, "a match ends")
			won[mode] += int(result.won)
	t.check(won["good/0"] >= 2 and won["draw/0"] <= 1, "playing cards wins, drawing does not, %s" % won)
	_check_rules(t)
	_check_secrets(t)


func _check_rules(t: RefCounted) -> void:
	var game: Node = t.open("change_suit", 3)
	pose(game)
	t.check(game.table.open.has(37) and game.table.open.has(20) and game.table.open.has(7) and not game.table.open.has(2), "same suit, same number or an eight")
	game.table.pick(2)
	t.check(game.hands[0].size() == 6, "nothing else can be laid")
	game.table.pick(7)
	t.check(game.phase == Game.SUIT, "an eight asks for a suit")
	game.table.pick("suit3")
	t.check(game.suit == 3 and game.pile[-1] == 7 and game.fits(40) and not game.fits(1), "and changes it")
	t.check(Game.weight([7, 1, 2]) == 7, "an eight left over is five")
	game.deck.clear()
	game.pile.assign([1, 2, 3, 4])
	game._turn_pile()
	t.check(game.deck.size() == 3 and game.pile == [4], "the pile becomes the deck again")
	game.free()


func _check_secrets(t: RefCounted) -> void:
	var game: Node = t.open("change_suit", 9)
	game.people.people = 1
	game.people.start()
	var same := true
	for number in 20:
		var plans := []
		for swap in 2:
			game.rng.seed = number
			var hand := Cards.deck(game.rng).slice(0, 5)
			# Whatever the others hold, only how many they are is handed over.
			game.hands[1] = hand
			game.hands[0] = [1, 2, 3] if swap == 0 else [44, 45, 7]
			plans.append(game.think(hand, 2, 5, game._others(1), 0.8))
		same = same and plans[0] == plans[1]
	t.check(same, "computers do not look at other cards")
	game.free()

	game = t.open("change_suit", 11)
	many = 3
	how = "good"
	hurry = true
	var leaks := 0
	var covers := 0
	for frame in 30 * 120:
		if game.hud.is_open():
			break
		step(game)
		covers += int(game.table.cover.covering)
		if game.phase not in [Game.LOBBY, Game.REST]:
			leaks += Secrets.leaked(game, game.hands)
	t.check(leaks == 0 and covers > 200, "no hand is ever shown to the wrong person, %d leaks in %d covered frames" % [leaks, covers])
	game.free()
