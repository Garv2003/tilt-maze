extends Node2D
## Brick Echo: broken bricks leave an outline and grow back, unless their whole
## row is broken first. Where the ball meets the paddle sets its angle, so aim
## for one row at a time. The orange ends of the paddle send a hard ball that
## smashes through two bricks, if you dare to catch it there.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")

const FIELD := Vector2(660, 980)
const COLUMNS := 6
const BRICK := Vector2(110, 52)
const TOP := 130.0
const PADDLE_Y := 900.0
const PADDLE_H := 26.0
const RADIUS := 15.0
const KEY_SPEED := 1200.0
const END := 0.62  # offset where the hard end of the paddle begins
const SMASH := 2  # bricks a hard ball goes through
const LEAN := deg_to_rad(58.0)  # ball angle at the very end of the paddle
const BALLS := 3
const MOST_ROWS := 7

var rng := RandomNumberGenerator.new()
var score := 0
var wall := 1
var balls := BALLS
var streak := 0  # rows finished since the last lost ball
var held := true  # the ball sits on the paddle until a tap
var over := false
var smash := 0  # bricks the ball will still go through
var paddle := FIELD.x / 2.0
var pos := Vector2.ZERO
var vel := Vector2.ZERO
## Each row: {live: Array[bool], order: broken bricks oldest first, clock, done}
var rows: Array[Dictionary] = []

var hud := Hud.new()
var _touches := 0  # paddle hits on this ball, each a little faster
var _bump := 1.0
var _pop := 1.0
var _pop_text := ""
var _pop_y := 0.0
var _enter := 1.0
var _trail := PackedVector2Array()


func _ready() -> void:
	hud.setup(self, "brick_echo", "BRICK ECHO", "TAP TO START, DRAG TO MOVE")
	restart()


func restart() -> void:
	score = 0
	balls = BALLS
	streak = 0
	over = false
	paddle = FIELD.x / 2.0
	_pop = 1.0
	hud.score(0)
	_build(1)


func _build(number: int) -> void:
	wall = number
	rows.clear()
	for i in mini(1 + wall, MOST_ROWS):
		var live: Array[bool] = []
		live.resize(COLUMNS)
		live.fill(true)
		rows.append({"live": live, "order": [], "clock": 0.0, "done": false})
	_enter = 0.0
	_hold()


func _hold() -> void:
	held = true
	vel = Vector2.ZERO
	_touches = 0
	smash = 0
	_trail.clear()
	pos = Vector2(paddle, PADDLE_Y - RADIUS)


## Seconds a row waits before its oldest gap closes. Each new hit starts it again.
func echo_time() -> float:
	return maxf(13.0 - (wall - 1) * 1.1, 6.0)


func paddle_width() -> float:
	return maxf(190.0 - (wall - 1) * 9.0, 130.0)


func speed() -> float:
	return minf(640.0 + (wall - 1) * 85.0, 1200.0) * (1.0 + minf(_touches, 30) * 0.012)


func brick_rect(row: int, column: int) -> Rect2:
	return Rect2(Vector2(column * BRICK.x, TOP + row * BRICK.y), BRICK).grow(-4.0)


## The standing brick a ball at this point touches, or (-1, -1).
func touching(at: Vector2) -> Vector2i:
	var from := Vector2i(((at - Vector2(RADIUS, TOP + RADIUS)) / BRICK).floor())
	var to := Vector2i(((at + Vector2(RADIUS, RADIUS - TOP)) / BRICK).floor())
	var best := Vector2i(-1, -1)
	var nearest := RADIUS
	for y in range(maxi(from.y, 0), mini(to.y, rows.size() - 1) + 1):
		for x in range(maxi(from.x, 0), mini(to.x, COLUMNS - 1) + 1):
			if not rows[y].live[x]:
				continue
			var box := brick_rect(y, x)
			var away := at.distance_to(at.clamp(box.position, box.end))
			if away < nearest:
				nearest = away
				best = Vector2i(x, y)
	return best


## Direction of a ball leaving the paddle; `offset` runs from -1 to 1.
static func aim(offset: float) -> Vector2:
	return Vector2.UP.rotated(clampf(offset, -1.0, 1.0) * LEAN)


## Moves the paddle by a drag.
func slide(by: float) -> void:
	if over:
		return
	var half := paddle_width() / 2.0
	paddle = clampf(paddle + by, half, FIELD.x - half)


func tap() -> void:
	if over or not held:
		return
	held = false
	# Starting off centre lets the first shot be aimed too.
	vel = aim((paddle / FIELD.x - 0.5) * 0.8 + rng.randf_range(-0.2, 0.2)) * speed()
	hud.play("tap")
	hud.buzz()


