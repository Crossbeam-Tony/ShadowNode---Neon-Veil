class_name PlasmaArchetypeState
extends RefCounted
## Shared state + helpers for enemy archetypes ([IsoEnemy] path units).

var enemy_id: String = "S1"
var archetype: String = "basic"
var stage_level: int = 1
var spawn_wave_index_0: int = 0
var wave_supersedes_hp_scale: bool = false

## E2
var shield_hp: int = 0
var shield_max: int = 0

## E4 / E12
var is_split_child: bool = false
var split_done: bool = false
var titan_stage: int = 0
var titan_next_ratio: float = 0.66

## E8
var dense_armor_active: bool = true

## E10
var volatile_charge: float = 0.0

## E11
var phase_timer: float = 0.0
var phase_out: bool = false

## Pulses / trail / leech
var pulse_accum: float = 0.0
var trail_accum: float = 0.0
var leech_accum: float = 0.0


const OVERCHARGE_SPLIT_ARM_COUNT: int = 3
## Path distance (px) between consecutive split bodies along the route (head has largest offset toward goal).
const OVERCHARGE_SPLIT_PATH_OFFSET: float = 22.0

## E4 overcharge split line: index **0** = path **front** (leading), **total-1** = **rear**. Middle stays neutral.
## Front: +15% path speed, -5% max HP; rear: -15% speed, +5% max HP (stacked as multipliers on [code]editor_*[/code]).
static func split_formation_row_muls(index: int, total: int) -> Vector2:
	if total <= 1:
		return Vector2(1.0, 1.0)
	if index == 0:
		return Vector2(1.15, 0.95)
	if index == total - 1:
		return Vector2(0.85, 1.05)
	return Vector2(1.0, 1.0)


static func merge_split_child_wave_editor(base: Dictionary, index: int, total: int) -> Dictionary:
	var m: Dictionary = base.duplicate(true) if base is Dictionary else {}
	var v: Vector2 = split_formation_row_muls(index, total)
	m["editor_speed_mul"] = float(m.get("editor_speed_mul", 1.0)) * v.x
	m["editor_hp_mul"] = float(m.get("editor_hp_mul", 1.0)) * v.y
	return m


func reset() -> void:
	enemy_id = "S1"
	archetype = "basic"
	stage_level = 1
	spawn_wave_index_0 = 0
	wave_supersedes_hp_scale = false
	shield_hp = 0
	shield_max = 0
	is_split_child = false
	split_done = false
	titan_stage = 0
	titan_next_ratio = 0.66
	dense_armor_active = true
	volatile_charge = 0.0
	phase_timer = 0.0
	phase_out = false
	pulse_accum = 0.0
	trail_accum = 0.0
	leech_accum = 0.0


func setup_from_enemy_id(eid: String, total_max_hp: int) -> void:
	enemy_id = eid
	if not BalanceTable.is_loaded():
		archetype = "basic"
	else:
		archetype = BalanceTable.get_enemy_archetype(eid)
	shield_hp = 0
	shield_max = 0
	if archetype == "shielded":
		shield_hp = maxi(1, total_max_hp / 2)
		shield_max = shield_hp
	dense_armor_active = archetype == "dense_armor"
	if archetype != "volatile_bomb":
		volatile_charge = 0.0
	split_done = false
	titan_stage = 0
	titan_next_ratio = 0.66
	phase_timer = 0.0
	phase_out = false
	pulse_accum = 0.0
	trail_accum = 0.0
	leech_accum = 0.0
	is_split_child = (eid == "XS")


func effective_hp(core_hp: int) -> int:
	return core_hp + shield_hp


func effective_max(_max_hp_total: int) -> int:
	return _max_hp_total


## Applies shield layer then core. [param amount] is already rounded effective damage.
func apply_layered_damage(amount: int, core_hp: int) -> int:
	var d: int = maxi(0, amount)
	if shield_hp > 0:
		var use: int = mini(d, shield_hp)
		shield_hp -= use
		d -= use
	return core_hp - d


func length_ratio_from_hp(core_hp: int, max_hp_total: int) -> float:
	var eff: int = effective_hp(core_hp)
	var denom: float = float(effective_max(max_hp_total))
	if denom < 1.0:
		return 0.0
	return clampf(float(eff) / denom, 0.0, 1.0)


func damage_multiplier_incoming(core_hp: int, max_hp_total: int) -> float:
	if archetype == "dense_armor":
		var r: float = length_ratio_from_hp(core_hp, max_hp_total)
		if r > 0.5:
			return 0.5
		return 1.0
	if archetype == "phase_shift" and phase_out:
		return 0.0
	return 1.0


func should_grant_hit_vfx() -> bool:
	if archetype == "phase_shift" and phase_out:
		return false
	return true


func tick_phase(delta: float) -> void:
	if archetype != "phase_shift":
		return
	phase_timer += delta
	if phase_out:
		if phase_timer >= 1.5:
			phase_out = false
			phase_timer = 0.0
	elif phase_timer >= 4.0:
		phase_out = true
		phase_timer = 0.0


func tick_pulses(delta: float, _world_pos: Vector2, tree: SceneTree) -> void:
	if tree == null:
		return
	if archetype == "resonance_pulse":
		pulse_accum += delta
		if pulse_accum >= 3.0:
			pulse_accum = 0.0
			_apply_resonance_stun(tree)
	if archetype == "corrosive_trail":
		trail_accum += delta
		if trail_accum >= 0.35:
			trail_accum = 0.0
			_apply_corrosive_slow(tree)
	if archetype == "power_leech":
		leech_accum += delta
		if leech_accum >= 1.0:
			leech_accum = 0.0
			_apply_leech_one(tree)


func advance_volatile(dist_delta: float) -> void:
	if archetype != "volatile_bomb":
		return
	volatile_charge = clampf(volatile_charge + dist_delta * 0.0022, 0.0, 1.0)


func volatile_leak_multiplier() -> float:
	if archetype != "volatile_bomb":
		return 1.0
	return 1.0 + volatile_charge * 4.5


func titan_check_spawn(core_hp: int, max_hp_total: int, spawn_callback: Callable) -> void:
	if archetype != "titan":
		return
	var r: float = length_ratio_from_hp(core_hp, max_hp_total)
	if titan_stage == 0 and r <= 0.66:
		spawn_callback.call()
		titan_stage = 1
	elif titan_stage == 1 and r <= 0.33:
		spawn_callback.call()
		titan_stage = 2


func _apply_resonance_stun(tree: SceneTree) -> void:
	var root: Node = tree.current_scene
	if root:
		var econ: Node = root.get_node_or_null("PlayerEconomy")
		if econ and econ.has_method("apply_tower_stun"):
			econ.call("apply_tower_stun", 0.8)


func _apply_corrosive_slow(tree: SceneTree) -> void:
	var root: Node = tree.current_scene
	if root:
		var econ: Node = root.get_node_or_null("PlayerEconomy")
		if econ and econ.has_method("apply_corrosive_rof_slow"):
			econ.call("apply_corrosive_rof_slow", 4.0)


func _apply_leech_one(tree: SceneTree) -> void:
	var root: Node = tree.current_scene
	if root:
		var econ: Node = root.get_node_or_null("PlayerEconomy")
		if econ and econ.has_method("apply_power_leech_tick"):
			econ.call("apply_power_leech_tick", 1)
