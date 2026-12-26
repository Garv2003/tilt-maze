extends Node2D
## Change the Suit: lay a card of the same suit or the same number, or draw one.
## An eight fits on everything and names the next suit. The first empty hand ends
## a deal, and the others count what they still hold. three deals; few is good.
##
## Four sit at the table; computers fill the empty chairs.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Cards := preload("res://shared/cards.gd")
const Marks := preload("res://shared/marks.gd")
const Shapes := preload("res://shared/shapes.gd")
const Save := preload("res://shared/save.gd")
const Table := preload("res://shared/card_table.gd")
const People := preload("res://shared/people.gd")

enum { LOBBY, PLAY, SUIT, THINK, SHOW, REST }

const SEATS := 4
const HELD := 5
const EIGHT := 7  # its rank
const HEAVY := 5  # points for an eight that is left
const LONGEST := 160  # turns; then the deal ends by itself

var rng := RandomNumberGenerator.new()
var phase := LOBBY
var turn := 0
var deal := 0
var deals := 3  # two when three or four people share the phone: handing it on takes time
var turns := 0
var deck: Array[int] = []
var pile: Array[int] = []
var suit := 0  # to be followed; an eight may have changed it
var hands: Array = [[], [], [], []]
var points: Array[int] = [0, 0, 0, 0]
var drawn := -1  # the card drawn this turn, which may still be played
var chosen := -1

var hud := Hud.new()
var people := People.new()
var table := Table.new()
var _wait := 0.0
var _idle := 0  # turns in a row in which nobody could do anything
var _news: Array[String] = []  # what the computers and others did
var _skill := 0.0
var _faces := Node2D.new()


func _ready() -> void:
	hud.setup(self, "change_suit", "CHANGE SUIT", "")
	people.setup(hud, "Same suit or same number.\nAn 8 fits always and changes the suit.\nEach card you still hold is a point.", 1)
	people.started.connect(_begin)
	table.setup(self, hud, people)
	table.picked.connect(_on_pick)
	table.seen.connect(_on_seen)
	table.laid.connect(lay_out)
	Marks.Shapes.prepare(_faces)
	_faces.draw.connect(_draw_faces)
	add_child(_faces)
	restart()


func restart() -> void:
	phase = LOBBY
	table.clear()
	table.visible = false
	hands = [[], [], [], []]
	people.lobby()
	refresh()


func _begin() -> void:
	points = [0, 0, 0, 0]
	deal = 0
	deals = 3 if people.people < 3 else 2
	_skill = 1.0 - exp(-Save.best("change_suit") / 8.0) if people.people == 1 else 0.4
	table.alone = people.people == 1
	table.view = 0 if table.alone else -1
	table.visible = true
	_new_deal()


func _new_deal() -> void:
	deal += 1
	turns = 0
	_idle = 0
	_news.clear()
	table.clear()
	deck = Cards.deck(rng)
	for seat in SEATS:
		hands[seat] = deck.slice(0, HELD)
		deck = deck.slice(HELD)
		_sort(seat)
	# Never an eight to begin with.
	while Cards.rank(deck[-1]) == EIGHT:
		deck.push_front(deck.pop_back())
	pile = [deck.pop_back()]
	suit = Cards.suit(pile[0])
	hud.play("whoosh")
	_begin_turn((deal - 1) % SEATS)


func _sort(seat: int) -> void:
	hands[seat].sort()


func is_person(seat: int) -> bool:
	return seat < people.people


func _name(seat: int) -> String:
	if people.people == 1:
		return "You" if seat == 0 else "Player %d" % (seat + 1)
	return "Player %d" % (seat + 1)


func _begin_turn(seat: int) -> void:
	turn = seat
	turns += 1
	drawn = -1
	chosen = -1
	table.open = []
	table.buttons.clear()
	if not is_person(seat):
		phase = THINK
		_wait = 0.6
		lay_out()
		return
	phase = PLAY
	table.pass_to(seat, "\n".join(_news.slice(-3)) if not _news.is_empty() else "Only you may look")


func _on_seen(_seat: int) -> void:
	_title()
	hud.show_hint("Same suit or number, or draw a card" if _can_play() else "Nothing fits: draw a card", 99.0)
	_offer()


func _title() -> void:
	hud.title.text = "Deal %d of %d" % [deal, deals]
	hud.score(_name(turn) if people.people > 1 or turn > 0 else "Your turn")


