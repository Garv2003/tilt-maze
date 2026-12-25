extends Node2D
## Hot Merge: slide equal numbers together. The newest merge becomes the hot
## tile. Merging the hot tile pays x2, and x3, x4 ... if you do it again on the
## very next swipe, so a staircase of numbers is worth more than a tidy corner.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")

const SIDE := 4
const CELLS := SIDE * SIDE
const COLD := 2  # what a hot tile pays at first
const MOST := 9
const SLIDE_TIME := 0.09
const POP_TIME := 0.2
const NOTE_TIME := 0.9
const END_TIME := 1.1  # a look at the full board before the panel
const SWIPE := 42.0
const SCALE: Array[float] = [1.0, 1.125, 1.25, 1.5, 1.667, 2.0, 2.25, 2.5]
const WAYS := {
	"ui_left": Vector2i.LEFT, "ui_right": Vector2i.RIGHT,
	"ui_up": Vector2i.UP, "ui_down": Vector2i.DOWN,
}

var rng := RandomNumberGenerator.new()
## 0 is empty, otherwise the number on the tile.
var board := PackedInt32Array()
var hot := -1  # cell of the hot tile
var heat := COLD  # what the next merge of the hot tile is multiplied by
var score := 0
var swipes := 0
var over := false

var hud := Hud.new()

var _moves: Array = []  # [from, to, number, was hot]
var _merged: Array = []  # cells that grew in the last swipe
var _fresh := -1  # cell of the tile that just appeared
var _age := 9.0  # seconds since the last swipe
var _note := ""
var _note_at := 0
var _best_tile := 0
var _taught := false
var _bump := Vector2.ZERO
var _from := Vector2.ZERO
var _finger := -1
var _dirty := true
var _seen := Rect2()
var _box := StyleBoxFlat.new()


func _ready() -> void:
	hud.setup(self, "hot_merge", "HOT MERGE")
	restart()


func restart() -> void:
	board.resize(CELLS)
	board.fill(0)
	hot = -1
	heat = COLD
	score = 0
	swipes = 0
	over = false
	_moves.clear()
	_merged.clear()
	_age = 9.0
	_note = ""
	_best_tile = 32
	_taught = false
	_bump = Vector2.ZERO
	_finger = -1
	for i in 3:
		_add_tile()
	# The first swipe can always join something.
	board[_fresh] = 0
	_fresh = -1
	var twin := -1
	for cell in CELLS:
		if board[cell] > 0:
			twin = cell
	var beside := twin + 1 if twin % SIDE < SIDE - 1 else twin - 1
	board[beside] = board[twin]
	hud.score(0)
	hud.show_hint("SWIPE TO JOIN EQUAL NUMBERS", 9999.0)
	_dirty = true


## What a swipe would do, without doing it: the bot plans with this too.
static func slide(from: PackedInt32Array, hot_at: int, heat_now: int, way: Vector2i) -> Dictionary:
	var to := PackedInt32Array()
	to.resize(CELLS)
	var moves := []
	var merged := []
	var gain := 0
	var hot_now := hot_at
	var chained := false
	var changed := false
	var step := way.x + way.y * SIDE
	for line in SIDE:
		# `spot` walks from the wall the tiles slide towards.
		var spot := line * SIDE if way.x != 0 else line
		if way.x > 0:
			spot += SIDE - 1
		elif way.y > 0:
			spot += SIDE * (SIDE - 1)
		var free := spot
		var last := -1  # cell that can still take a merge
		var last_hot := false
		for i in SIDE:
			var cell := spot - step * i
			var number := from[cell]
			if number == 0:
				continue
			var is_hot := cell == hot_at
			if last >= 0 and to[last] == number:
				to[last] = number * 2
				merged.append(last)
				moves.append([cell, last, number, is_hot])
				if is_hot or last_hot:
					gain += number * 2 * heat_now
					hot_now = last
					chained = true
				else:
					gain += number * 2
				last = -1
				changed = true
				continue
			to[free] = number
			moves.append([cell, free, number, is_hot])
			if is_hot:
				hot_now = free
			changed = changed or free != cell
			last = free
			last_hot = is_hot
			free -= step
	if not chained and not merged.is_empty():
		hot_now = merged[0]
		for cell in merged:
			if to[cell] > to[hot_now]:
				hot_now = cell
	return {
		"board": to, "hot": hot_now, "gain": gain, "chained": chained, "changed": changed,
		"heat": mini(heat_now + 1, MOST) if chained else COLD, "moves": moves, "merged": merged,
	}


