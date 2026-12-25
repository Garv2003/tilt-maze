extends SceneTree
## Plays games with their bots and saves pictures. Needs a real display:
##   godot --path godot --position -4000,0 -s tests/shot.gd -- --out=C:/some/dir sinkhole
## Each game gives one strip: start, 3 s, 10 s, 25 s of play, and the end panel.
## Add --thumbs to also save the menu picture into the game's folder.

const Kit := preload("res://tests/kit.gd")
const Registry := preload("res://games/registry.gd")
const Ui := preload("res://shared/ui.gd")
const Save := preload("res://shared/save.gd")
const TIMES := [0.0, 3.0, 10.0, 25.0, 120.0]


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	Save.path = "user://shot_%d.cfg" % OS.get_process_id()
	var out := "user://"
	var thumbs := false
	var ids: Array[String] = []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg == "--thumbs":
			thumbs = true
		else:
			ids.append(arg)
	if ids.is_empty():
		ids = Registry.ids()
	var t := Kit.new()
	t.tree = self
	for id in ids:
		await _strip(t, id, out, thumbs)
	DirAccess.remove_absolute(Save.path)
	quit()


func _strip(t: Kit, id: String, out: String, thumbs: bool) -> void:
	Ui.ACCENT = Registry.GROUPS[Registry.entry(id)[2]][0]
	var game := t.open(id, 5)
	var bot: RefCounted = load(Registry.test_path(id)).new()
	var strip: Image
	var played := 0.0
	for i in TIMES.size():
		while played < TIMES[i] and not game.hud.is_open():
			bot.step(game)
			played += Kit.DT
		game.refresh()
		await create_timer(0.25).timeout
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.convert(Image.FORMAT_RGB8)
		if strip == null:
			strip = Image.create((image.get_width() + 6) * TIMES.size(), image.get_height(), false, Image.FORMAT_RGB8)
			strip.fill(Color.BLUE)
		strip.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i(i * (image.get_width() + 6), 0))
		if thumbs and i <= 1 and not game.hud.is_open():
			_save_thumb(game, image, id)
		if game.hud.is_open():
			break
	# A game can pose for its menu picture when its first seconds say little.
	if thumbs and bot.has_method("pose"):
		game.free()
		game = t.open(id, 5)
		bot.pose(game)
		game.refresh()
		await create_timer(0.25).timeout
		await RenderingServer.frame_post_draw
		_save_thumb(game, root.get_texture().get_image(), id)
	strip.save_png(out.path_join(id + ".png"))
	print("saved ", id, " after ", snappedf(played, 0.1), "s")
	game.free()


## The middle of the picture, small, into the game's folder.
func _save_thumb(game: Node, image: Image, id: String) -> void:
	var room: Rect2 = game.hud.area()
	var side := minf(room.size.x, room.size.y)
	var scale := float(image.get_width()) / root.get_visible_rect().size.x
	var crop := Rect2i(Rect2((room.get_center() - Vector2(side, side) / 2.0) * scale, Vector2(side, side) * scale))
	var thumb := image.get_region(crop)
	thumb.convert(Image.FORMAT_RGB8)
	thumb.resize(188, 188, Image.INTERPOLATE_LANCZOS)
	thumb.save_png(ProjectSettings.globalize_path(Registry.thumb_path(id)))
