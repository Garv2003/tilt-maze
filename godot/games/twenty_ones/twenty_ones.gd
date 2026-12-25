extends Node2D
## Twenty Ones: lay each card on one of four columns. Exactly 21 clears a
## column, five cards clear it too, and going over 21 is a strike. One card can
## be kept aside. Every deck forgives one strike less.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Save := preload("res://shared/save.gd")
const Cards := preload("res://shared/cards.gd")

enum { FITS, CLEAR, FIVE, OVER }

const COLUMNS := 4
const FULL := 21
const FIVE_CARDS := 5
const STRIKES := 4  # in the first deck
const CHAIN_CARDS := 3  # a clear within this many cards of the last one chains
const PAY := 10
const FIVE_PAY := 20
const NONE := -1
const LEAVE := 0.75  # seconds until cleared cards are gone
const REST := 0.32  # of which they lie still, so the sum can be read
const END_TIME := 1.1

var rng := RandomNumberGenerator.new()
var columns: Array[Array] = []
var stock: Array[int] = []
var current := NONE
var kept := NONE
var score := 0
var deck := 1
var strikes := 0
var chain := 0
var since := 99  # cards since the last clear
var clears := 0
var laid := 0
var over := false

var hud := Hud.new()

var _seen := {}  # card -> where it is drawn
var _leaving: Array[Dictionary] = []
var _notes: Array[Dictionary] = []
var _age := 0.0
var _since_draw := 0.0
var _cursor := -1  # 0-3 columns, 4 the kept card
var _area := Rect2()
var _dirty := true


func _ready() -> void:
	Cards.prepare(self)
	hud.setup(self, "twenty_ones", "TWENTY ONES", "")
	restart()


func restart() -> void:
	columns.assign([[], [], [], []])
	stock = Cards.deck(rng)
	kept = NONE
	score = 0
	deck = 1
	strikes = 0
	chain = 0
	since = 99
	clears = 0
	laid = 0
	over = false
	_seen.clear()
	_leaving.clear()
	_notes.clear()
	_age = 0.0
	current = stock.pop_back()
	hud.score(0)
	hud.show_hint("MAKE 21 IN A COLUMN", 12.0)
	_dirty = true


## Strikes that end the run in this deck.
func allowed() -> int:
	return maxi(1, STRIKES + 1 - deck)


static func value(card: int) -> int:
	return mini(Cards.rank(card) + 1, 10)


## The best sum: an ace counts 11 when that does not go over.
static func total(cards: Array) -> int:
	var sum := 0
	var ace := false
	for card in cards:
		sum += value(card)
		ace = ace or value(card) == 1
	return sum + 10 if ace and sum + 10 <= FULL else sum


## What happens if the card goes on the column.
func result(column: int, card: int) -> int:
	var cards := columns[column] + [card]
	var sum := total(cards)
	return OVER if sum > FULL else CLEAR if sum == FULL else FIVE if cards.size() >= FIVE_CARDS else FITS


## How much the next clear is multiplied by.
func next_chain() -> int:
	return chain + 1 if since < CHAIN_CARDS else 1


func place(column: int) -> void:
	if over or current == NONE:
		return
	var what := result(column, current)
	var card := current
	columns[column].append(card)
	laid += 1
	hud.buzz(8)
	if what == FITS:
		since += 1
		hud.play("tap", 0.8 + total(columns[column]) * 0.02)
	elif what == OVER:
		strikes += 1
		since = 99
		chain = 0
		_note(column, "Over: %d" % total(columns[column]), false)
		hud.play("hit")
		hud.buzz(40)
		hud.shake(9.0)
	else:
		chain = next_chain()
		since = 0
		clears += 1
		var pay := (FIVE_PAY if what == FIVE else PAY) * chain
		score += pay
		hud.score(score)
		_note(column, ("Five cards +%d" if what == FIVE else "+%d") % pay, true)
		hud.play("great" if chain > 1 or what == FIVE else "good", 1.0 + (chain - 1) * 0.12)
		hud.buzz(20)
		hud.burst(_column(column).get_center(), Ui.ACCENT, mini(8 + chain * 5, 28))
	if what != FITS:
		for i in columns[column].size():
			_leaving.append({"card": columns[column][i], "at": _slot(column, i), "age": 0.0, "bad": what == OVER})
		columns[column] = []
	current = NONE
	if strikes >= allowed():
		over = true
		_age = 0.0
	else:
		_next()
		_teach(column)
	_dirty = true


## Two more rules, each told once it is of use. Good players do not need them.
func _teach(column: int) -> void:
	if deck > 1 or Save.best("twenty_ones") >= 150:
		return
	if laid == 4 and kept == NONE:
		hud.show_hint("TAP KEEP TO SAVE A CARD", 9.0)
	elif columns[column].size() == FIVE_CARDS - 1:
		hud.show_hint("FIVE CARDS CLEAR A COLUMN TOO", 9.0)


## Puts the card aside, or trades it with the one kept there.
func swap() -> void:
	if over or current == NONE:
		return
	var card := kept
	kept = current
	current = card
	hud.play("tick", 1.2)
	hud.buzz(8)
	if current == NONE:
		_next()
	_dirty = true


