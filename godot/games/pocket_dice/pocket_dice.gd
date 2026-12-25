extends Node3D
## Pocket Dice: put each rolled die in a 3 by 3 tray. All eight lines of three
## pay for pairs, runs and triples. Once a tray is full, the points of the whole
## run must have reached the goal, which climbs faster every time. One die can be
## kept for later.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Save := preload("res://shared/save.gd")
const GridInput := preload("res://shared/grid_input.gd")

const LINES := [[0, 1, 2], [3, 4, 5], [6, 7, 8], [0, 3, 6], [1, 4, 7], [2, 5, 8], [0, 4, 8], [2, 4, 6]]
const EMPTY := 0
const BLOCKED := -1
const NONE := 0

const PAIR := 1
const RUN := 5
const TRIPLE := 10
const SIXES := 20
const CLIMB := 4  # the goal grows by this much more on every tray
const FIRST_BLOCK := 4  # the tray from which one cell is closed

const STEP := 1.14  # between cells
const HAND_AT := Vector3(0, 0.5, 3.42)
const KEEP_AT := Vector3(-1.62, 0.5, 3.42)
const SIDE := 0.92
const ROLL_TIME := 0.42
const HOP_TIME := 0.2
const PAUSE := 1.5  # to look at a full tray
const HAND := 9  # places of the two dice outside the tray
const KEPT := 10

var rng := RandomNumberGenerator.new()
var cells: Array[int] = []
var current := 1
var kept := NONE
var score := 0
var tray := 1
var tray_points := 0
var over := false
var pausing := 0.0

var hud := Hud.new()

var _input := GridInput.new()
var _camera := Camera3D.new()
var _ink := Node2D.new()
var _dice: Array[Node3D] = []
var _from: Array[Vector3] = []
var _age: Array[float] = []
var _rolls: Array[bool] = []
var _tiles: Array[MeshInstance3D] = []
var _tile_paint := Ui.lit(Color(0.27, 0.27, 0.27))
var _block_paint := Ui.lit(Color(0.1, 0.1, 0.1))
var _pops: Array[float] = []  # seconds since each line was finished
var _box := StyleBoxFlat.new()
var _seen_view := Rect2()
var _still := 0.0


func _ready() -> void:
	Ui.light_scene(self)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.rotation_degrees = Vector3(-81, 0, 0)
	add_child(_camera)
	for i in 9:
		_tiles.append(Ui.block(Vector3(1.06, 0.1, 1.06), _tile_paint))
		_tiles[i].position = _cell_at(i) - Vector3(0, 0.55, 0)
		add_child(_tiles[i])
	for at: Vector3 in [HAND_AT, KEEP_AT]:
		var plate := Ui.block(Vector3(1.24, 0.1, 1.24), _tile_paint)
		plate.position = at - Vector3(0, 0.55, 0)
		add_child(plate)
	var mesh := _die_mesh()
	for i in 11:
		var die := MeshInstance3D.new()
		die.mesh = mesh
		add_child(die)
		_dice.append(die)
	_from.resize(11)
	_age.resize(11)
	_rolls.resize(11)
	_pops.resize(8)
	_ink.draw.connect(_draw_ink)
	add_child(_ink)
	_input.cells = Vector2i(3, 3)
	_input.instant = true
	_input.tapped.connect(func(at: Vector2i) -> void: place(at.y * 3 + at.x))
	add_child(_input)
	hud.setup(self, "pocket_dice", "POCKET DICE", "")
	restart()


func restart() -> void:
	score = 0
	tray = 0
	kept = NONE
	over = false
	_input.cursor = Vector2i(1, 1)
	_next_tray()
	_roll()
	hud.show_hint("TAP A CELL TO PLACE THE DIE", 14.0)


## Points the run must have reached when this tray is full: 4, 12, 24, 40 ...
static func goal_at(number: int) -> int:
	return CLIMB * number * (number + 1) / 2


