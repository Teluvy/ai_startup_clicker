extends Control

@onready var resource_label: Label = $UILayer/UIRoot/TopBar/ResourcePanel/Margin/ResourceLabel
@onready var resource_panel: PanelContainer = $UILayer/UIRoot/TopBar/ResourcePanel
@onready var click_stat_label: Label = $UILayer/UIRoot/Stats/ClickStat
@onready var passive_stat_label: Label = $UILayer/UIRoot/Stats/PassiveStat
@onready var shop_button: Button = $UILayer/UIRoot/BottomBar/Row1/ShopButton
@onready var decor_button: Button = $UILayer/UIRoot/BottomBar/Row1/DecorButton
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
var admin_panel: Panel
var admin_list: VBoxContainer
var admin_open: bool = false
var _ideas_panel: Panel
var _projects_panel: Panel
var _invest_panel: Panel
var _skills_panel: Panel
var _settings_panel: Panel
var reset_btn: Button
var admin_btn: Button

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
	_build_reset_button()
	_build_admin_ui()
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
	# Don't click-through when any modal open
	if shop_panel.visible or decor_panel.visible or offline_popup.visible or admin_open:
		return
	if (_ideas_panel and _ideas_panel.visible) or (_projects_panel and _projects_panel.visible):
		return
	if (_invest_panel and _invest_panel.visible) or (_skills_panel and _skills_panel.visible) or (_settings_panel and _settings_panel.visible):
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
		var scroll: ScrollContainer = $ModalLayer/ModalRoot/ShopPanel/Margin/VBox/Scroll
		var vbox: VBoxContainer = $ModalLayer/ModalRoot/ShopPanel/Margin/VBox
		vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_ensure_panel_scroll(scroll)
		_update_shop_items()
	_update_modal_layers()


