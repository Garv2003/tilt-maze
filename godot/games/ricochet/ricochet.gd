extends Node2D
## Ricochet: one shot has to break every target. The dotted line only shows the
## first bounce; the rest is up to you. Targets are laid along a real shot, so
## every board can be cleared.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Save := preload("res://shared/save.gd")

const SIZE := Vector2(9, 12)
const BALL := 0.2
const TARGET := 0.42
const REACH := BALL + TARGET + 0.05  # targets are a little larger than drawn
const SPEED := 15.0
const NOTCH := PI / 360.0  # half a degree, the step used to judge a board
const START := Vector2(4.5, 11.0)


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
		var rate := lerpf(0.1, 1.6, clampf((_held - 0.2) / 0.9, 0.0, 1.0))
		var length := clampf(_keys.length() + power * delta * 0.8, 0.15, 1.0)
		_keys = _keys.normalized().rotated(turn * delta * rate) * length
		pull = _keys


var level := 1
var shots := 0
## Bounces the ball has before it bursts.
var bounces := 2
## Each is {at, sweep}. A target with a sweep starts to swing when you shoot.
var targets: Array[Dictionary] = []
## Each is {at, half, turned}; turned blocks stand on a corner.
var blocks: Array[Dictionary] = []
## Direction of the shot the board was built from.
var answer := 0.0
var flying := false
var won := false

var hud := Hud.new()

var _aim := FineAim.new()
var _box := StyleBoxFlat.new()
var _at := PackedVector2Array()  # block centres, in the block's own axes
var _half := PackedVector2Array()
var _turned := PackedByteArray()
var _path := {}
var _work := 0  # flights worked out, watched by the test
var _gone := 0.0  # distance flown
var _next_hit := 0
var _next_turn := 0
var _old := PackedVector2Array()  # the last shot, kept as a guide
var _broken: Array[bool] = []
var _seen := []


func _ready() -> void:
	hud.setup(self, "ricochet", "RICOCHET", "PULL BACK, LET GO, HIT EVERY RING")
	hud.next.connect(func() -> void: deal(level + 1))
	_aim.released.connect(func(shot: Vector2) -> void: shoot(shot.angle()))
	add_child(_aim)
	_box.bg_color = Color.WHITE
	deal(Save.best("ricochet") + 1)


func restart() -> void:
	deal(level)


## The level number is the seed, so everyone gets the same boards.
func deal(number: int) -> void:
	level = number
	shots = 0
	_old = PackedVector2Array()
	_build()
	_reset()
	hud.title.text = "BOARD %d" % level
	hud.message.text = "Shot 1"


func _reset() -> void:
	flying = false
	won = false
	_broken.resize(targets.size())
	_broken.fill(false)
	_aim.enabled = true
	_seen.clear()


func _build() -> void:
	blocks.clear()
	targets.clear()
	if level == 1:
		targets.append(_target(Vector2(4.5, 4.0)))
		bounces = 2
		answer = -PI / 2.0
		_make_edges()
		return
	if level == 2:
		blocks.append(_block(Vector2(4.5, 6.5), Vector2(2.0, 0.35), false))
		_make_edges()
		bounces = 2
		for step in range(181, 359):
			targets.assign([_target(Vector2(4.5, 3.0))])
			answer = step * NOTCH - PI
			if _solid():
				return
	var rng := RandomNumberGenerator.new()
	rng.seed = level * 7919
	var need := clampi(1 + level / 6, 1, 4)
	var count := clampi(2 + level / 7, 2, 5)
	while true:
		blocks.clear()
		for i in clampi(1 + level / 4, 1, 7):
			_try_block(rng)
		_make_edges()
		for go in 12:
			answer = -PI + rng.randi_range(20, 340) * NOTCH
			bounces = need
			targets.clear()
			if _lay_targets(rng, count, need) and _solid():
				bounces = need + 1
				# The spare bounce must not matter to the answer.
				return


func _target(at: Vector2, sweep := Vector2.ZERO) -> Dictionary:
	return {"at": at, "sweep": sweep}


func _block(at: Vector2, half: Vector2, turned: bool) -> Dictionary:
	return {"at": at, "half": half, "turned": turned}