## What three dice in a line pay. The order of a run does not matter.
static func pay(a: int, b: int, c: int) -> int:
	if mini(a, mini(b, c)) < 1:
		return 0
	if a == b and b == c:
		return SIXES if a == 6 else TRIPLE
	if a == b or b == c or a == c:
		return PAIR
	return RUN if maxi(a, maxi(b, c)) - mini(a, mini(b, c)) == 2 else 0


func line_pay(line: int) -> int:
	var at: Array = LINES[line]
	return pay(cells[at[0]], cells[at[1]], cells[at[2]])


func is_full(line: int) -> bool:
	return LINES[line].all(func(cell: int) -> bool: return cells[cell] > 0)


## What the die would pay at once in this cell.
func gain(cell: int, die: int) -> int:
	if cells[cell] != EMPTY:
		return 0
	cells[cell] = die
	var sum := 0
	for line in 8:
		if cell in LINES[line]:
			sum += line_pay(line)
	cells[cell] = EMPTY
	return sum


func _next_tray() -> void:
	tray += 1
	tray_points = 0
	pausing = 0.0
	cells.resize(9)
	cells.fill(EMPTY)
	_pops.fill(-1.0)
	if tray >= FIRST_BLOCK:
		# Never the middle, which would close half of the lines.
		cells[[0, 1, 2, 3, 5, 6, 7, 8][rng.randi_range(0, 7)]] = BLOCKED
	for i in 9:
		_tiles[i].material_override = _block_paint if cells[i] == BLOCKED else _tile_paint
	hud.title.text = "Tray %d" % tray
	_show_score()
	if tray == 2:
		hud.show_hint("RUN: THREE NUMBERS IN A ROW, ANY ORDER", 12.0)
	elif tray == 3 and kept == NONE:
		hud.show_hint("TAP KEEP TO SAVE A DIE", 12.0)
	elif tray == FIRST_BLOCK:
		hud.show_hint("ONE CELL IS CLOSED NOW", 8.0)
	else:
		hud.show_hint("")


func _show_score() -> void:
	hud.message.text = "%d / %d" % [score, goal_at(tray)]
	_still = 0.0


## The face is drawn first and the tumble ends on it, so the throw is fair.
func _roll() -> void:
	current = rng.randi_range(1, 6)
	_set_off(HAND, HAND_AT + Vector3(3.2, 0.6, 0.3), true)
	hud.play("whoosh", 1.3)


func _set_off(die: int, from: Vector3, rolls := false) -> void:
	_from[die] = from
	_age[die] = 0.0
	_rolls[die] = rolls
	_still = 0.0


func place(cell: int) -> bool:
	if over or pausing > 0.0 or cell < 0 or cell > 8:
		return false
	if cells[cell] != EMPTY:
		hud.play("tick", 0.6)
		return false
	var sum := gain(cell, current)
	cells[cell] = current
	_set_off(cell, HAND_AT)
	score += sum
	tray_points += sum
	var best := 0
	for line in 8:
		if cell in LINES[line] and is_full(line):
			_pops[line] = 0.0
			best = maxi(best, line_pay(line))
	hud.buzz(8)
	if best >= TRIPLE:
		hud.play("great")
		hud.buzz(30)
		hud.burst(_camera.unproject_position(_cell_at(cell)), Ui.ACCENT, 24)
	elif best == RUN:
		hud.play("good", 1.12)
		hud.burst(_camera.unproject_position(_cell_at(cell)), Ui.ACCENT, 10)
	else:
		hud.play("tap", 1.12 if best > 0 else 0.9)
	_show_score()
	if cells.count(EMPTY) == 0:
		pausing = PAUSE
		if score >= goal_at(tray):
			hud.play("great", 1.0 + tray * 0.05)
		else:
			over = true
	else:
		_roll()
	return true


## Puts the die aside, or trades it with the one kept there.
func swap() -> void:
	if over or pausing > 0.0:
		return
	var die := kept
	kept = current
	_set_off(KEPT, HAND_AT)
	hud.play("tick", 1.2)
	hud.buzz(8)
	if die == NONE:
		_roll()
	else:
		current = die
		_set_off(HAND, KEEP_AT)


