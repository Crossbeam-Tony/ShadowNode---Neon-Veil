extends Node2D
## Isometric tower: baseline stats from [IsoTowerRuntime] ([code]T1[/code]–[code]T10[/code]); [code]basic_gunner[/code] = [code]T1[/code] with upgrade ladder.

enum TargetingMode {
	FIRST,
	LAST,
	STRONGEST,
	WEAKEST,
	BOSS,
	RANDOM,
	NEAREST,
}

const BASE_GUNNER_TURN: float = 16.0
## Global combat feel: halve listed damage / structure chip, double shots-per-second (and laser tick rate).
const GLOBAL_TOWER_DAMAGE_MUL: float = 0.5
const GLOBAL_TOWER_ROF_MUL: float = 2.0
## Cryo [CryoFieldAura] disk only; [member range_px] / hit test unchanged.
const CRYO_FIELD_AURA_RADIUS_MUL: float = 0.66

@export var targeting_mode: TargetingMode = TargetingMode.FIRST
## When true, ignores 10% base evade on velocity thin streams (E3).
@export var aim_assist_tracking: bool = false
## Debug combat paper-scissors tuning in Output.
@export var debug_counter_combat_log: bool = false

## Shots per second (set by [method _apply_gunner_level]). L1 default = 300 RPM.
var fire_rate: float = 300.0 / 60.0
var range_px: float = 4.0 * 64.0
var projectile_damage_min: int = 2
var projectile_damage_max: int = 3
## Damage to [IsoDestructibleScrap] (separate from worm damage).
@export var projectile_damage_vs_structure: int = 9
var turret_turn_speed: float = 16.0 * 0.9
var gunner_level: int = 1
## Scales beam / relay / cryo field potency for upgrade tiers (non‑T1 use [method _apply_stats_for_current_upgrade_level]).
var _upgrade_effect_mul: float = 1.0
var tower_kind: String = ""
## Normalized balance id ([code]T1[/code]…[code]T10[/code]).
var _balance_id: String = "T1"
var _purchase_gold: int = 150
var _relay_pulse_acc: float = 0.0
var _cryo_air_muzzle_acc: float = 0.0
var _cryo_fired_last_physics: bool = false
var _laser_acc: float = 0.0
var _laser_ramp: float = 0.0
var _laser_lock_id: int = 0
var _relay_bonus_mul: float = 0.0
var _relay_bonus_until_msec: int = 0
## Hard cap on lerp weight per frame so stutter / long [param delta] cannot snap rotation in one tick. 1.0 = no cap.
@export var turret_max_blend_per_frame: float = 0.36
## Ignore frame deltas above this when aiming (seconds); reduces rare spikes from [method Node._process].
@export var turret_aim_delta_clamp_sec: float = 0.05
## Aim at [code]target_pos + velocity * this[/code] when the enemy exposes [method get_path_velocity_world] (reduces jerk when [code]v/r[/code] is large up close).
@export var turret_lead_seconds: float = 0.14
## Below this distance (pivot to target), extra smoothing on desired bearing — tangential path motion whips the aim fastest here.
@export var turret_close_range_px: float = 165.0
## Second-stage low-pass on desired angle inside [member turret_close_range_px] (rad/s style; higher = snappier). 0 = off.
@export var turret_close_bearing_smooth_hz: float = 11.0
## Optional deg/s cap after the lerp (classic [Tower] has none). 0 = disabled — leave at 0 unless you explicitly want a motor cap.
@export var turret_max_slew_deg_per_sec: float = 0.0
## On-tower readout (also **F10** on level toggles all towers).
@export var debug_aim_overlay: bool = false
## Append CSV to [code]user://iso_tower_aim_debug.csv[/code] (**F11** on level toggles all towers).
@export var debug_aim_csv: bool = false
## If false, CSV rows only when firing or when [code]|d_rot|[/code] / global delta spikes (reduces spam).
@export var debug_aim_csv_all_frames: bool = false
## Visual only: line from barrel along aim (no damage).
@export var show_aim_laser: bool = false
@export var aim_laser_length_px: float = 4.0 * 64.0
@export var aim_laser_width: float = 2.0
@export var aim_laser_color: Color = Color(1.0, 0.35, 0.45, 0.62)
## Detect & fire use [member range_px] from [member _range_origin_global] (muzzle for guns; tower root for cryo field).
@export var show_range_circle: bool = false
## Filled disk under the stroke (easier to read on the iso floor).
@export var show_range_fill: bool = false
@export var range_fill_color: Color = Color(0.22, 0.62, 0.88, 0.16)
@export var range_ring_width: float = 2.25
@export var range_ring_segments: int = 72
@export var range_ring_color: Color = Color(0.45, 0.88, 0.98, 0.55)

@export var projectile_scene: PackedScene
## Gunner shot visual size (root scale); default 0.4 = 60% smaller than former 1.0.
@export var projectile_visual_scale: float = 0.4

var _cell: Vector2i = Vector2i.ZERO
var _acc: float = 0.0
var _aim_pivot: Node2D
var _selected: bool = false
var _selection_ring: Line2D
## Pivot local rotation after firing while idle (matches actual [member Node2D.rotation]).
var _last_shot_bearing: float = 0.0
var _has_fired: bool = false
var _aim_debug_label: Label
var _aim_laser: Line2D
var _range_fill: Polygon2D
var _range_ring: Line2D
var _filt_bearing: float = 0.0
var _filt_bearing_target_id: int = 0
var _velocity_track_id: int = 0
var _velocity_track_prev: Vector2 = Vector2.ZERO


func _ready() -> void:
	add_to_group("towers")
	_aim_pivot = get_node_or_null("TurretPivot") as Node2D
	if _aim_pivot == null:
		_aim_pivot = get_node_or_null("TowerBody") as Node2D
	if _aim_pivot == null:
		_aim_pivot = self
	_create_aim_debug_label()
	_setup_aim_laser()
	_setup_range_ring()
	_setup_selection_ring()
	apply_basic_gunner()
	## Legacy sprite towers (optional): if no wireframe child, build billboards.
	var gw: Node = _gunner_wireframe_node()
	if gw != null:
		return
	var base_s: Sprite2D = get_node_or_null("Base") as Sprite2D
	var body_s: Sprite2D = get_node_or_null("TowerBody") as Sprite2D
	if base_s:
		base_s.texture = IsoSpriteHelpers.tower_base_texture()
		IsoSpriteHelpers.apply_feet_offset(base_s)
		base_s.modulate = Color(1.05, 1.08, 1.12, 1.0)
	if body_s:
		body_s.texture = IsoSpriteHelpers.tower_body_texture()
		IsoSpriteHelpers.apply_feet_offset(body_s)
		body_s.z_index = 1
		body_s.modulate = Color(1.15, 1.2, 1.35, 1.0)


func _setup_aim_laser() -> void:
	if get_node_or_null("AimLaser") is Line2D:
		_aim_laser = get_node("AimLaser") as Line2D
	else:
		var ln := Line2D.new()
		ln.name = "AimLaser"
		ln.z_index = 4
		ln.width = aim_laser_width
		ln.default_color = aim_laser_color
		ln.joint_mode = Line2D.LINE_JOINT_ROUND
		ln.begin_cap_mode = Line2D.LINE_CAP_ROUND
		ln.end_cap_mode = Line2D.LINE_CAP_ROUND
		ln.antialiased = true
		add_child(ln)
		_aim_laser = ln
	_apply_aim_laser_theme()


func _apply_aim_laser_theme() -> void:
	if _aim_laser == null:
		return
	_aim_laser.width = aim_laser_width
	_aim_laser.default_color = aim_laser_color


func get_placed_cell() -> Vector2i:
	return _cell


