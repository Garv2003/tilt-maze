extends RefCounted

const Game := preload("res://games/matching_ends/matching_ends.gd")
const Tiles := preload("res://games/matching_ends/tiles.gd")
const Save := preload("res://shared/save.gd")
const Secrets := preload("res://games/clean_table/test.gd")

## People of an age: how well they choose and seconds for a turn.
const AGES := {"10": [0.4, 5.0], "24": [0.85, 4.0], "50": [0.65, 5.5], "light": [0.0, 3.0]}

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
	elif game.phase in [Game.PLAY, Game.WHERE] and not game.table.busy():
		_wait += 1
		if _wait >= (4 if hurry else 50):
			_wait = 0
			_play(game)
	game.advance(0.1 if hurry else 1.0 / 60)


func _play(game: Node) -> void:
	var open: Array = game.table.open
	if open == ["draw"]:
		game.table.pick("draw")
	elif game.drawn >= 0 and game.phase == Game.PLAY:
		game.table.pick(game.drawn)
	elif game.phase == Game.WHERE:
		var plan: Array = game.think([game.chosen] + game.hands[game.turn], game.ends, [], 0.5)
		game.table.pick(".end%d" % (plan[1] if plan[0] == game.chosen else 0))
	elif how == "light":
		var tiles: Array = open.filter(func(what: Variant) -> bool: return what is int)
		tiles.sort_custom(func(a: int, b: int) -> bool: return Tiles.dots(a) < Tiles.dots(b))
		game.table.pick(tiles[0])
	else:
		game.table.pick(game.think(game.hands[game.turn], game.ends, game.lacks[(game.turn + 1) % 4], AGES[how][0])[0])


static func tile(a: int, b: int) -> int:
	for one in 28:
		if Tiles.halves(one) == [mini(a, b), maxi(a, b)]:
			return one
	return -1


func pose(game: Node) -> void:
	game.people.people = 1
	game.people.start()
	game.table.clear()
	game.first = tile(6, 4)
	game.arms = [[[tile(4, 4), 4, 4], [tile(4, 1), 4, 1], [tile(1, 2), 1, 2]], [[tile(6, 6), 6, 6], [tile(6, 3), 6, 3], [tile(3, 5), 3, 5], [tile(5, 0), 5, 0], [tile(0, 0), 0, 0]]]
	game.ends.assign([2, 0])
	game.hands = [[tile(2, 0), tile(2, 5), tile(3, 3), tile(1, 5)], [tile(1, 1), tile(1, 3)], [tile(2, 2), tile(2, 3), tile(2, 4)], [tile(5, 5), tile(5, 6)]]
	game.stock.assign([tile(0, 1), tile(0, 3), tile(0, 4)])
	game._begin_turn(0)
	game._on_pick(tile(2, 0))
	game.table.settle()


func whole(t: RefCounted, number: int, mode := "24/0") -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	var rest := mode.get_slice("/", 1)
	many = int(rest.trim_prefix("x")) if rest.begins_with("x") else 1
	if not rest.begins_with("x"):
		Save.submit("matching_ends", int(rest))
	var game: Node = t.open("matching_ends", number * 7919)
	how = mode.get_slice("/", 0)
	_rng.seed = number
	hurry = true
	var time := 0.0
	var before := -1
	while time < 1800.0 and not game.hud.is_open():
		if game.phase == Game.PLAY and game.turns != before and not game.table.cover.covering:
			before = game.turns
			time += AGES[how][1]
		if game.table.cover.covering and game.table.cover._hold == 0.0:
			time += 2.0
		step(game)
		time += 0.1
	var found := {"ended": game.hud.is_open(), "seconds": time, "won": game.points[0] == game.points.min(), "more": float(game.points[0]), "saved": Save.best("matching_ends")}
	game.free()
	return found


func run(t: RefCounted) -> void:
	var won := {}
	for mode: String in ["24/0", "light/12"]:
		won[mode] = 0
		for number in 8:
			var result := whole(t, number + 1, mode)
			t.check(result.ended, "a match ends")
			t.check(result.saved == int(mode.get_slice("/", 1)) + int(result.won), "a win is counted once")
			won[mode] += int(result.won)
	t.check(won["24/0"] >= 3 and won["light/12"] <= 3, "thinking wins, keeping the heavy tiles does not, %s" % won)
	_check_rules(t)
	_check_path(t)
	_check_secrets(t)
	_check_touch(t)


func _check_rules(t: RefCounted) -> void:
	var seen := {}
	var all := 0
	for one in 28:
		seen[Tiles.halves(one)] = true
		all += Tiles.dots(one)
	t.check(seen.size() == 28 and all == 168, "28 different tiles")
	var game: Node = t.open("matching_ends", 3)
	pose(game)
	game.table.advance(1.0)
	t.check(game.phase == Game.WHERE and ".end0" in game.table.open and ".end1" in game.table.open, "a tile that fits both ends asks where")
	game.table.pick(tile(2, 0))
	t.check(game.phase == Game.PLAY and tile(2, 5) in game.table.open and not tile(3, 3) in game.table.open, "a second tap puts it back; only fitting tiles are open")
	game.table.pick(tile(2, 5))
	t.check(game.ends == [5, 0] and game.arms[0][-1] == [tile(2, 5), 2, 5], "the new end is the other half, %s" % [game.ends])
	# Blocked: nobody fits and nothing is left to draw.
	game.ends.assign([6, 6])
	game.stock.clear()
	game.hands = [[tile(1, 1)], [tile(1, 3)], [tile(2, 2)], [tile(5, 5)]]
	game._idle = 0
	game.points.assign([0, 0, 0, 0])
	game._begin_turn(0)
	for frame in 60 * 8:
		if game.phase == Game.REST:
			break
		game.advance(t.DT)
	t.check(game.phase == Game.REST and game.points == [2, 4, 4, 10], "a blocked line ends the deal and dots are counted, %s" % [game.points])
	game.free()


