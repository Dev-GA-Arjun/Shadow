class_name BuddyMouseInteraction
extends Node
## Long-press chase and grounded paw interaction for Shadow.

enum InteractionState {
	RELAXED,
	CHASE,
	PAW_REACH,
	ESCAPE_REACT,
}

signal interaction_state_changed(new_state: InteractionState, previous_state: InteractionState)

@export var enabled: bool = true:
	set(value):
		enabled = value
		if not enabled:
			_relax_immediately()

@export var paw_reach_distance: float = 56.0
@export_range(0.1, 10.0, 0.1) var activation_hold_duration: float = 3.0
@export var run_distance: float = 205.0
@export var escape_speed_threshold: float = 780.0

@export var walk_speed: float = 140.0
@export var run_speed: float = 280.0
@export var acceleration: float = 540.0
@export var deceleration: float = 720.0

## Optional movement bounds in viewport space. When empty, uses visible viewport bounds.
@export var play_bounds: Rect2 = Rect2()

const ARRIVAL_DISTANCE := 6.0
const MOVEMENT_EPSILON := 0.01
const PAW_REACH_ENTRY_SPEED := 14.0

var current_interaction_state: InteractionState = InteractionState.RELAXED
var velocity: Vector2 = Vector2.ZERO

var _buddy: Buddy
var _controller: BuddyAnimationController
var _state_timer: float = 0.0
var _activation_timer: float = 0.0
var _speed_boost_timer: float = 0.0
var _pet_reaction_timer: float = 0.0
var _left_button_held: bool = false
var _chase_activated: bool = false
var _has_prev_cursor: bool = false
var _prev_cursor_pos: Vector2 = Vector2.ZERO
var _desired_velocity: Vector2 = Vector2.ZERO
var _actual_displacement: Vector2 = Vector2.ZERO
var _chase_target: Vector2 = Vector2.ZERO
var _chase_target_valid: bool = false
var _movement_blocked: bool = false


func bind(buddy: Buddy, controller: BuddyAnimationController) -> void:
	_buddy = buddy
	_controller = controller


func set_manual_override(paused: bool) -> void:
	enabled = not paused


func set_left_button_held(held: bool) -> void:
	if held == _left_button_held:
		return
	_left_button_held = held
	_activation_timer = 0.0
	_has_prev_cursor = false
	if not held:
		_chase_activated = false
		_stop_chase()


func trigger_pet() -> void:
	if _controller == null:
		return
	_transition(InteractionState.RELAXED)
	velocity = Vector2.ZERO
	_pet_reaction_timer = 0.62
	_controller.trigger_ear_twitch(false)
	_controller.set_state(BuddyAnimationController.State.PET, true)


func get_interaction_state_name(state: InteractionState = current_interaction_state) -> String:
	return interaction_state_to_string(state)


static func interaction_state_to_string(state: InteractionState) -> String:
	match state:
		InteractionState.RELAXED:
			return "RELAXED"
		InteractionState.CHASE:
			return "CHASE"
		InteractionState.PAW_REACH:
			return "PAW_REACH"
		InteractionState.ESCAPE_REACT:
			return "ESCAPE_REACT"
		_:
			return "RELAXED"


func _process(delta: float) -> void:
	if _buddy == null or _controller == null:
		return
	var pet_reaction_active := _pet_reaction_timer > 0.0
	if _pet_reaction_timer > 0.0:
		_pet_reaction_timer = maxf(0.0, _pet_reaction_timer - delta)
		if _pet_reaction_timer <= 0.0:
			_controller.set_state(BuddyAnimationController.State.IDLE)
	if not enabled:
		return
	var viewport := _buddy.get_viewport()
	if viewport == null:
		return
	var cursor_pos := _get_cursor_in_viewport(viewport)
	var left_button_held := _left_button_held and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if pet_reaction_active and not left_button_held:
		return
	step_with_cursor(delta, cursor_pos, left_button_held)


