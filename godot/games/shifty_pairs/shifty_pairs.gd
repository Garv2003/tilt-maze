extends Node2D
## Shifty Pairs: turn two cards to find a pair. After every miss two cards that
## lie face down change places in front of you, so you keep an eye on movement
## as well as on places. Pairs in a row pay more and more.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const GridInput := preload("res://shared/grid_input.gd")
const Shapes := preload("res://shared/shapes.gd")

const SIZES := [Vector2i(2, 3), Vector2i(2, 4), Vector2i(3, 4), Vector2i(4, 4), Vector2i(4, 5), Vector2i(4, 6)]
const MISSES := [6, 7, 9, 10, 11, 12, 11]
const FIELD := Vector2(660, 940)
const TOP := 74.0  # of the field, kept for the misses left
const FLIP := 0.16
const LOOK := 0.85  # how long a miss stays in view
const KINDS := 12

enum { READY, LOOKING, SHIFTING, CLEARED }

var rng := RandomNumberGenerator.new()
var score := 0
var board := 0  # boards cleared
var misses := 0  # still allowed
var streak := 0
var over := false
var phase := READY
var size := Vector2i(2, 3)
## By place on the table: which shape lies there, or -1 once it is taken.
var cards: Array[int] = []
var up: Array[int] = []  # the one or two places turned over
var shifts := 0  # swaps still to come after this miss
var swap := Vector2i(-1, -1)  # the two places changing now

var hud := Hud.new()

var _time := 0.0
var _turns: Array[float] = []  # 0 face down to 1 face up, by place
var _gone: Array[float] = []  # seconds since a pair was taken
var _held: Array[int] = []  # shapes taken, shown small while they fade
var _queued := -1
var _drawn: Array = []
var _input := GridInput.new()


func _ready() -> void:
	Shapes.prepare(self)
	hud.setup(self, "shifty_pairs", "SHIFTY PAIRS", "Turn two cards that match")
	_input.instant = true
	_input.tapped.connect(func(cell: Vector2i) -> void: tap(cell.y * size.x + cell.x))
	add_child(_input)
	restart()


func restart() -> void:
	score = 0
	board = 0
	misses = 0
	streak = 0
	over = false
	hud.score(0)
	hud.show_hint("Turn two cards that match", 8.0)
	_deal()


static func size_at(number: int) -> Vector2i:
	return SIZES[mini(number, SIZES.size() - 1)]


## Misses each board allows. Someone with a perfect memory needs about 0.6 for
## each pair. What is left over is paid out as points, not kept.
static func allowance(number: int) -> int:
	return MISSES[mini(number, MISSES.size() - 1)]


## Swaps after a miss.
static func shifts_at(number: int) -> int:
	return 1 if number < 3 else 2 if number < 5 else 3


func swap_time() -> float:
	return maxf(0.45, 0.95 - board * 0.07)


func _deal() -> void:
	size = size_at(board)
	misses = allowance(board)
	var kinds := range(KINDS)
	_shuffle(kinds)
	var count := size.x * size.y
	cards.clear()
	for i in count:
		cards.append(kinds[i / 2])
	_shuffle(cards)
	_turns.resize(count)
	_turns.fill(0.0)
	_gone.resize(count)
	_gone.fill(9.0)
	_held.resize(count)
	_held.fill(-1)
	up.clear()
	swap = Vector2i(-1, -1)
	shifts = 0
	_queued = -1
	_input.cells = size
	_input.cursor = Vector2i.ZERO
	phase = READY
	_time = 0.0


func _shuffle(list: Array) -> void:
	for i in range(list.size() - 1, 0, -1):
		var other := rng.randi_range(0, i)
		var kept: int = list[i]
		list[i] = list[other]
		list[other] = kept


func left() -> int:
	return cards.size() - cards.count(-1)


## A tap during the look at a miss hurries on and is kept.
func tap(place: int) -> void:
	if over or place < 0 or place >= cards.size() or cards[place] == -1:
		return
	if phase == LOOKING and _time > 0.35:
		_time = LOOK
		return
	if phase != READY or place in up:
		return
	up.append(place)
	hud.play("tap", 1.0 + 0.12 * up.size())
	hud.buzz(8)
	if up.size() < 2:
		return
	phase = LOOKING
	_time = 0.0


