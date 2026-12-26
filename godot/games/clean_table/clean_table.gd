extends Node2D
## Clean Table: play a card and take one of the same number, or several that add
## up to it. Every card taken is a point, and an empty table is three more.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Duel := preload("res://shared/duel.gd")
const Cards := preload("res://shared/cards.gd")
const Table := preload("res://shared/card_table.gd")

enum { PLAY, THINK, SHOW, REST, OVER }

const HELD := 3
const BONUS := 3
const HIGHEST := 10  # ace to ten, so forty cards
const HIGHEST_TWO := 7  # two people: fewer cards, so the phone changes hands less

var rng := RandomNumberGenerator.new()
var phase := PLAY
var turn := 0
var starter := 1
var deck: Array[int] = []
var hands: Array = [[], []]
var lying: Array[int] = []  # on the table
var chosen := -1
var marked: Array[int] = []  # on the table, to be taken
var last := -1  # who took last
var gone: Array[int] = []  # cards everybody has seen

var hud := Hud.new()
var duel := Duel.new()
var table := Table.new()
var _wait := 0.0
var _said := ""


func _ready() -> void:
	hud.setup(self, "clean_table", "CLEAN TABLE", "")
	duel.setup(self, hud, 1)
	duel.plain = true
	table.setup(self, hud)
	table.picked.connect(_on_pick)
	table.seen.connect(_on_seen)
	table.laid.connect(lay_out)
	restart()


func restart() -> void:
	table.clear()
	duel.begin("")
	table.alone = not duel.two
	table.view = 0 if table.alone else -1
	hud.show_hint("Take cards that add up to yours", 99.0)
	deck = Cards.deck(rng).filter(func(card: int) -> bool: return Cards.rank(card) < highest())
	hands = [[], []]
	lying = deck.slice(0, 4)
	deck = deck.slice(4)
	gone.clear()
	last = -1
	chosen = -1
	marked.clear()
	_said = ""
	starter = 1 - starter
	table.origin = hud.area().get_center() + Vector2(0, -900)
	_deal()
	_begin_turn(starter)


func highest() -> int:
	return HIGHEST_TWO if duel.two else HIGHEST


static func number(card: int) -> int:
	return Cards.rank(card) + 1


func _deal() -> void:
	for side in 2:
		hands[side] = deck.slice(0, HELD)
		deck = deck.slice(HELD)
		hands[side].sort_custom(func(a: int, b: int) -> bool: return Cards.rank(a) < Cards.rank(b))
	hud.play("whoosh")


func _begin_turn(side: int) -> void:
	turn = side
	chosen = -1
	marked.clear()
	if side == 1 and not duel.two:
		phase = THINK
		_wait = 0.55
		table.open = []
		lay_out()
		return
	phase = PLAY
	table.pass_to(side, _said if _said != "" else "Only you may look")


func _on_seen(_side: int) -> void:
	_show_score()
	if _said != "":
		hud.show_hint(_said, 6.0)
	_offer()


func _show_score() -> void:
	hud.score("%d - %d" % duel.points)
	hud.title.text = "Cards to come: %d" % deck.size() if not deck.is_empty() else "Last cards"


## Every way to take with a number: lists of cards on the table.
static func ways(cards_there: Array, want: int) -> Array:
	var found := []
	var many := cards_there.size()
	_add_up(cards_there, want, 0, [], found, many)
	return found


static func _add_up(there: Array, want: int, from: int, so_far: Array, found: Array, many: int) -> void:
	if want == 0:
		found.append(so_far.duplicate())
		return
	for i in range(from, many):
		var worth := number(there[i])
		if worth <= want:
			so_far.append(there[i])
			_add_up(there, want - worth, i + 1, so_far, found, many)
			so_far.pop_back()


func _on_pick(what: Variant) -> void:
	if phase != PLAY:
		return
	if what is String:
		play(chosen, marked.duplicate())
	elif what in hands[turn]:
		if what == chosen:
			if adds_up():
				play(chosen, marked.duplicate())
			return
		choose(what)
	elif chosen >= 0:
		if what in marked:
			marked.erase(what)
		else:
			marked.append(what)
			if sum() > number(chosen):
				# Began another way: keep only the new one.
				marked = [what]
		hud.play("tick", 1.1)
		_offer()


