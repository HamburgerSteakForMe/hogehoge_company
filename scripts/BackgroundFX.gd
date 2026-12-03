class_name BackgroundFX
extends Node2D

const VIEW_W := 720.0
const VIEW_H := 960.0
const CENTER := Vector2(360.0, 530.0)
const MAX_STARS := 48

var fever_level: int = 0
var beat_pulse: float = 0.0
var mild_fx: bool = false
var _time: float = 0.0
var _grid_scroll: float = 0.0
var _stars: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _beam_pts := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])


func _ready() -> void:
	_rng.randomize()
	for i in range(MAX_STARS):
		_stars.append({
			"angle": _rng.randf_range(0.0, TAU),
			"dist": _rng.randf_range(40.0, 520.0),
			"speed": _rng.randf_range(90.0, 220.0),
			"hue": _rng.randf(),
		})


func _process(delta: float) -> void:
	var speed_mult := 1.0 + float(fever_level) * 0.55
	_time += delta * speed_mult
	_grid_scroll = fmod(_grid_scroll + delta * (0.45 + float(fever_level) * 0.48), 1.0)

	# Update starfield warp when fever >= 3
	if fever_level >= 3:
		var warp := 1.0 + float(fever_level - 2) * 0.75
		if mild_fx:
			warp *= 0.45
		for s in _stars:
			s["dist"] = float(s["dist"]) + float(s["speed"]) * warp * delta
			if float(s["dist"]) > 560.0:
				s["dist"] = _rng.randf_range(20.0, 90.0)
				s["angle"] = _rng.randf_range(0.0, TAU)

	queue_redraw()


