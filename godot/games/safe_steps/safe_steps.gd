extends Node2D
## Safe Steps: a number counts the traps touching it. Open every other tile. No
## board needs a guess, and one shield forgives a slip.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const GridInput := preload("res://shared/grid_input.gd")
const Save := preload("res://shared/save.gd")

const HINT := "NUMBERS COUNT THE TRAPS TOUCHING THEM"
const POP := 0.16  # seconds a tile takes to vanish
const WAVE := 0.035  # delay per tile of distance when many open at once
const NUDGE := 0.3
const BAR := 96.0

var level := 1
var size := Vector2i.ONE
var traps: Array[bool] = []
var open: Array[bool] = []
var flags: Array[bool] = []
var count: Array[int] = []
var shield := true
var flagging := false
var won := false
var over := false

var hud := Hud.new()

var _boards: Array = JSON.parse_string(FileAccess.get_file_as_string("res://games/safe_steps/boards.json"))
var _tries := 0
var _streak := 0
var _hit := -1
## Seconds until each tile opened just now is gone; above POP it still waits.
var _pops := {}
var _ending := -1.0
var _nudged: Array[int] = []
var _nudge := 0.0
var _input := GridInput.new()
var _box := StyleBoxFlat.new()
var _step := _make_button("Step", false)
var _flag := _make_button("Flag", true)
var _seen := []


func _ready() -> void:
	hud.setup(self, "safe_steps", "SAFE STEPS", HINT)
	hud.next.connect(func() -> void:
		_tries = 0
		deal(level + 1))
	_input.tapped.connect(tap)
	_input.held.connect(flag)
	add_child(_input)
	deal(Save.best("safe_steps") + 1)
	refresh()


## The same board again, but turned round, so a loss gives nothing away.
func restart() -> void:
	_tries += 1
	deal(level)


## The shipped boards in order; after the last one the harder half comes back
## mirrored, for ever.
func deal(number: int) -> void:
	level = number
	var index := level - 1
	var turn := _tries
	if index >= _boards.size():
		var half := _boards.size() / 2
		index -= _boards.size()
		turn += 1 + index / half
		index = half + index % half
	var rows: PackedStringArray = _boards[index].split("/")
	size = Vector2i(rows[0].length(), rows.size())
	for list in [traps, open, flags]:
		list.resize(size.x * size.y)
		list.fill(false)
	count.resize(traps.size())
	shield = true
	won = false
	over = false
	_streak = 0
	_hit = -1
	_ending = -1.0
	_pops.clear()
	_nudge = 0.0
	var start := 0
	for i in traps.size():
		var x := size.x - 1 - i % size.x if turn & 1 else i % size.x
		var y := size.y - 1 - i / size.x if turn & 2 else i / size.x
		traps[i] = rows[y][x] == "*"
		if rows[y][x] == "s":
			start = i
	for i in traps.size():
		count[i] = around(i).reduce(func(sum: int, j: int) -> int: return sum + int(traps[j]), 0)
	_input.cells = size
	_input.cursor = Vector2i(start % size.x, start / size.x)
	hud.title.text = "BOARD %d" % level
	hud.show_hint(HINT if level <= 2 else "HOLD A TILE TO FLAG IT" if level <= 5 else "", 9999.0)
	set_flagging(false)
	_open(start)
	_update()


func around(tile: int) -> Array[int]:
	var found: Array[int] = []
	for y in range(maxi(0, tile / size.x - 1), mini(size.y, tile / size.x + 2)):
		for x in range(maxi(0, tile % size.x - 1), mini(size.x, tile % size.x + 2)):
			if y * size.x + x != tile:
				found.append(y * size.x + x)
	return found


func set_flagging(on: bool) -> void:
	flagging = on
	for pair in [[_step, not on], [_flag, on]]:
		# The mode in use has a thick coloured edge; the other one is faded.
		var edge := Ui.box(Color.BLACK, Ui.ACCENT if pair[1] else Color.WHITE, 9 if pair[1] else 4, 24)
		for state in ["normal", "hover"]:
			pair[0].add_theme_stylebox_override(state, edge)
		pair[0].modulate.a = 1.0 if pair[1] else 0.6


