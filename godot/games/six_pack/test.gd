extends RefCounted

const SixPack := preload("res://games/six_pack/six_pack.gd")
const Logic := preload("res://games/six_pack/logic.gd")

var _wait := 0


## Works out one certain square at a time.
func step(game: Node) -> void:
	game.advance(1.0 / 60)
	_wait += 1
	if _wait % 24 or game.done:
		return
	var found: Array = game._next()
	game.pick(found[0])
	game.press(found[1])


func run(t: RefCounted) -> void:
	var count := SixPack.boards().size()
	t.check(count >= 80, "enough boards, got %d" % count)
	var seen := {}
	var early := 0
	var late := 0
	for number in range(1, count + 1):
		var text := SixPack.boards()[number - 1]
		t.check(not seen.has(text), "board %d is new" % number)
		seen[text] = true
		var uses := check_board(t, number)
		if number <= 10:
			t.check(uses.slice(Logic.SQUARE).max() == 0, "board %d only asks where a number goes" % number)
			t.check(SixPack.board(number)[2].is_empty(), "board %d has no cages" % number)
		var thought: int = uses[Logic.SQUARE] + uses[Logic.SUM] * 2 + uses[Logic.HARD] * 4
		if number <= 20:
			early += thought
		elif number > count - 20:
			late += thought
	t.check(late > early * 3, "later boards need more thought, %d and %d" % [early, late])
	for number in range(count + 1, count + 316, 13):
		check_board(t, number)

	var game: Node = t.open("six_pack")
	for number in [1, 2, 3, 15, 22, count, count + 1, count + 5000]:
		game.deal(number)
		for frame in 60 * 60:
			if game.hud.is_open():
				break
			step(game)
		t.check(game.done and game.mistakes == 0, "bot solves board %d" % number)
		game.hud._close_panel(true)

	game.deal(6)
	var cell: int = game.cells.find(0)
	game.pick(cell)
	game.press(game.answer[cell] % 6 + 1)
	t.check(game.mistakes == 1 and game.cells[cell] == 0, "a wrong number does not stay")
	game.toggle_notes()
	game.press(2)
	game.press(5)
	t.check(game.notes[cell] == 0b10010 and game.cells[cell] == 0, "notes are only notes")
	game.toggle_notes()
	game.press(game.answer[cell])
	t.check(game.cells[cell] == game.answer[cell] and game.notes[cell] == 0, "the right number stays")
	game.pick(game.given.find(1))
	var before: PackedByteArray = game.cells.duplicate()
	game.press(3)
	t.check(game.cells == before, "given numbers cannot change")
	for i in 100:
		game.hint()
	t.check(game.done, "hints alone get there")
	game.free()


func check_board(t: RefCounted, number: int) -> Array:
	var now := SixPack.board(number)
	var start := PackedByteArray()
	for cell in 36:
		start.append(now[0][cell] if now[1][cell] else 0)
	var uses := Logic.solve(start, now[2])
	t.check(not uses.is_empty() and start == now[0], "board %d has one answer, by logic" % number)
	return uses if not uses.is_empty() else [0, 0, 0, 0, 0]
