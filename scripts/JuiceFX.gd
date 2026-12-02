class_name JuiceFX
extends Node2D

const VIEW_W := 720.0
const VIEW_H := 960.0
const MAX_PARTICLES := 220
const MAX_RINGS := 14
const MAX_POPUPS := 16

const HYPE_WORDS := [
	"NICE!", "JUICY!", "CLEAN!", "SICK!!", "HYPER!!",
	"DOPAMINE!!", "UNSTOPPABLE!!", "GODLIKE!!", "OVERDRIVE!!"
]

var fever_level: int = 0
var beat_pulse: float = 0.0
var mild_fx: bool = false

var _particles: Array[Dictionary] = []
var _rings: Array[Dictionary] = []
var _popups: Array[Dictionary] = []
var _flash_alpha: float = 0.0
var _flash_color: Color = Color(1.0, 0.9, 0.4, 1.0)

var _banner_text: String = ""
var _banner_sub: String = ""
var _banner_color: Color = Color(1.0, 0.85, 0.2, 1.0)
var _banner_timer: float = 0.0
var _banner_duration: float = 1.4

var _time: float = 0.0
var _rng := RandomNumberGenerator.new()
var _font: Font


func _ready() -> void:
	_rng.randomize()
	_font = ThemeDB.fallback_font


func spawn_merge_burst(pos: Vector2, value: int, color: Color, lv: int, combo: int) -> void:
	var fx_mult := 0.45 if mild_fx else 1.0
	var log_v := log(float(max(2, value))) / log(2.0)

	# 1. Shockwave ring(s)
	var ring_count := 1 + (1 if (lv >= 2 or value >= 64) else 0) + (1 if (lv >= 4 or value >= 256) else 0)
	for r in range(ring_count):
		_add_ring(pos, 26.0, 110.0 + log_v * 14.0 + float(lv) * 20.0 + float(r) * 32.0, color, 0.34 + float(r) * 0.08, 6.0 - float(r) * 1.4)

	# 2. Sparks / Stars / Confetti particles (strictly capped!)
	var count := int(round((10.0 + float(lv) * 5.5 + log_v * 1.8) * fx_mult))
	count = clampi(count, 4, 42)
	for i in range(count):
		var ang := _rng.randf_range(0.0, TAU)
		var spd := _rng.randf_range(120.0, 340.0 + float(lv) * 55.0)
		var p_col := color
		if lv >= 4 and _rng.randf() < 0.45:
			p_col = Color.from_hsv(_rng.randf(), 0.9, 1.0)
		elif _rng.randf() < 0.3:
			p_col = color.lightened(0.45)
		var shape := 0 # 0=orb, 1=spark, 2=confetti
		if lv >= 2 and _rng.randf() < 0.45:
			shape = 1
		elif lv >= 3 and _rng.randf() < 0.35:
			shape = 2
		_add_particle({
			"pos": pos + Vector2(_rng.randf_range(-16.0, 16.0), _rng.randf_range(-16.0, 16.0)),
			"vel": Vector2(cos(ang), sin(ang)) * spd + Vector2(0.0, -55.0),
			"size": _rng.randf_range(4.5, 9.5 + float(lv) * 0.8),
			"color": p_col,
			"life": _rng.randf_range(0.32, 0.68),
			"max_life": 0.68,
			"rot": _rng.randf_range(0.0, TAU),
			"rot_spd": _rng.randf_range(-10.0, 10.0),
			"shape": shape,
		})

	# 3. Floating score / hype popup
	var score_txt := "+%d" % value
	if lv >= 3:
		score_txt += "!!"
	elif lv >= 1:
		score_txt += "!"
	_add_popup(pos + Vector2(0, -18), score_txt, color.lightened(0.35), 26 + mini(14, lv * 2), 0.72)

	if combo >= 3 and (combo % 2 == 1 or lv >= 3):
		var w_idx := clampi(lv + (1 if combo >= 10 else 0), 0, HYPE_WORDS.size() - 1)
		var word: String = HYPE_WORDS[w_idx]
		if combo >= 5:
			word = "%s x%d" % [word, combo]
		_add_popup(pos + Vector2(_rng.randf_range(-40, 40), -54), word, Color.from_hsv(fmod(_time * 0.7, 1.0), 0.85, 1.0), 22 + mini(10, lv * 2), 0.85)

	# 4. Soft non-strobe screen glow flash
	var flash_add := (0.04 + float(lv) * 0.018 + (0.06 if value >= 128 else 0.0)) * fx_mult
	trigger_flash(color, flash_add)


