extends Node2D
## Brick Breaker: slide the bat, keep the ball in the air, break every brick.
## Where the ball lands on the bat decides where it goes. Some bricks drop a
## help: a wide bat, two more balls, or a net below that saves one ball.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Save := preload("res://shared/save.gd")
const Shapes := preload("res://shared/shapes.gd")
const Walls := preload("res://games/brick_breaker/walls.gd")

enum Help { WIDE, BALLS, NET }

const FIELD := Vector2(664, 980)
const CELL := Vector2(83, 44)
const TOP := 70.0  # of the bricks
const BALL := 13.0
const BAT_Y := 872.0
const BAT_HIGH := 28.0
const SLOPE := 1.05  # the steepest turn off the end of the bat, from straight up
const WIDER := 1.5
const WIDE_TIME := 14.0
const LIVES := 3
const MOST_BALLS := 6
const STEP := 9.0  # the longest a ball moves before looking for bricks
const EASE := 1.25  # the bat moves this much more than the finger
const KEYS := 900.0
const CRUMBLE := 12.0  # seconds without a brick before a block gives way
const FALL := 230.0

var rng := RandomNumberGenerator.new()
var level := 1
var wall: Array = []
var bricks := 0
var lives := LIVES
var over := false
var bat := 332.0
var wide := 0.0  # seconds left
var net := false
var held := true  # the ball waits on the bat
var ball_at := PackedVector2Array()
var ball_way := PackedVector2Array()  # unit length
var helps: Array = []  # falling: [place, kind]

var hud := Hud.new()
var _wall := Node2D.new()
var _streak := 0  # bricks since the bat
var _idle := 0.0  # seconds since a brick was hit
var _failed := 0  # tries lost on this level
var _finger := -1
var _pops: Array = []  # bricks just broken: [place, seconds]
var _bump := 0.0
var _hits := 0
var _until_help := 0


func _ready() -> void:
	hud.setup(self, "brick_breaker", "BRICK BREAKER", "DRAG TO MOVE, LET GO TO START")
	Shapes.prepare(self)
	Shapes.prepare(_wall)
	_wall.show_behind_parent = true
	_wall.draw.connect(_draw_wall)
	add_child(_wall)
	get_viewport().size_changed.connect(_wall.queue_redraw)
	hud.next.connect(func() -> void:
		_failed = 0
		deal(level + 1))
	level = Save.best("brick_breaker") + 1
	restart()


func restart() -> void:
	deal(level)


func deal(number: int) -> void:
	level = number
	wall = Walls.build(level)
	bricks = Walls.count(wall)
	# Each lost try gives one ball more, so nobody is stuck for ever.
	lives = mini(LIVES + _failed, 6)
	over = false
	bat = 332.0
	wide = 0.0
	net = level <= 2 or _failed > 0
	helps.clear()
	_pops.clear()
	_hits = 0
	_until_help = 4 + rng.randi_range(0, 3)
	_serve()
	hud.title.text = "LEVEL %d" % level
	hud.score(bricks)
	hud.show_hint("DRAG TO MOVE, LET GO TO START", 99.0)
	_wall.queue_redraw()


func _serve() -> void:
	held = true
	ball_at = PackedVector2Array([Vector2(bat, BAT_Y - BAT_HIGH / 2.0 - BALL)])
	ball_way = PackedVector2Array([Vector2.ZERO])
	_streak = 0
	_idle = 0.0


func launch() -> void:
	if over or not held:
		return
	held = false
	ball_way[0] = Vector2.from_angle(-PI / 2.0 + rng.randf_range(0.25, 0.5) * (1.0 if rng.randf() < 0.5 else -1.0))
	hud.show_hint("", 0.0)
	hud.play("hit", 1.4)


func half() -> float:
	return maxf(112.0 - level * 1.6, 72.0) * (WIDER if wide > 0.0 else 1.0)


func speed() -> float:
	return minf(440.0 + level * 13.0, 760.0) * minf(1.0 + _hits * 0.004, 1.25)


func move_bat(by: float) -> void:
	if not over:
		bat = clampf(bat + by, half(), FIELD.x - half())


