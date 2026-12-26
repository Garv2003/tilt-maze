extends Node2D
## Hot Crown: your arrow turns by itself, and holding the button runs where it
## points. Whoever wears the crown scores a point a second, but is slower and
## wider. Touch them to take it. Worn too long, it gets hot and jumps away.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Seats := preload("res://shared/seats.gd")
const Shapes := preload("res://shared/shapes.gd")
const Thumb := preload("res://shared/thumb.gd")

# Lengths: 1 is half the side of the room.
const GOAL := 20
const TURN := 3.0  # radians a second
const BODY := 0.098
const WIDER := 1.35
const RUN := 0.98
const SLOWER := 0.76
const GRIP := 9.0  # how fast a runner gets up to speed
const SLIDE := 4.5  # and stops
const REACH := 0.03  # the crown is taken from a little further than it looks
const HEAT := 5.0  # seconds until the crown jumps off
const HOP := 0.75
const SAFE := 0.7  # nobody can take it straight back
const DIZZY := 0.9
const POST := 0.12
const POSTS: Array[Vector2] = [Vector2(0.5, 0), Vector2(0, 0.5), Vector2(-0.5, 0), Vector2(0, -0.5)]
const REST := 1.6

enum { PLAY, SHOWN, LOBBY }

var rng := RandomNumberGenerator.new()
var phase := LOBBY
var at := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var by := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var look := PackedFloat32Array([0, 0, 0, 0])
var spin := PackedFloat32Array([1, 1, 1, 1])  # which way each arrow turns
var dizzy := PackedFloat32Array([0, 0, 0, 0])
var worn := PackedFloat32Array([0, 0, 0, 0])  # seconds in all
var wearer := -1
var heat := 0.0
var safe := 0.0
var crown := Vector2.ZERO  # when nobody wears it
var hop := 0.0  # seconds left in the air
var facts := {"steals": 0, "jumps": 0}

var hud := Hud.new()
var seats := Seats.new()
var thumbs: Array = [Thumb.new(), Thumb.new(), Thumb.new(), Thumb.new()]

var _clock := 0.0
var _hop_from := Vector2.ZERO
var _goal := PackedFloat32Array([0, 0, 0, 0])  # where a computer means to run
var _plan := PackedFloat32Array([0, 0, 0, 0])  # seconds until it thinks again
var _miss := PackedFloat32Array([0, 0, 0, 0])
var _near := false
var _crown: ArrayMesh


func _ready() -> void:
	hud.setup(self, "hot_crown", "HOT CROWN", "")
	Shapes.prepare(self)
	seats.setup(hud)
	seats.started.connect(_begin)
	seats.released.connect(_let_go)
	restart()


func restart() -> void:
	phase = LOBBY
	wearer = -1
	seats.lobby()


static func side(seat: int) -> Vector2:
	return [Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1)][seat]


func _begin() -> void:
	phase = PLAY
	_clock = 0.0
	wearer = -1
	crown = Vector2.ZERO
	hop = 0.0
	heat = 0.0
	safe = 0.0
	_near = false
	facts = {"steals": 0, "jumps": 0}
	var skill := seats.skill()
	var turned := rng.randf() * TAU
	for seat in Seats.COUNT:
		at[seat] = side(seat) * 0.8
		by[seat] = Vector2.ZERO
		look[seat] = side(seat).angle() + turned
		spin[seat] = 1.0
		dizzy[seat] = 0.0
		worn[seat] = 0.0
		_plan[seat] = 0.0
		thumbs[seat].computer(skill)
		thumbs[seat].reset(false)
	hud.message.text = "First to %d" % GOAL
	hud.show_hint("Hold to run where your arrow points", 9.0)


## Every time you let go, the arrow turns the other way, so a small mistake
## takes a small correction.
func _let_go(seat: int) -> void:
	if phase == PLAY:
		spin[seat] = -spin[seat]


func body(seat: int) -> float:
	return BODY * (WIDER if seat == wearer else 1.0)


func advance(delta: float) -> void:
	if phase == LOBBY:
		return
	_clock += delta
	if phase == SHOWN:
		if _clock >= REST:
			phase = LOBBY
			seats.finish()
		return
	safe = maxf(0.0, safe - delta)
	for seat in Seats.COUNT:
		if not seats.human[seat]:
			seats.act(seat, wish(seat, delta))
	for seat in Seats.COUNT:
		_run(seat, delta)
	for a in Seats.COUNT:
		for b in range(a + 1, Seats.COUNT):
			_meet(a, b)
	if hop > 0.0:
		hop = maxf(0.0, hop - delta)
	elif wearer < 0:
		_pick_up()
	else:
		_wear(delta)


