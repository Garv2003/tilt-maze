extends Node2D
## Walled In: two riders leave solid trails, and the first to crash loses the
## round. Riding right beside a trail makes you faster, so the safe way round is
## also the slow one.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Duel := preload("res://shared/duel.gd")

const WIDE := 28
const HIGH := 40
const CELL := 24.0
const FIELD := Vector2(WIDE, HIGH) * CELL
const ROW := WIDE + 2  # cells are numbered with a wall all round
const GRACE := 0.16  # seconds in front of a wall in which a turn still saves you
const LATE := 0.45  # part of a cell in which a turn still starts from that cell
const REST := 1.3
const WALL := 3
const STEPS: Array[int] = [1, -1, ROW, -ROW]

var rng := RandomNumberGenerator.new()
var over := false
var clock := 0.0
var rest := 0.0
var grid := PackedByteArray()  # 0 free, 1 and 2 the trails, 3 the wall
## {at, way, go (part of the way to the next cell), stuck, boost, turns, line, out}
var riders: Array[Dictionary] = []

var hud := Hud.new()
var duel := Duel.new()
var _stamp := PackedInt32Array()
var _stamp_now := 0
var _asleep := 0  # cells the rival rides on without looking
var _gaps := 3  # which sides of the rival were open at the last cell
var _saved := false
var _pop := 1.0


func _ready() -> void:
	hud.setup(self, "walled_in", "WALLED IN", "")
	duel.setup(self, hud, 3)
	_stamp.resize(ROW * (HIGH + 2))
	restart()


func restart() -> void:
	over = false
	duel.begin("SWIPE TO TURN, HUG TRAILS FOR SPEED")
	_deal()


func _deal() -> void:
	grid.resize(ROW * (HIGH + 2))
	grid.fill(0)
	for x in ROW:
		grid[x] = WALL
		grid[x + ROW * (HIGH + 1)] = WALL
	for y in HIGH + 2:
		grid[y * ROW] = WALL
		grid[y * ROW + ROW - 1] = WALL
	riders.clear()
	for side in 2:
		var at := Vector2i(WIDE / 2 + (3 if side == 0 else -2), HIGH - 5 if side == 0 else 6)
		var way := Vector2i.UP if side == 0 else Vector2i.DOWN
		riders.append({"at": at, "way": way, "go": 0.0, "stuck": 0.0, "boost": 0.0, "out": false,
			"turns": [] as Array[Vector2i], "line": PackedVector2Array([middle(at)])})
		grid[index(at)] = side + 1
	clock = 0.0
	rest = 0.0
	_asleep = 0
	_saved = false


static func index(at: Vector2i) -> int:
	return at.x + at.y * ROW


static func middle(at: Vector2i) -> Vector2:
	return (Vector2(at) - Vector2(0.5, 0.5)) * CELL


func is_open(at: Vector2i) -> bool:
	return grid[index(at)] == 0


## Cells per second.
func speed(side: int) -> float:
	var base := minf(6.5 + clock * 0.1, 12.0) + (0.0 if duel.two else duel.skill() * 3.0)
	if side == 1 and not duel.two:
		base *= lerpf(0.95, 1.3, duel.skill())
	return base * (1.0 + riders[side].boost * 0.6)


## Turns a rider. Turning back is not possible; two quick turns are kept.
func turn(side: int, way: Vector2i) -> void:
	if over or rest > 0.0 or way == Vector2i.ZERO:
		return
	var rider := riders[side]
	var last: Vector2i = rider.turns[-1] if not rider.turns.is_empty() else rider.way
	if way == last or way == -last or rider.turns.size() >= 2:
		return
	rider.turns.append(way)
	if side == 0 or duel.two:
		hud.play("tick", 1.2)
		hud.buzz(6)
	if rider.turns.size() == 1 and (rider.go < LATE or rider.stuck > 0.0):
		_take_turn(side)


func _take_turn(side: int) -> void:
	var rider := riders[side]
	if rider.turns.is_empty():
		return
	rider.way = rider.turns.pop_front()
	rider.stuck = 0.0
	rider.go = minf(rider.go, LATE)
	rider.line.append(middle(rider.at))


