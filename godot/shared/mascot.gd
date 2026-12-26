extends Control
## The smiling box from the icon, drawn so that it can move: it opens its lid,
## blinks, sleeps while a game is paused and beams at a new best.

const Ui := preload("res://shared/ui.gd")
const Settings := preload("res://shared/settings.gd")

enum Mood { HAPPY, ASLEEP, BEAMING }

const FULL := 1024.0  # the icon is drawn on a square of this side

var mood := Mood.HAPPY:
	set(value):
		mood = value
		queue_redraw()
var lid := 0.0:  # 0 is shut, 1 is thrown open
	set(value):
		lid = value
		queue_redraw()
var shut := 0.0:  # how far the eyes are closed
	set(value):
		shut = value
		queue_redraw()

var _box := StyleBoxFlat.new()


func _init(side := 104.0) -> void:
	custom_minimum_size = Vector2(side, side)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func blink() -> void:
	if mood != Mood.HAPPY or not Settings.effects or not is_inside_tree():
		return
	var move := create_tween()
	move.tween_property(self, "shut", 1.0, 0.07)
	move.tween_property(self, "shut", 0.0, 0.1)


## The lid flies up and settles again.
func hop(high := 1.0) -> Tween:
	var move := create_tween().set_trans(Tween.TRANS_CUBIC)
	move.tween_property(self, "lid", high, 0.16).set_ease(Tween.EASE_OUT)
	move.tween_property(self, "lid", 0.0, 0.2).set_ease(Tween.EASE_IN)
	return move


func _draw() -> void:
	var by := minf(size.x, size.y) / FULL
	var from := (size - Vector2(FULL, FULL) * by) / 2.0
	draw_set_transform(from + Vector2(512, 210 - lid * 120.0) * by, deg_to_rad(-9.0 - lid * 14.0), Vector2(by, by))
	_slab(Rect2(-332, -60, 664, 112), 44, Color("f2eee4"))
	draw_set_transform(from, 0.0, Vector2(by, by))
	_slab(Rect2(192, 318, 640, 272), 52, Color("ff8552"))
	_slab(Rect2(192, 612, 640, 168), 52, Color("ffc83d"))
	_slab(Rect2(192, 802, 640, 104), 44, Color("5cc8ff"))
	for x in [380.0, 644.0]:
		if mood == Mood.ASLEEP:
			draw_arc(Vector2(x, 440), 56, PI * 0.1, PI * 0.9, 16, Color.BLACK, 26, true)
		elif mood == Mood.BEAMING:
			draw_arc(Vector2(x, 486), 58, PI * 1.08, PI * 1.92, 16, Color.BLACK, 32, true)
		else:
			var open := maxf(0.1, 1.0 - shut)
			draw_set_transform(from + Vector2(x, 456) * by, 0.0, Vector2(by, by * open))
			draw_circle(Vector2.ZERO, 62, Color.BLACK, true, -1.0, true)
			if shut < 0.5:
				draw_circle(Vector2(23, -23), 20, Color.WHITE, true, -1.0, true)
			draw_set_transform(from, 0.0, Vector2(by, by))
	var mouth := PackedVector2Array()
	var wide := {Mood.HAPPY: 86.0, Mood.ASLEEP: 34.0, Mood.BEAMING: 122.0}[mood] as float
	var tall := {Mood.HAPPY: 78.0, Mood.ASLEEP: 34.0, Mood.BEAMING: 100.0}[mood] as float
	for i in 17:
		mouth.append(Vector2(512, 656) + Vector2(cos(PI * i / 16.0) * wide, sin(PI * i / 16.0) * tall))
	draw_colored_polygon(mouth, Color.BLACK)
	draw_set_transform(Vector2.ZERO)


func _slab(rect: Rect2, radius: int, color: Color) -> void:
	_box.bg_color = color
	_box.set_corner_radius_all(radius)
	draw_style_box(_box, rect)
