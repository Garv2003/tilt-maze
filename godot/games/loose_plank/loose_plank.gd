extends Node2D
## Loose Plank: a crew builds bridges, and some of them are secret spoilers. The
## leader picks builders, all agree or not, and every builder lays a plank in
## secret. One cracked plank shows but holds; two bring the bridge down.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Pass := preload("res://shared/pass.gd")
const Marks := preload("res://shared/marks.gd")
const Shapes := preload("res://shared/shapes.gd")
const Shuffle := preload("res://shared/words.gd")
const Page := preload("res://shared/page.gd")

const FALLS := 2  # cracked planks that bring a bridge down
const GOAL := 3  # bridges
const SPOILERS := {5: 2, 6: 2, 7: 3, 8: 3, 9: 3, 10: 4}
## Builders on each bridge, so that careful builders win about half the time.
const CREWS := {5: [3, 3, 4, 4, 4], 6: [4, 4, 4, 4, 5], 7: [3, 3, 3, 4, 4], 8: [3, 4, 4, 4, 4], 9: [4, 4, 4, 4, 5], 10: [3, 4, 4, 4, 4]}
const STEP := 0.75  # seconds from plank to plank
const DROP := 0.8  # and for a fall

enum Phase { NONE, ROLE, GATHER, PICK, AGREE, LAY, READY, WALK, BUILT, OVER }

var rng := RandomNumberGenerator.new()
var phase := Phase.NONE
var spoilers: Array[int] = []
var leader := 0
var tries := 0
var crew: Array[int] = []
var planks: Array = []  # true for a good one; mixed before anyone sees them
var past: Array = []  # of each bridge: [crew, cracked planks]
var turn := 0

var hud := Hud.new()
var pass_round := Pass.new()
var _time := 0.0
var _at := 0  # the plank the walker stands on, from 1
var _broken := 0


func _ready() -> void:
	hud.setup(self, "loose_plank", "LOOSE PLANK", "TWO CRACKED PLANKS BREAK A BRIDGE")
	Shapes.prepare(self)
	pass_round.setup(hud, "Some of you are secret spoilers\nEach builder lays a plank in secret\nTwo cracked planks break a bridge", 5)
	pass_round.started.connect(_start)
	pass_round.opened.connect(_opened)
	get_viewport().size_changed.connect(queue_redraw)
	restart()


func restart() -> void:
	past.clear()
	_go(Phase.NONE)
	pass_round.lobby()


func _go(to: Phase) -> void:
	phase = to
	_time = 0.0
	queue_redraw()


func size_of(bridge: int) -> int:
	return CREWS[pass_round.people][bridge]


## So many leaders for one bridge; the last one is not voted on. Fewer in a big
## group, where every vote takes longer.
func leaders() -> int:
	return 3 if pass_round.people <= 7 else 2


func fallen() -> int:
	return past.filter(func(one: Array) -> bool: return one[1] >= FALLS).size()


func private() -> bool:
	return phase in [Phase.ROLE, Phase.LAY]


func _start() -> void:
	var all := range(pass_round.people)
	Shuffle.shuffle(all, rng)
	spoilers.assign(all.slice(0, SPOILERS[pass_round.people]))
	spoilers.sort()
	leader = rng.randi_range(0, pass_round.people - 1)
	past.clear()
	tries = 0
	turn = 0
	_go(Phase.ROLE)
	pass_round.hand(0, "Who are you? Tell nobody")


func _opened() -> void:
	var who := pass_round.player
	var bad := who in spoilers
	if phase == Phase.ROLE:
		var others := spoilers.filter(func(one: int) -> bool: return one != who).map(func(one: int) -> String: return str(one + 1))
		if bad:
			pass_round.say("You are a spoiler", "Break %d bridges, secretly.\nWith you: player%s %s" % [GOAL, "s" if others.size() > 1 else "", " and ".join(others)])
		else:
			pass_round.say("You are a builder", "Build %d good bridges.\n%d of you are spoilers" % [GOAL, spoilers.size()])
		pass_round.offer("", [["Hide it", _seen, Ui.Kind.ACCENT]])
		return
	var here := crew.filter(func(one: int) -> bool: return one != who and one in spoilers).map(func(one: int) -> String: return str(one + 1))
	var help := "No other spoiler is here" if here.is_empty() else "Spoiler here too: player %s" % " and ".join(here)
	pass_round.say("Lay a plank", "You are a spoiler.\n" + help if bad else "You are a builder.\nYour plank is always good")
	# Two buttons for everybody, in no fixed order, so a finger tells nothing.
	var list := [["Good plank", lay.bind(true)], ["Cracked plank" if bad else "Good plank", lay.bind(not bad)]]
	if rng.randf() < 0.5:
		list.reverse()
	pass_round.offer("", list, 2)


