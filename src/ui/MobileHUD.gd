# MobileHUD.gd
extends Control

const SAFE_AREA_MARGIN: float = 24.0
const THUMB_RADIUS: float = 48.0
const STICK_TOUCH_SIZE := Vector2(220.0, 220.0)
const RADIAL_TRIGGER_RATIO: float = 0.25
const TARGET_FPS: int = 60
const ACTION_BUTTONS := {
	"JumpButton": "jump",
	"DashButton": "dash",
	"FireButton": "shoot",
	"MeleeButton": "melee",
	"BashButton": "bash",
	"GrappleButton": "grapple",
	"ReloadButton": "reload",
	"SwapButton": "swap_weapon",
}

@onready var _left_stick: Control = $LeftStick
@onready var _right_stick: Control = $RightStick
@onready var _radial: Control = $QuickSpellRadial
@onready var _top_strip: Control = $TopStrip
@onready var _action_buttons: GridContainer = $ActionButtons

var _left_vector := Vector2.ZERO
var _right_vector := Vector2.ZERO
var _left_touch_id: int = -1
var _right_touch_id: int = -1
var _left_origin := Vector2.ZERO
var _right_origin := Vector2.ZERO
var _right_press_time: int = 0
var _right_press_pos := Vector2.ZERO
var _using_gamepad: bool = false
var _pressed_actions: Array[String] = []

signal aim_vector_changed(vector: Vector2)
signal move_vector_changed(vector: Vector2)
signal jump_requested()

const JUMP_TAP_MAX_DIST: float = 24.0
const JUMP_TAP_MAX_TIME: float = 0.18

func _ready() -> void:
	Engine.max_fps = TARGET_FPS
	add_to_group("mobile_hud")
	_connect_action_buttons()
	_apply_safe_area()
	_update_gamepad_detection()

func _exit_tree() -> void:
	for action in _pressed_actions:
		Input.action_release(action)
	_pressed_actions.clear()

func _process(_delta: float) -> void:
	_update_gamepad_detection()
	if _using_gamepad:
		var device := 0
		_left_vector = _clamp_stick(Vector2(Input.get_joy_axis(device, JOY_AXIS_LEFT_X), Input.get_joy_axis(device, JOY_AXIS_LEFT_Y)))
		_right_vector = _clamp_stick(Vector2(Input.get_joy_axis(device, JOY_AXIS_RIGHT_X), Input.get_joy_axis(device, JOY_AXIS_RIGHT_Y)))
	else:
		_read_touch_vectors()
	move_vector_changed.emit(_left_vector)
	aim_vector_changed.emit(_right_vector)
	queue_redraw()

func _draw() -> void:
	_draw_stick(_left_stick, _left_touch_id, _left_origin, _left_vector)
	_draw_stick(_right_stick, _right_touch_id, _right_origin, _right_vector)

func _draw_stick(stick: Control, touch_id: int, origin: Vector2, vector: Vector2) -> void:
	var center: Vector2 = origin if touch_id >= 0 else stick.get_global_rect().get_center()
	draw_circle(center, THUMB_RADIUS + 18.0, Color(0.06, 0.1, 0.13, 0.48))
	draw_circle(center, THUMB_RADIUS, Color(0.2, 0.34, 0.4, 0.36))
	draw_circle(center + vector * THUMB_RADIUS, 20.0, Color(0.48, 0.8, 0.85, 0.82))

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if _left_touch_id < 0 and _is_point_in_control(touch.position, _left_stick):
				_left_touch_id = touch.index
				_left_origin = touch.position
				_left_vector = Vector2.ZERO
			elif _right_touch_id < 0 and _is_point_in_control(touch.position, _right_stick):
				_right_touch_id = touch.index
				_right_origin = touch.position
				_right_vector = Vector2.ZERO
				_right_press_time = Time.get_ticks_msec()
				_right_press_pos = touch.position
		else:
			if touch.index == _left_touch_id:
				_left_touch_id = -1
				_left_vector = Vector2.ZERO
			if touch.index == _right_touch_id:
				_right_touch_id = -1
				_right_vector = Vector2.ZERO
				_try_jump_tap(touch.position)
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _left_touch_id:
			_left_vector = _stick_vector(drag.position, _left_origin)
		elif drag.index == _right_touch_id:
			_right_vector = _stick_vector(drag.position, _right_origin)

