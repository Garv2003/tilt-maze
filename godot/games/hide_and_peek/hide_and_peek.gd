extends Node2D
## Hide & Peek: everyone hides in a drawn house in secret, then all take turns to
## open a place. If somebody hides right next to it, it creaks. Those who are
## found haunt one place, which will creak for nothing. The last one hidden wins
## the round, more for a place with more stars.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Pass := preload("res://shared/pass.gd")
const Shapes := preload("res://shared/shapes.gd")
const Marks := preload("res://shared/marks.gd")
const Shuffle := preload("res://shared/words.gd")
const Places := preload("res://games/hide_and_peek/places.gd")
const Page := preload("res://shared/page.gd")

const ACROSS := 4
const DOWN := 5
const FOUND := 1  # points for finding somebody
const STAR := 2  # points a star for the last one hidden
const KNOCK := 0.7  # seconds before a place opens
const SHOW := 1.5  # and to see what was in it
const ROOF := 84.0

enum Phase { NONE, HIDE, GATHER, OPEN, KNOCK, SHOW, HAUNT, END }

var rng := RandomNumberGenerator.new()
var phase := Phase.NONE
var layout: Array = []  # which place stands where
var hiding := {}  # player -> cell, only while hidden
var home := {}  # player -> cell, kept for the end
var haunted := {}  # cells that creak for nothing
var opened := {}  # cell -> whether it creaked
var caught := {}  # cell -> who was found there
var ghosts: Array[int] = []  # found just now, still to haunt
var starter := 0
var turn := 0
var played := 0
var cursor := -1
var gains := {}

var hud := Hud.new()
var pass_round := Pass.new()
var _time := 0.0
var _now := -1  # the place being opened
var _ghost_about := false  # whether a creak can be a ghost by now


func _ready() -> void:
	hud.setup(self, "hide_and_peek", "HIDE & PEEK", "A CREAK: SOMEONE HIDES RIGHT NEXT TO IT")
	Shapes.prepare(self)
	pass_round.setup(hud, "Hide in secret, then take turns to open\nIt creaks if someone is right next to it\nThe last one hidden wins the round")
	pass_round.started.connect(func() -> void:
		played = 0
		starter = rng.randi_range(0, pass_round.people - 1)
		_begin())
	pass_round.opened.connect(_opened)
	get_viewport().size_changed.connect(queue_redraw)
	restart()


func restart() -> void:
	hiding.clear()
	home.clear()
	_go(Phase.NONE)
	pass_round.lobby()


func _go(to: Phase) -> void:
	phase = to
	_time = 0.0
	cursor = -1
	queue_redraw()


func rounds() -> int:
	return 3 if pass_round.people == 3 else (2 if pass_round.people <= 5 else 1)


func private() -> bool:
	return phase in [Phase.HIDE, Phase.HAUNT]


func _begin() -> void:
	layout = range(Places.LIST.size())
	Shuffle.shuffle(layout, rng)
	for list in [hiding, home, haunted, opened, caught, gains]:
		list.clear()
	ghosts.clear()
	_ghost_about = false
	turn = 0
	_go(Phase.HIDE)
	pass_round.hand(starter, "Hide in secret")


func _opened() -> void:
	cursor = -1
	hud.message.text = "Hide!" if phase == Phase.HIDE else "You are a ghost"
	_ask()
	queue_redraw()


func _ask() -> void:
	if cursor < 0:
		pass_round.offer("Tap a place. More stars, more points" if phase == Phase.HIDE else "Tap a place. It will creak for nothing", [])
		return
	var name: String = Places.LIST[layout[cursor]][0]
	name = name.left(1).to_upper() + name.substr(1)
	pass_round.offer("%s, %d star%s" % [name, stars(cursor), "" if stars(cursor) == 1 else "s"] if phase == Phase.HIDE else name,
		[["Hide here" if phase == Phase.HIDE else "Haunt it", settle, Ui.Kind.ACCENT]])


func stars(cell: int) -> int:
	return Places.LIST[layout[cell]][1]


## A finger on a place, or Enter where the arrow keys point.
func touch(cell: int) -> void:
	if pass_round.covering or cell < 0 or hud.is_open():
		return
	if phase in [Phase.HIDE, Phase.HAUNT]:
		if opened.has(cell):
			hud.play("bad")
			return
		hud.play("tap")
		cursor = cell
		_ask()
		queue_redraw()
	elif phase == Phase.OPEN and _time > Pass.GUARD:
		if opened.has(cell):
			hud.play("bad")
			return
		_now = cell
		_go(Phase.KNOCK)
		pass_round.offer("", [])
		hud.play("tick", 0.8)


