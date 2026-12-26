extends Node2D
## Under a Cup: everybody rolls dice that only they may see. In turn you say how
## many of one number lie under all the cups together, always more than was said
## before, or you do not believe it and all the cups go up. Whoever was wrong
## loses a die. As soon as somebody has none, the most dice win; with three people
## or more, as soon as somebody has one.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Save := preload("res://shared/save.gd")
const Marks := preload("res://shared/marks.gd")
const Shapes := preload("res://shared/shapes.gd")
const Cards := preload("res://shared/cards.gd")
const Chairs := preload("res://shared/chairs.gd")
const Table := preload("res://shared/bare_table.gd")
const Dice := preload("res://shared/dice.gd")

enum { LOBBY, SHAKE, THINK, PICK, SAID, REVEAL, VERDICT }

const FEWEST := 4  # players at the table
const ONE := ["one", "two", "three", "four", "five", "six"]
const MORE := ["ones", "twos", "threes", "fours", "fives", "sixes"]
const HURRY := 3.0
## How quickly each computer doubts while it is new: hardly ever, at once, just right.
const HABITS := [0.7, 0.35, 1.7, 0.7, 0.7, 0.7]

var rng := RandomNumberGenerator.new()
var phase := LOBBY
var seats := 4
var hands: Array = []
var turn := 0
var starter := 0
var many := 0  # the claim to beat; 0 is none yet
var face := 0
var claimer := -1
var said: Array = []  # what each seat last claimed: [many, face] or []
var pick_many := 1
var pick_face := 1
var caller := -1
var loser := -1
var counted := 0  # dice of the claimed number seen so far in the reveal
var deal := 0
var floor_dice := 0  # the match ends when somebody is down to this many

var hud := Hud.new()
var people := Chairs.new()
var table := Table.new()
var _ink := Node2D.new()
var _wait := 0.0
var _skill := 0.0
var _held := false
var _dirty := true


func _ready() -> void:
	hud.setup(self, "under_cup", "UNDER A CUP", "")
	people.most = 6
	people.table = FEWEST
	people.setup(hud, "Say how many of a number lie under\nall cups, always more than before.\nOr say No way! The wrong one loses a die.", 1)
	people.started.connect(_begin)
	table.setup(self, hud, people)
	table.quiet = ["-", "+"]
	table.picked.connect(_on_pick)
	table.seen.connect(_on_seen)
	table.laid.connect(lay_out)
	Cards.prepare(_ink)
	_ink.draw.connect(_draw_all)
	add_child(_ink)
	restart()


func restart() -> void:
	phase = LOBBY
	table.clear()
	table.visible = false
	hands = []
	people.lobby()
	_dirty = true


func _begin() -> void:
	seats = maxi(FEWEST, people.people)
	deal = 0
	hands = []
	# Handing the device round takes time, so three or more people play a shorter one.
	floor_dice = 0 if people.people < 3 else 1
	for seat in seats:
		var dice := []
		dice.resize(4 if people.people == 1 else 3)
		hands.append(dice)
	_skill = 1.0 - 0.75 * exp(-Save.best("under_cup") / 8.0) if people.people == 1 else 0.4
	table.alone = people.people == 1
	table.visible = true
	starter = rng.randi_range(0, seats - 1)
	_new_round()


func _new_round() -> void:
	deal += 1
	for dice: Array in hands:
		for i in dice.size():
			dice[i] = rng.randi_range(1, 6)
		dice.sort()
	many = 0
	face = 0
	claimer = -1
	caller = -1
	loser = -1
	counted = 0
	said = []
	said.resize(seats)
	said.fill([])
	turn = starter
	table.view = 0 if table.alone else -1
	table.open = []
	phase = SHAKE
	_wait = 0.8
	hud.title.text = "Round %d" % deal
	hud.score("%d dice in all" % total())
	hud.show_hint("It ends when somebody has %s" % ("no dice" if floor_dice == 0 else "one die"), 6.0)
	hud.play("whoosh", 0.8)
	lay_out()


func is_person(seat: int) -> bool:
	return seat < people.people


