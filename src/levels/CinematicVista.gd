extends Node2D

const VIEW_SIZE := Vector2i(1280, 720)
const ROCK_SCENE_PATH := "res://assets/models/moon_rock_01/moon_rock_01_1k.gltf"

var _backdrop: Sprite2D
var _render_viewport: SubViewport

func _ready() -> void:
	z_index = -100
	_build_vista()
	get_viewport().size_changed.connect(_resize_backdrop)
	_resize_backdrop()

func _build_vista() -> void:
	_render_viewport = SubViewport.new()
	_render_viewport.name = "CinematicViewport"
	_render_viewport.size = VIEW_SIZE
	_render_viewport.own_world_3d = true
	_render_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_render_viewport)

	var world := Node3D.new()
	world.name = "VistaWorld"
	_render_viewport.add_child(world)
	_add_environment(world)
	_add_lighting(world)
	_add_stars(world)
	_add_planet(world)
	_add_terrain(world)
	_add_rocks(world)
	_add_ruins(world)
	_add_camera(world)

	_backdrop = Sprite2D.new()
	_backdrop.name = "Backdrop"
	_backdrop.centered = false
	_backdrop.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_backdrop.texture = _render_viewport.get_texture()
	_backdrop.z_index = -100
	add_child(_backdrop)

func _add_environment(world: Node3D) -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.018, 0.04, 0.10)
	sky_material.sky_horizon_color = Color(0.58, 0.22, 0.12)
	sky_material.ground_bottom_color = Color(0.018, 0.018, 0.03)
	sky_material.ground_horizon_color = Color(0.17, 0.09, 0.08)
	sky_material.sun_angle_max = 18.0
	var sky := Sky.new()
	sky.sky_material = sky_material

	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.42, 0.48, 0.66)
	environment.ambient_light_energy = 0.42
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC

	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	world.add_child(world_environment)

func _add_lighting(world: Node3D) -> void:
	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-34.0, -26.0, -18.0)
	key_light.light_color = Color(1.0, 0.58, 0.34)
	key_light.light_energy = 1.65
	key_light.shadow_enabled = false
	world.add_child(key_light)

	var rim_light := OmniLight3D.new()
	rim_light.position = Vector3(0.0, 1.5, 1.0)
	rim_light.light_color = Color(0.18, 0.68, 0.82)
	rim_light.light_energy = 1.2
	rim_light.omni_range = 28.0
	world.add_child(rim_light)

func _add_stars(world: Node3D) -> void:
	var star_mesh := SphereMesh.new()
	star_mesh.radius = 0.045
	star_mesh.height = 0.09
	var star_material := StandardMaterial3D.new()
	star_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	star_material.albedo_color = Color(0.74, 0.86, 1.0)
	star_material.emission_enabled = true
	star_material.emission = Color(0.35, 0.6, 1.0)
	star_material.emission_energy_multiplier = 1.4

	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = star_mesh
	multimesh.instance_count = 96
	var rng := RandomNumberGenerator.new()
	rng.seed = 918273
	for index in range(multimesh.instance_count):
		var scale := rng.randf_range(0.45, 1.5)
		var transform := Transform3D(
			Basis().scaled(Vector3.ONE * scale),
			Vector3(rng.randf_range(-36.0, 36.0), rng.randf_range(-2.0, 18.0), -48.0)
		)
		multimesh.set_instance_transform(index, transform)

	var stars := MultiMeshInstance3D.new()
	stars.multimesh = multimesh
	stars.material_override = star_material
	world.add_child(stars)

func _add_planet(world: Node3D) -> void:
	var planet_material := StandardMaterial3D.new()
	planet_material.albedo_color = Color(0.34, 0.16, 0.13)
	planet_material.roughness = 0.92
	planet_material.emission_enabled = true
	planet_material.emission = Color(0.16, 0.045, 0.026)
	planet_material.emission_energy_multiplier = 0.55

	var planet_mesh := SphereMesh.new()
	planet_mesh.radius = 2.6
	planet_mesh.height = 5.2
	var planet := MeshInstance3D.new()
	planet.mesh = planet_mesh
	planet.material_override = planet_material
	planet.position = Vector3(-10.5, 6.8, -38.0)
	world.add_child(planet)

	var ring_material := StandardMaterial3D.new()
	ring_material.albedo_color = Color(0.72, 0.36, 0.18, 0.68)
	ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_material.emission_enabled = true
	ring_material.emission = Color(0.3, 0.1, 0.035)
	ring_material.emission_energy_multiplier = 0.6
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 3.25
	ring_mesh.outer_radius = 3.42
	var ring := MeshInstance3D.new()
	ring.mesh = ring_mesh
	ring.material_override = ring_material
	ring.position = planet.position
	ring.rotation_degrees = Vector3(68.0, -18.0, 12.0)
	world.add_child(ring)

