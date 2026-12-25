extends Node2D
## Short Putt: nine holes of golf. The safe way round takes a few strokes, and
## every hole also has a bank shot that goes in at once. The holes were made and
## proved by test.gd and are kept in holes.txt, easiest group first.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")

const SIZE := Vector2(9, 13)
const HOLES := 9
const MOST := 8  # strokes allowed on a hole
const BALL := 0.2
const CUP := 0.44  # the ball drops when its middle is this close
const SINK_SPEED := 7.5  # faster than this and it rolls over the cup
const FAST := 15.0
const GRASS := 3.2  # how quickly the ball slows
const SAND := 15.0
const BOUNCE := 0.82
const DT := 1.0 / 120
const WAIT := 1.25

static var _all: Array = []


## The shared aim turns too fast for exact shots on a keyboard.
class FineAim extends "res://shared/aim.gd":
	var _held := 0.0

	func _process(delta: float) -> void:
		var turn := Input.get_axis("ui_left", "ui_right")
		var power := Input.get_axis("ui_down", "ui_up")
		if not enabled or _finger != -1 or (turn == 0.0 and power == 0.0):
			_held = 0.0
			return
		_held += delta
		var rate := lerpf(0.1, 1.6, clampf((_held - 0.2) / 0.9, 0.0, 1.0))
		var length := clampf(_keys.length() + power * delta * 0.6, 0.1, 1.0)
		_keys = _keys.normalized().rotated(turn * delta * rate) * length
		pull = _keys


var rng := RandomNumberGenerator.new()
var hole := 0
var strokes := 0
var score := 0
var over := false
var par := 2
var ball := Vector2.ZERO
var velocity := Vector2.ZERO
var sunk := false
var data := {}  # the hole being played, one line of holes.txt

var cup := Vector2.ZERO
var walls: Array[Rect2] = []
var sand: Array[Rect2] = []
var slopes: Array[Array] = []  # [area, push]
var gates: Array[Array] = []  # [area, sweep, turns per second]

var hud := Hud.new()

var _aim := FineAim.new()
var _box := StyleBoxFlat.new()
var _round: Array[int] = []
var _clock := 0.0
var _spare := 0.0
var _bounced := false
var _next := 0.0  # seconds until the next hole
var _trail := PackedVector2Array()
var _seen := []
var _last_word := ""


func _ready() -> void:
	hud.setup(self, "short_putt", "SHORT PUTT", "PULL BACK AND LET GO")
	_aim.released.connect(putt)
	add_child(_aim)
	_box.bg_color = Color.WHITE
	if _all.is_empty():
		var file := FileAccess.open("res://games/short_putt/holes.txt", FileAccess.READ)
		while file != null and not file.eof_reached():
			var line := file.get_line()
			if line != "":
				_all.append(JSON.parse_string(line))
	restart()


## Three holes from each group, so a round always gets harder.
func restart() -> void:
	_round.clear()
	var group := _all.size() / 3
	for part in 3:
		var picks: Array[int] = []
		while picks.size() < mini(3, group):
			var pick := part * group + rng.randi_range(0, group - 1)
			if pick not in picks:
				picks.append(pick)
		_round.append_array(picks)
	score = 0
	hole = 0
	over = false
	hud.score(0)
	_start_hole()


func _start_hole() -> void:
	if hole < _round.size():
		load_hole(_all[_round[hole]])
	hud.title.text = "HOLE %d OF %d   PAR %d" % [hole + 1, HOLES, par]


func load_hole(from: Dictionary) -> void:
	data = from
	par = int(from.par)
	ball = _point(from.start)
	cup = _point(from.cup)
	walls.clear()
	sand.clear()
	slopes.clear()
	gates.clear()
	for item in from.get("walls", []):
		walls.append(_area(item))
	for item in from.get("sand", []):
		sand.append(_area(item))
	for item in from.get("slopes", []):
		slopes.append([_area(item), Vector2(item[4], item[5])])
	for item in from.get("gates", []):
		gates.append([_area(item), float(item[4]), float(item[5])])
	velocity = Vector2.ZERO
	strokes = 0
	sunk = false
	_next = 0.0
	_clock = 0.0
	_spare = 0.0
	_trail.clear()
	_seen.clear()


static func _point(from: Array) -> Vector2:
	return Vector2(from[0], from[1])


static func _area(from: Array) -> Rect2:
	return Rect2(from[0], from[1], from[2], from[3])


func moving() -> bool:
	return velocity != Vector2.ZERO


func can_putt() -> bool:
	return not (moving() or sunk or over or _next > 0.0)


## `shot` points where the ball goes; its length 0..1 is the power.
func putt(shot: Vector2) -> void:
	if not can_putt():
		return
	velocity = shot * FAST
	strokes += 1
	_trail = PackedVector2Array([ball])
	hud.play("hit", 1.5 + shot.length() * 0.5)
	hud.buzz()


func gate_area(gate: Array, time: float) -> Rect2:
	var area: Rect2 = gate[0]
	area.position.x += gate[1] * sin(time * gate[2] * TAU)
	return area


