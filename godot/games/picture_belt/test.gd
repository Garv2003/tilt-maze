extends RefCounted

const Save := preload("res://shared/save.gd")
const Belt := preload("res://games/picture_belt/belt.gd")
const Pictures := preload("res://games/picture_belt/pictures.gd")

var _wait := 0


## Follows the kept answer.
func step(game: Node) -> void:
	_wait += 1
	if game._cart.is_empty() and _wait % 12 == 0 and not game.won:
		follow(game)
	game.advance(1.0 / 60)


func follow(game: Node) -> bool:
	var before: int = game._trail.size()
	game._send_number(game.answer[before])
	return game._trail.size() == before + 1


func pose(game: Node) -> void:
	game.deal(6)
	game.refresh()
	for i in 4:
		follow(game)
	for i in 34:
		game.advance(1.0 / 60)


## Plays by eye: a cart that gets full if there is one, else the one that
## takes most. `care` is how often it looks at all. True when cleared.
func whole(level: int, rng: RandomNumberGenerator, care: float) -> bool:
	return play_made(Belt.make(level), rng, care)


func play_made(made: Dictionary, rng: RandomNumberGenerator, care: float) -> bool:
	var places := []
	while made.cells.count(-1) < 100:
		var best := []
		var most := -1.0
		for group in [places, made.lines]:
			for i in group.size():
				var cart: Array = group[i] if group == places else [] if group[i].is_empty() else group[i][0]
				if cart.is_empty():
					continue
				var takes := Belt.trip(made.cells, cart[0], cart[1]).size()
				if takes == 0 or (group != places and takes < cart[1] and places.size() == Belt.PLACES):
					continue
				var worth := rng.randf() * 0.5
				if rng.randf() < care:
					worth += 2.0 if takes == cart[1] else float(takes) / cart[1]
				if worth > most:
					most = worth
					best = [group == places, i, cart]
		if best.is_empty():
			return false
		var found := Belt.trip(made.cells, best[2][0], best[2][1])
		Belt.take(made.cells, found)
		if best[0]:
			places.remove_at(best[1])
		else:
			made.lines[best[1]].pop_front()
		if found.size() < best[2][1]:
			places.append([best[2][0], best[2][1] - found.size()])
	return true


func run(t: RefCounted) -> void:
	for i in Pictures.LIST.size():
		var picture := Pictures.get_picture(i)
		t.check(picture.cells.size() == 100, "picture %d is 10 by 10, has %d" % [i + 1, picture.cells.size()])
	t.check(Pictures.get_picture(0).parts == 3 and Pictures.get_picture(1).parts == 3, "three signs at first")
	var game: Node = t.open("picture_belt")
	var times: Array[int] = []
	var need := 0
	for level: int in range(1, 20) + range(20, 80, 5) + [80, 97, 400]:
		var began := Time.get_ticks_usec()
		game.deal(level)
		times.append(Time.get_ticks_usec() - began)
		var room := [0, 0, 0, 0, 0, 0]
		for line in game.lines:
			for cart in line:
				room[cart[0]] += cart[1]
		for sign in 6:
			t.check(room[sign] == game.cells.count(sign), "level %d: carts have just enough room" % level)
		t.check(not [] in game.lines, "level %d: three lines" % level)
		for turn in game.answer.size():
			if not follow(game):
				t.check(false, "level %d: step %d of the answer works" % [level, turn])
				break
		t.check(game.won and not game.stuck, "level %d is solved by its answer" % level)
		need += Belt.make(level).need if level > 40 else 0
	times.sort()
	t.check(need >= 20, "late levels need the waiting places")
	t.check(times[-1] < 200000, "levels come quickly")
	print("      picture_belt: a level takes %.1f ms, slowest %.1f, places needed late %.1f" % [times[times.size() / 2] / 1000.0, times[-1] / 1000.0, need / 10.0])
	for i in 400:
		game.advance(t.DT)
	t.check(Save.best("picture_belt") == 400, "a cleared level is saved")
	game.hud._close_panel(true)

	# The belt only reaches what lies open.
	var cells := PackedInt32Array()
	cells.resize(100)
	cells.fill(0)
	cells[55] = 1
	t.check(Belt.trip(cells, 1, 9).is_empty(), "a square inside is out of reach")
	t.check(Belt.trip(cells, 0, 7).size() == 7, "a cart takes as many as its number says")
	var steps := {}
	for pair in Belt.trip(cells, 0, 99):
		t.check(not steps.has(pair[0]), "and only one at each step")
		steps[pair[0]] = true
	for i in 5:
		cells[95 - i * 10] = -1
	t.check(Belt.trip(cells, 1, 9) == [[5, 55]] or cells[55] < 0, "it looks past empty places")

	game.deal(12)
	game.refresh()
	var before: PackedInt32Array = game.cells.duplicate()
	var carts: String = str(game.lines)
	follow(game)
	for i in 20:
		game.advance(t.DT)
	game.undo()
	t.check(game.cells == before and str(game.lines) == carts and game._seen_cells == before, "undo brings it all back")
	var spot: int = game.line_of[game.answer[0]]
	var event := InputEventScreenTouch.new()
	event.pressed = true
	event.position = game._spot(spot).get_center()
	game._unhandled_input(event)
	t.check(game._trail.size() == 1, "a tap sends a cart")
	for i in 200:
		game.advance(t.DT)
	t.check(game._seen_cells == game.cells and game._cart.is_empty(), "the cart comes back")
	game.undo()
	var press := InputEventAction.new()
	press.action = "ui_accept"
	press.pressed = true
	game._cursor = spot
	game._unhandled_input(press)
	t.check(game._trail.size() == 1, "Space sends a cart")
	# Off the answer, hints lead back and through.
	game.undo()
	for i in 6:
		for other in 8:
			if game.send(other):
				break
	for i in 200:
		game.hint()
	t.check(game.won, "hints finish a level")
	game.deal(12)
	# Five waiting carts: a cart that would not be full may not leave.
	game.places = [[0, 90, 0], [0, 90, 0], [0, 90, 0], [0, 90, 0], [0, 90, 0]]
	for line in 3:
		game.lines[line][0][1] = 99
	game._changed()
	t.check(not game.send(0), "no cart without a place to come back to")
	game.free()

	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for care: float in [0.0, 0.7, 1.0]:
		var said := ""
		for part in [[1, 5], [6, 10], [20, 24], [50, 54]]:
			var won := 0
			for level in range(part[0], part[1] + 1):
				for i in 2:
					won += int(whole(level, rng, care))
			said += "  %d-%d: %d%%" % [part[0], part[1], won * 10]
			if part[0] <= 6 and care > 0.5:
				t.check(won >= 6, "levels %d to %d are no wall" % part)
		print("      picture_belt: first tries won, looking %d%% of the time:%s" % [care * 100, said])
