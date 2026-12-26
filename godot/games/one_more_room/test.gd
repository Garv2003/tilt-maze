extends RefCounted

const Rules := preload("res://games/one_more_room/rules.gd")

var person: RefCounted  # only for the statistics; the game itself never hurries
var blind := false
var _rng := RandomNumberGenerator.new()
var _wait := 0


func _init() -> void:
	_rng.seed = 11  # the same play every time


## Lays the best looking piece about once a second.
func step(game: Node) -> void:
	_wait += 1
	if _wait >= 50 and not game.ended:
		_wait = 0
		var pick := _choose(game)
		game.place(pick[0], pick[1])
	game.advance(1.0 / 60)


func _choose(game: Node) -> Array:
	var best := []
	var most := -INF
	var slip: bool = person != null and _rng.randf() < person.limits.slip * 5.0
	for which in 3:
		if game.tray[which] < 0:
			continue
		var piece: int = game.tray[which]
		var room := Vector2i(8, 8) - Rules.wide[piece]
		for y in room.y + 1:
			for x in room.x + 1:
				var bits := Rules.mask(piece, Vector2i(x, y))
				if game.board & bits != 0:
					continue
				var worth := _rng.randf()
				if not blind and not slip:
					var now := Rules.after(game.board, bits)
					worth += Rules.lines(game.board | bits) * 12.0 - rough(now) * 1.0
					worth += Rules.cells[piece].size() * 0.8
					for other in 3:
						if other != which and game.tray[other] >= 0 and not Rules.fits(now, game.tray[other]):
							worth -= 40.0
				if worth > most:
					most = worth
					best = [which, Vector2i(x, y)]
	return best


## Edges between full and empty squares: few is tidy.
static func rough(board: int) -> int:
	var right := (board ^ (board >> 1)) & 0x7F7F7F7F7F7F7F7F
	var down := (board ^ (board >> 8)) & 0x00FFFFFFFFFFFFFF
	return Rules.count(right) + Rules.count(down)


func pose(game: Node) -> void:
	for i in 600:
		_wait = 99
		step(game)
		if i > 14 and Rules.count(game.board) > 26 and game.tray.count(-1) == 1 or game.ended:
			break
	game._fade.clear()
	game.held = -1
	var pick := _choose(game)
	game.lift(pick[0])
	game._hold = game._board().position + (Vector2(pick[1]) + Vector2(0.2, -0.25)) * game._cell()


func run(t: RefCounted) -> void:
	Rules.prepare()
	t.check(Rules.mask(0, Vector2i(7, 7)) == 1 << 63 and Rules.mask(1, Vector2i(7, 7)) == 0, "a piece stays on the board")
	var row := 0xFF << 56
	t.check(Rules.full(row) == row and Rules.lines(row) == 1, "the last row counts")
	var cross := (0xFF << 24) | (0x0101010101010101 << 3)
	t.check(Rules.lines(cross) == 2 and Rules.after(cross, 1 << 27) == 0 and Rules.count(cross) == 15, "a row and a column vanish together")

	# Whatever the board, the three pieces dealt can be laid in some order.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var proved := 0
	var slowest := 0
	for number in 260:
		var board := 0
		for square in 64:
			if rng.randf() < 0.3 + 0.68 * (number / 260.0):
				board |= 1 << square
		board &= ~Rules.full(board)
		var began := Time.get_ticks_usec()
		var three := Rules.deal(board, rng)
		slowest = maxi(slowest, Time.get_ticks_usec() - began)
		proved += int(_follow(board, three))
	t.check(proved == 260, "three pieces always fit in some order, %d of 260" % proved)

	var laid := [0, 0]
	for kind in 2:
		for number in 6 - kind * 4:
			var game: Node = t.open("one_more_room", number)
			var bot: RefCounted = get_script().new()
			bot.blind = kind == 0
			while not game.ended and game.laid < 250:
				var before := Rules.count(game.board)
				var points: int = game.score
				var pick: Array = bot._choose(game)
				var size: int = Rules.cells[game.tray[pick[0]]].size()
				game.place(pick[0], pick[1])
				if Rules.count(game.board) == before + size:
					t.check(game.score == points + size, "a piece pays its squares")
			laid[kind] += game.laid / (6 - kind * 4)
			if game.ended:
				t.check(game.hud.is_open(), "no room ends the run")
			game.free()
	t.check(laid[1] > laid[0] * 3, "thinking lasts longer: %s pieces" % [laid])

	var game: Node = t.open("one_more_room", 1)
	game.tray = [7, 0, 0]
	game.board = 0b11100000 | (0b11100000 << 8)
	t.check(not game.place(0, Vector2i(4, 0)), "taken squares are refused")
	t.check(game.place(0, Vector2i(0, 0)) and game.board == 0b11100000 << 8 and game.score == 5 + 10, "a full row pays ten")
	game.board = (0x7F | (0x7F << 8))
	game.tray = [2, 0, 0]
	game.score = 0
	game.place(0, Vector2i(7, 0))
	t.check(game.score == 2 + 30 + 100, "two at once pay triple, an empty board a hundred")
	game.free()


## Lays the pieces as planned, square by square.
func _follow(board: int, three: Array) -> bool:
	var left := three.duplicate()
	var steps := Rules.plan(board, three)
	for step_ in steps:
		if not left.has(step_[0]) or board & step_[1] != 0 or not Rules.places[step_[0]].has(step_[1]):
			return false
		left.erase(step_[0])
		board = Rules.after(board, step_[1])
	return left.is_empty()
