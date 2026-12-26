extends Node2D
## Munch Maze: a mouse clears a maze of crumbs while cleaning robots roll after
## it. A piece of cheese makes it bold enough to tip them over for a while.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Shapes := preload("res://shared/shapes.gd")
const Maze := preload("res://games/munch_maze/maze.gd")

const PACE := 4.3  # cells a second
const LIVES := 3
const TOUCH := 0.52  # cells between middles when caught
const TIP := 0.66  # and when tipping a robot over, which is easier
const SWIPE := 26.0
const LATE := 0.24  # share of a cell a turn may come too late
const DOCK := Vector2i(4, 6)
const START := Vector2i(4, 12)
const CHEESE := 5
const TREAT := 25
const TREAT_TIME := 10.0
const CLOSE := 1.05  # cells: getting away from this near is worth a little
const ESCAPE := 3
const LAST := 0.12  # share of the crumbs left when the mouse smells them
const SWEEP := 6  # crumbs that sweep themselves up at the very end
const HURRY := 1.3  # and how much faster it runs then
const STEPS := 40  # crumbs between two small cheers
const CHEER := 5
const AWAY := 4.0  # seconds before a tipped robot is back

## What a robot does. Each looks different too.
enum Mind { SNIFFER, SPOTTER, GUARD, HERDER }
enum Phase { READY, PLAY, CAUGHT, CLEARED, OVER }


class Walker:
	var cell := Vector2i.ZERO
	var way := Vector2i.ZERO  # zero while standing still
	var part := 0.0  # of the way to the next cell

	func at() -> Vector2:
		return Vector2(cell) + Vector2(way) * part


class Robot extends Walker:
	var mind := Mind.SNIFFER
	var wait := 0.0  # seconds before it leaves the dock
	var goal := Vector2i(-1, -1)
	var rushing := false
	var near := false  # it came close, and has not caught the mouse yet


var rng := RandomNumberGenerator.new()
var phase := Phase.READY
var score := 0
var level := 1
var lives := LIVES
var maze: Maze
var mouse := Walker.new()
var wish := Vector2i.ZERO  # the way to take at the next corner
var robots: Array[Robot] = []
var crumbs := {}  # in half cells
var cheese := {}
var treat := 0.0  # seconds the treat in the middle is still there
var bold := 0.0  # seconds the robots can still be tipped
var tipped := 0  # with this cheese

var hud := Hud.new()
var _wait := 0.0
var _clock := 0.0
var _scent := {}  # cell -> when the mouse was last there
var _all := 0
var _finger := -1
var _from := Vector2.ZERO
var _angle := 0.0
var _food := Node2D.new()
var _life := Node2D.new()
var _box := Rect2()
var _spare := -1  # lives as last drawn


func _ready() -> void:
	hud.setup(self, "munch_maze", "MUNCH MAZE", "Swipe to eat every crumb")
	for node in [self, _food, _life]:
		Shapes.prepare(node)
	_food.draw.connect(_draw_food)
	_life.draw.connect(_draw_life)
	add_child(_food)
	add_child(_life)
	restart()


func restart() -> void:
	score = 0
	level = 1
	lives = LIVES
	_finger = -1
	_clock = 0.0
	hud.message.text = "0"
	_deal()


func _deal() -> void:
	maze = Maze.new(level if level > 1 else rng.randi_range(1000, 1019))
	crumbs.clear()
	cheese.clear()
	for y in Maze.SIZE.y:
		for x in Maze.SIZE.x:
			var cell := Vector2i(x, y)
			if cell != DOCK and cell != START:
				crumbs[cell * 2] = true
			for way in [Vector2i.RIGHT, Vector2i.DOWN]:
				if maze.is_open(cell, way):
					crumbs[cell * 2 + way] = true
	# One piece above, a pair lower down, never the same places twice running.
	var low := Vector2i(rng.randi_range(0, 1), rng.randi_range(8, 11))
	for cell in [Vector2i(4, rng.randi_range(0, 1)), low, Vector2i(8 - low.x, low.y)]:
		crumbs.erase(cell * 2)
		cheese[cell] = true
	_all = crumbs.size()
	treat = 0.0
	_place()
	queue_redraw()
	_food.queue_redraw()


## Everyone back where they start; the crumbs stay eaten.
func _place() -> void:
	mouse = Walker.new()
	mouse.cell = START
	wish = Vector2i.ZERO
	bold = 0.0
	_scent.clear()
	robots.clear()
	var count := 2 if level == 1 else 3 if level < 4 else 4
	for i in count:
		_send((i + level - 1) % 4 as Mind, 1.0 + i * (12.0 if level == 1 else 2.5))
	phase = Phase.READY


