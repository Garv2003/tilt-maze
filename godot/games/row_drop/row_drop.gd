extends Node2D
## Row Drop: crates fall into a wide tray. A full row is packed away and the
## rest comes down. Three rows at once pay far more than three single ones. In
## some crates sits a jack: pack its row and it also clears what is beside it.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Shapes := preload("res://shared/shapes.gd")
const Settings := preload("res://shared/settings.gd")
const Joined := preload("res://shared/joined.gd")

const WIDE := 9
const HIGH := 13
const ABOVE := 3  # rows over the rim, kept for crates on their way in
## Each crate as rows of squares, and how many of it are in one delivery.
const CRATES := [
	[["##"], 2], [["###"], 3], [["#.", "##"], 4], [["##", "##"], 1],
	[["##.", "###"], 1], [[".##", "###"], 1], [["#..", "#..", "###"], 1], [["#.#", "###"], 1],
]
const PAY := [0, 10, 30, 90]
const JACK_PAY := 3  # for each square a jack clears
const SHADES := [Color(1, 1, 1), Color(0.62, 0.62, 0.62), Color(0.82, 0.82, 0.82)]
const FULL := 128
const JACK := 64
const REST := 0.5  # seconds a crate may still be moved after it touches down
const NUDGES := 10  # moves that give it that time again
const PACKING := 0.24
const SLIDE := 0.12
const STEP := 46.0  # finger travel for one column
const FLICK := 850.0  # units a second

var rng := RandomNumberGenerator.new()
var hud := Hud.new()
var grid := PackedInt32Array()  # links to neighbours, shade, JACK and FULL
var score := 0
var packed := 0  # rows so far
var over := false
var crate := -1  # -1 while rows are being packed
var turned := 0
var at := Vector2i.ZERO
var jack := -1  # which square of the crate, or -1
var next := [0, -1]
var aside := []
var swapped := false  # only once for each crate

var _turns: Array = []  # [crate][turn] -> squares
var _bits: Array = []  # and their links
var _bag: Array[int] = []
var _until_jack := 0
var _shade := 0
var _count := 0
var _fall := 0.0
var _rest := 0.0
var _nudges := 0
var _push_for := 0.0
var _push_was := 0
var _going := {}  # squares being packed
var _packing := 0.0
var _moved := PackedInt32Array()  # rows each row has just come down
var _sliding := 0.0
var _springs: Array = []  # [square, seconds]
var _pile := Node2D.new()
var _slid := Node2D.new()  # the rows that came down last, so they move as one
var _clock := 0.0
var _finger := -1
var _anchor := Vector2.ZERO
var _touch_from := Vector2.ZERO
var _touch_time := 0.0
var _track: Array = []  # [clock, place] of the finger, newest last
var _dragged := false
var _font: Font


func _init() -> void:
	for entry in CRATES:
		var cells: Array[Vector2i] = []
		for y in entry[0].size():
			for x in entry[0][y].length():
				if entry[0][y][x] == "#":
					cells.append(Vector2i(x, y))
		var turns := []
		var bits := []
		for turn in 4:
			turns.append(cells)
			bits.append(Joined.links(cells))
			var high := size_of(cells).y
			var after: Array[Vector2i] = []
			for cell in cells:
				after.append(Vector2i(high - 1 - cell.y, cell.x))
			cells = after
		_turns.append(turns)
		_bits.append(bits)


func _ready() -> void:
	Shapes.prepare(self)
	for node: Node2D in [_pile, _slid]:
		Shapes.prepare(node)
		node.show_behind_parent = true
		node.draw.connect(_draw_pile.bind(node))
		add_child(node)
	get_viewport().size_changed.connect(_redraw)
	hud.setup(self, "row_drop", "ROW DROP", "DRAG TO STEER, TAP TO TURN")
	_font = hud.title.get_theme_font(&"font")
	restart()


