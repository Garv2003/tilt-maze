extends RefCounted
## Playing cards drawn in code, shared by the card games.
##
## A card is a number from 0 to 51: suit * 13 + rank, rank 0 is the ace. Suits
## 1 and 3 are the "red" ones. They are outlined where the others are filled, so
## no colour is needed to tell them apart.

const RANKS := ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
const TALL := 1.42  # height of a card for a width of 1
const PIP := 128.0
const BACK := Color(0.2, 0.2, 0.2)

## Spade, heart, club, diamond, drawn white in a 100 by 100 box. Drawn as SVG
## text so that they are smooth at every size and share one texture.
const SHAPES := [
	"<path fill='#fff' d='M50 5C78 34 93 46 93 63C93 77 83 84 73 84C64 84 57 80 53 72C54 83 58 90 67 97L33 97C42 90 46 83 47 72C43 80 36 84 27 84C17 84 7 77 7 63C7 46 22 34 50 5Z'/>",
	"<path fill='none' stroke='#fff' stroke-width='11' stroke-linejoin='round' d='M50 90C22 66 10 50 10 33C10 19 20 11 31 11C40 11 47 16 50 26C53 16 60 11 69 11C80 11 90 19 90 33C90 50 78 66 50 90Z'/>",
	"<path fill='#fff' d='M50 40L62 60L53 66C54 81 58 90 67 97L33 97C42 90 46 81 47 66L38 60Z'/><circle fill='#fff' cx='50' cy='26' r='22'/><circle fill='#fff' cx='26' cy='61' r='22'/><circle fill='#fff' cx='74' cy='61' r='22'/>",
	"<path fill='none' stroke='#fff' stroke-width='11' stroke-linejoin='round' d='M50 9L85 50L50 91L15 50Z'/>",
]

## Card, back and empty place as pictures, 200 wide.
const BLANK := "<rect x='3' y='3' width='194' height='278' rx='20' fill='#fff' stroke='#000' stroke-width='6'/>"
const BEHIND := "<rect x='3' y='3' width='194' height='278' rx='20' fill='#333' stroke='#9e9e9e' stroke-width='6'/><rect x='30' y='30' width='140' height='224' rx='14' fill='none' stroke='#6b6b6b' stroke-width='5'/>"
const PLACE := "<rect x='4' y='4' width='192' height='276' rx='20' fill='#000' stroke='#fff' stroke-width='7'/>"

static var _blank: Texture2D
static var _behind: Texture2D
static var _empty: Texture2D
static var _pips: ImageTexture
static var _box: StyleBoxFlat


static func suit(card: int) -> int:
	return card / 13


static func rank(card: int) -> int:
	return card % 13


static func is_red(card: int) -> bool:
	return (card / 13) % 2 == 1


## A shuffled deck of 52: every order is equally likely.
static func deck(rng: RandomNumberGenerator) -> Array[int]:
	var cards: Array[int] = []
	for card in 52:
		cards.append(card)
	for i in range(51, 0, -1):
		var j := rng.randi_range(0, i)
		var kept := cards[i]
		cards[i] = cards[j]
		cards[j] = kept
	return cards


## Call once from _ready(), so small suits stay smooth.
static func prepare(canvas: CanvasItem) -> void:
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if _pips != null:
		return
	var svg := "<svg xmlns='http://www.w3.org/2000/svg' width='512' height='128' viewBox='0 0 400 100'>"
	for i in 4:
		svg += "<g transform='translate(%d 0) translate(4 4) scale(0.92)'>%s</g>" % [i * 100, SHAPES[i]]
	_pips = _picture(svg)
	var card := "<svg xmlns='http://www.w3.org/2000/svg' width='200' height='284'>"
	_blank = _picture(card + BLANK)
	_behind = _picture(card + BEHIND)
	_empty = _picture(card + PLACE)


static func _picture(svg: String) -> ImageTexture:
	var image := Image.new()
	image.load_svg_from_string(svg + "</svg>")
	image.fix_alpha_edges()
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## A suit alone, `side` pixels wide and centred on `at`.
static func pip(canvas: CanvasItem, at: Vector2, side: float, which: int, color: Color) -> void:
	canvas.draw_texture_rect_region(_pips, Rect2(at - Vector2(side, side) / 2.0, Vector2(side, side)), Rect2(which * PIP, 0, PIP, PIP), color)


## A card face up. The top strip alone says what it is, so cards can overlap.
static func face(canvas: CanvasItem, rect: Rect2, card: int, tone := 1.0) -> void:
	var wide := rect.size.x
	canvas.draw_texture_rect(_blank, rect, false, Color(tone, tone, tone))
	var ink := Color.BLACK
	var size := int(wide * 0.52)
	var text: String = RANKS[rank(card)]
	var strip := wide * 0.31
	text_at(canvas, rect.position + Vector2(wide * (0.35 if text.length() > 1 else 0.28), strip), text, size, ink, 0.86 if text.length() > 1 else 1.0)
	pip(canvas, rect.position + Vector2(wide * 0.78, strip), wide * 0.33, suit(card), ink)
	if rect.size.y > wide * 1.2:
		pip(canvas, rect.position + Vector2(wide * 0.5, rect.size.y - wide * 0.41), wide * 0.6, suit(card), ink)


static func back(canvas: CanvasItem, rect: Rect2) -> void:
	canvas.draw_texture_rect(_behind, rect, false)


## An empty place for a card.
static func slot(canvas: CanvasItem, rect: Rect2, tone := 0.34) -> void:
	canvas.draw_texture_rect(_empty, rect.grow(-2), false, Color(tone, tone, tone))


## A thick frame with a black gap, which shows on white cards and on black.
static func frame(canvas: CanvasItem, rect: Rect2, color: Color) -> void:
	_style()
	_box.draw_center = false
	for part in [[17.0, Color.BLACK, 17], [14.0, color, 9]]:
		_box.border_color = part[1]
		_box.set_border_width_all(part[2])
		_box.set_corner_radius_all(int(rect.size.x * 0.1 + part[0]))
		canvas.draw_style_box(_box, rect.grow(part[0]))
	_box.draw_center = true


## A line around a card that covers none of its neighbours.
static func outline(canvas: CanvasItem, rect: Rect2, color: Color) -> void:
	_style()
	_box.draw_center = false
	for part in [[6.0, Color.BLACK, 16], [2.0, color, 8]]:
		_box.border_color = part[1]
		_box.set_border_width_all(part[2])
		_box.set_corner_radius_all(int(rect.size.x * 0.11 + part[0]))
		canvas.draw_style_box(_box, rect.grow(part[0]))
	_box.draw_center = true


static func plate(canvas: CanvasItem, rect: Rect2, fill: Color, edge: Color, width: int) -> void:
	_style()
	_box.bg_color = fill
	_box.border_color = edge
	_box.set_border_width_all(width)
	_box.set_corner_radius_all(int(minf(rect.size.x, rect.size.y) * 0.11))
	canvas.draw_style_box(_box, rect)


static func _style() -> void:
	if _box == null:
		_box = StyleBoxFlat.new()


## Text centred on a point; `squeeze` makes it narrower.
static func text_at(canvas: CanvasItem, at: Vector2, text: String, size: int, color: Color, squeeze := 1.0) -> void:
	var font := ThemeDB.fallback_font
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if squeeze != 1.0:
		canvas.draw_set_transform(at, 0.0, Vector2(squeeze, 1.0))
		at = Vector2.ZERO
	canvas.draw_string(font, at + Vector2(-wide / 2.0, size * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
	if squeeze != 1.0:
		canvas.draw_set_transform(Vector2.ZERO)
