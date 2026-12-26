extends Node2D
## Over the Net: two round players, one floaty ball. Drag to run, flick up to
## jump. Three touches on one side at most, then it has to cross.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Sides := preload("res://shared/sides.gd")
const Shapes := preload("res://shared/shapes.gd")

const FIELD := Vector2(664, 980)
const FLOOR := 890.0
const NET := 332.0
const NET_TOP := 672.0
const NET_HALF := 7.0
const MAN := 62.0
const BALL := 35.0
const FLOAT := 640.0  # pull on the ball
const HEAVY := 2500.0  # and on the players
const JUMP := 1010.0
const RUN := 600.0
const BOUNCE := 730.0  # speed a touch gives the ball
const TOUCHES := 3
const FIRST_TO := 7
const HANG := 0.9  # the ball waits this long before a serve drops
const REST := 1.1
const GAIN := 1.35  # the player moves this much more than the finger

var rng := RandomNumberGenerator.new()
var over := false
var men: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var speed: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var ball := Vector2.ZERO
var way := Vector2.ZERO
var touches := 0
var side := 0  # of the net the ball is on
var hang := 0.0
var rest := 0.0

var hud := Hud.new()
var duel := Sides.new()
var _since := 1.0  # last touch
var _rally := 0
var _last := -1
var _goals: Array[float] = [160.0, 504.0]  # where fingers want the players
var _squash: Array[float] = [0.0, 0.0]
var _early: Array[float] = [9.0, 9.0]  # seconds since a jump was asked for
var _off := 0.0  # how wrong the rival is about this ball
var _bold := false
var _seen: Array = []
var _far := 0.0
var _far_for := Vector2.ZERO


func _ready() -> void:
	hud.setup(self, "over_net", "OVER THE NET", "")
	duel.setup(self, hud, FIRST_TO)
	duel.plain = true
	Shapes.prepare(self)
	restart()


func restart() -> void:
	over = false
	duel.begin("DRAG TO RUN, FLICK UP TO JUMP")
	_serve(0)


func _serve(who: int) -> void:
	men = [Vector2(160, FLOOR - MAN), Vector2(FIELD.x - 160, FLOOR - MAN)]
	speed = [Vector2.ZERO, Vector2.ZERO]
	_goals = [men[0].x, men[1].x]
	# A little towards the net, so a player who stands still sends it over.
	ball = Vector2(182.0 if who == 0 else FIELD.x - 182.0, 520)
	way = Vector2.ZERO
	side = who
	touches = 0
	hang = HANG
	rest = 0.0
	_since = 1.0
	_rally = 0
	_last = -1
	_seen.clear()
	_guess()


## `first` and `second`: x runs from -1 to 1, y above 0 jumps.
func advance(delta: float, first: Vector2, second := Vector2.ZERO) -> void:
	if over:
		return
	_since += delta
	if rest > 0.0:
		rest -= delta
		if rest <= 0.0:
			if duel.done():
				over = true
				duel.finish()
			else:
				_serve(1 - _last)
			return
	if not duel.two:
		second = _rival()
	var steps := 2
	for i in steps:
		_run(0, first, delta / steps)
		_run(1, second, delta / steps)
		if hang > 0.0:
			hang -= delta / steps
		else:
			# A long rally gets quicker, so it ends.
			_fly(delta / steps * (1.05 + minf(_rally * 0.06, 1.6)))


func _run(who: int, want: Vector2, delta: float) -> void:
	var at := men[who]
	var by := speed[who]
	var ground := at.y >= FLOOR - MAN - 0.5
	_squash[who] = maxf(0.0, _squash[who] - delta * 5.0)
	_early[who] = 0.0 if want.y > 0.0 else _early[who] + delta
	by.x = move_toward(by.x, clampf(want.x, -1.0, 1.0) * RUN, 9000.0 * delta)
	if ground and _early[who] < 0.12:
		by.y = -JUMP
		_early[who] = 9.0
		_squash[who] = 1.0
		if who == 0 or duel.two:
			hud.play("whoosh", 1.4)
	else:
		by.y += HEAVY * delta
	at += by * delta
	if at.y > FLOOR - MAN:
		at.y = FLOOR - MAN
		by.y = 0.0
	var low := MAN if who == 0 else NET + NET_HALF + MAN
	at.x = clampf(at.x, low, low + NET - NET_HALF - MAN * 2.0)
	men[who] = at
	speed[who] = by


