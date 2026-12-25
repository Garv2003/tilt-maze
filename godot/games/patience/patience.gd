extends Node2D
## Patience: the classic solitaire. Build every suit from ace to king. All deals
## come from levels.json, where a search has already won each of them, so none is
## hopeless, and every move can be taken back.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Save := preload("res://shared/save.gd")
const Cards := preload("res://shared/cards.gd")

const FILE := "res://games/patience/levels.json"
const COLUMNS := 7
## Where cards can come from or go to, after the columns 0 to 6.
const PILE := 7
const HOME := 8
const STOCK := 12
const NONE := -1
const TAP := 18.0  # pixels a finger may move and still count as a tap
const AUTO_TIME := 0.075  # between cards when the rest plays itself
const DONE_TIME := 0.9
const HINT_TIME := 2.2

static var _deals: Array = []

var level := 1
var turn := 1  # cards turned over at once
var target := 0
var path: PackedStringArray = []  # a way to win, found by the generator
var columns: Array[Array] = []
var down: Array[int] = []  # how many cards of a column lie face down
var homes: Array[int] = []  # cards sent home, by suit
var stock: Array[int] = []  # last one is on top
var pile: Array[int] = []
var moves := 0
var done := false

var hud := Hud.new()

var _undo: Array[Dictionary] = []
var _known := {}  # position -> next step on the way to win
var _auto := 0.0
var _finish := 0.0
var _stuck := false

var _seen := {}  # card -> where it is drawn
var _since := 0.0
var _finger := -1
var _press := Vector2.ZERO
var _grab := Vector2.ZERO
var _hand := Vector2.ZERO  # corner of the first dragged card
var _from := NONE
var _count := 0
var _dragging := false
var _cursor := Vector2i(NONE, 0)  # place, and cards counted from the end
var _marks: Array[Vector2i] = []
var _mark_left := 0.0
var _area := Rect2()
var _dirty := true
var _undo_button := Ui.button("Undo", Ui.Kind.OUTLINE)
var _hint_button := Ui.button("Hint", Ui.Kind.OUTLINE)


func _ready() -> void:
	Cards.prepare(self)
	for button: Button in [_undo_button, _hint_button]:
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(200, 88)
		add_child(button)
	_undo_button.pressed.connect(undo)
	_hint_button.pressed.connect(hint)
	hud.setup(self, "patience", "PATIENCE", "")
	hud.next.connect(func() -> void: deal(level + 1))
	deal(Save.best("patience") + 1)


func restart() -> void:
	deal(level)


static func deals() -> Array:
	if _deals.is_empty():
		_deals = load(FILE).data
	return _deals


## After the last shipped deal they come round again with their suits traded,
## which looks new and is won the same way.
static func deck_of(number: int) -> Array[int]:
	var all := deals()
	var trade := ((number - 1) / all.size()) % 8
	var cards: Array[int] = []
	for letter in all[(number - 1) % all.size()].deck.to_ascii_buffer():
		var card: int = letter - 65 if letter < 91 else letter - 71
		var suit := card / 13
		if trade & (2 if suit % 2 else 1):
			suit = (suit + 2) % 4
		if trade & 4:
			suit = (suit + 1) % 4
		cards.append(suit * 13 + card % 13)
	return cards


func deal(number: int) -> void:
	level = number
	var info: Dictionary = deals()[(level - 1) % deals().size()]
	turn = int(info.turn)
	path = info.path.split(" ")
	target = path.size()
	var cards := deck_of(level)
	columns.assign([[], [], [], [], [], [], []])
	down.assign([0, 1, 2, 3, 4, 5, 6])
	homes.assign([0, 0, 0, 0])
	var next := 0
	for row in COLUMNS:
		for column in range(row, COLUMNS):
			columns[column].append(cards[next])
			next += 1
	stock = cards.slice(next)
	stock.reverse()
	pile.clear()
	_learn_path()
	moves = 0
	done = false
	_undo.clear()
	_auto = 0.0
	_finish = 0.0
	_drop_hand()
	_cursor = Vector2i(NONE, 0)
	_marks.clear()
	_seen.clear()
	for card in 52:
		_seen[card] = _place(STOCK)
	hud.title.text = "Deal %d" % level if turn == 1 else "Deal %d, turn three" % level
	hud.show_hint("BUILD EACH SUIT FROM ACE TO KING" if level <= 3 else "", 14.0)
	hud.play("whoosh")
	_changed()


