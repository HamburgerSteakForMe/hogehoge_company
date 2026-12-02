class_name BattleScene
extends Node2D

signal return_to_menu
signal next_stage_requested(next_stage_index: int)
signal stage_cleared(cleared_stage_index: int)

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
var active_boss: Unit = null

var ally_base_max_hp: int = 2000
var ally_base_hp: int = 2000
var enemy_base_max_hp: int = 1600
var enemy_base_hp: int = 1600

var worker_level_idx: int = 0
var energy: float = 180.0
var cannon_charge: float = 0.45
var elapsed_time: float = 0.0
var defeated_count: int = 0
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

# リッチUI参照
var _unit_cards: Array[Dictionary] = []
var _energy_label: Label
var _energy_rate_label: Label
var _energy_bar: ProgressBar
var _stage_label: Label
var _stats_label: Label
var _worker_btn: Button
var _cannon_btn: Button
var _cannon_bar: ProgressBar
var _speed_btn: Button
var _mute_btn: Button
var _ally_hp_label: Label
var _enemy_hp_label: Label
var _ally_hp_bar: ProgressBar
var _enemy_hp_bar: ProgressBar
var _boss_hp_panel: PanelContainer
var _boss_hp_label: Label
var _boss_hp_bar: ProgressBar
var _boss_banner: PanelContainer
var _cannon_banner: PanelContainer
var _screen_flash: ColorRect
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

	# 画面フラッシュ演出用オーバーレイ
	_screen_flash = ColorRect.new()
	_screen_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen_flash.color = Color(0.75, 0.95, 1.0, 0.0)
	root.add_child(_screen_flash)

	# --- トップバー ---
	var top_panel := PanelContainer.new()
	top_panel.offset_left = 12.0
	top_panel.offset_top = 8.0
	top_panel.offset_right = 1268.0
	top_panel.offset_bottom = 68.0
	top_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.07, 0.09, 0.17, 0.90), Color(0.42, 0.76, 1.0, 0.72), 12))
	root.add_child(top_panel)

	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 12)
	top_panel.add_child(top_hbox)

	var title_vbox := VBoxContainer.new()
	title_vbox.add_theme_constant_override("separation", 0)
	_stage_label = Label.new()
	_stage_label.text = str(stage_data.get("name", "Stage 1"))
	_stage_label.add_theme_font_size_override("font_size", 18)
	_stage_label.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0))
	title_vbox.add_child(_stage_label)

	_stats_label = Label.new()
	_stats_label.text = "TIME 00:00  |  撃破 0  |  出撃 0"
	_stats_label.add_theme_font_size_override("font_size", 12)
	_stats_label.add_theme_color_override("font_color", Color(0.70, 0.80, 0.95))
	title_vbox.add_child(_stats_label)
	top_hbox.add_child(title_vbox)

	var spacer1 := Control.new()
	spacer1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hbox.add_child(spacer1)

	# 敵城・自城HPメーター
	var hp_box := HBoxContainer.new()
	hp_box.add_theme_constant_override("separation", 14)
	top_hbox.add_child(hp_box)

	var e_box := VBoxContainer.new()
	e_box.add_theme_constant_override("separation", 2)
	_enemy_hp_label = Label.new()
	_enemy_hp_label.add_theme_font_size_override("font_size", 12)
	_enemy_hp_label.add_theme_color_override("font_color", Color(1.0, 0.62, 0.65))
	e_box.add_child(_enemy_hp_label)
	_enemy_hp_bar = _make_styled_bar(168, 14, Color(0.95, 0.25, 0.34))
	e_box.add_child(_enemy_hp_bar)
	hp_box.add_child(e_box)

	var a_box := VBoxContainer.new()
	a_box.add_theme_constant_override("separation", 2)
	_ally_hp_label = Label.new()
	_ally_hp_label.add_theme_font_size_override("font_size", 12)
	_ally_hp_label.add_theme_color_override("font_color", Color(0.52, 0.92, 1.0))
	a_box.add_child(_ally_hp_label)
	_ally_hp_bar = _make_styled_bar(168, 14, Color(0.24, 0.84, 1.0))
	a_box.add_child(_ally_hp_bar)
	hp_box.add_child(a_box)

	var spacer2 := Control.new()
	spacer2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hbox.add_child(spacer2)

	# エネルギーゲージ＆回復速度
	var energy_box := VBoxContainer.new()
	energy_box.add_theme_constant_override("separation", 2)
	var e_top := HBoxContainer.new()
	e_top.add_theme_constant_override("separation", 8)
	_energy_label = Label.new()
	_energy_label.add_theme_font_size_override("font_size", 18)
	_energy_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.32))
	e_top.add_child(_energy_label)
	_energy_rate_label = Label.new()
	_energy_rate_label.add_theme_font_size_override("font_size", 12)
	_energy_rate_label.add_theme_color_override("font_color", Color(0.62, 0.95, 0.68))
	e_top.add_child(_energy_rate_label)
	energy_box.add_child(e_top)
	_energy_bar = _make_styled_bar(178, 10, Color(1.0, 0.84, 0.24))
	energy_box.add_child(_energy_bar)
	top_hbox.add_child(energy_box)

	_speed_btn = Button.new()
	_speed_btn.text = "1x"
	_speed_btn.custom_minimum_size = Vector2(52, 36)
	_speed_btn.pressed.connect(_on_toggle_speed)
	top_hbox.add_child(_speed_btn)

	_mute_btn = Button.new()
	_mute_btn.text = "SFX ON"
	_mute_btn.custom_minimum_size = Vector2(72, 36)
	_mute_btn.pressed.connect(_on_toggle_mute)
	top_hbox.add_child(_mute_btn)

	var menu_btn := Button.new()
	menu_btn.text = "メニュー"
	menu_btn.custom_minimum_size = Vector2(82, 36)
	menu_btn.pressed.connect(func() -> void:
		Engine.time_scale = 1.0
		return_to_menu.emit()
	)
	top_hbox.add_child(menu_btn)

	# --- セカンド行: クイックカメラボタン + インタラクティブ戦場ミニマップ ---
	var sub_hbox := HBoxContainer.new()
	sub_hbox.offset_left = 16.0
	sub_hbox.offset_top = 74.0
	sub_hbox.offset_right = 1264.0
	sub_hbox.offset_bottom = 112.0
	sub_hbox.add_theme_constant_override("separation", 10)
	root.add_child(sub_hbox)

	var cam_targets := [
		{"label": "◀ 敵拠点", "x": 640.0},
		{"label": "● 中央", "x": 1200.0},
		{"label": "味方拠点 ▶", "x": 1760.0}
	]
	for ct in cam_targets:
		var b := Button.new()
		b.text = str(ct["label"])
		b.add_theme_font_size_override("font_size", 12)
		b.custom_minimum_size = Vector2(88, 32)
		var target_x: float = float(ct["x"])
		b.pressed.connect(func() -> void: _tween_camera_to(target_x))
		sub_hbox.add_child(b)

	var minimap := BattleMinimap.new()
	minimap.setup(self)
	minimap.jump_requested.connect(func(wx: float) -> void:
		camera.position.x = clampf(wx, 640.0, WORLD_WIDTH - 640.0)
	)
	sub_hbox.add_child(minimap)

	var sub_spacer := Control.new()
	sub_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub_hbox.add_child(sub_spacer)

	# ボス専用HPバー（ボス登場時のみ表示）
	_boss_hp_panel = PanelContainer.new()
	_boss_hp_panel.visible = false
	_boss_hp_panel.custom_minimum_size = Vector2(360, 36)
	_boss_hp_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.28, 0.04, 0.08, 0.92), Color(1.0, 0.42, 0.35), 8))
	sub_hbox.add_child(_boss_hp_panel)

	var boss_v := VBoxContainer.new()
	boss_v.add_theme_constant_override("separation", 2)
	_boss_hp_label = Label.new()
	_boss_hp_label.add_theme_font_size_override("font_size", 12)
	_boss_hp_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.55))
	boss_v.add_child(_boss_hp_label)
	_boss_hp_bar = _make_styled_bar(336, 12, Color(1.0, 0.25, 0.22))
	boss_v.add_child(_boss_hp_bar)
	_boss_hp_panel.add_child(boss_v)

	# --- ボトム操作ドック ---
	var dock := PanelContainer.new()
	dock.offset_left = 12.0
	dock.offset_top = 556.0
	dock.offset_right = 1268.0
	dock.offset_bottom = 712.0
	dock.add_theme_stylebox_override("panel", _make_panel_style(Color(0.05, 0.07, 0.15, 0.92), Color(0.52, 0.76, 1.0, 0.78), 16))
	root.add_child(dock)

	var dock_hbox := HBoxContainer.new()
	dock_hbox.add_theme_constant_override("separation", 10)
	dock_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	dock.add_child(dock_hbox)

	# 左: エネルギー強化（働きシステム）
	_worker_btn = Button.new()
	_worker_btn.custom_minimum_size = Vector2(182, 134)
	_worker_btn.add_theme_font_size_override("font_size", 14)
	_worker_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.10, 0.16, 0.28, 0.96), Color(0.35, 0.92, 0.65), 12))
	_worker_btn.add_theme_stylebox_override("hover", _make_panel_style(Color(0.16, 0.26, 0.42, 0.98), Color(0.65, 1.0, 0.82), 12))
	_worker_btn.add_theme_stylebox_override("disabled", _make_panel_style(Color(0.08, 0.09, 0.14, 0.78), Color(0.28, 0.32, 0.40, 0.55), 12))
	_worker_btn.pressed.connect(_on_upgrade_worker)
	dock_hbox.add_child(_worker_btn)

	# 中央: 5ユニット召喚リッチカード
	_unit_cards.clear()
	for i in range(GameData.ALLY_UNITS.size()):
		var u_data: Dictionary = GameData.ALLY_UNITS[i]
		var card_btn := Button.new()
		card_btn.custom_minimum_size = Vector2(164, 134)
		card_btn.clip_contents = true
		card_btn.tooltip_text = "%s（%s）\nHP: %d  |  攻撃: %d  |  射程: %d  |  %s\n%s" % [
			str(u_data["name"]),
			str(u_data["role"]),
			int(u_data["hp"]),
			int(u_data["atk"]),
			int(u_data["range"]),
			"範囲攻撃" if bool(u_data["aoe"]) else "単体攻撃",
			str(u_data["desc"])
		]
		var accent: Color = u_data["accent"]
		card_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.10, 0.13, 0.25, 0.96), accent, 12))
		card_btn.add_theme_stylebox_override("hover", _make_panel_style(Color(0.18, 0.24, 0.42, 0.98), Color.WHITE, 12))
		card_btn.add_theme_stylebox_override("disabled", _make_panel_style(Color(0.07, 0.08, 0.13, 0.78), Color(0.28, 0.30, 0.38, 0.50), 12))

		var card_idx := i
		card_btn.pressed.connect(func() -> void: _try_spawn_ally(card_idx))

		var vbox := VBoxContainer.new()
		vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox.add_theme_constant_override("separation", 2)
		card_btn.add_child(vbox)

		# レアリティ＆属性ヘッダー
		var header := HBoxContainer.new()
		header.alignment = BoxContainer.ALIGNMENT_CENTER
		header.add_theme_constant_override("separation", 6)
		header.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(header)

		var rarity_lbl := Label.new()
		rarity_lbl.text = str(u_data.get("rarity", "N"))
		rarity_lbl.add_theme_font_size_override("font_size", 11)
		rarity_lbl.add_theme_color_override("font_color", _rarity_color(str(u_data.get("rarity", "N"))))
		rarity_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		header.add_child(rarity_lbl)

		var tag_lbl := Label.new()
		tag_lbl.text = "範囲" if bool(u_data["aoe"]) else "単体"
		tag_lbl.add_theme_font_size_override("font_size", 11)
		tag_lbl.add_theme_color_override("font_color", Color(0.78, 0.86, 1.0))
		tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		header.add_child(tag_lbl)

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
		name_lbl.add_theme_font_size_override("font_size", 13)
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(name_lbl)

		var cost_lbl := Label.new()
		cost_lbl.text = "⚡ %d" % int(u_data["cost"])
		cost_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cost_lbl.add_theme_font_size_override("font_size", 14)
		cost_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.35))
		cost_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(cost_lbl)

		var cd_bar := _make_styled_bar(142, 7, accent)
		cd_bar.max_value = 1.0
		cd_bar.value = 1.0
		cd_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(cd_bar)

		# クールダウン中のシャッターオーバーレイ＆秒数表示
		var cd_overlay := ColorRect.new()
		cd_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		cd_overlay.color = Color(0.03, 0.04, 0.09, 0.65)
		cd_overlay.visible = false
		cd_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_btn.add_child(cd_overlay)

		var cd_text := Label.new()
		cd_text.set_anchors_preset(Control.PRESET_FULL_RECT)
		cd_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cd_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cd_text.add_theme_font_size_override("font_size", 24)
		cd_text.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0))
		cd_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cd_overlay.add_child(cd_text)

		dock_hbox.add_child(card_btn)
		_unit_cards.append({
			"button": card_btn,
			"cd_bar": cd_bar,
			"cd_overlay": cd_overlay,
			"cd_text": cd_text,
			"cost_lbl": cost_lbl
		})

	# 右: スターライト砲（必殺砲）
	var cannon_box := VBoxContainer.new()
	cannon_box.custom_minimum_size = Vector2(182, 134)
	cannon_box.alignment = BoxContainer.ALIGNMENT_CENTER
	cannon_box.add_theme_constant_override("separation", 6)
	dock_hbox.add_child(cannon_box)

	_cannon_btn = Button.new()
	_cannon_btn.custom_minimum_size = Vector2(182, 108)
	_cannon_btn.add_theme_font_size_override("font_size", 15)
	_cannon_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.12, 0.22, 0.38, 0.96), Color(0.45, 0.95, 1.0), 12))
	_cannon_btn.add_theme_stylebox_override("hover", _make_panel_style(Color(0.20, 0.34, 0.56, 0.98), Color(1.0, 0.95, 0.45), 12))
	_cannon_btn.add_theme_stylebox_override("disabled", _make_panel_style(Color(0.08, 0.09, 0.14, 0.78), Color(0.28, 0.32, 0.40, 0.55), 12))
	_cannon_btn.pressed.connect(_on_fire_cannon)
	cannon_box.add_child(_cannon_btn)

	_cannon_bar = _make_styled_bar(182, 16, Color(0.32, 0.92, 1.0))
	_cannon_bar.max_value = 1.0
	cannon_box.add_child(_cannon_bar)

	# --- ボス警告バナー ---
	_boss_banner = PanelContainer.new()
	_boss_banner.visible = false
	_boss_banner.offset_left = 290.0
	_boss_banner.offset_top = 180.0
	_boss_banner.offset_right = 990.0
	_boss_banner.offset_bottom = 268.0
	_boss_banner.add_theme_stylebox_override("panel", _make_panel_style(Color(0.55, 0.06, 0.12, 0.94), Color(1.0, 0.78, 0.25), 12))
	root.add_child(_boss_banner)

	var boss_lbl := Label.new()
	boss_lbl.text = "⚠ WARNING! BOSS APPROACHING! ⚠"
	boss_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	boss_lbl.add_theme_font_size_override("font_size", 30)
	boss_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.45))
	_boss_banner.add_child(boss_lbl)

	# --- 必殺砲カットインバナー ---
	_cannon_banner = PanelContainer.new()
	_cannon_banner.visible = false
	_cannon_banner.offset_left = 300.0
	_cannon_banner.offset_top = 200.0
	_cannon_banner.offset_right = 980.0
	_cannon_banner.offset_bottom = 276.0
	_cannon_banner.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.20, 0.42, 0.92), Color(0.55, 0.96, 1.0), 12))
	root.add_child(_cannon_banner)

	var cannon_lbl := Label.new()
	cannon_lbl.text = "★ STARLIGHT CANNON FIRE!! ★"
	cannon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cannon_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cannon_lbl.add_theme_font_size_override("font_size", 30)
	cannon_lbl.add_theme_color_override("font_color", Color(0.75, 0.98, 1.0))
	_cannon_banner.add_child(cannon_lbl)

	# --- 勝敗リザルトモーダル ---
	_result_overlay = ColorRect.new()
	_result_overlay.visible = false
	_result_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result_overlay.color = Color(0.03, 0.04, 0.10, 0.78)
	root.add_child(_result_overlay)

	var modal := PanelContainer.new()
	modal.offset_left = 340.0
	modal.offset_top = 150.0
	modal.offset_right = 940.0
	modal.offset_bottom = 530.0
	modal.add_theme_stylebox_override("panel", _make_panel_style(Color(0.09, 0.11, 0.22, 0.98), Color(0.65, 0.85, 1.0), 18))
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

