extends Node2D
## In Stroke: two boats, two rowers in each. Press to dip your oar and let go to
## pull. Pull together with your partner and the boat surges; pull alone and it
## turns into the reeds.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Seats := preload("res://shared/seats.gd")
const Shapes := preload("res://shared/shapes.gd")
const Crew := preload("res://shared/crew.gd")

const LENGTH := 290.0  # metres, about a minute
const READY := 1.6
const SHOW := 2.2
const LONGEST := 120.0
const TOGETHER := 0.28  # seconds between two pulls that still help each other
const BACK := 0.3  # seconds to bring the oar forward again
const PULL := 1.0
const SURGE := 1.7
const TURN := 0.42
const DRAG := 0.55
const FULL := 0.5  # seconds in the water for a whole pull
const OVERLONG := 1.4
const OAR := [1.0, -1.0, 1.0, -1.0]  # which side of the boat, 1 is down

enum { SET, ROW, DONE, LOBBY }

var rng := RandomNumberGenerator.new()
var phase := LOBBY
var clock := 0.0
var along := PackedFloat32Array([0, 0])  # metres, for each boat
var speed := PackedFloat32Array([0, 0])
var yaw := PackedFloat32Array([0, 0])  # 1 is down
var drift := PackedFloat32Array([0, 0])  # -1 to 1 between the reeds
var streak := PackedInt32Array([0, 0])  # pulls together in a row
var winner := -1

var hud := Hud.new()
var seats := Seats.new()
var crew := Crew.new()

var _dip := PackedFloat32Array([-1, -1, -1, -1])  # seconds in the water, -1 is out
var _back := PackedFloat32Array([0, 0, 0, 0])
var _ago := PackedFloat32Array([9, 9, 9, 9])  # since the last pull
var _force := PackedFloat32Array([0, 0, 0, 0])
var _usual := PackedFloat32Array([0.6, 0.6, 0.6, 0.6])  # how long each one dips
var _pressed_at := PackedFloat32Array([0, 0, 0, 0])
var _wait := PackedFloat32Array([0, 0, 0, 0])
var _until := PackedFloat32Array([0, 0, 0, 0])
var _skill := PackedFloat32Array([0, 0, 0, 0])
var _form := PackedFloat32Array([0, 0])  # computers have good and bad days
var _splash := PackedFloat32Array([0, 0])
var _time := 0.0


func _ready() -> void:
	hud.setup(self, "in_stroke", "IN STROKE", "")
	Shapes.prepare(self)
	seats.setup(hud)
	crew.setup(hud, seats)
	crew.asleep_after = 4.0
	seats.started.connect(_begin)
	crew.pressed.connect(_on_dip)
	crew.released.connect(_on_pull)
	restart()


func restart() -> void:
	phase = LOBBY
	crew.clear()
	seats.lobby()


func _begin() -> void:
	crew.begin(0)
	hud.show_hint("Hold to dip, let go to pull. Pull together", 10.0)
	phase = SET
	clock = 0.0
	winner = -1
	hud.message.text = "Ready"
	for boat in 2:
		along[boat] = 0.0
		speed[boat] = 0.0
		yaw[boat] = 0.0
		drift[boat] = 0.0
		streak[boat] = 0
		_splash[boat] = 0.0
		_form[boat] = rng.randf_range(-0.09, 0.09)
	for seat in Seats.COUNT:
		_dip[seat] = -1.0
		_back[seat] = 0.0
		_ago[seat] = 9.0
		_usual[seat] = 0.6
		_wait[seat] = rng.randf_range(0.1, 0.4)
		_skill[seat] = crew.skill(seat)
		seats.badge(seat, " ")


func _on_dip(seat: int) -> void:
	_pressed_at[seat] = _time
	if phase == ROW:
		_dip[seat] = 0.0