## One small step of the ball. Sets `sunk`, and `_bounced` when it met a wall.
func _roll() -> void:
	_clock += DT
	ball += velocity * DT
	var slow := GRASS
	var push := Vector2.ZERO
	for area in sand:
		if area.has_point(ball):
			slow = SAND
	for slope in slopes:
		if slope[0].has_point(ball):
			push = slope[1]
	velocity += push * DT
	var speed := velocity.length()
	if speed <= slow * DT + 0.02:
		velocity = Vector2.ZERO
	else:
		velocity *= (speed - slow * DT) / speed
	if ball.x < BALL or ball.x > SIZE.x - BALL:
		velocity.x = absf(velocity.x) * BOUNCE * (1.0 if ball.x < BALL else -1.0)
		ball.x = clampf(ball.x, BALL, SIZE.x - BALL)
		_bounced = true
	if ball.y < BALL or ball.y > SIZE.y - BALL:
		velocity.y = absf(velocity.y) * BOUNCE * (1.0 if ball.y < BALL else -1.0)
		ball.y = clampf(ball.y, BALL, SIZE.y - BALL)
		_bounced = true
	for wall in walls:
		_push_out(wall)
	for gate in gates:
		_push_out(gate_area(gate, _clock))
	if ball.distance_squared_to(cup) < CUP * CUP and velocity.length_squared() < SINK_SPEED * SINK_SPEED:
		sunk = true
		velocity = Vector2.ZERO


func _push_out(wall: Rect2) -> void:
	var near := ball.clamp(wall.position, wall.end)
	var by := ball - near
	var gap := by.length_squared()
	if gap >= BALL * BALL:
		return
	var normal := by / sqrt(gap) if gap > 1e-9 else (ball - wall.get_center()).normalized()
	ball = near + normal * BALL
	if velocity.dot(normal) < 0.0:
		velocity = velocity.bounce(normal) * BOUNCE
		_bounced = true


## Where a shot would end if played now: {at, sunk, path}. Changes nothing.
func foresee(shot: Vector2, to_bounce := false) -> Dictionary:
	var before := [ball, velocity, _clock, sunk, _bounced]
	velocity = shot * FAST
	_bounced = false
	var path := PackedVector2Array([ball])
	var last := 120 * 9
	var step := 0
	while step < last and velocity != Vector2.ZERO:
		_roll()
		step += 1
		if to_bounce:
			if step % 3 == 0:
				path.append(ball)
			if _bounced:
				last = mini(last, step + 12)
				_bounced = false
	var result := {"at": ball, "sunk": sunk, "path": path, "seconds": step * DT}
	ball = before[0]
	velocity = before[1]
	_clock = before[2]
	sunk = before[3]
	_bounced = before[4]
	return result


func advance(delta: float) -> void:
	if over:
		return
	if _next > 0.0:
		_clock += delta
		_next -= delta
		if _next <= 0.0:
			_go_on()
		return
	if not moving():
		_clock += delta
		return
	_spare += delta
	while _spare >= DT * 0.999 and moving():
		_spare -= DT
		var before := velocity.length()
		_bounced = false
		_roll()
		if _bounced and before > 0.6:
			_trail.append(ball)
			hud.play("tick", 0.6 + before / FAST * 0.7)
			hud.buzz(6)
	if sunk:
		_sink()
	elif not moving() and strokes >= MOST:
		_last_word = "OUT OF STROKES"
		hud.show_hint(_last_word, WAIT)
		hud.play("bad")
		_next = WAIT


## Par is worth 2 and each stroke less is one more. A hole in one adds 2 again.
static func worth(taken: int, target: int) -> int:
	return maxi(0, target + 2 - taken) + (2 if taken == 1 else 0)


func _sink() -> void:
	ball = cup
	var points := worth(strokes, par)
	score += points
	var under := par - strokes
	_last_word = "HOLE IN ONE" if strokes == 1 else "BIRDIE" if under == 1 else \
		"EAGLE" if under > 1 else "PAR" if under == 0 else "IN THE HOLE"
	if points > 0:
		_last_word += "  +%d" % points
	hud.show_hint(_last_word, WAIT)
	hud.score(score)
	hud.play("great" if under >= 0 else "good", 1.0 + maxi(under, 0) * 0.15)
	hud.burst(to_screen(cup), Ui.ACCENT, 40 if strokes == 1 else 16)
	if strokes == 1:
		hud.shake(6)
	hud.buzz(30)
	_next = WAIT


func _go_on() -> void:
	hole += 1
	if hole >= HOLES:
		over = true
		hud.finish(score)
		return
	_start_hole()


func _process(delta: float) -> void:
	_aim.enabled = can_putt()
	advance(minf(delta, 0.033))
	refresh()


## Only draws again when something moved.
func refresh() -> void:
	var now := [_aim.pull, ball, strokes, sunk, hole, hud.area()]
	if not gates.is_empty() or now != _seen:
		_seen = now
		queue_redraw()


## The green, leaving room under it for the stroke marks.
func board_rect() -> Rect2:
	var room := hud.area()
	room.size.y -= 56.0
	var unit := minf(room.size.x / SIZE.x, room.size.y / SIZE.y)
	return Rect2(room.position + (room.size - SIZE * unit) / 2.0, SIZE * unit)


