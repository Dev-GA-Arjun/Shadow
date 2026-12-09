class_name BuddyAnimationController
extends Node
## Controls Shadow's cat-like postures, gaits, and independent tail/ear/eye motion.

enum State {
	IDLE,
	BLINK,
	WALK,
	RUN,
	SIT,
	SLEEP,
	HAPPY,
	SURPRISED,
	CROUCH,
	PAW_REACH,
	PET,
}

signal state_changed(new_state: State, previous_state: State)
signal transient_state_finished(finished_state: State)

const BLINK_CLOSE_DURATION := 0.065
const BLINK_HOLD_DURATION := 0.045
const BLINK_OPEN_DURATION := 0.115
const BLINK_TOTAL_DURATION := BLINK_CLOSE_DURATION + BLINK_HOLD_DURATION + BLINK_OPEN_DURATION

const EYELID_TOP_SCALE := Vector2(0.32, 0.56)
const EYELID_BOTTOM_SCALE := Vector2(0.34, 0.28)
const SURPRISE_EYE_SCALE := Vector2(1.20, 1.20)

const BODY_STAND_POS := Vector2(0.0, -145.0)
const HEAD_STAND_POS := Vector2(-114.0, -52.0)
const FRONT_NEAR_BASE := Vector2(-88.0, 35.0)
const FRONT_FAR_BASE := Vector2(-64.0, 30.0)
const BACK_NEAR_BASE := Vector2(92.0, 33.0)
const BACK_FAR_BASE := Vector2(68.0, 28.0)
const PAW_CONTACT_LENGTH := 94.0
const PAW_MAX_EXTENSION := 72.0

@export var auto_blink_enabled: bool = true
@export var auto_blink_interval_min: float = 2.6
@export var auto_blink_interval_max: float = 5.2

var current_state: State = State.IDLE

var _body_pivot: Node2D
var _head_pivot: Node2D
var _ear_left: Sprite2D
var _ear_right: Sprite2D
var _front_leg_near: Sprite2D
var _front_leg_far: Sprite2D
var _back_leg_near: Sprite2D
var _back_leg_far: Sprite2D
var _tail_base: Node2D
var _tail_mid: Node2D
var _tail_tip: Node2D
var _eyes_root: Node2D
var _eye_left: Sprite2D
var _eye_right: Sprite2D
var _eyelid_left_top: Sprite2D
var _eyelid_right_top: Sprite2D
var _eyelid_left_bottom: Sprite2D
var _eyelid_right_bottom: Sprite2D

var _state_time: float = 0.0
var _movement_speed: float = 0.0
var _paw_reach_target: Vector2 = FRONT_NEAR_BASE + Vector2(-24.0, 72.0)
var _has_paw_reach_target: bool = false
var _tail_time: float = 0.0
var _ear_time: float = 0.0
var _pre_blink_state: State = State.IDLE

var _auto_blink_countdown: float = 3.0
var _auto_blink_elapsed: float = -1.0

var _ear_twitch_countdown: float = 2.4
var _ear_twitch_elapsed: float = -1.0
var _ear_twitch_side: int = 0 # 0 = left, 1 = right, 2 = both

var _tail_flick_countdown: float = 4.0
var _tail_flick_elapsed: float = -1.0

var _look_countdown: float = 3.5
var _look_target_rot: float = 0.0
var _look_current_rot: float = 0.0

var _gaze_dir: Vector2 = Vector2.ZERO
var _gaze_strength: float = 0.0
var _cur_eyes_offset: Vector2 = Vector2.ZERO

var _cur_blink: float = 0.0
var _cur_squint: float = 0.0
var _cur_eye_scale: float = 1.0

var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_reset_auto_blink_timer()
	_reset_ear_twitch_timer()
	_reset_tail_flick_timer()


