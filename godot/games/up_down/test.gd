extends RefCounted

const Game := preload("res://games/up_down/up_down.gd")
const NONE := -1

enum { CARELESS, BEGINNER, STRONG }

var _wait := 0
var _nodes := 0
var look := 40  # how much the strong player looks ahead


func step(game: Node) -> void:
	_wait += 1
	if _wait % 50 == 0 and not game.cleared and not game.over:
		act(game, STRONG)
	game.advance(1.0 / 60)


func act(game: Node, skill: int) -> void:
	var place := choose(game, skill)
	if place == NONE or not game.play(place):
		game.draw()


func choose(game: Node, skill: int) -> int:
	var fits: Array[int] = []
	for place in game.cards.size():
		if game.can_play(place):
			fits.append(place)
	if fits.is_empty():
		return NONE
	if skill == CARELESS:
		# Turns a card too soon now and then, and takes any card that fits.
		if game.stock.size() > 0 and game.rng.randf() < 0.25:
			return NONE
		return fits[game.rng.randi() % fits.size()]
	if skill == BEGINNER:
		# The card that lies on the most others.
		var best := fits[0]
		var most := -1
		for place in fits:
			var under := 0
			for other in place:
				under += int(game.cards[other] != NONE and place in game.lids[other])
			if under > most:
				most = under
				best = place
		return best
	# The longest chain that can be seen, leaving many different open cards.
	_nodes = 0
	return _look(game, game.cards.duplicate(), game.top, 0)[1]


func _look(game: Node, cards: Array, top: int, depth: int) -> Array:
	var best := [-INF, NONE]
	_nodes += 1
	var ranks := {}
	for place in cards.size():
		if cards[place] == NONE or not _open(game.lids[place], cards):
			continue
		ranks[cards[place] % 13] = true
		if _nodes > look or not Game.is_next(cards[place], top):
			continue
		var card: int = cards[place]
		cards[place] = NONE
		var worth: float = _look(game, cards, card, depth + 1)[0]
		cards[place] = card
		if worth > best[0]:
			best = [worth, place]
	if best[1] == NONE:
		best[0] = depth + ranks.size() * 0.7
	return best


static func _open(lids: Array, cards: Array) -> bool:
	for other in lids:
		if cards[other] != NONE:
			return false
	return true


## Runs vary a lot: compare skills over at least a hundred of them.
func measure(t: RefCounted, skill: int, runs: int) -> Dictionary:
	var game: Node = t.open("up_down")
	var scores: Array[int] = []
	var boards: Array[int] = []
	var first := 0
	var moves := 0
	for number in runs:
		game.rng.seed = number + 1
		game.restart()
		for i in 3000:
			if game.over:
				break
			if game.cleared:
				game.deal(game.board + 1)
			act(game, skill)
			moves += 1
		scores.append(game.score)
		boards.append(game.board)
		first += int(game.board > 1)
	game.free()
	scores.sort()
	boards.sort()
	return {"score": scores[runs / 2], "low": scores[runs / 10], "high": scores[runs * 9 / 10], "board": boards[runs / 2], "top_board": boards[runs * 9 / 10], "first": float(first) / runs, "moves": moves / runs}


func run(t: RefCounted) -> void:
	_deals(t)
	_rules(t)
	_input(t)
	var strong := measure(t, STRONG, 6)
	var beginner := measure(t, BEGINNER, 15)
	var careless := measure(t, CARELESS, 15)
	t.check(beginner.first >= 0.8, "a beginner clears the first board, %s" % beginner)
	t.check(beginner.score >= careless.score * 1.5, "care pays, %s against %s" % [beginner, careless])
	t.check(strong.score >= careless.score * 4, "skill pays, %s against %s" % [strong, careless])
	var game: Node = t.play("up_down", 2, 900.0)
	t.check(game.over and game.hud.is_open(), "a run ends")
	game.free()


