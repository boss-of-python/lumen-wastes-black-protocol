# Player.gd
# Tuned Ori-grade movement, Skeleton2D IK aiming, scarf Verlet physics,
# dual reloads, and ability-reset rules. Godot 4 CharacterBody2D.
extends CharacterBody2D

const GRAVITY: float = 1180.0
const MAX_RUN_SPEED: float = 265.0
const MAX_RUN_SPEED_TITAN: float = 290.0
const JUMP_VELOCITY: float = -475.0
const WALL_KICK_VELOCITY: Vector2 = Vector2(340.0, -460.0)
const WALL_SLIDE_MAX_VY: float = 120.0
const COYOTE_TIME: float = 0.12
const JUMP_BUFFER: float = 0.12
const WALL_SLIDE_GRACE: float = 0.05
const DOUBLE_JUMP_COUNT: int = 2
const DOUBLE_JUMP_COUNT_TRIPLE: int = 3
const PHASE_DASH_SPEED: float = 640.0
const PHASE_DASH_DURATION: float = 0.16
const PHASE_DASH_IFRAMES: float = 0.24
const PHASE_DASH_COOLDOWN: float = 0.65

const PHYSICS_LAYER_PLAYER: int = 1
const FIRE_LAYER_PLAYER: int = 4

# Aim / utility tuning.
const AIM_DISTANCE: float = 220.0
const INTERACT_RANGE: float = 80.0
const MEDKIT_HEAL: float = 40.0
const MEDKIT_COOLDOWN: float = 4.0
const NVG_TINT: Color = Color(0.45, 0.85, 0.55, 0.55)

@onready var _anim_player: AnimationPlayer = $AnimationPlayer if has_node("AnimationPlayer") else null
@onready var _skeleton: Skeleton2D = $Skeleton2D if has_node("Skeleton2D") else null
@onready var _scarf_point: Node2D = $ScarfPoint if has_node("ScarfPoint") else null
@onready var _wall_ray: RayCast2D = $WallRay if has_node("WallRay") else null
@onready var _sprite: Sprite2D = $Sprite if has_node("Sprite") else null

var max_hp: float = 100.0
var hp: float = 100.0
var is_titan_form: bool = false
var triple_jump_unlocked: bool = false
var wall_jump_unlocked: bool = false
var dash_unlocked: bool = false

var _velocity := Vector2.ZERO
var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _air_jumps_used: int = 0
var _dash_cooldown: float = 0.0
var _dash_timer: float = 0.0
var _iframes: float = 0.0
var _facing: int = 1
var _on_wall_left: bool = false
var _on_wall_right: bool = false
var _wall_slide_timer: float = 0.0
var _was_on_wall: bool = false
var _scarf_pos := Vector2.ZERO
var _scarf_vel := Vector2.ZERO
var _velocity_locked: bool = false

# ---- Aim / interact / utility state ----
var _nvg_active: bool = false
var _focus_active: bool = false
var _medkit_cooldown: float = 0.0
var _aim_vector := Vector2.ZERO
var _mobile_move_vector := Vector2.ZERO
var _mobile_aim_vector := Vector2.ZERO

signal air_jump_reset()
signal dash_executed()
signal interact_triggered()
signal medkit_used()

func _ready() -> void:
	add_to_group("player")
	set_physics_process(true)
	# Defer so MobileHUD (a sibling) has finished its own _ready() and joined
	# the "mobile_hud" group before we look it up.
	call_deferred("_connect_mobile_hud")
	if _wall_ray == null:
		_wall_ray = RayCast2D.new()
		_wall_ray.name = "WallRay"
		_wall_ray.enabled = true
		_wall_ray.collision_mask = ~PHYSICS_LAYER_PLAYER
		add_child(_wall_ray)

# Bridge the mobile touch-stick HUD to this player. MobileHUD is a sibling
# node under the level scene; locate it via its group, falling back to a
# recursive search from the tree root. Its move/aim vectors feed movement
# and aiming so touch controls are fully usable.
func _connect_mobile_hud() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var hud: Control = tree.get_first_node_in_group("mobile_hud") as Control
	if hud == null or not hud.has_signal("move_vector_changed"):
		return
	hud.move_vector_changed.connect(_on_mobile_move_changed)
	hud.aim_vector_changed.connect(_on_mobile_aim_changed)
	if hud.has_signal("jump_requested"):
		hud.jump_requested.connect(_on_mobile_jump_requested)

