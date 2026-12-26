extends Node2D
## Short Lines: villages want to visit each other. Draw a line between two of
## them and a little train runs to and fro on it. People change trains by
## themselves until they reach a village with the sign they carry. A short line
## brings its train back sooner. Time stands still while a line is being drawn.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Shapes := preload("res://shared/shapes.gd")
const Signs := preload("res://shared/signs.gd")

const FIELD := Vector2(664, 980)
const LAND := Rect2(46, 70, 500, 780)  # where villages may stand
const SEATS := 3
const BENCH := 6  # people a village has room for
const PATIENCE := 16.0  # seconds a village may be too full
const SPEED := 135.0
const STAY := 0.4
const CHANGE := 150.0  # changing trains feels as long as this much of a ride
const MOST := 14
const NEAR := 62.0  # a finger this close means the village
const APART := 138.0
const CLEAR := 46.0  # a line passes other villages at this distance
const QUICK := [9.0, 18.0]  # seconds for three points and for two
const EXTRA := [30, 100, 220]  # visits before each spare line
const BUILD := 14.0  # seconds between new houses

enum { FINE, SAME, CROSS, BLOCKED, NONE_LEFT, LINKED }

var rng := RandomNumberGenerator.new()
var hud := Hud.new()
var score := 0
var over := false
var time := 0.0
var visits := 0
## Each {at, sign, people, full}; people are {goal, age}.
var villages: Array[Dictionary] = []
## Each {a, b, long, at, way, wait, riders}; `at` runs from 0 at a to `long`.
var lines: Array[Dictionary] = []
var spare := 0
var from := -1  # the village a line is being drawn from
var cursor := 0
var show_cursor := false

var _far: Array = []  # [sign][village] how far to the nearest one with the sign
var _track := Node2D.new()
var _finger := -1
var _point := Vector2.ZERO  # of the finger, in the field
var _dragged := false
var _next := 0.0
var _build := 0.0
var _extra := 0
var _born := PackedFloat32Array()
var _signs: Array = []
var _warned := 0.0
var _font: Font


func _ready() -> void:
	hud.setup(self, "short_lines", "SHORT LINES", "DRAG FROM ONE HOUSE TO ANOTHER")
	Shapes.prepare(self)
	Shapes.prepare(_track)
	_track.show_behind_parent = true
	_track.draw.connect(_draw_track)
	add_child(_track)
	get_viewport().size_changed.connect(_track.queue_redraw)
	_font = hud.title.get_theme_font(&"font")
	restart()


func restart() -> void:
	score = 0
	over = false
	time = 0.0
	visits = 0
	villages.clear()
	lines.clear()
	_born.clear()
	_signs.clear()
	spare = 2
	from = -1
	_finger = -1
	cursor = 0
	_extra = 0
	_next = 1.2
	_build = BUILD
	_warned = 0.0
	var turn := rng.randf_range(-0.5, 0.5)
	for i in 3:
		var at := Vector2(296, 450) + Vector2.from_angle(turn + i * TAU / 3.0) * 170.0
		villages.append({"at": at, "sign": i, "people": [], "full": 0.0})
		_born.append(1.0)
		villages[i].people.append({"goal": (i + 1) % 3, "age": 0.0})
	_changed()
	hud.score(0)
	hud.show_hint("DRAG FROM ONE HOUSE TO ANOTHER", 9999.0)
	refresh()


func spacing() -> float:
	return 2.0 / (1.0 + time / 45.0 + pow(time / 100.0, 2.0))


## Works out again how people get everywhere.
func _changed() -> void:
	_far.clear()
	for sign in Signs.COUNT:
		var far := PackedFloat32Array()
		far.resize(villages.size())
		for i in villages.size():
			far[i] = 0.0 if villages[i].sign == sign else INF
		for round in villages.size():
			var better := false
			for line in lines:
				var cost: float = line.long + CHANGE
				if far[line.b] + cost < far[line.a] - 0.01:
					far[line.a] = far[line.b] + cost
					better = true
				if far[line.a] + cost < far[line.b] - 0.01:
					far[line.b] = far[line.a] + cost
					better = true
			if not better:
				break
		_far.append(far)
	_track.queue_redraw()


func line_between(a: int, b: int) -> int:
	for i in lines.size():
		if lines[i].a == a and lines[i].b == b or lines[i].a == b and lines[i].b == a:
			return i
	return -1