func _try_block(rng: RandomNumberGenerator) -> void:
	for go in 8:
		var turned := level >= 6 and rng.randf() < 0.35
		var half := Vector2(rng.randf_range(0.5, 1.3), 0.3)
		if turned:
			half = Vector2.ONE * rng.randf_range(0.45, 0.65)
		elif rng.randf() < 0.45:
			half = Vector2(half.y, half.x)
		var room := half * (sqrt(2.0) if turned else 1.0)
		var at := Vector2(
			rng.randf_range(room.x + 0.8, SIZE.x - room.x - 0.8),
			rng.randf_range(room.y + 0.8, SIZE.y - room.y - 2.4))
		var mine := Rect2(at - room, room * 2.0)
		var fits := true
		for other in blocks:
			var its: Vector2 = other.half * (sqrt(2.0) if other.turned else 1.0)
			fits = fits and not mine.grow(0.9).intersects(Rect2(other.at - its, its * 2.0))
		if fits:
			blocks.append(_block(at, half, turned))
			return


## Puts targets along the answer, the last one after its last bounce.
func _lay_targets(rng: RandomNumberGenerator, count: int, need: int) -> bool:
	var path := trace(answer)
	var ends: PackedFloat32Array = path.turns
	if ends.size() < need + 1:
		return false
	for i in count:
		var leg := need if i == 0 else rng.randi_range(0, need)
		var from := 0.0 if leg == 0 else ends[leg - 1]
		var placed := false
		for go in 6:
			var along := rng.randf_range(from + 0.4, maxf(from + 0.5, ends[leg] - 0.4))
			var at := _point(path.points, path.turns, along)
			var clear := at.distance_to(START) > 2.2 and at.y < 10.0 and Rect2(Vector2.ZERO, SIZE).grow(-0.6).has_point(at)
			for block in blocks:
				clear = clear and _gap(block, at) > TARGET + 0.12
			for other in targets:
				clear = clear and at.distance_to(other.at) > 1.5
			if clear:
				targets.append(_target(at))
				placed = true
				break
		if not placed:
			return false
	if level >= 10 and level % 2 == 0:
		return _add_mover(rng)
	return true


## Turns the last target into one that swings through the answer's path.
func _add_mover(rng: RandomNumberGenerator) -> bool:
	for go in 6:
		var target := targets[0]
		var sweep := (Vector2.RIGHT if rng.randf() < 0.6 else Vector2.DOWN) * rng.randf_range(1.0, 1.7)
		var clear := true
		for part in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			var at: Vector2 = target.at + sweep * part
			clear = clear and Rect2(Vector2.ZERO, SIZE).grow(-0.55).has_point(at)
			for block in blocks:
				clear = clear and _gap(block, at) > TARGET + 0.1
			for i in range(1, targets.size()):
				clear = clear and at.distance_to(targets[i].at) > 1.0
		if clear:
			target.sweep = sweep
			if _solid():
				return true
			target.sweep = Vector2.ZERO
	return false


## Distance from a block to a point.
func _gap(block: Dictionary, at: Vector2) -> float:
	var by: Vector2 = at - block.at
	if block.turned:
		by = by.rotated(PI / 4.0)
	return (by.abs() - block.half).max(Vector2.ZERO).length()


## Notches of error the answer allows. Early boards forgive a young hand.
func slack() -> int:
	return 4 if level <= 5 else 2 if level <= 14 else 1


## The answer still works when aimed a little to either side.
func _solid() -> bool:
	for off in range(-slack(), slack() + 1):
		if not trace(answer + off * NOTCH).won:
			return false
	return true


## Copies the blocks into flat arrays, grown by the ball, for quick tracing.
func _make_edges() -> void:
	_at.clear()
	_half.clear()
	_turned.clear()
	for block in blocks:
		_turned.append(1 if block.turned else 0)
		_at.append(block.at.rotated(-PI / 4.0) if block.turned else block.at)
		_half.append(block.half + Vector2.ONE * BALL)


## Where a ray from outside enters block `i`: distance, or 1e9.
func _enter(i: int, from: Vector2, way: Vector2) -> float:
	var by := from - _at[i]
	var half := _half[i]
	var low := -1e9
	var high := 1e9
	if absf(way.x) > 1e-6:
		var mid := -by.x / way.x
		var wide := half.x / absf(way.x)
		low = mid - wide
		high = mid + wide
	elif absf(by.x) >= half.x:
		return 1e9
	if absf(way.y) > 1e-6:
		var mid := -by.y / way.y
		var wide := half.y / absf(way.y)
		low = maxf(low, mid - wide)
		high = minf(high, mid + wide)
	elif absf(by.y) >= half.y:
		return 1e9
	return low if low < high and low > 1e-3 else 1e9


