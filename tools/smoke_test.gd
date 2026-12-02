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

	# 2. Test FeverSystem rapid-merge escalation to LV 5
	var fever := FeverSystem.new()
	for i in range(25):
		fever.register_merge(1, 16)
	assert(fever.level == FeverSystem.MAX_LEVEL, "Expected FeverSystem to reach MAX_LEVEL (5)")
	assert(fever.get_multiplier() == 5.0, "Expected 5.0x multiplier at MAX_LEVEL")
	assert(fever.get_pitch_scale() > 1.3, "Expected accelerated BGM pitch scale at MAX_LEVEL")
	assert(fever.get_level_progress_ratio() >= 0.0, "Expected valid progress ratio")
	fever.free()
	print("[PASS] FeverSystem rapid-merge escalation (LV 0 -> LV 5)")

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
