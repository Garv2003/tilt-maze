extends RefCounted

const Ten := preload("res://games/ten_down/ten_down.gd")

## Set by tests/ages.gd to play with human limits; null plays perfectly.
var person: RefCounted

var _wait := 0
var _plan := []


## Thinks, shows the line for a moment, then rolls.
func step(game: Node) -> void:
	if game.state == Ten.READY and not game.over:
		_wait += 1
		if _wait == 12:
			_plan = _pick(game)
			game.from_x = _plan[0]
			game.to_x = _plan[1]
			game.bend = _plan[2]
			game._show_line = true
		if _wait >= 50 and (_wait > 200 or _post_clear(game)):
			_wait = 0
			var off := 0.0
			var sway := 0.0
			if person:
				off = person._rng.randfn() * person.limits.shake * 0.9
				sway = person._rng.randfn() * person.limits.shake * 0.4
				if person.slips():
					off += 0.7
			game.throw(_plan[0], _plan[1] + off, _plan[2] + sway, 0.6)
	else:
		_wait = 0
	game.advance(1.0 / 60)


## Will the post be out of the way when the ball gets there?
func _post_clear(game: Node) -> bool:
	if not game.plan[game.frame].post:
		return true
	var late: float = person._rng.randfn() * person.limits.timing if person else 0.0
	var part := Ten.POST_AT / Ten.HEAD
	var time := -Ten.POST_AT / 8.4 + late
	var x: float = lerpf(_plan[0], _plan[1], part) + _plan[2] * 4.0 * part * (1.0 - part)
	return absf(game.post_x(game._clock + time) - x) > 0.5


## A few throws tried in the mind; people only use the straight ones.
func _pick(game: Node) -> Array:
	var post: bool = game.plan[game.frame].post
	game.plan[game.frame].post = false
	var best := [0.0, 0.0, 0.0]
	var least := 99
	for to in [0.0, 0.1, -0.1, 0.22, -0.22, 0.36, -0.36, 0.55, -0.55, 0.72, -0.72]:
		var left: int = game.foresee(0.0, to)
		if left < least:
			least = left
			best = [0.0, to, 0.0]
	game.plan[game.frame].post = post
	return best


func run(t: RefCounted) -> void:
	var scores: Array[int] = []
	for number in 3:
		var game: Node = t.play("ten_down", number, 240.0)
		t.check(game.over and game.frame == 9, "game %d ends after ten frames" % number)
		scores.append(game.score)
		game.free()
	scores.sort()
	t.check(scores[0] >= 100, "a careful player scores well, %s" % [scores])

	var game: Node = t.open("ten_down", 3)
	for layout in Ten.LAYOUTS:
		t.check(Ten.LAYOUTS[layout].size() == 10, "%s has ten pins" % layout)
		t.check(_clears(game, layout), "%s can be cleared in two" % layout)
	game.set_pins("rack")
	t.check(game.foresee(0.0, 1.5) == 10, "a wide throw misses")
	game.throw(0.0, 0.05)
	var left: int = game.foresee(0.0, 0.05)
	for frame in 60 * 5:
		if game.state != Ten.ROLLING:
			break
		game.advance(t.DT)
	t.check(game.standing() == left, "the ball does what was foreseen")
	game.free()

	for sample in [[[10, 10, 10, 10, 10, 10, 10, 10, 10, 10, 10, 10], 300],
			[[5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5], 150],
			[[9, 0, 9, 0, 9, 0, 9, 0, 9, 0, 9, 0, 9, 0, 9, 0, 9, 0, 9, 0], 90],
			[[10, 3, 4], 24], [[7, 3, 5], 20]]:
		var rolls: Array[int] = []
		rolls.assign(sample[0])
		t.check(Ten.total(rolls) == sample[1], "scoring gives %d" % sample[1])


## Searches two throws that take every pin.
func _clears(game: Node, layout: String) -> bool:
	var tries := []
	for from in [0.0, 0.5, -0.5]:
		for to in [0.0, 0.12, -0.12, 0.3, -0.3, 0.6, -0.6, 0.75, -0.75]:
			for bow in [0.0, 0.4, -0.4]:
				tries.append([from, to, bow])
	var firsts := []
	for go in tries.slice(0, 27):
		game.set_pins(layout)
		firsts.append([game.foresee(go[0], go[1], go[2]), go])
	firsts.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	if firsts[0][0] == 0:
		return true
	for first in firsts.slice(0, 5):
		game.set_pins(layout)
		game.foresee(first[1][0], first[1][1], first[1][2], 0.6, true)
		for go in tries:
			if game.foresee(go[0], go[1], go[2]) == 0:
				return true
	return false
