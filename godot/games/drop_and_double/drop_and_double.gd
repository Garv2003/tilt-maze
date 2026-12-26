extends Node2D
## Drop and Double: let numbered balls fall into a jar. Two equal ones that
## touch join into the double, which shoves its neighbours about.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Shapes := preload("res://shared/shapes.gd")
const Hud := preload("res://shared/hud.gd")
const Jar := preload("res://games/drop_and_double/jar.gd")

const LINE := 2.5  # balls at rest must stay below this height
const HAND := 1.58  # where the ball in hand hangs
const RELOAD := 0.45
const LIMIT := 2.0  # seconds the jar may stay above the line
const LINK := 1.1  # joins this soon after each other make a chain
const CHANCES := [10, 8, 5, 3]  # how often 2, 4, 8 and 16 come
const KEYS := 9.0  # how fast the arrow keys move the hand

var rng := RandomNumberGenerator.new()
var hud := Hud.new()
var jar := Jar.new()
var score := 0
var hand := 5.0  # where the ball in hand hangs, from 0 to WIDE
var ball := 1  # in hand
var next := 1
var wait := 0.0  # until the next ball is in hand
var chain := 0
var over := 0.0  # how long the jar has been too full
var ended := false
var largest := 1
var drops := 0

var _link := 0.0
var _quiet := 0.0
var _owed := 0.0
var _finger := -1
var _flash: Array = []  # [place, power, time]
var _font: Font
var _names: Array[TextLine] = []


func _ready() -> void:
	Shapes.prepare(self)
	hud.setup(self, "drop_and_double", "Drop and Double", "Slide, then let go to drop")
	_font = hud.title.get_theme_font(&"font")
	restart()


func restart() -> void:
	jar = Jar.new()
	score = 0
	hand = Jar.WIDE / 2.0
	ball = _pick()
	next = _pick()
	wait = 0.0
	chain = 0
	over = 0.0
	ended = false
	largest = 1
	drops = 0
	_link = 0.0
	_owed = 0.0
	_finger = -1
	_flash.clear()
	hud.score(0)
	hud.show_hint("Slide, then let go to drop", 9999.0)
	queue_redraw()


func _pick() -> int:
	var left := rng.randi_range(0, 25)
	for i in 4:
		left -= CHANCES[i]
		if left < 0:
			return i + 1
	return 1


func can_drop() -> bool:
	return wait <= 0.0 and not ended and jar.count() < Jar.MOST


func aim(x: float) -> void:
	var wide: float = Jar.RADIUS[ball]
	hand = clampf(x, wide, Jar.WIDE - wide)


func drop() -> void:
	if not can_drop():
		return
	aim(hand)
	jar.add(Vector2(hand, HAND), ball)
	drops += 1
	ball = next
	next = _pick()
	wait = RELOAD
	aim(hand)
	hud.play("tick", 0.9)
	if drops == 2:
		hud.show_hint("Equal numbers join", 9999.0)
	elif drops == 9:
		hud.show_hint("Stay below the line", 6.0)


func advance(delta: float) -> void:
	if ended:
		return
	wait = maxf(0.0, wait - delta)
	_owed += delta
	var steps := int(_owed / Jar.DT + 0.001)
	_owed -= steps * Jar.DT
	jar.run(mini(steps, 5))
	_link -= delta
	if _link <= 0.0:
		chain = 0
	for join in jar.joined:
		_joined(join[0], join[1])
	_quiet = 0.15 if not jar.joined.is_empty() else maxf(0.0, _quiet - delta)
	jar.joined.clear()
	# A landing is not heard over a join, or too many sounds pile up.
	if jar.knock > 8.0 and _quiet <= 0.0:
		_quiet = 0.12
		hud.play("tap", 0.7)
	jar.knock = 0.0
	for i in range(_flash.size() - 1, -1, -1):
		_flash[i][2] += delta
		if _flash[i][2] > 0.35:
			_flash.remove_at(i)
	if jar.height() < LINE:
		if over == 0.0:
			hud.play("hit", 0.8)
		over += delta
		if over >= LIMIT:
			ended = true
			hud.shake(12.0)
			hud.finish(score)
	else:
		over = 0.0


## A chain pays half as much again with every join in it.
func _joined(place: Vector2, power: int) -> void:
	chain += 1
	_link = LINK
	score += (1 << power) * (chain + 1) / 2
	hud.score(score)
	_flash.append([place, power, 0.0])
	hud.burst(_at(place), Color.WHITE, 6 + power)
	if power > maxi(largest, 5):
		hud.play("great")
		hud.buzz(30)
		hud.burst(_at(place), Ui.ACCENT, 20)
		hud.show_hint("New: %d!" % (1 << power), 3.0)
	else:
		hud.play("good", 0.8 + power * 0.05 + chain * 0.12)
		hud.buzz(8)
		if chain >= 3:
			hud.show_hint("Chain x%d" % chain, 2.0)
	if power >= 7:
		hud.shake(power)
	largest = maxi(largest, power)