func advance(delta: float, move: float) -> void:
	_bump += delta
	_pop += delta
	_enter += delta
	if over:
		return
	slide(move * KEY_SPEED * delta)
	if held:
		pos = Vector2(paddle, PADDLE_Y - RADIUS)
		return
	_grow_back(delta)
	var steps := ceili(speed() * delta / 9.0)
	for i in steps:
		_move(delta / steps)
		if held or over:
			return
	_trail.append(pos)
	if _trail.size() > 10:
		_trail.remove_at(0)


func _move(delta: float) -> void:
	pos += vel * delta
	if pos.x < RADIUS or pos.x > FIELD.x - RADIUS:
		pos.x = clampf(pos.x, RADIUS, FIELD.x - RADIUS)
		vel.x = -vel.x
		hud.play("tick", 0.7)
	if pos.y < RADIUS:
		pos.y = RADIUS
		vel.y = absf(vel.y)
		hud.play("tick", 0.7)
	var brick := touching(pos)
	if brick.x >= 0:
		if smash > 0:
			smash -= 1
			hud.play("hit", 1.3)
		else:
			vel = bounce(vel, pos, brick_rect(brick.y, brick.x))
		_break(brick)
		return
	var half := paddle_width() / 2.0 + RADIUS * 0.8
	if vel.y > 0.0 and pos.y > PADDLE_Y - RADIUS and pos.y < PADDLE_Y + PADDLE_H and absf(pos.x - paddle) < half:
		pos.y = PADDLE_Y - RADIUS
		_touches += 1
		var offset := (pos.x - paddle) / (paddle_width() / 2.0)
		vel = aim(offset) * speed()
		_bump = 0.0
		smash = SMASH if absf(offset) >= END else 0
		if smash > 0:
			hud.play("whoosh", 1.4)
			hud.burst(to_screen(pos), Ui.ACCENT, 8)
		else:
			hud.play("tap", 0.9)
		hud.buzz(8)
	elif pos.y > FIELD.y + 40.0:
		_drop()


## Turns away from the side of the box that was struck.
static func bounce(by: Vector2, at: Vector2, box: Rect2) -> Vector2:
	var off := at - at.clamp(box.position, box.end)
	if absf(off.x) > absf(off.y):
		by.x = absf(by.x) * signf(off.x)
	elif off.y != 0.0:
		by.y = absf(by.y) * signf(off.y)
	else:
		by.y = -by.y
	return by


func _break(brick: Vector2i) -> void:
	var row: Dictionary = rows[brick.y]
	row.live[brick.x] = false
	row.order.append(brick.x)
	row.clock = 0.0
	score += 1
	hud.burst(to_screen(brick_rect(brick.y, brick.x).get_center()), Color.WHITE, 7)
	hud.play("good", 0.85 + row.order.size() * 0.09)
	hud.buzz(10)
	if row.order.size() == COLUMNS:
		row.done = true
		streak += 1
		var gain := 10 * streak
		score += gain
		_pop = 0.0
		_pop_text = "Row +%d" % gain
		_pop_y = TOP + (brick.y + 0.5) * BRICK.y
		hud.play("great", 0.95 + streak * 0.08)
		hud.shake(5)
		hud.buzz(25)
		for i in 5:
			hud.burst(to_screen(Vector2(FIELD.x * (i + 0.5) / 5.0, _pop_y)), Ui.ACCENT, 7)
	hud.score(score)
	if rows.all(func(item: Dictionary) -> bool: return item.done):
		hud.play("win")
		_build(wall + 1)
		hud.show_hint("COLOURED ENDS SMASH TWO BRICKS" if wall == 2 else "WALL %d: TAP TO START" % wall, 5.0)


func _grow_back(delta: float) -> void:
	for y in rows.size():
		var row: Dictionary = rows[y]
		if row.done or row.order.is_empty():
			continue
		row.clock += delta
		var box := brick_rect(y, row.order[0])
		# Never grow over the ball.
		if row.clock >= echo_time() and pos.distance_to(pos.clamp(box.position, box.end)) > RADIUS + 6.0:
			row.live[row.order.pop_front()] = true
			row.clock = echo_time() * 0.4
			hud.play("tick", 0.5)


func _drop() -> void:
	balls -= 1
	streak = 0
	hud.shake(10)
	hud.buzz(40)
	if balls == 0:
		over = true
		hud.finish(score)
		return
	hud.play("bad")
	hud.show_hint("LAST BALL" if balls == 1 else "TAP TO GO ON", 2.5)
	_hold()


