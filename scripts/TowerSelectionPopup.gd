extends Control

signal closed

const _MODE_TOWER := &"tower"
const _MODE_BUILD := &"build"
const _PLAYABLE_ON_ISO: Array[String] = [
	"T1", "T2", "T3", "T4", "T5", "T6", "T7", "T8", "T9", "T10",
]

const _TARGET_NAMES: Array[String] = [
	"First", "Last", "Strongest", "Weakest", "Boss", "Random", "Nearest",
]

@export var slide_offset_extra_px: float = 72.0
@export var slide_duration_sec: float = 0.28
## Columns in the build-at-cell tower picker (remaining slots flow to the next row).
@export_range(2, 8, 1) var build_grid_columns: int = 4
## Max fraction of viewport height used by this bottom sheet.
@export_range(0.20, 0.95, 0.01) var max_viewport_height_fraction: float = 0.34
## Dock as a smaller corner card instead of a full-width strip.
@export var dock_bottom_right_card: bool = true
## Match compact readability used by the level editor drawer.
@export_range(7, 14, 1) var compact_font_size: int = 9
## Build mode uses most space for tower choices; hide stats panel to avoid dead area.
@export var hide_left_panel_in_build_mode: bool = true
## Build mode uses a compact full-width bottom strip like arcade HUDs.
@export var build_mode_bottom_strip: bool = true
## Tower-selected mode also uses the compact bottom strip layout.
@export var tower_mode_bottom_strip: bool = true

@onready var _main_hbox: HBoxContainer = $MainHBox
@onready var _left_panel: PanelContainer = $MainHBox/LeftPanel
@onready var _right_panel: PanelContainer = $MainHBox/RightPanel
@onready var _icon_label: Label = $MainHBox/LeftPanel/LM/LVBox/IconPlate/IconLabel
@onready var _damage_bar: ProgressBar = $MainHBox/LeftPanel/LM/LVBox/DamageRow/DamageHBox/DamageBar
@onready var _damage_value: Label = $MainHBox/LeftPanel/LM/LVBox/DamageRow/DamageHBox/DamageValue
@onready var _range_bar: ProgressBar = $MainHBox/LeftPanel/LM/LVBox/RangeRow/RangeHBox/RangeBar
@onready var _range_value: Label = $MainHBox/LeftPanel/LM/LVBox/RangeRow/RangeHBox/RangeValue
@onready var _name_line: Label = $MainHBox/LeftPanel/LM/LVBox/NameLine
@onready var _target_line: Label = $MainHBox/LeftPanel/LM/LVBox/TargetLine
@onready var _footer_hint: Label = $MainHBox/LeftPanel/LM/LVBox/FooterHint
@onready var _stack_tower: GridContainer = $MainHBox/RightPanel/RM/RVBox/StackTower
@onready var _stack_build: VBoxContainer = $MainHBox/RightPanel/RM/RVBox/StackBuild
@onready var _btn_upgrade: Button = $MainHBox/RightPanel/RM/RVBox/StackTower/BtnUpgrade
@onready var _btn_sell: Button = $MainHBox/RightPanel/RM/RVBox/StackTower/BtnSell
@onready var _btn_target: Button = $MainHBox/RightPanel/RM/RVBox/StackTower/BtnTarget
@onready var _btn_close_tower: Button = $MainHBox/RightPanel/RM/RVBox/StackTower/BtnCloseTower
@onready var _build_scroll: ScrollContainer = $MainHBox/RightPanel/RM/RVBox/StackBuild/BuildScroll
@onready var _build_choices: GridContainer = $MainHBox/RightPanel/RM/RVBox/StackBuild/BuildScroll/BuildChoicesGrid
@onready var _btn_close_build: Button = $MainHBox/RightPanel/RM/RVBox/StackBuild/BtnCloseBuild

