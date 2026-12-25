extends RefCounted

const Game := preload("res://games/twenty_ones/twenty_ones.gd")
const KEEP := 4

enum { CARELESS, BEGINNER, STRONG }

static var _worth: Array[float] = []

var _wait := 0


func step(game: Node) -> void:
	_wait += 1
	if _wait % 55 == 0:
		act(game, STRONG)
	game.advance(1.0 / 60)


func act(game: Node, skill: int) -> void:
	var move := choose(game, skill)
	if move == KEEP:
		game.swap()
	else:
		game.place(move)


## A column 0-3, or KEEP.
static func choose(game: Node, skill: int) -> int:
	if skill == CARELESS:
		return game.laid * 7 % 4 if game.rng == null else game.rng.randi_range(0, 3)
	if skill == BEGINNER:
		var now := _highest(game, game.current)
		if now[1] < 0 and (game.kept == -1 or _highest(game, game.kept)[1] >= 0):
			return KEEP
		return now[0]
	if _worth.is_empty():
		_learn()
	var here := _best(game, game.current)
	if game.kept == -1:
		return KEEP if here[1] < -0.15 else here[0]
	var other := _best(game, game.kept)
	return KEEP if other[1] + _spare(game.current) > here[1] + _spare(game.kept) + 0.05 else here[0]


## Takes a clear, or else the fullest column that can bear the card.
static func _highest(game: Node, card: int) -> Array:
	var best := [0, -1]
	for column in 4:
		var what: int = game.result(column, card)
		var sum: int = -1 if what == Game.OVER else 99 if what != Game.FITS else game.total(game.columns[column] + [card])
		if sum > best[1]:
			best = [column, sum]
	return best


static func _spare(card: int) -> float:
	return 0.5 if Game.value(card) == 10 else 0.6 if Game.value(card) == 1 else 0.0


static func _best(game: Node, card: int) -> Array:
	var best := [0, -INF]
	for column in 4:
		var state := [0, false, 0]
		for laid in game.columns[column]:
			state = [state[0] + Game.value(laid), state[1] or Game.value(laid) == 1, state[2] + 1]
		var gain := _after(state, Game.value(card)) - _of(state)
		if gain > best[1]:
			best = [column, gain]
	return best


static func _index(state: Array) -> int:
	return state[0] * 10 + int(state[1]) * 5 + state[2]


static func _of(state: Array) -> float:
	return _worth[_index(state)]


static func _after(state: Array, value: int) -> float:
	var sum: int = state[0] + value
	var ace: bool = state[1] or value == 1
	var best := sum + 10 if ace and sum + 10 <= 21 else sum
	if sum > 21:
		return -3.0 + _worth[0]
	if best == 21:
		return 1.0 + _worth[0]
	if state[2] == 4:
		return 2.0 + _worth[0]
	return _worth[_index([sum, ace, state[2] + 1])]


## What a column is worth, worked out by playing it in every way.
static func _learn() -> void:
	_worth.resize(220)
	_worth.fill(0.0)
	for turn in 25:
		for sum in 22:
			for ace in 2:
				for count in 5:
					var state := [sum, ace == 1, count]
					var here := _worth[_index(state)]
					var worth := 0.0
					for value in range(1, 11):
						worth += (16 if value == 10 else 4) / 52.0 * maxf(_after(state, value), here - 0.35)
					_worth[_index(state)] = clampf(worth, -3.0, 5.0)


## Middle score, middle count of cards, share that finished the first deck.
static func measure(t: RefCounted, skill: int, runs: int) -> Dictionary:
	var game: Node = t.open("twenty_ones")
	var scores: Array[int] = []
	var cards: Array[int] = []
	var decks := 0
	var bot: RefCounted = new()
	for number in runs:
		game.rng.seed = number + 1
		game.restart()
		for i in 4000:
			if game.over:
				break
			bot.act(game, skill)
			game._leaving.clear()
			game._notes.clear()
		scores.append(game.score)
		cards.append(game.laid)
		decks += int(game.deck > 1)
	game.free()
	scores.sort()
	cards.sort()
	return {"score": scores[runs / 2], "low": scores[runs / 10], "high": scores[runs * 9 / 10], "cards": cards[runs / 2], "decks": float(decks) / runs}


