extends Node2D
class_name IsoWireframeStructure
## Procedural scrap: wireframe solids with screen-space refraction fills (shifted backbuffer) under the edges.

const CY := Color(0.22, 1.0, 1.0, 1.0)
const MG := Color(1.0, 0.22, 0.82, 1.0)
const PURP := Color(0.55, 0.35, 1.0, 0.9)
const DIM := Color(0.14, 0.42, 0.52, 0.55)
const SCRAP_BRIGHTNESS := 0.62

const _REFRACTION_SHADER := preload("res://shaders/scrap_refraction.gdshader")

@export var scrap_seed: int = 1

var _pulse: float = 0.0
var _refraction_root: Node2D
var _refraction_mat: ShaderMaterial


func _ready() -> void:
	_ensure_refraction_layer()
	_rebuild_refraction_fills()
	queue_redraw()


func pulse_hit() -> void:
	_pulse = 1.0
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	_pulse = maxf(0.0, _pulse - delta * 3.4)
	if _refraction_mat != null:
		_refraction_mat.set_shader_parameter("pulse_boost", _pulse * 0.028)
	queue_redraw()
	if _pulse <= 0.0:
		set_process(false)


func _edge_boost() -> float:
	return 1.0 + _pulse * 1.45


func _ensure_refraction_layer() -> void:
	if _refraction_root != null:
		return
	_refraction_root = Node2D.new()
	_refraction_root.name = "RefractionFill"
	_refraction_root.z_index = -2
	add_child(_refraction_root)
	move_child(_refraction_root, 0)
	_refraction_mat = ShaderMaterial.new()
	_refraction_mat.shader = _REFRACTION_SHADER


func _rebuild_refraction_fills() -> void:
	if _refraction_root == null:
		return
	for c: Node in _refraction_root.get_children():
		c.free()
	var p: Dictionary = _scrap_params()
	var sc: float = p["foot_scale"]
	var e: Vector2 = p["e"]
	match int(p["kind"]):
		0:
			_add_box_refraction(sc, e)
		1:
			_add_pyramid_refraction(sc, e, p["apex_mul"])
		_:
			_add_frustum_refraction(sc, e, p["top_s"])


func _add_poly(pts: PackedVector2Array) -> void:
	var poly := Polygon2D.new()
	poly.polygon = pts
	poly.material = _refraction_mat
	poly.z_index = -1
	_refraction_root.add_child(poly)


