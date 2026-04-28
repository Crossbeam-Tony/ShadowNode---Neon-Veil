extends CanvasLayer
## Map loop: randomize path → save as new → edit pads/decor/waves → save → **Play** → place towers → **Start wave**.
## [method hud_prepare_for_iso_play] runs before iso Play (wave dock → [PathGrid] + iso walkway snapshot). [method hud_flush_waves_to_path_grid] runs before each Start wave.

signal edit_mode_changed(mode: String)

@export var path_grid_path: NodePath = ^"../../MapEditRoot/PathGrid"
## Scene with [IsoLevel] (e.g. [code]Main.tscn[/code]). Map JSON is written to [member pending_iso_map_file] first.
@export var iso_play_scene: String = "res://scenes/Main.tscn"
## Must match [constant IsoLevel.PENDING_ISO_MAP_FILE] on the iso side.
@export var pending_iso_map_file: String = "user://pending_iso_map.json"
## Parent of [PathGrid], [PlayerEconomy], etc. ([code]Main[/code] and editor UIs that embed the same systems).
@export var scene_root_path: NodePath = ^"../.."
## On [code]Main[/code] set to [code]../../IsoHUD[/code]; map-only scenes may leave empty.
@export var hud_relative_path: NodePath = NodePath()
## Optional fallback when no [member scene_root_path]/IsoLevel exists (legacy map-only scenes).
@export var placement_relative_path: NodePath = NodePath()
## When true, menu panel docks to the bottom of the viewport (e.g. on [code]Main[/code]).
@export var use_bottom_dock_layout: bool = false
## Pushed above the in-game bottom HUD (e.g. [member reserve_bottom_px] ≈ 112 on [code]Main[/code]).
@export var reserve_bottom_px: float = 0.0
## On [code]Main[/code]: write map JSON and call [method IsoLevel.rebuild_from_menu_map_dictionary] instead of changing scene.
@export var apply_iso_to_battlefield_in_place: bool = false
const LIB_PATH := "user://map_library.json"
## Remember which library map the Map editor was using (so we do not always re-open slot 0 after restart).
const EDITOR_LAST_SLOT_PATH: String = "user://map_editor_last_slot.json"


## Resolves the dimetric [PathGrid] from [member path_grid_path] with [member scene_root_path] fallbacks (fixes hidden dock / bad export in some scenes).
func _get_path_grid() -> Node:
	if not path_grid_path.is_empty():
		var n0: Node = get_node_or_null(path_grid_path)
		if n0 != null and is_instance_valid(n0):
			return n0
	var root: Node = get_node_or_null(scene_root_path)
	if root:
		var g0: Node = root.get_node_or_null("MapEditRoot/PathGrid")
		if g0 != null and is_instance_valid(g0):
			return g0
	return get_node_or_null("../../MapEditRoot/PathGrid")

@onready var button_generate: Button = $"Panel/VBox/GenerateButton"
@onready var panel: PanelContainer = $"Panel"
@onready var vbox: VBoxContainer = $"Panel/VBox"
var menu_scroll: ScrollContainer
@onready var button_save_as_new: Button = $"Panel/VBox/SaveAsNewButton"
@onready var button_save_current: Button = $"Panel/VBox/SaveCurrentButton"
@onready var map_library_label: Label = $"Panel/VBox/MapLibraryLabel"
@onready var wave_dock_block: VBoxContainer = $"Panel/VBox/WaveDockBlock"
@onready var name_edit: LineEdit = $"Panel/VBox/RenameRow/NameEdit"
@onready var button_rename: Button = $"Panel/VBox/RenameRow/RenameButton"
@onready var button_delete: Button = $"Panel/VBox/DeleteButton"
@onready var button_up: Button = $"Panel/VBox/MoveRow/MoveUpButton"
@onready var button_down: Button = $"Panel/VBox/MoveRow/MoveDownButton"
@onready var button_edit_off: Button = $"Panel/VBox/EditRow/EditOffButton"
@onready var button_edit_locator: Button = $"Panel/VBox/EditRow/EditLocatorButton"
@onready var button_edit_decor: Button = $"Panel/VBox/EditRow/EditDecorButton"
@onready var wave_gap_spin: SpinBox = $"Panel/VBox/WaveDockBlock/WaveGapRow/WaveGapSpin"
@onready var wave_count_spin: SpinBox = $"Panel/VBox/WaveDockBlock/WaveCountRow/WaveCountSpin"
@onready var starting_cash_spin: SpinBox = $"Panel/VBox/WaveDockBlock/StartingCashRow/StartingCashSpin"
@onready var check_fill_locators: CheckBox = $"Panel/VBox/WaveDockBlock/FillLocatorsRow/FillLocatorsCheck"
@onready var wave_rows_vbox: VBoxContainer = $"Panel/VBox/WaveDockBlock/WaveScroll/WaveRowsVBox"

var _maps: Array = []
var _current_map_index: int = -1
var _edit_mode: String = "none"
var _expanded_right: float = 268.0
var _expanded_bottom: float = 620.0
var _wave_sync_silent: bool = false
## Row index -> true after the player changes that wave’s enemy [OptionButton]. Stops re-injecting [code]enemy_types[/code] from disk so the dropdown is authoritative.
var _wave_enemy_type_user_changed: Dictionary = {}
@export var menu_left_margin: float = 16.0
@export var menu_top_margin: float = 12.0
## Drawer docks to the **right** so the path/grid stays clear on the left/center.
@export var menu_right_margin: float = 12.0
@export var menu_expanded_width: float = 214.0
## Max fraction of viewport width the open drawer may use (mobile-safe).
@export var menu_max_width_fraction: float = 0.30
@export var menu_width: float = 214.0
@export var menu_bottom_safe_margin: float = 16.0
@export var compact_button_font_size: int = 11
@export var compact_label_font_size: int = 11
@export var compact_hint_font_size: int = 10


func _wave_enemy_option_labels() -> PackedStringArray:
	return PackedStringArray([
		"S1 — Chrome Rat", "S2 — Neon Scrapper", "S3 — Wirehead Junkie", "S4 — Micro-Sentinel Drone", "S5 — Ghost Bug",
		"M1 — Helix Street Enforcer", "M2 — Augmented Bouncer", "M3 — Ripper Biker", "M4 — Combat Rigger", "M5 — Hunter-Killer Drone",
		"L1 — Power-Armor Trooper", "L2 — Street Samurai", "L3 — Assault Quad-Drone", "L4 — Corporate Enforcer Van", "L5 — Heavy Ripper",
		"XL1 — Helix Siege Walker", "XL2 — Reclamation Tank", "XL3 — Overlord Drone", "XL4 — Cyber-Titan", "XL5 — Neon Colossus",
	])


func _enemy_id_from_wave_option_text(line: String) -> String:
	var t: String = line.strip_edges()
	var parts: PackedStringArray = t.split(" — ", false, 1)
	if parts.size() >= 1 and not parts[0].is_empty():
		return parts[0].strip_edges()
	return LevelData.DEFAULT_ENEMY_ID


func _select_wave_option_for_enemy_id(ob: OptionButton, eid: String) -> void:
	var want: String = str(eid).strip_edges()
	for j in range(ob.item_count):
		var it: String = ob.get_item_text(j)
		if it.begins_with(want + " —"):
			ob.select(j)
			return
	if ob.item_count > 0:
		ob.select(0)


## [method _rebuild_wave_rows] prepends a column-header row; only HBoxes with an [OptionButton] in slot 1 are real wave lanes.
func _start_menu_row_is_wave_lane(h: HBoxContainer) -> bool:
	return h.get_child_count() >= 4 and h.get_child(1) is OptionButton


func _sr() -> Node:
	return get_node_or_null(scene_root_path)


func _econ() -> Node:
	var s: Node = _sr()
	return s.get_node_or_null("PlayerEconomy") if s else null


func _iso_level_node() -> Node:
	var s: Node = _sr()
	return s.get_node_or_null("IsoLevel") if s else null


func _fl() -> Node:
	var s: Node = _sr()
	return s.get_node_or_null("FinishLineHealth") if s else null


