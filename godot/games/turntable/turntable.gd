extends Node3D
## Turntable: a sculpture of cubes floats before a wall with a hole in it. Turn
## it by quarter turns until its outline would fit, then tap to send it at the
## wall. You see it from the side, so the outline has to be worked out in your
## head. Using the fewest turns pays double.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const GridInput := preload("res://shared/grid_input.gd")

const WAYS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
const MOST := 9  # cubes in the largest sculpture
const CLOCK := 30.0
const FULL := 35.0
const FINE := 4.0  # seconds a wrong answer costs
const TRIES := 2  # wrong answers before an easier sculpture comes
const ROW := 5  # width of an outline when packed into bits
const WALL_AT := -5.6
const WALL := Vector2(6.6, 5.6)
const DROP := 0.95  # the sculpture waits this much lower, clear of the hole
const FLY := 0.4
const PASS := 0.35
const STUCK := 1.0
const RISE := 0.25

enum { READY, FLYING, PASSING, STOPPED }

## The 24 ways a sculpture can stand, and where each turn leads from each.
static var _stands: Array[Basis] = []
static var _links: Array = []

var rng := RandomNumberGenerator.new()
var score := 0
var level := 1
var solved := 0
var streak := 0
var clock := CLOCK
var over := false
var phase := READY
var cubes: Array[Vector3i] = []
var hole := 0
var fewest := 1
var turns := 0
var misses := 0
var stand := 0  # index of how the sculpture is turned now

var hud := Hud.new()

var _outlines: Array[int] = []  # one per stand
var _time := 0.0
var _seen := Quaternion.IDENTITY  # the turn as drawn
var _gain := 0
var _pop := 1.0
var _slide := Vector2.ZERO
var _drawn: Array = []
var _input := GridInput.new()
var _camera := Camera3D.new()
var _stage := Node3D.new()
var _sculpture := Node3D.new()
var _wall: Array[MeshInstance3D] = []
var _over := Node2D.new()


func _ready() -> void:
	Ui.light_scene(self)
	# The stage is turned so that the light falls on the wall and the tops.
	_stage.rotation_degrees.y = 90
	add_child(_stage)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.rotation_degrees = Vector3(-27, 90 - 30, 0)
	add_child(_camera)
	var paint := Ui.lit(Ui.ACCENT)
	var shell := Ui.paint(Color.BLACK)
	shell.cull_mode = BaseMaterial3D.CULL_FRONT
	for i in MOST:
		var cube := Ui.block(Vector3.ONE * 0.92, paint)
		cube.add_child(Ui.block(Vector3.ONE * 1.1, shell))
		_sculpture.add_child(cube)
	_stage.add_child(_sculpture)
	var white := Ui.lit(Color.WHITE)
	for i in 4 + 16:
		var part := Ui.block(Vector3.ONE, white)
		_wall.append(part)
		_stage.add_child(part)
	# A track on the floor shows which way the sculpture will fly.
	var grey := Ui.paint(Color(0.42, 0.42, 0.42))
	for i in 3:
		for side in [-1.0, 1.0]:
			var arm := Ui.block(Vector3(0.16, 0.04, 1.1), grey)
			arm.position = Vector3(side * 0.36, -3.3, -0.9 - i * 1.3)
			arm.rotation_degrees.y = side * 45.0
			_stage.add_child(arm)
	_over.draw.connect(_draw_over)
	add_child(_over)
	hud.setup(self, "turntable", "TURNTABLE", "Swipe to turn. Tap to send it")
	_input.arrows_swipe = true
	_input.swiped.connect(turn)
	_input.tapped.connect(func(_cell: Vector2i) -> void: lock())
	add_child(_input)
	restart()


func restart() -> void:
	score = 0
	level = 1
	solved = 0
	streak = 0
	clock = CLOCK
	over = false
	_pop = 1.0
	hud.score(0)
	hud.show_hint("Swipe to turn. Tap to send it", 10.0)
	_deal()


static func stands() -> Array[Basis]:
	if _stands.is_empty():
		_stands.append(Basis.IDENTITY)
		var next := 0
		while next < _stands.size():
			var links: Array[int] = []
			for way: Vector2i in WAYS:
				var to := (_quarter(way) * _stands[next]).orthonormalized()
				var found := -1
				for i in _stands.size():
					if _stands[i].is_equal_approx(to):
						found = i
				if found == -1:
					found = _stands.size()
					_stands.append(to)
				links.append(found)
			_links.append(links)
			next += 1
	return _stands


## The near side follows the finger.
static func _quarter(way: Vector2i) -> Basis:
	return Basis(Vector3.UP, way.x * PI / 2) * Basis(Vector3.RIGHT, way.y * PI / 2)


static func turned(from: int, way: Vector2i) -> int:
	stands()
	return _links[from][WAYS.find(way)]


