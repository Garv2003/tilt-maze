extends Node2D
## Stand Guard: beetles walk down a garden path to your picnic. Four animals
## keep them off, each with a reach of its own shape: the cat all round, the
## frog in straight lines, the stork only far away, and the snail slows them
## down. There are never more than these four, so carry them where they are
## needed while the beetles pass.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Shapes := preload("res://shared/shapes.gd")

enum { CAT, FROG, STORK, SNAIL }
enum { PLAIN, ANT, BIG }

const FIELD := Vector2(664, 980)
const SIDE := 110.0
const SIZE := Vector2i(6, 8)
const FOOD := 8
const GARDEN := 3  # waves before the path changes
const LAND := 0.3  # seconds in the air
const SETTLE := 0.12  # and before a guard looks up again
const EVERY := [0.55, 1.0, 1.5, 0.0]  # seconds between two goes
const MIGHT := [1.0, 2.0, 1.0, 0.0]
const LONG := 3  # cells the frog's tongue reaches
const MUD := 0.45  # speed next to the snail
const NAMES := ["Cat: every cell around it", "Frog: straight lines, hits hard", "Stork: only far away, hits all", "Snail: slows beetles down"]
const REST := 2.0
const PAUSE := 5.5  # seconds between two groups

var rng := RandomNumberGenerator.new()
var hud := Hud.new()
var score := 0
var over := false
var time := 0.0
var wave := 1
var food := FOOD
var path: Array[Vector2i] = []  # cells in walking order
## Each {cell, from, move, wait, turn, held}; the place in the list is the kind.
var guards: Array[Dictionary] = []
var beetles: Array[Dictionary] = []  # {kind, far, life, all, hurt}
var berry := Vector2i(-1, -1)
var chosen := -1
var cursor := Vector2i(2, 4)
var show_cursor := false

var _garden := Node2D.new()
var _free: Array[Vector2i] = []  # cells beside the path
var _line := PackedVector2Array()  # the path from edge to picnic
var _long := 0.0
var _plan: Array[int] = []
var _next := 0.0
var _rest := 0.0
var _row := 0  # chased off since the last bite
var _clean := true  # nothing eaten in this wave
var _berry_in := 0.0
var _berry_left := 0.0
var _hits: Array = []  # {kind, from, to, left}
var _gone: Array = []  # beetles turned over {at, kind, left}
var _signs: Array = []
var _finger := -1
var _point := Vector2.ZERO
var _dragging := false
var _moved := false
var _bite := 0.0
var _font: Font


func _ready() -> void:
	hud.setup(self, "stand_guard", "STAND GUARD", "DRAG THE ANIMALS NEXT TO THE PATH")
	Shapes.prepare(self)
	Shapes.prepare(_garden)
	_garden.show_behind_parent = true
	_garden.draw.connect(_draw_garden)
	add_child(_garden)
	get_viewport().size_changed.connect(_garden.queue_redraw)
	_font = hud.title.get_theme_font(&"font")
	restart()


func restart() -> void:
	score = 0
	over = false
	time = 0.0
	wave = 1
	food = FOOD
	_row = 0
	beetles.clear()
	_hits.clear()
	_gone.clear()
	_signs.clear()
	chosen = -1
	_finger = -1
	_dragging = false
	_moved = false
	_bite = 0.0
	berry = Vector2i(-1, -1)
	_make_path()
	guards.clear()
	var free := _grass()
	for i in 4:
		var cell: Vector2i = free[free.size() - 1 - i]
		guards.append({"cell": cell, "from": middle(cell), "move": 0.0, "wait": 0.0, "turn": 0.0})
	_look_round()
	_make_wave()
	_next = 2.5
	hud.score(0)
	hud.show_hint("DRAG THE ANIMALS NEXT TO THE PATH", 9999.0)
	refresh()


static func middle(cell: Vector2i) -> Vector2:
	return Vector2(cell.x * SIDE + SIDE / 2.0 + 2.0, cell.y * SIDE + SIDE / 2.0)


