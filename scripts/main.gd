extends Control

@onready var resource_label: Label = $UILayer/UIRoot/TopBar/ResourcePanel/Margin/ResourceLabel
@onready var resource_panel: PanelContainer = $UILayer/UIRoot/TopBar/ResourcePanel
@onready var click_stat_label: Label = $UILayer/UIRoot/Stats/ClickStat
@onready var passive_stat_label: Label = $UILayer/UIRoot/Stats/PassiveStat
@onready var shop_button: Button = $UILayer/UIRoot/BottomBar/ShopButton
@onready var decor_button: Button = $UILayer/UIRoot/BottomBar/DecorButton
@onready var shop_panel: Panel = $ModalLayer/ModalRoot/ShopPanel
@onready var shop_list: VBoxContainer = $ModalLayer/ModalRoot/ShopPanel/Margin/VBox/Scroll/UpgradeList
@onready var shop_title: Label = $ModalLayer/ModalRoot/ShopPanel/Margin/VBox/Title
@onready var close_shop_btn: Button = $ModalLayer/ModalRoot/ShopPanel/Margin/VBox/CloseButton
@onready var decor_panel: Panel = $ModalLayer/ModalRoot/DecorPanel
@onready var decor_list: VBoxContainer = $ModalLayer/ModalRoot/DecorPanel/Margin/VBox/Scroll/DecorList
@onready var decor_title: Label = $ModalLayer/ModalRoot/DecorPanel/Margin/VBox/Title
@onready var close_decor_btn: Button = $ModalLayer/ModalRoot/DecorPanel/Margin/VBox/CloseButton
@onready var offline_popup: Panel = $ModalLayer/ModalRoot/OfflinePopup
@onready var offline_title: Label = $ModalLayer/ModalRoot/OfflinePopup/Margin/VBox/Title
@onready var offline_text: Label = $ModalLayer/ModalRoot/OfflinePopup/Margin/VBox/Text
@onready var offline_ok: Button = $ModalLayer/ModalRoot/OfflinePopup/Margin/VBox/OkButton
@onready var floating_container: Control = $UILayer/UIRoot/FloatingTexts
@onready var particles_container: Control = $UILayer/UIRoot/ClickParticles
@onready var theme_label: Label = $UILayer/UIRoot/TopBar/ThemeLabel
@onready var office: Control = $WorldLayer/Office
@onready var click_hint: Label = $UILayer/UIRoot/ClickHint

var gm: GameManager
var office_mgr: OfficeManager
var floating_scene := preload("res://scenes/floating_text.tscn")
var upgrade_item_scene := preload("res://scenes/upgrade_item.tscn")

const CODE_PARTICLES := ["{ }", "</>", "01", "=>", "fn", "&&", "||", "++", "AI", "OK"]

func _ready() -> void:
	gm = GameManager.new()
	add_child(gm)

	office_mgr = office as OfficeManager
	if office_mgr:
		office_mgr.setup(gm)

	gm.resource_changed.connect(_on_resource_changed)
	gm.upgrades_changed.connect(_on_upgrades_changed)
	gm.click_performed.connect(_on_click_performed)
	gm.offline_earnings_ready.connect(_on_offline_earnings)

	shop_button.pressed.connect(_toggle_shop)
	close_shop_btn.pressed.connect(_toggle_shop)
	decor_button.pressed.connect(_toggle_decor)
	close_decor_btn.pressed.connect(_toggle_decor)
	offline_ok.pressed.connect(func():
		offline_popup.hide()
		_update_modal_layers()
	)

	_apply_neobrutal_theme()
	_apply_theme_ui()
	_rebuild_shop()
	_rebuild_decor_shop()
	_on_resource_changed(gm.resource_amount)
	_on_upgrades_changed()

	var timer := Timer.new()
	timer.wait_time = 10.0
	timer.timeout.connect(gm.save_game)
	timer.autostart = true
	add_child(timer)

	# Hint fades after a few seconds
	if click_hint:
		var tw := create_tween()
		tw.tween_interval(4.0)
		tw.tween_property(click_hint, "modulate:a", 0.0, 1.2)

func _gui_input(event: InputEvent) -> void:
	# Click / tap anywhere on main (panels absorb their own events)
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_do_click(mb.position)
			accept_event()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_do_click(st.position)
			accept_event()

func _unhandled_input(event: InputEvent) -> void:
	# Fallback if something else didn't consume
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_do_click(get_global_mouse_position() - global_position)
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_do_click(st.position)

