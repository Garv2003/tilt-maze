extends "res://shared/board_race.gd"
## Ludo: a six brings a piece out, the exact number brings it home. Land on
## others to send them back, except on the marked squares.

const TRACK := 52
const LANE := 51  # steps after which a piece turns into its own lane
const HOME := 56
const YARD := -1
const NEXT_SAFE := 8  # from each start square to the next marked one
## The computer weighs its moves by these.
const GAIN := {"hit": 60.0, "home": 45.0, "out": 34.0, "lane": 26.0, "safe": 20.0, "flee": 0.9, "risk": 0.9}
const SHADES := [Color(1, 1, 1), Color(0.86, 0.86, 0.86), Color(0.74, 0.74, 0.74), Color(0.64, 0.64, 0.64)]

var quick := true  # two pieces each, one of them already out
var steps: Array = [[], [], [], []]  # of each piece: YARD, then 0 to HOME

var _mode := Ui.button("", Ui.Kind.OUTLINE)
var _squares: Array[Vector2i] = []


func _init() -> void:
	# One quarter of the way round, then the same turned three times.
	var part: Array[Vector2i] = []
	for y in range(13, 8, -1):
		part.append(Vector2i(6, y))
	for x in range(5, -1, -1):
		part.append(Vector2i(x, 8))
	part.append(Vector2i(0, 7))
	part.append(Vector2i(0, 6))
	for who in 4:
		for at in part:
			_squares.append(_turned(at, who))


func _ready() -> void:
	_mode.focus_mode = Control.FOCUS_NONE
	_mode.pressed.connect(func() -> void:
		quick = not quick
		hud.play("tap")
		place_pieces()
		_changed = true
		queue_redraw())
	open_race("ludo", "Ludo")
	hud.add_child(_mode)
	hud.move_child(_mode, 1)


func refresh() -> void:
	super()
	_mode.visible = seats.waiting
	if _mode.visible:
		_mode.text = "Quick: 2 pieces" if quick else "Full: 4 pieces"
		_mode.position = seats.field().get_center() + Vector2(-_mode.size.x / 2.0, 76.0)


static func _turned(at: Vector2i, quarters: int) -> Vector2i:
	for i in quarters:
		at = Vector2i(14 - at.y, at.x)
	return at


func place_pieces() -> void:
	for who in 4:
		steps[who] = [0, YARD] if quick else [YARD, YARD, YARD, YARD]


## The square of the ring a piece stands on, or -1.
static func ring_of(who: int, step: int) -> int:
	return (who * 13 + step) % TRACK if step >= 0 and step < LANE else -1


static func is_safe(ring: int) -> bool:
	return ring % 13 == 0 or ring % 13 == NEXT_SAFE


## The middle of a step, in squares of the board.
func spot(who: int, piece: int, step: int) -> Vector2:
	if step == YARD:
		var off := Vector2(1.5 + (piece % 2) * 2.0, 10.5 + (piece / 2) * 2.0)
		if quick:
			off = Vector2(1.5 + piece * 2.0, 11.5)
		return _round(off + Vector2(0.5, 0.5), who)
	if step < LANE:
		return Vector2(_squares[ring_of(who, step)]) + Vector2(0.5, 0.5)
	if step < HOME:
		return Vector2(_turned(Vector2i(7, 13 - (step - LANE)), who)) + Vector2(0.5, 0.5)
	return _round(Vector2(6.65 + (piece % 2) * 0.7, 8.62 - (piece / 2) * 0.55), who)


static func _round(at: Vector2, quarters: int) -> Vector2:
	for i in quarters:
		at = Vector2(15.0 - at.y, at.x)
	return at


static func after_roll(step: int, by: int) -> int:
	if step == YARD:
		return 0 if by == 6 else YARD
	return step + by if step + by <= HOME else step


func moves(who: int, by: int) -> Array[int]:
	var found: Array[int] = []
	var seen := []
	for piece in steps[who].size():
		var step: int = steps[who][piece]
		# Two pieces on one square are the same choice.
		if after_roll(step, by) != step and not seen.has(step):
			seen.append(step)
			found.append(piece)
	return found