func _add_terrain(world: Node3D) -> void:
	var ground_material := StandardMaterial3D.new()
	ground_material.albedo_color = Color(0.16, 0.12, 0.12)
	ground_material.roughness = 0.96
	ground_material.metallic = 0.08

	var ground_mesh := PlaneMesh.new()
	ground_mesh.size = Vector2(180.0, 120.0)
	var ground := MeshInstance3D.new()
	ground.mesh = ground_mesh
	ground.material_override = ground_material
	ground.position = Vector3(0.0, -5.8, -16.0)
	world.add_child(ground)

func _add_rocks(world: Node3D) -> void:
	var packed := load(ROCK_SCENE_PATH) as PackedScene
	if packed == null:
		push_error("CinematicVista: bundled CC0 moon rock model could not be loaded.")
		return

	var placements: Array[Dictionary] = [
		{"position": Vector3(-15.0, -5.7, -12.0), "scale": 26.0, "rotation": -0.22},
		{"position": Vector3(-9.0, -5.8, -18.0), "scale": 19.0, "rotation": 0.42},
		{"position": Vector3(-3.4, -5.6, -11.0), "scale": 21.0, "rotation": -0.35},
		{"position": Vector3(4.0, -5.8, -15.0), "scale": 28.0, "rotation": 0.18},
		{"position": Vector3(13.0, -5.5, -21.0), "scale": 18.0, "rotation": -0.48},
	]
	for placement in placements:
		var rock := packed.instantiate() as Node3D
		if rock == null:
			push_error("CinematicVista: moon rock scene root is not Node3D.")
			return
		rock.position = placement["position"]
		rock.scale = Vector3.ONE * float(placement["scale"])
		rock.rotation.y = float(placement["rotation"])
		_use_lowest_rock_lod(rock)
		world.add_child(rock)

func _use_lowest_rock_lod(rock: Node3D) -> void:
	var meshes := rock.find_children("*", "MeshInstance3D", true, false)
	var lowest_lod: MeshInstance3D
	for node in meshes:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.name.ends_with("LOD3"):
			lowest_lod = mesh_instance
		mesh_instance.visible = false
	if lowest_lod != null:
		lowest_lod.visible = true
	elif not meshes.is_empty():
		(meshes[0] as MeshInstance3D).visible = true

func _add_ruins(world: Node3D) -> void:
	var metal := _make_material(Color(0.13, 0.17, 0.2), 0.72, 0.42)
	var beacon := _make_material(Color(0.12, 0.52, 0.62), 0.25, 0.3, Color(0.04, 0.42, 0.58))
	_add_box(world, Vector3(1.0, 7.0, 1.0), Vector3(-17.0, -2.0, -28.0), metal)
	_add_box(world, Vector3(6.0, 0.45, 0.8), Vector3(-17.0, 1.1, -28.0), metal)
	_add_box(world, Vector3(0.25, 4.2, 0.3), Vector3(12.0, -3.2, -24.0), metal)
	_add_box(world, Vector3(2.8, 0.28, 0.32), Vector3(12.0, -1.0, -24.0), metal)
	_add_box(world, Vector3(0.2, 0.9, 0.2), Vector3(12.0, -0.2, -24.0), beacon)

func _add_box(world: Node3D, size: Vector3, position: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position
	world.add_child(instance)

func _make_material(
	color: Color,
	metallic: float,
	roughness: float,
	emission: Color = Color.BLACK
) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	if emission != Color.BLACK:
		material.emission_enabled = true
		material.emission = emission
		material.emission_energy_multiplier = 1.2
	return material

func _add_camera(world: Node3D) -> void:
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 18.0
	camera.position = Vector3(0.0, 3.0, 24.0)
	world.add_child(camera)
	camera.look_at(Vector3(0.0, -1.0, -10.0), Vector3.UP)
	camera.current = true

func _resize_backdrop() -> void:
	if _backdrop == null:
		return
	var viewport_size := get_viewport_rect().size
	_backdrop.scale = viewport_size / Vector2(VIEW_SIZE)
