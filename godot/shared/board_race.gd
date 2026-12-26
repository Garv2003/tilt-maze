extends Node2D
## Dice games in which one to four people race pieces round a board on one
## device. The computer fills empty seats. This runs the lobby (see seats.gd),
## whose turn it is, the dice, extra throws, moving pieces and the end.
##
## A game calls open_race() from _ready() and fills in the functions at the end.
## It changes its own state at once in move() and shows it with hop() and slide().

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Save := preload("res://shared/save.gd")
const Seats := preload("res://shared/seats.gd")
const Shapes := preload("res://shared/shapes.gd")

enum Phase { LOBBY, THROW, ROLL, SHOW, CHOOSE, MOVE, PAUSE, OVER }

const SPIN := 0.45  # seconds the die rolls
const LOOK := 0.35  # and lies there before the computer or a forced move
const REST := 0.3  # between two turns
const STUCK := 0.8  # to see why nothing can move
const DIE := 124.0
const HURRY := 4.0  # times faster while a finger is held in someone else's turn
const PIPS := [
	[Vector2.ZERO],
	[Vector2(-1, -1), Vector2(1, 1)],
	[Vector2(-1, -1), Vector2.ZERO, Vector2(1, 1)],
	[Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)],
	[Vector2(-1, -1), Vector2(1, -1), Vector2.ZERO, Vector2(-1, 1), Vector2(1, 1)],
	[Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 0), Vector2(1, 0), Vector2(-1, 1), Vector2(1, 1)],
]

var rng := RandomNumberGenerator.new()
var hud := Hud.new()
var seats := Seats.new()
var phase := Phase.LOBBY
var seat := 0  # whose turn it is
var roll := 1
var sixes := 0  # thrown in a row this turn
var throws := 0  # in the whole match
var options: Array[int] = []  # pieces that can move now
var cursor := 0  # which option the keys point at
var winner := -1
var board := Rect2()  # the square in the middle

var _again := false
var _wait := 0.0
var _clock := 0.0
var _legs: Array[Dictionary] = []  # moves still to be shown
var _age := 0.0
var _finger := -1
var _keys := false
var _began := -1  # frame of the start, so one key press does not also throw
var _top := Node2D.new()  # pieces and die, above the board
var _changed := true


func open_race(id: String, title: String) -> void:
	hud.setup(self, id, title)
	Shapes.prepare(self)
	Shapes.prepare(_top)
	_top.draw.connect(_draw_top)
	add_child(_top)
	seats.setup(hud)
	seats.started.connect(_begin)
	restart()


func restart() -> void:
	phase = Phase.LOBBY
	winner = -1
	_legs.clear()
	_finger = -1
	place_pieces()
	seats.lobby()
	_changed = true


func _begin() -> void:
	_began = Engine.get_process_frames()
	throws = 0
	place_pieces()
	for who in Seats.COUNT:
		seats.badge(who, standing(who))
	hud.show_hint("", 0.0)
	_turn(rng.randi_range(0, 3))


func alone() -> bool:
	return seats.human.count(true) == 1


func _turn(who: int) -> void:
	seat = who
	sixes = 0
	for other in Seats.COUNT:
		seats.light(other, other == who)
	_offer_throw()


func _offer_throw() -> void:
	phase = Phase.THROW
	_wait = 0.25
	options.clear()
	_changed = true
	if seats.human[seat]:
		hud.message.text = ("Your turn" if alone() else "%s throws" % Seats.NAMES[seat]) if sixes == 0 else "Throw again"
		if throws < 8:
			hud.show_hint("Tap the die to throw", 99.0)
	else:
		hud.message.text = "%s throws" % Seats.NAMES[seat]
		if alone() and throws < 12:
			hud.show_hint("Hold to hurry the others", 99.0)


func throw() -> void:
	if phase != Phase.THROW:
		return
	roll = rng.randi_range(1, 6)
	throws += 1
	phase = Phase.ROLL
	_wait = SPIN
	hud.play("whoosh", 1.2)
	hud.show_hint("", 0.0)
	_changed = true


func _landed() -> void:
	hud.play("tap", 0.7 + roll * 0.08)
	if roll == 6:
		sixes += 1
		if sixes == 3:
			_no_move("Three sixes: turn lost")
			return
	options = moves(seat, roll)
	if options.is_empty():
		_no_move(why_stuck(seat, roll))
		return
	cursor = 0
	if seats.human[seat] and options.size() > 1:
		phase = Phase.CHOOSE
		hud.message.text = "Move %d" % roll
		if throws < 40:
			hud.show_hint("Tap a piece to move it", 99.0)
	else:
		phase = Phase.SHOW
		_wait = LOOK


