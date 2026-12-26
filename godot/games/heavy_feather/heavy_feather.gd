extends Node2D
## Heavy Feather: a round bird rolls over endless hills. Hold to be heavy, which
## speeds it up downhill, and let go on the rise to fly. Night follows behind.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Shapes := preload("res://shared/shapes.gd")
const Hud := preload("res://shared/hud.gd")
const Hills := preload("res://games/heavy_feather/hills.gd")

const DT := 1.0 / 120
const ROUND := 0.55
const BIRD := 1.5
const LIGHT := 6.5  # pull while the finger is up
const HEAVY := 34.0
const SLOWEST := 5.5
const FASTEST := 30.0
const GREAT := 0.34  # radians between flight and slope
const LEAST_AIR := 0.45
const NIGHT_LAG := 42.0
const HELD_BACK := 3.0  # a great landing pushes the night back this far
const HIGH := 11.0
const SEEDS := 3  # points for one
const GRAB := 1.3

var rng := RandomNumberGenerator.new()
var hud := Hud.new()
var hills := Hills.new()
var at := Vector2.ZERO
var speed := Vector2.ZERO
var heavy := false
var score := 0
var bonus := 0
var greats := 0
var streak := 0
var night := -NIGHT_LAG
var ended := false
var flying := false
var seeds: Array[Vector2] = []

var _air := 0.0
var _top := 0.0
var _owed := 0.0
var _time := 0.0
var _seed_x := 0.0
var _zoom := 0.0
var _hold := {}
var _marks: Array = []
var _corners := PackedInt32Array()
var _stars := PackedVector2Array()
var _font: Font


func _ready() -> void:
	Shapes.prepare(self)
	hud.setup(self, "heavy_feather", "Heavy Feather", "Hold going down, let go to fly")
	_font = hud.title.get_theme_font(&"font")
	for i in 26:
		_stars.append(Vector2(rng.randf(), rng.randf()))
	restart()


func restart() -> void:
	hills.start(rng.randi())
	at = Vector2(0, hills.height(0.0) + ROUND)
	speed = Vector2(7, 0)
	heavy = false
	score = 0
	bonus = 0
	greats = 0
	streak = 0
	night = -NIGHT_LAG
	ended = false
	flying = false
	seeds.clear()
	_air = 0.0
	_owed = 0.0
	_time = 0.0
	_seed_x = 18.0
	_zoom = 24.0
	_hold.clear()
	_marks.clear()
	hud.score(0)
	hud.show_hint("Hold going down, let go to fly", 9999.0)
	queue_redraw()


## Night gets faster all the time, so every run ends.
func night_speed() -> float:
	return minf(7.5 + _time * 0.21, 40.0)


func advance(delta: float) -> void:
	if ended:
		return
	_time += delta
	_owed += delta
	var steps := mini(int(_owed / DT + 0.001), 5)
	_owed = maxf(0.0, _owed - steps * DT)
	for i in steps:
		_step()
	night = maxf(night + night_speed() * delta, at.x - NIGHT_LAG)
	for i in range(_marks.size() - 1, -1, -1):
		_marks[i][2] += delta
		if _marks[i][2] > 1.0:
			_marks.remove_at(i)
	_sow()
	for i in range(seeds.size() - 1, -1, -1):
		if seeds[i].distance_squared_to(at) < GRAB * GRAB:
			bonus += SEEDS
			hud.play("tick", 1.2 + 0.1 * (i % 5))
			hud.burst(_at(seeds[i]), Ui.ACCENT, 5)
			seeds.remove_at(i)
		elif seeds[i].x < at.x - 14.0:
			seeds.remove_at(i)
	var now := int(maxf(0.0, at.x) / 4.0) + bonus
	if now != score:
		if now / 100 > score / 100:
			hud.play("good", 1.4)
		score = now
		hud.message.text = str(score)
	if night >= at.x - 0.5:
		ended = true
		hud.finish(score, "Night fell")


