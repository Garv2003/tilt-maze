extends Node2D
## Land Loop: everybody rides on and on, and a tap turns a corner, always to the
## right. Leave your land, draw a loop and come home to own all that is inside.
## Whoever crosses your line on the way sends you home without it.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Seats := preload("res://shared/seats.gd")
const Shapes := preload("res://shared/shapes.gd")
const Thumb := preload("res://shared/thumb.gd")

const N := 24  # cells along a side
const SPEED := 5.6  # cells a second
const LATE := 0.4  # part of a cell in which a turn still starts from it
const SECONDS := 75.0
const HOME_REST := 1.1
const STAR := 5  # points for a loop round the star
const STAR_FIRST := 9.0
const STAR_AGAIN := 9.0
const REST := 2.6
const TRIES := 12  # loops a player thinks of

enum { PLAY, SHOWN, LOBBY }

var rng := RandomNumberGenerator.new()
var phase := LOBBY
var clock := 0.0
var land := PackedByteArray()  # 0 nobody's, seat + 1
var line := PackedByteArray()  # the same for the lines being drawn
var trail: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
var cell: Array[Vector2i] = [Vector2i.ZERO, Vector2i.ZERO, Vector2i.ZERO, Vector2i.ZERO]
var way: Array[Vector2i] = [Vector2i.UP, Vector2i.UP, Vector2i.UP, Vector2i.UP]
var go := 0.0  # part of the way to the next cell, the same for all
var resting := PackedFloat32Array([0, 0, 0, 0])
var star := Vector2i(-1, -1)
var stars: Array[int] = [0, 0, 0, 0]
var facts := {"loops": 0, "cuts": 0, "stars": 0, "biggest": 0}

var hud := Hud.new()
var seats := Seats.new()
var thumbs: Array = [Thumb.new(), Thumb.new(), Thumb.new(), Thumb.new()]

var _taps: Array[int] = [0, 0, 0, 0]
var _turned := PackedFloat32Array([0, 0, 0, 0])  # just turned by the wall
var _castle := PackedByteArray()  # nobody can take these cells
var _star_in := 0.0
var _route: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
var _thought: Array[bool] = [false, false, false, false]
var _miss := PackedFloat32Array([0, 0, 0, 0])
var _scared: Array[bool] = [false, false, false, false]
var _look := PackedFloat32Array([0, 0, 0, 0])
var _nerve := 1.0  # poor computers are too greedy
var _tries := TRIES  # of a computer: fewer make a worse player
var _busy := false  # one computer thinks a frame
var _down := PackedFloat32Array([0, 0, 0, 0])
var _tick_left := 0
var _ground := Node2D.new()
var _paint: Array[Texture2D] = []
var _flash: Array[Rect2i] = []
var _flash_left := 0.0
var _puffs: Array[Dictionary] = []


func _ready() -> void:
	hud.setup(self, "land_loop", "LAND LOOP", "")
	Shapes.prepare(self)
	land.resize(N * N)
	line.resize(N * N)
	_castle.resize(N * N)
	for seat in Seats.COUNT:
		_paint.append(_pattern(seat))
	_ground.show_behind_parent = true
	_ground.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_ground.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_ground.draw.connect(_draw_ground)
	add_child(_ground)
	get_viewport().size_changed.connect(_ground.queue_redraw)
	seats.setup(hud)
	seats.started.connect(_begin)
	seats.pressed.connect(tap)
	restart()


func restart() -> void:
	phase = LOBBY
	_puffs.clear()
	_flash_left = 0.0
	seats.lobby()
	_ground.queue_redraw()


static func index(at: Vector2i) -> int:
	return at.x + at.y * N


static func inside(at: Vector2i) -> bool:
	return at.x >= 0 and at.y >= 0 and at.x < N and at.y < N


static func right_of(to: Vector2i) -> Vector2i:
	return Vector2i(-to.y, to.x)


