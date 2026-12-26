extends Node2D
## Soft Landing: drift down onto a pad. Hold a side of the screen to push that
## way, both sides to brake. After each landing the pad opens and you fall on.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Shapes := preload("res://shared/shapes.gd")
const Hud := preload("res://shared/hud.gd")
const Save := preload("res://shared/save.gd")

const WIDE := 10.0
const VIEW := 14.4
const LOOK := 3.6  # the craft is drawn this far below the top
const DROP := 12.0  # from one floor to the next
const BODY := 0.42
const FEET := 0.5
const SIDE := 5.0  # push of one engine
const LIFT := 1.5
const BRAKE := 7.2
const BURN_SIDE := 5.0  # fuel a second
const BURN_BOTH := 13.0
const FULL := 100.0
const SOFT := 1.5  # landing slower than this pays extra
const SAFE := 3.0
const HARD := 4.8  # above SAFE it costs fuel, above this it ends the run
const REST := 0.5
const NARROW := 5
const REACH := 0.85

var rng := RandomNumberGenerator.new()
var hud := Hud.new()
var at := Vector2(5, 0)
var speed := Vector2.ZERO
var fuel := FULL
var score := 0
var landed := 0
var streak := 0  # soft landings in a row
var ended := false
var push := [false, false]
var floors: Array[Dictionary] = []  # {y, wide, narrow, cans, rock, teeth}

var why := ""  # how the run ended
var _made := 0
var _rest := 0.0
var _hold := {}
var _time := 0.0
var _puffs: Array = []  # [place, way, time]
var _puff := 0.0
var _warned := false
var _marks: Array = []  # [place, text, time]
var _font: Font


func _ready() -> void:
	Shapes.prepare(self)
	hud.setup(self, "soft_landing", "Soft Landing", "Hold a side to go there, both to brake")
	_font = hud.title.get_theme_font(&"font")
	restart()


func restart() -> void:
	at = Vector2(5, 1.8)
	speed = Vector2(0, 1.0)
	fuel = FULL
	score = 0
	landed = 0
	streak = 0
	ended = false
	push = [false, false]
	floors.clear()
	_made = 0
	_rest = 0.0
	_time = 0.0
	_hold.clear()
	_puffs.clear()
	_marks.clear()
	_warned = false
	for i in 3:
		_add_floor()
	hud.score(0)
	hud.show_hint("Hold a side to go there, both to brake", 9999.0)
	queue_redraw()


func pull() -> float:
	return minf(2.0 + landed * 0.12, 4.4)


func _add_floor() -> void:
	var y := (_made + 1) * DROP
	var wide := maxf(4.4 - _made * 0.22, 1.4)
	var narrow := maxf(1.7 - _made * 0.045, 0.95)
	# The two pads lie at opposite sides, so one has to choose early.
	var left := rng.randf() < 0.5
	var a := rng.randf_range(0.3, 9.7 - wide - narrow - 1.2)
	var b := rng.randf_range(a + wide + 1.0, 9.8 - narrow)
	var big := Vector2(a, a + wide)
	var small := Vector2(b, b + narrow)
	if left:
		big = Vector2(WIDE - big.y, WIDE - big.x)
		small = Vector2(WIDE - small.y, WIDE - small.x)
	var cans: Array[Vector2] = []
	if _made > 0 and (_made < 7 or _made % 2 == 0):
		cans.append(Vector2(rng.randf_range(1.2, 8.8), y - rng.randf_range(5.5, 8.5)))
	var rock := {}
	if _made >= 3 and _made % 2 == 1:
		rock = {"x": rng.randf_range(1.0, 9.0), "y": y - rng.randf_range(4.0, 6.0), "way": (1.0 if rng.randf() < 0.5 else -1.0) * minf(1.2 + _made * 0.06, 2.6), "hit": false}
	var teeth := PackedFloat32Array()
	for i in 21:
		teeth.append(rng.randf_range(0.25, 0.8) if i % 2 == 1 else 0.0)
	# All the rock of a floor is one picture, in units from its left end.
	var points := PackedVector2Array()
	var corners := PackedInt32Array()
	for i in 20:
		var x := i * 0.5
		if on_pad(big, x + 0.25) or on_pad(small, x + 0.25):
			continue
		var first := points.size()
		points.append_array([Vector2(x, 0.8), Vector2(x, teeth[i] * 0.6 + 0.15), Vector2(x + 0.25, 0), Vector2(x + 0.5, teeth[i + 1] * 0.6 + 0.15), Vector2(x + 0.5, 0.8)])
		for corner in [0, 1, 2, 0, 2, 3, 0, 3, 4]:
			corners.append(first + corner)
	floors.append({"points": points, "corners": corners, "y": y, "wide": big, "narrow": small, "cans": cans, "rock": rock, "open": -1.0})
	_made += 1


