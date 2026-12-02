class_name GameData
extends RefCounted

# 味方ユニット定義（5頭身美少女・ファンタジー〜SFクロスオーバー）
const ALLY_UNITS: Array[Dictionary] = [
	{
		"id": "aria",
		"name": "アリア",
		"role": "見習い剣士",
		"genre": "Fantasy",
		"rarity": "N",
		"cost": 75,
		"cooldown": 2.0,
		"hp": 220,
		"atk": 28,
		"range": 68.0,
		"speed": 98.0,
		"attack_interval": 1.15,
		"aoe": false,
		"kb_count": 3,
		"scale": 1.0,
		"accent": Color(0.35, 0.72, 1.0),
		"effect_type": "slash",
		"texture": "res://assets/units/ally_aria.png",
		"desc": "低コストで素早く出撃できる前衛剣士"
	},
	{
		"id": "mikoto",
		"name": "ミコト",
		"role": "サイバーガンナー",
		"genre": "SF",
		"rarity": "R",
		"cost": 200,
		"cooldown": 4.0,
		"hp": 260,
		"atk": 68,
		"range": 240.0,
		"speed": 76.0,
		"attack_interval": 1.65,
		"aoe": false,
		"kb_count": 3,
		"scale": 1.0,
		"accent": Color(0.15, 0.95, 0.95),
		"effect_type": "laser",
		"texture": "res://assets/units/ally_mikoto.png",
		"desc": "中距離からプラズマライフルで狙撃"
	},
	{
		"id": "aegis",
		"name": "イージス",
		"role": "機甲ヴァルキリー",
		"genre": "SF",
		"rarity": "SR",
		"cost": 300,
		"cooldown": 5.5,
		"hp": 880,
		"atk": 42,
		"range": 74.0,
		"speed": 64.0,
		"attack_interval": 1.5,
		"aoe": false,
		"kb_count": 2,
		"scale": 1.08,
		"accent": Color(1.0, 0.82, 0.28),
		"effect_type": "impact",
		"texture": "res://assets/units/ally_aegis.png",
		"desc": "超高耐久のパワードアーマー重装壁役"
	},
	{
		"id": "luna",
		"name": "ルナ",
		"role": "星詠みウィッチ",
		"genre": "Fantasy",
		"rarity": "SSR",
		"cost": 450,
		"cooldown": 7.0,
		"hp": 340,
		"atk": 115,
		"range": 270.0,
		"speed": 68.0,
		"attack_interval": 2.35,
		"aoe": true,
		"kb_count": 3,
		"scale": 1.02,
		"accent": Color(0.82, 0.48, 1.0),
		"effect_type": "magic",
		"texture": "res://assets/units/ally_luna.png",
		"desc": "星屑の範囲魔法で敵集団を一掃"
	},
	{
		"id": "celestia",
		"name": "セレスティア",
		"role": "時空の機甲天使",
		"genre": "Fantasy×SF",
		"rarity": "UR",
		"cost": 1000,
		"cooldown": 14.0,
		"hp": 1450,
		"atk": 290,
		"range": 330.0,
		"speed": 60.0,
		"attack_interval": 3.0,
		"aoe": true,
		"kb_count": 4,
		"scale": 1.24,
		"accent": Color(1.0, 0.55, 0.85),
		"effect_type": "nova",
		"texture": "res://assets/units/ally_celestia.png",
		"desc": "超射程・高火力範囲攻撃を放つ切り札"
	}
]

# 敵ユニット定義
const ENEMY_UNITS: Dictionary = {
	"slime_drone": {
		"id": "slime_drone",
		"name": "スライムドローン",
		"hp": 150,
		"atk": 22,
		"range": 62.0,
		"speed": 72.0,
		"attack_interval": 1.35,
		"aoe": false,
		"kb_count": 2,
		"reward": 55,
		"scale": 0.92,
		"accent": Color(0.35, 1.0, 0.55),
		"effect_type": "impact",
		"texture": "res://assets/units/enemy_slime_drone.png"
	},
	"dark_knight": {
		"id": "dark_knight",
		"name": "ダークオートマタ",
		"hp": 620,
		"atk": 78,
		"range": 90.0,
		"speed": 58.0,
		"attack_interval": 1.8,
		"aoe": true,
		"kb_count": 3,
		"reward": 180,
		"scale": 1.12,
		"accent": Color(0.85, 0.25, 0.45),
		"effect_type": "slash",
		"texture": "res://assets/units/enemy_dark_knight.png"
	},
	"wyvern_mech": {
		"id": "wyvern_mech",
		"name": "クリムゾン・ワイバーン",
		"hp": 2600,
		"atk": 210,
		"range": 230.0,
		"speed": 48.0,
		"attack_interval": 2.7,
		"aoe": true,
		"kb_count": 5,
		"reward": 650,
		"scale": 1.48,
		"accent": Color(1.0, 0.28, 0.18),
		"effect_type": "nova",
		"texture": "res://assets/units/enemy_wyvern_mech.png"
	}
}

