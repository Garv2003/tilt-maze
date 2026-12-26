extends Node2D
## Bingo and Tambola. A caller shows numbers, everyone marks their own ticket.
## Bingo: the first line of five wins. Tambola: the first five marks, each row
## and the full house earn points. Up to four tickets on one device, one ticket
## against the computer's, or only the caller for people with paper tickets.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Save := preload("res://shared/save.gd")
const Shapes := preload("res://shared/shapes.gd")
const Seats := preload("res://shared/seats.gd")
const Ticket := preload("res://games/bingo/ticket.gd")

enum Phase { LOBBY, PLAY, OVER }

const FIELD := Vector2(664, 980)
const PRIZES := ["Five", "Top", "Middle", "Bottom", "House"]
const WORTH := {"Bingo": 1, "Five": 1, "Top": 1, "Middle": 1, "Bottom": 1, "House": 3}
const PACE: Array[float] = [6.0, 4.0, 2.6]  # seconds between calls
const RIVALS := 2
const LATE := 6  # calls after which a forgotten number is pointed out
const LETTERS := "BINGO"

var rng := RandomNumberGenerator.new()
var phase := Phase.LOBBY
var tambola := false
var here := 1  # tickets on this device; 0 is only the caller
var pace := 1
var tickets: Array[Ticket] = []  # those here first, then the computer's
var points: Array[int] = []
var claims := {}  # prize -> {call, who}
var called: Array[int] = []
var wait := 0.0  # until the next call

var hud := Hud.new()
var _bag: Array[int] = []
var _plans: Array = []  # [seconds, ticket, number] the computer will mark
var _forgot: Array = []  # [call to look again, ticket, number]
var _sheets: Array[Node2D] = []
var _cursor := Vector2i(-1, -1)
var _pop := 0.0
var _changed := true
var _lobby := VBoxContainer.new()
var _start := Ui.button("Start", Ui.Kind.ACCENT)
var _groups := {}  # setting -> its buttons


func _ready() -> void:
	hud.setup(self, "bingo", "BINGO", "MARK THE NUMBERS THAT ARE CALLED")
	Shapes.prepare(self)
	for i in 4:
		var sheet := Node2D.new()
		Shapes.prepare(sheet)
		sheet.draw.connect(_draw_ticket.bind(i))
		add_child(sheet)
		_sheets.append(sheet)
	_build_lobby()
	get_viewport().size_changed.connect(_all_changed)
	restart()


func _build_lobby() -> void:
	_lobby.add_theme_constant_override("separation", 14)
	_lobby.process_mode = Node.PROCESS_MODE_PAUSABLE
	_choice("tambola", "Game", [["Bingo", false], ["Tambola", true]])
	_choice("here", "Tickets on this device", [["1", 1], ["2", 2], ["3", 3], ["4", 4], ["None", 0]])
	_choice("pace", "Numbers come", [["Slowly", 0], ["Normal", 1], ["Fast", 2]])
	var gap := Control.new()
	gap.custom_minimum_size.y = 24
	_lobby.add_child(gap)
	_start.pressed.connect(start)
	_lobby.add_child(_start)
	hud.add_child(_lobby)
	hud.move_child(_lobby, 0)


func _choice(setting: String, title: String, options: Array) -> void:
	_lobby.add_child(Ui.label(title, 30, 0.8))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_groups[setting] = []
	for option in options:
		var button := Ui.button(option[0], Ui.Kind.OUTLINE)
		button.custom_minimum_size = Vector2((664.0 - 12.0 * (options.size() - 1)) / options.size(), Ui.TOUCH)
		button.add_theme_font_size_override("font_size", 32)
		button.set_meta("value", option[1])
		button.pressed.connect(func() -> void:
			set(setting, option[1])
			hud.play("tap")
			_show_choices())
		row.add_child(button)
		_groups[setting].append(button)
	_lobby.add_child(row)


func _show_choices() -> void:
	for setting: String in _groups:
		for button: Button in _groups[setting]:
			Ui.style(button, Ui.Kind.PLAIN if button.get_meta("value") == get(setting) else Ui.Kind.OUTLINE)
	var words := "You against %d computer tickets" % RIVALS
	if here == 0:
		words = "Only calls numbers, for paper tickets"
	elif here > 1:
		words = "One ticket each, around the device"
	hud.show_hint(words, 999.0)


