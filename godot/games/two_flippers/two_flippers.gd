extends Node2D
## Two Flippers: one pinball table. The left half of the screen is the left
## flipper, the right half the right one. Five lamps open the deep hole.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Shapes := preload("res://shared/shapes.gd")
const Hud := preload("res://shared/hud.gd")
const Table := preload("res://games/two_flippers/table.gd")

const BALLS := 3
const SAFE := 9.0  # seconds in which a lost ball comes back, once a ball
const RISE := 0.008  # the table gets this much steeper a second
const STEEPEST := 1.7
const STUCK := 1.6
const CATCH := 0.9  # how long the deep hole keeps the ball
const PAY := {"bumper": 10, "sling": 5, "over": 25, "lane": 100, "hole": 500}
const LANE_GAP := 7.0  # seconds within which the next lane shot pays more

var rng := RandomNumberGenerator.new()
var hud := Hud.new()
var table := Table.new()
var score := 0
var balls := BALLS  # left, with the one in play
var lit := 0  # lamps, one bit each
var round_no := 1  # everything pays this many times over
var waiting := true  # the ball sits at the top until a tap
var ended := false
var nudges := 0  # how often a stuck ball was helped

var _owed := 0.0
var _seen := 0.0  # seconds this ball has been in play
var _saved := false
var _caught := 0.0
var _lane := 0
var _lane_time := 0.0
var _over := [0.0, 0.0, 0.0, 0.0, 0.0]
var _flash := [0.0, 0.0, 0.0, 0.0, 0.0]  # three bumpers and two slings
var _hold := {}  # finger -> side
var _trail := PackedVector2Array()
var _still := Node2D.new()  # what never moves, drawn once
var _seen_box := Rect2()


func _ready() -> void:
	Shapes.prepare(self)
	_still.draw.connect(_draw_table)
	_still.show_behind_parent = true
	add_child(_still)
	hud.setup(self, "two_flippers", "Two Flippers", "Tap left or right to flip")
	restart()


func restart() -> void:
	score = 0
	balls = BALLS
	lit = 0
	round_no = 1
	ended = false
	nudges = 0
	_hold.clear()
	_caught = 0.0
	hud.score(0)
	hud.show_hint("Tap left or right to flip", 9999.0)
	_ready_ball()


func _ready_ball() -> void:
	table = Table.new()
	table.open = lit == 31
	table.at = Table.HOLE
	waiting = true
	_seen = 0.0
	_saved = false
	_lane = 0
	_owed = 0.0
	_trail.clear()
	_flash.fill(0.0)
	queue_redraw()


func press(side: int, on: bool) -> void:
	if ended:
		return
	if on and waiting:
		waiting = false
		var way := rng.randf_range(1.2, 3.2) * (1.0 if rng.randf() < 0.5 else -1.0)
		table.serve(Table.HOLE + Vector2(0, -0.7), Vector2(way, -5.5))
		hud.play("whoosh")
		if score == 0:
			hud.show_hint("Light five lamps to open the hole", 9999.0)
	elif on and not table.up[side]:
		hud.play("tick", 0.8)
	table.up[side] = on


func advance(delta: float) -> void:
	if ended:
		return
	for i in 5:
		_flash[i] = maxf(0.0, _flash[i] - delta * 5.0)
		_over[i] = maxf(0.0, _over[i] - delta)
	_lane_time -= delta
	if _lane_time <= 0.0:
		_lane = 0
	if _caught > 0.0:
		_caught -= delta
		if _caught <= 0.0:
			table.serve(Table.HOLE + Vector2(0, -0.7), Vector2(rng.randf_range(-3.0, 3.0), -6.0))
			hud.play("whoosh")
	elif not waiting:
		_seen += delta
		table.pull = Table.PULL * minf(STEEPEST, 1.0 + _seen * RISE)
	_owed += delta
	var steps := mini(int(_owed / Table.DT + 0.001), 20)
	_owed = maxf(0.0, _owed - steps * Table.DT)
	for i in steps:
		table.step()
		if not table.events.is_empty():
			for event in table.events:
				_happened(event[0], event[1], event[2])
			table.events.clear()
			if ended or waiting:
				return
	if table.live:
		_trail.append(table.at)
		if _trail.size() > 9:
			_trail.remove_at(0)
		if table.slow > STUCK:
			_free_ball()