## Every seat sees the same board, turned by a quarter.
static func home(seat: int) -> Vector2i:
	var at := Vector2i(4, N - 5)
	for i in seat:
		at = Vector2i(N - 1 - at.y, at.x)
	return at


func _begin() -> void:
	phase = PLAY
	clock = 0.0
	go = 0.0
	land.fill(0)
	line.fill(0)
	_castle.fill(0)
	star = Vector2i(-1, -1)
	_star_in = STAR_FIRST
	_tick_left = 10
	facts = {"loops": 0, "cuts": 0, "stars": 0, "biggest": 0}
	var skill := seats.skill()
	_nerve = lerpf(0.3, 0.75, skill)
	_tries = int(lerpf(3.0, 11.0, skill))
	for seat in Seats.COUNT:
		stars[seat] = 0
		for x in range(-1, 2):
			for y in range(-1, 2):
				var at := index(home(seat) + Vector2i(x, y))
				land[at] = seat + 1
				_castle[at] = 1
		_send_home(seat)
		resting[seat] = 0.0
		thumbs[seat].computer(skill)
	_count()
	hud.message.text = str(int(SECONDS))
	hud.show_hint("Tap to turn. Draw a loop and come home", 9.0)
	_ground.queue_redraw()


func _send_home(seat: int) -> void:
	for at in trail[seat]:
		line[at] = 0
	trail[seat].clear()
	cell[seat] = home(seat)
	way[seat] = Vector2i.UP
	for i in seat:
		way[seat] = right_of(way[seat])
	_taps[seat] = 0
	_turned[seat] = 0.0
	resting[seat] = HOME_REST
	_route[seat].clear()
	_thought[seat] = false
	_scared[seat] = false


## A tap turns right at once, or at the next cell when it comes late in this one.
func tap(seat: int) -> void:
	if phase != PLAY or resting[seat] > 0.0:
		return
	if _turned[seat] > 0.0:
		# The wall did it already.
		_turned[seat] = 0.0
		return
	if _taps[seat] == 0 and go < LATE:
		_turn(seat)
	elif _taps[seat] < 2:
		_taps[seat] += 1
	if seats.human[seat]:
		hud.play("tick", 1.0 + seat * 0.1)


func _turn(seat: int) -> void:
	way[seat] = right_of(way[seat])
	while not inside(cell[seat] + way[seat]):
		way[seat] = right_of(way[seat])


func advance(delta: float) -> void:
	_flash_left = maxf(0.0, _flash_left - delta)
	for i in range(_puffs.size() - 1, -1, -1):
		_puffs[i].left -= delta
		if _puffs[i].left <= 0.0:
			_puffs.remove_at(i)
	if phase == LOBBY:
		return
	clock += delta
	if phase == SHOWN:
		if clock >= REST:
			phase = LOBBY
			seats.finish()
		return
	_busy = false
	for seat in Seats.COUNT:
		resting[seat] = maxf(0.0, resting[seat] - delta)
		_turned[seat] = maxf(0.0, _turned[seat] - delta)
		if not seats.human[seat]:
			seats.act(seat, wish(seat, delta))
	go += SPEED * delta
	if go >= 1.0:
		go -= 1.0
		_step()
	if star.x < 0:
		_star_in -= delta
		if _star_in <= 0.0:
			_place_star()
	var left := ceili(SECONDS - clock)
	if hud.message.text != str(left):
		hud.message.text = str(maxi(left, 0))
		if left <= _tick_left and left > 0:
			_tick_left = left - 1
			hud.play("tick", 1.5)
			if left == 10:
				hud.show_hint("10 seconds left!", 2.5)
	if clock >= SECONDS:
		_end()


