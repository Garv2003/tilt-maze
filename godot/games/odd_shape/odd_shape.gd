extends Node2D
## Odd Shape: one shape in the field differs from the rest by its turn, its
## size, a gap, a dot or by being mirrored. Tap it. Right answers add time and
## quick ones pay double.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const GridInput := preload("res://shared/grid_input.gd")
const Shapes := preload("res://shared/shapes.gd")

enum Odd { TURN, SIZE, GAP, DOT, MIRROR }

const FIELD := Vector2(660, 960)
const TOP := 100.0  # of the field, kept for the clock
const CLOCK := 25.0
const FULL := 30.0
const FINE := 3.0  # seconds a wrong tap costs
const SIZES := [Vector2i(2, 3), Vector2i(3, 3), Vector2i(3, 4), Vector2i(4, 4), Vector2i(4, 5), Vector2i(5, 5), Vector2i(5, 6), Vector2i(6, 7)]
const PRAISE := 0.4  # the answer stays in view
const HELP: Array[float] = [5.0, 8.0]  # seconds after which a third of the field fades
const POP_IN := 0.12
## The least that is ever asked of the eye.
const LEAST_TURN := 24.0  # degrees
const LEAST_SIZE := 0.17  # share of the size
const LEAST_GAP := 42.0  # degrees of a ring

var rng := RandomNumberGenerator.new()
var score := 0
var found := 0
var level := 1
var streak := 0
var clock := CLOCK
var over := false
var size := Vector2i(2, 3)
var kind := Odd.TURN
var shape := 0
var answer := 0
var by_much := 0.0  # degrees, share of the size, or 0 for yes and no
var smaller := false
var base := 0.0  # turn of the whole field, degrees
var mixed := false  # every shape has its own quarter turn
var quick := 0.0  # seconds left in which an answer pays double

var hud := Hud.new()

var _quarters: Array[int] = []
var _age := 0.0
var _quick_all := 1.0
var _shown := 0.0  # seconds the found shape is still ringed
var faded: Array[int] = []  # wrong shapes taken out to help
var _helps := 0
var _wrong := -1
var _wrong_age := 1.0
var _missed := false
var _last := -1
var _gain := 0
var _drawn: Array = []
var _input := GridInput.new()


func _ready() -> void:
	Shapes.prepare(self)
	hud.setup(self, "odd_shape", "ODD SHAPE", "Tap the one that is different")
	_input.instant = true
	_input.tapped.connect(func(cell: Vector2i) -> void: tap(cell.y * size.x + cell.x))
	add_child(_input)
	restart()


func restart() -> void:
	score = 0
	found = 0
	level = 1
	streak = 0
	clock = CLOCK
	over = false
	_shown = 0.0
	_last = -1
	_gain = 0
	hud.score(0)
	hud.show_hint("Tap the one that is different", 8.0)
	_deal()


static func size_at(number: int) -> Vector2i:
	return SIZES[mini((number - 1) / 3, SIZES.size() - 1)]


func _deal() -> void:
	size = size_at(level)
	var hard := clampf((level - 1) / 24.0, 0.0, 1.0)
	# New differences join one at a time, and never the same one twice running.
	var open := mini(2 + (level - 1) / 2, 5)
	var order := [Odd.SIZE, Odd.TURN, Odd.DOT, Odd.GAP, Odd.MIRROR]
	kind = order[rng.randi_range(0, open - 1)]
	while kind == _last:
		kind = order[rng.randi_range(0, open - 1)]
	_last = kind
	base = 0.0
	mixed = level > 14 and kind != Odd.TURN and rng.randf() < 0.5
	smaller = rng.randf() < 0.5
	match kind:
		Odd.TURN:
			shape = rng.randi_range(0, 3)
			by_much = lerpf(90.0, LEAST_TURN, sqrt(hard)) * (1.0 if rng.randf() < 0.5 else -1.0)
			base = rng.randi_range(0, 7) * 45.0
		Odd.SIZE:
			shape = rng.randi_range(0, 5)
			by_much = lerpf(0.42, LEAST_SIZE, sqrt(hard))
		Odd.GAP:
			shape = 6
			by_much = lerpf(80.0, LEAST_GAP, hard)
			base = rng.randi_range(0, 3) * 90.0
		Odd.DOT:
			shape = 4 + rng.randi_range(0, 1)
			by_much = lerpf(0.4, 0.3, hard)
		Odd.MIRROR:
			shape = 7 + rng.randi_range(0, 1)
			base = rng.randi_range(0, 3) * 90.0
	var count := size.x * size.y
	_quarters.resize(count)
	for i in count:
		_quarters[i] = rng.randi_range(0, 3) if mixed else 0
	answer = rng.randi_range(0, count - 1)
	_quick_all = 2.2 + count * 0.05
	quick = _quick_all
	_age = 0.0
	_missed = false
	_wrong = -1
	faded.clear()
	_helps = 0
	_input.cells = size
	_input.cursor = _input.cursor.clamp(Vector2i.ZERO, size - Vector2i.ONE)


