extends Node2D
## Dominoes: lay a tile that matches one end of the line, or draw one tile. The first
## empty hand ends a deal, and so does a line where nobody can go on. Every dot
## still held is a point, and the fewest points win.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Save := preload("res://shared/save.gd")
const Marks := preload("res://shared/marks.gd")
const Shapes := preload("res://shared/shapes.gd")
const Cards := preload("res://shared/cards.gd")
const People := preload("res://shared/people.gd")
const Tiles := preload("res://games/matching_ends/tiles.gd")

enum { LOBBY, PLAY, WHERE, THINK, SHOW, REST }

const SEATS := 4
const HELD := 5
const TOP := 118.0  # height of the others across the top
const LOW := 330.0  # height of the own hand
const HURRY := 3.0

var rng := RandomNumberGenerator.new()
var phase := LOBBY
var turn := 0
var deal := 0
var deals := 3
var turns := 0
var stock: Array[int] = []
var hands: Array = [[], [], [], []]
var points: Array[int] = [0, 0, 0, 0]
var first := 0  # the tile the line began with
var arms: Array = [[], []]  # tiles added to its left and right end: [tile, near, far]
var ends: Array[int] = [0, 0]  # the open numbers
var drawn := -1
var chosen := -1
var lacks: Array = [[], [], [], []]  # numbers a seat could not match, seen by all

var hud := Hud.new()
var people := People.new()
var table := Tiles.new()
var _ink := Node2D.new()
var _wait := 0.0
var _idle := 0
var _news: Array[String] = []
var _skill := 0.0
var _held := false
var _slots: Array[Rect2] = [Rect2(), Rect2()]  # where the next tile would lie


func _ready() -> void:
	hud.setup(self, "matching_ends", "DOMINOES", "")
	people.setup(hud, "Lay a tile that matches an end of the line.\nIf nothing matches, draw a tile.\nEach dot you still hold is a point: get few.", 1)
	people.started.connect(_begin)
	table.setup(self, hud, people)
	table.quiet = ["keep"]
	table.picked.connect(_on_pick)
	table.seen.connect(_on_seen)
	table.laid.connect(lay_out)
	Shapes.prepare(_ink)
	_ink.draw.connect(_draw_all)
	add_child(_ink)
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
	deals = [0, 3, 2, 1, 1][people.people]
	_skill = 1.0 - exp(-Save.best("matching_ends") / 8.0) if people.people == 1 else 0.4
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
	stock.assign(range(28))
	for i in range(27, 0, -1):
		var j := rng.randi_range(0, i)
		var kept := stock[i]
		stock[i] = stock[j]
		stock[j] = kept
	for seat in SEATS:
		hands[seat] = stock.slice(0, HELD)
		hands[seat].sort()
		stock = stock.slice(HELD)
	lacks = [[], [], [], []]
	first = stock.pop_back()
	arms = [[], []]
	ends.assign(Tiles.halves(first))
	hud.play("whoosh")
	_begin_turn((deal - 1 + (rng.randi_range(0, 3) if deals == 1 else 0)) % SEATS)


func is_person(seat: int) -> bool:
	return seat < people.people


func _name(seat: int) -> String:
	return "You" if seat == 0 and people.people == 1 else "Player %d" % (seat + 1)


func fits(tile: int) -> bool:
	return ends[0] in Tiles.halves(tile) or ends[1] in Tiles.halves(tile)


func _begin_turn(seat: int) -> void:
	turn = seat
	turns += 1
	drawn = -1
	chosen = -1
	table.open = []
	table.buttons.clear()
	if stock.is_empty() and not hands[seat].any(fits):
		# No need to hand the device over for this.
		_idle += 1
		_note_lack(seat)
		_done("cannot go")
		return
	if not is_person(seat):
		phase = THINK
		_wait = 0.6
		_title()
		lay_out()
		return
	phase = PLAY
	table.pass_to(seat, "\n".join(_news.slice(-3)) if not _news.is_empty() else "Only you may look")


