extends Node3D
## Tippy Plate: a plate lies on a point. In turn everybody sets one of their
## pieces on it, light or heavy. If it tips on your turn, you take back whatever
## slides off. The game ends with the round in which somebody sets down their last one.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Seats := preload("res://shared/seats.gd")
const Save := preload("res://shared/save.gd")
const Shapes := preload("res://shared/shapes.gd")

enum { LOBBY, CHOOSE, SHOW, SWAY, TIP, REST }

const PLATE := 4.0
const WIDE := [0.0, 0.44, 0.58, 0.74]  # radius of a piece by weight
const TALL := [0.0, 0.35, 0.6, 0.95]
const HAND := [2, 2, 2]  # light, middle, heavy
const STURDY := 8.0  # weight times distance the point can bear, at first
const WEAK := 1.2
const THINNER := 0.87  # after every piece
const LEAN := 0.16  # radians at the very limit
const TURNS := 48  # then the fewest pieces win
const SWAY_TIME := 0.85
const TIP_TIME := 1.3
const THINK := 0.55

var rng := RandomNumberGenerator.new()
var phase := LOBBY
var turn := 0
var turns := 0
var bears := STURDY
var hands: Array = []  # of each seat: [light, middle, heavy] pieces left
var pieces: Array = []  # {at, weight, seat} on the plate
var weight := 1  # chosen by whoever is on
var spot := Vector2.INF  # where the piece is held
var clock := 0.0
var winners: Array[int] = []

var hud := Hud.new()
var seats := Seats.new()
var _finger := -1
var _sliding: Array = []
var _lean := Vector2.ZERO  # as drawn
var _swing := Vector2.ZERO
var _camera := Camera3D.new()
var _view := Vector2.ZERO
var _plate := Node3D.new()
var _post := Node3D.new()
var _bodies: Array[Node3D] = []
var _tones: Array[StandardMaterial3D] = []
var _ghost: MeshInstance3D
var _over := Control.new()
var _keyed := false
var _drawn := []


func _ready() -> void:
	hud.setup(self, "tippy_plate", "TIPPY PLATE", "")
	seats.setup(hud)
	seats.started.connect(_begin)
	_build()
	Shapes.prepare(_over)
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.draw.connect(_draw_over)
	hud.add_child(_over)
	hud.move_child(_over, 0)
	restart()


func _build() -> void:
	Ui.light_scene(self)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.rotation_degrees.x = -52.0
	add_child(_camera)
	add_child(_plate)
	add_child(_post)
	var cone := _round(0.0, 1.5, 3.0, Ui.lit(Color(0.55, 0.55, 0.55)), 24)
	cone.position.y = -1.75
	_post.add_child(cone)
	var dish := _round(PLATE, PLATE * 0.96, 0.24, Ui.lit(Color(0.3, 0.3, 0.3)), 48)
	dish.position.y = -0.12
	_plate.add_child(dish)
	for far: float in [1.35, 2.7, 3.96]:
		var line := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = far - 0.04
		torus.outer_radius = far + 0.04
		torus.rings = 48
		torus.ring_segments = 4
		line.mesh = torus
		line.material_override = Ui.paint(Color.WHITE if far > 3.0 else Color(0.5, 0.5, 0.5))
		_plate.add_child(line)
	_ghost = _round(1.0, 1.0, 0.1, Ui.lit(Ui.ACCENT), 24)
	_plate.add_child(_ghost)


static func _round(top: float, bottom: float, high: float, material: Material, sides: int) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = high
	mesh.radial_segments = sides
	mesh.rings = 1
	node.mesh = mesh
	node.material_override = material
	return node


func restart() -> void:
	phase = LOBBY
	pieces.clear()
	_sliding.clear()
	hands = [HAND.duplicate(), HAND.duplicate(), HAND.duplicate(), HAND.duplicate()]
	spot = Vector2.INF
	bears = STURDY
	_lean = Vector2.ZERO
	_swing = Vector2.ZERO
	seats.lobby()
	_dress()
	refresh()


func _begin() -> void:
	turns = 0
	winners = []
	turn = seats.human.find(true)
	for seat in Seats.COUNT:
		seats.points[seat] = left(seat)
	seats.queue_redraw()
	_next(turn)
	hud.show_hint("Drag a piece onto the plate. Keep it level", 12.0)


func left(seat: int) -> int:
	return hands[seat][0] + hands[seat][1] + hands[seat][2]


