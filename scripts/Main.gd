extends Node2D

const VIEW_W := 720.0
const VIEW_H := 960.0

const BOARD_POS := Vector2(59.0, 234.0)
const BOARD_SIZE := 602.0
const BOARD_PAD := 16.0
const CELL_GAP := 14.0
const CELL_SIZE := 132.0 # 16*2 + 132*4 + 14*3 = 602

const SAVE_PATH := "user://save.cfg"

var board_logic := BoardLogic.new()
var fever: FeverSystem
var audio: AudioManager
var bg_fx: BackgroundFX
var juice_fx: JuiceFX

var stage: Node2D
var board_frame: Panel
var board_style: StyleBoxFlat
var tiles_layer: Control
var tile_views: Dictionary = {} # id -> TileView

# HUD nodes
var title_label: Label
var score_val_label: Label
var best_val_label: Label
var fever_lv_label: Label
var fever_mult_label: Label
var combo_label: Label
var bpm_label: Label
var footer_label: Label
var mute_btn: Button
var fx_btn: Button
var retry_btn: Button
var fever_bar_draw: Node2D

# Overlay modal
var modal_layer: Control
var modal_title: Label
var modal_stats: Label
var modal_primary_btn: Button
var modal_secondary_btn: Button

# Game state
var score: int = 0
var best_score: int = 0
var won_2048: bool = false
var endless_mode: bool = false
var game_over: bool = false
var mild_fx: bool = false
var achieved_milestones: Dictionary = {}

# Screen shake & micro-hitstop
var shake_strength: float = 0.0
var hitstop_timer: float = 0.0
var _rng := RandomNumberGenerator.new()

# Touch / Mouse swipe state
var _dragging: bool = false
var _drag_start: Vector2 = Vector2.ZERO
const SWIPE_THRESHOLD := 28.0

# Pending consumed tile views to clean up
var _consumed_views: Array[TileView] = []

# Debounced IndexedDB save & HUD text caching
var _best_score_dirty: bool = false
var _save_cooldown: float = 0.0
var _last_bpm_shown: int = -1
var _last_layer_shown: int = -1


func _ready() -> void:
	_rng.randomize()
	_load_best_score()

	# Core systems
	fever = FeverSystem.new()
	fever.name = "FeverSystem"
	add_child(fever)
	fever.fever_level_changed.connect(_on_fever_level_changed)
	fever.combo_updated.connect(_on_combo_updated)
	fever.cap_unlocked.connect(_on_fever_cap_unlocked)

	audio = AudioManager.new()
	audio.name = "AudioManager"
	add_child(audio)

	# Background FX (behind everything)
	bg_fx = BackgroundFX.new()
	bg_fx.name = "BackgroundFX"
	bg_fx.z_index = -10
	add_child(bg_fx)

	# Stage (shakes smoothly on juicy merges)
	stage = Node2D.new()
	stage.name = "Stage"
	add_child(stage)

	_build_hud()
	_build_board()

	# Top-level Juice FX (particles, shockwaves, popups, banners)
	juice_fx = JuiceFX.new()
	juice_fx.name = "JuiceFX"
	juice_fx.z_index = 30
	add_child(juice_fx)

	_build_modal()

	_start_new_game()


