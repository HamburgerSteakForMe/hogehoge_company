class_name HitEffect
extends Node2D

var effect_type: String = "impact"
var effect_color: Color = Color.WHITE
var target_offset: Vector2 = Vector2.ZERO
var duration: float = 0.28
var _elapsed: float = 0.0

static func spawn_hit(parent: Node, pos: Vector2, p_type: String, p_color: Color, p_target_pos: Vector2 = Vector2.ZERO) -> void:
	var fx := HitEffect.new()
	fx.position = pos
	fx.effect_type = p_type
	fx.effect_color = p_color
	fx.target_offset = p_target_pos - pos if p_target_pos != Vector2.ZERO else Vector2.ZERO
	fx.z_index = 40
	if p_type == "nova":
		fx.duration = 0.42
	elif p_type == "laser":
		fx.duration = 0.22
	parent.add_child(fx)

static func spawn_damage_text(parent: Node, pos: Vector2, amount: int, is_crit: bool = false) -> void:
	var lbl := Label.new()
	lbl.text = str(amount)
	lbl.position = pos + Vector2(randf_range(-16.0, 16.0), -60.0)
	lbl.z_index = 55
	lbl.add_theme_font_size_override("font_size", 24 if is_crit else 18)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.35) if is_crit else Color(1.0, 1.0, 1.0))
	lbl.add_theme_color_override("font_outline_color", Color(0.08, 0.06, 0.14))
	lbl.add_theme_constant_override("outline_size", 5)
	parent.add_child(lbl)

	var tw := lbl.create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - 44.0, 0.55).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.55).set_delay(0.15)
	tw.chain().tween_callback(lbl.queue_free)

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= duration:
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	var t := clampf(_elapsed / duration, 0.0, 1.0)
	var alpha := 1.0 - t
	var c := Color(effect_color.r, effect_color.g, effect_color.b, alpha)
	var white := Color(1.0, 1.0, 1.0, alpha)

	match effect_type:
		"slash":
			var r := lerpf(18.0, 56.0, t)
			draw_arc(Vector2.ZERO, r, -PI * 0.65, PI * 0.45, 16, c, 8.0 * (1.0 - t * 0.6))
			draw_arc(Vector2.ZERO, r * 0.82, -PI * 0.55, PI * 0.35, 14, white, 4.0 * (1.0 - t * 0.6))
		"laser":
			if target_offset.length() > 4.0:
				draw_line(Vector2.ZERO, target_offset, c, 12.0 * (1.0 - t))
				draw_line(Vector2.ZERO, target_offset, white, 5.0 * (1.0 - t))
				draw_circle(target_offset, lerpf(10.0, 32.0, t), c)
			else:
				draw_circle(Vector2.ZERO, lerpf(10.0, 34.0, t), c)
		"magic":
			var r := lerpf(14.0, 74.0, t)
			draw_arc(Vector2.ZERO, r, 0.0, TAU, 24, c, 6.0 * (1.0 - t * 0.5))
			draw_circle(Vector2.ZERO, r * 0.45, Color(effect_color.r, effect_color.g, effect_color.b, alpha * 0.45))
			for i in range(6):
				var ang := float(i) * (TAU / 6.0) + t * 2.4
				var p := Vector2(cos(ang), sin(ang)) * r
				draw_circle(p, 5.0 * (1.0 - t * 0.5), white)
		"nova":
			var r := lerpf(24.0, 118.0, t)
			draw_circle(Vector2.ZERO, r * 0.7, Color(effect_color.r, effect_color.g, effect_color.b, alpha * 0.35))
			draw_arc(Vector2.ZERO, r, 0.0, TAU, 32, c, 10.0 * (1.0 - t * 0.5))
			draw_arc(Vector2.ZERO, r * 0.65, 0.0, TAU, 24, white, 5.0 * (1.0 - t * 0.5))
		_:
			var r := lerpf(10.0, 44.0, t)
			draw_arc(Vector2.ZERO, r, 0.0, TAU, 18, c, 5.0 * (1.0 - t * 0.5))
			draw_circle(Vector2.ZERO, r * 0.35, white)