## A ball that rests on a raised flipper is the player's; anywhere else it gets
## a push.
func _free_ball() -> void:
	table.slow = 0.0
	if table.at.y > 11.0 and (table.up[0] or table.up[1]):
		return
	nudges += 1
	table.speed += Vector2(rng.randf_range(2.0, 4.0) * (1.0 if table.at.x < 5.0 else -1.0), -5.0)
	hud.shake(5.0)
	hud.play("hit", 0.7)


func _pay(what: String, times := 1) -> int:
	var worth: int = PAY[what] * round_no * times
	score += worth
	hud.score(score)
	return worth


func _happened(what: String, which: int, place: Vector2) -> void:
	match what:
		"bumper":
			_flash[which] = 1.0
			_pay(what)
			hud.play("tap", 1.0 + which * 0.13)
			hud.buzz(8)
		"sling":
			_flash[3 + which] = 1.0
			_pay(what)
			hud.play("tap", 0.75)
		"flip":
			hud.buzz(8)
		"wall":
			hud.play("tick", 0.6)
		"over":
			if _over[which] > 0.0:
				_over[which] = 0.5
				return
			_over[which] = 0.5
			_pay(what)
			if lit >> which & 1:
				hud.play("tick", 1.4)
				return
			lit |= 1 << which
			hud.burst(_at(place), Ui.ACCENT, 10)
			if lit == 31:
				table.open = true
				hud.play("great")
				hud.shake(6.0)
				hud.show_hint("The hole is open!", 9999.0)
			else:
				hud.play("good", 0.9 + 0.12 * _lamps())
		"lane":
			if _over[which] > 0.0 and _lane_time > LANE_GAP - 0.5:
				return
			_over[which] = maxf(_over[which], 0.01)
			_lane += 1
			_lane_time = LANE_GAP
			var got := _pay(what, _lane)
			hud.play("good", 1.0 + 0.2 * _lane)
			hud.burst(_at(place), Color.WHITE, 12)
			hud.show_hint("Side lane +%d" % got, 2.0)
		"hole":
			_caught = CATCH
			var got := _pay(what)
			round_no += 1
			lit = 0
			table.open = false
			_trail.clear()
			hud.play("win")
			hud.buzz(40)
			hud.shake(12.0)
			hud.burst(_at(place), Ui.ACCENT, 40)
			hud.show_hint("+%d! Now everything pays x%d" % [got, round_no], 5.0)
		"lost":
			_lost()


func _lamps() -> int:
	var total := 0
	for i in 5:
		total += lit >> i & 1
	return total


func _lost() -> void:
	_trail.clear()
	if _seen < SAFE and not _saved:
		_ready_ball()
		_saved = true
		_seen = 0.0
		hud.play("whoosh", 1.2)
		hud.show_hint("Saved! Once more", 3.0)
		return
	balls -= 1
	hud.shake(8.0)
	if balls == 0:
		ended = true
		hud.finish(score)
		return
	hud.play("hit", 0.7)
	_ready_ball()
	hud.show_hint("Last ball" if balls == 1 else "Two balls left", 4.0)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	if _box() != _seen_box:
		_seen_box = _box()
		_still.queue_redraw()
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			var side := int(event.position.x > get_viewport_rect().size.x / 2.0)
			_hold[event.index] = side
			press(side, true)
		elif _hold.has(event.index):
			var side: int = _hold[event.index]
			_hold.erase(event.index)
			if not _hold.values().has(side):
				press(side, false)
		return
	for way in [["ui_left", 0], ["ui_right", 1], ["ui_accept", 0], ["ui_accept", 1]]:
		if event.is_action_pressed(way[0]):
			press(way[1], true)
		elif event.is_action_released(way[0]):
			press(way[1], false)


func _box() -> Rect2:
	return hud.fit(Table.SIZE + Vector2(0.4, 0.2))


func _unit() -> float:
	return _box().size.x / (Table.SIZE.x + 0.4)


func _at(place: Vector2) -> Vector2:
	return _box().position + (place + Vector2(0.2, 0.1)) * _unit()


func _draw_table() -> void:
	var unit := _unit()
	var ink := Color(0.8, 0.8, 0.8)
	var rim := PackedVector2Array()
	for wall in table.walls:
		if wall[2] == 0.0:
			rim.append(_at(wall[0]))
			rim.append(_at(wall[1]))
		elif wall[3] == Table.WALL:
			_still.draw_line(_at(wall[0]), _at(wall[1]), ink, wall[2] * 2.0 * unit, true)
			for end in 2:
				_still.draw_circle(_at(wall[end]), wall[2] * unit, ink, true, -1.0, true)
	_still.draw_multiline(rim, ink, maxf(4.0, unit * 0.08), true)
	for i in range(0, rim.size()):
		_still.draw_circle(rim[i], maxf(4.0, unit * 0.08) / 2.0, ink)
	# Arrows show the narrow ways up the sides.
	for lane in Table.LANES:
		for i in 3:
			var top := _at(lane + Vector2(0, 0.55 * i - 0.3))
			var wide := unit * 0.2
			_still.draw_polyline([top + Vector2(-wide, wide), top, top + Vector2(wide, wide)], Ui.DIM, unit * 0.08, true)