func _next() -> void:
	if stock.is_empty():
		deck += 1
		strikes = 0
		# Cards still on the table stay out of the new deck.
		stock = Cards.deck(rng)
		for card in columns[0] + columns[1] + columns[2] + columns[3] + [kept]:
			stock.erase(card)
		for card in stock:
			_seen.erase(card)
		hud.play("whoosh")
		hud.show_hint(("Deck %d: only %d strikes now" if allowed() > 1 else "Deck %d: only %d strike now") % [deck, allowed()], 7.0)
	current = stock.pop_back()
	_seen[current] = _stock_rect().position


func _note(column: int, text: String, good: bool) -> void:
	_notes.append({"column": column, "text": text, "age": 0.0, "good": good})


func advance(delta: float) -> void:
	_since_draw += delta
	for list in [_leaving, _notes]:
		for i in range(list.size() - 1, -1, -1):
			list[i].age += delta
			_dirty = true
			if list[i].age > (LEAVE if list == _leaving else 1.3):
				list.remove_at(i)
	if over and _age < END_TIME:
		_age += delta
		if _age >= END_TIME:
			hud.finish(score)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


## Cards glide to their places; a still table is not drawn again.
func refresh() -> void:
	if _area != hud.area():
		_area = hud.area()
		_dirty = true
	var part := 1.0 - exp(-_since_draw * 20.0)
	_since_draw = 0.0
	for column in COLUMNS:
		for i in columns[column].size():
			_glide(columns[column][i], _slot(column, i), part)
	_glide(current, _current_rect().position, part)
	_glide(kept, _kept_rect().position, part)
	if _dirty:
		_dirty = false
		queue_redraw()


func _glide(card: int, to: Vector2, part: float) -> void:
	if card == NONE:
		return
	var at: Vector2 = _seen.get(card, to)
	if at != to:
		at = to if at.distance_to(to) < 0.5 else at.lerp(to, part)
		_dirty = true
	_seen[card] = at


# Places on screen.

func _card() -> Vector2:
	var wide := minf((hud.area().size.x - 48.0) / COLUMNS, 170.0)
	return Vector2(wide, wide * Cards.TALL)


## Everything of a column, which is also what can be tapped.
func _column(column: int) -> Rect2:
	var room := hud.area()
	var wide := minf(room.size.x / COLUMNS, 200.0)
	var left := room.get_center().x - wide * COLUMNS / 2.0
	return Rect2(left + wide * column, room.position.y, wide, room.size.y - _card().y - 92.0)


func _slot(column: int, place_at: int) -> Vector2:
	var whole := _column(column)
	var card := _card()
	var step := minf((whole.size.y - 96.0 - card.y) / (FIVE_CARDS - 1), card.x * 0.62)
	return Vector2(whole.get_center().x - card.x / 2.0, whole.position.y + 86.0 + step * place_at)


func _current_rect() -> Rect2:
	var room := hud.area()
	var card := _card()
	return Rect2(Vector2(room.get_center().x - card.x / 2.0, room.end.y - card.y - 14.0), card)


func _kept_rect() -> Rect2:
	var now := _current_rect()
	now.position.x = _column(0).get_center().x - now.size.x / 2.0
	return now


func _stock_rect() -> Rect2:
	var now := _current_rect()
	now.position.x = _column(3).get_center().x - now.size.x / 2.0
	return now


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_cursor = -1
			_dirty = true
			for column in COLUMNS:
				if _column(column).has_point(event.position):
					place(column)
					return
			if _kept_rect().grow(18).has_point(event.position):
				swap()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_1 and event.keycode <= KEY_4:
			place(event.keycode - KEY_1)
			return
		if event.keycode in [KEY_5, KEY_H]:
			swap()
			return
	if event.is_action_pressed("ui_accept"):
		if _cursor == -1:
			_cursor = 0
		elif _cursor == COLUMNS:
			swap()
		else:
			place(_cursor)
		_dirty = true
	elif event.is_action_pressed("ui_left", true) or event.is_action_pressed("ui_right", true):
		var way := -1 if event.is_action_pressed("ui_left", true) else 1
		_cursor = 0 if _cursor in [-1, COLUMNS] else posmod(_cursor + way, COLUMNS)
		_dirty = true
	elif event.is_action_pressed("ui_down"):
		_cursor = COLUMNS
		_dirty = true
	elif event.is_action_pressed("ui_up"):
		_cursor = 0
		_dirty = true


