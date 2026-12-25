extends Node2D
## Deep Line: a hook sinks between fish. The first one it touches bites, and on
## the way up the aim turns round: now catch as many as you can. Deeper fish are
## heavier and pay more.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Tilt := preload("res://shared/tilt.gd")

const VIEW := Vector2(9.0, 13.0)  # what is seen, in metres
const EDGE := 0.4
const STEER := 7.0
const CASTS := 5
const ROPE := 100.0  # the deepest a hook can go
const FIRST_FISH := 7.0
const CLIMB := 7.0
const REST := 1.3  # seconds at the surface between casts
const BITE := 0.24  # size of the hook on the way down
const GRAB := 0.62  # and on the way up
const CLOSE := 0.75  # slipping past a fish this near pays on the way down
## Half length and half height of a fish by weight, 1 to 5.
const SIZES := [Vector2(0.4, 0.17), Vector2(0.52, 0.26), Vector2(0.66, 0.42), Vector2(0.98, 0.36), Vector2(1.25, 0.62)]

enum { SINK, RISE, SURFACE, OVER }

var rng := RandomNumberGenerator.new()
var phase := SINK
var hook := Vector2.ZERO  # y is the depth
var cast := 1
var score := 0
var catch_points := 0
var caught: Array[int] = []  # weights on the hook
var deepest := 0.0
var close := 0  # fish slipped past closely in this cast
var fish: Array[Dictionary] = []  # {at, speed, weight}
var over: bool:
	get: return phase == OVER

var hud := Hud.new()

var _next_row := 0.0
var _look := 0.0  # depth at the top of the picture
var _time := 0.0
var _rest := 0.0
var _smooth := 0.0
var _pops: Array[Dictionary] = []  # {at, text, age}
var _tilt := Tilt.new()
var _bodies: Array[PackedVector2Array] = []
var _edges: Array[PackedVector2Array] = []  # the same, closed


func _ready() -> void:
	for size in SIZES:
		var body := _outline(size)
		_bodies.append(body)
		body.append(body[0])
		_edges.append(body)
	add_child(_tilt)
	hud.setup(self, "deep_line", "DEEP LINE", "")
	restart()


func restart() -> void:
	score = 0
	cast = 1
	_time = 0.0
	_smooth = 0.0
	_tilt.calibrate()
	hud.score(0)
	_throw()


func _throw() -> void:
	hook = Vector2(VIEW.x / 2.0, 0.0)
	fish.clear()
	caught.clear()
	_pops.clear()
	catch_points = 0
	close = 0
	deepest = 0.0
	_next_row = FIRST_FISH
	_look = -4.0
	phase = SINK
	hud.title.text = "CAST %d / %d" % [cast, CASTS]
	hud.show_hint("Go deep. Steer away from fish", 4.0 if cast < 3 else 2.0)


static func sink_speed(depth: float) -> float:
	return minf(2.8 + depth * 0.045, 6.0)


static func points(weight: int, depth: float) -> int:
	return weight * maxi(1, ceili(depth / 10.0))


## One row of fish swimming the same way, so its gaps stay as they are and are
## always wide enough.
func _add_row() -> void:
	var depth := _next_row
	var hard := clampf(depth / 80.0, 0.0, 1.0)
	var count := 1 if depth < 14.0 else rng.randi_range(1, 2)
	var way := 1.0 if rng.randf() < 0.5 else -1.0
	var speed := way * rng.randf_range(0.7, 1.2) * lerpf(1.0, 2.6, hard)
	var from := rng.randf_range(0, VIEW.x + 3.0)
	var weight := clampi(roundi(1.0 + depth / 22.0 + rng.randf_range(-0.8, 0.9)), 1, 5)
	for i in count:
		fish.append({
			"at": Vector2(from + i * (VIEW.x + 3.0) / 2.0, depth + i * 0.3),
			"speed": speed,
			"weight": weight if i == 0 else maxi(1, weight - 1),
			"passed": false,
		})
	_next_row += lerpf(2.6, 2.1, hard) + rng.randf_range(0.0, 0.7)