func _build_hud() -> void:
	var hud := Control.new()
	hud.name = "HUD"
	hud.size = Vector2(VIEW_W, VIEW_H)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(hud)

	# Title
	title_label = Label.new()
	title_label.text = "HYPER 2048"
	title_label.position = Vector2(36, 16)
	title_label.size = Vector2(310, 48)
	title_label.add_theme_font_size_override("font_size", 36)
	title_label.add_theme_color_override("font_color", Color(0.35, 0.95, 1.0))
	title_label.add_theme_color_override("font_outline_color", Color(0.05, 0.01, 0.14))
	title_label.add_theme_constant_override("outline_size", 6)
	hud.add_child(title_label)

	var sub_lbl := Label.new()
	sub_lbl.text = "DOPAMINE FEVER EDITION"
	sub_lbl.position = Vector2(38, 62)
	sub_lbl.size = Vector2(280, 22)
	sub_lbl.add_theme_font_size_override("font_size", 13)
	sub_lbl.add_theme_color_override("font_color", Color(1.0, 0.48, 0.85))
	hud.add_child(sub_lbl)

	# Score Box
	score_val_label = _create_stat_box(hud, "SCORE", Vector2(368, 16), Vector2(148, 68), Color(0.28, 0.85, 1.0))
	best_val_label = _create_stat_box(hud, "BEST", Vector2(528, 16), Vector2(156, 68), Color(1.0, 0.82, 0.22))
	best_val_label.text = str(best_score)

	# Utility Buttons Row (compact, right-aligned under title/scores)
	mute_btn = _create_small_btn(hud, "BGM: ON", Vector2(368, 92), Vector2(96, 30))
	mute_btn.pressed.connect(_on_mute_pressed)

	fx_btn = _create_small_btn(hud, "FX: MAX", Vector2(472, 92), Vector2(98, 30))
	fx_btn.pressed.connect(_on_fx_mode_pressed)

	retry_btn = _create_small_btn(hud, "RETRY", Vector2(578, 92), Vector2(106, 30))
	retry_btn.pressed.connect(_on_retry_pressed)

	# Custom-drawn Fever Gauge + Combo Timer + 6-Bar Audio Layer EQ
	fever_bar_draw = Node2D.new()
	fever_bar_draw.name = "FeverHUDDraw"
	fever_bar_draw.z_index = 5
	fever_bar_draw.draw.connect(_draw_fever_hud)
	stage.add_child(fever_bar_draw)

	# Fever Level Text (includes Cap / Next Unlock hint)
	fever_lv_label = Label.new()
	fever_lv_label.text = "LV.0  WARMUP  [CAP: LV.1 / NEXT: 8]"
	fever_lv_label.position = Vector2(40, 130)
	fever_lv_label.size = Vector2(495, 26)
	fever_lv_label.add_theme_font_size_override("font_size", 17)
	fever_lv_label.add_theme_color_override("font_color", Color(0.32, 0.88, 1.0))
	fever_lv_label.add_theme_color_override("font_outline_color", Color(0.03, 0.01, 0.08))
	fever_lv_label.add_theme_constant_override("outline_size", 4)
	hud.add_child(fever_lv_label)

	# Multiplier + BPM
	fever_mult_label = Label.new()
	fever_mult_label.text = "x1.0"
	fever_mult_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fever_mult_label.position = Vector2(540, 128)
	fever_mult_label.size = Vector2(140, 28)
	fever_mult_label.add_theme_font_size_override("font_size", 21)
	fever_mult_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.35))
	fever_mult_label.add_theme_color_override("font_outline_color", Color(0.03, 0.01, 0.08))
	fever_mult_label.add_theme_constant_override("outline_size", 4)
	hud.add_child(fever_mult_label)

	# Combo label
	combo_label = Label.new()
	combo_label.text = "MERGE FAST TO CHARGE FEVER!"
	combo_label.position = Vector2(44, 192)
	combo_label.size = Vector2(410, 28)
	combo_label.add_theme_font_size_override("font_size", 17)
	combo_label.add_theme_color_override("font_color", Color(0.85, 0.88, 1.0))
	hud.add_child(combo_label)

	# Live BPM label
	bpm_label = Label.new()
	bpm_label.text = "125 BPM  |  LAYERS 1/6"
	bpm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bpm_label.position = Vector2(410, 192)
	bpm_label.size = Vector2(270, 28)
	bpm_label.add_theme_font_size_override("font_size", 15)
	bpm_label.add_theme_color_override("font_color", Color(0.68, 0.82, 1.0))
	hud.add_child(bpm_label)

	# Footer status / instructions
	footer_label = Label.new()
	footer_label.text = "ARROW KEYS / WASD / SWIPE TO START BGM & PLAY!"
	footer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer_label.position = Vector2(24, 858)
	footer_label.size = Vector2(VIEW_W - 48, 34)
	footer_label.add_theme_font_size_override("font_size", 17)
	footer_label.add_theme_color_override("font_color", Color(0.75, 0.86, 1.0))
	hud.add_child(footer_label)

	var hotkeys_lbl := Label.new()
	hotkeys_lbl.text = "[R] Retry   |   [M] Mute   |   [F] FX MAX/MILD   |   Safe Anti-Crash Mode Active"
	hotkeys_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hotkeys_lbl.position = Vector2(24, 902)
	hotkeys_lbl.size = Vector2(VIEW_W - 48, 24)
	hotkeys_lbl.add_theme_font_size_override("font_size", 13)
	hotkeys_lbl.add_theme_color_override("font_color", Color(0.55, 0.60, 0.78))
	hud.add_child(hotkeys_lbl)


