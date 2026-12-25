extends RefCounted

const EvenOdds := preload("res://games/even_odds/even_odds.gd")
const Logic := preload("res://games/even_odds/logic.gd")

var _wait := 0


## Works out one certain square at a time and taps it in.
func step(game: Node) -> void:
	game.advance(1.0 / 60)
	_wait += 1
	if _wait % 24 or game.done:
		return
	var found := Logic.next(game.cells, game.size)
	for i in found[1]:
		game.tap(found[0])


func run(t: RefCounted) -> void:
	var count := EvenOdds.boards().size()
	t.check(count >= 80, "enough boards, got %d" % count)
	var seen := {}
	var hard: Array[int] = []
	for number in range(1, count + 1):
		var text := EvenOdds.board(number)
		t.check(not seen.has(text), "board %d is new" % number)
		seen[text] = true
		hard.append(check_board(t, text, number))
	for number in range(count + 1, count + 140, 9):
		check_board(t, EvenOdds.board(number), number)
	var early := 0
	var late := 0
	for i in 20:
		early += hard[i]
		late += hard[count - 1 - i]
	t.check(hard.slice(0, 8).max() == 0, "the first boards need only the two rules")
	t.check(late > early * 4, "later boards need more thought, %d and %d" % [early, late])

	var game: Node = t.open("even_odds")
	for number in [1, 2, 3, 15, 40, count, count + 1, count + 500]:
		game.deal(number)
		for frame in 60 * 90:
			if game.hud.is_open():
				break
			step(game)
		t.check(game.done and game.slips == 0, "bot solves board %d" % number)
		game.hud._close_panel(true)

	# Going through a disc to a ring is not a mistake; leaving it is.
	game.deal(3)
	var cell: int = -1
	for i in 16:
		if game.cells[i] == 0 and game.answer[i] == 2:
			cell = i
	game.tap(cell)
	for frame in 20:
		game.advance(t.DT)
	game.tap(cell)
	for frame in 90:
		game.advance(t.DT)
	t.check(game.slips == 0 and game.cells[cell] == 2, "passing through is forgiven")
	for i in 16:
		if game.cells[i] == 0:
			game.tap(i)
	for frame in 90:
		game.advance(t.DT)
	t.check(game.slips == 1 and not game.done, "a wrong full board is shown, not lost")
	while not game._trail.is_empty():
		game.undo()
	t.check(game.cells.count(0) == 16 - game.given.count(1), "undo goes all the way back")
	for i in 16:
		if game.cells[i] == 0:
			game.tap(i)
	for i in 100:
		game.advance(1.0)
		game.hint()
	t.check(game.done, "hints alone get there")
	game.free()


func check_board(t: RefCounted, text: String, number: int) -> int:
	var size := int(sqrt(text.length()))
	var start := PackedByteArray()
	var answer := PackedByteArray()
	for letter in text:
		answer.append(1 if letter in ["D", "d"] else 2)
		start.append(0 if letter in ["d", "r"] else answer[-1])
	var hard := Logic.solve(start, size)
	t.check(hard >= 0 and start == answer, "board %d has one answer, by logic" % number)
	return hard
