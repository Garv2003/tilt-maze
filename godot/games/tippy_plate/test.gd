extends RefCounted

const Game := preload("res://games/tippy_plate/tippy_plate.gd")
const Save := preload("res://shared/save.gd")

var how := "good"
var people := 1
var hurry := false
var _rng := RandomNumberGenerator.new()
var _wait := 0


## A person sees which way the plate hangs and guesses the rest.
func step(game: Node) -> void:
	if game.seats.waiting:
		for seat in 4:
			game.seats.human[seat] = seat < people
		game.seats.start()
	if game.phase == Game.CHOOSE and game.seats.human[game.turn]:
		_wait += 1
		if _wait == 5:
			_choose(game)
		if _wait >= (6 if hurry else 70):
			_wait = 0
			game.put(game.spot)
	game.advance(1.0 / 60)


func _choose(game: Node) -> void:
	var now: Vector2 = game.pull()
	var best := -INF
	var pick := 1
	var where := Vector2.ZERO
	for heavy: int in [1, 2, 3]:
		if game.hands[game.turn][heavy - 1] == 0:
			continue
		for i in 30:
			var at := Vector2.from_angle(_rng.randf() * TAU) * Game.PLATE * sqrt(_rng.randf()) * 0.95
			if not game.fits(at, heavy):
				continue
			var tug: float = (now + at * heavy).length() / game.bears + _rng.randfn() * 0.25
			var worth: float = (0.6 * heavy if tug < 0.7 else -tug * 3.0) if how == "good" else _rng.randf()
			if worth > best:
				best = worth
				pick = heavy
				where = at
	game.choose(pick)
	game.spot = where


func pose(game: Node) -> void:
	people = 4
	how = "good"
	for i in 60 * 40:
		step(game)
		if game.turns >= 9 and game.phase == Game.CHOOSE and game.turn == 0:
			break
	game.choose(3)
	game.spot = Vector2(-1.8, 2.0)


## mode "good/0": what the person does, and matches won before.
func whole(t: RefCounted, number: int, mode := "good/0") -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	Save.submit("tippy_plate", int(mode.get_slice("/", 1)))
	var game: Node = t.open("tippy_plate", number * 7919)
	how = mode.get_slice("/", 0)
	people = 1
	hurry = true
	_rng.seed = number
	_wait = 0
	var time := 0.0
	while time < 600.0 and not game.hud.is_open():
		if _wait == 4:
			time += 3.0  # a person looks and drags
		step(game)
		time += 1.0 / 60
	var won: bool = game.winners.has(0)
	var found := {"ended": game.hud.is_open(), "seconds": time, "won": won, "share": [float(won), float(game.turns), float(game.left(0)), 0.0]}
	game.free()
	return found


func run(t: RefCounted) -> void:
	var won := 0
	for number in 12:
		var result := whole(t, number + 1)
		t.check(result.ended, "a match ends")
		won += int(result.won)
	t.check(won >= 3, "a careful person wins often enough, %d of 12" % won)
	won = 0
	for number in 12:
		won += int(whole(t, number + 1, "mad/0").won)
	t.check(won <= 3, "careless setting does not, %d of 12" % won)

	var game: Node = t.open("tippy_plate", 3)
	game.seats.human.fill(true)
	game.seats.start()
	t.check(game.turn == 0 and game.phase == Game.CHOOSE, "the first person begins")
	game.choose(3)
	t.check(game.put(Vector2(2.6, 0)), "a heavy piece far out")
	t.check(not game.put(Vector2.ZERO), "only one piece a turn")
	for i in 60:
		game.advance(t.DT)
	t.check(game.phase == Game.CHOOSE and game.turn == 1, "7.8 is just borne, and the next one is on")
	t.check(game._lean.x > 0.08, "the plate hangs to that side")
	game.choose(1)
	t.check(not game.put(Vector2(2.7, 0)), "not on top of another piece")
	t.check(game.put(Vector2(2.4, 1.6)), "but next to it")
	for i in 60 * 3:
		game.advance(t.DT)
	t.check(game.left(1) == 7 and game.left(0) == 5, "it tips, and who tipped it takes the pieces, %d %d" % [game.left(1), game.left(0)])
	var all: int = game.pieces.size()
	for seat in 4:
		all += game.left(seat)
	t.check(all == 24, "no piece is lost")
	t.check(game.pull().length() <= game.bears, "what stays on is safe")
	game.free()
