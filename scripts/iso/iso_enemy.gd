extends Area2D
## PathFollow2D child: worm-style HP, body length ∝ HP, trail sampled backward along [Path2D] curve (iso layout).

signal reached_end
signal died

const HIT_FX := preload("res://scenes/effects/WormHitSpark.tscn")
const DEATH_FX := preload("res://scenes/effects/WormDeathExplosion.tscn")
const WORM_TRAIL_SHADER: Shader = preload("res://shaders/worm_trail.gdshader")
const ISO_FOLLOW_SCENE_PATH := "res://scenes/iso/IsoEnemy.tscn"
const WAVE_HP_COMPOUND: float = 0.03
const CHROME_RAT_SCALE_MUL: float = 0.64

@export var speed: float = 64.0
@export var base_max_health: int = 120
@export var wave_hp_compound_per_wave: float = 0.035
## Per-wave path speed multiplier [code](1 + this) ^ wave_index[/code]; keep small so late waves stay readable.
@export var wave_speed_compound_per_wave: float = 0.006
@export var body_width: float = 14.0
@export var max_body_length: float = 0.0
@export var min_body_length: float = 0.0
@export var min_point_spacing: float = 2.2
@export_range(0.85, 1.5, 0.02) var head_visual_scale: float = 1.08
@export_range(0.0, 40.0, 0.5) var head_sprite_back_offset: float = 11.0
@export var length_smooth_speed: float = 11.0
@export var death_shrink_speed_scale: float = 2.8
@export var death_despawn_below_length: float = 10.0
@export var exit_damage_per_length: float = 0.12
@export var head_dark_color: Color = Color(0.2, 0.07, 0.02, 1.0)
@export var tail_light_color: Color = Color(1.0, 0.9, 0.35, 1.0)
@export var glow_color: Color = Color(1.0, 0.58, 0.1, 0.48)
@export var glow_outer_color: Color = Color(0.58, 0.28, 0.04, 0.34)
@export var head_death_degrade_duration: float = 0.45
@export var head_death_wobble_deg: float = 22.0
@export var head_death_shrink_to: float = 0.3
@export_range(0.0, 0.05, 0.0005) var silhouette_uv_displace: float = 0.008
@export var body_shimmer_enabled: bool = false
@export var enable_style_overlays: bool = true
@export_range(0.0, 2.5, 0.05) var body_flow_speed: float = 0.9
@export_range(0.0, 0.35, 0.01) var body_noise_strength: float = 0.12
@export_range(0.02, 0.5, 0.01) var hit_flash_decay_sec: float = 0.14
@export_range(0.0, 6.0, 0.1) var shape_deform_strength: float = 2.1
@export_range(0.0, 8.0, 0.1) var shape_motion_speed: float = 2.2
@export_range(0.25, 3.0, 0.05) var hit_zone_head_damage_mul: float = 1.0
@export_range(0.25, 3.0, 0.05) var hit_zone_body_damage_mul: float = 1.0
@export_range(0.25, 3.0, 0.05) var hit_zone_tail_damage_mul: float = 1.0
@export_range(0.0, 24.0, 0.25) var body_damage_wobble_per_hit: float = 4.5
@export_range(0.0, 40.0, 0.5) var body_damage_wobble_max: float = 14.0
@export_range(0.5, 30.0, 0.25) var body_damage_wobble_decay: float = 7.0

var max_health: int = 120
var health: int = 120
var _spawn_wave_index: int = 0
var _wave_speed_mul_cached: float = 1.0
var _balance_path_speed: float = 64.0
## Cryo / external slows: multiplies path progress speed; 1 = normal.
var _path_slow_mul: float = 1.0
var _path_slow_time: float = 0.0
## Cryo “freezing air” zone: towers set [member _cryo_pending_field] each frame; path speed uses min with [member _path_slow_mul]. Decay only after leaving all zones.
var _cryo_pending_field: float = 1.0
var _cryo_was_inside_field: bool = false
var _cryo_inside_snap: float = 1.0
var _cryo_exit_timer: float = 0.0
var _cryo_exit_start_snap: float = 1.0
var _cryo_speed_mul_cached: float = 1.0
const _CRYO_FIELD_INSIDE_EPS: float = 0.001
const _CRYO_FIELD_EXIT_DECAY_SEC: float = 2.85

var _finished: bool = false
var _dying: bool = false
var _kill_signal_emitted: bool = false
var _body_length_visual: float = 0.0
var _death_degrade_elapsed: float = 0.0
var _head_rot_offset: float = 0.0
var _head_pos_offset: Vector2 = Vector2.ZERO
var _pa: PlasmaArchetypeState = PlasmaArchetypeState.new()
var _stage_level_cached: int = 1
var _wave_editor_spawn: Dictionary = {}
var _base_body_width: float = 0.0
var _balance_kill_reward: int = 0
var _use_balance_kill_reward: bool = false
var _body_points_cache: PackedVector2Array = PackedVector2Array()
var _body_damage_wobble: float = 0.0
var _accent_line: Line2D
var _rib_line: Line2D
var _hit_flash: float = 0.0
var _hit_flash_zone: String = EnemyWormHitUtil.ZONE_BODY
var _hit_flash_timer: float = 0.0
var _arch_cached: String = "basic"
var _is_boss_cached: bool = false
var _trait_ids: Array[String] = []
var _enemy_id_cached: String = "S1"
var _iso_follow_scene_cache: PackedScene = null
## S1 (Chrome Rat): preferred lateral bias (px) from path center; [method _apply_s1_gang_lateral_offset_on_path] adds smooth wander on top.
var _s1_lateral_path_offset_px: float = 0.0
## Smoothed world-space lateral (px) — lerped each physics frame toward a time-based target.
var _s1_lateral_wander_smoothed: float = 0.0
## Per-rat phases and time offset so motion doesn’t look phase-locked.
var _s1_natural_t0: float = 0.0
var _s1_natural_ph1: float = 0.0
var _s1_natural_ph2: float = 0.0
var _s1_natural_ph3: float = 0.0
## Slight per-rat speed on the wobble frequencies (breaks “metronome” swarms).
var _s1_natural_freq_mul: float = 1.0
## When non-null, parent is [IsoParadeMover] (steering) instead of [PathFollow2D].
var _parade_mover: Node2D = null
## Max |offset| in world pixels — must stay **inside** the painted road/curb (20% of tile was ~±26px; too wide for the lane art).
const _S1_GANG_LATERAL_MAX_PX: float = 5.0

@onready var body_line: Line2D = get_node_or_null("BodyLine") as Line2D
@onready var body_glow: Line2D = get_node_or_null("BodyGlow") as Line2D
@onready var body_glow_outer: Line2D = get_node_or_null("BodyGlowOuter") as Line2D
@onready var _head_sprite: Sprite2D = get_node_or_null("HeadSprite") as Sprite2D


func _ready() -> void:
	## Keep only a tiny visibility safety floor; preserve authored small enemy sizes.
	if absf(scale.x) < 0.08 or absf(scale.y) < 0.08:
		scale = Vector2(0.12, 0.12)
	_balance_path_speed = speed
	_wave_speed_mul_cached = 1.0
	max_health = maxi(1, base_max_health)
	health = max_health
	_body_length_visual = max_body_length
	add_to_group("enemies")
	var par0: Node = get_parent()
	if par0 != null and par0.has_method("is_parade_mover") and bool(par0.call("is_parade_mover")):
		_parade_mover = par0 as Node2D
	collision_layer = 2
	collision_mask = 0
	monitoring = false
	monitorable = true
	_setup_body_lines()
	_setup_head_sprite()
	_ensure_accent_line()
	_ensure_rib_line()
	_refresh_silhouette_style()
	set_process(true)
	set_physics_process(true)
	_base_body_width = body_width


func configure_for_wave(wave_index_1_based: int) -> void:
	configure_from_balance(wave_index_1_based, "S1", wave_index_1_based - 1, false)