## However the line grows, it stays in its room and no tile covers another.
func _check_path(t: RefCounted) -> void:
	var game: Node = t.open("matching_ends", 5)
	game.people.people = 1
	game.people.start()
	var overlaps := 0
	var broken := 0
	var smallest := 99.0
	var outside := 0
	for number in 40:
		var rng: RandomNumberGenerator = game.rng
		var rest: Array = range(28)
		game.first = rest.pop_at(rng.randi_range(0, 27))
		game.arms = [[], []]
		game.ends.assign(Tiles.halves(game.first))
		while true:
			var fitting: Array = rest.filter(game.fits)
			if fitting.is_empty():
				break
			var one: int = fitting[rng.randi_range(0, fitting.size() - 1)]
			rest.erase(one)
			var end: int = game.ends_for(one)[0 if number % 3 == 0 else -1]
			var two := Tiles.halves(one)
			var far: int = two[1] if two[0] == game.ends[end] else two[0]
			game.arms[end].append([one, game.ends[end], far])
			game.ends[end] = far
		game.table.cards.clear()
		game.table.order.clear()
		game.hands = [[], [], [], []]
		game.stock.clear()
		game.lay_out()
		var boxes := []
		for one: int in game.table.cards:
			var box: Rect2 = game.table.rect_of(one)
			smallest = minf(smallest, minf(box.size.x, box.size.y))
			outside += int(not game.line_room().grow(2).encloses(box))
			for other: Rect2 in boxes:
				overlaps += int(other.grow(-2).intersects(box.grow(-2)))
			boxes.append(box)
		# Halves that touch carry the same number.
		for arm: Array in game.arms:
			for i in range(1, arm.size()):
				broken += int(arm[i][1] != arm[i - 1][2])
				broken += int(_half_at(game, arm[i][0], arm[i][1]).distance_to(_half_at(game, arm[i - 1][0], arm[i - 1][2])) > game.table.cards[arm[i][0]].to_wide * 1.6)
	t.check(overlaps == 0 and outside == 0 and broken == 0, "the line fits its room, %d overlaps, %d outside, %d broken" % [overlaps, outside, broken])
	t.check(smallest >= 34.0, "and stays readable, %d" % smallest)
	game.free()


func _half_at(game: Node, one: int, number: int) -> Vector2:
	var card: Dictionary = game.table.cards[one]
	var two := Tiles.halves(one)
	if two[0] == two[1]:
		return card.to
	return card.to + Vector2.from_angle(game.table.angles[one]) * card.to_wide * (-0.5 if two[0] == number else 0.5)


func _check_secrets(t: RefCounted) -> void:
	for count in [2, 4]:
		var game: Node = t.open("matching_ends", 11)
		many = count
		how = "24"
		hurry = true
		var leaks := 0
		var covers := 0
		for frame in 10 * 400:
			if game.hud.is_open():
				break
			step(game)
			covers += int(game.table.cover.covering)
			if game.phase not in [Game.LOBBY, Game.REST]:
				leaks += Secrets.leaked(game, game.hands)
				leaks += int(game.phase in [Game.PLAY, Game.WHERE] and not game.table.cover.covering and game.table.view != game.turn)
				leaks += int(game.stock.any(func(one: int) -> bool: return game.table.cards.has(one)))
		t.check(leaks == 0 and covers > 40 and game.hud.is_open(), "%d people: no hand shows to the wrong person, %d leaks in %d covered frames" % [count, leaks, covers])
		game.free()


func _check_touch(t: RefCounted) -> void:
	var game: Node = t.open("matching_ends", 8)
	pose(game)
	game.table.advance(1.0)
	var tap := func(what: Variant) -> void:
		var event := InputEventScreenTouch.new()
		event.pressed = true
		event.position = game.table.rect_of(what).get_center()
		game.table._unhandled_input(event)
	for what: Variant in game.table.open:
		var box: Rect2 = game.table.rect_of(what)
		t.check(minf(box.size.x, box.size.y) >= 95.0, "%s is big enough, %s" % [what, box])
	tap.call(".end1")
	t.check(game.ends == [2, 2] and game.hands[0].size() == 3, "a tap on an end lays the tile there, %s" % [game.ends])
	pose(game)
	game.table.advance(1.0)
	var press := func(action: String) -> void:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = true
		game.table._unhandled_input(event)
	press.call("ui_accept")
	press.call("ui_accept")
	t.check(game.hands[0].size() == 3, "keys lay it as well")
	game.hands[0].assign([tile(3, 3)])
	game.ends.assign([1, 2])
	game._begin_turn(0)
	game.table.advance(1.0)
	t.check(game.table.open == ["draw"], "nothing fits: only drawing is open")
	tap.call("draw")
	t.check(game.hands[0].size() == 2, "a tap draws")
	game.free()
