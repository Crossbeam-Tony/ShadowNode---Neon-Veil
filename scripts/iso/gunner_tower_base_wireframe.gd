extends Node2D
## Static pedestal: pad matches the isometric cell diamond ([method IsoTilesetBuilder.cell_diamond_vertices_centered]);
## upper deck / legs use the same shape, scaled and [param HEIGHT_MUL]-compressed for height.

const CY := Color(0.22, 1.0, 1.0, 1.0)
const MG := Color(1.0, 0.18, 0.95, 1.0)
const PURP := Color(0.55, 0.3, 1.0, 0.85)
const DIM_CY := Color(0.12, 0.45, 0.55, 0.45)
const DIM_MG := Color(0.45, 0.12, 0.42, 0.4)
const ORAIL := Color(1.0, 0.42, 0.12, 0.95)

@export var use_custom_palette: bool = false
@export var pal_primary: Color = CY
@export var pal_accent: Color = MG
@export var pal_spine: Color = PURP
@export var pal_dim_a: Color = DIM_CY
@export var pal_dim_b: Color = DIM_MG
@export var pal_hot: Color = ORAIL

const HEIGHT_MUL := 0.6
const Y_ANCHOR := 5.0

@export var idle_flicker: float = 0.04
## Extra geometry on the pad / deck (tower preset sets this at runtime).
## 0 default, 1 relay lattice, 2 coil struts, 3 cryo fins, 4 flak outriggers.
@export_range(0, 4, 1) var deck_silhouette: int = 0


func _sq(v: Vector2) -> Vector2:
	return Vector2(v.x, Y_ANCHOR + (v.y - Y_ANCHOR) * HEIGHT_MUL)


## Vertical-only squash to match turret wireframe isometric Y handling.
func _sy(y: float) -> float:
	return y * HEIGHT_MUL


func _ready() -> void:
	## [Tower] root is scaled down for gameplay; counter-scale so the pad matches [IsoTilesetBuilder] cell
	## diamonds in world space (same as scrap props on the [TileMapLayer]).
	var p: Node = get_parent()
	if p is Node2D:
		var ps: Vector2 = (p as Node2D).scale
		if absf(ps.x) > 0.0001 and absf(ps.y) > 0.0001:
			scale = Vector2(1.0 / ps.x, 1.0 / ps.y)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = mat
	set_process(idle_flicker > 0.0001)
	queue_redraw()


func _process(_delta: float) -> void:
	if idle_flicker > 0.0001:
		queue_redraw()
	else:
		set_process(false)


func _draw() -> void:
	var flick: float = 1.0 + sin(Time.get_ticks_msec() * 0.006) * idle_flicker
	var c0: Color = pal_primary if use_custom_palette else CY
	var c1: Color = pal_accent if use_custom_palette else MG
	var c2: Color = pal_spine if use_custom_palette else PURP
	var d0: Color = pal_dim_a if use_custom_palette else DIM_CY
	var d1: Color = pal_dim_b if use_custom_palette else DIM_MG
	var h0: Color = pal_hot if use_custom_palette else ORAIL

	var dia: PackedVector2Array = IsoTilesetBuilder.cell_diamond_vertices_centered()
	var b: Array[Vector2] = [_v2(dia, 0), _v2(dia, 1), _v2(dia, 2), _v2(dia, 3)]
	_seg_poly([b[0], b[1], b[2], b[3], b[0]], c0 * flick, 2.2)
	_draw_line_custom(b[3], b[0], c1 * flick, 2.0)
	_draw_line_custom(b[0], b[1], c0 * flick, 2.0)

	var inset: float = 0.62
	var ib: Array[Vector2] = []
	for p: Vector2 in b:
		ib.append(p * inset)
	_seg_poly([ib[0], ib[1], ib[2], ib[3], ib[0]], d0, 1.0)
	_draw_line_custom(ib[0], ib[2], d1, 0.9)
	_draw_line_custom(ib[1], ib[3], d1, 0.9)
	## Inner facet ring — stays inside pad diamond (grid footprint unchanged).
	var ifac: float = 0.78
	for i in range(4):
		var p0: Vector2 = b[i] * ifac
		var p1: Vector2 = b[(i + 1) % 4] * ifac
		_draw_line_custom(p0, p1, c0.lerp(d0, 0.55) * flick, 0.75)

	var up_scale: float = 0.36
	var up_lift := Vector2(0.0, -25.0)
	var u: Array[Vector2] = []
	for p: Vector2 in b:
		u.append(_sq(p * up_scale + up_lift))
	_seg_poly([u[0], u[1], u[2], u[3], u[0]], c1 * flick, 1.85)
	_draw_line_custom(u[0], u[2], d0, 1.0)
	## Upper deck cross-brace (diamond stays the footprint).
	var uc: Vector2 = (u[0] + u[1] + u[2] + u[3]) * 0.25
	_draw_line_custom(u[0].lerp(u[2], 0.5), u[1].lerp(u[3], 0.5), c0.lerp(c2, 0.4) * flick, 1.05)

	for i in range(4):
		var a: Vector2 = b[i]
		var br: Vector2 = u[i]
		_draw_line_custom(a, br, c2.lerp(c1, 0.35), 1.55)
		var j: int = (i + 1) % 4
		_draw_line_custom(a, u[j], d0, 0.85)
		_draw_line_custom(b[j], br, d1, 0.85)

	var foot: Vector2 = Vector2.ZERO
	var neck: Vector2 = _sq(Vector2(0, -32))
	_draw_line_custom(foot, neck, c0.lerp(c1, 0.5) * flick, 2.2)
	_draw_line_custom(foot + Vector2(4, 0), neck + Vector2(3, _sy(1.5)), d0, 0.95)
	_draw_line_custom(foot + Vector2(-4, 0), neck + Vector2(-3, _sy(1.5)), d1, 0.95)
	_draw_line_custom(ib[0].lerp(ib[2], 0.5), neck.lerp(uc, 0.62), d0, 0.88)
	_draw_line_custom(ib[1].lerp(ib[3], 0.5), neck.lerp(uc, 0.62), d1, 0.88)

	_draw_line_custom(uc + Vector2(-5, _sy(-2)), uc + Vector2(5, _sy(-2)), h0, 1.15)
	_draw_line_custom(uc + Vector2(-3, _sy(3)), uc + Vector2(3, _sy(4)), h0, 1.05)

	_draw_deck_silhouette_extras(b, u, neck, c0, c1, d0, d1, h0, flick)


