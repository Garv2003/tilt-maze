extends Node2D
## Nine Lids: roll, and shut lids that add up to the dice. When nothing fits,
## every lid you shut gives its number. All nine shut give some more. With 7, 8
## and 9 shut you may roll one die only. Three rounds, or five alone for your best.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Marks := preload("res://shared/marks.gd")
const Shapes := preload("res://shared/shapes.gd")
const Cards := preload("res://shared/cards.gd")
const Chairs := preload("res://shared/chairs.gd")
const Table := preload("res://shared/bare_table.gd")
const Dice := preload("res://shared/dice.gd")

enum { LOBBY, READY, ROLL, PICK, SHUT, STUCK }

const LIDS := 9
const ALL := 45
const BONUS := 15
const SPIN := 0.55
const FALL := 0.22  # seconds a lid takes to close

var rng := RandomNumberGenerator.new()
var phase := LOBBY
var turn := 0
var round_now := 1
var rounds := 3
var shut: Array[bool] = []
var picked: Array[int] = []  # numbers of lids
var dice: Array[int] = [6, 6]
var points: Array[int] = []  # of each person, over all rounds
var got := 0  # in the turn that just ended

var hud := Hud.new()
var people := Chairs.new()
var table := Table.new()
var _ink := Node2D.new()
var _wait := 0.0
var _falls: Array[float] = []  # 0 open to 1 shut
var _rolled := false  # this turn
var _dirty := true


func _ready() -> void:
	hud.setup(self, "nine_lids", "NINE LIDS", "")
	people.table = 0
	people.setup(hud, "Roll, then shut lids that add up to it.\nEach lid you shut gives its number.\nYour turn ends when nothing fits.", 1)
	people.started.connect(_begin)
	table.setup(self, hud, people)
	table.picked.connect(_on_pick)
	table.laid.connect(lay_out)
	Cards.prepare(_ink)
	_ink.draw.connect(_draw_all)
	add_child(_ink)
	shut.resize(LIDS)
	_falls.resize(LIDS)
	restart()


func restart() -> void:
	phase = LOBBY
	table.clear()
	table.visible = false
	people.lobby()
	_dirty = true


func _begin() -> void:
	points.resize(people.people)
	points.fill(0)
	rounds = 5 if people.people == 1 else 3
	round_now = 1
	table.view = 0
	table.visible = true
	_begin_turn(0)


func _begin_turn(who: int) -> void:
	turn = who
	shut.fill(false)
	picked.clear()
	_rolled = false
	got = 0
	hud.title.text = "Round %d of %d" % [round_now, rounds]
	hud.score("Your turn" if people.people == 1 else "Player %d" % (who + 1))
	hud.show_hint("Tap Roll", 99.0)
	table.rest()
	_offer_roll()


func _offer_roll() -> void:
	phase = READY
	lay_out()
	table.allow(["two", "one"] if may_roll_one() else ["two"])


## A single die is allowed once the three largest lids are shut.
func may_roll_one() -> bool:
	return shut[6] and shut[7] and shut[8]


func total() -> int:
	return dice[0] + dice[1]


func sum(list: Array) -> int:
	return list.reduce(func(a: int, b: int) -> int: return a + b, 0)


func open_lids() -> Array[int]:
	var found: Array[int] = []
	for i in LIDS:
		if not shut[i]:
			found.append(i + 1)
	return found


## Every way to make a total from different lids.
static func ways(lids: Array, want: int) -> Array:
	if want == 0:
		return [[]]
	var found := []
	for i in lids.size():
		if lids[i] <= want:
			for rest: Array in ways(lids.slice(i + 1), want - lids[i]):
				found.append([lids[i]] + rest)
	return found


func _on_pick(what: Variant) -> void:
	if phase == READY:
		roll(1 if what == "one" else 2)
	elif phase == PICK:
		if what == "go":
			close()
		else:
			tap_lid(int(what.right(1)))


## One die is dice[0] with nothing in dice[1].
func roll(many: int) -> void:
	dice[0] = rng.randi_range(1, 6)
	dice[1] = rng.randi_range(1, 6) if many == 2 else 0
	_rolled = true
	phase = ROLL
	_wait = SPIN
	picked.clear()
	table.open = []
	hud.play("whoosh", 1.1)
	hud.show_hint("")
	lay_out()


