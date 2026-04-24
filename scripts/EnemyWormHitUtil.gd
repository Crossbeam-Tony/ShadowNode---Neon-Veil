extends RefCounted
class_name EnemyWormHitUtil
## Polyline hit zones (head / body / tail) + silhouette helpers for [IsoEnemy].

const ZONE_HEAD := "head"
const ZONE_BODY := "body"
const ZONE_TAIL := "tail"


static func zone_name_from_arc_fraction(t: float) -> String:
	if t < 1.0 / 3.0:
		return ZONE_HEAD
	if t < 2.0 / 3.0:
		return ZONE_BODY
	return ZONE_TAIL


static func arc_fraction_closest_to_polyline(hit_local: Vector2, pts: PackedVector2Array) -> float:
	if pts.size() < 2:
		return 0.5
	var total_len: float = 0.0
	for i in range(pts.size() - 1):
		total_len += pts[i].distance_to(pts[i + 1])
	if total_len < 0.001:
		return 0.5
	var best_d2: float = INF
	var best_arc: float = 0.0
	var arc_base: float = 0.0
	for i in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var ab: Vector2 = b - a
		var seg_len: float = ab.length()
		var ap: Vector2 = hit_local - a
		var ab2: float = ab.length_squared()
		var t: float = clampf(ap.dot(ab) / maxf(ab2, 0.000001), 0.0, 1.0)
		var proj: Vector2 = a + ab * t
		var d2: float = hit_local.distance_squared_to(proj)
		if d2 < best_d2:
			best_d2 = d2
			best_arc = arc_base + seg_len * t
		arc_base += seg_len
	return clampf(best_arc / total_len, 0.0, 1.0)


static func zone_for_hit(hit_global: Vector2, worm: Node2D, pts_local: PackedVector2Array) -> String:
	if worm == null or pts_local.size() < 2:
		return ZONE_BODY
	var hit_local: Vector2 = worm.to_local(hit_global)
	var frac: float = arc_fraction_closest_to_polyline(hit_local, pts_local)
	return zone_name_from_arc_fraction(frac)


## Perpendicular ripple along the tube — intended only while [param strength] decays after damage.
static func apply_perpendicular_damage_ripple(pts: PackedVector2Array, strength: float, phase: float) -> void:
	if strength < 0.0001 or pts.size() < 2:
		return
	var n: int = pts.size()
	for i in range(n):
		var prev: Vector2 = pts[maxi(i - 1, 0)]
		var nxt: Vector2 = pts[mini(i + 1, n - 1)]
		var tangent: Vector2 = nxt - prev
		if tangent.length_squared() < 1e-8:
			continue
		tangent = tangent.normalized()
		var normal: Vector2 = Vector2(-tangent.y, tangent.x)
		var envelope: float = sin(phase * 14.0 + float(i) * 0.71)
		var along: float = float(i) / maxf(1.0, float(n - 1))
		var amp: float = strength * envelope * (0.2 + 0.8 * along)
		pts.set(i, pts[i] + normal * amp * 0.14)


static func make_width_curve_for_archetype(arch: String) -> Curve:
	var c := Curve.new()
	## Godot 4.6+ Curve.add_point(position: Vector2): x = offset along line (0–1), y = width scale.
	match arch:
		"thin_fast":
			c.add_point(Vector2(0.0, 0.58))
			c.add_point(Vector2(1.0, 1.08))
		"dense_armor":
			c.add_point(Vector2(0.0, 1.12))
			c.add_point(Vector2(1.0, 0.88))
		"shielded":
			c.add_point(Vector2(0.0, 1.06))
			c.add_point(Vector2(0.38, 0.93))
			c.add_point(Vector2(1.0, 1.02))
		"glitch_echo":
			c.add_point(Vector2(0.0, 0.9))
			c.add_point(Vector2(0.5, 1.14))
			c.add_point(Vector2(1.0, 0.86))
		"volatile_bomb":
			c.add_point(Vector2(0.0, 1.18))
			c.add_point(Vector2(0.55, 0.82))
			c.add_point(Vector2(1.0, 1.05))
		"corrosive_trail":
			c.add_point(Vector2(0.0, 1.04))
			c.add_point(Vector2(1.0, 0.78))
		"overcharge_splitter":
			c.add_point(Vector2(0.0, 1.1))
			c.add_point(Vector2(0.45, 0.88))
			c.add_point(Vector2(1.0, 1.02))
		_:
			c.add_point(Vector2(0.0, 1.0))
			c.add_point(Vector2(1.0, 0.94))
	return c


static func apply_line_tube_style(line: Line2D, arch: String) -> void:
	if line == null:
		return
	var sharp: bool = arch == "dense_armor" or arch == "volatile_bomb"
	if sharp:
		line.joint_mode = Line2D.LINE_JOINT_SHARP
		line.begin_cap_mode = Line2D.LINE_CAP_BOX
		line.end_cap_mode = Line2D.LINE_CAP_BOX
	else:
		line.joint_mode = Line2D.LINE_JOINT_ROUND
		line.begin_cap_mode = Line2D.LINE_CAP_ROUND
		line.end_cap_mode = Line2D.LINE_CAP_ROUND


static func duplicate_width_curve(curve: Curve) -> Curve:
	if curve == null:
		return null
	return curve.duplicate() as Curve


static func offset_polyline_perpendicular(pts: PackedVector2Array, dist: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	if pts.size() < 2:
		return pts.duplicate()
	var n: int = pts.size()
	for i in range(n):
		var prev: Vector2 = pts[maxi(i - 1, 0)]
		var nxt: Vector2 = pts[mini(i + 1, n - 1)]
		var tangent: Vector2 = nxt - prev
		if tangent.length_squared() < 1e-8:
			out.append(pts[i])
			continue
		tangent = tangent.normalized()
		var normal: Vector2 = Vector2(-tangent.y, tangent.x)
		out.append(pts[i] + normal * dist)
	return out
