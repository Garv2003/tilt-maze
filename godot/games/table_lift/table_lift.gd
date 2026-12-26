extends Node3D
## Table Lift: everybody holds up one corner of a table. Hold your button and
## your corner rises, let go and it sinks. Roll the ball into the hollow before
## its ring closes, and do not let it fall.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Seats := preload("res://shared/seats.gd")
const Shapes := preload("res://shared/shapes.gd")
const Crew := preload("res://shared/crew.gd")

const HALF := 4.5
const BALL := 0.42
const LIFT := 3.2  # how fast a corner rises, 1 is all the way
const PULL := 3.0  # at first; the ball gets quicker with every hollow
const DRAG := 0.55
const BOUNCE := 0.45
const CATCH := 0.8  # the hollow is a little larger than it looks
const TOO_FAST := 4.2  # rolls right over it
const STAR := 3
const REST := 1.2
const HIGH := 1.7  # metres between a corner held up and let down
const HEAL := 12  # hollows for a life back
const CORNERS := [Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1)]
const WAYS := [Vector2(-1, 0), Vector2(0, -1), Vector2(1, 0), Vector2(0, 1)]

enum { ROLL, FELL, LOBBY }

var rng := RandomNumberGenerator.new()
var phase := LOBBY
var clock := 0.0
var ball := Vector2.ZERO
var by := Vector2.ZERO
var high := PackedFloat32Array([0, 0, 0, 0])
var hollow := Vector2.ZERO
var star := Vector2.INF
var left := 0.0  # seconds for this hollow
var limit := 1.0
var reached := 0
var rails: Array[bool] = [true, true, true, true]

var hud := Hud.new()
var seats := Seats.new()
var crew := Crew.new()

var _wait := PackedFloat32Array([0, 0, 0, 0])
var _drop := 0.0
var _dropping := 0.0
var _time := 0.0
var _table := Node3D.new()
var _ball: MeshInstance3D
var _ring := MeshInstance3D.new()
var _closing := MeshInstance3D.new()
var _star: MeshInstance3D
var _rails: Array[MeshInstance3D] = []
var _posts: Array[MeshInstance3D] = []
var _camera := Camera3D.new()
var _view := Vector2.ZERO
var _over := Control.new()


func _ready() -> void:
	hud.setup(self, "table_lift", "TABLE LIFT", "")
	seats.setup(hud)
	crew.setup(hud, seats)
	seats.started.connect(_begin)
	Ui.light_scene(self)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.rotation_degrees.x = -58.0
	add_child(_camera)
	add_child(_table)
	var white := Ui.lit(Color.WHITE)
	var line := Ui.paint(Color(0.45, 0.45, 0.45))
	var accent := Ui.paint(Ui.ACCENT)
	var top := Ui.block(Vector3(HALF * 2.0, 0.35, HALF * 2.0), Ui.lit(Color(0.32, 0.32, 0.32)))
	top.position.y = -0.18
	_table.add_child(top)
	for i in [-1, 0, 1]:
		for across in [true, false]:
			var bar := Ui.block(Vector3(HALF * 2.0, 0.02, 0.05) if across else Vector3(0.05, 0.02, HALF * 2.0), line)
			bar.position = Vector3(0, 0.01, i * HALF / 2.0) if across else Vector3(i * HALF / 2.0, 0.01, 0)
			_table.add_child(bar)
	for way: Vector2 in WAYS:
		var rail := Ui.block(Vector3(0.22, 0.5, HALF * 2.0 + 0.4) if way.x != 0.0 else Vector3(HALF * 2.0 + 0.4, 0.5, 0.22), white)
		rail.position = Vector3(way.x, 0, way.y) * (HALF + 0.1) + Vector3(0, 0.1, 0)
		_table.add_child(rail)
		_rails.append(rail)
	var pit := MeshInstance3D.new()
	pit.mesh = CylinderMesh.new()
	pit.mesh.top_radius = 0.62
	pit.mesh.bottom_radius = 0.62
	pit.mesh.height = 0.03
	pit.material_override = Ui.paint(Color.BLACK)
	_ring.add_child(pit)
	_ring.mesh = TorusMesh.new()
	_ring.mesh.inner_radius = 0.56
	_ring.mesh.outer_radius = 0.78
	_ring.mesh.rings = 32
	_ring.mesh.ring_segments = 8
	_ring.material_override = accent
	_table.add_child(_ring)
	_closing.mesh = TorusMesh.new()
	_closing.mesh.inner_radius = 0.92
	_closing.mesh.outer_radius = 1.0
	_closing.mesh.rings = 48
	_closing.mesh.ring_segments = 6
	_closing.material_override = Ui.paint(Color.WHITE)
	_table.add_child(_closing)
	_star = Ui.block(Vector3(0.6, 0.6, 0.6), accent)
	_table.add_child(_star)
	_ball = Ui.ball(BALL, white)
	_table.add_child(_ball)
	for corner in 4:
		var post := Ui.block(Vector3(0.3, 1.0, 0.3), white)
		add_child(post)
		_posts.append(post)
	Shapes.prepare(_over)
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.draw.connect(_draw_over)
	hud.add_child(_over)
	hud.move_child(_over, 0)
	restart()


