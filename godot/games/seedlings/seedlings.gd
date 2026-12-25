extends "res://shared/board_duel.gd"
## Seedlings: scoop up a pit and sow it one seed at a time round the board.
## Ending in your store earns another turn, so good moves chain.

const Rules := preload("res://games/seedlings/rules.gd")
const HOP := 0.11  # time between seeds
const AFTER := 0.35  # and to show a capture

var _shown := PackedInt64Array()  # seeds as drawn while sowing
var _path := PackedInt32Array()
var _from := 0  # place the hand comes from
var _next := 0  # how many seeds are down
var _clock := -1.0
var _taken := 0
var _side := 0
var _chain := 0
var _labels := {}  # pit: what it earns


func _init() -> void:
	rules = Rules.new()


func _ready() -> void:
	open_duel("seedlings", "Seedlings", "Tap a pit to sow its seeds")


func proportions() -> Vector2:
	return Vector2(8, 6.6)


func dealt() -> void:
	_chain = 0


func turned() -> void:
	_labels.clear()
	if not is_human(turn()):
		return
	for pit in rules.moves(pos):
		_labels[pit] = _gain(pit)


func _gain(pit: int) -> String:
	var way: PackedInt32Array = rules.path(pos, pit)
	if way[way.size() - 1] in [6, 13]:
		return "again"
	var got: int = rules.takes(pos, pit)
	return "+%d" % (got + 1) if got > 0 else ""


func played(before: PackedInt64Array, move: int, side: int) -> void:
	_shown = before.duplicate()
	_shown[move] = 0
	_path = rules.path(before, move)
	_taken = rules.takes(before, move)
	_side = side
	_from = move
	_next = 0
	_clock = 0.0
	if not (past.size() > 1 and rules.turn(past[-2][0]) == side):
		_chain = 0
	hud.play("whoosh", 1.2 if side == 0 else 1.0)
	match past.size():
		1:
			hud.show_hint("End in your store to go again", 9999.0)
		5:
			hud.show_hint("End in your empty pit to steal", 9999.0)
		10:
			hud.show_hint("Hold a pit to see where it ends", 9999.0)
		16:
			hud.show_hint("", 0.1)


func busy() -> bool:
	return _clock >= 0.0


func animate(delta: float) -> void:
	_clock += delta
	while _next < _path.size() and _clock >= HOP:
		_clock -= HOP
		_from = _path[_next]
		_shown[_from] += 1
		_next += 1
		hud.play("tick", pow(1.06, _next))
		if _next == _path.size():
			_landed()
	if _next == _path.size() and _clock >= AFTER:
		settle()


## The last seed is down.
func _landed() -> void:
	var at := _path[-1]
	var spark := Ui.ACCENT if _side == 0 else Color.WHITE
	if _taken > 0:
		hud.play("great" if _taken >= 4 else "good")
		hud.burst(_place(at).get_center(), spark, 8)
		hud.burst(_place(12 - at).get_center(), spark, 14)
		if _taken >= 6:
			hud.shake(7.0)
		say("%s %d!" % ["Stole" if is_human(_side) else "Lost", _taken] if not duo else "%d stolen!" % _taken)
	elif at == 6 + _side * 7 and not over:
		_chain += 1
		hud.play("good", pow(1.12, _chain))
		hud.burst(_place(at).get_center(), spark, 8)
		if is_human(_side):
			say("Go again!" if _chain == 1 else "Again! x%d" % _chain)


func settle() -> void:
	_clock = -1.0
	_shown = pos
	dirty = true


# A place on the board: side 0's pits along the bottom, left to right, its
# store at the right, side 1's pits back along the top, its store at the left.
func _place(place: int) -> Rect2:
	var cell := board.size.x / 8.0
	var gap := 44.0
	var tall := (board.size.y - gap) / 2.0
	var rect: Rect2
	if place == 6 or place == 13:
		rect = Rect2(board.position.x + (cell * 7.0 if place == 6 else 0.0), board.position.y, cell, board.size.y)
	elif place < 6:
		rect = Rect2(board.position.x + (place + 1) * cell, board.position.y + tall + gap, cell, tall)
	else:
		rect = Rect2(board.position.x + (13 - place) * cell, board.position.y, cell, tall)
	return rect.grow_individual(-4, 0, -4, 0)


func spot_at(at: Vector2) -> int:
	for place in 14:
		if _place(place).grow(4.0).has_point(at) and place != 6 and place != 13:
			return place
	return -1


func first_spot() -> int:
	return rules.moves(pos)[0] if not over else 0


func arrow(from: int, way: Vector2i) -> int:
	if way.y != 0:
		return 12 - from if (way.y > 0) == (from > 6) else from
	return clampi(from + way.x, 0, 5) if from < 6 else clampi(from - way.x, 7, 12)


func choose(at: int) -> void:
	if _labels.has(at):
		commit(at)
		return
	hud.play("tick", 0.6)
	if at / 7 != turn():
		hud.show_hint("Your pits are along the %s" % ("bottom" if turn() == 0 else "top"), 4.0)


