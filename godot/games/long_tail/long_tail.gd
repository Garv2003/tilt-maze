extends Node2D
## Long Tail: a smooth ribbon that never stops and grows with every dot. Circle
## a dot before eating it and it pays five times as much, but the circle is
## made of your own tail.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")

const FIELD := Vector2(9.0, 12.4)
const WIDTH := 0.46
const GAP := 0.1  # between two points of the tail
const NECK := 13  # points behind the head that can not be hit
const TURN := 0.8  # tightest turning radius
const START_SPEED := 2.2
const MAX_SPEED := 4.8
const START_LENGTH := 2.0
const REACH := 0.62  # how close the head must come to eat
const LOOP := TAU * 0.92
const LOOP_WORTH := 5
const DOT_EDGE := 1.7  # dots stay this far from walls, so all can be circled

var rng := RandomNumberGenerator.new()
var head := Vector2.ZERO
var angle := 0.0
var tail := PackedVector2Array()  # oldest point first
var length := START_LENGTH
var dot := Vector2.ZERO
var turned := 0.0  # signed angle travelled around the dot
var looped := false
var eaten := 0
var loops := 0
var score := 0
var over := false

var hud := Hud.new()

var _grow := 0.0
var _danger := 0.0
var _finger := -1
var _aim := Vector2.ZERO
var _time := 0.0
var _loop_from := 0.0
var _box := StyleBoxFlat.new()


func _ready() -> void:
	hud.setup(self, "long_tail", "LONG TAIL", "HOLD WHERE THE RIBBON SHOULD GO")
	_box.draw_center = false
	_box.set_border_width_all(5)
	_box.set_corner_radius_all(18)
	restart()


func restart() -> void:
	head = Vector2(FIELD.x / 2.0, FIELD.y * 0.7)
	angle = -PI / 2
	length = START_LENGTH
	tail.clear()
	for i in range(int(START_LENGTH / GAP), -1, -1):
		tail.append(head + Vector2(0, i * GAP))
	_grow = 0.0
	eaten = 0
	loops = 0
	score = 0
	over = false
	_danger = 0.0
	_finger = -1
	_time = 0.0
	hud.score(0)
	_place_dot()


func speed() -> float:
	return minf(START_SPEED + eaten * 0.055, MAX_SPEED)


## Seconds the ribbon waits at a wall or its tail before the run ends. Turning
## away in time saves it. Long at first, so newcomers get to know the turning.
func grace() -> float:
	return 2.0 if eaten < 3 else maxf(0.8 - (eaten - 3) * 0.05, 0.2)


## Worth of the dot right now.
func worth() -> int:
	return LOOP_WORTH if looped else 1


func _place_dot() -> void:
	var best := Vector2.ZERO
	var top := -INF
	for i in 24:
		var at := Vector2(
			rng.randf_range(DOT_EDGE, FIELD.x - DOT_EDGE), rng.randf_range(DOT_EDGE, FIELD.y - DOT_EDGE)
		)
		var room := 9.0
		for j in range(0, tail.size(), 4):
			room = minf(room, at.distance_to(tail[j]))
		room = minf(room, 1.6)
		var value := room - (2.0 if at.distance_to(head) < 2.6 else 0.0)
		if value > top:
			top = value
			best = at
		if value >= 1.6:
			break
	dot = best
	turned = 0.0
	looped = false
	_loop_from = (head - dot).angle()


func touches(at: Vector2, last: int) -> bool:
	# The head may overlap a wall by a third of its width.
	var edge := WIDTH * 0.17
	if at.x < edge or at.y < edge or at.x > FIELD.x - edge or at.y > FIELD.y - edge:
		return true
	var near := WIDTH * 0.7
	for i in last:
		if tail[i].distance_squared_to(at) < near * near:
			return true
	return false


## `turn` is -1..1, from full left to full right.
func advance(delta: float, turn: float) -> void:
	if over:
		return
	_time += delta
	angle = wrapf(angle + clampf(turn, -1, 1) * speed() / TURN * delta, -PI, PI)
	var before := (head - dot).angle()
	var to := head + Vector2.from_angle(angle) * speed() * delta

	if touches(to, tail.size() - NECK):
		if _danger == 0.0:
			hud.play("tick", 0.6)
		_danger += delta
		if _danger >= grace():
			over = true
			hud.shake(12)
			hud.burst(to_screen(head), Color.WHITE, 24)
			hud.finish(score)
		return
	_danger = 0.0
	head = to

	if head.distance_to(tail[-1]) >= GAP:
		tail.append(head)
		if _grow > 0.0:
			_grow -= GAP
			length += GAP
		while tail.size() * GAP > length:
			tail.remove_at(0)

	turned += angle_difference(before, (head - dot).angle())
	if not looped and absf(turned) >= LOOP:
		looped = true
		hud.play("good", 1.3)
		hud.buzz(8)
		if loops == 0:
			hud.show_hint("Circled! Now it pays 5", 3.0)
	if head.distance_to(dot) < REACH:
		_eat()


