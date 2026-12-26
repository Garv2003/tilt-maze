extends Control
## Seats that play together: shared lives and score, or two sides of two.
## It sits on top of seats.gd. Listen to `pressed` and `released` and read
## `held` here instead of there, because this also
##
##   keeps a button held through a pause, until people have grabbed it again,
##   minds the corner of somebody who fell asleep, while others are playing,
##   lets the game steer computer corners with act().
##
## In the game: crew.setup(hud, seats) after seats.setup(hud), crew.clear() in
## restart(), crew.begin(lives) when `started` fires, and at the top of
## advance(): `if crew.waits(delta): return`.

signal pressed(seat: int)
signal released(seat: int)

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Seats := preload("res://shared/seats.gd")
const Save := preload("res://shared/save.gd")
const Shapes := preload("res://shared/shapes.gd")

const PARTNER := 0.5  # how well computers play when they are on your side
const GRAB := 2.0  # seconds to press again after a pause
const ASLEEP := 6.0  # seconds without a change before a corner is minded

var held: Array[bool] = [false, false, false, false]
var most := 0
var lives := 0
var score := 0
var sides := false  # two against two, so no shared lives
var asleep_after := ASLEEP

var _hud: Hud
var _seats: Seats
var _grab := 0.0
var _lost_grip: Array[bool] = [false, false, false, false]
var _quiet := PackedFloat32Array([0, 0, 0, 0])
var _hurt := 0.0
var _font: Font


func setup(hud: Hud, seats: Seats) -> void:
	_hud = hud
	_seats = seats
	_font = hud.title.get_theme_font("font")
	Shapes.prepare(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_PAUSABLE
	seats.pressed.connect(_on_press)
	seats.released.connect(_on_release)
	hud.add_child(self)
	hud.move_child(self, 0)


func clear() -> void:
	lives = 0
	most = 0
	score = 0
	_grab = 0.0
	_hurt = 0.0
	for seat in Seats.COUNT:
		held[seat] = false
		_lost_grip[seat] = false
		_quiet[seat] = 0.0
	queue_redraw()


## A run together. Pass 0 lives for two sides.
func begin(with_lives := 3) -> void:
	clear()
	most = with_lives
	lives = with_lives
	sides = with_lives == 0
	if not sides:
		_hud.score(0)


func add(points: int) -> void:
	score += points
	_hud.score(score)
	queue_redraw()


## Loses a life. True when that was the last one.
func lose() -> bool:
	lives -= 1
	_hurt = 1.0
	queue_redraw()
	return lives <= 0


func gain() -> bool:
	if lives >= most:
		return false
	lives += 1
	_hurt = 1.0
	queue_redraw()
	return true


## Ends a run together: one shared best score.
func finish() -> void:
	_hud.finish(score)


## The people at the bottom are side 0, those at the top side 1.
static func side(seat: int) -> int:
	return 1 if seat in [1, 2] else 0


static func partner(seat: int) -> int:
	return 3 - seat


## A point for a whole side, shown in both corners.
func side_scores(which: int, by := 1) -> void:
	for seat in Seats.COUNT:
		if side(seat) == which:
			_seats.score(seat, by)


## Ends a match of two against two. A person alone counts their wins.
func finish_sides(winner: int, detail := "") -> void:
	var alone := _seats.human.count(true) == 1
	var won := false
	for seat in Seats.COUNT:
		won = won or (_seats.human[seat] and side(seat) == winner)
	var line := "Disc and Diamond win" if winner == 0 else "Square and Triangle win"
	if winner < 0:
		line = "A draw"
	elif alone:
		line = "Your side wins" if won else "The other side wins"
		if won:
			Save.submit(_hud.id, Save.best(_hud.id) + 1)
	_hud.finish_match(line, detail, alone and not won)


## How well a computer plays: a partner always the same, a rival better and
## better as one person keeps winning. Reads a file, so ask once per match.
func skill(seat: int) -> float:
	if not sides:
		return PARTNER
	for other in Seats.COUNT:
		if _seats.human[other] and side(other) == side(seat):
			return PARTNER
	return _seats.skill()


## Does the computer play this corner now?
func minded(seat: int) -> bool:
	return not _seats.human[seat] or asleep(seat)


## Only when somebody else is there who would suffer from it.
func asleep(seat: int) -> bool:
	return _seats.human[seat] and _quiet[seat] > asleep_after and _seats.human.count(true) > 1


## For computers, and for corners that are being minded.
func act(seat: int, down: bool) -> void:
	if not _seats.human[seat]:
		_seats.act(seat, down)
	elif asleep(seat) and held[seat] != down:
		held[seat] = down
		(pressed if down else released).emit(seat)


## Call once per step. True while everybody grabs their buttons again.
func waits(delta: float) -> bool:
	if _grab > 0.0:
		_grab -= delta
		if not _lost_grip.has(true):
			_grab = 0.0
		if _grab > 0.0:
			return true
		for seat in Seats.COUNT:
			if _lost_grip[seat]:
				_lost_grip[seat] = false
				_let_go(seat)
	for seat in Seats.COUNT:
		if not _seats.human[seat]:
			continue
		var before := asleep(seat)
		_quiet[seat] += delta
		if asleep(seat) and not before:
			_seats.badge(seat, "Zzz")
	return false


func _on_press(seat: int) -> void:
	if asleep(seat):
		_seats.badge(seat, "")
	_quiet[seat] = 0.0
	if _lost_grip[seat]:
		_lost_grip[seat] = false
		return
	if held[seat]:
		return
	held[seat] = true
	pressed.emit(seat)


func _on_release(seat: int) -> void:
	if is_inside_tree() and get_tree().paused:
		if _seats.human[seat] and not _seats.waiting:
			_lost_grip[seat] = true
			_grab = GRAB
		return
	if asleep(seat):
		_seats.badge(seat, "")
	_quiet[seat] = 0.0
	_let_go(seat)


func _let_go(seat: int) -> void:
	if held[seat]:
		held[seat] = false
		released.emit(seat)


func _process(delta: float) -> void:
	if _hurt > 0.0:
		_hurt = maxf(0.0, _hurt - delta * 1.6)
		queue_redraw()


## Lives, and the score for the people at the top, between the corners.
func _draw() -> void:
	if most == 0:
		return
	var low := (_seats.corner(0) + _seats.corner(3)) / 2.0
	var high := (_seats.corner(1) + _seats.corner(2)) / 2.0
	_draw_lives(low, 0.0, false)
	if _seats.human[1] or _seats.human[2]:
		_draw_lives(high, PI, _seats.human.count(true) > 1)


func _draw_lives(at: Vector2, spin: float, with_score: bool) -> void:
	draw_set_transform(at, spin)
	for i in most:
		var here := Vector2((i - (most - 1) / 2.0) * 54.0, 30.0 if with_score else 0.0)
		var big := 18.0
		if i == lives or i == lives - 1:
			big += _hurt * 9.0
		if i < lives:
			Shapes.disc(self, here, big, Color.WHITE)
		else:
			Shapes.ring(self, here, big, 0.2, Ui.DIM)
	if with_score:
		draw_string(_font, Vector2(-110, -14), str(score), HORIZONTAL_ALIGNMENT_CENTER, 220, 56, Color.WHITE)
	draw_set_transform(Vector2.ZERO)