func advance(delta: float) -> void:
	for i in cards.size():
		_turns[i] = move_toward(_turns[i], 1.0 if i in up else 0.0, delta / FLIP)
		_gone[i] += delta
	if over:
		return
	_time += delta
	match phase:
		LOOKING:
			if cards[up[0]] == cards[up[1]]:
				if _time >= FLIP * 1.3:
					_pair()
			elif _time >= FLIP * 1.3 and _time - delta < FLIP * 1.3:
				hud.play("hit", 0.9)
				misses -= 1
				streak = 0
			elif _time >= LOOK:
				_miss()
		SHIFTING:
			if _time >= swap_time():
				_land()
		CLEARED:
			if _time >= 0.7:
				board += 1
				_deal()
				if board == 1:
					hud.show_hint("Pairs in a row pay more", 5.0)


func _pair() -> void:
	streak += 1
	score += streak
	hud.score(score)
	hud.play("great" if streak >= 3 else "good", 1.0 + minf(streak - 1, 8) * 0.12)
	hud.buzz(16)
	for place in up:
		_held[place] = cards[place]
		cards[place] = -1
		_gone[place] = 0.0
		hud.burst(_middle(place), Ui.ACCENT if streak >= 3 else Color.WHITE, mini(4 + streak * 2, 14))
	if streak >= 2:
		hud.show_hint("%d in a row: +%d" % [streak, streak], 1.8)
	up.clear()
	phase = READY
	if left() == 0:
		phase = CLEARED
		_time = 0.0
		score += misses
		hud.score(score)
		hud.play("win")
		hud.show_hint("Board clear. %d misses left: +%d" % [misses, misses], 3.0)


func _miss() -> void:
	up.clear()
	if misses <= 0:
		over = true
		hud.finish(score)
		return
	shifts = shifts_at(board)
	_shift()


## Picks two cards to change places. On small boards they lie side by side.
func _shift() -> void:
	if shifts <= 0 or left() < 3:
		phase = READY
		return
	shifts -= 1
	var best := Vector2i(-1, -1)
	for go in 40:
		var one := rng.randi_range(0, cards.size() - 1)
		var two := rng.randi_range(0, cards.size() - 1)
		if one == two or cards[one] == -1 or cards[two] == -1:
			continue
		best = Vector2i(one, two)
		var off := (_cell(one) - _cell(two)).abs()
		if off.x + off.y <= 1 + board / 2:
			break
	if best.x == -1:
		phase = READY
		return
	swap = best
	phase = SHIFTING
	_time = 0.0
	hud.play("whoosh", 1.1)


func _land() -> void:
	var kept := cards[swap.x]
	cards[swap.x] = cards[swap.y]
	cards[swap.y] = kept
	swap = Vector2i(-1, -1)
	hud.play("tick", 0.8)
	if board == 0:
		hud.show_hint("Two cards changed places", 2.5)
	_shift()


func _cell(place: int) -> Vector2i:
	return Vector2i(place % size.x, place / size.x)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


## The table is drawn again only while something moves.
func refresh() -> void:
	var field := hud.fit(FIELD)
	var by := field.size.x / FIELD.x
	var room := Rect2(field.position + Vector2(0, TOP * by), field.size - Vector2(0, TOP * by))
	# Cards are a little taller than wide, and never huge.
	var wide := minf(minf(room.size.x / size.x, room.size.y / (size.y * 1.12)), 230.0 * by)
	var table := Vector2(wide * size.x, wide * 1.12 * size.y)
	_input.rect = Rect2(room.get_center() - table / 2.0, table)
	var still := phase == READY or over
	for i in cards.size():
		still = still and (_turns[i] == 0.0 or _turns[i] == 1.0) and _gone[i] > 0.5
	var now := [_input.rect, _input.cursor, _input.show_cursor, misses, up.size(), still, left()]
	if not still or now != _drawn:
		_drawn = now
		queue_redraw()


func _middle(place: int) -> Vector2:
	return _input.cell_rect(_cell(place)).get_center()


func _draw() -> void:
	var side := _input.cell_rect(Vector2i.ZERO).size
	_draw_misses()
	for place in cards.size():
		if place == swap.x or place == swap.y:
			continue
		if cards[place] == -1:
			_draw_taken(place, side)
		else:
			_draw_card(_middle(place), side, place, 1.0)
	if swap.x >= 0:
		# One goes round above and the other below, so both can be followed.
		var part := smoothstep(0.0, 1.0, _time / swap_time())
		var from := _middle(swap.x)
		var to := _middle(swap.y)
		var out := (to - from).orthogonal().normalized() * side.x * 0.42 * sin(part * PI)
		_draw_card(to.lerp(from, part) - out, side, swap.y, 0.94)
		_draw_card(from.lerp(to, part) + out, side, swap.x, 1.04)
	_input.draw_cursor(self)