func restart() -> void:
	phase = LOBBY
	_reset()
	hollow = Vector2(0, -2.4)
	star = Vector2.INF
	crew.clear()
	seats.lobby()
	refresh()


func _reset() -> void:
	ball = Vector2.ZERO
	by = Vector2.ZERO
	_drop = 0.0
	_dropping = 0.0
	high.fill(0.0)
	rails = [true, true, true, true]


func _begin() -> void:
	crew.begin(3)
	hud.show_hint("Hold to lift your corner. Roll into the ring", 9.0)
	_reset()
	reached = 0
	for seat in Seats.COUNT:
		seats.badge(seat, " ")
		_wait[seat] = 0.0
	phase = ROLL
	clock = 0.0
	_next_hollow()


## Always some way off, and never right at an open edge.
func _next_hollow() -> void:
	limit = maxf(2.0, 15.0 * pow(0.958, reached))
	left = limit
	for tries in 30:
		hollow = Vector2(rng.randf_range(-3.3, 3.3), rng.randf_range(-3.3, 3.3))
		if hollow.distance_to(ball) > 2.8:
			break
	star = Vector2.INF
	if reached >= 2 and rng.randf() < 0.5:
		for tries in 30:
			var spot := Vector2(rng.randf_range(-3.6, 3.6), rng.randf_range(-3.6, 3.6))
			if spot.distance_to(hollow) > 2.4 and spot.distance_to(ball) > 2.0:
				star = spot
				break
	# The rails come off one by one, and change places.
	var open := clampi((reached - 1) / 3, 0, 4)
	if reached % 3 == 1:
		rails = [true, true, true, true]
		var from := rng.randi_range(0, 3)
		for i in open:
			rails[(from + i * (1 if open != 2 else 2)) % 4] = false


## Where the raised corners send the ball.
func slope() -> Vector2:
	var sum := Vector2.ZERO
	for seat in Seats.COUNT:
		sum -= CORNERS[seat] * high[seat]
	return sum


func advance(delta: float) -> void:
	if phase == LOBBY or crew.waits(delta):
		return
	_time += delta
	clock += delta
	for seat in Seats.COUNT:
		if crew.minded(seat):
			_think(seat, delta)
		high[seat] = move_toward(high[seat], 1.0 if crew.held[seat] else 0.0, LIFT * delta)
	if phase == FELL:
		_dropping += 26.0 * delta
		_drop += _dropping * delta
		ball += by * delta
		if clock >= REST:
			if crew.lives <= 0:
				phase = LOBBY
				crew.finish()
				return
			phase = ROLL
			clock = 0.0
			ball = Vector2.ZERO
			by = Vector2.ZERO
			_drop = 0.0
			_dropping = 0.0
			left = maxf(left, limit * 0.8)
		return
	by += slope() * minf(PULL + reached * 0.09, 7.0) * delta
	by *= maxf(0.0, 1.0 - DRAG * delta)
	ball += by * delta
	_edges()
	if phase != ROLL:
		return
	if star != Vector2.INF and ball.distance_to(star) < 0.95:
		star = Vector2.INF
		crew.add(STAR)
		hud.play("great")
		hud.burst(_screen(ball), Ui.ACCENT, 18)
	if ball.distance_to(hollow) < CATCH and by.length() < TOO_FAST:
		_catch()
		return
	left -= delta
	if left <= 0.0:
		hud.play("bad")
		hud.shake(8)
		if crew.lose():
			phase = FELL
			clock = REST - 0.5
			return
		_next_hollow()


func _catch() -> void:
	reached += 1
	# Two for a quick one.
	var quick := left > limit * 0.5
	crew.add(2 if quick else 1)
	hud.play("good", 1.0 + minf(reached * 0.03, 0.6))
	hud.buzz(20)
	hud.burst(_screen(hollow), Ui.ACCENT if quick else Color.WHITE, 16)
	by *= 0.25
	if reached % HEAL == 0:
		crew.gain()
	_next_hollow()


