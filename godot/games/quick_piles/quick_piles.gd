extends Node2D
## Quick Piles: no turns. Both race to lay cards one higher or one lower on two
## shared piles. The first without cards wins the round, and gets three more
## cards in the next one.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Duel := preload("res://shared/duel.gd")
const Cards := preload("res://shared/cards.gd")
const Table := preload("res://shared/card_table.gd")

const HELD := 5
const EACH := 18  # cards at first
const EXTRA := 3  # for the winner of the last round
const ROUNDS := 2  # won
const STUCK := 0.9  # nobody can play: new cards
const SLOW := 7.0  # nobody has played for so long
const SORRY := 0.5  # after a card that does not fit
const REST := 1.8
const READY := 1.4

var rng := RandomNumberGenerator.new()
var over := false
var rest := 0.0
var ready_for := 0.0  # before a round begins
var hands: Array = [[], []]  # five places each, -1 is empty
var stock: Array = [[], []]
var piles: Array = [[], []]
var aside: Array = [[], []]  # new cards for when all are stuck
var extra: Array[int] = [0, 0]
var sorry := PackedFloat32Array([0, 0])

var hud := Hud.new()
var duel := Duel.new()
var table := Table.new()
var _stuck := 0.0
var _quiet := 0.0
var _think := 2.0
var _cursor: Array[int] = [-1, -1]
var _held: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _count := Node2D.new()


func _ready() -> void:
	hud.setup(self, "quick_piles", "QUICK PILES", "")
	duel.setup(self, hud, ROUNDS)
	table.setup(self, hud)
	table.keys = false
	table.view = 9  # nothing is secret here
	table.picked.connect(_on_pick)
	table.laid.connect(lay_out)
	_count.draw.connect(_draw_count)
	add_child(_count)
	restart()


func restart() -> void:
	over = false
	extra = [0, 0]
	duel.begin("One higher or one lower. No turns!")
	if duel.two:
		hud.show_hint("One higher or one lower. No turns!", 8.0)
	_new_round()


func _new_round() -> void:
	table.clear()
	table.view = 9
	table.origin = hud.area().get_center()
	var deck := Cards.deck(rng)
	for side in 2:
		var many := EACH + extra[side]
		stock[side] = deck.slice(0, many)
		deck = deck.slice(many)
		hands[side] = []
		for i in HELD:
			hands[side].append(stock[side].pop_back())
	piles = [[deck.pop_back()], [deck.pop_back()]]
	aside = [deck.slice(0, deck.size() / 2), deck.slice(deck.size() / 2)]
	rest = 0.0
	ready_for = READY
	_stuck = 0.0
	_quiet = 0.0
	sorry.fill(0.0)
	_cursor = [-1, -1]
	_think = _pause()
	hud.play("whoosh")
	lay_out()


func left(side: int) -> int:
	return stock[side].size() + hands[side].filter(func(card: int) -> bool: return card >= 0).size()


static func next_to(a: int, b: int) -> bool:
	var by := absi(Cards.rank(a) - Cards.rank(b))
	return by == 1 or by == 12


func fits(card: int, pile: int) -> bool:
	return card >= 0 and next_to(card, piles[pile][-1])


func can_play(side: int) -> bool:
	return hands[side].any(func(card: int) -> bool: return fits(card, 0) or fits(card, 1))


## Where a card fits; if on both, where more of the hand can follow.
func pile_for(side: int, card: int) -> int:
	if not fits(card, 0):
		return 1 if fits(card, 1) else -1
	if not fits(card, 1):
		return 0
	var after := [0, 0]
	for pile in 2:
		for other: int in hands[side]:
			if other >= 0 and other != card and (next_to(other, card) or next_to(other, piles[1 - pile][-1])):
				after[pile] += 1
	return 0 if after[0] >= after[1] else 1


func play(side: int, slot: int) -> bool:
	if over or rest > 0.0 or ready_for > 0.0 or sorry[side] > 0.0 or hands[side][slot] < 0:
		return false
	var card: int = hands[side][slot]
	var pile := pile_for(side, card)
	if pile < 0:
		sorry[side] = SORRY
		if side == 0 or duel.two:
			hud.play("bad", 1.5)
		lay_out()
		return false
	piles[pile].append(card)
	hands[side][slot] = stock[side].pop_back() if not stock[side].is_empty() else -1
	_quiet = 0.0
	_stuck = 0.0
	hud.play("tap", 1.0 if side == 0 else 0.7)
	if side == 0 or duel.two:
		hud.buzz(8)
	lay_out()
	if left(side) == 0:
		_end_round(side)
	return true


func _on_pick(what: Variant) -> void:
	for side in 2 if duel.two else 1:
		var slot: int = hands[side].find(what)
		if slot >= 0:
			play(side, slot)


func _end_round(side: int) -> void:
	rest = REST
	duel.point(side)
	extra[side] += EXTRA
	extra[1 - side] = maxi(0, extra[1 - side] - EXTRA)
	table.open = []
	hud.play("great" if side == 0 or duel.two else "bad")
	hud.shake(6)
	var who: String = ["Below", "Above"][side] if duel.two else ["You", "Rival"][side]
	hud.show_hint("%s: no cards left!" % who if duel.done() else "%s won: %d more cards next time" % [who, EXTRA], 4.0)