func _next(seat: int) -> void:
	turn = seat
	phase = CHOOSE
	hud.score("Your turn" if _alone() and seats.human[turn] else "%s's turn" % Seats.NAMES[turn])
	clock = 0.0
	spot = Vector2.INF
	_finger = -1
	_keyed = false
	if hands[turn][weight - 1] == 0:
		weight = 1 + range(3).find_custom(func(i: int) -> bool: return hands[turn][i] > 0)
	for other in Seats.COUNT:
		seats.light(other, other == turn)
	if not _has_room():
		_pass()


func _has_room() -> bool:
	for heavy: int in [1, 2, 3]:
		if hands[turn][heavy - 1] > 0:
			for i in 130:
				if fits(Vector2.from_angle(i * 2.4) * PLATE * sqrt(i / 130.0) * 0.95, heavy):
					return true
	return false


## What pulls the plate down, and to which side.
func pull(extra := Vector2.ZERO) -> Vector2:
	var sum := extra
	for piece: Dictionary in pieces:
		sum += piece.at * piece.weight
	return sum


func fits(at: Vector2, heavy: int) -> bool:
	if at.length() > PLATE - WIDE[heavy] * 0.8:
		return false
	for piece: Dictionary in pieces:
		if at.distance_to(piece.at) < WIDE[heavy] + WIDE[piece.weight]:
			return false
	return true


func choose(heavy: int) -> void:
	if phase == CHOOSE and hands[turn][heavy - 1] > 0:
		weight = heavy
		hud.play("tick", 1.4 - heavy * 0.2)


func put(at: Vector2) -> bool:
	if phase not in [CHOOSE, SHOW] or hands[turn][weight - 1] == 0 or not fits(at, weight):
		return false
	hands[turn][weight - 1] -= 1
	pieces.append({"at": at, "weight": weight, "seat": turn})
	seats.score(turn, -1)
	seats.light(turn, false)
	turns += 1
	spot = Vector2.INF
	phase = SWAY
	clock = 0.0
	hud.play("hit", 1.3 - weight * 0.15)
	hud.buzz(10 * weight)
	hud.show_hint("", 0.0)
	_dress()
	return true


func advance(delta: float) -> void:
	if phase == LOBBY:
		return
	clock += delta
	# The plate swings before it comes to rest, so everybody holds their breath.
	var to := pull() / bears * LEAN
	if phase == TIP:
		to = _lean.normalized() * 0.55
	_swing += ((to.limit_length(0.6) - _lean) * 60.0 - _swing * 6.0) * delta
	_lean += _swing * delta
	match phase:
		CHOOSE:
			if not seats.human[turn] and clock >= THINK:
				_think()
		SHOW:
			if clock >= 0.35:
				put(spot)
		SWAY:
			if clock >= SWAY_TIME:
				if pull().length() > bears:
					_tip()
				else:
					_settled()
		TIP:
			for piece: Dictionary in _sliding:
				piece.speed += 16.0 * delta
				piece.at += piece.way * piece.speed * delta
				if piece.at.length() > PLATE:
					piece.fall += piece.speed * 1.4 * delta
			if clock >= TIP_TIME:
				_sliding.clear()
				_dress()
				_settled()
		REST:
			if clock >= 1.2:
				phase = LOBBY
				_finish()


## The lowest pieces slide off, until the point can bear the rest with ease.
func _tip() -> void:
	phase = TIP
	clock = 0.0
	var way := pull().normalized()
	var many := 0
	while pull().length() > bears * 0.45 and not pieces.is_empty():
		way = pull().normalized()
		pieces.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.at.dot(way) < b.at.dot(way))
		var piece: Dictionary = pieces.pop_back()
		hands[turn][piece.weight - 1] += 1
		piece.way = way
		piece.speed = 1.0
		piece.fall = 0.0
		_sliding.append(piece)
		many += 1
	seats.score(turn, many)
	# A new start, but never as sturdy as before.
	bears = minf(STURDY, maxf(bears * 1.6, 4.0))
	hud.play("bad", 0.8)
	hud.shake(12)
	hud.buzz(60)
	hud.show_hint("%s take%s back %d" % ["You" if _alone() and seats.human[turn] else Seats.NAMES[turn],
		"" if _alone() and seats.human[turn] else "s", many], 2.5)


func _alone() -> bool:
	return seats.human.count(true) == 1


func _settled() -> void:
	bears = maxf(WEAK, bears * THINNER)
	# Everybody gets the same number of turns.
	var done := false
	for seat in Seats.COUNT:
		done = done or left(seat) == 0
	if turns % Seats.COUNT == 0 and (done or turns >= TURNS):
		phase = REST
		clock = 0.0
		hud.play("great")
		hud.show_hint("All gone!" if done else "Fewest pieces win", 3.0)
		return
	if turns % 8 == 0:
		hud.show_hint("The point gets thinner", 2.0)
	_next(Seats.next_seat(turn))