var _tower: Node2D
var _mode: StringName = _MODE_TOWER
var _build_cell: Vector2i = Vector2i(-1, -1)
var _rest_offset_top: float = 0.0
var _slide_tween: Tween


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_rest_offset_top = offset_top
	_apply_bar_styles()
	if _btn_upgrade:
		_btn_upgrade.pressed.connect(_on_upgrade_pressed)
	if _btn_sell:
		_btn_sell.pressed.connect(_on_sell_pressed)
	if _btn_target:
		_btn_target.pressed.connect(_on_target_cycle_pressed)
	if _btn_close_tower:
		_btn_close_tower.pressed.connect(dismiss)
	if _btn_close_build:
		_btn_close_build.pressed.connect(dismiss)
	if _main_hbox != null:
		_main_hbox.add_theme_constant_override("separation", 6)
	if get_viewport() != null and not get_viewport().size_changed.is_connected(_on_viewport_size_changed):
		get_viewport().size_changed.connect(_on_viewport_size_changed)
	_apply_viewport_layout()
	call_deferred("_connect_economy_refresh")


func _apply_bar_styles() -> void:
	var bg: StyleBoxFlat = StyleBoxFlat.new()
	bg.bg_color = Color(0.07, 0.06, 0.12, 0.92)
	bg.set_corner_radius_all(4)
	var fill_d: StyleBoxFlat = StyleBoxFlat.new()
	fill_d.bg_color = Color(0.25, 0.88, 0.95, 0.88)
	fill_d.set_corner_radius_all(4)
	var fill_r: StyleBoxFlat = StyleBoxFlat.new()
	fill_r.bg_color = Color(0.92, 0.32, 0.72, 0.82)
	fill_r.set_corner_radius_all(4)
	if _damage_bar:
		_damage_bar.add_theme_stylebox_override("background", bg)
		_damage_bar.add_theme_stylebox_override("fill", fill_d)
	if _range_bar:
		_range_bar.add_theme_stylebox_override("background", bg.duplicate())
		_range_bar.add_theme_stylebox_override("fill", fill_r)


func matches_build_cell(cell: Vector2i) -> bool:
	return _mode == _MODE_BUILD and _build_cell == cell


func dismiss() -> void:
	if _slide_tween != null:
		_slide_tween.kill()
	_slide_tween = create_tween()
	_slide_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_slide_tween.tween_property(self, "offset_top", _rest_offset_top + slide_offset_extra_px, slide_duration_sec * 0.85)
	_slide_tween.tween_callback(func():
		visible = false
		offset_top = _rest_offset_top
		_tower = null
		_build_cell = Vector2i(-1, -1)
		closed.emit()
	)


func _slide_in() -> void:
	if _slide_tween != null:
		_slide_tween.kill()
	offset_top = _rest_offset_top + slide_offset_extra_px
	_slide_tween = create_tween()
	_slide_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_slide_tween.tween_property(self, "offset_top", _rest_offset_top, slide_duration_sec)


func _connect_economy_refresh() -> void:
	var econ: Node = _get_economy()
	if econ and econ.has_signal("money_changed"):
		econ.money_changed.connect(_on_money_changed)


func _get_economy() -> Node:
	var scene: Node = get_tree().current_scene
	return scene.get_node_or_null("PlayerEconomy") if scene else null


func _get_iso_level() -> Node:
	var scene: Node = get_tree().current_scene
	return scene.get_node_or_null("IsoLevel") if scene else null


func _get_path_grid() -> Node:
	var scene: Node = get_tree().current_scene
	return scene.get_node_or_null("MapEditRoot/PathGrid") if scene else null


func _is_iso_context() -> bool:
	return _get_iso_level() != null


func _on_money_changed(_new_amount: int) -> void:
	if not visible:
		return
	if _mode == _MODE_TOWER:
		_refresh_upgrade_ui()
	elif _mode == _MODE_BUILD:
		_rebuild_build_buttons()