func restart() -> void:
	grid.resize(WIDE * (HIGH + ABOVE))
	grid.fill(0)
	_moved.resize(HIGH + ABOVE)
	_moved.fill(0)
	score = 0
	packed = 0
	over = false
	aside = []
	_bag.clear()
	_until_jack = rng.randi_range(5, 9)
	_count = 0
	_going.clear()
	_packing = 0.0
	_sliding = 0.0
	_springs.clear()
	_finger = -1
	next = _pick()
	_send(_take_next())
	hud.score(0)
	hud.show_hint("DRAG TO STEER, TAP TO TURN", 9999.0)
	_redraw()


static func size_of(cells: Array[Vector2i]) -> Vector2i:
	var far := Vector2i.ZERO
	for cell in cells:
		far = far.max(cell + Vector2i.ONE)
	return far


func cells_of(which: int, turn: int) -> Array[Vector2i]:
	return _turns[which][turn]


## Every delivery holds the same mix, so luck never runs dry.
func _pick() -> Array:
	if _bag.is_empty():
		for i in CRATES.size():
			for n in CRATES[i][1]:
				_bag.append(i)
		for i in range(_bag.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var other := _bag[i]
			_bag[i] = _bag[j]
			_bag[j] = other
	var which: int = _bag.pop_back()
	_until_jack -= 1
	if _until_jack > 0:
		return [which, -1]
	_until_jack = rng.randi_range(6, 10)
	return [which, rng.randi_range(0, _turns[which][0].size() - 1)]


func _take_next() -> Array:
	var now := next
	next = _pick()
	return now


func _send(what: Array) -> void:
	crate = what[0]
	jack = what[1]
	turned = 0
	var size := size_of(cells_of(crate, 0))
	at = Vector2i((WIDE - size.x) / 2, -mini(size.y, 2))
	_fall = 0.0
	_rest = 0.0
	_nudges = 0
	if _finger >= 0 and not _track.is_empty():
		_anchor = _track[-1][1]
	if not fits(at, 0):
		at.y = -size.y
	if not fits(at, 0):
		_end()


func fits(place: Vector2i, turn: int) -> bool:
	for cell in cells_of(crate, turn):
		var to := place + cell
		if to.x < 0 or to.x >= WIDE or to.y >= HIGH or to.y < -ABOVE:
			return false
		if grid[(to.y + ABOVE) * WIDE + to.x]:
			return false
	return true


## Seconds a crate takes for one row.
func pace() -> float:
	return maxf(0.13, 0.8 * pow(0.95, packed))


func can_move() -> bool:
	return crate >= 0 and not over


func move(by: int) -> bool:
	if not can_move() or not fits(at + Vector2i(by, 0), turned):
		return false
	at.x += by
	_nudged()
	hud.play("tick", 1.0)
	return true


## Turns to the right. Beside a wall or a crate it shifts over to make room.
func turn() -> bool:
	if not can_move():
		return false
	var to := (turned + 1) % 4
	var change := size_of(cells_of(crate, turned)) - size_of(cells_of(crate, to))
	var base := at + Vector2i(floori(change.x / 2.0), change.y if change.y < 0 else 0)
	base.y = maxi(base.y, -2)
	for shift: Vector2i in [Vector2i.ZERO, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.UP, Vector2i(-2, 0), Vector2i(2, 0), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(0, -2)]:
		if fits(base + shift, to):
			at = base + shift
			turned = to
			_nudged()
			hud.play("tap", 1.2)
			return true
	hud.play("hit", 1.5)
	return false


func _nudged() -> void:
	if _nudges < NUDGES:
		_nudges += 1
		_rest = 0.0


func drop() -> void:
	if not can_move():
		return
	while fits(at + Vector2i.DOWN, turned):
		at.y += 1
	hud.play("hit", 0.8)
	hud.buzz(15)
	_land()


## Puts the crate on the shelf and takes the one from there, or the next.
func put_aside() -> void:
	if not can_move():
		return
	if swapped:
		hud.play("tick", 0.6)
		return
	var from := aside
	aside = [crate, jack]
	_send(from if not from.is_empty() else _take_next())
	swapped = true
	hud.play("whoosh", 1.2)


func _land() -> void:
	var cells := cells_of(crate, turned)
	var bits: PackedInt32Array = _bits[crate][turned]
	_shade = (_shade + 1) % SHADES.size()
	for i in cells.size():
		var to := at + cells[i]
		grid[(to.y + ABOVE) * WIDE + to.x] = FULL | bits[i] | _shade << 4 | (JACK if i == jack else 0)
	crate = -1
	swapped = false
	_count += 1
	score += 1
	hud.message.text = str(score)
	_redraw()
	if _count == 3:
		hud.show_hint("FLICK DOWN TO DROP", 9999.0)
	elif _count == 8:
		hud.show_hint("TAP THE SHELF TO KEEP ONE", 9.0)
	var rows := _full_rows()
	if rows.is_empty():
		_after_landing()
		return
	_pack(rows)


func _after_landing() -> void:
	for i in WIDE * ABOVE:
		if grid[i]:
			_end()
			return
	_send(_take_next())


func _full_rows() -> Array[int]:
	var rows: Array[int] = []
	for y in HIGH + ABOVE:
		var full := true
		for x in WIDE:
			if not grid[y * WIDE + x]:
				full = false
				break
		if full:
			rows.append(y)
	return rows


## Marks the rows and everything the jacks in them clear. A jack that is
## cleared by another one springs as well.
func _pack(rows: Array[int]) -> void:
	_going.clear()
	var open: Array[int] = []
	for y in rows:
		for x in WIDE:
			_going[y * WIDE + x] = true
			open.append(y * WIDE + x)
	var extra := 0
	while not open.is_empty():
		var cell: int = open.pop_back()
		if not grid[cell] & JACK:
			continue
		var here := Vector2i(cell % WIDE, cell / WIDE)
		_springs.append([here - Vector2i(0, ABOVE), 0.0])
		for y in range(maxi(0, here.y - 1), mini(HIGH + ABOVE, here.y + 2)):
			for x in range(maxi(0, here.x - 1), mini(WIDE, here.x + 2)):
				var near := y * WIDE + x
				if grid[near] and not _going.has(near):
					_going[near] = true
					open.append(near)
					extra += 1
	packed += rows.size()
	var pay: int = PAY[rows.size()] + extra * JACK_PAY
	score += pay
	hud.score(score)
	_packing = PACKING
	var middle := _point(Vector2(WIDE / 2.0, rows[rows.size() / 2] - ABOVE + 0.5))
	if rows.size() == 1:
		hud.play("good", 0.9 + (packed % 8) * 0.06)
		hud.buzz(15)
	else:
		hud.play("great", 0.8 + rows.size() * 0.15)
		hud.buzz(30)
		hud.shake(rows.size() * 4.0)
		hud.show_hint("Two rows: %d" % PAY[2] if rows.size() == 2 else "Three rows: %d!" % PAY[3], 2.0)
	hud.burst(middle, Ui.ACCENT, 8 * rows.size() * rows.size())
	if not _springs.is_empty():
		hud.play("whoosh", 1.5)
		hud.show_hint("The jack clears %d more" % extra if extra else "The jack is out", 2.0)
		for spring in _springs:
			hud.burst(_point(Vector2(spring[0]) + Vector2(0.5, 0.5)), Color.WHITE, 14)


func _packed() -> void:
	for cell: int in _going:
		grid[cell] = 0
		# Crates that were cut lose the joint on that side.
		var x := cell % WIDE
		if x > 0:
			grid[cell - 1] &= ~Joined.RIGHT
		if x < WIDE - 1:
			grid[cell + 1] &= ~Joined.LEFT
		if cell >= WIDE:
			grid[cell - WIDE] &= ~Joined.DOWN
		if cell + WIDE < grid.size():
			grid[cell + WIDE] &= ~Joined.UP
	var gone := {}
	for cell: int in _going:
		gone[cell / WIDE] = gone.get(cell / WIDE, 0) + 1
	_going.clear()
	_moved.fill(0)
	var to := HIGH + ABOVE - 1
	for y in range(HIGH + ABOVE - 1, -1, -1):
		if gone.get(y, 0) == WIDE:
			continue
		if to != y:
			for x in WIDE:
				grid[to * WIDE + x] = grid[y * WIDE + x]
		_moved[to] = to - y
		to -= 1
	while to >= 0:
		for x in WIDE:
			grid[to * WIDE + x] = 0
		to -= 1
	_sliding = SLIDE if Settings.effects else 0.001
	_after_landing()


func _end() -> void:
	over = true
	crate = -1
	hud.shake(12.0)
	hud.finish(score)


## `push` is -1, 0 or 1 while a key is held; `fast` lowers the crate quicker.
func advance(delta: float, push := 0, fast := false) -> void:
	_clock += delta
	for i in range(_springs.size() - 1, -1, -1):
		_springs[i][1] += delta
		if _springs[i][1] > 0.6:
			_springs.remove_at(i)
	if _sliding > 0.0:
		_sliding -= delta
	if over:
		return
	if _packing > 0.0:
		_packing -= delta
		if _packing <= 0.0:
			_packed()
			_redraw()
	_push_for = _push_for + delta if push == _push_was else 0.0
	if push != 0 and (push != _push_was or _push_for > 0.19):
		if push == _push_was:
			_push_for -= 0.05
		move(push)
	_push_was = push
	if crate < 0:
		return
	if not fits(at + Vector2i.DOWN, turned):
		_fall = 0.0
		_rest += delta * (2.0 if fast else 1.0)
		if _rest >= REST:
			hud.play("hit", 0.9)
			_land()
		return
	_fall += delta / (minf(pace(), 0.05) if fast else pace())
	while _fall >= 1.0 and fits(at + Vector2i.DOWN, turned):
		_fall -= 1.0
		at.y += 1
		_rest = 0.0


func _process(delta: float) -> void:
	advance(minf(delta, 0.033), int(signf(Input.get_axis("ui_left", "ui_right"))), Input.is_action_pressed("ui_down"))
	refresh()


func refresh() -> void:
	var late := maxf(_sliding, 0.0) / SLIDE
	_slid.position.y = -late * late * _tray().size.x / WIDE * Array(_moved).max()
	queue_redraw()


func _redraw() -> void:
	_pile.queue_redraw()
	_slid.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and _finger == -1:
			if _shelf(0).grow(14.0).has_point(event.position):
				put_aside()
				return
			_finger = event.index
			_anchor = event.position
			_touch_from = event.position
			_touch_time = _clock
			_dragged = false
			_track = [[_clock, event.position]]
		elif not event.pressed and event.index == _finger:
			_lift(event.position)
	elif event is InputEventScreenDrag and event.index == _finger:
		_drag(event.position)
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_C, KEY_SHIFT, KEY_X]:
		put_aside()
	elif event.is_action_pressed("ui_up"):
		turn()
	elif event.is_action_pressed("ui_accept"):
		drop()


