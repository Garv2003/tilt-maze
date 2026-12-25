extends RefCounted
## Marble physics, in cells and seconds. Same rules and tuning as the original
## Tilt Maze, so its 100 levels keep their feel and their par times.

const RADIUS := 0.33
const ACCEL := 26.0
const DAMPING := 1.7
const RESTITUTION := 0.32
const MAX_SPEED := 22.0
const SUBSTEPS := 4

var pos := Vector2.ZERO
var vel := Vector2.ZERO


## Advances one frame. Returns the hardest knock taken: near zero while rolling
## along a wall, large on a hit.
func step_frame(walls: Array[Rect2], tilt: Vector2, delta: float) -> float:
	var hardest := 0.0
	for i in SUBSTEPS:
		hardest = maxf(hardest, _step(walls, tilt, delta / SUBSTEPS))
	return hardest


func _step(walls: Array[Rect2], tilt: Vector2, dt: float) -> float:
	vel += tilt * ACCEL * dt
	vel *= maxf(0.0, 1.0 - DAMPING * dt)
	vel = vel.limit_length(MAX_SPEED)
	pos += vel * dt
	var before := vel
	for wall in walls:
		_collide(wall)
	return (vel - before).length()


## Pushes the marble out of a wall by the shortest way and bounces it.
func _collide(wall: Rect2) -> void:
	var away := pos - pos.clamp(wall.position, wall.end)
	var gap_sq := away.length_squared()
	if gap_sq >= RADIUS * RADIUS:
		return

	var normal: Vector2
	var depth: float
	if gap_sq > 1e-9:
		var gap := sqrt(gap_sq)
		normal = away / gap
		depth = RADIUS - gap
	else:
		# The centre is inside the wall, only possible after a huge step.
		var left := pos.x - wall.position.x
		var right := wall.end.x - pos.x
		var top := pos.y - wall.position.y
		var bottom := wall.end.y - pos.y
		var least := minf(minf(left, right), minf(top, bottom))
		depth = least + RADIUS
		if least == left:
			normal = Vector2.LEFT
		elif least == right:
			normal = Vector2.RIGHT
		elif least == top:
			normal = Vector2.UP
		else:
			normal = Vector2.DOWN

	pos += normal * depth
	var inward := vel.dot(normal)
	if inward < 0.0:
		vel -= normal * (1.0 + RESTITUTION) * inward