func present_for(tower: Node2D) -> void:
	_mode = _MODE_TOWER
	_build_cell = Vector2i(-1, -1)
	_tower = tower
	if _tower == null or not is_instance_valid(_tower):
		return
	if _stack_tower:
		_stack_tower.visible = true
	if _stack_build:
		_stack_build.visible = false
	if _left_panel != null:
		_left_panel.visible = not tower_mode_bottom_strip
	if _tower.has_method("get_balance_id"):
		var bid: String = str(_tower.call("get_balance_id"))
		_icon_label.text = _attack_glyph_for_balance_id(bid)
	else:
		_icon_label.text = "⌖"
	_set_left_tower_stats_visible(true)
	_refresh_tower_info_panel()
	_refresh_upgrade_ui()
	_refresh_sell_button()
	_refresh_target_button()
	if _footer_hint:
		_footer_hint.text = "MMB pan · wheel zoom · tap empty pad to build" if _is_iso_context() else "Waves: use map setup · tower upgrades below"
	visible = true
	_apply_viewport_layout()
	_slide_in()


func present_build_at_cell(cell: Vector2i) -> void:
	_mode = _MODE_BUILD
	_build_cell = cell
	_tower = null
	if _stack_tower:
		_stack_tower.visible = false
	if _stack_build:
		_stack_build.visible = true
	if _left_panel != null:
		_left_panel.visible = not (hide_left_panel_in_build_mode or build_mode_bottom_strip)
	_icon_label.text = "+"
	_set_left_tower_stats_visible(true)
	_name_line.text = "Build tower"
	_target_line.text = "Pad cell  (%d,  %d)" % [cell.x, cell.y]
	_damage_bar.value = 0.0
	_range_bar.value = 0.0
	_damage_value.text = "—"
	_range_value.text = "—"
	if _footer_hint:
		_footer_hint.text = "Pick a tower tile. Grayed out = not on this map’s allowlist or can’t afford."
	_rebuild_build_buttons()
	visible = true
	_apply_viewport_layout()
	_slide_in()


func _set_left_tower_stats_visible(on: bool) -> void:
	var dr: Node = get_node_or_null("MainHBox/LeftPanel/LM/LVBox/DamageRow")
	var rr: Node = get_node_or_null("MainHBox/LeftPanel/LM/LVBox/RangeRow")
	if dr:
		dr.visible = on
	if rr:
		rr.visible = on


func _refresh_tower_info_panel() -> void:
	if _tower == null or not is_instance_valid(_tower):
		return
	var dmin: int = 2
	var dmax: int = 3
	if "projectile_damage_min" in _tower:
		dmin = int(_tower.projectile_damage_min)
		dmax = int(_tower.projectile_damage_max)
	elif "damage_min" in _tower:
		dmin = int(_tower.damage_min)
		dmax = int(_tower.damage_max)
	if dmin <= 0 and dmax <= 0:
		_damage_value.text = "beam / buff"
		_damage_bar.max_value = 10.0
		_damage_bar.value = 0.0
	else:
		var avg: float = (float(dmin) + float(dmax)) * 0.5
		_damage_value.text = "%d–%d" % [dmin, dmax]
		_damage_bar.max_value = 10.0
		_damage_bar.value = clampf(avg, 0.0, 10.0)
	var tiles: float = _range_tiles_from_tower(_tower)
	_range_bar.max_value = 9.0
	_range_bar.value = clampf(tiles, 0.0, 9.0)
	_range_value.text = "%.1f" % tiles
	if _tower.has_method("get_display_name"):
		var dn: String = str(_tower.call("get_display_name"))
		if _tower.has_method("has_gunner_upgrade_track") and bool(_tower.call("has_gunner_upgrade_track")):
			var gl: int = maxi(1, int(_tower.call("get_gunner_level")))
			_name_line.text = "%s  ·  Lv %d/3" % [dn, gl]
		else:
			_name_line.text = dn
	else:
		_name_line.text = "Tower"
	var ti: int = 0
	if _tower.has_method("get_targeting_index"):
		ti = clampi(int(_tower.call("get_targeting_index")), 0, _TARGET_NAMES.size() - 1)
	_target_line.text = "Targeting: %s" % _TARGET_NAMES[ti]


