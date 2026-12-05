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
	await _test_gameplay_level()
	await _test_mobile_controls()
	await _test_combat_damage()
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
	_assert(left_stick.get_global_rect().size == Vector2(220.0, 220.0), "Left touch stick has an on-screen hit area")
	_assert(right_stick.get_global_rect().size == Vector2(220.0, 220.0), "Right touch stick has an on-screen hit area")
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
	_assert(float(enemy.get("hp")) < initial_hp, "Weapon ray damages an enemy")
	enemy.global_position = player.global_position + Vector2(60.0, 0.0)
	await physics_frame
	await physics_frame
	enemy.set("hp", initial_hp)
	combat.perform_melee()
	_assert(float(enemy.get("hp")) < initial_hp, "Melee damages a nearby enemy")
	level.queue_free()
	await process_frame

func _test_asset_manifest() -> void:
	var data := _load_json(MANIFEST_PATH)
	_assert(data.get("assets", []).size() > 0, "Asset manifest nonempty")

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
