extends Node2D
## Up Down: play open cards that are one higher or lower than the pile. Runs pay
## 1, 2, 3 and so on until a card is turned from the stock. Clear the board and
## the next one comes with fewer cards in the stock.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Save := preload("res://shared/save.gd")
const Cards := preload("res://shared/cards.gd")

const NONE := -1
const CLEAR_PAY := 10
const SPARE_PAY := 3  # for each card left in the stock
const NEXT_TIME := 1.5
const END_TIME := 0.9

## Boards as (column in half cards, row). A card lies on those one row up that
## it overlaps.
const WALL := [
	Vector2i(2, 0), Vector2i(4, 0), Vector2i(6, 0), Vector2i(8, 0), Vector2i(10, 0),
	Vector2i(1, 1), Vector2i(3, 1), Vector2i(5, 1), Vector2i(7, 1), Vector2i(9, 1), Vector2i(11, 1),
]
const PEAKS := [
	Vector2i(3, 0), Vector2i(9, 0),
	Vector2i(2, 1), Vector2i(4, 1), Vector2i(8, 1), Vector2i(10, 1),
	Vector2i(1, 2), Vector2i(3, 2), Vector2i(5, 2), Vector2i(7, 2), Vector2i(9, 2), Vector2i(11, 2),
	Vector2i(0, 3), Vector2i(2, 3), Vector2i(4, 3), Vector2i(6, 3), Vector2i(8, 3), Vector2i(10, 3), Vector2i(12, 3),
]
const HILL := [
	Vector2i(6, 0),
	Vector2i(5, 1), Vector2i(7, 1),
	Vector2i(4, 2), Vector2i(6, 2), Vector2i(8, 2),
	Vector2i(3, 3), Vector2i(5, 3), Vector2i(7, 3), Vector2i(9, 3),
	Vector2i(2, 4), Vector2i(4, 4), Vector2i(6, 4), Vector2i(8, 4), Vector2i(10, 4),
	Vector2i(1, 5), Vector2i(3, 5), Vector2i(5, 5), Vector2i(7, 5), Vector2i(9, 5), Vector2i(11, 5),
]
const STREETS := [
	Vector2i(0, 0), Vector2i(2, 0), Vector2i(4, 0), Vector2i(6, 0), Vector2i(8, 0),
	Vector2i(0, 1), Vector2i(2, 1), Vector2i(4, 1), Vector2i(6, 1), Vector2i(8, 1),
	Vector2i(0, 2), Vector2i(2, 2), Vector2i(4, 2), Vector2i(6, 2), Vector2i(8, 2),
	Vector2i(0, 3), Vector2i(2, 3), Vector2i(4, 3), Vector2i(6, 3), Vector2i(8, 3),
]
const SHAPES := [WALL, PEAKS, STREETS, HILL]

var rng := RandomNumberGenerator.new()
var board := 1
var shape: Array = WALL
var lids: Array[Array] = []  # places that lie on each place
var cards: Array[int] = []  # by place in the shape, NONE once played
var stock: Array[int] = []  # last one is on top
var top := NONE
var run := 0
var score := 0
var best_run := 0
## One known way to clear the board: a place to play, or NONE to turn a card.
var answer: Array[int] = []
var over := false
var cleared := false
var stuck := false

var hud := Hud.new()

var _undo: Array[Dictionary] = []
var _seen := {}
var _wait := 0.0
var _since := 0.0
var _under := NONE  # the card the top one is gliding onto
var _cursor := NONE
var _area := Rect2()
var _note := ""
var _note_age := 9.0
var _dirty := true
var _button := Ui.button("Undo", Ui.Kind.OUTLINE)


func _ready() -> void:
	Cards.prepare(self)
	_button.focus_mode = Control.FOCUS_NONE
	_button.custom_minimum_size = Vector2(170, 96)
	_button.pressed.connect(undo)
	add_child(_button)
	hud.setup(self, "up_down", "UP DOWN", "")
	restart()


func restart() -> void:
	score = 0
	best_run = 0
	over = false
	hud.score(0)
	deal(1)
	hud.show_hint("TAP A CARD ONE HIGHER OR LOWER", 14.0)


static func shape_at(number: int) -> Array:
	return SHAPES[(number - 1) % SHAPES.size()]


## Cards to turn on each board: plenty at first.
static func stock_at(number: int) -> int:
	var lap := (number - 1) / SHAPES.size()
	return maxi([15, 17, 18, 19][(number - 1) % SHAPES.size()] - lap * 2, 8)


