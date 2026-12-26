extends "res://shared/board_duel.gd"
## Borrowed Moves: five cards lie open and show every move there is. A card you
## use goes to the waiting place, so the rival gets it next.

const Rules := preload("res://games/borrowed_moves/rules.gd")
const SLIDE := 0.3
const CARD := 32  # spots: 32 and 33 cards of side 0, 34 and 35 of side 1, 36 waiting
const WIDE := 656.0
const TALL := 760.0
const FIELD := Rect2(0, 140, 480, 480)

var _legal := PackedInt32Array()
var _give := false  # no card fits, so one is handed over
var _card := -1  # 0 or 1, the card asked for
var _held := -1
var _asking := -1  # both cards lead there: which one?
var _age := -1.0
var _from := -1
var _to := -1
var _side := 0
var _swapped := -1  # card spot that changed with the waiting one
var _words := []  # names on the cards, written last
var _hit := -1  # square where a man was taken


func _init() -> void:
	rules = Rules.new()
	rules.rng = rng


func _ready() -> void:
	open_duel("borrowed_moves", "Borrowed Moves", "Cards show the moves. Pick a man")


func proportions() -> Vector2:
	return Vector2(WIDE, TALL)


func turned() -> void:
	_held = -1
	_card = -1
	_asking = -1
	_legal.clear()
	_give = false
	if turn() >= 0:
		_legal = rules.moves(pos)
		_give = _legal[0] & 31 == Rules.HAND
		if _give and is_human(turn()):
			hud.message.text = "No move: give a card"


func played(before: PackedInt64Array, move: int, side: int) -> void:
	_age = 0.0
	_side = side
	_swapped = CARD + side * 2 + (move >> 10)
	_from = move >> 5 & 31
	_to = move & 31
	_hit = -1
	if _from == Rules.HAND:
		_from = -1
		hud.play("whoosh")
	else:
		hud.play("tap", 1.0 if side == 0 else 0.8)
		if before[1 - side] >> _to & 1:
			_hit = _to
			hud.play("good" if side == 0 or duo else "hit")
			hud.burst(_square(_to).get_center(), Color.WHITE if side == 0 else Ui.ACCENT, 14)
	if past.size() == 1:
		hud.show_hint("The card you use goes to the rival", 9999.0)
	elif past.size() == 5:
		hud.show_hint("Take the leader, or reach the gate", 9999.0)
	elif past.size() == 11 or over:
		hud.show_hint("", 0.1)
	if over and rules.result(pos) < 2:
		hud.play("great" if side == 0 or duo else "bad")
		hud.burst(_square(_to).get_center(), Ui.ACCENT if side == 0 else Color.WHITE, 24)
	elif not over and is_human(1 - side) and Rules.can_win(pos, side):
		say("Your leader is in danger!" if Rules.reach(pos, side) >> pos[3 - side] & 1 else "Guard the gate!", 2.2)


func busy() -> bool:
	return _age >= 0.0


func animate(delta: float) -> void:
	_age += delta
	if _age >= SLIDE:
		settle()


func settle() -> void:
	_age = -1.0
	_from = -1
	_swapped = -1
	_hit = -1
	dirty = true


func _scale() -> float:
	return board.size.x / WIDE


func _place(rect: Rect2) -> Rect2:
	return Rect2(board.position + rect.position * _scale(), rect.size * _scale())


func _square(square: int) -> Rect2:
	var cell := FIELD.size.x / 5.0
	return _place(Rect2(FIELD.position + Vector2(square % 5, square / 5) * cell, Vector2(cell, cell)))


func _card_rect(at: int) -> Rect2:
	match at:
		36: return _place(Rect2(496, 262, 160, 236))
		34, 35: return _place(Rect2((at - 34) * 246, 0, 234, 126))
	return _place(Rect2((at - 32) * 246, 634, 234, 126))


## The spot of the four cards in hand is also where they lie in the position.
func _card_of(at: int) -> int:
	return pos[at - CARD + 4]


func spot_at(at: Vector2) -> int:
	if _place(FIELD).has_point(at):
		var cell := Vector2i((at - _place(FIELD).position) / _place(FIELD).size * 5.0).clampi(0, 4)
		return cell.y * 5 + cell.x
	for i in range(CARD, 37):
		if _card_rect(i).grow(6.0).has_point(at):
			return i
	return -1


