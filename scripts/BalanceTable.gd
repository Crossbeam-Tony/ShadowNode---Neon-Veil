extends Node

## Loads `res://data/balance_reference.json` and evaluates HP/reward formulas from docs/BALANCE_FOUNDATION.md

const DATA_PATH: String = "res://data/balance_reference.json"

## Boss scaling on top of grunt HP/reward (see BALANCE_FOUNDATION.md).
const BOSS_HP_LEVEL_TERM: float = 0.012
const BOSS_REWARD_LEVEL_TERM: float = 0.008
const REWARD_GRUNT_POW: float = 0.88
const GRUNT_HP_BASE: float = 120.0
const GRUNT_REWARD_BASE: float = 24.0

var _m_base: float = 1.065
var _enemies: Dictionary = {}
var _bosses: Dictionary = {}
var _towers: Array = []
var _loaded: bool = false

func _ready() -> void:
	_load_json()

func _load_json() -> void:
	var f: FileAccess = FileAccess.open(DATA_PATH, FileAccess.READ)
	if f == null:
		push_error("BalanceTable: could not open %s" % DATA_PATH)
		return
	var txt: String = f.get_as_text()
	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("BalanceTable: invalid JSON root")
		return
	var d: Dictionary = parsed
	if d.has("level_multiplier") and d["level_multiplier"] is Dictionary:
		_m_base = float((d["level_multiplier"] as Dictionary).get("base", 1.035))
	for item in d.get("enemies", []):
		if item is Dictionary and (item as Dictionary).has("id"):
			var row: Dictionary = item as Dictionary
			_enemies[str(row["id"])] = row
	for item in d.get("bosses", []):
		if item is Dictionary and (item as Dictionary).has("id"):
			var brow: Dictionary = item as Dictionary
			_bosses[str(brow["id"])] = brow
	_towers = d.get("towers", [])
	_loaded = true

func is_loaded() -> bool:
	return _loaded

func level_multiplier(L: int) -> float:
	L = clampi(L, 1, 100)
	return pow(_m_base, float(L - 1))

func hp_grunt(L: int) -> int:
	return int(round(GRUNT_HP_BASE * level_multiplier(L)))

func reward_grunt(L: int) -> int:
	var M: float = level_multiplier(L)
	return int(round(GRUNT_REWARD_BASE * pow(M, REWARD_GRUNT_POW)))

func get_enemy_row(enemy_id: String) -> Dictionary:
	return _enemies.get(enemy_id, _enemies.get("S1", {})) as Dictionary

func get_enemy_hp(L: int, enemy_id: String) -> int:
	var row: Dictionary = get_enemy_row(enemy_id)
	var hp_mul: float = float(row.get("hp_mul", 1.0))
	return int(round(float(hp_grunt(L)) * hp_mul))

func get_enemy_reward(L: int, enemy_id: String) -> int:
	var row: Dictionary = get_enemy_row(enemy_id)
	var r_mul: float = float(row.get("reward_mul", 1.0))
	var tag: float = float(row.get("balance_tag", 1.0))
	return int(round(float(reward_grunt(L)) * r_mul * tag))

func get_enemy_speed_mul(enemy_id: String) -> float:
	var row: Dictionary = get_enemy_row(enemy_id)
	return float(row.get("speed_mul", 1.0))

## When true, iso worms skip per-spawn-wave HP compounding for this enemy id (JSON [code]ignore_wave_hp_scale[/code]).
func enemy_ignores_wave_hp_scale(enemy_id: String) -> bool:
	var row: Dictionary = get_enemy_row(enemy_id)
	return bool(row.get("ignore_wave_hp_scale", false))


func get_enemy_archetype(enemy_id: String) -> String:
	var row: Dictionary = get_enemy_row(enemy_id)
	return str(row.get("archetype", "basic"))


## Flat damage subtracted after hit location / type multipliers (Enemy Sheet v1).
func get_enemy_armor(enemy_id: String) -> int:
	var row: Dictionary = get_enemy_row(enemy_id)
	return maxi(0, int(row.get("armor", 0)))


func get_enemy_flying(enemy_id: String) -> bool:
	var row: Dictionary = get_enemy_row(enemy_id)
	return bool(row.get("flying", false))


## Enemy Sheet v1 tier: "S" | "M" | "L" | "XL" (or from row; "XS" id uses [member get_enemy_tier] for display as fragment).
func get_enemy_tier(enemy_id: String) -> String:
	return str(get_enemy_row(enemy_id).get("tier", "S"))


func get_enemy_display_name(enemy_id: String) -> String:
	var row: Dictionary = get_enemy_row(enemy_id)
	var n: String = str(row.get("name", "")).strip_edges()
	if n.is_empty():
		return enemy_id
	return n


## For [overcharge_splitter]: how many add spawns on death (L4 van = 2; legacy default 3 if omitted).
func get_split_arm_count(enemy_id: String) -> int:
	var row: Dictionary = get_enemy_row(enemy_id)
	if str(row.get("archetype", "")) != "overcharge_splitter":
		return 0
	if row.has("split_arm_count"):
		return maxi(1, int(row.get("split_arm_count", 3)))
	return 3

func get_boss_row(boss_id: String) -> Dictionary:
	return _bosses.get(boss_id, {}) as Dictionary

func get_boss_hp(L: int, boss_id: String) -> int:
	var row: Dictionary = get_boss_row(boss_id)
	if row.is_empty():
		return hp_grunt(L)
	var mul: float = float(row.get("boss_hp_mul", 30.0))
	var extra: float = 1.0 + BOSS_HP_LEVEL_TERM * float(L - 1)
	return int(round(float(hp_grunt(L)) * mul * extra))

func get_boss_reward(L: int, boss_id: String) -> int:
	var row: Dictionary = get_boss_row(boss_id)
	if row.is_empty():
		return reward_grunt(L)
	var mul: float = float(row.get("boss_reward_mul", 20.0))
	var extra: float = 1.0 + BOSS_REWARD_LEVEL_TERM * float(L - 1)
	return int(round(float(reward_grunt(L)) * mul * extra))

func get_tower(tower_id: String) -> Dictionary:
	for t in _towers:
		if t is Dictionary and str((t as Dictionary).get("id", "")) == tower_id:
			return t as Dictionary
	return {}