## All riders enter their next cell at the same moment.
func _step() -> void:
	var moved: Array[bool] = [false, false, false, false]
	for seat in Seats.COUNT:
		if resting[seat] <= 0.0:
			moved[seat] = true
			cell[seat] += way[seat]
	# First who crossed whom, for everybody at once, so no seat has an advantage.
	var cut: Array[int] = []
	for seat in Seats.COUNT:
		if trail[seat].is_empty():
			continue
		for other in Seats.COUNT:
			if other != seat and moved[other] and (line[index(cell[other])] == seat + 1
					or cell[other] == cell[seat] and land[index(cell[seat])] != seat + 1):
				cut.append(seat)
				if seats.human[other]:
					hud.buzz(20)
				break
	for seat in cut:
		_cut(seat)
	for seat in Seats.COUNT:
		if not moved[seat] or seat in cut:
			continue
		var here := index(cell[seat])
		if land[here] == seat + 1:
			if not trail[seat].is_empty():
				_claim(seat)
		elif line[here] == seat + 1:
			# Over the own line: the knot falls off.
			while trail[seat][-1] != here:
				line[trail[seat][-1]] = 0
				trail[seat].resize(trail[seat].size() - 1)
		else:
			trail[seat].append(here)
			line[here] = seat + 1
		_turned[seat] = 0.0
		if _taps[seat] > 0:
			_taps[seat] -= 1
			_turn(seat)
		elif not inside(cell[seat] + way[seat]):
			_turn(seat)
			_turned[seat] = 0.17
		if not _route[seat].is_empty() and _route[seat][0] == here:
			_route[seat].remove_at(0)


func _cut(seat: int) -> void:
	facts.cuts += 1
	_puffs.append({"at": Vector2(cell[seat]), "left": 0.7, "seat": seat})
	hud.burst(place(cell[seat]), Color.WHITE, 18)
	hud.play("hit", 0.9)
	hud.shake(8)
	if seats.human[seat]:
		hud.buzz(40)
	if facts.cuts == 1:
		hud.show_hint("Cut! Your line is gone", 2.5)
	_send_home(seat)


## Home again: the line becomes land, and so does all it closes in.
func _claim(seat: int) -> void:
	var before := land.duplicate()
	for at in trail[seat]:
		if _castle[at] == 0:
			land[at] = seat + 1
		line[at] = 0
	trail[seat].clear()
	# What the edge of the board can reach stays as it was.
	var open := PackedByteArray()
	open.resize(N * N)
	var todo := PackedInt32Array()
	for i in N:
		for at: int in [i, i + N * (N - 1), i * N, i * N + N - 1]:
			if land[at] != seat + 1 and open[at] == 0:
				open[at] = 1
				todo.append(at)
	while not todo.is_empty():
		var at := todo[-1]
		todo.resize(todo.size() - 1)
		var x := at % N
		if x > 0 and open[at - 1] == 0 and land[at - 1] != seat + 1:
			open[at - 1] = 1
			todo.append(at - 1)
		if x < N - 1 and open[at + 1] == 0 and land[at + 1] != seat + 1:
			open[at + 1] = 1
			todo.append(at + 1)
		if at >= N and open[at - N] == 0 and land[at - N] != seat + 1:
			open[at - N] = 1
			todo.append(at - N)
		if at < N * (N - 1) and open[at + N] == 0 and land[at + N] != seat + 1:
			open[at + N] = 1
			todo.append(at + N)
	var many := 0
	_flash.clear()
	for y in N:
		var from := -1
		for x in N + 1:
			var at := x + y * N
			var new := false
			if x < N:
				if open[at] == 0 and _castle[at] == 0:
					land[at] = seat + 1
				new = land[at] == seat + 1 and before[at] != seat + 1
				many += int(new)
			if new and from < 0:
				from = x
			elif not new and from >= 0:
				_flash.append(Rect2i(from, y, x - from, 1))
				from = -1
	_flash_left = 0.35
	facts.loops += 1
	facts.biggest = maxi(facts.biggest, many)
	if star.x >= 0 and land[index(star)] == seat + 1:
		stars[seat] += 1
		facts.stars += 1
		hud.burst(place(star), Ui.ACCENT, 30)
		hud.play("great")
		hud.show_hint("%s got the star: %d extra" % [Seats.NAMES[seat], STAR], 2.5)
		star = Vector2i(-1, -1)
		_star_in = STAR_AGAIN
	elif many >= 40:
		hud.play("great", 0.9)
		hud.shake(6)
	else:
		hud.play("good", clampf(0.8 + many * 0.02, 0.8, 1.5))
	_count()
	_ground.queue_redraw()