func can_move() -> bool:
	for cell in CELLS:
		if board[cell] == 0:
			return true
		if cell % SIDE < SIDE - 1 and board[cell] == board[cell + 1]:
			return true
		if cell < CELLS - SIDE and board[cell] == board[cell + SIDE]:
			return true
	return false


func swipe(way: Vector2i) -> void:
	if over:
		return
	var result := slide(board, hot, heat, way)
	_dirty = true
	if not result.changed:
		_bump = Vector2(way) * 12.0
		hud.play("tick", 0.6)
		return
	var paid := heat
	board = result.board
	hot = result.hot
	heat = result.heat
	_moves = result.moves
	_merged = result.merged
	_age = 0.0
	swipes += 1
	if _merged.is_empty():
		hud.play("whoosh")
	else:
		score += result.gain
		hud.score(score)
		_note_at = hot
		_note = "+%d" % result.gain
		var spot := _middle(hot)
		if result.chained:
			hud.play("good", SCALE[mini(paid - COLD, SCALE.size() - 1)])
			hud.buzz(16)
			hud.burst(spot, Ui.ACCENT, 5 + paid * 2)
			if paid >= 5:
				hud.play("great", SCALE[mini(paid - 5, SCALE.size() - 1)])
				hud.shake(paid)
		else:
			hud.play("tap", 1.0 + log(board[hot]) * 0.08)
			hud.buzz(8)
		_teach(result.chained)
		if board[hot] > _best_tile:
			_best_tile = board[hot]
			hud.play("great")
			hud.burst(spot, Color.WHITE, 14)
			hud.show_hint("FIRST %d!" % _best_tile, 2.0)
	_add_tile()
	if not can_move():
		over = true
		hud.show_hint("NO MOVES LEFT")


func _teach(chained: bool) -> void:
	if _taught:
		return
	if chained:
		_taught = true
		hud.show_hint("AGAIN RIGHT AWAY PAYS EVEN MORE", 6.0)
	else:
		hud.show_hint("NOW JOIN THE ROUND TILE: IT PAYS MORE", 9999.0)


func _add_tile() -> void:
	var free: Array[int] = []
	for cell in CELLS:
		if board[cell] == 0:
			free.append(cell)
	if free.is_empty():
		return
	_fresh = free[rng.randi_range(0, free.size() - 1)]
	board[_fresh] = 4 if rng.randf() < 0.1 else 2


func advance(delta: float) -> void:
	if _age > NOTE_TIME + END_TIME and _bump == Vector2.ZERO:
		return
	_age += delta
	_bump = _bump.move_toward(Vector2.ZERO, delta * 110.0)
	_dirty = true
	if over and _age >= END_TIME and not hud.is_open():
		_age = 9.0
		hud.finish(score)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	var now := hud.fit(Vector2.ONE)
	if _dirty or now != _seen:
		_seen = now
		_dirty = false
		queue_redraw()


## Swipes count as soon as the finger has gone far enough, not on release.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and _finger == -1:
			_finger = event.index
			_from = event.position
		elif not event.pressed and event.index == _finger:
			_finger = -1
	elif event is InputEventScreenDrag and event.index == _finger:
		var by: Vector2 = event.position - _from
		if by.length() >= SWIPE:
			_finger = -2  # one swipe per touch
			if absf(by.x) > absf(by.y):
				swipe(Vector2i(int(signf(by.x)), 0))
			else:
				swipe(Vector2i(0, int(signf(by.y))))
	for action in WAYS:
		if event.is_action_pressed(action):
			swipe(WAYS[action])