func fits(card: int) -> bool:
	return Cards.rank(card) == EIGHT or Cards.suit(card) == suit or Cards.rank(card) == Cards.rank(pile[-1])


func _can_play() -> bool:
	return hands[turn].any(fits)


func _offer() -> void:
	var things: Array = []
	if phase == SUIT:
		things = ["suit0", "suit1", "suit2", "suit3"]
	elif drawn >= 0:
		things = [drawn, "keep"]
	else:
		things.append_array(hands[turn].filter(fits))
		things.append("draw")
	lay_out()
	table.allow(things)


func _on_pick(what: Variant) -> void:
	if what is int:
		if phase == PLAY and fits(what):
			if Cards.rank(what) == EIGHT and hands[turn].size() > 1:
				chosen = what
				phase = SUIT
				hud.play("tap")
				hud.show_hint("Which suit comes next?", 99.0)
				_offer()
			else:
				play(what, Cards.suit(what))
	elif what.begins_with("suit"):
		play(chosen, int(what.right(1)))
	elif what == "draw":
		draw_card()
	elif what == "keep":
		_done("drew a card")


func play(card: int, next_suit: int) -> void:
	hands[turn].erase(card)
	pile.append(card)
	suit = next_suit
	_idle = 0
	chosen = -1
	var what := "laid %s" % _call(card)
	if Cards.rank(card) == EIGHT:
		what = "laid an 8: now %s" % SUITS[suit]
		hud.play("great", 1.2)
	else:
		hud.play("tap", 0.9 + hands[turn].size() * 0.04)
	hud.buzz(10)
	_done(what)


const SUITS := ["spades", "hearts", "clubs", "diamonds"]
const NAMES := ["an ace", "a 2", "a 3", "a 4", "a 5", "a 6", "a 7", "an 8", "a 9", "a 10", "a jack", "a queen", "a king"]


func _call(card: int) -> String:
	return "%s of %s" % [NAMES[Cards.rank(card)], SUITS[Cards.suit(card)]]


## Takes a card. If it fits it may be played at once.
func draw_card() -> void:
	if deck.is_empty():
		_turn_pile()
	if deck.is_empty():
		_idle += 1
		_done("could do nothing")
		return
	_idle = 0
	var card: int = deck.pop_back()
	hands[turn].append(card)
	_sort(turn)
	hud.play("tick", 0.9)
	if fits(card):
		drawn = card
		if is_person(turn):
			hud.show_hint("It fits: lay it, or keep it", 99.0)
			_offer()
	else:
		if is_person(turn):
			hud.show_hint("It does not fit", 3.0)
		_done("drew a card")


