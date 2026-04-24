extends Node2D
## Iso diamond outline; stronger near the walkway. **Path** and **tower locator** cells have no outline.
## Defaults are intentionally very faint so art and path read first; set [member enabled] to false to hide entirely.

@export var enabled: bool = true
## Beyond this distance (cells) from the walkway, lines are effectively invisible.
@export_range(4.0, 80.0, 0.5) var fade_distance_cells: float = 18.0
## Alpha on cells touching the path (after easing); not drawn on path tiles.
@export_range(0.0, 0.6, 0.01) var max_line_alpha: float = 0.055
## >1 = stay strong longer, then drop off faster toward [member fade_distance_cells].
@export_range(0.5, 3.0, 0.05) var alpha_gamma: float = 1.35
@export_range(0.5, 3.0, 0.05) var line_width: float = 1.0
@export var line_color: Color = Color(0.52, 0.53, 0.56, 1.0)
@export_range(2, 16, 1) var major_every: int = 4
@export_range(1.0, 2.0, 0.02) var major_alpha_mul: float = 1.06

var _tile_map: TileMap
var _gw: int = 0
var _gh: int = 0
var _path_cells: Array[Vector2i] = []
var _path_lookup: Dictionary = {}
var _tower_locators: Dictionary = {}


func configure(tile_map: TileMap, gw: int, gh: int, path_cells: Array[Vector2i], path_lookup: Dictionary, tower_locators: Dictionary) -> void:
	_tile_map = tile_map
	_gw = maxi(1, gw)
	_gh = maxi(1, gh)
	_path_cells = path_cells.duplicate()
	_path_lookup = path_lookup.duplicate()
	_tower_locators = tower_locators.duplicate()
	queue_redraw()


func _ready() -> void:
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_vp_size_changed):
		vp.size_changed.connect(_on_vp_size_changed)


func _on_vp_size_changed() -> void:
	queue_redraw()


func _chebyshev_to_nearest_path(cell: Vector2i) -> int:
	if _path_cells.is_empty():
		return 9999
	var best: int = 999999
	for pc: Vector2i in _path_cells:
		var d: int = maxi(absi(cell.x - pc.x), absi(cell.y - pc.y))
		if d < best:
			best = d
	return best


func _alpha_for_cell(cell: Vector2i, major: bool) -> float:
	var d: float = float(_chebyshev_to_nearest_path(cell))
	var span: float = maxf(1.0, fade_distance_cells)
	var t: float = 1.0 - clampf(d / span, 0.0, 1.0)
	t = pow(t, alpha_gamma)
	var a: float = t * max_line_alpha
	if major:
		a *= major_alpha_mul
	return clampf(a, 0.0, 0.98)


func _diamond_corners_world(tm: TileMap, cell: Vector2i) -> PackedVector2Array:
	var ctr: Vector2 = tm.map_to_local(cell)
	var verts: PackedVector2Array = IsoTilesetBuilder.cell_diamond_vertices_centered()
	var out: PackedVector2Array = PackedVector2Array()
	out.resize(verts.size())
	for i: int in range(verts.size()):
		out[i] = tm.to_global(ctr + verts[i])
	return out


func _draw() -> void:
	if not enabled or _tile_map == null:
		return
	if _gw < 1 or _gh < 1:
		return
	for cy: int in range(_gh):
		for cx: int in range(_gw):
			var c: Vector2i = Vector2i(cx, cy)
			if _path_lookup.has(c):
				continue
			if _tower_locators.has(c):
				continue
			var major: bool = (cx % major_every) == 0 or (cy % major_every) == 0
			var a: float = _alpha_for_cell(c, major)
			if a < 0.002:
				continue
			var col: Color = line_color
			col.a = a
			var gpts: PackedVector2Array = _diamond_corners_world(_tile_map, c)
			for k: int in range(4):
				var p0: Vector2 = to_local(gpts[k])
				var p1: Vector2 = to_local(gpts[(k + 1) % 4])
				draw_line(p0, p1, col, line_width)
