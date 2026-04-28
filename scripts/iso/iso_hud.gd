extends CanvasLayer
## HUD for the isometric level: [PlayerHUD] for play + stats; [LevelEditorPanel] drawer for map tools + waves; [MapWorkshopPopup] for library.

@export var iso_level_path: NodePath = ^"../IsoLevel"
@export var economy_path: NodePath = ^"../PlayerEconomy"
@export var finish_line_path: NodePath = ^"../FinishLineHealth"
@export var start_menu_path: NodePath = ^"../MapToolsLayer/StartMenu"
## When true, non-essential tooling UI auto-hides while a run is active.
@export var gameplay_minimal_ui: bool = true
## Force a thin top status/control strip to maximize visible play area.
@export var aggressive_hud_compact: bool = true

@onready var player_hud_root: Control = $PlayerHUD
@onready var wave_label: Label = $PlayerHUD/Panel/VBox/MainRow/StatsRow/WaveLabel
@onready var money_label: Label = $PlayerHUD/Panel/VBox/MainRow/StatsRow/MoneyLabel
@onready var units_label: Label = $PlayerHUD/Panel/VBox/MainRow/StatsRow/UnitsLabel
@onready var finish_label: Label = $PlayerHUD/Panel/VBox/MainRow/StatsRow/LivesLabel
@onready var outcome_label: Label = $PlayerHUD/Panel/VBox/OutcomeLabel
@onready var button_play: Button = $PlayerHUD/Panel/VBox/MainRow/PlayRow/PlayButton
@onready var button_pause: Button = $PlayerHUD/Panel/VBox/MainRow/PlayRow/PauseButton
@onready var button_start_wave: Button = $PlayerHUD/Panel/VBox/MainRow/PlayRow/StartWaveButton
@onready var button_reset: Button = $PlayerHUD/Panel/VBox/MainRow/PlayRow/ResetButton
@onready var button_map_tools: Button = $PlayerHUD/Panel/VBox/MainRow/PlayRow/MapToolsButton
@onready var level_editor_panel: Control = $LevelEditorPanel

@onready var map_workshop_popup: PopupPanel = $MapWorkshopPopup
@onready var workshop_map_list: ItemList = $MapWorkshopPopup/Margin/VBox/HSplit/WorkshopMapList
@onready var workshop_thumb: TextureRect = $MapWorkshopPopup/Margin/VBox/HSplit/RightCol/WorkshopThumb
@onready var workshop_slot_label: Label = $MapWorkshopPopup/Margin/VBox/HSplit/RightCol/WorkshopSlotLabel
@onready var workshop_map_name_edit: LineEdit = $MapWorkshopPopup/Margin/VBox/HSplit/RightCol/WorkshopMapNameEdit
@onready var workshop_prev_button: Button = $MapWorkshopPopup/Margin/VBox/HSplit/RightCol/NavLoadRow/WorkshopPrevButton
@onready var workshop_next_button: Button = $MapWorkshopPopup/Margin/VBox/HSplit/RightCol/NavLoadRow/WorkshopNextButton
@onready var workshop_load_button: Button = $MapWorkshopPopup/Margin/VBox/HSplit/RightCol/NavLoadRow/WorkshopLoadButton
@onready var workshop_save_button: Button = $MapWorkshopPopup/Margin/VBox/HSplit/RightCol/SaveRow/WorkshopSaveButton
@onready var workshop_save_new_button: Button = $MapWorkshopPopup/Margin/VBox/HSplit/RightCol/SaveRow/WorkshopSaveNewButton
@onready var workshop_rename_button: Button = $MapWorkshopPopup/Margin/VBox/HSplit/RightCol/MetaRow/WorkshopRenameButton
@onready var workshop_delete_button: Button = $MapWorkshopPopup/Margin/VBox/HSplit/RightCol/MetaRow/WorkshopDeleteButton
@onready var workshop_move_up_button: Button = $MapWorkshopPopup/Margin/VBox/HSplit/RightCol/MetaRow/WorkshopMoveUpButton
@onready var workshop_move_down_button: Button = $MapWorkshopPopup/Margin/VBox/HSplit/RightCol/MetaRow/WorkshopMoveDownButton
@onready var close_workshop_button: Button = $MapWorkshopPopup/Margin/VBox/TitleRow/CloseWorkshopButton

