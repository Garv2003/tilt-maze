extends RefCounted

const ShiftyPairs := preload("res://games/shifty_pairs/shifty_pairs.gd")

## Cards a person holds in mind, seconds to choose one, and how often a swap is
## not followed. Rough estimates, not measurements.
const SPAN := {"10": 4.5, "20": 6.5, "24": 6.5, "50": 5.5}
const PACE := {"10": 1.0, "20": 0.7, "24": 0.7, "50": 0.95}
const LOST := {"10": 0.12, "20": 0.05, "24": 0.05, "50": 0.09}

## Set by tests/ages.gd to play with human limits; null remembers everything.
var person: RefCounted
var _rng := RandomNumberGenerator.new()
var _span := 99.0
var _mind := {}  # place -> shape, oldest first
var _wait := 0.0
var _board := -1
var _swap := Vector2i(-1, -1)


func step(game: Node) -> void:
	game.advance(1.0 / 60)
	if game.over:
		return
	if _board != game.board:
		_board = game.board
		_mind.clear()
		if person and _span == 99.0:
			_rng.seed = hash([person.age, game.cards])
			_span = maxf(3.0, _rng.randfn(SPAN[person.age], 0.8))
	if game.swap != _swap:
		if game.swap.x >= 0:
			_follow(game.swap)
		_swap = game.swap
	if game.phase != ShiftyPairs.READY:
		_wait = 0.3
		return
	_wait -= 1.0 / 60
	if _wait > 0.0:
		return
	_wait = PACE[person.age] * _rng.randf_range(0.7, 1.4) if person else 0.3
	var place := _choose(game)
	game.tap(place)
	_note(place, game.cards[place])


## Seen again is fresh again; what is over the span is forgotten, oldest first.
func _note(place: int, shape: int) -> void:
	_mind.erase(place)
	if person and person.slips():
		return
	_mind[place] = shape
	while _mind.size() > _span:
		_mind.erase(_mind.keys()[0])


func _follow(swap: Vector2i) -> void:
	if person and _rng.randf() < LOST[person.age]:
		return
	var one: int = _mind.get(swap.x, -1)
	var two: int = _mind.get(swap.y, -1)
	_mind.erase(swap.x)
	_mind.erase(swap.y)
	if one >= 0:
		_mind[swap.y] = one
	if two >= 0:
		_mind[swap.x] = two


func _choose(game: Node) -> int:
	for place in _mind.keys():
		if game.cards[place] == -1:
			_mind.erase(place)
	if game.up.size() == 1:
		var want: int = game.cards[game.up[0]]
		for place in _mind:
			if _mind[place] == want and place != game.up[0]:
				return place
	else:
		for place in _mind:
			for other in _mind:
				if place != other and _mind[place] == _mind[other]:
					return place
	# Something not seen yet, or anything at all.
	var fresh: Array[int] = []
	var rest: Array[int] = []
	for place in game.cards.size():
		if game.cards[place] >= 0 and not place in game.up:
			rest.append(place)
			if not _mind.has(place):
				fresh.append(place)
	var from := fresh if not fresh.is_empty() else rest
	return from[_rng.randi() % from.size()]


func run(t: RefCounted) -> void:
	for number in 8:
		var game: Node = t.open("shifty_pairs", number)
		var bot: RefCounted = get_script().new()
		for frame in 60 * 240:
			if game.over or game.board >= 6:
				break
			bot.step(game)
		t.check(game.board >= 6, "perfect memory clears six boards, run %d got %d" % [number, game.board])
		game.free()

	var lost := 0
	for number in 8:
		var wild: Node = t.open("shifty_pairs", number)
		for frame in 60 * 200:
			wild.advance(t.DT)
			if frame % 10 == 0:
				wild.tap(wild.rng.randi() % wild.cards.size())
		lost += int(wild.over)
		wild.free()
	t.check(lost == 8, "turning cards at random loses, %d of 8" % lost)

	var game: Node = t.open("shifty_pairs", 2)
	for number in 12:
		game.board = number
		game._deal()
		for kind in ShiftyPairs.KINDS:
			t.check(game.cards.count(kind) in [0, 2], "shapes come in twos on board %d" % number)
	game.restart()
	var other := 1
	while game.cards[other] == game.cards[0]:
		other += 1
	var before: Array = game.cards.duplicate()
	var had: int = game.misses
	game.tap(0)
	game.tap(0)
	t.check(game.up.size() == 1, "the same card twice does nothing")
	game.tap(other)
	for frame in 60 * 3:
		game.advance(t.DT)
	var moved := 0
	for i in before.size():
		moved += int(before[i] != game.cards[i])
	t.check(game.misses == had - 1, "a miss costs one")
	t.check(moved in [0, 2] and game.phase == ShiftyPairs.READY, "two cards change places")
	var twin := 1
	while game.cards[twin] != game.cards[0]:
		twin += 1
	game.tap(0)
	game.tap(twin)
	for frame in 60:
		game.advance(t.DT)
	t.check(game.score == 1 and game.left() == before.size() - 2, "a pair is taken")
	game.free()
