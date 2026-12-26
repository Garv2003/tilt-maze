extends Node2D
## Bus Queue: tap somebody who can walk out of the crowd. They board when their
## sign is on the bus that waits, otherwise they sit on the bench until their
## own bus comes. The bench has five seats.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Shapes := preload("res://shared/shapes.gd")
const Save := preload("res://shared/save.gd")
const GridInput := preload("res://shared/grid_input.gd")
const Signs := preload("res://shared/signs.gd")
const Crowd := preload("res://games/bus_queue/crowd.gd")

const HINT := "FILL THE BUS WITH ITS OWN SIGN"
const BAR := 96.0
const WALK := 1500.0  # units a second
const DRIVE := 0.34

var level := 1
var size := Vector2i.ONE
var cells := PackedInt32Array()
var buses: Array[int] = []
var bus := 0
var aboard := 0
var bench: Array[int] = []  # signs, -1 for a free seat
var stuck := false
var won := false
var answer: Array[int] = []
var hinted := false

var hud := Hud.new()

var _free: Array[int] = []
var _trail: Array = []  # what undo goes back to
var _good := 0  # moves so far that follow the answer
var _walkers: Array = []  # {sign, at, path, bus or seat}
var _shown := 0  # the bus on screen; it waits for those still walking
var _seated := 0  # people seen inside it
var _drive := 0.0  # above 0 while one bus leaves and the next comes
var _no := -1  # who shakes their head
var _no_for := 0.0
var _ending := -1.0
var _seen := []
var _moving := true
var _crowd := Node2D.new()
var _grid := GridInput.new()
var _undo := _make_button("Undo", undo)
var _hint := _make_button("Hint", hint)
var _reset := _make_button("Start over", restart)
var _font: Font


func _ready() -> void:
	Shapes.prepare(self)
	Shapes.prepare(_crowd)
	_crowd.show_behind_parent = true
	_crowd.draw.connect(_draw_crowd)
	add_child(_crowd)
	hud.setup(self, "bus_queue", "BUS QUEUE", HINT)
	hud.next.connect(func() -> void: deal(level + 1))
	_font = hud.title.get_theme_font(&"font")
	_grid.tapped.connect(func(at: Vector2i) -> void: tap(at.y * size.x + at.x))
	add_child(_grid)
	deal(Save.best("bus_queue") + 1)
	refresh()


func restart() -> void:
	deal(level)


func deal(number: int) -> void:
	level = number
	var board := Crowd.make(level)
	size = board.size
	cells = board.cells
	buses = board.buses
	answer = board.answer
	bus = 0
	aboard = 0
	bench.assign([-1, -1, -1, -1, -1])
	won = false
	_trail.clear()
	_good = 0
	hinted = false
	_ending = -1.0
	_grid.cells = size
	_grid.cursor = Vector2i(size.x / 2, 0)
	hud.title.text = "LEVEL %d" % level
	hud.show_hint(HINT if level <= 2 else "OTHERS WAIT ON THE BENCH" if level <= 4 else "", 9999.0)
	_settled()


## After undo or a new board: nobody walks and the bus is where it should be.
func _settled() -> void:
	stuck = false
	_walkers.clear()
	_shown = bus
	_seated = aboard
	_drive = 0.0
	_changed()


func _changed() -> void:
	_free = Crowd.reachable(cells, size)
	var left := buses.size() - bus
	hud.message.text = "%d bus%s" % [left, "" if left == 1 else "es"]
	_crowd.queue_redraw()
	_moving = true


func undo() -> void:
	if won or _trail.is_empty():
		return
	var was: Array = _trail.pop_back()
	_good = mini(_good, _trail.size())
	cells = was[0]
	bench.assign(was[1])
	bus = was[2]
	aboard = was[3]
	hud.play("tick", 0.8)
	hud.show_hint("", 0.0)
	_settled()


