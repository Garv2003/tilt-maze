extends Node2D
## Keep Them Up: juggling with two hands. Tap a side as its ball comes down. A
## hand held low throws high, which buys time. A hand held high throws low,
## which is worth more. More balls make every catch worth more too.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Shapes := preload("res://shared/shapes.gd")

const FIELD := Vector2(664, 980)
const HANDS := [132.0, 532.0]
const REACH := 540.0  # the highest a hand can catch
const GROUND := 900.0
const HIGHEST := 70.0  # top of the longest throw
const LOWEST := 410.0
const BALL := 34.0
const LATE := 42.0  # a ball may be this far past the ground line
const EARLY := 0.09  # a tap this long before the ball is in reach still counts
const SHUT := 0.42  # an empty tap closes the hand for this long
const DROPS := 3
const MOST := 5
const FORCED := [55.0, 105.0, 155.0]  # when a third, fourth and fifth ball must be taken
const STAR := 44.0

var rng := RandomNumberGenerator.new()
var hud := Hud.new()
var score := 0
var over := false
var time := 0.0
var drops := DROPS
## Each {at, by, hand, gift, last}: `by` is its speed, `hand` where it comes down.
var balls: Array[Dictionary] = []
var shut := PackedFloat32Array([0, 0])
var star := Vector2.ZERO  # zero when there is none
var streak := 0

var _hand_at := PackedVector2Array([Vector2(132, 850), Vector2(532, 850)])
var _push := PackedFloat32Array([0, 0])
var _wish := PackedFloat32Array([0, 0])  # a tap that came a little early
var _since := PackedFloat32Array([9, 9])  # since the last catch
var _serve_in := 0.0
var _gift_in := 0.0
var _star_in := 0.0
var _star_left := 0.0
var _signs: Array = []
var _ouch := 0.0
var _look := Vector2.ZERO
var _caught := 0
var _font: Font


func _ready() -> void:
	hud.setup(self, "keep_them_up", "KEEP THEM UP", "TAP A SIDE WHEN ITS BALL FALLS")
	Shapes.prepare(self)
	_font = hud.title.get_theme_font(&"font")
	restart()


func restart() -> void:
	score = 0
	over = false
	time = 0.0
	drops = DROPS
	balls.clear()
	shut.fill(0.0)
	_wish.fill(0.0)
	_since.fill(9.0)
	star = Vector2.ZERO
	streak = 0
	_caught = 0
	_serve_in = 2.0
	_gift_in = 16.0
	_star_in = 9.0
	_signs.clear()
	_ouch = 0.0
	_toss(0, false)
	hud.score(0)
	hud.show_hint("TAP A SIDE WHEN ITS BALL FALLS", 9999.0)
	refresh()


## How hard balls fall. This is the pace of the whole game.
func pull() -> float:
	return 640.0 * (1.0 + time / 110.0)


## Balls that must be in the air by now.
func wanted() -> int:
	var many := 2
	for when: float in FORCED:
		many += int(time >= when)
	return many


## Balls in play, without one that is only offered.
func count() -> int:
	var many := 0
	for ball in balls:
		many += int(not ball.gift)
	return many


## What a catch at the top of the reach, the middle or the ground is worth.
func worth(band: int) -> int:
	return (band + 1) * maxi(1, count() - 1)


## A new ball from the side, in a high slow curve.
func _toss(hand: int, gift: bool) -> void:
	var from := Vector2(-40.0 if hand == 0 else FIELD.x + 40.0, 420.0)
	balls.append({"at": from, "by": _curve(from, 120.0, hand), "hand": hand, "gift": gift, "last": from})
	hud.play("whoosh", 1.2)


## The speed that takes a ball over `top` and down into a hand.
func _curve(from: Vector2, top: float, hand: int) -> Vector2:
	var fall := pull()
	var up := sqrt(2.0 * fall * maxf(from.y - top, 10.0))
	var span := up / fall + sqrt(2.0 * (GROUND - minf(top, from.y - 10.0)) / fall)
	return Vector2((HANDS[hand] - from.x) / span, -up)


## Where a ball caught at this height is thrown to: caught low it goes high.
func top_for(height: float) -> float:
	return lerpf(LOWEST, HIGHEST, clampf((height - REACH) / (GROUND - REACH), 0.0, 1.0))


