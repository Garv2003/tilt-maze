extends Node2D
## Carrom: flick the striker from your line and pocket your nine pieces before
## the other side does. The queen has to be covered: pocket one of your own with
## her or straight after. Pocket the striker and a piece comes back.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Duel := preload("res://shared/duel.gd")
const Shapes := preload("res://shared/shapes.gd")
const Discs := preload("res://shared/discs.gd")

enum Phase { AIM, THINK, ROLL, OVER }

const FIELD := Vector2(664, 964)
const TOP := 150.0  # the board starts here; the same room is left below it
const UNIT := 66.4
const PIECE := 0.27
const STRIKER := 0.36
const HEAVY := 2.2  # the striker against a piece
const FAST := 21.0
const LINE := 1.62  # how far a base line is from the rim
const LEFT := 2.0  # the striker stays between these
const RIGHT := 8.0
const TURNS := 20  # each; then the points decide
const QUEEN := 19
const PULL := 260.0  # finger travel for full power
const LEAST := 0.06
const LOOK := 0.7  # seconds the computer shows its aim
const GHOST := 90  # steps of trying shots a frame

var rng := RandomNumberGenerator.new()
var phase := Phase.AIM
var turn := 0
var breaker := 0  # plays white
var turns: Array[int] = [0, 0]
var debt: Array[int] = [0, 0]  # pieces still to be given back
var queen := -1  # whose, once covered
var due := false  # the side to play has to cover the queen now
## Disc 0 is the striker, 1 to 9 white, 10 to 18 black, 19 the queen.
var discs := Discs.new()
var slot := 5.0  # where the striker stands on the line
var pull := Vector2.ZERO  # the shot being aimed, 0 to 1 long

var hud := Hud.new()
var duel := Duel.new()
var _board := Node2D.new()
var _spare := 0.0
var _finger := -1
var _sliding := false
var _from := Vector2.ZERO
var _changed := true
var _plans: Array = []  # shots the computer still has to try: [slot, shot, worth]
var _best: Array = []
var _trial: Discs
var _think := 0.0
var _keys := Vector2.ZERO
var _held := 0.0


func _ready() -> void:
	hud.setup(self, "carrom", "CARROM", "SLIDE BELOW, THEN PULL BACK AND LET GO")
	duel.setup(self, hud, 9)
	duel.plain = true
	Shapes.prepare(self)
	Shapes.prepare(_board)
	_board.show_behind_parent = true
	_board.draw.connect(_draw_board)
	add_child(_board)
	get_viewport().size_changed.connect(func() -> void:
		_changed = true
		_board.queue_redraw())
	breaker = 1
	restart()


func restart() -> void:
	# On one device the two take turns to start; alone you always do.
	breaker = 1 - breaker if duel.two else 0
	turn = breaker
	turns = [0, 0]
	debt = [0, 0]
	queen = -1
	due = false
	_spare = 0.0
	_finger = -1
	_lay_out()
	duel.begin("")
	hud.show_hint("SLIDE BELOW, THEN PULL BACK AND LET GO", 99.0)
	if duel.two:
		hud.show_hint("%s starts with white" % ("Below" if turn == 0 else "Above"), 99.0)
	_begin_turn()


func _lay_out() -> void:
	discs = Discs.new()
	discs.mouth = 0.39
	discs.drag = 6.5
	var in_by := 0.42
	discs.pockets = PackedVector2Array([Vector2(in_by, in_by), Vector2(10 - in_by, in_by),
		Vector2(10 - in_by, 10 - in_by), Vector2(in_by, 10 - in_by)])
	discs.add(Discs.AWAY, STRIKER, HEAVY)
	var middle := Vector2(5, 5)
	var white := PackedVector2Array()
	var black := PackedVector2Array()
	# Six round the queen, twelve round those, in turn.
	var gap := PIECE * 2.0 + 0.004
	for i in 6:
		(white if i % 2 == 0 else black).append(middle + Vector2.from_angle(i * PI / 3.0 - PI / 2.0) * gap)
	for i in 12:
		var far := gap * (2.0 if i % 2 == 0 else sqrt(3.0))
		(white if i % 2 == 0 else black).append(middle + Vector2.from_angle(i * PI / 6.0 - PI / 2.0) * far)
	for spot in white:
		discs.add(spot, PIECE)
	for spot in black:
		discs.add(spot, PIECE)
	discs.add(middle, PIECE)