func configure_from_balance(stage_level: int, enemy_id: String, wave_index_0: int, wave_supersedes_hp_scale: bool = false, wave_editor: Dictionary = {}) -> void:
	_enemy_id_cached = enemy_id
	_wave_editor_spawn = wave_editor.duplicate(true) if wave_editor is Dictionary else {}
	_trait_ids.clear()
	var tr_raw: Variant = _wave_editor_spawn.get("trait_ids", [])
	if tr_raw is Array:
		for t in tr_raw as Array:
			var ts: String = str(t).strip_edges().to_lower()
			if ts.is_empty():
				continue
			if not _trait_ids.has(ts):
				_trait_ids.append(ts)
	_spawn_wave_index = maxi(0, wave_index_0)
	_stage_level_cached = clampi(stage_level, 1, 100)
	_wave_speed_mul_cached = pow(1.0 + wave_speed_compound_per_wave, float(_spawn_wave_index))
	var bid: String = str(wave_editor.get("boss_id", ""))
	if not BalanceTable.is_loaded():
		var hp_mul: float = pow(1.0 + wave_hp_compound_per_wave, float(_spawn_wave_index))
		max_health = maxi(1, int(round(float(base_max_health) * hp_mul)))
		_pa.setup_from_enemy_id(enemy_id, max_health)
		_arch_cached = _pa.archetype
		_is_boss_cached = false
		health = max_health if _pa.shield_hp <= 0 else maxi(1, max_health - _pa.shield_hp)
		_balance_path_speed = speed
		if enemy_id == "S1":
			## Chrome Rat: 25% of prior ~1.45× balance (matches [code]balance_reference[/code] when table loads).
			_balance_path_speed *= 0.3625
		_apply_wave_editor_multipliers(wave_editor)
		_apply_trait_modifiers()
		_body_length_visual = max_body_length
		_apply_worm_colors_for_enemy_id(enemy_id, false)
		_setup_head_sprite()
		_refresh_silhouette_style()
		_apply_flying_visual_nudge()
		apply_no_path_tail()
		if enemy_id == "S1":
			_balance_path_speed *= randf_range(0.93, 1.07)
		_init_chrome_gang_lateral_for_enemy_id(enemy_id)
		return
	stage_level = clampi(stage_level, 1, 100)
	if bid != "":
		max_health = BalanceTable.get_boss_hp(stage_level, bid)
		_balance_kill_reward = BalanceTable.get_boss_reward(stage_level, bid)
		_balance_path_speed = speed * BalanceTable.get_enemy_speed_mul(enemy_id) * 0.78
	else:
		max_health = BalanceTable.get_enemy_hp(stage_level, enemy_id)
		_balance_kill_reward = BalanceTable.get_enemy_reward(stage_level, enemy_id)
		_balance_path_speed = speed * BalanceTable.get_enemy_speed_mul(enemy_id)
		if not wave_supersedes_hp_scale and not BalanceTable.enemy_ignores_wave_hp_scale(enemy_id):
			var hp_mul_wave: float = pow(1.0 + WAVE_HP_COMPOUND, float(_spawn_wave_index))
			max_health = maxi(1, int(round(float(max_health) * hp_mul_wave)))
	_use_balance_kill_reward = true
	_pa.setup_from_enemy_id(enemy_id, max_health)
	_arch_cached = _pa.archetype
	_is_boss_cached = bid != ""
	if bid != "":
		_pa.archetype = "basic"
		_pa.shield_hp = 0
		_pa.shield_max = 0
		_arch_cached = "basic"
	if _pa.archetype == "thin_fast":
		var bw_src: float = _base_body_width if _base_body_width > 0.1 else body_width
		body_width = bw_src * 0.52
		if body_line:
			body_line.width = body_width
		if body_glow:
			body_glow.width = body_width * 1.2
		if body_glow_outer:
			body_glow_outer.width = body_width * 1.42
	if enemy_id == "S1":
		# Chrome Rat silhouette: extra-thin/short body so it reads as a tiny street runner.
		scale *= CHROME_RAT_SCALE_MUL
		body_width *= 0.88
		max_body_length *= 0.72
		min_body_length = maxf(2.5, min_body_length * 0.8)
		head_visual_scale = clampf(head_visual_scale * 0.86, 0.7, 1.1)
		if body_line:
			body_line.width = body_width
		if body_glow:
			body_glow.width = body_width * 1.2
		if body_glow_outer:
			body_glow_outer.width = body_width * 1.42
	if _pa.shield_hp > 0:
		health = maxi(1, max_health - _pa.shield_hp)
	else:
		health = max_health
	_apply_wave_editor_multipliers(wave_editor)
	_apply_trait_modifiers()
	_body_length_visual = max_body_length
	_apply_worm_colors_for_enemy_id(enemy_id, bid != "")
	_setup_head_sprite()
	_refresh_silhouette_style()
	_apply_flying_visual_nudge()
	apply_no_path_tail()
	if enemy_id == "S1":
		_balance_path_speed *= randf_range(0.93, 1.07)
	_init_chrome_gang_lateral_for_enemy_id(enemy_id)


func _init_chrome_gang_lateral_for_enemy_id(enemy_id: String) -> void:
	if enemy_id == "S1":
		## Bias: smaller than full lane so the rest can go to [member _s1_lateral_wander_smoothed] weave.
		_s1_lateral_path_offset_px = randf_range(-2.2, 2.2)
		_s1_natural_t0 = randf() * 12.0
		_s1_natural_ph1 = randf() * TAU
		_s1_natural_ph2 = randf() * TAU
		_s1_natural_ph3 = randf() * TAU
		_s1_natural_freq_mul = randf_range(0.86, 1.14)
		_s1_lateral_wander_smoothed = _s1_lateral_path_offset_px
	else:
		_s1_lateral_path_offset_px = 0.0
		_s1_lateral_wander_smoothed = 0.0


## No Line2D trail: head-only; hit zones use [code]body[/code] when cache has <2 points.
func apply_no_path_tail() -> void:
	## Head-only presentation for parade/small enemies: no trailing tail line.
	max_body_length = 0.0
	min_body_length = 0.0
	_body_length_visual = 0.0


func _apply_flying_visual_nudge() -> void:
	if BalanceTable.is_loaded() and BalanceTable.get_enemy_flying(_enemy_id_cached):
		position.y = -10.0
	else:
		position.y = 0.0


## [method _ready] builds the Line2D look before [method configure_from_balance] runs — without this, every type stays default gold/yellow.
func _apply_worm_colors_for_enemy_id(eid: String, is_boss: bool) -> void:
	if is_boss:
		head_dark_color = Color(0.12, 0.02, 0.08, 1.0)
		tail_light_color = Color(1.0, 0.42, 0.78, 1.0)
		glow_color = Color(0.95, 0.18, 0.52, 0.52)
		glow_outer_color = Color(0.48, 0.06, 0.22, 0.38)
	elif not BalanceTable.is_loaded():
		var hue: float = fmod(float(abs(eid.hash())) * 0.6180339887, 1.0)
		head_dark_color = Color.from_hsv(hue, 0.78, 0.2, 1.0)
		tail_light_color = Color.from_hsv(hue, 0.38, 1.0, 1.0)
		glow_color = Color.from_hsv(hue, 0.6, 1.0, 0.5)
		glow_outer_color = Color.from_hsv(hue, 0.72, 0.5, 0.36)
	elif eid == "S1":
		head_dark_color = Color(0.09, 0.09, 0.12, 1.0)
		tail_light_color = Color(0.78, 0.86, 1.0, 1.0)
		glow_color = Color(0.64, 0.78, 1.0, 0.5)
		glow_outer_color = Color(0.24, 0.3, 0.46, 0.36)
	else:
		match BalanceTable.get_enemy_archetype(eid):
			"shielded":
				head_dark_color = Color(0.02, 0.1, 0.2, 1.0)
				tail_light_color = Color(0.5, 0.98, 1.0, 1.0)
				glow_color = Color(0.25, 0.85, 1.0, 0.5)
				glow_outer_color = Color(0.08, 0.35, 0.55, 0.38)
			"thin_fast":
				head_dark_color = Color(0.05, 0.14, 0.04, 1.0)
				tail_light_color = Color(0.65, 1.0, 0.45, 1.0)
				glow_color = Color(0.45, 1.0, 0.35, 0.48)
				glow_outer_color = Color(0.15, 0.45, 0.12, 0.34)
			"overcharge_splitter":
				head_dark_color = Color(0.14, 0.02, 0.12, 1.0)
				tail_light_color = Color(1.0, 0.55, 0.95, 1.0)
				glow_color = Color(1.0, 0.35, 0.9, 0.5)
				glow_outer_color = Color(0.55, 0.1, 0.4, 0.36)
			"corrosive_trail":
				head_dark_color = Color(0.08, 0.12, 0.02, 1.0)
				tail_light_color = Color(0.75, 1.0, 0.25, 1.0)
				glow_color = Color(0.55, 1.0, 0.12, 0.48)
				glow_outer_color = Color(0.25, 0.42, 0.05, 0.34)
			"resonance_pulse":
				head_dark_color = Color(0.12, 0.04, 0.18, 1.0)
				tail_light_color = Color(0.82, 0.55, 1.0, 1.0)
				glow_color = Color(0.68, 0.4, 1.0, 0.5)
				glow_outer_color = Color(0.35, 0.12, 0.52, 0.36)
			"glitch_echo":
				head_dark_color = Color(0.06, 0.14, 0.16, 1.0)
				tail_light_color = Color(0.55, 1.0, 0.98, 1.0)
				glow_color = Color(0.35, 0.95, 1.0, 0.52)
				glow_outer_color = Color(0.12, 0.42, 0.48, 0.38)
			"dense_armor":
				head_dark_color = Color(0.08, 0.1, 0.14, 1.0)
				tail_light_color = Color(0.72, 0.82, 0.95, 1.0)
				glow_color = Color(0.45, 0.62, 0.92, 0.48)
				glow_outer_color = Color(0.18, 0.25, 0.38, 0.34)
			"power_leech":
				head_dark_color = Color(0.14, 0.02, 0.18, 1.0)
				tail_light_color = Color(0.92, 0.45, 1.0, 1.0)
				glow_color = Color(0.78, 0.22, 1.0, 0.5)
				glow_outer_color = Color(0.38, 0.08, 0.48, 0.36)
			"volatile_bomb":
				head_dark_color = Color(0.18, 0.04, 0.02, 1.0)
				tail_light_color = Color(1.0, 0.72, 0.2, 1.0)
				glow_color = Color(1.0, 0.48, 0.08, 0.55)
				glow_outer_color = Color(0.55, 0.18, 0.04, 0.4)
			"phase_shift":
				head_dark_color = Color(0.04, 0.12, 0.14, 1.0)
				tail_light_color = Color(0.45, 0.95, 0.88, 1.0)
				glow_color = Color(0.3, 0.88, 0.78, 0.5)
				glow_outer_color = Color(0.1, 0.38, 0.35, 0.36)
			"titan":
				head_dark_color = Color(0.16, 0.02, 0.02, 1.0)
				tail_light_color = Color(1.0, 0.55, 0.28, 1.0)
				glow_color = Color(1.0, 0.35, 0.12, 0.52)
				glow_outer_color = Color(0.52, 0.12, 0.06, 0.38)
			_:
				head_dark_color = Color(0.2, 0.07, 0.02, 1.0)
				tail_light_color = Color(1.0, 0.9, 0.35, 1.0)
				glow_color = Color(1.0, 0.58, 0.1, 0.48)
				glow_outer_color = Color(0.58, 0.28, 0.04, 0.34)
	_setup_body_lines()
	if _head_sprite:
		var head_neutral: bool = is_boss or (BalanceTable.is_loaded() and BalanceTable.get_enemy_archetype(eid) == "basic")
		_head_sprite.modulate = Color(1.0, 1.0, 1.0, 1.0) if head_neutral else tail_light_color.lerp(head_dark_color, 0.25)
	_apply_head_style_overlay()