## Whom a piece would send home by stopping at this step: [seat, piece] pairs.
func hits(who: int, step: int) -> Array:
	var found := []
	var ring := ring_of(who, step)
	if ring < 0 or is_safe(ring):
		return found
	for other in 4:
		for piece in steps[other].size():
			if other != who and ring_of(other, steps[other][piece]) == ring:
				found.append([other, piece])
	return found


func move(who: int, piece: int, by: int) -> bool:
	var from: int = steps[who][piece]
	var to := after_roll(from, by)
	var sent := hits(who, to)
	var way := [spot(who, piece, from)]
	for step in range(maxi(from + 1, 0), to + 1):
		way.append(spot(who, piece, step))
	hop(who, piece, way, 0.09)
	steps[who][piece] = to
	for pair in sent:
		var old: int = steps[pair[0]][pair[1]]
		steps[pair[0]][pair[1]] = YARD
		slide(pair[0], pair[1], PackedVector2Array([spot(pair[0], pair[1], old), spot(pair[0], pair[1], YARD)]), 0.4, _show_hit.bind(who, pair[0], to))
	if to == HOME:
		after(_show_home.bind(who))
	return not sent.is_empty() or to == HOME


func _show_hit(who: int, whose: int, step: int) -> void:
	hud.play("hit")
	hud.shake(7.0)
	hud.burst(_screen(spot(who, 0, step)), Ui.ACCENT if seats.human[who] else Color.WHITE, 16)
	if seats.human[who] or seats.human[whose]:
		hud.buzz(50)
	hud.message.text = "%s sent home" % Seats.NAMES[whose]
	seats.badge(whose, standing(whose))


func _show_home(who: int) -> void:
	hud.play("great" if seats.human[who] else "good")
	hud.burst(_screen(Vector2(7.5, 7.5)), Ui.ACCENT, 20)
	hud.message.text = "One home"


func has_won(who: int) -> bool:
	return steps[who].all(func(step: int) -> bool: return step == HOME)


func why_stuck(who: int, by: int) -> String:
	for step in steps[who]:
		if step >= 0 and step < HOME:
			return "%d is too far" % by
	return "You need a six" if seats.human[who] else "Needs a six"


func standing(who: int) -> String:
	return "%d/%d" % [steps[who].count(HOME), steps[who].size()]


func summary() -> String:
	var lines := PackedStringArray()
	for who in 4:
		if who != winner:
			lines.append("%s %s" % [Seats.NAMES[who], standing(who)])
	return "Home: " + ",  ".join(lines)


## How many pieces of others could hit this square with their next throw.
func threats(who: int, step: int) -> int:
	var ring := ring_of(who, step)
	if ring < 0 or is_safe(ring):
		return 0
	var count := 0
	for other in 4:
		if other == who:
			continue
		for theirs in steps[other]:
			var at := ring_of(other, theirs)
			var gap := posmod(ring - at, TRACK)
			if at >= 0 and gap >= 1 and gap <= 6 and theirs + gap < LANE:
				count += 1
	return count


## Weighs each move; a weaker computer often just takes any of them.
func think(who: int, by: int, choices: Array[int]) -> int:
	if rng.randf() < 0.55 * (1.0 - seats.skill()):
		return choices[rng.randi_range(0, choices.size() - 1)]
	return wisest(who, by, choices)


func wisest(who: int, by: int, choices: Array[int]) -> int:
	var best := choices[0]
	var most := -INF
	for piece in choices:
		var from: int = steps[who][piece]
		var to := after_roll(from, by)
		var worth := to * 0.12
		for pair in hits(who, to):
			worth += GAIN.hit + steps[pair[0]][pair[1]] * 0.8
		if to == HOME:
			worth += GAIN.home
		elif from == YARD:
			worth += GAIN.out
		elif to >= LANE and from < LANE:
			worth += GAIN.lane
		elif to < LANE and is_safe(ring_of(who, to)):
			worth += GAIN.safe
		worth += threats(who, from) * GAIN.flee * maxi(from, 4)
		worth -= threats(who, to) * GAIN.risk * maxi(to, 4)
		if worth > most:
			most = worth
			best = piece
	return best


func _screen(at: Vector2) -> Vector2:
	return board.position + at * board.size.x / 15.0


