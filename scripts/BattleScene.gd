class_name BattleScene
extends Node2D

signal return_to_menu
signal next_stage_requested(next_stage_index: int)

const WORLD_WIDTH: float = 2400.0
const ENEMY_BASE_X: float = 220.0
const ALLY_BASE_X: float = 2180.0
const LANE_Y: float = 515.0
const CANNON_CHARGE_TIME: float = 24.0
const CANNON_RANGE: float = 1150.0
const CANNON_DAMAGE: int = 180

const UNIT_SCENE: PackedScene = preload("res://scenes/Unit.tscn")

var stage_index: int = 0
var stage_data: Dictionary = {}

var ally_units: Array[Unit] = []
var enemy_units: Array[Unit] = []

var ally_base_max_hp: int = 2000
var ally_base_hp: int = 2000
var enemy_base_max_hp: int = 1600
var enemy_base_hp: int = 1600

var worker_level_idx: int = 0
var energy: float = 180.0
var cannon_charge: float = 0.45
var elapsed_time: float = 0.0
var battle_active: bool = true
var game_speed: float = 1.0
var boss_spawned: bool = false

var _unit_cooldowns: Array[float] = []
var _wave_states: Array[Dictionary] = []
var _dragging_camera: bool = false
var _last_drag_x: float = 0.0
var _shake_time: float = 0.0
var _shake_strength: float = 0.0
var _cannon_beam_timer: float = 0.0
var _reinforcement_timer: float = 0.0

# 動的構築するUI参照
var _unit_cards: Array[Dictionary] = []
var _energy_label: Label
var _stage_label: Label
var _worker_btn: Button
var _cannon_btn: Button
var _cannon_bar: ProgressBar
var _speed_btn: Button
var _mute_btn: Button
var _ally_hp_label: Label
var _enemy_hp_label: Label
var _ally_hp_bar: ProgressBar
var _enemy_hp_bar: ProgressBar
var _boss_banner: PanelContainer
var _result_overlay: ColorRect
var _result_title: Label
var _result_detail: Label
var _next_stage_btn: Button

@onready var camera: Camera2D = $Camera2D
@onready var background_sprite: Sprite2D = $World/Background
@onready var enemy_base_sprite: Sprite2D = $World/EnemyBase
@onready var ally_base_sprite: Sprite2D = $World/AllyBase
@onready var units_layer: Node2D = $World/UnitsLayer
@onready var effects_layer: Node2D = $World/EffectsLayer
@onready var cannon_beam: ColorRect = $World/CannonBeam
@onready var hud: CanvasLayer = $HUD

func setup_stage(p_stage_index: int) -> void:
	stage_index = clampi(p_stage_index, 0, GameData.STAGES.size() - 1)
	stage_data = GameData.STAGES[stage_index]

func _ready() -> void:
	if stage_data.is_empty():
		setup_stage(0)

	ally_base_max_hp = int(stage_data.get("ally_base_hp", 2000))
	ally_base_hp = ally_base_max_hp
	enemy_base_max_hp = int(stage_data.get("enemy_base_hp", 1600))
	enemy_base_hp = enemy_base_max_hp

	_unit_cooldowns.clear()
	for _u in GameData.ALLY_UNITS:
		_unit_cooldowns.append(0.0)

	_wave_states.clear()
	for w in stage_data.get("waves", []):
		_wave_states.append({
			"time": float(w["time"]),
			"enemy": str(w["enemy"]),
			"remaining": int(w["count"]),
			"interval": float(w["interval"]),
			"next_spawn": float(w["time"])
		})

	_setup_world_visuals()
	_build_hud()
	_update_hud()

	camera.position = Vector2(1680.0, 360.0)
	cannon_beam.visible = false

func _exit_tree() -> void:
	Engine.time_scale = 1.0

func is_battle_active() -> bool:
	return battle_active