func _apply_wave_editor_multipliers(wave_editor: Dictionary) -> void:
	var eh: float = float(wave_editor.get("editor_hp_mul", 1.0))
	var es: float = float(wave_editor.get("editor_speed_mul", 1.0))
	if eh > 0.0 and absf(eh - 1.0) > 0.0001:
		max_health = maxi(1, int(round(float(max_health) * eh)))
		if _pa.shield_hp > 0:
			health = maxi(1, max_health - _pa.shield_hp)
		else:
			health = max_health
	if es > 0.0 and absf(es - 1.0) > 0.0001:
		_balance_path_speed *= es


func _apply_trait_modifiers() -> void:
	if _trait_ids.is_empty():
		return
	var hp_mul: float = 1.0
	var spd_mul: float = 1.0
	for t in _trait_ids:
		match t:
			"swift":
				spd_mul *= 1.35
				hp_mul *= 0.82
			"armored":
				hp_mul *= 1.35
				spd_mul *= 0.9
			"shielded":
				hp_mul *= 1.22
			"swarm":
				hp_mul *= 0.72
				spd_mul *= 1.18
			"phase":
				spd_mul *= 1.2
			"volatile":
				spd_mul *= 1.12
			"regen":
				hp_mul *= 1.18
			"juggernaut":
				hp_mul *= 1.7
				spd_mul *= 0.75
			_:
				pass
	if absf(hp_mul - 1.0) > 0.0001:
		max_health = maxi(1, int(round(float(max_health) * hp_mul)))
		if _pa.shield_hp > 0:
			health = maxi(1, max_health - _pa.shield_hp)
		else:
			health = max_health
	if absf(spd_mul - 1.0) > 0.0001:
		_balance_path_speed *= spd_mul


func get_trait_ids() -> Array[String]:
	return _trait_ids.duplicate()


func _setup_body_lines() -> void:
	if body_line:
		body_line.joint_mode = Line2D.LINE_JOINT_ROUND
		body_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
		body_line.end_cap_mode = Line2D.LINE_CAP_ROUND
		body_line.antialiased = true
		body_line.width = body_width
		body_line.gradient = _make_body_gradient()
		body_line.texture_mode = Line2D.LINE_TEXTURE_TILE
		body_line.texture = _make_body_pattern_texture(_arch_cached)
		if (body_shimmer_enabled or silhouette_uv_displace > 0.0001) and WORM_TRAIL_SHADER:
			var smat := ShaderMaterial.new()
			smat.shader = WORM_TRAIL_SHADER
			smat.set_shader_parameter("pulse_speed", 1.2)
			smat.set_shader_parameter("shimmer", 0.055 if body_shimmer_enabled else 0.02)
			smat.set_shader_parameter("uv_displace", silhouette_uv_displace if body_shimmer_enabled else maxf(silhouette_uv_displace, 0.006))
			smat.set_shader_parameter("flow_speed", body_flow_speed)
			smat.set_shader_parameter("noise_strength", body_noise_strength)
			smat.set_shader_parameter("damage_crackle", 0.0)
			smat.set_shader_parameter("hit_flash", 0.0)
			smat.set_shader_parameter("death_dissolve", 0.0)
			body_line.material = smat
	if body_glow:
		body_glow.antialiased = true
		body_glow.width = body_width * 1.2
		body_glow.default_color = glow_color
		body_glow.joint_mode = Line2D.LINE_JOINT_ROUND
		body_glow.begin_cap_mode = Line2D.LINE_CAP_ROUND
		body_glow.end_cap_mode = Line2D.LINE_CAP_ROUND
	if body_glow_outer:
		body_glow_outer.antialiased = true
		body_glow_outer.width = body_width * 1.42
		body_glow_outer.default_color = glow_outer_color
		body_glow_outer.joint_mode = Line2D.LINE_JOINT_ROUND
		body_glow_outer.begin_cap_mode = Line2D.LINE_CAP_ROUND
		body_glow_outer.end_cap_mode = Line2D.LINE_CAP_ROUND


func _setup_head_sprite() -> void:
	if _head_sprite == null:
		return
	var tex: Texture2D = null
	## Optional per-id art: [code]res://assets/enemies/heads/S3_head.png[/code] (see Enemy Sheet v1).
	var by_id: String = "res://assets/enemies/heads/%s_head.png" % _enemy_id_cached
	tex = _load_texture_if_exists(by_id)
	if tex == null and _enemy_id_cached == "S1":
		tex = _load_texture_if_exists("res://assets/enemies/chrome_rat/chrome_rat_head.png")
	if tex == null:
		tex = _load_texture_if_exists("res://assets/enemies/worm_head.png")
	if tex == null:
		tex = _make_tier_placeholder_head()
	if tex == null:
		tex = _make_head_placeholder()
	_head_sprite.texture = tex
	_head_sprite.visible = tex != null
	_head_sprite.centered = true
	_head_sprite.z_index = 3
	_apply_head_style_overlay()


func _apply_head_style_overlay() -> void:
	if _head_sprite == null:
		return
	var drop: Node = _head_sprite.get_node_or_null("FaceRoot")
	if drop:
		drop.queue_free()
	if not enable_style_overlays:
		return
	var face := Node2D.new()
	face.name = "FaceRoot"
	face.z_index = 5
	_head_sprite.add_child(face)
	var decal := Sprite2D.new()
	decal.name = "FaceDecal"
	decal.centered = true
	decal.texture = _make_head_decal_texture(_arch_cached, _is_boss_cached)
	decal.modulate = tail_light_color.lerp(Color.WHITE, 0.22)
	decal.scale = Vector2(0.96, 0.96)
	face.add_child(decal)


func _path_follow_progress() -> float:
	var pf: PathFollow2D = get_parent() as PathFollow2D
	return float(pf.progress) if pf else 0.0


func _physics_process(delta: float) -> void:
	if _finished or _dying:
		return
	var live: float = _cryo_pending_field
	var inside_now: bool = live < (1.0 - _CRYO_FIELD_INSIDE_EPS)
	var cryo_spd_mul: float = 1.0
	if inside_now:
		cryo_spd_mul = live
		_cryo_inside_snap = live
		_cryo_exit_timer = 0.0
	elif _cryo_was_inside_field:
		_cryo_exit_timer = _CRYO_FIELD_EXIT_DECAY_SEC
		_cryo_exit_start_snap = _cryo_inside_snap
		cryo_spd_mul = _cryo_exit_start_snap
	elif _cryo_exit_timer > 0.0:
		_cryo_exit_timer = maxf(0.0, _cryo_exit_timer - delta)
		if _cryo_exit_timer <= 0.0001:
			cryo_spd_mul = 1.0
		else:
			var u: float = 1.0 - (_cryo_exit_timer / _CRYO_FIELD_EXIT_DECAY_SEC)
			cryo_spd_mul = lerpf(_cryo_exit_start_snap, 1.0, u)
	else:
		cryo_spd_mul = 1.0
	_cryo_was_inside_field = inside_now
	_cryo_speed_mul_cached = cryo_spd_mul
	if is_instance_valid(_parade_mover):
		var d_step: float = 0.0
		if _parade_mover.has_method("get_parade_step_distance"):
			d_step = float(_parade_mover.call("get_parade_step_distance"))
		_pa.advance_volatile(d_step)
		var lvl2: Node = _iso_level_node()
		if lvl2 and lvl2.has_method("path_bridge_path_follow_z_index_at_world"):
			_parade_mover.z_index = int(
				lvl2.call("path_bridge_path_follow_z_index_at_world", global_position)
			)
		if _path_slow_time > 0.0:
			_path_slow_time = maxf(0.0, _path_slow_time - delta)
			if _path_slow_time <= 0.0001:
				_path_slow_mul = 1.0
		return
	var pf: PathFollow2D = get_parent() as PathFollow2D
	if pf == null:
		return
	var prog_before: float = pf.progress
	var spd: float = _balance_path_speed * _wave_speed_mul_cached * minf(_path_slow_mul, cryo_spd_mul)
	## Safety floor: bad balance/multiplier data must not freeze path followers at the spawn tile.
	spd = maxf(24.0, spd)
	if _enemy_id_cached == "S1":
		var tw: float = float(Time.get_ticks_msec()) * 0.001
		var fm: float = _s1_natural_freq_mul
		var t: float = (tw + _s1_natural_t0) * fm
		var v_wan: float = 1.0 + 0.038 * sin(t * 1.95 + _s1_natural_ph1) + 0.026 * sin(t * 3.45 + _s1_natural_ph2)
		spd *= clampf(v_wan, 0.88, 1.12)
	pf.progress += spd * delta
	_apply_s1_gang_lateral_offset_on_path(delta)
	## Only the **under** leg at a self‑crossing gets a lower [code]z_index[/code]; other legs stay default (see [method IsoLevel.path_bridge_path_follow_z_index_at_world]).
	var lvl: Node = _iso_level_node()
	if lvl and lvl.has_method("path_bridge_path_follow_z_index_at_world"):
		pf.z_index = int(lvl.call("path_bridge_path_follow_z_index_at_world", global_position))
	else:
		pf.z_index = 0
	if _path_slow_time > 0.0:
		_path_slow_time = maxf(0.0, _path_slow_time - delta)
		if _path_slow_time <= 0.0001:
			_path_slow_mul = 1.0
	var path2d: Path2D = pf.get_parent() as Path2D
	var clen: float = path2d.curve.get_baked_length() if path2d and path2d.curve else 1.0
	var dprog: float = absf(pf.progress - prog_before)
	_pa.advance_volatile(dprog * clen)
	if pf.progress_ratio >= 1.0:
		_finish_reached()