func _apply_finish_line_from_path_grid(grid: Node) -> void:
	var fl: Node = _fl()
	if fl == null:
		return
	var core: int = 250
	if grid != null:
		var ld: Variant = grid.get("map_level_data")
		if ld is Dictionary and (ld as Dictionary).has("core_strength"):
			core = maxi(1, int((ld as Dictionary).get("core_strength", 250)))
	if fl.has_method("configure_max_hp"):
		fl.configure_max_hp(core)


## Called by the in-game level editor after applying [member PathGrid.map_level_data].
func sync_finish_line_from_path_grid() -> void:
	_apply_finish_line_from_path_grid(_get_path_grid())


## After [PathGrid] loads library JSON, refresh the visible iso battlefield (otherwise only the hidden grid updates).
func _sync_iso_battlefield_from_loaded_grid(grid: Node) -> void:
	if not apply_iso_to_battlefield_in_place:
		return
	if grid == null or not grid.has_method("get_map_data"):
		return
	var sr: Node = _sr()
	if sr == null:
		return
	var il: Node = sr.get_node_or_null("IsoLevel")
	if il == null or not il.has_method("rebuild_from_menu_map_dictionary"):
		return
	var snap: Dictionary = grid.get_map_data().duplicate(true)
	## Typed or packed arrays are not always `is Array`; use Array() so Iso sync runs when PathGrid has a real path.
	var pcv: Variant = snap.get("path_cells", [])
	var path_n: int = 0 if pcv == null else Array(pcv).size()
	if path_n < 2:
		push_warning("StartMenu: skipping Iso sync — snapshot path_cells count is %d." % path_n)
		return
	if not bool(il.call("rebuild_from_menu_map_dictionary", snap)):
		push_warning("StartMenu: IsoLevel could not apply loaded map (ingest rejected data — see IsoLevel warnings).")


func _hudn() -> Node:
	## [member hud_relative_path] is authored relative to this StartMenu (e.g. [code]../../IsoHUD[/code] on Main), not relative to [member scene_root_path].
	return get_node_or_null(hud_relative_path)


func _sync_level_editor_panel_from_loaded_grid() -> void:
	var hud: Node = _hudn()
	if hud == null:
		return
	var lep: Variant = hud.get("level_editor_panel")
	if lep != null and lep is Node:
		var panel: Node = lep as Node
		if panel.has_method("_sync_from_path_grid"):
			panel.call("_sync_from_path_grid")


func _placec() -> Node:
	var il: Node = _iso_level_node()
	if il != null and il.has_method("populate_all_locators_with_basic_gunners"):
		return il
	if placement_relative_path.is_empty():
		return null
	return get_node_or_null(placement_relative_path)


func _ready() -> void:
	_ensure_menu_scroll_wrapper()
	_apply_compact_menu_styles()
	if button_generate:
		button_generate.pressed.connect(_on_generate_pressed)
	if button_save_as_new:
		button_save_as_new.pressed.connect(_on_save_as_new_pressed)
	if button_save_current:
		button_save_current.pressed.connect(_on_save_as_current_pressed)
	var button_iso_play: Button = vbox.get_node_or_null("IsoPlayButton") as Button
	if button_iso_play:
		button_iso_play.pressed.connect(_on_iso_play_pressed)
	if button_rename:
		button_rename.pressed.connect(_on_rename_pressed)
	if button_delete:
		button_delete.pressed.connect(_on_delete_pressed)
	if button_up:
		button_up.pressed.connect(_on_move_up_pressed)
	if button_down:
		button_down.pressed.connect(_on_move_down_pressed)
	if button_edit_off:
		button_edit_off.pressed.connect(func(): _set_edit_mode("none"))
	if button_edit_locator:
		button_edit_locator.pressed.connect(func(): _toggle_edit_mode("locator"))
	if button_edit_decor:
		button_edit_decor.pressed.connect(func(): _toggle_edit_mode("decor"))
	if wave_gap_spin:
		wave_gap_spin.value_changed.connect(_on_wave_gap_changed)
	if wave_count_spin:
		wave_count_spin.value_changed.connect(_on_wave_count_changed)
	if starting_cash_spin:
		starting_cash_spin.value_changed.connect(_on_starting_cash_changed)
	_load_library()
	_refresh_library_ui()
	if wave_gap_spin:
		wave_gap_spin.update_on_text_changed = true
	if wave_count_spin:
		wave_count_spin.update_on_text_changed = true
	if starting_cash_spin:
		starting_cash_spin.update_on_text_changed = true
	_set_edit_mode("none")
	if panel:
		_expanded_bottom = panel.offset_bottom
	if apply_iso_to_battlefield_in_place:
		var bi: Button = vbox.get_node_or_null("IsoPlayButton") as Button
		if bi:
			bi.text = "Apply map to battlefield"
	_fit_menu_to_viewport()
	## On Main, the dimetric editor is driven from [IsoHUD]; hide this panel so the grid stays visible.
	if apply_iso_to_battlefield_in_place and use_bottom_dock_layout:
		if panel:
			panel.visible = false
			panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if get_viewport():
		get_viewport().size_changed.connect(_fit_menu_to_viewport)
	var pg_connect: Node = _get_path_grid()
	if pg_connect and pg_connect.has_signal("random_path_generation_completed"):
		pg_connect.random_path_generation_completed.connect(_on_path_grid_random_generation_completed)
	call_deferred("_deferred_menu_ready")

func _ensure_menu_scroll_wrapper() -> void:
	if panel == null or vbox == null:
		return
	var existing: ScrollContainer = panel.get_node_or_null("MenuScroll") as ScrollContainer
	if existing != null:
		menu_scroll = existing
		return
	if vbox.get_parent() != panel:
		var parent_scroll: ScrollContainer = vbox.get_parent() as ScrollContainer
		if parent_scroll:
			menu_scroll = parent_scroll
		return
	var sc := ScrollContainer.new()
	sc.name = "MenuScroll"
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.offset_left = 8.0
	sc.offset_top = 8.0
	sc.offset_right = panel.size.x - 8.0
	sc.offset_bottom = panel.size.y - 8.0
	panel.add_child(sc)
	panel.move_child(sc, 0)
	panel.remove_child(vbox)
	sc.add_child(vbox)
	vbox.offset_left = 0.0
	vbox.offset_top = 0.0
	vbox.offset_right = 0.0
	vbox.offset_bottom = 0.0
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	menu_scroll = sc

func _on_wave_gap_changed(_v: float) -> void:
	if _wave_sync_silent:
		return
	_apply_waves_to_path_grid()

func _on_wave_count_changed(_v: float) -> void:
	if _wave_sync_silent:
		return
	_rebuild_wave_rows(int(wave_count_spin.value))
	_apply_waves_to_path_grid()

func _on_starting_cash_changed(_v: float) -> void:
	if _wave_sync_silent:
		return
	_apply_waves_to_path_grid()

func _rebuild_wave_rows(count: int) -> void:
	if wave_rows_vbox == null:
		return
	_wave_enemy_type_user_changed.clear()
	count = clampi(count, 1, 99)
	## queue_free() does not detach until end of frame — without remove_child, old rows stay as siblings
	## and _sync_wave_ui_from_path_grid reads stale SpinBoxes / _apply_waves overwrites PathGrid wrong.
	var prev: Array = wave_rows_vbox.get_children()
	for c in prev:
		wave_rows_vbox.remove_child(c)
		c.queue_free()
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 4)
	var h_wave := Label.new()
	h_wave.text = "Wave"
	h_wave.custom_minimum_size.x = 28.0
	var h_enemy := Label.new()
	h_enemy.text = "Enemy in wave"
	h_enemy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h_count := Label.new()
	h_count.text = "Amount of enemies per wave"
	h_count.custom_minimum_size.x = 96.0
	h_count.tooltip_text = "Amount of enemies per wave."
	var h_interval := Label.new()
	h_interval.text = "Time between enemies"
	h_interval.custom_minimum_size.x = 110.0
	h_interval.tooltip_text = "Time between enemies per wave (seconds)."
	header.add_child(h_wave)
	header.add_child(h_enemy)
	header.add_child(h_count)
	header.add_child(h_interval)
	wave_rows_vbox.add_child(header)
	for i in range(count):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		var lbl := Label.new()
		lbl.text = "W%d" % (i + 1)
		lbl.custom_minimum_size.x = 28.0
		var type_opt := OptionButton.new()
		for enemy_opt_text in _wave_enemy_option_labels():
			type_opt.add_item(enemy_opt_text)
		type_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		type_opt.tooltip_text = "Enemy for this wave (grid + iso). Maps with a mixed-type row: change this once to replace the list with this single type."
		var cnt := SpinBox.new()
		cnt.min_value = 1.0
		cnt.max_value = 500.0
		cnt.value = 5.0 + i * 2.0
		cnt.custom_minimum_size.x = 96.0
		cnt.update_on_text_changed = true
		cnt.tooltip_text = "How many worms in this wave. The interval column only does something when this is 2 or more."
		var iv := SpinBox.new()
		iv.min_value = 0.5
		iv.max_value = 120.0
		iv.step = 0.5
		iv.value = max(4.0, 10.0 - i)
		iv.custom_minimum_size.x = 110.0
		iv.update_on_text_changed = true
		iv.tooltip_text = "Time between enemies per wave (seconds). Only applies when count is 2 or more. Time between waves is the global field above."
		row.add_child(lbl)
		row.add_child(type_opt)
		row.add_child(cnt)
		row.add_child(iv)
		var c_sig := func(_value: float):
			_apply_waves_to_path_grid()
		cnt.value_changed.connect(c_sig)
		iv.value_changed.connect(c_sig)
		var row_index: int = i
		type_opt.item_selected.connect(func(_idx: int):
			if _wave_sync_silent:
				return
			_wave_enemy_type_user_changed[row_index] = true
			_apply_waves_to_path_grid()
		)
		wave_rows_vbox.add_child(row)