func setup(cell: Vector2i) -> void:
	_cell = cell
	_has_fired = false
	_last_shot_bearing = 0.0
	_filt_bearing_target_id = 0
	_velocity_track_id = 0
	_velocity_track_prev = Vector2.ZERO
	if _aim_pivot:
		_aim_pivot.rotation = 0.0


func sync_debug_aim_flags(panels: bool, csv: bool) -> void:
	debug_aim_overlay = panels
	debug_aim_csv = csv
	if _aim_debug_label:
		_aim_debug_label.visible = panels


func apply_basic_gunner() -> void:
	apply_tower_preset("T1")


func apply_tower_preset(raw_id: String) -> void:
	var rm_cryo: Node = get_node_or_null("CryoFieldAura")
	if rm_cryo:
		rm_cryo.queue_free()
	_balance_id = IsoTowerRuntime.normalize_id(raw_id)
	tower_kind = "basic_gunner" if _balance_id == "T1" else _balance_id
	gunner_level = 1
	var r: Dictionary = IsoTowerRuntime.row(_balance_id)
	var atk: String = str(r.get("attack", "homing"))
	projectile_scene = IsoTowerRuntime.projectile_scene_for(atk)
	_apply_stats_for_current_upgrade_level()
	_apply_palette_from_balance_id()
	_apply_barrel_for_attack(atk)
	_configure_attack_visuals(atk)
	_apply_base_silhouette_for_attack(atk)
	_apply_turret_motion_style(atk)
	_apply_sprite_override_for_balance_id()
	set_physics_process(atk == "cryo")
	if atk == "cryo":
		process_physics_priority = -500
		_ensure_cryo_field_aura()


func _apply_sprite_override_for_balance_id() -> void:
	## Default tower visuals are wireframes. If a specific tower has bespoke pixel art,
	## hide the wireframe and show sprite billboards instead.
	if _balance_id != "T9":
		return
	var tex: Texture2D = IsoSpriteHelpers.relay_hub_texture()
	if tex == null:
		return
	var base_s: Sprite2D = get_node_or_null("Base") as Sprite2D
	if base_s == null:
		base_s = Sprite2D.new()
		base_s.name = "Base"
		add_child(base_s)
	var body_s: Sprite2D = get_node_or_null("TowerBody") as Sprite2D
	if body_s == null:
		body_s = Sprite2D.new()
		body_s.name = "TowerBody"
		add_child(body_s)
	base_s.texture = null
	base_s.visible = false
	body_s.texture = tex
	body_s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	IsoSpriteHelpers.apply_feet_offset(body_s)
	## Tune T9 sprite to the pad footprint (the tower root already has scene scale).
	body_s.scale = Vector2(1.55, 1.55)
	body_s.offset += Vector2(0, 10)
	body_s.z_index = 2
	base_s.z_index = 1
	body_s.modulate = Color(1, 1, 1, 1)
	## PNG uses partial alpha; additive wireframe beneath would still read through. Remove procedural nodes.
	_aim_pivot = body_s
	var base_wire: Node = get_node_or_null("GunnerBaseWireframe")
	if base_wire:
		base_wire.visible = false
		base_wire.queue_free()
	var turret_pivot: Node = get_node_or_null("TurretPivot")
	if turret_pivot:
		turret_pivot.visible = false
		turret_pivot.queue_free()


func _apply_stats_for_current_upgrade_level() -> void:
	_upgrade_effect_mul = pow(1.1, float(clampi(gunner_level, 1, 3) - 1))
	if tower_kind == "basic_gunner":
		_apply_gunner_level(gunner_level)
		_apply_global_combat_tuning()
		return
	var r: Dictionary = IsoTowerRuntime.row(_balance_id)
	_apply_row_stats(r)
	var tier: int = clampi(gunner_level, 1, 3)
	var dm: float = pow(1.12, float(tier - 1))
	var fm: float = pow(1.065, float(tier - 1))
	var ts: float = _tile_px()
	var rng_add: float = 0.42 * float(tier - 1)
	if projectile_damage_min > 0 or projectile_damage_max > 0:
		projectile_damage_min = maxi(0, int(round(float(projectile_damage_min) * dm)))
		projectile_damage_max = maxi(projectile_damage_min, int(round(float(projectile_damage_max) * dm)))
	fire_rate = maxf(0.04, fire_rate * fm)
	range_px = maxf(64.0, range_px + rng_add * ts)
	turret_turn_speed = maxf(2.0, turret_turn_speed * pow(1.035, float(tier - 1)))
	if projectile_damage_vs_structure > 0:
		projectile_damage_vs_structure = maxi(0, int(round(float(projectile_damage_vs_structure) * pow(1.08, float(tier - 1)))))
	aim_laser_length_px = range_px
	_update_range_ring()
	_apply_global_combat_tuning()


func _apply_global_combat_tuning() -> void:
	if projectile_damage_min > 0 or projectile_damage_max > 0:
		projectile_damage_min = maxi(0, int(round(float(projectile_damage_min) * GLOBAL_TOWER_DAMAGE_MUL)))
		projectile_damage_max = maxi(projectile_damage_min, int(round(float(projectile_damage_max) * GLOBAL_TOWER_DAMAGE_MUL)))
	if projectile_damage_vs_structure > 0:
		projectile_damage_vs_structure = maxi(0, int(round(float(projectile_damage_vs_structure) * GLOBAL_TOWER_DAMAGE_MUL)))
	fire_rate = maxf(0.04, fire_rate * GLOBAL_TOWER_ROF_MUL)


func note_purchase_cost(amount: int) -> void:
	_purchase_gold = maxi(0, amount)


func get_purchase_cost() -> int:
	return _purchase_gold


func receive_relay_buff(add_mul: float, duration_sec: float) -> void:
	_relay_bonus_mul = minf(0.28, _relay_bonus_mul + maxf(0.0, add_mul))
	_relay_bonus_until_msec = maxi(_relay_bonus_until_msec, Time.get_ticks_msec() + int(maxf(0.05, duration_sec) * 1000.0))


func _relay_mul_effective() -> float:
	if Time.get_ticks_msec() > _relay_bonus_until_msec:
		_relay_bonus_mul = 0.0
	return 1.0 + _relay_bonus_mul


func _apply_row_stats(r: Dictionary) -> void:
	var ts: float = _tile_px()
	var atk: String = str(r.get("attack", "homing"))
	if atk == "laser":
		fire_rate = 0.22
	else:
		fire_rate = maxf(0.05, float(r.get("fire_hz", 5.0)))
	range_px = maxf(64.0, float(r.get("range_tiles", 4.0)) * ts)
	projectile_damage_min = maxi(0, int(r.get("dmg_min", 1)))
	projectile_damage_max = maxi(projectile_damage_min, int(r.get("dmg_max", 1)))
	projectile_damage_vs_structure = maxi(0, int(r.get("struct", 8)))
	turret_turn_speed = maxf(2.0, float(r.get("turn", 14.0)))
	projectile_visual_scale = clampf(float(r.get("proj_scale", 0.4)), 0.08, 1.2)
	aim_laser_length_px = range_px
	_apply_range_ring_theme_from_balance()


func get_balance_id() -> String:
	return _balance_id


func get_display_name() -> String:
	return IsoTowerRuntime.display_name(_balance_id)


func get_range_tiles_for_ui() -> float:
	return range_px / maxf(0.001, _tile_px())


func has_gunner_upgrade_track() -> bool:
	return _balance_id.length() >= 2 and _balance_id.begins_with("T")


func _apply_range_ring_theme_from_balance() -> void:
	var r: Dictionary = IsoTowerRuntime.row(_balance_id)
	var p0: Color = r.get("primary", Color(0.45, 0.88, 0.98)) as Color
	var p1: Color = r.get("accent", Color(0.92, 0.32, 0.72)) as Color
	range_ring_color = Color(p0.r, p0.g, p0.b, 0.58)
	range_fill_color = Color(p1.r, p1.g, p1.b, 0.12)
	_update_range_ring()


