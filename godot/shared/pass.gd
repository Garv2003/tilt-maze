extends Control
## Three to ten people passing one device: how many play, the cover screen
## between two people, secret votes, a turn clock, buttons, teams and points.
##
## In the game: make one, call setup() in _ready() after hud.setup(), lobby() in
## restart(), and advance(delta) in advance(). Connect `started`, then
##   hand(2, "Only you may look")   covers everything until player 3 holds the
##                                  button, then sends `opened`
##   say("Cat", "Draw this")        big words in the middle
##   offer("Ready?", [["Go", go]])  buttons at the bottom; room() is what is left
##   vote("Who?", voters, players)  asks each in secret, then sends `voted`
##   clock(20)                      sends `time_up`
##   score(2, 1), finish()
## While `covering` is true the game must neither draw nor say anything secret.
## The curtain hides it anyway, and clears the score line and the hint.
##
## Players count from 0 here and from 1 on the screen. In teams, odd numbers play
## even numbers, so nobody has to remember a side.

signal started
signal opened
signal voted(votes: Array[int])  ## who or what each voter chose, in voting order
signal time_up

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Save := preload("res://shared/save.gd")
const Shapes := preload("res://shared/shapes.gd")
const Marks := preload("res://shared/marks.gd")

const MOST := 10
const TEAMS := ["Odd numbers", "Even numbers"]
const HOLD := 0.7  # seconds to hold the button on a cover
const GUARD := 0.35  # presses this soon after new buttons are stray ones
const GAP := 14.0

var people := 4
var teams := false
var player := 0  # who has the device
var covering := false
var waiting := true  # in the lobby
var points: Array[int] = []  # per player, or per team
var choices: Array = []  # the buttons on show: [text or player, what to call]
var time_left := 0.0

var _hud: Hud
var _fewest := 3
var _teams_from := 0
var _steps := ""
var _age := 0.0
var _held := false
var _hold := 0.0
var _whole := 1.0  # length of the running clock
var _ballot := {}  # the vote going on: line, voters, choices, votes
var _curtain := ColorRect.new()
var _face := Face.new()
var _big := Ui.label("", 76)
var _small := Ui.label("", 36, 0.85)
var _line := Ui.label("", 34)
var _grid := GridContainer.new()
var _bar := ColorRect.new()
var _fill := ColorRect.new()


## The marks in the lobby and the large one on a cover.
class Face extends Control:
	var who: Array[int] = []
	var across := 1
	var numbers := false

	func _draw() -> void:
		if who.is_empty():
			return
		var rows := ceili(float(who.size()) / across)
		var cell := Vector2(size.x / across, size.y / rows)
		var r := minf(cell.x * (0.24 if numbers else 0.4), cell.y * 0.34)
		var font := get_theme_default_font()
		for i in who.size():
			var at := cell * (Vector2(i % across, i / across) + Vector2(0.5, 0.5))
			if numbers:
				at.x -= r * 0.8
				var tall := int(r * 1.5)
				draw_string(font, at + Vector2(r * 1.35, tall * 0.36), str(who[i] + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, tall)
			Marks.draw(self, who[i], at, r)


## `steps` tells the game in up to three short lines, shown in the lobby. With
## `teams_from` people or more they play as two teams; 0 is never.
func setup(hud: Hud, steps: String, fewest := 3, teams_from := 0) -> void:
	_hud = hud
	_steps = steps
	_fewest = fewest
	_teams_from = teams_from
	people = clampi(_remembered(), fewest, MOST)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_PAUSABLE
	hud.add_child(self)
	hud.move_child(self, 0)
	_curtain.color = Color.BLACK
	_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_curtain.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_curtain)
	Shapes.prepare(_face)
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for node in [_face, _big, _small, _line, _grid, _bar]:
		add_child(node)
	for node in [_big, _small, _line]:
		node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		node.clip_text = true  # or a label once narrow stays tall
	_grid.add_theme_constant_override("h_separation", int(GAP))
	_grid.add_theme_constant_override("v_separation", int(GAP))
	_bar.color = Ui.DIM
	_bar.add_child(_fill)
	_fill.color = Color.WHITE
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_arrange)


## Asks how many play. The last number is remembered for every party game.
func lobby() -> void:
	waiting = true
	covering = false
	_ballot = {}
	stop_clock()
	_curtain.show()
	_hud.message.text = "Who plays?"
	_hud.show_hint("")
	_show_people()


func _show_people() -> void:
	teams = _teams_from > 0 and people >= _teams_from
	_face.who.assign(range(people))
	if teams:
		_face.who.sort_custom(func(a: int, b: int) -> bool: return a % 2 < b % 2 if a % 2 != b % 2 else a < b)
	_face.across = ceili(people / 2.0) if teams or people > 5 else people
	_face.numbers = true
	_big.text = "%d people" % people
	_small.text = _steps
	offer("", [["-", change.bind(-1)], ["+", change.bind(1)], ["Start", start, Ui.Kind.ACCENT]], 3)
	_age = GUARD  # tapping + quickly is fine here