func bind_rig(
	body_pivot: Node2D,
	head_pivot: Node2D,
	ear_left: Sprite2D,
	ear_right: Sprite2D,
	front_leg_near: Sprite2D,
	front_leg_far: Sprite2D,
	back_leg_near: Sprite2D,
	back_leg_far: Sprite2D,
	tail_base: Node2D,
	tail_mid: Node2D,
	tail_tip: Node2D,
	eyes_root: Node2D,
	eye_left: Sprite2D,
	eye_right: Sprite2D,
	eyelid_left_top: Sprite2D,
	eyelid_right_top: Sprite2D,
	eyelid_left_bottom: Sprite2D,
	eyelid_right_bottom: Sprite2D
) -> void:
	_body_pivot = body_pivot
	_head_pivot = head_pivot
	_ear_left = ear_left
	_ear_right = ear_right
	_front_leg_near = front_leg_near
	_front_leg_far = front_leg_far
	_back_leg_near = back_leg_near
	_back_leg_far = back_leg_far
	_tail_base = tail_base
	_tail_mid = tail_mid
	_tail_tip = tail_tip
	_eyes_root = eyes_root
	_eye_left = eye_left
	_eye_right = eye_right
	_eyelid_left_top = eyelid_left_top
	_eyelid_right_top = eyelid_right_top
	_eyelid_left_bottom = eyelid_left_bottom
	_eyelid_right_bottom = eyelid_right_bottom


func set_look_target(local_dir: Vector2, strength: float) -> void:
	_gaze_dir = local_dir.normalized() if local_dir.length_squared() > 0.0001 else Vector2.ZERO
	_gaze_strength = clampf(strength, 0.0, 1.0)


func set_movement_speed(speed: float) -> void:
	_movement_speed = maxf(0.0, speed)


func set_paw_reach_target(canvas_position: Vector2) -> void:
	if _body_pivot == null:
		return
	_paw_reach_target = _body_pivot.to_local(canvas_position)
	_has_paw_reach_target = true


func clear_paw_reach_target() -> void:
	_has_paw_reach_target = false


func trigger_ear_twitch(both: bool = false) -> void:
	_ear_twitch_side = 2 if both else _rng.randi_range(0, 1)
	_ear_twitch_elapsed = 0.0


func set_state(new_state: State, force: bool = false) -> void:
	if new_state == current_state and not force:
		if new_state == State.BLINK:
			_state_time = 0.0
		return

	var previous_state := current_state
	if new_state == State.BLINK and current_state != State.BLINK:
		_pre_blink_state = current_state

	current_state = new_state
	_state_time = 0.0
	_auto_blink_elapsed = -1.0

	if new_state == State.SURPRISED:
		trigger_ear_twitch(true)

	state_changed.emit(current_state, previous_state)


func set_state_by_name(state_name: String) -> bool:
	match state_name.strip_edges().to_upper():
		"IDLE":
			set_state(State.IDLE)
			return true
		"BLINK":
			trigger_blink()
			return true
		"WALK":
			set_state(State.WALK)
			return true
		"RUN":
			set_state(State.RUN)
			return true
		"SIT":
			set_state(State.SIT)
			return true
		"SLEEP":
			set_state(State.SLEEP)
			return true
		"HAPPY":
			set_state(State.HAPPY)
			return true
		"SURPRISED":
			set_state(State.SURPRISED, true)
			return true
		"CROUCH":
			set_state(State.CROUCH)
			return true
		"PAW_REACH":
			set_state(State.PAW_REACH, true)
			return true
		"PET":
			set_state(State.PET, true)
			return true
		_:
			return false


func trigger_blink() -> void:
	set_state(State.BLINK, true)


func get_state() -> State:
	return current_state


func get_state_name(state: State = current_state) -> String:
	return state_to_string(state)


static func state_to_string(state: State) -> String:
	match state:
		State.IDLE:
			return "IDLE"
		State.BLINK:
			return "BLINK"
		State.WALK:
			return "WALK"
		State.RUN:
			return "RUN"
		State.SIT:
			return "SIT"
		State.SLEEP:
			return "SLEEP"
		State.HAPPY:
			return "HAPPY"
		State.SURPRISED:
			return "SURPRISED"
		State.CROUCH:
			return "CROUCH"
		State.PAW_REACH:
			return "PAW_REACH"
		State.PET:
			return "PET"
		_:
			return "IDLE"


