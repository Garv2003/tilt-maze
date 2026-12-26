extends Node2D
## Bubble Shooter: three or more of a kind that touch pop, and whatever hung
## from them falls. Shots that pop nothing bring the ceiling down.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Save := preload("res://shared/save.gd")
const Shapes := preload("res://shared/shapes.gd")
const Marbles := preload("res://games/bubble_shooter/marbles.gd")

const FIELD := Vector2(664, 980)
const COLUMNS := 10  # one fewer in every second row
const RADIUS := 33.2
const HIGH := 57.5  # from row to row
const ROWS := 13  # a bubble in the row after these ends the try
const GUN := Vector2(332, 886)
const SPARE := Vector2(150, 906)
const TOUCH := 1.72  # two bubbles meet at this many radii, so gaps are generous
const SPEED := 1900.0
const FLATTEST := 0.16  # radians above level
const NONE := -1

var rng := RandomNumberGenerator.new()
var level := 1
## Vector2i(column, row) -> kind
var board := {}
var ceiling := 0  # rows it has come down
var loaded := 0
var spare := 0
var chances := 0  # shots without a pop until the ceiling comes down
var over := false
var angle := -PI / 2.0
var aiming := false
var flying := false

var hud := Hud.new()
var _wall := Node2D.new()
var _path := PackedVector2Array()
var _goal := Vector2i.ZERO
var _flown := 0.0
var _falls: Array = []  # [place, speed, kind, seconds before it goes, pops]
var _slide := 0.0
var _finger := -1
var _failed := 0
var _held := 0.0
var _changed := true
var _traced := INF  # the angle _path was worked out for


func _ready() -> void:
	hud.setup(self, "bubble_shooter", "BUBBLE SHOOTER", "DRAG TO AIM, LET GO TO SHOOT")
	Shapes.prepare(self)
	Shapes.prepare(_wall)
	_wall.show_behind_parent = true
	_wall.draw.connect(_draw_wall)
	add_child(_wall)
	get_viewport().size_changed.connect(_all_changed)
	hud.next.connect(func() -> void:
		_failed = 0
		deal(level + 1))
	level = Save.best("bubble_shooter") + 1
	restart()


func restart() -> void:
	deal(level)


func kinds() -> int:
	return 3 if level <= 3 else 4 if level <= 9 else 5 if level <= 23 else 6


## Shots without a pop before the ceiling comes down. A lost try gives one more.
func patience() -> int:
	return maxi(6 - floori(level / 12.0), 4) + mini(_failed, 4)


func deal(number: int) -> void:
	level = number
	board = build(level, kinds())
	ceiling = 0
	chances = patience()
	over = false
	flying = false
	aiming = false
	angle = -PI / 2.0
	_falls.clear()
	_slide = 0.0
	loaded = _pick()
	spare = _pick()
	hud.title.text = "LEVEL %d" % level
	hud.score(board.size())
	hud.show_hint("DRAG TO AIM, LET GO TO SHOOT", 99.0)
	_all_changed()


static func wide(row: int) -> int:
	return COLUMNS - posmod(row, 2)


## Bubbles in patches of a kind, hung from the ceiling.
static func build(number: int, many: int) -> Dictionary:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash("bubbles %d" % number)
	var made := {}
	var rows := mini(5 + floori(number / 4.0), 9)
	var alike := maxf(0.6 - number * 0.018, 0.3)
	var holes := 0.0 if number < 5 else dice.randf_range(0.0, 0.22)
	for row in rows:
		for column in wide(row):
			if row > 0 and dice.randf() < holes:
				continue
			var kind := dice.randi_range(0, many - 1)
			if dice.randf() < alike:
				var near := around(Vector2i(column, row)).filter(func(cell: Vector2i) -> bool: return made.has(cell))
				if not near.is_empty():
					kind = made[near[dice.randi_range(0, near.size() - 1)]]
			made[Vector2i(column, row)] = kind
	for cell: Vector2i in loose(made):
		made.erase(cell)
	return made


static func around(cell: Vector2i) -> Array[Vector2i]:
	var lean := 0 if posmod(cell.y, 2) == 1 else -1
	return [cell + Vector2i(-1, 0), cell + Vector2i(1, 0),
		cell + Vector2i(lean, -1), cell + Vector2i(lean + 1, -1),
		cell + Vector2i(lean, 1), cell + Vector2i(lean + 1, 1)]