func _middle(cell: int) -> Vector2:
	var field := hud.fit(Vector2.ONE)
	var side := field.size.x / SIDE
	return field.position + (Vector2(cell % SIDE, cell / SIDE) + Vector2(0.5, 0.5)) * side


func _draw() -> void:
	var field := hud.fit(Vector2.ONE)
	var side := field.size.x / SIDE
	for cell in CELLS:
		_plate(_middle(cell), side * 0.9, side * 0.14, Color(0.11, 0.11, 0.11))
	if _age < SLIDE_TIME:
		var t := _age / SLIDE_TIME
		# The hot tile last, so nothing slides over it.
		for pass_hot in [false, true]:
			for move in _moves:
				if move[3] == pass_hot:
					_tile(_middle(move[0]).lerp(_middle(move[1]), t), side, move[2], move[3], 1.0)
		return
	var pop := clampf((_age - SLIDE_TIME) / POP_TIME, 0.0, 1.0)
	for cell in CELLS:
		if board[cell] == 0 or cell == hot:
			continue
		var size := 1.0
		if cell == _fresh and swipes > 0:
			size = lerpf(0.3, 1.0, pop)
		elif cell in _merged:
			size = 1.0 + sin(pop * PI) * 0.14
		_tile(_middle(cell) + _bump, side, board[cell], false, size)
	if hot >= 0:
		_tile(_middle(hot) + _bump, side, board[hot], true, 1.0 + (sin(pop * PI) * 0.18 if hot in _merged else 0.0))
	if _note != "" and _age < NOTE_TIME:
		var up := _age / NOTE_TIME
		var at := _middle(_note_at) + Vector2(0, -side * (0.42 + up * 0.35))
		at.y = maxf(at.y, field.position.y + 10.0)
		_text(at, _note, 46, Color(1, 1, 1, minf(1.0, (1.0 - up) * 3.0)), 14)


## Bigger numbers are brighter. The hot tile has the colour, a round shape and
## a badge with what it pays.
func _tile(at: Vector2, side: float, number: int, is_hot: bool, size: float) -> void:
	var wide := side * 0.9 * size
	var step := log(number) / log(2.0)
	var tone := lerpf(0.32, 1.0, clampf((step - 1.0) / 7.0, 0.0, 1.0))
	var fill := Ui.ACCENT if is_hot else Color(tone, tone, tone)
	var ink := Color.BLACK if is_hot or tone > 0.55 else Color.WHITE
	if is_hot:
		_plate(at, wide + 12.0, wide * 0.5 + 6.0, Color.BLACK)
	_plate(at, wide, wide * (0.5 if is_hot else 0.15), fill)
	if number >= 512 and not is_hot:
		_box.draw_center = false
		_box.border_color = Color.BLACK
		_box.set_border_width_all(5)
		_box.set_corner_radius_all(int(wide * 0.1))
		draw_style_box(_box, Rect2(at - Vector2(wide, wide) * 0.43, Vector2(wide, wide) * 0.86))
		_box.draw_center = true
		_box.set_border_width_all(0)
	var digits := str(number).length()
	_text(at, str(number), int(side * [0.46, 0.46, 0.42, 0.34, 0.28, 0.23][mini(digits, 5)] * size), ink)
	if is_hot:
		var badge := at + Vector2(wide, -wide) * 0.36
		draw_circle(badge, side * 0.21, Color.BLACK, true, -1.0, true)
		draw_circle(badge, side * 0.18, Ui.ACCENT, false, 4.0, true)
		_text(badge, "x%d" % heat, int(side * 0.2), Color.WHITE)


func _plate(at: Vector2, wide: float, radius: float, color: Color) -> void:
	_box.bg_color = color
	_box.set_corner_radius_all(int(radius))
	draw_style_box(_box, Rect2(at - Vector2(wide, wide) / 2.0, Vector2(wide, wide)))


func _text(at: Vector2, text: String, size: int, color: Color, edge := 0) -> void:
	var font := ThemeDB.fallback_font
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var from := at + Vector2(-wide / 2.0, size * 0.36)
	if edge > 0:
		draw_string_outline(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, edge, Color(0, 0, 0, color.a))
	draw_string(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