func _create_stat_box(parent: Control, caption: String, pos: Vector2, sz: Vector2, accent: Color) -> Label:
	var panel := Panel.new()
	panel.position = pos
	panel.size = sz
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.05, 0.18, 0.88)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.65)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	panel.add_theme_stylebox_override("panel", sb)
	parent.add_child(panel)

	var cap := Label.new()
	cap.text = caption
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.position = Vector2(0, 6)
	cap.size = Vector2(sz.x, 18)
	cap.add_theme_font_size_override("font_size", 12)
	cap.add_theme_color_override("font_color", accent)
	panel.add_child(cap)

	var val := Label.new()
	val.text = "0"
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val.position = Vector2(0, 26)
	val.size = Vector2(sz.x, 36)
	val.add_theme_font_size_override("font_size", 26)
	val.add_theme_color_override("font_color", Color(1, 1, 1))
	panel.add_child(val)
	return val


func _create_small_btn(parent: Control, text: String, pos: Vector2, sz: Vector2) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.position = pos
	btn.size = sz
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 13)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.12, 0.08, 0.26, 0.9)
	normal.border_color = Color(0.45, 0.65, 1.0, 0.7)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(8)
	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = Color(0.22, 0.14, 0.42, 0.95)
	hover.border_color = Color(0.35, 0.95, 1.0, 1.0)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	parent.add_child(btn)
	return btn


func _build_board() -> void:
	board_frame = Panel.new()
	board_frame.name = "BoardFrame"
	board_frame.position = BOARD_POS
	board_frame.size = Vector2(BOARD_SIZE, BOARD_SIZE)
	board_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE

	board_style = StyleBoxFlat.new()
	board_style.bg_color = Color(0.06, 0.04, 0.14, 0.88)
	board_style.border_color = Color(0.28, 0.78, 1.0, 0.85)
	board_style.set_border_width_all(4)
	board_style.set_corner_radius_all(20)
	board_frame.add_theme_stylebox_override("panel", board_style)
	stage.add_child(board_frame)

	# 4x4 cell slot backgrounds
	for r in range(BoardLogic.SIZE):
		for c in range(BoardLogic.SIZE):
			var slot := Panel.new()
			slot.position = _cell_local_pos(Vector2i(c, r))
			slot.size = Vector2(CELL_SIZE, CELL_SIZE)
			slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.12, 0.09, 0.24, 0.72)
			sb.border_color = Color(0.35, 0.42, 0.72, 0.22)
			sb.set_border_width_all(1)
			sb.set_corner_radius_all(14)
			slot.add_theme_stylebox_override("panel", sb)
			board_frame.add_child(slot)

	# Tile container
	tiles_layer = Control.new()
	tiles_layer.name = "TilesLayer"
	tiles_layer.size = Vector2(BOARD_SIZE, BOARD_SIZE)
	tiles_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board_frame.add_child(tiles_layer)


func _build_modal() -> void:
	modal_layer = Control.new()
	modal_layer.name = "ModalLayer"
	modal_layer.size = Vector2(VIEW_W, VIEW_H)
	modal_layer.z_index = 50
	modal_layer.visible = false
	add_child(modal_layer)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.01, 0.06, 0.78)
	dim.size = Vector2(VIEW_W, VIEW_H)
	modal_layer.add_child(dim)

	var card := Panel.new()
	card.position = Vector2(100, 290)
	card.size = Vector2(520, 360)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.04, 0.20, 0.96)
	sb.border_color = Color(1.0, 0.85, 0.22, 1.0)
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(22)
	card.add_theme_stylebox_override("panel", sb)
	modal_layer.add_child(card)

	modal_title = Label.new()
	modal_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	modal_title.position = Vector2(20, 28)
	modal_title.size = Vector2(480, 56)
	modal_title.add_theme_font_size_override("font_size", 36)
	modal_title.add_theme_color_override("font_color", Color(1.0, 0.92, 0.3))
	card.add_child(modal_title)

	modal_stats = Label.new()
	modal_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	modal_stats.position = Vector2(24, 102)
	modal_stats.size = Vector2(472, 140)
	modal_stats.add_theme_font_size_override("font_size", 20)
	modal_stats.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0))
	card.add_child(modal_stats)

	modal_primary_btn = _create_small_btn(card, "PLAY AGAIN", Vector2(60, 268), Vector2(185, 52))
	modal_primary_btn.add_theme_font_size_override("font_size", 20)

	modal_secondary_btn = _create_small_btn(card, "ENDLESS MODE", Vector2(275, 268), Vector2(185, 52))
	modal_secondary_btn.add_theme_font_size_override("font_size", 18)