func _ensure_panel_scroll(scroll: ScrollContainer) -> void:
	if scroll == null:
		return
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	# Touch: start drag on empty / PASS areas of children
	scroll.scroll_deadzone = 16
	for child in scroll.get_children():
		if child is Control:
			(child as Control).size_flags_vertical = 0
			(child as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
			(child as Control).mouse_filter = Control.MOUSE_FILTER_PASS

func _toggle_decor() -> void:
	decor_panel.visible = not decor_panel.visible
	if decor_panel.visible:
		shop_panel.visible = false
		var scroll: ScrollContainer = $ModalLayer/ModalRoot/DecorPanel/Margin/VBox/Scroll
		var vbox: VBoxContainer = $ModalLayer/ModalRoot/DecorPanel/Margin/VBox
		vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_ensure_panel_scroll(scroll)
		_update_decor_items()
		# Reset scroll to top so list is usable
		if scroll:
			scroll.scroll_vertical = 0
	_update_modal_layers()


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
	# PASS: swipe over the card goes to ScrollContainer; only buttons capture taps
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	panel.add_child(margin)
	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_PASS
	hbox.add_theme_constant_override("separation", 12)
	margin.add_child(hbox)
	var icon := TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.custom_minimum_size = Vector2(56, 56)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var path: String = def.get("icon", "")
	if path != "" and ResourceLoader.exists(path):
		icon.texture = load(path)
	hbox.add_child(icon)
	var info := VBoxContainer.new()
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name_l := Label.new()
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_l.text = def.get("name", "")
	name_l.add_theme_font_size_override("font_size", 17)
	name_l.add_theme_color_override("font_color", Color(0.1, 0.11, 0.18))
	var desc_l := Label.new()
	desc_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desc_l.text = def.get("description", "")
	desc_l.add_theme_font_size_override("font_size", 12)
	desc_l.add_theme_color_override("font_color", Color(0.4, 0.4, 0.45))
	info.add_child(name_l)
	info.add_child(desc_l)
	hbox.add_child(info)
	var buy_col := VBoxContainer.new()
	buy_col.mouse_filter = Control.MOUSE_FILTER_PASS
	var cost_l := Label.new()
	cost_l.name = "Cost"
	cost_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cost_l.add_theme_font_size_override("font_size", 13)
	cost_l.add_theme_color_override("font_color", Color(0.1, 0.11, 0.18))
	var buy_btn := Button.new()
	buy_btn.name = "BuyBtn"
	buy_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	buy_btn.custom_minimum_size = Vector2(100, 36)
	buy_btn.text = "Купить"
	buy_btn.add_theme_stylebox_override("normal", _make_flat(Color(0.24, 0.35, 1.0), 3, 6, Vector2(2, 2)))
	buy_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	var id: String = def.get("id", "")
	buy_btn.pressed.connect(func():
		if gm.buy_decor(id):
			_update_decor_items()
	)
	var sell_btn := Button.new()
	sell_btn.name = "SellBtn"
	sell_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	sell_btn.custom_minimum_size = Vector2(100, 36)
	sell_btn.text = "Убрать"
	sell_btn.visible = false
	sell_btn.add_theme_stylebox_override("normal", _make_flat(Color(0.75, 0.3, 0.3), 3, 6, Vector2(2, 2)))
	sell_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	sell_btn.pressed.connect(func():
		if gm.sell_decor(id):
			_update_decor_items()
	)
	buy_col.add_child(cost_l)
	buy_col.add_child(buy_btn)
	buy_col.add_child(sell_btn)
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
		var sell_btn: Button = row.find_child("SellBtn", true, false)
		if gm.is_decor_owned(id):
			if cost_l:
				var refund := gm.get_decor_cost(id) * 0.5
				cost_l.text = "✓ Есть · возврат " + NumberFormatter.format(refund)
			if buy_btn:
				buy_btn.visible = false
			if sell_btn:
				sell_btn.visible = true
				sell_btn.disabled = false
		else:
			if cost_l:
				cost_l.text = NumberFormatter.format(gm.get_decor_cost(id)) + " " + gm.resource_name
			if buy_btn:
				buy_btn.visible = true
				buy_btn.disabled = not gm.can_buy_decor(id)
				buy_btn.text = "Купить"
			if sell_btn:
				sell_btn.visible = false

func _on_offline_earnings(amount: float) -> void:
	var template: String = gm.get_ui_text("offline_popup_text", "Ваша команда написала {amount} строк кода!")
	offline_text.text = template.format({"amount": NumberFormatter.format(amount)})
	offline_popup.show()
	_update_modal_layers()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		if gm:
			gm.save_game()


func _build_reset_button() -> void:
	# Place under shop close button area — added to shop VBox
	var vbox: VBoxContainer = $ModalLayer/ModalRoot/ShopPanel/Margin/VBox
	reset_btn = Button.new()
	reset_btn.name = "ResetButton"
	reset_btn.text = "Сбросить прогресс"
	reset_btn.custom_minimum_size = Vector2(0, 44)
	# insert after CloseButton (index 1)
	vbox.add_child(reset_btn)
	vbox.move_child(reset_btn, 2)
	var st := _make_flat(Color(0.85, 0.15, 0.2), 3, 8, Vector2(3, 3))
	reset_btn.add_theme_stylebox_override("normal", st)
	reset_btn.add_theme_stylebox_override("hover", _make_flat(Color(1.0, 0.25, 0.3), 3, 8, Vector2(3, 3)))
	reset_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	reset_btn.pressed.connect(_on_reset_pressed)

func _on_reset_pressed() -> void:
	gm.reset_progress()
	_update_shop_items()
	_update_decor_items()
	if reset_btn:
		reset_btn.text = "Сброшено!"
		get_tree().create_timer(1.0).timeout.connect(func():
			if reset_btn:
				reset_btn.text = "Сбросить прогресс"
		)



func _build_admin_ui() -> void:
	_rebuild_bottom_nav()
	_build_settings_button()
	_build_room_tabs()
	_build_side_admin_panel()  # still exists for admin, opened from settings
	_build_extra_panels()
	_build_investments_panel()
	_build_skills_panel()
	_build_settings_panel()
	gm.minigame_available.connect(_on_minigame_available)
	gm.claude_bonus.connect(_on_claude_bonus)
	gm.upgrades_changed.connect(_refresh_room_tabs)
	gm.achievement_unlocked.connect(_on_ach_banner)
	gm.market_spike.connect(_on_market_spike)
	_refresh_room_tabs()

func _rebuild_bottom_nav() -> void:
	var bar: VBoxContainer = $UILayer/UIRoot/BottomBar
	var row1: HBoxContainer = bar.get_node("Row1")
	var row2: HBoxContainer = bar.get_node_or_null("Row2")
	if row2 == null:
		row2 = HBoxContainer.new()
		row2.name = "Row2"
		row2.add_theme_constant_override("separation", 10)
		row2.alignment = BoxContainer.ALIGNMENT_CENTER
		bar.add_child(row2)
	# Clear dynamic buttons (keep Shop+Decor in row1)
	for c in row1.get_children():
		if c != shop_button and c != decor_button:
			c.queue_free()
	for c in row2.get_children():
		c.queue_free()

	# Style primary buttons larger
	shop_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_button.custom_minimum_size = Vector2(120, 52)
	shop_button.add_theme_stylebox_override("normal", _make_flat(Color(0.95, 0.82, 0.2), 3, 10, Vector2(3, 3)))
	shop_button.add_theme_color_override("font_color", Color(0.1, 0.1, 0.12))
	decor_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	decor_button.custom_minimum_size = Vector2(120, 52)
	decor_button.add_theme_stylebox_override("normal", _make_flat(Color(0.35, 0.85, 0.7), 3, 10, Vector2(3, 3)))
	decor_button.add_theme_color_override("font_color", Color(0.05, 0.15, 0.12))

	var inv_btn := Button.new()
	inv_btn.text = "Инвестиции"
	inv_btn.custom_minimum_size = Vector2(120, 52)
	inv_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inv_btn.add_theme_stylebox_override("normal", _make_flat(Color(0.25, 0.45, 0.95), 3, 10, Vector2(3, 3)))
	inv_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	inv_btn.pressed.connect(_toggle_investments)
	row1.add_child(inv_btn)

	# Secondary row
	var proj_btn := Button.new()
	proj_btn.text = "Проекты"
	proj_btn.custom_minimum_size = Vector2(100, 42)
	proj_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	proj_btn.add_theme_stylebox_override("normal", _make_flat(Color(0.55, 0.55, 0.7), 2, 8, Vector2(2, 2)))
	proj_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	proj_btn.pressed.connect(_toggle_projects)
	row2.add_child(proj_btn)

	var ideas_btn := Button.new()
	ideas_btn.text = "Идеи"
	ideas_btn.custom_minimum_size = Vector2(100, 42)
	ideas_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ideas_btn.add_theme_stylebox_override("normal", _make_flat(Color(0.5, 0.6, 0.55), 2, 8, Vector2(2, 2)))
	ideas_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	ideas_btn.pressed.connect(_toggle_ideas)
	row2.add_child(ideas_btn)

	var skills_btn := Button.new()
	skills_btn.text = "Навыки"
	skills_btn.custom_minimum_size = Vector2(100, 42)
	skills_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skills_btn.add_theme_stylebox_override("normal", _make_flat(Color(0.24, 0.35, 0.99), 2, 8, Vector2(2, 2)))
	skills_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	skills_btn.pressed.connect(_toggle_skills)
	row2.add_child(skills_btn)

func _build_settings_button() -> void:
	# Gear sits in TopBar next to balance — no overlap
	var top: HBoxContainer = $UILayer/UIRoot/TopBar
	var gear := Button.new()
	gear.name = "SettingsGear"
	gear.text = "⚙️"
	gear.custom_minimum_size = Vector2(48, 48)
	gear.focus_mode = Control.FOCUS_NONE
	gear.add_theme_stylebox_override("normal", _make_flat(Color(0.18, 0.18, 0.24, 0.75), 2, 12, Vector2(1, 1)))
	gear.add_theme_stylebox_override("pressed", _make_flat(Color(0.28, 0.28, 0.36, 0.9), 2, 12, Vector2(0, 0)))
	gear.add_theme_font_size_override("font_size", 20)
	gear.pressed.connect(_toggle_settings)
	top.add_child(gear)
	# Theme label shouldn't steal all space from balance
	if theme_label:
		theme_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		theme_label.add_theme_font_size_override("font_size", 14)

func _update_xp_label(_xp: int = 0) -> void:
	# XP only shown inside skills panel (refreshed when open)
	pass

func _get_xp_icon() -> Texture2D:
	var path: String = str(gm.theme_data.get("xp_icon", "res://themes/ai_startup/sprites/ui/xp_icon.png"))
	if path != "" and ResourceLoader.exists(path):
		return load(path)
	return null

func _build_room_tabs() -> void:
	var ui_root: Control = $UILayer/UIRoot
	if ui_root.get_node_or_null("RoomTabs"):
		return
	var tabs := HBoxContainer.new()
	tabs.name = "RoomTabs"
	tabs.set_anchors_preset(Control.PRESET_TOP_WIDE)
	tabs.offset_top = 112
	tabs.offset_bottom = 148
	tabs.offset_left = 12
	tabs.offset_right = -12
	tabs.add_theme_constant_override("separation", 8)
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	ui_root.add_child(tabs)
	for r in [{"id": "dev", "name": "Разработка"}, {"id": "infra", "name": "Инфра"}, {"id": "management", "name": "Менеджмент"}]:
		var b := Button.new()
		b.text = r["name"]
		b.custom_minimum_size = Vector2(110, 32)
		b.set_meta("room_id", r["id"])
		b.set_meta("room_name", r["name"])
		b.pressed.connect(_on_room_tab.bind(r["id"]))
		b.add_theme_stylebox_override("normal", _make_flat(Color(0.96, 0.94, 0.91), 2, 6, Vector2(2, 2)))
		b.add_theme_color_override("font_color", Color(0.1, 0.1, 0.15))
		tabs.add_child(b)

func _is_room_unlocked(room_id: String) -> bool:
	if room_id == "dev":
		return true
	if room_id == "infra":
		return gm.get_upgrade_level("devops") > 0
	if room_id == "management":
		return gm.get_upgrade_level("product_manager") > 0
	return true

func _refresh_room_tabs() -> void:
	var tabs: HBoxContainer = $UILayer/UIRoot.get_node_or_null("RoomTabs")
	if not tabs:
		return
	for b in tabs.get_children():
		if not b.has_meta("room_id"):
			continue
		var rid: String = str(b.get_meta("room_id"))
		var rname: String = str(b.get_meta("room_name"))
		if _is_room_unlocked(rid):
			b.text = rname
			b.modulate = Color(1, 1, 1, 1)
		else:
			b.text = rname + " 🔒"
			b.modulate = Color(0.85, 0.85, 0.85, 1)

func _on_room_tab(room_id: String) -> void:
	if not _is_room_unlocked(room_id):
		_refresh_room_tabs()
		return
	_refresh_room_tabs()
	if office_mgr:
		office_mgr.switch_room(room_id)

# Admin panel (from settings)
func _build_side_admin_panel() -> void:
	var modal_root: Control = $ModalLayer/ModalRoot
	admin_panel = Panel.new()
	admin_panel.name = "AdminPanel"
	admin_panel.visible = false
	admin_panel.z_index = 100
	admin_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	admin_panel.offset_top = -260
	admin_panel.offset_bottom = -12
	admin_panel.offset_left = 8
	admin_panel.offset_right = -8
	modal_root.add_child(admin_panel)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for m in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(m, 10 if "left" in m or "right" in m else 8)
	admin_panel.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	margin.add_child(vbox)
	var title := Label.new()
	title.text = "Admin: перетаскивай иконки · Scale справа"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(0.1, 0.11, 0.18))
	vbox.add_child(title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vbox.add_child(row)
	var close_b := Button.new()
	close_b.text = "Закрыть"
	close_b.custom_minimum_size = Vector2(90, 40)
	close_b.pressed.connect(_toggle_admin)
	row.add_child(close_b)
	var save_b := Button.new()
	save_b.name = "AdminSaveBtn"
	save_b.text = "💾 Сохранить"
	save_b.custom_minimum_size = Vector2(140, 48)
	save_b.add_theme_stylebox_override("normal", _make_flat(Color(0.25, 0.75, 0.4), 3, 8, Vector2(2, 2)))
	save_b.add_theme_color_override("font_color", Color(1, 1, 1))
	save_b.pressed.connect(_admin_save_clicked)
	row.add_child(save_b)
	var cancel_b := Button.new()
	cancel_b.text = "Отменить"
	cancel_b.custom_minimum_size = Vector2(110, 48)
	cancel_b.add_theme_stylebox_override("normal", _make_flat(Color(0.75, 0.35, 0.35), 3, 8, Vector2(2, 2)))
	cancel_b.add_theme_color_override("font_color", Color(1, 1, 1))
	cancel_b.pressed.connect(_admin_cancel_clicked)
	row.add_child(cancel_b)
	var scale_slider := HSlider.new()
	scale_slider.name = "AdminScale"
	scale_slider.min_value = 0.2
	scale_slider.max_value = 5.0
	scale_slider.step = 0.05
	scale_slider.value = 0.85
	scale_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scale_slider.value_changed.connect(_on_admin_scale_changed)
	row.add_child(scale_slider)
	var sel := Label.new()
	sel.name = "AdminSelected"
	sel.text = "Выбрано: —"
	sel.add_theme_color_override("font_color", Color(0.15, 0.15, 0.2))
	vbox.add_child(sel)

func _on_admin_scale_changed(v: float) -> void:
	if not office_mgr or not office_mgr.has_meta("last_drag_id"):
		return
	var id: String = str(office_mgr.get_meta("last_drag_id"))
	var conf: Dictionary = office_mgr.get_item_layout(id)
	if conf.is_empty():
		var x := 0.5
		var y := 0.5
		for d in gm.decor_def:
			if d.get("id", "") == id:
				var pos: Dictionary = d.get("position", {})
				x = float(pos.get("x", 0.5))
				y = float(pos.get("y", 0.5))
				break
		office_mgr.set_decor_layout(id, x, y, v)
		return
	office_mgr.set_item_layout(id, float(conf.get("x", 0.5)), float(conf.get("y", 0.5)), v)

func _toggle_admin() -> void:
	admin_open = not admin_open
	admin_panel.visible = admin_open
	if admin_open:
		_close_all_modals_soft(true)  # do not immediately close admin
		admin_panel.visible = true
		admin_panel.add_theme_stylebox_override("panel", _make_flat(Color(0.96, 0.94, 0.91, 0.98), 4, 12, Vector2(3, 3)))
		if office_mgr:
			office_mgr.begin_admin_session()
			office_mgr.set_admin_drag_mode(true)
			if not office_mgr.layout_item_moved.is_connected(_on_layout_item_moved):
				office_mgr.layout_item_moved.connect(_on_layout_item_moved)
	else:
		if office_mgr:
			office_mgr.set_admin_drag_mode(false)
	_update_modal_layers()

func _admin_save_clicked() -> void:
	# Confirm dialog
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	var panel := Panel.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(300, 160)
	panel.offset_left = -150
	panel.offset_right = 150
	panel.offset_top = -80
	panel.offset_bottom = 80
	layer.add_child(panel)
	panel.add_theme_stylebox_override("panel", _make_flat(Color(0.96, 0.94, 0.91), 4, 12, Vector2(3, 3)))
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(v)
	var l := Label.new()
	l.text = "Сохранить изменения в файлы игры?"
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", Color(0.1, 0.1, 0.15))
	v.add_child(l)
	var row := HBoxContainer.new()
	v.add_child(row)
	var no := Button.new()
	no.text = "Нет"
	no.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	no.pressed.connect(func(): layer.queue_free())
	row.add_child(no)
	var yes := Button.new()
	yes.text = "Да, сохранить"
	yes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	yes.pressed.connect(func():
		layer.queue_free()
		if office_mgr:
			var res: Dictionary = office_mgr.save_theme_to_disk()
			_show_toast(str(res.get("msg", "Готово")), 2.5)
	)
	row.add_child(yes)

func _admin_cancel_clicked() -> void:
	if office_mgr:
		office_mgr.cancel_admin_session()
		office_mgr.set_admin_drag_mode(false)
	admin_open = false
	admin_panel.visible = false
	_update_modal_layers()
	_show_toast("Изменения отменены", 2.0)

func _on_layout_item_moved(item_id: String, x: float, y: float) -> void:
	if office_mgr:
		office_mgr.set_meta("last_drag_id", item_id)
	var sel: Label = admin_panel.find_child("AdminSelected", true, false)
	if sel:
		sel.text = "Выбрано: %s  (x=%.2f y=%.2f)" % [item_id, x, y]
	var conf: Dictionary = office_mgr.get_item_layout(item_id) if office_mgr else {}
	var slider: HSlider = admin_panel.find_child("AdminScale", true, false)
	if slider and not conf.is_empty():
		slider.set_value_no_signal(float(conf.get("scale", 0.85)))

func _build_extra_panels() -> void:
	var modal: Control = $ModalLayer/ModalRoot
	_ideas_panel = _make_simple_panel(modal, "Идеи")
	_projects_panel = _make_simple_panel(modal, "Проекты")

func _make_simple_panel(parent: Control, title_text: String) -> Panel:
	var panel := Panel.new()
	panel.visible = false
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 16
	panel.offset_top = 60
	panel.offset_right = -16
	panel.offset_bottom = -16
	parent.add_child(panel)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for k in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(k, 12)
	panel.add_child(margin)
	var v := VBoxContainer.new()
	v.name = "VBox"
	v.add_theme_constant_override("separation", 8)
	margin.add_child(v)
	var title := Label.new()
	title.text = title_text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.1, 0.1, 0.15))
	v.add_child(title)
	var close := Button.new()
	close.text = "Закрыть"
	close.custom_minimum_size = Vector2(0, 40)
	close.pressed.connect(func():
		panel.visible = false
		_update_modal_layers()
	)
	v.add_child(close)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(scroll)
	var list := VBoxContainer.new()
	list.name = "List"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)
	return panel

