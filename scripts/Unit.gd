class_name Unit
extends Node2D

signal died(unit: Unit)
signal attack_performed(attacker: Unit)

enum Team { ALLY, ENEMY }
enum State { WALK, ATTACK, KNOCKBACK, DEAD }

var team: Team = Team.ALLY
var unit_id: String = ""
var display_name: String = ""
var max_hp: int = 100
var hp: int = 100
var atk: int = 20
var attack_range: float = 80.0
var move_speed: float = 80.0
var attack_interval: float = 1.2
var is_aoe: bool = false
var kb_count: int = 3
var reward: int = 0
var accent_color: Color = Color.WHITE
var effect_type: String = "impact"

var state: State = State.WALK
var _attack_cooldown: float = 0.0
var _attack_timer: float = 0.0
var _attack_hit_done: bool = false
var _kb_timer: float = 0.0
var _kb_velocity: float = 0.0
var _next_kb_hp: int = 0
var _base_scale: float = 1.0

var battle_scene: Node = null

@onready var visual: Node2D = $Visual
@onready var sprite: Sprite2D = $Visual/Sprite2D
@onready var anim_player: AnimationPlayer = $AnimationPlayer
@onready var hp_bar_bg: ColorRect = $HPBarBg
@onready var hp_bar_fill: ColorRect = $HPBarBg/HPBarFill

func setup(p_team: Team, data: Dictionary, p_battle: Node, spawn_pos: Vector2) -> void:
	team = p_team
	battle_scene = p_battle
	position = spawn_pos

	unit_id = str(data.get("id", "unit"))
	display_name = str(data.get("name", "Unit"))
	max_hp = int(data.get("hp", 100))
	hp = max_hp
	atk = int(data.get("atk", 20))
	attack_range = float(data.get("range", 80.0))
	move_speed = float(data.get("speed", 80.0))
	attack_interval = float(data.get("attack_interval", 1.2))
	is_aoe = bool(data.get("aoe", false))
	kb_count = max(int(data.get("kb_count", 2)), 1)
	reward = int(data.get("reward", 0))
	accent_color = data.get("accent", Color.WHITE)
	effect_type = str(data.get("effect_type", "impact"))
	_base_scale = float(data.get("scale", 1.0))

	_next_kb_hp = _calc_next_kb_threshold()

	var tex_path: String = str(data.get("texture", ""))
	if tex_path != "" and ResourceLoader.exists(tex_path):
		sprite.texture = load(tex_path)
		var tex_size := sprite.texture.get_size()
		if tex_size.y > 0.0:
			var target_h := 148.0 * _base_scale
			var s := target_h / tex_size.y
			sprite.scale = Vector2(s, s)
			sprite.position = Vector2(0.0, -target_h * 0.48)
	else:
		sprite.position = Vector2(0.0, -64.0)

	hp_bar_bg.visible = false
	hp_bar_bg.position = Vector2(-26.0, -158.0 * _base_scale)
	hp_bar_fill.color = Color(0.25, 0.92, 0.45) if team == Team.ALLY else Color(1.0, 0.28, 0.32)

	_build_animations()
	_play_anim("walk")