func _count() -> void:
	for seat in Seats.COUNT:
		var now := roundi(100.0 * land.count(seat + 1) / (N * N)) + stars[seat] * STAR
		if now != seats.points[seat]:
			seats.score(seat, now - seats.points[seat])


## Away from everybody's land if possible, and never close to one home.
func _place_star() -> void:
	var best := -1.0
	for i in 20:
		var at := Vector2i(rng.randi_range(4, N - 5), rng.randi_range(4, N - 5))
		var whose := land[index(at)]
		if _castle[index(at)] == 1:
			continue
		var worth := 6.0 if whose == 0 else 0.0
		for seat in Seats.COUNT:
			# Those with little land may find it nearer.
			var far := Vector2(at - home(seat)).length()
			worth = minf(worth, far) if far < 6.0 else worth
			if whose == seat + 1:
				worth -= seats.points[seat] * 0.1
		worth += rng.randf()
		if worth > best:
			best = worth
			star = at
	if star.x < 0:
		_star_in = 1.0
		return
	hud.play("open", 1.2)
	if facts.stars == 0:
		hud.show_hint("Loop round the star for %d extra" % STAR, 4.0)


func _end() -> void:
	phase = SHOWN
	clock = 0.0
	hud.message.text = "Time!"
	var top: int = seats.points.max()
	for seat in Seats.COUNT:
		seats.light(seat, seats.points[seat] == top)
	hud.play("great")
	hud.shake(8)


# --- The computer -----------------------------------------------------------

## Should this seat hold its button now? It thinks of a loop, then taps at the
## corners of it, a little early or late.
func wish(seat: int, delta: float) -> bool:
	if phase != PLAY or resting[seat] > 0.0:
		return false
	_down[seat] -= delta
	if _down[seat] > 0.0:
		return true
	if not _busy:
		_look[seat] -= delta
		if _look[seat] <= 0.0:
			# A poor computer notices danger late.
			_look[seat] = thumbs[seat].late * (1.0 if seats.human[seat] else 1.0 / _nerve)
			_check_danger(seat)
		if not _thought[seat] and _taps[seat] == 0:
			_busy = true
			_think(seat)
	if _route[seat].is_empty():
		# A plan that is done, or was missed.
		_thought[seat] = false
		return false
	var turn := _route[seat][0]
	var here := index(cell[seat])
	var rest := 9.0
	if inside(cell[seat] + way[seat]) and index(cell[seat] + way[seat]) == turn:
		rest = 1.0 - go
	elif here == turn:
		rest = -go
	elif not _on_the_way(seat, turn):
		_route[seat].clear()
		_thought[seat] = false
		return false
	if rest <= 0.1 - _miss[seat] * SPEED:
		_route[seat].remove_at(0)
		_miss[seat] = thumbs[seat].miss(rng)
		_down[seat] = 0.06
		return true
	return false


func _on_the_way(seat: int, turn: int) -> bool:
	var gap := Vector2i(turn % N, turn / N) - cell[seat]
	return gap.sign() == way[seat]


## Somebody is closer to the line than this rider is to home.
func _check_danger(seat: int) -> void:
	if trail[seat].is_empty() or _scared[seat]:
		return
	var far := _steps_home(seat)
	for other in Seats.COUNT:
		if other == seat or resting[other] > 0.0:
			continue
		for i in range(0, trail[seat].size(), 3):
			var at := trail[seat][i]
			if absi(at % N - cell[other].x) + absi(at / N - cell[other].y) < mini(far, 9):
				_scared[seat] = true
				_thought[seat] = false
				_route[seat].clear()
				return


