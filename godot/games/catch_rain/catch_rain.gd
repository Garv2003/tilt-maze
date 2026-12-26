extends Node2D
## Catch the Rain: hot rocks fall on six tents. A tap in the sky opens an
## umbrella there, but only a moment later, so aim where the rock will be. Only
## three can be in use, and one that catches several rocks is worth far more.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Shapes := preload("res://shared/shapes.gd")

const FIELD := Vector2(664, 980)
const TENTS := 6
const FIRST := 57.0  # middle of the first tent
const APART := 110.0
const GROUND := 900.0
const TENT_HIGH := 62.0
const DELAY := 0.6  # from the tap to the open umbrella
const OPEN := 1.15
const REACH := 84.0
const STOCK := 3
const ROCK := 17.0
const BIG := 30.0
const HIGHEST := 150.0  # umbrellas open between the clouds
const LOWEST := 800.0  # and the tents
const HELP := 2  # waves that show where each rock will be

var rng := RandomNumberGenerator.new()
var hud := Hud.new()
var score := 0
var over := false
var time := 0.0
var wave := 1
var tents: Array[bool] = []
var rocks: Array[Dictionary] = []  # {at, by, fall, big, free}
var umbrellas: Array[Dictionary] = []  # {at, wait, left, caught}
var aim := Vector2(332, 400)
var show_aim := false

var _plan: Array = []  # rocks still to come: {when, from, by, big}
var _clock := 0.0  # of this wave
var _rest := 0.0
var _signs: Array = []
var _rise := PackedFloat32Array()  # a new tent goes up
var _no := 0.0
var _font: Font


func _ready() -> void:
	hud.setup(self, "catch_rain", "CATCH THE RAIN", "TAP WHERE THE ROCK WILL BE")
	Shapes.prepare(self)
	_font = hud.title.get_theme_font(&"font")
	restart()


func restart() -> void:
	score = 0
	over = false
	time = 0.0
	wave = 1
	tents.clear()
	_rise.clear()
	for i in TENTS:
		tents.append(true)
		_rise.append(1.0)
	rocks.clear()
	umbrellas.clear()
	_signs.clear()
	aim = Vector2(332, 400)
	_rest = 0.0
	_no = 0.0
	_make_wave()
	hud.score(0)
	hud.show_hint("TAP WHERE THE ROCK WILL BE", 9999.0)
	refresh()


func fall_speed() -> float:
	return 115.0 + wave * 27.0


static func tent_at(i: int) -> Vector2:
	return Vector2(FIRST + i * APART, GROUND)


## Later waves have more rocks, closer together. Some come in twos or threes
## whose ways cross, which is the moment to catch them all.
func _make_wave() -> void:
	_plan.clear()
	_clock = 0.0
	var left := 4 + wave * 2
	var when := 0.0
	var gap := maxf(0.36, 1.75 - wave * 0.18)
	while left > 0:
		var many := 1
		if wave >= 2 and rng.randf() < 0.42:
			many = 2 if wave < 4 or rng.randf() < 0.65 else 3
		many = mini(many, left)
		left -= many
		if many == 1:
			var from := Vector2(rng.randf_range(40.0, FIELD.x - 40.0), -40.0)
			var speed := fall_speed() * rng.randf_range(0.9, 1.15)
			var big := wave >= 3 and rng.randf() < 0.2
			_plan.append({"when": when, "from": from, "by": _towards(from, _goal(), speed), "big": big})
		else:
			_cross(when, many)
		when += gap * many * rng.randf_range(0.75, 1.25)
	_plan.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.when < b.when)


## Mostly at a tent that still stands.
func _goal() -> Vector2:
	var goal := rng.randi_range(0, TENTS - 1)
	if not tents[goal] and rng.randf() < 0.6:
		goal = rng.randi_range(0, TENTS - 1)
	return tent_at(goal) - Vector2(0, 30)


## Every rock falls at the given speed, however slanted its way is.
func _towards(from: Vector2, to: Vector2, speed: float) -> Vector2:
	return Vector2((to.x - from.x) / (to.y - from.y), 1.0) * speed