func side_of(disc: int) -> int:
	return -1 if disc < 1 or disc == QUEEN else breaker if disc < 10 else 1 - breaker


func pieces(side: int) -> Array:
	return range(1, 10) if side == breaker else range(10, 19)


func left(side: int) -> int:
	return pieces(side).filter(func(disc: int) -> bool: return discs.in_play(disc)).size()


func score(side: int) -> int:
	return 9 - left(side) + (3 if queen == side else 0)


func line(side: int) -> float:
	return 10.0 - LINE if side == 0 else LINE


func by_person() -> bool:
	return turn == 0 or duel.two


func can_strike() -> bool:
	return phase == Phase.AIM


## The free place on the line nearest to where the finger asks for.
func slide(x: float) -> void:
	x = clampf(x, LEFT, RIGHT)
	var y := line(turn)
	for i in 121:
		for way: float in [-1.0, 1.0]:
			var spot := x + way * i * 0.05
			if spot >= LEFT - 0.001 and spot <= RIGHT + 0.001 and discs.is_free(Vector2(spot, y), STRIKER, 0):
				slot = spot
				discs.place(0, Vector2(spot, y))
				_changed = true
				return


func _begin_turn() -> void:
	pull = Vector2.ZERO
	_keys = Vector2.ZERO
	_finger = -1
	slide(5.0)
	phase = Phase.AIM if by_person() else Phase.THINK
	if phase == Phase.THINK:
		_plans = ideas(turn).slice(0, 2 + int(duel.skill() * 9.0))
		_best = []
		_trial = null
		_think = 0.0
	hud.score("%d - %d" % [score(0), score(1)])
	_changed = true


## `shot` points where the striker goes; its length is the power.
func strike(shot: Vector2) -> void:
	if phase == Phase.ROLL or phase == Phase.OVER or shot.length() < LEAST:
		return
	shot = shot.limit_length(1.0)
	discs.clear()
	discs.velocity[0] = shot * FAST
	phase = Phase.ROLL
	pull = Vector2.ZERO
	_spare = 0.0
	duel.hide_switch()
	hud.show_hint("", 0.0)
	hud.play("hit", 1.3 + shot.length() * 0.5)
	hud.buzz()
	_changed = true


func advance(delta: float) -> void:
	if phase == Phase.THINK:
		_ponder(delta)
	elif phase == Phase.ROLL:
		_changed = true
		_spare += delta
		var moving := true
		while _spare >= Discs.DT * 0.999 and moving:
			_spare -= Discs.DT
			var before := discs.dropped.size()
			moving = discs.step()
			for i in range(before, discs.dropped.size()):
				_fell(discs.dropped[i], discs.fell_at)
		if discs.knock > 0.5:
			hud.play("tap", 1.1 + discs.knock / FAST)
			hud.buzz(8)
		if discs.thud > 1.0:
			hud.play("tick", 0.6 + discs.thud / FAST * 0.5)
		discs.knock = 0.0
		discs.thud = 0.0
		if not moving:
			_settle()


func _fell(disc: int, spot: Vector2) -> void:
	var good := side_of(disc) == turn or disc == QUEEN
	hud.play("great" if disc == QUEEN else "good" if good else "bad" if disc == 0 else "tick")
	hud.buzz(20)
	hud.burst(to_screen(spot), Ui.ACCENT if disc in [0, QUEEN] else Color.WHITE, 16 if good else 8)