## Hides the player, or their ghost, in the chosen place.
func settle() -> void:
	if cursor < 0:
		return
	var who := pass_round.player
	if phase == Phase.HAUNT:
		haunted[cursor] = true
		_ghost_about = true
		_next_ghost()
		return
	hiding[who] = cursor
	home[who] = cursor
	turn += 1
	cursor = -1
	if turn < pass_round.people:
		pass_round.hand((starter + turn) % pass_round.people, "Hide in secret")
		return
	turn = 0
	_go(Phase.GATHER)
	hud.message.text = "All are hidden"
	pass_round.offer("Put it in the middle. Player %d opens first" % (starter + 1), [["Begin", _next_turn, Ui.Kind.ACCENT]])


func opener() -> int:
	return (starter + turn) % pass_round.people


func _next_turn() -> void:
	_go(Phase.OPEN)
	pass_round.player = opener()
	hud.message.text = "Player %d opens" % (opener() + 1)
	pass_round.offer("Player %d, tap a place to open it" % (opener() + 1), [])


static func beside(a: int, b: int) -> bool:
	return absi(a % ACROSS - b % ACROSS) + absi(a / ACROSS - b / ACROSS) == 1


func creaks(cell: int) -> bool:
	return haunted.has(cell) or hiding.values().any(func(other: int) -> bool: return beside(cell, other))


func _show() -> void:
	_go(Phase.SHOW)
	var here := hiding.keys().filter(func(who: int) -> bool: return hiding[who] == _now)
	here.sort()
	var who := opener()
	for one: int in here:
		hiding.erase(one)
		ghosts.append(one)
		if one != who:
			gains[who] = gains.get(who, 0) + FOUND
	var creak := creaks(_now)
	opened[_now] = creak
	var line := "Nobody here"
	hud.message.text = "Empty"
	if not here.is_empty():
		caught[_now] = here
		hud.message.text = "Found!"
		line = ("Player %s was hiding here" if here.size() == 1 else "Players %s were hiding here") % " and ".join(here.map(func(one: int) -> String: return str(one + 1)))
		hud.play("great")
		hud.buzz(30)
		hud.burst(cell_rect(_now).get_center(), Ui.ACCENT, 20)
	if creak:
		if here.is_empty():
			hud.message.text = "Creak!"
		hud.play("hit", 0.7)
		line += ". Creak! Someone is next to it" + (", or it is a ghost" if _ghost_about else "")
	elif here.is_empty():
		hud.play("tick", 0.6)
	pass_round.offer(line, [])


## Over when all who still hide are in one place, or nobody is.
func _after_show() -> void:
	var left := {}
	for who: int in hiding:
		left[hiding[who]] = true
	if left.size() <= 1:
		_end()
		return
	turn += 1
	_next_ghost()


func _next_ghost() -> void:
	if ghosts.is_empty():
		_next_turn()
		return
	_go(Phase.HAUNT)
	pass_round.hand(ghosts.pop_front(), "You were found. Haunt a place!")


func _end() -> void:
	_go(Phase.END)
	played += 1
	starter = (starter + 1) % pass_round.people
	var last := hiding.keys()
	last.sort()
	for who: int in last:
		gains[who] = gains.get(who, 0) + stars(hiding[who]) * STAR
	for who: int in gains:
		pass_round.score(who, gains[who])
	hud.message.text = "Nobody is left"
	var line := "All were found. No prize"
	if not last.is_empty():
		var worth := stars(hiding[last[0]]) * STAR
		hud.message.text = "Player %s wins!" % " + ".join(last.map(func(one: int) -> String: return str(one + 1))) if last.size() < 3 else "Hidden together!"
		line = "Last one hidden: %d points. Each find: %d" % [worth, FOUND]
		hud.burst(cell_rect(hiding[last[0]]).get_center(), Ui.ACCENT, 24)
	hud.play("great")
	var more := played < rounds()
	pass_round.offer(line, [["Next round" if more else "See the points", _begin if more else pass_round.finish, Ui.Kind.ACCENT]])


