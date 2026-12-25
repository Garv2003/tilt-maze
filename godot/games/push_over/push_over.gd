extends Node3D
## Push Over: two marbles on a shrinking disc. A fast hit sends the other one
## flying, but a charge that misses carries you over the edge yourself.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Tilt := preload("res://shared/tilt.gd")
const Duel := preload("res://shared/duel.gd")

const RADIUS := 0.58
const DISC := 3.9
const LEAST := 0.3  # too small for two, so every round ends
const STILL := 5.0  # seconds before the disc starts to shrink
const SHRINK := 0.16  # units per second after that
const PUSH := 5.5
const DRAG := 0.8
const BOUNCE := 0.7
const EXTRA := 0.3  # how much more the faster marble gives
const POP := 1.7  # every touch throws both apart at least this fast
const START := 1.5
const LIP := 0.12  # how far the middle of a marble may hang over
const REST := 1.1  # seconds to watch the fall

var rng := RandomNumberGenerator.new()
var over := false
var disc := DISC
var clock := 0.0
var rest := 0.0
## Side 0 is you, or the player below. {at, vel, high, fell}
var marbles: Array[Dictionary] = []

var hud := Hud.new()
var duel := Duel.new()
var _tilt := Tilt.new()
var _smooth := Vector2.ZERO
var _camera := Camera3D.new()
var _nodes: Array[Node3D] = []
var _marks: Array[MeshInstance3D] = []
var _floor := MeshInstance3D.new()
var _rim := MeshInstance3D.new()
var _seen: Array[Dictionary] = []  # what the rival saw, oldest first
var _mood := 0.0  # seconds until the rival changes its mind
var _keen := 1.0
var _wary := false
var _drift := 0.0
var _warned := false
var _knocked := 9.0  # seconds since the marbles last met


func _ready() -> void:
	add_child(_tilt)
	hud.setup(self, "push_over", "PUSH OVER", "")
	duel.setup(self, hud, 5)
	Ui.light_scene(self)
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.fov = 40.0
	_camera.position = Vector3(0, 12.2, 5.6)
	add_child(_camera)
	_camera.look_at(Vector3(0, 0, 0.1))

	_floor.mesh = CylinderMesh.new()
	_floor.mesh.top_radius = 1.0
	_floor.mesh.bottom_radius = 0.9
	_floor.mesh.height = 0.6
	_floor.mesh.radial_segments = 64
	_floor.material_override = Ui.paint(Color(0.2, 0.2, 0.2))
	_floor.position.y = -0.3
	add_child(_floor)
	_rim.mesh = TorusMesh.new()
	_rim.mesh.inner_radius = 0.965
	_rim.mesh.outer_radius = 1.0
	_rim.mesh.rings = 64
	_rim.mesh.ring_segments = 6
	_rim.material_override = Ui.paint(Color.WHITE)
	add_child(_rim)

	for side in 2:
		var ball := Ui.ball(RADIUS, Ui.paint(Ui.ACCENT if side == 0 else Color.WHITE))
		add_child(ball)
		_nodes.append(ball)
		# Bands show the rolling; one against two tells the marbles apart.
		for turn in side + 1:
			var band := MeshInstance3D.new()
			band.mesh = TorusMesh.new()
			band.mesh.inner_radius = RADIUS - 0.09
			band.mesh.outer_radius = RADIUS + 0.02
			band.mesh.rings = 24
			band.mesh.ring_segments = 6
			band.material_override = Ui.paint(Color.BLACK)
			band.rotation.x = PI / 2.0 * turn
			ball.add_child(band)
		var mark := MeshInstance3D.new()
		mark.mesh = TorusMesh.new()
		mark.mesh.inner_radius = RADIUS + 0.12
		mark.mesh.outer_radius = RADIUS + 0.22
		mark.mesh.rings = 32 if side == 0 else 4
		mark.mesh.ring_segments = 6
		mark.material_override = ball.material_override
		add_child(mark)
		_marks.append(mark)
	restart()