## Here few is good, so this does not use seats.finish().
func _finish() -> void:
	var least := 99
	var best: Array[int] = []
	for seat in Seats.COUNT:
		if left(seat) < least:
			least = left(seat)
			best = []
		if left(seat) == least:
			best.append(seat)
	var line := "%s win%s" % [" and ".join(best.map(func(seat: int) -> String: return Seats.NAMES[seat])), "s" if best.size() == 1 else ""]
	var won := best.any(func(seat: int) -> bool: return seats.human[seat])
	if _alone() and won:
		Save.submit("tippy_plate", Save.best("tippy_plate") + 1)
		line = "You win" if best.size() == 1 else "You share the win"
	winners = best
	hud.finish_match(line, "All pieces gone" if least == 0 else "%d left" % least, not won)


# --- The computer -----------------------------------------------------------

## Tries places on three rings with each weight. It likes heavy pieces gone and
## the plate left crooked for the next one, but misjudges how much it can bear.
func _think() -> void:
	var skill := seats.skill()
	var sure := lerpf(0.62, 0.92, skill)
	var best := -INF
	var found := false
	var now := pull()
	for heavy: int in [3, 2, 1]:
		if hands[turn][heavy - 1] == 0:
			continue
		for i in 28:
			var at := Vector2.from_angle(rng.randf() * TAU) * PLATE * sqrt(rng.randf()) * 0.95
			if not fits(at, heavy):
				continue
			var tug := (now + at * heavy).length() / bears * (1.0 + rng.randfn() * lerpf(0.4, 0.08, skill))
			var worth := heavy * 0.5 + tug * 0.8 if tug < sure else -tug * 4.0
			if worth > best:
				best = worth
				weight = heavy
				spot = at
				found = true
	if not found:
		_pass()
		return
	phase = SHOW
	clock = 0.0


## No room at all, which hardly happens: whoever is on has to tip it.
func _pass() -> void:
	bears = 0.1
	_tip()
	turns += 1


# --- Input ------------------------------------------------------------------

func _process(delta: float) -> void:
	delta = minf(delta, 0.033)
	if phase == CHOOSE and seats.human[turn]:
		var now := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
		if now != Vector2.ZERO:
			if not _keyed:
				spot = Vector2.ZERO
				_keyed = true
			spot = (spot + now * 4.0 * delta).limit_length(PLATE)
	advance(delta)
	refresh()


func _unhandled_input(event: InputEvent) -> void:
	if phase != CHOOSE or not seats.human[turn]:
		return
	if event is InputEventScreenTouch:
		if event.pressed and _finger == -1:
			for heavy: int in [1, 2, 3]:
				if tray(heavy).has_point(event.position):
					choose(heavy)
			_finger = event.index
			_keyed = false
			_hold(event.position)
		elif not event.pressed and event.index == _finger:
			_finger = -1
			if spot != Vector2.INF and not put(spot):
				hud.play("tick", 0.6)
			spot = Vector2.INF
	elif event is InputEventScreenDrag and event.index == _finger:
		_hold(event.position)
	elif event.is_action_pressed("ui_accept") and _keyed:
		put(spot)
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_1, KEY_2, KEY_3]:
		choose(event.physical_keycode - KEY_0)


## The piece floats a little beyond the finger, or it would be hidden.
func _hold(at: Vector2) -> void:
	var away := Vector2(0, 74.0 if _turned() else -74.0)
	var plate := _on_plate(at + away)
	spot = plate if plate.length() < PLATE + 0.6 else Vector2.INF


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_finger = -1
		if phase == CHOOSE:
			spot = Vector2.INF


## Those at the top see their pieces the right way round.
func _turned() -> bool:
	return turn in [1, 2] and not _alone()


## Where the pieces to choose from lie, between the two corners of a side.
func tray(heavy: int) -> Rect2:
	var up := _turned()
	var middle := (seats.corner(1) + seats.corner(2)) / 2.0 if up else (seats.corner(0) + seats.corner(3)) / 2.0
	var x := (heavy - 2) * 82.0 * (-1.0 if up else 1.0)
	return Rect2(middle + Vector2(x, 0) - Vector2(41, 74), Vector2(82, 148))


# --- Drawing ----------------------------------------------------------------