func _setup_world_visuals() -> void:
	var bg_path: String = str(stage_data.get("background", ""))
	if bg_path != "" and ResourceLoader.exists(bg_path):
		background_sprite.texture = load(bg_path)
		var sz := background_sprite.texture.get_size()
		if sz.x > 0.0 and sz.y > 0.0:
			background_sprite.scale = Vector2(WORLD_WIDTH / sz.x, 720.0 / sz.y)
		background_sprite.position = Vector2(WORLD_WIDTH * 0.5, 360.0)

	if ResourceLoader.exists("res://assets/towers/enemy_base.png"):
		enemy_base_sprite.texture = load("res://assets/towers/enemy_base.png")
		_fit_sprite_height(enemy_base_sprite, 260.0)
	enemy_base_sprite.position = Vector2(ENEMY_BASE_X, LANE_Y - 115.0)

	if ResourceLoader.exists("res://assets/towers/ally_base.png"):
		ally_base_sprite.texture = load("res://assets/towers/ally_base.png")
		_fit_sprite_height(ally_base_sprite, 260.0)
	ally_base_sprite.position = Vector2(ALLY_BASE_X, LANE_Y - 115.0)

func _fit_sprite_height(sp: Sprite2D, target_h: float) -> void:
	if sp.texture == null:
		return
	var h := sp.texture.get_size().y
	if h > 0.0:
		var s := target_h / h
		sp.scale = Vector2(s, s)