func _landed() -> void:
	hud.buzz(10)
	hud.play("tap", 0.75 + total() * 0.03)
	if ways(open_lids(), total()).is_empty():
		_end_turn(false)
		return
	phase = PICK
	hud.show_hint("Pick lids that add up to %d" % total(), 99.0)
	_offer_lids()


func _offer_lids() -> void:
	lay_out()
	var things := []
	for lid in open_lids():
		if lid in picked or fits(lid):
			things.append(".lid%d" % lid)
	if sum(picked) == total():
		things.append("go")
	table.allow(things)


## Can this lid still be added to the ones picked?
func fits(lid: int) -> bool:
	var rest := open_lids().filter(func(one: int) -> bool: return one != lid and one not in picked)
	var want := total() - sum(picked) - lid
	return want >= 0 and lid not in picked and not ways(rest, want).is_empty()


func tap_lid(lid: int) -> void:
	if lid in picked:
		picked.erase(lid)
		hud.play("tick", 0.9)
	elif fits(lid):
		picked.append(lid)
		hud.play("tick", 1.0 + picked.size() * 0.12)
	_offer_lids()


func close() -> void:
	if phase != PICK or sum(picked) != total():
		return
	for lid in picked:
		shut[lid - 1] = true
	hud.play("good", 0.8 + shut.count(true) * 0.07)
	hud.buzz(15)
	picked.clear()
	phase = SHUT
	_wait = 0.4
	table.open = []
	lay_out()


func _end_turn(all: bool) -> void:
	got = ALL - sum(open_lids()) + (BONUS if all else 0)
	points[turn] += got
	phase = STUCK
	_wait = 2.2
	table.open = []
	if all:
		hud.play("great", 1.3)
		hud.shake(8)
		hud.burst(hud.area().get_center(), Ui.ACCENT, 30)
		hud.show_hint("All nine! %d extra points" % BONUS, 5.0)
	else:
		hud.play("hit")
		hud.show_hint("Nothing adds up to %d" % total(), 5.0)
	lay_out()


func advance(delta: float) -> void:
	if phase == LOBBY:
		people.advance(delta)
		return
	if hud.is_open():
		return
	table.advance(delta)
	for i in LIDS:
		var want := float(shut[i])
		if _falls[i] != want:
			_falls[i] = move_toward(_falls[i], want, delta / FALL)
			_dirty = true
	if phase in [READY, PICK]:
		return
	_wait -= delta
	if phase == ROLL:
		_dirty = true
	if _wait > 0.0:
		return
	match phase:
		ROLL:
			_landed()
		SHUT:
			if false not in shut:
				_end_turn(true)
			elif may_roll_one():
				hud.show_hint("One die or two?", 99.0)
				_offer_roll()
			else:
				roll(2)
		STUCK:
			if turn + 1 < people.people:
				_begin_turn(turn + 1)
			elif round_now < rounds:
				round_now += 1
				_begin_turn(0)
			else:
				_finish()


func _finish() -> void:
	phase = LOBBY
	if people.people == 1:
		hud.finish(points[0])
		return
	var best := []
	var parts := PackedStringArray()
	for who in people.people:
		if points[who] == points.max():
			best.append("Player %d" % (who + 1))
		parts.append("%d: %d" % [who + 1, points[who]])
	hud.finish_match("%s win%s" % [" and ".join(best), "s" if best.size() == 1 else ""], "Points\n" + "    ".join(parts))


# --- Screen -----------------------------------------------------------------

func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	if _dirty:
		_dirty = false
		_ink.queue_redraw()


## Two rows, five lids and four.
func lid_box(lid: int) -> Rect2:
	var room := hud.area()
	var gap := 14.0
	var wide := minf((room.size.x - gap * 4.0) / 5.0, 150.0)
	var tall := minf(170.0, (room.size.y - 560.0) / 2.0)
	var row := 0 if lid <= 5 else 1
	var many := 5 if row == 0 else 4
	var left := room.get_center().x - (many * wide + (many - 1) * gap) / 2.0
	return Rect2(left + (lid - 1 - row * 5) * (wide + gap), room.position.y + _score_height() + row * (tall + gap), wide, tall)


func _score_height() -> float:
	return 78.0