func _build_animations() -> void:
	var lib := AnimationLibrary.new()
	var dir := -1.0 if team == Team.ALLY else 1.0

	# 1. walk: にゃんこ大戦争風のボヨンとした伸縮＆ホップ歩行
	var walk := Animation.new()
	walk.length = 0.56
	walk.loop_mode = Animation.LOOP_LINEAR

	var w_scale := walk.add_track(Animation.TYPE_VALUE)
	walk.track_set_path(w_scale, NodePath("Visual:scale"))
	walk.track_insert_key(w_scale, 0.00, Vector2(1.04, 0.95))
	walk.track_insert_key(w_scale, 0.14, Vector2(0.94, 1.07))
	walk.track_insert_key(w_scale, 0.28, Vector2(1.05, 0.94))
	walk.track_insert_key(w_scale, 0.42, Vector2(0.95, 1.06))
	walk.track_insert_key(w_scale, 0.56, Vector2(1.04, 0.95))

	var w_pos := walk.add_track(Animation.TYPE_VALUE)
	walk.track_set_path(w_pos, NodePath("Visual:position"))
	walk.track_insert_key(w_pos, 0.00, Vector2(0.0, 0.0))
	walk.track_insert_key(w_pos, 0.14, Vector2(0.0, -11.0))
	walk.track_insert_key(w_pos, 0.28, Vector2(0.0, 0.0))
	walk.track_insert_key(w_pos, 0.42, Vector2(0.0, -9.0))
	walk.track_insert_key(w_pos, 0.56, Vector2(0.0, 0.0))

	var w_rot := walk.add_track(Animation.TYPE_VALUE)
	walk.track_set_path(w_rot, NodePath("Visual:rotation"))
	walk.track_insert_key(w_rot, 0.00, 0.03 * dir)
	walk.track_insert_key(w_rot, 0.28, -0.05 * dir)
	walk.track_insert_key(w_rot, 0.56, 0.03 * dir)
	lib.add_animation("walk", walk)

	# 2. attack: グッと溜めてから前方に踏み込み攻撃
	var atk_anim := Animation.new()
	atk_anim.length = 0.52
	atk_anim.loop_mode = Animation.LOOP_NONE

	var a_pos := atk_anim.add_track(Animation.TYPE_VALUE)
	atk_anim.track_set_path(a_pos, NodePath("Visual:position"))
	atk_anim.track_insert_key(a_pos, 0.00, Vector2.ZERO)
	atk_anim.track_insert_key(a_pos, 0.16, Vector2(-14.0 * dir, -4.0))
	atk_anim.track_insert_key(a_pos, 0.28, Vector2(24.0 * dir, -10.0))
	atk_anim.track_insert_key(a_pos, 0.52, Vector2.ZERO)

	var a_scale := atk_anim.add_track(Animation.TYPE_VALUE)
	atk_anim.track_set_path(a_scale, NodePath("Visual:scale"))
	atk_anim.track_insert_key(a_scale, 0.00, Vector2.ONE)
	atk_anim.track_insert_key(a_scale, 0.16, Vector2(1.12, 0.88))
	atk_anim.track_insert_key(a_scale, 0.28, Vector2(0.88, 1.15))
	atk_anim.track_insert_key(a_scale, 0.52, Vector2.ONE)

	var a_rot := atk_anim.add_track(Animation.TYPE_VALUE)
	atk_anim.track_set_path(a_rot, NodePath("Visual:rotation"))
	atk_anim.track_insert_key(a_rot, 0.00, 0.0)
	atk_anim.track_insert_key(a_rot, 0.16, -0.18 * dir)
	atk_anim.track_insert_key(a_rot, 0.28, 0.22 * dir)
	atk_anim.track_insert_key(a_rot, 0.52, 0.0)
	lib.add_animation("attack", atk_anim)

	# 3. knockback: 後ろに吹っ飛んで回転＆白点滅
	var kb := Animation.new()
	kb.length = 0.42
	kb.loop_mode = Animation.LOOP_NONE

	var k_pos := kb.add_track(Animation.TYPE_VALUE)
	kb.track_set_path(k_pos, NodePath("Visual:position"))
	kb.track_insert_key(k_pos, 0.00, Vector2.ZERO)
	kb.track_insert_key(k_pos, 0.18, Vector2(0.0, -48.0))
	kb.track_insert_key(k_pos, 0.42, Vector2.ZERO)

	var k_rot := kb.add_track(Animation.TYPE_VALUE)
	kb.track_set_path(k_rot, NodePath("Visual:rotation"))
	kb.track_insert_key(k_rot, 0.00, 0.0)
	kb.track_insert_key(k_rot, 0.20, -0.45 * dir)
	kb.track_insert_key(k_rot, 0.42, 0.0)

	var k_mod := kb.add_track(Animation.TYPE_VALUE)
	kb.track_set_path(k_mod, NodePath("Visual:modulate"))
	kb.track_insert_key(k_mod, 0.00, Color(2.0, 2.0, 2.0, 1.0))
	kb.track_insert_key(k_mod, 0.14, Color(1.0, 0.6, 0.6, 1.0))
	kb.track_insert_key(k_mod, 0.42, Color.WHITE)
	lib.add_animation("knockback", kb)

	# 4. die: 魂が昇天するように浮かびながらフェードアウト
	var die := Animation.new()
	die.length = 0.55
	die.loop_mode = Animation.LOOP_NONE

	var d_pos := die.add_track(Animation.TYPE_VALUE)
	die.track_set_path(d_pos, NodePath("Visual:position"))
	die.track_insert_key(d_pos, 0.00, Vector2.ZERO)
	die.track_insert_key(d_pos, 0.55, Vector2(-18.0 * dir, -90.0))

	var d_rot := die.add_track(Animation.TYPE_VALUE)
	die.track_set_path(d_rot, NodePath("Visual:rotation"))
	die.track_insert_key(d_rot, 0.00, 0.0)
	die.track_insert_key(d_rot, 0.55, -0.5 * dir)

	var d_mod := die.add_track(Animation.TYPE_VALUE)
	die.track_set_path(d_mod, NodePath("Visual:modulate"))
	die.track_insert_key(d_mod, 0.00, Color(1.4, 1.4, 1.8, 0.95))
	die.track_insert_key(d_mod, 0.55, Color(1.0, 1.0, 1.0, 0.0))
	lib.add_animation("die", die)

	if anim_player.has_animation_library(""):
		anim_player.remove_animation_library("")
	anim_player.add_animation_library("", lib)