## The way the deal was made has to work under the game's own rules.
func _deals(t: RefCounted) -> void:
	var game: Node = t.open("up_down")
	for number in range(1, 21):
		for seed in 3:
			game.rng.seed = number * 100 + seed
			var began := Time.get_ticks_usec()
			game.deal(number)
			t.check(Time.get_ticks_usec() - began < 40000, "board %d is ready at once" % number)
			var whole := {game.top: true}
			for card in game.cards + game.stock:
				whole[card] = true
			t.check(whole.size() == game.shape.size() + Game.stock_at(number) + 1, "board %d is from one deck" % number)
			for place in game.answer.duplicate():
				if place == NONE:
					t.check(game.draw(), "the stock has a card")
				else:
					t.check(game.play(place), "board %d: card %d can be played" % [number, place])
			t.check(game.cleared, "board %d can be cleared" % number)
			game.score = 0
	game.free()


func _rules(t: RefCounted) -> void:
	t.check(Game.is_next(0, 12) and Game.is_next(12, 0), "ace and king are neighbours")
	t.check(Game.is_next(3, 13 + 4) and not Game.is_next(3, 5) and not Game.is_next(3, 16), "only one up or down")
	var game: Node = t.open("up_down")
	game.top = 5
	game.cards.fill(20)
	for place in 5:
		t.check(not game.is_open(place), "the upper row is covered")
	game.cards[5] = 6
	game.cards[6] = 7
	game.cards[7] = 8
	t.check(not game.play(6), "8 does not go on 6")
	t.check(game.play(5) and game.play(6) and game.play(7), "a run goes up")
	t.check(game.score == 6 and game.run == 3, "it pays 1, 2 and 3")
	t.check(game.is_open(0) and game.is_open(1) and not game.is_open(2), "cards below are open now")
	for i in 5:
		game.undo()
	t.check(game.score == 0 and game.run == 0 and game.top == 5 and game.cards[6] == 7, "all of it can be taken back")
	game.play(5)
	game.draw()
	t.check(game.run == 0 and game.score == 1, "turning a card ends the run")
	game.undo()
	t.check(game.cards[5] == NONE, "a turned card can not be taken back")

	# Stuck with something to take back: the player decides.
	game.stock.clear()
	game.cards.fill(NONE)
	game.cards[5] = 6
	game.cards[10] = 11
	game.top = 5
	game.play(5)
	t.check(game.stuck and not game.over, "stuck, but undo is offered")
	game.undo()
	t.check(not game.stuck, "undo gets out of it")
	game.play(5)
	game.draw()
	t.check(game.over, "the empty stock ends the run then")
	t.check(not game.play(10) and not game.draw(), "nothing moves after the end")

	game.restart()
	game.stock.assign([20, 21])
	game.cards.fill(NONE)
	game.cards[3] = 6
	game.top = 5
	game.play(3)
	t.check(game.cleared and game.score == 1 + 10 + 6, "clearing pays for the cards left")
	for frame in 120:
		game.advance(t.DT)
	t.check(game.board == 2 and not game.cleared, "the next board follows")
	game.stock.clear()
	game.cards.fill(NONE)
	game.cards[3] = 20
	game.top = 2
	game._undo.clear()
	game._changed()
	t.check(game.over, "stuck with nothing to take back ends the run")
	game.free()


func _input(t: RefCounted) -> void:
	var game: Node = t.open("up_down")
	for number in [1, 2, 3, 4]:
		game.deal(number)
		var place: int = game.cards.size() - 1
		game.cards[place] = 6
		game.top = 5
		_press(game, game._spot(place) + game._card() / 2.0)
		t.check(game.cards[place] == NONE and game.top == 6, "a tap plays a card on board %d" % number)
		var left: int = game.stock.size()
		_press(game, game._pack().get_center())
		t.check(game.stock.size() == left - 1, "a tap turns a card")
		for one in game.cards.size():
			t.check(game.hud.area().encloses(Rect2(game._spot(one), game._card())), "board %d fits on screen" % number)
	game.free()


func _press(game: Node, at: Vector2) -> void:
	var event := InputEventScreenTouch.new()
	event.position = at
	event.pressed = true
	game._unhandled_input(event)