## Whether a line may be drawn there, and if not, why.
func check(a: int, b: int) -> int:
	if a == b:
		return SAME
	if line_between(a, b) >= 0:
		return LINKED
	var one: Vector2 = villages[a].at
	var two: Vector2 = villages[b].at
	for i in villages.size():
		if i != a and i != b and Geometry2D.get_closest_point_to_segment(villages[i].at, one, two).distance_to(villages[i].at) < CLEAR:
			return BLOCKED
	for line in lines:
		if line.a in [a, b] or line.b in [a, b]:
			continue
		if Geometry2D.segment_intersects_segment(one, two, villages[line.a].at, villages[line.b].at) != null:
			return CROSS
	return FINE if spare > 0 else NONE_LEFT


## Draws a line, or takes it up again when it is there already.
func connect_villages(a: int, b: int) -> bool:
	if over or a < 0 or b < 0:
		return false
	match check(a, b):
		FINE:
			spare -= 1
			lines.append({"a": a, "b": b, "long": villages[a].at.distance_to(villages[b].at), "at": 0.0, "way": 1.0, "wait": STAY, "riders": []})
			_changed()
			hud.play("tap", 1.0 + 0.05 * lines.size())
			hud.buzz(15)
			if lines.size() == 1:
				hud.show_hint("People carry the sign they want to visit", 8.0)
			elif lines.size() == 2:
				hud.show_hint("Tap a line to take it up again", 8.0)
			return true
		LINKED:
			take_up(line_between(a, b))
			return true
		CROSS:
			_refuse("Lines cannot cross")
		BLOCKED:
			_refuse("A house is in the way")
		NONE_LEFT:
			_refuse("No line left. Tap one to take it up")
	return false


func _refuse(why: String) -> void:
	hud.play("hit", 1.3)
	hud.buzz()
	hud.show_hint(why, 3.0)


## Everybody on the train gets off at the nearer end.
func take_up(which: int) -> void:
	if over:
		return
	var line := lines[which]
	var end: int = line.a if line.at < line.long / 2.0 else line.b
	villages[end].people.append_array(line.riders)
	lines.remove_at(which)
	spare += 1
	_changed()
	hud.play("tick", 0.7)
	hud.buzz()


func advance(delta: float) -> void:
	if over:
		return
	for i in range(_signs.size() - 1, -1, -1):
		_signs[i].left -= delta
		_signs[i].at.y -= 40.0 * delta
		if _signs[i].left <= 0.0:
			_signs.remove_at(i)
	if from >= 0:
		return  # thinking and drawing cost no time
	time += delta
	for i in _born.size():
		_born[i] = minf(1.0, _born[i] + delta * 3.0)
	_next -= delta
	if _next <= 0.0:
		_next = spacing() * rng.randf_range(0.6, 1.4)
		_somebody()
	_build -= delta
	if _build <= 0.0:
		_build = BUILD
		_new_village()
	for line in lines:
		_drive(line, delta)
	_crowds(delta)


func _somebody() -> void:
	var here := rng.randi_range(0, villages.size() - 1)
	var goals: Array[int] = []
	for village in villages:
		if village.sign != villages[here].sign and not village.sign in goals:
			goals.append(village.sign)
	villages[here].people.append({"goal": goals[rng.randi_range(0, goals.size() - 1)], "age": 0.0})
	hud.play("tick", 1.0 + 0.1 * villages[here].sign)


## Not on a line, not too close to another, and never far from all of them.
func _new_village() -> void:
	if villages.size() >= MOST:
		return
	for tries in 60:
		var at := LAND.position + Vector2(rng.randf(), rng.randf()) * LAND.size
		var least := 9999.0
		for village in villages:
			least = minf(least, at.distance_to(village.at))
		if least < APART or least > 270.0:
			continue
		var clear := true
		for line in lines:
			clear = clear and Geometry2D.get_closest_point_to_segment(at, villages[line.a].at, villages[line.b].at).distance_to(at) > 70.0
		if not clear:
			continue
		var many := villages.size()
		var sign := many if many < Signs.COUNT else rng.randi_range(0, Signs.COUNT - 1)
		villages.append({"at": at, "sign": sign, "people": [], "full": 0.0})
		_born.append(0.0)
		spare += 1
		_changed()
		hud.play("good", 0.8)
		hud.burst(to_screen(at), Color.WHITE, 14)
		hud.show_hint("A new house, and a new line for you", 4.0)
		return


func _drive(line: Dictionary, delta: float) -> void:
	if line.wait > 0.0:
		line.wait -= delta
		var here: int = line.a if line.at <= 0.0 else line.b
		if line.riders.size() < SEATS:
			_board(line, here)
		return
	# Slower near both ends.
	var edge: float = minf(line.at, line.long - line.at)
	line.at += line.way * SPEED * clampf(0.35 + edge / 60.0, 0.35, 1.0) * delta
	for rider in line.riders:
		rider.age += delta
	if line.at <= 0.0 and line.way < 0.0 or line.at >= line.long and line.way > 0.0:
		line.at = clampf(line.at, 0.0, line.long)
		line.way = -line.way
		line.wait = STAY
		_arrive(line, line.a if line.at <= 0.0 else line.b)