func _play_anim(anim_name: String) -> void:
	if anim_player and anim_player.has_animation(anim_name):
		if anim_player.current_animation != anim_name or anim_name != "walk":
			anim_player.play(anim_name)

func _process(delta: float) -> void:
	if state == State.DEAD or battle_scene == null or not battle_scene.is_battle_active():
		return

	_attack_cooldown = maxf(0.0, _attack_cooldown - delta)

	match state:
		State.KNOCKBACK:
			_kb_timer -= delta
			var back_dir := 1.0 if team == Team.ALLY else -1.0
			position.x += back_dir * _kb_velocity * delta
			position.x = clampf(position.x, battle_scene.ENEMY_BASE_X + 36.0, battle_scene.ALLY_BASE_X - 36.0)
			if _kb_timer <= 0.0:
				state = State.WALK
				_play_anim("walk")

		State.ATTACK:
			_attack_timer += delta
			if not _attack_hit_done and _attack_timer >= 0.26:
				_attack_hit_done = true
				_execute_attack()
			if _attack_timer >= 0.52:
				state = State.WALK
				_play_anim("walk")

		State.WALK:
			if _has_target_in_range():
				if _attack_cooldown <= 0.0:
					_start_attack()
				else:
					# 攻撃待機中は軽くアイドル呼吸
					visual.scale = Vector2(1.0, 1.0 + sin(Time.get_ticks_msec() * 0.008) * 0.03)
			else:
				var move_dir := -1.0 if team == Team.ALLY else 1.0
				position.x += move_dir * move_speed * delta
				position.x = clampf(position.x, battle_scene.ENEMY_BASE_X + 36.0, battle_scene.ALLY_BASE_X - 36.0)
				_play_anim("walk")

func _has_target_in_range() -> bool:
	if battle_scene == null:
		return false
	if team == Team.ALLY:
		if absf(position.x - battle_scene.ENEMY_BASE_X) <= attack_range + 42.0:
			return true
		for enemy in battle_scene.enemy_units:
			if is_instance_valid(enemy) and enemy.state != State.DEAD:
				var dx := position.x - enemy.position.x
				if dx >= -28.0 and dx <= attack_range:
					return true
	else:
		if absf(battle_scene.ALLY_BASE_X - position.x) <= attack_range + 42.0:
			return true
		for ally in battle_scene.ally_units:
			if is_instance_valid(ally) and ally.state != State.DEAD:
				var dx := ally.position.x - position.x
				if dx >= -28.0 and dx <= attack_range:
					return true
	return false

func _start_attack() -> void:
	state = State.ATTACK
	_attack_timer = 0.0
	_attack_hit_done = false
	_attack_cooldown = attack_interval
	_play_anim("attack")

