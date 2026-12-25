extends Node2D
## Bank Shot: hit the white ball so the orange one drops. Every cushion used on
## the way pays extra. Grey balls slowly fill the table, and where the white ball
## stops is where the next shot starts.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")

const SIZE := Vector2(8, 13)
const BALL := 0.32
const FAST := 17.0
const FELT := 3.4  # how quickly balls slow
const CUSHION := 0.86
const LIVELY := 0.96  # speed kept when two balls meet
const DT := 1.0 / 120
const MISSES := 3
const MOST_GREY := 6
const PAID_CUSHIONS := 3
const POCKETS: Array[Vector2] = [
	Vector2(0.12, 0.12), Vector2(7.88, 0.12), Vector2(0.0, 6.5),
	Vector2(8.0, 6.5), Vector2(0.12, 12.88), Vector2(7.88, 12.88),
]


## The shared aim turns too fast for exact shots on a keyboard.
class FineAim extends "res://shared/aim.gd":
	var _held := 0.0

	func _process(delta: float) -> void:
		var turn := Input.get_axis("ui_left", "ui_right")
		var power := Input.get_axis("ui_down", "ui_up")
		if not enabled or _finger != -1 or (turn == 0.0 and power == 0.0):
			_held = 0.0
			return
		_held += delta
		var rate := lerpf(0.06, 1.6, clampf((_held - 0.25) / 1.0, 0.0, 1.0))
		var length := clampf(_keys.length() + power * delta * 0.6, 0.1, 1.0)
		_keys = _keys.normalized().rotated(turn * delta * rate) * length
		pull = _keys


var rng := RandomNumberGenerator.new()
var score := 0
var pots := 0
var misses := 0
var over := false
## Ball 0 is the white one, 1 the orange one, the rest are grey.
var at := PackedVector2Array()
var velocity := PackedVector2Array()
var rolling := false
var hud := Hud.new()

var _aim := FineAim.new()
var _spare := 0.0
var _dropped: Array[int] = []  # during this shot, in order
var _touched := false  # white has met orange
var _banks := 0
var _knock := 0.0  # loudest meeting in this frame
var _thud := 0.0  # loudest cushion in this frame
var _saved := false  # the one free drop of the white ball is used
var _shown := 0.0  # seconds since the orange ball appeared
var _last_pocket := Vector2.ZERO
var _seen := []


func _ready() -> void:
	hud.setup(self, "bank_shot", "BANK SHOT", "SINK THE COLOURED BALL")
	_aim.released.connect(strike)
	add_child(_aim)
	restart()


func restart() -> void:
	score = 0
	pots = 0
	misses = 0
	over = false
	rolling = false
	_saved = false
	_spare = 0.0
	at = PackedVector2Array([Vector2(4, 9.5), Vector2(-9, -9)])
	velocity = PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
	place_orange()
	hud.score(0)
	_seen.clear()


func can_strike() -> bool:
	return not rolling and not over


## `shot` points where the white ball goes; its length 0..1 is the power.
func strike(shot: Vector2) -> void:
	if not can_strike():
		return
	velocity[0] = shot * FAST
	rolling = true
	_begin_shot()
	hud.play("hit", 1.4 + shot.length() * 0.5)
	hud.buzz()


func _begin_shot() -> void:
	_dropped.clear()
	_touched = false
	_banks = 0


## Pockets start wide and narrow as the run goes on.
func mouth() -> float:
	return lerpf(1.15, 0.84, clampf(pots / 30.0, 0.0, 1.0))


func in_play(ball: int) -> bool:
	return at[ball].x > -5.0