## Everything is still: apply the rules of the shot.
func _settle() -> void:
	var foul := discs.dropped.has(0)
	var own: Array[int] = []
	for disc in discs.dropped:
		if side_of(disc) == turn:
			own.append(disc)
	var got_queen := discs.dropped.has(QUEEN)
	var said := ""
	var again := false
	if foul:
		for disc in own:
			_return(disc)
		debt[turn] += 1
		if got_queen or due:
			_return(QUEEN)
		due = false
		said = "Striker in: a piece comes back"
	elif got_queen or due:
		again = got_queen or not own.is_empty()
		if not own.is_empty():
			queen = turn
			due = false
			said = "Queen covered: +3"
			hud.play("win")
		elif got_queen:
			due = true
			said = "Queen! Now pocket your own to keep her"
		else:
			due = false
			_return(QUEEN)
			said = "Not covered: the queen comes back"
	else:
		again = not own.is_empty()
		said = "Again!" if again else ""
	if debt[turn] > 0:
		for disc in pieces(turn):
			if debt[turn] > 0 and not discs.in_play(disc):
				_return(disc)
				debt[turn] -= 1
	# Nobody can clear the board while the queen is still to be won.
	if queen == -1 and not due:
		for side in 2:
			if left(side) == 0:
				_return(pieces(side)[0])
				said = "The queen must go before the last piece"
	for side: int in [turn, 1 - turn]:
		if left(side) == 0 and queen != -1:
			_win(side)
			return
	if not again:
		turns[turn] += 1
		turn = 1 - turn
		due = false
		if turns[0] >= TURNS and turns[1] >= TURNS:
			_count()
			return
		var more := TURNS - turns[turn]
		if more <= 5 and said == "":
			said = "Last turn" if more == 1 else "%d turns left" % more
	hud.show_hint(said, 4.0)
	_begin_turn()


## Back as near the middle as there is room.
func _return(disc: int) -> void:
	for ring in 40:
		for i in maxi(1, ring * 6):
			var spot := Vector2(5, 5) + Vector2.from_angle(TAU * i / maxi(1, ring * 6)) * ring * 0.14
			if discs.is_free(spot, PIECE + 0.01, disc):
				discs.place(disc, spot)
				return


## First to clear wins, and the queen counts for nobody else.
func _win(side: int) -> void:
	phase = Phase.OVER
	duel.points[side] = score(side)
	duel.points[1 - side] = 9 - left(1 - side)
	hud.score("%d - %d" % duel.points)
	duel.finish()
	_changed = true


func _count() -> void:
	phase = Phase.OVER
	duel.points = [score(0), score(1)]
	hud.score("%d - %d" % duel.points)
	if score(0) == score(1):
		hud.finish_match("It is a tie", "%d points each" % score(0))
	else:
		duel.finish()
	_changed = true


## Plain shots at a side's pieces from its line, the easiest first:
## [slot, shot, worth].
func ideas(side: int) -> Array:
	var found: Array = []
	var y := line(side)
	var starts: Array[float] = []
	for i in 9:
		var x := lerpf(LEFT, RIGHT, i / 8.0)
		if discs.is_free(Vector2(x, y), STRIKER, 0):
			starts.append(x)
	var wanted := pieces(side).filter(func(disc: int) -> bool: return discs.in_play(disc))
	if queen == -1 and not due and discs.in_play(QUEEN):
		if wanted.size() == 1:
			wanted.clear()
		wanted.append(QUEEN)
	for disc: int in wanted:
		var spot := discs.at[disc]
		for pocket in discs.pockets:
			var way := (pocket - spot).normalized()
			var touch := spot - way * (PIECE + STRIKER)
			if touch.x < STRIKER or touch.y < STRIKER or touch.x > 10 - STRIKER or touch.y > 10 - STRIKER:
				continue
			if not discs.is_clear(spot, pocket, PIECE, disc):
				continue
			var far := spot.distance_to(pocket)
			for x in starts:
				var aim := touch - Vector2(x, y)
				var straight := aim.normalized().dot(way)
				if straight < 0.3 or not discs.is_clear(Vector2(x, y), touch, STRIKER, disc):
					continue
				# Enough to get there, with some to spare for a thin hit.
				var speed := sqrt(2.0 * discs.drag * far) / (straight * 1.3) + 3.0
				speed = sqrt(speed * speed + 2.0 * discs.drag * aim.length())
				found.append([x, aim.normalized() * minf(speed / FAST, 1.0), straight * straight / (3.0 + far + aim.length() * 0.5)])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2])
	return found


