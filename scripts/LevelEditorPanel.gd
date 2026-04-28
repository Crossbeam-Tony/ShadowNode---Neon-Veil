extends Control
## Right-side drawer: map setup / library / paths, pad & decor tools, then level design (towers, waves, core, boss) → [PathGrid].

signal panel_opened
signal panel_closed

## Panel lives under [IsoHUD] on [code]Main[/code]; paths go up to [code]Main[/code] then into siblings.
@export var path_grid_path: NodePath = ^"../../MapEditRoot/PathGrid"
@export var finish_line_path: NodePath = ^"../../FinishLineHealth"
@export var economy_path: NodePath = ^"../../PlayerEconomy"
@export var start_menu_path: NodePath = ^"../../MapToolsLayer/StartMenu"
@export var iso_level_path: NodePath = ^"../../IsoLevel"

const _DRAWER_CLOSED_LEFT_ANCHOR: float = 1.0
const _DRAWER_TOP_ANCHOR: float = 0.01
const _DRAWER_BOTTOM_ANCHOR: float = 0.99
const _DRAWER_WIDTH_PX_MIN: float = 240.0
const _DRAWER_WIDTH_PX_MAX: float = 360.0
## Match WaveHeader ("Wave builder") in LevelEditorPanel.tscn — every label, button, spin, option, and popup uses this size.
const _PANEL_FONT_SIZE: int = 9
## SpinBox / OptionButton / button row height: one line of that font + minimal chrome (not default tall controls).
const _U_CTRL_H: float = float(_PANEL_FONT_SIZE) + 5.0
const _U_ROW_GAP: int = 1
const _U_SECTION_GAP: int = 3

@onready var _drawer: PanelContainer = $Drawer
@onready var _drawer_margin: MarginContainer = $Drawer/Margin
@onready var _drawer_vbox: VBoxContainer = $Drawer/Margin/VBox
@onready var _btn_close: Button = $Drawer/Margin/VBox/HeaderRow/BtnClose
@onready var _btn_map_setup: Button = $Drawer/Margin/VBox/MapToolsRow/BtnMapSetup
@onready var _btn_random_path: Button = $Drawer/Margin/VBox/MapToolsRow/BtnRandomPath
@onready var _btn_maps_workshop: Button = $Drawer/Margin/VBox/MapToolsRow/BtnMapsWorkshop
@onready var _auto_l1_check: CheckBox = $Drawer/Margin/VBox/PlayToolsRow/AutoL1Check
@onready var _btn_populate_l1: Button = $Drawer/Margin/VBox/PlayToolsRow/BtnPopulateL1
@onready var _btn_tower_popup: Button = $Drawer/Margin/VBox/SectionPopupsRow/BtnTowerPopup
@onready var _btn_wave_popup: Button = $Drawer/Margin/VBox/SectionPopupsRow/BtnWavePopup
@onready var _map_tools_label: Label = $Drawer/Margin/VBox/MapToolsLabel
@onready var _tools_hint_label: Label = $Drawer/Margin/VBox/ToolsHintLabel
@onready var _tower_label: Label = $Drawer/Margin/VBox/TowerLabel
@onready var _locator_label: Label = $Drawer/Margin/VBox/LocatorLabel
@onready var _wave_header: Label = $Drawer/Margin/VBox/WaveHeader
@onready var _tower_checks_vbox: VBoxContainer = $Drawer/Margin/VBox/TowerSection/TowerScroll/TowerChecksVBox
@onready var _btn_edit_off: Button = $Drawer/Margin/VBox/LocatorRow/BtnEditOff
@onready var _btn_locator: Button = $Drawer/Margin/VBox/LocatorRow/BtnTowerLocators
@onready var _btn_decor: Button = $Drawer/Margin/VBox/LocatorRow/BtnDecorLocators
@onready var _btn_decor_piece: MenuButton = $Drawer/Margin/VBox/DecorPieceRow/BtnDecorPiece
@onready var _lbl_decor_piece: Label = $Drawer/Margin/VBox/DecorPieceRow/LblDecorPiece
@onready var _locator_row: FlowContainer = $Drawer/Margin/VBox/LocatorRow
@onready var _section_popups_row: FlowContainer = $Drawer/Margin/VBox/SectionPopupsRow
@onready var _wave_count_spin: SpinBox = $Drawer/Margin/VBox/GlobalWaveRow/WaveCountSpin
@onready var _wave_gap_spin: SpinBox = $Drawer/Margin/VBox/GlobalWaveRow/WaveGapSpin
@onready var _lbl_waves: Label = $Drawer/Margin/VBox/GlobalWaveRow/LblWaves
@onready var _lbl_gap: Label = $Drawer/Margin/VBox/GlobalWaveRow/LblGap
@onready var _tower_scroll: ScrollContainer = $Drawer/Margin/VBox/TowerSection/TowerScroll
@onready var _wave_scroll: ScrollContainer = $Drawer/Margin/VBox/WaveScroll
@onready var _wave_rows_vbox: VBoxContainer = $Drawer/Margin/VBox/WaveScroll/WaveRowsVBox
@onready var _lbl_cash: Label = $Drawer/Margin/VBox/CashRow/LblCash
@onready var _cash_spin: SpinBox = $Drawer/Margin/VBox/CashRow/CashSpin
@onready var _lbl_core: Label = $Drawer/Margin/VBox/CoreRow/LblCore
@onready var _core_spin: SpinBox = $Drawer/Margin/VBox/CoreRow/CoreSpin
@onready var _boss_check: CheckBox = $Drawer/Margin/VBox/BossRow/BossCheck
@onready var _boss_option: OptionButton = $Drawer/Margin/VBox/BossRow/BossOption
@onready var _btn_apply: Button = $Drawer/Margin/VBox/ApplyRow/BtnApply
@onready var _tower_popup: PopupPanel = $TowerPopup
@onready var _tower_popup_body: VBoxContainer = $TowerPopup/Margin/VBox/Body
@onready var _btn_tower_popup_close: Button = $TowerPopup/Margin/VBox/TopRow/BtnClose
@onready var _wave_popup: PopupPanel = $WavePopup
@onready var _wave_popup_body: VBoxContainer = $WavePopup/Margin/VBox/Body
@onready var _btn_wave_popup_close: Button = $WavePopup/Margin/VBox/TopRow/BtnClose

var _open: bool = false
var _tween: Tween
var _tower_checkboxes: Array[CheckBox] = []
var _wave_sync_silent: bool = false
var _ui_font_size: int = _PANEL_FONT_SIZE
var _ui_ctrl_h: float = _U_CTRL_H
var _ui_scale: float = 1.0
var _sections_mounted_to_popups: bool = false
## Parallel to [PopupMenu] item ids from [method _build_decor_piece_menu] (stem or [code]""[/code] for grass).
var _decor_popup_ids: PackedStringArray = PackedStringArray()
var _drawer_scroll: ScrollContainer
var _btn_bg_assets: Button
var _btn_bg_edit: Button
var _btn_bg_order: Button
var _bg_assets_popup: PopupPanel
var _bg_tree: Tree
var _bg_insert_btn: Button
var _bg_order_popup: PopupPanel
var _bg_order_list: ItemList
var _bg_up_btn: Button
var _bg_down_btn: Button
var _bg_order_ids: PackedStringArray = PackedStringArray()
var _btn_bg_scale_down: Button
var _btn_bg_scale_up: Button
var _btn_bg_scale_reset: Button
var _btn_bg_order_up: Button
var _btn_bg_order_down: Button
var _btn_bg_delete: Button
var _btn_bg_flip_lr: Button
var _btn_bg_copy: Button
var _bg_thumb_cache: Dictionary = {}

## Short labels for narrow inspector popups; id is the part before " — " (e.g. S1).
static func _enemy_option_labels() -> PackedStringArray:
	return PackedStringArray([
		"S1 — Chrome Rat", "S2 — Neon Scrapper", "S3 — Wirehead Junkie", "S4 — Micro-Sentinel Drone", "S5 — Ghost Bug",
		"M1 — Helix Street Enforcer", "M2 — Augmented Bouncer", "M3 — Ripper Biker", "M4 — Combat Rigger", "M5 — Hunter-Killer Drone",
		"L1 — Power-Armor Trooper", "L2 — Street Samurai", "L3 — Assault Quad-Drone", "L4 — Corporate Enforcer Van", "L5 — Heavy Ripper",
		"XL1 — Helix Siege Walker", "XL2 — Reclamation Tank", "XL3 — Overlord Drone", "XL4 — Cyber-Titan", "XL5 — Neon Colossus",
	])


func _style_inspector_popup(pm: PopupMenu) -> void:
	if pm == null:
		return
	pm.add_theme_font_size_override("font_size", _ui_font_size)
	pm.add_theme_constant_override("v_separation", 0)
	pm.add_theme_constant_override("item_start_padding", 1)
	pm.add_theme_constant_override("item_end_padding", 1)


static func _enemy_id_from_label(line: String) -> String:
	var t: String = line.strip_edges()
	var parts: PackedStringArray = t.split(" — ", false, 1)
	if parts.size() >= 1 and not parts[0].is_empty():
		return parts[0].strip_edges()
	return LevelData.DEFAULT_ENEMY_ID


func _normalize_trait_id(raw: String) -> String:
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


func _traits_array_from_csv(raw: String) -> Array[String]:
	var out: Array[String] = []
	var seen: Dictionary = {}
	for piece in raw.split(",", false):
		var n: String = _normalize_trait_id(piece)
		if n.is_empty() or seen.has(n):
			continue
		seen[n] = true
		out.append(n)
	return out


func _traits_csv_from_array(arr: Array) -> String:
	var tokens: Array[String] = []
	for t in arr:
		var n: String = _normalize_trait_id(str(t))
		if n.is_empty():
			continue
		tokens.append(n)
	return ",".join(tokens)