## One small step of every ball. Returns false once all are still.
func _roll() -> bool:
	var moving := false
	var wide := mouth()
	for i in at.size():
		var way := velocity[i]
		if way == Vector2.ZERO:
			continue
		var speed := way.length()
		if speed <= FELT * DT:
			velocity[i] = Vector2.ZERO
			continue
		moving = true
		var to := at[i] + way * DT
		way *= (speed - FELT * DT) / speed
		# The white ball has to be further in than the others to drop.
		var reach := 0.0
		for p in 6:
			if p == 2 or p == 3:
				reach = 0.42 if i == 0 else 0.56 * wide
			else:
				reach = 0.45 if i == 0 else 0.62 * wide
			if to.distance_squared_to(POCKETS[p]) < reach * reach:
				_dropped.append(i)
				_last_pocket = POCKETS[p]
				to = Vector2(-9, -9 - i * 2)
				way = Vector2.ZERO
				break
		if way != Vector2.ZERO:
			var hit := false
			if to.x < BALL or to.x > SIZE.x - BALL:
				way.x = absf(way.x) * CUSHION * (1.0 if to.x < BALL else -1.0)
				to.x = clampf(to.x, BALL, SIZE.x - BALL)
				hit = true
			if to.y < BALL or to.y > SIZE.y - BALL:
				way.y = absf(way.y) * CUSHION * (1.0 if to.y < BALL else -1.0)
				to.y = clampf(to.y, BALL, SIZE.y - BALL)
				hit = true
			if hit:
				_thud = maxf(_thud, speed)
				if (i == 0 and not _touched) or (i == 1 and _touched):
					_banks += 1
		at[i] = to
		velocity[i] = way
	for i in at.size():
		for j in range(i + 1, at.size()):
			if velocity[i] == Vector2.ZERO and velocity[j] == Vector2.ZERO:
				continue
			var by := at[j] - at[i]
			var gap := by.length_squared()
			if gap >= 4.0 * BALL * BALL or gap < 1e-9 or at[i].x < -5.0 or at[j].x < -5.0:
				continue
			gap = sqrt(gap)
			var normal := by / gap
			var push := normal * (BALL * 2.0 - gap) * 0.5
			at[i] -= push
			at[j] += push
			var closing := (velocity[i] - velocity[j]).dot(normal)
			if closing > 0.0:
				var kick := normal * closing * (1.0 + LIVELY) * 0.5
				velocity[i] -= kick
				velocity[j] += kick
				_knock = maxf(_knock, closing)
				if i == 0 and j == 1:
					_touched = true
	return moving


## What a shot would do from here: {potted, lost, banks}. Changes nothing.
func foresee(shot: Vector2) -> Dictionary:
	var before := [at.duplicate(), velocity.duplicate(), _dropped.duplicate(), _touched, _banks]
	velocity[0] = shot * FAST
	_begin_shot()
	var steps := 0
	while steps < 1200 and _roll():
		steps += 1
		if 0 in _dropped:
			break
	var result := {"potted": 1 in _dropped, "lost": 0 in _dropped, "banks": _banks}
	at = before[0]
	velocity = before[1]
	_dropped = before[2]
	_touched = before[3]
	_banks = before[4]
	_knock = 0.0
	_thud = 0.0
	return result


func advance(delta: float) -> void:
	_shown += delta
	if over or not rolling:
		return
	_spare += delta
	var moving := true
	while _spare >= DT * 0.999 and moving:
		_spare -= DT
		var before := _dropped.size()
		moving = _roll()
		if _dropped.size() > before:
			_drop(_dropped[-1])
	if _knock > 0.4:
		hud.play("tap", 1.0 + _knock / FAST)
		hud.buzz(8)
	if _thud > 0.6:
		hud.play("tick", 0.6 + _thud / FAST * 0.6)
	_knock = 0.0
	_thud = 0.0
	if not moving:
		_settle()


static func worth(banks: int) -> int:
	return 1 + 2 * mini(banks, PAID_CUSHIONS)


func _drop(ball: int) -> void:
	if ball == 1:
		var points := worth(_banks)
		pots += 1
		score += points
		hud.score(score)
		hud.play("great" if _banks > 0 else "good", 1.0 + mini(_banks, 3) * 0.12)
		hud.buzz(25)
		if _banks > 0:
			hud.show_hint("%d CUSHION%s  +%d" % [_banks, "" if _banks == 1 else "S", points], 2.5)
			hud.shake(5)
		else:
			hud.show_hint("+1    Use a cushion for +3", 2.5)
		_burst(Ui.ACCENT, 12 + mini(_banks, 3) * 10)
	elif ball == 0:
		hud.play("bad", 1.2)
		_burst(Color.WHITE, 10)
	else:
		hud.play("good", 0.8)
		_burst(Color.WHITE, 6)


func _burst(color: Color, count: int) -> void:
	hud.burst(to_screen(_last_pocket), color, count)


## Everything is still: count the shot and set up the next one.
func _settle() -> void:
	rolling = false
	_spare = 0.0
	var potted := 1 in _dropped
	var lost := 0 in _dropped
	misses = 0 if potted else misses + 1
	for i in range(at.size() - 1, 1, -1):
		if not in_play(i):
			at.remove_at(i)
			velocity.remove_at(i)
	if lost:
		if _saved or misses >= MISSES:
			_end()
			return
		# Once per run the white ball comes back.
		_saved = true
		at[0] = _free_spot(Vector2(4, 9.5))
		hud.show_hint("White fell in!  Only once is free", 3.0)
	elif misses >= MISSES:
		_end()
		return
	elif not potted:
		hud.play("tick", 0.6)
		hud.show_hint("Missed.  %d left" % (MISSES - misses), 2.5)
	if potted:
		if pots % 3 == 0 and at.size() - 2 < MOST_GREY:
			_add_grey()
		place_orange()
	elif plain_shots().is_empty():
		place_orange()


