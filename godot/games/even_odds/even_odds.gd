extends Node2D
## Even Odds: every row and column is half discs and half rings, and never
## three alike side by side. Two rules, one answer, no guessing.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Shapes := preload("res://shared/shapes.gd")
const Hud := preload("res://shared/hud.gd")
const Save := preload("res://shared/save.gd")
const GridInput := preload("res://shared/grid_input.gd")
const Logic := preload("res://games/even_odds/logic.gd")

const BUTTONS := 104.0
const POP_TIME := 0.18
const WIN_TIME := 1.4
## A mistake shows only once the finger rests: going from empty to a ring
## passes a disc on the way.
const SETTLE := 0.7
const LESSONS := [
	"Tap to change. Never three alike together",
	"EVERY LINE: HALF DISCS, HALF RINGS",
	"BOTH RULES COUNT ACROSS AND DOWN",
]

static var _boards := PackedStringArray()

var level := 1
var size := 4
var answer := PackedByteArray()  # 1 is a disc, 2 is a ring
var given := PackedByteArray()  # 1 where the square is fixed
var cells := PackedByteArray()
var hints := 0
var slips := 0  # mistakes that stayed long enough to be shown
var done := false

var hud := Hud.new()

var _trail: Array[Vector2i] = []  # undo: cell, value before
var _age := PackedFloat32Array()
var _whole := {}  # finished lines, so each cheers once
var _glow := -1  # square a hint points at
var _glow_line := Rect2i()
var _rest := 9.0  # seconds since the last change
var _bad: Array[Rect2i] = []  # squares that break a rule, as strips
var _time := 0.0
var _wave := 0.0
var _moving := true
var _seen := Rect2()
var _had_cursor := false
var _box := StyleBoxFlat.new()
var _input := GridInput.new()
var _undo := _button("Undo", undo)
var _hint := _button("Hint", hint)


func _ready() -> void:
	Shapes.prepare(self)
	hud.setup(self, "even_odds", "EVEN ODDS")
	hud.next.connect(func() -> void: deal(level + 1))
	hud.add_child(_undo)
	hud.add_child(_hint)
	_input.tapped.connect(func(at: Vector2i) -> void: tap(at.y * size + at.x))
	_input.held.connect(func(at: Vector2i) -> void: tap(at.y * size + at.x, 2))
	add_child(_input)
	deal(Save.best("even_odds") + 1)
	refresh()


func restart() -> void:
	deal(level)


static func boards() -> PackedStringArray:
	if _boards.is_empty():
		_boards = FileAccess.get_file_as_string("res://games/even_odds/levels.txt").replace("\r", "").strip_edges().split("\n")
	return _boards


## Letters of a level. After the last board the harder half comes round again,
## mirrored, with discs and rings traded, or both.
static func board(number: int) -> String:
	var all := boards()
	if number <= all.size():
		return all[number - 1]
	var half := all.size() / 2
	var extra := number - all.size() - 1
	var turn := 1 + extra / half % 3
	var text := all[half + extra % half]
	if turn & 1:
		text = text.replace("d", "x").replace("r", "d").replace("x", "r")
		text = text.replace("D", "X").replace("R", "D").replace("X", "R")
	if turn & 2:
		var wide := int(sqrt(text.length()))
		var turned := ""
		for row in wide:
			turned += text.substr(row * wide, wide).reverse()
		text = turned
	return text


func deal(number: int) -> void:
	level = number
	var text := board(level)
	size = int(sqrt(text.length()))
	answer.resize(text.length())
	given.resize(text.length())
	cells.resize(text.length())
	_age.resize(text.length())
	_age.fill(9.0)
	for i in text.length():
		answer[i] = 1 if text[i] in ["D", "d"] else 2
		given[i] = int(text[i] in ["D", "R"])
		cells[i] = answer[i] if given[i] else 0
	_trail.clear()
	hints = 0
	slips = 0
	done = false
	_whole.clear()
	_find_whole()
	_glow = -1
	_glow_line = Rect2i()
	_rest = 9.0
	_bad.clear()
	_time = 0.0
	_wave = 0.0
	_input.cells = Vector2i(size, size)
	_seen = Rect2()
	_input.cursor = Vector2i.ZERO
	hud.title.text = "BOARD %d" % level
	hud.show_hint(LESSONS[level - 1] if level <= LESSONS.size() else "", 9999.0)
	_guide()
	_count()
	_moving = true


## Empty, disc, ring, empty. A long press or the X key goes the other way.
func tap(cell: int, by := 1) -> void:
	_moving = true
	if done:
		return
	if given[cell]:
		hud.play("tick", 0.6)
		return
	_trail.append(Vector2i(cell, cells[cell]))
	_put(cell, (cells[cell] + by) % 3)