func _name(seat: int) -> String:
	return "You" if seat == 0 and people.people == 1 else "Player %d" % (seat + 1)


func total() -> int:
	return hands.reduce(func(sum: int, dice: Array) -> int: return sum + dice.size(), 0)


static func words(count: int, number: int) -> String:
	return "%d %s" % [count, ONE[number - 1] if count == 1 else MORE[number - 1]]


## How many of a number really lie there.
func truth(number: int) -> int:
	return hands.reduce(func(sum: int, dice: Array) -> int: return sum + dice.count(number), 0)


## The fewest that may be said of a number now: more dice, or as many of a higher number.
static func least(number: int, old_many: int, old_face: int) -> int:
	return maxi(1, old_many if number > old_face else old_many + 1)


func _next_turn(seat: int) -> void:
	turn = seat
	table.open = []
	if is_person(seat):
		var note := "Only you may look"
		if many > 0:
			note = "%s: %s" % [_name(claimer), words(many, face)]
		phase = PICK
		table.pass_to(seat, note)
	else:
		phase = THINK
		_wait = 0.9
		hud.score(_name(seat))
		lay_out()


func _on_seen(_seat: int) -> void:
	if phase != PICK:
		return
	hud.title.text = "Round %d" % deal
	hud.score("Your turn" if people.people == 1 else _name(turn))
	# Begins at the smallest claim, which says nothing about the dice.
	pick_face = 1
	for number in range(1, 7):
		if least(number, many, face) < least(pick_face, many, face):
			pick_face = number
	pick_many = least(pick_face, many, face)
	if many == 0:
		hud.show_hint("How many are under all the cups?", 99.0)
	else:
		hud.show_hint("Say more, or No way if you doubt it", 99.0)
	table.rest()
	_offer()


func _can_say() -> bool:
	return pick_many <= total()


func _offer() -> void:
	lay_out()
	var things := []
	if many > 0:
		things.append("no")
	if _can_say():
		things.push_front("say")
		if pick_many > least(pick_face, many, face):
			things.append("-")
		if pick_many < total():
			things.append("+")
	for number in range(1, 7):
		if least(number, many, face) <= total():
			things.append(".f%d" % number)
	table.allow(things)


func _on_pick(what: Variant) -> void:
	if phase != PICK:
		return
	match what:
		"no":
			doubt()
			return
		"say":
			claim(pick_many, pick_face)
			return
		"-":
			pick_many -= 1
		"+":
			pick_many += 1
		_:
			pick_face = int(what.right(1))
			pick_many = maxi(pick_many, least(pick_face, many, face))
	hud.play("tick", 0.9 + pick_many * 0.05)
	_offer()


func claim(count: int, number: int) -> void:
	if count < least(number, many, face) or count > total():
		return
	many = count
	face = number
	claimer = turn
	said[turn] = [count, number]
	hud.play("tap", 0.8 + count * 0.06)
	hud.buzz(10)
	hud.show_hint("%s: %s" % [_name(turn), words(count, number)], 9.0)
	phase = SAID
	_wait = 0.7
	table.open = []
	lay_out()


## "No way": every cup goes up.
func doubt() -> void:
	if many == 0:
		return
	caller = turn
	phase = REVEAL
	counted = 0
	_wait = 1.0
	table.open = []
	hud.play("great", 0.8)
	hud.buzz(30)
	hud.title.text = "%s: No way!" % _name(caller)
	hud.score(words(many, face) + "?")
	hud.show_hint("")
	table.everybody()


func _verdict() -> void:
	phase = VERDICT
	_wait = 3.4
	var right := truth(face) >= many
	loser = caller if right else claimer
	hands[loser].pop_back()
	hud.score("There %s %d" % ["is" if counted == 1 else "are", counted])
	var who := "You lose" if _name(loser) == "You" else "%s loses" % _name(loser)
	hud.show_hint("%s a die" % who, 9.0)
	hud.play("bad" if is_person(loser) and people.people == 1 else "good")
	hud.shake(6)
	lay_out()