func _end() -> void:
	over = true
	hud.shake(8)
	hud.finish(score)


func _free(spot: Vector2, room: float) -> bool:
	for i in at.size():
		if at[i].distance_to(spot) < room:
			return false
	return true


func _free_spot(from: Vector2) -> Vector2:
	var spot := from
	while not _free(spot, BALL * 2.2):
		spot = Vector2(rng.randf_range(1, SIZE.x - 1), rng.randf_range(7, SIZE.y - 1))
	return spot


func _add_grey() -> void:
	for go in 60:
		var spot := Vector2(rng.randf_range(1.2, SIZE.x - 1.2), rng.randf_range(1.2, SIZE.y - 1.2))
		var clear := _free(spot, 1.1)
		for pocket in POCKETS:
			clear = clear and spot.distance_to(pocket) > 2.0
		if clear:
			at.append(spot)
			velocity.append(Vector2.ZERO)
			return


## Puts the orange ball where a plain shot is known to sink it. The first few
## are close to a pocket and nearly straight.
func place_orange() -> void:
	velocity[1] = Vector2.ZERO
	_shown = 0.0
	var early := maxf(0.0, 1.0 - pots / 8.0)
	for go in 160:
		at[1] = Vector2(-9, -9)
		var spot := Vector2(rng.randf_range(0.8, SIZE.x - 0.8), rng.randf_range(0.8, SIZE.y - 0.8))
		if not _free(spot, 1.7 - go * 0.005):
			continue
		var near := 1e9
		for pocket in POCKETS:
			near = minf(near, spot.distance_to(pocket))
		if go < 100 and near > lerpf(6.0, 2.4, early):
			continue
		at[1] = spot
		if not plain_shots(lerpf(0.55, 0.93, early) if go < 100 else 0.5).is_empty():
			return
	# A crowded table: take a grey ball away and look again.
	if at.size() > 2:
		at.remove_at(at.size() - 1)
		velocity.remove_at(velocity.size() - 1)
		place_orange()
	else:
		at[1] = _free_spot(Vector2(4, 4))


## Shots that sink the orange ball directly. `straight` is the least cosine of
## the angle between the shot and the way the orange ball must go.
func plain_shots(straight := 0.4) -> Array[Vector2]:
	var found: Array[Vector2] = []
	for p in 6:
		var home := POCKETS[p]
		var way := (home - at[1]).normalized()
		if (p == 2 or p == 3) and absf(way.x) < 0.6:
			continue
		var touch := at[1] - way * BALL * 2.0
		var aim := touch - at[0]
		if aim.normalized().dot(way) < straight or not _lane(at[0], touch) or not _lane(at[1], home):
			continue
		if not Rect2(Vector2.ZERO, SIZE).grow(-BALL).has_point(touch):
			continue
		for power in [0.5, 0.72]:
			var shot: Vector2 = aim.normalized() * power
			var end := foresee(shot)
			if end.potted and not end.lost:
				found.append(shot)
				break
	return found


## No grey ball in the way.
func _lane(from: Vector2, to: Vector2) -> bool:
	for i in range(2, at.size()):
		if Geometry2D.get_closest_point_to_segment(at[i], from, to).distance_to(at[i]) < BALL * 2.0:
			return false
	return true


func _process(delta: float) -> void:
	_aim.enabled = can_strike()
	advance(minf(delta, 0.033))
	refresh()


## Only draws again when something moved.
func refresh() -> void:
	var now := [_aim.pull, rolling, score, misses, over, hud.area()]
	if rolling or _shown < 0.5 or now != _seen:
		_seen = now
		queue_redraw()


## The table, leaving room round it for the pockets and the chances left.
func board_rect() -> Rect2:
	var room := hud.area().grow_individual(-20, -30, -20, -92)
	var unit := minf(room.size.x / SIZE.x, room.size.y / SIZE.y)
	return Rect2(room.position + (room.size - SIZE * unit) / 2.0, SIZE * unit)


func to_screen(point: Vector2) -> Vector2:
	var board := board_rect()
	return board.position + point * board.size.x / SIZE.x