func _run(seat: int, delta: float) -> void:
	if dizzy[seat] > 0.0:
		dizzy[seat] = maxf(0.0, dizzy[seat] - delta)
		by[seat] *= maxf(0.0, 1.0 - SLIDE * delta)
	elif seats.held[seat]:
		var fast := RUN * (SLOWER if seat == wearer else 1.0)
		by[seat] = by[seat].lerp(Vector2.from_angle(look[seat]) * fast, minf(1.0, GRIP * delta))
	else:
		look[seat] = wrapf(look[seat] + TURN * spin[seat] * delta, -PI, PI)
		by[seat] *= maxf(0.0, 1.0 - SLIDE * delta)
	at[seat] += by[seat] * delta
	var wide := body(seat)
	for post in POSTS:
		var gap := at[seat] - post
		var far := gap.length()
		if far < POST + wide and far > 0.0001:
			var way := gap / far
			at[seat] = post + way * (POST + wide)
			by[seat] -= way * minf(0.0, by[seat].dot(way))
	var most := 1.0 - wide
	if absf(at[seat].x) > most:
		at[seat].x = signf(at[seat].x) * most
		by[seat].x = 0.0
	if absf(at[seat].y) > most:
		at[seat].y = signf(at[seat].y) * most
		by[seat].y = 0.0


func _meet(a: int, b: int) -> void:
	var gap := at[b] - at[a]
	var far := gap.length()
	var least := body(a) + body(b)
	if (a == wearer or b == wearer) and safe <= 0.0 and far < least + REACH:
		var thief := b if a == wearer else a
		if dizzy[thief] <= 0.0:
			_steal(thief)
	if far >= least or far < 0.0001:
		return
	var way := gap / far
	at[a] -= way * (least - far) / 2.0
	at[b] += way * (least - far) / 2.0
	var swap := (by[a] - by[b]).dot(way)
	if swap > 0.0:
		by[a] -= way * swap
		by[b] += way * swap


## The first to reach it. Equally near in one frame: chance decides, not the seat.
func _pick_up() -> void:
	var best := -1
	var least := 0.0
	for seat in Seats.COUNT:
		var over := at[seat].distance_to(crown) - body(seat) - 0.07 + rng.randf() * 0.002
		if dizzy[seat] <= 0.0 and over < least:
			least = over
			best = seat
	if best >= 0:
		_put_on(best)
		hud.play("good", 1.0)


func _steal(thief: int) -> void:
	var poor := wearer
	facts.steals += 1
	dizzy[poor] = DIZZY
	seats.light(poor, false)
	_put_on(thief)
	# Both fly apart, so the thief gets a head start.
	var way := (at[thief] - at[poor]).normalized()
	by[thief] = way * 1.5
	by[poor] = -way * 1.2
	hud.play("hit", 1.2)
	hud.shake(8)
	hud.buzz(25)
	hud.burst(place((at[thief] + at[poor]) / 2.0), Ui.ACCENT, 16)


func _put_on(seat: int) -> void:
	wearer = seat
	heat = 0.0
	safe = SAFE
	seats.light(seat)
	for other in Seats.COUNT:
		_plan[other] = minf(_plan[other], thumbs[other].late)


func _wear(delta: float) -> void:
	var before := int(worn[wearer])
	worn[wearer] += delta
	heat += delta
	if int(worn[wearer]) > before:
		seats.score(wearer, 1)
		hud.play("tick", 0.8 + 0.6 * worn[wearer] / GOAL)
		if seats.points[wearer] >= GOAL:
			phase = SHOWN
			_clock = 0.0
			hud.play("great")
			hud.burst(place(at[wearer]), Ui.ACCENT, 36)
			return
		if seats.points[wearer] == GOAL - 5:
			_near = true
			hud.show_hint("%s only 5 more!" % ["You need" if _alone(wearer) else Seats.NAMES[wearer] + " needs"], 3.0)
			hud.play("good", 1.4)
	if heat >= HEAT:
		_jump()


