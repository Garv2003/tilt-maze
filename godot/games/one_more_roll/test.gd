extends RefCounted

const Game := preload("res://games/one_more_roll/one_more_roll.gd")
const Dice := preload("res://shared/dice.gd")
const Save := preload("res://shared/save.gd")

## How people of an age might play: where they stop, how much that wavers, and
## seconds for each choice.
const AGES := {"10": [13.0, 8.0, 1.4], "24": [20.0, 3.0, 1.0], "50": [15.0, 4.0, 1.7], "once": [1.0, 0.0, 1.0], "never": [99.0, 0.0, 1.0]}

var how := "24"
var many := 1
var hurry := false
var _rng := RandomNumberGenerator.new()
var _wait := 0
var _stop := -1.0


func step(game: Node) -> void:
	if game.phase == Game.LOBBY:
		if not game.hud.is_open():
			game.people.people = many
			game.people.start()
	elif game.phase == Game.CHOOSE:
		_wait += 1
		if _wait >= (4 if hurry else 45):
			_wait = 0
			game.table.pick("keep" if stops(game) else "roll")
	game.advance(0.1 if hurry else 1.0 / 60)


func stops(game: Node) -> bool:
	if game.heap == 0:
		_stop = _rng.randfn(AGES[how][0], AGES[how][1])
		return false
	var now: int = game.points[game.turn] + game.heap
	if game.closing >= 0:
		return now > game.points.max()
	return game.heap >= _stop or now >= Game.GOAL


func pose(game: Node) -> void:
	game.people.people = 1
	game.people.start()
	game.points.assign([31, 44, 18, 26])
	game._shown.assign([31.0, 44.0, 18.0, 26.0])
	game.turn = 0
	game.rolled.assign([4, 6, 3, 5])
	game.heap = 18
	game.die = 5
	game._choose()


## mode "24/0": who plays, and matches won before. "24/x3" is three people.
func whole(t: RefCounted, number: int, mode := "24/0") -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	var rest := mode.get_slice("/", 1)
	many = int(rest.trim_prefix("x")) if rest.begins_with("x") else 1
	if not rest.begins_with("x"):
		Save.submit("one_more_roll", int(rest))
	var game: Node = t.open("one_more_roll", number * 7919)
	how = mode.get_slice("/", 0)
	_rng.seed = number
	hurry = true
	var time := 0.0
	var choices := 0
	while time < 1500.0 and not game.hud.is_open():
		if game.phase == Game.CHOOSE and _wait == 0:
			time += AGES[how][2] - 0.4
			choices += 1
		step(game)
		time += 0.1
	var won: bool = game.points[0] == game.points.max()
	var found := {"ended": game.hud.is_open(), "seconds": time, "won": won, "points": game.points.duplicate(),
		"saved": Save.best("one_more_roll"), "more": float(choices)}
	game.free()
	return found


func run(t: RefCounted) -> void:
	var won := {}
	for mode: String in ["24/0", "once/16", "never/0"]:
		won[mode] = 0
		for number in 8:
			var result := whole(t, number + 1, mode)
			t.check(result.ended or mode == "never/0", "a match ends")
			t.check(result.saved == int(mode.get_slice("/", 1)) + int(result.won and result.ended), "a win is counted once")
			won[mode] += int(result.won and result.ended)
	t.check(won["24/0"] >= maxi(3, won["once/16"] + 2) and won["never/0"] <= 2, "judgement wins; fear loses to practised rivals and greed to anybody, %s" % won)
	var four := whole(t, 3, "24/x4")
	t.check(four.ended and four.saved == 0, "four people play to the end, and that is no win over the computer")
	_check_rules(t)
	_check_dice(t)
	_check_touch(t)


func _check_rules(t: RefCounted) -> void:
	var game: Node = t.open("one_more_roll", 3)
	game.people.people = 1
	game.people.start()
	game.points.assign([20, 0, 0, 0])
	game._begin_turn(0)
	t.check(game.table.open == ["roll"], "nothing to keep yet")
	game.table.advance(1.0)
	game.heap = 9
	game.die = 1
	game.phase = Game.ROLL
	game._landed()
	t.check(game.heap == 0 and game.points[0] == 20 and game.phase == Game.SHOW, "a one takes the heap but not what was kept")
	game.table.pick("keep")
	t.check(game.points[0] == 20, "and nothing can be kept then")
	# At 60 the other three have one turn each.
	game._begin_turn(0)
	game.heap = 45
	game._choose()
	game.table.advance(1.0)
	game.table.pick("keep")
	t.check(game.points[0] == 65 and game.closing == 0, "somebody is home")
	var seen := {}
	for frame in 60 * 120:
		if game.hud.is_open():
			break
		game.advance(1.0 / 60)
		if game.turn != 0:
			seen[game.turn] = true
	t.check(game.hud.is_open() and seen.size() == 3, "everybody else has a last turn, %s" % [seen])
	game.free()


func _check_dice(t: RefCounted) -> void:
	for value in range(1, 7):
		t.check((Dice.face_up(value) * Dice.LOOKS[value - 1]).is_equal_approx(Vector3.UP), "%d is on top" % value)
		t.check(Dice.LOOKS[value - 1] == -Dice.LOOKS[6 - value], "opposite faces add up to 7")
	var game: Node = t.open("one_more_roll", 5)
	game.people.people = 1
	game.people.start()
	var counts := [0, 0, 0, 0, 0, 0, 0]
	for i in 6000:
		game.roll()
		counts[game.die] += 1
	t.check(counts[0] == 0 and counts.slice(1).min() > 880 and counts.max() < 1120, "all faces come equally often, %s" % [counts])
	game.free()


## Real touches and keys, through the same way in as on a phone.
func _check_touch(t: RefCounted) -> void:
	var game: Node = t.open("one_more_roll", 7)
	game.people.people = 1
	game.people.start()
	game._begin_turn(0)
	var event := InputEventScreenTouch.new()
	event.pressed = true
	event.position = game.table.rect_of("roll").get_center()
	game.table._unhandled_input(event)
	t.check(game.phase == Game.CHOOSE, "a tap right after the turn began is a stray one")
	game.table.advance(0.5)
	event.position = game.table.rect_of("keep").get_center()
	game.table._unhandled_input(event)
	t.check(game.phase == Game.CHOOSE, "keep does nothing without a heap")
	event.position = game.table.rect_of("roll").get_center()
	game.table._unhandled_input(event)
	t.check(game.phase == Game.ROLL, "a tap rolls")
	game.die = 4
	game._landed()
	var key := InputEventAction.new()
	key.action = "ui_accept"
	key.pressed = true
	game.table._unhandled_input(key)
	game.table._unhandled_input(key)
	t.check(game.phase == Game.ROLL, "so does Space, once it shows where it points")
	game.die = 5
	game._landed()
	key.action = "ui_left"
	game.table._unhandled_input(key)
	key.action = "ui_accept"
	game.table._unhandled_input(key)
	t.check(game.points[0] == 9, "arrows reach Keep")
	for what in ["roll", "keep"]:
		var rect: Rect2 = game.table.rect_of(what)
		t.check(rect.size.y >= 96.0 and rect.size.x >= 96.0 and game.hud.area().encloses(rect), "a big button on the screen")
	game.free()
