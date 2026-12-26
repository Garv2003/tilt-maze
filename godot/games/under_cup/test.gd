extends RefCounted

const Game := preload("res://games/under_cup/under_cup.gd")
const Save := preload("res://shared/save.gd")

## People of an age: how well they judge, how readily they doubt, seconds a turn.
const AGES := {"10": [0.15, 0.9, 6.0], "24": [0.75, 0.7, 5.0], "50": [0.55, 0.6, 7.0], "timid": [0.0, 0.0, 4.0], "doubter": [0.0, 9.0, 3.0]}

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
	elif game.table.cover.covering:
		game.table.cover.hold(true)
	elif game.phase == Game.PICK:
		_wait += 1
		if _wait >= (4 if hurry else 50):
			_wait = 0
			_play(game)
	game.advance(0.1 if hurry else 1.0 / 60)


func _play(game: Node) -> void:
	if how == "doubter" and game.many > 0:
		game.table.pick("no")
		return
	var plan: Array = game.think(game.hands[game.turn], game.total(), game.many, game.face, game._faces_said(game.turn), AGES[how][0], AGES[how][1])
	if plan.is_empty():
		game.table.pick("no")
		return
	game.table.pick(".f%d" % plan[1])
	while game.pick_many < plan[0]:
		game.table.pick("+")
	game.table.pick("say")


func pose(game: Node) -> void:
	game.people.people = 1
	game.people.start()
	game.hands = [[2, 5, 5, 6], [1, 2, 3], [4, 4, 5, 6], [3, 5, 6]]
	game.phase = Game.SAID
	game.turn = 2
	game.claim(3, 5)
	game.turn = 3
	game.claim(4, 5)
	game._next_turn(0)
	game._on_pick("+")


func whole(t: RefCounted, number: int, mode := "24/0") -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	var rest := mode.get_slice("/", 1)
	many = int(rest.trim_prefix("x")) if rest.begins_with("x") else 1
	if not rest.begins_with("x"):
		Save.submit("under_cup", int(rest))
	var game: Node = t.open("under_cup", number * 7919)
	how = mode.get_slice("/", 0)
	_rng.seed = number
	hurry = true
	var time := 0.0
	while time < 1800.0 and not game.hud.is_open():
		if game.phase == Game.PICK and _wait == 0 and not game.table.cover.covering:
			time += AGES[how][2]
		if game.table.cover.covering and game.table.cover._hold == 0.0:
			time += 2.0  # handing it over
		step(game)
		time += 0.1
	var sizes: Array = game.hands.map(func(dice: Array) -> int: return dice.size())
	var found := {"ended": game.hud.is_open(), "seconds": time, "won": sizes[0] == sizes.max(), "more": float(sizes[0] == sizes.max() and sizes.count(sizes.max()) == 1),
		"alone": sizes[0] == sizes.max() and sizes.count(sizes.max()) == 1, "saved": Save.best("under_cup")}
	game.free()
	return found


func run(t: RefCounted) -> void:
	var won := {}
	for mode: String in ["24/0", "doubter/0", "timid/0"]:
		won[mode] = 0
		for number in 10:
			var result := whole(t, number + 1, mode)
			t.check(result.ended, "a match ends")
			t.check(result.saved == int(result.won), "a win is counted once")
			won[mode] += int(result.won)
	t.check(won["24/0"] >= 4 and won["24/0"] > maxi(won["doubter/0"], won["timid/0"]), "judgement beats always and never doubting, %s" % won)
	_check_rules(t)
	_check_secrets(t)
	_check_touch(t)