func restart() -> void:
	over = false
	duel.begin("STEER TO KNOCK THEM OFF")
	_deal()
	refresh()


func _deal() -> void:
	marbles.clear()
	for side in 2:
		marbles.append({"at": Vector2(0, START if side == 0 else -START), "vel": Vector2.ZERO, "high": 0.0, "fell": false})
		_nodes[side].basis = Basis.IDENTITY
	disc = DISC
	clock = 0.0
	rest = 0.0
	_warned = false
	_seen.clear()
	_mood = 0.0
	_smooth = Vector2.ZERO
	_tilt.calibrate()


## Pushes are directions up to length 1. Alone, the rival makes the second.
func advance(delta: float, first: Vector2, second := Vector2.ZERO) -> void:
	if over:
		return
	if rest > 0.0:
		rest -= delta
		for marble in marbles:
			marble.at += marble.vel * delta
			if marble.fell:
				marble.high -= (REST - rest) * 16.0 * delta
			else:
				marble.vel *= exp(-6.0 * delta)
		if rest <= 0.0:
			if duel.done():
				over = true
				duel.finish()
			else:
				_deal()
		return
	clock += delta
	disc = maxf(DISC - maxf(0.0, clock - STILL) * SHRINK, LEAST)
	if clock > STILL and not _warned:
		_warned = true
		hud.play("tick", 0.6)
	var pushes := [first.limit_length(), second.limit_length() if duel.two else _rival(delta)]
	for side in 2:
		var marble := marbles[side]
		marble.vel = (marble.vel + pushes[side] * PUSH * delta) * exp(-DRAG * delta)
		marble.at += marble.vel * delta
	_collide()
	_knocked += delta
	if not duel.two and _knocked > 0.8 and room(0) < 0.3:
		# Against the first rivals the rim holds you back a little, so only a
		# real hit or a wild charge sends you over.
		var way: Vector2 = marbles[0].at.normalized()
		var outward: float = maxf(0.0, marbles[0].vel.dot(way))
		marbles[0].vel -= way * outward * (1.0 - exp(-7.0 * pow(1.0 - duel.skill(), 3.0) * delta))
	var out: float = marbles[0].at.length() - marbles[1].at.length()
	var worst := int(out < 0.0) if out != 0.0 else rng.randi() % 2
	if marbles[worst].at.length() > disc + LIP:
		_fall(worst)


func _collide() -> void:
	var gap: Vector2 = marbles[1].at - marbles[0].at
	if gap.length() >= RADIUS * 2.0:
		return
	var way := gap.normalized() if gap != Vector2.ZERO else Vector2.RIGHT
	var middle: Vector2 = (marbles[0].at + marbles[1].at) / 2.0
	marbles[0].at = middle - way * RADIUS
	marbles[1].at = middle + way * RADIUS
	var closing: float = (marbles[0].vel - marbles[1].vel).dot(way)
	if closing <= 0.0:
		return
	# The faster one hits harder than plain physics says, so a run-up pays.
	var mine := maxf(0.0, marbles[0].vel.dot(way)) + 0.2
	var theirs := maxf(0.0, -marbles[1].vel.dot(way)) + 0.2
	var share := mine / (mine + theirs)
	var kick := way * maxf(closing * (1.0 + BOUNCE) / 2.0, closing / 2.0 + POP)
	marbles[0].vel -= kick * lerpf(1.0 + EXTRA, 1.0 - EXTRA, share)
	marbles[1].vel += kick * lerpf(1.0 - EXTRA, 1.0 + EXTRA, share)
	_knocked = 0.0
	hud.play("hit" if closing > 1.5 else "tap", 0.7 + closing * 0.1)
	if closing > 1.5:
		hud.buzz(int(closing * 6.0))
		hud.shake(closing * 1.6)
		hud.burst(_camera.unproject_position(Vector3(middle.x, 0.6, middle.y)), Color.WHITE, int(closing * 3.0))