## The outline seen from the front as bits, pushed into the lower left corner.
static func outline(shape: Array[Vector3i], how: int) -> int:
	var spots: Array[Vector2i] = []
	var low := Vector2i(99, 99)
	for cube in shape:
		var at := stands()[how] * Vector3(cube)
		var flat := Vector2i(roundi(at.x), roundi(at.y))
		spots.append(flat)
		low = low.min(flat)
	var bits := 0
	for flat in spots:
		bits |= 1 << ((flat.y - low.y) * ROW + flat.x - low.x)
	return bits


static func extent(bits: int) -> Vector2i:
	var far := Vector2i.ZERO
	for i in ROW * ROW:
		if bits & (1 << i):
			far = far.max(Vector2i(i % ROW + 1, i / ROW + 1))
	return far


## Slides an outline over the hole. Returns the best offset, and in z how many
## of its squares hit the wall there: 0 means it goes through.
static func best_fit(mine: int, gap: int) -> Vector3i:
	var room := extent(gap)
	var need := extent(mine)
	var best := Vector3i(0, 0, 99)
	if mine == gap:
		return Vector3i.ZERO
	for y in range(mini(0, room.y - need.y), maxi(0, room.y - need.y) + 1):
		for x in range(mini(0, room.x - need.x), maxi(0, room.x - need.x) + 1):
			var hits := 0
			for i in ROW * ROW:
				if mine & (1 << i):
					var at := Vector2i(i % ROW + x, i / ROW + y)
					if not Rect2i(Vector2i.ZERO, room).has_point(at) or not gap & (1 << (at.y * ROW + at.x)):
						hits += 1
			if hits < best.z:
				best = Vector3i(x, y, hits)
	return best


static func size_at(number: int) -> int:
	return mini(4 + (number - 1) / 3, MOST)


## Fewest turns from each stand's point of view: breadth first from `from`.
static func distances(from: int) -> Array[int]:
	var count := stands().size()
	var far: Array[int] = []
	far.resize(count)
	far.fill(-1)
	far[from] = 0
	var queue: Array[int] = [from]
	while not queue.is_empty():
		var at: int = queue.pop_front()
		for to: int in _links[at]:
			if far[to] == -1:
				far[to] = far[at] + 1
				queue.append(to)
	return far


func fits(how: int) -> bool:
	return best_fit(_outlines[how], hole).z == 0


## Sculptures that fit too many ways, or already fit, are thrown away.
func _deal() -> void:
	var want := 1 if level <= 3 else rng.randi_range(1, 2) if level <= 9 else rng.randi_range(2, 3)
	for go in 30:
		cubes = _build(size_at(level))
		stand = rng.randi_range(0, 23)
		_outlines.clear()
		for how in 24:
			_outlines.append(outline(cubes, how))
		var far := distances(stand)
		hole = _outlines[rng.randi_range(0, 23)]
		var ways := 0
		var nearest := 99
		var known := {}  # many stands share an outline
		for how in 24:
			var mine := _outlines[how]
			if not known.has(mine):
				known[mine] = fits(how)
			if known[mine]:
				ways += 1
				nearest = mini(nearest, far[how])
		fewest = nearest
		if ways <= 8 and nearest == want:
			break
		if go > 18 and ways <= 8 and nearest > 0:
			break
	turns = 0
	misses = 0
	phase = READY
	_time = 0.0
	_seen = stands()[stand].get_rotation_quaternion()
	_slide = Vector2.ZERO
	_place()


func _build(count: int) -> Array[Vector3i]:
	var made: Array[Vector3i] = [Vector3i.ZERO]
	var low := Vector3i.ZERO
	var high := Vector3i.ZERO
	var most := 3 if count < 8 else 4
	var around: Array[Vector3i] = [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.UP, Vector3i.DOWN, Vector3i.FORWARD, Vector3i.BACK]
	while made.size() < count:
		var to := made[rng.randi_range(0, made.size() - 1)] + around[rng.randi_range(0, 5)]
		var least := low.min(to)
		var far := high.max(to)
		var span := far - least + Vector3i.ONE
		if to in made or maxi(span.x, maxi(span.y, span.z)) > most:
			continue
		made.append(to)
		low = least
		high = far
	return made


func turn(way: Vector2i) -> void:
	if over or phase != READY:
		return
	stand = turned(stand, way)
	turns += 1
	hud.play("tap", 0.9 + 0.1 * turns)
	hud.buzz(8)


func lock() -> void:
	if over or phase != READY or _time < 0.2:
		return
	phase = FLYING
	_time = 0.0
	hud.play("whoosh")
	var fit := best_fit(_outlines[stand], hole)
	var room := Vector2(extent(hole))
	var need := Vector2(extent(_outlines[stand]))
	_slide = Vector2(fit.x, fit.y) + (need - room) / 2.0