func _explicit_traits_from_wave(w: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var raw: Variant = LevelData.wave_get(w, "traits", null)
	if raw is Array:
		for t in raw as Array:
			var n: String = _normalize_trait_id(str(t))
			if not n.is_empty():
				out.append(n)
	return out


func _enemy_ids_list() -> PackedStringArray:
	var out := PackedStringArray()
	for lbl in _enemy_option_labels():
		out.append(_enemy_id_from_label(str(lbl)))
	return out


func _randomize_wave_enemy_types(row: MarginContainer) -> void:
	var ebox: VBoxContainer = row.get_meta("enemy_rows_box") as VBoxContainer
	if ebox == null:
		return
	var ids: PackedStringArray = _enemy_ids_list()
	if ids.is_empty():
		return
	for en in ebox.get_children():
		if not (en is HBoxContainer):
			continue
		var erh: HBoxContainer = en as HBoxContainer
		var eopt: OptionButton = erh.get_meta("enemy_opt") as OptionButton
		if eopt == null:
			continue
		_select_enemy_option_for_id(eopt, str(ids[randi() % ids.size()]))


func _randomize_wave_enemy_stats(row: MarginContainer) -> void:
	var ebox: VBoxContainer = row.get_meta("enemy_rows_box") as VBoxContainer
	if ebox == null:
		return
	for en in ebox.get_children():
		if not (en is HBoxContainer):
			continue
		var erh: HBoxContainer = en as HBoxContainer
		var espd: SpinBox = erh.get_meta("spd") as SpinBox
		var ehp: SpinBox = erh.get_meta("hp") as SpinBox
		if espd != null:
			var lo: float = float(espd.min_value)
			var hi: float = float(espd.max_value)
			var st: float = float(espd.step) if espd.step > 0.0 else 0.05
			espd.value = clampf(snappedf(randf_range(lo, hi), st), lo, hi)
		if ehp != null:
			var lo2: float = float(ehp.min_value)
			var hi2: float = float(ehp.max_value)
			var st2: float = float(ehp.step) if ehp.step > 0.0 else 0.05
			ehp.value = clampf(snappedf(randf_range(lo2, hi2), st2), lo2, hi2)


func _style_tight_spin(sb: SpinBox) -> void:
	if sb == null:
		return
	sb.add_theme_font_size_override("font_size", _ui_font_size)
	sb.custom_minimum_size.y = _ui_ctrl_h
	var le: LineEdit = sb.get_line_edit()
	if le:
		le.add_theme_font_size_override("font_size", _ui_font_size)


func _tighten_button_width(btn: BaseButton) -> void:
	if btn == null:
		return
	var font: Font = btn.get_theme_font("font")
	var fsz: int = btn.get_theme_font_size("font_size")
	if font == null:
		font = ThemeDB.fallback_font
	if fsz <= 0:
		fsz = ThemeDB.fallback_font_size
	var text_px: float = 0.0
	if font != null:
		text_px = font.get_string_size(btn.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fsz).x
	var w: float = maxf(36.0, text_px + 10.0)
	btn.custom_minimum_size = Vector2(w, _ui_ctrl_h)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN


func _ready() -> void:
	_ensure_drawer_scroll_wrapper()
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 220
	_drawer.anchor_left = _DRAWER_CLOSED_LEFT_ANCHOR
	_drawer.anchor_right = 1.0
	_drawer.anchor_top = _DRAWER_TOP_ANCHOR
	_drawer.anchor_bottom = _DRAWER_BOTTOM_ANCHOR
	_drawer.offset_left = 4.0
	_drawer.offset_right = -4.0
	_drawer.offset_top = 0.0
	_drawer.offset_bottom = 0.0
	_configure_quarter_spin(_wave_gap_spin, 12.0, 0.5, 120.0)
	_wave_count_spin.min_value = 1.0
	_wave_count_spin.max_value = 64.0
	_wave_count_spin.value = 8.0
	_wave_count_spin.value_changed.connect(_on_wave_count_changed)
	_wave_gap_spin.value_changed.connect(func(_v): pass)
	_cash_spin.min_value = 0.0
	_cash_spin.max_value = 2000000.0
	_cash_spin.step = 25.0
	_cash_spin.value = 350.0
	_cash_spin.update_on_text_changed = true
	_core_spin.min_value = 1.0
	_core_spin.max_value = 99999.0
	_core_spin.value = 250.0
	_boss_check.toggled.connect(_on_boss_toggled)
	_btn_close.pressed.connect(close_panel)
	if _btn_map_setup:
		_btn_map_setup.pressed.connect(_on_map_setup_pressed)
	if _btn_random_path:
		_btn_random_path.pressed.connect(_on_random_path_pressed)
	if _btn_maps_workshop:
		_btn_maps_workshop.pressed.connect(_on_maps_workshop_pressed)
	if _btn_tower_popup:
		_btn_tower_popup.pressed.connect(_open_tower_popup)
	if _btn_wave_popup:
		_btn_wave_popup.pressed.connect(_open_wave_popup)
	if _btn_tower_popup_close:
		_btn_tower_popup_close.pressed.connect(func(): _tower_popup.hide())
	if _btn_wave_popup_close:
		_btn_wave_popup_close.pressed.connect(func(): _wave_popup.hide())
	if _auto_l1_check:
		_auto_l1_check.toggled.connect(_on_auto_l1_toggled)
	if _btn_populate_l1:
		_btn_populate_l1.pressed.connect(_on_populate_l1_pressed)
	if _btn_edit_off:
		_btn_edit_off.pressed.connect(_on_edit_off_pressed)
	_btn_locator.pressed.connect(_on_locator_pressed)
	_btn_decor.pressed.connect(_on_decor_pressed)
	if _btn_decor_piece:
		var dpm: PopupMenu = _btn_decor_piece.get_popup()
		_btn_decor_piece.about_to_popup.connect(_build_decor_piece_menu)
		dpm.index_pressed.connect(_on_decor_piece_chosen_index)
	_btn_apply.pressed.connect(_apply_to_path_grid)
	_fill_boss_options()
	_build_tower_checkboxes()
	_build_background_ui()
	_ensure_iso_level_bg_selection_signal()
	_mount_sections_into_popups()
	_wave_popups_solid_and_opaque()
	call_deferred("_deferred_wrap_wave_scroll_panel")
	_apply_compact_styles()
	if get_viewport() != null and not get_viewport().size_changed.is_connected(_on_viewport_size_changed):
		get_viewport().size_changed.connect(_on_viewport_size_changed)
	_update_drawer_geometry()
	_on_boss_toggled(_boss_check.button_pressed)
	if _path_grid() == null:
		push_warning("LevelEditorPanel: path_grid_path %s did not resolve — Apply will not update the map." % str(path_grid_path))


func _ensure_iso_level_bg_selection_signal() -> void:
	var ilvl: Node = _iso_level_node()
	if ilvl == null or not ilvl.has_signal("background_selection_changed"):
		return
	if ilvl.background_selection_changed.is_connected(_on_iso_level_background_selection_changed):
		return
	ilvl.background_selection_changed.connect(_on_iso_level_background_selection_changed)


func _on_iso_level_background_selection_changed(_selected_id: String) -> void:
	_update_bg_scale_buttons()


func _ensure_drawer_scroll_wrapper() -> void:
	if _drawer_margin == null or _drawer_vbox == null:
		return
	var existing: ScrollContainer = _drawer_margin.get_node_or_null("DrawerScroll") as ScrollContainer
	if existing != null:
		_drawer_scroll = existing
		_drawer_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		return
	if _drawer_vbox.get_parent() is ScrollContainer:
		_drawer_scroll = _drawer_vbox.get_parent() as ScrollContainer
		_drawer_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		return
	var sc := ScrollContainer.new()
	sc.name = "DrawerScroll"
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_drawer_margin.add_child(sc)
	_drawer_margin.remove_child(_drawer_vbox)
	sc.add_child(_drawer_vbox)
	_drawer_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_drawer_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_drawer_scroll = sc


func _decor_menu_placeholder_tex() -> Texture2D:
	var img := Image.create(20, 10, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.08, 0.22, 0.14, 1.0))
	return ImageTexture.create_from_image(img)