func _on_mobile_jump_requested() -> void:
	_jump_buffer_timer = JUMP_BUFFER

func _on_mobile_move_changed(vector: Vector2) -> void:
	_mobile_move_vector = vector

func _on_mobile_aim_changed(vector: Vector2) -> void:
	_mobile_aim_vector = vector

func _physics_process(delta: float) -> void:
	if TimeManager == null:
		# Allow headless/test runs without the autoload.
		_apply_gravity(delta)
		_move_and_slide_local(delta)
		return

	_handle_time_scale(delta)
	_handle_input(delta)
	_handle_movement(delta)
	_handle_scarf(delta)

# ---------------------------------------------------------------------------
# Time scale handling
# ---------------------------------------------------------------------------
func _handle_time_scale(delta: float) -> void:
	var scale: float = TimeManager.get_time_scale() if TimeManager != null else 1.0
	_tick(delta * scale)

# NOTE: _tick holds the per-frame logic so time-scale scaling works.
func _tick(delta: float) -> void:
	_update_timers(delta)
	_update_i_frames(delta)

func _update_timers(delta: float) -> void:
	_coyote_timer = max(0.0, _coyote_timer - delta)
	_jump_buffer_timer = max(0.0, _jump_buffer_timer - delta)
	_dash_cooldown = max(0.0, _dash_cooldown - delta)
	_dash_timer = max(0.0, _dash_timer - delta)
	_wall_slide_timer = max(0.0, _wall_slide_timer - delta)

func _update_i_frames(delta: float) -> void:
	_iframes = max(0.0, _iframes - delta)

# ---------------------------------------------------------------------------
# Input
# ---------------------------------------------------------------------------
func _handle_input(delta: float) -> void:
	# Jump buffering.
	if Input.is_action_just_pressed("jump"):
		_jump_buffer_timer = JUMP_BUFFER

	# Phase-Dash.
	if dash_unlocked and Input.is_action_just_pressed("dash") and _dash_cooldown <= 0.0 \
			and not  _is_dashing():
		_start_dash()

	# Utility timers.
	_medkit_cooldown = max(0.0, _medkit_cooldown - delta)

	# ---- Aim (arrow keys / mobile right stick) ----
	_update_aim_vector()
	if _aim_vector.length() > 0.0 and (_skeleton != null):
		var aim_world := global_position + _aim_vector * AIM_DISTANCE
		aim_towards(aim_world)

	# ---- Interact (E) ----
	if Input.is_action_just_pressed("interact"):
		_try_interact()

	# ---- Medkit (M) ----
	if Input.is_action_just_pressed("medkit") and _medkit_cooldown <= 0.0 and hp < max_hp:
		heal(MEDKIT_HEAL)
		_medkit_cooldown = MEDKIT_COOLDOWN
		medkit_used.emit()

	# ---- Night Vision toggle (N) ----
	if Input.is_action_just_pressed("nvg_toggle"):
		_nvg_active = not _nvg_active
		_apply_nvg_tint()

	# ---- Focus mode toggle (F) ----
	if Input.is_action_just_pressed("focus"):
		_focus_active = not _focus_active
		if TimeManager != null:
			if _focus_active:
				TimeManager.activate_focus_slow_mo()
			else:
				TimeManager.release_slow_mo()

	# Kinetic Bash / Grapple / Melee delegate to CombatController.
	if has_node("/root/CombatController"):
		pass  # CombatController reads input directly.

