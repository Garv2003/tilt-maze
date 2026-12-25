extends RefCounted

const TwoStep := preload("res://games/two_step/two_step.gd")

## Set by tests/ages.gd to play with human limits; null plays well.
var person: RefCounted
## How often a side path is taken.
var greed := 0.5
var _planned := -1
var _to := 0
var _off := 0.0
var _noise := RandomNumberGenerator.new()


## Picks the next tile, then taps up to 40 ms early or late.
func step(game: Node) -> void:
	game.advance(1.0 / 60)
	if game.over:
		return
	var beat: int = game.steps * 10 + game.spares
	if _planned != beat:
		_planned = beat
		var next: Array = game.tiles[game.here].next
		_to = next[0]
		for tile in next:
			if game.tiles[tile].gem == (_noise.randf() < greed):
				_to = tile
		_off = _noise.randf_range(-0.04, 0.04)
		if person and person.slips():
			_off = 0.25
	if person:
		if person.press_in(game.seconds_to(_to) + _off):
			_planned = -1
			game.tap()
	elif game.seconds_to(_to) <= _off:
		game.tap()


func run(t: RefCounted) -> void:
	var scores: Array[int] = []
	for number in 10:
		var game: Node = t.play("two_step", number, 30.0)
		t.check(not game.over, "run %d can go on, ended at step %d" % [number, game.steps])
		scores.append(game.score)
		game.free()

	var idle: Node = t.open("two_step")
	for frame in 60 * 10:
		idle.advance(t.DT)
	t.check(not idle.over, "the start waits")
	var bot: RefCounted = new_bot()
	while idle.steps < TwoStep.LESSONS:
		bot.step(idle)
	for frame in 60 * 10:
		idle.advance(t.DT)
	t.check(idle.over, "doing nothing loses later on")
	idle.free()

	var fell := 0
	for number in 8:
		var wild: Node = t.open("two_step", number)
		for frame in 60 * 30:
			wild.advance(t.DT)
			if frame % 31 == 0:
				wild.tap()
		fell += int(wild.over)
		wild.free()
	t.check(fell == 8, "tapping without looking loses, %d of 8" % fell)

	# Every fork can be left both ways and both come back together.
	var map: Node = t.open("two_step", 3)
	map.here = 300
	map._extend()
	var forks := 0
	for tile in 300:
		var next: Array = map.tiles[tile].next
		t.check(not next.is_empty(), "tile %d leads on" % tile)
		if next.size() == 2:
			forks += 1
			var spread := absf(Vector2(map.tiles[next[0]].at - map.tiles[tile].at).angle_to(Vector2(map.tiles[next[1]].at - map.tiles[tile].at)))
			t.check(spread > TwoStep.WIDEST * 2.0, "choices at tile %d do not overlap" % tile)
	t.check(forks >= 5, "side paths turn up, got %d" % forks)
	map.free()


func new_bot() -> RefCounted:
	return get_script().new()