func _build_investments_panel() -> void:
	_invest_panel = _make_simple_panel($ModalLayer/ModalRoot, "Инвестиции")
	if not gm.market_updated.is_connected(_on_market_ui_refresh):
		gm.market_updated.connect(_on_market_ui_refresh)

func _on_market_ui_refresh() -> void:
	if _invest_panel and _invest_panel.visible:
		_fill_investments()

func _toggle_investments() -> void:
	_close_all_modals_soft()
	_invest_panel.visible = not _invest_panel.visible
	if _invest_panel.visible:
		_invest_panel.add_theme_stylebox_override("panel", _make_flat(Color(0.96, 0.94, 0.91), 4, 12, Vector2(4, 4)))
		_fill_investments()
	_update_modal_layers()

func _fill_investments() -> void:
	var list: VBoxContainer = _invest_panel.find_child("List", true, false)
	for c in list.get_children():
		c.queue_free()
	var bal := Label.new()
	bal.text = "Доступно: %s %s" % [NumberFormatter.format(gm.resource_amount), gm.resource_name]
	bal.add_theme_color_override("font_color", Color(0.1, 0.1, 0.15))
	list.add_child(bal)
	for s in gm.market_stocks:
		var ticker: String = s.get("ticker", "")
		var price := gm.get_market_price(ticker)
		var pct := gm.get_market_change_pct(ticker)
		var owned := gm.get_portfolio_shares(ticker)
		var row := PanelContainer.new()
		var st := StyleBoxFlat.new()
		st.bg_color = Color(1, 1, 1)
		st.border_color = Color(0, 0, 0)
		st.set_border_width_all(2)
		st.set_corner_radius_all(6)
		row.add_theme_stylebox_override("panel", st)
		var m := MarginContainer.new()
		for k in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
			m.add_theme_constant_override(k, 8)
		row.add_child(m)
		var v := VBoxContainer.new()
		m.add_child(v)
		var head := Label.new()
		var arrow := "▲" if pct > 0.001 else ("▼" if pct < -0.001 else "—")
		var col := Color(0.0, 0.7, 0.35) if pct > 0 else (Color(0.9, 0.2, 0.35) if pct < 0 else Color(0.5, 0.5, 0.5))
		head.text = "%s  %s" % [ticker, s.get("name", "")]
		head.add_theme_color_override("font_color", Color(0.1, 0.1, 0.15))
		v.add_child(head)
		var pr := Label.new()
		pr.text = "%s  %s %+.1f%%" % [NumberFormatter.format(price), arrow, pct * 100.0]
		pr.add_theme_color_override("font_color", col)
		v.add_child(pr)
		# sparkline as text bars
		var hist: Array = gm.market_history.get(ticker, [])
		if hist.size() >= 2:
			var mn := float(hist[0])
			var mx := float(hist[0])
			for h in hist:
				mn = min(mn, float(h))
				mx = max(mx, float(h))
			var spark := ""
			var bars := "▁▂▃▄▅▆▇█"
			for h in hist:
				var n := 0 if mx <= mn else int(clampf((float(h) - mn) / (mx - mn), 0.0, 1.0) * 7.0)
				spark += bars[n]
			var sp := Label.new()
			sp.text = spark
			sp.add_theme_color_override("font_color", col)
			v.add_child(sp)
		var own := Label.new()
		own.text = "В портфеле: %d шт" % owned
		own.add_theme_font_size_override("font_size", 12)
		own.add_theme_color_override("font_color", Color(0.35, 0.35, 0.4))
		v.add_child(own)
		var btns := HBoxContainer.new()
		btns.add_theme_constant_override("separation", 6)
		v.add_child(btns)
		for pair in [[1, "Купить 1"], [10, "Купить 10"]]:
			var b := Button.new()
			b.text = pair[1]
			b.custom_minimum_size = Vector2(0, 34)
			var cnt: int = pair[0]
			b.pressed.connect(func():
				gm.buy_market_shares(ticker, cnt)
				_fill_investments()
			)
			btns.add_child(b)
		var s1 := Button.new()
		s1.text = "Продать 1"
		s1.custom_minimum_size = Vector2(0, 34)
		s1.pressed.connect(func():
			gm.sell_market_shares(ticker, 1)
			_fill_investments()
		)
		btns.add_child(s1)
		var sa := Button.new()
		sa.text = "Продать всё"
		sa.custom_minimum_size = Vector2(0, 34)
		sa.pressed.connect(func():
			gm.sell_market_shares(ticker, -1)
			_fill_investments()
		)
		btns.add_child(sa)
		list.add_child(row)