func _drag(to: Vector2) -> void:
	_track.append([_clock, to])
	if _track.size() > 12:
		_track.pop_front()
	if to.distance_to(_touch_from) > 26.0:
		_dragged = true
	var off := to - _anchor
	# A quick stroke down is a flick, not steering.
	if absf(off.x) > absf(off.y) * 0.6 or absf(off.x) > STEP * 1.5:
		while absf(to.x - _anchor.x) >= STEP * 0.75:
			var way := 1 if to.x > _anchor.x else -1
			if move(way):
				_anchor.x += STEP * way
			else:
				# Against a wall: turning back is felt at once.
				_anchor.x = to.x - STEP * 0.7 * way
			_anchor.y = to.y
	while to.y - _anchor.y >= STEP * 1.6:
		_anchor.y += STEP
		if can_move() and fits(at + Vector2i.DOWN, turned):
			at.y += 1
			_fall = 0.0
	if to.y < _anchor.y:
		_anchor.y = to.y


func _lift(to: Vector2) -> void:
	_finger = -1
	if not _dragged and to.distance_to(_touch_from) < 26.0:
		if _clock - _touch_time < 0.4:
			turn()
		return
	# Speed over the last tenth of a second.
	var from: Array = _track[0]
	for spot in _track:
		if _clock - spot[0] <= 0.12:
			break
		from = spot
	var by: Vector2 = (to - from[1]) / maxf(_clock - from[0], 0.016)
	if by.y > FLICK and by.y > absf(by.x) * 1.3 and to.y - from[1].y > 50.0:
		drop()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_finger = -1


