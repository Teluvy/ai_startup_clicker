extends Control
class_name OfficeManager

signal tier_changed(tier_name: String)
signal layout_item_moved(item_id: String, x: float, y: float)

@onready var bg_rect: TextureRect = $BackgroundTexture
@onready var items_layer: Control = $ItemsLayer
@onready var decor_layer: Control = $DecorLayer
@onready var tier_label: Label = $TierLabel

var gm: GameManager
var theme_data: Dictionary = {}
var layout: Dictionary = {}
var backgrounds: Dictionary = {}
var current_tier: String = "garage"
var spawned_items: Dictionary = {}
var spawned_decor: Dictionary = {}
var pose_textures: Dictionary = {}
var pose_index: Dictionary = {}
var pose_timers: Dictionary = {}
var pose_fps: Dictionary = {}
var roam_nodes: Dictionary = {}
var idle_tweens: Dictionary = {}

var admin_drag_mode: bool = false
var _drag_id: String = ""
var _drag_offset: Vector2 = Vector2.ZERO
var current_room: String = "dev"
var rooms_data: Array = []
var item_room: Dictionary = {}
var manual_bg_override: String = ""
var achievement_nodes: Dictionary = {}  # id -> TextureRect
var room_decor_defs: Dictionary = {}  # room_id -> Array of decor dicts
var _admin_snapshot: Dictionary = {}  # for cancel

func _ready() -> void:
	# Design canvas is 720x1280 with stretch aspect=keep — identical on all devices
	resized.connect(_on_office_resized)
	call_deferred("_reposition_all")

func _on_office_resized() -> void:
	_reposition_all()

func setup(manager: GameManager) -> void:
	# Re-layout after first frame so size matches design resolution (720x1280)
	gm = manager
	theme_data = gm.theme_data
	layout = theme_data.get("office_layout", {})
	backgrounds = theme_data.get("backgrounds", {})
	rooms_data = theme_data.get("rooms", [])
	_rebuild_room_decor_defs()
	_build_item_room_map()
	gm.upgrades_changed.connect(_on_upgrades_changed)
	gm.decor_changed.connect(_on_decor_changed)
	load_layout_override()
	manual_bg_override = str(gm.settings.get("manual_bg", ""))
	_refresh_all()
	_sync_achievements()
	gm.achievement_unlocked.connect(_on_achievement_unlocked)
	call_deferred("_reposition_all")

func _reposition_all() -> void:
	for id in spawned_items:
		if not spawned_items.has(id):
			continue
		var conf: Dictionary = layout.get(id, {})
		var node: Control = spawned_items[id]
		if node == null:
			continue
		var sc: float = float(conf.get("scale", 0.75))
		var sz := Vector2(96, 96) * sc
		node.size = sz
		node.custom_minimum_size = sz
		_place_node(node, float(conf.get("x", 0.5)), float(conf.get("y", 0.5)), sz)
		if roam_nodes.has(id):
			roam_nodes[id]["base_x"] = node.position.x
	# IMPORTANT: positions from CURRENT ROOM decor, not global catalog
	for d in get_current_room_decor():
		var id: String = str(d.get("id", ""))
		if id == "" or not spawned_decor.has(id):
			continue
		var pos: Dictionary = d.get("position", {"x": 0.5, "y": 0.5})
		var sc2: float = float(d.get("scale", 1.0))
		var sz2 := Vector2(64, 64) * sc2
		var node2: Control = spawned_decor[id]
		if node2 == null:
			continue
		node2.size = sz2
		node2.custom_minimum_size = sz2
		node2.pivot_offset = sz2 * 0.5
		node2.scale = Vector2.ONE
		_place_node(node2, float(pos.get("x", 0.5)), float(pos.get("y", 0.5)), sz2)
	for id in achievement_nodes.keys():
		if not achievement_nodes.has(id):
			continue
		var node3: Control = achievement_nodes[id]
		if node3 == null:
			continue
		var conf3: Dictionary = layout.get(id, {})
		var pos3x := float(conf3.get("x", 0.2))
		var pos3y := float(conf3.get("y", 0.3))
		var sc3 := float(conf3.get("scale", 0.9))
		if conf3.is_empty() and gm:
			for a in gm.achievements_def:
				if str(a.get("id", "")) == id:
					var wp: Dictionary = a.get("wall_position", {"x": 0.2, "y": 0.3})
					pos3x = float(wp.get("x", 0.2))
					pos3y = float(wp.get("y", 0.3))
					sc3 = float(a.get("scale", 0.9))
					break
		var sz3 := Vector2(72, 72) * sc3
		node3.size = sz3
		node3.custom_minimum_size = sz3
		node3.pivot_offset = sz3 * 0.5
		node3.scale = Vector2.ONE
		_place_node(node3, pos3x, pos3y, sz3)
	_apply_room_visibility()

