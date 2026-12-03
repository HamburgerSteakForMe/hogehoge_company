class_name TileView
extends Control

var tile_id: int = 0
var value: int = 2
var fever_level: int = 0
var _flash: float = 0.0
var _shimmer_time: float = 0.0
var _shimmer_accum: float = 0.0
var _font: Font
var _glow_sb := StyleBoxFlat.new()
var _card_sb := StyleBoxFlat.new()
var _gloss_sb := StyleBoxFlat.new()

# Cached text layout (computed once in setup() instead of every _draw())
var _cached_label: String = ""
var _cached_fsize: int = 46
var _cached_text_pos: Vector2 = Vector2.ZERO

const PALETTE := {
	2:    {"bg": Color(0.14, 0.24, 0.44), "border": Color(0.32, 0.68, 1.00), "text": Color(0.95, 0.98, 1.00)},
	4:    {"bg": Color(0.08, 0.36, 0.46), "border": Color(0.12, 0.92, 0.96), "text": Color(0.96, 1.00, 1.00)},
	8:    {"bg": Color(0.54, 0.24, 0.08), "border": Color(1.00, 0.62, 0.16), "text": Color(1.00, 0.98, 0.92)},
	16:   {"bg": Color(0.66, 0.18, 0.12), "border": Color(1.00, 0.42, 0.24), "text": Color(1.00, 0.97, 0.94)},
	32:   {"bg": Color(0.68, 0.10, 0.32), "border": Color(1.00, 0.24, 0.56), "text": Color(1.00, 0.96, 0.98)},
	64:   {"bg": Color(0.56, 0.10, 0.64), "border": Color(0.96, 0.32, 1.00), "text": Color(1.00, 0.96, 1.00)},
	128:  {"bg": Color(0.66, 0.48, 0.04), "border": Color(1.00, 0.88, 0.22), "text": Color(1.00, 1.00, 0.92)},
	256:  {"bg": Color(0.74, 0.54, 0.02), "border": Color(1.00, 0.95, 0.34), "text": Color(1.00, 1.00, 0.95)},
	512:  {"bg": Color(0.08, 0.56, 0.34), "border": Color(0.28, 1.00, 0.64), "text": Color(0.96, 1.00, 0.98)},
	1024: {"bg": Color(0.34, 0.14, 0.82), "border": Color(0.68, 0.44, 1.00), "text": Color(1.00, 1.00, 1.00)},
	2048: {"bg": Color(0.86, 0.64, 0.06), "border": Color(1.00, 1.00, 0.65), "text": Color(1.00, 1.00, 1.00)},
}


static func get_accent_color(val: int) -> Color:
	if PALETTE.has(val):
		return PALETTE[val]["border"]
	return Color(1.0, 0.85, 0.2, 1.0)


func setup(p_id: int, p_value: int, tile_size: float) -> void:
	tile_id = p_id
	value = p_value
	custom_minimum_size = Vector2(tile_size, tile_size)
	size = Vector2(tile_size, tile_size)
	pivot_offset = Vector2(tile_size * 0.5, tile_size * 0.5)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font

	# Pre-configure StyleBox geometry once (lower corner_detail = half triangles, same crisp look)
	_glow_sb.corner_detail = 4
	_glow_sb.set_corner_radius_all(18)

	_card_sb.corner_detail = 4
	_card_sb.set_border_width_all(3 if value < 128 else 4)
	_card_sb.set_corner_radius_all(14)

	_gloss_sb.corner_detail = 4
	_gloss_sb.bg_color = Color(1.0, 1.0, 1.0, 0.14)
	_gloss_sb.set_corner_radius_all(10)

	# Cache text metrics once
	_cached_label = str(value)
	_cached_fsize = 46
	if _cached_label.length() == 3:
		_cached_fsize = 38
	elif _cached_label.length() == 4:
		_cached_fsize = 31
	elif _cached_label.length() >= 5:
		_cached_fsize = 25

	if _font != null:
		var text_sz := _font.get_string_size(_cached_label, HORIZONTAL_ALIGNMENT_LEFT, -1, _cached_fsize)
		var ascent := _font.get_ascent(_cached_fsize)
		var descent := _font.get_descent(_cached_fsize)
		_cached_text_pos = Vector2(
			(tile_size - text_sz.x) * 0.5,
			(tile_size + ascent - descent) * 0.5
		)

	queue_redraw()


func animate_spawn() -> void:
	scale = Vector2(0.18, 0.18)
	modulate.a = 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "scale", Vector2(1.0, 1.0), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "modulate:a", 1.0, 0.08)


func animate_move(target_pos: Vector2, dur: float = 0.085) -> void:
	var tw := create_tween()
	tw.tween_property(self, "position", target_pos, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func animate_merge_pop(lv: int) -> void:
	fever_level = lv
	_flash = 0.85
	var peak := 1.18 + minf(0.14, float(lv) * 0.025)
	scale = Vector2(peak, peak)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector2(1.0, 1.0), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	var dirty := false
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 5.2)
		dirty = true
	# Only shimmer when holographic border is actually visible, throttled to ~20 Hz
	if value >= 2048 or fever_level >= 5:
		_shimmer_time += delta * (2.5 + float(fever_level) * 0.6)
		_shimmer_accum += delta
		if _shimmer_accum >= 0.05:
			_shimmer_accum = 0.0
			dirty = true
	if dirty:
		queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var entry: Dictionary = PALETTE.get(value, {"bg": Color(0.85, 0.2, 0.7), "border": Color(1.0, 0.9, 0.3), "text": Color(1, 1, 1)})
	var bg: Color = entry["bg"]
	var border: Color = entry["border"]
	var text_col: Color = entry["text"]

	# Holographic rainbow border for 2048+ or OVERDRIVE!
	if value >= 2048 or fever_level >= 5:
		var hue := fmod(_shimmer_time * 0.25 + float(tile_id) * 0.07, 1.0)
		border = Color.from_hsv(hue, 0.82, 1.0)

	# Soft outer neon glow for >= 16 or Fever >= 2
	if value >= 16 or fever_level >= 2:
		_glow_sb.bg_color = Color(border.r, border.g, border.b, 0.18 + float(fever_level) * 0.022)
		draw_style_box(_glow_sb, rect.grow(4.0))

	# Main tile card
	_card_sb.bg_color = bg.lerp(Color(1, 1, 1, 1), _flash * 0.55)
	_card_sb.border_color = border.lerp(Color(1, 1, 1, 1), _flash * 0.7)
	draw_style_box(_card_sb, rect)

	# Sleek top glossy highlight strip
	draw_style_box(_gloss_sb, Rect2(8.0, 6.0, size.x - 16.0, size.y * 0.28))

	# Crisp centered value text with fast drop shadow (no expensive FreeType outline rasterization)
	if _font != null:
		draw_string(_font, _cached_text_pos + Vector2(2.0, 2.5), _cached_label, HORIZONTAL_ALIGNMENT_LEFT, -1, _cached_fsize, Color(0.03, 0.01, 0.08, 0.85))
		draw_string(_font, _cached_text_pos, _cached_label, HORIZONTAL_ALIGNMENT_LEFT, -1, _cached_fsize, text_col)
