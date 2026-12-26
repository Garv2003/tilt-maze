extends Node2D
## Two a Side: table football for four. Your row of figures slides by itself.
## Hold to trap the ball, let go to kick. The longer you dare to keep it, the
## harder and straighter it flies.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Seats := preload("res://shared/seats.gd")
const Shapes := preload("res://shared/shapes.gd")
const Crew := preload("res://shared/crew.gd")

# The pitch goes from 0 to 1 both ways. Side 0 defends 1, below.
const GOAL := 5
const MOUTH := 0.145  # half the width of a goal
const BODY := 0.046
const BALL := 0.026
const FEET := 0.04  # wider while it waits to trap
const REACH := 0.055  # beyond touching, for a kick
const ROWS := [0.86, 0.36]  # back row and front row of side 0
const KICK := 0.72
const HARD := 0.95  # more for a ball kept a second
const KEEP := 1.5  # seconds before a trapped ball slips away
const TIRED := 0.9  # seconds one can hold without a ball
const PUFF := 0.5  # and then has to wait
const REST := 1.7
const LONGEST := 235.0

enum { PLAY, SCORED, LOBBY }

var rng := RandomNumberGenerator.new()
var phase := LOBBY
var clock := 0.0
var time := 0.0
var ball := Vector2(0.5, 0.5)
var by := Vector2.ZERO
var swing := PackedFloat32Array([0, 0, 0, 0])  # where each row is in its slide
var front: Array[bool] = [false, true, false, true]  # rows swap after every goal
var keeper := -1  # corner that has the ball trapped
var kept := 0.0
var scorer := -1

var hud := Hud.new()
var seats := Seats.new()
var crew := Crew.new()

var _figure := 0  # that holds the ball
var _held_for := PackedFloat32Array([0, 0, 0, 0])
var _puffed := PackedFloat32Array([0, 0, 0, 0])
var _kicks := PackedFloat32Array([0, 0, 0, 0])
var _skill := PackedFloat32Array([0, 0, 0, 0])
var _notes := PackedFloat32Array([0, 0, 0, 0])  # a computer looks again after
var _means := PackedFloat32Array([0, 0, 0, 0])  # how long it wants to keep it
var _slips := PackedFloat32Array([0, 0, 0, 0])
var _last := -1  # side that kicked last
var _trail := PackedVector2Array()


func _ready() -> void:
	hud.setup(self, "two_a_side", "TWO A SIDE", "")
	Shapes.prepare(self)
	seats.setup(hud)
	crew.setup(hud, seats)
	seats.started.connect(_begin)
	crew.pressed.connect(_on_press)
	crew.released.connect(_on_release)
	restart()


func restart() -> void:
	phase = LOBBY
	crew.clear()
	seats.lobby()


func _begin() -> void:
	crew.begin(0)
	hud.show_hint("Hold to trap the ball, let go to kick", 10.0)
	hud.message.text = "First to %d" % GOAL
	time = 0.0
	front = [false, true, false, true]
	for seat in Seats.COUNT:
		swing[seat] = rng.randf() * TAU
		_skill[seat] = crew.skill(seat)
	_kick_off(rng.randi_range(0, 1))


func _kick_off(towards: int) -> void:
	phase = PLAY
	clock = 0.0
	scorer = -1
	keeper = -1
	_last = -1
	ball = Vector2(0.5, 0.5)
	by = Vector2(rng.randf_range(-0.22, 0.22), 0.3 if towards == 0 else -0.3)
	_trail.clear()
	for seat in Seats.COUNT:
		_held_for[seat] = 0.0
		_puffed[seat] = 0.0
		_kicks[seat] = 0.0
		_notes[seat] = 0.0
		seats.light(seat, false)


## Up for side 0, down for side 1.
static func forward(seat: int) -> float:
	return -1.0 if Crew.side(seat) == 0 else 1.0


func row(seat: int) -> float:
	var y: float = ROWS[1 if front[seat] else 0]
	return y if Crew.side(seat) == 0 else 1.0 - y


func many(seat: int) -> int:
	return 3 if front[seat] else 2


