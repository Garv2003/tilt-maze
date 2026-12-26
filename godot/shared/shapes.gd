extends RefCounted
## Discs, rings and rounded tiles drawn from small pictures made once. Many of
## them go to the graphics chip together, which is far cheaper than drawing
## smooth circles and style boxes one by one. Use these when a game draws more
## than about ten a frame. Call prepare() from _ready() first.

const SIZE := 128
const HALF := SIZE / 2.0
const MARGIN := 2.0  # clear pixels round the shape, so its edge stays smooth

static var _made := {}


static func prepare(canvas: CanvasItem) -> void:
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


static func disc(canvas: CanvasItem, at: Vector2, radius: float, color: Color) -> void:
	_draw(canvas, _picture(1.0, 1.0), at, radius, color)


## A ring with the given outer radius. `thick` is the share of it that is
## filled, in steps of a twentieth: 1.0 is a disc.
static func ring(canvas: CanvasItem, at: Vector2, radius: float, thick: float, color: Color) -> void:
	_draw(canvas, _picture(1.0, maxf(0.05, snappedf(thick, 0.05))), at, radius, color)


## A rounded square around `at`. `corner` is the corner radius as a share of the
## side, 0.5 at most.
static func tile(canvas: CanvasItem, at: Vector2, side: float, corner: float, color: Color) -> void:
	_draw(canvas, _picture(snappedf(corner * 2.0, 0.04), 1.0), at, side / 2.0, color)


## A block of any length with rounded corners. The colour must not be see-through,
## because its parts overlap.
static func bar(canvas: CanvasItem, rect: Rect2, radius: float, color: Color) -> void:
	var short := minf(rect.size.x, rect.size.y)
	if short <= 0.0:
		return
	var corner := minf(radius / short, 0.5)
	var half := Vector2(short, short) / 2.0
	tile(canvas, rect.position + half, short, corner, color)
	if not is_equal_approx(rect.size.x, rect.size.y):
		tile(canvas, rect.end - half, short, corner, color)
		# The middle is the same picture pulled long, so its edges are as soft.
		var flat := rect.size.x > rect.size.y
		var reach := half.x * HALF / (HALF - MARGIN)
		var over := Vector2(-half.x, reach - half.x) if flat else Vector2(reach - half.x, -half.x)
		var strip := Rect2(HALF - 1.0, 0, 2, SIZE) if flat else Rect2(0, HALF - 1.0, SIZE, 2)
		canvas.draw_texture_rect_region(_picture(snappedf(corner * 2.0, 0.04), 1.0),
			rect.grow_individual(over.x, over.y, over.x, over.y), strip, color)


static func _draw(canvas: CanvasItem, picture: Texture2D, at: Vector2, radius: float, color: Color) -> void:
	var reach := radius * HALF / (HALF - MARGIN)
	canvas.draw_texture_rect(picture, Rect2(at.x - reach, at.y - reach, reach * 2.0, reach * 2.0), false, color)


static func _picture(corner: float, thick: float) -> Texture2D:
	var key := Vector2(corner, thick)
	if _made.has(key):
		return _made[key]
	var far := HALF - MARGIN
	var bend := far * corner
	var image := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var off := (Vector2(x + 0.5, y + 0.5) - Vector2(HALF, HALF)).abs() - Vector2(far - bend, far - bend)
			# Distance to the edge, negative inside.
			var edge := off.max(Vector2.ZERO).length() + minf(maxf(off.x, off.y), 0.0) - bend
			var alpha := clampf(0.5 - edge, 0.0, 1.0)
			if thick < 1.0:
				alpha = minf(alpha, clampf(edge + far * thick + 0.5, 0.0, 1.0))
			image.set_pixel(x, y, Color(1, 1, 1, alpha))
	image.generate_mipmaps()
	_made[key] = ImageTexture.create_from_image(image)
	return _made[key]
