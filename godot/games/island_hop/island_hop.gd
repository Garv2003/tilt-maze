extends Node2D
## Island Hop: join the islands with one or two bridges until each has as many
## as its number says and all of them hang together. Bridges never cross.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Save := preload("res://shared/save.gd")
const Logic := preload("res://games/island_hop/logic.gd")

const BUTTONS := 104.0
const POP_TIME := 0.25
const WIN_TIME := 1.5
const LESSONS := [
	"DRAG FROM ONE ISLAND TO THE NEXT",
	"DRAG AGAIN FOR A SECOND BRIDGE",
	"THE NUMBER SAYS HOW MANY BRIDGES IT NEEDS",
]
const WAYS := {
	"ui_left": Vector2i.LEFT, "ui_right": Vector2i.RIGHT,
	"ui_up": Vector2i.UP, "ui_down": Vector2i.DOWN,
}

static var _maps := PackedStringArray()

var level := 1
var logic := Logic.new()
var answer := PackedInt32Array()
var built := PackedInt32Array()  # bridges on each link
var hints := 0
var done := false

var hud := Hud.new()

var _size := Vector2i.ONE
var _trail: Array[Vector2i] = []  # undo: link, bridges before
var _picked := -1  # island chosen by tap or key
var _cursor := 0
var _keys := false
var _finger := -1
var _from := -1  # island under the finger that went down
var _start := Vector2.ZERO
var _aim := -1  # link a drag points along
var _glow := -1  # island worth looking at
var _apart := {}  # islands cut off when every number is right
var _link_age := PackedFloat32Array()
var _spot_age := PackedFloat32Array()
var _blocker := -1
var _blocked := 9.0
var _wave := 0.0
var _moving := true
var _seen := Rect2()
var _undo := _button("Undo", undo)
var _hint := _button("Hint", hint)


func _ready() -> void:
	hud.setup(self, "island_hop", "ISLAND HOP")
	hud.next.connect(func() -> void: deal(level + 1))
	hud.add_child(_undo)
	hud.add_child(_hint)
	deal(Save.best("island_hop") + 1)


func restart() -> void:
	deal(level)


static func maps() -> PackedStringArray:
	if _maps.is_empty():
		_maps = FileAccess.get_file_as_string("res://games/island_hop/levels.txt").replace("\r", "").strip_edges().split("\n")
	return _maps


## [logic, answer] of a level. After the last map the harder half comes round
## again, mirrored a new way each time.
static func map(number: int) -> Array:
	var all := maps()
	var index := number - 1
	var turn := 0
	if index >= all.size():
		var half := all.size() / 2
		turn = 1 + (index - all.size()) / half % 3
		index = half + (index - all.size()) % half
	var parts := all[index].split("|")
	var spots: Array[Vector2i] = []
	var numbers: Array[int] = []
	var far := Vector2i.ZERO
	for word in parts[0].split(" "):
		spots.append(Vector2i(int(word[0]), int(word[1])))
		numbers.append(int(word[2]))
		far = far.max(spots[-1])
	var made := Logic.new()
	made.setup(spots, numbers)
	var counts := {}
	for link in made.ends.size():
		counts[made.ends[link]] = int(parts[1][link])
	if turn > 0:
		for i in spots.size():
			if turn & 1:
				spots[i].x = far.x - spots[i].x
			if turn & 2:
				spots[i].y = far.y - spots[i].y
		made.setup(spots, numbers)
	var right := PackedInt32Array()
	for pair in made.ends:
		right.append(counts[pair] if counts.has(pair) else counts[Vector2i(pair.y, pair.x)])
	return [made, right]


func deal(number: int) -> void:
	level = number
	var now := map(level)
	logic = now[0]
	answer = now[1]
	_size = Vector2i.ONE
	for spot in logic.spots:
		_size = _size.max(spot + Vector2i.ONE)
	built.resize(answer.size())
	built.fill(0)
	_link_age.resize(answer.size())
	_link_age.fill(9.0)
	_spot_age.resize(logic.spots.size())
	_spot_age.fill(9.0)
	_trail.clear()
	hints = 0
	done = false
	_picked = -1
	_cursor = 0
	_finger = -1
	_from = -1
	_aim = -1
	_glow = -1
	_apart = {}
	_blocked = 9.0
	_wave = 0.0
	hud.title.text = "MAP %d" % level
	hud.show_hint(LESSONS[level - 1] if level <= LESSONS.size() else "", 9999.0)
	_guide()
	_count()
	_moving = true


