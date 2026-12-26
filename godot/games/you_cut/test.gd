extends RefCounted

const Game := preload("res://games/you_cut/you_cut.gd")
const Save := preload("res://shared/save.gd")

var how := "good"
var people := 1
var hurry := false
var _rng := RandomNumberGenerator.new()
var _wait := 0


## A person sees sizes about right.
func step(game: Node) -> void:
	if game.seats.waiting:
		for seat in 4:
			game.seats.human[seat] = seat < people
		game.seats.start()
	var mine: bool = game.seats.human[game.turn] and (game.phase == Game.CUT or game.phase == Game.PICK and game.turn != game.cutter)
	if mine:
		_wait += 1
		if _wait >= (6 if hurry else 60):
			_wait = 0
			if game.phase == Game.CUT:
				_cut(game)
			else:
				_pick(game)
	game.advance(1.0 / 60)


func _cut(game: Node) -> void:
	var here := Vector2(_rng.randfn(), _rng.randfn()) * (15.0 if how == "good" else 110.0)
	var angle: float = (PI / 2.0 if game.parts.size() > 1 else 0.0) + _rng.randfn() * 0.15 + (0.6 if how == "good" else _rng.randf() * TAU)
	game.slice(here, here + Vector2.from_angle(angle) * 100.0)


func _pick(game: Node) -> void:
	var best := 0
	var most := -INF
	for i in game.parts.size():
		if game.parts[i].seat >= 0:
			continue
		var seen: float = game.parts[i].worth * (1.0 + _rng.randfn() * 0.12) if how == "good" else _rng.randf()
		if seen > most:
			most = seen
			best = i
	game.take(best)


func pose(game: Node) -> void:
	people = 4
	game.seats.human.fill(true)
	game.seats.start()
	game.slice(Vector2(-20, 0), Vector2(60, 50))
	game.slice(Vector2(10, 10), Vector2(-40, 70))
	for i in 20:
		if game.phase == Game.PICK:
			break
		_cut(game)
	_pick(game)


func whole(t: RefCounted, number: int, mode := "good/0") -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	Save.submit("you_cut", int(mode.get_slice("/", 1)))
	var game: Node = t.open("you_cut", number * 7919)
	how = mode.get_slice("/", 0)
	people = 1
	hurry = true
	_rng.seed = number
	_wait = 0
	var time := 0.0
	while time < 600.0 and not game.hud.is_open():
		if _wait == 4:
			time += 2.5  # a person looks and decides
		step(game)
		time += 1.0 / 60
	var points: Array = game.seats.points
	var won: bool = points[0] == points.max()
	var found := {"ended": game.hud.is_open(), "seconds": time, "won": won,
		"share": [float(won), float(points[0]), float(points.max()), float(points.min())]}
	game.free()
	return found


func run(t: RefCounted) -> void:
	var won := 0
	var mad := 0
	for number in 12:
		var result := whole(t, number + 1)
		t.check(result.ended, "a match ends")
		won += int(result.won)
		mad += int(whole(t, number + 1, "mad/0").won)
	t.check(won >= 4, "good eyes win often, %d of 12" % won)
	t.check(mad < won, "cutting and picking blindly does not, %d" % mad)

	var game: Node = t.open("you_cut", 3)
	game.seats.human.fill(true)
	game.seats.start()
	var total: int = Game.CAKE + game.berries.size() * Game.BERRY
	t.check(game.berries.size() >= 5, "berries on every cake")
	t.check(not game.slice(Vector2(900, 0), Vector2(900, 50)), "a cut beside the cake is none")
	t.check(game.slice(Vector2(0, 0), Vector2(100, 0)) and game.parts.size() == 2, "one cut makes two")
	t.check(game.slice(Vector2(0, 60), Vector2(100, 60)) and game.parts.size() == 3, "one beside it three")
	t.check(not game.slice(Vector2(0, 0), Vector2(0, 100)) and game.parts.size() == 3, "one across would make six")
	t.check(game.slice(Vector2(0, -90), Vector2(100, -90)) and game.phase == Game.PICK, "four parts, and picking begins")
	var sum := 0
	for part: Dictionary in game.parts:
		sum += part.worth
	t.check(absi(sum - total) <= 2, "nothing of the cake is lost, %d of %d" % [sum, total])
	t.check(game.turn == 1, "the next one picks first")
	t.check(game.take(0) and not game.take(0), "a part is taken once")
	game.take(1)
	game.take(2)
	t.check(game.turn == game.cutter, "whoever cut comes last")
	for i in 60 * 2:
		game.advance(t.DT)
	t.check(game.parts[3].seat == 0 and game.seats.points[0] == game.parts[3].worth, "and gets what is left")
	game.free()