func _draw() -> void:
	var card := _card()
	for column in COLUMNS:
		var whole := _column(column)
		var middle := whole.get_center().x
		if column > 0:
			draw_line(whole.position + Vector2(0, 90), Vector2(whole.position.x, whole.end.y - 20), Color(0.16, 0.16, 0.16), 3.0)
		if not columns[column].is_empty():
			Cards.text_at(self, Vector2(middle, whole.position.y + 40), str(total(columns[column])), 62, Color.WHITE)
		for i in columns[column].size():
			Cards.face(self, Rect2(_seen.get(columns[column][i], _slot(column, i)), card), columns[column][i])
		var busy := false
		for item in _leaving:
			busy = busy or absf(item.at.x + card.x / 2.0 - middle) < 2.0
		if current != NONE and not busy:
			_draw_offer(column, card)
		if _cursor == column:
			Cards.frame(self, Rect2(_slot(column, columns[column].size()), card), Ui.ACCENT)
	for item in _leaving:
		var t := clampf((item.age - REST) / (LEAVE - REST), 0.0, 1.0)
		var off := Vector2(0, t * t * (260.0 if item.bad else -320.0))
		var size: Vector2 = card * (1.0 - t)
		Cards.face(self, Rect2(item.at + off + (card - size) / 2.0, size), item.card, 0.55 if item.bad else 1.0)

	_draw_hand(card)
	_draw_chain()
	for note in _notes:
		var whole := _column(note.column)
		var at := Vector2(whole.get_center().x, whole.position.y + 40.0)
		var wide: float = ThemeDB.fallback_font.get_string_size(note.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 44).x + 36.0
		at.x = clampf(at.x, hud.area().position.x + wide / 2.0, hud.area().end.x - wide / 2.0)
		Cards.plate(self, Rect2(at - Vector2(wide / 2.0, 34), Vector2(wide, 68)), Ui.ACCENT if note.good else Color.BLACK, Color.BLACK if note.good else Color.WHITE, 5)
		Cards.text_at(self, at, note.text, 44, Color.BLACK if note.good else Color.WHITE)


## Shows on the next free place what the column would add up to.
func _draw_offer(column: int, card: Vector2) -> void:
	var at := _slot(column, columns[column].size())
	var what := result(column, current)
	# Only the part that sticks out below the last card is free.
	var step := _slot(0, 1).y - _slot(0, 0).y
	var top := 0.0 if columns[column].is_empty() else card.y - step + 8.0
	var box := Rect2(at + Vector2(6, top + 4.0), Vector2(card.x - 12, maxf(card.y - top - 8.0, 60.0)))
	if columns[column].is_empty():
		Cards.slot(self, box, 0.42)
		Cards.text_at(self, box.get_center(), str(total([current])), 44, Color(0.72, 0.72, 0.72))
	elif what == CLEAR or what == FIVE:
		Cards.plate(self, box, Ui.ACCENT, Color.BLACK, 0)
		Cards.text_at(self, box.get_center(), "21" if what == CLEAR else "5 cards", 50 if what == CLEAR else 34, Color.BLACK)
	elif what == OVER:
		Cards.text_at(self, box.get_center() + Vector2(18, 0), "Over", 34, Color(0.72, 0.72, 0.72))
		_cross(box.get_center() + Vector2(-46, 0), 11.0, Color(0.72, 0.72, 0.72), 6.0)
	else:
		Cards.slot(self, box, 0.42)
		Cards.text_at(self, box.get_center(), str(total(columns[column] + [current])), 44, Color(0.72, 0.72, 0.72))


func _draw_hand(card: Vector2) -> void:
	var now := _current_rect()
	var aside := _kept_rect()
	var pile := _stock_rect()
	Cards.slot(self, aside, 0.5)
	if kept == NONE:
		Cards.text_at(self, aside.get_center(), "Keep", 36, Color(0.72, 0.72, 0.72))
	if not stock.is_empty():
		Cards.back(self, pile)
		Cards.text_at(self, pile.get_center() + Vector2(0, card.y * 0.0), str(stock.size()), 44, Color.WHITE)
	else:
		Cards.slot(self, pile)
	if kept != NONE:
		Cards.face(self, Rect2(_seen.get(kept, aside.position), card), kept)
	if current != NONE:
		var rect := Rect2(_seen.get(current, now.position), card)
		Cards.frame(self, rect, Ui.ACCENT)
		Cards.face(self, rect, current)
	if _cursor == COLUMNS:
		Cards.frame(self, aside, Ui.ACCENT)


## Strikes on the right, the running chain on the left.
func _draw_chain() -> void:
	var y := _current_rect().position.y - 48.0
	var right := hud.area().end.x - 30.0
	for i in allowed():
		var at := Vector2(right - (allowed() - 1 - i) * 52.0, y)
		draw_arc(at, 19.0, 0.0, TAU, 32, Color.WHITE if i < strikes else Color(0.5, 0.5, 0.5), 4.0, true)
		if i < strikes:
			_cross(at, 10.0, Color.WHITE, 6.0)
	var left := hud.area().position.x + 6.0
	if chain > 0 and since < CHAIN_CARDS and not over:
		var text := "Next 21 pays x%d" % next_chain()
		draw_string(ThemeDB.fallback_font, Vector2(left, y + 11), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color.WHITE)
		var from := left + ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x + 26.0
		for i in CHAIN_CARDS - since:
			draw_rect(Rect2(from + i * 26.0, y - 13.0, 18.0, 26.0), Ui.ACCENT)


func _cross(at: Vector2, side: float, color: Color, width: float) -> void:
	draw_line(at - Vector2(side, side), at + Vector2(side, side), color, width, true)
	draw_line(at + Vector2(side, -side), at + Vector2(-side, side), color, width, true)
