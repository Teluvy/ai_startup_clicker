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
	# Don't click-through when shop/decor/offline open
	if shop_panel.visible or decor_panel.visible or offline_popup.visible or admin_open:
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
	# Two rows so buttons fit on phone screens
	var row1: HBoxContainer = $UILayer/UIRoot/BottomBar/Row1
	var row2: HBoxContainer = $UILayer/UIRoot/BottomBar/Row2

	# Row1 already has Shop + Decor from scene — add Ideas + Projects
	var ideas_btn := Button.new()
	ideas_btn.text = "Биржа"
	ideas_btn.custom_minimum_size = Vector2(100, 48)
	ideas_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row1.add_child(ideas_btn)
	ideas_btn.add_theme_stylebox_override("normal", _make_flat(Color(0.2, 0.7, 0.5), 3, 8, Vector2(3, 3)))
	ideas_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	ideas_btn.pressed.connect(_toggle_ideas)

	var proj_btn := Button.new()
	proj_btn.text = "Проекты"
	proj_btn.custom_minimum_size = Vector2(100, 48)
	proj_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row1.add_child(proj_btn)
	proj_btn.add_theme_stylebox_override("normal", _make_flat(Color(0.3, 0.45, 0.9), 3, 8, Vector2(3, 3)))
	proj_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	proj_btn.pressed.connect(_toggle_projects)

	# Also expand shop/decor
	shop_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_button.custom_minimum_size = Vector2(100, 48)
	decor_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	decor_button.custom_minimum_size = Vector2(100, 48)

	# Row2: Акции + Admin
	var stocks_btn := Button.new()
	stocks_btn.text = "Акции"
	stocks_btn.custom_minimum_size = Vector2(100, 48)
	stocks_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row2.add_child(stocks_btn)
	stocks_btn.add_theme_stylebox_override("normal", _make_flat(Color(0.9, 0.7, 0.15), 3, 8, Vector2(3, 3)))
	stocks_btn.add_theme_color_override("font_color", Color(0.1, 0.1, 0.15))
	stocks_btn.pressed.connect(_toggle_stocks)

	admin_btn = Button.new()
	admin_btn.text = "Admin"
	admin_btn.custom_minimum_size = Vector2(100, 48)
	admin_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row2.add_child(admin_btn)
	admin_btn.add_theme_stylebox_override("normal", _make_flat(Color(0.35, 0.35, 0.45), 3, 8, Vector2(3, 3)))
	admin_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	admin_btn.pressed.connect(_toggle_admin)

	_build_room_tabs()
	_build_side_admin_panel()
	_build_extra_panels()
	gm.minigame_available.connect(_on_minigame_available)
	gm.claude_bonus.connect(_on_claude_bonus)
	gm.upgrades_changed.connect(_refresh_room_tabs)
	_refresh_room_tabs()

func _build_room_tabs() -> void:
	var ui_root: Control = $UILayer/UIRoot
	var tabs := HBoxContainer.new()
	tabs.name = "RoomTabs"
	tabs.set_anchors_preset(Control.PRESET_TOP_WIDE)
	tabs.offset_top = 78
	tabs.offset_bottom = 118
	tabs.offset_left = 12
	tabs.offset_right = -12
	tabs.add_theme_constant_override("separation", 8)
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	ui_root.add_child(tabs)
	var rooms := [
		{"id": "dev", "name": "Разработка"},
		{"id": "infra", "name": "Инфра"},
		{"id": "management", "name": "Менеджмент"}
	]
	for r in rooms:
		var b := Button.new()
		b.text = r["name"]
		b.custom_minimum_size = Vector2(120, 36)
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
			b.disabled = false
			b.modulate = Color(1, 1, 1, 1)
		else:
			b.text = rname + " 🔒"
			b.disabled = false  # allow tap to show locked feedback
			b.modulate = Color(0.85, 0.85, 0.85, 1)

func _on_room_tab(room_id: String) -> void:
	if not _is_room_unlocked(room_id):
		_refresh_room_tabs()
		return
	_refresh_room_tabs()
	if office_mgr:
		office_mgr.switch_room(room_id)

