extends Node2D
## Loose Orbit: a dot circles a ring. Tap to let go along the tangent and let
## the next ring catch it. Rings further up pay more, and so does leaving
## within the first lap. After that lap the ring closes in on you.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")

const FIELD := Vector2(660, 980)
const HOME := 770.0  # where the ring you are on comes to rest
const FLIGHT := 1050.0
const CATCH := 14.0  # rings pull the dot in from slightly outside
const CLOSED := 22.0  # a ring this small has shut
const WORTH: Array[int] = [1, 3, 5, 7, 9, 11]
const AHEAD := 6
const TRAIL := 14
const RESCUE_UNTIL := 8  # one early miss is taken back before this landing
const LESSONS := 4  # landings during which the target lights up

var rng := RandomNumberGenerator.new()
var score := 0
var landings := 0
var quick := 0  # first-lap releases in a row
var flying := false
var over := false
var rescued := false
## rings[0] is the one the dot is on, or the next target during a flight.
var rings: Array[Dictionary] = []  # {at, r, full, sway, rate, phase}
var pos := Vector2.ZERO
var angle := 0.0
var spin := 1.0
var lap := 0.0  # radians travelled on this ring

var hud := Hud.new()
var _vel := Vector2.ZERO
var _clock := 0.0
var _cam := 0.0
var _made := 0
var _lift := 0.0  # distance outside the ring, easing to nothing
var _left := {}  # the ring just released, fading away
var _left_age := 1.0
var _pop := 1.0  # seconds since landing
var _gain := ""
var _trail := PackedVector2Array()


func _ready() -> void:
	hud.setup(self, "loose_orbit", "LOOSE ORBIT", "TAP TO LET GO AT THE NEXT RING")
	restart()


func restart() -> void:
	rings.clear()
	score = 0
	landings = 0
	quick = 0
	flying = false
	over = false
	rescued = false
	_made = 0
	_clock = 0.0
	_cam = 0.0
	_lift = 0.0
	_left = {}
	_left_age = 1.0
	_pop = 1.0
	_gain = ""
	angle = PI * 0.75
	spin = 1.0
	lap = 0.0
	for i in AHEAD:
		_add_ring()
	pos = centre(0) + Vector2.from_angle(angle) * rings[0].r
	_trail.clear()
	hud.score(0)


func pace() -> float:
	return minf(235.0 + landings * 4.0, 365.0)


func _add_ring() -> void:
	var hard := clampf((_made - 3) / 36.0, 0.0, 1.0)
	var r := lerpf(104.0, 62.0, hard) * rng.randf_range(0.92, 1.08)
	var at := Vector2(FIELD.x * 0.5, HOME)
	if not rings.is_empty():
		var last: Dictionary = rings[-1]
		var side := 60.0 + r
		# Alternating sides leave a clear line past the next ring.
		var way := 1.0 if last.at.x < FIELD.x / 2.0 else -1.0
		if rng.randf() < 0.22:
			way = -way
		var shift := rng.randf_range(90.0, lerpf(190.0, 330.0, hard)) * way
		at.x = clampf(last.at.x + shift, side, FIELD.x - side)
		at.y = last.at.y - rng.randf_range(250.0, 290.0)
	var sways := _made > 12 and rng.randf() < 0.25 + hard * 0.4
	rings.append({
		"at": at, "r": r, "full": r,
		"sway": rng.randf_range(24.0, 30.0 + 45.0 * hard) if sways else 0.0,
		"rate": rng.randf_range(1.0, 1.6), "phase": rng.randf() * TAU,
	})
	_made += 1


func centre(index: int, ahead := 0.0) -> Vector2:
	return _centre_of(rings[index], ahead)


func _centre_of(ring: Dictionary, ahead := 0.0) -> Vector2:
	return ring.at + Vector2(sin(ring.phase + (_clock + ahead) * ring.rate) * ring.sway, 0)


