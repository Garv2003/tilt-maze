extends RefCounted

const FaceOff := preload("res://games/face_off/face_off.gd")

## Set by tests/ages.gd to play with human limits; null plays well.
var person: RefCounted
var _wrong := Vector2.ZERO
var _bold := true
var _next := 0.0
var _noise := RandomNumberGenerator.new()


func step(game: Node) -> void:
	var fast := 900.0
	if person:
		_next -= 1.0 / 60
		if _next <= 0.0:
			_next = 0.8
			_wrong = Vector2(_noise.randfn(), 0) * (160.0 if person.slips() else person.limits.shake * 200.0)
			_bold = _noise.randf() < 0.8
		var way: Vector2 = game.reach(0, game.puck, game.vel, _wrong, _bold, fast) / fast
		game.advance(1.0 / 60, person.steer(way * minf(1.0, person.pace() / 2.6)) * fast / 60.0)
	else:
		game.advance(1.0 / 60, game.reach(0, game.puck, game.vel, _wrong, true, fast) / 60.0)


func run(t: RefCounted) -> void:
	var won := 0
	var longest := 0
	for number in 8:
		var game: Node = t.open("face_off", number)
		game.duel.rival = 1
		var bot: RefCounted = get_script().new()
		var frame := 0
		while not game.over and frame < 60 * 240:
			frame += 1
			bot.step(game)
			if not Rect2(Vector2.ZERO, FaceOff.FIELD).grow(80.0).has_point(game.puck):
				t.check(false, "the puck left the table at %s" % game.puck)
				break
		longest = maxi(longest, frame)
		won += int(game.duel.points[0] == 5)
		game.free()
	t.check(won >= 7, "a good player beats the first rival, %d of 8" % won)
	print("  face_off: longest match %d s" % (longest / 60))
	t.check(longest < 60 * 180, "matches end")

	# Two mallets thrown about at random never trap the puck or push it out.
	var game: Node = t.open("face_off", 5)
	game.duel.two = true
	game.duel.goal = 999
	game.restart()
	var still := 0
	var worst := 0
	var moves := [Vector2.ZERO, Vector2.ZERO]
	for frame in 60 * 120:
		if frame % 13 == 0:
			for side in 2:
				moves[side] = Vector2(_noise.randf_range(-40, 40), _noise.randf_range(-40, 40))
				if _noise.randf() < 0.5:
					moves[side] = (game.puck - game.hands[side]).limit_length(40.0)
		game.advance(t.DT, moves[0], moves[1])
		still = still + 1 if game.vel.length() < 1.0 and game.rest <= 0.0 else 0
		worst = maxi(worst, still)
		if not Rect2(Vector2.ZERO, FaceOff.FIELD).grow(80.0).has_point(game.puck):
			t.check(false, "the puck stays on the table")
			break
		if game.hands[0].y < FaceOff.FIELD.y / 2.0 or game.hands[1].y > FaceOff.FIELD.y / 2.0:
			t.check(false, "mallets stay in their halves")
			break
	t.check(worst < 60 * 7, "the puck never sticks, %d frames" % worst)
	game.restart()
	game._goal(0)
	game._goal(0)
	t.check(game.goal_width(0) == FaceOff.GOAL - FaceOff.NARROWER * 2.0 and game.goal_width(1) == FaceOff.GOAL, "a goal let in narrows your own goal")
	game.duel.two = false
	game.duel.goal = 5
	game.duel.rival = 6
	game.restart()
	for frame in 60 * 200:
		game.advance(t.DT, Vector2.ZERO)
	t.check(game.over and game.duel.points[1] == 5, "standing still loses, %s" % [game.duel.points])
	game.free()