func _do_click(local_pos: Vector2) -> void:
	# Don't click-through when shop/decor/offline open
	if shop_panel.visible or decor_panel.visible or offline_popup.visible:
		return
	gm.perform_click()
	_spawn_click_feedback(local_pos)

func _spawn_click_feedback(local_pos: Vector2) -> void:
	var global_pt := global_position + local_pos
	# soft ripple circle
	var ripple := ColorRect.new()
	ripple.color = Color(0.24, 0.35, 1.0, 0.35)
	ripple.size = Vector2(24, 24)
	ripple.pivot_offset = Vector2(12, 12)
	ripple.mouse_filter = Control.MOUSE_FILTER_IGNORE
	particles_container.add_child(ripple)
	ripple.global_position = global_pt - Vector2(12, 12)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ripple, "scale", Vector2(4.5, 4.5), 0.35).set_ease(Tween.EASE_OUT)
	tw.tween_property(ripple, "modulate:a", 0.0, 0.35)
	tw.chain().tween_callback(ripple.queue_free)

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
	# High-contrast balance counter (doesn't blend into background)
	var bal := StyleBoxFlat.new()
	bal.bg_color = Color(0.96, 0.94, 0.91)  # cream
	bal.border_color = Color(0, 0, 0)
	bal.set_border_width_all(3)
	bal.set_corner_radius_all(10)
	bal.shadow_color = Color(0, 0, 0, 1)
	bal.shadow_size = 0
	bal.shadow_offset = Vector2(4, 4)
	resource_panel.add_theme_stylebox_override("panel", bal)
	resource_label.add_theme_color_override("font_color", Color(0.08, 0.09, 0.16))  # near-black
	resource_label.add_theme_font_size_override("font_size", 26)
	theme_label.add_theme_color_override("font_color", Color(0.95, 0.95, 1.0))
	# subtle shadow on theme title for readability
	theme_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	theme_label.add_theme_constant_override("shadow_offset_x", 2)
	theme_label.add_theme_constant_override("shadow_offset_y", 2)
	# stats also need outline so they don't melt into bg
	click_stat_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	click_stat_label.add_theme_constant_override("shadow_offset_x", 2)
	click_stat_label.add_theme_constant_override("shadow_offset_y", 2)
	passive_stat_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	passive_stat_label.add_theme_constant_override("shadow_offset_x", 2)
	passive_stat_label.add_theme_constant_override("shadow_offset_y", 2)

	var sb_n := _make_flat(Color(1.0, 0.84, 0.0), 3, 8, Vector2(4, 4))
	var sb_h := _make_flat(Color(1.0, 0.90, 0.25), 3, 8, Vector2(4, 4))
	var sb_p := _make_flat(Color(0.9, 0.7, 0.0), 3, 8, Vector2(1, 1))
	shop_button.add_theme_stylebox_override("normal", sb_n)
	shop_button.add_theme_stylebox_override("hover", sb_h)
	shop_button.add_theme_stylebox_override("pressed", sb_p)
	shop_button.add_theme_color_override("font_color", Color(0.1, 0.11, 0.18))
	shop_button.add_theme_color_override("font_hover_color", Color(0.1, 0.11, 0.18))
	shop_button.add_theme_font_size_override("font_size", 16)

	var db_n := _make_flat(Color(0.0, 0.9, 0.46), 3, 8, Vector2(4, 4))
	var db_h := _make_flat(Color(0.2, 1.0, 0.55), 3, 8, Vector2(4, 4))
	var db_p := _make_flat(Color(0.0, 0.7, 0.35), 3, 8, Vector2(1, 1))
	decor_button.add_theme_stylebox_override("normal", db_n)
	decor_button.add_theme_stylebox_override("hover", db_h)
	decor_button.add_theme_stylebox_override("pressed", db_p)
	decor_button.add_theme_color_override("font_color", Color(0.1, 0.11, 0.18))
	decor_button.add_theme_color_override("font_hover_color", Color(0.1, 0.11, 0.18))
	decor_button.add_theme_font_size_override("font_size", 16)

	var sp := _make_flat(Color(0.96, 0.94, 0.91), 4, 12, Vector2(6, 6))
	shop_panel.add_theme_stylebox_override("panel", sp)
	shop_title.add_theme_color_override("font_color", Color(0.1, 0.11, 0.18))
	shop_title.add_theme_font_size_override("font_size", 26)
	decor_panel.add_theme_stylebox_override("panel", sp)
	decor_title.add_theme_color_override("font_color", Color(0.1, 0.11, 0.18))
	decor_title.add_theme_font_size_override("font_size", 26)

	var close_n := _make_flat(Color(1.0, 0.24, 0.44), 3, 8, Vector2(3, 3))
	var close_h := _make_flat(Color(1.0, 0.35, 0.55), 3, 8, Vector2(3, 3))
	for btn in [close_shop_btn, close_decor_btn]:
		btn.add_theme_stylebox_override("normal", close_n)
		btn.add_theme_stylebox_override("hover", close_h)
		btn.add_theme_color_override("font_color", Color(1, 1, 1))
		btn.add_theme_color_override("font_hover_color", Color(1, 1, 1))

	var op := _make_flat(Color(0.96, 0.94, 0.91), 4, 12, Vector2(6, 6))
	offline_popup.add_theme_stylebox_override("panel", op)
	offline_title.add_theme_color_override("font_color", Color(0.1, 0.11, 0.18))
	offline_text.add_theme_color_override("font_color", Color(0.2, 0.22, 0.3))
	var ok_n := _make_flat(Color(0.0, 0.9, 0.46), 3, 8, Vector2(3, 3))
	offline_ok.add_theme_stylebox_override("normal", ok_n)
	offline_ok.add_theme_color_override("font_color", Color(0.1, 0.11, 0.18))

	click_stat_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.0))
	passive_stat_label.add_theme_color_override("font_color", Color(0.0, 0.9, 0.46))
	if click_hint:
		click_hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
		click_hint.add_theme_font_size_override("font_size", 18)

