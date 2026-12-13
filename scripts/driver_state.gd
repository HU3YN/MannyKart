class_name DriverState
extends RefCounted
## Read-only snapshot of one kart, taken once per rendered frame.
##
## Kart builds a fresh DriverState at the end of Kart._update_transform (after
## the physics step and the kart body's springs have run) and hands it to the
## kart's DriverRig, if it has one. Get the latest one with
## Kart.get_driver_state(). Writing any property is refused with an error:
## the snapshot is a copy, so changing it could never steer the kart anyway.
##
## Frames: "kart" means the road-aligned chassis frame (Kart node: -Z forward,
## +X right, +Y up). "body" means the rendered kart body (Kart.model), which
## also carries the drift slide, lean, squash and spin-out on top of that.
## Angles are radians. Sides: +1 = right, -1 = left, 0 = none.

# --- identity
var kart_name: String: get = _get_kart_name, set = _ro
var is_player: bool: get = _get_is_player, set = _ro
## Engine.get_process_frames() when this snapshot was taken.
var frame: int: get = _get_frame, set = _ro
## Seconds since the last snapshot (0 on the first frame or while placed on the grid).
var dt: float: get = _get_dt, set = _ro

# --- where and which way
## Kart origin in world space (on the road surface under the kart).
var position: Vector3: get = _get_position, set = _ro
## Road-aligned chassis transform in world space (Kart.global_transform).
var kart_transform: Transform3D: get = _get_kart_transform, set = _ro
## Rendered body transform in world space (KartModel.global_transform),
## including drift slide, roll, pitch, suspension, squash and spin-out.
var body_transform: Transform3D: get = _get_body_transform, set = _ro
## World transform of the seat anchor (KartModel.seat_anchor). Parent a driver here.
var seat_transform: Transform3D: get = _get_seat_transform, set = _ro
## World heading yaw: 0 = facing -Z, positive = turned left (Godot's rotation.y sense).
var yaw: float: get = _get_yaw, set = _ro
## Extra yaw of the rendered body over the chassis (drift slide + spin-out), radians.
var body_yaw: float: get = _get_body_yaw, set = _ro
## Rendered body roll (rotation.z of the body), radians. Lean out of turns, kerb rumble, wall knocks.
var roll: float: get = _get_roll, set = _ro
## Rendered body pitch (rotation.x of the body), radians. Squat on throttle, dive on brakes, boost kick.
var pitch: float: get = _get_pitch, set = _ro
## Ground normal the kart is aligned to.
var ground_up: Vector3: get = _get_ground_up, set = _ro

# --- steering and speed
## Steering input the body animation uses, -1 (left) .. +1 (right). 0 during a spin-out.
var steer_input: float: get = _get_steer_input, set = _ro
## Front wheel steer angle (KartModel.steer_fl.rotation.y), radians, positive = wheels turned left.
var steering_angle: float: get = _get_steering_angle, set = _ro
## Steering wheel turn (KartModel.steering_wheel.rotation.y), radians, positive = turned left.
var steering_wheel_angle: float: get = _get_steering_wheel_angle, set = _ro
## Forward speed along the heading, m/s (negative when reversing).
var speed: float: get = _get_speed, set = _ro
## World velocity, m/s.
var velocity: Vector3: get = _get_velocity, set = _ro
## Current top speed (Kart.top_speed()), m/s.
var top_speed: float: get = _get_top_speed, set = _ro
## abs(speed) / base top speed, 0..~1.4.
var speed_ratio: float: get = _get_speed_ratio, set = _ro
## Signed angle from the nose to the direction of travel on the ground plane,
## radians. Positive = sliding to the right. 0 below 1 m/s.
var slip_angle: float: get = _get_slip_angle, set = _ro
var grounded: bool: get = _get_grounded, set = _ro
var offroad: bool: get = _get_offroad, set = _ro

# --- drift
var drift_active: bool: get = _get_drift_active, set = _ro
## +1 drifting right, -1 drifting left, 0 not drifting.
var drift_direction: float: get = _get_drift_direction, set = _ro
## Mini-turbo spark tier: 0 none, 1 green, 2 pink, 3 gold.
var drift_tier: int: get = _get_drift_tier, set = _ro
## Seconds of drift charge built so far.
var drift_charge: float: get = _get_drift_charge, set = _ro
## True from the drift hop take-off until the hop lands.
var hop_active: bool: get = _get_hop_active, set = _ro
## True on the frame the drift hop took off.
var hopped: bool: get = _get_hopped, set = _ro

# --- boost
var boost_active: bool: get = _get_boost_active, set = _ro
## 0 = mini-turbo / boost pad, 1 = item boost (Turbo Jelly / Mega Jelly).
var boost_kind: int: get = _get_boost_kind, set = _ro
## Seconds of boost left.
var boost_time: float: get = _get_boost_time, set = _ro