func heading() -> Vector2:
	return Vector2.from_angle(angle + spin * PI / 2.0)


func outside(at: Vector2) -> bool:
	return at.x < -30.0 or at.x > FIELD.x + 30.0 or at.y < _cam - 60.0 or at.y > _cam + FIELD.y + 30.0


## How many rings ahead a release right now would land: 1 is the next ring,
## 0 is a miss.
func predict() -> int:
	var by := heading()
	var best := 0
	var nearest := INF
	for i in range(1, mini(rings.size(), 5)):
		# Where the ring will be by the time the dot gets level with it.
		var away := (centre(i) - pos).dot(by)
		away = (centre(i, away / FLIGHT) - pos).dot(by)
		if away <= 0.0 or away >= nearest:
			continue
		var off := absf((centre(i, away / FLIGHT) - pos).cross(by))
		if off <= rings[i].r + CATCH * 0.7 and not outside(pos + by * maxf(0.0, away - rings[i].r)):
			best = i
			nearest = away
	return best


func tap() -> void:
	if over or flying:
		return
	flying = true
	_vel = heading() * FLIGHT
	_left = rings.pop_front()
	_left_age = 0.0
	hud.play("whoosh", 1.1)
	hud.buzz(8)


func advance(delta: float) -> void:
	if over:
		return
	_clock += delta
	_left_age += delta
	_pop += delta
	if flying:
		var steps := ceili(FLIGHT * delta / 9.0)
		for i in steps:
			pos += _vel * delta / steps
			for index in rings.size():
				if pos.distance_to(centre(index)) <= rings[index].r + CATCH:
					_land(index)
					break
			if not flying:
				break
		if flying and outside(pos):
			if landings < RESCUE_UNTIL and not rescued:
				_take_back()
			else:
				_lose("")
	else:
		_orbit(delta)
	if not over and not rings.is_empty() and not flying:
		_cam = lerpf(_cam, rings[0].at.y - HOME, 1.0 - exp(-delta * 5.0))
	_trail.append(pos)
	if _trail.size() > TRAIL:
		_trail.remove_at(0)


func _orbit(delta: float) -> void:
	var ring: Dictionary = rings[0]
	var turn: float = pace() / ring.r * delta
	angle += spin * turn
	lap += turn
	_lift = maxf(0.0, _lift - 90.0 * delta)
	# The very first ring waits for as long as you like.
	if lap > TAU and landings > 0:
		ring.r -= minf(9.0 + landings * 0.5, 22.0) * delta
		if ring.r < CLOSED:
			_lose("RING CLOSED")
			return
	pos = centre(0) + Vector2.from_angle(angle) * (ring.r + _lift)


func _land(index: int) -> void:
	for i in index:
		rings.pop_front()
	var ring: Dictionary = rings[0]
	var arm := pos - centre(0)
	flying = false
	angle = arm.angle()
	_lift = maxf(0.0, arm.length() - ring.r)
	spin = 1.0 if arm.cross(_vel) >= 0.0 else -1.0
	var fast := lap <= TAU
	quick = quick + 1 if fast else 0
	var gain := WORTH[index] * (2 if fast else 1)
	score += gain
	landings += 1
	lap = 0.0
	_pop = 0.0
	_gain = "+%d" % gain
	hud.score(score)
	if index > 0:
		hud.play("great", 1.0 + index * 0.12)
		hud.burst(to_screen(pos), Ui.ACCENT, 14 + index * 8)
		hud.show_hint("SKIPPED %d" % index, 1.0)
		hud.shake(5)
	else:
		hud.play("good", 1.0 + mini(quick, 12) * 0.06)
		hud.burst(to_screen(pos), Color.WHITE, 6)
	hud.buzz(20 if index > 0 else 10)
	while rings.size() < AHEAD:
		_add_ring()


