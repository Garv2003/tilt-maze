extends Node2D
## Arrow Tangle: bent arrows lie all over the board. Tap one and it slides out
## the way it points, its tail following, unless something is in front of it.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Shapes := preload("res://shared/shapes.gd")
const Save := preload("res://shared/save.gd")
const GridInput := preload("res://shared/grid_input.gd")
const Tangle := preload("res://games/arrow_tangle/tangle.gd")

const HINT := "TAP AN ARROW WITH A FREE WAY"
const BAR := 96.0
const HEARTS := 3
const BUMP := 0.36  # seconds to run into something and back

var level := 1
var board := {}
var left := 0
var hearts := HEARTS
var over := false
var hinted := false

var hud := Hud.new()

var _owner := {}  # square -> arrow
var _flying: Array = []  # [squares, distance, speed, squares to the edge]
var _bumping: Array = []  # [arrow, seconds, squares it can go, the one hit]
var _shown := -1  # the arrow a hint points at
var _streak := 0
var _ending := -1.0
var _clock := 0.0
var _seen := []
var _still := Node2D.new()  # everything that lies still
var _grid := GridInput.new()
var _hint := Ui.button("Hint", Ui.Kind.OUTLINE)


func _ready() -> void:
	Shapes.prepare(self)
	Shapes.prepare(_still)
	_still.show_behind_parent = true
	_still.draw.connect(_draw_still)
	add_child(_still)
	hud.setup(self, "arrow_tangle", "ARROW TANGLE", HINT)
	hud.next.connect(func() -> void: deal(level + 1))
	_hint.focus_mode = Control.FOCUS_NONE
	_hint.custom_minimum_size = Vector2.ZERO
	_hint.pressed.connect(hint)
	add_child(_hint)
	_grid.tapped.connect(tap)
	add_child(_grid)
	deal(Save.best("arrow_tangle") + 1)
	refresh()


func restart() -> void:
	deal(level)


func deal(number: int) -> void:
	level = number
	board = Tangle.make(level)
	left = board.arrows.size()
	hearts = HEARTS
	over = false
	hinted = false
	_owner.clear()
	for i in left:
		for cell: Vector2i in board.arrows[i]:
			_owner[cell] = i
	_flying.clear()
	_bumping.clear()
	_shown = -1
	_streak = 0
	_ending = -1.0
	_grid.cells = board.size
	_grid.cursor = board.size / 2
	hud.title.text = "LEVEL %d" % level
	hud.show_hint(HINT if level <= 2 else "A WRONG TAP COSTS A HEART" if level <= 4 else "", 9999.0)
	_count()
	_redraw()


func _count() -> void:
	hud.message.text = "%d left" % left


## The arrow meant by a tap: the one there, or the only one beside an empty square.
func arrow_at(cell: Vector2i) -> int:
	if _owner.has(cell):
		return _owner[cell]
	var found := -1
	for way: Vector2i in Tangle.WAYS:
		var near: int = _owner.get(cell + way, -1)
		if near >= 0 and found >= 0 and near != found:
			return -1
		found = maxi(found, near)
	return found


func tap(cell: Vector2i) -> void:
	var which := arrow_at(cell)
	if which >= 0:
		send(which)


## Sends an arrow off. False when something is in its way.
func send(which: int) -> bool:
	if over or board.arrows[which].is_empty():
		return false
	for bump in _bumping:
		if bump[0] == which:
			return false
	var arrow: Array = board.arrows[which]
	var way := Tangle.way_of(arrow)
	var hit := Tangle.ahead(board, which)
	var free := 0
	var at: Vector2i = arrow[-1] + way
	while Tangle.inside(at, board.size) and not _owner.has(at):
		free += 1
		at += way
	_shown = -1
	if hit >= 0:
		_bumping.append([which, 0.0, free + 0.35, hit])
		_streak = 0
		hearts -= 1
		hud.play("bad" if hearts == 0 else "hit", 0.8)
		hud.buzz(30)
		hud.shake(7.0)
		hud.show_hint("Something is in the way", 2.0)
		if hearts == 0:
			over = true
			_ending = 0.7
		_redraw()
		return false
	_flying.append([arrow, 0.0, 5.0, free])
	for cell: Vector2i in arrow:
		_owner.erase(cell)
	board.arrows[which] = []
	left -= 1
	_streak += 1
	hud.play("good" if _streak % 5 else "great", minf(0.8 + _streak * 0.06, 1.9))
	hud.buzz()
	_count()
	if left == 0:
		over = true
		_ending = 0.75
		hud.play("whoosh", 1.2)
	_redraw()
	return true