## Bubbles of one kind that hang together with this one.
static func group(all: Dictionary, from: Vector2i) -> Array[Vector2i]:
	var found: Array[Vector2i] = [from]
	var i := 0
	while i < found.size():
		for near in around(found[i]):
			if all.get(near, NONE) == all[from] and near not in found:
				found.append(near)
		i += 1
	return found


## Bubbles no longer held by the ceiling.
static func loose(all: Dictionary) -> Array[Vector2i]:
	var held := {}
	var queue: Array[Vector2i] = []
	for column in COLUMNS:
		if all.has(Vector2i(column, 0)):
			queue.append(Vector2i(column, 0))
			held[Vector2i(column, 0)] = true
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		for near in around(cell):
			if all.has(near) and not held.has(near):
				held[near] = true
				queue.append(near)
	var free: Array[Vector2i] = []
	for cell: Vector2i in all:
		if not held.has(cell):
			free.append(cell)
	return free


func place(cell: Vector2i) -> Vector2:
	return Vector2((cell.x * 2 + 1 + posmod(cell.y, 2)) * RADIUS, (cell.y + ceiling) * HIGH + RADIUS)


## A kind that is still on the board, so every bubble can be of use.
func _pick() -> int:
	var all := board.values()
	return all[rng.randi_range(0, all.size() - 1)] if not all.is_empty() else 0


## Follows a shot: the corners of its way, and the cell it comes to rest in.
func trace(way_angle: float) -> Array:
	var points := PackedVector2Array([GUN])
	var at := GUN
	var way := Vector2.from_angle(way_angle)
	var top := ceiling * HIGH + RADIUS
	for i in 700:
		at += way * 9.0
		if at.x < RADIUS or at.x > FIELD.x - RADIUS:
			at.x = clampf(at.x, RADIUS, FIELD.x - RADIUS)
			way.x = -way.x
			points.append(at)
		if at.y <= top or _touches(at):
			break
	points.append(at)
	return [points, _nearest(at)]


func _touches(at: Vector2) -> bool:
	var row := roundi((at.y - RADIUS) / HIGH) - ceiling
	for y in range(row - 1, row + 2):
		var column := roundi((at.x / RADIUS - 1.0 - posmod(y, 2)) / 2.0)
		for x in range(column - 1, column + 2):
			var cell := Vector2i(x, y)
			if board.has(cell) and place(cell).distance_squared_to(at) < RADIUS * RADIUS * TOUCH * TOUCH:
				return true
	return false


## The free cell nearest to a place, held by the ceiling or another bubble.
func _nearest(at: Vector2) -> Vector2i:
	var best := Vector2i.ZERO
	var least := INF
	var row := roundi((at.y - RADIUS) / HIGH) - ceiling
	for y in range(maxi(0, row - 1), maxi(0, row) + 2):
		for x in wide(y):
			var cell := Vector2i(x, y)
			var far := place(cell).distance_squared_to(at)
			if far >= least or board.has(cell):
				continue
			if y == 0 or around(cell).any(func(near: Vector2i) -> bool: return board.has(near)):
				least = far
				best = cell
	return best


func can_shoot() -> bool:
	return not flying and not over


func aim(way_angle: float) -> void:
	angle = clampf(way_angle, -PI + FLATTEST, -FLATTEST)
	aiming = true
	_changed = true


func shoot() -> void:
	if not can_shoot():
		return
	var way := trace(angle)
	_path = way[0]
	_goal = way[1]
	_flown = 0.0
	flying = true
	aiming = false
	hud.play("whoosh", 1.2)
	hud.show_hint("", 0.0)
	_changed = true


func swap() -> void:
	if not can_shoot() or loaded == spare:
		return
	var kept := loaded
	loaded = spare
	spare = kept
	hud.play("tap")
	_changed = true