func _process(delta: float) -> void:
	if _body_damage_wobble > 0.0001:
		_body_damage_wobble = maxf(0.0, _body_damage_wobble - body_damage_wobble_decay * delta)
	if _hit_flash_timer > 0.0:
		_hit_flash_timer = maxf(0.0, _hit_flash_timer - delta)
		_hit_flash = clampf(_hit_flash_timer / maxf(0.01, hit_flash_decay_sec), 0.0, 1.0)
	else:
		_hit_flash = 0.0
	if not _dying and not _finished:
		_pa.tick_phase(delta)
		_pa.tick_pulses(delta, global_position, get_tree())
	var target_len: float = _target_body_length()
	var shrink_speed: float = length_smooth_speed
	if _dying:
		shrink_speed *= death_shrink_speed_scale
	_body_length_visual = lerpf(_body_length_visual, target_len, 1.0 - exp(-shrink_speed * delta))
	if _dying and _body_length_visual <= death_despawn_below_length:
		_free_path_follower()
		return
	_update_body()
	_update_cryo_chill_self_modulate()
	_update_head_degrade(delta)
	_update_body_shader_state()


func _finish_reached() -> void:
	if _finished:
		return
	_finished = true
	set_physics_process(false)
	reached_end.emit()


## World-space velocity along the path (for tower lead / smoothing). Zero when finished or dying.
## Distance along the path curve (for “first / last” tower targeting).
func get_path_progress() -> float:
	if is_instance_valid(_parade_mover) and _parade_mover.has_method("get_parade_path_progress"):
		return float(_parade_mover.call("get_parade_path_progress"))
	var pf: PathFollow2D = get_parent() as PathFollow2D
	if pf == null:
		return 0.0
	return pf.progress


func get_path_velocity_world() -> Vector2:
	if _finished or _dying:
		return Vector2.ZERO
	if is_instance_valid(_parade_mover) and _parade_mover.has_method("parade_get_velocity"):
		return (_parade_mover.call("parade_get_velocity") as Vector2) * minf(_path_slow_mul, _cryo_speed_mul_cached)
	var pf: PathFollow2D = get_parent() as PathFollow2D
	if pf == null:
		return Vector2.ZERO
	var path2d: Path2D = pf.get_parent() as Path2D
	if path2d == null:
		return Vector2.ZERO
	var cv: Curve2D = path2d.curve
	if cv == null:
		return Vector2.ZERO
	var curve_len: float = cv.get_baked_length()
	if curve_len < 0.001:
		return Vector2.ZERO
	var spd: float = _balance_path_speed * _wave_speed_mul_cached * minf(_path_slow_mul, _cryo_speed_mul_cached)
	var prog: float = pf.progress
	var eps: float = minf(8.0, maxf(2.0, curve_len * 0.08))
	var t_a: float = clampf(prog - eps * 0.5, 0.0, curve_len)
	var t_b: float = clampf(prog + eps * 0.5, 0.0, curve_len)
	if t_b - t_a < 0.05:
		t_a = clampf(prog - eps, 0.0, curve_len)
		t_b = clampf(prog, 0.0, curve_len)
	if t_b - t_a < 0.05:
		return Vector2.ZERO
	var g_a: Vector2 = path2d.to_global(cv.sample_baked(t_a))
	var g_b: Vector2 = path2d.to_global(cv.sample_baked(t_b))
	var tangent: Vector2 = g_b - g_a
	if tangent.length_squared() < 1e-8:
		return Vector2.ZERO
	return tangent.normalized() * spd


## World position along the path curve after [param seconds_ahead] at current path speed (cryo/slow aware). Uses baked geometry so bends are respected vs straight [code]v * t[/code].
func get_predicted_head_world(seconds_ahead: float) -> Vector2:
	if _finished or _dying:
		return global_position
	if is_instance_valid(_parade_mover) and _parade_mover.has_method("parade_get_velocity"):
		var v: Vector2 = (_parade_mover.call("parade_get_velocity") as Vector2) * minf(_path_slow_mul, _cryo_speed_mul_cached)
		return global_position + v * maxf(0.0, seconds_ahead)
	var pf: PathFollow2D = get_parent() as PathFollow2D
	if pf == null:
		return global_position
	var path2d: Path2D = pf.get_parent() as Path2D
	if path2d == null:
		return global_position
	var cv: Curve2D = path2d.curve
	if cv == null:
		return global_position
	var curve_len: float = cv.get_baked_length()
	if curve_len < 0.001:
		return global_position
	var spd: float = _balance_path_speed * _wave_speed_mul_cached * minf(_path_slow_mul, _cryo_speed_mul_cached)
	var ds: float = maxf(0.0, spd * maxf(0.0, seconds_ahead))
	var new_prog: float = clampf(pf.progress + ds, 0.0, curve_len)
	return path2d.to_global(cv.sample_baked(new_prog))


func get_leak_damage_amount() -> int:
	var len_vis: float = _body_length_visual
	if _dying or _finished:
		len_vis = min_body_length
	var raw: float = len_vis * exit_damage_per_length * _pa.volatile_leak_multiplier()
	return maxi(1, int(round(raw)))


func get_balance_kill_reward() -> int:
	return _balance_kill_reward if _use_balance_kill_reward else -1


## [IsoParadeMover] reads this to scale march speed (cryo + path slow).
func parade_get_movement_slow_mul() -> float:
	if _finished or _dying:
		return 1.0
	return minf(_path_slow_mul, _cryo_speed_mul_cached)


## End of baked route: called by the mover, then the level frees the [IsoParadeMover] like a path [PathFollow2D] unit.
func parade_notify_route_end() -> void:
	_finish_reached()


## [param speed_factor] 0.65 ≈ 35% slow. Stacks by taking the slower of current and requested while timers overlap.
func apply_path_slow(speed_factor: float, duration_sec: float) -> void:
	if _finished or _dying:
		return
	var f: float = clampf(speed_factor, 0.12, 1.0)
	_path_slow_mul = minf(_path_slow_mul, f)
	_path_slow_time = maxf(_path_slow_time, maxf(0.08, duration_sec))


## Cleared at level [method IsoLevel._physics_process] (early pass) so cryo towers can tighten [member _cryo_pending_field] for this frame.
func cryo_field_begin_frame() -> void:
	_cryo_pending_field = 1.0


## Strongest cold wins across overlapping cryo radii (lowest [param slow_factor]). [param slow_factor] is a **path speed multiplier** (1 = full speed, ~0.45 ≈ half speed).
func cryo_field_apply(slow_factor: float) -> void:
	if _finished or _dying:
		return
	var f: float = clampf(slow_factor, 0.12, 1.0)
	_cryo_pending_field = minf(_cryo_pending_field, f)


## Flak tower reads this for nominal fuse band (wall-clock detonation still gets ±0.5 s jitter in [code]IsoTower[/code]).
func get_flak_fuse_sec_range() -> Vector2:
	if _pa.archetype == "thin_fast":
		return Vector2(1.35, 1.85)
	return Vector2(2.0, 2.5)


func get_projectile_evade_chance(aim_assist: bool = false) -> float:
	if _pa.archetype == "thin_fast":
		return 0.0 if aim_assist else 0.1
	if _pa.archetype == "glitch_echo":
		return 0.18
	return 0.0


## Extra per-attack evade pressure for target-acquisition balance (in addition to base archetype evade).
func targeting_evasion_for_attack(attack_kind: String) -> float:
	var atk: String = attack_kind.strip_edges().to_lower()
	match _arch_cached:
		"thin_fast":
			if atk in ["rail", "pierce", "mortar", "flak"]:
				return 0.14
			if atk in ["laser", "minigun"]:
				return 0.08
		"phase_shift":
			if atk in ["rail", "pierce", "laser"]:
				return 0.12
			if atk in ["mortar", "flak"]:
				return 0.06
		"glitch_echo":
			if atk in ["rail", "pierce", "laser"]:
				return 0.08
		_:
			pass
	return 0.0


## Counter matrix: returns multiplicative damage taken for the incoming attack kind.
func incoming_damage_multiplier_for_attack(attack_kind: String) -> float:
	var atk: String = attack_kind.strip_edges().to_lower()
	var m: float = 1.0
	match _arch_cached:
		"dense_armor", "titan":
			if atk in ["homing", "minigun"]:
				m *= 0.72
			elif atk in ["rail", "pierce", "laser"]:
				m *= 1.16
		"shielded":
			if atk in ["tesla", "cryo", "relay"]:
				m *= 1.18
			elif atk in ["rail", "pierce"]:
				m *= 0.88
		"thin_fast":
			if atk in ["mortar", "flak"]:
				m *= 1.18
			elif atk in ["rail", "laser"]:
				m *= 0.84
		"overcharge_splitter":
			if atk in ["mortar", "flak", "tesla"]:
				m *= 1.22
			elif atk in ["rail", "laser"]:
				m *= 0.86
		"volatile_bomb":
			if atk in ["rail", "pierce", "laser"]:
				m *= 1.14
		_:
			pass
	for t in _trait_ids:
		match t:
			"armored":
				if atk in ["homing", "minigun"]:
					m *= 0.78
				elif atk in ["rail", "pierce", "laser"]:
					m *= 1.12
			"shielded":
				if atk in ["tesla", "cryo", "relay"]:
					m *= 1.12
				else:
					m *= 0.94
			"swarm":
				if atk in ["mortar", "flak", "tesla"]:
					m *= 1.15
				elif atk in ["rail", "laser"]:
					m *= 0.9
			"juggernaut":
				if atk in ["rail", "pierce", "laser"]:
					m *= 1.18
				elif atk in ["homing", "minigun", "flak"]:
					m *= 0.82
			_:
				pass
	return clampf(m, 0.45, 1.85)


