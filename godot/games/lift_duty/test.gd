extends RefCounted

const Game := preload("res://games/lift_duty/lift_duty.gd")

const THINK := {"10": 0.95, "20": 0.6, "24": 0.6, "50": 0.78}

## How badly the best next floor is judged.
const BLUR := {"10": 0.75, "20": 0.3, "24": 0.3, "50": 0.4}
## How often the next floor is planned while the lift still drives.
const AHEAD := {"10": 0.35, "20": 0.8, "24": 0.8, "50": 0.55}

var person: RefCounted
var blind := false  # taps any floor without looking
var _rng := RandomNumberGenerator.new()
var _wait := 0.6
var _ahead := true


func _init() -> void:
	_rng.seed = 5


## Picks the next floor once the lift is on its way or idle, and sticks to it.
func step(game: Node) -> void:
	_wait -= 1.0 / 60
	if _wait <= 0.0 and not game.over and game.stops.size() < (2 if _ahead and not game.open else 1) and (_ahead or game.open):
		var goal := _best(game)
		if blind:
			goal = _rng.randi_range(0, game.floors - 1)
		elif person and (person.slips() or _rng.randf() < person.limits.slip * 2.0):
			goal = _rng.randi_range(0, game.floors - 1)
		if goal >= 0:
			game.call_to(goal)
			_ahead = person == null or _rng.randf() < AHEAD[person.age]
			_wait = 0.25 if person == null else THINK[person.age] * _rng.randf_range(0.7, 1.4)
	game.advance(1.0 / 60)


func _best(game: Node) -> int:
	var from: float = game.stops[-1] if not game.stops.is_empty() else game.at
	var best := 0.0
	var found := -1
	# Who is still inside after the stop already planned.
	var riding: Array = game.inside.filter(func(guest: Dictionary) -> bool: return game.stops.is_empty() or guest.goal != game.stops[0])
	if not game.stops.is_empty():
		for guest in game.waiting[game.stops[0]]:
			if riding.size() < Game.ROOM:
				riding.append(guest)
	if person == null:
		var lists: Array = game.waiting.map(func(list: Array) -> Array: return list.duplicate())
		if not game.stops.is_empty():
			lists[game.stops[0]] = lists[game.stops[0]].slice(maxi(0, riding.size() - game.inside.size()))
		return _look(game, from, riding, lists, 0.0, 3)[1]
	for number in game.floors:
		if absf(from - number) < 0.05:
			continue
		var worth := 0.0
		var room: int = Game.ROOM - riding.size()
		for guest in riding:
			if guest.goal == number:
				worth += 1.6
				room += 1
		for guest in game.waiting[number]:
			if room > 0:
				room -= 1
				worth += 1.0 + (1.0 if guest.left < 9.0 else 0.0) * (2.0 if person == null else 1.0) + (0.6 if guest.hurry else 0.0)
		worth /= 0.9 + absf(from - number) * 0.42
		if person:
			worth *= maxf(0.1, 1.0 + _rng.randfn() * BLUR[person.age])
		if worth > best:
			best = worth
			found = number
	return found


## A careful player looks three stops ahead: [points a second, first stop].
func _look(game: Node, from: float, riding: Array, lists: Array, spent: float, depth: int) -> Array:
	var best := [0.0, -1]
	for number in game.floors:
		if absf(from - number) < 0.05:
			continue
		var stay := riding.filter(func(guest: Dictionary) -> bool: return guest.goal != number)
		var out := riding.size() - stay.size()
		var rest: Array = lists[number].duplicate()
		var clock := spent + 0.7 + absf(from - number) * 0.36
		var worth := out * (out + 5) * (1.4 if riding.size() == Game.ROOM else 1.0)
		var picked := 0
		while stay.size() < Game.ROOM and not rest.is_empty():
			var guest: Dictionary = rest.pop_front()
			var left: float = guest.left - clock
			if left > 0.0:
				stay.append(guest)
				picked += 1
				worth += 2.5 + (2.0 if left > guest.all * Game.SMILE else 0.0) + (2.5 if guest.hurry else 0.0) + clampf(9.0 - left, 0.0, 9.0) * 0.8
		if out + picked == 0:
			continue
		clock += (out + picked) * 0.13
		var rate := worth / clock if depth == 1 else 0.0
		if depth > 1:
			var after := lists.duplicate()
			after[number] = rest
			var next := _look(game, number, stay, after, clock, depth - 1)
			rate = maxf(worth / clock, (worth + next[0] * next[2]) / next[2] if next.size() > 2 else 0.0)
			if next.size() > 2 and rate > best[0]:
				best = [rate, number, next[2] if rate > worth / clock else clock]
				continue
		if rate > best[0]:
			best = [rate, number, clock]
	return best


func pose(game: Node) -> void:
	for frame in 60 * 100:
		step(game)
		if frame > 60 * 55 and game.inside.size() == 3 and not game.open and game.floors > 5 and game.at > 1.2 and game.at < 3.8:
			break


func run(t: RefCounted) -> void:
	for number in 5:
		var game: Node = t.play("lift_duty", number, 90.0)
		t.check(game.home >= 25 and not game.over, "a good lift boy lasts, %d home in run %d" % [game.home, number])
		game.free()
	var lost := 0
	for number in 6:
		var game: Node = t.open("lift_duty", number)
		var bot: RefCounted = get_script().new()
		bot.blind = true
		bot._rng.seed = number
		for frame in 60 * 150:
			bot.step(game)
		lost += int(game.over)
		game.free()
	t.check(lost == 6, "tapping any floor loses, %d of 6" % lost)
	var still: Node = t.open("lift_duty", 2)
	for frame in 60 * 60:
		still.advance(t.DT)
	t.check(still.over and still.score == 0, "a lift that never moves loses")
	still.free()

	var game: Node = t.open("lift_duty", 1)
	game._next = 999.0
	for list in game.waiting:
		list.clear()
	for i in 4:
		game._arrive(1, 3)
	game.call_to(1)
	for i in 120:
		game.advance(t.DT)
	t.check(game.inside.size() == 3 and game.waiting[1].size() == 1 and game.full, "three get in, the fourth waits")
	game.call_to(3)
	for i in 180:
		game.advance(t.DT)
	t.check(game.score == (1 + 2 + 3 + 3 * 2) * 2 and game.inside.is_empty() and not game.full, "a full lift counts double, got %d" % game.score)

	game.call_to(0)
	game.call_to(2)
	game.call_to(1)
	t.check(game.stops == [0, 2, 1], "floors are visited in the order tapped")
	game.call_to(2)
	game.call_to(0)
	t.check(game.stops == [0, 1], "a second tap takes a floor off the plan, not the one it drives to")

	# Every new guest wants another floor than their own.
	var fine := true
	for i in 400:
		for list in game.waiting:
			list.clear()
		game.floors = 4 + i % 4
		game._somebody()
		for number in game.waiting.size():
			for guest in game.waiting[number]:
				fine = fine and guest.goal != number and guest.goal >= 0 and guest.goal < game.floors
	t.check(fine, "nobody wants the floor they are on")

	# Fingers and keys.
	game.restart()
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = game._place(2) + Vector2(400, -game._high() / 2.0)
	game._unhandled_input(touch)
	t.check(game.stops == [2], "a finger sends the lift")
	for action in ["ui_up", "ui_accept"]:
		var press := InputEventAction.new()
		press.action = action
		press.pressed = true
		game._unhandled_input(press)
	t.check(game.stops == [2, 1], "the keys send the lift")
	game.free()