func first_spot() -> int:
	return pos[2 + maxi(turn(), 0)] if not _give else CARD + turn() * 2


func arrow(from: int, way: Vector2i) -> int:
	if from >= CARD:
		if from == 36:
			return 14 if way.x < 0 else from
		var other := clampi((from - CARD) % 2 + way.x, 0, 1) + (from - CARD) / 2 * 2 + CARD
		if way.y < 0 and from < 34:
			return 21 + (from - CARD) * 2
		if way.y > 0 and from >= 34:
			return 1 + (from - 34) * 2
		return other
	var to := Vector2i(from % 5, from / 5) + way
	if to.y > 4:
		return CARD + int(to.x > 2)
	if to.y < 0:
		return 34 + int(to.x > 2)
	to.x = clampi(to.x, 0, 4)
	return to.y * 5 + to.x


## The moves of the man in hand, or of one square, with the card asked for.
func _options(from: int, to := -1) -> PackedInt32Array:
	var found := PackedInt32Array()
	for move in _legal:
		if move >> 5 & 31 == from and (to < 0 or move & 31 == to) and (_card < 0 or move >> 10 == _card):
			found.append(move)
	return found


func pressed(at: int) -> void:
	if at < 25 and not _give and pos[turn()] >> at & 1 and at != _held:
		_held = at
		_asking = -1
		dirty = true
		hud.play("tick")
		if _options(at).is_empty():
			say("This one cannot move")


func choose(at: int) -> void:
	dirty = true
	if at >= CARD:
		_choose_card(at)
		return
	if _held < 0 or at == _held:
		return
	var options := _options(_held, at)
	if options.size() == 1:
		commit(options[0])
	elif options.size() == 2:
		_asking = at
		hud.play("tick")
		say("Tap the card to use", 9999.0)
	else:
		_asking = -1
		hud.play("tick", 0.6)
		if not pos[turn()] >> at & 1:
			say("No card goes there" if _card < 0 else "This card does not go there")


func _choose_card(at: int) -> void:
	var slot := at - CARD - turn() * 2
	if at == 36 or slot < 0 or slot > 1:
		hud.play("tick", 0.6)
		say("The next card you get" if at == 36 else "The rival's cards")
		return
	if _give:
		commit(slot << 10 | Rules.HAND << 5 | Rules.HAND)
		return
	if _asking >= 0:
		commit(slot << 10 | _held << 5 | _asking)
		return
	_card = -1 if _card == slot else slot
	hud.play("tick")


func score_line() -> String:
	if rules.result(pos) == 2:
		return "Nobody took a man for long"
	var winner: int = rules.result(pos)
	return "Through the far gate" if last & 31 == Rules.GATES[winner] and last >> 5 & 31 == past[-1][0][2 + winner] else "The leader was taken"


