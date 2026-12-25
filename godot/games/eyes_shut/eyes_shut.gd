extends Node2D
## Eyes Shut: one person shuts their eyes and drags through a maze while the
## team calls out the way. Touching a wall buzzes and costs a second.
## Four or more people play as two teams, three people play together.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Shapes := preload("res://shared/shapes.gd")
const Pass := preload("res://shared/pass.gd")
const Words := preload("res://shared/words.gd")

const LIMIT := 45.0
const GOAL := 2  # rounds to win
const ALONE := 3  # drives when three play together
const RADIUS := 0.17  # of the dot, in cells
const COST := 1.0
const AGAIN := 0.6  # seconds before the same wall costs again
const KEYS := 2.4  # cells a second
const SIZES := [Vector2i(4, 5), Vector2i(5, 6), Vector2i(5, 7)]
const WAYS := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]

enum Phase { NONE, WAIT, DRIVE, END }

var rng := RandomNumberGenerator.new()
var phase := Phase.NONE
var drive := 0  # drives begun, counting from 0
var driver := 0
var size := Vector2i(4, 5)
var open := {}  # [cell, way] pairs that can be passed
var at := Vector2.ZERO  # in cells
var start := Vector2i.ZERO
var goal := Vector2i.ZERO
var touches := 0
var results: Array[float] = []  # seconds of each drive, more than LIMIT if stuck

var hud := Hud.new()
var pass_round := Pass.new()
var _maze := Node2D.new()
var _trail := PackedVector2Array()
var _sore := 0.0
var _finger := -1
var _pull := Vector2.ZERO  # finger movement since the last frame, in cells
var _room := Rect2()
var _shown := false


func _ready() -> void:
	hud.setup(self, "eyes_shut", "EYES SHUT", "NO PEEKING. LISTEN TO YOUR TEAM")
	Shapes.prepare(self)
	_maze.draw.connect(_draw_maze)
	add_child(_maze)
	pass_round.setup(hud, "One shuts their eyes and drags\nThe team calls the way\nWalls cost a second", 3, 4)
	pass_round.started.connect(_begin)
	pass_round.time_up.connect(func() -> void: _stop(false))
	restart()


func restart() -> void:
	phase = Phase.NONE
	_finger = -1
	pass_round.lobby()
	refresh()


func in_teams() -> bool:
	return pass_round.teams


func _begin() -> void:
	drive = 0
	results.clear()
	_next()


## The teams take turns, and so does everyone within a team.
func _next() -> void:
	var team := drive % 2
	if in_teams():
		var members := (pass_round.people + 1 - team) / 2
		driver = drive / 2 % members * 2 + team
	else:
		driver = drive % pass_round.people
	size = SIZES[mini((drive / 2) if in_teams() else drive, SIZES.size() - 1)]
	build()
	phase = Phase.NONE
	hud.message.text = "%s %d - %d %s" % ["Odd", pass_round.points[0], pass_round.points[1], "Even"] if in_teams() else "Maze %d of %d" % [drive + 1, ALONE]
	pass_round.say("Player %d" % (driver + 1), "Shut your eyes and take the device.\n%s" % (
		"%s call the way" % Pass.TEAMS[team] if in_teams() else "The others call the way"), driver)
	pass_round.offer("", [["Eyes are shut", _wait, Ui.Kind.ACCENT]])


func _wait() -> void:
	pass_round.say("")
	pass_round.offer("", [])
	phase = Phase.WAIT
	hud.message.text = "Drag anywhere"
	hud.play("open")
	_maze.queue_redraw()


## Mazes of one size are equally long, so that no team gets the easy one.
func build() -> void:
	var wanted := size.x + size.y + 1
	for attempt in 60:
		_carve()
		var steps := route(start).size() - 1
		if steps >= wanted and steps <= wanted + 3:
			break
	at = Vector2(start) + Vector2(0.5, 0.5)
	touches = 0
	_trail = PackedVector2Array([at])
	_pull = Vector2.ZERO
	_sore = 0.0
	_finger = -1


