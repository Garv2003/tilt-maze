extends RefCounted

const SwingOut := preload("res://games/swing_out/swing_out.gd")

## Set by tests/ages.gd to play with human limits; null plays perfectly.
var person: RefCounted
var greedy := false
var _hold := false
var _noise := RandomNumberGenerator.new()
var _late := 0


func step(game: Node) -> void:
	_hold = _person_holds(game) if person else _decide(game)
	game.advance(1.0 / 60, _hold)


func _decide(game: Node) -> bool:
	if game.waiting:
		return true
	if game.peg.is_empty():
		var next: Dictionary = game.target()
		# Drop below the peg before grabbing, so the swing has room.
		return not next.is_empty() and next.at.x > game.pos.x - 40.0 and game.pos.y > next.at.y - 60.0 \
			and (game.vel.y > 0.0 or next.at.x - game.pos.x < 150.0)
	if game.vel.x <= 0.0 or game.pos.y < game.peg.at.y or game.pos.x < game.peg.at.x:
		return true
	if greedy and game.loops < 1 and game.peg.life > 1.0 and game.vel.length() > 900.0:
		return true
	var slope: float = -game.vel.y / game.vel.x
	if slope < 0.55:
		_late = _noise.randi_range(0, 4)
		return true
	_late -= 1
	return _late > 0


var _since := 0.0
var _grabbed := -1
var _slip := 0.0


## Aims to let go 40 degrees past the bottom, and grabs once level with a peg.
func _person_holds(game: Node) -> bool:
	if game.waiting:
		return true
	if game.peg.is_empty():
		if _hold and game._used_up:
			_since = -person.limits.track
			return false
		if not _hold and not _good_grab(game):
			_since = 0.0
			return false
		_since += 1.0 / 60
		return _hold or person.press_in(-_since)
	if _grabbed != game.grabs:
		_grabbed = game.grabs
		_slip = 0.3 if person.slips() else 0.0
	var arm: Vector2 = game.pos - game.peg.at
	if game.vel.x <= 0.0 or arm.y <= 0.0:
		_since = 0.0
		return true
	var turn: float = arm.angle() - (PI / 2.0 - 0.7)
	return not person.press_in(turn * arm.length() / maxf(game.vel.length(), 1.0) + _slip)


func _good_grab(game: Node) -> bool:
	var next: Dictionary = game.target()
	return not next.is_empty() and next.at.x > game.pos.x - 40.0 and game.pos.y > next.at.y - 60.0 \
			and (game.vel.y > 0.0 or next.at.x - game.pos.x < 150.0)


func run(t: RefCounted) -> void:
	var grabs: Array[int] = []
	for number in 12:
		var game: Node = t.play("swing_out", number, 30.0)
		grabs.append(game.grabs)
		game.free()
	grabs.sort()
	t.check(grabs[2] >= 15, "a good player gets far, grabs %s" % [grabs])

	var idle: Node = t.open("swing_out")
	for frame in 60 * 8:
		idle.advance(t.DT, false)
	t.check(idle.waiting and not idle.over, "the first peg waits for a press")
	for frame in 60 * 20:
		idle.advance(t.DT, true)
	t.check(idle.score < 10, "never letting go earns nothing")
	idle.free()

	# Holding on must never carry a run: the peg snaps and a new press is needed.
	var stuck: Node = t.open("swing_out")
	var frames := 0
	while not stuck.over and frames < 60 * 40:
		var on_first: bool = not stuck.peg.is_empty() and stuck.peg.number == 0
		stuck.advance(t.DT, not (on_first and stuck.vel.x > 300.0 and stuck.vel.y < -300.0))
		frames += 1
	t.check(stuck.over and stuck.nets == 0, "holding on for ever falls through both nets")
	stuck.free()

	var careless := 0
	for number in 8:
		var wild: Node = t.open("swing_out", number)
		for frame in 60 * 60:
			wild.advance(t.DT, frame % 47 < 25)
		careless += int(wild.over)
		wild.free()
	t.check(careless >= 7, "pressing without looking loses, %d of 8" % careless)

	var loop: Node = t.open("swing_out")
	loop.waiting = false
	loop.peg = loop.pegs[1]
	loop._turned = TAU - 0.01
	loop.vel = Vector2(1200, 0)
	loop.pos = loop.peg.at + Vector2(0, 200)
	loop._turned = -TAU + 0.01
	loop.advance(t.DT, true)
	t.check(loop.bonus == SwingOut.LOOP, "a full loop pays")
	loop.free()
