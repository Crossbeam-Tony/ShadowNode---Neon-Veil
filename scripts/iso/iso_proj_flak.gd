extends Node2D
## Lobs muzzle → world intercept from tower (worm path + fuse time). Detonation AoE can hit any worms in the ring.
## Wall-clock fuse [member _flight_duration_sec] comes from [method setup] (tower may use a different time than the one used to pick [member _to], for early/late detonation). [member _from]/[member _to] are fixed at spawn. After the crawl, horizontal progress is ~linear in time.

const DESTRUCTIBLE_COLLISION_BIT: int = 16
## Default fuse if [method setup] is not used (editor / tests).
const FLIGHT_DURATION_DEFAULT_SEC: float = 2.25
## Nominal slow-phase fraction of [member _t] (half of flight); actual value is [member _slow_phase_time].
const SLOW_PHASE_TIME_HALF: float = 0.5
## Jitter: each shell uses [code]SLOW_PHASE_TIME_HALF * randf_range(1.0 - this, 1.0 + this)[/code] (±5% of the half → ~0.475–0.525).
const SLOW_PHASE_TIME_JITTER: float = 0.05
## First [member _slow_phase_time] of flight covers only [constant SLOW_PHASE_PATH] of the path (very slow crawl off the muzzle).
## Path fraction reached at the end of the slow phase (keep small for a strong “then it goes” moment).
const SLOW_PHASE_PATH: float = 0.055
## From this [member _t] onward the shell’s ring/cross geometry shrinks into a bright point before detonation (singularity read).
const COLLAPSE_START_T: float = 0.76
## Geometry shrinks to this fraction of normal radius at pop (line width bumps up so it still reads as a point).
const COLLAPSE_RADIUS_MUL_MIN: float = 0.07

var _from: Vector2
var _to: Vector2
var _t: float = 0.0
var _flight_duration_sec: float = FLIGHT_DURATION_DEFAULT_SEC
var _speed: float = 1.0 / FLIGHT_DURATION_DEFAULT_SEC
var _dmg: int = 6
var _struct: int = 12
var _spent: bool = false
var _arc_h: float = 72.0
var _slow_phase_time: float = SLOW_PHASE_TIME_HALF
var _ring: Line2D
var _cross_a: Line2D
var _cross_b: Line2D
var _tint_base: Color = Color(1.0, 1.0, 1.0, 1.0)


func _ready() -> void:
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_ring = Line2D.new()
	_ring.width = 2.0
	_ring.default_color = Color(1.0, 0.55, 0.12, 0.55)
	_ring.antialiased = true
	_ring.material = mat
	add_child(_ring)
	for _i in range(2):
		var ln := Line2D.new()
		ln.width = 1.65
		ln.default_color = Color(1.0, 0.9, 0.45, 0.72)
		ln.antialiased = true
		ln.material = mat
		add_child(ln)
		if _cross_a == null:
			_cross_a = ln
		else:
			_cross_b = ln


func setup(from_g: Vector2, to_g: Vector2, damage: int, structure_dmg: int, flight_sec: float = -1.0) -> void:
	_t = 0.0
	_spent = false
	global_position = from_g
	_from = from_g
	_to = to_g
	_dmg = maxi(1, damage)
	_struct = maxi(1, structure_dmg)
	if flight_sec >= 1.25:
		_flight_duration_sec = clampf(flight_sec, 1.25, 3.5)
	else:
		_flight_duration_sec = randf_range(2.0, 2.5)
	_speed = 1.0 / _flight_duration_sec
	var chord: float = from_g.distance_to(to_g)
	_arc_h = clampf(chord * 0.32 + 70.0, 88.0, 210.0)
	_slow_phase_time = SLOW_PHASE_TIME_HALF * randf_range(
		1.0 - SLOW_PHASE_TIME_JITTER, 1.0 + SLOW_PHASE_TIME_JITTER
	)
	scale = Vector2.ONE
	_tint_base = modulate


func _collapse_radius_mul(t: float) -> float:
	if t < COLLAPSE_START_T:
		return 1.0
	var u: float = clampf((t - COLLAPSE_START_T) / maxf(0.0001, 1.0 - COLLAPSE_START_T), 0.0, 1.0)
	return maxf(COLLAPSE_RADIUS_MUL_MIN, 1.0 - pow(u, 2.15))


func _path_progress(t: float) -> float:
	if t < _slow_phase_time:
		var u: float = t / maxf(0.0001, _slow_phase_time)
		return SLOW_PHASE_PATH * pow(u, 4.8)
	var v: float = (t - _slow_phase_time) / maxf(0.0001, 1.0 - _slow_phase_time)
	# Linear in v: the old end-heavy ease put most chord travel in the last slice of time and read like steering onto the intercept.
	return SLOW_PHASE_PATH + (1.0 - SLOW_PHASE_PATH) * v