func _seen() -> void:
	pass_round.say("")
	if pass_round.player + 1 < pass_round.people:
		pass_round.hand(pass_round.player + 1, "Who are you? Tell nobody")
		return
	_go(Phase.GATHER)
	pass_round.say("Put it in the middle", "%d of you are spoilers.\nPlayer %d leads first" % [spoilers.size(), leader + 1])
	pass_round.offer("", [["Begin", _lead, Ui.Kind.ACCENT]])


func _lead() -> void:
	pass_round.say("")
	crew.clear()
	_go(Phase.PICK)
	pass_round.player = leader
	hud.message.text = "Player %d leads" % (leader + 1)
	_offer_crew(-1)


## A chosen player shows as a bright number and can be taken off again.
func _offer_crew(at: int) -> void:
	var need := size_of(past.size())
	var list := range(pass_round.people).map(func(who: int) -> Array:
		return [str(who + 1), toggle.bind(who), Ui.Kind.ACCENT] if who in crew else [who, toggle.bind(who)])
	pass_round.offer("Player %d, pick %d people (%d of %d)" % [leader + 1, need, crew.size(), need], list, Pass.columns_for(list.size()))
	if at >= 0:
		pass_round._grid.get_child(at).grab_focus(true)


func toggle(who: int) -> void:
	if who in crew:
		crew.erase(who)
	else:
		crew.append(who)
	queue_redraw()
	if crew.size() < size_of(past.size()):
		_offer_crew(who)
		return
	crew.sort()
	_go(Phase.AGREE)
	var list := [["Build it", _build, Ui.Kind.ACCENT], ["Change the people", _lead]]
	if tries < leaders() - 1:
		list.insert(1, ["No, next leader", _refuse])
	pass_round.offer("Hands up if you agree. More than half?" if tries < leaders() - 1 else "This time the leader decides alone", list)


func _refuse() -> void:
	tries += 1
	leader = (leader + 1) % pass_round.people
	hud.play("whoosh")
	_lead()


func _build() -> void:
	planks.clear()
	turn = 0
	_go(Phase.LAY)
	pass_round.hand(crew[0], "Lay your plank in secret")


func lay(good: bool) -> void:
	planks.append(good)
	turn += 1
	pass_round.say("")
	if turn < crew.size():
		pass_round.hand(crew[turn], "Lay your plank in secret")
		return
	Shuffle.shuffle(planks, rng)
	_at = 0
	_broken = 0
	_go(Phase.READY)
	hud.message.text = "Bridge %d" % (past.size() + 1)
	pass_round.offer("All planks are laid, in a mixed order", [["Walk over it", _walk, Ui.Kind.ACCENT]])


func _walk() -> void:
	pass_round.offer("", [])
	hud.message.text = "Will it hold?"
	_go(Phase.WALK)


func _tread() -> void:
	_time = 0.0
	_at += 1
	if _at > planks.size():
		_built()
	elif planks[_at - 1]:
		hud.play("tick", 0.8 + _at * 0.1)
	else:
		_broken += 1
		hud.play("hit", 0.8)
		hud.shake(6.0 * _broken)
		hud.buzz(30)
		if _broken == FALLS:
			hud.message.text = "It falls!"
			hud.play("bad")
		else:
			hud.message.text = "Crack!"


func _built() -> void:
	var cracked := planks.count(false)
	past.append([crew.duplicate(), cracked])
	_go(Phase.BUILT)
	if cracked < FALLS:
		hud.play("great")
		hud.message.text = "It holds!"
		hud.burst(_bridge().get_center(), Ui.ACCENT, 20)
	else:
		hud.message.text = "It fell!"
	leader = (leader + 1) % pass_round.people
	tries = 0
	var over := fallen() == GOAL or past.size() - fallen() == GOAL
	pass_round.offer("%s cracked plank%s" % ["No" if cracked == 0 else str(cracked), "" if cracked == 1 else "s"],
		[["Who were the spoilers?" if over else "Next bridge", _over if over else _lead, Ui.Kind.ACCENT]])


func _over() -> void:
	_go(Phase.OVER)
	hud.message.text = "The spoilers"
	hud.play("great")
	pass_round.offer("", [["See who won", _finish, Ui.Kind.ACCENT]])


func _finish() -> void:
	var names := spoilers.map(func(who: int) -> String: return str(who + 1))
	pass_round.played()
	hud.finish_match("The spoilers win" if fallen() == GOAL else "The builders win",
		"%d bridges hold, %d fell\nSpoilers: players %s" % [past.size() - fallen(), fallen(), " and ".join([", ".join(names.slice(0, -1)), names[-1]])])


func advance(delta: float) -> void:
	if hud.is_open():
		return
	pass_round.advance(delta)
	if phase != Phase.WALK:
		return
	_time += delta
	queue_redraw()
	if _time >= (DROP + STEP if _broken == FALLS else STEP):
		if _broken == FALLS:
			_built()
		else:
			_tread()


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))


func refresh() -> void:
	pass