func _sync_wave_ui_from_path_grid() -> void:
	var grid: Node = _get_path_grid()
	if grid == null:
		push_warning("StartMenu._sync_wave_ui_from_path_grid: PathGrid missing (path_grid_path = %s)." % str(path_grid_path))
		return
	if wave_gap_spin == null or wave_count_spin == null or wave_rows_vbox == null or starting_cash_spin == null:
		return
	_wave_sync_silent = true
	starting_cash_spin.value = float(grid.map_starting_cash)
	wave_gap_spin.value = float(grid.map_wave_time_between_waves)
	var waves: Array = grid.map_waves
	if waves.is_empty():
		var def: Dictionary = grid.get_default_wave_config()
		waves = def.get("waves", [])
	wave_count_spin.value = max(1, waves.size())
	_rebuild_wave_rows(int(wave_count_spin.value))
	var rows: Array = []
	for c in wave_rows_vbox.get_children():
		if c is HBoxContainer and _start_menu_row_is_wave_lane(c as HBoxContainer):
			rows.append(c)
	for i in range(mini(rows.size(), waves.size())):
		var row: HBoxContainer = rows[i] as HBoxContainer
		if row == null or row.get_child_count() < 4:
			continue
		var w: Dictionary = waves[i]
		var type_opt: OptionButton = row.get_child(1) as OptionButton
		var cnt: SpinBox = row.get_child(2) as SpinBox
		var iv: SpinBox = row.get_child(3) as SpinBox
		if cnt:
			cnt.value = float(w.get("count", 5))
		if iv and grid.has_method("spawn_interval_sec_for_wave"):
			iv.value = grid.spawn_interval_sec_for_wave(i)
		elif iv:
			iv.value = float(w.get("spawn_interval_sec", 8.0))
		if type_opt:
			var types_ui: Array = LevelData.enemy_types_from_wave(w)
			var eid: String = str(types_ui[0]) if types_ui.size() > 0 else str(LevelData.wave_get(w, "enemy_id", LevelData.DEFAULT_ENEMY_ID))
			_select_wave_option_for_enemy_id(type_opt, eid)
	_wave_sync_silent = false

## Arrows update SpinBox.value; typed text may not until blur. While LineEdit is focused, read text; else trust .value (fixes stale text vs arrows).
func _spin_effective_value(sb: SpinBox) -> float:
	if sb == null:
		return 0.0
	var le: LineEdit = sb.get_line_edit()
	var vv: float = float(sb.value)
	if le == null:
		return vv
	var t: String = le.text.strip_edges()
	if t.is_empty() or not t.is_valid_float():
		return vv
	var tv: float = clampf(float(t), sb.min_value, sb.max_value)
	if le.has_focus():
		return tv
	return vv

func _apply_waves_to_path_grid() -> void:
	if _wave_sync_silent:
		return
	var grid: Node = _get_path_grid()
	if grid == null or wave_gap_spin == null or wave_rows_vbox == null:
		return
	if not grid.has_method("set_wave_config_from_editor"):
		return
	if starting_cash_spin:
		grid.map_starting_cash = maxi(0, int(round(_spin_effective_value(starting_cash_spin))))
	var old_waves: Array = []
	var mw: Variant = grid.get("map_waves")
	if mw is Array:
		old_waves = (mw as Array).duplicate(true)
	var default_waves: Array = []
	if grid.has_method("get_default_wave_config"):
		var dw: Variant = grid.get_default_wave_config().get("waves", [])
		if dw is Array:
			default_waves = (dw as Array).duplicate(true)
	## [code]boss_id[/code] / [code]balance_level[/code] only: when grid is still empty, seed from defaults — never use defaults to force [code]enemy_types[/code] (that blocked the type dropdown).
	var merge_extras: Array = old_waves
	if merge_extras.is_empty():
		merge_extras = default_waves
	var waves: Array = []
	var spawn_ivals: Array = []
	var row_idx: int = 0
	for row in wave_rows_vbox.get_children():
		if not (row is HBoxContainer):
			continue
		var h: HBoxContainer = row as HBoxContainer
		if not _start_menu_row_is_wave_lane(h):
			continue
		var type_opt: OptionButton = h.get_child(1) as OptionButton
		var cnt: SpinBox = h.get_child(2) as SpinBox
		var iv: SpinBox = h.get_child(3) as SpinBox
		var eid: String = LevelData.DEFAULT_ENEMY_ID
		if type_opt and type_opt.selected >= 0:
			eid = _enemy_id_from_wave_option_text(type_opt.get_item_text(type_opt.selected))
		var ival: float = _spin_effective_value(iv) if iv else 5.0
		spawn_ivals.append(ival)
		## [LevelEditorPanel] writes [code]enemy_entries[/code] per spawn; this dock only has one type per wave row.
		## Without this, [method _flush_editor_into_path_grid] rebuilds waves here and strips entries → save/play/library reload all become E1.
		if row_idx < old_waves.size() and old_waves[row_idx] is Dictionary:
			var ow_preserve: Dictionary = old_waves[row_idx] as Dictionary
			if not LevelData.enemy_entries_from_wave(ow_preserve).is_empty():
				var merged_p: Dictionary = ow_preserve.duplicate(true)
				merged_p["spawn_interval_sec"] = ival
				waves.append(merged_p)
				row_idx += 1
				continue
		var entry: Dictionary = {
			"worm_type": "worm",
			"enemy_id": eid,
			"count": maxi(1, int(round(_spin_effective_value(cnt)))) if cnt else 1,
			"spawn_interval_sec": ival
		}
		if row_idx < merge_extras.size() and merge_extras[row_idx] is Dictionary:
			var ow_ex: Dictionary = merge_extras[row_idx] as Dictionary
			for k in ["boss_id", "balance_level", "movement", "trait_ids"]:
				if ow_ex.has(k):
					entry[k] = ow_ex[k]
		## Multi-type rows only exist on the saved grid — copy through if the player has not overridden this row’s enemy dropdown.
		if row_idx < old_waves.size() and old_waves[row_idx] is Dictionary:
			var ow_g: Dictionary = old_waves[row_idx] as Dictionary
			var et_prev: Variant = LevelData.wave_get(ow_g, "enemy_types", null)
			if et_prev is Array and (et_prev as Array).size() >= 2 and not _wave_enemy_type_user_changed.get(row_idx, false):
				var first_p: String = str((et_prev as Array)[0]).strip_edges()
				if eid == first_p:
					entry["enemy_types"] = (et_prev as Array).duplicate(true)
					entry["deployment_mode"] = str(LevelData.wave_get(ow_g, "deployment_mode", "sequential"))
		waves.append(entry)
		row_idx += 1
	## Never replace PathGrid waves with an empty list (e.g. wave rows not built yet → saves looked "broken").
	if waves.is_empty():
		## UI produced no valid wave rows (e.g. layout broke OptionButton in slot 1). If the grid still has data, do not nuke it.
		if not old_waves.is_empty():
			return
		if grid.has_method("ensure_wave_config"):
			grid.call("ensure_wave_config")
		var il_def: Node = _iso_level_node()
		if il_def and il_def.has_method("refresh_wave_count_from_path_grid"):
			il_def.call("refresh_wave_count_from_path_grid")
		return
	grid.set_wave_config_from_editor(_spin_effective_value(wave_gap_spin), waves, spawn_ivals)
	## Keep [IsoLevel.starting_cash] in sync with [PathGrid.map_starting_cash] (same issue as Level editor Apply).
	var il_sync: Node = _iso_level_node()
	if il_sync and il_sync.has_method("refresh_wave_count_from_path_grid"):
		il_sync.call("refresh_wave_count_from_path_grid")