func _process(delta: float) -> void:
	if _body_pivot == null:
		return

	_state_time += delta
	_tail_time += delta
	_ear_time += delta

	var active_posture := _pre_blink_state if current_state == State.BLINK else current_state
	if current_state == State.BLINK and _state_time >= BLINK_TOTAL_DURATION:
		transient_state_finished.emit(State.BLINK)
		set_state(_pre_blink_state)
		return

	_step_look_around(delta, active_posture)
	_step_posture_and_limbs(delta, active_posture)
	_step_independent_tail(delta, active_posture)
	_step_independent_ears(delta, active_posture)
	_step_eyes(delta, active_posture)
	if current_state == State.PET and _state_time >= 0.62:
		set_state(State.IDLE)


func _step_look_around(delta: float, posture: State) -> void:
	if _gaze_strength > 0.01 and posture != State.SLEEP:
		# Aim head smoothly toward cursor direction (in VisualRoot local space, facing left)
		var target_tilt := clampf(-_gaze_dir.y * 0.34, -0.30, 0.30)
		_look_target_rot = target_tilt
	elif posture != State.IDLE and posture != State.SIT:
		_look_target_rot = 0.0
	else:
		_look_countdown -= delta
		if _look_countdown <= 0.0:
			_look_countdown = _rng.randf_range(2.2, 4.8)
			_look_target_rot = _rng.randf_range(-0.11, 0.09)
	_look_current_rot = lerpf(_look_current_rot, _look_target_rot, 1.0 - exp(-6.5 * delta))


