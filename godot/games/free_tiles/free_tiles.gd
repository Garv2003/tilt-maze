extends Node2D
## Free Tiles: take away pairs of tiles that are alike. Only a tile with nothing
## on it and a free long side can go.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Save := preload("res://shared/save.gd")
const Rules := preload("res://games/free_tiles/rules.gd")

const BAR := 96.0
const GAP := 16.0
const RATIO := 1.2  # height of a tile for a width of 1
const RISE := 0.075  # how far each layer is moved up and left, in widths
const LEAVE := 0.28
const LOOK := 0.5

## Drawn black in a 100 by 100 box.
const SHAPES := [
	"<circle cx='50' cy='50' r='40' fill='#000'/>",
	"<circle cx='50' cy='50' r='33' fill='none' stroke='#000' stroke-width='14'/>",
	"<rect x='14' y='14' width='72' height='72' fill='#000'/>",
	"<rect x='19' y='19' width='62' height='62' fill='none' stroke='#000' stroke-width='14'/>",
	"<path d='M50 10L92 86L8 86Z' fill='#000'/>",
	"<path d='M50 22L82 80L18 80Z' fill='none' stroke='#000' stroke-width='12'/>",
	"<path d='M50 5L88 50L50 95L12 50Z' fill='#000'/>",
	"<path d='M37 8H63V37H92V63H63V92H37V63H8V37H37Z' fill='#000'/>",
	"<path d='M18 18L82 82M82 18L18 82' stroke='#000' stroke-width='20' stroke-linecap='round'/>",
	"<path d='M50 5L62 37L96 38L69 59L79 92L50 73L21 92L31 59L4 38L38 37Z' fill='#000'/>",
	"<path d='M66 10A42 42 0 1 0 66 90A34 34 0 0 1 66 10Z' fill='#000'/>",
	"<path d='M50 90C22 66 8 50 8 32C8 18 19 9 31 9C40 9 47 15 50 25C53 15 60 9 69 9C81 9 92 18 92 32C92 50 78 66 50 90Z' fill='#000'/>",
	"<path d='M10 22H90M10 50H90M10 78H90' stroke='#000' stroke-width='15' stroke-linecap='round'/>",
	"<path d='M6 34Q20 10 35 34T64 34T94 34M6 70Q20 46 35 70T64 70T94 70' fill='none' stroke='#000' stroke-width='13' stroke-linecap='round'/>",
	"<circle cx='27' cy='27' r='17' fill='#000'/><circle cx='73' cy='27' r='17' fill='#000'/><circle cx='27' cy='73' r='17' fill='#000'/><circle cx='73' cy='73' r='17' fill='#000'/>",
	"<path d='M50 6L90 48H66V94H34V48H10Z' fill='#000'/>",
	"<path d='M14 8H86L58 50L86 92H14L42 50Z' fill='#000'/>",
	"<path d='M50 5C62 28 82 44 82 63C82 81 68 94 50 94C32 94 18 81 18 63C18 44 38 28 50 5Z' fill='#000'/>",
	"<circle cx='50' cy='22' r='19' fill='#000'/><circle cx='77' cy='42' r='19' fill='#000'/><circle cx='67' cy='74' r='19' fill='#000'/><circle cx='33' cy='74' r='19' fill='#000'/><circle cx='23' cy='42' r='19' fill='#000'/><circle cx='50' cy='50' r='11' fill='#fff'/>",
	"<path d='M6 68A44 44 0 0 1 94 68Z' fill='#000'/>",
	"<path d='M60 4L16 56H44L36 96L84 40H54Z' fill='#000'/>",
	"<circle cx='50' cy='50' r='38' fill='none' stroke='#000' stroke-width='11'/><circle cx='50' cy='50' r='16' fill='#000'/>",
	"<path d='M50 6L94 46H82V92H18V46H6Z' fill='#000'/><rect x='41' y='60' width='18' height='32' fill='#fff'/>",
	"<circle cx='50' cy='20' r='15' fill='#000'/><circle cx='50' cy='50' r='15' fill='#000'/><circle cx='50' cy='80' r='15' fill='#000'/>",
]
const FACE := Rect2(8, 392, 160, 192)
const NIGHT := Rect2(184, 392, 160, 192)
const SIDE := Rect2(360, 392, 160, 192)

static var _atlas: ImageTexture
static var _dark: ImageTexture  # the same shapes in white

var rng := RandomNumberGenerator.new()
var hud := Hud.new()
var rules := Rules.new()
var level := 1
var picked := -1
var done := false
var past: Array[Vector2i] = []
var undone := 0
var hinted := Vector2i(-1, -1)