func _draw_misses() -> void:
	var top := hud.fit(FIELD).position + Vector2(hud.fit(FIELD).size.x / 2.0, 24.0)
	var text := "Misses left: %d" % misses
	var font := ThemeDB.fallback_font
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x
	draw_string(font, top + Vector2(-wide / 2.0, 12.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color.WHITE)
	if misses <= 2 and not over:
		# A warning in shape as well as in words.
		draw_rect(Rect2(top.x - wide / 2.0 - 22.0, top.y - 32.0, wide + 44.0, 62.0), Color.WHITE, false, 4.0)


func _draw_taken(place: int, side: Vector2) -> void:
	var at := _middle(place)
	if _gone[place] >= 0.4:
		Shapes.disc(self, at, 5.0, Ui.DIM)
	else:
		_shape(at, side.x * 0.3 * (1.0 - _gone[place] / 0.4), _held[place], Color.WHITE)


func _draw_card(at: Vector2, side: Vector2, place: int, grow: float) -> void:
	var turn := _turns[place]
	var half := side * 0.45 * grow
	half.x *= maxf(0.06, absf(cos(turn * PI)))
	var card := Rect2(at - half, half * 2.0)
	var moving := place == swap.x or place == swap.y
	if turn < 0.5:
		draw_rect(card.grow(4.0), Color.BLACK)
		draw_rect(card, Color.WHITE)
		draw_rect(card.grow(-7.0), Color.BLACK)
		if half.x > 20.0:
			Shapes.tile(self, at, side.x * 0.3, 0.5, Ui.ACCENT if moving else Ui.DIM)
			Shapes.tile(self, at, side.x * 0.15, 0.5, Color.BLACK)
	else:
		draw_rect(card, Color.WHITE)
		if half.x > side.x * 0.2:
			_shape(at, side.x * 0.29, cards[place], Color.BLACK)


## Twelve outlines that stay different when small and at a glance.
func _shape(at: Vector2, r: float, kind: int, ink: Color) -> void:
	if r < 2.0:
		return
	var paper := Color.WHITE if ink == Color.BLACK else Color.BLACK
	match kind:
		0:
			Shapes.disc(self, at, r, ink)
		1:
			draw_rect(Rect2(at - Vector2(r, r) * 0.86, Vector2(r, r) * 1.72), ink)
		2:
			_points(at, r * 1.12, [Vector2(0, -1), Vector2(0.95, 0.75), Vector2(-0.95, 0.75)], ink)
		3:
			Shapes.ring(self, at, r, 0.35, ink)
		4:
			draw_rect(Rect2(at - Vector2(r, r * 0.32), Vector2(r * 2.0, r * 0.64)), ink)
			draw_rect(Rect2(at - Vector2(r * 0.32, r), Vector2(r * 0.64, r * 2.0)), ink)
		5:
			var star := PackedVector2Array()
			for i in 10:
				star.append(at + Vector2.from_angle(-PI / 2 + i * PI / 5) * r * (1.15 if i % 2 == 0 else 0.5))
			draw_colored_polygon(star, ink)
		6:
			Shapes.disc(self, at, r, ink)
			Shapes.disc(self, at + Vector2(r * 0.5, -r * 0.2), r * 0.82, paper)
		7:
			_points(at, r, [Vector2(-0.9, -1), Vector2(0.9, -1), Vector2(0, 0)], ink)
			_points(at, r, [Vector2(-0.9, 1), Vector2(0, 0), Vector2(0.9, 1)], ink)
		8:
			for y in [-0.75, 0.0, 0.75]:
				draw_rect(Rect2(at + Vector2(-r, y * r - r * 0.2), Vector2(r * 2.0, r * 0.4)), ink)
		9:
			_points(at, r, [Vector2(0, -1.1), Vector2(1, 0), Vector2(0.4, 0), Vector2(0.4, 1), Vector2(-0.4, 1), Vector2(-0.4, 0), Vector2(-1, 0)], ink)
		10:
			for spot: Vector2 in [Vector2(-0.6, -0.6), Vector2(0.6, -0.6), Vector2(-0.6, 0.6), Vector2(0.6, 0.6)]:
				Shapes.disc(self, at + spot * r, r * 0.4, ink)
		11:
			for flip in [-1.0, 1.0]:
				draw_line(at + Vector2(-r, -r * flip) * 0.85, at + Vector2(r, r * flip) * 0.85, ink, r * 0.5)


func _points(at: Vector2, r: float, list: Array, ink: Color) -> void:
	var made := PackedVector2Array()
	for point: Vector2 in list:
		made.append(at + point * r)
	draw_colored_polygon(made, ink)
