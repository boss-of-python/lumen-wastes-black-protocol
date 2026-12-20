extends Control

const OPERATOR_SCENE := preload("res://src/visuals/TacticalOperator3D.tscn")

@onready var _viewport: SubViewport = $ViewportContainer/Viewport
@onready var _world: Node3D = $ViewportContainer/Viewport/World

var _operators: Dictionary = {}
var _registered_actors: Dictionary = {}
var _flash_light: OmniLight3D
var _flash_timer := 0.0


func _ready() -> void:
	add_to_group("combat_stage_3d")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_light = $ViewportContainer/Viewport/World/MuzzleLight
	if DisplayServer.get_name() == "headless":
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	else:
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func register_actor(actor: Node2D, view: Node2D) -> void:
	if not is_instance_valid(actor) or _registered_actors.has(actor):
		return
	_registered_actors[actor] = true
	if DisplayServer.get_name() == "headless":
		return
	var operator := OPERATOR_SCENE.instantiate() as Node3D
	_world.add_child(operator)
	operator.call("configure", actor, actor.has_method("get_aim_direction"))
	_operators[actor] = {"model": operator, "view": view}

func get_registered_actor_count() -> int:
	return _registered_actors.size()

func get_operator_for(actor: Node2D) -> Node3D:
	var entry: Dictionary = _operators.get(actor, {})
	return entry.get("model") as Node3D


func unregister_actor(actor: Node2D) -> void:
	_registered_actors.erase(actor)
	var entry: Dictionary = _operators.get(actor, {})
	var operator := entry.get("model") as Node3D
	if is_instance_valid(operator):
		operator.queue_free()
	_operators.erase(actor)


func play_recoil(actor: Node2D) -> void:
	var operator := get_operator_for(actor)
	if operator != null:
		operator.call("play_recoil")
	_flash_timer = 0.06


func _process(delta: float) -> void:
	_flash_timer = maxf(0.0, _flash_timer - delta)
	_flash_light.light_energy = 4.0 if _flash_timer > 0.0 else 0.0
	var view_size := get_viewport_rect().size
	if view_size.x <= 0.0 or view_size.y <= 0.0:
		return
	var scale_factor := Vector2(_viewport.size) / view_size
	for actor in _operators.keys():
		var entry: Dictionary = _operators[actor]
		var operator := entry.get("model") as Node3D
		if not is_instance_valid(actor) or not is_instance_valid(operator):
			unregister_actor(actor)
			continue
		var screen_position: Vector2 = actor.get_global_transform_with_canvas().origin * scale_factor
		operator.position = Vector3(
			screen_position.x - float(_viewport.size.x) * 0.5,
			float(_viewport.size.y) * 0.5 - screen_position.y,
			0.0
		)
