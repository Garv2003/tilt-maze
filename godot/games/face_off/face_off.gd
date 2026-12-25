extends Node2D
## Face Off: hit the puck into the far goal. Every goal you let in makes your own
## goal narrower, so whoever is behind defends more easily.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Duel := preload("res://shared/duel.gd")

const FIELD := Vector2(660, 980)
## Room round the table for the goals, which lie just outside it.
const EDGE := Vector2(12, 40)
const PUCK := 28.0
const MALLET := 48.0
const GOAL := 350.0
const NARROWER := 24.0  # per goal let in
const FASTEST := 1300.0  # puck
const HEAT := 0.07  # each hit without a goal makes the puck this much livelier
const HAND := 2600.0  # fastest a mallet can be moved
const KEYS := 760.0
const SLIDE := 0.2  # share of its speed the puck loses in a second
const REST := 1.2
const LONGEST := 5.0  # seconds the puck may stay in one half

var rng := RandomNumberGenerator.new()
var over := false
var rest := 0.0
var puck := FIELD / 2.0
var vel := Vector2.ZERO
var hands: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]  # the two mallets
var let_in: Array[int] = [0, 0]

var hud := Hud.new()
var duel := Duel.new()
var _hand_vel: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _kept := 0.0  # seconds the puck has been in this half
var _half := 0
var _rally := 0
var _trail := PackedVector2Array()
var _flash := 1.0
var _hit := [1.0, 1.0]
var _scored := -1
var _seen: Array[Array] = []  # puck and speed as the rival saw them
var _aim := Vector2.ZERO  # how wrong the rival is this time
var _bold := true
var _mood := 0.0


func _ready() -> void:
	hud.setup(self, "face_off", "FACE OFF", "")
	duel.setup(self, hud, 5)
	restart()


func restart() -> void:
	over = false
	let_in = [0, 0]
	duel.begin("DRAG YOUR MALLET TO HIT THE PUCK")
	hands = [Vector2(FIELD.x / 2.0, FIELD.y - 150.0), Vector2(FIELD.x / 2.0, 150.0)]
	_serve(0)


## The puck starts in the half of the side that let the last goal in.
func _serve(side: int) -> void:
	puck = Vector2(FIELD.x / 2.0, FIELD.y / 2.0 + (110.0 if side == 0 else -110.0))
	vel = Vector2.ZERO
	rest = 0.0
	_kept = 0.0
	_rally = 0
	_half = side
	_scored = -1
	_trail.clear()
	_seen.clear()


func goal_width(side: int) -> float:
	# Early rivals have more to guard.
	var easy := 0.0 if side == 0 or duel.two else 90.0 * pow(1.0 - duel.skill(), 3.0)
	return GOAL + easy - let_in[side] * NARROWER


## Moves are how far each mallet is pulled in this frame.
func advance(delta: float, first: Vector2, second := Vector2.ZERO) -> void:
	_flash += delta
	_hit[0] += delta
	_hit[1] += delta
	if over:
		return
	if not duel.two:
		second = _rival(delta)
	var moves: Array[Vector2] = [first.limit_length(HAND * delta), second.limit_length(HAND * delta)]
	var steps := ceili(maxf(vel.length() * delta, maxf(moves[0].length(), moves[1].length())) / 12.0)
	steps = maxi(steps, 1)
	for i in steps:
		for side in 2:
			_move_hand(side, moves[side] / steps, delta / steps)
		if rest <= 0.0:
			_move_puck(delta / steps)
	if rest > 0.0:
		rest -= delta
		if rest <= 0.0:
			if duel.done():
				over = true
				duel.finish()
			else:
				_serve(1 - _scored)
		return
	vel *= exp(-SLIDE * delta)
	_trail.append(puck)
	if _trail.size() > 12:
		_trail.remove_at(0)
	# Nobody may keep the puck for ever, and it can never lie out of reach.
	var half := int(puck.y < FIELD.y / 2.0)
	_kept = _kept + delta if half == _half else 0.0
	_half = half
	if _kept > LONGEST:
		_serve(1 - half)
		hud.show_hint("TOO SLOW: THE PUCK CHANGES SIDES", 2.0)
		hud.play("tick", 0.6)


func _move_hand(side: int, by: Vector2, delta: float) -> void:
	var before := hands[side]
	var top := FIELD.y / 2.0 + MALLET if side == 0 else MALLET
	var end := FIELD.y - MALLET if side == 0 else FIELD.y / 2.0 - MALLET
	hands[side] = Vector2(clampf(before.x + by.x, MALLET, FIELD.x - MALLET), clampf(before.y + by.y, top, end))
	_hand_vel[side] = (hands[side] - before) / delta