## Puts the dot back on the ring it just left.
func _take_back() -> void:
	rescued = true
	flying = false
	rings.push_front(_left)
	rings[0].r = rings[0].full
	_left = {}
	lap = 0.0
	_pop = 1.0
	pos = centre(0) + Vector2.from_angle(angle) * rings[0].r
	_trail.clear()
	hud.play("hit")
	hud.shake(5)
	hud.show_hint("MISSED! ONE MORE TRY", 2.0)


func _lose(why: String) -> void:
	over = true
	hud.shake(12)
	hud.finish(score, why if score <= Hud.Save.best("loose_orbit") else "")


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if Ui.is_tap(event):
		tap()


func to_screen(at: Vector2) -> Vector2:
	var field := hud.fit(FIELD)
	return field.position + (at - Vector2(0, _cam)) * field.size.x / FIELD.x


func _draw() -> void:
	var field := hud.fit(FIELD)
	var scale_by := field.size.x / FIELD.x
	draw_set_transform(field.position - Vector2(0, _cam * scale_by), 0.0, Vector2(scale_by, scale_by))
	var top := (150.0 - field.position.y) / scale_by + _cam
	var aimed := predict() if not flying and not over and landings < LESSONS else 0

	if _left_age < 0.3 and not _left.is_empty():
		var fade := 1.0 - _left_age / 0.3
		draw_circle(_centre_of(_left), _left.r + _left_age * 60.0, Color(1, 1, 1, fade * 0.5), false, 5.0, true)

	var first := 0 if flying else 1
	for i in range(first, rings.size()):
		var at := centre(i)
		var seen := clampf((at.y - top) / 130.0, 0.0, 1.0)
		if seen <= 0.0:
			continue
		var white := Color(1, 1, 1, seen)
		var lit := aimed == i
		if rings[i].sway > 0.0:
			var reach: float = rings[i].sway + rings[i].r
			draw_line(rings[i].at - Vector2(reach, 0), rings[i].at + Vector2(reach, 0), Color(Ui.DIM, seen), 3.0)
			draw_circle(at, rings[i].r, Color.BLACK)
		draw_circle(at, rings[i].r, white, false, 14.0 if lit else 7.0, true)
		_text(at, "+%d" % WORTH[i - first], 40 if i == first else 46, white if lit or i > first else Color(1, 1, 1, seen * 0.6))

	if not flying and not rings.is_empty():
		_draw_home()
	if not over:
		if not flying:
			_draw_aim()
		for i in range(1, _trail.size()):
			draw_line(_trail[i - 1], _trail[i], Color(Ui.ACCENT, 0.7 * i / _trail.size()), 16.0 * i / _trail.size())
	draw_circle(pos, 24.0, Color.BLACK, true, -1.0, true)
	draw_circle(pos, 18.0, Ui.ACCENT, true, -1.0, true)


## The ring you are on: the thick part is what is left of the double-score lap.
func _draw_home() -> void:
	var at := centre(0)
	var r: float = rings[0].r + maxf(0.0, 0.16 - _pop) * 70.0
	draw_circle(at, rings[0].full, Ui.DIM, false, 3.0, true)
	draw_circle(at, r, Color.WHITE, false, 6.0, true)
	var left := 1.0 - lap / TAU
	if left > 0.0 and landings > 0:
		draw_arc(at, r, angle, angle + spin * TAU * left, 48, Color.WHITE, 16.0, true)
	if _pop < 0.55:
		_text(at, _gain, 54, Color.WHITE)
	elif left > 0.0 and landings > 0:
		_text(at, "x2", 44, Color.WHITE)


## Dots along the way out. They get shorter as the run goes on.
func _draw_aim() -> void:
	var by := heading()
	for i in clampi(9 - landings / 3, 3, 9):
		draw_circle(pos + by * (42.0 + i * 26.0), 5.0 - i * 0.3, Color(Ui.ACCENT, 0.95 - i * 0.08))


func _text(at: Vector2, text: String, size: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(font, at + Vector2(-wide / 2.0, size * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