func undo() -> void:
	if done or _trail.is_empty():
		return
	var last: Vector2i = _trail.pop_back()
	_put(last.x, last.y)


func _put(cell: int, value: int) -> void:
	cells[cell] = value
	_age[cell] = 0.0
	_rest = 0.0
	_bad.clear()
	_glow = -1
	_glow_line = Rect2i()
	_moving = true
	hud.play("tick" if value == 0 else "tap", [0.8, 1.0, 1.2][value])
	hud.buzz(8)
	if _find_whole():
		hud.play("good", 0.9 + 0.9 * _whole.size() / (size * 2.0))
		hud.buzz(16)
	_count()
	if cells.count(0) == 0 and _breaks().is_empty():
		_win()
	elif level <= 2 and value == answer[cell]:
		_guide()


## True when another line has just been filled in rightly.
func _find_whole() -> bool:
	var more := false
	for way in 2:
		for line in size:
			var key := way * size + line
			var bits := _bits(way, line)
			var full: bool = bits.x | bits.y == (1 << size) - 1 and Logic.legal(bits.x, bits.y, size)
			if full and not _whole.has(key):
				_whole[key] = true
				more = true
			elif not full:
				_whole.erase(key)
	return more


## Where the discs (x) and rings (y) of a line are.
func _bits(way: int, line: int) -> Vector2i:
	var bits := Vector2i.ZERO
	for i in size:
		var value := cells[line * size + i if way == 0 else i * size + line]
		if value == 1:
			bits.x |= 1 << i
		elif value == 2:
			bits.y |= 1 << i
	return bits


## Strips of squares that break a rule: threes, and lines with too many alike.
func _breaks() -> Array[Rect2i]:
	var found: Array[Rect2i] = []
	for way in 2:
		var step := Vector2i.RIGHT if way == 0 else Vector2i.DOWN
		for line in size:
			var from := Vector2i(0, line) if way == 0 else Vector2i(line, 0)
			var bits := _bits(way, line)
			var three := false
			for kind in [bits.x, bits.y]:
				var hit: int = kind & kind >> 1 & kind >> 2
				for i in size:
					if hit >> i & 1:
						three = true
						found.append(Rect2i(from + step * i, Vector2i.ONE + step * 2))
			if not three and not Logic.legal(bits.x, bits.y, size):
				found.append(Rect2i(from, Vector2i.ONE + step * (size - 1)))
	return found


func _count() -> void:
	hud.message.text = "%d left" % cells.count(0)


func _win() -> void:
	done = true
	_wave = 0.0
	hud.message.text = "Done"
	hud.show_hint("")
	hud.play("great")
	hud.buzz(25)


## The first two boards always show a square that can be worked out.
func _guide() -> void:
	if level > 2:
		return
	var found := Logic.next(cells, size)
	if not found.is_empty():
		_point_at(found)


func _point_at(found: Array) -> void:
	_glow = found[0]
	var line: int = found[4]
	_glow_line = Rect2i(0, line, size, 1) if found[3] == 0 else Rect2i(line, 0, 1, size)
	_moving = true


## Clears a wrong square, or shows a certain one and why, then fills it.
func hint() -> void:
	if done:
		return
	for cell in cells.size():
		if cells[cell] != 0 and cells[cell] != answer[cell]:
			hints += 1
			_trail.append(Vector2i(cell, cells[cell]))
			_put(cell, 0)
			_glow = cell
			hud.show_hint("THIS ONE WAS WRONG", 3.0)
			return
	var found := Logic.next(cells, size)
	if found.is_empty():
		return
	if _glow == found[0] and _rest > 0.2:
		_trail.append(Vector2i(_glow, 0))
		_put(_glow, found[1])
		return
	hints += 1
	_rest = 9.0
	_point_at(found)
	hud.play("tick", 1.4)
	var kind := "disc" if found[1] == 1 else "ring"
	match found[2]:
		Logic.RUN:
			hud.show_hint("A %s here, or it makes three" % kind, 6.0)
		Logic.COUNT:
			hud.show_hint("This line needs only %ss now" % kind, 6.0)
		_:
			hud.show_hint("Only a %s lets this line work out" % kind, 6.0)


