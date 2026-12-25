extends Node2D
## Two Step: two linked dots walk a path. One stands while the other swings
## round it. Tap as the swinging dot crosses the next tile. Corners change the
## beat, and side paths of diamonds pay more for a harder rhythm.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")

const FIELD := Vector2(660, 980)
const CELL := 112.0
const HOME := Vector2(330, 690)  # where the standing dot comes to rest
const LESSONS := 6  # steps during which a mistake costs nothing
const SPARES := 2  # mistakes forgiven after that
const CENTRE := 0.035  # seconds from dead centre that still count as exact
const WIDEST := deg_to_rad(43.0)  # never reaches half way to the next choice
const GEM := 3
const SCALE: Array[float] = [1.0, 1.125, 1.25, 1.5, 1.667, 2.0]

var rng := RandomNumberGenerator.new()
var score := 0
var steps := 0
var streak := 0  # exact steps in a row
var spares := SPARES
var over := false
## The path. `next` lists the tiles that can follow, in the order the dot
## reaches them.
var tiles: Array[Dictionary] = []  # {at, next, gem, done}
var here := 0
var back := PI / 2.0  # angle from the standing dot to the tile just left
var turned := 0.0  # how far the swinging dot has come round since

var hud := Hud.new()
var _head := 0  # last tile of the main path
var _way := Vector2i.UP
var _cam := Vector2.ZERO
var _clock := 0.0
var _pop := 1.0
var _pop_text := ""
var _bad := 1.0
var _trail := PackedVector2Array()


func _ready() -> void:
	hud.setup(self, "two_step", "TWO STEP", "TAP WHEN IT CROSSES THE NEXT TILE")
	restart()


func restart() -> void:
	tiles.clear()
	tiles.append({"at": Vector2i.ZERO, "next": [], "gem": false, "done": true})
	_head = 0
	_way = Vector2i.UP
	here = 0
	back = PI / 2.0
	turned = 0.0
	score = 0
	steps = 0
	streak = 0
	spares = SPARES
	over = false
	_pop = 1.0
	_bad = 1.0
	_cam = Vector2.ZERO
	_trail.clear()
	for i in 5:
		_lay(Vector2i.UP)
	_extend()
	hud.score(0)


## Radians per second.
func speed() -> float:
	return deg_to_rad(minf(205.0 + maxf(0.0, steps - 4) * 2.2, 500.0))


## How far off, in radians, a tap may be.
func window() -> float:
	return minf(lerpf(0.19, 0.1, clampf(steps / 110.0, 0.0, 1.0)) * speed(), WIDEST)


func _new_tile(at: Vector2i, gem := false) -> int:
	tiles.append({"at": at, "next": [], "gem": gem, "done": false})
	return tiles.size() - 1


func _lay(way: Vector2i) -> void:
	var made := _new_tile(tiles[_head].at + way)
	tiles[_head].next.append(made)
	_head = made
	_way = way


## The path never goes down, so it can never run into itself.
func _extend() -> void:
	while tiles.size() < here + 34:
		var hard := clampf((tiles.size() - 6) / 90.0, 0.0, 1.0)
		if _way != Vector2i.UP:
			_lay(_way if rng.randf() < 0.3 else Vector2i.UP)
		elif tiles.size() > 9 and rng.randf() < 0.2:
			_lay_fork(Vector2i.LEFT if rng.randf() < 0.6 else Vector2i.RIGHT)
		elif rng.randf() < lerpf(0.28, 0.6, hard):
			_lay(Vector2i.LEFT if rng.randf() < 0.5 else Vector2i.RIGHT)
		else:
			_lay(Vector2i.UP)


## Straight on, or round by way of three gems.
func _lay_fork(side: Vector2i) -> void:
	var from := _head
	_lay(Vector2i.UP)
	_lay(Vector2i.UP)
	var at: Vector2i = tiles[from].at + side
	var first := _new_tile(at, true)
	var second := _new_tile(at + Vector2i.UP, true)
	var third := _new_tile(at + Vector2i.UP * 2, true)
	tiles[first].next.append(second)
	tiles[second].next.append(third)
	tiles[third].next.append(_head)
	if side == Vector2i.LEFT:
		tiles[from].next.push_front(first)
	else:
		tiles[from].next.append(first)
	_lay(Vector2i.UP)


## How far the dot must turn to stand over that tile.
func turn_to(tile: int) -> float:
	var way := Vector2(tiles[tile].at - tiles[here].at)
	return fposmod(way.angle() - back - 0.01, TAU) + 0.01


func seconds_to(tile: int) -> float:
	return (turn_to(tile) - turned) / speed()


func advance(delta: float) -> void:
	_pop += delta
	_bad += delta
	_cam = _cam.lerp(Vector2(tiles[here].at) * CELL, 1.0 - exp(-delta * 7.0))
	if over:
		return
	_clock += delta
	turned += speed() * delta
	_trail.append(_swinging())
	if _trail.size() > 12:
		_trail.remove_at(0)
	if turned > turn_to(tiles[here].next[-1]) + window():
		if steps < LESSONS:
			if turned >= TAU:
				turned -= TAU
		else:
			_miss("TOO LATE")


func tap() -> void:
	if over:
		return
	var best := -1
	var off := INF
	for tile in tiles[here].next:
		var away := absf(turned - turn_to(tile))
		if away < off:
			off = away
			best = tile
	if off > window():
		_miss("TOO SOON" if turned < turn_to(best) else "TOO LATE")
		return
	_step(best, off <= CENTRE * speed())


