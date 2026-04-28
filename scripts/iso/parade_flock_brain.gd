class_name ParadeFlockBrain
extends Node
## Central “parade flock” step: spatial hash + steering (march, cohesion, alignment, separation).
## Runs in [method _physics_process] before [IsoParadeMover] so each mover can read [method get_steering_acceleration].

@export var march_speed: float = 14.4
@export var cohesion_weight: float = 0.04
@export var alignment_weight: float = 0.02
@export var separation_weight: float = 8.4
@export var forward_weight: float = 0.9
@export var vision_radius: float = 68.0
@export var separation_radius: float = 30.0
@export var personal_speed_variation: float = 0.3
## Max change in speed per second (keeps motion readable).
@export var max_acceleration: float = 420.0
## Optional cap on actual speed after integration (multiplied per-mover personal).
@export var max_speed_multiplier: float = 1.02
## Social layer: per-second chance (3%) that nearby enemies "meet friends" and join groups.
@export_range(0.0, 1.0, 0.001) var friend_meet_chance_per_sec: float = 0.03
@export var friend_meet_radius: float = 18.0
@export var friend_group_soft_cap: int = 6
@export var friend_group_hard_cap: int = 10
@export var friend_join_cooldown_sec: float = 1.4
@export var friend_group_cohesion_weight: float = 0.9
@export var friend_group_alignment_weight: float = 0.25
## Friend groups should look like compact clusters, not route chains.
@export var friend_cluster_radius_px: float = 12.0
@export var friend_cluster_weight: float = 1.35

var _movers: Array[Node2D] = []
var _pending_accel: Dictionary = {}
var _grid: Dictionary = {}
var _cell_size: float = 20.0
var _group_id_by_mover: Dictionary = {}
var _group_members: Dictionary = {}
var _join_cooldown_until: Dictionary = {}
var _next_group_id: int = 1
var _sim_time: float = 0.0
var _group_anchor_by_mover: Dictionary = {}


func _ready() -> void:
	_cell_size = maxf(vision_radius * 0.85, 8.0)
	set_physics_process(true)
	process_physics_priority = -4000


func register_mover(m: Node2D) -> void:
	if m == null or not is_instance_valid(m):
		return
	if m in _movers:
		return
	_movers.append(m)


func unregister_mover(m: Node2D) -> void:
	_movers.erase(m)
	_pending_accel.erase(m.get_instance_id())


func get_steering_acceleration(mover: Node2D) -> Vector2:
	return _pending_accel.get(mover.get_instance_id(), Vector2.ZERO) as Vector2


func _physics_process(_delta: float) -> void:
	var delta: float = maxf(0.0, _delta)
	_sim_time += delta
	_pending_accel.clear()
	## Drop freed units.
	var alive: Array[Node2D] = []
	for m: Node2D in _movers:
		if is_instance_valid(m):
			alive.append(m)
	_movers = alive
	_prune_social_state()
	_grid.clear()
	for m in _movers:
		if not is_instance_valid(m):
			continue
		_ensure_group_for_mover(m)
		var k: Vector2i = _cell_key(m.global_position)
		if not _grid.has(k):
			_grid[k] = []
		(_grid[k] as Array).append(m)
	_run_social_groups_step(delta)

	for m in _movers:
		if not is_instance_valid(m):
			continue
		if not m.has_method("parade_compute_steering_context"):
			continue
		var ctx: Dictionary = m.call("parade_compute_steering_context") as Dictionary
		if ctx.is_empty():
			continue
		var acc: Vector2 = _steering_for(m, ctx, delta)
		_pending_accel[m.get_instance_id()] = acc


func _cell_key(p: Vector2) -> Vector2i:
	return Vector2i(
		floori(p.x / _cell_size),
		floori(p.y / _cell_size)
	)


func _gather_neighbors(pos: Vector2, exclude: Node2D) -> Array[Node2D]:
	var out: Array[Node2D] = []
	var cc: int = int(floori(pos.x / _cell_size))
	var cr: int = int(floori(pos.y / _cell_size))
	for ox: int in range(-1, 2):
		for oy: int in range(-1, 2):
			var k: Vector2i = Vector2i(cc + ox, cr + oy)
			if not _grid.has(k):
				continue
			for o in _grid[k] as Array:
				var n: Node2D = o as Node2D
				if n == null or n == exclude:
					continue
				if pos.distance_squared_to(n.global_position) <= vision_radius * vision_radius:
					out.append(n)
	return out