func target_at(target: Dictionary, gone: float) -> Vector2:
	return target.at + target.sweep * sin(gone / SPEED * 2.4)


## The whole flight: {points, turns (distance at each bounce), hits [[distance,
## target]], won}. The ball in play follows exactly this.
func trace(angle: float) -> Dictionary:
	_work += 1
	var at := START
	var way := Vector2.from_angle(angle)
	var points := PackedVector2Array([at])
	var turns := PackedFloat32Array()
	var hits: Array[Array] = []
	var done: Array[bool] = []
	done.resize(targets.size())
	var gone := 0.0
	for leg in bounces + 1:
		var wall_x := ((SIZE.x - BALL if way.x > 0.0 else BALL) - at.x) / way.x if absf(way.x) > 1e-6 else 1e9
		var wall_y := ((SIZE.y - BALL if way.y > 0.0 else BALL) - at.y) / way.y if absf(way.y) > 1e-6 else 1e9
		var best := minf(wall_x, wall_y)
		var out := way * Vector2(-1, 1) if wall_x < wall_y else way * Vector2(1, -1)
		var turned_at := at.rotated(-PI / 4.0)
		var turned_way := way.rotated(-PI / 4.0)
		for i in _at.size():
			var skew := _turned[i] == 1
			var from := turned_at if skew else at
			var along := turned_way if skew else way
			var far := _enter(i, from, along)
			if far >= best:
				continue
			best = far
			var hit := ((from + along * far - _at[i]) / _half[i]).abs()
			out = along * (Vector2(-1, 1) if hit.x > hit.y else Vector2(1, -1))
			if skew:
				out = out.rotated(PI / 4.0)
		for i in targets.size():
			if done[i]:
				continue
			var hit := _meet(targets[i], at, way, best, gone)
			if hit >= 0.0:
				done[i] = true
				hits.append([gone + hit, i])
		at += way * best
		gone += best
		points.append(at)
		turns.append(gone)
		way = out
	hits.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return {"points": points, "turns": turns, "hits": hits, "won": false not in done}


## How far along this leg the ball touches the target, or -1.
func _meet(target: Dictionary, from: Vector2, way: Vector2, length: float, gone: float) -> float:
	if target.sweep == Vector2.ZERO:
		var by: Vector2 = target.at - from
		var along := by.dot(way)
		var side := by.length_squared() - along * along
		if side > REACH * REACH:
			return -1.0
		var half := sqrt(REACH * REACH - side)
		return maxf(0.0, along - half) if along + half >= 0.0 and along - half <= length else -1.0
	var far := 0.0
	while far <= length:
		var gap := (from + way * far).distance_to(target_at(target, gone + far))
		if gap <= REACH:
			return far
		far += maxf(0.05, (gap - REACH) * 0.75)
	return -1.0


func _point(points: PackedVector2Array, turns: PackedFloat32Array, gone: float) -> Vector2:
	var from := 0.0
	for i in turns.size():
		if gone <= turns[i]:
			return points[i].lerp(points[i + 1], (gone - from) / maxf(turns[i] - from, 0.001))
		from = turns[i]
	return points[-1]


## Shooting again before the ball is done simply starts over.
func shoot(angle: float) -> void:
	if won:
		return
	if flying:
		_miss()
	_path = trace(angle)
	_gone = 0.0
	_next_hit = 0
	_next_turn = 0
	flying = true
	shots += 1
	hud.message.text = "Shot %d" % shots
	hud.play("whoosh", 1.3)
	hud.buzz()


func stars() -> int:
	return 3 if shots <= 1 else 2 if shots <= 4 else 1


func advance(delta: float) -> void:
	if not flying:
		return
	_gone += SPEED * delta
	while _next_hit < _path.hits.size() and _path.hits[_next_hit][0] <= _gone:
		var hit: Array = _path.hits[_next_hit]
		_next_hit += 1
		_broken[hit[1]] = true
		var last := false not in _broken
		hud.burst(to_screen(target_at(targets[hit[1]], hit[0])), Ui.ACCENT, 26 if last else 14)
		hud.play("great" if last else "good", 1.0 + _next_hit * 0.14)
		hud.buzz(20)
		if last:
			_win()
			return
	while _next_turn < _path.turns.size() and _path.turns[_next_turn] <= _gone:
		_next_turn += 1
		hud.play("tick", 0.8 + _next_turn * 0.1)
	if _next_turn >= _path.turns.size():
		hud.burst(to_screen(_path.points[-1]), Color.WHITE, 8)
		hud.play("hit", 0.8)
		_miss()


