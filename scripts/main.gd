extends Control

@onready var resource_label: Label = $TopBar/ResourceLabel
@onready var click_button: Button = $Center/ClickButton
@onready var click_stat_label: Label = $Stats/ClickStat
@onready var passive_stat_label: Label = $Stats/PassiveStat
@onready var shop_button: Button = $BottomBar/ShopButton
@onready var shop_panel: Panel = $ShopPanel
@onready var shop_list: VBoxContainer = $ShopPanel/Margin/VBox/Scroll/UpgradeList
@onready var shop_title: Label = $ShopPanel/Margin/VBox/Title
@onready var close_shop_btn: Button = $ShopPanel/Margin/VBox/CloseButton
@onready var offline_popup: Panel = $OfflinePopup
@onready var offline_title: Label = $OfflinePopup/Margin/VBox/Title
@onready var offline_text: Label = $OfflinePopup/Margin/VBox/Text
@onready var offline_ok: Button = $OfflinePopup/Margin/VBox/OkButton
@onready var floating_container: Control = $FloatingTexts
@onready var theme_label: Label = $TopBar/ThemeLabel
@onready var background: ColorRect = $Background

var gm: GameManager
var floating_scene := preload("res://scenes/floating_text.tscn")
var upgrade_item_scene := preload("res://scenes/upgrade_item.tscn")

func _ready() -> void:
	gm = GameManager.new()
	add_child(gm)

	gm.resource_changed.connect(_on_resource_changed)
	gm.upgrades_changed.connect(_on_upgrades_changed)
	gm.click_performed.connect(_on_click_performed)
	gm.offline_earnings_ready.connect(_on_offline_earnings)

	click_button.pressed.connect(_on_click_pressed)
	shop_button.pressed.connect(_toggle_shop)
	close_shop_btn.pressed.connect(_toggle_shop)
	offline_ok.pressed.connect(func(): offline_popup.hide())

	_apply_neobrutal_theme()
	_apply_theme_ui()
	_rebuild_shop()
	_on_resource_changed(gm.resource_amount)
	_on_upgrades_changed()

	# Auto-save every 10 seconds
	var timer := Timer.new()
	timer.wait_time = 10.0
	timer.timeout.connect(gm.save_game)
	timer.autostart = true
	add_child(timer)

func _make_flat(bg: Color, border_w: int = 3, radius: int = 8, shadow_off: Vector2 = Vector2(4, 4)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = Color(0, 0, 0)
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.shadow_color = Color(0, 0, 0, 1)
	s.shadow_size = 0
	s.shadow_offset = shadow_off
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	return s

func _apply_neobrutal_theme() -> void:
	# Cream-ish dark background for neobrutal + tech
	background.color = Color(0.102, 0.106, 0.180)  # #1A1B2E

	# Resource label
	resource_label.add_theme_color_override("font_color", Color(0.96, 0.94, 0.91))
	resource_label.add_theme_font_size_override("font_size", 30)
	theme_label.add_theme_color_override("font_color", Color(0.6, 0.65, 0.85))

	# Click button — big neobrutal
	var cb_n := _make_flat(Color(0.24, 0.35, 1.0), 4, 12, Vector2(5, 5))
	var cb_h := _make_flat(Color(0.35, 0.48, 1.0), 4, 12, Vector2(5, 5))
	var cb_p := _make_flat(Color(0.15, 0.25, 0.85), 4, 12, Vector2(2, 2))
	click_button.add_theme_stylebox_override("normal", cb_n)
	click_button.add_theme_stylebox_override("hover", cb_h)
	click_button.add_theme_stylebox_override("pressed", cb_p)
	click_button.add_theme_color_override("font_color", Color(1, 1, 1))
	click_button.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	click_button.add_theme_color_override("font_pressed_color", Color(1, 1, 1))
	click_button.add_theme_font_size_override("font_size", 28)

	# Shop button
	var sb_n := _make_flat(Color(1.0, 0.84, 0.0), 3, 8, Vector2(4, 4))
	var sb_h := _make_flat(Color(1.0, 0.90, 0.25), 3, 8, Vector2(4, 4))
	var sb_p := _make_flat(Color(0.9, 0.7, 0.0), 3, 8, Vector2(1, 1))
	shop_button.add_theme_stylebox_override("normal", sb_n)
	shop_button.add_theme_stylebox_override("hover", sb_h)
	shop_button.add_theme_stylebox_override("pressed", sb_p)
	shop_button.add_theme_color_override("font_color", Color(0.1, 0.11, 0.18))
	shop_button.add_theme_color_override("font_hover_color", Color(0.1, 0.11, 0.18))
	shop_button.add_theme_font_size_override("font_size", 18)

	# Shop panel
	var sp := _make_flat(Color(0.96, 0.94, 0.91), 4, 12, Vector2(6, 6))
	shop_panel.add_theme_stylebox_override("panel", sp)
	shop_title.add_theme_color_override("font_color", Color(0.1, 0.11, 0.18))
	shop_title.add_theme_font_size_override("font_size", 26)

	var close_n := _make_flat(Color(1.0, 0.24, 0.44), 3, 8, Vector2(3, 3))
	var close_h := _make_flat(Color(1.0, 0.35, 0.55), 3, 8, Vector2(3, 3))
	close_shop_btn.add_theme_stylebox_override("normal", close_n)
	close_shop_btn.add_theme_stylebox_override("hover", close_h)
	close_shop_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	close_shop_btn.add_theme_color_override("font_hover_color", Color(1, 1, 1))

	# Offline popup
	var op := _make_flat(Color(0.96, 0.94, 0.91), 4, 12, Vector2(6, 6))
	offline_popup.add_theme_stylebox_override("panel", op)
	offline_title.add_theme_color_override("font_color", Color(0.1, 0.11, 0.18))
	offline_text.add_theme_color_override("font_color", Color(0.2, 0.22, 0.3))
	var ok_n := _make_flat(Color(0.0, 0.9, 0.46), 3, 8, Vector2(3, 3))
	offline_ok.add_theme_stylebox_override("normal", ok_n)
	offline_ok.add_theme_color_override("font_color", Color(0.1, 0.11, 0.18))

	# Stats colors
	click_stat_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.0))
	passive_stat_label.add_theme_color_override("font_color", Color(0.0, 0.9, 0.46))