func piece_at(who: int, piece: int) -> Vector2:
	return _screen(spot(who, piece, steps[who][piece]))


func draw_board() -> void:
	var cell := board.size.x / 15.0
	for who in 4:
		var yard := _box(Vector2(0, 9), Vector2(6, 15), who)
		draw_rect(yard.grow(-4.0), SHADES[who], false, 5.0)
		for piece in 2 if quick else 4:
			Shapes.ring(self, _screen(spot(who, piece, YARD)), cell * 0.82, 0.1, Ui.DIM)
		# The lane home and the middle.
		for step in range(LANE, HOME):
			_tile(_turned(Vector2i(7, 13 - (step - LANE)), who), SHADES[who] * Color(0.42, 0.42, 0.42))
		var corners := PackedVector2Array([Vector2(6, 9), Vector2(9, 9), Vector2(7.5, 7.5)])
		for i in 3:
			corners[i] = _screen(_round(corners[i], who))
		draw_colored_polygon(corners, SHADES[who] * Color(0.42, 0.42, 0.42))
		corners.append(corners[0])
		draw_polyline(corners, Color.BLACK, 4.0)
	for ring in TRACK:
		var start := ring % 13 == 0
		_tile(_squares[ring], Color(0.3, 0.3, 0.3) if is_safe(ring) else Color(0.17, 0.17, 0.17))
		var at := _screen(Vector2(_squares[ring]) + Vector2(0.5, 0.5))
		if start:
			Seats.mark(self, ring / 13, at, cell * 0.26, Color(0.62, 0.62, 0.62), Color(0.3, 0.3, 0.3))
		elif is_safe(ring):
			_star(at, cell * 0.34, Color(0.62, 0.62, 0.62))


func _box(from: Vector2, to: Vector2, who: int) -> Rect2:
	var a := _screen(_round(from, who))
	var b := _screen(_round(to, who))
	return Rect2(a.min(b), (a - b).abs())


func _tile(at: Vector2i, color: Color) -> void:
	color.a = 1.0
	draw_rect(Rect2(_screen(Vector2(at)), board.size / 15.0).grow(-1.5), color)


func _star(at: Vector2, radius: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 10:
		points.append(at + Vector2.UP.rotated(i * PI / 5.0) * radius * (1.0 if i % 2 == 0 else 0.45))
	draw_colored_polygon(points, color)


func draw_pieces(canvas: CanvasItem) -> void:
	if phase == Phase.LOBBY:
		return
	var cell := board.size.x / 15.0
	var crowd := {}
	for who in 4:
		for piece in steps[who].size():
			if not moving(who, piece):
				var key := spot(who, piece, steps[who][piece])
				crowd[key] = crowd.get(key, []) + [[who, piece]]
	for key in crowd:
		var here: Array = crowd[key]
		for i in here.size():
			var off := Vector2.ZERO
			var radius := cell * (0.36 if here.size() == 1 else 0.27)
			if steps[here[i][0]][here[i][1]] == YARD:
				radius = cell * 0.5
			if here.size() > 1:
				off = Vector2.from_angle(TAU * i / here.size() + PI) * cell * (0.24 if here.size() < 4 else 0.32)
			_man(canvas, here[i][0], here[i][1], _screen(key + off / cell), radius)
	for who in 4:
		for piece in steps[who].size():
			if moving(who, piece):
				_man(canvas, who, piece, _screen(shown_at(who, piece, spot(who, piece, steps[who][piece]))), cell * 0.42)


func _man(canvas: CanvasItem, who: int, piece: int, at: Vector2, radius: float) -> void:
	var can: bool = who == seat and phase == Phase.CHOOSE and options.has(piece)
	if can:
		var cell := board.size.x / 15.0
		Shapes.disc(canvas, at, cell * 0.66, Color.BLACK)
		Shapes.ring(canvas, at, cell * 0.64, 0.2 if not _keys or options[cursor] != piece else 0.4, Ui.ACCENT)
	else:
		Shapes.disc(canvas, at, radius * 1.35, Color.BLACK)
	var ink: Color = Ui.ACCENT if can or who == seat and moving(who, piece) else SHADES[who]
	Seats.mark(canvas, who, at, radius, ink)