func take_damage(amount: int, hit_info: Variant = null) -> void:
	if _finished or _dying:
		return
	var mul: float = _pa.damage_multiplier_incoming(health, max_health)
	if mul <= 0.0:
		return
	var hit_pos: Vector2 = _hit_position_from_info(hit_info)
	var zone: String = _zone_from_hit_info(hit_info)
	var zmul: float = _damage_mul_for_zone(zone)
	if _pa.should_grant_hit_vfx():
		_spawn_hit_fx(hit_pos)
	var sh0: int = _pa.shield_hp
	var hp0: int = health
	var raw_eff: float = float(amount) * mul * zmul
	if BalanceTable.is_loaded():
		raw_eff = maxf(0.0, raw_eff - float(BalanceTable.get_enemy_armor(_enemy_id_cached)))
	var eff: int = maxi(0, int(round(raw_eff)))
	if eff < 1:
		return
	var new_core: int = _pa.apply_layered_damage(eff, health)
	var took: bool = (_pa.shield_hp != sh0) or (new_core != hp0)
	if took:
		_body_damage_wobble = minf(body_damage_wobble_max, _body_damage_wobble + body_damage_wobble_per_hit)
		_hit_flash_zone = zone
		_hit_flash_timer = hit_flash_decay_sec
	if new_core > 0:
		health = new_core
		_pa.titan_check_spawn(health, max_health, Callable(self, "_spawn_titan_minis_iso"))
		_update_body()
		return
	if _pa.archetype == "overcharge_splitter" and not _pa.is_split_child and not _pa.split_done:
		_pa.split_done = true
		_spawn_split_children_iso()
	health = 0
	_begin_death()


func _spawn_split_children_iso() -> void:
	var path2d: Path2D = _path2d_parent()
	if path2d == null or path2d.curve == null:
		return
	var my_pf: PathFollow2D = get_parent() as PathFollow2D
	var prog: float = my_pf.progress if my_pf else 0.0
	var n: int = PlasmaArchetypeState.OVERCHARGE_SPLIT_ARM_COUNT
	if BalanceTable.is_loaded():
		var sc: int = BalanceTable.get_split_arm_count(_enemy_id_cached)
		if sc > 0:
			n = sc
	var step: float = PlasmaArchetypeState.OVERCHARGE_SPLIT_PATH_OFFSET
	var c_len: float = path2d.curve.get_baked_length()
	var follow_scene: PackedScene = _iso_follow_scene()
	if follow_scene == null:
		return
	for i in n:
		var pf: PathFollow2D = follow_scene.instantiate() as PathFollow2D
		if pf == null:
			continue
		path2d.add_child(pf)
		var off: float = step * float(n - 1 - i)
		pf.progress = clampf(prog + off, 0.0, c_len)
		pf.rotates = false
		var enemy: Node = pf.get_node_or_null("Enemy")
		var wed: Dictionary = PlasmaArchetypeState.merge_split_child_wave_editor(_wave_editor_spawn, i, n)
		if enemy and enemy.has_method("configure_from_balance"):
			enemy.call("configure_from_balance", _stage_level_cached, "XS", _spawn_wave_index, false, wed)
		if enemy and enemy.has_method("apply_no_path_tail"):
			enemy.call("apply_no_path_tail")


func _spawn_titan_minis_iso() -> void:
	var path2d: Path2D = _path2d_parent()
	if path2d == null:
		return
	var my_pf: PathFollow2D = get_parent() as PathFollow2D
	var prog: float = my_pf.progress if my_pf else 0.0
	var follow_scene: PackedScene = _iso_follow_scene()
	if follow_scene == null:
		return
	for i in 2:
		var pf: PathFollow2D = follow_scene.instantiate() as PathFollow2D
		if pf == null:
			continue
		path2d.add_child(pf)
		pf.progress = prog
		pf.rotates = false
		var enemy: Node = pf.get_node_or_null("Enemy")
		if enemy and enemy.has_method("configure_from_balance"):
			enemy.call("configure_from_balance", _stage_level_cached, "XS", _spawn_wave_index, false)
		if enemy and enemy.has_method("apply_no_path_tail"):
			enemy.call("apply_no_path_tail")


func _path2d_parent() -> Path2D:
	var pf: PathFollow2D = get_parent() as PathFollow2D
	if pf == null:
		return null
	return pf.get_parent() as Path2D


func _iso_follow_scene() -> PackedScene:
	if _iso_follow_scene_cache != null:
		return _iso_follow_scene_cache
	var loaded: Resource = load(ISO_FOLLOW_SCENE_PATH)
	_iso_follow_scene_cache = loaded as PackedScene
	return _iso_follow_scene_cache


## IsoLevel root (parent of [code]YSort[/code]) when spawned on the default scene tree.
func _iso_level_node() -> Node:
	if is_instance_valid(_parade_mover):
		var w: Node = _parade_mover
		for _i in 8:
			if w == null:
				break
			if w.name == "IsoLevel" and w.has_method("play_run"):
				return w
			w = w.get_parent()
		return null
	var p2: Path2D = _path2d_parent()
	if p2 == null:
		return null
	var ysort: Node = p2.get_parent()
	if ysort == null:
		return null
	return ysort.get_parent()


## Overpass deck: higher = drawn later / tower‑preferred. From [method IsoLevel.path_bridge_deck_at_world].
func get_path_bridge_deck() -> int:
	var lvl: Node = _iso_level_node()
	if lvl and lvl.has_method("path_bridge_deck_at_world"):
		return int(lvl.call("path_bridge_deck_at_world", global_position))
	return 0


func _begin_death() -> void:
	remove_from_group("enemies")
	_dying = true
	if not _kill_signal_emitted:
		_kill_signal_emitted = true
		died.emit()
	_spawn_death_fx(global_position)
	set_physics_process(false)


func _free_path_follower() -> void:
	var pf: Node = get_parent()
	if pf:
		pf.queue_free()


func _spawn_hit_fx(at_global: Vector2) -> void:
	var root: Node = get_tree().current_scene
	if root == null:
		return
	var fx: Node2D = HIT_FX.instantiate() as Node2D
	if fx == null:
		return
	fx.global_position = at_global
	root.add_child(fx)


func _spawn_death_fx(at_global: Vector2) -> void:
	var root: Node = get_tree().current_scene
	if root == null:
		return
	var fx: Node2D = DEATH_FX.instantiate() as Node2D
	if fx == null:
		return
	fx.global_position = at_global
	root.add_child(fx)


func _target_body_length() -> float:
	if health <= 0 and _pa.shield_hp <= 0:
		return min_body_length
	var hp_ratio: float = _pa.length_ratio_from_hp(health, max_health)
	var len: float = lerpf(min_body_length, max_body_length, hp_ratio)
	if _pa.archetype == "overcharge_splitter":
		len *= clampf(1.0 + (1.0 - hp_ratio) * 0.55, 1.0, 1.5)
	return len


func _path_ctx() -> Dictionary:
	if is_instance_valid(_parade_mover):
		return {}
	var pf: PathFollow2D = get_parent() as PathFollow2D
	if pf == null:
		return {}
	var path2d: Path2D = pf.get_parent() as Path2D
	if path2d == null:
		return {}
	var cv: Curve2D = path2d.curve
	if cv == null:
		return {}
	return {"pf": pf, "path": path2d, "curve": cv, "prog": pf.progress}


func _clear_path_tail_line_visuals() -> void:
	if body_line:
		body_line.clear_points()
		body_line.visible = false
	if body_glow:
		body_glow.clear_points()
		body_glow.visible = false
	if body_glow_outer:
		body_glow_outer.clear_points()
		body_glow_outer.visible = false
	if _accent_line:
		_accent_line.clear_points()
		_accent_line.visible = false
	if _rib_line:
		_rib_line.clear_points()
		_rib_line.visible = false


func _orient_head_from_path_tangent(ctx: Dictionary) -> void:
	if _head_sprite == null or not _head_sprite.visible:
		return
	if is_instance_valid(_parade_mover) and _parade_mover.has_method("get_march_forward_world"):
		var forward: Vector2 = _parade_mover.call("get_march_forward_world") as Vector2
		if forward.length_squared() < 0.0001:
			forward = Vector2(1, 0)
		var head_rot2: float = forward.angle() + _head_rot_offset
		if _enemy_id_cached == "S1":
			var tw2b: float = (float(Time.get_ticks_msec()) * 0.001 + _s1_natural_t0) * _s1_natural_freq_mul
			head_rot2 += 0.09 * sin(tw2b * 0.62 + _s1_natural_ph3) + 0.045 * sin(tw2b * 1.4 + _s1_natural_ph1)
		_head_sprite.rotation = head_rot2
		var scxb: float = absf(_head_sprite.scale.x)
		if scxb < 0.01:
			scxb = head_visual_scale
		var back_mul2: float = scxb / maxf(0.001, head_visual_scale)
		_head_sprite.position = -forward * (head_sprite_back_offset * back_mul2) + _head_pos_offset
		return
	var curve: Curve2D = ctx.get("curve") as Curve2D
	var path2d: Path2D = ctx.get("path") as Path2D
	var progress: float = float(ctx.get("prog", 0.0))
	if curve == null or path2d == null:
		return
	var curve_len: float = curve.get_baked_length()
	var delta: float = 3.0
	var p0: float = clampf(progress, 0.0, curve_len)
	var p1: float = clampf(progress - delta, 0.0, curve_len)
	if absf(p0 - p1) < 0.1:
		p1 = clampf(progress + delta, 0.0, curve_len)
	var g0: Vector2 = path2d.to_global(curve.sample_baked(p0))
	var g1: Vector2 = path2d.to_global(curve.sample_baked(p1))
	var forward: Vector2 = (g0 - g1).normalized()
	if forward.length_squared() < 0.0001:
		forward = Vector2(1, 0)
	var head_rot: float = forward.angle() + _head_rot_offset
	if _enemy_id_cached == "S1":
		var tw2: float = (float(Time.get_ticks_msec()) * 0.001 + _s1_natural_t0) * _s1_natural_freq_mul
		head_rot += 0.09 * sin(tw2 * 0.62 + _s1_natural_ph3) + 0.045 * sin(tw2 * 1.4 + _s1_natural_ph1)
	_head_sprite.rotation = head_rot
	var scx: float = absf(_head_sprite.scale.x)
	if scx < 0.01:
		scx = head_visual_scale
	var back_mul: float = scx / maxf(0.001, head_visual_scale)
	_head_sprite.position = -forward * (head_sprite_back_offset * back_mul) + _head_pos_offset


