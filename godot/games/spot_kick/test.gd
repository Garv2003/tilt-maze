extends RefCounted

const Game := preload("res://games/spot_kick/spot_kick.gd")
const Save := preload("res://shared/save.gd")

## Set by tests/ages.gd to play with human limits; null plays well.
var person: RefCounted
var asleep := false
var _noise := RandomNumberGenerator.new()
var _kick := -1
var _goal := Vector2.ZERO
var _fake := false
var _when := 0.0
var _slip := false


func step(game: Node) -> void:
	if not asleep and game.phase != Game.Phase.OVER:
		_play(game)
	game.advance(1.0 / 60)


func _play(game: Node) -> void:
	var number: int = game.kicks[0] + game.kicks[1]
	var shake: float = person.limits.shake if person else 0.05
	if number != _kick and game.phase == Game.Phase.READY:
		_kick = number
		_goal = Vector2((1.0 if _noise.randf() < 0.5 else -1.0) * (0.68 + _noise.randfn() * shake * 0.5), clampf(0.4 + _noise.randfn() * 0.25, 0.0, 0.8))
		_fake = _noise.randf() < (0.15 if person else 0.3)
		_when = 0.12 + _noise.randfn() * (person.limits.timing if person else 0.02)
		_slip = person != null and person.slips()
	var left: float = game.until_kick()
	if game.kicker == 0:
		if left < 1.2:
			game.set_aim(_goal * Vector2(-1.0 if _fake and left > 0.32 else 1.0, 1.0))
	elif left <= _when and game.dived < 0.0:
		# Late eyes see the lean of a moment ago; here that means acting later.
		var way := 0.0 if absf(game.lean) < 0.15 else signf(game.lean)
		if _slip:
			way = -way
		game.set_dive(Vector2(way, clampf(0.4 + _noise.randfn() * 0.25, 0.0, 1.0)))


func pose(game: Node) -> void:
	game.duel.hide_switch()
	game.duel.points.assign([3, 2])
	game.hud.score("3 - 2")
	game.kicks.assign([3, 3])
	game._new_kick(0)
	game.set_aim(Vector2(0.75, 0.6))
	game.lean = 0.75
	game._kick()
	game.target = Vector2(2.3, 1.75)
	game.clock = 0.4
	game.dive = Vector2(-2.3, 1.5)
	game.dived = 0.4


## mode "10/1": an age (0 for the plain bot) against a rival.
func whole(t: RefCounted, number: int, mode := "0/1") -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	var game: Node = t.open("spot_kick", number * 7919)
	game.duel.rival = int(mode.get_slice("/", 1))
	game.restart()
	var bot: RefCounted = get_script().new()
	bot._noise.seed = number
	bot.asleep = asleep
	if not mode.begins_with("0"):
		bot.person = load("res://tests/person.gd").new(mode.get_slice("/", 0), number)
	var time := 0.0
	while game.phase != Game.Phase.OVER and time < 300.0:
		bot.step(game)
		time += 1.0 / 60
	var points: Array = game.duel.points
	var result := {"ended": game.phase == Game.Phase.OVER, "seconds": time, "won": points[0] > points[1],
		"share": [float(points[0] > points[1]), float(points[0]) / game.kicks[0], float(points[1]) / game.kicks[1], float(game.kicks[0])]}
	game.free()
	return result


func run(t: RefCounted) -> void:
	_check_rules(t)
	var won := 0
	for number in 16:
		var result := whole(t, number + 1, "10/1")
		t.check(result.ended, "a match ends")
		won += int(result.won)
	t.check(won >= 8, "a child beats the first rival, %d of 16" % won)
	asleep = true
	won = 0
	for number in 6:
		won += int(whole(t, number + 1, "0/6").won)
	t.check(won <= 1, "doing nothing loses")


func _shoot(t: RefCounted, game: Node, to: Vector2, dive: Vector2, when: float) -> String:
	game._new_kick(0)
	var seen := ""
	while game.phase != Game.Phase.REST:
		if game.until_kick() < 1.0:
			game.set_aim(to)
		if dive != Vector2.ZERO and game.until_kick() <= when:
			game.set_dive(dive)
		game.advance(t.DT)
	seen = game.result
	return seen


func _check_rules(t: RefCounted) -> void:
	var game: Node = t.open("spot_kick", 1)
	game.duel.two = true
	game.restart()
	var tally := {}
	for plan in [["wrong way", Vector2(0.7, 0.4), Vector2(-1, 0.4), 0.1], ["right way", Vector2(0.7, 0.4), Vector2(1, 0.4), 0.1],
			["too late", Vector2(0.75, 0.4), Vector2(1, 0.4), -0.42], ["no dive", Vector2(0, 0.4), Vector2.ZERO, 0.0],
			["edge", Vector2(0.97, 0.4), Vector2(-1, 0.4), 0.1]]:
		tally[plan[0]] = {"goal": 0, "saved": 0, "missed": 0}
		for i in 12:
			tally[plan[0]][_shoot(t, game, plan[1], plan[2], plan[3])] += 1
	t.check(tally["wrong way"].goal >= 11, "diving the wrong way lets it in %s" % tally["wrong way"])
	t.check(tally["right way"].saved >= 10, "diving the right way saves %s" % tally["right way"])
	t.check(tally["too late"].goal >= 9, "diving too late does not %s" % tally["too late"])
	t.check(tally["no dive"].saved >= 11, "standing still stops the middle %s" % tally["no dive"])
	t.check(tally.edge.missed >= 5, "the very corner often misses %s" % tally.edge)

	# A late change of mind sends shots farther from where they were aimed.
	var spread := [0.0, 0.0]
	for late in 2:
		for i in 30:
			game._new_kick(0)
			while game.phase != Game.Phase.FLY:
				game.set_aim(Vector2(-0.6 if late == 1 and game.until_kick() > 0.1 else 0.6, 0.4))
				game.advance(t.DT)
			spread[late] += absf(game.target.x - 0.6 * Game.WIDEST) / 30.0
	t.check(spread[1] > spread[0] * 2.0, "a late change is wilder, %s" % [spread])

	for case in [[[3, 0], [3, 3], true], [[3, 1], [3, 3], false], [[3, 1], [4, 3], false], [[4, 1], [4, 3], true], [[3, 3], [5, 5], false],
			[[4, 3], [6, 5], false], [[4, 3], [6, 6], true]]:
		game.duel.points.assign(case[0])
		game.kicks.assign(case[1])
		t.check(game.decided() == case[2], "%s after %s kicks" % [case[0], case[1]])
	game.free()