## Plays the known way once in secret, so that a hint can follow it from any
## position on it.
func _learn_path() -> void:
	_known.clear()
	var start := _snapshot()
	for step in path:
		_known[_key()] = step
		_do_step(step)
	_restore(start)


func _key() -> String:
	return "%s%s%s%d" % [columns, down, homes, stock.size()]


func _snapshot() -> Dictionary:
	return {
		"columns": columns.map(func(cards: Array) -> Array: return cards.duplicate()),
		"down": down.duplicate(), "homes": homes.duplicate(),
		"stock": stock.duplicate(), "pile": pile.duplicate(), "moves": moves,
	}


func _restore(old: Dictionary) -> void:
	columns.assign(old.columns)
	down = old.down
	homes = old.homes
	stock = old.stock
	pile = old.pile
	moves = old.moves


# The rules.

func cards_at(from: int, count := 1) -> Array:
	if from == PILE:
		return pile.slice(-1) if count == 1 else []
	if from >= HOME:
		var suit := from - HOME
		return [suit * 13 + homes[suit] - 1] if homes[suit] > 0 and count == 1 else []
	if count < 1 or count > columns[from].size() - down[from]:
		return []
	return columns[from].slice(-count)


func can_move(from: int, count: int, to: int) -> bool:
	var cards := cards_at(from, count)
	if cards.is_empty() or from == to:
		return false
	var card: int = cards[0]
	if to >= HOME:
		return from < HOME and count == 1 and homes[Cards.suit(card)] == Cards.rank(card)
	if to >= COLUMNS:
		return false
	if columns[to].is_empty():
		return Cards.rank(card) == 12
	var below: int = columns[to][-1]
	return Cards.rank(below) == Cards.rank(card) + 1 and Cards.is_red(below) != Cards.is_red(card)


## Any place from HOME up means the home of the card's own suit.
func move(from: int, count: int, to: int) -> bool:
	if done or not can_move(from, count, to):
		return false
	_undo.append(_snapshot())
	var opened := from < COLUMNS and down[from] > 0 and columns[from].size() - count == down[from]
	_do_move(from, count, to)
	moves += 1
	if to >= HOME:
		var suit := Cards.suit(_seen_home)
		hud.play("good", 0.8 + homes[suit] * 0.06)
		if homes[suit] == 13:
			hud.play("great")
			hud.burst(_place(HOME + suit) + _card() / 2.0, Ui.ACCENT, 18)
	else:
		hud.play("tap", 1.12 if opened else 0.9)
	hud.buzz(8)
	_changed()
	return true


var _seen_home := 0  # the card sent home last


func _do_move(from: int, count: int, to: int) -> void:
	var cards := cards_at(from, count)
	if from == PILE:
		pile.pop_back()
	elif from >= HOME:
		homes[from - HOME] -= 1
	else:
		columns[from].resize(columns[from].size() - count)
		down[from] = mini(down[from], maxi(0, columns[from].size() - 1))
	if to >= HOME:
		_seen_home = cards[0]
		homes[Cards.suit(cards[0])] += 1
	else:
		columns[to].append_array(cards)


## Turns cards over, or the whole pile once the stock is empty.
func draw() -> bool:
	if done or stock.is_empty() and pile.is_empty():
		return false
	_undo.append(_snapshot())
	hud.play("whoosh" if stock.is_empty() else "tick", 1.0)
	_do_draw()
	moves += 1
	_changed()
	return true


func _do_draw() -> void:
	if stock.is_empty():
		stock = pile
		stock.reverse()
		pile = []
	else:
		for i in mini(turn, stock.size()):
			pile.append(stock.pop_back())


func undo() -> void:
	if done or _undo.is_empty():
		return
	_drop_hand()
	_restore(_undo.pop_back())
	hud.play("tick", 0.8)
	_changed()


## Steps as the generator writes them: see generate.mjs.
static func read_step(step: String) -> Vector3i:
	if step == "D":
		return Vector3i(STOCK, 0, 0)
	var from := PILE if step[0] == "W" else int(step[0])
	if step[1] == "F":
		return Vector3i(from, 1, HOME)
	return Vector3i(PILE, 1, int(step[1])) if from == PILE else Vector3i(from, step[1].hex_to_int(), int(step[2]))


func _do_step(step: String) -> void:
	var what := read_step(step)
	if what.x == STOCK:
		_do_draw()
	else:
		_do_move(what.x, what.y, what.z)


