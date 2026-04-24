extends RefCounted
class_name IsoTowerRuntime
## Baseline stats + attack wiring for iso towers (aligns with [code]balance_reference.json[/code] ids [code]T1[/code]–[code]T10[/code]).
## [code]basic_gunner[/code] is treated as [code]T1[/code] for placement / saves.

## id -> row. attack: homing | rail | flak | cryo (field) | tesla | minigun | mortar | laser | relay | pierce
static var _ROWS: Dictionary = {}


static func _ensure() -> void:
	if not _ROWS.is_empty():
		return
	_ROWS = {
		"T1": {
			"name": "Machine Gunner", "range_tiles": 4.0, "fire_hz": 5.0, "dmg_min": 2, "dmg_max": 3,
			"struct": 8, "turn": 14.4, "proj_scale": 0.4, "attack": "homing", "proj_speed": 420.0,
			"primary": Color(0.08, 1.0, 0.98), "accent": Color(1.0, 0.08, 0.92), "hot": Color(1.0, 0.92, 0.22),
		},
		"T2": {
			"name": "Rail Sniper", "range_tiles": 7.5, "fire_hz": 0.72, "dmg_min": 22, "dmg_max": 30,
			"struct": 24, "turn": 9.0, "proj_scale": 0.55, "attack": "rail", "proj_speed": 2200.0,
			"primary": Color(0.12, 0.72, 1.0), "accent": Color(0.05, 0.22, 1.0), "hot": Color(0.95, 1.0, 0.45),
		},
		"T3": {
			"name": "Flak Battery", "range_tiles": 5.5, "fire_hz": 0.58, "dmg_min": 4, "dmg_max": 7,
			"struct": 14, "turn": 11.0, "proj_scale": 0.5, "attack": "flak", "proj_speed": 280.0,
			"primary": Color(1.0, 0.38, 0.02), "accent": Color(1.0, 0.95, 0.12), "hot": Color(1.0, 0.25, 0.05),
		},
		"T4": {
			"name": "Cryo Projector", "range_tiles": 5.0, "fire_hz": 1.95, "dmg_min": 2, "dmg_max": 4,
			"struct": 10, "turn": 12.0, "proj_scale": 0.42, "attack": "cryo", "proj_speed": 340.0,
			"primary": Color(0.12, 0.95, 1.0), "accent": Color(0.55, 1.0, 1.0), "hot": Color(0.75, 1.0, 1.0),
		},
		"T5": {
			"name": "Tesla Coil", "range_tiles": 4.8, "fire_hz": 1.15, "dmg_min": 3, "dmg_max": 6,
			"struct": 12, "turn": 18.0, "proj_scale": 0.35, "attack": "tesla", "proj_speed": 0.0,
			"primary": Color(0.62, 0.12, 1.0), "accent": Color(1.0, 0.35, 1.0), "hot": Color(1.0, 0.55, 1.0),
		},
		"T6": {
			"name": "Minigun Nest", "range_tiles": 4.2, "fire_hz": 12.0, "dmg_min": 1, "dmg_max": 2,
			"struct": 6, "turn": 22.0, "proj_scale": 0.22, "attack": "minigun", "proj_speed": 560.0,
			"primary": Color(1.0, 0.72, 0.05), "accent": Color(1.0, 0.28, 0.05), "hot": Color(1.0, 1.0, 0.35),
		},
		"T7": {
			"name": "Mortar", "range_tiles": 6.5, "fire_hz": 0.32, "dmg_min": 10, "dmg_max": 16,
			"struct": 18, "turn": 7.0, "proj_scale": 0.55, "attack": "mortar", "proj_speed": 0.0,
			"primary": Color(0.18, 1.0, 0.28), "accent": Color(0.08, 0.48, 0.12), "hot": Color(1.0, 1.0, 0.22),
		},
		"T8": {
			"name": "Focus Laser", "range_tiles": 5.2, "fire_hz": 0.0, "dmg_min": 0, "dmg_max": 0,
			"struct": 0, "turn": 15.0, "proj_scale": 0.0, "attack": "laser", "proj_speed": 0.0,
			"primary": Color(1.0, 0.08, 0.22), "accent": Color(1.0, 0.45, 0.82), "hot": Color(1.0, 0.88, 0.95),
		},
		"T9": {
			"name": "Relay Hub", "range_tiles": 3.8, "fire_hz": 0.55, "dmg_min": 0, "dmg_max": 0,
			"struct": 0, "turn": 6.0, "proj_scale": 0.0, "attack": "relay", "proj_speed": 0.0,
			"primary": Color(0.12, 1.0, 0.62), "accent": Color(0.05, 0.82, 0.42), "hot": Color(1.0, 1.0, 0.55),
		},
		"T10": {
			"name": "Piercing Rail", "range_tiles": 6.0, "fire_hz": 0.88, "dmg_min": 8, "dmg_max": 14,
			"struct": 16, "turn": 10.0, "proj_scale": 0.48, "attack": "pierce", "proj_speed": 1800.0,
			"primary": Color(0.88, 0.55, 1.0), "accent": Color(0.22, 0.38, 1.0), "hot": Color(1.0, 0.95, 0.35),
		},
	}


