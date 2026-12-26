extends Node2D
## One Way Each: one small explorer and four directions, and everybody owns just
## one of them. Get it to the door together, past the things that patrol. The
## directions change hands on every floor.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Seats := preload("res://shared/seats.gd")
const Shapes := preload("res://shared/shapes.gd")
const Crew := preload("res://shared/crew.gd")

const SIZE := 7
const WAYS := [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1)]
const STEP := 0.17  # seconds from cell to cell
const AGAIN := 0.3  # before the same direction works once more
const HAMMER := 6.0  # taps; four a second are fine for ever
const DIZZY := 3.5
const FLOOR := 5
const GEM := 2
const TOUCH := 0.55  # cells between explorer and guard
const REST := 1.2
const SHOW := 1.6  # to see who owns what
const HEAL := 8  # floors for a life back

enum { SHOWN, WALK, HIT, LOBBY }

var rng := RandomNumberGenerator.new()
var phase := LOBBY
var clock := 0.0
var level := 0
var cell := Vector2i.ZERO
var from := Vector2i.ZERO
var part := 1.0  # of the step taken
var start := Vector2i.ZERO
var door := Vector2i.ZERO
var owner_of := PackedInt32Array([0, 1, 2, 3])  # corner that owns each direction
var open := {}  # {cell: [left, up, right, down]}
var guards: Array[Dictionary] = []  # {a, b, at, way, speed}
var gems: Array[Vector2i] = []
var left := 0.0
var limit := 1.0

var hud := Hud.new()
var seats := Seats.new()
var crew := Crew.new()

var dizzy := PackedFloat32Array([0, 0, 0, 0])

var _taps := PackedFloat32Array([0, 0, 0, 0])
var _next := -1  # a direction pressed during a step
var _last := -1
var _tired := 0.0
var _far := {}  # steps to the goal, for computers
var _goal := Vector2i(-1, -1)
var _wait := PackedFloat32Array([0, 0, 0, 0])
var _seen := Vector2i(-1, -1)
var _walls := PackedVector2Array()
var _time := 0.0
var _bump := 0.0
var _over := Control.new()


func _ready() -> void:
	hud.setup(self, "one_way_each", "ONE WAY EACH", "")
	Shapes.prepare(self)
	seats.setup(hud)
	crew.setup(hud, seats)
	seats.started.connect(_begin)
	crew.pressed.connect(_push)
	Shapes.prepare(_over)
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.draw.connect(_draw_owners)
	hud.add_child(_over)
	hud.move_child(_over, seats.get_index() + 1)
	restart()


func restart() -> void:
	phase = LOBBY
	crew.clear()
	seats.lobby()


func _begin() -> void:
	crew.begin(3)
	hud.show_hint("Your button is one way only. Find the door", 9.0)
	level = 0
	for seat in Seats.COUNT:
		seats.badge(seat, " ")
		dizzy[seat] = 0.0
		_taps[seat] = 0.0
		seats.out[seat] = false
	_new_floor()


func _new_floor() -> void:
	level += 1
	_carve()
	var ends := [Vector2i(0, 0), Vector2i(SIZE - 1, 0), Vector2i(SIZE - 1, SIZE - 1), Vector2i(0, SIZE - 1)]
	var pick := rng.randi_range(0, 3)
	start = ends[pick]
	door = ends[(pick + 2) % 4]
	_place_guards()
	gems.clear()
	while gems.size() < 2:
		var spot := Vector2i(rng.randi_range(0, SIZE - 1), rng.randi_range(0, SIZE - 1))
		if not gems.has(spot) and spot != start and spot != door:
			gems.append(spot)
	_deal_ways()
	limit = maxf(5.0, 27.0 * pow(0.955, level - 1))
	left = limit
	_to_start()
	phase = SHOWN
	clock = 0.0


func _to_start() -> void:
	cell = start
	from = start
	part = 1.0
	_next = -1
	_last = -1
	_tired = 0.0
	_goal = Vector2i(-1, -1)
	_seen = Vector2i(-1, -1)