func advance(delta: float) -> void:
	table.advance(delta)
	if over:
		return
	if rest > 0.0:
		rest -= delta
		if rest <= 0.0:
			if duel.done():
				over = true
				duel.finish()
			else:
				_new_round()
		return
	if ready_for > 0.0:
		ready_for -= delta
		if ready_for <= 0.0:
			hud.play("open")
			lay_out()
		return
	for side in 2:
		if sorry[side] > 0.0:
			sorry[side] = maxf(0.0, sorry[side] - delta)
			if sorry[side] == 0.0:
				lay_out()
	if not duel.two:
		_rival(delta)
		if rest > 0.0:
			return
	_quiet += delta
	_stuck = 0.0 if can_play(0) or can_play(1) else _stuck + delta
	if _stuck >= STUCK or _quiet >= SLOW:
		_new_cards()


## Both turn a card over. When there are none left, the piles are used again.
func _new_cards() -> void:
	_stuck = 0.0
	_quiet = 0.0
	for side in 2:
		if aside[side].is_empty():
			var all: Array = []
			for pile in 2:
				all.append_array(piles[pile].slice(0, -1))
				piles[pile] = [piles[pile][-1]]
			for i in range(all.size() - 1, 0, -1):
				var j := rng.randi_range(0, i)
				var kept: int = all[i]
				all[i] = all[j]
				all[j] = kept
			for one: int in all:
				table.take(one)
			aside[side] = all
			if aside[1 - side].is_empty():
				aside[1 - side] = all.slice(0, all.size() / 2)
				aside[side] = all.slice(all.size() / 2)
	for side in 2:
		if not aside[side].is_empty():
			piles[side].append(aside[side].pop_back())
	hud.play("whoosh", 1.2)
	hud.show_hint("New cards", 1.5)
	_think = maxf(_think, _pause() * 0.7)
	lay_out()


func _pause() -> float:
	return lerpf(2.7, 0.95, duel.skill()) * rng.randf_range(0.65, 1.35)


## It sees what lies there like you do, and only its own five cards matter.
func _rival(delta: float) -> void:
	_think -= delta
	if _think > 0.0:
		return
	_think = _pause()
	var can := range(HELD).filter(func(slot: int) -> bool: return hands[1][slot] >= 0 and pile_for(1, hands[1][slot]) >= 0)
	if can.is_empty():
		_think *= 0.5
		return
	play(1, can[rng.randi_range(0, can.size() - 1)])


func _process(delta: float) -> void:
	for side in 2 if duel.two else 1:
		_keys(side)
	advance(minf(delta, 0.033))


## Left and right choose a card, up lays it.
func _keys(side: int) -> void:
	var now := duel.keys(side)
	var before := _held[side]
	_held[side] = now
	var way := 1 if side == 0 else -1
	if absf(now.x) > 0.5 and absf(before.x) <= 0.5:
		_cursor[side] = posmod(_cursor[side] + int(signf(now.x)) * way, HELD) if _cursor[side] >= 0 else 2
		lay_out()
	elif now.y < -0.5 and before.y >= -0.5 and _cursor[side] >= 0:
		play(side, _cursor[side])


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept") and _cursor[0] >= 0:
		play(0, _cursor[0])


func refresh() -> void:
	queue_redraw()
	_count.queue_redraw()


# --- Drawing ----------------------------------------------------------------

func _row(side: int) -> float:
	var room := hud.area()
	return room.end.y - 178.0 if side == 0 else room.position.y + 14.0


func lay_out() -> void:
	var room := hud.area()
	table.marks.clear()
	for side in 2:
		var turned: bool = side == 1 and duel.two
		var spots := Table.places(Rect2(room.position.x, _row(side), room.size.x, 176), HELD, 122.0, 13.0)
		table.origin = Vector2(room.get_center().x, _row(side) + (240 if side == 0 else -60))
		for slot in HELD:
			var card: int = hands[side][slot]
			if card < 0:
				continue
			table.lay(card, spots[slot], true, 0.0, turned)
			if sorry[side] > 0.0:
				table.marks[card] = "dim"
			elif slot == _cursor[side]:
				table.marks[card] = "pick"
	table.origin = room.get_center()
	for pile in 2:
		var place := Rect2(room.get_center() + Vector2(-166 + pile * 176, -111), Vector2(156, 222))
		for i in range(maxi(0, piles[pile].size() - 2), piles[pile].size()):
			table.lay(piles[pile][i], place, ready_for <= 0.0)
		if piles[pile].size() > 2:
			table.take(piles[pile][-3])
	var things := []
	if rest <= 0.0 and ready_for <= 0.0:
		for side in 2 if duel.two else 1:
			for card: int in hands[side]:
				if card >= 0:
					things.append(card)
	table.allow(things)
	refresh()


## How many each still has, next to the piles on their side.
func _draw_count() -> void:
	var room := hud.area()
	for side in 2:
		var turned: bool = side == 1 and duel.two
		var at := Vector2(room.get_center().x, _row(0) - 66.0) if side == 0 else Vector2(room.get_center().x, _row(1) + 238.0)
		_count.draw_set_transform(at, PI if turned else 0.0)
		var many := left(side)
		var text := "%d card%s left" % [many, "" if many == 1 else "s"]
		var tone := Ui.ACCENT if side == 0 else Color.WHITE
		_count.draw_string(ThemeDB.fallback_font, Vector2(-200, 12), text, HORIZONTAL_ALIGNMENT_CENTER, 400, 36, tone)
	_count.draw_set_transform(Vector2.ZERO)


func _draw() -> void:
	var room := hud.area()
	for side in 2:
		for spot in Table.places(Rect2(room.position.x, _row(side), room.size.x, 176), HELD, 122.0, 13.0):
			Cards.slot(self, spot, 0.2)