func _apply_s1_gang_lateral_offset_on_path(delta: float) -> void:
	if _enemy_id_cached != "S1":
		return
	if is_instance_valid(_parade_mover):
		return
	var pf: PathFollow2D = get_parent() as PathFollow2D
	if pf == null:
		return
	var ctx: Dictionary = _path_ctx()
	if ctx.is_empty():
		return
	var curve: Curve2D = ctx.get("curve") as Curve2D
	var path2d: Path2D = ctx.get("path") as Path2D
	var progress: float = float(ctx.get("prog", 0.0))
	if curve == null or path2d == null:
		return
	var curve_len: float = curve.get_baked_length()
	var sample_delta: float = 3.0
	var p0: float = clampf(progress, 0.0, curve_len)
	var p1: float = clampf(progress - sample_delta, 0.0, curve_len)
	if absf(p0 - p1) < 0.1:
		p1 = clampf(progress + sample_delta, 0.0, curve_len)
	var g0: Vector2 = path2d.to_global(curve.sample_baked(p0))
	var g1: Vector2 = path2d.to_global(curve.sample_baked(p1))
	var forward: Vector2 = (g0 - g1).normalized()
	if forward.length_squared() < 0.0001:
		forward = Vector2(1, 0)
	var perp: Vector2 = Vector2(-forward.y, forward.x)
	var tw3: float = (float(Time.get_ticks_msec()) * 0.001 + _s1_natural_t0) * _s1_natural_freq_mul
	## In-lane “human” weave: two speeds + a slow meander, biased so packs don’t share one line.
	var wob: float = sin(tw3 * 1.25 + _s1_natural_ph1) * 1.2 + sin(tw3 * 2.0 + _s1_natural_ph2) * 0.9 + sin(tw3 * 0.55 + _s1_natural_ph3) * 0.5
	var target_lat: float = clampf(_s1_lateral_path_offset_px + wob, -_S1_GANG_LATERAL_MAX_PX, _S1_GANG_LATERAL_MAX_PX)
	_s1_lateral_wander_smoothed = lerpf(_s1_lateral_wander_smoothed, target_lat, 1.0 - exp(-5.2 * maxf(delta, 0.0001)))
	global_position = pf.global_position + perp * _s1_lateral_wander_smoothed


func build_damage_hit_info(hit_global: Vector2) -> Dictionary:
	var z: String = EnemyWormHitUtil.zone_for_hit(hit_global, self, _body_points_cache)
	return {"pos": hit_global, "zone": z}


func _hit_position_from_info(hit_info: Variant) -> Vector2:
	if hit_info is Dictionary:
		var p: Variant = (hit_info as Dictionary).get("pos", null)
		if p is Vector2:
			return p as Vector2
	elif hit_info is Vector2:
		return hit_info as Vector2
	return global_position


func _zone_from_hit_info(hit_info: Variant) -> String:
	if hit_info is Dictionary:
		return str((hit_info as Dictionary).get("zone", EnemyWormHitUtil.ZONE_BODY))
	if hit_info is Vector2:
		return EnemyWormHitUtil.zone_for_hit(hit_info as Vector2, self, _body_points_cache)
	return EnemyWormHitUtil.zone_for_hit(global_position, self, _body_points_cache)


func _damage_mul_for_zone(zone: String) -> float:
	match zone:
		EnemyWormHitUtil.ZONE_HEAD:
			return hit_zone_head_damage_mul
		EnemyWormHitUtil.ZONE_TAIL:
			return hit_zone_tail_damage_mul
		_:
			return hit_zone_body_damage_mul


func _ensure_accent_line() -> void:
	if _accent_line != null:
		return
	_accent_line = Line2D.new()
	_accent_line.name = "BodyAccent"
	_accent_line.z_index = 1
	_accent_line.default_color = Color(1.0, 1.0, 1.0, 0.12)
	_accent_line.width = maxf(1.0, body_width * 0.24)
	_accent_line.joint_mode = Line2D.LINE_JOINT_ROUND
	_accent_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_accent_line.end_cap_mode = Line2D.LINE_CAP_ROUND
	_accent_line.antialiased = true
	add_child(_accent_line)
	if body_line:
		move_child(_accent_line, body_line.get_index())


func _ensure_rib_line() -> void:
	if _rib_line != null:
		return
	_rib_line = Line2D.new()
	_rib_line.name = "BodyRibs"
	_rib_line.z_index = 2
	_rib_line.default_color = Color(1.0, 1.0, 1.0, 0.11)
	_rib_line.width = maxf(1.0, body_width * 0.16)
	_rib_line.joint_mode = Line2D.LINE_JOINT_ROUND
	_rib_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_rib_line.end_cap_mode = Line2D.LINE_CAP_ROUND
	_rib_line.antialiased = true
	_rib_line.texture_mode = Line2D.LINE_TEXTURE_TILE
	_rib_line.texture = _make_stripe_tex(Color(1.0, 1.0, 1.0, 0.15), Color(1.0, 1.0, 1.0, 0.01), Vector2i(20, 8), 2)
	add_child(_rib_line)
	if _head_sprite:
		move_child(_rib_line, _head_sprite.get_index())


func _refresh_silhouette_style() -> void:
	var arch: String = _pa.archetype
	var wcurve: Curve = EnemyWormHitUtil.make_width_curve_for_archetype(arch)
	if body_line:
		body_line.width_curve = EnemyWormHitUtil.duplicate_width_curve(wcurve)
		EnemyWormHitUtil.apply_line_tube_style(body_line, arch)
	if body_glow:
		body_glow.width_curve = EnemyWormHitUtil.duplicate_width_curve(wcurve)
		EnemyWormHitUtil.apply_line_tube_style(body_glow, arch)
	if body_glow_outer:
		body_glow_outer.width_curve = EnemyWormHitUtil.duplicate_width_curve(wcurve)
		EnemyWormHitUtil.apply_line_tube_style(body_glow_outer, arch)
	if _accent_line:
		_accent_line.width = maxf(1.0, body_width * 0.24)
		EnemyWormHitUtil.apply_line_tube_style(_accent_line, arch)
	if _rib_line:
		_rib_line.width = maxf(1.0, body_width * 0.16)
		EnemyWormHitUtil.apply_line_tube_style(_rib_line, arch)
		_rib_line.default_color = tail_light_color.lerp(Color.WHITE, 0.55)
		_rib_line.default_color.a = 0.08 if not enable_style_overlays else 0.16
	if body_line and body_line.material is ShaderMaterial:
		var sm: ShaderMaterial = body_line.material as ShaderMaterial
		if sm.shader == WORM_TRAIL_SHADER:
			var sh: float = 0.055 if body_shimmer_enabled else 0.018
			sm.set_shader_parameter("shimmer", sh)
			sm.set_shader_parameter("uv_displace", silhouette_uv_displace if body_shimmer_enabled else maxf(silhouette_uv_displace, 0.006))
			sm.set_shader_parameter("flow_speed", body_flow_speed)
			sm.set_shader_parameter("noise_strength", body_noise_strength)


