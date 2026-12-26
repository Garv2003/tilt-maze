extends Node2D
## Quick Tables: a short race with seven pieces each on twelve points. Two dice,
## one move for each. Two of your pieces on a point are safe, a single one can be
## sent back to the start. Bring all of them to your own row, then off the board.
##
## A place is counted as the steps a piece still has to go: 13 is the start, 12 to
## 1 are the points, 0 is off. Point 12 of one side is point 1 of the other.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Duel := preload("res://shared/duel.gd")
const Shapes := preload("res://shared/shapes.gd")
const Cards := preload("res://shared/cards.gd")
const Table := preload("res://shared/bare_table.gd")
const Dice := preload("res://shared/dice.gd")

enum { READY, ROLL, MOVE, THINK, SLIDE, REST, OVER }

const START := 13
const PIECES := 7
const HOME := 6  # the last six points are the own row
const SET_UP := {12: 2, 8: 2, 6: 3}
const SPIN := 0.55
const GLIDE := 0.26
const TRAY := 86.0  # width of the place beside the board for pieces that are home
## Throws of 36 that hit a single piece this many steps away.
const SHOTS := [0, 11, 12, 14, 15, 15, 17, 6, 6, 5, 3, 2, 1]

var rng := RandomNumberGenerator.new()
var phase := READY
var turn := 0
var starter := 1
var men: Array = []  # for each side, how many pieces stand on each place
var dice: Array[int] = [3, 5]
var left: Array[int] = []  # dice still to be moved; four after a double
var chosen := -1  # the place a piece is taken from
var past: Array = []  # [men, left] before each move of this turn
var turns := 0

var hud := Hud.new()
var duel := Duel.new()
var table := Table.new()
var _ink := Node2D.new()
var _wait := 0.0
var _plan: Array = []  # what the computer still wants to move
var _slides: Array[Dictionary] = []
var _undo := false  # the last move may still be taken back
var _thrown := false  # this turn's dice are on the board
var _dirty := true


func _ready() -> void:
	hud.setup(self, "quick_tables", "BACKGAMMON", "")
	duel.setup(self, hud, PIECES)
	duel.plain = true
	table.setup(self, hud)
	table.quiet = ["undo"]
	table.picked.connect(_on_pick)
	table.laid.connect(lay_out)
	Shapes.prepare(_ink)
	_ink.draw.connect(_draw_all)
	add_child(_ink)
	restart()


func restart() -> void:
	table.clear()
	duel.begin("")
	table.view = 0
	men = [_fresh(), _fresh()]
	left.clear()
	past.clear()
	_plan.clear()
	_slides.clear()
	turns = 0
	starter = 1 - starter
	_begin_turn(starter)


static func _fresh() -> PackedInt32Array:
	var found := PackedInt32Array()
	found.resize(START + 1)
	for place: int in SET_UP:
		found[place] = SET_UP[place]
	return found


func is_person(side: int) -> bool:
	return side == 0 or duel.two


func _name(side: int) -> String:
	return "Player %d" % (side + 1) if duel.two else ["You", "Rival %d" % duel._facing][side]


func _begin_turn(side: int) -> void:
	turn = side
	turns += 1
	chosen = -1
	left.clear()
	past.clear()
	_undo = false
	_thrown = false
	phase = READY
	_wait = 0.35
	hud.title.text = "%d - %d pieces off" % [men[0][0], men[1][0]]
	hud.score("Your turn" if side == 0 and not duel.two else _name(side))
	lay_out()
	if is_person(side):
		table.rest()
		if turns <= 2:
			hud.show_hint("%s pieces go home to the %s row" % (["Round", "bottom"] if side == 0 else ["Square", "top"]), 99.0)
		else:
			hud.show_hint("")
		table.allow(["roll"])


func roll() -> void:
	duel.hide_switch()
	dice.assign([rng.randi_range(1, 6), rng.randi_range(1, 6)])
	left.assign(dice if dice[0] != dice[1] else [dice[0], dice[0], dice[0], dice[0]])
	_thrown = true
	phase = ROLL
	_wait = SPIN
	table.open = []
	hud.play("whoosh", 1.1)
	hud.show_hint("")
	lay_out()


# --- Rules ------------------------------------------------------------------