func _build_hud() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(root)

	# --- トップバー ---
	var top_panel := PanelContainer.new()
	top_panel.offset_left = 12.0
	top_panel.offset_top = 10.0
	top_panel.offset_right = 1268.0
	top_panel.offset_bottom = 66.0
	top_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.08, 0.10, 0.18, 0.86), Color(0.42, 0.72, 1.0, 0.65), 10))
	root.add_child(top_panel)

	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 14)
	top_panel.add_child(top_hbox)

	_stage_label = Label.new()
	_stage_label.text = str(stage_data.get("name", "Stage 1"))
	_stage_label.add_theme_font_size_override("font_size", 20)
	_stage_label.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
	top_hbox.add_child(_stage_label)

	var spacer1 := Control.new()
	spacer1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hbox.add_child(spacer1)

	# 敵城・自城HP表示
	var hp_box := HBoxContainer.new()
	hp_box.add_theme_constant_override("separation", 16)
	top_hbox.add_child(hp_box)

	var e_box := VBoxContainer.new()
	_enemy_hp_label = Label.new()
	_enemy_hp_label.add_theme_font_size_override("font_size", 13)
	_enemy_hp_label.add_theme_color_override("font_color", Color(1.0, 0.62, 0.65))
	e_box.add_child(_enemy_hp_label)
	_enemy_hp_bar = ProgressBar.new()
	_enemy_hp_bar.custom_minimum_size = Vector2(160, 12)
	_enemy_hp_bar.show_percentage = false
	e_box.add_child(_enemy_hp_bar)
	hp_box.add_child(e_box)

	var a_box := VBoxContainer.new()
	_ally_hp_label = Label.new()
	_ally_hp_label.add_theme_font_size_override("font_size", 13)
	_ally_hp_label.add_theme_color_override("font_color", Color(0.55, 0.92, 1.0))
	a_box.add_child(_ally_hp_label)
	_ally_hp_bar = ProgressBar.new()
	_ally_hp_bar.custom_minimum_size = Vector2(160, 12)
	_ally_hp_bar.show_percentage = false
	a_box.add_child(_ally_hp_bar)
	hp_box.add_child(a_box)

	var spacer2 := Control.new()
	spacer2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hbox.add_child(spacer2)

	_energy_label = Label.new()
	_energy_label.add_theme_font_size_override("font_size", 22)
	_energy_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.32))
	top_hbox.add_child(_energy_label)

	_speed_btn = Button.new()
	_speed_btn.text = "1x"
	_speed_btn.custom_minimum_size = Vector2(54, 34)
	_speed_btn.pressed.connect(_on_toggle_speed)
	top_hbox.add_child(_speed_btn)

	_mute_btn = Button.new()
	_mute_btn.text = "SFX ON"
	_mute_btn.custom_minimum_size = Vector2(74, 34)
	_mute_btn.pressed.connect(_on_toggle_mute)
	top_hbox.add_child(_mute_btn)

	var menu_btn := Button.new()
	menu_btn.text = "メニュー"
	menu_btn.custom_minimum_size = Vector2(84, 34)
	menu_btn.pressed.connect(func() -> void:
		Engine.time_scale = 1.0
		return_to_menu.emit()
	)
	top_hbox.add_child(menu_btn)

	# --- カメラクイック移動ボタン ---
	var cam_box := HBoxContainer.new()
	cam_box.offset_left = 16.0
	cam_box.offset_top = 74.0
	cam_box.add_theme_constant_override("separation", 6)
	root.add_child(cam_box)

	var cam_targets := [
		{"label": "◀ 敵拠点", "x": 640.0},
		{"label": "● 中央前線", "x": 1200.0},
		{"label": "味方拠点 ▶", "x": 1760.0}
	]
	for ct in cam_targets:
		var b := Button.new()
		b.text = str(ct["label"])
		b.add_theme_font_size_override("font_size", 13)
		var target_x: float = float(ct["x"])
		b.pressed.connect(func() -> void: _tween_camera_to(target_x))
		cam_box.add_child(b)

	# --- ボトム操作ドック ---
	var dock := PanelContainer.new()
	dock.offset_left = 12.0
	dock.offset_top = 564.0
	dock.offset_right = 1268.0
	dock.offset_bottom = 710.0
	dock.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.08, 0.16, 0.90), Color(0.55, 0.72, 1.0, 0.75), 14))
	root.add_child(dock)

	var dock_hbox := HBoxContainer.new()
	dock_hbox.add_theme_constant_override("separation", 12)
	dock_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	dock.add_child(dock_hbox)

	# 左: エネルギー強化（働きシステム）
	_worker_btn = Button.new()
	_worker_btn.custom_minimum_size = Vector2(182, 122)
	_worker_btn.add_theme_font_size_override("font_size", 14)
	_worker_btn.pressed.connect(_on_upgrade_worker)
	dock_hbox.add_child(_worker_btn)

	# 中央: 5ユニット召喚カード
	_unit_cards.clear()
	for i in range(GameData.ALLY_UNITS.size()):
		var u_data: Dictionary = GameData.ALLY_UNITS[i]
		var card_btn := Button.new()
		card_btn.custom_minimum_size = Vector2(160, 122)
		card_btn.clip_contents = true
		var accent: Color = u_data["accent"]
		card_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.11, 0.14, 0.25, 0.95), accent, 10))
		card_btn.add_theme_stylebox_override("hover", _make_panel_style(Color(0.18, 0.22, 0.36, 0.98), Color.WHITE, 10))
		card_btn.add_theme_stylebox_override("disabled", _make_panel_style(Color(0.08, 0.09, 0.13, 0.75), Color(0.32, 0.34, 0.40, 0.5), 10))

		var card_idx := i
		card_btn.pressed.connect(func() -> void: _try_spawn_ally(card_idx))

		var vbox := VBoxContainer.new()
		vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox.add_theme_constant_override("separation", 2)
		card_btn.add_child(vbox)

		var tex_rect := TextureRect.new()
		tex_rect.custom_minimum_size = Vector2(54, 54)
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tex_path: String = str(u_data["texture"])
		if ResourceLoader.exists(tex_path):
			tex_rect.texture = load(tex_path)
		vbox.add_child(tex_rect)

		var name_lbl := Label.new()
		name_lbl.text = "[%d] %s" % [i + 1, str(u_data["name"])]
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.add_theme_font_size_override("font_size", 14)
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(name_lbl)

		var cost_lbl := Label.new()
		cost_lbl.text = "⚡ %d" % int(u_data["cost"])
		cost_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cost_lbl.add_theme_font_size_override("font_size", 15)
		cost_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.35))
		cost_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(cost_lbl)

		var cd_bar := ProgressBar.new()
		cd_bar.custom_minimum_size = Vector2(140, 8)
		cd_bar.show_percentage = false
		cd_bar.max_value = 1.0
		cd_bar.value = 0.0
		cd_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(cd_bar)

		dock_hbox.add_child(card_btn)
		_unit_cards.append({
			"button": card_btn,
			"cd_bar": cd_bar,
			"cost_lbl": cost_lbl
		})

	# 右: スターライト砲（必殺砲）
	var cannon_box := VBoxContainer.new()
	cannon_box.custom_minimum_size = Vector2(182, 122)
	cannon_box.alignment = BoxContainer.ALIGNMENT_CENTER
	cannon_box.add_theme_constant_override("separation", 6)
	dock_hbox.add_child(cannon_box)

	_cannon_btn = Button.new()
	_cannon_btn.custom_minimum_size = Vector2(182, 96)
	_cannon_btn.add_theme_font_size_override("font_size", 15)
	_cannon_btn.pressed.connect(_on_fire_cannon)
	cannon_box.add_child(_cannon_btn)

	_cannon_bar = ProgressBar.new()
	_cannon_bar.custom_minimum_size = Vector2(182, 16)
	_cannon_bar.max_value = 1.0
	_cannon_bar.show_percentage = false
	cannon_box.add_child(_cannon_bar)

	# --- ボス警告バナー ---
	_boss_banner = PanelContainer.new()
	_boss_banner.visible = false
	_boss_banner.offset_left = 290.0
	_boss_banner.offset_top = 180.0
	_boss_banner.offset_right = 990.0
	_boss_banner.offset_bottom = 268.0
	_boss_banner.add_theme_stylebox_override("panel", _make_panel_style(Color(0.55, 0.06, 0.12, 0.92), Color(1.0, 0.78, 0.25), 12))
	root.add_child(_boss_banner)

	var boss_lbl := Label.new()
	boss_lbl.text = "⚠ WARNING! BOSS APPROACHING! ⚠"
	boss_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	boss_lbl.add_theme_font_size_override("font_size", 30)
	boss_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.45))
	_boss_banner.add_child(boss_lbl)

	# --- 勝敗リザルトモーダル ---
	_result_overlay = ColorRect.new()
	_result_overlay.visible = false
	_result_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result_overlay.color = Color(0.03, 0.04, 0.10, 0.78)
	root.add_child(_result_overlay)

	var modal := PanelContainer.new()
	modal.offset_left = 360.0
	modal.offset_top = 160.0
	modal.offset_right = 920.0
	modal.offset_bottom = 520.0
	modal.add_theme_stylebox_override("panel", _make_panel_style(Color(0.10, 0.12, 0.22, 0.98), Color(0.65, 0.85, 1.0), 16))
	_result_overlay.add_child(modal)

	var m_vbox := VBoxContainer.new()
	m_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	m_vbox.add_theme_constant_override("separation", 20)
	modal.add_child(m_vbox)

	_result_title = Label.new()
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_title.add_theme_font_size_override("font_size", 46)
	m_vbox.add_child(_result_title)

	_result_detail = Label.new()
	_result_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_detail.add_theme_font_size_override("font_size", 18)
	m_vbox.add_child(_result_detail)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 16)
	m_vbox.add_child(btn_row)

	_next_stage_btn = Button.new()
	_next_stage_btn.text = "次のステージへ ▶"
	_next_stage_btn.custom_minimum_size = Vector2(170, 48)
	_next_stage_btn.pressed.connect(func() -> void:
		Engine.time_scale = 1.0
		next_stage_requested.emit(stage_index + 1)
	)
	btn_row.add_child(_next_stage_btn)

	var retry_btn := Button.new()
	retry_btn.text = "リトライ"
	retry_btn.custom_minimum_size = Vector2(130, 48)
	retry_btn.pressed.connect(func() -> void:
		Engine.time_scale = 1.0
		next_stage_requested.emit(stage_index)
	)
	btn_row.add_child(retry_btn)

	var title_btn := Button.new()
	title_btn.text = "ステージ選択"
	title_btn.custom_minimum_size = Vector2(140, 48)
	title_btn.pressed.connect(func() -> void:
		Engine.time_scale = 1.0
		return_to_menu.emit()
	)
	btn_row.add_child(title_btn)