# ---------------------------------------------------------------------------
# Movement
# ---------------------------------------------------------------------------
func _handle_movement(delta: float) -> void:
	var input_x := _get_input_x()

	# Horizontal acceleration — skipped while an external system (dash,
	# bash launch, grapple zip) has locked the velocity.
	if not  _velocity_locked:
		var target_speed := MAX_RUN_SPEED_TITAN if is_titan_form else MAX_RUN_SPEED
		if input_x != 0.0:
			_facing = 1 if input_x > 0.0 else -1
			_velocity.x = _approach(_velocity.x, input_x * target_speed, 2400.0 * delta)
		else:
			_velocity.x = _approach(_velocity.x, 0.0, 2000.0 * delta)

	# Wall detection.
	_update_wall_state()

	# Gravity with wall-slide clamp.
	if not  is_on_floor():
		_velocity.y += GRAVITY * delta
		if _on_wall_left or _on_wall_right:
			# Start the wall-slide grace timer only on the initial contact
			# frame. Refreshing it every frame would prevent the timer from
			# ever expiring, making the grace period meaningless.
			if not _was_on_wall:
				_wall_slide_timer = WALL_SLIDE_GRACE
			_was_on_wall = true
			if _wall_slide_timer > 0.0 and _velocity.y > WALL_SLIDE_MAX_VY:
				_velocity.y = WALL_SLIDE_MAX_VY
	else:
		_was_on_wall = false

	# Jump execution (buffered + coyote).
	var jump_consumed: bool = false
	if _jump_buffer_timer > 0.0:
		if is_on_floor() or _coyote_timer > 0.0:
			_perform_jump()
			_jump_buffer_timer = 0.0
			jump_consumed = true
		elif _air_jumps_used < _max_air_jumps():
			_perform_jump()
			_jump_buffer_timer = 0.0
			jump_consumed = true

	if is_on_floor():
		_coyote_timer = COYOTE_TIME
		_air_jumps_used = 0
		_on_wall_left = false
		_on_wall_right = false

	# Wall-kick. Only fires if the jump press wasn't already consumed by
	# the jump-buffer logic above, so a single press triggers one action.
	if not jump_consumed and Input.is_action_just_pressed("jump") and (_on_wall_left or _on_wall_right):
		if wall_jump_unlocked and not is_on_floor():
			_velocity = _facing * WALL_KICK_VELOCITY
			_air_jumps_used = _max_air_jumps() - 1
			_jump_buffer_timer = 0.0

	# Commit velocity.
	velocity = _velocity
	move_and_slide()
	# Release the velocity lock once the dash is over so normal input resumes.
	if not  _is_dashing():
		_velocity_locked = false

func _get_input_x() -> float:
	var x := 0.0
	if Input.is_action_pressed("move_left"):
		x -= 1.0
	if Input.is_action_pressed("move_right"):
		x += 1.0
	# Mobile touch-stick movement supplements keyboard/gamepad.
	if _mobile_move_vector.x > 0.2:
		x = 1.0 if x <= 0.0 else x
	elif _mobile_move_vector.x < -0.2:
		x = -1.0 if x >= 0.0 else x
	return x

func _max_air_jumps() -> int:
	return DOUBLE_JUMP_COUNT_TRIPLE if triple_jump_unlocked else DOUBLE_JUMP_COUNT

func _perform_jump() -> void:
	_velocity.y = JUMP_VELOCITY
	if not  is_on_floor():
		_air_jumps_used += 1
	_coyote_timer = 0.0

# ---------------------------------------------------------------------------
# Phase-Dash
# ---------------------------------------------------------------------------
func _is_dashing() -> bool:
	return _dash_timer > 0.0

func _start_dash() -> void:
	_dash_timer = PHASE_DASH_DURATION
	_iframes = PHASE_DASH_IFRAMES
	_dash_cooldown = PHASE_DASH_COOLDOWN
	set_external_velocity(Vector2(_facing * PHASE_DASH_SPEED, _velocity.y))
	dash_executed.emit()

# Public: set velocity and lock it so _handle_movement won't overwrite it
# this frame (used by dash, Kinetic Bash launch, and Grapple zip).
# Named set_external_velocity to avoid overriding CharacterBody2D.set_velocity.
func set_external_velocity(vel: Vector2) -> void:
	_velocity = vel
	_velocity_locked = true

# ---------------------------------------------------------------------------
# Ability reset (mid-air melee hit, bash, grapple)
# ---------------------------------------------------------------------------
func reset_air_ability() -> void:
	_air_jumps_used = 0
	_dash_cooldown = 0.0
	_coyote_timer = 0.0
	air_jump_reset.emit()

func _apply_gravity(delta: float) -> void:
	if not  is_on_floor():
		_velocity.y += GRAVITY * delta

func _move_and_slide_local(delta: float) -> void:
	velocity = _velocity
	move_and_slide()

