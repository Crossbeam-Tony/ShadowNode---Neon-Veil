extends RefCounted
class_name IsoPathfinder
## [AStarGrid2D] on logical map cells. Only non-solid cells are walkable (path tiles minus tower blocks).

var astar: AStarGrid2D
var cols: int = 0
var rows: int = 0
## Cells that are part of the designed walkway (enemies may use).
var path_cells: Dictionary = {}
## Path cells blocked by towers (illegal placement or future mechanics).
var blocked_path_cells: Dictionary = {}


func configure(p_cols: int, p_rows: int, walkable_path: Array[Vector2i]) -> void:
	cols = p_cols
	rows = p_rows
	path_cells.clear()
	blocked_path_cells.clear()
	for c in walkable_path:
		path_cells[c] = true
	astar = AStarGrid2D.new()
	astar.region = Rect2i(0, 0, cols, rows)
	## Grid indices only; world positions come from [method TileMap.map_to_local].
	astar.cell_size = Vector2(1, 1)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	## AStarGrid2D must be initialized before set_point_solid() calls.
	astar.update()
	_refresh_solid()


func _refresh_solid() -> void:
	if astar == null:
		return
	for y in range(rows):
		for x in range(cols):
			var id := Vector2i(x, y)
			var on_path: bool = path_cells.has(id)
			var blocked: bool = blocked_path_cells.has(id)
			## Solid if off-path OR a tower blocks this path tile.
			astar.set_point_solid(id, (not on_path) or blocked)


## Call after placing/removing a tower on a path cell (should be rare if placement is valid).
func set_tower_blocks_cell(cell: Vector2i, blocks: bool) -> void:
	if astar == null or not path_cells.has(cell):
		return
	if blocks:
		blocked_path_cells[cell] = true
	else:
		blocked_path_cells.erase(cell)
	_refresh_solid()


func clear_path_blocks() -> void:
	blocked_path_cells.clear()
	_refresh_solid()


func has_path(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	if astar == null:
		return false
	var ids: Variant = astar.get_id_path(from_cell, to_cell)
	return ids != null and int(ids.size()) > 0


## Returns ordered [Vector2i] cells from start to goal, or empty if blocked.
func get_cell_path(from_cell: Vector2i, to_cell: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if astar == null:
		return out
	var raw: Variant = astar.get_id_path(from_cell, to_cell)
	for i in range(raw.size()):
		var v: Variant = raw[i]
		if v is Vector2i:
			out.append(v)
		else:
			out.append(Vector2i(int(v.x), int(v.y)))
	return out
