extends RefCounted
## Whole matches of a one-button game for four seats, for its test.gd: people of
## given ages, somebody hammering the button, nobody at all. The game needs
## `thumbs` (one per seat), and wish(seat, delta): should the button be down now?

const Person := preload("res://tests/person.gd")
const Save := preload("res://shared/save.gd")

var id := ""
var how := "good"
var ages: Array = ["24"]  # of the people, from the first seat on
var dt := 1.0 / 60

var _beat := 0.0


func step(game: Node) -> void:
	var seats: Control = game.seats
	if seats.waiting:
		for seat in 4:
			seats.human[seat] = seat < ages.size()
		seats.start()
		for seat in ages.size():
			game.thumbs[seat].person(Person.AGES[ages[seat]])
	_beat += dt
	for seat in 4:
		if not seats.human[seat]:
			continue
		var want := false
		match how:
			"good":
				want = game.wish(seat, dt)
			"mad":
				want = fmod(_beat, 0.16) < 0.08
			"hold":
				want = fmod(_beat, 20.0) > 0.1
		if want and not seats.held[seat]:
			seats._press(seat)
		elif not want and seats.held[seat]:
			seats._release(seat)
	game.advance(dt)


## Plays one match: {ended, seconds, points, share (of the win, per seat)}.
func whole(t: RefCounted, number: int, way := "good", whose: Array = ["24"], wins := 0) -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	if wins > 0:
		Save.submit(id, wins)
	how = way
	ages = whose
	_beat = 0.0
	var game: Node = t.open(id, number * 7919)
	var time := 0.0
	while time < 400.0 and not game.hud.is_open():
		step(game)
		time += dt
	var points: Array = game.seats.points.duplicate()
	var top: int = points.max()
	var found := {"ended": game.hud.is_open(), "seconds": time, "points": points, "share": points.map(
		func(p: int) -> float: return 1.0 / points.count(top) if p == top else 0.0)}
	if "facts" in game:
		found.facts = game.facts
	game.free()
	return found


## Many matches: the share of wins per seat, then the middle and longest time.
func many(t: RefCounted, count: int, way := "good", whose: Array = ["24"], wins := 0, from := 1) -> Dictionary:
	var share := [0.0, 0.0, 0.0, 0.0]
	var times: Array[float] = []
	for number in count:
		var one := whole(t, from + number, way, whose, wins)
		t.check(one.ended, "%s match %d ends" % [way, from + number])
		times.append(one.seconds)
		for seat in 4:
			share[seat] += one.share[seat] / count
	times.sort()
	return {"share": share, "middle": times[count / 2], "longest": times[-1]}


## Four fingers through the real door: touch events at the four corners.
func fingers(t: RefCounted, game: Node) -> void:
	var seats: Control = game.seats
	seats.human.fill(true)
	seats.start()
	for down in [true, false]:
		for seat in 4:
			var touch := InputEventScreenTouch.new()
			touch.index = seat
			touch.position = seats.corner(seat)
			touch.pressed = down
			seats._unhandled_input(touch)
		t.check(seats.held.count(down) == 4, "four fingers at once, %s" % ("down" if down else "up"))
	for down in [true, false]:
		for seat in 4:
			var key := InputEventKey.new()
			key.physical_keycode = seats.KEYS[seat]
			key.pressed = down
			seats._unhandled_input(key)
		t.check(seats.held.count(down) == 4, "four keys at once, %s" % ("down" if down else "up"))
