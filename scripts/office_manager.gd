extends Control
class_name OfficeManager

## Living office: backgrounds by tier, upgrade sprites, decor, 4-pose idle cycles.

signal tier_changed(tier_name: String)

@onready var bg_rect: TextureRect = $BackgroundTexture
@onready var items_layer: Control = $ItemsLayer
@onready var decor_layer: Control = $DecorLayer
@onready var tier_label: Label = $TierLabel

var gm: GameManager
var theme_data: Dictionary = {}
var layout: Dictionary = {}
var backgrounds: Dictionary = {}
var current_tier: String = "garage"
var spawned_items: Dictionary = {}  # office_item_id -> TextureRect
var spawned_decor: Dictionary = {}
var pose_textures: Dictionary = {}  # office_id -> Array[Texture2D]
var pose_index: Dictionary = {}  # office_id -> int
var pose_timers: Dictionary = {}  # office_id -> float (accumulator)
var pose_fps: Dictionary = {}
var roam_nodes: Dictionary = {}  # office_id -> {node, base_x, t}
var idle_tweens: Dictionary = {}

func setup(manager: GameManager) -> void:
	gm = manager
	theme_data = gm.theme_data
	layout = theme_data.get("office_layout", {})
	backgrounds = theme_data.get("backgrounds", {})
	gm.upgrades_changed.connect(_on_upgrades_changed)
	gm.decor_changed.connect(_on_decor_changed)
	load_layout_override()
	_refresh_all()
	# Layout after Control has real size
	call_deferred("_reposition_all")

func _reposition_all() -> void:
	for id in spawned_items:
		var conf: Dictionary = layout.get(id, {})
		var node: Control = spawned_items[id]
		var sc: float = float(conf.get("scale", 0.75))
		var sz := Vector2(96, 96) * sc
		node.size = sz
		node.custom_minimum_size = sz
		_place_node(node, float(conf.get("x", 0.5)), float(conf.get("y", 0.5)), sz)
		if roam_nodes.has(id):
			roam_nodes[id]["base_x"] = node.position.x
	var decor_defs: Array = theme_data.get("decor_items", [])
	for d in decor_defs:
		var id: String = d.get("id", "")
		if spawned_decor.has(id):
			var pos: Dictionary = d.get("position", {"x": 0.5, "y": 0.5})
			_place_node(spawned_decor[id], float(pos.get("x", 0.5)), float(pos.get("y", 0.5)), Vector2(64, 64))

func _process(delta: float) -> void:
	# Cycle character poses
	for id in pose_timers.keys():
		if not spawned_items.has(id):
			continue
		pose_timers[id] += delta
		var fps: float = pose_fps.get(id, 2.0)
		var interval := 1.0 / maxf(0.5, fps)
		if pose_timers[id] >= interval:
			pose_timers[id] = 0.0
			_advance_pose(id)
	# Roam AI robot
	for id in roam_nodes.keys():
		var info: Dictionary = roam_nodes[id]
		info["t"] = float(info.get("t", 0.0)) + delta
		var node: Control = info["node"]
		var base_x: float = float(info["base_x"])
		node.position.x = base_x + sin(info["t"] * 0.7) * 28.0

func _advance_pose(office_id: String) -> void:
	var frames: Array = pose_textures.get(office_id, [])
	if frames.is_empty():
		return
	var idx: int = int(pose_index.get(office_id, 0))
	idx = (idx + 1) % frames.size()
	pose_index[office_id] = idx
	var node: TextureRect = spawned_items.get(office_id)
	if node and frames[idx]:
		node.texture = frames[idx]

func _refresh_all() -> void:
	_update_tier()
	_sync_upgrade_items()
	_sync_decor()

func _on_upgrades_changed() -> void:
	_update_tier()
	_sync_upgrade_items()

func _on_decor_changed() -> void:
	_sync_decor()

