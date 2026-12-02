class_name BoardLogic
extends RefCounted

const SIZE := 4

# grid[r][c] holds tile_id (0 if empty)
var grid: Array = []
# tiles[id] = { "id": int, "value": int, "r": int, "c": int }
var tiles: Dictionary = {}
var _next_id: int = 1
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()
	reset()


func reset() -> void:
	grid.clear()
	for r in range(SIZE):
		var row: Array = []
		for c in range(SIZE):
			row.append(0)
		grid.append(row)
	tiles.clear()
	_next_id = 1


func spawn_random() -> Dictionary:
	var empties: Array[Vector2i] = []
	for r in range(SIZE):
		for c in range(SIZE):
			if grid[r][c] == 0:
				empties.append(Vector2i(c, r))
	if empties.is_empty():
		return {}
	var pos: Vector2i = empties[_rng.randi_range(0, empties.size() - 1)]
	var val: int = 4 if _rng.randf() < 0.1 else 2
	var id := _next_id
	_next_id += 1
	grid[pos.y][pos.x] = id
	var tile := {"id": id, "value": val, "r": pos.y, "c": pos.x}
	tiles[id] = tile
	return {"id": id, "pos": pos, "value": val}


func get_max_tile() -> int:
	var m := 0
	for id in tiles:
		var v: int = tiles[id]["value"]
		if v > m:
			m = v
	return m


func can_move() -> bool:
	for r in range(SIZE):
		for c in range(SIZE):
			var id: int = grid[r][c]
			if id == 0:
				return true
			var val: int = tiles[id]["value"]
			if c + 1 < SIZE and grid[r][c + 1] != 0 and tiles[grid[r][c + 1]]["value"] == val:
				return true
			if r + 1 < SIZE and grid[r + 1][c] != 0 and tiles[grid[r + 1][c]]["value"] == val:
				return true
	return false


func move(dir: Vector2i) -> Dictionary:
	var moved := false
	var movements: Array = []
	var merges: Array = []
	var base_points := 0
	var max_merged_value := 0

	# Process each line (4 lines total) in the direction of movement
	for line_idx in range(SIZE):
		var coords: Array[Vector2i] = []
		for step in range(SIZE):
			if dir == Vector2i(-1, 0): # LEFT
				coords.append(Vector2i(step, line_idx))
			elif dir == Vector2i(1, 0): # RIGHT
				coords.append(Vector2i(SIZE - 1 - step, line_idx))
			elif dir == Vector2i(0, -1): # UP
				coords.append(Vector2i(line_idx, step))
			elif dir == Vector2i(0, 1): # DOWN
				coords.append(Vector2i(line_idx, SIZE - 1 - step))

		# Collect existing tile IDs along this line
		var line_ids: Array[int] = []
		for p in coords:
			var id: int = grid[p.y][p.x]
			if id != 0:
				line_ids.append(id)

		# Clear line in grid
		for p in coords:
			grid[p.y][p.x] = 0

		var write_idx := 0
		var i := 0
		while i < line_ids.size():
			var id_a: int = line_ids[i]
			var tile_a: Dictionary = tiles[id_a]
			var from_a := Vector2i(tile_a["c"], tile_a["r"])
			var target_pos: Vector2i = coords[write_idx]

			if i + 1 < line_ids.size() and tiles[line_ids[i + 1]]["value"] == tile_a["value"]:
				# Merge id_a and id_b into a new tile at target_pos
				var id_b: int = line_ids[i + 1]
				var tile_b: Dictionary = tiles[id_b]
				var from_b := Vector2i(tile_b["c"], tile_b["r"])
				var new_val: int = tile_a["value"] * 2
				var new_id := _next_id
				_next_id += 1

				moved = true
				base_points += new_val
				if new_val > max_merged_value:
					max_merged_value = new_val

				movements.append({"id": id_a, "from": from_a, "to": target_pos, "consumed": true})
				movements.append({"id": id_b, "from": from_b, "to": target_pos, "consumed": true})
				merges.append({
					"new_id": new_id,
					"from_a": id_a,
					"from_b": id_b,
					"pos": target_pos,
					"value": new_val
				})

				tiles.erase(id_a)
				tiles.erase(id_b)
				tiles[new_id] = {"id": new_id, "value": new_val, "r": target_pos.y, "c": target_pos.x}
				grid[target_pos.y][target_pos.x] = new_id

				write_idx += 1
				i += 2
			else:
				# Slide id_a to target_pos
				if from_a != target_pos:
					moved = true
				movements.append({"id": id_a, "from": from_a, "to": target_pos, "consumed": false})
				tile_a["r"] = target_pos.y
				tile_a["c"] = target_pos.x
				grid[target_pos.y][target_pos.x] = id_a
				write_idx += 1
				i += 1

	var spawned := {}
	if moved:
		spawned = spawn_random()

	return {
		"moved": moved,
		"movements": movements,
		"merges": merges,
		"spawned": spawned,
		"base_points": base_points,
		"max_merged_value": max_merged_value,
	}