func _steps_home(seat: int) -> int:
	var gap := home(seat) - cell[seat]
	return absi(gap.x) + absi(gap.y)


## Thinks of some loops with up to three corners and takes the best.
func _think(seat: int) -> void:
	_thought[seat] = true
	var thumb: Thumb = thumbs[seat]
	var fear := rng.randf_range(0.6, 1.4) * (1.0 if seats.human[seat] else _nerve)
	var blind := thumb.slips(rng)
	var best := -INF
	var out := not trail[seat].is_empty()
	for i in TRIES if seats.human[seat] else _tries:
		var most := 4 if _scared[seat] else 10
		var a := rng.randi_range(0 if out else 1, most)
		var b := rng.randi_range(1, most)
		var c := rng.randi_range(1, 13)
		var found := _try(seat, a, b, c, fear)
		var worth: float = found[0]
		if blind:
			worth = rng.randf()
		if worth > best:
			best = worth
			_route[seat] = found[1]
	_miss[seat] = thumb.miss(rng)


## Rides a loop in mind: [worth, the cells where it turns].
func _try(seat: int, a: int, b: int, c: int, fear: float) -> Array:
	var mine := seat + 1
	var at := cell[seat] + way[seat]  # the first cell where a turn is still possible
	var to := way[seat]
	var turns := PackedInt32Array()
	var legs := [a, b, c, 99]
	var leg := 0
	var left: int = legs[0]
	var out := trail[seat].size()
	var worth := 0.0
	var first := Vector2i(-1, -1)
	var last := at
	var area := 0
	if out > 0:
		first = Vector2i(trail[seat][0] % N, trail[seat][0] / N)
		var before := first
		for i in range(1, out):
			var point := Vector2i(trail[seat][i] % N, trail[seat][i] / N)
			area += before.x * point.y - point.x * before.y
			before = point
		last = before
	var home_again := false
	var star_right := 0
	var threat := 99
	for other in Seats.COUNT:
		if other != seat and resting[other] <= 0.0:
			threat = mini(threat, absi(cell[other].x - at.x) + absi(cell[other].y - at.y))
	var steps := 0
	for i in 34:
		steps = i
		if not inside(at):
			return [-90.0 + rng.randf(), turns]
		var here := index(at)
		if land[here] == mine:
			if out > 0:
				home_again = true
				area += last.x * at.y - at.x * last.y
				last = at
				break
		else:
			if out == 0:
				first = at
				last = at
			out += 1
			area += last.x * at.y - at.x * last.y
			last = at
			if line[here] != 0 and line[here] != mine:
				# Cutting somebody is worth a detour, if they are still out.
				var other := line[here] - 1
				if i < _steps_home(other):
					worth += 14.0
		if left <= 0 and leg < 3:
			turns.append(here)
			to = right_of(to)
			leg += 1
			left = legs[leg]
		elif not inside(at + to):
			# The wall turns for free.
			to = right_of(to)
			if leg < 3:
				leg += 1
				left = legs[leg]
		if star.x >= 0:
			# Inside a loop to the right is always on the right.
			var gap := star - at
			star_right += int(gap.x * -to.y + gap.y * to.x > 0) - int(gap.x * -to.y + gap.y * to.x <= 0)
		at += to
		left -= 1
	if not home_again:
		return [-60.0 - out + rng.randf(), turns]
	area += last.x * first.y - first.x * last.y
	worth += absf(area) * 0.5 + out * 0.5
	if star_right > 0 and out > 6 and star_right >= out - 2:
		worth += 22.0
	# What it brings a step, times the odds of getting home with it.
	worth *= exp(-fear * out * (0.1 if threat < out else 0.055)) / (steps + 5.0) * 10.0
	if _scared[seat]:
		worth = -out + rng.randf()
	return [worth, turns]