# --- impacts and spin-outs
## True while the kart is spinning out after a hit.
var spinout_active: bool: get = _get_spinout_active, set = _ro
## Seconds of spin-out left.
var spinout_time: float: get = _get_spinout_time, set = _ro
## True on the frame a new spin-out started.
var spinout_started: bool: get = _get_spinout_started, set = _ro
## Visual spin of the body during a spin-out, radians.
var spin_angle: float: get = _get_spin_angle, set = _ro
## True after a spin-out while the kart blinks and can't be hit again.
var recovering: bool: get = _get_recovering, set = _ro
var shield_active: bool: get = _get_shield_active, set = _ro
## Wall hit strength since the last frame, m/s into the wall (0 = no hit).
var wall_impact: float: get = _get_wall_impact, set = _ro
## Side of that wall: +1 right, -1 left, 0 none.
var wall_side: float: get = _get_wall_side, set = _ro
## Touch-down speed if the kart landed since the last frame, m/s (0 = no landing).
var landing_speed: float: get = _get_landing_speed, set = _ro

# --- race
var held_item: String: get = _get_held_item, set = _ro
var place: int: get = _get_place, set = _ro
var lap: int: get = _get_lap, set = _ro
var finished: bool: get = _get_finished, set = _ro
## True before the start and whenever the race holds karts still.
var frozen: bool: get = _get_frozen, set = _ro
## True when the kart body is drawn (false during the post-hit blink).
var body_visible: bool: get = _get_body_visible, set = _ro


var _kart_name := ""
var _is_player := false
var _frame := 0
var _dt := 0.0
var _position := Vector3.ZERO
var _kart_transform := Transform3D.IDENTITY
var _body_transform := Transform3D.IDENTITY
var _seat_transform := Transform3D.IDENTITY
var _yaw := 0.0
var _body_yaw := 0.0
var _roll := 0.0
var _pitch := 0.0
var _ground_up := Vector3.UP
var _steer_input := 0.0
var _steering_angle := 0.0
var _steering_wheel_angle := 0.0
var _speed := 0.0
var _velocity := Vector3.ZERO
var _top_speed := 0.0
var _speed_ratio := 0.0
var _slip_angle := 0.0
var _grounded := true
var _offroad := false
var _drift_active := false
var _drift_direction := 0.0
var _drift_tier := 0
var _drift_charge := 0.0
var _hop_active := false
var _hopped := false
var _boost_active := false
var _boost_kind := 0
var _boost_time := 0.0
var _spinout_active := false
var _spinout_time := 0.0
var _spinout_started := false
var _spin_angle := 0.0
var _recovering := false
var _shield_active := false
var _wall_impact := 0.0
var _wall_side := 0.0
var _landing_speed := 0.0
var _held_item := ""
var _place := 1
var _lap := 0
var _finished := false
var _frozen := false
var _body_visible := true


func _ro(_v: Variant) -> void:
	push_error("DriverState is read-only: it is a per-frame copy of the kart's state")


## Reads a kart (k is a Kart; left untyped so this file does not pull Kart's
## dependencies into tools that only load KartModel). Pure: it only reads
## Kart / KartModel values and changes nothing.
## hop, land and bump are the one-frame events the kart consumes in the same
## frame (read just before it does). prev is the previous snapshot, or null.
static func capture(k, hop: bool, land: float, bump: float, prev: DriverState, dt_val: float) -> DriverState:
	var s := DriverState.new()
	s._kart_name = k.display_name
	s._is_player = k.is_player
	s._frame = Engine.get_process_frames()
	s._dt = dt_val
	var in_tree: bool = k.is_inside_tree()
	s._position = k.global_position if in_tree else k.position
	s._kart_transform = k.global_transform if in_tree else k.transform
	s._ground_up = k.ground_up
	var head: Vector3 = k.heading
	s._yaw = atan2(-head.x, -head.z)
	var m: KartModel = k.model
	if m != null:
		s._body_transform = m.global_transform if in_tree else k.transform * m.transform
		s._body_yaw = m.rotation.y
		s._roll = m.rotation.z
		s._pitch = m.rotation.x
		if m.seat_anchor != null:
			s._seat_transform = m.seat_anchor.global_transform if in_tree else s._body_transform * m.body_root.transform * m.seat_anchor.transform
		if m.steer_fl != null:
			s._steering_angle = m.steer_fl.rotation.y
		if m.steering_wheel != null:
			s._steering_wheel_angle = m.steering_wheel.rotation.y
		s._body_visible = m.visible
	else:
		s._body_transform = s._kart_transform
		s._seat_transform = s._kart_transform
	s._steer_input = k.in_steer if k.spin_time <= 0.0 else 0.0
	s._speed = k.fspeed
	s._velocity = k.vel
	s._top_speed = k.top_speed()
	s._speed_ratio = clampf(absf(float(k.fspeed)) / maxf(float(k.top_base), 1.0), 0.0, 1.4)
	var hd: Vector3 = k.heading
	var gu: Vector3 = k.ground_up
	var v: Vector3 = k.vel
	var fwd := (hd - gu * hd.dot(gu)).normalized()
	var right := fwd.cross(gu).normalized()
	var vf := v.dot(fwd)
	var vr := v.dot(right)
	s._slip_angle = atan2(vr, vf) if Vector2(vf, vr).length() > 1.0 else 0.0
	s._grounded = k.grounded
	s._offroad = k.offroad
	s._drift_active = k.drifting
	s._drift_direction = k.drift_dir if k.drifting else 0.0
	s._drift_tier = k.drift_tier
	s._drift_charge = k.drift_charge
	s._hop_active = k.hop_pending
	s._hopped = hop
	s._boost_active = k.boost_time > 0.0
	s._boost_kind = k.boost_kind
	s._boost_time = k.boost_time
	s._spinout_active = k.spin_time > 0.0
	s._spinout_time = maxf(float(k.spin_time), 0.0)
	s._spinout_started = s._spinout_active and (prev == null or not prev._spinout_active or k.spin_time > prev._spinout_time + 0.05)
	s._spin_angle = k.spin_angle
	s._recovering = k.hit_guard > 0.0 and k.spin_time <= 0.0
	s._shield_active = k.shield_time > 0.0
	s._wall_impact = absf(bump)
	s._wall_side = -signf(bump)
	s._landing_speed = land
	s._held_item = k.item
	s._place = k.place
	s._lap = k.lap
	s._finished = k.finished
	s._frozen = k.frozen
	return s


