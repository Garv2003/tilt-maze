extends Node2D
## Six Pack: every row, column and 3x2 block holds the numbers 1 to 6. Later
## boards add dotted cages whose numbers add up to the small one in the corner.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Save := preload("res://shared/save.gd")
const Logic := preload("res://games/six_pack/logic.gd")

const SIDE := 6
const CELLS := 36
const PAD := 108.0  # height of the number keys
const BUTTONS := 92.0
const GAP := 16.0
const POP_TIME := 0.3
const WRONG_TIME := 1.1
const WIN_TIME := 1.6
const LESSONS := [
	"Every block holds 1 to 6. Tap a number",
	"ROWS AND COLUMNS HOLD 1 TO 6 TOO",
	"TAP A SQUARE, THEN A NUMBER",
]
const WAYS := {
	"ui_left": Vector2i.LEFT, "ui_right": Vector2i.RIGHT,
	"ui_up": Vector2i.UP, "ui_down": Vector2i.DOWN,
}

static var _boards := PackedStringArray()

var level := 1
var answer := PackedByteArray()
var given := PackedByteArray()  # 1 where the number was there from the start
var cells := PackedByteArray()
var notes := PackedInt32Array()  # small pencil numbers, as bits
var cages: Array = []  # [[cells, sum], ...]
var mistakes := 0
var hints := 0
var noting := false
var picked := -1
var done := false

var hud := Hud.new()

var _cage_of := PackedInt32Array()
var _age := PackedFloat32Array()  # negative while a ripple is on its way
var _house: Array = []  # squares a hint points at
var _told := -1  # square the last hint explained
var _wrong := Vector2i(-1, 0)  # square and the number that does not fit
var _wrong_age := 9.0
var _wave := 0.0
var _moving := true
var _seen := Rect2()
var _board := Rect2()
var _box := StyleBoxFlat.new()
var _keys: Array[Button] = []
var _note := _button("Notes", toggle_notes)
var _hint := _button("Hint", hint)


func _ready() -> void:
	hud.setup(self, "six_pack", "SIX PACK")
	hud.next.connect(func() -> void: deal(level + 1))
	for number in range(1, SIDE + 1):
		var key := _button(str(number), press.bind(number))
		key.add_theme_font_size_override("font_size", 54)
		_keys.append(key)
		hud.add_child(key)
	hud.add_child(_note)
	hud.add_child(_hint)
	deal(Save.best("six_pack") + 1)
	refresh()


func restart() -> void:
	deal(level)


static func boards() -> PackedStringArray:
	if _boards.is_empty():
		_boards = FileAccess.get_file_as_string("res://games/six_pack/levels.txt").replace("\r", "").strip_edges().split("\n")
	return _boards


## [answer, given, cages] of a level. After the last board the harder half
## comes round again, mirrored and with 1 to 6 traded for 6 to 1.
static func board(number: int) -> Array:
	var all := boards()
	var index := number - 1
	var turn := 0
	if index >= all.size():
		var half := all.size() / 2
		turn = 1 + (index - all.size()) / half % 7
		index = half + (index - all.size()) % half
	var parts := all[index].split("|")
	var right := PackedByteArray()
	var fixed := PackedByteArray()
	var marks := ""
	for cell in CELLS:
		var at := Vector2i(cell % SIDE, cell / SIDE)
		if turn & 1:
			at.x = SIDE - 1 - at.x
		if turn & 2:
			at.y = SIDE - 1 - at.y
		var from := at.y * SIDE + at.x
		var letter := parts[0][from]
		var value := "123456".find(letter) + 1
		fixed.append(int(value > 0))
		if value == 0:
			value = "abcdef".find(letter) + 1
		right.append(7 - value if turn & 4 else value)
		if parts.size() > 1:
			marks += parts[1][from]
	return [right, fixed, Logic.cages(marks, right)]