## Points at an arrow that can leave.
func hint() -> void:
	if over:
		return
	hinted = true
	for i in board.arrows.size():
		if not board.arrows[i].is_empty() and Tangle.ahead(board, i) < 0:
			_shown = i
			_clock = 0.0
			hud.play("tick", 1.3)
			hud.show_hint("This one is free", 3.0)
			_redraw()
			return


func _redraw() -> void:
	_still.queue_redraw()
	queue_redraw()


func advance(delta: float) -> void:
	_clock += delta
	for i in range(_flying.size() - 1, -1, -1):
		var fly: Array = _flying[i]
		var before: float = fly[1]
		fly[2] += delta * 60.0
		fly[1] += fly[2] * delta
		if before < fly[3] + 0.6 and fly[1] >= fly[3] + 0.6:
			hud.burst(_centre(Vector2(fly[0][-1]) + Vector2(Tangle.way_of(fly[0])) * (fly[3] + 0.5)), Ui.ACCENT, 8 if left else 26)
		if fly[1] > fly[0].size() + fly[3] + 0.6:
			_flying.remove_at(i)
		queue_redraw()
	for i in range(_bumping.size() - 1, -1, -1):
		_bumping[i][1] += delta
		if _bumping[i][1] >= BUMP:
			_bumping.remove_at(i)
			_still.queue_redraw()
		queue_redraw()
	if _shown >= 0:
		queue_redraw()
	if _ending > 0.0:
		_ending -= delta
		if _ending <= 0.0:
			if left == 0:
				hud.cleared(level, "PERFECT" if hearts == HEARTS and not hinted else "CLEARED",
					"No wrong tap" if hearts == HEARTS else "%d of %d hearts left" % [hearts, HEARTS])
			else:
				hud.finish_match("Out of hearts", "%d arrow%s left" % [left, "" if left == 1 else "s"], true)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	var room := hud.area()
	_hint.size = Vector2(300, BAR)
	_hint.position = Vector2(room.get_center().x - 150.0, room.end.y - BAR)
	room = room.grow_side(SIDE_BOTTOM, -BAR - 24.0).grow_side(SIDE_TOP, -64.0)
	var size := Vector2(board.size)
	var cell := minf(minf(room.size.x / size.x, room.size.y / size.y), 124.0)
	var rect := Rect2(room.get_center() - size * cell / 2.0, size * cell)
	var now := [rect, _grid.cursor, _grid.show_cursor]
	if now != _seen:
		_seen = now
		_grid.rect = rect
		_redraw()


func _centre(cell: Vector2) -> Vector2:
	return _grid.rect.position + (cell + Vector2(0.5, 0.5)) * _grid.rect.size.x / board.size.x


func _draw_still() -> void:
	var cell: float = _grid.rect.size.x / board.size.x
	for y in board.size.y:
		for x in board.size.x:
			if not _owner.has(Vector2i(x, y)):
				Shapes.disc(_still, _centre(Vector2(x, y)), 4.0, Ui.DIM)
	var busy := {}
	for bump in _bumping:
		busy[bump[0]] = true
		busy[bump[3]] = true
	for part in 3:
		for i in board.arrows.size():
			if not board.arrows[i].is_empty() and not busy.has(i) and i != _shown:
				_draw_arrow(_still, board.arrows[i], 0.0, 99.0, cell, Color.WHITE, part)
	var middle := hud.area().get_center().x
	for i in HEARTS:
		_draw_heart(Vector2(middle + (i - 1) * 62.0, hud.area().position.y + 26.0), 21.0, i < hearts)


