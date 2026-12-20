extends Node3D

const FACTION_COLORS := {
	"mutants": Color(0.52, 0.68, 0.25),
	"aeigis_bots": Color(0.38, 0.62, 0.7),
	"xeno_fauna": Color(0.6, 0.32, 0.72),
	"vanguard_troopers": Color(0.68, 0.3, 0.22),
}

var actor: Node2D
var is_player := false
var animation_clock := 0.0
var recoil := 0.0
var stride := 0.0
var _limbs: Array[Node3D] = []
var _weapon: Node3D
var _flash: MeshInstance3D
var _helmet: MeshInstance3D
var _torso: MeshInstance3D
var _visor: MeshInstance3D


func configure(target: Node2D, player_controlled: bool) -> void:
	actor = target
	is_player = player_controlled
	_build_operator()


func _process(delta: float) -> void:
	if not is_instance_valid(actor):
		return
	animation_clock += delta
	recoil = maxf(0.0, recoil - delta * 8.0)
	var horizontal_speed := absf(actor.velocity.x) if actor is CharacterBody2D else 0.0
	stride = move_toward(stride, minf(horizontal_speed / 140.0, 1.0), delta * 5.0)
	if actor.has_method("get_aim_direction"):
		var aim: Vector2 = actor.call("get_aim_direction")
		if absf(aim.x) > 0.1:
			scale.x = -1.0 if aim.x < 0.0 else 1.0
	elif actor.get("facing") != null:
		scale.x = -1.0 if int(actor.get("facing")) < 0 else 1.0

	var walk_phase := animation_clock * 10.0
	_limbs[0].rotation.z = sin(walk_phase) * 0.48 * stride
	_limbs[1].rotation.z = -sin(walk_phase) * 0.48 * stride
	_limbs[2].rotation.z = -sin(walk_phase) * 0.58 * stride - recoil * 0.08
	_limbs[3].rotation.z = sin(walk_phase) * 0.58 * stride + recoil * 0.08
	var aim_angle := 0.0
	if actor.has_method("get_aim_direction"):
		var aim_direction: Vector2 = actor.call("get_aim_direction")
		aim_angle = clampf(-aim_direction.angle(), -0.75, 0.75)
	_weapon.rotation.z = aim_angle - recoil * 0.1
	_torso.position.y = 25.0 + absf(sin(walk_phase)) * 0.8 * stride + sin(animation_clock * 2.0) * 0.3
	_torso.rotation.z = -aim_angle * 0.2
	_helmet.rotation.z = sin(animation_clock * 1.3) * 0.025
	_visor.scale.z = 1.0 + sin(animation_clock * 3.0) * 0.08


func play_recoil() -> void:
	recoil = 1.0
	_weapon.rotation.z -= 0.12
	if _flash != null:
		_flash.visible = true
		var tween := create_tween()
		tween.tween_interval(0.045)
		tween.tween_callback(func() -> void:
			if is_instance_valid(_flash):
				_flash.visible = false
		)