func advance(delta: float) -> void:
	if phase == LOBBY:
		people.advance(delta)
		return
	if hud.is_open():
		return
	if table.advance(delta) or phase == PICK:
		return
	if _held:
		delta *= HURRY
	_wait -= delta
	if phase == SHAKE:
		_dirty = true
	if _wait > 0.0:
		return
	match phase:
		SHAKE:
			hud.play("hit", 0.9)
			_next_turn(starter)
		THINK:
			hud.title.text = "Round %d" % deal
			var plan := think(hands[turn], total(), many, face, _faces_said(turn), _skill, HABITS[turn])
			if plan.is_empty():
				doubt()
			else:
				claim(plan[0], plan[1])
		SAID:
			_next_turn((turn + 1) % seats)
		REVEAL:
			if counted < truth(face):
				counted += 1
				hud.play("tick", 0.9 + counted * 0.1)
				_wait = 0.42 if counted < truth(face) else 0.7
				lay_out()
			else:
				_verdict()
		VERDICT:
			if hands.any(func(dice: Array) -> bool: return dice.size() <= floor_dice):
				_finish()
			else:
				starter = loser
				_new_round()


func _finish() -> void:
	phase = LOBBY
	var sizes := hands.map(func(dice: Array) -> int: return dice.size())
	var best := []
	var parts := PackedStringArray()
	for seat in seats:
		if sizes[seat] == sizes.max():
			best.append(seat)
		parts.append("%s: %d" % [_name(seat), sizes[seat]])
	var won: bool = best.any(is_person)
	if people.people == 1 and won:
		Save.submit("under_cup", Save.best("under_cup") + 1)
	var names := best.map(_name)
	var line: String = names[0] if names.size() == 1 else "%s and %s" % [", ".join(names.slice(0, -1)), names[-1]]
	hud.finish_match("%s win%s" % [line, "" if best.size() > 1 or names[0] == "You" else "s"],
		"Dice left\n" + "    ".join(parts.slice(0, 3)) + "\n" + "    ".join(parts.slice(3)), people.people == 1 and not won)


# --- The computer -----------------------------------------------------------

## The numbers the others have claimed this round, which everybody heard.
func _faces_said(seat: int) -> Array:
	var found := []
	for other in seats:
		if other != seat and not said[other].is_empty():
			found.append(said[other][1])
	return found


## Chance that at least `want` of `unknown` dice show one number.
static func chance(want: int, unknown: int, each: float) -> float:
	if want <= 0:
		return 1.0
	var one := pow(1.0 - each, unknown)  # exactly none
	var below := 0.0
	for k in mini(want, unknown + 1):
		below += one
		one *= float(unknown - k) / (k + 1) * each / (1.0 - each)
	return clampf(1.0 - below, 0.0, 1.0)


## Returns [many, face] to claim, or [] to doubt. It is told its own dice, how
## many there are in all, and what was said aloud; nothing else.
func think(own: Array, all: int, old_many: int, old_face: int, heard: Array, skill: float, habit: float) -> Array:
	var unknown := all - own.size()
	var blur := lerpf(0.2, 0.03, skill)
	var odds := []
	for number in range(1, 7):
		# Somebody who says fives probably has one.
		odds.append(1.0 / 6.0 + (0.1 * skill if number in heard else 0.0))
	var best := []
	var most := -INF
	for number in range(1, 7):
		var from := least(number, old_many, old_face)
		var mine: int = own.count(number)
		if from > all:
			continue
		# An opening says about what is likely; later the smallest step will do.
		if old_many == 0:
			from = maxi(1, mine + int(unknown / 6.0) - rng.randi_range(0, 1))
		var sure := chance(from - mine, unknown, odds[number - 1]) + rng.randfn() * blur
		if old_many == 0:
			sure += mine * 0.25 * (0.0 if rng.randf() < 0.15 else 1.0)  # now and then a bluff
		if sure > most:
			most = sure
			best = [from, number]
	if old_many > 0:
		var true_one := chance(old_many - own.count(old_face), unknown, odds[old_face - 1]) + rng.randfn() * blur * 0.6
		var doubts := lerpf(habit, 0.7, skill)
		if best.is_empty() or true_one < (1.0 - clampf(most, 0.0, 1.0)) * doubts:
			return []
	return best