func advance(delta: float, push := 0.0) -> void:
	for i in range(_pops.size() - 1, -1, -1):
		_pops[i][1] -= delta
		if _pops[i][1] <= 0.0:
			_pops.remove_at(i)
	_bump = maxf(0.0, _bump - delta * 6.0)
	if over:
		return
	move_bat(push * delta)
	if held:
		ball_at[0] = Vector2(bat, BAT_Y - BAT_HIGH / 2.0 - BALL)
		return
	wide = maxf(0.0, wide - delta)
	_idle += delta
	if _idle > CRUMBLE:
		_crumble()
	_fall(delta)
	var far := speed() * delta
	for i in range(ball_at.size() - 1, -1, -1):
		var left := far
		while left > 0.0 and not over:
			var part := minf(left, STEP)
			left -= part
			if not _move(i, part):
				ball_at.remove_at(i)
				ball_way.remove_at(i)
				break
	if not over and ball_at.is_empty():
		_lose()


## A block hides what is left: the lowest one goes, so every wall comes down.
func _crumble() -> void:
	_idle = CRUMBLE - 4.0
	for row in range(wall.size() - 1, -1, -1):
		var column: int = wall[row].find(Walls.BLOCK)
		if column >= 0:
			wall[row][column] = Walls.EMPTY
			_pops.append([brick(column, row).get_center(), 0.14])
			_wall.queue_redraw()
			hud.play("hit", 0.7)
			return


## Moves one ball a little. False when it is gone.
func _move(i: int, far: float) -> bool:
	var at := ball_at[i]
	var way := ball_way[i]
	at += way * far
	if at.x < BALL or at.x > FIELD.x - BALL:
		way.x = absf(way.x) * (1.0 if at.x < BALL else -1.0)
		at.x = clampf(at.x, BALL, FIELD.x - BALL)
		hud.play("tick", 0.7)
	if at.y < BALL:
		way.y = absf(way.y)
		at.y = BALL
		hud.play("tick", 0.7)
	var row := floori((at.y - TOP) / CELL.y)
	if row >= -1 and row <= wall.size():
		var hit := _meet(at)
		if hit.z != 0.0:
			var normal := Vector2(hit.x, hit.y)
			at += normal * hit.z
			if way.dot(normal) < 0.0:
				way = way.bounce(normal)
	if way.y > 0.0:
		var top := BAT_Y - BAT_HIGH / 2.0 - BALL
		if at.y >= top and at.y < BAT_Y + BAT_HIGH and absf(at.x - bat) < half() + BALL:
			at.y = top
			way = _off_bat((at.x - bat) / half())
			_streak = 0
			_bump = 1.0
			hud.play("tap", 0.8)
			hud.buzz()
		elif net and at.y > FIELD.y - 34.0:
			net = false
			at.y = FIELD.y - 34.0
			way.y = -absf(way.y)
			hud.play("whoosh")
			hud.burst(to_screen(at), Color.WHITE, 14)
	if at.y > FIELD.y + BALL:
		return false
	# Never nearly level: that would take for ever to come back.
	if absf(way.y) < 0.24:
		way = Vector2(signf(way.x) * 0.97, 0.243 if way.y > 0.0 else -0.243).normalized()
	ball_at[i] = at
	ball_way[i] = way
	return true


## The place on the bat turns the ball. With few bricks left, or none hit for a
## while, a ball that almost goes to a brick goes there.
func _off_bat(place: float) -> Vector2:
	var way := Vector2.UP.rotated(clampf(place, -1.0, 1.0) * SLOPE)
	if bricks <= 8 or _idle > 4.0:
		var best := 0.45 if _idle < 9.0 else 1.3
		var to := way
		for row in wall.size():
			for column in Walls.COLUMNS:
				if wall[row][column] in [1, 2, 3]:
					var line := brick(column, row).get_center() - Vector2(bat + place * half(), BAT_Y - 30.0)
					var off := absf(line.angle_to(way))
					if off < best:
						best = off
						to = line.normalized()
		way = to
	return way


## The brick a ball at this place touches: x, y the way out, z how far. The
## hit counts.
func _meet(at: Vector2) -> Vector3:
	var deepest := 0.0
	var out := Vector2.ZERO
	var which := Vector2i(-1, -1)
	var column := floori(at.x / CELL.x)
	var row := floori((at.y - TOP) / CELL.y)
	for r in range(maxi(0, row - 1), mini(wall.size(), row + 2)):
		for c in range(maxi(0, column - 1), mini(Walls.COLUMNS, column + 2)):
			if wall[r][c] == Walls.EMPTY:
				continue
			var box := brick(c, r)
			var near := at.clamp(box.position, box.end)
			var by := at - near
			var gap := by.length()
			if gap >= BALL or BALL - gap <= deepest:
				continue
			deepest = BALL - gap
			which = Vector2i(c, r)
			if gap < 0.01:
				out = Vector2.DOWN
			elif absf(by.x) > absf(by.y):
				out = Vector2(signf(by.x), 0)
			else:
				out = Vector2(0, signf(by.y))
	if which.x < 0:
		return Vector3.ZERO
	_hit(which)
	return Vector3(out.x, out.y, deepest)


