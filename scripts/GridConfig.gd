extends Node

signal grid_updated

@export var base_tile_size: int = 32
@export var min_margin: int = 16
@export_range(1, 256, 1) var min_cols: int = 20
@export_range(1, 256, 1) var max_cols: int = 35
@export_range(1, 256, 1) var min_rows: int = 15
@export_range(1, 256, 1) var max_rows: int = 25
## 2:1 dimetric-style isometric (diamond tiles). When off, grid is top-down orthogonal.
@export var isometric_enabled: bool = true
@export_range(0, 8, 1) var grid_rows_trim: int = 2
@export_range(0, 8, 1) var grid_cols_trim: int = 0

var tile_size: int
var cols: int
var rows: int
var origin: Vector2

func _ready() -> void:
	if get_viewport():
		get_viewport().size_changed.connect(_recompute)
	_recompute()

func _recompute() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var size: Vector2 = vp.get_visible_rect().size
	var inner: Vector2 = size - Vector2(min_margin * 2, min_margin * 2)
	if isometric_enabled:
		_recompute_isometric(inner, size)
	else:
		_recompute_orthogonal(inner, size)
	emit_signal("grid_updated")

func _recompute_orthogonal(inner: Vector2, size: Vector2) -> void:
	var est_cols: int = int(floor(max(inner.x / float(base_tile_size), 1.0)))
	var est_rows: int = int(floor(max(inner.y / float(base_tile_size), 1.0)))
	cols = _clamp_cols(est_cols - grid_cols_trim)
	rows = _clamp_rows(est_rows - grid_rows_trim)
	tile_size = int(floor(min(inner.x / float(cols), inner.y / float(rows))))
	var ox: int = int(floor((size.x - float(cols * tile_size)) / 2.0))
	var oy: int = int(floor((size.y - float(rows * tile_size)) / 2.0))
	ox = max(min_margin, ox)
	oy = max(min_margin, oy)
	var right_margin: int = int(size.x) - (ox + cols * tile_size)
	if right_margin < min_margin:
		ox = int(size.x) - (cols * tile_size) - min_margin
	var bottom_margin: int = int(size.y) - (oy + rows * tile_size)
	if bottom_margin < min_margin:
		oy = int(size.y) - (rows * tile_size) - min_margin
	origin = Vector2(ox, oy)

func _recompute_isometric(inner: Vector2, size: Vector2) -> void:
	var est_cols: int = int(floor(max(inner.x / float(base_tile_size), 1.0)))
	var est_rows: int = int(floor(max(inner.y / float(base_tile_size), 1.0)))
	cols = _clamp_cols(est_cols - grid_cols_trim)
	rows = _clamp_rows(est_rows - grid_rows_trim)
	var ic: float = float(maxi(cols + rows, 2))
	## Fit diamond map: span ≈ (cols+rows) * half_w by (cols+rows) * half_h, half_w = ts/2, half_h = ts/4.
	var t1: int = int(floor(2.0 * inner.x / ic))
	var t2: int = int(floor(4.0 * inner.y / ic))
	tile_size = clampi(mini(t1, t2), 20, 256)
	var map_center_delta: Vector2 = _iso_map_center_offset()
	var vp_center: Vector2 = size * 0.5
	origin = vp_center - map_center_delta
	var bb: Rect2 = _iso_map_bounds_rect()
	var pad: float = float(min_margin)
	if bb.position.x < pad:
		origin.x += pad - bb.position.x
	if bb.position.y < pad:
		origin.y += pad - bb.position.y
	if bb.end.x > size.x - pad:
		origin.x -= bb.end.x - (size.x - pad)
	if bb.end.y > size.y - pad:
		origin.y -= bb.end.y - (size.y - pad)


## Resize the editor grid to match a loaded/saved map so [PathGrid.get_map_data] and [IsoLevel] agree on [code]cols[/code]/[code]rows[/code].
func apply_editor_map_dimensions(map_cols: int, map_rows: int) -> void:
	var c: int = _clamp_cols(map_cols)
	var r: int = _clamp_rows(map_rows)
	if c < 2 or r < 2:
		return
	cols = c
	rows = r
	var vp := get_viewport()
	if vp == null:
		emit_signal("grid_updated")
		return
	var size: Vector2 = vp.get_visible_rect().size
	var inner: Vector2 = size - Vector2(min_margin * 2, min_margin * 2)
	if isometric_enabled:
		_refit_isometric_for_current_dims(inner, size)
	else:
		_refit_orthogonal_for_current_dims(inner, size)
	emit_signal("grid_updated")