func _apply_palette_from_balance_id() -> void:
	var r: Dictionary = IsoTowerRuntime.row(_balance_id)
	var p0: Color = r.get("primary", Color(0.22, 1.0, 1.0)) as Color
	var p1: Color = r.get("accent", Color(1.0, 0.2, 0.95)) as Color
	var p2: Color = p0.lerp(p1, 0.5)
	var h0: Color = r.get("hot", Color(1.2, 0.85, 0.35)) as Color
	var base: Node = get_node_or_null("GunnerBaseWireframe")
	if base:
		base.use_custom_palette = true
		base.pal_primary = p0
		base.pal_accent = p1
		base.pal_spine = p2
		base.pal_dim_a = IsoTowerRuntime.dim_color(p0)
		base.pal_dim_b = IsoTowerRuntime.dim_color(p1)
		base.pal_hot = h0
	var tur: Node = get_node_or_null("TurretPivot/GunnerTurretWireframe")
	if tur:
		tur.use_custom_palette = true
		tur.pal_primary = p0
		tur.pal_accent = p1
		tur.pal_spine = p2
		tur.pal_dim_a = IsoTowerRuntime.dim_color(p0)
		tur.pal_dim_b = IsoTowerRuntime.dim_color(p1)
		tur.pal_hot = h0
		tur.pal_orange = h0.lerp(Color(1, 0.4, 0.1), 0.35)
		tur.queue_redraw()
	if base:
		base.queue_redraw()
	_apply_range_ring_theme_from_balance()


func _apply_barrel_for_attack(attack: String) -> void:
	var tur: Node = get_node_or_null("TurretPivot/GunnerTurretWireframe")
	if tur == null or not ("barrel_profile" in tur):
		return
	match attack:
		"rail":
			tur.barrel_profile = 4
		"cryo":
			tur.barrel_profile = 5
		"flak":
			tur.barrel_profile = 6
		"pierce":
			tur.barrel_profile = 7
		"tesla", "relay", "laser":
			tur.barrel_profile = 2
		"mortar":
			tur.barrel_profile = 3
		"minigun":
			tur.barrel_profile = 1
		_:
			tur.barrel_profile = 0
	if tur.has_method("_refresh_process_for_profile"):
		tur._refresh_process_for_profile()


func _configure_attack_visuals(attack: String) -> void:
	if attack == "laser":
		show_aim_laser = true
		aim_laser_width = 7.0
		var r: Dictionary = IsoTowerRuntime.row(_balance_id)
		aim_laser_color = (r.get("hot", Color(1, 0.35, 0.45)) as Color)
		aim_laser_color.a = 0.78
		_apply_aim_laser_theme()
	else:
		show_aim_laser = false


func _deck_variant_for_balance(bid: String) -> int:
	match bid:
		"T1":
			return 0
		"T2":
			return 2
		"T3":
			return 4
		"T4":
			return 3
		"T5":
			return 2
		"T6":
			return 4
		"T7":
			return 4
		"T8":
			return 2
		"T9":
			return 1
		"T10":
			return 1
		_:
			return 0


func _apply_base_silhouette_for_attack(attack: String) -> void:
	var base: Node = get_node_or_null("GunnerBaseWireframe")
	if base == null or not ("deck_silhouette" in base):
		return
	var deck: int = 0
	match attack:
		"relay":
			deck = 1
		"tesla", "laser":
			deck = 2
		"cryo":
			deck = 3
		"flak":
			deck = 4
		_:
			deck = _deck_variant_for_balance(_balance_id)
	base.deck_silhouette = deck
	base.queue_redraw()


func _apply_turret_motion_style(attack: String) -> void:
	var tur: Node = get_node_or_null("TurretPivot/GunnerTurretWireframe")
	var base: Node = get_node_or_null("GunnerBaseWireframe")
	if tur != null and "idle_flicker" in tur:
		match attack:
			"laser", "relay":
				tur.idle_flicker = 0.02
			"tesla":
				tur.idle_flicker = 0.075
			"minigun":
				tur.idle_flicker = 0.055
			"flak", "mortar":
				tur.idle_flicker = 0.028
			"rail", "pierce":
				tur.idle_flicker = 0.018
			"cryo":
				tur.idle_flicker = 0.032
			_:
				tur.idle_flicker = 0.04
		if tur.has_method("_refresh_process_for_profile"):
			tur._refresh_process_for_profile()
	if base != null and "idle_flicker" in base:
		base.idle_flicker = 0.05 if attack == "cryo" else (0.028 if attack == "relay" else 0.04)
		base.queue_redraw()


func _tile_px() -> float:
	var scene: Node = get_tree().current_scene
	if scene:
		var gc: Node = scene.get_node_or_null("GridConfig")
		if gc and "tile_size" in gc:
			return float(gc.tile_size)
	return 64.0


func _apply_gunner_level(level: int) -> void:
	gunner_level = clampi(level, 1, 3)
	var ts: float = _tile_px()
	var turn_mult: float = 0.9 if gunner_level == 1 else (1.1 if gunner_level == 3 else 1.0)
	match gunner_level:
		1:
			fire_rate = 300.0 / 60.0
			range_px = 4.0 * ts
			projectile_damage_min = 2
			projectile_damage_max = 3
			projectile_damage_vs_structure = 8
		2:
			fire_rate = 1100.0 / 60.0
			range_px = 5.0 * ts
			projectile_damage_min = 3
			projectile_damage_max = 5
			projectile_damage_vs_structure = 12
		3:
			fire_rate = 1400.0 / 60.0
			range_px = 6.0 * ts
			projectile_damage_min = 4
			projectile_damage_max = 6
			projectile_damage_vs_structure = 16
	turret_turn_speed = BASE_GUNNER_TURN * turn_mult
	aim_laser_length_px = range_px
	_update_range_ring()
	_apply_palette_from_balance_id()


func get_gunner_level() -> int:
	return gunner_level


func get_gunner_upgrade_cost() -> int:
	if gunner_level >= 3:
		return 0
	if tower_kind == "basic_gunner":
		return 150 if gunner_level == 1 else 300
	var base: int = IsoTowerRuntime.base_cost_gold(_balance_id)
	if BalanceTable.is_loaded():
		var row: Dictionary = BalanceTable.get_tower(_balance_id)
		if not row.is_empty():
			base = maxi(1, int(row.get("base_cost", base)))
	if gunner_level == 1:
		return maxi(25, int(round(float(base) * 0.52)))
	return maxi(40, int(round(float(base) * 0.72)))


func try_upgrade_gunner() -> bool:
	if gunner_level >= 3:
		return false
	var cost: int = get_gunner_upgrade_cost()
	if cost <= 0:
		return false
	var econ: Node = null
	var scene: Node = get_tree().current_scene
	if scene:
		econ = scene.get_node_or_null("PlayerEconomy")
	if econ == null or not econ.has_method("spend"):
		return false
	if not econ.spend(cost):
		return false
	gunner_level = clampi(gunner_level + 1, 1, 3)
	_apply_stats_for_current_upgrade_level()
	return true


func get_targeting_mode() -> TargetingMode:
	return targeting_mode


func get_targeting_index() -> int:
	return int(targeting_mode)


func set_targeting_mode(mode: int) -> void:
	targeting_mode = clampi(mode, 0, 6) as TargetingMode