func _decor_thumb_for_path(res_path: String) -> Texture2D:
	var sz := Vector2i(20, 10)
	var src := Image.load_from_file(res_path)
	if src == null or src.is_empty():
		var blank := Image.create(sz.x, sz.y, false, Image.FORMAT_RGBA8)
		blank.fill(Color(0.14, 0.12, 0.2, 1.0))
		return ImageTexture.create_from_image(blank)
	var im := src.duplicate()
	im.resize(sz.x, sz.y, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(im)


func _bg_thumb_for_path(res_path: String) -> Texture2D:
	if _bg_thumb_cache.has(res_path):
		var cached: Variant = _bg_thumb_cache[res_path]
		if cached is Texture2D:
			return cached as Texture2D
	var sz := Vector2i(28, 28)
	var src := Image.load_from_file(res_path)
	var out: Image
	if src == null or src.is_empty():
		out = Image.create(sz.x, sz.y, false, Image.FORMAT_RGBA8)
		out.fill(Color(0.14, 0.12, 0.2, 1.0))
	else:
		out = src.duplicate()
		out.resize(sz.x, sz.y, Image.INTERPOLATE_NEAREST)
	var tex: Texture2D = ImageTexture.create_from_image(out)
	_bg_thumb_cache[res_path] = tex
	return tex


func _build_decor_piece_menu() -> void:
	if _btn_decor_piece == null:
		return
	var pm: PopupMenu = _btn_decor_piece.get_popup()
	pm.clear()
	_style_inspector_popup(pm)
	_decor_popup_ids.clear()
	pm.add_icon_item(_decor_menu_placeholder_tex(), "Grass (plate)", 0)
	_decor_popup_ids.append("")
	var paths: PackedStringArray = IsoTilesetBuilder.list_decor_texture_paths()
	for i in range(paths.size()):
		var p: String = paths[i]
		var stem: String = p.get_file().get_basename()
		var tid: int = _decor_popup_ids.size()
		pm.add_icon_item(_decor_thumb_for_path(p), stem, tid)
		_decor_popup_ids.append(stem)


func _on_decor_piece_chosen_index(index: int) -> void:
	if index < 0 or index >= _decor_popup_ids.size():
		return
	var stem: String = _decor_popup_ids[index]
	var short: String = "Grass" if stem.is_empty() else stem
	if _btn_decor_piece:
		_btn_decor_piece.text = "Decor: %s ▾" % short
	var pg: Node = _path_grid()
	if pg and pg.has_method("set_decor_paint_id"):
		pg.call("set_decor_paint_id", stem)
	## Picking a piece = paint that piece: jump to decor edit when map tools are open (same rule as [method sync_tower_pad_button_style]).
	var mtl: Node = get_node_or_null("../../MapToolsLayer")
	if mtl != null and mtl.visible:
		var sm: Node = get_node_or_null(start_menu_path)
		if sm and sm.has_method("_set_edit_mode"):
			sm.call("_set_edit_mode", "decor")
		_notify_hud_refresh()


func _build_background_ui() -> void:
	if _locator_row == null:
		return
	_btn_bg_assets = Button.new()
	_btn_bg_assets.text = "BG assets..."
	_btn_bg_assets.custom_minimum_size = Vector2(_scaled_w(86.0), _ui_ctrl_h)
	_btn_bg_assets.pressed.connect(_open_bg_assets_popup)
	_locator_row.add_child(_btn_bg_assets)
	_btn_bg_edit = Button.new()
	_btn_bg_edit.text = "BG move"
	_btn_bg_edit.custom_minimum_size = Vector2(_scaled_w(64.0), _ui_ctrl_h)
	_btn_bg_edit.pressed.connect(_on_bg_edit_pressed)
	_locator_row.add_child(_btn_bg_edit)
	_btn_bg_scale_down = Button.new()
	_btn_bg_scale_down.text = "BG -"
	_btn_bg_scale_down.custom_minimum_size = Vector2(_scaled_w(44.0), _ui_ctrl_h)
	_btn_bg_scale_down.pressed.connect(func(): _on_bg_scale_nudge(-1))
	_locator_row.add_child(_btn_bg_scale_down)
	_btn_bg_scale_up = Button.new()
	_btn_bg_scale_up.text = "BG +"
	_btn_bg_scale_up.custom_minimum_size = Vector2(_scaled_w(44.0), _ui_ctrl_h)
	_btn_bg_scale_up.pressed.connect(func(): _on_bg_scale_nudge(1))
	_locator_row.add_child(_btn_bg_scale_up)
	_btn_bg_scale_reset = Button.new()
	_btn_bg_scale_reset.text = "BG 1x"
	_btn_bg_scale_reset.custom_minimum_size = Vector2(_scaled_w(48.0), _ui_ctrl_h)
	_btn_bg_scale_reset.pressed.connect(_on_bg_scale_reset_pressed)
	_locator_row.add_child(_btn_bg_scale_reset)
	_btn_bg_order_up = Button.new()
	_btn_bg_order_up.text = "BG ↑"
	_btn_bg_order_up.tooltip_text = "Move earlier in draw list (behind other BG sprites)."
	_btn_bg_order_up.custom_minimum_size = Vector2(_scaled_w(40.0), _ui_ctrl_h)
	_btn_bg_order_up.pressed.connect(func(): _on_bg_order_step(-1))
	_locator_row.add_child(_btn_bg_order_up)
	_btn_bg_order_down = Button.new()
	_btn_bg_order_down.text = "BG ↓"
	_btn_bg_order_down.tooltip_text = "Move later in draw list (in front of other BG sprites)."
	_btn_bg_order_down.custom_minimum_size = Vector2(_scaled_w(40.0), _ui_ctrl_h)
	_btn_bg_order_down.pressed.connect(func(): _on_bg_order_step(1))
	_locator_row.add_child(_btn_bg_order_down)
	_btn_bg_delete = Button.new()
	_btn_bg_delete.text = "BG del"
	_btn_bg_delete.tooltip_text = "Remove the selected background building from this map."
	_btn_bg_delete.custom_minimum_size = Vector2(_scaled_w(52.0), _ui_ctrl_h)
	_btn_bg_delete.pressed.connect(_on_bg_delete_pressed)
	_locator_row.add_child(_btn_bg_delete)
	_btn_bg_flip_lr = Button.new()
	_btn_bg_flip_lr.text = "BG flip"
	_btn_bg_flip_lr.tooltip_text = "Flip selected background building left/right."
	_btn_bg_flip_lr.custom_minimum_size = Vector2(_scaled_w(54.0), _ui_ctrl_h)
	_btn_bg_flip_lr.pressed.connect(_on_bg_flip_lr_pressed)
	_locator_row.add_child(_btn_bg_flip_lr)
	_btn_bg_copy = Button.new()
	_btn_bg_copy.text = "BG copy"
	_btn_bg_copy.tooltip_text = "Duplicate selected background building with current scale/flip."
	_btn_bg_copy.custom_minimum_size = Vector2(_scaled_w(58.0), _ui_ctrl_h)
	_btn_bg_copy.pressed.connect(_on_bg_copy_pressed)
	_locator_row.add_child(_btn_bg_copy)
	if _section_popups_row != null:
		_btn_bg_order = Button.new()
		_btn_bg_order.text = "BG order..."
		_btn_bg_order.custom_minimum_size = Vector2(_scaled_w(76.0), _ui_ctrl_h)
		_btn_bg_order.pressed.connect(_open_bg_order_popup)
		_section_popups_row.add_child(_btn_bg_order)
	_bg_assets_popup = PopupPanel.new()
	add_child(_bg_assets_popup)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 8)
	m.add_theme_constant_override("margin_top", 8)
	m.add_theme_constant_override("margin_right", 8)
	m.add_theme_constant_override("margin_bottom", 8)
	_bg_assets_popup.add_child(m)
	var vb := VBoxContainer.new()
	m.add_child(vb)
	var t := Label.new()
	t.text = "Background assets"
	vb.add_child(t)
	_bg_tree = Tree.new()
	_bg_tree.hide_root = true
	_bg_tree.custom_minimum_size = Vector2(_scaled_w(320.0), _scaled_w(240.0))
	_bg_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_bg_tree.item_activated.connect(_on_bg_tree_item_activated)
	_bg_tree.item_selected.connect(_on_bg_tree_item_selected)
	vb.add_child(_bg_tree)
	_bg_insert_btn = Button.new()
	_bg_insert_btn.text = "Insert at center"
	_bg_insert_btn.pressed.connect(_on_bg_insert_pressed)
	vb.add_child(_bg_insert_btn)
	_bg_order_popup = PopupPanel.new()
	add_child(_bg_order_popup)
	var m2 := MarginContainer.new()
	m2.add_theme_constant_override("margin_left", 8)
	m2.add_theme_constant_override("margin_top", 8)
	m2.add_theme_constant_override("margin_right", 8)
	m2.add_theme_constant_override("margin_bottom", 8)
	_bg_order_popup.add_child(m2)
	var vb2 := VBoxContainer.new()
	m2.add_child(vb2)
	var t2 := Label.new()
	t2.text = "Background draw order"
	vb2.add_child(t2)
	_bg_order_list = ItemList.new()
	_bg_order_list.custom_minimum_size = Vector2(_scaled_w(320.0), _scaled_w(220.0))
	_bg_order_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_bg_order_list.item_selected.connect(_on_bg_order_item_selected)
	vb2.add_child(_bg_order_list)
	var row := HBoxContainer.new()
	vb2.add_child(row)
	_bg_up_btn = Button.new()
	_bg_up_btn.text = "Up"
	_bg_up_btn.pressed.connect(func(): _move_bg_order(-1))
	row.add_child(_bg_up_btn)
	_bg_down_btn = Button.new()
	_bg_down_btn.text = "Down"
	_bg_down_btn.pressed.connect(func(): _move_bg_order(1))
	row.add_child(_bg_down_btn)
	_apply_compact_styles()


func _iso_level_node() -> Node:
	return get_node_or_null(iso_level_path)


func _open_bg_assets_popup() -> void:
	_refresh_bg_asset_tree()
	var vp: Viewport = get_viewport()
	var sz: Vector2 = vp.get_visible_rect().size if vp != null else Vector2(640.0, 360.0)
	_bg_assets_popup.popup_centered(Vector2i(int(clampf(sz.x * 0.58, 300.0, 560.0)), int(clampf(sz.y * 0.76, 260.0, 560.0))))


func _refresh_bg_asset_tree() -> void:
	if _bg_tree == null:
		return
	_bg_thumb_cache.clear()
	_bg_tree.clear()
	var root: TreeItem = _bg_tree.create_item()
	var ilvl: Node = _iso_level_node()
	if ilvl == null:
		return
	var root_path: String = "res://assets"
	if "background_asset_root" in ilvl:
		var cfg: String = str(ilvl.get("background_asset_root")).strip_edges()
		if not cfg.is_empty():
			root_path = cfg
	if DirAccess.open(root_path) == null:
		root_path = "res://assets"
	root.set_text(0, root_path.trim_prefix("res://"))
	root.set_selectable(0, false)
	_populate_bg_tree_from_dir(root_path, root)


func _populate_bg_tree_from_dir(dir_path: String, parent_item: TreeItem) -> void:
	var da: DirAccess = DirAccess.open(dir_path)
	if da == null:
		return
	var dirs: Array[String] = []
	var pngs: Array[String] = []
	da.list_dir_begin()
	while true:
		var nm: String = da.get_next()
		if nm.is_empty():
			break
		if nm == "." or nm == "..":
			continue
		if da.current_is_dir():
			dirs.append(nm)
		elif nm.get_extension().to_lower() == "png":
			pngs.append(nm)
	da.list_dir_end()
	dirs.sort()
	pngs.sort()
	for d in dirs:
		var child_path: String = "%s/%s" % [dir_path, d]
		var ti: TreeItem = _bg_tree.create_item(parent_item)
		ti.set_text(0, d)
		ti.set_selectable(0, false)
		ti.collapsed = false
		_populate_bg_tree_from_dir(child_path, ti)
	for f in pngs:
		var file_path: String = "%s/%s" % [dir_path, f]
		var leaf: TreeItem = _bg_tree.create_item(parent_item)
		leaf.set_text(0, f)
		leaf.set_icon(0, _bg_thumb_for_path(file_path))
		leaf.set_selectable(0, true)
		leaf.set_metadata(0, file_path)


func _on_bg_tree_item_activated() -> void:
	_on_bg_insert_pressed()
	if _bg_assets_popup != null and _bg_assets_popup.visible:
		_bg_assets_popup.hide()


func _on_bg_tree_item_selected() -> void:
	if _bg_tree == null or _bg_insert_btn == null:
		return
	var ti: TreeItem = _bg_tree.get_selected()
	if ti == null:
		_bg_insert_btn.text = "Insert at center"
		return
	var path: String = str(ti.get_metadata(0)).strip_edges()
	_bg_insert_btn.text = "Insert at center: %s" % path.get_file() if not path.is_empty() else "Insert at center"


func _on_bg_insert_pressed() -> void:
	if _bg_tree == null:
		return
	var ti: TreeItem = _bg_tree.get_selected()
	if ti == null:
		return
	var md: Variant = ti.get_metadata(0)
	var path: String = str(md).strip_edges()
	if path.is_empty():
		return
	var mtl: Node = get_node_or_null("../../MapToolsLayer")
	if mtl != null and mtl.visible:
		var hud0: Node = get_parent()
		if hud0 and hud0.has_method("map_tools_request_map_setup_toggle"):
			await hud0.map_tools_request_map_setup_toggle()
	## [StartMenu._on_iso_play_pressed] may skip closing Map setup when Iso ingest fails; BG must still be placed on a visible battlefield.
	var hud_show: Node = get_parent()
	if hud_show and hud_show.has_method("ensure_battlefield_visible"):
		hud_show.call("ensure_battlefield_visible")
	var ilvl: Node = _iso_level_node()
	if ilvl and ilvl.has_method("insert_background_asset_at_view_center"):
		var ok: bool = bool(ilvl.call("insert_background_asset_at_view_center", path))
		if not ok:
			push_warning("LevelEditorPanel: failed to insert background asset: %s" % path)
		else:
			if ilvl.has_method("set_background_edit_mode"):
				ilvl.call("set_background_edit_mode", true)
			_update_bg_edit_button()
	_refresh_bg_order_list()