func _send(mind: Mind, wait: float) -> void:
	var robot := Robot.new()
	robot.cell = DOCK
	robot.mind = mind
	robot.wait = wait
	robots.append(robot)


## Up to nearly as fast as the mouse, never faster except when rushing.
func robot_pace() -> float:
	# In the first maze they ease off after every try lost.
	var ease_off := 0.07 * (LIVES - lives) if level == 1 else 0.0
	return PACE * (minf(0.95, 0.5 + 0.08 * level) - ease_off)


func bold_time() -> float:
	return maxf(3.0, 9.0 - level * 0.8)


## Few crumbs are left: they light up and the mouse hurries, so the end never drags.
func nearly() -> bool:
	return crumbs.size() <= _all * LAST


## The mouse sets off with the first turn and keeps the last one in mind.
func turn(way: Vector2i) -> void:
	if phase == Phase.READY:
		if maze.is_open(mouse.cell, way):
			phase = Phase.PLAY
			hud.play("open")
			if level == 1 and score == 0:
				hud.show_hint("CHEESE LETS YOU TIP THE ROBOTS", 6.0)
		else:
			return
	if phase == Phase.PLAY:
		wish = way


func advance(delta: float) -> void:
	_clock += delta
	match phase:
		Phase.PLAY:
			_run_mouse(delta * PACE * (HURRY if nearly() else 1.0))
			if phase == Phase.PLAY:
				_run_robots(delta)
				_meet()
		Phase.CAUGHT:
			_wait -= delta
			if _wait <= 0.0:
				if lives > 0:
					_place()
				else:
					phase = Phase.OVER
					hud.finish(score)
		Phase.CLEARED:
			_wait -= delta
			if _wait <= 0.0:
				level += 1
				_deal()
				hud.show_hint("MAZE %d" % level, 4.0)


func _run_mouse(by: float) -> void:
	if wish != Vector2i.ZERO and wish == -mouse.way:
		# Turning back works anywhere.
		mouse.cell += mouse.way
		mouse.way = wish
		mouse.part = 1.0 - mouse.part
	elif mouse.way != Vector2i.ZERO and wish != mouse.way and mouse.part < LATE and maze.is_open(mouse.cell, wish):
		mouse.way = wish
		mouse.part = 0.0
	if mouse.way == Vector2i.ZERO:
		if not maze.is_open(mouse.cell, wish):
			return
		mouse.way = wish
		mouse.part = 0.0
	var before := mouse.part
	mouse.part += by
	if before < 0.5 and mouse.part >= 0.5:
		_eat(mouse.cell * 2 + mouse.way)
	if mouse.part < 1.0:
		return
	mouse.part -= 1.0
	mouse.cell += mouse.way
	_scent[mouse.cell] = _clock
	_eat(mouse.cell * 2)
	if maze.is_open(mouse.cell, wish):
		mouse.way = wish
	elif not maze.is_open(mouse.cell, mouse.way):
		mouse.way = Vector2i.ZERO
		mouse.part = 0.0


func _add(points: int, big := true) -> void:
	score += points
	if big:
		hud.score(score)
	else:
		hud.message.text = str(score)


func _eat(place: Vector2i) -> void:
	var cell := place / 2
	var before := nearly()
	if crumbs.erase(place):
		_add(1, false)
		if nearly() and not before:
			hud.play("open", 1.3)
			hud.show_hint("NEARLY CLEAN, FASTER NOW", 3.0)
		_food.queue_redraw()
		if (_all - crumbs.size()) % STEPS == 0 and not crumbs.is_empty():
			_add(CHEER)
			hud.play("good", 0.9 + 0.3 * (1.0 - float(crumbs.size()) / _all))
			hud.burst(_screen(Vector2(place) / 2.0), Ui.ACCENT, 10)
		elif crumbs.size() % 2 == 0:
			hud.play("tick", 0.9 + 0.5 * (1.0 - float(crumbs.size()) / _all))
		if crumbs.size() == _all / 2:
			treat = TREAT_TIME
			hud.show_hint("A TREAT IN THE MIDDLE", 4.0)
	elif place == cell * 2 and cheese.erase(cell):
		_add(CHEESE)
		bold = bold_time()
		tipped = 0
		hud.play("great")
		hud.buzz(20)
		hud.burst(_screen(Vector2(cell)), Ui.ACCENT, 14)
		_food.queue_redraw()
		for robot in robots:
			_turn_back(robot)
	if place == DOCK * 2 and treat > 0.0:
		treat = 0.0
		_add(TREAT)
		hud.play("great", 1.2)
		hud.burst(_screen(Vector2(DOCK)), Ui.ACCENT, 18)
	# Hunting for the last few is no fun and gets people caught.
	if crumbs.size() <= SWEEP:
		for left in crumbs:
			hud.burst(_screen(Vector2(left) / 2.0), Ui.ACCENT, 6)
		_add(20 + crumbs.size() + CHEESE * cheese.size())
		crumbs.clear()
		cheese.clear()
		_food.queue_redraw()
		phase = Phase.CLEARED
		_wait = 1.3
		hud.play("win")
		hud.show_hint("ALL CLEAN", 2.0)