@onready var _level_briefing: Control = $LevelBriefing
@onready var _brief_title: Label = $LevelBriefing/BriefCenter/BriefVBox/BriefTitle
@onready var _brief_sub: Label = $LevelBriefing/BriefCenter/BriefVBox/BriefSub
@onready var _run_outcome: Control = $RunOutcome
@onready var _outcome_head: Label = $RunOutcome/OutcomeCenter/OutcomePanel/OutcomeVBox/OutcomeHead
@onready var _outcome_body: Label = $RunOutcome/OutcomeCenter/OutcomePanel/OutcomeVBox/OutcomeBody
@onready var _btn_outcome_campaign: Button = $RunOutcome/OutcomeCenter/OutcomePanel/OutcomeVBox/OutcomeRow/BtnOutcomeCampaign
@onready var _btn_outcome_menu: Button = $RunOutcome/OutcomeCenter/OutcomePanel/OutcomeVBox/OutcomeRow/BtnOutcomeMenu
@onready var _btn_outcome_retry: Button = $RunOutcome/OutcomeCenter/OutcomePanel/OutcomeVBox/OutcomeRow/BtnOutcomeRetry
@onready var _pause_overlay: Control = $PauseOverlay
@onready var _pause_vol: HSlider = $PauseOverlay/PauseCenter/PausePanel/PauseVBox/PauseVol
@onready var _btn_pause_resume: Button = $PauseOverlay/PauseCenter/PausePanel/PauseVBox/BtnPauseResume
@onready var _btn_pause_menu: Button = $PauseOverlay/PauseCenter/PausePanel/PauseVBox/BtnPauseMenu

var _paused: bool = false
var _game_ended: bool = false
var _map_tools_open: bool = false

var _map_browser_refreshing: bool = false
var _briefing_tween: Tween = null
var _wave_traits_text: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process_unhandled_input(true)
	if player_hud_root:
		player_hud_root.z_index = 100
		player_hud_root.visible = true
	var fl: Node = get_node_or_null(finish_line_path)
	if fl and fl.has_signal("health_changed"):
		fl.health_changed.connect(_on_finish_health_changed)
		if "health" in fl and "max_health" in fl:
			_on_finish_health_changed(int(fl.health), int(fl.max_health))
	if fl and fl.has_signal("base_destroyed"):
		fl.base_destroyed.connect(_on_finish_destroyed)
	var econ: Node = get_node_or_null(economy_path)
	if econ and econ.has_signal("money_changed"):
		econ.money_changed.connect(_on_money_changed)
		if "money" in econ:
			_on_money_changed(int(econ.money))
	if button_play:
		button_play.pressed.connect(_on_play_pressed)
	if button_pause:
		button_pause.pressed.connect(_on_pause_pressed)
	if button_start_wave:
		button_start_wave.pressed.connect(_on_start_wave_pressed)
	if button_reset:
		button_reset.pressed.connect(_on_reset_pressed)
	if button_map_tools:
		button_map_tools.pressed.connect(_on_map_tools_button_pressed)
	if workshop_map_list:
		workshop_map_list.item_selected.connect(_on_workshop_map_list_selected)
		workshop_map_list.item_activated.connect(_on_workshop_map_list_activated)
	if workshop_prev_button:
		workshop_prev_button.pressed.connect(_on_workshop_prev_pressed)
	if workshop_next_button:
		workshop_next_button.pressed.connect(_on_workshop_next_pressed)
	if workshop_load_button:
		workshop_load_button.pressed.connect(_on_workshop_load_pressed)
	if workshop_save_button:
		workshop_save_button.pressed.connect(_on_workshop_save_pressed)
	if workshop_save_new_button:
		workshop_save_new_button.pressed.connect(_on_workshop_save_new_pressed)
	if workshop_rename_button:
		workshop_rename_button.pressed.connect(_on_workshop_rename_pressed)
	if workshop_delete_button:
		workshop_delete_button.pressed.connect(_on_workshop_delete_pressed)
	if workshop_move_up_button:
		workshop_move_up_button.pressed.connect(_on_workshop_move_up_pressed)
	if workshop_move_down_button:
		workshop_move_down_button.pressed.connect(_on_workshop_move_down_pressed)
	if close_workshop_button:
		close_workshop_button.pressed.connect(_on_close_workshop_pressed)
	if map_workshop_popup:
		map_workshop_popup.popup_hide.connect(_on_map_workshop_popup_hide)
	if level_editor_panel and level_editor_panel.has_signal("panel_closed"):
		level_editor_panel.panel_closed.connect(_on_level_editor_panel_closed)
	if level_editor_panel and level_editor_panel.has_signal("panel_opened"):
		level_editor_panel.panel_opened.connect(_on_level_editor_panel_opened)
	var sm0: Node = _start_menu()
	if sm0 and sm0.has_signal("edit_mode_changed"):
		sm0.edit_mode_changed.connect(_on_start_menu_edit_mode_changed)
	_sync_fill_checkbox_from_menu()
	var lvl: Node = get_node_or_null(iso_level_path)
	if lvl:
		if lvl.has_signal("wave_progress"):
			lvl.wave_progress.connect(_on_wave_progress)
		if lvl.has_signal("wave_traits_announced"):
			lvl.wave_traits_announced.connect(_on_wave_traits_announced)
		if lvl.has_signal("level_completed"):
			lvl.level_completed.connect(_on_level_completed)
		if lvl.has_signal("run_state_changed"):
			lvl.run_state_changed.connect(_on_run_state_changed)
	_set_wave_text_idle()
	if units_label:
		units_label.text = "UNITS: —"
	if outcome_label:
		outcome_label.text = ""
	set_process(true)
	call_deferred("_sync_map_edit_buttons_from_start_menu")
	call_deferred("_sync_pad_button_appearance")
	call_deferred("_deferred_refresh_map_browser_from_menu")
	if _btn_pause_resume:
		_btn_pause_resume.pressed.connect(_on_pause_resume_pressed)
	if _btn_pause_menu:
		_btn_pause_menu.pressed.connect(_on_pause_main_menu_pressed)
	if _pause_vol:
		_pause_vol.value = GameSession.master_linear
		_pause_vol.value_changed.connect(_on_pause_vol_changed)
	if _btn_outcome_menu:
		_btn_outcome_menu.pressed.connect(_on_outcome_main_menu_pressed)
	if _btn_outcome_retry:
		_btn_outcome_retry.pressed.connect(_on_outcome_retry_pressed)
	if _btn_outcome_campaign:
		_btn_outcome_campaign.pressed.connect(_on_outcome_campaign_next_pressed)
	if _level_briefing:
		_level_briefing.gui_input.connect(_on_briefing_gui_input)
	if get_viewport():
		get_viewport().size_changed.connect(_apply_viewport_ui_scale)
	_apply_viewport_ui_scale()