func deal(number: int) -> void:
	board = number
	shape = shape_at(board)
	lids.clear()
	for at: Vector2i in shape:
		lids.append(range(shape.size()).filter(func(other: int) -> bool:
			return shape[other].y == at.y + 1 and absi(shape[other].x - at.x) <= 1))
	while not _try_deal(stock_at(board)):
		pass
	run = 0
	cleared = false
	stuck = false
	_undo.clear()
	_under = NONE
	_seen.clear()
	_cursor = NONE
	hud.title.text = "Board %d" % board
	hud.play("whoosh")
	_changed()


## Shuffles by playing: takes the board apart in a random order with cards from
## one deck, each one above or below the last, turning the stock now and then.
## Playing it like that again clears the board, so every deal can be won.
func _try_deal(count: int) -> bool:
	var left: Array[Array] = []
	for rank in 13:
		var suits: Array = [0, 1, 2, 3]
		for i in range(3, 0, -1):
			var j := rng.randi_range(0, i)
			var kept: int = suits[i]
			suits[i] = suits[j]
			suits[j] = kept
		left.append(suits.map(func(suit: int) -> int: return suit * 13 + rank))
	var places := shape.size()
	# After how many played cards each stock card is turned.
	var turns: Array[int] = []
	for i in count:
		turns.append(rng.randi_range(0, places - 1))
	turns.sort()
	cards.resize(places)
	cards.fill(0)
	answer.clear()
	var turned: Array[int] = []
	var first := rng.randi_range(0, 12)
	var rank := first
	var start: int = left[first].pop_back()
	var played := 0
	while played < places:
		var near: Array[int] = []
		for way in [1, 12]:
			var other: int = (rank + way) % 13
			for i in left[other].size():
				near.append(other)
		if not turns.is_empty() and turns[0] <= played or near.is_empty():
			if turns.is_empty():
				return false
			turns.pop_front()
			var any: Array[int] = []
			for other in 13:
				for i in left[other].size():
					any.append(other)
			rank = any[rng.randi() % any.size()]
			turned.append(left[rank].pop_back())
			answer.append(NONE)
			continue
		rank = near[rng.randi() % near.size()]
		var open: Array[int] = []
		for place in places:
			if cards[place] != NONE and _is_open(place):
				open.append(place)
		var place: int = open[rng.randi() % open.size()]
		answer.append(place)
		answer.append(left[rank].pop_back())  # the card itself, taken out below
		cards[place] = NONE
		played += 1
	# Now put the cards back where they were taken from.
	var steps: Array[int] = []
	var i := 0
	while i < answer.size():
		steps.append(answer[i])
		if answer[i] != NONE:
			cards[answer[i]] = answer[i + 1]
			i += 1
		i += 1
	answer = steps
	turned.reverse()
	stock = turned
	top = start
	return true


func _is_open(place: int) -> bool:
	for other: int in lids[place]:
		if cards[other] != NONE:
			return false
	return true


func is_open(place: int) -> bool:
	return place >= 0 and place < cards.size() and cards[place] != NONE and _is_open(place)


## Ace and king are next to each other.
static func is_next(a: int, b: int) -> bool:
	return posmod(Cards.rank(a) - Cards.rank(b), 13) in [1, 12]


func can_play(place: int) -> bool:
	return not over and not cleared and is_open(place) and is_next(cards[place], top)


func play(place: int) -> bool:
	if not can_play(place):
		return false
	_undo.append({"place": place, "top": top, "run": run, "score": score, "best": best_run})
	_under = top
	top = cards[place]
	cards[place] = NONE
	run += 1
	best_run = maxi(best_run, run)
	score += run
	hud.score(score)
	hud.play("tap" if run < 3 else "good", pow(1.12, run - 1))
	hud.buzz(8)
	if run in [5, 10, 15]:
		hud.play("great", 1.0 + run * 0.02)
		hud.burst(_pile().get_center(), Ui.ACCENT, 8 + run)
	if cards.count(NONE) == cards.size():
		cleared = true
		_wait = 0.0
		var pay := CLEAR_PAY + SPARE_PAY * stock.size()
		score += pay
		hud.score(score)
		_say("Cleared +%d" % pay)
		hud.play("great")
		hud.buzz(25)
		hud.burst(_area.get_center(), Ui.ACCENT, 26)
	_changed()
	return true


