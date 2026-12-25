extends Node
## Home screen: lists the games, opens one, and comes back to the list.
## A game is any node with an `exit_requested` signal.

const Ui := preload("res://shared/ui.gd")

const GAMES := [
	{
		"title": "TILT MAZE",
		"note": "2D  /  LEAN THE PHONE",
		"script": preload("res://games/maze/maze.gd"),
	},
	{
		"title": "BLOCK DROP",
		"note": "3D  /  TAP TO DROP",
		"script": preload("res://games/stack/stack.gd"),
	},
]

var _menu: CanvasLayer
var _game: Node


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

	for i in GAMES.size():
		var button := Ui.button(GAMES[i].title)
		button.pressed.connect(open_game.bind(i))
		list.add_child(button)
		list.add_child(Ui.label(GAMES[i].note, 22, 0.55))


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
	_menu.show()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _game != null:
			close_game()
		else:
			get_tree().quit()