# エネルギー生成（働きシステム）レベル定義
const WORKER_LEVELS: Array[Dictionary] = [
	{"level": 1, "max_energy": 600,  "rate": 38.0,  "upgrade_cost": 120},
	{"level": 2, "max_energy": 900,  "rate": 52.0,  "upgrade_cost": 220},
	{"level": 3, "max_energy": 1250, "rate": 68.0,  "upgrade_cost": 360},
	{"level": 4, "max_energy": 1650, "rate": 86.0,  "upgrade_cost": 520},
	{"level": 5, "max_energy": 2100, "rate": 106.0, "upgrade_cost": 720},
	{"level": 6, "max_energy": 2600, "rate": 128.0, "upgrade_cost": 960},
	{"level": 7, "max_energy": 3200, "rate": 152.0, "upgrade_cost": 1250},
	{"level": 8, "max_energy": 4000, "rate": 185.0, "upgrade_cost": 0}
]

# ステージ定義（3ステージ）
const STAGES: Array[Dictionary] = [
	{
		"id": 1,
		"name": "Stage 1: 翠玉の草原",
		"subtitle": "ファンタジーとSFが交差する前線・入門戦",
		"ally_base_hp": 2000,
		"enemy_base_hp": 1600,
		"background": "res://assets/backgrounds/bg_stage1.png",
		"sky_tint": Color(0.88, 0.96, 1.0),
		"waves": [
			{"time": 2.5,  "enemy": "slime_drone", "count": 1, "interval": 1.0},
			{"time": 9.0,  "enemy": "slime_drone", "count": 2, "interval": 2.2},
			{"time": 18.0, "enemy": "slime_drone", "count": 3, "interval": 1.8},
			{"time": 28.0, "enemy": "dark_knight", "count": 1, "interval": 1.0},
			{"time": 34.0, "enemy": "slime_drone", "count": 3, "interval": 1.4},
			{"time": 46.0, "enemy": "dark_knight", "count": 1, "interval": 1.0},
			{"time": 52.0, "enemy": "slime_drone", "count": 4, "interval": 1.2}
		],
		"boss_trigger_hp_ratio": 0.0,
		"boss_enemy": ""
	},
	{
		"id": 2,
		"name": "Stage 2: 蒼穹のサイバーシティ",
		"subtitle": "ネオン街を駆ける機甲部隊との激戦",
		"ally_base_hp": 2400,
		"enemy_base_hp": 2800,
		"background": "res://assets/backgrounds/bg_stage2.png",
		"sky_tint": Color(0.75, 0.88, 1.0),
		"waves": [
			{"time": 2.0,  "enemy": "slime_drone", "count": 2, "interval": 1.5},
			{"time": 10.0, "enemy": "dark_knight", "count": 1, "interval": 1.0},
			{"time": 18.0, "enemy": "slime_drone", "count": 4, "interval": 1.2},
			{"time": 26.0, "enemy": "dark_knight", "count": 2, "interval": 3.5},
			{"time": 38.0, "enemy": "slime_drone", "count": 5, "interval": 1.0},
			{"time": 48.0, "enemy": "dark_knight", "count": 2, "interval": 2.5}
		],
		"boss_trigger_hp_ratio": 0.7,
		"boss_enemy": "dark_knight"
	},
	{
		"id": 3,
		"name": "Stage 3: 時空の狭間・最終決戦",
		"subtitle": "ボス『クリムゾン・ワイバーン』降臨！",
		"ally_base_hp": 3000,
		"enemy_base_hp": 4500,
		"background": "res://assets/backgrounds/bg_stage3.png",
		"sky_tint": Color(0.95, 0.80, 1.0),
		"waves": [
			{"time": 2.0,  "enemy": "slime_drone", "count": 3, "interval": 1.2},
			{"time": 10.0, "enemy": "dark_knight", "count": 1, "interval": 1.0},
			{"time": 18.0, "enemy": "slime_drone", "count": 4, "interval": 1.0},
			{"time": 26.0, "enemy": "dark_knight", "count": 2, "interval": 2.6},
			{"time": 36.0, "enemy": "slime_drone", "count": 5, "interval": 0.9},
			{"time": 46.0, "enemy": "dark_knight", "count": 2, "interval": 2.2}
		],
		"boss_trigger_hp_ratio": 0.85,
		"boss_enemy": "wyvern_mech"
	}
]