func _turn_back(robot: Robot) -> void:
	if robot.wait > 0.0 or robot.way == Vector2i.ZERO:
		return
	robot.cell += robot.way
	robot.way = -robot.way
	robot.part = 1.0 - robot.part
	robot.rushing = false


func _run_robots(delta: float) -> void:
	treat = maxf(0.0, treat - delta)
	if bold > 0.0:
		bold -= delta
		if bold <= 0.0:
			hud.play("tick", 0.6)
	for robot in robots:
		if robot.wait > 0.0:
			robot.wait -= delta
			continue
		if robot.way == Vector2i.ZERO:
			robot.way = _choose(robot)
		robot.part += delta * robot_pace() * (0.55 if bold > 0.0 else 1.3 if robot.rushing else 1.0)
		while robot.part >= 1.0:
			robot.part -= 1.0
			robot.cell += robot.way
			robot.way = _choose(robot)


## The way a robot takes from its cell. It never turns round by itself.
func _choose(robot: Robot) -> Vector2i:
	var free := maze.open_ways(robot.cell)
	if free.size() > 1:
		free.erase(-robot.way)
	if bold > 0.0:
		return _best(robot, free, mouse.cell, -1)
	match robot.mind:
		Mind.SNIFFER:
			# Follows where the mouse has been, however winding.
			var freshest := _clock - 9.0
			var found := Vector2i.ZERO
			for way in free:
				var when: float = _scent.get(robot.cell + way, -1.0)
				if when > freshest:
					freshest = when
					found = way
			return found if found != Vector2i.ZERO else _best(robot, free, mouse.cell, 1)
		Mind.SPOTTER:
			# Strolls until it sees the mouse down a corridor, then rushes there.
			robot.rushing = false
			for way in free:
				var cell := robot.cell
				while maze.is_open(cell, way):
					cell += way
					if cell == mouse.cell:
						robot.rushing = true
						return way
		Mind.GUARD:
			# Goes round what is left to eat, and leaves it only for a mouse close by.
			if maze.steps(robot.cell, mouse.cell) <= 4:
				return _best(robot, free, mouse.cell, 1)
			if robot.goal == robot.cell or not Maze.inside(robot.goal):
				var left := cheese.keys() if not cheese.is_empty() and rng.randf() < 0.6 else [crumbs.keys()[rng.randi_range(0, crumbs.size() - 1)] / 2] if not crumbs.is_empty() else [START]
				robot.goal = left[rng.randi_range(0, left.size() - 1)]
			return _best(robot, free, robot.goal, 1)
		Mind.HERDER:
			# Waits for the mouse at the far side of the next crossing.
			var ahead := mouse.cell
			var way := mouse.way
			for i in 5:
				if way == Vector2i.ZERO or not maze.is_open(ahead, way):
					break
				ahead += way
				if maze.open_ways(ahead).size() > 2 and i > 0:
					break
			if maze.steps(robot.cell, mouse.cell) <= 2:
				ahead = mouse.cell
			return _best(robot, free, ahead, 1)
	return free[rng.randi_range(0, free.size() - 1)]


## Of these ways, the one that ends nearest to a cell, or farthest from it.
func _best(robot: Robot, free: Array[Vector2i], goal: Vector2i, sign: int) -> Vector2i:
	var found := free[0]
	var least := 9999
	for way in free:
		var steps := maze.steps(robot.cell + way, goal) * sign
		if steps < least:
			least = steps
			found = way
	return found