func change(by: int) -> void:
	var before := people
	people = clampi(people + by, _fewest, MOST)
	_hud.play("tick" if people != before else "bad", 0.8 + people * 0.06)
	_show_people()


func start() -> void:
	if not waiting:
		return
	waiting = false
	_remember()
	teams = _teams_from > 0 and people >= _teams_from
	points.resize(2 if teams else people)
	points.fill(0)
	_curtain.hide()
	_hud.message.text = ""
	say("")
	offer("", [])
	_hud.play("open")
	started.emit()


func _remembered() -> int:
	var file := ConfigFile.new()
	file.load(Save.path)
	return file.get_value("party", "people", 4)


func _remember() -> void:
	var file := ConfigFile.new()
	file.load(Save.path)
	file.set_value("party", "people", people)
	file.save(Save.path)


static func team_of(who: int) -> int:
	return who % 2


## Covers the screen until this person holds the button.
## With `also`, two people look together.
func hand(who: int, note := "Only you may look", also := -1) -> void:
	player = who
	covering = true
	stop_clock()
	_curtain.show()
	_hud.message.text = ""
	_hud.hint.text = ""
	_face.who.assign([who] if also < 0 else [who, also])
	_face.across = _face.who.size()
	_face.numbers = false
	_big.text = "Give it to\nplayer %d" % (who + 1) if also < 0 else "Players %d and %d\ncome here" % [who + 1, also + 1]
	_small.text = note
	_held = false
	_hold = 0.0
	offer("", [["Hold to open", Callable()]])
	var button: Button = _grid.get_child(0)
	button.button_down.connect(hold.bind(true))
	button.button_up.connect(hold.bind(false))
	var fill := ColorRect.new()
	fill.color = Ui.ACCENT
	fill.position = Vector2(24, 78)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(fill)
	_hud.play("whoosh", 0.8)


## The button on a cover, down or up. Holding, so that no stray tap opens it.
func hold(down: bool) -> void:
	_held = down and covering and _age >= GUARD


func _open() -> void:
	covering = false
	_curtain.hide()
	say("")
	offer("", [])
	_hud.play("open")
	_hud.buzz(15)
	if _ballot.is_empty():
		opened.emit()
	else:
		_ask_voter()


## Big words in the middle of the room, with a quiet line below and the mark of
## a player above. say("") clears them.
func say(big: String, small := "", who := -1) -> void:
	_big.text = big
	_small.text = small
	_face.who.assign([who] if who >= 0 else [])
	_face.across = 1
	_face.numbers = false
	_arrange()


## Buttons at the bottom under a line of text. Each choice is [text, or a player
## number for their mark, what to call, and a Ui.Kind if not an outline].
func offer(line: String, list: Array, columns := 1) -> void:
	choices = list
	_age = 0.0
	_line.text = line
	for old in _grid.get_children():
		_grid.remove_child(old)
		old.queue_free()
	_grid.columns = columns
	for i in list.size():
		var what: Variant = list[i][0]
		var button := Ui.button("" if what is int else what, list[i][2] if list[i].size() > 2 else Ui.Kind.OUTLINE)
		button.custom_minimum_size.x = 0
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(pick.bind(i))
		if what is int:
			var face := Face.new()
			face.who = [what]
			face.numbers = true
			face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			face.mouse_filter = Control.MOUSE_FILTER_IGNORE
			Shapes.prepare(face)
			button.add_child(face)
			button.accessibility_name = "Player %d" % (what + 1)
		_grid.add_child(button)
	_arrange()
	_focus()


## Presses a button. Presses right after it appeared are ignored.
func pick(index: int) -> void:
	if _age < GUARD or index >= choices.size() or not choices[index][1].is_valid():
		return
	_hud.play("tap")
	choices[index][1].call()


## The part of the screen above the buttons.
func room() -> Rect2:
	var all := _hud.area()
	return all.grow_individual(0, 0, 0, -_panel_height())


func _panel_height() -> float:
	var tall := 0.0
	if not choices.is_empty():
		tall = ceili(float(choices.size()) / _grid.columns) * (104.0 + GAP)
	return tall + _line_height()


func _line_height() -> float:
	if _line.text == "":
		return 0.0
	return _line.get_theme_font("font").get_multiline_string_size(
		_line.text, HORIZONTAL_ALIGNMENT_CENTER, _hud.area().size.x, 34).y + 18.0