## Everybody gets another way than before. A person alone always gets one of the
## two that lead to the door.
func _deal_ways() -> void:
	var before := owner_of.duplicate()
	var towards := (door - start).sign()
	for tries in 60:
		var hands := [0, 1, 2, 3]
		for i in [3, 2, 1]:
			var j := rng.randi_range(0, i)
			var keep: int = hands[i]
			hands[i] = hands[j]
			hands[j] = keep
		owner_of = PackedInt32Array(hands)
		var fresh := level == 1
		if not fresh:
			fresh = true
			for way in 4:
				fresh = fresh and owner_of[way] != before[way]
		if seats.human.count(true) == 1:
			var mine: Vector2i = WAYS[owner_of.find(seats.human.find(true))]
			fresh = fresh and (mine.x * towards.x > 0 or mine.y * towards.y > 0)
		if fresh:
			return


## A maze with many walls taken out again, so there is always another way.
func _carve() -> void:
	open.clear()
	for y in SIZE:
		for x in SIZE:
			open[Vector2i(x, y)] = [false, false, false, false]
	var trail: Array[Vector2i] = [Vector2i(3, 3)]
	var been := {Vector2i(3, 3): true}
	while not trail.is_empty():
		var here := trail[-1]
		var ways: Array[int] = []
		for way in 4:
			if open.has(here + WAYS[way]) and not been.has(here + WAYS[way]):
				ways.append(way)
		if ways.is_empty():
			trail.pop_back()
			continue
		var way := ways[rng.randi_range(0, ways.size() - 1)]
		_join(here, way)
		been[here + WAYS[way]] = true
		trail.append(here + WAYS[way])
	for spot: Vector2i in open:
		for way in [2, 3]:
			if open.has(spot + WAYS[way]) and rng.randf() < 0.42:
				_join(spot, way)
	_walls.clear()
	for spot: Vector2i in open:
		for way in [2, 3]:
			if open.has(spot + WAYS[way]) and not open[spot][way]:
				var corner := Vector2(spot) + Vector2.ONE
				_walls.append(corner)
				_walls.append(corner - (Vector2(0, 1) if way == 2 else Vector2(1, 0)))


func _join(spot: Vector2i, way: int) -> void:
	open[spot][way] = true
	open[spot + WAYS[way]][(way + 2) % 4] = true


## Guards walk up and down short stretches. There is always a way round all of
## them, longer than the way past them.
func _place_guards() -> void:
	guards.clear()
	var many := clampi((level + 1) / 2, 1, 5)
	var blocked := {}
	for tries in 80:
		if guards.size() >= many:
			return
		var a := Vector2i(rng.randi_range(0, SIZE - 1), rng.randi_range(0, SIZE - 1))
		var way := rng.randi_range(2, 3)
		var b := a
		while open[b][way] and a.distance_to(b + WAYS[way]) <= 3.0:
			b += WAYS[way]
		if a.distance_to(b) < 2.0:
			continue
		var cells: Array[Vector2i] = []
		var spot := a
		var fine := true
		while true:
			cells.append(spot)
			fine = fine and Vector2(spot).distance_to(start) > 1.5 and spot != door and not blocked.has(spot)
			if spot == b:
				break
			spot += WAYS[way]
		if not fine:
			continue
		var tried := blocked.duplicate()
		for each in cells:
			tried[each] = true
		if _reach(door, tried)[start] >= 99:
			continue
		blocked = tried
		guards.append({"a": Vector2(a), "b": Vector2(b), "at": rng.randf(), "way": 1.0,
			"speed": minf(1.1 + level * 0.1, 2.8) / a.distance_to(b)})


## Steps from every cell to a goal, not going through `shut`.
func _reach(goal: Vector2i, shut := {}, dear := {}) -> Dictionary:
	var far := {}
	for spot: Vector2i in open:
		far[spot] = 99
	far[goal] = 0
	var line: Array[Vector2i] = [goal]
	while not line.is_empty():
		var here: Vector2i = line.pop_front()
		for way in 4:
			if not open[here][way]:
				continue
			var there: Vector2i = here + WAYS[way]
			var cost: int = far[here] + (3 if dear.has(here) else 1)
			if not shut.has(there) and cost < far[there]:
				far[there] = cost
				line.append(there)
	return far