# A quick tap on the right stick (minimal drag, short hold) requests a jump.
# A real aim gesture holds and drags, so it won't be misread as a jump.
func _try_jump_tap(release_pos: Vector2) -> void:
	var elapsed_seconds: float = float(Time.get_ticks_msec() - _right_press_time) / 1000.0
	var drag_dist := release_pos.distance_to(_right_press_pos)
	if elapsed_seconds <= JUMP_TAP_MAX_TIME and drag_dist <= JUMP_TAP_MAX_DIST:
		jump_requested.emit()

func _update_gamepad_detection() -> void:
	_using_gamepad = Input.get_connected_joypads().size() > 0

func _connect_action_buttons() -> void:
	for button_name in ACTION_BUTTONS:
		var button := _action_buttons.get_node(button_name) as Button
		var action: String = ACTION_BUTTONS[button_name]
		if not InputMap.has_action(action):
			push_error("MobileHUD: input action is not configured: " + action)
			continue
		button.button_down.connect(_press_action.bind(action))
		button.button_up.connect(_release_action.bind(action))

func _press_action(action: String) -> void:
	if not _pressed_actions.has(action):
		_pressed_actions.append(action)
	Input.action_press(action)

func _release_action(action: String) -> void:
	_pressed_actions.erase(action)
	Input.action_release(action)

func _read_touch_vectors() -> void:
	# Screen-touch vectors are updated by _input().
	# Keep this function as a no-op unless additional touch state is available.
	pass

func _stick_vector(point: Vector2, origin: Vector2) -> Vector2:
	var offset := point - origin
	if offset.length() > THUMB_RADIUS:
		offset = offset.normalized() * THUMB_RADIUS
	return offset / THUMB_RADIUS

func _is_point_in_control(point: Vector2, control: Control) -> bool:
	return control.get_global_rect().has_point(point)

func _clamp_stick(vec: Vector2) -> Vector2:
	if vec.length() > 1.0:
		return vec.normalized()
	return vec

func _apply_safe_area() -> void:
	var safe := DisplayServer.get_display_safe_area()
	var viewport := get_viewport_rect().size
	var safe_rect := Rect2(Vector2.ZERO, viewport)
	var window_size := Vector2(DisplayServer.window_get_size())
	if safe.size.x > 0 and safe.size.y > 0 and window_size.x > 0 and window_size.y > 0:
		var scale := viewport / window_size
		safe_rect = Rect2(Vector2(safe.position) * scale, Vector2(safe.size) * scale)
	var safe_start: Vector2 = safe_rect.position.clamp(Vector2.ZERO, viewport)
	var safe_end: Vector2 = safe_rect.end.clamp(Vector2.ZERO, viewport)
	if safe_end.x <= safe_start.x or safe_end.y <= safe_start.y:
		safe_start = Vector2.ZERO
		safe_end = viewport
	safe_rect = Rect2(safe_start, safe_end - safe_start)
	# Clamp the top strip so it stays on-screen even when the safe area
	# is narrower than the strip's 480px width.
	var top_x: float = clampf(safe_rect.position.x, 0.0, maxf(0.0, viewport.x - 480.0))
	if _top_strip != null:
		_top_strip.position = Vector2(top_x, safe_rect.position.y + SAFE_AREA_MARGIN)
	var bottom := minf(viewport.y - SAFE_AREA_MARGIN, safe_rect.end.y - SAFE_AREA_MARGIN)
	if _left_stick != null:
		_left_stick.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		_left_stick.position = Vector2(safe_rect.position.x + SAFE_AREA_MARGIN, bottom - STICK_TOUCH_SIZE.y)
		_left_stick.size = STICK_TOUCH_SIZE
	if _right_stick != null:
		_right_stick.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		_right_stick.position = Vector2(
			maxf(safe_rect.position.x + SAFE_AREA_MARGIN, safe_rect.end.x - STICK_TOUCH_SIZE.x * 3.1),
			bottom - STICK_TOUCH_SIZE.y
		)
		_right_stick.size = STICK_TOUCH_SIZE

func vibrate(duration_ms: int) -> void:
	if duration_ms > 0:
		Input.vibrate_handheld(duration_ms)

func get_move_vector() -> Vector2:
	return _left_vector

func get_aim_vector() -> Vector2:
	return _right_vector

func is_radial_flick_active() -> bool:
	return _right_vector.length() > RADIAL_TRIGGER_RATIO