func _input(event: InputEvent) -> void:
	if not enabled or _buddy == null or not (event is InputEventMouseButton):
		return
	var mouse_button := event as InputEventMouseButton
	if mouse_button.button_index != MOUSE_BUTTON_LEFT:
		return
	set_left_button_held(mouse_button.pressed)


func _get_cursor_in_viewport(viewport: Viewport) -> Vector2:
	if DisplayServer.get_name() == "headless":
		return viewport.get_mouse_position()
	var window_size := DisplayServer.window_get_size()
	var viewport_size := viewport.get_visible_rect().size
	if window_size.x <= 0 or window_size.y <= 0 or viewport_size == Vector2.ZERO:
		return viewport.get_mouse_position()
	var window_local_pos := Vector2(DisplayServer.mouse_get_position() - DisplayServer.window_get_position())
	return window_local_pos * viewport_size / Vector2(window_size)


func _buddy_viewport_position() -> Vector2:
	var viewport := _buddy.get_viewport()
	if viewport == null:
		return _buddy.global_position
	return viewport.get_canvas_transform() * _buddy.global_position


func _set_buddy_viewport_position(viewport_pos: Vector2) -> void:
	var viewport := _buddy.get_viewport()
	if viewport == null:
		_buddy.global_position = viewport_pos
		return
	_buddy.global_position = viewport.get_canvas_transform().affine_inverse() * viewport_pos


func step_with_cursor(delta: float, cursor_pos: Vector2, left_button_held: bool) -> void:
	if not enabled or _buddy == null or _controller == null or delta <= 0.0:
		return
	set_left_button_held(left_button_held)

	_state_timer += delta
	_speed_boost_timer = maxf(0.0, _speed_boost_timer - delta)
	_desired_velocity = Vector2.ZERO
	_chase_target_valid = false
	_movement_blocked = false

	var cursor_delta := Vector2.ZERO
	if _has_prev_cursor:
		cursor_delta = cursor_pos - _prev_cursor_pos
	else:
		_has_prev_cursor = true
	_prev_cursor_pos = cursor_pos

	var cursor_velocity := cursor_delta / delta
	var cursor_speed := cursor_velocity.length()
	var buddy_position := _buddy_viewport_position()
	var to_cursor := cursor_pos - buddy_position
	var dist := to_cursor.length()
	var away_speed := cursor_velocity.dot(to_cursor.normalized()) if dist > 1.0 else 0.0
	var escaped_fast := away_speed > escape_speed_threshold and cursor_speed > escape_speed_threshold
	var movement_start := buddy_position
	if not left_button_held:
		_stop_chase()
	elif not _chase_activated:
		_activation_timer += delta
		velocity = Vector2.ZERO
		_controller.set_movement_speed(0.0)
		_aim_gaze(to_cursor, 0.3 * clampf(_activation_timer / activation_hold_duration, 0.0, 1.0))
		if _activation_timer >= activation_hold_duration:
			_chase_activated = true
			_controller.trigger_ear_twitch(true)
			if escaped_fast:
				_transition(InteractionState.ESCAPE_REACT)
			else:
				_transition(InteractionState.CHASE)
	else:
		match current_interaction_state:
			InteractionState.CHASE:
				_face_towards(to_cursor.x)
				_aim_gaze(to_cursor, 0.85)
				if escaped_fast:
					_controller.trigger_ear_twitch(true)
					_transition(InteractionState.ESCAPE_REACT)
				elif dist <= paw_reach_distance and velocity.length() <= PAW_REACH_ENTRY_SPEED:
					_transition(InteractionState.PAW_REACH)
					_set_paw_target(cursor_pos)
				else:
					_move_towards_cursor(delta, cursor_pos, dist)

			InteractionState.PAW_REACH:
				_face_towards(to_cursor.x)
				_aim_gaze(to_cursor, 1.0)
				if escaped_fast:
					_controller.trigger_ear_twitch(true)
					_transition(InteractionState.ESCAPE_REACT)
				elif dist > paw_reach_distance:
					_transition(InteractionState.CHASE)
					_move_towards_cursor(delta, cursor_pos, dist)
				else:
					_set_paw_target(cursor_pos)

			InteractionState.ESCAPE_REACT:
				velocity = Vector2.ZERO
				_controller.set_movement_speed(0.0)
				_controller.set_state(BuddyAnimationController.State.SURPRISED)
				if _state_timer >= 0.18:
					_speed_boost_timer = 0.85
					if dist <= paw_reach_distance:
						_transition(InteractionState.PAW_REACH)
						_set_paw_target(cursor_pos)
					else:
						_transition(InteractionState.CHASE)

	_apply_velocity(delta)
	_actual_displacement = _buddy_viewport_position() - movement_start
	_update_chase_gait(delta)