func brick(column: int, row: int) -> Rect2:
	return Rect2(column * CELL.x + 3.0, TOP + row * CELL.y + 3.0, CELL.x - 6.0, CELL.y - 6.0)


func _hit(cell: Vector2i) -> void:
	var kind: int = wall[cell.y][cell.x]
	if kind == Walls.BLOCK:
		hud.play("tick", 0.5)
		return
	_idle = 0.0
	_hits += 1
	wall[cell.y][cell.x] = kind - 1
	_wall.queue_redraw()
	if kind > 1:
		hud.play("tick", 1.2)
		return
	bricks -= 1
	_streak += 1
	hud.score(bricks)
	hud.play("good" if _streak < 6 else "great", minf(0.9 + _streak * 0.05, 1.7))
	var middle := brick(cell.x, cell.y).get_center()
	_pops.append([middle, 0.14])
	if _streak == 6:
		hud.burst(to_screen(middle), Ui.ACCENT, 16)
	_until_help -= 1
	if _until_help <= 0 and bricks > 3:
		_until_help = 7 + rng.randi_range(0, 4)
		helps.append([middle, _which_help()])
	if bricks == 0:
		_win(middle)


## Not one that is already at work.
func _which_help() -> Help:
	var kind: Help = rng.randi_range(0, 2) as Help
	if kind == Help.NET and net or kind == Help.WIDE and wide > 0.0 or kind == Help.BALLS and ball_at.size() > 2:
		kind = ((kind + 1) % 3) as Help
	return kind


func _fall(delta: float) -> void:
	for i in range(helps.size() - 1, -1, -1):
		helps[i][0].y += FALL * delta
		var at: Vector2 = helps[i][0]
		if absf(at.y - BAT_Y) < 34.0 and absf(at.x - bat) < half() + 34.0:
			_take(helps[i][1])
			hud.burst(to_screen(at), Ui.ACCENT, 14)
			helps.remove_at(i)
		elif at.y > FIELD.y + 30.0:
			helps.remove_at(i)


func _take(kind: Help) -> void:
	hud.play("great", 1.2)
	hud.buzz(20)
	match kind:
		Help.WIDE:
			wide = WIDE_TIME
			hud.show_hint("Wide bat", 1.6)
		Help.NET:
			net = true
			hud.show_hint("Net: saves one ball", 1.6)
		Help.BALLS:
			hud.show_hint("More balls", 1.6)
			var from := ball_at[0]
			var way := ball_way[0]
			for turn: float in [-0.45, 0.45]:
				if ball_at.size() < MOST_BALLS:
					ball_at.append(from)
					ball_way.append(way.rotated(turn))


func _lose() -> void:
	lives -= 1
	helps.clear()
	wide = 0.0
	hud.shake(8)
	hud.buzz(40)
	if lives > 0:
		hud.play("bad")
		hud.show_hint("%d ball%s left" % [lives, "" if lives == 1 else "s"], 3.0)
		_serve()
		return
	over = true
	_failed += 1
	hud.finish_match("Out of balls", "%d brick%s left. One more ball next time" % [bricks, "" if bricks == 1 else "s"]
		if LIVES + _failed <= 6 else "%d bricks left" % bricks, true)


func _win(at: Vector2) -> void:
	over = true
	hud.burst(to_screen(at), Ui.ACCENT, 40)
	hud.shake(10)
	hud.cleared(level, "CLEARED", "First try" if _failed == 0 and lives == LIVES else "")


func _process(delta: float) -> void:
	advance(minf(delta, 0.033), Input.get_axis("ui_left", "ui_right") * KEYS)
	refresh()


func refresh() -> void:
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and _finger == -1:
			_finger = event.index
		elif not event.pressed and event.index == _finger:
			_finger = -1
			launch()
	elif event is InputEventScreenDrag and event.index == _finger:
		move_bat(event.relative.x / _by() * EASE)
	elif event.is_action_pressed("ui_accept"):
		launch()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_finger = -1


func _by() -> float:
	return hud.fit(FIELD).size.x / FIELD.x


func to_screen(at: Vector2) -> Vector2:
	return hud.fit(FIELD).position + at * _by()


