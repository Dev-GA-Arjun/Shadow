extends Control
## Preview harness for inspecting Shadow's cat-like postures, gaits,
## independent tail/ear motion, and playful mouse-toy interaction.

const BACKDROP_COLORS: Array[Color] = [
	Color(0.847, 0.863, 0.890, 1.0),
	Color(0.169, 0.188, 0.227, 1.0),
	Color(0.722, 0.788, 0.757, 1.0),
]

var _backdrop_index: int = 0

@onready var backdrop: ColorRect = $Backdrop
@onready var buddy: Buddy = $BuddyAnchor/Buddy
@onready var state_label: Label = $HudPanel/MarginContainer/VBoxContainer/StateLabel
@onready var idle_button: Button = $HudPanel/MarginContainer/VBoxContainer/Buttons/IdleButton
@onready var walk_button: Button = $HudPanel/MarginContainer/VBoxContainer/Buttons/WalkButton
@onready var run_button: Button = $HudPanel/MarginContainer/VBoxContainer/Buttons/RunButton
@onready var sit_button: Button = $HudPanel/MarginContainer/VBoxContainer/Buttons/SitButton
@onready var sleep_button: Button = $HudPanel/MarginContainer/VBoxContainer/Buttons/SleepButton
@onready var paw_reach_button: Button = $HudPanel/MarginContainer/VBoxContainer/Buttons/PawReachButton
@onready var happy_button: Button = $HudPanel/MarginContainer/VBoxContainer/Buttons/HappyButton
@onready var surprised_button: Button = $HudPanel/MarginContainer/VBoxContainer/Buttons/SurprisedButton
@onready var blink_button: Button = $HudPanel/MarginContainer/VBoxContainer/Buttons/BlinkButton
@onready var mouse_button: Button = $HudPanel/MarginContainer/VBoxContainer/Buttons/MouseButton
@onready var flip_button: Button = $HudPanel/MarginContainer/VBoxContainer/Buttons/FlipButton
@onready var backdrop_button: Button = $HudPanel/MarginContainer/VBoxContainer/Buttons/BackdropButton


func _ready() -> void:
	# The desktop pet uses a smaller scale; keep the preview large enough to inspect rig motion.
	buddy.display_scale = 0.55
	backdrop.color = BACKDROP_COLORS[_backdrop_index]

	buddy.state_changed.connect(_on_state_or_interaction_changed)
	buddy.interaction_state_changed.connect(_on_interaction_changed)

	idle_button.pressed.connect(func() -> void: _set_manual_state(BuddyAnimationController.State.IDLE))
	walk_button.pressed.connect(func() -> void: _set_manual_state(BuddyAnimationController.State.WALK))
	run_button.pressed.connect(func() -> void: _set_manual_state(BuddyAnimationController.State.RUN))
	sit_button.pressed.connect(func() -> void: _set_manual_state(BuddyAnimationController.State.SIT))
	sleep_button.pressed.connect(func() -> void: _set_manual_state(BuddyAnimationController.State.SLEEP))
	paw_reach_button.pressed.connect(_show_paw_reach)
	happy_button.pressed.connect(func() -> void: _set_manual_state(BuddyAnimationController.State.HAPPY))
	surprised_button.pressed.connect(func() -> void: _set_manual_state(BuddyAnimationController.State.SURPRISED))
	blink_button.pressed.connect(func() -> void: buddy.blink())
	mouse_button.pressed.connect(_toggle_mouse_toy)
	flip_button.pressed.connect(_toggle_facing)
	backdrop_button.pressed.connect(_cycle_backdrop)

	_refresh_hud()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return

	match key_event.keycode:
		KEY_1:
			_set_manual_state(BuddyAnimationController.State.IDLE)
		KEY_2:
			_set_manual_state(BuddyAnimationController.State.WALK)
		KEY_3:
			_set_manual_state(BuddyAnimationController.State.RUN)
		KEY_4:
			_set_manual_state(BuddyAnimationController.State.SIT)
		KEY_5:
			_set_manual_state(BuddyAnimationController.State.SLEEP)
		KEY_6:
			_show_paw_reach()
		KEY_7:
			_set_manual_state(BuddyAnimationController.State.HAPPY)
		KEY_8:
			_set_manual_state(BuddyAnimationController.State.SURPRISED)
		KEY_SPACE:
			buddy.blink()
		KEY_M:
			_toggle_mouse_toy()
		KEY_F:
			_toggle_facing()
		KEY_B:
			_cycle_backdrop()


func _set_manual_state(state: BuddyAnimationController.State) -> void:
	buddy.mouse_interaction_enabled = false
	buddy.set_state(state)
	_refresh_hud()


func _show_paw_reach() -> void:
	buddy.mouse_interaction_enabled = false
	var viewport := buddy.get_viewport()
	var cursor_canvas_pos := viewport.get_canvas_transform().affine_inverse() * viewport.get_mouse_position()
	buddy.animation_controller.set_paw_reach_target(cursor_canvas_pos)
	buddy.set_state(BuddyAnimationController.State.PAW_REACH)
	_refresh_hud()


func _toggle_mouse_toy() -> void:
	buddy.mouse_interaction_enabled = not buddy.mouse_interaction_enabled
	_refresh_hud()


func _toggle_facing() -> void:
	buddy.facing_left = not buddy.facing_left


func _cycle_backdrop() -> void:
	_backdrop_index = (_backdrop_index + 1) % BACKDROP_COLORS.size()
	backdrop.color = BACKDROP_COLORS[_backdrop_index]


func _on_state_or_interaction_changed(
	_new_state: BuddyAnimationController.State,
	_previous_state: BuddyAnimationController.State
) -> void:
	_refresh_hud()


func _on_interaction_changed(
	_new_state: BuddyMouseInteraction.InteractionState,
	_previous_state: BuddyMouseInteraction.InteractionState
) -> void:
	_refresh_hud()


func _refresh_hud() -> void:
	var mouse_status := "ON" if buddy.mouse_interaction_enabled else "PAUSED"
	mouse_button.text = "Mouse: %s (M)" % mouse_status
	state_label.text = "Anim: %s | Mouse: %s (%s)  —  1-8: Manual Anim, Space: Blink, M: Mouse Toy, F: Flip, B: Backdrop" % [
		buddy.get_state_name(),
		buddy.get_interaction_state_name(),
		mouse_status,
	]
