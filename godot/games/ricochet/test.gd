extends RefCounted

const Person := preload("res://tests/person.gd")
const Save := preload("res://shared/save.gd")

var _wait := 0


## Aims for a while, misses once in a while, then plays the known answer.
func step(game: Node) -> void:
	_wait += 1
	if not game.flying and not game.won:
		var off := 0.12 if game.shots == 0 and game.level > 1 else 0.0
		game._aim.pull = Vector2.from_angle(game.answer + off) * 0.8
		if _wait > 200:
			_wait = 0
			game._aim.pull = Vector2.ZERO
			game.shoot(game.answer + off)
	game.advance(1.0 / 60)


func run(t: RefCounted) -> void:
	var game: Node = t.open("ricochet")
	var slowest := 0
	for number in range(1, 151):
		game._work = 0
		game.deal(number)
		slowest = maxi(slowest, game._work)
		t.check(game._solid(), "board %d has a shot with room either side" % number)
		game.shoot(game.answer)
		for frame in 60 * 8:
			game.advance(t.DT)
		t.check(game.won and game.stars() == 3, "board %d is cleared by its answer" % number)
		game.hud._close_panel(true)
	t.check(slowest < 1500, "boards are quick to make, slowest took %d flights" % slowest)
	t.check(Save.best("ricochet") == 150, "cleared boards are saved")

	# Of all half-degree shots, some run of three wins but most lose.
	var shares: Array[int] = []
	for number in [1, 2, 3, 5, 8, 12, 16, 20, 30, 40]:
		game.deal(number)
		var wins := 0
		var run_length := 0
		var longest := 0
		for notch in 720:
			run_length = run_length + 1 if game.trace(notch * game.NOTCH).won else 0
			wins += mini(run_length, 1)
			longest = maxi(longest, run_length)
		shares.append(wins)
		t.check(longest >= 3, "board %d has three winning angles in a row" % number)
	t.check(shares.slice(5).max() < 60, "late boards need planning, winning angles %s of 720" % [shares])

	game.deal(1)
	game.shoot(0.0)
	for frame in 60 * 5:
		game.advance(t.DT)
	t.check(not game.won and not game.flying and false not in [game._aim.enabled], "a miss can be retried")
	t.check(game._broken.count(true) == 0, "targets return after a miss")

	# A child who has seen the answer still needs a hand that can hit it.
	for number in range(1, 9):
		game.deal(number)
		var child := Person.new("10", number)
		var hits := 0
		for go in 20:
			hits += int(game.trace(game.answer + child._rng.randfn() * child.limits.shake * 0.12).won)
		t.check(hits >= 9, "board %d is within a child's aim, %d of 20" % [number, hits])
	game.free()