func advance(delta: float) -> void:
	_still += delta
	for i in 11:
		_age[i] += delta
	for line in 8:
		if _pops[line] >= 0.0:
			_pops[line] += delta
	if pausing > 0.0:
		pausing -= delta
		if pausing <= 0.0:
			pausing = 0.0
			if over:
				hud.finish(score)
			else:
				_next_tray()
				_roll()


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed:
		if _around(KEEP_AT, 0.8).has_point(event.position):
			swap()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_H, KEY_K]:
		swap()
	_still = 0.0


static func _cell_at(cell: int) -> Vector3:
	return Vector3((cell % 3 - 1) * STEP, 0.5, (cell / 3 - 1) * STEP)


## A square on the floor as a box on screen.
func _around(at: Vector3, half: float) -> Rect2:
	var from := _camera.unproject_position(at + Vector3(-half, -0.4, -half))
	return Rect2(from, _camera.unproject_position(at + Vector3(half, -0.4, half)) - from)


func refresh() -> void:
	_fit_camera()
	var from := _around(_cell_at(0), STEP / 2.0).position
	_input.rect = Rect2(from, _around(_cell_at(8), STEP / 2.0).end - from)
	for i in 11:
		var value: int = current if i == HAND else kept if i == KEPT else cells[i]
		var die := _dice[i]
		die.visible = value > 0 and not (i == HAND and pausing > 0.0)
		if not die.visible:
			continue
		var home := HAND_AT if i == HAND else KEEP_AT if i == KEPT else _cell_at(i)
		var t := clampf(_age[i] / (ROLL_TIME if _rolls[i] else HOP_TIME), 0.0, 1.0)
		var turn := face_up(value)
		var at := _from[i].lerp(home, 1.0 - (1.0 - t) * (1.0 - t))
		if _rolls[i]:
			at.y += absf(cos(t * PI * 1.5)) * (1.0 - t) * 0.9
			turn = Basis(Vector3(0, 0, 1), (1.0 - t) * TAU) * Basis(Vector3.UP, (1.0 - t) * 1.8) * turn
		else:
			at.y += sin(t * PI) * 0.7
		var size := 1.0
		if i < HAND and pausing > 0.0 and not over:
			size = clampf(pausing / 0.25, 0.01, 1.0)  # a finished tray shrinks away
		var pose := Transform3D(turn.scaled(Vector3(size, size, size)), at)
		if pose != die.transform:
			die.transform = pose
	if _still < 0.8 or pausing > 0.0:
		_ink.queue_redraw()


## Fits the tray and the hand below the bar.
func _fit_camera() -> void:
	var space := hud.area().grow_individual(0, -64, 0, 0)
	if space == _seen_view:
		return
	_seen_view = space
	_still = 0.0
	var view := get_viewport().get_visible_rect().size
	var box := Rect2()
	for i in 8:
		var corner := Vector3(2.42 if i & 1 else -2.42, 0.95 if i & 2 else 0.0, 4.1 if i & 4 else -1.75) * _camera.basis
		var flat := Vector2(corner.x, corner.y)
		box = Rect2(flat, Vector2.ZERO) if i == 0 else box.expand(flat)
	var unit := maxf(box.size.x / space.size.x, box.size.y / space.size.y)
	var off := (space.get_center() - view / 2.0) * unit
	var middle := box.get_center() + Vector2(-off.x, off.y)
	var place: Vector3 = _camera.basis * Vector3(middle.x, middle.y, 30.0)
	if not is_equal_approx(_camera.size, view.x * unit) or not place.is_equal_approx(_camera.position):  # a still picture is not drawn again
		_camera.size = view.x * unit
		_camera.position = place
	_camera.force_update_transform()


