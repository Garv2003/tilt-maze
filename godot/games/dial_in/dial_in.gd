extends Node2D
## Dial In: a hand sweeps a dial. Tap while it is over the mark and it turns
## back towards a new one. The last sliver of the mark pays three, but every
## sliver also winds the hand up faster.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")

const FIELD := Vector2(660, 980)
const MIDDLE := Vector2(330, 470)
const R := 265.0
const THICK := 62.0
const START_PACE := 2.0  # radians per second
const MAX_PACE := 6.5
const SLIVER := 0.3  # share of the mark that pays three
const FORGIVE := Vector2(0.09, 0.04)  # seconds either side of the mark: first, last
const ROUND := 12  # hits in one dial
const LESSONS := 3  # hits during which a mistake costs nothing
const SPARES := 2
const LEAST_TIME := 0.5  # seconds from one mark to the next, at the very least

var rng := RandomNumberGenerator.new()
var score := 0
var hits := 0
var slivers := 0  # in a row
var spares := SPARES
var pace := START_PACE
var over := false
var hand := -PI / 2.0
var way := 1.0
## Radians of travel until the mark begins; negative once inside it.
var to_mark := 0.0
var width := 0.8
## Outlines to ignore: travel from the hand to where each begins.
var decoys: Array[float] = []

var hud := Hud.new()
var _pop := 1.0
var _pop_text := ""
var _kick := 1.0
var _bad := 1.0
var _shown := 0.0  # seconds since this mark appeared
var _ghost := Vector2.ZERO  # the mark just hit: start angle and signed width


func _ready() -> void:
	hud.setup(self, "dial_in", "DIAL IN", "TAP WHEN THE HAND IS ON THE MARK")
	restart()


func restart() -> void:
	score = 0
	hits = 0
	slivers = 0
	spares = SPARES
	pace = START_PACE
	over = false
	hand = -PI / 2.0
	way = 1.0
	_pop = 1.0
	_kick = 1.0
	_bad = 1.0
	_ghost = Vector2.ZERO
	_deal()
	to_mark = 2.0
	hud.score(0)


func forgive() -> float:
	return lerpf(FORGIVE.x, FORGIVE.y, clampf(hits / 80.0, 0.0, 1.0)) * pace


func dial() -> int:
	return hits / ROUND + 1


## Later dials have narrower marks, and one dial is never the same throughout.
func _deal() -> void:
	width = maxf(0.85 - hits * 0.012, 0.28) * rng.randf_range(0.85, 1.1)
	to_mark = rng.randf_range(maxf(0.9, LEAST_TIME * pace), 4.2)
	decoys.clear()
	_shown = 0.0
	if dial() < 3:
		return
	# Outlines stand clear of the mark and of the hand.
	var at := maxf(0.5, pace * 0.3)
	for i in mini(dial() - 2, 2):
		if at + width + 0.3 < to_mark and rng.randf() < 0.75:
			at = rng.randf_range(at, to_mark - width - 0.3)
			decoys.append(at)
			at += width + 0.25


func advance(delta: float) -> void:
	_pop += delta
	_kick += delta
	_bad += delta
	_shown += delta
	if over:
		return
	var turn := pace * delta
	hand += way * turn
	to_mark -= turn
	for i in decoys.size():
		decoys[i] -= turn
	if to_mark < -(width + forgive()):
		to_mark += TAU
		decoys.clear()
		_miss("PASSED IT")


## Seconds until the middle of the mark, or of its last sliver.
func seconds_to(sliver := false) -> float:
	return (to_mark + width * (1.0 - SLIVER / 2.0 if sliver else 0.45)) / pace


func tap() -> void:
	if over:
		return
	var inside := -to_mark
	if inside < -forgive() or inside > width + forgive():
		_miss("TOO SOON")
		return
	var fine := inside >= width * (1.0 - SLIVER) and inside <= width + 0.03 * pace
	_ghost = Vector2(hand + way * to_mark, way * width)
	hits += 1
	slivers = slivers + 1 if fine else 0
	var gain := 3 if fine else 1
	score += gain
	pace = minf(pace + (0.09 if fine else 0.06), MAX_PACE)
	way = -way
	_kick = 0.0
	_pop = 0.0
	_pop_text = "+%d" % gain
	hud.score(score)
	hud.buzz(16 if fine else 8)
	var tip := to_screen(MIDDLE + Vector2.from_angle(hand) * R)
	if fine:
		hud.play("good", 1.0 + mini(slivers, 12) * 0.1)
		hud.burst(tip, Ui.ACCENT, 12 + mini(slivers, 8))
	else:
		hud.play("tap", 1.0 + (hits % ROUND) * 0.04)
		hud.burst(tip, Color.WHITE, 5)
	if hits % ROUND == 0:
		# A full dial gives a breath and a spare back.
		pace *= 0.93
		spares = mini(spares + 1, SPARES)
		hud.play("great")
		hud.shake(5)
		hud.show_hint("DIAL %d%s" % [dial(), ": SKIP THE OUTLINES" if dial() == 3 else ""], 2.5)
	_deal()