# ---------------------------------------------------------------------------
# Wall state
# ---------------------------------------------------------------------------
func _update_wall_state() -> void:
	_on_wall_left = false
	_on_wall_right = false
	if not  is_on_floor():
		var left := _wall_query(Vector2(-2.0, 0.0))
		var right := _wall_query(Vector2(2.0, 0.0))
		_on_wall_left = left
		_on_wall_right = right

func _wall_query(offset: Vector2) -> bool:
	if _wall_ray == null:
		return false
	# RayCast2D position is relative to its parent (this player node),
	# so use the offset directly rather than the global position.
	_wall_ray.position = offset
	_wall_ray.target_position = Vector2(offset.x * 3.0, 0.0)
	# A RayCast2D needs at least one physics tick to process after being
	# added to the tree; force an immediate update before querying.
	_wall_ray.force_raycast_update()
	return _wall_ray.is_colliding()

# ---------------------------------------------------------------------------
# Scarf Verlet
# ---------------------------------------------------------------------------
func _handle_scarf(delta: float) -> void:
	if _scarf_point == null:
		return
	var target: Vector2 = global_position + Vector2(_facing * 14.0, -8.0)
	var dir := target - _scarf_pos
	_scarf_vel += dir * 28.0 * delta
	_scarf_vel *= 0.88
	_scarf_pos += _scarf_vel * delta
	_scarf_point.global_position = _scarf_pos

# ---------------------------------------------------------------------------
# IK aiming
# ---------------------------------------------------------------------------
func aim_towards(world_point: Vector2) -> void:
	if _skeleton == null or _skeleton.get_bone_count() < 2:
		return
	var aim_dir := world_point - global_position
	var bone_idx: int = _skeleton.find_bone("aim_bone")
	if bone_idx >= 0:
		var angle := aim_dir.angle()
		_skeleton.set_bone_pose_rotation(bone_idx, angle)

# Build the aim vector from arrow keys, falling back to the mobile aim stick
# when no keyboard/gamepad aim input is present.
func _update_aim_vector() -> void:
	var x := 0.0
	var y := 0.0
	if Input.is_action_pressed("aim_left"):
		x -= 1.0
	if Input.is_action_pressed("aim_right"):
		x += 1.0
	if Input.is_action_pressed("aim_up"):
		y -= 1.0
	if Input.is_action_pressed("aim_down"):
		y += 1.0
	if x != 0.0 or y != 0.0:
		_aim_vector = Vector2(x, y).normalized()
	elif _mobile_aim_vector.length() > 0.05:
		_aim_vector = _mobile_aim_vector
	else:
		_aim_vector = Vector2.ZERO

# Interact: face the nearest interactable within range and emit a signal so
# scene-specific logic (terminals, chests, NPCs) can react.
func _try_interact() -> void:
	var targets := _find_interactables()
	if targets.is_empty():
		return
	var best: Node = null
	var best_dist := INTERACT_RANGE
	for node in targets:
		var d := global_position.distance_to(node.global_position)
		if d < best_dist:
			best_dist = d
			best = node
	if best != null:
		if _skeleton != null and _aim_vector.length() > 0.0:
			aim_towards(global_position + _aim_vector * AIM_DISTANCE)
		if best.has_method("on_interacted"):
			best.call("on_interacted", global_position)
		interact_triggered.emit(best)

func _find_interactables() -> Array:
	if get_tree() == null:
		return []
	return get_tree().get_nodes_in_group("interactable")

# Night-vision tint overlay via the sprite's modulate color.
func _apply_nvg_tint() -> void:
	if _sprite == null:
		return
	_sprite.modulate = NVG_TINT if _nvg_active else Color(1.0, 1.0, 1.0, 1.0)

# ---------------------------------------------------------------------------
# Combat interface
# ---------------------------------------------------------------------------
func take_damage(amount: float) -> bool:
	if _iframes > 0.0:
		return false
	hp = max(0.0, hp - amount)
	return true

func heal(amount: float) -> void:
	hp = min(max_hp, hp + amount)

func is_alive() -> bool:
	return hp > 0.0

func _approach(current: float, target: float, max_step: float) -> float:
	if current < target:
		return min(current + max_step, target)
	return max(current - max_step, target)