func _draw() -> void:
	var unit := _unit()
	# The deep hole, shut or open.
	var hole := _at(Table.HOLE)
	if table.open:
		var beat := 1.0 + 0.08 * sin(Time.get_ticks_msec() * 0.01)
		Shapes.disc(self, hole, unit * Table.MOUTH * 1.35 * beat, Ui.ACCENT)
		Shapes.disc(self, hole, unit * Table.MOUTH, Color.BLACK)
	else:
		Shapes.ring(self, hole, unit * Table.MOUTH, 0.15, Ui.DIM)
		for i in 5:
			var place := hole + Vector2.from_angle(-PI / 2.0 + TAU * i / 5.0) * unit * 0.24
			Shapes.disc(self, place, unit * 0.075, Ui.ACCENT if i < _lamps() else Ui.DIM)
	for i in 5:
		var on := lit >> i & 1 == 1
		if i < 3:
			Shapes.disc(self, _at(Table.LAMPS[i]), unit * 0.3, Ui.ACCENT if on else Ui.DIM)
			if not on:
				Shapes.disc(self, _at(Table.LAMPS[i]), unit * 0.22, Color.BLACK)
		else:
			var from := _at(Vector2(0.03 if i == 3 else 9.73, 8.72))
			var rect := Rect2(from, Vector2(0.24, 0.96) * unit)
			Shapes.bar(self, rect, 6.0, Ui.ACCENT if on else Color(0.6, 0.6, 0.6))
			if not on:
				Shapes.bar(self, rect.grow(-unit * 0.06), 4.0, Color.BLACK)
	for i in 3:
		var place := _at(Table.BUMPERS[i])
		var wide: float = unit * Table.BUMPER * (1.0 + 0.18 * _flash[i])
		Shapes.disc(self, place, wide, Color.WHITE)
		if _flash[i] < 0.4:
			Shapes.disc(self, place, wide * 0.78, Color.BLACK)
			Shapes.disc(self, place, wide * 0.36, Color.WHITE)
	for side in 2:
		var glow: float = _flash[3 + side]
		var from := _at(Table._flip(Vector2(1.55, 9.9), side))
		var to := _at(Table._flip(Vector2(2.75, 11.5), side))
		var out := _at(Table._flip(Vector2(1.55, 10.75), side))
		draw_colored_polygon([from, to, out], Color.WHITE * (0.22 + 0.78 * glow) + Color.BLACK)
		draw_line(from, to, Color.WHITE, unit * 0.24, true)
		Shapes.disc(self, from, unit * 0.12, Color.WHITE)
		Shapes.disc(self, to, unit * 0.12, Color.WHITE)
	for side in 2:
		var hinge := _at(Table.HINGES[side])
		var tip := _at(table.tip(side))
		draw_line(hinge, tip, Color.WHITE, unit * Table.THICK * 2.0, true)
		Shapes.disc(self, hinge, unit * Table.THICK * 1.25, Color.WHITE)
		Shapes.disc(self, tip, unit * Table.THICK, Color.WHITE)
		Shapes.disc(self, hinge, unit * 0.09, Color.BLACK)
	for i in _trail.size():
		var part := (i + 1.0) / (_trail.size() + 1.0)
		var ink := Ui.ACCENT * part * 0.45
		ink.a = 1.0
		Shapes.disc(self, _at(_trail[i]), unit * Table.BALL * part, ink)
	if waiting or table.live:
		Shapes.disc(self, _at(table.at), unit * Table.BALL, Ui.ACCENT)
	# Balls still to come wait below the flippers.
	for i in balls - 1:
		Shapes.disc(self, _at(Vector2(0.4 + i * 0.75, 14.6)), unit * Table.BALL, Ui.ACCENT)
	if round_no > 1:
		var font := hud.title.get_theme_font(&"font")
		draw_string(font, _at(Vector2(8.0, 14.8)), "x%d" % round_no, HORIZONTAL_ALIGNMENT_RIGHT, unit * 1.8, 44, Color.WHITE)
