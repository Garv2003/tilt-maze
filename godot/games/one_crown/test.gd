extends RefCounted

const Save := preload("res://shared/save.gd")
const Logic := preload("res://games/one_crown/logic.gd")
const Game := preload("res://games/one_crown/one_crown.gd")

var _wait := 0


## Reasons its way through: every step is what a hint would do.
func step(game: Node) -> void:
	_wait += 1
	if _wait % 15 == 0 and not game.won:
		game.hint()
	game.advance(1.0 / 60)


func pose(game: Node) -> void:
	game.deal(12)
	while game.crowns().size() < 3:
		step(game)
	for i in 30:
		game.advance(1.0 / 60)


func run(t: RefCounted) -> void:
	var count := Game.boards().size()
	t.check(count >= 70, "enough boards, %d" % count)
	var before := 0
	var seen := {}
	var worst := [0, 0, 0, 0, 0, 0]
	for number in range(1, count + 1):
		var areas := Game.board(number)
		var wide := int(sqrt(areas.size()))
		t.check(wide >= before and wide >= 5 and wide <= 9, "boards grow")
		before = wide
		t.check(not seen.has(areas), "board %d is new" % number)
		seen[areas] = true
		t.check(_one_piece(areas, wide), "board %d has whole areas" % number)
		t.check(Logic.answers(areas, wide).size() == 1, "board %d has one answer" % number)
	# Reasoning is slow, so a different part of the list each time.
	var began := Time.get_ticks_msec()
	var from := int(Time.get_unix_time_from_system()) % count
	for i in count:
		if Time.get_ticks_msec() - began > 1800:
			break
		var number := i + 1 if i < 8 else (from + i) % count + 1
		var areas := Game.board(number)
		var uses := Logic.rate(areas, int(sqrt(areas.size())))
		t.check(not uses.is_empty(), "board %d needs no guess" % number)
		t.check(number > 8 or uses[Logic.KILL] + uses[Logic.PAIR] + uses[Logic.TRIO] == 0, "board %d is easy" % number)
	for number in [count + 1, count * 2, 400, 5000]:
		var areas := Game.board(number)
		t.check(Logic.answers(areas, int(sqrt(areas.size()))).size() == 1, "board %d, past the list, has one answer" % number)

	var game: Node = t.open("one_crown")
	for number: int in [1, 20, count]:
		game.deal(number)
		var presses := 0
		while not game.won and presses < 300:
			game.hint()
			presses += 1
		t.check(game.won, "hints alone finish board %d" % number)
		for crown in game.crowns():
			t.check(game.answer[crown / game.wide] == crown % game.wide, "crowns are where they belong")
	for i in 90:
		game.advance(t.DT)
	t.check(Save.best("one_crown") == count, "a finished board is saved")
	game.hud._close_panel(true)

	game.deal(3)
	game.refresh()
	game.tap(0)
	t.check(game.marks[0] == Game.CROSS, "one tap is a cross")
	game.tap(0)
	t.check(game.marks[0] == Game.CROWN, "two are a crown")
	game.put(1, Game.CROWN)
	t.check(game._wrong[0] == 1 and game._wrong[1] == 1, "crowns that touch are shown")
	game.undo()
	game.undo()
	t.check(game.marks.count(0) == game.marks.size(), "undo goes back")
	var bad: int = (game.answer[0] + 2) % game.wide
	game.put(bad, Game.CROWN)
	game.hint()
	t.check(game._shown.out == [bad], "a hint first finds a mistake")
	game.hint()
	t.check(game.marks[bad] == 0, "and takes it away")

	# A finger: a tap, and a drag over three squares.
	game.restart()
	_touch(game, true, game._centre(0))
	_touch(game, false, game._centre(0) + Vector2(5, 5))
	t.check(game.marks[0] == Game.CROSS, "a tap with a finger")
	_touch(game, true, game._centre(5))
	for i in 9:
		var drag := InputEventScreenDrag.new()
		drag.position = game._centre(5).lerp(game._centre(7), i / 8.0)
		game._unhandled_input(drag)
	_touch(game, false, game._centre(7))
	t.check(game.marks.slice(5, 8) == PackedByteArray([1, 1, 1]), "a drag draws crosses")
	game.undo()
	t.check(game.marks.slice(5, 8) == PackedByteArray([0, 0, 0]), "one undo takes the whole drag back")
	for name in ["ui_left", "ui_up", "ui_accept", "ui_accept"]:
		var press := InputEventAction.new()
		press.action = name
		press.pressed = true
		game._unhandled_input(press)
	t.check(game.marks[1 * 5 + 1] == Game.CROWN, "keys place a crown")
	game.free()


func _touch(game: Node, down: bool, at: Vector2) -> void:
	var event := InputEventScreenTouch.new()
	event.pressed = down
	event.position = at
	game._unhandled_input(event)


func _one_piece(areas: PackedInt32Array, wide: int) -> bool:
	for area in wide:
		var line: Array[int] = [areas.find(area)]
		var i := 0
		while i < line.size():
			for other in Logic._beside(line[i], wide):
				if areas[other] == area and not other in line:
					line.append(other)
			i += 1
		if line.size() != areas.count(area):
			return false
	return true
