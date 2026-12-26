extends Node2D
## Sock Box: you peek into a box, a treat or a sock, give it to someone and say
## what is in it, true or not. They keep it, give it back, or peek and give it to
## the next one. The device is the box. Three socks end the game, and whoever has
## them cannot win; the most treats do.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Pass := preload("res://shared/pass.gd")
const Marks := preload("res://shared/marks.gd")
const Shapes := preload("res://shared/shapes.gd")
const Page := preload("res://shared/page.gd")

const HOLDERS := 4  # at most this many hold one box, or it goes round for ever
const MANY := 5  # from this many people on, two socks are enough
const LATE := 8  # boxes
const SHAKE := 1.8  # seconds the box shakes before it opens
const JUMP := 0.35  # and the thing needs to come out

enum Phase { NONE, PEEK, OFFER, SHAKE, OPEN }

var rng := RandomNumberGenerator.new()
var phase := Phase.NONE
var sock := false  # what is in the box
var holders: Array[int] = []  # who has had this box, the last one has it now
var keeper := -1
var starter := 0
var boxes := 0
var treats: Array[int] = []
var socks: Array[int] = []

var hud := Hud.new()
var pass_round := Pass.new()
var _time := 0.0


func _ready() -> void:
	hud.setup(self, "whats_in_box", "SOCK BOX", "TREAT OR SOCK? DO YOU BELIEVE IT?")
	Shapes.prepare(self)
	pass_round.setup(hud, "Peek in the box and give it to someone\nSay what is in it: the truth or a lie\nTreats win, too many socks lose")
	pass_round.started.connect(_start)
	pass_round.opened.connect(_opened)
	get_viewport().size_changed.connect(queue_redraw)
	restart()


func restart() -> void:
	_go(Phase.NONE)
	pass_round.lobby()


func _go(to: Phase) -> void:
	phase = to
	_time = 0.0
	queue_redraw()


func limit() -> int:
	return 2 if pass_round.people >= MANY else 3


func private() -> bool:
	return phase == Phase.PEEK


func _start() -> void:
	treats.resize(pass_round.people)
	treats.fill(0)
	socks.resize(pass_round.people)
	socks.fill(0)
	boxes = 0
	starter = rng.randi_range(0, pass_round.people - 1)
	_new_box()


func _new_box() -> void:
	boxes += 1
	# After a while socks come more often, so that no match drags on.
	sock = rng.randf() < (0.5 if boxes <= LATE else 0.7)
	keeper = -1
	holders.assign([(starter + boxes) % pass_round.people])
	_peek()


func _peek() -> void:
	_go(Phase.PEEK)
	pass_round.hand(holders[-1], "Peek in the box. %d socks lose!" % limit())


## Who has not had this box yet.
func rest() -> Array:
	return range(pass_round.people).filter(func(who: int) -> bool: return not who in holders)


func _opened() -> void:
	hud.message.text = "Do not laugh!"
	var list := rest().map(func(who: int) -> Array: return [who, give.bind(who)])
	pass_round.offer("Who gets the box?", list, Pass.columns_for(list.size()))
	queue_redraw()


func give(who: int) -> void:
	holders.append(who)
	_go(Phase.OFFER)
	hud.message.text = "Give it now"
	var list := [["Keep it", keep.bind(who)], ["Give it back to player %d" % (holders[-2] + 1), keep.bind(holders[-2])]]
	if holders.size() < HOLDERS and not rest().is_empty():
		list.append(["Peek and give it to someone else", _peek])
	pass_round.offer("Player %d, do you believe it?" % (who + 1), list)


## Opens the box for this person, who must take what is in it.
func keep(who: int) -> void:
	keeper = who
	pass_round.offer("", [])
	hud.message.text = "Player %d opens" % (who + 1)
	_go(Phase.SHAKE)
	hud.play("tick", 0.8)


func _reveal() -> void:
	_go(Phase.OPEN)
	if sock:
		socks[keeper] += 1
		hud.play("bad")
		hud.shake(8.0)
		hud.message.text = "A sock!"
	else:
		treats[keeper] += 1
		hud.play("great")
		hud.message.text = "A treat!"
		hud.burst(_box_at() - Vector2(0, 200), Ui.ACCENT, 20)
	hud.buzz(30)
	var over: bool = socks[keeper] >= limit()
	var line := "%s for player %d" % ["A smelly sock" if sock else "A treat", keeper + 1]
	pass_round.offer("Player %d has %d socks. The game ends" % [keeper + 1, limit()] if over else line,
		[["See who won" if over else "Next box", _finish if over else _new_box, Ui.Kind.ACCENT]])


## The most treats win, then the fewest socks. Whoever has too many cannot win.
func winners() -> Array:
	var all := range(pass_round.people).filter(func(who: int) -> bool: return socks[who] < limit())
	var worth := func(who: int) -> int: return treats[who] * 10 - socks[who]
	var best: int = all.map(worth).max()
	return all.filter(func(who: int) -> bool: return worth.call(who) == best)


func _finish() -> void:
	var names := winners().map(func(who: int) -> String: return str(who + 1))
	var rows := PackedStringArray()
	for who in pass_round.people:
		rows.append("%d: %d treat%s, %d sock%s" % [who + 1, treats[who], "" if treats[who] == 1 else "s", socks[who], "" if socks[who] == 1 else "s"])
	pass_round.played()
	hud.finish_match("Player %s wins" % names[0] if names.size() == 1 else "Players %s win" % (" and " if names.size() == 2 else ", ").join(names), "\n".join(rows))