func _draw_fever_hud() -> void:
	# 1. Fever Gauge Bar (x: 40..680, y: 158..184)
	var bar_rect := Rect2(40.0, 158.0, 640.0, 24.0)
	fever_bar_draw.draw_rect(bar_rect, Color(0.08, 0.05, 0.18, 0.9), true)

	# Shade locked region beyond current max-tile cap so player clearly sees the cap wall
	var cap_ratio := fever.get_capped_gauge_ratio()
	if fever.level_cap < FeverSystem.MAX_LEVEL:
		var lock_x := bar_rect.position.x + bar_rect.size.x * cap_ratio
		var lock_w := bar_rect.end.x - lock_x
		if lock_w > 1.0:
			fever_bar_draw.draw_rect(Rect2(lock_x, bar_rect.position.y, lock_w, bar_rect.size.y), Color(0.02, 0.01, 0.06, 0.82), true)
			# Subtle diagonal lock hatch lines
			var hx := lock_x + 8.0
			while hx < bar_rect.end.x:
				var top_pt := Vector2(hx, bar_rect.position.y + 2.0)
				var bot_pt := Vector2(maxf(lock_x, hx - 12.0), bar_rect.end.y - 2.0)
				fever_bar_draw.draw_line(top_pt, bot_pt, Color(0.55, 0.25, 0.45, 0.35), 2.0)
				hx += 14.0

	var ratio := fever.get_gauge_ratio()
	var lv_col := fever.get_level_color()
	if fever.level >= FeverSystem.MAX_LEVEL:
		lv_col = Color.from_hsv(fmod(Time.get_ticks_msec() * 0.0005, 1.0), 0.85, 1.0)

	if ratio > 0.002:
		var fill_w := (bar_rect.size.x - 4.0) * ratio
		var fill_rect := Rect2(bar_rect.position.x + 2.0, bar_rect.position.y + 2.0, fill_w, bar_rect.size.y - 4.0)
		fever_bar_draw.draw_rect(fill_rect, lv_col, true)
		# Gloss highlight
		fever_bar_draw.draw_rect(Rect2(fill_rect.position.x, fill_rect.position.y, fill_w, 6.0), Color(1, 1, 1, 0.35), true)

	# Level threshold notch ticks
	for lv in range(1, FeverSystem.MAX_LEVEL + 1):
		var nx: float = bar_rect.position.x + (FeverSystem.LEVEL_THRESHOLDS[lv] / FeverSystem.MAX_GAUGE) * bar_rect.size.x
		var tick_col := Color(1, 1, 1, 0.65) if lv <= fever.level_cap else Color(0.65, 0.35, 0.48, 0.45)
		fever_bar_draw.draw_line(Vector2(nx, bar_rect.position.y), Vector2(nx, bar_rect.end.y), tick_col, 2.0)

	# Highlight cap wall line when locked
	if fever.level_cap < FeverSystem.MAX_LEVEL:
		var wall_x := bar_rect.position.x + bar_rect.size.x * cap_ratio
		fever_bar_draw.draw_line(Vector2(wall_x, bar_rect.position.y - 2.0), Vector2(wall_x, bar_rect.end.y + 2.0), Color(1.0, 0.38, 0.55, 0.95), 3.0)

	# Border pulses on beat
	var b_alpha := 0.75 + audio.beat_pulse * 0.25
	fever_bar_draw.draw_rect(bar_rect, Color(lv_col.r, lv_col.g, lv_col.b, b_alpha), false, 2.5)

	# 2. Combo Timer Thin Bar (x: 40..380, y: 218..224)
	if fever.combo > 0:
		var c_ratio := clampf(fever.combo_timer / FeverSystem.COMBO_WINDOW, 0.0, 1.0)
		fever_bar_draw.draw_rect(Rect2(40.0, 219.0, 340.0, 6.0), Color(0.15, 0.10, 0.28, 0.8), true)
		fever_bar_draw.draw_rect(Rect2(40.0, 219.0, 340.0 * c_ratio, 6.0), lv_col.lightened(0.25), true)

	# 3. 7-Bar Audio Stem Equalizer (x: 40..336, y: 92..120)
	for i in range(AudioManager.NUM_STEMS):
		var active := (i <= fever.level) and audio.bgm_started
		var unlocked := (i <= fever.level_cap)
		var bx := 40.0 + float(i) * 42.0
		var max_h := 24.0
		var level_v: float = audio.stem_levels[i] if audio.bgm_started else 0.0
		var pulse_h := max_h * (0.25 + 0.75 * level_v * (0.55 + 0.45 * audio.beat_pulse)) if active else 5.0
		var col: Color = FeverSystem.LEVEL_COLORS[i] if active else (Color(0.28, 0.27, 0.42, 0.65) if unlocked else Color(0.14, 0.10, 0.20, 0.55))
		fever_bar_draw.draw_rect(Rect2(bx, 118.0 - pulse_h, 34.0, pulse_h), col, true)
		var border_col := Color(1, 1, 1, 0.22) if unlocked else Color(0.65, 0.25, 0.40, 0.25)
		fever_bar_draw.draw_rect(Rect2(bx, 94.0, 34.0, 24.0), border_col, false, 1.0)


