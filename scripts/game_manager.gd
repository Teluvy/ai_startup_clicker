extends Node
class_name GameManager

signal resource_changed(new_amount: float)
signal upgrades_changed
signal decor_changed
signal click_performed(amount: float)
signal offline_earnings_ready(amount: float)
signal upgrade_purchased(upgrade_id: String, level: int)
signal claude_bonus(amount: float)
signal minigame_available(minigame_type: String)
signal stocks_changed(shares: int)
signal project_updated

var theme_path: String = "res://themes/ai_startup/theme_config.json"
var theme_data: Dictionary = {}

var resource_amount: float = 0.0
var upgrade_levels: Dictionary = {}
var decor_owned: Dictionary = {}
var click_power: float = 1.0
var auto_income_per_sec: float = 0.0
var temp_click_multiplier: float = 1.0
var temp_auto_multiplier: float = 1.0

var resource_name: String = "Resource"
var click_base_value: float = 1.0
var upgrades_def: Array = []
var decor_def: Array = []
var ideas_def: Array = []
var projects_def: Array = []

# Claude
var claude_timer: float = 0.0
var claude_interval: float = 300.0

# Minigames
var minigame_timer: float = 0.0
var minigame_interval: float = 180.0  # first sooner for demo; then 5-15 min

# Stocks
var shares_sold: int = 0
var stocks: int = 0
const TOTAL_SHARES := 100
const BASE_SHARE_PRICE := 1000000.0

# Projects
var active_projects: Array = []  # {id, progress, required}
var available_project_ids: Array = []

# Ideas active buffs
var active_buffs: Array = []

func _ready() -> void:
	_load_theme()
	_init_upgrade_levels()
	_recalculate_stats()
	_roll_available_projects()
	_load_save_and_offline()
	minigame_interval = randf_range(120.0, 300.0)

func _process(delta: float) -> void:
	var income := get_auto_income_per_sec()
	if income > 0.0:
		_add_resource(income * delta)
	# project progress uses 30% of income
	if income > 0.0 and not active_projects.is_empty():
		for proj in active_projects:
			if float(proj["progress"]) < float(proj["required"]):
				proj["progress"] = float(proj["progress"]) + income * delta * 0.3
				if float(proj["progress"]) >= float(proj["required"]):
					proj["progress"] = float(proj["required"])
					proj["ready"] = true
		project_updated.emit()
	# Claude auto-click
	if get_upgrade_level("claude_mascot") > 0:
		claude_timer += delta
		if claude_timer >= claude_interval:
			claude_timer = 0.0
			var bonus := get_click_value() * 10.0
			_add_resource(bonus)
			claude_bonus.emit(bonus)
	# Minigame spawn
	minigame_timer += delta
	if minigame_timer >= minigame_interval:
		minigame_timer = 0.0
		minigame_interval = randf_range(300.0, 900.0)
		var types := ["bug_catch"]
		minigame_available.emit(types[randi() % types.size()])
	# Expire buffs
	var now := Time.get_unix_time_from_system()
	var changed := false
	for i in range(active_buffs.size() - 1, -1, -1):
		if float(active_buffs[i].get("expires_at", 0)) <= now:
			_remove_buff(active_buffs[i])
			active_buffs.remove_at(i)
			changed = true
	if changed:
		_recalculate_stats()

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
	decor_def = theme_data.get("decor_items", [])
	ideas_def = theme_data.get("ideas", [])
	projects_def = theme_data.get("projects", [])

func get_ui_text(key: String, default: String = "") -> String:
	return theme_data.get("ui_texts", {}).get(key, default)

func get_theme_name() -> String:
	return theme_data.get("theme_name", "Unknown Theme")

func _init_upgrade_levels() -> void:
	for u in upgrades_def:
		var id: String = u.get("id", "")
		if id != "" and not upgrade_levels.has(id):
			upgrade_levels[id] = 0

func get_click_value() -> float:
	return click_power * temp_click_multiplier

func get_auto_income_per_sec() -> float:
	var penalty := 1.0 - float(shares_sold) * 0.01
	return auto_income_per_sec * temp_auto_multiplier * max(0.1, penalty)

