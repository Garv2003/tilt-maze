extends SceneTree
## Draws every app icon from assets/mark.svg. Run after changing the drawing:
##   godot --headless --path godot -s tests/make_icons.gd

const HEAD := "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 1024 1024\" width=\"1024\" height=\"1024\">"


func _init() -> void:
	var mark := FileAccess.get_file_as_string("res://assets/mark.svg")
	mark = mark.substr(mark.find(">") + 1).replace("</svg>", "")
	DirAccess.make_dir_recursive_absolute("res://assets/icons")
	var corners := "<rect width=\"1024\" height=\"1024\" rx=\"230\"/>"
	var full := "<rect width=\"1024\" height=\"1024\"/>"
	_save("res://assets/icon.png", corners + _sized(mark, 0.92), 1024)
	_save("res://assets/icons/ios.png", full + _sized(mark, 0.92), 1024, true)
	_save("res://assets/icons/android.png", corners + _sized(mark, 0.92), 192)
	# Android cuts these to a circle or another shape, so the drawing stays small.
	_save("res://assets/icons/android_front.png", _sized(mark, 0.62), 432)
	_save("res://assets/icons/android_back.png", full, 432)
	# One colour, for themed icons: the face is cut out of the trays.
	var plain := RegEx.create_from_string("<(circle|path)[^>]*/>").sub(mark, "", true)
	plain = RegEx.create_from_string("fill=\"#[0-9a-f]+\"").sub(plain, "fill=\"#fff\"", true)
	var face := RegEx.create_from_string("<(circle|path)[^>]*#000[^>]*/>")
	var holes := ""
	for found in face.search_all(mark):
		holes += found.get_string()
	var themed := _draw(_sized(plain, 0.62), 432)
	var cut := _draw(_sized(holes, 0.62), 432)
	for y in 432:
		for x in 432:
			var hole := cut.get_pixel(x, y).a
			if hole > 0.0:
				var alpha := themed.get_pixel(x, y).a * (1.0 - hole)
				themed.set_pixel(x, y, Color(1, 1, 1, alpha))
	themed.save_png("res://assets/icons/android_plain.png")
	_save("res://assets/mark.png", mark, 384)
	print("ICONS OK")
	quit()


## The drawing about its own middle, at a share of its size.
func _sized(shapes: String, part: float) -> String:
	return "<g transform=\"translate(512 512) scale(%f) translate(-512 -512)\">%s</g>" % [part, shapes]


func _draw(shapes: String, size: int) -> Image:
	var image := Image.new()
	image.load_svg_from_string(HEAD + shapes + "</svg>", size / 1024.0)
	return image


func _save(path: String, shapes: String, size: int, solid := false) -> void:
	var image := _draw(shapes, size)
	if solid:
		image.convert(Image.FORMAT_RGB8)
	image.save_png(path)
