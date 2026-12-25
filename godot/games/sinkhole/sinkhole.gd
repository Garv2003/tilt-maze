extends Node2D
## Sinkhole: roll to the rings. Every tile you leave shrinks and drops away for
## a while, so your own path is the danger. Quick pickups build a chain.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Tilt := preload("res://shared/tilt.gd")
const Marble := preload("res://games/maze/physics.gd")

const SIZE := Vector2i(8, 11)
const CRACK := 0.7  # seconds from leaving a tile to it dropping
const PICKUP := 0.62
const CHAIN_TIME := 3.5
const MAX_CHAIN := 5

var marble := Marble.new()
var rng := RandomNumberGenerator.new()
var ring := Vector2i.ZERO
var score := 0
var rings := 0
var chain := 0
var over := false

## Seconds since each damaged tile was left. Tiles not listed are whole.
var _left := {}
var _at := Vector2i.ZERO
var _since_ring := 0.0
var _walls: Array[Rect2] = [
	Rect2(-1, -1, SIZE.x + 2, 1),
	Rect2(-1, SIZE.y, SIZE.x + 2, 1),
	Rect2(-1, 0, 1, SIZE.y),
	Rect2(SIZE.x, 0, 1, SIZE.y),
]
var _tilt := Tilt.new()
var _smooth := Vector2.ZERO
var _hud := Ui.Hud.new()
var _box := StyleBoxFlat.new()


func _ready() -> void:
	add_child(_tilt)
	_hud.back.connect(func() -> void: exit_requested.emit())
	_hud.retry.connect(restart)
	add_child(_hud)
	_hud.title.text = "SINKHOLE"
	restart()


func restart() -> void:
	_left.clear()
	_at = SIZE / 2
	marble.pos = Vector2(_at) + Vector2(0.5, 0.5)
	marble.vel = Vector2.ZERO
	score = 0
	rings = 0
	chain = 0
	over = false
	_since_ring = 0.0
	_smooth = Vector2.ZERO
	_tilt.calibrate()
	_hud.message.text = "ROLL TO THE RING"
	_place_ring()


## How long a hole stays open. It grows, so the floor gets emptier.
func hole_time() -> float:
	return minf(3.0 + rings * 0.12, 8.0)


func is_hole(tile: Vector2i) -> bool:
	return _left.get(tile, 0.0) >= CRACK


func _place_ring() -> void:
	var free: Array[Vector2i] = []
	for y in SIZE.y:
		for x in SIZE.x:
			var tile := Vector2i(x, y)
			if not _left.has(tile) and Vector2(tile).distance_to(Vector2(_at)) >= 3.0:
				free.append(tile)
	ring = free[rng.randi_range(0, free.size() - 1)] if not free.is_empty() else SIZE - ring - Vector2i.ONE


func advance(delta: float, tilt: Vector2) -> void:
	if over:
		return
	_since_ring += delta
	for tile in _left.keys():
		_left[tile] += delta
		if _left[tile] > CRACK + hole_time():
			_left.erase(tile)

	marble.step_frame(_walls, tilt, delta)
	var tile := Vector2i(marble.pos).clamp(Vector2i.ZERO, SIZE - Vector2i.ONE)
	if tile != _at:
		if not _left.has(_at):
			_left[_at] = 0.0
		_at = tile

	# Clipping a corner is forgiven; the marble must be well inside the hole.
	var off := (marble.pos - Vector2(tile) - Vector2(0.5, 0.5)).abs()
	if is_hole(tile) and maxf(off.x, off.y) < 0.36:
		over = true
		_hud.finish("sinkhole", score)
		return

	if marble.pos.distance_to(Vector2(ring) + Vector2(0.5, 0.5)) < PICKUP:
		chain = mini(chain + 1, MAX_CHAIN) if _since_ring < CHAIN_TIME else 1
		score += chain
		rings += 1
		_since_ring = 0.0
		_hud.message.text = "%d   x%d" % [score, chain]
		Input.vibrate_handheld(12)
		_place_ring()


func _process(delta: float) -> void:
	var dt := minf(delta, 0.033)
	_smooth += (_tilt.value - _smooth) * minf(1.0, dt * 12.0)
	advance(dt, _smooth)
	queue_redraw()


func _draw() -> void:
	var view := get_viewport_rect().size
	var cell := minf((view.x - 60.0) / SIZE.x, (view.y - 420.0) / SIZE.y)
	var origin := (view - Vector2(SIZE) * cell) / 2.0
	_box.bg_color = Color.WHITE
	for y in SIZE.y:
		for x in SIZE.x:
			var tile := Vector2i(x, y)
			var full := 1.0 - clampf(_left.get(tile, 0.0) / CRACK, 0.0, 1.0)
			if full <= 0.0:
				continue
			var side := cell * 0.94 * (0.35 + 0.65 * full)
			var centre := origin + (Vector2(tile) + Vector2(0.5, 0.5)) * cell
			_box.set_corner_radius_all(int(side * 0.14))
			draw_style_box(_box, Rect2(centre - Vector2(side, side) / 2, Vector2(side, side)))
	var goal := origin + (Vector2(ring) + Vector2(0.5, 0.5)) * cell
	draw_circle(goal, cell * 0.3, Ui.ACCENT, false, cell * 0.12, true)
	if not over:
		var at := origin + marble.pos * cell
		draw_circle(at, Marble.RADIUS * cell + 3.0, Color.WHITE, true, -1.0, true)
		draw_circle(at, Marble.RADIUS * cell, Color.BLACK, true, -1.0, true)
