# MainMenu.gd
# Main menu with mandatory developer credit footer.
# Routes to New Game (slot 1), Continue (save slots), Gunsmith, Codex/Flowchart.
extends Control

const DEV_FOOTER: String = "Developed & Created by Tarun Loganathan"
const GAMEPLAY_SCENE: String = "res://src/levels/Act1Level.tscn"
const TITLE_COLOR := Color(0.96, 0.82, 0.61)
const ACCENT_COLOR := Color(0.96, 0.54, 0.27)

@onready var _footer_label: Label = $FooterLabel if has_node("FooterLabel") else null
@onready var _continue_button: Button = $ContinueButton if has_node("ContinueButton") else null
@onready var _new_game_button: Button = $NewGameButton if has_node("NewGameButton") else null
@onready var _gunsmith_button: Button = $GunsmithButton if has_node("GunsmithButton") else null
@onready var _codex_button: Button = $CodexButton if has_node("CodexButton") else null
@onready var _title_label: Label = $TitleLabel if has_node("TitleLabel") else null
@onready var _subtitle_label: Label = $SubtitleLabel if has_node("SubtitleLabel") else null

func _ready() -> void:
	if _footer_label != null:
		_footer_label.text = DEV_FOOTER
	_style_cinematic_menu()
	if GameState != null:
		_refresh_continue_button()

func _style_cinematic_menu() -> void:
	if _title_label != null:
		_title_label.add_theme_color_override("font_color", TITLE_COLOR)
		_title_label.add_theme_font_size_override("font_size", 68)
		_title_label.add_theme_color_override("font_shadow_color", Color(0.015, 0.012, 0.02, 0.9))
		_title_label.add_theme_constant_override("shadow_offset_x", 0)
		_title_label.add_theme_constant_override("shadow_offset_y", 4)
	if _subtitle_label != null:
		_subtitle_label.add_theme_color_override("font_color", Color(0.79, 0.76, 0.72))
		_subtitle_label.add_theme_font_size_override("font_size", 19)
	if _footer_label != null:
		_footer_label.add_theme_color_override("font_color", Color(0.72, 0.69, 0.64))
		_footer_label.add_theme_font_size_override("font_size", 15)

	for button in [_new_game_button, _continue_button, _gunsmith_button, _codex_button]:
		if button == null:
			continue
		button.add_theme_font_size_override("font_size", 22)
		button.add_theme_color_override("font_color", Color(0.92, 0.88, 0.8))
		button.add_theme_color_override("font_hover_color", Color(1.0, 0.94, 0.83))
		button.add_theme_stylebox_override("normal", _button_style(Color(0.025, 0.035, 0.05, 0.84), Color(0.48, 0.3, 0.2)))
		button.add_theme_stylebox_override("hover", _button_style(Color(0.11, 0.065, 0.045, 0.94), ACCENT_COLOR))
		button.add_theme_stylebox_override("pressed", _button_style(Color(0.18, 0.085, 0.045, 0.98), TITLE_COLOR))
		button.add_theme_stylebox_override("disabled", _button_style(Color(0.025, 0.035, 0.05, 0.55), Color(0.25, 0.25, 0.26)))

func _button_style(fill: Color, outline: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = outline
	style.border_width_left = 1
	style.border_width_right = 1
	style.border_width_top = 1
	style.border_width_bottom = 2
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	style.content_margin_left = 18.0
	style.content_margin_right = 18.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	return style

func _refresh_continue_button() -> void:
	if _continue_button == null:
		return
	var has_save := false
	for i in GameState.SAVE_SLOTS:
		if not  GameState.is_slot_empty(i):
			has_save = true
			break
	_continue_button.disabled = not  has_save

func _on_new_game_pressed() -> void:
	if NarrativeStateManager != null:
		NarrativeStateManager.clear_flags()
	GameState.save_to_slot(0, "New Game")
	get_tree().change_scene_to_file(GAMEPLAY_SCENE)

func _on_continue_pressed() -> void:
	for i in GameState.SAVE_SLOTS:
		if not  GameState.is_slot_empty(i):
			GameState.load_from_slot(i)
			get_tree().change_scene_to_file(GAMEPLAY_SCENE)
			return

func _on_gunsmith_pressed() -> void:
	get_tree().change_scene_to_file("res://src/ui/GunsmithUI.tscn")

func _on_codex_pressed() -> void:
	get_tree().change_scene_to_file("res://src/ui/DecisionFlowchartUI.tscn")
