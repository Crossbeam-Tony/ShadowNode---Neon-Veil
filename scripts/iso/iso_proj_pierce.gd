extends Area2D
## Dense kinetic lance: damages every worm intersecting the travel segment each tick.

const DESTRUCTIBLE_COLLISION_BIT: int = 16

var _dir: Vector2 = Vector2.RIGHT
var _speed: float = 1750.0
var _dmg: int = 10
var _struct: int = 14
var _spent: bool = false
var _falloff: float = 0.82
var _trail: Line2D
var _shear: Line2D
var _hit_once: Dictionary = {}


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2 | 16
	monitoring = false
	monitorable = false
	_trail = Line2D.new()
	_trail.width = 2.85
	_trail.default_color = Color(0.92, 0.42, 1.0, 0.78)
	_trail.antialiased = true
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_trail.material = mat
	add_child(_trail)
	_shear = Line2D.new()
	_shear.width = 1.25
	_shear.default_color = Color(0.55, 0.95, 1.0, 0.48)
	_shear.antialiased = true
	_shear.material = mat
	add_child(_shear)


func setup(direction: Vector2, damage: int, structure_dmg: int, speed: float = 1750.0) -> void:
	_dir = direction.normalized() if direction.length_squared() > 1e-8 else Vector2.RIGHT
	_dmg = maxi(1, damage)
	_struct = maxi(1, structure_dmg)
	_speed = speed
	rotation = _dir.angle()


func _physics_process(delta: float) -> void:
	if _spent:
		return
	var from: Vector2 = global_position
	var step: Vector2 = _dir * _speed * delta
	var to: Vector2 = from + step
	if _ray_struct(from, to):
		return
	_sweep_damage(from, to)
	global_position = to
	var tl0: Vector2 = to_local(from)
	var tl1: Vector2 = Vector2.ZERO
	_trail.clear_points()
	_trail.add_point(tl0)
	var seg: Vector2 = tl1 - tl0
	if seg.length_squared() > 4.0:
		var mid: Vector2 = (tl0 + tl1) * 0.5
		var perp: Vector2 = Vector2(-seg.y, seg.x).normalized() * 5.2 * sin(Time.get_ticks_msec() * 0.018)
		_trail.add_point(mid + perp)
	_trail.add_point(tl1)
	if _shear:
		var off: Vector2 = Vector2(0, -3.5)
		if seg.length_squared() > 1.0:
			off = Vector2(-seg.y, seg.x).normalized() * 4.2
		_shear.clear_points()
		_shear.add_point(tl0 - off * 0.35)
		_shear.add_point(tl1 - off * 0.35)
	if global_position.length() > 200000.0:
		_vanish()


func _sweep_damage(from: Vector2, to: Vector2) -> void:
	var mul: float = 1.0
	for n in get_tree().get_nodes_in_group("enemies"):
		var e: Node2D = n as Node2D
		if e == null or not is_instance_valid(e):
			continue
		var id: int = e.get_instance_id()
		if _hit_once.has(id):
			continue
		var p: Vector2 = e.global_position
		if _dist_point_segment_sq(p, from, to) < 18.0 * 18.0:
			_hit_once[id] = true
			var d: int = maxi(1, int(round(float(_dmg) * mul)))
			var pl: Variant = p
			if e.has_method("build_damage_hit_info"):
				pl = e.call("build_damage_hit_info", p)
			e.call("take_damage", d, pl)
			mul *= _falloff


func _dist_point_segment_sq(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var t: float = clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-8), 0.0, 1.0)
	var proj: Vector2 = a + ab * t
	return p.distance_squared_to(proj)


func _ray_struct(from: Vector2, to: Vector2) -> bool:
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var q: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(from, to)
	q.collision_mask = DESTRUCTIBLE_COLLISION_BIT
	q.collide_with_areas = false
	q.collide_with_bodies = true
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return false
	var col: Variant = hit.get("collider")
	var n: Node = col as Node
	while n != null:
		if n is IsoDestructibleScrap and n.has_method("take_damage"):
			n.call("take_damage", _struct, global_position)
			_vanish()
			return true
		n = n.get_parent()
	return false


func _vanish() -> void:
	if _spent:
		return
	_spent = true
	queue_free()