func _range_tiles_from_tower(tower: Object) -> float:
	if tower == null:
		return 0.0
	if tower.has_method("get_range_tiles_for_ui"):
		return float(tower.call("get_range_tiles_for_ui"))
	if "range_px" in tower:
		return float(tower.range_px) / 32.0
	if tower.has_method("_tile_px") and "attack_range" in tower:
		var ts: float = float(tower.call("_tile_px"))
		if ts > 0.001:
			return float(tower.attack_range) / ts
	if "attack_range" in tower:
		return float(tower.attack_range) / 64.0
	return 0.0


func _refresh_target_button() -> void:
	if _btn_target == null or _tower == null or not is_instance_valid(_tower):
		return
	var ti: int = 0
	if _tower.has_method("get_targeting_index"):
		ti = clampi(int(_tower.call("get_targeting_index")), 0, _TARGET_NAMES.size() - 1)
	_btn_target.text = "Target: %s ▶" % _TARGET_NAMES[ti]


func _refresh_sell_button() -> void:
	if _btn_sell == null:
		return
	if not _is_iso_context():
		_btn_sell.disabled = true
		_btn_sell.text = "Sell"
		_btn_sell.tooltip_text = "Sell is available on the iso battlefield."
		return
	var il: Node = _get_iso_level()
	var can: bool = il != null and il.has_method("is_run_active") and bool(il.call("is_run_active"))
	_btn_sell.disabled = not can
	_btn_sell.text = "Sell"
	if not can:
		_btn_sell.tooltip_text = "Start a run to sell towers."
	else:
		_btn_sell.tooltip_text = "Refund ~55% of build + upgrades."


func _on_target_cycle_pressed() -> void:
	if _tower == null or not is_instance_valid(_tower):
		return
	if not _tower.has_method("get_targeting_index") or not _tower.has_method("set_targeting_mode"):
		return
	var cur: int = clampi(int(_tower.call("get_targeting_index")), 0, _TARGET_NAMES.size() - 1)
	var nxt: int = (cur + 1) % _TARGET_NAMES.size()
	_tower.call("set_targeting_mode", nxt)
	_refresh_tower_info_panel()
	_refresh_target_button()


func _on_sell_pressed() -> void:
	if _tower == null or not is_instance_valid(_tower):
		return
	var il: Node = _get_iso_level()
	if il == null or not il.has_method("try_sell_tower"):
		return
	if bool(il.call("try_sell_tower", _tower)):
		dismiss()


func _is_playable_on_iso(tower_id: String) -> bool:
	var tid: String = str(tower_id)
	for s in _PLAYABLE_ON_ISO:
		if str(s) == tid:
			return true
	return false


func _allowed_tower_ids_for_sheet() -> Array[String]:
	var raw: Array[String] = []
	var pg: Node = _get_path_grid()
	if pg == null:
		raw.append("T1")
		return _dedupe_canonical_tower_ids(raw)
	var ld: Variant = pg.get("map_level_data")
	if ld is Dictionary:
		var at: Variant = (ld as Dictionary).get("allowed_tower_ids", [])
		if at is Array and not (at as Array).is_empty():
			for x in at as Array:
				raw.append(str(x))
			return _dedupe_canonical_tower_ids(raw)
	for s in LevelData.default_allowed_towers():
		raw.append(str(s))
	return _dedupe_canonical_tower_ids(raw)


func _dedupe_canonical_tower_ids(ids: Array[String]) -> Array[String]:
	var seen: Dictionary = {}
	var out: Array[String] = []
	for tid in ids:
		var s: String = str(tid)
		if s == "basic_gunner":
			s = "T1"
		var n: String = IsoTowerRuntime.normalize_id(s)
		if seen.has(n):
			continue
		seen[n] = true
		out.append(s)
	return out


func _tower_display_name(tower_id: String) -> String:
	if tower_id == "basic_gunner":
		return "%s (legacy id)" % IsoTowerRuntime.display_name("T1")
	var norm: String = IsoTowerRuntime.normalize_id(tower_id)
	if BalanceTable.is_loaded():
		var row: Dictionary = BalanceTable.get_tower(norm)
		if not row.is_empty():
			return "%s — %s" % [tower_id, str(row.get("name", tower_id))]
	return "%s — %s" % [tower_id, IsoTowerRuntime.display_name(tower_id)]


