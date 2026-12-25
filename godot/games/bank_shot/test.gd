extends RefCounted

const Bank := preload("res://games/bank_shot/bank_shot.gd")

## Set by tests/ages.gd to play with human limits; null plays perfectly.
var person: RefCounted

var _wait := 0
var _shot := Vector2.ZERO


## Aims at the best plain shot for a moment, then plays it.
func step(game: Node) -> void:
	if game.can_strike():
		_wait += 1
		if _wait == 10:
			_shot = _pick(game)
		elif _wait > 10:
			game._aim.pull = _shot
		if _wait == 60:
			_wait = 0
			game._aim.pull = Vector2.ZERO
			game.strike(_by_hand(_shot) if person else _shot)
	else:
		_wait = 0
	game.advance(1.0 / 60)


func _by_hand(shot: Vector2) -> Vector2:
	var shake: float = person.limits.shake
	var off: float = person._rng.randfn() * shake * 0.08
	if person.slips():
		off += 0.15
	return (shot.rotated(off) * (1.0 + person._rng.randfn() * shake * 0.4)).limit_length(1.0)


## The straightest shot on offer.
func _pick(game: Node) -> Vector2:
	var best := Vector2.ZERO
	var most := -1.0
	for shot in game.plain_shots():
		var gone: Vector2 = shot.normalized().dot((game.at[1] - game.at[0]).normalized()) * Vector2.ONE
		if gone.x > most:
			most = gone.x
			best = shot
	return best if best != Vector2.ZERO else (game.at[1] - game.at[0]).normalized() * 0.6


func run(t: RefCounted) -> void:
	var pots: Array[int] = []
	for number in 8:
		var game: Node = t.play("bank_shot", number, 75.0)
		pots.append(game.pots)
		t.check(game.at.size() <= Bank.MOST_GREY + 2, "grey balls are limited")
		game.free()
	pots.sort()
	t.check(pots[0] >= 8, "a careful player keeps potting, %s" % [pots])

	# Every table offers a plain shot; most also offer one that uses a cushion.
	var banked := 0
	for number in 12:
		var game: Node = t.open("bank_shot", number)
		for extra in number % 5:
			game._add_grey()
		game.pots = number
		game.place_orange()
		t.check(not game.plain_shots().is_empty(), "table %d has a plain shot" % number)
		for turn in 90:
			var end: Dictionary = game.foresee(Vector2.from_angle(turn * TAU / 90.0) * 0.8)
			if end.potted and not end.lost and end.banks > 0:
				banked += 1
				break
		game.free()
	t.check(banked >= 6, "cushion shots are there for the taking, %d of 12" % banked)

	var wild: Node = t.open("bank_shot", 4)
	for go in 60:
		if wild.can_strike():
			wild.strike(Vector2.from_angle(go * 2.4))
		for frame in 60 * 8:
			if wild.can_strike() or wild.over:
				break
			wild.advance(t.DT)
	t.check(wild.over and wild.score < 20, "wild hitting loses, %d" % wild.score)
	wild.restart()
	t.check(wild.at.size() == 2 and wild.misses == 0 and not wild.over, "restart is clean")
	# The white ball is saved once.
	wild.at[1] = Vector2(4, 4)
	wild.at[0] = Vector2(1.5, 1.5)
	for go in 2:
		wild.at[0] = Vector2(1.5, 1.5)
		wild.strike(Vector2(-0.4, -0.4))
		for frame in 60 * 5:
			wild.advance(t.DT)
		t.check(wild.over == (go == 1), "white drop %d" % (go + 1))
	wild.free()
	t.check(Bank.worth(0) == 1 and Bank.worth(2) == 5 and Bank.worth(9) == 7, "points")
