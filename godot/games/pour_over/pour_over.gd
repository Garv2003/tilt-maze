extends Node2D
## Pour Over: sort layers of patterned liquid. Tap a glass, then the one to pour
## into. A spare glass is always there, but taking it costs the star.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Shapes := preload("res://shared/shapes.gd")
const Hud := preload("res://shared/hud.gd")
const Save := preload("res://shared/save.gd")
const Rules := preload("res://games/pour_over/rules.gd")

const BAR := 96.0
const GAP := 16.0
const RATIO := 2.75  # height of a glass for a width of 1
const COME := 0.13
const FLOW := 0.1  # a layer
const BACK := 0.13
const LEAN := 1.25  # radians
const LOOK := 0.7

## One layer of each liquid, 120 by 80, made so that layers join up.
const PATTERNS := [
	"<rect width='120' height='80' fill='#fff'/>",
	"<g fill='#fff'><circle cx='20' cy='20' r='11'/><circle cx='60' cy='20' r='11'/><circle cx='100' cy='20' r='11'/><circle cx='40' cy='60' r='11'/><circle cx='80' cy='60' r='11'/><circle cx='0' cy='60' r='11'/><circle cx='120' cy='60' r='11'/></g>",
	"<path d='M-20 80L60 0M20 80L100 0M60 80L140 0M-60 80L20 0M100 80L180 0' stroke='#fff' stroke-width='15'/>",
	"<path d='M-10 20Q10 0 30 20T70 20T110 20T150 20M-10 60Q10 40 30 60T70 60T110 60T150 60' fill='none' stroke='#fff' stroke-width='11'/>",
	"<path d='M0 0H40V40H0ZM80 0H120V40H80ZM40 40H80V80H40Z' fill='#fff'/>",
	"<path d='M15 0V80M45 0V80M75 0V80M105 0V80' stroke='#fff' stroke-width='13'/>",
	"<g fill='none' stroke='#fff' stroke-width='9'><circle cx='30' cy='40' r='21'/><circle cx='90' cy='40' r='21'/></g>",
	"<path d='M30 10V70M0 40H60M90 10V70M62 40H118' stroke='#fff' stroke-width='14'/>",
	"<path d='M30 8L56 70H4ZM90 8L116 70H64Z' fill='#fff'/>",
]

static var _atlas: ImageTexture

var hud := Hud.new()
var level := 1
var glasses: Array = []
var way: Array[Vector2i] = []  # one way to win, found when the level was dealt
var picked := -1
var spare := false  # the spare glass is on the table
var past: Array = []  # [glasses, spare] before each pour
var pours := 0
var done := false

var _flow := {}  # the pour being shown: from, to, kind, count, time
var _end := 0.0
var _shaken := -1
var _shake := 0.0
var _keys := false
var _cursor := 0
var _dirty := true
var _seen := Rect2()
var _undo: Button
var _more: Button


func _ready() -> void:
	Shapes.prepare(self)
	_paint()
	hud.setup(self, "pour_over", "Pour Over", "Tap a glass, then where to pour")
	hud.next.connect(func() -> void: open_level(level + 1))
	_undo = _button("Undo", undo)
	_more = _button("Spare glass", take_spare)
	open_level(Save.best("pour_over") + 1)


func _button(text: String, action: Callable) -> Button:
	var node := Ui.button(text, Ui.Kind.OUTLINE)
	node.focus_mode = Control.FOCUS_NONE
	node.custom_minimum_size = Vector2.ZERO
	node.pressed.connect(action)
	add_child(node)
	return node


static func _paint() -> void:
	if _atlas != null:
		return
	var svg := "<svg xmlns='http://www.w3.org/2000/svg' width='120' height='80'>%s</svg>"
	var all := Image.create_empty(128 * PATTERNS.size(), 80, false, Image.FORMAT_RGBA8)
	all.fill(Color.BLACK)
	for i in PATTERNS.size():
		var one := Image.new()
		one.load_svg_from_string(svg % PATTERNS[i])
		one.convert(Image.FORMAT_RGBA8)
		all.blend_rect(one, Rect2i(0, 0, 120, 80), Vector2i(i * 128 + 4, 0))
	all.generate_mipmaps()
	_atlas = ImageTexture.create_from_image(all)