func spawn_fever_celebration(new_level: int, level_name: String, color: Color, mult: float) -> void:
	var fx_mult := 0.45 if mild_fx else 1.0
	var center := Vector2(VIEW_W * 0.5, 530.0)
	_add_ring(center, 40.0, 430.0, color, 0.55, 10.0)
	_add_ring(center, 20.0, 320.0, Color(1, 1, 1, 1), 0.42, 6.0)

	# Confetti fountain across the top of the board
	var confetti_n := int(round((22.0 + float(new_level) * 8.0) * fx_mult))
	confetti_n = clampi(confetti_n, 10, 56)
	for i in range(confetti_n):
		var px := _rng.randf_range(70.0, VIEW_W - 70.0)
		var py := _rng.randf_range(210.0, 340.0)
		_add_particle({
			"pos": Vector2(px, py),
			"vel": Vector2(_rng.randf_range(-170.0, 170.0), _rng.randf_range(-280.0, -70.0)),
			"size": _rng.randf_range(6.0, 11.5),
			"color": Color.from_hsv(_rng.randf(), 0.92, 1.0),
			"life": _rng.randf_range(0.65, 1.25),
			"max_life": 1.25,
			"rot": _rng.randf_range(0.0, TAU),
			"rot_spd": _rng.randf_range(-12.0, 12.0),
			"shape": 2,
		})

	trigger_flash(color, 0.16 * fx_mult)
	var lv_tag := "LV.MAX" if new_level >= FeverSystem.MAX_LEVEL else ("LV.%d" % new_level)
	show_banner("★ FEVER %s : %s ★" % [lv_tag, level_name], "SCORE x%.1f  |  BGM SPEED UP!!" % mult, color, 1.65)


func show_banner(title: String, sub: String, color: Color, duration: float = 1.5) -> void:
	_banner_text = title
	_banner_sub = sub
	_banner_color = color
	_banner_duration = duration
	_banner_timer = duration


func trigger_flash(color: Color, intensity: float) -> void:
	var cap := 0.09 if mild_fx else 0.22 # Hard anti-seizure cap!
	_flash_color = color
	_flash_alpha = minf(cap, maxf(_flash_alpha, intensity))


func _add_particle(p: Dictionary) -> void:
	if _particles.size() >= MAX_PARTICLES:
		_particles.pop_front()
	_particles.append(p)


func _add_ring(pos: Vector2, r0: float, r1: float, col: Color, dur: float, width: float) -> void:
	if _rings.size() >= MAX_RINGS:
		_rings.pop_front()
	_rings.append({
		"pos": pos, "r0": r0, "r1": r1, "color": col,
		"life": dur, "max_life": dur, "width": width
	})


func _add_popup(pos: Vector2, text: String, col: Color, font_size: int, dur: float) -> void:
	if _popups.size() >= MAX_POPUPS:
		_popups.pop_front()
	_popups.append({
		"pos": pos, "text": text, "color": col,
		"size": font_size, "life": dur, "max_life": dur
	})


func _process(delta: float) -> void:
	_time += delta

	# Update particles
	var i := _particles.size() - 1
	while i >= 0:
		var p := _particles[i]
		p["life"] = float(p["life"]) - delta
		if float(p["life"]) <= 0.0:
			_particles.remove_at(i)
		else:
			var vel: Vector2 = p["vel"]
			vel.y += 420.0 * delta # snappy arcade gravity
			vel *= pow(0.96, delta * 60.0)
			p["vel"] = vel
			p["pos"] = Vector2(p["pos"]) + vel * delta
			p["rot"] = float(p["rot"]) + float(p["rot_spd"]) * delta
		i -= 1

	# Update rings
	i = _rings.size() - 1
	while i >= 0:
		var r := _rings[i]
		r["life"] = float(r["life"]) - delta
		if float(r["life"]) <= 0.0:
			_rings.remove_at(i)
		i -= 1

	# Update popups
	i = _popups.size() - 1
	while i >= 0:
		var pop := _popups[i]
		pop["life"] = float(pop["life"]) - delta
		if float(pop["life"]) <= 0.0:
			_popups.remove_at(i)
		else:
			pop["pos"] = Vector2(pop["pos"]) + Vector2(0.0, -78.0 * delta)
		i -= 1

	# Decay soft screen glow
	if _flash_alpha > 0.0:
		_flash_alpha = maxf(0.0, _flash_alpha - delta * 0.65)

	# Banner timer
	if _banner_timer > 0.0:
		_banner_timer = maxf(0.0, _banner_timer - delta)

	queue_redraw()