func _tower_cost_for_id(tower_id: String, lvl: Node) -> int:
	if BalanceTable.is_loaded():
		var row: Dictionary = BalanceTable.get_tower(IsoTowerRuntime.normalize_id(tower_id))
		if not row.is_empty():
			return maxi(1, int(row.get("base_cost", 150)))
	return IsoTowerRuntime.base_cost_gold(tower_id)


func _attack_glyph_for_balance_id(balance_id: String) -> String:
	var atk: String = IsoTowerRuntime.attack_kind(balance_id)
	match atk:
		"homing", "minigun":
			return "•"
		"rail":
			return "|"
		"flak":
			return "*"
		"cryo":
			return "◎"
		"tesla":
			return "^"
		"mortar":
			return "v"
		"laser":
			return "="
		"relay":
			return "+"
		"pierce":
			return ">"
		_:
			return "?"


func _build_sheet_sort_key(tower_id: String) -> int:
	var s: String = str(tower_id)
	if s == "basic_gunner":
		s = "T1"
	var n: String = IsoTowerRuntime.normalize_id(s)
	if n.begins_with("T") and n.length() >= 2:
		var tail: String = n.substr(1)
		if tail.is_valid_int():
			return 100 + int(tail)
	return 500


func _tower_build_grid_label(tower_id: String, cost: int, playable: bool) -> String:
	var canon: String = "T1" if tower_id == "basic_gunner" else tower_id
	var title: String = IsoTowerRuntime.display_name(canon)
	var tags: String = _counter_tags_display_for_tower(canon)
	if not playable:
		return "WIP\n%s\n%s" % [title, tags]
	return "%s\n$%d\n%s" % [title, cost, tags]


func _counter_tags_for_tower(tower_id: String) -> Array[String]:
	var out: Array[String] = []
	var atk: String = IsoTowerRuntime.attack_kind(tower_id)
	match atk:
		"homing", "minigun":
			out.append("FAST")
		"rail", "pierce", "laser":
			out.append("ARMORED")
		"flak", "mortar":
			out.append("SWARM")
		"cryo", "tesla", "relay":
			out.append("SHIELD")
		_:
			out.append("GEN")
	return out


func _counter_tags_display_for_tower(tower_id: String) -> String:
	return "[" + ",".join(_counter_tags_for_tower(tower_id)) + "]"


func _rebuild_build_buttons() -> void:
	if _build_choices == null:
		return
	for c in _build_choices.get_children():
		c.queue_free()
	var pg: Node = _get_path_grid()
	var econ: Node = _get_economy()
	var lvl: Node = _get_iso_level()
	var ids: Array[String] = _allowed_tower_ids_for_sheet()
	if ids.is_empty():
		ids.append("T1")
	ids.sort_custom(func(a: String, b: String) -> bool:
		return _build_sheet_sort_key(a) < _build_sheet_sort_key(b)
	)
	var strip_build: bool = _mode == _MODE_BUILD and build_mode_bottom_strip
	_build_choices.columns = clampi(build_grid_columns, 2, 8)
	for tid in ids:
		var allowed_on_map: bool = true
		if pg and pg.has_method("is_tower_build_allowed"):
			allowed_on_map = bool(pg.call("is_tower_build_allowed", tid))
		var playable: bool = _is_playable_on_iso(tid)
		var cost: int = _tower_cost_for_id(tid, lvl)
		var can_pay: bool = true
		if econ and econ.has_method("can_afford"):
			can_pay = econ.can_afford(cost)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(62, 32) if strip_build else Vector2(74, 42)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", compact_font_size)
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.clip_text = true
		btn.text = _tower_build_grid_label(tid, cost, playable)
		var full_name: String = _tower_display_name(tid)
		var counters: String = _counter_tags_display_for_tower(tid)
		if playable:
			btn.disabled = not allowed_on_map or not can_pay
			if not allowed_on_map:
				btn.tooltip_text = "%s\nCounters: %s\nNot on this map’s tower allowlist." % [full_name, counters]
			elif not can_pay:
				btn.tooltip_text = "%s\nCounters: %s\nNeed $%d (can’t afford)." % [full_name, counters, cost]
			else:
				btn.tooltip_text = "%s\nCounters: %s\nTap to build at this pad." % [full_name, counters]
			var capture: String = tid
			btn.pressed.connect(func(): _on_build_tower_pressed(capture))
		else:
			btn.disabled = true
			btn.tooltip_text = "%s\nCounters: %s\nNot implemented on iso yet." % [full_name, counters]
		_build_choices.add_child(btn)
	if strip_build:
		_build_choices.columns = clampi(_build_choices.get_child_count(), 6, 12)