func advance(delta: float) -> void:
	if _slide > 0.0:
		_slide = maxf(0.0, _slide - delta * 5.0)
		_all_changed()
	for i in range(_falls.size() - 1, -1, -1):
		var fall: Array = _falls[i]
		_changed = true
		fall[3] -= delta
		if fall[3] > 0.0:
			continue
		if fall[4]:
			if fall[3] < -0.12:
				_falls.remove_at(i)
		else:
			fall[1] += Vector2(0, 2600.0 * delta)
			fall[0] += fall[1] * delta
			if fall[0].y > FIELD.y + 40.0:
				_falls.remove_at(i)
	if not flying:
		return
	_changed = true
	_flown += SPEED * delta
	if _flown >= _length():
		_land()


func _length() -> float:
	var far := 0.0
	for i in range(1, _path.size()):
		far += _path[i].distance_to(_path[i - 1])
	return far


func _flying_at() -> Vector2:
	var left := _flown
	for i in range(1, _path.size()):
		var leg := _path[i].distance_to(_path[i - 1])
		if left <= leg:
			return _path[i - 1].lerp(_path[i], left / maxf(leg, 0.01))
		left -= leg
	return _path[-1]


func _land() -> void:
	flying = false
	board[_goal] = loaded
	var alike := group(board, _goal)
	if alike.size() >= 3:
		_pop(alike)
	else:
		hud.play("tick")
		hud.buzz()
		chances -= 1
		if chances <= 0:
			_lower()
	loaded = spare
	spare = _pick()
	# What is no longer on the board would be of no use.
	if not board.is_empty() and loaded not in board.values():
		loaded = _pick()
	hud.score(board.size())
	_all_changed()
	if board.is_empty():
		over = true
		hud.shake(8)
		hud.burst(to_screen(Vector2(332, 300)), Ui.ACCENT, 40)
		hud.cleared(level, "CLEARED", "First try" if _failed == 0 else "")
		return
	for cell: Vector2i in board:
		if cell.y + ceiling >= ROWS:
			over = true
			_failed += 1
			hud.shake(8)
			hud.finish_match("Too low", "%d left. The ceiling waits longer next time" % board.size(), true)
			return


func _pop(alike: Array[Vector2i]) -> void:
	for i in alike.size():
		_falls.append([place(alike[i]), Vector2.ZERO, board[alike[i]], i * 0.03, true])
		board.erase(alike[i])
	var free := loose(board)
	for cell in free:
		_falls.append([place(cell), Vector2(rng.randf_range(-60, 60), rng.randf_range(-120, 0)), board[cell], 0.12, false])
		board.erase(cell)
	var many := alike.size() + free.size()
	hud.play("great" if many >= 6 else "good", minf(0.9 + many * 0.04, 1.6))
	hud.buzz(20)
	if free.size() >= 3:
		hud.show_hint("%d fell" % free.size(), 1.6)
		hud.shake(minf(3.0 + free.size() * 0.6, 10.0))
	hud.burst(to_screen(place(alike[0])), Ui.ACCENT if many >= 6 else Color.WHITE, mini(8 + many, 30))


func _lower() -> void:
	ceiling += 1
	chances = patience()
	_slide = 1.0
	hud.play("hit", 0.7)
	hud.show_hint("The ceiling came down", 2.0)


func _process(delta: float) -> void:
	delta = minf(delta, 0.033)
	if can_shoot() and _finger == -1:
		var turn := Input.get_axis("ui_left", "ui_right")
		_held = _held + delta if turn != 0.0 else 0.0
		if turn != 0.0:
			aim(angle + turn * delta * lerpf(0.15, 1.5, clampf(_held - 0.15, 0.0, 1.0)))
	advance(delta)
	if _changed:
		_changed = false
		refresh()


func refresh() -> void:
	queue_redraw()


func _all_changed() -> void:
	_changed = true
	_traced = INF
	_wall.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var at := _field_at(event.position)
		if event.pressed and _finger == -1 and can_shoot():
			if at.y > GUN.y - 48.0:
				swap()
				return
			_finger = event.index
			_point(at)
		elif not event.pressed and event.index == _finger:
			_finger = -1
			_changed = true
			if aiming:
				shoot()
	elif event is InputEventScreenDrag and event.index == _finger:
		_point(_field_at(event.position))
	elif event.is_action_pressed("ui_accept"):
		shoot()
	elif event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down"):
		swap()