func _process(delta: float) -> void:
	advance(minf(delta, 0.033), Input.get_axis("ui_left", "ui_right"))
	refresh()


func refresh() -> void:
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	var by := FIELD.x / hud.fit(FIELD).size.x
	if event is InputEventScreenDrag:
		if event.index == 0:
			slide(event.relative.x * by * 1.25)
	elif event is InputEventMouseMotion:
		# A real mouse steers without a button; a finger also sends these.
		if event.button_mask == 0 and event.device != InputEvent.DEVICE_ID_EMULATION:
			slide((event.position.x - hud.fit(FIELD).position.x) * by - paddle)
	elif Ui.is_tap(event):
		tap()


func to_screen(at: Vector2) -> Vector2:
	var field := hud.fit(FIELD)
	return field.position + at * field.size.x / FIELD.x


func _draw() -> void:
	var field := hud.fit(FIELD)
	var by := field.size.x / FIELD.x
	draw_set_transform(field.position, 0.0, Vector2(by, by))
	draw_polyline(PackedVector2Array([Vector2(-4, FIELD.y), Vector2(-4, -4), Vector2(FIELD.x + 4, -4), Vector2(FIELD.x + 4, FIELD.y)]), Ui.DIM, 4.0)

	for y in rows.size():
		var row: Dictionary = rows[y]
		if row.done:
			continue
		var last: bool = row.order.size() == COLUMNS - 1
		for x in COLUMNS:
			var box := brick_rect(y, x)
			if row.live[x]:
				box = box.grow(-22.0 * maxf(0.0, 1.0 - _enter * 4.0 + y * 0.3))
				draw_rect(box, Color.WHITE)
				if last:
					draw_rect(box.grow(-6.0), Color.BLACK)
					draw_rect(box.grow(-12.0), Ui.ACCENT)
				continue
			if x == row.order[0]:
				# The next one to come back fills up as its time runs out.
				var full := clampf(row.clock / echo_time(), 0.0, 1.0)
				draw_rect(Rect2(box.position, Vector2(box.size.x * full, box.size.y)), Ui.DIM)
			draw_rect(box.grow(-2.0), Color(0.42, 0.42, 0.42), false, 3.0)

	if _pop < 0.9:
		var fade := minf(1.0, (0.9 - _pop) * 4.0)
		if _pop < 0.2:
			draw_rect(Rect2(0, _pop_y - 26.0 * (1.0 - _pop * 5.0), FIELD.x, 52.0 * (1.0 - _pop * 5.0)), Color.WHITE)
		_text(Vector2(FIELD.x / 2.0, 640.0 - _pop * 40.0), _pop_text, 56, Color(1, 1, 1, fade))

	for i in range(1, _trail.size()):
		draw_line(_trail[i - 1], _trail[i], Color(Ui.ACCENT, 0.5 * i / _trail.size()), (40.0 if smash > 0 else 22.0) * i / _trail.size())
	var wide := paddle_width()
	var dip := maxf(0.0, 0.1 - _bump) * 70.0
	var end := wide * (1.0 - END) / 2.0
	draw_rect(Rect2(paddle - wide / 2.0 + end, PADDLE_Y + dip, wide - end * 2.0, PADDLE_H), Color.WHITE)
	draw_rect(Rect2(paddle - wide / 2.0, PADDLE_Y + dip - 4.0, end - 5.0, PADDLE_H + 8.0), Ui.ACCENT)
	draw_rect(Rect2(paddle + wide / 2.0 - end + 5.0, PADDLE_Y + dip - 4.0, end - 5.0, PADDLE_H + 8.0), Ui.ACCENT)
	if not over:
		draw_circle(pos, RADIUS + 7.0, Color.BLACK, true, -1.0, true)
		draw_circle(pos, RADIUS + 2.0, Ui.ACCENT, true, -1.0, true)
		if smash > 0:
			draw_circle(pos, RADIUS + 11.0, Color.WHITE, false, 5.0, true)
	for i in BALLS - 1:
		var at := Vector2(FIELD.x / 2.0 + (i - 0.5) * 44.0, FIELD.y - 16.0)
		if i < balls - 1:
			draw_circle(at, 11.0, Color.WHITE, true, -1.0, true)
		else:
			draw_circle(at, 11.0, Ui.DIM, false, 3.0, true)


func _text(at: Vector2, text: String, size: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(font, at + Vector2(-wide / 2.0, size * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
