extends Control
## Title flow: brief logo → main buttons. Launches [Main] via [GameSession].

@onready var _splash: Control = $Root/SplashLayer
@onready var _menu: Control = $Root/MenuLayer
@onready var _sub_free: Control = $Root/SubFreePlay
@onready var _sub_end: Control = $Root/SubEndless
@onready var _sub_opts: Control = $Root/SubOptions
@onready var _map_list_free: ItemList = $Root/SubFreePlay/Margin/VBox/MapList
@onready var _map_list_end: ItemList = $Root/SubEndless/Margin/VBox/MapList
@onready var _vol: HSlider = $Root/SubOptions/Margin/VBox/VolSlider
@onready var _hint: Label = $Root/MenuLayer/Margin/VBox/HintLabel


func _ready() -> void:
	_splash.visible = true
	_menu.visible = false
	_sub_free.visible = false
	_sub_end.visible = false
	_sub_opts.visible = false
	_refresh_library_hints()
	if _vol:
		_vol.value = GameSession.master_linear
		_vol.value_changed.connect(_on_vol_changed)
	await get_tree().create_timer(1.35).timeout
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(_splash, "modulate:a", 0.0, 0.45)
	await tw.finished
	_splash.visible = false
	_menu.visible = true


func _refresh_library_hints() -> void:
	var maps: Array = MapBootHelper.load_library_maps()
	if _hint:
		if maps.is_empty():
			_hint.text = "No maps found. Use Map editor to save to user://map_library.json, or add res://data/map_library.json."
		else:
			var n: int = maps.size()
			var camp_i: int = GameSession.load_campaign_next_index()
			_hint.text = "Library: %d map(s). Campaign next: slot %d." % [n, mini(camp_i + 1, n)]


func _on_vol_changed(v: float) -> void:
	GameSession.set_master_volume_linear(v)


func _fill_map_lists() -> void:
	var maps: Array = MapBootHelper.load_library_maps()
	for lst: ItemList in [_map_list_free, _map_list_end]:
		if lst == null:
			continue
		lst.clear()
		for i in range(maps.size()):
			var nm: String = "Map %d" % i
			if maps[i] is Dictionary:
				nm = str((maps[i] as Dictionary).get("name", nm))
			lst.add_item(nm)


func _on_campaign_pressed() -> void:
	if MapBootHelper.load_library_maps().is_empty():
		return
	if GameSession.campaign_is_complete():
		GameSession.reset_campaign_progress()
	GameSession.start_campaign()


func _on_free_play_pressed() -> void:
	_fill_map_lists()
	if _map_list_free and _map_list_free.item_count > 0:
		_map_list_free.select(0)
	_menu.visible = false
	_sub_free.visible = true


func _on_endless_pressed() -> void:
	_fill_map_lists()
	if _map_list_end and _map_list_end.item_count > 0:
		_map_list_end.select(0)
	_menu.visible = false
	_sub_end.visible = true


func _on_options_pressed() -> void:
	if _vol:
		_vol.value = GameSession.master_linear
	_menu.visible = false
	_sub_opts.visible = true


func _on_editor_pressed() -> void:
	GameSession.play_mode = GameSession.PlayMode.NONE
	get_tree().change_scene_to_file("res://scenes/Main.tscn")


func _on_quit_pressed() -> void:
	get_tree().quit()


func _on_sub_back() -> void:
	_sub_free.visible = false
	_sub_end.visible = false
	_sub_opts.visible = false
	_menu.visible = true


func _on_free_confirm() -> void:
	var idx: int = _map_list_free.get_selected_items()[0] if _map_list_free.get_selected_items().size() > 0 else 0
	GameSession.start_free_play(idx)


func _on_endless_confirm() -> void:
	var idx: int = _map_list_end.get_selected_items()[0] if _map_list_end.get_selected_items().size() > 0 else 0
	GameSession.start_endless(idx)