func _flush_editor_into_path_grid() -> void:
	## Must push wave UI into PathGrid even if we're mid _sync_wave_ui_from_path_grid (_wave_sync_silent).
	var was_silent: bool = _wave_sync_silent
	_wave_sync_silent = false
	if get_viewport():
		get_viewport().gui_release_focus()
	await get_tree().process_frame
	## Level editor wave builder (enemy rows, burst, etc.) → grid first; then sync this dock from [PathGrid] so row count matches and [method _apply_waves_to_path_grid] does not strip [code]enemy_entries[/code].
	var hud: Node = _hudn()
	if hud and hud.has_method("apply_level_editor_waves_to_path_grid"):
		hud.call("apply_level_editor_waves_to_path_grid")
	_sync_wave_ui_from_path_grid()
	_wave_sync_silent = was_silent

func _sync_economy_from_map() -> void:
	var econ: Node = _econ()
	if econ and econ.has_method("sync_from_grid"):
		econ.sync_from_grid()

func _load_map_at_index(idx: int, preserve_wave_config: bool = false, reset_starting_cash: bool = true) -> void:
	if idx < 0 or idx >= _maps.size():
		return
	if not (_maps[idx] is Dictionary):
		push_warning("StartMenu._load_map_at_index: library entry is not a Dictionary.")
		return
	var grid := _get_path_grid()
	if grid == null:
		push_warning("StartMenu._load_map_at_index: PathGrid missing (path_grid_path = %s)." % str(path_grid_path))
		return
	if not grid.has_method("load_map_data"):
		push_warning("StartMenu._load_map_at_index: PathGrid has no load_map_data().")
		return
	var entry_dict: Dictionary = _maps[idx] as Dictionary
	## Support both library shapes:
	## - current: { "name": "...", "data": { ...map... } }
	## - legacy:  { ...map... } (no nested "data")
	var raw: Variant = entry_dict.get("data", null)
	if raw == null and entry_dict.has("path_cells"):
		raw = entry_dict
	var data_dict: Dictionary = {}
	if raw == null:
		data_dict = {}
	elif raw is Dictionary:
		data_dict = (raw as Dictionary).duplicate(true)
	else:
		push_warning("StartMenu._load_map_at_index: map slot '%s' has invalid data (expected Dictionary)." % str(entry_dict.get("name", idx)))
		return
	grid.load_map_data(data_dict, preserve_wave_config)
	_wave_enemy_type_user_changed.clear()
	## Typed Array[Vector2i] may fail `is Array`; Array(pcv) always yields a countable list.
	var pcv: Variant = grid.get("path_cells")
	var path_n: int = 0 if pcv == null else Array(pcv).size()
	if path_n >= 2:
		_sync_iso_battlefield_from_loaded_grid(grid)
	elif not data_dict.is_empty():
		push_warning("StartMenu._load_map_at_index: map data has no valid path_cells (2+ points); PathGrid/iso may be unchanged.")
	_apply_finish_line_from_path_grid(grid)
	var sr_iso: Node = _sr()
	if sr_iso:
		var il: Node = sr_iso.get_node_or_null("IsoLevel")
		if il and il.has_method("refresh_wave_count_from_path_grid"):
			il.call("refresh_wave_count_from_path_grid")
	_current_map_index = idx
	var econ: Node = _econ()
	## Play retriggers load without resetting cash — otherwise money→0 every time and sync re-grants map starting (double/triple cash).
	if reset_starting_cash and econ and econ.has_method("reset_for_map_starting_grant"):
		econ.reset_for_map_starting_grant()
	_sync_economy_from_map()
	_set_edit_mode("none")
	_sync_name_edit_with_current()
	_set_start_wave_ui(false)
	_sync_level_editor_panel_from_loaded_grid()
	_save_editor_last_slot_index(idx)

func _deferred_menu_ready() -> void:
	## [GameSession] applies the boot map in [code]MainController._ready[/code] (after this node's [code]_ready[/code]). A deferred call here used to [b]always[/b] [method _load_map_at_index] with index [code]0[/code], clobbering Free Play / Campaign's [member GameSession.boot_library_index] — wrong waves for play and saves looked "ignored". Map editor (no boot) also always opened slot 0, so "save map 2, close, reopen" reloaded map 0 and [code]wave_config[/code] looked unsaved; [member _save_editor_last_slot_index] fixes that.
	if _maps.size() > 0 and _current_map_index < 0:
		var pick: int = 0
		if GameSession.should_apply_boot():
			pick = clampi(GameSession.boot_library_index, 0, _maps.size() - 1)
		else:
			pick = _load_editor_last_slot_index(_maps.size() - 1)
		_load_map_at_index(pick)
	_sync_wave_ui_from_path_grid()
	_update_save_current_enabled()
	## Economy: PlayerEconomy._ready deferred sync_from_grid + load/generate/play — avoid double here.

func _on_path_grid_random_generation_completed(success: bool) -> void:
	if not success:
		return
	var grid: Node = _get_path_grid()
	if grid == null:
		return
	_sync_iso_battlefield_from_loaded_grid(grid)
	_apply_finish_line_from_path_grid(grid)


func _on_generate_pressed() -> void:
	var grid := _get_path_grid()
	if grid and grid.has_method("generate_random_path"):
		grid.generate_random_path()
	# Generated map is a new working map until user chooses to overwrite/save one.
	_wave_enemy_type_user_changed.clear()
	_current_map_index = -1
	_set_edit_mode("none")
	var econ_gen: Node = _econ()
	if econ_gen and econ_gen.has_method("reset_for_map_starting_grant"):
		econ_gen.reset_for_map_starting_grant()
	_sync_economy_from_map()
	call_deferred("_sync_wave_ui_from_path_grid")

func _load_editor_last_slot_index(max_idx: int) -> int:
	if not FileAccess.file_exists(EDITOR_LAST_SLOT_PATH):
		return 0
	var rf: FileAccess = FileAccess.open(EDITOR_LAST_SLOT_PATH, FileAccess.READ)
	if rf == null:
		return 0
	var txt: String = rf.get_as_text()
	rf = null
	if txt.strip_edges().is_empty():
		return 0
	var parsed: Variant = JSON.parse_string(txt)
	if parsed is Dictionary:
		var n: int = int((parsed as Dictionary).get("last_library_index", 0))
		return clampi(n, 0, maxi(0, max_idx))
	return 0


func _save_editor_last_slot_index(idx: int) -> void:
	if idx < 0:
		return
	var w: String = JSON.stringify({"last_library_index": idx})
	var wf: FileAccess = FileAccess.open(EDITOR_LAST_SLOT_PATH, FileAccess.WRITE)
	if wf == null:
		return
	wf.store_string(w)
	wf = null


func _resolve_save_target_index() -> int:
	if _maps.is_empty():
		return -1
	if _current_map_index >= 0 and _current_map_index < _maps.size():
		return _current_map_index
	## One library entry: always overwrite that slot with current PathGrid.
	if _maps.size() == 1:
		return 0
	return -1

func _update_save_current_enabled() -> void:
	if button_save_current:
		button_save_current.disabled = _resolve_save_target_index() < 0

func _map_name_exists(check: String) -> bool:
	var s: String = check.strip_edges()
	if s.is_empty():
		return true
	for m in _maps:
		if m is Dictionary and str((m as Dictionary).get("name", "")).strip_edges() == s:
			return true
	return false

