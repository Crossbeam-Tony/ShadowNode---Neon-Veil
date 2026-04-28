extends RefCounted
class_name IsoPathTileSynth
## Procedural 128×64 [constant IsoTilesetBuilder.TILE_SIZE] path tiles when [code]res://assets/tiles/PATH/[/code] source PNGs are missing.
## Covers all straights, CCW/CW 90° corners (four variants each = [code]IsoPathTileCalibration[/code] F9 / turn increments) and a cross, with ~4.5px rim padding so the conduit reads inside the cell diamond (street) edge.

const W: int = 128
const H: int = 64
const CX: float = 64.0
const CY: float = 32.0
const HW: float = 64.0
const HH: float = 32.0
## Keep neon tube away from the diamond border (see [member IsoLevel.path_walk_edge_inset_px]).
const EDGE_PAD_PX: float = 4.5


static func _smoothstep_f(a: float, b: float, x: float) -> float:
	var t: float = clampf((x - a) / maxf(0.0001, b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## Manhattan metric for the iso diamond around [code](64, 32)[/code]; inside when [code]m &lt; 1[/code].
static func _diamond_man(x: int, y: int) -> float:
	var px: float = float(x) + 0.5 - CX
	var py: float = float(y) + 0.5 - CY
	return absf(px) / maxf(0.001, HW) + absf(py) / maxf(0.001, HH)


static func _dist_to_segment_sq(px: float, py: float, ax: float, ay: float, bx: float, by: float) -> float:
	var abx: float = bx - ax
	var aby: float = by - ay
	var apx: float = px - ax
	var apy: float = py - ay
	var t: float = clampf((apx * abx + apy * aby) / maxf(1e-6, abx * abx + aby * aby), 0.0, 1.0)
	var qx: float = ax + abx * t
	var qy: float = ay + aby * t
	var dx: float = px - qx
	var dy: float = py - qy
	return dx * dx + dy * dy


static func _dist_to_polyline_min_sq(px: float, py: float, segs: Array) -> float:
	## segs: Array of { "a": Vector2, "b": Vector2 }
	var dmin: float = 1.0e30
	for s in segs:
		if not s is Dictionary:
			continue
		var d: Dictionary = s as Dictionary
		var av: Vector2 = d.get("a", Vector2.ZERO) as Vector2
		var bv: Vector2 = d.get("b", Vector2.ZERO) as Vector2
		dmin = minf(dmin, _dist_to_segment_sq(px, py, av.x, av.y, bv.x, bv.y))
	return dmin


static func _make_blank() -> Image:
	return Image.create(W, H, false, Image.FORMAT_RGBA8)


static func _base_void(img: Image) -> void:
	for y0 in range(H):
		for x0 in range(W):
			img.set_pixel(x0, y0, Color(0, 0, 0, 0))


static func _paint_diamond_plate_and_conduit(
	img: Image, segs: Array, var_idx: int, accent_shift: bool
) -> void:
	var vmul: float = 1.0 + float(var_idx) * 0.06
	var base := Color(0.022, 0.03, 0.08, 1.0)
	var rim: Color = Color(0.08, 0.1, 0.16, 1.0)
	var ccore: Color = Color(0.1 * vmul, 0.9, 0.88, 1.0)
	var cglow: Color
	if accent_shift:
		ccore = ccore.lerp(Color(0.9, 0.25, 0.7, 1.0), 0.12 + float(var_idx) * 0.04)
		cglow = Color(0.6, 0.15, 0.85, 0.6)
	else:
		cglow = Color(0.12, 0.85, 0.92, 0.9)
	for y0 in range(H):
		for x0 in range(W):
			var man: float = _diamond_man(x0, y0)
			if man > 1.0:
				continue
			var px: float = float(x0) + 0.5
			var py: float = float(y0) + 0.5
			var dmin: float = sqrt(_dist_to_polyline_min_sq(px, py, segs))
			var c: Color = base
			if man > 0.72:
				c = base.lerp(rim, _smoothstep_f(0.72, 1.0, man) * 0.85)
			## Rounded tube: 4.5px padding from the diamond border via max segment distance
			if man > 1.0 - (EDGE_PAD_PX / 26.0):
				## Nearer rim: no neon
				if dmin < 18.0:
					c = c.lerp(cglow, 0.15 * (1.0 - man) * 0.5)
				img.set_pixel(x0, y0, c)
				continue
			if dmin < 2.0:
				c = c.lerp(ccore, 0.95)
			elif dmin < 4.0:
				c = c.lerp(cglow, _smoothstep_f(4.0, 2.0, dmin))
			elif dmin < 7.0:
				c = c.lerp(cglow, _smoothstep_f(7.0, 4.0, dmin) * 0.55)
			if man > 0.5:
				c = c.lerp(rim, (man - 0.5) * 0.2)
			img.set_pixel(x0, y0, c)


## [param segs] line segments; [param v] 0…3 = turn “increment” slot (F9) — shifts knee slightly and hue.
static func _build_with_segments(stem: String, v: int, segs: Array) -> Image:
	var img: Image = _make_blank()
	_base_void(img)
	var nud: float = float(v) * 0.65
	var s2: Array = []
	for s in segs:
		if not s is Dictionary:
			continue
		var d: Dictionary = s as Dictionary
		var a: Vector2 = d.get("a", Vector2.ZERO) as Vector2
		var b: Vector2 = d.get("b", Vector2.ZERO) as Vector2
		## Slight miter nudge for four bank variants
		if stem.find("N_TO_W") >= 0 or stem.find("W_TO_S") >= 0 or stem.find("S_TO_E") >= 0 or stem.find("E_TO_N") >= 0 or stem.find("N_TO_E") >= 0 or stem.find("E_TO_S") >= 0 or stem.find("S_TO_W") >= 0 or stem.find("W_TO_N") >= 0:
			a = a + Vector2(nud, -nud * 0.4)
			b = b + Vector2(-nud * 0.3, nud * 0.2)
		s2.append({"a": a, "b": b})
	_paint_diamond_plate_and_conduit(img, s2, v, (v + int(stem.length())) % 2 == 0)
	return img


static func _seg(ax: float, ay: float, bx: float, by: float) -> Dictionary:
	return {"a": Vector2(ax, ay), "b": Vector2(bx, by)}


## Returns [code]Image[/code] 128×64 or [code]null[/code] if [param res_path] is not a known PATH/ synthetic.
static func try_make_from_res_path(res_path: String) -> Image:
	if not (res_path.find("/PATH/") >= 0 or res_path.find("\\PATH\\") >= 0):
		return null
	var stem: String = res_path.get_file().get_basename()
	## Pads: pull segments inward from the diamond by EDGE_PAD_PX
	var py_t: float = 6.0 + EDGE_PAD_PX
	var py_b: float = 56.0 - EDGE_PAD_PX
	var px_l: float = 8.0 + EDGE_PAD_PX
	var px_r: float = 120.0 - EDGE_PAD_PX
	if stem == "PATH_N":
		return _build_with_segments(stem, 0, [_seg(CX, py_t, CX, py_b)])
	if stem == "PATH_S":
		return _build_with_segments(stem, 0, [_seg(CX, py_b, CX, py_t)])
	if stem == "PATH_E":
		return _build_with_segments(stem, 0, [_seg(px_r, CY, px_l, CY)])
	if stem == "PATH_W":
		return _build_with_segments(stem, 0, [_seg(px_l, CY, px_r, CY)])
	if stem == "PATH_CCW_N_TO_W" or stem == "PATH_CCW_W_TO_S" or stem == "PATH_CCW_S_TO_E" or stem == "PATH_CCW_E_TO_N":
		var ccw_m: int = 0
		if stem.find("N_TO_W") >= 0:
			ccw_m = 0
		elif stem.find("W_TO_S") >= 0:
			ccw_m = 1
		elif stem.find("S_TO_E") >= 0:
			ccw_m = 2
		else:
			ccw_m = 3
		if ccw_m == 0:
			return _build_with_segments(stem, ccw_m, [_seg(CX, py_t, CX, CY - 1.0 + float(ccw_m) * 0.3), _seg(CX, CY - 1.0, px_l, CY)])
		if ccw_m == 1:
			return _build_with_segments(stem, ccw_m, [_seg(px_l, CY, CX - 0.3, CY), _seg(CX, CY, CX, py_b)])
		if ccw_m == 2:
			return _build_with_segments(stem, ccw_m, [_seg(CX, py_b, CX, CY + 0.2), _seg(CX, CY, px_r, CY)])
		return _build_with_segments(stem, ccw_m, [_seg(px_r, CY, CX, CY - 0.1), _seg(CX, CY, CX, py_t)])
	if stem == "PATH_CW_N_TO_E" or stem == "PATH_CW_E_TO_S" or stem == "PATH_CW_S_TO_W" or stem == "PATH_CW_W_TO_N":
		var cw_m: int = 0
		if stem.find("N_TO_E") >= 0:
			cw_m = 0
		elif stem.find("E_TO_S") >= 0:
			cw_m = 1
		elif stem.find("S_TO_W") >= 0:
			cw_m = 2
		else:
			cw_m = 3
		if cw_m == 0:
			return _build_with_segments(stem, cw_m, [_seg(CX, py_t, CX, CY - 0.2), _seg(CX, CY, px_r, CY)])
		if cw_m == 1:
			return _build_with_segments(stem, cw_m, [_seg(px_r, CY, CX + 0.1, CY), _seg(CX, CY, CX, py_b)])
		if cw_m == 2:
			return _build_with_segments(stem, cw_m, [_seg(CX, py_b, CX, CY + 0.2), _seg(CX, CY, px_l, CY)])
		return _build_with_segments(stem, cw_m, [_seg(px_l, CY, CX, CY + 0.0), _seg(CX, CY, CX, py_t)])
	if stem == "PATH_CROSS":
		return _build_with_segments("PATH_CROSS", 0, [
			_seg(CX, py_t, CX, py_b),
			_seg(px_l, CY, px_r, CY)
		])
	return null
