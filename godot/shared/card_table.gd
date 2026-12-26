extends Node2D
## A card table: cards that slide to their places, big buttons, a cursor for
## keys, and hidden hands with the cover screen between two people.
##
## In the game: table.setup(self, hud) in _ready(), connect `picked`, `seen` and
## `laid`. On `laid` put every card where it belongs with lay(); show a hand only
## if its owner is `view`. Then
##   table.pass_to(1, "Player 1 took a 7")  hands the device over, then `seen`
##   table.allow([12, 30, "take"])         what can be tapped now
##   table.buttons = {"take": ["Take", rect]}
## Call table.advance(delta) in advance() and stop there while it returns true.
##
## Secrets: `view` is -1 from the moment a hand-over begins until the next person
## has held the button, and nothing at all is drawn in between.

signal picked(what: Variant)
signal seen(side: int)
signal laid

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Pass := preload("res://shared/pass.gd")
const Cards := preload("res://shared/cards.gd")

const QUICK := 13.0  # how fast cards slide
const NEAR := 0.6

var view := 0  # whose hand may be seen; -1 nobody's
var alone := true  # one person: nothing is ever covered
var cards := {}  # card -> {at, wide, to, to_wide, up, wait, turned}
var order: Array[int] = []  # drawn in this order
var marks := {}  # card -> "up", "pick", "dim", "tidy" (a tick)
var open: Array = []
var buttons := {}  # key -> [text, rect]
var origin := Vector2.ZERO  # where new cards come from
var focus: Variant = null  # what the keys point at
var cover: Pass
var keys := true  # off when the game has cursors of its own

var _hud: Hud
var _to := -1
var _still := false  # every card is where it belongs
var _over := Node2D.new()  # cards for somebody at the other end of the table
var _box := StyleBoxFlat.new()


func setup(game: Node, hud: Hud, with_cover: Pass = null) -> void:
	_hud = hud
	Cards.prepare(self)
	Cards.prepare(_over)
	_over.rotation = PI
	_over.draw.connect(_draw_turned)
	add_child(_over)
	game.add_child(self)
	if with_cover != null:
		cover = with_cover
	else:
		cover = Pass.new()
		cover.setup(hud, "", 2)
		cover.start()
		cover.stop_clock()
	cover.opened.connect(_opened)
	get_viewport().size_changed.connect(func() -> void:
		laid.emit()
		settle(), CONNECT_DEFERRED)


func clear() -> void:
	cards.clear()
	order.clear()
	marks.clear()
	buttons.clear()
	open = []
	focus = null
	_changed()


# --- Whose turn to look -----------------------------------------------------

## Gives the device to somebody. Alone nobody has to look away.
func pass_to(side: int, note := "Only you may look") -> void:
	open = []
	focus = null
	if alone:
		view = 0
		laid.emit()
		seen.emit(side)
		return
	if view == side and not cover.covering:
		seen.emit(side)
		return
	_to = side
	view = -1
	laid.emit()
	settle()
	visible = false
	cover.hand(side, note)


func _opened() -> void:
	view = _to
	laid.emit()
	settle()
	visible = true
	_hud.show_hint("", 0.0)
	seen.emit(view)


## Everybody may look now, for example at the end of a round.
func everybody() -> void:
	view = 9
	visible = true
	laid.emit()


# --- Cards ------------------------------------------------------------------

## Puts a card at a place, over those laid before. A card seen for the first
## time comes from `origin`. Turning a card over happens at once.
func lay(card: int, rect: Rect2, up: bool, wait := 0.0, turned := false) -> void:
	var middle := rect.get_center()
	if not cards.has(card):
		cards[card] = {"at": origin, "wide": rect.size.x, "wait": wait}
	var one: Dictionary = cards[card]
	one.to = middle
	one.to_wide = rect.size.x
	one.up = up
	one.turned = turned
	order.erase(card)
	order.append(card)
	_changed()


func take(card: int) -> void:
	cards.erase(card)
	order.erase(card)
	marks.erase(card)
	_changed()


## No sliding: everything is where it belongs.
func settle() -> void:
	for one: Dictionary in cards.values():
		one.at = one.to
		one.wide = one.to_wide
		one.wait = 0.0
	_changed()


## What can be tapped now: cards and keys of buttons.
func allow(things: Array) -> void:
	open = []
	for what: Variant in things:
		open.append(what)
	_changed()


func busy() -> bool:
	for one: Dictionary in cards.values():
		if one.at.distance_to(one.to) > 3.0:
			return true
	return false


## True while the cover is on or cards still slide.
func advance(delta: float) -> bool:
	cover.advance(delta)
	if cover.covering:
		return true
	if _still:
		return false
	_still = true
	var moving := false
	for one: Dictionary in cards.values():
		if one.at != one.to or one.wide != one.to_wide:
			_still = false
		if one.wait > 0.0:
			one.wait -= delta
			moving = true
		elif one.at != one.to or one.wide != one.to_wide:
			var share := 1.0 - exp(-QUICK * delta)
			one.at = one.at.lerp(one.to, share)
			one.wide = lerpf(one.wide, one.to_wide, share)
			if one.at.distance_to(one.to) < NEAR:
				one.at = one.to
				one.wide = one.to_wide
			else:
				moving = moving or one.at.distance_to(one.to) > 3.0
			queue_redraw()
			_over.queue_redraw()
	return moving