# --- Drawing ----------------------------------------------------------------

func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	queue_redraw()


func _size() -> float:
	var here := seats.field().size
	return floorf((minf(here.x, here.y) - 10.0) / N)


## The middle of a cell on the screen.
func place(at: Vector2) -> Vector2:
	return seats.field().get_center() + (at - Vector2(N - 1, N - 1) / 2.0) * _size()


## Land is told apart by its pattern: plain, small squares, stripes, dots.
static func _pattern(seat: int) -> Texture2D:
	var side := 32
	var image := Image.create_empty(side, side, false, Image.FORMAT_RGB8)
	for y in side:
		for x in side:
			var off := Vector2(x + 0.5, y + 0.5) - Vector2(16, 16)
			var on := 0.0
			match seat:
				0:
					on = 0.62
				1:
					var far := maxf(absf(off.x), absf(off.y))
					on = clampf(11.0 - far, 0.0, 1.0) * clampf(far - 4.0, 0.0, 1.0)
				2:
					on = clampf(6.0 - absf(fposmod(x + y, 32.0) - 16.0), 0.0, 1.0)
				3:
					on = clampf(7.5 - off.length(), 0.0, 1.0)
			var tone := on if seat == 0 else lerpf(0.13, 0.74, on)
			image.set_pixel(x, y, Color(tone, tone, tone))
	return ImageTexture.create_from_image(image)


## Drawn again only when land changes hands.
func _draw_ground() -> void:
	if phase == LOBBY:
		return
	var size := _size()
	var from := place(Vector2(-0.5, -0.5))
	_ground.draw_rect(Rect2(from, Vector2(N, N) * size).grow(5.0), Color.WHITE)
	_ground.draw_rect(Rect2(from, Vector2(N, N) * size), Color.BLACK)
	for seat in Seats.COUNT:
		for y in N:
			var start := -1
			for x in N + 1:
				var own := x < N and land[x + y * N] == seat + 1
				if own and start < 0:
					start = x
				elif not own and start >= 0:
					_ground.draw_texture_rect_region(_paint[seat], Rect2(from + Vector2(start, y) * size, Vector2(x - start, 1) * size),
						Rect2(start * 32, y * 32, (x - start) * 32, 32))
					start = -1
	# A clear edge wherever the owner changes.
	for i in N:
		_draw_edges(from, size, i, true)
		_draw_edges(from, size, i, false)
	for seat in Seats.COUNT:
		var middle := place(home(seat))
		_ground.draw_rect(Rect2(middle - Vector2(1.5, 1.5) * size, Vector2(3, 3) * size), Color.BLACK)
		_ground.draw_rect(Rect2(middle - Vector2(1.5, 1.5) * size, Vector2(3, 3) * size).grow(-2.0), Color.WHITE, false, 4.0)
		Seats.mark(_ground, seat, middle, size * 0.85)


func _draw_edges(from: Vector2, size: float, i: int, down: bool) -> void:
	for step in range(1, N):
		var at := i * N + step if down else step * N + i
		var before := at - 1 if down else at - N
		if land[at] != land[before]:
			var spot := from + (Vector2(step, i) if down else Vector2(i, step)) * size
			_ground.draw_rect(Rect2(spot - Vector2(2, 2), Vector2(4, size + 4.0) if down else Vector2(size + 4.0, 4)), Color.WHITE)


func _draw() -> void:
	if phase == LOBBY:
		return
	var size := _size()
	if _flash_left > 0.0:
		var from := place(Vector2(-0.5, -0.5))
		for part in _flash:
			draw_rect(Rect2(from + Vector2(part.position) * size, Vector2(part.size) * size), Color(1, 1, 1, _flash_left / 0.35))
	for seat in Seats.COUNT:
		_draw_line_of(seat, size)
	if star.x >= 0:
		_draw_star(place(star), 26.0 + sin(clock * 5.0) * 3.0)
	for seat in Seats.COUNT:
		_draw_rider(seat, size)
	for puff in _puffs:
		var part: float = 1.0 - puff.left / 0.7
		for k in 8:
			var out := Vector2.from_angle(k * TAU / 8.0)
			draw_line(place(puff.at) + out * (30.0 + part * 50.0), place(puff.at) + out * (50.0 + part * 70.0), Color.WHITE, 8.0 * (1.0 - part) + 1.0)
		Seats.mark(self, puff.seat, place(puff.at), 34.0 * (1.0 - part))