func set_selected(selected: bool) -> void:
	_selected = selected
	if _selection_ring:
		_selection_ring.visible = selected
		if selected:
			var r: Dictionary = IsoTowerRuntime.row(_balance_id)
			var ac: Color = r.get("accent", Color(0.35, 1.0, 0.92)) as Color
			_selection_ring.default_color = Color(ac.r, ac.g, ac.b, 0.94)
		else:
			_selection_ring.default_color = Color(0.35, 1.0, 0.92, 0.9)
	show_range_circle = selected
	show_range_fill = selected
	_update_range_ring()


func _setup_selection_ring() -> void:
	if get_node_or_null("SelectionRing") is Line2D:
		_selection_ring = get_node("SelectionRing") as Line2D
	else:
		var ln := Line2D.new()
		ln.name = "SelectionRing"
		add_child(ln)
		_selection_ring = ln
	_selection_ring.z_index = 8
	_selection_ring.width = 2.0
	_selection_ring.default_color = Color(0.35, 1.0, 0.92, 0.9)
	_selection_ring.joint_mode = Line2D.LINE_JOINT_ROUND
	_selection_ring.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_selection_ring.end_cap_mode = Line2D.LINE_CAP_ROUND
	_selection_ring.antialiased = true
	_selection_ring.visible = false
	_rebuild_selection_ring_points(22.0)


func _rebuild_selection_ring_points(radius_local: float) -> void:
	if _selection_ring == null:
		return
	var lr: float = radius_local / maxf(0.001, absf(scale.x))
	_selection_ring.points = _circle_line_points(lr, 28)


func _process(delta: float) -> void:
	var piv0: float = _aim_pivot.rotation
	var glob0: float = _aim_pivot.global_rotation
	var target: Node2D = _find_target()
	var desired_ang: float = _aim_pivot.rotation
	if target != null:
		desired_ang = _compute_desired_pivot_rotation(target, delta)
	_aim_turret(target, delta, desired_ang)
	var fired: bool = false
	var rof_mul: float = 1.0
	var econ: Node = get_tree().current_scene.get_node_or_null("PlayerEconomy") if get_tree() else null
	if econ and econ.has_method("get_tower_rof_multiplier"):
		rof_mul = maxf(0.15, float(econ.call("get_tower_rof_multiplier")))
	if econ and econ.has_method("is_tower_stunned") and bool(econ.call("is_tower_stunned")):
		rof_mul = 0.0
	var atk: String = IsoTowerRuntime.attack_kind(_balance_id)
	if atk == "cryo":
		fired = _cryo_fired_last_physics
	elif atk == "laser":
		_process_laser_beam(delta, target, rof_mul)
	elif atk == "relay":
		_process_relay_pulse(delta, rof_mul)
	else:
		_acc += delta * rof_mul * _relay_mul_effective()
		if _acc >= 1.0 / maxf(0.01, fire_rate):
			_acc = 0.0
			if target != null:
				_fire_at(target, atk)
				fired = true
	var piv1: float = _aim_pivot.rotation
	var glob1: float = _aim_pivot.global_rotation
	var want_rad: float = desired_ang if target != null else piv1
	var drot_deg: float = rad_to_deg(angle_difference(piv0, piv1))
	var dgrot_deg: float = rad_to_deg(angle_difference(glob0, glob1))
	var err_deg: float = rad_to_deg(angle_difference(piv1, want_rad)) if target != null else 0.0
	var mz: float = _debug_read_muzzle_boost()
	_debug_aim_frame(want_rad, piv0, piv1, glob0, glob1, drot_deg, dgrot_deg, err_deg, fired, mz)
	_update_aim_laser()
	_update_range_ring()


func _physics_process(delta: float) -> void:
	if IsoTowerRuntime.attack_kind(_balance_id) != "cryo":
		_cryo_fired_last_physics = false
		return
	var rof_mul: float = 1.0
	var scene: Node = get_tree().current_scene
	var econ: Node = scene.get_node_or_null("PlayerEconomy") if scene else null
	if econ and econ.has_method("get_tower_rof_multiplier"):
		rof_mul = maxf(0.15, float(econ.call("get_tower_rof_multiplier")))
	if econ and econ.has_method("is_tower_stunned") and bool(econ.call("is_tower_stunned")):
		rof_mul = 0.0
	_cryo_fired_last_physics = _process_cryo_freezing_air(delta, rof_mul)


func _setup_range_ring() -> void:
	if get_node_or_null("RangeFill") is Polygon2D:
		_range_fill = get_node("RangeFill") as Polygon2D
	else:
		var poly := Polygon2D.new()
		poly.name = "RangeFill"
		add_child(poly)
		move_child(poly, 0)
		_range_fill = poly
	_range_fill.z_index = -5
	_range_fill.color = range_fill_color

	if get_node_or_null("RangeRing") is Line2D:
		_range_ring = get_node("RangeRing") as Line2D
	else:
		var ln := Line2D.new()
		ln.name = "RangeRing"
		add_child(ln)
		move_child(ln, 1)
		_range_ring = ln
	_range_ring.z_index = -4
	_range_ring.joint_mode = Line2D.LINE_JOINT_ROUND
	_range_ring.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_range_ring.end_cap_mode = Line2D.LINE_CAP_ROUND
	_range_ring.antialiased = true
	_update_range_ring()


func _range_ring_local_radius() -> float:
	var s: float = absf(scale.x)
	if s < 0.001:
		s = 1.0
	return maxf(8.0, range_px) / s


func _circle_line_points(radius: float, segments: int) -> PackedVector2Array:
	var n: int = maxi(8, segments)
	var pts := PackedVector2Array()
	pts.resize(n + 1)
	for i in range(n + 1):
		var t: float = float(i) / float(n) * TAU
		pts[i] = Vector2(cos(t), sin(t)) * radius
	return pts


func _circle_polygon_local(center: Vector2, radius: float, segments: int) -> PackedVector2Array:
	var n: int = maxi(12, segments)
	var pts := PackedVector2Array()
	pts.resize(n)
	for i in range(n):
		var t: float = float(i) / float(n) * TAU
		pts[i] = center + Vector2(cos(t), sin(t)) * radius
	return pts


func _update_range_ring() -> void:
	var center_l: Vector2 = to_local(_range_origin_global())
	var lr: float = _range_ring_local_radius()
	var seg: int = maxi(8, range_ring_segments)

	if _range_fill != null:
		_range_fill.visible = show_range_circle and show_range_fill
		if show_range_circle and show_range_fill:
			_range_fill.color = range_fill_color
			_range_fill.polygon = _circle_polygon_local(center_l, lr, seg)

	if _range_ring == null:
		return
	_range_ring.visible = show_range_circle
	if not show_range_circle:
		return
	_range_ring.width = range_ring_width
	_range_ring.default_color = range_ring_color
	var raw: PackedVector2Array = _circle_line_points(lr, seg)
	var pts := PackedVector2Array()
	pts.resize(raw.size())
	for i in range(raw.size()):
		pts[i] = center_l + raw[i]
	_range_ring.points = pts


func _aim_laser_direction() -> Vector2:
	var n: Node = _gunner_wireframe_node()
	if n is Node2D:
		var t2: Node2D = n as Node2D
		var ax: Vector2 = t2.global_transform.x
		if ax.length_squared() > 1e-8:
			return ax.normalized()
	return Vector2.RIGHT.rotated(_aim_pivot.global_rotation)


func _update_aim_laser() -> void:
	if _aim_laser == null:
		return
	if not show_aim_laser:
		_aim_laser.visible = false
		return
	_aim_laser.visible = true
	var start_g: Vector2 = _muzzle_global()
	var dir: Vector2 = _aim_laser_direction()
	var end_g: Vector2 = start_g + dir * maxf(8.0, aim_laser_length_px)
	_aim_laser.points = PackedVector2Array([to_local(start_g), to_local(end_g)])