func _on_market_spike(ticker: String, pct: float) -> void:
	var msg := "📈 %s выросла на %.0f%%!" % [ticker, pct * 100.0] if pct > 0 else "📉 %s упала на %.0f%%!" % [ticker, abs(pct) * 100.0]
	_show_toast(msg)

func _show_toast(text: String, sec: float = 5.0) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 40
	add_child(layer)
	var panel := Panel.new()
	panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	panel.offset_left = -180
	panel.offset_right = 180
	panel.offset_top = 24
	panel.offset_bottom = 80
	layer.add_child(panel)
	panel.add_theme_stylebox_override("panel", _make_flat(Color(0.12, 0.12, 0.18, 0.92), 3, 10, Vector2(2, 2)))
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.add_theme_color_override("font_color", Color(1, 1, 1))
	panel.add_child(l)
	get_tree().create_timer(sec).timeout.connect(func():
		if is_instance_valid(layer):
			layer.queue_free()
	)

func _on_ach_banner(ach_id: String, ach_name: String) -> void:
	_show_toast("🏆 Достижение: %s" % ach_name, 3.0)

func _build_skills_panel() -> void:
	_skills_panel = _make_simple_panel($ModalLayer/ModalRoot, "Навыки основателя")

func _toggle_skills() -> void:
	_close_all_modals_soft()
	_skills_panel.visible = not _skills_panel.visible
	if _skills_panel.visible:
		_skills_panel.add_theme_stylebox_override("panel", _make_flat(Color(0.96, 0.94, 0.91), 4, 12, Vector2(4, 4)))
		_fill_skills()
	_update_modal_layers()