func _compute_tier() -> String:
	var max_tier := 0
	for u in gm.upgrades_def:
		var id: String = u.get("id", "")
		var lvl: int = gm.get_upgrade_level(id)
		if lvl > 0:
			max_tier = max(max_tier, int(u.get("visual_tier", 0)))
	var team_owned := 0
	var infra_mgmt := 0
	for u in gm.upgrades_def:
		if gm.get_upgrade_level(u.get("id", "")) <= 0:
			continue
		var cat: String = u.get("category", "")
		if cat == "team":
			team_owned += 1
		if cat in ["infra", "management"]:
			infra_mgmt += 1
	if gm.get_upgrade_level("cto") > 0 or gm.get_upgrade_level("ai_assistant") > 0 or max_tier >= 7:
		return "skyscraper"
	if infra_mgmt >= 3 or max_tier >= 5:
		return "office"
	if team_owned >= 2 or max_tier >= 3:
		return "coworking"
	return "garage"

func _update_tier() -> void:
	var new_tier := _compute_tier()
	if new_tier == current_tier and bg_rect.texture != null:
		return
	var path: String = backgrounds.get(new_tier, "")
	if path != "" and ResourceLoader.exists(path):
		var tex = load(path)
		if tex:
			if current_tier != new_tier and bg_rect.texture != null:
				var tw := create_tween()
				tw.tween_property(bg_rect, "modulate:a", 0.0, 0.35)
				tw.tween_callback(func():
					bg_rect.texture = tex
					current_tier = new_tier
					_update_tier_label()
					tier_changed.emit(new_tier)
				)
				tw.tween_property(bg_rect, "modulate:a", 1.0, 0.45)
			else:
				bg_rect.texture = tex
				current_tier = new_tier
				_update_tier_label()
	else:
		current_tier = new_tier
		_update_tier_label()

func _update_tier_label() -> void:
	var names := {
		"garage": "🏠 Гараж",
		"coworking": "🏢 Коворкинг",
		"office": "🏙️ Свой офис",
		"skyscraper": "🌆 Небоскрёб"
	}
	if tier_label:
		tier_label.text = names.get(current_tier, current_tier)

func _sync_upgrade_items() -> void:
	for u in gm.upgrades_def:
		var office_id: String = u.get("office_item", "")
		if office_id == "":
			continue
		var level: int = gm.get_upgrade_level(u.get("id", ""))
		if level > 0:
			if not spawned_items.has(office_id):
				_spawn_item(office_id, layout.get(office_id, {}))
		else:
			if spawned_items.has(office_id):
				_despawn_item(office_id)

func _load_poses(conf: Dictionary) -> Array:
	var result: Array = []
	var poses: Array = conf.get("poses", [])
	for p in poses:
		if typeof(p) == TYPE_STRING and ResourceLoader.exists(p):
			var t = load(p)
			if t:
				result.append(t)
	# fallback to single icon
	if result.is_empty():
		var icon_path: String = conf.get("icon", "")
		if icon_path != "" and ResourceLoader.exists(icon_path):
			var t = load(icon_path)
			if t:
				result.append(t)
	return result

func _spawn_item(office_id: String, conf: Dictionary) -> void:
	var frames := _load_poses(conf)
	if frames.is_empty():
		return
	var tr := TextureRect.new()
	tr.texture = frames[0]
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var sc: float = float(conf.get("scale", 0.75))
	var size := Vector2(96, 96) * sc
	tr.custom_minimum_size = size
	tr.size = size
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.z_index = mini(int(conf.get("z", 0)), 20)  # stay under UI (z>=50)
	items_layer.add_child(tr)
	spawned_items[office_id] = tr
	pose_textures[office_id] = frames
	pose_index[office_id] = 0
	pose_timers[office_id] = randf() * 0.4  # desync
	pose_fps[office_id] = float(conf.get("pose_fps", 2.0))

	var px: float = float(conf.get("x", 0.5))
	var py: float = float(conf.get("y", 0.5))
	_place_node(tr, px, py, size)

	# appear
	tr.modulate.a = 0.0
	var start_y := tr.position.y + 36
	var end_y := tr.position.y
	tr.position.y = start_y
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(tr, "modulate:a", 1.0, 0.3)
	tw.tween_property(tr, "position:y", end_y, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)

	if conf.get("roam", false):
		roam_nodes[office_id] = {"node": tr, "base_x": tr.position.x, "t": randf() * TAU}