func bridges_at(island: int) -> int:
	var sum := 0
	for link in logic.links[island]:
		sum += built[link]
	return sum


## The link from an island in a direction, or -1.
func link_towards(island: int, way: Vector2i) -> int:
	for link in logic.links[island]:
		var other := logic.ends[link].x + logic.ends[link].y - island
		if (logic.spots[other] - logic.spots[island]).sign() == way:
			return link
	return -1


## None, one, two, none again.
func cycle(link: int) -> void:
	if done:
		return
	if built[link] == 0:
		for other in logic.crosses[link]:
			if built[other] > 0:
				_blocker = other
				_blocked = 0.0
				_moving = true
				hud.play("hit")
				hud.buzz(25)
				hud.show_hint("BRIDGES CANNOT CROSS", 2.5)
				return
	_trail.append(Vector2i(link, built[link]))
	_build(link, (built[link] + 1) % 3)


func undo() -> void:
	if done or _trail.is_empty():
		return
	var last: Vector2i = _trail.pop_back()
	_build(last.x, last.y)


func _build(link: int, count: int) -> void:
	var more := count > built[link]
	built[link] = count
	_link_age[link] = 0.0
	_moving = true
	_glow = -1
	var ready_now := 0
	var over := false
	for island in [logic.ends[link].x, logic.ends[link].y]:
		var left := logic.needs[island] - bridges_at(island)
		if left == 0:
			ready_now += 1
			_spot_age[island] = 0.0
		over = over or left < 0
	if over:
		hud.play("tick", 0.6)
		hud.show_hint("TOO MANY BRIDGES ON THAT ISLAND", 2.5)
	elif more and ready_now > 0:
		hud.play("good", 0.9 + 0.9 * _islands_done() / logic.spots.size())
		if ready_now == 2:
			hud.buzz(14)
	else:
		hud.play("tap" if more else "tick", 1.0 + count * 0.12)
	hud.buzz(8)
	_count()
	_apart = {}
	if _islands_done() == logic.spots.size():
		if logic.joined(built):
			_win()
			return
		# Every number is right, yet part of the map is cut off.
		var near := logic.group(built, 0)
		for island in logic.spots.size():
			if not near.has(island):
				_apart[island] = true
		hud.play("hit", 0.7)
		hud.show_hint("ALL ISLANDS MUST JOIN UP", 9999.0)
	_guide()


func _win() -> void:
	done = true
	_picked = -1
	_glow = -1
	_wave = 0.0
	hud.show_hint("")
	hud.play("great")
	hud.buzz(25)


func _islands_done() -> int:
	var count := 0
	for island in logic.spots.size():
		count += int(bridges_at(island) == logic.needs[island])
	return count


func _count() -> void:
	hud.message.text = "%d / %d" % [_islands_done(), logic.spots.size()]


## The first maps show where to look.
func _guide() -> void:
	if level <= 2 and not done:
		_glow = _sure().x


## An island and a link of it that surely needs one more bridge.
func _sure() -> Vector2i:
	for island in logic.spots.size():
		var need := logic.needs[island] - bridges_at(island)
		if need <= 0:
			continue
		var room := 0
		var rooms := {}
		for link in logic.links[island]:
			var other := logic.ends[link].x + logic.ends[link].y - island
			var most := mini(2 - built[link], logic.needs[other] - bridges_at(other))
			for across in logic.crosses[link]:
				if built[across] > 0:
					most = 0
			rooms[link] = maxi(most, 0)
			room += rooms[link]
		for link in rooms:
			if need > room - rooms[link] and built[link] < answer[link]:
				return Vector2i(island, link)
	for link in answer.size():
		if built[link] < answer[link]:
			return Vector2i(logic.ends[link].x, link)
	return Vector2i(-1, -1)