func _meet() -> void:
	for robot in robots:
		if robot.wait > 0.0:
			continue
		var gap := robot.at().distance_to(mouse.at())
		if bold > 0.0 and gap < TIP:
			tipped += 1
			_add(10 * tipped)
			hud.play("hit", 0.9 + tipped * 0.15)
			hud.buzz(30)
			hud.shake(5.0)
			hud.burst(_screen(robot.at()), Color.WHITE, 16)
			robot.cell = DOCK
			robot.way = Vector2i.ZERO
			robot.part = 0.0
			robot.wait = AWAY
		elif bold <= 0.0 and gap < TOUCH:
			lives -= 1
			phase = Phase.CAUGHT
			_wait = 1.1
			hud.play("hit", 0.7)
			hud.buzz(80)
			hud.shake(12.0)
			hud.burst(_screen(mouse.at()), Ui.ACCENT, 24)
			if lives > 0:
				hud.show_hint("%d MORE %s" % [lives, "TRY" if lives == 1 else "TRIES"], 3.0)
			return
		elif bold <= 0.0 and gap < CLOSE:
			robot.near = true
		elif robot.near and gap > CLOSE * 1.6:
			robot.near = false
			if bold <= 0.0:
				_add(ESCAPE)
				hud.play("good", 1.2)
				hud.show_hint("Close! +%d" % ESCAPE, 1.5)


func _process(delta: float) -> void:
	if not hud.is_open():
		advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	var box := hud.fit(Vector2(Maze.SIZE))
	if box != _box or _spare != lives:
		_box = box
		_spare = lives
		queue_redraw()
		_food.queue_redraw()
	if mouse.way != Vector2i.ZERO:
		_angle = lerp_angle(_angle, Vector2(mouse.way).angle(), 0.35)
	_life.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and _finger < 0:
			_finger = event.index
			_from = event.position
		elif not event.pressed and event.index == _finger:
			_finger = -1
	elif event is InputEventScreenDrag and event.index == _finger:
		# One finger can stay down and draw turn after turn.
		var by: Vector2 = event.position - _from
		if by.length() > SWIPE:
			_from = event.position
			turn(Vector2i(int(signf(by.x)), 0) if absf(by.x) > absf(by.y) else Vector2i(0, int(signf(by.y))))
	else:
		for pair in [["ui_left", Vector2i.LEFT], ["ui_right", Vector2i.RIGHT], ["ui_up", Vector2i.UP], ["ui_down", Vector2i.DOWN]]:
			if event.is_action_pressed(pair[0]):
				turn(pair[1])


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_finger = -1


func _screen(at: Vector2) -> Vector2:
	return _box.position + (at + Vector2(0.5, 0.5)) * _box.size.x / Maze.SIZE.x


func _draw() -> void:
	var cell := _box.size.x / Maze.SIZE.x
	var ink := Color(0.5, 0.5, 0.5)
	var ends := PackedVector2Array()
	for y in Maze.SIZE.y:
		for x in Maze.SIZE.x:
			var here := Vector2i(x, y)
			for way in Maze.WAYS:
				# Walls inside are shared, so only right and lower ones are drawn.
				if maze.is_open(here, way) or way in [Vector2i.LEFT, Vector2i.UP] and Maze.inside(here + way):
					continue
				var middle := _screen(Vector2(here) + Vector2(way) * 0.5)
				var along := Vector2(way).orthogonal().abs() * cell * 0.5
				draw_line(middle - along, middle + along, ink, 7.0)
				ends.append(middle - along)
				ends.append(middle + along)
	# All lines, then all discs, which the graphics chip takes in two goes.
	for at in ends:
		Shapes.disc(self, at, 3.5, ink)
	Shapes.tile(self, _screen(Vector2(DOCK)), cell * 0.66, 0.2, Color(0.2, 0.2, 0.2))
	# Tries left, level with the score.
	for i in LIVES:
		var at := Vector2(_box.end.x - 24.0 - i * 44.0, hud.area().position.y - 70.0)
		if i < lives:
			_mouse_shape(self, at, -PI / 2.0, 52.0, Ui.ACCENT, 0.0)
		else:
			Shapes.ring(self, at, 9.0, 0.3, Ui.DIM)


func _draw_food() -> void:
	var cell := _box.size.x / Maze.SIZE.x
	var last := nearly()
	var ink := Ui.ACCENT if last else Color(0.86, 0.86, 0.86)
	for place in crumbs:
		Shapes.disc(_food, _screen(Vector2(place) / 2.0), cell * (0.11 if last else 0.065), ink)
	for at in cheese:
		_wedge(_food, _screen(Vector2(at)), cell * 0.3)


## A wedge of cheese with holes.
func _wedge(canvas: CanvasItem, at: Vector2, r: float) -> void:
	canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(-r, r * 0.7), at + Vector2(-r, r * 0.05), at + Vector2(r * 0.7, -r * 0.8), at + Vector2(r, r * 0.05), at + Vector2(r, r * 0.7)]), Ui.ACCENT)
	Shapes.disc(canvas, at + Vector2(-r * 0.35, r * 0.35), r * 0.2, Color.BLACK)
	Shapes.disc(canvas, at + Vector2(r * 0.35, r * 0.05), r * 0.24, Color.BLACK)