## A parked-kart snapshot for karts shown outside a race (menus, lineups,
## tools/char_shot.gd): only speed and steering are set.
static func showroom(m: KartModel, speed_val: float, steer_val: float, dt_val: float) -> DriverState:
	var s := DriverState.new()
	s._kart_name = m.racer_name
	s._frame = Engine.get_process_frames()
	s._dt = dt_val
	var in_tree := m.is_inside_tree()
	s._body_transform = m.global_transform if in_tree else m.transform
	s._kart_transform = s._body_transform
	s._position = s._body_transform.origin
	if m.seat_anchor != null:
		s._seat_transform = m.seat_anchor.global_transform if in_tree else m.transform * m.body_root.transform * m.seat_anchor.transform
	if m.steer_fl != null:
		s._steering_angle = m.steer_fl.rotation.y
	if m.steering_wheel != null:
		s._steering_wheel_angle = m.steering_wheel.rotation.y
	s._steer_input = steer_val
	s._speed = speed_val
	s._speed_ratio = clampf(absf(speed_val) / 28.0, 0.0, 1.4)
	s._frozen = true
	s._body_visible = m.visible
	return s


func _to_string() -> String:
	return "DriverState(%s spd %.1f yaw %.2f roll %.2f steer %.2f drift %s/%+d slip %.2f boost %s spin %s)" % [
		_kart_name, _speed, _yaw, _roll, _steering_angle, _drift_active, int(_drift_direction), _slip_angle, _boost_active, _spinout_active]


func _get_kart_name() -> String: return _kart_name
func _get_is_player() -> bool: return _is_player
func _get_frame() -> int: return _frame
func _get_dt() -> float: return _dt
func _get_position() -> Vector3: return _position
func _get_kart_transform() -> Transform3D: return _kart_transform
func _get_body_transform() -> Transform3D: return _body_transform
func _get_seat_transform() -> Transform3D: return _seat_transform
func _get_yaw() -> float: return _yaw
func _get_body_yaw() -> float: return _body_yaw
func _get_roll() -> float: return _roll
func _get_pitch() -> float: return _pitch
func _get_ground_up() -> Vector3: return _ground_up
func _get_steer_input() -> float: return _steer_input
func _get_steering_angle() -> float: return _steering_angle
func _get_steering_wheel_angle() -> float: return _steering_wheel_angle
func _get_speed() -> float: return _speed
func _get_velocity() -> Vector3: return _velocity
func _get_top_speed() -> float: return _top_speed
func _get_speed_ratio() -> float: return _speed_ratio
func _get_slip_angle() -> float: return _slip_angle
func _get_grounded() -> bool: return _grounded
func _get_offroad() -> bool: return _offroad
func _get_drift_active() -> bool: return _drift_active
func _get_drift_direction() -> float: return _drift_direction
func _get_drift_tier() -> int: return _drift_tier
func _get_drift_charge() -> float: return _drift_charge
func _get_hop_active() -> bool: return _hop_active
func _get_hopped() -> bool: return _hopped
func _get_boost_active() -> bool: return _boost_active
func _get_boost_kind() -> int: return _boost_kind
func _get_boost_time() -> float: return _boost_time
func _get_spinout_active() -> bool: return _spinout_active
func _get_spinout_time() -> float: return _spinout_time
func _get_spinout_started() -> bool: return _spinout_started
func _get_spin_angle() -> float: return _spin_angle
func _get_recovering() -> bool: return _recovering
func _get_shield_active() -> bool: return _shield_active
func _get_wall_impact() -> float: return _wall_impact
func _get_wall_side() -> float: return _wall_side
func _get_landing_speed() -> float: return _landing_speed
func _get_held_item() -> String: return _held_item
func _get_place() -> int: return _place
func _get_lap() -> int: return _lap
func _get_finished() -> bool: return _finished
func _get_frozen() -> bool: return _frozen
func _get_body_visible() -> bool: return _body_visible