func _step(tile: int, exact: bool) -> void:
	var from: Vector2i = tiles[here].at
	here = tile
	back = Vector2(from - tiles[here].at).angle()
	turned = 0.0
	steps += 1
	streak = streak + 1 if exact else 0
	var gem: bool = tiles[here].gem
	tiles[here].done = true
	var gain := (GEM if gem else 1) * (2 if exact else 1)
	score += gain
	hud.score(score)
	hud.play("good" if exact else "tap", SCALE[streak % SCALE.size()] * (1.0 if exact else 0.8))
	if gem:
		hud.play("tick", 1.5)
	hud.buzz(14 if exact else 8)
	_pop = 0.0
	_pop_text = "+%d" % gain
	if exact:
		hud.burst(to_screen(_spot(here)), Ui.ACCENT if gem else Color.WHITE, 6 + mini(streak, 8))
		if streak % 10 == 0:
			hud.show_hint("EXACT STEPS: %d" % streak, 1.4)
			hud.play("great")
			spares = mini(spares + 1, SPARES)
	_extend()


func _miss(why: String) -> void:
	_bad = 0.0
	streak = 0
	hud.show_hint(why, 1.2)
	if steps < LESSONS:
		hud.play("tick", 0.6)
		return
	hud.shake(7)
	if spares > 0:
		spares -= 1
		turned = 0.0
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


func _spot(tile: int) -> Vector2:
	return Vector2(tiles[tile].at) * CELL


func _swinging() -> Vector2:
	return _spot(here) + Vector2.from_angle(back + turned) * CELL


func to_screen(at: Vector2) -> Vector2:
	var field := hud.fit(FIELD)
	return field.position + (at - _cam + HOME) * field.size.x / FIELD.x


func _draw() -> void:
	var field := hud.fit(FIELD)
	var by := field.size.x / FIELD.x
	draw_set_transform(field.position + (HOME - _cam) * by, 0.0, Vector2(by, by))
	var top := _cam.y - HOME.y - field.position.y / by + 160.0 / by

	var first := maxi(0, here - 12)
	var lowest: int = tiles[here].at.y + 2
	for i in range(first, tiles.size()):
		if tiles[i].at.y > lowest:
			continue
		for to in tiles[i].next:
			var end := _spot(to)
			if end.y > top - 10.0:
				var walked: bool = tiles[i].done and tiles[to].done
				draw_line(_spot(i), end, Ui.DIM if walked or to <= here else Color(0.5, 0.5, 0.5), 8.0)
	var coming: Array = tiles[here].next
	for i in range(first, tiles.size()):
		var at := _spot(i)
		if at.y < top or tiles[i].at.y > lowest:
			continue
		var old: bool = tiles[i].done or tiles[i].at.y > tiles[here].at.y
		var side := CELL * (0.56 if not i in coming else 0.72)
		var tone := Ui.DIM if old else Color.WHITE
		if tiles[i].gem:
			_diamond(at, side * 0.72, tone)
			if not old:
				_text(at, str(GEM), 34, Color.BLACK)
		else:
			draw_rect(Rect2(at - Vector2(side, side) / 2.0, Vector2(side, side)), tone)

	var stand := _spot(here)
	draw_circle(stand, CELL, Ui.DIM, false, 3.0, true)
	if steps < 12 and not over:
		# Where a tap counts.
		for tile in coming:
			var middle := back + turn_to(tile)
			draw_arc(stand, CELL * 1.42, middle - window(), middle + window(), 16, Color.WHITE, 7.0, true)
	for i in range(1, _trail.size()):
		draw_line(_trail[i - 1], _trail[i], Color(Ui.ACCENT, 0.6 * i / _trail.size()), 22.0 * i / _trail.size())
	var swing := _swinging()
	draw_line(stand, swing, Color.BLACK, 20.0, true)
	draw_line(stand, swing, Ui.ACCENT, 8.0, true)
	_dot(stand, steps % 2 == 0)
	_dot(swing, steps % 2 == 1)
	if _bad < 0.35:
		draw_circle(swing, 30.0 + _bad * 90.0, Color(1, 1, 1, 1.0 - _bad / 0.35), false, 6.0, true)
	if _pop < 0.5:
		_text(stand - (swing - stand).limit_length(70.0), _pop_text, 44, Color(1, 1, 1, minf(1.0, (0.5 - _pop) * 5.0)))

	# Mistakes left.
	draw_set_transform(field.position, 0.0, Vector2(by, by))
	for i in SPARES:
		var at := Vector2(330.0 + (i - (SPARES - 1) / 2.0) * 44.0, FIELD.y - 12.0)
		draw_circle(at, 12.0, Color.WHITE if i < spares else Ui.DIM, i < spares, -1.0 if i < spares else 3.0, true)


## One dot is solid and the other hollow, so you can see them trade places.
func _dot(at: Vector2, solid: bool) -> void:
	draw_circle(at, 33.0, Color.BLACK, true, -1.0, true)
	draw_circle(at, 27.0, Ui.ACCENT, true, -1.0, true)
	if not solid:
		draw_circle(at, 14.0, Color.BLACK, true, -1.0, true)


func _diamond(at: Vector2, r: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0)]), color)


func _text(at: Vector2, text: String, size: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(font, at + Vector2(-wide / 2.0, size * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
