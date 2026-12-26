extends RefCounted
## Room for One More: pieces on a board of 8 by 8. Full rows and columns vanish
## together. A board is one number with a bit for each of the 64 squares.

const SIZE := 8
const ROW := 0xFF
const COLUMN := 0x0101010101010101
## Pieces as rows of a picture, and how often each comes.
const PIECES := [
	["#", 2], ["##", 3], ["#/#", 3], ["###", 4], ["#/#/#", 4], ["####", 3], ["#/#/#/#", 3],
	["#####", 2], ["#/#/#/#/#", 2], ["##/##", 5], ["###/###", 3], ["##/##/##", 3], ["###/###/###", 3],
	["#./##", 3], [".#/##", 3], ["##/#.", 3], ["##/.#", 3],
	["#../###", 2], ["..#/###", 2], ["###/#..", 2], ["###/..#", 2],
	["#./#./##", 2], [".#/.#/##", 2], ["##/#./#.", 2], ["##/.#/.#", 2],
	["#../#../###", 1], ["..#/..#/###", 1], ["###/#../#..", 1], ["###/..#/..#", 1],
	[".#./###", 2], ["###/.#.", 2], ["#./##/#.", 2], [".#/##/.#", 2],
	["##./.##", 1], [".##/##.", 1], ["#./##/.#", 1], [".#/##/#.", 1],
]
const LARGEST := 9

static var cells: Array[Array] = []  # squares of each piece from its corner
static var wide: Array[Vector2i] = []
static var places: Array[PackedInt64Array] = []  # every way a piece can lie
static var _weight := 0


static func prepare() -> void:
	if not cells.is_empty():
		return
	for piece in PIECES:
		var rows: PackedStringArray = piece[0].split("/")
		var found: Array[Vector2i] = []
		for y in rows.size():
			for x in rows[y].length():
				if rows[y][x] == "#":
					found.append(Vector2i(x, y))
		var size := Vector2i(rows[0].length(), rows.size())
		var ways := PackedInt64Array()
		for y in SIZE - size.y + 1:
			for x in SIZE - size.x + 1:
				var bits := 0
				for cell in found:
					bits |= 1 << ((cell.y + y) * 8 + cell.x + x)
				ways.append(bits)
		cells.append(found)
		wide.append(size)
		places.append(ways)
		_weight += piece[1]


## The squares a piece covers with its corner at a spot, or 0 outside the board.
static func mask(piece: int, spot: Vector2i) -> int:
	var room := Vector2i(SIZE, SIZE) - wide[piece]
	if spot.x < 0 or spot.y < 0 or spot.x > room.x or spot.y > room.y:
		return 0
	return places[piece][spot.y * (room.x + 1) + spot.x]


static func fits(board: int, piece: int) -> bool:
	for bits in places[piece]:
		if board & bits == 0:
			return true
	return false


## Every square in a full row or column.
static func full(board: int) -> int:
	var gone := 0
	for i in SIZE:
		var row := ROW << (i * 8)
		if board & row == row:
			gone |= row
		var column := COLUMN << i
		if board & column == column:
			gone |= column
	return gone


static func lines(board: int) -> int:
	var total := 0
	for i in SIZE:
		var row := ROW << (i * 8)
		var column := COLUMN << i
		total += int(board & row == row) + int(board & column == column)
	return total


static func after(board: int, bits: int) -> int:
	var now := board | bits
	return now & ~full(now)


static func count(board: int) -> int:
	var total := 0
	while board != 0:
		board &= board - 1
		total += 1
	return total


static func draw_piece(rng: RandomNumberGenerator) -> int:
	var left := rng.randi_range(0, _weight - 1)
	for i in PIECES.size():
		left -= PIECES[i][1]
		if left < 0:
			return i
	return 0


## An order and places in which all these pieces can be laid, as [piece, squares]
## pairs, or nothing.
static func plan(board: int, pieces: Array) -> Array:
	if pieces.is_empty():
		return []
	for i in pieces.size():
		var piece: int = pieces[i]
		if pieces.find(piece) != i:
			continue
		var rest := pieces.duplicate()
		rest.remove_at(i)
		for bits in places[piece]:
			if board & bits != 0:
				continue
			if rest.is_empty():
				return [[piece, bits]]
			var now := after(board, bits)
			var ok := true
			if now == board | bits and rest.size() > 1:
				# Nothing went away, so whatever does not fit now needs a line.
				ok = fits(now, rest[0]) or fits(now, rest[1])
			if ok:
				var then := plan(now, rest)
				if not then.is_empty():
					return [[piece, bits]] + then
	return []


## Three pieces that can all be laid in some order. Single squares always can:
## a full row vanishes, so the board never fills up.
static func deal(board: int, rng: RandomNumberGenerator) -> Array:
	for go in 6:
		var three := [draw_piece(rng), draw_piece(rng), draw_piece(rng)]
		if not plan(board, three).is_empty():
			return three
	for go in 12:
		var three := [rng.randi_range(0, 4), rng.randi_range(0, 4), rng.randi_range(0, 4)]
		if not plan(board, three).is_empty():
			return three
	return [0, 0, 0]