func _apply_theme_ui() -> void:
	theme_label.text = gm.get_theme_name()
	shop_title.text = gm.get_ui_text("shop_title", "Улучшения")
	decor_title.text = "Декор офиса"
	offline_title.text = gm.get_ui_text("offline_popup_title", "Пока вас не было...")

func _on_resource_changed(amount: float) -> void:
	resource_label.text = "%s %s" % [NumberFormatter.format(amount), gm.resource_name]
	resource_label.pivot_offset = resource_label.size / 2.0
	var tw := create_tween()
	tw.tween_property(resource_label, "scale", Vector2(1.08, 1.08), 0.08)
	tw.tween_property(resource_label, "scale", Vector2(1.0, 1.0), 0.12)

func _on_upgrades_changed() -> void:
	click_stat_label.text = gm.get_ui_text("click_stat", "+{value} за клик").format({
		"value": NumberFormatter.format(gm.click_power)
	})
	passive_stat_label.text = gm.get_ui_text("passive_stat", "+{value}/сек").format({
		"value": NumberFormatter.format(gm.auto_income_per_sec)
	})
	_update_shop_items()

func _on_click_performed(amount: float) -> void:
	var pos := get_global_mouse_position()
	_spawn_floating_text("+" + NumberFormatter.format(amount), pos)
	_spawn_code_particles(pos)

func _spawn_floating_text(txt: String, pos: Vector2) -> void:
	var ft = floating_scene.instantiate()
	floating_container.add_child(ft)
	ft.global_position = pos + Vector2(randf_range(-24, 24), -12)
	ft.setup(txt)

func _spawn_code_particles(origin: Vector2) -> void:
	var count := randi_range(5, 8)
	for i in count:
		var lbl := Label.new()
		lbl.text = CODE_PARTICLES[randi() % CODE_PARTICLES.size()]
		lbl.add_theme_font_size_override("font_size", randi_range(14, 20))
		lbl.add_theme_color_override("font_color", Color(0.0, 0.9, 0.46) if i % 2 == 0 else Color(0.24, 0.35, 1.0))
		lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 1))
		lbl.add_theme_constant_override("shadow_offset_x", 1)
		lbl.add_theme_constant_override("shadow_offset_y", 1)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		particles_container.add_child(lbl)
		lbl.global_position = origin + Vector2(randf_range(-8, 8), randf_range(-8, 8))
		var angle := randf() * TAU
		var dist := randf_range(50, 130)
		var target := origin + Vector2(cos(angle), sin(angle)) * dist + Vector2(0, -30)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(lbl, "global_position", target, randf_range(0.4, 0.7)).set_ease(Tween.EASE_OUT)
		tw.tween_property(lbl, "modulate:a", 0.0, 0.65).set_delay(0.12)
		tw.tween_property(lbl, "rotation", randf_range(-0.7, 0.7), 0.55)
		tw.chain().tween_callback(lbl.queue_free)

