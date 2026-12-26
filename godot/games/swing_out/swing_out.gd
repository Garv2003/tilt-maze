extends Node2D
## Swing Out: hold to grab a peg, let go to fly. Speed is kept from peg to peg.
## Holding on for a full loop pays a bonus, but every peg wears out in the hand.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Shapes := preload("res://shared/shapes.gd")

const FIELD := Vector2(660, 980)
const VOID := 960.0
const GRAVITY := 1500.0
const PUMP := 430.0  # push along the swing, so it never dies down
const MAX_SPEED := 1350.0
const REACH := 440.0
const ROPE := Vector2(140, 225)  # the line reels in or out to this range
const EYE := 215.0  # screen x of the player
const METRE := 60.0
const LOOP := 10
const NETS := 2  # falls that bounce back up
const SPENT := 6  # pegs kept behind the player
const AHEAD := 5
const TRAIL := 16

var rng := RandomNumberGenerator.new()
var pos := Vector2.ZERO
var vel := Vector2.ZERO
var pegs: Array[Dictionary] = []  # {at, life, full, number}
var peg := {}  # the one in the hand, or empty
var waiting := true  # hangs on the first peg until the first press
var over := false
var score := 0
var bonus := 0
var loops := 0  # on this grab
var total_loops := 0
var grabs := 0
var nets := NETS

var hud := Hud.new()
var _rope := 200.0
var _turned := 0.0
var _far := 0.0
var _was_holding := false
var _down := false
var _used_up := false  # the peg snapped, so a new press is needed
var _cam := Vector2.ZERO
var _made := 0
var _clock := 0.0
var _record := 0
var _pop := 1.0
var _pop_text := ""
var _shards := {}  # the peg that just broke
var _trail := PackedVector2Array()


func _ready() -> void:
	Shapes.prepare(self)
	hud.setup(self, "swing_out", "SWING OUT", "HOLD TO SWING, LET GO TO FLY")
	restart()


func restart() -> void:
	pegs.clear()
	_made = 0
	while pegs.size() < AHEAD + 1:
		_add_peg()
	peg = pegs[0]
	_rope = 210.0
	pos = peg.at + Vector2.from_angle(PI * 0.82) * _rope
	vel = Vector2.ZERO
	waiting = true
	over = false
	score = 0
	bonus = 0
	loops = 0
	total_loops = 0
	grabs = 0
	nets = NETS
	_used_up = false
	_turned = 0.0
	_far = 0.0
	_was_holding = false
	_down = false
	_clock = 0.0
	_pop = 1.0
	_shards = {}
	_cam = Vector2(pos.x - EYE + 90.0, 0)
	_record = Hud.Save.best("swing_out")
	_trail.clear()
	hud.score(0)


## 0 at the start, 1 once the run is as hard as it gets.
static func hardness(number: int) -> float:
	return clampf((number - 4) / 45.0, 0.0, 1.0)


## Gaps stay inside what one plain swing can cross.
func _add_peg() -> void:
	var hard := hardness(_made)
	var at := Vector2(330, 330)
	if not pegs.is_empty():
		var last: Vector2 = pegs[-1].at
		at.x = last.x + rng.randf_range(lerpf(260.0, 340.0, hard), lerpf(300.0, 440.0, hard))
		at.y = clampf(last.y + rng.randf_range(-1, 1) * lerpf(50.0, 130.0, hard), 270.0, 460.0)
	var life := lerpf(4.0, 1.6, hard)
	pegs.append({"at": at, "life": life, "full": life, "number": _made})
	_made += 1


## The peg a press would grab now: the nearest one, looking a little ahead.
func target() -> Dictionary:
	var best := {}
	var nearest := INF
	var look := pos + Vector2(70, 0) + vel * 0.1
	for item in pegs:
		if item.life <= 0.0 or pos.distance_to(item.at) > REACH:
			continue
		var away: float = look.distance_to(item.at)
		if away < nearest:
			nearest = away
			best = item
	return best