## Seconds a right answer gives back.
func reward() -> float:
	return maxf(3.0, 7.5 - solved * 0.25)


func advance(delta: float) -> void:
	_pop += delta
	if over:
		return
	_time += delta
	var target := stands()[stand].get_rotation_quaternion()
	_seen = target if _seen.angle_to(target) < 0.004 else _seen.slerp(target, 1.0 - exp(-delta * 22.0)).normalized()
	match phase:
		READY:
			# The clock waits for the first right answer.
			if solved > 0:
				var before := clock
				clock -= delta
				if clock <= 5.0 and ceili(before) != ceili(clock):
					hud.play("tick", 1.4)
				if clock <= 0.0:
					clock = 0.0
					over = true
					hud.finish(score)
		FLYING:
			if _time >= FLY:
				_time = 0.0
				if fits(stand):
					_right()
				else:
					_wrong()
		PASSING:
			if _time >= PASS:
				_deal()
		STOPPED:
			if _time >= STUCK:
				if misses >= TRIES:
					level = maxi(1, level - 2)
					_deal()
				else:
					phase = READY
					_time = 0.0
					_slide = Vector2.ZERO


func _right() -> void:
	phase = PASSING
	var neat := turns <= fewest and misses == 0
	streak = streak + 1 if neat else 0
	_gain = 2 if neat else 1
	_pop = 0.0
	score += _gain
	solved += 1
	level += 1
	clock = minf(FULL, clock + reward())
	hud.score(score)
	hud.play("great" if neat else "good", 1.0 + minf(streak, 8) * 0.12)
	hud.buzz(20)
	hud.burst(_camera.unproject_position(_stage.to_global(Vector3(0, 0, WALL_AT))), Ui.ACCENT if neat else Color.WHITE, 16 if neat else 8)
	if solved == 1:
		hud.show_hint("Fewest turns pays double", 7.0)


func _wrong() -> void:
	phase = STOPPED
	misses += 1
	streak = 0
	if solved > 0:
		clock = maxf(1.0, clock - FINE)
	hud.play("hit")
	hud.buzz(35)
	hud.shake(8)
	hud.show_hint("The white frames hit the wall", 2.5)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


## Puts the cubes and the wall where the new puzzle needs them.
func _place() -> void:
	var low := Vector3(99, 99, 99)
	var high := -low
	for cube in cubes:
		low = low.min(Vector3(cube))
		high = high.max(Vector3(cube))
	for i in MOST:
		var node: MeshInstance3D = _sculpture.get_child(i)
		node.visible = i < cubes.size()
		if node.visible:
			node.position = Vector3(cubes[i]) - (low + high) / 2.0
	var room := Vector2(extent(hole))
	var side := (WALL - room) / 2.0
	_part(0, Vector2(-(room.x + side.x) / 2.0, 0), Vector2(side.x, WALL.y))
	_part(1, Vector2((room.x + side.x) / 2.0, 0), Vector2(side.x, WALL.y))
	_part(2, Vector2(0, -(room.y + side.y) / 2.0), Vector2(room.x, side.y))
	_part(3, Vector2(0, (room.y + side.y) / 2.0), Vector2(room.x, side.y))
	var used := 4
	for y in int(room.y):
		for x in int(room.x):
			if not hole & (1 << (y * ROW + x)):
				_part(used, Vector2(x, y) + Vector2(0.5, 0.5) - room / 2.0, Vector2.ONE)
				used += 1
	for i in range(used, _wall.size()):
		_wall[i].visible = false


func _part(index: int, at: Vector2, size: Vector2) -> void:
	_wall[index].visible = true
	_wall[index].position = Vector3(at.x, at.y, WALL_AT)
	_wall[index].scale = Vector3(size.x, size.y, 0.5)


func refresh() -> void:
	_input.rect = get_viewport().get_visible_rect()
	_fit_camera()
	var z := 0.0
	var across := 0.0
	# Where the front of the sculpture meets the wall.
	var reach := WALL_AT + 0.25 + _depth() / 2.0
	match phase:
		FLYING:
			across = ease(minf(_time / FLY * 1.6, 1.0), 0.5)
			z = reach * ease(_time / FLY, 2.2)
		PASSING:
			across = 1.0
			z = reach - 9.0 * _time / PASS
		STOPPED:
			across = 1.0
			z = reach
			if misses < TRIES and _time > STUCK - 0.25:
				across = (STUCK - _time) / 0.25
				z = reach * across
	var grow := minf(1.0, 0.3 + _time / RISE) if phase == READY and turns == 0 and misses == 0 else 1.0
	var pose := Transform3D(Basis(_seen).scaled(Vector3.ONE * grow), Vector3(_slide.x * across, _slide.y * across - DROP * (1.0 - across), z))
	if pose != _sculpture.transform:
		_sculpture.transform = pose
	_sculpture.visible = not (phase == PASSING and _time > PASS * 0.8)
	# Nothing is sent to the screen while the player only thinks.
	var now := [_input.rect, ceili(clock * 8.0), fewest, turns, phase, _pop < 0.7]
	if now != _drawn:
		_drawn = now
		_over.queue_redraw()