func _execute_attack() -> void:
	if battle_scene == null:
		return

	var targets: Array[Unit] = []
	var pool: Array = battle_scene.enemy_units if team == Team.ALLY else battle_scene.ally_units
	var hit_base := false

	for candidate in pool:
		if not is_instance_valid(candidate) or candidate.state == State.DEAD:
			continue
		var dx: float = (position.x - candidate.position.x) if team == Team.ALLY else (candidate.position.x - position.x)
		if dx >= -28.0 and dx <= attack_range + 16.0:
			targets.append(candidate)

	var target_base_x: float = battle_scene.ENEMY_BASE_X if team == Team.ALLY else battle_scene.ALLY_BASE_X
	if absf(position.x - target_base_x) <= attack_range + 52.0:
		hit_base = true

	var origin_pos := position + Vector2(-28.0 if team == Team.ALLY else 28.0, -70.0 * _base_scale)

	if targets.size() > 0:
		# 最前線にいる敵を優先ソート
		targets.sort_custom(func(a: Unit, b: Unit) -> bool:
			if team == Team.ALLY:
				return a.position.x > b.position.x
			return a.position.x < b.position.x
		)
		var struck: Array[Unit] = targets if is_aoe else [targets[0]]
		for t in struck:
			t.take_damage(atk, false)
			var t_pos := t.position + Vector2(0.0, -64.0)
			if effect_type == "laser":
				HitEffect.spawn_hit(battle_scene.effects_layer, origin_pos, effect_type, accent_color, t_pos)
			else:
				HitEffect.spawn_hit(battle_scene.effects_layer, t_pos, effect_type, accent_color)
		if is_aoe and hit_base:
			battle_scene.damage_base(Team.ENEMY if team == Team.ALLY else Team.ALLY, atk)
			HitEffect.spawn_hit(battle_scene.effects_layer, Vector2(target_base_x, position.y - 80.0), effect_type, accent_color)
		SoundManager.play("magic" if effect_type in ["magic", "nova", "laser"] else "hit")
	elif hit_base:
		var base_hit_pos := Vector2(target_base_x, position.y - 80.0)
		battle_scene.damage_base(Team.ENEMY if team == Team.ALLY else Team.ALLY, atk)
		if effect_type == "laser":
			HitEffect.spawn_hit(battle_scene.effects_layer, origin_pos, effect_type, accent_color, base_hit_pos)
		else:
			HitEffect.spawn_hit(battle_scene.effects_layer, base_hit_pos, effect_type, accent_color)
		SoundManager.play("hit")

	attack_performed.emit(self)

func take_damage(amount: int, force_kb: bool = false) -> void:
	if state == State.DEAD:
		return
	hp -= amount
	_update_hp_bar()
	if battle_scene:
		HitEffect.spawn_damage_text(battle_scene.effects_layer, position, amount, amount >= 150)

	if hp <= 0:
		_die()
		return

	if force_kb or hp <= _next_kb_hp:
		while _next_kb_hp > 0 and hp <= _next_kb_hp:
			_next_kb_hp = _calc_next_kb_threshold()
		trigger_knockback(240.0 if force_kb else 175.0)

func trigger_knockback(velocity: float = 190.0) -> void:
	if state == State.DEAD:
		return
	state = State.KNOCKBACK
	_kb_timer = 0.42
	_kb_velocity = velocity
	_play_anim("knockback")

func _calc_next_kb_threshold() -> int:
	if kb_count <= 1:
		return 0
	var step := float(max_hp) / float(kb_count)
	var current_band := int(ceil(float(hp) / step)) - 1
	return int(max(0.0, float(current_band) * step))

func _update_hp_bar() -> void:
	hp_bar_bg.visible = hp < max_hp and hp > 0
	var ratio := clampf(float(hp) / float(max(max_hp, 1)), 0.0, 1.0)
	hp_bar_fill.size.x = 52.0 * ratio

func _die() -> void:
	state = State.DEAD
	hp_bar_bg.visible = false
	died.emit(self)
	_play_anim("die")
	var tw := create_tween()
	tw.tween_interval(0.56)
	tw.tween_callback(queue_free)