func _eat() -> void:
	score += worth()
	eaten += 1
	loops += int(looped)
	_grow += 1.0 if looped else 0.7
	hud.score(score)
	hud.play("great" if looped else "good", 1.0 + minf(eaten * 0.02, 0.8))
	hud.burst(to_screen(dot), Ui.ACCENT, 20 if looped else 8)
	hud.buzz()
	if eaten in [2, 6, 11] and loops == 0:
		hud.show_hint("CIRCLE A DOT FIRST FOR 5 POINTS", 5.0)
	_place_dot()


## How hard to turn to face a point.
func turn_to(point: Vector2) -> float:
	return clampf(angle_difference(angle, (point - head).angle()) * 3.0, -1.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and _finger == -1:
			_finger = event.index
			_aim = event.position
		elif not event.pressed and event.index == _finger:
			_finger = -1
	elif event is InputEventScreenDrag and event.index == _finger:
		_aim = event.position


func _process(delta: float) -> void:
	var turn := Input.get_axis("ui_left", "ui_right")
	if turn == 0.0 and _finger != -1:
		var board := hud.fit(FIELD)
		var point := (_aim - board.position) * FIELD.x / board.size.x
		# Right under the finger the ribbon goes straight on.
		if point.distance_to(head) > 0.5:
			turn = turn_to(point)
	advance(minf(delta, 0.033), turn)
	refresh()


func refresh() -> void:
	queue_redraw()


func to_screen(at: Vector2) -> Vector2:
	var board := hud.fit(FIELD)
	return board.position + at * board.size.x / FIELD.x


func _draw() -> void:
	var board := hud.fit(FIELD)
	var unit := board.size.x / FIELD.x
	_box.border_color = Color.WHITE if _danger > 0.0 else Ui.DIM
	draw_style_box(_box, board.grow(6))

	var line := tail.duplicate()
	line.append(head)
	line = Transform2D(Vector2(unit, 0), Vector2(0, unit), board.position) * line
	draw_circle(line[0], WIDTH * unit / 2.0, Color.WHITE, true, -1.0, true)
	draw_polyline(line, Color.WHITE, WIDTH * unit, true)
	# A darker spine keeps crossings and coils easy to read.
	draw_polyline(line, Color(0.62, 0.62, 0.62), WIDTH * unit * 0.2, true)
	# The dot and the head get a black edge, as their colour is weak on white.
	var at := board.position + dot * unit
	if looped:
		draw_circle(at, unit * 0.67 + 6.0, Color.BLACK, true, -1.0, true)
		draw_circle(at, unit * (0.42 + 0.04 * sin(_time * 8.0)), Ui.ACCENT, true, -1.0, true)
		draw_circle(at, unit * 0.62, Ui.ACCENT, false, unit * 0.1, true)
	else:
		draw_circle(at, unit * 0.24 + 6.0, Color.BLACK, true, -1.0, true)
		draw_circle(at, unit * 0.24, Ui.ACCENT, true, -1.0, true)
		draw_circle(at, unit * 0.62, Color(0.45, 0.45, 0.45), false, unit * 0.05, true)
		if absf(turned) > 0.3:
			# The part of the circle already made.
			draw_arc(at, unit * 0.62, _loop_from, _loop_from + turned, 40, Color.BLACK, unit * 0.1 + 12.0, true)
			draw_arc(at, unit * 0.62, _loop_from, _loop_from + turned, 40, Ui.ACCENT, unit * 0.1, true)

	var nose := line[-1]
	var ahead := Vector2.from_angle(angle) * unit
	draw_circle(nose, WIDTH * unit * 0.7 + 6.0, Color.BLACK, true, -1.0, true)
	draw_circle(nose, WIDTH * unit * 0.7, Ui.ACCENT, true, -1.0, true)
	for side in [-1.0, 1.0]:
		draw_circle(nose + ahead * 0.1 + ahead.orthogonal() * side * 0.14, unit * 0.06, Color.BLACK, true, -1.0, true)