func _draw_deck_silhouette_extras(
	b: Array[Vector2], u: Array[Vector2], neck: Vector2,
	c0: Color, c1: Color, d0: Color, d1: Color, h0: Color, flick: float
) -> void:
	match deck_silhouette:
		1:
			var uc: Vector2 = (u[0] + u[1] + u[2] + u[3]) * 0.25
			for ri in range(3):
				var rad: float = 7.0 + float(ri) * 5.5
				var arc_n: int = 10
				for i in range(arc_n):
					var t0: float = -PI * 0.35 + float(i) / float(arc_n - 1) * PI * 0.7
					var t1: float = -PI * 0.35 + float(i + 1) / float(arc_n - 1) * PI * 0.7
					var p0: Vector2 = uc + Vector2(cos(t0), sin(t0) * 0.38 * HEIGHT_MUL) * rad
					var p1: Vector2 = uc + Vector2(cos(t1), sin(t1) * 0.38 * HEIGHT_MUL) * rad
					_draw_line_custom(p0, p1, c0.lerp(c1, float(ri) / 3.0) * flick, 1.05)
			var tip_a: Vector2 = uc + Vector2(0, _sy(-26))
			_draw_line_custom(uc, tip_a, h0 * flick, 1.25)
			_draw_line_custom(tip_a + Vector2(-4, _sy(2)), tip_a + Vector2(4, _sy(2)), d0, 0.9)
		2:
			var z0: Vector2 = Vector2.ZERO
			var z1: Vector2 = neck
			var segs: int = 7
			var perp: Vector2 = Vector2(-(z1 - z0).y, (z1 - z0).x).normalized() * 5.5
			for i in range(segs):
				var t0: float = float(i) / float(segs)
				var t1: float = float(i + 1) / float(segs)
				var a: Vector2 = z0.lerp(z1, t0) + perp * (0.35 if (i % 2) == 0 else -0.35)
				var b2: Vector2 = z0.lerp(z1, t1) + perp * (0.35 if ((i + 1) % 2) == 0 else -0.35)
				_draw_line_custom(a, b2, c1.lerp(h0, t0) * flick, 1.15)
		3:
			var uc3: Vector2 = (u[0] + u[1] + u[2] + u[3]) * 0.25
			for i in range(4):
				var outward: Vector2 = (u[i] - uc3).normalized()
				var tip: Vector2 = u[i] + outward * 11.0
				var wing: Vector2 = u[i] + outward * 4.5 + Vector2(-outward.y, outward.x).normalized() * 5.0 * HEIGHT_MUL
				_seg_poly([u[i], tip, wing, u[i]], c0.lerp(c1, float(i) / 4.0) * flick, 1.05)
		4:
			for i in range(4):
				var leg: Vector2 = b[i] * 1.04
				var brace: Vector2 = leg + Vector2(0, 14.0 * HEIGHT_MUL)
				_draw_line_custom(leg, brace, d0, 1.1)
				_draw_line_custom(u[i], leg.lerp(u[i], 0.55), c1 * flick, 1.2)
		_:
			pass


func _v2(a: PackedVector2Array, i: int) -> Vector2:
	return a[i]


func _seg_poly(pts: Array, col: Color, w: float) -> void:
	for i in range(pts.size() - 1):
		_draw_line_custom(pts[i], pts[i + 1], col, w)


func _draw_line_custom(a: Vector2, b: Vector2, col: Color, w: float) -> void:
	draw_line(a, b, col, w, true)