func restart() -> void:
	open_level(level)


func open_level(number: int) -> void:
	level = number
	var now := Rules.deal(level)
	glasses = now.glasses
	way = now.way
	picked = -1
	spare = false
	past.clear()
	pours = 0
	done = false
	_flow = {}
	_shaken = -1
	_cursor = 0
	hud.title.text = "Tray %d" % level
	hud.show_hint(["Tap a glass, then where to pour", "Only onto the same pattern"][level - 1] if level < 3 else "", 9999.0)
	_changed()


func _changed() -> void:
	var pure := 0
	var kinds := {}
	for glass in glasses:
		pure += int(Rules.is_pure(glass))
		for kind in glass:
			kinds[kind] = true
	hud.message.text = "%d / %d" % [pure, kinds.size()]
	_undo.disabled = past.is_empty()
	_undo.modulate.a = 0.45 if past.is_empty() else 1.0
	_more.disabled = spare
	_more.modulate.a = 0.45 if spare else 1.0
	_dirty = true


func tap(glass: int) -> void:
	if done or glass < 0 or glass >= glasses.size():
		return
	settle()
	_dirty = true
	if picked < 0:
		if glasses[glass].is_empty() or Rules.is_pure(glasses[glass]):
			_refuse(glass)
			return
		picked = glass
		hud.play("tick")
		return
	if glass == picked:
		picked = -1
		hud.play("tick", 0.8)
		return
	if Rules.amount(glasses, picked, glass) == 0:
		# A tap on another glass with something in it picks that one instead.
		if Rules.is_pure(glasses[glass]):
			_refuse(glass)
		else:
			_refuse(glass)
			picked = glass
			if past.size() < 6:
				hud.show_hint("That glass is full" if glasses[glass].size() == Rules.DEEP else "Only onto the same pattern", 3.0)
		return
	pour(picked, glass)


func _refuse(glass: int) -> void:
	_shaken = glass
	_shake = 0.3
	hud.play("tick", 0.6)


func pour(from: int, to: int) -> void:
	settle()
	var count := Rules.amount(glasses, from, to)
	if count == 0:
		return
	past.append([glasses, spare])
	_flow = {"from": from, "to": to, "kind": glasses[from][-1], "count": count, "time": 0.0}
	glasses = Rules.pour(glasses, from, to)
	picked = -1
	pours += 1
	hud.play("whoosh", 0.9 + 0.1 * glasses[to].size())
	if pours == 2 and level == 1:
		hud.show_hint("Undo is always free", 9999.0)
	if Rules.is_done(glasses):
		done = true
		_end = LOOK
	_changed()


## Jumps to the end of the pour being shown.
func settle() -> void:
	if _flow.is_empty():
		return
	var to: int = _flow.to
	_flow = {}
	_dirty = true
	if Rules.is_pure(glasses[to]):
		hud.play("great" if done else "good", 1.0 + 0.1 * pours / 10.0)
		hud.buzz(20)
		hud.burst(_glass(to).get_center() - Vector2(0, _seen.size.y * 0.4), Ui.ACCENT, 16)
	else:
		hud.play("tap", 0.8 + 0.12 * glasses[to].size())
		hud.buzz(8)
		if not done and Rules.useful(glasses).is_empty():
			hud.show_hint("Stuck? Undo, or take the spare" if not spare else "Stuck? Tap Undo", 6.0)


func undo() -> void:
	if past.is_empty() or done:
		return
	_flow = {}
	var before: Array = past.pop_back()
	glasses = before[0]
	spare = before[1]
	picked = -1
	hud.play("tick", 0.8)
	hud.show_hint("", 0.1)
	_changed()