func _draw() -> void:
	var cell: float = _grid.rect.size.x / board.size.x
	for bump in _bumping:
		for part in 3:
			if not board.arrows[bump[3]].is_empty():
				_draw_arrow(self, board.arrows[bump[3]], 0.0, 99.0, cell, Color(0.55, 0.55, 0.55), part)
			_draw_arrow(self, board.arrows[bump[0]], sin(bump[1] / BUMP * PI) * bump[2], 99.0, cell, Ui.ACCENT, part)
	for fly in _flying:
		for part in 3:
			_draw_arrow(self, fly[0], fly[1], fly[3] + 0.6, cell, Ui.ACCENT, part)
	if _shown >= 0 and not board.arrows[_shown].is_empty():
		for part in 3:
			_draw_arrow(self, board.arrows[_shown], 0.12 + 0.12 * sin(_clock * 7.0), 99.0, cell, Ui.ACCENT, part)
	_grid.draw_cursor(self)


## An arrow `gone` squares along its way. Nothing is drawn further than `edge`
## squares past where its head was, as if it left through a slot. Drawn in
## three parts, so that many arrows need few draw calls.
func _draw_arrow(canvas: CanvasItem, arrow: Array, gone: float, edge: float, cell: float, color: Color, part: int) -> void:
	var last := arrow.size() - 1
	var way := Vector2(Tangle.way_of(arrow))
	var points := PackedVector2Array()
	var from := gone
	var to := minf(gone + last, last + edge)
	if from >= to:
		return
	points.append(_along(arrow, from, way))
	for i in range(floori(from) + 1, ceili(to)):
		points.append(_along(arrow, i, way))
	points.append(_along(arrow, to, way))
	var thick := cell * 0.3
	if part == 0:
		for i in points.size() - 1:
			canvas.draw_rect(_bar(_centre(points[i]), _centre(points[i + 1]), thick), color)
	elif part == 1:
		for i in points.size() - 1:
			Shapes.disc(canvas, _centre(points[i]), thick * (0.49 if i else 0.62), color)
	elif gone < edge:
		var tip := _centre(points[-1])
		var side := way.orthogonal()
		canvas.draw_colored_polygon(PackedVector2Array([tip + way * cell * 0.44, tip + (side * 0.36 - way * 0.12) * cell, tip - (side * 0.36 + way * 0.12) * cell]), color)


func _bar(a: Vector2, b: Vector2, thick: float) -> Rect2:
	var half := Vector2(0, thick / 2.0) if absf(a.x - b.x) > absf(a.y - b.y) else Vector2(thick / 2.0, 0)
	return Rect2(a.min(b) - half, (a - b).abs() + half * 2.0)


func _along(arrow: Array, place: float, way: Vector2) -> Vector2:
	var last := arrow.size() - 1
	if place >= last:
		return Vector2(arrow[last]) + way * (place - last)
	var i := floori(place)
	return Vector2(arrow[i]).lerp(Vector2(arrow[i + 1]), place - i)


## A lost heart is only an outline.
func _draw_heart(at: Vector2, size: float, full: bool) -> void:
	for layer in 1 if full else 2:
		var by := size - layer * 5.0
		var ink := Color.BLACK if layer else Color.WHITE if full else Color(0.55, 0.55, 0.55)
		var points := PackedVector2Array()
		for i in 25:
			var turn := i * TAU / 24.0
			points.append(at + Vector2(pow(sin(turn), 3.0) * 16.0, -(13.0 * cos(turn) - 5.0 * cos(turn * 2.0) - 2.0 * cos(turn * 3.0) - cos(turn * 4.0))) * by / 16.0)
		points.remove_at(24)
		_still.draw_colored_polygon(points, ink)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_H:
			hint()
		elif event.keycode == KEY_R:
			restart()
