class_name FeverSystem
extends Node

signal fever_level_changed(new_level: int, old_level: int)
signal combo_updated(combo: int, time_ratio: float)
signal cap_unlocked(new_cap: int, unlocked_by_tile: int)

const MAX_LEVEL := 6
const MAX_GAUGE := 1120.0
const COMBO_WINDOW := 2.35
const DECAY_GRACE_SEC := 0.70

const LEVEL_NAMES: Array[String] = [
	"WARMUP",
	"GROOVE",
	"HYPE!!",
	"FEVER!!!",
	"HYPER FEVER!!!!",
	"OVERDRIVE ★",
	"MAX OVERDRIVE ★★★",
]

const LEVEL_THRESHOLDS: Array[float] = [0.0, 85.0, 200.0, 350.0, 530.0, 740.0, 960.0]
const LEVEL_MULTIPLIERS: Array[float] = [1.0, 1.5, 2.0, 2.5, 3.5, 5.0, 8.0]
const LEVEL_PITCH_SCALES: Array[float] = [0.98, 1.03, 1.08, 1.15, 1.23, 1.32, 1.41]
const LEVEL_DECAY_RATES: Array[float] = [14.0, 22.0, 32.0, 44.0, 58.0, 74.0, 92.0]

const LEVEL_COLORS: Array[Color] = [
	Color(0.28, 0.78, 1.00, 1.0), # LV 0: Cyan
	Color(0.22, 1.00, 0.65, 1.0), # LV 1: Mint-Neon
	Color(1.00, 0.85, 0.18, 1.0), # LV 2: Cyber Yellow
	Color(1.00, 0.42, 0.14, 1.0), # LV 3: Blaze Orange
	Color(1.00, 0.16, 0.62, 1.0), # LV 4: Hyper Magenta
	Color(0.76, 0.34, 1.00, 1.0), # LV 5: Plasma Violet
	Color(1.00, 0.95, 0.45, 1.0), # LV 6: MAX Radiant Gold
]

var gauge: float = 0.0
var level: int = 0
var level_cap: int = 1
var current_max_tile: int = 2
var combo: int = 0
var max_combo: int = 0
var max_level_reached: int = 0
var combo_timer: float = 0.0
var time_since_merge: float = 99.0
var active: bool = true


static func get_cap_for_tile(max_tile: int) -> int:
	if max_tile < 8:
		return 1
	if max_tile < 32:
		return 2
	if max_tile < 128:
		return 3
	if max_tile < 512:
		return 4
	if max_tile < 2048:
		return 5
	return MAX_LEVEL # 2048+ -> LV 6 (MAX)


static func get_next_unlock_tile_for_cap(cap: int) -> int:
	match cap:
		1:
			return 8
		2:
			return 32
		3:
			return 128
		4:
			return 512
		5:
			return 2048
		_:
			return 0


func reset(initial_max_tile: int = 2) -> void:
	var old_lv := level
	gauge = 0.0
	level = 0
	current_max_tile = initial_max_tile
	level_cap = get_cap_for_tile(initial_max_tile)
	combo = 0
	max_combo = 0
	max_level_reached = 0
	combo_timer = 0.0
	time_since_merge = 99.0
	active = true
	if old_lv != 0:
		fever_level_changed.emit(0, old_lv)
	combo_updated.emit(0, 0.0)


func set_max_tile(max_tile: int) -> bool:
	current_max_tile = max_tile
	var new_cap := get_cap_for_tile(max_tile)
	var unlocked := new_cap > level_cap
	level_cap = new_cap
	# Clamp gauge & level if cap ever drops (e.g. reset), never auto-increase gauge/level!
	var cap_gauge := get_capped_max_gauge()
	if gauge > cap_gauge:
		gauge = cap_gauge
		_recompute_level(false)
	if unlocked:
		cap_unlocked.emit(level_cap, max_tile)
	return unlocked


func get_capped_max_gauge() -> float:
	if level_cap >= MAX_LEVEL:
		return MAX_GAUGE
	# Gauge can fill up right to the wall just below the next locked level's threshold
	return LEVEL_THRESHOLDS[level_cap + 1] - 1.0


func get_capped_gauge_ratio() -> float:
	return clampf(get_capped_max_gauge() / MAX_GAUGE, 0.0, 1.0)