func _steering_for(m: Node2D, ctx: Dictionary, _delta: float) -> Vector2:
	var pos: Vector2 = ctx.get("pos", m.global_position) as Vector2
	var vel: Vector2 = ctx.get("vel", Vector2.ZERO) as Vector2
	var personal: float = float(ctx.get("personal", 1.0))
	var slow: float = clampf(float(ctx.get("slow", 1.0)), 0.12, 1.0)
	var forward: Vector2 = (ctx.get("march_forward", Vector2.RIGHT) as Vector2)
	if forward.length_squared() < 1e-8:
		forward = Vector2.RIGHT
	else:
		forward = forward.normalized()

	var neigh: Array[Node2D] = _gather_neighbors(pos, m)
	var sep: Vector2 = Vector2.ZERO
	var coh: Vector2 = Vector2.ZERO
	var align: Vector2 = Vector2.ZERO
	var vel_sum: Vector2 = Vector2.ZERO
	var count: int = 0
	var count_align: int = 0
	var neigh_center: Vector2 = Vector2.ZERO
	var gid: int = int(_group_id_by_mover.get(m.get_instance_id(), 0))
	var friend_center: Vector2 = Vector2.ZERO
	var friend_vel_sum: Vector2 = Vector2.ZERO
	var friend_count: int = 0
	for n in neigh:
		var d2: float = n.global_position.distance_squared_to(pos)
		var d: float = sqrt(d2)
		if d < 0.0001:
			sep += (pos - n.global_position).normalized() * separation_weight * 2.0
			continue
		if d < separation_radius:
			var push: float = (separation_radius - d) / maxf(0.001, separation_radius)
			sep += (pos - n.global_position).normalized() * push * separation_weight
		neigh_center += n.global_position
		count += 1
		if n.has_method("parade_get_velocity"):
			vel_sum += n.call("parade_get_velocity") as Vector2
			count_align += 1
		var ngid: int = int(_group_id_by_mover.get(n.get_instance_id(), 0))
		if gid > 0 and ngid == gid:
			friend_center += n.global_position
			if n.has_method("parade_get_velocity"):
				friend_vel_sum += n.call("parade_get_velocity") as Vector2
			friend_count += 1
	if count > 0:
		neigh_center /= float(count)
		coh = (neigh_center - pos) * cohesion_weight
	if count_align > 0:
		var v_ave2: Vector2 = vel_sum / float(count_align)
		align = (v_ave2 - vel) * alignment_weight
	else:
		align = Vector2.ZERO

	var friend_coh: Vector2 = Vector2.ZERO
	var friend_align: Vector2 = Vector2.ZERO
	var friend_cluster: Vector2 = Vector2.ZERO
	if friend_count > 0:
		friend_center /= float(friend_count)
		friend_coh = (friend_center - pos) * friend_group_cohesion_weight
		friend_align = ((friend_vel_sum / float(friend_count)) - vel) * friend_group_alignment_weight
		var mid2: int = m.get_instance_id()
		var anch: Vector2 = _group_anchor_by_mover.get(mid2, Vector2.ZERO) as Vector2
		friend_cluster = ((friend_center + anch) - pos) * friend_cluster_weight

	var density_slow: float = clampf(1.0 - float(count) * 0.035, 0.62, 1.0)
	var v_cap: float = minf(march_speed * max_speed_multiplier * slow, march_speed * personal * slow)
	v_cap *= density_slow
	var v_desired: Vector2 = forward * v_cap
	var s_forward: Vector2 = (v_desired - vel) * forward_weight
	var out: Vector2 = s_forward + coh + align + sep + friend_coh + friend_align + friend_cluster
	if out.length() > max_acceleration:
		out = out.normalized() * max_acceleration
	return out


func _prune_social_state() -> void:
	var alive_ids: Dictionary = {}
	for m in _movers:
		alive_ids[m.get_instance_id()] = true
	var to_erase: Array = []
	for k in _group_id_by_mover.keys():
		if not alive_ids.has(int(k)):
			to_erase.append(k)
	for k in to_erase:
		_group_id_by_mover.erase(k)
		_join_cooldown_until.erase(k)
		_group_anchor_by_mover.erase(k)
	for gid_k in _group_members.keys():
		var members: Dictionary = _group_members[gid_k] as Dictionary
		var dead: Array = []
		for mid in members.keys():
			if not alive_ids.has(int(mid)):
				dead.append(mid)
		for mid in dead:
			members.erase(mid)
		if members.is_empty():
			_group_members.erase(gid_k)