func _cross(when: float, many: int) -> void:
	var speed := fall_speed()
	var goals := [0, 1, 2, 3, 4, 5]
	var first := rng.randi_range(0, 2)
	var meet := Vector2(rng.randf_range(170.0, FIELD.x - 170.0), rng.randf_range(330.0, 560.0))
	for i in many:
		var goal: int = goals[(first + i * (4 - many) + i) % TENTS]
		var own := speed * (0.88 + 0.14 * i)
		var way := _towards(meet, tent_at(goal) - Vector2(0, 30), own)
		var ago := (meet.y + 40.0) / own
		var from := meet - way * ago
		# Nobody can see a rock that comes from outside.
		if from.x < 20.0 or from.x > FIELD.x - 20.0:
			from.x = clampf(from.x, 20.0, FIELD.x - 20.0)
			way = _towards(from, meet, own)
			way.x = clampf(way.x, -150.0, 150.0)
		_plan.append({"when": when + (meet.y + 40.0) / (speed * 0.88) - ago, "from": from, "by": way, "big": false})


func free_umbrellas() -> int:
	return STOCK - umbrellas.size()


func tap(at: Vector2) -> bool:
	if over:
		return false
	if umbrellas.size() >= STOCK:
		_no = 0.35
		hud.play("tick", 0.6)
		return false
	at = at.clamp(Vector2(20, HIGHEST), Vector2(FIELD.x - 20.0, LOWEST))
	umbrellas.append({"at": at, "wait": DELAY, "left": OPEN, "caught": 0})
	hud.play("tap", 1.0)
	hud.buzz()
	return true


func advance(delta: float, push := Vector2.ZERO) -> void:
	if over:
		return
	time += delta
	_no = maxf(0.0, _no - delta)
	if push != Vector2.ZERO:
		aim = (aim + push * delta).clamp(Vector2(20, HIGHEST), Vector2(FIELD.x - 20.0, LOWEST))
	for i in range(_signs.size() - 1, -1, -1):
		_signs[i].left -= delta
		_signs[i].at.y -= 50.0 * delta
		if _signs[i].left <= 0.0:
			_signs.remove_at(i)
	for i in TENTS:
		_rise[i] = minf(1.0, _rise[i] + delta * 2.5)
	if _rest > 0.0:
		_rest -= delta
		if _rest <= 0.0:
			_make_wave()
	else:
		_clock += delta
		while not _plan.is_empty() and _plan[0].when <= _clock:
			var next: Dictionary = _plan.pop_front()
			rocks.append({"at": next.from, "by": next.by, "fall": next.by.y, "big": next.big, "free": 0.0})
	for i in range(umbrellas.size() - 1, -1, -1):
		var one := umbrellas[i]
		if one.wait > 0.0:
			one.wait -= delta
			if one.wait <= 0.0:
				hud.play("whoosh", 1.3)
		else:
			one.left -= delta
			if one.left <= 0.0:
				umbrellas.remove_at(i)
	_move_rocks(delta)
	if not over and _rest <= 0.0 and _plan.is_empty() and rocks.is_empty():
		_wave_done()


func _move_rocks(delta: float) -> void:
	for i in range(rocks.size() - 1, -1, -1):
		var rock := rocks[i]
		rock.free = maxf(0.0, rock.free - delta)
		rock.by.y = move_toward(rock.by.y, rock.fall, 420.0 * delta)
		rock.at += rock.by * delta
		if rock.at.x < ROCK and rock.by.x < 0.0 or rock.at.x > FIELD.x - ROCK and rock.by.x > 0.0:
			rock.by.x = -rock.by.x
		var under := _umbrella_over(rock)
		if not under.is_empty():
			rocks.remove_at(i)
			_caught(rock, under)
		elif rock.at.y > GROUND - TENT_HIGH * 0.6:
			var hit := roundi((rock.at.x - FIRST) / APART)
			var on := hit >= 0 and hit < TENTS and tents[hit] and absf(rock.at.x - tent_at(hit).x) < 46.0
			if on or rock.at.y > GROUND - 8.0:
				rocks.remove_at(i)
				_land(rock, hit if on else -1)
				if over:
					return


func _umbrella_over(rock: Dictionary) -> Dictionary:
	if rock.free > 0.0:
		return {}
	var size := BIG if rock.big else ROCK
	for one in umbrellas:
		if one.wait <= 0.0 and rock.at.y < one.at.y + 26.0 and rock.at.distance_to(one.at) < reach(one) + size:
			return one
	return {}


func reach(one: Dictionary) -> float:
	return REACH * clampf((OPEN - one.left) / 0.1 + 0.4, 0.0, 1.0)


