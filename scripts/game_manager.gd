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
signal market_updated
signal market_spike(ticker: String, pct: float)
signal achievement_unlocked(ach_id: String, name: String)
signal prestige_xp_changed(xp: int)
signal skills_changed
signal total_earned_changed(amount: float)

var theme_path: String = "res://themes/ai_startup/theme_config.json"
var theme_data: Dictionary = {}

var resource_amount: float = 0.0
var total_earned: float = 0.0
var upgrade_levels: Dictionary = {}
var decor_owned: Dictionary = {}
var click_power: float = 1.0
var auto_income_per_sec: float = 0.0
var temp_click_multiplier: float = 1.0
var temp_auto_multiplier: float = 1.0

# Prestige / skills
var founder_xp: int = 0
var prestige_count: int = 0
var unlocked_skills: Dictionary = {}  # skill_id -> true
var prestige_click_multiplier: float = 1.0
var prestige_auto_multiplier: float = 1.0
var prestige_global_multiplier: float = 1.0

var resource_name: String = "Resource"
var click_base_value: float = 1.0
var upgrades_def: Array = []
var decor_def: Array = []
var ideas_def: Array = []
var projects_def: Array = []
var skills_def: Array = []
var achievements_def: Array = []
var unlocked_achievements: Array = []

# Claude / minigames
var claude_timer: float = 0.0
var claude_interval: float = 300.0
var minigame_timer: float = 0.0
var minigame_interval: float = 180.0

# Company equity (legacy "Акции компании")
var shares_sold: int = 0
var company_stocks: int = 0  # renamed from stocks to avoid clash
const TOTAL_SHARES := 100
const BASE_SHARE_PRICE := 1000000.0

# Market exchange
var market_stocks: Array = []  # from theme
var market_prices: Dictionary = {}  # ticker -> float
var market_history: Dictionary = {}  # ticker -> Array[float]
var portfolio: Dictionary = {}  # ticker -> {shares, avg_buy_price}
var market_timer: float = 0.0
var market_interval: float = 30.0
var last_spike_notify: float = 0.0

var active_projects: Array = []
var available_project_ids: Array = []
var active_buffs: Array = []

# Settings
var settings: Dictionary = {
	"manual_bg": "",  # empty = auto
	"sounds": true,
	"vibration": true,
	"minigame_notify": true
}

func _ready() -> void:
	_load_theme()
	_init_upgrade_levels()
	_init_market()
	_init_skills_def()
	_recalculate_stats()
	_recalculate_prestige_multipliers()
	_roll_available_projects()
	_load_save_and_offline()
	minigame_interval = randf_range(120.0, 300.0)

func _process(delta: float) -> void:
	var income := get_auto_income_per_sec()
	if income > 0.0:
		_add_resource(income * delta)
	if income > 0.0 and not active_projects.is_empty():
		for proj in active_projects:
			if float(proj["progress"]) < float(proj["required"]):
				proj["progress"] = float(proj["progress"]) + income * delta * 0.3
				if float(proj["progress"]) >= float(proj["required"]):
					proj["progress"] = float(proj["required"])
					proj["ready"] = true
		project_updated.emit()
	if get_upgrade_level("claude_mascot") > 0:
		claude_timer += delta
		if claude_timer >= claude_interval:
			claude_timer = 0.0
			var bonus := get_click_value() * 10.0
			_add_resource(bonus)
			claude_bonus.emit(bonus)
	minigame_timer += delta
	if minigame_timer >= minigame_interval:
		minigame_timer = 0.0
		minigame_interval = randf_range(300.0, 900.0)
		minigame_available.emit("bug_catch")
	# Market tick
	market_timer += delta
	if market_timer >= market_interval:
		market_timer = 0.0
		_tick_market()
	# Buffs expire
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
	# Always load catalog from res:// so shop/rooms content updates ship with the build.
	# user://theme_config.json only merges layout positions (admin edits), never replaces the catalog wholesale.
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
	_merge_user_theme_layout()
	resource_name = theme_data.get("resource_name", "Resource")
	var cb: Dictionary = theme_data.get("click_button", {})
	click_base_value = float(cb.get("base_value", 1.0))
	upgrades_def = theme_data.get("upgrades", [])
	decor_def = theme_data.get("decor_items", [])
	ideas_def = theme_data.get("ideas", [])
	projects_def = theme_data.get("projects", [])
	achievements_def = theme_data.get("achievements", [])
	market_stocks = theme_data.get("market_stocks", [])
	skills_def = theme_data.get("skills", [])

