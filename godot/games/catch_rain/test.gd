extends RefCounted

const Game := preload("res://games/catch_rain/catch_rain.gd")

## Seconds to choose and point, and how far off the finger lands.
const THINK := {"10": 0.75, "20": 0.42, "24": 0.42, "50": 0.6}
const OFF := {"10": 34.0, "20": 19.0, "24": 19.0, "50": 25.0}

var person: RefCounted
var greedy := true  # looks for a place that catches several
var mash := false
var _rng := RandomNumberGenerator.new()
var _wait := 0.8
var _goal := {}


func _init() -> void:
	_rng.seed = 8


## Chooses a rock, waits for the moment if two will meet, then taps ahead of it.
func step(game: Node) -> void:
	_wait -= 1.0 / 60
	if mash:
		if _wait <= 0.0:
			_wait = 0.12
			game.tap(Vector2(_rng.randf_range(0, 664), _rng.randf_range(100, 800)))
	elif not _goal.is_empty():
		_goal.left -= 1.0 / 60
		if _goal.left <= 0.0:
			game.tap(_goal.at)
			_goal = {}
			_wait = 0.1 if person == null else THINK[person.age] * _rng.randf_range(0.6, 1.2)
	elif _wait <= 0.0 and game.free_umbrellas() > 0:
		_goal = _choose(game)
	game.advance(1.0 / 60)


func _where(rock: Dictionary, time: float) -> Vector2:
	var up: float = maxf(0.0, (rock.fall - rock.by.y) / 420.0)
	return rock.at + Vector2(rock.by.x * time, rock.fall * time - 210.0 * minf(up, time) * (2.0 * up - minf(up, time)) / 1.0)


func _choose(game: Node) -> Dictionary:
	var open: Array = []
	for rock in game.rocks:
		var held := false
		for one in game.umbrellas:
			for k in 6:
				var time: float = maxf(0.0, one.wait) + k * 0.2
				held = held or time < maxf(0.0, one.wait) + one.left and _where(rock, time).distance_to(one.at) < Game.REACH * 0.85
		if not held and rock.at.y > -20.0:
			open.append(rock)
	var best := -99.0
	var found := {}
	var least := 0.15 if person == null else 0.3
	for rock in open:
		for k in 7 if greedy else 1:
			var wait: float = least + k * 0.25
			var at := _where(rock, wait + Game.DELAY + 0.25)
			if at.y > Game.LOWEST:
				break
			if at.y < Game.HIGHEST:
				continue
			var worth := 0.0
			for other in open:
				if _where(other, wait + Game.DELAY + 0.2).distance_to(at) < Game.REACH * 0.75 or _where(other, wait + Game.DELAY + 0.7).distance_to(at) < Game.REACH * 0.75:
					worth += 1.0
			worth = worth * worth + at.y / 320.0 - k * 0.35
			if worth > best:
				best = worth
				found = {"at": at, "left": wait}
	if not found.is_empty() and person:
		found.at += Vector2(_rng.randfn(), _rng.randfn()) * OFF[person.age]
		if person.slips():
			found.at += Vector2(_rng.randf_range(-150, 150), -80)
	return found


func pose(game: Node) -> void:
	for frame in 60 * 200:
		step(game)
		if game.wave >= 4 and game.rocks.size() >= 4 and game.umbrellas.any(func(one: Dictionary) -> bool: return one.wait <= 0.0 and one.left > 0.7 and one.at.y > 380.0 and one.at.y < 600.0):
			break


func run(t: RefCounted) -> void:
	for number in 4:
		var game: Node = t.play("catch_rain", number, 60.0)
		t.check(not game.over and game.wave >= 4, "good hands keep the tents, wave %d in run %d" % [game.wave, number])
		game.free()
	var lost := 0
	for number in 4:
		var game: Node = t.open("catch_rain", number)
		var bot: RefCounted = get_script().new()
		bot.mash = true
		bot._rng.seed = number
		for frame in 60 * 170:
			bot.step(game)
		lost += int(game.over)
		game.free()
	t.check(lost == 4, "tapping anywhere loses, %d of 4" % lost)

	var game: Node = t.open("catch_rain", 1)
	game._plan.clear()
	game.rocks.clear()
	game.rocks.append({"at": Vector2(300, 200), "by": Vector2(0, 200), "fall": 200.0, "big": false, "free": 0.0})
	game.tap(Vector2(300, 200))
	for i in 30:
		game.advance(t.DT)
	t.check(game.rocks.size() == 1, "an umbrella needs a moment to open")
	game.restart()
	game._plan.clear()
	for x: float in [260.0, 300.0, 340.0]:
		game.rocks.append({"at": Vector2(x, 200), "by": Vector2(0, 200), "fall": 200.0, "big": false, "free": 0.0})
	game.tap(Vector2(300, 200 + 200.0 * 0.85))
	for i in 90:
		game.advance(t.DT)
		if game.rocks.is_empty():
			break
	t.check(game.score >= 9, "three with one umbrella are worth nine, got %d" % game.score)

	game.restart()
	game._plan.clear()
	game.rocks.append({"at": Vector2(300, 400), "by": Vector2(0, 200), "fall": 200.0, "big": true, "free": 0.0})
	game.tap(Vector2(300, 540))
	for i in 60:
		game.advance(t.DT)
	t.check(game.rocks.size() == 2, "a big rock breaks in two")
	for i in 4:
		game.tap(Vector2(100, 100))
	t.check(game.umbrellas.size() == Game.STOCK, "no more than three umbrellas")

	game.restart()
	game._plan.clear()
	for i in Game.TENTS:
		game.rocks.append({"at": Vector2(Game.tent_at(i).x, 850), "by": Vector2(0, 200), "fall": 200.0, "big": false, "free": 0.0})
	for i in 40:
		game.advance(t.DT)
	t.check(game.over and game.hud.is_open(), "no tents, no game")
	game.hud._close_panel(true)

	# Every rock starts on the screen and comes down on it.
	var inside := true
	for number in range(1, 30):
		game.wave = number
		game._make_wave()
		for rock in game._plan:
			inside = inside and rock.from.x >= 19.0 and rock.from.x <= Game.FIELD.x - 19.0 and rock.by.y > 50.0
	t.check(inside, "rocks start on the screen")

	game.restart()
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = game.to_screen(Vector2(200, 300))
	game._unhandled_input(touch)
	t.check(game.umbrellas.size() == 1 and game.umbrellas[0].at.distance_to(Vector2(200, 300)) < 1.0, "a finger opens an umbrella there")
	game.advance(0.5, Vector2(-200, 0))
	var press := InputEventAction.new()
	press.action = "ui_accept"
	press.pressed = true
	game._unhandled_input(press)
	t.check(game.umbrellas.size() == 2 and game.umbrellas[1].at.distance_to(Vector2(232, 400)) < 1.0, "the keys aim and open")
	game.free()
