extends Node2D
## You Cut, I Pick: one person cuts an odd cake into four parts with straight
## cuts. The others pick first, and whoever cut gets the part that is left.
## Everybody cuts once; the most cake wins.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Seats := preload("res://shared/seats.gd")
const Shapes := preload("res://shared/shapes.gd")

enum { LOBBY, CUT, SHOW, PICK, SHARE, REST }

const PARTS := 4
const SIZE := 250.0  # about the radius of a cake
const CAKE := 100  # points for the whole cake without its berries
const BERRY := 5  # points for each
const LEAST := 0.012  # smaller crumbs do not count as a part
const PULL := 70.0  # shortest drag that cuts
const THINK := 0.6

var rng := RandomNumberGenerator.new()
var phase := LOBBY
var cutter := 0
var turn := 0
var cakes := 0
var clock := 0.0
var parts: Array = []  # {line, seat, worth, off}
var berries := PackedVector2Array()
var whole := 1.0  # area
var cut := []  # the cut being made: two points on the cake

var hud := Hud.new()
var seats := Seats.new()
var _finger := -1
var _first := -1
var _plan: Array = []
var _over_part := -1  # chosen by keys or under the finger
var _keyed := false
var _angle := 0.0
var _off := 0.0
var _pressed := Vector2.ZERO


func _ready() -> void:
	hud.setup(self, "you_cut", "YOU CUT, I PICK", "")
	seats.setup(hud)
	seats.started.connect(_begin)
	Shapes.prepare(self)
	restart()


func restart() -> void:
	phase = LOBBY
	parts.clear()
	berries.clear()
	cut = []
	seats.lobby()
	refresh()


func _begin() -> void:
	cakes = 0
	_first = seats.human.find(true)
	_new_cake(_first)


## A lumpy round: sums of a few waves, so no two cakes are alike.
func _new_cake(seat: int) -> void:
	cakes += 1
	cutter = seat
	var line := PackedVector2Array()
	var waves := []
	for i in [2, 3, 4, 5]:
		waves.append([i, rng.randf_range(0.03, 0.2) / sqrt(i), rng.randf() * TAU])
	for i in 72:
		var angle := TAU * i / 72.0
		var far := 0.92
		for wave: Array in waves:
			far += wave[1] * sin(angle * wave[0] + wave[2])
		line.append(Vector2.from_angle(angle) * Vector2(1.08, 1.0) * far * SIZE)
	whole = area(line)
	parts = [{"line": line, "seat": -1, "worth": 0, "off": Vector2.ZERO}]
	berries.clear()
	for tries in 400:
		var spot := Vector2(rng.randf_range(-SIZE, SIZE), rng.randf_range(-SIZE, SIZE))
		var free := Geometry2D.is_point_in_polygon(spot, line) and _to_edge(spot, line) > 26.0
		for other in berries:
			free = free and spot.distance_to(other) > 50.0
		if free:
			berries.append(spot)
			if berries.size() == 7:
				break
	hud.score("Cake %d of 4" % cakes)
	phase = CUT
	_on(cutter)
	hud.show_hint("Drag straight across: make four parts" if seats.human[cutter] else "%s cuts" % Seats.NAMES[cutter], 99.0)


func _on(seat: int) -> void:
	turn = seat
	clock = 0.0
	cut = []
	_plan = []
	_finger = -1
	_over_part = -1
	_keyed = false
	_angle = 0.0
	_off = 0.0
	for other in Seats.COUNT:
		seats.light(other, other == seat)


static func area(line: PackedVector2Array) -> float:
	var sum := 0.0
	for i in line.size():
		sum += line[i].cross(line[(i + 1) % line.size()])
	return absf(sum) / 2.0


static func middle(line: PackedVector2Array) -> Vector2:
	var sum := Vector2.ZERO
	var twice := 0.0
	for i in line.size():
		var next := line[(i + 1) % line.size()]
		var bit := line[i].cross(next)
		sum += (line[i] + next) * bit
		twice += bit
	return sum / (3.0 * twice) if absf(twice) > 0.01 else line[0]