func _merge_user_theme_layout() -> void:
	var user_path := "user://theme_config.json"
	if not FileAccess.file_exists(user_path):
		return
	var f := FileAccess.open(user_path, FileAccess.READ)
	if not f:
		return
	var txt := f.get_as_text()
	f.close()
	var j := JSON.new()
	if j.parse(txt) != OK or typeof(j.data) != TYPE_DICTIONARY:
		return
	var user: Dictionary = j.data
	# If catalog is outdated, drop stale user catalog fields (keep only layout merges)
	var base_ver := int(theme_data.get("catalog_version", 0))
	var user_ver := int(user.get("catalog_version", 0))
	# office_layout positions
	if user.has("office_layout") and typeof(user["office_layout"]) == TYPE_DICTIONARY:
		var ol: Dictionary = theme_data.get("office_layout", {})
		for id in user["office_layout"].keys():
			ol[id] = user["office_layout"][id]
		theme_data["office_layout"] = ol
	# Per-room decor positions by id (do not replace item list)
	if user.has("rooms") and typeof(user["rooms"]) == TYPE_ARRAY:
		var user_rooms: Array = user["rooms"]
		var base_rooms: Array = theme_data.get("rooms", [])
		for br in base_rooms:
			var rid: String = str(br.get("id", ""))
			var user_room := {}
			for ur in user_rooms:
				if str(ur.get("id", "")) == rid:
					user_room = ur
					break
			if user_room.is_empty():
				continue
			var pos_by_id := {}
			for ud in user_room.get("decor_items", []):
				pos_by_id[str(ud.get("id", ""))] = ud
			for bd in br.get("decor_items", []):
				var did: String = str(bd.get("id", ""))
				if pos_by_id.has(did):
					var u: Dictionary = pos_by_id[did]
					if u.has("position"):
						bd["position"] = u["position"]
					if u.has("scale"):
						bd["scale"] = u["scale"]
					if u.has("z"):
						bd["z"] = u["z"]
		theme_data["rooms"] = base_rooms
	# achievement wall positions
	if user.has("achievements") and typeof(user["achievements"]) == TYPE_ARRAY:
		var by_id := {}
		for a in user["achievements"]:
			by_id[str(a.get("id", ""))] = a
		for a2 in theme_data.get("achievements", []):
			var aid: String = str(a2.get("id", ""))
			if by_id.has(aid):
				var ua: Dictionary = by_id[aid]
				if ua.has("wall_position"):
					a2["wall_position"] = ua["wall_position"]
				if ua.has("scale"):
					a2["scale"] = ua["scale"]
	# stale full user override: rewrite user file catalog version marker next admin save
	if user_ver < base_ver:
		push_warning("user://theme_config.json catalog older than res:// — using packaged decor catalog")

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
	return click_power * temp_click_multiplier * prestige_click_multiplier * prestige_global_multiplier

func get_auto_income_per_sec() -> float:
	var penalty := 1.0 - float(shares_sold) * 0.01
	return auto_income_per_sec * temp_auto_multiplier * max(0.1, penalty) * prestige_auto_multiplier * prestige_global_multiplier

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

func sell_decor(id: String, refund_ratio: float = 0.5) -> bool:
	if not decor_owned.get(id, false):
		return false
	decor_owned[id] = false
	var refund := get_decor_cost(id) * clampf(refund_ratio, 0.0, 1.0)
	if refund > 0.0:
		_add_resource(refund)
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
	if amount > 0.0:
		total_earned += amount
		total_earned_changed.emit(total_earned)
		_check_achievements()
	resource_changed.emit(resource_amount)