func _fall(side: int) -> void:
	marbles[side].fell = true
	marbles[side].vel = marbles[side].vel.limit_length(4.0) + marbles[side].at.normalized()
	rest = REST
	duel.point(1 - side)
	hud.play("bad" if side == 0 and not duel.two else "great", 1.0)
	hud.buzz(35)


## Room left before the edge if this marble braked now; negative is too late.
func room(side: int, power := 1.0) -> float:
	var vel: Vector2 = marbles[side].vel
	return disc - (marbles[side].at + vel * vel.length() / (2.0 * PUSH * power + DRAG * vel.length())).length()


## The way to step aside when a marble comes charging, or zero if none does.
func sidestep(side: int, foe: Vector2, vel: Vector2) -> Vector2:
	var me: Vector2 = marbles[side].at
	var to := foe - me
	var way := to.normalized()
	var speed := -vel.dot(way)
	if speed < 1.5 or speed < marbles[side].vel.dot(way) + 0.3 or to.length() > 3.0 or to.length() < RADIUS * 2.0:
		return Vector2.ZERO
	var across := way.orthogonal()
	return across * signf((marbles[side].vel * 2.0 - me).dot(across) + 0.01)


## The rival sees late, wavers, and early on forgets how slippery it is.
func _rival(delta: float) -> Vector2:
	var skill := duel.skill()
	_seen.append({"at": marbles[0].at, "vel": marbles[0].vel})
	if _seen.size() > int(lerpf(0.42, 0.16, skill) * 60.0):
		_seen.pop_front()
	_mood -= delta
	if _mood <= 0.0:
		_mood = rng.randf_range(0.7, 1.6)
		_drift = rng.randfn(0.0, lerpf(0.5, 0.1, skill))
		# Charging, or only creeping along.
		_keen = 1.0 if rng.randf() < lerpf(0.5, 0.95, skill) else 0.25
		_wary = rng.randf() < skill
	if clock < lerpf(0.9, 0.35, skill):
		return Vector2.ZERO
	var me: Vector2 = marbles[1].at
	var strength := lerpf(0.75, 1.0, skill)
	var foe: Vector2 = _seen[0].at + _seen[0].vel * lerpf(0.0, 0.25, skill)
	var aside := sidestep(1, foe, _seen[0].vel) if _wary else Vector2.ZERO
	if aside != Vector2.ZERO:
		return aside * strength
	if room(1, strength) < lerpf(-0.45, 0.25, skill):
		return -(me + marbles[1].vel * 0.4).normalized() * strength
	# A good rival takes the middle first and strikes outwards from there.
	if _wary and me.length() > foe.length() - 0.5:
		return (-me * 3.0 - marbles[1].vel * 1.5).limit_length() * strength
	return (foe - me).normalized().rotated(_drift) * strength * _keen


func _process(delta: float) -> void:
	var dt := minf(delta, 0.033)
	if duel.two:
		advance(dt, duel.stick(0), duel.stick(1))
	else:
		_smooth += (_tilt.value - _smooth) * minf(1.0, dt * 16.0)
		advance(dt, _smooth)
	for side in 2:
		var by: Vector2 = marbles[side].vel * dt / RADIUS
		if by.length() > 0.0001:
			_nodes[side].basis = Basis(Vector3(by.y, 0, -by.x).normalized(), by.length()) * _nodes[side].basis.orthonormalized()
	refresh()


func refresh() -> void:
	_floor.scale = Vector3(disc, 1, disc)
	_rim.scale = Vector3(disc, 1, disc)
	for side in 2:
		var marble := marbles[side]
		_nodes[side].position = Vector3(marble.at.x, RADIUS + marble.high, marble.at.y)
		_marks[side].visible = not marble.fell
		_marks[side].position = Vector3(marble.at.x, 0.03, marble.at.y)