func advance(delta: float) -> void:
	if ended:
		return
	_time += delta
	for i in range(_puffs.size() - 1, -1, -1):
		_puffs[i][2] += delta
		_puffs[i][0] += _puffs[i][1] * delta
		if _puffs[i][2] > 0.35:
			_puffs.remove_at(i)
	for i in range(_marks.size() - 1, -1, -1):
		_marks[i][2] += delta
		if _marks[i][2] > 1.1:
			_marks.remove_at(i)
	for item in floors:
		if item.open >= 0.0:
			item.open += delta
		if not item.rock.is_empty():
			item.rock.x += item.rock.way * delta
			if item.rock.x < 0.6 or item.rock.x > WIDE - 0.6:
				item.rock.way = absf(item.rock.way) * (1.0 if item.rock.x < 0.6 else -1.0)
	if _rest > 0.0:
		_rest -= delta
		if _rest <= 0.0:
			_fall_on()
		return
	_fly(delta)


func _fly(delta: float) -> void:
	var left: bool = push[0] and fuel > 0.0
	var right: bool = push[1] and fuel > 0.0
	var force := Vector2(0, pull())
	if left and right:
		force.y -= BRAKE
		force.x -= speed.x * 1.6
		fuel -= BURN_BOTH * delta
	elif left or right:
		force += Vector2(-SIDE if left else SIDE, -LIFT)
		fuel -= BURN_SIDE * delta
	fuel = maxf(fuel, 0.0)
	speed += force * delta
	speed.x *= 1.0 - 0.25 * delta
	# No flying back up: this is a way down.
	speed.y = clampf(speed.y, -0.8 if force.y < 0.0 and speed.y > -0.9 else -3.0, 9.0)
	at += speed * delta
	if at.x < BODY or at.x > WIDE - BODY:
		at.x = clampf(at.x, BODY, WIDE - BODY)
		speed.x *= -0.4
		hud.play("tick", 0.7)
	if left or right:
		_puff -= delta
		if _puff <= 0.0:
			_puff = 0.045
			if left:
				_puffs.append([at + Vector2(0.4, 0.35), Vector2(1.2 if right else 3.5, 4.0) + speed * 0.5, 0.0])
			if right:
				_puffs.append([at + Vector2(-0.4, 0.35), Vector2(-1.2 if left else -3.5, 4.0) + speed * 0.5, 0.0])
	if fuel < 22.0 and not _warned:
		_warned = true
		hud.play("hit", 0.7)
		hud.show_hint("Low fuel! Narrow pads fill you up", 4.0)
	elif fuel > 40.0:
		_warned = false
	var item := floors[0]
	for i in range(item.cans.size() - 1, -1, -1):
		if at.distance_to(item.cans[i]) < REACH:
			_gain(20.0)
			score += 1
			hud.score(score)
			hud.play("good", 1.3)
			hud.burst(_at(item.cans[i]), Ui.ACCENT, 10)
			_marks.append([item.cans[i], "Fuel", 0.0])
			item.cans.remove_at(i)
	if not item.rock.is_empty() and not item.rock.hit:
		var by := at - Vector2(item.rock.x, item.rock.y)
		if by.length() < BODY + 0.5:
			item.rock.hit = true
			speed = by.normalized() * 2.4
			fuel = maxf(0.0, fuel - 12.0)
			hud.play("hit")
			hud.shake(8.0)
			hud.buzz(25)
			_marks.append([at, "Bump!", 0.0])
	if at.y + FEET >= item.y:
		_touch(item)


func _gain(amount: float) -> void:
	fuel = minf(FULL, fuel + amount)


func on_pad(pad: Vector2, x: float) -> bool:
	return x > pad.x - 0.15 and x < pad.y + 0.15


