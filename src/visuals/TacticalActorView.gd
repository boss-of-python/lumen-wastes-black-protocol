extends Node2D

var _operator: Node3D
var _tracer: Line2D
var _tracer_time := 0.0
var _actor: Node2D


func _ready() -> void:
	_actor = get_parent() as Node2D
	var player_controlled := _actor.has_method("get_aim_direction")
	if DisplayServer.get_name() == "headless":
		$PortraitFrame.visible = false
		$PortraitFrame/Viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	else:
		_operator = $PortraitFrame/Viewport/World/TacticalOperator
		_operator.call("configure", _actor, player_controlled)
	_tracer = Line2D.new()
	_tracer.name = "MuzzleTracer"
	_tracer.width = 3.2
	_tracer.default_color = Color(1.0, 0.76, 0.34, 0.92)
	_tracer.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_tracer.end_cap_mode = Line2D.LINE_CAP_ROUND
	_tracer.visible = false
	add_child(_tracer)

	if player_controlled:
		var combat := _actor.get_node_or_null("CombatController")
		if combat != null and combat.has_signal("weapon_fired"):
			combat.weapon_fired.connect(_on_weapon_fired)


func _process(delta: float) -> void:
	_tracer_time = maxf(0.0, _tracer_time - delta)
	_tracer.visible = _tracer_time > 0.0
	if _tracer.visible:
		_tracer.default_color.a = clampf(_tracer_time / 0.09, 0.0, 1.0)


func _on_weapon_fired(_weapon_id: String) -> void:
	if is_instance_valid(_operator):
		_operator.call("play_recoil")
	var direction := Vector2.RIGHT
	if _actor.has_method("get_aim_direction"):
		direction = _actor.call("get_aim_direction").normalized()
	if direction.length_squared() < 0.1:
		direction = Vector2.RIGHT
	var origin := Vector2(0.0, -27.0) + direction * 13.0
	_tracer.points = PackedVector2Array([origin, origin + direction * 190.0])
	_tracer_time = 0.09
	_tracer.visible = true