func _update_body() -> void:
	var ctx: Dictionary = _path_ctx()
	if ctx.is_empty() and not is_instance_valid(_parade_mover):
		return
	if ctx.is_empty() and is_instance_valid(_parade_mover):
		var dlen0: float = _body_length_visual
		## No path “tail”: [IsoParadeMover] — orient from march tangent; [member _path_ctx] is empty on purpose.
		if dlen0 <= 0.001 or max_body_length <= 0.001:
			_body_points_cache.clear()
			_clear_path_tail_line_visuals()
			_orient_head_from_path_tangent({})
			_apply_cryo_frost_visual_to_glow()
		return
	var desired_length: float = _body_length_visual
	## No path “tail”: hide trail lines, orient the lead from path tangent.
	if desired_length <= 0.001 or max_body_length <= 0.001:
		_body_points_cache.clear()
		_clear_path_tail_line_visuals()
		_orient_head_from_path_tangent(ctx)
		_apply_cryo_frost_visual_to_glow()
		return
	var curve: Curve2D = ctx.curve as Curve2D
	var path2d: Path2D = ctx.path as Path2D
	var progress: float = float(ctx.prog)
	var step: float = maxf(0.85, min_point_spacing)
	var pts: PackedVector2Array = PackedVector2Array()
	var curve_len: float = curve.get_baked_length()
	var start_g: Vector2 = path2d.to_global(curve.sample_baked(0.0))
	var start_near_g: Vector2 = path2d.to_global(curve.sample_baked(minf(step, curve_len)))
	var start_dir: Vector2 = (start_g - start_near_g).normalized()
	if start_dir.length_squared() < 0.0001:
		start_dir = Vector2.LEFT
	var d: float = 0.0
	while d <= desired_length:
		var g: Vector2
		if d <= progress:
			var t: float = progress - d
			g = path2d.to_global(curve.sample_baked(clampf(t, 0.0, curve_len)))
		else:
			g = start_g + start_dir * (d - progress)
		pts.append(to_local(g))
		d += step
	if pts.size() <= 1:
		pts.append(Vector2.ZERO)
	_body_points_cache = pts.duplicate()
	var pts_vis: PackedVector2Array = pts.duplicate()
	_apply_archetype_body_deformation(pts_vis)
	if _body_damage_wobble > 0.0001:
		EnemyWormHitUtil.apply_perpendicular_damage_ripple(pts_vis, _body_damage_wobble, float(Time.get_ticks_msec()) * 0.001)
	if body_line:
		body_line.points = pts_vis
	if body_glow:
		body_glow.points = pts_vis
	if body_glow_outer:
		body_glow_outer.points = pts_vis
	if _accent_line:
		_accent_line.points = EnemyWormHitUtil.offset_polyline_perpendicular(pts_vis, body_width * 0.26)
	if _rib_line:
		var rib_pts: PackedVector2Array = EnemyWormHitUtil.offset_polyline_perpendicular(pts_vis, -body_width * 0.21)
		_rib_line.points = rib_pts
		if _pa.shield_max > 0:
			var t_sh: float = float(_pa.shield_hp) / float(maxi(1, _pa.shield_max))
			var c: Color = glow_outer_color
			c.a = lerpf(0.2, 0.98, t_sh)
			body_glow_outer.default_color = c
		else:
			body_glow_outer.default_color = glow_outer_color
	if _head_sprite and _head_sprite.visible and pts.size() >= 2:
		var forward: Vector2 = (pts[0] - pts[1]).normalized()
		if forward.length_squared() > 0.0001:
			_head_sprite.rotation = forward.angle() + _head_rot_offset
			var scx: float = absf(_head_sprite.scale.x)
			if scx < 0.01:
				scx = head_visual_scale
			var back_mul: float = scx / maxf(0.001, head_visual_scale)
			_head_sprite.position = -forward * (head_sprite_back_offset * back_mul) + _head_pos_offset
	_apply_cryo_frost_visual_to_glow()


## Whole-worm tint so chill reads even when [member body_line] uses a shader.
func _update_cryo_chill_self_modulate() -> void:
	if _dying or _finished:
		modulate = Color.WHITE
		return
	var cry_k: float = clampf(1.0 - _cryo_speed_mul_cached, 0.0, 1.0)
	if cry_k <= 0.03:
		modulate = Color.WHITE
		return
	modulate = Color.WHITE.lerp(Color(0.5, 0.86, 1.2, 1.0), cry_k * 0.92)


func _apply_cryo_frost_visual_to_glow() -> void:
	if body_glow == null:
		return
	var cry_k: float = clampf(1.0 - _cryo_speed_mul_cached, 0.0, 1.0)
	if cry_k <= 0.02:
		body_glow.default_color = glow_color
		if body_glow_outer != null and _pa.shield_max <= 0:
			body_glow_outer.default_color = glow_outer_color
		return
	var frost: Color = Color(0.28, 0.92, 1.15, glow_color.a)
	body_glow.default_color = glow_color.lerp(frost, cry_k * 0.78)
	if body_glow_outer != null and _pa.shield_max <= 0:
		body_glow_outer.default_color = glow_outer_color.lerp(frost, cry_k * 0.68)


func _update_head_degrade(delta: float) -> void:
	if _head_sprite == null or not _head_sprite.visible:
		return
	if _dying:
		_death_degrade_elapsed += maxf(0.0, delta)
		var dt: float = clampf(_death_degrade_elapsed / maxf(0.01, head_death_degrade_duration), 0.0, 1.0)
		var wobble_phase: float = Time.get_ticks_msec() * 0.03 + float(get_instance_id() % 97)
		var wobble_amp_rad: float = deg_to_rad(head_death_wobble_deg) * dt
		_head_rot_offset = sin(wobble_phase) * wobble_amp_rad
		_head_pos_offset = Vector2(
			sin(wobble_phase * 1.37) * (2.2 * dt),
			cos(wobble_phase * 1.11) * (1.8 * dt)
		)
		var death_tint: Color = Color.WHITE
		if _arch_cached == "corrosive_trail":
			death_tint = Color(0.8, 1.0, 0.55, 1.0)
		elif _arch_cached == "glitch_echo":
			death_tint = Color(0.75, 1.0, 1.0, 1.0)
		_head_sprite.modulate = death_tint
		var s: float = lerpf(1.0, head_death_shrink_to, dt)
		_head_sprite.scale = Vector2(s * head_visual_scale, s * head_visual_scale)
		return
	var hp_ratio: float = _pa.length_ratio_from_hp(health, max_health)
	var dmg_t: float = 1.0 - hp_ratio
	_death_degrade_elapsed = 0.0
	_head_rot_offset = deg_to_rad(randf_range(-2.0, 2.0) * dmg_t)
	_head_pos_offset = Vector2(randf_range(-0.7, 0.7), randf_range(-0.45, 0.45)) * dmg_t
	var scale_now: float = lerpf(1.0, 0.82, dmg_t)
	_head_sprite.scale = Vector2(scale_now * head_visual_scale, scale_now * head_visual_scale)
	var hurt: float = 1.0 - hp_ratio
	_head_sprite.modulate = Color(1.0, 1.0 - hurt * 0.22, 1.0 - hurt * 0.48, 1.0)


func _update_body_shader_state() -> void:
	if body_line == null or not (body_line.material is ShaderMaterial):
		return
	var sm: ShaderMaterial = body_line.material as ShaderMaterial
	if sm.shader != WORM_TRAIL_SHADER:
		return
	var hp_ratio: float = _pa.length_ratio_from_hp(health, max_health)
	var dmg_t: float = 1.0 - hp_ratio
	var hit_col: Color = _hit_flash_color_for_zone(_hit_flash_zone)
	sm.set_shader_parameter("damage_crackle", clampf(dmg_t * 0.9, 0.0, 1.0))
	sm.set_shader_parameter("hit_flash", _hit_flash)
	sm.set_shader_parameter("hit_flash_color", hit_col)
	sm.set_shader_parameter("death_dissolve", _death_dissolve_amount())


func _apply_archetype_body_deformation(pts: PackedVector2Array) -> void:
	if pts.size() < 3:
		return
	var amp_base: float = shape_deform_strength * (0.35 + body_width * 0.08)
	if amp_base <= 0.001:
		return
	var t: float = float(Time.get_ticks_msec()) * 0.001
	var n: int = pts.size()
	for i in range(1, n - 1):
		var prev: Vector2 = pts[i - 1]
		var cur: Vector2 = pts[i]
		var nxt: Vector2 = pts[i + 1]
		var tangent: Vector2 = (nxt - prev).normalized()
		if tangent.length_squared() < 1e-8:
			continue
		var normal: Vector2 = Vector2(-tangent.y, tangent.x)
		var u: float = float(i) / maxf(1.0, float(n - 1))
		var phase: float = t * shape_motion_speed
		var off: Vector2 = Vector2.ZERO
		match _arch_cached:
			"dense_armor":
				var teeth: float = floor(u * 11.0) / 11.0
				var ridged: float = sin((teeth * 6.283 * 5.0) + phase * 0.9)
				off = normal * ridged * amp_base * 0.32
				off += tangent * sin(phase * 0.8 + u * 14.0) * amp_base * 0.08
			"shielded":
				var bulge: float = sin(u * 6.283 * 2.0 + phase * 0.7)
				off = normal * bulge * amp_base * 0.22
			"corrosive_trail":
				var sag: float = sin(u * 6.283 * 3.0 + phase * 1.8) * 0.5 + 0.5
				off = Vector2(0.0, 1.0) * sag * amp_base * 0.28
				off += normal * sin(u * 6.283 * 7.0 - phase * 1.1) * amp_base * 0.1
			"glitch_echo":
				var gate: float = sin(phase * 9.0 + u * 40.0)
				if gate > 0.72:
					off = normal * sign(gate) * amp_base * 0.45
					off += tangent * amp_base * 0.25
				else:
					off = normal * sin(u * 6.283 * 6.0 + phase * 1.4) * amp_base * 0.12
			"phase_shift":
				var shear: float = sin(phase * 1.7 + u * 6.283 * 4.0)
				off = tangent * shear * amp_base * 0.2
				off += normal * cos(phase * 1.3 + u * 6.283 * 2.0) * amp_base * 0.12
			"volatile_bomb":
				var pulse: float = sin(phase * 3.2 + u * 6.283 * 1.2) * 0.5 + 0.5
				off = normal * pulse * amp_base * 0.3
			"overcharge_splitter":
				var split_wave: float = sin(phase * 2.4 + u * 6.283 * 8.0)
				off = normal * split_wave * amp_base * 0.16
			"thin_fast":
				var twitch: float = sin(phase * 4.8 + u * 6.283 * 9.0)
				off = normal * twitch * amp_base * 0.12
			_:
				var base_wave: float = sin(phase * 1.4 + u * 6.283 * 3.0)
				off = normal * base_wave * amp_base * 0.1
		pts.set(i, cur + off)


func _death_dissolve_amount() -> float:
	if not _dying:
		return 0.0
	var t: float = clampf(_death_degrade_elapsed / maxf(0.01, head_death_degrade_duration * 1.45), 0.0, 1.0)
	if _arch_cached == "glitch_echo":
		return clampf(t * 1.25, 0.0, 1.0)
	if _arch_cached == "corrosive_trail":
		return clampf(pow(t, 0.72), 0.0, 1.0)
	return t


