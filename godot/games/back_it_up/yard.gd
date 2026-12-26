extends RefCounted
## Makes a yard for each level: a truck is driven out of the bay, and where it
## ends up is where the player starts. So one sweep always fits.

const Rig := preload("res://games/back_it_up/rig.gd")

const HALF := Vector2(5.0, 7.6)
const STEP := 0.05

var bay := Vector2.ZERO  # where the axle of the trailer has to stop
var turn := 0.0  # way the bay opens
var wide := 1.9
var start := Rig.new()
var blocks: Array[Dictionary] = []  # {at, turn, size, kind}: kind 0 a crate, 1 a parked trailer
var path: Array[Vector4] = []  # from the start to the bay: axle and both angles


func make(day: int, job := 1) -> void:
	# Every trailer is a little harder than the one before.
	var level := day if day > 1 or job == 1 else job
	level += (job - 1) / 2 if day > 1 else 0
	var rng := RandomNumberGenerator.new()
	rng.seed = day * 7919 + job * 131 + 5
	var hard := clampf((level - 1) / 16.0, 0.0, 1.0)
	wide = lerpf(2.1, 1.7, hard)
	for go in 800:
		if _try(rng, level, hard):
			break
	_fill(rng, level, hard)


func _try(rng: RandomNumberGenerator, level: int, hard: float) -> bool:
	var tilt := 0.0 if level < 3 else rng.randf_range(-1.0, 1.0) * lerpf(0.25, 1.0, hard)
	turn = PI / 2.0 + tilt
	bay = Vector2(0.0 if level == 1 else rng.randf_range(-1.0, 1.0) * lerpf(1.6, 3.0, hard), -5.2 + absf(tilt) * 0.8)
	var rig := Rig.new()
	rig.truck = turn
	rig.trailer = turn
	rig.hitch = bay + Vector2.from_angle(turn) * Rig.TAIL
	path = [Vector4(bay.x, bay.y, turn, turn)]
	# Straight out, one bend or two, and straight again to line up.
	var bend := 0.0 if level == 1 else rng.randf_range(0.16, lerpf(0.26, 0.42, hard)) * (1.0 if rng.randf() < 0.5 else -1.0)
	var second := -bend * rng.randf_range(0.5, 1.0) if level > 4 and rng.randf() < 0.6 else 0.0
	var parts := [[1.6, 0.0], [rng.randf_range(2.0, 3.6), bend], [rng.randf_range(1.8, 3.4), second], [rng.randf_range(1.0, 2.2), 0.0]]
	var inside := HALF - Vector2(0.7, 0.7)
	for part in parts:
		var gone := 0.0
		while gone < part[0]:
			rig.wheels = move_toward(rig.wheels, part[1], 0.03)
			rig.roll(STEP)
			gone += STEP
			var axle := rig.axle()
			path.append(Vector4(axle.x, axle.y, rig.trailer, rig.truck))
			for spot in rig.spots():
				if absf(spot.x) > inside.x or spot.y > inside.y:
					return false
	rig.wheels = 0.0
	start = rig
	path.reverse()
	return absf(wrapf(rig.truck - PI / 2.0, -PI, PI)) < 1.3 and absf(rig.fold()) < 0.6


## Neighbours beside the bay, and crates near the way in but not on it.
func _fill(rng: RandomNumberGenerator, level: int, hard: float) -> void:
	blocks.clear()
	var out := Vector2.from_angle(turn)
	var side := out.orthogonal()
	var swept := PackedVector2Array()
	var rig := Rig.new()
	for i in range(0, path.size(), 4):
		rig.trailer = path[i].z
		rig.truck = path[i].w
		rig.hitch = Vector2(path[i].x, path[i].y) + Vector2.from_angle(rig.trailer) * Rig.TAIL
		swept.append_array(rig.spots())
	if level > 1:
		for way in [-1.0, 1.0]:
			var block := {"at": bay + side * way * (wide / 2.0 + 0.7) + out * 0.55, "turn": turn, "size": Vector2(3.0, 1.0), "kind": 1}
			if _clear(block, swept, 0.7):
				blocks.append(block)
	var many := mini((level - 1) / 2, 7)
	for i in many:
		for go in 60:
			var near: Vector2 = swept[rng.randi() % swept.size()]
			var size := Vector2(0.85, 0.85) if rng.randf() < 0.6 else Vector2(3.0, 1.0)
			var block := {"at": near + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(1.2, 3.2), "turn": rng.randf() * PI, "size": size, "kind": 0 if size.x < 1.0 else 1}
			if absf(block.at.x) > HALF.x - 0.7 or absf(block.at.y) > HALF.y - 0.7:
				continue
			if _clear(block, swept, lerpf(1.2, 0.92, hard)) and _apart(block):
				blocks.append(block)
				break


func _clear(block: Dictionary, swept: PackedVector2Array, room: float) -> bool:
	for spot in swept:
		if gap(block, spot) < room:
			return false
	return true


func _apart(block: Dictionary) -> bool:
	for other in blocks:
		if other.at.distance_to(block.at) < (other.size.x + block.size.x) / 2.0 + 0.2:
			return false
	return true


## How far a place is from the side of a block.
static func gap(block: Dictionary, spot: Vector2) -> float:
	var inside: Vector2 = (spot - block.at).rotated(-block.turn).abs() - block.size / 2.0
	return inside.max(Vector2.ZERO).length()