func _apply_viewport_ui_scale() -> void:
	var vp: Viewport = get_viewport()
	if vp == null or player_hud_root == null:
		return
	var sz: Vector2 = vp.get_visible_rect().size
	var compact: bool = aggressive_hud_compact or sz.x <= 720.0 or sz.y <= 420.0
	if compact:
		player_hud_root.offset_left = 4.0
		player_hud_root.offset_right = -4.0
		player_hud_root.offset_top = 2.0
		player_hud_root.offset_bottom = 54.0
		if wave_label:
			wave_label.add_theme_font_size_override("font_size", 10)
		if money_label:
			money_label.add_theme_font_size_override("font_size", 10)
		if finish_label:
			finish_label.add_theme_font_size_override("font_size", 10)
		if units_label:
			units_label.add_theme_font_size_override("font_size", 10)
		if button_play:
			button_play.custom_minimum_size = Vector2(48, 20)
			button_play.add_theme_font_size_override("font_size", 9)
		if button_pause:
			button_pause.custom_minimum_size = Vector2(52, 20)
			button_pause.add_theme_font_size_override("font_size", 9)
		if button_start_wave:
			button_start_wave.custom_minimum_size = Vector2(78, 20)
			button_start_wave.add_theme_font_size_override("font_size", 9)
		if button_reset:
			button_reset.custom_minimum_size = Vector2(48, 20)
			button_reset.add_theme_font_size_override("font_size", 9)
		if button_map_tools:
			button_map_tools.custom_minimum_size = Vector2(52, 20)
			button_map_tools.add_theme_font_size_override("font_size", 9)
			if not (level_editor_panel != null and level_editor_panel.has_method("is_open") and bool(level_editor_panel.call("is_open"))):
				button_map_tools.text = "Tools"
		if outcome_label:
			outcome_label.visible = false
	else:
		player_hud_root.offset_left = 8.0
		player_hud_root.offset_right = -8.0
		player_hud_root.offset_top = 5.0
		player_hud_root.offset_bottom = 92.0
		if wave_label:
			wave_label.add_theme_font_size_override("font_size", 16)
		if money_label:
			money_label.add_theme_font_size_override("font_size", 16)
		if finish_label:
			finish_label.add_theme_font_size_override("font_size", 16)
		if units_label:
			units_label.add_theme_font_size_override("font_size", 14)
		if button_play:
			button_play.custom_minimum_size = Vector2(64, 30)
			button_play.add_theme_font_size_override("font_size", 13)
		if button_pause:
			button_pause.custom_minimum_size = Vector2(72, 30)
			button_pause.add_theme_font_size_override("font_size", 13)
		if button_start_wave:
			button_start_wave.custom_minimum_size = Vector2(104, 30)
			button_start_wave.add_theme_font_size_override("font_size", 13)
		if button_reset:
			button_reset.custom_minimum_size = Vector2(64, 30)
			button_reset.add_theme_font_size_override("font_size", 13)
		if button_map_tools:
			button_map_tools.custom_minimum_size = Vector2(76, 28)
			button_map_tools.add_theme_font_size_override("font_size", 10)
			if not (level_editor_panel != null and level_editor_panel.has_method("is_open") and bool(level_editor_panel.call("is_open"))):
				button_map_tools.text = "Tools"
		if outcome_label:
			outcome_label.visible = true
	_apply_overlay_panel_scale(sz)


func _apply_overlay_panel_scale(sz: Vector2) -> void:
	_fit_overlay_panel("LevelBriefing/BriefCenter", sz, Vector2(420.0, 150.0))
	_fit_overlay_panel("RunOutcome/OutcomeCenter/OutcomePanel", sz, Vector2(430.0, 210.0))
	_fit_overlay_panel("PauseOverlay/PauseCenter/PausePanel", sz, Vector2(380.0, 210.0))