static func _to_edge(at: Vector2, line: PackedVector2Array) -> float:
	var least := INF
	for i in line.size():
		least = minf(least, Geometry2D.get_closest_point_to_segment(at, line[i], line[(i + 1) % line.size()]).distance_to(at))
	return least


## The parts after a straight cut right through everything along a and b.
func after(now: Array, a: Vector2, b: Vector2) -> Array:
	var along := (b - a).normalized() * 2000.0
	var across := along.orthogonal()
	var found := []
	for line: PackedVector2Array in now:
		for side: float in [-1.0, 1.0]:
			var half := PackedVector2Array([a - along, a + along, a + along + across * side, a - along + across * side])
			for piece in Geometry2D.intersect_polygons(line, half):
				if area(piece) > whole * LEAST:
					found.append(piece)
	return found


## Cuts, unless that would change nothing or make too many parts.
func slice(a: Vector2, b: Vector2) -> bool:
	if phase != CUT and phase != SHOW or a.distance_to(b) < 1.0:
		return false
	var found := after(parts.map(func(part: Dictionary) -> PackedVector2Array: return part.line), a, b)
	if found.size() <= parts.size() or found.size() > PARTS:
		hud.play("tick", 0.6)
		if found.size() > PARTS:
			hud.show_hint("That makes more than four", 2.0)
		return false
	parts.clear()
	for line: PackedVector2Array in found:
		parts.append({"line": line, "seat": -1, "worth": worth(line), "off": Vector2.ZERO})
	hud.play("whoosh", 1.2)
	hud.buzz(20)
	cut = []
	if parts.size() == PARTS:
		phase = PICK
		_on(Seats.next_seat(cutter))
		_ask()
	else:
		phase = CUT
		clock = 0.0
		if seats.human[turn]:
			hud.show_hint("%d parts. Four are needed" % parts.size(), 99.0)
	return true


## Its share of the cake, and its berries.
func worth(line: PackedVector2Array) -> int:
	var sum := roundi(area(line) / whole * CAKE)
	for berry in berries:
		if Geometry2D.is_point_in_polygon(berry, line):
			sum += BERRY
	return sum


func _ask() -> void:
	hud.show_hint(("Tap the best part. Berries count" if _alone() else "%s: tap the best part. Berries count" % Seats.NAMES[turn]) if seats.human[turn] else "%s picks" % Seats.NAMES[turn], 99.0)


func _alone() -> bool:
	return seats.human.count(true) == 1


func take(part: int) -> bool:
	if phase != PICK or parts[part].seat >= 0:
		return false
	parts[part].seat = turn
	hud.play("tap", 1.0 + turn * 0.12)
	hud.buzz(12)
	if turn == cutter:
		phase = SHARE
		clock = 0.0
		for seat in Seats.COUNT:
			seats.light(seat, false)
		hud.show_hint("", 0.0)
		return true
	_on(Seats.next_seat(turn))
	if turn != cutter:
		_ask()
	else:
		hud.show_hint("%s get%s what is left" % ["You" if _alone() and turn == _first else Seats.NAMES[turn], "" if _alone() and turn == _first else "s"], 99.0)
	return true


