extends RefCounted

const Race := preload("res://shared/board_race.gd")
const Ludo := preload("res://games/ludo/ludo.gd")

var people := 1
var frame := 1.0 / 60
var pace := 0.25  # seconds a step in whole matches
var wise := true  # or take any piece
var _wait := 0
var _noise := RandomNumberGenerator.new()


func step(game: Node) -> void:
	if game.seats.waiting:
		for who in 4:
			game.seats.human[who] = who < people
		game.seats.start()
	_wait += 1
	if _wait * frame > 0.5 and game.seats.human[game.seat]:
		if game.phase == Race.Phase.THROW:
			_wait = 0
			game.throw()
		elif game.phase == Race.Phase.CHOOSE:
			_wait = 0
			var all: Array[int] = game.options
			game.choose(game.wisest(game.seat, game.roll, all) if wise else all[_noise.randi_range(0, all.size() - 1)])
	game.advance(frame)


func pose(game: Node) -> void:
	game.seats.human.fill(true)
	game.seats.start()
	game.steps = [[20, 3], [9, Ludo.YARD], [30, 52], [Ludo.YARD, 36]]
	game.seat = 0
	game.roll = 6
	game.options.assign([0, 1])
	game.phase = Race.Phase.CHOOSE
	game._changed = true


func _match(t: RefCounted, game: Node, number: int, careful: bool) -> Array:
	game.rng.seed = number
	game.restart()
	game.hud._close_panel(true)
	var bot: RefCounted = get_script().new()
	bot.people = people
	bot.wise = careful
	bot.frame = pace
	bot._noise.seed = number
	var seconds := 0.0
	while not game.hud.is_open() and seconds < 3000.0:
		bot.step(game)
		seconds += pace
	t.check(game.winner >= 0, "match %d ends" % number)
	return [game.winner, seconds, game.throws]


func run(t: RefCounted) -> void:
	_rules(t)
	var game: Node = t.open("ludo", 1)
	for full in [false, true]:
		game.quick = not full
		for count in [1, 4]:
			people = count
			var time := 0.0
			var many := 1 if full else 6
			for number in many:
				var found := _match(t, game, number, true)
				time += found[1] / many
			t.check(full or time < 600.0, "a quick match is short")
	game.free()


func _rules(t: RefCounted) -> void:
	var game: Node = t.open("ludo", 3)
	var seen := {}
	for at in game._squares:
		seen[at] = true
	t.check(seen.size() == 52, "52 different squares")
	for i in 52:
		var gap: Vector2i = (game._squares[i] - game._squares[(i + 1) % 52]).abs()
		t.check(maxi(gap.x, gap.y) == 1, "each next to the last")
	for who in 4:
		for step in range(-1, Ludo.HOME + 1):
			t.check(game.spot(who, 0, step) == game.spot(who, 0, step).clamp(Vector2.ZERO, Vector2(15, 15)), "on the board")
		t.check(game.spot(who, 0, 50).distance_to(game.spot(who, 0, 51)) == 1.0, "the lane follows the ring")

	game.quick = false
	game.restart()
	game.seats.start()
	t.check(game.moves(0, 5).is_empty() and game.moves(0, 6) == [0], "only a six brings a piece out")
	game.steps[0] = [54, 10, 10, Ludo.YARD]
	t.check(game.moves(0, 3) == [1], "too far is no move, and a pair is one choice")
	t.check(game.moves(0, 2) == [0, 1], "the exact number goes home")
	# Seat 1 starts 13 squares on. Its step 2 is seat 0's step 15.
	game.steps[1] = [2, 2, 8, 0]
	t.check(game.hits(0, 15).size() == 2, "both pieces on a plain square are hit")
	t.check(game.hits(0, 21).is_empty() and game.hits(0, 13).is_empty(), "nobody is hit on a marked square")
	t.check(game.move(0, 1, 5), "a hit earns a throw")
	t.check(game.steps[1] == [-1, -1, 8, 0] and game.steps[0][1] == 15, "and sends them home")
	t.check(not game.move(0, 2, 3) and game.move(0, 0, 2), "so does bringing a piece home")
	game._legs.clear()
	game.steps[2] = [51, 0, 0, 0]
	t.check(game.hits(0, 51).is_empty(), "lanes are private")

	# Three sixes.
	game.restart()
	game.seats.start()
	var who: int = game.seat
	game.sixes = 2
	game.roll = 6
	game._landed()
	t.check(game.phase == Race.Phase.PAUSE and game.steps[who].count(-1) == 4, "the third six is not played")
	for i in 20:
		game.advance(0.1)
	t.check(game.seat != who, "and the turn is over")
	game.free()