func _fill_skills() -> void:
	var list: VBoxContainer = _skills_panel.find_child("List", true, false)
	for c in list.get_children():
		c.queue_free()
	var xp_row := HBoxContainer.new()
	xp_row.add_theme_constant_override("separation", 8)
	var xp_icon := _get_xp_icon()
	if xp_icon:
		var ic := TextureRect.new()
		ic.texture = xp_icon
		ic.custom_minimum_size = Vector2(28, 28)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		xp_row.add_child(ic)
	var xp := Label.new()
	xp.text = "XP Основателя: %d  ·  Престижей: %d" % [gm.founder_xp, gm.prestige_count]
	xp.add_theme_color_override("font_color", Color(0.2, 0.25, 0.7))
	xp.add_theme_font_size_override("font_size", 18)
	xp_row.add_child(xp)
	list.add_child(xp_row)
	var branches := {"coder": "🖥️ Кодер", "manager": "👥 Менеджер", "investor": "📈 Инвестор", "founder": "👑 Основатель"}
	for branch in branches.keys():
		var h := Label.new()
		h.text = branches[branch]
		h.add_theme_color_override("font_color", Color(0.1, 0.1, 0.15))
		h.add_theme_font_size_override("font_size", 18)
		list.add_child(h)
		for s in gm.skills_def:
			if s.get("branch", "") != branch:
				continue
			var id: String = s.get("id", "")
			var owned: bool = gm.unlocked_skills.get(id, false)
			var can: bool = gm.can_buy_skill(id)
			var row := HBoxContainer.new()
			var lab := Label.new()
			var mark := "●" if owned else ("○" if can else "🔒")
			lab.text = "%s  %s — %s" % [mark, s.get("name", ""), s.get("desc", "")]
			lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lab.add_theme_color_override("font_color", Color(0.2, 0.3, 0.95) if owned else Color(0.25, 0.25, 0.3))
			row.add_child(lab)
			if not owned:
				var b := Button.new()
				b.text = "%d XP" % int(s.get("cost", 0))
				b.disabled = not can
				b.custom_minimum_size = Vector2(80, 34)
				b.pressed.connect(func():
					if gm.buy_skill(id):
						_fill_skills()
				)
				row.add_child(b)
			list.add_child(row)