# ----- Achievements -----
func _check_achievements() -> void:
	for a in achievements_def:
		var id: String = a.get("id", "")
		if id == "" or id in unlocked_achievements:
			continue
		if total_earned >= float(a.get("threshold", INF)):
			unlocked_achievements.append(id)
			achievement_unlocked.emit(id, str(a.get("name", id)))
			save_game()

func is_achievement_unlocked(id: String) -> bool:
	return id in unlocked_achievements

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

# ----- Company equity -----
func get_share_price() -> float:
	return BASE_SHARE_PRICE * pow(1.1, float(shares_sold))

func sell_shares(count: int = 1) -> bool:
	if shares_sold + count > TOTAL_SHARES:
		return false
	var gain := get_share_price() * float(count)
	shares_sold += count
	company_stocks += count
	_add_resource(gain)
	stocks_changed.emit(company_stocks)
	save_game()
	return true

# ----- Market -----
func _init_market() -> void:
	if market_stocks.is_empty():
		market_stocks = _default_market_stocks()
	for s in market_stocks:
		var t: String = s.get("ticker", "")
		if t == "":
			continue
		if not market_prices.has(t):
			market_prices[t] = float(s.get("base_price", 100000))
		if not market_history.has(t):
			market_history[t] = [market_prices[t]]

func _default_market_stocks() -> Array:
	return [
		{"ticker": "NVDA", "name": "N-Vidia Systems", "base_price": 500000, "volatility": 0.15, "color": "#76B900"},
		{"ticker": "ANTH", "name": "Anthropic AI", "base_price": 200000, "volatility": 0.10, "color": "#D4A373"},
		{"ticker": "OPEN", "name": "OpenAI Labs", "base_price": 150000, "volatility": 0.15, "color": "#10A37F"},
		{"ticker": "GOOG", "name": "Googol Inc.", "base_price": 800000, "volatility": 0.05, "color": "#4285F4"},
		{"ticker": "APPL", "name": "Apple Core", "base_price": 1000000, "volatility": 0.05, "color": "#A2AAAD"},
		{"ticker": "TSLA", "name": "Tessla Motors", "base_price": 300000, "volatility": 0.20, "color": "#CC0000"},
		{"ticker": "META", "name": "MetaVerse Corp", "base_price": 400000, "volatility": 0.10, "color": "#0668E1"},
		{"ticker": "MSFT", "name": "MicroSoftworks", "base_price": 700000, "volatility": 0.05, "color": "#00A4EF"},
		{"ticker": "AMZN", "name": "Amazonia", "base_price": 900000, "volatility": 0.10, "color": "#FF9900"},
		{"ticker": "BRK", "name": "Berkshire Hath", "base_price": 2000000, "volatility": 0.03, "color": "#2C3E50"}
	]

func _tick_market() -> void:
	for s in market_stocks:
		var t: String = s.get("ticker", "")
		if t == "":
			continue
		var vol := float(s.get("volatility", 0.1))
		var trend := float(s.get("trend", 0.0))
		var change := randf_range(-vol, vol) + trend
		var old_p: float = float(market_prices.get(t, s.get("base_price", 100000)))
		var new_p: float = old_p * (1.0 + change)
		var floor_p := float(s.get("base_price", 100000)) * 0.1
		new_p = max(new_p, floor_p)
		market_prices[t] = new_p
		if not market_history.has(t):
			market_history[t] = []
		market_history[t].append(new_p)
		while market_history[t].size() > 20:
			market_history[t].remove_at(0)
		var pct := (new_p - old_p) / maxf(1.0, old_p)
		if abs(pct) >= 0.10:
			var now := Time.get_unix_time_from_system()
			if now - last_spike_notify >= 120.0:
				last_spike_notify = now
				market_spike.emit(t, pct)
	market_updated.emit()

func get_market_price(ticker: String) -> float:
	return float(market_prices.get(ticker, 0.0))

