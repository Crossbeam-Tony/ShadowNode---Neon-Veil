extends Node2D
## Rotating gun assembly only; local origin = hub. [method pulse_muzzle] on fire.
## Vertical scale ×0.6 to match shortened pedestal.

const CY := Color(0.22, 1.0, 1.0, 1.0)
const MG := Color(1.0, 0.18, 0.95, 1.0)
const PURP := Color(0.55, 0.3, 1.0, 0.85)
const DIM_CY := Color(0.12, 0.45, 0.55, 0.45)
const DIM_MG := Color(0.45, 0.12, 0.42, 0.4)
const ORAIL := Color(1.0, 0.42, 0.12, 0.95)
const HOT := Color(1.35, 1.05, 0.75, 1.0)

@export var use_custom_palette: bool = false
@export var pal_primary: Color = CY
@export var pal_accent: Color = MG
@export var pal_spine: Color = PURP
@export var pal_dim_a: Color = DIM_CY
@export var pal_dim_b: Color = DIM_MG
@export var pal_hot: Color = HOT
@export var pal_orange: Color = ORAIL
## 0 gun, 1 dual stub, 2 ring emitter (tesla / laser / relay — no barrel), 3 mortar, 4 rail needle,
## 5 cryo field lens (no barrel), 6 flak quad, 7 pierce twin
@export_range(0, 7, 1) var barrel_profile: int = 0

const HEIGHT_MUL := 0.6

@export var idle_flicker: float = 0.04
## Barrel tip in this node’s local space (matches draw geometry).
const MUZZLE_LOCAL := Vector2(33, -0.35)

var _muzzle_boost: float = 0.0


func get_muzzle_global_position() -> Vector2:
	match barrel_profile:
		2:
			return to_global(Vector2(0, _sy(-14)))
		3:
			return to_global(Vector2(0, _sy(-28)))
		4:
			return to_global(Vector2(52, _sy(-0.8)))
		5:
			return to_global(Vector2(0, _sy(-14)))
		6:
			return to_global(Vector2(0, _sy(-22)))
		7:
			return to_global(Vector2(46, _sy(-0.35)))
		_:
			return to_global(MUZZLE_LOCAL)


func _sy(y: float) -> float:
	return y * HEIGHT_MUL


func get_debug_muzzle_boost() -> float:
	return _muzzle_boost


func _ready() -> void:
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = mat
	_refresh_process_for_profile()
	queue_redraw()


func _refresh_process_for_profile() -> void:
	set_process(idle_flicker > 0.0001 or barrel_profile == 6 or _muzzle_boost > 0.001)


func _process(delta: float) -> void:
	if _muzzle_boost > 0.001:
		_muzzle_boost = move_toward(_muzzle_boost, 0.0, delta * 7.0)
	var need_redraw: bool = idle_flicker > 0.0001 or _muzzle_boost > 0.001 or barrel_profile == 6
	if need_redraw:
		queue_redraw()
	else:
		set_process(false)


func pulse_muzzle() -> void:
	_muzzle_boost = 0.42
	_refresh_process_for_profile()
	queue_redraw()


