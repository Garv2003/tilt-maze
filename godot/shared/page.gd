extends RefCounted
## Drawing shared by the six "Secrets" party games: words that always fit, the
## marks of players with their numbers, and a table of points.

const Marks := preload("res://shared/marks.gd")
const Ui := preload("res://shared/ui.gd")

const ROW := 118.0  # one row of buttons
const LINE := 74.0  # one line of text above them


## The part of the screen that stays free whatever is offered below, so a
## picture does not jump when buttons come and go.
static func stage(hud: CanvasLayer, rows: int, line := true) -> Rect2:
	var all: Rect2 = hud.area()
	return all.grow_individual(0, 0, 0, -rows * ROW - (LINE if line else 0.0))


## One line of text around `at`, made smaller until it fits.
static func words(canvas: CanvasItem, at: Vector2, text: String, size: int, color := Color.WHITE, wide := 640.0) -> void:
	var font := ThemeDB.fallback_font
	var long := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if long > wide:
		size = int(size * wide / long)
		long = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	canvas.draw_string(font, at + Vector2(-long / 2.0, (font.get_ascent(size) - font.get_descent(size)) / 2.0),
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


## A sentence broken into lines of at most `letters`, never inside a word.
static func folded(text: String, letters: int) -> PackedStringArray:
	var lines := PackedStringArray([""])
	for word in text.split(" "):
		if lines[-1] != "" and lines[-1].length() + 1 + word.length() > letters:
			lines.append("")
		lines[-1] += ("" if lines[-1] == "" else " ") + word
	return lines


static func paragraph(canvas: CanvasItem, at: Vector2, text: String, size: int, letters: int, color := Color.WHITE) -> void:
	var lines := folded(text, letters)
	for i in lines.size():
		words(canvas, at + Vector2(0, (i - (lines.size() - 1) / 2.0) * size * 1.3), lines[i], size, color)


## A player's mark with the number to its right, together around `at`.
static func player(canvas: CanvasItem, who: int, at: Vector2, r: float, ink := Color.WHITE) -> void:
	Marks.draw(canvas, who, at - Vector2(r * 0.8, 0), r, ink)
	words(canvas, at + Vector2(r * 1.25, 0), str(who + 1), int(r * 1.5), ink)


## Every player with a number below, at most five across. `gains` are shown
## beside it as "+3".
static func scores(canvas: CanvasItem, room: Rect2, points: Array[int], gains := {}, title := "Points") -> void:
	words(canvas, Vector2(room.get_center().x, room.position.y + 20), title, 30, Color(1, 1, 1, 0.75))
	var across := mini(points.size(), 5)
	var rows := ceili(float(points.size()) / across)
	var cell := Vector2(room.size.x / across, minf((room.size.y - 44.0) / rows, 130.0))
	for who in points.size():
		var at := room.position + Vector2(0, 44) + cell * (Vector2(who % across, who / across) + Vector2(0.5, 0.0))
		player(canvas, who, at + Vector2(0, 30), 19.0)
		var gain: int = gains.get(who, 0)
		words(canvas, at + Vector2(0, 80), str(points[who]) + (" (+%d)" % gain if gain > 0 else ""), 34,
			Ui.ACCENT if gain > 0 else Color.WHITE, cell.x - 8.0)