func tap(hand: int) -> void:
	if over:
		return
	var ball := _lowest(hand)
	if not ball.is_empty() and ball.at.y >= REACH and shut[hand] <= 0.0:
		_catch(ball)
		return
	if _since[hand] < 0.16:
		return  # a second tap by accident
	if shut[hand] <= 0.0 and not ball.is_empty() and ball.by.y > 0.0 and ball.at.y + ball.by.y * EARLY + pull() * EARLY * EARLY / 2.0 >= REACH:
		_wish[hand] = EARLY + 0.02
		return
	shut[hand] = SHUT
	hud.play("tick", 0.6)


## The ball that this hand has to take next.
func _lowest(hand: int) -> Dictionary:
	var found := {}
	for ball in balls:
		if ball.hand == hand and ball.by.y > 0.0 and (found.is_empty() or ball.at.y > found.at.y):
			found = ball
	return found


func _catch(ball: Dictionary) -> void:
	var hand: int = ball.hand
	var place: Vector2 = ball.at
	place.y = minf(place.y, GROUND)
	var band := clampi(int((GROUND - place.y) / (GROUND - REACH) * 3.0), 0, 2)
	if ball.gift:
		ball.gift = false
		hud.play("great", 1.1)
		hud.burst(to_screen(place), Ui.ACCENT, 20)
		hud.show_hint("%d balls: every catch is worth more" % count(), 4.0)
	streak += 1
	_caught += 1
	var got := worth(band)
	score += got
	hud.score(score)
	hud.play("tap" if band < 2 else "good", 0.8 + 0.12 * band + 0.02 * minf(streak % 20, 12))
	hud.buzz(8)
	if streak % 20 == 0:
		hud.play("great", 1.0)
		hud.show_hint("%d catches in a row" % streak, 2.5)
		hud.burst(to_screen(place), Color.WHITE, 16)
	elif _caught == 4:
		hud.show_hint("Catch higher up for more points", 6.0)
	_say(place + Vector2(0, -60), "+%d" % got)
	_hand_at[hand] = place
	_push[hand] = 1.0
	_wish[hand] = 0.0
	_since[hand] = 0.0
	ball.at = place
	ball.last = place
	ball.hand = 1 - hand
	ball.by = _curve(place, top_for(place.y), 1 - hand)


func _say(at: Vector2, text: String) -> void:
	if _signs.size() > 4:
		_signs.pop_front()
	_signs.append({"at": at, "text": text, "left": 0.6})


func advance(delta: float) -> void:
	if over:
		return
	time += delta
	_ouch = maxf(0.0, _ouch - delta)
	for i in range(_signs.size() - 1, -1, -1):
		_signs[i].left -= delta
		_signs[i].at.y -= 70.0 * delta
		if _signs[i].left <= 0.0:
			_signs.remove_at(i)
	_bring(delta)
	var fall := pull()
	for i in range(balls.size() - 1, -1, -1):
		var ball := balls[i]
		ball.last = ball.at
		ball.at += ball.by * delta + Vector2(0, fall * delta * delta / 2.0)
		ball.by.y += fall * delta
		if star != Vector2.ZERO and ball.at.distance_to(star) < STAR + BALL:
			_take_star()
		if ball.at.y > GROUND + LATE:
			balls.remove_at(i)
			if ball.gift:
				hud.play("tick", 0.6)
			else:
				_drop(ball.at)
				if over:
					return
	for hand in 2:
		shut[hand] = maxf(0.0, shut[hand] - delta)
		_push[hand] = maxf(0.0, _push[hand] - delta * 5.0)
		_since[hand] += delta
		var ball := _lowest(hand)
		if _wish[hand] > 0.0:
			_wish[hand] -= delta
			if not ball.is_empty() and ball.at.y >= REACH:
				_catch(ball)
				ball = {}
		# The open hand waits under its next ball.
		var x: float = HANDS[hand] if ball.is_empty() else ball.at.x + ball.by.x * 0.1
		_hand_at[hand] = _hand_at[hand].lerp(Vector2(clampf(x, HANDS[hand] - 60.0, HANDS[hand] + 60.0), 880.0 if shut[hand] <= 0.0 else 925.0), 1.0 - exp(-7.0 * delta))