func run(t: RefCounted) -> void:
	_rules(t)
	_input(t)
	var strong := measure(t, STRONG, 40)
	var beginner := measure(t, BEGINNER, 40)
	var careless := measure(t, CARELESS, 40)
	t.check(strong.decks >= 0.7, "a strong player finishes a deck, %s" % strong)
	t.check(beginner.score >= careless.score * 4, "care pays, %s against %s" % [beginner, careless])
	t.check(strong.score >= beginner.score * 1.7, "skill pays, %s against %s" % [strong, beginner])
	t.check(careless.decks == 0.0, "a careless player loses in the first deck")
	var game: Node = t.play("twenty_ones", 3, 400.0)
	t.check(game.hud.is_open() and game.over, "a run ends")
	game.free()


func _rules(t: RefCounted) -> void:
	# Ranks count from 0: 0 ace, 9 ten, 12 king.
	t.check(Game.total([0, 12]) == 21, "ace and king are 21")
	t.check(Game.total([0, 13]) == 12, "two aces are 12")
	t.check(Game.total([0, 8, 9]) == 20, "an ace falls back to 1")
	t.check(Game.total([10, 11, 12]) == 30, "faces are 10")
	var game: Node = t.open("twenty_ones")
	var whole := {}
	for card in game.stock + [game.current]:
		whole[card] = true
	t.check(whole.size() == 52, "a deck has 52 different cards")

	game.current = 12
	game.place(0)
	game.current = 0
	t.check(game.result(0, 0) == Game.CLEAR, "21 is seen coming")
	game.place(0)
	t.check(game.score == 10 and game.columns[0].is_empty(), "21 clears and pays 10")
	game.columns[1] = [12, 25]
	game.current = 13
	game.place(1)
	t.check(game.score == 30 and game.chain == 2, "a second clear soon after pays double")
	for i in 3:
		game.columns[2] = []
		game.current = 1
		game.place(2)
	t.check(game.next_chain() == 1, "three plain cards end the chain")
	game.columns[3] = [1, 14, 27, 40]
	game.current = 2
	game.place(3)
	t.check(game.score == 50 and game.columns[3].is_empty(), "five cards pay 20")
	game.columns[3] = [12, 11]
	game.current = 1
	game.place(3)
	t.check(game.strikes == 1 and game.columns[3].is_empty() and game.chain == 0, "over 21 is a strike")

	var now: int = game.current
	var next: int = game.stock[-1]
	game.swap()
	t.check(game.kept == now and game.current == next, "keeping a card brings the next one")
	game.swap()
	t.check(game.kept == next and game.current == now, "keeping again trades them")

	# A new deck leaves out what lies on the table and forgives one strike less.
	game.columns.assign([[], [], [5], [30]])
	game.stock.clear()
	game.current = 40
	game.kept = 7
	game.place(0)
	var all: Array = game.stock + game.columns[0] + game.columns[1] + game.columns[2] + game.columns[3] + [game.kept, game.current]
	var seen := {}
	for card in all:
		seen[card] = true
	t.check(all.size() == 52 and seen.size() == 52, "no card is there twice in a new deck")
	t.check(game.deck == 2 and game.strikes == 0 and game.allowed() == 3, "the second deck allows three strikes")
	for i in 3:
		game.columns[1] = [12, 25]
		game.current = 38
		game.place(1)
	t.check(game.over, "the last strike ends the run")
	var score: int = game.score
	game.current = 3
	game.place(0)
	game.swap()
	t.check(game.columns[0].size() == 1 and game.score == score, "nothing moves after the end")
	game.free()


func _input(t: RefCounted) -> void:
	var game: Node = t.open("twenty_ones")
	for column in 4:
		var card: int = game.current
		game.columns[column] = []
		var event := InputEventScreenTouch.new()
		event.pressed = true
		event.position = game._column(column).get_center()
		game._unhandled_input(event)
		t.check(game.columns[column] == [card], "a tap lays the card on column %d" % column)
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = game._kept_rect().get_center()
	var now: int = game.current
	game._unhandled_input(touch)
	t.check(game.kept == now, "a tap keeps the card")
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_2
	game.columns[1] = []
	now = game.current
	game._unhandled_input(key)
	t.check(game.columns[1] == [now], "keys 1 to 4 work")
	game.free()
