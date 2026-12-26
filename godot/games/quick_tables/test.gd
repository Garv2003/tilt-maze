extends RefCounted

const Game := preload("res://games/quick_tables/quick_tables.gd")
const Save := preload("res://shared/save.gd")

## People of an age: how well they judge and seconds for a move.
const AGES := {"10": [0.12, 3.0], "24": [0.6, 2.4], "50": [0.4, 3.2], "random": [-1.0, 2.0]}

var how := "24"
var many := 1
var hurry := false
var _rng := RandomNumberGenerator.new()
var _wait := 0
var _plan: Array = []


func step(game: Node) -> void:
	if many == 2 and not game.duel.two:
		game.duel.two = true
		game.restart()
	if game.phase == Game.MOVE or game.phase == Game.READY and game.is_person(game.turn):
		_wait += 1
		if _wait >= (4 if hurry else 40):
			_wait = 0
			_play(game)
	game.advance(0.1 if hurry else 1.0 / 60)


func _play(game: Node) -> void:
	if game.phase == Game.READY:
		_plan = []
		game.table.pick("roll")
		return
	if game.chosen >= 0 and not _plan.is_empty():
		game.table.pick(Game.key_of(game.turn, _plan[1]))
		_plan = []
		return
	if AGES[how][0] < 0.0:
		var list: Array = Game.moves(game.men, game.turn, game.left)
		_plan = list[_rng.randi_range(0, list.size() - 1)]
	else:
		_plan = game.think(game.men, game.turn, game.left, AGES[how][0])[0]
	if game.chosen != _plan[0]:
		game.table.pick(Game.key_of(game.turn, _plan[0]))
	if hurry:
		game.table.pick(Game.key_of(game.turn, _plan[1]))
		_plan = []


static func places(list: Dictionary) -> PackedInt32Array:
	var found := PackedInt32Array()
	found.resize(Game.START + 1)
	for place: int in list:
		found[place] = list[place]
	return found


func pose(game: Node) -> void:
	game.duel.hide_switch()
	game.men = [places({12: 1, 8: 2, 6: 2, 4: 2}), places({12: 2, 10: 1, 6: 3, 13: 1})]
	game.turn = 0
	game.turns = 9
	game.dice.assign([5, 4])
	game.left.assign([5, 4])
	game._thrown = true
	game.chosen = 8
	game.hud.show_hint("")
	game._offer_moves()


func whole(t: RefCounted, number: int, mode := "24/1") -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	var game: Node = t.open("quick_tables", number * 7919)
	how = mode.get_slice("/", 0)
	if mode.get_slice("/", 1) == "two":
		many = 2
		game.duel.two = true
	else:
		game.duel.rival = int(mode.get_slice("/", 1))
	game.starter = number % 2
	game.restart()
	_rng.seed = number
	hurry = true
	var time := 0.0
	while time < 1500.0 and not game.hud.is_open():
		if game.phase == Game.MOVE and _wait == 0:
			time += AGES[how][1]
		step(game)
		time += 0.1
	var found := {"ended": game.hud.is_open(), "seconds": time, "won": game.men[0][0] == Game.PIECES, "more": float(game.turns), "saved": Save.best("quick_tables")}
	game.free()
	return found


func run(t: RefCounted) -> void:
	var won := {}
	for mode: String in ["24/1", "random/10"]:
		won[mode] = 0
		for number in 10:
			var result := whole(t, number + 1, mode)
			t.check(result.ended, "a match ends")
			won[mode] += int(result.won)
	t.check(won["24/1"] >= 4 and won["random/10"] <= 4, "good moves win, random ones do not, %s" % won)
	many = 1
	t.check(whole(t, 4, "24/two").ended, "two people play to the end")
	many = 1
	_check_rules(t)
	_check_touch(t)


