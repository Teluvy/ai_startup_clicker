extends Label

func setup(txt: String) -> void:
	text = txt
	add_theme_font_size_override("font_size", 22)
	add_theme_color_override("font_color", Color(1.0, 0.84, 0.0))
	# black outline via shadow for readability
	add_theme_color_override("font_shadow_color", Color(0, 0, 0, 1))
	add_theme_constant_override("shadow_offset_x", 2)
	add_theme_constant_override("shadow_offset_y", 2)
	modulate = Color(1, 1, 1, 1)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "position:y", position.y - 90, 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(self, "position:x", position.x + randf_range(-20, 20), 0.9)
	tw.tween_property(self, "modulate:a", 0.0, 0.9).set_delay(0.25)
	tw.tween_property(self, "scale", Vector2(1.2, 1.2), 0.15)
	tw.chain().tween_callback(queue_free)
