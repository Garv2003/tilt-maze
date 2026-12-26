extends Node2D
## Corner Flip: every corner has a goal and one flipper. Press to bat the balls
## away; the tip of the flipper hits hardest. Whoever lets in seven ends the
## match, and the fewest let in wins.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Seats := preload("res://shared/seats.gd")
const Shapes := preload("res://shared/shapes.gd")
const Discs := preload("res://shared/discs.gd")

enum { LOBBY, PLAY, REST }

const SIDE := 10.0
const CORNER := 3.0  # the goal runs across the corner from this far to this far
const BALL := 0.36
const LONG := 2.95  # flipper
const THICK := 0.2
const LOW := 0.72  # radians behind the goal line at rest
const HIGH := 0.5  # and in front of it at the end of a flip
const FLIP := 0.085  # seconds up
const STAY := 0.07
const BACK := 0.16
const TIRED := 0.5  # then it needs a rest, or flipping all the time would do
const STUD := 0.45  # a round stud at the far end of each goal, where no flipper reaches
const OPEN := 3.3  # so this much of the goal line is open
const SAVES := 7
const LONGEST := 95.0
const FAST := 13.0
const POST := 0.75  # radius of the round post in the middle
const JOIN := [0.0, 14.0, 34.0]  # when each ball comes in
const PAUSE := 1.1  # before a ball comes back

var rng := RandomNumberGenerator.new()
var phase := LOBBY
var clock := 0.0
var left: Array[int] = [SAVES, SAVES, SAVES, SAVES]
var discs := Discs.new()
var out := PackedFloat32Array([0, 0, 0])  # seconds until a ball comes back, 0 while it is on
var flips := PackedFloat32Array([-1, -1, -1, -1])  # seconds since the flip, below 0 at rest

var hud := Hud.new()
var seats := Seats.new()
var _skill := 0.0  # asked once a match, because it reads a file
var _spare := 0.0
var _goals: Array = []  # of each seat: [pivot, along the goal line, into the field]
var _pivots := PackedVector2Array()
var _studs := PackedVector2Array()
var _inwards := PackedVector2Array()
var _judged: Array = [{}, {}, {}, {}]  # ball -> seconds until the computer flips
var _touch_at := PackedFloat32Array([0, 0, 0])
var _trail: Array = [[], [], []]


func _ready() -> void:
	hud.setup(self, "corner_flip", "CORNER FLIP", "")
	seats.setup(hud)
	seats.started.connect(_begin)
	seats.pressed.connect(flip)
	Shapes.prepare(self)
	# Seat 0 is bottom left; the others are the same turned a quarter each.
	var middle := Vector2(SIDE, SIDE) / 2.0
	for seat in Seats.COUNT:
		var turned := seat * PI / 2.0
		var pivot := (Vector2(0, SIDE - CORNER) - middle).rotated(turned) + middle
		var end := (Vector2(CORNER, SIDE) - middle).rotated(turned) + middle
		var along := (end - pivot).normalized()
		_pivots.append(pivot)
		_studs.append(end - along * 0.2)
		_inwards.append((middle - (pivot + end) / 2.0).normalized())
		_goals.append([pivot, along, (middle - (pivot + end) / 2.0).normalized()])
	restart()


func restart() -> void:
	phase = LOBBY
	_clear()
	seats.lobby()
	refresh()


func _clear() -> void:
	clock = 0.0
	left = [SAVES, SAVES, SAVES, SAVES]
	discs = Discs.new()
	discs.size = Vector2(SIDE, SIDE)
	discs.drag = 0.0
	discs.cushion = 1.0
	discs.lively = 1.0
	discs.mouth = 0.0
	flips.fill(-1.0)
	_judged = [{}, {}, {}, {}]
	_trail = [[], [], []]
	for i in JOIN.size():
		discs.add(Discs.AWAY, BALL)
		out[i] = JOIN[i] + 0.8


