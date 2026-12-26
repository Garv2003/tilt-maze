extends RefCounted

const Game := preload("res://games/soft_landing/soft_landing.gd")

var person: RefCounted
var blind := false
var _rng := RandomNumberGenerator.new()
var _pad := Vector2.ZERO
var _floor := -1.0
var _off := 0.0
var _hold := 0


func _init() -> void:
	_rng.seed = 11  # the same play every time


## Steers over a pad and brakes in time.
func step(game: Node) -> void:
	if blind:
		if _rng.randf() < 0.04:
			game.push = [_rng.randf() < 0.4, _rng.randf() < 0.4]
		game.advance(1.0 / 60)
		return
	var item: Dictionary = game.floors[0]
	if item.y != _floor:
		_floor = item.y
		_choose(game, item)
	var far: float = game.height()
	var x := (_pad.x + _pad.y) / 2.0 + _off
	if far > 4.5 and not item.cans.is_empty() and item.cans[0].y > game.at.y and absf(item.cans[0].x - game.at.x) < 3.0:
		x = item.cans[0].x
	var want := clampf((x - game.at.x) * 1.1, -3.0, 3.0)
	var side: float = (want - game.speed.x) * 0.9
	var careful: float = 1.0 if person == null else 1.0 + person.limits.track
	var most: float = minf(5.5, sqrt(1.2 + 2.0 * 2.6 * maxf(far, 0.0)) / careful)
	if far < 1.0:
		most = 1.3
	# Not over the pad yet: hang back and slide across first.
	if far < 4.0 and absf(x - game.at.x) > (_pad.y - _pad.x) * 0.35:
		most = 0.5
	var brake: float = (game.speed.y - most) * 2.0
	var hand := Vector2(clampf(side, -1, 1), clampf(brake, -1, 1))
	if person != null:
		hand = person.steer(hand)
	# A finger does not flutter: it stays down or up for a moment.
	_hold -= 1
	if _hold <= 0:
		_hold = 5
		if hand.y > 0.15:
			game.push = [true, true]
		else:
			game.push = [hand.x < -0.3, hand.x > 0.3]
	game.advance(1.0 / 60)


func _choose(game: Node, item: Dictionary) -> void:
	var small := (item.narrow.x + item.narrow.y) / 2.0 as float
	var dare: bool = game.fuel < 70.0 or absf(small - game.at.x) < 4.5
	if person != null:
		dare = game.fuel < 45.0 or _rng.randf() < 0.7 - person.limits.shake * 1.6
		_off = _rng.randfn() * person.limits.shake * 1.2
		if person.slips():
			_off += 1.5
	_pad = item.narrow if dare else item.wide


func pose(game: Node) -> void:
	for frame in 60 * 21:
		step(game)
	game.refresh()


func run(t: RefCounted) -> void:
	for number in 3:
		var game: Node = t.play("soft_landing", number, 45.0)
		t.check(game.landed >= 4, "a calm pilot goes on, %d landings in run %d" % [game.landed, number])
		game.free()
	var idle: Node = t.open("soft_landing", 2)
	for frame in 60 * 20:
		idle.advance(t.DT)
	t.check(idle.ended and idle.hud.is_open(), "never braking ends the run")
	idle.free()

	# Both pads can always be reached, and they never overlap.
	var game: Node = t.open("soft_landing", 5)
	var fine := true
	for i in 300:
		game._add_floor()
		var item: Dictionary = game.floors.pop_back()
		var apart: bool = item.wide.y + 0.4 < item.narrow.x or item.narrow.y + 0.4 < item.wide.x
		fine = fine and apart and minf(item.wide.x, item.narrow.x) >= 0.0 and maxf(item.wide.y, item.narrow.y) <= Game.WIDE
	t.check(fine, "pads lie apart and on the floor")

	for plan in [["narrow", 1.0, 100.0, 6], ["wide", 2.0, 60.0, 1], ["wide", 4.0, 40.0, 1]]:
		game.restart()
		var item: Dictionary = game.floors[0]
		var pad: Vector2 = item[plan[0]]
		game.fuel = 50.0
		game.at = Vector2((pad.x + pad.y) / 2.0, item.y - Game.FEET - 0.001)
		game.speed = Vector2(0, plan[1])
		game.advance(1.0 / 60)
		t.check(game.landed == 1 and game.score == plan[3] and absf(game.fuel - plan[2]) < 1.0, "%s pad at %.1f: %d points, %d fuel" % [plan[0], plan[1], game.score, game.fuel])
	game.restart()
	game.at = Vector2(0.45 if minf(game.floors[0].wide.x, game.floors[0].narrow.x) > 1.0 else 9.55, game.floors[0].y - Game.FEET - 0.001)
	if not game.on_pad(game.floors[0].wide, game.at.x) and not game.on_pad(game.floors[0].narrow, game.at.x):
		game.speed = Vector2(0, 2.0)
		game.advance(1.0 / 60)
		t.check(not game.ended and game.fuel < 80.0 and game.speed.y < 0.0, "slow on the rocks bounces")
		game.at.y = game.floors[0].y - Game.FEET - 0.001
		game.speed = Vector2(0, 4.0)
		game.advance(1.0 / 60)
		t.check(game.ended, "fast on the rocks ends the run")
	game.restart()
	game.fuel = 0.0
	game.push = [true, true]
	game.advance(0.1)
	t.check(game.speed.y > 1.0, "no fuel, no engines")
	game.free()