func play_step(step: String) -> bool:
	var what := read_step(step)
	return draw() if what.x == STOCK else move(what.x, what.y, what.z)


func won() -> bool:
	return homes[0] + homes[1] + homes[2] + homes[3] == 52


## True once nothing can go wrong any more: the rest then plays itself.
func is_settled() -> bool:
	return down.max() == 0 and (turn == 1 or stock.is_empty() and pile.is_empty())


func _changed() -> void:
	hud.message.text = "%d / %d" % [moves, target]
	_marks.clear()
	_dirty = true
	if won():
		done = true
		_finish = 0.0
		hud.play("great")
		hud.buzz(30)
		for suit in 4:
			hud.burst(_place(HOME + suit) + _card() / 2.0, Ui.ACCENT, 10)
	var stuck := not done and suggest().x == NONE
	if stuck:
		hud.show_hint("No moves left: take some back", 60.0)
	elif _stuck:
		hud.show_hint("")
	_stuck = stuck
	Ui.style(_undo_button, Ui.Kind.ACCENT if stuck else Ui.Kind.OUTLINE)


## A useful move as (from, count, to), (STOCK, 0, 0) to turn cards, or NONE when
## nothing is left to try.
func suggest() -> Vector3i:
	var known: String = _known.get(_key(), "")
	if known != "":
		return read_step(known)
	var best := Vector3i(NONE, 0, 0)
	var top := 0.0
	for from in COLUMNS:
		if columns[from].is_empty():
			continue
		if can_move(from, 1, HOME):
			var worth := 70.0 if _is_safe(columns[from][-1]) else 30.0
			if worth > top:
				top = worth
				best = Vector3i(from, 1, HOME)
		var open: int = columns[from].size() - down[from]
		for count in range(1, open + 1):
			var card: int = columns[from][-count]
			var worth := 0.0
			if count == open:
				worth = 50.0 + down[from] if down[from] > 0 else 0.0 if Cards.rank(card) == 12 else 15.0
			else:
				# Worth it only to free a card that can go home.
				var under: int = columns[from][-count - 1]
				worth = 20.0 if homes[Cards.suit(under)] == Cards.rank(under) else 0.0
			for to in COLUMNS:
				if worth > top and can_move(from, count, to):
					top = worth
					best = Vector3i(from, count, to)
	if not pile.is_empty():
		for to: int in [HOME, 0, 1, 2, 3, 4, 5, 6]:
			var worth := 40.0 if to != HOME else 60.0 if _is_safe(pile[-1]) else 28.0
			if worth > top and can_move(PILE, 1, to):
				top = worth
				best = Vector3i(PILE, 1, to)
	if best.x == NONE and _stock_helps():
		best.x = STOCK
	return best


## Nothing left could want to lie on this card.
func _is_safe(card: int) -> bool:
	var rank := Cards.rank(card)
	var other := 0 if Cards.is_red(card) else 1
	return rank <= 1 or homes[other] >= rank and homes[other + 2] >= rank


## Whether any card that turning can bring up could be played.
func _stock_helps() -> bool:
	var all := pile.duplicate()
	for i in range(stock.size() - 1, -1, -1):
		all.append(stock[i])
	var shown := {}
	var at := pile.size()
	while at < all.size():
		at = mini(at + turn, all.size())
		shown[at] = true
	at = 0
	while at < all.size():
		at = mini(at + turn, all.size())
		shown[at] = true
	for place in shown:
		var card: int = all[place - 1]
		if homes[Cards.suit(card)] == Cards.rank(card):
			return true
		for column in columns:
			if column.is_empty():
				if Cards.rank(card) == 12:
					return true
			elif Cards.rank(column[-1]) == Cards.rank(card) + 1 and Cards.is_red(column[-1]) != Cards.is_red(card):
				return true
	return false


## Sends the card, with all that lies on it, to its best place.
func send(from: int, count: int) -> bool:
	if from < HOME and count == 1 and move(from, 1, HOME):
		return true
	for blank in [false, true]:
		for to in COLUMNS:
			if columns[to].is_empty() != blank:
				continue
			# A king that already starts its column has nowhere better to go.
			if blank and from < COLUMNS and count == columns[from].size():
				continue
			if move(from, count, to):
				return true
	return false