## Where a die takes a piece of this side, or -1 if it may not go there.
static func reach(both: Array, side: int, from: int, die: int) -> int:
	var own: PackedInt32Array = both[side]
	if own[from] == 0 or from == 0 or own[START] > 0 and from != START:
		return -1
	var to := from - die
	if to > 0:
		return to if both[1 - side][START - to] < 2 else -1
	# Off the board: only when all are home, and with more than needed only from the back.
	for place in range(HOME + 1 if to == 0 else mini(HOME, from) + 1, START + 1):
		if own[place] > 0:
			return -1
	return 0


static func moves(both: Array, side: int, numbers: Array) -> Array:
	var found := []
	var seen := []
	for die: int in numbers:
		if die in seen:
			continue
		seen.append(die)
		for from in range(1, START + 1):
			var to := reach(both, side, from, die)
			if to >= 0:
				found.append([from, to, die])
	return found


## Moves a piece; true if a single piece of the other side was sent back.
static func shift(both: Array, side: int, from: int, to: int) -> bool:
	both[side][from] -= 1
	both[side][to] += 1
	if to > 0 and both[1 - side][START - to] == 1:
		both[1 - side][START - to] = 0
		both[1 - side][START] += 1
		return true
	return false


static func copy(both: Array) -> Array:
	return [both[0].duplicate(), both[1].duplicate()]


# --- Playing ----------------------------------------------------------------

func _offer_moves() -> void:
	var list := moves(men, turn, left)
	if list.is_empty():
		_stop(true)
		return
	phase = MOVE
	var from_places := {}
	for move: Array in list:
		from_places[move[0]] = true
	if from_places.size() == 1:
		chosen = from_places.keys()[0]
	elif not from_places.has(chosen):
		chosen = -1
	var things := []
	if chosen >= 0:
		for move: Array in list:
			if move[0] == chosen and not key_of(turn, move[1]) in things:
				things.append(key_of(turn, move[1]))
	for place: int in from_places:
		if not key_of(turn, place) in things:
			things.append(key_of(turn, place))
	if not past.is_empty():
		things.append("undo")
	if turns <= 4:
		hud.show_hint("Tap a piece to move" if chosen < 0 else "Tap where it goes", 99.0)
	lay_out()
	table.allow(things)


## The key of the part of the board where a place of a side is.
static func key_of(side: int, place: int) -> String:
	if place == START:
		return ".start%d" % side
	if place == 0:
		return ".off%d" % side
	return ".p%d" % (place if side == 0 else START - place)


func _place_of(key: String) -> int:
	if key.begins_with(".start"):
		return START
	if key.begins_with(".off"):
		return 0
	var point := int(key.trim_prefix(".p"))
	return point if turn == 0 else START - point


func _on_pick(what: Variant) -> void:
	if what == "undo":
		undo()
	elif phase == READY and what == "roll":
		roll()
	elif phase == MOVE:
		var place := _place_of(what)
		if chosen >= 0:
			for move: Array in moves(men, turn, left):
				if move[0] == chosen and move[1] == place:
					go(move[0], move[1], move[2])
					return
		if place == chosen:
			chosen = -1
		else:
			chosen = place
		hud.play("tick", 1.1)
		_offer_moves()


func go(from: int, to: int, die: int) -> void:
	past.append([copy(men), left.duplicate()])
	var away := spot(turn, from, men[turn][from] - 1)
	var other := spot(1 - turn, START - to, 0) if to > 0 else Vector2.ZERO
	var hit := shift(men, turn, from, to)
	left.erase(die)
	_slides.append({"side": turn, "place": to, "from": away, "to": spot(turn, to, men[turn][to] - 1), "age": 0.0})
	if hit:
		_slides.append({"side": 1 - turn, "place": START, "from": other, "to": spot(1 - turn, START, men[1 - turn][START] - 1), "age": -GLIDE * 0.8})
	chosen = -1
	phase = SLIDE
	_undo = is_person(turn)
	table.open = []
	hud.buzz(10)
	hud.title.text = "%d - %d pieces off" % [men[0][0], men[1][0]]
	if hit:
		hud.play("great" if is_person(turn) else "hit")
		hud.shake(5)
		hud.show_hint("Sent back to the start!", 3.0)
	elif to == 0:
		hud.play("good", 0.9 + men[turn][0] * 0.08)
	else:
		hud.play("tap", 0.9 + left.size() * 0.1)
	lay_out()