func _create_aim_debug_label() -> void:
	var existing: Node = get_node_or_null("AimDebugLabel")
	if existing is Label:
		_aim_debug_label = existing as Label
		_aim_debug_label.visible = debug_aim_overlay
		return
	var lb := Label.new()
	lb.name = "AimDebugLabel"
	lb.z_index = 120
	lb.position = Vector2(-132, -186)
	lb.add_theme_font_size_override("font_size", 10)
	lb.add_theme_color_override("font_color", Color(0.82, 1.0, 0.28))
	lb.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.92))
	lb.add_theme_constant_override("shadow_offset_x", 1)
	lb.add_theme_constant_override("shadow_offset_y", 1)
	lb.visible = debug_aim_overlay
	add_child(lb)
	_aim_debug_label = lb


func _debug_read_muzzle_boost() -> float:
	var gw: Node = _gunner_wireframe_node()
	if gw != null and gw.has_method("get_debug_muzzle_boost"):
		return float(gw.call("get_debug_muzzle_boost"))
	return -1.0


func _debug_aim_frame(want_rad: float, piv0: float, piv1: float, glob0: float, glob1: float, drot_deg: float, dgrot_deg: float, err_deg: float, fired: bool, muzzle_boost: float) -> void:
	if not debug_aim_overlay and not debug_aim_csv:
		return
	if debug_aim_overlay and _aim_debug_label:
		_aim_debug_label.text = "id:%d\npiv:%.1f→%.1f Δloc=%.3f°\nglb:%.1f→%.1f Δglb=%.3f°\nwant:%.1f err:%.2f\nfire:%s muzzle:%.2f" % [
			get_instance_id(),
			rad_to_deg(piv0), rad_to_deg(piv1), drot_deg,
			rad_to_deg(glob0), rad_to_deg(glob1), dgrot_deg,
			rad_to_deg(want_rad), err_deg,
			"Y" if fired else "_",
			muzzle_boost
		]
	if not debug_aim_csv:
		return
	var spike: bool = absf(drot_deg) > 0.02 or absf(dgrot_deg) > 0.02
	if not debug_aim_csv_all_frames and not fired and not spike:
		return
	var path: String = "user://iso_tower_aim_debug.csv"
	if not FileAccess.file_exists(path):
		var fw: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		if fw:
			fw.store_csv_line(PackedStringArray(["ticks_ms", "tower_id", "fired", "piv0_deg", "piv1_deg", "drot_deg", "g0_deg", "g1_deg", "dgrot_deg", "want_deg", "err_deg", "muzzle_boost"]))
			fw.close()
	var f: FileAccess = FileAccess.open(path, FileAccess.READ_WRITE)
	if f == null:
		return
	f.seek_end()
	f.store_csv_line(PackedStringArray([
		str(Time.get_ticks_msec()),
		str(get_instance_id()),
		"1" if fired else "0",
		"%.4f" % rad_to_deg(piv0),
		"%.4f" % rad_to_deg(piv1),
		"%.5f" % drot_deg,
		"%.4f" % rad_to_deg(glob0),
		"%.4f" % rad_to_deg(glob1),
		"%.5f" % dgrot_deg,
		"%.4f" % rad_to_deg(want_rad),
		"%.4f" % err_deg,
		"%.4f" % muzzle_boost
	]))
	f.close()
	if fired and (absf(drot_deg) > 0.2 or absf(dgrot_deg) > 0.2):
		print("IsoTower[%d] FIRE frame: drot=%.3f° dgrot=%.3f° muzzle_boost=%.2f (open F11 CSV or Output)" % [get_instance_id(), drot_deg, dgrot_deg, muzzle_boost])


func _pivot_rotation_toward_world_point(world_pt: Vector2) -> float:
	var hub_g: Vector2 = _aim_pivot.global_position
	var to_pt: Vector2 = world_pt - hub_g
	if to_pt.length_squared() < 1e-10:
		return _aim_pivot.rotation
	return to_pt.angle() - global_rotation


func _lead_aim_point(target: Node2D, delta: float) -> Vector2:
	var p: Vector2 = target.global_position
	var v: Vector2 = Vector2.ZERO
	if target.has_method("get_path_velocity_world"):
		v = target.call("get_path_velocity_world") as Vector2
	else:
		v = _infer_target_velocity_fallback(target, delta)
	return p + v * maxf(0.0, turret_lead_seconds)


## Flak fuse-time intercept: where the target’s head should be after [param fuse_sec] on its path. Pass the same seconds the shell will use for wall-clock detonation (after fuse jitter).
func _flak_intercept_aim_point(target: Node2D, fuse_sec: float) -> Vector2:
	if target.has_method("get_predicted_head_world"):
		return target.call("get_predicted_head_world", fuse_sec) as Vector2
	var p: Vector2 = target.global_position
	var v: Vector2 = Vector2.ZERO
	if target.has_method("get_path_velocity_world"):
		v = target.call("get_path_velocity_world") as Vector2
	return p + v * maxf(0.0, fuse_sec)


func _infer_target_velocity_fallback(target: Node2D, delta: float) -> Vector2:
	if delta < 1e-8:
		return Vector2.ZERO
	var id: int = target.get_instance_id()
	var p: Vector2 = target.global_position
	if id != _velocity_track_id:
		_velocity_track_id = id
		_velocity_track_prev = p
		return Vector2.ZERO
	var v: Vector2 = (p - _velocity_track_prev) / delta
	_velocity_track_prev = p
	return v


## Desired pivot rotation this frame (lead + close-range bearing filter). Call once per frame.
func _compute_desired_pivot_rotation(target: Node2D, delta: float) -> float:
	var aim_pt: Vector2 = _lead_aim_point(target, delta)
	var raw_ang: float = _pivot_rotation_toward_world_point(aim_pt)
	var hub_g: Vector2 = _aim_pivot.global_position
	var dist: float = hub_g.distance_to(target.global_position)
	var d: float = clampf(delta, 0.00001, maxf(0.00002, turret_aim_delta_clamp_sec))
	if dist < turret_close_range_px and turret_close_bearing_smooth_hz > 0.01:
		var tid: int = target.get_instance_id()
		if tid != _filt_bearing_target_id:
			_filt_bearing_target_id = tid
			_filt_bearing = raw_ang
		else:
			var k: float = 1.0 - exp(-turret_close_bearing_smooth_hz * d)
			_filt_bearing = lerp_angle(_filt_bearing, raw_ang, k)
		return _filt_bearing
	_filt_bearing_target_id = 0
	return raw_ang


func _aim_turret(target: Node2D, delta: float, desired_pivot_rotation: float) -> void:
	if _aim_pivot == null:
		return
	if target == null:
		if _has_fired:
			_aim_pivot.rotation = _last_shot_bearing
		return
	var ang: float = desired_pivot_rotation
	var turn: float = turret_turn_speed
	var d: float = clampf(delta, 0.00001, maxf(0.00002, turret_aim_delta_clamp_sec))
	var w: float = 1.0 - exp(-turn * d)
	if turret_max_blend_per_frame < 0.999:
		w = minf(w, turret_max_blend_per_frame)
	var cur: float = _aim_pivot.rotation
	var nxt: float = lerp_angle(cur, ang, w)
	if turret_max_slew_deg_per_sec > 0.0:
		var max_step: float = deg_to_rad(turret_max_slew_deg_per_sec) * delta
		var step: float = angle_difference(cur, nxt)
		nxt = cur + clampf(step, -max_step, max_step)
	_aim_pivot.rotation = nxt


func _range_origin_global() -> Vector2:
	## Cryo uses tower root so the chill disk matches the omni field (muzzle offset was shrinking coverage vs the range ring).
	if IsoTowerRuntime.attack_kind(_balance_id) == "cryo":
		return global_position
	## Same point projectiles spawn from; avoids tower-foot vs muzzle distance mismatch.
	return _muzzle_global()