# --- Screen -----------------------------------------------------------------

func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	if _dirty:
		_dirty = false
		_ink.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_held = event.pressed
	elif event.is_action("ui_accept"):
		_held = event.is_pressed()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_held = false


## Whose dice are drawn right now. Everything that draws dice asks here.
func on_show() -> Array:
	if phase == LOBBY or table.cover.covering:
		return []
	if phase in [REVEAL, VERDICT]:
		return range(seats)
	return [table.view] if table.view >= 0 and table.view < seats else []


## Whose dice lie at the bottom: whoever holds the device.
func _owner() -> int:
	return table.view if table.view >= 0 and table.view < seats else 0 if people.people == 1 else -1


func lay_out() -> void:
	_dirty = true
	if phase == LOBBY:
		return
	var room := hud.area()
	table.buttons.clear()
	if phase == PICK and table.view == turn:
		var left := room.position.x
		var wide := room.size.x
		var y := room.end.y - 330.0
		var step := (wide + 10.0) / 6.0
		for number in range(1, 7):
			table.buttons[".f%d" % number] = ["", Rect2(left + (number - 1) * step, y, step - 10.0, 100)]
		var middle := room.get_center().x
		table.buttons["-"] = ["Fewer", Rect2(left, y + 114, 190, 100)]
		table.buttons["+"] = ["More", Rect2(room.end.x - 190, y + 114, 190, 100)]
		table.buttons["no"] = ["No way!", Rect2(left, y + 228, wide / 2.0 - 10, 102)]
		table.buttons["say"] = ["Say it", Rect2(middle + 10, y + 228, wide / 2.0 - 10, 102)]
	table.queue_redraw()


func _draw_all() -> void:
	if phase == LOBBY and not hud.is_open() or table.cover.covering:
		return
	var room := hud.area()
	var tall := minf(86.0, (room.size.y - 560.0) / seats)
	var shown := on_show()
	var left_to_count := counted
	for seat in seats:
		left_to_count = _draw_seat(seat, Rect2(room.position + Vector2(0, seat * tall), Vector2(room.size.x, tall - 6.0)), seat in shown and phase in [REVEAL, VERDICT], left_to_count)
	var y := room.position.y + seats * tall
	var low := room.end.y - 330.0
	var middle := room.get_center().x
	if phase in [REVEAL, VERDICT]:
		var spot := Vector2(middle, (y + room.end.y) / 2.0)
		Cards.text_at(_ink, spot - Vector2(0, 150), "%s said" % _name(claimer), 36, Color.WHITE)
		_claim(spot - Vector2(0, 60), many, face, 96.0)
		Cards.text_at(_ink, spot + Vector2(0, 70), "Counted: %d" % counted, 56, Color.WHITE)
		if phase == VERDICT:
			Cards.text_at(_ink, spot + Vector2(0, 150), "%s right" % (_name(claimer if loser == caller else caller) + (" were" if _name(claimer if loser == caller else caller) == "You" else " was")), 36, Color.WHITE)
		return
	# The claim to beat, then the dice of whoever holds the device.
	var mine := _owner()
	var share := (low - y) / 2.0
	var spot := Vector2(middle, y + share * 0.5)
	if many > 0:
		Cards.text_at(_ink, Vector2(room.position.x + 100, spot.y), "Last said", 32, Color(1, 1, 1, 0.85))
		_claim(spot + Vector2(30, 0), many, face, minf(84.0, share - 16.0))
	else:
		Cards.text_at(_ink, spot, "Shaking..." if phase == SHAKE else "Nothing said yet", 36, Color(1, 1, 1, 0.85))
	if mine >= 0 and mine in shown:
		var side := minf(88.0, share - 20.0)
		var at := Vector2(middle + 86, y + share * 1.5)
		Cards.text_at(_ink, Vector2(room.position.x + 100, at.y), "Your dice", 32, Color.WHITE)
		var dice: Array = hands[mine]
		for i in dice.size():
			var to := at + Vector2((i - (dice.size() - 1) / 2.0) * (side + 14.0), 0)
			if phase == SHAKE:
				Dice.thrown(_ink, to + Vector2(300, 60), to, side, dice[i], clampf((1.0 - _wait / 0.8) * 1.2, 0.0, 1.0), i)
			else:
				Dice.face(_ink, to, side, dice[i])
	if phase == PICK and table.view == turn:
		for number in range(1, 7):
			var box: Rect2 = table.buttons[".f%d" % number][1]
			var on := number == pick_face
			var can := least(number, many, face) <= total()
			if on:
				_ink.draw_rect(Rect2(box.get_center() - Vector2(47, 47), Vector2(94, 94)), Ui.ACCENT, false, 6.0)
			Dice.face(_ink, box.get_center(), 74.0 if on else 72.0, number, Color.WHITE if on else Color(0.55, 0.55, 0.55) if can else Color(0.25, 0.25, 0.25))
		if _can_say():
			_claim(Vector2(middle, low + 164), pick_many, pick_face, 84.0)