## Seeds hang in arcs over the valleys and off the tops.
func _sow() -> void:
	while _seed_x < at.x + 60.0:
		var spot := hills.next(_seed_x)
		var low := spot.y < 2.2
		for i in 5:
			var x := spot.x + (i - 2) * 1.3
			var y := hills.height(x) + (1.0 if low else 2.6 + 0.35 * (4 - (i - 2) * (i - 2)))
			seeds.append(Vector2(x, y))
		_seed_x = hills.next(hills.next(spot.x + 0.1).x + 0.1).x - 0.5
		if rng.randf() < 0.4:
			_seed_x = hills.next(_seed_x + 1.0).x - 0.5


func _step() -> void:
	speed.y -= (HEAVY if heavy else LIGHT) * DT
	at += speed * DT
	var ground := hills.height(at.x) + ROUND
	if at.y > ground:
		_air += DT
		_top = maxf(_top, at.y - ground)
		if _air > 0.12:
			flying = true
		speed.x += (0.0 if speed.x > SLOWEST else 6.0) * DT
		return
	var slope := hills.slope(at.x)
	var along := Vector2(1, slope).normalized()
	if _air > LEAST_AIR:
		_land(along)
	elif flying:
		flying = false
	_air = 0.0
	_top = 0.0
	at.y = ground
	var quick := maxf(speed.dot(along), 0.0)
	quick -= quick * 0.02 * DT
	if quick < SLOWEST:
		quick = minf(SLOWEST, quick + 14.0 * DT)
	speed = along * minf(quick, FASTEST)


## Coming down along the slope keeps the speed; across it most is lost.
func _land(along: Vector2) -> void:
	flying = false
	var off := absf(speed.angle_to(along))
	var soft := off < GREAT and along.y < 0.02
	var place := _at(at)
	if soft:
		greats += 1
		streak += 1
		var got := 2 + mini(streak, 8)
		bonus += got
		speed = along * (speed.length() * 1.03 + 1.0)
		night -= HELD_BACK
		hud.play("great" if streak % 5 == 0 else "good", 0.9 + minf(streak, 10) * 0.08)
		hud.buzz(12)
		hud.burst(place, Ui.ACCENT, 10 + streak)
		_marks.append([at + Vector2(0, 1.4), "Great +%d" % got if streak < 3 else "Great x%d +%d" % [streak, got], 0.0])
		if greats == 1:
			hud.show_hint("Great landings hold back the night", 6.0)
	else:
		streak = 0
		hud.play("tap", 0.7)
		if off > 0.8:
			speed *= 0.85
			hud.play("hit", 0.8)
			hud.shake(4.0)
	if _top > HIGH:
		var extra := int(_top / 2.0)
		bonus += extra
		hud.play("whoosh", 1.3)
		_marks.append([at + Vector2(0, 3.0), "High flight +%d" % extra, 0.0])


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	var want := clampf(23.0 + (at.y - 6.0) * 0.9 + speed.x * 0.25, 24.0, 52.0)
	_zoom = lerpf(_zoom, want, 0.05)
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_hold[event.index] = true
		else:
			_hold.erase(event.index)
		heavy = not _hold.is_empty()
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_down"):
		heavy = true
	elif event.is_action_released("ui_accept") or event.is_action_released("ui_down"):
		heavy = false


func _unit() -> float:
	return get_viewport_rect().size.x / _zoom


## The bird stays at a quarter of the width, and the valleys near the bottom.
func _at(place: Vector2) -> Vector2:
	var room := hud.area()
	return Vector2((place.x - at.x) * _unit() + room.size.x * 0.27, room.end.y - (place.y + 3.5) * _unit())


