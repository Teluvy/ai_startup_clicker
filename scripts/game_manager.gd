extends Node
class_name GameManager

## Universal data-driven idle clicker core.
## Theme is loaded from JSON. Logic never hardcodes theme names.

signal resource_changed(new_amount: float)
signal upgrades_changed
signal click_performed(amount: float)
signal offline_earnings_ready(amount: float)

# --- Theme ---
var theme_path: String = "res://themes/ai_startup/theme_config.json"
var theme_data: Dictionary = {}

# --- Runtime state ---
var resource_amount: float = 0.0
var upgrade_levels: Dictionary = {}  # id -> level
var click_power: float = 1.0
var auto_income_per_sec: float = 0.0

# Cached from theme
var resource_name: String = "Resource"
var click_base_value: float = 1.0
var upgrades_def: Array = []

func _ready() -> void:
	_load_theme()
	_init_upgrade_levels()
	_recalculate_stats()
	_load_save_and_offline()

func _process(delta: float) -> void:
	if auto_income_per_sec > 0.0:
		_add_resource(auto_income_per_sec * delta)

# ---------- Theme loading ----------

func _load_theme() -> void:
	if not FileAccess.file_exists(theme_path):
		push_error("Theme file not found: " + theme_path)
		return
	var file := FileAccess.open(theme_path, FileAccess.READ)
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		push_error("Failed to parse theme JSON")
		return
	theme_data = json.data
	resource_name = theme_data.get("resource_name", "Resource")
	var cb: Dictionary = theme_data.get("click_button", {})
	click_base_value = float(cb.get("base_value", 1.0))
	upgrades_def = theme_data.get("upgrades", [])

func get_ui_text(key: String, default: String = "") -> String:
	var texts: Dictionary = theme_data.get("ui_texts", {})
	return texts.get(key, default)

func get_theme_name() -> String:
	return theme_data.get("theme_name", "Unknown Theme")

# ---------- Upgrades & stats ----------

func _init_upgrade_levels() -> void:
	for u in upgrades_def:
		var id: String = u.get("id", "")
		if id != "" and not upgrade_levels.has(id):
			upgrade_levels[id] = 0

func _recalculate_stats() -> void:
	click_power = click_base_value
	auto_income_per_sec = 0.0
	for u in upgrades_def:
		var id: String = u.get("id", "")
		var level: int = upgrade_levels.get(id, 0)
		var value: float = float(u.get("value_per_level", 0.0)) * level
		match u.get("type", ""):
			"active":
				click_power += value
			"passive":
				auto_income_per_sec += value
	upgrades_changed.emit()

func get_upgrade_level(id: String) -> int:
	return upgrade_levels.get(id, 0)

func get_upgrade_cost(id: String) -> float:
	for u in upgrades_def:
		if u.get("id", "") == id:
			var level: int = upgrade_levels.get(id, 0)
			var base: float = float(u.get("base_cost", 10))
			var mult: float = float(u.get("cost_multiplier", 1.15))
			return base * pow(mult, level)
	return INF

func can_buy_upgrade(id: String) -> bool:
	for u in upgrades_def:
		if u.get("id", "") == id:
			var level: int = upgrade_levels.get(id, 0)
			var max_lvl: int = int(u.get("max_level", 999))
			if level >= max_lvl:
				return false
			return resource_amount >= get_upgrade_cost(id)
	return false

func buy_upgrade(id: String) -> bool:
	if not can_buy_upgrade(id):
		return false
	var cost := get_upgrade_cost(id)
	_add_resource(-cost)
	upgrade_levels[id] = upgrade_levels.get(id, 0) + 1
	_recalculate_stats()
	save_game()
	return true

# ---------- Click & resource ----------

func perform_click() -> float:
	var amount := click_power
	_add_resource(amount)
	click_performed.emit(amount)
	return amount

func _add_resource(amount: float) -> void:
	resource_amount = max(0.0, resource_amount + amount)
	resource_changed.emit(resource_amount)

# ---------- Save / Offline ----------

func save_game() -> void:
	var data := {
		"resource": resource_amount,
		"upgrades": upgrade_levels.duplicate(),
		"theme": theme_path
	}
	SaveSystem.save_game(data)

func _load_save_and_offline() -> void:
	var data := SaveSystem.load_game()
	if data.is_empty():
		return

	resource_amount = float(data.get("resource", 0.0))
	var saved_upgrades: Dictionary = data.get("upgrades", {})
	for id in saved_upgrades:
		upgrade_levels[id] = int(saved_upgrades[id])
	_recalculate_stats()
	resource_changed.emit(resource_amount)

	var last_time: float = float(data.get("last_save_time", 0.0))
	if last_time > 0.0 and auto_income_per_sec > 0.0:
		var now := Time.get_unix_time_from_system()
		var passed: float = max(0.0, now - last_time)
		# Cap offline time to 72 hours to avoid extreme numbers
		passed = mini(passed, 72.0 * 3600.0)
		var earnings := passed * auto_income_per_sec
		if earnings >= 1.0:
			_add_resource(earnings)
			offline_earnings_ready.emit(earnings)

func reset_progress() -> void:
	SaveSystem.delete_save()
	resource_amount = 0.0
	upgrade_levels.clear()
	_init_upgrade_levels()
	_recalculate_stats()
	resource_changed.emit(resource_amount)
	upgrades_changed.emit()
