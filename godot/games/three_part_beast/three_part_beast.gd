extends Node2D
## Three Part Beast: one person draws a head, the next a body, the next legs,
## each seeing only where the lines above ended. Then the beast gets up and walks.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Pass := preload("res://shared/pass.gd")
const Sketch := preload("res://shared/sketch.gd")
const Words := preload("res://shared/words.gd")

const PAPER := Vector2(600, 400)
const PARTS := ["head", "body", "legs"]
const LETTERS := "ABCD"  # beasts in the parade, as numbers are people
const EDGE := 34.0  # lines ending this near the bottom are joins
const RISE := 1.1  # seconds to get up
const FIRST := ["Wobble", "Snor", "Fizzle", "Grumble", "Noodle", "Bumble", "Zig", "Muffle", "Tum", "Wibble", "Flop", "Squee", "Dool", "Quack", "Hub", "Pickle"]
const LAST := ["foot", "bert", "saurus", "zilla", "pop", "kin", "doodle", "worth", "tron", "snap", "osaurus", "wick", "bug", "bump", "ella", "o the Great"]

enum Phase { NONE, DRAW, RISE, NAME, PARADE }

var rng := RandomNumberGenerator.new()
var phase := Phase.NONE
var turn := 0
var order: Array[int] = []
var beasts: Array[Dictionary] = []  # {parts: the lines of each, name, makers}
var joins: Array[float] = [240.0, 360.0]  # where the next part has to begin

var hud := Hud.new()
var pass_round := Pass.new()
var sketch := Sketch.new()
var _shown := 0
var _drawn := -1  # the phase last painted
var _clock := 0.0
var _meshes: Array = []  # of each beast: head, body, left leg, right leg


func _ready() -> void:
	hud.setup(self, "three_part_beast", "MIXED BEAST", "START AT THE MARKS, END ON THE LINE")
	add_child(sketch)
	sketch.paper = PAPER
	pass_round.setup(hud, "One draws a head, one a body,\none the legs, without peeking\nThen the beast gets up")
	pass_round.started.connect(_begin)
	pass_round.opened.connect(_opened)
	pass_round.time_up.connect(_time_up)
	restart()


func restart() -> void:
	phase = Phase.NONE
	sketch.close()
	sketch.clear()
	beasts.clear()
	_meshes.clear()
	pass_round.lobby()
	refresh()


## Enough beasts that everyone draws, and at least two.
func count() -> int:
	return maxi(2, ceili(pass_round.people / 3.0))


func draw_time() -> float:
	return 35.0 if pass_round.people <= 5 else 25.0


func _begin() -> void:
	beasts.clear()
	_meshes.clear()
	order.clear()
	# Everyone once, then the first ones again. With three people the second beast
	# starts with someone else, so nobody draws the same part twice.
	var line := range(pass_round.people)
	Words.shuffle(line, rng)
	for i in count() * 3:
		var lap: int = i / line.size()
		order.append(line[(i + lap) % line.size()])
	turn = 0
	_hand()


func _hand() -> void:
	phase = Phase.NONE
	sketch.close()
	sketch.clear()
	if turn % 3 == 0:
		joins = [240.0, 360.0]
	pass_round.hand(order[turn], "You draw the %s" % PARTS[turn % 3])


func _opened() -> void:
	phase = Phase.DRAW
	sketch.enabled = true
	var part := turn % 3
	hud.message.text = "Draw the %s" % PARTS[part]
	pass_round.offer(["Let two lines touch the bottom", "Start at the marks, end at the bottom", "Start at the marks"][part],
		[["Undo", sketch.undo], ["Done", keep, Ui.Kind.ACCENT]], 2)
	pass_round.clock(draw_time())
	queue_redraw()


func _time_up() -> void:
	if phase == Phase.DRAW:
		hud.play("bad")
		keep()


func keep() -> void:
	if phase != Phase.DRAW:
		return
	sketch.close()
	pass_round.stop_clock()
	if turn % 3 == 0:
		beasts.append({"parts": [], "name": "", "makers": []})
	beasts[-1].parts.append(sketch.strokes)
	beasts[-1].makers.append(order[turn])
	joins = ends(sketch.strokes)
	turn += 1
	if turn < order.size():
		_hand()
		return
	phase = Phase.NONE
	sketch.clear()
	for beast in beasts:
		_meshes.append(_make(beast.parts))
	hud.message.text = "Shh"
	pass_round.say("They are asleep", "Gather round before you wake them")
	pass_round.offer("", [["Wake them", _wake.bind(0), Ui.Kind.ACCENT]])


## The two places where lines reach the bottom: the outermost, never too close.
static func ends(lines: Array[PackedVector2Array]) -> Array[float]:
	var left := INF
	var right := -INF
	for line in lines:
		for at in line:
			if at.y > PAPER.y - EDGE:
				left = minf(left, at.x)
				right = maxf(right, at.x)
	if left == INF:
		return [240.0, 360.0]
	if right - left < 50.0:
		var middle := clampf((left + right) / 2.0, 40.0, PAPER.x - 40.0)
		left = middle - 30.0
		right = middle + 30.0
	return [left, right]


## The legs are split where the body ends, so that they can walk.
static func _make(parts: Array) -> Array:
	var hips := ends(parts[1])
	var middle := (hips[0] + hips[1]) / 2.0
	var legs: Array = [[] as Array[PackedVector2Array], [] as Array[PackedVector2Array]]
	for line in parts[2]:
		var sum := 0.0
		for at in line:
			sum += at.x
		legs[int(sum / line.size() > middle)].append(line)
	return [Sketch.picture(parts[0], 18.0), Sketch.picture(parts[1], 18.0), Sketch.picture(legs[0], 18.0), Sketch.picture(legs[1], 18.0), hips]


