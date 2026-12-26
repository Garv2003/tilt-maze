extends Node2D
## Through the Gap: a wall with one gap splits the table. Both sides fling discs
## at the same time, and the first whose half is empty takes the round.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Duel := preload("res://shared/duel.gd")
const Shapes := preload("res://shared/shapes.gd")
const Discs := preload("res://shared/discs.gd")

const SIZE := Vector2(10, 14.6)
const MIDDLE := 7.3
const THICK := 0.16  # half the wall
const DISC := 0.56
const EACH := 5
const ROUNDS := 3  # won, of five
const FAST := 23.0
const PULL := 190.0  # finger travel for full power
const LEAST := 0.1
const GRAB := 1.5  # how near a finger has to be to a disc
const GAP := 0.95  # half of it, at first
const WIDEST := 1.9
const PATIENCE := 10.0  # seconds before the gap begins to grow
const LONGEST := 40.0  # after this, fewer discs wins
const REST := 1.3
const FIELD := Vector2(660, 960)

var rng := RandomNumberGenerator.new()
var over := false
var rest := 0.0
var clock := 0.0
var discs := Discs.new()
## finger (or -1 - side for keys) -> {side, disc, from, pull}
var holds := {}

var hud := Hud.new()
var duel := Duel.new()
var _table := Node2D.new()
var _spare := 0.0
var _winner := -1
var _think := 1.0
var _mood := 1.0  # the rival is slower in some rounds than in others
var _plan: Array = []  # what the rival is about to fling: [disc, shot]
var _picked: Array[int] = [-1, -1]  # by keys
var _turned: Array[float] = [0.0, 0.0]
var _pressed: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _seen := 0.0


func _ready() -> void:
	hud.setup(self, "through_gap", "THROUGH THE GAP", "")
	duel.setup(self, hud, ROUNDS)
	Shapes.prepare(self)
	Shapes.prepare(_table)
	_table.show_behind_parent = true
	_table.draw.connect(_draw_table)
	add_child(_table)
	get_viewport().size_changed.connect(_table.queue_redraw)
	restart()


func restart() -> void:
	over = false
	duel.begin("PULL A DISC BACK AND LET GO")
	_new_round()


func _new_round() -> void:
	discs = Discs.new()
	discs.size = SIZE
	discs.drag = 8.5
	discs.cushion = 0.8
	discs.mouth = 0.0
	for side in 2:
		for i in EACH:
			var x := 5.0 + (i - 2) * 1.75
			var y := 1.5 + absf(i - 2) * 0.35
			discs.add(Vector2(x, SIZE.y - y if side == 0 else y), DISC)
	holds.clear()
	rest = 0.0
	clock = 0.0
	_spare = 0.0
	_winner = -1
	_think = 1.4
	_mood = rng.randf_range(0.65, 1.5)
	_plan = []
	_picked = [-1, -1]
	_seen = 0.0
	_table.queue_redraw()


## Half the width of the gap. It grows, so no round lasts for ever.
func gap() -> float:
	return lerpf(GAP, WIDEST, clampf((clock - PATIENCE) / 18.0, 0.0, 1.0))


func side_of(disc: int) -> int:
	return 0 if discs.at[disc].y > MIDDLE else 1


func count(side: int) -> int:
	var many := 0
	for i in discs.at.size():
		many += int(side_of(i) == side)
	return many


## A held disc stands still under the finger.
func grab(side: int, disc: int, key: int, from := Vector2.ZERO) -> void:
	if over or rest > 0.0 or side_of(disc) != side:
		return
	for hold: Dictionary in holds.values():
		if hold.disc == disc:
			return
	discs.velocity[disc] = Vector2.ZERO
	holds[key] = {"side": side, "disc": disc, "from": from, "pull": Vector2.ZERO}
	hud.play("tick", 1.2)


## `shot` points where it goes, 0 to 1 long.
func fling(disc: int, shot: Vector2) -> void:
	if over or rest > 0.0 or shot.length() < LEAST:
		return
	discs.velocity[disc] = shot.limit_length(1.0) * FAST
	hud.play("hit", 1.2 + shot.length() * 0.4)
	hud.buzz(8)


func let_go(key: int) -> void:
	if holds.has(key):
		var hold: Dictionary = holds[key]
		holds.erase(key)
		if side_of(hold.disc) == hold.side:
			fling(hold.disc, hold.pull)