func get_market_change_pct(ticker: String) -> float:
	var hist: Array = market_history.get(ticker, [])
	if hist.size() < 2:
		return 0.0
	var a := float(hist[-2])
	var b := float(hist[-1])
	return (b - a) / max(1.0, a)

func get_portfolio_shares(ticker: String) -> int:
	return int(portfolio.get(ticker, {}).get("shares", 0))

func buy_market_shares(ticker: String, count: int) -> bool:
	if count <= 0:
		return false
	var price := get_market_price(ticker)
	var cost := price * float(count)
	if resource_amount < cost:
		return false
	_add_resource(-cost)
	var entry: Dictionary = portfolio.get(ticker, {"shares": 0, "avg_buy_price": 0.0})
	var old_s := int(entry.get("shares", 0))
	var old_avg := float(entry.get("avg_buy_price", 0.0))
	var new_s := old_s + count
	var new_avg := price if old_s == 0 else (old_avg * old_s + price * count) / float(new_s)
	portfolio[ticker] = {"shares": new_s, "avg_buy_price": new_avg}
	save_game()
	market_updated.emit()
	return true

func sell_market_shares(ticker: String, count: int = -1) -> bool:
	var entry: Dictionary = portfolio.get(ticker, {})
	var owned := int(entry.get("shares", 0))
	if owned <= 0:
		return false
	if count < 0 or count > owned:
		count = owned
	var price := get_market_price(ticker)
	_add_resource(price * float(count))
	var left := owned - count
	if left <= 0:
		portfolio.erase(ticker)
	else:
		portfolio[ticker] = {"shares": left, "avg_buy_price": float(entry.get("avg_buy_price", price))}
	save_game()
	market_updated.emit()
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
				company_stocks += int(data.get("bonus_stocks", 0))
				stocks_changed.emit(company_stocks)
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

# ----- Skills / Prestige -----
func _init_skills_def() -> void:
	if not skills_def.is_empty():
		return
	skills_def = [
		{"id": "coder_1", "branch": "coder", "level": 1, "name": "Мех. клавиатура", "desc": "+50% к клику", "cost": 1, "click": 1.5},
		{"id": "coder_2", "branch": "coder", "level": 2, "name": "Двойной клик", "desc": "+100% к клику", "cost": 3, "click": 2.0},
		{"id": "coder_3", "branch": "coder", "level": 3, "name": "Макросы", "desc": "+200% к клику", "cost": 10, "click": 3.0},
		{"id": "coder_4", "branch": "coder", "level": 4, "name": "ИИ-автодополнение", "desc": "+500% к клику", "cost": 30, "click": 6.0},
		{"id": "mgr_1", "branch": "manager", "level": 1, "name": "Agile-процессы", "desc": "+25% автодоход", "cost": 1, "auto": 1.25},
		{"id": "mgr_2", "branch": "manager", "level": 2, "name": "Удалёнка", "desc": "+50% автодоход", "cost": 3, "auto": 1.5},
		{"id": "mgr_3", "branch": "manager", "level": 3, "name": "Офшорная команда", "desc": "+100% автодоход", "cost": 10, "auto": 2.0},
		{"id": "mgr_4", "branch": "manager", "level": 4, "name": "Полная автоматизация", "desc": "+250% автодоход", "cost": 30, "auto": 3.5},
		{"id": "inv_1", "branch": "investor", "level": 1, "name": "Инсайдерская инфа", "desc": "Рынок чаще (20с)", "cost": 2, "market_speed": 0.66},
		{"id": "inv_2", "branch": "investor", "level": 2, "name": "Портфельный менеджер", "desc": "Стабильнее рынок", "cost": 5, "vol_scale": 0.8},
		{"id": "inv_3", "branch": "investor", "level": 3, "name": "Хедж-фонд", "desc": "Волатильность −30%", "cost": 15, "vol_scale": 0.7},
		{"id": "inv_4", "branch": "investor", "level": 4, "name": "Уолл-стрит", "desc": "+20% к сделкам", "cost": 40, "trade_bonus": 1.2},
		{"id": "found_1", "branch": "founder", "level": 1, "name": "Нетворкинг", "desc": "+10% ко всему", "cost": 5, "global": 1.1},
		{"id": "found_2", "branch": "founder", "level": 2, "name": "Бренд", "desc": "+25% ко всему", "cost": 15, "global": 1.25},
		{"id": "found_3", "branch": "founder", "level": 3, "name": "Империя", "desc": "+50% ко всему", "cost": 50, "global": 1.5},
		{"id": "found_4", "branch": "founder", "level": 4, "name": "Легенда", "desc": "+100% ко всему", "cost": 150, "global": 2.0}
	]

