extends "res://shared/bare_table.gd"
## The card table with dominoes for cards. A tile is a number from 0 to 27 and
## lies at an angle: 0 has its first half on the left, PI / 2 on top.

const Dice := preload("res://shared/dice.gd")

## Every pair from blank-blank to six-six, the smaller half first.
static var _pairs: Array = []

var angles := {}


static func halves(tile: int) -> Array:
	if _pairs.is_empty():
		for a in 7:
			for b in range(a, 7):
				_pairs.append([a, b])
	return _pairs[tile]


static func dots(tile: int) -> int:
	return halves(tile)[0] + halves(tile)[1]


static func name_of(tile: int) -> String:
	return "%d-%d" % halves(tile)


## `side` is the short side; the tile is twice as long.
func put(tile: int, at: Vector2, side: float, angle: float, up: bool, wait := 0.0) -> void:
	angles[tile] = angle
	lay(tile, Rect2(at - Vector2(side, side) / 2.0, Vector2(side, side)), up, wait)


func rect_of(what: Variant) -> Rect2:
	if what is String or not cards.has(what):
		return super(what)
	var side: float = cards[what].to_wide
	var size := Vector2(side * 2.0, side) if absf(cos(angles[what])) > 0.5 else Vector2(side, side * 2.0)
	return Rect2(cards[what].to - size / 2.0, size)


func _card(canvas: CanvasItem, tile: int, at: Vector2) -> void:
	var one: Dictionary = cards[tile]
	var mark: String = marks.get(tile, "")
	if mark == "up":
		at.y -= 16.0
	draw_tile(canvas, tile, at, one.wide, angles[tile], one.up, 0.45 if mark == "dim" else 1.0)
	if mark == "up" or mark == "pick":
		var rect := rect_of(tile)
		Cards.outline(canvas, Rect2(at - rect.size / 2.0, rect.size), Ui.ACCENT)


static func draw_tile(canvas: CanvasItem, tile: int, at: Vector2, side: float, angle: float, up := true, tone := 1.0) -> void:
	var half := side / 2.0 - maxf(1.0, side * 0.03)
	var paper := Color(tone, tone, tone) if up else Color(0.3, 0.3, 0.3)
	canvas.draw_set_transform(at, angle)
	for way in [-1.0, 1.0]:
		canvas.draw_texture_rect_region(Dice.sheet(), Rect2(way * side / 2.0 - half, -half, half * 2.0, half * 2.0), Rect2(897, 1, 126, 126), paper)
	canvas.draw_texture_rect_region(Dice.sheet(), Rect2(-side / 2.0, -half * 0.984, side, half * 1.968), Rect2(1056, 32, 64, 64), paper)
	var line := maxf(2.0, side * 0.05)
	canvas.draw_texture_rect_region(Dice.sheet(), Rect2(-line / 2.0, -half * 0.8, line, half * 1.6), Rect2(1056, 32, 64, 64), Color.BLACK if up else Color(0.6, 0.6, 0.6))
	if up:
		for i in 2:
			canvas.draw_texture_rect_region(Dice.sheet(), Rect2((i - 1) * side + side / 2.0 - half, -half, half * 2.0, half * 2.0), Rect2(halves(tile)[i] * 128 + 1, 1, 126, 126), Color.BLACK)
	canvas.draw_set_transform(Vector2.ZERO)