func _move_puck(delta: float) -> void:
	puck += vel * delta
	for side in 2:
		var gap := puck - hands[side]
		if gap.length() >= PUCK + MALLET:
			continue
		var way := gap.normalized() if gap != Vector2.ZERO else Vector2(0, 1 - side * 2)
		puck = hands[side] + way * (PUCK + MALLET)
		var closing := (vel - _hand_vel[side]).dot(way)
		if closing < 0.0:
			vel -= way * closing * 1.85
			_rally = mini(_rally + 1, 14)
			# Every hit sends the puck somewhere, and long rallies speed up.
			var lively := 1.0 + _rally * HEAT
			vel = vel.normalized() * clampf(vel.length(), 420.0 * lively, FASTEST * lively)
			var hard := clampf(-closing / 1500.0, 0.0, 1.0)
			_hit[side] = 0.0
			hud.play("hit" if hard > 0.5 else "tap", 0.8 + hard * 0.5)
			hud.buzz(int(8 + hard * 18))
			if hard > 0.5:
				hud.burst(to_screen(puck - way * PUCK), Color.WHITE, 8)
				hud.shake(hard * 5.0)
	_walls()
	# A puck squeezed against a wall pushes the mallet back instead.
	for side in 2:
		var gap := hands[side] - puck
		if gap.length() < PUCK + MALLET - 0.5:
			hands[side] = puck + (gap.normalized() if gap != Vector2.ZERO else Vector2.RIGHT) * (PUCK + MALLET)


func _walls() -> void:
	var before := vel
	if puck.x < PUCK or puck.x > FIELD.x - PUCK:
		puck.x = clampf(puck.x, PUCK, FIELD.x - PUCK)
		vel.x = absf(vel.x) * (1.0 if puck.x < FIELD.x / 2.0 else -1.0) * 0.92
	for side in 2:
		var line := FIELD.y if side == 0 else 0.0
		var out := 1.0 if side == 0 else -1.0
		if (line - puck.y) * out > PUCK:
			continue
		var room := goal_width(side) / 2.0
		if absf(puck.x - FIELD.x / 2.0) < room - PUCK * 0.35:
			if (puck.y - line) * out > PUCK * 0.6:
				_goal(side)
			return
		puck.y = line - out * PUCK
		vel.y = -out * absf(vel.y) * 0.92
	if before != vel and before.length() > 120.0:
		hud.play("tick", 0.8 + before.length() / 2500.0)


func _goal(side: int) -> void:
	_scored = 1 - side
	let_in[side] += 1
	rest = REST
	_flash = 0.0
	duel.point(1 - side)
	hud.play("bad" if side == 0 and not duel.two else "great")
	hud.shake(10)
	hud.buzz(40)
	for i in 3:
		hud.burst(to_screen(Vector2(FIELD.x / 2.0 + (i - 1) * 60.0, puck.y)), Ui.ACCENT if side == 1 else Color.WHITE, 12)


## The rival sees the puck late, reaches for roughly the right place, and gets
## quicker and truer up the ladder.
func _rival(delta: float) -> Vector2:
	var skill := duel.skill()
	_seen.append([puck, vel])
	if _seen.size() > int(lerpf(0.34, 0.1, skill) * 60.0):
		_seen.pop_front()
	_mood -= delta
	if _mood <= 0.0:
		_mood = rng.randf_range(0.5, 1.1)
		_aim = Vector2(rng.randfn(), rng.randfn()) * lerpf(115.0, 8.0, skill)
		_bold = rng.randf() < lerpf(0.65, 1.0, skill)
	if rest > 0.0:
		return (Vector2(FIELD.x / 2.0, 150.0) - hands[1]).limit_length(400.0 * delta)
	var at: Vector2 = _seen[0][0]
	var by: Vector2 = _seen[0][1]
	return reach(1, at, by, _aim, _bold, lerpf(250.0, 1250.0, skill)) * delta


## The speed a mallet needs now to play well. The bot of test.gd uses it too.
func reach(side: int, at: Vector2, by: Vector2, wrong: Vector2, bold: bool, fast: float) -> Vector2:
	# Worked out as if this side were the lower one.
	var me := hands[side]
	if side == 1:
		me.y = FIELD.y - me.y
		at.y = FIELD.y - at.y
		by.y = -by.y
	var to := Vector2(FIELD.x / 2.0 + (at.x - FIELD.x / 2.0) * 0.35, FIELD.y - 130.0)
	var pace := fast * 0.6
	var mine := at.y > FIELD.y / 2.0 - 10.0
	if at.y > me.y - 10.0 and mine:
		# The puck is behind: go round it, never through it into the own goal.
		var beside := 1.0 if at.x < FIELD.x / 2.0 else -1.0
		to = Vector2(at.x + beside * (PUCK + MALLET + 14.0), FIELD.y - MALLET)
		pace = fast
	elif by.y > 260.0:
		# Coming in: stand where it will cross the line of defence.
		var wait := maxf(0.0, (FIELD.y - 170.0 - at.y) / by.y)
		var x := pingpong(at.x + by.x * wait - PUCK, FIELD.x - PUCK * 2.0) + PUCK
		to = Vector2(x + wrong.x, FIELD.y - 130.0)
		pace = fast
	elif mine and bold:
		# Get behind it, then drive through it at the goal.
		var meet := at + by * 0.12
		var goal := Vector2(FIELD.x / 2.0 + wrong.x * 1.5, 0.0)
		var line := (goal - meet).normalized()
		var behind := meet - line * (PUCK + MALLET + 34.0)
		if me.distance_to(behind) < 44.0 or (me - meet).normalized().dot(-line) > 0.93:
			to = meet + line * 60.0
			pace = fast * 1.15
		else:
			to = behind
			pace = fast * 0.9
	var move := (to - me) * 9.0
	move = move.limit_length(pace)
	if side == 1:
		move.y = -move.y
	return move