func undo() -> void:
	if past.is_empty() or not phase in [MOVE, REST]:
		return
	var before: Array = past.pop_back()
	men = before[0]
	left.assign(before[1])
	chosen = -1
	hud.play("tick", 0.7)
	hud.title.text = "%d - %d pieces off" % [men[0][0], men[1][0]]
	_offer_moves()


## The turn is over, or nothing more can move. A person may still take it back.
func _stop(stuck: bool) -> void:
	phase = REST
	chosen = -1
	_wait = 1.0 if stuck or _undo else 0.4
	if stuck:
		hud.show_hint("%s can't move" % _name(turn), 3.0)
		hud.play("tick", 0.6)
	lay_out()
	if _undo and not past.is_empty():
		table.allow(["undo"])


func advance(delta: float) -> void:
	if phase == OVER or hud.is_open():
		return
	table.advance(delta)
	if not _slides.is_empty():
		_dirty = true
		for slide in _slides:
			slide.age += delta
		if _slides.all(func(slide: Dictionary) -> bool: return slide.age >= GLIDE):
			_slides.clear()
	if phase == MOVE or phase == READY and is_person(turn):
		return
	_wait -= delta
	match phase:
		READY:
			if _wait <= 0.0:
				roll()
		ROLL:
			_dirty = true
			if _wait <= 0.0:
				hud.play("tap", 0.8)
				lay_out()
				if is_person(turn):
					_offer_moves()
				else:
					_plan = think(men, turn, left, duel.skill())
					phase = THINK
					_wait = 0.45
		THINK:
			if _wait <= 0.0:
				if _plan.is_empty():
					_stop(not left.is_empty())
				else:
					var move: Array = _plan.pop_front()
					go(move[0], move[1], move[2])
		SLIDE:
			if _slides.is_empty():
				if men[turn][0] == PIECES:
					phase = REST
					_undo = false
					_wait = 0.3
				elif not is_person(turn):
					phase = THINK
					_wait = 0.12
				elif left.is_empty():
					_stop(false)
				else:
					_offer_moves()
		REST:
			if _wait <= 0.0:
				if men[turn][0] == PIECES:
					_finish()
				else:
					_begin_turn(1 - turn)


func _finish() -> void:
	phase = OVER
	duel.points.assign([men[0][0], men[1][0]])
	if duel.two:
		hud.finish_match("Player %d wins" % (turn + 1), "%d - %d pieces off" % duel.points)
	else:
		duel.finish()


# --- The computer -----------------------------------------------------------

## The best list of moves for these dice. It sees the board, as you do, and
## knows nothing of dice to come.
func think(both: Array, side: int, numbers: Array, skill: float) -> Array:
	var ends := {}  # position -> how to get there
	_try(both, side, numbers, [], ends, {})
	var best := []
	var most := -INF
	for end: Array in ends:
		var worth := value(end, side, skill) + rng.randfn() * lerpf(7.0, 0.3, sqrt(skill))
		if worth > most:
			most = worth
			best = ends[end]
	return best


func _try(both: Array, side: int, numbers: Array, so_far: Array, ends: Dictionary, seen: Dictionary) -> void:
	var list := moves(both, side, numbers)
	if list.is_empty():
		ends[both] = so_far
		return
	for move: Array in list:
		var next := copy(both)
		shift(next, side, move[0], move[1])
		var rest := numbers.duplicate()
		rest.erase(move[2])
		var key := [next, rest]
		if not seen.has(key):
			seen[key] = true
			_try(next, side, rest, so_far + [move], ends, seen)


## How good a position is after a move: the race, single pieces that can be hit,
## and points that stand in the way.
static func value(both: Array, side: int, skill: float) -> float:
	var own: PackedInt32Array = both[side]
	var other: PackedInt32Array = both[1 - side]
	var worth := own[0] * 2.0
	var back := 0  # the last piece of the other side
	for place in range(1, START + 1):
		worth += (other[place] - own[place]) * place
		if other[place] > 0:
			back = place
	for place in range(1, START):
		if own[place] == 0:
			continue
		var there := START - place  # the same point, as the other side counts
		if back <= there:
			continue
		if own[place] == 1:
			var miss := 1.0
			for from in range(there + 1, START + 1):
				if other[from] > 0:
					miss *= 1.0 - SHOTS[mini(from - there, 12)] / 36.0
			worth -= (1.0 - miss) * (START - place + 3.0) * skill * 1.1
		else:
			worth += (1.4 + (1.0 if own[place - 1] > 1 else 0.0)) * skill
	return worth


