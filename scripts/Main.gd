extends Node

const BATTLE_SCENE: PackedScene = preload("res://scenes/BattleScene.tscn")

var _menu_layer: CanvasLayer
var _current_battle: BattleScene = null
var _cleared_stages: Dictionary = {}
var _stage_buttons: Array[Button] = []

func _ready() -> void:
	_build_menu()

func _build_menu() -> void:
	_menu_layer = CanvasLayer.new()
	add_child(_menu_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_layer.add_child(root)

	# 背景
	var bg_rect := TextureRect.new()
	bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if ResourceLoader.exists("res://assets/backgrounds/bg_stage1.png"):
		bg_rect.texture = load("res://assets/backgrounds/bg_stage1.png")
	root.add_child(bg_rect)

	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.04, 0.06, 0.14, 0.74)
	root.add_child(shade)

	var main_vbox := VBoxContainer.new()
	main_vbox.offset_left = 50.0
	main_vbox.offset_top = 26.0
	main_vbox.offset_right = 1230.0
	main_vbox.offset_bottom = 696.0
	main_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	main_vbox.add_theme_constant_override("separation", 16)
	root.add_child(main_vbox)

	# タイトルロゴ
	var title := Label.new()
	title.text = "★ STELLA FRONTLINE ★"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 52)
	title.add_theme_color_override("font_color", Color(1.0, 0.92, 0.45))
	title.add_theme_color_override("font_outline_color", Color(0.12, 0.16, 0.35))
	title.add_theme_constant_override("outline_size", 10)
	main_vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "ほげほげ美少女大戦争 〜Fantasy × SF 2Dタワーディフェンス〜"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 20)
	subtitle.add_theme_color_override("font_color", Color(0.84, 0.93, 1.0))
	main_vbox.add_child(subtitle)

	# 5人のヒロイン紹介カード
	var roster_hbox := HBoxContainer.new()
	roster_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	roster_hbox.add_theme_constant_override("separation", 14)
	main_vbox.add_child(roster_hbox)

	for u in GameData.ALLY_UNITS:
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(214, 212)
		card.add_theme_stylebox_override("panel", _make_card_style(Color(0.08, 0.10, 0.21, 0.92), u["accent"]))
		roster_hbox.add_child(card)

		var cv := VBoxContainer.new()
		cv.alignment = BoxContainer.ALIGNMENT_CENTER
		cv.add_theme_constant_override("separation", 3)
		card.add_child(cv)

		var badge := Label.new()
		badge.text = "[%s] %s / %s" % [str(u.get("rarity", "N")), str(u["genre"]), "範囲" if bool(u["aoe"]) else "単体"]
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.add_theme_font_size_override("font_size", 11)
		badge.add_theme_color_override("font_color", u["accent"])
		cv.add_child(badge)

		var tr := TextureRect.new()
		tr.custom_minimum_size = Vector2(92, 92)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var tex_path: String = str(u["texture"])
		if ResourceLoader.exists(tex_path):
			tr.texture = load(tex_path)
		cv.add_child(tr)

		var nl := Label.new()
		nl.text = "%s — %s" % [str(u["name"]), str(u["role"])]
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nl.add_theme_font_size_override("font_size", 13)
		nl.add_theme_color_override("font_color", Color.WHITE)
		cv.add_child(nl)

		var stat_lbl := Label.new()
		stat_lbl.text = "⚡%d  |  HP %d  |  ATK %d" % [int(u["cost"]), int(u["hp"]), int(u["atk"])]
		stat_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stat_lbl.add_theme_font_size_override("font_size", 12)
		stat_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.42))
		cv.add_child(stat_lbl)

		var dl := Label.new()
		dl.text = str(u["desc"])
		dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.add_theme_font_size_override("font_size", 11)
		dl.add_theme_color_override("font_color", Color(0.76, 0.84, 0.96))
		cv.add_child(dl)

	# ステージ選択ボタン
	var stage_label := Label.new()
	stage_label.text = "出撃するステージを選択してください"
	stage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stage_label.add_theme_font_size_override("font_size", 18)
	stage_label.add_theme_color_override("font_color", Color(0.95, 0.95, 1.0))
	main_vbox.add_child(stage_label)

	var stage_hbox := HBoxContainer.new()
	stage_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	stage_hbox.add_theme_constant_override("separation", 18)
	main_vbox.add_child(stage_hbox)

	_stage_buttons.clear()
	for i in range(GameData.STAGES.size()):
		var s_btn := Button.new()
		s_btn.custom_minimum_size = Vector2(356, 102)
		s_btn.add_theme_font_size_override("font_size", 15)
		s_btn.add_theme_stylebox_override("normal", _make_card_style(Color(0.13, 0.17, 0.34, 0.96), Color(0.55, 0.85, 1.0)))
		s_btn.add_theme_stylebox_override("hover", _make_card_style(Color(0.22, 0.28, 0.50, 0.98), Color(1.0, 0.90, 0.40)))
		var idx := i
		s_btn.pressed.connect(func() -> void: _start_stage(idx))
		stage_hbox.add_child(s_btn)
		_stage_buttons.append(s_btn)

	_refresh_stage_buttons()

	# 操作説明
	var hint := Label.new()
	hint.text = "操作方法: [1〜5] ユニット召喚  |  [W] エネルギー炉強化  |  [Space] スターライト砲  |  [ミニマップ / ドラッグ / A・D / ←→] カメラ移動"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(0.75, 0.82, 0.95))
	main_vbox.add_child(hint)

func _refresh_stage_buttons() -> void:
	var stars := ["難易度 ★☆☆", "難易度 ★★☆", "難易度 ★★★"]
	for i in range(GameData.STAGES.size()):
		var st: Dictionary = GameData.STAGES[i]
		var clear_tag := "  [★ CLEAR]" if _cleared_stages.has(i) else ""
		_stage_buttons[i].text = "%s%s\n%s\n%s" % [
			str(st["name"]),
			clear_tag,
			stars[mini(i, stars.size() - 1)],
			str(st["subtitle"])
		]

func _make_card_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb

func _start_stage(stage_idx: int) -> void:
	if is_instance_valid(_current_battle):
		_current_battle.queue_free()
		_current_battle = null

	_menu_layer.visible = false
	var battle: BattleScene = BATTLE_SCENE.instantiate()
	battle.setup_stage(stage_idx)
	battle.return_to_menu.connect(_on_return_to_menu)
	battle.next_stage_requested.connect(_start_stage)
	battle.stage_cleared.connect(func(cleared_idx: int) -> void:
		_cleared_stages[cleared_idx] = true
		_refresh_stage_buttons()
	)
	add_child(battle)
	_current_battle = battle

func _on_return_to_menu() -> void:
	if is_instance_valid(_current_battle):
		_current_battle.queue_free()
		_current_battle = null
	_refresh_stage_buttons()
	_menu_layer.visible = true