func _cell_local_pos(grid_pos: Vector2i) -> Vector2:
	return Vector2(
		BOARD_PAD + float(grid_pos.x) * (CELL_SIZE + CELL_GAP),
		BOARD_PAD + float(grid_pos.y) * (CELL_SIZE + CELL_GAP)
	)


func _cell_global_center(grid_pos: Vector2i) -> Vector2:
	return BOARD_POS + _cell_local_pos(grid_pos) + Vector2(CELL_SIZE * 0.5, CELL_SIZE * 0.5)


func _start_new_game() -> void:
	modal_layer.visible = false
	_clear_all_tile_views()
	board_logic.reset()
	fever.reset()
	score = 0
	won_2048 = false
	endless_mode = false
	game_over = false
	achieved_milestones.clear()
	score_val_label.text = "0"
	for _i in range(2):
		var sp := board_logic.spawn_random()
		if not sp.is_empty():
			_create_tile_view(sp["id"], sp["value"], sp["pos"], true)

	fever.reset(board_logic.get_max_tile())
	audio.set_fever_state(0, fever.get_pitch_scale())
	_update_hud_labels()


func _clear_all_tile_views() -> void:
	for id in tile_views:
		var tv: TileView = tile_views[id]
		if is_instance_valid(tv):
			tv.queue_free()
	tile_views.clear()
	for cv in _consumed_views:
		if is_instance_valid(cv):
			cv.queue_free()
	_consumed_views.clear()


func _create_tile_view(id: int, val: int, grid_pos: Vector2i, animate: bool) -> TileView:
	var tv := TileView.new()
	tv.setup(id, val, CELL_SIZE)
	tv.fever_level = fever.level
	tv.position = _cell_local_pos(grid_pos)
	tiles_layer.add_child(tv)
	tile_views[id] = tv
	if animate:
		tv.animate_spawn()
	return tv


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key: Key = event.keycode
		if key == KEY_R:
			_start_new_game()
			return
		if key == KEY_M:
			_on_mute_pressed()
			return
		if key == KEY_F:
			_on_fx_mode_pressed()
			return

		if modal_layer.visible:
			if key == KEY_ENTER or key == KEY_SPACE:
				_start_new_game()
			return

		var dir := Vector2i.ZERO
		if key == KEY_LEFT or key == KEY_A or key == KEY_H:
			dir = Vector2i(-1, 0)
		elif key == KEY_RIGHT or key == KEY_D or key == KEY_L:
			dir = Vector2i(1, 0)
		elif key == KEY_UP or key == KEY_W or key == KEY_K:
			dir = Vector2i(0, -1)
		elif key == KEY_DOWN or key == KEY_S or key == KEY_J:
			dir = Vector2i(0, 1)

		if dir != Vector2i.ZERO:
			_try_move(dir)

	# Mouse / Touch Swipe support
	if modal_layer.visible:
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			# Ignore clicks on top HUD buttons
			if event.position.y > 125.0:
				_dragging = true
				_drag_start = event.position
		else:
			if _dragging:
				_dragging = false
				_handle_swipe(event.position - _drag_start)
	elif event is InputEventScreenTouch:
		if event.pressed:
			if event.position.y > 125.0:
				_dragging = true
				_drag_start = event.position
		else:
			if _dragging:
				_dragging = false
				_handle_swipe(event.position - _drag_start)


