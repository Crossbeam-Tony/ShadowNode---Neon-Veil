extends Node2D
## Hidden dimetric companion under [PathGrid]: holds [Path2D] synced by [method PathGrid._sync_enemy_path_curve]
## and optional TileMap path preview for the map editor. Isometric play uses [IsoLevel] only.

@export var tile_size: int = 32
@export var use_path_tilemap_render: bool = true
@export var path_tile_source_id: int = -1
@export var path_tile_atlas_coords: Vector2i = Vector2i.ZERO
@export var paint_path_to_buildable_overlay: bool = false

@onready var tilemap_ground: TileMap = $TileMap_Ground
@onready var tilemap_path: TileMap = $TileMap_Path
@onready var tilemap_buildable: TileMap = $TileMap_Buildable
@onready var path: Path2D = $Path


func _ready() -> void:
	var path_grid: Node = get_node_or_null("../PathGrid")
	if path_grid and path_grid.has_signal("path_cells_changed"):
		path_grid.path_cells_changed.connect(_on_path_cells_changed)
	var grid_config: Node = get_node_or_null("../GridConfig")
	if grid_config and grid_config.has_signal("grid_updated"):
		grid_config.grid_updated.connect(_on_grid_updated)
	call_deferred("_initial_sync_from_path_grid")


func get_enemy_path() -> Path2D:
	return path


func _initial_sync_from_path_grid() -> void:
	var path_grid: Node = get_node_or_null("../PathGrid")
	if path_grid == null:
		return
	if "path_cells" in path_grid:
		_on_path_cells_changed(path_grid.path_cells)


func _on_grid_updated() -> void:
	if not use_path_tilemap_render:
		return
	var path_grid: Node = get_node_or_null("../PathGrid")
	if path_grid == null:
		return
	if "path_cells" in path_grid:
		_on_path_cells_changed(path_grid.path_cells)


func _on_path_cells_changed(path_cells: Array) -> void:
	if not use_path_tilemap_render:
		return
	_paint_path_cells(path_cells)


func _paint_path_cells(path_cells: Array) -> void:
	if path_tile_source_id < 0:
		return
	var path_grid: Node = get_node_or_null("../PathGrid")
	if path_grid and "show_vector_path_preview" in path_grid:
		path_grid.show_vector_path_preview = false
	if tilemap_path:
		tilemap_path.clear()
	if paint_path_to_buildable_overlay and tilemap_buildable:
		tilemap_buildable.clear()
	for c in path_cells:
		if not (c is Vector2i):
			continue
		var cell: Vector2i = c as Vector2i
		if tilemap_path:
			tilemap_path.set_cell(0, cell, path_tile_source_id, path_tile_atlas_coords)
		if paint_path_to_buildable_overlay and tilemap_buildable:
			tilemap_buildable.set_cell(0, cell, path_tile_source_id, path_tile_atlas_coords)