func _fly(delta: float) -> void:
	way.y += FLOAT * delta
	ball += way * delta
	if ball.x < BALL or ball.x > FIELD.x - BALL:
		ball.x = clampf(ball.x, BALL, FIELD.x - BALL)
		way.x = absf(way.x) * (0.9 if ball.x < NET else -0.9)
		hud.play("tick", 0.8)
	# The net: a post with a round top.
	var near := Vector2(NET, clampf(ball.y, NET_TOP, FLOOR))
	var by := ball - near
	if by.length() < BALL + NET_HALF:
		var normal := by.normalized() if by != Vector2.ZERO else Vector2.UP
		ball = near + normal * (BALL + NET_HALF)
		if way.dot(normal) < 0.0:
			way = way.bounce(normal) * 0.75
			if absf(ball.x - NET) < 12.0:
				way.x += 40.0 if way.x >= 0.0 else -40.0  # never sits on the top
			hud.play("tick", 0.6)
	var now := int(ball.x > NET)
	if now != side:
		side = now
		touches = 0
		_guess()
	if rest <= 0.0:
		for who in 2:
			_touch(who)
	if ball.y > FLOOR - BALL:
		ball.y = FLOOR - BALL
		way = Vector2(way.x * 0.6, -absf(way.y) * 0.5)
		if rest <= 0.0:
			hud.burst(to_screen(Vector2(ball.x, FLOOR)), Color.WHITE, 14)
			_point(1 - side, "")


func _touch(who: int) -> void:
	var by := ball - men[who]
	if by.length() >= BALL + MAN:
		return
	var normal := by.normalized() if by != Vector2.ZERO else Vector2.UP
	ball = men[who] + normal * (BALL + MAN)
	if _since < 0.14:
		return
	_since = 0.0
	var hard := maxf(0.0, -speed[who].y) / JUMP
	normal.y = minf(normal.y, -0.2) if hard < 0.2 else normal.y
	way = normal.normalized() * (BOUNCE + hard * 330.0) + Vector2(speed[who].x * 0.18, 0)
	touches += 1
	_rally += 1
	_squash[who] = 0.7
	hud.play("hit" if hard > 0.4 else "tap", 0.9 + touches * 0.12)
	hud.buzz(10)
	if hard > 0.4:
		hud.burst(to_screen(ball - normal * BALL), Color.WHITE, 10)
	if touches > TOUCHES:
		_point(1 - who, "Four touches")
	_guess()


func _point(who: int, why: String) -> void:
	_last = who
	rest = REST
	duel.point(who)
	var mine := who == 0 or duel.two
	hud.play("great" if mine else "bad")
	hud.shake(6)
	hud.buzz(35)
	hud.show_hint(why if why != "" else "Point" if mine else "Their point", 1.4)


## A new thing to misjudge after every touch.
func _guess() -> void:
	var skill := pow(duel.skill(), 0.6)
	_off = rng.randfn() * lerpf(82.0, 8.0, skill)
	_bold = rng.randf() < lerpf(0.05, 0.95, skill)


## Where the ball comes down to the height of a head.
func landing(at: Vector2, by: Vector2, height := FLOOR - MAN * 2.0 - 10.0) -> Vector2:
	var drop := height - at.y
	var time := (-by.y + sqrt(maxf(by.y * by.y + 2.0 * FLOAT * drop, 0.0))) / FLOAT
	var inner := FIELD.x - BALL * 2.0
	return Vector2(pingpong(at.x - BALL + by.x * time, inner) + BALL, time)


## Where a player should run to (x) and whether to jump (y). `off` is how wrong they are about the place.
func think(who: int, at: Vector2, by: Vector2, off: float, bold: bool) -> Vector2:
	var out := -1.0 if who == 0 else 1.0  # away from the net
	var goal := NET + out * 185.0
	var fall := landing(at, by)
	var jump := 0.0
	if int(fall.x > NET) == who:
		var room := absf(fall.x - NET)
		# Hit it from behind and below; with touches to spare, near the net.
		goal = fall.x + out * lerpf(26.0, 46.0, clampf(room / 300.0, 0.0, 1.0)) + off
		if room > 200.0 and touches == 0:
			goal = fall.x + out * 30.0 + off
		if bold and touches > 0 and room < 190.0:
			var high := landing(at, by, NET_TOP - 60.0)
			if high.y < 0.24 and high.y > 0.05 and absf(men[who].x - goal) < 60.0:
				jump = 1.0
	return Vector2(goal, jump)


## How hard to run to get to a place.
func run_to(who: int, x: float) -> float:
	return clampf((x - men[who].x) / 30.0, -1.0, 1.0)


func _rival() -> Vector2:
	var skill := pow(duel.skill(), 0.6)
	_seen.append([ball, way])
	if _seen.size() > int(lerpf(0.36, 0.06, skill) * 60.0):
		_seen.pop_front()
	var move := think(1, _seen[0][0], _seen[0][1], _off, _bold)
	return Vector2(run_to(1, move.x) * lerpf(0.45, 1.0, skill), move.y)


func _process(delta: float) -> void:
	delta = minf(delta, 0.033)
	advance(delta, _input_of(0), _input_of(1) if duel.two else Vector2.ZERO)
	refresh()


