extends Node2D
## Windows 11 transparent desktop pet host for Shadow.
## Manages window transparency, pointer input, always-on-top,
## long-press capture, low-CPU FPS scaling, and quit/pause controls.

const BUDDY_HIT_PADDING := Vector2(22.0, 22.0)
const PASSTHROUGH_MOVE_THRESHOLD := 2.0
const SCREEN_MARGIN := Vector2(24.0, 24.0)
const PET_WINDOW_SIZE := Vector2i(640, 420)

var movement_paused: bool = false
var always_on_top: bool = true
var is_left_button_held: bool = false

var _last_passthrough_pos: Vector2 = Vector2(-9999.0, -9999.0)
var _menu_open: bool = false
var _usable_rect: Rect2i = Rect2i()

@onready var buddy: Buddy = $Buddy
@onready var context_menu: PopupMenu = $ContextMenu


func _ready() -> void:
	OS.low_processor_usage_mode = true
	_configure_desktop_window()
	_configure_context_menu()

	# Wait for the OS to apply the small floating-window size before positioning Shadow.
	for _frame in range(3):
		await get_tree().process_frame
	_place_buddy_at_start()
	get_viewport().size_changed.connect(_on_viewport_size_changed)

	buddy.state_changed.connect(_on_buddy_state_changed)
	buddy.interaction_state_changed.connect(_on_buddy_interaction_changed)
	_update_passthrough(true)
	_update_fps_budget()


func _process(_delta: float) -> void:
	if not is_left_button_held and not _menu_open:
		_update_passthrough(false)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if _get_buddy_hit_rect().has_point(mb.position):
					_start_left_hold()
			elif is_left_button_held:
				_stop_left_hold()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			var local_mouse := mb.position
			if _get_buddy_hit_rect().has_point(local_mouse):
				_open_context_menu()
		elif (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN) and mb.pressed:
			var local_mouse := mb.position
			if _get_buddy_head_hit_rect().has_point(local_mouse):
				buddy.pet()

	elif event is InputEventKey:
		var key := event as InputEventKey
		if not key.pressed or key.echo:
			return
		match key.keycode:
			KEY_P:
				toggle_pause()
			KEY_Q, KEY_ESCAPE, KEY_F12:
				quit_buddy()


func toggle_pause() -> void:
	movement_paused = not movement_paused
	buddy.mouse_interaction_enabled = not movement_paused
	if movement_paused:
		buddy.set_state(BuddyAnimationController.State.SIT)
	else:
		buddy.set_state(BuddyAnimationController.State.IDLE)
	_sync_menu_labels()
	_update_fps_budget()


func toggle_always_on_top() -> void:
	always_on_top = not always_on_top
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, always_on_top)
	_sync_menu_labels()


func quit_buddy() -> void:
	get_tree().quit()


func _configure_desktop_window() -> void:
	var root_win := get_tree().root
	root_win.transparent_bg = true

	if DisplayServer.get_name() == "headless":
		_usable_rect = Rect2i(0, 0, 1280, 720)
		return

	var screen_idx := DisplayServer.get_primary_screen()
	_usable_rect = DisplayServer.screen_get_usable_rect(screen_idx)
	if _usable_rect.size.x <= 0 or _usable_rect.size.y <= 0:
		_usable_rect = Rect2i(0, 0, 1280, 720)

	# Never create a full-monitor overlay. If Windows/Godot transparency fails,
	# the worst case is a small recoverable pet window, not a black screen.
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_TRANSPARENT, true)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, always_on_top)
	DisplayServer.window_set_size(PET_WINDOW_SIZE)
	# Reset the region before installing Shadow's hit polygon after the window settles.
	DisplayServer.window_set_mouse_passthrough(PackedVector2Array())
	var initial_pos := Vector2i(
		_usable_rect.position.x + _usable_rect.size.x - PET_WINDOW_SIZE.x - int(SCREEN_MARGIN.x),
		_usable_rect.position.y + _usable_rect.size.y - PET_WINDOW_SIZE.y - int(SCREEN_MARGIN.y)
	)
	DisplayServer.window_set_position(_clamp_window_position(initial_pos))


func _on_viewport_size_changed() -> void:
	_update_play_bounds()


func _place_buddy_at_start() -> void:
	# Character coordinates are viewport-local, not desktop-screen coordinates.
	# Always use the actual viewport size after the window resize has settled.
	var viewport_size := _get_viewport_size()
	var start_x := viewport_size.x * 0.50
	var start_y := viewport_size.y - 82.0
	_set_buddy_viewport_position(_clamp_to_desktop(Vector2(start_x, start_y)))

	_update_play_bounds()


func _update_play_bounds() -> void:
	if buddy.mouse_interaction == null:
		return
	var viewport_size := _get_viewport_size()
	buddy.mouse_interaction.play_bounds = Rect2(
		Vector2(82.0, 112.0),
		Vector2(maxf(1.0, viewport_size.x - 164.0), maxf(1.0, viewport_size.y - 194.0))
	)


func _configure_context_menu() -> void:
	context_menu.clear()
	context_menu.add_item("Pause Movement (P)", 0)
	context_menu.add_separator()
	context_menu.add_item("Idle", 1)
	context_menu.add_item("Sit", 2)
	context_menu.add_item("Sleep", 3)
	context_menu.add_separator()
	context_menu.add_check_item("Always on Top", 4)
	context_menu.add_separator()
	context_menu.add_item("Hide Shadow (Minimize to taskbar)", 6)
	context_menu.add_item("Quit Shadow (Esc / F12 / Alt+F4)", 5)
	context_menu.id_pressed.connect(_on_menu_id_pressed)
	context_menu.popup_hide.connect(_on_menu_hidden)
	_sync_menu_labels()