func _bring(delta: float) -> void:
	_serve_in -= delta
	if _serve_in <= 0.0 and count() < wanted():
		_serve_in = 2.6
		if count() >= 2:
			hud.show_hint("Now %d balls" % (count() + 1), 4.0)
		for ball in balls:
			ball.gift = false
		if count() < wanted():
			_toss(_free_hand(), false)
	_gift_in -= delta
	if _gift_in <= 0.0:
		_gift_in = 15.0
		if balls.size() < MOST and count() >= wanted():
			_toss(_free_hand(), true)
			hud.show_hint("One more ball? Catch it or let it fall", 4.0)
	_star_in -= delta
	_star_left -= delta
	if star != Vector2.ZERO and _star_left <= 0.0:
		star = Vector2.ZERO
	if star == Vector2.ZERO and _star_in <= 0.0:
		star = Vector2(FIELD.x / 2.0, rng.randf_range(130.0, 430.0))
		_star_left = 8.0
		_star_in = 11.0


## The hand with less to do.
func _free_hand() -> int:
	var many := 0
	for ball in balls:
		many += 1 if ball.hand == 0 else -1
	return rng.randi_range(0, 1) if many == 0 else 1 if many > 0 else 0


func _take_star() -> void:
	var got := 5 * maxi(1, count() - 1)
	score += got
	hud.score(score)
	hud.play("great", 1.3)
	hud.burst(to_screen(star), Ui.ACCENT, 22)
	_say(star + Vector2(0, -30), "+%d" % got)
	star = Vector2.ZERO
	_star_in = rng.randf_range(4.0, 7.0)


func _drop(at: Vector2) -> void:
	drops -= 1
	streak = 0
	_ouch = 1.0
	_serve_in = maxf(_serve_in, 1.5)
	_gift_in = maxf(_gift_in, 9.0)
	hud.play("hit", 0.7)
	hud.shake(12)
	hud.buzz(40)
	hud.burst(to_screen(Vector2(at.x, GROUND + 20.0)), Color.WHITE, 18)
	if drops <= 0:
		over = true
		hud.finish(score)
		return
	hud.show_hint("Dropped! %s" % ("Two more and it is over" if drops == 2 else "One more and it is over"), 4.0)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			tap(0 if event.position.x < get_viewport_rect().size.x / 2.0 else 1)
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_LEFT, KEY_A, KEY_F]:
		tap(0)
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_RIGHT, KEY_D, KEY_J]:
		tap(1)
	elif event is InputEventKey:
		if event.is_action_pressed("ui_accept"):
			_either()
	elif event.is_action_pressed("ui_left"):
		tap(0)
	elif event.is_action_pressed("ui_right"):
		tap(1)
	elif event.is_action_pressed("ui_accept"):
		_either()


## One key for both hands takes whichever ball is lower.
func _either() -> void:
	var left := _lowest(0)
	var right := _lowest(1)
	tap(1 if left.is_empty() or not right.is_empty() and right.at.y > left.at.y else 0)


func _by() -> float:
	return hud.fit(FIELD).size.x / FIELD.x


func to_screen(at: Vector2) -> Vector2:
	return hud.fit(FIELD).position + at * _by()


func _draw() -> void:
	var by := _by()
	draw_set_transform(hud.fit(FIELD).position, 0.0, Vector2(by, by))
	var step := (GROUND - REACH) / 3.0
	# Three steps for each hand, with what a catch there is worth.
	for hand in 2:
		var out := -1.0 if hand == 0 else 1.0
		var ball := _lowest(hand)
		var now := -1
		if not ball.is_empty() and ball.at.y >= REACH:
			now = clampi(int((GROUND - ball.at.y) / step), 0, 2)
		for band in 3:
			var y := GROUND - step * (band + 0.5)
			var box := Rect2(HANDS[hand] - 112.0, y - step / 2.0 + 3.0, 224.0, step - 6.0)
			draw_rect(box, Color(0.3, 0.3, 0.3) if band == now else Color(0.11 + band * 0.02, 0.11 + band * 0.02, 0.11 + band * 0.02))
			draw_string(_font, Vector2(HANDS[hand] + out * 84.0 - 40.0, y + 12.0), str(worth(band)), HORIZONTAL_ALIGNMENT_CENTER, 80, 34, Color.WHITE if band == now else Color(0.62, 0.62, 0.62))
	draw_line(Vector2(0, GROUND + 38), Vector2(FIELD.x, GROUND + 38), Color(0.6, 0.6, 0.6), 6.0)
	_draw_person()
	if star != Vector2.ZERO and (_star_left > 2.0 or fmod(_star_left, 0.3) > 0.12):
		_draw_star(star, STAR + 4.0 * sin(time * 6.0))
	for ball in balls:
		var blur: Vector2 = ball.at - ball.by * 0.035
		Shapes.disc(self, blur, BALL * 0.8, Color(0.3, 0.3, 0.3))
	for ball in balls:
		Shapes.disc(self, ball.at, BALL + 5.0, Color.BLACK)
		if ball.gift:
			Shapes.ring(self, ball.at, BALL, 0.25, Ui.ACCENT)
			draw_rect(Rect2(ball.at - Vector2(15, 4), Vector2(30, 8)), Ui.ACCENT)
			draw_rect(Rect2(ball.at - Vector2(4, 15), Vector2(8, 30)), Ui.ACCENT)
		else:
			Shapes.disc(self, ball.at, BALL, Color.WHITE)
			var turn := Vector2.from_angle(ball.at.x * 0.03)
			draw_line(ball.at - turn * BALL * 0.9, ball.at + turn * BALL * 0.9, Color.BLACK, 6.0)
	for sign in _signs:
		var spot: Vector2 = sign.at - Vector2(60, 0)
		draw_string_outline(_font, spot, sign.text, HORIZONTAL_ALIGNMENT_CENTER, 120, 44, 12, Color.BLACK)
		draw_string(_font, spot, sign.text, HORIZONTAL_ALIGNMENT_CENTER, 120, 44, Ui.ACCENT)
	for i in DROPS:
		var spot := Vector2(FIELD.x - 24.0 - i * 44.0, 4.0)
		if i < drops:
			Shapes.disc(self, spot, 15.0, Color.WHITE)
		else:
			Shapes.ring(self, spot, 15.0, 0.2, Ui.DIM)
	draw_set_transform(Vector2.ZERO)