func _head(seat: int) -> Vector2:
	return Vector2(cell[seat]) + (Vector2(way[seat]) * go if resting[seat] <= 0.0 and phase == PLAY else Vector2.ZERO)


## A line in the style of its owner: full, double, dashes or dots.
func _draw_line_of(seat: int, size: float) -> void:
	var points := trail[seat]
	if points.is_empty():
		return
	if seat >= 2:
		for at in points:
			var here := place(Vector2(at % N, at / N))
			if seat == 2:
				draw_rect(Rect2(here - Vector2(10, 10), Vector2(20, 20)), Color.BLACK)
				draw_rect(Rect2(here - Vector2(8, 8), Vector2(16, 16)), Color.WHITE)
			else:
				Shapes.disc(self, here, 9.0, Color.BLACK)
				Shapes.disc(self, here, 7.0, Color.WHITE)
		return
	# Straight runs, each drawn as one bar.
	var corners := PackedVector2Array()
	for i in points.size():
		var ends := i == 0 or i == points.size() - 1
		if ends or points[i] - points[i - 1] != points[i + 1] - points[i]:
			corners.append(place(Vector2(points[i] % N, points[i] / N)))
	corners.append(place(_head(seat)))
	for layer: Array in [[9.0, Color.BLACK], [7.0, Color.WHITE], [2.5, Color.BLACK]].slice(0, 3 if seat == 1 else 2):
		var wide: float = layer[0]
		for i in corners.size() - 1:
			var low := corners[i].min(corners[i + 1])
			var high := corners[i].max(corners[i + 1])
			draw_rect(Rect2(low - Vector2(wide, wide), high - low + Vector2(wide, wide) * 2.0), layer[1])


func _draw_rider(seat: int, size: float) -> void:
	if resting[seat] > 0.0 and fmod(resting[seat], 0.3) < 0.12:
		return
	var here := place(_head(seat))
	var to := Vector2(way[seat])
	var wide := size * 0.86
	if phase == SHOWN and seats.lit[seat]:
		wide *= 1.3 + 0.15 * sin(clock * 9.0)
	var tip := here + to * (wide + 17.0)
	var root := here + to * (wide + 2.0)
	var wing := to.orthogonal() * 14.0
	draw_primitive(PackedVector2Array([tip + to * 6.0, root + wing * 1.5 - to * 4.0, root - wing * 1.5 - to * 4.0]), PackedColorArray([Color.BLACK]), PackedVector2Array())
	draw_primitive(PackedVector2Array([tip, root + wing, root - wing]), PackedColorArray([Color.WHITE]), PackedVector2Array())
	Shapes.disc(self, here, wide + 5.0, Color.BLACK)
	Shapes.disc(self, here, wide, Color.WHITE)
	Shapes.disc(self, here, wide - 4.0, Color.BLACK)
	Seats.mark(self, seat, here, wide * 0.6)


func _draw_star(at: Vector2, size: float) -> void:
	for back in [true, false]:
		var tone := Color.BLACK if back else Ui.ACCENT
		var far := size + (7.0 if back else 0.0)
		for i in 5:
			var to := Vector2.from_angle(i * TAU / 5.0 - PI / 2.0)
			var wing := to.orthogonal() * far * 0.36
			draw_primitive(PackedVector2Array([at + to * far, at + wing, at - wing]), PackedColorArray([tone]), PackedVector2Array())
		Shapes.disc(self, at, far * 0.42, tone)