func draw_board() -> void:
	if board.size.x <= 0.0:
		return
	_words.clear()
	var unit := _scale()
	var cell := _square(0).size.x
	var side := turn()
	var mine := can_act()
	for square in 25:
		Shapes.tile(self, _square(square).get_center(), cell * 0.92, 0.12, Color(0.2, 0.2, 0.2))
	# A gate is a frame in the colour of the leader that wants to walk in.
	for who in 2:
		var ink := Ui.ACCENT if who == 0 else Color.WHITE
		var rect := _square(Rules.GATES[who]).grow(-cell * 0.08)
		rounded(rect, Color(0.08, 0.08, 0.08), 12.0, ink, 5)
	if last >= 0 and last & 31 != Rules.HAND:
		Shapes.disc(self, _square(last >> 5 & 31).get_center(), cell * 0.07, Color(0.55, 0.55, 0.55))
	var part := smoothstep(0.0, 1.0, clampf(_age / SLIDE, 0.0, 1.0)) if _age >= 0.0 else 1.0
	for who in 2:
		for square in 25:
			if pos[who] >> square & 1 == 0:
				continue
			var at := _square(square).get_center()
			if square == _to and who == _side and _from >= 0:
				at = _square(_from).get_center().lerp(at, part)
			if square == _held and mine:
				Shapes.tile(self, at, cell * 0.92, 0.12, Color(0.42, 0.42, 0.42))
			_man(who, at, cell * 0.36, square == pos[2 + who])
	if _held >= 0 and mine:
		for move in _options(_held):
			var to := move & 31
			var at := _square(to).get_center()
			var ink := Ui.ACCENT if side == 0 else Color.WHITE
			if pos[1 - side] >> to & 1:
				Shapes.ring(self, at, cell * 0.45, 0.15, ink)
			else:
				Shapes.disc(self, at, cell * (0.18 if to == spot or to == _asking else 0.1), ink)
	for at in range(CARD, 36):
		if at != _swapped:
			_draw_card(at, _card_rect(at), _card_of(at))
	if _swapped >= 0 and part < 1.0:
		# The used card goes to the middle and the waiting one takes its place.
		var here := _card_rect(_swapped)
		var there := _card_rect(36)
		_draw_card(_swapped, Rect2(there.position.lerp(here.position, part), here.size), _card_of(_swapped))
		_draw_card(36, Rect2(here.position.lerp(there.position, part), there.size), pos[8])
	else:
		if _swapped >= 0:
			_draw_card(_swapped, _card_rect(_swapped), _card_of(_swapped))
		_draw_card(36, _card_rect(36), pos[8])
	for word: Array in _words:
		write(word[0], word[1], word[2])
	write("Next", _card_rect(36).position + Vector2(80, -22) * unit, int(28 * unit), Color(0.68, 0.68, 0.68))
	if keys and spot >= 0:
		draw_cursor(_square(spot).grow(-4.0) if spot < 25 else _card_rect(spot).grow(4.0))


## A card with its little board: the man in the middle and where it may go,
## seen from the side that holds it.
func _draw_card(at: int, rect: Rect2, card: int) -> void:
	var unit := _scale()
	var owner := (at - CARD) / 2 if at < 36 else maxi(turn(), 0)
	var ours := at < 36 and owner == turn()
	var ink := Ui.ACCENT if owner == 0 else Color.WHITE
	var slot := at - CARD - owner * 2
	var picked := ours and can_act() and (_card == slot or _give or _asking >= 0)
	var edge := ink if ours else Ui.DIM
	rounded(rect, Color(0.24, 0.24, 0.24) if picked else Color(0.08, 0.08, 0.08), 16.0 * unit, edge, 7 if picked else 3)
	var step := 21.0 * unit
	var middle := rect.position + Vector2(66, 63) * unit
	if at == 36:
		step = 27.0 * unit
		middle = rect.position + Vector2(80, 82) * unit
	draw_rect(Rect2(middle, Vector2.ZERO).grow(step * 2.45), Color(0.27, 0.27, 0.27))
	for i in range(-2, 2):
		var by := (i + 0.5) * step - step * 0.07
		draw_rect(Rect2(middle + Vector2(by, -step * 2.5), Vector2(step * 0.14, step * 5.0)), Color(0.08, 0.08, 0.08))
		draw_rect(Rect2(middle + Vector2(-step * 2.5, by), Vector2(step * 5.0, step * 0.14)), Color(0.08, 0.08, 0.08))
	for way: Array in Rules.CARDS[card][1]:
		var to := Vector2(way[0], -way[1]) * (1.0 if owner == 0 else -1.0)
		draw_rect(Rect2(middle + to * step, Vector2.ZERO).grow(step * 0.43), ink if at < 36 else Color(0.8, 0.8, 0.8))
	Shapes.disc(self, middle, step * 0.36, Color.WHITE)
	var words: PackedStringArray = Rules.CARDS[card][0].split(" ")
	var size := int(28 * unit)
	var name_at := rect.position + (Vector2(176, 63) if at < 36 else Vector2(80, 190)) * unit
	for i in words.size():
		_words.append([words[i], name_at + Vector2(0, (i - (words.size() - 1) / 2.0) * 30.0 * unit), size])


## The leader wears a diamond.
func _man(side: int, at: Vector2, radius: float, leader: bool) -> void:
	var size := radius * (1.12 if leader else 0.86)
	draw_piece(side, at, size)
	if leader:
		var tip := size * (0.5 if side == 0 else 0.42)
		draw_colored_polygon(PackedVector2Array([at + Vector2(0, -tip), at + Vector2(tip, 0), at + Vector2(0, tip), at + Vector2(-tip, 0)]), Color.BLACK if side == 0 else Color.WHITE)
