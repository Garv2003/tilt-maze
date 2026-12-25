extends Node2D
## Ghost Step: move a dot to the ring. Every way you ever took is then walked
## again, back and forth, by an outlined ghost you must not touch. A neat route
## now leaves room for the next one.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Tilt := preload("res://shared/tilt.gd")
const Shapes := preload("res://shared/shapes.gd")

const FIELD := Vector2(660, 960)
const ROOM := Vector2(660, 1008)  # the arena and the spares below it
const SPEED := 330.0
const GRIP := 14.0  # how fast the dot takes up a new direction
const ME := 24.0
const GHOST := 26.0
const RING := 52.0
const TOUCH := 40.0  # less than the two drawn radii
const CLOSE := 74.0
const SAFE := 0.7  # seconds ghosts are harmless when a lap starts
const CALM := 1.2  # and after a hit
const MOST := 8  # ghosts at once
const SPARES := 2
const HURRY := 6.0  # seconds in a lap before the ghosts speed up
const LEAST := 230.0  # from the dot to a new ring
const CELL := 60.0  # planning grid
const BEAT := 0.2  # seconds the dot needs for one cell, with room to spare
const BEATS := 26
const COLS := 11
const ROWS := 16
const SAMPLE := 0.05  # seconds between points of a recorded way

var rng := RandomNumberGenerator.new()
var score := 0
var laps := 0
var spares := SPARES
var over := false
var pos := Vector2.ZERO
var vel := Vector2.ZERO
var ring := Vector2.ZERO
var lap_time := 0.0
var ghost_time := 0.0  # runs faster than lap_time once ghosts hurry
var safe := SAFE
var ghosts: Array[Dictionary] = []  # {way, born, close}

var hud := Hud.new()

var _way := PackedVector2Array()
var _sampled := 0.0
var _tilt := Tilt.new()
var _pop := 1.0
var _pop_at := Vector2.ZERO
var _pop_text := ""
var _hit := 1.0
var _clock := 0.0


func _ready() -> void:
	Shapes.prepare(self)
	add_child(_tilt)
	hud.setup(self, "ghost_step", "GHOST STEP", "Drag to reach the ring")
	restart()


func restart() -> void:
	score = 0
	laps = 0
	spares = SPARES
	over = false
	pos = Vector2(330, 760)
	vel = Vector2.ZERO
	ghosts.clear()
	_pop = 1.0
	_hit = 1.0
	_tilt.calibrate()
	hud.score(0)
	hud.show_hint("Drag to reach the ring", 6.0)
	_new_lap()
	ring = Vector2(330, 300)


func _new_lap() -> void:
	_way = PackedVector2Array([pos])
	_sampled = 0.0
	lap_time = 0.0
	ghost_time = 0.0
	safe = SAFE
	for ghost in ghosts:
		ghost.close = false
	ring = _pick_ring()


## How fast ghosts walk their ways: as recorded at first, faster later on.
func pace() -> float:
	var late := maxf(0.0, lap_time - HURRY) * 0.08
	return minf(0.6 + 0.025 * laps, 1.0) + maxf(0.0, laps - MOST) * 0.025 + minf(late, 0.8)


## Where a ghost is after so many of its own seconds: there and back again.
static func spot(way: PackedVector2Array, time: float) -> Vector2:
	var last := way.size() - 1
	if last < 1:
		return way[0]
	var step := fposmod(time / SAMPLE, last * 2.0)
	if step > last:
		step = last * 2.0 - step
	var i := mini(int(step), last - 1)
	return way[i].lerp(way[i + 1], step - i)


func ghost_at(ghost: Dictionary, ahead := 0.0) -> Vector2:
	return spot(ghost.way, ghost_time + ahead * pace())


## A ring goes only where a route through space and time leads to it. Later
## ones may need a longer way round.
func _pick_ring() -> Vector2:
	var when: PackedInt32Array = routes(pos, ghosts.size()).when
	var found: Array[Vector2i] = []
	var spare: Array[Vector2i] = []
	for y in range(1, ROWS - 1):
		for x in range(1, COLS - 1):
			var cell := Vector2i(x, y)
			var time: int = when[y * COLS + x]
			if time < 0:
				continue
			var far := middle(cell).distance_to(pos)
			if far > LEAST:
				spare.append(cell)
				if far < 620.0 and time * BEAT < 4.0:
					found.append(cell)
	if found.is_empty():
		found = spare
	if found.is_empty():
		return FIELD - pos  # cannot happen with eight ghosts, but never hang
	return middle(found[rng.randi_range(0, found.size() - 1)])