func _draw() -> void:
	var flick: float = 1.0 + sin(Time.get_ticks_msec() * 0.006) * idle_flicker
	var mb: float = 1.0 + _muzzle_boost * 0.55
	var c0: Color = pal_primary if use_custom_palette else CY
	var c1: Color = pal_accent if use_custom_palette else MG
	var c2: Color = pal_spine if use_custom_palette else PURP
	var d0: Color = pal_dim_a if use_custom_palette else DIM_CY
	var d1: Color = pal_dim_b if use_custom_palette else DIM_MG
	var h0: Color = pal_hot if use_custom_palette else HOT
	var o0: Color = pal_orange if use_custom_palette else ORAIL

	var c := Vector2.ZERO
	var rr := 8.25
	for k in range(6):
		var t0: float = float(k) * TAU / 6.0
		var t1: float = float(k + 1) * TAU / 6.0
		var p0: Vector2 = c + Vector2(cos(t0), sin(t0) * 0.42 * HEIGHT_MUL) * rr
		var p1: Vector2 = c + Vector2(cos(t1), sin(t1) * 0.42 * HEIGHT_MUL) * rr
		_draw_line_custom(p0, p1, c0.lerp(c1, float(k) / 6.0) * flick, 1.35)
	for k in range(3):
		var ta: float = float(k) * TAU / 3.0 + PI * 0.17
		var tb: float = ta + PI * 0.31
		var qa: Vector2 = c + Vector2(cos(ta), sin(ta) * 0.42 * HEIGHT_MUL) * (rr * 0.55)
		var qb: Vector2 = c + Vector2(cos(tb), sin(tb) * 0.42 * HEIGHT_MUL) * (rr * 0.55)
		_draw_line_custom(qa, qb, d0, 0.82)

	if barrel_profile == 2:
		_draw_ring_emitter(c0, c1, d0, h0, flick, mb)
		return
	if barrel_profile == 3:
		_draw_mortar_stub(c0, c1, d0, o0, flick, mb)
		return
	if barrel_profile == 4:
		_draw_rail_needle(c0, c1, d0, o0, h0, flick, mb)
		return
	if barrel_profile == 5:
		_draw_cryo_prism(c0, c1, d0, o0, h0, flick, mb)
		return
	if barrel_profile == 6:
		_draw_flak_quad(c0, c1, d0, o0, flick, mb)
		return
	if barrel_profile == 7:
		_draw_pierce_twin(c0, c1, d0, o0, h0, flick, mb)
		return

	var fa := Vector2(5, _sy(-2))
	var fb := Vector2(20, _sy(-5))
	var fch := Vector2(24, _sy(0.5))
	var fd := Vector2(19, _sy(5))
	var fe := Vector2(5, _sy(3))
	_seg_poly([fa, fb, fch, fd, fe, fa], d0, 1.05)
	_draw_line_custom(fa, fb, c1 * flick, 1.45)
	_draw_line_custom(fb, fch, c0 * flick, 1.38)
	_draw_line_custom(fch, fd, c1 * flick, 1.28)
	_draw_line_custom(fe, fa, d1, 0.9)
	_draw_line_custom(c, fe.lerp(fb, 0.5), c2, 1.05)

	var mzl := h0 * mb
	var br0b := Vector2(33 if barrel_profile != 1 else 29, _sy(-3.2))
	var br1b := Vector2(30 if barrel_profile != 1 else 26, _sy(2.8))
	var br0a := Vector2(20, _sy(-3.0))
	var br1a := Vector2(20, _sy(2.8))
	_draw_line_custom(br0a, br0b, c0 * flick, 1.42)
	_draw_line_custom(br1a, br1b, c1 * flick, 1.42)
	_draw_line_custom(br0b, br1b, d0, 1.02)
	var tip := Vector2(br0b.x, _sy(-0.35))
	var pulse_w: float = 1.65 + _muzzle_boost * 0.55
	_draw_line_custom(br0b, tip, mzl, pulse_w)
	_draw_line_custom(br1b, tip, o0.lerp(h0, 0.5) * mb, 1.32 + _muzzle_boost * 0.35)
	if barrel_profile == 1:
		var tip2: Vector2 = tip + Vector2(0, _sy(5.2))
		_draw_line_custom(Vector2(25, _sy(-2.2)), tip2, c0 * flick, 1.12)
		_draw_line_custom(Vector2(27, _sy(1.0)), tip2, c1 * flick, 1.02)
		_draw_line_custom(Vector2(22, _sy(-4)), Vector2(18, _sy(-7)), d0, 0.88)
	if _muzzle_boost > 0.02:
		var flare: float = 3.2 * _muzzle_boost
		_draw_line_custom(tip, tip + Vector2(flare, _sy(-flare * 0.32)), h0, 1.35 * mb)
		_draw_line_custom(tip, tip + Vector2(flare * 0.82, _sy(flare * 0.18)), o0, 1.15 * mb)


func _draw_ring_emitter(c0: Color, c1: Color, d0: Color, h0: Color, flick: float, mb: float) -> void:
	var r: float = 13.0
	for i in range(18):
		var t: float = float(i) / 18.0 * TAU
		var p: Vector2 = Vector2(cos(t), sin(t) * 0.38 * HEIGHT_MUL) * r
		_draw_line_custom(Vector2.ZERO, p, c0.lerp(c1, float(i) / 18.0) * flick, 1.02)
	var r2: float = 8.5
	for i in range(9):
		var t: float = float(i) / 9.0 * TAU + 0.11
		var t2: float = float(i + 1) / 9.0 * TAU + 0.11
		var p0: Vector2 = Vector2(cos(t), sin(t) * 0.38 * HEIGHT_MUL) * r2
		var p1: Vector2 = Vector2(cos(t2), sin(t2) * 0.38 * HEIGHT_MUL) * r2
		_draw_line_custom(p0, p1, d0.lerp(c0, float(i) / 9.0), 0.88)
	var inner: float = 6.0
	for i in range(8):
		var t: float = float(i) / 8.0 * TAU
		var p: Vector2 = Vector2(cos(t), sin(t) * 0.38 * HEIGHT_MUL) * inner
		_draw_line_custom(p, p + Vector2(cos(t), sin(t) * 0.38 * HEIGHT_MUL) * 4.5, d0, 0.82)
	if _muzzle_boost > 0.02:
		var pulse: float = 4.0 + _muzzle_boost * 6.0
		for j in range(6):
			var t2: float = float(j) / 6.0 * TAU
			var dir: Vector2 = Vector2(cos(t2), sin(t2) * 0.38 * HEIGHT_MUL)
			_draw_line_custom(dir * 10.0, dir * (10.0 + pulse), c1.lerp(h0, 0.35) * mb, 1.05)