func _physics_process(delta: float) -> void:
	if _spent:
		return
	_t += delta * _speed
	if _t >= 1.0:
		_detonate()
		return
	var p: float = _path_progress(_t)
	var base: Vector2 = _from.lerp(_to, p)
	var lift: float = sin(PI * p) * _arc_h
	global_position = base + Vector2(0, -lift)
	var cr_mul: float = _collapse_radius_mul(_t)
	var uc_collapse: float = clampf((_t - COLLAPSE_START_T) / maxf(0.0001, 1.0 - COLLAPSE_START_T), 0.0, 1.0)
	if uc_collapse > 0.001:
		modulate = Color(
			clampf(_tint_base.r * (1.0 + uc_collapse * 0.95), 0.0, 2.2),
			clampf(_tint_base.g * (1.0 + uc_collapse * 0.35), 0.0, 2.0),
			clampf(_tint_base.b * (1.0 - uc_collapse * 0.25), 0.0, 2.0),
			_tint_base.a
		)
	else:
		modulate = _tint_base
	_ring.width = lerpf(2.0, 4.2, uc_collapse)
	_cross_a.width = lerpf(1.65, 3.5, uc_collapse)
	_cross_b.width = lerpf(1.65, 3.5, uc_collapse)
	_ring.clear_points()
	var spin_mul: float = 1.0 + smoothstep(_slow_phase_time + 0.02, 1.0, _t) * 2.85
	spin_mul *= 1.0 + smoothstep(COLLAPSE_START_T, 0.99, _t) * 5.5
	var r_outer: float = (7.2 + sin(_t * 14.0 * spin_mul) * 1.1) * cr_mul
	var r_inner: float = r_outer * 0.38
	var spikes: int = 5
	for i in range(spikes * 2 + 1):
		var outer: bool = (i % 2) == 0
		var rad: float = r_outer if outer else r_inner
		var a: float = float(i) / float(spikes * 2) * TAU + _t * 6.5 * spin_mul
		_ring.add_point(Vector2(cos(a), sin(a) * 0.42 * 0.92) * rad)
	var spin: float = _t * 11.0 * spin_mul
	var arm: float = 9.5 * cr_mul
	var c0: Vector2 = Vector2.from_angle(spin) * arm
	var c1: Vector2 = Vector2.from_angle(spin + PI * 0.5) * arm
	_cross_a.clear_points()
	_cross_a.add_point(c0)
	_cross_a.add_point(-c0)
	_cross_b.clear_points()
	_cross_b.add_point(c1)
	_cross_b.add_point(-c1)


func _detonate() -> void:
	if _spent:
		return
	_spent = true
	var r: float = 52.0
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var cs := PhysicsShapeQueryParameters2D.new()
	var circ := CircleShape2D.new()
	circ.radius = r
	cs.shape = circ
	cs.transform = Transform2D(0.0, global_position)
	cs.collision_mask = 2
	cs.collide_with_areas = true
	cs.collide_with_bodies = true
	var seen: Dictionary = {}
	for hit in space.intersect_shape(cs, 64):
		var col: Variant = hit.get("collider")
		if col is Node:
			var n: Node = col as Node
			while n != null:
				if n.has_method("take_damage") and not (n is IsoDestructibleScrap):
					var id: int = n.get_instance_id()
					if not seen.has(id):
						seen[id] = true
						var nn: Node2D = n as Node2D
						var pl: Variant = global_position
						if nn.has_method("build_damage_hit_info"):
							pl = nn.call("build_damage_hit_info", global_position)
						nn.call("take_damage", _dmg, pl)
					break
				n = n.get_parent()
	_splash_structures(r)
	var g: Vector2 = global_position
	_spawn_flash_at(g)
	queue_free()


func _splash_structures(radius: float) -> void:
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var cs := PhysicsShapeQueryParameters2D.new()
	var circ := CircleShape2D.new()
	circ.radius = radius * 0.85
	cs.shape = circ
	cs.transform = Transform2D(0.0, global_position)
	cs.collision_mask = DESTRUCTIBLE_COLLISION_BIT
	cs.collide_with_areas = false
	cs.collide_with_bodies = true
	for hit in space.intersect_shape(cs, 16):
		var col: Variant = hit.get("collider")
		if col is Node:
			var n: Node = col as Node
			while n != null:
				if n is IsoDestructibleScrap and n.has_method("take_damage"):
					n.call("take_damage", _struct, global_position)
					break
				n = n.get_parent()


func _spawn_flash_at(world_pos: Vector2) -> void:
	var p: Polygon2D = Polygon2D.new()
	var pts := PackedVector2Array()
	for i in range(10):
		var a: float = float(i) / 9.0 * TAU
		pts.append(Vector2(cos(a), sin(a)) * 44.0)
	p.polygon = pts
	p.color = Color(1.0, 0.82, 0.25, 0.35)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = mat
	var root: Node = get_tree().current_scene
	if root == null:
		return
	root.add_child(p)
	p.global_position = world_pos
	p.z_index = 80
	var tw: Tween = root.create_tween()
	tw.tween_property(p, "modulate:a", 0.0, 0.22)
	tw.tween_callback(p.queue_free)