func _process(delta: float) -> void:
	for id in pose_timers.keys():
		if not spawned_items.has(id):
			continue
		pose_timers[id] += delta
		var fps: float = pose_fps.get(id, 2.0)
		var interval := 1.0 / maxf(0.5, fps)
		if pose_timers[id] >= interval:
			pose_timers[id] = 0.0
			_advance_pose(id)
	if not admin_drag_mode:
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
	_apply_room_visibility()

func _on_upgrades_changed() -> void:
	_update_tier()
	_sync_upgrade_items()
	_apply_room_visibility()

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
	if manual_bg_override != "":
		_apply_background_id(manual_bg_override)
		_update_tier_label()
		return
	if not rooms_data.is_empty() and current_room != "":
		_update_tier_label()
		return
	var new_tier := _compute_tier()
	if new_tier == current_tier and bg_rect.texture != null:
		_update_tier_label()
		return
	_apply_background_id(new_tier)
	current_tier = new_tier
	_update_tier_label()
	tier_changed.emit(new_tier)

func _apply_background_id(bg_id: String) -> void:
	var path: String = backgrounds.get(bg_id, "")
	if path == "" or not ResourceLoader.exists(path):
		return
	var tex = load(path)
	if tex and bg_rect:
		bg_rect.texture = tex
		bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg_rect.stretch_mode = TextureRect.STRETCH_SCALE

func set_manual_background(bg_id: String) -> void:
	manual_bg_override = bg_id
	if gm:
		gm.settings["manual_bg"] = bg_id
		gm.save_game()
	if bg_id == "":
		_update_tier()
	else:
		_apply_background_id(bg_id)
		_update_tier_label()

func clear_manual_background() -> void:
	set_manual_background("")

func _on_achievement_unlocked(ach_id: String, _name: String) -> void:
	_spawn_achievement(ach_id)

func _sync_achievements() -> void:
	if not gm:
		return
	for a in gm.achievements_def:
		var id: String = a.get("id", "")
		if id in gm.unlocked_achievements:
			_spawn_achievement(id)

func _spawn_achievement(ach_id: String) -> void:
	if achievement_nodes.has(ach_id):
		return
	var data := {}
	for a in gm.achievements_def:
		if a.get("id", "") == ach_id:
			data = a
			break
	if data.is_empty():
		return
	var path: String = str(data.get("sprite", ""))
	var tr := TextureRect.new()
	if path != "" and ResourceLoader.exists(path):
		tr.texture = load(path)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var sc: float = float(data.get("scale", 0.9))
	var sz := Vector2(72, 72) * sc
	tr.custom_minimum_size = sz
	tr.size = sz
	tr.mouse_filter = Control.MOUSE_FILTER_STOP if admin_drag_mode else Control.MOUSE_FILTER_IGNORE
	tr.z_index = 8
	tr.set_meta("office_id", ach_id)
	tr.set_meta("is_achievement", true)
	tr.gui_input.connect(_on_item_gui_input.bind(ach_id, false))  # handled via is_achievement meta
	# Prefer saved layout override, then wall_position from theme
	var pos: Dictionary = data.get("wall_position", {"x": 0.2, "y": 0.3})
	if layout.has(ach_id):
		pos = {"x": layout[ach_id].get("x", pos.get("x", 0.2)), "y": layout[ach_id].get("y", pos.get("y", 0.3))}
		sc = float(layout[ach_id].get("scale", sc))
		sz = Vector2(72, 72) * sc
		tr.custom_minimum_size = sz
		tr.size = sz
	items_layer.add_child(tr)
	achievement_nodes[ach_id] = tr
	_place_node(tr, float(pos.get("x", 0.2)), float(pos.get("y", 0.3)), sz)
	tr.modulate.a = 0.0
	tr.pivot_offset = sz * 0.5
	tr.scale = Vector2(0.3, 0.3)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(tr, "modulate:a", 1.0, 0.4)
	tw.tween_property(tr, "scale", Vector2(1, 1), 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)

func _update_tier_label() -> void:
	if not tier_label:
		return
	if not rooms_data.is_empty():
		for r in rooms_data:
			if r.get("id", "") == current_room:
				tier_label.text = str(r.get("name", current_room))
				return
	var names := {
		"garage": "🏠 Гараж", "coworking": "🏢 Коворкинг",
		"office": "🏙️ Свой офис", "skyscraper": "🌆 Небоскрёб"
	}
	tier_label.text = names.get(current_tier, current_tier)

