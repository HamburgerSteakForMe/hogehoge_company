class_name FeverSystem
extends Node

signal fever_level_changed(new_level: int, old_level: int)
signal combo_updated(combo: int, time_ratio: float)

const MAX_LEVEL := 5
const MAX_GAUGE := 1000.0
const COMBO_WINDOW := 2.35
const DECAY_GRACE_SEC := 0.70

const LEVEL_NAMES := [
	"WARMUP",
	"GROOVE",
	"HYPE!!",
	"FEVER!!!",
	"HYPER FEVER!!!!",
	"MAX OVERDRIVE ★",
]

const LEVEL_THRESHOLDS := [0.0, 95.0, 225.0, 390.0, 585.0, 800.0]
const LEVEL_MULTIPLIERS := [1.0, 1.5, 2.0, 2.5, 3.5, 5.0]
const LEVEL_PITCH_SCALES := [1.00, 1.06, 1.12, 1.19, 1.26, 1.35]
const LEVEL_DECAY_RATES := [14.0, 22.0, 32.0, 44.0, 58.0, 74.0]

const LEVEL_COLORS := [
	Color(0.28, 0.78, 1.00, 1.0), # LV 0: Cyan
	Color(0.22, 1.00, 0.65, 1.0), # LV 1: Mint-Neon
	Color(1.00, 0.85, 0.18, 1.0), # LV 2: Cyber Yellow
	Color(1.00, 0.42, 0.14, 1.0), # LV 3: Blaze Orange
	Color(1.00, 0.16, 0.62, 1.0), # LV 4: Hyper Magenta
	Color(1.00, 0.95, 0.55, 1.0), # LV 5: Radiant Gold
]

var gauge: float = 0.0
var level: int = 0
var combo: int = 0
var max_combo: int = 0
var max_level_reached: int = 0
var combo_timer: float = 0.0
var time_since_merge: float = 99.0
var active: bool = true


func reset() -> void:
	var old_lv := level
	gauge = 0.0
	level = 0
	combo = 0
	max_combo = 0
	max_level_reached = 0
	combo_timer = 0.0
	time_since_merge = 99.0
	active = true
	if old_lv != 0:
		fever_level_changed.emit(0, old_lv)
	combo_updated.emit(0, 0.0)


func register_merge(merge_count: int, max_merged_value: int) -> Dictionary:
	combo += merge_count
	if combo > max_combo:
		max_combo = combo
	combo_timer = COMBO_WINDOW
	time_since_merge = 0.0

	# Calculate dopamine fever charge
	var log_val := log(float(max(2, max_merged_value))) / log(2.0)
	var base_gain := 30.0 * float(merge_count)
	var combo_bonus := minf(float(combo) * 4.8, 48.0)
	var tile_bonus := log_val * 5.0
	var multi_bonus := float(max(0, merge_count - 1)) * 22.0
	var gain := base_gain + combo_bonus + tile_bonus + multi_bonus

	gauge = minf(MAX_GAUGE, gauge + gain)
	var old_lv := level
	_recompute_level(true)
	combo_updated.emit(combo, 1.0)

	return {
		"gain": gain,
		"combo": combo,
		"level": level,
		"leveled_up": level > old_lv,
		"multiplier": get_multiplier(),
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

	# Decay gauge after brief grace period so active chaining feels awesome
	if gauge > 0.0 and time_since_merge > DECAY_GRACE_SEC:
		var decay_mult := 1.0 if combo == 0 else 0.35
		var decay: float = LEVEL_DECAY_RATES[level] * decay_mult * delta
		gauge = maxf(0.0, gauge - decay)
		_recompute_level(false)


func _recompute_level(allow_up: bool) -> void:
	var old_lv := level
	var new_lv := level

	if allow_up:
		for lv in range(MAX_LEVEL, -1, -1):
			if gauge >= LEVEL_THRESHOLDS[lv]:
				new_lv = lv
				break
	else:
		# Small hysteresis prevents flickering right on a threshold
		while new_lv > 0 and gauge < LEVEL_THRESHOLDS[new_lv] - 14.0:
			new_lv -= 1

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


func get_level_color() -> Color:
	return LEVEL_COLORS[level]


func get_gauge_ratio() -> float:
	return clampf(gauge / MAX_GAUGE, 0.0, 1.0)


func get_level_progress_ratio() -> float:
	if level >= MAX_LEVEL:
		var span: float = MAX_GAUGE - float(LEVEL_THRESHOLDS[MAX_LEVEL])
		return clampf((gauge - float(LEVEL_THRESHOLDS[MAX_LEVEL])) / span, 0.0, 1.0)
	var lo: float = float(LEVEL_THRESHOLDS[level])
	var hi: float = float(LEVEL_THRESHOLDS[level + 1])
	return clampf((gauge - lo) / maxf(1.0, hi - lo), 0.0, 1.0)