## Down two rows, then a good way to one side, four times.
func _make_path() -> void:
	path.clear()
	var column := rng.randi_range(0, SIZE.x - 1)
	for row in range(0, SIZE.y, 2):
		var to := column
		while absi(to - column) < 2:
			to = rng.randi_range(0, SIZE.x - 1)
		while column != to:
			path.append(Vector2i(column, row))
			column += signi(to - column)
		path.append(Vector2i(column, row))
		path.append(Vector2i(column, row + 1))
	_free.clear()
	for y in SIZE.y:
		for x in SIZE.x:
			if not Vector2i(x, y) in path:
				_free.append(Vector2i(x, y))
	_line.clear()
	_line.append(middle(path[0]) - Vector2(0, SIDE))
	for cell in path:
		_line.append(middle(cell))
	_line.append(middle(path[-1]) + Vector2(0, SIDE * 0.75))
	_long = (_line.size() - 1) * SIDE - SIDE * 0.25
	_garden.queue_redraw()


func _grass() -> Array[Vector2i]:
	return _free


func spot(far: float) -> Vector2:
	var part := clampf(far / SIDE, 0.0, _line.size() - 1.001)
	return _line[int(part)].lerp(_line[int(part) + 1], fmod(part, 1.0)) if int(part) < _line.size() - 2 else _line[-2] + Vector2(0, fmod(part, 1.0) * SIDE)


## The path cell at this distance, or (-1, -1) off the board.
func cell_of(far: float) -> Vector2i:
	var i := roundi(far / SIDE) - 1
	return path[i] if i >= 0 and i < path.size() else Vector2i(-1, -1)


func pace(kind: int) -> float:
	return [98.0, 158.0, 70.0][kind] * minf(0.95 + wave * 0.05, 2.0)


func life(kind: int) -> float:
	return roundf([2.0, 1.0, 9.0][kind] * (1.0 + (wave - 1) * 0.6 + (wave - 1) * (wave - 1) * 0.12))


func _make_wave() -> void:
	_plan.clear()
	for i in group() * mini(1 + (wave + 1) / 2, 3) - wave / 3:
		_plan.append(ANT if wave >= 2 and rng.randf() < 0.28 else PLAIN)
	for i in wave / 3:
		_plan.insert(rng.randi_range(_plan.size() / 2, _plan.size()), BIG)
	_next = 0.0
	_clean = true
	_berry_in = rng.randf_range(5.0, 8.0)


## Beetles come in tight groups, so a guard has nothing to do once a group is
## past, unless somebody carries it ahead.
func group() -> int:
	return 4 + wave


func gap() -> float:
	return PAUSE if _plan.size() % group() == 0 else 0.5


## Whether a guard of this kind standing on `from` reaches the other cell.
static func reaches(kind: int, from: Vector2i, to: Vector2i) -> bool:
	var by := (to - from).abs()
	var far := maxi(by.x, by.y)
	match kind:
		FROG:
			return mini(by.x, by.y) == 0 and far >= 1 and far <= LONG
		STORK:
			return far == 2
	return far == 1


## The steps of the path that each guard reaches from where it stands.
func _look_round() -> void:
	for kind in guards.size():
		var held := PackedByteArray()
		held.resize(path.size() + 3)
		for i in path.size():
			held[i + 1] = int(reaches(kind, guards[kind].cell, path[i]))
		guards[kind].held = held


## Carries a guard to a cell. Two guards change places.
func send(kind: int, cell: Vector2i) -> bool:
	if over or kind < 0 or cell == guards[kind].cell:
		return false
	if cell in path or not Rect2i(Vector2i.ZERO, SIZE).has_point(cell):
		hud.play("hit", 1.3)
		hud.show_hint("Animals stand on the grass, not on the path", 3.0)
		return false
	for other in guards:
		if other.cell == cell:
			_fly(other, guards[kind].cell)
	_fly(guards[kind], cell)
	_look_round()
	if not _moved:
		_moved = true
		hud.show_hint(NAMES[kind], 5.0)
	hud.play("whoosh", 1.2)
	hud.buzz()
	return true


func _fly(guard: Dictionary, cell: Vector2i) -> void:
	guard.from = guard_at(guard)
	guard.cell = cell
	guard.move = LAND
	guard.wait = LAND + SETTLE


func guard_at(guard: Dictionary) -> Vector2:
	var part: float = guard.move / LAND
	return middle(guard.cell).lerp(guard.from, part * part)


