extends Node2D
## Finger Tangle: everybody keeps one finger on a shape of their own. The shapes
## drift slowly past each other, so hands and arms end up in a knot. Whoever
## loses their shape is out; the last finger wins the round.
##
## It needs fingers and people, so there are no computer players. One person may
## sit in two corners and play one hand against the other.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Seats := preload("res://shared/seats.gd")
const Shapes := preload("res://shared/shapes.gd")

enum { LOBBY, GATHER, PLAY, REST }

const ROUNDS := 3
const LONGEST := 60.0
const WIDE := 62.0  # radius of a shape
const LOOSE := 105.0  # a finger this far from the middle has lost it
const APART := 150.0  # between two shapes, so fingers never bump
const SLOW := 55.0  # units a second at first: half a centimetre
const FAST := 170.0
const GRACE := 0.7  # seconds to find the shape again
const READY := 1.2  # seconds with every finger down before it starts
const REST_TIME := 2.2
const TURN := 1.8  # how quickly a shape changes its way

var rng := RandomNumberGenerator.new()
var phase := LOBBY
var touch := DisplayServer.is_touchscreen_available()
var clock := 0.0
var round_number := 0
var at: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var way: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var goal: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var on: Array[bool] = [false, false, false, false]  # still in this round
var finger: Array[int] = [-1, -1, -1, -1]
var lost := PackedFloat32Array([0, 0, 0, 0])  # seconds without a finger
var fallen: Array[int] = []  # who went out, in order

var hud := Hud.new()
var seats := Seats.new()
var _spots := {}  # finger -> where it is
var _ready_for := 0.0
var _went_on := 0.0  # the clock when a pause broke in
var _over := Control.new()


func _ready() -> void:
	hud.setup(self, "finger_tangle", "FINGER TANGLE", "")
	seats.setup(hud)
	seats.started.connect(_begin)
	Shapes.prepare(self)
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.draw.connect(_draw_over)
	hud.add_child(_over)
	hud.move_child(_over, 1)
	restart()


func restart() -> void:
	phase = LOBBY
	_spots.clear()
	on.fill(false)
	seats.set_process_unhandled_input(true)
	seats.lobby()
	hud.show_hint("Tap your corners, two people or more", 999.0)
	if not touch:
		seats.waiting = false
		seats._start.hide()
		seats.hide()
		hud.score("")
		hud.show_hint("", 0.0)
	refresh()


func _begin() -> void:
	if seats.human.count(true) < 2:
		seats.lobby()
		hud.score("Two or more")
		hud.show_hint("Alone? Tap two corners and use both hands", 999.0)
		return
	# From here on fingers belong to the shapes, not to the corners.
	seats.set_process_unhandled_input(false)
	seats.held.fill(false)
	round_number = 0
	_new_round()


func _new_round() -> void:
	round_number += 1
	hud.score("Round %d of %d" % [round_number, ROUNDS])
	var room := field()
	fallen.clear()
	for seat in Seats.COUNT:
		on[seat] = seats.human[seat]
		seats.out[seat] = not on[seat]
		finger[seat] = -1
		lost[seat] = 0.0
		way[seat] = Vector2.ZERO
		# Each begins in front of its own corner.
		at[seat] = room.get_center() + (seats.corner(seat) - room.get_center()).sign() * room.size * 0.27
		goal[seat] = at[seat]
	_went_on = 0.0
	_gather()


func _gather() -> void:
	phase = GATHER
	clock = 0.0
	_ready_for = 0.0
	hud.show_hint("Put one finger on your shape and stay on it", 99.0)
	seats.queue_redraw()


## Where the middle of a shape may go.
func field() -> Rect2:
	return seats.field().grow(-WIDE - 14.0)


## Units a second now. Never quick: hands must not crash into each other.
func pace() -> float:
	return lerpf(SLOW, FAST, clampf(clock / LONGEST, 0.0, 1.0))


