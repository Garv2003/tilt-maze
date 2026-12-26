extends RefCounted
## Dice and domino halves for flat games. A die that rolls is a true cube seen
## from above, so it tumbles properly and always ends on the number that was
## drawn. Everything comes from one picture, so many dice cost one draw call.
## The canvas needs Cards.prepare() or Shapes.prepare() first.

const CELL := 128.0
const PIPS := [
	[],
	[Vector2.ZERO],
	[Vector2(-1, -1), Vector2(1, 1)],
	[Vector2(-1, -1), Vector2.ZERO, Vector2(1, 1)],
	[Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)],
	[Vector2(-1, -1), Vector2(1, -1), Vector2.ZERO, Vector2(-1, 1), Vector2(1, 1)],
	[Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 0), Vector2(1, 0), Vector2(-1, 1), Vector2(1, 1)],
]
## Which way the face of 1 to 6 looks on an unturned die. Opposites add up to 7.
const LOOKS := [Vector3.UP, Vector3.BACK, Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.DOWN]

static var _sheet: ImageTexture


## Seven faces from blank to six, a round tile, and plain white.
static func sheet() -> Texture2D:
	if _sheet == null:
		var svg := "<svg xmlns='http://www.w3.org/2000/svg' width='1152' height='128'>"
		for value in 7:
			for pip: Vector2 in PIPS[value]:
				var at := pip * 33.0 + Vector2(value * CELL + 64.0, 64.0)
				svg += "<circle cx='%f' cy='%f' r='%f' fill='#fff'/>" % [at.x, at.y, 17.0 if value == 1 else 13.0]
		svg += "<rect x='898' y='2' width='124' height='124' rx='24' fill='#fff'/><rect x='1024' y='0' width='128' height='128' fill='#fff'/></svg>"
		var image := Image.new()
		image.load_svg_from_string(svg)
		image.fix_alpha_edges()
		image.generate_mipmaps()
		_sheet = ImageTexture.create_from_image(image)
	return _sheet


static func _part(canvas: CanvasItem, which: int, half: float, color: Color) -> void:
	canvas.draw_texture_rect_region(sheet(), Rect2(-half, -half, half * 2.0, half * 2.0), Rect2(which * CELL + 1.0, 1.0, CELL - 2.0, CELL - 2.0), color)


## A die lying still. The transform of the canvas is reset afterwards.
static func face(canvas: CanvasItem, at: Vector2, side: float, value: int, paper := Color.WHITE, ink := Color.BLACK, angle := 0.0) -> void:
	canvas.draw_set_transform(at, angle)
	_part(canvas, 7, side / 2.0, paper)
	_part(canvas, value, side / 2.0, ink)
	canvas.draw_set_transform(Vector2.ZERO)


## Only the dots, for a domino half.
static func dots(canvas: CanvasItem, at: Vector2, side: float, value: int, ink := Color.BLACK, angle := 0.0) -> void:
	canvas.draw_set_transform(at, angle)
	_part(canvas, value, side / 2.0, ink)
	canvas.draw_set_transform(Vector2.ZERO)


## Turns the die so that this number is on top.
static func face_up(value: int) -> Basis:
	return [
		Basis.IDENTITY, Basis(Vector3.RIGHT, -PI / 2.0), Basis(Vector3.BACK, PI / 2.0),
		Basis(Vector3.BACK, -PI / 2.0), Basis(Vector3.RIGHT, PI / 2.0), Basis(Vector3.RIGHT, PI),
	][value - 1]


## A cube in any position, from above.
static func cube(canvas: CanvasItem, at: Vector2, side: float, turn: Basis, tone := 1.0) -> void:
	for layer in 2:
		# Square faces a little smaller and darker underneath make the cut edges.
		var half := side / 2.0 * (0.95 if layer == 0 else 1.0)
		for value in range(1, 7):
			var up: Vector3 = LOOKS[value - 1]
			var out := turn * up
			if out.y < 0.02:
				continue
			var a := turn * Vector3(up.y, up.z, up.x)
			var b := turn * up.cross(Vector3(up.y, up.z, up.x))
			canvas.draw_set_transform_matrix(Transform2D(Vector2(a.x, a.z), Vector2(b.x, b.z), at + Vector2(out.x, out.z) * half))
			var light := lerpf(0.42, 1.0, out.y) * tone * (0.7 if layer == 0 else 1.0)
			_part(canvas, 8 if layer == 0 else 7, half, Color(light, light, light))
			if layer == 1:
				_part(canvas, value, half, Color.BLACK)
	canvas.draw_set_transform(Vector2.ZERO)


## A thrown die on its way; `part` goes from 0 to 1. Each `number` turns its own way.
static func thrown(canvas: CanvasItem, from: Vector2, to: Vector2, side: float, value: int, part: float, number := 0) -> void:
	if part >= 1.0:
		face(canvas, to, side, value)
		return
	var left := 1.0 - part
	var axis := Vector3(1.0 - 0.6 * (number % 2), 0.25, 0.5 - 0.9 * (number % 3)).normalized()
	var turn := Basis(axis, left * left * TAU * 1.5) * Basis(Vector3.UP, left * 1.3) * face_up(value)
	var high := absf(cos(part * PI * 1.5)) * left
	cube(canvas, from.lerp(to, 1.0 - left * left) - Vector2(0, high * side * 0.5), side * (1.0 + high * 0.35), turn)