func advance(delta: float) -> void:
	if over:
		return
	time += delta
	_bite = maxf(0.0, _bite - delta)
	for list: Array in [_hits, _gone, _signs]:
		for i in range(list.size() - 1, -1, -1):
			list[i].left -= delta
			if list[i].left <= 0.0:
				list.remove_at(i)
	if _rest > 0.0:
		_rest -= delta
		if _rest <= 0.0:
			_make_wave()
	elif not _plan.is_empty():
		_next -= delta
		if _next <= 0.0:
			var kind: int = _plan.pop_front()
			_next = gap() * rng.randf_range(0.85, 1.15)
			beetles.append({"kind": kind, "far": 0.0, "life": life(kind), "all": life(kind), "hurt": 0.0, "side": [0.0, 17.0, -17.0][_plan.size() % 3] if kind != BIG else 0.0})
	_walk(delta)
	if over:
		return
	for kind in guards.size():
		_guard(kind, delta)
	_look_for_berry(delta)
	if _rest <= 0.0 and _plan.is_empty() and beetles.is_empty():
		_wave_done()


func _walk(delta: float) -> void:
	var snail := guards[SNAIL]
	for i in range(beetles.size() - 1, -1, -1):
		var one := beetles[i]
		one.hurt = maxf(0.0, one.hurt - delta)
		var slow: bool = snail.wait <= 0.0 and snail.held[roundi(one.far / SIDE)] == 1
		one.far += pace(one.kind) * (MUD if slow else 1.0) * delta
		if one.far >= _long:
			beetles.remove_at(i)
			_eat(2 if one.kind == BIG else 1)
			if over:
				return


func _eat(much: int) -> void:
	food = maxi(0, food - much)
	_clean = false
	_row = 0
	_bite = 0.5
	hud.play("hit", 0.8)
	hud.shake(8)
	hud.buzz(30)
	if food == 0:
		over = true
		hud.finish(score)
		return
	hud.show_hint("%d piece%s of the picnic left" % [food, "" if food == 1 else "s"], 3.0)


## Always the beetle nearest to the picnic. The stork takes all it can reach.
func _guard(kind: int, delta: float) -> void:
	var guard := guards[kind]
	guard.move = maxf(0.0, guard.move - delta)
	guard.wait = maxf(0.0, guard.wait - delta)
	guard.turn = maxf(0.0, guard.turn - delta)
	if guard.wait > 0.0 or kind == SNAIL:
		return
	var found: Array[Dictionary] = []
	var held: PackedByteArray = guard.held
	for one in beetles:
		if held[roundi(one.far / SIDE)] == 1:
			if kind == STORK or found.is_empty():
				found.append(one)
			elif one.far > found[0].far:
				found[0] = one
	if found.is_empty():
		return
	guard.wait = EVERY[kind]
	guard.turn = 0.18
	hud.play("tick", [1.2, 0.8, 1.0][kind])
	for one in found:
		_hits.append({"kind": kind, "from": middle(guard.cell), "to": spot(one.far), "left": 0.16})
		one.life -= MIGHT[kind]
		one.hurt = 0.12
		if one.life <= 0.0:
			_chase_off(one)


func _chase_off(one: Dictionary) -> void:
	beetles.erase(one)
	var got: int = [1, 1, 6][one.kind]
	_row += 1
	if _row % 5 == 0:
		got += 3
		hud.play("good", 0.9 + 0.05 * minf(_row / 5, 10))
		_say(spot(one.far), "%d in a row +%d" % [_row, got])
	score += got
	hud.score(score)
	hud.play("great" if one.kind == BIG else "tap", 1.0 + 0.04 * (score % 8))
	_gone.append({"at": spot(one.far), "kind": one.kind, "left": 0.4})
	if one.kind == BIG:
		if _row % 5 != 0:
			_say(spot(one.far), "+%d" % got)
		hud.burst(to_screen(spot(one.far)), Ui.ACCENT, 18)


## Berries lie on the grass for a guard who can be spared.
func _look_for_berry(delta: float) -> void:
	if berry.x >= 0:
		_berry_left -= delta
		for guard in guards:
			if guard.cell == berry and guard.move <= 0.0:
				var got := 4 + wave
				score += got
				hud.score(score)
				hud.play("good", 1.2)
				hud.burst(to_screen(middle(berry)), Ui.ACCENT, 14)
				_say(middle(berry) - Vector2(0, 40), "+%d" % got)
				berry = Vector2i(-1, -1)
				return
		if _berry_left <= 0.0:
			berry = Vector2i(-1, -1)
	elif _rest <= 0.0:
		_berry_in -= delta
		if _berry_in <= 0.0:
			_berry_in = rng.randf_range(9.0, 13.0)
			var free := _grass().filter(func(cell: Vector2i) -> bool: return guards.all(func(guard: Dictionary) -> bool: return guard.cell != cell))
			berry = free[rng.randi_range(0, free.size() - 1)]
			_berry_left = 7.0
			hud.play("tick", 1.5)
			if wave <= 2:
				hud.show_hint("A berry! Carry an animal there to pick it", 5.0)


