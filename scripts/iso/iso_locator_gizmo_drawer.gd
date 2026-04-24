extends Node2D
## Draws tower-pad locator rings above the [TileMap]; forwards paint to [IsoLevel].


func _process(_delta: float) -> void:
	var lvl: Node = get_node_or_null("../..")
	if lvl and lvl.has_method("should_redraw_locator_overlay"):
		if bool(lvl.call("should_redraw_locator_overlay")):
			queue_redraw()


func _draw() -> void:
	var lvl: Node = get_node_or_null("../..")
	if lvl and lvl.has_method("draw_pad_locator_overlay"):
		lvl.call("draw_pad_locator_overlay", self)