func _check_rules(t: RefCounted) -> void:
	t.check(Game.least(5, 3, 4) == 3 and Game.least(4, 3, 4) == 4 and Game.least(2, 3, 4) == 4 and Game.least(1, 0, 0) == 1, "more dice, or as many of a higher number")
	t.check(is_equal_approx(Game.chance(1, 1, 1.0 / 6.0), 1.0 / 6.0) and is_equal_approx(Game.chance(2, 2, 0.5), 0.25) and Game.chance(0, 3, 0.2) == 1.0, "chances")
	t.check(Game.chance(4, 3, 1.0 / 6.0) < 0.0001, "never more dice than there are")
	var game: Node = t.open("under_cup", 3)
	game.people.people = 1
	game.people.start()
	for right in [true, false]:
		game.hands = [[2, 2], [3, 3], [2, 6], [1, 5]]
		game.many = 0
		game.face = 0
		game.turn = 0
		game.claim(3 if right else 4, 2)
		game.claim(3, 1)
		t.check(game.face == 2, "a lower claim is refused")
		game.turn = 1
		game.doubt()
		t.check(game.on_show().size() == 4, "all cups go up")
		for frame in 60 * 6:
			if game.phase == Game.VERDICT:
				break
			game.advance(t.DT)
		t.check(game.counted == 3 and game.loser == (1 if right else 0) and game.hands[game.loser].size() == 1, "whoever was wrong loses a die, %s" % right)
	# At the very top only "No way" is left.
	game.hands = [[6], [6], [6], [6]]
	game.many = 4
	game.face = 6
	game.claimer = 3
	game._next_turn(0)
	t.check(game.table.open == ["no"], "nothing is higher than all sixes, %s" % [game.table.open])
	game.free()


func _check_secrets(t: RefCounted) -> void:
	var game: Node = t.open("under_cup", 9)
	game.people.people = 1
	game.people.start()
	var same := true
	for number in 20:
		var plans := []
		for swap in 2:
			game.hands = [[1, 1, 1], [2, 3, 5], [4, 4, 4], [6, 6, 6]] if swap else [[5, 5, 5], [2, 3, 5], [5, 5, 5], [5, 5, 5]]
			game.rng.seed = number
			plans.append(game.think(game.hands[1], game.total(), 3, 4, [4], 0.9, 0.7))
		same = same and plans[0] == plans[1]
	t.check(same, "computers do not look under other cups")
	game.free()
	for count in [2, 6]:
		game = t.open("under_cup", 11 + count)
		many = count
		how = "24"
		hurry = true
		var leaks := 0
		var covers := 0
		var looks := {}
		for frame in 10 * 400:
			if game.hud.is_open():
				break
			step(game)
			var shown: Array = game.on_show()
			covers += int(game.table.cover.covering)
			if game.table.cover.covering:
				leaks += int(not shown.is_empty() or game.table.visible or game.table.view != -1)
			elif game.phase == Game.PICK:
				looks[game.turn] = true
				leaks += int(shown != [game.turn])
			elif game.phase not in [Game.LOBBY, Game.REVEAL, Game.VERDICT]:
				# In between, the last person may still hold the device; nobody else's dice show.
				leaks += int(shown.size() > 1 or shown.any(func(seat: int) -> bool: return seat >= count))
		t.check(leaks == 0 and covers > 30 and looks.size() == count, "%d people: dice only for their owner, %d leaks, %d covered frames, %s" % [count, leaks, covers, looks.keys()])
		t.check(game.hud.is_open(), "%d people finish" % count)
		game.free()


func _check_touch(t: RefCounted) -> void:
	var game: Node = t.open("under_cup", 6)
	game.people.people = 6
	game.people.start()
	game.many = 2
	game.face = 3
	game.claimer = 5
	game._next_turn(0)
	game.table.cover.advance(0.5)
	game.table.cover.hold(true)
	game.table.cover.advance(1.0)
	game.table.advance(1.0)
	t.check(game.phase == Game.PICK and game.table.view == 0, "held open")
	var tap := func(what: String) -> void:
		var event := InputEventScreenTouch.new()
		event.pressed = true
		event.position = game.table.rect_of(what).get_center()
		game.table._unhandled_input(event)
	for what: String in game.table.buttons:
		var box: Rect2 = game.table.rect_of(what)
		t.check(minf(box.size.x, box.size.y) >= 96.0 and game.hud.area().grow(1).encloses(box), "%s is big enough, %s" % [what, box])
	t.check(game.pick_many == 2 and game.pick_face == 4, "begins at the smallest claim")
	tap.call(".f1")
	t.check(game.pick_many == 3, "a lower number needs more dice")
	tap.call("-")
	t.check(game.pick_many == 3, "never too few")
	tap.call("+")
	var key := InputEventAction.new()
	key.pressed = true
	key.action = "ui_accept"
	game.table._unhandled_input(key)
	game.table._unhandled_input(key)
	t.check(game.many == 4 and game.face == 1 and game.phase == Game.SAID, "keys say it, %d x %d" % [game.many, game.face])
	game.free()