func _step_posture_and_limbs(delta: float, posture: State) -> void:
	var t_body_pos := BODY_STAND_POS
	var t_body_rot := 0.0
	var t_body_scale := Vector2.ONE

	var t_head_pos := HEAD_STAND_POS
	var t_head_rot := _look_current_rot

	var t_fn_pos := FRONT_NEAR_BASE
	var t_fn_rot := 0.04
	var t_ff_pos := FRONT_FAR_BASE
	var t_ff_rot := -0.04
	var t_bn_pos := BACK_NEAR_BASE
	var t_bn_rot := -0.05
	var t_bf_pos := BACK_FAR_BASE
	var t_bf_rot := 0.05

	var blend_speed := 10.0

	match posture:
		State.IDLE:
			var breath := sin(_state_time * 1.7)
			var shift := sin(_state_time * 0.65)
			t_body_pos = BODY_STAND_POS + Vector2(shift * 2.5, breath * 2.2)
			t_body_rot = shift * 0.015
			t_body_scale = Vector2(1.0 - breath * 0.008, 1.0 + breath * 0.012)
			t_head_pos = HEAD_STAND_POS + Vector2(0.0, breath * 1.5)
			t_head_rot = _look_current_rot - shift * 0.02

		State.CROUCH:
			blend_speed = 11.0
			var tense := sin(_state_time * 6.0) * 0.012
			t_body_pos = Vector2(0.0, -110.0)
			t_body_rot = -0.10 + tense
			t_body_scale = Vector2(1.05, 0.90)
			t_head_pos = Vector2(-118.0, -34.0)
			t_head_rot = 0.08 + _look_current_rot
			t_fn_pos = Vector2(-92.0, 6.0)
			t_fn_rot = 0.24
			t_ff_pos = Vector2(-68.0, 4.0)
			t_ff_rot = 0.20
			t_bn_pos = Vector2(92.0, 6.0)
			t_bn_rot = -0.32
			t_bf_pos = Vector2(70.0, 4.0)
			t_bf_rot = -0.28

		State.PET:
			blend_speed = 15.0
			var lean := sin(_state_time * 8.0)
			t_body_pos = Vector2(0.0, -122.0 + absf(lean) * 2.0)
			t_body_rot = -0.04
			t_body_scale = Vector2(1.04, 0.94)
			t_head_pos = Vector2(-118.0, -42.0 + lean * 2.5)
			t_head_rot = 0.18 + lean * 0.055 + _look_current_rot * 0.2
			t_fn_pos = Vector2(-92.0, 10.0)
			t_fn_rot = 0.22 + lean * 0.08
			t_ff_pos = Vector2(-68.0, 8.0)
			t_ff_rot = 0.18
			t_bn_pos = Vector2(92.0, 12.0)
			t_bn_rot = -0.22
			t_bf_pos = Vector2(70.0, 10.0)
			t_bf_rot = -0.18

		State.WALK:
			blend_speed = 16.0
			var p := _state_time * 5.2 * clampf(_movement_speed / 140.0, 0.0, 2.0)
			var bob := -absf(sin(p)) * 5.5
			t_body_pos = BODY_STAND_POS + Vector2(0.0, bob)
			t_body_rot = cos(p) * 0.025
			t_head_pos = HEAD_STAND_POS + Vector2(0.0, sin(p * 2.0) * 1.5)
			t_head_rot = -t_body_rot * 0.7 + _look_current_rot * 0.5

			var swing_a := sin(p) * 0.42
			var lift_a := maxf(0.0, cos(p)) * 16.0
			var swing_b := sin(p + PI) * 0.42
			var lift_b := maxf(0.0, cos(p + PI)) * 16.0

			var swing_ba := sin(p + 0.35) * 0.38
			var lift_ba := maxf(0.0, cos(p + 0.35)) * 15.0
			var swing_bb := sin(p + PI + 0.35) * 0.38
			var lift_bb := maxf(0.0, cos(p + PI + 0.35)) * 15.0

			t_fn_rot = swing_a
			t_fn_pos = FRONT_NEAR_BASE + Vector2(0.0, -lift_a)
			t_bf_rot = swing_ba
			t_bf_pos = BACK_FAR_BASE + Vector2(0.0, -lift_ba)

			t_ff_rot = swing_b
			t_ff_pos = FRONT_FAR_BASE + Vector2(0.0, -lift_b)
			t_bn_rot = swing_bb
			t_bn_pos = BACK_NEAR_BASE + Vector2(0.0, -lift_bb)

		State.RUN:
			blend_speed = 20.0
			var p := _state_time * 10.5 * clampf(_movement_speed / 280.0, 0.0, 2.0)
			var bound := -absf(sin(p)) * 16.0
			t_body_pos = BODY_STAND_POS + Vector2(0.0, bound)
			t_body_rot = sin(p) * 0.11
			t_body_scale = Vector2(1.0 + cos(p) * 0.03, 1.0 - cos(p) * 0.02)
			t_head_pos = HEAD_STAND_POS + Vector2(-4.0, -2.0)
			t_head_rot = -t_body_rot * 0.6 + _look_current_rot * 0.4

			var front_a := sin(p) * 0.65
			var front_b := sin(p + 0.45) * 0.65
			var back_a := sin(p + PI) * 0.65
			var back_b := sin(p + PI + 0.45) * 0.65
			t_fn_rot = front_a
			t_ff_rot = front_b
			t_bn_rot = back_a
			t_bf_rot = back_b
			t_fn_pos = FRONT_NEAR_BASE + Vector2(0.0, -maxf(0.0, cos(p)) * 22.0)
			t_ff_pos = FRONT_FAR_BASE + Vector2(0.0, -maxf(0.0, cos(p + 0.45)) * 22.0)
			t_bn_pos = BACK_NEAR_BASE + Vector2(0.0, -maxf(0.0, cos(p + PI)) * 22.0)
			t_bf_pos = BACK_FAR_BASE + Vector2(0.0, -maxf(0.0, cos(p + PI + 0.45)) * 22.0)

		State.SIT:
			blend_speed = 8.0
			var breath := sin(_state_time * 1.5)
			t_body_pos = Vector2(0.0, -126.0 + breath * 1.6)
			t_body_rot = 0.56
			t_head_pos = Vector2(-106.0, -64.0)
			t_head_rot = -0.52 + _look_current_rot
			t_fn_pos = Vector2(-78.0, 26.0)
			t_fn_rot = -0.54
			t_ff_pos = Vector2(-56.0, 22.0)
			t_ff_rot = -0.58
			t_bn_pos = Vector2(74.0, 52.0)
			t_bn_rot = -1.18
			t_bf_pos = Vector2(54.0, 48.0)
			t_bf_rot = -1.24

		State.SLEEP:
			blend_speed = 5.5
			var deep_breath := sin(_state_time * 1.05)
			t_body_pos = Vector2(10.0, -66.0 + deep_breath * 1.8)
			t_body_rot = -0.06
			t_body_scale = Vector2(1.04 - deep_breath * 0.014, 0.92 + deep_breath * 0.022)
			t_head_pos = Vector2(-94.0, 20.0)
			t_head_rot = 0.24
			t_fn_pos = Vector2(-68.0, 44.0)
			t_fn_rot = -1.35
			t_ff_pos = Vector2(-46.0, 42.0)
			t_ff_rot = -1.42
			t_bn_pos = Vector2(68.0, 42.0)
			t_bn_rot = -1.48
			t_bf_pos = Vector2(46.0, 40.0)
			t_bf_rot = -1.52

		State.PAW_REACH:
			blend_speed = 13.0
			var breath := sin(_state_time * 2.0)
			t_body_pos = Vector2(0.0, -110.0 + breath * 0.8)
			t_body_rot = -0.025 + breath * 0.004
			t_body_scale = Vector2(1.03, 0.94)
			t_head_pos = Vector2(-118.0, -34.0 + breath)
			t_head_rot = 0.08 + _look_current_rot
			t_ff_pos = Vector2(-68.0, 4.0)
			t_ff_rot = 0.20
			t_bn_pos = Vector2(92.0, 6.0)
			t_bn_rot = -0.32
			t_bf_pos = Vector2(70.0, 4.0)
			t_bf_rot = -0.28

			var reach_target := _paw_reach_target if _has_paw_reach_target else FRONT_NEAR_BASE + Vector2(-24.0, 72.0)
			reach_target.x = minf(reach_target.x, FRONT_NEAR_BASE.x - 8.0)
			var reach_delta := reach_target - FRONT_NEAR_BASE
			var reach_direction := reach_delta.normalized() if reach_delta.length_squared() > 0.001 else Vector2.DOWN
			var reach_angle := reach_direction.angle() - PI * 0.5
			var anticipation := 1.0 - clampf(_state_time / 0.09, 0.0, 1.0)
			var reach_time := clampf((_state_time - 0.09) / 0.18, 0.0, 1.0)
			var reach_blend := reach_time * reach_time * (3.0 - 2.0 * reach_time)
			var root_extension := clampf(reach_delta.length() - PAW_CONTACT_LENGTH, -24.0, PAW_MAX_EXTENSION)
			var follow_through := sin(maxf(0.0, _state_time - 0.27) * 7.0) * 1.5
			var paw_offset := reach_direction * (
				root_extension * reach_blend + follow_through * reach_blend - anticipation * 4.0
			)
			t_fn_pos = FRONT_NEAR_BASE + paw_offset
			t_fn_rot = lerp_angle(0.24, reach_angle, reach_blend)

		State.HAPPY:
			blend_speed = 12.0
			var sway := sin(_state_time * 3.2)
			t_body_pos = BODY_STAND_POS + Vector2(0.0, sway * 1.5)
			t_body_rot = sway * 0.018
			t_body_scale = Vector2(1.0 - absf(sway) * 0.004, 1.0 + absf(sway) * 0.005)
			t_head_pos = HEAD_STAND_POS + Vector2(0.0, sway * 1.2)
			t_head_rot = -t_body_rot * 0.5 + _look_current_rot * 0.5
			t_fn_rot = 0.04 + sway * 0.025
			t_ff_rot = -0.04 - sway * 0.02
			t_bn_rot = -0.05 - sway * 0.02
			t_bf_rot = 0.05 + sway * 0.02

		State.SURPRISED:
			blend_speed = 22.0
			var pop := sin(clampf(_state_time / 0.20, 0.0, 1.0) * PI)
			t_body_pos = BODY_STAND_POS + Vector2(10.0, -pop * 26.0 - 6.0)
			t_body_rot = -0.10 - pop * 0.06
			t_body_scale = Vector2(0.96, 1.05 + pop * 0.03)
			t_head_pos = HEAD_STAND_POS + Vector2(6.0, -10.0)
			t_head_rot = 0.08
			t_fn_pos = FRONT_NEAR_BASE + Vector2(-8.0, -pop * 12.0)
			t_fn_rot = 0.22
			t_ff_pos = FRONT_FAR_BASE + Vector2(-4.0, -pop * 10.0)
			t_ff_rot = 0.12
			t_bn_pos = BACK_NEAR_BASE + Vector2(4.0, -pop * 8.0)
			t_bn_rot = -0.16
			t_bf_pos = BACK_FAR_BASE + Vector2(6.0, -pop * 8.0)
			t_bf_rot = -0.10

	var w := 1.0 - exp(-blend_speed * delta)
	_body_pivot.position = _body_pivot.position.lerp(t_body_pos, w)
	_body_pivot.rotation = lerpf(_body_pivot.rotation, t_body_rot, w)
	_body_pivot.scale = _body_pivot.scale.lerp(t_body_scale, w)

	_head_pivot.position = _head_pivot.position.lerp(t_head_pos, w)
	_head_pivot.rotation = lerpf(_head_pivot.rotation, t_head_rot, w)

	_front_leg_near.position = _front_leg_near.position.lerp(t_fn_pos, w)
	_front_leg_near.rotation = lerpf(_front_leg_near.rotation, t_fn_rot, w)
	_front_leg_far.position = _front_leg_far.position.lerp(t_ff_pos, w)
	_front_leg_far.rotation = lerpf(_front_leg_far.rotation, t_ff_rot, w)
	_back_leg_near.position = _back_leg_near.position.lerp(t_bn_pos, w)
	_back_leg_near.rotation = lerpf(_back_leg_near.rotation, t_bn_rot, w)
	_back_leg_far.position = _back_leg_far.position.lerp(t_bf_pos, w)
	_back_leg_far.rotation = lerpf(_back_leg_far.rotation, t_bf_rot, w)