func _wave_done() -> void:
	var got := wave * 4 if _clean else 0
	score += got
	hud.score(score)
	wave += 1
	_rest = REST
	hud.play("great" if _clean else "good", 1.0)
	var said := "Nothing eaten +%d. " % got if _clean else ""
	if (wave - 1) % GARDEN == 0:
		_make_path()
		berry = Vector2i(-1, -1)
		chosen = -1
		_dragging = false
		food = mini(FOOD, food + 1)
		_rest = REST + 2.0
		_leave_path()
		said = "A new garden! "
	hud.show_hint("%sWave %d" % [said, wave], 4.0)


## Guards the new path runs over step aside to the nearest free grass.
func _leave_path() -> void:
	for guard in guards:
		if not guard.cell in path:
			continue
		var best := Vector2i(-1, -1)
		for cell in _grass():
			if guards.all(func(other: Dictionary) -> bool: return other.cell != cell):
				if best.x < 0 or cell.distance_squared_to(guard.cell) < best.distance_squared_to(guard.cell):
					best = cell
		_fly(guard, best)
	_look_round()


func _say(at: Vector2, text: String) -> void:
	_signs.append({"at": at, "text": text, "left": 0.9})


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	queue_redraw()


func cell_at(point: Vector2) -> Vector2i:
	return Vector2i((point / SIDE).floor())


func guard_on(cell: Vector2i) -> int:
	for i in guards.size():
		if guards[i].cell == cell:
			return i
	return -1


## Drag an animal, or tap it and then a cell.
func press(point: Vector2) -> void:
	_point = point
	var cell := cell_at(point)
	var here := guard_on(cell)
	if here >= 0:
		if chosen == here:
			chosen = -1
			return
		chosen = here
		_dragging = true
		hud.play("tick", 1.1)
		hud.show_hint(NAMES[here], 3.0)
	elif chosen >= 0:
		send(chosen, cell)
		chosen = -1


func release(point: Vector2) -> void:
	if not _dragging:
		return
	_dragging = false
	var cell := cell_at(point)
	if chosen >= 0 and cell != guards[chosen].cell:
		send(chosen, cell)
		chosen = -1


func _unhandled_input(event: InputEvent) -> void:
	if over:
		return
	if event is InputEventScreenTouch:
		show_cursor = false
		if event.pressed and _finger == -1:
			_finger = event.index
			press(_to_field(event.position))
		elif not event.pressed and event.index == _finger:
			_finger = -1
			release(_to_field(event.position))
	elif event is InputEventScreenDrag and event.index == _finger:
		_point = _to_field(event.position)
	elif event.is_action_pressed("ui_accept"):
		show_cursor = true
		_dragging = false
		if chosen < 0:
			chosen = guard_on(cursor)
			if chosen >= 0:
				hud.play("tick", 1.1)
				hud.show_hint(NAMES[chosen], 3.0)
		else:
			send(chosen, cursor)
			chosen = -1
	elif event is InputEventKey and event.pressed and event.keycode >= KEY_1 and event.keycode <= KEY_4:
		show_cursor = true
		chosen = event.keycode - KEY_1
		hud.show_hint(NAMES[chosen], 3.0)
	else:
		for way: String in ["ui_left", "ui_right", "ui_up", "ui_down"]:
			if event.is_action_pressed(way, true):
				show_cursor = true
				cursor = (cursor + {"ui_left": Vector2i.LEFT, "ui_right": Vector2i.RIGHT, "ui_up": Vector2i.UP, "ui_down": Vector2i.DOWN}[way] + SIZE) % SIZE


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_finger = -1
		if _dragging:
			_dragging = false
			chosen = -1


func _by() -> float:
	return hud.fit(FIELD).size.x / FIELD.x


func to_screen(at: Vector2) -> Vector2:
	return hud.fit(FIELD).position + at * _by()


func _to_field(point: Vector2) -> Vector2:
	return (point - hud.fit(FIELD).position) / _by()


