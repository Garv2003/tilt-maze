extends RefCounted

const Bingo := preload("res://games/bingo/bingo.gd")
const Ticket := preload("res://games/bingo/ticket.gd")
const Save := preload("res://shared/save.gd")

var misses := 0.1  # share of calls overlooked until later
var frame := 1.0 / 60
var _noise := RandomNumberGenerator.new()
var _seen := 0
var _due := {}  # ticket -> seconds until it is looked at


func step(game: Node) -> void:
	if game.phase == Bingo.Phase.LOBBY:
		_seen = 0
		_due.clear()
		game.start()
	if game.here == 0:
		_seen += 1
		if _seen % 40 == 0:
			game.call_next()
	elif game.called.size() != _seen:
		_seen = game.called.size()
		for i in game.here:
			if _noise.randf() >= misses:
				_due[i] = _noise.randf_range(0.8, 2.0)
	for i: int in _due.keys():
		_due[i] -= frame
		if _due[i] <= 0.0:
			_due.erase(i)
			for number: int in game.called:
				var cell: Vector2i = game.tickets[i].find(number)
				if cell.x >= 0:
					game.mark(i, cell)
	game.advance(frame)


## Two tickets of Bingo, well on their way.
func pose(game: Node) -> void:
	game.here = 1
	game.start()
	misses = 0.0
	while game.tickets[0].marked.size() < 9 and game.phase == Bingo.Phase.PLAY:
		step(game)


## mode is "bingo/3": the game and the wins so far.
func whole(t: RefCounted, number: int, mode := "bingo/0") -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	Save.submit("bingo", int(mode.get_slice("/", 1)))
	var game: Node = t.open("bingo", number * 7919)
	game.tambola = mode.begins_with("tambola")
	game.here = int(mode.get_slice("/", 2)) if mode.count("/") == 2 else 1
	_noise.seed = number
	frame = 1.0 / 15
	_seen = 0
	var time := 0.0
	game.start()
	while game.phase == Bingo.Phase.PLAY and time < 900.0:
		step(game)
		time += frame
	var most: int = game.points.max()
	var share: Array = [0.0, 0.0, 0.0, float(game.called.size())]
	share[0] = float(game.points[0] == most)
	share[1] = float(game.points.count(most) > 1)
	share[2] = float(most)
	var result := {"ended": game.phase == Bingo.Phase.OVER, "seconds": time, "share": share, "claims": game.claims.size()}
	game.free()
	return result


func run(t: RefCounted) -> void:
	_check_tickets(t)
	_check_rules(t)
	var won := 0.0
	for number in 8:
		var result := whole(t, number + 1)
		t.check(result.ended, "a match of Bingo ends")
		won += result.share[0]
	t.check(won >= 1.0 and won <= 7.0, "Bingo can be won and lost")
	for people in [1, 3]:
		var result := whole(t, 9, "tambola/0/%d" % people)
		t.check(result.ended and result.claims == 5, "Tambola goes on until every prize is won")
	misses = 1.0
	t.check(whole(t, 4).share[0] == 0.0, "not looking loses")


func _check_tickets(t: RefCounted) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var fine := true
	var spread := true
	for go in 300:
		var ticket: Ticket = Ticket.housie(rng)
		var all: Array = []
		for row: Array in ticket.cells:
			fine = fine and row.filter(func(number: int) -> bool: return number > 0).size() == 5
		for column in 9:
			var before := 0
			var many := 0
			for row in 3:
				var number: int = ticket.cells[row][column]
				if number > 0:
					many += 1
					spread = spread and number > before and mini(floori(number / 10.0), 8) == column
					before = number
					all.append(number)
			spread = spread and many >= 1 and many <= 3
		fine = fine and all.size() == 15
	t.check(fine, "a Tambola ticket has five numbers in each row")
	t.check(spread, "each column has one to three of its own ten, in order")
	fine = true
	for go in 100:
		var ticket: Ticket = Ticket.bingo(rng)
		var all := {}
		for row in 5:
			for column in 5:
				var number: int = ticket.cells[row][column]
				if number != Ticket.FREE:
					all[number] = true
					fine = fine and floori((number - 1) / 15.0) == column
		fine = fine and all.size() == 24
	t.check(fine, "a Bingo ticket has five different numbers under each letter")
	t.check(Ticket.lines().size() == 12, "there are twelve lines")


func _check_rules(t: RefCounted) -> void:
	var game: Node = t.open("bingo", 2)
	game.here = 2
	game.start()
	var first: Ticket = game.tickets[0]
	var second: Ticket = game.tickets[1]
	t.check(not game.mark(0, Vector2i(0, 0)), "a number cannot be marked before it is called")
	# Both need one number each for a line, called together.
	for column in 5:
		for ticket: Ticket in [first, second]:
			if ticket.number(Vector2i(column, 0)) not in game.called:
				game.called.append(ticket.number(Vector2i(column, 0)))
	for column in 5:
		t.check(game.mark(0, Vector2i(column, 0)), "a called number can be marked")
	t.check(game.claims.Bingo.who == [0], "five in a row is Bingo")
	t.check(game.phase == Bingo.Phase.PLAY, "others still have a moment")
	for column in 5:
		game.mark(1, Vector2i(column, 0))
	t.check(game.claims.Bingo.who == [0, 1], "on the same call it is shared")
	game.advance(3.0)
	t.check(game.phase == Bingo.Phase.OVER, "then it is over")

	game.restart()
	game.tambola = true
	game.start()
	first = game.tickets[0]
	second = game.tickets[1]
	for number in range(1, 91):
		game.called.append(number)
	for column in 9:
		game.mark(0, Vector2i(column, 1))
	t.check(game.points == [2, 0], "a full row of five is the first five and the middle row")
	game.called.append(0)  # another call has come
	for column in 9:
		game.mark(1, Vector2i(column, 1))
	t.check(game.points == [2, 0], "a prize that is gone stays gone")
	for row in [0, 2]:
		for column in 9:
			game.mark(1, Vector2i(column, row))
	t.check(game.points == [2, 5], "two rows and the full house")

	game.restart()
	game.here = 0
	game.start()
	for i in 90:
		game.call_next()
	var seen := {}
	for number: int in game.called:
		seen[number] = true
	t.check(seen.size() == 90, "every number is called once")
	game.call_next()
	t.check(game.phase == Bingo.Phase.OVER, "the caller stops after the last")

	# No ticket covers another, whatever the number of people.
	for kind in [false, true]:
		for people in range(1, 5):
			game.restart()
			game.tambola = kind
			game.here = people
			game.start()
			var boxes: Array[Rect2] = []
			for i in people:
				var place: Transform2D = game._place(i)
				var size: Vector2 = game._cell(i) * Vector2(game.tickets[i].columns(), game.tickets[i].cells.size())
				var box: Rect2 = place * Rect2(0, -game._head(), size.x, size.y + game._head())
				t.check(game.hud.area().grow(1.0).encloses(box), "a ticket fits the screen")
				for other in boxes:
					t.check(not other.grow(-0.5).intersects(box), "tickets do not overlap")
				boxes.append(box)
	game.free()