func _step_independent_tail(delta: float, posture: State) -> void:
	var flick_offset := 0.0
	if _tail_flick_elapsed >= 0.0:
		_tail_flick_elapsed += delta
		var flick_dur := 0.28
		if _tail_flick_elapsed >= flick_dur:
			_tail_flick_elapsed = -1.0
			_reset_tail_flick_timer()
		else:
			flick_offset = sin((_tail_flick_elapsed / flick_dur) * PI * 2.0) * 0.28
	else:
		_tail_flick_countdown -= delta
		if _tail_flick_countdown <= 0.0 and posture != State.SLEEP:
			_tail_flick_elapsed = 0.0

	var b_rot := -0.45
	var m_rot := -0.35
	var t_rot := 0.40
	var speed := 8.0

	match posture:
		State.IDLE:
			b_rot = -0.45 + sin(_tail_time * 1.35) * 0.14
			m_rot = -0.35 + sin(_tail_time * 1.35 - 0.9) * 0.22 + flick_offset * 0.5
			t_rot = 0.35 + sin(_tail_time * 1.35 - 1.8) * 0.30 + flick_offset
		State.CROUCH, State.PAW_REACH:
			# Raised and curled playfully in anticipation
			speed = 11.0
			b_rot = -0.95 + sin(_tail_time * 2.4) * 0.08
			m_rot = -0.48 + sin(_tail_time * 3.8 - 0.7) * 0.16
			t_rot = -0.52 + sin(_tail_time * 5.2 - 1.4) * 0.28
		State.WALK:
			b_rot = -0.58 + sin(_tail_time * 2.8) * 0.16
			m_rot = -0.32 + sin(_tail_time * 2.8 - 0.8) * 0.22
			t_rot = 0.28 + sin(_tail_time * 2.8 - 1.6) * 0.28
		State.RUN:
			b_rot = -0.15 + sin(_tail_time * 6.0) * 0.12
			m_rot = -0.10 + sin(_tail_time * 6.0 - 0.8) * 0.18
			t_rot = 0.10 + sin(_tail_time * 6.0 - 1.5) * 0.22
		State.SIT:
			b_rot = 0.22 + sin(_tail_time * 1.1) * 0.08
			m_rot = -0.48 + sin(_tail_time * 1.1 - 0.8) * 0.18
			t_rot = -0.52 + sin(_tail_time * 1.1 - 1.6) * 0.26 + flick_offset
		State.SLEEP:
			speed = 5.0
			b_rot = 1.18 + sin(_tail_time * 0.8) * 0.02
			m_rot = 0.95 + sin(_tail_time * 0.8 - 0.5) * 0.03
			t_rot = 0.85
		State.PET:
			b_rot = -0.70 + sin(_tail_time * 2.0) * 0.10
			m_rot = -0.48 + sin(_tail_time * 2.0 - 0.7) * 0.12
			t_rot = 0.22 + sin(_tail_time * 2.0 - 1.4) * 0.18
		State.HAPPY:
			b_rot = -0.95 + sin(_tail_time * 4.5) * 0.18
			m_rot = -0.40 + sin(_tail_time * 4.5 - 0.7) * 0.24
			t_rot = 0.35 + sin(_tail_time * 4.5 - 1.4) * 0.30
		State.SURPRISED:
			speed = 18.0
			b_rot = -1.35
			m_rot = -0.35 + sin(_tail_time * 9.0) * 0.06
			t_rot = 0.35

	var w := 1.0 - exp(-speed * delta)
	_tail_base.rotation = lerpf(_tail_base.rotation, b_rot, w)
	_tail_mid.rotation = lerpf(_tail_mid.rotation, m_rot, w)
	_tail_tip.rotation = lerpf(_tail_tip.rotation, t_rot, w)