var _order: Array[int] = []  # from the bottom up, for drawing
var _leaving: Array = []  # [tile, time]
var _shaken := -1
var _shake := 0.0
var _end := 0.0
var _keys := false
var _cursor := 0
var _dirty := true
var _seen := Rect2()
var _undo: Button
var _hint: Button


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_paint()
	hud.setup(self, "free_tiles", "Free Tiles", "Take pairs that are alike")
	hud.next.connect(func() -> void: open_level(level + 1))
	_undo = _button("Undo", undo)
	_hint = _button("Hint", show_pair)
	open_level(Save.best("free_tiles") + 1)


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
	var svg := "<svg xmlns='http://www.w3.org/2000/svg' width='1024' height='600'>"
	for i in SHAPES.size():
		svg += "<g transform='translate(%d %d) scale(1.08)'>%s</g>" % [i % 8 * 128 + 10, i / 8 * 128 + 10, SHAPES[i]]
	for part in [[FACE, "#fff", "#000"], [NIGHT, "#000", "#fff"], [SIDE, "#8a8a8a", "#000"]]:
		var rect: Rect2 = part[0]
		svg += "<rect x='%d' y='%d' width='%d' height='%d' rx='20' fill='%s' stroke='%s' stroke-width='6'/>" % [rect.position.x + 3, rect.position.y + 3, rect.size.x - 6, rect.size.y - 6, part[1], part[2]]
	_atlas = _picture(svg + "</svg>")
	_dark = _picture((svg + "</svg>").replace("#fff", "#abc").replace("#000", "#fff").replace("#abc", "#000"))


static func _picture(svg: String) -> ImageTexture:
	var image := Image.new()
	image.load_svg_from_string(svg)
	image.fix_alpha_edges()
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func restart() -> void:
	open_level(level)


func open_level(number: int) -> void:
	level = number
	rules.deal(level)
	_order.assign(range(rules.at.size()))
	picked = -1
	done = false
	undone = 0
	past.clear()
	_leaving.clear()
	hinted = Vector2i(-1, -1)
	_shaken = -1
	_cursor = rules.open()[0]
	hud.title.text = "Table %d" % level
	hud.show_hint("Take pairs that are alike" if level < 3 else "", 9999.0)
	_changed()


func _changed() -> void:
	hud.message.text = "%d left" % rules.left
	_undo.disabled = past.is_empty()
	_undo.modulate.a = 0.45 if past.is_empty() else 1.0
	_dirty = true


## A tap on a tile: picks it, or takes the pair when it is like the one picked.
func tap(tile: int) -> void:
	if done or tile < 0 or rules.gone[tile] == 1:
		return
	_dirty = true
	if not rules.is_open(tile):
		_shaken = tile
		_shake = 0.3
		hud.play("tick", 0.6)
		hud.show_hint("Another tile lies on it" if rules.is_covered(tile) else "Its left or right must be free", 3.0)
		return
	if tile == picked:
		picked = -1
		hud.play("tick", 0.8)
	elif picked >= 0 and rules.kind[picked] == rules.kind[tile]:
		take(Vector2i(picked, tile))
	else:
		picked = tile
		hud.play("tick")


func take(pair: Vector2i) -> void:
	var before := rules.open().size()
	rules.take(pair)
	past.append(pair)
	picked = -1
	hinted = Vector2i(-1, -1)
	for tile in [pair.x, pair.y]:
		_leaving.append([tile, 0.0])
		hud.burst(_face(tile).get_center(), Color.WHITE, 6)
	hud.buzz(10)
	var freed := rules.open().size() - before + 2
	hud.play("good", 0.9 + 0.1 * mini(freed, 6))
	if past.size() == 1:
		hud.show_hint("", 0.1)
	if rules.left == 0:
		done = true
		_end = LOOK
		hud.play("great")
	elif rules.pairs().is_empty():
		hud.play("bad")
		hud.show_hint("No pairs left. Tap Undo", 9999.0)
	_changed()


func undo() -> void:
	if past.is_empty() or done:
		return
	rules.put_back(past.pop_back())
	undone += 1
	picked = -1
	hinted = Vector2i(-1, -1)
	_leaving.clear()
	hud.play("tick", 0.8)
	hud.show_hint("No pairs left. Tap Undo" if rules.pairs().is_empty() else "", 9999.0)
	_changed()


## Frames a pair to take. From a table that cannot be won it says so.
func show_pair() -> void:
	if done:
		return
	picked = -1
	hinted = rules.advice(rng)
	if hinted.x < 0:
		var all := rules.pairs()
		hud.play("tick", 0.6)
		if all.is_empty():
			hud.show_hint("No pairs left. Tap Undo", 9999.0)
		else:
			hinted = all[0]
			hud.show_hint("This looks hard to win. Try Undo", 6.0)
	else:
		hud.play("open")
	_dirty = true