func _bridge() -> Rect2:
	var room := Page.stage(hud, 2)
	return Rect2(room.position.x, room.end.y - 230.0, room.size.x, 60.0)


func _draw() -> void:
	if pass_round.covering:
		return
	match phase:
		Phase.PICK, Phase.AGREE:
			_draw_past()
		Phase.READY, Phase.WALK, Phase.BUILT:
			_draw_past()
			_draw_bridge()
		Phase.OVER:
			var room := Page.stage(hud, 1)
			for i in spoilers.size():
				Page.player(self, spoilers[i], room.position + Vector2(room.size.x / 2.0, room.size.y * (i + 0.7) / (spoilers.size() + 0.4)), 75.0, Ui.ACCENT)


## One line for each bridge: who built it and what became of it.
func _draw_past() -> void:
	var room: Rect2 = hud.area()
	for i in 5:
		var y := room.position.y + 30.0 + i * 64.0
		var now := i == past.size() and phase != Phase.BUILT
		var ink := Color.WHITE if i < past.size() or now else Ui.DIM
		Page.words(self, Vector2(room.position.x + 26, y), str(i + 1), 36, Ui.ACCENT if now else ink)
		var who: Array = past[i][0] if i < past.size() else (crew if now else [])
		for slot in size_of(i):
			var at := Vector2(room.position.x + 90 + slot * 84, y)
			if slot < who.size():
				Page.player(self, who[slot], at, 19.0, Ui.ACCENT if now else ink)
			else:
				Shapes.ring(self, at, 10.0, 0.35, ink)
		if i < past.size():
			var cracked: int = past[i][1]
			var end := Vector2(room.end.x - 72, y)
			Page.words(self, end - Vector2(0, 14), "Fell" if cracked >= FALLS else "Holds", 28)
			Page.words(self, end + Vector2(0, 16), "%d crack%s" % [cracked, "" if cracked == 1 else "s"], 26, Color(1, 1, 1, 0.75))


## The planks between two banks over water, and somebody walking over them.
func _draw_bridge() -> void:
	var room := _bridge()
	var bank := 70.0
	var wide := (room.size.x - bank * 2.0) / planks.size()
	var y := room.position.y
	var floor_y := y + 175.0
	for side in [room.position.x, room.end.x - bank]:
		draw_rect(Rect2(side, y, bank, 190.0), Color.WHITE)
	var wave := PackedVector2Array()
	for i in 41:
		wave.append(Vector2(lerpf(room.position.x + bank, room.end.x - bank, i / 40.0), floor_y - 12.0 + sin(i * 1.4) * 7.0))
	draw_polyline(wave, Color.WHITE, 5.0)
	var down := phase == Phase.BUILT and planks.count(false) >= FALLS or _broken == FALLS
	var fall := 0.0
	if down:
		fall = 1.0 if phase == Phase.BUILT else clampf((_time - 0.35) / DROP, 0.0, 1.0)
	for i in planks.size():
		var left := room.position.x + bank + i * wide
		var trodden := i < _at or phase == Phase.BUILT
		var bad: bool = trodden and not planks[i]
		var drop := fall * fall * 110.0
		draw_set_transform(Vector2(left + wide / 2.0, y + 12.0 + drop), fall * (0.3 if i % 2 == 0 else -0.35))
		draw_rect(Rect2(-wide / 2.0 + 4.0, -12.0, wide - 8.0, 24.0), Color.WHITE if trodden else Color.BLACK)
		if not trodden:
			draw_rect(Rect2(-wide / 2.0 + 6.0, -10.0, wide - 12.0, 20.0), Color.WHITE, false, 4.0)
		if bad:
			draw_polyline(PackedVector2Array([Vector2(-6, -14), Vector2(9, -5), Vector2(-7, 4), Vector2(6, 14)]), Color.BLACK, 9.0)
	draw_set_transform(Vector2.ZERO)
	if fall >= 1.0:
		return
	# The walker hops from the left bank to the right one.
	var part := clampf(_time / 0.35, 0.0, 1.0) if phase == Phase.WALK else 1.0
	var from := _spot(_at - 1, room, bank, wide)
	var x := lerpf(from, _spot(_at, room, bank, wide), part) if _at > 0 else from
	if phase == Phase.BUILT:
		x = room.end.x - bank / 2.0
	var at := Vector2(x, y - 26.0 - sin(part * PI) * 34.0 + fall * fall * 150.0)
	draw_rect(Rect2(at - Vector2(26, 26), Vector2(52, 52)), Ui.ACCENT)
	for side in [-10.0, 10.0]:
		draw_rect(Rect2(at + Vector2(side - 4.0, -10.0), Vector2(8, 14)), Color.BLACK)


func _spot(plank: int, room: Rect2, bank: float, wide: float) -> float:
	if plank <= 0:
		return room.position.x + bank / 2.0
	return minf(room.position.x + bank + (plank - 0.5) * wide, room.end.x - bank / 2.0)