## Drawn only when a brick changes. One hit left is solid, each further hit
## needed is a black line across, a block is an empty frame with a cross.
func _draw_wall() -> void:
	_wall.draw_set_transform(hud.fit(FIELD).position, 0.0, Vector2(_by(), _by()))
	for x: float in [-4.0, FIELD.x + 4.0]:
		_wall.draw_line(Vector2(x, -4), Vector2(x, FIELD.y), Color.WHITE, 8.0)
	_wall.draw_line(Vector2(-8, -4), Vector2(FIELD.x + 8, -4), Color.WHITE, 8.0)
	for row in wall.size():
		for column in Walls.COLUMNS:
			var kind: int = wall[row][column]
			if kind == Walls.EMPTY:
				continue
			var box := brick(column, row)
			Shapes.bar(_wall, box, 9.0, Color.WHITE)
			if kind == Walls.BLOCK:
				_wall.draw_rect(box.grow(-5.0), Color.BLACK)
				_wall.draw_line(box.position + Vector2(8, 8), box.end - Vector2(8, 8), Color.WHITE, 4.0)
				_wall.draw_line(box.position + Vector2(8, box.size.y - 8), Vector2(box.end.x - 8, box.position.y + 8), Color.WHITE, 4.0)
			for i in range(1, kind if kind != Walls.BLOCK else 0):
				var y := box.position.y + box.size.y * i / kind
				_wall.draw_line(Vector2(box.position.x + 9, y), Vector2(box.end.x - 9, y), Color.BLACK, 5.0)


func _draw() -> void:
	draw_set_transform(hud.fit(FIELD).position, 0.0, Vector2(_by(), _by()))
	for pop in _pops:
		Shapes.tile(self, pop[0], 44.0 * pop[1] / 0.14, 0.25, Color.WHITE)
	if net:
		draw_line(Vector2(0, FIELD.y - 16.0), Vector2(FIELD.x, FIELD.y - 16.0), Color.WHITE, 6.0)
		for i in 16:
			draw_line(Vector2(20.75 + i * 41.5, FIELD.y - 16.0), Vector2(20.75 + i * 41.5, FIELD.y), Color.WHITE, 3.0)
	for help in helps:
		_draw_help(help[0], help[1])
	var high := BAT_HIGH - _bump * 5.0
	Shapes.bar(self, Rect2(bat - half(), BAT_Y - BAT_HIGH / 2.0 + _bump * 5.0, half() * 2.0, high), 14.0, Ui.ACCENT)
	if wide > 0.0:
		# How long it stays wide.
		var share := wide / WIDE_TIME
		draw_line(Vector2(bat - (half() - 16.0) * share, BAT_Y + _bump * 2.5), Vector2(bat + (half() - 16.0) * share, BAT_Y + _bump * 2.5), Color.BLACK, 5.0)
	for at in ball_at:
		Shapes.disc(self, at, BALL + 5.0, Color.BLACK)
		Shapes.disc(self, at, BALL, Ui.ACCENT)
	for i in lives - 1:
		Shapes.disc(self, Vector2(24.0 + i * 34.0, 936.0), 10.0, Color.WHITE)
	draw_set_transform(Vector2.ZERO)


## A white coin with a picture: a wide bar, three balls or a net.
func _draw_help(at: Vector2, kind: Help) -> void:
	Shapes.disc(self, at, 36.0, Color.BLACK)
	Shapes.disc(self, at, 31.0, Color.WHITE)
	match kind:
		Help.WIDE:
			draw_rect(Rect2(at + Vector2(-14, -4), Vector2(28, 8)), Color.BLACK)
			for way: float in [-1.0, 1.0]:
				draw_colored_polygon(PackedVector2Array([at + Vector2(24 * way, 0), at + Vector2(12 * way, -11), at + Vector2(12 * way, 11)]), Color.BLACK)
		Help.BALLS:
			for i in 3:
				Shapes.disc(self, at + Vector2.UP.rotated(i * TAU / 3.0) * 13.0, 8.0, Color.BLACK)
		Help.NET:
			for i in 3:
				draw_line(at + Vector2(-20 + absf(i - 1) * 4, (i - 1) * 11), at + Vector2(20 - absf(i - 1) * 4, (i - 1) * 11), Color.BLACK, 4.0)
				draw_line(at + Vector2((i - 1) * 11, -20 + absf(i - 1) * 4), at + Vector2((i - 1) * 11, 20 - absf(i - 1) * 4), Color.BLACK, 4.0)