func _draw() -> void:
	var view := get_viewport_rect().size
	var unit := _unit()
	var room := hud.area()
	var floor_y := room.end.y + 10.0
	var dark := clampf(_at(Vector2(night, 0)).x, -10.0, view.x)
	# Sun: it sinks as the night comes near.
	var near := clampf((at.x - night) / NIGHT_LAG, 0.0, 1.0)
	var sun := Vector2(view.x * 0.82, room.position.y + room.size.y * (0.52 - near * 0.42))
	Shapes.ring(self, sun, 46.0, 0.2, Color(0.6, 0.6, 0.6))
	for i in 8:
		var way := Vector2.from_angle(TAU * i / 8.0 + _time * 0.2)
		draw_line(sun + way * 58.0, sun + way * 74.0, Color(0.6, 0.6, 0.6), 6.0)
	var ridge := PackedVector2Array()
	var body := PackedVector2Array()
	var first := at.x - room.size.x * 0.27 / unit - 0.5
	var count := 44
	var zero := _at(Vector2.ZERO)
	for i in count + 1:
		var x := first + (_zoom + 1.0) * i / count
		var top := zero + Vector2(x, -hills.height(x)) * unit
		ridge.append(top)
		body.append(top)
		body.append(Vector2(top.x, floor_y))
	if _corners.is_empty():
		for i in count:
			_corners.append_array([i * 2, i * 2 + 1, i * 2 + 2, i * 2 + 1, i * 2 + 3, i * 2 + 2])
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _corners, body, [Color(0.2, 0.2, 0.2)])
	# Bands across the hills show how fast they pass.
	var band := floorf(first / 3.0) * 3.0
	while band < first + _zoom + 3.0:
		var top := _at(Vector2(band, hills.height(band)))
		if top.y < floor_y:
			draw_line(top, Vector2(top.x, floor_y), Color(0.29, 0.29, 0.29), unit * 0.35)
		band += 3.0
	draw_polyline(ridge, Color.WHITE, maxf(5.0, unit * 0.2))
	for one in seeds:
		var place := _at(one)
		if place.x < view.x + 20.0:
			Shapes.disc(self, place, unit * 0.24, Color.WHITE)
	if dark > 0.0:
		draw_rect(Rect2(0, room.position.y, dark, floor_y - room.position.y + 2.0), Color(0, 0, 0, 0.8))
		for star in _stars:
			var x := star.x * view.x
			if x < dark - 12.0:
				Shapes.tile(self, Vector2(x, room.position.y + star.y * room.size.y * 0.8), 7.0, 0.1, Color.WHITE)
		draw_line(Vector2(dark, room.position.y), Vector2(dark, floor_y), Color.WHITE, 5.0)
	# Drawn larger than it is, standing on the same spot.
	var wide_bird := maxf(unit * ROUND, 13.0) * BIRD
	_draw_bird(_at(at) - Vector2(0, wide_bird - unit * ROUND), wide_bird)
	for mark in _marks:
		var place := _at(mark[0]) - Vector2(0, mark[2] * 50.0)
		var wide := _font.get_string_size(mark[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x
		place.x = maxf(24.0, place.x - wide / 2.0)
		draw_string_outline(_font, place, mark[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 36, 12, Color.BLACK)
		draw_string(_font, place, mark[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 36, Color.WHITE)


## Round and open while light, solid and with folded wings while heavy.
func _draw_bird(place: Vector2, wide: float) -> void:
	Shapes.disc(self, place, wide * 1.2, Color.BLACK)
	Shapes.disc(self, place, wide, Ui.ACCENT)
	var way := speed.normalized() * Vector2(1, -1)
	var up := Vector2(way.y, -way.x)
	if not heavy:
		var beat := sin(_time * 18.0) * 0.5 if flying else 0.1
		var tip := place - way * wide * 1.1 + up * wide * (1.0 + beat)
		draw_colored_polygon(PackedVector2Array([place + way * wide * 0.3, tip, place - way * wide * 0.6]), Color.WHITE)
	else:
		draw_line(place - way * wide * 1.3 + up * wide * 0.5, place - way * wide * 2.1 + up * wide * 0.5, Color.WHITE, 5.0)
		draw_line(place - way * wide * 1.3 - up * wide * 0.3, place - way * wide * 2.1 - up * wide * 0.3, Color.WHITE, 5.0)
	draw_colored_polygon(PackedVector2Array([place + way * wide * 1.5, place + way * wide * 0.8 + up * wide * 0.35, place + way * wide * 0.8 - up * wide * 0.35]), Color.WHITE)
	Shapes.disc(self, place + way * wide * 0.4 + up * wide * 0.4, wide * 0.18, Color.BLACK)