func _handle_swipe(delta_vec: Vector2) -> void:
	if delta_vec.length() < SWIPE_THRESHOLD:
		return
	if absf(delta_vec.x) > absf(delta_vec.y):
		_try_move(Vector2i(1, 0) if delta_vec.x > 0.0 else Vector2i(-1, 0))
	else:
		_try_move(Vector2i(0, 1) if delta_vec.y > 0.0 else Vector2i(0, -1))


func _try_move(dir: Vector2i) -> void:
	if game_over or modal_layer.visible:
		return

	# Start looping BGM on first user gesture (satisfies browser Autoplay Policy!)
	var was_started := audio.bgm_started
	audio.ensure_bgm_started()
	if not was_started:
		_update_hud_labels()

	# Clean up any leftover consumed tiles from rapid previous move
	for cv in _consumed_views:
		if is_instance_valid(cv):
			cv.queue_free()
	_consumed_views.clear()

	var res := board_logic.move(dir)
	if not res["moved"]:
		# Subtle wall bump feedback
		_add_shake(2.5)
		return

	var movements: Array = res["movements"]
	var merges: Array = res["merges"]
	var spawned: Dictionary = res["spawned"]

	# Animate sliding tiles
	for mv in movements:
		var id: int = mv["id"]
		if tile_views.has(id):
			var tv: TileView = tile_views[id]
			tv.animate_move(_cell_local_pos(mv["to"]), 0.08)
			if mv["consumed"]:
				tile_views.erase(id)
				_consumed_views.append(tv)
				var tw := create_tween()
				tw.tween_interval(0.08)
				tw.tween_callback(func():
					if is_instance_valid(tv):
						tv.queue_free()
				)

	# Process merges + Fever + Dopamine FX!
	if not merges.is_empty():
		var board_max := board_logic.get_max_tile()
		var f_res := fever.register_merge(merges.size(), res["max_merged_value"], board_max)
		var mult: float = f_res["multiplier"]
		var gained_score := int(round(float(res["base_points"]) * mult))
		score += gained_score
		if score > best_score:
			best_score = score
			_best_score_dirty = true
		score_val_label.text = str(score)
		best_val_label.text = str(best_score)

		# Pop score label
		score_val_label.pivot_offset = score_val_label.size * 0.5
		score_val_label.scale = Vector2(1.25, 1.25)
		create_tween().tween_property(score_val_label, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK)

		audio.play_merge(f_res["combo"], res["max_merged_value"], fever.level)

		# Spawn merged tiles + particles/shockwaves
		for mg in merges:
			var tv := _create_tile_view(mg["new_id"], mg["value"], mg["pos"], false)
			tv.animate_merge_pop(fever.level)
			var center := _cell_global_center(mg["pos"])
			var accent := TileView.get_accent_color(mg["value"])
			juice_fx.spawn_merge_burst(center, int(round(float(mg["value"]) * mult)), accent, fever.level, f_res["combo"])

		# Capped juicy screen shake
		var shake_amt := 3.5 + float(fever.level) * 1.8 + float(merges.size() - 1) * 2.5
		if res["max_merged_value"] >= 128:
			shake_amt += 4.5
		_add_shake(shake_amt)

		# Brief tactile micro-hitstop on huge merges (>= 256)
		if not mild_fx and res["max_merged_value"] >= 256:
			hitstop_timer = 0.032

		# Milestone banners (256, 1024 — others already trigger Cap Unlock banners!)
		var max_m: int = res["max_merged_value"]
		if max_m in [256, 1024] and not achieved_milestones.has(max_m):
			achieved_milestones[max_m] = true
			juice_fx.show_banner("★ %d TILE UNLOCKED!! ★" % max_m, "KEEP CHAINING!!", TileView.get_accent_color(max_m), 1.4)
	else:
		fever.register_non_merge_move()
		audio.play_slide()

	# Spawn new tile
	if not spawned.is_empty():
		_create_tile_view(spawned["id"], spawned["value"], spawned["pos"], true)

	# Check 2048 Victory
	if not won_2048 and not endless_mode and board_logic.get_max_tile() >= 2048:
		won_2048 = true
		_flush_best_score()
		audio.play_win()
		juice_fx.spawn_fever_celebration(FeverSystem.MAX_LEVEL, "2048 ACHIEVED!!", Color(1.0, 0.92, 0.25), fever.get_multiplier())
		_show_modal(
			"★ 2048 ACHIEVED!! ★",
			"SCORE: %d  |  BEST: %d\nMAX COMBO: x%d  |  MAX FEVER: %s\nFEVER LV.MAX CAP UNLOCKED!!\nKeep going in ENDLESS OVERDRIVE?" % [score, best_score, fever.max_combo, fever.get_level_tag(fever.max_level_reached)],
			true
		)
		return

	# Check Game Over
	if not board_logic.can_move():
		game_over = true
		fever.active = false
		_flush_best_score()
		audio.play_gameover()
		_show_modal(
			"GAME OVER",
			"FINAL SCORE: %d  |  BEST: %d\nMAX TILE: %d\nMAX COMBO: x%d  |  MAX FEVER: %s" % [score, best_score, board_logic.get_max_tile(), fever.max_combo, fever.get_level_tag(fever.max_level_reached)],
			false
		)