func _next_unique_map_name() -> String:
	var nmax: int = 0
	for m in _maps:
		if not (m is Dictionary):
			continue
		var s: String = str((m as Dictionary).get("name", "")).strip_edges()
		if s.begins_with("Map_"):
			var rest: String = s.substr(4)
			if rest.is_valid_int():
				nmax = maxi(nmax, int(rest))
		elif s.begins_with("Map "):
			var rest2: String = s.substr(4).strip_edges()
			if rest2.is_valid_int():
				nmax = maxi(nmax, int(rest2))
	var n: int = maxi(1, nmax + 1)
	var candidate: String = "Map_%d" % n
	while _map_name_exists(candidate):
		n += 1
		candidate = "Map_%d" % n
	return candidate

## Copy live [IsoLevel] walkway + pads into [PathGrid] so [method PathGrid.get_map_data] matches what you see (waves/economy UI stay on the grid).
func _merge_iso_map_state_into_path_grid_for_save() -> void:
	if not apply_iso_to_battlefield_in_place:
		return
	var sr: Node = _sr()
	if sr == null:
		return
	var il: Node = sr.get_node_or_null("IsoLevel")
	var grid: Node = _get_path_grid()
	if il == null or grid == null:
		return
	if not grid.has_method("get_map_data") or not grid.has_method("load_map_data"):
		return
	if not il.has_method("merge_walkway_geometry_into_menu_map_dictionary"):
		return
	## Snapshot before merge: [method IsoLevel.merge_walkway_geometry_into_menu_map_dictionary] overwrites [code]decor_*[/code], [code]background_assets[/code], and would leave [code]d[/code] with iso-only data while the dimetric grid still had the real decor / level JSON / economy / [code]wave_config[/code]. The following [code]load_map_data[/code] then replaced [PathGrid] with that and looked like "only path + pads save".
	var pre: Dictionary = grid.get_map_data().duplicate(true)
	var d: Dictionary = pre.duplicate(true)
	il.call("merge_walkway_geometry_into_menu_map_dictionary", d)
	## Keep path, [code]cols[/code]/[code]rows[/code], [code]start_cell[/code], [code]end_cell[/code], [code]tower_locators[/code] from [code]d[/code] (iso). Restore everything else from the dimetric snapshot.
	d["decor_entries"] = (pre.get("decor_entries", []) as Array).duplicate(true) if pre.get("decor_entries", []) is Array else pre.get("decor_entries", [])
	d["decor_cells"] = (pre.get("decor_cells", []) as Array).duplicate(true) if pre.get("decor_cells", []) is Array else pre.get("decor_cells", [])
	var bg0: Variant = pre.get("background_assets", [])
	if bg0 is Array:
		d["background_assets"] = (bg0 as Array).duplicate(true)
	else:
		d["background_assets"] = []
	d["starting_cash"] = int(pre.get("starting_cash", 350))
	d["worm_kill_reward"] = int(pre.get("worm_kill_reward", 25))
	var ld0: Variant = pre.get("level_data", null)
	if ld0 is Dictionary:
		d["level_data"] = (ld0 as Dictionary).duplicate(true)
	else:
		d["level_data"] = {}
	var wc0: Variant = pre.get("wave_config", null)
	if wc0 is Dictionary:
		d["wave_config"] = (wc0 as Dictionary).duplicate(true)
	grid.load_map_data(d, true)


## Wave dock → [PathGrid], iso walkway → grid, then [method PathGrid.get_map_data] (used by [method _on_save_as_new_pressed] / [method _on_save_as_current_pressed] and [method _commit_live_pathgrid_into_resolved_library_slot]).
func _serialize_path_grid_for_library() -> Dictionary:
	## Save path must never round-trip through this dock's simplified rows because that can
	## overwrite richer wave entries (enemy_entries / traits) with stale UI state.
	## Pull pending edits from LevelEditorPanel directly into PathGrid and serialize grid as source of truth.
	var hud: Node = _hudn()
	if hud and hud.has_method("apply_level_editor_waves_to_path_grid"):
		hud.call("apply_level_editor_waves_to_path_grid")
	_merge_iso_map_state_into_path_grid_for_save()
	var g: Node = _get_path_grid()
	if g == null or not g.has_method("get_map_data"):
		return {}
	return (g.get_map_data() as Dictionary).duplicate(true)


## Writes live PathGrid (including [code]wave_config[/code]) into the resolved [member _maps] slot. Invoked at the start of [method _save_library] so Rename / Move / workshop writes do not re-serialize stale [code]data[/code].
func _commit_live_pathgrid_into_resolved_library_slot() -> void:
	if _maps.is_empty():
		return
	var pg0: Node = _get_path_grid()
	if pg0 == null or not pg0.has_method("get_map_data"):
		push_warning("StartMenu: commit skipped — PathGrid missing.")
		return
	var data: Dictionary = _serialize_path_grid_for_library()
	var idx: int = _current_map_index
	if idx < 0 or idx >= _maps.size():
		idx = _resolve_save_target_index()
	if idx < 0 or idx >= _maps.size():
		if GameSession.should_apply_boot():
			idx = clampi(GameSession.boot_library_index, 0, _maps.size() - 1)
		else:
			idx = _load_editor_last_slot_index(_maps.size() - 1)
		push_warning("StartMenu: no map slot selected; snapshotting PathGrid (waves/path) to library index %d. Pick a map in the list to target a specific slot." % idx)
	if idx < 0 or idx >= _maps.size():
		return
	if not (_maps[idx] is Dictionary):
		return
	var entry: Dictionary = _maps[idx] as Dictionary
	entry["data"] = data
	_embed_thumbnail_on_item(entry, data)
	_maps[idx] = entry
	if _current_map_index != idx:
		_current_map_index = idx
		_refresh_library_ui()


func _embed_thumbnail_on_item(item: Dictionary, data: Dictionary) -> void:
	var b64: String = _thumbnail_b64_from_data(data)
	if not b64.is_empty():
		item["thumbnail_b64"] = b64


func _thumbnail_b64_from_data(data: Dictionary) -> String:
	var tex: Texture2D = _build_map_thumbnail(data)
	if tex == null:
		return ""
	var img: Image = tex.get_image()
	if img == null:
		return ""
	var buf: PackedByteArray = img.save_png_to_buffer()
	if buf.is_empty():
		return ""
	return Marshalls.raw_to_base64(buf)


func texture_from_library_thumbnail_entry(entry: Variant) -> Texture2D:
	if not (entry is Dictionary):
		return null
	var d: Dictionary = entry as Dictionary
	var b64: String = str(d.get("thumbnail_b64", ""))
	if b64.is_empty():
		var data: Variant = d.get("data", null)
		if data == null and d.has("path_cells"):
			data = d
		if data is Dictionary:
			return _build_map_thumbnail(data as Dictionary)
		return null
	var raw: PackedByteArray = Marshalls.base64_to_raw(b64)
	if raw.is_empty():
		return null
	var img := Image.new()
	var err: Error = img.load_png_from_buffer(raw)
	if err != OK:
		return null
	return ImageTexture.create_from_image(img)


func _on_save_as_new_pressed() -> void:
	await _flush_editor_into_path_grid()
	if _get_path_grid() == null:
		return
	var data: Dictionary = _serialize_path_grid_for_library()
	var pc0: Variant = data.get("path_cells", [])
	if not pc0 is Array or (pc0 as Array).size() < 2:
		push_warning("StartMenu: save as new skipped — map needs a path (2+ cells).")
		return
	var nm0: String = _next_unique_map_name()
	var item0 := {
		"name": nm0,
		"data": data.duplicate(true)
	}
	_embed_thumbnail_on_item(item0, data)
	_maps.append(item0)
	_current_map_index = _maps.size() - 1
	_save_library()
	_save_editor_last_slot_index(_current_map_index)
	_refresh_library_ui()
	_update_save_current_enabled()

func _on_save_as_current_pressed() -> void:
	await _flush_editor_into_path_grid()
	if _get_path_grid() == null:
		return
	var target_idx: int = _resolve_save_target_index()
	if target_idx < 0:
		push_warning("StartMenu: save current skipped — pick a library map (or use Save as new).")
		return
	var data: Dictionary = _serialize_path_grid_for_library()
	var pc1: Variant = data.get("path_cells", [])
	if not pc1 is Array or (pc1 as Array).size() < 2:
		push_warning("StartMenu: save current skipped — map needs a path (2+ cells).")
		return
	_current_map_index = target_idx
	_save_library()
	_save_editor_last_slot_index(_current_map_index)
	_refresh_library_ui()
	_update_save_current_enabled()