func _fit_overlay_panel(node_path: String, viewport_size: Vector2, target_size: Vector2) -> void:
	var panel: Control = get_node_or_null(node_path) as Control
	if panel == null:
		return
	panel.custom_minimum_size = target_size
	var sx: float = (viewport_size.x * 0.92) / maxf(1.0, target_size.x)
	var sy: float = (viewport_size.y * 0.9) / maxf(1.0, target_size.y)
	var s: float = clampf(minf(sx, sy), 0.72, 1.0)
	panel.scale = Vector2(s, s)


func _on_briefing_gui_input(event: InputEvent) -> void:
	if not _level_briefing.visible:
		return
	if event is InputEventMouseButton and event.pressed:
		_skip_mission_briefing()


func configure_for_game_session() -> void:
	if GameSession.should_hide_editor_layer() and button_map_tools:
		button_map_tools.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if _level_briefing != null and _level_briefing.visible:
			_skip_mission_briefing()
			get_viewport().set_input_as_handled()
			return
		if _run_outcome != null and _run_outcome.visible:
			return
		if _pause_overlay != null and _pause_overlay.visible:
			_close_pause_menu()
			get_viewport().set_input_as_handled()
			return
		var lvl: Node = _iso_level()
		if lvl != null and lvl.has_method("is_run_active") and bool(lvl.call("is_run_active")) and not _game_ended:
			_open_pause_menu()
			get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if units_label == null or _game_ended:
		return
	var lvl: Node = get_node_or_null(iso_level_path)
	if lvl == null:
		return
	var alive: int = 0
	if lvl.has_method("get_active_enemy_count"):
		alive = int(lvl.call("get_active_enemy_count"))
	units_label.text = "UNITS: %d" % alive


func _iso_level() -> Node:
	return get_node_or_null(iso_level_path)


func _start_menu() -> Node:
	var sm: Node = get_node_or_null(start_menu_path)
	if sm != null:
		return sm
	## Fallbacks for scene variants where exported path is stale.
	var root: Node = get_parent()
	if root != null:
		sm = root.get_node_or_null("MapToolsLayer/StartMenu")
		if sm != null:
			return sm
	sm = get_tree().current_scene.get_node_or_null("MapToolsLayer/StartMenu") if get_tree() and get_tree().current_scene else null
	return sm


## Called by [LevelEditorPanel] after locator / decor toggles so button labels stay in sync.
func refresh_tools_panel_from_scene() -> void:
	_sync_map_edit_buttons_from_start_menu()
	_sync_pad_button_appearance()


func _on_start_menu_edit_mode_changed(mode: String) -> void:
	_sync_map_edit_hud_buttons(mode)


func _sync_map_edit_buttons_from_start_menu() -> void:
	var sm: Node = _start_menu()
	if sm and sm.has_method("get_map_edit_mode"):
		_sync_map_edit_hud_buttons(str(sm.call("get_map_edit_mode")))


func _sync_map_edit_hud_buttons(mode: String) -> void:
	if level_editor_panel and level_editor_panel.has_method("sync_edit_mode_visuals"):
		level_editor_panel.call("sync_edit_mode_visuals", mode)
	_sync_pad_button_appearance()


func sync_map_library_label(line: String) -> void:
	if workshop_slot_label:
		workshop_slot_label.text = line


func _deferred_refresh_map_browser_from_menu() -> void:
	var sm: Node = _start_menu()
	if sm == null:
		return
	if sm.has_method("get_library_maps_for_hud") and sm.has_method("get_library_current_index_for_hud"):
		var maps: Variant = sm.call("get_library_maps_for_hud")
		var idx_v: Variant = sm.call("get_library_current_index_for_hud")
		if maps is Array:
			refresh_map_library_browser(maps as Array, int(idx_v) if idx_v != null else -1)


## [StartMenu] passes the in-memory library so the workshop list + thumbnail stay in sync.
func refresh_map_library_browser(maps: Array, current_idx: int) -> void:
	if workshop_map_list == null:
		return
	_map_browser_refreshing = true
	workshop_map_list.clear()
	var sm: Node = _start_menu()
	for i in range(maps.size()):
		var entry: Variant = maps[i]
		var nm: String = "Map"
		if entry is Dictionary:
			nm = str((entry as Dictionary).get("name", "Map"))
		var tex: Texture2D = null
		if sm != null and sm.has_method("texture_from_library_thumbnail_entry"):
			var tv: Variant = sm.call("texture_from_library_thumbnail_entry", entry)
			if tv is Texture2D:
				tex = tv as Texture2D
		workshop_map_list.add_item(nm, tex)
	if current_idx >= 0 and current_idx < workshop_map_list.item_count:
		workshop_map_list.select(current_idx)
		workshop_map_list.ensure_current_is_visible()
	_sync_workshop_save_button_state()
	if workshop_thumb != null:
		var th: Texture2D = null
		if current_idx >= 0 and current_idx < maps.size() and sm != null and sm.has_method("texture_from_library_thumbnail_entry"):
			var t2: Variant = sm.call("texture_from_library_thumbnail_entry", maps[current_idx])
			if t2 is Texture2D:
				th = t2 as Texture2D
		workshop_thumb.texture = th
	_map_browser_refreshing = false


