extends Node2D
## Overunder: the marble rolls by itself; tap to swap between the floor and the
## tops. Each stretch of track offers the floor, the tops, or both.

signal exit_requested

const Ui := preload("res://shared/ui.gd")

enum Kind { BOTH, LOW, HIGH }

const RADIUS := 0.3
const TOP := 1.7  # height of the tops, in units
const START_SPEED := 5.0
const MAX_SPEED := 11.0
const LATE := 0.16  # a swap this close to the end earns a bonus
const LATE_BONUS := 5
const AHEAD := 24.0

var rng := RandomNumberGenerator.new()
var track: Array[Dictionary] = []  # {kind, from, to, pit}
var x := 0.0
var high := false
var bonus := 0
var over := false

var _height := 0.0
var _hud := Ui.Hud.new()


func _ready() -> void:
	_hud.back.connect(func() -> void: exit_requested.emit())
	_hud.retry.connect(restart)
	add_child(_hud)
	_hud.title.text = "OVERUNDER"
	restart()


func restart() -> void:
	x = 0.0
	high = false
	bonus = 0
	over = false
	_height = 0.0
	track = [{"kind": Kind.LOW, "from": -10.0, "to": 6.0, "pit": false}]
	_extend()
	_hud.message.text = "TAP TO SWAP"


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
		var seconds := rng.randf_range(0.6, 1.0)
		if track[-1].kind == Kind.BOTH:
			kind = Kind.LOW if rng.randf() < 0.5 else Kind.HIGH
			seconds = rng.randf_range(0.35, 0.8)
		track.append({
			"kind": kind, "from": from, "to": from + speed * seconds, "pit": rng.randf() < 0.5,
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
		Input.vibrate_handheld(12)
	high = not high


func advance(delta: float) -> void:
	if over:
		return
	x += speed_at(x) * delta
	_extend()
	var kind: Kind = current().kind
	if (kind == Kind.LOW and high) or (kind == Kind.HIGH and not high):
		over = true
		_hud.finish("overunder", score())
		return
	if x > 6.0:
		_hud.message.text = str(score())


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	_height = move_toward(_height, TOP if high else 0.0, delta * 16.0)
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed:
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
	var at := Vector2(view.x * 0.25, floor_y - (_height + RADIUS) * unit)
	draw_circle(at, RADIUS * unit, Ui.ACCENT, true, -1.0, true)
	var spoke := Vector2.from_angle(x / RADIUS) * RADIUS * unit * 0.55
	draw_circle(at + spoke, unit * 0.06, Color.BLACK, true, -1.0, true)