func advance(delta: float) -> void:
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
	clock += delta
	if absf(gap() - _seen) > 0.02:
		if _seen > 0.0 and _seen < GAP + 0.01:
			hud.show_hint("THE GAP IS GROWING", 2.5)
		_seen = gap()
		_table.queue_redraw()
	if not duel.two:
		_rival(delta)
	_spare += delta
	while _spare >= Discs.DT * 0.999:
		_spare -= Discs.DT
		var before := PackedByteArray()
		for i in discs.at.size():
			before.append(side_of(i))
		if not discs.step():
			break
		for i in discs.at.size():
			if discs.velocity[i] != Vector2.ZERO or absf(discs.at[i].y - MIDDLE) < 1.0:
				_wall(i)
			if side_of(i) != before[i]:
				hud.play("good", 1.0 + (5 - count(before[i])) * 0.08)
				hud.burst(to_screen(Vector2(discs.at[i].x, MIDDLE)), Ui.ACCENT if before[i] == 0 else Color.WHITE, 8)
	if discs.knock > 1.0:
		hud.play("tap", 0.9 + discs.knock / FAST)
	if discs.thud > 2.0:
		hud.play("tick", 0.6 + discs.thud / FAST * 0.4)
	discs.knock = 0.0
	discs.thud = 0.0
	# A disc pushed away from its finger is lost.
	for key: int in holds.keys():
		if side_of(holds[key].disc) != holds[key].side:
			holds.erase(key)
		else:
			discs.velocity[holds[key].disc] = Vector2.ZERO
	var mine := count(0)
	if mine == 0 or mine == EACH * 2 or clock > LONGEST and mine != EACH:
		_end_round(0 if mine < EACH else 1)


func _wall(i: int) -> void:
	var at := discs.at[i]
	if absf(at.y - MIDDLE) >= THICK + DISC or absf(at.x - 5.0) < gap() - DISC:
		return
	# The nearest point of the half of the wall on this side.
	var near := Vector2(minf(at.x, 5.0 - gap()) if at.x < 5.0 else maxf(at.x, 5.0 + gap()),
		clampf(at.y, MIDDLE - THICK, MIDDLE + THICK))
	var by := at - near
	var far := by.length()
	if far >= DISC:
		return
	var normal := by / far if far > 0.001 else Vector2(0, 1.0 if discs.velocity[i].y < 0.0 else -1.0)
	discs.at[i] = near + normal * DISC
	var closing := discs.velocity[i].dot(normal)
	if closing < 0.0:
		discs.thud = maxf(discs.thud, -closing)
		discs.velocity[i] -= normal * closing * (1.0 + discs.cushion)


func _end_round(side: int) -> void:
	_winner = side
	rest = REST
	holds.clear()
	duel.point(side)
	hud.play("great" if side == 0 or duel.two else "bad")
	hud.shake(7)
	hud.buzz(40)
	hud.show_hint("EMPTY HALF" if count(side) == 0 else "FEWER DISCS LEFT", 1.5)


## Shots through the gap from where a disc lies: straight, or off a side.
func shot_for(disc: int) -> Vector2:
	var at := discs.at[disc]
	var goal := Vector2(5.0, MIDDLE)
	var way := goal - at
	if absf(way.y) < absf(way.x) * 0.55:
		# Too flat to fit through: only move it to a better place.
		return Vector2(signf(way.x) * 0.22, 0.38 * (1.0 if at.y > MIDDLE else -1.0))
	return way.normalized() * 0.8


## Is another disc in the way, or in the gap already?
func blocked(disc: int) -> bool:
	return not discs.is_clear(discs.at[disc], Vector2(5.0, MIDDLE), DISC * 0.8, disc, disc)


## One disc after another, with a breath between them. Good rivals are quicker,
## truer, and do not throw at a closed gap.
func _rival(delta: float) -> void:
	var skill := duel.skill()
	_think -= delta
	if _think > 0.0:
		return
	if not _plan.is_empty():
		var hold: Dictionary = holds.get(-9, {})
		holds.erase(-9)
		if not hold.is_empty() and side_of(_plan[0]) == 1:
			fling(_plan[0], _plan[1])
		_plan = []
		_think = lerpf(1.1, 0.66, skill) * _mood * rng.randf_range(0.7, 1.3)
		return
	var mine: Array = range(discs.at.size()).filter(func(i: int) -> bool:
		return side_of(i) == 1 and discs.velocity[i].length() < 3.0)
	if mine.is_empty():
		return
	var pick: int = mine[rng.randi_range(0, mine.size() - 1)]
	if rng.randf() < 0.15 + skill:
		var free := mine.filter(func(i: int) -> bool: return not blocked(i))
		if not free.is_empty():
			pick = free[rng.randi_range(0, free.size() - 1)]
	var shot := shot_for(pick).rotated(rng.randfn() * lerpf(0.17, 0.05, skill)) * rng.randf_range(0.85, 1.15)
	_plan = [pick, shot]
	grab(1, pick, -9)
	if holds.has(-9):
		holds[-9].pull = shot
	_think = lerpf(0.5, 0.22, skill)


func _process(delta: float) -> void:
	delta = minf(delta, 0.033)
	for side in 2 if duel.two else 1:
		_keys(side, delta)
	advance(delta)
	refresh()