## Makes the next move of the kept answer. Off that way it first goes back to
## the last move that was on it.
func hint() -> void:
	if won:
		return
	hinted = true
	if _good == _trail.size():
		tap(answer[_good])
		return
	while _trail.size() > _good:
		undo()
	hud.show_hint("BACK ON TRACK. HINT SHOWS THE NEXT MOVE", 4.0)


## Sends somebody off. False when they have to stay.
func tap(cell: int) -> bool:
	if won or cells[cell] < 0:
		return false
	var sign := cells[cell]
	var seat := bench.find(-1)
	if not cell in _free or (sign != buses[bus] and seat < 0):
		_no = cell
		_no_for = 0.3
		hud.play("hit", 1.3)
		hud.buzz()
		hud.show_hint("Somebody is in the way" if not cell in _free else "No seat is free", 2.0)
		return false
	if _good == _trail.size() and answer[_good] == cell:
		_good += 1
	_trail.append([cells.duplicate(), bench.duplicate(), bus, aboard])
	var path := PackedVector2Array()
	for step in Crowd.way_out(cell, Crowd.walkable(cells, size), size):
		path.append(_grid.cell_rect(Vector2i(step % size.x, step / size.x)).get_center())
	path.append(Vector2(path[-1].x, _grid.rect.position.y - 14.0))
	var walker := {"sign": sign, "at": path[0], "path": path, "bus": -1, "seat": -1}
	_walkers.append(walker)
	cells[cell] = Crowd.EMPTY
	if sign == buses[bus]:
		_board(walker)
		hud.play("tap", 0.9 + aboard * 0.2)
	else:
		bench[seat] = sign
		walker.seat = seat
		walker.path.append(_seat_at(seat))
		hud.play("tick", 0.8)
	hud.buzz()
	_next_bus()
	_changed()
	_look_if_stuck()
	return true


func _board(walker: Dictionary) -> void:
	walker.seat = -1
	walker.bus = bus
	walker.path.append(_door())
	aboard += 1


## A full bus leaves, and those on the bench board the next by themselves.
func _next_bus() -> void:
	while aboard == Crowd.SEATS:
		if bus == buses.size() - 1:
			won = true
			return
		bus += 1
		aboard = 0
		for seat in bench.size():
			if bench[seat] == buses[bus] and aboard < Crowd.SEATS:
				bench[seat] = -1
				var walker := {}
				for other in _walkers:
					if other.seat == seat:
						walker = other
				if walker.is_empty():
					walker = {"sign": buses[bus], "at": _seat_at(seat), "path": PackedVector2Array(), "bus": -1, "seat": -1}
					_walkers.append(walker)
				_board(walker)


func _look_if_stuck() -> void:
	if won or -1 in bench:
		return
	for cell in _free:
		if cells[cell] == buses[bus]:
			return
	stuck = true
	hud.play("bad")
	hud.buzz(40)
	hud.show_hint("The bench is full. Undo or start over", 9999.0)


func advance(delta: float) -> void:
	if _no_for > 0.0:
		_no_for -= delta
		if _no_for <= 0.0:
			_no = -1
		_crowd.queue_redraw()
	if _drive > 0.0:
		_moving = true
		_drive -= delta
		if _drive <= DRIVE / 2.0 and _seated > 0:
			_seated = 0
			_shown += 1
	var waiting := false
	for i in range(_walkers.size() - 1, -1, -1):
		var walker: Dictionary = _walkers[i]
		_moving = true
		var far := WALK * delta
		while far > 0.0 and not walker.path.is_empty():
			# The last step into a bus waits until that bus is there.
			if walker.path.size() == 1 and walker.bus >= 0 and (walker.bus != _shown or _drive > 0.0):
				break
			var gap: float = walker.at.distance_to(walker.path[0])
			walker.at = walker.at.move_toward(walker.path[0], far)
			far -= gap
			if far >= 0.0:
				walker.path.remove_at(0)
		if not walker.path.is_empty():
			continue
		if walker.bus < 0:
			hud.play("tick", 0.7)
			_walkers.remove_at(i)
			continue
		_walkers.remove_at(i)
		_seated += 1
		if _seated == Crowd.SEATS:
			_leave()
	if _ending > 0.0:
		_ending -= delta
		_moving = true
		if _ending <= 0.0:
			hud.cleared(level, "SOLVED WITH HINTS" if hinted else "ALL ABOARD", "%d people on their way" % (buses.size() * Crowd.SEATS))