## The pile without its top card is shuffled and becomes the deck.
func _turn_pile() -> void:
	var top: int = pile.pop_back()
	deck = pile
	pile = [top]
	for card in deck:
		table.take(card)
	for i in range(deck.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var kept := deck[i]
		deck[i] = deck[j]
		deck[j] = kept


func _done(what: String) -> void:
	var news := "%s %s" % [_name(turn), what]
	_news.append(news)
	if not is_person(turn):
		hud.show_hint(news, 4.0)
	phase = SHOW
	drawn = -1
	_wait = 1.0 if is_person(turn) and people.people > 1 else 0.35
	table.open = []
	table.buttons.clear()
	lay_out()


func advance(delta: float) -> void:
	if phase == LOBBY:
		people.advance(delta)
		return
	if table.advance(delta):
		return
	match phase:
		THINK:
			_wait -= delta
			if _wait <= 0.0:
				_title()
				var plan := think(hands[turn], suit, Cards.rank(pile[-1]), _others(turn), _skill)
				if plan[0] < 0:
					draw_card()
					if drawn >= 0:
						var own: Array = hands[turn].filter(func(card: int) -> bool: return card != drawn)
						play(drawn, best_suit(own))
				else:
					play(plan[0], plan[1])
		SHOW:
			_wait -= delta
			if _wait <= 0.0:
				_go_on()
		REST:
			_wait -= delta
			if _wait <= 0.0:
				if deal >= deals:
					_finish()
				else:
					table.view = 0 if table.alone else -1
					_new_deal()


func _others(seat: int) -> Array:
	var sizes := []
	for i in range(1, SEATS):
		sizes.append(hands[(seat + i) % SEATS].size())
	return sizes


func _go_on() -> void:
	if hands[turn].is_empty() or turns >= LONGEST or _idle >= SEATS:
		_end_deal()
		return
	if is_person(turn):
		# From here on the news is for the next person.
		while _news.size() > SEATS - 1:
			_news.pop_front()
	_begin_turn((turn + 1) % SEATS)


static func weight(hand: Array) -> int:
	var sum := 0
	for card: int in hand:
		sum += HEAVY if Cards.rank(card) == EIGHT else 1
	return sum


func _end_deal() -> void:
	phase = REST
	_wait = 4.0
	for seat in SEATS:
		points[seat] += weight(hands[seat])
	hud.score("%s out" % (_name(turn) + (" are" if _name(turn) == "You" else " is")) if hands[turn].is_empty() else "Nobody is out")
	hud.show_hint("Each card left is 1, each eight %d" % HEAVY, 5.0)
	hud.play("great" if is_person(turn) else "good")
	table.everybody()


func _finish() -> void:
	phase = LOBBY
	var least: int = points.min()
	var best := []
	for seat in SEATS:
		if points[seat] == least:
			best.append(seat)
	var won: bool = best.any(is_person)
	var line := "%s win%s" % [" and ".join(best.map(_name)), "" if best.size() > 1 or _name(best[0]) == "You" else "s"]
	if people.people == 1 and won:
		Save.submit("change_suit", Save.best("change_suit") + 1)
	elif people.people > 1:
		people.played()
	var parts := PackedStringArray()
	for seat in SEATS:
		parts.append("%s: %d" % [_name(seat), points[seat]])
	hud.finish_match(line, "%s    %s\n%s    %s" % Array(parts), people.people == 1 and not won)


# --- The computer -----------------------------------------------------------

## Knows its own hand, what lies on top and how many cards the others hold.
## Returns [card or -1 to draw, suit].
func think(hand: Array, follow: int, top: int, others: Array, skill: float) -> Array:
	var best := -1
	var most := -INF
	var hurry: bool = others.min() <= 2
	# A beginner overlooks a card now and then.
	if rng.randf() < 0.18 * (1.0 - skill) * (1.0 - skill):
		return [-1, follow]
	for card: int in hand:
		var eight := Cards.rank(card) == EIGHT
		if not eight and Cards.suit(card) != follow and Cards.rank(card) != top:
			continue
		var worth := 0.0
		if eight:
			# Kept for later, but not until it is too late.
			worth = 2.5 if hurry else -3.0
		else:
			for other: int in hand:
				# Go on with what there is more of.
				if other != card and Cards.rank(other) != EIGHT and Cards.suit(other) == Cards.suit(card):
					worth += 1.0
		worth += rng.randfn() * lerpf(3.5, 0.2, skill)
		if worth > most:
			most = worth
			best = card
	if best < 0:
		return [-1, follow]
	var rest := hand.filter(func(card: int) -> bool: return card != best)
	return [best, best_suit(rest) if Cards.rank(best) == EIGHT else Cards.suit(best)]


static func best_suit(hand: Array) -> int:
	var many := [0, 0, 0, 0]
	for card: int in hand:
		if Cards.rank(card) != EIGHT:
			many[Cards.suit(card)] += 1
	return many.find(many.max())


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))


func refresh() -> void:
	queue_redraw()
	_faces.queue_redraw()


# --- Drawing ----------------------------------------------------------------

## The three others across the top, in the order of play.
func _place_of(seat: int, mine: int) -> Rect2:
	var room := hud.area()
	var wide := (room.size.x - 24.0) / 3.0
	return Rect2(room.position + Vector2((posmod(seat - mine, SEATS) - 1) * (wide + 12.0), 0), Vector2(wide, 190))


func _owner() -> int:
	return table.view if table.view >= 0 and table.view < SEATS else 0 if people.people == 1 or table.view < 0 else turn if is_person(turn) else 0