## Everything flat: the bar, the pay of each line, what the die would pay in
## each cell, the kept place and the list of pays.
func _draw_ink() -> void:
	var room := hud.area()
	var unit := view_unit()
	_draw_bar(room)
	for i in 9:
		var at := _camera.unproject_position(_cell_at(i) - Vector3(0, 0.5, 0))
		if cells[i] == BLOCKED:
			for way in [Vector2(1, 1), Vector2(1, -1)]:
				_ink.draw_line(at - way * unit * 0.24, at + way * unit * 0.24, Color(0.62, 0.62, 0.62), 9.0, true)
		elif cells[i] == EMPTY and pausing <= 0.0:
			var sum := gain(i, current)
			if sum > 0:
				_text(at, "+%d" % sum, int(unit * (0.42 if sum >= RUN else 0.32)), Ui.ACCENT if sum >= RUN else Color(0.8, 0.8, 0.8))
	for line in 8:
		_draw_pay(line, unit)
	if _input.show_cursor:
		var mark := _around(_cell_at(_input.cursor.y * 3 + _input.cursor.x), STEP * 0.5)
		_ink.draw_rect(mark, Color.BLACK, false, 14.0)
		_ink.draw_rect(mark, Ui.ACCENT, false, 6.0)
	var ring := _around(HAND_AT + Vector3(0, 0.4, 0), 0.68)
	_box.draw_center = false
	_box.border_color = Ui.ACCENT
	_box.set_border_width_all(7)
	_box.set_corner_radius_all(22)
	_ink.draw_style_box(_box, ring)
	_box.draw_center = true
	_box.set_border_width_all(0)
	if kept == NONE:
		_text(_around(KEEP_AT, 0.6).get_center(), "Keep", int(unit * 0.28), Color.WHITE)
	# The pays, to the right of the die.
	var x := _camera.unproject_position(Vector3(1.0, 0.1, 0)).x
	var top := ring.position.y + 14.0
	var list := [["Pair", PAIR], ["Run", RUN], ["Triple", TRIPLE], ["Three 6s", SIXES]]
	var gap := (ring.size.y - 4.0) / 4.0
	for i in 4:
		var y := top + gap * (i + 0.5)
		_ink.draw_string(ThemeDB.fallback_font, Vector2(x, y), list[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(0.78, 0.78, 0.78))
		_ink.draw_string(ThemeDB.fallback_font, Vector2(room.end.x - 60.0, y), str(list[i][1]), HORIZONTAL_ALIGNMENT_RIGHT, 56, 34, Color.WHITE)


func view_unit() -> float:
	return get_viewport().get_visible_rect().size.x / _camera.size


## How far the points are on the way from the last goal to this one.
func _draw_bar(room: Rect2) -> void:
	var goal := goal_at(tray)
	var bar := Rect2(room.position.x + 40.0, room.position.y + 10.0, room.size.x - 80.0, 30.0)
	_plate(bar, Color(0.2, 0.2, 0.2), 15)
	var part := clampf(float(score) / goal, 0.0, 1.0)
	if part > 0.0:
		_plate(Rect2(bar.position, Vector2(maxf(30.0, bar.size.x * part), bar.size.y)), Ui.ACCENT if part >= 1.0 else Color(0.75, 0.75, 0.75), 15)
	var text := "Goal reached" if score == goal else "Goal reached, %d spare" % (score - goal) if part >= 1.0 else "%d to go" % (goal - score)
	if over:
		text = "%d short" % (goal - score)
	_text(bar.get_center() + Vector2(0, 46), text, 34, Color.WHITE)


## The pay of a finished line stands at its end.
func _draw_pay(line: int, unit: float) -> void:
	var last := _cell_at(LINES[line][2])
	var way := last - _cell_at(LINES[line][1])
	var at := _camera.unproject_position(last + way * 0.82 - Vector3(0, 0.5, 0))
	if _pops[line] < 0.0:
		_ink.draw_circle(at, 5.0, Color(0.42, 0.42, 0.42))
		return
	var sum := line_pay(line)
	var jump := 1.0 + 0.5 * maxf(0.0, 1.0 - _pops[line] * 4.0)
	if sum >= RUN:
		var wide := unit * 0.52 * jump
		_plate(Rect2(at - Vector2(wide, wide) / 2.0, Vector2(wide, wide)), Ui.ACCENT, int(wide * 0.3))
		_text(at, str(sum), int(unit * 0.32 * jump), Color.BLACK)
	else:
		_text(at, str(sum), int(unit * 0.32 * jump), Color.WHITE if sum > 0 else Color(0.45, 0.45, 0.45))


func _plate(rect: Rect2, color: Color, radius: int) -> void:
	_box.bg_color = color
	_box.set_border_width_all(0)
	_box.set_corner_radius_all(radius)
	_ink.draw_style_box(_box, rect)


func _text(at: Vector2, text: String, size: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_ink.draw_string(font, at + Vector2(-wide / 2.0, size * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


## Turns the die so that this number is on top. Opposite faces add up to 7.
static func face_up(value: int) -> Basis:
	return [
		Basis.IDENTITY, Basis(Vector3.RIGHT, -PI / 2.0), Basis(Vector3.BACK, PI / 2.0),
		Basis(Vector3.BACK, -PI / 2.0), Basis(Vector3.RIGHT, PI / 2.0), Basis(Vector3.RIGHT, PI),
	][value - 1]


## Which way the face with this number looks on an unturned die.
static func side_of(value: int) -> Vector3:
	return [Vector3.UP, Vector3.BACK, Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.DOWN][value - 1]


## One die for all: a cube with cut edges, and black spots just above its faces.
static func _die_mesh() -> ArrayMesh:
	var body := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	var spots := SurfaceTool.new()
	spots.begin(Mesh.PRIMITIVE_TRIANGLES)
	var far := SIDE / 2.0
	var near := far - 0.09
	var axes := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
	for value in range(1, 7):
		var up := side_of(value)
		var a := Vector3(up.y, up.z, up.x)
		var b := up.cross(a)
		_flat(body, [up * far + (a + b) * near, up * far + (a - b) * near, up * far - (a + b) * near, up * far + (b - a) * near], up)
		var spread := 0.23
		var places: Array[Vector2] = []
		if value % 2 == 1:
			places.append(Vector2.ZERO)
		if value >= 2:
			places.append_array([Vector2(1, 1), Vector2(-1, -1)])
		if value >= 4:
			places.append_array([Vector2(1, -1), Vector2(-1, 1)])
		if value == 6:
			places.append_array([Vector2(0, 1), Vector2(0, -1)])
		var radius := 0.12 if value == 1 else 0.092
		for spot in places:
			var middle := up * (far + 0.004) + (a * spot.x + b * spot.y) * spread
			var ring := []
			for i in 14:
				var angle := TAU * i / 14.0
				ring.append(middle + (a * cos(angle) + b * sin(angle)) * radius)
			_flat(spots, ring, up)
	for i in 3:
		var along: Vector3 = axes[i]
		for one in [-1.0, 1.0]:
			for two in [-1.0, 1.0]:
				var p: Vector3 = axes[(i + 1) % 3] * one
				var q: Vector3 = axes[(i + 2) % 3] * two
				_flat(body, [
					p * far + q * near + along * near, p * near + q * far + along * near,
					p * near + q * far - along * near, p * far + q * near - along * near,
				], (p + q).normalized())
	for i in 8:
		var x := Vector3.RIGHT * (1.0 if i & 1 else -1.0)
		var y := Vector3.UP * (1.0 if i & 2 else -1.0)
		var z := Vector3.BACK * (1.0 if i & 4 else -1.0)
		_flat(body, [x * far + (y + z) * near, y * far + (x + z) * near, z * far + (x + y) * near], (x + y + z).normalized())
	var mesh := body.commit()
	spots.commit(mesh)
	mesh.surface_set_material(0, Ui.lit(Color.WHITE))
	mesh.surface_set_material(1, Ui.paint(Color.BLACK))
	return mesh


## A flat shape with corners in order, turned to be seen from outside.
static func _flat(tool: SurfaceTool, corners: Array, normal: Vector3) -> void:
	var turned: bool = (corners[1] - corners[0]).cross(corners[2] - corners[0]).dot(normal) > 0.0
	for i in range(1, corners.size() - 1):
		var three := [corners[0], corners[i + 1], corners[i]] if turned else [corners[0], corners[i], corners[i + 1]]
		for corner: Vector3 in three:
			tool.set_normal(normal)
			tool.add_vertex(corner)
