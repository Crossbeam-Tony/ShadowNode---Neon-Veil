extends Node2D
## High arc shell; large detonation ring.

const DESTRUCTIBLE_COLLISION_BIT: int = 16

var _from: Vector2
var _to: Vector2
var _t: float = 0.0
var _speed: float = 0.95
var _dmg: int = 14
var _struct: int = 18
var _spent: bool = false
var _arc_h: float = 120.0
var _shard: Polygon2D


func _ready() -> void:
	_shard = Polygon2D.new()
	_shard.polygon = PackedVector2Array([
		Vector2(11, 0), Vector2(0, -7), Vector2(-11, 0), Vector2(0, 7)
	])
	_shard.color = Color(0.28, 1.0, 0.48, 0.62)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_shard.material = mat
	add_child(_shard)


func setup(from_g: Vector2, to_g: Vector2, damage: int, structure_dmg: int) -> void:
	global_position = from_g
	_from = from_g
	_to = to_g
	_dmg = maxi(1, damage)
	_struct = maxi(1, structure_dmg)
	_arc_h = from_g.distance_to(to_g) * 0.35 + 90.0


func _physics_process(delta: float) -> void:
	if _spent:
		return
	_t += delta * _speed
	if _t >= 1.0:
		_detonate()
		return
	var p: float = ease(_t, 0.2)
	var base: Vector2 = _from.lerp(_to, p)
	var lift: float = sin(PI * p) * _arc_h
	global_position = base + Vector2(0, -lift)
	if _shard:
		_shard.rotation += delta * 16.0


func _detonate() -> void:
	if _spent:
		return
	_spent = true
	var r: float = 72.0
	var gpos: Vector2 = global_position
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var cs := PhysicsShapeQueryParameters2D.new()
	var circ := CircleShape2D.new()
	circ.radius = r
	cs.shape = circ
	cs.transform = Transform2D(0.0, gpos)
	cs.collision_mask = 2
	cs.collide_with_areas = true
	cs.collide_with_bodies = false
	var seen: Dictionary = {}
	for hit in space.intersect_shape(cs, 48):
		var col: Variant = hit.get("collider")
		if col is Node:
			var n: Node = col as Node
			while n != null:
				if n.has_method("take_damage") and not (n is IsoDestructibleScrap):
					var id: int = n.get_instance_id()
					if not seen.has(id):
						seen[id] = true
						var nn: Node2D = n as Node2D
						var pl: Variant = gpos
						if nn.has_method("build_damage_hit_info"):
							pl = nn.call("build_damage_hit_info", gpos)
						nn.call("take_damage", _dmg, pl)
					break
				n = n.get_parent()
	_splash_struct(gpos, r * 0.9)
	_ring_flash(gpos, r)
	queue_free()


func _splash_struct(gpos: Vector2, rad: float) -> void:
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var cs := PhysicsShapeQueryParameters2D.new()
	var circ := CircleShape2D.new()
	circ.radius = rad
	cs.shape = circ
	cs.transform = Transform2D(0.0, gpos)
	cs.collision_mask = DESTRUCTIBLE_COLLISION_BIT
	cs.collide_with_areas = false
	cs.collide_with_bodies = true
	for hit in space.intersect_shape(cs, 20):
		var col: Variant = hit.get("collider")
		if col is Node:
			var n: Node = col as Node
			while n != null:
				if n is IsoDestructibleScrap and n.has_method("take_damage"):
					n.call("take_damage", _struct, gpos)
					break
				n = n.get_parent()


func _ring_flash(gpos: Vector2, rad: float) -> void:
	var ln := Line2D.new()
	ln.width = 4.0
	ln.default_color = Color(0.45, 1.0, 0.45, 0.75)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	ln.material = mat
	var pts := PackedVector2Array()
	for i in range(33):
		var a: float = float(i) / 32.0 * TAU
		pts.append(Vector2(cos(a), sin(a)) * rad)
	ln.points = pts
	var root: Node = get_tree().current_scene
	if root:
		root.add_child(ln)
		ln.global_position = gpos
		ln.z_index = 85
		var tw: Tween = root.create_tween()
		tw.tween_property(ln, "modulate:a", 0.0, 0.35)
		tw.tween_callback(ln.queue_free)