## The places for `count` cards in a room, as wide as they fit in rows.
static func places(room: Rect2, count: int, widest: float, gap := 12.0) -> Array[Rect2]:
	var found: Array[Rect2] = []
	if count == 0:
		return found
	var best := 0.0
	var across := 1
	for columns in range(1, count + 1):
		var rows := ceili(float(count) / columns)
		var wide := minf((room.size.x - gap * (columns - 1)) / columns, (room.size.y - gap * (rows - 1)) / rows / Cards.TALL)
		wide = minf(wide, widest)
		if wide > best + 0.5:
			best = wide
			across = columns
	var lines := ceili(float(count) / across)
	var size := Vector2(best, best * Cards.TALL)
	var top := room.get_center().y - (lines * size.y + (lines - 1) * gap) / 2.0
	for i in count:
		var line := i / across
		var here := across if line < lines - 1 else count - across * (lines - 1)
		var left := room.get_center().x - (here * size.x + (here - 1) * gap) / 2.0
		found.append(Rect2(Vector2(left + (i % across) * (size.x + gap), top + line * (size.y + gap)), size))
	return found


# --- Input ------------------------------------------------------------------

func rect_of(what: Variant) -> Rect2:
	if what is String:
		return buttons[what][1] if buttons.has(what) else Rect2()
	if not cards.has(what):
		return Rect2()
	var one: Dictionary = cards[what]
	var size := Vector2(one.to_wide, one.to_wide * Cards.TALL)
	return Rect2(one.to - size / 2.0, size)


func hit(at: Vector2) -> Variant:
	for what: Variant in open:
		if what is String and rect_of(what).grow(6).has_point(at):
			return what
	for i in range(order.size() - 1, -1, -1):
		if order[i] in open and rect_of(order[i]).grow(6).has_point(at):
			return order[i]
	return null


func pick(what: Variant) -> void:
	if visible and not cover.covering and what in open:
		picked.emit(what)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or cover.covering or open.is_empty():
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			focus = null
			var what: Variant = hit(event.position)
			if what != null:
				pick(what)
			_changed()
	elif not keys:
		return
	elif event.is_action_pressed("ui_accept"):
		if focus != null:
			pick(focus)
	else:
		for key: Array in [["ui_left", Vector2.LEFT], ["ui_right", Vector2.RIGHT], ["ui_up", Vector2.UP], ["ui_down", Vector2.DOWN]]:
			if event.is_action_pressed(key[0]):
				_go(key[1])


## The nearest thing that way.
func _go(way: Vector2) -> void:
	if focus == null or not focus in open:
		focus = open[0]
		_changed()
		return
	var from := rect_of(focus).get_center()
	var best: Variant = null
	var least := INF
	for what: Variant in open:
		var by := rect_of(what).get_center() - from
		var along := by.dot(way)
		if along > 4.0:
			var far := along + absf(by.dot(way.orthogonal())) * 2.0
			if far < least:
				least = far
				best = what
	if best != null:
		focus = best
		_hud.play("tick", 1.2)
		_changed()


# --- Drawing ----------------------------------------------------------------

func _changed() -> void:
	_still = false
	queue_redraw()
	_over.queue_redraw()


func _draw() -> void:
	for card in order:
		if not cards[card].turned:
			_card(self, card, cards[card].at)
	for key: String in buttons:
		_button(key)
	if focus != null and focus in open:
		Cards.frame(self, rect_of(focus), Ui.ACCENT)


func _draw_turned() -> void:
	_over.position = Vector2.ZERO
	for card in order:
		if cards[card].turned:
			_card(_over, card, -cards[card].at)


func _card(canvas: CanvasItem, card: int, at: Vector2) -> void:
	var one: Dictionary = cards[card]
	var size := Vector2(one.wide, one.wide * Cards.TALL)
	var mark: String = marks.get(card, "")
	if mark == "up":
		at.y -= 14.0
	var rect := Rect2(at - size / 2.0, size)
	if one.up:
		Cards.face(canvas, rect, card, 0.55 if mark == "dim" else 1.0)
		if mark == "up" or mark == "pick":
			Cards.outline(canvas, rect, Ui.ACCENT)
		elif mark == "tidy":
			var spot := rect.end - Vector2(24, 24)
			canvas.draw_circle(spot, 17.0, Color.BLACK, true, -1.0, true)
			canvas.draw_polyline(PackedVector2Array([spot + Vector2(-8, 0), spot + Vector2(-2, 7), spot + Vector2(9, -7)]), Color.WHITE, 4.0, true)
	else:
		Cards.back(canvas, rect)


func _button(key: String) -> void:
	var text: String = buttons[key][0]
	var rect: Rect2 = buttons[key][1]
	var on := key in open
	_box.bg_color = Ui.ACCENT if on else Color.BLACK
	_box.border_color = Ui.ACCENT if on else Ui.DIM
	_box.set_border_width_all(4)
	_box.set_corner_radius_all(18)
	draw_style_box(_box, rect)
	Cards.text_at(self, rect.get_center(), text, 34, Color.BLACK if on else Color(1, 1, 1, 0.6))
