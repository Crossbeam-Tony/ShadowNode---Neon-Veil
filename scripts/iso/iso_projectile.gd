extends Area2D
## Homing shot with velocity steering (mass-like turn-in) + short trail; sprite uses normal alpha so it reads solid/kinetic.

## Must match [member StaticBody2D.collision_layer] on [IsoDestructibleScrap] (bitmask value [code]16[/code]).
const DESTRUCTIBLE_COLLISION_BIT: int = 16
## How quickly velocity catches the aim vector (lower = heavier, wider turns).
const TURN_RESPONSE: float = 9.5

@export var move_speed: float = 420.0
@export var damage_vs_destructible: int = 9
@export var hit_radius: float = 14.0
@export var wander_min: float = 4.0
@export var wander_max: float = 18.0
@export var wander_falloff_distance: float = 140.0

var _target: Node2D = null
var _spent: bool = false
var _wander_world: Vector2 = Vector2.ZERO
var _dmg_enemy: int = 2
var _dmg_structure: int = 9
var _spr: Sprite2D = null
var _visual_kind: String = "homing"
var _vel: Vector2 = Vector2.ZERO
var _trail: Line2D

func _ready() -> void:
	collision_layer = 0
	collision_mask = 2 | 16
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)
	_spr = get_node_or_null("Sprite2D") as Sprite2D
	if _spr:
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_MIX
		_spr.material = mat
		_spr.centered = true
		_apply_projectile_texture()
	_dmg_structure = damage_vs_destructible
	_trail = Line2D.new()
	_trail.width = 2.6
	_trail.default_color = Color(0.28, 0.72, 0.95, 0.42)
	_trail.antialiased = true
	var tmat := CanvasItemMaterial.new()
	tmat.blend_mode = CanvasItemMaterial.BLEND_MODE_MIX
	_trail.material = tmat
	_trail.z_index = -1
	add_child(_trail)


func _apply_projectile_texture() -> void:
	if _spr == null:
		return
	match _visual_kind:
		"minigun":
			_spr.texture = IsoSpriteHelpers.projectile_texture_minigun()
		"tesla":
			_spr.texture = IsoSpriteHelpers.projectile_texture_tesla()
		_:
			_spr.texture = IsoSpriteHelpers.projectile_texture_homing()


func setup(target: Node2D, dmg_enemy: int, dmg_structure: int = -1, move_speed_override: float = -1.0, visual_kind: String = "homing") -> void:
	_target = target
	_dmg_enemy = maxi(1, dmg_enemy)
	_dmg_structure = damage_vs_destructible if dmg_structure < 0 else maxi(1, dmg_structure)
	if move_speed_override > 10.0:
		move_speed = move_speed_override
	_visual_kind = str(visual_kind)
	_apply_projectile_texture()
	var ang: float = randf() * TAU
	var rad: float = randf_range(wander_min, wander_max)
	_wander_world = Vector2.from_angle(ang) * rad


func _physics_process(delta: float) -> void:
	if _spent:
		return
	if _target == null or not is_instance_valid(_target):
		_vanish()
		return
	var center: Vector2 = _target.global_position
	var to_enemy: Vector2 = center - global_position
	var dist_hit: float = to_enemy.length()
	if dist_hit < hit_radius:
		_apply_damage_to_target(_target, false)
		_vanish()
		return
	var w_scale: float = clampf(dist_hit / maxf(1.0, wander_falloff_distance), 0.0, 1.0)
	var aim: Vector2 = center + _wander_world * w_scale
	var to: Vector2 = aim - global_position
	var dist: float = to.length()
	var desired: Vector2 = Vector2.ZERO
	if dist > 0.001:
		desired = to.normalized() * move_speed
	if _vel.length_squared() < 900.0:
		_vel = desired * 0.5 if dist > 0.001 else Vector2.ZERO
	else:
		var dv: Vector2 = desired - _vel
		var max_step: float = move_speed * TURN_RESPONSE * delta
		if dv.length() > max_step:
			dv = dv.normalized() * max_step
		_vel += dv
	if _vel.length() > move_speed * 1.06:
		_vel = _vel.normalized() * move_speed
	var step: Vector2 = _vel * delta
	var next_pos: Vector2 = global_position + step
	if _hit_destructible_along_segment(global_position, next_pos):
		return
	global_position = next_pos
	if _vel.length_squared() > 2500.0:
		rotation = lerp_angle(rotation, _vel.angle(), minf(1.0, 16.0 * delta))
	elif dist > 0.001:
		rotation = lerp_angle(rotation, to.angle(), minf(1.0, 16.0 * delta))
	if _trail:
		_trail.clear_points()
		var tail_len: float = clampf(10.0 + move_speed * 0.018, 14.0, 40.0)
		var aim_dir: Vector2 = Vector2.RIGHT
		if _vel.length_squared() > 0.0001:
			aim_dir = _vel.normalized()
		elif dist > 0.001:
			aim_dir = to.normalized()
		var back: Vector2 = global_position - aim_dir * tail_len
		_trail.add_point(to_local(back))
		_trail.add_point(Vector2.ZERO)


func _vanish() -> void:
	if _spent:
		return
	_spent = true
	queue_free()


func _is_destructible_target(n: Node) -> bool:
	return n is IsoDestructibleScrap


func _apply_damage_to_target(n: Node, as_structure: bool) -> void:
	if n == null or not n.has_method("take_damage"):
		return
	var d: int = _dmg_structure if as_structure else _dmg_enemy
	var hit_payload: Variant = global_position
	if not as_structure and n.has_method("build_damage_hit_info"):
		hit_payload = n.call("build_damage_hit_info", global_position)
	n.call("take_damage", d, hit_payload)


func _resolve_damage_node(body: Node) -> void:
	var n: Node = body
	while n != null:
		if n.has_method("take_damage"):
			_apply_damage_to_target(n, _is_destructible_target(n))
			return
		n = n.get_parent()


func _hit_destructible_along_segment(from: Vector2, to: Vector2) -> bool:
	if from.distance_squared_to(to) < 0.0004:
		return false
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var q: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(from, to)
	q.collision_mask = DESTRUCTIBLE_COLLISION_BIT
	q.collide_with_areas = false
	q.collide_with_bodies = true
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return false
	var col: Variant = hit.get("collider")
	if col == null or not (col is Node):
		return false
	var n: Node = col as Node
	while n != null:
		if n.has_method("take_damage"):
			_apply_damage_to_target(n, true)
			_vanish()
			return true
		n = n.get_parent()
	return false


func _on_body_entered(body: Node) -> void:
	if _spent:
		return
	_resolve_damage_node(body)
	_vanish()


func _on_area_entered(area: Area2D) -> void:
	if _spent:
		return
	_resolve_damage_node(area)
	_vanish()