## Seeds in the stores, as shown while they are still being sown.
func plate_score(side: int) -> int:
	return _shown[6 + side * 7]


func plate_unit() -> String:
	return "stored"


func score_line() -> String:
	return "%d seeds to %d" % [maxi(pos[6], pos[13]), mini(pos[6], pos[13])]


func draw_board() -> void:
	var side := turn()
	var aimed: bool = _labels.has(spot) and not busy()
	var way := PackedInt32Array()
	if aimed:
		way = rules.path(pos, spot)
	for place in 14:
		var rect := _place(place)
		var owner := 0 if place < 7 else 1
		var store := place == 6 or place == 13
		var ink := Ui.ACCENT if owner == 0 else Color.WHITE
		var live := not busy() and _labels.has(place)
		var edge := ink if live or store else Ui.DIM
		var fill := Color.BLACK
		if aimed and place == spot:
			fill = Color(0.26, 0.26, 0.26)
		rounded(rect, fill, rect.size.x * 0.42, edge, 6 if live or store else 3)
		var up := owner == 1 and not store
		var many := _shown[place]
		# Numbers sit at the outer end, seeds fill the rest.
		var number := Vector2(rect.get_center().x, rect.position.y + 40.0 if up else rect.end.y - 40.0)
		write(str(many), number, 40, Color.WHITE if live or store else Color(0.7, 0.7, 0.7))
		_draw_seeds(rect, many, up, owner, store)
		if strength == 0 and not duo and live and _labels[place] != "" and not aimed:
			_tag(_labels[place], Vector2(rect.get_center().x, rect.position.y + 48.0))
		if aimed and place in way:
			var last_one := way[-1] == place
			var at := Vector2(rect.get_center().x, rect.end.y - 88.0 if up else rect.position.y + 30.0)
			if store:
				at.y = board.get_center().y
			_tag("+%d" % way.count(place), at, last_one)
	_draw_middle(side, aimed)
	if _clock >= 0.0 and _next < _path.size():
		_draw_hand()
	if keys and spot >= 0:
		draw_cursor(_place(spot).grow(-2.0))


## A small label on black; filled when it marks where the last seed lands.
func _tag(text: String, at: Vector2, strong := false) -> void:
	var rect := Rect2(at, Vector2.ZERO).grow_individual(35, 20, 35, 20)
	rounded(rect, Color.WHITE if strong else Color.BLACK, 14.0, Color.BLACK, 4)
	write(text, at, 26, Color.BLACK if strong else Color.WHITE)


## Which way the seeds travel, or what the pit pointed at would earn.
func _draw_middle(side: int, aimed: bool) -> void:
	var middle := board.get_center()
	if aimed and _labels[spot] != "":
		var text: String = "Go again" if _labels[spot] == "again" else "Steals %d" % rules.takes(pos, spot)
		write(text, middle, 34)
		return
	var ways := [1.0, -1.0] if side < 0 else [1.0 if side == 0 else -1.0]
	for way in ways:
		for i in 3:
			var at := middle + Vector2((i - 1) * 34.0 * way, 0)
			if side >= 0:
				draw_polyline(PackedVector2Array([at + Vector2(-7 * way, -11), at + Vector2(7 * way, 0), at + Vector2(-7 * way, 11)]), Color(0.5, 0.5, 0.5), 5.0, true)


func _seed(at: Vector2, radius: float, owner: int) -> void:
	if owner == 0:
		Shapes.disc(self, at, radius, Ui.ACCENT)
	else:
		Shapes.disc(self, at, radius, Color.WHITE)


## Rows of seeds from the inner end, packed tighter when there are many.
func _draw_seeds(rect: Rect2, many: int, up: bool, owner: int, store: bool) -> void:
	if many == 0:
		return
	var across := 2 if many <= 8 and not store else 3
	var room := rect.size.x * (0.46 if across == 2 else 0.3)
	var rows := ceili(many / float(across))
	var tall := rect.size.y - 150.0
	var step := minf(room, tall / maxi(1, rows))
	var radius := minf(room * 0.44, step * 0.47)
	for i in many:
		var row := i / across
		var in_row := mini(across, many - row * across)
		var x := rect.get_center().x + (i % across - (in_row - 1) / 2.0) * room
		var y := row * step + radius
		_seed(Vector2(x, rect.position.y + 74.0 + y if up else rect.end.y - 74.0 - y), radius, owner)


## The seeds still in the hand, on their way to the next place.
func _draw_hand() -> void:
	var part := clampf(_clock / HOP, 0.0, 1.0)
	var at := _place(_from).get_center().lerp(_place(_path[_next]).get_center(), part)
	draw_circle(at, 34.0, Color.BLACK, true, -1.0, true)
	draw_circle(at, 34.0, Ui.ACCENT if _side == 0 else Color.WHITE, false, 6.0, true)
	write(str(_path.size() - _next), at, 34)
