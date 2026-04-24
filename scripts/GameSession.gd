extends Node
## Autoload: play mode, boot map index, options. [Main] applies boot on [method Node._ready]; [MainMenu] sets fields then changes scene.

const CAMPAIGN_SAVE_PATH: String = "user://campaign_progress.json"
const OPTIONS_PATH: String = "user://game_options.cfg"

enum PlayMode { NONE = 0, CAMPAIGN = 1, FREE_PLAY = 2, ENDLESS = 3 }

var play_mode: PlayMode = PlayMode.NONE
## Index into [member MapBootHelper.load_library_maps] applied when [Main] boots.
var boot_library_index: int = 0
var boot_map_name: String = ""
var endless_mode: bool = false
var master_linear: float = 1.0


func _ready() -> void:
	_ensure_input_actions()
	_load_options()


func _ensure_input_actions() -> void:
	if not InputMap.has_action("ui_cancel"):
		InputMap.add_action("ui_cancel")
	if InputMap.action_get_events("ui_cancel").is_empty():
		var ev := InputEventKey.new()
		ev.keycode = KEY_ESCAPE
		InputMap.action_add_event("ui_cancel", ev)


func _apply_bus_volume() -> void:
	var db: float = linear_to_db(master_linear) if master_linear > 0.0001 else -80.0
	AudioServer.set_bus_volume_db(0, db)


func go_main_menu() -> void:
	play_mode = PlayMode.NONE
	endless_mode = false
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")


func start_campaign() -> void:
	play_mode = PlayMode.CAMPAIGN
	var maps: Array = MapBootHelper.load_library_maps()
	if maps.is_empty():
		boot_library_index = 0
	else:
		boot_library_index = clampi(load_campaign_next_index(), 0, maps.size() - 1)
	endless_mode = false
	get_tree().change_scene_to_file("res://scenes/Main.tscn")


func start_free_play(map_index: int) -> void:
	play_mode = PlayMode.FREE_PLAY
	boot_library_index = maxi(0, map_index)
	endless_mode = false
	get_tree().change_scene_to_file("res://scenes/Main.tscn")


func start_endless(map_index: int) -> void:
	play_mode = PlayMode.ENDLESS
	boot_library_index = maxi(0, map_index)
	endless_mode = true
	get_tree().change_scene_to_file("res://scenes/Main.tscn")


func load_campaign_next_index() -> int:
	if not FileAccess.file_exists(CAMPAIGN_SAVE_PATH):
		return 0
	var f: FileAccess = FileAccess.open(CAMPAIGN_SAVE_PATH, FileAccess.READ)
	if f == null:
		return 0
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return 0
	return maxi(0, int((parsed as Dictionary).get("next_map_index", 0)))


func save_campaign_next_index(next_map_index: int) -> void:
	var d: Dictionary = {"next_map_index": maxi(0, next_map_index)}
	var js: String = JSON.stringify(d)
	var f: FileAccess = FileAccess.open(CAMPAIGN_SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(js)


## Call when the player wins the current campaign stage ([member boot_library_index]).
func advance_campaign_after_victory() -> void:
	if play_mode != PlayMode.CAMPAIGN:
		return
	save_campaign_next_index(boot_library_index + 1)


func reset_campaign_progress() -> void:
	save_campaign_next_index(0)


func should_apply_boot() -> bool:
	return play_mode != PlayMode.NONE


func should_hide_editor_layer() -> bool:
	return play_mode != PlayMode.NONE


func apply_boot_to_main(main: Node) -> bool:
	if not should_apply_boot():
		return false
	var maps: Array = MapBootHelper.load_library_maps()
	if maps.is_empty():
		push_warning("GameSession: map library empty; generate maps from the editor or add JSON.")
		return false
	var idx: int = clampi(boot_library_index, 0, maps.size() - 1)
	boot_library_index = idx
	var entry: Variant = maps[idx]
	if not (entry is Dictionary):
		return false
	var ed: Dictionary = entry as Dictionary
	boot_map_name = str(ed.get("name", "Map %d" % idx))
	if not MapBootHelper.apply_map_entry_to_main(main, ed):
		return false
	var econ: Node = main.get_node_or_null("PlayerEconomy")
	if econ and econ.has_method("reset_for_map_starting_grant"):
		econ.call("reset_for_map_starting_grant")
	if econ and econ.has_method("sync_from_grid"):
		econ.call("sync_from_grid")
	var il: Node = main.get_node_or_null("IsoLevel")
	if il and il.has_method("set_endless_waves"):
		il.call("set_endless_waves", endless_mode)
	return true


func campaign_has_more_maps() -> bool:
	var maps: Array = MapBootHelper.load_library_maps()
	if maps.is_empty():
		return false
	return load_campaign_next_index() < maps.size()


func campaign_is_complete() -> bool:
	var maps: Array = MapBootHelper.load_library_maps()
	if maps.is_empty():
		return false
	return load_campaign_next_index() >= maps.size()


func set_master_volume_linear(v: float) -> void:
	master_linear = clampf(v, 0.0, 1.0)
	_apply_bus_volume()
	_save_options()


func _load_options() -> void:
	var cf := ConfigFile.new()
	if cf.load(OPTIONS_PATH) != OK:
		master_linear = 1.0
		_apply_bus_volume()
		return
	master_linear = clampf(float(cf.get_value("audio", "master_linear", 1.0)), 0.0, 1.0)
	_apply_bus_volume()


func _save_options() -> void:
	var cf := ConfigFile.new()
	cf.load(OPTIONS_PATH)
	cf.set_value("audio", "master_linear", master_linear)
	cf.save(OPTIONS_PATH)