## The tray with two rows of space over the rim.
func _tray() -> Rect2:
	var all := hud.fit(Vector2(WIDE + 0.5, HIGH + 2.25))
	var side := all.size.x / (WIDE + 0.5)
	return Rect2(all.position + Vector2(0.25, 2.0) * side, Vector2(WIDE, HIGH) * side)


func _point(place: Vector2) -> Vector2:
	var tray := _tray()
	return tray.position + place * tray.size.x / WIDE


## Where the crate put aside (0) and the next one (1) are shown.
func _shelf(which: int) -> Rect2:
	var tray := _tray()
	var side := tray.size.x / WIDE
	var size := Vector2(2.6 * side, 1.7 * side)
	var x := tray.position.x - side * 0.25 if which == 0 else tray.end.x + side * 0.25 - size.x
	return Rect2(Vector2(x, tray.position.y - side * 2.0), size)


func _draw_pile(node: Node2D) -> void:
	var tray := _tray()
	var side := tray.size.x / WIDE
	if node == _pile:
		_draw_tray(tray, side * 0.13)
	var here: Array[int] = []
	for cell in grid.size():
		if grid[cell] and (_moved[cell / WIDE] > 0) == (node == _slid) and not _going.has(cell):
			here.append(cell)
	for part in 3:
		for cell in here:
			var what := grid[cell]
			var corner := tray.position + Vector2(cell % WIDE, cell / WIDE - ABOVE) * side
			var inner := what & 6 == 6 and cell + WIDE < grid.size() and grid[cell + WIDE] & Joined.RIGHT and grid[cell + 1] & Joined.DOWN
			_draw_part(node, part, corner, side, what, inner, SHADES[what >> 4 & 3])
	for cell in here:
		if grid[cell] & JACK:
			_draw_jack(node, tray.position + (Vector2(cell % WIDE, cell / WIDE - ABOVE) + Vector2(0.5, 0.5)) * side, side)