func _title() -> void:
	hud.title.text = "Deal %d of %d" % [deal, deals] if deals > 1 else "One deal"
	hud.score("Your turn" if turn == 0 and people.people == 1 else _name(turn))


func _on_seen(_seat: int) -> void:
	_title()
	table.rest()
	_offer()


func _offer() -> void:
	var things: Array = []
	if phase == WHERE:
		things = [".end0", ".end1"]
		hud.show_hint("Tap the end where it goes", 99.0)
	elif drawn >= 0:
		things = [drawn, "keep"]
		hud.show_hint("It fits: lay it, or keep it", 99.0)
	elif hands[turn].any(fits):
		things.append_array(hands[turn].filter(fits))
		if not stock.is_empty():
			things.append("draw")
		hud.show_hint("Match a %d or a %d" % ends if ends[0] != ends[1] else "Match a %d" % ends[0], 99.0)
	else:
		things = ["draw"]
		hud.show_hint("No %d and no %d: draw a tile" % ends if ends[0] != ends[1] else "No %d: draw a tile" % ends[0], 99.0)
	if phase == WHERE:
		things.append_array(hands[turn].filter(func(tile: int) -> bool: return fits(tile) and (drawn < 0 or tile == drawn)))
	table.quiet.assign(["keep", "draw"] if hands[turn].any(fits) else ["keep"])
	lay_out()
	table.allow(things)


func _on_pick(what: Variant) -> void:
	if not phase in [PLAY, WHERE]:
		return
	if what is int:
		if phase == WHERE and what == chosen:
			chosen = -1
			phase = PLAY
			hud.play("tick", 0.9)
			_offer()
			return
		var places := ends_for(what)
		if places.size() == 1:
			play(what, places[0])
		else:
			chosen = what
			phase = WHERE
			hud.play("tick", 1.1)
			_offer()
	elif what == "draw":
		draw_tile()
	elif what == "keep":
		_done("drew a tile")
	elif chosen >= 0:
		play(chosen, int(what.right(1)))


## The ends where a tile can go: both only if that makes a difference.
func ends_for(tile: int) -> Array:
	var found := []
	for end in 2:
		if ends[end] in Tiles.halves(tile):
			found.append(end)
	if found.size() == 2 and ends[0] == ends[1]:
		found = [0 if arms[0].size() < arms[1].size() else 1]
	return found


func play(tile: int, end: int) -> void:
	var two := Tiles.halves(tile)
	if not ends[end] in two:
		return
	var far: int = two[1] if two[0] == ends[end] else two[0]
	hands[turn].erase(tile)
	arms[end].append([tile, ends[end], far])
	ends[end] = far
	_idle = 0
	chosen = -1
	hud.play("good" if is_person(turn) else "tap", 0.9 + (arms[0].size() + arms[1].size()) * 0.03)
	hud.buzz(12)
	_done("laid %s" % Tiles.name_of(tile))


## Draws one tile. If it fits it may be laid at once.
func draw_tile() -> void:
	if stock.is_empty():
		return
	_note_lack(turn)
	_idle = 0
	var tile: int = stock.pop_back()
	hands[turn].append(tile)
	hud.play("tick", 0.9)
	if fits(tile):
		drawn = tile
		if is_person(turn):
			table.rest()
			_offer()
	else:
		_done("drew a tile")


## Whoever draws probably has neither number; everybody sees that.
func _note_lack(seat: int) -> void:
	for number in ends:
		if not number in lacks[seat]:
			lacks[seat].append(number)


func _done(what: String) -> void:
	_news.append("%s %s" % [_name(turn), what])
	hud.show_hint(_news[-1], 4.0)
	phase = SHOW
	drawn = -1
	_wait = 1.0 if is_person(turn) and people.people > 1 else 0.45
	table.open = []
	table.buttons.clear()
	lay_out()