func _check_rules(t: RefCounted) -> void:
	var both := [places({12: 2, 8: 1, 6: 4}), places({12: 2, 8: 2, 6: 3})]
	t.check(Game.reach(both, 0, 12, 5) == -1, "two of the others close a point")  # 7 is their 6
	t.check(Game.reach(both, 0, 12, 4) == 8 and Game.reach(both, 0, 6, 6) == -1, "free points are open, and nobody leaves before all are home")
	both = [places({13: 1, 6: 6}), places({12: 1, 3: 6})]
	t.check(Game.reach(both, 0, 6, 1) == -1 and Game.reach(both, 0, 13, 2) == 11, "the start comes first")
	t.check(Game.reach(both, 0, 13, 3) == -1, "and may be blocked")
	both = [places({12: 1, 5: 6}), places({6: 1, 3: 6})]
	t.check(Game.shift(both, 0, 12, 7) and both[1][13] == 1 and both[1][6] == 0, "a single piece goes back to the start")
	both = [places({5: 3, 2: 4}), places({3: 7})]
	t.check(Game.reach(both, 0, 5, 6) == 0 and Game.reach(both, 0, 2, 3) == -1 and Game.reach(both, 0, 2, 2) == 0, "off exactly, or with more only from the back")
	both = [places({7: 1, 2: 6}), places({3: 7})]
	t.check(Game.reach(both, 0, 2, 2) == -1 and Game.reach(both, 0, 2, 4) == -1, "not while one is outside")
	# Both sides start alike.
	var game: Node = t.open("quick_tables", 3)
	t.check(game.men[0] == game.men[1] and Array(game.men[0]).reduce(func(a: int, b: int) -> int: return a + b) == Game.PIECES, "both begin with seven in the same places")
	for point in range(1, 13):
		t.check(game.men[0][point] == 0 or game.men[1][Game.START - point] == 0, "nobody shares a point")
	# Every move offered in a hundred random turns keeps seven pieces a side.
	var fine := true
	var slowest := 0
	for number in 100:
		var side := number % 2
		var throw: int = game.rng.randi_range(1, 6)
		var numbers := [throw, throw, throw, throw] if number % 5 == 0 else [throw, game.rng.randi_range(1, 6)]
		var began := Time.get_ticks_usec()
		var plan: Array = game.think(game.men, side, numbers, 0.5)
		slowest = maxi(slowest, Time.get_ticks_usec() - began)
		for move: Array in plan:
			fine = fine and Game.reach(game.men, side, move[0], move[2]) == move[1]
			Game.shift(game.men, side, move[0], move[1])
		for one in 2:
			fine = fine and Array(game.men[one]).reduce(func(a: int, b: int) -> int: return a + b) == Game.PIECES
		for point in range(1, 13):
			fine = fine and (game.men[0][point] == 0 or game.men[1][Game.START - point] == 0)
		if game.men[side][0] == Game.PIECES:
			game.men = [Game._fresh(), Game._fresh()]
	t.check(fine, "the computer keeps the rules")
	if OS.get_cmdline_user_args().has("quick_tables"):
		print("quick_tables: longest thought %.1f ms" % (slowest / 1000.0))
	game.free()


func _check_touch(t: RefCounted) -> void:
	var game: Node = t.open("quick_tables", 8)
	game._begin_turn(0)
	game.table.advance(1.0)
	var tap := func(what: String) -> void:
		var event := InputEventScreenTouch.new()
		event.pressed = true
		event.position = game.table.rect_of(what).get_center()
		game.table._unhandled_input(event)
	for what: String in game.table.buttons:
		var box: Rect2 = game.table.rect_of(what)
		t.check(box.size.x >= 80.0 and box.size.y >= 96.0 and game.hud.area().grow(1).encloses(box), "%s is big enough, %s" % [what, box])
	tap.call("roll")
	game.dice.assign([4, 2])
	game.left.assign([4, 2])
	game._offer_moves()
	tap.call(".p12")
	t.check(game.chosen == 12 and ".p8" in game.table.open and ".p10" in game.table.open, "a tap shows where a piece can go")
	tap.call(".p8")
	t.check(game.men[0][8] == 3 and game.left == [2], "and a second one moves it")
	for frame in 60:
		game.advance(t.DT)
	tap.call("undo")
	t.check(game.men[0][8] == 2 and game.left == [4, 2], "undo takes it back")
	var press := func(action: String) -> void:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = true
		game.table._unhandled_input(event)
	press.call("ui_accept")
	press.call("ui_accept")
	t.check(game.chosen >= 0, "keys pick a piece")
	press.call("ui_accept")
	t.check(game.phase in [Game.SLIDE, Game.MOVE], "and move on")
	game.free()