## One more empty glass, for the star.
func take_spare() -> void:
	if spare or done:
		return
	settle()
	past.append([glasses, spare])
	glasses = glasses.duplicate(true)
	glasses.append([])
	spare = true
	picked = -1
	hud.play("open")
	hud.show_hint("Undo it to win the star back", 5.0)
	_changed()


func advance(delta: float) -> void:
	if not _flow.is_empty():
		_flow.time += delta
		_dirty = true
		if _flow.time >= COME + FLOW * _flow.count + BACK:
			settle()
	if _shake > 0.0:
		_shake -= delta
		_dirty = true
	if done and _flow.is_empty() and _end > 0.0:
		_end -= delta
		if _end <= 0.0:
			hud.cleared(level, "Cleared" if spare else "A star!", "With the spare glass" if spare else "Without the spare glass")


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	var room := hud.area()
	if room != _seen_room:
		_seen_room = room
		_dirty = true
		var wide := minf(room.size.x, 620.0)
		var each := (wide - GAP) / 2.0
		for i in 2:
			var node := _undo if i == 0 else _more
			node.size = Vector2(each, BAR)
			node.position = Vector2(room.get_center().x - wide / 2.0 + i * (each + GAP), room.end.y - BAR)
	if _dirty:
		_dirty = false
		_seen = _glass(0)
		queue_redraw()


var _seen_room := Rect2()


## Up to five glasses stand in one row, more in two.
func _glass(which: int) -> Rect2:
	var room := hud.area()
	room.size.y -= BAR + GAP
	var count := glasses.size()
	var rows := 1 if count <= 5 else 2
	var across := ceili(count / float(rows))
	var pitch := minf(room.size.x / maxf(across, 4.0), 150.0)
	var wide := pitch * 0.76
	var tall := wide * RATIO
	var line := room.size.y / rows
	tall = minf(tall, line * 0.74)
	var row := which / across
	var here := across if row < rows - 1 else count - across * (rows - 1)
	var x := room.get_center().x + (which % across - (here - 1) / 2.0) * pitch
	var y := room.position.y + line * (row + 0.56)
	return Rect2(x - wide / 2.0, y - tall / 2.0, wide, tall)


func glass_at(point: Vector2) -> int:
	for i in glasses.size():
		var rect := _glass(i)
		if rect.grow_individual(rect.size.x * 0.15, rect.size.y * 0.16, rect.size.x * 0.15, rect.size.y * 0.1).has_point(point):
			return i
	return -1


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_keys = false
			tap(glass_at(event.position))
	elif event is InputEventKey and event.pressed and event.keycode in [KEY_Z, KEY_BACKSPACE]:
		undo()
	elif event.is_action_pressed("ui_accept"):
		if _keys:
			tap(_cursor)
		_keys = true
		_dirty = true
	else:
		for way_ in [["ui_left", -1], ["ui_right", 1], ["ui_up", -2], ["ui_down", 2]]:
			if event.is_action_pressed(way_[0], true):
				var by: int = way_[1]
				if absi(by) == 2:
					by = ceili(glasses.size() / 2.0) * signi(by) if glasses.size() > 5 else 0
				if _keys:
					_cursor = clampi(_cursor + by, 0, glasses.size() - 1)
				_keys = true
				_dirty = true


func _draw() -> void:
	var moving: int = _flow.get("from", -1)
	for i in glasses.size():
		if i == moving:
			continue
		var rect := _glass(i)
		if i == picked:
			rect.position.y -= rect.size.y * 0.1
		if i == _shaken and _shake > 0.0:
			rect.position.x += sin(_shake * 60.0) * 6.0
		var layers: Array = glasses[i]
		var part := 1.0
		var fresh := 0
		if not _flow.is_empty() and i == _flow.to:
			fresh = _flow.count
			part = clampf((_flow.time - COME) / (FLOW * fresh), 0.0, 1.0)
		_draw_glass(rect, layers, fresh, part, i == picked, _keys and i == _cursor)
	if moving >= 0:
		_draw_moving(moving)