func randomize_grid_size_in_range() -> Vector2i:
	var cmin: int = max(1, min(min_cols, max_cols))
	var cmax: int = max(cmin, max(min_cols, max_cols))
	var rmin: int = max(1, min(min_rows, max_rows))
	var rmax: int = max(rmin, max(min_rows, max_rows))
	cols = randi_range(cmin, cmax)
	rows = randi_range(rmin, rmax)
	var vp := get_viewport()
	if vp:
		var size: Vector2 = vp.get_visible_rect().size
		var inner: Vector2 = size - Vector2(min_margin * 2, min_margin * 2)
		if isometric_enabled:
			_refit_isometric_for_current_dims(inner, size)
		else:
			_refit_orthogonal_for_current_dims(inner, size)
	emit_signal("grid_updated")
	return Vector2i(cols, rows)


func _refit_orthogonal_for_current_dims(inner: Vector2, size: Vector2) -> void:
	cols = _clamp_cols(cols)
	rows = _clamp_rows(rows)
	tile_size = int(floor(min(inner.x / float(cols), inner.y / float(rows))))
	var ox: int = int(floor((size.x - float(cols * tile_size)) / 2.0))
	var oy: int = int(floor((size.y - float(rows * tile_size)) / 2.0))
	ox = max(min_margin, ox)
	oy = max(min_margin, oy)
	var right_margin: int = int(size.x) - (ox + cols * tile_size)
	if right_margin < min_margin:
		ox = int(size.x) - (cols * tile_size) - min_margin
	var bottom_margin: int = int(size.y) - (oy + rows * tile_size)
	if bottom_margin < min_margin:
		oy = int(size.y) - (rows * tile_size) - min_margin
	origin = Vector2(ox, oy)


func _refit_isometric_for_current_dims(inner: Vector2, size: Vector2) -> void:
	cols = _clamp_cols(cols)
	rows = _clamp_rows(rows)
	var ic: float = float(maxi(cols + rows, 2))
	var t1: int = int(floor(2.0 * inner.x / ic))
	var t2: int = int(floor(4.0 * inner.y / ic))
	tile_size = clampi(mini(t1, t2), 20, 256)
	var map_center_delta: Vector2 = _iso_map_center_offset()
	var vp_center: Vector2 = size * 0.5
	origin = vp_center - map_center_delta
	var bb: Rect2 = _iso_map_bounds_rect()
	var pad: float = float(min_margin)
	if bb.position.x < pad:
		origin.x += pad - bb.position.x
	if bb.position.y < pad:
		origin.y += pad - bb.position.y
	if bb.end.x > size.x - pad:
		origin.x -= bb.end.x - (size.x - pad)
	if bb.end.y > size.y - pad:
		origin.y -= bb.end.y - (size.y - pad)


func _clamp_cols(v: int) -> int:
	var lo: int = max(1, min(min_cols, max_cols))
	var hi: int = max(lo, max(min_cols, max_cols))
	return clampi(v, lo, hi)


func _clamp_rows(v: int) -> int:
	var lo: int = max(1, min(min_rows, max_rows))
	var hi: int = max(lo, max(min_rows, max_rows))
	return clampi(v, lo, hi)

func iso_half_w() -> float:
	return float(tile_size) * 0.5

func iso_half_h() -> float:
	return float(tile_size) * 0.25

## Cell center in viewport/canvas space (same space as [member origin] + deltas).
func cell_center_world(cell: Vector2i) -> Vector2:
	if not isometric_enabled:
		return origin + Vector2(float(cell.x) * float(tile_size) + float(tile_size) * 0.5, float(cell.y) * float(tile_size) + float(tile_size) * 0.5)
	var hw: float = iso_half_w()
	var hh: float = iso_half_h()
	return origin + Vector2(float(cell.x - cell.y) * hw, float(cell.x + cell.y) * hh)