func advance(delta: float) -> void:
	if hud.is_open():
		return
	pass_round.advance(delta)
	var before := _time
	_time += delta
	if phase == Phase.SHAKE:
		queue_redraw()
		if _time >= SHAKE:
			_reveal()
		elif int(before / 0.45) != int(_time / 0.45):
			hud.play("tick", 0.8 + 0.15 * int(_time / 0.45))
	elif phase == Phase.OPEN and before < JUMP:
		queue_redraw()


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))


func refresh() -> void:
	pass


## The middle of the box's bottom edge.
func _box_at() -> Vector2:
	var room := Page.stage(hud, 3)
	return Vector2(room.get_center().x, room.end.y - 20.0)


func _draw() -> void:
	if pass_round.covering or phase == Phase.NONE:
		return
	var at := _box_at()
	match phase:
		Phase.PEEK:
			_draw_thing(at - Vector2(0, 226), 0.9)
			_draw_box(at, true)
			_draw_table()
		Phase.OFFER:
			_draw_box(at, false)
			Page.words(self, at - Vector2(0, 235), "Player %d says what is in it" % (holders[-2] + 1), 40)
			_draw_table()
		Phase.SHAKE:
			var tilt := sin(_time * 30.0) * 0.07 * (_time / SHAKE)
			draw_set_transform(at, tilt)
			_draw_box(Vector2.ZERO, false)
			draw_set_transform(Vector2.ZERO)
			_draw_table()
		Phase.OPEN:
			var out := minf(_time / JUMP, 1.0)
			_draw_thing(at - Vector2(0, 80 + 146 * out), 0.9 * out)
			_draw_box(at, true)
			_draw_table()


## Treats and socks of everybody, and who has had the box.
func _draw_table() -> void:
	var room: Rect2 = hud.area()
	var count := pass_round.people
	var across := count if count <= 4 else ceili(count / 2.0)
	var cell := Vector2(room.size.x / across, 116.0)
	for who in count:
		var at := room.position + cell * (Vector2(who % across, who / across) + Vector2(0.5, 0.0))
		var ink := Ui.ACCENT if who == (holders[-1] if keeper < 0 else keeper) else Color.WHITE
		Page.player(self, who, at + Vector2(0, 28), 21.0, ink)
		draw_set_transform(at + Vector2(-46, 80), 0.0, Vector2(0.17, 0.17))
		_treat(Color.WHITE)
		draw_set_transform(at + Vector2(28, 80), 0.0, Vector2(0.17, 0.17))
		_sock()
		draw_set_transform(Vector2.ZERO)
		Page.words(self, at + Vector2(-17, 80), str(treats[who]), 32)
		Page.words(self, at + Vector2(57, 80), str(socks[who]), 32)


func _draw_box(at: Vector2, open: bool) -> void:
	var body := Rect2(at + Vector2(-130, -140), Vector2(260, 140))
	draw_rect(body, Color.BLACK)
	draw_rect(body, Color.WHITE, false, 8.0)
	draw_rect(Rect2(at + Vector2(-16, -140), Vector2(32, 140)), Color.WHITE)
	if open:
		draw_line(at + Vector2(134, -136), at + Vector2(240, -20), Color.WHITE, 26.0)
	else:
		draw_rect(Rect2(at + Vector2(-148, -182), Vector2(296, 48)), Color.WHITE)
		draw_rect(Rect2(at + Vector2(-20, -182), Vector2(40, 48)), Color.BLACK, false, 5.0)


func _draw_thing(at: Vector2, size: float) -> void:
	draw_set_transform(at, 0.0, Vector2.ONE * maxf(size, 0.05))
	if sock:
		_sock()
	else:
		_treat(Ui.ACCENT)
	draw_set_transform(Vector2.ZERO)


## A little cake, about 170 high, around the origin.
func _treat(ink: Color) -> void:
	Shapes.disc(self, Vector2(0, -76), 15.0, Color.WHITE)
	for x in [-42.0, 0.0, 42.0]:
		Shapes.disc(self, Vector2(x, -18.0 if x != 0.0 else -34.0), 38.0, ink)
	draw_colored_polygon(PackedVector2Array([Vector2(-72, 10), Vector2(72, 10), Vector2(50, 86), Vector2(-50, 86)]), Color.WHITE)
	for x in [-30.0, 0.0, 30.0]:
		draw_line(Vector2(x * 1.25, 14), Vector2(x, 84), Color.BLACK, 6.0)


## A sock with stripes and a hole.
func _sock() -> void:
	draw_colored_polygon(PackedVector2Array([Vector2(-44, -86), Vector2(22, -86), Vector2(22, 10), Vector2(62, 34), Vector2(78, 60),
		Vector2(66, 86), Vector2(-14, 86), Vector2(-44, 50)]), Color.WHITE)
	for y in [-62.0, -38.0]:
		draw_line(Vector2(-44, y), Vector2(22, y), Color.BLACK, 9.0)
	Shapes.disc(self, Vector2(48, 60), 11.0, Color.BLACK)