func _draw() -> void:
	var board := board_rect()
	var unit := board.size.x / SIZE.x
	draw_rect(board.grow(6), Color.WHITE, false, 12.0)
	for pocket in POCKETS:
		draw_circle(to_screen(pocket), unit * (0.6 * mouth() + 0.1), Color.WHITE, true, -1.0, true)
		draw_circle(to_screen(pocket), unit * 0.6 * mouth(), Color.BLACK, true, -1.0, true)
	if _aim.pull.length() >= _aim.LEAST and can_strike():
		_draw_aim(unit)
	for i in range(2, at.size()):
		if in_play(i):
			draw_circle(to_screen(at[i]), BALL * unit, Color(0.45, 0.45, 0.45), true, -1.0, true)
			draw_circle(to_screen(at[i]), BALL * unit * 0.5, Color.BLACK, false, 4.0, true)
	if in_play(1):
		var big := 1.0 + maxf(0.0, 0.3 - _shown) * 2.5
		draw_circle(to_screen(at[1]), BALL * unit * big + 5.0, Color.BLACK)
		draw_circle(to_screen(at[1]), BALL * unit * big, Ui.ACCENT, true, -1.0, true)
		draw_circle(to_screen(at[1]), BALL * unit * 0.4, Color.BLACK, true, -1.0, true)
	if in_play(0):
		draw_circle(to_screen(at[0]), BALL * unit, Color.WHITE, true, -1.0, true)
		if can_strike():
			draw_circle(to_screen(at[0]), BALL * unit + 9.0, Color.WHITE, false, 3.0, true)
	for i in MISSES:
		var mark := Vector2(board.get_center().x + (i - 1) * 46.0, board.end.y + 58.0)
		if i < MISSES - misses:
			draw_circle(mark, 10.0, Color.WHITE, true, -1.0, true)
		else:
			draw_line(mark - Vector2(9, 9), mark + Vector2(9, 9), Ui.DIM, 5.0)
			draw_line(mark + Vector2(9, -9), mark + Vector2(-9, 9), Ui.DIM, 5.0)


## First ball or cushion met: [distance, ball or -1].
func _meet(from: Vector2, way: Vector2) -> Array:
	var best := 1e9
	var ball := -1
	if absf(way.x) > 1e-6:
		best = minf(best, ((SIZE.x - BALL if way.x > 0.0 else BALL) - from.x) / way.x)
	if absf(way.y) > 1e-6:
		best = minf(best, ((SIZE.y - BALL if way.y > 0.0 else BALL) - from.y) / way.y)
	for i in range(1, at.size()):
		var by := at[i] - from
		var along := by.dot(way)
		var side := by.length_squared() - along * along
		if along > 0.0 and side < 4.0 * BALL * BALL:
			var far := along - sqrt(4.0 * BALL * BALL - side)
			if far < best:
				best = maxf(far, 0.0)
				ball = i
	return [best, ball]


## The white ball's way through one cushion, and where a ball it meets would go.
func _draw_aim(unit: float) -> void:
	var from := at[0]
	var way := _aim.pull.normalized()
	# The cue, drawn back as far as the shot is strong.
	var back := from - way * (0.5 + _aim.pull.length() * 1.1)
	draw_line(to_screen(back), to_screen(back - way * 2.6), Color(0.75, 0.75, 0.75), 9.0, true)
	for leg in 2:
		var met := _meet(from, way)
		var far: float = met[0]
		var shown := far if leg == 0 else minf(far, 4.0)
		var dot := 0.55
		while dot < shown:
			draw_circle(to_screen(from + way * dot), 4.5, Color.WHITE)
			dot += 0.36
		from += way * far
		if shown < far:
			return
		draw_circle(to_screen(from), BALL * unit, Color.WHITE, false, 3.0, true)
		if met[1] >= 0:
			var gone := (at[met[1]] - from).normalized()
			var reach := lerpf(2.6, 1.3, clampf(pots / 12.0, 0.0, 1.0))
			var tint := Ui.ACCENT if met[1] == 1 else Color(0.6, 0.6, 0.6)
			draw_line(to_screen(at[met[1]] + gone * BALL), to_screen(at[met[1]] + gone * reach), Color.BLACK, 17.0)
			draw_line(to_screen(at[met[1]] + gone * BALL), to_screen(at[met[1]] + gone * reach), tint, 6.0, true)
			var rest := way - gone * way.dot(gone)
			if rest.length() > 0.1:
				draw_line(to_screen(from), to_screen(from + rest * 1.2), Ui.DIM, 5.0, true)
			return
		var pocket := false
		for hole in POCKETS:
			pocket = pocket or from.distance_to(hole) < 0.6
		if pocket:
			return
		way = way.bounce(Vector2.RIGHT if from.x <= BALL + 0.001 or from.x >= SIZE.x - BALL - 0.001 else Vector2.DOWN)