func _open_bg_order_popup() -> void:
	_refresh_bg_order_list()
	var vp: Viewport = get_viewport()
	var sz: Vector2 = vp.get_visible_rect().size if vp != null else Vector2(640.0, 360.0)
	_bg_order_popup.popup_centered(Vector2i(int(clampf(sz.x * 0.5, 300.0, 540.0)), int(clampf(sz.y * 0.7, 220.0, 500.0))))


func _refresh_bg_order_list() -> void:
	if _bg_order_list == null:
		return
	_bg_order_list.clear()
	_bg_order_ids.clear()
	var ilvl: Node = _iso_level_node()
	if ilvl == null or not ilvl.has_method("background_hierarchy_entries"):
		return
	var rows: Variant = ilvl.call("background_hierarchy_entries")
	if not (rows is Array):
		return
	for r in rows as Array:
		if not (r is Dictionary):
			continue
		var d: Dictionary = r as Dictionary
		var id: String = str(d.get("id", ""))
		if id.is_empty():
			continue
		_bg_order_ids.append(id)
		_bg_order_list.add_item(str(d.get("name", id)))
	_update_bg_scale_buttons()


func _move_bg_order(delta: int) -> void:
	if _bg_order_list == null:
		return
	var sel: PackedInt32Array = _bg_order_list.get_selected_items()
	if sel.is_empty():
		return
	var idx: int = int(sel[0])
	if idx < 0 or idx >= _bg_order_ids.size():
		return
	var id: String = _bg_order_ids[idx]
	var ilvl: Node = _iso_level_node()
	if ilvl and ilvl.has_method("move_background_asset"):
		if bool(ilvl.call("move_background_asset", id, delta)):
			_refresh_bg_order_list()
			var new_idx: int = clampi(idx + delta, 0, _bg_order_list.item_count - 1)
			if new_idx >= 0 and new_idx < _bg_order_list.item_count:
				_bg_order_list.select(new_idx)


func _on_bg_edit_pressed() -> void:
	var ilvl: Node = _iso_level_node()
	if ilvl == null or not ilvl.has_method("set_background_edit_mode") or not ilvl.has_method("is_background_edit_mode"):
		return
	var on: bool = not bool(ilvl.call("is_background_edit_mode"))
	ilvl.call("set_background_edit_mode", on)
	if on:
		## Keep one active placement/edit mode at a time.
		var sm: Node = get_node_or_null(start_menu_path)
		if sm and sm.has_method("_set_edit_mode"):
			sm.call("_set_edit_mode", "none")
	_update_bg_edit_button()


func _on_bg_order_item_selected(index: int) -> void:
	if index < 0 or index >= _bg_order_ids.size():
		return
	var id: String = _bg_order_ids[index]
	var ilvl: Node = _iso_level_node()
	if ilvl != null and ilvl.has_method("select_background_asset_by_id"):
		ilvl.call("select_background_asset_by_id", id)
	_update_bg_scale_buttons()


func _on_bg_scale_step(multiplier: float) -> void:
	var ilvl: Node = _iso_level_node()
	if ilvl == null or not ilvl.has_method("scale_selected_background_asset"):
		return
	if bool(ilvl.call("scale_selected_background_asset", multiplier)):
		_update_bg_scale_buttons()


func _on_bg_scale_nudge(steps: int) -> void:
	var ilvl: Node = _iso_level_node()
	if ilvl == null or not ilvl.has_method("nudge_selected_background_asset_scale"):
		return
	if bool(ilvl.call("nudge_selected_background_asset_scale", steps)):
		_update_bg_scale_buttons()


func _on_bg_scale_reset_pressed() -> void:
	var ilvl: Node = _iso_level_node()
	if ilvl == null or not ilvl.has_method("set_selected_background_asset_scale"):
		return
	if bool(ilvl.call("set_selected_background_asset_scale", 1.0)):
		_update_bg_scale_buttons()


func _on_bg_flip_lr_pressed() -> void:
	var ilvl: Node = _iso_level_node()
	if ilvl == null or not ilvl.has_method("flip_selected_background_asset_x"):
		return
	if bool(ilvl.call("flip_selected_background_asset_x")):
		_update_bg_scale_buttons()


func _on_bg_copy_pressed() -> void:
	var ilvl: Node = _iso_level_node()
	if ilvl == null or not ilvl.has_method("duplicate_selected_background_asset"):
		return
	if bool(ilvl.call("duplicate_selected_background_asset")):
		_update_bg_scale_buttons()
		if _bg_order_popup != null and _bg_order_popup.visible:
			_refresh_bg_order_list()


func _on_bg_order_step(delta: int) -> void:
	var ilvl: Node = _iso_level_node()
	if ilvl == null or not ilvl.has_method("move_selected_background_asset_order"):
		return
	if bool(ilvl.call("move_selected_background_asset_order", delta)):
		_update_bg_scale_buttons()
		if _bg_order_popup != null and _bg_order_popup.visible:
			_refresh_bg_order_list()


func _on_bg_delete_pressed() -> void:
	var ilvl: Node = _iso_level_node()
	if ilvl == null or not ilvl.has_method("delete_selected_background_asset"):
		return
	if bool(ilvl.call("delete_selected_background_asset")):
		_update_bg_scale_buttons()
		if _bg_order_popup != null and _bg_order_popup.visible:
			_refresh_bg_order_list()


func _update_bg_scale_buttons() -> void:
	var ilvl: Node = _iso_level_node()
	var can_scale: bool = false
	var scale_value: float = 1.0
	var order_idx: int = -1
	var order_count: int = 0
	if ilvl != null and ilvl.has_method("get_selected_background_asset_id"):
		var sid: String = str(ilvl.call("get_selected_background_asset_id"))
		can_scale = not sid.is_empty()
		if can_scale and ilvl.has_method("background_hierarchy_entries"):
			var rows: Variant = ilvl.call("background_hierarchy_entries")
			if rows is Array:
				var i: int = 0
				for r in rows as Array:
					if r is Dictionary and str((r as Dictionary).get("id", "")) == sid:
						order_idx = i
						break
					i += 1
				order_count = (rows as Array).size()
	if ilvl != null and ilvl.has_method("get_selected_background_asset_scale"):
		scale_value = float(ilvl.call("get_selected_background_asset_scale"))
	if _btn_bg_scale_down != null:
		_btn_bg_scale_down.disabled = not can_scale
	if _btn_bg_scale_up != null:
		_btn_bg_scale_up.disabled = not can_scale
	if _btn_bg_scale_reset != null:
		_btn_bg_scale_reset.disabled = not can_scale
		_btn_bg_scale_reset.text = "BG %.2fx" % maxf(0.01, scale_value) if can_scale else "BG 1x"
	if _btn_bg_order_up != null:
		_btn_bg_order_up.disabled = not can_scale or order_idx < 0 or order_idx <= 0
	if _btn_bg_order_down != null:
		_btn_bg_order_down.disabled = not can_scale or order_idx < 0 or order_idx >= order_count - 1
	if _btn_bg_delete != null:
		_btn_bg_delete.disabled = not can_scale
	if _btn_bg_flip_lr != null:
		_btn_bg_flip_lr.disabled = not can_scale
	if _btn_bg_copy != null:
		_btn_bg_copy.disabled = not can_scale


func _update_bg_edit_button() -> void:
	if _btn_bg_edit == null:
		return
	var ilvl: Node = _iso_level_node()
	var on: bool = ilvl != null and ilvl.has_method("is_background_edit_mode") and bool(ilvl.call("is_background_edit_mode"))
	_btn_bg_edit.text = "BG move ✓" if on else "BG move"
	_update_bg_scale_buttons()


func _configure_quarter_spin(sb: SpinBox, def_val: float, min_v: float, max_v: float) -> void:
	if sb == null:
		return
	sb.min_value = min_v
	sb.max_value = max_v
	sb.step = 0.25
	sb.value = def_val
	sb.update_on_text_changed = true


func _fill_boss_options() -> void:
	_boss_option.clear()
	var opts: PackedStringArray = PackedStringArray([
		"Boss_Placeholder_01",
		"Boss_Placeholder_02",
		"MiniBoss_01",
		"MiniBoss_02",
		"B1",
		"B2",
		"B3",
		"B4",
		"B5",
	])
	for s in opts:
		_boss_option.add_item(s)
	_style_inspector_popup(_boss_option.get_popup())


func _build_tower_checkboxes() -> void:
	for c in _tower_checks_vbox.get_children():
		c.queue_free()
	_tower_checkboxes.clear()
	var ids: PackedStringArray = LevelData.default_allowed_towers()
	for tid in ids:
		var cb := CheckBox.new()
		cb.text = _tower_display_name(str(tid))
		cb.set_meta("tower_id", str(tid))
		cb.button_pressed = true
		_tower_checks_vbox.add_child(cb)
		_tower_checkboxes.append(cb)


func _tower_display_name(tower_id: String) -> String:
	var norm: String = IsoTowerRuntime.normalize_id(str(tower_id))
	if BalanceTable.is_loaded():
		var row: Dictionary = BalanceTable.get_tower(norm)
		if not row.is_empty():
			return "%s — %s" % [tower_id, str(row.get("name", tower_id))]
	return IsoTowerRuntime.display_name(norm)


func _path_grid() -> Node:
	return get_node_or_null(path_grid_path)


func _on_boss_toggled(pressed: bool) -> void:
	_boss_option.visible = pressed


func _on_wave_count_changed(v: float) -> void:
	if _wave_sync_silent:
		return
	var n: int = clampi(int(round(v)), 1, 64)
	## Avoid wiping all wave rows when the spin emits the same count (focus noise, clamp round-trips).
	if n == _wave_row_nodes().size():
		return
	_rebuild_wave_rows(n)


func _wave_row_nodes() -> Array:
	var out: Array = []
	for n in _wave_rows_vbox.get_children():
		if n is MarginContainer:
			out.append(n)
	return out