func _enemies_in_range() -> Array:
	var out: Array = []
	var origin: Vector2 = _range_origin_global()
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy: Node2D = node as Node2D
		if enemy == null or not is_instance_valid(enemy):
			continue
		var d: float = enemy.global_position.distance_to(origin)
		if d <= range_px:
			out.append(enemy)
	return out


func _path_progress(e: Object) -> float:
	if e.has_method("get_path_progress"):
		return float(e.call("get_path_progress"))
	if "distance_travelled" in e:
		return float(e.distance_travelled)
	return 0.0


func _target_path_deck(e: Node2D) -> int:
	if e and e.has_method("get_path_bridge_deck"):
		return int(e.call("get_path_bridge_deck"))
	return 0


func _current_health(e: Object) -> int:
	if "health" in e:
		return int(e.health)
	return 0


func _max_health_stat(e: Object) -> int:
	if "max_health" in e:
		return int(e.max_health)
	return _current_health(e)


func _find_target() -> Node2D:
	var in_range: Array = _enemies_in_range()
	if in_range.is_empty():
		return null
	match targeting_mode:
		TargetingMode.FIRST:
			return _pick_by_path_progress(in_range, true)
		TargetingMode.LAST:
			return _pick_by_path_progress(in_range, false)
		TargetingMode.STRONGEST:
			return _pick_by_max_hp(in_range)
		TargetingMode.WEAKEST:
			return _pick_by_min_hp(in_range)
		TargetingMode.BOSS:
			return _pick_boss_or_fallback(in_range)
		TargetingMode.RANDOM:
			return _pick_random_max_deck(in_range)
		TargetingMode.NEAREST:
			return _pick_nearest_in_array(in_range)
	return null


func _pick_nearest_in_array(enemies: Array) -> Node2D:
	var best: Node2D = null
	var best_d2: float = 1e30
	var best_deck: int = -999
	var here: Vector2 = _range_origin_global()
	for e in enemies:
		var n: Node2D = e as Node2D
		if n == null:
			continue
		var d2: float = n.global_position.distance_squared_to(here)
		var dk: int = _target_path_deck(n)
		if best == null or dk > best_deck or (dk == best_deck and d2 < best_d2):
			best_d2 = d2
			best_deck = dk
			best = n
	return best


func _pick_by_path_progress(enemies: Array, prefer_max: bool) -> Node2D:
	var best: Node2D = null
	var best_p: float = 0.0
	var best_deck: int = -999
	for e in enemies:
		var n: Node2D = e as Node2D
		if n == null:
			continue
		var p: float = _path_progress(n)
		var dk: int = _target_path_deck(n)
		if best == null:
			best = n
			best_p = p
			best_deck = dk
			continue
		if dk > best_deck:
			best = n
			best_p = p
			best_deck = dk
			continue
		if dk < best_deck:
			continue
		if prefer_max and p > best_p:
			best = n
			best_p = p
		elif not prefer_max and p < best_p:
			best = n
			best_p = p
	return best


func _pick_by_max_hp(enemies: Array) -> Node2D:
	var best: Node2D = null
	var best_hp: int = -1
	var best_deck: int = -999
	for e in enemies:
		var n: Node2D = e as Node2D
		if n == null:
			continue
		var mh: int = _max_health_stat(n)
		var dk: int = _target_path_deck(n)
		if best == null or dk > best_deck or (dk == best_deck and mh > best_hp):
			best_hp = mh
			best_deck = dk
			best = n
	return best


func _pick_by_min_hp(enemies: Array) -> Node2D:
	var best: Node2D = null
	var best_hp: int = 2147483647
	var best_deck: int = -999
	for e in enemies:
		var n: Node2D = e as Node2D
		if n == null:
			continue
		var h: int = _current_health(n)
		var dk: int = _target_path_deck(n)
		if best == null or dk > best_deck or (dk == best_deck and h < best_hp):
			best_hp = h
			best_deck = dk
			best = n
	return best


func _pick_random_max_deck(enemies: Array) -> Node2D:
	var mx: int = -999
	for e in enemies:
		var n: Node2D = e as Node2D
		if n != null:
			mx = maxi(mx, _target_path_deck(n))
	var tier: Array = []
	for e in enemies:
		var n2: Node2D = e as Node2D
		if n2 != null and _target_path_deck(n2) == mx:
			tier.append(n2)
	if tier.is_empty():
		return null
	return tier[randi() % tier.size()] as Node2D


func _pick_boss_or_fallback(enemies: Array) -> Node2D:
	var bosses: Array = []
	for e in enemies:
		var n: Node2D = e as Node2D
		if n != null and n.is_in_group("boss"):
			bosses.append(n)
	if bosses.is_empty():
		return _pick_by_path_progress(enemies, true)
	return _pick_by_path_progress(bosses, true)


func _gunner_wireframe_node() -> Node:
	var pivot: Node = get_node_or_null("TurretPivot")
	if pivot != null:
		var turret: Node = pivot.get_node_or_null("GunnerTurretWireframe")
		if turret != null:
			return turret
		return pivot.get_node_or_null("GunnerWireframe")
	return get_node_or_null("GunnerWireframe")


func _muzzle_global() -> Vector2:
	var turret: Node = _gunner_wireframe_node()
	if turret is Node2D:
		var n2: Node2D = turret as Node2D
		if n2.has_method("get_muzzle_global_position"):
			return n2.call("get_muzzle_global_position") as Vector2
		return n2.to_global(Vector2(34, -0.3))
	return global_position


func _process_laser_beam(delta: float, target: Node2D, rof_mul: float) -> void:
	if target == null or not is_instance_valid(target):
		_laser_acc = 0.0
		_laser_ramp = maxf(0.0, _laser_ramp - delta * 0.55)
		_laser_lock_id = 0
		return
	var origin: Vector2 = _range_origin_global()
	if target.global_position.distance_squared_to(origin) > range_px * range_px * 1.04:
		_laser_lock_id = 0
		return
	var tid: int = target.get_instance_id()
	if tid != _laser_lock_id:
		_laser_lock_id = tid
		_laser_ramp = 0.12
		_laser_acc = 0.0
	_last_shot_bearing = _aim_pivot.rotation
	_has_fired = true
	_laser_acc += delta * rof_mul * _relay_mul_effective()
	var tick: float = 0.082 / GLOBAL_TOWER_ROF_MUL
	while _laser_acc >= tick:
		_laser_acc -= tick
		_laser_ramp = minf(1.0, _laser_ramp + 0.06)
		var dmg_base: int = maxi(1, int(round(lerpf(2.0, 12.0, _laser_ramp) * _upgrade_effect_mul * GLOBAL_TOWER_DAMAGE_MUL)))
		if randf() > _tracking_hit_chance(target, "laser"):
			continue
		var dmg: int = _effective_enemy_damage_for_attack(target, dmg_base, "laser")
		if target.has_method("take_damage"):
			var pl: Variant = target.global_position
			if target.has_method("build_damage_hit_info"):
				pl = target.call("build_damage_hit_info", target.global_position)
			target.call("take_damage", dmg, pl)
	var gw: Node = _gunner_wireframe_node()
	if gw and gw.has_method("pulse_muzzle") and int(Time.get_ticks_msec() / 260) % 5 == 0:
		gw.call("pulse_muzzle")


