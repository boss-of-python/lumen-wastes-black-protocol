# Headless CI suite.
extends SceneTree

const EXPORT_PRESETS_PATH := "res://export_presets.cfg"
const WEAPON_PATH := "res://data/weapons.json"
const ENDING_PATH := "res://data/endings.json"
const SHARD_PATH := "res://data/shards.json"
const ARMOR_PATH := "res://data/armor.json"
const ENEMY_PATH := "res://data/enemies.json"
const BIOME_PATH := "res://data/biomes.json"
const MANIFEST_PATH := "res://assets/manifest.json"
var _passed := 0
var _failed := 0
var _failures: Array[String] = []

func _initialize() -> void:
	_run_all.call_deferred()

func _run_all() -> void:
	_test_offline_manifest_compliance()
	_test_endings_completeness()
	_test_endings_reachability()
	_test_narrative_resolver()
	_test_gunsmith_math()
	_test_weapons_data()
	_test_shards_data()
	_test_armor_data()
	_test_enemies_data()
	_test_biomes_data()
	_test_physics_constants()
	_test_asset_manifest()
	await _test_3d_visual_assets()
	await _test_gameplay_level()
	await _test_mobile_controls()
	await _test_combat_damage()
	await _test_additional_runtime()
	await _test_time_manager()
	await process_frame
	print("RESULTS: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)

func _test_offline_manifest_compliance() -> void:
	_section("Offline Android permissions")
	var config := ConfigFile.new()
	var error := config.load(EXPORT_PRESETS_PATH)
	_assert(error == OK, "export presets readable")
	if error != OK: return
	var permission_names: Array[String] = [
		"internet",
		"access_network_state",
		"access_wifi_state",
		"change_network_state",
		"change_wifi_state",
		"change_wifi_multicast_state",
	]
	for permission_name in permission_names:
		_assert(config.has_section_key("preset.0.options", "permissions/" + permission_name),
			"Android permission setting exists: " + permission_name)
		_assert(not bool(config.get_value("preset.0.options", "permissions/" + permission_name, true)),
			"Android permission disabled: " + permission_name)
	var f := FileAccess.open(EXPORT_PRESETS_PATH, FileAccess.READ)
	if f == null: return
	var text := f.get_as_text()
	f.close()
	# Extract the Android preset section specifically (preset.0) so we check
	# the actual Android export configuration, not just any comment-stripped text.
	var android_section := _extract_section(text, "preset.0")
	_assert(not android_section.is_empty(), "Android preset section found")
	_assert(not android_section.contains("android.permission.INTERNET"), "No android.permission.INTERNET in Android preset")
	_assert(not android_section.contains("android.permission.ACCESS_NETWORK_STATE"), "No android.permission.ACCESS_NETWORK_STATE in Android preset")
	_assert(not android_section.contains("INTERNET"), "No INTERNET permission in Android preset")
	_assert(not android_section.contains("ACCESS_NETWORK_STATE"), "No ACCESS_NETWORK_STATE in Android preset")
	# Overall active-line checks (no forbidden permissions anywhere in active config).
	var active_lines: Array[String] = []
	for line in text.split("\n"):
		if not line.strip_edges().begins_with(";"):
			active_lines.append(line)
	var active := "\n".join(active_lines)
	_assert(active.contains("Android"), "Android preset present")
	_assert(active.contains("iOS"), "iOS preset present")

func _test_endings_completeness() -> void:
	var data := _load_json(ENDING_PATH)
	var endings: Array = data.get("endings", [])
	_assert(endings.size() == 30, "30 endings defined")
	var ids: Array[int] = []
	for ending in endings:
		var id := int(ending.get("id", -1))
		_assert(not ids.has(id), "Ending IDs unique")
		ids.append(id)
		_assert(ending.has("name") and ending.has("branch") and ending.has("required_flags"), "Ending record schema")
	_assert(ids.size() == 30, "30 unique ending IDs")

func _test_endings_reachability() -> void:
	_section("Endings reachability")
	var data := _load_json(ENDING_PATH)
	var endings: Array = data.get("endings", [])
	_assert(endings.size() == 30, "30 endings for reachability check")
	# Every ending must have a name, branch, and a required_flags array.
	# Each required flag must be a non-empty string that the narrative
	# resolver could plausibly set.
	for ending in endings:
		var eid := int(ending.get("id", -1))
		_assert(ending.has("name") and ending.get("name") != "", "Ending %d has a name" % eid)
		_assert(ending.has("branch") and ending.get("branch") != "", "Ending %d has a branch" % eid)
		var raw_flags: Variant = ending.get("required_flags", [])
		_assert(typeof(raw_flags) == TYPE_ARRAY, "Ending %d required_flags is an array" % eid)
		var flags: Array = raw_flags
		for flag in flags:
			_assert(typeof(flag) == TYPE_STRING and flag != "", "Ending %d flag is a non-empty string" % eid)

func _test_narrative_resolver() -> void:
	var ns := Node.new()
	ns.set_script(load("res://src/autoload/NarrativeStateManager.gd"))
	root.add_child(ns)
	await process_frame
	ns.set_flag("strategy_nvg_stealth", true)
	ns.set_flag("power_core_med_bay", true)
	ns.set_flag("rep_faction_all_neutral", true)
	ns.set_flag("bosses_purified", true)
	ns.set_flag("resistance_accept", true)
	_assert(ns.resolve_ending() == 1, "True ending resolution")
	ns.clear_flags()
	ns.set_flag("strategy_nvg_stealth", false)
	ns.set_flag("power_core_med_bay", true)
	ns.set_flag("rep_faction_all_neutral", true)
	ns.set_flag("bosses_purified", true)
	ns.set_flag("resistance_accept", true)
	_assert(ns.resolve_ending() != 1, "False required flags are not satisfied")
	ns.clear_flags()
	for i in range(1, 19): ns.visit_crossroads(i)
	_assert(is_equal_approx(ns.get_crossroads_progress(), 1.0), "18 crossroads progress")
	ns.queue_free()

func _test_gunsmith_math() -> void:
	var combat := Node.new()
	combat.set_script(load("res://src/player/CombatController.gd"))
	root.add_child(combat)
	await process_frame
	var base: Dictionary = combat.get_effective_stats("m4_x_pulse")
	_assert(int(base.get("damage", 0)) == 18, "M4 base damage")
	_assert(combat.equip_attachment("extended_mag"), "Extended mag equips")
	_assert(int(combat.get_effective_stats("m4_x_pulse")["mag_size"]) == 43, "Extended magazine math")
	_assert(combat.equip_attachment("fmj"), "FMJ equips")
	var fmj: Dictionary = combat.get_effective_stats("m4_x_pulse")
	_assert(int(fmj["damage"]) == 22 and int(fmj["pierce"]) == 1, "FMJ math")
	for id in ["suppressor", "ir_laser", "sleight"]: combat.equip_attachment(id)
	_assert(not combat.equip_attachment("compensator"), "Attachment cap enforced")
	_assert(combat.get_effective_stats("m4_x_pulse")["reload_time"] < 1.6, "Sleight changes reload")
	combat.queue_free()

func _test_weapons_data() -> void:
	var data := _load_json(WEAPON_PATH)
	_assert(data.get("weapons", []).size() == 16, "16 weapons")
	_assert(data.get("gunsmith", {}).get("attachments", {}).size() == 7, "7 attachments")
func _test_shards_data() -> void: _assert(_load_json(SHARD_PATH).get("shards", []).size() == 24, "24 shards")
func _test_armor_data() -> void: _assert(_load_json(ARMOR_PATH).get("armor_sets", []).size() == 6, "6 armor sets")
func _test_enemies_data() -> void:
	var data := _load_json(ENEMY_PATH)
	_assert(data.get("factions", []).size() == 4 and data.get("bosses", []).size() == 8, "4 factions and 8 bosses")
func _test_biomes_data() -> void: _assert(_load_json(BIOME_PATH).get("biomes", []).size() == 9, "Hub plus 8 biomes")
func _test_physics_constants() -> void:
	_assert(ProjectSettings.get_setting("physics/2d/default_gravity") == 1180.0, "Gravity setting")
	_assert(ProjectSettings.get_setting("display/window/stretch/mode") == "canvas_items", "Canvas item stretch")
	_assert(load("res://src/player/Player.gd") != null, "Player script loads")

func _test_gameplay_level() -> void:
	_section("Gameplay scene physics")
	var packed := load("res://src/levels/Act1Level.tscn") as PackedScene
	_assert(packed != null, "Act 1 scene loads")
	if packed == null: return
	var level := packed.instantiate()
	root.add_child(level)
	await process_frame
	var player := level.get_node("Player") as CharacterBody2D
	_assert(player.get_node_or_null("CollisionShape2D") != null, "Player has a body collider")
	_assert(level.get_node_or_null("World/Mutant/CollisionShape2D") != null, "Enemy has a body collider")
	_assert(player.get_node("CombatController").get("player") == player, "Combat controller is linked to player")
	_assert(player.get_node("KineticBash").get("player") == player, "Kinetic bash is linked to player")
	_assert(player.get_node("PlasmaGrapple").get("player") == player, "Grapple is linked to player")
	for _frame in range(120):
		await physics_frame
	_assert(player.is_on_floor(), "Player lands on the Act 1 ground")
	_assert(player.global_position.y > -100.0 and player.global_position.y < 0.0, "Player remains on the ground")
	var hud := level.get_node("MobileHUD") as Control
	var left_stick := hud.get_node("LeftStick") as Control
	var right_stick := hud.get_node("RightStick") as Control
	var buttons := hud.get_node("ActionButtons") as Control
	var viewport_bounds := Rect2(Vector2.ZERO, hud.get_viewport_rect().size)
	var left_stick_rect := left_stick.get_global_rect()
	var right_stick_rect := right_stick.get_global_rect()
	_assert(left_stick_rect.size == Vector2(220.0, 220.0), "Left touch stick has an on-screen hit area")
	_assert(right_stick_rect.size == Vector2(220.0, 220.0), "Right touch stick has an on-screen hit area")
	_assert(viewport_bounds.encloses(left_stick_rect), "Left touch stick stays inside the viewport")
	_assert(viewport_bounds.encloses(right_stick_rect), "Right touch stick stays inside the viewport")
	_assert(not right_stick.get_global_rect().intersects(buttons.get_global_rect()), "Action buttons do not cover the aim stick")
	_assert(hud.get_node_or_null("ActionButtons/JumpButton") != null, "Touch jump control is present")
	level.queue_free()
	await process_frame

func _test_mobile_controls() -> void:
	_section("Mobile control input")
	var packed := load("res://src/levels/Act1Level.tscn") as PackedScene
	if packed == null: return
	var level := packed.instantiate()
	root.add_child(level)
	await process_frame
	var player := level.get_node("Player") as CharacterBody2D
	var hud := level.get_node("MobileHUD") as Control
	for _frame in range(120):
		await physics_frame
	var start_x: float = player.global_position.x
	var left_stick := hud.get_node("LeftStick") as Control
	var move_origin: Vector2 = left_stick.get_global_rect().get_center()
	var move_press := InputEventScreenTouch.new()
	move_press.index = 0
	move_press.position = move_origin
	move_press.pressed = true
	hud.call("_input", move_press)
	var move_drag := InputEventScreenDrag.new()
	move_drag.index = 0
	move_drag.position = move_origin + Vector2(48.0, 0.0)
	hud.call("_input", move_drag)
	for _frame in range(24):
		await physics_frame
	var move_release := InputEventScreenTouch.new()
	move_release.index = 0
	move_release.position = move_drag.position
	move_release.pressed = false
	hud.call("_input", move_release)
	_assert(player.global_position.x > start_x + 20.0, "Touch stick moves player")
	var right_stick := hud.get_node("RightStick") as Control
	var aim_origin: Vector2 = right_stick.get_global_rect().get_center()
	var aim_press := InputEventScreenTouch.new()
	aim_press.index = 1
	aim_press.position = aim_origin
	aim_press.pressed = true
	hud.call("_input", aim_press)
	var aim_drag := InputEventScreenDrag.new()
	aim_drag.index = 1
	aim_drag.position = aim_origin + Vector2(0.0, -48.0)
	hud.call("_input", aim_drag)
	await physics_frame
	var aim_direction: Vector2 = player.call("get_aim_direction")
	_assert(aim_direction.y < 0.0, "Right touch stick aims")
	var aim_release := InputEventScreenTouch.new()
	aim_release.index = 1
	aim_release.position = aim_drag.position
	aim_release.pressed = false
	hud.call("_input", aim_release)
	Input.action_press("aim_up")
	await physics_frame
	var keyboard_aim: Vector2 = player.call("get_aim_direction")
	_assert(keyboard_aim.y < 0.0, "Keyboard aim action reaches combat")
	Input.action_release("aim_up")
	player.set("_jump_buffer_timer", 0.0)
	var tap_origin: Vector2 = right_stick.get_global_rect().get_center()
	var tap_press := InputEventScreenTouch.new()
	tap_press.index = 2
	tap_press.position = tap_origin
	tap_press.pressed = true
	hud.call("_input", tap_press)
	var tap_release := InputEventScreenTouch.new()
	tap_release.index = 2
	tap_release.position = tap_origin
	tap_release.pressed = false
	hud.call("_input", tap_release)
	_assert(float(player.get("_jump_buffer_timer")) > 0.0, "Quick right-stick tap requests jump")
	player.set("_jump_buffer_timer", 0.0)
	var start_y: float = player.global_position.y
	var jump_button := hud.get_node("ActionButtons/JumpButton") as Button
	jump_button.emit_signal("button_down")
	await physics_frame
	await physics_frame
	jump_button.emit_signal("button_up")
	_assert(player.global_position.y < start_y, "Touch jump button launches player")
	level.queue_free()
	await process_frame

func _test_combat_damage() -> void:
	_section("Combat applies damage")
	var packed := load("res://src/levels/Act1Level.tscn") as PackedScene
	if packed == null: return
	var level := packed.instantiate()
	root.add_child(level)
	await process_frame
	var player := level.get_node("Player") as CharacterBody2D
	var enemy := level.get_node("World/Mutant") as Node2D
	enemy.set_process(false)
	enemy.global_position = player.global_position + Vector2(100.0, 0.0)
	await physics_frame
	await physics_frame
	var combat := player.get_node("CombatController") as CombatController
	var initial_hp: float = enemy.get("hp")
	var shot: Dictionary = combat.fire_weapon()
	_assert(not shot.is_empty(), "Weapon fires with loaded ammo")
	var tracer := player.get_node("Tactical3D/MuzzleTracer") as Line2D
	_assert(tracer.visible, "Weapon fire triggers the in-game muzzle tracer")
	_assert(float(enemy.get("hp")) < initial_hp, "Weapon ray damages an enemy")
	enemy.global_position = player.global_position + Vector2(60.0, 0.0)
	await physics_frame
	await physics_frame
	enemy.set("hp", initial_hp)
	combat.perform_melee()
	_assert(float(enemy.get("hp")) < initial_hp, "Melee damages a nearby enemy")
	enemy.global_position = player.global_position + Vector2(250.0, 0.0)
	var prop_scene := load("res://src/physics/DestructibleProp.tscn") as PackedScene
	var prop := prop_scene.instantiate() as Node2D
	prop.global_position = player.global_position + Vector2(100.0, 0.0)
	level.add_child(prop)
	await physics_frame
	await physics_frame
	var prop_hp: float = prop.get("hp")
	combat.fire_weapon()
	_assert(float(prop.get("hp")) < prop_hp, "Weapon ray damages Area2D props")
	level.queue_free()
	await process_frame

func _test_additional_runtime() -> void:
	_section("AI, projectiles, and hazards")
	var faction_scene := load("res://src/ai/FactionAgent.tscn") as PackedScene
	var agent := faction_scene.instantiate() as CharacterBody2D
	root.add_child(agent)
	await process_frame
	agent.set_process(false)
	agent.stun(0.05)
	agent.call("_update_timers", 0.06)
	agent.call("_update_ai", 0.06)
	_assert(int(agent.get("state")) != 5, "Faction agent recovers from stun")
	agent.stagger(0.05)
	agent.call("_update_timers", 0.06)
	agent.call("_update_ai", 0.06)
	_assert(int(agent.get("state")) != 4, "Faction agent recovers from stagger")

	var boss_scene := load("res://src/ai/BossBase.tscn") as PackedScene
	var boss := boss_scene.instantiate() as CharacterBody2D
	root.add_child(boss)
	await process_frame
	boss.set_process(false)
	_assert(boss.get_node_or_null("CollisionShape2D") != null, "Boss has a body collider")
	boss.stun(0.05)
	boss.call("_update_timers", 0.06)
	boss.call("_update_state", 0.06)
	_assert(int(boss.get("_state")) != 3, "Boss recovers from stun")

	var rocket_scene := load("res://src/physics/BossRocket.tscn") as PackedScene
	var target := faction_scene.instantiate() as CharacterBody2D
	root.add_child(target)
	await process_frame
	target.set_process(false)
	target.set("hp", 200.0)
	target.global_position = Vector2(1200.0, 1000.0)
	var rocket := rocket_scene.instantiate() as Area2D
	rocket.position = target.global_position
	root.add_child(rocket)
	rocket.set("velocity", Vector2.ZERO)
	for _frame in range(4):
		await physics_frame
	_assert(float(target.get("hp")) < 200.0, "Boss rocket collision damages its target")

	var grid_scene := load("res://src/physics/ElementalGrid.tscn") as PackedScene
	var grid := grid_scene.instantiate() as Area2D
	grid.monitoring = false
	root.add_child(grid)
	await process_frame
	_assert((grid.collision_mask & 7) == 7, "Elemental pool detects player, enemies, and props")
	_assert(grid.is_connected("body_entered", Callable(grid, "_on_body_entered")), "Elemental pool handles body entry")
	_assert(grid.is_connected("area_entered", Callable(grid, "_on_area_entered")), "Elemental pool handles area entry")
	var prop_scene := load("res://src/physics/DestructibleProp.tscn") as PackedScene
	var above_prop := prop_scene.instantiate() as Node2D
	var below_prop := prop_scene.instantiate() as Node2D
	root.add_child(above_prop)
	root.add_child(below_prop)
	above_prop.global_position = Vector2(1500.0, 750.0)
	below_prop.global_position = Vector2(1500.0, 820.0)
	grid.global_position = Vector2(1500.0, 800.0)
	grid.set("element", 2)
	await process_frame
	_assert(above_prop.is_in_group("destructible_prop"), "Destructible prop is registered for acid")
	grid.call("_dissolve_grate_above", above_prop)
	_assert(above_prop.is_queued_for_deletion(), "Acid dissolves a prop above the pool")
	_assert(not below_prop.is_queued_for_deletion(), "Acid does not target props below the pool")

	var burn_grid := grid_scene.instantiate() as Area2D
	var victim_scene := load("res://src/player/Player.tscn") as PackedScene
	var victim := victim_scene.instantiate() as CharacterBody2D
	burn_grid.set("element", 0)
	burn_grid.set("burn_rate", 1.0)
	root.add_child(burn_grid)
	root.add_child(victim)
	burn_grid.global_position = Vector2(1800.0, 800.0)
	victim.global_position = burn_grid.global_position
	await physics_frame
	await physics_frame
	var victim_hp: float = victim.get("hp")
	burn_grid.call("ignite")
	for _frame in range(12):
		await physics_frame
	_assert(float(victim.get("hp")) < victim_hp, "Ignited oil continuously damages overlapping bodies")

	agent.queue_free()
	boss.queue_free()
	target.queue_free()
	if is_instance_valid(rocket):
		rocket.queue_free()
	grid.queue_free()
	burn_grid.queue_free()
	victim.queue_free()
	below_prop.queue_free()
	await process_frame

func _test_time_manager() -> void:
	_section("Global time scale")
	var manager := Node.new()
	manager.set_script(load("res://src/autoload/TimeManager.gd"))
	root.add_child(manager)
	await process_frame
	manager.call("trigger_hit_stop", 40)
	await process_frame
	_assert(is_equal_approx(Engine.time_scale, 0.0), "Hit-stop freezes global game time")
	await create_timer(0.12, true, false, true).timeout
	await process_frame
	_assert(is_equal_approx(Engine.time_scale, 1.0), "Hit-stop restores normal game time")
	manager.call("activate_bash_slow_mo", 0.08)
	await process_frame
	_assert(is_equal_approx(Engine.time_scale, 0.1), "Bash slow-motion affects global game time")
	await create_timer(0.15, true, false, true).timeout
	await process_frame
	_assert(is_equal_approx(Engine.time_scale, 1.0), "Timed slow-motion restores normal game time")
	manager.queue_free()
	await process_frame

func _test_asset_manifest() -> void:
	var data := _load_json(MANIFEST_PATH)
	_assert(data.get("assets", []).size() > 0, "Asset manifest nonempty")

func _test_3d_visual_assets() -> void:
	_section("Offline 3D combat assets")
	var packed := load("res://src/visuals/TitleVista3D.tscn") as PackedScene
	_assert(packed != null, "3D title vista scene loads")
	if packed == null: return
	var vista := packed.instantiate() as SubViewportContainer
	root.add_child(vista)
	await process_frame
	var viewport := vista.get_node_or_null("Viewport") as SubViewport
	_assert(viewport != null, "3D vista uses a local SubViewport")
	if viewport != null:
		var monolith := viewport.get_node_or_null("World/CentralMonolith") as MeshInstance3D
		var luma := viewport.get_node_or_null("World/Luma") as MeshInstance3D
		var halo := viewport.get_node_or_null("World/Luma/Halo") as MeshInstance3D
		_assert(monolith != null and monolith.mesh != null, "3D monolith mesh is present")
		_assert(luma != null and luma.mesh != null, "3D emissive companion mesh is present")
		_assert(halo != null and halo.mesh != null, "Companion has a detailed animated halo")
		var initial_luma_position := luma.position
		var initial_shard_position := (viewport.get_node("World/OrbitShard0") as MeshInstance3D).position
		vista.call("_process", 0.35)
		_assert(luma.position != initial_luma_position, "Companion animation changes position")
		_assert((viewport.get_node("World/OrbitShard0") as MeshInstance3D).position != initial_shard_position,
			"Orbiting shards animate independently")
		_assert(float(vista.get("animation_time")) > 0.0, "3D vista advances its animation timeline")
	_assert(ResourceLoader.exists("res://assets/pbr/biome_overgrown_canopy/biome_overgrown_canopy_albedo.png"),
		"3D vista texture is bundled locally")
	vista.queue_free()
	await process_frame
	var operator_scene := load("res://src/visuals/TacticalOperator3D.tscn") as PackedScene
	var actor_view_scene := load("res://src/visuals/TacticalActorView.tscn") as PackedScene
	var stage_scene := load("res://src/visuals/CombatStage3D.tscn") as PackedScene
	_assert(operator_scene != null, "Detailed 3D tactical operator scene loads")
	_assert(actor_view_scene != null, "3D actor adapter scene loads")
	_assert(stage_scene != null, "Shared 3D combat viewport scene loads")
	var level_scene := load("res://src/levels/Act1Level.tscn") as PackedScene
	if level_scene == null: return
	var level := level_scene.instantiate()
	root.add_child(level)
	await process_frame
	var player := level.get_node("Player") as CharacterBody2D
	var enemy := level.get_node("World/Mutant") as CharacterBody2D
	var player_view := player.get_node_or_null("Tactical3D")
	var enemy_view := enemy.get_node_or_null("Tactical3D")
	var stage := level.get_node_or_null("CombatStage3D")
	_assert(player_view != null, "Playable character uses the in-game 3D operator asset")
	_assert(enemy_view != null, "Hostile faction uses the in-game 3D operator asset")
	_assert(stage != null, "Playable level uses one shared 3D rendering stage")
	if stage != null:
		_assert(int(stage.call("get_registered_actor_count")) == 2,
			"Player and hostile faction register with the shared combat stage")
		_assert(stage.find_children("*", "SubViewport", true, false).size() == 1,
			"Combat uses one shared 3D viewport")
	if player_view != null and stage != null:
		_assert(ResourceLoader.exists("res://src/visuals/TacticalOperator3D.gd"),
			"Detailed tactical operator model script is bundled")
		var combat := player.get_node("CombatController")
		_assert(combat.is_connected("weapon_fired", Callable(player_view, "_on_weapon_fired")),
			"Combat events drive the tactical operator and firing effects")
		if DisplayServer.get_name() == "headless":
			_assert(stage.call("get_operator_for", player) == null,
				"Headless tests skip unsupported 3D renderer instances")
		else:
			_assert(stage.call("get_operator_for", player) != null, "Player model is registered in the shared viewport")
			_assert(stage.call("get_operator_for", enemy) != null, "Enemy model shares the same viewport")
		_assert(player_view.get_node_or_null("PortraitFrame") == null,
			"Combat actors do not allocate individual render viewports")
		player_view.call("_on_weapon_fired", "m4_x_pulse")
		_assert(bool(player_view.get_node("MuzzleTracer").visible), "Firing produces a visible muzzle tracer")
	level.queue_free()
	await process_frame

func _load_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		_fail("Cannot open " + path)
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		_fail("Invalid JSON dictionary: " + path)
		return {}
	return parsed
func _extract_section(text: String, section_key: String) -> String:
	var lines := text.split("\n")
	var result: Array[String] = []
	var in_section: bool = false
	var lb := String.chr(91)
	var rb := String.chr(93)
	for line in lines:
		var trimmed := line.strip_edges()
		if trimmed.begins_with(lb):
			if in_section:
				break
			if trimmed.begins_with(lb + section_key + rb) or trimmed.begins_with(lb + section_key + "."):
				in_section = true
				continue
		if in_section:
			result.append(line)
	return "\n".join(result)

func _section(name: String) -> void: print("--- " + name + " ---")
func _fail(message: String) -> void:
	_failed += 1
	_failures.append(message)
	printerr("FAIL: " + message)
func _assert(condition: bool, message: String) -> void:
	if condition: _passed += 1
	else: _fail(message)
