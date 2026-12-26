extends Node2D
## Thread the Pair: three coins on a desk. Flick one between the other two and
## you go again; touch one or miss the way through, and the other side plays from
## there. A coin that has gone through may also go into the goal.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Duel := preload("res://shared/duel.gd")
const Shapes := preload("res://shared/shapes.gd")
const Discs := preload("res://shared/discs.gd")

enum Phase { AIM, THINK, SHOW, ROLL, REST, OVER }

const SIZE := Vector2(10, 14.6)
const COIN := 0.46
const GOAL := 1.75  # half of it
const FIRST_TO := 3
const FLICKS := 5  # in one turn at most
const FAST := 13.5
const PULL := 230.0
const LEAST := 0.07
const GRAB := 1.6
const TIGHT := 2.3  # coins nearer than this leave no way between them
const FIELD := Vector2(660, 1000)  # with room for the goals
const TRIALS := 15  # flicks the rival thinks through in a frame

var rng := RandomNumberGenerator.new()
var phase := Phase.AIM
var turn := 0
var starter := 0
var flicks := 0
var discs := Discs.new()
var chosen := -1
var pull := Vector2.ZERO
var through := false  # this flick has passed between the others
var touched := false
var scored := false

var hud := Hud.new()
var duel := Duel.new()
var _table := Node2D.new()
var _spare := 0.0
var _finger := -1
var _from := Vector2.ZERO
var _plans: Array = []
var _best: Array = []
var _wait := 0.0
var _flash := 0.0
var _gate := [Vector2.ZERO, Vector2.ZERO]
var _keys := Vector2.ZERO
var _pressed := false
var _changed := true


func _ready() -> void:
	hud.setup(self, "thread_pair", "THREAD THE PAIR", "")
	duel.setup(self, hud, FIRST_TO)
	Shapes.prepare(self)
	Shapes.prepare(_table)
	_table.show_behind_parent = true
	_table.draw.connect(_draw_table)
	add_child(_table)
	get_viewport().size_changed.connect(func() -> void:
		_changed = true
		_table.queue_redraw())
	starter = 1
	restart()


func restart() -> void:
	starter = 1 - starter if duel.two else 0
	duel.begin("")
	_lay_out(starter)
	_begin_turn(starter)
	hud.show_hint("FLICK A COIN BETWEEN THE OTHER TWO", 99.0)


## One coin behind, two in front, on the side that starts.
func _lay_out(side: int) -> void:
	discs = Discs.new()
	discs.size = SIZE
	discs.drag = 9.0
	discs.cushion = 0.6
	discs.mouth = 0.0
	for spot: Vector2 in [Vector2(5, 13.0), Vector2(3.7, 11.0), Vector2(6.3, 11.0)]:
		discs.add(spot if side == 0 else Vector2(SIZE.x - spot.x, SIZE.y - spot.y), COIN)
	_changed = true


func _begin_turn(side: int) -> void:
	turn = side
	flicks = 0
	if widest() < TIGHT:
		_lay_out(side)
		hud.show_hint("Too close together: spread out again", 3.0)
	_ready_flick()


func _ready_flick() -> void:
	chosen = -1
	pull = Vector2.ZERO
	_keys = Vector2.ZERO
	_finger = -1
	phase = Phase.AIM if turn == 0 or duel.two else Phase.THINK
	if phase == Phase.THINK:
		_plans = options()
		_best = []
	_changed = true


## The widest way between two coins.
func widest() -> float:
	return maxf(discs.at[0].distance_to(discs.at[1]), maxf(discs.at[1].distance_to(discs.at[2]), discs.at[0].distance_to(discs.at[2])))


func others(coin: int) -> Array[int]:
	return [(coin + 1) % 3, (coin + 2) % 3]


func can_flick() -> bool:
	return phase == Phase.AIM


func flick(coin: int, shot: Vector2) -> void:
	if phase in [Phase.ROLL, Phase.REST, Phase.OVER] or shot.length() < LEAST:
		return
	chosen = coin
	discs.clear()
	discs.velocity[coin] = shot.limit_length(1.0) * FAST
	pull = Vector2.ZERO
	through = false
	touched = false
	scored = false
	flicks += 1
	_spare = 0.0
	_gate = others(coin).map(func(one: int) -> Vector2: return discs.at[one])
	phase = Phase.ROLL
	duel.hide_switch()
	hud.show_hint("", 0.0)
	hud.play("hit", 1.4)
	hud.buzz(10)
	_changed = true