func _edges() -> void:
	var stop := HALF - BALL
	for side in 4:
		var way: Vector2 = WAYS[side]
		var far := ball.dot(way)
		if rails[side]:
			if far > stop:
				ball -= way * (far - stop)
				var hit := by.dot(way)
				if hit > 0.0:
					by -= way * hit * (1.0 + BOUNCE)
					if hit > 1.5:
						hud.play("tick", 0.7)
		elif far > HALF + BALL * 0.3:
			phase = FELL
			clock = 0.0
			hud.play("hit", 0.8)
			hud.shake(12)
			hud.buzz(50)
			crew.lose()
			return


## Which way the ball ought to be pushed, for anybody steering it.
func wish() -> Vector2:
	var goal := hollow
	if star != Vector2.INF and left > limit * 0.55:
		goal = star
	return (goal - ball) * 1.5 - by * 1.7


## Would raising this corner help?
func helps(seat: int, wanted: Vector2) -> bool:
	return wanted.dot(-CORNERS[seat]) > 0.7


## Computers look up a few times a second, and now and then get it wrong.
func _think(seat: int, delta: float) -> void:
	_wait[seat] -= delta
	if _wait[seat] > 0.0:
		return
	_wait[seat] = rng.randf_range(0.12, 0.3)
	var down := helps(seat, wish())
	if rng.randf() < 0.05:
		down = not down
		_wait[seat] = 0.35
	crew.act(seat, down)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func _screen(spot: Vector2) -> Vector2:
	return _camera.unproject_position(_table.to_global(Vector3(spot.x, 0.2, spot.y)))


func refresh() -> void:
	_aim_camera()
	var sum := Vector2.ZERO
	var mean := 0.0
	for seat in Seats.COUNT:
		sum += CORNERS[seat] * high[seat]
		mean += high[seat] / 4.0
	var lean := sum / 4.0 * HIGH / HALF
	var right := Vector3(1, lean.x, 0).normalized()
	var front := Vector3(0, lean.y, 1).normalized()
	_table.transform = Transform3D(Basis(right, front.cross(right).normalized(), front), Vector3(0, (mean - 0.5) * HIGH * 0.6, 0))
	for seat in Seats.COUNT:
		var foot := _table.to_global(Vector3(CORNERS[seat].x * (HALF - 0.3), -0.3, CORNERS[seat].y * (HALF - 0.3)))
		var tall := maxf(0.2, foot.y + 3.4)
		_posts[seat].scale.y = tall
		_posts[seat].position = Vector3(foot.x, foot.y - tall / 2.0, foot.z)
	for side in 4:
		_rails[side].visible = rails[side]
	_ball.position = Vector3(ball.x, BALL - _drop, ball.y)
	_ring.visible = true
	_ring.position = Vector3(hollow.x, 0.03, hollow.y)
	var wide := lerpf(0.8, 2.3, clampf(left / limit, 0.0, 1.0))
	_closing.visible = phase == ROLL
	_closing.scale = Vector3(wide, 1.0, wide)
	_closing.position = Vector3(hollow.x, 0.03, hollow.y)
	_star.visible = star != Vector2.INF
	if _star.visible:
		_star.position = Vector3(star.x, 0.6, star.y)
		_star.rotation = Vector3(0.6, _time * 3.0, 0.6)
	_over.queue_redraw()


func _aim_camera() -> void:
	var view := get_viewport().get_visible_rect().size
	if view == _view:
		return
	_view = view
	var field := seats.field()
	_camera.size = maxf(11.8 * view.x / field.size.x, 11.0 * view.x / field.size.y)
	_camera.position = _camera.basis.z * 30.0
	_camera.position += _camera.basis.y * (field.get_center().y - view.y / 2.0 + 10.0) * _camera.size / view.x


## A mark at every corner of the table, filled while it is being held up.
func _draw_over() -> void:
	if phase == LOBBY:
		return
	for seat in Seats.COUNT:
		var here := _screen(CORNERS[seat] * (HALF + 0.1))
		var up := crew.held[seat]
		Shapes.disc(_over, here, 41.0, Color.BLACK)
		Shapes.disc(_over, here, 36.0, Color.WHITE)
		if not up:
			Shapes.disc(_over, here, 31.0, Color.BLACK)
		Seats.mark(_over, seat, here, 19.0, Color.BLACK if up else Color.WHITE, Color.WHITE if up else Color.BLACK)