## Keys: down takes the next disc, left and right turn, up flings.
func _keys(side: int, delta: float) -> void:
	var now := duel.keys(side)
	var before := _pressed[side]
	_pressed[side] = now
	var key := -1 - side
	var way := 1.0 if side == 0 else -1.0
	if now.y > 0.5 and before.y <= 0.5 or now != Vector2.ZERO and not holds.has(key):
		var mine: Array = range(discs.at.size()).filter(func(i: int) -> bool: return side_of(i) == side)
		if mine.is_empty() or now.y < -0.5:
			return
		mine.sort_custom(func(a: int, b: int) -> bool: return discs.at[a].x < discs.at[b].x)
		holds.erase(key)
		_picked[side] = mine[(mine.find(_picked[side]) + 1) % mine.size()]
		grab(side, _picked[side], key)
		_turned[side] = 0.0
	if holds.has(key):
		_turned[side] += now.x * delta * 1.6 * way
		holds[key].pull = Vector2(0, -0.8 * way).rotated(_turned[side])
		if now.y < -0.5 and before.y >= -0.5:
			let_go(key)


func refresh() -> void:
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if not event.pressed:
			let_go(event.index)
			return
		var side := duel.side_at(event.position)
		var at := _table_at(event.position)
		var best := -1
		var least := GRAB
		for i in discs.at.size():
			var far := discs.at[i].distance_to(at)
			if side_of(i) == side and far < least:
				least = far
				best = i
		if best >= 0:
			grab(side, best, event.index, event.position)
	elif event is InputEventScreenDrag and holds.has(event.index):
		var hold: Dictionary = holds[event.index]
		hold.pull = ((hold.from - event.position) / PULL).limit_length(1.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		holds.clear()


func field() -> Rect2:
	return hud.fit(FIELD)


func _unit() -> float:
	return field().size.x / SIZE.x


func _origin() -> Vector2:
	return field().get_center() - SIZE * _unit() / 2.0


func _table_at(at: Vector2) -> Vector2:
	return (at - _origin()) / _unit()


func to_screen(at: Vector2) -> Vector2:
	return _origin() + at * _unit()


func _draw_table() -> void:
	var unit := _unit() / 66.0
	_table.draw_set_transform(_origin(), 0.0, Vector2(unit, unit))
	var all := SIZE * 66.0
	_table.draw_rect(Rect2(Vector2.ZERO, all).grow(-3), Color.WHITE, false, 8.0)
	var y := MIDDLE * 66.0
	var wide := (5.0 - gap()) * 66.0
	var high := THICK * 132.0
	Shapes.bar(_table, Rect2(0, y - high / 2.0, wide, high), 9.0, Color.WHITE)
	Shapes.bar(_table, Rect2(all.x - wide, y - high / 2.0, wide, high), 9.0, Color.WHITE)


## A disc belongs to whoever has it now: filled below, hollow above.
func _draw() -> void:
	var unit := _unit() / 66.0
	draw_set_transform(_origin(), 0.0, Vector2(unit, unit))
	var wide := DISC * 66.0
	for hold: Dictionary in holds.values():
		if hold.pull.length() >= LEAST:
			_aim(discs.at[hold.disc] * 66.0, hold.pull, Ui.ACCENT if hold.side == 0 else Color.WHITE)
	for i in discs.at.size():
		var at := discs.at[i] * 66.0
		if side_of(i) == 0:
			Shapes.disc(self, at, wide, Ui.ACCENT)
			Shapes.disc(self, at, wide * 0.42, Color.BLACK)
		else:
			Shapes.disc(self, at, wide, Color.WHITE)
			Shapes.disc(self, at, wide * 0.74, Color.BLACK)
			Shapes.disc(self, at, wide * 0.28, Color.WHITE)
	for hold: Dictionary in holds.values():
		Shapes.ring(self, discs.at[hold.disc] * 66.0, wide + 10.0, 0.1, Color.WHITE)
	if rest > 0.0 and _winner >= 0:
		var y := SIZE.y * 66.0 * (0.75 if _winner == 0 else 0.25)
		draw_string(ThemeDB.fallback_font, Vector2(0, y), "Cleared", HORIZONTAL_ALIGNMENT_CENTER, SIZE.x * 66.0, 64,
			Ui.ACCENT if _winner == 0 else Color.WHITE)


func _aim(at: Vector2, pull: Vector2, tone: Color) -> void:
	var way := pull.normalized()
	for i in range(1, 4 + int(pull.length() * 12.0)):
		Shapes.disc(self, at + way * (30.0 + i * 24.0), 5.5, tone)
	draw_line(at - way * 40.0, at - way * (40.0 + pull.length() * 70.0), tone, 10.0)