func _recalculate_stats() -> void:
	click_power = click_base_value
	auto_income_per_sec = 0.0
	for u in upgrades_def:
		var id: String = u.get("id", "")
		var level: int = upgrade_levels.get(id, 0)
		var value: float = float(u.get("value_per_level", 0.0)) * level
		match str(u.get("type", "")):
			"active":
				click_power += value
			"passive", "special":
				auto_income_per_sec += value
	upgrades_changed.emit()

func get_upgrade_level(id: String) -> int:
	return upgrade_levels.get(id, 0)

func get_upgrade_cost(id: String) -> float:
	for u in upgrades_def:
		if u.get("id", "") == id:
			var level: int = upgrade_levels.get(id, 0)
			return float(u.get("base_cost", 10)) * pow(float(u.get("cost_multiplier", 1.15)), level)
	return INF

func can_buy_upgrade(id: String) -> bool:
	for u in upgrades_def:
		if u.get("id", "") == id:
			var level: int = upgrade_levels.get(id, 0)
			if level >= int(u.get("max_level", 999)):
				return false
			return resource_amount >= get_upgrade_cost(id)
	return false

func buy_upgrade(id: String) -> bool:
	if not can_buy_upgrade(id):
		return false
	_add_resource(-get_upgrade_cost(id))
	upgrade_levels[id] = upgrade_levels.get(id, 0) + 1
	_recalculate_stats()
	upgrade_purchased.emit(id, upgrade_levels[id])
	save_game()
	return true

func get_decor_cost(id: String) -> float:
	for d in decor_def:
		if d.get("id", "") == id:
			return float(d.get("cost", 0))
	return INF

func can_buy_decor(id: String) -> bool:
	if decor_owned.get(id, false):
		return false
	return resource_amount >= get_decor_cost(id)

func buy_decor(id: String) -> bool:
	if not can_buy_decor(id):
		return false
	_add_resource(-get_decor_cost(id))
	decor_owned[id] = true
	decor_changed.emit()
	save_game()
	return true

func is_decor_owned(id: String) -> bool:
	return decor_owned.get(id, false)

func perform_click() -> float:
	var amount := get_click_value()
	_add_resource(amount)
	click_performed.emit(amount)
	return amount

func _add_resource(amount: float) -> void:
	resource_amount = max(0.0, resource_amount + amount)
	resource_changed.emit(resource_amount)

# ----- Ideas -----
func purchase_idea(idea_id: String) -> Dictionary:
	var idea := {}
	for i in ideas_def:
		if i.get("id", "") == idea_id:
			idea = i
			break
	if idea.is_empty():
		return {"ok": false, "msg": "not found"}
	var cost := float(idea.get("cost", 0))
	if resource_amount < cost:
		return {"ok": false, "msg": "no money"}
	_add_resource(-cost)
	var outcome := _roll_idea_outcome(idea)
	_apply_buff(outcome)
	save_game()
	return {"ok": true, "outcome": outcome, "name": idea.get("name", idea_id)}

func _roll_idea_outcome(idea: Dictionary) -> Dictionary:
	var effect: Dictionary = idea.get("effect", {})
	if str(effect.get("type", "")) == "random":
		var outcomes: Array = effect.get("outcomes", [])
		var roll := randf()
		var cum := 0.0
		for o in outcomes:
			cum += float(o.get("chance", 0))
			if roll <= cum:
				return o
		return outcomes[-1] if outcomes.size() > 0 else {}
	return {
		"stat": effect.get("stat", "click_value"),
		"multiplier": effect.get("multiplier", 1.0),
		"duration_seconds": effect.get("duration_seconds", 60)
	}

func _apply_buff(outcome: Dictionary) -> void:
	var mult := float(outcome.get("multiplier", 1.0))
	var stat := str(outcome.get("stat", "click_value"))
	var dur := float(outcome.get("duration_seconds", 60))
	if stat == "click_value":
		temp_click_multiplier *= mult
	elif stat == "auto_income":
		temp_auto_multiplier *= mult
	active_buffs.append({
		"stat": stat, "multiplier": mult,
		"expires_at": Time.get_unix_time_from_system() + dur
	})