func _quad_poly(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> void:
	_add_poly(PackedVector2Array([a, b, c, d]))


func _tri_poly(a: Vector2, b: Vector2, c: Vector2) -> void:
	_add_poly(PackedVector2Array([a, b, c]))


func _add_box_refraction(sc: float, e: Vector2) -> void:
	var bot: Array[Vector2] = _dia(sc)
	var top: Array[Vector2] = _lift(bot, e)
	_quad_poly(bot[0], bot[1], bot[2], bot[3])
	_quad_poly(top[0], top[1], top[2], top[3])
	for i in range(4):
		_quad_poly(bot[i], bot[(i + 1) % 4], top[(i + 1) % 4], top[i])


func _add_pyramid_refraction(sc: float, e: Vector2, apex_mul: float) -> void:
	var bot: Array[Vector2] = _dia(sc)
	var apex: Vector2 = e * apex_mul
	_quad_poly(bot[0], bot[1], bot[2], bot[3])
	for i in range(4):
		_tri_poly(bot[i], bot[(i + 1) % 4], apex)


func _add_frustum_refraction(sc: float, e: Vector2, top_s: float) -> void:
	var bot: Array[Vector2] = _dia(sc)
	var top: Array[Vector2] = []
	for pt: Vector2 in bot:
		top.append(pt * top_s + e)
	_quad_poly(bot[0], bot[1], bot[2], bot[3])
	_quad_poly(top[0], top[1], top[2], top[3])
	for i in range(4):
		_quad_poly(bot[i], bot[(i + 1) % 4], top[(i + 1) % 4], top[i])


func _scrap_params(s: int = scrap_seed) -> Dictionary:
	var foot_scale: float = lerpf(0.44, 1.0, _u(s, 101))
	var height_px: float = lerpf(8.0, 132.0, _u(s, 307))
	var e: Vector2 = _iso_up(height_px)
	var kind: int = (absi(s) + absi(s >> 5) + absi(s * 2654435761)) % 3
	var apex_mul: float = lerpf(1.02, 1.34, _u(s, 409))
	var top_s: float = lerpf(0.26, 0.68, _u(s, 503))
	return {
		"foot_scale": foot_scale,
		"e": e,
		"kind": kind,
		"apex_mul": apex_mul,
		"top_s": top_s,
	}


func _draw() -> void:
	var p: Dictionary = _scrap_params()
	match int(p["kind"]):
		0:
			_draw_box(p["foot_scale"], p["e"])
		1:
			_draw_pyramid(p["foot_scale"], p["e"], p["apex_mul"])
		_:
			_draw_frustum(p["foot_scale"], p["e"], p["top_s"])


func _u(seed: int, salt: int) -> float:
	var hx: int = int(abs(int(hash(Vector2i(seed, salt)))))
	return float(hx % 100_000) / 99_999.0


func _iso_up(pixels: float) -> Vector2:
	return Vector2(0.0, -pixels)


func _dia(scale: float) -> Array[Vector2]:
	var p: PackedVector2Array = IsoTilesetBuilder.cell_diamond_vertices_scaled(scale)
	return [p[0], p[1], p[2], p[3]]


func _ln(a: Vector2, b: Vector2, col: Color, w: float) -> void:
	var bst: float = _edge_boost()
	draw_line(a, b, col * SCRAP_BRIGHTNESS * bst, w * lerpf(1.0, 1.25, _pulse), true)


func _ring(pts: Array[Vector2], col: Color, w: float) -> void:
	for i in range(4):
		_ln(pts[i], pts[(i + 1) % 4], col, w)


func _lift(pts: Array[Vector2], delta: Vector2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for pt: Vector2 in pts:
		out.append(pt + delta)
	return out


func _draw_box(sc: float, e: Vector2) -> void:
	var bot: Array[Vector2] = _dia(sc)
	var top: Array[Vector2] = _lift(bot, e)
	_ring(bot, CY * sc, 1.65)
	_ring(top, MG.lerp(CY, 0.35) * sc, 1.45)
	for i in range(4):
		var wv: float = 1.35 if i % 2 == 0 else 1.15
		_ln(bot[i], top[i], PURP.lerp(MG, 0.4) * sc, wv)
	var mid_e: Vector2 = e * 0.52
	var mid: Array[Vector2] = _lift(bot, mid_e)
	_ring(mid, DIM * sc, 0.75)


func _draw_pyramid(sc: float, e: Vector2, apex_mul: float) -> void:
	var bot: Array[Vector2] = _dia(sc)
	var apex: Vector2 = e * apex_mul
	_ring(bot, CY * sc, 1.7)
	for i in range(4):
		_ln(bot[i], apex, MG.lerp(PURP, float(i) / 6.0) * sc, 1.4)
	_ln(bot[0], bot[2], DIM * sc, 0.65)
	_ln(bot[1], bot[3], DIM * sc, 0.65)


func _draw_frustum(sc: float, e: Vector2, top_s: float) -> void:
	var bot: Array[Vector2] = _dia(sc)
	var top: Array[Vector2] = []
	for pt: Vector2 in bot:
		top.append(pt * top_s + e)
	_ring(bot, CY * sc, 1.6)
	_ring(top, MG * sc, 1.35)
	for i in range(4):
		_ln(bot[i], top[i], PURP.lerp(CY, 0.45) * sc, 1.25)
	var sill_s: float = lerpf(1.0, top_s, 0.55)
	var sill: Array[Vector2] = []
	for pt: Vector2 in bot:
		sill.append(pt * sill_s + e * 0.38)
	_ring(sill, DIM * sc, 0.8)