func _on_viewport_size_changed() -> void:
	_apply_viewport_layout()


func _apply_viewport_layout() -> void:
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var vs: Vector2 = vp.get_visible_rect().size
	if vs.x < 8.0 or vs.y < 8.0:
		return
	var compact: bool = vs.x <= 900.0 or vs.y <= 620.0
	var frac: float = clampf(max_viewport_height_fraction, 0.20, 0.95)
	var is_build: bool = _mode == _MODE_BUILD
	var strip_build: bool = is_build and build_mode_bottom_strip
	var strip_tower: bool = (not is_build) and tower_mode_bottom_strip
	var strip_mode: bool = strip_build or strip_tower
	var target_h: float = clampf(vs.y * frac, 118.0, vs.y - 12.0)
	if is_build:
		target_h = clampf(target_h + 22.0, 140.0, vs.y - 12.0)
	else:
		target_h = clampf(target_h - 8.0, 108.0, vs.y - 12.0)
	if strip_mode:
		anchor_left = 0.0
		anchor_right = 1.0
		if strip_build:
			target_h = clampf(vs.y * 0.18, 88.0, 120.0)
		else:
			target_h = clampf(vs.y * 0.14, 74.0, 96.0)
		offset_left = 10.0
		offset_right = -10.0
	elif dock_bottom_right_card:
		anchor_left = 1.0
		anchor_right = 1.0
		var card_w: float = 0.0
		if is_build:
			card_w = clampf(vs.x * 0.58, 290.0, 460.0)
		else:
			card_w = clampf(vs.x * 0.34, 220.0, 320.0)
		offset_left = -card_w - 8.0
		offset_right = -8.0
	else:
		anchor_left = 0.0
		anchor_right = 1.0
		offset_left = 8.0
		offset_right = -8.0
	offset_top = -target_h
	offset_bottom = 8.0
	_rest_offset_top = offset_top
	if _left_panel != null and _right_panel != null:
		if strip_mode or (is_build and hide_left_panel_in_build_mode):
			_left_panel.custom_minimum_size.x = 0.0
			_right_panel.custom_minimum_size.x = 230.0 if compact else 280.0
		else:
			if compact:
				_left_panel.custom_minimum_size.x = 98.0
				_right_panel.custom_minimum_size.x = 164.0
			else:
				_left_panel.custom_minimum_size.x = 110.0
				_right_panel.custom_minimum_size.x = 178.0
	_apply_compact_typography(compact)
	var btn_h: float = 20.0 if compact else 22.0
	if strip_tower:
		btn_h = 18.0 if compact else 20.0
	var btn_font: int = compact_font_size
	for b: Button in [_btn_upgrade, _btn_sell, _btn_target, _btn_close_tower, _btn_close_build]:
		if b == null:
			continue
		b.custom_minimum_size.y = btn_h
		b.add_theme_font_size_override("font_size", btn_font)
		if strip_tower:
			b.custom_minimum_size.x = 64.0
	if _stack_tower != null:
		_stack_tower.columns = 4 if strip_tower else 2
	if _build_scroll != null:
		if strip_build:
			_build_scroll.custom_minimum_size.y = clampf(target_h - 24.0, 56.0, 96.0)
			_build_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		else:
			_build_scroll.custom_minimum_size.y = clampf(target_h * 0.62, 82.0, 170.0)
			_build_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	if _build_choices != null:
		var cols: int = clampi(build_grid_columns, 2, 8)
		if strip_build:
			cols = clampi(_build_choices.get_child_count(), 6, 12)
		elif is_build:
			cols = clampi(cols, 3, 5)
		else:
			cols = clampi(cols, 2, 3)
		_build_choices.columns = cols


