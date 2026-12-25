extends Node2D
## All White: tapping a tile flips it and its neighbours. Turn the board white.
## Boards are made by tapping a white board, so every one can be solved.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Save := preload("res://shared/save.gd")

const NEXT_DELAY := 0.8

var level := 1
var size := 3
var white: Array[bool] = []
var par := 0
var taps := 0
## The tiles that solve the board as dealt.
var answer: Array[int] = []

var _next := 0.0
var _hud := Ui.Hud.new()
var _box := StyleBoxFlat.new()


func _ready() -> void:
	_hud.back.connect(func() -> void: exit_requested.emit())
	add_child(_hud)
	deal(Save.best("all_white") + 1)


## The level number is the seed, so everyone gets the same boards.
func deal(number: int) -> void:
	level = number
	size = 3 if level <= 5 else 4 if level <= 20 else 5
	taps = 0
	_next = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = level
	white.resize(size * size)
	while true:
		white.fill(true)
		answer.clear()
		while answer.size() < mini(2 + level / 3, size * size / 2):
			var tile := rng.randi_range(0, size * size - 1)
			if tile not in answer:
				answer.append(tile)
				_flip(tile)
		if not solved():
			break
	par = answer.size()
	_hud.title.text = "BOARD %d" % level
	_update()


func solved() -> bool:
	return false not in white


func tap(tile: int) -> void:
	if solved():
		return
	_flip(tile)
	taps += 1
	_update()
	Input.vibrate_handheld(12)
	if solved():
		Save.submit("all_white", level)
		_next = NEXT_DELAY


func _flip(tile: int) -> void:
	var at := Vector2i(tile % size, tile / size)
	for step in [Vector2i.ZERO, Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		var to: Vector2i = at + step
		if Rect2i(0, 0, size, size).has_point(to):
			white[to.y * size + to.x] = not white[to.y * size + to.x]


func _update() -> void:
	_hud.message.text = "SOLVED" if solved() else "TAPS %d   TARGET %d" % [taps, par]
	queue_redraw()


func _process(delta: float) -> void:
	if _next > 0.0:
		_next -= delta
		if _next <= 0.0:
			deal(level + 1)


func _board() -> Rect2:
	var view := get_viewport_rect().size
	var side := minf(view.x - 90.0, view.y - 420.0)
	return Rect2((view - Vector2(side, side)) / 2.0, Vector2(side, side))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed and _board().has_point(event.position):
		var at := Vector2i((event.position - _board().position) / _board().size * size)
		at = at.clampi(0, size - 1)
		tap(at.y * size + at.x)


func _draw() -> void:
	var board := _board()
	var cell := board.size.x / size
	_box.border_color = Color.WHITE
	_box.set_border_width_all(4)
	_box.set_corner_radius_all(int(cell * 0.12))
	for tile in white.size():
		var at := board.position + Vector2(tile % size, tile / size) * cell
		_box.bg_color = Color.WHITE if white[tile] else Color.BLACK
		draw_style_box(_box, Rect2(at, Vector2(cell, cell)).grow(-cell * 0.05))