## Tries a few shots on a second board, a little each frame, then plays the best.
func _ponder(delta: float) -> void:
	_think += delta
	if _trial != null:
		for i in GHOST:
			if not _trial.step():
				_judge()
				break
		return
	if not _plans.is_empty():
		_trial = discs.copy()
		_trial.clear()
		_trial.place(0, Vector2(_plans[0][0], line(turn)))
		_trial.velocity[0] = _plans[0][1] * FAST
		return
	if pull == Vector2.ZERO:
		if _best.is_empty() or _best[2] < 0.0:
			_best = _hopeful()
		slide(_best[0])
		var skill := duel.skill()
		var off := rng.randfn() * lerpf(0.065, 0.014, skill)
		pull = _best[1].rotated(off) * (1.0 + rng.randfn() * lerpf(0.12, 0.03, skill))
		pull = pull.limit_length(1.0)
		_think = 0.0
		_changed = true
	elif _think > LOOK:
		strike(pull)


func _judge() -> void:
	var worth := 0.0
	for disc in _trial.dropped:
		if disc == 0:
			worth -= 20.0
		elif disc == QUEEN:
			worth += 14.0
		else:
			worth += 10.0 if side_of(disc) == turn else -5.0
	worth += _plans[0][2] * 20.0
	if _best.is_empty() or worth > _best[2]:
		_best = [_plans[0][0], _plans[0][1], worth]
	_plans.pop_front()
	_trial = null


## No good shot: at the pack or a piece of your own, and hard.
func _hopeful() -> Array:
	var mine := pieces(turn).filter(func(disc: int) -> bool: return discs.in_play(disc))
	var target: Vector2 = discs.at[mine[rng.randi_range(0, mine.size() - 1)]]
	slide(rng.randf_range(LEFT + 1.0, RIGHT - 1.0))
	return [slot, (target - discs.at[0]).normalized() * rng.randf_range(0.6, 1.0), 0.0]


func _process(delta: float) -> void:
	delta = minf(delta, 0.033)
	if phase == Phase.AIM and _finger == -1:
		_steer(delta)
	advance(delta)
	if _changed:
		_changed = false
		refresh()


## Keys: left and right slide the striker. Up starts to aim, and then left and
## right turn. All the way down is sliding again.
func _steer(delta: float) -> void:
	var by := Input.get_axis("ui_left", "ui_right")
	var power := Input.get_axis("ui_down", "ui_up")
	if by == 0.0 and power == 0.0:
		_held = 0.0
		return
	_held += delta
	var pace := lerpf(0.12, 1.0, clampf(_held - 0.2, 0.0, 1.0))
	if _keys == Vector2.ZERO:
		if by != 0.0:
			slide(slot + by * pace * 5.0 * delta)
		if power > 0.0:
			_keys = Vector2(0, -0.1 if turn == 0 else 0.1)
	else:
		_keys = _keys.normalized().rotated(by * pace * 1.6 * delta) * clampf(_keys.length() + power * 0.7 * delta, 0.05, 1.0)
		if _keys.length() <= 0.055 and power < 0.0:
			_keys = Vector2.ZERO
	pull = _keys
	_changed = true


func refresh() -> void:
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if phase != Phase.AIM:
		return
	if event is InputEventScreenTouch:
		if event.pressed and _finger == -1:
			_finger = event.index
			_from = event.position
			_keys = Vector2.ZERO
			pull = Vector2.ZERO
			var y: float = (event.position.y - hud.fit(FIELD).position.y) / _by()
			_sliding = y > TOP + 664.0 if turn == 0 else y < TOP
			if _sliding:
				slide(_board_at(event.position).x)
			_changed = true
		elif not event.pressed and event.index == _finger:
			_finger = -1
			var shot := pull
			pull = Vector2.ZERO
			_changed = true
			if not _sliding:
				strike(shot)
	elif event is InputEventScreenDrag and event.index == _finger:
		if _sliding:
			slide(_board_at(event.position).x)
		else:
			pull = ((_from - event.position) / PULL).limit_length(1.0)
		_changed = true
	elif event.is_action_pressed("ui_accept") and pull != Vector2.ZERO:
		strike(pull)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_finger = -1
		pull = Vector2.ZERO


func _by() -> float:
	return hud.fit(FIELD).size.x / FIELD.x


func _board_at(at: Vector2) -> Vector2:
	return ((at - hud.fit(FIELD).position) / _by() - Vector2(0, TOP)) / UNIT