func _set_paw_target(cursor_pos: Vector2) -> void:
	var viewport := _buddy.get_viewport()
	if viewport == null:
		return
	var cursor_canvas_pos := viewport.get_canvas_transform().affine_inverse() * cursor_pos
	_controller.set_paw_reach_target(cursor_canvas_pos)


func _move_towards_cursor(delta: float, cursor_pos: Vector2, dist: float) -> void:
	# The root is anchored at ground level. Align the body center with the pointer.
	var target_point := cursor_pos + Vector2(0.0, 56.0 * _buddy.display_scale)
	var bounds := _resolve_play_bounds()
	if bounds.has_area():
		target_point = _clamp_to_play_bounds(target_point)

	_chase_target = target_point
	_chase_target_valid = true
	var to_stop := target_point - _buddy_viewport_position()
	var stop_dist := to_stop.length()

	if stop_dist <= ARRIVAL_DISTANCE:
		_desired_velocity = Vector2.ZERO
		velocity = Vector2.ZERO
		return

	var desired_speed := run_speed if dist > run_distance else walk_speed
	if _speed_boost_timer > 0.0:
		desired_speed *= 1.45

	var braking_speed := sqrt(2.0 * deceleration * maxf(0.0, stop_dist - ARRIVAL_DISTANCE))
	_desired_velocity = to_stop.normalized() * minf(desired_speed, braking_speed)
	velocity = velocity.move_toward(_desired_velocity, acceleration * delta)


func _apply_velocity(delta: float) -> Vector2:
	if velocity.length_squared() < MOVEMENT_EPSILON * MOVEMENT_EPSILON:
		velocity = Vector2.ZERO
		return Vector2.ZERO

	var current_pos := _buddy_viewport_position()
	var requested_displacement := velocity * delta
	if _chase_target_valid:
		var to_target := _chase_target - current_pos
		if requested_displacement.dot(to_target) > 0.0 and requested_displacement.length() > to_target.length():
			requested_displacement = to_target

	var next_pos := current_pos + requested_displacement
	var bounds := _resolve_play_bounds()
	if bounds.has_area():
		next_pos.x = clampf(next_pos.x, bounds.position.x, bounds.end.x)
		next_pos.y = clampf(next_pos.y, bounds.position.y, bounds.end.y)
	var actual_displacement := next_pos - current_pos
	var x_blocked := absf(actual_displacement.x - requested_displacement.x) > MOVEMENT_EPSILON
	var y_blocked := absf(actual_displacement.y - requested_displacement.y) > MOVEMENT_EPSILON
	if x_blocked:
		velocity.x = 0.0
	if y_blocked:
		velocity.y = 0.0
	_movement_blocked = _desired_velocity.length_squared() > MOVEMENT_EPSILON * MOVEMENT_EPSILON and actual_displacement.length() <= MOVEMENT_EPSILON
	_set_buddy_viewport_position(next_pos)
	if _chase_target_valid and next_pos.distance_to(_chase_target) <= ARRIVAL_DISTANCE:
		_set_buddy_viewport_position(_chase_target)
		velocity = Vector2.ZERO
	return _buddy_viewport_position() - current_pos