# --- Screen -----------------------------------------------------------------

func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	if _dirty:
		_dirty = false
		_ink.queue_redraw()


func _half() -> float:
	return minf(420.0, (hud.area().size.y - 126.0 - _strip()) / 2.0)


func _strip() -> float:
	return 150.0


## A point as a column: 12 to 7 along the top from the right, 6 to 1 below from the left.
func column(point: int) -> Rect2:
	var room := hud.area()
	var wide := (room.size.x - TRAY) / 6.0
	var across := point - 7 if point > 6 else 6 - point
	return Rect2(room.position.x + across * wide, _top() + (0.0 if point > 6 else _half() + _strip()), wide, _half())


func _top() -> float:
	var room := hud.area()
	return room.position.y + maxf(0.0, (room.size.y - 126.0 - _strip() - _half() * 2.0) / 2.0)


func box_of(key: String) -> Rect2:
	var room := hud.area()
	if key.begins_with(".p"):
		return column(int(key.trim_prefix(".p")))
	var side := int(key.right(1))
	if key.begins_with(".off"):
		return Rect2(room.end.x - TRAY + 4, _top() + (0.0 if side == 1 else _half() + _strip()), TRAY - 4, _half())
	var wide := room.size.x * 0.27
	return Rect2(room.position.x if side == 0 else room.end.x - wide, _top() + _half() + 12, wide, _strip() - 24)


func piece_size() -> float:
	return minf(84.0, column(1).size.x - 12.0)


## Where the piece number `index` from the edge stands.
func spot(side: int, place: int, index: int) -> Vector2:
	var box := box_of(key_of(side, place))
	var many := maxi(index + 1, men[side][place])
	var size := piece_size()
	if place == START:
		return Vector2(box.position.x + size / 2.0 + 4 + index * minf(size * 0.5, (box.size.x - size - 8) / maxf(1.0, many - 1)), box.get_center().y)
	var step := minf(size + 2.0 if place > 0 else 40.0, (box.size.y - size - 12.0) / maxf(1.0, many - 1))
	var from_top := place > 0 and key_of(side, place).trim_prefix(".p").to_int() > 6 or place == 0 and side == 1
	var off := size / 2.0 + 6.0 + index * step
	return Vector2(box.get_center().x, box.position.y + off if from_top else box.end.y - off)


func lay_out() -> void:
	_dirty = true
	var room := hud.area()
	table.buttons.clear()
	for point in range(1, 13):
		table.buttons[".p%d" % point] = ["", column(point)]
	for side in 2:
		for key in [".start%d" % side, ".off%d" % side]:
			table.buttons[key] = ["", box_of(key)]
	var low := Rect2(room.position.x, room.end.y - 110, room.size.x, 110)
	if phase == READY and is_person(turn):
		table.buttons["roll"] = ["Roll", low]
	elif _undo and phase in [MOVE, REST, SLIDE]:
		table.buttons["undo"] = ["Undo", low]
	table.queue_redraw()


func _draw_all() -> void:
	var room := hud.area()
	for point in range(1, 13):
		var box := column(point)
		var tone := Color(0.2, 0.2, 0.2) if point % 2 else Color(0.11, 0.11, 0.11)
		var up := -1.0 if point <= 6 else 1.0
		var edge := box.end.y if point <= 6 else box.position.y
		_ink.draw_colored_polygon(PackedVector2Array([Vector2(box.position.x + 3, edge), Vector2(box.end.x - 3, edge),
			Vector2(box.get_center().x + 9, edge + up * box.size.y * 0.94), Vector2(box.get_center().x - 9, edge + up * box.size.y * 0.94)]), tone)
	for side in 2:
		var box := box_of(".off%d" % side)
		Cards.plate(_ink, box, Color.BLACK, Ui.DIM, 3)
		var at := Vector2(box.get_center().x, box.position.y + 26 if side == 0 else box.end.y - 26)
		Cards.text_at(_ink, at, "Off", 28, Color(1, 1, 1, 0.8))
	# Pieces, with the ones on their way left out where they will land.
	for side in 2:
		for place in range(START + 1):
			var many: int = men[side][place]
			for slide in _slides:
				many -= int(slide.side == side and slide.place == place)
			for i in many:
				_piece(spot(side, place, i), side)
	if phase == MOVE:
		_draw_choices()
	if _thrown:
		_draw_dice(Vector2(room.get_center().x, _top() + _half() + _strip() / 2.0))
	for slide in _slides:
		var part := clampf(slide.age / GLIDE, 0.0, 1.0)
		var at: Vector2 = slide.from.lerp(slide.to, part * part * (3.0 - 2.0 * part))
		_piece(at, slide.side, 1.0 + 0.16 * sin(part * PI))