func _remove_buff(buff: Dictionary) -> void:
	var mult := float(buff.get("multiplier", 1.0))
	if mult == 0.0:
		return
	var stat := str(buff.get("stat", ""))
	if stat == "click_value":
		temp_click_multiplier /= mult
	elif stat == "auto_income":
		temp_auto_multiplier /= mult

# ----- Stocks -----
func get_share_price() -> float:
	return BASE_SHARE_PRICE * pow(1.1, float(shares_sold))

func sell_shares(count: int = 1) -> bool:
	if shares_sold + count > TOTAL_SHARES:
		return false
	var gain := get_share_price() * float(count)
	shares_sold += count
	stocks += count
	_add_resource(gain)
	stocks_changed.emit(stocks)
	save_game()
	return true

# ----- Projects -----
func _roll_available_projects() -> void:
	available_project_ids.clear()
	var pool: Array = []
	for p in projects_def:
		pool.append(p.get("id", ""))
	pool.shuffle()
	for i in mini(3, pool.size()):
		available_project_ids.append(pool[i])

func take_project(project_id: String) -> bool:
	if active_projects.size() >= 3:
		return false
	for p in active_projects:
		if p.get("id", "") == project_id:
			return false
	var data := {}
	for p in projects_def:
		if p.get("id", "") == project_id:
			data = p
			break
	if data.is_empty():
		return false
	active_projects.append({
		"id": project_id,
		"progress": 0.0,
		"required": float(data.get("required_code", 1000)),
		"ready": false
	})
	available_project_ids.erase(project_id)
	project_updated.emit()
	save_game()
	return true

func claim_project(project_id: String) -> float:
	for i in range(active_projects.size()):
		var p: Dictionary = active_projects[i]
		if p.get("id", "") == project_id and p.get("ready", false):
			var data := {}
			for d in projects_def:
				if d.get("id", "") == project_id:
					data = d
					break
			var reward := float(data.get("reward", 0))
			_add_resource(reward)
			if data.has("bonus_stocks"):
				stocks += int(data.get("bonus_stocks", 0))
				stocks_changed.emit(stocks)
			active_projects.remove_at(i)
			project_updated.emit()
			_roll_available_projects()
			save_game()
			return reward
	return 0.0

func grant_minigame_reward() -> float:
	var reward := get_auto_income_per_sec() * 60.0 * 10.0
	_add_resource(reward)
	save_game()
	return reward

# ----- Save -----
func save_game() -> void:
	var data := {
		"resource": resource_amount,
		"upgrades": upgrade_levels.duplicate(),
		"decor": decor_owned.duplicate(),
		"stocks": stocks,
		"shares_sold": shares_sold,
		"active_projects": active_projects.duplicate(true),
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
	var saved_decor: Dictionary = data.get("decor", {})
	for id in saved_decor:
		decor_owned[id] = bool(saved_decor[id])
	stocks = int(data.get("stocks", 0))
	shares_sold = int(data.get("shares_sold", 0))
	active_projects = data.get("active_projects", [])
	_recalculate_stats()
	resource_changed.emit(resource_amount)
	decor_changed.emit()
	stocks_changed.emit(stocks)
	var last_time: float = float(data.get("last_save_time", 0.0))
	if last_time > 0.0 and get_auto_income_per_sec() > 0.0:
		var now := Time.get_unix_time_from_system()
		var passed: float = mini(max(0.0, now - last_time), 72.0 * 3600.0)
		var earnings := passed * get_auto_income_per_sec()
		if earnings >= 1.0:
			_add_resource(earnings)
			offline_earnings_ready.emit(earnings)

func reset_progress() -> void:
	SaveSystem.delete_save()
	resource_amount = 0.0
	upgrade_levels.clear()
	decor_owned.clear()
	stocks = 0
	shares_sold = 0
	active_projects.clear()
	active_buffs.clear()
	temp_click_multiplier = 1.0
	temp_auto_multiplier = 1.0
	_init_upgrade_levels()
	_recalculate_stats()
	_roll_available_projects()
	resource_changed.emit(resource_amount)
	upgrades_changed.emit()
	decor_changed.emit()
	stocks_changed.emit(stocks)
	project_updated.emit()