func _toggle_shop() -> void:
	shop_panel.visible = not shop_panel.visible
	if shop_panel.visible:
		decor_panel.visible = false
		_update_shop_items()
	_update_modal_layers()

func _toggle_decor() -> void:
	decor_panel.visible = not decor_panel.visible
	if decor_panel.visible:
		shop_panel.visible = false
		_update_decor_items()
	_update_modal_layers()

func _update_modal_layers() -> void:
	# Office stays on WorldLayer(0); modals on ModalLayer(20) — always above.
	# Also dim the world slightly when a shop is open.
	var modal_open := shop_panel.visible or decor_panel.visible or offline_popup.visible
	if office:
		office.modulate = Color(0.55, 0.55, 0.6, 1.0) if modal_open else Color(1, 1, 1, 1)

func _rebuild_shop() -> void:
	for c in shop_list.get_children():
		c.queue_free()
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
		var tw := create_tween()
		tw.tween_property(resource_label, "modulate", Color(0.0, 0.9, 0.46), 0.1)
		tw.tween_property(resource_label, "modulate", Color(1, 1, 1), 0.25)

func _rebuild_decor_shop() -> void:
	for c in decor_list.get_children():
		c.queue_free()
	for d in gm.decor_def:
		decor_list.add_child(_make_decor_row(d))

func _make_decor_row(def: Dictionary) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.96, 0.94, 0.91)
	style.border_color = Color(0, 0, 0)
	style.set_border_width_all(3)
	style.set_corner_radius_all(8)
	style.shadow_color = Color(0, 0, 0, 1)
	style.shadow_offset = Vector2(3, 3)
	style.shadow_size = 0
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size = Vector2(0, 80)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	panel.add_child(margin)
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	margin.add_child(hbox)
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(56, 56)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var path: String = def.get("icon", "")
	if path != "" and ResourceLoader.exists(path):
		icon.texture = load(path)
	hbox.add_child(icon)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name_l := Label.new()
	name_l.text = def.get("name", "")
	name_l.add_theme_font_size_override("font_size", 17)
	name_l.add_theme_color_override("font_color", Color(0.1, 0.11, 0.18))
	var desc_l := Label.new()
	desc_l.text = def.get("description", "")
	desc_l.add_theme_font_size_override("font_size", 12)
	desc_l.add_theme_color_override("font_color", Color(0.4, 0.4, 0.45))
	info.add_child(name_l)
	info.add_child(desc_l)
	hbox.add_child(info)
	var buy_col := VBoxContainer.new()
	var cost_l := Label.new()
	cost_l.name = "Cost"
	cost_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cost_l.add_theme_font_size_override("font_size", 13)
	cost_l.add_theme_color_override("font_color", Color(0.1, 0.11, 0.18))
	var buy_btn := Button.new()
	buy_btn.name = "BuyBtn"
	buy_btn.custom_minimum_size = Vector2(100, 36)
	buy_btn.text = "Купить"
	buy_btn.add_theme_stylebox_override("normal", _make_flat(Color(0.24, 0.35, 1.0), 3, 6, Vector2(2, 2)))
	buy_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	var id: String = def.get("id", "")
	buy_btn.pressed.connect(func():
		if gm.buy_decor(id):
			_update_decor_items()
	)
	buy_col.add_child(cost_l)
	buy_col.add_child(buy_btn)
	hbox.add_child(buy_col)
	panel.set_meta("decor_id", id)
	return panel

func _update_decor_items() -> void:
	for row in decor_list.get_children():
		if not row.has_meta("decor_id"):
			continue
		var id: String = row.get_meta("decor_id")
		var cost_l: Label = row.find_child("Cost", true, false)
		var buy_btn: Button = row.find_child("BuyBtn", true, false)
		if gm.is_decor_owned(id):
			if cost_l:
				cost_l.text = "✓ Куплено"
			if buy_btn:
				buy_btn.disabled = true
				buy_btn.text = "Есть"
		else:
			if cost_l:
				cost_l.text = NumberFormatter.format(gm.get_decor_cost(id)) + " " + gm.resource_name
			if buy_btn:
				buy_btn.disabled = not gm.can_buy_decor(id)
				buy_btn.text = "Купить"

func _on_offline_earnings(amount: float) -> void:
	var template: String = gm.get_ui_text("offline_popup_text", "Ваша команда написала {amount} строк кода!")
	offline_text.text = template.format({"amount": NumberFormatter.format(amount)})
	offline_popup.show()
	_update_modal_layers()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		if gm:
			gm.save_game()