## Opens a tile, takes a flag off, or opens round a number that has its flags.
func tap(at: Vector2i) -> void:
	var tile := at.y * size.x + at.x
	if over or won:
		return
	if flags[tile] or (flagging and not open[tile]):
		flag(at)
		return
	if not open[tile]:
		step_on(tile)
	elif count[tile] > 0 and _marked(tile) == count[tile]:
		for next in around(tile):
			if not open[next] and not flags[next] and not over and not won:
				step_on(next)
	elif count[tile] > 0:
		# Too early to open: show which tiles the number is talking about.
		_nudged = around(tile)
		_nudge = NUDGE
		hud.play("tick")
	_update()


func flag(at: Vector2i) -> void:
	var tile := at.y * size.x + at.x
	if over or won or open[tile]:
		return
	flags[tile] = not flags[tile]
	hud.play("tick", 1.2 if flags[tile] else 0.8)
	hud.buzz()
	_update()


func step_on(tile: int) -> void:
	if traps[tile]:
		_hit = tile
		_streak = 0
		hud.burst(_centre(tile), Color.WHITE, 24)
		hud.shake(14)
		hud.buzz(60)
		if shield:
			shield = false
			open[tile] = true
			hud.play("hit")
			hud.show_hint("SHIELD BROKEN, SO TAKE CARE", 4.0)
		else:
			over = true
			_ending = 1.0
			hud.play("bad")
		return
	var many := _open(tile)
	_streak += 1
	hud.play("good" if many > 3 else "tap", 1.0 + minf(_streak, 20) * 0.04)
	hud.buzz()
	for i in traps.size():
		if not traps[i] and not open[i]:
			return
	won = true
	_ending = 0.8
	hud.play("great")
	for i in traps.size():
		if traps[i] and not open[i]:
			flags[i] = true
			hud.burst(_centre(i), Ui.ACCENT, 5)


## Opens a tile, and all round it while nothing is near. Returns how many.
func _open(tile: int) -> int:
	var far := {tile: 0}
	var queue: Array[int] = [tile]
	while not queue.is_empty():
		var i: int = queue.pop_front()
		open[i] = true
		flags[i] = false
		_pops[i] = POP + far[i] * WAVE
		if count[i] == 0:
			for next in around(i):
				if not far.has(next) and not open[next]:
					far[next] = far[i] + 1
					queue.append(next)
	return far.size()


## Traps the player has marked or tripped next to a tile.
func _marked(tile: int) -> int:
	var total := 0
	for next in around(tile):
		total += int(flags[next] or (open[next] and traps[next]))
	return total


func _update() -> void:
	var left := 0
	for i in traps.size():
		left += int(traps[i]) - int(flags[i] or (traps[i] and open[i]))
	hud.message.text = "%d trap%s left" % [left, "" if left == 1 else "s"]
	queue_redraw()


func advance(delta: float) -> void:
	for tile in _pops.keys():
		_pops[tile] -= delta
		if _pops[tile] <= 0.0:
			_pops.erase(tile)
		queue_redraw()
	if _nudge > 0.0:
		_nudge = maxf(0.0, _nudge - delta)
		queue_redraw()
	if _ending > 0.0:
		_ending -= delta
		if _ending <= 0.0:
			if won:
				hud.cleared(level, "PERFECT" if shield else "CLEARED", "SHIELD KEPT" if shield else "SHIELD USED")
			else:
				hud.finish(level - 1, "BOARDS CLEARED")


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	var room := hud.area()
	var half := (minf(room.size.x, 700.0) - 16.0) / 2.0
	_step.position = Vector2(room.get_center().x - half - 8.0, room.end.y - BAR)
	_flag.position = Vector2(room.get_center().x + 8.0, room.end.y - BAR)
	_step.size = Vector2(half, BAR)
	_flag.size = _step.size
	room.size.y -= BAR + 16.0
	var cell := minf(minf(room.size.x / size.x, room.size.y / size.y), 124.0)
	var board := Rect2(room.get_center() - Vector2(size) * cell / 2.0, Vector2(size) * cell)
	# A still board is not drawn again.
	var now := [board, _input.cursor, _input.show_cursor]
	if now != _seen:
		_seen = now
		_input.rect = board
		queue_redraw()


func _centre(tile: int) -> Vector2:
	return _input.cell_rect(Vector2i(tile % size.x, tile / size.x)).get_center()


