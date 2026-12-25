extends RefCounted
## One maze level read from its text grid. Positions are in cells.

const HOLE_RADIUS := 0.34
const GOAL_RADIUS := 0.36
## The marble's centre must pass these to fall in or finish.
const FALL_DISTANCE := HOLE_RADIUS * 0.9
const WIN_DISTANCE := GOAL_RADIUS * 0.8

var id: String
var name: String
var par: float
var grid: Array
var size: Vector2i
var walls: Array[Rect2] = []
var holes: Array[Vector2] = []
var start: Vector2
var goal: Vector2


static func load_all() -> Array:
	var data: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://games/maze/levels.json")
	)
	return data.levels


func _init(source: Dictionary) -> void:
	id = source.id
	name = source.name
	par = source.par
	grid = source.grid
	size = Vector2i(grid[0].length(), grid.size())
	for y in size.y:
		for x in size.x:
			var centre := Vector2(x + 0.5, y + 0.5)
			match grid[y][x]:
				"O":
					holes.append(centre)
				"G":
					goal = centre
				"S":
					start = centre
	_merge_walls()


func fell(at: Vector2) -> bool:
	for hole in holes:
		if at.distance_to(hole) < FALL_DISTANCE:
			return true
	return false


func won(at: Vector2) -> bool:
	return at.distance_to(goal) < WIN_DISTANCE


## Joins wall cells into few rectangles, so there are no seams for the marble to
## catch on: rows first, then identical rows downwards.
func _merge_walls() -> void:
	for y in size.y:
		var x := 0
		while x < size.x:
			if grid[y][x] != "#":
				x += 1
				continue
			var from := x
			while x < size.x and grid[y][x] == "#":
				x += 1
			_add_run(Rect2(from, y, x - from, 1))


func _add_run(run: Rect2) -> void:
	for i in walls.size():
		var wall := walls[i]
		if (
			wall.position.x == run.position.x
			and wall.size.x == run.size.x
			and wall.end.y == run.position.y
		):
			walls[i].size.y += 1
			return
	walls.append(run)
