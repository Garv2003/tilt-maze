extends RefCounted

const DialIn := preload("res://games/dial_in/dial_in.gd")

## Set by tests/ages.gd to play with human limits; null plays well.
var person: RefCounted
## How often it waits for the last sliver.
var greed := 0.4
var _planned := -1
var _sliver := false
var _off := 0.0
var _noise := RandomNumberGenerator.new()


func step(game: Node) -> void:
	game.advance(1.0 / 60)
	if game.over:
		return
	var turn: int = game.hits * 10 + game.spares
	if _planned != turn or game._bad == 0.0:
		_planned = turn
		_sliver = _noise.randf() < greed
		_off = _noise.randf_range(-0.04, 0.04)
		if person and person.slips():
			_off = 0.3
	var left: float = game.seconds_to(_sliver) + _off
	if person:
		if person.press_in(left):
			_planned = -1
			game.tap()
	elif left <= 0.0:
		game.tap()


func run(t: RefCounted) -> void:
	var points: Array[int] = []
	for number in 12:
		var game: Node = t.play("dial_in", number, 40.0)
		t.check(not game.over, "run %d can go on, ended after %d hits" % [number, game.hits])
		points.append(game.score)
		game.free()

	var idle: Node = t.open("dial_in")
	for frame in 60 * 20:
		idle.advance(t.DT)
	t.check(not idle.over and idle.score == 0, "the start waits")
	idle.hits = DialIn.LESSONS
	for frame in 60 * 20:
		idle.advance(t.DT)
	t.check(idle.over, "never tapping loses later on")
	idle.free()

	var fell := 0
	for number in 8:
		var wild: Node = t.open("dial_in", number)
		for frame in 60 * 40:
			wild.advance(t.DT)
			if frame % 29 == 0:
				wild.tap()
		fell += int(wild.over)
		wild.free()
	t.check(fell == 8, "tapping without looking loses, %d of 8" % fell)

	# However fast the hand, the next mark leaves time to react, and no outline
	# touches the mark or appears under the hand.
	var deal: Node = t.open("dial_in")
	for number in 600:
		deal.hits = number / 4
		deal.pace = lerpf(DialIn.START_PACE, DialIn.MAX_PACE, number / 600.0)
		deal._deal()
		t.check(deal.to_mark / deal.pace >= DialIn.LEAST_TIME, "time to react")
		t.check(deal.to_mark + deal.width < TAU - 0.5, "the mark fits on the dial")
		for from in deal.decoys:
			t.check(from >= 0.4 and from + deal.width < deal.to_mark - 0.2, "outlines stand clear")

	deal.restart()
	deal.to_mark = -deal.width * 0.3
	deal.tap()
	t.check(deal.score == 1, "the mark pays one")
	deal.to_mark = -deal.width * 0.9
	deal.tap()
	t.check(deal.score == 4, "the sliver pays three")
	deal.to_mark = deal.forgive() * 0.9
	deal.tap()
	t.check(deal.score == 5, "a slightly early tap counts")
	deal.free()