func _draw_choices() -> void:
	var size := piece_size()
	var list := moves(men, turn, left)
	for move: Array in list:
		if chosen < 0:
			_rim(spot(turn, move[0], men[turn][move[0]] - 1), size, 5.0)
	if chosen < 0:
		return
	_rim(spot(turn, chosen, men[turn][chosen] - 1), size, 9.0)
	for move: Array in list:
		if move[0] != chosen:
			continue
		var at := spot(turn, move[1], men[turn][move[1]])
		var hits: bool = move[1] > 0 and men[1 - turn][START - move[1]] == 1
		if hits:
			at = spot(1 - turn, START - move[1], 0)
		else:
			_shape(at, size * 0.94, Color.BLACK)
			_shape(at, size * 0.8, Color(0.3, 0.3, 0.3))
		_rim(at, size, 7.0)
		# An arrow into the place: it goes here.
		var way := 1.0 if at.y > _top() + _half() else -1.0
		if not hits:
			_ink.draw_colored_polygon(PackedVector2Array([at + Vector2(-16, -10 * way), at + Vector2(16, -10 * way), at + Vector2(0, 14 * way)]), Color.WHITE)


## The outline of a piece of whoever moves.
func _rim(at: Vector2, size: float, thick: float) -> void:
	if turn == 0:
		_ink.draw_arc(at, size / 2.0 + 3.0, 0, TAU, 40, Color.BLACK, thick + 6.0)
		_ink.draw_arc(at, size / 2.0 + 3.0, 0, TAU, 40, Ui.ACCENT, thick)
	else:
		var box := Rect2(at - Vector2(size, size) / 2.0, Vector2(size, size)).grow(3)
		_ink.draw_rect(box, Color.BLACK, false, thick + 6.0)
		_ink.draw_rect(box, Ui.ACCENT, false, thick)


func _shape(at: Vector2, size: float, color: Color) -> void:
	if turn == 0:
		Shapes.disc(_ink, at, size / 2.0, color)
	else:
		Shapes.tile(_ink, at, size, 0.16, color)


## Side 0 is a full disc, side 1 a square with a square hole.
func _piece(at: Vector2, side: int, grown := 1.0) -> void:
	var size := piece_size() * grown
	if side == 0:
		Shapes.disc(_ink, at, size / 2.0, Color.BLACK)
		Shapes.disc(_ink, at, size / 2.0 - 3.0, Ui.ACCENT)
		Shapes.ring(_ink, at, size * 0.33, 0.15, Color(0.55, 0.55, 0.55))
	else:
		Shapes.tile(_ink, at, size * 0.96, 0.16, Color.BLACK)
		Shapes.tile(_ink, at, size * 0.96 - 6.0, 0.16, Color(0.72, 0.72, 0.72))
		Shapes.tile(_ink, at, size * 0.5, 0.1, Color.BLACK)


func _draw_dice(middle: Vector2) -> void:
	var side := 92.0
	var double := dice[0] == dice[1]
	var rest := left.duplicate()
	for i in 2:
		var at := middle + Vector2((i - 0.5) * (side + 18.0), -8.0 if double else 0.0)
		if phase == ROLL:
			Dice.thrown(_ink, at + Vector2(-260 if turn == 0 else 260, 40), at, side, dice[i], clampf((1.0 - _wait / SPIN) * (1.12 - i * 0.12), 0.0, 1.0), i)
			continue
		var used := false
		if double:
			used = left.size() <= (0 if i == 0 else 2)
		else:
			used = not dice[i] in rest
			rest.erase(dice[i])
		Dice.face(_ink, at, side, dice[i], Color(0.34, 0.34, 0.34) if used else Color.WHITE)
	if double and phase != ROLL:
		# A double moves four times: one dot for each that is left.
		for i in 4:
			var at := middle + Vector2((i - 1.5) * 30.0, 56)
			if i < left.size():
				Shapes.disc(_ink, at, 9, Color.WHITE)
			else:
				Shapes.ring(_ink, at, 9, 0.3, Color(0.45, 0.45, 0.45))