func _build_settings_panel() -> void:
	_settings_panel = _make_simple_panel($ModalLayer/ModalRoot, "⚙️ Настройки")

func _toggle_settings() -> void:
	_close_all_modals_soft()
	_settings_panel.visible = not _settings_panel.visible
	if _settings_panel.visible:
		_settings_panel.add_theme_stylebox_override("panel", _make_flat(Color(0.96, 0.94, 0.91), 4, 12, Vector2(4, 4)))
		_fill_settings()
	_update_modal_layers()

func _fill_settings() -> void:
	var list: VBoxContainer = _settings_panel.find_child("List", true, false)
	for c in list.get_children():
		c.queue_free()
	# Background
	var h1 := Label.new()
	h1.text = "🎨 Фон офиса"
	h1.add_theme_color_override("font_color", Color(0.1, 0.1, 0.15))
	list.add_child(h1)
	var bg_row := HBoxContainer.new()
	bg_row.add_theme_constant_override("separation", 6)
	list.add_child(bg_row)
	var cur: String = str(gm.settings.get("manual_bg", ""))
	for pair in [["garage", "🏠 Гараж"], ["coworking", "🏢 Коворкинг"], ["office", "🏙️ Офис"], ["skyscraper", "🌆 Небоскрёб"]]:
		var b := Button.new()
		b.text = pair[1]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 40)
		if cur == pair[0]:
			b.add_theme_stylebox_override("normal", _make_flat(Color(0.9, 0.85, 0.4), 3, 8, Vector2(2, 2)))
		var id: String = pair[0]
		b.pressed.connect(func():
			if office_mgr:
				office_mgr.set_manual_background(id)
			_fill_settings()
		)
		bg_row.add_child(b)
	var auto_b := Button.new()
	auto_b.text = "🔄 Авто" + (" ✓" if cur == "" else "")
	auto_b.custom_minimum_size = Vector2(0, 40)
	auto_b.pressed.connect(func():
		if office_mgr:
			office_mgr.clear_manual_background()
		_fill_settings()
	)
	list.add_child(auto_b)
	# Legal
	var h2 := Label.new()
	h2.text = "📜 Документы"
	h2.add_theme_color_override("font_color", Color(0.1, 0.1, 0.15))
	list.add_child(h2)
	var terms := Button.new()
	terms.text = "Условия пользования"
	terms.custom_minimum_size = Vector2(0, 40)
	terms.pressed.connect(_show_terms)
	list.add_child(terms)
	# Admin
	var admin_b := Button.new()
	admin_b.text = "🛠️ Редактор офиса (Admin)"
	admin_b.custom_minimum_size = Vector2(0, 40)
	admin_b.pressed.connect(func():
		_settings_panel.visible = false
		_toggle_admin()
	)
	list.add_child(admin_b)
	# Dev cheat — testing only
	var cheat := Button.new()
	cheat.text = "🧪 Выдать 1 млрд кода (тест)"
	cheat.custom_minimum_size = Vector2(0, 44)
	cheat.add_theme_stylebox_override("normal", _make_flat(Color(0.55, 0.35, 0.75), 3, 8, Vector2(2, 2)))
	cheat.add_theme_color_override("font_color", Color(1, 1, 1))
	cheat.pressed.connect(func():
		if gm:
			gm._add_resource(1_000_000_000.0)
			_show_toast("+1 000 000 000 кода", 2.0)
			_fill_settings()
	)
	list.add_child(cheat)
	# Prestige
	var h3 := Label.new()
	h3.text = "🔄 Новая компания (престиж)"
	h3.add_theme_color_override("font_color", Color(0.1, 0.1, 0.15))
	list.add_child(h3)
	var xp_preview := gm.calc_prestige_xp()
	var info := Label.new()
	info.text = "Заработок забега: %s\nПолучите: ⚡ %d XP" % [NumberFormatter.format(gm.total_earned), xp_preview]
	info.add_theme_color_override("font_color", Color(0.25, 0.25, 0.35))
	list.add_child(info)
	var prest := Button.new()
	prest.text = "Начать заново" if gm.can_prestige() else "Нужно ≥ 1M кода"
	prest.disabled = not gm.can_prestige()
	prest.custom_minimum_size = Vector2(0, 48)
	prest.add_theme_stylebox_override("normal", _make_flat(Color(0.85, 0.3, 0.35), 3, 8, Vector2(2, 2)))
	prest.add_theme_color_override("font_color", Color(1, 1, 1))
	prest.pressed.connect(_confirm_prestige)
	list.add_child(prest)
	# Debug reset
	var reset := Button.new()
	reset.text = "Полный сброс (включая XP)"
	reset.custom_minimum_size = Vector2(0, 40)
	reset.pressed.connect(func():
		gm.reset_progress()
		if office_mgr:
			office_mgr._refresh_all()
		_fill_settings()
	)
	
	list.add_child(reset)
	# About / version (bottom)
	var about := Label.new()
	about.text = "ℹ️ О игре"
	about.add_theme_color_override("font_color", Color(0.1, 0.1, 0.15))
	list.add_child(about)
	var ver := str(ProjectSettings.get_setting("application/config/version", "1.0.0"))
	var ver_l := Label.new()
	ver_l.text = "Версия: %s" % ver
	ver_l.add_theme_color_override("font_color", Color(0.45, 0.45, 0.5))
	ver_l.add_theme_font_size_override("font_size", 13)
	list.add_child(ver_l)