func _step_independent_ears(delta: float, posture: State) -> void:
	var twitch_l := 0.0
	var twitch_r := 0.0
	if _ear_twitch_elapsed >= 0.0:
		_ear_twitch_elapsed += delta
		var dur := 0.18
		if _ear_twitch_elapsed >= dur:
			_ear_twitch_elapsed = -1.0
			_reset_ear_twitch_timer()
		else:
			var pulse := sin((_ear_twitch_elapsed / dur) * PI) * 0.22
			if _ear_twitch_side == 0 or _ear_twitch_side == 2:
				twitch_l = -pulse
			if _ear_twitch_side == 1 or _ear_twitch_side == 2:
				twitch_r = pulse
	else:
		_ear_twitch_countdown -= delta
		if _ear_twitch_countdown <= 0.0:
			_ear_twitch_side = _rng.randi_range(0, 1)
			_ear_twitch_elapsed = 0.0

	var base_l := -0.20
	var base_r := 0.20
	var gaze_ear := _gaze_dir.y * 0.08 * _gaze_strength

	match posture:
		State.SLEEP:
			base_l = -0.34
			base_r = 0.34
		State.HAPPY, State.CROUCH, State.PAW_REACH, State.PET:
			base_l = -0.12 + sin(_ear_time * 2.1) * 0.03 + gaze_ear
			base_r = 0.14 - sin(_ear_time * 2.1) * 0.03 + gaze_ear
		State.SURPRISED:
			base_l = -0.32
			base_r = 0.32
		_:
			base_l += gaze_ear
			base_r += gaze_ear

	var w := 1.0 - exp(-18.0 * delta)
	_ear_left.rotation = lerpf(_ear_left.rotation, base_l + twitch_l, w)
	_ear_right.rotation = lerpf(_ear_right.rotation, base_r + twitch_r, w)