## Cryo projector: no projectile — continuous freezing air in [member range_px] from [method _range_origin_global].
## [param slow_factor] passed to worms is a **path speed multiplier** (lower = slower). Dilution is capped so crowds still feel a strong chill.
func _process_cryo_freezing_air(delta: float, rof_mul: float) -> bool:
	if rof_mul <= 0.0001:
		_sync_cryo_field_aura(false)
		return false
	var pool: Array = _enemies_in_range()
	if pool.is_empty():
		_cryo_air_muzzle_acc = 0.0
		_sync_cryo_field_aura(false)
		return false
	var n: int = pool.size()
	var dilute: float = maxf(0.42, 1.0 - 0.012 * float(n))
	var peak_slow: float = clampf(0.52 - 0.04 * float(gunner_level - 1), 0.32, 0.62)
	var slow_factor: float = clampf(1.0 - (1.0 - peak_slow) * dilute, 0.12, 1.0)
	for i in range(n):
		var en: Node2D = pool[i] as Node2D
		if en == null or not is_instance_valid(en):
			continue
		if en.has_method("cryo_field_apply"):
			en.call("cryo_field_apply", slow_factor)
	_sync_cryo_field_aura(true)
	_cryo_air_muzzle_acc += delta
	if _cryo_air_muzzle_acc >= 0.32:
		_cryo_air_muzzle_acc = 0.0
		var gw: Node = _gunner_wireframe_node()
		if gw and gw.has_method("pulse_muzzle"):
			gw.call("pulse_muzzle")
	_last_shot_bearing = _aim_pivot.rotation
	_has_fired = true
	return true


func _ensure_cryo_field_aura() -> void:
	if get_node_or_null("CryoFieldAura") != null:
		return
	var poly := Polygon2D.new()
	poly.name = "CryoFieldAura"
	poly.z_index = -6
	poly.visible = false
	poly.color = Color(0.2, 0.82, 1.0, 0.1)
	add_child(poly)
	move_child(poly, 0)


func _sync_cryo_field_aura(active: bool) -> void:
	var poly: Polygon2D = get_node_or_null("CryoFieldAura") as Polygon2D
	if poly == null:
		return
	poly.visible = active
	if not active:
		return
	var rr: float = _range_ring_local_radius() * CRYO_FIELD_AURA_RADIUS_MUL
	poly.polygon = _circle_polygon_local(Vector2.ZERO, rr, 58)
	var pulse_a: float = 0.07 + 0.09 * (0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.0045))
	poly.color = Color(0.18, 0.78, 1.0, pulse_a)


func _process_relay_pulse(delta: float, rof_mul: float) -> void:
	_relay_pulse_acc += delta * rof_mul
	var hz: float = maxf(0.12, fire_rate)
	if _relay_pulse_acc < 1.0 / hz:
		return
	_relay_pulse_acc = 0.0
	for t in get_tree().get_nodes_in_group("towers"):
		if t == self:
			continue
		if t is Node2D and is_instance_valid(t):
			var n2: Node2D = t as Node2D
			if n2.global_position.distance_to(global_position) <= range_px * 0.96 and t.has_method("receive_relay_buff"):
				t.call("receive_relay_buff", 0.09 * _upgrade_effect_mul, 2.35)
	var gw: Node = _gunner_wireframe_node()
	if gw and gw.has_method("pulse_muzzle"):
		gw.call("pulse_muzzle")


func _fire_at(target: Node2D, atk: String) -> void:
	var hit_chance: float = _tracking_hit_chance(target, atk)
	if randf() > hit_chance:
		if debug_counter_combat_log:
			print("Tower[%s] miss vs %s (%s): tracking %.2f" % [_balance_id, target.name, atk, hit_chance])
		return
	if atk in ["homing", "minigun", "tesla"] and target.has_method("get_projectile_evade_chance"):
		var ev: float = float(target.call("get_projectile_evade_chance", aim_assist_tracking))
		if target.has_method("targeting_evasion_for_attack"):
			ev += float(target.call("targeting_evasion_for_attack", atk))
		if randf() < clampf(ev, 0.0, 0.95):
			return
	if atk in ["rail", "flak", "mortar", "pierce"] and target.has_method("get_projectile_evade_chance"):
		var ev2: float = float(target.call("get_projectile_evade_chance", aim_assist_tracking))
		if target.has_method("targeting_evasion_for_attack"):
			ev2 += float(target.call("targeting_evasion_for_attack", atk))
		if randf() < clampf(ev2 * 0.65, 0.0, 0.85):
			return
	_last_shot_bearing = _aim_pivot.rotation
	_has_fired = true
	var gw: Node = _gunner_wireframe_node()
	if gw and gw.has_method("pulse_muzzle"):
		gw.call("pulse_muzzle")
	var shots: Node = get_node_or_null("../../Projectiles")
	if shots == null:
		return
	var muzzle: Vector2 = _muzzle_global()
	var lo: int = mini(projectile_damage_min, projectile_damage_max)
	var hi: int = maxi(projectile_damage_min, projectile_damage_max)
	var roll: int = randi_range(lo, hi)
	var roll_eff: int = _effective_enemy_damage_for_attack(target, roll, atk)
	var row: Dictionary = IsoTowerRuntime.row(_balance_id)
	var proj_tint: Color = IsoTowerRuntime.projectile_tint_for_balance(_balance_id)
	match atk:
		"rail":
			var pr: PackedScene = IsoTowerRuntime.projectile_scene_for("rail")
			if pr == null:
				return
			var bolt: Node2D = pr.instantiate() as Node2D
			if bolt == null:
				return
			shots.add_child(bolt)
			bolt.global_position = muzzle
			if bolt is CanvasItem:
				(bolt as CanvasItem).modulate = proj_tint
			var aim: Vector2 = _lead_aim_point(target, 0.05)
			var dir: Vector2 = (aim - muzzle).normalized()
			bolt.rotation = dir.angle()
			if bolt.has_method("setup"):
				bolt.call("setup", dir, roll_eff, projectile_damage_vs_structure, float(row.get("proj_speed", 2200.0)))
		"flak":
			var pf: PackedScene = IsoTowerRuntime.projectile_scene_for("flak")
			if pf == null:
				return
			var shell: Node2D = pf.instantiate() as Node2D
			if shell == null:
				return
			shots.add_child(shell)
			if shell is CanvasItem:
				(shell as CanvasItem).modulate = proj_tint
			if shell.has_method("setup"):
				var fuse_lo: float = 2.0
				var fuse_hi: float = 2.5
				if target.has_method("get_flak_fuse_sec_range"):
					var fr: Variant = target.call("get_flak_fuse_sec_range")
					if fr is Vector2:
						var frv: Vector2 = fr as Vector2
						fuse_lo = frv.x
						fuse_hi = frv.y
				var fuse_base: float = randf_range(fuse_lo, fuse_hi)
				var fuse_flight: float = clampf(
					fuse_base + randf_range(-0.5, 0.5), 1.35, 3.5
				)
				# Intercept must use the same horizon as detonation time; using a different
				# nominal fuse vs wall-clock fuse made fast path followers routinely outrun the burst.
				var intercept: Vector2 = _flak_intercept_aim_point(target, fuse_flight)
				shell.call("setup", muzzle, intercept, roll_eff, projectile_damage_vs_structure, fuse_flight)
		"mortar":
			var pm: PackedScene = IsoTowerRuntime.projectile_scene_for("mortar")
			if pm == null:
				return
			var mor: Node2D = pm.instantiate() as Node2D
			if mor == null:
				return
			shots.add_child(mor)
			if mor is CanvasItem:
				(mor as CanvasItem).modulate = proj_tint
			var land: Vector2 = _lead_aim_point(target, 0.08) + Vector2(randf_range(-10.0, 10.0), randf_range(-8.0, 8.0))
			if mor.has_method("setup"):
				mor.call("setup", muzzle, land, roll_eff, projectile_damage_vs_structure)
		"pierce":
			var pp: PackedScene = IsoTowerRuntime.projectile_scene_for("pierce")
			if pp == null:
				return
			var pc: Node2D = pp.instantiate() as Node2D
			if pc == null:
				return
			shots.add_child(pc)
			pc.global_position = muzzle
			if pc is CanvasItem:
				(pc as CanvasItem).modulate = proj_tint
			var dir2: Vector2 = (_lead_aim_point(target, 0.05) - muzzle).normalized()
			pc.rotation = dir2.angle()
			if pc.has_method("setup"):
				pc.call("setup", dir2, roll_eff, projectile_damage_vs_structure, float(row.get("proj_speed", 1800.0)))
		"tesla":
			_fire_tesla_bundle(shots, target, roll, muzzle)
		"homing", "minigun":
			var dual_barrels: bool = tower_kind == "basic_gunner" and gunner_level == 3
			if dual_barrels:
				var d1: int = roll_eff / 2 + roll_eff % 2
				var d2: int = roll_eff / 2
				_spawn_iso_projectile(shots, target, d1, muzzle, atk, -1.0)
				var side: Vector2 = Vector2.RIGHT.rotated(_aim_pivot.global_rotation + PI * 0.5) * 5.0
				_spawn_iso_projectile(shots, target, d2, muzzle + side, atk, -1.0)
			else:
				var spd: float = -1.0
				if atk == "minigun":
					spd = float(row.get("proj_speed", 560.0))
				_spawn_iso_projectile(shots, target, roll_eff, muzzle, atk, spd)
		_:
			_spawn_iso_projectile(shots, target, roll_eff, muzzle, "homing", -1.0)