func figure(seat: int, which: int, later := 0.0) -> Vector2:
	var at := sin(swing[seat] + later * _pace(seat))
	if front[seat]:
		return Vector2(0.5 + (which - 1) * 0.29 + at * 0.15, row(seat))
	return Vector2(0.5 + (which - 0.5) * 0.3 + at * 0.24, row(seat))


func _pace(seat: int) -> float:
	return (1.5 if front[seat] else 1.15) * (0.55 if crew.held[seat] else 1.0)


func _on_press(seat: int) -> void:
	_held_for[seat] = 0.0
	if _puffed[seat] > 0.0:
		# Hammering only makes it worse.
		_puffed[seat] = PUFF


func _on_release(seat: int) -> void:
	if phase != PLAY or _puffed[seat] > 0.0:
		return
	_kicks[seat] = 1.0
	if keeper == seat:
		_let_fly(seat, clampf(kept, 0.0, 1.0))
		return
	var best := -1
	var near := BODY + BALL + REACH
	for which in many(seat):
		var far := figure(seat, which).distance_to(ball)
		if far < near:
			near = far
			best = which
	if best < 0 or keeper >= 0:
		_puffed[seat] = PUFF
		hud.play("tick", 0.7)
		return
	var off := (ball.x - figure(seat, best).x) / (BODY + BALL)
	by = Vector2(off * 0.75, forward(seat)).normalized() * KICK
	_last = Crew.side(seat)
	hud.play("tap", 1.0)


func _let_fly(seat: int, power: float) -> void:
	keeper = -1
	# Straight on, with a little of the way the row slides.
	var slide := (figure(seat, _figure, 0.05).x - figure(seat, _figure).x) / 0.05
	by = Vector2(slide * 0.5 * (1.0 - power), forward(seat) * (KICK * 0.55 + HARD * power))
	_last = Crew.side(seat)
	hud.play("whoosh" if power > 0.5 else "tap", 1.0 + power * 0.3)


func advance(delta: float) -> void:
	if phase == LOBBY or crew.waits(delta):
		return
	clock += delta
	for seat in Seats.COUNT:
		swing[seat] = fposmod(swing[seat] + _pace(seat) * delta, TAU)
		_kicks[seat] = maxf(0.0, _kicks[seat] - delta * 6.0)
	if phase == SCORED:
		if clock >= REST:
			if seats.points.max() >= GOAL or time > LONGEST:
				_end()
			else:
				for seat in Seats.COUNT:
					front[seat] = not front[seat]
				_kick_off(1 - scorer)
		return
	time += delta
	for seat in Seats.COUNT:
		if crew.minded(seat):
			_think(seat, delta)
		_puffed[seat] -= delta
		_slips[seat] -= delta
		_held_for[seat] = _held_for[seat] + delta if crew.held[seat] else 0.0
		if _held_for[seat] > TIRED and keeper != seat:
			_puffed[seat] = PUFF
	if keeper >= 0:
		_carry(delta)
	else:
		_roll(delta)
	if phase == PLAY and time > LONGEST and seats.points[0] != seats.points[1]:
		_end()
	elif phase == PLAY and time > LONGEST + 30.0:
		_end()


func _end() -> void:
	phase = LOBBY
	var a := seats.points[0]
	var b := seats.points[1]
	crew.finish_sides(-1 if a == b else 0 if a > b else 1, "%d : %d" % [maxi(a, b), mini(a, b)])


func _carry(delta: float) -> void:
	kept += delta
	ball = figure(keeper, _figure) + Vector2(0, forward(keeper) * (BODY + BALL))
	if kept > KEEP:
		# Kept too long: it trickles off.
		var seat := keeper
		_let_fly(seat, 0.0)
		by *= 0.45
		_puffed[seat] = PUFF