func to_screen(at: Vector2) -> Vector2:
	var board := board_rect()
	return board.position + at * board.size.x / SIZE.x


func _on_screen(area: Rect2, unit: float) -> Rect2:
	return Rect2(to_screen(area.position), area.size * unit)


func _draw() -> void:
	var board := board_rect()
	var unit := board.size.x / SIZE.x
	for area in sand:
		_draw_sand(area)
	for slope in slopes:
		_draw_slope(slope[0], slope[1], unit)
	draw_rect(board.grow(4), Color.WHITE, false, 8.0)
	_box.set_corner_radius_all(6)
	for wall in walls:
		draw_style_box(_box, _on_screen(wall, unit))
	for gate in gates:
		var area := gate_area(gate, _clock)
		var middle: float = gate[0].get_center().y
		var reach: float = gate[0].size.x / 2.0 + gate[1]
		var centre: float = gate[0].get_center().x
		draw_line(to_screen(Vector2(centre - reach, middle)), to_screen(Vector2(centre + reach, middle)), Ui.DIM, 4.0)
		var shown := _on_screen(area, unit)
		draw_rect(shown, Color.WHITE)
		draw_rect(shown.grow(-7), Color.BLACK)

	# The cup, its flag, and the ball.
	var hole_at := to_screen(cup)
	draw_circle(hole_at, CUP * unit + 6.0, Color.BLACK)
	draw_circle(hole_at, CUP * unit - 3.0, Ui.ACCENT, false, 7.0, true)
	if not sunk:
		var top := hole_at - Vector2(0, unit * 1.05)
		var flag := PackedVector2Array([top, top + Vector2(0.5, 0.18) * unit, top + Vector2(0, 0.36) * unit])
		draw_line(hole_at - Vector2(0, CUP * unit + 4.0), top - Vector2(0, 6), Color.BLACK, 17.0)
		draw_polyline(PackedVector2Array([flag[0], flag[1], flag[2], flag[0]]), Color.BLACK, 12.0)
		draw_line(hole_at, top, Ui.ACCENT, 5.0)
		draw_colored_polygon(flag, Ui.ACCENT)
	if moving() and _trail.size() > 0:
		var line := PackedVector2Array()
		for point in _trail:
			line.append(to_screen(point))
		line.append(to_screen(ball))
		draw_polyline(line, Ui.DIM, 4.0, true)
	if _aim.pull.length() >= _aim.LEAST and can_putt():
		_draw_aim(unit)
	var at := to_screen(ball)
	if can_putt():
		draw_circle(at, BALL * unit + 11.0, Color.WHITE, false, 3.0, true)
	draw_circle(at, BALL * unit * (0.7 if sunk else 1.0), Color.WHITE, true, -1.0, true)
	_draw_strokes(board)


## Dots as far as the ball would roll, up to just after the first bounce.
func _draw_aim(unit: float) -> void:
	var path: PackedVector2Array = foresee(_aim.pull, true).path
	var left := 0.5
	for i in path.size() - 1:
		var length := path[i].distance_to(path[i + 1])
		while left <= length and length > 0.0:
			draw_circle(to_screen(path[i].lerp(path[i + 1], left / length)), 5.0, Color.WHITE)
			left += 0.42
		left -= length
	draw_circle(to_screen(path[-1]), BALL * unit, Color.WHITE, false, 3.0, true)


func _draw_sand(area: Rect2) -> void:
	var y := area.position.y + 0.2
	var odd := false
	while y < area.end.y:
		var x := area.position.x + (0.4 if odd else 0.2)
		while x < area.end.x:
			draw_rect(Rect2(to_screen(Vector2(x, y)) - Vector2(3, 3), Vector2(6, 6)), Color(0.55, 0.55, 0.55))
			x += 0.4
		y += 0.36
		odd = not odd


## Arrows pointing downhill.
func _draw_slope(area: Rect2, push: Vector2, unit: float) -> void:
	var way := push.normalized()
	var side := way.orthogonal()
	var count := Vector2i((area.size / 1.1).round()).max(Vector2i.ONE)
	for y in count.y:
		for x in count.x:
			var at := to_screen(area.position + (Vector2(x, y) + Vector2(0.5, 0.5)) * area.size / Vector2(count))
			var tip := at + way * unit * 0.2
			var back := at - way * unit * 0.12
			draw_polyline(PackedVector2Array([back + side * unit * 0.26, tip, back - side * unit * 0.26]), Color(0.45, 0.45, 0.45), 6.0)


## One mark per stroke: filled when used, and larger up to par.
func _draw_strokes(board: Rect2) -> void:
	for i in MOST:
		var at := Vector2(board.get_center().x + (i - (MOST - 1) / 2.0) * 40.0, board.end.y + 34.0)
		var size := 11.0 if i < par else 6.0
		if i < strokes:
			draw_circle(at, size, Color.WHITE)
		else:
			draw_circle(at, size, Color(0.6, 0.6, 0.6), false, 3.0, true)