func _draw_rail_needle(c0: Color, c1: Color, d0: Color, o0: Color, h0: Color, flick: float, mb: float) -> void:
	var rr: float = 5.8
	for k in range(6):
		var t0: float = float(k) * TAU / 6.0
		var t1: float = float(k + 1) * TAU / 6.0
		var p0: Vector2 = Vector2(cos(t0), sin(t0) * 0.42 * HEIGHT_MUL) * rr
		var p1: Vector2 = Vector2(cos(t1), sin(t1) * 0.42 * HEIGHT_MUL) * rr
		_draw_line_custom(p0, p1, c0.lerp(c1, float(k) / 6.0) * flick, 1.12)
	var gan_l: Vector2 = Vector2(-5, _sy(4))
	var gan_r: Vector2 = Vector2(8, _sy(-18))
	_draw_line_custom(gan_l, gan_r, d0, 1.0)
	_draw_line_custom(gan_l + Vector2(10, _sy(-2)), gan_r + Vector2(4, _sy(3)), d0, 0.88)
	var tip: Vector2 = Vector2(52, _sy(-0.8))
	_draw_line_custom(Vector2(6, _sy(-1)), tip, c0.lerp(o0, 0.38) * flick, 2.0 * mb)
	_draw_line_custom(Vector2(0, _sy(2.5)), tip + Vector2(-2, _sy(2.2)), d0, 0.95)
	var brace: Vector2 = Vector2(8, _sy(-20))
	_draw_line_custom(Vector2(2, _sy(-1)), brace, c1 * flick, 1.1)
	_draw_line_custom(brace, brace + Vector2(7, _sy(2)), o0 * mb, 1.02)
	if _muzzle_boost > 0.02:
		_draw_line_custom(tip, tip + Vector2(15 * _muzzle_boost, _sy(-3.8 * _muzzle_boost)), h0, 1.45 * mb)


func _draw_cryo_prism(c0: Color, c1: Color, d0: Color, o0: Color, h0: Color, flick: float, mb: float) -> void:
	for k in range(8):
		var t0: float = float(k) * TAU / 8.0
		var t1: float = float(k + 1) * TAU / 8.0
		var p0: Vector2 = Vector2(cos(t0), sin(t0) * 0.4 * HEIGHT_MUL) * 6.5
		var p1: Vector2 = Vector2(cos(t1), sin(t1) * 0.4 * HEIGHT_MUL) * 6.5
		_draw_line_custom(p0, p1, c0.lerp(c1, float(k) / 8.0) * flick, 1.02)
	## Field projector: symmetric cold vents — no forward gun barrel.
	var apex: Vector2 = Vector2(0, _sy(-11))
	var lip_l: Vector2 = Vector2(-6, _sy(-6))
	var lip_r: Vector2 = Vector2(6, _sy(-6))
	_draw_line_custom(lip_l, apex, c0 * flick, 1.2)
	_draw_line_custom(lip_r, apex, c1 * flick, 1.2)
	_draw_line_custom(lip_l, lip_r, d0, 0.95)
	_draw_line_custom(Vector2(-5, _sy(-2)), Vector2(-9, _sy(-9)), o0 * 0.9, 0.9)
	_draw_line_custom(Vector2(5, _sy(-2)), Vector2(9, _sy(-9)), o0 * 0.9, 0.9)
	_draw_line_custom(Vector2(-6, _sy(5)), Vector2(-2, _sy(8)), o0 * 0.85, 0.95)
	_draw_line_custom(Vector2(-6, _sy(-5)), Vector2(-2, _sy(-8)), h0 * 0.75, 0.95)
	if _muzzle_boost > 0.02:
		for fi in range(5):
			var ft: float = float(fi) / 5.0 * TAU
			var fd: Vector2 = Vector2(cos(ft), sin(ft) * 0.42 * HEIGHT_MUL)
			_draw_line_custom(apex, apex + fd * (6.0 + 8.0 * _muzzle_boost), h0, 1.05 * mb)