func deal(number: int) -> void:
	level = number
	var now := board(level)
	answer = now[0]
	given = now[1]
	cages = now[2]
	cells.resize(CELLS)
	notes.resize(CELLS)
	notes.fill(0)
	_age.resize(CELLS)
	_age.fill(9.0)
	_cage_of.resize(CELLS)
	_cage_of.fill(-1)
	for i in cages.size():
		for cell in cages[i][0]:
			_cage_of[cell] = i
	for cell in CELLS:
		cells[cell] = answer[cell] if given[cell] else 0
	mistakes = 0
	hints = 0
	done = false
	picked = -1
	_house = []
	_told = -1
	_wrong = Vector2i(-1, 0)
	_wrong_age = 9.0
	_wave = 0.0
	if noting:
		toggle_notes()
	hud.title.text = "BOARD %d" % level
	var lesson: String = LESSONS[level - 1] if level <= LESSONS.size() else ""
	if not cages.is_empty() and level < 30:
		lesson = "EACH DOTTED CAGE ADDS UP TO ITS NUMBER"
	hud.show_hint(lesson, 9999.0)
	_guide()
	_count()
	_moving = true


func toggle_notes() -> void:
	noting = not noting
	Ui.style(_note, Ui.Kind.ACCENT if noting else Ui.Kind.OUTLINE)
	_note.text = "Notes on" if noting else "Notes"
	hud.play("tick")


func pick(cell: int) -> void:
	if done:
		return
	picked = cell
	_moving = true
	hud.play("tick")


## A number key: writes in the picked square, or a small note.
func press(number: int) -> void:
	if done:
		return
	_moving = true
	if picked < 0:
		hud.show_hint("TAP A SQUARE FIRST", 2.0)
		hud.play("tick", 0.6)
		return
	if cells[picked] > 0:
		hud.play("tick", 0.6)
		return
	if noting:
		notes[picked] ^= 1 << number - 1
		hud.play("tick", 1.0 + number * 0.08)
		return
	if number != answer[picked]:
		mistakes += 1
		_wrong = Vector2i(picked, number)
		_wrong_age = 0.0
		hud.play("hit")
		hud.buzz(40)
		hud.shake(6)
		hud.show_hint(_why_not(picked, number), 3.0)
		return
	_place(number)


## Says which rule a wrong number breaks, if one can be seen.
func _why_not(cell: int, number: int) -> String:
	for index in Logic.houses().size():
		var house: Array = Logic.houses()[index]
		if cell in house:
			for other in house:
				if cells[other] == number:
					return "That %s already has a %d" % ["row" if index < 6 else "column" if index < 12 else "block", number]
	return "Not a %d here" % number


func _place(number: int) -> void:
	cells[picked] = number
	notes[picked] = 0
	_age[picked] = 0.0
	_house = []
	_told = -1
	_wrong = Vector2i(-1, 0)
	for other in Logic.peers(picked):
		notes[other] &= ~(1 << number - 1)
	hud.buzz(8)
	_count()
	if cells.count(0) == 0:
		_win()
		return
	var whole := false
	for house in Logic.houses():
		if picked in house and house.all(func(cell: int) -> bool: return cells[cell] > 0):
			whole = true
			# A ripple runs out from the square that finished it.
			for cell in house:
				_age[cell] = -0.05 * (absi(cell % SIDE - picked % SIDE) + absi(cell / SIDE - picked / SIDE))
	if whole:
		hud.play("good", 1.0 + 1.0 * (CELLS - cells.count(0)) / CELLS)
		hud.buzz(16)
	else:
		hud.play("tap", 1.0 + (CELLS - cells.count(0)) * 0.02)
	_guide()


func _win() -> void:
	done = true
	picked = -1
	_wave = 0.0
	hud.message.text = "Done"
	hud.show_hint("")
	hud.play("great")
	hud.buzz(25)


func _count() -> void:
	hud.message.text = "%d left" % cells.count(0)
	for number in range(1, SIDE + 1):
		_keys[number - 1].modulate.a = 0.3 if cells.count(number) == SIDE else 1.0


## The first two boards always pick the next square for you.
func _guide() -> void:
	if level <= 2:
		var found := _next()
		if not found.is_empty():
			picked = found[0]
			_house = Logic.houses()[found[3]] if found[3] >= 0 else []


func _next() -> Array:
	return Logic.next(cells, Logic.candidates(cells), cages)


## First shows a square that can be worked out and where to look, then fills it.
func hint() -> void:
	if done:
		return
	_moving = true
	var found := _next()
	if found.is_empty():
		return
	if _told == found[0]:
		picked = found[0]
		_place(found[1])
		return
	hints += 1
	picked = found[0]
	_told = picked
	_house = Logic.houses()[found[3]] if found[3] >= 0 else []
	hud.play("tick", 1.4)
	var where := "" if found[3] < 0 else "row" if found[3] < 6 else "column" if found[3] < 12 else "block"
	if found[2] == Logic.SUM:
		hud.show_hint("The cage sums settle this square", 6.0)
	elif where != "":
		hud.show_hint("Only place for a %d in this %s" % [found[1], where], 6.0)
	else:
		hud.show_hint("Only one number fits here", 6.0)