func _make_panel_style(bg: Color, border: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb

func _unhandled_input(event: InputEvent) -> void:
	if not battle_active:
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and event.position.y > 70.0 and event.position.y < 560.0:
			_dragging_camera = true
			_last_drag_x = event.position.x
		else:
			_dragging_camera = false
	elif event is InputEventMouseMotion and _dragging_camera:
		var dx: float = event.position.x - _last_drag_x
		_last_drag_x = event.position.x
		camera.position.x = clampf(camera.position.x - dx * 1.2, 640.0, WORLD_WIDTH - 640.0)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1: _try_spawn_ally(0)
			KEY_2: _try_spawn_ally(1)
			KEY_3: _try_spawn_ally(2)
			KEY_4: _try_spawn_ally(3)
			KEY_5: _try_spawn_ally(4)
			KEY_W: _on_upgrade_worker()
			KEY_SPACE: _on_fire_cannon()

func _process(delta: float) -> void:
	# カメラキーボード移動
	var cam_dir := 0.0
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
		cam_dir -= 1.0
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
		cam_dir += 1.0
	if cam_dir != 0.0:
		camera.position.x = clampf(camera.position.x + cam_dir * 720.0 * delta, 640.0, WORLD_WIDTH - 640.0)

	# 画面シェイク
	if _shake_time > 0.0:
		_shake_time = maxf(0.0, _shake_time - delta)
		camera.offset = Vector2(randf_range(-_shake_strength, _shake_strength), randf_range(-_shake_strength, _shake_strength))
	else:
		camera.offset = Vector2.ZERO

	# 必殺砲ビーム表示
	if _cannon_beam_timer > 0.0:
		_cannon_beam_timer -= delta
		cannon_beam.modulate.a = clampf(_cannon_beam_timer / 0.45, 0.0, 1.0)
		if _cannon_beam_timer <= 0.0:
			cannon_beam.visible = false

	if not battle_active:
		return

	elapsed_time += delta

	# エネルギー自動回復
	var w_info: Dictionary = GameData.WORKER_LEVELS[worker_level_idx]
	energy = minf(float(w_info["max_energy"]), energy + float(w_info["rate"]) * delta)

	# 必殺砲チャージ
	cannon_charge = minf(1.0, cannon_charge + delta / CANNON_CHARGE_TIME)

	# ユニットクールダウン更新
	for i in range(_unit_cooldowns.size()):
		if _unit_cooldowns[i] > 0.0:
			_unit_cooldowns[i] = maxf(0.0, _unit_cooldowns[i] - delta)

	# 敵ウェーブ処理
	_process_enemy_waves(delta)
	_cleanup_dead_refs()
	_update_hud()

func _process_enemy_waves(delta: float) -> void:
	for w in _wave_states:
		if int(w["remaining"]) > 0 and elapsed_time >= float(w["next_spawn"]):
			_spawn_enemy(str(w["enemy"]))
			w["remaining"] = int(w["remaining"]) - 1
			w["next_spawn"] = elapsed_time + float(w["interval"])

	# 全ウェーブ終了後は定期的に増援を出して戦闘を継続
	var all_done := true
	for w in _wave_states:
		if int(w["remaining"]) > 0:
			all_done = false
			break
	if all_done and enemy_units.size() < 12:
		_reinforcement_timer += delta
		if _reinforcement_timer >= 8.5:
			_reinforcement_timer = 0.0
			_spawn_enemy("slime_drone")

func _try_spawn_ally(index: int) -> void:
	if not battle_active or index < 0 or index >= GameData.ALLY_UNITS.size():
		return
	var data: Dictionary = GameData.ALLY_UNITS[index]
	var cost: float = float(data["cost"])
	if energy < cost or _unit_cooldowns[index] > 0.0:
		return

	energy -= cost
	_unit_cooldowns[index] = float(data["cooldown"])
	var spawn_pos := Vector2(ALLY_BASE_X - 68.0, LANE_Y + randf_range(-20.0, 22.0))
	var unit: Unit = UNIT_SCENE.instantiate()
	units_layer.add_child(unit)
	unit.setup(Unit.Team.ALLY, data, self, spawn_pos)
	unit.died.connect(_on_unit_died)
	ally_units.append(unit)
	SoundManager.play("spawn")

func _spawn_enemy(enemy_id: String) -> void:
	if not GameData.ENEMY_UNITS.has(enemy_id):
		return
	var data: Dictionary = GameData.ENEMY_UNITS[enemy_id]
	var spawn_pos := Vector2(ENEMY_BASE_X + 74.0, LANE_Y + randf_range(-20.0, 22.0))
	var unit: Unit = UNIT_SCENE.instantiate()
	units_layer.add_child(unit)
	unit.setup(Unit.Team.ENEMY, data, self, spawn_pos)
	unit.died.connect(_on_unit_died)
	enemy_units.append(unit)

func _on_unit_died(unit: Unit) -> void:
	if unit.team == Unit.Team.ENEMY:
		var w_info: Dictionary = GameData.WORKER_LEVELS[worker_level_idx]
		energy = minf(float(w_info["max_energy"]), energy + float(unit.reward))
		enemy_units.erase(unit)
	else:
		ally_units.erase(unit)

func _cleanup_dead_refs() -> void:
	ally_units = ally_units.filter(func(u: Unit) -> bool: return is_instance_valid(u))
	enemy_units = enemy_units.filter(func(u: Unit) -> bool: return is_instance_valid(u))

func damage_base(target_team: Unit.Team, amount: int) -> void:
	if not battle_active:
		return
	if target_team == Unit.Team.ENEMY:
		enemy_base_hp = max(0, enemy_base_hp - amount)
		_shake_screen(0.12, 5.0)
		_flash_sprite(enemy_base_sprite)
		_check_boss_trigger()
		if enemy_base_hp <= 0:
			_finish_battle(true)
	else:
		ally_base_hp = max(0, ally_base_hp - amount)
		_shake_screen(0.15, 7.0)
		_flash_sprite(ally_base_sprite)
		if ally_base_hp <= 0:
			_finish_battle(false)

func _check_boss_trigger() -> void:
	if boss_spawned:
		return
	var trigger_ratio: float = float(stage_data.get("boss_trigger_hp_ratio", 0.0))
	var boss_id: String = str(stage_data.get("boss_enemy", ""))
	if trigger_ratio <= 0.0 or boss_id == "":
		return
	var ratio := float(enemy_base_hp) / float(max(enemy_base_max_hp, 1))
	if ratio <= trigger_ratio:
		boss_spawned = true
		_spawn_enemy(boss_id)
		SoundManager.play("boss")
		_shake_screen(0.45, 14.0)
		# にゃんこ大戦争風のボス衝撃波ノックバック
		for ally in ally_units:
			if is_instance_valid(ally):
				ally.trigger_knockback(260.0)
		_boss_banner.visible = true
		var tw := create_tween()
		tw.tween_interval(2.4)
		tw.tween_callback(func() -> void: _boss_banner.visible = false)

func _on_upgrade_worker() -> void:
	if not battle_active or worker_level_idx >= GameData.WORKER_LEVELS.size() - 1:
		return
	var cost: float = float(GameData.WORKER_LEVELS[worker_level_idx]["upgrade_cost"])
	if energy < cost:
		return
	energy -= cost
	worker_level_idx += 1
	SoundManager.play("upgrade")

func _on_fire_cannon() -> void:
	if not battle_active or cannon_charge < 1.0:
		return
	cannon_charge = 0.0
	SoundManager.play("cannon")
	_shake_screen(0.35, 12.0)

	cannon_beam.visible = true
	cannon_beam.position = Vector2(ALLY_BASE_X - CANNON_RANGE, LANE_Y - 110.0)
	cannon_beam.size = Vector2(CANNON_RANGE, 74.0)
	cannon_beam.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_cannon_beam_timer = 0.45

	for enemy in enemy_units:
		if is_instance_valid(enemy) and enemy.state != Unit.State.DEAD:
			if ALLY_BASE_X - enemy.position.x <= CANNON_RANGE:
				enemy.take_damage(CANNON_DAMAGE, true)
				HitEffect.spawn_hit(effects_layer, enemy.position + Vector2(0.0, -70.0), "nova", Color(0.35, 0.92, 1.0))

func _on_toggle_speed() -> void:
	game_speed = 2.0 if is_equal_approx(game_speed, 1.0) else 1.0
	Engine.time_scale = game_speed
	_speed_btn.text = "2x" if game_speed > 1.5 else "1x"

func _on_toggle_mute() -> void:
	SoundManager.set_muted(not SoundManager.is_muted())
	_mute_btn.text = "SFX OFF" if SoundManager.is_muted() else "SFX ON"

func _tween_camera_to(target_x: float) -> void:
	var clamped := clampf(target_x, 640.0, WORLD_WIDTH - 640.0)
	var tw := create_tween()
	tw.tween_property(camera, "position:x", clamped, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _shake_screen(duration: float, strength: float) -> void:
	_shake_time = maxf(_shake_time, duration)
	_shake_strength = maxf(_shake_strength, strength)

func _flash_sprite(sp: Sprite2D) -> void:
	sp.modulate = Color(1.8, 0.75, 0.75, 1.0)
	var tw := create_tween()
	tw.tween_property(sp, "modulate", Color.WHITE, 0.14)

func _update_hud() -> void:
	var w_info: Dictionary = GameData.WORKER_LEVELS[worker_level_idx]
	var max_e: int = int(w_info["max_energy"])
	_energy_label.text = "⚡ %d / %d" % [int(energy), max_e]

	_enemy_hp_label.text = "敵拠点 %d / %d" % [enemy_base_hp, enemy_base_max_hp]
	_enemy_hp_bar.max_value = enemy_base_max_hp
	_enemy_hp_bar.value = enemy_base_hp

	_ally_hp_label.text = "味方拠点 %d / %d" % [ally_base_hp, ally_base_max_hp]
	_ally_hp_bar.max_value = ally_base_max_hp
	_ally_hp_bar.value = ally_base_hp

	# 働き強化ボタン
	if worker_level_idx >= GameData.WORKER_LEVELS.size() - 1:
		_worker_btn.text = "[W] エネルギー炉\nLv.MAX"
		_worker_btn.disabled = true
	else:
		var up_cost: int = int(w_info["upgrade_cost"])
		_worker_btn.text = "[W] エネルギー炉\nLv.%d → %d\n⚡ %d" % [worker_level_idx + 1, worker_level_idx + 2, up_cost]
		_worker_btn.disabled = energy < float(up_cost)

	# ユニットカード更新
	for i in range(GameData.ALLY_UNITS.size()):
		var u_data: Dictionary = GameData.ALLY_UNITS[i]
		var card: Dictionary = _unit_cards[i]
		var btn: Button = card["button"]
		var cd_bar: ProgressBar = card["cd_bar"]
		var cd: float = _unit_cooldowns[i]
		var max_cd: float = maxf(float(u_data["cooldown"]), 0.01)
		cd_bar.value = 1.0 - (cd / max_cd)
		btn.disabled = energy < float(u_data["cost"]) or cd > 0.0

	# 必殺砲更新
	_cannon_bar.value = cannon_charge
	if cannon_charge >= 1.0:
		_cannon_btn.text = "[Space]\n★ スターライト砲 ★\n発射可能！"
		_cannon_btn.disabled = false
	else:
		_cannon_btn.text = "[Space]\nスターライト砲\nチャージ %d%%" % int(cannon_charge * 100.0)
		_cannon_btn.disabled = true

func _finish_battle(victory: bool) -> void:
	battle_active = false
	Engine.time_scale = 1.0
	_result_overlay.visible = true
	if victory:
		SoundManager.play("victory")
		_result_title.text = "★ VICTORY! ★"
		_result_title.add_theme_color_override("font_color", Color(1.0, 0.90, 0.35))
		_result_detail.text = "%s を制圧しました！\nクリアタイム: %.1f 秒" % [str(stage_data.get("name", "")), elapsed_time]
		_next_stage_btn.visible = stage_index < GameData.STAGES.size() - 1
	else:
		SoundManager.play("defeat")
		_result_title.text = "DEFEAT..."
		_result_title.add_theme_color_override("font_color", Color(1.0, 0.42, 0.48))
		_result_detail.text = "味方拠点が破壊されました。\nエネルギー炉を強化して再挑戦しましょう！"
		_next_stage_btn.visible = false