func _on_pull(seat: int) -> void:
	if _dip[seat] < 0.0 or phase != ROW:
		return
	var long := _dip[seat]
	_dip[seat] = -1.0
	_back[seat] = BACK
	_usual[seat] = lerpf(_usual[seat], clampf(long, 0.2, 1.4), 0.5)
	# A short splash does nearly nothing, and an oar left in the water drags.
	var force := smoothstep(0.12, FULL, long) * (1.0 if long < OVERLONG else 0.5)
	var boat := Crew.side(seat)
	var mate := Crew.partner(seat)
	speed[boat] += PULL * force
	yaw[boat] -= OAR[seat] * TURN * force
	_ago[seat] = 0.0
	_force[seat] = force
	if _ago[mate] < TOGETHER and _force[mate] > 0.0:
		var match_ := (1.0 - _ago[mate] / TOGETHER * 0.6) * minf(force, _force[mate])
		speed[boat] += SURGE * match_
		yaw[boat] *= 0.4
		_force[mate] = 0.0
		_force[seat] = 0.0
		if match_ > 0.45:
			streak[boat] += 1
			_splash[boat] = 1.0
			_badges(boat)
			hud.play("good", 0.8 + minf(streak[boat] * 0.04, 0.6) + boat * 0.1)
	else:
		hud.play("tap", 0.6)


func _badges(boat: int) -> void:
	for seat in Seats.COUNT:
		if Crew.side(seat) == boat and not crew.asleep(seat):
			seats.badge(seat, "x%d" % streak[boat] if streak[boat] > 1 else " ")


func advance(delta: float) -> void:
	if phase == LOBBY or crew.waits(delta):
		return
	_time += delta
	clock += delta
	if phase == SET:
		if clock >= READY:
			phase = ROW
			clock = 0.0
			hud.message.text = "Row"
			hud.play("open")
			for seat in Seats.COUNT:
				if crew.held[seat]:
					_dip[seat] = 0.0
		return
	if phase == ROW:
		for seat in Seats.COUNT:
			if crew.minded(seat):
				_think(seat, delta)
	elif clock >= SHOW:
		phase = LOBBY
		crew.finish_sides(winner, "By %d metres" % roundi(absf(along[0] - along[1])))
		return
	for seat in Seats.COUNT:
		_ago[seat] += delta
		if _ago[seat] >= TOGETHER and _ago[seat] - delta < TOGETHER and _force[seat] > 0.2:
			# Nobody answered this pull.
			_force[seat] = 0.0
			streak[Crew.side(seat)] = 0
			_badges(Crew.side(seat))
		if _back[seat] > 0.0:
			_back[seat] -= delta
		elif _dip[seat] >= 0.0:
			_dip[seat] += delta
	for boat in 2:
		_glide(boat, delta)
	if phase == ROW:
		_line()


func _glide(boat: int, delta: float) -> void:
	_splash[boat] = maxf(0.0, _splash[boat] - delta * 2.2)
	var drag := DRAG
	for seat in Seats.COUNT:
		if Crew.side(seat) == boat and _dip[seat] > OVERLONG:
			drag += 0.4
	speed[boat] *= maxf(0.0, 1.0 - drag * delta)
	yaw[boat] = clampf(yaw[boat] * maxf(0.0, 1.0 - 0.45 * delta), -1.1, 1.1)
	along[boat] += speed[boat] * cos(yaw[boat]) * delta
	drift[boat] += sin(yaw[boat]) * speed[boat] * 0.17 * delta
	if absf(drift[boat]) > 1.0:
		# Into the reeds: slower, and pushed straight again.
		drift[boat] = signf(drift[boat])
		yaw[boat] = -0.25 * signf(drift[boat])
		speed[boat] *= 0.45
		hud.play("hit", 0.7)
		hud.shake(5)