## Two walls with a lip, and a floor.
func _draw_tray(tray: Rect2, edge: float) -> void:
	for wall: float in [tray.position.x - edge, tray.end.x]:
		_pile.draw_rect(Rect2(wall, tray.position.y, edge, tray.size.y + edge), Color.WHITE)
	_pile.draw_rect(Rect2(tray.position.x, tray.end.y, tray.size.x, edge), Color.WHITE)
	_pile.draw_rect(Rect2(tray.position.x - edge * 2.0, tray.position.y - edge * 0.5, edge * 2.0, edge), Color.WHITE)
	_pile.draw_rect(Rect2(tray.end.x, tray.position.y - edge * 0.5, edge * 2.0, edge), Color.WHITE)


## Tiles, then joints, then the boards and the lid.
func _draw_part(canvas: CanvasItem, part: int, corner: Vector2, side: float, bits: int, inner: bool, color: Color) -> void:
	var gap := side * 0.035
	if part == 0:
		Joined.tile(canvas, corner, side, gap, color)
	elif part == 1:
		Joined.joint(canvas, corner, side, gap, bits, inner, color)
	else:
		var left := 0.0 if bits & Joined.LEFT else side * 0.12
		var right := side if bits & Joined.RIGHT else side * 0.88
		var ink := color.darkened(0.5)
		if not bits & Joined.UP:
			canvas.draw_rect(Rect2(corner + Vector2(0.0 if bits & Joined.LEFT else gap, side * 0.24), Vector2((side if bits & Joined.RIGHT else side - gap) - (0.0 if bits & Joined.LEFT else gap), side * 0.07)), Color.BLACK)
		canvas.draw_rect(Rect2(corner + Vector2(left, side * 0.62), Vector2(right - left, side * 0.045)), ink)