func _draw() -> void:
	var fx_mult := 0.45 if mild_fx else 1.0

	# 1. Anime/Arcade edge speedlines at LV 2+ (kept at screen edges so board stays 100% clear)
	if fever_level >= 2:
		var line_count := 10 + (fever_level - 2) * 5
		if mild_fx:
			line_count = int(line_count * 0.5)
		var center := Vector2(VIEW_W * 0.5, 530.0)
		for k in range(line_count):
			var ang := (float(k) / float(line_count)) * TAU + sin(_time * 2.5 + float(k)) * 0.06
			var pulse_in := 330.0 - float(fever_level) * 10.0 - beat_pulse * 22.0 * fx_mult
			var p_in := center + Vector2(cos(ang), sin(ang)) * pulse_in
			var p_out := center + Vector2(cos(ang), sin(ang)) * 680.0
			var lcol := Color.from_hsv(fmod(_time * 0.35 + float(k) * 0.09, 1.0), 0.85, 1.0, (0.14 + beat_pulse * 0.14) * fx_mult)
			draw_line(p_in, p_out, lcol, 2.5 + float(fever_level) * 0.4)

	# 2. Shockwave rings
	for r in _rings:
		var t := 1.0 - (float(r["life"]) / float(r["max_life"]))
		var ease_t := 1.0 - pow(1.0 - t, 3.0)
		var rad := lerpf(float(r["r0"]), float(r["r1"]), ease_t)
		var c: Color = r["color"]
		var alpha := (1.0 - t) * 0.82
		var w := maxf(1.2, float(r["width"]) * (1.0 - t * 0.7))
		draw_arc(r["pos"], rad, 0.0, TAU, 36, Color(c.r, c.g, c.b, alpha), w)

	# 3. Particles (orbs, sparks, confetti)
	for p in _particles:
		var t := clampf(float(p["life"]) / float(p["max_life"]), 0.0, 1.0)
		var pos: Vector2 = p["pos"]
		var sz: float = float(p["size"]) * (0.4 + 0.6 * t)
		var c: Color = p["color"]
		var col := Color(c.r, c.g, c.b, t)
		var shape: int = p["shape"]
		if shape == 0:
			draw_circle(pos, sz, col)
		elif shape == 1:
			var vel: Vector2 = p["vel"]
			var dir := vel.normalized() if vel.length() > 1.0 else Vector2.UP
			draw_line(pos - dir * sz * 1.6, pos + dir * sz * 1.6, col, maxf(2.0, sz * 0.45))
		else:
			var rot: float = p["rot"]
			var v1 := Vector2(cos(rot), sin(rot)) * sz
			var v2 := Vector2(-sin(rot), cos(rot)) * (sz * 0.55)
			var poly := PackedVector2Array([pos - v1 - v2, pos + v1 - v2, pos + v1 + v2, pos - v1 + v2])
			draw_colored_polygon(poly, col)

	# 4. Kinetic floating popups
	if _font != null:
		for pop in _popups:
			var t := clampf(float(pop["life"]) / float(pop["max_life"]), 0.0, 1.0)
			var pos: Vector2 = pop["pos"]
			var txt: String = pop["text"]
			var fsz: int = pop["size"]
			var c: Color = pop["color"]
			var tw := _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
			var draw_pos := Vector2(clampf(pos.x - tw * 0.5, 16.0, VIEW_W - tw - 16.0), pos.y)
			draw_string_outline(_font, draw_pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, 5, Color(0.04, 0.02, 0.1, t * 0.95))
			draw_string(_font, draw_pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(c.r, c.g, c.b, t))

	# 5. Soft tinted screen glow flash (capped, non-strobing)
	if _flash_alpha > 0.002:
		draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), Color(_flash_color.r, _flash_color.g, _flash_color.b, _flash_alpha), true)

	# 6. Non-blocking Fever / Milestone Banner
	if _banner_timer > 0.0 and _font != null:
		var prog := 1.0 - (_banner_timer / _banner_duration)
		var alpha := 1.0
		if prog < 0.12:
			alpha = prog / 0.12
		elif prog > 0.75:
			alpha = (1.0 - prog) / 0.25
		var y_center := 268.0 - (1.0 - alpha) * 16.0
		var strip_rect := Rect2(20.0, y_center - 38.0, VIEW_W - 40.0, 76.0)
		draw_rect(strip_rect, Color(0.05, 0.02, 0.14, 0.84 * alpha), true)
		draw_rect(strip_rect, Color(_banner_color.r, _banner_color.g, _banner_color.b, 0.95 * alpha), false, 3.0)

		var t_size := 28
		var tw := _font.get_string_size(_banner_text, HORIZONTAL_ALIGNMENT_LEFT, -1, t_size).x
		var tx := (VIEW_W - tw) * 0.5
		draw_string_outline(_font, Vector2(tx, y_center - 2.0), _banner_text, HORIZONTAL_ALIGNMENT_LEFT, -1, t_size, 5, Color(0, 0, 0, alpha))
		draw_string(_font, Vector2(tx, y_center - 2.0), _banner_text, HORIZONTAL_ALIGNMENT_LEFT, -1, t_size, Color(_banner_color.r, _banner_color.g, _banner_color.b, alpha))

		if not _banner_sub.is_empty():
			var s_size := 17
			var sw := _font.get_string_size(_banner_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, s_size).x
			var sx := (VIEW_W - sw) * 0.5
			draw_string(_font, Vector2(sx, y_center + 24.0), _banner_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, s_size, Color(1.0, 1.0, 1.0, 0.92 * alpha))