func _sync_menu_labels() -> void:
	var pause_idx := context_menu.get_item_index(0)
	if pause_idx >= 0:
		context_menu.set_item_text(pause_idx, "Resume Movement (P)" if movement_paused else "Pause Movement (P)")
	var top_idx := context_menu.get_item_index(4)
	if top_idx >= 0:
		context_menu.set_item_checked(top_idx, always_on_top)


func _open_context_menu() -> void:
	_menu_open = true
	buddy.mouse_interaction_enabled = false
	_sync_menu_labels()
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mouse_passthrough(PackedVector2Array())
		var screen_mouse := DisplayServer.mouse_get_position()
		context_menu.position = screen_mouse
		context_menu.popup()


func _on_menu_hidden() -> void:
	_menu_open = false
	buddy.mouse_interaction_enabled = not movement_paused
	_update_passthrough(true)


func _on_menu_id_pressed(id: int) -> void:
	match id:
		0:
			toggle_pause()
		1:
			movement_paused = false
			buddy.mouse_interaction_enabled = true
			buddy.set_state(BuddyAnimationController.State.IDLE)
		2:
			movement_paused = true
			buddy.mouse_interaction_enabled = false
			buddy.set_state(BuddyAnimationController.State.SIT)
		3:
			movement_paused = true
			buddy.mouse_interaction_enabled = false
			buddy.set_state(BuddyAnimationController.State.SLEEP)
		4:
			toggle_always_on_top()
		5:
			quit_buddy()
		6:
			if DisplayServer.get_name() != "headless":
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)
	_sync_menu_labels()
	_update_fps_budget()


func _start_left_hold() -> void:
	is_left_button_held = true
	buddy.mouse_interaction.set_left_button_held(true)
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mouse_passthrough(PackedVector2Array())
	_update_fps_budget()


func _stop_left_hold() -> void:
	is_left_button_held = false
	buddy.mouse_interaction.set_left_button_held(false)
	_update_passthrough(true)
	_update_fps_budget()


func _get_buddy_hit_rect() -> Rect2:
	var bounds := buddy.get_visual_bounds()
	return Rect2(
		_buddy_viewport_position() + bounds.position - BUDDY_HIT_PADDING,
		bounds.size + BUDDY_HIT_PADDING * 2.0
	)


func _get_buddy_head_hit_rect() -> Rect2:
	var scale := buddy.display_scale
	var facing_sign := 1.0 if buddy.facing_left else -1.0
	var center_x := -114.0 * scale * facing_sign
	return Rect2(
		_buddy_viewport_position() + Vector2(center_x - 92.0 * scale, -300.0 * scale),
		Vector2(184.0 * scale, 176.0 * scale)
	)


func _update_passthrough(force: bool) -> void:
	if is_left_button_held or _menu_open or DisplayServer.get_name() == "headless":
		return
	var buddy_viewport_pos := _buddy_viewport_position()
	if not force and buddy_viewport_pos.distance_to(_last_passthrough_pos) <= PASSTHROUGH_MOVE_THRESHOLD:
		return

	_last_passthrough_pos = buddy_viewport_pos
	var rect := _get_buddy_hit_rect()
	DisplayServer.window_set_mouse_passthrough(PackedVector2Array([
		rect.position,
		Vector2(rect.end.x, rect.position.y),
		rect.end,
		Vector2(rect.position.x, rect.end.y),
	]))


func _clamp_to_desktop(pos: Vector2) -> Vector2:
	var viewport_size := _get_viewport_size()
	return Vector2(
		clampf(pos.x, 82.0, maxf(82.0, viewport_size.x - 82.0)),
		clampf(pos.y, 112.0, maxf(112.0, viewport_size.y - 82.0))
	)


func _get_viewport_size() -> Vector2:
	var size := get_viewport_rect().size
	if size.x <= 0.0 or size.y <= 0.0:
		return Vector2(1280.0, 720.0)
	return size


func _clamp_window_position(pos: Vector2i) -> Vector2i:
	var max_x: int = _usable_rect.position.x + max(0, _usable_rect.size.x - PET_WINDOW_SIZE.x)
	var max_y: int = _usable_rect.position.y + max(0, _usable_rect.size.y - PET_WINDOW_SIZE.y)
	return Vector2i(
		clampi(pos.x, _usable_rect.position.x, max_x),
		clampi(pos.y, _usable_rect.position.y, max_y)
	)


func _buddy_viewport_position() -> Vector2:
	var viewport := buddy.get_viewport()
	if viewport == null:
		return buddy.global_position
	return viewport.get_canvas_transform() * buddy.global_position


func _set_buddy_viewport_position(viewport_pos: Vector2) -> void:
	var viewport := buddy.get_viewport()
	if viewport == null:
		buddy.global_position = viewport_pos
		return
	buddy.global_position = viewport.get_canvas_transform().affine_inverse() * viewport_pos


func _on_buddy_state_changed(_new_s: BuddyAnimationController.State, _prev_s: BuddyAnimationController.State) -> void:
	_update_fps_budget()


func _on_buddy_interaction_changed(_new_s: BuddyMouseInteraction.InteractionState, _prev_s: BuddyMouseInteraction.InteractionState) -> void:
	_update_fps_budget()


func _update_fps_budget() -> void:
	if is_left_button_held:
		Engine.max_fps = 60
		return
	var state := buddy.get_state()
	var active_animation := (
		state == BuddyAnimationController.State.WALK
		or state == BuddyAnimationController.State.RUN
		or state == BuddyAnimationController.State.SURPRISED
		or state == BuddyAnimationController.State.PET
		or buddy.get_state_name() == "PAW_REACH"
	)
	if active_animation:
		Engine.max_fps = 60
	else:
		Engine.max_fps = 30
