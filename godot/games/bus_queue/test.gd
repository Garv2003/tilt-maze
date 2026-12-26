extends RefCounted

const Save := preload("res://shared/save.gd")
const Crowd := preload("res://games/bus_queue/crowd.gd")

var _wait := 0


## Follows the kept answer.
func step(game: Node) -> void:
	_wait += 1
	if _wait % 22 == 0 and not game.won:
		game.tap(game.answer[game._trail.size()])
	game.advance(1.0 / 60)


func pose(game: Node) -> void:
	game.deal(22)
	game.refresh()
	for i in 14:
		game.tap(game.answer[i])
	for i in 200:
		game.advance(1.0 / 60)


## Plays by eye: somebody for this bus if there is one, else anybody, or with
## `plan` whoever opens the most. True when the board is cleared.
func whole(level: int, rng: RandomNumberGenerator, plan: bool) -> bool:
	var board := Crowd.make(level)
	var bench: Array[int] = []
	var bus := 0
	var aboard := 0
	while true:
		var free := Crowd.reachable(board.cells, board.size)
		var good := free.filter(func(cell: int) -> bool: return board.cells[cell] == board.buses[bus])
		var who := -1
		if not good.is_empty():
			who = good[rng.randi_range(0, good.size() - 1)]
		elif bench.size() == Crowd.BENCH:
			return false
		else:
			who = free[rng.randi_range(0, free.size() - 1)]
			if plan:
				var most := -99.0
				for cell in free:
					var worth := rng.randf() + (1.5 if bus + 1 < board.buses.size() and board.cells[cell] == board.buses[bus + 1] else 0.0)
					for way: Vector2i in Crowd.WAYS:
						var to := Vector2i(cell % board.size.x, cell / board.size.x) + way
						if to.x >= 0 and to.y >= 0 and to.x < board.size.x and to.y < board.size.y and board.cells[to.y * board.size.x + to.x] == board.buses[bus]:
							worth += 3.0
					if worth > most:
						most = worth
						who = cell
		if board.cells[who] == board.buses[bus]:
			aboard += 1
		else:
			bench.append(board.cells[who])
		board.cells[who] = Crowd.EMPTY
		while aboard == Crowd.SEATS:
			bus += 1
			aboard = 0
			if bus == board.buses.size():
				return true
			while aboard < Crowd.SEATS and board.buses[bus] in bench:
				bench.erase(board.buses[bus])
				aboard += 1
	return false


func run(t: RefCounted) -> void:
	var game: Node = t.open("bus_queue")
	var times: Array[int] = []
	var need := 0
	for level in range(1, 71):
		var began := Time.get_ticks_usec()
		game.deal(level)
		if level > 30:
			times.append(Time.get_ticks_usec() - began)
		var people := 0
		for sign in game.cells:
			people += int(sign >= 0)
		t.check(people == game.buses.size() * 3 and game.answer.size() == people, "level %d: the buses hold everybody" % level)
		for cell in game.answer:
			if not game.tap(cell):
				t.check(false, "level %d: somebody in the answer cannot go" % level)
				break
		t.check(game.won and not game.stuck, "level %d is solved by its answer" % level)
		need += Crowd.make(level).need if level > 30 else 0
	t.check(need > 40 * 2, "late boards need the bench")
	times.sort()
	print("      bus_queue: late boards take %.1f ms, bench seats needed %.1f" % [times[times.size() / 2] / 1000.0, need / 40.0])
	for i in 400:
		game.advance(t.DT)
	t.check(Save.best("bus_queue") == 70, "a cleared level is saved")
	game.hud._close_panel(true)

	# The rules.
	game.deal(14)
	game.refresh()
	var before: PackedInt32Array = game.cells.duplicate()
	var blocked := -1
	for cell in game.cells.size():
		if game.cells[cell] >= 0 and not cell in game._free:
			blocked = cell
	t.check(not game.tap(blocked) and game.cells == before, "nobody walks through others")
	game.tap(game.answer[0])
	game.undo()
	t.check(game.cells == before and game.aboard == 0 and game.bench.count(-1) == 5, "undo brings them back")
	# Only wrong ones until the bench is full.
	for i in 40:
		for cell in game._free:
			if game.cells[cell] != game.buses[game.bus]:
				game.tap(cell)
				break
	t.check(game.bench.count(-1) == 0, "the bench fills up")
	for cell in game._free:
		if game.cells[cell] != game.buses[game.bus]:
			t.check(not game.tap(cell), "nobody sits on a full bench")
			break
	while game._trail.size() > 0:
		game.undo()
	t.check(game.cells == before and not game.stuck, "undo goes all the way back")

	for i in 5:
		game.tap(game._free[-1])
	for i in 100:
		game.hint()
	t.check(game.won, "hints finish a level")
	game.deal(14)

	# A finger and the keys.
	var at: Vector2 = game._grid.cell_rect(Vector2i(game.answer[0] % game.size.x, 0)).get_center()
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.pressed = down
		event.position = at
		game._grid._unhandled_input(event)
	t.check(game._trail.size() == 1, "a tap sends somebody")
	var press := InputEventAction.new()
	press.action = "ui_accept"
	press.pressed = true
	game._grid.cursor = Vector2i(game._free[0] % game.size.x, game._free[0] / game.size.x)
	game._grid._unhandled_input(press)
	t.check(game._trail.size() == 2, "Space sends somebody")
	game.free()

	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for plan in [false, true]:
		var said := ""
		for part in [[1, 5], [6, 10], [20, 24], [50, 54]]:
			var won := 0
			for level in range(part[0], part[1] + 1):
				for i in 4:
					won += int(whole(level, rng, plan))
			said += "  %d-%d: %d%%" % [part[0], part[1], won * 5]
			if part[0] <= 6:
				t.check(won >= (18 if part[0] == 1 else 12), "levels %d to %d are no wall" % part)
		print("      bus_queue: first tries won, %s:%s" % ["with a plan" if plan else "without looking ahead", said])