func _sync_upgrade_items() -> void:
	if admin_drag_mode:
		return
	for u in gm.upgrades_def:
		var office_id = u.get("office_item", "")
		if typeof(office_id) == TYPE_DICTIONARY:
			office_id = str(office_id.get("id", u.get("id", "") + "_char"))
		if office_id == null or str(office_id) == "":
			continue
		office_id = str(office_id)
		var level: int = gm.get_upgrade_level(u.get("id", ""))
		if level > 0:
			if not spawned_items.has(office_id):
				_spawn_item(office_id, layout.get(office_id, {"icon": u.get("icon", ""), "x": 0.5, "y": 0.5, "scale": 0.8}))
		else:
			if spawned_items.has(office_id):
				_despawn_item(office_id)

func _load_poses(conf: Dictionary) -> Array:
	var result: Array = []
	for p in conf.get("poses", []):
		if typeof(p) == TYPE_STRING and ResourceLoader.exists(p):
			var t = load(p)
			if t:
				result.append(t)
	if result.is_empty():
		var icon_path: String = conf.get("icon", "")
		if icon_path != "" and ResourceLoader.exists(icon_path):
			var t2 = load(icon_path)
			if t2:
				result.append(t2)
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
	var sz := Vector2(96, 96) * sc
	tr.custom_minimum_size = sz
	tr.size = sz
	tr.mouse_filter = Control.MOUSE_FILTER_STOP if admin_drag_mode else Control.MOUSE_FILTER_IGNORE
	tr.z_index = mini(int(conf.get("z", 0)), 20)
	tr.set_meta("office_id", office_id)
	tr.set_meta("is_decor", false)
	tr.gui_input.connect(_on_item_gui_input.bind(office_id, false))
	items_layer.add_child(tr)
	spawned_items[office_id] = tr
	pose_textures[office_id] = frames
	pose_index[office_id] = 0
	pose_timers[office_id] = randf() * 0.4
	pose_fps[office_id] = float(conf.get("pose_fps", 2.0))
	_place_node(tr, float(conf.get("x", 0.5)), float(conf.get("y", 0.5)), sz)
	tr.modulate.a = 0.0
	var end_y := tr.position.y
	tr.position.y += 36
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(tr, "modulate:a", 1.0, 0.3)
	tw.tween_property(tr, "position:y", end_y, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	if conf.get("roam", false) and not admin_drag_mode:
		roam_nodes[office_id] = {"node": tr, "base_x": tr.position.x, "t": randf() * TAU}

func _layout_area_size() -> Vector2:
	var area := size
	if area.x < 2.0 or area.y < 2.0:
		area = get_viewport().get_visible_rect().size
	return area

func _place_node(node: Control, nx: float, ny: float, sprite_size: Vector2) -> void:
	var area := _layout_area_size()
	nx = clampf(nx, 0.0, 1.0)
	ny = clampf(ny, 0.0, 1.0)
	if sprite_size.x > 0.0 and sprite_size.y > 0.0:
		node.size = sprite_size
		node.custom_minimum_size = sprite_size
		node.pivot_offset = sprite_size * 0.5
	node.scale = Vector2.ONE
	# local top-left so that center sits at normalized (nx, ny)
	node.position = Vector2(area.x * nx - sprite_size.x * 0.5, area.y * ny - sprite_size.y * 0.5)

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

func _rebuild_room_decor_defs() -> void:
	room_decor_defs.clear()
	for room in rooms_data:
		var rid: String = room.get("id", "dev")
		var local: Array = room.get("decor_items", [])
		if local.is_empty():
			# fallback: global catalog
			local = theme_data.get("decor_items", [])
		room_decor_defs[rid] = local

func get_current_room_decor() -> Array:
	return room_decor_defs.get(current_room, theme_data.get("decor_items", []))

func _sync_decor() -> void:
	if admin_drag_mode:
		return
	var owned: Dictionary = gm.decor_owned
	var wanted: Dictionary = {}
	for d in get_current_room_decor():
		var id: String = d.get("id", "")
		if id == "":
			continue
		if owned.get(id, false):
			wanted[id] = d
	# despawn not in this room / not owned
	for id in spawned_decor.keys():
		if not wanted.has(id):
			spawned_decor[id].queue_free()
			spawned_decor.erase(id)
	for id in wanted.keys():
		if not spawned_decor.has(id):
			_spawn_decor(wanted[id])
		else:
			# refresh position for this room
			var def: Dictionary = wanted[id]
			var pos: Dictionary = def.get("position", {"x": 0.5, "y": 0.5})
			var sc: float = float(def.get("scale", 1.0))
			var node: Control = spawned_decor[id]
			var sz := Vector2(64, 64) * sc
			node.size = sz
			node.custom_minimum_size = sz
			_place_node(node, float(pos.get("x", 0.5)), float(pos.get("y", 0.5)), sz)

func _spawn_decor(def: Dictionary) -> void:
	var decor_id: String = str(def.get("id", ""))
	if decor_id == "":
		return
	# Replace existing node for this id (avoid duplicates / stuck state)
	if spawned_decor.has(decor_id):
		var oldn: Control = spawned_decor[decor_id]
		spawned_decor.erase(decor_id)
		if is_instance_valid(oldn):
			oldn.queue_free()
	var path: String = str(def.get("sprite", def.get("icon", "")))
	var tex = null
	if path != "" and ResourceLoader.exists(path):
		tex = load(path)
	var tr := TextureRect.new()
	if tex:
		tr.texture = tex
	else:
		# Placeholder so item remains editable in admin even if sprite missing
		var placeholder := PlaceholderTexture2D.new()
		placeholder.size = Vector2(64, 64)
		tr.texture = placeholder
		tr.modulate = Color(0.55, 0.85, 0.55, 1.0)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var sc: float = float(def.get("scale", 1.0))
	var sz := Vector2(64, 64) * sc
	tr.custom_minimum_size = sz
	tr.size = sz
	tr.mouse_filter = Control.MOUSE_FILTER_STOP if admin_drag_mode else Control.MOUSE_FILTER_IGNORE
	tr.z_index = mini(int(def.get("z", 1)), 20)
	tr.set_meta("office_id", decor_id)
	tr.set_meta("is_decor", true)
	tr.gui_input.connect(_on_item_gui_input.bind(decor_id, true))
	if decor_layer:
		decor_layer.add_child(tr)
	else:
		add_child(tr)
	spawned_decor[decor_id] = tr
	var pos: Dictionary = def.get("position", {"x": 0.5, "y": 0.5})
	tr.pivot_offset = sz * 0.5
	tr.scale = Vector2.ONE
	_place_node(tr, float(pos.get("x", 0.5)), float(pos.get("y", 0.5)), sz)
	if admin_drag_mode:
		tr.modulate = Color(1.2, 1.15, 0.9, 1.0)
	else:
		tr.modulate.a = 0.0
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(tr, "modulate:a", 1.0, 0.3)
		tw.tween_property(tr, "scale", Vector2(1, 1), 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_reposition_all()

# ---------- Admin / layout ----------

func get_layout_ids() -> Array:
	var ids: Array = []
	for id in layout.keys():
		ids.append(id)
	ids.sort()
	return ids

func get_item_layout(id: String) -> Dictionary:
	return layout.get(id, {}).duplicate(true)

func set_item_layout(id: String, x: float, y: float, scale: float) -> void:
	if not layout.has(id):
		layout[id] = {}
	layout[id]["x"] = clampf(x, 0.0, 1.0)
	layout[id]["y"] = clampf(y, 0.0, 1.0)
	layout[id]["scale"] = clampf(scale, 0.15, 6.0)
	if spawned_items.has(id):
		var conf: Dictionary = layout[id]
		var node: Control = spawned_items[id]
		var sc: float = float(conf.get("scale", 0.75))
		var sz := Vector2(96, 96) * sc
		node.size = sz
		node.custom_minimum_size = sz
		_place_node(node, float(conf["x"]), float(conf["y"]), sz)
		if roam_nodes.has(id):
			roam_nodes[id]["base_x"] = node.position.x
	elif achievement_nodes.has(id):
		var conf2: Dictionary = layout[id]
		var node2: Control = achievement_nodes[id]
		var sc2: float = float(conf2.get("scale", 0.9))
		var sz2 := Vector2(72, 72) * sc2
		node2.size = sz2
		node2.custom_minimum_size = sz2
		_place_node(node2, float(conf2["x"]), float(conf2["y"]), sz2)
	layout_item_moved.emit(id, float(layout[id]["x"]), float(layout[id]["y"]))

func set_decor_layout(id: String, x: float, y: float, scale: float = 1.0) -> void:
	x = clampf(x, 0.0, 1.0)
	y = clampf(y, 0.0, 1.0)
	scale = clampf(scale, 0.15, 6.0)
	# Update current room decor entry
	var updated := false
	for room in rooms_data:
		if room.get("id", "") != current_room:
			continue
		var arr: Array = room.get("decor_items", [])
		for d in arr:
			if str(d.get("id", "")) == id:
				d["position"] = {"x": x, "y": y}
				d["scale"] = scale
				updated = true
				break
		if not updated:
			var base := {}
			for g in theme_data.get("decor_items", []):
				if str(g.get("id", "")) == id:
					base = g.duplicate(true)
					break
			if base.is_empty():
				base = {"id": id, "name": id, "sprite": "", "icon": ""}
			base["position"] = {"x": x, "y": y}
			base["scale"] = scale
			arr.append(base)
			room["decor_items"] = arr
			updated = true
		break
	# Keep global catalog in sync so _reposition_all / export never fight room data
	for g in theme_data.get("decor_items", []):
		if str(g.get("id", "")) == id:
			g["position"] = {"x": x, "y": y}
			g["scale"] = scale
			break
	_rebuild_room_decor_defs()
	theme_data["rooms"] = rooms_data
	theme_data["catalog_version"] = int(theme_data.get("catalog_version", 2))
	if spawned_decor.has(id):
		var node: Control = spawned_decor[id]
		var sz := Vector2(64, 64) * scale
		node.size = sz
		node.custom_minimum_size = sz
		node.pivot_offset = sz * 0.5
		node.scale = Vector2.ONE
		_place_node(node, x, y, sz)
	layout_item_moved.emit(id, x, y)

func export_layout_dict() -> Dictionary:
	var out := {"office_layout": {}, "room_decor": {}, "decor_positions": {}}
	for id in layout.keys():
		var c: Dictionary = layout[id]
		out["office_layout"][id] = {
			"x": float(c.get("x", 0.5)),
			"y": float(c.get("y", 0.5)),
			"scale": float(c.get("scale", 0.75))
		}
	for room in rooms_data:
		var rid: String = room.get("id", "")
		out["room_decor"][rid] = []
		for d in room.get("decor_items", []):
			var pos: Dictionary = d.get("position", {"x": 0.5, "y": 0.5})
			out["room_decor"][rid].append({
				"id": d.get("id", ""),
				"x": float(pos.get("x", 0.5)),
				"y": float(pos.get("y", 0.5)),
				"scale": float(d.get("scale", 1.0))
			})
	for d in theme_data.get("decor_items", []):
		var id: String = d.get("id", "")
		var pos2: Dictionary = d.get("position", {"x": 0.5, "y": 0.5})
		out["decor_positions"][id] = {
			"x": float(pos2.get("x", 0.5)),
			"y": float(pos2.get("y", 0.5)),
			"scale": float(d.get("scale", 1.0))
		}
	return out

func begin_admin_session() -> void:
	_admin_snapshot = {
		"office_layout": layout.duplicate(true),
		"rooms": rooms_data.duplicate(true),
		"achievements": gm.achievements_def.duplicate(true) if gm else []
	}

func cancel_admin_session() -> void:
	if _admin_snapshot.is_empty():
		return
	layout = _admin_snapshot.get("office_layout", layout).duplicate(true)
	rooms_data = _admin_snapshot.get("rooms", rooms_data).duplicate(true)
	if gm:
		gm.achievements_def = _admin_snapshot.get("achievements", gm.achievements_def).duplicate(true)
		theme_data["rooms"] = rooms_data
		theme_data["office_layout"] = layout
		gm.theme_data = theme_data
	_rebuild_room_decor_defs()
	_admin_snapshot.clear()
	for id in spawned_decor.keys():
		spawned_decor[id].queue_free()
	spawned_decor.clear()
	_sync_upgrade_items()
	_sync_decor()
	_reposition_all()

func save_layout_override() -> Dictionary:
	return save_theme_to_disk()

func save_theme_to_disk() -> Dictionary:
	var ol: Dictionary = theme_data.get("office_layout", {})
	for id in layout.keys():
		if not ol.has(id):
			ol[id] = layout[id].duplicate(true)
		else:
			ol[id]["x"] = layout[id].get("x", 0.5)
			ol[id]["y"] = layout[id].get("y", 0.5)
			ol[id]["scale"] = layout[id].get("scale", 0.75)
	theme_data["office_layout"] = ol
	theme_data["rooms"] = rooms_data
	if gm:
		theme_data["achievements"] = gm.achievements_def
		gm.theme_data = theme_data
	var text := JSON.stringify(theme_data, "\t")
	var ok_any := false
	var notes: Array = []
	var user_path := "user://theme_config.json"
	var f := FileAccess.open(user_path, FileAccess.WRITE)
	if f:
		f.store_string(text)
		f.close()
		ok_any = true
		notes.append("user://")
	else:
		notes.append("user:// fail")
	var res_path: String = gm.theme_path if gm else "res://themes/ai_startup/theme_config.json"
	var f2 := FileAccess.open(res_path, FileAccess.WRITE)
	if f2:
		f2.store_string(text)
		f2.close()
		ok_any = true
		notes.append("res://")
	var f3 := FileAccess.open("user://office_layout_override.json", FileAccess.WRITE)
	if f3:
		f3.store_string(JSON.stringify(export_layout_dict(), "\t"))
		f3.close()
	_admin_snapshot.clear()
	if ok_any:
		return {"ok": true, "msg": "Сохранено ✓ (" + ", ".join(notes) + ")"}
	return {"ok": false, "msg": "Не удалось записать файлы темы"}

func load_layout_override() -> void:
	# Layout-only merge from user://. Catalog (decor list) always stays from res:// theme already in theme_data.
	var theme_user := "user://theme_config.json"
	if FileAccess.file_exists(theme_user):
		var f0 := FileAccess.open(theme_user, FileAccess.READ)
		if f0:
			var txt0 := f0.get_as_text()
			f0.close()
			var j0 := JSON.new()
			if j0.parse(txt0) == OK and typeof(j0.data) == TYPE_DICTIONARY:
				var td: Dictionary = j0.data
				if td.has("office_layout") and typeof(td["office_layout"]) == TYPE_DICTIONARY:
					for id in td["office_layout"].keys():
						layout[id] = td["office_layout"][id]
					theme_data["office_layout"] = layout.duplicate(true)
				# Merge positions into existing room decor by id (keep packaged item list)
				if td.has("rooms") and typeof(td["rooms"]) == TYPE_ARRAY:
					for br in rooms_data:
						var rid: String = str(br.get("id", ""))
						var user_room := {}
						for ur in td["rooms"]:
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
					theme_data["rooms"] = rooms_data
					_rebuild_room_decor_defs()
				if td.has("achievements") and gm and typeof(td["achievements"]) == TYPE_ARRAY:
					var by_id := {}
					for a in td["achievements"]:
						by_id[str(a.get("id", ""))] = a
					for a2 in gm.achievements_def:
						var aid: String = str(a2.get("id", ""))
						if by_id.has(aid):
							var ua: Dictionary = by_id[aid]
							if ua.has("wall_position"):
								a2["wall_position"] = ua["wall_position"]
							if ua.has("scale"):
								a2["scale"] = ua["scale"]
					theme_data["achievements"] = gm.achievements_def
				if gm:
					gm.theme_data = theme_data
				# do not return early — still allow office_layout_override.json below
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
	for id in data.get("office_layout", {}).keys():
		if not layout.has(id):
			layout[id] = {}
		var o: Dictionary = data["office_layout"][id]
		layout[id]["x"] = float(o.get("x", 0.5))
		layout[id]["y"] = float(o.get("y", 0.5))
		layout[id]["scale"] = float(o.get("scale", 0.75))
	# per-room decor from override
	var rd: Dictionary = data.get("room_decor", {})
	for room in rooms_data:
		var rid: String = room.get("id", "")
		if not rd.has(rid):
			continue
		var arr: Array = room.get("decor_items", [])
		for entry in rd[rid]:
			var eid: String = entry.get("id", "")
			var found := false
			for d in arr:
				if d.get("id", "") == eid:
					d["position"] = {"x": float(entry.get("x", 0.5)), "y": float(entry.get("y", 0.5))}
					d["scale"] = float(entry.get("scale", 1.0))
					found = true
					break
		room["decor_items"] = arr
	_rebuild_room_decor_defs()
	var dp: Dictionary = data.get("decor_positions", {})
	for d in theme_data.get("decor_items", []):
		var id: String = d.get("id", "")
		if dp.has(id):
			d["position"] = {"x": float(dp[id].get("x", 0.5)), "y": float(dp[id].get("y", 0.5))}
			d["scale"] = float(dp[id].get("scale", 1.0))


func _is_office_character_id(id: String) -> bool:
	# layout can also hold achievement positions (ach_*) — never treat as characters
	if str(id).begins_with("ach_"):
		return false
	if achievement_nodes.has(id):
		return false
	if gm:
		for a in gm.achievements_def:
			if str(a.get("id", "")) == id:
				return false
	return true

func admin_show_all_items() -> void:
	# Characters: only current room (skip achievement keys stored in layout)
	for id in layout.keys():
		if not _is_office_character_id(str(id)):
			continue
		var conf: Dictionary = layout[id] if typeof(layout[id]) == TYPE_DICTIONARY else {}
		var room := str(item_room.get(id, conf.get("room", "dev")))
		if room != current_room:
			if spawned_items.has(id):
				spawned_items[id].visible = false
			continue
		if not spawned_items.has(id):
			_spawn_item(id, conf)
		if spawned_items.has(id):
			spawned_items[id].visible = true
	for id in spawned_items.keys():
		var room2 := str(item_room.get(id, "dev"))
		if spawned_items.has(id):
			spawned_items[id].visible = (room2 == current_room)
	# Decor: full list for current room (ignore owned in editor)
	var old_ids: Array = spawned_decor.keys()
	for id in old_ids:
		var n: Control = spawned_decor.get(id)
		if n and is_instance_valid(n):
			n.queue_free()
	spawned_decor.clear()
	for d in get_current_room_decor():
		var did: String = str(d.get("id", ""))
		if did == "":
			continue
		_spawn_decor(d)
		if spawned_decor.has(did):
			var dn: Control = spawned_decor[did]
			dn.visible = true
			dn.mouse_filter = Control.MOUSE_FILTER_STOP
			dn.modulate = Color(1.2, 1.15, 0.9, 1.0)
			dn.scale = Vector2.ONE
	_apply_achievement_visibility()
	_reposition_all()
	_apply_room_visibility()
	# Re-apply drag interactivity after reposition
	for id2 in spawned_decor.keys():
		if spawned_decor.has(id2) and spawned_decor[id2]:
			spawned_decor[id2].mouse_filter = Control.MOUSE_FILTER_STOP
			spawned_decor[id2].visible = true

func get_layout_json_text() -> String:
	return JSON.stringify(export_layout_dict(), "\t")

func set_admin_drag_mode(enabled: bool) -> void:
	admin_drag_mode = enabled
	_drag_id = ""
	if enabled:
		roam_nodes.clear()
		admin_show_all_items()
		# Enable drag only on currently visible character/decor nodes
		for id in spawned_items.keys():
			if not spawned_items.has(id):
				continue
			var n: Control = spawned_items[id]
			if n == null:
				continue
			var on := bool(n.visible)
			n.mouse_filter = Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE
			n.modulate = Color(1.2, 1.15, 0.9, 1.0) if on else Color(1, 1, 1, 1)
		for id in spawned_decor.keys():
			if not spawned_decor.has(id):
				continue
			var n2: Control = spawned_decor[id]
			if n2 == null:
				continue
			n2.mouse_filter = Control.MOUSE_FILTER_STOP
			n2.modulate = Color(1.2, 1.15, 0.9, 1.0)
		_apply_achievement_visibility()
	else:
		for id in spawned_items:
			spawned_items[id].mouse_filter = Control.MOUSE_FILTER_IGNORE
			spawned_items[id].modulate = Color(1, 1, 1, 1)
		for id in spawned_decor:
			spawned_decor[id].mouse_filter = Control.MOUSE_FILTER_IGNORE
			spawned_decor[id].modulate = Color(1, 1, 1, 1)
		for id in achievement_nodes:
			achievement_nodes[id].mouse_filter = Control.MOUSE_FILTER_IGNORE
			achievement_nodes[id].modulate = Color(1, 1, 1, 1)
		_sync_upgrade_items()
		_sync_decor()
		_apply_room_visibility()

func _on_item_gui_input(event: InputEvent, item_id: String, is_decor: bool) -> void:
	if not admin_drag_mode:
		return
	var node: Control = _resolve_node(item_id)
	if not node:
		return
	var is_ach: bool = node.get_meta("is_achievement", false)
	# IMPORTANT: do NOT mix ScreenTouch local coords with node.position — that snaps to (0,0).
	# Use mouse events (emulated from touch on mobile) + event.relative / event.global_position.
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			_drag_id = item_id
			node.scale = Vector2.ONE
			# Grab offset from the event itself (reliable on mobile), not get_global_mouse_position()
			_drag_offset = mb.global_position - node.global_position
			node.z_index = 50
		else:
			if _drag_id == item_id:
				node.z_index = 8 if is_ach else mini(int((layout.get(item_id, {}) if not is_decor else {}).get("z", 5)), 20)
				_commit_drag(item_id, is_decor)
				_drag_id = ""
		accept_event()
	elif event is InputEventMouseMotion and _drag_id == item_id:
		var mm := event as InputEventMouseMotion
		# Prefer relative delta — stable across parents/scales/safe-areas
		if mm.relative.length_squared() > 0.0:
			node.global_position += mm.relative
		else:
			node.global_position = mm.global_position - _drag_offset
		accept_event()
	# Raw touch only if mouse emulation did not deliver (still convert to global)
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		# In _gui_input, st.position is LOCAL to this Control (the sprite)
		var touch_global: Vector2 = node.global_position + st.position
		if st.pressed:
			_drag_id = item_id
			node.scale = Vector2.ONE
			_drag_offset = touch_global - node.global_position  # == st.position, grab point
			node.z_index = 50
		else:
			if _drag_id == item_id:
				node.z_index = 8 if is_ach else 5
				_commit_drag(item_id, is_decor)
				_drag_id = ""
		accept_event()
	elif event is InputEventScreenDrag and _drag_id == item_id:
		var sd := event as InputEventScreenDrag
		# relative is the correct field for ScreenDrag
		if sd.relative.length_squared() > 0.0:
			node.global_position += sd.relative
		else:
			var touch_global2: Vector2 = node.global_position + sd.position
			node.global_position = touch_global2 - _drag_offset
		accept_event()

func _resolve_node(item_id: String) -> Control:
	if spawned_items.has(item_id):
		return spawned_items[item_id]
	if spawned_decor.has(item_id):
		return spawned_decor[item_id]
	if achievement_nodes.has(item_id):
		return achievement_nodes[item_id]
	return null

func _commit_drag(item_id: String, is_decor: bool) -> void:
	var node: Control = _resolve_node(item_id)
	if not node:
		return
	node.scale = Vector2.ONE
	var area := _layout_area_size() if has_method("_layout_area_size") else size
	if area.x < 2.0 or area.y < 2.0:
		area = _layout_area_size()
	var sz: Vector2 = node.size
	if sz.x < 1.0 or sz.y < 1.0:
		sz = node.custom_minimum_size
	var center := node.position + sz * 0.5
	var nx := clampf(center.x / maxf(area.x, 1.0), 0.0, 1.0)
	var ny := clampf(center.y / maxf(area.y, 1.0), 0.0, 1.0)
	var is_ach: bool = node.get_meta("is_achievement", false)
	if is_ach:
		var sc := float(layout.get(item_id, {}).get("scale", 0.9))
		set_item_layout(item_id, nx, ny, sc)
		# also mirror into achievements_def wall_position
		for a in gm.achievements_def:
			if a.get("id", "") == item_id:
				a["wall_position"] = {"x": nx, "y": ny}
				a["scale"] = sc
				break
	elif is_decor:
		var sc2 := 1.0
		for d in get_current_room_decor():
			if str(d.get("id", "")) == item_id:
				sc2 = float(d.get("scale", 1.0))
				break
		# Prefer actual node size if already scaled by admin
		if node.size.x > 1.0:
			sc2 = node.size.x / 64.0
		set_decor_layout(item_id, nx, ny, sc2)
	else:
		var sc3 := float(layout.get(item_id, {}).get("scale", 0.75))
		set_item_layout(item_id, nx, ny, sc3)
	var tw := create_tween()
	tw.tween_property(node, "modulate", Color(0.5, 1.0, 0.55, 1.0), 0.08)
	tw.tween_property(node, "modulate", Color(1.2, 1.15, 0.9, 1.0), 0.2)

func _build_item_room_map() -> void:
	item_room.clear()
	for id in layout.keys():
		if layout[id].has("room"):
			item_room[id] = str(layout[id]["room"])
	var defaults := {
		"junior_char": "dev", "middle_char": "dev", "senior_char": "dev",
		"claude_char": "dev", "keyboard_item": "dev", "coffee_item": "dev", "ide_item": "dev",
		"devops_char": "infra", "qa_char": "infra", "ai_robot": "infra",
		"pm_char": "management", "teamlead_char": "management", "cto_char": "management"
	}
	for k in defaults:
		if not item_room.has(k):
			item_room[k] = defaults[k]
	for room in rooms_data:
		var rid: String = room.get("id", "dev")
		for slot in room.get("slots", []):
			for uid in slot.get("allowed_upgrades", []):
				for u in theme_data.get("upgrades", []):
					if u.get("id", "") == uid:
						var oid = u.get("office_item", "")
						if typeof(oid) == TYPE_DICTIONARY:
							oid = str(oid.get("id", ""))
						oid = str(oid)
						if oid != "":
							item_room[oid] = rid

func switch_room(room_id: String) -> void:
	current_room = room_id
	for room in rooms_data:
		if room.get("id", "") == room_id:
			var bg: String = str(room.get("background", ""))
			if bg != "" and ResourceLoader.exists(bg):
				var tex = load(bg)
				if tex and bg_rect:
					bg_rect.texture = tex
					bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
					bg_rect.stretch_mode = TextureRect.STRETCH_SCALE
			break
	_update_tier_label()
	# Clear decor and respawn for this room
	for id in spawned_decor.keys():
		spawned_decor[id].queue_free()
	spawned_decor.clear()
	if not admin_drag_mode:
		_sync_decor()
	else:
		admin_show_all_items()
	_apply_room_visibility()

func _apply_room_visibility() -> void:
	for id in spawned_items:
		var room := str(item_room.get(id, "dev"))
		spawned_items[id].visible = (room == current_room)
	for id in spawned_decor:
		spawned_decor[id].visible = true
	_apply_achievement_visibility()

func _apply_achievement_visibility() -> void:
	var show_ach := (current_room == "management")
	for id in achievement_nodes:
		var n: Control = achievement_nodes[id]
		n.visible = show_ach
		if admin_drag_mode and show_ach:
			n.mouse_filter = Control.MOUSE_FILTER_STOP
			n.modulate = Color(1.2, 1.15, 0.9, 1.0)
		elif not admin_drag_mode:
			n.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if show_ach:
				n.modulate = Color(1, 1, 1, 1)

func get_rooms() -> Array:
	return rooms_data
