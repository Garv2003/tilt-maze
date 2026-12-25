extends Node2D
## Sinkhole: roll to the rings. Every tile you leave shrinks and drops away for
## a while, so your own path is the danger. Quick pickups build a chain.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Tilt := preload("res://shared/tilt.gd")
const Marble := preload("res://games/maze/physics.gd")

const SIZE := Vector2i(8, 11)
const PICKUP := 0.62
const CHAIN_TIME := 3.5
const MAX_CHAIN := 5
const SAVE_RINGS := 20  # no rescue after this many

var marble := Marble.new()
var rng := RandomNumberGenerator.new()
var ring := Vector2i.ZERO
var score := 0
var rings := 0
var chain := 0
var over := false
## The first fall early in a run refills the floor instead of ending it.
var saved := false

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
var hud := Hud.new()
var _box := StyleBoxFlat.new()


func _ready() -> void:
	add_child(_tilt)
	hud.setup(self, "sinkhole", "SINKHOLE", "ROLL TO THE RING")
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
	saved = false
	_since_ring = 0.0
	_smooth = Vector2.ZERO
	_tilt.calibrate()
	hud.score(0)
	_place_ring()


## Seconds from leaving a tile to it dropping. Newcomers get time to turn back.
func crack_time() -> float:
	return maxf(1.3 - rings * 0.03, 0.65)


## How long a hole stays open. It grows, so the floor gets emptier.
func hole_time() -> float:
	return minf(2.0 + rings * 0.15, 8.0)


func is_hole(tile: Vector2i) -> bool:
	return _left.get(tile, 0.0) >= crack_time()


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
		if _left[tile] > crack_time() + hole_time():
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
		if not saved and rings < SAVE_RINGS:
			saved = true
			chain = 0
			_left.clear()
			marble.vel = Vector2.ZERO
			hud.shake(8)
			hud.play("bad")
			hud.show_hint("SAVED ONCE: AVOID THE HOLES", 3.0)
			return
		over = true
		hud.shake(12)
		hud.finish(score)
		return

	if marble.pos.distance_to(Vector2(ring) + Vector2(0.5, 0.5)) < PICKUP:
		chain = mini(chain + 1, MAX_CHAIN) if _since_ring < CHAIN_TIME else 1
		score += chain
		rings += 1
		_since_ring = 0.0
		hud.score(score)
		hud.show_hint("CHAIN x%d" % chain, 1.2)
		hud.play("good", 1.0 + chain * 0.12)
		hud.burst(to_screen(Vector2(ring) + Vector2(0.5, 0.5)))
		hud.buzz()
		_place_ring()


func _process(delta: float) -> void:
	var dt := minf(delta, 0.033)
	_smooth += (_tilt.value - _smooth) * minf(1.0, dt * 12.0)
	advance(dt, _smooth)
	refresh()


func refresh() -> void:
	queue_redraw()


func to_screen(at: Vector2) -> Vector2:
	var board := hud.fit(Vector2(SIZE))
	return board.position + at * board.size.x / SIZE.x


func _draw() -> void:
	var origin := to_screen(Vector2.ZERO)
	var cell := to_screen(Vector2.RIGHT).x - origin.x
	_box.bg_color = Color.WHITE
	for y in SIZE.y:
		for x in SIZE.x:
			var tile := Vector2i(x, y)
			var full := 1.0 - clampf(_left.get(tile, 0.0) / crack_time(), 0.0, 1.0)
			if full <= 0.0:
				continue
			var side := cell * 0.94 * (0.35 + 0.65 * full)
			var centre := origin + (Vector2(tile) + Vector2(0.5, 0.5)) * cell
			_box.set_corner_radius_all(int(side * 0.14))
			draw_style_box(_box, Rect2(centre - Vector2(side, side) / 2, Vector2(side, side)))
	var goal := origin + (Vector2(ring) + Vector2(0.5, 0.5)) * cell
	draw_circle(goal, cell * 0.3, Color.BLACK, false, cell * 0.12 + 10.0, true)
	draw_circle(goal, cell * 0.3, Ui.ACCENT, false, cell * 0.12, true)
	if not over:
		var at := origin + marble.pos * cell
		draw_circle(at, Marble.RADIUS * cell + 3.0, Color.WHITE, true, -1.0, true)
		draw_circle(at, Marble.RADIUS * cell, Color.BLACK, true, -1.0, true)