func _process(delta: float) -> void:
	var by := Input.get_axis("ui_left", "ui_right")
	if by != 0.0:
		aim(hand + by * KEYS * delta)
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and _finger == -1:
			_finger = event.index
			aim(_x(event.position))
		elif not event.pressed and event.index == _finger:
			_finger = -1
			aim(_x(event.position))
			drop()
	elif event is InputEventScreenDrag and event.index == _finger:
		aim(_x(event.position))
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION and event.button_mask == 0:
		aim(_x(event.position))
	elif event.is_action_pressed("ui_accept"):
		drop()


func _box() -> Rect2:
	return hud.fit(Vector2(Jar.WIDE + 0.4, Jar.TALL + 0.3))


func _unit() -> float:
	return _box().size.x / (Jar.WIDE + 0.4)


func _x(point: Vector2) -> float:
	return (point.x - _box().position.x) / _unit() - 0.2


func _at(place: Vector2) -> Vector2:
	return _box().position + (place + Vector2(0.2, 0.0)) * _unit()


func _draw() -> void:
	var unit := _unit()
	var from := _box().position + Vector2(0.2 * unit, 0)
	var wall := maxf(4.0, unit * 0.1)
	var edge := Color(0.7, 0.7, 0.7)
	draw_rect(Rect2(from.x - wall, from.y + LINE * unit, wall, (Jar.TALL - LINE) * unit + wall), edge)
	draw_rect(Rect2(from.x + Jar.WIDE * unit, from.y + LINE * unit, wall, (Jar.TALL - LINE) * unit + wall), edge)
	draw_rect(Rect2(from.x, from.y + Jar.TALL * unit, Jar.WIDE * unit, wall), edge)
	# The line blinks while the jar is too full.
	var warned := over > 0.0
	var ink := Ui.DIM if not warned else Color.WHITE if int(over * 6.0) % 2 == 0 else Ui.DIM
	for i in 20:
		draw_rect(Rect2(from.x + (i + 0.2) * unit * 0.5, from.y + LINE * unit - 2.0, unit * 0.3, 6.0 if warned else 4.0), ink)
	if not ended:
		var wide: float = Jar.RADIUS[ball]
		var land: float = jar.landing(hand, wide)[0]
		var y := HAND + wide + 0.25
		while y < land:
			draw_rect(Rect2(from.x + hand * unit - 2.0, from.y + y * unit, 4.0, unit * 0.12), Ui.DIM)
			y += 0.4
	for flash in _flash:
		var part: float = flash[2] / 0.35
		var wide: float = Jar.RADIUS[mini(flash[1], Jar.TOP)] * (1.0 + part * 0.5)
		Shapes.ring(self, from + flash[0] * unit, wide * unit, 0.1, Color(1, 1, 1) * (1.0 - part) + Color.BLACK * part)
	for i in jar.count():
		_disc(from + jar.at[i] * unit, jar.radius[i] * unit, jar.power[i], jar.age[i] < 0.25 and jar.power[i] > 4)
	var ready := wait <= 0.0 and not ended
	var small: float = Jar.RADIUS[next] * 0.55
	var corner := from + Vector2((Jar.WIDE - 0.6) * unit, 0.12 * unit)
	if ready:
		_disc(from + Vector2(hand, HAND) * unit, Jar.RADIUS[ball] * unit, ball, true)
	_disc(corner, small * unit, next, false)
	for i in jar.count():
		_number(from + jar.at[i] * unit, jar.radius[i] * unit, jar.power[i], jar.age[i] < 0.25 and jar.power[i] > 4)
	if ready:
		_number(from + Vector2(hand, HAND) * unit, Jar.RADIUS[ball] * unit, ball, true)
	_number(corner, small * unit, next, false)
	draw_string(_font, corner + Vector2(-unit * 2.3, 10.0), "Next", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color(0.68, 0.68, 0.68))


## Solid and open balls take turns, so equal ones are found at a glance.
func _disc(place: Vector2, wide: float, power: int, bright: bool) -> void:
	if power % 2 == 1 or bright:
		Shapes.disc(self, place, wide, Ui.ACCENT if bright else Color.WHITE)
	else:
		Shapes.disc(self, place, wide, Color.WHITE)
		Shapes.disc(self, place, wide - maxf(4.0, wide * 0.13), Color(0.13, 0.13, 0.13))


func _number(place: Vector2, wide: float, power: int, bright: bool) -> void:
	if _names.is_empty():
		for i in range(0, Jar.TOP + 1):
			var line := TextLine.new()
			line.add_string(str(1 << i), _font, 96)
			_names.append(line)
	var line := _names[power]
	var full := line.get_size()
	var large: float = wide * [1.0, 1.05, 1.05, 1.05, 1.3, 1.35, 1.35, 1.5, 1.5, 1.55, 1.6, 1.6][power] / maxf(full.x, 60.0)
	draw_set_transform(place, 0.0, Vector2(large, large))
	line.draw(get_canvas_item(), -full / 2.0, Color.BLACK if power % 2 == 1 or bright else Color.WHITE)
	draw_set_transform(Vector2.ZERO)