func hint() -> void:
	if done or _dragging:
		return
	var what := suggest()
	if what.x == NONE:
		hud.play("hit", 0.8)
		return
	hud.play("tick", 1.3)
	_marks = [Vector2i(what.x, what.y)]
	if what.x != STOCK:
		var card: int = cards_at(what.x, what.y)[0]
		_marks.append(Vector2i(HOME + Cards.suit(card) if what.z >= HOME else what.z, 1))
	_mark_left = HINT_TIME
	_dirty = true


func advance(delta: float) -> void:
	_since += delta
	if _mark_left > 0.0:
		_mark_left -= delta
		if _mark_left <= 0.0:
			_marks.clear()
			_dirty = true
	if done:
		if _finish < DONE_TIME:
			_finish += delta
			if _finish >= DONE_TIME:
				var headline := "PERFECT" if moves <= target else "GREAT" if moves <= target * 1.3 else "SOLVED"
				hud.cleared(level, headline, "%d moves   Target %d" % [moves, target])
		return
	if is_settled() and _finger == NONE:
		_auto += delta
		if _auto >= AUTO_TIME:
			_auto = 0.0
			_play_rest()


## Sends one more card home. These moves are free.
func _play_rest() -> void:
	var count := moves
	var sent := false
	for from in PILE + 1:
		if move(from, 1, HOME):
			sent = true
			break
	if not sent:
		draw()
	moves = count
	hud.message.text = "%d / %d" % [moves, target]


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


# Places on screen.

func _card() -> Vector2:
	var wide := minf((hud.area().size.x - 42.0) / COLUMNS, 96.0)
	return Vector2(wide, wide * Cards.TALL)


func _left(column: int) -> float:
	var room := hud.area()
	var wide := minf(room.size.x / COLUMNS, 116.0)
	return room.get_center().x + (column - COLUMNS / 2.0) * wide + (wide - _card().x) / 2.0


## Homes on the left; the stock on the right, near the thumb.
func _place(place: int) -> Vector2:
	var y := hud.area().position.y + 4.0
	if place >= HOME and place < STOCK:
		return Vector2(_left(place - HOME), y)
	return Vector2(_left(6 if place == STOCK else 5), y)


func _columns_top() -> float:
	return _place(HOME).y + _card().y + 26.0


func _buttons_top() -> float:
	return hud.area().end.y - 92.0


## Steps between cards in a column, for face down and face up ones. Long
## columns are pressed together to stay clear of the buttons.
func _steps(column: int) -> Vector2:
	var card := _card()
	var steps := Vector2(card.x * 0.2, card.x * 0.6)
	var need := steps.x * down[column] + steps.y * maxi(0, columns[column].size() - down[column] - 1)
	var room := _buttons_top() - 20.0 - _columns_top() - card.y
	if need > room:
		# Hidden cards give way first, so that the ranks stay readable.
		steps.x = card.x * 0.08
		steps.y = minf(steps.y, (room - steps.x * down[column]) / maxi(1, columns[column].size() - down[column] - 1))
	return steps


func _slot(column: int, index: int) -> Vector2:
	var steps := _steps(column)
	return Vector2(_left(column), _columns_top() + steps.x * mini(index, down[column]) + steps.y * maxi(0, index - down[column]))


func _pile_at(index: int) -> Vector2:
	return _place(PILE) - Vector2(_card().x * 0.5 * clampi(pile.size() - 1 - index, 0, 2), 0)


## The place and the number of cards under a point, NONE if there is nothing.
func find(point: Vector2) -> Vector2i:
	var card := _card()
	if Rect2(_place(STOCK), card).grow(8).has_point(point):
		return Vector2i(STOCK, 0)
	if Rect2(_place(PILE), card).grow(6).has_point(point):
		return Vector2i(PILE, 1)
	for suit in 4:
		if Rect2(_place(HOME + suit), card).grow(3).has_point(point):
			return Vector2i(HOME + suit, 1)
	for column in COLUMNS:
		if absf(point.x - _left(column) - card.x / 2.0) > card.x / 2.0 + 3.0 or point.y < _columns_top():
			continue
		for i in range(columns[column].size() - 1, -1, -1):
			var top := _slot(column, i).y
			var last: bool = i == columns[column].size() - 1
			if point.y >= top and point.y <= top + card.y + (24.0 if last else 0.0):
				return Vector2i(column, columns[column].size() - i)
		return Vector2i(column, 0)
	return Vector2i(NONE, 0)