func advance(delta: float) -> void:
	if not done:
		_time += delta
	if _rest < SETTLE:
		_rest += delta
		if _rest >= SETTLE and not done:
			# One at a time: a board full of marks says nothing.
			_bad = _breaks().slice(0, 1)
			_moving = true
			if not _bad.is_empty():
				slips += 1
				hud.play("hit", 0.8)
				hud.buzz(25)
				var strip: Rect2i = _bad[0]
				hud.show_hint("THREE ALIKE TOGETHER" if maxi(strip.size.x, strip.size.y) == 3 else "TOO MANY ALIKE IN THIS LINE", 3.0)
	if _moving:
		for i in _age.size():
			_age[i] += delta
	if done and _wave < WIN_TIME:
		_wave += delta
		if _wave >= WIN_TIME:
			var detail := "Time %d:%02d" % [int(_time) / 60, int(_time) % 60]
			if hints > 0:
				detail += "   %d hint%s" % [hints, "" if hints == 1 else "s"]
			hud.cleared(level, "PERFECT" if hints + slips == 0 else "SOLVED", detail)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	var room := hud.area()
	if room != _seen:
		_seen = room
		_moving = true
		var wide := (room.size.x - 20.0) / 2.0
		for i in 2:
			var button: Button = [_undo, _hint][i]
			button.position = Vector2(room.position.x + i * (wide + 20.0), room.end.y - BUTTONS)
			button.size = Vector2(wide, BUTTONS)
		room.size.y -= BUTTONS + 24.0
		# Small boards stay small enough to take in at a glance.
		var side := minf(minf(room.size.x, room.size.y), size * 150.0)
		_input.rect = Rect2(room.get_center() - Vector2(side, side) / 2.0, Vector2(side, side))
	if _input.show_cursor or _input.show_cursor != _had_cursor:
		_had_cursor = _input.show_cursor
		_moving = true
	if not _moving:
		return
	queue_redraw()
	_moving = done and _wave < WIN_TIME
	for age in _age:
		if age < POP_TIME:
			_moving = true
			break


func _draw() -> void:
	var rect := _input.rect
	var side := rect.size.x / size
	for i in cells.size():
		var at := rect.position + Vector2(i % size, i / size) * side
		_box.bg_color = Color(0.25, 0.25, 0.25) if given[i] else Color.BLACK
		_box.border_color = Color(0.25, 0.25, 0.25) if given[i] else Color(0.42, 0.42, 0.42)
		_box.set_border_width_all(3)
		_box.set_corner_radius_all(int(side * 0.12))
		draw_style_box(_box, Rect2(at, Vector2(side, side)).grow(-side * 0.04))
		if cells[i] == 0:
			continue
		var pop := clampf(_age[i] / POP_TIME, 0.0, 1.0)
		var radius := side * 0.31 * (1.0 + sin(pop * PI) * 0.2)
		if done:
			var late := _wave - 0.05 - (i % size + i / size) * 0.06
			radius *= 1.0 + sin(clampf(late / 0.3, 0.0, 1.0) * PI) * 0.3
		var tone := Color.WHITE if given[i] else Ui.ACCENT
		at += Vector2(side, side) / 2.0
		Shapes.disc(self, at, radius, tone)
		if cells[i] == 2:
			Shapes.disc(self, at, radius * 0.62, Color(0.25, 0.25, 0.25) if given[i] else Color.BLACK)
	if done:
		return
	if _glow >= 0:
		if _glow_line.has_area():
			_frame(_glow_line, Color.WHITE, 4.0, 2.0)
		_frame(Rect2i(_glow % size, _glow / size, 1, 1), Ui.ACCENT, 8.0, 0.0)
	for strip in _bad:
		_frame(strip, Color.WHITE, 7.0, 0.0)
		# Struck through, so it cannot be taken for the frame of a hint.
		var a := rect.position + (Vector2(strip.position) + Vector2(0.5, 0.5)) * side
		var b := rect.position + (Vector2(strip.end) - Vector2(0.5, 0.5)) * side
		draw_line(a, b, Color.BLACK, 17.0)
		draw_line(a, b, Color.WHITE, 7.0)
	if _input.show_cursor:
		_frame(Rect2i(_input.cursor, Vector2i.ONE), Ui.ACCENT, 8.0, -4.0)


func _frame(strip: Rect2i, color: Color, thick: float, grow: float) -> void:
	var side := _input.rect.size.x / size
	var rect := Rect2(_input.rect.position + Vector2(strip.position) * side, Vector2(strip.size) * side).grow(grow)
	draw_rect(rect, Color.BLACK, false, thick + 8.0)
	draw_rect(rect, color, false, thick)


static func _button(text: String, action: Callable) -> Button:
	var node := Ui.button(text, Ui.Kind.OUTLINE)
	node.focus_mode = Control.FOCUS_NONE
	node.custom_minimum_size = Vector2.ZERO
	node.pressed.connect(action)
	return node