func _sync_workshop_save_button_state() -> void:
	if workshop_save_button == null:
		return
	var sm: Node = _start_menu()
	var ok: bool = sm != null and sm.has_method("hud_can_save_current_map") and bool(sm.call("hud_can_save_current_map"))
	workshop_save_button.disabled = not ok


func _on_workshop_map_list_selected(index: int) -> void:
	if _map_browser_refreshing:
		return
	var sm: Node = _start_menu()
	## Must load the selected map into [PathGrid] (not just change [member _current_map_index]).
	## Single-click only did [code]library_select_index[/code] before — the dimetric + wave data stayed on the old map, so [b]Save current[/b] wrote the wrong snapshot into the highlighted slot and looked like "waves never save" or random overwrites.
	if sm and sm.has_method("library_select_and_load"):
		sm.call("library_select_and_load", index)
	_sync_workshop_save_button_state()


func _on_workshop_map_list_activated(index: int) -> void:
	if _map_browser_refreshing:
		return
	var sm: Node = _start_menu()
	if sm and sm.has_method("library_select_and_load"):
		sm.call("library_select_and_load", index)


func sync_map_name_field(text: String) -> void:
	if workshop_map_name_edit and workshop_map_name_edit.text != text:
		workshop_map_name_edit.text = text


func _sync_fill_checkbox_from_menu() -> void:
	var sm: Node = _start_menu()
	if sm == null or level_editor_panel == null:
		return
	if sm.has_method("get_fill_locators_on_play") and level_editor_panel.has_method("sync_auto_l1_from_menu"):
		level_editor_panel.call("sync_auto_l1_from_menu", bool(sm.call("get_fill_locators_on_play")))


func _set_wave_text_idle() -> void:
	if wave_label == null:
		return
	_wave_traits_text = ""
	var tw: int = 0
	var lvl: Node = _iso_level()
	if lvl != null:
		var tv: Variant = lvl.get("total_waves")
		if tv != null:
			tw = maxi(0, int(tv))
	if tw > 0:
		wave_label.text = "WAVE 0 / %d" % tw
	else:
		wave_label.text = "WAVE —"


## Called from [IsoLevel] after map reload so the player wave readout matches a fresh run.
func reset_wave_display_idle() -> void:
	_set_wave_text_idle()


## [StartMenu] calls this after a successful push from the editor to [IsoLevel].
func sync_map_tools_closed() -> void:
	_close_map_tools_ui()


func on_play_reset() -> void:
	_on_reset_pressed()


func _on_randomize_map_pressed() -> void:
	var mer: Node = get_node_or_null("../MapEditRoot")
	if mer != null and mer.visible:
		var sm: Node = _start_menu()
		if sm and sm.has_method("hud_randomize_path_grid"):
			sm.call("hud_randomize_path_grid")
		return
	_close_map_tools_ui()
	var lvl: Node = _iso_level()
	if lvl == null or not lvl.has_method("randomize_walkway_layout"):
		push_warning("IsoHUD: IsoLevel missing or has no randomize_walkway_layout.")
		return
	var ok: bool = bool(lvl.call("randomize_walkway_layout"))
	if not ok:
		push_warning("IsoHUD: randomize_walkway_layout failed (path gen returned too few cells?).")
		return
	_game_ended = false
	_paused = false
	get_tree().paused = false
	if button_pause:
		button_pause.text = "Pause"
	if outcome_label:
		outcome_label.text = ""
	if units_label:
		units_label.text = "UNITS: —"
	set_start_wave_enabled(false)


func _sync_pad_button_appearance() -> void:
	if level_editor_panel and level_editor_panel.has_method("sync_tower_pad_button_style"):
		level_editor_panel.call("sync_tower_pad_button_style")


func _on_map_setup_pressed() -> void:
	var ml: Node = get_node_or_null("../MapToolsLayer")
	if ml == null:
		return
	if ml.visible:
		var sm: Node = _start_menu()
		if sm != null and sm.has_method("hud_apply_to_battlefield"):
			await sm.hud_apply_to_battlefield()
		else:
			_close_map_tools_ui()
	else:
		_open_map_tools_ui()


func _open_map_tools_ui() -> void:
	var ml: Node = get_node_or_null("../MapToolsLayer")
	var mer: Node = get_node_or_null("../MapEditRoot")
	var iso: Node = get_node_or_null("../IsoLevel")
	if ml == null:
		return
	_map_tools_open = true
	ml.visible = true
	if mer:
		mer.visible = true
	if iso:
		iso.visible = false
	if level_editor_panel and level_editor_panel.has_method("sync_map_setup_button"):
		level_editor_panel.call("sync_map_setup_button", true)
	_sync_pad_button_appearance()