func _step_eyes(delta: float, posture: State) -> void:
	var target_blink := 0.0
	var target_squint := 0.0
	var target_eye_scale := 1.0

	if current_state == State.BLINK:
		target_blink = _sample_blink_curve(_state_time)
	elif posture == State.SLEEP:
		target_blink = 1.0
	else:
		target_blink = _step_auto_blink(delta)

	if (posture == State.HAPPY or posture == State.PET) and current_state != State.BLINK:
		target_squint = 1.0
	elif posture == State.SURPRISED and current_state != State.BLINK:
		target_eye_scale = SURPRISE_EYE_SCALE.x

	_cur_blink = lerpf(_cur_blink, target_blink, 1.0 - exp(-26.0 * delta))
	_cur_squint = lerpf(_cur_squint, target_squint, 1.0 - exp(-16.0 * delta))
	_cur_eye_scale = lerpf(_cur_eye_scale, target_eye_scale, 1.0 - exp(-20.0 * delta))

	_apply_eyelid(_eyelid_left_top, EYELID_TOP_SCALE, _cur_blink)
	_apply_eyelid(_eyelid_right_top, EYELID_TOP_SCALE, _cur_blink)
	_apply_eyelid(_eyelid_left_bottom, EYELID_BOTTOM_SCALE, _cur_squint)
	_apply_eyelid(_eyelid_right_bottom, EYELID_BOTTOM_SCALE, _cur_squint)

	if _eye_left != null:
		_eye_left.scale = Vector2(_cur_eye_scale, _cur_eye_scale)
	if _eye_right != null:
		_eye_right.scale = Vector2(_cur_eye_scale, _cur_eye_scale)

	if _eyes_root != null:
		var target_eyes_off := Vector2.ZERO
		if posture != State.SLEEP and _gaze_strength > 0.01:
			target_eyes_off = Vector2(
				clampf(_gaze_dir.x * 8.0 * _gaze_strength, -8.0, 8.0),
				clampf(_gaze_dir.y * 6.0 * _gaze_strength, -6.0, 6.0)
			)
		_cur_eyes_offset = _cur_eyes_offset.lerp(target_eyes_off, 1.0 - exp(-14.0 * delta))
		_eyes_root.position = Vector2(0.0, -14.0) + _cur_eyes_offset