func _new_enemy_entry_row(slot_idx_1: int, src: Dictionary = {}) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", _U_ROW_GAP)
	var slot := Label.new()
	slot.text = "#%d" % slot_idx_1
	slot.custom_minimum_size.x = _scaled_w(24.0)
	slot.add_theme_font_size_override("font_size", _ui_font_size)
	var enemy_opt := OptionButton.new()
	enemy_opt.custom_minimum_size = Vector2(_scaled_w(82.0), _ui_ctrl_h)
	enemy_opt.add_theme_font_size_override("font_size", _ui_font_size)
	for lbl in _enemy_option_labels():
		enemy_opt.add_item(lbl)
	_style_inspector_popup(enemy_opt.get_popup())
	var sp_spd := SpinBox.new()
	sp_spd.prefix = "Spd "
	sp_spd.min_value = 0.1
	sp_spd.max_value = 8.0
	sp_spd.step = 0.05
	sp_spd.value = float(LevelData.wave_get(src, "editor_speed_mul", 1.0))
	sp_spd.custom_minimum_size.x = _scaled_w(44.0)
	_style_tight_spin(sp_spd)
	var sp_hp := SpinBox.new()
	sp_hp.prefix = "HP "
	sp_hp.min_value = 0.1
	sp_hp.max_value = 20.0
	sp_hp.step = 0.05
	sp_hp.value = float(LevelData.wave_get(src, "editor_hp_mul", 1.0))
	sp_hp.custom_minimum_size.x = _scaled_w(44.0)
	_style_tight_spin(sp_hp)
	var burst_cb := CheckBox.new()
	burst_cb.text = "BURST"
	burst_cb.button_pressed = bool(LevelData.wave_get(src, "burst", false))
	burst_cb.custom_minimum_size.x = _scaled_w(56.0)
	burst_cb.tooltip_text = "When on, this slot spawns the number in the spinbox with 0.125–0.75s random delays between spawns. The wave Gap (s) still applies after the full burst, before the next slot."
	burst_cb.add_theme_font_size_override("font_size", _ui_font_size)
	var sp_burst_n := SpinBox.new()
	sp_burst_n.prefix = ""
	sp_burst_n.min_value = 1.0
	sp_burst_n.max_value = 500.0
	sp_burst_n.value = float(maxi(1, int(LevelData.wave_get(src, "burst_count", 3))))
	sp_burst_n.custom_minimum_size.x = _scaled_w(40.0)
	sp_burst_n.update_on_text_changed = true
	sp_burst_n.tooltip_text = "How many enemies in this BURST. Ignored when BURST is off."
	_style_tight_spin(sp_burst_n)
	var eid: String = str(LevelData.wave_get(src, "enemy_id", LevelData.DEFAULT_ENEMY_ID))
	_select_enemy_option_for_id(enemy_opt, eid)
	hb.add_child(slot)
	hb.add_child(enemy_opt)
	hb.add_child(sp_spd)
	hb.add_child(sp_hp)
	hb.add_child(burst_cb)
	hb.add_child(sp_burst_n)
	hb.set_meta("enemy_opt", enemy_opt)
	hb.set_meta("spd", sp_spd)
	hb.set_meta("hp", sp_hp)
	hb.set_meta("burst", burst_cb)
	hb.set_meta("burst_n", sp_burst_n)
	if sp_burst_n:
		sp_burst_n.editable = burst_cb.button_pressed
	burst_cb.toggled.connect(func(on: bool):
		if sp_burst_n:
			sp_burst_n.editable = on
		_apply_to_path_grid()
	)
	sp_burst_n.value_changed.connect(func(_v: float):
		_apply_to_path_grid()
	)
	return hb


## Snapshot current per-enemy UI so changing the wave size spin does not reset types / muls to defaults.
func _collect_enemy_entries_from_wave_row(row: MarginContainer) -> Array:
	var entries: Array = []
	var ebox: VBoxContainer = row.get_meta("enemy_rows_box") as VBoxContainer
	if ebox == null:
		return entries
	for en in ebox.get_children():
		if not (en is HBoxContainer):
			continue
		var erh: HBoxContainer = en as HBoxContainer
		var eopt: OptionButton = erh.get_meta("enemy_opt") as OptionButton
		var espd: SpinBox = erh.get_meta("spd") as SpinBox
		var ehp: SpinBox = erh.get_meta("hp") as SpinBox
		var bcb: CheckBox = erh.get_meta("burst", null) as CheckBox
		var sbn: SpinBox = erh.get_meta("burst_n", null) as SpinBox
		var eid: String = LevelData.DEFAULT_ENEMY_ID
		if eopt != null and eopt.item_count > 0:
			eid = _enemy_id_from_label(eopt.get_item_text(eopt.selected))
		var burst_on: bool = bcb != null and bcb.button_pressed
		var bcnt: int = maxi(1, int(sbn.value)) if sbn else 1
		bcnt = clampi(bcnt, 1, 500)
		entries.append({
			"enemy_id": eid,
			"editor_speed_mul": maxf(0.05, float(espd.value if espd else 1.0)),
			"editor_hp_mul": maxf(0.05, float(ehp.value if ehp else 1.0)),
			"burst": burst_on,
			"burst_count": bcnt,
		})
	return entries


func _rebuild_enemy_rows_in_wave(row: MarginContainer, desired_count: int, src_entries: Array = []) -> void:
	var box: VBoxContainer = row.get_meta("enemy_rows_box") as VBoxContainer
	if box == null:
		return
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	desired_count = clampi(desired_count, 1, 500)
	for i in range(desired_count):
		var src: Dictionary = {}
		if i < src_entries.size() and src_entries[i] is Dictionary:
			src = src_entries[i] as Dictionary
		var e_row: HBoxContainer = _new_enemy_entry_row(i + 1, src)
		box.add_child(e_row)


func _rebuild_wave_rows(count: int) -> void:
	for c in _wave_rows_vbox.get_children():
		_wave_rows_vbox.remove_child(c)
		c.queue_free()
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", _U_ROW_GAP)
	var h_wave := Label.new()
	h_wave.text = "Wave"
	h_wave.custom_minimum_size.x = _scaled_w(30.0)
	h_wave.add_theme_font_size_override("font_size", _ui_font_size)
	var h_cnt := Label.new()
	h_cnt.text = "Count"
	h_cnt.custom_minimum_size.x = _scaled_w(74.0)
	h_cnt.tooltip_text = "Enemies per wave."
	h_cnt.add_theme_font_size_override("font_size", _ui_font_size)
	var h_iv := Label.new()
	h_iv.text = "Gap s"
	h_iv.custom_minimum_size.x = _scaled_w(56.0)
	h_iv.tooltip_text = "Seconds between spawns in this wave."
	h_iv.add_theme_font_size_override("font_size", _ui_font_size)
	head.add_child(h_wave)
	head.add_child(h_cnt)
	head.add_child(h_iv)
	_wave_rows_vbox.add_child(head)
	for i in range(count):
		var row: MarginContainer = MarginContainer.new()
		row.add_theme_constant_override("margin_left", 2)
		row.add_theme_constant_override("margin_right", 2)
		row.add_theme_constant_override("margin_top", 0)
		row.add_theme_constant_override("margin_bottom", 1)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", _U_ROW_GAP)
		row.add_child(vb)
		var title := Label.new()
		title.text = "Wave %d" % (i + 1)
		title.add_theme_color_override("font_color", Color(0.75, 0.95, 1.0, 1.0))
		title.add_theme_font_size_override("font_size", _ui_font_size)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", _U_ROW_GAP)
		vb.add_child(hb)
		hb.add_child(title)
		title.custom_minimum_size.x = _scaled_w(30.0)
		title.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var sp_cnt := SpinBox.new()
		sp_cnt.prefix = ""
		sp_cnt.min_value = 1.0
		sp_cnt.max_value = 500.0
		sp_cnt.value = 8.0
		sp_cnt.custom_minimum_size.x = _scaled_w(74.0)
		sp_cnt.tooltip_text = "Amount of enemies per wave."
		_style_tight_spin(sp_cnt)
		var sp_iv := SpinBox.new()
		sp_iv.prefix = ""
		_configure_quarter_spin(sp_iv, 3.0, 0.25, 120.0)
		sp_iv.custom_minimum_size.x = _scaled_w(56.0)
		sp_iv.tooltip_text = "Time between enemies per wave (seconds)."
		_style_tight_spin(sp_iv)
		var traits_edit := LineEdit.new()
		traits_edit.placeholder_text = "traits: auto (e.g. swift,armored)"
		traits_edit.tooltip_text = "Optional wave traits CSV: swift, armored, shielded, swarm, phase, volatile, regen, juggernaut."
		traits_edit.custom_minimum_size = Vector2(_scaled_w(150.0), _ui_ctrl_h)
		traits_edit.add_theme_font_size_override("font_size", _ui_font_size)
		for s in [sp_cnt, sp_iv]:
			hb.add_child(s)
		hb.add_child(traits_edit)
		var enemy_rows_box := VBoxContainer.new()
		enemy_rows_box.add_theme_constant_override("separation", _U_ROW_GAP)
		vb.add_child(enemy_rows_box)
		var rand_tools := HBoxContainer.new()
		rand_tools.add_theme_constant_override("separation", _U_ROW_GAP)
		var btn_rand_types := Button.new()
		btn_rand_types.text = "Rand types"
		btn_rand_types.custom_minimum_size = Vector2(_scaled_w(60.0), _ui_ctrl_h)
		btn_rand_types.tooltip_text = "Pick a random enemy type (S/M/L/XL sheet ids) for each slot in this wave."
		btn_rand_types.pressed.connect(func(): _randomize_wave_enemy_types(row))
		var btn_rand_stats := Button.new()
		btn_rand_stats.text = "Rand stats"
		btn_rand_stats.custom_minimum_size = Vector2(_scaled_w(60.0), _ui_ctrl_h)
		btn_rand_stats.tooltip_text = "Randomize Spd and HP multipliers for each slot in this wave."
		btn_rand_stats.pressed.connect(func(): _randomize_wave_enemy_stats(row))
		btn_rand_types.add_theme_font_size_override("font_size", _ui_font_size)
		btn_rand_stats.add_theme_font_size_override("font_size", _ui_font_size)
		rand_tools.add_child(btn_rand_types)
		rand_tools.add_child(btn_rand_stats)
		vb.add_child(rand_tools)
		row.set_meta("cnt", sp_cnt)
		row.set_meta("iv", sp_iv)
		row.set_meta("traits_edit", traits_edit)
		row.set_meta("enemy_rows_box", enemy_rows_box)
		sp_cnt.value_changed.connect(func(v: float):
			if _wave_sync_silent:
				return
			var new_n: int = clampi(int(round(v)), 1, 500)
			var prev_entries: Array = _collect_enemy_entries_from_wave_row(row)
			if new_n == prev_entries.size():
				return
			_rebuild_enemy_rows_in_wave(row, new_n, prev_entries)
		)
		_wave_rows_vbox.add_child(row)
		_rebuild_enemy_rows_in_wave(row, int(sp_cnt.value))


