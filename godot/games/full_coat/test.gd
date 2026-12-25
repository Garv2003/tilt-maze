extends RefCounted

const FullCoat := preload("res://games/full_coat/full_coat.gd")

var _wait := 0


## Plays the shipped answer without hurrying.
func step(game: Node) -> void:
	_wait += 1
	var path: String = FullCoat.room(game.level).path
	if not game.sliding and _wait % 24 == 0 and game.swipes < path.length():
		game.swipe(FullCoat.WAYS[path[game.swipes]])
	game.advance(1.0 / 60)


func run(t: RefCounted) -> void:
	var count := FullCoat.rooms().size()
	t.check(count >= 60, "enough rooms, got %d" % count)
	var seen := {}
	for number in range(1, count + 13):
		var now := FullCoat.room(number)
		var plan := plan_of(now.rows)
		t.check(not seen.has(now.rows), "room %d is new" % number)
		seen[now.rows] = true
		t.check(has_no_trap(plan), "room %d has no trap" % number)
		var place: int = plan.start
		var coat: int = 1 << place
		for letter in now.path:
			var slide: Array = plan.slides[place]["URDL".find(letter)]
			place = slide[0]
			coat |= slide[1]
		t.check(coat == plan.all, "room %d can be coated in %d swipes" % [number, now.path.length()])

	# Real play through the public moves.
	var game: Node = t.open("full_coat")
	for number in [1, 2, 3, 15, 40, count, count + 9, count + 500]:
		game.deal(number)
		for frame in 60 * 60:
			if game.hud.is_open():
				break
			step(game)
		t.check(game.done and game.swipes == game.par, "bot clears room %d" % number)
		game.hud._close_panel(true)

	# Random swipes never spoil a room: the plan above still has all tiles, and
	# a careless player gets there in the end.
	game.deal(6)
	var chance := RandomNumberGenerator.new()
	chance.seed = 1
	for frame in 60 * 240:
		if game.hud.is_open():
			break
		if not game.sliding:
			game.swipe(FullCoat.WAYS.values()[chance.randi() % 4])
		game.advance(t.DT)
	t.check(game.done, "random swipes get there too")
	t.check(game.swipes > game.par, "but not in few swipes")

	# A swipe made during a slide is kept.
	game.deal(1)
	game.swipe(FullCoat.WAYS[FullCoat.room(1).path[0]])
	game.advance(t.DT)
	game.swipe(FullCoat.WAYS[FullCoat.room(1).path[1]])
	for frame in 90:
		game.advance(t.DT)
	t.check(game.swipes == 2, "an early swipe is kept")
	game.free()


## Turns rows into numbers for searching: for each floor tile and way, where the
## ball stops and which tiles (as bits) it coats.
static func plan_of(rows: Array) -> Dictionary:
	var number := {}
	var start := 0
	for y in rows.size():
		for x in rows[y].length():
			if rows[y][x] != "#":
				if rows[y][x] == "S":
					start = number.size()
				number[Vector2i(x, y)] = number.size()
	var slides := []
	for cell in number:
		var ways := []
		for way in FullCoat.WAYS.values():
			var at: Vector2i = cell
			var coat := 0
			while number.has(at + way):
				at += way
				coat |= 1 << number[at]
			ways.append([number[at], coat])
		slides.append(ways)
	return {"start": start, "slides": slides, "all": (1 << number.size()) - 1, "count": number.size()}


## True when every stop can be reached again from every other one and their
## slides cover the whole floor. Then no order of swipes can spoil the room.
static func has_no_trap(plan: Dictionary) -> bool:
	var stops := {}
	var queue: Array[int] = [plan.start]
	var coat: int = 1 << plan.start
	while not queue.is_empty():
		var at: int = queue.pop_back()
		for slide in plan.slides[at]:
			if slide[0] != at and not stops.has(slide[0]):
				stops[slide[0]] = true
				queue.append(slide[0])
	for stop in stops:
		for slide in plan.slides[stop]:
			coat |= slide[1]
	if coat != plan.all:
		return false
	# Walk backwards from one stop: all the others must turn up.
	var goal: int = stops.keys()[0]
	var back := {goal: true}
	var grew := true
	while grew:
		grew = false
		for stop in stops:
			if back.has(stop):
				continue
			for slide in plan.slides[stop]:
				if back.has(slide[0]):
					back[stop] = true
					grew = true
					break
	if back.size() != stops.size():
		return false
	var ahead := {goal: true}
	queue = [goal]
	while not queue.is_empty():
		for slide in plan.slides[queue.pop_back()]:
			if not ahead.has(slide[0]):
				ahead[slide[0]] = true
				queue.append(slide[0])
	return ahead.size() == stops.size()
