extends RefCounted
## Experimental greedy cardinal path (chat "theory" sketch): biased straight runs, periodic forced turns,
## Manhattan fallback when the proposed step is out of bounds. **No** self-avoidance / buffer rules — only bounds + step cap.
##
## Use [member PathGrid.use_theory_path_generator] to try it from the map editor, or call [method generate].

enum Direction { NORTH, EAST, SOUTH, WEST }


func _dir_to_vec(d: int) -> Vector2i:
	match d:
		Direction.NORTH:
			return Vector2i(0, -1)
		Direction.EAST:
			return Vector2i(1, 0)
		Direction.SOUTH:
			return Vector2i(0, 1)
		Direction.WEST:
			return Vector2i(-1, 0)
	return Vector2i.ZERO


func _turn_opposite(d: int) -> int:
	match d:
		Direction.NORTH:
			return Direction.SOUTH
		Direction.SOUTH:
			return Direction.NORTH
		Direction.EAST:
			return Direction.WEST
		Direction.WEST:
			return Direction.EAST
	return d


func _random_perpendicular(rng: RandomNumberGenerator, d: int) -> int:
	if d == Direction.NORTH or d == Direction.SOUTH:
		return Direction.EAST if rng.randf() < 0.5 else Direction.WEST
	return Direction.NORTH if rng.randf() < 0.5 else Direction.SOUTH


func _heading_toward_end(rng: RandomNumberGenerator, pos: Vector2i, end_pos: Vector2i) -> int:
	var dx: int = end_pos.x - pos.x
	var dy: int = end_pos.y - pos.y
	if dx == 0 and dy == 0:
		return Direction.EAST
	if absi(dx) >= absi(dy):
		return Direction.EAST if dx > 0 else Direction.WEST
	return Direction.SOUTH if dy > 0 else Direction.NORTH


func _is_in_bounds(cols: int, rows: int, p: Vector2i) -> bool:
	return p.x >= 0 and p.x < cols and p.y >= 0 and p.y < rows


func _force_toward_end(cols: int, rows: int, pos: Vector2i, end_pos: Vector2i) -> Vector2i:
	if pos.x < end_pos.x and pos.x + 1 < cols:
		return Vector2i(pos.x + 1, pos.y)
	if pos.x > end_pos.x and pos.x - 1 >= 0:
		return Vector2i(pos.x - 1, pos.y)
	if pos.y < end_pos.y and pos.y + 1 < rows:
		return Vector2i(pos.x, pos.y + 1)
	if pos.y > end_pos.y and pos.y - 1 >= 0:
		return Vector2i(pos.x, pos.y - 1)
	## Already aligned on one axis — nudge along the other if possible.
	if pos.x == end_pos.x:
		if pos.y < end_pos.y and pos.y + 1 < rows:
			return Vector2i(pos.x, pos.y + 1)
		if pos.y > end_pos.y and pos.y - 1 >= 0:
			return Vector2i(pos.x, pos.y - 1)
	if pos.y == end_pos.y:
		if pos.x < end_pos.x and pos.x + 1 < cols:
			return Vector2i(pos.x + 1, pos.y)
		if pos.x > end_pos.x and pos.x - 1 >= 0:
			return Vector2i(pos.x - 1, pos.y)
	return pos


func _decide_next_turn(rng: RandomNumberGenerator, d: int) -> int:
	## After min segment: prefer a perpendicular "wiggle" (theory didn't specify — keep it simple).
	if rng.randf() < 0.55:
		return _random_perpendicular(rng, d)
	return _turn_opposite(d)


func _turn_opposite_or_random(rng: RandomNumberGenerator, d: int) -> int:
	if rng.randf() < 0.72:
		return _turn_opposite(d)
	return _random_perpendicular(rng, d)


func _get_next_position(
	rng: RandomNumberGenerator,
	cols: int,
	rows: int,
	pos: Vector2i,
	end_pos: Vector2i,
	heading: int,
) -> Vector2i:
	## Mirrors the sketch: usually extend [param heading]; sometimes retarget heading then step.
	var h: int = heading
	if rng.randf() < 0.65:
		pass
	else:
		if rng.randf() < 0.70:
			h = _turn_opposite(h)
		else:
			h = _random_perpendicular(rng, h)
	var nxt: Vector2i = pos + _dir_to_vec(h)
	if not _is_in_bounds(cols, rows, nxt):
		nxt = _force_toward_end(cols, rows, pos, end_pos)
	return nxt


## Returns a cardinal-only polyline from [param start] to [param end] inside [code]0..cols-1[/code], [code]0..rows-1[/code],
## or empty if [param max_steps] exceeded (stuck / oscillation).
func generate(
	cols: int,
	rows: int,
	start: Vector2i,
	end: Vector2i,
	rng: Variant = null,
	max_straight_timer: int = 12,
	early_turn_after: int = 3,
	early_turn_chance: float = 0.45,
	max_steps: int = -1,
) -> Array[Vector2i]:
	var c: int = maxi(2, cols)
	var r: int = maxi(2, rows)
	var rng_use: RandomNumberGenerator
	if rng is RandomNumberGenerator:
		rng_use = rng as RandomNumberGenerator
	else:
		rng_use = RandomNumberGenerator.new()
	var cap: int = max_steps
	if cap < 0:
		cap = c * r * 8
	var path: Array[Vector2i] = []
	var pos: Vector2i = start
	path.append(pos)
	var heading: int = _heading_toward_end(rng_use, pos, end)
	var current_segment_length: int = 0
	var steps: int = 0
	while pos != end and steps < cap:
		steps += 1
		var next_pos: Vector2i = _get_next_position(rng_use, c, r, pos, end, heading)
		if not _is_in_bounds(c, r, next_pos):
			next_pos = _force_toward_end(c, r, pos, end)
		if not _is_in_bounds(c, r, next_pos):
			var _bad: Array[Vector2i] = []
			return _bad
		if next_pos == pos:
			var _stuck: Array[Vector2i] = []
			return _stuck
		## Sync heading to the step we actually took (sketch conflated this; keeps later moves coherent).
		var step: Vector2i = next_pos - pos
		if step != Vector2i.ZERO:
			if absi(step.x) > absi(step.y):
				heading = Direction.EAST if step.x > 0 else Direction.WEST
			else:
				heading = Direction.SOUTH if step.y > 0 else Direction.NORTH
		path.append(next_pos)
		pos = next_pos
		current_segment_length += 1
		if current_segment_length >= max_straight_timer:
			heading = _turn_opposite_or_random(rng_use, heading)
			current_segment_length = 0
		elif current_segment_length >= early_turn_after and rng_use.randf() < early_turn_chance:
			heading = _decide_next_turn(rng_use, heading)
			current_segment_length = 0
	if pos != end:
		var _fail: Array[Vector2i] = []
		return _fail
	return path