func _arrange() -> void:
	if _hud == null or not is_inside_tree():
		return
	var all := _hud.area()
	var rest := room()
	_line.position = Vector2(all.position.x, rest.end.y + 8.0)
	_line.size = Vector2(all.size.x, _line_height())
	_grid.position = Vector2(all.position.x, rest.end.y + _line_height() + GAP)
	_grid.size = Vector2(all.size.x, 0)
	_bar.position = Vector2(all.position.x, all.position.y - 26.0)
	_bar.size = Vector2(all.size.x, 12.0)
	var middle := rest.get_center().y
	if waiting:
		_face.position = Vector2(rest.position.x, rest.position.y + 20.0)
		_face.size = Vector2(rest.size.x, 280.0)
		_big.position = Vector2(rest.position.x, rest.position.y + 320.0)
	else:
		_face.position = Vector2(rest.get_center().x - 120.0, middle - 290.0)
		_face.size = Vector2(240, 240)
		_big.position = Vector2(rest.position.x, middle - 40.0)
	_big.size = Vector2(rest.size.x, 200.0)
	_small.position = Vector2(rest.position.x, _big.position.y + 210.0)
	_small.size = Vector2(rest.size.x, 60.0 + 48.0 * _small.text.count("\n"))
	_face.queue_redraw()


## Asks every voter in secret. `options` are texts or player numbers; nobody is
## offered themselves.
func vote(line: String, voters: Array, options: Array) -> void:
	_ballot = {"line": line, "voters": voters, "options": options, "votes": [] as Array[int]}
	hand(voters[0], "Vote in secret")


func _ask_voter() -> void:
	var list := []
	for i in _ballot.options.size():
		var what: Variant = _ballot.options[i]
		if not (what is int and what == player):
			list.append([what, _cast.bind(what if what is int else i)])
	offer(_ballot.line, list, columns_for(list.size()))


## Few enough across to hit easily, enough to keep the rows few.
static func columns_for(count: int) -> int:
	return 5 if count > 6 else (3 if count > 4 else maxi(1, mini(count, 2 if count == 4 else 3)))


func _cast(what: int) -> void:
	var votes: Array[int] = _ballot.votes
	votes.append(what)
	if votes.size() < _ballot.voters.size():
		hand(_ballot.voters[votes.size()], "Vote in secret")
		return
	_ballot = {}
	offer("", [])
	voted.emit(votes)


## The option with strictly the most votes, or -1 for a tie.
static func most_voted(votes: Array[int]) -> int:
	var best := -1
	for what in votes:
		if best < 0 or votes.count(what) > votes.count(best):
			best = what
	for what in votes:
		if what != best and votes.count(what) == votes.count(best):
			return -1
	return best


func clock(seconds: float) -> void:
	_whole = seconds
	time_left = seconds
	_bar.show()
	_draw_clock()


func stop_clock() -> void:
	time_left = 0.0
	_bar.hide()


func _draw_clock() -> void:
	_fill.size = Vector2(_bar.size.x * clampf(time_left / _whole, 0.0, 1.0), 12.0)


func advance(delta: float) -> void:
	_age += delta
	if covering:
		_hold = minf(_hold + delta, HOLD) if _held else 0.0
		var button: Button = _grid.get_child(0)
		button.get_child(-1).size = Vector2((button.size.x - 48.0) * _hold / HOLD, 10.0)
		if _hold >= HOLD:
			_held = false
			_open()
		return
	if time_left > 0.0:
		var before := ceili(time_left)
		time_left -= delta
		_draw_clock()
		if time_left <= 0.0:
			stop_clock()
			time_up.emit()
		elif ceili(time_left) != before and time_left < 5.0:
			_hud.play("tick", 1.3)


## Points for a player, or for a team when playing in teams.
func score(who: int, by: int) -> void:
	points[who] += by


## Counts a match for the menu. finish() does it by itself.
func played() -> void:
	Save.submit(_hud.id, Save.best(_hud.id) + 1)


## Ends the match: the most points win and equals share it.
func finish(headline := "") -> void:
	stop_clock()
	var best: Array[int] = []
	for who in points.size():
		if points[who] == points.max():
			best.append(who)
	if headline == "":
		if best.size() == points.size():
			headline = "All equal"
		elif teams:
			headline = "%s win" % TEAMS[best[0]]
		else:
			headline = "Player%s %s win%s" % ["s" if best.size() > 1 else "", (" and " if best.size() == 2 else ", ").join(best.map(func(who: int) -> String: return str(who + 1))), "s" if best.size() == 1 else ""]
	var lines := PackedStringArray()
	for who in points.size():
		lines.append("%s: %d" % [TEAMS[who] if teams else str(who + 1), points[who]])
	# At most five to a line, never broken between a player and the points.
	var rows := PackedStringArray()
	for from in range(0, lines.size(), 5):
		rows.append("    ".join(lines.slice(from, from + 5)))
	played()
	_hud.finish_match(headline, "Points\n" + "\n".join(rows))


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_held = false
	elif what == NOTIFICATION_UNPAUSED:
		_focus.call_deferred()


## Ready for the arrow keys and Enter, with the outline hidden until then.
func _focus() -> void:
	if is_inside_tree() and _grid.get_child_count() > 0 and not _hud.is_open():
		_grid.get_child(0).grab_focus(true)