func _touch(item: Dictionary) -> void:
	at.y = item.y - FEET
	var narrow := on_pad(item.narrow, at.x)
	var hard := speed.y
	var pad := narrow or on_pad(item.wide, at.x)
	if not pad and hard <= SAFE and fuel > 0.0:
		# Slow enough to bounce off the rocks, for the price of some fuel.
		fuel = maxf(0.0, fuel - 25.0)
		streak = 0
		speed = Vector2((-2.0 if at.x > (item.wide.x + item.wide.y) / 2.0 else 2.0), -2.8)
		at.y -= 0.02
		hud.play("hit")
		hud.shake(8.0)
		hud.buzz(30)
		hud.burst(_at(at + Vector2(0, FEET)), Color.WHITE, 12)
		_marks.append([at - Vector2(0, 0.9), "Rocks! -25 fuel", 0.0])
		return
	if not pad or hard > HARD:
		ended = true
		why = "No fuel" if fuel <= 0.0 else ("Too fast" if hard > HARD else "Missed the pad")
		speed = Vector2.ZERO
		hud.shake(16.0)
		hud.burst(_at(at), Color.WHITE, 40)
		hud.finish(score, "" if score > Save.best("soft_landing") else why)
		return
	landed += 1
	var got := NARROW if narrow else 1
	var word := "+%d" % got
	if hard < SOFT:
		streak += 1
		got += mini(streak, 5)
		word = "Soft! +%d" % got
	else:
		streak = 0
	if hard > SAFE:
		fuel = maxf(0.0, fuel - 20.0)
		word = "Ouch! +%d" % got
		hud.shake(9.0)
		hud.play("hit")
	elif narrow:
		hud.play("great", 1.0 + 0.06 * streak)
	else:
		hud.play("good", 0.9 + 0.08 * streak)
	_gain(maxf(FULL - landed * 5.0, 40.0) if narrow else 10.0)
	score += got
	hud.score(score)
	hud.buzz(15)
	hud.burst(_at(at + Vector2(0, FEET)), Ui.ACCENT if narrow else Color.WHITE, 18 if narrow else 8)
	_marks.append([at - Vector2(0, 0.9), word, 0.0])
	speed = Vector2.ZERO
	_rest = REST
	if landed == 1:
		hud.show_hint("Narrow pads pay five and refuel", 7.0)
	elif landed == 3:
		hud.show_hint("Land very softly for more", 6.0)


func _fall_on() -> void:
	floors[0].open = 0.0
	hud.play("whoosh", 0.9)
	speed = Vector2(0, 1.0)
	at.y = floors[0].y + 0.2
	floors.append(floors.pop_front())  # drawn until it is out of sight
	_past = floors.pop_back()
	_add_floor()


var _past := {}


## How far there is to fall, for bots.
func height() -> float:
	return floors[0].y - FEET - at.y


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_hold[event.index] = int(event.position.x > get_viewport_rect().size.x / 2.0)
		else:
			_hold.erase(event.index)
		for side in 2:
			push[side] = _hold.values().has(side)
		return
	for way in [["ui_left", [0]], ["ui_right", [1]], ["ui_up", [0, 1]], ["ui_down", [0, 1]], ["ui_accept", [0, 1]]]:
		if event.is_action_pressed(way[0]) or event.is_action_released(way[0]):
			for side in way[1]:
				push[side] = event.is_action_pressed(way[0])


func _box() -> Rect2:
	return hud.fit(Vector2(WIDE, VIEW))


func _at(place: Vector2) -> Vector2:
	var box := _box()
	return box.position + (place - Vector2(0, at.y - LOOK)) * box.size.x / WIDE


func _draw() -> void:
	var box := _box()
	var unit := box.size.x / WIDE
	var low := at.y - LOOK + VIEW
	draw_rect(Rect2(box.position.x - 5.0, box.position.y, 4.0, box.size.y), Ui.DIM)
	draw_rect(Rect2(box.end.x + 1.0, box.position.y, 4.0, box.size.y), Ui.DIM)
	# Notches on the walls make the speed visible.
	var notch := ceilf(at.y - LOOK)
	while notch < low:
		var y := _at(Vector2(0, notch)).y
		draw_rect(Rect2(box.position.x, y, unit * 0.18, 4.0), Ui.DIM)
		draw_rect(Rect2(box.end.x - unit * 0.18, y, unit * 0.18, 4.0), Ui.DIM)
		notch += 1.0
	if not _past.is_empty() and _past.y > at.y - LOOK:
		_draw_floor(_past, unit, clampf(_past.open * 5.0, 0.0, 1.0))
	for item in floors:
		if item.y < low:
			_draw_floor(item, unit, 0.0)
	for item in floors:
		for can: Vector2 in item.cans:
			if can.y < low and can.y > at.y - LOOK + 0.8:
				var place := _at(can)
				Shapes.bar(self, Rect2(place - Vector2(0.28, 0.36) * unit, Vector2(0.56, 0.72) * unit), unit * 0.1, Ui.ACCENT)
				draw_rect(Rect2(place - Vector2(0.05, 0.17) * unit, Vector2(0.1, 0.34) * unit), Color.BLACK)
				draw_rect(Rect2(place - Vector2(0.17, 0.05) * unit, Vector2(0.34, 0.1) * unit), Color.BLACK)
		if not item.rock.is_empty() and item.rock.y < low:
			var place := _at(Vector2(item.rock.x, item.rock.y))
			var points := PackedVector2Array()
			for i in 7:
				points.append(place + Vector2.from_angle(TAU * i / 7.0 + _time * item.rock.way * 0.6) * unit * (0.56 if i % 2 == 0 else 0.42))
			draw_colored_polygon(points, Color(0.62, 0.62, 0.62))
	for puff in _puffs:
		var part: float = 1.0 - puff[2] / 0.35
		Shapes.disc(self, _at(puff[0]), unit * 0.17 * part + 1.0, Color(part, part, part))
	if not ended:
		_draw_craft(_at(at), unit)
	for mark in _marks:
		if mark[0].y < at.y - LOOK + 1.4:
			continue
		_write(_at(mark[0]) - Vector2(0, mark[2] * 40.0), mark[1], 30)
	_draw_fuel(box)