func _line() -> void:
	var home := [along[0] >= LENGTH, along[1] >= LENGTH]
	if not home[0] and not home[1] and clock < LONGEST:
		return
	if home[0] and home[1] or not home[0] and not home[1]:
		winner = -1 if is_equal_approx(along[0], along[1]) else 0 if along[0] > along[1] else 1
	else:
		winner = 0 if home[0] else 1
	phase = DONE
	clock = 0.0
	hud.message.text = "Home"
	hud.play("great")
	hud.buzz(50)
	for seat in Seats.COUNT:
		seats.badge(seat, " ")
		seats.light(seat, Crew.side(seat) == winner)
	if winner >= 0:
		hud.burst(_boat_at(winner), Ui.ACCENT, 36)


## A computer rows with its partner: it dips when the partner dips and pulls
## when the partner usually does. Of two computers one sets the pace.
func _think(seat: int, delta: float) -> void:
	_wait[seat] -= delta
	if _wait[seat] > 0.0 or _back[seat] > 0.0:
		return
	var mate := Crew.partner(seat)
	var leads := crew.minded(mate) and seat < mate
	var sway := lerpf(0.105, 0.04, _skill[seat])
	if crew.held[seat]:
		if clock >= _until[seat]:
			crew.act(seat, false)
			_wait[seat] = lerpf(0.352, 0.26, _skill[seat]) + _form[Crew.side(seat)] + absf(rng.randfn(0.0, 0.05)) if leads else 0.0
		return
	if leads or _time - _pressed_at[mate] > 2.2:
		# Nobody to follow.
		crew.act(seat, true)
		_until[seat] = clock + 0.62 + rng.randfn(0.0, 0.04)
	elif crew.held[mate]:
		var gone := _time - _pressed_at[mate]
		if gone < 0.12:
			return
		crew.act(seat, true)
		_until[seat] = clock + maxf(0.15, _usual[mate] - gone + rng.randfn(0.0, sway))


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	queue_redraw()


## The river of one boat: side 0 below, side 1 above.
func _river(boat: int) -> Rect2:
	var here := seats.field()
	var high := here.size.y / 2.0 - 34.0
	return Rect2(here.position.x, here.position.y if boat == 1 else here.end.y - high, here.size.x, high)


func _middle() -> float:
	return (along[0] + along[1]) / 2.0


const METRE := 17.0  # pixels


func _boat_at(boat: int) -> Vector2:
	var river := _river(boat)
	var off := clampf((along[boat] - _middle()) * METRE, -river.size.x * 0.36, river.size.x * 0.36)
	return river.get_center() + Vector2(off, drift[boat] * (river.size.y * 0.5 - 74.0))


func _draw() -> void:
	if phase == LOBBY:
		return
	for boat in 2:
		_draw_river(boat)
	_draw_course()
	for boat in 2:
		_draw_boat(boat)


## Reeds on both banks run past, so the speed can be seen.
func _draw_river(boat: int) -> void:
	var river := _river(boat)
	var lines := PackedVector2Array()
	var gap := 44.0
	var run := fposmod(_middle() * METRE, gap)
	for i in int(river.size.x / gap) + 1:
		var x := river.position.x + (i + 1) * gap - run
		if x > river.end.x:
			break
		var lean := 5.0 * sin(i * 2.3 + floorf(_middle() * METRE / gap) * 2.3)
		lines.append_array([Vector2(x, river.position.y), Vector2(x + lean, river.position.y + 20.0),
			Vector2(x, river.end.y), Vector2(x + lean, river.end.y - 20.0)])
	draw_multiline(lines, Color(0.6, 0.6, 0.6), 6.0)
	draw_line(river.position, Vector2(river.end.x, river.position.y), Color.WHITE, 5.0)
	draw_line(Vector2(river.position.x, river.end.y), river.end, Color.WHITE, 5.0)
	# Ripples, slower than the banks.
	for k in 6:
		var x := river.position.x + fposmod(k * 127.0 - _middle() * METRE, river.size.x)
		var y := river.position.y + river.size.y * (0.25 + 0.5 * fposmod(k * 0.37, 1.0))
		draw_line(Vector2(x, y), Vector2(minf(x + 34.0, river.end.x), y), Ui.DIM, 4.0)
	var line := river.get_center().x + (LENGTH - _middle()) * METRE
	if line < river.end.x and line > river.position.x:
		for k in 8:
			var high := river.size.y / 8.0
			draw_rect(Rect2(line + (12.0 if k % 2 else 0.0), river.position.y + k * high, 12.0, high), Ui.ACCENT)