func _draw_flak_quad(c0: Color, c1: Color, d0: Color, o0: Color, flick: float, mb: float) -> void:
	var hub_r: float = 5.0
	for k in range(4):
		var t0: float = float(k) * PI * 0.5 + PI * 0.25
		var t1: float = float(k + 1) * PI * 0.5 + PI * 0.25
		var p0: Vector2 = Vector2(cos(t0), sin(t0) * 0.42 * HEIGHT_MUL) * hub_r
		var p1: Vector2 = Vector2(cos(t1), sin(t1) * 0.42 * HEIGHT_MUL) * hub_r
		_draw_line_custom(p0, p1, c0.lerp(c1, float(k) / 4.0) * flick, 1.15)
	_draw_line_custom(Vector2(-hub_r, _sy(-1)), Vector2(hub_r, _sy(-1)), d0, 0.92)
	for i in range(4):
		var ang: float = float(i) * PI * 0.5 + Time.get_ticks_msec() * 0.0004
		var dir: Vector2 = Vector2(cos(ang), sin(ang) * 0.42 * HEIGHT_MUL)
		var root: Vector2 = dir * 6.5
		var muzzle: Vector2 = root + dir * 15.0
		_draw_line_custom(root, muzzle, c0.lerp(c1, float(i) / 4.0) * flick * mb, 1.28)
	_draw_line_custom(Vector2(0, _sy(-3)), Vector2(0, _sy(-11)), o0 * flick, 1.35)
	if _muzzle_boost > 0.02:
		for j in range(4):
			var a2: float = float(j) * PI * 0.5
			var d2: Vector2 = Vector2(cos(a2), sin(a2) * 0.42 * HEIGHT_MUL)
			_draw_line_custom(d2 * 20, d2 * (20 + 10 * _muzzle_boost), o0, 1.1 * mb)


func _draw_pierce_twin(c0: Color, c1: Color, d0: Color, o0: Color, h0: Color, flick: float, mb: float) -> void:
	var pa := Vector2(5, _sy(-5))
	var pb := Vector2(17, _sy(-6))
	var pc := Vector2(19, _sy(1))
	var pd := Vector2(17, _sy(5))
	var pe := Vector2(5, _sy(4))
	_seg_poly([pa, pb, pc, pd, pe, pa], d0, 1.0)
	var tip_u: Vector2 = Vector2(46, _sy(-4.5))
	var tip_l: Vector2 = Vector2(46, _sy(3.8))
	_draw_line_custom(Vector2(17, _sy(-3.8)), tip_u, c0 * flick, 1.5 * mb)
	_draw_line_custom(Vector2(17, _sy(2.8)), tip_l, c1 * flick, 1.5 * mb)
	_draw_line_custom(tip_u, tip_l, d0, 0.92)
	_draw_line_custom(Vector2(10, _sy(-13)), Vector2(20, _sy(-17)), o0 * 0.9, 1.02)
	if _muzzle_boost > 0.02:
		_draw_line_custom(tip_u.lerp(tip_l, 0.5), tip_u.lerp(tip_l, 0.5) + Vector2(14 * _muzzle_boost, _sy(-2)), h0, 1.35 * mb)


func _draw_mortar_stub(c0: Color, c1: Color, d0: Color, o0: Color, flick: float, mb: float) -> void:
	var base0 := Vector2(-11, _sy(4))
	var base1 := Vector2(11, _sy(4))
	var top := Vector2(0, _sy(-16))
	_seg_poly([base0, base1, top, base0], d0, 1.05)
	_draw_line_custom(base0, top, c0 * flick, 1.5)
	_draw_line_custom(base1, top, c1 * flick, 1.5)
	var shelf: Vector2 = Vector2(0, _sy(-8))
	_draw_line_custom(base0.lerp(base1, 0.2), shelf + Vector2(-6, _sy(0)), d0, 0.95)
	_draw_line_custom(base0.lerp(base1, 0.8), shelf + Vector2(6, _sy(0)), d0, 0.95)
	var tube0 := Vector2(-3.5, _sy(-15))
	var tube1 := Vector2(3.5, _sy(-15))
	var muzzle := Vector2(0, _sy(-28))
	_draw_line_custom(tube0, muzzle, o0 * mb, 1.75)
	_draw_line_custom(tube1, muzzle, c0 * flick, 1.48)
	if _muzzle_boost > 0.02:
		_draw_line_custom(muzzle, muzzle + Vector2(0, _sy(-7.5 * _muzzle_boost)), o0, 1.35)


func _seg_poly(pts: Array, col: Color, w: float) -> void:
	for i in range(pts.size() - 1):
		_draw_line_custom(pts[i], pts[i + 1], col, w)


func _draw_line_custom(a: Vector2, b: Vector2, col: Color, w: float) -> void:
	draw_line(a, b, col, w, true)