func _place_node(node: Control, nx: float, ny: float, sprite_size: Vector2) -> void:
	# Prefer real control size; fallback to viewport (CanvasLayer-safe)
	var area := size
	if area.x < 2.0 or area.y < 2.0:
		area = get_viewport().get_visible_rect().size
	node.position = Vector2(
		area.x * clampf(nx, 0.0, 1.0) - sprite_size.x * 0.5,
		area.y * clampf(ny, 0.0, 1.0) - sprite_size.y * 0.5
	)

func _despawn_item(office_id: String) -> void:
	if idle_tweens.has(office_id):
		idle_tweens[office_id].kill()
		idle_tweens.erase(office_id)
	pose_textures.erase(office_id)
	pose_index.erase(office_id)
	pose_timers.erase(office_id)
	pose_fps.erase(office_id)
	roam_nodes.erase(office_id)
	if spawned_items.has(office_id):
		spawned_items[office_id].queue_free()
		spawned_items.erase(office_id)

func _sync_decor() -> void:
	var owned: Dictionary = gm.decor_owned
	var decor_defs: Array = theme_data.get("decor_items", [])
	for d in decor_defs:
		var id: String = d.get("id", "")
		if owned.get(id, false):
			if not spawned_decor.has(id):
				_spawn_decor(d)
		else:
			if spawned_decor.has(id):
				spawned_decor[id].queue_free()
				spawned_decor.erase(id)