func _draw() -> void:
	var fx_scale := 0.45 if mild_fx else 1.0
	var base_hue := fmod(0.74 - float(fever_level) * 0.09 + (_time * 0.04 if fever_level >= 5 else 0.0), 1.0)
	if base_hue < 0.0:
		base_hue += 1.0

	# 1. Deep synthwave backdrop
	var bg_top := Color.from_hsv(base_hue, 0.72, 0.08 + float(fever_level) * 0.012)
	var bg_bot := Color.from_hsv(fmod(base_hue + 0.12, 1.0), 0.78, 0.13 + beat_pulse * 0.03 * fx_scale)
	draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), bg_top, true)
	draw_rect(Rect2(0, VIEW_H * 0.52, VIEW_W, VIEW_H * 0.48), bg_bot, true)

	# 2. Pulsing radial neon aura behind the 2048 board (2 smooth rings to minimize HiDPI overdraw)
	var aura_col := Color.from_hsv(fmod(base_hue + 0.18, 1.0), 0.85, 1.0, 1.0)
	var aura_alpha := (0.06 + float(fever_level) * 0.025 + beat_pulse * 0.05) * fx_scale
	draw_circle(CENTER, 390.0 + beat_pulse * 22.0 * fx_scale, Color(aura_col.r, aura_col.g, aura_col.b, aura_alpha * 0.55))
	draw_circle(CENTER, 240.0 + beat_pulse * 16.0 * fx_scale, Color(aura_col.r, aura_col.g, aura_col.b, aura_alpha))

	# 3. Perspective cyber grid at bottom & subtle top grid
	var grid_col := Color.from_hsv(fmod(base_hue + 0.35, 1.0), 0.85, 1.0, (0.14 + float(fever_level) * 0.04 + beat_pulse * 0.08) * fx_scale)
	var horizon_y := 540.0
	# Horizontal receding lines
	for i in range(10):
		var t := fmod((float(i) / 10.0) + _grid_scroll * 0.1, 1.0)
		var y := horizon_y + pow(t, 1.85) * (VIEW_H - horizon_y + 40.0)
		var line_a := grid_col.a * (0.25 + 0.75 * t)
		draw_line(Vector2(0, y), Vector2(VIEW_W, y), Color(grid_col.r, grid_col.g, grid_col.b, line_a), 1.5 + t * 1.2)
	# Vertical converging perspective lines
	for k in range(-6, 7):
		var top_x := VIEW_W * 0.5 + float(k) * 58.0
		var bot_x := VIEW_W * 0.5 + float(k) * 215.0
		draw_line(Vector2(top_x, horizon_y), Vector2(bot_x, VIEW_H), Color(grid_col.r, grid_col.g, grid_col.b, grid_col.a * 0.75), 1.5)

	# 4. LV 2+: Subtle diagonal neon accent stripes
	if fever_level >= 2:
		var stripe_col := Color.from_hsv(fmod(base_hue + 0.5, 1.0), 0.9, 1.0, (0.04 + float(fever_level - 1) * 0.015) * fx_scale)
		var offset := fmod(_time * 75.0, 96.0)
		for x in range(-320, int(VIEW_W) + 320, 96):
			var fx := float(x) + offset
			draw_line(Vector2(fx, 0), Vector2(fx - 260.0, VIEW_H), stripe_col, 14.0)

	# 5. LV 3+: Starfield warp streaks radiating from board center
	if fever_level >= 3:
		var star_count := 24 if fever_level == 3 else (36 if fever_level == 4 else MAX_STARS)
		if mild_fx:
			star_count = int(star_count * 0.5)
		for i in range(star_count):
			var s := _stars[i]
			var ang: float = s["angle"]
			var d: float = s["dist"]
			var trail := 18.0 + float(fever_level - 2) * 14.0 + beat_pulse * 12.0
			var ca := cos(ang)
			var sa := sin(ang)
			var p1 := Vector2(CENTER.x + ca * d, CENTER.y + sa * d)
			var p2 := Vector2(CENTER.x + ca * (d + trail), CENTER.y + sa * (d + trail))
			var scol := Color.from_hsv(fmod(float(s["hue"]) + _time * 0.15, 1.0), 0.75, 1.0, 0.35 * fx_scale)
			draw_line(p1, p2, scol, 2.2)

	# 6. LV 4+: Sweeping concert/rave neon laser beams (reused polygon buffer)
	if fever_level >= 4:
		var beam_count := 4 if fever_level == 4 else 6
		var beam_alpha := (0.08 + beat_pulse * 0.07) * fx_scale
		for b in range(beam_count):
			var origin := Vector2(0.0 if (b % 2 == 0) else VIEW_W, 90.0 + float(b >> 1) * 280.0)
			var sweep := sin(_time * (1.4 + float(b) * 0.35) + float(b) * 1.7) * 0.65
			var base_ang := 0.35 if (b % 2 == 0) else (PI - 0.35)
			var ang := base_ang + sweep
			var ca := cos(ang)
			var sa := sin(ang)
			var target := Vector2(origin.x + ca * 980.0, origin.y + sa * 980.0)
			var pw := 26.0 + beat_pulse * 14.0
			var perp := Vector2(-sa * pw, ca * pw)
			var bcol := Color.from_hsv(fmod(base_hue + float(b) * 0.17 + _time * 0.1, 1.0), 0.9, 1.0, beam_alpha)
			_beam_pts[0] = origin
			_beam_pts[1] = target + perp
			_beam_pts[2] = target - perp
			draw_colored_polygon(_beam_pts, bcol)

	# 7. LV 5+: Prismatic orbital energy rings around the board! (LV 6 MAX adds outer radiant halo)
	if fever_level >= 5:
		var ring_total := 3 if fever_level == 5 else 5
		for r_idx in range(ring_total):
			var radius := 320.0 + float(r_idx) * 28.0 + beat_pulse * 16.0 * fx_scale
			var r_col := Color.from_hsv(fmod(_time * (0.25 if fever_level == 5 else 0.42) + float(r_idx) * 0.22, 1.0), 0.85, 1.0, (0.26 + beat_pulse * 0.16) * fx_scale)
			var spin := _time * (1.3 if r_idx % 2 == 0 else -1.6)
			draw_arc(CENTER, radius, spin, spin + PI * (1.35 if fever_level == 5 else 1.65), 32, r_col, 4.0 if fever_level == 5 else 4.8)
