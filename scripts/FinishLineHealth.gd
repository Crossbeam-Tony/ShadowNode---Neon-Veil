extends Node

signal health_changed(current: int, max_hp: int)
signal base_destroyed()

@export var max_health: int = 250
var health: int = 250

func _ready() -> void:
	health = max_health
	health_changed.emit(health, max_health)

func reset_to_full() -> void:
	health = max_health
	health_changed.emit(health, max_health)


func configure_max_hp(v: int) -> void:
	var mh: int = maxi(1, v)
	max_health = mh
	health = mh
	health_changed.emit(health, max_health)

func take_damage(amount: int) -> void:
	if amount <= 0:
		return
	health = maxi(0, health - amount)
	health_changed.emit(health, max_health)
	if health <= 0:
		base_destroyed.emit()