func _spawn_decor(def: Dictionary) -> void:
	var path: String = def.get("sprite", def.get("icon", ""))
	if path == "" or not ResourceLoader.exists(path):
		return
	var tex = load(path)
	if not tex:
		return
	var tr := TextureRect.new()
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var size := Vector2(64, 64)
	tr.custom_minimum_size = size
	tr.size = size
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.z_index = mini(int(def.get("z", 1)), 20)
	var pos: Dictionary = def.get("position", {"x": 0.5, "y": 0.5})
	decor_layer.add_child(tr)
	spawned_decor[def.get("id", "")] = tr
	_place_node(tr, float(pos.get("x", 0.5)), float(pos.get("y", 0.5)), size)
	tr.modulate.a = 0.0
	tr.pivot_offset = size / 2
	tr.scale = Vector2(0.5, 0.5)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(tr, "modulate:a", 1.0, 0.3)
	tw.tween_property(tr, "scale", Vector2(1, 1), 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		for id in spawned_items:
			var conf: Dictionary = layout.get(id, {})
			var node: Control = spawned_items[id]
			var sc: float = float(conf.get("scale", 0.75))
			var sz := Vector2(96, 96) * sc
			node.size = sz
			node.custom_minimum_size = sz
			_place_node(node, float(conf.get("x", 0.5)), float(conf.get("y", 0.5)), sz)
			if roam_nodes.has(id):
				roam_nodes[id]["base_x"] = node.position.x
		var decor_defs: Array = theme_data.get("decor_items", [])
		for d in decor_defs:
			var id: String = d.get("id", "")
			if spawned_decor.has(id):
				var pos: Dictionary = d.get("position", {"x": 0.5, "y": 0.5})
				_place_node(spawned_decor[id], float(pos.get("x", 0.5)), float(pos.get("y", 0.5)), Vector2(64, 64))


# ---------- Admin / layout editing ----------

func get_layout_ids() -> Array:
	var ids: Array = []
	for id in layout.keys():
		ids.append(id)
	ids.sort()
	return ids

func get_item_layout(id: String) -> Dictionary:
	if layout.has(id):
		return layout[id].duplicate(true)
	return {}

func set_item_layout(id: String, x: float, y: float, scale: float) -> void:
	if not layout.has(id):
		layout[id] = {}
	layout[id]["x"] = clampf(x, 0.0, 1.0)
	layout[id]["y"] = clampf(y, 0.0, 1.0)
	layout[id]["scale"] = clampf(scale, 0.15, 3.0)
	# live apply
	if spawned_items.has(id):
		var conf: Dictionary = layout[id]
		var node: Control = spawned_items[id]
		var sc: float = float(conf.get("scale", 0.75))
		var sz := Vector2(96, 96) * sc
		node.size = sz
		node.custom_minimum_size = sz
		_place_node(node, float(conf.get("x", 0.5)), float(conf.get("y", 0.5)), sz)
		if roam_nodes.has(id):
			roam_nodes[id]["base_x"] = node.position.x
	# decor keyed by same id sometimes
	if spawned_decor.has(id):
		var conf2: Dictionary = layout[id]
		var node2: Control = spawned_decor[id]
		var sc2: float = float(conf2.get("scale", 0.7))
		var sz2 := Vector2(64, 64) * sc2
		node2.size = sz2
		node2.custom_minimum_size = sz2
		_place_node(node2, float(conf2.get("x", 0.5)), float(conf2.get("y", 0.5)), sz2)

func set_decor_layout(id: String, x: float, y: float, scale: float = 1.0) -> void:
	# update theme_data decor_items position + local runtime
	for d in theme_data.get("decor_items", []):
		if d.get("id", "") == id:
			d["position"] = {"x": clampf(x, 0.0, 1.0), "y": clampf(y, 0.0, 1.0)}
			d["scale"] = clampf(scale, 0.15, 3.0)
			break
	if spawned_decor.has(id):
		var node: Control = spawned_decor[id]
		var sz := Vector2(64, 64) * clampf(scale, 0.15, 3.0)
		node.size = sz
		node.custom_minimum_size = sz
		_place_node(node, x, y, sz)

func export_layout_dict() -> Dictionary:
	var out := {"office_layout": {}, "decor_positions": {}}
	for id in layout.keys():
		var c: Dictionary = layout[id]
		out["office_layout"][id] = {
			"x": float(c.get("x", 0.5)),
			"y": float(c.get("y", 0.5)),
			"scale": float(c.get("scale", 0.75))
		}
	for d in theme_data.get("decor_items", []):
		var id: String = d.get("id", "")
		var pos: Dictionary = d.get("position", {"x": 0.5, "y": 0.5})
		out["decor_positions"][id] = {
			"x": float(pos.get("x", 0.5)),
			"y": float(pos.get("y", 0.5)),
			"scale": float(d.get("scale", 1.0))
		}
	return out

func save_layout_override() -> void:
	var data := export_layout_dict()
	var path := "user://office_layout_override.json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data, "\t"))
		f.close()

func load_layout_override() -> void:
	var path := "user://office_layout_override.json"
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if not f:
		return
	var txt := f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(txt) != OK:
		return
	var data: Dictionary = json.data
	var ol: Dictionary = data.get("office_layout", {})
	for id in ol.keys():
		if not layout.has(id):
			layout[id] = {}
		layout[id]["x"] = float(ol[id].get("x", layout[id].get("x", 0.5)))
		layout[id]["y"] = float(ol[id].get("y", layout[id].get("y", 0.5)))
		layout[id]["scale"] = float(ol[id].get("scale", layout[id].get("scale", 0.75)))
	var dp: Dictionary = data.get("decor_positions", {})
	for d in theme_data.get("decor_items", []):
		var id: String = d.get("id", "")
		if dp.has(id):
			d["position"] = {"x": float(dp[id].get("x", 0.5)), "y": float(dp[id].get("y", 0.5))}
			d["scale"] = float(dp[id].get("scale", 1.0))
	_reposition_all()

func admin_show_all_items() -> void:
	# Spawn every layout item for positioning, even if not owned
	for id in layout.keys():
		if not spawned_items.has(id):
			_spawn_item(id, layout[id])
	for d in theme_data.get("decor_items", []):
		var id: String = d.get("id", "")
		if id != "" and not spawned_decor.has(id):
			_spawn_decor(d)
	_reposition_all()

func get_layout_json_text() -> String:
	return JSON.stringify(export_layout_dict(), "\t")