func _unhandled_input(event: InputEvent) -> void:
	if done:
		return
	if event is InputEventScreenTouch:
		if event.pressed and _finger == NONE:
			_touch(event.index, event.position)
		elif not event.pressed and event.index == _finger:
			_let_go(event.position)
	elif event is InputEventScreenDrag and event.index == _finger:
		if not _dragging and event.position.distance_to(_press) > TAP and not cards_at_safe(_from, _count).is_empty():
			_dragging = true
			hud.play("tick")
		_hand = event.position - _grab
		_dirty = true
	elif event is InputEventKey and event.pressed and event.keycode in [KEY_U, KEY_Z, KEY_BACKSPACE]:
		undo()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_H:
		hint()
	elif event.is_action_pressed("ui_accept"):
		if _cursor.x == NONE:
			_cursor = Vector2i(STOCK, 0)
		else:
			_tap(_cursor)
		_fix_cursor()
	else:
		for way in [["ui_left", Vector2i.LEFT], ["ui_right", Vector2i.RIGHT], ["ui_up", Vector2i.UP], ["ui_down", Vector2i.DOWN]]:
			if event.is_action_pressed(way[0], true):
				_arrow(way[1])


func cards_at_safe(from: int, count: int) -> Array:
	return [] if from == NONE or from == STOCK else cards_at(from, count)


func _touch(finger: int, point: Vector2) -> void:
	_cursor = Vector2i(NONE, 0)
	_dirty = true
	var what := find(point)
	if what.x == NONE:
		return
	_finger = finger
	_press = point
	_from = what.x
	_count = what.y
	var corner := _place(what.x) if what.x >= COLUMNS else _slot(what.x, columns[what.x].size() - what.y)
	_grab = point - corner
	_hand = corner


func _let_go(point: Vector2) -> void:
	var from := _from
	var count := _count
	var dragged := _dragging
	_drop_hand()
	if not dragged:
		if point.distance_to(_press) <= TAP * 2.0:
			_tap(Vector2i(from, count))
		return
	# The middle of the dragged card counts, then the finger.
	for at: Vector2 in [_hand + _card() / 2.0, point]:
		for to in COLUMNS:
			if absf(at.x - _left(to) - _card().x / 2.0) <= _card().x * 0.56 and at.y > _columns_top() - 30.0:
				if move(from, count, to):
					return
		if at.y <= _columns_top() and move(from, count, HOME):
			return
	hud.play("tick", 0.7)


func _drop_hand() -> void:
	_finger = NONE
	_from = NONE
	_count = 0
	_dragging = false
	_dirty = true


func _tap(what: Vector2i) -> void:
	if what.x == STOCK:
		draw()
	elif not send(what.x, what.y):
		hud.play("tick", 0.6)


func _arrow(way: Vector2i) -> void:
	_dirty = true
	if _cursor.x == NONE:
		_cursor = Vector2i(STOCK, 0)
	elif _cursor.x < COLUMNS:
		if way.x != 0:
			_cursor = Vector2i(posmod(_cursor.x + way.x, COLUMNS), 1)
		elif way == Vector2i.DOWN:
			_cursor.y -= 1
		elif _cursor.y < columns[_cursor.x].size() - down[_cursor.x]:
			_cursor.y += 1
		else:
			_cursor = Vector2i(HOME + _cursor.x if _cursor.x < 4 else PILE if _cursor.x < 6 else STOCK, 1)
	else:
		var row := [HOME, HOME + 1, HOME + 2, HOME + 3, PILE, STOCK]
		var at := row.find(_cursor.x)
		if way.x != 0:
			_cursor = Vector2i(row[posmod(at + way.x, row.size())], 1)
		elif way == Vector2i.DOWN:
			_cursor = Vector2i(at if at < 4 else at + 1, 1)
	_fix_cursor()


func _fix_cursor() -> void:
	if _cursor.x >= 0 and _cursor.x < COLUMNS:
		_cursor.y = clampi(_cursor.y, 1, maxi(1, columns[_cursor.x].size() - down[_cursor.x]))
	_dirty = true