func _hit_flash_color_for_zone(zone: String) -> Color:
	match zone:
		EnemyWormHitUtil.ZONE_HEAD:
			return Color(1.0, 0.9, 0.52, 1.0)
		EnemyWormHitUtil.ZONE_TAIL:
			return Color(0.72, 1.0, 0.72, 1.0)
		_:
			return Color(1.0, 0.72, 0.5, 1.0)


func _make_body_pattern_texture(arch: String) -> Texture2D:
	var st_a: Color = head_dark_color.lerp(tail_light_color, 0.45)
	var st_b: Color = tail_light_color.lerp(Color(1.0, 0.95, 0.55, 1.0), 0.22)
	match arch:
		"shielded":
			return _make_hex_pattern_tex(st_a, st_b, Vector2i(42, 12))
		"dense_armor":
			return _make_plate_pattern_tex(st_a, st_b, Vector2i(46, 12))
		"glitch_echo":
			return _make_glitch_pattern_tex(st_a, st_b, Vector2i(40, 12))
		"corrosive_trail":
			return _make_blotch_pattern_tex(st_a, st_b, Vector2i(44, 12))
		"phase_shift":
			return _make_phase_band_pattern_tex(st_a, st_b, Vector2i(42, 12))
		_:
			return _make_stripe_tex(st_a, st_b, Vector2i(36, 12), 7)


func _make_head_decal_texture(arch: String, is_boss: bool) -> Texture2D:
	var sz: int = 40
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var cx: float = float(sz) * 0.5
	var cy: float = float(sz) * 0.5
	for y in range(sz):
		for x in range(sz):
			var fx: float = (float(x) - cx) / float(sz)
			var fy: float = (float(y) - cy) / float(sz)
			var a: float = 0.0
			if is_boss:
				if absf(fy) < 0.06 and fx > -0.2:
					a = 0.9
				if absf(fx) < 0.06 and fy > -0.15:
					a = maxf(a, 0.75)
			else:
				match arch:
					"shielded":
						if absf(fy) < 0.055 and absf(fx) < 0.31:
							a = 0.85
					"glitch_echo":
						if absf(fy + sin(fx * 38.0) * 0.03) < 0.035 and absf(fx) < 0.3:
							a = 0.8
					"volatile_bomb":
						var d: float = sqrt(fx * fx + fy * fy)
						if d > 0.1 and d < 0.16:
							a = 0.8
					"phase_shift":
						if absf(fx) < 0.05 and absf(fy) < 0.18:
							a = 0.8
					_:
						if absf(fy) < 0.04 and fx > -0.1 and fx < 0.28:
							a = 0.78
			if a > 0.01:
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


func _make_stripe_tex(a: Color, b: Color, size: Vector2i, stripe_period_px: int = 6) -> Texture2D:
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var period: int = maxi(2, stripe_period_px)
	for x in range(size.x):
		var stripe: Color = a if int(x / period) % 2 == 0 else b
		for y in range(size.y):
			image.set_pixel(x, y, stripe)
	return ImageTexture.create_from_image(image)


func _make_hex_pattern_tex(a: Color, b: Color, size: Vector2i) -> Texture2D:
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for x in range(size.x):
		for y in range(size.y):
			var cell_x: int = int(floor(float(x) / 6.0))
			var cell_y: int = int(floor(float(y) / 4.0))
			var checker: bool = (cell_x + cell_y) % 2 == 0
			var edge: bool = (x % 6 == 0) or (y % 4 == 0)
			var c: Color = a.lerp(b, 0.55 if checker else 0.3)
			if edge:
				c = b.lerp(Color.WHITE, 0.2)
			image.set_pixel(x, y, c)
	return ImageTexture.create_from_image(image)


func _make_plate_pattern_tex(a: Color, b: Color, size: Vector2i) -> Texture2D:
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for x in range(size.x):
		for y in range(size.y):
			var seam: bool = (x % 9 == 0) or (x % 9 == 1)
			var alt: float = 0.18 if int(floor(float(x) / 9.0)) % 2 == 0 else 0.34
			var c: Color = a.lerp(b, alt)
			if seam:
				c = b.lerp(Color.WHITE, 0.12)
			image.set_pixel(x, y, c)
	return ImageTexture.create_from_image(image)


func _make_glitch_pattern_tex(a: Color, b: Color, size: Vector2i) -> Texture2D:
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for x in range(size.x):
		for y in range(size.y):
			var n: float = sin(float(x) * 0.87 + float(y) * 1.61) * 0.5 + 0.5
			var band: bool = (y % 3 == 0)
			var c: Color = a.lerp(b, 0.22 + n * 0.65)
			if band and x % 4 < 2:
				c = c.lerp(Color.WHITE, 0.18)
			image.set_pixel(x, y, c)
	return ImageTexture.create_from_image(image)


func _make_blotch_pattern_tex(a: Color, b: Color, size: Vector2i) -> Texture2D:
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for x in range(size.x):
		for y in range(size.y):
			var n: float = sin(float(x) * 0.43 + float(y) * 1.17) * cos(float(x) * 0.22 - float(y) * 0.71)
			var c: Color = a.lerp(b, 0.25 + (n * 0.5 + 0.5) * 0.55)
			if n > 0.62:
				c = c.lerp(Color(0.9, 1.0, 0.7, 1.0), 0.22)
			image.set_pixel(x, y, c)
	return ImageTexture.create_from_image(image)


func _make_phase_band_pattern_tex(a: Color, b: Color, size: Vector2i) -> Texture2D:
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for x in range(size.x):
		for y in range(size.y):
			var phase: float = sin(float(x) * 0.66 + float(y) * 0.9)
			var c: Color = a.lerp(b, 0.3 + (phase * 0.5 + 0.5) * 0.5)
			if absf(phase) < 0.11:
				c = b.lerp(Color.WHITE, 0.24)
			image.set_pixel(x, y, c)
	return ImageTexture.create_from_image(image)


func _make_body_gradient() -> Gradient:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.32, 0.62, 1.0])
	var mid: Color = head_dark_color.lerp(tail_light_color, 0.5)
	grad.colors = PackedColorArray([
		head_dark_color,
		head_dark_color.lerp(tail_light_color, 0.28),
		mid,
		tail_light_color
	])
	return grad


func _load_texture_if_exists(path: String) -> Texture2D:
	if not FileAccess.file_exists(path):
		return null
	var tex: Resource = load(path)
	return tex as Texture2D


## Square badge when no PNG: tier color + bright border; top strip if [code]flying[/code]. Replace with [code]res://assets/enemies/heads/{id}_head.png[/code] when ready.
func _make_tier_placeholder_head() -> Texture2D:
	if not BalanceTable.is_loaded():
		return null
	const SZ: int = 48
	var img := Image.create(SZ, SZ, false, Image.FORMAT_RGBA8)
	var eid: String = _enemy_id_cached
	var tier: String = str(BalanceTable.get_enemy_tier(eid))
	var fly: bool = BalanceTable.get_enemy_flying(eid)
	var main := Color(0.18, 0.2, 0.28, 1.0)
	var ring := Color(0.55, 0.78, 0.95, 1.0)
	if eid == "XS":
		main = Color(0.1, 0.1, 0.14, 1.0)
		ring = Color(0.82, 0.35, 0.45, 1.0)
	else:
		match tier:
			"S":
				main = Color(0.08, 0.42, 0.5, 1.0)
				ring = Color(0.35, 0.95, 0.88, 1.0)
			"M":
				main = Color(0.15, 0.38, 0.14, 1.0)
				ring = Color(0.55, 1.0, 0.38, 1.0)
			"L":
				main = Color(0.46, 0.2, 0.06, 1.0)
				ring = Color(1.0, 0.62, 0.18, 1.0)
			"XL":
				main = Color(0.38, 0.05, 0.28, 1.0)
				ring = Color(1.0, 0.22, 0.78, 1.0)
			_:
				pass
	for y in range(SZ):
		for x in range(SZ):
			var c: Color = main
			if x < 3 or y < 3 or x >= SZ - 3 or y >= SZ - 3:
				c = ring
			if fly and y < 7:
				c = c.lerp(Color(1.0, 0.92, 0.35, 1.0), 0.45)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


func _make_head_placeholder() -> Texture2D:
	var sz: int = 48
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var cx: float = float(sz) * 0.5 - 0.5
	var cy: float = float(sz) * 0.5 - 0.5
	var r_outer: float = float(sz) * 0.48
	var core_c := Color(1.0, 0.98, 0.72, 1.0)
	var mid_c := Color(1.0, 0.52, 0.12, 1.0)
	var rim_c := Color(0.2, 0.07, 0.02, 1.0)
	for y in range(sz):
		for x in range(sz):
			var px: float = float(x) - cx
			var py: float = float(y) - cy
			var d: float = sqrt(px * px + py * py)
			if d > r_outer + 0.5:
				continue
			var dn: float = clampf(d / r_outer, 0.0, 1.0)
			var forward: float = clampf((px / maxf(0.001, r_outer)) * 0.35 + 0.65, 0.0, 1.0)
			var edge_f: float = _smoothstep(r_outer + 0.6, r_outer - 0.8, d)
			if edge_f < 0.03:
				continue
			var t_mid: float = _smoothstep(0.0, 0.55, dn)
			var rgb: Color = core_c.lerp(mid_c, t_mid)
			rgb = rgb.lerp(rim_c, _smoothstep(0.4, 1.0, dn) * 0.78)
			rgb = rgb.lerp(core_c, (1.0 - _smoothstep(0.0, 0.18, dn)) * 0.48)
			rgb = rgb.lerp(core_c, forward * 0.08)
			var a: float = lerpf(0.55, 1.0, 1.0 - _smoothstep(0.68, 1.0, dn)) * edge_f
			img.set_pixel(x, y, Color(rgb.r, rgb.g, rgb.b, a))
	return ImageTexture.create_from_image(img)


func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t: float = clampf((x - edge0) / maxf(0.0001, edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