func get_next_unlock_tile() -> int:
	return get_next_unlock_tile_for_cap(level_cap)


func register_merge(merge_count: int, max_merged_value: int, board_max_tile: int = -1) -> Dictionary:
	if board_max_tile > 0:
		set_max_tile(board_max_tile)

	combo += merge_count
	if combo > max_combo:
		max_combo = combo
	combo_timer = COMBO_WINDOW
	time_since_merge = 0.0

	# Calculate dopamine fever charge
	var log_val := log(float(max(2, max_merged_value))) / log(2.0)
	var base_gain := 28.0 * float(merge_count)
	var combo_bonus := minf(float(combo) * 4.5, 45.0)
	var tile_bonus := log_val * 4.8
	var multi_bonus := float(max(0, merge_count - 1)) * 22.0
	var gain := base_gain + combo_bonus + tile_bonus + multi_bonus

	# Respect the current max-tile cap!
	var cap_gauge := get_capped_max_gauge()
	var hit_cap := (gauge + gain >= cap_gauge) and (level_cap < MAX_LEVEL)
	gauge = minf(cap_gauge, gauge + gain)

	var old_lv := level
	_recompute_level(true)
	combo_updated.emit(combo, 1.0)

	return {
		"gain": gain,
		"combo": combo,
		"level": level,
		"leveled_up": level > old_lv,
		"multiplier": get_multiplier(),
		"hit_cap": hit_cap,
		"level_cap": level_cap,
	}


func register_non_merge_move() -> void:
	# Allow quick repositioning without instantly killing combo, just slight tension nudge
	if combo_timer > 0.0:
		combo_timer = maxf(0.0, combo_timer - 0.18)


func _process(delta: float) -> void:
	if not active:
		return

	time_since_merge += delta

	if combo_timer > 0.0:
		combo_timer = maxf(0.0, combo_timer - delta)
		if combo_timer <= 0.0:
			combo = 0
		combo_updated.emit(combo, combo_timer / COMBO_WINDOW)

	# Decay gauge after brief grace period so player must keep merging faster than decay
	if gauge > 0.0 and time_since_merge > DECAY_GRACE_SEC:
		var decay_mult := 1.0 if combo == 0 else 0.35
		var decay: float = LEVEL_DECAY_RATES[level] * decay_mult * delta
		gauge = maxf(0.0, gauge - decay)
		_recompute_level(false)


func _recompute_level(allow_up: bool) -> void:
	var old_lv := level
	var new_lv := level

	if allow_up:
		var upper := mini(MAX_LEVEL, level_cap)
		for lv in range(upper, -1, -1):
			if gauge >= LEVEL_THRESHOLDS[lv]:
				new_lv = lv
				break
	else:
		# Small hysteresis prevents flickering right on a threshold
		while new_lv > 0 and gauge < LEVEL_THRESHOLDS[new_lv] - 14.0:
			new_lv -= 1

	new_lv = mini(new_lv, level_cap)

	if new_lv != old_lv:
		level = new_lv
		if level > max_level_reached:
			max_level_reached = level
		fever_level_changed.emit(level, old_lv)


func get_multiplier() -> float:
	return LEVEL_MULTIPLIERS[level]


func get_pitch_scale() -> float:
	return LEVEL_PITCH_SCALES[level]


func get_level_name() -> String:
	return LEVEL_NAMES[level]


func get_level_tag(lv: int = -1) -> String:
	var target := level if lv < 0 else lv
	return "LV.MAX" if target >= MAX_LEVEL else ("LV.%d" % target)


func get_level_color() -> Color:
	return LEVEL_COLORS[level]


func get_gauge_ratio() -> float:
	return clampf(gauge / MAX_GAUGE, 0.0, 1.0)


func get_level_progress_ratio() -> float:
	if level >= MAX_LEVEL:
		var span: float = MAX_GAUGE - LEVEL_THRESHOLDS[MAX_LEVEL]
		return clampf((gauge - LEVEL_THRESHOLDS[MAX_LEVEL]) / span, 0.0, 1.0)
	var lo: float = LEVEL_THRESHOLDS[level]
	var hi: float = LEVEL_THRESHOLDS[level + 1]
	return clampf((gauge - lo) / maxf(1.0, hi - lo), 0.0, 1.0)
