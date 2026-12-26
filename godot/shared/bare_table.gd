extends "res://shared/card_table.gd"
## The card table for games without cards: its buttons, its cursor for keys and
## its cover screen. A button whose key begins with "." is only a place to tap;
## the game draws what is there.

const GUARD := 0.3

var quiet: Array[String] = []  # buttons that are only outlined, like Undo

var _calm := 0.0


func _button(key: String) -> void:
	if key.begins_with("."):
		return
	if not key in quiet or not key in open:
		super(key)
		return
	var rect := rect_of(key)
	_box.bg_color = Color.BLACK
	_box.border_color = Color.WHITE
	_box.set_border_width_all(4)
	_box.set_corner_radius_all(18)
	draw_style_box(_box, rect)
	Cards.text_at(self, rect.get_center(), buttons[key][0], 34, Color.WHITE)


## Presses in the next moment are ignored: they were meant for what was there before.
func rest(seconds := GUARD) -> void:
	_calm = seconds


func advance(delta: float) -> bool:
	_calm = maxf(0.0, _calm - delta)
	return super(delta)


func pick(what: Variant) -> void:
	if _calm <= 0.0:
		super(what)


## Space works at once: the first press shows what the keys point at.
func _unhandled_input(event: InputEvent) -> void:
	if visible and not cover.covering and not open.is_empty() and event.is_action_pressed("ui_accept") and not focus in open:
		focus = open[0]
		_changed()
		return
	super(event)