## Aims at the finger. Pulled down below the gun, the shot is called off.
func _point(at: Vector2) -> void:
	if at.y > GUN.y - 20.0:
		aiming = false
		_changed = true
	else:
		aim((at - GUN).angle())


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_finger = -1
		aiming = false


func _by() -> float:
	return hud.fit(FIELD).size.x / FIELD.x


func _field_at(at: Vector2) -> Vector2:
	return (at - hud.fit(FIELD).position) / _by()


func to_screen(at: Vector2) -> Vector2:
	return hud.fit(FIELD).position + at * _by()


## The bubbles that hang still, drawn again only when one comes or goes.
func _draw_wall() -> void:
	_wall.draw_set_transform(hud.fit(FIELD).position - Vector2(0, _slide * HIGH * _by()), 0.0, Vector2(_by(), _by()))
	for cell: Vector2i in board:
		Marbles.draw(_wall, board[cell], place(cell), RADIUS - 1.0)
	var top := ceiling * HIGH
	for i in ceiling:
		_wall.draw_line(Vector2(0, (i + 0.5) * HIGH), Vector2(FIELD.x, (i + 0.5) * HIGH), Ui.DIM, 6.0)
	_wall.draw_line(Vector2(-8, top - 5.0), Vector2(FIELD.x + 8, top - 5.0), Color.WHITE, 8.0)


func _draw() -> void:
	draw_set_transform(hud.fit(FIELD).position, 0.0, Vector2(_by(), _by()))
	for x: float in [-4.0, FIELD.x + 4.0]:
		draw_line(Vector2(x, -8), Vector2(x, GUN.y + 60.0), Color.WHITE, 8.0)
	var low := ROWS * HIGH + 6.0
	for i in 17:
		draw_line(Vector2(8.0 + i * 40.0, low), Vector2(28.0 + i * 40.0, low), Ui.DIM, 5.0)
	if aiming and can_shoot():
		_draw_aim()
	for fall in _falls:
		var size := RADIUS - 1.0
		if fall[4]:
			size *= clampf(1.0 + fall[3] / 0.12, 0.0, 1.0) if fall[3] < 0.0 else 1.0
		Marbles.draw(self, fall[2], fall[0], size)
	if flying:
		Marbles.draw(self, loaded, _flying_at(), RADIUS - 1.0)
	else:
		Shapes.disc(self, GUN, RADIUS + 11.0, Ui.ACCENT)
		Shapes.disc(self, GUN, RADIUS + 5.0, Color.BLACK)
		Marbles.draw(self, loaded, GUN, RADIUS - 1.0)
	Marbles.draw(self, spare, SPARE, 22.0)
	_write(SPARE + Vector2(0, 60), "Next")
	for i in patience():
		var at := Vector2(664.0 - 20.0 - (patience() - 1 - i) * 26.0, SPARE.y)
		if i < chances:
			Shapes.disc(self, at, 9.0, Color.WHITE)
		else:
			Shapes.ring(self, at, 9.0, 0.3, Ui.DIM)
	draw_string(ThemeDB.fallback_font, Vector2(344, SPARE.y + 60.0), "Misses left", HORIZONTAL_ALIGNMENT_RIGHT, 309, 28, Color(1, 1, 1, 0.8))
	draw_set_transform(Vector2.ZERO)


func _write(at: Vector2, text: String) -> void:
	draw_string(ThemeDB.fallback_font, at - Vector2(150, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 300, 28, Color(1, 1, 1, 0.8))


## Dots all the way, round the walls, and a ring where the bubble will stay.
func _draw_aim() -> void:
	if _traced != angle:
		_traced = angle
		var way := trace(angle)
		_path = way[0]
		_goal = way[1]
	var next := 62.0
	for i in range(1, _path.size()):
		var leg := _path[i].distance_to(_path[i - 1])
		while next < leg:
			Shapes.disc(self, _path[i - 1].lerp(_path[i], next / leg), 5.5, Ui.ACCENT)
			next += 30.0
		next -= leg
	Shapes.disc(self, place(_goal), RADIUS - 1.0, Color.BLACK)
	Shapes.ring(self, place(_goal), RADIUS - 1.0, 0.15, Ui.ACCENT)
