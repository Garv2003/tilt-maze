extends RefCounted
## Black and white controls used by every screen.

## The one colour, kept for the thing you control or chase.
const ACCENT := Color("ff5a36")
const DIM := Color(0.32, 0.32, 0.32)


static func label(text: String, size: int, alpha := 1.0) -> Label:
	var node := Label.new()
	node.text = text
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", Color(1, 1, 1, alpha))
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


static func button(text: String) -> Button:
	var node := Button.new()
	node.text = text
	node.custom_minimum_size = Vector2(420, 100)
	node.add_theme_font_size_override("font_size", 34)
	for state in ["normal", "hover", "pressed"]:
		node.add_theme_stylebox_override(state, box(Color.BLACK if state == "pressed" else Color.WHITE))
	var focus := box(Color.TRANSPARENT, ACCENT, 6)
	focus.draw_center = false
	node.add_theme_stylebox_override("focus", focus)
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_hover_pressed_color"]:
		node.add_theme_color_override(state, Color.BLACK)
	node.add_theme_color_override("font_pressed_color", Color.WHITE)
	return node


static func box(fill: Color, edge := Color.WHITE, width := 3, radius := 14) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(width)
	style.set_corner_radius_all(radius)
	return style


## A tap from a finger, the mouse, Space, Enter or a gamepad button.
static func is_tap(event: InputEvent) -> bool:
	if event is InputEventScreenTouch:
		return event.pressed
	return event.is_action_pressed("ui_accept")


## Space taken by notches: position is left and top, size is right and bottom.
static func insets(viewport: Viewport) -> Rect2:
	if not OS.has_feature("mobile"):
		return Rect2()
	var screen := Vector2(DisplayServer.window_get_size())
	var safe := Rect2(DisplayServer.get_display_safe_area())
	if screen.x <= 0.0 or not safe.has_area():
		return Rect2()
	var scale := viewport.get_visible_rect().size / screen
	var far := (screen - safe.end).max(Vector2.ZERO)
	return Rect2(safe.position * scale, far * scale)


## Unshaded paint, the cheapest kind, for flat black and white 3D.
static func paint(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material


## Lit paint: faces turned away from the light come out darker.
static func lit(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return material


## Black sky and one light without shadows, tuned so white stays below pure
## white and edges can be seen.
static func light_scene(root: Node3D) -> void:
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color.BLACK
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color.WHITE
	world.environment.ambient_light_energy = 0.1
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 70, 0)
	sun.light_energy = 0.45
	root.add_child(sun)


## A box mesh in one line.
static func block(size: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = BoxMesh.new()
	node.mesh.size = size
	node.material_override = material
	return node


static func ball(radius: float, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = SphereMesh.new()
	node.mesh.radius = radius
	node.mesh.height = radius * 2.0
	node.mesh.radial_segments = 24
	node.mesh.rings = 12
	node.material_override = material
	return node
