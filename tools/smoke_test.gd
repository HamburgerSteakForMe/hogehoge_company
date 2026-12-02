extends SceneTree

func _init() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	print("=== Running HYPER 2048 Headless Smoke Tests ===")

	# 1. Test BoardLogic merge mechanics
	var logic := BoardLogic.new()
	logic.reset()
	logic.tiles = {
		1: {"id": 1, "value": 2, "r": 0, "c": 0},
		2: {"id": 2, "value": 2, "r": 0, "c": 1},
	}
	logic.grid[0][0] = 1
	logic.grid[0][1] = 2
	logic._next_id = 3

	var res := logic.move(Vector2i(-1, 0))
	assert(res["moved"] == true, "Expected board to move")
	assert(res["merges"].size() == 1, "Expected 1 merge")
	assert(res["base_points"] == 4, "Expected 4 base points")
	assert(res["max_merged_value"] == 4, "Expected merged tile 4")
	assert(logic.can_move() == true, "Board should still have moves")
	print("[PASS] BoardLogic merge & slide mechanics")

	# 2. Test FeverSystem max-tile cap boundaries (<8->1, <32->2, <128->3, <512->4, <2048->5, >=2048->6 MAX)
	assert(FeverSystem.get_cap_for_tile(2) == 1, "Expected cap 1 for tile 2")
	assert(FeverSystem.get_cap_for_tile(4) == 1, "Expected cap 1 for tile 4 (<8)")
	assert(FeverSystem.get_cap_for_tile(8) == 2, "Expected cap 2 for tile 8")
	assert(FeverSystem.get_cap_for_tile(16) == 2, "Expected cap 2 for tile 16 (<32)")
	assert(FeverSystem.get_cap_for_tile(32) == 3, "Expected cap 3 for tile 32")
	assert(FeverSystem.get_cap_for_tile(64) == 3, "Expected cap 3 for tile 64 (<128)")
	assert(FeverSystem.get_cap_for_tile(128) == 4, "Expected cap 4 for tile 128")
	assert(FeverSystem.get_cap_for_tile(256) == 4, "Expected cap 4 for tile 256 (<512)")
	assert(FeverSystem.get_cap_for_tile(512) == 5, "Expected cap 5 for tile 512")
	assert(FeverSystem.get_cap_for_tile(1024) == 5, "Expected cap 5 for tile 1024 (<2048)")
	assert(FeverSystem.get_cap_for_tile(2048) == FeverSystem.MAX_LEVEL, "Expected cap MAX (6) for tile 2048")

	var fever := FeverSystem.new()
	fever.reset(4)
	# Even after 20 rapid merges with max_tile=4 (<8), level MUST stay capped at 1!
	for i in range(20):
		fever.register_merge(1, 4, 4)
	assert(fever.level == 1, "Expected level capped at 1 while max_tile < 8")

	# Unlocking 2048 tile alone MUST NOT auto-jump level!
	fever.set_max_tile(2048)
	assert(fever.level_cap == FeverSystem.MAX_LEVEL, "Expected cap unlocked to MAX at 2048")
	assert(fever.level == 1, "Unlocking cap must NOT automatically raise fever level!")

	# Merging rapidly after 2048 unlock reaches LV.MAX (6)
	for i in range(30):
		fever.register_merge(1, 64, 2048)
	assert(fever.level == FeverSystem.MAX_LEVEL, "Expected FeverSystem to reach MAX_LEVEL (6) after 2048 + rapid merges")
	assert(fever.get_multiplier() == 8.0, "Expected 8.0x multiplier at MAX_LEVEL")
	assert(fever.get_pitch_scale() > 1.38, "Expected accelerated BGM pitch scale at MAX_LEVEL")
	assert(fever.get_level_progress_ratio() >= 0.0, "Expected valid progress ratio")
	fever.free()
	print("[PASS] FeverSystem max-tile caps & rapid-merge escalation (LV 0 -> LV MAX)")

	# 3. Verify Main.tscn loads, script parses, _ready() executes, and gameplay moves run cleanly!
	var main_scene: PackedScene = load("res://scenes/Main.tscn")
	assert(main_scene != null, "Failed to load res://scenes/Main.tscn")
	var inst := main_scene.instantiate()
	assert(inst != null, "Failed to instantiate Main.tscn")
	assert(inst.get_script() != null, "Main.tscn script failed to attach (possible parse error!)")
	assert(inst.has_method("_try_move"), "Main.gd missing _try_move method!")

	root.add_child(inst)
	await process_frame
	await process_frame
	assert(inst.tile_views.size() == 2, "Expected 2 initial tiles spawned in Main._ready()")
	inst._try_move(Vector2i(-1, 0))
	inst._try_move(Vector2i(0, 1))
	await process_frame
	print("[PASS] Main.tscn mounted, _ready() + _process() + moves verified!")

	inst.queue_free()
	await process_frame
	print("=== ALL SMOKE TESTS PASSED ===")
	quit(0)