func _tracking_hit_chance(target: Node2D, attack_kind: String) -> float:
	if target == null or not is_instance_valid(target):
		return 0.0
	var attack: String = attack_kind.strip_edges().to_lower()
	var hub: Vector2 = _range_origin_global()
	var dist: float = maxf(1.0, hub.distance_to(target.global_position))
	var v: Vector2 = Vector2.ZERO
	if target.has_method("get_path_velocity_world"):
		v = target.call("get_path_velocity_world") as Vector2
	var speed: float = v.length()
	var angular_load: float = speed / dist
	var cap: float = turret_turn_speed
	match attack:
		"rail":
			cap *= 0.5
		"laser":
			cap *= 0.62
		"pierce":
			cap *= 0.72
		"minigun":
			cap *= 0.85
		"mortar", "flak":
			cap *= 1.05
		_:
			pass
	var ratio: float = angular_load / maxf(0.001, cap)
	var chance: float = clampf(1.0 - ratio * 0.72, 0.2, 1.0)
	if target.has_method("targeting_evasion_for_attack"):
		chance -= float(target.call("targeting_evasion_for_attack", attack))
	return clampf(chance, 0.06, 1.0)


func _effective_enemy_damage_for_attack(target: Node2D, base_damage: int, attack_kind: String) -> int:
	var dmg: int = maxi(1, base_damage)
	if target != null and is_instance_valid(target) and target.has_method("incoming_damage_multiplier_for_attack"):
		var mul: float = float(target.call("incoming_damage_multiplier_for_attack", attack_kind))
		dmg = maxi(1, int(round(float(dmg) * mul)))
		if debug_counter_combat_log:
			print("Tower[%s] %s damage %d -> %d (x%.2f) vs %s" % [_balance_id, attack_kind, base_damage, dmg, mul, target.name])
	return dmg


func _fire_tesla_bundle(shots: Node, primary: Node2D, roll: int, muzzle: Vector2) -> void:
	var picks: Array[Node2D] = []
	var origin: Vector2 = muzzle
	var pool: Array = _enemies_in_range()
	pool.sort_custom(func(a: Variant, b: Variant) -> bool:
		var na: Node2D = a as Node2D
		var nb: Node2D = b as Node2D
		if na == null or nb == null:
			return false
		return origin.distance_squared_to(na.global_position) < origin.distance_squared_to(nb.global_position)
	)
	for n in pool:
		var e2: Node2D = n as Node2D
		if e2 == null:
			continue
		if picks.has(e2):
			continue
		picks.append(e2)
		if picks.size() >= 3:
			break
	if picks.is_empty():
		return
	var nch: int = picks.size()
	var share: int = maxi(1, roll / nch)
	var rem: int = roll - share * (nch - 1)
	for i in range(nch):
		var dmg_raw: int = rem if i == nch - 1 else share
		var dmg: int = _effective_enemy_damage_for_attack(picks[i], dmg_raw, "tesla")
		_spawn_iso_projectile(shots, picks[i], dmg, muzzle, "tesla", -1.0)
		_spawn_tesla_arc_segment(shots.get_parent(), muzzle, picks[i].global_position)


func _spawn_tesla_arc_segment(parent_world: Node2D, from_g: Vector2, to_g: Vector2) -> void:
	if parent_world == null:
		return
	var ln: Line2D = Line2D.new()
	ln.width = 2.85
	var r: Dictionary = IsoTowerRuntime.row(_balance_id)
	var c0: Color = (r.get("accent", Color(0.85, 0.45, 1.0)) as Color)
	ln.default_color = Color(c0.r, c0.g, c0.b, 0.94)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	ln.material = mat
	parent_world.add_child(ln)
	ln.z_index = 62
	ln.global_position = Vector2.ZERO
	var full: Vector2 = to_g - from_g
	var dist: float = full.length()
	var nseg: int = clampi(int(dist / 42.0), 3, 9)
	var perp: Vector2 = Vector2(-full.y, full.x).normalized() * minf(22.0, dist * 0.14)
	var pts := PackedVector2Array()
	pts.append(parent_world.to_local(from_g))
	var seed: int = hash(from_g) ^ hash(to_g) ^ get_instance_id()
	for i in range(1, nseg):
		var t: float = float(i) / float(nseg)
		var base: Vector2 = from_g.lerp(to_g, t)
		var jig: float = 1.0 if ((i + seed) % 2) == 0 else -1.0
		var wobble: float = sin(t * PI * 4.2 + float(seed) * 0.01) * 6.0
		base += perp * jig * (0.35 + 0.25 * sin(t * TAU)) + Vector2(wobble * 0.08, wobble * 0.05)
		pts.append(parent_world.to_local(base))
	pts.append(parent_world.to_local(to_g))
	ln.points = pts
	var tw: Tween = parent_world.create_tween()
	tw.tween_property(ln, "modulate:a", 0.0, 0.16)
	tw.tween_callback(ln.queue_free)


func _spawn_iso_projectile(shots: Node, target: Node2D, damage_amt: int, spawn_pos: Vector2, atk: String, move_speed_override: float) -> void:
	var scene: PackedScene = projectile_scene
	if scene == null:
		scene = IsoTowerRuntime.projectile_scene_for("homing")
	if scene == null:
		return
	var p: Node2D = scene.instantiate() as Node2D
	if p == null:
		return
	shots.add_child(p)
	p.global_position = spawn_pos
	var tint: Color = IsoTowerRuntime.projectile_tint_for_balance(_balance_id)
	if p is CanvasItem:
		(p as CanvasItem).modulate = tint
	var ps: float = projectile_visual_scale
	var spr_n: Node = p.get_node_or_null("Sprite2D")
	if spr_n is Node2D:
		var s2: Node2D = spr_n as Node2D
		s2.scale = Vector2(ps, ps)
	var to_tgt: Vector2 = target.global_position - spawn_pos
	if to_tgt.length_squared() > 0.0001:
		p.rotation = to_tgt.angle()
	if p.has_method("setup"):
		if move_speed_override > 10.0:
			p.call("setup", target, damage_amt, projectile_damage_vs_structure, move_speed_override, atk)
		else:
			p.call("setup", target, damage_amt, projectile_damage_vs_structure, -1.0, atk)
