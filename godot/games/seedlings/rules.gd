extends RefCounted
## Seedlings' rules (the sowing game Kalah). Places go round the board: 0 to 5
## are side 0's pits, 6 its store, 7 to 12 side 1's pits and 13 its store.
## Position: [seeds in the 14 places, turn or 2 when over, moves made]

const LEVELS := [
	{"depth": 1, "nodes": 500, "slip": 0.6, "spread": 10},
	{"depth": 2, "nodes": 2000, "slip": 0.25, "spread": 6},
	{"depth": 20, "nodes": 30000, "slip": 0.0, "spread": 0},
]
const BEGINNER := {"depth": 1, "nodes": 500, "slip": 0.0, "spread": 0}
const SEEDS := [3, 4, 5, 4]
const TURN := 14
const COUNT := 15


func start(kind: int, starter: int) -> PackedInt64Array:
	var pos := PackedInt64Array()
	pos.resize(16)
	pos.fill(SEEDS[kind])
	pos[6] = 0
	pos[13] = 0
	pos[TURN] = starter
	pos[COUNT] = 0
	return pos


func turn(pos: PackedInt64Array) -> int:
	return pos[TURN] if pos[TURN] < 2 else -1


func moves(pos: PackedInt64Array) -> PackedInt32Array:
	var found := PackedInt32Array()
	var first := pos[TURN] * 7
	for pit in range(first, first + 6):
		if pos[pit] > 0:
			found.append(pit)
	return found


## Pits that earn another turn first, then those nearest the store.
func ideas(pos: PackedInt64Array) -> PackedInt32Array:
	var found := PackedInt32Array()
	var first := pos[TURN] * 7
	for away in range(1, 7):
		if pos[first + 6 - away] % 13 == away:
			found.append(first + 6 - away)
	for away in range(1, 7):
		var seeds := pos[first + 6 - away]
		if seeds > 0 and seeds % 13 != away:
			found.append(first + 6 - away)
	return found


## Every place the seeds of a pit go to, in order.
func path(pos: PackedInt64Array, pit: int) -> PackedInt32Array:
	var skip := 13 if pit < 6 else 6
	var found := PackedInt32Array()
	var at := pit
	while found.size() < pos[pit]:
		at = (at + 1) % 14
		if at != skip:
			found.append(at)
	return found


func play(pos: PackedInt64Array, pit: int) -> PackedInt64Array:
	var next := pos.duplicate()
	var side := 0 if pit < 6 else 1
	var store := 6 + side * 7
	var skip := 13 - side * 7
	var seeds := pos[pit]
	next[pit] = 0
	var at := pit
	while seeds > 0:
		at += 1
		if at == skip:
			at += 1
		if at > 13:
			at -= 14
			if at == skip:
				at += 1
		next[at] += 1
		seeds -= 1
	next[COUNT] += 1
	if at != store:
		next[TURN] = 1 - side
		# Ending in an own empty pit takes that seed and those across from it.
		if next[at] == 1 and at / 7 == side and next[12 - at] > 0:
			next[store] += next[12 - at] + 1
			next[at] = 0
			next[12 - at] = 0
	var mine := next[0] + next[1] + next[2] + next[3] + next[4] + next[5]
	var yours := next[7] + next[8] + next[9] + next[10] + next[11] + next[12]
	if mine == 0 or yours == 0:
		next[6] += mine
		next[13] += yours
		for i in 6:
			next[i] = 0
			next[i + 7] = 0
		next[TURN] = 2
	return next


## How many seeds a move takes from the other side's pits.
func takes(pos: PackedInt64Array, pit: int) -> int:
	var side := 0 if pit < 6 else 1
	var way := path(pos, pit)
	var at := way[way.size() - 1]
	if at == 6 or at == 13 or at / 7 != side:
		return 0
	var there := way.count(at) + (0 if at == pit else pos[at])
	var across := pos[12 - at] + way.count(12 - at)
	return across if there == 1 else 0


func loud(_pos: PackedInt64Array) -> bool:
	return false


func value(pos: PackedInt64Array) -> int:
	var lead := pos[6] - pos[13]
	if pos[TURN] == 2:
		return signi(lead) * 600000 + lead * 100
	var total := lead * 10
	# Seeds kept at home count a little, and so does being on move.
	total += 2 * (pos[0] + pos[1] + pos[2] + pos[3] + pos[4] + pos[5])
	total -= 2 * (pos[7] + pos[8] + pos[9] + pos[10] + pos[11] + pos[12])
	return total + (5 if pos[TURN] == 0 else -5)


func result(pos: PackedInt64Array) -> int:
	var lead := pos[6] - pos[13]
	return 0 if lead > 0 else 1 if lead < 0 else 2
