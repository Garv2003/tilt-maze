extends Node2D
## Blackout: a path lights up tile by tile, then the board goes dark and you
## walk it from memory. Setting off while it is still lit pays double. A wrong
## step lights the next few tiles again, so every mistake teaches.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Shapes := preload("res://shared/shapes.gd")

const FIELD := Vector2(660, 850)
const LIVES := 3
const WAYS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const REST := 0.55  # between two paths
const DEAF := 0.35  # after a mistake, so a fast hand is not punished twice
const PEEK := 3  # tiles lit again after a mistake
const HEAL := 6  # paths in a row without a mistake that give a life back
const SWIPE := 46.0

enum { RESTING, SHOWING, LIT, DARK }

var rng := RandomNumberGenerator.new()
var score := 0
var level := 1
var lives := LIVES
var clean := 0  # paths in a row without a mistake
var over := false
var phase := RESTING
var size := 4
var path: Array[Vector2i] = []
var at := 0  # how much of the path is walked
var shown := 0
var left := 0.0  # seconds left in this phase
var twice := false

var hud := Hud.new()

var _slipped := false  # a mistake was made on this path
var _deaf := 0.0
var _lit_for := 1.0
var _wrong := Vector2i.ZERO
var _wrong_age := 1.0
var _step_age := 1.0
var _drawn := Rect2()
var _finger := -1
var _from := Vector2.ZERO
var _tracing := false


func _ready() -> void:
	Shapes.prepare(self)
	hud.setup(self, "blackout", "BLACKOUT", "Remember the path, then walk it")
	restart()


func restart() -> void:
	score = 0
	level = 1
	lives = LIVES
	clean = 0
	over = false
	_wrong_age = 1.0
	_deaf = 0.0
	_finger = -1
	size = size_at(1)
	path = [Vector2i(rng.randi_range(0, 3), 3)]
	hud.score(0)
	_deal()


static func size_at(number: int) -> int:
	return 4 if number < 5 else 5 if number < 10 else 6


static func steps_at(number: int) -> int:
	return mini(3 + number, 20)


## Seconds the whole path stays lit once it is drawn.
static func lit_at(number: int) -> float:
	return maxf(0.5, 1.6 - number * 0.06)


## The next path starts where the last one ended.
func _deal() -> void:
	size = size_at(level)
	var start: Vector2i = path[-1].clamp(Vector2i.ZERO, Vector2i(size - 1, size - 1))
	var bend := lerpf(0.35, 0.9, clampf(level / 12.0, 0.0, 1.0))
	var best: Array[Vector2i] = []
	for i in 60:
		var made := _wander(start, steps_at(level), bend)
		if made.size() > best.size():
			best = made
		if best.size() > steps_at(level):
			break
	path = best
	at = 0
	shown = 0
	twice = false
	_slipped = false
	phase = RESTING
	left = REST


## Never crosses itself, and avoids running beside itself while there is room.
func _wander(start: Vector2i, steps: int, bend: float) -> Array[Vector2i]:
	var made: Array[Vector2i] = [start]
	var way := Vector2i.ZERO
	while made.size() <= steps:
		var roomy: Array[Vector2i] = []
		var tight: Array[Vector2i] = []
		for turn: Vector2i in WAYS:
			var to: Vector2i = made[-1] + turn
			if not inside(to) or to in made:
				continue
			var touching := 0
			for other: Vector2i in WAYS:
				touching += int(to + other in made)
			if touching == 1:
				roomy.append(turn)
			else:
				tight.append(turn)
		var open := roomy if not roomy.is_empty() else tight
		if open.is_empty():
			break
		if not way in open or rng.randf() < bend:
			way = open[rng.randi_range(0, open.size() - 1)]
		made.append(made[-1] + way)
	return made


func inside(cell: Vector2i) -> bool:
	return Rect2i(0, 0, size, size).has_point(cell)


func here() -> Vector2i:
	return path[at]