func _show_modal(title: String, stats: String, show_endless: bool) -> void:
	modal_title.text = title
	modal_stats.text = stats
	modal_secondary_btn.visible = show_endless
	modal_primary_btn.position.x = 60.0 if show_endless else 167.0

	# Reconnect button handlers cleanly
	for c in modal_primary_btn.pressed.get_connections():
		modal_primary_btn.pressed.disconnect(c["callable"])
	for c in modal_secondary_btn.pressed.get_connections():
		modal_secondary_btn.pressed.disconnect(c["callable"])

	modal_primary_btn.pressed.connect(_start_new_game)
	modal_secondary_btn.pressed.connect(func():
		endless_mode = true
		modal_layer.visible = false
	)
	modal_layer.visible = true


func _add_shake(amount: float) -> void:
	var cap := 5.0 if mild_fx else 14.0 # Hard cap keeps board readable!
	var mult := 0.45 if mild_fx else 1.0
	shake_strength = minf(cap, maxf(shake_strength, amount * mult))


func _on_fever_level_changed(new_level: int, old_level: int) -> void:
	audio.set_fever_state(new_level, fever.get_pitch_scale())
	bg_fx.fever_level = new_level
	juice_fx.fever_level = new_level

	for id in tile_views:
		var tv: TileView = tile_views[id]
		if is_instance_valid(tv):
			tv.fever_level = new_level
			tv.queue_redraw()

	if new_level > old_level:
		audio.play_fever_up(new_level)
		juice_fx.spawn_fever_celebration(new_level, fever.get_level_name(), fever.get_level_color(), fever.get_multiplier())
		_add_shake(6.0 + float(new_level) * 1.5)
	elif new_level < old_level and old_level >= 2:
		audio.play_fever_down()

	_update_hud_labels()


func _on_fever_cap_unlocked(new_cap: int, unlocked_by_tile: int) -> void:
	var cap_tag := fever.get_level_tag(new_cap)
	var col := FeverSystem.LEVEL_COLORS[new_cap]
	juice_fx.show_banner(
		"★ %d REACHED! CAP -> %s ★" % [unlocked_by_tile, cap_tag],
		"KEEP MERGING FAST TO CLIMB HIGHER!!",
		col,
		1.55
	)
	_update_hud_labels()


func _on_combo_updated(combo_val: int, _time_ratio: float) -> void:
	if combo_val > 0:
		combo_label.text = "COMBO x%d!!" % combo_val
		combo_label.add_theme_color_override("font_color", fever.get_level_color().lightened(0.25))
	else:
		combo_label.text = "MERGE FAST TO CHARGE FEVER!"
		combo_label.add_theme_color_override("font_color", Color(0.75, 0.80, 0.96))