func lay_out() -> void:
	if phase == LOBBY:
		return
	var room := hud.area()
	var mine := _owner()
	table.marks.clear()
	table.buttons.clear()
	var middle := Vector2(room.get_center().x, room.position.y + 330)
	table.origin = middle + Vector2(-100, 0)
	for card in table.cards.keys():
		if card in deck or card in pile and card != pile[-1] and (pile.size() < 2 or card != pile[-2]):
			table.take(card)
	for i in range(maxi(0, pile.size() - 2), pile.size()):
		table.lay(pile[i], Rect2(middle + Vector2(30, -106), Vector2(150, 213)), true)
	for i in range(1, SEATS):
		var seat := (mine + i) % SEATS
		var box := _place_of(seat, mine)
		var hand: Array = hands[seat]
		var shown := table.view == 9
		var wide := 58.0
		var step := minf(wide * 0.62, (box.size.x - 16.0 - wide) / maxi(1, hand.size() - 1))
		var left := box.get_center().x - (step * (hand.size() - 1) + wide) / 2.0
		for j in hand.size():
			table.lay(hand[j], Rect2(left + j * step, box.end.y - 92, wide, wide * Cards.TALL), shown)
	var low := Rect2(room.position.x, room.position.y + 500, room.size.x, room.size.y - 500)
	if phase == SUIT:
		low.position.y += 130.0
		low.size.y -= 130.0
	var held: Array = hands[mine]
	var spots := Table.places(low, held.size(), 150.0, 12.0)
	var up := table.view == mine or table.view == 9
	for i in held.size():
		table.lay(held[i], spots[i], up)
		if phase in [PLAY, SUIT] and table.view == turn:
			if held[i] == chosen or held[i] == drawn:
				table.marks[held[i]] = "up"
			elif not fits(held[i]) or phase == SUIT or drawn >= 0:
				table.marks[held[i]] = "dim"
	if phase == PLAY and table.view == turn:
		if drawn >= 0:
			table.buttons["keep"] = ["Keep", Rect2(middle.x - 250, middle.y - 48, 200, 96)]
		else:
			table.buttons["draw"] = ["Draw", Rect2(middle.x - 250, middle.y - 48, 200, 96)]
	elif phase == SUIT:
		for i in 4:
			table.buttons["suit%d" % i] = ["", Rect2(room.get_center().x - 316 + i * 160, room.position.y + 480, 152, 120)]
	refresh()


func _draw() -> void:
	if phase == LOBBY or table.cover.covering:
		return
	var room := hud.area()
	var middle := Vector2(room.get_center().x, room.position.y + 330)
	if not table.buttons.has("draw") and not table.buttons.has("keep") and not deck.is_empty():
		Cards.back(self, Rect2(middle + Vector2(-210, -85), Vector2(120, 170)))


## Marks and numbers go over the cards.
func _draw_faces() -> void:
	if phase == LOBBY or table.cover.covering:
		return
	var mine := _owner()
	for i in range(1, SEATS):
		var seat := (mine + i) % SEATS
		var box := _place_of(seat, mine)
		var tone := Ui.ACCENT if seat == turn and phase != REST else Color.WHITE
		Marks.draw(_faces, seat, box.position + Vector2(38, 50), 22.0, tone)
		var text := "%d points" % points[seat] if phase == REST else "%d card%s" % [hands[seat].size(), "" if hands[seat].size() == 1 else "s"]
		_faces.draw_string(ThemeDB.fallback_font, box.position + Vector2(70, 40), "Player %d" % (seat + 1), HORIZONTAL_ALIGNMENT_LEFT, 150, 28, tone)
		_faces.draw_string(ThemeDB.fallback_font, box.position + Vector2(70, 72), text, HORIZONTAL_ALIGNMENT_LEFT, 150, 28, Color(1, 1, 1, 0.8))
	# The suit to follow, large next to the pile when an eight has changed it.
	var room := hud.area()
	var middle := Vector2(room.get_center().x, room.position.y + 330)
	if not pile.is_empty() and Cards.rank(pile[-1]) == EIGHT:
		Cards.text_at(_faces, middle + Vector2(260, -72), "Now", 28, Color.WHITE)
		Cards.pip(_faces, middle + Vector2(260, 0), 96, suit, Ui.ACCENT)
	if phase == SUIT:
		for i in 4:
			Cards.pip(_faces, table.buttons["suit%d" % i][1].get_center(), 78, i, Color.BLACK)
	if phase == REST:
		Cards.text_at(_faces, Vector2(room.get_center().x, room.position.y + 470), "%s: %d points" % [_name(mine), points[mine]], 32, Color.WHITE)