## Load the current library slot into the dimetric [PathGrid] (same as former “Load selected”).
func load_current_library_map_into_editor() -> void:
	if _maps.is_empty():
		push_warning("StartMenu: map library is empty — nothing to load.")
		return
	_current_map_index = clampi(_current_map_index, 0, _maps.size() - 1)
	_load_map_at_index(_current_map_index)
	call_deferred("_sync_wave_ui_from_path_grid")


func library_navigate(delta: int, load_into_editor: bool) -> void:
	if _maps.is_empty():
		return
	if _current_map_index < 0:
		_current_map_index = 0
	else:
		_current_map_index = clampi(_current_map_index + delta, 0, _maps.size() - 1)
	_refresh_library_ui()
	if load_into_editor:
		load_current_library_map_into_editor()


func library_select_index(idx: int) -> void:
	if _maps.is_empty():
		return
	_current_map_index = clampi(idx, 0, _maps.size() - 1)
	_refresh_library_ui()


func library_select_and_load(idx: int) -> void:
	library_select_index(idx)
	load_current_library_map_into_editor()


func get_library_maps_for_hud() -> Array:
	return _maps


func get_library_current_index_for_hud() -> int:
	return _current_map_index


func get_wave_dock_block() -> Control:
	return wave_dock_block


func is_wave_dock_attached_here() -> bool:
	return wave_dock_block != null and wave_dock_block.get_parent() == vbox


func attach_wave_dock_to(host: Node) -> void:
	if wave_dock_block == null or host == null:
		return
	if wave_dock_block.get_parent() == host:
		return
	var p: Node = wave_dock_block.get_parent()
	if p:
		p.remove_child(wave_dock_block)
	host.add_child(wave_dock_block)


func restore_wave_dock_to_menu() -> void:
	if wave_dock_block == null or vbox == null:
		return
	if wave_dock_block.get_parent() == vbox:
		return
	var p: Node = wave_dock_block.get_parent()
	if p:
		p.remove_child(wave_dock_block)
	var iso_btn: Node = vbox.get_node_or_null("IsoPlayButton")
	vbox.add_child(wave_dock_block)
	if iso_btn:
		vbox.move_child(wave_dock_block, iso_btn.get_index() + 1)


func _on_iso_play_pressed() -> void:
	await _flush_editor_into_path_grid()
	var grid := _get_path_grid()
	if grid == null or not grid.has_method("get_map_data"):
		push_warning("StartMenu: PathGrid missing; cannot launch isometric play.")
		return
	var data: Dictionary = grid.get_map_data()
	if data.is_empty():
		return
	var pc: Variant = data.get("path_cells", [])
	if not pc is Array or (pc as Array).size() < 2:
		push_warning("StartMenu: generate or load a map with a path before isometric play.")
		return
	if apply_iso_to_battlefield_in_place:
		var sr: Node = _sr()
		var il: Node = sr.get_node_or_null("IsoLevel") if sr else null
		if il and il.has_method("merge_tower_locators_into_menu_map"):
			il.call("merge_tower_locators_into_menu_map", data)
		if il and il.has_method("sync_tower_locators_to_path_grid"):
			il.call("sync_tower_locators_to_path_grid", grid)
		if il and il.has_method("sync_decor_to_path_grid"):
			il.call("sync_decor_to_path_grid", grid)
		if il and il.has_method("rebuild_from_menu_map_dictionary"):
			var ok: bool = bool(il.call("rebuild_from_menu_map_dictionary", data))
			if not ok:
				push_warning("StartMenu: IsoLevel rejected map snapshot — fix path in Map setup. Showing battlefield anyway.")
		## Always return to the iso view so tools (e.g. background buildings) work even when ingest fails.
		_close_battlefield_setup_overlay()
		return
	var json_text: String = JSON.stringify(data)
	var f: FileAccess = FileAccess.open(pending_iso_map_file, FileAccess.WRITE)
	if f == null:
		push_error("StartMenu: could not write %s" % pending_iso_map_file)
		return
	f.store_string(json_text)
	f = null
	var err: Error = get_tree().change_scene_to_file(iso_play_scene)
	if err != OK:
		push_error("StartMenu: change_scene_to_file failed: %s (%d)" % [iso_play_scene, err])


func _close_battlefield_setup_overlay() -> void:
	var pl: Node = get_parent()
	if pl and str(pl.name) == "MapToolsLayer":
		pl.visible = false
	var sr: Node = _sr()
	if sr == null:
		return
	var iso: Node = sr.get_node_or_null("IsoLevel")
	if iso:
		iso.visible = true
	var mer: Node = sr.get_node_or_null("MapEditRoot")
	if mer:
		mer.visible = false
	var hud: Node = _hudn()
	if hud and hud.has_method("sync_map_tools_closed"):
		hud.call("sync_map_tools_closed")

func play_level() -> void:
	## Same prepare as iso HUD **Play**, then reload the slot so [IsoLevel] + [PathGrid] both ingest one snapshot.
	var idx: int = _current_map_index
	if idx < 0 or idx >= _maps.size():
		return
	await hud_prepare_for_iso_play()
	_load_map_at_index(idx, false, false)
	call_deferred("_sync_wave_ui_from_path_grid")
	var il: Node = _iso_level_node()
	if il and il.has_method("reset_level"):
		il.call("reset_level")
	if il and il.has_method("play_run"):
		il.call("play_run")
	var fl: Node = _fl()
	if fl and fl.has_method("reset_to_full"):
		fl.reset_to_full()
	_set_start_wave_ui(true)
	call_deferred("_maybe_populate_locator_gunners")

func start_wave() -> void:
	## Push latest wave rows / gap into PathGrid right before spawns (edits after Play were ignored).
	await _flush_editor_into_path_grid()
	var il: Node = _iso_level_node()
	if il and il.has_method("start_wave"):
		await il.call("start_wave")
	_set_start_wave_ui(false)

func _maybe_populate_locator_gunners() -> void:
	if check_fill_locators == null or not check_fill_locators.button_pressed:
		return
	var pc: Node = _placec()
	if pc and pc.has_method("populate_all_locators_with_basic_gunners"):
		pc.populate_all_locators_with_basic_gunners()

## Clear enemies/towers, stop spawns, restore starting cash — same map, ready to Play / Start Wave again.
func reset_play_session() -> void:
	var il: Node = _iso_level_node()
	if il and il.has_method("reset_level"):
		il.call("reset_level")
	var econ: Node = _econ()
	if econ:
		if econ.has_method("reset_for_map_starting_grant"):
			econ.reset_for_map_starting_grant()
		if econ.has_method("sync_from_grid"):
			econ.sync_from_grid()
	var hud: Node = _hudn()
	if hud and hud.has_method("on_play_reset"):
		hud.on_play_reset()

func _set_start_wave_ui(enabled: bool) -> void:
	var hud: Node = _hudn()
	if hud and hud.has_method("set_start_wave_enabled"):
		hud.set_start_wave_enabled(enabled)

func _on_rename_pressed() -> void:
	var idx: int = _current_map_index
	if idx < 0 or idx >= _maps.size():
		return
	if name_edit == null:
		return
	var new_name: String = name_edit.text.strip_edges()
	if new_name.is_empty():
		return
	var item: Dictionary = _maps[idx]
	item["name"] = new_name
	_maps[idx] = item
	_save_library()
	_refresh_library_ui()

func _on_delete_pressed() -> void:
	var idx: int = _current_map_index
	if idx < 0 or idx >= _maps.size():
		return
	_maps.remove_at(idx)
	if _current_map_index == idx:
		_current_map_index = -1
	elif _current_map_index > idx:
		_current_map_index -= 1
	## Do not [method _commit_live_pathgrid_into_resolved_library_slot] here — [member _current_map_index] can be [code]-1[/code] and would clobber an unrelated slot.
	_save_library(false)
	if not _maps.is_empty() and _current_map_index < 0:
		_current_map_index = clampi(idx, 0, _maps.size() - 1)
	elif _maps.is_empty():
		_current_map_index = -1
	_refresh_library_ui()
	_sync_name_edit_with_current()