## Too hot: the crown leaps to where nobody is.
func _jump() -> void:
	facts.jumps += 1
	var poor := wearer
	_hop_from = at[poor]
	wearer = -1
	hop = HOP
	dizzy[poor] = DIZZY
	seats.light(poor, false)
	var best := -1.0
	for i in 14:
		var spot := Vector2(rng.randf_range(-0.82, 0.82), rng.randf_range(-0.82, 0.82))
		var room := 9.0
		for post in POSTS:
			if spot.distance_to(post) < POST + 0.14:
				room = -1.0
		for seat in Seats.COUNT:
			# Those behind may find it closer to them.
			room = minf(room, at[seat].distance_to(spot) * (1.0 + 0.5 * worn[seat] / GOAL))
		if room > best:
			best = room
			crown = spot
	hud.play("whoosh", 1.3)
	hud.burst(place(_hop_from), Color.WHITE, 12)
	if facts.jumps == 1:
		hud.show_hint("Too hot! The crown jumps away", 3.0)


func _alone(seat: int) -> bool:
	return seats.human[seat] and seats.human.count(true) == 1


# --- The computer -----------------------------------------------------------

## Should this seat hold its button now?
func wish(seat: int, delta: float) -> bool:
	var thumb: Thumb = thumbs[seat]
	_plan[seat] -= delta
	if _plan[seat] <= 0.0:
		_plan[seat] = thumb.late * rng.randf_range(0.8, 1.3)
		_goal[seat] = _way_to_go(seat)
		_miss[seat] = thumb.miss(rng) * TURN
		if thumb.slips(rng):
			_goal[seat] += rng.randf_range(-2.0, 2.0)
	if dizzy[seat] > 0.0:
		return false
	var off := angle_difference(look[seat], _goal[seat] + _miss[seat])
	if seats.held[seat]:
		return absf(off) < (0.75 if seat == wearer else 0.4)
	return absf(off) < 0.16


func _way_to_go(seat: int) -> float:
	if seat == wearer:
		return _way_out(seat)
	var to := crown
	if wearer >= 0:
		var far := at[seat].distance_to(at[wearer])
		to = at[wearer] + by[wearer] * minf(far, 0.8)
	var gap := to - at[seat]
	for post in POSTS:
		# Round a post, on the shorter side.
		var along := (post - at[seat]).dot(gap.normalized())
		if along > 0.0 and along < gap.length():
			var beside := post - at[seat] - gap.normalized() * along
			var room := POST + body(seat) + 0.03
			if beside.length() < room:
				var away := -beside.normalized() if beside.length() > 0.01 else gap.orthogonal().normalized()
				gap = post + away * room - at[seat]
				break
	return gap.angle()


## Of sixteen ways to flee, the one that ends furthest from everybody.
func _way_out(seat: int) -> float:
	var best := -INF
	var pick := look[seat]
	for i in 16:
		var angle := i * TAU / 16.0
		var way := Vector2.from_angle(angle)
		var worth := 0.0
		for far: float in [0.25, 0.55]:
			var spot := at[seat] + way * far
			var wide := body(seat)
			worth -= 4.0 * maxf(0.0, maxf(absf(spot.x), absf(spot.y)) - 1.0 + wide)
			for post in POSTS:
				if spot.distance_to(post) < POST + wide:
					worth -= 1.0
			for other in Seats.COUNT:
				if other != seat:
					worth -= 0.16 / maxf(0.08, spot.distance_to(at[other]) - 0.1)
		# Waiting for the arrow costs time as well.
		worth -= 0.25 * absf(angle_difference(look[seat], angle))
		if worth > best:
			best = worth
			pick = angle
	return pick


# --- Drawing ----------------------------------------------------------------

func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	queue_redraw()


func _unit() -> float:
	var here := seats.field().size
	return minf(here.x, here.y) / 2.0 - 4.0


func place(spot: Vector2) -> Vector2:
	return seats.field().get_center() + spot * _unit()


