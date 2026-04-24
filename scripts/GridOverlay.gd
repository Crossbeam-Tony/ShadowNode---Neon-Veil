extends Node2D

@export var config_path: NodePath = ^"../GridConfig"
@export var line_color: Color = Color(0.25, 0.55, 0.68, 0.11)
@export var major_line_color: Color = Color(0.35, 0.75, 0.88, 0.26)
@export var line_thickness: float = 1.0
@export var major_every: int = 4

var _config: Node

func _ready() -> void:
	_config = get_node_or_null(config_path)
	if _config and _config.has_signal("grid_updated"):
		_config.grid_updated.connect(func(): queue_redraw())
	if get_viewport():
		get_viewport().size_changed.connect(func(): queue_redraw())
	queue_redraw()

func _draw() -> void:
	if _config == null:
		return
	var tile_size: int = int(_config.tile_size)
	var cols: int = int(_config.cols)
	var rows: int = int(_config.rows)
	if bool(_config.get("isometric_enabled")) and _config.has_method("iso_cell_diamond"):
		for cx in range(cols):
			for cy in range(rows):
				var cell := Vector2i(cx, cy)
				var pts: PackedVector2Array = _config.iso_cell_diamond(cell)
				var major: bool = (cx % major_every) == 0 or (cy % major_every) == 0
				var col: Color = major_line_color if major else line_color
				for k in range(4):
					var a: Vector2 = pts[k]
					var b: Vector2 = pts[(k + 1) % 4]
					draw_line(a, b, col, line_thickness)
		return
	var origin: Vector2 = _config.origin
	for c in range(cols + 1):
		var x := origin.x + float(c * tile_size)
		var is_major := (c % major_every) == 0
		var color := major_line_color if is_major else line_color
		draw_line(Vector2(x, origin.y), Vector2(x, origin.y + rows * tile_size), color, line_thickness)
	for r in range(rows + 1):
		var y := origin.y + float(r * tile_size)
		var is_major_r := (r % major_every) == 0
		var color_r := major_line_color if is_major_r else line_color
		draw_line(Vector2(origin.x, y), Vector2(origin.x + cols * tile_size, y), color_r, line_thickness)