func _leave() -> void:
	var last := _shown == buses.size() - 1
	hud.play("great" if last else "good", 0.9 + (_shown % 6) * 0.08)
	hud.buzz(20)
	hud.burst(_bus_box().get_center(), Ui.ACCENT, 24 if last else 12)
	if last:
		_ending = 0.6
	_drive = DRIVE


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	var room := hud.area()
	var third := (minf(room.size.x, 700.0) - 28.0) / 3.0
	for i in 3:
		var button: Button = [_undo, _hint, _reset][i]
		button.size = Vector2(third, BAR)
		button.position = Vector2(room.get_center().x + (i - 1.5) * (third + 14.0) + 7.0, room.end.y - BAR)
	var crowd := Rect2(room.position.x, room.position.y + 290.0, room.size.x, room.size.y - 290.0 - BAR - 20.0)
	var side := minf(minf(crowd.size.x / size.x, crowd.size.y / size.y), 124.0)
	var rect := Rect2(crowd.get_center().x - side * size.x / 2.0, crowd.position.y, side * size.x, side * size.y)
	var now := [rect, _grid.cursor, _grid.show_cursor]
	if now != _seen:
		if not _seen.is_empty() and _seen[0] != rect:
			_walkers = _walkers.filter(func(walker: Dictionary) -> bool: return walker.bus >= 0)
		_seen = now
		_grid.rect = rect
		_moving = true
		_crowd.queue_redraw()
	if _moving:
		_moving = false
		queue_redraw()


func _bus_box() -> Rect2:
	var room := hud.area()
	return Rect2(room.get_center().x - 300.0, room.position.y, 380.0, 128.0)


func _door() -> Vector2:
	return _bus_box().position + Vector2(330.0, 90.0)


func _seat_at(seat: int) -> Vector2:
	var room := hud.area()
	return Vector2(room.get_center().x + (seat - 2) * 112.0, room.position.y + 206.0)


## White people can walk out, grey ones cannot yet.
func _draw_crowd() -> void:
	var side := _grid.rect.size.x / size.x
	# A fence round the crowd, open at the front.
	var fence := _grid.rect.grow(5.0)
	_crowd.draw_polyline(PackedVector2Array([fence.position, Vector2(fence.position.x, fence.end.y), fence.end, Vector2(fence.end.x, fence.position.y)]), Ui.DIM, 5.0)
	var list: Array = []
	for cell in cells.size():
		var at := _grid.cell_rect(Vector2i(cell % size.x, cell / size.x)).get_center()
		if cells[cell] == Crowd.POST:
			Shapes.tile(_crowd, at, side * 0.72, 0.2, Ui.DIM)
			Shapes.tile(_crowd, at, side * 0.5, 0.2, Color.BLACK)
		elif cells[cell] == Crowd.EMPTY:
			Shapes.disc(_crowd, at, 4.0, Ui.DIM)
		else:
			if cell == _no:
				at.x += sin(_no_for * 60.0) * 6.0
			list.append([at, cells[cell], Color.WHITE if cell in _free else Color(0.5, 0.5, 0.5)])
	_people(_crowd, list, side)


## Bodies, heads and then sign by sign, which takes few draw calls.
func _people(canvas: CanvasItem, list: Array, side: float) -> void:
	for one in list:
		Shapes.tile(canvas, one[0] + Vector2(0, side * 0.13), side * 0.7, 0.26, one[2])
	for one in list:
		Shapes.disc(canvas, one[0] - Vector2(0, side * 0.29), side * 0.2, Color.BLACK)
		Shapes.disc(canvas, one[0] - Vector2(0, side * 0.31), side * 0.165, one[2])
	for sign in Signs.COUNT:
		for one in list:
			if one[1] == sign:
				Signs.draw(canvas, sign, one[0] + Vector2(0, side * 0.15), side * 0.24, Color.BLACK)