func _close_map_tools_ui() -> void:
	var ml: Node = get_node_or_null("../MapToolsLayer")
	var mer: Node = get_node_or_null("../MapEditRoot")
	var iso: Node = get_node_or_null("../IsoLevel")
	_map_tools_open = false
	if ml:
		ml.visible = false
	if mer:
		mer.visible = false
	if iso:
		iso.visible = true
	if level_editor_panel and level_editor_panel.has_method("sync_map_setup_button"):
		level_editor_panel.call("sync_map_setup_button", false)
	_sync_pad_button_appearance()


## Public hook for tools that need the dimetric overlay dismissed and [IsoLevel] shown (e.g. background art insert).
func ensure_battlefield_visible() -> void:
	_close_map_tools_ui()


func set_start_wave_enabled(enabled: bool) -> void:
	if button_start_wave:
		button_start_wave.disabled = not enabled


func _on_finish_health_changed(cur: int, mx: int) -> void:
	if finish_label:
		finish_label.text = "ANCHOR %d / %d" % [cur, mx]


func _on_finish_destroyed() -> void:
	_game_ended = true
	var lvl: Node = _iso_level()
	if lvl and lvl.has_method("force_stop_run"):
		lvl.call("force_stop_run")
	set_start_wave_enabled(false)
	if outcome_label:
		outcome_label.text = ""
	_show_run_outcome(false)


func _on_level_completed() -> void:
	if _game_ended:
		return
	_game_ended = true
	set_start_wave_enabled(false)
	if outcome_label:
		outcome_label.text = ""
	_show_run_outcome(true)


func _on_wave_progress(current_wave: int, total_waves: int) -> void:
	if wave_label:
		if total_waves <= 0:
			wave_label.text = "WAVE %d  ∞%s" % [current_wave, _wave_traits_text]
		else:
			wave_label.text = "WAVE %d / %d%s" % [current_wave, total_waves, _wave_traits_text]


func _trait_chip_short_name(id: String) -> String:
	match id:
		"swift":
			return "FAST"
		"armored":
			return "ARMORED"
		"shielded":
			return "SHIELD"
		"swarm":
			return "SWARM"
		"phase":
			return "PHASE"
		"volatile":
			return "VOLATILE"
		"regen":
			return "REGEN"
		"juggernaut":
			return "JUGGER"
		_:
			return id.to_upper()


func _on_wave_traits_announced(_current_wave: int, traits: Array[String]) -> void:
	if traits.is_empty():
		_wave_traits_text = ""
		return
	var chips: Array[String] = []
	for t in traits:
		chips.append(_trait_chip_short_name(str(t)))
	if chips.is_empty():
		_wave_traits_text = ""
		return
	_wave_traits_text = "  [" + " ".join(chips) + "]"


func _on_run_state_changed(active: bool) -> void:
	set_start_wave_enabled(active and not _game_ended)
	_apply_gameplay_menu_visibility()


func _on_money_changed(amount: int) -> void:
	if money_label:
		money_label.text = "CASH $%d" % amount


func _on_play_pressed() -> void:
	_game_ended = false
	_paused = false
	get_tree().paused = false
	if button_pause:
		button_pause.text = "Pause"
	var lvl: Node = _iso_level()
	## Clear combat state and wave index first, then flush wave UI → [PathGrid] and persist library (stale [PlayerEconomy] was a bug when refresh ran after [method reset_level] in older order).
	if lvl and lvl.has_method("reset_level"):
		lvl.call("reset_level")
	var sm: Node = _start_menu()
	if sm and sm.has_method("hud_prepare_for_iso_play"):
		await sm.hud_prepare_for_iso_play()
	if lvl and lvl.has_method("play_run"):
		lvl.call("play_run")
	_set_wave_text_idle()
	if outcome_label:
		outcome_label.text = ""
	set_start_wave_enabled(true)
	_apply_gameplay_menu_visibility()
	await _show_mission_briefing()


func _on_start_wave_pressed() -> void:
	var sm: Node = _start_menu()
	if sm and sm.has_method("hud_flush_waves_to_path_grid"):
		await sm.hud_flush_waves_to_path_grid()
	var lvl: Node = _iso_level()
	if lvl == null or not lvl.has_method("start_wave"):
		return
	await lvl.start_wave()


func _on_reset_pressed() -> void:
	_game_ended = false
	_paused = false
	get_tree().paused = false
	if button_pause:
		button_pause.text = "Pause"
	var lvl: Node = _iso_level()
	if lvl and lvl.has_method("reset_level"):
		lvl.call("reset_level")
	_set_wave_text_idle()
	if outcome_label:
		outcome_label.text = ""
	if units_label:
		units_label.text = "UNITS: —"
	set_start_wave_enabled(false)
	_apply_gameplay_menu_visibility()