func _begin() -> void:
	_clear()
	_skill = seats.skill()
	phase = PLAY
	for seat in Seats.COUNT:
		seats.points[seat] = SAVES
	seats.queue_redraw()
	hud.score("Seven lives")
	hud.show_hint("Press to flip when a ball comes", 9.0)


func flip(seat: int) -> void:
	if phase == PLAY and flips[seat] < 0.0:
		flips[seat] = 0.0
		if seats.human[seat]:
			hud.play("tick", 1.4)


## Where the flipper points: radians in front of the goal line.
func angle(seat: int) -> float:
	var time := flips[seat]
	if time < 0.0:
		return -LOW
	if time < FLIP:
		return lerpf(-LOW, HIGH, time / FLIP)
	return lerpf(HIGH, -LOW, clampf((time - FLIP - STAY) / BACK, 0.0, 1.0))


func tip(seat: int) -> Vector2:
	var goal: Array = _goals[seat]
	return goal[0] + (goal[1] * cos(angle(seat)) + goal[2] * sin(angle(seat))) * LONG


## Balls roll quicker the longer it lasts.
func pace() -> float:
	return lerpf(3.4, 7.2, clampf(clock / 65.0, 0.0, 1.0))


func advance(delta: float) -> void:
	if phase == LOBBY:
		return
	clock += delta
	if phase == REST:
		if clock >= 1.6:
			phase = LOBBY
			seats.finish()
		return
	for seat in Seats.COUNT:
		if not seats.human[seat]:
			_think(seat, delta)
	_spare += delta
	while _spare >= Discs.DT * 0.999 and phase == PLAY:
		_spare -= Discs.DT
		_step(Discs.DT)
	if discs.knock > 0.5:
		hud.play("tap", 1.2)
	elif discs.thud > 1.0:
		hud.play("tick", 0.7)
	discs.knock = 0.0
	discs.thud = 0.0
	if clock >= LONGEST and phase == PLAY:
		_end()


func _step(dt: float) -> void:
	for seat in Seats.COUNT:
		if flips[seat] >= 0.0:
			flips[seat] += dt
			if flips[seat] > FLIP + STAY + BACK:
				seats.act(seat, false)
			if flips[seat] > FLIP + STAY + BACK + TIRED:
				flips[seat] = -1.0
	for i in out.size():
		if out[i] > 0.0:
			out[i] -= dt
			if out[i] <= 0.0:
				_serve(i)
	discs.step()
	for i in discs.at.size():
		if not discs.in_play(i):
			continue
		_touch_at[i] -= dt
		_post(i, Vector2(5, 5), POST)
		# Only the corner it is in matters.
		var way := discs.at[i] - Vector2(5, 5)
		var near := (0 if way.y > 0.0 else 1) if way.x < 0.0 else (2 if way.y < 0.0 else 3)
		_bat(i, near)
		_post(i, _studs[near], STUD)
		var speed := discs.velocity[i].length()
		if speed < 0.01:
			discs.velocity[i] = Vector2.from_angle(rng.randf() * TAU)
			speed = 1.0
		# A hard shot slows down to the common pace, and nothing ever stops.
		discs.velocity[i] *= minf(FAST, lerpf(speed, pace(), 1.0 - exp(-0.55 * dt))) / speed
		if (discs.at[i] - _pivots[near]).dot(_inwards[near]) < -0.8:
			_let_in(i, near)


## From beside the post towards somebody, never the one who just let it in.
func _serve(ball: int, but := -1) -> void:
	out[ball] = 0.0
	var seat := rng.randi_range(0, 3)
	if seat == but:
		seat = Seats.next_seat(seat)
	var goal: Array = _goals[seat]
	var way: Vector2 = (goal[0] + goal[1] * rng.randf_range(0.4, 3.0) - Vector2(5, 5)).normalized()
	discs.place(ball, Vector2(5, 5) + way * (POST + BALL + 0.1))
	discs.velocity[ball] = way * pace() * 0.85
	_trail[ball] = []
	_forget(ball)
	hud.play("open", 1.3)