func advance(delta: float) -> void:
	if _wrong_age < WRONG_TIME:
		_wrong_age += delta
		_moving = true
	if _moving:
		for i in CELLS:
			_age[i] += delta
	if done and _wave < WIN_TIME:
		_wave += delta
		if _wave >= WIN_TIME:
			var detail := "No mistakes" if mistakes == 0 else "1 mistake" if mistakes == 1 else "%d mistakes" % mistakes
			if hints > 0:
				detail += "   %d hint%s" % [hints, "" if hints == 1 else "s"]
			hud.cleared(level, "PERFECT" if mistakes + hints == 0 else "GREAT" if mistakes <= 2 else "SOLVED", detail)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	var room := hud.area()
	if room != _seen:
		_seen = room
		_moving = true
		var low := PAD + BUTTONS + GAP * 2.0
		var side := minf(room.size.x, room.size.y - low)
		_board = Rect2(room.get_center().x - side / 2.0, room.position.y + (room.size.y - low - side) / 2.0, side, side)
		var wide := (room.size.x - GAP * 5.0) / 6.0
		for i in SIDE:
			_keys[i].position = Vector2(room.position.x + i * (wide + GAP), room.end.y - PAD - BUTTONS - GAP)
			_keys[i].size = Vector2(wide, PAD)
		wide = (room.size.x - GAP) / 2.0
		for i in 2:
			var button: Button = [_note, _hint][i]
			button.position = Vector2(room.position.x + i * (wide + GAP), room.end.y - BUTTONS)
			button.size = Vector2(wide, BUTTONS)
	if not _moving:
		return
	queue_redraw()
	_moving = done and _wave < WIN_TIME
	for age in _age:
		if age < POP_TIME:
			_moving = true
			break


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and _board.has_point(event.position):
			var at := Vector2i((event.position - _board.position) / _board.size * SIDE).clampi(0, SIDE - 1)
			pick(at.y * SIDE + at.x)
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var number: int = event.keycode - KEY_0
		if event.keycode >= KEY_KP_1 and event.keycode <= KEY_KP_6:
			number = event.keycode - KEY_KP_0
		if number >= 1 and number <= SIDE:
			press(number)
			return
		if event.keycode == KEY_N:
			toggle_notes()
			return
	# Space jumps to the next empty square.
	if event.is_action_pressed("ui_accept") and not done:
		for i in range(1, CELLS + 1):
			var cell := posmod(picked + i, CELLS)
			if cells[cell] == 0:
				pick(cell)
				return
	for action in WAYS:
		if event.is_action_pressed(action, true):
			var at := Vector2i(maxi(picked, 0) % SIDE, maxi(picked, 0) / SIDE)
			if picked >= 0:
				at = (at + WAYS[action] + Vector2i(SIDE, SIDE)) % SIDE
			pick(at.y * SIDE + at.x)


# --- Drawing ---