func _apply_theme_ui() -> void:
	theme_label.text = gm.get_theme_name()
	var cb: Dictionary = gm.theme_data.get("click_button", {})
	click_button.text = cb.get("text", "Click")
	shop_title.text = gm.get_ui_text("shop_title", "Upgrades")
	offline_title.text = gm.get_ui_text("offline_popup_title", "While you were away...")

func _on_resource_changed(amount: float) -> void:
	resource_label.text = "%s %s" % [NumberFormatter.format(amount), gm.resource_name]
	# subtle pulse on big changes
	var tw := create_tween()
	tw.tween_property(resource_label, "scale", Vector2(1.08, 1.08), 0.08)
	tw.tween_property(resource_label, "scale", Vector2(1.0, 1.0), 0.12)

func _on_upgrades_changed() -> void:
	click_stat_label.text = gm.get_ui_text("click_stat", "+{value} per click").format({
		"value": NumberFormatter.format(gm.click_power)
	})
	passive_stat_label.text = gm.get_ui_text("passive_stat", "+{value}/sec").format({
		"value": NumberFormatter.format(gm.auto_income_per_sec)
	})
	_update_shop_items()

func _on_click_pressed() -> void:
	gm.perform_click()
	# Juice: scale spring
	var tw := create_tween()
	tw.tween_property(click_button, "scale", Vector2(0.92, 0.92), 0.05)
	tw.tween_property(click_button, "scale", Vector2(1.06, 1.06), 0.07)
	tw.tween_property(click_button, "scale", Vector2(1.0, 1.0), 0.08)

func _on_click_performed(amount: float) -> void:
	_spawn_floating_text("+" + NumberFormatter.format(amount), click_button.global_position + click_button.size / 2)

func _spawn_floating_text(txt: String, pos: Vector2) -> void:
	var ft = floating_scene.instantiate()
	floating_container.add_child(ft)
	ft.global_position = pos + Vector2(randf_range(-30, 30), -10)
	ft.setup(txt)

func _toggle_shop() -> void:
	shop_panel.visible = not shop_panel.visible
	if shop_panel.visible:
		_update_shop_items()

func _rebuild_shop() -> void:
	for c in shop_list.get_children():
		c.queue_free()
	# Group by category for nicer display
	var categories := ["tools", "team", "infra", "management", "ai"]
	var cat_names := {
		"tools": "🔧 Инструменты",
		"team": "👥 Команда",
		"infra": "⚙️ Инфра",
		"management": "📋 Менеджмент",
		"ai": "🤖 ИИ"
	}
	var by_cat: Dictionary = {}
	for u in gm.upgrades_def:
		var cat: String = u.get("category", "tools")
		if not by_cat.has(cat):
			by_cat[cat] = []
		by_cat[cat].append(u)

	for cat in categories:
		if not by_cat.has(cat):
			continue
		var header := Label.new()
		header.text = cat_names.get(cat, cat)
		header.add_theme_font_size_override("font_size", 16)
		header.add_theme_color_override("font_color", Color(0.15, 0.16, 0.25))
		shop_list.add_child(header)
		for u in by_cat[cat]:
			var item = upgrade_item_scene.instantiate()
			shop_list.add_child(item)
			item.setup(u, gm)
			item.buy_pressed.connect(_on_buy_upgrade)

func _update_shop_items() -> void:
	for item in shop_list.get_children():
		if item.has_method("refresh"):
			item.refresh()

func _on_buy_upgrade(id: String) -> void:
	if gm.buy_upgrade(id):
		_update_shop_items()
		# Flash feedback on resource
		var tw := create_tween()
		tw.tween_property(resource_label, "modulate", Color(0.0, 0.9, 0.46), 0.1)
		tw.tween_property(resource_label, "modulate", Color(1, 1, 1), 0.25)

func _on_offline_earnings(amount: float) -> void:
	var template: String = gm.get_ui_text("offline_popup_text", "You earned {amount}")
	offline_text.text = template.format({"amount": NumberFormatter.format(amount)})
	offline_popup.show()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		if gm:
			gm.save_game()