func _roll(delta: float) -> void:
	var fast := by.length()
	# It slows down, but never lies still where nobody can reach it.
	fast = maxf(0.3, fast * (1.0 - 0.28 * delta))
	by = by.normalized() * fast
	if absf(by.y) < 0.16:
		by.y = 0.16 * (signf(by.y) if by.y != 0.0 else 1.0)
	ball += by * delta
	if ball.x < BALL or ball.x > 1.0 - BALL:
		ball.x = clampf(ball.x, BALL, 1.0 - BALL)
		by.x = -by.x
		hud.play("tick", 0.8)
	if ball.y < BALL or ball.y > 1.0 - BALL:
		if absf(ball.x - 0.5) < MOUTH:
			if ball.y < -BALL or ball.y > 1.0 + BALL:
				_goal(0 if ball.y < 0.5 else 1)
			return
		ball.y = clampf(ball.y, BALL, 1.0 - BALL)
		by.y = -by.y
		hud.play("tick", 0.8)
	for seat in Seats.COUNT:
		if absf(row(seat) - ball.y) < BODY + BALL:
			_touch(seat)
			if keeper >= 0:
				return


func _touch(seat: int) -> void:
	# A shot goes past the figures of its own side.
	if _last == Crew.side(seat) and by.y * forward(seat) > 0.0:
		return
	var ready := crew.held[seat] and _puffed[seat] <= 0.0
	var wide := BODY + BALL + (FEET if ready else 0.0)
	for which in many(seat):
		var here := figure(seat, which)
		if absf(ball.x - here.x) >= wide or absf(ball.y - here.y) >= BODY + BALL:
			continue
		if ready:
			keeper = seat
			_figure = which
			kept = 0.0
			hud.play("tick", 1.3)
			return
		if _slips[seat] <= 0.0:
			# Nobody minding it: the ball only slips past, a little askew.
			_slips[seat] = 0.4
			by.x += 0.22 * (1.0 if ball.x >= here.x else -1.0)
			by.y *= 0.8
			hud.play("tick", 0.6)


func _goal(side: int) -> void:
	phase = SCORED
	clock = 0.0
	scorer = side
	crew.side_scores(side)
	for seat in Seats.COUNT:
		seats.light(seat, Crew.side(seat) == side)
	hud.play("great")
	hud.shake(10)
	hud.buzz(50)
	hud.burst(place(ball.clamp(Vector2.ZERO, Vector2.ONE)), Ui.ACCENT, 34)


## Would a straight shot from here go in? `wide` is the room it wants.
func open_shot(seat: int, wide: float) -> bool:
	if absf(ball.x - 0.5) > MOUTH - 0.03:
		return false
	var pace := KICK * 0.55 + HARD * minf(kept, 1.0)
	for other in Seats.COUNT:
		if Crew.side(other) == Crew.side(seat) or (row(other) - ball.y) * forward(seat) < 0.0:
			continue
		var when := absf(row(other) - ball.y) / pace
		for which in many(other):
			if absf(figure(other, which, when).x - ball.x) < wide:
				return false
	return true


## Seconds until the ball touches one of this row, or 9 when it goes past.
func coming(seat: int) -> float:
	var gap := row(seat) - ball.y
	if gap * by.y <= 0.0 or by.y * forward(seat) > 0.0 and _last == Crew.side(seat):
		return 9.0
	var when := (absf(gap) - BODY) / absf(by.y)
	var x := ball.x + by.x * when
	for which in many(seat):
		if absf(figure(seat, which, when).x - x) < BODY + BALL + FEET:
			return maxf(0.0, when)
	return 9.0


## Computers see the ball coming, mostly, trap it, and wait for a gap.
func _think(seat: int, delta: float) -> void:
	_notes[seat] -= delta
	if keeper == seat:
		var sure := kept > 0.3 and open_shot(seat, lerpf(0.085, 0.112, _skill[seat]))
		if kept > _means[seat] or sure and _notes[seat] <= 0.0:
			crew.act(seat, false)
			_notes[seat] = 0.3
		return
	if crew.held[seat]:
		if _held_for[seat] > 0.55:
			crew.act(seat, false)
			_notes[seat] = 0.3
		return
	if _notes[seat] <= 0.0 and keeper < 0 and coming(seat) < 0.3:
		if rng.randf() < lerpf(0.17, 0.05, _skill[seat]):
			_notes[seat] = 0.5  # was looking elsewhere
			return
		crew.act(seat, true)
		_notes[seat] = rng.randf_range(0.2, 0.5)
		_means[seat] = rng.randf_range(0.35, 1.2)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	queue_redraw()


