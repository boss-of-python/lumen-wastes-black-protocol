extends Node2D

var _actor: Node2D
var _tracer: Line2D
var _tracer_time := 0.0


func _ready() -> void:
	_actor = get_parent() as Node2D
	_tracer = Line2D.new()
	_tracer.name = "MuzzleTracer"
	_tracer.width = 3.2
	_tracer.default_color = Color(1.0, 0.76, 0.34, 0.92)
	_tracer.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_tracer.end_cap_mode = Line2D.LINE_CAP_ROUND
	_tracer.visible = false
	add_child(_tracer)
	if _actor.has_method("get_aim_direction"):
		var combat := _actor.get_node_or_null("CombatController")
		if combat != null and combat.has_signal("weapon_fired"):
			combat.weapon_fired.connect(_on_weapon_fired)
	call_deferred("_register_with_stage")


func _exit_tree() -> void:
	var stage := get_tree().get_first_node_in_group("combat_stage_3d")
	if stage != null and is_instance_valid(_actor):
		stage.call("unregister_actor", _actor)


func _register_with_stage() -> void:
	if not is_instance_valid(_actor) or not is_inside_tree():
		return
	var stage := get_tree().get_first_node_in_group("combat_stage_3d")
	if stage != null:
		stage.call("register_actor", _actor, self)


func _process(delta: float) -> void:
	_tracer_time = maxf(0.0, _tracer_time - delta)
	_tracer.visible = _tracer_time > 0.0
	if _tracer.visible:
		_tracer.default_color.a = clampf(_tracer_time / 0.09, 0.0, 1.0)


func _on_weapon_fired(_weapon_id: String) -> void:
	var stage := get_tree().get_first_node_in_group("combat_stage_3d")
	if stage != null:
		stage.call("play_recoil", _actor)
	var direction := Vector2.RIGHT
	if _actor.has_method("get_aim_direction"):
		direction = _actor.call("get_aim_direction").normalized()
	if direction.length_squared() < 0.1:
		direction = Vector2.RIGHT
	var origin := Vector2(0.0, -27.0) + direction * 13.0
	_tracer.points = PackedVector2Array([origin, origin + direction * 190.0])
	_tracer_time = 0.09
	_tracer.visible = true
