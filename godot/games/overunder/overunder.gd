extends Node2D
## Overunder: the marble rolls by itself; tap to swap between the floor and the
## tops. Each stretch of track offers the floor, the tops, or both.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")

enum Kind { BOTH, LOW, HIGH }

const RADIUS := 0.3
const TOP := 1.7  # height of the tops, in units
const START_SPEED := 5.0
const MAX_SPEED := 11.0
const LATE := 0.16  # a swap this close to the end earns a bonus
const LATE_BONUS := 5
const DOT_BONUS := 3
const DOTS_FROM := 25.0  # the first stretch is only about swapping
const AHEAD := 24.0
## One mistake is forgiven before this distance, while the rule is still new.
const RESCUE_UNTIL := 90.0

var rng := RandomNumberGenerator.new()
var track: Array[Dictionary] = []  # {kind, from, to, pit}
var x := 0.0
var high := false
var bonus := 0
var dots := 0  # taken in a row
var over := false

var _rescued := false

var _height := 0.0
var hud := Hud.new()


func _ready() -> void:
	hud.setup(self, "overunder", "OVERUNDER", "TAP TO SWAP")
	restart()


func restart() -> void:
	x = 0.0
	high = false
	bonus = 0
	dots = 0
	over = false
	_rescued = false
	_height = 0.0
	track = [{"kind": Kind.LOW, "from": -10.0, "to": 6.0, "pit": false, "dot": false, "dot_high": false}]
	_extend()
	hud.score(0)


func score() -> int:
	return int(x / 5.0) + bonus


static func speed_at(distance: float) -> float:
	return minf(START_SPEED + distance * 0.012, MAX_SPEED)


## Stretches with both ways open alternate with single ones, and are timed in
## seconds so there is always room to react at any speed.
func _extend() -> void:
	while track[-1].to < x + AHEAD:
		var from: float = track[-1].to
		var speed := speed_at(from)
		var kind := Kind.BOTH
		# Room to react: generous at first, tight from about 600 units on.
		var calm := clampf(1.0 - from / 600.0, 0.0, 1.0)
		var seconds := rng.randf_range(0.42, 0.7) + 0.6 * calm
		if track[-1].kind == Kind.BOTH:
			kind = Kind.LOW if rng.randf() < 0.5 else Kind.HIGH
			seconds = rng.randf_range(0.3, 0.7) + 0.2 * calm
		track.append({
			"kind": kind, "from": from, "to": from + speed * seconds, "pit": rng.randf() < 0.5,
			# A dot waits on one of two open ways, so it can cost an extra swap.
			"dot": kind == Kind.BOTH and from > DOTS_FROM and rng.randf() < 0.65, "dot_high": rng.randf() < 0.5,
		})
	while track[0].to < x - 6.0:
		track.pop_front()


func current() -> Dictionary:
	for part in track:
		if x < part.to:
			return part
	return track[-1]


func tap() -> void:
	if over:
		return
	var part := current()
	if part.kind == Kind.BOTH and part.to - x < LATE * speed_at(x):
		bonus += LATE_BONUS
		hud.show_hint("CLOSE CALL +%d" % LATE_BONUS, 1.2)
		hud.play("great")
		hud.buzz()
	else:
		hud.play("tap", 1.2 if not high else 1.0)
	high = not high


func advance(delta: float) -> void:
	if over:
		return
	x += speed_at(x) * delta
	_extend()
	var kind: Kind = current().kind
	if (kind == Kind.LOW and high) or (kind == Kind.HIGH and not high):
		if x < RESCUE_UNTIL and not _rescued:
			_rescued = true
			high = not high
			hud.show_hint("SAVED ONCE: TAP TO SWAP", 3.0)
			hud.play("hit")
			hud.shake(6)
			return
		over = true
		hud.shake(14)
		hud.finish(score())
		return
	_take_dot(current())
	hud.message.text = str(score())


static func dot_at(part: Dictionary) -> float:
	return lerpf(part.from, part.to, 0.6)


func _take_dot(part: Dictionary) -> void:
	if not part.dot or x < dot_at(part) - RADIUS:
		return
	part.dot = false
	if part.dot_high != high:
		dots = 0
		return
	dots += 1
	bonus += DOT_BONUS
	hud.show_hint("DOT +%d" % DOT_BONUS, 1.0)
	hud.play("good", 1.0 + minf(dots, 10) * 0.1)
	hud.buzz(8)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	_height = move_toward(_height, TOP if high else 0.0, delta * 16.0)
	refresh()


func refresh() -> void:
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if Ui.is_tap(event):
		tap()


func _draw() -> void:
	var view := get_viewport_rect().size
	var unit := view.x / 8.0
	var floor_y := view.y * 0.6
	var left := view.x * 0.25 - x * unit
	var slab := unit * 0.22
	for part in track:
		var from: float = left + part.from * unit
		var width: float = (part.to - part.from) * unit
		if from > view.x or from + width < 0.0:
			continue
		var top := floor_y - TOP * unit
		var pit: bool = part.kind == Kind.HIGH and part.pit
		if not pit:
			draw_rect(Rect2(from, floor_y, width + 1.0, slab), Color.WHITE)
		if part.kind == Kind.HIGH and not pit:
			draw_rect(Rect2(from, top, width, floor_y - top), Color.WHITE)
		elif part.kind != Kind.LOW:
			draw_rect(Rect2(from, top, width + 1.0, slab), Color.WHITE)
	for part in track:
		if part.dot:
			var spot := Vector2(left + dot_at(part) * unit, floor_y - ((TOP if part.dot_high else 0.0) + RADIUS) * unit)
			draw_circle(spot, unit * 0.2, Color.BLACK, true, -1.0, true)
			draw_circle(spot, unit * 0.13, Ui.ACCENT, false, unit * 0.07, true)
	var at := Vector2(view.x * 0.25, floor_y - (_height + RADIUS) * unit)
	draw_circle(at, RADIUS * unit + 6.0, Color.BLACK, true, -1.0, true)
	draw_circle(at, RADIUS * unit, Ui.ACCENT, true, -1.0, true)
	var spoke := Vector2.from_angle(x / RADIUS) * RADIUS * unit * 0.55
	draw_circle(at + spoke, unit * 0.06, Color.BLACK, true, -1.0, true)