func advance(delta: float, hold: bool) -> void:
	if over:
		return
	_clock += delta
	_pop += delta
	if waiting:
		if hold:
			waiting = false
			hud.play("tap")
	elif not hold and peg.is_empty():
		_used_up = false
	elif hold and peg.is_empty() and not _used_up:
		_grab()
	elif not hold and not peg.is_empty():
		_release()

	for i in 3:
		_move(delta / 3.0)
	if not peg.is_empty():
		_wear(delta)

	_far = maxf(_far, pos.x - 330.0)
	var now := int(_far / METRE) + bonus
	if now != score:
		score = now
		hud.message.text = str(score)
		if _record > 0 and score > _record:
			_record = 0
			hud.show_hint("NEW BEST", 1.5)
			hud.play("great")
	while pegs[-1].at.x < pos.x + 1500.0:
		_add_peg()
	while pegs.size() > SPENT and pegs[1].at.x < pos.x - 700.0:
		pegs.pop_front()
	var ease := 1.0 - exp(-delta * 9.0)
	_cam.x = lerpf(_cam.x, pos.x - EYE + (90.0 if waiting else 0.0), ease)
	_cam.y = lerpf(_cam.y, minf(0.0, pos.y - 90.0), ease)
	_trail.append(pos)
	if _trail.size() > TRAIL:
		_trail.remove_at(0)
	if pos.y > VOID - 60.0 and nets > 0 and vel.y > 0.0:
		nets -= 1
		_used_up = false
		vel = Vector2(maxf(vel.x, 260.0), -1320.0)
		hud.play("good", 0.7)
		hud.buzz(30)
		hud.burst(to_screen(pos), Color.WHITE, 10)
		hud.show_hint("LAST NET" if nets == 1 else "NO MORE NETS", 1.6)
	elif pos.y > VOID:
		over = true
		hud.shake(14)
		hud.finish(score)


func _move(delta: float) -> void:
	vel.y += GRAVITY * delta
	if peg.is_empty():
		vel = vel.limit_length(MAX_SPEED)
		pos += vel * delta
		return
	var arm: Vector2 = pos - peg.at
	var along := arm.normalized().orthogonal()
	if vel.dot(along) < 0.0:
		along = -along
	var speed := vel.dot(along)
	if not waiting:
		speed = minf(speed + PUMP * delta, MAX_SPEED)
	_rope = move_toward(_rope, clampf(_rope, ROPE.x, ROPE.y), 330.0 * delta)
	var before := arm.angle()
	arm = (arm + along * speed * delta).normalized() * _rope
	pos = peg.at + arm
	# Turn the speed with the line so none is lost.
	vel = arm.normalized().orthogonal() * speed * signf(arm.normalized().orthogonal().dot(along))
	_turned += angle_difference(before, arm.angle())


func _grab() -> void:
	var found := target()
	if found.is_empty():
		return
	peg = found
	grabs += 1
	loops = 0
	_turned = 0.0
	var arm: Vector2 = pos - peg.at
	_rope = maxf(arm.length(), 40.0)
	# Most of the speed goes into the swing, whichever way the line pulls.
	var along := arm.normalized().orthogonal()
	var share := vel.dot(along)
	if absf(share) < 60.0 and along.x < 0.0:
		share = -60.0
	vel = along * signf(share) * lerpf(absf(share), vel.length(), 0.65)
	hud.play("tap", 1.0 + minf(vel.length() / 2500.0, 0.6))
	hud.buzz(10)


func _release() -> void:
	peg = {}
	hud.play("whoosh", 0.8 + vel.length() / 1500.0)


func _wear(delta: float) -> void:
	if absf(_turned) >= TAU * (loops + 1) and peg.number > 0:
		loops += 1
		total_loops += 1
		var gain := LOOP
		bonus += gain
		_pop = 0.0
		_pop_text = "Loop +%d" % gain if loops == 1 else "Loop %d  +%d" % [loops, gain]
		hud.play("great", 0.9 + loops * 0.12)
		hud.burst(to_screen(pos), Ui.ACCENT, 14)
		hud.buzz(20)
	if waiting or peg.number == 0:
		return
	peg.life -= delta
	if peg.life <= 0.0:
		_shards = peg
		hud.burst(to_screen(peg.at), Color.WHITE, 18)
		hud.play("hit")
		hud.show_hint("PEG SNAPPED", 1.2)
		hud.shake(6)
		peg = {}
		_used_up = true