## Between the rivers: how far both have come.
func _draw_course() -> void:
	var here := seats.field()
	var y := here.get_center().y
	var from := here.position.x + 30.0
	var to := here.end.x - 30.0
	draw_line(Vector2(from, y), Vector2(to, y), Ui.DIM, 6.0)
	draw_line(Vector2(to, y - 18.0), Vector2(to, y + 18.0), Ui.ACCENT, 10.0)
	for boat in 2:
		var x := lerpf(from, to, clampf(along[boat] / LENGTH, 0.0, 1.0))
		var up := 1.0 if boat == 0 else -1.0
		draw_primitive(PackedVector2Array([Vector2(x, y + up * 5.0), Vector2(x - 13.0, y + up * 25.0), Vector2(x + 13.0, y + up * 25.0)]),
			PackedColorArray([Color.WHITE]), PackedVector2Array())


func _draw_boat(boat: int) -> void:
	var here := _boat_at(boat)
	var turn := yaw[boat] * 0.6
	draw_set_transform(here, turn)
	if _splash[boat] > 0.0:
		# The surge of a pull together.
		var far := 1.0 - _splash[boat]
		for k in 3:
			var x := -96.0 - far * 90.0 - k * 22.0
			draw_line(Vector2(x, -26.0 + k * 9.0), Vector2(x, 26.0 - k * 9.0), Color(Ui.ACCENT, _splash[boat]), 9.0)
	for seat in Seats.COUNT:
		if Crew.side(seat) == boat:
			_draw_oar(seat)
	var hull := PackedVector2Array([Vector2(118, 0), Vector2(70, 32), Vector2(-74, 32), Vector2(-96, 0), Vector2(-74, -32), Vector2(70, -32)])
	draw_colored_polygon(hull, Color.WHITE)
	var inside := PackedVector2Array()
	for point in hull:
		inside.append(point * Vector2(0.9, 0.78))
	draw_colored_polygon(inside, Color.BLACK)
	for seat in Seats.COUNT:
		if Crew.side(seat) == boat:
			Seats.mark(self, seat, Vector2(_bench(seat) - _lean(seat) * 9.0, 0), 20.0, Ui.ACCENT if _splash[boat] > 0.5 else Color.WHITE)
	draw_set_transform(Vector2.ZERO)


func _bench(seat: int) -> float:
	return 36.0 if seat in [0, 1] else -36.0


## -1 reaching forward, 1 at the end of a pull.
func _lean(seat: int) -> float:
	if _dip[seat] >= 0.0:
		return -1.0 + minf(_dip[seat] / FULL, 1.0) * 0.5
	if _ago[seat] < 0.16:
		return lerpf(-0.5, 1.0, _ago[seat] / 0.16)
	return lerpf(1.0, -1.0, clampf((_ago[seat] - 0.16) / 0.3, 0.0, 1.0))


func _draw_oar(seat: int) -> void:
	var side: float = OAR[seat]
	var from := Vector2(_bench(seat), side * 26.0)
	var way := Vector2(-_lean(seat) * 0.75, side).normalized()
	var wet := _dip[seat] >= 0.0 and _back[seat] <= 0.0
	var tip := from + way * 66.0
	draw_line(from, tip, Color.WHITE, 7.0)
	draw_line(tip - way * 26.0, tip, Color.WHITE, 20.0 if wet else 9.0)
	if wet:
		Shapes.ring(self, tip, 20.0 + 7.0 * sin(_time * 12.0), 0.15, Color(0.7, 0.7, 0.7))