func _build_operator() -> void:
	var armor_color: Color = Color(0.1, 0.25, 0.31) if is_player else FACTION_COLORS.get(
		str(actor.get("faction")), Color(0.52, 0.68, 0.25))
	var armor := _material(armor_color, 0.72, 0.28)
	var dark := _material(Color(0.035, 0.055, 0.07), 0.42, 0.58)
	var plate := _material(Color(0.17, 0.22, 0.24), 0.68, 0.36)
	var accent := _material(Color(0.08, 0.82, 0.95) if is_player else armor_color.lightened(0.28), 0.35, 0.3)
	var glass := _material(Color(0.015, 0.15, 0.2), 0.95, 0.12)
	var boot := _material(Color(0.045, 0.05, 0.055), 0.16, 0.82)

	_add_box("Backpack", Vector3(-8.0, 25.0, -4.5), Vector3(7.5, 15.0, 5.0), dark)
	_add_box("RadioAntenna", Vector3(-10.0, 36.0, -4.5), Vector3(0.7, 8.0, 0.7), accent)
	_add_box("Torso", Vector3(0, 25.0, 0), Vector3(13.0, 17.0, 7.0), armor)
	_torso = get_node("Torso")
	_add_box("ChestPlate", Vector3(0, 27.0, 3.9), Vector3(10.0, 9.0, 1.4), plate)
	for pouch_index in range(3):
		_add_box("Magazine%d" % pouch_index, Vector3(-3.2 + pouch_index * 3.2, 20.0, 4.7),
			Vector3(2.4, 4.4, 1.2), dark)
	_add_box("Belt", Vector3(0, 16.0, 0), Vector3(13.5, 2.2, 7.4), dark)

	_add_capsule("Helmet", Vector3(0, 39.0, 0), 6.0, 7.0, plate)
	_helmet = get_node("Helmet")
	_add_box("HelmetRim", Vector3(0, 37.0, 1.8), Vector3(12.0, 1.5, 6.0), dark)
	_add_box("Visor", Vector3(0, 40.0, 5.2), Vector3(8.5, 2.2, 0.7), glass)
	_visor = get_node("Visor")
	_add_box("VisorGlow", Vector3(0, 40.1, 5.65), Vector3(5.5, 0.35, 0.25), accent)
	_add_box("Neck", Vector3(0, 33.5, 0), Vector3(4.5, 3.0, 4.0), dark)

	_add_limb("LeftLeg", Vector3(-3.7, 11.0, 0), 11.0, armor, boot)
	_add_limb("RightLeg", Vector3(3.7, 11.0, 0), 11.0, armor, boot)
	_add_limb("LeftArm", Vector3(-9.0, 25.5, 0), 11.0, armor, dark)
	_add_limb("RightArm", Vector3(9.0, 25.5, 0), 11.0, armor, dark)
	_limbs.append(get_node("LeftLeg"))
	_limbs.append(get_node("RightLeg"))
	_limbs.append(get_node("LeftArm"))
	_limbs.append(get_node("RightArm"))
	_add_sphere("LeftShoulder", Vector3(-8.0, 31.0, 0), 3.7, plate)
	_add_sphere("RightShoulder", Vector3(8.0, 31.0, 0), 3.7, plate)
	_add_box("LeftKnee", Vector3(-3.7, 9.5, 3.1), Vector3(4.7, 4.0, 1.8), plate)
	_add_box("RightKnee", Vector3(3.7, 9.5, 3.1), Vector3(4.7, 4.0, 1.8), plate)

	_weapon = Node3D.new()
	_weapon.name = "PulseCarbine"
	_weapon.position = Vector3(0, 28.0, 8.0)
	add_child(_weapon)
	_add_box_to(_weapon, "Receiver", Vector3(5.5, 0, 0), Vector3(13.0, 3.1, 2.3), dark)
	_add_box_to(_weapon, "Handguard", Vector3(13.0, 0, 0), Vector3(8.5, 2.4, 1.9), plate)
	_add_box_to(_weapon, "Barrel", Vector3(19.2, 0, 0), Vector3(7.0, 0.8, 0.8), accent)
	_add_box_to(_weapon, "Stock", Vector3(-3.0, -0.3, 0), Vector3(6.5, 2.4, 1.7), armor)
	_add_box_to(_weapon, "Optic", Vector3(5.0, 2.5, 0), Vector3(3.2, 1.8, 1.6), accent)
	_add_box_to(_weapon, "Magazine", Vector3(6.0, -2.3, 0), Vector3(2.3, 4.5, 1.8), plate)
	_flash = MeshInstance3D.new()
	_flash.name = "MuzzleFlash"
	var flash_mesh := SphereMesh.new()
	flash_mesh.radius = 1.6
	flash_mesh.height = 3.2
	_flash.mesh = flash_mesh
	_flash.position = Vector3(23.0, 0, 0)
	_flash.material_override = accent
	_flash.visible = false
	_weapon.add_child(_flash)


func _add_limb(limb_name: String, pivot_position: Vector3, length: float, material: Material,
		boot_material: Material) -> void:
	var pivot := Node3D.new()
	pivot.name = limb_name
	pivot.position = pivot_position
	add_child(pivot)
	var leg := limb_name.ends_with("Leg")
	var capsule := CapsuleMesh.new()
	capsule.radius = 2.5 if leg else 2.1
	capsule.height = length
	var mesh := MeshInstance3D.new()
	mesh.mesh = capsule
	mesh.material_override = material
	mesh.position.y = -length * 0.5
	pivot.add_child(mesh)
	if leg:
		_add_box_to(pivot, "Boot", Vector3(0, -length + 0.4, 2.0), Vector3(5.8, 3.2, 8.0), boot_material)
		_add_box_to(pivot, "ShinGuard", Vector3(0, -length * 0.48, 2.2), Vector3(4.4, 5.0, 1.2), material)
	else:
		_add_box_to(pivot, "Glove", Vector3(0, -length + 0.4, 0.0), Vector3(4.6, 3.5, 4.6), boot_material)


func _add_box(node_name: String, at: Vector3, dimensions: Vector3, material: Material) -> MeshInstance3D:
	return _add_box_to(self, node_name, at, dimensions, material)


func _add_box_to(parent: Node3D, node_name: String, at: Vector3, dimensions: Vector3,
		material: Material) -> MeshInstance3D:
	var mesh_node := MeshInstance3D.new()
	mesh_node.name = node_name
	var box := BoxMesh.new()
	box.size = dimensions
	mesh_node.mesh = box
	mesh_node.position = at
	mesh_node.material_override = material
	parent.add_child(mesh_node)
	return mesh_node


func _add_capsule(node_name: String, at: Vector3, radius: float, height: float,
		material: Material) -> MeshInstance3D:
	var mesh_node := MeshInstance3D.new()
	mesh_node.name = node_name
	var capsule := CapsuleMesh.new()
	capsule.radius = radius
	capsule.height = height
	mesh_node.mesh = capsule
	mesh_node.position = at
	mesh_node.material_override = material
	add_child(mesh_node)
	return mesh_node


func _add_sphere(node_name: String, at: Vector3, radius: float, material: Material) -> void:
	var mesh_node := MeshInstance3D.new()
	mesh_node.name = node_name
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	mesh_node.mesh = sphere
	mesh_node.position = at
	mesh_node.material_override = material
	add_child(mesh_node)


func _material(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	return material