## The path and the grass, drawn again only for a new garden.
func _draw_garden() -> void:
	_garden.draw_set_transform(hud.fit(FIELD).position, 0.0, Vector2(_by(), _by()))
	for cell in _grass():
		var at := middle(cell)
		for i in 3:
			var foot := at + Vector2((i - 1) * 9.0, 12.0)
			_garden.draw_line(foot, foot + Vector2((i - 1) * 5.0, -15.0 - 5.0 * (i % 2)), Color(0.3, 0.3, 0.3), 4.0)
	var stone := Color(0.25, 0.25, 0.25)
	var before := _line[0] + Vector2(0, SIDE * 0.35)
	for i in range(1, _line.size()):
		var box := Rect2(before, Vector2.ZERO).expand(_line[i]).grow(38.0)
		_garden.draw_rect(box, stone)
		before = _line[i]
	var pebble := PackedVector2Array()
	for i in range(1, _line.size() - 1):
		for k in 2:
			var at := _line[i] + Vector2(((i * 37 + k * 53) % 50) - 25, ((i * 61 + k * 29) % 50) - 25)
			pebble.append(at)
			pebble.append(at + Vector2(9, 0))
	_garden.draw_multiline(pebble, Color(0.42, 0.42, 0.42), 5.0)
	# The picnic cloth.
	for i in 24:
		_garden.draw_rect(Rect2(i * FIELD.x / 24.0, 898 + (i % 2) * 41, FIELD.x / 24.0, 41), Color(0.42, 0.42, 0.42))
		_garden.draw_rect(Rect2(i * FIELD.x / 24.0, 898 + (1 - i % 2) * 41, FIELD.x / 24.0, 41), Color(0.16, 0.16, 0.16))


func _draw() -> void:
	draw_set_transform(hud.fit(FIELD).position, 0.0, Vector2(_by(), _by()))
	_draw_reach()
	for i in FOOD:
		var at := Vector2(FIELD.x / 16.0 * (i * 2 + 1), 944.0)
		if i < food:
			_draw_cake(at + Vector2(sin(_bite * 60.0) * _bite * 12.0, 0))
	if berry.x >= 0 and (_berry_left > 2.0 or fmod(_berry_left, 0.3) > 0.1):
		_draw_berry(middle(berry))
	for one in _gone:
		_draw_beetle(one.at, Vector2.UP, one.kind, one.left / 0.4, Color(0.6, 0.6, 0.6), 0.0)
	for one in beetles:
		if one.far > SIDE * 0.55:
			var at := spot(one.far)
			var way := (spot(one.far + 14.0) - spot(one.far - 14.0)).normalized()
			at += way.orthogonal() * one.side
			_draw_beetle(at, way, one.kind, 1.0, Color.WHITE if one.hurt <= 0.0 else Color(0.5, 0.5, 0.5), one.far)
			if one.life < one.all:
				draw_rect(Rect2(at.x - 26, at.y - 46, 52, 11), Color.BLACK)
				draw_rect(Rect2(at.x - 23, at.y - 43, 46.0 * one.life / one.all, 5), Color.WHITE)
	for hit in _hits:
		_draw_hit(hit)
	for kind in guards.size():
		if not (_dragging and kind == chosen):
			var guard := guards[kind]
			var lift: float = sin(guard.move / LAND * PI) * 26.0
			_draw_guard(kind, guard_at(guard) - Vector2(0, lift), 1.0 + guard.turn * 0.7)
	if _dragging and chosen >= 0:
		_draw_guard(chosen, _point - Vector2(0, 30), 1.12)
	if not _moved and not _dragging:
		_draw_first_move()
	for sign in _signs:
		var at := Vector2(clampf(sign.at.x - 150.0, 0.0, FIELD.x - 300.0), sign.at.y - 20.0 - (0.9 - sign.left) * 40.0)
		var big := 44 if sign.text.length() < 5 else 34
		draw_string_outline(_font, at, sign.text, HORIZONTAL_ALIGNMENT_CENTER, 300, big, 12, Color.BLACK)
		draw_string(_font, at, sign.text, HORIZONTAL_ALIGNMENT_CENTER, 300, big, Ui.ACCENT)
	if show_cursor:
		draw_rect(Rect2(Vector2(cursor) * SIDE + Vector2(6, 4), Vector2(SIDE - 8, SIDE - 8)), Ui.ACCENT, false, 6.0)
	draw_set_transform(Vector2.ZERO)