func guard_at(guard: Dictionary, later := 0.0) -> Vector2:
	var at: float = guard.at + guard.way * guard.speed * later
	if at > 1.0:
		at = 2.0 - at
	elif at < 0.0:
		at = -at
	return guard.a.lerp(guard.b, clampf(at, 0.0, 1.0))


func spot() -> Vector2:
	return Vector2(from).lerp(Vector2(cell), part)


func way_of(seat: int) -> int:
	return owner_of.find(seat)


func _push(seat: int) -> void:
	if phase != WALK or dizzy[seat] > 0.0:
		return
	_taps[seat] += 1.0
	if _taps[seat] > HAMMER:
		# Hammering makes that corner dizzy, and the others get on with it.
		_taps[seat] = 0.0
		dizzy[seat] = DIZZY
		seats.out[seat] = true
		seats.queue_redraw()
		hud.play("bad", 1.3)
		return
	var way := way_of(seat)
	if part < 1.0 or (way == _last and _tired > 0.0):
		# Somebody else goes before the one who keeps pushing.
		if _next < 0 or _next == _last:
			_next = way
		return
	_step(way)


func _step(way: int) -> void:
	_last = way
	_tired = AGAIN
	if not open[cell][way]:
		_bump = 1.0
		hud.play("tick", 0.6)
		return
	from = cell
	cell += WAYS[way]
	part = 0.0
	hud.play("tap", 0.9 + way * 0.1)


func advance(delta: float) -> void:
	if phase == LOBBY or crew.waits(delta):
		return
	_time += delta
	clock += delta
	_bump = maxf(0.0, _bump - delta * 6.0)
	if phase == SHOWN:
		if clock >= SHOW:
			phase = WALK
			clock = 0.0
		return
	for seat in Seats.COUNT:
		_taps[seat] = maxf(0.0, _taps[seat] - 4.0 * delta)
		if dizzy[seat] > 0.0:
			dizzy[seat] -= delta
			if dizzy[seat] <= 0.0:
				seats.out[seat] = false
				seats.queue_redraw()
	for guard in guards:
		guard.at += guard.way * guard.speed * delta
		if guard.at >= 1.0 or guard.at <= 0.0:
			guard.at = clampf(guard.at, 0.0, 1.0)
			guard.way = -1.0 if guard.at >= 1.0 else 1.0
	if phase == HIT:
		if clock >= REST:
			if crew.lives <= 0:
				phase = LOBBY
				crew.finish()
				return
			left = maxf(left, limit * 0.7)
			_to_start()
			phase = WALK
			clock = 0.0
		return
	_move(delta)
	if phase != WALK:
		return
	for guard in guards:
		if spot().distance_to(guard_at(guard)) < TOUCH and clock > 0.6:
			_ouch()
			return
	left -= delta
	if left <= 0.0:
		left = limit
		_ouch()
		return
	_help(delta)


func _move(delta: float) -> void:
	_tired -= delta
	if part < 1.0:
		part = minf(1.0, part + delta / STEP)
		if part < 1.0:
			return
		if gems.has(cell):
			gems.erase(cell)
			crew.add(GEM)
			hud.play("good", 1.3)
			hud.burst(place(cell), Ui.ACCENT, 12)
		if cell == door:
			crew.add(FLOOR)
			hud.play("great")
			hud.buzz(30)
			hud.burst(place(cell), Ui.ACCENT, 26)
			if level % HEAL == 0:
				crew.gain()
			_new_floor()
			return
	if _next >= 0 and (_next != _last or _tired <= 0.0):
		var way := _next
		_next = -1
		_step(way)
		return
	if _tired <= 0.0:
		for way in 4:
			if crew.held[owner_of[way]] and dizzy[owner_of[way]] <= 0.0 and not crew.minded(owner_of[way]) and open[cell][way]:
				_step(way)
				return


