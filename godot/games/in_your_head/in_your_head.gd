extends Node2D
## In Your Head: a clock runs towards a target and then hides. Press when you
## think it is time. The nearest wins, but late scores nothing.
##
## All times are read from the machine's own clock, not added up from frames, so
## a slow phone counts exactly like a fast one.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Seats := preload("res://shared/seats.gd")
const Shapes := preload("res://shared/shapes.gd")

enum { LOBBY, READY, RUN, SHOW }

const ROUNDS := 7
const TARGETS := [5, 7, 6, 9, 8, 11, 10]
const READY_TIME := 1.6
const SHOWN := 3.0  # the clock can be seen this long, or a third if that is less
const AFTER := 1.5  # then it is over for those who have not pressed
const SHOW_TIME := 3.4
const SPOT_ON := 0.15  # seconds off that count as perfect

var rng := RandomNumberGenerator.new()
var phase := LOBBY
var clock := 0.0
var round_number := 0
var target := 5.0
var presses: Array[float] = [-1.0, -1.0, -1.0, -1.0]
var gains: Array[int] = [0, 0, 0, 0]

var hud := Hud.new()
var seats := Seats.new()
var _tick := -1  # when advance() last ran, in microseconds
var _plan := PackedFloat32Array([0, 0, 0, 0])
var _trick := 0
var _seed := 0.0
var _beat := -1


func _ready() -> void:
	hud.setup(self, "in_your_head", "IN YOUR HEAD", "")
	seats.setup(hud)
	seats.started.connect(_begin)
	seats.pressed.connect(_on_press)
	Shapes.prepare(self)
	restart()


func restart() -> void:
	phase = LOBBY
	seats.lobby()
	refresh()


func _begin() -> void:
	round_number = 0
	_next()


func _next() -> void:
	round_number += 1
	target = TARGETS[round_number - 1]
	_ready_round()


func _ready_round() -> void:
	phase = READY
	clock = 0.0
	_tick = -1
	_beat = -1
	presses = [-1.0, -1.0, -1.0, -1.0]
	gains = [0, 0, 0, 0]
	# The first round is honest. Then the screen starts to fib.
	_trick = 0 if round_number == 1 else 1 + (round_number - 2) % 5
	_seed = rng.randf() * 100.0
	for seat in Seats.COUNT:
		seats.light(seat, false)
		seats.badge(seat, "")
		# Computers count well or badly, and stay a little on the safe side.
		var wrong := lerpf(0.13, 0.035, seats.skill())
		_plan[seat] = maxf(0.8, target * (1.0 - wrong * 0.8 + rng.randfn() * wrong))
	hud.score("Round %d of %d" % [round_number, ROUNDS])
	hud.show_hint("Press at %d seconds. Late scores nothing" % int(target), 99.0)


## How long the clock can be seen.
func seen() -> float:
	return minf(SHOWN, target / 2.0)


## Seconds since the round began, to the microsecond even between frames.
func now() -> float:
	return clock + (Time.get_ticks_usec() - _tick) / 1e6 if _tick >= 0 else clock


func _on_press(seat: int) -> void:
	if phase == RUN:
		press(seat, now())


func press(seat: int, when: float) -> void:
	if phase != RUN or presses[seat] >= 0.0 or when < 0.3:
		return
	presses[seat] = when
	seats.badge(seat, "OK")
	hud.play("tap", 1.0)
	hud.buzz(10)


func advance(delta: float) -> void:
	if phase == LOBBY:
		return
	clock += delta
	match phase:
		READY:
			if clock >= READY_TIME:
				phase = RUN
				clock -= READY_TIME
				hud.play("open")
		RUN:
			for seat in Seats.COUNT:
				if not seats.human[seat] and presses[seat] < 0.0 and clock >= _plan[seat]:
					press(seat, _plan[seat])
			_noises()
			if not presses.has(-1.0) or clock >= target + AFTER:
				_judge()
		SHOW:
			if clock >= SHOW_TIME:
				if round_number >= ROUNDS:
					phase = LOBBY
					seats.finish()
				else:
					_next()