func _on_plate(at: Vector2) -> Vector2:
	var from := _camera.project_ray_origin(at)
	var way := _camera.project_ray_normal(at)
	var hit := from - way * (from.y / way.y)
	return Vector2(hit.x, hit.z)


## One body for each piece, made anew only when pieces come or go.
func _dress() -> void:
	if _tones.is_empty():
		_tones = [Ui.lit(Color.WHITE), Ui.paint(Color.BLACK)]
	for body in _bodies:
		body.queue_free()
	_bodies.clear()
	for piece: Dictionary in pieces + _sliding:
		var body := Node3D.new()
		var heavy: int = piece.weight
		var block := _round(WIDE[heavy], WIDE[heavy], TALL[heavy], _tones[0], 20)
		block.position.y = TALL[heavy] / 2.0
		body.add_child(block)
		# Black rings tell the weight: one, two or three.
		for i in heavy:
			var band := _round(WIDE[heavy] * 1.02, WIDE[heavy] * 1.02, 0.07, _tones[1], 20)
			band.position.y = TALL[heavy] * (i + 1.0) / (heavy + 1.0)
			body.add_child(band)
		_plate.add_child(body)
		_bodies.append(body)
	_place()


func _place() -> void:
	var all := pieces + _sliding
	for i in mini(_bodies.size(), all.size()):
		_bodies[i].position = Vector3(all[i].at.x, -all[i].get("fall", 0.0), all[i].at.y)


func refresh() -> void:
	_aim_camera()
	var right := Vector3(1, -_lean.x, 0).normalized()
	var front := Vector3(0, -_lean.y, 1).normalized()
	_plate.basis = Basis(right, front.cross(right).normalized(), front)
	var thick := lerpf(0.35, 1.25, clampf((bears - WEAK) / (STURDY - WEAK), 0.0, 1.0))
	_post.scale = Vector3(thick, 1.0, thick)
	if phase == TIP:
		_place()
	_ghost.visible = spot != Vector2.INF and phase in [CHOOSE, SHOW]
	if _ghost.visible:
		var good := fits(spot, weight)
		_ghost.scale = Vector3(WIDE[weight], 1.0 if not good else TALL[weight] * 10.0, WIDE[weight])
		_ghost.position = Vector3(spot.x, 0.05 if not good else TALL[weight] / 2.0, spot.y)
	# The marks and the tray only change when the plate or the choice does.
	var state := [_lean.snapped(Vector2(0.001, 0.001)), phase, turn, weight, pieces.size(), _view]
	if state != _drawn:
		_drawn = state
		_over.queue_redraw()


func _aim_camera() -> void:
	var view := get_viewport().get_visible_rect().size
	if view == _view:
		return
	_view = view
	var room := seats.field()
	_camera.size = maxf(9.0 * view.x / room.size.x, 9.2 * view.x / room.size.y)
	_camera.position = _camera.basis.z * 30.0
	_camera.position += _camera.basis.y * (room.get_center().y - view.y / 2.0 - 30.0) * _camera.size / view.x


func _draw_over() -> void:
	if phase == LOBBY:
		return
	for piece: Dictionary in pieces:
		var here := _camera.unproject_position(_plate.to_global(Vector3(piece.at.x, TALL[piece.weight], piece.at.y)))
		Seats.mark(_over, piece.seat, here, 12.0, Color.BLACK, Color.WHITE)
	if phase not in [CHOOSE, SHOW]:
		return
	var font := ThemeDB.fallback_font
	for heavy: int in [1, 2, 3]:
		var box := tray(heavy)
		var many: int = hands[turn][heavy - 1]
		var tone := Ui.DIM if many == 0 else Ui.ACCENT if heavy == weight else Color.WHITE
		_over.draw_set_transform(box.get_center(), PI if _turned() else 0.0)
		var wide: float = WIDE[heavy] * 38.0
		var tall: float = TALL[heavy] * 62.0
		var low := 22.0
		_over.draw_rect(Rect2(-wide, low - tall, wide * 2.0, tall), tone)
		for i in heavy:
			_over.draw_rect(Rect2(-wide, low - tall * (i + 1.0) / (heavy + 1.0) - 2.0, wide * 2.0, 4.0), Color.BLACK)
		if heavy == weight and many > 0:
			_over.draw_rect(Rect2(-26, 28, 52, 6), Ui.ACCENT)
		_over.draw_string(font, Vector2(-37, 64), "x%d" % many, HORIZONTAL_ALIGNMENT_CENTER, 74, 28, tone)
	_over.draw_set_transform(Vector2.ZERO)