## Turns the next stock card. The run starts again, and what was played before
## can no longer be taken back, because a hidden card has been seen.
func draw() -> bool:
	if over or cleared:
		return false
	if stock.is_empty():
		if stuck:
			_end()
		return false
	_undo.clear()
	_under = top
	top = stock.pop_back()
	_seen[top] = _pack().position
	run = 0
	hud.play("tick")
	hud.buzz(8)
	_changed()
	return true


## Free, but only back to the last turned card.
func undo() -> void:
	if over or cleared or _undo.is_empty():
		return
	var old: Dictionary = _undo.pop_back()
	cards[old.place] = top
	top = old.top
	run = old.run
	score = old.score
	best_run = old.best
	_under = NONE
	hud.score(score)
	hud.play("tick", 0.8)
	_changed()


func _changed() -> void:
	_dirty = true
	var was := stuck
	stuck = false
	if not over and not cleared and stock.is_empty():
		stuck = true
		for place in cards.size():
			if can_play(place):
				stuck = false
	if stuck and _undo.is_empty():
		_end()
	elif stuck:
		hud.show_hint("No card fits: undo, or tap End", 60.0)
	elif was:
		hud.show_hint("")
	Ui.style(_button, Ui.Kind.ACCENT if stuck else Ui.Kind.OUTLINE)


func _end() -> void:
	over = true
	_wait = 0.0
	_dirty = true


func _say(text: String) -> void:
	_note = text
	_note_age = 0.0


func advance(delta: float) -> void:
	_since += delta
	if _note_age < NEXT_TIME:
		_note_age += delta
		_dirty = true
	if cleared:
		_wait += delta
		if _wait >= NEXT_TIME:
			deal(board + 1)
	elif over and _wait < END_TIME:
		_wait += delta
		if _wait >= END_TIME:
			hud.finish(score)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


# Places on screen.

func _card() -> Vector2:
	var wide := minf(hud.area().size.x / (_span().y / 2.0) - 7.0, 140.0)
	return Vector2(wide, wide * Cards.TALL)


## Left edge and width of the shape, in half cards.
func _span() -> Vector2:
	var left := 99
	var right := 0
	for at: Vector2i in shape:
		left = mini(left, at.x)
		right = maxi(right, at.x + 2)
	return Vector2(left, right - left)


func _spot(place: int) -> Vector2:
	var room := hud.area()
	var card := _card()
	var rows := 1
	for at in shape:
		rows = maxi(rows, at.y + 1)
	# Low enough that the number above shows, and in the middle of the room.
	var free := room.size.y - _big().y - 116.0
	var step := minf(card.x * 1.12, (free - card.y) / maxi(1, rows - 1))
	var high := step * (rows - 1) + card.y
	var at: Vector2i = shape[place]
	return Vector2(room.get_center().x + (at.x - _span().x - _span().y / 2.0) * (card.x + 6.0) / 2.0 + 3.0, room.position.y + (free - high) / 2.0 + step * at.y)


## The pile and the stock are larger, so the card to match is plain to see.
func _big() -> Vector2:
	return Vector2(130.0, 130.0 * Cards.TALL)


func _pile() -> Rect2:
	var room := hud.area()
	var size := _big()
	return Rect2(Vector2(room.get_center().x - size.x / 2.0, room.end.y - size.y - 6.0), size)


func _pack() -> Rect2:
	var now := _pile()
	now.position.x = hud.area().position.x + 14.0
	return now


func _place_at(point: Vector2) -> int:
	var card := _card()
	# Lower rows lie on top.
	for place in range(cards.size() - 1, -1, -1):
		if cards[place] != NONE and Rect2(_spot(place), card).grow(4).has_point(point):
			return place
	return NONE


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if not event.pressed:
			return
		_cursor = NONE
		_dirty = true
		if _pack().grow(14).has_point(event.position):
			draw()
			return
		var place := _place_at(event.position)
		if place != NONE and not play(place):
			hud.play("tick", 0.6)
	elif event is InputEventKey and event.pressed and event.keycode in [KEY_U, KEY_Z, KEY_BACKSPACE]:
		undo()
	elif event.is_action_pressed("ui_accept"):
		if is_open(_cursor):
			if not play(_cursor):
				hud.play("tick", 0.6)
		elif _cursor == cards.size():
			draw()
		_fix_cursor()
	elif event.is_action_pressed("ui_left", true):
		_step(-1)
	elif event.is_action_pressed("ui_right", true):
		_step(1)
	elif event.is_action_pressed("ui_down"):
		_cursor = cards.size()
		_dirty = true
	elif event.is_action_pressed("ui_up"):
		_cursor = NONE
		_step(1)