## Takes away a wrong bridge, or points at an island, then builds for you.
func hint() -> void:
	if done:
		return
	for link in answer.size():
		if built[link] > answer[link]:
			hints += 1
			_trail.append(Vector2i(link, built[link]))
			_build(link, answer[link])
			hud.show_hint("THAT WAS ONE BRIDGE TOO MANY", 3.0)
			return
	var sure := _sure()
	if _glow != sure.x:
		hints += 1
		_glow = sure.x
		_spot_age[_glow] = 0.0
		_moving = true
		hud.play("tick", 1.4)
		hud.show_hint("THIS ISLAND IS SURE OF A BRIDGE", 4.0)
		return
	_trail.append(Vector2i(sure.y, built[sure.y]))
	_build(sure.y, built[sure.y] + 1)


func advance(delta: float) -> void:
	_blocked += delta
	if _moving:
		for i in _link_age.size():
			_link_age[i] += delta
		for i in _spot_age.size():
			_spot_age[i] += delta
	if done and _wave < WIN_TIME:
		var before := int(_wave / 0.1)
		_wave += delta
		if int(_wave / 0.1) > before and before < 9:
			hud.play("tick", 1.0 + before * 0.12)
		if _wave >= WIN_TIME:
			hud.cleared(level, "ALL JOINED UP" if hints > 0 else "PERFECT",
				"" if hints == 0 else "1 hint" if hints == 1 else "%d hints" % hints)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	var room := hud.area()
	if room != _seen:
		_seen = room
		_moving = true
		var wide := (room.size.x - 20.0) / 2.0
		for i in 2:
			var button: Button = [_undo, _hint][i]
			button.position = Vector2(room.position.x + i * (wide + 20.0), room.end.y - BUTTONS)
			button.size = Vector2(wide, BUTTONS)
	if not _moving:
		return
	queue_redraw()
	_moving = done and _wave < WIN_TIME or _finger >= 0 or _blocked < 0.6
	for age in _link_age:
		_moving = _moving or age < POP_TIME
	for age in _spot_age:
		_moving = _moving or age < POP_TIME


# --- Input ---

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_keys = false
		_moving = true
		if event.pressed and _finger == -1:
			_finger = event.index
			_start = event.position
			_from = _island_near(event.position)
			_aim = -1
		elif not event.pressed and event.index == _finger:
			_finger = -1
			if _aim >= 0:
				_picked = -1
				cycle(_aim)
			elif event.position.distance_to(_start) < _side() * 0.35:
				tap(_from, _start)
			_aim = -1
			_from = -1
	elif event is InputEventScreenDrag and event.index == _finger and _from >= 0:
		var by: Vector2 = event.position - _start
		var way := Vector2i(int(signf(by.x)), 0) if absf(by.x) > absf(by.y) else Vector2i(0, int(signf(by.y)))
		var before := _aim
		_aim = link_towards(_from, way) if by.length() > _side() * 0.35 else -1
		if _aim >= 0 and _aim != before:
			hud.play("tick", 1.2)
	elif event.is_action_pressed("ui_accept"):
		_moving = true
		if not _keys:
			_keys = true
			return
		_picked = -1 if _picked == _cursor else _cursor
		hud.play("tick")
	else:
		for action in WAYS:
			if event.is_action_pressed(action, true):
				_moving = true
				if not _keys:
					_keys = true
				elif _picked >= 0:
					var link := link_towards(_picked, WAYS[action])
					if link >= 0:
						cycle(link)
				else:
					_cursor = _next_island(_cursor, WAYS[action])


## Tap an island and then one beside it, or tap a bridge to change it.
func tap(island: int, at: Vector2) -> void:
	if done:
		return
	if island < 0:
		var link := _link_near(at)
		_picked = -1
		if link >= 0:
			cycle(link)
		return
	if _picked >= 0:
		for link in logic.links[_picked]:
			if island != _picked and island in [logic.ends[link].x, logic.ends[link].y]:
				_picked = -1
				cycle(link)
				return
	_picked = -1 if _picked == island else island
	hud.play("tick", 1.2)


## The closest island in that direction, even if it is not in line.
func _next_island(from: int, way: Vector2i) -> int:
	var best := from
	var least := INF
	for i in logic.spots.size():
		var by := Vector2(logic.spots[i] - logic.spots[from])
		var ahead := by.dot(Vector2(way))
		if ahead > 0.0:
			var price := ahead + absf(by.cross(Vector2(way))) * 2.0
			if price < least:
				least = price
				best = i
	return best


