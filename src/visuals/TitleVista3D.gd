extends SubViewportContainer

const SHARD_ORBIT_SPEEDS := [0.72, -0.54, 0.91]

@onready var _camera: Camera3D = $Viewport/World/Camera3D
@onready var _key_light: DirectionalLight3D = $Viewport/World/KeyLight
@onready var _luma: MeshInstance3D = $Viewport/World/Luma
@onready var _halo: MeshInstance3D = $Viewport/World/Luma/Halo
@onready var _monolith: MeshInstance3D = $Viewport/World/CentralMonolith

var animation_time := 0.0
var _camera_origin := Vector3.ZERO
var _luma_origin := Vector3.ZERO
var _monolith_rotation := Vector3.ZERO
var _shards: Array[MeshInstance3D] = []
var _shard_origins: Array[Vector3] = []


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		$Viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_camera_origin = _camera.position
	_luma_origin = _luma.position
	_monolith_rotation = _monolith.rotation
	for index in range(SHARD_ORBIT_SPEEDS.size()):
		var shard := get_node("Viewport/World/OrbitShard%d" % index) as MeshInstance3D
		_shards.append(shard)
		_shard_origins.append(shard.position)


func _process(delta: float) -> void:
	animation_time += delta
	var t := animation_time
	_camera.position = _camera_origin + Vector3(sin(t * 0.22) * 0.18, sin(t * 0.31) * 0.08, 0.0)
	_camera.rotation_degrees.y = sin(t * 0.19) * 0.8
	_luma.position = _luma_origin + Vector3(cos(t * 0.68) * 0.14, sin(t * 1.25) * 0.24, sin(t * 0.83) * 0.1)
	_luma.rotation.y = t * 0.48
	var pulse := 1.0 + sin(t * 2.7) * 0.075
	_luma.scale = Vector3.ONE * pulse
	_halo.rotation_degrees.z = t * 32.0
	_halo.rotation_degrees.x = 68.0 + sin(t * 0.7) * 9.0
	_monolith.rotation = _monolith_rotation + Vector3(0.0, sin(t * 0.16) * 0.035, 0.0)
	_key_light.light_energy = 1.2 + sin(t * 1.4) * 0.12

	for index in range(_shards.size()):
		var shard := _shards[index]
		var phase := float(index) * TAU / float(_shards.size())
		var orbit: float = t * SHARD_ORBIT_SPEEDS[index] + phase
		shard.position = _shard_origins[index] + Vector3(cos(orbit) * 0.12, sin(orbit * 1.4) * 0.16, sin(orbit) * 0.08)
		shard.rotation = Vector3(orbit * 0.55, orbit, orbit * 0.8)