## Walks over the open cards from left to right. The stock is the place after
## the last card.
func _step(way: int) -> void:
	var open: Array[int] = []
	for place in cards.size():
		if is_open(place):
			open.append(place)
	open.sort_custom(func(a: int, b: int) -> bool: return shape[a].x < shape[b].x or shape[a].x == shape[b].x and shape[a].y < shape[b].y)
	_dirty = true
	if open.is_empty():
		return
	var at := open.find(_cursor)
	_cursor = open[0] if at == -1 else open[posmod(at + way, open.size())]


func _fix_cursor() -> void:
	if _cursor != cards.size() and not is_open(_cursor):
		_cursor = NONE
		_step(1)
	_dirty = true


func refresh() -> void:
	if _area != hud.area():
		_area = hud.area()
		_seen.clear()
		_dirty = true
	_button.size = Vector2(170, 96)
	_button.position = Vector2(_area.end.x - 176.0, _pile().get_center().y - 48.0)
	var part := 1.0 - exp(-_since * 20.0)
	_since = 0.0
	for place in cards.size():
		if cards[place] != NONE:
			if not _seen.has(cards[place]):
				_seen[cards[place]] = Vector2(_spot(place).x, _area.position.y - 260.0)
			_glide(cards[place], _spot(place), part)
	_glide(top, _pile().position, part)
	if _dirty:
		_dirty = false
		queue_redraw()


func _glide(card: int, to: Vector2, part: float) -> void:
	var at: Vector2 = _seen.get(card, to)
	if at != to:
		at = to if at.distance_to(to) < 0.5 else at.lerp(to, part)
		_dirty = true
	_seen[card] = at


func _draw() -> void:
	var card := _card()
	# The first board points out what can be played.
	var help := board == 1 and Save.best("up_down") < 60
	for place in cards.size():
		if cards[place] == NONE:
			continue
		var rect := Rect2(_seen.get(cards[place], _spot(place)), card)
		var open := _is_open(place)
		if help and can_play(place):
			Cards.frame(self, rect.grow(-3), Ui.ACCENT)
		Cards.face(self, rect, cards[place], 1.0 if open else 0.5)
	if is_open(_cursor):
		Cards.outline(self, Rect2(_spot(_cursor), card), Ui.ACCENT)

	var pack := _pack()
	if stock.is_empty():
		Cards.slot(self, pack, 0.7 if stuck else 0.34)
		Cards.text_at(self, pack.get_center(), "End" if stuck else "0", 48, Color.WHITE if stuck else Color(0.6, 0.6, 0.6))
	else:
		# The edges of the cards below show how many there are.
		for i in range(mini(stock.size() - 1, 5), 0, -1):
			Cards.plate(self, Rect2(pack.position + Vector2(i * 5.0, 0), pack.size), Cards.BACK, Color(0.62, 0.62, 0.62), 3)
		Cards.back(self, pack)
		Cards.text_at(self, pack.get_center(), str(stock.size()), 56, Color.WHITE)
	if _cursor == cards.size():
		Cards.frame(self, pack, Ui.ACCENT)

	var pile := _pile()
	var size := _big()
	var at: Vector2 = _seen.get(top, pile.position)
	if _under != NONE and at != pile.position:
		Cards.face(self, pile, _under)
	else:
		Cards.frame(self, pile, Ui.ACCENT)
	var from := clampf(inverse_lerp(pile.position.y - 500.0, pile.position.y, at.y), 0.0, 1.0)
	Cards.face(self, Rect2(at, size * lerpf(card.x / size.x, 1.0, from)), top)
	_draw_line(pile)


## Says which cards fit, and what the next one pays.
func _draw_line(pile: Rect2) -> void:
	var y := pile.position.y - 62.0
	var text := _note
	if _note_age >= NEXT_TIME or _note == "":
		var rank := Cards.rank(top)
		text = "Play %s or %s" % [Cards.RANKS[posmod(rank - 1, 13)], Cards.RANKS[(rank + 1) % 13]]
		Cards.text_at(self, Vector2(pile.get_center().x, y), text, 42, Color.WHITE)
		if run > 0:
			var pay := "+%d" % (run + 1)
			var box := Rect2(_area.end.x - 146.0, y - 32.0, 116.0, 64.0)
			Cards.plate(self, box, Ui.ACCENT, Color.BLACK, 0)
			Cards.text_at(self, box.get_center(), pay, 42, Color.BLACK)
	else:
		Cards.text_at(self, Vector2(pile.get_center().x, y), text, 60, Ui.ACCENT)
