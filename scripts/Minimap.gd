class_name BattleMinimap
extends Control

signal jump_requested(world_x: float)

var battle_scene: Node = null
var _dragging: bool = false

func setup(p_battle: Node) -> void:
	battle_scene = p_battle
	custom_minimum_size = Vector2(440, 34)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		if event.pressed:
			_emit_jump(event.position.x)
	elif event is InputEventMouseMotion and _dragging:
		_emit_jump(event.position.x)

func _emit_jump(local_x: float) -> void:
	if battle_scene == null or size.x <= 1.0:
		return
	var ratio := clampf(local_x / size.x, 0.0, 1.0)
	jump_requested.emit(ratio * battle_scene.WORLD_WIDTH)

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 2.0 or h <= 2.0:
		return

	# 背景パネル＆グリッド
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.07, 0.14, 0.90), true)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.45, 0.72, 1.0, 0.70), false, 2.0)
	draw_line(Vector2(6, h * 0.5), Vector2(w - 6, h * 0.5), Color(0.28, 0.36, 0.55, 0.65), 2.0)

	if battle_scene == null:
		return

	var world_w: float = battle_scene.WORLD_WIDTH

	# 敵拠点・味方拠点マーカー
	var ex: float = (battle_scene.ENEMY_BASE_X / world_w) * w
	var ax: float = (battle_scene.ALLY_BASE_X / world_w) * w
	draw_rect(Rect2(ex - 5, 5, 10, h - 10), Color(1.0, 0.32, 0.38, 0.95), true)
	draw_rect(Rect2(ax - 5, 5, 10, h - 10), Color(0.32, 0.88, 1.0, 0.95), true)

	# 敵ユニット（赤・ボスは大きく金色）
	for enemy in battle_scene.enemy_units:
		if is_instance_valid(enemy) and enemy.state != Unit.State.DEAD:
			var ux := clampf((enemy.position.x / world_w) * w, 6.0, w - 6.0)
			if enemy.unit_id == "wyvern_mech":
				draw_circle(Vector2(ux, h * 0.5), 6.5, Color(1.0, 0.82, 0.25, 1.0))
				draw_circle(Vector2(ux, h * 0.5), 4.0, Color(1.0, 0.22, 0.22, 1.0))
			else:
				draw_circle(Vector2(ux, h * 0.5 - 3.0), 3.2, Color(1.0, 0.35, 0.42, 0.95))

	# 味方ユニット（シアン）
	for ally in battle_scene.ally_units:
		if is_instance_valid(ally) and ally.state != Unit.State.DEAD:
			var ux := clampf((ally.position.x / world_w) * w, 6.0, w - 6.0)
			draw_circle(Vector2(ux, h * 0.5 + 3.0), 3.4, Color(0.35, 0.95, 1.0, 0.95))

	# 現在のカメラ視野枠
	var cam_x: float = battle_scene.camera.position.x
	var view_left := clampf(((cam_x - 640.0) / world_w) * w, 0.0, w)
	var view_w := (1280.0 / world_w) * w
	draw_rect(Rect2(view_left, 2.0, minf(view_w, w - view_left), h - 4.0), Color(1.0, 1.0, 1.0, 0.85), false, 2.0)