## The juggler watches the lowest ball.
func _draw_person() -> void:
	var head := Vector2(FIELD.x / 2.0, 748.0)
	var lowest := {}
	for ball in balls:
		if ball.by.y > 0.0 and (lowest.is_empty() or ball.at.y > lowest.at.y):
			lowest = ball
	if not lowest.is_empty():
		_look = _look.lerp((lowest.at - head).normalized() * 9.0, 0.2)
	Shapes.bar(self, Rect2(head.x - 62.0, head.y + 74.0, 124.0, 110.0), 34.0, Color.WHITE)
	for hand in 2:
		var side := -1.0 if hand == 0 else 1.0
		var palm := _hand_at[hand] + Vector2(0, BALL + 10.0 - _push[hand] * 34.0)
		draw_line(head + Vector2(side * 48.0, 100.0), palm, Color.WHITE, 20.0)
		if shut[hand] > 0.0:
			# A closed fist cannot catch.
			Shapes.disc(self, palm, 25.0, Color.BLACK)
			Shapes.disc(self, palm, 20.0, Ui.DIM)
		else:
			Shapes.bar(self, Rect2(palm.x - 50.0, palm.y - 15.0, 100.0, 30.0), 15.0, Color.BLACK)
			Shapes.bar(self, Rect2(palm.x - 45.0, palm.y - 10.0, 90.0, 20.0), 10.0, Ui.ACCENT)
			for end: float in [-37.0, 37.0]:
				Shapes.disc(self, palm + Vector2(end, -9.0), 9.0, Ui.ACCENT)
	Shapes.disc(self, head, 72.0, Color.BLACK)
	Shapes.disc(self, head, 65.0, Color.WHITE)
	for side: float in [-23.0, 23.0]:
		if _ouch > 0.0:
			draw_line(head + Vector2(side - 9, -14), head + Vector2(side + 9, -2), Color.BLACK, 6.0)
			draw_line(head + Vector2(side - 9, -2), head + Vector2(side + 9, -14), Color.BLACK, 6.0)
		else:
			Shapes.disc(self, head + Vector2(side, -8.0) + _look, 8.0, Color.BLACK)
	if _ouch > 0.0:
		Shapes.disc(self, head + Vector2(0, 30), 11.0, Color.BLACK)
	else:
		var wide := 14.0 + minf(streak, 20) * 0.6
		draw_arc(head + Vector2(0, 14), wide, 0.35, PI - 0.35, 10, Color.BLACK, 6.0)


func _draw_star(at: Vector2, size: float) -> void:
	var paint := PackedColorArray([Ui.ACCENT, Ui.ACCENT, Ui.ACCENT, Ui.ACCENT])
	for i in 5:
		var out := Vector2.UP.rotated(i * TAU / 5.0)
		var side := out.rotated(TAU / 10.0) * size * 0.45
		var other := out.rotated(-TAU / 10.0) * size * 0.45
		draw_primitive(PackedVector2Array([at, at + side, at + out * size, at + other]), paint, PackedVector2Array())