func _ouch() -> void:
	phase = HIT
	clock = 0.0
	hud.play("hit")
	hud.shake(12)
	hud.buzz(50)
	crew.lose()


## The way the explorer should go next: to a gem while there is time, else to
## the door. -1 when it had better wait for a guard.
func advice() -> int:
	var goal := door
	if left > limit * 0.55 and not gems.is_empty():
		goal = gems[0]
		for gem in gems:
			if (gem - cell).length_squared() < (goal - cell).length_squared():
				goal = gem
	if goal != _goal:
		_goal = goal
		var dear := {}
		for guard in guards:
			var steps := int(guard.a.distance_to(guard.b))
			for i in steps + 1:
				dear[Vector2i(guard.a.lerp(guard.b, float(i) / steps).round())] = true
		_far = _reach(goal, {}, dear)
	var danger := not _safe(cell, 0.5)
	var best := -1
	var least := 999
	for way in 4:
		if not open[cell][way]:
			continue
		var there: Vector2i = cell + WAYS[way]
		if not _safe(there, 0.65):
			continue
		if _far[there] < least:
			least = _far[there]
			best = way
	if best >= 0 and not danger and least >= _far[cell]:
		return -1
	return best


func _safe(where: Vector2i, seconds: float) -> bool:
	for guard in guards:
		for i in 3:
			if guard_at(guard, seconds * i / 2.0).distance_to(where) < 0.95:
				return false
	return true


## Computers push when it is their turn, after a moment, and seldom at a wrong
## time.
func _help(delta: float) -> void:
	for seat in Seats.COUNT:
		crew.act(seat, false) if crew.minded(seat) else null
	if part < 1.0:
		return
	if _seen != cell:
		_seen = cell
		for seat in Seats.COUNT:
			_wait[seat] = rng.randf_range(0.22, 0.5)
	var next := -2
	for seat in Seats.COUNT:
		if not crew.minded(seat):
			continue
		_wait[seat] -= delta
		if _wait[seat] > 0.0:
			continue
		_wait[seat] = rng.randf_range(0.12, 0.25)
		if next == -2:
			next = advice()
		if next >= 0 and owner_of[next] == seat or rng.randf() < 0.004:
			crew.act(seat, true)
			return


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	queue_redraw()
	_over.queue_redraw()


func _box() -> Rect2:
	var here := seats.field()
	var side := minf(here.size.x, here.size.y) - 16.0
	return Rect2(here.get_center() - Vector2(side, side) / 2.0, Vector2(side, side))


func place(at: Vector2) -> Vector2:
	var box := _box()
	return box.position + (at + Vector2(0.5, 0.5)) * box.size.x / SIZE


func _draw() -> void:
	if phase == LOBBY:
		return
	var box := _box()
	var side := box.size.x / SIZE
	var points := PackedVector2Array()
	for point in _walls:
		points.append(box.position + point * side)
	if points.size() > 1:
		draw_multiline(points, Color.WHITE, 8.0)
	draw_rect(box, Ui.DIM, false, 8.0)
	# The frame burns away with the time.
	var edge := PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y), box.position])
	var long := clampf(left / limit, 0.0, 1.0) * 4.0
	var line := PackedVector2Array([edge[0]])
	for i in 4:
		if long <= i:
			break
		line.append(edge[i].lerp(edge[i + 1], minf(1.0, long - i)))
	if line.size() > 1:
		draw_polyline(line, Color.WHITE, 8.0)
	_draw_door(place(door), side)
	for gem in gems:
		var here := place(gem)
		var far := side * 0.2 * (1.0 + 0.12 * sin(_time * 5.0 + gem.x))
		draw_colored_polygon(PackedVector2Array([here + Vector2(0, -far), here + Vector2(far, 0), here + Vector2(0, far), here + Vector2(-far, 0)]), Ui.ACCENT)
	for guard in guards:
		draw_line(place(guard.a), place(guard.b), Ui.DIM, 4.0)
	for guard in guards:
		_draw_guard(place(guard_at(guard)), side * 0.33)
	_draw_explorer(side)