func _recalculate_prestige_multipliers() -> void:
	prestige_click_multiplier = 1.0
	prestige_auto_multiplier = 1.0
	prestige_global_multiplier = 1.0
	market_interval = 30.0
	for s in skills_def:
		var id: String = s.get("id", "")
		if not unlocked_skills.get(id, false):
			continue
		if s.has("click"):
			prestige_click_multiplier *= float(s["click"])
		if s.has("auto"):
			prestige_auto_multiplier *= float(s["auto"])
		if s.has("global"):
			prestige_global_multiplier *= float(s["global"])
		if s.has("market_speed"):
			market_interval = 30.0 * float(s["market_speed"])
	skills_changed.emit()

func can_buy_skill(skill_id: String) -> bool:
	var skill := {}
	for s in skills_def:
		if s.get("id", "") == skill_id:
			skill = s
			break
	if skill.is_empty() or unlocked_skills.get(skill_id, false):
		return false
	var branch: String = skill.get("branch", "")
	var level: int = int(skill.get("level", 1))
	if level > 1:
		var prev_ok := false
		for s in skills_def:
			if s.get("branch", "") == branch and int(s.get("level", 0)) == level - 1:
				if unlocked_skills.get(s.get("id", ""), false):
					prev_ok = true
		if not prev_ok:
			return false
	return founder_xp >= int(skill.get("cost", 999))

func buy_skill(skill_id: String) -> bool:
	if not can_buy_skill(skill_id):
		return false
	var cost := 0
	for s in skills_def:
		if s.get("id", "") == skill_id:
			cost = int(s.get("cost", 0))
			break
	founder_xp -= cost
	unlocked_skills[skill_id] = true
	_recalculate_prestige_multipliers()
	prestige_xp_changed.emit(founder_xp)
	save_game()
	return true

func calc_prestige_xp() -> int:
	if total_earned < 1000000.0:
		return 0
	return int(floor(sqrt(total_earned / 1000000.0)))

func can_prestige() -> bool:
	return total_earned >= 1000000.0

func do_prestige() -> int:
	if not can_prestige():
		return 0
	var xp := calc_prestige_xp()
	founder_xp += xp
	prestige_count += 1
	# Reset run progress
	resource_amount = 0.0
	total_earned = 0.0
	upgrade_levels.clear()
	decor_owned.clear()
	portfolio.clear()
	active_projects.clear()
	active_buffs.clear()
	temp_click_multiplier = 1.0
	temp_auto_multiplier = 1.0
	shares_sold = 0
	company_stocks = 0
	_init_upgrade_levels()
	_recalculate_stats()
	_roll_available_projects()
	# keep achievements, skills, xp, settings
	resource_changed.emit(resource_amount)
	upgrades_changed.emit()
	decor_changed.emit()
	market_updated.emit()
	prestige_xp_changed.emit(founder_xp)
	total_earned_changed.emit(total_earned)
	project_updated.emit()
	save_game()
	return xp