func _wake(number: int) -> void:
	pass_round.say("")
	pass_round.offer("", [])
	phase = Phase.RISE
	_shown = number
	_clock = 0.0
	hud.message.text = "It moves"
	hud.play("whoosh", 0.7)
	hud.buzz(30)


func _ask_name() -> void:
	phase = Phase.NAME
	hud.play("great")
	hud.shake(6)
	hud.message.text = "It is alive"
	var firsts: Array = FIRST.duplicate()
	var lasts: Array = LAST.duplicate()
	Words.shuffle(firsts, rng)
	Words.shuffle(lasts, rng)
	var names := range(3).map(func(i: int) -> Array: return [firsts[i] + lasts[i], _name.bind(firsts[i] + lasts[i])])
	pass_round.offer("What is it called?", names)


func _name(name: String) -> void:
	beasts[_shown].name = name
	hud.play("good")
	if _shown + 1 < beasts.size():
		_wake(_shown + 1)
		return
	phase = Phase.PARADE
	_clock = 0.0
	hud.message.text = "The whole family"
	pass_round.offer("Which one would you keep?", range(beasts.size()).map(func(i: int) -> Array:
		return ["%s: %s" % [LETTERS[i], beasts[i].name], _keep_beast.bind(beasts[i])]))


func _keep_beast(beast: Dictionary) -> void:
	var makers := PackedStringArray()
	for who in beast.makers:
		makers.append(str(who + 1))
	pass_round.played()
	hud.finish_match(beast.name, "Made by players %s" % ", ".join(makers))


func advance(delta: float) -> void:
	if hud.is_open():
		return
	pass_round.advance(delta)
	_clock += delta
	if phase == Phase.RISE and _clock > RISE + 1.6:
		_ask_name()


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	sketch.visible = phase == Phase.DRAW and not pass_round.covering
	sketch.place(pass_round.room().grow_individual(-10, -20, -10, -20))
	if phase >= Phase.RISE or _drawn != phase:
		_drawn = phase
		queue_redraw()


func _draw() -> void:
	if pass_round.covering:
		return
	match phase:
		Phase.DRAW:
			_draw_joins()
		Phase.RISE, Phase.NAME:
			_draw_beast(_shown, pass_round.room(), _clock)
		Phase.PARADE:
			var room := pass_round.room()
			var wide := room.size.x / beasts.size()
			for i in beasts.size():
				var left := room.position.x + i * wide
				_draw_beast(i, Rect2(left, room.position.y + 50.0, wide, room.size.y - 50.0).grow_individual(-14, 0, -14, 0), _clock + 9.0 + i * 0.4)
				draw_string(ThemeDB.get_project_theme().default_font if ThemeDB.get_project_theme() else ThemeDB.fallback_font,
					Vector2(left, room.position.y + 34.0), LETTERS[i], HORIZONTAL_ALIGNMENT_CENTER, wide, 40, Color.WHITE)


## Where the part above ended, and the line this one should reach.
func _draw_joins() -> void:
	var sheet := sketch.sheet()
	var by := sketch.scale.x
	if turn % 3 > 0:
		for x in joins:
			var at := sheet.position + Vector2(x * by, -4.0)
			draw_colored_polygon(PackedVector2Array([at, at + Vector2(-20, -32), at + Vector2(20, -32)]), Ui.ACCENT)
	if turn % 3 < 2:
		var y := sheet.end.y + 8.0
		draw_line(Vector2(sheet.position.x, y), Vector2(sheet.end.x, y), Ui.ACCENT, 8.0)


## Lies on its side, gets up, then walks on the spot.
func _draw_beast(number: int, room: Rect2, clock: float) -> void:
	var meshes: Array = _meshes[number]
	var by := minf(room.size.x / PAPER.x, room.size.y / (PAPER.y * 3.25)) * 0.96
	var ground := Vector2(room.get_center().x, room.get_center().y + PAPER.y * 1.5 * by)
	draw_line(Vector2(room.position.x, ground.y + 8.0), Vector2(room.end.x, ground.y + 8.0), Ui.DIM, 5.0)
	var up := clampf(clock / RISE, 0.0, 1.0)
	up = 1.0 - pow(1.0 - up, 3.0)
	var walk := clampf((clock - RISE) * 2.0, 0.0, 1.0)
	var beat := (clock - RISE) * 6.0
	var body := Transform2D(lerpf(-PI / 2.0, 0.0, up) + sin(beat) * 0.03 * walk, ground)
	body = body * Transform2D(0.0, Vector2(by, by), 0.0, Vector2(sin(beat * 0.25) * 12.0 * walk, -absf(sin(beat)) * 14.0 * walk * by))
	body = body * Transform2D(0.0, Vector2(-PAPER.x / 2.0, -PAPER.y * 3.0))
	var hips: Array = meshes[4]
	var neck := Vector2(300, PAPER.y)
	var nod := Transform2D(sin(beat * 0.5) * 0.06 * walk, neck) * Transform2D(0.0, -neck)
	_mesh(meshes[0], body * nod)
	_mesh(meshes[1], body * Transform2D(0.0, Vector2(0, PAPER.y)))
	for side in 2:
		var hip := Vector2(hips[side], PAPER.y * 2.0)
		var swing := sin(beat + side * PI) * 0.16 * walk
		_mesh(meshes[2 + side], body * Transform2D(swing, hip) * Transform2D(0.0, Vector2(0, PAPER.y * 2.0) - hip))


func _mesh(mesh: ArrayMesh, where: Transform2D) -> void:
	if mesh.get_surface_count() > 0:
		draw_mesh(mesh, null, where)
