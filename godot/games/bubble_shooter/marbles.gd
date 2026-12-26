extends RefCounted
## Six kinds of bubble in one picture, so a whole board goes to the graphics
## chip in one piece. Each kind has its own mark as well as its own shade.

const COUNT := 6
const SIDE := 96
const REACH := 46.0  # radius in the picture

static var _sheet: ImageTexture


static func draw(canvas: CanvasItem, kind: int, at: Vector2, radius: float, tint := Color.WHITE) -> void:
	var half := radius * SIDE / 2.0 / REACH
	canvas.draw_texture_rect_region(sheet(), Rect2(at.x - half, at.y - half, half * 2.0, half * 2.0),
		Rect2(kind * SIDE, 0, SIDE, SIDE), tint)


static func sheet() -> ImageTexture:
	if _sheet == null:
		var image := Image.create_empty(SIDE * COUNT, SIDE, false, Image.FORMAT_RGBA8)
		for kind in COUNT:
			for y in SIDE:
				for x in SIDE:
					var at := Vector2(x + 0.5 - SIDE / 2.0, y + 0.5 - SIDE / 2.0)
					var far := at.length()
					if far < REACH + 1.0:
						image.set_pixel(kind * SIDE + x, y, _shade(kind, at, far))
		image.generate_mipmaps()
		_sheet = ImageTexture.create_from_image(image)
	return _sheet


static func _shade(kind: int, at: Vector2, far: float) -> Color:
	var light := 1.0
	match kind:
		0:  # plain white
			light = 1.0
		1:  # hollow, with a dot
			light = maxf(_in(far - 11.0), 1.0 - _in(far - 35.0))
		2:  # grey with a black cross
			light = lerpf(0.55, 0.0, _in(minf(maxf(absf(at.x) - 7.0, absf(at.y) - 27.0), maxf(absf(at.y) - 7.0, absf(at.x) - 27.0))))
		3:  # white with a black square
			light = 1.0 - _in(maxf(absf(at.x), absf(at.y)) - 17.0)
		4:  # dark with a white triangle
			var edge := maxf(at.y - 14.0, maxf(at.dot(Vector2(0.866, -0.5)), at.dot(Vector2(-0.866, -0.5))) - 14.0)
			light = maxf(maxf(0.24, _in(edge)), 1.0 - _in(far - 40.0))
		5:  # white with two black bars
			light = 1.0 - _in(maxf(absf(absf(at.y) - 13.0) - 6.0, absf(at.x) - 28.0))
	return Color(light, light, light, _in(far - REACH))


## 1 inside an edge, 0 outside, soft across one pixel.
static func _in(edge: float) -> float:
	return clampf(0.5 - edge, 0.0, 1.0)