## One step of a flick on any board. Returns [moving, through, touched, goal].
func _step(board: Discs, coin: int, side: int, state: Array) -> Array:
	var pair := others(coin)
	var before := board.at[coin]
	var kept := [board.at[pair[0]], board.at[pair[1]]]
	var moving := board.step()
	var now := board.at[coin]
	var passed: bool = state[1]
	var hit: bool = state[2]
	if not passed and not hit:
		hit = board.at[pair[0]] != kept[0] or board.at[pair[1]] != kept[1]
		if not hit and before != now:
			passed = Geometry2D.segment_intersects_segment(before, now, kept[0], kept[1]) != null
	var line := COIN + 0.02 if side == 0 else SIZE.y - COIN - 0.02
	var there := now.y <= line if side == 0 else now.y >= line
	var goal := passed and not hit and there and absf(now.x - 5.0) < GOAL - COIN * 0.4
	return [moving, passed, hit, goal]


func advance(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta * 2.5)
	match phase:
		Phase.THINK:
			_ponder()
		Phase.SHOW:
			_wait -= delta
			if _wait <= 0.0:
				flick(chosen, pull)
		Phase.ROLL:
			_roll(delta)
		Phase.REST:
			_changed = true
			_wait -= delta
			if _wait <= 0.0:
				if duel.done():
					phase = Phase.OVER
					duel.finish()
				else:
					_lay_out(1 - turn)
					_begin_turn(1 - turn)


func _roll(delta: float) -> void:
	_changed = true
	_spare += delta
	var state := [true, through, touched, false]
	while _spare >= Discs.DT * 0.999 and state[0] and not state[3]:
		_spare -= Discs.DT
		state = _step(discs, chosen, turn, state)
	if state[1] and not through:
		_flash = 1.0
		hud.play("good", 1.0 + flicks * 0.08)
	if state[2] and not touched:
		hud.play("bad", 1.3)
	elif discs.knock > 1.0:
		hud.play("tap")
	if discs.thud > 1.0:
		hud.play("tick", 0.7)
	discs.knock = 0.0
	discs.thud = 0.0
	through = state[1]
	touched = state[2]
	if state[3]:
		_goal()
	elif not state[0]:
		_settle()


func _goal() -> void:
	scored = true
	phase = Phase.REST
	_wait = 1.2
	duel.point(turn)
	hud.play("great" if turn == 0 or duel.two else "bad")
	hud.shake(8)
	hud.buzz(40)
	hud.show_hint("Goal", 1.5)
	hud.burst(to_screen(discs.at[chosen]), Ui.ACCENT if turn == 0 else Color.WHITE, 30)


func _settle() -> void:
	if through and not touched and flicks < FLICKS:
		hud.show_hint("Through! Go again" if turn == 0 or duel.two else "", 2.5)
		_ready_flick()
		return
	var said := "%d flicks used" % FLICKS if through and not touched else "Touched a coin" if touched else "Not between the two"
	if not duel.two:
		said += ". Your turn" if turn == 1 else ""
	hud.show_hint(said, 3.0)
	_begin_turn(1 - turn)


## Flicks worth thinking about: each coin towards the way between the others.
func options() -> Array:
	var found: Array = []
	for coin in 3:
		var pair := others(coin)
		var a := discs.at[pair[0]]
		var b := discs.at[pair[1]]
		if a.distance_to(b) < COIN * 4.0 + 0.1:
			continue
		for share: float in [0.38, 0.5, 0.62]:
			var way := (a.lerp(b, share) - discs.at[coin]).normalized()
			for power: float in [0.3, 0.45, 0.6, 0.8, 1.0]:
				found.append([coin, way * power])
	return found