func advance(delta: float) -> void:
	_pop += delta
	if over:
		return
	if rest > 0.0:
		rest -= delta
		if rest <= 0.0:
			if duel.done():
				over = true
				duel.finish()
			else:
				_deal()
		return
	clock += delta
	var crashed: Array[int] = []
	for side in 2:
		var rider := riders[side]
		if is_open(rider.at + rider.way):
			rider.stuck = 0.0
			rider.go += speed(side) * delta
			while rider.go >= 1.0 and is_open(rider.at + rider.way):
				rider.go -= 1.0
				_enter(side)
		elif not rider.turns.is_empty():
			_take_turn(side)
		else:
			rider.go = minf(rider.go + speed(side) * delta, 0.4)
			rider.stuck += delta
			if rider.stuck > GRACE and not (side == 0 and _rescue()):
				crashed.append(side)
	if not crashed.is_empty():
		_crash(crashed)


func _enter(side: int) -> void:
	var rider := riders[side]
	rider.at += rider.way
	grid[index(rider.at)] = side + 1
	var across := Vector2i(-rider.way.y, rider.way.x)
	var close := 0
	for beside in [rider.at + across, rider.at - across]:
		close += int(grid[index(beside)] in [1, 2])
	var before: float = rider.boost
	rider.boost = minf(rider.boost + 0.2, 1.0) if close > 0 else maxf(rider.boost - 0.25, 0.0)
	if close > 0 and (side == 0 or duel.two):
		if before < 0.5 and rider.boost >= 0.5:
			hud.play("whoosh", 1.3)
		hud.buzz(5)
	_take_turn(side)
	if side == 1 and not duel.two:
		_think()


## Against the first two rivals you are turned away from one crash a round.
func _rescue() -> bool:
	if duel.two or duel.rival > 2 or _saved:
		return false
	var rider := riders[0]
	var side := Vector2i(-rider.way.y, rider.way.x)
	var left := reach(rider.at + side, 150)
	var right := reach(rider.at - side, 150)
	if left + right == 0:
		return false
	_saved = true
	rider.turns.append(side if left > right else -side)
	hud.show_hint("SAVED ONCE: TURN BEFORE THE WALL", 3.0)
	hud.play("whoosh", 0.8)
	hud.shake(5)
	return true


func _crash(sides: Array[int]) -> void:
	rest = REST
	_pop = 0.0
	hud.shake(12)
	hud.buzz(40)
	for side in sides:
		riders[side].out = true
		hud.burst(to_screen(head(side)), Ui.ACCENT if side == 0 else Color.WHITE, 24)
	hud.play("hit", 0.7)
	if sides.size() == 2:
		hud.show_hint("BOTH CRASHED: AGAIN", 1.5)
		return
	duel.point(1 - sides[0])
	hud.play("bad" if sides[0] == 0 and not duel.two else "great")


## Free cells reached from here, before the rider at `foe` if one is given.
## Counting stops at `most`.
func reach(from: Vector2i, most: int, foe := Vector2i.ZERO) -> int:
	if not is_open(from):
		return 0
	_stamp_now += 2
	var mine := _stamp_now
	var line := PackedInt32Array([index(from)])
	_stamp[line[0]] = mine
	var other := PackedInt32Array()
	if foe != Vector2i.ZERO:
		other.append(index(foe))
		_stamp[other[0]] = mine + 1
	var count := 0
	while not line.is_empty() and count < most:
		var wave := PackedInt32Array()
		for cell in line:
			count += 1
			for step in STEPS:
				var to: int = cell + step
				if grid[to] == 0 and _stamp[to] < mine:
					_stamp[to] = mine
					wave.append(to)
		line = wave
		wave = PackedInt32Array()
		for cell in other:
			for step in STEPS:
				var to: int = cell + step
				if grid[to] == 0 and _stamp[to] < mine:
					_stamp[to] = mine + 1
					wave.append(to)
		other = wave
	return count


## Cells straight ahead before something is in the way, at most `most`.
func ahead(from: Vector2i, way: Vector2i, most: int) -> int:
	for i in most:
		if not is_open(from + way * (i + 1)):
			return i
	return most