func _write(place: Vector2, text: String, size: int) -> void:
	var wide := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x := clampf(place.x - wide / 2.0, 20.0, get_viewport_rect().size.x - wide - 20.0)
	draw_string_outline(_font, Vector2(x, place.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 10, Color.BLACK)
	draw_string(_font, Vector2(x, place.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color.WHITE)


## Teeth of rock with the pads between them; `part` is how far the pads opened.
func _draw_floor(item: Dictionary, unit: float, part: float) -> void:
	var left := _at(Vector2(0, item.y))
	draw_set_transform(left, 0.0, Vector2.ONE * unit)
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), item.corners, item.points, [Color(0.42, 0.42, 0.42)])
	draw_set_transform(Vector2.ZERO)
	for narrow in 2:
		var pad: Vector2 = item.narrow if narrow == 1 else item.wide
		var ink := Ui.ACCENT if narrow == 1 else Color.WHITE
		var half := (pad.y - pad.x) / 2.0 * (1.0 - part)
		for side in 2:
			var from := pad.x if side == 0 else pad.y - half
			if half > 0.02:
				draw_rect(Rect2(left + Vector2(from, 0) * unit, Vector2(half, 0.26) * unit), ink)
		if part == 0.0:
			var middle := left + Vector2((pad.x + pad.y) / 2.0, 0.85) * unit
			_write(middle + Vector2(0, 10), "x5" if narrow == 1 else "x1", 28)


func _draw_craft(place: Vector2, unit: float) -> void:
	var lean := clampf(speed.x * 0.05, -0.3, 0.3)
	draw_set_transform(place, lean, Vector2.ONE * unit)
	for side in [-1.0, 1.0]:
		draw_line(Vector2(side * 0.22, 0.1), Vector2(side * 0.46, 0.48), Color.WHITE, 0.09)
		draw_line(Vector2(side * 0.32, 0.48), Vector2(side * 0.6, 0.48), Color.WHITE, 0.09)
	draw_set_transform(place, lean)
	Shapes.disc(self, Vector2(0, -0.05) * unit, unit * BODY, Ui.ACCENT)
	Shapes.disc(self, Vector2(0, -0.12) * unit, unit * 0.2, Color.BLACK)
	draw_set_transform(Vector2.ZERO)
	if _rest > 0.0:
		return
	# A tail below shows the speed. Too fast for a landing, it becomes arrows.
	var fast := speed.y > SAFE
	var count := clampi(int(speed.y * 1.1), 0, 8)
	for i in count:
		var y := place.y + (0.85 + i * 0.27) * unit
		if fast:
			draw_polyline(PackedVector2Array([Vector2(place.x - unit * 0.17, y), Vector2(place.x, y + unit * 0.15), Vector2(place.x + unit * 0.17, y)]), Color.WHITE, 5.0)
		else:
			draw_rect(Rect2(place.x - 3.0, y, 6.0, unit * 0.13), Color(0.7, 0.7, 0.7))


func _draw_fuel(box: Rect2) -> void:
	var bar := Rect2(box.position.x + 70.0, box.position.y - 4.0, box.size.x - 80.0, 22.0)
	draw_rect(bar.grow(8.0), Color.BLACK)
	draw_rect(bar, Ui.DIM, false, 3.0)
	var low := fuel < 22.0 and int(_time * 5.0) % 2 == 0
	draw_rect(Rect2(bar.position + Vector2(4, 4), Vector2((bar.size.x - 8.0) * fuel / FULL, bar.size.y - 8.0)), Color.WHITE if low else Ui.ACCENT)
	draw_string(_font, bar.position + Vector2(-72, 20), "Fuel", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color.WHITE)