func advance(delta: float, steer: float) -> void:
	if phase == OVER:
		return
	_time += delta
	for i in range(_pops.size() - 1, -1, -1):
		_pops[i].age += delta
		if _pops[i].age > 0.8:
			_pops.remove_at(i)
	if phase == SURFACE:
		_rest -= delta
		if _rest <= 0.0:
			if cast >= CASTS:
				phase = OVER
				hud.finish(score)
			else:
				cast += 1
				_throw()
		return

	while _next_row < hook.y + VIEW.y and _next_row < ROPE:
		_add_row()
	var wide := VIEW.x + 3.0
	for item in fish:
		if absf(item.at.y - hook.y) > VIEW.y:
			continue  # out of sight, so it can wait
		item.at.x = wrapf(item.at.x + item.speed * delta, -1.5, wide - 1.5)

	hook.x = clampf(hook.x + clampf(steer, -1, 1) * STEER * delta, EDGE, VIEW.x - EDGE)
	if phase == SINK:
		hook.y += sink_speed(hook.y) * delta
		if int(hook.y / 10.0) > int(deepest / 10.0):
			hud.play("tick", 1.0 + hook.y * 0.01)
		deepest = hook.y
		var bite := touched(BITE)
		if bite >= 0:
			_take(bite)
			_turn_round()
		elif hook.y >= ROPE:
			_turn_round()
		else:
			_slip_past()
	else:
		hook.y -= CLIMB * delta
		var bite := touched(GRAB)
		while bite >= 0:
			_take(bite)
			bite = touched(GRAB)
		if hook.y <= 0.0:
			hook.y = 0.0
			_land()
	# Shows the way ahead: below the hook going down, above it going up.
	var want := hook.y - VIEW.y * (0.3 if phase == SINK else 0.74)
	_look = lerpf(_look, want, minf(1.0, delta * 5.0))


## Pays for each fish the hook has just gone past with little room to spare.
func _slip_past() -> void:
	for item in fish:
		if item.get("passed", true) or item.at.y > hook.y - 0.3:
			continue
		item.passed = true
		var gap: float = absf(item.at.x - hook.x) - SIZES[item.weight - 1].x * 0.85 - BITE
		if gap < CLOSE:
			close += 1
			var worth: int = points(item.weight, item.at.y) + close
			catch_points += worth
			_pops.append({"at": item.at, "text": "Close +%d" % worth, "age": 0.0})
			hud.play("good", 1.0 + minf(close, 10) * 0.08)
			hud.buzz(8)


## The first fish within reach of the hook, or -1. Fish count as a little
## smaller than drawn on the way down.
func touched(reach: float) -> int:
	for i in fish.size():
		var off: Vector2 = (fish[i].at - hook).abs()
		if off.y > 1.5 or off.x > 2.2:
			continue
		var size: Vector2 = SIZES[fish[i].weight - 1] * 0.85
		if Vector2(maxf(0.0, off.x - size.x), maxf(0.0, off.y - size.y)).length() < reach:
			return i
	return -1


func _take(number: int) -> void:
	var item := fish[number]
	var worth := points(item.weight, item.at.y)
	catch_points += worth
	caught.append(item.weight)
	_pops.append({"at": item.at, "text": "+%d" % worth, "age": 0.0})
	fish.remove_at(number)
	if phase == RISE:
		hud.play("good", 0.8 + minf(caught.size() * 0.05, 1.4))
		hud.burst(to_screen(item.at), Ui.ACCENT, 6)
		hud.buzz(8)


func _turn_round() -> void:
	phase = RISE
	hud.play("whoosh")
	hud.buzz(25)
	hud.show_hint("NOW CATCH THEM ALL", 3.0)


func _land() -> void:
	phase = SURFACE
	_rest = REST
	score += catch_points
	hud.score(score)
	hud.play("great")
	hud.show_hint("%d fish from %d m" % [caught.size(), roundi(deepest)], REST)


func _process(delta: float) -> void:
	var dt := minf(delta, 0.033)
	_smooth += (_tilt.value.x - _smooth) * minf(1.0, dt * 14.0)
	advance(dt, _smooth)
	refresh()


func refresh() -> void:
	queue_redraw()


func to_screen(at: Vector2) -> Vector2:
	var board := hud.fit(VIEW)
	return board.position + (at - Vector2(0, _look)) * board.size.x / VIEW.x


## A fish shape facing right, body and tail in one outline.
static func _outline(size: Vector2) -> PackedVector2Array:
	var points_ := PackedVector2Array()
	for i in range(-9, 10):
		var turn := i / 9.0 * PI * 0.86
		points_.append(Vector2(cos(turn) * size.x * 0.8 + size.x * 0.2, sin(turn) * size.y))
	points_.append(Vector2(-size.x, size.y * 0.9))
	points_.append(Vector2(-size.x * 0.8, 0))
	points_.append(Vector2(-size.x, -size.y * 0.9))
	return points_