func _draw_door(here: Vector2, side: float) -> void:
	var far := side * 0.34
	draw_rect(Rect2(here - Vector2(far, far), Vector2(far, far) * 2.0), Ui.ACCENT)
	draw_rect(Rect2(here - Vector2(far, far) * 0.62, Vector2(far, far) * 1.24), Color.BLACK)
	Shapes.disc(self, here, far * (0.3 + 0.1 * sin(_time * 6.0)), Ui.ACCENT)


## Round and spiky, so nobody takes it for the explorer.
func _draw_guard(here: Vector2, size: float) -> void:
	for k in 8:
		var way := Vector2.from_angle(k * TAU / 8.0 + _time * 2.0)
		var out := way.orthogonal() * size * 0.3
		draw_primitive(PackedVector2Array([here + way * size * 1.25, here + way * size * 0.6 + out, here + way * size * 0.6 - out]), PackedColorArray([Color.WHITE]), PackedVector2Array())
	Shapes.disc(self, here, size * 0.85, Color.WHITE)
	Shapes.disc(self, here + Vector2(-size * 0.28, 0), size * 0.17, Color.BLACK)
	Shapes.disc(self, here + Vector2(size * 0.28, 0), size * 0.17, Color.BLACK)


## The explorer carries the four ways round with it, each with its owner.
func _draw_explorer(side: float) -> void:
	var here := place(spot())
	if _bump > 0.0:
		here += Vector2(WAYS[_last]) * sin(_bump * PI) * 9.0
	if phase == HIT:
		here += Vector2(sin(clock * 60.0), cos(clock * 47.0)) * 12.0 * maxf(0.0, 1.0 - clock)
	var size := side * 0.3
	var big := 1.0
	if phase == SHOWN:
		big = 1.0 + 0.25 * sin(clock * 9.0)
	for way in 4:
		if not open[cell][way] and phase == WALK and part >= 1.0:
			continue
		var out := Vector2(WAYS[way])
		var tip := here + out * side * 0.86
		var wing := out.orthogonal() * 15.0
		draw_primitive(PackedVector2Array([tip + out * 8.0 * big, tip - out * 10.0 + wing, tip - out * 10.0 - wing]), PackedColorArray([Color.WHITE]), PackedVector2Array())
		var badge := here + out * side * 0.56
		Shapes.disc(self, badge, 18.0 * big, Color.BLACK)
		Seats.mark(self, owner_of[way], badge, 12.5 * big)
	Shapes.disc(self, here, size + 4.0, Color.BLACK)
	Shapes.disc(self, here, size, Color.WHITE)
	Shapes.disc(self, here, size * 0.62, Color.BLACK)
	Shapes.disc(self, here, size * 0.36, Ui.ACCENT)


## A big arrow in every corner. It points where the explorer goes, so it is not
## turned round for the people at the top.
func _draw_owners() -> void:
	if phase == LOBBY:
		return
	for seat in Seats.COUNT:
		if crew.asleep(seat):
			continue
		var turned: bool = seat in [1, 2] and seats.human.count(true) > 1
		var here := seats.corner(seat) + Vector2(44, -12).rotated(PI if turned else 0.0)
		var out := Vector2(WAYS[way_of(seat)])
		var size := 1.0 + (0.25 * sin(clock * 9.0) if phase == SHOWN else 0.0)
		var ink := Ui.DIM if seats.out[seat] else Color.BLACK if seats.held[seat] else Color.WHITE
		var wing := out.orthogonal() * size
		_over.draw_line(here - out * 34.0 * size, here + out * 8.0 * size, ink, 14.0)
		_over.draw_colored_polygon(PackedVector2Array([here + out * 38.0 * size, here + wing * 30.0, here - wing * 30.0]), ink)