## Real seconds tick while the clock is shown; after that ticks tell lies.
func _noises() -> void:
	var beat := floori(clock)
	var length := 1.0
	if clock > seen():
		if _trick not in [2, 5]:
			return
		length = 0.83 if _trick == 2 else 1.21
		beat = 100 + floori(clock / length)
	if beat != _beat:
		_beat = beat
		hud.play("tick", 1.0)


## 3 for the nearest that is not late, 1 for the second, 1 more if spot on.
func _judge() -> void:
	phase = SHOW
	clock = 0.0
	hud.show_hint("", 0.0)
	var good: Array[int] = []
	for seat in Seats.COUNT:
		if presses[seat] >= 0.0 and presses[seat] <= target:
			good.append(seat)
	good.sort_custom(func(a: int, b: int) -> bool: return presses[a] > presses[b])
	for i in good.size():
		var seat := good[i]
		gains[seat] = 3 if presses[seat] == presses[good[0]] else 1 if presses[seat] == presses[good[1]] else 0
		if target - presses[seat] <= SPOT_ON:
			gains[seat] += 1
	for seat in Seats.COUNT:
		seats.badge(seat, "")
		seats.light(seat, gains[seat] >= 3)
		if gains[seat] > 0:
			seats.score(seat, gains[seat])
	if good.is_empty():
		hud.play("bad")
		hud.show_hint("All late!", 3.0)
	else:
		hud.play("great")
		hud.show_hint("%s %s nearest" % ["You" if _alone() and seats.human[good[0]] else Seats.NAMES[good[0]],
			"are" if _alone() and seats.human[good[0]] else "is"], 3.0)


func _alone() -> bool:
	return seats.human.count(true) == 1


## Not limited like in other games: a long frame is time that really passed.
func _process(_delta: float) -> void:
	var tick := Time.get_ticks_usec()
	var passed := (tick - _tick) / 1e6 if _tick >= 0 else 0.0
	_tick = tick
	advance(passed)
	refresh()


## Nobody can keep counting through a pause, so that round starts again.
func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_UNPAUSED]:
		_tick = -1
		if what == NOTIFICATION_PAUSED and phase in [READY, RUN]:
			_ready_round()


# --- Drawing ----------------------------------------------------------------

func refresh() -> void:
	queue_redraw()


func _draw() -> void:
	if phase == LOBBY:
		return
	var room := seats.field()
	var middle := room.get_center()
	if phase == SHOW:
		_draw_times(room)
		return
	var time := now() if phase == RUN else 0.0
	if phase == RUN and time > seen():
		_draw_trick(room, time)
		return
	var font := ThemeDB.fallback_font
	# Fades away, so nobody is startled.
	var fade := clampf((seen() - time) * 3.0, 0.0, 1.0)
	Shapes.ring(self, middle, 190.0, 0.05, Color(1, 1, 1, 0.35 * fade))
	draw_arc(middle, 186.0, -PI / 2.0, -PI / 2.0 + TAU * time / target, 60, Color(1, 1, 1, fade), 14.0)
	_big(middle + Vector2(0, 34), "%.1f" % time if phase == RUN else str(int(target)), 110, Color(1, 1, 1, fade))
	draw_string(font, middle + Vector2(-150, -84), "Press at", HORIZONTAL_ALIGNMENT_CENTER, 300, 30, Color(1, 1, 1, 0.8 * fade))
	draw_string(font, middle + Vector2(-150, 100), "%d seconds" % int(target), HORIZONTAL_ALIGNMENT_CENTER, 300, 34, Color(Ui.ACCENT, fade))


