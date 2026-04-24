extends Node2D
## Root of [code]Main.tscn[/code]: applies [GameSession] boot map, hides editor chrome when playing from the main menu.

@onready var _map_tools_layer: CanvasLayer = $MapToolsLayer as CanvasLayer


func _ready() -> void:
	if GameSession.should_apply_boot():
		var ok: bool = GameSession.apply_boot_to_main(self)
		if not ok:
			push_warning("MainController: boot map failed; editor layout unchanged.")
		if ok and GameSession.should_hide_editor_layer():
			if _map_tools_layer:
				_map_tools_layer.visible = false
			var mer: Node = get_node_or_null("MapEditRoot")
			if mer:
				mer.visible = false
		var hud: CanvasLayer = get_node_or_null("IsoHUD") as CanvasLayer
		if hud and hud.has_method("configure_for_game_session"):
			hud.call("configure_for_game_session")
	else:
		if _map_tools_layer:
			_map_tools_layer.visible = true
