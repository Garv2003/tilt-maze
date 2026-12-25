extends Node
## Home screen: lists the games, opens one, and comes back to the list.
## A game is any node with an `exit_requested` signal.

const Ui := preload("res://shared/ui.gd")

const Save := preload("res://shared/save.gd")

## `id` is the name scores are saved under; `best` is how the score reads.
const GAMES := [
	{
		"id": "maze", "title": "TILT MAZE", "note": "2D / TILT PUZZLE", "best": "LEVEL %d",
		"script": preload("res://games/maze/maze.gd"),
	},
	{
		"id": "stack", "title": "BLOCK DROP", "note": "3D / STACKING", "best": "BEST %d",
		"script": preload("res://games/stack/stack.gd"),
	},
	{
		"id": "sinkhole", "title": "SINKHOLE", "note": "2D / TILT ARCADE", "best": "BEST %d",
		"script": preload("res://games/sinkhole/sinkhole.gd"),
	},
	{
		"id": "downdraft", "title": "DOWNDRAFT", "note": "3D / STEERING", "best": "BEST %d",
		"script": preload("res://games/downdraft/downdraft.gd"),
	},
	{
		"id": "overunder", "title": "OVERUNDER", "note": "2D / ONE TAP", "best": "BEST %d",
		"script": preload("res://games/overunder/overunder.gd"),
	},
	{
		"id": "all_white", "title": "ALL WHITE", "note": "2D / LOGIC", "best": "BOARD %d",
		"script": preload("res://games/all_white/all_white.gd"),
	},
]

var _menu: CanvasLayer
var _game: Node
var _buttons: Array[Button] = []


func _ready() -> void:
	_menu = CanvasLayer.new()
	add_child(_menu)

	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu.add_child(centre)

	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 28)
	centre.add_child(list)

	list.add_child(Ui.label("MONOBOX", 84))
	list.add_child(Ui.label("A BOX OF SMALL GAMES", 24, 0.55))
	var gap := Control.new()
	gap.custom_minimum_size.y = 60
	list.add_child(gap)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 24)
	list.add_child(grid)
	for i in GAMES.size():
		var button := Ui.button("")
		button.custom_minimum_size = Vector2(312, 200)
		button.add_theme_font_size_override("font_size", 28)
		button.pressed.connect(open_game.bind(i))
		grid.add_child(button)
		_buttons.append(button)
	_show_scores()


func _show_scores() -> void:
	for i in GAMES.size():
		var top := Save.best(GAMES[i].id)
		var line: String = GAMES[i].best % top if top > 0 else "NEW"
		_buttons[i].text = "%s\n%s\n%s" % [GAMES[i].title, GAMES[i].note, line]


func open_game(index: int) -> void:
	if _game != null:
		return
	_menu.hide()
	_game = GAMES[index].script.new()
	_game.exit_requested.connect(close_game)
	add_child(_game)


func close_game() -> void:
	if _game == null:
		return
	_game.queue_free()
	_game = null
	_show_scores()
	_menu.show()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _game != null:
			close_game()
		else:
			get_tree().quit()