func advance(delta: float) -> void:
	if phase == LOBBY:
		people.advance(delta)
		return
	if hud.is_open() or table.advance(delta):
		return
	if _held and (phase == REST or not is_person(turn)):
		delta *= HURRY
	_wait -= delta
	if _wait > 0.0:
		return
	match phase:
		THINK:
			var plan := think(hands[turn], ends, lacks[(turn + 1) % SEATS], _skill)
			# A new computer now and then overlooks that something fits, and draws.
			var blind := not stock.is_empty() and rng.randf() < 0.1 * (1.0 - _skill) * (1.0 - _skill)
			if plan.is_empty() or blind:
				draw_tile()
				if drawn >= 0:
					play(drawn, think([drawn], ends, lacks[(turn + 1) % SEATS], 1.0)[1])
			else:
				play(plan[0], plan[1])
		SHOW:
			_go_on()
		REST:
			if deal >= deals:
				_finish()
			else:
				table.view = 0 if table.alone else -1
				_new_deal()


func _go_on() -> void:
	if hands[turn].is_empty() or _idle >= SEATS:
		_end_deal()
		return
	while _news.size() > SEATS - 1:
		_news.pop_front()
	_begin_turn((turn + 1) % SEATS)


static func weight(hand: Array) -> int:
	return hand.reduce(func(sum: int, tile: int) -> int: return sum + Tiles.dots(tile), 0)


func _end_deal() -> void:
	phase = REST
	_wait = 4.5
	for seat in SEATS:
		points[seat] += weight(hands[seat])
	var out: bool = hands[turn].is_empty()
	hud.score(("You are out" if _name(turn) == "You" else "%s is out" % _name(turn)) if out else "Nobody can go")
	hud.show_hint("Each dot left is a point", 6.0)
	hud.play("great" if out and is_person(turn) else "good")
	table.everybody()


func _finish() -> void:
	phase = LOBBY
	var best := []
	var parts := []
	for seat in SEATS:
		if points[seat] == points.min():
			best.append(seat)
		parts.append("%s: %d" % [_name(seat), points[seat]])
	var won: bool = best.any(is_person)
	if people.people == 1 and won:
		Save.submit("matching_ends", Save.best("matching_ends") + 1)
	hud.finish_match("%s win%s" % [" and ".join(best.map(_name)), "" if best.size() > 1 or _name(best[0]) == "You" else "s"],
		"Fewest points win\n%s    %s\n%s    %s" % parts, people.people == 1 and not won)


# --- The computer -----------------------------------------------------------

## Returns [tile, end], or [] if nothing fits. It knows its own hand, the two
## open numbers, and which numbers the next player drew at.
func think(hand: Array, open: Array, without: Array, skill: float) -> Array:
	var best := []
	var most := -INF
	for tile: int in hand:
		var two := Tiles.halves(tile)
		for end in 2:
			if not open[end] in two:
				continue
			var far: int = two[1] if two[0] == open[end] else two[0]
			var stays: int = open[1 - end]
			# Get rid of many dots, keep numbers one can go on with, and leave the
			# next player an end they could not match before.
			var worth := 0.0
			for other: int in hand:
				if other != tile:
					worth += 1.3 * float(far in Tiles.halves(other)) + 0.7 * float(stays in Tiles.halves(other))
			if far in without:
				worth += 2.0 if stays in without else 0.7
			if two[0] == two[1]:
				worth += 1.0  # doubles are harder to place later
			# A new computer keeps its heavy tiles too long.
			worth = worth * lerpf(0.25, 1.0, skill) + (two[0] + two[1]) * lerpf(-0.4, 0.45, skill) + rng.randfn() * lerpf(3.0, 0.2, skill)
			if worth > most:
				most = worth
				best = [tile, end]
	return best


# --- Screen -----------------------------------------------------------------

func _process(delta: float) -> void:
	advance(minf(delta, 0.033))


func refresh() -> void:
	_ink.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_held = event.pressed
	elif event.is_action("ui_accept"):
		_held = event.is_pressed()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_held = false