## "3 x" and the die.
func _claim(at: Vector2, count: int, number: int, side: float) -> void:
	Cards.text_at(_ink, at - Vector2(side * 0.62, 0), "%d x" % count, int(side * 0.72), Color.WHITE)
	Dice.face(_ink, at + Vector2(side * 0.72, 0), side * 0.86, number)


## One line for each player: mark, name, cup or dice, and what they said last.
func _draw_seat(seat: int, box: Rect2, up: bool, left_to_count: int) -> int:
	var on := (seat == turn if phase in [THINK, PICK, SAID, SHAKE] else seat == loser)
	var back := Color(0.17, 0.17, 0.17) if on else Color.BLACK
	if on:
		Cards.plate(_ink, box, back, Ui.ACCENT, 4)
	var y := box.get_center().y
	Marks.draw(_ink, seat, Vector2(box.position.x + 38, y), 19.0, Color.WHITE, back)
	_ink.draw_string(ThemeDB.fallback_font, Vector2(box.position.x + 72, y + 10), _name(seat), HORIZONTAL_ALIGNMENT_LEFT, 130, 29, Color.WHITE)
	var dice: Array = hands[seat]
	var side := minf(50.0, box.size.y - 16.0)
	var x := box.position.x + 236.0
	if up:
		for i in dice.size():
			var hit: bool = dice[i] == face
			var lit := hit and left_to_count > 0
			left_to_count -= int(lit)
			var at := Vector2(x + i * (side + 7.0), y)
			Dice.face(_ink, at, side, dice[i], Color.WHITE if lit else Color(0.42, 0.42, 0.42))
			if lit:
				_ink.draw_rect(Rect2(at.x - side * 0.4, y + side / 2.0 + 1.0, side * 0.8, 5.0), Ui.ACCENT)
	else:
		var sway := sin(_wait * 40.0) * 5.0 if phase == SHAKE else 0.0
		_cup(Vector2(x + sway, y), side)
		_ink.draw_string(ThemeDB.fallback_font, Vector2(x + 46, y + 10), "%d %s" % [dice.size(), "die" if dice.size() == 1 else "dice"], HORIZONTAL_ALIGNMENT_LEFT, 130, 29, Color(1, 1, 1, 0.85))
	if not said[seat].is_empty():
		var at := Vector2(box.end.x - 66.0, y)
		Cards.text_at(_ink, at - Vector2(38, 0), "%d x" % said[seat][0], 32, Color.WHITE)
		Dice.face(_ink, at + Vector2(28, 0), 42.0, said[seat][1])
	return left_to_count


func _cup(at: Vector2, tall: float) -> void:
	var h := tall / 2.0
	_ink.draw_colored_polygon(PackedVector2Array([at + Vector2(-h * 0.62, -h), at + Vector2(h * 0.62, -h), at + Vector2(h * 0.9, h), at + Vector2(-h * 0.9, h)]), Color.WHITE)
	_ink.draw_rect(Rect2(at.x - h * 0.8, at.y + h * 0.3, h * 1.6, h * 0.2), Color.BLACK)