func advance(delta: float) -> void:
	_wrong_age += delta
	_step_age += delta
	if over:
		return
	_deaf = maxf(0.0, _deaf - delta)
	left -= delta
	if left > 0.0:
		return
	match phase:
		RESTING:
			phase = SHOWING
			left = 0.0
		SHOWING:
			shown += 1
			if shown < path.size():
				left = maxf(0.1, 0.24 - level * 0.012)
				_note(path[shown], "tick")
			else:
				phase = LIT
				_lit_for = lit_at(level) + path.size() * 0.02
				left = _lit_for
		LIT:
			phase = DARK
			hud.play("whoosh", 0.7)


## Each tile has its own note, so the path is also a tune.
func _note(cell: Vector2i, cue: String) -> void:
	hud.play(cue, pow(2.0, (cell.x + (size - 1 - cell.y) * 2) / 9.0))


## The next note may only be answered once the whole path has been seen.
func ready_to_walk() -> bool:
	return not over and _deaf <= 0.0 and (phase == LIT or phase == DARK)


func move(way: Vector2i) -> void:
	if not ready_to_walk():
		return
	var to := here() + way
	# Going back or off the board is a slip of the finger, not of the memory.
	if not inside(to) or path.find(to) in range(0, at + 1):
		return
	if to != path[at + 1]:
		_mistake(to)
		return
	if phase == LIT:
		twice = not _slipped
		phase = DARK
	at += 1
	_step_age = 0.0
	score += 2 if twice else 1
	hud.score(score)
	_note(to, "good" if twice else "tap")
	hud.buzz(8)
	if at == path.size() - 1:
		_arrive()


func _arrive() -> void:
	hud.play("great", 1.0 + minf(clean, 8) * 0.12)
	hud.burst(_middle(here()), Ui.ACCENT, 14 if twice else 8)
	if _slipped:
		clean = 0  # the next path is no longer than this one
	else:
		clean += 1
		level += 2 if level > 2 else 1
		if clean % HEAL == 0 and lives < LIVES:
			lives += 1
			hud.show_hint("%d clean paths: one life back" % HEAL, 2.5)
		elif level == 3:
			hud.show_hint("Set off while it is lit for double", 6.0)
	_deal()


func _mistake(to: Vector2i) -> void:
	lives -= 1
	_slipped = true
	twice = false
	_wrong = to
	_wrong_age = 0.0
	hud.play("hit")
	hud.buzz(35)
	hud.shake(7)
	if lives <= 0:
		over = true
		phase = LIT  # the answer stays in view behind the panel
		shown = path.size() - 1
		hud.finish(score)
		return
	phase = LIT
	shown = mini(at + PEEK, path.size() - 1)
	_lit_for = 1.2
	left = _lit_for
	_deaf = DEAF


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


## A dark board stands still, so it is not drawn again.
func refresh() -> void:
	var field := hud.fit(FIELD)
	if (phase != DARK or _step_age < 0.4 or field != _drawn) and not (over and _step_age > 1.0 and field == _drawn):
		_drawn = field
		queue_redraw()


## Touch the next tile, draw the path with a finger, or swipe anywhere else.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and _finger == -1:
			_finger = event.index
			_from = event.position
			var off := _cell_at(event.position) - here()
			_tracing = absi(off.x) + absi(off.y) <= 1
			if _tracing and off != Vector2i.ZERO:
				move(off)
		elif not event.pressed and event.index == _finger:
			_finger = -1
	elif event is InputEventScreenDrag and event.index == _finger:
		if _tracing:
			_trace(event.position)
		elif event.position.distance_to(_from) > SWIPE:
			var by: Vector2 = event.position - _from
			_finger = -1
			move(Vector2i(int(signf(by.x)), 0) if absf(by.x) > absf(by.y) else Vector2i(0, int(signf(by.y))))
	else:
		var keys := {"ui_left": Vector2i.LEFT, "ui_right": Vector2i.RIGHT, "ui_up": Vector2i.UP, "ui_down": Vector2i.DOWN}
		for key: String in keys:
			if event.is_action_pressed(key):
				move(keys[key])


## A finger steps onto a tile near its middle, so cutting a corner is safe.
func _trace(point: Vector2) -> void:
	var cell := _cell_at(point)
	var off := cell - here()
	if absi(off.x) + absi(off.y) == 1 and point.distance_to(_middle(cell)) < _side() * 0.36:
		move(off)