## Whether somebody at `here` gets nearer to a sign with this line.
func helps(line: Dictionary, here: int, goal: int) -> bool:
	var other: int = line.b if line.a == here else line.a
	return _far[goal][other] < INF and _far[goal][other] + line.long + CHANGE <= _far[goal][here] + 0.5


func _board(line: Dictionary, here: int) -> void:
	var people: Array = villages[here].people
	var i := 0
	while i < people.size() and line.riders.size() < SEATS:
		if helps(line, here, people[i].goal):
			line.riders.append(people[i])
			people.remove_at(i)
		else:
			i += 1


func _arrive(line: Dictionary, here: int) -> void:
	var village := villages[here]
	var got := 0
	var best := 0
	for rider in line.riders:
		if rider.goal == village.sign:
			var worth := 3 if rider.age < QUICK[0] else 2 if rider.age < QUICK[1] else 1
			got += worth
			best = maxi(best, worth)
			visits += 1
		else:
			village.people.append(rider)
	line.riders.clear()
	if got == 0:
		return
	score += got
	hud.score(score)
	hud.play("good" if got < 8 else "great", 0.75 + 0.05 * minf(got, 12))
	_signs.append({"at": village.at + Vector2(0, -70), "text": "+%d" % got, "left": 0.9})
	if got >= 8:
		hud.burst(to_screen(village.at), Ui.ACCENT, 14)
	if visits >= 4 and visits - got < 4:
		hud.show_hint("Quick trips are worth more", 5.0)
	if _extra < EXTRA.size() and visits >= EXTRA[_extra]:
		_extra += 1
		spare += 1
		hud.play("great", 1.1)
		hud.show_hint("%d visits: a spare line for you" % visits, 5.0)


func _crowds(delta: float) -> void:
	var worst := 0.0
	for village in villages:
		for one in village.people:
			one.age += delta
		if village.people.size() > BENCH:
			village.full += delta
			worst = maxf(worst, village.full)
			if village.full >= PATIENCE:
				over = true
				hud.shake(14)
				hud.play("hit", 0.6)
				hud.finish(score)
				return
		else:
			village.full = maxf(0.0, village.full - delta * 2.0)
	if worst > 0.0 and floorf(worst) != floorf(_warned):
		if _warned == 0.0 or worst < 1.1:
			hud.show_hint("Too many wait at one house! Help them soon", 4.0)
			hud.play("bad", 1.2)
		elif worst > PATIENCE * 0.5:
			hud.play("tick", 0.6 + worst / PATIENCE)
	_warned = worst


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	queue_redraw()


func village_at(point: Vector2) -> int:
	var found := -1
	var least := NEAR
	for i in villages.size():
		var gap: float = villages[i].at.distance_to(point)
		if gap < least:
			least = gap
			found = i
	return found


func _line_at(point: Vector2) -> int:
	var found := -1
	var least := 40.0
	for i in lines.size():
		var gap := Geometry2D.get_closest_point_to_segment(point, villages[lines[i].a].at, villages[lines[i].b].at).distance_to(point)
		if gap < least:
			least = gap
			found = i
	return found


## Drag from house to house, or tap one and then the other.
func press(point: Vector2) -> void:
	var here := village_at(point)
	_point = point
	_dragged = false
	if from >= 0 and here >= 0 and here != from:
		var was := from
		from = -1
		connect_villages(was, here)
	elif from >= 0:
		from = -1
	elif here >= 0:
		from = here
		_dragged = true
		hud.play("tick", 1.2)
	else:
		var line := _line_at(point)
		if line >= 0:
			take_up(line)


func release(point: Vector2) -> void:
	if from < 0 or not _dragged:
		return
	_dragged = false
	var here := village_at(point)
	if here == from:
		return  # a tap: the next tap says where the line goes
	var was := from
	from = -1
	if here >= 0:
		connect_villages(was, here)