func _build_side_admin_panel() -> void:
	# Compact bottom strip — office stays fully visible for dragging
	var modal_root: Control = $ModalLayer/ModalRoot
	admin_panel = Panel.new()
	admin_panel.visible = false
	admin_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	admin_panel.offset_top = -210
	admin_panel.offset_bottom = -8
	admin_panel.offset_left = 8
	admin_panel.offset_right = -8
	modal_root.add_child(admin_panel)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	admin_panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "Admin: перетаскивай иконки по экрану · Scale выбранного справа"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(0.1, 0.11, 0.18))
	vbox.add_child(title)

	var hint := Label.new()
	hint.name = "AdminHint"
	hint.text = "Зажми иконку и тащи. Отпусти — координаты сохранятся в layout."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color(0.3, 0.3, 0.35))
	vbox.add_child(hint)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vbox.add_child(row)

	var close_b := Button.new()
	close_b.text = "Закрыть"
	close_b.custom_minimum_size = Vector2(90, 40)
	close_b.pressed.connect(_toggle_admin)
	row.add_child(close_b)

	var save_b := Button.new()
	save_b.text = "Сохранить"
	save_b.custom_minimum_size = Vector2(110, 40)
	save_b.pressed.connect(func():
		if office_mgr:
			office_mgr.save_layout_override()
			save_b.text = "OK ✓"
			get_tree().create_timer(0.8).timeout.connect(func(): save_b.text = "Сохранить")
	)
	row.add_child(save_b)

	var copy_b := Button.new()
	copy_b.text = "JSON"
	copy_b.custom_minimum_size = Vector2(70, 40)
	copy_b.pressed.connect(func():
		if office_mgr:
			DisplayServer.clipboard_set(office_mgr.get_layout_json_text())
			copy_b.text = "✓"
			get_tree().create_timer(0.8).timeout.connect(func(): copy_b.text = "JSON")
	)
	row.add_child(copy_b)

	var scale_l := Label.new()
	scale_l.text = "Scale:"
	scale_l.add_theme_color_override("font_color", Color(0.1, 0.1, 0.15))
	row.add_child(scale_l)

	var scale_slider := HSlider.new()
	scale_slider.name = "AdminScale"
	scale_slider.min_value = 0.2
	scale_slider.max_value = 2.5
	scale_slider.step = 0.05
	scale_slider.value = 0.85
	scale_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scale_slider.custom_minimum_size = Vector2(120, 28)
	row.add_child(scale_slider)
	scale_slider.value_changed.connect(_on_admin_scale_changed)

	# selected id label
	var sel := Label.new()
	sel.name = "AdminSelected"
	sel.text = "Выбрано: —"
	sel.add_theme_color_override("font_color", Color(0.15, 0.15, 0.2))
	vbox.add_child(sel)

func _on_admin_scale_changed(v: float) -> void:
	if not office_mgr or not office_mgr.has_meta("last_drag_id"):
		return
	var id: String = str(office_mgr.get_meta("last_drag_id"))
	if id == "":
		return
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
		shop_panel.visible = false
		decor_panel.visible = false
		if _ideas_panel:
			_ideas_panel.visible = false
		if _projects_panel:
			_projects_panel.visible = false
		if _stocks_panel:
			_stocks_panel.visible = false
		admin_panel.add_theme_stylebox_override("panel", _make_flat(Color(0.96, 0.94, 0.91, 0.95), 4, 12, Vector2(3, 3)))
		if office_mgr:
			office_mgr.set_admin_drag_mode(true)
			if not office_mgr.layout_item_moved.is_connected(_on_layout_item_moved):
				office_mgr.layout_item_moved.connect(_on_layout_item_moved)
	else:
		if office_mgr:
			office_mgr.set_admin_drag_mode(false)
	_update_modal_layers()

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

# ---------- Stage 4 panels ----------
var _ideas_panel: Panel
var _projects_panel: Panel
var _stocks_panel: Panel
var _minigame_layer: CanvasLayer

