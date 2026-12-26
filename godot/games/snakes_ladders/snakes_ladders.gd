extends "res://shared/board_race.gd"
## Snakes and Ladders: up the ladders, down the snakes, and the exact number to
## land on 100. All luck, so everybody has the same chance.

const LAST := 100
const LADDERS := {3: 24, 9: 31, 14: 34, 29: 51, 40: 62, 47: 75, 65: 85, 71: 92}
const SNAKES := {98: 64, 95: 73, 89: 68, 82: 58, 60: 38, 55: 25, 43: 22, 33: 13}
const SKIN := Color(0.6, 0.6, 0.6)
const SWAY := 0.2  # how far a snake winds, in squares

var square: Array[int] = [1, 1, 1, 1]
var _bodies := {}  # head square -> the line of a snake


func _ready() -> void:
	for head in SNAKES:
		_bodies[head] = _wind(middle(head), middle(SNAKES[head]))
	open_race("snakes_ladders", "Snakes and Ladders")


func place_pieces() -> void:
	square = [1, 1, 1, 1]


## The middle of a numbered square; rows run left and right in turn from below.
static func middle(number: int) -> Vector2:
	var row := (number - 1) / 10
	var column := (number - 1) % 10
	return Vector2((column if row % 2 == 0 else 9 - column) + 0.5, 9.5 - row)


static func _wind(from: Vector2, to: Vector2) -> PackedVector2Array:
	var line := PackedVector2Array()
	var side := (to - from).normalized().orthogonal()
	var waves := maxf(1.0, roundf(from.distance_to(to) / 1.6))
	for i in 33:
		var part := i / 32.0
		# The head and the tail end lie still in the middle of their squares.
		line.append(from.lerp(to, part) + side * sin(part * waves * PI) * SWAY * minf(1.0, (1.0 - part) * 4.0))
	return line


func moves(who: int, by: int) -> Array[int]:
	var found: Array[int] = []
	if square[who] + by <= LAST:
		found.append(0)
	return found


func move(who: int, _piece: int, by: int) -> bool:
	var from := square[who]
	var way := []
	for number in range(from, from + by + 1):
		way.append(middle(number))
	hop(who, 0, way, 0.14)
	var to := from + by
	if LADDERS.has(to):
		slide(who, 0, PackedVector2Array([middle(to), middle(LADDERS[to])]), 0.6, _show.bind(who, true))
		to = LADDERS[to]
	elif SNAKES.has(to):
		slide(who, 0, _bodies[to], 0.8, _show.bind(who, false))
		to = SNAKES[to]
	square[who] = to
	return false


func _show(who: int, up: bool) -> void:
	hud.message.text = "Up the ladder" if up else "Snake!"
	hud.play("great" if up else "bad", 1.0 if seats.human[who] else 0.85)
	if seats.human[who]:
		hud.buzz(20 if up else 50)
		if not up:
			hud.shake(6.0)


func has_won(who: int) -> bool:
	return square[who] == LAST


func why_stuck(who: int, _by: int) -> String:
	return "Needs %d or less" % (LAST - square[who]) if square[who] < LAST - 1 else "Needs a 1"


func standing(who: int) -> String:
	return str(square[who])


func summary() -> String:
	var lines := PackedStringArray()
	for who in 4:
		if who != winner:
			lines.append("%s %d" % [Seats.NAMES[who], square[who]])
	return ",  ".join(lines)


func _screen(at: Vector2) -> Vector2:
	return board.position + at * board.size.x / 10.0


func piece_at(who: int, _piece: int) -> Vector2:
	return _screen(middle(square[who]))


## Everything of one kind is drawn together, which costs far fewer draw calls.
func draw_board() -> void:
	var cell := board.size.x / 10.0
	var font := ThemeDB.fallback_font
	var corner := Vector2(cell, cell) / 2.0
	for number in range(1, LAST + 1):
		var box := Rect2(_screen(middle(number)) - corner, corner * 2.0).grow(-1.5)
		draw_rect(box, Color(0.2, 0.2, 0.2) if number % 2 == 0 else Color(0.12, 0.12, 0.12))
	for number in range(1, LAST + 1):
		draw_string(font, _screen(middle(number)) - corner + Vector2(6, 22), str(number), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.7, 0.7, 0.7))
	for foot in LADDERS:
		_ladder(_screen(middle(foot)), _screen(middle(LADDERS[foot])), cell)
	var bodies := []
	for head in SNAKES:
		var line := PackedVector2Array()
		for at in _bodies[head]:
			line.append(_screen(at))
		bodies.append(line)
		_snake(line, cell)
	for line in bodies:
		_face(line, cell)


func _ladder(from: Vector2, to: Vector2, cell: float) -> void:
	var up := (to - from).normalized()
	var side := up.orthogonal() * cell * 0.17
	var rungs := int(from.distance_to(to) / (cell * 0.34))
	for edge in [true, false]:
		var ink := Color.BLACK if edge else Color.WHITE
		var wide := 13.0 if edge else 5.0
		for i in range(1, rungs):
			var at := from.lerp(to, float(i) / rungs)
			draw_line(at - side, at + side, ink, wide)
		for way in [side, -side]:
			draw_line(from + way, to + way, ink, wide)


## The body, thinner towards the tail.
func _snake(line: PackedVector2Array, cell: float) -> void:
	for more in [4.0, 0.0]:
		var left := PackedVector2Array()
		var right := PackedVector2Array()
		for i in line.size():
			var along := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
			var side: Vector2 = along.orthogonal() * (cell * lerpf(0.13, 0.04, i / 32.0) + more)
			left.append(line[i] + side)
			right.append(line[i] - side)
		right.reverse()
		left.append(line[-1] + (line[-1] - line[-2]).normalized() * (cell * 0.12 + more))
		left.append_array(right)
		draw_colored_polygon(left, Color.BLACK if more > 0.0 else SKIN)
	var ahead := (line[0] - line[2]).normalized()
	draw_line(line[0], line[0] + ahead * cell * 0.36, Color.WHITE, 4.0)


func _face(line: PackedVector2Array, cell: float) -> void:
	for i in range(3, 30, 3):
		Shapes.disc(self, line[i], cell * lerpf(0.075, 0.03, i / 31.0), Color.BLACK)
	var ahead := (line[0] - line[2]).normalized()
	Shapes.disc(self, line[0], cell * 0.25, Color.BLACK)
	Shapes.disc(self, line[0], cell * 0.21, SKIN)
	for way in [0.09, -0.09]:
		Shapes.disc(self, line[0] + ahead.orthogonal() * cell * way + ahead * cell * 0.04, cell * 0.055, Color.BLACK)


func draw_pieces(canvas: CanvasItem) -> void:
	if phase == Phase.LOBBY:
		return
	var cell := board.size.x / 10.0
	for i in 4:
		# Whoever is on the move is drawn last, on top.
		var who := (seat + 1 + i) % 4
		var at := middle(square[who])
		var radius := cell * 0.3
		var here := range(4).filter(func(other: int) -> bool: return square[other] == square[who] and not moving(other, 0))
		if moving(who, 0):
			at = shown_at(who, 0, at)
			radius = cell * 0.36
		elif here.size() > 1:
			at += Vector2.from_angle(TAU * here.find(who) / here.size() + PI * 0.75) * 0.25
			radius = cell * 0.2
		Shapes.disc(canvas, _screen(at), radius * 1.4, Color.BLACK)
		Seats.mark(canvas, who, _screen(at), radius, Ui.ACCENT if who == seat else Color.WHITE)