func _apply_compact_styles() -> void:
	var nodes: Array = find_children("*", "", true, false)
	for n in nodes:
		if n is Button:
			var b: Button = n as Button
			b.add_theme_font_size_override("font_size", _ui_font_size)
			_tighten_button_width(b)
		elif n is Label:
			var l: Label = n as Label
			l.add_theme_font_size_override("font_size", _ui_font_size)
		elif n is SpinBox:
			_style_tight_spin(n as SpinBox)
		elif n is OptionButton:
			var ob: OptionButton = n as OptionButton
			ob.add_theme_font_size_override("font_size", _ui_font_size)
			ob.custom_minimum_size.y = _ui_ctrl_h
			_style_inspector_popup(ob.get_popup())
		elif n is LineEdit:
			var le: LineEdit = n as LineEdit
			le.add_theme_font_size_override("font_size", _ui_font_size)
			le.custom_minimum_size.y = _ui_ctrl_h
		elif n is MenuButton:
			var mb: MenuButton = n as MenuButton
			mb.add_theme_font_size_override("font_size", _ui_font_size)
			_tighten_button_width(mb)
			_style_inspector_popup(mb.get_popup())
		elif n is CheckBox:
			var cb: CheckBox = n as CheckBox
			cb.add_theme_font_size_override("font_size", _ui_font_size)
		elif n is HBoxContainer:
			(n as HBoxContainer).add_theme_constant_override("separation", 1)
		elif n is FlowContainer:
			var fc: FlowContainer = n as FlowContainer
			fc.add_theme_constant_override("h_separation", 1)
			fc.add_theme_constant_override("v_separation", 2)
		elif n is VBoxContainer:
			(n as VBoxContainer).add_theme_constant_override("separation", 2)


func _split_boss_tail(waves: Array) -> Dictionary:
	if waves.is_empty():
		return {"core": waves, "boss_id": ""}
	var last: Variant = waves[waves.size() - 1]
	if not (last is Dictionary):
		return {"core": waves, "boss_id": ""}
	var ld: Dictionary = last as Dictionary
	var bid: String = str(ld.get("boss_id", "")).strip_edges()
	if bid.is_empty():
		return {"core": waves, "boss_id": ""}
	if int(ld.get("count", 0)) != 1:
		return {"core": waves, "boss_id": ""}
	var copy: Array = waves.duplicate()
	copy.remove_at(copy.size() - 1)
	return {"core": copy, "boss_id": bid}


func _sync_from_path_grid() -> void:
	var pg: Node = _path_grid()
	if pg == null:
		return
	_wave_sync_silent = true
	var waves: Array = []
	var mw: Variant = pg.get("map_waves")
	if mw is Array:
		waves = (mw as Array).duplicate(true)
	var split: Dictionary = _split_boss_tail(waves)
	var core_waves: Array = split.get("core", []) as Array
	var boss_id: String = str(split.get("boss_id", ""))
	_cash_spin.value = float(pg.get("map_starting_cash"))
	_wave_gap_spin.value = float(pg.get("map_wave_time_between_waves"))
	var wc: int = maxi(1, core_waves.size())
	_rebuild_wave_rows(wc)
	_wave_count_spin.value = float(wc)
	var rows: Array = _wave_row_nodes()
	for i in range(mini(rows.size(), core_waves.size())):
		if not (core_waves[i] is Dictionary):
			continue
		var w: Dictionary = core_waves[i] as Dictionary
		var row: MarginContainer = rows[i] as MarginContainer
		(row.get_meta("cnt") as SpinBox).value = float(int(w.get("count", 8)))
		var iv: float = float(w.get("spawn_interval_sec", 3.0))
		(row.get_meta("iv") as SpinBox).value = iv
		var tr_le: LineEdit = row.get_meta("traits_edit") as LineEdit
		if tr_le != null:
			var explicit_traits: Array[String] = _explicit_traits_from_wave(w)
			tr_le.text = _traits_csv_from_array(explicit_traits)
		var entries: Array = LevelData.enemy_entries_from_wave(w)
		if entries.is_empty():
			var c0: int = maxi(1, int(LevelData.wave_get(w, "count", 1)))
			var wave_spd: float = float(LevelData.wave_get(w, "editor_speed_mul", 1.0))
			var wave_hp: float = float(LevelData.wave_get(w, "editor_hp_mul", 1.0))
			for si in range(c0):
				var eid0: String = LevelData.resolve_enemy_id_for_spawn(w, si + 1, c0)
				entries.append({
					"enemy_id": eid0,
					"editor_speed_mul": wave_spd,
					"editor_hp_mul": wave_hp,
					"burst": false,
					"burst_count": 1,
				})
		_rebuild_enemy_rows_in_wave(row, int((row.get_meta("cnt") as SpinBox).value), entries)
	var ld: Variant = pg.get("map_level_data")
	var allow: Array = []
	if ld is Dictionary:
		var d: Dictionary = ld as Dictionary
		_core_spin.value = float(maxi(1, int(d.get("core_strength", 250))))
		_boss_check.set_pressed_no_signal(not boss_id.is_empty() or bool(d.get("boss_after_last_wave", false)))
		var bt: String = str(d.get("boss_type", boss_id))
		if not bt.is_empty():
			_select_boss_option(bt)
		elif not boss_id.is_empty():
			_select_boss_option(boss_id)
		var at: Variant = d.get("allowed_tower_ids", [])
		if at is Array:
			allow = at as Array
	else:
		var fl: Node = get_node_or_null(finish_line_path)
		if fl and "max_health" in fl:
			_core_spin.value = float(fl.max_health)
		_boss_check.set_pressed_no_signal(not boss_id.is_empty())
		if not boss_id.is_empty():
			_select_boss_option(boss_id)
	for cb in _tower_checkboxes:
		var tid: String = str(cb.get_meta("tower_id"))
		if allow.is_empty():
			cb.button_pressed = true
		else:
			cb.button_pressed = _array_contains_string(allow, tid)
	_on_boss_toggled(_boss_check.button_pressed)
	_wave_sync_silent = false


func _array_contains_string(arr: Array, s: String) -> bool:
	for x in arr:
		if str(x) == s:
			return true
	return false


func _select_boss_option(boss_type: String) -> void:
	var want: String = boss_type.strip_edges()
	for j in range(_boss_option.item_count):
		if _boss_option.get_item_text(j) == want:
			_boss_option.select(j)
			return


func _select_enemy_option_for_id(ob: OptionButton, eid: String) -> void:
	if ob == null:
		return
	for j in range(ob.item_count):
		if _enemy_id_from_label(ob.get_item_text(j)) == eid:
			ob.select(j)
			return
	if ob.item_count > 0:
		ob.select(0)


func _gather_allowed_tower_ids() -> Array:
	var all_on: bool = true
	var sel: Array = []
	for cb in _tower_checkboxes:
		var tid: String = str(cb.get_meta("tower_id"))
		if cb.button_pressed:
			sel.append(tid)
		else:
			all_on = false
	if all_on:
		return []
	return sel


func _wave_dict_from_row(row: MarginContainer) -> Dictionary:
	var entries: Array = []
	var ebox: VBoxContainer = row.get_meta("enemy_rows_box") as VBoxContainer
	if ebox != null:
		for en in ebox.get_children():
			if not (en is HBoxContainer):
				continue
			var erh: HBoxContainer = en as HBoxContainer
			var eopt: OptionButton = erh.get_meta("enemy_opt") as OptionButton
			var espd: SpinBox = erh.get_meta("spd") as SpinBox
			var ehp: SpinBox = erh.get_meta("hp") as SpinBox
			var eid: String = LevelData.DEFAULT_ENEMY_ID
			if eopt != null and eopt.item_count > 0:
				eid = _enemy_id_from_label(eopt.get_item_text(eopt.selected))
			var bcb3: CheckBox = erh.get_meta("burst", null) as CheckBox
			var sbn3: SpinBox = erh.get_meta("burst_n", null) as SpinBox
			var bon3: bool = bcb3 != null and bcb3.button_pressed
			var bnv3: int = maxi(1, int(sbn3.value)) if sbn3 else 1
			bnv3 = clampi(bnv3, 1, 500)
			entries.append({
				"enemy_id": eid,
				"editor_speed_mul": maxf(0.05, float(espd.value if espd else 1.0)),
				"editor_hp_mul": maxf(0.05, float(ehp.value if ehp else 1.0)),
				"burst": bon3,
				"burst_count": bnv3,
			})
	if entries.is_empty():
		entries.append({
			"enemy_id": LevelData.DEFAULT_ENEMY_ID,
			"editor_speed_mul": 1.0,
			"editor_hp_mul": 1.0,
			"burst": false,
			"burst_count": 1,
		})
	var enemy_types: Array = []
	for e in entries:
		if e is Dictionary:
			enemy_types.append(str((e as Dictionary).get("enemy_id", LevelData.DEFAULT_ENEMY_ID)))
	var out: Dictionary = {
		"worm_type": "worm",
		"enemy_id": str(enemy_types[0]),
		"enemy_entries": entries,
		"enemy_types": enemy_types,
		"deployment_mode": "sequential",
		"count": entries.size(),
		"spawn_interval_sec": float((row.get_meta("iv") as SpinBox).value),
	}
	var traits_edit: LineEdit = row.get_meta("traits_edit") as LineEdit
	if traits_edit != null:
		var traits: Array[String] = _traits_array_from_csv(traits_edit.text)
		if not traits.is_empty():
			out["traits"] = traits
	return out


## Before save / play, push wave UI from this panel to [PathGrid] (so [b]Save[/b] is not limited to the StartMenu dock). No-op if wave rows are not built yet.
func flush_waves_to_path_grid() -> void:
	if _path_grid() == null:
		return
	if _wave_row_nodes().is_empty():
		return
	_apply_to_path_grid()


func _wave_popups_solid_and_opaque() -> void:
	if _wave_popup:
		if _wave_popup is Window:
			(_wave_popup as Window).transparent = false
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = Color(0.1, 0.12, 0.2, 1.0)
		sb.set_corner_radius_all(6)
		sb.set_content_margin_all(8)
		_wave_popup.add_theme_stylebox_override("panel", sb)
	if _tower_popup:
		if _tower_popup is Window:
			(_tower_popup as Window).transparent = false
		var st: StyleBoxFlat = StyleBoxFlat.new()
		st.bg_color = Color(0.1, 0.12, 0.2, 1.0)
		st.set_corner_radius_all(6)
		st.set_content_margin_all(8)
		_tower_popup.add_theme_stylebox_override("panel", st)