## How good a flick turns out, worked out leg by leg along its way.
func judge(option: Array) -> float:
	var coin: int = option[0]
	var pair := others(coin)
	var from := discs.at[coin]
	var way: Vector2 = option[1].normalized()
	var speed: float = option[1].length() * FAST
	var passed := false
	for leg in 5:
		var met := discs.reach(coin, from, way)
		var left := speed * speed / (2.0 * discs.drag)
		var far: float = minf(met[0], left)
		var end := from + way * far
		passed = passed or Geometry2D.segment_intersects_segment(from, end, discs.at[pair[0]], discs.at[pair[1]]) != null
		from = end
		if left <= met[0]:
			break
		if met[1] >= 0:
			if not passed:
				return -50.0
			break
		var line := COIN if turn == 0 else SIZE.y - COIN
		if absf(end.y - line) < 0.01 and absf(end.x - 5.0) < GOAL - COIN * 0.4 and passed:
			return 100.0
		speed = sqrt(maxf(speed * speed - 2.0 * discs.drag * far, 0.0))
		var off := way * speed
		if end.x < COIN + 0.01 or end.x > SIZE.x - COIN - 0.01:
			off.x *= -discs.cushion
		else:
			off.y *= -discs.cushion
		speed = off.length()
		if speed < 0.3:
			break
		way = off / speed
	if not passed:
		return -50.0
	var spots: Array = [discs.at[0], discs.at[1], discs.at[2]]
	spots[coin] = from
	# Forward, spread out, and with a coin left to send through.
	var worth := 0.0
	var ahead := -1.0 if turn == 0 else 1.0
	for i in 3:
		worth += (spots[i].y - discs.at[i].y) * ahead
	var next := -9.0
	for i in 3:
		pair = others(i)
		var gate: float = spots[pair[0]].distance_to(spots[pair[1]])
		var line: Vector2 = (spots[pair[0]] + spots[pair[1]]) / 2.0 - spots[i]
		var square: float = absf((spots[pair[1]] - spots[pair[0]]).normalized().cross(line.normalized()))
		next = maxf(next, minf(gate * square - 2.2, 2.0) * 2.0 + line.normalized().y * ahead * 2.0)
	return worth + next


func _ponder() -> void:
	for i in TRIALS:
		if _plans.is_empty():
			break
		var option: Array = _plans.pop_back()
		var worth := judge(option)
		if _best.is_empty() or worth > _best[2]:
			_best = option + [worth]
	if not _plans.is_empty():
		return
	if _best.is_empty():
		_best = [0, Vector2(0, 0.5 if turn == 1 else -0.5), 0.0]
	var skill := duel.skill()
	chosen = _best[0]
	pull = _best[1].rotated(rng.randfn() * lerpf(0.12, 0.018, skill)) * (1.0 + rng.randfn() * lerpf(0.18, 0.05, skill))
	pull = pull.limit_length(1.0)
	phase = Phase.SHOW
	_wait = 0.32
	_changed = true


func _process(delta: float) -> void:
	delta = minf(delta, 0.033)
	if phase == Phase.AIM and _finger == -1:
		_steer(delta)
	advance(delta)
	if _changed or _flash > 0.0:
		_changed = false
		refresh()


## Keys: down takes the next coin, left and right turn, up adds power.
func _steer(delta: float) -> void:
	var by := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	var down := by.y > 0.5
	if down and not _pressed:
		chosen = (chosen + 1) % 3
		var pair := others(chosen)
		_keys = ((discs.at[pair[0]] + discs.at[pair[1]]) / 2.0 - discs.at[chosen]).normalized() * 0.4
	_pressed = down
	if _keys != Vector2.ZERO:
		if by.x != 0.0 or by.y < 0.0 or down:
			var power := _keys.length() + maxf(-by.y, 0.0) * delta * 0.7
			_keys = _keys.normalized().rotated(by.x * delta) * (power if power < 1.0 else 0.15)
			_changed = true
		pull = _keys


func refresh() -> void:
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if phase != Phase.AIM:
		return
	if event is InputEventScreenTouch:
		if event.pressed and _finger == -1:
			_keys = Vector2.ZERO
			pull = Vector2.ZERO
			chosen = -1
			var at := _table_at(event.position)
			var least := GRAB
			for i in 3:
				if discs.at[i].distance_to(at) < least:
					least = discs.at[i].distance_to(at)
					chosen = i
			if chosen >= 0:
				_finger = event.index
				_from = event.position
				hud.play("tick", 1.2)
			_changed = true
		elif not event.pressed and event.index == _finger:
			_finger = -1
			var shot := pull
			pull = Vector2.ZERO
			_changed = true
			flick(chosen, shot)
	elif event is InputEventScreenDrag and event.index == _finger:
		pull = ((_from - event.position) / PULL).limit_length(1.0)
		_changed = true
	elif event.is_action_pressed("ui_accept") and _keys != Vector2.ZERO:
		flick(chosen, _keys)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_finger = -1
		if phase == Phase.AIM:
			pull = Vector2.ZERO


func _unit() -> float:
	return (hud.fit(FIELD).size.y - 40.0) / SIZE.y