## Cards glide to where they belong. A still table is not drawn again.
func refresh() -> void:
	if _area != hud.area():
		_area = hud.area()
		_dirty = true
	var y := _buttons_top()
	var middle := _area.get_center().x
	_undo_button.position = Vector2(middle - 212.0, y)
	_hint_button.position = Vector2(middle + 12.0, y)
	_undo_button.size = Vector2(200, 88)
	_hint_button.size = Vector2(200, 88)
	var part := 1.0 - exp(-_since * 20.0)
	_since = 0.0
	for column in COLUMNS:
		for i in columns[column].size():
			_glide(columns[column][i], _slot(column, i), part)
	for i in pile.size():
		_glide(pile[i], _pile_at(i), part)
	for card in stock:
		_glide(card, _place(STOCK), 1.0)
	for suit in 4:
		for rank in homes[suit]:
			_glide(suit * 13 + rank, _place(HOME + suit), part)
	if _dirty:
		_dirty = false
		queue_redraw()


func _glide(card: int, to: Vector2, part: float) -> void:
	var at: Vector2 = _seen[card]
	if at != to:
		_seen[card] = to if at.distance_to(to) < 0.5 else at.lerp(to, part)
		_dirty = true


func _draw() -> void:
	var size := _card()
	var late: Array[int] = []  # cards on their way lie on top
	var held := cards_at_safe(_from, _count) if _dragging else []
	Cards.slot(self, Rect2(_place(STOCK), size), 0.42)
	if not stock.is_empty():
		Cards.back(self, Rect2(_place(STOCK), size))
		Cards.text_at(self, _place(STOCK) + size / 2.0, str(stock.size()), 34, Color.WHITE)
	elif not pile.is_empty():
		_draw_again(_place(STOCK) + size / 2.0, size.x * 0.24)
	Cards.slot(self, Rect2(_place(PILE), size), 0.24)
	for suit in 4:
		var at := _place(HOME + suit)
		Cards.slot(self, Rect2(at, size), 0.42)
		Cards.pip(self, at + size / 2.0, size.x * 0.5, suit, Color(0.42, 0.42, 0.42))
		for rank in range(maxi(0, homes[suit] - 2), homes[suit]):
			var card := suit * 13 + rank
			if card not in held:
				_draw_card(card, at, size, late)
	for i in range(maxi(0, pile.size() - 4), pile.size()):
		if pile[i] not in held:
			_draw_card(pile[i], _pile_at(i), size, late, 1.0 if i == pile.size() - 1 else 0.72)
	for column in COLUMNS:
		if columns[column].is_empty():
			Cards.slot(self, Rect2(_slot(column, 0), size), 0.24)
		for i in columns[column].size():
			var card: int = columns[column][i]
			if i < down[column]:
				Cards.back(self, Rect2(_seen[card], size))
			elif card not in held:
				_draw_card(card, _slot(column, i), size, late)
	for card in late:
		Cards.face(self, Rect2(_seen[card], size), card)
	for mark in _marks:
		_draw_mark(mark, size)
	if _cursor.x != NONE:
		_draw_mark(_cursor, size)
	if not held.is_empty():
		var step := size.x * 0.6
		Cards.frame(self, Rect2(_hand, size + Vector2(0, step * (held.size() - 1))), Ui.ACCENT)
		for i in held.size():
			_seen[held[i]] = _hand + Vector2(0, step * i)
			Cards.face(self, Rect2(_seen[held[i]], size), held[i])


func _draw_card(card: int, to: Vector2, size: Vector2, late: Array[int], tone := 1.0) -> void:
	if _seen[card].distance_squared_to(to) > 4.0:
		late.append(card)
	else:
		Cards.face(self, Rect2(_seen[card], size), card, tone)


func _draw_mark(what: Vector2i, size: Vector2) -> void:
	var rect := Rect2(_place(what.x), size)
	if what.x < COLUMNS:
		var last: int = maxi(0, columns[what.x].size() - 1)
		var first: int = maxi(0, columns[what.x].size() - what.y)
		rect = Rect2(_slot(what.x, first), size + Vector2(0, _slot(what.x, last).y - _slot(what.x, first).y))
	# Drawn as a line on top, so that it hides no card beside it.
	Cards.outline(self, rect, Ui.ACCENT)


## A round arrow: the pile can be turned over.
func _draw_again(at: Vector2, radius: float) -> void:
	draw_arc(at, radius, -0.3, TAU - 1.3, 32, Color(0.8, 0.8, 0.8), 6.0, true)
	var tip := at + Vector2.from_angle(-0.3) * radius
	draw_colored_polygon(PackedVector2Array([tip + Vector2(-14, 2), tip + Vector2(14, 2), tip + Vector2(0, -18)]), Color(0.8, 0.8, 0.8))