func _ensure_group_for_mover(m: Node2D) -> void:
	var mid: int = m.get_instance_id()
	if _group_id_by_mover.has(mid):
		return
	var gid: int = _next_group_id
	_next_group_id += 1
	_group_id_by_mover[mid] = gid
	_group_members[gid] = {mid: true}
	_join_cooldown_until[mid] = _sim_time + randf_range(0.0, 0.6)
	_group_anchor_by_mover[mid] = _random_cluster_anchor(friend_cluster_radius_px)


func _run_social_groups_step(delta: float) -> void:
	if friend_meet_chance_per_sec <= 0.0001 or friend_meet_radius <= 0.5:
		return
	var p_tick: float = 1.0 - pow(1.0 - clampf(friend_meet_chance_per_sec, 0.0, 1.0), delta)
	var meet_r2: float = friend_meet_radius * friend_meet_radius
	for m in _movers:
		if not is_instance_valid(m):
			continue
		var mid: int = m.get_instance_id()
		if _sim_time < float(_join_cooldown_until.get(mid, 0.0)):
			continue
		var neigh: Array[Node2D] = _gather_neighbors(m.global_position, m)
		for n in neigh:
			if not is_instance_valid(n):
				continue
			if m.global_position.distance_squared_to(n.global_position) > meet_r2:
				continue
			var nid: int = n.get_instance_id()
			if _sim_time < float(_join_cooldown_until.get(nid, 0.0)):
				continue
			if randf() >= p_tick:
				continue
			_try_social_join(mid, nid)
			break


func _group_size(gid: int) -> int:
	var members: Dictionary = _group_members.get(gid, {}) as Dictionary
	return members.size()


func _try_social_join(aid: int, bid: int) -> void:
	var ga: int = int(_group_id_by_mover.get(aid, 0))
	var gb: int = int(_group_id_by_mover.get(bid, 0))
	if ga <= 0 or gb <= 0:
		return
	if ga == gb:
		return
	var sa: int = _group_size(ga)
	var sb: int = _group_size(gb)
	var total: int = sa + sb
	if total > friend_group_hard_cap:
		return
	var soft: int = maxi(1, friend_group_soft_cap)
	var growth_scale: float = 1.0 - pow(clampf(float(maxi(sa, sb)) / float(soft), 0.0, 1.0), 1.8)
	if randf() > growth_scale:
		return
	_merge_groups(ga, gb)
	_join_cooldown_until[aid] = _sim_time + friend_join_cooldown_sec
	_join_cooldown_until[bid] = _sim_time + friend_join_cooldown_sec


func _merge_groups(ga: int, gb: int) -> void:
	if ga == gb:
		return
	var a_members: Dictionary = _group_members.get(ga, {}) as Dictionary
	var b_members: Dictionary = _group_members.get(gb, {}) as Dictionary
	if a_members.is_empty() or b_members.is_empty():
		return
	## Merge smaller into larger to reduce churn.
	var keep_gid: int = ga
	var merge_gid: int = gb
	var keep_members: Dictionary = a_members
	var merge_members: Dictionary = b_members
	if b_members.size() > a_members.size():
		keep_gid = gb
		merge_gid = ga
		keep_members = b_members
		merge_members = a_members
	for mid in merge_members.keys():
		keep_members[mid] = true
		_group_id_by_mover[int(mid)] = keep_gid
		_join_cooldown_until[int(mid)] = _sim_time + friend_join_cooldown_sec
		if not _group_anchor_by_mover.has(int(mid)):
			_group_anchor_by_mover[int(mid)] = _random_cluster_anchor(friend_cluster_radius_px)
	_group_members[keep_gid] = keep_members
	_group_members.erase(merge_gid)


func _random_cluster_anchor(radius_px: float) -> Vector2:
	var r: float = maxf(0.0, radius_px) * sqrt(randf())
	var a: float = randf() * TAU
	return Vector2(cos(a), sin(a)) * r