## Cells the chosen animal reaches from where it is held.
func _draw_reach() -> void:
	if chosen < 0:
		return
	var from: Vector2i = guards[chosen].cell
	if show_cursor:
		from = cursor
	elif _dragging:
		from = cell_at(_point)
	var good := Rect2i(Vector2i.ZERO, SIZE).has_point(from) and not from in path
	if good:
		draw_rect(Rect2(Vector2(from) * SIDE + Vector2(7, 5), Vector2(SIDE - 10, SIDE - 10)), Ui.ACCENT, false, 5.0)
	for y in SIZE.y:
		for x in SIZE.x:
			var cell := Vector2i(x, y)
			if good and reaches(chosen, from, cell):
				if cell in path:
					draw_rect(Rect2(middle(cell) - Vector2(38, 38), Vector2(76, 76)), Ui.ACCENT, false, 7.0)
				else:
					Shapes.disc(self, middle(cell), 9.0, Ui.ACCENT)


func _draw_first_move() -> void:
	var from := guard_at(guards[CAT])
	var best := Vector2i.ZERO
	var most := -1
	for cell in _grass():
		var many := path.filter(func(step: Vector2i) -> bool: return reaches(CAT, cell, step)).size()
		if many > most and cell.y > 2 and cell != guards[CAT].cell:
			most = many
			best = cell
	draw_dashed_line(from, middle(best), Ui.ACCENT, 6.0, 18.0)
	Shapes.ring(self, middle(best), 44.0, 0.12, Ui.ACCENT)
	Shapes.disc(self, from.lerp(middle(best), fmod(time / 1.4, 1.0)), 17.0, Ui.ACCENT)


func _draw_hit(hit: Dictionary) -> void:
	match hit.kind:
		CAT:
			for i in 3:
				var at: Vector2 = hit.to + Vector2((i - 1) * 15.0, 0)
				draw_line(at + Vector2(9, -26), at + Vector2(-9, 26), Ui.ACCENT, 6.0)
		FROG:
			draw_line(hit.from, hit.to, Color.BLACK, 20.0)
			draw_line(hit.from, hit.to, Ui.ACCENT, 11.0)
			Shapes.disc(self, hit.to, 15.0, Ui.ACCENT)
		STORK:
			var way: Vector2 = (hit.to - hit.from).normalized()
			var side := way.orthogonal() * 13.0
			draw_primitive(PackedVector2Array([hit.from + side, hit.to, hit.from - side]), PackedColorArray([Ui.ACCENT, Ui.ACCENT, Ui.ACCENT]), PackedVector2Array())


func _three(a: Vector2, b: Vector2, c: Vector2, color: Color) -> void:
	draw_primitive(PackedVector2Array([a, b, c]), PackedColorArray([color, color, color]), PackedVector2Array())