## Where every tile of the line lies, measured in short sides of a tile, for a
## room `wide` of them across: {tile: [middle, angle]}. The line runs on to the
## right and down, and the other way to the left and up, turning at the edges.
## "slots" are the places after both ends.
static func path(start: int, both: Array, wide: float, next_double := false) -> Dictionary:
	var found := {}
	var double: bool = Tiles.halves(start)[0] == Tiles.halves(start)[1]
	found[start] = [Vector2.ZERO, PI / 2.0 if double else 0.0]
	var slots := []
	for arm in 2:
		var way := -1.0 if arm == 0 else 1.0  # along the row
		var down := way
		var at := Vector2(way * (0.5 if double else 1.0), 0)  # the end of the line so far
		var corner := 0  # tiles laid downwards in this turn
		var list: Array = both[arm] + [null]
		for item: Variant in list:
			var is_double: bool = next_double if item == null else item[1] == item[2]
			var straight: bool = item != null and Tiles.halves(item[0])[0] == item[1]
			var middle := Vector2.ZERO
			var angle := 0.0
			var long := 1.0 if is_double else 2.0
			if corner == 0 and absf(at.x + way * long) <= wide / 2.0 - 1.0:
				middle = at + Vector2(way * long / 2.0, 0)
				angle = PI / 2.0 if is_double else (0.0 if straight == (way > 0.0) else PI)
				at.x += way * long
			else:
				# Two tiles down, then back the other way.
				middle = at + Vector2(way * 0.5, down * (0.5 + corner * 2.0))
				angle = PI / 2.0 if straight == (down > 0.0) else -PI / 2.0
				corner += 1
				if corner == 2:
					at.y += down * 3.0
					way = -way
					corner = 0
			if item == null:
				var size := Vector2(1, 2) if absf(cos(angle)) < 0.5 else Vector2(2, 1)
				slots.append(Rect2(middle - size / 2.0, size))
			else:
				found[item[0]] = [middle, angle]
	found["slots"] = slots
	return found


## The box round everything on such a path.
static func extent(places: Dictionary) -> Rect2:
	var box: Rect2 = places.slots[0].merge(places.slots[1])
	for tile: Variant in places:
		if tile is int:
			var size := Vector2(1, 2) if absf(cos(places[tile][1])) < 0.5 else Vector2(2, 1)
			box = box.merge(Rect2(places[tile][0] - size / 2.0, size))
	return box


func line_room() -> Rect2:
	var room := hud.area()
	return Rect2(room.position.x, room.position.y + TOP, room.size.x, room.size.y - TOP - LOW - 122.0)


func _owner() -> int:
	return table.view if table.view >= 0 and table.view < SEATS else 0