func _no_move(why: String) -> void:
	options.clear()
	_again = false
	phase = Phase.PAUSE
	_wait = STUCK if seats.human[seat] else REST
	if seats.human[seat] or sixes == 3:
		hud.message.text = why
		hud.play("bad" if sixes == 3 else "tick", 0.8)


func choose(piece: int) -> void:
	if phase == Phase.CHOOSE and options.has(piece):
		_go(piece)


func _go(piece: int) -> void:
	options.clear()
	phase = Phase.MOVE
	hud.show_hint("", 0.0)
	_age = 0.0
	_again = move(seat, piece, roll) or roll == 6
	_changed = true


## Shows a piece going from cell to cell, in the game's own units.
func hop(who: int, piece: int, cells: Array, each := 0.1) -> void:
	for i in range(1, cells.size()):
		_legs.append({"who": who, "piece": piece, "path": PackedVector2Array([cells[i - 1], cells[i]]), "time": each, "jump": true, "then": Callable()})


## Shows a piece gliding along a line. `then` runs as it sets off.
func slide(who: int, piece: int, path: PackedVector2Array, time: float, then := Callable()) -> void:
	_legs.append({"who": who, "piece": piece, "path": path, "time": time, "jump": false, "then": then})


## Runs something between two moves being shown.
func after(then: Callable) -> void:
	_legs.append({"who": -1, "piece": -1, "path": PackedVector2Array(), "time": 0.0, "jump": false, "then": then})


func advance(delta: float) -> void:
	if phase == Phase.LOBBY or phase == Phase.OVER or hud.is_open():
		return
	_clock += delta
	if _finger >= 0 and not (seats.human[seat] and phase in [Phase.THROW, Phase.CHOOSE]) and alone():
		delta *= HURRY
	_wait -= delta
	match phase:
		Phase.THROW:
			if not seats.human[seat] and _wait <= 0.0:
				throw()
		Phase.ROLL:
			_changed = true
			if _wait <= 0.0:
				_landed()
		Phase.SHOW:
			if _wait <= 0.0:
				_go(options[0] if options.size() == 1 else think(seat, roll, options))
		Phase.MOVE:
			_show_legs(delta)
		Phase.PAUSE:
			if _wait <= 0.0:
				_changed = true
				if _again and sixes < 3:
					_offer_throw()
				else:
					_turn(Seats.next_seat(seat))


func _show_legs(delta: float) -> void:
	_changed = true
	_age += delta
	while not _legs.is_empty():
		var leg := _legs[0]
		if leg.then.is_valid():
			leg.then.call()
			leg.then = Callable()
		if _age < leg.time:
			return
		_age -= leg.time
		if leg.jump:
			hud.play("tick", 1.0 if seat == 0 else 0.85)
		_legs.pop_front()
	seats.badge(seat, standing(seat))
	if has_won(seat):
		_end()
	else:
		phase = Phase.PAUSE
		_wait = 0.1 if _again else REST


func _end() -> void:
	phase = Phase.OVER
	winner = seat
	var line := "%s wins" % Seats.NAMES[seat]
	if alone() and seats.human[seat]:
		Save.submit(hud.id, Save.best(hud.id) + 1)
		line = "You win"
	hud.message.text = line
	hud.finish_match(line, summary(), not seats.human[seat])


## Where a piece is seen now, given where it stands in the end.
func shown_at(who: int, piece: int, stands: Vector2) -> Vector2:
	for i in _legs.size():
		var leg := _legs[i]
		if leg.who != who or leg.piece != piece:
			continue
		if i > 0:
			return leg.path[0]
		var part: float = clampf(_age / maxf(leg.time, 0.001), 0.0, 1.0) * (leg.path.size() - 1)
		var from: int = mini(int(part), leg.path.size() - 2)
		var at: Vector2 = leg.path[from].lerp(leg.path[from + 1], part - from)
		if leg.jump:
			at.y -= sin(part * PI) * lift()
		return at
	return stands


func moving(who: int, piece: int) -> bool:
	return _legs.any(func(leg: Dictionary) -> bool: return leg.who == who and leg.piece == piece)


