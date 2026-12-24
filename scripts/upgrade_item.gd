extends PanelContainer

signal buy_pressed(id: String)

@onready var name_label: Label = $Margin/HBox/Info/Name
@onready var desc_label: Label = $Margin/HBox/Info/Desc
@onready var level_label: Label = $Margin/HBox/Info/Level
@onready var cost_label: Label = $Margin/HBox/Buy/Cost
@onready var buy_button: Button = $Margin/HBox/Buy/BuyButton
@onready var icon_rect: TextureRect = $Margin/HBox/Icon

var upgrade_def: Dictionary
var gm: GameManager
var upgrade_id: String

func setup(def: Dictionary, manager: GameManager) -> void:
	upgrade_def = def
	gm = manager
	upgrade_id = def.get("id", "")
	name_label.text = def.get("name", "Upgrade")
	desc_label.text = def.get("description", "")

	# Load icon texture if path provided
	var icon_path: String = def.get("icon", "")
	if icon_path != "" and ResourceLoader.exists(icon_path):
		var tex = load(icon_path)
		if tex:
			icon_rect.texture = tex
	else:
		# Fallback: create a simple colored texture
		var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		var col := Color(0.24, 0.35, 1.0) if def.get("type") == "active" else Color(0.0, 0.9, 0.46)
		img.fill(col)
		icon_rect.texture = ImageTexture.create_from_image(img)

	buy_button.pressed.connect(func(): buy_pressed.emit(upgrade_id))
	_apply_neobrutal_style()
	refresh()

func _apply_neobrutal_style() -> void:
	# Panel style with thick border + offset shadow feel
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.96, 0.94, 0.91)  # cream
	style.border_color = Color(0, 0, 0)
	style.set_border_width_all(3)
	style.set_corner_radius_all(8)
	style.content_margin_left = 4
	style.content_margin_right = 4
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	# solid shadow via expand
	style.shadow_color = Color(0, 0, 0, 1)
	style.shadow_size = 0
	style.shadow_offset = Vector2(4, 4)
	add_theme_stylebox_override("panel", style)

	# Buy button style
	var btn_normal := StyleBoxFlat.new()
	btn_normal.bg_color = Color(0.24, 0.35, 1.0)  # electric blue
	btn_normal.border_color = Color(0, 0, 0)
	btn_normal.set_border_width_all(3)
	btn_normal.set_corner_radius_all(6)
	btn_normal.shadow_color = Color(0, 0, 0, 1)
	btn_normal.shadow_offset = Vector2(3, 3)
	btn_normal.shadow_size = 0

	var btn_hover := btn_normal.duplicate()
	btn_hover.bg_color = Color(0.35, 0.45, 1.0)

	var btn_pressed := btn_normal.duplicate()
	btn_pressed.bg_color = Color(0.15, 0.25, 0.85)
	btn_pressed.shadow_offset = Vector2(1, 1)

	var btn_disabled := btn_normal.duplicate()
	btn_disabled.bg_color = Color(0.6, 0.6, 0.65)
	btn_disabled.shadow_offset = Vector2(0, 0)

	buy_button.add_theme_stylebox_override("normal", btn_normal)
	buy_button.add_theme_stylebox_override("hover", btn_hover)
	buy_button.add_theme_stylebox_override("pressed", btn_pressed)
	buy_button.add_theme_stylebox_override("disabled", btn_disabled)
	buy_button.add_theme_color_override("font_color", Color(1, 1, 1))
	buy_button.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	buy_button.add_theme_color_override("font_pressed_color", Color(1, 1, 1))
	buy_button.add_theme_color_override("font_disabled_color", Color(0.85, 0.85, 0.85))
	buy_button.add_theme_font_size_override("font_size", 15)

	name_label.add_theme_color_override("font_color", Color(0.1, 0.11, 0.18))
	cost_label.add_theme_color_override("font_color", Color(0.1, 0.11, 0.18))

func refresh() -> void:
	if not gm:
		return
	var level := gm.get_upgrade_level(upgrade_id)
	var max_lvl: int = int(upgrade_def.get("max_level", 999))
	level_label.text = "Ур. %d/%d" % [level, max_lvl]
	var cost := gm.get_upgrade_cost(upgrade_id)
	cost_label.text = NumberFormatter.format(cost) + " " + gm.resource_name
	buy_button.disabled = not gm.can_buy_upgrade(upgrade_id)
	buy_button.text = gm.get_ui_text("buy_button", "Купить")
	if level >= max_lvl:
		buy_button.text = "MAX"
		cost_label.text = "—"