func _carve() -> void:
	open.clear()
	start = Vector2i(rng.randi_range(0, size.x - 1), size.y - 1)
	goal = Vector2i(rng.randi_range(0, size.x - 1), 0)
	var seen := {start: true}
	var path: Array[Vector2i] = [start]
	while not path.is_empty():
		var here: Vector2i = path[-1]
		var ways := WAYS.filter(func(way: Vector2i) -> bool: return _inside(here + way) and not seen.has(here + way))
		if ways.is_empty():
			path.pop_back()
			continue
		var way: Vector2i = ways[rng.randi_range(0, ways.size() - 1)]
		_link(here, way)
		seen[here + way] = true
		path.append(here + way)
	# A few more gaps, so a wrong turn is not always a dead end.
	for i in size.x:
		var cell := Vector2i(rng.randi_range(0, size.x - 1), rng.randi_range(0, size.y - 1))
		var way: Vector2i = WAYS[rng.randi_range(0, 3)]
		if _inside(cell + way):
			_link(cell, way)


func _inside(cell: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, size).has_point(cell)


func _link(cell: Vector2i, way: Vector2i) -> void:
	open[[cell, way]] = true
	open[[cell + way, -way]] = true


## The shortest way to the exit, as cells beginning with this one.
func route(from: Vector2i) -> Array[Vector2i]:
	var back := {goal: goal}
	var queue: Array[Vector2i] = [goal]
	while not queue.is_empty():
		var here: Vector2i = queue.pop_front()
		if here == from:
			break
		for way in WAYS:
			if open.has([here, way]) and not back.has(here + way):
				back[here + way] = here
				queue.append(here + way)
	var path: Array[Vector2i] = [from]
	while path[-1] != goal:
		path.append(back[path[-1]])
	return path


## `by` is how far the finger moved, in cells.
func advance(delta: float, by := Vector2.ZERO) -> void:
	if hud.is_open():
		return
	pass_round.advance(delta)
	_sore = maxf(0.0, _sore - delta)
	if phase == Phase.WAIT and by != Vector2.ZERO:
		phase = Phase.DRIVE
		hud.message.text = Pass.TEAMS[drive % 2] if in_teams() else "Player %d drives" % (driver + 1)
		pass_round.clock(LIMIT)
	if phase != Phase.DRIVE:
		return
	var steps := ceili(by.length() / 0.1)
	for i in steps:
		_move(by / steps)
	if by != Vector2.ZERO and _trail[-1].distance_to(at) > 0.12:
		_trail.append(at)
	if at.distance_to(Vector2(goal) + Vector2(0.5, 0.5)) < 0.4:
		_stop(true)


func _move(by: Vector2) -> void:
	var cell := Vector2i(at.floor())
	var to := at + by
	var hit := false
	for way in WAYS:
		if open.has([cell, way]):
			continue
		var axis := 0 if way.x != 0 else 1
		var edge: float = cell[axis] + (1.0 - RADIUS if way[axis] > 0 else RADIUS)
		if (to[axis] - edge) * way[axis] > 0.0:
			hit = hit or by[axis] * way[axis] > 0.02
			to[axis] = edge
	# Through a gap only one way at a time, so no corner can be cut.
	if floorf(to.x) != cell.x and floorf(to.y) != cell.y:
		to.y = at.y
	at = to
	if hit and _sore <= 0.0:
		touches += 1
		pass_round.time_left = maxf(0.01, pass_round.time_left - COST)
		hud.play("hit", 0.8)
		hud.buzz(120)
		hud.shake(6)
	if hit:
		_sore = AGAIN