func _depth() -> float:
	var low := 99.0
	var high := -99.0
	for cube in cubes:
		var at := (stands()[stand] * Vector3(cube)).z
		low = minf(low, at)
		high = maxf(high, at)
	return high - low + 1.0


## Fits the wall and the sculpture between the clock and the hint.
func _fit_camera() -> void:
	var view := get_viewport().get_visible_rect().size
	var room := hud.area().grow_individual(0, -60, 0, -70)
	var box := Rect2()
	var first := true
	for x in [-1.0, 1.0]:
		for y in [-1.0, 1.0]:
			for corner: Vector3 in [
				Vector3(x * WALL.x / 2.0, y * WALL.y / 2.0, WALL_AT),
				Vector3(x * 1.9, y * 1.9 - DROP, 1.9),
			]:
				var seen := (_stage.basis * corner) * _camera.basis
				var flat := Vector2(seen.x, seen.y)
				box = Rect2(flat, Vector2.ZERO) if first else box.expand(flat)
				first = false
	var unit := maxf(box.size.x / room.size.x, box.size.y / room.size.y)
	var off := (room.get_center() - view / 2.0) * unit
	var middle := box.get_center() + Vector2(-off.x, off.y)
	var spot := _camera.basis * Vector3(middle.x, middle.y, 40.0)
	if not spot.is_equal_approx(_camera.position) or not is_equal_approx(_camera.size, view.x * unit):
		_camera.size = view.x * unit
		_camera.position = spot


func _draw_over() -> void:
	var room := hud.area()
	var middle := room.get_center().x
	var wide := minf(room.size.x, 560.0)
	var bar := Rect2(middle - wide / 2.0, room.position.y + 6.0, wide, 20.0)
	_over.draw_rect(bar, Ui.DIM)
	_over.draw_rect(Rect2(bar.position, Vector2(wide * clock / FULL, 20.0)), Color.WHITE)
	# One ring per turn the shortest answer takes, filled as turns are used.
	var y := room.end.y - 30.0
	var count := maxi(fewest, turns)
	if count <= 8:
		_text(Vector2(middle, y - 48.0), "Turns", 28)
		for i in count:
			var at := Vector2(middle + (i - (count - 1) / 2.0) * 52.0, y)
			if i >= fewest:
				_over.draw_line(at - Vector2(10, 10), at + Vector2(10, 10), Color.WHITE, 5.0, true)
				_over.draw_line(at - Vector2(10, -10), at + Vector2(10, -10), Color.WHITE, 5.0, true)
			else:
				_over.draw_circle(at, 15.0, Color.WHITE, i < turns, -1.0 if i < turns else 4.0, true)
	else:
		_text(Vector2(middle, y - 20.0), "Turns %d" % turns, 28)
	if phase == STOPPED:
		_draw_hits()
	if _pop < 0.7:
		var at := Vector2(middle, bar.end.y + 50.0)
		_text(at, "Fewest turns +2" if _gain == 2 else "+1", 40)


## White frames round the cubes that hit the wall.
func _draw_hits() -> void:
	var room := Vector2(extent(hole))
	for i in cubes.size():
		var node: Node3D = _sculpture.get_child(i)
		var at := _sculpture.transform * node.position
		var spot := Vector2i((Vector2(at.x, at.y) + room / 2.0).floor())
		if Rect2i(Vector2i.ZERO, Vector2i(room)).has_point(spot) and hole & (1 << (spot.y * ROW + spot.x)):
			continue
		var frame := PackedVector2Array()
		for corner: Vector2 in [Vector2(-0.4, -0.4), Vector2(0.4, -0.4), Vector2(0.4, 0.4), Vector2(-0.4, 0.4), Vector2(-0.4, -0.4)]:
			frame.append(_camera.unproject_position(_stage.to_global(Vector3(at.x + corner.x, at.y + corner.y, at.z + 0.5))))
		_over.draw_polyline(frame, Color.BLACK, 16.0, true)
		_over.draw_polyline(frame, Color.WHITE, 8.0, true)


func _text(at: Vector2, text: String, points: int) -> void:
	var font := ThemeDB.fallback_font
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	_over.draw_string_outline(font, at + Vector2(-wide / 2.0, points * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, points, 10, Color.BLACK)
	_over.draw_string(font, at + Vector2(-wide / 2.0, points * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, points, Color.WHITE)