func advance(delta: float) -> void:
	if phase == LOBBY:
		return
	clock += delta
	match phase:
		CUT:
			if not seats.human[turn] and clock >= THINK:
				if _plan.is_empty():
					_plan = _think_cut()
				cut = _plan.pop_front()
				phase = SHOW
				clock = 0.0
		SHOW:
			if clock >= 0.45:
				slice(cut[0], cut[1])
		PICK:
			if turn == cutter:
				if clock >= 0.5:
					for i in parts.size():
						if parts[i].seat < 0:
							take(i)
							break
			elif not seats.human[turn] and clock >= THINK:
				take(_think_pick())
		SHARE:
			# The parts go to their owners, then show what they were worth.
			for part: Dictionary in parts:
				part.off = part.off.lerp(_plate(part), 1.0 - exp(-6.0 * delta))
			if clock >= 1.0:
				phase = REST
				clock = 0.0
				for part: Dictionary in parts:
					seats.score(part.seat, part.worth)
				hud.play("good")
				var mine: Array = parts.filter(func(part: Dictionary) -> bool: return part.seat == cutter)
				hud.show_hint("%s cut and got %d" % ["You" if _alone() and cutter == _first else Seats.NAMES[cutter], mine[0].worth], 3.0)
		REST:
			if clock >= 2.6:
				if cakes >= Seats.COUNT:
					phase = LOBBY
					parts.clear()
					berries.clear()
					seats.finish()
				else:
					_new_cake(Seats.next_seat(cutter))


## How far a part moves towards the corner of its owner.
func _plate(part: Dictionary) -> Vector2:
	var way := Vector2(-1 if part.seat < 2 else 1, -1 if part.seat in [1, 2] else 1)
	return way * Vector2(176, 170) * 1.0 - middle(part.line) * 0.72


# --- The computer -----------------------------------------------------------

## Two or three cuts that leave parts as alike as it can see.
func _think_cut() -> Array:
	var wrong := lerpf(0.4, 0.05, seats.skill())
	var best := []
	var least := INF
	for i in 14:
		var here := Vector2(rng.randf_range(-60, 60), rng.randf_range(-60, 60))
		var turned := rng.randf() * PI
		var one := [here, here + Vector2.from_angle(turned) * 100.0]
		var two := [here, here + Vector2.from_angle(turned + PI / 2.0 + rng.randf_range(-0.3, 0.3)) * 100.0]
		var found := after(after([parts[0].line], one[0], one[1]), two[0], two[1])
		if found.size() != PARTS:
			continue
		# The cutter is left with the smallest, if the others look well.
		var small := INF
		for line: PackedVector2Array in found:
			small = minf(small, worth(line) * (1.0 + rng.randfn() * wrong))
		if -small < least:
			least = -small
			best = [one, two]
	return best if not best.is_empty() else [[Vector2.ZERO, Vector2(0, 100)], [Vector2.ZERO, Vector2(100, 0)]]


func _think_pick() -> int:
	var wrong := lerpf(0.34, 0.05, seats.skill())
	var best := -1
	var most := -INF
	for i in parts.size():
		var seen: float = parts[i].worth * (1.0 + rng.randfn() * wrong)
		if parts[i].seat < 0 and seen > most:
			most = seen
			best = i
	return best


# --- Input ------------------------------------------------------------------

func _process(delta: float) -> void:
	delta = minf(delta, 0.033)
	if seats.human[turn]:
		_keys(delta)
	advance(delta)
	refresh()


## Keys turn and shift the cut, or go from part to part; Space does it.
func _keys(delta: float) -> void:
	var now := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if phase == CUT and now != Vector2.ZERO:
		_keyed = true
		_angle += now.x * 1.3 * delta
		_off += now.y * 160.0 * delta
		var way := Vector2.from_angle(_angle)
		cut = [way.orthogonal() * -_off - way * 300.0, way.orthogonal() * -_off + way * 300.0]
	elif phase == PICK and turn != cutter and now != Vector2.ZERO and _pressed == Vector2.ZERO:
		_keyed = true
		var by := 1 if now.x + now.y > 0.0 else -1
		for i in parts.size():
			_over_part = posmod(_over_part + by, parts.size())
			if parts[_over_part].seat < 0:
				break
	_pressed = now