func _on_move_up_pressed() -> void:
	var idx: int = _current_map_index
	if idx <= 0 or idx >= _maps.size():
		return
	var t = _maps[idx - 1]
	_maps[idx - 1] = _maps[idx]
	_maps[idx] = t
	_current_map_index = idx - 1
	_save_library()
	_refresh_library_ui()
	_sync_name_edit_with_current()

func _on_move_down_pressed() -> void:
	var idx: int = _current_map_index
	if idx < 0 or idx >= _maps.size() - 1:
		return
	var t = _maps[idx + 1]
	_maps[idx + 1] = _maps[idx]
	_maps[idx] = t
	_current_map_index = idx + 1
	_save_library()
	_refresh_library_ui()
	_sync_name_edit_with_current()

func get_map_edit_mode() -> String:
	return _edit_mode


func _set_edit_mode(mode: String) -> void:
	_edit_mode = mode
	var grid := _get_path_grid()
	if grid and grid.has_method("set_edit_mode"):
		grid.set_edit_mode(mode)
	_sync_iso_map_edit_modes_from_menu(mode)
	_refresh_edit_mode_buttons()
	edit_mode_changed.emit(_edit_mode)


func _sync_iso_map_edit_modes_from_menu(mode: String) -> void:
	## When the dimetric grid is hidden, [PathGrid._input] does nothing — [IsoLevel] must own pad/decor clicks on the visible battlefield.
	var il: Node = _iso_level_node()
	if il == null:
		return
	if not il.has_method("set_locator_edit_mode") or not il.has_method("set_decor_edit_mode"):
		return
	match mode:
		"locator":
			il.call("set_locator_edit_mode", true)
		"decor":
			il.call("set_decor_edit_mode", true)
		_:
			il.call("set_decor_edit_mode", false)
			il.call("set_locator_edit_mode", false)

func _toggle_edit_mode(mode: String) -> void:
	if _edit_mode == mode:
		_set_edit_mode("none")
	else:
		_set_edit_mode(mode)

func _fit_bottom_dock_to_viewport() -> void:
	if panel == null:
		return
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var sz: Vector2 = vp.get_visible_rect().size
	var margin_h: float = 12.0
	var margin_b: float = 8.0 + reserve_bottom_px
	panel.anchor_left = 0.0
	panel.anchor_right = 1.0
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = margin_h
	panel.offset_right = -margin_h
	var h_min: float = 132.0 if sz.y <= 420.0 else 168.0
	var h_max: float = 300.0 if sz.y <= 420.0 else 380.0
	var expanded_h: float = clampf(sz.y * 0.32, h_min, h_max)
	panel.offset_top = -(expanded_h + margin_b)
	panel.offset_bottom = -margin_b
	if menu_scroll:
		menu_scroll.offset_bottom = panel.size.y - 10.0


func _fit_menu_to_viewport() -> void:
	if panel == null:
		return
	if use_bottom_dock_layout:
		_fit_bottom_dock_to_viewport()
		return
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	panel.anchor_left = 0.0
	panel.anchor_right = 0.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 0.0
	var size: Vector2 = vp.get_visible_rect().size
	panel.offset_top = menu_top_margin
	var target_bottom: float = size.y - menu_bottom_safe_margin
	target_bottom = max(menu_top_margin + 120.0, target_bottom)
	panel.offset_bottom = target_bottom
	var edge: float = size.x - menu_right_margin
	var frac: float = clampf(menu_max_width_fraction, 0.22, 0.5)
	if size.x <= 720.0:
		frac = maxf(frac, 0.42)
	var cap_w: float = menu_expanded_width if size.x > 720.0 else maxf(menu_expanded_width, 260.0)
	var w_exp: float = min(cap_w, size.x * frac)
	w_exp = maxf(120.0, w_exp)
	panel.offset_right = edge
	panel.offset_left = edge - w_exp
	panel.offset_bottom = target_bottom
	_expanded_right = panel.offset_right
	_expanded_bottom = panel.offset_bottom
	if menu_scroll:
		menu_scroll.offset_left = 4.0
		menu_scroll.offset_top = 4.0
		menu_scroll.offset_right = maxf(16.0, panel.size.x - 4.0)
		menu_scroll.offset_bottom = maxf(16.0, panel.size.y - 4.0)

func _apply_compact_menu_styles() -> void:
	if panel == null:
		return
	var wave_scroll: ScrollContainer = panel.get_node_or_null("VBox/WaveDockBlock/WaveScroll") as ScrollContainer
	if wave_scroll:
		wave_scroll.custom_minimum_size.y = 42.0
	var root_vbox: VBoxContainer = panel.get_node_or_null("VBox") as VBoxContainer
	if root_vbox:
		root_vbox.add_theme_constant_override("separation", 4)
	var nodes: Array = panel.find_children("*", "", true, false)
	for n in nodes:
		if n is Button:
			var b: Button = n as Button
			b.add_theme_font_size_override("font_size", compact_button_font_size)
			b.custom_minimum_size.y = 18.0 if b.custom_minimum_size.y <= 0.0 else minf(b.custom_minimum_size.y, 18.0)
			b.add_theme_constant_override("h_separation", 2)
		elif n is Label:
			var l: Label = n as Label
			var small_hint: bool = l.name.find("Hint") >= 0
			l.add_theme_font_size_override("font_size", compact_hint_font_size if small_hint else compact_label_font_size)
		elif n is SpinBox:
			var sb: SpinBox = n as SpinBox
			sb.add_theme_font_size_override("font_size", compact_label_font_size)
			sb.custom_minimum_size.y = 18.0
		elif n is OptionButton:
			var ob: OptionButton = n as OptionButton
			ob.add_theme_font_size_override("font_size", compact_label_font_size)
			ob.custom_minimum_size.y = 18.0
		elif n is LineEdit:
			var le: LineEdit = n as LineEdit
			le.add_theme_font_size_override("font_size", compact_label_font_size)
			le.custom_minimum_size.y = 18.0
		elif n is HBoxContainer:
			var hb: HBoxContainer = n as HBoxContainer
			hb.add_theme_constant_override("separation", 4)


func _library_slot_label_text() -> String:
	if _maps.is_empty():
		return "No saved maps"
	if _current_map_index < 0 or _current_map_index >= _maps.size():
		return "%d map(s) — use ◀ ▶" % _maps.size()
	var m: Dictionary = _maps[_current_map_index]
	var nm: String = str(m.get("name", "Map"))
	return "%d/%d  %s" % [_current_map_index + 1, _maps.size(), nm]


func _refresh_library_ui() -> void:
	if _maps.is_empty():
		_current_map_index = -1
	else:
		## Workshop [code]Load[/code] used to no-op when index stayed [code]-1[/code] while the list had maps (only upper bound was clamped).
		_current_map_index = clampi(_current_map_index, 0, _maps.size() - 1)
	var line: String = _library_slot_label_text()
	if map_library_label:
		map_library_label.text = "Library: " + line
	var hud: Node = _hudn()
	if hud and hud.has_method("sync_map_library_label"):
		hud.call("sync_map_library_label", line)
	if hud and hud.has_method("refresh_map_library_browser"):
		hud.call("refresh_map_library_browser", _maps, _current_map_index)
	_sync_name_edit_with_current()
	_update_save_current_enabled()


## [IsoHUD] entry points (async where noted).
func hud_save_as_new() -> void:
	await _on_save_as_new_pressed()


func hud_save_current() -> void:
	await _on_save_as_current_pressed()


## Pushes wave / level rows from the dock into [PathGrid] (always do this before iso [code]Start wave[/code] if the dock exists).
func hud_flush_waves_to_path_grid() -> void:
	await _flush_editor_into_path_grid()


## Walkway + pads from [IsoLevel] into [PathGrid], then copy live grid into the resolved [member _maps] slot (same as the first step of [method _save_library]).
func hud_sync_current_slot_from_path_grid() -> void:
	_commit_live_pathgrid_into_resolved_library_slot()


