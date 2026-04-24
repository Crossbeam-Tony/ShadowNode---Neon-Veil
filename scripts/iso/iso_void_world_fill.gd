extends Node2D
## Opaque [member IsoTilesetBuilder.VOID_BG_COLOR] behind the map. Optional [code]assets/tiles/space/*[/code] only in a **thin ring** just outside the grid (cheap); the rest of the padded rect is a single flat fill.

## From this node: go up to [IsoLevel], then into [YSort/Ground].
@export var tile_map_path: NodePath = ^"../YSort/Ground"
## World‑space grow around the map diamond; keep modest — large values widen the void rect and cost more fill.
@export var margin: float = 220.0
## Only map cells **outside** the board and within this Chebyshev distance (in cells) of the board edge get space textures (avoids huge mosaics).
@export_range(1, 48, 1) var void_space_ring_cells: int = 12
## Pixels of padding around the tight ring bbox inside the cached mosaic.
@export var mosaic_inner_pad_px: int = 96
## If the ring mosaic would exceed this many pixels, skip textures (solid void only).
@export var mosaic_max_pixels: int = 2400000

var _gw: int = 1
var _gh: int = 1
var _mosaic_tex: ImageTexture
var _mosaic_top_left: Vector2 = Vector2.ZERO
var _space_images: Array[Image] = []


func configure(gw: int, gh: int) -> void:
	_gw = maxi(1, gw)
	_gh = maxi(1, gh)
	_rebuild_mosaic()
	queue_redraw()


func _ready() -> void:
	z_index = -100
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	queue_redraw()


func _compute_fill_rect(tm: TileMap) -> Rect2:
	var min_v := Vector2(1e18, 1e18)
	var max_v := Vector2(-1e18, -1e18)
	for c: Vector2i in [Vector2i.ZERO, Vector2i(_gw, 0), Vector2i(_gw, _gh), Vector2i(0, _gh)]:
		var gp: Vector2 = tm.to_global(tm.map_to_local(c))
		var lp: Vector2 = to_local(gp)
		min_v.x = minf(min_v.x, lp.x)
		min_v.y = minf(min_v.y, lp.y)
		max_v.x = maxf(max_v.x, lp.x)
		max_v.y = maxf(max_v.y, lp.y)
	return Rect2(min_v, max_v - min_v).grow(margin)


func _outside_grid_chebyshev(cx: int, cy: int) -> int:
	if cx >= 0 and cx < _gw and cy >= 0 and cy < _gh:
		return 0
	var nx: int = clampi(cx, 0, _gw - 1)
	var ny: int = clampi(cy, 0, _gh - 1)
	return maxi(absi(cx - nx), absi(cy - ny))


func _load_space_images() -> bool:
	_space_images.clear()
	for p: String in IsoTilesetBuilder.list_space_texture_paths():
		var im: Image = Image.load_from_file(p)
		if im == null or im.is_empty():
			continue
		if im.get_format() != Image.FORMAT_RGBA8:
			im.convert(Image.FORMAT_RGBA8)
		_space_images.append(im)
	return not _space_images.is_empty()


func _rebuild_mosaic() -> void:
	_mosaic_tex = null
	if not _load_space_images():
		return
	var tm: TileMap = get_node_or_null(tile_map_path) as TileMap
	if tm == null:
		return
	var r: Rect2 = _compute_fill_rect(tm)
	var ring: int = maxi(1, void_space_ring_cells)
	var pad_i: int = maxi(48, mosaic_inner_pad_px)
	var tw: int = IsoTilesetBuilder.TILE_SIZE.x
	var th: int = IsoTilesetBuilder.TILE_SIZE.y
	var bl := Vector2(1e18, 1e18)
	var tr := Vector2(-1e18, -1e18)
	var any: bool = false
	for cy: int in range(-ring, _gh + ring):
		for cx: int in range(-ring, _gw + ring):
			if cx >= 0 and cx < _gw and cy >= 0 and cy < _gh:
				continue
			if _outside_grid_chebyshev(cx, cy) > ring:
				continue
			var center_global: Vector2 = tm.to_global(tm.map_to_local(Vector2i(cx, cy)))
			var top_left_void: Vector2 = to_local(center_global) - Vector2(float(tw) * 0.5, float(th) * 0.5)
			var cell_rect := Rect2(top_left_void, Vector2(float(tw), float(th)))
			if not cell_rect.intersects(r):
				continue
			bl.x = minf(bl.x, top_left_void.x)
			bl.y = minf(bl.y, top_left_void.y)
			tr.x = maxf(tr.x, top_left_void.x + float(tw))
			tr.y = maxf(tr.y, top_left_void.y + float(th))
			any = true
	if not any:
		return
	var iw: int = maxi(1, ceili(tr.x - bl.x) + 2 * pad_i)
	var ih: int = maxi(1, ceili(tr.y - bl.y) + 2 * pad_i)
	var area: int = iw * ih
	if area > maxi(65536, mosaic_max_pixels):
		return
	var img: Image = Image.create(iw, ih, false, Image.FORMAT_RGBA8)
	img.fill(IsoTilesetBuilder.VOID_BG_COLOR)
	var salt: int = int(hash(_gw) ^ hash(_gh))
	var n_tex: int = _space_images.size()
	for cy2: int in range(-ring, _gh + ring):
		for cx2: int in range(-ring, _gw + ring):
			if cx2 >= 0 and cx2 < _gw and cy2 >= 0 and cy2 < _gh:
				continue
			if _outside_grid_chebyshev(cx2, cy2) > ring:
				continue
			var cg2: Vector2 = tm.to_global(tm.map_to_local(Vector2i(cx2, cy2)))
			var top_left2: Vector2 = to_local(cg2) - Vector2(float(tw) * 0.5, float(th) * 0.5)
			var cell_rect2 := Rect2(top_left2, Vector2(float(tw), float(th)))
			if not cell_rect2.intersects(r):
				continue
			var dst_x: int = int(floor(top_left2.x - bl.x)) + pad_i
			var dst_y: int = int(floor(top_left2.y - bl.y)) + pad_i
			if dst_x < 0 or dst_y < 0 or dst_x + tw > iw or dst_y + th > ih:
				continue
			var pick: int = int(absi(hash(Vector3i(cx2, cy2, salt)))) % n_tex
			IsoTilesetBuilder.paint_src_image_into_iso_cell_rect(img, Rect2i(dst_x, dst_y, tw, th), _space_images[pick], 0)
	_mosaic_tex = ImageTexture.create_from_image(img)
	_mosaic_top_left = bl - Vector2(float(pad_i), float(pad_i))


func _draw() -> void:
	var tm: TileMap = get_node_or_null(tile_map_path) as TileMap
	if tm == null:
		return
	var r: Rect2 = _compute_fill_rect(tm)
	draw_rect(r, IsoTilesetBuilder.VOID_BG_COLOR, true)
	if _mosaic_tex != null:
		draw_texture(_mosaic_tex, _mosaic_top_left)