func _post(ball: int, middle: Vector2, wide: float) -> void:
	var by := discs.at[ball] - middle
	if by.length() < wide + BALL and by.length() > 0.01:
		var normal := by.normalized()
		discs.at[ball] = middle + normal * (wide + BALL)
		var closing := discs.velocity[ball].dot(normal)
		if closing < 0.0:
			# A little askew, or a ball could run to and fro for ever.
			discs.velocity[ball] = (discs.velocity[ball] - normal * closing * 2.0).rotated(rng.randf_range(-0.12, 0.12))
			hud.play("tick", 0.9)
			_forget(ball)


func _bat(ball: int, seat: int) -> void:
	var at := discs.at[ball]
	if (at - _pivots[seat]).dot(_inwards[seat]) > LONG:
		return
	var goal: Array = _goals[seat]
	var from: Vector2 = goal[0]
	var to := tip(seat)
	var near := Geometry2D.get_closest_point_to_segment(at, from, to)
	var by := at - near
	var swinging := flips[seat] >= 0.0 and flips[seat] < FLIP
	var least := BALL + THICK
	var ahead := (to - from).normalized().orthogonal()
	if ahead.dot(goal[2]) < 0.0:
		ahead = -ahead
	if swinging:
		# It sweeps far in one step, so look at the way it is about to go too.
		var flat := (at - from).dot((to - from).normalized())
		var over := (at - from).dot(ahead)
		if flat < 0.1 or flat > LONG + BALL * 0.7 or over < -BALL * 1.5 or over > least + 0.35:
			return
		if _touch_at[ball] > 0.0:
			# Already struck: the flipper may not pass it.
			discs.at[ball] += ahead * maxf(0.0, least + 0.02 - over)
			return
		_touch_at[ball] = 0.12
		var part := clampf(flat / LONG, 0.0, 1.0)
		discs.velocity[ball] = (ahead * 0.93 + goal[2] * 0.3).normalized().rotated((0.5 - part) * 0.25) * lerpf(4.5, FAST, part * part)
		discs.at[ball] = from + (to - from).normalized() * flat + ahead * maxf(over, least + 0.02)
		hud.play("hit", 0.9 + part * 0.5)
		if seats.human[seat]:
			hud.buzz(14)
		if part > 0.8:
			hud.burst(to_screen(at), Color.WHITE, 8)
		_forget(ball)
	elif by.length() < least and by.length() > 0.001:
		var normal := by.normalized()
		discs.at[ball] = near + normal * least
		var closing := discs.velocity[ball].dot(normal)
		if closing < 0.0:
			discs.velocity[ball] -= normal * closing * 1.55
			discs.thud = maxf(discs.thud, -closing)
			_forget(ball)


func _let_in(ball: int, seat: int) -> void:
	discs.take(ball)
	out[ball] = PAUSE
	left[seat] -= 1
	seats.score(seat, -1)
	hud.play("bad", 1.1)
	hud.shake(6)
	hud.buzz(35)
	hud.burst(seats.corner(seat), Color.WHITE, 16)
	if left[seat] <= 0:
		_end()


func _end() -> void:
	phase = REST
	clock = 0.0
	var most: int = left.max()
	for seat in Seats.COUNT:
		seats.light(seat, left[seat] == most)
		seats.out[seat] = left[seat] == 0
	hud.play("great")
	hud.show_hint("%s let in seven" % Seats.NAMES[left.find(0)] if left.has(0) else "Time is up", 3.0)


# --- The computer -----------------------------------------------------------

func _forget(ball: int) -> void:
	for seat in Seats.COUNT:
		_judged[seat].erase(ball)


## Seconds until this ball can be hit by this flipper, or 99 if it goes elsewhere.
func due(ball: int, seat: int) -> float:
	if not discs.in_play(ball):
		return 99.0
	var goal: Array = _goals[seat]
	var from: Vector2 = discs.at[ball] - goal[0]
	var closing := -discs.velocity[ball].dot(goal[2])
	if closing < 0.3:
		return 99.0
	# Best met a little behind the goal line, where the sweep has begun.
	var time: float = (from.dot(goal[2]) - 0.15) / closing
	var along: float = from.dot(goal[1]) + discs.velocity[ball].dot(goal[1]) * time
	return time if time > -0.12 and along > 0.0 and along < OPEN else 99.0