## One call before iso **Play**: align [IsoLevel] to the live dimetric path, then wave UI → grid, library slot ↔ grid.
func hud_prepare_for_iso_play() -> void:
	## Flush wave / economy UI into [PathGrid] **before** iso ingest so [method IsoLevel.rebuild_from_menu_map_dictionary] snapshots real [code]wave_config[/code] (ingest used to re-apply stale waves and looked like spawns / saves ignored edits).
	await _flush_editor_into_path_grid()
	var grid_pre: Node = _get_path_grid()
	if grid_pre and grid_pre.has_method("ensure_wave_config_for_runtime"):
		grid_pre.call("ensure_wave_config_for_runtime")
	## Without this, [code]Play[/code] can leave the walkway/curve on stale [member IsoLevel._path_cells] while [PathGrid] (and the wave dock) were updated in the map editor—spawns have no path or vanish. Same sync [method _load_map_at_index] runs after a library load.
	if apply_iso_to_battlefield_in_place:
		var grid0: Node = _get_path_grid()
		if grid0 and grid0.has_method("get_map_data"):
			_sync_iso_battlefield_from_loaded_grid(grid0)
	## Persist so a cold **restart** still loads the same [code]wave_config[/code]. [method _save_library] runs [method _commit_live_pathgrid_into_resolved_library_slot] so disk matches the dock.
	if not _maps.is_empty():
		_save_library()


func hud_can_save_current_map() -> bool:
	return _resolve_save_target_index() >= 0


func hud_apply_to_battlefield() -> void:
	await _on_iso_play_pressed()


func hud_randomize_path_grid() -> void:
	_on_generate_pressed()


func hud_populate_locators_now() -> void:
	var pc: Node = _placec()
	if pc and pc.has_method("populate_all_locators_with_basic_gunners"):
		pc.populate_all_locators_with_basic_gunners()


func set_fill_locators_on_play(enabled: bool) -> void:
	if check_fill_locators:
		check_fill_locators.set_pressed_no_signal(enabled)


func get_fill_locators_on_play() -> bool:
	return check_fill_locators != null and check_fill_locators.button_pressed


func hud_apply_rename_from_string(raw: String) -> void:
	var s: String = raw.strip_edges()
	if s.is_empty():
		return
	if name_edit:
		name_edit.text = s
	_on_rename_pressed()


func _sync_name_edit_with_current() -> void:
	if name_edit == null:
		return
	if _current_map_index < 0 or _current_map_index >= _maps.size():
		name_edit.text = ""
		var hud0: Node = _hudn()
		if hud0 and hud0.has_method("sync_map_name_field"):
			hud0.call("sync_map_name_field", "")
		return
	var nm0: String = str(_maps[_current_map_index].get("name", ""))
	name_edit.text = nm0
	var hud1: Node = _hudn()
	if hud1 and hud1.has_method("sync_map_name_field"):
		hud1.call("sync_map_name_field", nm0)

func _refresh_edit_mode_buttons() -> void:
	if button_edit_off:
		button_edit_off.modulate = Color(0.8, 1.0, 0.8, 1.0) if _edit_mode == "none" else Color(1, 1, 1, 1)
	if button_edit_locator:
		button_edit_locator.modulate = Color(0.65, 0.95, 1.0, 1.0) if _edit_mode == "locator" else Color(1, 1, 1, 1)
	if button_edit_decor:
		button_edit_decor.modulate = Color(0.65, 0.9, 1.0, 1.0) if _edit_mode == "decor" else Color(1, 1, 1, 1)

func _load_library() -> void:
	## Same resolution as [MapBootHelper.load_library_maps]: [code]user://map_library.json[/code] if present and non-empty, else bundled [code]res://data/map_library.json[/code]. A missing user file (e.g. new project name → new [code]user://[/code] folder) must not leave the editor with zero maps.
	_maps = MapBootHelper.load_library_maps()

func _save_library(commit_live_pathgrid: bool = true) -> void:
	if _maps.is_empty():
		push_warning("StartMenu: refused to save empty map library (would write [] and wipe user://map_library.json).")
		return
	if commit_live_pathgrid:
		_commit_live_pathgrid_into_resolved_library_slot()
	var json_text: String = JSON.stringify(_maps)
	if json_text.is_empty():
		push_error("StartMenu: JSON.stringify(_maps) returned empty — save aborted.")
		return
	var f: FileAccess = FileAccess.open(LIB_PATH, FileAccess.WRITE)
	if f == null:
		var oe: int = FileAccess.get_open_error()
		push_error("StartMenu: could not open %s for write (Error %d). See Project → Open User Data Folder." % [LIB_PATH, oe])
		return
	f.store_string(json_text)
	if f.get_error() != OK:
		push_error("StartMenu: write to map library failed after store_string (Error %d)." % f.get_error())
	f = null
	## [code]user://map_library.json[/code] is under [method OS.get_user_data_dir] (not the bundled [code]res://data/map_library.json[/code]).
	var _lib_abs: String = OS.get_user_data_dir().path_join("map_library.json")
	print("StartMenu: map library written (%s, %d map(s))." % [_lib_abs, _maps.size()])

func _build_map_thumbnail(data: Dictionary) -> Texture2D:
	var cols: int = int(data.get("cols", 0))
	var rows: int = int(data.get("rows", 0))
	var path_cells: Array = data.get("path_cells", [])
	var locators: Array = data.get("tower_locators", [])
	var decors_legacy: Array = data.get("decor_cells", [])
	var decor_draw_pairs: Array = []
	var seen_decor: Dictionary = {}
	for p in decors_legacy:
		if p is Array and p.size() >= 2:
			var k: String = "%d,%d" % [int(p[0]), int(p[1])]
			if seen_decor.has(k):
				continue
			seen_decor[k] = true
			decor_draw_pairs.append(p)
	var dent: Variant = data.get("decor_entries", [])
	if dent is Array:
		for item in dent as Array:
			var cx: int = 0
			var cy: int = 0
			if item is Dictionary:
				var dd: Dictionary = item as Dictionary
				cx = int(dd.get("x", 0))
				cy = int(dd.get("y", 0))
			elif item is Array and (item as Array).size() >= 2:
				var ar: Array = item as Array
				cx = int(ar[0])
				cy = int(ar[1])
			else:
				continue
			var k2: String = "%d,%d" % [cx, cy]
			if seen_decor.has(k2):
				continue
			seen_decor[k2] = true
			decor_draw_pairs.append([cx, cy])
	# Back-compat with older saves that don't include dims.
	if cols <= 0 or rows <= 0:
		var mx: int = 0
		var my: int = 0
		for arr in [path_cells, locators, decor_draw_pairs]:
			for p in arr:
				if p is Array and p.size() >= 2:
					mx = max(mx, int(p[0]))
					my = max(my, int(p[1]))
		cols = mx + 1
		rows = my + 1
	if cols <= 0 or rows <= 0:
		return null
	var w: int = 64
	var h: int = 64
	var image := Image.create(w, h, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.12, 0.12, 0.12, 1.0))
	var cell_px: int = max(1, min(int(floor(float(w) / float(cols))), int(floor(float(h) / float(rows)))))
	var draw_w: int = cols * cell_px
	var draw_h: int = rows * cell_px
	var ox: int = int(floor(float(w - draw_w) / 2.0))
	var oy: int = int(floor(float(h - draw_h) / 2.0))
	# Decor first, then path, then locators and start/end markers.
	for p in decor_draw_pairs:
		_draw_thumb_cell(image, p, ox, oy, cell_px, Color(0.20, 0.48, 0.85, 1.0))
	for p in path_cells:
		_draw_thumb_cell(image, p, ox, oy, cell_px, Color(0.05, 0.05, 0.05, 1.0))
	for p in locators:
		_draw_thumb_cell(image, p, ox, oy, cell_px, Color(0.20, 0.85, 1.0, 1.0))
	_draw_thumb_cell(image, data.get("start_cell", []), ox, oy, cell_px, Color(0.22, 0.85, 0.30, 1.0))
	_draw_thumb_cell(image, data.get("end_cell", []), ox, oy, cell_px, Color(0.85, 0.30, 0.30, 1.0))
	return ImageTexture.create_from_image(image)

func _draw_thumb_cell(image: Image, pair, ox: int, oy: int, cell_px: int, color: Color) -> void:
	if not (pair is Array) or pair.size() < 2:
		return
	var cx: int = int(pair[0])
	var cy: int = int(pair[1])
	var x0: int = ox + cx * cell_px
	var y0: int = oy + cy * cell_px
	for x in range(x0, x0 + cell_px):
		for y in range(y0, y0 + cell_px):
			if x >= 0 and x < image.get_width() and y >= 0 and y < image.get_height():
				image.set_pixel(x, y, color)