func _unhandled_input(event: InputEvent) -> void:
	if phase not in [CUT, PICK] or not seats.human[turn] or phase == PICK and turn == cutter:
		return
	if event is InputEventScreenTouch:
		var at := _on_cake(event.position)
		if event.pressed and _finger == -1:
			_finger = event.index
			_keyed = false
			if phase == CUT:
				cut = [at, at]
			else:
				_over_part = _part_at(at)
		elif not event.pressed and event.index == _finger:
			_finger = -1
			if phase == CUT:
				if cut.size() == 2 and cut[0].distance_to(cut[1]) > PULL:
					slice(cut[0], cut[1])
				cut = []
			elif _over_part >= 0 and _over_part == _part_at(at):
				take(_over_part)
			_over_part = -1
	elif event is InputEventScreenDrag and event.index == _finger:
		if phase == CUT and cut.size() == 2:
			cut[1] = _on_cake(event.position)
		elif phase == PICK:
			_over_part = _part_at(_on_cake(event.position))
	elif event.is_action_pressed("ui_accept") and _keyed:
		if phase == CUT and cut.size() == 2:
			slice(cut[0], cut[1])
		elif phase == PICK and _over_part >= 0:
			take(_over_part)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_finger = -1
		cut = [] if phase == CUT else cut
		_over_part = -1


func _part_at(at: Vector2) -> int:
	for i in parts.size():
		if parts[i].seat < 0 and Geometry2D.is_point_in_polygon(at - _gap(i), parts[i].line):
			return i
	return -1


func _on_cake(at: Vector2) -> Vector2:
	return (at - seats.field().get_center()) / _by()


func _by() -> float:
	var room := seats.field().size
	return minf(room.x / 660.0, room.y / 640.0)


# --- Drawing ----------------------------------------------------------------

func refresh() -> void:
	queue_redraw()


## Parts lie a little apart once the cake is cut.
func _gap(part: int) -> Vector2:
	if parts.size() < 2:
		return Vector2.ZERO
	return middle(parts[part].line).normalized() * 9.0 + parts[part].off


func _draw() -> void:
	if phase == LOBBY:
		return
	draw_set_transform(seats.field().get_center(), 0.0, Vector2(_by(), _by()))
	for i in parts.size():
		_draw_part(i)
	if cut.size() == 2 and cut[0].distance_to(cut[1]) > 4.0:
		var way: Vector2 = (cut[1] - cut[0]).normalized()
		var tone := Ui.ACCENT if cut[0].distance_to(cut[1]) > PULL else Ui.DIM
		draw_line(cut[0] - way * 700.0, cut[0] + way * 700.0, Color.BLACK, 16.0)
		draw_dashed_line(cut[0] - way * 330.0, cut[0] + way * 330.0, tone, 6.0, 18.0)
	draw_set_transform(Vector2.ZERO)


func _draw_part(i: int) -> void:
	var part: Dictionary = parts[i]
	var by := _gap(i)
	var line := PackedVector2Array()
	for at: Vector2 in part.line:
		line.append(at + by)
	var taken: bool = part.seat >= 0
	var chosen := i == _over_part
	draw_colored_polygon(line, Ui.ACCENT if chosen else Color(0.36, 0.36, 0.36) if taken else Color.WHITE)
	line.append(line[0])
	draw_polyline(line, Color.WHITE if taken else Color.BLACK, 5.0)
	for berry in berries:
		if Geometry2D.is_point_in_polygon(berry, part.line):
			Shapes.disc(self, berry + by, 17.0, Color.BLACK)
			Shapes.disc(self, berry + by, 11.0, Color.WHITE)
			Shapes.disc(self, berry + by + Vector2(3, -3), 4.0, Color.BLACK)
	if not taken:
		return
	var here := middle(part.line) + by
	Shapes.disc(self, here, 44.0, Color.BLACK)
	if phase == REST:
		draw_string(ThemeDB.fallback_font, here + Vector2(-44, 14), str(part.worth), HORIZONTAL_ALIGNMENT_CENTER, 88, 40)
	else:
		Seats.mark(self, part.seat, here, 25.0)