func _side() -> float:
	return hud.fit(FIELD).size.x / size


func _cell_at(point: Vector2) -> Vector2i:
	return Vector2i(((point - hud.fit(FIELD).position) / _side()).floor())


func _middle(cell: Vector2i) -> Vector2:
	return hud.fit(FIELD).position + (Vector2(cell) + Vector2(0.5, 0.5)) * _side()


func _draw() -> void:
	var field := hud.fit(FIELD)
	var by := field.size.x / FIELD.x
	var side := _side()
	var seen := phase == SHOWING or phase == LIT
	var until := mini(shown, path.size() - 1) if seen else at
	for y in size:
		for x in size:
			var cell := Vector2i(x, y)
			var index := path.find(cell)
			_tile(cell, index >= 0 and index <= until)
	for i in until:
		var one := _middle(path[i])
		var two := _middle(path[i + 1])
		draw_line(one, two, Color.WHITE, side * 0.34)
	if until > at:
		# The way still to go, as a thin black thread through the white tiles.
		var thread := PackedVector2Array()
		for i in range(at, until + 1):
			thread.append(_middle(path[i]))
		draw_polyline(thread, Color.BLACK, 6.0 * by, true)

	var goal := _middle(path[-1])
	if phase != RESTING and at < path.size() - 1:
		_diamond(goal, side * 0.33, Color.BLACK)
		_diamond(goal, side * 0.27, Ui.ACCENT)
		_diamond(goal, side * 0.13, Color.BLACK)
	if _wrong_age < 0.8 or over:
		var spot := _middle(_wrong)
		var arm := side * 0.2
		for flip in [-1.0, 1.0]:
			draw_line(spot + Vector2(-arm, -arm * flip), spot + Vector2(arm, arm * flip), Color.BLACK, 24.0 * by, true)
			draw_line(spot + Vector2(-arm, -arm * flip), spot + Vector2(arm, arm * flip), Color.WHITE, 12.0 * by, true)
	var me := _middle(here())
	if at > 0 and _step_age < 0.09:
		me = _middle(path[at - 1]).lerp(me, _step_age / 0.09)
	Shapes.disc(self, me, side * 0.29, Color.BLACK)
	Shapes.disc(self, me, side * 0.24, Ui.ACCENT)

	# Below the board: the double offer, then the lives.
	draw_set_transform(field.position, 0.0, Vector2(by, by))
	if not over:
		if phase == LIT and not _slipped:
			var part := clampf(left / _lit_for, 0.0, 1.0)
			_text(Vector2(330, 700), "Go now for x2", 36, Color.WHITE)
			draw_rect(Rect2(130, 734, 400, 14), Ui.DIM)
			draw_rect(Rect2(130, 734, 400 * part, 14), Color.WHITE)
		elif phase == DARK:
			_text(Vector2(330, 710), "Double points" if twice else "Your turn", 36, Color.WHITE)
		elif phase == LIT:
			_text(Vector2(330, 710), "Look again", 36, Color.WHITE)
		else:
			_text(Vector2(330, 710), "Watch", 36, Color.WHITE)
	for i in LIVES:
		var spot := Vector2(330.0 + (i - 1) * 56.0, 812.0)
		Shapes.ring(self, spot, 16.0, 1.0 if i < lives else 0.25, Color.WHITE if i < lives else Ui.DIM)


func _tile(cell: Vector2i, white: bool) -> void:
	var side := _side()
	Shapes.tile(self, _middle(cell), side * 0.88, 0.13, Color.WHITE if white else Ui.DIM)
	if not white:
		Shapes.tile(self, _middle(cell), side * 0.88 - 8.0, 0.13, Color.BLACK)


func _diamond(spot: Vector2, r: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([spot + Vector2(0, -r), spot + Vector2(r, 0), spot + Vector2(0, r), spot + Vector2(-r, 0)]), color)


func _text(spot: Vector2, text: String, points: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	draw_string(font, spot + Vector2(-wide / 2.0, points * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, points, color)