## Seconds a find gives back, more for a quick one.
func reward() -> float:
	return maxf(1.5, 3.3 - found * 0.025) * (1.35 if quick > 0.0 else 0.8)


func tap(place: int) -> void:
	if over or _shown > 0.0 or place < 0 or place >= size.x * size.y or place == _wrong or place in faded:
		return
	if place != answer:
		_wrong = place
		_wrong_age = 0.0
		_missed = true
		quick = 0.0
		streak = 0
		if found > 0:
			clock = maxf(0.5, clock - FINE)
		hud.play("hit")
		hud.buzz(30)
		hud.shake(6)
		return
	_gain = 2 if quick > 0.0 else 1
	score += _gain
	found += 1
	streak = streak + 1 if _gain == 2 else 0
	# Slow finds hold the level, a wrong tap takes it down.
	if _missed:
		level = maxi(1, level - 1)
	elif _gain == 2 or (_helps == 0 and found % 2 == 0):
		level += 1
	clock = minf(FULL, clock + reward())
	_shown = PRAISE
	hud.score(score)
	hud.play("great" if streak > 0 and streak % 5 == 0 else "good", 1.0 + minf(streak, 8) * 0.12)
	hud.buzz(12)
	hud.burst(_middle(answer), Ui.ACCENT, 8 if _gain == 2 else 4)
	if found == 1:
		hud.show_hint("Quick finds pay double and add time", 5.0)
	elif streak > 0 and streak % 5 == 0:
		hud.show_hint("%d quick finds in a row" % streak, 2.0)


func advance(delta: float) -> void:
	_wrong_age += delta
	_age += delta
	if over:
		return
	if _shown > 0.0:
		_shown -= delta
		if _shown <= 0.0:
			_deal()
		return
	quick = maxf(0.0, quick - delta)
	if _helps < HELP.size() and _age >= HELP[_helps]:
		_help()
	if found == 0:
		return  # the clock waits for the first find
	var before := clock
	clock = maxf(0.0, clock - delta)
	if clock < 5.0 and ceili(before) != ceili(clock):
		hud.play("tick", 1.4)
	if clock <= 0.0:
		over = true
		hud.finish(score)


## Someone who is stuck gets a smaller field to search.
func _help() -> void:
	_helps += 1
	var count := size.x * size.y
	var want := mini(faded.size() + count / 3, count - 2)
	while faded.size() < want:
		var place := rng.randi_range(0, count - 1)
		if place != answer and not place in faded:
			faded.append(place)
	hud.play("tick", 0.8)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


## Only the bars move while the player looks, a few pixels at a time.
func refresh() -> void:
	var field := hud.fit(FIELD)
	var by := field.size.x / FIELD.x
	var room := Rect2(field.position + Vector2(0, TOP * by), field.size - Vector2(0, TOP * by))
	var side := minf(minf(room.size.x / size.x, room.size.y / size.y), 220.0 * by)
	var board := Vector2(size) * side
	_input.rect = Rect2(room.get_center() - board / 2.0, board)
	var moving := _age < POP_IN + 0.05 or _wrong_age < 0.5
	var now := [_input.rect, _input.cursor, _input.show_cursor, ceili(clock * 10.0), ceili(quick * 20.0), _shown > 0.0, over, _helps]
	if moving or now != _drawn:
		_drawn = now
		queue_redraw()


func _middle(place: int) -> Vector2:
	return _input.cell_rect(Vector2i(place % size.x, place / size.x)).get_center()