## Diamond corners around cell center (for drawing).
func iso_cell_diamond(cell: Vector2i) -> PackedVector2Array:
	var c: Vector2 = cell_center_world(cell)
	var hw: float = iso_half_w()
	var hh: float = iso_half_h()
	return PackedVector2Array([
		c + Vector2(0.0, -2.0 * hh),
		c + Vector2(hw, 0.0),
		c + Vector2(0.0, 2.0 * hh),
		c + Vector2(-hw, 0.0)
	])

func _iso_cell_center_delta(cell: Vector2i) -> Vector2:
	var hw: float = iso_half_w()
	var hh: float = iso_half_h()
	return Vector2(float(cell.x - cell.y) * hw, float(cell.x + cell.y) * hh)

func _iso_map_center_offset() -> Vector2:
	var b: Rect2 = _iso_bounds_in_origin_space()
	return b.get_center()

## Bounds of all tile diamonds when [member origin] is (0,0); used to center the map.
func _iso_bounds_in_origin_space() -> Rect2:
	var hw: float = iso_half_w()
	var hh: float = iso_half_h()
	var inf: float = 1e9
	var bmin := Vector2(inf, inf)
	var bmax := Vector2(-inf, -inf)
	for cx in range(cols):
		for cy in range(rows):
			var cen: Vector2 = _iso_cell_center_delta(Vector2i(cx, cy))
			var pts: Array = [
				cen + Vector2(0.0, -2.0 * hh),
				cen + Vector2(hw, 0.0),
				cen + Vector2(0.0, 2.0 * hh),
				cen + Vector2(-hw, 0.0)
			]
			for p: Vector2 in pts:
				bmin.x = minf(bmin.x, p.x)
				bmin.y = minf(bmin.y, p.y)
				bmax.x = maxf(bmax.x, p.x)
				bmax.y = maxf(bmax.y, p.y)
	return Rect2(bmin, bmax - bmin)

func _iso_map_bounds_rect() -> Rect2:
	var b0: Rect2 = _iso_bounds_in_origin_space()
	return Rect2(b0.position + origin, b0.size)

## Nearest cell for a point in the same space as [method cell_center_world].
func world_to_cell(world: Vector2) -> Variant:
	if not isometric_enabled:
		var local: Vector2 = world - origin
		if local.x < 0.0 or local.y < 0.0:
			return null
		var cell := Vector2i(int(floor(local.x / float(tile_size))), int(floor(local.y / float(tile_size))))
		if cell.x < 0 or cell.x >= cols or cell.y < 0 or cell.y >= rows:
			return null
		return cell
	var p: Vector2 = world - origin
	var hw: float = iso_half_w()
	var hh: float = iso_half_h()
	if hw < 0.001 or hh < 0.001:
		return null
	var a: float = p.x / hw
	var b: float = p.y / hh
	var cxf: float = (a + b) * 0.5
	var cyf: float = (b - a) * 0.5
	var cell_i := Vector2i(roundi(cxf), roundi(cyf))
	if cell_i.x >= 0 and cell_i.x < cols and cell_i.y >= 0 and cell_i.y < rows:
		if _iso_point_in_cell_diamond(p, cell_i):
			return cell_i
	for ox in range(-1, 2):
		for oy in range(-1, 2):
			var t: Vector2i = cell_i + Vector2i(ox, oy)
			if t.x < 0 or t.x >= cols or t.y < 0 or t.y >= rows:
				continue
			if _iso_point_in_cell_diamond(p, t):
				return t
	## Do **not** scan the whole grid here — this function is called from hot paths (e.g. path outline drawing);
	## an O(cols×rows) fallback can freeze or crash the engine on large maps.
	return null

func _iso_point_in_cell_diamond(local_from_origin: Vector2, cell: Vector2i) -> bool:
	var c: Vector2 = _iso_cell_center_delta(cell)
	var hw: float = iso_half_w()
	var hh: float = iso_half_h()
	var q: Vector2 = local_from_origin - c
	## Rhombus: |x|/hw + |y|/(2*hh) <= 1  for axis-aligned diamond in skew space — approximate with Manhattan in rotated space:
	return absf(q.x) / hw + absf(q.y) / maxf(0.001, 2.0 * hh) <= 1.0 + 0.08
