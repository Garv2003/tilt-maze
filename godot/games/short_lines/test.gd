extends RefCounted

const Game := preload("res://games/short_lines/short_lines.gd")

const THINK := {"10": 3.2, "20": 1.9, "24": 1.9, "50": 2.5}
## How badly the length and the need of a line are judged.
const BLUR := {"10": 0.45, "20": 0.18, "24": 0.18, "50": 0.25}

var person: RefCounted
var wild := false  # joins any two houses
var _rng := RandomNumberGenerator.new()
var _wait := 1.0
var _tired := 0.0


func _init() -> void:
	_rng.seed = 6


func step(game: Node) -> void:
	_wait -= 1.0 / 60
	if _wait <= 0.0 and not game.over:
		_wait = 0.6 if person == null else THINK[person.age] * _rng.randf_range(0.6, 1.4)
		if wild:
			_wait = 2.0
			var many: int = game.villages.size()
			game.connect_villages(_rng.randi_range(0, many - 1), _rng.randi_range(0, many - 1))
		else:
			_draw_one(game)
	_tired -= 1.0 / 60
	game.advance(1.0 / 60)


## First joins whoever is cut off, then helps where most people wait. With
## nothing left, a line that is hardly used may move to a crowded house.
func _draw_one(game: Node) -> void:
	if game.spare == 0:
		if _tired <= 0.0 and game.villages.any(func(village: Dictionary) -> bool: return village.full > 2.0):
			_tired = 12.0
			_move_one(game)
		return
	var best := -INF
	var pair := Vector2i(-1, -1)
	for a in game.villages.size():
		for b in a:
			if game.check(a, b) != Game.FINE:
				continue
			var long: float = game.villages[a].at.distance_to(game.villages[b].at)
			var worth := _need(game, a, b) - long
			if person == null:
				worth = -_burden(game, a, b)
			else:
				worth += _rng.randfn() * BLUR[person.age] * 260.0
			if worth > best:
				best = worth
				pair = Vector2i(a, b)
	if pair.x < 0 or person and person.slips():
		return
	# A spare line is kept until it is really wanted.
	if best > -330.0 or person == null:
		game.connect_villages(pair.x, pair.y)


func _need(game: Node, a: int, b: int) -> float:
	var worth := 0.0
	var parts := _parts(game)
	if parts[a] != parts[b]:
		worth += 900.0
	for one in [[a, b], [b, a]]:
		for guest in game.villages[one[0]].people:
			var now: float = game._far[guest.goal][one[0]]
			var then: float = game._far[guest.goal][one[1]] + 200.0
			if then < now:
				worth += 22.0 if now < INF else 0.0
	return worth


## What a careful planner looks at: how hard the busiest trains would work, and
## how long everybody would travel.
func _burden(game: Node, a: int, b: int) -> float:
	game.lines.append({"a": a, "b": b, "long": game.villages[a].at.distance_to(game.villages[b].at)})
	game._changed()
	var flow := PackedFloat32Array()
	flow.resize(game.lines.size() * 2)
	var sum := 0.0
	for sign in 6:
		if not game.villages.any(func(village: Dictionary) -> bool: return village.sign == sign):
			continue
		for i in game.villages.size():
			var here: int = i
			for hops in 14:
				if game.villages[here].sign == sign:
					break
				var on := -1
				for k in game.lines.size():
					if (game.lines[k].a == here or game.lines[k].b == here) and game.helps(game.lines[k], here, sign):
						on = k
						break
				if on < 0:
					sum += 3000.0
					break
				var line: Dictionary = game.lines[on]
				sum += line.long * 0.3 + 40.0
				flow[on * 2 + int(line.b == here)] += 1.0
				here = line.b if line.a == here else line.a
	for k in flow.size():
		sum += pow(flow[k] * (game.lines[k / 2].long + 60.0) / 100.0, 2.0) * 1.5
	game.lines.pop_back()
	game._changed()
	return sum


func _parts(game: Node) -> Array:
	var parts := range(game.villages.size())
	for line in game.lines:
		var old: int = parts[line.a]
		var new: int = parts[line.b]
		for i in parts.size():
			if parts[i] == old:
				parts[i] = new
	return parts


## Takes up a line that is not the only way anywhere.
func _move_one(game: Node) -> void:
	var before := _count(_parts(game))
	var least := INF
	var found := -1
	for i in game.lines.size():
		var line: Dictionary = game.lines[i]
		game.lines.remove_at(i)
		var whole := _count(_parts(game)) == before
		game.lines.insert(i, line)
		var use: float = line.riders.size() * 60.0 - line.long
		if whole and use < least:
			least = use
			found = i
	if found >= 0:
		game.take_up(found)