func _draw() -> void:
	if phase == LOBBY:
		return
	var unit := _unit()
	var room := Rect2(place(Vector2(-1, -1)), Vector2(unit, unit) * 2.0)
	Shapes.bar(self, room.grow(6.0), 26.0, Color.WHITE)
	Shapes.bar(self, room, 20.0, Color.BLACK)
	for post in POSTS:
		Shapes.disc(self, place(post), POST * unit, Color.WHITE)
		Shapes.disc(self, place(post), POST * unit - 6.0, Ui.DIM)
	for seat in Seats.COUNT:
		if seat != wearer:
			_draw_runner(seat, unit)
	if wearer >= 0:
		_draw_runner(wearer, unit)
		var hot := clampf((heat - HEAT + 2.0) / 2.0, 0.0, 1.0)
		var head := place(at[wearer]) + Vector2(sin(_clock * 60.0) * 5.0 * hot, -body(wearer) * unit * 0.92)
		_draw_crown(head, 34.0)
		if hot > 0.0:
			# Steam, faster and faster.
			for i in 3:
				var part := fposmod(_clock * (1.0 + hot) + i / 3.0, 1.0)
				Shapes.disc(self, head + Vector2((i - 1) * 24.0 + sin(part * 7.0) * 6.0, -30.0 - part * 46.0), 9.0 * (1.0 - part) + 2.0, Color.WHITE)
	else:
		var part := hop / HOP
		var here := place(_hop_from.lerp(crown, 1.0 - part) if hop > 0.0 else crown)
		if hop > 0.0:
			Shapes.ring(self, place(crown), 46.0, 0.15, Ui.ACCENT)
		var lift := sin(part * PI)
		_draw_crown(here - Vector2(0, lift * 90.0), 34.0 + lift * 14.0 + (sin(_clock * 6.0) * 3.0 if hop <= 0.0 else 0.0))


func _draw_runner(seat: int, unit: float) -> void:
	var here := place(at[seat])
	var size := body(seat) * unit
	if phase == SHOWN and seat == wearer:
		here.y -= absf(sin(_clock * 9.0)) * 26.0
	var way := Vector2.from_angle(look[seat] + (_clock * 16.0 if dizzy[seat] > 0.0 else 0.0))
	var wing := way.orthogonal() * size * 0.5
	var push := 8.0 if seats.held[seat] else 0.0
	var tip := here + way * (size + 34.0 + push)
	var root := here + way * (size + 6.0 + push)
	if dizzy[seat] > 0.0:
		for i in 3:
			Shapes.disc(self, here + Vector2.from_angle(_clock * 9.0 + i * TAU / 3.0) * (size + 14.0), 6.0, Color.WHITE)
	else:
		draw_primitive(PackedVector2Array([tip + way * 7.0, root + wing * 1.35 - way * 4.0, root - wing * 1.35 - way * 4.0]), PackedColorArray([Color.BLACK]), PackedVector2Array())
		draw_primitive(PackedVector2Array([tip, root + wing, root - wing]), PackedColorArray([Color.WHITE]), PackedVector2Array())
		if not seats.held[seat]:
			# A tail behind the arrow shows which way it turns.
			for i in 3:
				Shapes.disc(self, here + way.rotated(-spin[seat] * (0.62 + i * 0.24)) * (size + 16.0), 5.0 - i, Color.WHITE)
	Shapes.disc(self, here, size + 5.0, Color.BLACK)
	Shapes.disc(self, here, size, Color.WHITE)
	Shapes.disc(self, here, size - 5.0, Color.BLACK)
	Seats.mark(self, seat, here, size * 0.6)


## Three points and a band, its foot at `foot`.
func _draw_crown(foot: Vector2, size: float) -> void:
	if _crown == null:
		_crown = _make_crown()
	draw_mesh(_crown, null, Transform2D(0.0, Vector2(size, size), 0.0, foot))


## Made once: working out a polygon in every frame is slow.
static func _make_crown() -> ArrayMesh:
	var spots := PackedVector2Array()
	var tones := PackedColorArray()
	for back in [true, false]:
		var shape := PackedVector2Array()
		for point: Vector2 in [Vector2(-0.8, 0.35), Vector2(-1, -0.75), Vector2(-0.42, -0.2), Vector2(0, -1), Vector2(0.42, -0.2), Vector2(1, -0.75), Vector2(0.8, 0.35)]:
			shape.append(point + ((point - Vector2(0, -0.2)).normalized() * 0.2 if back else Vector2.ZERO))
		for i in Geometry2D.triangulate_polygon(shape):
			spots.append(shape[i])
			tones.append(Color.BLACK if back else Ui.ACCENT)
	for corner: Vector2 in [Vector2(-0.8, 0.04), Vector2(0.8, 0.04), Vector2(0.8, 0.16), Vector2(-0.8, 0.04), Vector2(0.8, 0.16), Vector2(-0.8, 0.16)]:
		spots.append(corner)
		tones.append(Color.BLACK)
	var parts := []
	parts.resize(Mesh.ARRAY_MAX)
	parts[Mesh.ARRAY_VERTEX] = spots
	parts[Mesh.ARRAY_COLOR] = tones
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)
	return mesh