## The rival, asked at every cell. Early rivals look only a few cells ahead,
## judge space badly and sometimes notice a wall too late.
func _think() -> void:
	if _asleep > 0:
		_asleep -= 1
		return
	var skill := duel.skill()
	var me := riders[1]
	var see := 1 + int(rng.randf() * lerpf(3.0, 5.0, skill))
	var clear := ahead(me.at, me.way, see)
	var forced := clear < see
	# A gap opening or closing beside it is worth a look, if it notices.
	var side := Vector2i(-me.way.y, me.way.x)
	var gaps := int(is_open(me.at + side)) + 2 * int(is_open(me.at - side))
	var changed := gaps != _gaps and rng.randf() < skill
	_gaps = gaps
	if not forced and not changed and rng.randf() > lerpf(0.14, 0.04, skill):
		return
	if clear == 0 and rng.randf() < lerpf(0.6, 0.0, sqrt(skill)):
		_asleep = 2
		return
	var smart := rng.randf() < lerpf(0.1, 1.2, skill)
	var most := int(lerpf(50.0, 340.0, skill))
	var best := -INF
	var pick: Vector2i = me.way
	for way in [me.way, Vector2i(-me.way.y, me.way.x), Vector2i(me.way.y, -me.way.x)]:
		var to: Vector2i = me.at + way
		if not is_open(to):
			continue
		var value := rng.randf() * lerpf(6.0, 1.0, skill)
		if smart:
			value += reach(to, most, riders[0].at if skill > 0.25 else Vector2i.ZERO)
		value += minf(ahead(me.at, way, 6), 6) * 1.5
		if way == me.way:
			value += 3.0
		# Goes looking for a fight.
		if Vector2(way).dot(Vector2(riders[0].at + riders[0].way * 5 - me.at).normalized()) > 0.5:
			value += 25.0 * skill
		if value > best:
			best = value
			pick = way
	turn(1, pick)


func _process(delta: float) -> void:
	for side in 2 if duel.two else 1:
		turn(side, duel.swipe(side))
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	queue_redraw()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	var ways := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
	var key: int = event.physical_keycode
	if key in Duel.ARROWS:
		turn(0, ways[Duel.ARROWS.find(key)])
	elif key in Duel.LETTERS:
		turn(1 if duel.two else 0, ways[Duel.LETTERS.find(key)])


func head(side: int) -> Vector2:
	var rider := riders[side]
	return middle(rider.at) + Vector2(rider.way) * CELL * rider.go


func to_screen(at: Vector2) -> Vector2:
	var field := hud.fit(FIELD)
	return field.position + at * field.size.x / FIELD.x


func _draw() -> void:
	var field := hud.fit(FIELD)
	var by := field.size.x / FIELD.x
	draw_set_transform(field.position, 0.0, Vector2(by, by))
	draw_rect(Rect2(Vector2.ZERO, FIELD).grow(3.0), Color.WHITE, false, 6.0)
	for side in [1, 0]:
		var rider := riders[side]
		var line: PackedVector2Array = rider.line.duplicate()
		line.append(head(side))
		var fade: bool = rider.out and rest > 0.0
		var tone := Ui.ACCENT if side == 0 else Color.WHITE
		if fade:
			tone = tone.lerp(Ui.DIM, 0.7)
		_trail(line, tone, 16.0)
		if side == 1:
			_trail(line, Color.BLACK, 6.0)
	for side in 2:
		var rider := riders[side]
		var at := head(side)
		var way := Vector2(rider.way)
		if rider.out:
			draw_circle(at, 20.0 + _pop * 60.0, Color(1, 1, 1, maxf(0.0, 1.0 - _pop * 1.6)), false, 6.0, true)
			continue
		if side == 0:
			draw_circle(at, 24.0, Color.BLACK, true, -1.0, true)
			draw_circle(at, 18.0, Ui.ACCENT, true, -1.0, true)
		else:
			draw_rect(Rect2(at - Vector2(23, 23), Vector2(46, 46)), Color.BLACK)
			draw_rect(Rect2(at - Vector2(17, 17), Vector2(34, 34)), Color.WHITE)
		if clock < 1.2:
			# Which way each one is going.
			var tip := at + way * 62.0
			var wing := way.orthogonal() * 16.0
			draw_colored_polygon(PackedVector2Array([tip, tip - way * 24.0 + wing, tip - way * 24.0 - wing]), Ui.ACCENT if side == 0 else Color.WHITE)
		# Speed lines while hugging a trail.
		if rider.boost > 0.0:
			for i in 3:
				var from := at - way * (34.0 + i * 26.0)
				var wing: Vector2 = way.orthogonal() * (22.0 * rider.boost)
				draw_line(from + wing - way * 10.0, from + way * 6.0, Color.BLACK, 12.0)
				draw_line(from - wing - way * 10.0, from + way * 6.0, Color.BLACK, 12.0)
				draw_line(from + wing - way * 10.0, from + way * 6.0, Color.WHITE, 6.0)
				draw_line(from - wing - way * 10.0, from + way * 6.0, Color.WHITE, 6.0)


## Straight bars that overlap at the corners.
func _trail(line: PackedVector2Array, tone: Color, wide: float) -> void:
	var half := Vector2(wide, wide) / 2.0
	for i in line.size() - 1:
		draw_rect(Rect2(line[i].min(line[i + 1]) - half, (line[i] - line[i + 1]).abs() + half * 2.0), tone)