func _build_extra_panels() -> void:
	var modal: Control = $ModalLayer/ModalRoot
	_ideas_panel = _make_simple_panel(modal, "Биржа идей")
	_projects_panel = _make_simple_panel(modal, "Проекты")
	_stocks_panel = _make_simple_panel(modal, "Акции компании")

func _make_simple_panel(parent: Control, title_text: String) -> Panel:
	var panel := Panel.new()
	panel.visible = false
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 20
	panel.offset_top = 70
	panel.offset_right = -20
	panel.offset_bottom = -20
	parent.add_child(panel)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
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

func _toggle_ideas() -> void:
	_close_game_modals_except(_ideas_panel)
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
		m.add_theme_constant_override("margin_left", 8)
		m.add_theme_constant_override("margin_right", 8)
		m.add_theme_constant_override("margin_top", 6)
		m.add_theme_constant_override("margin_bottom", 6)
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
			if res.get("ok", false):
				buy.text = "OK!"
			else:
				buy.text = "Нет $"
		)
		h.add_child(buy)
		list.add_child(row)

func _toggle_projects() -> void:
	_close_game_modals_except(_projects_panel)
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
	m.add_theme_constant_override("margin_left", 8)
	m.add_theme_constant_override("margin_right", 8)
	m.add_theme_constant_override("margin_top", 6)
	m.add_theme_constant_override("margin_bottom", 6)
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

func _toggle_stocks() -> void:
	_close_game_modals_except(_stocks_panel)
	_stocks_panel.visible = not _stocks_panel.visible
	if _stocks_panel.visible:
		_stocks_panel.add_theme_stylebox_override("panel", _make_flat(Color(0.96, 0.94, 0.91), 4, 12, Vector2(4, 4)))
		_fill_stocks()
	_update_modal_layers()

func _fill_stocks() -> void:
	var list: VBoxContainer = _stocks_panel.find_child("List", true, false)
	for c in list.get_children():
		c.queue_free()
	var info := Label.new()
	info.text = "Акции: %d\nПродано долей: %d/100\nЦена следующей: %s кода\nШтраф к автодоходу: -%d%%" % [
		gm.stocks, gm.shares_sold, NumberFormatter.format(gm.get_share_price()), gm.shares_sold
	]
	info.add_theme_color_override("font_color", Color(0.1, 0.1, 0.15))
	list.add_child(info)
	var sell := Button.new()
	sell.text = "Продать 1% компании"
	sell.custom_minimum_size = Vector2(0, 48)
	sell.pressed.connect(func():
		if gm.sell_shares(1):
			_fill_stocks()
	)
	list.add_child(sell)

func _close_game_modals_except(keep: Panel) -> void:
	shop_panel.visible = false
	decor_panel.visible = false
	if admin_open:
		_toggle_admin()
	for p in [_ideas_panel, _projects_panel, _stocks_panel]:
		if p and p != keep:
			p.visible = false

func _update_modal_layers() -> void:
	var modal_open := shop_panel.visible or decor_panel.visible or offline_popup.visible
	modal_open = modal_open or (_ideas_panel and _ideas_panel.visible) or (_projects_panel and _projects_panel.visible) or (_stocks_panel and _stocks_panel.visible)
	if office:
		if admin_open:
			office.modulate = Color(1, 1, 1, 1)
		else:
			office.modulate = Color(0.55, 0.55, 0.6, 1.0) if modal_open else Color(1, 1, 1, 1)

func _on_minigame_available(kind: String) -> void:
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
	l.text = "🐛 Баг в продакшене!" if kind == "bug_catch" else "Мини-игра"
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
	# tick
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
	# roam
	var roam := Timer.new()
	roam.wait_time = 0.8
	roam.timeout.connect(move_bug)
	layer.add_child(roam)
	roam.start()
	move_bug.call()

func _on_claude_bonus(amount: float) -> void:
	_spawn_floating_text("Клод +" + NumberFormatter.format(amount), Vector2(get_viewport().get_visible_rect().size.x * 0.5, 200))