func _caught(rock: Dictionary, one: Dictionary) -> void:
	one.caught += 1
	var got: int = one.caught * 2 - 1 + (1 if rock.big else 0)
	score += got
	hud.score(score)
	hud.play("good" if one.caught < 3 else "great", 0.85 + 0.14 * minf(one.caught, 6))
	hud.buzz(12)
	hud.burst(to_screen(rock.at), Color.WHITE, 8)
	if one.caught > 1:
		hud.burst(to_screen(one.at), Ui.ACCENT, 6 * one.caught)
		if one.caught >= 3:
			hud.show_hint("%d with one umbrella" % one.caught, 3.0)
	_say(one.at + Vector2(0, -REACH + 14.0), "+%d" % got)
	if rock.big:
		# It breaks, and the pieces hop off to both sides.
		for side: float in [-1.0, 1.0]:
			rocks.append({"at": rock.at + Vector2(side * 14.0, -10.0), "by": Vector2(side * 105.0, -250.0), "fall": rock.fall, "big": false, "free": 0.4})
	if score > 3 and wave == 1 and hud.hint.text.begins_with("Tap where"):
		hud.show_hint("Several rocks with one umbrella: more points", 7.0)


func _land(rock: Dictionary, tent: int) -> void:
	if tent < 0:
		hud.play("tick", 0.5)
		return
	tents[tent] = false
	hud.play("hit", 0.75)
	hud.shake(12)
	hud.buzz(40)
	hud.burst(to_screen(rock.at), Color.WHITE, 24)
	var left := tents.count(true)
	if left == 0:
		over = true
		hud.finish(score)
		return
	hud.show_hint("%d tent%s left" % [left, "" if left == 1 else "s"], 3.0)


func _wave_done() -> void:
	var standing := tents.count(true)
	var got := standing * mini(wave, 5)
	score += got
	hud.score(score)
	for i in TENTS:
		if tents[i]:
			_say(tent_at(i) - Vector2(0, 80), "+%d" % mini(wave, 5))
	for i in TENTS:
		if not tents[i]:
			tents[i] = true
			_rise[i] = 0.0
			break
	wave += 1
	_rest = 1.5
	hud.play("great", 1.0)
	hud.show_hint("Wave %d%s" % [wave, ": big rocks break in two" if wave == 3 else ""], 4.0)


func _say(at: Vector2, text: String) -> void:
	for i in range(_signs.size() - 1, -1, -1):
		if absf(_signs[i].at.x - at.x) < 50.0 and absf(_signs[i].at.y - at.y) < 60.0:
			_signs.remove_at(i)
	_signs.append({"at": at, "text": text, "left": 0.8})


func _process(delta: float) -> void:
	var push := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down") * 640.0
	show_aim = show_aim or push != Vector2.ZERO
	advance(minf(delta, 0.033), push)
	refresh()


func refresh() -> void:
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			show_aim = false
			tap((event.position - hud.fit(FIELD).position) / _by())
	elif event.is_action_pressed("ui_accept"):
		show_aim = true
		tap(aim)


func _by() -> float:
	return hud.fit(FIELD).size.x / FIELD.x


func to_screen(at: Vector2) -> Vector2:
	return hud.fit(FIELD).position + at * _by()


func _draw() -> void:
	var by := _by()
	draw_set_transform(hud.fit(FIELD).position, 0.0, Vector2(by, by))
	draw_line(Vector2(-200, GROUND + 3), Vector2(FIELD.x + 200, GROUND + 3), Color(0.6, 0.6, 0.6), 6.0)
	for i in TENTS:
		_draw_tent(tent_at(i), tents[i], _rise[i])
	for one in umbrellas:
		_draw_umbrella(one)
	for rock in rocks:
		if rock.at.y < 40.0:
			continue
		var size := BIG if rock.big else ROCK
		var back: Vector2 = -rock.by.normalized()
		var side := back.orthogonal() * size * 0.8
		draw_primitive(PackedVector2Array([rock.at + side, rock.at - side, rock.at + back * size * 5.0]), PackedColorArray([Color(0.6, 0.6, 0.6), Color(0.6, 0.6, 0.6), Color(0.1, 0.1, 0.1)]), PackedVector2Array())
	for rock in rocks:
		var size := BIG if rock.big else ROCK
		Shapes.disc(self, rock.at, size, Color.WHITE)
		Shapes.disc(self, rock.at + Vector2(-0.25, 0.2) * size, size * 0.24, Color(0.4, 0.4, 0.4))
		Shapes.disc(self, rock.at + Vector2(0.3, -0.25) * size, size * 0.2, Color(0.4, 0.4, 0.4))
		if rock.big:
			draw_line(rock.at + Vector2(0, -size), rock.at + Vector2(-5, 0), Color.BLACK, 5.0)
			draw_line(rock.at + Vector2(-5, 0), rock.at + Vector2(4, size), Color.BLACK, 5.0)
		if wave <= HELP:
			var there: Vector2 = rock.at + rock.by * (DELAY + 0.12)
			if there.y < LOWEST:
				Shapes.ring(self, there, 22.0, 0.2, Color(0.55, 0.55, 0.55))
	# Clouds hide where a rock comes from until it is out.
	for i in 13:
		var spot := Vector2(-190.0 + i * 87.0, 4.0 + (i * 5 % 3) * 9.0 + sin(time * 0.7 + i * 2.0) * 3.0)
		Shapes.disc(self, spot, 47.0 + (i * 7 % 4) * 5.0, Color(0.24, 0.24, 0.24))
	for sign in _signs:
		var spot: Vector2 = sign.at - Vector2(60, 0)
		draw_string_outline(_font, spot, sign.text, HORIZONTAL_ALIGNMENT_CENTER, 120, 44, 12, Color.BLACK)
		draw_string(_font, spot, sign.text, HORIZONTAL_ALIGNMENT_CENTER, 120, 44, Ui.ACCENT)
	# Umbrellas ready to use.
	for i in STOCK:
		var spot := Vector2(FIELD.x / 2.0 + (i - 1) * 84.0 + sin(_no * 50.0) * _no * 20.0, 958.0)
		_canopy(spot, 27.0, Ui.ACCENT if i < free_umbrellas() else Color(0.27, 0.27, 0.27))
	if show_aim:
		for way: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(aim + way * 14.0, aim + way * 40.0, Ui.ACCENT, 7.0)
	draw_set_transform(Vector2.ZERO)