func _unhandled_input(event: InputEvent) -> void:
	if over:
		return
	if event is InputEventScreenTouch:
		show_cursor = false
		if event.pressed and _finger == -1:
			_finger = event.index
			press(_to_field(event.position))
		elif not event.pressed and event.index == _finger:
			_finger = -1
			release(_to_field(event.position))
	elif event is InputEventScreenDrag and event.index == _finger:
		_point = _to_field(event.position)
	elif event.is_action_pressed("ui_accept"):
		show_cursor = true
		_dragged = false
		if from < 0:
			from = cursor
			hud.play("tick", 1.2)
		else:
			var was := from
			from = -1
			if was != cursor:
				connect_villages(was, cursor)
	else:
		for way: String in ["ui_left", "ui_right", "ui_up", "ui_down"]:
			if event.is_action_pressed(way, true):
				show_cursor = true
				_step({"ui_left": Vector2.LEFT, "ui_right": Vector2.RIGHT, "ui_up": Vector2.UP, "ui_down": Vector2.DOWN}[way])


## The nearest house that way.
func _step(way: Vector2) -> void:
	var least := INF
	var found := cursor
	for i in villages.size():
		var by: Vector2 = villages[i].at - villages[cursor].at
		var ahead := by.dot(way)
		if i == cursor or ahead < 12.0:
			continue
		var far := ahead + absf(by.dot(way.orthogonal())) * 2.0
		if far < least:
			least = far
			found = i
	cursor = found


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_finger = -1
		from = -1


func _by() -> float:
	return hud.fit(FIELD).size.x / FIELD.x


func to_screen(at: Vector2) -> Vector2:
	return hud.fit(FIELD).position + at * _by()


func _to_field(point: Vector2) -> Vector2:
	return (point - hud.fit(FIELD).position) / _by()


## Two rails on sleepers. Drawn again only when a line comes or goes.
func _draw_track() -> void:
	if lines.is_empty():
		return
	_track.draw_set_transform(hud.fit(FIELD).position, 0.0, Vector2(_by(), _by()))
	var wood := PackedVector2Array()
	var rails := PackedVector2Array()
	for line in lines:
		var a: Vector2 = villages[line.a].at
		var b: Vector2 = villages[line.b].at
		var way := (b - a).normalized()
		var side := way.orthogonal()
		var many := int(line.long / 24.0)
		for i in many:
			var at: Vector2 = a + way * line.long * (i + 0.5) / many
			wood.append(at + side * 17.0)
			wood.append(at - side * 17.0)
		for turn: float in [-8.0, 8.0]:
			rails.append(a + side * turn)
			rails.append(b + side * turn)
	_track.draw_multiline(wood, Color(0.4, 0.4, 0.4), 6.0)
	_track.draw_multiline(rails, Color(0.75, 0.75, 0.75), 4.0)


func _draw() -> void:
	draw_set_transform(hud.fit(FIELD).position, 0.0, Vector2(_by(), _by()))
	if from >= 0:
		_draw_plan()
	elif lines.is_empty():
		# Show the first line with a moving dot.
		var part := fmod(Time.get_ticks_msec() / 1400.0, 1.0)
		var a: Vector2 = villages[0].at
		var b: Vector2 = villages[1].at
		draw_dashed_line(a, b, Ui.ACCENT, 6.0, 18.0)
		Shapes.disc(self, a.lerp(b, part), 20.0, Ui.ACCENT)
	for i in villages.size():
		_draw_village(i)
	for line in lines:
		_draw_train(line)
	# People last, so a train never hides them.
	for village in villages:
		_draw_people(village)
	for sign in _signs:
		var spot: Vector2 = sign.at - Vector2(60, 0)
		draw_string_outline(_font, spot, sign.text, HORIZONTAL_ALIGNMENT_CENTER, 120, 44, 12, Color.BLACK)
		draw_string(_font, spot, sign.text, HORIZONTAL_ALIGNMENT_CENTER, 120, 44, Ui.ACCENT)
	if show_cursor:
		draw_rect(Rect2(villages[cursor].at - Vector2(46, 58), Vector2(92, 98)), Ui.ACCENT, false, 6.0)
	# Lines still in the box.
	for i in mini(spare, 6):
		var spot := Vector2(FIELD.x / 2.0 + (i - (mini(spare, 6) - 1) / 2.0) * 74.0, 950.0)
		draw_line(spot - Vector2(26, 8), spot + Vector2(26, -8), Ui.ACCENT, 5.0)
		draw_line(spot - Vector2(26, -8), spot + Vector2(26, 8), Ui.ACCENT, 5.0)
		for k in 3:
			draw_line(spot + Vector2((k - 1) * 17.0, -14), spot + Vector2((k - 1) * 17.0, 14), Ui.ACCENT, 5.0)
	if spare == 0:
		draw_string(_font, Vector2(0, 960), "No spare line", HORIZONTAL_ALIGNMENT_CENTER, FIELD.x, 28, Color(0.6, 0.6, 0.6))
	draw_set_transform(Vector2.ZERO)


