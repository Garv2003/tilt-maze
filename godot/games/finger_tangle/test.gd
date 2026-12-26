extends RefCounted

const Game := preload("res://games/finger_tangle/finger_tangle.gd")
const Save := preload("res://shared/save.gd")

var people := 4
var careful := false  # never slips
var _hands: Array = []  # of each seat: where the finger is, and seconds it is gone
var _rng := RandomNumberGenerator.new()


## People follow with a lag, and sometimes a knot of arms pulls them off.
func step(game: Node) -> void:
	if not game.touch:
		game.touch = true
		game.seats.show()
		game.restart()
	if game.seats.waiting:
		for seat in 4:
			game.seats.human[seat] = seat < people
		game.seats.start()
	if _hands.size() != 4:
		_hands = [[Vector2.ZERO, 0.0], [Vector2.ZERO, 0.0], [Vector2.ZERO, 0.0], [Vector2.ZERO, 0.0]]
	for seat in 4:
		if not game.on[seat]:
			game._spots.erase(seat)
			continue
		var hand: Array = _hands[seat]
		if game.phase == Game.GATHER:
			hand[0] = game.at[seat]
			hand[1] = 0.0
		elif game.phase == Game.PLAY:
			hand[0] = hand[0].lerp(game.at[seat], 0.12)
			hand[1] = maxf(0.0, hand[1] - 1.0 / 60)
			# The more arms cross, the harder it gets.
			if not careful and _rng.randf() < 0.00012 * (1 + _knots(game, seat) * 5) * (1.0 + game.clock * 0.05):
				hand[1] = _rng.randf_range(0.3, 1.5)
		if hand[1] > 0.0:
			game._spots.erase(seat)
		else:
			game._spots[seat] = hand[0]
	game.advance(1.0 / 60)


## Arms are lines from the corners to the shapes.
func _knots(game: Node, seat: int) -> int:
	var many := 0
	for other in 4:
		if other != seat and game.on[other]:
			many += int(Geometry2D.segment_intersects_segment(game.seats.corner(seat), game.at[seat], game.seats.corner(other), game.at[other]) != null)
	return many


func pose(game: Node) -> void:
	careful = true
	for i in 60 * 14:
		step(game)
	game.lost[2] = 0.3
	game.finger[2] = -1


func whole(t: RefCounted, number: int, mode := "4") -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	var game: Node = t.open("finger_tangle", number * 7919)
	people = int(mode)
	_hands = []
	_rng.seed = number
	var time := 0.0
	var knots := 0.0
	var frames := 0
	while time < 400.0 and not game.hud.is_open():
		step(game)
		time += 1.0 / 60
		if game.phase == Game.PLAY:
			frames += 1
			for seat in 4:
				knots += _knots(game, seat) / 2.0 if game.on[seat] else 0.0
	var found := {"ended": game.hud.is_open(), "seconds": time, "share": [knots / maxi(frames, 1), frames / 180.0, 0.0, 0.0]}
	game.free()
	return found


func run(t: RefCounted) -> void:
	for many in [2, 4]:
		t.check(whole(t, many, str(many)).ended, "a match of %d ends" % many)

	var game: Node = t.open("finger_tangle", 3)
	game.touch = true
	game.restart()
	game.seats.start()
	t.check(game.seats.waiting and game.phase == Game.LOBBY, "one person alone stays in the lobby")
	game.seats.human.fill(true)
	game.seats.start()
	# Fingers that never let go: shapes stay apart, on the field and slow.
	var nearest := INF
	var fastest := 0.0
	var crossed := 0
	for frame in 60 * 58:
		var before: Array = game.at.duplicate()
		for seat in 4:
			game._spots[seat] = game.at[seat]
		game.advance(t.DT)
		for seat in 4:
			fastest = maxf(fastest, before[seat].distance_to(game.at[seat]) * 60.0)
			for other in seat:
				nearest = minf(nearest, game.at[seat].distance_to(game.at[other]))
		crossed += int(_knots(game, 0) > 0)
	t.check(game.on.count(true) == 4, "holding on is enough")
	t.check(nearest >= 130.0, "shapes stay apart, %.0f" % nearest)
	t.check(fastest <= Game.FAST + 1.0, "and gentle, %.0f" % fastest)
	t.check(crossed > 400, "arms cross, %d frames" % crossed)
	game.notification(Node.NOTIFICATION_PAUSED)
	t.check(game.phase == Game.GATHER and game.on.count(true) == 4, "a pause puts nobody out")
	for frame in 90:
		for seat in 4:
			game._spots[seat] = game.at[seat]
		game.advance(t.DT)
	t.check(game.phase == Game.PLAY and game.clock > 50.0, "and it goes on where it was")
	game._spots.erase(2)
	for frame in 30:
		game.advance(t.DT)
	t.check(game.on[2], "a short slip is forgiven")
	for frame in 30:
		game.advance(t.DT)
	t.check(not game.on[2], "a long one is not")
	game.free()