func _draw() -> void:
	var board := hud.fit(VIEW)
	var unit := board.size.x / VIEW.x
	_draw_water(board, unit)

	var tint := Ui.ACCENT if phase == RISE else Color.WHITE
	for item in fish:
		var y: float = item.at.y - _look
		if y > -1.0 and y < VIEW.y + 1.0:
			_draw_fish(board.position + Vector2(item.at.x, y) * unit, item.weight, signf(item.speed), unit, tint)

	# Keeps fish out of the score and the hint.
	draw_rect(Rect2(0, -40, get_viewport_rect().size.x, board.position.y + 40), Color.BLACK)
	draw_rect(Rect2(0, board.end.y, get_viewport_rect().size.x, 400), Color.BLACK)

	var tip := board.position + (hook - Vector2(0, _look)) * unit
	var top := board.position + Vector2(VIEW.x / 2.0, -_look - 0.35) * unit
	draw_line(Vector2(lerpf(tip.x, top.x, 0.3), maxf(top.y, board.position.y)), tip, Color(0.6, 0.6, 0.6), 3.0, true)
	# What has been caught hangs in a bunch below the hook.
	for i in mini(caught.size(), 14):
		var hang := Vector2(sin(i * 2.4) * (0.25 + i * 0.03), 0.35 + (i % 7) * 0.13) * unit
		draw_set_transform(tip + hang, -PI / 2 + sin(_time * 5.0 + i) * 0.3, Vector2(unit, unit) * 0.6)
		draw_colored_polygon(_bodies[mini(caught[i], 4) - 1], Color.WHITE if i % 2 else Color(0.7, 0.7, 0.7))
	draw_set_transform(Vector2.ZERO)
	# Drawn twice: a black edge first, so the hook shows in front of white fish.
	for edge in [12.0, 0.0]:
		var ink: Color = Color.BLACK if edge > 0.0 else Ui.ACCENT
		draw_circle(tip, unit * 0.13 + edge / 2.0, ink, true, -1.0, true)
		draw_arc(tip + Vector2(-0.17, 0.3) * unit, unit * 0.19, 0.0, PI, 14, ink, unit * 0.1 + edge, true)
		draw_line(tip, tip + Vector2(0.02, 0.32) * unit, ink, unit * 0.1 + edge, true)

	for pop in _pops:
		var at: Vector2 = board.position + (pop.at - Vector2(0, _look + pop.age * 1.5)) * unit
		draw_string(hud.title.get_theme_font("font"), at - Vector2(130, 0), pop.text, HORIZONTAL_ALIGNMENT_CENTER, 260, 40, Color(1, 1, 1, 1.0 - pop.age))


func _draw_water(board: Rect2, unit: float) -> void:
	for mark in range(maxi(1, ceili(_look / 10.0)), floori((_look + VIEW.y) / 10.0) + 1):
		var y := board.position.y + (mark * 10.0 - _look) * unit
		draw_line(Vector2(board.position.x, y), Vector2(board.end.x - 110, y), Color(0.16, 0.16, 0.16), 3.0)
		if y > board.end.y - 20.0:
			continue
		draw_string(hud.title.get_theme_font("font"), Vector2(board.end.x - 100, y + 11), "%d m" % (mark * 10), HORIZONTAL_ALIGNMENT_RIGHT, 100, 32, Color(0.5, 0.5, 0.5))
	if _look < 1.0:
		var y := board.position.y - _look * unit
		var wave := PackedVector2Array()
		for i in 31:
			wave.append(Vector2(board.position.x + board.size.x * i / 30.0, y + sin(i * 0.9 + _time * 2.0) * 5.0))
		draw_polyline(wave, Color.WHITE, 5.0, true)
		var middle := board.get_center().x
		var rock := sin(_time * 1.6) * 4.0
		draw_colored_polygon(PackedVector2Array([
			Vector2(middle - unit, y - unit * 0.5 + rock), Vector2(middle + unit, y - unit * 0.5 - rock),
			Vector2(middle + unit * 0.65, y + 2), Vector2(middle - unit * 0.65, y + 2),
		]), Color.WHITE)
		if phase == SURFACE and catch_points > 0:
			draw_string(hud.title.get_theme_font("font"), Vector2(middle - 200, y - unit * 1.0), "+%d" % catch_points, HORIZONTAL_ALIGNMENT_CENTER, 400, 76, Ui.ACCENT)


func _draw_fish(at: Vector2, weight: int, way: float, unit: float, tint: Color) -> void:
	draw_set_transform(at, 0.0, Vector2(way * unit, unit))
	draw_colored_polygon(_bodies[weight - 1], tint)
	if tint != Color.WHITE:
		draw_polyline(_edges[weight - 1], Color.BLACK, 6.0 / unit)
	var size: Vector2 = SIZES[weight - 1]
	draw_circle(Vector2(size.x * 0.62, -size.y * 0.2), 0.07, Color.BLACK)
	draw_set_transform(Vector2.ZERO)