func lay_out() -> void:
	_dirty = true
	if phase == LOBBY:
		return
	var room := hud.area()
	var low := Rect2(room.position.x, room.end.y - 124, room.size.x, 124)
	table.buttons.clear()
	if phase == READY and may_roll_one():
		var half := (low.size.x - 20.0) / 2.0
		table.buttons["one"] = ["Roll one die", Rect2(low.position, Vector2(half, 124))]
		table.buttons["two"] = ["Roll two dice", Rect2(low.position + Vector2(half + 20, 0), Vector2(half, 124))]
	elif phase in [READY, ROLL]:
		table.buttons["two"] = ["Roll", low]
	elif phase == PICK:
		var text := "%d of %d" % [sum(picked), total()]
		if sum(picked) == total():
			var sorted := picked.duplicate()
			sorted.sort()
			text = "Shut " + " + ".join(sorted.map(func(lid: int) -> String: return str(lid)))
		table.buttons["go"] = [text, low]
	for lid in open_lids():
		if phase == PICK:
			table.buttons[".lid%d" % lid] = ["", lid_box(lid)]
	table.queue_redraw()


func _draw_all() -> void:
	if phase == LOBBY and not hud.is_open():
		return
	_draw_points()
	for lid in range(1, LIDS + 1):
		_draw_lid(lid)
	var room := hud.area()
	var top := lid_box(9).end.y
	var free := Rect2(room.position.x, top, room.size.x, room.end.y - 140.0 - top)
	var side := minf(150.0, free.size.y - 110.0)
	var middle := free.get_center() - Vector2(0, 34)
	var known := phase in [PICK, SHUT, STUCK] or phase == READY and _rolled
	for i in 2:
		if dice[i] == 0:
			continue
		var at := middle + Vector2((i - 0.5) * side * 1.3 if dice[1] > 0 else 0.0, 0)
		if phase == ROLL:
			Dice.thrown(_ink, at + Vector2(-420 + i * 60, 160), at, side, dice[i], clampf((1.0 - _wait / SPIN) * (1.12 - i * 0.12), 0.0, 1.0), i)
		else:
			var tone := Color.WHITE if phase in [PICK, STUCK] else Color(0.45, 0.45, 0.45)
			Dice.face(_ink, at, side, dice[i], tone)
	var line := ""
	if phase == STUCK:
		line = "+%d points" % got
	elif known and phase == PICK:
		line = "%d + %d = %d" % [dice[0], dice[1], total()] if dice[1] > 0 else str(total())
	Cards.text_at(_ink, middle + Vector2(0, side / 2.0 + 50.0), line, 50, Color.WHITE)


func _draw_points() -> void:
	var room := hud.area()
	var many := people.people
	var wide := room.size.x / many
	for who in many:
		var box := Rect2(room.position + Vector2(who * wide + 4, 0), Vector2(wide - 8, 62))
		if many == 1:
			Cards.text_at(_ink, box.get_center(), "%d points" % points[0], 38, Color.WHITE)
			return
		var on := who == turn
		var back := Color(0.17, 0.17, 0.17) if on else Color.BLACK
		if on:
			Cards.plate(_ink, box, back, Ui.ACCENT, 4)
		Marks.draw(_ink, who, box.get_center() - Vector2(38, 0), 18.0, Color.WHITE, back)
		Cards.text_at(_ink, box.get_center() + Vector2(24, 0), str(points[who]), 38, Color.WHITE)


## An open lid stands up, white with its number. A shut one is a low dark plate.
func _draw_lid(lid: int) -> void:
	var box := lid_box(lid)
	var part := _falls[lid - 1]
	Cards.plate(_ink, box, Color(0.1, 0.1, 0.1), Ui.DIM, 3)
	if part > 0.0:
		Cards.text_at(_ink, box.get_center(), str(lid), 54, Color(0.5, 0.5, 0.5, part))
	if part >= 1.0:
		return
	var tall := box.size.y * (1.0 - part)
	var face := Rect2(box.position + Vector2(0, box.size.y - tall), Vector2(box.size.x, tall))
	var chosen := lid in picked
	var ok := phase != PICK or chosen or fits(lid)
	if chosen:
		face.position.y -= 12.0
	Cards.plate(_ink, face, Color.WHITE if ok else Color(0.42, 0.42, 0.42), Color.BLACK, 3)
	if chosen:
		Cards.outline(_ink, face, Ui.ACCENT)
		var spot := Vector2(face.get_center().x, face.end.y - 30)
		_ink.draw_polyline(PackedVector2Array([spot + Vector2(-16, 0), spot + Vector2(-4, 12), spot + Vector2(18, -14)]), Color.BLACK, 7.0, true)
	if part < 0.4:
		Cards.text_at(_ink, face.get_center() - Vector2(0, 14 if chosen else 0), str(lid), int(76 * (1.0 - part)), Color.BLACK)
