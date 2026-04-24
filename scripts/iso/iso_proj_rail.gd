extends Area2D
## Hyper-velocity slug; first enemy along the flight path takes the hit.

const DESTRUCTIBLE_COLLISION_BIT: int = 16

var _dir: Vector2 = Vector2.RIGHT
var _speed: float = 2200.0
var _dmg: int = 24
var _struct: int = 18
var _spent: bool = false
var _trail: Line2D
var _core: Line2D
var _glow: Line2D


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2 | 16
	monitoring = true
	monitorable = false
	area_entered.connect(_on_area_entered)
	body_entered.connect(_on_body_entered)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_trail = Line2D.new()
	_trail.width = 4.2
	_trail.default_color = Color(0.42, 0.78, 1.0, 0.88)
	_trail.antialiased = true
	_trail.material = mat
	add_child(_trail)
	_glow = Line2D.new()
	_glow.width = 7.5
	_glow.default_color = Color(0.25, 0.55, 1.0, 0.22)
	_glow.antialiased = true
	_glow.material = mat
	add_child(_glow)
	_core = Line2D.new()
	_core.width = 1.45
	_core.default_color = Color(1.0, 0.98, 1.0, 0.78)
	_core.antialiased = true
	_core.material = mat
	add_child(_core)


func setup(direction: Vector2, damage: int, structure_dmg: int, speed: float = 2200.0) -> void:
	_dir = direction.normalized() if direction.length_squared() > 1e-8 else Vector2.RIGHT
	_dmg = maxi(1, damage)
	_struct = maxi(1, structure_dmg)
	_speed = speed
	rotation = _dir.angle()


func _physics_process(delta: float) -> void:
	if _spent:
		return
	var step: Vector2 = _dir * _speed * delta
	var from: Vector2 = global_position
	var to: Vector2 = from + step
	if _ray_hit_destructible(from, to):
		return
	if _point_hit_enemy(from, 14.0):
		return
	if _point_hit_enemy(to, 14.0):
		return
	global_position = to
	_trail.clear_points()
	_trail.add_point(to_local(from))
	_trail.add_point(Vector2.ZERO)
	if _core:
		_core.clear_points()
		_core.add_point(to_local(from))
		_core.add_point(Vector2.ZERO)
	if _glow:
		_glow.clear_points()
		_glow.add_point(to_local(from))
		_glow.add_point(Vector2.ZERO)
	if global_position.length() > 200000.0:
		_vanish()


func _point_hit_enemy(at: Vector2, r: float) -> bool:
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var pq := PhysicsPointQueryParameters2D.new()
	pq.position = at
	pq.collision_mask = 2
	pq.collide_with_areas = true
	pq.collide_with_bodies = false
	for hit in space.intersect_point(pq, 8):
		var col: Variant = hit.get("collider")
		if col is Node:
			var n: Node = col as Node
			while n != null:
				if n.has_method("take_damage") and not _is_structure(n):
					_apply_enemy(n as Node2D, at)
					_vanish()
					return true
				n = n.get_parent()
	return false


func _is_structure(n: Node) -> bool:
	return n is IsoDestructibleScrap


func _apply_enemy(n: Node2D, hit_g: Vector2) -> void:
	var hit_payload: Variant = hit_g
	if n.has_method("build_damage_hit_info"):
		hit_payload = n.call("build_damage_hit_info", hit_g)
	n.call("take_damage", _dmg, hit_payload)


func _ray_hit_destructible(from: Vector2, to: Vector2) -> bool:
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
		if n.has_method("take_damage") and _is_structure(n):
			n.call("take_damage", _struct, global_position)
			_vanish()
			return true
		n = n.get_parent()
	return false


func _on_area_entered(area: Area2D) -> void:
	if _spent:
		return
	_try_enemy_area(area)


func _on_body_entered(body: Node) -> void:
	if _spent:
		return
	_try_enemy_body(body)


func _try_enemy_area(area: Area2D) -> void:
	var n: Node = area
	while n != null:
		if n.has_method("take_damage") and not _is_structure(n):
			_apply_enemy(n as Node2D, global_position)
			_vanish()
			return
		n = n.get_parent()


func _try_enemy_body(body: Node) -> void:
	var n: Node = body
	while n != null:
		if n.has_method("take_damage"):
			if _is_structure(n):
				n.call("take_damage", _struct, global_position)
			else:
				_apply_enemy(n as Node2D, global_position)
			_vanish()
			return
		n = n.get_parent()


func _vanish() -> void:
	if _spent:
		return
	_spent = true
	queue_free()