func _draw() -> void:
	var side := _board.size.x / SIDE
	var same := cells[picked] if picked >= 0 else 0
	for cell in CELLS:
		var rect := _square(cell)
		var tone := 0.0
		if picked >= 0 and not done:
			if same > 0 and cells[cell] == same:
				tone = 0.36
			elif cell in Logic.peers(picked):
				tone = 0.13
		if cell in _house:
			tone = 0.26
		if tone > 0.0:
			draw_rect(rect, Color(tone, tone, tone))
	for i in SIDE + 1:
		if i % 3 != 0:
			draw_line(_board.position + Vector2(i * side, 0), _board.position + Vector2(i * side, _board.size.y), Ui.DIM, 2.0)
		if i % 2 != 0:
			draw_line(_board.position + Vector2(0, i * side), _board.position + Vector2(_board.size.x, i * side), Ui.DIM, 2.0)
	for i in range(0, SIDE + 1, 3):
		draw_line(_board.position + Vector2(i * side, -2), _board.position + Vector2(i * side, _board.size.y + 2), Color.WHITE, 5.0)
	for i in range(0, SIDE + 1, 2):
		draw_line(_board.position + Vector2(-2, i * side), _board.position + Vector2(_board.size.x + 2, i * side), Color.WHITE, 5.0)
	_draw_cages(side)
	for cell in CELLS:
		var at := _square(cell).get_center()
		if _cage_of[cell] >= 0:
			at.y += side * 0.07
		if cells[cell] == 0:
			if cell == _wrong.x and _wrong_age < WRONG_TIME:
				_text(at, str(_wrong.y), int(side * 0.52), Color(0.7, 0.7, 0.7))
				draw_line(at + Vector2(-side, side) * 0.26, at + Vector2(side, -side) * 0.26, Color.BLACK, 16.0)
				draw_line(at + Vector2(-side, side) * 0.26, at + Vector2(side, -side) * 0.26, Color.WHITE, 7.0)
			else:
				for bit in SIDE:
					if notes[cell] >> bit & 1:
						_text(at + Vector2((bit % 3 - 1) * side * 0.27, (bit / 3 - 0.5) * side * 0.32 + (side * 0.07 if _cage_of[cell] >= 0 else 0.0)), str(bit + 1), int(side * 0.27), Color(0.85, 0.85, 0.85))
			continue
		var pop := clampf(_age[cell] / POP_TIME, 0.0, 1.0)
		var size := 1.0 + sin(pop * PI) * 0.28
		if done:
			var late := _wave - 0.05 - (cell % SIDE + cell / SIDE) * 0.07
			size += sin(clampf(late / 0.35, 0.0, 1.0) * PI) * 0.35
		_text(at, str(cells[cell]), int(side * 0.54 * size), Color.WHITE if given[cell] else Ui.ACCENT)
	if picked >= 0:
		var frame := _square(picked).grow(-3.0)
		draw_rect(frame, Color.BLACK, false, 16.0)
		draw_rect(frame, Ui.ACCENT, false, 8.0)


## Dotted lines just inside the squares, open between squares of one cage.
func _draw_cages(side: float) -> void:
	var inset := side * 0.075
	for i in cages.size():
		var first: int = cages[i][0][0]
		for cell in cages[i][0]:
			var rect := _square(cell)
			var x: int = cell % SIDE
			var y: int = cell / SIDE
			var left := x > 0 and _cage_of[cell - 1] == i
			var right := x < SIDE - 1 and _cage_of[cell + 1] == i
			var up := y > 0 and _cage_of[cell - SIDE] == i
			var down := y < SIDE - 1 and _cage_of[cell + SIDE] == i
			var a := rect.position + Vector2(-inset if left else inset, -inset if up else inset)
			var b := rect.end - Vector2(-inset if right else inset, -inset if down else inset)
			var tone := Color(0.66, 0.66, 0.66)
			var from := a.x + (side * 0.32 if cell == first else 0.0)
			if not up:
				draw_dashed_line(Vector2(from, rect.position.y + inset), Vector2(b.x, rect.position.y + inset), tone, 3.0, 9.0)
			if not down:
				draw_dashed_line(Vector2(a.x, rect.end.y - inset), Vector2(b.x, rect.end.y - inset), tone, 3.0, 9.0)
			if not left:
				var top := a.y + (side * 0.2 if cell == first else 0.0)
				draw_dashed_line(Vector2(rect.position.x + inset, top), Vector2(rect.position.x + inset, b.y), tone, 3.0, 9.0)
			if not right:
				draw_dashed_line(Vector2(rect.end.x - inset, a.y), Vector2(rect.end.x - inset, b.y), tone, 3.0, 9.0)
		_text(_square(first).position + Vector2(side * 0.21, side * 0.17), str(cages[i][1]), int(maxf(28.0, side * 0.26)), Color.WHITE)


func _square(cell: int) -> Rect2:
	var side := _board.size.x / SIDE
	return Rect2(_board.position + Vector2(cell % SIDE, cell / SIDE) * side, Vector2(side, side))


func _text(at: Vector2, text: String, points: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	draw_string(font, at + Vector2(-wide / 2.0, points * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, points, color)


static func _button(text: String, action: Callable) -> Button:
	var node := Ui.button(text, Ui.Kind.OUTLINE)
	node.focus_mode = Control.FOCUS_NONE
	node.custom_minimum_size = Vector2.ZERO
	node.pressed.connect(action)
	return node
