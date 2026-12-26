extends RefCounted

const Game := preload("res://games/nine_lids/nine_lids.gd")
const Save := preload("res://shared/save.gd")

## Seconds a person needs to look and add up, and how often they plan.
const AGES := {"10": [4.0, 0.35], "24": [2.2, 0.9], "50": [3.0, 0.75], "small": [2.0, 0.0]}

var how := "24"
var many := 1
var hurry := false
var _rng := RandomNumberGenerator.new()
var _wait := 0


func step(game: Node) -> void:
	if game.phase == Game.LOBBY:
		if not game.hud.is_open():
			game.people.people = many
			game.people.start()
	elif game.phase in [Game.READY, Game.PICK]:
		_wait += 1
		if _wait >= (4 if hurry else 40):
			_wait = 0
			_play(game)
	game.advance(0.1 if hurry else 1.0 / 60)


func _play(game: Node) -> void:
	if game.phase == Game.READY:
		game.table.pick("one" if "one" in game.table.open and game.sum(game.open_lids()) <= 6 else "two")
	elif game.sum(game.picked) == game.total():
		game.table.pick("go")
	else:
		var plan := choose(game)
		for lid: int in plan:
			if lid not in game.picked:
				game.table.pick(".lid%d" % lid)
				return


## Planners shut few, large lids; "small" shuts as many small ones as it can.
func choose(game: Node) -> Array:
	var ways: Array = Game.ways(game.open_lids(), game.total())
	ways = ways.filter(func(way: Array) -> bool: return game.picked.all(func(lid: int) -> bool: return lid in way))
	var best: Array = ways[_rng.randi_range(0, ways.size() - 1)]
	if how == "small":
		for way: Array in ways:
			if way.size() > best.size():
				best = way
	elif _rng.randf() < AGES[how][1]:
		for way: Array in ways:
			if way.size() < best.size() or way.size() == best.size() and way.max() > best.max():
				best = way
	return best


func pose(game: Node) -> void:
	game.people.people = 1
	game.people.start()
	for lid in [3, 7, 5]:
		game.shut[lid - 1] = true
		game._falls[lid - 1] = 1.0
	game.points[0] = 41
	game.dice.assign([6, 4])
	game._rolled = true
	game._landed()
	game.tap_lid(2)
	game.tap_lid(8)


func whole(t: RefCounted, number: int, mode := "24/x1") -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	many = int(mode.get_slice("/x", 1))
	var game: Node = t.open("nine_lids", number * 7919)
	how = mode.get_slice("/", 0)
	_rng.seed = number
	hurry = true
	var time := 0.0
	while time < 1500.0 and not game.hud.is_open():
		if game.phase == Game.PICK and _wait == 0 and game.picked.is_empty():
			time += AGES[how][0]
		step(game)
		time += 0.1
	var found := {"ended": game.hud.is_open(), "seconds": time, "won": game.points[0] == game.points.max(),
		"more": float(game.points[0]), "saved": Save.best("nine_lids")}
	game.free()
	return found


func run(t: RefCounted) -> void:
	var sums := {"24/x1": 0.0, "small/x1": 0.0}
	for mode: String in sums:
		for number in 12:
			var result := whole(t, number + 1, mode)
			t.check(result.ended and result.saved == int(result.more), "a game alone ends and is kept")
			sums[mode] += result.more / 12.0
	t.check(sums["24/x1"] > sums["small/x1"] * 1.12, "planning pays, %s" % sums)
	var three := whole(t, 5, "24/x3")
	t.check(three.ended and three.saved == 0, "three people play to the end")
	_check_rules(t)
	_check_touch(t)


func _start(t: RefCounted, seed: int) -> Node:
	var game: Node = t.open("nine_lids", seed)
	game.people.people = 1
	game.people.start()
	game.table.advance(1.0)
	return game


func _check_rules(t: RefCounted) -> void:
	t.check(Game.ways(range(1, 10), 12).size() == 12 and Game.ways([2, 4, 9], 5).is_empty(), "every way to make a number, got %d" % Game.ways(range(1, 10), 12).size())
	t.check(Game.ways([1, 2, 3], 6) == [[1, 2, 3]] and Game.ways([3, 3], 0) == [[]], "a lid counts once")
	var game := _start(t, 2)
	game.dice.assign([4, 5])
	game._landed()
	game.tap_lid(8)
	t.check(game.fits(1) and not game.fits(2) and not "go" in game.table.open, "only lids that can still add up")
	game.tap_lid(2)
	t.check(game.picked == [8], "others are refused")
	game.close()
	t.check(not game.shut[7], "half a sum shuts nothing")
	game.tap_lid(8)
	game.tap_lid(9)
	game.table.pick("go")
	t.check(game.shut[8] and game.shut.count(true) == 1, "the sum shuts")
	# Only 1 and 2 left and a five thrown: over, with 42 points.
	game.shut.assign([false, false, true, true, true, true, true, true, true])
	t.check(game.may_roll_one(), "one die is allowed now")
	game.dice.assign([5, 0])
	game._landed()
	t.check(game.phase == Game.STUCK and game.points[0] == 42, "each shut lid gives its number")
	game.points[0] = 0
	game.shut.assign([true, true, true, true, true, true, true, true, false])
	game.phase = Game.PICK
	game.dice.assign([4, 5])
	game.picked.assign([9])
	game.close()
	for frame in 40:
		game.advance(t.DT)
	t.check(game.points[0] == Game.ALL + Game.BONUS, "all nine give the extra, got %d" % game.points[0])
	game.shut.assign([true, true, true, true, true, true, false, true, true])
	t.check(not game.may_roll_one(), "with the 7 open both dice are needed")
	game.free()


func _check_touch(t: RefCounted) -> void:
	var game := _start(t, 4)
	var tap := func(at: Vector2) -> void:
		var event := InputEventScreenTouch.new()
		event.pressed = true
		event.position = at
		game.table._unhandled_input(event)
	tap.call(game.table.rect_of("two").get_center())
	t.check(game.phase == Game.ROLL, "a tap rolls")
	game.dice.assign([5, 6])
	game._landed()
	for lid in range(1, 10):
		var box: Rect2 = game.lid_box(lid)
		t.check(minf(box.size.x, box.size.y) >= 96.0 and game.hud.area().encloses(box), "lid %d is big enough, %s" % [lid, box])
	tap.call(game.lid_box(5).get_center())
	tap.call(game.lid_box(6).get_center())
	t.check(game.picked == [5, 6], "taps pick lids, %s" % [game.picked])
	tap.call(game.table.rect_of("go").get_center())
	t.check(game.shut[4] and game.shut[5], "and shut them")
	# Keys only: five and one.
	game.dice.assign([1, 1])
	game._landed()
	var press := func(action: String) -> void:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = true
		game.table._unhandled_input(event)
	press.call("ui_accept")
	press.call("ui_accept")
	t.check(game.picked == [2], "keys pick a lid")
	press.call("ui_down")
	press.call("ui_accept")
	t.check(game.shut[1], "and shut it")
	game.free()