func _draw_life() -> void:
	var cell := _box.size.x / Maze.SIZE.x
	if treat > 0.0 and (treat > 3.0 or fmod(treat, 0.4) > 0.15):
		var at := _screen(Vector2(DOCK))
		for i in 3:
			Shapes.disc(_life, at + Vector2.UP.rotated(TAU * i / 3.0) * cell * 0.13, cell * 0.15, Ui.ACCENT)
	for robot in robots:
		_robot(robot, cell)
	if phase == Phase.OVER or phase == Phase.CAUGHT and fmod(_wait, 0.24) > 0.12:
		return
	if bold > 0.0:
		Shapes.ring(_life, _screen(mouse.at()), cell * 0.47, 0.1, Color.WHITE)
	_mouse_shape(_life, _screen(mouse.at()), _angle, cell, Ui.ACCENT, sin(_clock * 18.0) if mouse.way != Vector2i.ZERO else 0.0)


## Seen from above: a pointed body, two ears and a tail that swings.
func _mouse_shape(canvas: CanvasItem, at: Vector2, angle: float, cell: float, ink: Color, swing: float) -> void:
	var ahead := Vector2.from_angle(angle) * cell
	var side := ahead.orthogonal()
	var tail := PackedVector2Array([at - ahead * 0.2, at - ahead * 0.36 + side * 0.06 * swing, at - ahead * 0.52 - side * 0.09 * swing])
	canvas.draw_polyline(tail, ink, cell * 0.06)
	Shapes.disc(canvas, at - ahead * 0.06, cell * 0.25, ink)
	canvas.draw_colored_polygon(PackedVector2Array([at + ahead * 0.42, at + side * 0.23, at - side * 0.23]), ink)
	for way in [side, -side]:
		Shapes.disc(canvas, at + way * 0.21 + ahead * 0.03, cell * 0.13, ink)
		Shapes.disc(canvas, at + way * 0.21 + ahead * 0.03, cell * 0.06, Color.BLACK)
		Shapes.disc(canvas, at + way * 0.07 + ahead * 0.22, cell * 0.035, Color.BLACK)


## A round cleaner with brushes in front. The sign on top tells what it does.
func _robot(robot: Robot, cell: float) -> void:
	var weak := bold > 0.0 and robot.wait <= 0.0
	var at := _screen(robot.at())
	if robot.wait > 0.0:
		var others := robots.filter(func(other: Robot) -> bool: return other.wait > 0.0)
		at.x += (others.find(robot) - (others.size() - 1) / 2.0) * cell * 0.5
	var ink := Color.WHITE
	var size := cell * (0.36 if robot.wait <= 0.0 else 0.2)
	if weak:
		# Blinks before it is itself again.
		ink = Color(0.62, 0.62, 0.62) if bold > 1.6 or fmod(bold, 0.32) > 0.16 else Color.WHITE
		at.x += sin(_clock * 40.0) * 2.0
	var ahead := Vector2(robot.way)
	if robot.wait <= 0.0 and not weak:
		var spin := _clock * (22.0 if robot.rushing else 11.0)
		for way in [0.75, -0.75]:
			var hub := at + ahead.rotated(way) * size * 0.95
			for i in 2:
				var arm := Vector2.from_angle(spin * signf(way) + i * PI / 2.0) * cell * 0.13
				_life.draw_line(hub - arm, hub + arm, ink, 3.0)
	Shapes.disc(_life, at, size, Color.BLACK if weak or not robot.rushing else ink)
	Shapes.ring(_life, at, size, 0.2, ink)
	var sign := Color.BLACK if robot.rushing and not weak else ink
	if weak:
		for way in [Vector2(1, 1), Vector2(1, -1)]:
			_life.draw_line(at - way * size * 0.3, at + way * size * 0.3, sign, 5.0)
		return
	match robot.mind:
		Mind.SNIFFER:
			Shapes.disc(_life, at, size * 0.38, sign)
		Mind.SPOTTER:
			var look := ahead * size * 0.18
			_life.draw_line(at + look - ahead.orthogonal() * size * 0.46, at + look + ahead.orthogonal() * size * 0.46, sign, size * 0.3)
		Mind.GUARD:
			_life.draw_rect(Rect2(at - Vector2(size, size) * 0.34, Vector2(size, size) * 0.68), sign)
		Mind.HERDER:
			for way in [-1.0, 1.0]:
				Shapes.disc(_life, at + Vector2(way * size * 0.32, 0), size * 0.22, sign)