func _process(delta: float) -> void:
	advance(minf(delta, 0.033), _down)
	refresh()


func refresh() -> void:
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_down = event.pressed
	elif event.is_action("ui_accept") and not event.is_echo():
		_down = event.is_pressed()


## A release during the pause menu is never seen, so start clean.
func _notification(what: int) -> void:
	if what == NOTIFICATION_UNPAUSED and not waiting:
		_down = Input.is_action_pressed("ui_accept") or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)


func to_screen(at: Vector2) -> Vector2:
	var field := hud.fit(FIELD)
	return field.position + (at - _cam) * field.size.x / FIELD.x


func _draw() -> void:
	var field := hud.fit(FIELD)
	var by := field.size.x / FIELD.x
	draw_set_transform(field.position - _cam * by, 0.0, Vector2(by, by))
	var left := _cam.x - field.position.x / by - 40.0
	var right := left + get_viewport_rect().size.x / by + 80.0

	# Teeth along the void, and a distance mark every ten.
	var x := floorf(left / 60.0) * 60.0
	while x < right:
		draw_colored_polygon(PackedVector2Array([Vector2(x, VOID + 26), Vector2(x + 30, VOID - 22), Vector2(x + 60, VOID + 26)]), Ui.DIM)
		x += 60.0
	for i in nets:
		draw_line(Vector2(left, VOID - 40 - i * 16), Vector2(right, VOID - 40 - i * 16), Color.WHITE, 5.0)
	var mark := maxi(1, ceili((left - 330.0) / METRE / 10.0))
	while 330.0 + mark * 10 * METRE < right:
		var line := 330.0 + mark * 10 * METRE
		draw_line(Vector2(line, 90), Vector2(line, VOID - 75), Ui.DIM, 3.0)
		_text(Vector2(line, 60), str(mark * 10), 30, Color(0.55, 0.55, 0.55))
		mark += 1

	var next := {} if not peg.is_empty() or over else target()
	for item in pegs:
		if item.at.x > left and item.at.x < right and item.life > 0.0:
			_draw_peg(item, item == next)
	if not peg.is_empty():
		draw_line(peg.at, pos, Color.WHITE, 5.0, true)
	elif not next.is_empty():
		var way: Vector2 = next.at - pos
		for i in range(1, 8):
			Shapes.disc(self, pos + way * i / 8.0, 4.0, Color(1, 1, 1, 0.55))
	for i in range(1, _trail.size()):
		draw_line(_trail[i - 1], _trail[i], Color(Ui.ACCENT, 0.65 * i / _trail.size()), 20.0 * i / _trail.size())
	Shapes.disc(self, pos, 26.0, Color.BLACK)
	Shapes.disc(self, pos, 20.0, Ui.ACCENT)
	if _pop < 0.9:
		_text(pos + Vector2(0, -50.0 - _pop * 60.0), _pop_text, 40, Color(1, 1, 1, minf(1.0, (0.9 - _pop) * 4.0)))


## The arc round a peg is how long it will still hold.
func _draw_peg(item: Dictionary, wanted: bool) -> void:
	Shapes.disc(self, item.at, 13.0, Color.WHITE)
	if item.number == 0:
		return
	var left: float = item.life / item.full
	Shapes.ring(self, item.at, 31.5, 0.1, Ui.DIM)
	draw_arc(item.at, 30.0, -PI / 2.0, -PI / 2.0 + TAU * left, 32, Color.WHITE, 9.0 if wanted or item == peg else 5.0, true)


func _text(at: Vector2, text: String, size: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(font, at + Vector2(-wide / 2.0, size * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