func _draw_plan() -> void:
	var a: Vector2 = villages[from].at
	Shapes.ring(self, a, 60.0, 0.1, Ui.ACCENT)
	var to := cursor if show_cursor else village_at(_point)
	var b: Vector2 = villages[to].at if to >= 0 else _point
	if to == from or not _dragged and not show_cursor:
		return
	if to < 0 or check(from, to) in [FINE, LINKED]:
		draw_line(a, b, Ui.ACCENT, 12.0)
		if to >= 0:
			Shapes.ring(self, b, 60.0, 0.1, Ui.ACCENT)
	else:
		draw_dashed_line(a, b, Color(0.6, 0.6, 0.6), 8.0, 20.0)
		var middle := (a + b) / 2.0
		for turn: float in [-1.0, 1.0]:
			draw_line(middle + Vector2(-22, -22 * turn), middle + Vector2(22, 22 * turn), Color.WHITE, 10.0)


func _draw_village(i: int) -> void:
	var village := villages[i]
	var at: Vector2 = village.at
	var size: float = _born[i]
	var side := 31.0 * size
	var ink := Color.WHITE
	if village.full > 0.0 and fmod(village.full, 0.5) > 0.3:
		ink = Color(0.55, 0.55, 0.55)
	draw_rect(Rect2(at.x - side - 5.0, at.y - side - 5.0, side * 2.0 + 10.0, side * 2.0 + 10.0), Color.BLACK)
	draw_primitive(PackedVector2Array([at + Vector2(-side - 16.0, -side + 4.0), at + Vector2(0, -side - 34.0 * size), at + Vector2(side + 16.0, -side + 4.0)]), PackedColorArray([Color.BLACK, Color.BLACK, Color.BLACK]), PackedVector2Array())
	draw_rect(Rect2(at.x - side, at.y - side, side * 2.0, side * 2.0), ink)
	draw_primitive(PackedVector2Array([at + Vector2(-side - 8.0, -side), at + Vector2(0, -side - 26.0 * size), at + Vector2(side + 8.0, -side)]), PackedColorArray([ink, ink, ink]), PackedVector2Array())
	Signs.draw(self, village.sign, at, 22.0 * size, Color.BLACK)
	if village.full > 0.0:
		# How much longer they stand it.
		var left: float = 1.0 - village.full / PATIENCE
		draw_rect(Rect2(at.x - 38.0, at.y + 38.0, 76.0, 14.0), Color.BLACK)
		draw_rect(Rect2(at.x - 36.0, at.y + 40.0, 72.0, 10.0), Color(0.3, 0.3, 0.3))
		draw_rect(Rect2(at.x - 36.0, at.y + 40.0, 72.0 * left, 10.0), Color.WHITE)


## Beside the house, three to a row: a head over the sign they want to visit.
func _draw_people(village: Dictionary) -> void:
	for i in mini(village.people.size(), 12):
		var spot: Vector2 = village.at + Vector2(53 + (i % 3) * 29, -14 + (i / 3) * 37)
		draw_rect(Rect2(spot.x - 14.0, spot.y - 19.0, 28.0, 34.0), Color.BLACK)
		Shapes.disc(self, spot + Vector2(0, -13), 5.5, Color.WHITE)
		Signs.draw(self, village.people[i].goal, spot + Vector2(0, 4), 12.5, Color.WHITE)


func _draw_train(line: Dictionary) -> void:
	var a: Vector2 = villages[line.a].at
	var b: Vector2 = villages[line.b].at
	var part: float = lerpf(62.0, line.long - 62.0, line.at / line.long) / line.long
	var spot := a.lerp(b, part)
	var by := _by()
	draw_set_transform(to_screen(spot), (b - a).angle() + (PI if line.way < 0.0 else 0.0), Vector2(by, by))
	draw_rect(Rect2(-36, -21, 72, 42), Color.BLACK)
	draw_rect(Rect2(-31, -16, 56, 32), Ui.ACCENT)
	draw_primitive(PackedVector2Array([Vector2(25, -16), Vector2(35, 0), Vector2(25, 16)]), PackedColorArray([Ui.ACCENT, Ui.ACCENT, Ui.ACCENT]), PackedVector2Array())
	for i in SEATS:
		Shapes.disc(self, Vector2(-21 + i * 12.5, 0), 5.5, Color.BLACK)
		if i < line.riders.size():
			Shapes.disc(self, Vector2(-21 + i * 12.5, 0), 4.5, Color.WHITE)
	draw_set_transform(hud.fit(FIELD).position, 0.0, Vector2(by, by))
