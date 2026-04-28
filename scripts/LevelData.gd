class_name LevelData
extends Resource
## Serializable level design bundle: tower allowlist, wave metadata, core HP, boss flags.
## Runtime persistence is the [code]level_data[/code] object inside map JSON ([member PathGrid.map_level_data]).

const VERSION: int = 1
## Default wave [code]enemy_id[/code] when missing (Enemy Sheet v1).
const DEFAULT_ENEMY_ID: String = "S1"

## Internal tower ids (e.g. [code]basic_gunner[/code], [code]T1[/code] from balance).
@export var allowed_tower_ids: PackedStringArray = PackedStringArray()
@export var wave_interval_sec: float = 12.0
@export var core_strength: int = 250
@export var boss_after_last_wave: bool = false
@export var boss_type: String = ""
## Each entry: enemy_types ([]String), deployment_mode, editor_speed_mul, editor_hp_mul, count, spawn_interval_sec, worm_type.
@export var waves: Array = []


static func default_allowed_towers() -> PackedStringArray:
	## [code]T1[/code] is the machine gunner ([code]basic_gunner[/code] is legacy only — do not list both).
	return PackedStringArray(["T1", "T2", "T3", "T4", "T5", "T6", "T7", "T8", "T9", "T10"])


static func deployment_mode_labels() -> PackedStringArray:
	return PackedStringArray([
		"sequential",
		"alternating",
		"random",
		"two_each_sequential",
		"speed_heavy",
		"power_heavy",
		"armor_heavy",
	])


func to_dict() -> Dictionary:
	var wsave: Array = []
	for item in waves:
		if item is Dictionary:
			wsave.append((item as Dictionary).duplicate(true))
	var ida: Array = []
	for s in allowed_tower_ids:
		ida.append(str(s))
	return {
		"version": VERSION,
		"allowed_tower_ids": ida,
		"wave_interval_sec": wave_interval_sec,
		"core_strength": core_strength,
		"boss_after_last_wave": boss_after_last_wave,
		"boss_type": boss_type,
		"waves": wsave,
	}


func from_dict(d: Dictionary) -> void:
	allowed_tower_ids = PackedStringArray()
	var at: Variant = d.get("allowed_tower_ids", [])
	if at is Array:
		for x in at as Array:
			allowed_tower_ids.append(str(x))
	elif at is PackedStringArray:
		allowed_tower_ids = at as PackedStringArray
	wave_interval_sec = float(d.get("wave_interval_sec", 12.0))
	core_strength = maxi(1, int(d.get("core_strength", 250)))
	boss_after_last_wave = bool(d.get("boss_after_last_wave", false))
	boss_type = str(d.get("boss_type", ""))
	waves.clear()
	var wl: Variant = d.get("waves", [])
	if wl is Array:
		for it in wl as Array:
			if it is Dictionary:
				waves.append((it as Dictionary).duplicate(true))


## [Dictionary] keys on [PathGrid] / JSON may be [StringName]; plain [code]wave.get("enemy_id")[/code] can miss and force E1 for every spawn.
static func wave_has(wave: Dictionary, key: String) -> bool:
	if wave.is_empty():
		return false
	if wave.has(key):
		return true
	for k in wave.keys():
		if str(k) == key:
			return true
	return false


static func wave_get(wave: Dictionary, key: String, default: Variant = null) -> Variant:
	if wave.is_empty():
		return default
	if wave.has(key):
		return wave[key]
	for k in wave.keys():
		if str(k) == key:
			return wave[k]
	return default