## Raises a card and marks the best take, which can still be changed.
func choose(card: int) -> void:
	chosen = card
	marked.clear()
	var best: Array = []
	for way: Array in ways(lying, number(card)):
		if way.size() > best.size():
			best = way
	marked.assign(best)
	hud.play("tap")
	_offer()


func sum() -> int:
	var all := 0
	for card in marked:
		all += number(card)
	return all


func adds_up() -> bool:
	return chosen >= 0 and (marked.is_empty() or sum() == number(chosen))


func _offer() -> void:
	table.allow(hands[turn])
	if chosen >= 0:
		table.open.append_array(lying)
		if adds_up():
			table.open.append("go")
	lay_out()


## Plays a card and takes those that add up to it; none lays it down.
func play(card: int, taken: Array) -> void:
	hands[turn].erase(card)
	gone.append(card)
	duel.hide_switch()
	var who: String = "Player %d" % (turn + 1) if duel.two else ["You", "They"][turn]
	if taken.is_empty():
		lying.append(card)
		_said = "%s laid down %s" % [who, _name(card)]
		hud.play("tap", 0.8)
	else:
		for one: int in taken:
			lying.erase(one)
			gone.append(one)
		var worth := taken.size() + 1
		_said = "%s took %d cards with %s" % [who, worth, _name(card)]
		last = turn
		if lying.is_empty() and not (deck.is_empty() and hands[0].is_empty() and hands[1].is_empty()):
			worth += BONUS
			_said = "Clean table! %s: +%d" % [who, worth]
			hud.play("great")
			hud.shake(6)
		else:
			hud.play("good" if turn == 0 or duel.two else "tap")
		duel.points[turn] += worth
		hud.buzz(15)
	chosen = card
	marked.assign(taken)
	phase = SHOW
	_wait = 0.9 if not taken.is_empty() else 0.45
	table.open = []
	hud.show_hint(_said, 6.0)
	_show_score()
	lay_out()


func _name(card: int) -> String:
	return "an ace" if number(card) == 1 else "an 8" if number(card) == 8 else "a %d" % number(card)


func advance(delta: float) -> void:
	if table.advance(delta) and phase != SHOW:
		return
	match phase:
		THINK:
			_wait -= delta
			if _wait <= 0.0:
				var plan := think(hands[1], lying, unseen(1), duel.skill())
				play(plan[0], plan[1])
		SHOW:
			_wait -= delta
			if _wait <= 0.0:
				if chosen not in lying:
					table.take(chosen)
				for card in marked:
					table.take(card)
				chosen = -1
				marked.clear()
				_go_on()
		REST:
			_wait -= delta
			if _wait <= 0.0:
				phase = OVER
				_finish()


func _go_on() -> void:
	if hands[0].is_empty() and hands[1].is_empty():
		if deck.is_empty():
			# What still lies there goes to whoever took last.
			if last >= 0 and not lying.is_empty():
				duel.points[last] += lying.size()
				_said = "The last %d go to %s" % [lying.size(), "player %d" % (last + 1) if duel.two else ["you", "them"][last]]
				hud.show_hint(_said, 6.0)
			_show_score()
			phase = REST
			_wait = 1.6
			lay_out()
			return
		_deal()
	_begin_turn(1 - turn)


func _finish() -> void:
	if duel.points[0] == duel.points[1]:
		hud.finish_match("A draw", "%d - %d" % duel.points)
	elif duel.two:
		hud.finish_match("Player %d wins" % (1 if duel.points[0] > duel.points[1] else 2), "%d - %d" % duel.points)
	else:
		duel.finish()


# --- The computer -----------------------------------------------------------

## The cards this side cannot know the place of: the deck and the other hand,
## in order of number, so that nothing can be read from it.
func unseen(side: int) -> Array[int]:
	var found: Array[int] = []
	for card in 52:
		if Cards.rank(card) < highest() and card not in gone and card not in lying and card not in hands[side]:
			found.append(card)
	return found


