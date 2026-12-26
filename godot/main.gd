extends Node
## Shows the menu, opens one game at a time, and keeps the window sensible on
## phones, tablets and desktops.

const Menu := preload("res://menu.gd")
const Splash := preload("res://shared/splash.gd")
const Quality := preload("res://shared/quality.gd")
const Ui := preload("res://shared/ui.gd")
const Sfx := preload("res://shared/sfx.gd")
const Settings := preload("res://shared/settings.gd")
const Registry := preload("res://games/registry.gd")

const BASE := Vector2i(720, 1280)
const WIDE := Vector2i(960, 1280)  # play area used in landscape windows

var _menu := Menu.new()
var _quality := Quality.new()
var _game: Node
var _curtain := CanvasLayer.new()
var _sheet := ColorRect.new()


func _ready() -> void:
	_add_keys()
	add_child(_quality)
	get_tree().root.size_changed.connect(_fit_window)
	_fit_window()
	_menu.chosen.connect(open_game)
	add_child(_menu)
	_curtain.layer = 10
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.hide()
	_curtain.add_child(_sheet)
	add_child(_curtain)
	if Settings.effects:
		var splash := Splash.new()
		add_child(splash)
		splash.fly.call_deferred(_menu.mark)


## WASD works wherever the arrow keys do.
func _add_keys() -> void:
	for pair in [["ui_left", KEY_A], ["ui_right", KEY_D], ["ui_up", KEY_W], ["ui_down", KEY_S]]:
		var key := InputEventKey.new()
		key.physical_keycode = pair[1]
		InputMap.action_add_event(pair[0], key)


## Tall screens are filled. In a wide window a game keeps a centred portrait
## board with black sides, while the menu uses the full width.
func _fit_window() -> void:
	var root := get_tree().root
	var wide := root.size.x > root.size.y * 0.8
	root.content_scale_size = WIDE if wide else BASE
	root.content_scale_aspect = (
		Window.CONTENT_SCALE_ASPECT_KEEP if wide and _game != null
		else Window.CONTENT_SCALE_ASPECT_EXPAND
	)


func open_game(id: String) -> void:
	if _game != null:
		return
	var group: Array = Registry.GROUPS[Registry.entry(id)[2]]
	Ui.ACCENT = group[0]
	Sfx.key = group[1]
	_menu.hide()
	_menu.process_mode = Node.PROCESS_MODE_DISABLED
	_game = load(Registry.script_path(id)).new()
	_fit_window()
	_game.exit_requested.connect(close_game)
	add_child(_game)
	_quality.set_playing(true, Registry.calm(id))
	_lift_curtain()


## The tray's colour covers the screen and lifts away to show the game.
func _lift_curtain() -> void:
	if not Settings.effects:
		return
	var view := get_viewport().get_visible_rect().size
	_sheet.color = Ui.ACCENT
	_sheet.position = Vector2.ZERO
	_sheet.size = view
	_sheet.show()
	var move := create_tween().set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	move.tween_property(_sheet, "position:y", -view.y, 0.3)
	move.tween_callback(_sheet.hide)


func close_game() -> void:
	if _game == null:
		return
	get_tree().paused = false
	_game.queue_free()
	_game = null
	_quality.set_playing(false)
	_fit_window()
	_menu.process_mode = Node.PROCESS_MODE_INHERIT
	Sfx.key = 0
	_menu.refresh()
	_menu.show()


func _back() -> void:
	if _game != null:
		_game.hud.go_back()
	elif not _menu.close_settings():
		get_tree().quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_back()


func _unhandled_input(event: InputEvent) -> void:
	if _game == null and event.is_action_pressed("ui_cancel"):
		_menu.close_settings()