static func middle(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * CELL


## Spreads out over the planning grid beat by beat. Each row of cells is one
## number with a bit per column, so a whole row spreads at once. Returns for
## every cell the first beat the dot can be there (-1 for never), and the rows
## that can be reached at each beat.
func routes(from: Vector2, count: int) -> Dictionary:
	var when := PackedInt32Array()
	when.resize(COLS * ROWS)
	when.fill(-1)
	var start := Vector2i(from / CELL).clamp(Vector2i.ZERO, Vector2i(COLS - 1, ROWS - 1))
	var now := PackedInt32Array()
	now.resize(ROWS)
	now[start.y] = 1 << start.x
	var ever := now.duplicate()
	when[start.y * COLS + start.x] = 0
	var beats: Array[PackedInt32Array] = [now]
	for beat in range(1, BEATS):
		var shut := _shut(beat, count)
		var next := PackedInt32Array()
		next.resize(ROWS)
		for y in ROWS:
			var row := now[y] | now[y] << 1 | now[y] >> 1
			if y > 0:
				row |= now[y - 1]
			if y < ROWS - 1:
				row |= now[y + 1]
			row &= ((1 << COLS) - 1) & ~shut[y]
			next[y] = row
			var fresh := row & ~ever[y]
			if fresh != 0:
				ever[y] |= fresh
				for x in COLS:
					if fresh & (1 << x):
						when[y * COLS + x] = beat
		beats.append(next)
		now = next
	return {"when": when, "beats": beats}


## The cell to come from to stand on `to` at that beat.
static func came_from(beats: Array[PackedInt32Array], beat: int, to: Vector2i) -> Vector2i:
	for off: Vector2i in [Vector2i.ZERO, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var at := to + off
		if Rect2i(0, 0, COLS, ROWS).has_point(at) and beats[beat - 1][at.y] & (1 << at.x):
			return at
	return to


## Cells a ghost comes near during a beat, a number per row.
func _shut(beat: int, count: int) -> PackedInt32Array:
	var shut := PackedInt32Array()
	shut.resize(ROWS)
	if beat * BEAT < safe:
		return shut
	for i in count:
		for part: float in [0.0, 0.5]:
			var at := ghost_at(ghosts[i], (beat + part) * BEAT) / CELL - Vector2(0.5, 0.5)
			for y in range(maxi(0, ceili(at.y - 1.1)), mini(ROWS - 1, floori(at.y + 1.1)) + 1):
				var reach := sqrt(maxf(0.0, 1.21 - (y - at.y) * (y - at.y)))
				for x in range(maxi(0, ceili(at.x - reach)), mini(COLS - 1, floori(at.x + reach)) + 1):
					shut[y] |= 1 << x
	return shut


## `steer` is -1..1 each way.
func advance(delta: float, steer: Vector2) -> void:
	_pop += delta
	_hit += delta
	_clock += delta
	if over:
		return
	lap_time += delta
	ghost_time += delta * pace()
	safe = maxf(0.0, safe - delta)
	vel = vel.lerp(steer.limit_length(1.0) * SPEED, 1.0 - exp(-delta * GRIP))
	pos = (pos + vel * delta).clamp(Vector2(ME, ME), FIELD - Vector2(ME, ME))
	_sampled += delta
	while _sampled >= SAMPLE:
		_sampled -= SAMPLE
		_way.append(pos)
	if safe <= 0.0:
		for ghost in ghosts:
			var away := ghost_at(ghost).distance_to(pos)
			if away < TOUCH:
				_touch(ghost)
				return
			if away < CLOSE and not ghost.close:
				ghost.close = true
				_near(ghost)
	if pos.distance_to(ring) < RING:
		_reach()


func _near(ghost: Dictionary) -> void:
	score += 1
	hud.score(score)
	hud.play("tick", 1.3)
	_say("Close +1", (pos + ghost_at(ghost)) / 2.0)


func _say(text: String, at: Vector2) -> void:
	_pop = 0.0
	_pop_text = text
	_pop_at = at.clamp(Vector2(90, 60), FIELD - Vector2(90, 20))


func _reach() -> void:
	laps += 1
	score += 1
	hud.score(score)
	var big := laps % 5 == 0
	hud.play("great" if big else "good", 1.0 + (laps % 5) * 0.12)
	hud.buzz(14)
	hud.burst(to_screen(ring), Ui.ACCENT, 18 if big else 9)
	_way.append(pos)
	if ghosts.size() >= MOST:
		ghosts.pop_front()
	ghosts.append({"way": _way, "close": false})
	if laps == 1:
		hud.show_hint("That is your ghost. Do not touch it", 4.0)
	elif laps == 3:
		hud.show_hint("Pass close to a ghost for +1", 4.0)
	elif big:
		hud.show_hint("%d rings" % laps, 2.0)
		if spares < SPARES:
			spares += 1
			hud.show_hint("%d rings: one spare back" % laps, 2.5)
	_new_lap()


func _touch(ghost: Dictionary) -> void:
	_hit = 0.0
	hud.shake(9)
	hud.buzz(40)
	if spares <= 0:
		over = true
		hud.finish(score)
		return
	spares -= 1
	ghosts.erase(ghost)
	safe = CALM
	hud.play("hit")
	hud.burst(to_screen(pos), Color.WHITE, 14)
	hud.show_hint("That ghost is gone. %d left to spare" % spares, 2.5)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033), _tilt.value)
	refresh()