func _on_pause_pressed() -> void:
	if _pause_overlay != null and _pause_overlay.visible:
		_close_pause_menu()
	else:
		_open_pause_menu()


func _open_pause_menu() -> void:
	if _game_ended:
		return
	_paused = true
	get_tree().paused = true
	if _pause_overlay:
		_pause_overlay.visible = true
	if _pause_vol:
		_pause_vol.value = GameSession.master_linear
	if button_pause:
		button_pause.text = "Resume"


func _close_pause_menu() -> void:
	_paused = false
	get_tree().paused = false
	if _pause_overlay:
		_pause_overlay.visible = false
	if button_pause:
		button_pause.text = "Pause"


func _on_pause_resume_pressed() -> void:
	_close_pause_menu()


func _on_pause_main_menu_pressed() -> void:
	_close_pause_menu()
	GameSession.go_main_menu()


func _on_pause_vol_changed(v: float) -> void:
	GameSession.set_master_volume_linear(v)


func _show_mission_briefing() -> void:
	if _level_briefing == null:
		return
	var nm: String = GameSession.boot_map_name.strip_edges() if GameSession.boot_map_name else ""
	if _brief_title:
		_brief_title.text = nm if not nm.is_empty() else "Mission"
	if _brief_sub:
		_brief_sub.text = "Defend the Veil Anchor. Build on locator pads, then press Start wave."
	_level_briefing.visible = true
	_level_briefing.modulate.a = 1.0
	if _briefing_tween != null:
		_briefing_tween.kill()
	_briefing_tween = create_tween()
	_briefing_tween.tween_interval(2.1)
	_briefing_tween.tween_property(_level_briefing, "modulate:a", 0.0, 0.45)
	await _briefing_tween.finished
	_briefing_tween = null
	_level_briefing.visible = false


func _skip_mission_briefing() -> void:
	if _level_briefing == null or not _level_briefing.visible:
		return
	if _briefing_tween != null:
		_briefing_tween.kill()
		_briefing_tween = null
	_level_briefing.visible = false


func _show_run_outcome(victory: bool) -> void:
	if _run_outcome == null:
		return
	_run_outcome.visible = true
	get_tree().paused = true
	if _outcome_head:
		_outcome_head.text = "GRID SECURE" if victory else "FLATLINE"
		_outcome_head.self_modulate = Color(0.78, 1.0, 0.95, 1.0) if victory else Color(1.0, 0.55, 0.62, 1.0)
	if _outcome_body:
		if victory:
			_outcome_body.text = "All waves cleared. Veil Anchor secure."
		else:
			_outcome_body.text = "Veil Anchor compromised. Signal lost."
	if _btn_outcome_campaign:
		var camp: bool = victory and GameSession.play_mode == GameSession.PlayMode.CAMPAIGN
		_btn_outcome_campaign.visible = camp
	if _btn_outcome_retry:
		_btn_outcome_retry.visible = true


func _on_outcome_main_menu_pressed() -> void:
	get_tree().paused = false
	if _run_outcome:
		_run_outcome.visible = false
	GameSession.go_main_menu()


func _on_outcome_retry_pressed() -> void:
	get_tree().paused = false
	if _run_outcome:
		_run_outcome.visible = false
	_game_ended = false
	_on_reset_pressed()


func _on_outcome_campaign_next_pressed() -> void:
	if GameSession.play_mode == GameSession.PlayMode.CAMPAIGN:
		GameSession.advance_campaign_after_victory()
	var maps: Array = MapBootHelper.load_library_maps()
	var nxt: int = GameSession.load_campaign_next_index()
	get_tree().paused = false
	if _run_outcome:
		_run_outcome.visible = false
	_game_ended = false
	if nxt >= maps.size():
		GameSession.go_main_menu()
	else:
		get_tree().change_scene_to_file("res://scenes/Main.tscn")


func _on_maps_workshop_pressed() -> void:
	if map_workshop_popup == null:
		return
	_deferred_refresh_map_browser_from_menu()
	_sync_workshop_save_button_state()
	var vp: Viewport = get_viewport()
	var sz: Vector2 = vp.get_visible_rect().size if vp else Vector2(640.0, 360.0)
	var w: int = int(clampf(sz.x * 0.72, 360.0, 640.0))
	var h: int = int(clampf(sz.y * 0.78, 240.0, 460.0))
	map_workshop_popup.popup_centered(Vector2i(w, h))


func _on_close_workshop_pressed() -> void:
	if map_workshop_popup:
		map_workshop_popup.hide()


func _on_map_workshop_popup_hide() -> void:
	_apply_gameplay_menu_visibility()


func _on_workshop_prev_pressed() -> void:
	var sm: Node = _start_menu()
	if sm and sm.has_method("library_navigate"):
		sm.call("library_navigate", -1, true)