func lay_out() -> void:
	if phase == LOBBY:
		return
	var room := hud.area()
	table.marks.clear()
	table.buttons.clear()
	var mine := _owner()
	var space := line_room()
	table.origin = Vector2(room.position.x + 22, room.end.y - LOW - 58.0)
	# The line, as large as fits.
	var side := 56.0
	var places := {}
	var box := Rect2()
	while true:
		places = path(first, arms, space.size.x / side, chosen >= 0 and Tiles.halves(chosen)[0] == Tiles.halves(chosen)[1])
		box = extent(places)
		if box.size.y * side <= space.size.y or side <= 24.0:
			break
		side -= 2.0
	var zero := space.get_center() - Vector2(0, box.get_center().y * side)
	for tile: Variant in places:
		if tile is int:
			table.put(tile, zero + places[tile][0] * side, side, places[tile][1], true)
	for end in 2:
		var slot: Rect2 = places.slots[end]
		_slots[end] = Rect2(zero + slot.position * side, slot.size * side)
	# The others, across the top in the order of play.
	for i in range(1, SEATS):
		var seat := (mine + i) % SEATS
		var spot := _place_of(seat, mine)
		var hand: Array = hands[seat]
		var small := 25.0
		var step := minf(small + 3.0, (spot.size.x - 20.0 - small) / maxi(1, hand.size() - 1))
		for j in hand.size():
			table.put(hand[j], Vector2(spot.get_center().x + (j - (hand.size() - 1) / 2.0) * step, spot.end.y - 32), small, PI / 2.0, table.view == 9)
	# The own hand, in one row or two.
	var held: Array = hands[mine]
	var up := table.view == mine or table.view == 9
	var low := Rect2(room.position.x, room.end.y - LOW, room.size.x, LOW)
	var rows := 1 if held.size() <= 6 else 2 if held.size() <= 14 else 3
	var across := ceili(float(held.size()) / rows)
	var wide := minf(minf(104.0, (low.size.x + 12.0) / maxi(1, across) - 12.0), (LOW - 18.0 - rows * 8.0) / rows / 2.0)
	for i in held.size():
		var row := i / across
		var here := mini(across, held.size() - row * across)
		var at := Vector2(low.get_center().x + (i % across - (here - 1) / 2.0) * (wide + 12.0), low.get_center().y + 8.0 + (row - (rows - 1) / 2.0) * (wide * 2.0 + 8.0))
		table.put(held[i], at, wide, PI / 2.0, up)
		if phase in [PLAY, WHERE] and table.view == turn:
			if held[i] == chosen or held[i] == drawn:
				table.marks[held[i]] = "up"
			elif not fits(held[i]) or drawn >= 0:
				table.marks[held[i]] = "dim"
	if table.view == turn:
		var bar := Rect2(room.position.x + 180, low.position.y - 108, room.size.x - 180, 100)
		if phase == PLAY and drawn >= 0:
			table.buttons["keep"] = ["Keep it", bar]
		elif phase == PLAY and not stock.is_empty():
			table.buttons["draw"] = ["Draw a tile", bar]
		elif phase == WHERE:
			for end in 2:
				var touch := _slots[end].grow_individual(maxf(0.0, 48.0 - _slots[end].size.x / 2.0), maxf(0.0, 48.0 - _slots[end].size.y / 2.0), maxf(0.0, 48.0 - _slots[end].size.x / 2.0), maxf(0.0, 48.0 - _slots[end].size.y / 2.0))
				table.buttons[".end%d" % end] = ["", touch]
	refresh()


func _place_of(seat: int, mine: int) -> Rect2:
	var room := hud.area()
	var wide := (room.size.x - 16.0) / 3.0
	return Rect2(room.position + Vector2((posmod(seat - mine, SEATS) - 1) * (wide + 8.0), 0), Vector2(wide, TOP - 8.0))


## Marks, counts and the two places at the ends go over the tiles.
func _draw_all() -> void:
	if phase == LOBBY and not hud.is_open() or table.cover.covering:
		return
	var mine := _owner()
	var room := hud.area()
	var font := ThemeDB.fallback_font
	for i in range(1, SEATS):
		var seat := (mine + i) % SEATS
		var box := _place_of(seat, mine)
		if seat == turn and phase != REST:
			_ink.draw_rect(box, Ui.ACCENT, false, 4.0)
		Marks.draw(_ink, seat, box.position + Vector2(30, 28), 17.0)
		var text := "%d points" % points[seat] if phase == REST else "Player %d" % (seat + 1)
		_ink.draw_string(font, box.position + Vector2(58, 38), text, HORIZONTAL_ALIGNMENT_LEFT, 150, 28, Color.WHITE)
	var y := room.end.y - LOW - 58.0
	if phase == REST:
		Cards.text_at(_ink, Vector2(room.get_center().x, y), "%s: %d points" % [_name(mine), points[mine]], 36, Color.WHITE)
		return
	Tiles.draw_tile(_ink, 0, Vector2(room.position.x + 22, y), 34.0, PI / 2.0, false)
	_ink.draw_string(font, Vector2(room.position.x + 52, y + 11), "%d left" % stock.size(), HORIZONTAL_ALIGNMENT_LEFT, 130, 30, Color.WHITE)
	if phase in [PLAY, WHERE] and table.view == turn:
		# Where the line can go on.
		for end in 2:
			var here := _slots[end]
			_ink.draw_rect(here.grow(-3), Ui.ACCENT if phase == WHERE else Color(0.6, 0.6, 0.6), false, 6.0 if phase == WHERE else 3.0)
			if phase == WHERE:
				Cards.text_at(_ink, here.get_center(), str(ends[end]), 34, Color.WHITE)