func _process(delta: float) -> void:
	var dt := minf(delta, 0.033)
	var by := FIELD.x / table().size.x
	advance(dt, _pull(0, by, dt), _pull(1, by, dt) if duel.two else Vector2.ZERO)
	refresh()


func _pull(side: int, by: float, delta: float) -> Vector2:
	return duel.take_drag(side) * by * 1.2 + duel.keys(side) * KEYS * delta


func refresh() -> void:
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	# A real mouse needs no button; a finger also sends these.
	if event is InputEventMouseMotion and event.button_mask == 0 and not duel.two \
			and event.device != InputEvent.DEVICE_ID_EMULATION and rest <= 0.0:
		var field := table()
		duel.drags[0] = ((event.position - field.position) * FIELD.x / field.size.x - hands[0]) * field.size.x / FIELD.x / 1.2


## The table on the screen.
func table() -> Rect2:
	var all := hud.fit(FIELD + EDGE * 2.0)
	var by := all.size.x / (FIELD.x + EDGE.x * 2.0)
	return Rect2(all.position + EDGE * by, FIELD * by)


func to_screen(at: Vector2) -> Vector2:
	var field := table()
	return field.position + at * field.size.x / FIELD.x


func _draw() -> void:
	var field := table()
	var by := field.size.x / FIELD.x
	draw_set_transform(field.position, 0.0, Vector2(by, by))
	draw_line(Vector2(0, FIELD.y / 2.0), Vector2(FIELD.x, FIELD.y / 2.0), Ui.DIM, 4.0)
	draw_circle(FIELD / 2.0, 90.0, Ui.DIM, false, 4.0, true)
	draw_line(Vector2(0, 0), Vector2(0, FIELD.y), Color.WHITE, 8.0)
	draw_line(Vector2(FIELD.x, 0), Vector2(FIELD.x, FIELD.y), Color.WHITE, 8.0)
	for side in 2:
		var y := FIELD.y if side == 0 else 0.0
		var room := goal_width(side) / 2.0
		var left := FIELD.x / 2.0 - room
		var right := FIELD.x / 2.0 + room
		draw_line(Vector2(-4, y), Vector2(left, y), Color.WHITE, 8.0)
		draw_line(Vector2(right, y), Vector2(FIELD.x + 4, y), Color.WHITE, 8.0)
		# The goal mouth: solid for below, dashed for above.
		var tone := Ui.ACCENT if side == 0 else Color.WHITE
		var inner := y + (12.0 if side == 0 else -12.0)
		if side == 0:
			draw_line(Vector2(left, inner), Vector2(right, inner), tone, 8.0)
		else:
			draw_dashed_line(Vector2(left, inner), Vector2(right, inner), tone, 8.0, 18.0)
		for x in [left, right]:
			draw_circle(Vector2(x, y), 11.0, Color.WHITE, true, -1.0, true)
	if _flash < 0.4 and _scored >= 0:
		var y := 0.0 if _scored == 0 else FIELD.y
		draw_circle(Vector2(FIELD.x / 2.0, y), 60.0 + _flash * 250.0, Color(1, 1, 1, 1.0 - _flash / 0.4), false, 8.0, true)

	for i in range(1, _trail.size()):
		var share := float(i) / _trail.size()
		draw_line(_trail[i - 1], _trail[i], Color(0.5 * share, 0.5 * share, 0.5 * share), PUCK * 1.6 * share)
	for side in 2:
		var at := hands[side]
		var wide := MALLET + maxf(0.0, 0.12 - _hit[side]) * 60.0
		draw_circle(at, wide + 5.0, Color.BLACK, true, -1.0, true)
		if side == 0:
			draw_circle(at, wide, Ui.ACCENT, true, -1.0, true)
			draw_circle(at, wide * 0.5, Color.BLACK, false, 6.0, true)
		else:
			draw_circle(at, wide - 6.0, Color.WHITE, false, 12.0, true)
			draw_circle(at, wide * 0.36, Color.WHITE, true, -1.0, true)
	if rest <= 0.0 or rest > REST - 0.25:
		# A square mark inside keeps the puck apart from the mallets.
		draw_circle(puck, PUCK + 5.0, Color.BLACK, true, -1.0, true)
		draw_circle(puck, PUCK, Color.WHITE, true, -1.0, true)
		draw_rect(Rect2(puck - Vector2(10, 10), Vector2(20, 20)), Color.BLACK)