func _rarity_color(rarity: String) -> Color:
	match rarity:
		"UR": return Color(1.0, 0.55, 0.88)
		"SSR": return Color(1.0, 0.86, 0.32)
		"SR": return Color(0.82, 0.58, 1.0)
		"R": return Color(0.38, 0.92, 1.0)
		_: return Color(0.78, 0.86, 0.96)

func _make_styled_bar(w: int, h: int, fill_col: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(w, h)
	bar.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.10, 0.18, 0.95)
	bg.set_corner_radius_all(4)
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_col
	fill.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	return bar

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
		if event.pressed and event.position.y > 115.0 and event.position.y < 554.0:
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

func _spawn_enemy(enemy_id: String, is_boss: bool = false) -> Unit:
	if not GameData.ENEMY_UNITS.has(enemy_id):
		return null
	var data: Dictionary = GameData.ENEMY_UNITS[enemy_id]
	var spawn_pos := Vector2(ENEMY_BASE_X + 74.0, LANE_Y + randf_range(-20.0, 22.0))
	var unit: Unit = UNIT_SCENE.instantiate()
	units_layer.add_child(unit)
	unit.setup(Unit.Team.ENEMY, data, self, spawn_pos)
	unit.died.connect(_on_unit_died)
	enemy_units.append(unit)
	if is_boss:
		active_boss = unit
	return unit