func _apply_compact_typography(compact: bool) -> void:
	var base: int = compact_font_size
	var hint: int = max(7, base - 1)
	var title: int = base + 1
	for n in find_children("*", "", true, false):
		if n is Button:
			var b: Button = n as Button
			b.add_theme_font_size_override("font_size", base)
			if b.custom_minimum_size.x <= 0.0:
				b.custom_minimum_size.x = 72.0
		elif n is Label:
			var l: Label = n as Label
			var fsz: int = base
			if l == _name_line:
				fsz = title
			elif l == _footer_hint or l == _target_line:
				fsz = hint
			l.add_theme_font_size_override("font_size", fsz)
		elif n is ProgressBar:
			(n as ProgressBar).custom_minimum_size.y = 10.0 if compact else 12.0
		elif n is GridContainer:
			(n as GridContainer).add_theme_constant_override("h_separation", 4 if compact else 6)
			(n as GridContainer).add_theme_constant_override("v_separation", 4 if compact else 6)
	if _mode == _MODE_TOWER and tower_mode_bottom_strip:
		if _main_hbox != null:
			_main_hbox.add_theme_constant_override("separation", 0)
		if _stack_tower != null:
			_stack_tower.add_theme_constant_override("h_separation", 4 if compact else 6)
			_stack_tower.add_theme_constant_override("v_separation", 4 if compact else 6)
	else:
		if _main_hbox != null:
			_main_hbox.add_theme_constant_override("separation", 6)
		if _stack_tower != null:
			_stack_tower.add_theme_constant_override("h_separation", 6 if compact else 8)
			_stack_tower.add_theme_constant_override("v_separation", 6 if compact else 8)


func _on_build_tower_pressed(tower_id: String) -> void:
	var lvl: Node = _get_iso_level()
	if lvl == null or not lvl.has_method("try_build_tower_at_cell"):
		return
	if bool(lvl.call("try_build_tower_at_cell", _build_cell, tower_id)):
		dismiss()


func _refresh_upgrade_ui() -> void:
	if _btn_upgrade == null:
		return
	if _tower == null or not is_instance_valid(_tower):
		return
	if _tower.has_method("has_gunner_upgrade_track") and not bool(_tower.call("has_gunner_upgrade_track")):
		_btn_upgrade.disabled = true
		_btn_upgrade.text = "—"
		_btn_upgrade.tooltip_text = "This tower has no upgrade track."
		return
	if not _tower.has_method("get_gunner_upgrade_cost"):
		_btn_upgrade.disabled = true
		_btn_upgrade.text = "Upgrade"
		_btn_upgrade.tooltip_text = ""
		return
	var cost: int = int(_tower.call("get_gunner_upgrade_cost"))
	var lv: int = 1
	if _tower.has_method("get_gunner_level"):
		lv = maxi(1, int(_tower.call("get_gunner_level")))
	if cost <= 0:
		_btn_upgrade.disabled = true
		_btn_upgrade.text = "MAX Lv%d" % lv
		_btn_upgrade.tooltip_text = "Maximum upgrade."
	else:
		var econ: Node = _get_economy()
		var can_afford: bool = true
		if econ and econ.has_method("can_afford"):
			can_afford = econ.can_afford(cost)
		_btn_upgrade.disabled = not can_afford
		_btn_upgrade.text = "Upgrade  $%d" % cost
		_btn_upgrade.tooltip_text = "Next level stats."


func _on_upgrade_pressed() -> void:
	if _tower == null or not is_instance_valid(_tower):
		return
	if not _tower.has_method("try_upgrade_gunner"):
		return
	if _tower.try_upgrade_gunner():
		_refresh_tower_info_panel()
		_refresh_upgrade_ui()