func _stop(out: bool) -> void:
	if phase != Phase.DRIVE:
		return
	phase = Phase.END
	_finger = -1
	# Those who are stuck are ranked by how far they still had to go.
	var time := LIMIT - pass_round.time_left if out else LIMIT + route(Vector2i(at.floor())).size()
	results.append(time)
	pass_round.stop_clock()
	hud.play("win" if out else "bad")
	hud.buzz(60)
	if out:
		hud.burst(_spot(Vector2(goal) + Vector2(0.5, 0.5)), Ui.ACCENT, 30)
	hud.message.text = "Out! %.1f s" % time if out else "Time is up"
	drive += 1
	var line := "Open your eyes. %d wall%s touched" % [touches, "" if touches == 1 else "s"]
	var last := drive == ALONE
	if in_teams():
		last = false
		if drive % 2 == 0:
			var team := int(results[-1] < results[-2])
			pass_round.score(team, 1)
			line += ". Round to %s" % Pass.TEAMS[team].to_lower()
			last = pass_round.points.max() == GOAL
	pass_round.offer(line, [["Finish" if last else "Next", _finish if last else _next, Ui.Kind.ACCENT]])


func _finish() -> void:
	if in_teams():
		pass_round.finish()
		return
	var out := results.filter(func(time: float) -> bool: return time <= LIMIT).size()
	pass_round.played()
	hud.finish_match("All got out" if out == ALONE else "%d of %d got out" % [out, ALONE],
		"   ".join(results.map(func(time: float) -> String: return "%.1f s" % time if time <= LIMIT else "stuck")))


func _process(delta: float) -> void:
	var dt := minf(delta, 0.033)
	var by := _pull + Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down") * KEYS * dt
	_pull = Vector2.ZERO
	advance(dt, by)
	refresh()


## The finger may start anywhere and be lifted: only its movement counts.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and _finger < 0:
			_finger = event.index
		elif not event.pressed and event.index == _finger:
			_finger = -1
	elif event is InputEventScreenDrag and event.index == _finger and phase in [Phase.WAIT, Phase.DRIVE]:
		_pull += event.relative / _cell()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_finger = -1


func refresh() -> void:
	var room := pass_round.room()
	if room != _room:
		_room = room
		_maze.queue_redraw()
	_maze.visible = phase >= Phase.WAIT and not pass_round.covering and not pass_round.waiting
	if phase != Phase.NONE or _shown:
		_shown = phase != Phase.NONE
		queue_redraw()


func _cell() -> float:
	return minf(_room.size.x / size.x, (_room.size.y - 8.0) / size.y)


func _spot(cell: Vector2) -> Vector2:
	return _room.get_center() + (cell - Vector2(size) / 2.0) * _cell()


func _draw_maze() -> void:
	for y in size.y:
		for x in size.x:
			var cell := Vector2i(x, y)
			for way in WAYS:
				if open.has([cell, way]) or ((way == Vector2i.LEFT or way == Vector2i.UP) and _inside(cell + way)):
					continue
				var middle := Vector2(cell) + Vector2(0.5, 0.5) + Vector2(way) * 0.5
				var along := Vector2(way).orthogonal() * 0.5
				var stick := Vector2(way).orthogonal().abs() * 5.0
				var from := _spot(middle - along)
				var to := _spot(middle + along)
				_maze.draw_rect(Rect2(from.min(to) - stick - Vector2(way).abs() * 5.0, (from - to).abs() + stick * 2.0 + Vector2(way).abs() * 10.0), Color.WHITE)


func _draw() -> void:
	if phase == Phase.NONE or pass_round.covering or pass_round.waiting:
		return
	var by := _cell()
	var exit := _spot(Vector2(goal) + Vector2(0.5, 0.5))
	Shapes.ring(self, exit, by * 0.32, 0.3, Ui.ACCENT)
	if _trail.size() > 1:
		draw_set_transform(_spot(Vector2.ZERO), 0.0, Vector2(by, by))
		draw_polyline(_trail, Ui.DIM, 0.09)
		draw_set_transform(Vector2.ZERO)
	var spot := _spot(at)
	Shapes.disc(self, spot, by * RADIUS, Ui.ACCENT)
	if _sore > AGAIN - 0.3:
		Shapes.ring(self, spot, by * (RADIUS + 0.12), 0.25, Color.WHITE)