func _draw_tent(foot: Vector2, up: bool, rise: float) -> void:
	if not up:
		for side: float in [-1.0, 1.0]:
			draw_line(foot + Vector2(side * 34.0, 0), foot + Vector2(side * 10.0, -20), Color(0.5, 0.5, 0.5), 6.0)
		return
	var high := TENT_HIGH * rise
	var white := PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE])
	var black := PackedColorArray([Color.BLACK, Color.BLACK, Color.BLACK])
	draw_primitive(PackedVector2Array([foot + Vector2(-46, 0), foot + Vector2(0, -high), foot + Vector2(46, 0)]), white, PackedVector2Array())
	draw_primitive(PackedVector2Array([foot + Vector2(-15, 0), foot + Vector2(0, -high * 0.66), foot + Vector2(15, 0)]), black, PackedVector2Array())
	draw_line(foot + Vector2(0, -high), foot + Vector2(-7, -high - 12), Color.WHITE, 4.0)
	draw_line(foot + Vector2(0, -high), foot + Vector2(7, -high - 12), Color.WHITE, 4.0)


func _draw_umbrella(one: Dictionary) -> void:
	if one.wait > 0.0:
		# Still closed: the ring shows how wide it will be, the disc fills up.
		var part: float = 1.0 - one.wait / DELAY
		Shapes.ring(self, one.at, REACH, 0.05, Ui.ACCENT)
		draw_line(one.at + Vector2(0, -34), one.at + Vector2(0, 36), Ui.ACCENT, 5.0)
		var wide := 7.0 + part * 14.0
		draw_primitive(PackedVector2Array([one.at + Vector2(0, -44), one.at + Vector2(wide, 14), one.at + Vector2(-wide, 14)]), PackedColorArray([Ui.ACCENT, Ui.ACCENT, Ui.ACCENT]), PackedVector2Array())
		return
	var size := reach(one)
	if one.left < 0.12:
		size *= one.left / 0.12
	_canopy(one.at, size, Ui.ACCENT)


## Half a disc with a wavy edge, two ribs and a hooked stick.
func _canopy(at: Vector2, size: float, color: Color) -> void:
	var paint := PackedColorArray([color, color, color, color])
	for i in 5:
		var a := PI + i * PI / 5.0
		draw_primitive(PackedVector2Array([at, at + Vector2.from_angle(a) * size, at + Vector2.from_angle(a + PI / 10.0) * size, at + Vector2.from_angle(a + PI / 5.0) * size]), paint, PackedVector2Array())
	for i in 3:
		Shapes.disc(self, at + Vector2((i - 1) * size * 0.66, size * 0.12), size * 0.31, Color.BLACK)
	for side: float in [-1.0, 1.0]:
		draw_line(at + Vector2(side * size * 0.33, -size * 0.12), at + Vector2(0, -size * 0.96), Color.BLACK, maxf(2.0, size * 0.05))
	draw_line(at + Vector2(0, -size * 0.2), at + Vector2(0, size * 0.55), color, maxf(3.0, size * 0.08))
	draw_line(at + Vector2(0, size * 0.55), at + Vector2(size * 0.18, size * 0.55), color, maxf(3.0, size * 0.08))