func refresh() -> void:
	if not over or _hit < 1.0:
		queue_redraw()


func to_screen(at: Vector2) -> Vector2:
	var field := hud.fit(ROOM)
	return field.position + at * field.size.x / FIELD.x


func _draw() -> void:
	var field := hud.fit(ROOM)
	var by := field.size.x / FIELD.x
	draw_set_transform(field.position, 0.0, Vector2(by, by))
	draw_rect(Rect2(Vector2.ZERO, FIELD), Ui.DIM, false, 4.0)
	for i in SPARES:
		Shapes.ring(self, Vector2(330.0 + (i - 0.5) * 48.0, ROOM.y - 18.0), 13.0, 1.0 if i < spares else 0.25, Color.WHITE if i < spares else Ui.DIM)

	# Early on the whole way of each ghost is drawn, later you must remember it.
	if laps <= 4:
		for ghost in ghosts:
			var way: PackedVector2Array = ghost.way
			for i in range(0, way.size(), 4):
				draw_rect(Rect2(way[i] - Vector2(3, 3), Vector2(6, 6)), Ui.DIM)

	var beat := 1.0 + 0.06 * sin(_clock * 5.0)
	Shapes.ring(self, ring, RING * beat, 0.25, Ui.ACCENT)
	Shapes.disc(self, ring, 9.0, Ui.ACCENT)

	var faint := safe > 0.0
	for ghost in ghosts:
		var at := ghost_at(ghost)
		for i in range(1, 5):
			Shapes.disc(self, ghost_at(ghost, -i * 0.07), 11.0 - i * 2.0, Ui.DIM)
		Shapes.disc(self, at, GHOST, Color.BLACK)
		Shapes.ring(self, at, GHOST, 0.2, Color(0.55, 0.55, 0.55) if faint else Color.WHITE)
		if not faint:
			for side in [-8.0, 8.0]:
				draw_rect(Rect2(at + Vector2(side - 3.0, -8.0), Vector2(6, 11)), Color.WHITE)

	Shapes.disc(self, pos, ME + 6.0, Color.BLACK)
	Shapes.disc(self, pos, ME, Ui.ACCENT)
	if safe > 0.0:
		Shapes.ring(self, pos, ME + 16.0, 0.1, Color.WHITE)
	if _hit < 0.4:
		Shapes.ring(self, pos, 40.0 + _hit * 200.0, 0.1, Color(1, 1, 1, 1.0 - _hit / 0.4))
	if _pop < 0.6:
		var font := ThemeDB.fallback_font
		var wide := font.get_string_size(_pop_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x
		var at := _pop_at + Vector2(-wide / 2.0, -44.0 - _pop * 40.0)
		draw_string_outline(font, at, _pop_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, 8, Color.BLACK)
		draw_string(font, at, _pop_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, Color.WHITE)
