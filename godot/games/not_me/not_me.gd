extends Node2D
## Not Me: a fizzing parcel goes round the table. Holding it earns points, but
## nobody knows when it pops, and then what you earned this time is gone.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Seats := preload("res://shared/seats.gd")
const Shapes := preload("res://shared/shapes.gd")

const PARCELS := 7
const FLIGHT := 0.4  # seconds in the air, when nobody earns
const EARN := 0.5  # seconds for one point
const SHORTEST := 3.5
const LONGEST := 15.0
const REST := 1.8

enum { FLY, HOLD, POPPED, LOBBY }

var rng := RandomNumberGenerator.new()
var phase := LOBBY
var parcel := 0
var holder := 0
var earned := 0  # by the holder, not safe yet
var fuse := 0.0

var hud := Hud.new()
var seats := Seats.new()

var _clock := 0.0  # in this phase
var _from := Vector2.ZERO
var _patience := 0.0  # how long a computer means to hold
var _burned := 0.0  # seconds this parcel has fizzed
var _time := 0.0


func _ready() -> void:
	hud.setup(self, "not_me", "NOT ME", "")
	Shapes.prepare(self)
	seats.setup(hud)
	seats.started.connect(_begin)
	seats.pressed.connect(_pass_on)
	restart()


func restart() -> void:
	phase = LOBBY
	parcel = 0
	seats.lobby()


func _begin() -> void:
	holder = rng.randi_range(0, 3)
	hud.show_hint("Hold it to earn. Tap to pass it on", 7.0)
	_new_parcel()


func _new_parcel() -> void:
	parcel += 1
	hud.message.text = "%d of %d" % [parcel, PARCELS]
	fuse = rng.randf_range(SHORTEST, LONGEST)
	_burned = 0.0
	_throw(seats.field().get_center())


func _throw(from: Vector2) -> void:
	phase = FLY
	_clock = 0.0
	_from = from
	earned = 0


## The longer it has fizzed, the sooner a computer lets go. Good ones know the
## odds, poor ones hold on far too long now and then.
func _plan() -> void:
	var worry := clampf(_burned / LONGEST, 0.0, 1.0)
	var skill := seats.skill()
	_patience = lerpf(2.3, 0.7, worry) * rng.randf_range(lerpf(0.4, 0.8, skill), lerpf(2.2, 1.2, skill))


func _pass_on(seat: int) -> void:
	if phase != HOLD or seat != holder:
		return
	seats.score(seat, earned)
	seats.badge(seat, "")
	seats.light(seat, false)
	hud.play("whoosh", 1.0 + minf(_burned * 0.04, 0.5))
	var from := _at_corner(seat)
	holder = Seats.next_seat(seat)
	_throw(from)


func advance(delta: float) -> void:
	_time += delta
	if phase == LOBBY:
		return
	_clock += delta
	match phase:
		FLY:
			if _clock >= FLIGHT:
				phase = HOLD
				_clock = 0.0
				_plan()
				seats.light(holder)
				seats.badge(holder, "+0")
				hud.play("tap")
		HOLD:
			_burned += delta
			var now := int(_clock / EARN)
			if now > earned:
				earned = now
				seats.badge(holder, "+%d" % earned)
				hud.play("tick", 1.0 + minf(earned * 0.08, 0.8))
			if _burned >= fuse:
				_pop()
			elif not seats.human[holder] and _clock >= _patience:
				seats.act(holder, true)
		POPPED:
			if _clock >= REST:
				seats.out[holder] = false
				seats.badge(holder, "")
				if parcel >= PARCELS:
					phase = LOBBY
					seats.finish()
				else:
					_new_parcel()
	for seat in Seats.COUNT:
		seats.act(seat, false)


func _pop() -> void:
	phase = POPPED
	_clock = 0.0
	seats.light(holder, false)
	seats.out[holder] = true
	seats.badge(holder, "Pop!")
	hud.play("hit")
	hud.shake(14)
	hud.buzz(60)
	hud.burst(_at_corner(holder), Ui.ACCENT, 30)
	if earned > 0:
		hud.show_hint("%s loses %d" % [Seats.NAMES[holder], earned], REST)


## Where the parcel lies in front of a corner.
func _at_corner(seat: int) -> Vector2:
	return seats.corner(seat).lerp(seats.field().get_center(), 0.42)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	queue_redraw()


func _draw() -> void:
	if phase == LOBBY or phase == POPPED:
		return
	var at := _at_corner(holder)
	var size := 62.0
	if phase == FLY:
		var part := _clock / FLIGHT
		at = _from.lerp(at, part)
		size *= 1.0 + sin(part * PI) * 0.45
	else:
		# It always trembles alike, so it gives nothing away.
		at += Vector2(sin(_time * 47.0), cos(_time * 39.0)) * 4.0
	Shapes.tile(self, at, size * 2.0, 0.16, Color.WHITE)
	draw_rect(Rect2(at.x - 9, at.y - size, 18, size * 2.0), Color.BLACK)
	draw_rect(Rect2(at.x - size, at.y - 9, size * 2.0, 18), Color.BLACK)
	var top := at + Vector2(0, -size)
	draw_line(top, top + Vector2(14, -26), Color.WHITE, 7.0)
	for i in 7:
		var way := Vector2.from_angle(i * TAU / 7.0 + _time * 9.0)
		draw_line(top + Vector2(14, -30) + way * 8.0, top + Vector2(14, -30) + way * (18.0 + 8.0 * sin(_time * 31.0 + i * 2.0)), Ui.ACCENT, 6.0)