func _draw_guard(kind: int, at: Vector2, size: float) -> void:
	var ink := Ui.ACCENT
	Shapes.disc(self, at, 47.0 * size, Color.BLACK)
	match kind:
		CAT:
			for way: float in [-1.0, 1.0]:
				_three(at + Vector2(way * 34, -42) * size, at + Vector2(way * 36, -2) * size, at + Vector2(way * 5, -26) * size, ink)
			Shapes.disc(self, at + Vector2(0, 4) * size, 35.0 * size, ink)
			for way: float in [-1.0, 1.0]:
				Shapes.disc(self, at + Vector2(way * 13, -2) * size, 5.5 * size, Color.BLACK)
				for turn: float in [-5.0, 5.0]:
					draw_line(at + Vector2(way * 14, 14 + turn * 0.4) * size, at + Vector2(way * 33, 13 + turn) * size, Color.BLACK, 3.0)
			_three(at + Vector2(-6, 9) * size, at + Vector2(6, 9) * size, at + Vector2(0, 17) * size, Color.BLACK)
		FROG:
			for way: float in [-1.0, 1.0]:
				Shapes.disc(self, at + Vector2(way * 22, -20) * size, 17.0 * size, ink)
			Shapes.bar(self, Rect2(at + Vector2(-42, -16) * size, Vector2(84, 50) * size), 24.0 * size, ink)
			for way: float in [-1.0, 1.0]:
				Shapes.disc(self, at + Vector2(way * 22, -21) * size, 9.0 * size, Color.BLACK)
			draw_line(at + Vector2(-27, 12) * size, at + Vector2(27, 12) * size, Color.BLACK, 5.0)
		STORK:
			Shapes.bar(self, Rect2(at + Vector2(-34, 2) * size, Vector2(54, 28) * size), 13.0 * size, ink)
			draw_line(at + Vector2(12, 12) * size, at + Vector2(6, -28) * size, ink, 11.0 * size)
			Shapes.disc(self, at + Vector2(6, -30) * size, 13.0 * size, ink)
			_three(at + Vector2(14, -38) * size, at + Vector2(46, -24) * size, at + Vector2(14, -23) * size, ink)
			Shapes.disc(self, at + Vector2(8, -32) * size, 3.6 * size, Color.BLACK)
			for x: float in [-14.0, 2.0]:
				draw_line(at + Vector2(x, 28) * size, at + Vector2(x, 45) * size, ink, 5.0)
		SNAIL:
			Shapes.bar(self, Rect2(at + Vector2(-42, 18) * size, Vector2(82, 17) * size), 8.0 * size, ink)
			draw_line(at + Vector2(32, 26) * size, at + Vector2(34, -6) * size, ink, 10.0 * size)
			for way: float in [-6.0, 6.0]:
				draw_line(at + Vector2(34, -4) * size, at + Vector2(34 + way, -22) * size, ink, 4.0)
			Shapes.disc(self, at + Vector2(-8, -4) * size, 29.0 * size, ink)
			Shapes.ring(self, at + Vector2(-8, -4) * size, 21.0 * size, 0.25, Color.BLACK)
			Shapes.disc(self, at + Vector2(-8, -4) * size, 8.0 * size, Color.BLACK)


## A round beetle with a split back, a thin ant in three parts, or a big one
## with a horn.
func _draw_beetle(at: Vector2, way: Vector2, kind: int, size: float, color: Color, walked: float) -> void:
	var side := way.orthogonal()
	var body: float = [21.0, 12.0, 33.0][kind] * size
	var swing := sin(walked * 0.16) * 0.35
	for i in 3:
		var foot := side.rotated((i - 1) * 0.55 + swing * (1 - 2 * (i % 2))) * body * 1.6
		var root := at + way * (i - 1) * body * -0.5
		draw_line(root - foot, root + foot, color, 4.0 if kind != BIG else 6.0)
	Shapes.disc(self, at + way * body * 0.95, body * 0.62, Color.BLACK)
	Shapes.disc(self, at + way * body * 0.95, body * 0.5, color)
	if kind == ANT:
		Shapes.disc(self, at - way * body * 1.25, body * 0.95, color)
		Shapes.disc(self, at, body * 0.65, color)
		return
	Shapes.disc(self, at, body + 3.0, Color.BLACK)
	Shapes.disc(self, at, body, color)
	draw_line(at + way * body * 0.8, at - way * body, Color.BLACK, 4.0)
	if kind == BIG:
		var nose := at + way * body * 1.3
		_three(nose - side * 9.0, nose + way * 22.0 * size, nose + side * 9.0, color)
		for turn: float in [-1.0, 1.0]:
			Shapes.disc(self, at + side * turn * body * 0.5, 6.0 * size, Color.BLACK)


func _draw_cake(at: Vector2) -> void:
	Shapes.disc(self, at, 37.0, Color.BLACK)
	draw_primitive(PackedVector2Array([at + Vector2(-27, -8), at + Vector2(27, -14), at + Vector2(27, 20), at + Vector2(-27, 20)]), PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]), PackedVector2Array())
	draw_line(at + Vector2(-27, 6), at + Vector2(27, 4), Color.BLACK, 5.0)
	Shapes.disc(self, at + Vector2(12, -19), 8.0, Color.WHITE)


func _draw_berry(at: Vector2) -> void:
	var bob := Vector2(0, sin(time * 7.0) * 4.0)
	draw_line(at + bob + Vector2(-13, 8), at + bob + Vector2(4, -26), Ui.ACCENT, 5.0)
	draw_line(at + bob + Vector2(15, 10), at + bob + Vector2(4, -26), Ui.ACCENT, 5.0)
	Shapes.disc(self, at + bob + Vector2(-14, 12), 14.0, Ui.ACCENT)
	Shapes.disc(self, at + bob + Vector2(15, 14), 14.0, Ui.ACCENT)
