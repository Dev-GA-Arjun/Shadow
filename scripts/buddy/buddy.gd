class_name Buddy
extends Node2D
## Reusable Shadow character root scene.
## Anchors Shadow at ground level (0, 0) and exposes a clean state API for
## cat-like movement, resting postures, paw interactions, reactions, and mouse toy mode.

signal state_changed(new_state: BuddyAnimationController.State, previous_state: BuddyAnimationController.State)
signal transient_state_finished(finished_state: BuddyAnimationController.State)
signal interaction_state_changed(new_state: BuddyMouseInteraction.InteractionState, previous_state: BuddyMouseInteraction.InteractionState)

@export_range(0.1, 2.5, 0.05) var display_scale: float = 0.32:
	set(value):
		display_scale = maxf(value, 0.1)
		_sync_visual_scale()

@export var facing_left: bool = true:
	set(value):
		facing_left = value
		_sync_visual_scale()

@export var initial_state: BuddyAnimationController.State = BuddyAnimationController.State.IDLE

@export var mouse_interaction_enabled: bool = true:
	set(value):
		mouse_interaction_enabled = value
		if mouse_interaction != null:
			mouse_interaction.enabled = mouse_interaction_enabled

@onready var visual_root: Node2D = $VisualRoot
@onready var body_pivot: Node2D = $VisualRoot/BodyPivot
@onready var head_pivot: Node2D = $VisualRoot/BodyPivot/HeadPivot
@onready var ear_left: Sprite2D = $VisualRoot/BodyPivot/HeadPivot/EarLeft
@onready var ear_right: Sprite2D = $VisualRoot/BodyPivot/HeadPivot/EarRight
@onready var front_leg_near: Sprite2D = $VisualRoot/BodyPivot/FrontLegNear
@onready var front_leg_far: Sprite2D = $VisualRoot/BodyPivot/FrontLegFar
@onready var back_leg_near: Sprite2D = $VisualRoot/BodyPivot/BackLegNear
@onready var back_leg_far: Sprite2D = $VisualRoot/BodyPivot/BackLegFar
@onready var tail_base: Node2D = $VisualRoot/BodyPivot/TailBase
@onready var tail_mid: Node2D = $VisualRoot/BodyPivot/TailBase/TailMid
@onready var tail_tip: Node2D = $VisualRoot/BodyPivot/TailBase/TailMid/TailTip
@onready var eyes_root: Node2D = $VisualRoot/BodyPivot/HeadPivot/Eyes
@onready var eye_left: Sprite2D = $VisualRoot/BodyPivot/HeadPivot/Eyes/EyeLeft
@onready var eye_right: Sprite2D = $VisualRoot/BodyPivot/HeadPivot/Eyes/EyeRight
@onready var eyelid_left_top: Sprite2D = $VisualRoot/BodyPivot/HeadPivot/Eyes/EyelidLeftTop
@onready var eyelid_right_top: Sprite2D = $VisualRoot/BodyPivot/HeadPivot/Eyes/EyelidRightTop
@onready var eyelid_left_bottom: Sprite2D = $VisualRoot/BodyPivot/HeadPivot/Eyes/EyelidLeftBottom
@onready var eyelid_right_bottom: Sprite2D = $VisualRoot/BodyPivot/HeadPivot/Eyes/EyelidRightBottom
@onready var animation_controller: BuddyAnimationController = $AnimationController
@onready var mouse_interaction: BuddyMouseInteraction = $MouseInteraction


func _ready() -> void:
	animation_controller.bind_rig(
		body_pivot,
		head_pivot,
		ear_left,
		ear_right,
		front_leg_near,
		front_leg_far,
		back_leg_near,
		back_leg_far,
		tail_base,
		tail_mid,
		tail_tip,
		eyes_root,
		eye_left,
		eye_right,
		eyelid_left_top,
		eyelid_right_top,
		eyelid_left_bottom,
		eyelid_right_bottom
	)
	animation_controller.state_changed.connect(_on_controller_state_changed)
	animation_controller.transient_state_finished.connect(_on_transient_state_finished)

	mouse_interaction.bind(self, animation_controller)
	mouse_interaction.enabled = mouse_interaction_enabled
	mouse_interaction.interaction_state_changed.connect(_on_interaction_state_changed)

	_sync_visual_scale()
	animation_controller.set_state(initial_state, true)


func set_state(new_state: BuddyAnimationController.State) -> void:
	if animation_controller != null:
		var force := new_state == BuddyAnimationController.State.BLINK or new_state == BuddyAnimationController.State.SURPRISED
		animation_controller.set_state(new_state, force)


func set_state_by_name(state_name: String) -> bool:
	if animation_controller == null:
		return false
	return animation_controller.set_state_by_name(state_name)


func blink() -> void:
	if animation_controller != null:
		animation_controller.trigger_blink()


func pet() -> void:
	if mouse_interaction != null:
		mouse_interaction.trigger_pet()
	elif animation_controller != null:
		animation_controller.trigger_ear_twitch(false)
		animation_controller.set_state(BuddyAnimationController.State.PET, true)


func get_state() -> BuddyAnimationController.State:
	if animation_controller == null:
		return initial_state
	return animation_controller.get_state()


func get_state_name() -> String:
	return BuddyAnimationController.state_to_string(get_state())


func get_interaction_state_name() -> String:
	if mouse_interaction == null:
		return "RELAXED"
	return mouse_interaction.get_interaction_state_name()


func get_visual_bounds() -> Rect2:
	var half_w := 240.0 * display_scale
	var height := 320.0 * display_scale
	return Rect2(Vector2(-half_w, -height), Vector2(half_w * 2.0, height))


func _sync_visual_scale() -> void:
	if visual_root == null:
		return
	var sign_x := 1.0 if facing_left else -1.0
	visual_root.scale = Vector2(display_scale * sign_x, display_scale)


func _on_controller_state_changed(
	new_state: BuddyAnimationController.State,
	previous_state: BuddyAnimationController.State
) -> void:
	state_changed.emit(new_state, previous_state)


func _on_transient_state_finished(finished_state: BuddyAnimationController.State) -> void:
	transient_state_finished.emit(finished_state)


func _on_interaction_state_changed(
	new_state: BuddyMouseInteraction.InteractionState,
	previous_state: BuddyMouseInteraction.InteractionState
) -> void:
	interaction_state_changed.emit(new_state, previous_state)