## Back to choosing, with everything as it was last time.
func restart() -> void:
	phase = Phase.LOBBY
	tickets.clear()
	called.clear()
	claims.clear()
	_plans.clear()
	_forgot.clear()
	_cursor = Vector2i(-1, -1)
	hud.score("Ready?")
	_lobby.show()
	_show_choices()
	_start.grab_focus(true)
	_all_changed()


func start() -> void:
	if phase != Phase.LOBBY:
		return
	phase = Phase.PLAY
	_lobby.hide()
	var top := 90 if tambola else 75
	_bag.assign(range(1, top + 1))
	for i in range(top - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var kept := _bag[i]
		_bag[i] = _bag[j]
		_bag[j] = kept
	points.clear()
	for i in here + (RIVALS if here == 1 else 0):
		tickets.append(Ticket.housie(rng) if tambola else Ticket.bingo(rng))
		points.append(0)
	wait = 1.6
	hud.play("open")
	hud.score("")
	var words := "Five in a line wins"
	if here == 0:
		words = "Tap for the next number"
		wait = 0.0
	elif tambola:
		words = "Five marks, each row, then all of them"
	hud.show_hint(words, 9.0 if here > 0 else 999.0)
	_all_changed()


## How sharp the computer's eyes are: 0 at first, towards 1 as you win.
func skill() -> float:
	return 1.0 - exp(-Save.best("bingo") / 8.0)


func call_next() -> void:
	if phase != Phase.PLAY:
		return
	if _bag.is_empty():
		_finish()
		return
	var number: int = _bag.pop_back()
	called.append(number)
	wait = PACE[pace] * (0.72 if tambola else 1.0)
	hud.score("%d called" % called.size())
	hud.play("good", 0.9 + (called.size() % 2) * 0.1)
	_pop = 1.0
	for i in range(here, tickets.size()):
		if tickets[i].find(number).x >= 0:
			if rng.randf() < lerpf(0.25 if tambola else 0.5, 0.05, skill()):
				_forgot.append([called.size() + rng.randi_range(4, 12), i, number])
			else:
				_plans.append([rng.randf_range(0.8, wait * 0.9), i, number])
	for late in _forgot.duplicate():
		if late[0] <= called.size():
			_forgot.erase(late)
			_plans.append([rng.randf_range(0.8, wait * 0.9), late[1], late[2]])
	_all_changed()


## Marks a number on a ticket if it has been called. A press on another does nothing.
func mark(ticket: int, cell: Vector2i) -> bool:
	if phase != Phase.PLAY or ticket >= tickets.size() or tickets[ticket].marked.has(cell):
		return false
	var number := tickets[ticket].number(cell)
	if number <= 0:
		return false
	if number not in called:
		if ticket < here:
			hud.play("bad", 1.3)
			hud.show_hint("%d has not been called" % number, 2.0)
		return false
	tickets[ticket].marked[cell] = true
	if ticket < here:
		hud.play("tap", 1.0 + tickets[ticket].marked.size() * 0.02)
		hud.buzz()
		_sheets[ticket].queue_redraw()
	_changed = true
	for prize in tickets[ticket].earned():
		_claim(prize, ticket, cell)
	return true


## The first to earn a prize gets it, and so does anyone who earns it before the
## next number: quick fingers must not decide.
func _claim(prize: String, ticket: int, cell: Vector2i) -> void:
	if not claims.has(prize):
		claims[prize] = {"call": called.size(), "who": []}
	var claim: Dictionary = claims[prize]
	if claim.call != called.size() or ticket in claim.who:
		return
	claim.who.append(ticket)
	points[ticket] += WORTH[prize]
	var mine := ticket < here
	hud.play("great" if mine else "bad", 1.0)
	if mine:
		hud.burst(_cell_on_screen(ticket, cell), Ui.ACCENT, 26)
		hud.buzz(40)
	var what: String = {"Bingo": "Bingo", "Five": "First five", "House": "Full house"}.get(prize, prize + " row")
	hud.show_hint("%s: %s" % [what, name_of(ticket)], 4.0)
	if prize in ["Bingo", "House"]:
		wait = minf(wait, 2.2)
	for sheet in _sheets:
		sheet.queue_redraw()


func name_of(ticket: int) -> String:
	if here == 1:
		return "you" if ticket == 0 else "computer %d" % ticket
	return Seats.NAMES[ticket]


func advance(delta: float) -> void:
	if phase != Phase.PLAY:
		return
	if _pop > 0.0:
		_pop = maxf(0.0, _pop - delta * 4.0)
		_changed = true
	if here == 0:
		return
	for i in range(_plans.size() - 1, -1, -1):
		_plans[i][0] -= delta
		if _plans[i][0] <= 0.0:
			var plan: Array = _plans.pop_at(i)
			mark(plan[1], tickets[plan[1]].find(plan[2]))
	wait -= delta
	if wait <= 0.0:
		if claims.has("Bingo") or claims.has("House"):
			_finish()
		else:
			call_next()


func _finish() -> void:
	phase = Phase.OVER
	_all_changed()
	if here == 0:
		hud.finish_match("All numbers called", "")
		return
	var most: int = points.max()
	var best := range(tickets.size()).filter(func(i: int) -> bool: return points[i] == most)
	var detail := "%d points" % most if tambola else "After %d numbers" % called.size()
	if here == 1:
		var won := 0 in best
		if won:
			Save.submit("bingo", Save.best("bingo") + 1)
			hud.finish_match("You win" if best.size() == 1 else "You share the win", detail)
		else:
			hud.finish_match("Computer %d wins" % best[0], detail, true)
		return
	var names := " and ".join(best.map(func(i: int) -> String: return Seats.NAMES[i]))
	hud.finish_match("%s win%s" % [names, "s" if best.size() == 1 else ""], detail)


func _all_changed() -> void:
	_changed = true
	for sheet in _sheets:
		sheet.queue_redraw()


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	if _changed:
		_changed = false
		refresh()


func refresh() -> void:
	if phase == Phase.LOBBY:
		var size := _lobby.get_combined_minimum_size()
		_lobby.position = hud.area().get_center() - size / 2.0
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if phase != Phase.PLAY:
		return
	if event is InputEventScreenTouch and event.pressed:
		if here == 0:
			call_next()
			return
		for i in here:
			var spot: Vector2 = _place(i).affine_inverse() * event.position
			var size := _cell(i)
			var cell := Vector2i((spot / size).floor())
			if Rect2(Vector2.ZERO, size * Vector2(tickets[i].columns(), tickets[i].cells.size())).has_point(spot):
				mark(i, cell)
				return
	elif event.is_action_pressed("ui_accept"):
		if here == 0:
			call_next()
		elif _cursor.x >= 0:
			mark(0, _cursor)
	elif event is InputEventKey and event.pressed and here > 0:
		var by := Vector2i(
			int(event.is_action("ui_right")) - int(event.is_action("ui_left")),
			int(event.is_action("ui_down")) - int(event.is_action("ui_up")))
		if by != Vector2i.ZERO:
			var far := Vector2i(tickets[0].columns(), tickets[0].cells.size())
			_cursor = Vector2i.ZERO if _cursor.x < 0 else Vector2i(posmod(_cursor.x + by.x, far.x), posmod(_cursor.y + by.y, far.y))
			_sheets[0].queue_redraw()


# --- Where things are -------------------------------------------------------

## The size of a cell on a ticket.
func _cell(_ticket: int) -> Vector2:
	if tambola:
		return Vector2(664.0 / 9.0, 112.0 if here == 1 else 100.0 if here == 2 else 52.0)
	if here == 1:
		return Vector2(132.8, 104.0)
	return Vector2(132.8, 70.0) if here == 2 else Vector2(65.2, 70.0)


## Height of the line above a ticket.
func _head() -> float:
	return 38.0


## Takes a ticket's own place, first cell at zero, to the screen. Tickets above
## are turned to face the people sitting there.
func _place(ticket: int) -> Transform2D:
	var field := hud.fit(FIELD)
	var by := field.size.x / FIELD.x
	var size := _cell(ticket) * (Vector2(9, 3) if tambola else Vector2(5, 5))
	var corner := Vector2(0, FIELD.y - size.y)
	var above := false
	if here == 1:
		corner.y = 340.0 if tambola else 268.0
	elif here == 2:
		above = ticket == 1
	elif tambola:
		above = ticket >= 2
		if ticket % 2 == 0:
			corner.y -= size.y + _head() + 14.0
	else:
		# Clockwise from the bottom left, as everywhere in the app.
		above = ticket in [1, 2]
		corner.x = 338.0 if ticket in [2, 3] else 0.0
		if above:
			corner.x = 338.0 - corner.x
		if here == 3 and ticket == 1:
			corner.x = 169.0
		elif here == 3 and ticket == 2:
			above = false
			corner.x = 338.0
	var whole := Transform2D(0.0, Vector2(by, by), 0.0, field.position)
	if above:
		whole = whole * Transform2D(PI, FIELD)
	return whole * Transform2D(0.0, corner)


func _cell_on_screen(ticket: int, cell: Vector2i) -> Vector2:
	return _place(ticket) * ((Vector2(cell) + Vector2(0.5, 0.5)) * _cell(ticket))


# --- Drawing ----------------------------------------------------------------

func _draw_ticket(i: int) -> void:
	if phase == Phase.LOBBY or i >= here:
		return
	var canvas := _sheets[i]
	var ticket := tickets[i]
	var size := _cell(i)
	canvas.draw_set_transform_matrix(_place(i))
	if tambola:
		if here > 1:
			Seats.mark(canvas, i, Vector2(18, -20), 13.0)
			_write(canvas, Vector2(100, -11), "%d point%s" % [points[i], "" if points[i] == 1 else "s"], 26, Color.WHITE)
		for p in 5:
			var got: bool = claims.has(PRIZES[p]) and i in claims[PRIZES[p]].who
			var open := not claims.has(PRIZES[p])
			if got:
				Shapes.bar(canvas, Rect2(208 + p * 92, -37, 88, 34), 12.0, Ui.ACCENT)
			_write(canvas, Vector2(252 + p * 92, -11), PRIZES[p], 26, Color.BLACK if got else Color.WHITE if open else Ui.DIM)
	else:
		for column in 5:
			_write(canvas, Vector2((column + 0.5) * size.x, -8), LETTERS[column], 32, Color(1, 1, 1, 0.75))
	var font := 44 if size.x > 100.0 or size.y > 90.0 else 32
	for row in ticket.cells.size():
		for column in ticket.columns():
			var cell := Vector2i(column, row)
			var number := ticket.number(cell)
			var box := Rect2(Vector2(cell) * size, size).grow(-3.0)
			if number == 0:
				Shapes.disc(canvas, box.get_center(), 5.0, Ui.DIM)
				continue
			var done := ticket.marked.has(cell)
			var late := not done and number in called and called.size() - called.find(number) > LATE
			Shapes.bar(canvas, box, 12.0, Ui.ACCENT if done else Color.WHITE)
			if not done:
				Shapes.bar(canvas, box.grow(-7.0 if late else -3.0), 9.0, Color.BLACK)
			if number == Ticket.FREE:
				Seats.mark(canvas, i, box.get_center(), minf(box.size.y, box.size.x) * 0.28, Color.BLACK, Ui.ACCENT)
			else:
				_write(canvas, box.get_center() + Vector2(0, font * 0.36), str(number), font, Color.BLACK if done else Color.WHITE)
			if i == 0 and cell == _cursor:
				canvas.draw_rect(box.grow(-9.0), Color.BLACK if done else Color.WHITE, false, 4.0)


func _draw() -> void:
	if phase == Phase.LOBBY:
		return
	var field := hud.fit(FIELD)
	var by := field.size.x / FIELD.x
	var base := Transform2D(0.0, Vector2(by, by), 0.0, field.position)
	draw_set_transform_matrix(base)
	if here == 0:
		_draw_caller(base)
	elif here == 1:
		_ball(base * Transform2D(0.0, Vector2(112, 112)), 100.0)
		_recent(Vector2(292, 112), 38.0, 5)
		_draw_rivals()
	else:
		var middle := _middle()
		_ball(base * Transform2D(0.0, Vector2(150, middle)), 74.0)
		_ball(base * Transform2D(PI, Vector2(514, middle)), 74.0)
	draw_set_transform(Vector2.ZERO)


## Between the tickets above and below.
func _middle() -> float:
	return FIELD.y / 2.0


## The number just called, big.
func _ball(where: Transform2D, radius: float) -> void:
	draw_set_transform_matrix(where)
	if called.is_empty():
		Shapes.ring(self, Vector2.ZERO, radius, 0.05, Ui.DIM)
	else:
		Shapes.disc(self, Vector2.ZERO, radius * (1.0 + _pop * 0.12), Color.WHITE)
		var number := called[-1]
		if not tambola:
			_write(self, Vector2(0, -radius * 0.45), LETTERS[floori((number - 1) / 15.0)], 36, Color.BLACK)
		_write(self, Vector2(0, radius * (0.34 if tambola else 0.46)), str(number), 104 if radius > 90.0 else 80, Color.BLACK)
		if tambola and here > 1:
			# Seen from both sides, 69 and 98 need a line below.
			draw_line(Vector2(-34, 42), Vector2(34, 42), Color.BLACK, 6.0)
	var field := hud.fit(FIELD)
	var by := field.size.x / FIELD.x
	draw_set_transform_matrix(Transform2D(0.0, Vector2(by, by), 0.0, field.position))


## The ones before it, for whoever looked away.
func _recent(at: Vector2, radius: float, count: int) -> void:
	for i in count:
		var spot := at + Vector2(i * radius * 2.15, 0)
		Shapes.ring(self, spot, radius, 0.1, Color.WHITE if i + 2 <= called.size() else Ui.DIM)
		if i + 2 <= called.size():
			_write(self, spot + Vector2(0, 13), str(called[-i - 2]), 36, Color.WHITE)


func _draw_rivals() -> void:
	for r in RIVALS:
		var ticket := tickets[1 + r]
		var middle := 166.0 + r * 332.0
		var top := FIELD.y - 122.0 if not tambola else FIELD.y - 170.0
		_write(self, Vector2(middle, top - 16.0), "Computer %d" % (r + 1), 28, Color.WHITE)
		var step := 22.0
		for row in ticket.cells.size():
			for column in ticket.columns():
				if ticket.cells[row][column] == 0:
					continue
				var spot := Vector2(middle + (column - (ticket.columns() - 1) / 2.0) * step, top + 12.0 + row * step)
				if ticket.marked.has(Vector2i(column, row)):
					Shapes.disc(self, spot, 9.0, Color.WHITE)
				else:
					Shapes.ring(self, spot, 8.0, 0.25, Ui.DIM)
		if tambola:
			_write(self, Vector2(middle, top + 108.0), "%d point%s" % [points[1 + r], "" if points[1 + r] == 1 else "s"], 28, Color.WHITE)


## Only the caller: the number, and all that have been called.
func _draw_caller(base: Transform2D) -> void:
	_ball(base * Transform2D(0.0, Vector2(332, 150)), 140.0)
	var top := 90 if tambola else 75
	var wide := 10 if tambola else 15
	var step := Vector2(664.0 / 10.0, 72.0)
	if not tambola:
		step.y = 82.0
		wide = 10
	for number in range(1, top + 1):
		var spot := Vector2(((number - 1) % wide + 0.5) * step.x, 350.0 + floorf((number - 1) / float(wide)) * step.y)
		var gone := number in called
		if gone:
			Shapes.disc(self, spot, 30.0, Ui.ACCENT if number == called[-1] else Color.WHITE)
		_write(self, spot + Vector2(0, 11), str(number), 32, Color.BLACK if gone else Color(0.55, 0.55, 0.55))


func _write(canvas: CanvasItem, at: Vector2, text: String, size: int, color: Color) -> void:
	canvas.draw_string(ThemeDB.fallback_font, at - Vector2(150, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 300, size, color)