## Bounces shown while aiming. Every fifth miss adds one, so nobody stays stuck.
func sight() -> int:
	return mini(1 + shots / 5, bounces)


func _miss() -> void:
	var left := _broken.count(false)
	_old = _path.points
	_reset()
	hud.message.text = "Shot %d" % (shots + 1)
	if shots % 5 == 0 and sight() <= bounces and shots / 5 < bounces:
		hud.show_hint("YOU NOW SEE %d BOUNCES" % sight(), 4.0)
		hud.play("good")
	else:
		hud.show_hint("%d left.  Grey shows your last shot" % left, 3.0)


func _win() -> void:
	won = true
	flying = false
	_aim.enabled = false
	hud.shake(5)
	var many := stars()
	hud.cleared(level, "FIRST SHOT" if shots == 1 else "CLEARED",
		"%d STAR%s   %d SHOT%s" % [many, "" if many == 1 else "S", shots, "" if shots == 1 else "S"])


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


## Only draws again when something moved.
func refresh() -> void:
	var now := [_aim.pull, flying, won, level, hud.area()]
	if flying or now != _seen:
		_seen = now
		queue_redraw()


func to_screen(at: Vector2) -> Vector2:
	var board := hud.fit(SIZE)
	return board.position + at * board.size.x / SIZE.x


func _draw() -> void:
	var board := hud.fit(SIZE)
	var unit := board.size.x / SIZE.x
	draw_rect(board.grow(4), Color.WHITE, false, 8.0)

	if _old.size() > 1 and not flying and not won:
		var line := PackedVector2Array()
		for point in _old:
			line.append(to_screen(point))
		draw_polyline(line, Ui.DIM, 4.0, true)
	for block in blocks:
		var half: Vector2 = block.half * unit
		draw_set_transform(to_screen(block.at), PI / 4.0 if block.turned else 0.0)
		_box.set_corner_radius_all(6)
		draw_style_box(_box, Rect2(-half, half * 2.0))
	draw_set_transform(Vector2.ZERO)
	for i in targets.size():
		if _broken[i]:
			continue
		var target := targets[i]
		if target.sweep != Vector2.ZERO:
			var end: Vector2 = target.sweep
			draw_line(to_screen(target.at - end), to_screen(target.at + end), Ui.DIM, 4.0)
			for side in [-1.0, 1.0]:
				draw_circle(to_screen(target.at + end * side), 7.0, Ui.DIM)
		var at := to_screen(target_at(target, _gone if flying else 0.0))
		draw_circle(at, TARGET * unit + 6.0, Color.BLACK)
		draw_circle(at, TARGET * unit - 5.0, Ui.ACCENT, false, 10.0, true)
		draw_circle(at, 6.0, Ui.ACCENT)

	if flying or won:
		var line := PackedVector2Array([to_screen(START)])
		for i in _next_turn:
			line.append(to_screen(_path.points[i + 1]))
		var ball := to_screen(_point(_path.points, _path.turns, _gone))
		line.append(ball)
		draw_polyline(line, Color(0.6, 0.6, 0.6), 5.0, true)
		draw_circle(ball, BALL * unit, Color.WHITE, true, -1.0, true)
	else:
		if _aim.pull.length() >= _aim.LEAST:
			_draw_aim(_aim.pull.angle(), unit)
		draw_circle(to_screen(START), BALL * unit, Color.WHITE, true, -1.0, true)
		draw_circle(to_screen(START), BALL * unit + 10.0, Color.WHITE, false, 3.0, true)
	_draw_bounces(board)


func _draw_aim(angle: float, unit: float) -> void:
	var path := trace(angle)
	var seen := sight()
	var first: float = path.turns[seen - 1]
	var far := 0.55
	while far < first + 1.3:
		var late := far > first
		draw_circle(to_screen(_point(path.points, path.turns, far)), 4.0 if late else 5.5, Color.WHITE)
		far += 0.36
	for i in seen:
		draw_circle(to_screen(path.points[i + 1]), BALL * unit, Color.WHITE, false, 3.0, true)


## One bar under the board for every bounce the ball has left.
func _draw_bounces(board: Rect2) -> void:
	var left := bounces - (_next_turn if flying or won else 0)
	for i in bounces:
		var at := Vector2(board.get_center().x + (i - (bounces - 1) / 2.0) * 44.0, board.end.y + 26.0)
		draw_rect(Rect2(at - Vector2(16, 4), Vector2(32, 8)), Color.WHITE if i < left else Ui.DIM)
