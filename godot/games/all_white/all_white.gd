extends Node2D
## All White: tapping a tile flips it and its neighbours. Turn the board white.
## Boards are made by tapping a white board, so every one can be solved.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const GridInput := preload("res://shared/grid_input.gd")
const Save := preload("res://shared/save.gd")

var level := 1
var size := 3
var white: Array[bool] = []
var par := 0
var taps := 0
## The tiles that solve the board as dealt.
var answer: Array[int] = []

var hud := Hud.new()

var _input := GridInput.new()
var _box := StyleBoxFlat.new()


func _ready() -> void:
	hud.setup(self, "all_white", "ALL WHITE", "MAKE EVERY TILE WHITE")
	hud.next.connect(func() -> void: deal(level + 1))
	_input.instant = true
	_input.tapped.connect(func(at: Vector2i) -> void: tap(at.y * size + at.x))
	add_child(_input)
	deal(Save.best("all_white") + 1)


func restart() -> void:
	deal(level)


## The level number is the seed, so everyone gets the same boards.
func deal(number: int) -> void:
	level = number
	size = 3 if level <= 5 else 4 if level <= 20 else 5
	taps = 0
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
	_input.cells = Vector2i(size, size)
	hud.title.text = "BOARD %d" % level
	_update()


func solved() -> bool:
	return false not in white


func tap(tile: int) -> void:
	if solved():
		return
	_flip(tile)
	taps += 1
	_update()
	hud.play("tap", 1.0 + white.count(true) * 0.03)
	hud.buzz()
	if solved():
		hud.cleared(level, "PERFECT" if taps <= par else "SOLVED", "%d TAPS   TARGET %d" % [taps, par])


func _flip(tile: int) -> void:
	var at := Vector2i(tile % size, tile / size)
	for step in [Vector2i.ZERO, Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		var to: Vector2i = at + step
		if Rect2i(0, 0, size, size).has_point(to):
			white[to.y * size + to.x] = not white[to.y * size + to.x]


func _update() -> void:
	hud.message.text = "%d / %d" % [taps, par]
	queue_redraw()


func _process(_delta: float) -> void:
	refresh()


func refresh() -> void:
	var room := hud.fit(Vector2.ONE)
	if room != _input.rect or _input.show_cursor:
		_input.rect = room
		queue_redraw()


func _draw() -> void:
	var board := _input.rect
	var cell := board.size.x / size
	_box.border_color = Color.WHITE
	_box.set_border_width_all(4)
	_box.set_corner_radius_all(int(cell * 0.12))
	for tile in white.size():
		var at := board.position + Vector2(tile % size, tile / size) * cell
		_box.bg_color = Color.WHITE if white[tile] else Color.BLACK
		draw_style_box(_box, Rect2(at, Vector2(cell, cell)).grow(-cell * 0.05))
	_input.draw_cursor(self)