## Chooses from what it may know: its own hand, the table and which cards have
## not been seen yet. Never the other hand.
func think(hand: Array, there: Array, hidden: Array, skill: float) -> Array:
	var best := []
	var most := -INF
	for card: int in hand:
		var takes := ways(there, number(card))
		takes.append([])
		for taken: Array in takes:
			var after := there.filter(func(one: int) -> bool: return one not in taken)
			var worth := 0.0
			if taken.is_empty():
				after.append(card)
			else:
				worth = taken.size() + 1 + (BONUS if after.is_empty() else 0)
			# A good rival thinks of what it leaves; a poor one just sees less.
			worth -= _risk(after, hidden) * skill * 1.1
			worth += rng.randfn() * lerpf(2.6, 0.15, sqrt(skill))
			if worth > most:
				most = worth
				best = [card, taken]
	return best


## How much the other side can take from this table on average.
func _risk(there: Array, hidden: Array) -> float:
	if hidden.is_empty() or there.is_empty():
		return 0.0
	var whole := 0
	for card: int in there:
		whole += number(card)
	var sum_up := 0.0
	var left := 1.0  # chance that nothing better is held
	var gains := []
	for value in range(1, highest() + 1):
		var many := hidden.filter(func(card: int) -> bool: return number(card) == value).size()
		if many == 0:
			continue
		var most := 0
		for way: Array in ways(there, value):
			most = maxi(most, way.size() + 1 + (BONUS if way.size() == there.size() else 0))
		if most > 0:
			gains.append([most, 1.0 - pow(1.0 - float(many) / hidden.size(), HELD)])
	gains.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for gain: Array in gains:
		sum_up += left * gain[1] * gain[0]
		left *= 1.0 - gain[1]
	return sum_up


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))


func refresh() -> void:
	queue_redraw()


# --- Drawing ----------------------------------------------------------------

func _mat() -> Rect2:
	var room := hud.area()
	return Rect2(room.position + Vector2(0, 110), Vector2(room.size.x, room.size.y - 470))


## Puts every card in its place. A hand is face up for its owner only.
func lay_out() -> void:
	var room := hud.area()
	table.buttons.clear()
	table.marks.clear()
	var viewer := table.view
	var mine := viewer if viewer in [0, 1] else 0
	table.origin = Vector2(room.get_center().x, room.position.y - 200)
	var other := Table.places(Rect2(room.position, Vector2(room.size.x, 96)), hands[1 - mine].size(), 66.0)
	for i in other.size():
		table.lay(hands[1 - mine][i], other[i], false)
	var spots := Table.places(_mat().grow(-14), lying.size(), 132.0)
	for i in lying.size():
		table.lay(lying[i], spots[i], true)
	var low := Rect2(room.position.x, room.end.y - 222, room.size.x, 222)
	var held := Table.places(low, hands[mine].size(), 148.0, 20.0)
	for i in held.size():
		table.lay(hands[mine][i], held[i], viewer == mine)
	if phase == SHOW and chosen >= 0 and chosen not in lying:
		# The card that takes, and those it takes, come together.
		var together: Array = [chosen] + marked
		var row := Table.places(Rect2(_mat().position.x, _mat().get_center().y - 100, _mat().size.x, 200), together.size(), 124.0, 8.0)
		for i in together.size():
			table.lay(together[i], row[i], true)
			table.marks[together[i]] = "pick"
	elif phase == PLAY and chosen >= 0 and viewer == turn:
		table.marks[chosen] = "up"
		for card in marked:
			table.marks[card] = "pick"
		var text := "Lay it down" if marked.is_empty() else "Take %d + this one" % marked.size() if adds_up() else "%d of %d" % [sum(), number(chosen)]
		table.buttons["go"] = [text, Rect2(room.get_center().x - 200, room.end.y - 340, 400, 96)]
	refresh()


func _draw() -> void:
	var mat := _mat()
	Cards.plate(self, mat, Color(0.07, 0.07, 0.07), Color(0.3, 0.3, 0.3), 3)
	if lying.is_empty() and phase != SHOW:
		Cards.text_at(self, mat.get_center(), "Empty", 34, Color(1, 1, 1, 0.5))