## A black hatch with a spring and a ball in it.
func _draw_jack(canvas: CanvasItem, middle: Vector2, side: float, out := 0.0) -> void:
	Shapes.tile(canvas, middle, side * 0.78, 0.2, Color.BLACK)
	var foot := middle + Vector2(0, side * 0.3)
	var high := side * (0.42 + out * 1.3)
	var line := PackedVector2Array()
	for i in 5:
		line.append(foot + Vector2(side * 0.16 * (-1 if i % 2 else 1), -high * i / 4.0))
	canvas.draw_polyline(line, Color.WHITE, side * 0.07)
	Shapes.disc(canvas, foot - Vector2(0, high), side * 0.17, Color.WHITE)


func _draw_crate(which: int, turn: int, has_jack: int, corner: Vector2, side: float, color: Color) -> void:
	var cells := cells_of(which, turn)
	var bits: PackedInt32Array = _bits[which][turn]
	for part in 3:
		for i in cells.size():
			var inner: bool = bits[i] & 6 == 6 and cells[i] + Vector2i.ONE in cells
			_draw_part(self, part, corner + Vector2(cells[i]) * side, side, bits[i], inner, color)
	if has_jack >= 0:
		_draw_jack(self, corner + (Vector2(cells[has_jack]) + Vector2(0.5, 0.5)) * side, side)


func _draw() -> void:
	var tray := _tray()
	var side := tray.size.x / WIDE
	for i in 2:
		var box := _shelf(i)
		var what: Array = aside if i == 0 else next
		var quiet := Color(0.6, 0.6, 0.6)
		draw_rect(Rect2(box.position.x, box.end.y - 5.0, box.size.x, 5.0), quiet)
		draw_string(_font, box.position + Vector2(0, 24), "Shelf" if i == 0 else "Next", HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 26, quiet)
		if not what.is_empty():
			var small := side * 0.36
			var size := Vector2(size_of(cells_of(what[0], 0))) * small
			_draw_crate(what[0], 0, what[1], Vector2(box.get_center().x - size.x / 2.0, box.end.y - 8.0 - size.y), small, Ui.DIM if i == 0 and swapped else Color.WHITE)
	if crate >= 0:
		var cells := cells_of(crate, turned)
		_draw_beam(cells, tray, side)
		var corner := tray.position + Vector2(at) * side
		if fits(at + Vector2i.DOWN, turned):
			corner.y += minf(_fall, 1.0) * side * 0.35
		for cell in cells:
			draw_rect(Rect2(corner + Vector2(cell) * side, Vector2(side, side)).grow(3.0), Color.BLACK)
		_draw_crate(crate, turned, jack, corner, side, Ui.ACCENT)
	if _packing > 0.0:
		var share := clampf(_packing / PACKING, 0.0, 1.0)
		for cell: int in _going:
			Shapes.tile(self, tray.position + (Vector2(cell % WIDE, cell / WIDE - ABOVE) + Vector2(0.5, 0.5)) * side, side * minf(1.0, share * 1.6), 0.18, Ui.ACCENT if share < 0.75 else Color.WHITE)
	for spring in _springs:
		_draw_jack(self, tray.position + (Vector2(spring[0]) + Vector2(0.5, 0.5)) * side, side, sin(minf(spring[1] / 0.6, 1.0) * PI))


## Soft light on the columns under the crate, down to what lies there.
func _draw_beam(cells: Array[Vector2i], tray: Rect2, side: float) -> void:
	for x in size_of(cells).x:
		var low := -9
		for cell in cells:
			if cell.x == x:
				low = maxi(low, cell.y)
		var column := at.x + x
		var from := at.y + low + 1
		var to := from
		while to < HIGH and not grid[(to + ABOVE) * WIDE + column]:
			to += 1
		from = maxi(from, 0)
		if to > from:
			draw_rect(Rect2(tray.position + Vector2(column, from) * side, Vector2(side, (to - from) * side)), Color(0.17, 0.17, 0.17))