static func normalize_id(tower_id: String) -> String:
	var t: String = str(tower_id).strip_edges()
	if t == "basic_gunner":
		return "T1"
	return t


static func row(tower_id: String) -> Dictionary:
	_ensure()
	return _ROWS.get(normalize_id(tower_id), _ROWS["T1"]) as Dictionary


static func base_cost_gold(tower_id: String) -> int:
	if BalanceTable.is_loaded():
		var d: Dictionary = BalanceTable.get_tower(normalize_id(tower_id))
		if not d.is_empty():
			return maxi(1, int(d.get("base_cost", 150)))
	var r: Dictionary = row(tower_id)
	match normalize_id(tower_id):
		"T1":
			return 150
		"T2":
			return 220
		"T3":
			return 280
		"T4":
			return 240
		"T5":
			return 320
		"T6":
			return 260
		"T7":
			return 340
		"T8":
			return 300
		"T9":
			return 400
		"T10":
			return 360
		_:
			return 150


static func attack_kind(tower_id: String) -> String:
	return str(row(tower_id).get("attack", "homing"))


static func display_name(tower_id: String) -> String:
	return str(row(tower_id).get("name", tower_id))


const SCN_HOMING: PackedScene = preload("res://scenes/iso/IsoProjectile.tscn")
const SCN_RAIL: PackedScene = preload("res://scenes/iso/IsoProjectileRail.tscn")
const SCN_FLAK: PackedScene = preload("res://scenes/iso/IsoFlakShell.tscn")
const SCN_MORTAR: PackedScene = preload("res://scenes/iso/IsoMortarShell.tscn")
const SCN_PIERCE: PackedScene = preload("res://scenes/iso/IsoProjectilePierce.tscn")


static func projectile_scene_for(attack: String) -> PackedScene:
	match str(attack):
		"rail":
			return SCN_RAIL
		"flak":
			return SCN_FLAK
		"cryo":
			return null
		"minigun", "homing", "tesla":
			return SCN_HOMING
		"mortar":
			return SCN_MORTAR
		"pierce":
			return SCN_PIERCE
		"laser", "relay":
			return null
		_:
			return SCN_HOMING


static func dim_color(c: Color, m: float = 0.52) -> Color:
	return Color(
		clampf(c.r * m, 0.0, 1.0),
		clampf(c.g * m, 0.0, 1.0),
		clampf(c.b * m, 0.0, 1.0),
		clampf(c.a * 0.55, 0.0, 1.0)
	)


## Multiply onto projectile visuals so each balance id reads clearly in flight.
static func projectile_tint_for_balance(balance_id: String) -> Color:
	var r: Dictionary = row(balance_id)
	var c: Color = (r.get("primary", Color(0.9, 0.95, 1.0)) as Color)
	c.r = clampf(c.r * 1.22, 0.12, 1.0)
	c.g = clampf(c.g * 1.18, 0.12, 1.0)
	c.b = clampf(c.b * 1.22, 0.12, 1.0)
	c.a = 1.0
	return c