func _draw() -> void:
	var room := hud.area()
	var box := _bus_box()
	var slide := 0.0
	if _drive > DRIVE / 2.0:
		slide = -(1.0 - (_drive - DRIVE / 2.0) / (DRIVE / 2.0)) * 700.0
	elif _drive > 0.0:
		slide = _drive / (DRIVE / 2.0) * 700.0
	if _shown < buses.size() and not (_ending > 0.0 and _drive <= 0.0):
		_draw_bus(Rect2(box.position + Vector2(slide, 0), box.size), buses[_shown], _seated)
	# The next bus, small.
	var corner := Vector2(room.get_center().x + 130.0, room.position.y)
	draw_string(_font, corner + Vector2(0, 26), "Next", HORIZONTAL_ALIGNMENT_CENTER, 170, 28, Color(0.7, 0.7, 0.7))
	if _shown + 1 < buses.size():
		Shapes.bar(self, Rect2(corner + Vector2(15, 40), Vector2(140, 74)), 16.0, Color.WHITE)
		Signs.draw(self, buses[_shown + 1], corner + Vector2(85, 77), 29.0, Color.BLACK)
		for x: float in [48.0, 122.0]:
			Shapes.disc(self, corner + Vector2(x, 114), 14.0, Color.BLACK)
			Shapes.disc(self, corner + Vector2(x, 114), 10.0, Color.WHITE)
	var coming := {}
	for walker in _walkers:
		if walker.seat >= 0:
			coming[walker.seat] = true
	var sitting: Array = []
	for seat in bench.size():
		var at := _seat_at(seat)
		draw_rect(Rect2(at.x - 46.0, at.y + 46.0, 92.0, 8.0), Color.WHITE if not stuck else Ui.ACCENT)
		if bench[seat] >= 0 and not coming.has(seat):
			sitting.append([at, bench[seat], Color.WHITE])
		elif bench[seat] < 0:
			Shapes.ring(self, at + Vector2(0, 10), 26.0, 0.1, Ui.DIM)
	for walker in _walkers:
		sitting.append([walker.at, walker.sign, Ui.ACCENT if walker.bus >= 0 else Color.WHITE])
	_people(self, sitting, 96.0)
	_grid.draw_cursor(self)


func _draw_bus(box: Rect2, sign: int, seated: int) -> void:
	Shapes.bar(self, box, 26.0, Ui.ACCENT)
	Shapes.disc(self, box.position + Vector2(68, 60), 48.0, Color.BLACK)
	Signs.draw(self, sign, box.position + Vector2(68, 60), 33.0, Color.WHITE)
	for i in Crowd.SEATS:
		var at := box.position + Vector2(158 + i * 78, 50)
		Shapes.tile(self, at, 64.0, 0.2, Color.BLACK)
		if i < seated:
			Shapes.disc(self, at - Vector2(0, 6), 15.0, Color.WHITE)
			draw_rect(Rect2(at + Vector2(-20, 12), Vector2(40, 14)), Color.WHITE)
	for x: float in [90.0, 290.0]:
		Shapes.disc(self, Vector2(box.position.x + x, box.end.y), 25.0, Color.BLACK)
		Shapes.disc(self, Vector2(box.position.x + x, box.end.y), 19.0, Color.WHITE)
		Shapes.disc(self, Vector2(box.position.x + x, box.end.y), 7.0, Color.BLACK)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_Z, KEY_BACKSPACE]:
			undo()
		elif event.keycode == KEY_H:
			hint()
		elif event.keycode == KEY_R:
			restart()


func _make_button(text: String, action: Callable) -> Button:
	var node := Ui.button(text, Ui.Kind.OUTLINE)
	node.focus_mode = Control.FOCUS_NONE
	node.custom_minimum_size = Vector2.ZERO
	node.pressed.connect(action)
	add_child(node)
	return node