func _update_hud_labels() -> void:
	var lv := fever.level
	var col := fever.get_level_color()
	var cap_tag := fever.get_level_tag(fever.level_cap)
	var next_tile := fever.get_next_unlock_tile()
	var cap_info := "[CAP: MAX]" if next_tile == 0 else ("[CAP: %s / NEXT: %d]" % [cap_tag, next_tile])
	fever_lv_label.text = "%s  %s  %s" % [fever.get_level_tag(lv), fever.get_level_name(), cap_info]
	fever_lv_label.add_theme_color_override("font_color", col)
	fever_mult_label.text = "SCORE x%.1f" % fever.get_multiplier()
	fever_mult_label.add_theme_color_override("font_color", col.lightened(0.2))

	if not audio.bgm_started:
		footer_label.text = "ARROW KEYS / WASD / SWIPE TO START BGM & PLAY!"
	elif lv == 0:
		footer_label.text = "CHAIN MERGES QUICKLY TO ACCELERATE BGM & UNLOCK FEVER!"
	elif lv >= fever.level_cap and next_tile > 0:
		footer_label.text = "CAP REACHED (%s)! MAKE [%d] TO UNLOCK NEXT FEVER LEVEL!!" % [cap_tag, next_tile]
	elif lv < 4:
		footer_label.text = "NICE RHYTHM!! KEEP MERGING TO STACK MORE BGM LAYERS!!"
	elif lv < FeverSystem.MAX_LEVEL:
		footer_label.text = "OVERDRIVE!! DON'T STOP — PUSH FOR 2048 & LV.MAX!!"
	else:
		footer_label.text = "★★★ LV.MAX OVERDRIVE!! 8.0x SCORE & 7/7 FULL RAVE BGM!! ★★★"


func _process(delta: float) -> void:
	# Micro-hitstop for weighty big merges
	if hitstop_timer > 0.0:
		hitstop_timer = maxf(0.0, hitstop_timer - delta)
		return

	# Sync beat pulse to background & juice layers
	bg_fx.beat_pulse = audio.beat_pulse
	juice_fx.beat_pulse = audio.beat_pulse

	# Live BPM & Layer readout (only update Label when changed)
	var bpm := int(round(audio.get_current_bpm()))
	var layer_cnt := fever.level + 1
	if bpm != _last_bpm_shown or layer_cnt != _last_layer_shown:
		_last_bpm_shown = bpm
		_last_layer_shown = layer_cnt
		bpm_label.text = "%d BPM  |  LAYERS %d/%d" % [bpm, layer_cnt, AudioManager.NUM_STEMS]

	# Debounced IndexedDB save (at most once every 4s instead of every merge)
	if _best_score_dirty:
		_save_cooldown -= delta
		if _save_cooldown <= 0.0:
			_flush_best_score()

	# Beat-reactive board border glow
	var lv_col := fever.get_level_color()
	if fever.level >= FeverSystem.MAX_LEVEL:
		lv_col = Color.from_hsv(fmod(Time.get_ticks_msec() * 0.0005, 1.0), 0.85, 1.0)
	var pulse_boost := audio.beat_pulse * (0.15 if mild_fx else 0.40)
	board_style.border_color = lv_col.lerp(Color(1, 1, 1), pulse_boost)

	# Smooth damped screen shake
	if shake_strength > 0.05:
		stage.position = Vector2(
			_rng.randf_range(-shake_strength, shake_strength),
			_rng.randf_range(-shake_strength, shake_strength)
		)
		shake_strength = lerpf(shake_strength, 0.0, minf(1.0, delta * 18.0))
	else:
		shake_strength = 0.0
		stage.position = Vector2.ZERO

	# Redraw Fever bar + EQ visualizer
	fever_bar_draw.queue_redraw()


func _on_mute_pressed() -> void:
	var is_muted := audio.toggle_mute()
	mute_btn.text = "BGM: OFF" if is_muted else "BGM: ON"


func _on_fx_mode_pressed() -> void:
	mild_fx = not mild_fx
	bg_fx.mild_fx = mild_fx
	juice_fx.mild_fx = mild_fx
	fx_btn.text = "FX: MILD" if mild_fx else "FX: MAX"


func _on_retry_pressed() -> void:
	_flush_best_score()
	_start_new_game()


func _flush_best_score() -> void:
	if not _best_score_dirty:
		return
	_best_score_dirty = false
	_save_cooldown = 4.0
	_save_best_score()


func _load_best_score() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		best_score = int(cfg.get_value("stats", "best_score", 0))


func _save_best_score() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "best_score", best_score)
	cfg.save(SAVE_PATH)