func _update_chase_gait(delta: float) -> void:
	var actual_speed := _actual_displacement.length() / delta
	_controller.set_movement_speed(actual_speed)
	if current_interaction_state != InteractionState.CHASE:
		return

	var target_reached := _chase_target_valid and _buddy_viewport_position().distance_to(_chase_target) <= ARRIVAL_DISTANCE
	var actually_translating := _actual_displacement.length() > MOVEMENT_EPSILON
	if _movement_blocked or target_reached or not actually_translating:
		if _movement_blocked or target_reached:
			velocity = Vector2.ZERO
		_controller.set_movement_speed(0.0)
		_controller.set_state(BuddyAnimationController.State.IDLE)
		return

	if actual_speed > run_speed * 0.65:
		_controller.set_state(BuddyAnimationController.State.RUN)
	else:
		_controller.set_state(BuddyAnimationController.State.WALK)


func _resolve_play_bounds() -> Rect2:
	if play_bounds.has_area():
		return play_bounds
	var viewport := _buddy.get_viewport()
	if viewport == null:
		return Rect2()
	var rect := viewport.get_visible_rect()
	return Rect2(
		Vector2(82.0, 112.0),
		Vector2(maxf(1.0, rect.size.x - 164.0), maxf(1.0, rect.size.y - 194.0))
	)


func _clamp_to_play_bounds(pos: Vector2) -> Vector2:
	var bounds := _resolve_play_bounds()
	if not bounds.has_area():
		return pos
	return Vector2(
		clampf(pos.x, bounds.position.x, bounds.end.x),
		clampf(pos.y, bounds.position.y, bounds.end.y)
	)


func _face_towards(dx: float) -> void:
	if dx < -22.0:
		_buddy.facing_left = true
	elif dx > 22.0:
		_buddy.facing_left = false


func _aim_gaze(to_cursor: Vector2, strength: float) -> void:
	# VisualRoot mirrors when Shadow faces right, so convert world X into rig-local X.
	var facing_sign := 1.0 if _buddy.facing_left else -1.0
	_controller.set_look_target(Vector2(to_cursor.x * facing_sign, to_cursor.y), strength)


func _stop_chase() -> void:
	velocity = Vector2.ZERO
	if _controller == null:
		return
	_controller.set_movement_speed(0.0)
	if current_interaction_state != InteractionState.RELAXED:
		_transition(InteractionState.RELAXED)
	else:
		_controller.set_look_target(Vector2.ZERO, 0.0)


func _transition(next_state: InteractionState) -> void:
	if next_state == current_interaction_state:
		return
	var prev := current_interaction_state
	current_interaction_state = next_state
	_state_timer = 0.0

	match next_state:
		InteractionState.RELAXED:
			velocity = Vector2.ZERO
			_controller.set_movement_speed(0.0)
			_controller.clear_paw_reach_target()
			_controller.set_look_target(Vector2.ZERO, 0.0)
			_controller.set_state(BuddyAnimationController.State.IDLE)
		InteractionState.CHASE:
			_controller.clear_paw_reach_target()
			_controller.set_state(BuddyAnimationController.State.IDLE)
		InteractionState.PAW_REACH:
			velocity = Vector2.ZERO
			_controller.set_movement_speed(0.0)
			_controller.set_state(BuddyAnimationController.State.PAW_REACH, true)
		InteractionState.ESCAPE_REACT:
			velocity = Vector2.ZERO
			_controller.set_movement_speed(0.0)
			_controller.clear_paw_reach_target()
			_controller.set_state(BuddyAnimationController.State.SURPRISED, true)

	interaction_state_changed.emit(current_interaction_state, prev)


func _relax_immediately() -> void:
	velocity = Vector2.ZERO
	_state_timer = 0.0
	_activation_timer = 0.0
	_chase_activated = false
	_left_button_held = false
	_has_prev_cursor = false
	if _controller != null:
		_controller.set_movement_speed(0.0)
		_controller.clear_paw_reach_target()
		_controller.set_look_target(Vector2.ZERO, 0.0)
		_controller.set_state(BuddyAnimationController.State.IDLE)
	if current_interaction_state != InteractionState.RELAXED:
		var prev := current_interaction_state
		current_interaction_state = InteractionState.RELAXED
		interaction_state_changed.emit(current_interaction_state, prev)