## Dark backing behind the in-drawer wave [ScrollContainer] (same panel as the wave popup).
func _deferred_wrap_wave_scroll_panel() -> void:
	if not is_instance_valid(_wave_scroll) or not is_instance_valid(_wave_rows_vbox):
		return
	if _wave_scroll.get_meta("opaque_wrapped", false):
		return
	var parent: Control = _wave_scroll.get_parent() as Control
	if parent == null:
		return
	var idx: int = _wave_scroll.get_index()
	var wrap: Panel = Panel.new()
	var sb2: StyleBoxFlat = StyleBoxFlat.new()
	sb2.bg_color = Color(0.08, 0.1, 0.16, 1.0)
	sb2.set_content_margin_all(0)
	wrap.add_theme_stylebox_override("panel", sb2)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.size_flags_vertical = _wave_scroll.size_flags_vertical
	wrap.size_flags_horizontal = _wave_scroll.size_flags_horizontal
	wrap.custom_minimum_size = _wave_scroll.custom_minimum_size
	parent.remove_child(_wave_scroll)
	parent.add_child(wrap)
	parent.move_child(wrap, idx)
	wrap.add_child(_wave_scroll)
	_wave_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, 0, 0)
	_wave_scroll.set_meta("opaque_wrapped", true)


func _apply_to_path_grid() -> void:
	var pg: Node = _path_grid()
	if pg == null or not pg.has_method("set_wave_config_from_editor"):
		return
	var waves: Array = []
	var intervals: Array = []
	for row_n in _wave_rows_vbox.get_children():
		if not (row_n is MarginContainer):
			continue
		var row: MarginContainer = row_n as MarginContainer
		var d: Dictionary = _wave_dict_from_row(row)
		waves.append(d)
		intervals.append(d["spawn_interval_sec"])
	if _boss_check.button_pressed:
		var bwave: Dictionary = {
			"worm_type": "worm",
			"enemy_id": "XL4",
			"enemy_types": ["XL4"],
			"deployment_mode": "sequential",
			"editor_speed_mul": 1.0,
			"editor_hp_mul": 1.0,
			"count": 1,
			"spawn_interval_sec": 2.0,
			"boss_id": _boss_option.get_item_text(_boss_option.selected),
		}
		waves.append(bwave)
		intervals.append(2.0)
	pg.map_starting_cash = maxi(0, int(_cash_spin.value))
	pg.set_wave_config_from_editor(float(_wave_gap_spin.value), waves, intervals)
	var ld: Dictionary = {
		"allowed_tower_ids": _gather_allowed_tower_ids(),
		"core_strength": int(_core_spin.value),
		"boss_after_last_wave": _boss_check.button_pressed,
		"boss_type": _boss_option.get_item_text(_boss_option.selected),
	}
	pg.map_level_data = ld
	var fl: Node = get_node_or_null(finish_line_path)
	if fl and fl.has_method("configure_max_hp"):
		fl.configure_max_hp(int(_core_spin.value))
	var sm: Node = get_node_or_null(start_menu_path)
	if sm and sm.has_method("_sync_wave_ui_from_path_grid"):
		sm._sync_wave_ui_from_path_grid()
	if sm and sm.has_method("sync_finish_line_from_path_grid"):
		sm.sync_finish_line_from_path_grid()
	var ilvl: Node = get_node_or_null(iso_level_path)
	if ilvl and ilvl.has_method("refresh_wave_count_from_path_grid"):
		ilvl.refresh_wave_count_from_path_grid()
	var econ: Node = get_node_or_null(economy_path)
	if econ and econ.has_method("reset_for_map_starting_grant"):
		econ.reset_for_map_starting_grant()
	if econ and econ.has_method("sync_from_grid"):
		econ.sync_from_grid()
	_notify_hud_refresh()


func open_panel() -> void:
	_ensure_iso_level_bg_selection_signal()
	_sync_from_path_grid()
	var hud0: Node = get_parent()
	if hud0 and hud0.has_method("_sync_fill_checkbox_from_menu"):
		hud0.call("_sync_fill_checkbox_from_menu")
	_sync_map_setup_button_from_scene()
	sync_tower_pad_button_style()
	_update_bg_edit_button()
	visible = true
	## Full-screen STOP on this root would capture hover over the map and block IsoLevel tower-locator clicks.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_animate_drawer(true)
	panel_opened.emit()


func close_panel() -> void:
	_animate_drawer(false)


func _animate_drawer(opening: bool) -> void:
	_open = opening
	_update_drawer_geometry()
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var target: float = _drawer_open_left_anchor() if opening else _DRAWER_CLOSED_LEFT_ANCHOR
	_tween.tween_property(_drawer, "anchor_left", target, 0.22)
	if not opening:
		_tween.tween_callback(func():
			visible = false
			mouse_filter = Control.MOUSE_FILTER_IGNORE
			panel_closed.emit()
		)


func _sync_map_setup_button_from_scene() -> void:
	if _btn_map_setup == null:
		return
	var ml: Node = get_node_or_null("../../MapToolsLayer")
	_set_map_setup_button_text(ml != null and ml.visible)


func sync_map_setup_button(is_map_editor_open: bool) -> void:
	_set_map_setup_button_text(is_map_editor_open)


func sync_edit_mode_visuals(mode: String) -> void:
	if _btn_edit_off:
		_btn_edit_off.modulate = Color(0.8, 1.0, 0.8, 1.0) if mode == "none" else Color(1, 1, 1, 1)
	if _btn_decor:
		_btn_decor.modulate = Color(0.65, 0.9, 1.0, 1.0) if mode == "decor" else Color(1, 1, 1, 1)
	sync_tower_pad_button_style()
	_update_bg_edit_button()


func sync_tower_pad_button_style() -> void:
	## Match [method _sync_map_setup_button_from_scene]: map session = [code]MapToolsLayer[/code] visible (same as Map setup ✕ / ▲), not [code]MapEditRoot[/code] alone.
	var ml: Node = get_node_or_null("../../MapToolsLayer")
	var map_tools_open: bool = ml != null and ml.visible
	var sm: Node = get_node_or_null(start_menu_path)
	var map_mode: String = ""
	if sm != null and sm.has_method("get_map_edit_mode"):
		map_mode = str(sm.call("get_map_edit_mode"))
	if _btn_locator != null:
		var loc_active: bool = false
		if map_tools_open:
			loc_active = map_mode == "locator"
		else:
			var ilvl: Node = get_node_or_null(iso_level_path)
			if ilvl != null and ilvl.has_method("is_locator_edit_mode"):
				loc_active = bool(ilvl.call("is_locator_edit_mode"))
		if _is_compact_view():
			_btn_locator.text = "Locators ✓" if loc_active else "Locators"
		else:
			_btn_locator.text = "Tower locators ✓" if loc_active else "Tower locators"
	if _btn_decor != null:
		var dec_active: bool = map_tools_open and map_mode == "decor"
		if _is_compact_view():
			_btn_decor.text = "Decor ✓" if dec_active else "Decor"
		else:
			_btn_decor.text = "Decor / scrap locators ✓" if dec_active else "Decor / scrap locators"


func sync_auto_l1_from_menu(pressed: bool) -> void:
	if _auto_l1_check:
		_auto_l1_check.set_pressed_no_signal(pressed)


func _notify_hud_refresh() -> void:
	var hud: Node = get_parent()
	if hud and hud.has_method("refresh_tools_panel_from_scene"):
		hud.call("refresh_tools_panel_from_scene")


func _on_map_setup_pressed() -> void:
	var hud: Node = get_parent()
	if hud and hud.has_method("map_tools_request_map_setup_toggle"):
		await hud.map_tools_request_map_setup_toggle()
	_sync_map_setup_button_from_scene()


func _on_random_path_pressed() -> void:
	var hud: Node = get_parent()
	if hud and hud.has_method("map_tools_request_randomize"):
		hud.call("map_tools_request_randomize")
	_sync_map_setup_button_from_scene()
	sync_tower_pad_button_style()


func _on_maps_workshop_pressed() -> void:
	var hud: Node = get_parent()
	if hud and hud.has_method("map_tools_request_workshop"):
		hud.call("map_tools_request_workshop")


func _on_auto_l1_toggled(pressed: bool) -> void:
	var sm: Node = get_node_or_null(start_menu_path)
	if sm and sm.has_method("set_fill_locators_on_play"):
		sm.call("set_fill_locators_on_play", pressed)


func _on_populate_l1_pressed() -> void:
	var sm: Node = get_node_or_null(start_menu_path)
	if sm and sm.has_method("hud_populate_locators_now"):
		sm.call("hud_populate_locators_now")


func _on_edit_off_pressed() -> void:
	var sm: Node = get_node_or_null(start_menu_path)
	if sm and sm.has_method("_set_edit_mode"):
		sm.call("_set_edit_mode", "none")
	var ilvl: Node = _iso_level_node()
	if ilvl and ilvl.has_method("set_background_edit_mode"):
		ilvl.call("set_background_edit_mode", false)
	_update_bg_edit_button()
	_notify_hud_refresh()


func _on_locator_pressed() -> void:
	var mtl: Node = get_node_or_null("../../MapToolsLayer")
	if mtl != null and mtl.visible:
		var sm: Node = get_node_or_null(start_menu_path)
		if sm and sm.has_method("_toggle_edit_mode"):
			sm.call("_toggle_edit_mode", "locator")
		_notify_hud_refresh()
		_update_bg_edit_button()
		return
	var ilvl: Node = get_node_or_null(iso_level_path)
	if ilvl == null or not ilvl.has_method("toggle_locator_edit_mode"):
		return
	ilvl.call("toggle_locator_edit_mode")
	if ilvl.has_method("set_background_edit_mode"):
		ilvl.call("set_background_edit_mode", false)
	_update_bg_edit_button()
	_notify_hud_refresh()


func _on_decor_pressed() -> void:
	var sm: Node = get_node_or_null(start_menu_path)
	if sm and sm.has_method("_toggle_edit_mode"):
		sm.call("_toggle_edit_mode", "decor")
	var ilvl: Node = _iso_level_node()
	if ilvl and ilvl.has_method("set_background_edit_mode"):
		ilvl.call("set_background_edit_mode", false)
	_update_bg_edit_button()
	_notify_hud_refresh()


func is_open() -> bool:
	return _open


func get_drawer_global_rect() -> Rect2:
	if _drawer == null:
		return Rect2()
	return _drawer.get_global_rect()


func _drawer_open_left_anchor() -> float:
	var vp: Viewport = get_viewport()
	var vs: Vector2 = vp.get_visible_rect().size if vp != null else Vector2(640.0, 360.0)
	var target_w: float = clampf(vs.x * 0.40, _DRAWER_WIDTH_PX_MIN, _DRAWER_WIDTH_PX_MAX)
	return clampf(1.0 - (target_w / maxf(1.0, vs.x)), 0.52, 0.90)