func advance(delta: float) -> void:
	for i in range(_leaving.size() - 1, -1, -1):
		_leaving[i][1] += delta
		_dirty = true
		if _leaving[i][1] >= LEAVE:
			_leaving.remove_at(i)
	if _shake > 0.0:
		_shake -= delta
		_dirty = true
	if done and _end > 0.0:
		_end -= delta
		if _end <= 0.0:
			var word := "Perfect" if undone == 0 else "Cleared"
			hud.cleared(level, word, "Never took a step back" if undone == 0 else "%d steps back" % undone)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	var box := _box()
	if box != _seen:
		_seen = box
		_dirty = true
		var room := hud.area()
		var wide := minf(room.size.x, 620.0)
		var each := (wide - GAP) / 2.0
		for i in 2:
			var node := _undo if i == 0 else _hint
			node.size = Vector2(each, BAR)
			node.position = Vector2(room.get_center().x - wide / 2.0 + i * (each + GAP), room.end.y - BAR)
	if _dirty:
		_dirty = false
		queue_redraw()


## Only as large as this table needs, so small ones get larger tiles.
func _box() -> Rect2:
	var room := hud.area()
	room.size.y -= BAR + GAP
	var least := Vector2(99, 99)
	var most := Vector2.ZERO
	for one in rules.at:
		least = least.min(Vector2(one.x, one.y))
		most = most.max(Vector2(one.x + 2, one.y + 2))
	var across := (most - least) / 2.0
	var tile := minf(room.size.x / (across.x + 0.3), room.size.y / (across.y * RATIO + 0.3))
	tile = minf(tile, 116.0)
	var size := Vector2(across.x * tile, across.y * tile * RATIO)
	var corner := room.get_center() - size / 2.0 + Vector2(0.1, 0.1) * tile
	return Rect2(corner - least / 2.0 * Vector2(tile, tile * RATIO), Vector2(tile, tile * RATIO))


func _face(tile: int) -> Rect2:
	var one := rules.at[tile]
	var size := _seen.size
	return Rect2(_seen.position + Vector2(one.x, one.y) / 2.0 * size - Vector2(RISE, RISE) * one.z * size.x, size)


func tile_at(point: Vector2) -> int:
	for i in range(_order.size() - 1, -1, -1):
		var tile := _order[i]
		if rules.gone[tile] == 0 and _face(tile).has_point(point):
			return tile
	return -1


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_keys = false
			tap(tile_at(event.position))
	elif event is InputEventKey and event.pressed and event.keycode in [KEY_Z, KEY_BACKSPACE]:
		undo()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_H:
		show_pair()
	elif event.is_action_pressed("ui_accept"):
		if _keys:
			tap(_cursor)
		_keys = true
		_dirty = true
	else:
		for way in [["ui_left", Vector2.LEFT], ["ui_right", Vector2.RIGHT], ["ui_up", Vector2.UP], ["ui_down", Vector2.DOWN]]:
			if event.is_action_pressed(way[0], true):
				_arrow(way[1])


## To the nearest tile that way which can be taken.
func _arrow(way: Vector2) -> void:
	_dirty = true
	if not _keys:
		_keys = true
		return
	var here := _face(_cursor).get_center()
	var near := INF
	var best := _cursor
	for tile in rules.open():
		var by := _face(tile).get_center() - here
		var ahead := by.dot(way)
		var far := ahead + absf(by.dot(way.orthogonal())) * 2.0
		if ahead > 4.0 and far < near:
			near = far
			best = tile
	_cursor = best


func _draw() -> void:
	var size := _seen.size
	var thick := Vector2(RISE, RISE) * size.x
	for tile in _order:
		if rules.gone[tile] == 1:
			continue
		var rect := _face(tile)
		if tile == _shaken and _shake > 0.0:
			rect.position.x += sin(_shake * 60.0) * 5.0
		draw_texture_rect_region(_atlas, Rect2(rect.position + thick, rect.size), SIDE)
		if tile == picked:
			rect.position -= thick
			draw_texture_rect_region(_atlas, rect, NIGHT)
			_shape(_dark, rect, rules.kind[tile], Color.WHITE)
		else:
			var tone := 1.0 if rules.is_open(tile) else 0.52
			draw_texture_rect_region(_atlas, rect, FACE, Color(tone, tone, tone))
			_shape(_atlas, rect, rules.kind[tile], Color.WHITE)
	for pair in _leaving:
		var part: float = pair[1] / LEAVE
		var rect := _face(pair[0])
		rect = rect.grow_individual(-rect.size.x * part / 2.0, -rect.size.y * part / 2.0, -rect.size.x * part / 2.0, -rect.size.y * part / 2.0)
		draw_texture_rect_region(_atlas, rect, FACE)
		_shape(_atlas, rect, rules.kind[pair[0]], Color.WHITE)
	for tile in [hinted.x, hinted.y, _cursor if _keys else -1]:
		if tile >= 0 and rules.gone[tile] == 0:
			var rect := _face(tile)
			draw_rect(rect.grow(-2.0), Color.BLACK, false, 18.0)
			draw_rect(rect.grow(-1.0), Color.WHITE, false, 7.0)


func _shape(from: Texture2D, rect: Rect2, which: int, ink: Color) -> void:
	var side := rect.size.x * 0.76
	draw_texture_rect_region(from, Rect2(rect.get_center() - Vector2(side, side) / 2.0, Vector2(side, side)), Rect2(which % 8 * 128, which / 8 * 128, 128, 128), ink)