func _show_terms() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 45
	add_child(layer)
	var panel := Panel.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 24
	panel.offset_top = 80
	panel.offset_right = -24
	panel.offset_bottom = -80
	layer.add_child(panel)
	panel.add_theme_stylebox_override("panel", _make_flat(Color(0.96, 0.94, 0.91), 4, 12, Vector2(4, 4)))
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(v)
	var t := Label.new()
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.text = "Условия пользования\n\nИгра является симулятором и не представляет реальной экономической деятельности. Все компании, упомянутые в игре, являются вымышленными и любое совпадение с реальными организациями случайно. Игра бесплатна, внутриигровые покупки отсутствуют. Приятной игры!"
	t.add_theme_color_override("font_color", Color(0.1, 0.1, 0.15))
	t.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(t)
	var c := Button.new()
	c.text = "Закрыть"
	c.custom_minimum_size = Vector2(0, 44)
	c.pressed.connect(func(): layer.queue_free())
	v.add_child(c)

func _confirm_prestige() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 46
	add_child(layer)
	var panel := Panel.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(320, 280)
	panel.offset_left = -160
	panel.offset_right = 160
	panel.offset_top = -140
	panel.offset_bottom = 140
	layer.add_child(panel)
	panel.add_theme_stylebox_override("panel", _make_flat(Color(0.96, 0.94, 0.91), 4, 12, Vector2(4, 4)))
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(v)
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.text = "Вы уверены?\n\nСбросятся: код, апгрейды, декор, портфель.\nСохранятся: ⚡ XP, навыки, грамоты.\n\nПолучите: ⚡ %d XP" % gm.calc_prestige_xp()
	l.add_theme_color_override("font_color", Color(0.1, 0.1, 0.15))
	l.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(l)
	var row := HBoxContainer.new()
	v.add_child(row)
	var cancel := Button.new()
	cancel.text = "Отмена"
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(func(): layer.queue_free())
	row.add_child(cancel)
	var ok := Button.new()
	ok.text = "Начать заново"
	ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ok.add_theme_stylebox_override("normal", _make_flat(Color(0.85, 0.3, 0.35), 3, 8, Vector2(2, 2)))
	ok.add_theme_color_override("font_color", Color(1, 1, 1))
	ok.pressed.connect(func():
		var xp := gm.do_prestige()
		if office_mgr:
			office_mgr._refresh_all()
			office_mgr._sync_achievements()
		layer.queue_free()
		_settings_panel.visible = false
		_update_modal_layers()
		_show_toast("Новая компания! +⚡ %d XP" % xp, 4.0)
	)
	row.add_child(ok)

func _toggle_ideas() -> void:
	_close_all_modals_soft()
	_ideas_panel.visible = not _ideas_panel.visible
	if _ideas_panel.visible:
		_ideas_panel.add_theme_stylebox_override("panel", _make_flat(Color(0.96, 0.94, 0.91), 4, 12, Vector2(4, 4)))
		_fill_ideas()
	_update_modal_layers()

func _fill_ideas() -> void:
	var list: VBoxContainer = _ideas_panel.find_child("List", true, false)
	for c in list.get_children():
		c.queue_free()
	for idea in gm.ideas_def:
		var row := PanelContainer.new()
		var risk: String = str(idea.get("risk", "none"))
		var bg := Color(0.85, 1.0, 0.85) if risk == "none" else (Color(1.0, 1.0, 0.75) if risk == "medium" else Color(1.0, 0.85, 0.85))
		var st := StyleBoxFlat.new()
		st.bg_color = bg
		st.border_color = Color(0, 0, 0)
		st.set_border_width_all(2)
		st.set_corner_radius_all(6)
		row.add_theme_stylebox_override("panel", st)
		var m := MarginContainer.new()
		for k in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
			m.add_theme_constant_override(k, 8)
		row.add_child(m)
		var h := HBoxContainer.new()
		m.add_child(h)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var n := Label.new()
		n.text = str(idea.get("name", ""))
		n.add_theme_color_override("font_color", Color(0.1, 0.1, 0.15))
		var d := Label.new()
		d.text = str(idea.get("description", ""))
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.add_theme_font_size_override("font_size", 12)
		d.add_theme_color_override("font_color", Color(0.3, 0.3, 0.35))
		info.add_child(n)
		info.add_child(d)
		h.add_child(info)
		var buy := Button.new()
		buy.text = NumberFormatter.format(float(idea.get("cost", 0)))
		buy.custom_minimum_size = Vector2(100, 40)
		var iid: String = idea.get("id", "")
		buy.pressed.connect(func():
			var res: Dictionary = gm.purchase_idea(iid)
			buy.text = "OK!" if res.get("ok", false) else "Нет $"
		)
		h.add_child(buy)
		list.add_child(row)

func _toggle_projects() -> void:
	_close_all_modals_soft()
	_projects_panel.visible = not _projects_panel.visible
	if _projects_panel.visible:
		_projects_panel.add_theme_stylebox_override("panel", _make_flat(Color(0.96, 0.94, 0.91), 4, 12, Vector2(4, 4)))
		_fill_projects()
	_update_modal_layers()

func _fill_projects() -> void:
	var list: VBoxContainer = _projects_panel.find_child("List", true, false)
	for c in list.get_children():
		c.queue_free()
	var h1 := Label.new()
	h1.text = "Доступные"
	h1.add_theme_color_override("font_color", Color(0.1, 0.1, 0.15))
	list.add_child(h1)
	for pid in gm.available_project_ids:
		var data := {}
		for p in gm.projects_def:
			if p.get("id", "") == pid:
				data = p
				break
		list.add_child(_project_row(data, false))
	var h2 := Label.new()
	h2.text = "Активные"
	h2.add_theme_color_override("font_color", Color(0.1, 0.1, 0.15))
	list.add_child(h2)
	for ap in gm.active_projects:
		var data2 := {}
		for p in gm.projects_def:
			if p.get("id", "") == ap.get("id", ""):
				data2 = p
				break
		list.add_child(_project_row(data2, true, ap))