func _step_auto_blink(delta: float) -> float:
	if not auto_blink_enabled:
		_auto_blink_elapsed = -1.0
		return 0.0
	if _auto_blink_elapsed >= 0.0:
		_auto_blink_elapsed += delta
		if _auto_blink_elapsed >= BLINK_TOTAL_DURATION:
			_auto_blink_elapsed = -1.0
			_reset_auto_blink_timer()
			return 0.0
		return _sample_blink_curve(_auto_blink_elapsed)

	_auto_blink_countdown -= delta
	if _auto_blink_countdown <= 0.0:
		_auto_blink_elapsed = 0.0
	return 0.0


func _sample_blink_curve(t: float) -> float:
	if t <= 0.0 or t >= BLINK_TOTAL_DURATION:
		return 0.0
	if t < BLINK_CLOSE_DURATION:
		return ease(t / BLINK_CLOSE_DURATION, -1.6)
	if t < BLINK_CLOSE_DURATION + BLINK_HOLD_DURATION:
		return 1.0
	var open_t := (t - BLINK_CLOSE_DURATION - BLINK_HOLD_DURATION) / BLINK_OPEN_DURATION
	return 1.0 - ease(open_t, 1.5)


func _apply_eyelid(sprite: Sprite2D, full_scale: Vector2, amount: float) -> void:
	if sprite == null:
		return
	var clamped := clampf(amount, 0.0, 1.0)
	sprite.visible = clamped > 0.01
	if sprite.visible:
		sprite.scale = Vector2(full_scale.x, full_scale.y * clamped)


func _reset_auto_blink_timer() -> void:
	_auto_blink_countdown = _rng.randf_range(auto_blink_interval_min, auto_blink_interval_max)


func _reset_ear_twitch_timer() -> void:
	_ear_twitch_countdown = _rng.randf_range(1.8, 4.2)


func _reset_tail_flick_timer() -> void:
	_tail_flick_countdown = _rng.randf_range(2.8, 6.0)