## The glass that pours swings over the other one, leans, and goes back.
func _draw_moving(which: int) -> void:
	var home := _glass(which)
	var over := _glass(_flow.to)
	var right: bool = over.position.x >= home.position.x
	var spill: float = FLOW * _flow.count
	var time: float = _flow.time
	var near := smoothstep(0.0, 1.0, clampf(time / COME, 0.0, 1.0)) * (1.0 - smoothstep(0.0, 1.0, clampf((time - COME - spill) / BACK, 0.0, 1.0)))
	var flowed := clampf((time - COME) / spill, 0.0, 1.0)
	# Its lip is the pivot, so the stream falls from the right place.
	var lip := Vector2(home.end.x if right else home.position.x, home.position.y)
	var to := Vector2(over.get_center().x, over.position.y - over.size.y * 0.1)
	var pivot := lip.lerp(to, near)
	var layers: Array = glasses[which].duplicate()
	for i in _flow.count:
		layers.append(_flow.kind)
	if flowed > 0.0 and flowed < 1.0:
		var depth: float = over.end.y - over.size.y * 0.23 * (glasses[_flow.to].size() - _flow.count * (1.0 - flowed)) - over.size.y * 0.04
		var stream := Rect2(to.x - 6.0, to.y, 12.0, maxf(0.0, depth - to.y))
		draw_rect(stream, Color.WHITE)
	draw_set_transform(pivot, (LEAN if right else -LEAN) * near)
	_draw_glass(Rect2(home.position - lip, home.size), layers, _flow.count, 1.0 - flowed, false, false)
	draw_set_transform(Vector2.ZERO)


## `fresh` layers at the top are shown only in `part`.
func _draw_glass(rect: Rect2, layers: Array, fresh: int, part: float, bright: bool, marked: bool) -> void:
	var line := maxf(5.0, rect.size.x * 0.055)
	var inner := rect.grow(-line - 2.0)
	inner.position.y -= line
	var tall := rect.size.y * 0.23
	var pure: bool = fresh == 0 and Rules.is_pure(layers)
	var edge := Ui.ACCENT if bright or marked else Color.WHITE if not layers.is_empty() or fresh > 0 else Color(0.68, 0.68, 0.68)
	var bottom := inner.end.y
	for i in layers.size():
		var share := 1.0 if i < layers.size() - fresh else clampf(part * fresh - (i - (layers.size() - fresh)), 0.0, 1.0)
		if share <= 0.0:
			break
		var kind: int = layers[i]
		var high := tall * share
		var from := Rect2(kind * 128 + 4, 80.0 * (1.0 - share), 120, 80.0 * share)
		draw_texture_rect_region(_atlas, Rect2(inner.position.x, bottom - high, inner.size.x, high), from)
		bottom -= high
		if i == layers.size() - 1 or layers[i + 1] != kind or i + 1 >= layers.size() - fresh and part <= 0.0:
			# A line on top of each liquid keeps neighbours apart.
			draw_rect(Rect2(inner.position.x, bottom - 1.0, inner.size.x, 7.0), Color.BLACK)
			draw_rect(Rect2(inner.position.x, bottom + 2.0, inner.size.x, 3.0), Color(0.75, 0.75, 0.75))
	draw_rect(Rect2(rect.position, Vector2(line, rect.size.y)), edge)
	draw_rect(Rect2(rect.end.x - line, rect.position.y, line, rect.size.y), edge)
	draw_rect(Rect2(rect.position.x, rect.end.y - line, rect.size.x, line), edge)
	for x in [rect.position.x - line * 0.7, rect.end.x - line * 1.3]:
		draw_rect(Rect2(x, rect.position.y - line * 0.5, line * 2.0, line), edge)
	if pure:
		# A lid: this one is finished.
		Shapes.bar(self, Rect2(rect.position.x - line, rect.position.y - line * 2.6, rect.size.x + line * 2.0, line * 2.6), line, Ui.ACCENT)
	if marked:
		draw_rect(rect.grow(line * 2.2), Ui.ACCENT, false, 5.0)