func _miss(why: String) -> void:
	_bad = 0.0
	slivers = 0
	hud.show_hint(why, 1.4)
	if hits < LESSONS:
		hud.play("tick", 0.6)
		return
	hud.shake(8)
	if spares > 0:
		spares -= 1
		hud.play("hit")
		hud.buzz(30)
		return
	over = true
	hud.finish(score)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if Ui.is_tap(event):
		tap()


func to_screen(at: Vector2) -> Vector2:
	var field := hud.fit(FIELD)
	return field.position + at * field.size.x / FIELD.x


func _draw() -> void:
	var field := hud.fit(FIELD)
	var by := field.size.x / FIELD.x
	draw_set_transform(field.position, 0.0, Vector2(by, by))
	draw_circle(MIDDLE, R, Color(0.17, 0.17, 0.17), false, THICK, true)

	# Hits in this dial.
	for i in ROUND:
		var out := Vector2.from_angle(-PI / 2.0 + TAU * i / ROUND)
		var done := i < hits % ROUND
		draw_line(MIDDLE + out * 172.0, MIDDLE + out * (200.0 if done else 184.0), Color.WHITE if done else Ui.DIM, 10.0 if done else 5.0, true)

	if _kick < 0.25 and _ghost.y != 0.0:
		var fade := 1.0 - _kick / 0.25
		draw_arc(MIDDLE, R + _kick * 160.0, _ghost.x, _ghost.x + _ghost.y, 24, Color(1, 1, 1, fade), THICK * fade, true)
	for from in decoys:
		if from > -width:
			_outline(hand + way * from, way * width)
	var start := hand + way * to_mark
	var grown := minf(1.0, _shown * 7.0)
	var plain := way * width * (1.0 - SLIVER)
	draw_arc(MIDDLE, R, start, start + plain * grown, 24, Ui.ACCENT, THICK, true)
	if grown >= 1.0:
		# The sliver is taller and split off, so it does not rest on colour.
		var tail := start + way * width
		draw_arc(MIDDLE, R, start + plain + way * 0.03, tail, 12, Ui.ACCENT, THICK + 34.0, true)
		_text(MIDDLE + Vector2.from_angle(tail - way * width * SLIVER * 0.5) * (R + 76.0), "3", 40, Color.WHITE)

	var tip := Vector2.from_angle(hand)
	var push := maxf(0.0, 0.12 - _kick) * 160.0
	draw_line(MIDDLE, MIDDLE + tip * (R + THICK / 2.0 + 6.0 + push), Color.BLACK, 24.0)
	draw_line(MIDDLE, MIDDLE + tip * (R + THICK / 2.0 + push), Color.WHITE, 12.0, true)
	draw_circle(MIDDLE, 78.0, Color.BLACK)
	draw_circle(MIDDLE, 78.0, Color.WHITE, false, 8.0, true)
	if _bad < 0.4:
		draw_circle(MIDDLE, 78.0 + _bad * 300.0, Color(1, 1, 1, 1.0 - _bad / 0.4), false, 8.0, true)
	if _pop < 0.6:
		_text(MIDDLE, _pop_text, 64, Color.WHITE)
	else:
		_text(MIDDLE, str(ROUND - hits % ROUND), 56, Color(0.6, 0.6, 0.6))

	for i in SPARES:
		var at := Vector2(FIELD.x / 2.0 + (i - 0.5) * 44.0, FIELD.y - 70.0)
		if i < spares:
			draw_circle(at, 12.0, Color.WHITE, true, -1.0, true)
		else:
			draw_circle(at, 12.0, Ui.DIM, false, 3.0, true)


func _outline(from: float, by: float) -> void:
	var points := PackedVector2Array()
	for i in 13:
		points.append(MIDDLE + Vector2.from_angle(from + by * i / 12.0) * (R + THICK / 2.0))
	for i in range(12, -1, -1):
		points.append(MIDDLE + Vector2.from_angle(from + by * i / 12.0) * (R - THICK / 2.0))
	points.append(points[0])
	draw_polyline(points, Color(0.75, 0.75, 0.75), 4.0, true)


func _text(at: Vector2, text: String, size: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(font, at + Vector2(-wide / 2.0, size * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