func _box() -> Rect2:
	var here := seats.field()
	var side := minf(here.size.x, here.size.y) - 36.0
	return Rect2(here.get_center() - Vector2(side, side) / 2.0, Vector2(side, side))


func place(at: Vector2) -> Vector2:
	var box := _box()
	return box.position + at * box.size


func _draw() -> void:
	if phase == LOBBY:
		return
	var box := _box()
	var unit := box.size.x
	draw_line(place(Vector2(0, 0.5)), place(Vector2(1, 0.5)), Ui.DIM, 4.0)
	Shapes.ring(self, place(Vector2(0.5, 0.5)), unit * 0.12, 0.06, Ui.DIM)
	draw_rect(box, Color.WHITE, false, 7.0)
	for y: float in [0.0, 1.0]:
		var out := -1.0 if y == 0.0 else 1.0
		var from := place(Vector2(0.5 - MOUTH, y))
		var to := place(Vector2(0.5 + MOUTH, y))
		draw_line(from, to, Color.BLACK, 12.0)
		for post: Vector2 in [from, to]:
			draw_line(post - Vector2(0, out * 10.0), post + Vector2(0, out * 20.0), Color.WHITE, 12.0)
		for k in 9:
			var x := lerpf(from.x, to.x, (k + 0.5) / 9.0)
			draw_line(Vector2(x, from.y + out * 4.0), Vector2(x, from.y + out * 18.0), Ui.DIM, 4.0)
	for seat in Seats.COUNT:
		var y := place(Vector2(0, row(seat))).y
		draw_line(Vector2(box.position.x, y), Vector2(box.end.x, y), Color(0.5, 0.5, 0.5), 5.0)
		for which in many(seat):
			_draw_figure(seat, figure(seat, which), unit)
	_draw_ball(unit)
	if phase == SCORED:
		for k in 3:
			var far := fposmod(clock * 0.9 + k / 3.0, 1.0)
			Shapes.ring(self, place(ball.clamp(Vector2.ZERO, Vector2.ONE)), (0.05 + far * 0.4) * unit, 0.1, Color(Ui.ACCENT, 1.0 - far))


## Side 0 is black with a white edge, side 1 is white.
func _draw_figure(seat: int, at: Vector2, unit: float) -> void:
	var up := forward(seat)
	var here := place(at + Vector2(0, up * 0.022 * _kicks[seat]))
	var size := BODY * unit
	var white := Crew.side(seat) == 1
	var tired := _puffed[seat] > 0.0
	var ink := Color(0.55, 0.55, 0.55) if tired else Color.WHITE
	# Feet in front while it waits to trap the ball.
	if crew.held[seat] and not tired:
		draw_line(here + Vector2(-size * 1.7, up * size * 0.95), here + Vector2(size * 1.7, up * size * 0.95), Color.WHITE, 9.0)
	Shapes.disc(self, here, size + 4.0, Color.BLACK)
	Shapes.disc(self, here, size, ink)
	if not white:
		Shapes.disc(self, here, size - 6.0, Color.BLACK)
	Seats.mark(self, seat, here, size * 0.55, Color.BLACK if white else ink, ink if white else Color.BLACK)


func _draw_ball(unit: float) -> void:
	var here := place(ball)
	var size := BALL * unit
	if phase == PLAY and keeper < 0:
		for k in 4:
			Shapes.disc(self, here - by * unit * 0.022 * (k + 1), size * (0.8 - k * 0.17), Color(1, 1, 1, 0.45 - k * 0.1))
	elif keeper >= 0:
		# It swells with the power kept in it.
		size *= 1.0 + 0.35 * minf(kept, 1.0)
		here += Vector2(sin(kept * 60.0), 0) * 3.0 * minf(kept, 1.0)
	Shapes.disc(self, here, size + 5.0, Color.BLACK)
	Shapes.disc(self, here, size, Ui.ACCENT)