static func normalized_wave_dict(wave: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k in wave.keys():
		out[str(k)] = wave[k]
	return out


## When [code]true[/code], [IsoLevel] spawns [IsoParadeMover] flocks (wave key [code]movement: "parade"[/code]) instead of [PathFollow2D] followers.
static func wave_uses_parade_movement(wave: Dictionary) -> bool:
	if wave.is_empty():
		return false
	return str(wave_get(wave, "movement", "path")).strip_edges().to_lower() == "parade"


static func enemy_entries_from_wave(wave: Dictionary) -> Array:
	var out: Array = []
	var raw: Variant = wave_get(wave, "enemy_entries", null)
	if raw is Array:
		for it in raw as Array:
			if not (it is Dictionary):
				continue
			var src: Dictionary = it as Dictionary
			var eid: String = str(wave_get(src, "enemy_id", "")).strip_edges()
			if eid.is_empty():
				continue
			var bc: int = maxi(1, int(wave_get(src, "burst_count", 1)))
			bc = clampi(bc, 1, 500)
			out.append({
				"enemy_id": eid,
				"editor_speed_mul": maxf(0.05, float(wave_get(src, "editor_speed_mul", 1.0))),
				"editor_hp_mul": maxf(0.05, float(wave_get(src, "editor_hp_mul", 1.0))),
				"burst": bool(wave_get(src, "burst", false)),
				"burst_count": bc,
			})
	return out


## Picks [code]enemy_id[/code] for spawn index [param spawn_index_1based] in [param total_count].
static func resolve_enemy_id_for_spawn(wave: Dictionary, spawn_index_1based: int, total_count: int) -> String:
	var entries: Array = enemy_entries_from_wave(wave)
	if not entries.is_empty():
		var i_ent: int = clampi(spawn_index_1based - 1, 0, maxi(0, total_count - 1))
		var d: Dictionary = entries[i_ent % entries.size()] as Dictionary
		return str(d.get("enemy_id", DEFAULT_ENEMY_ID))
	var types: Array = enemy_types_from_wave(wave)
	if types.is_empty():
		return str(wave_get(wave, "enemy_id", DEFAULT_ENEMY_ID))
	var mode: String = str(wave_get(wave, "deployment_mode", "sequential")).to_lower()
	var n: int = types.size()
	var i: int = spawn_index_1based - 1
	i = clampi(i, 0, maxi(0, total_count - 1))
	match mode:
		"random":
			return str(types[randi() % n])
		"alternating", "sequential":
			return str(types[i % n])
		"two_each_sequential":
			var block: int = i / 2
			return str(types[block % n])
		"speed_heavy":
			return _pick_speed_heavy(types)
		"power_heavy":
			return _pick_hp_heavy(types, false)
		"armor_heavy":
			return _pick_hp_heavy(types, true)
		_:
			return str(types[i % n])


static func enemy_types_from_wave(wave: Dictionary) -> Array:
	var entries: Array = enemy_entries_from_wave(wave)
	if not entries.is_empty():
		var out_ent: Array = []
		for e in entries:
			if e is Dictionary:
				var id0: String = str((e as Dictionary).get("enemy_id", "")).strip_edges()
				if not id0.is_empty():
					out_ent.append(id0)
		if not out_ent.is_empty():
			return out_ent
	var types_raw: Variant = wave_get(wave, "enemy_types", null)
	var out: Array = []
	if types_raw is Array:
		for t in types_raw as Array:
			var s: String = str(t).strip_edges()
			if not s.is_empty():
				out.append(s)
	if out.is_empty():
		var eid: String = str(wave_get(wave, "enemy_id", "")).strip_edges()
		if not eid.is_empty():
			out.append(eid)
	return out


static func _pick_speed_heavy(types: Array) -> String:
	if types.is_empty():
		return DEFAULT_ENEMY_ID
	if not BalanceTable.is_loaded():
		return str(types[randi() % types.size()])
	if randf() < 0.62:
		var best: String = str(types[0])
		var best_m: float = -1.0
		for t in types:
			var id: String = str(t)
			var m: float = BalanceTable.get_enemy_speed_mul(id)
			if m > best_m:
				best_m = m
				best = id
		return best
	return str(types[randi() % types.size()])


static func _pick_hp_heavy(types: Array, prefer_armor: bool) -> String:
	if types.is_empty():
		return DEFAULT_ENEMY_ID
	if not BalanceTable.is_loaded():
		return str(types[randi() % types.size()])
	if randf() < 0.62:
		var best: String = str(types[0])
		var best_h: float = -1.0
		for t in types:
			var id: String = str(t)
			var row: Dictionary = BalanceTable.get_enemy_row(id)
			var arch: String = str(row.get("archetype", "basic"))
			var hp_component: float = BalanceTable.get_enemy_hp(10, id)
			if prefer_armor and arch == "dense_armor":
				hp_component *= 1.35
			if hp_component > best_h:
				best_h = hp_component
				best = id
		return best
	return str(types[randi() % types.size()])


static func wave_editor_opts_from_wave(wave: Dictionary) -> Dictionary:
	var o: Dictionary = {}
	for k in ["editor_hp_mul", "editor_speed_mul", "boss_id"]:
		if wave_has(wave, k):
			o[k] = wave_get(wave, k, null)
	return o


static func wave_editor_opts_for_spawn(wave: Dictionary, spawn_index_1based: int, total_count: int) -> Dictionary:
	var out: Dictionary = wave_editor_opts_from_wave(wave)
	var entries: Array = enemy_entries_from_wave(wave)
	if entries.is_empty():
		return out
	var i_ent: int = clampi(spawn_index_1based - 1, 0, maxi(0, total_count - 1))
	var d: Dictionary = entries[i_ent % entries.size()] as Dictionary
	out["editor_speed_mul"] = maxf(0.05, float(d.get("editor_speed_mul", out.get("editor_speed_mul", 1.0))))
	out["editor_hp_mul"] = maxf(0.05, float(d.get("editor_hp_mul", out.get("editor_hp_mul", 1.0))))
	return out


static func _normalized_trait_name(raw: String) -> String:
	var t: String = raw.strip_edges().to_lower()
	match t:
		"swift", "fast":
			return "swift"
		"armor", "armored", "tank":
			return "armored"
		"shield", "shielded":
			return "shielded"
		"swarm", "horde":
			return "swarm"
		"phase", "phasing":
			return "phase"
		"volatile", "bomb":
			return "volatile"
		"regen", "regeneration":
			return "regen"
		"juggernaut", "elite":
			return "juggernaut"
		_:
			return t


static func _append_unique_trait(out: Array[String], seen: Dictionary, raw: String) -> void:
	var n: String = _normalized_trait_name(raw)
	if n.is_empty() or seen.has(n):
		return
	seen[n] = true
	out.append(n)


static func _traits_from_enemy_id(enemy_id: String) -> Array[String]:
	var out: Array[String] = []
	var eid: String = enemy_id.strip_edges()
	if eid.is_empty():
		return out
	if not BalanceTable.is_loaded():
		return out
	match BalanceTable.get_enemy_archetype(eid):
		"shielded":
			out.append("shielded")
		"thin_fast":
			out.append("swift")
		"overcharge_splitter":
			out.append("swarm")
		"corrosive_trail":
			out.append("regen")
		"resonance_pulse":
			out.append("armored")
		"glitch_echo":
			out.append("phase")
		"dense_armor":
			out.append("armored")
		"power_leech":
			out.append("regen")
		"volatile_bomb":
			out.append("volatile")
		"phase_shift":
			out.append("phase")
		"titan":
			out.append("juggernaut")
		_:
			pass
	return out


## Explicit [code]traits[/code] on the wave win; otherwise infer from enemy ids/archetypes used by this wave.
static func wave_traits_from_wave(wave: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var seen: Dictionary = {}
	var raw_traits: Variant = wave_get(wave, "traits", null)
	if raw_traits is Array:
		for t in raw_traits as Array:
			_append_unique_trait(out, seen, str(t))
	if not out.is_empty():
		return out
	var ids: Array = enemy_types_from_wave(wave)
	if ids.is_empty():
		var fallback_id: String = str(wave_get(wave, "enemy_id", "")).strip_edges()
		if not fallback_id.is_empty():
			ids.append(fallback_id)
	for item in ids:
		for tr in _traits_from_enemy_id(str(item)):
			_append_unique_trait(out, seen, tr)
	return out
