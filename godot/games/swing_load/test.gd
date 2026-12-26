extends RefCounted

const Game := preload("res://games/swing_load/swing_load.gd")

var person: RefCounted
var blind := false  # taps without looking
var _rng := RandomNumberGenerator.new()
var _dare := true
var _goal := 0.0
var _seen := false
var _last := 0.0
var _slip := 0.0


func _init() -> void:
	_rng.seed = 11  # the same play every time


## Stops near the truck, then lets go when the crate would land on it.
func step(game: Node) -> void:
	if blind:
		if _rng.randf() < 0.02:
			game.tap()
		game.advance(1.0 / 60)
		return
	if game.state == Game.SLIDE:
		if not _seen:
			_seen = true
			_plan(game)
		# Stop where the load will hang over the goal, or a little early to throw.
		var want: float = clampf(_aim(game, 0.6) - (0.5 * game.way if _dare else 0.0), -2.2, 2.2)
		var left: float = (want - game.crane) * game.way / game.slide_speed()
		if left > -0.3 and left < 1.0 and _press(left):
			game.tap()
			_last = 9.0
	elif game.state == Game.STOP:
		_seen = false
		var fall: Vector2 = game.fall_to(maxf(Game.BED, game._floor_under(_goal)))
		var off: float = fall.y - _aim(game, fall.x) - _slip
		if game._swing > 4.0 and absf(game.angle) < 0.1:
			game.tap()
		elif not _dare and absf(game.spin) * game.rope > 0.55:
			_last = off
		else:
			# Seconds until the landing place crosses the goal.
			var rate := (off - _last) * 60.0
			_last = off
			if game._swing > 0.25 and (absf(off) < 0.12 or rate != 0.0 and -off / rate > -0.1 and -off / rate < 0.5 and _press(-off / rate)):
				game.tap()
	game.advance(1.0 / 60)


func _press(left: float) -> bool:
	return left <= 0.0 if person == null else person.press_in(left)


func _aim(game: Node, time: float) -> float:
	return game.truck_in(time) + _goal


func _plan(game: Node) -> void:
	_dare = true if person == null else _rng.randf() < 0.75
	_slip = 0.0
	if person != null:
		_slip = _rng.randfn() * person.limits.shake * 0.8
		if person.slips():
			_slip += 1.6
	# The widest free place on the truck.
	var best := -1.0
	for i in 17:
		var x: float = (i / 8.0 - 1.0) * (game.half - 0.35)
		var worth := -absf(x) * 0.12
		for off in [-0.25, 0.0, 0.25]:
			var top: float = game._floor_under(x + off)
			worth += 1.0 if game._steady(x + off, top) else 0.0
		if worth > best:
			best = worth
			_goal = x


func pose(game: Node) -> void:
	for frame in 60 * 60:
		step(game)
		if frame > 60 * 16 and game.state == Game.STOP and absf(game.angle) > 0.35 and game.placed.size() == 2:
			break
	game.refresh()


func run(t: RefCounted) -> void:
	for number in 4:
		var game: Node = t.play("swing_load", number, 50.0)
		t.check(game.trucks >= 3, "careful hands fill trucks, %d in run %d" % [game.trucks, number])
		game.free()

	var game: Node = t.open("swing_load", 3)
	# The dotted path is where it really lands.
	var worst := 0.0
	for i in 40:
		game.restart()
		game.half = 40.0
		for frame in 60 + i * 5:
			game.advance(t.DT)
		game.tap()
		for frame in 12 + i * 3:
			game.advance(t.DT)
		var place: float = game.fall_to(Game.BED).y
		game.tap()
		while game.state == Game.FALL:
			game.advance(t.DT)
		worst = maxf(worst, absf(game.placed[0].x + game.truck - place))
	t.check(worst < 0.1, "crates land where the path says, %.3f off" % worst)

	game.restart()
	for i in 3:
		game.state = Game.FALL
		game.load_at = Vector2(-6.0, 2.0)
		game.load_speed = Vector2.ZERO
		for frame in 60:
			if game.state != Game.FALL:
				break
			game.advance(t.DT)
	t.check(game.lives == 0 and game.hud.is_open(), "three misses end the run")
	game.free()

	game = t.open("swing_load", 4)
	game.placed = PackedVector2Array([Vector2(-0.6, 1.5), Vector2(0.6, 1.5)])
	t.check(game._floor_under(0.0) == 2.0 and game._steady(0.0, 2.0), "two crates carry a third between them")
	t.check(not game._steady(1.4, 2.0) and not game._steady(game.half + 0.2, Game.BED), "a crate past the edge tips off")
	game.free()