# ----- Save -----
func save_game() -> void:
	var data := {
		"resource": resource_amount,
		"total_earned": total_earned,
		"upgrades": upgrade_levels.duplicate(),
		"decor": decor_owned.duplicate(),
		"company_stocks": company_stocks,
		"shares_sold": shares_sold,
		"active_projects": active_projects.duplicate(true),
		"portfolio": portfolio.duplicate(true),
		"market_prices": market_prices.duplicate(true),
		"market_history": market_history.duplicate(true),
		"unlocked_achievements": unlocked_achievements.duplicate(),
		"founder_xp": founder_xp,
		"prestige_count": prestige_count,
		"unlocked_skills": unlocked_skills.duplicate(),
		"settings": settings.duplicate(),
		"theme": theme_path,
		"last_save_time": Time.get_unix_time_from_system()
	}
	SaveSystem.save_game(data)

func _load_save_and_offline() -> void:
	var data := SaveSystem.load_game()
	if data.is_empty():
		return
	resource_amount = float(data.get("resource", 0.0))
	total_earned = float(data.get("total_earned", resource_amount))
	var saved_upgrades: Dictionary = data.get("upgrades", {})
	for id in saved_upgrades:
		upgrade_levels[id] = int(saved_upgrades[id])
	var saved_decor: Dictionary = data.get("decor", {})
	for id in saved_decor:
		decor_owned[id] = bool(saved_decor[id])
	company_stocks = int(data.get("company_stocks", data.get("stocks", 0)))
	shares_sold = int(data.get("shares_sold", 0))
	active_projects = data.get("active_projects", [])
	portfolio = data.get("portfolio", {})
	var mp: Dictionary = data.get("market_prices", {})
	for t in mp:
		market_prices[t] = float(mp[t])
	var mh: Dictionary = data.get("market_history", {})
	for t in mh:
		market_history[t] = mh[t]
	unlocked_achievements = data.get("unlocked_achievements", [])
	founder_xp = int(data.get("founder_xp", 0))
	prestige_count = int(data.get("prestige_count", 0))
	var us: Dictionary = data.get("unlocked_skills", {})
	for k in us:
		unlocked_skills[k] = bool(us[k])
	var st: Dictionary = data.get("settings", {})
	for k in st:
		settings[k] = st[k]
	_recalculate_stats()
	_recalculate_prestige_multipliers()
	resource_changed.emit(resource_amount)
	decor_changed.emit()
	stocks_changed.emit(company_stocks)
	prestige_xp_changed.emit(founder_xp)
	total_earned_changed.emit(total_earned)
	var last_time: float = float(data.get("last_save_time", 0.0))
	if last_time > 0.0 and get_auto_income_per_sec() > 0.0:
		var now := Time.get_unix_time_from_system()
		var passed: float = mini(max(0.0, now - last_time), 72.0 * 3600.0)
		var earnings := passed * get_auto_income_per_sec()
		if earnings >= 1.0:
			_add_resource(earnings)
			offline_earnings_ready.emit(earnings)
	# Catch up market ticks offline (capped)
	if last_time > 0.0:
		var ticks := int(mini(20, (Time.get_unix_time_from_system() - last_time) / market_interval))
		for i in ticks:
			_tick_market()

func reset_progress() -> void:
	# Hard reset including prestige (admin/debug)
	SaveSystem.delete_save()
	resource_amount = 0.0
	total_earned = 0.0
	upgrade_levels.clear()
	decor_owned.clear()
	company_stocks = 0
	shares_sold = 0
	active_projects.clear()
	active_buffs.clear()
	portfolio.clear()
	unlocked_achievements.clear()
	founder_xp = 0
	prestige_count = 0
	unlocked_skills.clear()
	temp_click_multiplier = 1.0
	temp_auto_multiplier = 1.0
	settings = {"manual_bg": "", "sounds": true, "vibration": true, "minigame_notify": true}
	_init_upgrade_levels()
	_init_market()
	_recalculate_stats()
	_recalculate_prestige_multipliers()
	_roll_available_projects()
	resource_changed.emit(resource_amount)
	upgrades_changed.emit()
	decor_changed.emit()
	stocks_changed.emit(company_stocks)
	prestige_xp_changed.emit(founder_xp)
	project_updated.emit()
	market_updated.emit()