func _on_workshop_next_pressed() -> void:
	var sm: Node = _start_menu()
	if sm and sm.has_method("library_navigate"):
		sm.call("library_navigate", 1, true)


func _on_workshop_load_pressed() -> void:
	var sm: Node = _start_menu()
	if sm == null:
		push_warning("IsoHUD: Workshop Load failed (StartMenu not found).")
		return
	## Prefer explicit select+load so one-map libraries still apply even if current index was stale.
	var selected_idx: int = -1
	if workshop_map_list != null:
		var sel: PackedInt32Array = workshop_map_list.get_selected_items()
		if sel.size() > 0:
			selected_idx = int(sel[0])
		elif workshop_map_list.item_count == 1:
			selected_idx = 0
	if selected_idx >= 0 and sm.has_method("library_select_and_load"):
		sm.call("library_select_and_load", selected_idx)
		return
	if selected_idx >= 0 and sm.has_method("library_select_index"):
		sm.call("library_select_index", selected_idx)
	if sm.has_method("load_current_library_map_into_editor"):
		sm.call("load_current_library_map_into_editor")
	else:
		push_warning("IsoHUD: Workshop Load failed (StartMenu missing load methods).")


func _on_workshop_save_pressed() -> void:
	var sm: Node = _start_menu()
	if sm and sm.has_method("hud_save_current"):
		await sm.hud_save_current()
	_deferred_refresh_map_browser_from_menu()


func _on_workshop_save_new_pressed() -> void:
	var sm: Node = _start_menu()
	if sm and sm.has_method("hud_save_as_new"):
		await sm.hud_save_as_new()
	_deferred_refresh_map_browser_from_menu()


func _on_workshop_rename_pressed() -> void:
	var sm: Node = _start_menu()
	if sm and sm.has_method("hud_apply_rename_from_string") and workshop_map_name_edit:
		sm.call("hud_apply_rename_from_string", workshop_map_name_edit.text)


func _on_workshop_delete_pressed() -> void:
	var sm: Node = _start_menu()
	if sm and sm.has_method("_on_delete_pressed"):
		sm.call("_on_delete_pressed")


func _on_workshop_move_up_pressed() -> void:
	var sm: Node = _start_menu()
	if sm and sm.has_method("_on_move_up_pressed"):
		sm.call("_on_move_up_pressed")


func _on_workshop_move_down_pressed() -> void:
	var sm: Node = _start_menu()
	if sm and sm.has_method("_on_move_down_pressed"):
		sm.call("_on_move_down_pressed")


func _on_map_tools_button_pressed() -> void:
	if level_editor_panel == null:
		return
	if level_editor_panel.has_method("is_open") and bool(level_editor_panel.call("is_open")):
		if level_editor_panel.has_method("close_panel"):
			level_editor_panel.call("close_panel")
		return
	if level_editor_panel.has_method("open_panel"):
		level_editor_panel.call("open_panel")


func _on_level_editor_panel_opened() -> void:
	if button_map_tools:
		button_map_tools.text = "Tools ▼"
	_apply_gameplay_menu_visibility()


func _on_level_editor_panel_closed() -> void:
	if button_map_tools:
		button_map_tools.text = "Tools ▲"
	_apply_gameplay_menu_visibility()


## Pushes un-applied wave edits from [LevelEditorPanel] into [PathGrid] before save / play (see [method StartMenu._flush_editor_into_path_grid]).
func apply_level_editor_waves_to_path_grid() -> void:
	if level_editor_panel and level_editor_panel.has_method("flush_waves_to_path_grid"):
		level_editor_panel.call("flush_waves_to_path_grid")


## Entry points for [LevelEditorPanel] (avoids duplicating randomize / map-setup logic).
func map_tools_request_randomize() -> void:
	_on_randomize_map_pressed()


func map_tools_request_map_setup_toggle() -> void:
	await _on_map_setup_pressed()


func map_tools_request_workshop() -> void:
	_on_maps_workshop_pressed()


func _is_run_active_now() -> bool:
	var lvl: Node = _iso_level()
	return lvl != null and lvl.has_method("is_run_active") and bool(lvl.call("is_run_active"))


func _apply_gameplay_menu_visibility() -> void:
	if not gameplay_minimal_ui:
		if button_map_tools:
			button_map_tools.visible = true
		return
	var run_active: bool = _is_run_active_now() and not _game_ended
	var panel_open: bool = level_editor_panel != null and level_editor_panel.has_method("is_open") and bool(level_editor_panel.call("is_open"))
	var workshop_open: bool = map_workshop_popup != null and map_workshop_popup.visible
	var should_show_tools_button: bool = (not run_active) or panel_open or workshop_open or _paused
	if button_map_tools:
		button_map_tools.visible = should_show_tools_button
	if run_active and not _paused:
		if workshop_open and map_workshop_popup:
			map_workshop_popup.hide()
		if panel_open and level_editor_panel != null and level_editor_panel.has_method("close_panel"):
			level_editor_panel.call("close_panel")
