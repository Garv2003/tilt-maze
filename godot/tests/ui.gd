extends SceneTree
## Checks the home screen and pop-ups in the running app: buttons big enough to
## hit and named for screen readers, focus kept inside pop-ups, and what Escape
## or Android back does. Needs a window; --out= also saves pictures.
##   godot --path godot -s tests/ui.gd -- --out=C:/some/dir

var out := ""
var bad := 0


func _init() -> void:
	go()


func say(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	bad += int(not ok)


func shot(name: String) -> void:
	await create_timer(0.5).timeout
	if out == "":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/ui_" + name + ".png")


func key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await process_frame
	await process_frame


func small(node: Node, found: Array) -> Array:
	if node is Button and node.is_visible_in_tree():
		if node.size.y < 95.0 or node.size.x < 95.0:
			found.append("%s %s" % [node.accessibility_name if node.text == "" else node.text, node.size])
		if node.text == "" and node.accessibility_name == "":
			found.append("no name")
	for child in node.get_children():
		small(child, found)
	return found


func go() -> void:
	await process_frame
	for arg in OS.get_cmdline_user_args():
		out = arg.trim_prefix("--out=")
	load("res://shared/save.gd").path = "user://ui_test.cfg"
	load("res://shared/save.gd").submit("two_step", 31)
	var settings = load("res://shared/settings.gd")
	settings.load_once()
	settings.last_game = "two_step"
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	OS.low_processor_usage_mode = false
	root.size = Vector2i(405, 900)
	await create_timer(0.8).timeout
	await shot("home")
	main._menu._go_to("Cards")
	await shot("jump")
	say(main._menu._now == "Cards", "a tab leads to its tray")
	main._menu._scroll.scroll_vertical = 0
	say(small(main._menu, []).is_empty(), "home buttons big enough and named %s" % [small(main._menu, [])])
	main._menu._open_settings()
	await shot("settings")
	say(small(main._menu._settings, []).is_empty(), "settings buttons %s" % [small(main._menu._settings, [])])
	for i in 12:
		await key(KEY_TAB)
		await process_frame
	say(main._menu._settings.is_ancestor_of(root.gui_get_focus_owner()), "Tab stays inside settings")
	await key(KEY_ESCAPE)
	say(main._menu._settings == null, "Escape closes settings")
	say(root.gui_get_focus_owner() == main._menu._options, "focus goes back to Settings")
	root.size = Vector2i(1280, 720)
	await shot("wide")
	root.size = Vector2i(405, 720)
	main.open_game("two_step")
	OS.low_processor_usage_mode = false
	await shot("game")
	say(small(main._game, []).is_empty(), "pause button %s" % [small(main._game, [])])
	await key(KEY_ESCAPE)
	say(main._game.hud.is_open() and paused, "Escape pauses")
	await shot("pause")
	say(small(main._game.hud._panel, []).is_empty(), "pause pop-up %s" % [small(main._game.hud._panel, [])])
	await key(KEY_ESCAPE)
	say(not main._game.hud.is_open() and not paused, "Escape again goes on playing")
	main._game.hud.finish(24)
	await create_timer(1.2).timeout
	await key(KEY_ESCAPE)
	await process_frame
	say(main._game == null, "Escape after the end leads to the menu")
	DirAccess.remove_absolute("user://ui_test.cfg")
	print("UI OK" if bad == 0 else "%d PROBLEMS" % bad)
	quit(mini(bad, 1))
