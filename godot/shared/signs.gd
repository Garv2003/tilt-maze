extends RefCounted
## Six signs that differ in outline, so they are told apart without colour:
## disc, triangle, cross, frame, heart and two bars. Each is a small picture
## made once, cheap to draw by the hundred. Used by picture_belt, bus_queue and
## right_door.

const COUNT := 6
const SIZE := 64
## Tile and ink of each sign, so a picture made of them also reads as light and dark.
const PAPER := [Color(1, 1, 1), Color(0.26, 0.26, 0.26), Color(0.66, 0.66, 0.66), Color(0.15, 0.15, 0.15), Color(0.86, 0.86, 0.86), Color(0.42, 0.42, 0.42)]
const INK := [Color.BLACK, Color.WHITE, Color.BLACK, Color.WHITE, Color.BLACK, Color.WHITE]

static var _made: Array = [null, null, null, null, null, null]


## `radius` is half the side of the box the sign fills.
static func draw(canvas: CanvasItem, sign: int, at: Vector2, radius: float, color: Color) -> void:
	if _made[sign] == null:
		_made[sign] = _make(sign)
	canvas.draw_texture_rect(_made[sign], Rect2(at - Vector2(radius, radius), Vector2(radius, radius) * 2.0), false, color)


static func _make(sign: int) -> Texture2D:
	var image := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE / 2:
			var edge := _edge(sign, Vector2(x + 0.5, y + 0.5) / (SIZE / 2.0) - Vector2.ONE)
			var ink := Color(1, 1, 1, clampf(0.5 - edge * SIZE / 2.0, 0.0, 1.0))
			image.set_pixel(x, y, ink)
			image.set_pixel(SIZE - 1 - x, y, ink)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## Distance to the outline, negative inside, in a box from -1 to 1. Every sign
## is the same left and right.
static func _edge(sign: int, at: Vector2) -> float:
	at.x = absf(at.x)
	match sign:
		0:
			return at.length() - 0.86
		1:
			return maxf(at.y - 0.76, (at - Vector2(0, -0.92)).dot(Vector2(0.876, -0.482)))
		2:
			var turned := at.rotated(PI / 4.0).abs()
			return minf(_box(turned, Vector2(1.08, 0.27)), _box(turned, Vector2(0.27, 1.08)))
		3:
			return absf(maxf(at.x, absf(at.y)) - 0.66) - 0.19
		4:
			var spot := Vector2(at.x, 0.78 - at.y) / 1.52
			if spot.x + spot.y > 1.0:
				return ((spot - Vector2(0.25, 0.75)).length() - 0.3536) * 1.52
			var low := (spot - Vector2(0, 1)).length_squared()
			var half := maxf(spot.x + spot.y, 0.0) * 0.5
			return sqrt(minf(low, (spot - Vector2(half, half)).length_squared())) * signf(spot.x - spot.y) * 1.52
	return _box(Vector2(at.x, absf(at.y) - 0.48), Vector2(0.88, 0.27))


static func _box(at: Vector2, half: Vector2) -> float:
	var off := at.abs() - half
	return maxf(off.x, off.y)