## The die lies on the side of whoever throws.
func die_box() -> Rect2:
	var at := Vector2(hud.area().get_center().x, seats.corner(seat).y)
	return Rect2(at - Vector2(DIE, DIE) / 2.0, Vector2(DIE, DIE))


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	var room := seats.field()
	var side := minf(room.size.x, room.size.y)
	var now := Rect2(room.get_center() - Vector2(side, side) / 2.0, Vector2(side, side))
	if now != board:
		board = now
		queue_redraw()
		_changed = true
	if _changed:
		_changed = false
		_top.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if phase == Phase.LOBBY or phase == Phase.OVER or Engine.get_process_frames() == _began:
		return
	if event is InputEventScreenTouch:
		if event.pressed and _finger < 0:
			_finger = event.index
			_keys = false
			_tap(event.position)
		elif not event.pressed and event.index == _finger:
			_finger = -1
	elif event is InputEventKey and event.echo:
		return
	elif event.is_action_pressed("ui_accept"):
		if phase == Phase.THROW and seats.human[seat]:
			throw()
		elif phase == Phase.CHOOSE:
			choose(options[cursor])
	elif phase == Phase.CHOOSE:
		var by := int(event.is_action_pressed("ui_right") or event.is_action_pressed("ui_down")) \
			- int(event.is_action_pressed("ui_left") or event.is_action_pressed("ui_up"))
		if by != 0:
			_keys = true
			cursor = posmod(cursor + by, options.size())
			hud.play("tick")
			_changed = true


func _tap(at: Vector2) -> void:
	if phase == Phase.THROW and seats.human[seat]:
		# Alone, any tap will do. Together, only the die or your own corner.
		var mine := Rect2(seats.corner(seat) - Seats.PAD / 2.0, Seats.PAD)
		if alone() or die_box().grow(20.0).has_point(at) or mine.has_point(at):
			throw()
	elif phase == Phase.CHOOSE:
		var near := 76.0
		var found := -1
		for piece in options:
			var away := at.distance_to(piece_at(seat, piece))
			if away < near:
				near = away
				found = piece
		choose(found)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_finger = -1


func _draw() -> void:
	draw_board()


func _draw_top() -> void:
	draw_pieces(_top)
	if phase != Phase.LOBBY:
		_draw_die(_top)


func _draw_die(canvas: CanvasItem) -> void:
	var middle := die_box().get_center()
	var mine: bool = seats.human[seat]
	var face := roll
	var side := DIE
	var turned := PI if seat in [1, 2] and not alone() and mine else 0.0
	if phase == Phase.ROLL:
		face = int(_clock * 17.0) * 5 % 6 + 1
		turned += sin(_clock * 23.0) * 0.5
		side *= 0.92
	var waits := phase == Phase.THROW and mine
	canvas.draw_set_transform(middle, turned)
	Shapes.tile(canvas, Vector2.ZERO, side, 0.2, Ui.ACCENT if waits else Color.WHITE)
	if waits and sixes == 0:
		# No number yet: an arrow over the die reads as "throw".
		canvas.draw_string(ThemeDB.fallback_font, Vector2(-60, 12), "Throw", HORIZONTAL_ALIGNMENT_CENTER, 120, 34, Color.BLACK)
	else:
		for pip in PIPS[face - 1]:
			Shapes.disc(canvas, pip * side * 0.26, side * 0.095, Color.BLACK)
	canvas.draw_set_transform(Vector2.ZERO)


# For the game to fill in

## Puts every piece where it starts.
func place_pieces() -> void:
	pass


## The pieces of `who` that can use this throw.
func moves(_who: int, _roll: int) -> Array[int]:
	return []


## Makes the move and shows it. True if it earns another throw.
func move(_who: int, _piece: int, _roll: int) -> bool:
	return false


## What a computer player moves.
func think(_who: int, _roll: int, choices: Array[int]) -> int:
	return choices[0]


func has_won(_who: int) -> bool:
	return false


func why_stuck(_who: int, _roll: int) -> String:
	return "No move"


## Short text for a player's corner.
func standing(_who: int) -> String:
	return ""


## A line for the end panel.
func summary() -> String:
	return ""


## Where a piece is on the screen.
func piece_at(_who: int, _piece: int) -> Vector2:
	return Vector2.ZERO


## How high a hop is, in the game's own units.
func lift() -> float:
	return 0.35


func draw_board() -> void:
	pass


func draw_pieces(_canvas: CanvasItem) -> void:
	pass