func _think(seat: int, delta: float) -> void:
	var skill := _skill
	for i in discs.at.size():
		if _judged[seat].has(i):
			_judged[seat][i] -= delta
			if _judged[seat][i] <= 0.0 and _judged[seat][i] > -0.1:
				seats.act(seat, true)
				_judged[seat][i] = -9.0
			continue
		var time := due(i, seat)
		if time < 0.45:
			_judged[seat][i] = maxf(0.001, time - FLIP * 0.6 + rng.randfn() * lerpf(0.2, 0.06, skill))
			if rng.randf() < lerpf(0.2, 0.05, skill):
				_judged[seat][i] = -9.0


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


# --- Drawing ----------------------------------------------------------------

func refresh() -> void:
	if phase == PLAY:
		for i in discs.at.size():
			if discs.in_play(i):
				_trail[i].append(discs.at[i])
				if _trail[i].size() > 9:
					_trail[i].pop_front()
	queue_redraw()


func _unit() -> float:
	var room := seats.field()
	return minf(room.size.x, room.size.y) / (SIDE + 0.3)


func to_screen(at: Vector2) -> Vector2:
	return seats.field().get_center() + (at - Vector2(SIDE, SIDE) / 2.0) * _unit()


func _draw() -> void:
	if phase == LOBBY:
		return
	var unit := _unit()
	for seat in Seats.COUNT:
		var goal: Array = _goals[seat]
		var next: Array = _goals[Seats.next_seat(seat)]
		var from: Vector2 = goal[0]
		var end: Vector2 = from + goal[1] * CORNER * sqrt(2.0)
		# The wall runs from this goal's pivot to the end of the next one.
		draw_line(to_screen(from), to_screen(next[0] + next[1] * CORNER * sqrt(2.0)), Color.WHITE, 8.0)
		draw_dashed_line(to_screen(from), to_screen(end), Ui.DIM, 4.0, 14.0)
	for seat in Seats.COUNT:
		Shapes.disc(self, to_screen(_studs[seat]), STUD * unit, Color.WHITE)
		Shapes.disc(self, to_screen(_studs[seat]), STUD * unit - 7.0, Color(0.2, 0.2, 0.2))
	var middle := to_screen(Vector2(5, 5))
	Shapes.disc(self, middle, POST * unit, Color.WHITE)
	Shapes.disc(self, middle, POST * unit - 7.0, Color(0.2, 0.2, 0.2))
	for i in discs.at.size():
		if not discs.in_play(i):
			continue
		var trail: Array = _trail[i]
		for j in trail.size():
			Shapes.disc(self, to_screen(trail[j]), BALL * unit * (0.25 + j * 0.05), Color(1, 1, 1, 0.05 + j * 0.03))
		Shapes.disc(self, to_screen(discs.at[i]), BALL * unit, Color.WHITE)
	var alone := seats.human.count(true) == 1
	for seat in Seats.COUNT:
		var tone := Ui.ACCENT if alone and seats.human[seat] else Color.WHITE
		if flips[seat] > FLIP + STAY + BACK:
			tone = tone.darkened(0.5)
		var from := to_screen(_goals[seat][0])
		var to := to_screen(tip(seat))
		draw_line(from, to, Color.BLACK, THICK * unit * 2.0 + 10.0)
		Shapes.disc(self, to, THICK * unit + 5.0, Color.BLACK)
		draw_line(from, to, tone, THICK * unit * 2.0)
		Shapes.disc(self, to, THICK * unit, tone)
		Shapes.disc(self, from, THICK * unit * 1.45, tone)
		Shapes.disc(self, from, 6.0, Color.BLACK)