func _island_near(at: Vector2) -> int:
	var best := -1
	var least := maxf(_side() * 0.5, 44.0)
	for i in logic.spots.size():
		var far := at.distance_to(_place(i))
		if far < least:
			least = far
			best = i
	return best


func _link_near(at: Vector2) -> int:
	var best := -1
	var least := maxf(_side() * 0.35, 40.0)
	for link in logic.ends.size():
		var close := Geometry2D.get_closest_point_to_segment(at, _place(logic.ends[link].x), _place(logic.ends[link].y))
		var far := at.distance_to(close) - (20.0 if built[link] > 0 else 0.0)
		if far < least:
			least = far
			best = link
	return best


# --- Drawing ---

func _side() -> float:
	var room := hud.area()
	return minf(170.0, minf(room.size.x / _size.x, (room.size.y - BUTTONS - 24.0) / _size.y))


func _place(island: int) -> Vector2:
	var room := hud.area()
	room.size.y -= BUTTONS + 24.0
	return room.get_center() + (Vector2(logic.spots[island]) - Vector2(_size - Vector2i.ONE) / 2.0) * _side()


func _draw() -> void:
	var side := _side()
	var radius := side * 0.35
	for link in logic.ends.size():
		var a := _place(logic.ends[link].x)
		var b := _place(logic.ends[link].y)
		var way := (b - a).normalized()
		a += way * (radius + 4.0)
		b -= way * (radius + 4.0)
		if built[link] == 0:
			var shut := false
			for other in logic.crosses[link]:
				shut = shut or built[other] > 0
			if link == _aim:
				draw_line(a, b, Color.WHITE, 8.0)
			elif not shut and not done:
				draw_line(a, b, Color(0.24, 0.24, 0.24), 3.0)
			continue
		var pop := clampf(_link_age[link] / POP_TIME, 0.0, 1.0)
		var thick := 11.0 + sin(pop * PI) * 7.0
		var aside := way.orthogonal() * (11.0 if built[link] == 2 else 0.0)
		var tone := Ui.ACCENT
		if link == _blocker and _blocked < 0.6 and int(_blocked * 10.0) % 2 == 0:
			tone = Color.WHITE
		draw_line(a + aside, b + aside, tone, thick)
		if built[link] == 2:
			draw_line(a - aside, b - aside, tone, thick)
		if link == _aim:
			draw_line(a, b, Color.WHITE, 4.0)
	for i in logic.spots.size():
		_island(i, radius)


func _island(i: int, radius: float) -> void:
	var at := _place(i)
	var left := logic.needs[i] - bridges_at(i)
	var pop := clampf(_spot_age[i] / POP_TIME, 0.0, 1.0)
	var size := radius * (1.0 + sin(pop * PI) * 0.16)
	if done:
		var late := _wave - 0.05 - Vector2(logic.spots[i]).length() * 0.07
		size *= 1.0 + sin(clampf(late / 0.3, 0.0, 1.0) * PI) * 0.25
	if i == _picked or i == _from or i == _glow or _apart.has(i) or _keys and i == _cursor:
		draw_circle(at, size + 13.0, Color.BLACK, true, -1.0, true)
		draw_circle(at, size + 10.0, Ui.ACCENT, false, 7.0 if i != _picked else 12.0, true)
	draw_circle(at, size, Color.WHITE, true, -1.0, true)
	if left != 0:
		draw_circle(at, size - 5.0, Color.BLACK, true, -1.0, true)
	var text := str(logic.needs[i]) + ("!" if left < 0 else "")
	var points := int(maxf(30.0, radius * 1.1))
	var font := ThemeDB.fallback_font
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	draw_string(font, at + Vector2(-wide / 2.0, points * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, points,
		Color.BLACK if left == 0 else Color.WHITE)


static func _button(text: String, action: Callable) -> Button:
	var node := Ui.button(text, Ui.Kind.OUTLINE)
	node.focus_mode = Control.FOCUS_NONE
	node.custom_minimum_size = Vector2.ZERO
	node.pressed.connect(action)
	return node