func to_screen(spot: Vector2) -> Vector2:
	return hud.fit(FIELD).position + (spot * UNIT + Vector2(0, TOP)) * _by()


## Rim, pockets, base lines and the rings in the middle. Drawn once.
func _draw_board() -> void:
	var field := hud.fit(FIELD)
	_board.draw_set_transform(field.position + Vector2(0, TOP) * _by(), 0.0, Vector2(_by(), _by()))
	var all := Rect2(0, 0, 664, 664)
	_board.draw_rect(all.grow(4), Color.WHITE, false, 8.0)
	for pocket in discs.pockets:
		Shapes.disc(_board, pocket * UNIT, 32.0, Color.WHITE)
		Shapes.disc(_board, pocket * UNIT, 27.0, Color.BLACK)
	for i in 4:
		_board.draw_set_transform(field.position + (Vector2(0, TOP) + Vector2(332, 332)) * _by(), i * PI / 2.0, Vector2(_by(), _by()))
		var y := 332.0 - LINE * UNIT
		for off: float in [-24.0, 24.0]:
			_board.draw_line(Vector2(-3.0 * UNIT, y + off), Vector2(3.0 * UNIT, y + off), Ui.DIM, 3.0)
		for x: float in [-3.0, 3.0]:
			Shapes.ring(_board, Vector2(x * UNIT, y), 25.0, 0.15, Ui.DIM)
		var corner := Vector2(1, 1).normalized()
		_board.draw_line(corner * 150.0, corner * 350.0, Ui.DIM, 3.0)
	_board.draw_set_transform(field.position + (Vector2(0, TOP) + Vector2(332, 332)) * _by(), 0.0, Vector2(_by(), _by()))
	Shapes.ring(_board, Vector2.ZERO, 108.0, 0.05, Ui.DIM)


func _draw() -> void:
	var field := hud.fit(FIELD)
	draw_set_transform(field.position + Vector2(0, TOP) * _by(), 0.0, Vector2(_by(), _by()))
	if pull.length() >= LEAST and phase != Phase.ROLL:
		_draw_aim()
	for disc in range(1, 20):
		if discs.in_play(disc):
			_piece(disc, discs.at[disc] * UNIT, PIECE * UNIT)
	if discs.in_play(0) and phase != Phase.OVER:
		var at := discs.at[0] * UNIT
		Shapes.disc(self, at, STRIKER * UNIT + 5.0, Color.BLACK)
		Shapes.disc(self, at, STRIKER * UNIT, Ui.ACCENT)
		Shapes.disc(self, at, STRIKER * UNIT * 0.66, Color.BLACK)
		Shapes.disc(self, at, STRIKER * UNIT * 0.36, Ui.ACCENT)
	for side in 2:
		var turned := side == 1
		draw_set_transform(field.end if turned else field.position, PI if turned else 0.0, Vector2(_by(), _by()))
		_tray(side)
	draw_set_transform(Vector2.ZERO)


## White is solid, black is hollow, the queen is a bright disc with a diamond.
func _piece(disc: int, at: Vector2, radius: float) -> void:
	if disc == QUEEN:
		Shapes.disc(self, at, radius + 3.0, Color.WHITE)
		Shapes.disc(self, at, radius, Color.BLACK)
		Shapes.disc(self, at, radius * 0.86, Ui.ACCENT)
		draw_set_transform_matrix(get_draw_at(at, PI / 4.0))
		draw_rect(Rect2(-radius * 0.32, -radius * 0.32, radius * 0.64, radius * 0.64), Color.BLACK)
		draw_set_transform_matrix(get_draw_at(Vector2.ZERO, 0.0))
	elif disc < 10:
		Shapes.disc(self, at, radius, Color.WHITE)
		Shapes.ring(self, at, radius * 0.62, 0.2, Color(0.55, 0.55, 0.55))
	else:
		Shapes.disc(self, at, radius, Color.WHITE)
		Shapes.disc(self, at, radius * 0.78, Color.BLACK)
		Shapes.disc(self, at, radius * 0.22, Color.WHITE)