func _on_unit_died(unit: Unit) -> void:
	if unit.team == Unit.Team.ENEMY:
		defeated_count += 1
		var w_info: Dictionary = GameData.WORKER_LEVELS[worker_level_idx]
		energy = minf(float(w_info["max_energy"]), energy + float(unit.reward))
		enemy_units.erase(unit)
		if unit == active_boss:
			active_boss = null
	else:
		ally_units.erase(unit)

func _cleanup_dead_refs() -> void:
	ally_units = ally_units.filter(func(u: Unit) -> bool: return is_instance_valid(u))
	enemy_units = enemy_units.filter(func(u: Unit) -> bool: return is_instance_valid(u))
	if active_boss != null and not is_instance_valid(active_boss):
		active_boss = null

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
		_spawn_enemy(boss_id, true)
		SoundManager.play("boss")
		_shake_screen(0.45, 14.0)
		_trigger_flash(Color(1.0, 0.25, 0.25, 0.35))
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
	_trigger_flash(Color(0.55, 0.95, 1.0, 0.42))

	_cannon_banner.visible = true
	var tw := create_tween()
	tw.tween_interval(0.95)
	tw.tween_callback(func() -> void: _cannon_banner.visible = false)

	cannon_beam.visible = true
	cannon_beam.position = Vector2(ALLY_BASE_X - CANNON_RANGE, LANE_Y - 110.0)
	cannon_beam.size = Vector2(CANNON_RANGE, 78.0)
	cannon_beam.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_cannon_beam_timer = 0.45

	for enemy in enemy_units:
		if is_instance_valid(enemy) and enemy.state != Unit.State.DEAD:
			if ALLY_BASE_X - enemy.position.x <= CANNON_RANGE:
				enemy.take_damage(CANNON_DAMAGE, true)
				HitEffect.spawn_hit(effects_layer, enemy.position + Vector2(0.0, -70.0), "nova", Color(0.35, 0.92, 1.0))

