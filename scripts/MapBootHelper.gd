class_name MapBootHelper
extends RefCounted
## Loads [code]user://map_library.json[/code] and applies an entry to [Main]’s [PathGrid] + [IsoLevel] (same contract as [StartMenu]).

const LIB_PATH: String = "user://map_library.json"
const BUNDLED_LIB_PATH: String = "res://data/map_library.json"


static func _userdata_sibling_map_library(project_folder: String) -> String:
	## Godot stores [code]user://[/code] under [code].../app_userdata/{project_name}/[/code]. After renaming the project, old maps stay in the previous sibling folder.
	var ud: String = String(OS.get_user_data_dir()).replace("\\", "/")
	if ud.is_empty():
		return ""
	var appdata_maps: String = ud.get_base_dir()
	if appdata_maps.is_empty():
		return ""
	return appdata_maps.path_join(project_folder).path_join("map_library.json")


static func load_library_maps() -> Array:
	var user_maps: Array = _parse_library_at_path(LIB_PATH)
	if not user_maps.is_empty():
		return user_maps
	## Pre-rename project was [code]TD_Test[/code] in [member ProjectSettings] — try that userdata folder before bundled defaults.
	for legacy_folder: String in ["TD_Test", "td-test"]:
		var legacy_path: String = _userdata_sibling_map_library(legacy_folder)
		if legacy_path.is_empty():
			continue
		var legacy_maps: Array = _parse_library_at_path(legacy_path)
		if not legacy_maps.is_empty():
			return legacy_maps
	var bundled: Array = _parse_library_at_path(BUNDLED_LIB_PATH)
	if bundled.is_empty():
		push_warning("MapBootHelper: no maps found (user://, legacy TD_Test, or res://data/map_library.json).")
	return bundled


static func _parse_library_at_path(path: String) -> Array:
	if not FileAccess.file_exists(path):
		return []
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return []
	var txt: String = f.get_as_text()
	if txt.strip_edges().is_empty():
		return []
	var parsed: Variant = JSON.parse_string(txt)
	if parsed == null:
		return []
	## [StartMenu] saves [code]JSON.stringify(_maps)[/code] — a raw array. Older tools may use [code]{ "maps": [...] }[/code].
	if parsed is Array:
		return parsed as Array
	if parsed is Dictionary:
		var inner: Variant = (parsed as Dictionary).get("maps", [])
		if inner is Array:
			return inner as Array
	return []


static func apply_map_entry_to_main(main: Node, entry: Dictionary) -> bool:
	var grid: Node = main.get_node_or_null("MapEditRoot/PathGrid")
	if grid == null or not grid.has_method("load_map_data"):
		push_warning("MapBootHelper: PathGrid missing or has no load_map_data.")
		return false
	## Support both library entry formats:
	## - wrapped: { "name": "...", "data": { ...map... } }
	## - legacy:  { ...map... }
	var raw: Variant = entry.get("data", null)
	if raw == null and entry.has("path_cells"):
		raw = entry
	var data_dict: Dictionary = {}
	if raw is Dictionary:
		data_dict = (raw as Dictionary).duplicate(true)
	else:
		return false
	grid.load_map_data(data_dict, false)
	var pcv: Variant = grid.get("path_cells")
	var path_n: int = 0 if pcv == null else Array(pcv).size()
	if path_n < 2:
		push_warning("MapBootHelper: map has no valid path.")
		return false
	var il: Node = main.get_node_or_null("IsoLevel")
	if il != null and il.has_method("rebuild_from_menu_map_dictionary") and grid.has_method("get_map_data"):
		var snap: Dictionary = grid.get_map_data().duplicate(true)
		if not bool(il.call("rebuild_from_menu_map_dictionary", snap)):
			push_warning("MapBootHelper: IsoLevel rejected map data.")
			return false
	_apply_finish_line(main, grid)
	if il != null and il.has_method("refresh_wave_count_from_path_grid"):
		il.call("refresh_wave_count_from_path_grid")
	return true


static func _apply_finish_line(main: Node, grid: Node) -> void:
	var fl: Node = main.get_node_or_null("FinishLineHealth")
	if fl == null:
		return
	var core: int = 250
	var ld: Variant = grid.get("map_level_data")
	if ld is Dictionary and (ld as Dictionary).has("core_strength"):
		core = maxi(1, int((ld as Dictionary).get("core_strength", 250)))
	if fl.has_method("configure_max_hp"):
		fl.call("configure_max_hp", core)