func _draw() -> void:
	var field := hud.fit(FIELD)
	var by := field.size.x / FIELD.x
	var bar := Rect2(field.position + Vector2(50, 4) * by, Vector2(560, 20) * by)
	draw_rect(bar, Ui.DIM)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * clock / FULL, bar.size.y)), Color.WHITE)
	# The double offer: a short bar that runs out.
	var middle := field.position + Vector2(330, 62) * by
	if quick > 0.0 and _shown <= 0.0:
		_text(middle + Vector2(-120, 0) * by, "x2", 32)
		var wide := 180.0 * by * quick / _quick_all
		draw_rect(Rect2(middle.x - 90.0 * by, middle.y - 5.0 * by, wide, 10.0 * by), Color.WHITE)
	elif _shown > 0.0:
		_text(middle, "Quick! +2" if _gain == 2 else "+1", 32)

	var side := _input.cell_rect(Vector2i.ZERO).size.x
	var grow := minf(1.0, 0.6 + 0.4 * _age / POP_IN)
	var lit := _shown > 0.0 or over
	for i in size.x * size.y:
		var ink := Ui.DIM if i in faded or (lit and i != answer) else Color.WHITE
		_shape(_middle(i), side * (0.33 if kind == Odd.SIZE else 0.37) * grow, i == answer, _quarters[i], ink)
	if lit:
		Shapes.ring(self, _middle(answer), side * 0.49, 0.1, Ui.ACCENT)
	if _wrong >= 0 and _wrong_age < 0.5:
		var at := _middle(_wrong)
		var arm := side * 0.34
		for flip in [-1.0, 1.0]:
			draw_line(at + Vector2(-arm, -arm * flip), at + Vector2(arm, arm * flip), Color.BLACK, 22.0)
			draw_line(at + Vector2(-arm, -arm * flip), at + Vector2(arm, arm * flip), Color.WHITE, 10.0)
	_input.draw_cursor(self)


func _shape(at: Vector2, r: float, odd: bool, quarter: int, ink: Color) -> void:
	var turn := deg_to_rad(base + quarter * 90.0)
	var flip := 1.0
	if odd:
		match kind:
			Odd.TURN: turn += deg_to_rad(by_much)
			Odd.SIZE: r *= 1.0 - by_much if smaller else 1.0 + by_much
			Odd.MIRROR: flip = -1.0
	match shape:
		0:  # arrow head
			_points(at, r, turn, flip, [Vector2(0, -1.1), Vector2(0.85, 0.9), Vector2(0, 0.45), Vector2(-0.85, 0.9)], ink)
		1:  # bar with a head, like a T
			_points(at, r, turn, flip, [Vector2(-0.95, -0.95), Vector2(0.95, -0.95), Vector2(0.95, -0.35), Vector2(0.3, -0.35), Vector2(0.3, 1), Vector2(-0.3, 1), Vector2(-0.3, -0.35), Vector2(-0.95, -0.35)], ink)
		2:  # half a disc
			var list: Array = []
			for i in 13:
				list.append(Vector2.from_angle(PI * i / 12.0) * 1.1 + Vector2(0, -0.45))
			_points(at, r, turn, flip, list, ink)
		3:  # drop
			_points(at, r, turn, flip, [Vector2(0, -1.2), Vector2(0.62, 0.05), Vector2(0.66, 0.5), Vector2(0.36, 0.88), Vector2(0, 1), Vector2(-0.36, 0.88), Vector2(-0.66, 0.5), Vector2(-0.62, 0.05)], ink)
		4:
			Shapes.disc(self, at, r, ink)
		5:
			_points(at, r, turn, flip, [Vector2(-0.9, -0.9), Vector2(0.9, -0.9), Vector2(0.9, 0.9), Vector2(-0.9, 0.9)], ink)
		6:  # ring; the odd one has a gap
			Shapes.ring(self, at, r, 0.35, ink)
		7:  # flag
			_points(at, r, turn, flip, [Vector2(-0.6, -1.1), Vector2(0.95, -0.55), Vector2(-0.2, 0.05), Vector2(-0.2, 1.1), Vector2(-0.6, 1.1)], ink)
		8:  # hook, like an L
			_points(at, r, turn, flip, [Vector2(-0.7, -1), Vector2(-0.15, -1), Vector2(-0.15, 0.45), Vector2(0.8, 0.45), Vector2(0.8, 1), Vector2(-0.7, 1)], ink)
	if not odd:
		return
	if kind == Odd.DOT:
		Shapes.disc(self, at, r * by_much, Color.BLACK)
	elif kind == Odd.GAP:
		var half := deg_to_rad(by_much / 2.0)
		_points(at, r * 1.15, turn, 1.0, [Vector2.ZERO, Vector2.from_angle(-half) * 1.05, Vector2.from_angle(half) * 1.05], Color.BLACK)


func _points(at: Vector2, r: float, turn: float, flip: float, list: Array, ink: Color) -> void:
	var made := PackedVector2Array()
	for point: Vector2 in list:
		made.append(at + Vector2(point.x * flip, point.y).rotated(turn) * r)
	draw_colored_polygon(made, ink)


func _text(at: Vector2, text: String, points: int) -> void:
	var font := ThemeDB.fallback_font
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	draw_string(font, at + Vector2(-wide / 2.0, points * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, points, Color.WHITE)