func advance(delta: float) -> void:
	match phase:
		GATHER:
			_hold(delta)
			var all := true
			for seat in Seats.COUNT:
				all = all and (not on[seat] or finger[seat] >= 0)
			_ready_for = _ready_for + delta if all else 0.0
			if _ready_for >= READY:
				phase = PLAY
				clock = _went_on
				lost.fill(0.0)
				hud.play("open")
				hud.show_hint("Follow it. Do not let go!", 4.0)
		PLAY:
			clock += delta
			_drift(delta)
			_hold(delta)
			for seat in Seats.COUNT:
				if on[seat] and lost[seat] > GRACE:
					_drop(seat)
			if on.count(true) <= 1 or clock >= LONGEST:
				_end_round()
		REST:
			clock += delta
			if clock >= REST_TIME:
				if round_number >= ROUNDS:
					phase = LOBBY
					seats.finish()
				else:
					_new_round()


## Fingers near enough stay on their shape. A free finger takes a free shape.
func _hold(delta: float) -> void:
	for seat in Seats.COUNT:
		if not on[seat]:
			continue
		if finger[seat] >= 0 and (not _spots.has(finger[seat]) or at[seat].distance_to(_spots[finger[seat]]) > LOOSE):
			finger[seat] = -1
			if phase == PLAY:
				hud.play("tick", 0.7)
		if finger[seat] < 0:
			var least := LOOSE * 0.85
			for one: int in _spots:
				var far := at[seat].distance_to(_spots[one])
				if not finger.has(one) and far < least:
					least = far
					finger[seat] = one
			if finger[seat] >= 0:
				hud.play("tap", 1.0 + seat * 0.12)
		lost[seat] = 0.0 if finger[seat] >= 0 else lost[seat] + delta


func _drift(delta: float) -> void:
	var speed := pace()
	var room := field()
	for seat in Seats.COUNT:
		if not on[seat]:
			continue
		if at[seat].distance_to(goal[seat]) < 50.0:
			goal[seat] = _next_goal(seat)
		var wish := (goal[seat] - at[seat]).normalized()
		for other in Seats.COUNT:
			if other != seat and on[other]:
				var by := at[seat] - at[other]
				var far := by.length()
				if far < APART * 1.7 and far > 0.1:
					# Round each other rather than away, or they would only bounce.
					var push := 1.0 - (far - APART) / (APART * 0.7)
					wish += (by / far * 1.5 + by.orthogonal() / far * 0.9) * push
		way[seat] = way[seat].move_toward(wish.limit_length(1.0) * speed, speed * TURN * delta)
	# Whoever would come too near does not take that step.
	for seat in Seats.COUNT:
		if on[seat]:
			var to := (at[seat] + way[seat] * delta).clamp(room.position, room.end)
			var free := true
			for other in Seats.COUNT:
				if other != seat and on[other] and to.distance_to(at[other]) < minf(APART, at[seat].distance_to(at[other])):
					free = false
			if free:
				at[seat] = to
			else:
				way[seat] = way[seat].rotated(2.4 * delta) * 0.98


## Far away and across the others: the side of the field where somebody else is.
func _next_goal(seat: int) -> Vector2:
	var room := field()
	var best := at[seat]
	var most := -INF
	for i in 8:
		var spot := Vector2(rng.randf_range(room.position.x, room.end.x), rng.randf_range(room.position.y, room.end.y))
		var worth := minf(spot.distance_to(at[seat]), 380.0)
		for other in Seats.COUNT:
			if other != seat and on[other]:
				var near := Geometry2D.get_closest_point_to_segment(at[other], at[seat], spot).distance_to(at[other])
				worth += 170.0 if near < 120.0 else 0.0
				worth -= 200.0 if goal[other].distance_to(spot) < APART else 0.0
		if worth > most:
			most = worth
			best = spot
	return best


func _drop(seat: int) -> void:
	on[seat] = false
	fallen.append(seat)
	seats.out[seat] = true
	seats.queue_redraw()
	hud.play("bad", 1.2)
	hud.buzz(40)
	hud.burst(at[seat], Color.WHITE, 16)
	hud.show_hint("%s is out" % Seats.NAMES[seat], 2.0)