func _project_row(data: Dictionary, active: bool, ap: Dictionary = {}) -> PanelContainer:
	var row := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(1, 1, 1)
	st.border_color = Color(0, 0, 0)
	st.set_border_width_all(2)
	st.set_corner_radius_all(6)
	row.add_theme_stylebox_override("panel", st)
	var m := MarginContainer.new()
	for k in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		m.add_theme_constant_override(k, 8)
	row.add_child(m)
	var v := VBoxContainer.new()
	m.add_child(v)
	var n := Label.new()
	n.text = "%s — %s" % [data.get("client", ""), data.get("name", "")]
	n.add_theme_color_override("font_color", Color(0.1, 0.1, 0.15))
	v.add_child(n)
	var desc := Label.new()
	desc.text = str(data.get("description", ""))
	desc.add_theme_font_size_override("font_size", 12)
	desc.add_theme_color_override("font_color", Color(0.35, 0.35, 0.4))
	v.add_child(desc)
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 36)
	if active:
		var prog := float(ap.get("progress", 0))
		var req := float(ap.get("required", 1))
		btn.text = "Прогресс %s / %s" % [NumberFormatter.format(prog), NumberFormatter.format(req)]
		if ap.get("ready", false):
			btn.text = "Продать (+%s)" % NumberFormatter.format(float(data.get("reward", 0)))
			btn.pressed.connect(func():
				gm.claim_project(str(data.get("id", "")))
				_fill_projects()
			)
	else:
		btn.text = "Взять (нужно %s кода)" % NumberFormatter.format(float(data.get("required_code", 0)))
		btn.pressed.connect(func():
			gm.take_project(str(data.get("id", "")))
			_fill_projects()
		)
	v.add_child(btn)
	return row

func _close_all_modals_soft(keep_admin: bool = false) -> void:
	shop_panel.visible = false
	decor_panel.visible = false
	if admin_open and not keep_admin:
		admin_open = false
		if admin_panel:
			admin_panel.visible = false
		if office_mgr:
			office_mgr.set_admin_drag_mode(false)
	for p in [_ideas_panel, _projects_panel, _invest_panel, _skills_panel, _settings_panel]:
		if p:
			p.visible = false

func _update_modal_layers() -> void:
	var modal_open := shop_panel.visible or decor_panel.visible or offline_popup.visible
	for p in [_ideas_panel, _projects_panel, _invest_panel, _skills_panel, _settings_panel]:
		if p and p.visible:
			modal_open = true
	if office:
		if admin_open:
			office.modulate = Color(1, 1, 1, 1)
		else:
			office.modulate = Color(0.55, 0.55, 0.6, 1.0) if modal_open else Color(1, 1, 1, 1)

func _on_minigame_available(kind: String) -> void:
	if not gm.settings.get("minigame_notify", true):
		return
	_show_minigame_offer(kind)

func _show_minigame_offer(kind: String) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	var panel := Panel.new()
	panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	panel.offset_left = -160
	panel.offset_right = 160
	panel.offset_top = 40
	panel.offset_bottom = 160
	layer.add_child(panel)
	panel.add_theme_stylebox_override("panel", _make_flat(Color(0.96, 0.94, 0.91), 4, 10, Vector2(4, 4)))
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(v)
	var l := Label.new()
	l.text = "🐛 Баг в продакшене!"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", Color(0.1, 0.1, 0.15))
	v.add_child(l)
	var play := Button.new()
	play.text = "Играть"
	play.pressed.connect(func():
		layer.queue_free()
		_start_bug_minigame()
	)
	v.add_child(play)
	var skip := Button.new()
	skip.text = "Не сейчас"
	skip.pressed.connect(func(): layer.queue_free())
	v.add_child(skip)
	get_tree().create_timer(30.0).timeout.connect(func():
		if is_instance_valid(layer):
			layer.queue_free()
	)

func _start_bug_minigame() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 35
	add_child(layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var hits := {"n": 0}
	var time_left := {"t": 15.0}
	var timer_l := Label.new()
	timer_l.add_theme_font_size_override("font_size", 22)
	timer_l.add_theme_color_override("font_color", Color(1, 1, 1))
	timer_l.position = Vector2(20, 40)
	layer.add_child(timer_l)
	var hit_l := Label.new()
	hit_l.text = "0/3"
	hit_l.add_theme_font_size_override("font_size", 22)
	hit_l.add_theme_color_override("font_color", Color(1, 0.9, 0.3))
	hit_l.position = Vector2(20, 70)
	layer.add_child(hit_l)
	var bug := Button.new()
	bug.text = "BUG"
	bug.custom_minimum_size = Vector2(80, 48)
	bug.add_theme_stylebox_override("normal", _make_flat(Color(1.0, 0.25, 0.25), 3, 8, Vector2(2, 2)))
	bug.add_theme_color_override("font_color", Color(1, 1, 1))
	layer.add_child(bug)
	var vp := get_viewport().get_visible_rect().size
	bug.position = Vector2(vp.x * 0.5, vp.y * 0.4)
	var move_bug := func():
		if not is_instance_valid(bug):
			return
		var tw := layer.create_tween()
		var target := Vector2(randf_range(40, vp.x - 120), randf_range(120, vp.y - 200))
		tw.tween_property(bug, "position", target, randf_range(0.4, 1.0))
	bug.pressed.connect(func():
		hits["n"] += 1
		hit_l.text = "%d/3" % hits["n"]
		if hits["n"] >= 3:
			var reward := gm.grant_minigame_reward()
			_spawn_floating_text("+" + NumberFormatter.format(reward), bug.global_position)
			layer.queue_free()
		else:
			move_bug.call()
	)
	var tick := Timer.new()
	tick.wait_time = 0.1
	tick.timeout.connect(func():
		time_left["t"] -= 0.1
		timer_l.text = "%.0f сек" % time_left["t"]
		if time_left["t"] <= 0.0:
			layer.queue_free()
	)
	layer.add_child(tick)
	tick.start()
	var roam := Timer.new()
	roam.wait_time = 0.8
	roam.timeout.connect(move_bug)
	layer.add_child(roam)
	roam.start()
	move_bug.call()

func _on_claude_bonus(amount: float) -> void:
	_spawn_floating_text("Клод +" + NumberFormatter.format(amount), Vector2(get_viewport().get_visible_rect().size.x * 0.5, 200))