func _count(parts: Array) -> int:
	var seen := {}
	for part in parts:
		seen[part] = true
	return seen.size()


func pose(game: Node) -> void:
	for frame in 60 * 75:
		step(game)
	game.hud.show_hint("", 0.0)


func run(t: RefCounted) -> void:
	for number in 4:
		var game: Node = t.play("short_lines", number, 80.0)
		t.check(not game.over and game.visits >= 35, "good lines last, %d visits in run %d" % [game.visits, number])
		game.free()
	var still: Node = t.open("short_lines", 2)
	for frame in 60 * 120:
		still.advance(t.DT)
	t.check(still.over and still.score == 0, "a map without lines is lost")
	still.free()

	var game: Node = t.open("short_lines", 3)
	game.connect_villages(0, 1)
	game.connect_villages(1, 2)
	t.check(game.lines.size() == 2 and game.spare == 0, "two lines to start with")
	t.check(not game.connect_villages(0, 2) and game.lines.size() == 2, "no third one")
	game._next = 999.0
	game._build = 999.0
	for village in game.villages:
		village.people.clear()
	game.villages[0].people.append({"goal": 2, "age": 0.0})
	for frame in 60 * 12:
		game.advance(t.DT)
	t.check(game.visits == 1 and game.score >= 1, "people change trains by themselves")
	var time: float = game.time
	game.from = 0
	game.advance(1.0)
	t.check(game.time == time, "time stands still while drawing")
	game.from = -1
	game.connect_villages(1, 0)
	t.check(game.lines.size() == 1 and game.spare == 1, "drawing a line again takes it up")

	# Lines do not cross and do not run through a house.
	game.restart()
	var spots := [Vector2(100, 100), Vector2(500, 500), Vector2(500, 100), Vector2(100, 500), Vector2(300, 100)]
	game.villages.clear()
	for spot: Vector2 in spots:
		game.villages.append({"at": spot, "sign": 0, "people": [], "full": 0.0})
	game._born.resize(5)
	game._changed()
	game.spare = 5
	game.connect_villages(0, 1)
	t.check(game.check(2, 3) == Game.CROSS, "lines do not cross")
	t.check(game.check(0, 2) == Game.BLOCKED, "a house blocks the way")
	t.check(game.check(0, 4) == Game.FINE, "lines may share a house")

	# New houses never stand on a line or on each other.
	var fine := true
	for number in 12:
		game.rng.seed = number
		game.restart()
		for i in 11:
			game._new_village()
			for a in game.villages.size():
				for b in a:
					fine = fine and game.villages[a].at.distance_to(game.villages[b].at) > 130.0
					if game.check(a, b) == Game.FINE and game.lines.size() < 9:
						game.connect_villages(a, b)
	t.check(fine, "houses keep their distance")

	# A finger that drags, two taps, and the keys.
	game.restart()
	for part in [[true, 0], [false, 1]]:
		var touch := InputEventScreenTouch.new()
		touch.pressed = part[0]
		touch.position = game.to_screen(game.villages[part[1]].at + Vector2(20, 15))
		game._unhandled_input(touch)
	t.check(game.lines.size() == 1 and game.from == -1, "a drag draws a line")
	for part in [[true, 1], [false, 1], [true, 2], [false, 2]]:
		var touch := InputEventScreenTouch.new()
		touch.pressed = part[0]
		touch.position = game.to_screen(game.villages[part[1]].at)
		game._unhandled_input(touch)
	t.check(game.lines.size() == 2 and game.from == -1, "two taps draw a line")
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = game.to_screen((game.villages[1].at + game.villages[2].at) / 2.0 + Vector2(8, 8))
	game._unhandled_input(touch)
	t.check(game.lines.size() == 1, "a tap on a line takes it up")
	game.restart()
	var accept := InputEventAction.new()
	accept.action = "ui_accept"
	accept.pressed = true
	game._unhandled_input(accept)
	for way in ["ui_left", "ui_up", "ui_right", "ui_down"]:
		var arrow := InputEventAction.new()
		arrow.action = way
		arrow.pressed = true
		if game.cursor == 0:
			game._unhandled_input(arrow)
	game._unhandled_input(accept)
	t.check(game.lines.size() == 1, "the keys draw a line")
	game.free()