func advance(delta: float) -> void:
	if hud.is_open():
		return
	pass_round.advance(delta)
	var before := _time
	_time += delta
	if phase == Phase.KNOCK:
		if before < KNOCK / 2.0 and _time >= KNOCK / 2.0:
			hud.play("tick", 0.9)
		if _time >= KNOCK:
			_show()
	elif phase == Phase.SHOW and _time >= SHOW + (0.7 if opened[_now] or caught.has(_now) else 0.0):
		_after_show()


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))


func refresh() -> void:
	pass


func _unhandled_input(event: InputEvent) -> void:
	if pass_round.covering or not phase in [Phase.HIDE, Phase.HAUNT, Phase.OPEN]:
		return
	if event is InputEventScreenTouch:
		for cell in ACROSS * DOWN:
			if event.pressed and cell_rect(cell).has_point(event.position):
				touch(cell)
		return
	for way: Array in [["ui_left", -1, 0], ["ui_right", 1, 0], ["ui_up", 0, -1], ["ui_down", 0, 1]]:
		if event.is_action_pressed(way[0], true):
			var from := cursor if cursor >= 0 else 5
			var to := Vector2i(posmod(from % ACROSS + way[1], ACROSS), posmod(from / ACROSS + way[2], DOWN))
			cursor = from if cursor < 0 else to.y * ACROSS + to.x
			get_viewport().set_input_as_handled()
			queue_redraw()
			if phase != Phase.OPEN and not opened.has(cursor):
				_ask()
			elif phase != Phase.OPEN:
				pass_round.offer("Already open", [])
			return
	if event.is_action_pressed("ui_accept") and phase == Phase.OPEN and cursor >= 0:
		touch(cursor)


## The rooms, below the roof.
func _house() -> Rect2:
	return Page.stage(hud, 1).grow_individual(0, -ROOF, 0, 0)


func cell_rect(cell: int) -> Rect2:
	var house := _house()
	var size := house.size / Vector2(ACROSS, DOWN)
	return Rect2(house.position + Vector2(cell % ACROSS, cell / ACROSS) * size, size)


func _draw() -> void:
	if pass_round.covering or phase == Phase.NONE:
		return
	var house := _house()
	draw_polyline(PackedVector2Array([house.position + Vector2(0, -6), Vector2(house.get_center().x, house.position.y - ROOF + 8.0),
		house.position + Vector2(house.size.x, -6)]), Color.WHITE, 8.0)
	for cell in ACROSS * DOWN:
		_draw_cell(cell)


func _draw_cell(cell: int) -> void:
	var box := cell_rect(cell).grow(-5.0)
	var middle := box.get_center()
	var side := minf(box.size.x - 24.0, box.size.y - 26.0)
	var bright := cell == cursor or (cell == _now and phase in [Phase.KNOCK, Phase.SHOW])
	var shut := not opened.has(cell)
	draw_rect(box, Ui.ACCENT if bright else (Color.WHITE if shut else Ui.DIM), false, 8.0 if bright else 4.0)
	var there: Array = caught.get(cell, [])
	var last := phase == Phase.END and hiding.values().has(cell)
	if last:
		there = hiding.keys().filter(func(who: int) -> bool: return hiding[who] == cell)
	if there.is_empty():
		Places.draw(self, layout[cell], Rect2(middle - Vector2(side, side) / 2.0 + Vector2(-8, 2), Vector2(side, side)), Color.WHITE if shut else Ui.DIM)
	else:
		var step := minf(box.size.x / there.size(), 84.0)
		for i in there.size():
			var at := middle + Vector2((i - (there.size() - 1) / 2.0) * step, -4)
			if there.size() == 1:
				Page.player(self, there[i], at, 30.0, Ui.ACCENT if last else Color.WHITE)
			else:
				Marks.draw(self, there[i], at, minf(step * 0.36, 26.0), Ui.ACCENT if last else Color.WHITE)
	if shut:
		for i in stars(cell):
			_star(Vector2(box.end.x - 16.0, box.position.y + 20.0 + i * 24.0), 10.0)
	elif opened[cell]:
		for i in 3:
			draw_arc(box.position + Vector2(14, box.size.y - 14), 12.0 + i * 11.0, -PI / 2.0, 0.0, 10, Color.WHITE, 5.0)


func _star(at: Vector2, r: float) -> void:
	var line := PackedVector2Array()
	for i in 10:
		line.append(at + Vector2.UP.rotated(PI * i / 5.0) * r * (1.0 if i % 2 == 0 else 0.45))
	draw_colored_polygon(line, Color.WHITE)