func _input_of(who: int) -> Vector2:
	var keys := duel.keys(who)
	var drag := duel.take_drag(who).x / _by() * GAIN
	var low := MAN if who == 0 else NET + NET_HALF + MAN
	_goals[who] = clampf(_goals[who] + drag, low, low + NET - NET_HALF - MAN * 2.0)
	var jump := 1.0 if duel.swipe(who) == Vector2i.UP or keys.y < -0.5 else 0.0
	if keys.x != 0.0:
		_goals[who] = men[who].x
		return Vector2(keys.x, jump)
	return Vector2(run_to(who, _goals[who]), jump)


func refresh() -> void:
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		_early[0] = 0.0


func _by() -> float:
	return hud.fit(FIELD).size.x / FIELD.x


func to_screen(at: Vector2) -> Vector2:
	return hud.fit(FIELD).position + at * _by()


func _draw() -> void:
	var base := hud.fit(FIELD).position
	var by := _by()
	draw_set_transform(base, 0.0, Vector2(by, by))
	draw_rect(Rect2(-28, FLOOR, FIELD.x + 56, 8), Color.WHITE)
	draw_rect(Rect2(NET - NET_HALF, NET_TOP, NET_HALF * 2.0, FLOOR - NET_TOP), Color.WHITE)
	Shapes.disc(self, Vector2(NET, NET_TOP), NET_HALF + 3.0, Color.WHITE)
	for x: float in [-4.0, FIELD.x + 4.0]:
		draw_line(Vector2(x, 180), Vector2(x, FLOOR), Ui.DIM, 8.0)
	_draw_score()
	if rest <= 0.0 and hang <= 0.0:
		# Where it will come down.
		var fall := landing(ball, way, FLOOR - BALL)
		draw_line(Vector2(fall.x - 26, FLOOR + 22), Vector2(fall.x + 26, FLOOR + 22), Color(0.75, 0.75, 0.75), 6.0)
	for who in 2:
		_man(who)
	draw_set_transform(base, 0.0, Vector2(by, by))
	if ball.y < -BALL:
		draw_colored_polygon(PackedVector2Array([Vector2(ball.x, 8), Vector2(ball.x - 18, 36), Vector2(ball.x + 18, 36)]), Color.WHITE)
	else:
		Shapes.disc(self, ball, BALL + 5.0, Color.BLACK)
		Shapes.disc(self, ball, BALL, Color.WHITE)
		draw_set_transform(base + ball * by, ball.x * 0.02, Vector2(by, by))
		draw_rect(Rect2(-BALL * 0.8, -3.5, BALL * 1.6, 7), Color.BLACK)
		draw_rect(Rect2(-3.5, -BALL * 0.8, 7, BALL * 1.6), Color.BLACK)
	draw_set_transform(base, 0.0, Vector2(by, by))
	# Touches this side has left.
	if hang <= 0.0 and rest <= 0.0:
		for i in TOUCHES:
			var spot := Vector2((86.0 if side == 0 else FIELD.x - 86.0) + (i - 1) * 40.0, FLOOR + 58.0)
			if i < TOUCHES - touches:
				Shapes.disc(self, spot, 11.0, Ui.ACCENT if side == 0 else Color.WHITE)
			else:
				Shapes.ring(self, spot, 11.0, 0.25, Ui.DIM)
	draw_set_transform(Vector2.ZERO)


## A ball of a person with an eye on the ball. Accent on the left, white with a
## black belt on the right.
func _man(who: int) -> void:
	var at := men[who]
	var by := _by()
	var flat := sin(_squash[who] * PI) * 0.13
	draw_set_transform(hud.fit(FIELD).position + (at + Vector2(0, MAN * flat)) * by, 0.0, Vector2(by * (1.0 + flat), by * (1.0 - flat)))
	Shapes.disc(self, Vector2.ZERO, MAN + 4.0, Color.BLACK)
	Shapes.disc(self, Vector2.ZERO, MAN, Ui.ACCENT if who == 0 else Color.WHITE)
	if who == 1:
		draw_rect(Rect2(-MAN * 0.9, 16, MAN * 1.8, 11), Color.BLACK)
	var eye := Vector2(16.0 if who == 0 else -16.0, -18)
	Shapes.disc(self, eye, 19.0, Color.BLACK)
	Shapes.disc(self, eye + (ball - at).normalized() * 8.0, 8.0, Color.WHITE)


func _draw_score() -> void:
	var font := ThemeDB.fallback_font
	var names := ["Left", "Right"] if duel.two else ["You", "Rival %d" % duel._facing]
	draw_string(font, Vector2(0, 26), names[0], HORIZONTAL_ALIGNMENT_LEFT, 300, 30, Ui.ACCENT)
	draw_string(font, Vector2(FIELD.x - 300, 26), names[1], HORIZONTAL_ALIGNMENT_RIGHT, 300, 30)
	for who in 2:
		for i in FIRST_TO:
			var x := 12.0 + i * 32.0
			var spot := Vector2(x if who == 0 else FIELD.x - x, 56)
			if i < duel.points[who]:
				Shapes.disc(self, spot, 11.0, Ui.ACCENT if who == 0 else Color.WHITE)
			else:
				Shapes.ring(self, spot, 10.0, 0.3, Ui.DIM)