func _big(at: Vector2, text: String, size: int, tone: Color) -> void:
	draw_string(ThemeDB.fallback_font, at - Vector2(200, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 400, size, tone)


## Nothing here tells the time. All of it looks as if it did. No flashing.
func _draw_trick(room: Rect2, time: float) -> void:
	var middle := room.get_center()
	match _trick:
		0:
			_big(middle + Vector2(0, 40), "?", 110, Color.WHITE)
		1:  # breathing, a little too fast
			Shapes.disc(self, middle, 110.0 + sin(time * TAU / 0.8) * 40.0, Color.WHITE)
			_big(middle + Vector2(0, 40), "?", 110, Color.BLACK)
		2:  # a hand that goes round at the wrong speed
			Shapes.ring(self, middle, 190.0, 0.05, Color.WHITE)
			var way := Vector2.UP.rotated(floorf(time / 0.83) * TAU / 12.0)
			draw_line(middle, middle + way * 160.0, Color.WHITE, 12.0)
			Shapes.disc(self, middle, 16.0, Color.WHITE)
		3:  # numbers that count wrongly
			var said := int(absf(sin(floorf(time / 0.7) * 12.9 + _seed)) * 18.0) + 1
			_big(middle + Vector2(0, 40), str(said), 110, Color.WHITE)
		4:  # things to look at
			for i in 9:
				var at := room.position + Vector2(fposmod(_seed * 31.0 + i * 151.0 + time * (60 + i * 17), room.size.x),
					fposmod(_seed * 57.0 + i * 97.0 + time * (45 + i * 11), room.size.y))
				Seats.mark(self, i % 4, at.clamp(room.position + Vector2(40, 40), room.end - Vector2(40, 40)), 24.0 + i * 2.0)
		5:  # a bar that fills, stops and jumps back
			var full := 0.5 + 0.45 * sin(time * 0.9 + _seed) + 0.05 * sin(time * 7.0)
			Shapes.bar(self, Rect2(middle - Vector2(240, 34), Vector2(480, 68)), 30.0, Color(0.25, 0.25, 0.25))
			Shapes.bar(self, Rect2(middle - Vector2(240, 34), Vector2(maxf(64.0, 480.0 * full), 68)), 30.0, Color.WHITE)


## Everybody on one line, with the target near its end.
func _draw_times(room: Rect2) -> void:
	var font := ThemeDB.fallback_font
	var left := room.position.x + 30.0
	var wide := room.size.x - 60.0
	var most := target + AFTER
	var x_of := func(time: float) -> float: return left + wide * clampf((time - target * 0.4) / (most - target * 0.4), 0.0, 1.0)
	var top := room.get_center().y - 170.0
	var goal: float = x_of.call(target)
	var ease_in := clampf(clock / 0.7, 0.0, 1.0)
	draw_string(font, Vector2(goal - 100, top - 26), "%d.0" % int(target), HORIZONTAL_ALIGNMENT_CENTER, 200, 40, Ui.ACCENT)
	draw_rect(Rect2(goal, top - 10, left + wide - goal, 380), Color(0.16, 0.16, 0.16))
	draw_rect(Rect2(goal - 4, top - 10, 8, 380), Ui.ACCENT)
	for seat in Seats.COUNT:
		var y := top + 45.0 + seat * 90.0
		var time := presses[seat]
		var late := time < 0.0 or time > target
		var tone := Ui.DIM if late else Color.WHITE
		draw_line(Vector2(left, y), Vector2(left + wide, y), Color(0.3, 0.3, 0.3), 3.0)
		var x: float = lerpf(left, x_of.call(time if time >= 0.0 else most), ease(ease_in, 0.4))
		Shapes.disc(self, Vector2(x, y), 34.0, Color.BLACK)
		Seats.mark(self, seat, Vector2(x, y), 24.0, tone)
		if ease_in >= 1.0:
			var said := "%.2f" % time if time >= 0.0 else "Late"
			if gains[seat] > 0:
				said += "  +%d" % gains[seat]
			var before := x > room.get_center().x
			draw_string(font, Vector2(x - 250.0 if before else x + 44.0, y - 10), said,
				HORIZONTAL_ALIGNMENT_RIGHT if before else HORIZONTAL_ALIGNMENT_LEFT, 206, 30, tone)