func _origin() -> Vector2:
	return hud.fit(FIELD).get_center() - SIZE * _unit() / 2.0


func _table_at(at: Vector2) -> Vector2:
	return (at - _origin()) / _unit()


func to_screen(at: Vector2) -> Vector2:
	return _origin() + at * _unit()


func _draw_table() -> void:
	var by := _unit() / 66.0
	_table.draw_set_transform(_origin(), 0.0, Vector2(by, by))
	var wide := SIZE.x * 66.0
	var high := SIZE.y * 66.0
	_table.draw_line(Vector2(0, high / 2.0), Vector2(wide, high / 2.0), Ui.DIM, 4.0)
	Shapes.ring(_table, Vector2(wide, high) / 2.0, 90.0, 0.05, Ui.DIM)
	var left := (5.0 - GOAL) * 66.0
	var right := (5.0 + GOAL) * 66.0
	for x: float in [0.0, wide]:
		_table.draw_line(Vector2(x, -4), Vector2(x, high + 4), Color.WHITE, 8.0)
	for y: float in [0.0, high]:
		_table.draw_line(Vector2(0, y), Vector2(left, y), Color.WHITE, 8.0)
		_table.draw_line(Vector2(right, y), Vector2(wide, y), Color.WHITE, 8.0)
		var out := 26.0 if y > 0.0 else -26.0
		if y > 0.0:
			_table.draw_line(Vector2(left, y + 6.0), Vector2(right, y + 6.0), Ui.ACCENT, 8.0)
		else:
			_table.draw_dashed_line(Vector2(left, y - 6.0), Vector2(right, y - 6.0), Color.WHITE, 8.0, 18.0)
		for x: float in [left, right]:
			_table.draw_line(Vector2(x, y), Vector2(x, y + out * 0.5), Color.WHITE, 8.0)


## The coins wear the mark of the side that plays now.
func _draw() -> void:
	var by := _unit() / 66.0
	draw_set_transform(_origin(), 0.0, Vector2(by, by))
	var mine := turn == 0
	var tone := Ui.ACCENT if mine else Color.WHITE
	if _flash > 0.0:
		draw_line(_gate[0] * 66.0, _gate[1] * 66.0, tone, 4.0 + 12.0 * _flash)
	elif chosen >= 0 and phase in [Phase.AIM, Phase.SHOW]:
		var pair := others(chosen)
		draw_dashed_line(discs.at[pair[0]] * 66.0, discs.at[pair[1]] * 66.0, Color(0.7, 0.7, 0.7), 5.0, 14.0)
	elif phase == Phase.ROLL and not through and not touched:
		draw_dashed_line(_gate[0] * 66.0, _gate[1] * 66.0, Color(0.7, 0.7, 0.7), 5.0, 14.0)
	if pull.length() >= LEAST and chosen >= 0:
		_draw_aim(tone)
	for i in 3:
		var at := discs.at[i] * 66.0
		var wide := COIN * 66.0
		Shapes.disc(self, at, wide + 5.0, Color.BLACK)
		Shapes.disc(self, at, wide, tone)
		Shapes.disc(self, at, wide * (0.4 if mine else 0.72), Color.BLACK)
		if not mine:
			Shapes.disc(self, at, wide * 0.28, tone)
		if i == chosen and phase in [Phase.AIM, Phase.SHOW]:
			Shapes.ring(self, at, wide + 11.0, 0.12, Color.WHITE)
	if phase in [Phase.AIM, Phase.THINK, Phase.SHOW]:
		# Flicks left in this turn, beside whoever plays.
		for i in FLICKS - flicks:
			var x := 28.0 + i * 26.0
			var y := SIZE.y * 66.0 - 28.0
			Shapes.disc(self, Vector2(x, y) if mine else Vector2(SIZE.x * 66.0 - x, 28.0), 7.0, tone)


## Dots nearly as far as the coin will slide.
func _draw_aim(tone: Color) -> void:
	var from := discs.at[chosen]
	var way := pull.normalized()
	var far := pow(pull.length() * FAST, 2.0) / (2.0 * discs.drag) * 0.85
	var room: float = discs.reach(chosen, from, way)[0]
	var dot := 0.75
	while dot < minf(far, room):
		Shapes.disc(self, (from + way * dot) * 66.0, 5.5, tone)
		dot += 0.36
	draw_line((from - way * 0.65) * 66.0, (from - way * (0.65 + pull.length() * 1.3)) * 66.0, tone, 10.0)