func _trigger_flash(col: Color) -> void:
	_screen_flash.color = col
	var tw := create_tween()
	tw.tween_property(_screen_flash, "color:a", 0.0, 0.35)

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
	var rate: int = int(w_info["rate"])

	var mins := int(elapsed_time) / 60
	var secs := int(elapsed_time) % 60
	_stats_label.text = "TIME %02d:%02d  |  撃破 %d  |  味方 %d vs 敵 %d" % [mins, secs, defeated_count, ally_units.size(), enemy_units.size()]

	_energy_label.text = "⚡ %d / %d" % [int(energy), max_e]
	_energy_rate_label.text = "+%d/s" % rate
	_energy_bar.max_value = max_e
	_energy_bar.value = energy

	_enemy_hp_label.text = "敵拠点 %d / %d" % [enemy_base_hp, enemy_base_max_hp]
	_enemy_hp_bar.max_value = enemy_base_max_hp
	_enemy_hp_bar.value = enemy_base_hp

	_ally_hp_label.text = "味方拠点 %d / %d" % [ally_base_hp, ally_base_max_hp]
	_ally_hp_bar.max_value = ally_base_max_hp
	_ally_hp_bar.value = ally_base_hp

	# ボスHPバー
	if active_boss != null and is_instance_valid(active_boss) and active_boss.state != Unit.State.DEAD:
		_boss_hp_panel.visible = true
		_boss_hp_label.text = "BOSS: %s  (%d / %d)" % [active_boss.display_name, active_boss.hp, active_boss.max_hp]
		_boss_hp_bar.max_value = active_boss.max_hp
		_boss_hp_bar.value = active_boss.hp
	else:
		_boss_hp_panel.visible = false

	# 働き強化ボタン
	var pulse := 0.90 + 0.10 * sin(Time.get_ticks_msec() * 0.008)
	if worker_level_idx >= GameData.WORKER_LEVELS.size() - 1:
		_worker_btn.text = "[W] エネルギー炉\nLv.MAX\n(+%d/s)" % rate
		_worker_btn.disabled = true
		_worker_btn.modulate = Color.WHITE
	else:
		var up_cost: int = int(w_info["upgrade_cost"])
		_worker_btn.text = "[W] エネルギー炉\nLv.%d → %d\n⚡ %d" % [worker_level_idx + 1, worker_level_idx + 2, up_cost]
		var can_up := energy >= float(up_cost)
		_worker_btn.disabled = not can_up
		_worker_btn.modulate = Color(pulse, 1.0, pulse) if can_up else Color.WHITE

	# ユニットカード更新
	for i in range(GameData.ALLY_UNITS.size()):
		var u_data: Dictionary = GameData.ALLY_UNITS[i]
		var card: Dictionary = _unit_cards[i]
		var btn: Button = card["button"]
		var cd_bar: ProgressBar = card["cd_bar"]
		var cd_overlay: ColorRect = card["cd_overlay"]
		var cd_text: Label = card["cd_text"]
		var cd: float = _unit_cooldowns[i]
		var max_cd: float = maxf(float(u_data["cooldown"]), 0.01)
		cd_bar.value = 1.0 - (cd / max_cd)
		cd_overlay.visible = cd > 0.0
		if cd > 0.0:
			cd_text.text = "%.1fs" % cd
		var ready := energy >= float(u_data["cost"]) and cd <= 0.0
		btn.disabled = not ready
		btn.modulate = Color(1.0, 1.0, pulse) if ready else Color.WHITE

	# 必殺砲更新
	_cannon_bar.value = cannon_charge
	if cannon_charge >= 1.0:
		_cannon_btn.text = "[Space]\n★ スターライト砲 ★\nREADY!!"
		_cannon_btn.disabled = false
		_cannon_btn.modulate = Color(pulse, 1.0, 1.0)
	else:
		_cannon_btn.text = "[Space]\nスターライト砲\nチャージ %d%%" % int(cannon_charge * 100.0)
		_cannon_btn.disabled = true
		_cannon_btn.modulate = Color.WHITE

func _finish_battle(victory: bool) -> void:
	battle_active = false
	Engine.time_scale = 1.0
	_result_overlay.visible = true
	if victory:
		SoundManager.play("victory")
		stage_cleared.emit(stage_index)
		_result_title.text = "★ VICTORY! ★"
		_result_title.add_theme_color_override("font_color", Color(1.0, 0.90, 0.35))
		_result_detail.text = "%s を制圧しました！\nクリアタイム: %.1f 秒  |  撃破数: %d" % [str(stage_data.get("name", "")), elapsed_time, defeated_count]
		_next_stage_btn.visible = stage_index < GameData.STAGES.size() - 1
	else:
		SoundManager.play("defeat")
		_result_title.text = "DEFEAT..."
		_result_title.add_theme_color_override("font_color", Color(1.0, 0.42, 0.48))
		_result_detail.text = "味方拠点が破壊されました。\nエネルギー炉を強化して再挑戦しましょう！"
		_next_stage_btn.visible = false