## The board's place on the screen, moved and turned a little further.
func get_draw_at(at: Vector2, turned: float) -> Transform2D:
	var field := hud.fit(FIELD)
	var whole := Transform2D(0.0, Vector2(_by(), _by()), 0.0, field.position + Vector2(0, TOP) * _by())
	return whole * Transform2D(turned, at)


## Below the board, as its own side sees it: pieces won, and the slider.
func _tray(side: int) -> void:
	var base := TOP + 664.0
	var now := turn == side and phase != Phase.OVER
	var upright := side == 0 or duel.two
	var y := base + 32.0
	if not upright:
		# Read from below, so it is turned back round.
		draw_set_transform(hud.fit(FIELD).position, 0.0, Vector2(_by(), _by()))
		y = TOP - 36.0
	var mine := pieces(side)
	var won := 9 - left(side)
	for i in 9:
		var at := Vector2(24.0 + i * 38.0, y)
		if i < won:
			_mini(mine[0], at)
		else:
			Shapes.ring(self, at, 14.0, 0.2, Ui.DIM)
	if queen == side:
		_mini(QUEEN, Vector2(386, y))
	var who := ("You" if side == 0 else "Rival %d" % duel._facing) if not duel.two else "Your turn" if now else ""
	draw_string(ThemeDB.fallback_font, Vector2(420, y + 11.0), who, HORIZONTAL_ALIGNMENT_RIGHT, 240, 32, Ui.ACCENT if now else Color.WHITE)
	if not now or not by_person():
		return
	var bar := Rect2(0, base + 60.0, 664, 88)
	Shapes.bar(self, bar, 26.0, Ui.DIM)
	Shapes.bar(self, bar.grow(-4), 23.0, Color.BLACK)
	var x := slot if side == 0 else 10.0 - slot
	var knob := Vector2(x * UNIT, bar.get_center().y)
	draw_line(Vector2(LEFT * UNIT, knob.y), Vector2(RIGHT * UNIT, knob.y), Ui.DIM, 6.0)
	Shapes.disc(self, knob, 40.0, Color.BLACK)
	Shapes.disc(self, knob, 34.0, Ui.ACCENT)
	for way: float in [-1.0, 1.0]:
		draw_colored_polygon(PackedVector2Array([knob + Vector2(way * 24, 0), knob + Vector2(way * 9, -13), knob + Vector2(way * 9, 13)]), Color.BLACK)


func _mini(disc: int, at: Vector2) -> void:
	if disc == QUEEN:
		Shapes.disc(self, at, 17.0, Ui.ACCENT)
		draw_colored_polygon(PackedVector2Array([at + Vector2(0, -8), at + Vector2(8, 0), at + Vector2(0, 8), at + Vector2(-8, 0)]), Color.BLACK)
		return
	Shapes.disc(self, at, 15.0, Color.WHITE)
	if disc >= 10:
		Shapes.disc(self, at, 11.0, Color.BLACK)


## Dots to the first thing in the way, and which way that would go.
func _draw_aim() -> void:
	var from := discs.at[0]
	var way := pull.normalized()
	# How hard, as a bar behind the striker.
	draw_line((from - way * 0.55) * UNIT, (from - way * (0.55 + pull.length() * 1.6)) * UNIT, Color.WHITE, 12.0)
	var room := 11.0
	for leg in 2:
		var met: Array = discs.reach(0, from, way)
		var far: float = minf(met[0], room)
		var dot := 0.55 if leg == 0 else 0.3
		while dot < far:
			Shapes.disc(self, (from + way * dot) * UNIT, 5.0, Color.WHITE)
			dot += 0.33
		if far < met[0]:
			return
		from += way * far
		room = 2.5
		Shapes.ring(self, from * UNIT, STRIKER * UNIT, 0.15, Color.WHITE)
		if met[1] >= 0:
			var gone := (discs.at[met[1]] - from).normalized()
			var start: Vector2 = discs.at[met[1]] + gone * PIECE
			draw_line(start * UNIT, (start + gone * 1.3) * UNIT, Color.WHITE, 5.0)
			return
		way = way.bounce(Vector2.RIGHT if from.x < STRIKER + 0.01 or from.x > 10 - STRIKER - 0.01 else Vector2.DOWN)
