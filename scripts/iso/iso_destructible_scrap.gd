extends Node2D
class_name IsoDestructibleScrap
## Wireframe prop: one-cell footprint collision, HP, [method take_damage]; death uses worm explosion at 140% scale.

const DEATH_FX := preload("res://scenes/effects/WormDeathExplosion.tscn")

@export var max_health: int = 42
var health: int = 42
var _dead: bool = false
var _scrap_seed: int = 1
var _art: IsoWireframeStructure


func set_scrap_seed(s: int) -> void:
	_scrap_seed = s


func _ready() -> void:
	health = maxi(1, max_health)
	var body := StaticBody2D.new()
	body.collision_layer = 16
	body.collision_mask = 0
	var poly := CollisionPolygon2D.new()
	poly.polygon = IsoTilesetBuilder.cell_diamond_vertices_centered()
	add_child(body)
	body.add_child(poly)
	_art = IsoWireframeStructure.new()
	_art.scrap_seed = _scrap_seed
	add_child(_art)


func take_damage(amount: int, _hit_info: Variant = null) -> void:
	if _dead:
		return
	health -= maxi(0, amount)
	if _art != null and _art.has_method("pulse_hit"):
		_art.pulse_hit()
	if health <= 0:
		_die()


func _die() -> void:
	if _dead:
		return
	_dead = true
	var root: Node = get_tree().current_scene
	if root:
		var fx: Node2D = DEATH_FX.instantiate() as Node2D
		if fx.has_method("enable_scrap_map_palette"):
			fx.call("enable_scrap_map_palette")
		fx.global_position = global_position
		fx.scale = Vector2(1.4, 1.4)
		root.add_child(fx)
	queue_free()