func _draw() -> void:
	var cell := _input.rect.size.x / size.x
	var font := ThemeDB.fallback_font
	var text := int(cell * 0.6)
	var lift := (font.get_ascent(text) - font.get_descent(text)) / 2.0
	for i in traps.size():
		var at := _centre(i)
		var full := 1.0 if not open[i] else clampf(_pops.get(i, 0.0) / POP, 0.0, 1.0)
		if open[i] and full < 1.0:
			if traps[i]:
				_draw_trap(at, cell, Color.WHITE)
			elif count[i] > 0:
				# A number with all its traps marked has nothing more to say.
				var done := _marked(i) == count[i] or not _has_hidden(i)
				var shade := Ui.DIM.lightened(0.25) if done else Color.WHITE
				draw_string(font, at + Vector2(-cell / 2.0, lift), str(count[i]), HORIZONTAL_ALIGNMENT_CENTER, cell, text, shade)
			else:
				draw_circle(at, 3.0, Ui.DIM)
		if full > 0.0:
			var squeeze := 0.2 * sin(PI * _nudge / NUDGE) if _nudge > 0.0 and i in _nudged else 0.0
			_tile(at, cell * 0.92 * (full - squeeze), Color.WHITE)
			if flags[i]:
				# A flagged tile turns black inside, so the flag never sits on white.
				_tile(at, cell * 0.92 * (full - squeeze) - 10.0, Color.BLACK)
				_draw_flag(at, cell)
			elif over and traps[i]:
				_draw_trap(at, cell, Color.BLACK)
	if _hit >= 0:
		draw_arc(_centre(_hit), cell * 0.42, 0, TAU, 32, Color.WHITE if open[_hit] else Color.BLACK, 4.0, true)
	if _input.show_cursor:
		# Black under the shared frame, which would vanish on white tiles.
		var frame := _input.cell_rect(_input.cursor).grow(-12.0)
		draw_rect(frame, Color.BLACK, false, 20.0)
		draw_rect(frame, Ui.ACCENT, false, 7.0)
	_draw_shield()


func _has_hidden(tile: int) -> bool:
	for next in around(tile):
		if not open[next]:
			return true
	return false


func _tile(at: Vector2, side: float, color: Color) -> void:
	_box.bg_color = color
	_box.set_corner_radius_all(int(side * 0.14))
	draw_style_box(_box, Rect2(at - Vector2(side, side) / 2.0, Vector2(side, side)))


func _draw_flag(at: Vector2, cell: float) -> void:
	var pole := at + Vector2(-cell * 0.14, 0)
	draw_line(pole + Vector2(0, -cell * 0.27), pole + Vector2(0, cell * 0.27), Color.WHITE, cell * 0.06)
	draw_colored_polygon(PackedVector2Array([
		pole + Vector2(cell * 0.09, -cell * 0.27), pole + Vector2(cell * 0.43, -cell * 0.09), pole + Vector2(cell * 0.09, cell * 0.09),
	]), Ui.ACCENT)


func _draw_trap(at: Vector2, cell: float, color: Color) -> void:
	for i in 4:
		var way := Vector2.from_angle(i * PI / 4.0) * cell * 0.3
		draw_line(at - way, at + way, color, cell * 0.06, true)
	draw_circle(at, cell * 0.17, color)


## Beside the count: solid while it holds, an outline once broken.
func _draw_shield() -> void:
	var top := hud.area().position.y - 86.0
	var at := Vector2(hud.area().end.x - 34.0, top + 14.0)
	var shape := PackedVector2Array([
		at + Vector2(-26, -24), at + Vector2(0, -34), at + Vector2(26, -24),
		at + Vector2(24, 8), at + Vector2(0, 34), at + Vector2(-24, 8),
	])
	if shield:
		draw_colored_polygon(shape, Color.WHITE)
		return
	shape.append(shape[0])
	draw_polyline(shape, Ui.DIM, 4.0)
	draw_line(at + Vector2(-8, -30), at + Vector2(6, 26), Ui.DIM, 4.0)


func _make_button(text: String, flags_on: bool) -> Button:
	var node := Ui.button(text, Ui.Kind.OUTLINE)
	node.focus_mode = Control.FOCUS_NONE
	node.custom_minimum_size = Vector2.ZERO
	node.pressed.connect(func() -> void:
		set_flagging(flags_on)
		hud.play("tap"))
	add_child(node)
	return node