func _update_drawer_geometry() -> void:
	if _drawer == null:
		return
	var vp: Viewport = get_viewport()
	var vs: Vector2 = vp.get_visible_rect().size if vp != null else Vector2(640.0, 360.0)
	_update_ui_density(vs)
	_drawer.anchor_top = _DRAWER_TOP_ANCHOR
	_drawer.anchor_bottom = _DRAWER_BOTTOM_ANCHOR
	_drawer.anchor_right = 1.0
	_drawer.anchor_left = _drawer_open_left_anchor() if _open else _DRAWER_CLOSED_LEFT_ANCHOR
	_drawer.offset_top = 0.0
	_drawer.offset_bottom = 0.0
	var tower_h: float = clampf(vs.y * 0.12, 32.0, 72.0)
	var wave_h: float = clampf(vs.y * 0.18, 64.0, 140.0)
	if _tower_scroll != null:
		_tower_scroll.custom_minimum_size.y = tower_h
	if _wave_scroll != null:
		_wave_scroll.custom_minimum_size.y = wave_h
	_retune_wave_row_layouts()
	if _btn_apply != null:
		_btn_apply.custom_minimum_size = Vector2(_scaled_w(64.0), _ui_ctrl_h)
		_btn_apply.text = "Apply" if _is_compact_view() else "Apply to map"


func _on_viewport_size_changed() -> void:
	_update_drawer_geometry()


func _scaled_w(px: float) -> float:
	return roundf(px * _ui_scale)


func _update_ui_density(viewport_size: Vector2) -> void:
	var compact: bool = viewport_size.x <= 760.0 or viewport_size.y <= 420.0
	_ui_scale = 0.82 if compact else 1.0
	_ui_font_size = 7 if compact else _PANEL_FONT_SIZE
	_ui_ctrl_h = float(_ui_font_size) + 5.0
	_apply_compact_styles()
	_apply_compact_copy(compact)


func _is_compact_view() -> bool:
	return _ui_scale < 0.95


func _set_map_setup_button_text(is_map_editor_open: bool) -> void:
	if _btn_map_setup == null:
		return
	if _is_compact_view():
		_btn_map_setup.text = "Setup ✕" if is_map_editor_open else "Setup ▲"
	else:
		_btn_map_setup.text = "Map setup ✕" if is_map_editor_open else "Map setup ▲"


func _apply_compact_copy(compact: bool) -> void:
	if _map_tools_label != null:
		_map_tools_label.text = "Map setup & library" if not compact else "Map & library"
	if _tools_hint_label != null:
		_tools_hint_label.visible = not compact
	if _tower_label != null:
		_tower_label.text = "Towers (empty = all allowed)" if not compact else "Towers"
	if _locator_label != null:
		_locator_label.text = "Pads & decor (Map setup = grid; else battlefield)" if not compact else "Pads & decor"
	if _wave_header != null:
		_wave_header.text = "Wave builder" if not compact else "Waves"
	if _lbl_waves != null:
		_lbl_waves.text = "Waves" if not compact else "W"
	if _lbl_gap != null:
		_lbl_gap.text = "Between waves (s)" if not compact else "Gap s"
	if _lbl_cash != null:
		_lbl_cash.text = "Starting cash" if not compact else "Cash"
	if _lbl_core != null:
		_lbl_core.text = "Veil Anchor strength (max HP)" if not compact else "Anchor HP"
	if _auto_l1_check != null:
		_auto_l1_check.text = "Auto L1 on locators (Play)" if not compact else "Auto L1"
	if _btn_populate_l1 != null:
		_btn_populate_l1.text = "Place L1 now" if not compact else "Place L1"
	if _btn_maps_workshop != null:
		_btn_maps_workshop.text = "Maps..." if not compact else "Maps"
	if _lbl_decor_piece != null:
		_lbl_decor_piece.text = "Decor tile" if not compact else "Decor"
	if _wave_count_spin != null:
		_wave_count_spin.custom_minimum_size.x = _scaled_w(46.0) if compact else _scaled_w(52.0)
		_style_tight_spin(_wave_count_spin)
	if _wave_gap_spin != null:
		_wave_gap_spin.custom_minimum_size.x = _scaled_w(50.0) if compact else _scaled_w(64.0)
		_style_tight_spin(_wave_gap_spin)
	if _cash_spin != null:
		_cash_spin.custom_minimum_size.x = _scaled_w(62.0) if compact else _scaled_w(80.0)
		_style_tight_spin(_cash_spin)
	if _core_spin != null:
		_core_spin.custom_minimum_size.x = _scaled_w(58.0) if compact else _scaled_w(72.0)
		_style_tight_spin(_core_spin)
	if _boss_option != null:
		_boss_option.custom_minimum_size.x = _scaled_w(78.0) if compact else _scaled_w(110.0)
	_sync_map_setup_button_from_scene()
	sync_tower_pad_button_style()


func _retune_wave_row_layouts() -> void:
	if _wave_rows_vbox == null:
		return
	for node in _wave_rows_vbox.get_children():
		if node is HBoxContainer:
			var hb: HBoxContainer = node as HBoxContainer
			if hb.get_child_count() >= 3:
				var l0: Control = hb.get_child(0) as Control
				var l1: Control = hb.get_child(1) as Control
				var l2: Control = hb.get_child(2) as Control
				if l0:
					l0.custom_minimum_size.x = _scaled_w(30.0)
				if l1:
					l1.custom_minimum_size.x = _scaled_w(74.0)
				if l2:
					l2.custom_minimum_size.x = _scaled_w(56.0)
		if not (node is MarginContainer):
			continue
		var row: MarginContainer = node as MarginContainer
		var sp_cnt: SpinBox = row.get_meta("cnt") as SpinBox
		var sp_iv: SpinBox = row.get_meta("iv") as SpinBox
		var tr_le: LineEdit = row.get_meta("traits_edit") as LineEdit
		if sp_cnt != null:
			sp_cnt.custom_minimum_size.x = _scaled_w(74.0)
			_style_tight_spin(sp_cnt)
		if sp_iv != null:
			sp_iv.custom_minimum_size.x = _scaled_w(56.0)
			_style_tight_spin(sp_iv)
		if tr_le != null:
			tr_le.custom_minimum_size = Vector2(_scaled_w(130.0), _ui_ctrl_h)
			tr_le.add_theme_font_size_override("font_size", _ui_font_size)
		var ebox: VBoxContainer = row.get_meta("enemy_rows_box") as VBoxContainer
		if ebox == null:
			continue
		for en in ebox.get_children():
			if not (en is HBoxContainer):
				continue
			var erh: HBoxContainer = en as HBoxContainer
			if erh.get_child_count() > 0 and erh.get_child(0) is Label:
				var slot: Label = erh.get_child(0) as Label
				slot.custom_minimum_size.x = _scaled_w(24.0)
				slot.add_theme_font_size_override("font_size", _ui_font_size)
			var eopt: OptionButton = erh.get_meta("enemy_opt") as OptionButton
			var espd: SpinBox = erh.get_meta("spd") as SpinBox
			var ehp: SpinBox = erh.get_meta("hp") as SpinBox
			if eopt != null:
				eopt.custom_minimum_size = Vector2(_scaled_w(82.0), _ui_ctrl_h)
				eopt.add_theme_font_size_override("font_size", _ui_font_size)
				_style_inspector_popup(eopt.get_popup())
			if espd != null:
				espd.custom_minimum_size.x = _scaled_w(44.0)
				_style_tight_spin(espd)
			if ehp != null:
				ehp.custom_minimum_size.x = _scaled_w(44.0)
				_style_tight_spin(ehp)
			var bret: CheckBox = erh.get_meta("burst", null) as CheckBox
			var bnret: SpinBox = erh.get_meta("burst_n", null) as SpinBox
			if bret != null:
				bret.custom_minimum_size.x = _scaled_w(56.0)
				bret.add_theme_font_size_override("font_size", _ui_font_size)
			if bnret != null:
				bnret.custom_minimum_size.x = _scaled_w(40.0)
				_style_tight_spin(bnret)


func _mount_sections_into_popups() -> void:
	if _sections_mounted_to_popups:
		return
	if _tower_popup_body == null or _wave_popup_body == null:
		return
	var tower_parent: Node = _tower_label.get_parent()
	if tower_parent != null:
		tower_parent.remove_child(_tower_label)
		tower_parent.remove_child(_tower_section())
		_tower_popup_body.add_child(_tower_label)
		_tower_popup_body.add_child(_tower_section())
	## Global row is a [b]FlowContainer[/b] (not [b]HBoxContainer[/b]) — a bad cast made [method _global_wave_row] return null, so the “Waves” + “Between waves” spins never got reparented into the popup.
	var gwr: Node = _global_wave_row()
	var wave_parent: Node = _wave_header.get_parent()
	if wave_parent == null or gwr == null or not is_instance_valid(_wave_scroll):
		push_warning("LevelEditorPanel: mount wave popup skipped (missing global wave row or scroll).")
	else:
		wave_parent.remove_child(_wave_header)
		wave_parent.remove_child(gwr)
		wave_parent.remove_child(_wave_scroll)
		_wave_popup_body.add_child(_wave_header)
		_wave_popup_body.add_child(gwr)
		_wave_popup_body.add_child(_wave_scroll)
	_sections_mounted_to_popups = true


func _tower_section() -> VBoxContainer:
	return _tower_checks_vbox.get_parent().get_parent() as VBoxContainer


func _global_wave_row() -> Node:
	if _wave_count_spin:
		return _wave_count_spin.get_parent()
	return null


func _open_tower_popup() -> void:
	if _tower_popup == null:
		return
	var vp: Viewport = get_viewport()
	var sz: Vector2 = vp.get_visible_rect().size if vp != null else Vector2(640.0, 360.0)
	var w: int = int(clampf(sz.x * 0.58, 240.0, 440.0))
	var h: int = int(clampf(sz.y * 0.62, 200.0, 420.0))
	_tower_popup.popup_centered(Vector2i(w, h))


func _open_wave_popup() -> void:
	if _wave_popup == null:
		return
	var vp: Viewport = get_viewport()
	var sz: Vector2 = vp.get_visible_rect().size if vp != null else Vector2(640.0, 360.0)
	var w: int = int(clampf(sz.x * 0.70, 300.0, 560.0))
	var h: int = int(clampf(sz.y * 0.68, 230.0, 460.0))
	_wave_popup.popup_centered(Vector2i(w, h))