## A point for everybody you outlasted.
func _end_round() -> void:
	phase = REST
	clock = 0.0
	for seat in Seats.COUNT:
		if not seats.human[seat]:
			continue
		var place := fallen.find(seat)
		seats.score(seat, place if place >= 0 else fallen.size())
		seats.out[seat] = false
		seats.light(seat, on[seat])
	hud.play("great")
	hud.show_hint("%s stays on" % Seats.NAMES[on.find(true)] if on.count(true) == 1 else "Time is up. Well held!", 2.0)
	for seat in Seats.COUNT:
		if on[seat]:
			hud.burst(at[seat], Ui.ACCENT, 26)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_spots[event.index] = event.position
		else:
			_spots.erase(event.index)
	elif event is InputEventScreenDrag:
		_spots[event.index] = event.position


## Nobody is out because of a pause: all put their fingers back first.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_spots.clear()
		finger.fill(-1)
		if phase == PLAY:
			_went_on = clock
			_gather()


func refresh() -> void:
	for seat in Seats.COUNT:
		if phase != REST:
			seats.light(seat, phase == PLAY and on[seat] and lost[seat] > 0.0)
	queue_redraw()
	_over.queue_redraw()


func _draw() -> void:
	if phase == LOBBY:
		if not touch:
			_say(["This one is for fingers", "Play it on a phone or tablet,", "with two to four people"])
		return
	for seat in Seats.COUNT:
		if on[seat]:
			_draw_shape(seat)


## A big ring that shows round a finger, and dots for where it is going.
func _draw_shape(seat: int) -> void:
	var here := at[seat]
	var held := finger[seat] >= 0
	if way[seat].length() > 5.0 and phase == PLAY:
		var to := way[seat].normalized()
		for i in 3:
			Shapes.disc(self, here + to * (WIDE + 24.0 + i * 20.0), 6.0 - i, Color.WHITE)
	var tone := Color.WHITE if held else Ui.ACCENT
	Shapes.disc(self, here, WIDE + 9.0, Color.BLACK)
	Shapes.ring(self, here, WIDE + 5.0, 0.14, tone)
	Seats.mark(self, seat, here, 36.0, tone)
	if phase == PLAY and not held:
		# How long there is to come back.
		draw_arc(here, WIDE + 22.0, -PI / 2.0, -PI / 2.0 + TAU * clampf(1.0 - lost[seat] / GRACE, 0.0, 1.0), 40, Ui.ACCENT, 9.0)


func _say(lines: Array) -> void:
	var middle := hud.area().get_center()
	Shapes.ring(self, middle + Vector2(0, -190), 74.0, 0.14, Color.WHITE)
	Seats.mark(self, 3, middle + Vector2(0, -190), 38.0)
	for i in lines.size():
		draw_string(ThemeDB.fallback_font, middle + Vector2(-330, -40 + i * 50), lines[i], HORIZONTAL_ALIGNMENT_CENTER, 660,
			40 if i == 0 else 30, Color.WHITE if i == 0 else Color(1, 1, 1, 0.75))


## Seats writes "Computer" on empty corners; here nobody sits there.
func _draw_over() -> void:
	if not touch:
		return
	for seat in Seats.COUNT:
		if seats.human[seat]:
			continue
		var middle := seats.corner(seat)
		if phase == LOBBY and seats.waiting:
			_over.draw_rect(Rect2(middle + Vector2(-68, 34), Vector2(136, 32)), Color.BLACK)
			_over.draw_string(ThemeDB.fallback_font, middle + Vector2(-98, 58), "Empty", HORIZONTAL_ALIGNMENT_CENTER, 196, 26)
		else:
			_over.draw_rect(Rect2(middle - Seats.PAD / 2.0 - Vector2(2, 2), Seats.PAD + Vector2(4, 4)), Color.BLACK)
